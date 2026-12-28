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

io.write("windows: ", checks, " checks\n")
