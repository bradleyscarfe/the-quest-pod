-- The guide's window and the compass on the screen: where they are, the item buttons over the steps, what stays when the
-- window fades, who to talk to, and the game's quest tracker. In The Pod's stand-in for the game, which knows where every
-- frame is and refuses to move clickable ones in a fight, with the quests and maps of run.lua.
-- Usage, from the repo's root: lua5.1 tools/test/window.lua (a few seconds)
local POD = os.getenv("THE_POD") or "../the-pod"
local s = io.open("tools/test/run.lua"):read("*a")
s = s:sub(1, s:find("\n-- Load in TOC order", 1, true)):gsub("LEVEL = 20", "LEVEL = 7", 1):gsub("DONE = %b{}", "DONE = {}", 1):gsub("LOG = { 5545 }", "LOG = {}", 1)
local names = {}
for name in s:gmatch("\nfunction ([%w_]+)%(") do names[name] = true end
for name in s:gmatch("\n([%w_, ]+) = ") do for one in name:gmatch("[%w_]+") do names[one] = true end end
for _, frames in ipairs({ "UIParent", "GameTooltip", "CreateFrame", "CreateFont", "CreateColor", "InCombatLockdown", "GetTime", "C_Timer", "hooksecurefunc", "wipe",
    "RegisterStateDriver", "SlashCmdList", "UISpecialFrames", "C_AddOns", "Enum", "issecretvalue", "SetPortraitTexture", "GetCurrentKeyBoardFocus", "geterrorhandler",
    "UnitExists", "print", "bit", "strlower", "tinsert" }) do names[frames] = nil end
assert(loadstring(s .. [[
HERE = { 1420, 61.2, 52.4 }
C_Map.GetBestMapForUnit = function() return HERE[1] end
C_Map.GetPlayerMapPosition = function() return vec(HERE[2] / 100, HERE[3] / 100) end]]))()
local mine = {}
for name in pairs(names) do mine[name] = _G[name] end
local game = dofile(POD .. "/tools/test/game.lua")
for name, value in pairs(mine) do _G[name] = value end
-- What it leaves out and these windows go by: where a frame hangs and is, and what stays when its window fades.
do
    local f = CreateFrame("Frame")
    for _, o in ipairs({ f, CreateFrame("Button"), f:CreateTexture(), f:CreateFontString() }) do
        local methods = getmetatable(o).__index
        function methods:GetPoint()
            local point, at = next(self._.points)
            if point then return point, at[1], at[2], at[3], at[4] end
        end
        function methods:SetIgnoreParentAlpha(on) self._.ownAlpha = on end
        function methods:GetTop() local _, y, _, h = game.rect(self); return (y + h) / game.scaleOf(self) end
        function methods:GetRight() local x, _, w = game.rect(self); return (x + w) / game.scaleOf(self) end
        function methods:GetBottom() return select(2, game.rect(self)) / game.scaleOf(self) end
    end
end
function UnregisterStateDriver(frame) frame._.rule = nil end
WorldMapFrame = CreateFrame("Frame", "WorldMapFrame", UIParent)
function WorldMapFrame:AddDataProvider() end
UnitFactionGroup = function() return "Horde" end
UnitRace = function() return "Undead", "Scourge", 5 end
game.width, game.height = 3440, 1440 -- the size the design is drawn at
CVARS.autoQuestWatch = "1"
ObjectiveTrackerFrame = CreateFrame("Frame", "ObjectiveTrackerFrame", UIParent, "SecureFrameTemplate")
game.load("ThePod", POD)
local load = loadfile -- Data/RaresSeen.lua is only on the player's PC
function loadfile(path)
    if path:find("RaresSeen", 1, true) or path:find("%.xml$") then return function() end end
    local file, why = load(path)
    return file or error(why)
end
local QCG = game.load("TheQuestPod", ".")
game.login()

