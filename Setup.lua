--[[ The guide setup, the only place a guide is started. In steps: the kind of guide, what it does and takes in
(QCG.OPTIONS), the dungeons for dungeon levelling, and where to begin, with what fits your level best. What it can
recommend is worked out in Modes.lua. For the guide of one dungeon it is only the list of them: a click starts it. The kind of guide you have only changes at the last step; the options and the
dungeons are kept as you tick them. ]]--
local _, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local Widget = QCG.UI.Widget
local COLORS, SPACE = Widget.COLORS, Widget.SPACE

local WIDTH, HEIGHT = Widget.MEDIUM_WIDTH, Widget.WINDOW_HEIGHT
local INNER, STEPS = WIDTH - 2 * (Widget.PAD + Widget.LINE), 20 -- STEPS: how tall their names are, over the page
local TOP = STEPS + SPACE.s16
local BODY = HEIGHT - 2 * Widget.LINE - Widget.HEADER_HEIGHT - Widget.PAD - Widget.ACTIONS_HEIGHT - TOP
local BEST = 4 -- so many zones or dungeons are recommended

---------------------------------------------------------------------- what is chosen so far
local frame, strip, nextButton, startButton, backButton
local pages = {}
local draft = { step = 1 } -- mode, step (a number), key (where to begin), best (the recommended ones)
local search -- for the levelling guide's zones

local NAMES = { mode = "Guide", options = "Options", dungeons = "Dungeons", zone = "Where to begin", single = "Dungeon" }
local function steps()
    if draft.mode == "single" then return { "mode", "single" } end
    if draft.mode == "dungeon" then return { "mode", "options", "dungeons", "zone" } end
    return { "mode", "options", "zone" }
end
local show -- further down: draws the step you are at

---------------------------------------------------------------------- 1: the kind of guide
local ICONS = { complete = "map", dungeon = "dungeon", single = "dungeon", level = "level" }
-- A line for what isn't there yet: faint, and nothing happens under the mouse.
local function addOff(list, opts)
    local item = list:Add(opts)
    local paint = item.PaintContent
    function item:PaintContent(content, quiet)
        paint(self, Widget.WithAlpha(content, Widget.OPACITY.off), Widget.WithAlpha(quiet, Widget.OPACITY.off))
    end
    item:SetWords(opts.title, opts.note)
end
local function createModes(page)
    local list = Widget.Items:New(page, INNER)
    list:SetPoint("TOPLEFT")
    for _, mode in ipairs(QCG.MODES) do
        list:Add({ title = mode.text, note = mode.tip, icon = ICONS[mode.value], large = true, onClick = function()
            draft.mode, draft.key = mode.value, nil
            show()
        end }).mode = mode.value
    end
    addOff(list, { title = "Endgame", note = "Coming later.", icon = "rare", large = true })
    list:Layout()
    page.Refresh = function()
        for _, item in ipairs(list.items) do
            item.selected = item.mode == draft.mode
            item:Paint()
        end
    end
end

---------------------------------------------------------------------- 2: what it does and takes in
local function createOptions(page)
    page.boxes = {}
    local y = 0
    for _, option in ipairs(QCG.OPTIONS) do
        local box = Widget.CheckBox:New(page, { label = option.label, note = option.setup or option.tip, width = INNER, onToggle = function(on)
            QCG.db.options[draft.mode][option.key] = on
            QCG:Invalidate()
        end })
        box:SetPoint("TOPLEFT", 0, -y)
        y = y + box:GetHeight() + SPACE.s16
        page.boxes[option.key] = box
    end
    page.Refresh = function(self)
        for key, box in pairs(self.boxes) do box:SetChecked(QCG.db.options[draft.mode][key]) end
    end
end

