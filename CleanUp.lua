--[[ Cleaning up: the quests in your log that no open guide needs, to abandon, and the quest items in your bags whose quest is
done or abandoned, to destroy. What is grey to you, and every such item, is ticked to begin with. Nothing goes until the red
button is pressed. It says what the next press does: the ticked quests first, all at once, then the items, one for each
press, as the game destroys one stack for a click and only from the click itself. ]]--
local _, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local Widget = QCG.UI.Widget
local COLORS, SPACE, PAD, LINE = Widget.COLORS, Widget.SPACE, Widget.PAD, Widget.LINE

local WIDTH, HEIGHT = Widget.SMALL_WIDTH, Widget.WINDOW_HEIGHT
local INNER = WIDTH - 2 * (PAD + LINE)
local ROOM = HEIGHT - 2 * LINE - Widget.HEADER_HEIGHT - PAD - Widget.ACTIONS_HEIGHT
local CHECK, SLOT, GAP, ROW_PAD = 18, 40, SPACE.s12, SPACE.s8 -- a line's check box, an item's picture, and between and over them
local WORDS_X, NOTE = PAD + CHECK + GAP, 16 -- where its words start, and how tall the small line under them is
local LATE = 1.5 -- seconds the game has to take a quest out of the log

local frame, intro, list, empty, goButton, stopButton, measure
local ticks = {} -- ["quest" or "item" and its number] = whether you ticked it; nil: as it begins
local going = {} -- the same = when it was abandoned or destroyed, until the game shows it
local anyGone = false -- since the window was opened
local oneByOne = false -- whether the game took only one of several quests

---------------------------------------------------------------------- what there is
local function isGoing(key) return going[key] ~= nil and GetTime() - going[key] < LATE end

local function questName(qid)
    local known = not QCG.Quests[qid] and C_QuestLog.GetTitleForQuestID
    return known and known(qid) or QCG:Name(qid)
end

