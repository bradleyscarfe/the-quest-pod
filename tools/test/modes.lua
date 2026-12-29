-- Plays one character through the levelling guide, or the dungeon guide, in a world where the zones lie as they do
-- in the game, and checks the rules of each. Run from the repo's root:
--   lua5.1 tools/test/modes.lua <level|dungeon> <Alliance|Horde> [PACE="worth=0.5": other numbers to reckon with; OPTIONS="auction=on rares=on": other than its own; LIST=1: every leg; STEPS=1: every step]
--   RACE=5: an undead, from where they start; ONLY=2437: with no other dungeon ticked than Ragefire Chasm
--   single instead of level or dungeon: the guide of one dungeon, ONLY; START=10: from that level, and up only when nothing is open
--   SAVE=<folder>: keeps how the character is at each level there; FROM=<file>: goes on from one of those
local mode, side = arg[1], arg[2]
local RACES = { [5] = { 'return "Undead", "Scourge", 5', "{ 1420, 30, 71 }" } } -- others start with their side's first race
local race = RACES[tonumber(os.getenv("RACE") or 0)] or side == "Horde" and { 'return "Orc", "Orc", 2', "{ 1411, 43, 68 }" }
    or { 'return "Human", "Human", 1', "{ 1429, 48, 43 }" }
local src = io.open("tools/test/run.lua"):read("*a")
local i = src:find("\nlocal function fire%(")
src = src:sub(1, select(2, src:find("runTimers%(%)", i)))
src = src:gsub('return "Alliance" end', 'return "' .. side .. '" end', 1):gsub('return "Human", "Human", 1', race[1], 1)
src = src:gsub("LEVEL = 20", "LEVEL = 1", 1):gsub("DONE = %b{}", "DONE = {}", 1)
    :gsub("C_Map%.GetPlayerMapPosition = function", 'C_Map.GetWorldPosFromMapPos = dofile("tools/test/world.lua")(vec)\n%0', 1)