local checks = 0
local function is(got, want, what) checks = checks + 1; assert(got == want, what .. ": " .. tostring(got) .. " instead of " .. tostring(want)) end
local function near(got, want, what) checks = checks + 1; assert(got and math.abs(got - want) <= 1, what .. ": " .. tostring(got) .. " instead of " .. tostring(want)) end
local function edges(o)
    local x, y, w, h = game.rect(o)
    return x, y + h, x + w, y -- left, top, right, bottom
end
-- How visible something is, with every window it is in.
local function alphaOf(o)
    local a = 1
    while o and o ~= UIParent do
        a = a * (o._.alpha or 1)
        if o._.ownAlpha then break end
        o = o._.parent
    end
    return a
end
local function rowsOf(current, titles)
    local out = {}
    for _, f in ipairs(game.made) do
        if f.entry and f.entry.section and (f.entry.title ~= nil) == (titles or false) and (f.entry.section.current or false) == current and f:IsVisible() then out[#out + 1] = f end
    end
    return out
end

-- An undead of level 7 without quests in Brill: somebody to talk to first.
local wants = QCG.db.options.complete
wants.auction, wants.rares, wants.places = false, false, false
QCG:StartGuide("complete", "m1420")
game.tick(1)
local guide, compass = TheQuestPodGuide, TheQuestPodCompass
is(guide:IsVisible(), true, "the guide's window")

-- Where they are until you move them, as the design has them at 3440 by 1440.
local function first() -- the topmost thing of the current step
    local top = 0
    for _, row in ipairs(rowsOf(true)) do top = math.max(top, (select(2, edges(row)))) end
    return top
end
near((edges(guide)), 3440 * 2 / 3, "the guide's left side")
local listTop = 1440 - 480
near(select(2, edges(guide)) - 149, listTop, "the top of its list")
HERE = { 1420, 32.5, 68 } -- some way from whom the first step is with
game.tick(3)
near(select(3, edges(compass)), 3440 / 3, "the compass's right side")
near(select(2, edges(compass)), 1440 - 480, "the compass's top")

-- Who to talk to is under the compass, lined up with its right side.
local name, npc = QCG:StepPerson()
local giver = QCG:CurrentStop().steps[1]
is(name, giver.spot.label, "who to talk to")
is(QCG:NpcName(npc), name, "their number")
local shown
for _, f in ipairs(game.made) do if f._.kind == "FontString" and f._.words == name and f:IsVisible() then
    local up = f
    while up do if up == compass then shown = f end up = up._.parent end
end end
assert(shown, name .. " isn't under the compass")
assert(select(2, edges(shown)) < 1440 - 480 - 90 and select(3, edges(shown)) < 3440 / 3, "not under the compass")
local _, _, _, dial, radar, under, here = QCG.CompassForTest()
local function middle(o) local left, _, right = edges(o); return (left + right) / 2 end
local function lined(when) -- the distance under the middle, who it is with the portrait first, and the widest at the right
    local face, label, who = dial.needle, under.label, under.person
    near(middle(label), middle(face), "the distance under the middle " .. when)
    local right = math.max((select(3, edges(face))), (select(3, edges(label))), who:IsVisible() and (select(3, edges(who.label))) or 0)
    near(right, 3440 / 3, "the right side of it all " .. when)
    if who:IsVisible() and who.ring:IsVisible() then near(select(3, edges(who.ring)) + 12, (edges(who.label)), "the portrait left of the name " .. when) end
end
lined("on the way")
assert(under.label.text:GetText():find("^%d+ yd$") and dial:IsVisible() and not here:IsVisible())

-- At the one place of the step the icon of what to do is on it, with who to talk to still under it, until the step is done.
local spot = giver.spot
HERE = { spot.map, spot.x, spot.y }
game.tick(2)
is(QCG.CompassForTest(), "here", "the compass when you are there")
is(under.label.text:GetText(), "Here", "in place of the distance")
is(here:IsVisible() and not dial:IsVisible(), true, "what to do in place of the hand")
is(here.name, giver.kind, "what to do")
is(under.person:IsVisible(), true, "who to talk to beside them")
lined("when you are there")
game.over = guide
game.tick(1) -- a step to the side doesn't take it away
HERE = { spot.map, spot.x + 0.25, spot.y }
game.tick(1)
is(QCG.CompassForTest(), "here", "a step to the side")
game.over = nil
HERE = { 1420, 32.5, 68 }
game.tick(3)
is(QCG.CompassForTest(), "compass", "the compass when you leave again")
lined("when you left again")

-- Words wider than the dial move it to the left, so that they end at the right.
local heading = QCG.Heading
QCG.Heading = function() return "compass", nil, nil, "On another continent" end
game.tick(1)
lined("with wide words")
assert(select(3, edges(dial.needle)) < 3440 / 3 - 10, "the dial didn't make room for the words")
QCG.Heading = heading
game.tick(1)
lined("with the distance again")

-- Five seconds after the pointer left it, only the current step and what is on the way stay, with their headings.
local current, others = rowsOf(true), rowsOf(false)
assert(#current > 0 and #others > 0)
local function faded(want, when)
    is(guide._.alpha, want and 0 or 1, "the window " .. when)
    for _, row in ipairs(rowsOf(true)) do is(alphaOf(row), 1, "the current step " .. when) end
    for _, row in ipairs(rowsOf(false)) do is(alphaOf(row), want and 0 or 1, "the other steps " .. when) end
    local labels = 0
    for _, title in ipairs(rowsOf(true, true)) do
        if title.pill:IsVisible() then
            labels = labels + 1
            is(alphaOf(title.pill), want and 1 or 0, "the label " .. title.pill.text:GetText() .. " " .. when)
        end
    end
    is(labels > 0, true, "a label over the current step")
    for _, title in ipairs(rowsOf(false, true)) do is(title.pill:IsVisible(), false, "a label for a later step") end
end
game.over = guide
game.tick(8)
faded(false, "under the pointer")
game.over = nil
game.tick(4.5)
faded(false, "a moment later")
game.tick(1.6)
faded(true, "after five seconds")
game.over = guide
game.tick(0.6)
faded(false, "back under the pointer")
game.over = nil
game.tick(7)
faded(true, "again")

-- The buttons for what you use are in a list over the steps, which make room for it, and stay as they are in a fight.
local use = {}
function QCG:StopItems() return use end
for _, id in ipairs({ 2320, 2876, 268801 }) do BAGS[id] = 2 end
game.fire("BAG_UPDATE_DELAYED")
game.tick(1)
local top = first()
for i, id in ipairs({ 2320, 2876, 268801 }) do use[i] = { item = id } end
QCG:RefreshGuide()
game.tick(0.2)
local function bar()
    local out = {}
    for _, b in ipairs(QCG.ButtonFrames) do if b:IsVisible() then out[#out + 1] = b end end
    return out
end
local function barAt(when)
    is(#bar(), 3, "buttons " .. when)
    for i, b in ipairs(bar()) do
        local left, up, right, down = edges(b)
        near(left, (edges(guide)) + 17 + 16 + (i - 1) * 44, "button " .. i .. "'s left side " .. when)
        near(up, listTop - 8, "button " .. i .. "'s top " .. when)
        is(alphaOf(b), 1, "button " .. i .. " " .. when)
        near(up - down, 40, "button " .. i .. "'s height " .. when)
    end
end
barAt("over the steps")
near(top - first(), 40 + 2 * 8 + 16, "room for the buttons")
game.tick(7)
faded(true, "with buttons")
barAt("with the window faded")
game.fight(true)
use = { { item = 2320 } } -- another step
QCG:RefreshGuide()
game.tick(0.2)
barAt("in a fight")
near(top - first(), 40 + 2 * 8 + 16, "the room for them in a fight")
game.fight(false)
QCG:RefreshGuide()
game.tick(0.2)
is(#bar(), 1, "buttons after the fight")
use = {}
QCG:RefreshGuide()
is(#bar(), 0, "buttons with nothing to use")
near(first(), top, "the steps back in their place")

-- The game's tracker and its setting are off with the guide open, and as they were with it closed. Not in the middle of a fight.
local tracker = ObjectiveTrackerFrame
local function tracked(want, when)
    is(CVARS.autoQuestWatch, want and "1" or "0", "tracking new quests " .. when)
    is(tracker:IsVisible() and tracker._.alpha == 1, want, "the game's tracker " .. when)
end
tracked(false, "with the guide open")
QCG:ToggleGuide()
game.tick(0.3)
tracked(true, "with the guide closed")
QCG:ToggleGuide()
game.tick(0.3)
tracked(false, "with the guide open again")
game.fight(true)
QCG:ToggleGuide()
is(tracker._.alpha, 1, "the tracker in a fight, with the guide closed")
game.fight(false)
tracked(true, "after a fight")
QCG:ToggleGuide()
game.tick(0.3)

-- Where you put the window it stays, whatever its header does. /quest place puts it back.
QCG.db.guidePlace = { 400, 900 }
game.fire("UI_SCALE_CHANGED")
near((edges(guide)), 400, "the window where you put it")
near(select(2, edges(guide)) - 149, 900, "the list where you put it")
SlashCmdList.THEQUESTPOD("place")
near((edges(guide)), 3440 * 2 / 3, "the window put back")
near(select(2, edges(guide)) - 149, listTop, "the list put back")
is(QCG.db.guidePlace, nil, "the place it was at")

-- What to buy is under the step you're on and fades with the later ones. While buying it is the step, it is over that and stays.
do
    local prepItems, currentStop = QCG.PrepItems, QCG.CurrentStop
    QCG.PrepItems = function() return { { prep = 2320, count = 2, quests = { "Something" } }, { prep = 2876, count = 1, quests = { "Something" } } } end
    BAGS[2320], BAGS[2876] = nil, nil
    local function order() -- c: the current step; b: what to buy; o: any other
        QCG:RefreshGuide()
        local out = ""
        for _, entry in ipairs(QCG.guideRows) do
            local is = entry.section.title == "Buy before you start" and "b" or entry.section.current and "c" or "o"
            if out:sub(-1) ~= is then out = out .. is end
        end
        return out
    end
    local function buying(alpha, when)
        game.over = nil
        game.tick(7)
        local n = 0
        for _, f in ipairs(game.made) do
            if f.entry and f.entry.line and f.entry.line.prep and f:IsVisible() then n = n + 1; is(alphaOf(f), alpha, "what to buy " .. when) end
        end
        is(n, 2, "lines to buy " .. when)
        is(guide._.alpha, 0, "the window " .. when)
        game.over = guide
        game.tick(1)
        is(guide._.alpha, 1, "the window " .. when .. ", under the pointer")
    end
    is(order():sub(1, 3), "cbo", "what to buy under the current step")
    buying(0, "with something else to do")
    local at = QCG:CurrentStop().spot
    local shop = { errand = "auction", kind = "do", qid = "auction", spot = at,
        target = { label = "Buy at the auction house", name = "the auction house", verb = "buy", count = 1, spots = { at }, ents = {} } }
    QCG:AuctionStep({})
    QCG.CurrentStop = function() return { steps = { shop }, spot = at, after = {} } end
    is(order():sub(1, 2), "bc", "what to buy over the step it is for")
    buying(1, "while buying it")
    near(select(2, edges(rowsOf(false, true)[1])), listTop, "the top of what to buy")
    QCG.PrepItems, QCG.CurrentStop = prepItems, currentStop
    QCG:RefreshGuide()
end

-- Cleaning up: what is listed, what is ticked to begin with, and that only a press of the red button takes anything, and only
-- what is ticked: the quests at once, then an item for each press.
do
    local F = QCG.QuestFields
    local own = {} -- quests of this guide, which needs them
    for _, x in ipairs(QCG:GuideSteps()) do if type(x.qid) == "number" then own[x.qid] = true end end
    LEVEL = 30
    game.fire("PLAYER_LEVEL_UP", 30)
    game.tick(1)
    local needed, grey, other, inGuide, done, given = QCG:NeededQuests(), {}, nil, nil, nil, nil
    for qid in pairs(needed) do if type(qid) == "number" and (not inGuide or qid < inGuide) and QCG:IsGrey(qid) then inGuide = qid end end
    local ids = {}
    for qid in pairs(QCG.Quests) do ids[#ids + 1] = qid end
    table.sort(ids)
    local function leaves(qid) -- the one item that is only for this quest
        local list = QCG.Quests[qid][F.qitems] or {}
        if #list ~= 1 or not QCG:IsQuestItem(list[1]) then return end
        for _, id in ipairs(QCG.Quests[qid][F.st_item] or {}) do if id == list[1] then return end end
        for _, q in ipairs(ids) do for _, id in ipairs(q ~= qid and QCG.Quests[q][F.qitems] or {}) do if id == list[1] then return end end end
        return list[1]
    end
    for _, qid in ipairs(ids) do
        local open = not needed[qid] and QCG:Status(qid) == "available" and not QCG:IsRepeatable(qid)
        if open and QCG:IsGrey(qid) and #grey < 2 then grey[#grey + 1] = qid
        elseif open and not QCG:IsGrey(qid) and not other then other = qid
        elseif open and done and not given and leaves(qid) then given = qid
        elseif open and not done and leaves(qid) then done = qid end
    end
    assert(inGuide and #grey == 2 and other and done and given)
    READY[other] = nil
    LOG = { grey[1], other, inGuide, grey[2], given }
    game.fire("QUEST_LOG_UPDATE"); game.tick(1)
    LOG = { grey[1], other, inGuide, grey[2] } -- one is given up
    FLAGGED[done] = true
    BAGS[leaves(done)], BAGS[leaves(given)] = 25, 1
    game.fire("QUEST_TURNED_IN", done)
    game.fire("QUEST_REMOVED", given); game.tick(1)
    is(QCG:IsGivenUp(given), true, "a quest given up")
    is(QCG:IsGivenUp(done), false, "a quest handed in isn't given up")
    -- The game's log and bags, as far as this needs them.
    local L, picked, marked, slots, cursor = C_QuestLog, nil, nil, { { itemID = leaves(done), n = 20 }, { itemID = leaves(done), n = 5 }, { itemID = leaves(given), n = 1 } }, nil
    local calls, only = {}, false -- only: the game takes one for each press
    function L.CanAbandonQuest() return true end
    function L.GetSelectedQuest() return 0 end
    function L.SetSelectedQuest(q) picked = q end
    function L.SetAbandonQuest() marked = picked end
    function L.GetAbandonQuest() return marked end
    function L.AbandonQuest()
        calls[#calls + 1] = marked
        if only and #calls > 1 then return end
        for i, q in ipairs(LOG) do if q == marked then table.remove(LOG, i) break end end
    end
    C_Container = { GetContainerNumSlots = function(bag) return bag == 0 and #slots or 0 end, GetContainerItemInfo = function(_, i) return slots[i] or nil end,
        PickupContainerItem = function(_, i) cursor = i end }
    GetCursorInfo = function() if cursor then return "item", slots[cursor].itemID end end
    DeleteCursorItem = function()
        BAGS[slots[cursor].itemID] = BAGS[slots[cursor].itemID] - slots[cursor].n
        slots[cursor], cursor = false, nil
    end
    QCG:ToggleCleanUp()
    game.tick(0.5)
    local window = TheQuestPodCleanUp
    local function lines() -- as "name*note", ticked ones with a +, the one marked next with a >
        local out = {}
        for _, f in ipairs(game.made) do
            local e = f.entry
            if e and e.key and f:IsVisible() and f.check then out[#out + 1] = { f = f, e = e, y = (select(2, edges(f))) } end
        end
        table.sort(out, function(a, b) return a.y > b.y end)
        local text = {}
        for i, l in ipairs(out) do text[i] = (l.e.next and l.f.next:IsVisible() and l.f.selected and ">" or "") .. (l.e.ticked and "+" or "") .. l.f.name:GetText() .. "*" .. l.f.note:GetText() end
        return table.concat(text, "|"), out
    end
    local go, stop = nil, nil
    for _, f in ipairs(game.made) do
        if f.kind == "filled" and f._.parent == window.actions then go = f elseif f.label and f._.parent == window.actions then stop = f end
    end
    local N, I = function(q) return QCG:Name(q) end, function(q) return QCG:ItemName(leaves(q)) end
    local greys = { grey[1], grey[2] }
    table.sort(greys, function(a, b) local la, lb = QCG:Get(a, "level"), QCG:Get(b, "level"); if la ~= lb then return la < lb end return a < b end)
    local function greyNote(q) return "*Grey to you, level " .. QCG:Get(q, "level") end
    local itemLines = { "+" .. I(done) .. "*Its quest is done", "+" .. I(given) .. "*Its quest was abandoned" }
    if leaves(given) < leaves(done) then itemLines[1], itemLines[2] = itemLines[2], itemLines[1] end
    local first = leaves(given) < leaves(done) and given or done
    is(lines(), "+" .. N(greys[1]) .. greyNote(greys[1]) .. "|+" .. N(greys[2]) .. greyNote(greys[2]) .. "|" .. N(other) .. "*Not in an open guide|"
        .. table.concat(itemLines, "|"), "what there is to clean up")
    is(go.label:GetText() .. "/" .. stop.label:GetText() .. "/" .. window.actions.note:GetText(), "Abandon 2 quests/Cancel/Then 2 items", "the buttons")
    is(#calls, 0, "nothing goes by itself")
    -- Ticks.
    local function click(name)
        for _, l in ipairs(select(2, lines())) do if l.f.name:GetText() == name then l.f._.scripts.OnClick(l.f, "LeftButton") return end end
        error("no line " .. name)
    end
    click(N(greys[2]))
    is(go.label:GetText(), "Abandon 1 quest", "one ticked off")
    is(#LOG, 4, "a tick takes nothing")
    go._.scripts.OnClick(go)
    is(table.concat(calls, ","), tostring(greys[1]), "only the ticked one is abandoned")
    game.fire("QUEST_REMOVED", greys[1]); game.tick(2)
    is(#LOG, 3, "the quests left")
    is(go.label:GetText() .. "/" .. stop.label:GetText() .. "/" .. window.actions.note:GetText(), "Destroy item/Close/2 items left", "the buttons after the quests")
    is((lines():find(">+" .. I(first), 1, true)) ~= nil, true, "the next item is marked")
    -- 25 of one item are two stacks: a press for each.
    local presses = 0
    while BAGS[leaves(done)] > 0 or BAGS[leaves(given)] > 0 do
        presses = presses + 1
        assert(presses < 9)
        go._.scripts.OnClick(go)
        game.fire("BAG_UPDATE_DELAYED"); game.tick(0.5)
    end
    is(presses, 3, "presses for the items")
    is(go:IsEnabled(), false, "the red button with nothing ticked")
    is(go.label:GetText() .. "/" .. window.actions.note:GetText(), "Abandon quests/", "and what it says")
    -- The game takes only the first of several: one for each press from then on.
    calls, only = {}, true
    click(N(greys[2])); click(N(other))
    is(go.label:GetText(), "Abandon 2 quests", "two ticked")
    go._.scripts.OnClick(go)
    game.fire("QUEST_REMOVED", greys[2]); game.tick(2)
    is(#calls .. "/" .. #LOG, "2/2", "the game took one of two")
    is(go.label:GetText(), "Abandon quest", "one for each press")
    is(lines(), ">+" .. N(other) .. "*Not in an open guide", "the next quest is marked")
    calls = {}
    go._.scripts.OnClick(go)
    game.fire("QUEST_REMOVED", other); game.tick(2)
    is(table.concat(LOG, ","), tostring(inGuide), "what the guide needs stays")
    is(lines(), "", "nothing left to list")
    is(window.actions:IsVisible(), false, "the buttons with nothing to clean up")
    QCG:ToggleCleanUp()
    game.tick(0.5)
    is(window:IsVisible(), false, "closed again")
end

io.write("windows: ", checks, " checks\n")