-- The quests and then the items, each { key, name, note, ticked } with its `quest` or its `item` and `count`.
local function collect()
    local quests, items, needed = {}, {}, QCG:NeededQuests()
    for _, qid in ipairs(QCG:LogQuests()) do
        local key = "quest" .. qid
        if not needed[qid] and not isGoing(key) and not (C_QuestLog.CanAbandonQuest and not C_QuestLog.CanAbandonQuest(qid)) then
            local ready, grey = QCG:IsLogComplete(qid), QCG:IsGrey(qid)
            local e = { key = key, quest = qid, name = questName(qid), level = QCG:Get(qid, "level") or 0, ticked = grey and not ready,
                note = ready and "Ready to turn in" or grey and "Grey to you, level " .. QCG:Get(qid, "level") or "Not in an open guide" }
            e.order = e.ticked and 1 or ready and 3 or 2
            quests[#quests + 1] = e
        end
    end
    table.sort(quests, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        if a.level ~= b.level then return a.level < b.level end
        return a.quest < b.quest
    end)
    for _, e in ipairs(QCG:LeftoverItems(true)) do
        local key = "item" .. e.destroy
        if not isGoing(key) then
            items[#items + 1] = { key = key, item = e.destroy, count = e.count, name = QCG:ItemName(e.destroy), ticked = true,
                note = e.dropped and "Its quest was abandoned" or "Its quest is done" }
        end
    end
    for _, of in ipairs({ quests, items }) do
        for _, e in ipairs(of) do if ticks[e.key] ~= nil then e.ticked = ticks[e.key] end end
    end
    return quests, items
end

local function tickedOf(entries)
    local out = {}
    for _, e in ipairs(entries) do if e.ticked then out[#out + 1] = e end end
    return out
end
local function count(n, one) return n .. " " .. one .. (n == 1 and "" or "s") end

---------------------------------------------------------------------- the window
local refresh

local function paintContent(row, content, quiet)
    Widget.SetTextColor(row.name, content)
    Widget.SetTextColor(row.note, quiet)
    Widget.SetTextColor(row.next, content)
end

-- A line is a quest, an item, or the name over either of them.
local function createRow(row)
    row.title = Widget.CreateText(row, "ThePodFontTitle")
    row.title:SetPoint("LEFT")
    row.check = Widget.CreateCheck(row)
    row.slot = CreateFrame("Frame", nil, row)
    row.slot:SetSize(SLOT, SLOT)
    row.slot:SetPoint("LEFT", WORDS_X, 0)
    row.slot.icon = Widget.CreateTexture(row.slot, "ARTWORK")
    row.slot.icon:SetAllPoints()
    row.slot.ring = Widget.CreateOutline(row.slot, "OVERLAY", 0, row.slot, Widget.RADIUS.menu)
    row.slot.count = Widget.CreateText(row.slot, "ThePodFontMono", "RIGHT")
    row.slot.box = Widget.CreateTexture(row.slot, "ARTWORK", 1)
    row.slot.box:SetPoint("BOTTOMRIGHT", -1, 1)
    row.slot.box:SetHeight(16)
    Widget.SetColor(row.slot.box, COLORS.surface)
    row.slot.count:SetPoint("RIGHT", row.slot.box, -2, 0)
    row.name = Widget.Wrap(Widget.CreateText(row), "ThePodFontBody")
    row.note = Widget.CreateText(row, "ThePodFontSmall")
    row.next = Widget.CreateText(row, nil, "RIGHT")
    row.next:SetPoint("RIGHT", -PAD, 0)
    row.next:SetText("Next")
    row.PaintContent = paintContent
    Widget.MakeRow(row, function(self)
        local e = self.entry
        if not e or e.title then return end
        ticks[e.key] = not e.ticked
        refresh()
    end)
    local paint = row.Paint
    function row:Paint() -- the name over a list has nothing behind it
        paint(self)
        Widget.ShowSlices(self.fill, not (self.entry and self.entry.title))
    end
    -- Its corners go by its own list, as the names over them are lines here too.
    function row:SetEnds() if self.entry.key then Widget.SetRoundCorners(self.fill, self.entry.first, self.entry.last) end end
end

local function updateRow(row, e)
    row:EnableMouse(e.title == nil)
    row.title:SetText(e.title or "")
    row.check:SetShown(e.key ~= nil)
    row.slot:SetShown(e.item ~= nil)
    row.next:SetShown(e.next or false)
    row.name:SetText(e.name or "")
    row.note:SetText(e.note or "")
    row.selected = e.next or false
    if e.title then return end
    local x = WORDS_X + (e.item and SLOT + GAP or 0)
    row.check:SetOn(e.ticked)
    row.check:ClearAllPoints()
    row.check:SetPoint(e.item and "LEFT" or "TOPLEFT", PAD, e.item and 0 or -(ROW_PAD + 1))
    row.name:SetWidth(e.wide)
    local top = (e.height - e.words - NOTE) / 2
    row.name:SetPoint("TOPLEFT", x, -(top + row.name.slack / 2))
    row.note:SetWidth(e.wide)
    row.note:SetPoint("TOPLEFT", x, -(top + e.words + 2))
    if e.item then
        local quality = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(e.item)
        row.slot.icon:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.item) or Widget.QUESTION_MARK)
        Widget.CropIcon(row.slot.icon)
        Widget.PaintSlices(row.slot.ring, Widget.QUALITY_COLORS[quality or 1] or Widget.QUALITY_COLORS[1])
        row.slot.count:SetText(e.count > 1 and e.count or "")
        row.slot.box:SetShown(e.count > 1)
        row.slot.box:SetWidth(math.ceil(row.slot.count:GetStringWidth()) + 4)
    end
end

-- How tall a line is: its name may take more than one.
local function fit(e)
    e.wide = INNER - WORDS_X - (e.item and SLOT + GAP or 0) - PAD - (e.next and math.ceil(measure.next:GetStringWidth()) + GAP or 0)
    measure:SetWidth(e.wide)
    measure:SetText(e.name)
    e.words = Widget.TextHeight(measure)
    e.height = math.max(e.words + NOTE, e.item and SLOT or 0) + 2 * ROW_PAD
end

