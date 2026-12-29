--[[ The kinds of guide. The completionist guide is the zone you picked, with every quest of it (Guide.lua). Those
here leave quests out. Two choose where to go themselves, one leg after another:
  dungeon  the dungeons you ticked, the easiest first. Its quests and all that comes before them are what the route is
           made of, from the level you are now: also those you are too low for yet, each as soon as you are up to it.
           Other quests are only in it where the way goes past them, or as far as you need their experience to get to the
           level the dungeon is for (pickFill). Nothing in the dungeon is done before every quest for it that is given
           outside is in your log. The chains that go on after it are part of it, to their last quest;
  level    the zone that gives the most experience an hour with quests, without those that take more time than
           they are worth.
And one is for a dungeon you pick:
  single   all quests of that one dungeon, with the chains that lead to them and go on after them, and nothing else. It
           doesn't level you up: what you are too low for is listed by the level it opens at.
A leg is a guide like a zone's, with a key of its own: "d" and the AreaID of a dungeon, "o" and that when it is the only one,
or "l" and the UiMapID of a zone ("m" and "z" are the completionist's). All are made by the rules of every guide (OrderActions); what differs is
here, and no quest, zone or dungeon is named. ]]--
local _, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local F, FLAG = QCG.QuestFields, QCG.FLAG
local band, floor = bit.band, math.floor

QCG.MODES = {
    { value = "level", text = "Speed levelling", tip = "The quests that give the most experience for your time. Goes on to the next zone when that is quicker." },
    { value = "complete", text = "Completionist", tip = "Every quest in the game, one zone at a time. No breadcrumb is missed and every chain is finished." },
    { value = "dungeon", text = "Dungeon levelling", tip = "All quests of the dungeons you choose, with every chain that unlocks them. Other quests only on the way, or to reach the level of the next dungeon." },
    { value = "single", text = "Dungeon quests", tip = "All quests of the one dungeon you choose, with the chains that unlock them. Nothing else, and no levelling." },
}

-- What the levelling guide reckons with: seconds, and experience as Classic gives it.
QCG.PACE = {
    speed = 7,         -- yards a second, running
    kill = 20,         -- to find, kill and recover from one mob of your level
    harder = 0.15,     -- that much longer for each level it is above yours
    drops = 2.5,       -- mobs killed for each item looted
    object = 12,       -- to find and use one object
    talk = 8,          -- to take a quest or hand one in
    group = 2,         -- that many times longer for a quest that asks for a group
    errand = 60,       -- to buy what is needed at an auction house
    unknown = 180,     -- to find out what a quest wants, or where, when that isn't known
    above = 3,         -- quests up to so many levels above yours
    worth = 0.7,       -- a quest stays when it gives at least this share of the guide's experience an hour
    start = 600,       -- a zone has to make up for this much: so one quest is no reason to go
    change = 1.3,      -- so many times better another zone has to be to leave this one before it is finished
    zones = 4,         -- so many zones are looked at closely
    later = 2,         -- and so many for a level that is still to come
    trip = 3,          -- so many of a dungeon's quests have to be open to go there for them, or all there are for now
    levelYards = 10,   -- as LEVEL_YARDS: the order of the levels hardly matters here
    starts = 10,       -- mobs killed for an item that starts a quest
    spare = 1.05,      -- so much of the experience you need is planned for
    wait = 2,          -- so many levels off a quest may be for its dungeon to wait for it, in the guide of that one
    stays = 1.25,      -- so many times better a quest has to be to take the place of one that was planned
}
-- The experience each level takes in Classic, from 1 to 59.
local TO_NEXT = { 400, 900, 1400, 2100, 2800, 3600, 4500, 5400, 6500, 7600, 8800, 10100, 11400, 12900, 14400, 16000, 17700, 19400,
    21300, 23200, 25200, 27300, 29400, 31700, 34000, 36400, 38900, 41400, 44300, 47400, 50800, 54500, 58600, 62800, 67100, 71600,
    76100, 80800, 85700, 90700, 95800, 101000, 106300, 111800, 117500, 123200, 129100, 135100, 141200, 147500, 153900, 160400,
    167100, 173900, 180800, 187900, 195000, 202300, 209800 }
local NEAR = 250 -- yards: other quests done this close to where a dungeon's own quests take you are done along with them
local TOWN = 1000 -- yards: as far from there may be who gives them and who takes them
local FAR = 20000

---------------------------------------------------------------------- which guide it is
function QCG:GuideMode() return self.db and self.db.guideMode or "complete" end
local MODE_OF = { d = "dungeon", o = "single", l = "level" }
local function modeOf(key) return key and MODE_OF[key:sub(1, 1)] or "complete" end
local function idOf(key) return tonumber(key:sub(2)) end
local function isDungeon(key) return key ~= nil and key:sub(1, 1) == "d" end
local function isSingle(key) return key ~= nil and key:sub(1, 1) == "o" end
-- Whether a leg is a zone chosen for its experience.
local function forXP(key) return key ~= nil and key:sub(1, 1) == "l" end
function QCG:IsForXP(key) return forXP(key) end

-- The dungeon that all here is about when that is one you picked, and not those you ticked; nil when it is those.
local within -- as if it was this one
local function only()
    if within then return within end
    local key = QCG:GuideMode() == "single" and QCG.db.guideZone
    return key and isSingle(key) and idOf(key) or nil
end
local function asOnly(area, fn)
    within = area
    local ok, a, b = pcall(fn)
    within = nil
    if not ok then error(a, 0) end
    return a, b
end
-- What was worked out of a kind since something last changed; apart for each dungeon that is the only one.
local kept, keptFor = {}, nil
local function notes(kind)
    if keptFor ~= QCG.changes then kept, keptFor = {}, QCG.changes end
    local one = only() or 0
    kept[kind] = kept[kind] or {}
    kept[kind][one] = kept[kind][one] or {}
    return kept[kind][one]
end

-- The quests of each dungeon. Built once.
local ofDungeon
local function questsOf(area)
    if not ofDungeon then
        ofDungeon = {}
        for qid, q in pairs(QCG.Quests) do
            local inst = q[F.inst]
            if inst and band(q[F.flags] or 0, FLAG.UNAVAILABLE) == 0 then
                ofDungeon[inst] = ofDungeon[inst] or {}
                table.insert(ofDungeon[inst], qid)
            end
        end
        for _, list in pairs(ofDungeon) do table.sort(list) end
    end
    return ofDungeon[area] or {}
end

-- The quests that chains go on with after a dungeon's own, to the last one; but not what is done in another dungeon, and what
-- comes after that: those are for the guide of that one. Built once.
local opens, afterDungeon = nil, {}
local function followersOf(area)
    if not opens then
        opens = {} -- [quest] = those that need it
        for qid, q in pairs(QCG.Quests) do
            for _, list in ipairs({ q[F.pre_all] or {}, q[F.pre_any] or {}, { q[F.parent] }, { q[F.after] } }) do
                for _, p in ipairs(list) do
                    opens[p] = opens[p] or {}
                    table.insert(opens[p], qid)
                end
            end
        end
    end
    local out = afterDungeon[area]
    if not out then
        out = {}
        local seen, at = {}, 1
        local function follow(qid)
            for _, id in ipairs(opens[qid] or {}) do
                if not seen[id] and not QCG:Get(id, "inst") and band(QCG:Get(id, "flags") or 0, FLAG.UNAVAILABLE) == 0 then
                    seen[id], out[#out + 1] = true, id
                end
            end
        end
        for _, qid in ipairs(questsOf(area)) do follow(qid) end
        while out[at] do
            follow(out[at])
            at = at + 1
        end
        table.sort(out)
        afterDungeon[area] = out
    end
    return out
end

function QCG:DungeonName(area)
    local name = C_Map.GetAreaInfo and C_Map.GetAreaInfo(area)
    return name or self.Dungeons[area] and self.Dungeons[area][1] or "Dungeon"
end

-- A dungeon quest shows whatever the dungeon and elite filters say: it was asked for by its dungeon.
local function wanted(qid)
    for _, cat in ipairs(QCG.CATEGORIES) do
        if cat.key ~= "dungeon" and cat.key ~= "raid" and cat.key ~= "elite" and not QCG.db.show[cat.key] and QCG:InCategory(qid, cat) then return false end
    end
    return true
end

-- What a leg is called and which quests it is for, as the groups of the quest list have it.
local legs = {}
local function legGroup(key)
    local g = legs[key]
    if g then return g end
    if isDungeon(key) or isSingle(key) then
        local area, quests = idOf(key), {}
        if not QCG.Dungeons[area] then return end
        for _, list in ipairs({ questsOf(area), followersOf(area) }) do
            for _, qid in ipairs(list) do quests[#quests + 1] = qid end
        end
        g = { key = key, name = QCG:DungeonName(area), quests = quests, counts = wanted }
    else
        local zone = QCG:GetGroups()["m" .. idOf(key)]
        if not zone then return end
        g = { key = key, name = zone.name, quests = zone.quests }
    end
    legs[key] = g
    return g
end
function QCG:GuideGroup(key)
    if not key then return end
    if modeOf(key) == "complete" then return self:GetGroups()[key] end
    return legGroup(key)
end

---------------------------------------------------------------------- where a quest takes place
local function spotAt(map, x, y)
    if not (map and x) then return end
    local cont, north, west = QCG:WorldPos(map, x, y)
    return cont and { map = map, x = x, y = y, cont = cont, north = north, west = west } or nil
end
local function apart(a, b) return QCG:Yards(a.cont, a.north, a.west, b.cont, b.north, b.west) or FAR end
local function way(a, b)
    if not (a and b and a.cont and b.cont) then return 0 end
    return QCG.TravelYards and QCG:TravelYards(a, b, FAR) or apart(a, b)
end

local giver, taker = {}, {} -- [quest] = spot, or false
local function giverOf(qid)
    if giver[qid] == nil then
        local _, _, map, x, y = QCG:StarterOf(qid)
        giver[qid] = spotAt(map, x, y) or false
    end
    return giver[qid] or nil
end
local function takerOf(qid)
    if taker[qid] == nil then taker[qid] = spotAt(QCG:EnderOf(qid)) or false end
    return taker[qid] or nil
end

-- A dungeon's entrance, as a spot; the first when there are several. `inside`: the dungeon behind it.
local doors = {}
local function doorOf(area)
    if doors[area] == nil then
        local d = QCG.Dungeons[area]
        local sp = d and spotAt(d[3], d[4], d[5])
        if sp then sp.inside = area end
        doors[area] = sp or false
    end
    return doors[area] or nil
end
-- Where a step without a place on any map is done, as far as that is in a dungeon: what no map has of its quests is there.
function QCG:DoorFor(x)
    if x.errand then return end
    local inst = self:Get(x.qid, "inst")
    if not inst then return end
    local door = doorOf(inst)
    if not door then return end
    local sp = {}
    for k, v in pairs(door) do sp[k] = v end
    sp.label = x.spot and x.spot.label
    return sp
end

---------------------------------------------------------------------- the level of a dungeon
-- The level a dungeon is for: when half its quests can be taken and are no more than a little harder than you.
-- It comes up again for those that ask for more. Nil when it has none for you. Second: how hard they are.
local ALLOWED = { other = true, unavailable = true, unknown = true, offseason = true, noskill = true, missed = true }
local function forLevel(area)
    local asks, levels = {}, {}
    for _, qid in ipairs(questsOf(area)) do
        if not ALLOWED[QCG:Status(qid)] and wanted(qid) or QCG:Status(qid) == "done" then
            asks[#asks + 1] = QCG:Get(qid, "req") or 0
            levels[#levels + 1] = QCG:Get(qid, "level") or 0
        end
    end
    if #asks == 0 then return end
    table.sort(asks)
    table.sort(levels)
    local ask, level = asks[math.ceil(#asks / 2)], levels[math.ceil(#levels / 2)]
    return math.max(ask, level - 2), level
end

---------------------------------------------------------------------- what leads to a dungeon's quests
-- Told each quest that comes before one and isn't done: of several that will do, the one BuildGuide takes.
local function chainOf(qid, add, seen)
    local q = QCG.Quests[qid]
    local function follow(p)
        if not p or seen[p] or QCG:IsCompleted(p) then return end
        seen[p] = true
        add(p)
        chainOf(p, add, seen)
    end
    for _, p in ipairs(q[F.pre_all] or {}) do if not QCG:Meets(qid, p) then follow(p) end end
    local pick, rank
    for _, p in ipairs(q[F.pre_any] or {}) do
        local r = QCG:IsCompleted(p) and 3 or QCG:IsPicked(p) and 2 or QCG:CanStillDo(p) and 1 or 0
        if r > (rank or 0) then pick, rank = p, r end
    end
    follow(pick)
    follow(q[F.parent])
    follow(q[F.after])
end

-- Whether a quest is done in a dungeon, or only opens up after one that is: it is no help in getting to the level for it.
local function behind(qid, area)
    local is = QCG:Get(qid, "inst") == area
    if not is then chainOf(qid, function(p) is = is or QCG:Get(p, "inst") == area end, { [qid] = true }) end
    return is
end

local function ticked(area)
    local one = only()
    if one then return area == one end
    local on, d = (QCG.db.dungeons or {})[area], QCG.Dungeons[area]
    if on == nil then return d ~= nil and not d[2] end -- dungeons are in unless you untick them, raids once you tick them
    return on
end
-- A quest of a dungeon you ticked, that you can still do.
local function ofYours(qid)
    local inst = QCG:Get(qid, "inst")
    return inst ~= nil and ticked(inst) and wanted(qid) and QCG:Status(qid) ~= "done" and QCG:CanStillDo(qid)
end

-- What a dungeon's chains go on with, as far as those don't wait for another dungeon.
local function followUps(area)
    local lists = notes("followUps")
    if not lists[area] then
        local out = {}
        for _, qid in ipairs(followersOf(area)) do
            local other = false
            chainOf(qid, function(p)
                local inst = QCG:Get(p, "inst")
                other = other or inst ~= nil and inst ~= area
            end, { [qid] = true })
            if not other and wanted(qid) then out[#out + 1] = qid end
        end
        lists[area] = out
    end
    return lists[area]
end

-- Whether a quest is one of your dungeons', comes before one of those, or is what their chains go on with.
local function inChains(qid)
    local known = notes("chains")
    if not known.all then
        known.all = {}
        local all = known.all
        local function add(id)
            if all[id] then return end
            all[id] = true
            chainOf(id, function(p) all[p] = true end, { [id] = true })
        end
        for area in pairs(QCG.Dungeons) do
            if ticked(area) then
                for _, id in ipairs(questsOf(area)) do if ofYours(id) then add(id) end end
                for _, id in ipairs(followUps(area)) do if QCG:Status(id) ~= "done" and QCG:CanStillDo(id) then add(id) end end
            end
        end
    end
    return known.all[qid] or false
end
-- The level you are up to a quest on the way to one of a dungeon's: not much harder than you, or when it is one of another
-- dungeon, the level of that.
local function readyAt(qid, area)
    local inst = QCG:Get(qid, "inst")
    if inst == area then return forLevel(area) or 0 end
    return inst and forLevel(inst) or not inst and (QCG:Get(qid, "level") or 0) - QCG.PACE.above or 0
end
-- The level a dungeon's quest can be done at, with all that comes before it.
local function asks(qid)
    local most, area = QCG:Get(qid, "req") or 0, QCG:Get(qid, "inst")
    local function count(p) most = math.max(most, QCG:Get(p, "req") or 0, readyAt(p, area)) end
    local function first(p) for _, b in ipairs(QCG:DoBefore(p)) do if inChains(b) and QCG:HoldsBack(b, p) then count(b) end end end
    first(qid)
    chainOf(qid, function(p) count(p); first(p) end, { [qid] = true })
    return most
end
-- The level you go into a dungeon at: what it is for, or more when one of its quests asks for that, as they are all taken
-- before. Nil when it has none for you.
local function entryLevel(area)
    local entry = notes("entry")
    if entry[area] == nil then
        local most, middle = forLevel(area)
        for _, qid in ipairs(most and questsOf(area) or {}) do
            if ofYours(qid) and QCG:Status(qid) ~= "active" and not QCG:OutLevelled(qid) then most = math.max(most, asks(qid)) end
        end
        entry[area] = { most, middle }
    end
    return unpack(entry[area])
end
-- Whether you aren't up to a leg's dungeon yet.
function QCG:TooLowFor(key)
    local level = isDungeon(key) and entryLevel(idOf(key))
    return (level or 0) > (UnitLevel("player") or 1)
end
-- Whether the guide of one dungeon has a quest for it that you are nearly up to (PACE.wait): then you go in with that one too.
-- For what opens many levels later you go in again.
local function waitsFor(key)
    local area, low = idOf(key), {}
    local steps, most = QCG:GuideSteps(), (UnitLevel("player") or 1) + QCG.PACE.wait
    for _, x in ipairs(steps) do
        if x.kind == "accept" and QCG:Status(x.qid) == "lowlevel" then low[x.qid] = QCG:Get(x.qid, "req") end
    end
    for _, x in ipairs(steps) do
        if x.kind == "accept" and QCG:Get(x.qid, "inst") == area then
            local level, later = low[x.qid] or 0, false -- later: only given for what is done in there
            chainOf(x.qid, function(p) level, later = math.max(level, low[p] or 0), later or QCG:Get(p, "inst") == area end, { [x.qid] = true })
            if level > 0 and level <= most and not later then return true end
        end
    end
    return false
end
-- Whether you aren't up to what the guide has you do in a dungeon yet: its own waits for all of its quests, another one
-- that a chain goes through only for what it is for. The guide of one dungeon goes by the levels the game asks for.
function QCG:TooLowInside(area)
    local key = self.db.guideZone
    if isSingle(key) then return area == idOf(key) and waitsFor(key) end
    if key == "d" .. area then return self:TooLowFor(key) end
    local through = notes("through")
    through[area] = through[area] or forLevel(area) or 0
    return through[area] > (UnitLevel("player") or 1)
end
-- The level you can do a quest at, with all that comes before it: what each asks for, not much harder than you, and what
-- another dungeon is for when it is done in there. `area`: the dungeon that is levelled up for.
local function openAt(qid, area)
    local most = 0
    local function count(p)
        local inst = QCG:Get(p, "inst")
        most = math.max(most, QCG:Get(p, "req") or 0, (QCG:Get(p, "level") or 0) - QCG.PACE.above, inst and inst ~= area and forLevel(inst) or 0)
    end
    count(qid)
    chainOf(qid, count, { [qid] = true })
    return most
end
-- The experience from now until you are a level.
local function xpTo(level)
    local own = UnitLevel("player") or 1
    if level <= own then return 0 end
    local have, all = UnitXP and UnitXP("player") or 0, UnitXPMax and UnitXPMax("player") or 0
    local per = all > 0 and TO_NEXT[own] and all / TO_NEXT[own] or 1 -- the game may ask for more or less than Classic
    local sum = -have
    for l = own, level - 1 do sum = sum + (TO_NEXT[l] or 0) * per end
    return math.max(sum, 0)
end
-- Whether taking a quest would cost you one of those.
local function costsOne(qid)
    if inChains(qid) then return false end
    for _, list in ipairs({ QCG:DoBefore(qid), QCG:RivalsOf(qid) }) do
        for _, b in ipairs(list) do if inChains(b) and QCG:HoldsBack(b, qid) then return true end end
    end
    return false
end

---------------------------------------------------------------------- what a guide takes in
local function harder(qid, own) return (QCG:Get(qid, "level") or 0) - (own or QCG:OwnLevel()) end

-- A quest outside dungeons that isn't too hard, for the levelling guide. Those for a group only with that option on.
local spoken -- a function: whether a quest isn't to be had for its experience, while pickFill looks at zones
local function suits(qid)
    local kind = QCG:GroupKind(qid)
    if spoken and spoken(qid) then return false end
    return kind ~= "dungeon" and kind ~= "raid" and not QCG:Get(qid, "inst") and QCG:CategoryShown(qid) and harder(qid) <= QCG.PACE.above
end
local function worthIt(qid) return suits(qid) and not QCG:OutLevelled(qid) end
-- The leg you are about to leave for a better zone: what you have taken there is finished first, and nothing new taken.
local leaving
function QCG:LeavingLeg() return leaving end

-- The quests to hand in on each map. Built once.
local endingOn
local function handedInOn(map)
    if not endingOn then
        endingOn = {}
        for qid in pairs(QCG.Quests) do
            local m = QCG:EnderOf(qid)
            if m then
                endingOn[m] = endingOn[m] or {}
                table.insert(endingOn[m], qid)
            end
        end
        for _, list in pairs(endingOn) do table.sort(list) end
    end
    return endingOn[map] or {}
end

local function openTo(qid)
    local st = QCG:Status(qid)
    return st == "available" and not QCG:NameInLog(qid)
end

local RULES = {}
--[[ The rules of a leg, for BuildGuide:
allows(qid, key)     whether a quest may be in it
targets(key)         the quests it is for
before(b, qid, extra)  whether a quest that another one closes, or that leads on to it, is done first: nil when that
                     doesn't matter, "try", or "wait" when the other one waits for it (extra: that is only an extra)
errands(key, in)     what else there is to do on the way (World.lua); without it that is what its map has
more(key, in, open, why, fill)  others that go with them, each { quest, what it is in it for }: called again until it finds
                     none. in[qid] = in the guide (true) or left out (false); open(qid) = whether what comes before it is
                     in the guide or done; why[qid] = what it is in it for, why.extra[qid] = as one of these others or for
                     one; fill: see BuildGuide
strays(key, in, why) those that are not worth it after all, now that it is known where the guide goes: { [qid] = true }
upTo(key)            the level it plans ahead for; nil when that is your own
ahead(key, why)      what that takes, for OrderActions ]]--
QCG.CLOSE_BY, QCG.FILL, QCG.ALONG = "Close to the way", "For the experience", "Goes where the guide goes"
RULES.level = {
    allows = function(qid) return suits(qid) end,
    targets = function(key)
        local out = {}
        for _, qid in ipairs(legGroup(key).quests) do
            if worthIt(qid) and (key ~= leaving or QCG:Status(qid) == "active") then out[#out + 1] = qid end
        end
        return out
    end,
    -- What takes place in the zone or ends there: errands and breadcrumbs into it, and what you carry.
    more = function(key, has, open)
        local out, map = {}, idOf(key)
        for _, list in ipairs({ QCG:QuestsTakingPlaceOn(map), handedInOn(map) }) do
            for _, qid in ipairs(list) do
                if has[qid] == nil and worthIt(qid) and (QCG:Status(qid) == "active" or key ~= leaving and giverOf(qid) and takerOf(qid)
                    and (openTo(qid) or QCG:Status(qid) == "locked" and open(qid))) then out[#out + 1] = { qid, QCG.CLOSE_BY } end
            end
        end
        return out
    end,
}

-- Places by the square of the world they are in, so that what is near one is found without looking at all of them.
local SQUARE = 1000 -- yards; the furthest `close` can look
local function squares(places)
    local by = {}
    for _, p in ipairs(places) do
        if p.cont then
            local key = p.cont * 1e6 + floor(p.north / SQUARE) * 1000 + floor(p.west / SQUARE)
            by[key] = by[key] or {}
            table.insert(by[key], p)
        end
    end
    return by
end
-- Whether something is within some yards of one of the places the guide goes to (squares).
local function close(sp, by, yards)
    if not (sp and sp.cont) then return false end
    local at = sp.cont * 1e6 + floor(sp.north / SQUARE) * 1000 + floor(sp.west / SQUARE)
    for i = -1000, 1000, 1000 do
        for j = -1, 1 do
            for _, p in ipairs(by[at + i + j] or {}) do
                if p.cont == sp.cont and (p.north - sp.north) ^ 2 + (p.west - sp.west) ^ 2 <= yards ^ 2 then return true end
            end
        end
    end
    return false
end
-- Where a quest takes you: who gives it, unless you have it, the place nearest to that for each thing to do, and who takes it.
-- `all`: also what has no place.
local function placesFor(qid, into)
    local from, to = giverOf(qid), takerOf(qid)
    local have = QCG:Status(qid) == "active"
    if from and not have then into[#into + 1] = from end
    local near = from or to
    for _, t in ipairs(QCG:ObjectiveTargets(qid)) do
        local best, bestD
        for _, sp in ipairs(not (have and QCG:ObjectiveDone(qid, t)) and t.spots or {}) do
            local d = near and apart(near, sp) or 0
            if not best or d < bestD then best, bestD = sp, d end
        end
        into[#into + 1] = best
    end
    into[#into + 1] = to
    return into
end
-- Where the quests of a guide take you, but for those that are only in it as extras (`all`: those too); in a dungeon's
-- guide also the way in, once you are up to it. Where a chain goes on after the dungeon comes in once you are done there.
local function placesOf(key, has, why, all)
    local area = (isDungeon(key) or isSingle(key)) and idOf(key) or nil
    local places = { area and not QCG:TooLowFor(key) and doorOf(area) or nil }
    for qid, on in pairs(has) do
        if on and (all or not why.extra[qid]) and not (area and QCG:Get(qid, "inst") ~= area and behind(qid, area)) then placesFor(qid, places) end
    end
    return places
end
-- Whether a quest is done where the guide goes anyway: every objective of which a place is known, or without one the
-- hand-in. Who gives it and who takes it may be a little further away; so far, too, when all it wants is to go from one
-- place on the way to another.
local function doneThere(qid, places)
    local from, to, known = giverOf(qid), takerOf(qid), false
    if not (from and to and close(from, places, TOWN)) then return false end
    for _, t in ipairs(QCG:ObjectiveTargets(qid)) do
        if #t.spots > 0 then
            local one = false
            for _, sp in ipairs(t.spots) do if close(sp, places, NEAR) then one = true; break end end
            if not one then return false end
            known = true
        end
    end
    local yards = (known or from.map ~= to.map) and TOWN or NEAR
    return close(from, places, yards) and close(to, places, yards)
end

-- What goes along on the trips a guide makes to other zones: quests that send you from one place it goes to anyway to
-- another, and what you can hand in there. has[quest] = true: what is in the guide; `home`: its own map.
function QCG:TripQuests(has, home)
    local out, places, away = {}, {}, {}
    for qid, on in pairs(has) do if on then placesFor(qid, places) end end
    for _, sp in ipairs(places) do if sp.map and sp.map ~= home then away[#away + 1] = sp end end
    if #away == 0 then return out end
    places, away = squares(places), squares(away)
    local function costs(qid) -- a choice you are to make, or something that is lost by it
        for _, id in ipairs(self:RivalsOf(qid)) do if has[id] or self:CanStillDo(id) then return true end end
        for _, id in ipairs(self:DoBefore(qid)) do if not has[id] and self:HoldsBack(id, qid) then return true end end
        return false
    end
    for qid in pairs(self.Quests) do
        if has[qid] == nil then
            local st = self:Status(qid)
            local to = (st == "available" or st == "active") and takerOf(qid)
            if to and close(to, away, TOWN) then
                local from = giverOf(qid)
                if st == "active" then
                    if self:IsLogComplete(qid) then out[#out + 1] = qid end
                elseif from and from.map ~= to.map and not self:Get(qid, "inst") and self:CategoryShown(qid) and not self:OutLevelled(qid)
                    and harder(qid) <= QCG.PACE.above and openTo(qid) and not self:FetchLeft(qid) and doneThere(qid, places) and not costs(qid) then
                    out[#out + 1] = qid
                end
            end
        end
    end
    table.sort(out)
    return out
end

-- Which of those a route would make a trip for after all, now that its steps are in order: some step of it has no other
-- step of the route right before or after it that is near. Those are left out: off[quest] = true.
function QCG:OffTrips(steps, why, from)
    local off, before, waiting = {}, from, {}
    local function near(sp, to) return to ~= nil and sp.cont == to.cont and apart(sp, to) <= SQUARE end
    local function settle(to) -- what waited for the next step of the route itself
        for _, x in ipairs(waiting) do if not near(x.spot, to) then off[x.qid] = true end end
        waiting = {}
    end
    for _, x in ipairs(steps) do
        if x.spot and x.spot.cont then
            if why[x.qid] ~= self.ALONG then
                settle(x.spot)
                before = x.spot
            elseif not near(x.spot, before) then
                waiting[#waiting + 1] = x
            end
        end
    end
    settle(nil)
    return off
end

-- Quests that start from something a mob drops are only worth it where you are among those mobs for another quest, or go
-- past them: nobody goes hunting for one, unless something else needs it. strays[quest] = true for the others.
local function startsFar(key, has, why)
    local out, places = {}, nil
    for qid, on in pairs(has) do
        local kind, item = QCG:StarterOf(qid)
        if on and kind == "item" and (why.extra[qid] or forXP(key)) and QCG:Status(qid) ~= "active" and QCG:ItemCount(item) == 0 then
            if not places then
                places = {}
                for id, also in pairs(has) do if also and QCG:StarterOf(id) ~= "item" then placesFor(id, places) end end
                places = squares(places)
            end
            local near, data = false, QCG.Items[item] or {}
            for i, list in ipairs({ data[2] or {}, data[3] or {} }) do
                for _, id in ipairs(list) do
                    local rec = (i == 1 and QCG.Npcs or QCG.Objects)[id]
                    for area, points in pairs(rec and rec[i == 1 and 3 or 2] or {}) do
                        local map = QCG.AreaToMap[area]
                        for n = 1, map and not near and #points - 1 or 0, 2 do near = near or close(spotAt(map, points[n], points[n + 1]), places, NEAR) end
                    end
                end
            end
            if not near then out[qid] = true end
        end
    end
    return out
end
RULES.level.strays = startsFar

-- The hardest quests outside a dungeon that its guide takes in.
local function hardest(area) return math.max((entryLevel(area) or 1) - 1, UnitLevel("player") or 1) + QCG.PACE.above end
-- The level you need for a step on the way to a dungeon, and the level you need to be to take a quest. `inside`: the other
-- dungeon it is done in.
local function levelFor(x, inside)
    local least = inside and forLevel(inside) or 0
    if x.errand or x.kind == "turnin" then return least end
    return math.max(least, x.kind == "accept" and QCG:Get(x.qid, "req") or x.kind == "do" and (QCG:Get(x.qid, "level") or 0) - QCG.PACE.above or 0)
end
local effort -- further down
-- The experience a step gives, as far as it is planned with.
local function gainOf(x)
    if x.errand or x.kind == "accept" then return 0 end
    if x.kind == "turnin" then return QCG:QuestXP(x.qid) end
    return select(2, effort(x))
end

RULES.dungeon = {
    strays = startsFar,
    upTo = function(key)
        local level = entryLevel(idOf(key))
        return level and level > (UnitLevel("player") or 1) and level or nil
    end,
    ahead = function(key, why)
        local by = {} -- [level] = the experience to it
        local function to(level)
            if not by[level] then by[level] = xpTo(level) end
            return by[level]
        end
        local fill = QCG:RouteFill(key)
        -- Those for the experience in a zone wait until you are to go there.
        local function planned(x) return x.kind == "accept" and type(fill[x.qid]) == "table" and fill[x.qid].from or 0 end
        return { gain = gainOf, last = to(entryLevel(idOf(key)) or 1),
            needs = function(x, inside) return to(math.max(levelFor(x, inside), planned(x))) end,
            core = function(x) return not (x.errand or why.extra[x.qid]) end }
    end,
    -- It is one of its quests or in a chain that leads to one, or not too hard for one on the way.
    allows = function(qid, key)
        local area = idOf(key)
        if QCG:Status(qid) == "active" then return true end
        if QCG:Get(qid, "inst") or inChains(qid) then return readyAt(qid, area) <= math.max(entryLevel(area) or 1, UnitLevel("player") or 1) end
        return (QCG:Get(qid, "level") or 0) <= hardest(area)
    end,
    targets = function(key)
        local out, area = {}, idOf(key)
        local function add(list, from)
            for _, qid in ipairs(list) do
                if wanted(qid) and not QCG:OutLevelled(qid) and not (from and behind(qid, from)) then out[#out + 1] = qid end
            end
        end
        add(questsOf(area))
        add(followUps(area))
        -- While it takes you up to a level: also where the chains of a dungeon you have been in go on.
        for other in pairs(QCG:TooLowFor(key) and QCG.Dungeons or {}) do
            if other ~= area and ticked(other) then add(followUps(other), other) end
        end
        return out
    end,
    before = function(b, qid, extra)
        if QCG:Get(b, "inst") then return ofYours(b) and "wait" or nil end
        -- For one that is only in it as an extra, when that is given right there.
        local from, to = extra and giverOf(b), giverOf(qid)
        return inChains(b) and "wait" or (not extra or from and to and from.cont == to.cont and apart(from, to) <= NEAR) and "try" or nil
    end,
    errands = function(key, has, why)
        local out, maps = {}, {}
        if not QCG.ErrandsOn then return out end
        local places = placesOf(key, has, why)
        for _, p in pairs(places) do if p.map then maps[#maps + 1] = p.map end end
        table.sort(maps)
        places = squares(places)
        for i, map in ipairs(maps) do
            if map ~= maps[i - 1] then
                for _, x in ipairs(QCG:ErrandsOn(map)) do
                    for _, sp in ipairs(x.target.spots) do
                        if close(sp, places, NEAR) then out[#out + 1] = x; break end
                    end
                end
            end
        end
        return out
    end,
    more = function(key, has, open, why, fill)
        local out, own = {}, UnitLevel("player") or 1
        local function can(qid) return openTo(qid) or QCG:Status(qid) == "locked" and open(qid) end
        -- What it needs for the experience; and what you took for that is finished, also once it is no longer needed.
        for qid in pairs(fill or QCG:RouteFill(key)) do
            if has[qid] == nil and (QCG:Status(qid) == "active" or QCG:TooLowFor(key) and not QCG:Get(qid, "inst") and can(qid)) then out[#out + 1] = { qid, QCG.FILL } end
        end
        for qid in pairs(fill and {} or QCG:InRoute(key)) do
            if has[qid] == nil and QCG:Status(qid) == "active" then out[#out + 1] = { qid, QCG.FILL } end
        end
        if #out > 0 then return out end
        -- Then what is on the way: where its own quests take you, once you are up to those; or from one place to another.
        local places, all, there = squares(placesOf(key, has, why)), squares(placesOf(key, has, why, true)), nil
        for qid, on in pairs(has) do
            if on and not why.extra[qid] then there = math.min(there or 100, math.max(own, QCG:Get(qid, "req") or 0)) end
        end
        for qid in pairs(QCG.Quests) do
            if has[qid] == nil and QCG:Status(qid) ~= "active" and not QCG:Get(qid, "inst") and QCG:GroupKind(qid) ~= "dungeon"
                and QCG:GroupKind(qid) ~= "raid" and QCG:CategoryShown(qid) and (QCG:Get(qid, "level") or 0) <= hardest(idOf(key))
                and not QCG:OutLevelled(qid) and harder(qid, there) > -8 and can(qid) and not costsOne(qid) then
                if doneThere(qid, places) then out[#out + 1] = { qid, QCG.CLOSE_BY }
                elseif (giverOf(qid) or {}).map ~= (takerOf(qid) or {}).map and doneThere(qid, all) then out[#out + 1] = { qid, QCG.ALONG } end
            end
        end
        table.sort(out, function(a, b) return a[1] < b[1] end)
        return out
    end,
}

-- The highest level the game asks for in the guide of one dungeon.
local function highest(area)
    local known = notes("highest")
    if not known[area] then
        local most = 0
        local function count(qid) most = math.max(most, QCG:Get(qid, "req") or 0) end
        for _, list in ipairs({ questsOf(area), followUps(area) }) do
            for _, qid in ipairs(list) do
                if wanted(qid) and QCG:Status(qid) ~= "done" and QCG:CanStillDo(qid) then
                    count(qid)
                    chainOf(qid, count, { [qid] = true })
                end
            end
        end
        known[area] = most
    end
    return known[area]
end
-- One dungeon: what it needs is planned as if you had the level for all of it. What you haven't is left out of the steps to go
-- on with (OpenSteps), and listed by level under them.
RULES.single = {
    upTo = function(key)
        local level = highest(idOf(key))
        return level > (UnitLevel("player") or 1) and level or nil
    end,
    ahead = function()
        local function none() return 0 end
        return { gain = none, needs = none, last = 0, core = function(x) return not x.errand end }
    end,
    allows = function() return true end,
    targets = RULES.dungeon.targets,
    before = RULES.dungeon.before,
    errands = RULES.dungeon.errands,
    more = function() return {} end,
}

-- The rules for a guide; nil for the completionist's, which takes everything.
function QCG:GuideRules(key) return forXP(key) and RULES.level or RULES[modeOf(key)] end
-- The map of a zone's guide.
function QCG:GuideMap(key)
    local kind = key and key:sub(1, 1)
    return (kind == "m" or forXP(key)) and idOf(key) or nil
end

---------------------------------------------------------------------- experience and time
-- What a quest gives at your level: all of it up to five levels above it, then a fifth less a level.
local function share(qid, own)
    local over = -harder(qid, own)
    return over <= 5 and 1 or over >= 10 and 0.1 or 1 - 0.2 * (over - 5)
end
function QCG:QuestXP(qid, own) return (self:Get(qid, "xp") or 0) * share(qid, own) end

-- Seconds a step takes once you are there, and the experience it gives. `own`: at that level, else at yours.
function effort(x, own)
    local P, qid = QCG.PACE, x.qid
    if x.errand then return x.errand == "auction" and P.errand or x.errand == "rare" and P.kill or P.talk, 0 end
    if x.kind == "turnin" then return P.talk, QCG:QuestXP(qid, own) end
    local t = x.kind == "do" and x.target or x.starter
    if not t then return P.talk, 0 end
    local n = math.max(1, (t.count or 1) - (x.kind == "do" and t.item and QCG:ItemCount(t.item) or 0))
    local kills = t.verb == "kill" and n or 0
    if t.verb == "use" then return n * P.object, 0 end
    if t.verb == "go" then return P.talk, 0 end
    local does = QCG.DoneWith and QCG:DoneWith(t)
    if does then return does.icon == "talk" and P.talk or n * P.object, 0 end
    if kills == 0 then
        local mobs, others = 0, 0
        for _, e in ipairs(t.ents or {}) do if e[1] == "n" and not QCG:HandsOut(e[2]) then mobs = mobs + 1 else others = others + 1 end end
        if mobs == 0 and others == 0 then return #t.spots == 0 and t.item and P.talk or P.unknown, 0 end
        if others > 0 then return n * P.object, 0 end
        kills = n * (x.kind == "accept" and P.starts or P.drops)
    end
    local lvl = QCG:Get(qid, "level") or 1
    local kind = QCG:GroupKind(qid)
    return kills * P.kill * (1 + P.harder * math.max(0, harder(qid, own))) * (kind and P.group or 1), kills * (45 + 5 * lvl) * share(qid, own) * (#t.spots > 0 and 1 or 0)
        , #t.spots == 0
end

function QCG:StepEffort(x) return effort(x) end -- for tools/test/modes.lua

--[[ Which quests of a route to leave out because they take more time than they are worth. steps: the route; from:
where it starts; needs[qid]: the quests that must be done before one. Whatever goes takes along what needs it.
What is weighed is each quest by itself with those, and all that have something to do at the same out-of-the-way
place. The worst goes, until all that is left is worth it. `stays`: quests that aren't looked at. Returns
{ [quest] = true }, and the experience and the seconds of what is left. ]]--
local APART = 600 -- yards: a longer way than this between two steps is a trip
function QCG:TrimRoute(steps, from, needs, breathe, stays)
    local P, FIRST = self.PACE, { spot = from }
    local before, after, cost, gain, mine, left = {}, {}, {}, {}, {}, {}
    local quests, needing = {}, {}
    local seconds, xp, prev = 0, 0, FIRST
    for _, x in ipairs(steps) do
        local s, e, nowhere = effort(x)
        if nowhere then s = s + P.unknown end
        cost[x], gain[x] = s, e
        seconds, xp = seconds + s + way(prev.spot, x.spot) / P.speed, xp + e
        before[x], after[prev] = prev, x
        prev = x
        if not x.errand then -- what isn't a quest was asked for: it stays, whatever it takes
            if not mine[x.qid] then mine[x.qid] = {}; quests[#quests + 1] = x.qid end
            table.insert(mine[x.qid], x)
        end
    end
    for _, qid in ipairs(quests) do
        for _, p in ipairs(needs[qid] or {}) do
            needing[p] = needing[p] or {}
            table.insert(needing[p], qid)
        end
    end
    local function with(qid, set)
        if set[qid] or left[qid] or not mine[qid] then return set end
        set[qid] = true
        for _, id in ipairs(needing[qid] or {}) do with(id, set) end
        return set
    end
    -- What leaving a set of quests out saves, and what it costs.
    local function saving(set)
        local s, e = 0, 0
        for qid in pairs(set) do
            for _, x in ipairs(mine[qid]) do
                s, e = s + cost[x], e + gain[x]
                if not set[before[x].qid or 0] then -- the first of a run of them
                    local last = x
                    s = s + way(before[x].spot, x.spot) / P.speed
                    while after[last] and set[after[last].qid] do
                        s = s + way(last.spot, after[last].spot) / P.speed
                        last = after[last]
                    end
                    if after[last] then
                        s = s + (way(last.spot, after[last].spot) - way(before[x].spot, after[last].spot)) / P.speed
                    end
                end
            end
        end
        return math.max(s, 1), e
    end
    while true do
        local worst, worstRate, wS, wE
        local function weigh(set)
            if not next(set) then return end
            for qid in pairs(stays or {}) do if set[qid] then return end end
            local s, e = saving(set)
            if not worst or e / s < worstRate then worst, worstRate, wS, wE = set, e / s, s, e end
            if breathe then breathe() end
        end
        for _, qid in ipairs(quests) do if not left[qid] then weigh(with(qid, {})) end end
        local x, set, trips = after[FIRST], {}, 0
        while x do
            if way(before[x].spot, x.spot) > APART then weigh(set); set, trips = {}, trips + 1 end
            with(x.qid, set)
            x = after[x]
        end
        weigh(set)
        if not worst or seconds <= 0 or worstRate >= P.worth * xp / seconds then break end
        seconds, xp = seconds - wS, xp - wE
        for qid in pairs(worst) do
            left[qid] = true
            for _, y in ipairs(mine[qid]) do
                after[before[y]] = after[y]
                if after[y] then before[after[y]] = before[y] end
            end
        end
    end
    return left, xp, seconds
end

---------------------------------------------------------------------- the next leg
-- How many quests a dungeon has for you, and how many of those are done.
local function tally(area)
    local quests, done = 0, 0
    for _, list in ipairs({ questsOf(area), followUps(area) }) do
        for _, qid in ipairs(list) do
            local st = QCG:Status(qid)
            if st == "done" or not ALLOWED[st] and wanted(qid) then
                quests = quests + 1
                if st == "done" then done = done + 1 end
            end
        end
    end
    return quests, done
end
-- The dungeons that have quests for you, easiest first: { { area, name, raid, level, quests, done, chosen } }. The quests are
-- its own and those its chains go on with. Raids come after the dungeons. `single`: for the guide of one, whatever you ticked,
-- with the raids among the others by their level.
function QCG:DungeonList(single)
    local out = {}
    local function look(area, d)
        local level, middle = entryLevel(area)
        if not level then return end
        local quests, done = tally(area)
        out[#out + 1] = { area = area, name = self:DungeonName(area), raid = d[2], level = level, middle = middle, quests = quests, done = done, chosen = ticked(area) }
    end
    for area, d in pairs(self.Dungeons) do
        if single then asOnly(area, function() look(area, d) end) else look(area, d) end
    end
    table.sort(out, function(a, b)
        if not single and a.raid ~= b.raid then return not a.raid end
        if a.level ~= b.level then return a.level < b.level end
        if a.middle ~= b.middle then return a.middle < b.middle end
        return a.name < b.name
    end)
    return out
end
function QCG:ChooseDungeon(area, on)
    self.db.dungeons = self.db.dungeons or {}
    self.db.dungeons[area] = on and true or false
    self:Invalidate()
end

local handedIn = 0 -- how many quests you handed in since you logged in
local events = CreateFrame("Frame")
events:RegisterEvent("QUEST_TURNED_IN")
events:SetScript("OnEvent", function() handedIn = handedIn + 1 end)

-- What the choice of a leg depends on. `state`: also on what you have done.
local function signature(state)
    local parts = { QCG:GuideMode(), UnitLevel("player") or 0 }
    for _, cat in ipairs(QCG.CATEGORIES) do parts[#parts + 1] = QCG.db.show[cat.key] and 1 or 0 end
    for _, option in ipairs(QCG.OPTIONS) do parts[#parts + 1] = QCG:Option(option.key) and 1 or 0 end
    if QCG:GuideMode() == "dungeon" then
        for _, d in ipairs(QCG:DungeonList()) do parts[#parts + 1] = d.chosen and d.area or "" end
    end
    if state then parts[#parts + 1] = handedIn; parts[#parts + 1] = QCG:LogCount() end
    return table.concat(parts, ",")
end

local chosenFor, nothingFor -- the signatures the leg was chosen for, and for which there was none
local waiting -- in words, why there is no leg
local looking -- the search for a zone going on
local function go(key, why)
    leaving = nil
    if key then
        nothingFor, waiting = nil, nil
        chosenFor = signature()
    else
        nothingFor, waiting = signature(true), why
    end
    if key ~= QCG.db.guideZone then
        if key and modeOf(key) ~= "complete" then QCG:ForgetRoute(key) end -- one from an earlier time there started somewhere else
        QCG.db.guideZone = key
        if QCG.GuideMoved then QCG:GuideMoved() end
    end
    QCG:Invalidate()
end
function QCG:LegState()
    local goal = not looking and self:NextDungeon()
    if goal then return string.format("%s is next, at level %d. No quests are left to get you there", goal.name, goal.level) end
    return looking and (looking.what or "Looking for the quickest zone") or waiting
end

local function hasSteps(key) return #QCG:BuildGuide(key, nil, nil, "list") > 0 end

-- The next of your dungeons that you will be up to, from its quests' levels: { area, name, level }.
local function nextUp()
    local own = UnitLevel("player") or 1
    for _, d in ipairs(QCG:DungeonList()) do -- the easiest first, but raids after the dungeons
        if d.chosen and d.done < d.quests and d.level > own and hasSteps("d" .. d.area) then return { area = d.area, name = d.name, level = d.level } end
    end
end

-- The dungeons you ticked that have something for you now, the one closest to your level first; at most `count`. Without
-- any: in words, what comes next, and that as nextUp has it when it is a matter of your level.
function QCG:BestDungeons(count)
    local level, open, out, any = UnitLevel("player") or 1, {}, {}, false
    for _, d in ipairs(self:DungeonList()) do
        if d.chosen then
            any = true
            if d.level <= level and d.done < d.quests then open[#open + 1] = d end
        end
    end
    table.sort(open, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        if a.middle ~= b.middle then return a.middle > b.middle end
        return a.name < b.name
    end)
    for _, d in ipairs(open) do
        if #out == count then break end
        d.key = "d" .. d.area
        if hasSteps(d.key) then out[#out + 1] = d end
    end
    local later = not out[1] and nextUp() or nil
    return out, later and string.format("%s is next, at level %d. The guide starts with the quests that lead there.", later.name, later.level)
        or any and "Every quest of the dungeons you chose is done, or can't be done now" or "Choose a dungeon in the guide setup: /quest", later
end

-- The experience a second of a zone's quests, by a rule of thumb: the quests you could take there now.
local function promise(zone, here)
    local P, xp, seconds, near = QCG.PACE, 0, QCG.PACE.start, nil
    for _, qid in ipairs(zone.quests) do
        local st = QCG:Status(qid)
        if (st == "available" or st == "active" or st == "locked" and QCG:CanStillDo(qid)) and worthIt(qid) and not QCG:IsSkipped(qid) then
            local from = st == "active" and takerOf(qid) or giverOf(qid)
            if from and here.cont and st ~= "locked" then
                local d = way(here, from)
                if not near or d < near then near = d end
            end
            local s, e = 2 * P.talk + 60, QCG:QuestXP(qid)
            for _, t in ipairs(QCG:ObjectiveTargets(qid)) do
                local s2, e2 = effort({ kind = "do", qid = qid, target = t })
                s, e = s + s2 + 20, e + e2
            end
            local likely = st == "locked" and 0.5 or 1
            seconds, xp = seconds + s * likely, xp + e * likely
        end
    end
    if not near then return end
    return xp / (seconds + near / P.speed)
end

-- Works something out over many frames, whatever guide you have: what(breathe, due) is run a little in each, as if you had a
-- guide of the kind `mode`; due() is whether breathe() will let the game go on now. failed() is told when an error ends it. Returns the search; search.stop = true ends it.
local SLICE = 6 -- milliseconds a frame
local function clock() return debugprofilestop and debugprofilestop() or 0 end
local function overFrames(mode, what, failed)
    local till = 0
    local function due() return clock() > till end
    local function breathe() if due() then coroutine.yield() end end
    local run, co = {}, coroutine.create(function() what(breathe, due) end)
    local assumed, travel -- BuildGuide's notes on the guide it made: those of the guide you have are put back
    local function goOn()
        if run.stop then return end
        till = clock() + SLICE
        local ok, err = QCG:AsMode(mode, function()
            local mine, far = QCG.planAssumed, QCG.lastTravel
            QCG.planAssumed, QCG.lastTravel = assumed, travel
            local a, b = coroutine.resume(co)
            assumed, travel = QCG.planAssumed, QCG.lastTravel
            QCG.planAssumed, QCG.lastTravel = mine, far
            return a, b
        end)
        if not ok then
            QCG:TakeAhead(nil)
            QCG:TakeLevel(nil)
            spoken = nil
            run.stop = true
            failed()
            error(err, 0)
        end
        if coroutine.status(co) ~= "dead" then C_Timer.After(0, goOn) else run.stop = true end
    end
    C_Timer.After(0, goOn)
    return run
end

--[[ The zones where quests give the most experience for the time they take, the way there included: { { key, name, rate,
weight, quests, steps } }, the best first; rate is the experience an hour reckoned. How to look:
  from     the spot you are at; where that is without it
  to       the spot you have to go to after it, if there is one: the way there counts too
  current  the zone you are in with a guide, which has to be beaten by PACE.change; without one, the zone you happen to be
           in has nothing to make up for (PACE.start), as you needn't go there
  zones    so many are looked at closely (PACE.zones)
  each     is told the list each time one is found
  passed   a function: whether a leg isn't to be looked at
For the levelling guide, and for the experience a dungeon's guide needs (pickFill). ]]--
local function bestZones(breathe, how)
    local P, found, here, list = QCG.PACE, {}, how.from or {}, {}
    if not how.from then here.cont, here.north, here.west = QCG:PlayerWorldPos(); here.map = C_Map.GetBestMapForUnit("player") end
    if not here.cont then here = {} end
    for key, zone in pairs(QCG:GetGroups()) do
        if key:sub(1, 1) == "m" then
            local rate = promise(zone, here)
            if rate and rate > 0 then list[#list + 1] = { key = "l" .. key:sub(2), rate = rate } end
            breathe()
        end
    end
    table.sort(list, function(a, b) if a.rate ~= b.rate then return a.rate > b.rate end return a.key < b.key end)
    local current, seen = how.current, nil
    local function look(key)
        if how.passed and how.passed(key) then return end
        local steps, _, pace = QCG:BuildGuide(key, how.from, nil, { trial = true, breathe = breathe })
        if #steps == 0 or not pace or pace.xp <= 0 then return end
        local extra = (current or here.map ~= idOf(key)) and P.start or 0
        if how.to then extra = extra + way(steps[#steps].spot, how.to) / P.speed end
        local z = { key = key, name = legGroup(key).name, rate = pace.xp / (pace.seconds + extra) * 3600, quests = 0, steps = steps }
        z.weight = z.rate * (key == current and P.change or 1)
        for _, x in ipairs(steps) do if x.kind == "turnin" then z.quests = z.quests + 1 end end
        found[#found + 1] = z
        table.sort(found, function(a, b) if a.weight ~= b.weight then return a.weight > b.weight end return a.key < b.key end)
        if how.each then how.each(found) end
    end
    for i = 1, #list do
        if i > (how.zones or P.zones) and found[1] then break end
        look(list[i].key)
        seen = seen or list[i].key == current
    end
    if current and not seen and forXP(current) and legGroup(current) then look(current) end
    return found
end

-- Looks for them over many frames. each(list, done) is told each time one is found.
local finished = {} -- [leg] = the signature it had nothing to do with
local function findZones(each, current)
    local found = {}
    return overFrames("level", function(breathe)
        found = bestZones(breathe, { current = current, passed = function(key) return finished[key] == signature(true) end,
            each = function(list) found = list; each(list, false) end })
        each(found, true)
    end, function() each(found, true) end)
end
QCG.FindZones = function(_, each) return findZones(each) end -- for the guide setup

local NO_ZONE = "No quests left for your level. Try again a level up, or turn on more quest types: /quest options"
QCG.NO_ZONE = NO_ZONE
-- Goes on to another leg, or to none (why: in words). What you took in a zone for its experience is finished first.
local function moveOn(to, why)
    local now = QCG.db.guideZone
    if forXP(now) and to ~= now and leaving ~= now then
        for _, x in ipairs(QCG:GuideSteps()) do
            if not x.errand and QCG:Status(x.qid) == "active" then
                leaving, chosenFor = now, signature()
                QCG:Invalidate()
                return
            end
        end
    end
    go(to, why)
end

-- The quickest zone.
local function bestZone()
    local now = QCG.db.guideZone
    looking = findZones(function(list, done)
        if not done then return end
        looking = nil
        moveOn(list[1] and list[1].key, NO_ZONE)
    end, forXP(now) and now or nil)
end

--[[ The quests for the experience you need on the way to a dungeon. Its own quests and what comes before them are in its
guide anyway, and so is what is on the way (RULES.dungeon). What those give is added up level by level; where that isn't
enough to get to the next, it is made up for as the levelling guide would, from where you are then: the zone that gives
the most experience for the time, and there the quests its route finishes first, with all it has right beside those. So
one level after another, each with what was planned before it done, up to the level for the dungeon.
You go to the dungeon's own quests once there are a few of them (PACE.trip). From then on you are where those take you, and
the way back to the dungeon counts too.
was: what was chosen before. Of that, what you have in your log stays, and the zone you are in with it is only left for one
that is a good deal better (PACE.change).
Returns { [quest] = { leg = the zone it is in, from = the level you go there at } }, and the level it doesn't get you past, if
there is one. ]]--
local function pickFill(area, was, breathe, due)
    local P, key, own, top = QCG.PACE, "d" .. area, UnitLevel("player") or 1, entryLevel(area)
    local door, here = doorOf(area), {}
    here.cont, here.north, here.west = QCG:PlayerWorldPos()
    here.map = C_Map.GetBestMapForUnit("player")

    -- What there is anyway: its experience by level, where that takes you, and when that begins.
    local has, core, have, opens, steps, later, at = {}, {}, {}, top, {}, {}, {}
    for l = own, top - 1 do have[l] = 0 end
    local function count(level, xp) for l = level, top - 1 do have[l] = have[l] + xp end end
    for _, x in ipairs(QCG:BuildGuide(key, nil, nil, { list = true, fill = {}, breathe = breathe })) do
        if not x.errand then
            local qid = x.qid
            local ours = QCG:Get(qid, "inst") == area
            if later[qid] == nil then later[qid] = behind(qid, area) end
            if not later[qid] then steps[#steps + 1] = x end
            if not has[qid] then
                has[qid], at[qid] = true, math.max(own, openAt(qid, area))
                if not x.extra then
                    core[#core + 1] = qid
                    opens = math.min(opens, ours and math.max(own, QCG:Get(qid, "req") or 0) or at[qid])
                end
            end
        end
    end
    -- When you go to those, and where that takes you: of the places of what is open then, the one nearest to the dungeon.
    local led, open, left = {}, {}, 0 -- [level] = spot
    for _, qid in ipairs(core) do if not later[qid] then left = left + 1 end end
    for level = own, top - 1 do
        for _, qid in ipairs(core) do
            if not later[qid] and at[qid] == level then open[#open + 1], left = qid, left - 1 end
        end
        if #open >= (left > 0 and P.trip or 1) then
            local bestD
            for _, qid in ipairs(open) do
                at[qid] = level
                for _, sp in ipairs(placesFor(qid, {})) do
                    local d = sp.cont and (door and way(sp, door) or 0)
                    if d and (not bestD or d < bestD) then led[level], bestD = sp, d end
                end
            end
            open = {}
        end
    end
    for _, qid in ipairs(open) do at[qid] = top end
    for qid in pairs(has) do if later[qid] then at[qid] = top end end
    -- What is on the way across the sea is passed when the first of its quests opens, and maybe not again.
    local function thisSide(places)
        for _, sp in ipairs(places) do if door and sp.cont ~= door.cont then return false end end
        return true
    end
    for _, x in ipairs(steps) do
        local level = at[x.qid]
        if not x.extra or level <= opens or thisSide(placesFor(x.qid, {})) then count(level, gainOf(x)) end
    end
    local fill, now, most = {}, nil, {}
    for qid, plan in pairs(was) do
        local leg = type(plan) == "table" and plan.leg -- not from an earlier version
        if leg and (QCG:Status(qid) == "active" or idOf(leg) == here.map) then
            most[leg] = (most[leg] or 0) + 1
            if not now or most[leg] > most[now] or most[leg] == most[now] and leg < now then now = leg end
        end
        if QCG:Status(qid) == "active" and not has[qid] then
            fill[qid] = { leg = leg or nil, from = own }
            local xp, level = QCG:QuestXP(qid), math.max(own, QCG:Get(qid, "req") or 0, (QCG:Get(qid, "level") or 0) - P.above)
            for _, t in ipairs(QCG:ObjectiveTargets(qid)) do
                if not QCG:ObjectiveDone(qid, t) then xp = xp + select(2, effort({ kind = "do", qid = qid, target = t })) end
            end
            count(level, xp)
            at[qid] = level
        end
    end

    local costs = {}
    local function isSpoken(qid)
        if has[qid] or fill[qid] then return true end
        if costs[qid] == nil then costs[qid] = costsOne(qid) end
        return costs[qid]
    end
    local time -- see TakeAhead
    local function pause() -- the game goes on meanwhile, and that needs things as they are
        if not due() then return end
        QCG:TakeAhead(nil)
        spoken = nil
        breathe()
        inChains(0); entryLevel(area) -- worked out while they are, should something have changed
        QCG:TakeAhead(time)
        spoken = isSpoken
    end
    local since = own -- the level you go to the zone at that you are in
    -- Adds what a zone has for you until there is enough for a level: whether that was anything.
    local function add(zone, level, want)
        if zone.key ~= now then now, since = zone.key, level end
        local gives, order, taken = {}, {}, {}
        for _, x in ipairs(zone.steps) do
            if not (x.errand or has[x.qid]) then
                gives[x.qid] = (gives[x.qid] or 0) + gainOf(x)
                if x.kind == "turnin" then order[#order + 1] = x end
            end
        end
        local function take(qid)
            if fill[qid] or not gives[qid] then return end
            chainOf(qid, take, { [qid] = true })
            fill[qid], at[qid], taken[#taken + 1] = { leg = zone.key, from = since }, level, qid
            count(level, gives[qid])
        end
        for _, x in ipairs(order) do
            if have[level] >= want then break end
            take(x.qid)
            here = x.spot and x.spot.cont and x.spot or here
        end
        local places = {}
        for _, qid in ipairs(taken) do placesFor(qid, places) end
        places = squares(places)
        for _, x in ipairs(order) do if not fill[x.qid] and doneThere(x.qid, places) then take(x.qid) end end
        return #taken > 0
    end
    local short, back
    for level = own, top - 1 do
        local want = xpTo(level + 1) * P.spare
        if led[level] then here, back = led[level], door end
        while have[level] < want do
            time = { level = level, done = {} }
            for qid in pairs(has) do time.done[qid] = at[qid] <= level or nil end
            for qid in pairs(fill) do time.done[qid] = at[qid] <= level or nil end
            QCG:TakeAhead(time)
            spoken = isSpoken
            local zone = bestZones(pause, { from = here.cont and here or nil, to = back, current = now, zones = level > own and P.later or nil })[1]
            local any = zone and add(zone, level, want)
            QCG:TakeAhead(nil)
            spoken = nil
            breathe()
            if not any then break end
        end
        if have[level] < want / P.spare then short = short or level end
    end
    return fill, short
end

-- Goes to a dungeon you are too low for yet, or goes on to it, with the experience it takes reckoned anew. `anew`: a new
-- route too.
local function towards(area, anew)
    local key = "d" .. area
    local was = QCG.db.guideZone == key and QCG:RouteFill(key) or {}
    looking = overFrames("dungeon", function(breathe, due)
        local fill = pickFill(area, was, breathe, due)
        looking = nil
        if QCG.db.guideZone ~= key then go(key) end
        chosenFor = signature()
        QCG:RouteFill(key, fill, anew)
        QCG:Invalidate()
    end, function() looking = nil end)
    looking.what = "Looking for the quickest way to " .. QCG:DungeonName(area)
end

-- The next dungeon: one you are up to now, or else the first you will be, with all that leads to it from here.
local function nextDungeon()
    local best, why, later = QCG:BestDungeons(1)
    if best[1] then return go(best[1].key) end
    if not later then return go(nil, why) end
    towards(later.area, true)
end

-- For the guide's header: the dungeon it is on its way to, and the level to get to first. Nil when you are up to it.
function QCG:NextDungeon()
    local key = self.db.guideZone
    if self:GuideMode() == "dungeon" and isDungeon(key) and self:TooLowFor(key) then
        return { area = idOf(key), name = self:DungeonName(idOf(key)), level = (entryLevel(idOf(key))) }
    end
end

-- For the header too: how many of the quests ahead it takes to get to that level.
function QCG:QuestsTo(goal)
    local n, left = 0, xpTo(goal.level)
    for _, x in ipairs(self:GuideSteps()) do
        if left <= 0 or x.spot and x.spot.inside == goal.area then break end -- what is done in the dungeon doesn't get you there
        if x.kind == "turnin" then n = n + 1 end
        left = left - gainOf(x)
    end
    return n
end

-- For the guide of one dungeon: what you are too low for yet, { { level, quests = its steps } } with the lowest level first, and whether
-- that is all that is left but for what you have. Nil for another guide. Third: whether every quest of the dungeon is done.
function QCG:OpensLater()
    local key = self.db.guideZone
    if not isSingle(key) then return end
    local quests, done = tally(idOf(key))
    local by, out, seen, last = {}, {}, {}, true
    for _, x in ipairs(self:GuideSteps()) do
        if x.kind == "accept" and not seen[x.qid] then
            seen[x.qid] = true
            if self:Status(x.qid) == "lowlevel" then
                local level = self:Get(x.qid, "req")
                if not by[level] then
                    by[level] = { level = level, quests = {} }
                    out[#out + 1] = by[level]
                end
                table.insert(by[level].quests, x)
            else
                last = false
            end
        end
    end
    table.sort(out, function(a, b) return a.level < b.level end)
    return out, last and #out == 1, done == quests
end

-- Whether the steps left give the experience it takes to get to a leg's dungeon, each level with what can be done by then.
local function enough(key)
    local area, own, top = idOf(key), UnitLevel("player") or 1, entryLevel(idOf(key)) or 1
    local by, at = {}, {} -- [level] = the experience of what opens at it; [quest] = that level, too high for what the dungeon opens
    for _, x in ipairs(QCG:GuideSteps()) do
        if not x.errand then
            at[x.qid] = at[x.qid] or behind(x.qid, area) and top or math.max(own, openAt(x.qid, area))
            by[at[x.qid]] = (by[at[x.qid]] or 0) + gainOf(x)
        end
    end
    local xp = 0
    for level = own, top - 1 do
        xp = xp + (by[level] or 0)
        if xp < xpTo(level + 1) then return false end
    end
    return true
end

local reckoned -- the state the experience was last reckoned anew for because there wasn't enough
local function checkDungeon(key)
    if key and not (isDungeon(key) and legGroup(key) and ticked(idOf(key)) and #QCG:GuideSteps() > 0) then key = nil end
    if not key then
        if nothingFor ~= signature(true) then nextDungeon() end
        return
    end
    local now = signature()
    if not QCG:TooLowFor(key) then chosenFor = now; return end
    if chosenFor and chosenFor ~= now then
        -- A level up, or other settings. When one of the dungeon's quests has opened, the route goes there now.
        local own, opened = UnitLevel("player") or 1, false
        for _, x in ipairs(QCG:GuideSteps()) do opened = opened or x.core and x.kind == "accept" and QCG:Get(x.qid, "req") == own end
        return towards(idOf(key), opened)
    end
    chosenFor = now
    if reckoned == signature(true) then return end
    -- Fewer experience than was planned with: more quests, and when the next step asks for a level you don't have, another route.
    local early = QCG:OpenSteps()[1] ~= QCG:GuideSteps()[1]
    if early or not enough(key) then
        reckoned = signature(true)
        towards(idOf(key), early)
    end
end

-- Chooses the next leg when there is none, this one is finished, or something changed that matters for it. A zone for its
-- experience, and what a dungeon's guide has for that, is looked at again at each level.
function QCG:CheckLeg()
    local mode = self:GuideMode()
    if mode == "complete" or mode == "single" or looking then return end -- you choose those yourself
    local key = self.db.guideZone
    if modeOf(key) ~= mode then key = nil; self.db.guideZone = nil end
    if mode == "dungeon" then return checkDungeon(key) end
    local over = not key or not legGroup(key)
    if not over and chosenFor and chosenFor ~= signature() then
        over = leaving ~= key
        if not over then chosenFor = signature() end
    end
    chosenFor = chosenFor or signature()
    if key and legGroup(key) and #self:GuideSteps() == 0 then over, finished[key] = true, signature(true) end
    if (UnitLevel("player") or 1) >= (GetMaxPlayerLevel and GetMaxPlayerLevel() or 60) then
        if key or not waiting then go(nil, "You are at the highest level. The completionist guide has the rest") end
        return
    end
    if not over or nothingFor == signature(true) then return end
    bestZone()
end

-- The zones with the most quests around your level that are still to do, for the completionist guide: at most `count` of
-- { key, name, near, done, total }, the best first.
local AROUND = 5 -- levels
function QCG:BestGroups(count)
    local own, out = UnitLevel("player") or 1, {}
    for key, zone in pairs(self:GetGroups()) do
        if key:sub(1, 1) == "m" then
            local g = { key = key, name = zone.name, near = 0, done = 0, total = 0, score = 0 }
            for _, qid in ipairs(zone.quests) do
                local st = self:Status(qid)
                local todo = (st == "available" or st == "active" or st == "locked" and self:CanStillDo(qid)) and self:CategoryShown(qid)
                    and not self:IsSkipped(qid) and not self:OutLevelled(qid)
                if todo or st == "done" then g.total = g.total + 1 end
                if st == "done" then g.done = g.done + 1 end
                local off = math.abs((self:Get(qid, "level") or 0) - own)
                if todo and off <= AROUND then
                    g.near, g.score = g.near + 1, g.score + 1 - off / (AROUND + 1)
                end
            end
            if g.near > 0 then out[#out + 1] = g end
        end
    end
    table.sort(out, function(a, b) if a.score ~= b.score then return a.score > b.score end return a.name < b.name end)
    for i = #out, count + 1, -1 do out[i] = nil end
    return out
end

---------------------------------------------------------------------- the guides you have open
-- db.guides has a tab for each, { mode, key }, and db.guide is the number of the one you are on: that one is the guide, db.guideMode and db.guideZone, for everything else here. The others
-- keep only where they were (their route, Guide.lua).
local legs = setmetatable({}, { __mode = "k" }) -- [tab] = what is known of its leg while you are on another one

-- The tabs, and which one you are on; none when there is no guide.
function QCG:OpenGuides()
    local db = self.db
    db.guides = db.guides or {}
    local tab = db.guides[db.guide or 0]
    if not tab and (db.guideZone or db.guideMode) then
        tab = {}
        table.insert(db.guides, tab)
        db.guide = #db.guides
    end
    if tab then tab.mode, tab.key = self:GuideMode(), db.guideZone end
    return db.guides, db.guide
end

-- What a tab is called: its zone or dungeon, or the kind of guide while it has none. Second value: the kind.
function QCG:TabName(tab)
    local group, kind = self:GuideGroup(tab.key), nil
    for _, m in ipairs(QCG.MODES) do if m.value == tab.mode then kind = m.text end end
    return group and group.name or kind, kind
end

-- Makes a tab the guide; without one there is none.
local function turnTo(i)
    local db = QCG.db
    local tab = db.guides[i]
    local leg = tab and legs[tab] or {}
    if looking then looking.stop = true end
    looking = nil
    db.guide = tab and i or nil
    db.guideMode, db.guideZone = tab and tab.mode ~= "complete" and tab.mode or nil, tab and tab.key
    chosenFor, nothingFor, waiting, leaving = leg.chosenFor, leg.nothingFor, leg.waiting, leg.leaving
    if QCG.GuideMoved then QCG:GuideMoved() end
    QCG:Invalidate()
end

local function leave()
    local tabs, now = QCG:OpenGuides()
    if tabs[now] then legs[tabs[now]] = { chosenFor = chosenFor, nothingFor = nothingFor, waiting = waiting, leaving = leaving } end
end

-- Goes on with another of the guides you have open.
function QCG:SelectGuide(i)
    local tabs, now = self:OpenGuides()
    if not tabs[i] or i == now then return end
    leave()
    turnTo(i)
    self:OpenGuide()
    self:CheckLeg()
end

-- Closes one. When it is the one you are on, the next takes its place.
function QCG:CloseGuide(i)
    local tabs, now = self:OpenGuides()
    if not tabs[i] then return end
    if i == now and self.SaveRoute then self:SaveRoute() end
    table.remove(tabs, i)
    if i == now then
        turnTo(math.min(i, #tabs))
    elseif i < now then
        self.db.guide = now - 1
    end
    self:OpenGuide()
    self:CheckLeg()
end

-- Starts a guide of a kind (a value of QCG.MODES), on a zone or dungeon, in a tab of its own; without one the levelling
-- and the dungeon levelling guide choose. A zone or a dungeon that is open already is gone back to, and there is one of each of
-- those two, as they go from place to place themselves. Nothing is kept of how far one was: it goes by your quests as they are now.
function QCG:StartGuide(mode, key)
    self.db.guideZones = nil -- what an earlier version kept
    leave()
    local tabs, at = self:OpenGuides(), nil
    for i, tab in ipairs(tabs) do
        if tab.mode == mode and (mode == "level" or mode == "dungeon" or tab.key == key) then at = i end
    end
    if not at then
        at = #tabs + 1
        tabs[at] = { mode = mode }
    end
    legs[tabs[at]] = nil
    turnTo(at)
    if key then go(key) end
    if self.OpenGuide then self:OpenGuide() end
    self:CheckLeg()
end

QCG:OnRefresh(function() QCG:CheckLeg() end)
