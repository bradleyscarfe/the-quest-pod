--[[ The compass and the radar, a third across the screen and a third down it. The compass's hand points the way to the
waypoint (Nav.lua) and its card turns with you, so straight ahead is up. Who the guide's step has you talk to is under it,
with their portrait. At the one place a step is done, what to do there is on it instead. Where you search for what the step
wants it becomes a radar, and what the step is after that shows up near you is listed under it with its portrait and about how
far away it is. A rare is listed whatever the step is, under the compass too. What it says is under its middle, and the
portraits are under each other; the right side of the widest of it all is a third across the screen. Only the mobs in that
list take the mouse, where a click targets them, and the radar, where a click looks for them by name. ]]--
local ADDON, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local Widget, Anim = QCG.UI.Widget, QCG.UI.Anim
local COLORS, SPACE = Widget.COLORS, Widget.SPACE

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
local SIZE, FACE = 120, 116 -- across, and without half of the ring round it
local LABEL, GAP = 28, SPACE.s12 -- a label's height, and between the face, the label and the list
local ACTION = 64 -- the icon of what to do, on the face
local FADE, SLIDE = 0.25, 12 -- seconds to come and go, and how far it slides down as it does
local SWEEP = 2.4 -- seconds for the radar to go round once
local RUSH, TOLD = 0.6, 2.5 -- seconds it goes round four times as fast after a click, and says that nobody is near
local LOOK, SCAN = 0.05, 0.25 -- seconds between looks at where you are, and at what is near you
local RANGE = 40 -- yards you go from where you last saw a mob before it is out of range
local LINGER = 2 -- seconds a thing to use stays listed after it was last seen, or a mob where the game gives no position
local ROW, PORTRAIT, MOST = 40, 32, 5 -- the list under the radar: a row with the gap under it, its portrait, and how many rows
local RARE_ROW, RARE_DROP = 56, 8 -- a rare's row is taller, and its portrait lower in it: room for the dragon around it
local SLACK = 10 -- how much narrower the list has to get before it closes up: a digit less in a distance doesn't move it
local pi = math.pi

local hud, face, list
local compass, here, radar -- what is on the face: the way to go, what to do there, or what is about
local under -- what the first two have under them: the distance, and who to talk to
local mode -- what it is, or is fading to: "compass", "here", "radar" or nothing
local fight = false -- in one, with mobs in the list: they keep their places, as their buttons can't move
local bearing, turned -- the way to go, from north; the needle's angle on the screen
local swept = 0
local rushUntil, noneUntil = 0, 0 -- after a click on the radar: it goes round faster, and says that it found nobody

---------------------------------------------------------------------- the frame
local function picture(parent, name, color, layer)
    local tex = Widget.CreateTexture(parent, layer or "ARTWORK", 0, MEDIA .. name)
    tex:SetAllPoints(face)
    if color then Widget.SetColor(tex, color) end
    return tex
end

local function part(level)
    local f = CreateFrame("Frame", nil, face)
    f:SetAllPoints(face)
    f:SetFrameLevel(face:GetFrameLevel() + level)
    f:EnableMouse(false)
    f:SetAlpha(0)
    f:Hide()
    return f
end

-- Where the top right corner of it goes, from the top left of the screen.
local function home() return math.floor(UIParent:GetWidth() / 3 + 0.5), -math.floor(UIParent:GetHeight() / 3 + 0.5) end
local function place(up)
    local x, y = home()
    hud:ClearAllPoints()
    hud:SetPoint("TOPRIGHT", UIParent, "TOPLEFT", x, y + up)
end
local function slide(up)
    local x, y = home()
    Anim.Move(hud, x, y + up, FADE)
end

-- A round label, as wide as what it says.
local function newLabel(parent)
    local l = CreateFrame("Frame", nil, parent)
    l:SetHeight(LABEL)
    l:EnableMouse(false)
    Widget.PaintSlices(Widget.AddRound(l, "BACKGROUND", 0, LABEL / 2), COLORS.surface)
    l.text = Widget.CreateText(l, nil, "CENTER")
    l.text:SetPoint("CENTER")
    function l:SetText(text)
        l.text:SetText(text)
        l:SetWidth(2 * math.ceil(l.text:GetStringWidth() / 2) + 2 * SPACE.s12) -- an even number, so its middle is a whole one
    end
    return l
end
QCG.NewLabel = newLabel -- for Guide.lua