function refresh()
    local quests, items = collect()
    local giveUp, destroy = tickedOf(quests), tickedOf(items)
    local none = #quests + #items == 0
    intro:SetShown(not none)
    list:SetShown(not none)
    empty:SetShown(none)
    frame.actions:SetShown(not none)
    local coming = oneByOne and giveUp[1] or not giveUp[1] and destroy[1] or nil
    local entries = {}
    for _, of in ipairs({ { "Quests to abandon", quests }, { "Old quest items", items } }) do
        for i, e in ipairs(of[2]) do
            if i == 1 then
                entries[#entries + 1] = { title = of[1], height = Widget.TITLE_HEIGHT, gap = Widget.BLOCK_GAP }
                e.gap = Widget.TITLE_GAP
            end
            e.first, e.last, e.next = i == 1, i == #of[2], e == coming
            fit(e)
            entries[#entries + 1] = e
        end
    end
    list:SetEntries(entries)
    local say, note
    if giveUp[1] then
        say = oneByOne and "Abandon quest" or "Abandon " .. count(#giveUp, "quest")
        note = destroy[1] and "Then " .. count(#destroy, "item")
    elseif destroy[1] then
        say, note = "Destroy item", count(#destroy, "item") .. " left"
    end
    goButton:SetLabel(say or quests[1] and "Abandon quests" or "Destroy item")
    goButton:SetEnabled(say ~= nil)
    frame.actions.note:SetText(note or "")
    stopButton:SetLabel(anyGone and "Close" or "Cancel")
end

---------------------------------------------------------------------- what the button does
local function say(text) print("|cffffd100The Quest Pod|r " .. text) end

-- As the game's own quest log does it, without its question.
local function abandon(qid)
    local L = C_QuestLog
    local was = L.GetSelectedQuest and L.GetSelectedQuest()
    L.SetSelectedQuest(qid)
    L.SetAbandonQuest()
    local right = not L.GetAbandonQuest or L.GetAbandonQuest() == qid
    if right then L.AbandonQuest() end
    if was and was ~= qid then L.SetSelectedQuest(was) end
    return right
end

local function abandonAll(entries)
    for _, e in ipairs(entries) do
        if abandon(e.quest) then going[e.key], anyGone = GetTime(), true end
    end
    if SOUNDKIT and SOUNDKIT.IG_QUEST_LOG_ABANDON_QUEST then PlaySound(SOUNDKIT.IG_QUEST_LOG_ABANDON_QUEST) end
    C_Timer.After(LATE, function() -- what is still there the game didn't take: one for each press, then
        for _, e in ipairs(entries) do
            going[e.key] = nil
            if C_QuestLog.IsOnQuest(e.quest) then
                if #entries == 1 then
                    ticks[e.key] = false
                    say("the game didn't abandon " .. e.name .. ".")
                end
                oneByOne = true
            end
        end
        QCG:LogChanged()
    end)
end

local function press()
    local quests, items = collect()
    local giveUp, destroy = tickedOf(quests), tickedOf(items)
    if giveUp[1] then
        abandonAll(oneByOne and { giveUp[1] } or giveUp)
        QCG:LogChanged()
    elseif destroy[1] then
        local e = destroy[1]
        local gone, left = QCG:DestroyLeftover(e.item)
        if gone then
            anyGone = true
            if left == 0 then going[e.key] = GetTime() end
        else
            say("didn't destroy " .. e.name .. ": " .. left .. ".")
        end
    end
    refresh()
end

local function createFrame()
    frame = Widget.Window:New(UIParent, { name = "TheQuestPodCleanUp", title = "Clean up", width = WIDTH, height = HEIGHT })
    local actions = frame:AddActions()
    goButton = actions:Add(Widget.Button:New(actions, { label = "Abandon quests", kind = "filled", danger = true, onClick = press }))
    stopButton = actions:Add(Widget.Button:New(actions, { label = "Cancel", onClick = function() frame:Hide() end }))
    intro = Widget.Wrap(Widget.CreateText(frame.content, nil, nil, COLORS.onSurfaceVariant), "ThePodFontBody")
    intro:SetPoint("TOPLEFT", 0, -intro.slack / 2)
    intro:SetWidth(INNER)
    intro:SetText("What you tick is abandoned or destroyed for good. Items go one at a time, one click each.")
    measure = Widget.Wrap(Widget.CreateText(frame.content), "ThePodFontBody")
    measure:Hide()
    measure.next = Widget.CreateText(frame.content)
    measure.next:SetText("Next")
    measure.next:Hide()
    local top = Widget.TextHeight(intro) + SPACE.s16
    list = Widget.List:New(frame.content, { width = INNER, height = ROOM - top, rowHeight = 2 * ROW_PAD + 36, leastRow = Widget.TITLE_HEIGHT + SPACE.s2,
        under = SPACE.s16, createRow = createRow, updateRow = updateRow })
    list:SetPoint("TOPLEFT", 0, -top)
    empty = Widget.CreateEmpty(frame.content, INNER)
    empty:SetPoint("TOP")
    empty:SetText("Nothing to clean up", "Every quest in your log is in an open guide, and you have no old quest items.", "sort")
    frame:HookScript("OnShow", function()
        wipe(ticks)
        anyGone, list.offset = false, 0
        refresh()
    end)
end

function QCG:ToggleCleanUp()
    if not frame then createFrame() end
    frame:Toggle()
end

-- Your quests, your bags or the guides changed.
QCG:OnRefresh(function()
    if frame and frame:IsShown() then refresh() end
end)
