-- The hands and feet of our people: a body gets an order ("hold", "go", "fight": Fight.lua, "clear": Clear.lua, "flee": Head.lua, "strip": Remains.lua, or "way": Will.lua) and carries it out with the game's own actions:
-- it walks or runs, opens doors, gets in through windows and over fences, finds a way round what holds it up.
-- What to do about zombies is for the head (Head.lua): it may put an order of its own in between, and what was interrupted is
-- kept in it ("before", or "after" while it waits for things to calm down). It strikes back when somebody hits it with a
-- weapon or a fist. Whom it sees and hears: Senses.lua; what it wants of them: Will.lua.
-- Everything it does is written to the journal with the reason (ThoseWhoRemain/Journal).

require "ThoseWhoRemain/Journal"
require "ThoseWhoRemain/Windows"
require "ThoseWhoRemain/Arms"
require "ThoseWhoRemain/Look"
require "ThoseWhoRemain/Save"
require "ThoseWhoRemain/Fight"
require "ThoseWhoRemain/Senses"
require "ThoseWhoRemain/Shelter"
require "ThoseWhoRemain/Clear"
require "ThoseWhoRemain/Siren"
require "ThoseWhoRemain/Remains"
require "ThoseWhoRemain/Head"
require "ThoseWhoRemain/Will"
require "TimedActions/ISTimedActionQueue"
require "TimedActions/WalkToTimedAction"

local T = ThoseWhoRemain
local P = {
    THINK_MS = 100,
    LONGEST_TICK_MS = 250,
    MOST_TIMES = 10,        -- when time is sped up, so does the clock, up to this: the game's search for a way does not
    LOOK_MS = 400,          -- how often it is counted who is after the body
    LOOK_TILES = 14,
    CHECK_MS = 3000,        -- after spawning: one line in the journal on whether the body really works
    MAX_FAILS = 2,          -- walks that ended short of the goal before looking for another way
    WAIT_MS = 4000,         -- no way to a foe: so long until the next try. It may come by itself ...
    WAITS = 5,              -- ... and so many tries before the fight is given up
    MAX_SLIPS = 6,          -- slipping off tall fences does not count as such a walk, up to so many times
    STUCK_MS = 6000,        -- walking without moving: a problem
    BOGGED_MS = 3000,       -- not getting on for so long: round it. (The game leads a way over a fence that it lets nobody climb)
    BOGGED_REAL_MS = 1000,  -- ... and for so long by the clock on the wall
    BOG_TILES = 1.5,        -- stuck again so close to the same spot ...
    BOG_MS = 120000,        -- ... within this time ...
    DETOURS = 2,            -- ... more often than this: there is no getting on
    ROUND = { 7, 5, 3 },    -- so far to the side
    BLOCKED_MS = 700,       -- walking and not getting on for so long ...
    BLOCKED_TILES = 0.9,    -- ... with somebody this close: squeeze past ...
    PASS_MS = 4000,         -- ... for no longer than this
    SNAPSHOT_MS = 30000,    -- where it is and what it does: this often, and ...
    WALK_SNAPSHOT_MS = 10000,   -- ... on its way
    REPORT_MS = 300000,
    POST_TILES = 2,         -- driven no further than this from where it was told to stay: good enough
    RESUME_TILES = 25,      -- a foe further away than this is not gone after again
    MAX_ERRORS = 5,
    MAX_LOSSES = 3,         -- bodies that vanish for no reason: no more tries before the game is loaded again
    FAR_TILES = 45,         -- beyond this the world around the NPC unloads: take it out first. More on a large screen:
    EDGE_TILES = 8,         -- ... so far from the edge of what the game has loaded
}
T.People = P
T.people = T.people or {}

-- The time NPCs live by: it stands still while the game does. (In Kin 0.0.13 a pause looked like walking on the spot.)
local clock, lastTick = 1000, 0
local function passing()
    local real = getTimestampMs()
    local fast = getGameTime():getTrueMultiplier()
    local times = math.max(1, math.min(P.MOST_TIMES, fast))
    P.hurry = math.max(1, fast / times)     -- the world is so many times faster still: look out so much more often
    clock = clock + math.max(0, math.min(P.LONGEST_TICK_MS, real - lastTick)) * times
    lastTick = real
    return clock
end

function P.now() return clock end

-- The game's own walk ends at once when time is sped up twice or more: a player shall not oversleep a zombie
local Walk = ISWalkToTimedAction:derive("ThoseWhoRemainWalk")

function Walk:isValid()
    return not self.character:getVehicle()
end

