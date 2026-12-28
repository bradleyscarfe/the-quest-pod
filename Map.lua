--[[ What we draw on the maps: where the guide's step is done, on the world map and the minimap (the area to
search with an icon in it, or an icon where one person, mob or object is), where to go after it, and quest giver
pins on the world map. There is one pin per giver spawn; its tooltip lists every quest that giver has for this
character. The guide's icons are dark circles with a gold icon, or a grey one for what comes next (QCG.DrawBadge);
quest givers aren't part of the guide and have the game's own icon. ]]--
local _, QCG = ...
local F = QCG.QuestFields
local Widget = QCG.UI and QCG.UI.Widget

local PIN_TEMPLATE = "TheQuestPodPinTemplate"
local byMap -- uiMapID -> { [giverKey] = { kind, id, x, y, quests = {ids} } }

local function addGiver(kind, id, qid)
    local rec = (kind == "npc" and QCG.Npcs or QCG.Objects)[id]
    local spawns = rec and rec[kind == "npc" and 3 or 2]
    if not spawns then return end
    for area, points in pairs(spawns) do
        local map = QCG.AreaToMap[area]
        if map then
            local pins = byMap[map]
            if not pins then pins = {}; byMap[map] = pins end
            for i = 1, #points - 1, 2 do -- flat: x1, y1, x2, y2, ...
                local x, y = points[i], points[i + 1]
                if x >= 0 and x <= 100 and y >= 0 and y <= 100 then
                    local key = kind .. id .. ":" .. x .. ":" .. y
                    local giver = pins[key]
                    if not giver then
                        giver = { kind = kind, id = id, x = x, y = y, quests = {} }
                        pins[key] = giver
                    end
                    giver.quests[#giver.quests + 1] = qid
                end
            end
        end
    end
end

local function buildIndex()
    byMap = {}
    for qid, q in pairs(QCG.Quests) do
        for _, id in ipairs(q[F.st_npc] or {}) do
            if QCG:CanMeet(id) then addGiver("npc", id, qid) end
        end
        for _, id in ipairs(q[F.st_obj] or {}) do addGiver("obj", id, qid) end
    end
end

-- Every quest giver on a map: { [key] = { kind, id, x, y, quests } }.
function QCG:GiversOnMap(map)
    if not byMap then buildIndex() end
    return byMap[map] or {}
end

-- The quests on a giver that should show, best status first, and the pin's look.
local function giverQuests(giver)
    local list, best = {}, nil
    for _, qid in ipairs(giver.quests) do
        local status = QCG:Status(qid)
        -- One given for an item is at the place of the item first, then at who gives it.
        local elsewhere = QCG:Fetch(qid) and (giver.kind == "obj") ~= QCG:FetchLeft(qid)
        if not elsewhere and (status == "available" or (status == "locked" and QCG.db.mapLocked)) and QCG:CategoryShown(qid)
            and not QCG:NameInLog(qid) then
            list[#list + 1] = qid
            if status == "available" then best = "available" elseif not best then best = "locked" end
        end
    end
    return list, best
end

---------------------------------------------------------------------- pins
TheQuestPodPinMixin = CreateFromMixins(MapCanvasPinMixin)
local PinMixin = TheQuestPodPinMixin

-- The template's OnLoad isn't wired up, so the pin is set up each time the map hands it out,
-- as QuestCompletist does on this client.
local FULL = { 0, 1, 0, 1 }

-- Setting pass-through buttons is protected in combat; keep the pin's old ones then.
function PinMixin:CheckMouseButtonPassthrough(...)
    if InCombatLockdown() then return end
    MapCanvasPinMixin.CheckMouseButtonPassthrough(self, ...)
end

function PinMixin:OnAcquired(giver, quests, best)
    self.giver, self.quests = giver, quests
    self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    self:SetScalingLimits(1, 1.0, 1.2)
    self:SetSize(20, 20)
    self:SetPosition(giver.x / 100, giver.y / 100)
    local repeatable = true
    for _, qid in ipairs(quests) do
        if not QCG:HasFlag(qid, QCG.FLAG.REPEATABLE) then repeatable = false; break end
    end
    local tex = self.Texture
    tex:SetTexCoord(unpack(FULL))
    tex:SetAtlas(repeatable and "QuestDaily" or "QuestNormal", false, nil, true)
    tex:SetDesaturated(best ~= "available")
    local shade = best == "available" and 1 or 0.6
    tex:SetVertexColor(shade, shade, shade)
end

function PinMixin:OnMouseEnter()
    local tip, g = Widget.Tip, self.giver
    tip:Start(self, "beside")
    if #self.quests == 1 then
        QCG:QuestTooltip(tip, self.quests[1])
    else
        tip:Title(g.kind == "npc" and QCG:NpcName(g.id) or QCG:ObjectName(g.id))
        for i, qid in ipairs(self.quests) do
            if i > 12 then tip:Text("And " .. (#self.quests - 12) .. " more"); break end
            local _, reason = QCG:Status(qid)
            local level = QCG:Get(qid, "level")
            tip:Text(Widget.ColorText(Widget.COLORS.onSurface, QCG:Name(qid)) .. (reason and ", " .. reason or level and ", level " .. level or ""))
        end
        tip:Hint("Click: waypoint here")
    end
    tip:Show()
end

function PinMixin:OnMouseLeave()
    Widget.HideTip()
end

function PinMixin:OnMouseClickAction(button)
    if button ~= "LeftButton" then return end
    local g = self.giver
    QCG:SetWaypoint(self:GetMap():GetMapID(), g.x, g.y, g.kind == "npc" and QCG:NpcName(g.id) or QCG:ObjectName(g.id))
end

---------------------------------------------------------------------- the current step
-- One shape around the places where the step's mobs or things are (QCG:StepPlaces): places near each
-- other flow into one, and what is far from the others gets a shape of its own. A shape is its outline, as
-- line pieces in world yards: { north, west, north, west }.
local ROWS = 100000 -- a square of the grid is one number: its row times this, plus its column

-- The line where a grid of numbers goes from under to over 0. Squares it doesn't have are far under.
local function contour(grid, step)
    local lines = {}
    for k, a in pairs(grid) do
        local i = math.floor(k / ROWS + 0.5)
        local j = k - i * ROWS
        local b, c, d = grid[k + ROWS] or -4, grid[k + ROWS + 1] or -4, grid[k + 1] or -4 -- around the square
        local cross = {} -- where it crosses the square's sides: two of them, or all four
        local function side(p, q, i1, j1, i2, j2)
            if (p > 0) ~= (q > 0) then
                local t = p / (p - q)
                cross[#cross + 1] = { (i1 + (i2 - i1) * t) * step, (j1 + (j2 - j1) * t) * step }
            end
        end
        side(a, b, i, j, i + 1, j)
        side(b, c, i + 1, j, i + 1, j + 1)
        side(c, d, i + 1, j + 1, i, j + 1)
        side(d, a, i, j + 1, i, j)
        for n = 1, #cross, 2 do
            local p, q = cross[n], cross[n + 1]
            lines[#lines + 1] = { p[1], p[2], q[1], q[2] }
        end
    end
    return lines
end

local function outline(places, mapWidth)
    local reach = math.max(50, math.min(100, mapWidth / 100)) -- yards around a place; more on a big map, to be seen
    local join = reach * 1.5 -- and this much more to find what belongs together, taken off again after
    local soft, step = reach * 0.3, reach / 3
    -- Calls fn(square, its distance) for the squares of the grid around a place.
    local function around(north, west, far, fn)
        local ci, cj, n = math.floor(north / step), math.floor(west / step), math.ceil(far / step)
        for i = ci - n, ci + n do
            for j = cj - n, cj + n do
                local dn, dw = i * step - north, j * step - west
                fn(i * ROWS + j, math.sqrt(dn * dn + dw * dw))
            end
        end
    end
    local seen, heat = {}, {}
    for _, sp in ipairs(places) do
        local same = math.floor(sp.north / reach * 2) * ROWS + math.floor(sp.west / reach * 2)
        if not seen[same] then -- many in one spot don't make it larger
            seen[same] = true
            around(sp.north, sp.west, reach + join + 4 * soft, function(k, away)
                heat[k] = (heat[k] or 0) + math.exp((reach + join - away) / soft)
            end)
        end
    end
    for k, v in pairs(heat) do heat[k] = math.max(-4, math.log(v)) end
    -- The wide shape has the gaps and holes closed. The real one is what is further than `join` inside it.
    local wide, inside = contour(heat, step), {}
    for k, v in pairs(heat) do inside[k] = v > 0 and 2 * step or -join - step end
    for _, l in ipairs(wide) do
        around((l[1] + l[3]) / 2, (l[2] + l[4]) / 2, join + 2 * step, function(k, away)
            if heat[k] and heat[k] > 0 then inside[k] = math.min(inside[k], away - join) end
        end)
    end
    return contour(inside, step)
end

-- The step you're on: { key, map, cont, sections, ... }, or nil. Its sections (QCG:StepPlaces) that are spread out
-- have `lines`, the outline of their area. `area` is it as the maps show it: nothing when that is turned off, and with
-- `next`, where to go after it, in the same form. The radar goes by `step` either way.
local area, step
-- What an area to search is filled with, and one for something later: what is on the way, and what comes next.
local AREA, LATER = { 124 / 255, 200 / 255, 1, 0.5 }, { 124 / 255, 200 / 255, 1, 0.25 }

-- The outline of a section's area. Kept by its mobs: it takes a moment to work out.
local outlines = {}
local function linesOf(section, map, width)
    local key = map .. " " .. section.id .. " " .. #section.spots
    outlines[key] = outlines[key] or outline(section.spots, width)
    return outlines[key]
end

local function isInside(lines, north, west)
    local inside = false
    for _, l in ipairs(lines) do
        -- Inside is where a line due west crosses the outline an odd number of times.
        if (l[1] > north) ~= (l[3] > north) and l[2] + (l[4] - l[2]) * (north - l[1]) / (l[3] - l[1]) > west then inside = not inside end
    end
    return inside
end

-- The middle of some places, a place itself.
local function middleOf(places)
    local m = { cont = places[1].cont, x = 0, y = 0, north = 0, west = 0 }
    for _, sp in ipairs(places) do
        for _, k in ipairs({ "x", "y", "north", "west" }) do m[k] = m[k] + sp[k] / #places end
    end
    return m
end
local function apartSq(a, b) return (a.north - b.north) ^ 2 + (a.west - b.west) ^ 2 end

-- Gives sections the place of their icon, `at`: where the game has the quest, or near the middle of the largest part
-- of the area, and not over the icons in `taken`. `shown` is where it is drawn on the world map: what is in one place
-- gives way there too. `on`: the map, as `step` has it.
local middles = {} -- where each could go, the best first
local INSIDE = 45 -- yards: this near one of its places is in the area

-- The spot nearest to `at` for the icon of section `s` that is `apart` yards from those in `taken`: in its area when
-- there is room, else beside it.
local function freeNear(at, s, taken, apart, on)
    local function free(sp)
        for _, t in ipairs(taken) do if apartSq(t, sp) < apart * apart then return false end end
        return true
    end
    if free(at) then return at end
    local outside
    for ring = 1, 12 do
        for n = 0, 23 do
            local away, angle = ring * apart / 4, n * math.pi / 12
            local dn, dw = math.cos(angle) * away, math.sin(angle) * away
            local sp = { map = at.map, cont = at.cont, north = at.north + dn, west = at.west + dw,
                x = at.x - dw / on.width * 100, y = at.y - dn / on.height * 100 }
            if sp.x > 1 and sp.x < 99 and sp.y > 1 and sp.y < 99 and free(sp) then
                if not s.lines or isInside(s.lines, sp.north, sp.west) then return sp end
                outside = outside or sp
            end
        end
    end
    return outside or at
end
local function placeIcons(sections, on, taken)
    local map, width = on.map, on.width
    local link, apart = 5 * math.max(50, math.min(100, width / 100)), width * 0.042
    for _, s in ipairs(sections) do
        if not s.spots then -- it is in one place: only its icon on the world map gives way
            s.shown = freeNear(s.at, s, taken, apart, on)
            taken[#taken + 1] = s.shown
        end
    end
    for _, s in ipairs(sections) do
        if s.spots then
            local key = map .. " " .. s.id .. " " .. #s.spots
            local group = middles[key]
            if not group then
                local all, seen, off = {}, {}, {}
                for _, sp in ipairs(s.spots) do -- many in one spot count once
                    local same = math.floor(sp.north / link * 4) .. ":" .. math.floor(sp.west / link * 4)
                    if not seen[same] then
                        seen[same] = true
                        local on = sp.x > 1 and sp.x < 99 and sp.y > 1 and sp.y < 99 and all or off
                        on[#on + 1] = sp
                    end
                end
                if #all == 0 then all = off end
                local part, most = {}, 0 -- the part with the most of them, however few places that is
                while #all > 0 do
                    local near, n, many = { table.remove(all) }, 1, 0
                    while near[n] do
                        many = many + (near[n].many or 1)
                        for k = #all, 1, -1 do
                            if apartSq(all[k], near[n]) <= link * link then near[#near + 1] = table.remove(all, k) end
                        end
                        n = n + 1
                    end
                    if many > most then part, most = near, many end
                end
                -- A place at the edge has the others around it to one side, so their middle is off it. The middle of
                -- some is only in the area when it is near a place.
                local middle, cost = middleOf(part), {}
                local function near(at, far)
                    local out = {}
                    for _, sp in ipairs(part) do if apartSq(sp, at) <= far * far then out[#out + 1] = sp end end
                    return out
                end
                group = {}
                local function try(at)
                    if #near(at, INSIDE) == 0 then return end
                    group[#group + 1] = at
                    cost[at] = math.sqrt(apartSq(at, middle)) + 2 * math.sqrt(apartSq(middleOf(near(at, link / 2)), at))
                end
                try(middle)
                for _, sp in ipairs(part) do
                    try(sp)
                    try(middleOf(near(sp, link / 2)))
                end
                table.sort(group, function(a, b) return cost[a] < cost[b] end)
                middles[key] = group
            end
            s.at = nil
            for _, sp in ipairs(s.pin and {} or group) do
                local free = true
                for _, t in ipairs(taken) do
                    free = free and apartSq(t, sp) >= apart * apart
                end
                if free then s.at = sp; break end
            end
            -- Where the game has the quest, if it says so; beside that when another icon is there already.
            s.at = s.at or freeNear(s.pin or group[1], s, taken, apart, on)
            s.shown = s.at
            taken[#taken + 1] = s.at
        end
    end
end

-- Some sections on a map, as the maps show them, beside the icons in `taken`. Nil where the game doesn't have that map.
local function shapeOf(key, map, sections, taken)
    local _, top, left = QCG:WorldPos(map, 0, 0)
    local cont, bottom, right = QCG:WorldPos(map, 100, 100)
    if not bottom then return end
    local shape = { key = key, map = map, cont = cont, top = top, left = left, height = top - bottom, width = left - right,
        sections = sections, taken = taken }
    for _, s in ipairs(sections) do s.lines = s.spots and linesOf(s, map, shape.width) end
    placeIcons(sections, shape, taken)
    return shape
end

local function readStep()
    local key, map, sections
    if QCG.db and QCG.StepPlaces then key, map, sections = QCG:StepPlaces() end
    if key == (step and step.key) then return end
    step = key and shapeOf(key, map, sections, {}) or nil
end

-- Reads the step again, and what comes after it. Whether what the maps show changed.
local shownStep, shownNext
local function readArea()
    readStep()
    local now = QCG.db and QCG.db.areas and step or nil
    local key, map, sections
    if now and QCG.NextPlaces then key, map, sections = QCG:NextPlaces() end
    if now == shownStep and key == shownNext then return false end
    shownStep, shownNext, area = now, key, nil
    if now then
        area = {}
        for k, v in pairs(now) do area[k] = v end
        area.next = key and shapeOf(key, map, sections, map == now.map and { unpack(now.taken) } or {}) or nil
    end
    return true
end

-- Whether you are in the shape the maps have for the step you're on, or at one of its places without an area. Nil
-- when it has no area. What is on the way there doesn't count. `was`: you were a moment ago. Then it takes a few yards
-- to be out, so the radar doesn't flicker.
-- Second value: the nearest place that is in it, { cont, north, west }, for the compass.
local LEAVE, AT_MARK = 15, 40 -- yards
function QCG:InShape(was)
    readStep()
    local first
    for _, s in ipairs(step and step.sections or {}) do first = first or not s.extra and s.lines and s.lines[1] end
    if not first then return nil end
    local cont, north, west = self:PlayerWorldPos()
    local inside, near = false, false
    if cont ~= step.cont then -- on another continent, or the game doesn't say where you are: the first one
        return false, { cont = step.cont, north = first[1], west = first[2] }
    end
    local best, bestN, bestW = math.huge, nil, nil
    for _, s in ipairs(step.sections) do
        local lines = not s.extra and s.lines or {}
        for _, l in ipairs(lines) do
            local away = (l[1] - north) ^ 2 + (l[2] - west) ^ 2
            if away < best then best, bestN, bestW = away, l[1], l[2] end
        end
        inside = inside or isInside(lines, north, west)
    end
    if was and best < LEAVE * LEAVE then near = true end
    for _, s in ipairs(step.sections) do
        local m = s.at
        local away = not s.lines and not s.extra and m.cont == cont and (m.north - north) ^ 2 + (m.west - west) ^ 2 or math.huge
        if away < best then best, bestN, bestW = away, m.north, m.west end
        if away <= AT_MARK * AT_MARK then near = true end
    end
    return inside or near, { cont = cont, north = bestN, west = bestW }
end

-- A flat dark disc with the guide's icon in it: gold, or grey for what comes `after` the step you're on.
local BADGE = 28
local function drawBadge(frame, icon, after)
    local COLORS = Widget.COLORS
    if not frame.disc then
        frame.disc = frame:CreateTexture(nil, "ARTWORK")
        frame.disc:SetAllPoints()
        frame.disc:SetTexture(Widget.DISC)
        frame.icon = frame:CreateTexture(nil, "OVERLAY")
        frame.icon:SetPoint("CENTER")
        frame.icon:SetSize(Widget.ICON_SIZE, Widget.ICON_SIZE)
    end
    frame:SetSize(BADGE, BADGE)
    QCG.SetGuideIcon(frame.icon, icon)
    Widget.SetColor(frame.disc, COLORS.surface)
    Widget.SetColor(frame.icon, after and COLORS.onSurfaceVariant or COLORS.primary)
end
QCG.DrawBadge = drawBadge

-- A layer draws shapes with rows, and paths with lines.
local function newLayer(frame) return { frame = frame, rows = {}, lines = {}, usedRows = 0, usedLines = 0 } end

local function startLayer(layer) layer.usedRows, layer.usedLines = 0, 0 end

-- Hides what the last picture had and this one doesn't.
local function endLayer(layer)
    for i = layer.usedRows + 1, layer.shownRows or 0 do layer.rows[i]:Hide() end
    for i = layer.usedLines + 1, layer.shownLines or 0 do layer.lines[i]:Hide() end
    layer.shownRows, layer.shownLines = layer.usedRows, layer.usedLines
end

local function addRow(layer, color, point, x, y, width, height)
    local n = layer.usedRows + 1
    layer.usedRows = n
    local tex = layer.rows[n]
    if not tex then
        tex = layer.frame:CreateTexture(nil, "ARTWORK")
        layer.rows[n] = tex
    end
    tex:SetColorTexture(unpack(color))
    tex:ClearAllPoints()
    tex:SetPoint("TOPLEFT", layer.frame, point, x, y)
    tex:SetSize(width, height)
    tex:Show()
end

local function addLine(layer, color, point, x1, y1, x2, y2, thick)
    if not layer.frame.CreateLine then return end
    local n = layer.usedLines + 1
    layer.usedLines = n
    local line = layer.lines[n]
    if not line then
        line = layer.frame:CreateLine(nil, "OVERLAY")
        layer.lines[n] = line
    end
    line:SetThickness(thick)
    line:SetColorTexture(unpack(color))
    line:SetStartPoint(point, layer.frame, x1, y1)
    line:SetEndPoint(point, layer.frame, x2, y2)
    line:Show()
end

-- Draws the area of a section. `place` turns a world position into x, y from `point` of the frame (y up). `span` gives
-- the first and last x that show at a height, or nil.
local function drawShape(layer, section, later, point, rowHeight, place, span)
    local rows, low, high = {}, nil, nil
    for _, l in ipairs(section.lines) do
        local x1, y1 = place(l[1], l[2])
        local x2, y2 = place(l[3], l[4])
        local bottom, top = math.min(y1, y2), math.max(y1, y2)
        -- Each row's middle is inside between every other crossing.
        for r = math.ceil(bottom / rowHeight - 0.5), math.ceil(top / rowHeight - 0.5) - 1 do
            local t = ((r + 0.5) * rowHeight - y1) / (y2 - y1)
            local row = rows[r]
            if not row then row = {}; rows[r] = row end
            row[#row + 1] = x1 + (x2 - x1) * t
            low, high = math.min(low or r, r), math.max(high or r, r)
        end
    end
    for r = low or 1, high or 0 do
        local row = rows[r]
        local from, to = -math.huge, math.huge
        if span then from, to = span((r + 0.5) * rowHeight) end
        if row and from then
            table.sort(row)
            for i = 1, #row - 1, 2 do
                local x1, x2 = math.max(row[i], from), math.min(row[i + 1], to)
                if x2 > x1 then addRow(layer, later and LATER or AREA, point, x1, (r + 1) * rowHeight, x2 - x1, rowHeight) end
            end
        end
    end
end

-- On the world map the areas are one pin as large as the map, under the other pins, with the way a rare patrols.
TheQuestPodAreaPinMixin = CreateFromMixins(MapCanvasPinMixin)
local AreaPin = TheQuestPodAreaPinMixin
local AREA_TEMPLATE = "TheQuestPodAreaPinTemplate"

function AreaPin:CheckMouseButtonPassthrough() end -- it takes no mouse

function AreaPin:OnAcquired(shapes) -- `shapes`: what is on this map, as `step` has it
    if not pcall(self.UseFrameLevelType, self, "PIN_FRAME_LEVEL_QUEST_BLOB") then
        self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI")
    end
    if self.SetIgnoreGlobalPinScale then self:SetIgnoreGlobalPinScale(true) end -- it is as large as the map
    local canvas = self:GetMap():GetCanvas()
    local width, height = canvas:GetSize()
    self:SetSize(width, height)
    self:SetPosition(0.5, 0.5)
    self.layer = self.layer or newLayer(self)
    startLayer(self.layer)
    local function span(y) if y < 0 and y > -height then return 0, width end end
    for _, shape in ipairs(shapes) do
        local function place(north, west)
            return (shape.left - west) / shape.width * width, (north - shape.top) / shape.height * height
        end
        for _, s in ipairs(shape.sections) do
            if s.lines then drawShape(self.layer, s, s.extra or s.after, "TOPLEFT", height / 330, place, span) end
            for _, path in ipairs(s.paths or {}) do
                for i = 1, #path - 3, 2 do
                    addLine(self.layer, Widget.COLORS.onPrimary, "TOPLEFT", path[i] / 100 * width, -path[i + 1] / 100 * height,
                        path[i + 2] / 100 * width, -path[i + 3] / 100 * height, height / 300)
                end
            end
        end
    end
    endLayer(self.layer)
end

-- Each section has an icon, over the quest givers: { id, icon, steps, at, spots, extra, after } from QCG:StepPlaces and
-- QCG:NextPlaces. It is as large as on the minimap, at any zoom.
TheQuestPodStepPinMixin = CreateFromMixins(MapCanvasPinMixin)
local StepPin = TheQuestPodStepPinMixin
local STEP_TEMPLATE = "TheQuestPodStepPinTemplate"

function StepPin:CheckMouseButtonPassthrough(...)
    if InCombatLockdown() then return end
    MapCanvasPinMixin.CheckMouseButtonPassthrough(self, ...)
end

-- It lies over the game's own icon for the quest, which is in the same place.
function StepPin:OnAcquired(section, map)
    self.section, self.map = section, map
    if not pcall(self.UseFrameLevelType, self, "PIN_FRAME_LEVEL_VEHICLE_BELOW_GROUP_MEMBER") then
        self:UseFrameLevelType("PIN_FRAME_LEVEL_AREA_POI", 1)
    end
    self:SetScalingLimits(1, 1, 1)
    self:SetPosition(section.shown.x / 100, section.shown.y / 100)
    drawBadge(self, section.icon, section.after)
end

function StepPin:OnMouseEnter()
    local tip = Widget.Tip
    tip:Start(self, "beside")
    self.title = QCG:SectionTooltip(tip, self.section)
    if self.section.paths then tip:Text("Patrols along the line") end
    tip:Hint("Click: waypoint here")
    tip:Show()
end

function StepPin:OnMouseLeave() Widget.HideTip() end

function StepPin:OnMouseClickAction(button)
    if button ~= "LeftButton" then return end
    QCG:SetWaypoint(self.map, self.section.at.x, self.section.at.y, self.title)
end

local AreaProvider = CreateFromMixins(MapCanvasDataProviderMixin)
function AreaProvider:RemoveAllData()
    if not self:GetMap() then return end
    self:GetMap():RemoveAllPinsByTemplate(AREA_TEMPLATE)
    self:GetMap():RemoveAllPinsByTemplate(STEP_TEMPLATE)
end
function AreaProvider:RefreshAllData()
    if not self:GetMap() then return end
    self:RemoveAllData()
    readArea()
    local map, shapes = self:GetMap():GetMapID(), {}
    local function add(shape) if shape and shape.map == map then shapes[#shapes + 1] = shape end end
    if area and Widget then
        add(area.next) -- under the step
        add(area)
    end
    if #shapes == 0 then return end
    self:GetMap():AcquirePin(AREA_TEMPLATE, shapes)
    for _, shape in ipairs(shapes) do
        for _, s in ipairs(shape.sections) do
            local at = s.shown
            if at.x >= 0 and at.x <= 100 and at.y >= 0 and at.y <= 100 then
                self:GetMap():AcquirePin(STEP_TEMPLATE, s, map)
            end
        end
    end
end
if WorldMapFrame and WorldMapFrame.AddDataProvider then WorldMapFrame:AddDataProvider(AreaProvider) end
QCG.AreaProviderForTest = AreaProvider -- for tools/test

-- On the minimap it moves with you, cut to the minimap's own shape.
local ROW = 2
local YARDS = { -- across the minimap at each zoom, for a client that doesn't say
    outdoor = { [0] = 466.7, 400, 333.3, 266.7, 200, 133.3 },
    indoor = { [0] = 300, 240, 180, 120, 80, 50 },
}
local mini -- its layer
local was = {} -- what the picture was made for
local minis = {} -- the icons' frames; `next`: that of what comes next, under the others
local onMini -- the area on the minimap now; a new one comes when the old one has faded out
local fading = false

local function minimapRadius()
    local ok, yards = pcall(function() return C_Minimap.GetViewRadius() end)
    if ok and type(yards) == "number" and yards > 0 then return yards end
    local sizes = IsIndoors and IsIndoors() and YARDS.indoor or YARDS.outdoor
    return (sizes[Minimap:GetZoom() or 0] or sizes[0]) / 2
end

local function drawMinimap()
    if area ~= onMini and not fading then
        fading = true
        QCG.UI.Anim.Fade(mini.frame, 0, onMini and 0.2 or 0.01, function(frame)
            fading, onMini = false, area
            QCG.UI.Anim.Fade(frame, 1, 0.2)
        end)
    end
    local area = onMini
    local cont, north, west
    if area and Minimap:IsVisible() then cont, north, west = QCG:PlayerWorldPos() end
    local now = cont and area.cont == cont and area or nil
    local after = cont and area.next and area.next.cont == cont and area.next.sections[1] or nil
    if not (now or after) then
        if was.area then
            wipe(was); startLayer(mini); endLayer(mini)
            for _, f in pairs(minis) do f:Hide() end
        end
        return
    end
    local getCVar = C_CVar and C_CVar.GetCVar or GetCVar
    local facing = getCVar and getCVar("rotateMinimap") == "1" and GetPlayerFacing() or 0
    local half, yards = Minimap:GetWidth() / 2, minimapRadius()
    if was.area == area and was.north == north and was.west == west and was.facing == facing and was.half == half and was.yards == yards then return end
    was.area, was.north, was.west, was.facing, was.half, was.yards = area, north, west, facing, half, yards

    local scale, cos, sin = half / yards, math.cos(facing), math.sin(facing)
    local function place(n, w)
        local east, up = (west - w) * scale, (n - north) * scale
        return east * cos + up * sin, up * cos - east * sin
    end
    local round = not GetMinimapShape or GetMinimapShape() == "ROUND"
    local top, bottom = half, -half
    if not round and Minimap.GetHitRectInsets then -- a minimap that isn't as high as it is wide leaves this out
        local _, _, t, b = Minimap:GetHitRectInsets()
        top, bottom = half - math.max(0, t or 0), -half + math.max(0, b or 0)
    end
    local function span(y)
        if round then
            local wide = half * half - y * y
            if wide <= 0 then return end
            wide = math.sqrt(wide)
            return -wide, wide
        end
        if y < top and y > bottom then return -half, half end
    end
    -- As large as on the world map, however large the minimap is made.
    local size = UIParent:GetEffectiveScale() / Minimap:GetEffectiveScale()
    local function icon(i, s, x, y)
        local f = minis[i]
        if not s then
            if f then f:Hide() end
            return
        end
        if not f then
            f = CreateFrame("Frame", nil, mini.frame)
            f:SetFrameLevel(mini.frame:GetFrameLevel() + (i == "next" and 1 or 2))
            f:EnableMouse(false)
            minis[i] = f
        end
        f:SetScale(size)
        f:ClearAllPoints()
        f:SetPoint("CENTER", mini.frame, "CENTER", x / size, y / size)
        drawBadge(f, s.icon, s.after)
        f:Show()
    end
    startLayer(mini)
    -- What comes next is in its place once its icon fits there, with its area. Until then the icon is at the minimap's edge,
    -- on the side to go to.
    local nextX, nextY
    if after then
        nextX, nextY = place(after.at.north, after.at.west)
        local room, t = half - BADGE / 2 * size - 1, 1
        if round then
            t = room / math.max(room, math.sqrt(nextX * nextX + nextY * nextY))
        else
            local up, down = top - (half - room), bottom + (half - room)
            t = math.min(room / math.max(room, math.abs(nextX)), nextY > up and up / nextY or nextY < down and down / nextY or 1)
        end
        nextX, nextY = nextX * t, nextY * t
        if t == 1 and after.lines then drawShape(mini, after, true, "CENTER", ROW, place, span) end
    end
    icon("next", after, nextX, nextY)
    for _, s in ipairs(now and now.sections or {}) do
        if s.lines then drawShape(mini, s, s.extra, "CENTER", ROW, place, span) end
    end
    endLayer(mini)
    for i = 1, math.max(now and #now.sections or 0, #minis) do
        local s = now and now.sections[i]
        local x, y
        if s then
            x, y = place(s.at.north, s.at.west)
            local from, to = span(y)
            if not (from and x > from and x < to) then s = nil end
        end
        icon(i, s, x, y)
    end
end

local updater = CreateFrame("Frame")
local sinceRead, sinceDrawn, broken = 0, 0, false
updater:SetScript("OnUpdate", function(_, elapsed)
    if broken then return end
    sinceRead, sinceDrawn = sinceRead + elapsed, sinceDrawn + elapsed
    if sinceDrawn < 0.04 then return end
    sinceDrawn = 0
    local ok, err = pcall(function()
        if sinceRead >= 0.5 then
            sinceRead = 0
            if readArea() and WorldMapFrame and WorldMapFrame:IsShown() and AreaProvider:GetMap() then AreaProvider:RefreshAllData() end
        end
        if not Minimap then return end
        if not mini then
            local frame = CreateFrame("Frame", nil, Minimap)
            frame:SetAllPoints()
            frame:SetFrameLevel(Minimap:GetFrameLevel() + 1)
            frame:SetAlpha(0)
            mini = newLayer(frame)
        end
        drawMinimap()
    end)
    if not ok then -- told once, not on every frame
        broken = true
        if mini then startLayer(mini); endLayer(mini) end
        geterrorhandler()("The Quest Pod, the current step on the maps: " .. tostring(err))
    end
end)
QCG.AreaForTest = function() readArea(); return area, mini, minis end -- for tools/test

---------------------------------------------------------------------- data provider
local Provider = CreateFromMixins(MapCanvasDataProviderMixin)

QCG.mapStats = { map = nil, givers = 0, pins = 0, refreshes = 0, err = nil }

function Provider:RemoveAllData()
    if self:GetMap() then self:GetMap():RemoveAllPinsByTemplate(PIN_TEMPLATE) end
end

local function refresh(self)
    local stats = QCG.mapStats
    stats.refreshes = stats.refreshes + 1
    self:RemoveAllData()
    if not (QCG.db and QCG.db.mapPins) then return end
    local map = self:GetMap():GetMapID()
    if not byMap then buildIndex() end
    stats.map, stats.givers, stats.pins = map, 0, 0
    for _, giver in pairs(byMap[map] or {}) do
        stats.givers = stats.givers + 1
        local quests, best = giverQuests(giver)
        if #quests > 0 then
            self:GetMap():AcquirePin(PIN_TEMPLATE, giver, quests, best)
            stats.pins = stats.pins + 1
        end
    end
end

function Provider:RefreshAllData()
    if not self:GetMap() then return end
    local ok, err = pcall(refresh, self)
    if not ok then
        QCG.mapStats.err = err
        geterrorhandler()(err)
    end
end

-- Added when the file loads, as QuestCompletist does: the world map is already there.
if WorldMapFrame and WorldMapFrame.AddDataProvider then
    WorldMapFrame:AddDataProvider(Provider)
    QCG.mapProviderAdded = true
end
function QCG:OnLogin()
    if not QCG.mapProviderAdded and WorldMapFrame and WorldMapFrame.AddDataProvider then
        WorldMapFrame:AddDataProvider(Provider)
        QCG.mapProviderAdded = true
    end
end

-- /quest pins: what the map pins last did, to find out why none show.
function QCG:PinReport()
    local s = QCG.mapStats
    print(string.format("|cffffd100The Quest Pod|r pins: provider %s, setting %s, last map %s, givers on it %d, pins placed %d, refreshes %d%s",
        QCG.mapProviderAdded and "added" or "NOT added", QCG.db.mapPins and "on" or "off", tostring(s.map), s.givers, s.pins,
        s.refreshes, s.err and ("|n error: " .. tostring(s.err)) or ""))
end

QCG:OnRefresh(function()
    if WorldMapFrame and WorldMapFrame:IsShown() and Provider:GetMap() then
        Provider:RefreshAllData()
        if AreaProvider:GetMap() then AreaProvider:RefreshAllData() end
    end
end)
