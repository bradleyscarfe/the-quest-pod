-- What comes first: breadcrumbs before the quests they lead to, and what a quest needs in the bags before the
-- objectives that take it. Every such quest in the data is tried, for one character of each side.
-- Usage, from the repo's root: lua5.1 tools/test/first.lua [Alliance|Horde [race id [class id]]]
local side = arg[1] or "Alliance"
local race, class = arg[2] or side == "Horde" and "8" or "1", arg[3] or "1"
local s = io.open("tools/test/run.lua"):read("*a")
s = s:sub(1, select(2, s:find("runTimers%(%)", (s:find("\nlocal function fire%(")))))
s = s:gsub("LEVEL = 20", "LEVEL = 60", 1):gsub('return "Alliance" end', 'return "' .. side .. '" end', 1):gsub("DONE = %b{}", "DONE = {}", 1)
s = s:gsub('"Human", "Human", 1', '"Race", "Race", ' .. race, 1):gsub('"Warrior", "WARRIOR", 1', '"Class", "CLASS", ' .. class, 1)
assert(loadstring(s .. [==[

local side = ...
local QCG, F = ns, ns.QuestFields
QCG.THINK_ROUNDS = false
for key in pairs(QCG.db.show) do QCG.db.show[key] = true end
QCG.db.options.complete.places, QCG.db.options.complete.rares, QCG.db.options.complete.auction = false, false, false
local checks = 0
local function is(got, want, what) checks = checks + 1; assert(got == want, what .. ": '" .. tostring(got) .. "', not '" .. tostring(want) .. "'") end
local done, inLog = {}, {}
local function now(finished, taken)
    done, inLog = finished or {}, taken or {}
    FLAGGED, LOG, READY = {}, {}, {}
    for qid in pairs(done) do FLAGGED[qid] = true end
    for qid in pairs(inLog) do LOG[#LOG + 1] = qid end
    QCG:Resync(); QCG:Invalidate(); runTimers()
end
C_QuestLog.GetAllCompletedQuestIDs = function()
    local out = {}
    for qid in pairs(done) do out[#out + 1] = qid end
    return out
end
local function groupOf(qid)
    for key, g in pairs(QCG:GetGroups()) do
        for _, id in ipairs(g.quests) do if id == qid then return key end end
    end
end
-- What has to be done before a quest can be taken: { [quest] = true }. `without`: a quest to leave out, if there is another way.
local function past(qid, out, seen, without)
    out, seen = out or {}, seen or {}
    local q = QCG.Quests[qid]
    if not q or seen[qid] then return out end
    seen[qid] = true
    for _, p in ipairs(q[F.pre_all] or {}) do out[p] = true; past(p, out, seen, without) end
    local any = q[F.pre_any] or {}
    local way = any[1] == without and any[2] or any[1]
    if way then out[way] = true; past(way, out, seen, without) end
    return out
end
local sorted = {}
for qid in pairs(QCG.Quests) do sorted[#sorted + 1] = qid end
table.sort(sorted)

---------------------------------------------------------------------- breadcrumbs
-- A breadcrumb that can be taken holds the quest it leads to. Skipped, it lets it go on. Once the other quest is taken
-- or done it is closed, or still there when that is one it doesn't close.
local closed, open, unknown = 0, 0, 0
for _, b in ipairs(sorted) do
    local q = QCG.Quests[b]
    local leads = { unpack(q[F.first] or {}) }
    if q[F.bc_for] then leads[#leads + 1] = q[F.bc_for] end
    for _, t in ipairs(leads) do
        if QCG.Quests[t] and #QCG:RivalsOf(b) == 0 and not QCG:IsRepeatable(b) then
            local before = past(t, past(b), nil, b)
            for _, o in ipairs(QCG:DoBefore(t)) do before[o] = true; past(o, before, nil, b) end
            before[b], before[t] = true, nil
            now(before)
            local ready = QCG:Status(t) == "available" -- this character can take it, with the breadcrumb done
            before[b] = nil
            now(before)
            if ready and QCG:Status(b) == "available" and QCG:HeldBy(t) == b and not past(t, nil, nil, b)[b] then
                local name = b .. " " .. QCG:Name(b) .. ", for " .. t
                local st, why = QCG:Status(t)
                is(st, "locked", name .. " doesn't come first")
                local closes = q[F.bc_for] == t
                assert(why:find("Do " .. QCG:Name(b) .. " first: " .. (closes and "this closes it" or "it leads to this"), 1, true), name .. ": " .. why)
                if not QCG:StarterOf(b) then unknown = unknown + 1 end
                QCG:SkipQuest(b, "m1429")
                is(QCG:Status(t), "available", name .. " was skipped, but still holds it")
                QCG:UnskipQuest(b)
                is(QCG:HeldBy(t), b, name .. " was put back")
                if closes then
                    closed = closed + 1
                    now(before, { [t] = true }); is(QCG:Status(b), "missed", name .. " is still offered with the other in the log")
                    before[t] = true
                    now(before); is(QCG:Status(b), "missed", name .. " is still offered once the other is done")
                else
                    open = open + 1
                    before[t] = true
                    now(before); is(QCG:Status(b), "available", name .. " is said to be closed, though it isn't")
                end
            end
        end
    end
end
assert(closed > 30 and open > 10, "few breadcrumbs tried: " .. closed .. " and " .. open)
is(unknown > 0, true, "none without a known giver")

-- One nobody knows the giver of is a step, and says so. Skipped, the guide goes on with the next quest.
local blind
for _, b in ipairs(sorted) do
    if not blind and QCG:HasFlag(b, QCG.FLAG.BREADCRUMB) and not QCG:StarterOf(b) then
        now(past(b))
        if QCG:Status(b) == "available" and QCG:CanStillDo(b) then blind = b end
    end
end
do
    local nextOne = QCG:Get(blind, "bc_for")
    local key = groupOf(nextOne)
    local function route()
        local at = {}
        for i, x in ipairs(QCG:BuildGuide(key)) do at[x.kind .. x.qid] = i end
        return at
    end
    local at = route()
    assert(at["accept" .. blind] and at["turnin" .. blind] < at["accept" .. nextOne], "the breadcrumb isn't before " .. nextOne)
    local text
    for _, x in ipairs(QCG:BuildGuide(key)) do
        if x.kind == "accept" and x.qid == blind then text = stopText({ steps = { x }, spot = x.spot or {} }, true) end
    end
    assert(text:find("Not known who gives it", 1, true), text)
    QCG:SkipQuest(blind, key)
    at = route()
    assert(not at["accept" .. blind] and at["accept" .. nextOne], "skipped, but the guide doesn't go on")
    QCG:UnskipQuest(blind)
end

---------------------------------------------------------------------- what a quest needs in your bags
-- Its steps come between taking the quest and the objectives that wait for them, in every guide that has the quest.
OBJECTIVES = setmetatable({}, { __index = function() return {} end }) -- the game has said nothing yet
local tried, needing = 0, {}
for _, qid in ipairs(sorted) do
    local needs = {}
    for _, t in ipairs(QCG:ObjectiveTargets(qid)) do if t.need then needs[#needs + 1] = t end end
    if #needs > 0 and not QCG:HasFlag(qid, QCG.FLAG.UNAVAILABLE) then
        now(past(qid)); BAGS = {}
        local st = QCG:Status(qid)
        if st ~= "other" and st ~= "missed" and st ~= "offseason" then needing[#needing + 1] = qid end
    end
end
local function plan(qid)
    return QCG:OrderActions({ qid }, { [qid] = {}, taken = {}, finish = {} }, {}, { [qid] = true }, {}, { home = nil })
end
local function find(steps, item)
    for i, x in ipairs(steps) do if x.target and x.target.need and x.target.item == item then return i, x end end
end
local shown
for _, qid in ipairs(needing) do
    local name = qid .. " " .. QCG:Name(qid)
    local function targets()
        local out = {}
        for _, t in ipairs(QCG:ObjectiveTargets(qid)) do if t.need then out[#out + 1] = t end end
        return out
    end
    BAGS = {}; now(past(qid), { [qid] = true })
    local steps = plan(qid)
    for _, t in ipairs(targets()) do
        local at, x = find(steps, t.item)
        assert(at, name .. ": no step for " .. t.name)
        assert(not QCG:StepDone(x), name .. ": done without it")
        for i, y in ipairs(steps) do
            for _, o in ipairs(t.before) do
                if y.target and y.target.label == o.label then assert(at < i, name .. ": " .. o.label .. " comes before " .. t.name) end
            end
        end
        local text = stopText({ steps = { x }, spot = x.spot or {} }, true)
        assert(text:find(t.name, 1, true) and text:find(" 0/%d+"), name .. ": " .. text)
        shown = shown or text
        tried = tried + 1
    end
    -- With all of it in your bags there is no step.
    for _, t in ipairs(targets()) do BAGS[t.item] = 40 end
    QCG:Invalidate(); runTimers()
    steps = plan(qid)
    for _, t in ipairs(targets()) do
        assert(not find(steps, t.item), name .. ": a step for what is in the bags")
        for _, o in ipairs(t.before) do is(QCG:ObjectiveDone(qid, o), false, name .. ": " .. o.label .. " done by itself") end
    end
    -- Lost: not at once, as it may just have been used, but it is back after a while, or when the quest moves on.
    local first = targets()[1]
    if #first.before > 0 then
        BAGS[first.item] = nil
        assert(not find(plan(qid), first.item), name .. ": back while it is being used")
        NOW = NOW + 121
        assert(find(plan(qid), first.item), name .. ": lost, but no step for it")
        BAGS[first.item] = 40; plan(qid); BAGS[first.item] = nil
        OBJECTIVES[qid] = { { text = "The quest moved on: 1/40", numFulfilled = 1, numRequired = 40, finished = false } }
        assert(find(plan(qid), first.item), name .. ": it takes more, but no step for it")
        OBJECTIVES[qid] = nil
    end
    -- Ready to hand in: nothing to get any more.
    READY[qid] = true; NOW = NOW + 200; QCG:Invalidate(); runTimers()
    steps = plan(qid)
    assert(#steps == 1 and steps[1].kind == "turnin", name .. ": something to get for a quest that is ready")
    READY[qid], BAGS = nil, {}
end
assert(#needing > 35, "few quests that need something: " .. #needing)

-- In the guide's window, game events only: the item, then the objective. When it is lost the item comes first again.
do
    local qid
    for _, id in ipairs(needing) do
        local ts = QCG:ObjectiveTargets(id)
        if not qid and #ts == 2 and ts[1].need and #ts[1].before == 1 and #ts[1].spots > 0 and #ts[2].spots > 0
            and (groupOf(id) or ""):sub(1, 1) == "m" and ts[1].spots[1].map == tonumber(groupOf(id):sub(2)) then qid = id end
    end
    local t = QCG:ObjectiveTargets(qid)[1]
    now(past(qid), { [qid] = true }); BAGS = {}
    for _, id in ipairs(sorted) do -- nothing else to do there
        if id ~= qid and not done[id] then FLAGGED[id], done[id] = true, true end
    end
    QCG:Resync(); runTimers()
    QCG:OpenGuide(groupOf(qid)); runTimers()
    local function step() local x = QCG:CurrentStop().steps[1]; return x.kind == "do" and (x.target.need and "get it" or "use it") or x.kind end
    is(step(), "get it", "the first step of " .. qid)
    BAGS[t.item] = 5; fire("BAG_UPDATE_DELAYED"); runTimers(); is(step(), "use it", "with it in the bags")
    BAGS[t.item] = nil; fire("BAG_UPDATE_DELAYED"); runTimers(); is(step(), "use it", "just used")
    NOW = NOW + 121; fire("BAG_UPDATE_DELAYED"); runTimers(); is(step(), "get it", "lost")
    BAGS[t.item] = 5; fire("BAG_UPDATE_DELAYED"); runTimers(); is(step(), "use it", "got again")
    READY[qid] = true; fire("QUEST_LOG_UPDATE"); runTimers(); is(step(), "turnin", "used")
end
io.write(("%s: %d breadcrumbs closed by the next quest, %d that only come first, %d with no known giver; %d quests need %d things; %d checks passed\n"):format(
    side, closed, open, unknown, #needing, tried, checks))
io.write(shown, "\n")
]==]))(side)
