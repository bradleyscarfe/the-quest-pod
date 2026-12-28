--[[ The kinds of guide. The completionist guide is the zone you picked, with every quest of it (Guide.lua). The
two here choose where to go themselves, one leg after another, and leave quests out:
  dungeon  the dungeons you ticked, the easiest first. Its quests and all that comes before them are what the route is
           made of, from the level you are now: also those you are too low for yet, each as soon as you are up to it.
           Other quests are only in it where the way goes past them, or as far as you need their experience to get to the
           level the dungeon is for (pickFill). Nothing in the dungeon is done before every quest for it that is given
           outside is in your log;
  level    the zone that gives the most experience an hour with quests, without those that take more time than
           they are worth.
A leg is a guide like a zone's, with a key of its own: "d" and the AreaID of a dungeon, or "l" and the UiMapID of a
zone ("m" and "z" are the completionist's). All are made by the rules of every guide (OrderActions); what differs is
here, and no quest, zone or dungeon is named. ]]--
local _, QCG = ...
if not QCG.UI then return end -- new files: missing until the game is restarted (Core.lua says so)
local F, FLAG = QCG.QuestFields, QCG.FLAG
local band, floor = bit.band, math.floor

QCG.MODES = {
    { value = "complete", text = "Completionist", tip = "Every quest in the game, one zone at a time. No breadcrumb is missed and every chain is finished." },
    { value = "dungeon", text = "Dungeon quests", tip = "All quests of the dungeons you choose, with every chain that unlocks them. Other quests only on the way, or to reach the level of the next dungeon." },
    { value = "level", text = "Levelling", tip = "The quests that give the most experience for your time. Goes on to the next zone when that is quicker." },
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
    levelYards = 10,   -- as LEVEL_YARDS: the order of the levels hardly matters here
    starts = 10,       -- mobs killed for an item that starts a quest
    spare = 1.05,      -- so much of the experience you need is planned for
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
local MODE_OF = { d = "dungeon", l = "level" }
local function modeOf(key) return key and MODE_OF[key:sub(1, 1)] or "complete" end
local function idOf(key) return tonumber(key:sub(2)) end
local function isDungeon(key) return key ~= nil and key:sub(1, 1) == "d" end
-- Whether a leg is a zone chosen for its experience.
local function forXP(key) return key ~= nil and key:sub(1, 1) == "l" end
function QCG:IsForXP(key) return forXP(key) end

-- The quests a dungeon's guide is for, by dungeon. Built once.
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
    if isDungeon(key) then
        local area = idOf(key)
        if not QCG.Dungeons[area] then return end
        g = { key = key, name = QCG:DungeonName(area), quests = questsOf(area), counts = wanted }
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
    local on, d = (QCG.db.dungeons or {})[area], QCG.Dungeons[area]
    if on == nil then return d ~= nil and not d[2] end -- dungeons are in unless you untick them, raids once you tick them
    return on
end
-- A quest of a dungeon you ticked, that you can still do.
local function ofYours(qid)
    local inst = QCG:Get(qid, "inst")
    return inst ~= nil and ticked(inst) and wanted(qid) and QCG:Status(qid) ~= "done" and QCG:CanStillDo(qid)
end

local chains, chainsFor -- [quest] = true for the quests of your dungeons and all that comes before them
local function inChains(qid)
    if chainsFor ~= QCG.changes then
        chains, chainsFor = {}, QCG.changes
        for id, q in pairs(QCG.Quests) do
            if q[F.inst] and not chains[id] and ofYours(id) then
                chains[id] = true
                chainOf(id, function(p) chains[p] = true end, { [id] = true })
            end
        end
    end
    return chains[qid] or false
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
local entry, entryFor = {}, nil
local function entryLevel(area)
    if entryFor ~= QCG.changes then entry, entryFor = {}, QCG.changes end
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
-- Whether you aren't up to what the guide has you do in a dungeon yet: its own waits for all of its quests, another one
-- that a chain goes through only for what it is for.
local throughFor, through = nil, {}
function QCG:TooLowInside(area)
    if self.db.guideZone == "d" .. area then return self:TooLowFor(self.db.guideZone) end
    if throughFor ~= self.changes then through, throughFor = {}, self.changes end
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
local function harder(qid, own) return (QCG:Get(qid, "level") or 0) - (own or UnitLevel("player") or 1) end

-- A quest outside dungeons that isn't too hard, for the levelling guide. Those for a group only with that option on.
local function suits(qid)
    local kind = QCG:GroupKind(qid)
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
-- guide also the way in, once you are up to it.
local function placesOf(key, has, why, all)
    local places = { isDungeon(key) and not QCG:TooLowFor(key) and doorOf(idOf(key)) or nil }
    for qid, on in pairs(has) do
        if on and (all or not why.extra[qid]) then placesFor(qid, places) end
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
        return { gain = gainOf, last = to(entryLevel(idOf(key)) or 1),
            needs = function(x, inside) return to(levelFor(x, inside)) end,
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
        local out = {}
        for _, qid in ipairs(legGroup(key).quests) do
            if wanted(qid) and not QCG:OutLevelled(qid) then out[#out + 1] = qid end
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
-- The dungeons that have quests for you, easiest first: { { area, name, raid, level, quests, done, chosen } }.
function QCG:DungeonList()
    local out = {}
    for area, d in pairs(self.Dungeons) do
        local level, middle = entryLevel(area)
        if level then
            local quests, done = 0, 0
            for _, qid in ipairs(questsOf(area)) do
                local st = self:Status(qid)
                if st == "done" or not ALLOWED[st] and wanted(qid) then
                    quests = quests + 1
                    if st == "done" then done = done + 1 end
                end
            end
            out[#out + 1] = { area = area, name = self:DungeonName(area), raid = d[2], level = level, middle = middle, quests = quests, done = done, chosen = ticked(area) }
        end
    end
    table.sort(out, function(a, b)
        if a.raid ~= b.raid then return not a.raid end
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

-- Works something out over many frames, whatever guide you have: what(breathe) is run a little in each, as if you had a
-- guide of the kind `mode`. failed() is told when an error ends it. Returns the search; search.stop = true ends it.
local SLICE = 6 -- milliseconds a frame
local function clock() return debugprofilestop and debugprofilestop() or 0 end
local function overFrames(mode, what, failed)
    local till = 0
    local function breathe() if clock() > till then coroutine.yield() end end
    local run, co = {}, coroutine.create(function() what(breathe) end)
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
            QCG:TakeLevel(nil)
            run.stop = true
            failed()
            error(err, 0)
        end
        if coroutine.status(co) ~= "dead" then C_Timer.After(0, goOn) else run.stop = true end
    end
    C_Timer.After(0, goOn)
    return run
end

--[[ Looks for the zones where quests give the most experience for the time they take, the way there included.
each(list, done) is told each time one is found: { { key, name, rate, weight, quests } }, the best first; rate is the
experience an hour reckoned. `current`: the zone you are in with a guide, which has to be beaten by PACE.change. ]]--
local finished = {} -- [leg] = the signature it had nothing to do with
local function findZones(each, current)
    local found = {}
    return overFrames("level", function(breathe)
        local here, list = {}, {}
        here.cont, here.north, here.west = QCG:PlayerWorldPos()
        if not here.cont then here = {} end
        for key, zone in pairs(QCG:GetGroups()) do
            if key:sub(1, 1) == "m" then
                local rate = promise(zone, here)
                if rate and rate > 0 then list[#list + 1] = { key = "l" .. key:sub(2), rate = rate } end
                breathe()
            end
        end
        table.sort(list, function(a, b) if a.rate ~= b.rate then return a.rate > b.rate end return a.key < b.key end)
        local seen
        local function look(key)
            if finished[key] == signature(true) then return end
            local steps, _, pace = QCG:BuildGuide(key, nil, nil, { trial = true, breathe = breathe })
            if #steps == 0 or not pace or pace.xp <= 0 then return end
            local z = { key = key, name = legGroup(key).name, rate = pace.xp / (pace.seconds + QCG.PACE.start) * 3600, quests = 0 }
            z.weight = z.rate * (key == current and QCG.PACE.change or 1)
            for _, x in ipairs(steps) do if x.kind == "turnin" then z.quests = z.quests + 1 end end
            found[#found + 1] = z
            table.sort(found, function(a, b) if a.weight ~= b.weight then return a.weight > b.weight end return a.key < b.key end)
            each(found, false)
        end
        for i = 1, #list do
            if i > QCG.PACE.zones and found[1] then break end
            look(list[i].key)
            seen = seen or list[i].key == current
        end
        if current and not seen and forXP(current) and legGroup(current) then look(current) end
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
guide anyway, and so is what is on the way (RULES.dungeon); what those give is added up level by level, and only where that
isn't enough to get to the next, others are taken: those that give the most for their time and for the way to them from
where you are then. Until the first of the dungeon's quests opens that is where you are now. After that it is where those
quests take you, on the dungeon's own continent: the guide goes there, and doesn't finish the zone you happen to be in.
was[quest] = true: what was chosen before. Of that, what you have in your log stays.
Returns { [quest] = true }, and the level it doesn't get you past, if there is one. ]]--
local DETOUR = 1500 -- yards: what is near you, but not on that way, counts as so much further off
local CLUSTER, SHARED = 300, 4 -- yards: quests given this close together share the way to them, with so many others at most
local OFF = 3000 -- yards: a quest this far off that way has to be twice as good
local BEYOND = 2500 -- yards: from this far, flights and boats matter
local function pickFill(area, was, breathe)
    local P, key, own, top = QCG.PACE, "d" .. area, UnitLevel("player") or 1, entryLevel(area)
    local door, here = doorOf(area), {}
    here.cont, here.north, here.west = QCG:PlayerWorldPos()
    local function need(qid) return math.max(own, QCG:Get(qid, "req") or 0, (QCG:Get(qid, "level") or 0) - P.above) end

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

    -- What is on the way across the sea is passed when the first of its quests opens, and maybe not again.
    local function thisSide(places)
        for _, sp in ipairs(places) do if door and sp.cont ~= door.cont then return false end end
        return true
    end
    for _, x in ipairs(steps) do
        local level = at[x.qid]
        if not x.extra or level <= opens or thisSide(placesFor(x.qid, {})) then count(level, gainOf(x)) end
    end

    -- What could be added.
    local could, list, all = {}, {}, {}
    for qid in pairs(QCG.Quests) do if not has[qid] then all[#all + 1] = qid end end
    table.sort(all)
    for from = 1, #all, 200 do
        QCG:AsLevel(top, function()
            for i = from, math.min(from + 199, #all) do
                local qid = all[i]
                local st = QCG:Status(qid)
                if (st == "active" or (st == "available" and not QCG:NameInLog(qid) or st == "locked") and QCG:CanStillDo(qid) and giverOf(qid))
                    and takerOf(qid) and not QCG:Get(qid, "inst") and (QCG:Get(qid, "xp") or 0) > 0 and (QCG:Get(qid, "level") or 0) <= hardest(area)
                    and harder(qid, own) > -8 and QCG:CategoryShown(qid) and not QCG:IsSkipped(qid) and not QCG:OutLevelled(qid)
                    and (st == "active" or QCG:StarterOf(qid) ~= "item") and not costsOne(qid) then
                    local kind = QCG:GroupKind(qid)
                    if kind ~= "dungeon" and kind ~= "raid" then
                        local c = { qid = qid, need = need(qid), places = placesFor(qid, {}), steps = {}, before = {}, home = {}, way = {}, off = {}, link = {}, active = st == "active" }
                        if not c.active then c.steps[1] = { kind = "accept", qid = qid } end
                        for _, t in ipairs(QCG:ObjectiveTargets(qid)) do
                            if not (c.active and QCG:ObjectiveDone(qid, t)) then c.steps[#c.steps + 1] = { kind = "do", qid = qid, target = t } end
                        end
                        c.steps[#c.steps + 1] = { kind = "turnin", qid = qid }
                        c.near = thisSide(c.places)
                        chainOf(qid, function(p) if not has[p] then c.before[#c.before + 1] = p end end, { [qid] = true })
                        could[qid], list[#list + 1] = c, c
                    end
                end
            end
        end)
        breathe()
    end
    for i = #list, 1, -1 do
        for _, p in ipairs(list[i].before) do
            if not could[p] then could[list[i].qid] = nil; table.remove(list, i); break end
        end
    end
    -- How far its places are from each other, and how many others are given where it is.
    for _, c in ipairs(list) do
        c.others = 0
        for i = 2, #c.places do
            for j = 1, i - 1 do
                local d = way(c.places[i], c.places[j])
                if not c.link[i] or d < c.link[i] then c.link[i] = d end
            end
        end
        for _, e in ipairs(list) do
            if e ~= c and c.places[1].cont == e.places[1].cont and apart(c.places[1], e.places[1]) <= CLUSTER then c.others = c.others + 1 end
        end
        breathe()
    end

    -- How far each place is from where you will be: at home, or on the way.
    local function near(set, sp, more)
        for _, c in ipairs(list) do
            for i, p in ipairs(c.places) do
                local d = p.cont == sp.cont and apart(p, sp) or nil
                if more and (not d or d > BEYOND) then d = way(sp, p) end
                if d then c[set][i] = math.min(c[set][i] or FAR, d + (more or 0)) end
            end
            breathe()
        end
    end
    if here.cont then near("home", here, 0); near("way", here, DETOUR) end
    local ends = {}
    for _, qid in ipairs(core) do placesFor(qid, ends) end
    local there = false
    for _, sp in ipairs(ends) do there = there or not door or sp.cont == door.cont end
    for _, sp in ipairs(ends) do if not there or not door or sp.cont == door.cont then near("way", sp, 0); near("off", sp, 0) end end
    if not there and door then near("way", door, 0); near("off", door, 0) end

    local fill, chosen = {}, {}
    local function gives(c, level)
        local s, e = 0, 0
        for _, x in ipairs(c.steps) do
            local seconds, xp = effort(x, level)
            s, e = s + seconds, e + xp
        end
        return s, e
    end
    local function take(c, level)
        fill[c.qid], chosen[c.qid] = true, true
        for _, id in ipairs(QCG:RivalsOf(c.qid)) do chosen[id] = chosen[id] or "closed" end
        count(math.max(c.need, own), (select(2, gives(c, level))))
        for _, sp in ipairs(c.places) do near(level < opens and "home" or "way", sp) end
    end
    -- What a quest gives for its time at a level, with all that comes before it; nil when that isn't open then.
    local function rate(c, level)
        if chosen[c.qid] or c.need > level then return end
        local set = level < opens and "home" or "way"
        local seconds, xp = 0, 0
        local function add(e)
            local s, x = gives(e, level)
            local yards = 0
            for i in ipairs(e.places) do
                local far = e[set][i] or FAR
                if i == 1 and far > CLUSTER then far = far / (1 + math.min(e.others, SHARED)) end
                yards = yards + math.min(far, e.link[i] or FAR)
            end
            seconds, xp = seconds + s + yards * 1.3 / P.speed, xp + x
        end
        for _, p in ipairs(c.before) do
            if chosen[p] == "closed" or not chosen[p] and could[p].need > level then return end
            if not chosen[p] then add(could[p]) end
        end
        add(c)
        return xp / seconds * (was[c.qid] and P.stays or 1) / (1 + (set == "way" and c.off[1] or 0) / OFF)
    end
    for _, c in ipairs(list) do if c.active and was[c.qid] then take(c, math.max(c.need, own)) end end
    local short
    for level = own, top - 1 do
        local want = xpTo(level + 1) * P.spare
        while have[level] < want do
            local best, bestRate
            for _, side in ipairs({ true, false }) do -- once you are on the dungeon's side of the sea, the other is for when nothing is left
                for _, c in ipairs(best and {} or list) do
                    local r = (level < opens or c.near == side) and rate(c, level)
                    if r and (not bestRate or r > bestRate) then best, bestRate = c, r end
                end
            end
            breathe()
            if not best then break end
            for _, p in ipairs(best.before) do if not chosen[p] then take(could[p], level) end end
            take(best, level)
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
    looking = overFrames("dungeon", function(breathe)
        local fill = pickFill(area, was, breathe)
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
    if mode == "complete" or looking then return end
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
-- and the dungeon guide choose. A zone that is open already is gone back to, and there is one levelling and one dungeon
-- guide, as they go from place to place themselves. Nothing is kept of how far one was: it goes by your quests as they are now.
function QCG:StartGuide(mode, key)
    self.db.guideZones = nil -- what an earlier version kept
    leave()
    local tabs, at = self:OpenGuides(), nil
    for i, tab in ipairs(tabs) do
        if tab.mode == mode and (mode ~= "complete" or tab.key == key) then at = i end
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
