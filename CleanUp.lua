--[[ Cleaning up: what the mop in the guide's header does (Guide.lua). A click abandons every quest in your log that is grey
to you, that no open guide needs and that isn't ready to turn in, and destroys the first of the old quest items in your bags:
those whose quest is done or abandoned. Each click after that destroys the next, as the game destroys one stack for a click
and only from the click itself. Nothing asks first: the mop's tooltip says what goes. ]]--
local _, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)

local Widget = QCG.UI.Widget
local COLORS = Widget.COLORS

local LATE = 1.5 -- seconds the game has to take a quest out of the log, or an item out of your bags

local going = {} -- ["quest" or "item" and its number] = when it was abandoned or destroyed, until the game shows it
local begun = false -- since the first click, until everything is gone
local oneByOne = false -- whether the game took only one of several quests
local apart = false -- whether it didn't destroy an item in the click that also abandoned quests

local function isGoing(key) return going[key] ~= nil and GetTime() - going[key] < LATE end

local function questName(qid)
    local known = not QCG.Quests[qid] and C_QuestLog.GetTitleForQuestID
    return known and known(qid) or QCG:Name(qid)
end

-- What there is to clean up: the quests, the lowest level first, and the items, each { key, id, name, count }.
local function collect()
    local quests, items, needed = {}, {}, QCG:NeededQuests()
    for _, qid in ipairs(QCG:LogQuests()) do
        local key = "quest" .. qid
        if QCG:IsGrey(qid) and not needed[qid] and not QCG:IsLogComplete(qid) and not isGoing(key)
            and not (C_QuestLog.CanAbandonQuest and not C_QuestLog.CanAbandonQuest(qid)) then
            quests[#quests + 1] = { key = key, id = qid, name = questName(qid), level = QCG:Get(qid, "level") }
        end
    end
    table.sort(quests, function(a, b)
        if a.level ~= b.level then return a.level < b.level end
        return a.id < b.id
    end)
    for _, e in ipairs(QCG:LeftoverItems(true)) do
        local key = "item" .. e.destroy
        if not isGoing(key) then items[#items + 1] = { key = key, id = e.destroy, name = QCG:ItemName(e.destroy), count = e.count } end
    end
    return quests, items
end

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

-- The mop's click.
function QCG:CleanUp()
    local quests, items = collect()
    if #quests + #items == 0 then return end
    begun = true
    local gaveUp = {}
    for i, e in ipairs(quests) do
        if (i == 1 or not oneByOne) and abandon(e.id) then
            going[e.key] = GetTime()
            gaveUp[#gaveUp + 1] = e
        end
    end
    if #gaveUp > 0 and SOUNDKIT and SOUNDKIT.IG_QUEST_LOG_ABANDON_QUEST then PlaySound(SOUNDKIT.IG_QUEST_LOG_ABANDON_QUEST) end
    -- The first item with them, if the game allows both in one click. If not, it is the next click's.
    local e, both, had = items[1], #quests > 0, 0
    if e and both and (apart or InCombatLockdown()) then e = nil end
    if e then
        had = self:ItemCount(e.id)
        local gone, left = self:DestroyLeftover(e.id)
        if gone then
            if left == 0 then going[e.key] = GetTime() end
        elseif both then
            apart = true
        else
            say("didn't destroy " .. e.name .. ": " .. left .. ".")
        end
    end
    self:LogChanged()
    self:RefreshGuide()
    C_Timer.After(LATE, function() -- what is still there the game didn't take: the quests one for each click, then
        for _, quest in ipairs(gaveUp) do
            if C_QuestLog.IsOnQuest(quest.id) then
                if #gaveUp == 1 then say("the game didn't abandon " .. quest.name .. ".") end
                oneByOne = true
            end
        end
        if e and both and self:ItemCount(e.id) >= had then apart = true end
        self:LogChanged()
    end)
end

-- What the mop says it will do.
local function tooltip(tip)
    local quests, items = collect()
    tip:Title("Clean up")
    if #quests + #items == 0 then return tip:Hint("Nothing to clean up") end
    local function fact(does, entries)
        local names = {}
        for i, e in ipairs(entries) do names[i] = e.name .. ((e.count or 1) > 1 and ", " .. e.count or "") end
        if names[1] then tip:Fact(does, table.concat(names, "\n")) end
    end
    fact("Abandons", quests)
    fact("Destroys", items)
    tip:Hint("One item a click, gone for good")
end

local mop
local function paint(self, colors)
    Widget.PaintSlices(self.fill, colors.fill)
    Widget.SetColor(self.icon, colors.icon)
end
function QCG:CreateMop(parent)
    mop = Widget.IconButton:New(parent, "sort", function() self:CleanUp() end, tooltip)
    mop:SetMotionScriptsWhileDisabled(true) -- its tooltip says that there is nothing to do
    local plain = mop.Paint
    function mop:Paint() -- red while there is something left for the next click
        if not self.again then return plain(self) end
        Widget.FadeColors(self, { icon = COLORS.onError, fill = Widget.Lit(COLORS.error, COLORS.onError, Widget.StateAmount(self)) }, paint)
    end
    for _, event in ipairs({ "OnEnable", "OnDisable" }) do mop:SetScript(event, mop.Paint) end
    QCG.guideMop = mop -- for tools/test
    return mop
end

-- With nothing to clean up the mop is off. From the first click until all of it is gone it is red, and `beside` says what is
-- left, over what the guide has there.
function QCG:TendMop(beside)
    local quests, items = collect()
    local n = #quests > 0 and #quests or #items
    if n == 0 then
        local waiting = false -- what a quest leaves in your bags is only old once the game has dropped the quest
        for key in pairs(going) do waiting = waiting or isGoing(key) end
        begun = begun and waiting
    end
    mop.again = begun and n > 0
    mop:SetEnabled(n > 0)
    mop:Paint()
    if mop.again then
        beside:SetText(string.format("%d %s%s left, click again", n, #quests > 0 and "quest" or "old item", n == 1 and "" or "s"))
    end
    local tip = Widget.Tip
    if tip:IsShown() and tip.owner == mop then
        tip:Start(mop)
        tooltip(tip)
        tip:Show()
    end
end