local newRow, widenTo
local function create()
    hud = CreateFrame("Frame", "TheQuestPodCompass", UIParent)
    hud:SetFrameStrata("LOW")
    hud:SetSize(1, 1)
    hud:EnableMouse(false)
    hud:SetAlpha(0)
    hud:Hide()
    face = CreateFrame("Frame", nil, hud)
    face:SetSize(SIZE, SIZE)
    face:SetPoint("TOPRIGHT", hud)
    face:EnableMouse(false)
    place(SLIDE)
    local disc = Widget.CreateTexture(face, "BACKGROUND", 0, Widget.DISC)
    disc:SetSize(FACE, FACE)
    disc:SetPoint("CENTER")
    Widget.SetColor(disc, COLORS.surfaceContainer)

    compass, here, radar, under = part(1), part(1), part(1), part(1)
    compass.card = { picture(compass, "CompassMarks", COLORS.outlineVariant), picture(compass, "CompassLetters", COLORS.onSurface) }
    compass.needle = picture(compass, "CompassHand", COLORS.primary, "OVERLAY")
    here.icon = Widget.CreateTexture(here, "ARTWORK", 0, MEDIA .. "Actions")
    here.icon:SetSize(ACTION, ACTION)
    here.icon:SetPoint("CENTER", face)
    Widget.SetColor(here.icon, COLORS.primary)
    under.label = newLabel(under)
    under.label:SetPoint("TOP", face, "BOTTOM", 0, -GAP)
    radar.sweep = picture(radar, "RadarSweep", Widget.WithAlpha(COLORS.primary, 0.25), "BORDER")
    radar.rings = picture(radar, "RadarRings", COLORS.outlineVariant)
    local you = Widget.CreateTexture(radar, "OVERLAY", 0, Widget.DISC) -- in the middle
    you:SetSize(6, 6)
    you:SetPoint("CENTER", face)
    Widget.SetColor(you, COLORS.primary)
    radar.hint = newLabel(radar)
    radar.hint:SetPoint("TOP", face, "BOTTOM", 0, -GAP)
    radar.hint:Hide()
    local rim = part(2)
    rim:SetAlpha(1)
    rim:Show()
    picture(rim, "CompassRing", COLORS.onSurfaceVariant)

    list = CreateFrame("Frame", nil, hud) -- as wide as its widest row
    list:SetHeight(1)
    list:EnableMouse(false)
    widenTo(1)
    under.person = newRow(under)
    under.person:Hide()
    for _, event in ipairs({ "DISPLAY_SIZE_CHANGED", "UI_SCALE_CHANGED" }) do hud:RegisterEvent(event) end
    hud:SetScript("OnEvent", function() place(mode and 0 or SLIDE) end)
end

local function fade(frame, to, seconds)
    if to > 0 then frame:Show() end
    Anim.Fade(frame, to, seconds or FADE, to == 0 and function(f) f:Hide() end or nil)
end

---------------------------------------------------------------------- what is near you
-- The game names what is near you in three ways: nameplates, the units you look at yourself, and (for rares
-- and treasure only) the marks it puts on the minimap. The radar looks at all of them.
local plates = {} -- the units with a nameplate now
local LOOKED_AT = { "target", "mouseover", "focus", "softenemy", "softfriend", "softinteract",
    "party1target", "party2target", "party3target", "party4target" }
-- The game can keep what it says about a unit from addons (in some fights). Then it is as if it wasn't there.
local function readable(value)
    if issecretvalue and issecretvalue(value) then return nil end
    return value
end

-- What the game's id for one mob or object says it is, as WantedNear has it: "n" or "o" and its number.
local KINDS = { Creature = "n", Vehicle = "n", GameObject = "o" }
local function whatIs(guid)
    guid = readable(guid)
    if type(guid) ~= "string" then return end
    local kind, _, _, _, _, id = strsplit("-", guid)
    return KINDS[kind] and id and KINDS[kind] .. id, guid
end

-- The game doesn't tell an addon how far a mob is, only whether it is in range of an item, whether you have that
-- item or not. So these, each with the yards it reaches, say between which two of them it is.
local REACHES = { { 5, 8149 }, { 10, 17626, 10699 }, { 20, 10645, 21519 }, { 25, 13289 }, { 30, 17202, 835, 7734 }, { 35, 18904 }, { 40, 18640 } }
local PLATES, REACH = { "nameplateShowEnemies", "nameplateShowAll" }, "nameplateMaxDistance"
local BEYOND = 60 -- counts as this far when it is out of range of them all
local SEEN = 100 -- yards: no further than this, as the game doesn't know of a mob beyond it
local function yardsNow() return C_CVar and tonumber(C_CVar.GetCVar(REACH)) end
local function yardsTo(unit)
    -- In a fight the game refuses the question for what you can't attack.
    if not (C_Item and C_Item.IsItemInRange) or readable(UnitCanAttack("player", unit)) ~= true then return end
    local answered = false
    for _, reach in ipairs(REACHES) do
        for i = 2, #reach do
            local is = readable(C_Item.IsItemInRange(reach[i], unit))
            if is then return reach[1] end
            answered = answered or is == false
        end
    end
    return answered and BEYOND or nil