local function distance(a, x, y)
    local dx, dy = a:getX() - x, a:getY() - y
    return math.sqrt(dx * dx + dy * dy)
end
P.distance = distance

----- coming and going -----

-- An NPC for a body, new or back from the save. The id tells a twin from the real one.
function P.adopt(body, name, id)
    local npc = { body = body, name = name, id = id or string.format("%.0f-%d", getTimestampMs(), ZombRand(1000000)),
        order = { kind = "hold" }, pace = "walk", fails = 0, slips = 0, errors = 0, chasers = 0, nextThink = 0, nextLook = 0,
        checkAt = clock + P.CHECK_MS, nextSnapshot = clock + P.CHECK_MS }
    table.insert(T.people, npc)
    return npc
end

function P.spawn(square)
    local female = ZombRand(2) == 0
    local body = RemainNative.spawn(square:getX(), square:getY(), square:getZ(), female)
    if not body then
        T.log("no NPC: " .. tostring(RemainNative.lastError()))
        return nil
    end
    local desc = body:getDescriptor()
    local npc = P.adopt(body, desc:getForename() .. " " .. desc:getSurname())
    T.log(string.format("spawned at %d,%d,%d, a %s, voice %s %s", square:getX(), square:getY(), square:getZ(), female and "woman" or "man",
        tostring(desc:getVoicePrefix()), tostring(desc:getVoiceType())), npc)
    local ok, err = pcall(T.Look.make, npc)
    if not ok then T.log("ERROR could not equip: " .. tostring(err), npc) end
    return npc
end

local function busy(npc)
    return npc.action ~= nil and ISTimedActionQueue.hasAction(npc.action)
end

P.busy = busy

-- No weapon raised at nobody any more: that is for going through a house
local function lower(npc)
    if not npc.guards then return end
    npc.guards = nil
    RemainNative.atEase(npc.body)
end

-- Stop what the hands and feet do. Only our own action is cancelled, and only when there is one.
local function halt(npc)
    if busy(npc) or npc.loading then ISTimedActionQueue.clear(npc.body) end
    npc.action, npc.loading = nil, nil
    if npc.order.stance then
        npc.order.stance = false
        RemainNative.stance(npc.body, nil)
    end
    lower(npc)
    T.Windows.letGo(npc.body)
end
P.halt = halt

local function takeOut(npc)
    for i = #T.people, 1, -1 do
        if T.people[i] == npc then table.remove(T.people, i) end
    end
    ISTimedActionQueue.queues[npc.body] = nil
    T.Senses.forget(npc.body)
    for _, other in ipairs(T.people) do
        -- What it meant to do after something else
        local o = other.order
        while o do
            local later = o.after or o.before
            if later and later.foe == npc.body then
                if o.after then o.after = later.before else o.before = later.before end
            else
                o = later
            end
        end
        if other.order.foe == npc.body then P.resume(other, other.order.before) end
        if other.struckBy == npc.body then other.struckBy = nil end
    end
    if T.panel and T.panel.chosen == npc then T.panel.chosen = nil end
    RemainNative.despawn(npc.body)
end

-- For good
function P.remove(npc, why)
    pcall(halt, npc)
    takeOut(npc)
    npc.removed = true
    T.log("removed (" .. why .. ")", npc)
end

-- Out of the world, into the save. broken: not back before the game is loaded again
function P.store(npc, why, broken)
    local ok, err = pcall(halt, npc)
    if not ok then T.log("ERROR could not stop: " .. tostring(err), npc) end
    local record = T.Save.put(npc, why, broken)
    takeOut(npc)
    return record
end

----- walking -----

local function start(npc, action)
    halt(npc)
    npc.action = action
    ISTimedActionQueue.add(action)
end

P.start = start

-- Something for the hands alone: the stance stays as it is
function P.act(npc, action)
    if busy(npc) then ISTimedActionQueue.clear(npc.body) end
    lower(npc)      -- the game's own actions end when the weapon is raised
    npc.action = action
    ISTimedActionQueue.add(action)
end

local function walk(npc, square)
    npc.moved, npc.slipped = nil, nil
    -- On its way already: only the goal changes. A new walk would stop the body until the game has found the way
    local walking = npc.action
    if walking and walking.location and walking.result == BehaviorResult.Working and busy(npc) then
        if walking.location ~= square then
            walking.location = square
            npc.body:getPathFindBehavior2():pathToLocation(square:getX(), square:getY(), square:getZ())
        end
        return
    end
    start(npc, Walk:new(npc.body, square))
end
P.walk = walk

local function setState(npc, state, why)
    if npc.state == state then return end
    T.note(npc, tostring(npc.state) .. " -> " .. state .. (why and (": " .. why) or ""))
    npc.state = state