assert(loadstring(src .. [==[
local mode, side, here = ...
local QCG, F, FLAG = ns, ns.QuestFields, ns.FLAG
LOG, READY, FLAGGED, FAILED = {}, {}, {}, {}
QCG.THINK_ROUNDS = false
for k, v in (os.getenv("PACE") or ""):gmatch("(%w+)=([%d.]+)") do QCG.PACE[k] = tonumber(v) end -- to compare
if TheQuestPodGuide then TheQuestPodGuide:Hide() end -- only the planning is of interest
C_Map.GetBestMapForUnit = function() return here[1] end
C_Map.GetPlayerMapPosition = function() return vec(here[2] / 100, here[3] / 100) end
C_QuestLog.GetAllCompletedQuestIDs = function()
    local done = {}
    for qid in pairs(FLAGGED) do done[#done + 1] = qid end
    return done
end
-- What the game lists for a quest: nothing for one that only sends you to somebody.
C_QuestLog.GetQuestObjectives = function(q)
    local t = QCG.Quests[q]
    if t and not (t[F.obj_kill] or t[F.obj_item] or t[F.obj_obj] or t[F.obj_go]) then return {} end
    return { { text = "Something: 0/1", numFulfilled = 0, numRequired = 1, finished = false } }
end
-- What each level takes in Classic.
local NEED = { 400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400, 16000, 17700, 19400,
    21300, 23200, 25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400, 50800, 54500, 58600, 62800, 67100, 71600,
    76100, 80800, 85700, 90700, 95800, 101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200, 147500, 153900, 160400,
    167100, 173900, 180800, 187900, 195000, 202300, 209800 }
local failed = 0
io.stdout:setvbuf("line")
local function check(ok, ...) if not ok then failed = failed + 1; io.write("FAIL ", table.concat({ ... }, " "), "\n") end end
local function spotHere() local c, n, w = QCG:PlayerWorldPos(); return { cont = c, north = n, west = w } end
local been, errands = {}, 0
local errandDone = QCG.ErrandDone
function QCG:ErrandDone(id) return id ~= "auction" and been[id] or errandDone(self, id) end
local xp, seconds, legs, steps, quests = 0, 0, 0, 0, 0
local forXP, given = 0, 0 -- the quests in zones for their experience, and the levels no quest was left for
function UnitXP() return xp end
function UnitXPMax() return NEED[LEVEL] or 1 end
local entered = {}
-- Into a dungeon only with every quest for it that is to be had outside, or that is done already.
local function enter(area)
    if entered[area] then return end
    entered[area] = true
    io.write(("  into %s at level %d after %.1f hours, %d quests\n"):format(QCG:DungeonName(area), LEVEL, seconds / 3600, quests))
    local inThere = {} -- the quests with something to do in it
    for _, x in ipairs(QCG:GuideSteps()) do if x.spot and x.spot.inside == area then inThere[x.qid] = true end end
    local function opensThere(qid)
        for _, list in ipairs({ QCG:Get(qid, "pre_all") or {}, QCG:Get(qid, "pre_any") or {}, QCG:DoBefore(qid), QCG:FinishBefore(qid) }) do
            for _, p in ipairs(list) do
                if QCG:Status(p) ~= "done" and (inThere[p] or opensThere(p)) then return true end
            end
        end
        return false
    end
    for _, x in ipairs(QCG:GuideSteps()) do
        if x.kind == "accept" and QCG.Quests[x.qid][F.inst] == area and not (x.spot and x.spot.inside) then
            check(opensThere(x.qid) or mode == "single" and QCG:Status(x.qid) ~= "available", "went in without", x.qid, QCG:Name(x.qid))
        end
    end
end
local function save()
    local out = { ("return { level = %d, xp = %d, seconds = %d, quests = %d, here = { %s }"):format(LEVEL, xp, seconds, quests, table.concat(here, ", ")) }
    for name, t in pairs({ log = LOG, ready = READY, flagged = FLAGGED, bags = BAGS }) do
        out[#out + 1] = ", " .. name .. " = {"
        for k, v in pairs(t) do if type(k) == "number" then out[#out + 1] = (" [%d] = %s,"):format(k, tostring(v)) end end
        out[#out + 1] = " }"
    end
    local f = assert(io.open(os.getenv("SAVE") .. "/" .. mode .. side .. LEVEL .. ".lua", "w"))
    f:write(table.concat(out), " }\n"); f:close()
end
local function toLevel(n)
    LEVEL = n; fire("PLAYER_LEVEL_UP", n); QCG:Resync(); runTimers()
    if os.getenv("SAVE") then save() end
end
local function act(x)
    local from = spotHere()
    if x.spot and x.spot.inside then enter(x.spot.inside) end
    if x.spot and x.spot.cont then
        seconds = seconds + QCG:TravelYards(from, x.spot, 0) / QCG.PACE.speed
        here = { x.spot.map, x.spot.x, x.spot.y }
    end
    steps = steps + 1
    if x.errand then
        been[x.qid], seconds = true, seconds + QCG:StepEffort(x)
        if x.errand == "auction" then fire("AUCTION_HOUSE_CLOSED") else errands = errands + 1; QCG:Invalidate() end
        runTimers()
        return
    end
    local s, e = QCG:StepEffort(x)
    seconds, xp = seconds + s, xp + e
    if os.getenv("STEPS") then io.write(("    %2d %-7s %d %s [%d]\n"):format(LEVEL, x.kind, x.qid, QCG:Name(x.qid), QCG:Get(x.qid, "level") or 0)) end
    if x.kind == "accept" then
        check(QCG:Status(x.qid) == "available", "taken when it isn't open:", x.qid, QCG:Name(x.qid), QCG:Status(x.qid))
        if QCG:IsForXP(QCG.db.guideZone) then
            check(QCG:Option("elite") or not QCG:GroupKind(x.qid), "for a group:", x.qid, QCG:Name(x.qid))
            check((QCG:Get(x.qid, "level") or 0) <= LEVEL + QCG.PACE.above, "too hard:", x.qid, QCG:Name(x.qid))
        end
        if mode == "dungeon" and not QCG:IsForXP(QCG.db.guideZone) and not x.extra then
            for _, b in ipairs(QCG:DoBefore(x.qid)) do
                local other = false -- another version of it that is still to come
                for _, r in ipairs(QCG:RivalsOf(b)) do other = other or r ~= x.qid and QCG:CanStillDo(r) end
                check(other or not QCG:HoldsBack(b, x.qid), "passed over:", b, QCG:Name(b), "for", x.qid, QCG:Name(x.qid))
            end
        end
        LOG[#LOG + 1] = x.qid
        check(#LOG <= C_QuestLog.GetMaxNumQuestsCanAccept(), "the quest log is full")
    elseif x.fetch then BAGS[x.target.item] = x.target.count
    elseif x.kind == "do" then
        x.done, SOME[QCG.StepKey(x)] = true, true
        local left = false
        for _, y in ipairs(QCG:GuideSteps()) do left = left or y.kind == "do" and y.qid == x.qid and not y.done end
        if not left then READY[x.qid] = true end
    else
        for n, q in ipairs(LOG) do if q == x.qid then table.remove(LOG, n); break end end
        FLAGGED[x.qid] = true
        quests = quests + 1
        if QCG:IsForXP(QCG.db.guideZone) then forXP = forXP + 1 end
        fire("QUEST_TURNED_IN", x.qid)
    end
    fire("QUEST_LOG_UPDATE"); runTimers()
    local up = LEVEL
    while up < 60 and xp >= NEED[up] do xp, up = xp - NEED[up], up + 1 end
    if up > LEVEL then
        if up % 5 == 0 then io.write(("level %d after %.1f hours, %d quests\n"):format(up, seconds / 3600, quests)) end
        toLevel(up)
    end
end
-- What was done of a quest stays done, also in a route that is made anew.
SOME = {}
local done, objective = QCG.StepDone, QCG.ObjectiveDone
function QCG:StepDone(x) return x.done or SOME[QCG.StepKey(x)] or done(self, x) end
function QCG:ObjectiveDone(qid, target) return SOME[QCG.StepKey({ kind = "do", qid = qid, target = target })] or objective(self, qid, target) end

toLevel(1)
for k, v in (os.getenv("OPTIONS") or ""):gmatch("(%w+)=(%w+)") do QCG.db.options[mode][k] = v == "on" end
local ONLY = tonumber(os.getenv("ONLY") or "")
if mode == "single" then toLevel(tonumber(os.getenv("START") or 1)) end
QCG:StartGuide(mode, mode == "single" and "o" .. ONLY or nil); runTimers()
-- The dungeon quests this character can do in its life: none of them may be lost on the way.
local mine = {}
if ONLY then for area in pairs(QCG.Dungeons) do QCG:ChooseDungeon(area, area == ONLY) end end
local function shown(qid)
    for _, cat in ipairs(QCG.CATEGORIES) do
        if cat.key ~= "dungeon" and cat.key ~= "elite" and not QCG.db.show[cat.key] and QCG:InCategory(qid, cat) then return false end
    end
    return true
end
local own = LEVEL
LEVEL = 60; QCG:Resync()
for qid, q in pairs(QCG.Quests) do
    local d = QCG.Dungeons[q[F.inst] or 0]
    if d and not d[2] and (not ONLY or q[F.inst] == ONLY) and shown(qid) and QCG:CanStillDo(qid) then mine[#mine + 1] = qid end
end
table.sort(mine)
LEVEL = own; QCG:Resync(); runTimers()
if os.getenv("FROM") then
    local was = dofile(os.getenv("FROM"))
    LOG, READY, FLAGGED, BAGS, here = was.log, was.ready, was.flagged, was.bags, was.here
    xp, seconds, quests = was.xp, was.seconds, was.quests
    toLevel(was.level); fire("QUEST_LOG_UPDATE"); runTimers()
end
local last, at, idle, seen = nil, 0, 0, {}
while steps < 20000 do
    QCG:CheckLeg(); runTimers()
    local key = QCG.db.guideZone
    if key ~= last then
        if last and os.getenv("LIST") then io.write(("  level %2d  %-7s %3d quests, %.1f hours\n"):format(LEVEL, last, quests - at, seconds / 3600)) end
        if key then
            legs, seen[key] = legs + 1, (seen[key] or 0) + 1
            local goal = QCG:NextDungeon()
            check(mode ~= "dungeon" or not QCG:IsForXP(key) or goal and goal.level > LEVEL, "levelling up for nothing:", key)
            if goal and os.getenv("LIST") then io.write(("  to level %d for %s\n"):format(goal.level, goal.name)) end
        end
        last, at = key, quests
    end
    local x = QCG:OpenSteps()[1]
    if ONLY and not key and #QCG:GuideSteps() == 0 then break end
    if x then act(x); idle = 0
        if mode == "single" and x.kind == "accept" and QCG:Get(x.qid, "inst") ~= ONLY then -- it goes on after the dungeon, or it is there for one that does or is
            local after = false
            for _, qid in ipairs(QCG:GuideGroup(QCG.db.guideZone).quests) do after = after or qid == x.qid end
            check(after or x.why and (x.why:find("^Needed for") or x.why:find("^Breadcrumb to") or x.why:find("^Closed by") or x.why:find("^Hand in before") or x.why:find("^Only while")),
                "nothing to do with the dungeon:", x.qid, QCG:Name(x.qid), tostring(x.why))
            if os.getenv("STEPS") then io.write("       ", after and "goes on after it" or x.why or "", "\n") end
        end
    elseif mode == "single" then
        if #QCG:GuideSteps() == 0 then break end
        local later = QCG:OpensLater()
        if not check(later[1] ~= nil, "nothing to go on with, and no level for it") and not later[1] then break end
        local names = {}
        for i, y in ipairs(later[1].quests) do names[i] = QCG:Name(y.qid) end
        io.write(("  level %d, level %d needed for %s\n"):format(LEVEL, later[1].level, table.concat(names, ", ")))
        toLevel(later[1].level)
    elseif not key then
        if mode == "level" then io.write("no more legs at level ", LEVEL, ": ", tostring(QCG:LegState()), "\n"); break end
        if LEVEL >= 60 then break end
        io.write(("  no quests left at level %d: %s\n"):format(LEVEL, tostring(QCG:LegState())))
        given, xp = given + 1, 0
        toLevel(LEVEL + 1)
    else
        idle = idle + 1
        if idle > 3 then check(false, "a leg without steps:", key); break end
    end
end
if mode == "dungeon" then
    for _, d in ipairs(QCG:DungeonList()) do
        io.write(("  %-8s level %2d: %2d of %2d quests%s\n"):format(d.area, d.level, d.done, d.quests, d.chosen and "" or " (not ticked)"))
        check(not d.chosen or d.done == d.quests, d.quests - d.done, "quests left undone in", d.area)
    end
    for _, qid in ipairs(mine) do
        local other = QCG:TakenInstead(qid) -- the other one of an either/or
        check(QCG:Status(qid) == "done" or other and QCG:Get(other, "inst"), "a dungeon quest was lost:", qid, QCG:Name(qid), QCG:Status(qid), tostring(select(2, QCG:Status(qid))))
    end
    io.write(("%d of the quests were in zones to level up in; %d levels had no quests left\n"):format(forXP, given))
end
local most = 0
for _, n in pairs(seen) do most = math.max(most, n) end
io.write(("%s %s: level %d, %d legs (one of them %d times), %d steps, %d of them rares and places, %d quests, %.0f hours, %d failed\n"):format(mode, side, LEVEL, legs, most, steps, errands, quests, seconds / 3600, failed))
os.exit(failed == 0 and 0 or 1)
]==]))(mode, side, assert(loadstring("return " .. race[2]))())