end

-- A mark on the minimap has a place.
local function yardsToMark(mark)
    local map = C_Map.GetBestMapForUnit("player")
    local at = map and C_VignetteInfo.GetVignettePosition and readable(C_VignetteInfo.GetVignettePosition(mark, map))
    local x, y = nil, nil
    if at then x, y = readable(at.x), readable(at.y) end
    local pc, pn, pw = QCG:PlayerWorldPos()
    if not (x and y and pc) then return end
    local cont, north, west = QCG:WorldPos(map, x * 100, y * 100)
    return cont and QCG:Yards(pc, pn, pw, cont, north, west)
end

-- What is about: [guid] = { id, guid, where, when and how far off you last saw it, plate = its nameplate now }.
local known, seen = {}, 0 -- and how many there have been
-- On the screen, nearest first: { id, guid, strength = 0 to 1, open = 0 to 1 of its height, leaving, fixed = in the
-- list since the fight began, slide = yet to go to its new place }; and the ones to use again.
local rows, spare = {}, {}
local function isMob(u) return u.id:sub(1, 1) == "n" end
local function isRare(u) return isMob(u) and QCG.Rares ~= nil and QCG.Rares[tonumber(u.id:sub(2))] ~= nil end

-- How far under the face the list starts: under what the compass says and who you are to talk to, when it is that.
local WHO = GAP + LABEL + GAP -- and that is this far
local function dropGoal() return mode == "radar" and GAP or WHO + (under.person:IsShown() and ROW or 0) end
local function dropTo(y)
    list.drop = y
    list:ClearAllPoints()
    list:SetPoint("TOPRIGHT", hud, "TOPRIGHT", 0, -SIZE - y)
    under.person:ClearAllPoints() -- its portrait is over those of the list, and it stays where it is
    under.person:SetPoint("TOPLEFT", list, "TOPLEFT", 0, y - WHO)
end
local function dropping(l, t) dropTo(l.dropFrom + (l.goal - l.dropFrom) * t) end
local function hang()
    local goal = dropGoal()
    if fight or goal == list.goal then return end
    list.goal, list.dropFrom = goal, list.drop or goal
    if #rows == 0 then
        Anim.Stop(list, "drop")
        dropTo(goal)
    else
        Anim.Tween(list, "drop", Anim.MOVE, dropping)
    end
end

-- Whether the rows have to stay as they are: in a fight the buttons can't move along, and under the mouse you would
-- click another one than you meant to.
local function held() return fight or QCG.OnRadarButton and QCG.OnRadarButton() or false end

-- The list is as wide as its widest row, with who to talk to, so that one ends at the right. It gets there gliding, but not
-- while there is nothing in it yet.
function widenTo(wide)
    list.wide = wide
    list:SetWidth(wide)
end
local function widening(l, t) widenTo(l.wideFrom + (l.wideGoal - l.wideFrom) * t) end
local function rowWidth(r) return (r.bare and 0 or PORTRAIT + GAP) + r.label:GetWidth() end
local function widen(at_once)
    if held() then return end
    local goal, shown = 0, not at_once and (#rows > 0 or list.who)
    list.who = mode ~= "radar" and under.person:IsShown() or false
    if list.who then goal = rowWidth(under.person) end
    for _, r in ipairs(rows) do if not r.leaving then goal = math.max(goal, rowWidth(r)) end end
    local was = list.wideGoal or 0
    if goal == 0 or goal <= was and goal > was - SLACK and shown then return end
    list.wideGoal, list.wideFrom = goal, list.wide
    if shown then
        Anim.Tween(list, "wide", Anim.MOVE, widening)
    else
        Anim.Stop(list, "wide")
        widenTo(goal)
    end
end

-- Moves the face to the left as far as what is under its middle is wider than it, so that ends at the right instead.
local function shifting(f, t)
    f.shift = f.shiftFrom + (f.shiftGoal - f.shiftFrom) * t
    f:SetPoint("TOPRIGHT", hud, "TOPRIGHT", -f.shift, 0)
end
local function shift(at_once)
    local words = mode ~= "radar" and under.label or radar.hint:IsShown() and radar.hint
    local goal = words and math.max(0, (words:GetWidth() - SIZE) / 2) or 0
    if goal == face.shiftGoal and not at_once then return end
    face.shiftFrom, face.shiftGoal = face.shift or goal, goal
    if at_once then
        Anim.Stop(face, "shift")
        shifting(face, 1)
    else
        Anim.Tween(face, "shift", Anim.MOVE, shifting)
    end
end

-- Puts the rows under each other, as far open as each is, their portraits in a column.
local function arrange()
    local y = 0
    for _, r in ipairs(rows) do
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -y - r.slide)
        r:SetAlpha(r.strength)
        y = y + r.tall * r.open
    end