end

-- What has been tried on the way so far
local function forget(npc)
    npc.fails, npc.slips, npc.slipped = 0, 0, nil
    npc.detour, npc.bog, npc.moved = nil, nil, nil
    npc.entry, npc.triedWindows, npc.windowsTried, npc.deadEnds, npc.gotInto = nil, nil, nil, nil, nil
end
P.forget = forget

local function setOrder(npc, order)
    halt(npc)
    npc.order = order
    npc.fetch, npc.drawSince = nil, nil
    forget(npc)
    local here = npc.body:getCurrentSquare()
    order.from = here and here:getRoom() or nil
end
P.order = setOrder

-- The square itself, or the nearest one in the same room somebody can stand on: the pathfinder refuses a goal under
-- furniture at once, from wherever it is asked
function P.standable(square)
    if square:isFree(false) then return square end
    local best, bestGap
    for x = square:getX() - 2, square:getX() + 2 do
        for y = square:getY() - 2, square:getY() + 2 do
            local s = getCell():getGridSquare(x, y, square:getZ())
            if s and s:getRoom() == square:getRoom() and s:isFree(false) then
                local gap = distance(square, x, y)
                if not best or gap < bestGap then best, bestGap = s, gap end
            end
        end
    end
    return best
end

-- pace: "walk", "run", "sprint", or nil for the one it has
function P.go(npc, wanted, pace)
    local square = P.standable(wanted)
    if not square then
        T.log(string.format("order refused: nobody can stand at %d,%d or near it", wanted:getX(), wanted:getY()), npc)
        return false
    end
    if square ~= wanted then T.note(npc, string.format("%d,%d is taken, going next to it", wanted:getX(), wanted:getY())) end
    if pace then P.setPace(npc, pace) end
    npc.retreat = nil
    setOrder(npc, { kind = "go", x = square:getX(), y = square:getY(), z = square:getZ() })
    local room = square:getRoom()
    T.log(string.format("order: %s to %d,%d,%d, %.1f tiles away, %s", npc.pace, npc.order.x, npc.order.y, npc.order.z,
        distance(npc.body, npc.order.x + 0.5, npc.order.y + 0.5), room and "in a room: " .. tostring(room:getName()) or "outside"), npc)
    return true
end

function P.hold(npc)
    npc.retreat = nil
    setOrder(npc, { kind = "hold" })
    T.log("order: stay", npc)
end

-- What an order of its own interrupts, to go on with it later
local function interrupted(npc)
    local o = npc.order
    if o.after then return o.after end
    if o.kind == "go" or o.kind == "clear" then return o end
    if o.kind == "flee" or o.kind == "way" or o.kind == "strip" or o.wary then return o.before end
    if o.kind == "fight" and not o.foe:isDead() then return { kind = "fight", foe = o.foe, before = o.before } end
    return o.before or { kind = "hold", x = math.floor(npc.body:getX()), y = math.floor(npc.body:getY()), z = math.floor(npc.body:getZ()) }
end

P.interrupted = interrupted

-- The pace it was told, not the one of the fight
local function usual(npc) return npc.order.pace or npc.pace end
P.usual = usual

-- why: "told to", "struck first", "self-defence", "as before", or "my own will" and "cornered" (Will.lua)
function P.fight(npc, foe, why, before)
    if foe == npc.body or foe:isDead() then return false end
    local o = npc.order
    if why == "struck first" then before = (o.kind == "go" or o.kind == "clear") and o or (o.kind == "flee" or o.kind == "way" or o.kind == "strip") and o.before or o.after
    elseif why == "my own will" or why == "cornered" then before = interrupted(npc)
    elseif why == "self-defence" then
        before = interrupted(npc)
        if npc.struckBy and not npc.struckBy:isDead() then before = { kind = "fight", foe = npc.struckBy, before = before } end
    end
    local pace = usual(npc)
    setOrder(npc, T.Fight.order(foe))
    npc.order.before, npc.order.pace, npc.order.wary = before, pace, why == "self-defence"
    npc.struckBy = nil
    if npc.pace == "sneak" then P.setPace(npc, "run") end
    if why == "told to" or why == "struck first" then T.Senses.told(npc, foe) end
    local held = npc.body:getPrimaryHandItem()
    T.log(string.format("fight: %s, %s, %.1f tiles away, in hand %s", npc.order.name, why, distance(npc.body, foe:getX(), foe:getY()),
        held and held:getType() or "nothing"), npc)
    if foe:isGodMod() then T.log("WARN " .. npc.order.name .. " cannot be hurt, a cheat of the debug mode is on: blows will do nothing", npc) end
    return true
