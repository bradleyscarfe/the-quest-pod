-- What a guide does when you don't keep to it, and what it does when the data doesn't know enough: an objective always comes
-- before the hand-in, a quest that is handed in before its turn takes only its own steps away, "On the way" is near the way,
-- and before a trip the quests that go there are taken. For every quest or in every kind of guide; none is named.
-- Usage, from the repo's root: lua5.1 tools/test/order.lua (about a minute)
local s = io.open("tools/test/run.lua"):read("*a")
s = s:sub(1, select(2, s:find("runTimers%(%)", (s:find("\nlocal function fire%(")))))
s = s:gsub("LEVEL = 20", "LEVEL = 12", 1):gsub('return "Alliance" end', 'return "Horde" end', 1):gsub("DONE = %b{}", "DONE = {}", 1)
    :gsub('"Human", "Human", 1', '"Undead", "Scourge", 5', 1)
    :gsub("C_Map%.GetPlayerMapPosition = function", 'C_Map.GetWorldPosFromMapPos = dofile("tools/test/world.lua")(vec)\n%0', 1)
assert(loadstring(s .. [==[

local QCG, F = ns, ns.QuestFields
QCG.THINK_ROUNDS = false
QCG.AuctionStep = nil
LOG, READY, FLAGGED, FAILED, BAGS = {}, {}, {}, {}, {}
local here = { 1420, 61, 52 }
C_Map.GetBestMapForUnit = function() return here[1] end
C_Map.GetPlayerMapPosition = function() return vec(here[2] / 100, here[3] / 100) end
local checks = 0
local function check(ok, ...) checks = checks + 1; if not ok then error(table.concat({ ... }, " "), 2) end end
local function sync() QCG:Resync(); fire("QUEST_LOG_UPDATE"); runTimers() end

-- Every quest in your log that the game lists something to do for has that before its hand-in, in the guide of its zone.
local unknown = 0
C_QuestLog.GetQuestObjectives = function() return { { text = "Something to do: 0/1", numFulfilled = 0, numRequired = 1, finished = false, type = "event" } } end
LEVEL = 60; fire("PLAYER_LEVEL_UP", 60); runTimers()
local byGuide = {}
for key, group in pairs(QCG:GetGroups()) do
    if key:sub(1, 1) == "m" then
        for _, qid in ipairs(group.quests) do
            local st = QCG:Status(qid)
            if (st == "available" or st == "locked") and QCG:CategoryShown(qid) and not byGuide[qid] then
                byGuide[qid] = key
                byGuide[key] = byGuide[key] or {}
                table.insert(byGuide[key], qid)
            end
        end
    end
end
for key, list in pairs(byGuide) do
    if type(list) == "table" then
        table.sort(list)
        for from = 1, #list, 30 do
            LOG = {}
            for i = from, math.min(from + 29, #list) do LOG[#LOG + 1] = list[i] end
            sync()
            local todo, last = {}, {}
            for _, x in ipairs(QCG:BuildGuide(key)) do
                if x.kind == "do" then todo[x.qid] = true
                elseif x.kind == "turnin" and not last[x.qid] then last[x.qid] = todo[x.qid] or false end
            end
            for qid, before in pairs(last) do
                if QCG:IsInLog(qid) then
                    check(before, key .. ": nothing to do before the hand-in of", qid, QCG:Name(qid))
                    if QCG:ObjectiveTargets(qid)[1].rest then unknown = unknown + 1 end
                end
            end
        end
    end
end
LOG = {}; sync()
check(unknown > 0, "none that the data knows nothing of")

-- From here on the game lists nothing for a quest that only sends you to somebody.
C_QuestLog.GetQuestObjectives = function(q) return TalkOnly(q) and {} or { { text = "Something: 0/1", numFulfilled = 0, numRequired = 1, finished = false } } end
local function keyOf(x) return x.kind .. x.qid .. (x.target and x.target.label or "") end
local function play(n)
    for _ = 1, n do
        local x
        for _, y in ipairs(QCG:CurrentStop().steps) do if not x and not y.optional and not QCG:StepDone(y) then x = y end end
        if not x then return end
        if x.spot and x.spot.x then here = { x.spot.map, x.spot.x, x.spot.y } end
        if x.errand then QCG:SkipQuest(x.qid, QCG.db.guideZone)
        elseif x.kind == "accept" then LOG[#LOG + 1] = x.qid
        elseif x.fetch then BAGS[x.target.item] = x.target.count
        elseif x.kind == "do" then READY[x.qid] = true
        else
            for i, q in ipairs(LOG) do if q == x.qid then table.remove(LOG, i); break end end
            FLAGGED[x.qid] = true; fire("QUEST_TURNED_IN", x.qid)
        end
        fire("QUEST_LOG_UPDATE"); runTimers(); QCG:CheckLeg(); runTimers(); QCG:CurrentStop()
    end
end
-- How far a place is from the way between where you are and another.
local function off(sp, to)
    local c, n, w = QCG:PlayerWorldPos()
    if c ~= to.cont then n, w = to.north, to.west end
    local dn, dw = to.north - n, to.west - w
    local long = dn * dn + dw * dw
    local t = long > 0 and math.max(0, math.min(1, ((sp.north - n) * dn + (sp.west - w) * dw) / long)) or 0
    return math.sqrt((sp.north - n - t * dn) ^ 2 + (sp.west - w - t * dw) ^ 2)
end
-- Everywhere its mobs or objects are on a map: its places, and the squares of Data/Areas.lua.
local function grounds(target, map)
    local out = {}
    for _, sp in ipairs(target.spots or {}) do if sp.cont then out[#out + 1] = sp end end
    for _, e in ipairs(target.ents or {}) do
        local str = (QCG.Areas[e[1]][e[2]] or {})[map] or ""
        for i = 1, #str - 1, 2 do
            local cell = (QCG.AreaChars:find(str:sub(i, i), 1, true) - 1) * 64 + QCG.AreaChars:find(str:sub(i + 1, i + 1), 1, true) - 1
            local c, n, w = QCG:WorldPos(map, (math.floor(cell / QCG.AreaGrid) + 0.5) * 100 / QCG.AreaGrid, (cell % QCG.AreaGrid + 0.5) * 100 / QCG.AreaGrid)
            if c then out[#out + 1] = { cont = c, north = n, west = w } end
        end
    end
    return out
end
local early, beside = 0, 0
for _, guide in ipairs({ { "complete", "m1420", 12 }, { "complete", "m1413", 14 }, { "dungeon", nil, 8 }, { "level", nil, 12 } }) do
    local mode, zone, level = guide[1], guide[2], guide[3]
    LOG, READY, FLAGGED, BAGS, here = {}, {}, {}, {}, { 1420, 61, 52 }
    LEVEL = level; fire("PLAYER_LEVEL_UP", level); sync()
    local options = QCG.db.options[mode]
    options.rares, options.places, options.auction = false, false, false
    QCG:StartGuide(mode, zone); runTimers(); QCG:CheckLeg(); runTimers()
    for round = 1, 12 do
        play(5)
        local key = QCG.db.guideZone
        -- What is beside the step has one of its places near it, or near the way there.
        local stop = QCG:CurrentStop()
        if not (key and stop) then break end
        QCG:JoinHere() -- as the guide does while you walk: what you have come past isn't shown
        for _, x in ipairs(stop.steps) do
            local best
            for _, sp in ipairs(x.optional and not x.passed and grounds(x.target or x.starter or {}, stop.spot.map) or {}) do
                for _, y in ipairs(stop.steps) do
                    if not y.optional and y.spot and y.spot.cont == sp.cont then
                        local d = off(sp, y.spot)
                        best = best and math.min(best, d) or d
                    end
                end
            end
            if best then
                check(best <= 200, key .. ": beside the step, but", math.floor(best), "yards from the way to it:", x.qid, QCG:Name(x.qid))
                beside = beside + 1
            end
        end
        -- A quest further on is taken, done and handed in before its turn.
        local steps, other = QCG:GuideSteps(), nil
        local now = {}
        for _, x in ipairs(stop.steps) do now[x.qid] = true end
        for i = #steps, 1, -1 do
            local x = steps[i]
            if x.kind == "accept" and not now[x.qid] and QCG:Status(x.qid) == "available" and i <= #steps * 0.7 then other = x.qid; break end
        end
        if other then
            local was = {}
            for _, x in ipairs(steps) do if x.qid ~= other then was[#was + 1] = keyOf(x) end end
            FLAGGED[other] = true
            fire("QUEST_TURNED_IN", other); fire("QUEST_LOG_UPDATE"); runTimers()
            local after, at, has = {}, 0, {}
            for _, x in ipairs(QCG:GuideSteps()) do
                check(x.qid ~= other, key .. ": handed in, but still a step:", other)
                has[keyOf(x)] = true
                after[#after + 1] = keyOf(x)
            end
            local lost, moved = {}, 0
            for _, k in ipairs(was) do if not has[k] then lost[#lost + 1] = k end end
            for _, k in ipairs(lost) do -- only what the quest itself has closed
                local qid = tonumber(k:match("^%l+(%d+)"))
                check(not QCG:CanStillDo(qid) or QCG:Status(qid) == "done" or mode ~= "complete", key .. ": handing in", other, QCG:Name(other), "early lost", k, QCG:Name(qid), QCG:Status(qid))
            end
            local index = {}
            for i, k in ipairs(after) do index[k] = i end
            for _, k in ipairs(was) do
                if index[k] then
                    if index[k] < at then moved = moved + 1 end
                    at = math.max(at, index[k])
                end
            end
            -- The dungeon and levelling guides may put quests that have just opened in between; what you're at stays.
            for i = 1, math.min(3, #was) do check(index[was[i]] and index[was[i]] <= i + 3, key .. ": handing in", other, QCG:Name(other), "early took", was[i], "from the front") end
            check(mode ~= "complete" or moved <= #was * 0.05, key .. ": handing in", other, QCG:Name(other), "early put", moved, "of", #was, "steps elsewhere")
            check(#lost <= 3 or mode == "level", key .. ": handing in", other, QCG:Name(other), "early lost", #lost, "of", #was, "steps:", table.concat(lost, ", "))
            early = early + 1
        end
    end
end
check(early > 20 and beside > 0, "not enough tried: " .. early .. " handed in early, " .. beside .. " beside a step")

-- A trip is never made for a quest that only goes along on one: near each of its steps is one that the route has anyway.
local along = 0
LOG, READY, FLAGGED, BAGS, here = {}, {}, {}, {}, { 1420, 61, 52 }
LEVEL = 30; fire("PLAYER_LEVEL_UP", 30); sync()
for key in pairs(QCG:GetGroups()) do
    local own, waits = nil, {}
    local function near(a, b) return a and b and QCG:Yards(a.cont, a.north, a.west, b.cont, b.north, b.west) or 1e9 end
    local function settle(to)
        for _, x in ipairs(waits) do check(near(x.spot, to) <= 1000, key .. ": a trip only for", x.qid, QCG:Name(x.qid)) end
        waits = {}
    end
    for _, x in ipairs(QCG:BuildGuide(key)) do
        if x.spot and x.spot.cont then
            if x.why ~= QCG.ALONG then settle(x.spot); own = x.spot
            else
                along = along + 1
                if near(x.spot, own) > 1000 then waits[#waits + 1] = x end
            end
        end
    end
    settle(nil)
end
check(along > 0, "nothing was taken along on a trip")

io.write(("order: %d checks; %d quests with objectives the data doesn't know, %d handed in early, %d things beside a step, %d steps of quests taken along\n"):format(checks, unknown, early, beside, along))
]==]))()