---------------------------------------------------------------------- 3: the dungeons
-- A line for each: the name, the level the guide goes there, and how many of its quests are done.
local COLUMNS = {
    { key = "name", title = "Name", sort = true },
    { key = "level", title = "Level", width = 88, right = true, sort = true },
    { key = "done", title = "Quests done", width = 128, right = true, sort = true },
}
-- how: height, headings, onClick(entry), check = with a check box; finished = one of which all is done can't be picked.
local function createTable(page, how)
    local by, down = "level", false
    local dungeons = Widget.Table:New(page, { width = INNER, height = how.height, columns = COLUMNS, headings = how.headings, under = SPACE.s16,
        onSort = function(key, back)
            by, down = key, back
            page:Refresh()
        end,
        onClick = function(row) if row.clickable then how.onClick(row.entry) end end,
        createRow = function(row)
            if how.check then
                row.check = Widget.CreateCheck(row.cells.name)
                row.check:SetPoint("LEFT")
            end
            row.name = Widget.CreateText(row.cells.name)
            if row.check then row.name:SetPoint("LEFT", row.check, "RIGHT", SPACE.s8, 0) else row.name:SetPoint("LEFT") end
            for _, key in ipairs({ "level", "done" }) do
                row[key] = Widget.CreateText(row.cells[key], nil, "RIGHT")
                row[key]:SetPoint("RIGHT")
            end
            function row:PaintContent(content, quiet)
                for _, key in ipairs({ "name", "level", "done" }) do Widget.SetTextColor(self[key], self.clickable == false and quiet or content) end
            end
        end,
        updateRow = function(row, d)
            local over = how.finished and d.done == d.quests
            row.clickable = not over
            if row.check then row.check:SetOn(d.chosen) end
            row.name:SetText(d.name)
            row.level:SetText(d.level)
            row.done:SetText(over and "All done" or d.done .. " of " .. d.quests)
        end })
    -- Puts dungeons in order; they come easiest first, which also settles what is the same.
    function dungeons:Sort(list)
        for i, d in ipairs(list) do d.at = i end
        if by ~= "level" or down then
            table.sort(list, function(a, b)
                if a[by] ~= b[by] then
                    if down then a, b = b, a end
                    return a[by] < b[by]
                end
                return a.at < b.at
            end)
        end
        self:ShowSort(by, down)
        return list
    end
    return dungeons
end