end

function P.setPace(npc, pace)
    npc.pace = pace
    RemainNative.pace(npc.body, pace)
end

-- Away from those that are after it: Head.lua
function P.flee(npc, now, why)
    local before, pace, r = interrupted(npc), usual(npc), npc.retreat
    if not r or now - r.at > T.Head.RETREATS_MS then r = { times = 0, at = now } end
    npc.retreat = r
    T.Head.counts(npc, r)
    setOrder(npc, { kind = "flee", before = before, pace = pace, since = now, bad = {} })
    T.log("I get away from here: " .. why, npc)
end

-- Got away: wait a while and go on
function P.calm(npc, now)
    local o, r = npc.order, npc.retreat
    local after = o.before
    P.setPace(npc, usual(npc))
    T.log(string.format("got away, %.0f s", (now - (o.since or now)) / 1000), npc)
    if after and r and r.times >= T.Head.RETREATS then
        T.log("driven away once more, I do not go back there", npc)
        after = nil
    end
    setOrder(npc, { kind = "hold", after = after, backAt = now + T.Head.CALM_MS })
    T.Head.lookBack(npc)
end

-- On with what was interrupted; nil: stay here
function P.resume(npc, before)
    local retreat = npc.retreat
    while before and before.kind == "fight" do
        if not before.foe:isDead() and before.foe:getCurrentSquare() and distance(npc.body, before.foe:getX(), before.foe:getY()) < P.RESUME_TILES then
            T.note(npc, "back to " .. T.Fight.nameOf(before.foe))
            return P.fight(npc, before.foe, "as before", before.before)
        end
        before = before.before
    end
    if before and before.kind == "clear" then return T.Clear.resume(npc, before) end
    local square = before and getCell():getGridSquare(before.x, before.y, before.z)
    if not square or before.kind == "hold" and distance(npc.body, before.x + 0.5, before.y + 0.5) < P.POST_TILES or not P.go(npc, square) then P.hold(npc) end
    npc.retreat = retreat
end

-- To the side of where it is stuck, across the way it wanted to go; or back
local function sideOf(npc)
    local body, goal = npc.body, npc.action.location
    local x, y, z = body:getX(), body:getY(), math.floor(body:getZ())
    local dx, dy = goal:getX() + 0.5 - x, goal:getY() + 0.5 - y
    local far = math.max(0.1, math.sqrt(dx * dx + dy * dy))
    dx, dy = dx / far, dy / far
    local here, turn = body:getCurrentSquare(), ZombRand(2) == 0 and 1 or -1
    for _, way in ipairs({ { -dy * turn, dx * turn }, { dy * turn, -dx * turn }, { -dx, -dy } }) do
        for _, tiles in ipairs(P.ROUND) do
            local square = getCell():getGridSquare(math.floor(x + way[1] * tiles), math.floor(y + way[2] * tiles), z)
            if here and square and square:isFree(false) and square:getRoom() == here:getRoom() then return square end
        end
    end
    return nil
end

-- On its way and not getting on: try another way round, do not push against the fence for an hour (Kin 0.0.44).
-- "round", "lost", or nil: it does get on
local function bogged(npc, now)
    local m = npc.moved
    if not busy(npc) or not npc.action.location or not m or now - m.at < P.BOGGED_MS + (npc.passing and P.PASS_MS or 0) then return nil end
    if getTimestampMs() - m.real < P.BOGGED_REAL_MS then return nil end
    local x, y, bog = npc.body:getX(), npc.body:getY(), npc.bog
    if not bog or distance(npc.body, bog.x, bog.y) > P.BOG_TILES or now - bog.at > P.BOG_MS then
        bog = { x = x, y = y, times = 0 }
        npc.bog = bog
    end
    bog.times, bog.at = bog.times + 1, now
    local square = bog.times <= P.DETOURS and sideOf(npc)
    if not square then return "lost" end
    T.log(string.format("I do not get on here, at %.1f,%.1f: round it, by way of %d,%d", x, y, square:getX(), square:getY()), npc)
    halt(npc)
    walk(npc, square)
    npc.detour = npc.action
    return "round"
end