end

-- A rare has a silver dragon curled around the outside of its portrait instead of a ring (tools/media/make_dragon.py, which has
-- these sizes too).
local DRAGON = 56
local function setRare(r, rare)
    r.tall, r.drop = rare and RARE_ROW or ROW, rare and RARE_DROP or 0
    r:SetHeight(r.tall)
    r.ring:SetPoint("TOPLEFT", 0, -r.drop)
    if rare and not r.dragon then
        r.dragon = Widget.CreateTexture(r, "OVERLAY", 0, MEDIA .. "RareDragon")
        r.dragon:SetSize(DRAGON, DRAGON)
        r.dragon:SetPoint("CENTER", r.ring)
    end
    if r.dragon then r.dragon:SetShown(rare) end
    Widget.SetColor(r.ring, rare and COLORS.surface or COLORS.onSurfaceVariant)
end

function newRow(parent)
    local r = CreateFrame("Frame", nil, parent)
    r:SetWidth(1) -- its height is for setRare
    r:EnableMouse(false)
    r.ring = Widget.CreateTexture(r, "BACKGROUND", 0, Widget.DISC)
    r.ring:SetSize(PORTRAIT, PORTRAIT)
    r.portrait = r:CreateTexture(nil, "ARTWORK") -- the game draws portraits round
    r.portrait:SetPoint("TOPLEFT", r.ring, 2, -2)
    r.portrait:SetPoint("BOTTOMRIGHT", r.ring, -2, 2)
    local mask = r.CreateMaskTexture and r:CreateMaskTexture()
    if mask then -- where it doesn't
        mask:SetTexture(Widget.DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(r.portrait)
        r.portrait:AddMaskTexture(mask)
    end
    r.back = Widget.CreateTexture(r, "BORDER", 0, Widget.DISC)
    r.back:SetPoint("TOPLEFT", r.ring, 2, -2)
    r.back:SetPoint("BOTTOMRIGHT", r.ring, -2, 2)
    Widget.SetColor(r.back, COLORS.surfaceContainerHighest)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(Widget.ICON_SIZE, Widget.ICON_SIZE)
    r.icon:SetPoint("CENTER", r.ring)
    Widget.SetColor(r.icon, COLORS.onSurfaceVariant)
    r.label = newLabel(r)
    r.label:SetPoint("LEFT", r.ring, "RIGHT", GAP, 0)
    setRare(r, false)
    return r
end

local function opening(r, t)
    r.strength = r.from + ((r.leaving and 0 or 1) - r.from) * t
    r.open = r.fixed and 1 or r.strength
    arrange()
end

local function sliding(r, t)
    r.slide = r.slideFrom * (1 - t)
    arrange()
end

-- Puts the nearest first. `place`: [guid] = its place among what is about.
local function sort(place)
    if held() then return end
    local was, y = {}, 0
    for i, r in ipairs(rows) do
        -- One on its way out stays where it is: behind the one before it.
        r.place = r.leaving and (i > 1 and rows[i - 1].place or 0) or place[r.guid]
        r.order, was[r] = i, y + r.slide
        y = y + r.tall * r.open
    end
    table.sort(rows, function(a, b)
        if a.place ~= b.place then return a.place < b.place end
        return a.order < b.order
    end)
    y = 0
    for i, r in ipairs(rows) do
        if r.order ~= i then
            r.slideFrom = was[r] - y
            r.slide = r.slideFrom
            Anim.Tween(r, "slide", Anim.MOVE, sliding)
        end
        y = y + r.tall * r.open
    end
end

local function gone(r)
    if r.fixed then return end -- its place stays empty until the fight is over
    for i, other in ipairs(rows) do
        if other == r then table.remove(rows, i); break end
    end
    r:Hide()
    spare[#spare + 1] = r
    arrange()
end

local function leave(r)
    if r.leaving then return end
    r.leaving, r.from = true, r.strength
    Anim.Tween(r, "open", Anim.MOVE, opening, nil, gone)
end

-- `unit`: to tell how far it is by, or a `mark` on the minimap.
local function found(id, guid, unit, mark)
    local u = known[guid]
    if not u then
        seen = seen + 1
        u = { id = id, guid = guid, order = seen }
        u.rare = isRare(u)
        known[guid] = u
    end
    u.mark = mark or u.mark
    u.cont, u.north, u.west = QCG:PlayerWorldPos()
    u.at, u.moved, u.unit = GetTime(), 0, unit or u.unit
    u.yards = unit and yardsTo(unit) or mark and yardsToMark(mark) or u.yards
    if unit and plates[unit] then u.plate = unit end
end

-- About how far away a mob is, as far as the game says: one with a nameplate is no further than those reach. Of a rare it
-- is only told when it is known better than that.
local function within(u)
    if not isMob(u) then return "" end
    local yards = (u.yards ~= BEYOND or u.mark) and u.yards
        or not u.rare and (u.plate and math.max(yardsNow() or 0, REACHES[#REACHES][1]) or SEEN)
    return yards and ", within " .. math.max(5, math.ceil(math.max(yards, u.moved) / 5) * 5) .. " yd" or ""
end

-- Its row: the one it has, or a new one. Its portrait needs a unit; until there is one it has the guide's icon.
local function enlist(u)
    local r
    for _, other in ipairs(rows) do if other.guid == u.guid then r = other end end
    if not r and fight then -- in the place, and under the button, of one of its kind that died
        for _, other in ipairs(rows) do if not r and other.fixed and other.leaving and other.id == u.id then r = other end end
    end
    if not r then
        r = table.remove(spare) or newRow(list)
        r.strength, r.open, r.from, r.leaving, r.fixed, r.slide = 0, 0, 0, true, nil, 0
        rows[#rows + 1] = r
        r:Show()
    end
    if r.guid ~= u.guid then
        r.id, r.guid, r.drawn = u.id, u.guid, nil
        local number = tonumber(u.id:sub(2))
        r.name = isMob(u) and QCG:NpcName(number) or QCG:ObjectName(number)
        r.portrait:Hide()
        QCG.SetGuideIcon(r.icon, u.rare and "rare" or isMob(u) and "kill" or "use")
        setRare(r, u.rare)
        r.icon:Show()
    end
    local says = r.name .. within(u)
    if r.says ~= says then
        r.says = says
        r.label:SetText(says)
        arrange()
    end
    if u.unit and isMob(u) and not r.drawn then
        SetPortraitTexture(r.portrait, u.unit)
        r.portrait:Show()
        r.icon:Hide()
        r.drawn = true
    end
    if r.leaving then
        r.leaving, r.from = nil, r.strength
        Anim.Tween(r, "open", Anim.MOVE, opening)
    end
end

-- In a fight the rows and their buttons can't move: when one goes, the next of the same kind takes its place, as the button
-- there targets those just as well. Only between two kinds a place can stay empty until the fight is over.
local function closeUp()
    for i, r in ipairs(rows) do
        for j = i + 1, r.leaving and r.fixed and #rows or 0 do
            local other = rows[j]
            local u = not other.leaving and other.id == r.id and known[other.guid]
            if u then
                leave(other)
                other.guid = nil
                enlist(u)
                break
            end
        end
    end
end

-- Calls fn(id, guid, unit, dead, mark) for everything near you that is in `wanted`. A mark has no unit.
function QCG:EachNear(wanted, fn)
    local function look(unit)
        local id, guid = whatIs(UnitGUID(unit))
        if id and wanted[id] then fn(id, guid, unit, readable(UnitIsDead(unit)) or false) end
    end
    for unit in pairs(plates) do look(unit) end
    for _, unit in ipairs(LOOKED_AT) do look(unit) end
    for _, mark in ipairs(C_VignetteInfo and readable(C_VignetteInfo.GetVignettes()) or {}) do
        local info = readable(C_VignetteInfo.GetVignetteInfo(mark))
        local id, guid = whatIs(info and info.objectGUID)
        if id and wanted[id] and readable(info.onMinimap) then fn(id, guid, nil, readable(info.isDead) or false, mark) end
    end
end

-- Whether one is still about. The game doesn't say when a mob you only looked at walks off or goes out of sight, so
-- it counts as there until it is dead or you have gone some way from where you saw it.
local function about(u)
    local cont, north, west = QCG:PlayerWorldPos()
    if not (isMob(u) and cont and u.cont) then return GetTime() - u.at <= LINGER end
    local yards = QCG:Yards(cont, north, west, u.cont, u.north, u.west)
    u.moved = yards or 0 -- at least about as far off as you have gone since
    return yards ~= nil and yards <= RANGE
end

-- Lays the buttons (Buttons.lua) over the mobs in the list, once they are in their places, to target them, and over
-- the radar, to look for more. That one goes when a fight is `starting`.
local function cover(starting)
    if fight or not QCG.CoverRadar then return end
    local over = {}
    for _, r in ipairs(mode and list.drop == list.goal and list.wide == list.wideGoal and rows or {}) do
        local left, top = r:GetLeft(), r:GetTop()
        if left and top and not r.leaving and r.open == 1 and r.slide == 0 and isMob(r) then
            over[#over + 1] = { row = r, unit = known[r.guid] and known[r.guid].plate, name = QCG:NpcName(tonumber(r.id:sub(2))),
                left = left, top = top - r.drop, width = rowWidth(r), height = PORTRAIT }
        end
    end
    QCG:CoverRadar(over)
    local names, had = {}, {}
    for id in pairs(mode == "radar" and not starting and QCG:WantedNear() or {}) do
        local name = id:sub(1, 1) == "n" and QCG:NpcName(tonumber(id:sub(2)))
        if name and not had[name] then had[name] = true; names[#names + 1] = name end
    end
    table.sort(names)
    local left, top = face:GetLeft(), face:GetTop()
    if left and top then QCG:CoverScan(names, left, top, SIZE) end
end

-- A click that found nobody: it is not there any more, or not near enough to target. One the game still marks on
-- the minimap stays.
function QCG.RadarMissed(r)
    if known[r.guid] and known[r.guid].mark then return end
    known[r.guid] = nil
    leave(r)
end

-- Everything about, rares before the rest and then nearest first, those as near as each other in the order they came.
local function nearest()
    local out = {}
    for _, u in pairs(known) do
        u.far = math.max(u.yards or BEYOND, u.moved)
        out[#out + 1] = u
    end
    table.sort(out, function(a, b)
        if a.rare ~= b.rare then return a.rare end
        if a.far ~= b.far then return a.far < b.far end
        return a.order < b.order
    end)
    return out
end

-- What to list: what the step is after under the radar, and any rare.
local function wantedNow()
    local wanted = mode == "radar" and QCG:WantedNear() or {}
    return setmetatable(wanted, { __index = QCG.db.radarRares and QCG.RarePrey and QCG:RarePrey() or nil })
end

-- `keep`: leave the buttons as they are.
local function scan(keep)
    local wanted = mode and wantedNow() or nil
    for _, u in pairs(known) do u.unit, u.plate, u.mark = nil, nil, nil end -- a unit can be another one by now
    if wanted then
        QCG:EachNear(wanted, function(id, guid, unit, dead, mark) if dead then known[guid] = nil else found(id, guid, unit, mark) end end)
    end
    for guid, u in pairs(known) do
        if not (wanted and wanted[u.id] and about(u)) then known[guid] = nil end
    end
    -- The nearest few are listed; the ones that are, stay while the rows have to.
    local near, place, listed, n = nearest(), {}, {}, 0
    for i, u in ipairs(near) do place[u.guid] = i end
    for _, r in ipairs(held() and rows or {}) do
        if known[r.guid] and not r.leaving then listed[r.guid], n = true, n + 1 end
    end
    for _, u in ipairs(near) do
        if n < MOST and not listed[u.guid] then listed[u.guid], n = true, n + 1 end
    end
    for i = #rows, 1, -1 do
        if not listed[rows[i].guid] then leave(rows[i]) end
    end
    if fight then closeUp() end
    for _, u in ipairs(near) do if listed[u.guid] then enlist(u) end end
    sort(place)
    local off = C_CVar and (C_CVar.GetCVar("nameplateShowEnemies") == "0" or C_CVar.GetCVar("nameplateShowAll") == "0")
    local none = GetTime() < noneUntil
    radar.hint:SetText(none and "None near" or "Turn on enemy nameplates")
    radar.hint:SetShown(#rows == 0 and (none or off) or false)
    widen()
    shift()
    if not keep then cover() end
end

-- The click on the radar has targeted one, or nobody new: into the list with it, before it looks for the next.
function QCG.ScanHit()
    if mode == "radar" then scan(true) end
end

function QCG.RadarPressed()
    rushUntil = GetTime() + RUSH
    C_Timer.After(0.3, function()
        if mode == "radar" and #rows == 0 then noneUntil = GetTime() + TOLD end
    end)
end

---------------------------------------------------------------------- nameplates
-- A mob without a nameplate is only there for an addon once you point at it, and the game may be set to give
-- them one only in a fight, or never. So they are kept on, and as far as the game lets them reach: from when you log
-- in, and again when something turns them off. Not in a fight, when the game doesn't let an addon set this.
local FURTHEST = { 100, 60, 41 } -- yards to try: what the game allows differs, and it doesn't say
local KEEP = 1 -- seconds between looks at whether they are still on
local reach -- how far they turned out to go

local function tendPlates()
    local db = QCG.db
    if not (C_CVar and C_CVar.SetCVar and db) or InCombatLockdown() then return end
    if not db.radarPlates then -- turned off: as you had them before
        for name, was in pairs(db.platesWere or {}) do C_CVar.SetCVar(name, was) end
        db.platesWere, reach = nil, nil
        return
    end
    local were = db.platesWere or {}
    local function set(name, value)
        were[name] = were[name] or C_CVar.GetCVar(name)
        db.platesWere = were
        pcall(C_CVar.SetCVar, name, tostring(value))
    end
    for _, name in ipairs(PLATES) do
        if C_CVar.GetCVar(name) == "0" then set(name, 1) end
    end
    if yardsNow() and (not reach or yardsNow() < reach) then
        for _, yards in ipairs(FURTHEST) do
            if yardsNow() < yards then set(REACH, yards) end
            if yardsNow() >= yards then break end
        end
        reach = yardsNow()
    end
end

-- A fight: whatever is moving is put where it was going, and the buttons over it.
local function fightStarts()
    if not mode then return end
    Anim.Stop(hud, "move")
    place(0)
    Anim.Stop(list, "drop")
    dropTo(list.goal)
    Anim.Stop(list, "wide")
    widenTo(list.wideGoal or list.wide)
    for i = #rows, 1, -1 do
        local r = rows[i]
        Anim.Stop(r, "open")
        Anim.Stop(r, "slide")
        r.strength, r.open, r.slide = 1, 1, 0
        if r.leaving then gone(r) end
    end
    arrange()
    cover(true)
    fight = #rows > 0
    for _, r in ipairs(rows) do r.fixed = true end
end
local function closing(r, t)
    r.open = 1 - t
    arrange()
end
local function fightEnds()
    fight = false
    for _, r in ipairs(rows) do
        r.fixed = nil
        if r.leaving then
            r.strength = 0
            Anim.Tween(r, "open", Anim.MOVE, closing, nil, gone)
        end
    end
end

local events = CreateFrame("Frame")
local on = {
    NAME_PLATE_UNIT_ADDED = function(unit) plates[unit] = true end,
    NAME_PLATE_UNIT_REMOVED = function(unit)
        plates[unit] = nil
        local id, guid = whatIs(UnitGUID(unit))
        if id and readable(UnitIsDead(unit)) then known[guid] = nil end
    end,
    PLAYER_REGEN_DISABLED = fightStarts,
    PLAYER_REGEN_ENABLED = function()
        fightEnds()
    end,
}
for event in pairs(on) do events:RegisterEvent(event) end
events:SetScript("OnEvent", function(_, event, ...) on[event](...) end)

---------------------------------------------------------------------- who to talk to
-- The game draws the portrait of someone near you, and of anyone else by the number of what they look like. That number it
-- only gives for a model it has loaded.
local looks, model = {}, nil -- [npc] = the number, or false while it isn't known
local function lookOf(npc)
    if looks[npc] == nil and SetPortraitTextureFromCreatureDisplayID then
        looks[npc] = false
        pcall(function()
            if not model then
                model = CreateFrame("PlayerModel", nil, UIParent)
                model:SetSize(1, 1)
                model:SetPoint("TOPLEFT", UIParent, "TOPLEFT")
                model:SetAlpha(0)
            end
            model.npc = npc
            model:Show()
            model:SetCreature(npc)
        end)
    end
    if model and model.npc == npc and not looks[npc] then
        local ok, number = pcall(model.GetDisplayInfo, model)
        if ok and type(number) == "number" and number > 0 then
            looks[npc], model.npc = number, nil
            model:Hide()
        end
    end
    return looks[npc] or nil
end

-- Their name as the guide has it, under the distance, and their portrait as soon as there is one.
local function tellWho()
    local r, t, now = under.person, QCG:GetTarget(), GetTime()
    local name, npc = t and t.person, t and t.npc
    if fight and (name ~= nil) ~= r:IsShown() then return end -- the list under it can't make room now
    if r.name ~= name or r.npc ~= npc then
        r.name, r.npc, r.drawn, r.again = name, npc, false, 0
        for _, piece in ipairs({ r.ring, r.back, r.portrait, r.icon }) do piece:Hide() end
        r.label:ClearAllPoints()
        r.label:SetPoint("LEFT", r.ring) -- without a portrait it is the name alone
        r.bare = true
        r.label:SetText(name or "")
        r:SetShown(name ~= nil)
    end
    if not npc or r.drawn or now < r.again then return end
    r.again = now + SCAN
    QCG:EachNear({ ["n" .. npc] = true }, function(_, _, unit)
        if unit and not r.drawn then
            SetPortraitTexture(r.portrait, unit)
            r.drawn = true
        end
    end)
    local look = not r.drawn and lookOf(npc)
    if look then
        SetPortraitTextureFromCreatureDisplayID(r.portrait, look)
        r.drawn = true
    end
    if r.drawn then
        for _, piece in ipairs({ r.ring, r.back, r.portrait }) do piece:Show() end
        r.label:ClearAllPoints()
        r.label:SetPoint("LEFT", r.ring, "RIGHT", GAP, 0)
        r.bare = nil
    end
end

-- Media/Actions.tga: the icons as large as the face has them, cells of 128, 4 to a row, in the order of these names
-- (tools/media/make_dial.py draws them, and reads the names here). What isn't there has the small drawing.
local ACTIONS = [[ accept turnin talk use fly boat zeppelin tram buy loot flag goto ]]
local ALIAS = { explore = "flag", place = "flag", skycutter = "zeppelin" }
local cells, n = {}, 0
for name in ACTIONS:gmatch("%S+") do cells[name], n = { n % 4, math.floor(n / 4) }, n + 1 end
local function setAction(name)
    if here.name == name then return end
    here.name = name
    local cell = cells[ALIAS[name] or name]
    if not cell then return QCG.SetGuideIcon(here.icon, name) end
    here.icon:SetTexture(MEDIA .. "Actions")
    here.icon:SetTexCoord(cell[1] / 4, (cell[1] + 1) / 4, cell[2] / 4, (cell[2] + 1) / 4)
end

---------------------------------------------------------------------- what it shows
-- Asks Nav.lua where to go, and shows that: the compass, what to do here, the radar, or nothing.
local function look()
    local want, yards, way, words, icon = QCG:Heading()
    if fight then -- the buttons over the list can't be moved or taken away in one
        if not want or (want == "radar") ~= (mode == "radar") then want = mode end
    elseif want ~= "radar" and QCG.db.arrow then
        -- The radar stays for the mobs in its list, until they are dead or out of range. The compass has room for a
        -- rare, but without anywhere to go it takes the radar to show one.
        local listed = not want and QCG.RareAbout and QCG:RareAbout()
        for _, r in ipairs(mode == "radar" and rows or {}) do
            if not r.leaving and isMob(r) then listed = listed or isRare(r) ~= (want ~= nil) end
        end
        if listed then want = "radar" end
    end
    local was = mode
    if want ~= mode then
        if want and not hud then create() end
        if want then
            for name, f in pairs({ compass = compass, here = here, radar = radar, under = under }) do
                local on = name == want or name == "under" and want ~= "radar"
                if mode then
                    if on ~= f.on then fade(f, on and 1 or 0) end
                else -- it comes with the right one in it
                    Anim.Stop(f, "fade")
                    f:SetAlpha(on and 1 or 0)
                    f:SetShown(on)
                end
                f.on = on
            end
            if not mode then
                fade(hud, 1)
                slide(0)
            end
            if want == "compass" then turned = nil end
        else
            fade(hud, 0)
            slide(SLIDE)
        end
        mode = want
    end
    if mode and mode ~= "radar" and (yards or words) then
        if mode == "compass" then
            bearing = way
            compass.needle:SetShown(way ~= nil)
        else
            setAction(icon)
        end
        under.label:SetText(words or string.format("%d yd", yards))
        tellWho()
    end
    if mode ~= was then
        hang()
        shift(not was)
        widen(not was)
        scan()
    elseif mode and mode ~= "radar" then
        hang()
        widen()
        shift()
    end
end
function QCG:UpdateCompass() look() end

-- The angle from `a` to `b` the short way round.
local function apart(a, b) return (b - a + pi) % (2 * pi) - pi end

local sinceLook, sinceScan, sinceKept = 0, 0, KEEP
events:SetScript("OnUpdate", function(_, elapsed)
    sinceLook, sinceScan, sinceKept = sinceLook + elapsed, sinceScan + elapsed, sinceKept + elapsed
    if sinceLook >= LOOK then
        sinceLook = 0
        look()
    end
    local due = sinceScan >= SCAN
    if due then sinceScan = 0 end
    if sinceKept >= KEEP then
        sinceKept = 0
        tendPlates()
    end
    if not (hud and hud:IsShown()) then return end
    if due then scan() end
    -- Bearing and facing both count anticlockwise from north, as a texture's rotation does.
    local facing = GetPlayerFacing() or 0
    if compass:IsShown() then
        for _, tex in ipairs(compass.card) do tex:SetRotation(-facing) end
        if bearing then
            local goal = bearing - facing
            turned = turned and turned + apart(turned, goal) * math.min(1, elapsed * 10) or goal
            compass.needle:SetRotation(turned)
        end
    end
    if radar:IsShown() then
        swept = (swept + elapsed / SWEEP * (GetTime() < rushUntil and 4 or 1)) % 1
        radar.sweep:SetRotation(-swept * 2 * pi)
    end
end)
QCG.CompassForTest = function() return mode, rows, hud, compass, radar, under, here end -- for tools/test