-- Those of a guide through several, which you tick.
local function createDungeons(page)
    local title = Widget.CreateText(page, "ThePodFontTitle")
    title:SetPoint("LEFT", page, "TOPLEFT", 0, -Widget.CONTROL_HEIGHT / 2)
    title:SetText("Dungeons and raids")
    local last
    for i, text in ipairs({ "Clear all", "Choose all" }) do
        local button = Widget.Button:New(page, { label = text, onClick = function()
            for _, d in ipairs(QCG:DungeonList()) do QCG:ChooseDungeon(d.area, i == 2) end
            page:Refresh()
        end })
        button:SetPoint("TOPRIGHT", last or page, last and "TOPLEFT" or "TOPRIGHT", last and -SPACE.s12 or 0, 0)
        last = button
    end
    local top = Widget.CONTROL_HEIGHT + SPACE.s8
    local dungeons = createTable(page, { height = BODY - top, headings = true, check = true, onClick = function(d)
        QCG:ChooseDungeon(d.area, not d.chosen)
        page:Refresh()
    end })
    dungeons:SetPoint("TOPLEFT", 0, -top)
    page.Refresh = function()
        local groups, entries = { {}, {} }, {}
        for _, d in ipairs(QCG:DungeonList()) do table.insert(groups[d.raid and 2 or 1], d) end
        for i, group in ipairs(groups) do
            if group[1] then entries[#entries + 1] = { header = true, title = i == 2 and "Raids" or "Dungeons", note = tostring(#group) } end
            for _, d in ipairs(dungeons:Sort(group)) do entries[#entries + 1] = d end
        end
        dungeons:SetEntries(entries)
    end
end

-- Those to pick one of, which starts its guide.
local function createSingle(page)
    local dungeons = createTable(page, { height = BODY + TOP, finished = true, onClick = function(d)
        frame:Hide()
        QCG:StartGuide("single", "o" .. d.area)
    end })
    dungeons:SetPoint("TOPLEFT")
    page.Refresh = function()
        QCG:AsMode("single", function() dungeons:SetEntries(dungeons:Sort(QCG:DungeonList(true)), "No dungeon for you now") end)
    end
end

---------------------------------------------------------------------- the last: where to begin
-- An even number, as this is reckoned and not measured.
local function rough(n)
    local step = n >= 10000 and 1000 or 100
    local s = tostring(math.floor(n / step + 0.5) * step)
    return (s:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end
local function count(n, one, many) return n .. " " .. (n == 1 and one or many) end

local DETAILS = {
    complete = function(z) return count(z.near, "quest", "quests") .. " around your level, " .. z.done .. " of " .. z.total .. " done" end,
    dungeon = function(z) return z.why or "Level " .. z.level .. ", " .. z.done .. " of " .. z.quests .. " quests done" end,
    level = function(z) return "About " .. rough(z.rate) .. " experience an hour, " .. count(z.quests, "quest", "quests") end,
}

local function pick(key)
    draft.key, draft.touched = key, true
    show()
end

local function createZones(page)
    local head = Widget.CreateTitle(page)
    head:SetPoint("TOPLEFT")
    head:SetPoint("TOPRIGHT")
    local top = Widget.TITLE_HEIGHT + Widget.TITLE_GAP
    local list = Widget.Items:New(page, INNER)
    list:SetPoint("TOPLEFT", 0, -top)
    for i = 1, BEST do list:Add({ title = "", onClick = function(item) pick(item.entry.key) end }) end
    local empty = Widget.CreateEmpty(page, INNER)
    empty:SetPoint("TOPLEFT", 0, -top)

    -- Every zone, dungeon, class and profession, for the completionist guide.
    local other = Widget.Items:New(page, INNER)
    local field = Widget.Dropdown:New(other, { width = Widget.RAIL_WIDTH, maxRows = QCG.ZONE_ROWS, side = "BOTTOMRIGHT",
        getItems = function() return QCG:ZoneItems(draft.key, pick) end })
    other:Add({ title = "Any other zone", control = field })
    other:Layout()

    local EMPTY = {
        complete = { "Nothing left around your level", "Choose any zone below, or turn on more quest types in the settings." },
        dungeon = { "No dungeon for you now" }, -- why: draft.why
        level = { "No zone for you now", QCG.NO_ZONE },
    }
    page.Refresh = function()
        head:SetText(draft.mode == "dungeon" and "Best for the dungeons you chose" or "Best for level " .. (UnitLevel("player") or 1),
            draft.looking and draft.best[1] and "Still looking for better ones" or "")
        local none = EMPTY[draft.mode]
        if draft.looking then none = { "Looking for the quickest zones", "This takes a few seconds." } end
        local any = draft.best[1] ~= nil
        empty:SetText(none[1], draft.why or none[2])
        empty:SetShown(not any)
        list:SetShown(any)
        for i, item in ipairs(list.items) do
            local z = draft.best[i]
            item.entry = z
            item:SetShown(z ~= nil)
            if z then
                local open = false
                for _, tab in ipairs(QCG:OpenGuides()) do open = open or tab.key == z.key end
                item.selected = z.key == draft.key
                item:SetWords(z.name, DETAILS[draft.mode](z))
                item:SetEnd(i == 1 and "Best for you" or open and "Already open" or "", i == 1)
                item.note:SetWidth(item.words:GetWidth() - item.side:GetStringWidth() - SPACE.s16)
                item:Paint()
            end
        end
        list:Layout()
        other:SetShown(draft.mode == "complete")
        other:ClearAllPoints()
        other:SetPoint("TOPLEFT", any and list or empty, "BOTTOMLEFT", 0, -Widget.BLOCK_GAP)
        local group = draft.mode == "complete" and draft.key and QCG:GetGroups()[draft.key]
        field:SetText(group and group.name or "Choose a zone")
    end
    -- What to recommend: worked out when you come to this step.
    page.Enter = function()
        draft.best, draft.why, draft.looking, draft.touched, draft.key = {}, nil, false, false, nil
        if draft.mode == "level" then
            draft.looking = true
            search = QCG:FindZones(function(found, done)
                draft.best, draft.looking = {}, not done
                for i = 1, math.min(BEST, #found) do draft.best[i] = found[i] end
                if not draft.touched then draft.key = found[1] and found[1].key end
                if frame:IsShown() then show() end
            end)
        else
            QCG:AsMode(draft.mode, function()
                if draft.mode == "complete" then draft.best = QCG:BestGroups(BEST); return end
                local later
                draft.best, draft.why, later = QCG:BestDungeons(BEST)
                -- None yet: the guide begins where you are, and levels you up for the next one.
                if later then draft.best[1] = { name = "Where you are now", why = draft.why } end
            end)
        end
        draft.key = draft.best[1] and draft.best[1].key
    end
end

---------------------------------------------------------------------- the window
local CREATE = { mode = createModes, options = createOptions, dungeons = createDungeons, zone = createZones, single = createSingle }

local function go(to)
    if search then search.stop = true; search = nil end
    draft.step = to
    local page = pages[steps()[to]]
    if page.Enter then page:Enter() end
    show()
end

function show()
    local list = steps()
    local name = list[draft.step]
    for key, page in pairs(pages) do page:SetShown(key == name) end
    pages[name]:Refresh()
    frame:SetTitle(name == "single" and "Dungeon quests" or "Guide setup")
    strip:SetShown(name ~= "single")
    local x = 0
    for i, text in ipairs(strip.texts) do
        local key = list[i]
        text:SetShown(key ~= nil)
        text.icon:SetShown(key ~= nil and i > 1)
        if key then
            if i > 1 then
                text.icon:SetPoint("LEFT", x + SPACE.s4, 0)
                x = x + Widget.ICON_SIZE + 2 * SPACE.s4
            end
            text:SetText(NAMES[key])
            Widget.SetTextColor(text, i == draft.step and COLORS.primary or COLORS.onSurfaceVariant)
            text:SetPoint("LEFT", x, 0)
            x = x + math.ceil(text:GetStringWidth())
        end
    end
    local last = draft.step == #list
    backButton:SetShown(draft.step > 1)
    nextButton:SetShown(not last)
    startButton:SetShown(last and name ~= "single")
    -- The other two find their way without a pick.
    startButton:SetEnabled(draft.key ~= nil or draft.mode ~= "complete")
end

local function createFrame()
    frame = Widget.Window:New(UIParent, { name = "TheQuestPodSetup", title = "Guide setup", width = WIDTH, height = HEIGHT,
        buttons = {
            { icon = "list", tooltip = "All quests", onClick = function() QCG:ToggleList() end },
            { icon = "general", tooltip = "Settings", onClick = function() QCG:ToggleOptions() end },
        } })
    frame:HookScript("OnHide", function()
        if search then search.stop = true; search = nil end
    end)
    local actions = frame:AddActions()
    strip = CreateFrame("Frame", nil, frame.content)
    strip:SetPoint("TOPLEFT")
    strip:SetSize(INNER, STEPS)
    strip.texts = {}
    for i = 1, 4 do
        local text = Widget.CreateText(strip, "ThePodFontLabel")
        text.icon = Widget.CreateIcon(strip, "right")
        strip.texts[i] = text
    end
    for name, create in pairs(CREATE) do
        local page = CreateFrame("Frame", nil, frame.content)
        local top = name == "single" and 0 or TOP -- that one has the whole window
        page:SetPoint("TOPLEFT", 0, -top)
        page:SetSize(INNER, BODY + TOP - top)
        create(page)
        pages[name] = page
    end
    backButton = actions:Add(Widget.Button:New(actions, { label = "Back", icon = "left", onClick = function() go(draft.step - 1) end }), "LEFT")
    nextButton = actions:Add(Widget.Button:New(actions, { label = "Next", icon = "right", kind = "filled",
        onClick = function() go(draft.step + 1) end }))
    startButton = Widget.Button:New(actions, { label = "Start guide", icon = "explore", kind = "filled", onClick = function()
        local mode, key = draft.mode, draft.key
        frame:Hide()
        QCG:StartGuide(mode, key)
    end })
    startButton:SetPoint("RIGHT") -- in the place of Next
    frame:HookScript("OnShow", function()
        draft.mode = QCG:GuideMode()
        go(1)
    end)
end

function QCG:ToggleSetup()
    if not frame then createFrame() end
    frame:Toggle()
end

-- The list to pick one dungeon from, for "Choose another dungeon" in its guide.
function QCG:ChooseSingle()
    if not frame then createFrame() end
    frame:Show()
    draft.mode, draft.key = "single", nil
    go(2)
end

-- Your level, your quests or the options changed.
QCG:OnRefresh(function()
    if frame and frame:IsShown() then show() end
end)