local function giveUp(npc, now, why)
    local order = npc.order
    if order.kind == "clear" then return T.Clear.blocked(npc, why) end
    if order.kind == "strip" then return T.Remains.blocked(npc, why) end
    if order.kind == "fight" then
        order.waits = order.waits or 0
        if order.waits < P.WAITS then
            halt(npc)
            forget(npc)
            order.waits, order.waitUntil = order.waits + 1, now + P.WAIT_MS
            T.note(npc, string.format("%s to %s: I wait for it (%d)", why, order.name, order.waits))
            return
        end
        P.setPace(npc, order.pace)
        if order.before then
            T.log("gave up: " .. why, npc)
            P.resume(npc, order.before)
            return
        end
    end
    if order.pace then P.setPace(npc, order.pace) end
    setOrder(npc, { kind = "hold", gaveUp = true })
    T.log("gave up: " .. why, npc)
end

-- As long as a blow goes on the game empties the queue of actions in every frame (SwipeStatePlayer.execute): a walk
-- begun meanwhile ends at once, and that says nothing about the way (seen in 0.1.5: "no way there" to a zombie nearby)
local function inBlow(body)
    return RemainNative.striking(body) or body:getCurrentStateName() == "SwipeStatePlayer"
end
P.inBlow = inBlow

-- A shut door next to the body, in words, or "": the likely reason why a walk ends early
local function shutDoor(body)
    for x = math.floor(body:getX()) - 1, math.floor(body:getX()) + 1 do
        for y = math.floor(body:getY()) - 1, math.floor(body:getY()) + 1 do
            local square = getCell():getGridSquare(x, y, math.floor(body:getZ()))
            local door = square and square:getIsoDoor()
            if door and not door:IsOpen() then
                return string.format("; a shut door at %d,%d: %s", x, y, door:isBarricaded() and "barricaded" or door:isLockedByKey() and "locked, needs a key"
                    or door:isLocked() and "locked" or door:isObstructed() and "something stands before it" or "not locked")
            end
        end
    end
    return ""
end

local function obey(npc, now)
    local body, order = npc.body, npc.order
    -- On the run it takes no notice; in its hiding place it does
    if npc.struckBy and (order.kind ~= "flee" or order.shelter and order.shelter.stage == "hide") then
        if T.Will.evades(npc, npc.struckBy, now) or not P.fight(npc, npc.struckBy, "struck first") then npc.struckBy = nil end
        order = npc.order
    end
    if order.kind == "fight" then
        local result = T.Fight.step(npc, now, halt)
        if result == "over" then
            P.setPace(npc, order.pace)
            if T.Head.next(npc, now) then return end
            -- In a house it goes through it has to meet them anyway
            if order.wary and not (order.before and order.before.kind == "clear") and T.Shelter.lingers(npc, now, now) then
                T.log("I still hear them: I wait in here before I go on", npc)
                setOrder(npc, { kind = "hold", after = order.before, backAt = now + T.Head.CALM_MS, lingers = now })
            elseif order.before and T.Remains.waits(npc) then        -- first the things of the one it has killed
                setOrder(npc, { kind = "hold", after = order.before, backAt = now + T.Remains.STAYS_MS })
            else
                P.resume(npc, order.before)
            end
            return
        end
        if result == "near" then
            npc.moved = nil
            order.waits, order.waitUntil = 0, nil
            setState(npc, "fighting", order.name)
            return
        end
        if result == "search" then
            npc.moved = nil
            order.waits, order.waitUntil = 0, nil
            setState(npc, "looking around", "I have lost sight of " .. order.name)
            return
        end
        if result == "fetch" then
            setState(npc, "getting a weapon", "before I fight " .. order.name)
            T.Arms.fetch(npc, now)
            return
        end
        local moved = T.Fight.follow(npc, now)
        if moved then
            if moved == "elsewhere" then
                if npc.entry or npc.detour then halt(npc) end
                forget(npc)
                order.waitUntil = nil
                order.from = body:getCurrentSquare() and body:getCurrentSquare():getRoom() or nil
            end
            local square = getCell():getGridSquare(order.x, order.y, order.z)
            if busy(npc) and square then walk(npc, square) end
        end
        if not order.x then return end
        if now < (order.waitUntil or 0) then
            setState(npc, "waiting", "no way to " .. order.name)
            return
        end
    elseif order.kind == "flee" then
        T.Head.run(npc, now)
        if npc.order == order then setState(npc, T.Shelter.describe(npc) or "getting away") end
        return
    elseif order.kind == "way" then
        local state = T.Will.run(npc, now)
        if npc.order == order and state then setState(npc, state) end
        return
    elseif order.kind == "clear" or order.kind == "strip" then
        local result = order.kind == "clear" and T.Clear.step(npc, now) or order.kind == "strip" and T.Remains.run(npc, now)
        if not result or npc.order ~= order then return end
        if result ~= "far" then
            npc.moved = nil
            return setState(npc, result)
        end
    elseif order.kind ~= "go" then
        if order.lingers and now >= (order.hearAt or 0) then
            order.hearAt = now + T.Shelter.HEAR_MS
            if T.Shelter.lingers(npc, now, order.lingers) then order.backAt = now + T.Head.CALM_MS end
        end
        if order.backAt and now >= order.backAt and not (npc.threat and #npc.threat.list > 0) then
            order.backAt = nil
            local many = order.after and order.after.kind == "clear" and T.Head.outnumbered(npc)
            if many then return T.Clear.forsake(npc, order.after, string.format("there are still %d of them, too many for me: I do not go back in there", many)) end
            if order.after then
                T.log("all quiet, back to what I was doing", npc)
                if npc.retreat then npc.retreat.times = npc.retreat.times + 1 end
                P.resume(npc, order.after)
                return
            end
        end
        local doing = T.Wounds.step(npc, now) or T.Arms.rest(npc, now) or T.Loot.rest(npc, now)
        if npc.order ~= order then return end
        setState(npc, doing or order.backAt and "waiting for things to calm down" or "holding", order.gaveUp and "no way there" or nil)
        return
    end
    local here, goal = body:getCurrentSquare(), getCell():getGridSquare(order.x, order.y, order.z)
    if order.kind == "go" and distance(body, order.x + 0.5, order.y + 0.5) < 0.9 and math.floor(body:getZ()) == order.z
            and here and goal and here:getRoom() == goal:getRoom() then    -- not yet there on the other side of the wall
        if order.pace then P.setPace(npc, order.pace) end
        setOrder(npc, { kind = "hold" })
        T.log("arrived", npc)
        return
    end
    if npc.detour and npc.detour == npc.action and not busy(npc) then npc.detour, npc.action = nil, nil end
    if inBlow(body) then
        if not busy(npc) then npc.action = nil end
        return
    end
    if order.kind == "go" and not npc.entry and not npc.detour then
        local doing = T.Wounds.step(npc, now)
        if doing then return setState(npc, doing, "before I go on") end
    end
    local stuck = bogged(npc, now)
    if stuck == "lost" then
        giveUp(npc, now, string.format("I do not get on from %.1f,%.1f, whichever way I try", body:getX(), body:getY()))
        return
    end
    if stuck or npc.detour and npc.detour == npc.action then return end
    npc.detour = nil
    if busy(npc) then return end
    if npc.entry then
        npc.action = nil
        setState(npc, "opening a window", "no other way")
        local result = T.Windows.step(npc, now, start, walk)
        if result == "busy" then return end
        npc.fails = result == "ready" and 0 or P.MAX_FAILS
    elseif npc.action then
        npc.action = nil
        if npc.slipped and npc.slips < P.MAX_SLIPS then
            npc.slips = npc.slips + 1
            T.note(npc, string.format("slipped off the fence, once more (%d)", npc.slips))
        elseif order.kind ~= "fight" or distance(body, order.x + 0.5, order.y + 0.5) > 1.5 then
            npc.fails = npc.fails + 1
            T.note(npc, string.format("the walk ended %.1f tiles short of the goal (%d)%s", distance(body, order.x + 0.5, order.y + 0.5), npc.fails, shutDoor(body)))
        end
        npc.slipped = nil
    end
    if npc.fails >= P.MAX_FAILS or not goal then
        if goal and order.kind ~= "strip" and (order.kind ~= "clear" or order.stage == "approach") and T.Windows.begin(npc) then return end
        giveUp(npc, now, (goal and "no way there" or "the goal is not loaded")
            .. (body:getClimbingFailChanceInt() < 1 and ", and too weak for tall fences" or ""))
        return
    end
    setState(npc, npc.pace == "walk" and "walking" or npc.pace == "sneak" and "sneaking" or "running", string.format("the goal is %.1f tiles away", distance(body, order.x + 0.5, order.y + 0.5)))
    walk(npc, goal)
end

-- The one that stands in the way: another NPC or the player
local function inTheWay(npc)
    local body = npc.body
    local function near(other)
        return other ~= body and not other:isDead() and math.floor(other:getZ()) == math.floor(body:getZ())
            and distance(body, other:getX(), other:getY()) < P.BLOCKED_TILES
    end
    for _, other in ipairs(T.people) do
        if near(other.body) then return other.name end
    end
    local player = getSpecificPlayer(0)
    return player and near(player) and "the player" or nil
end

-- Two that meet head-on in a doorway push each other back for ever (75 s in Kin 0.0.27): turn the shoulder, walk round
local function squeeze(npc, now)
    local body, p = npc.body, npc.passing
    if p then
        if now - p.since > P.PASS_MS or not inTheWay(npc) then
            RemainNative.solid(body, true)
            npc.passing, npc.slowAt = nil, nil
            T.note(npc, string.format("past %s after %.1f s", p.who, (now - p.since) / 1000))
        end
        return
    end
    local walks = busy(npc) and npc.action.location ~= nil and not npc.bodyState:find("^climb")
    local s = npc.slowAt
    if not walks or not s or distance(body, s.x, s.y) > 0.3 then
        npc.slowAt = walks and { x = body:getX(), y = body:getY(), at = now } or nil
        return
    end
    if now - s.at < P.BLOCKED_MS then return end
    local who = inTheWay(npc)
    if not who then return end
    npc.passing = { who = who, since = now }
    RemainNative.solid(body, false)
    T.note(npc, who .. " is in my way: squeezing past")
end

----- watching over the body -----

-- What the NPC is doing right now, everything in one line
function P.snapshot(npc)
    local b, o = npc.body, npc.order
    local near = RemainNative.threats(b, P.LOOK_TILES)
    return string.format("at %.1f,%.1f,%d; %s, order %s%s, %s; body %s; health %.0f; action %s; fails %d; %s; zombies: %s",
        b:getX(), b:getY(), math.floor(b:getZ()), tostring(npc.state), o.kind,
        o.kind == "go" and string.format(" %d,%d,%d", o.x, o.y, o.z)
            or o.kind == "clear" and " " .. T.Clear.describe(o)
            or o.kind == "strip" and " " .. o.dead.name
            or o.kind == "fight" and string.format(" %s, %.1f tiles away", o.name, distance(b, o.foe:getX(), o.foe:getY())) or "", npc.pace,
        tostring(b:getCurrentActionContextStateName()), b:getBodyDamage():getOverallBodyHealth(),
        npc.action and tostring(npc.action.Type) or "none", npc.fails, T.Head.describe(npc), near == "" and "none" or near)
end

-- Changes from one to another of the same kind say nothing
local STEPS = { idle = "feet", movement = "feet", aim = "stance", strafe = "stance" }

-- What happened to the body since the last look
local function watch(npc, now)
    local body = npc.body
    local state = tostring(body:getCurrentActionContextStateName())
    if state ~= npc.bodyState then
        if npc.bodyState and not (STEPS[state] and STEPS[state] == STEPS[npc.bodyState]) then T.note(npc, "body: " .. npc.bodyState .. " -> " .. state) end
        npc.bodyState = state
    end
    local damage = body:getBodyDamage()
    local health = damage:getOverallBodyHealth()
    local wounds = string.format("bites %d, scratches %d, bleeding %d, infected %s", damage:getNumPartsBitten(),
        damage:getNumPartsScratched(), damage:getNumPartsBleeding(), tostring(damage:IsInfected()))
    if npc.wounds and (wounds ~= npc.wounds or health < npc.health - 5) then
        local line = string.format("hurt: health %.1f -> %.1f, %s", npc.health, health, wounds)
        if wounds ~= npc.wounds then T.log(line, npc) else T.note(npc, line) end
        npc.health = health
    end
    npc.wounds = wounds
    npc.health = npc.health and math.max(npc.health, health) or health
    if state:find("^climb") then
        npc.moved = nil
        if not npc.climbFrom then npc.climbFrom = { x = body:getX(), y = body:getY(), wall = state == "climbwall" } end
    elseif npc.climbFrom then
        local from = npc.climbFrom
        T.note(npc, string.format("climbed from %.1f,%.1f to %.1f,%.1f", from.x, from.y, body:getX(), body:getY()))
        npc.slipped = from.wall and distance(body, from.x, from.y) < 0.6
        npc.climbFrom = nil
    end
    if busy(npc) and npc.action.location then
        local m = npc.moved
        if not m or distance(body, m.x, m.y) > 0.3 then
            npc.moved = { x = body:getX(), y = body:getY(), at = now, real = getTimestampMs() }
        elseif now - m.at > P.STUCK_MS and not m.told then
            m.told = true
            T.log("PROBLEM walking on the spot for " .. P.STUCK_MS / 1000 .. " s. " .. P.snapshot(npc), npc)
        end
    end
    if now >= npc.nextSnapshot then
        npc.nextSnapshot = now + (npc.order.kind ~= "hold" and P.WALK_SNAPSHOT_MS or P.SNAPSHOT_MS)
        T.Journal.fact(npc, "now", P.snapshot(npc))
    end
end

local function readNative(npc)
    local line = RemainNative.takeNote(npc.body)
    while line do
        T.note(npc, line)
        line = RemainNative.takeNote(npc.body)
    end
end

local function think(npc, player, now)
    local body = npc.body
    readNative(npc)
    if body:isDead() then
        if not npc.dead then
            npc.dead = true
            halt(npc)
            local o = npc.order
            T.log("died. " .. (o.kind == "fight" and "Fought " .. o.name .. ": " .. T.Fight.score(npc, o, now) .. ". " or "") .. P.snapshot(npc), npc)
            npc.struckBy, npc.known, npc.threat, npc.traces, npc.will = nil, nil, nil, nil, nil
            npc.order = { kind = "hold" }       -- it holds the foe, and that one may be gone tomorrow
        end
        return
    end
    if distance(body, player:getX(), player:getY()) > P.FAR_TILES then
        P.store(npc, "too far from the player")
        return
    end
    if npc.checkAt and now >= npc.checkAt then
        npc.checkAt = nil
        T.log(RemainNative.describe(body), npc)
    end
    watch(npc, now)
    squeeze(npc, now)
    if now >= npc.nextLook then
        npc.nextLook = now + P.LOOK_MS
        npc.chasers = RemainNative.look(body, P.LOOK_TILES)
    end
    -- Half through a window nothing else can be done
    if npc.bodyState:find("^climb") then return end
    T.Senses.step(npc, now)
    T.Head.step(npc, now)
    T.Will.step(npc, now)
    T.Siren.step(npc, now)
    T.Remains.step(npc, now)
    obey(npc, now)
end

-- The game took the body away. Normal when its place unloads; anything else is a mistake of ours, not to be repeated
-- for ever (Kin 0.0.21: a loaded body came and went each second)
local function lost(npc, player)
    local body = npc.body
    if not getCell():getGridSquare(math.floor(body:getX()), math.floor(body:getY()), math.floor(body:getZ())) then
        P.store(npc, "the world around it is gone")
        return
    end
    -- A new character after a death: the game drops the whole map and loads it again around them (AddCoopPlayer.StartMapLoading).
    -- It is the dead one still who is the player at that moment
    if player:isDead() then
        P.store(npc, "the world is loaded again for a new character")
        return
    end
    npc.losses = (npc.losses or 0) + 1
    T.log("PROBLEM the body is gone although its place is loaded, time " .. npc.losses, npc)
    P.store(npc, "the game took the body away", npc.losses >= P.MAX_LOSSES)
end

-- The game loads 104 to 152 tiles across, by the size of the screen (IsoChunkMap.CalcChunkWidth)
local function measure()
    local map = getCell():getChunkMap(0)
    local width = map and map:getWidthInTiles() or 0
    if width == P.width or width <= 0 then return end
    P.width = width
    P.FAR_TILES = math.max(45, math.floor(width / 2) - P.EDGE_TILES)
    T.note(nil, string.format("the game has loaded %d tiles across: bodies live within %d tiles of the player", width, P.FAR_TILES))
end

local nextSweep, nextReport = 0, 0
local function onTick()
    if not T.running then return end
    RemainNative.tick()
    local news = RemainNative.takeNews()
    if news then T.note(nil, news) end
    local player = getSpecificPlayer(0)
    if not player or getGameSpeed() == 0 then return end
    measure()
    T.Save.tick(player)
    if #T.people == 0 then return end
    local now = passing()
    if now >= nextSweep then
        nextSweep = now + 1000
        RemainNative.sweep()
    end
    if now >= nextReport then
        nextReport = now + P.REPORT_MS
        T.note(nil, "java: " .. RemainNative.report())
    end
    for i = #T.people, 1, -1 do
        local npc = T.people[i]
        if not RemainNative.isBody(npc.body) then
            if npc.dead or npc.body:isDead() then
                table.remove(T.people, i)
                ISTimedActionQueue.queues[npc.body] = nil
                T.log("body left the world (a corpse now)", npc)
            else
                lost(npc, player)
            end
        elseif now >= npc.nextThink then
            npc.nextThink = now + P.THINK_MS
            local ok, err = pcall(think, npc, player, now)
            if not ok then
                npc.errors = npc.errors + 1
                T.log("ERROR in state " .. tostring(npc.state) .. ", order " .. npc.order.kind .. ": " .. tostring(err), npc)
                if npc.errors >= P.MAX_ERRORS then P.store(npc, "too many errors", true) end
            end
        end
    end
end

Events.OnTick.Add(onTick)
Events.OnGameStart.Add(function()
    T.people = {}
    nextSweep, nextReport = 0, 0
    T.running = T.problem() == nil
    if T.running then
        RemainNative.reset()
        T.Save.load()
    end
end)
