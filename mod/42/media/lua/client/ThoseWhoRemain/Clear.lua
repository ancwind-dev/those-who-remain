-- Going through a house, room by room, alone. It goes to a front door, listens, goes in and looks at every corner before it
-- goes on: what is near comes first, so that nothing unchecked is left behind. In each room it turns to what it has not seen
-- yet; before a shut door it stops and listens, opens it and looks in from the threshold. In the dark it sees a few steps
-- far and has to walk into every corner. Which squares it has seen and where to go next: RemainNative.survey... (Survey.java).
-- What is a wall to it: a door that does not open. Zombies are for the head (Head.lua): it fights them or gets away, by the way it
-- came in when that is free, and goes on afterwards. It gives the house up when it is hurt, when it was driven out twice, or when
-- it hears more behind the door than it dares to take on.
-- What it takes along, and whether it strolls, goes with the weapon raised or crouches (order.manner): Loot.lua.
-- A basement belongs to the house above it, with the stairs inside or under a hut in the garden. To the game it is a building of its own.
-- The order is "clear": building; cellars; stage: approach or rooms; gate: the door it stands before; x, y, z: where it walks now;
-- exit: where it stood last outside; came: where it stood first inside.

require "ThoseWhoRemain/Journal"
require "ThoseWhoRemain/Arms"
require "ThoseWhoRemain/Wounds"
require "ThoseWhoRemain/Loot"
require "TimedActions/ISOpenCloseDoor"

local T = ThoseWhoRemain
local C = {
    LOOK_MS = 200,
    TURN_MS = 3000,         -- in one room it looks round no longer than this without going on
    FRONT_MS = 2000,        -- so long it listens at the front door ...
    INNER_MS = 900,         -- ... and at one inside
    PEEK_MS = 1200,         -- and looks in when it is open. (The game lets nobody through properly before: timeSinceCloseDoor)
    OPEN_MS = 600,
    OPENS = 2,              -- tries to open one
    HEAR_MS = 500,
    HEAR_TILES = 12,
    AWAIT = 6,              -- tiles: steps in the house this near: it lets them come ...
    AWAIT_MS = 2000,        -- ... for so long ...
    AWAIT_AGAIN_MS = 10000, -- ... and then goes on for so long at least
    NOISE_MS = 40000,       -- all seen, but since this time it has heard somebody it has not met: it has a look there ...
    NOISES = 2,             -- ... so often
    NOISE_WAY = 10000,      -- ms to get there
    SNEAK_MS = 15000,       -- so long after it has heard something it treads softly
    BREATH_MS = 20000,      -- to get its breath back before a door
    PASSED = 1.3,           -- tiles: on the way round the house this near to a stretch's end is there
    NEAR = 12,              -- tiles before the house it slows down to a walk
    MOST_BLOCKED = 8,       -- places it does not get to
    MOST_OUT = 3,           -- times back into the house from outside
    HELD_MS = 1800,         -- with the weapon raised it does not get on for so long: as usual then
}
T.Clear = C

local building, gapTo, where = T.building, T.gapTo, T.where

-- In the house of this order, or under it
local function within(o, house) return house ~= nil and (house == o.building or o.cellars ~= nil and o.cellars[house] == true) end
C.within = within

local function at(body, square) return body:getCurrentSquare() == square and gapTo(body, square) < 0.9 end

-- Where to walk now
local function aim(npc, o, square)
    if o.x == square:getX() and o.y == square:getY() and o.z == square:getZ() then return end
    o.x, o.y, o.z = square:getX(), square:getY(), square:getZ()
    T.People.forget(npc)
    local here = npc.body:getCurrentSquare()
    o.from = here and here:getRoom() or nil
    if npc.action and npc.action.location and T.People.busy(npc) then T.People.walk(npc, square) end
end

-- To this point; with the weapon raised when that is its manner and its hands are free
local function turn(npc, x, y)
    if npc.order.manner ~= "ready" or T.People.busy(npc) then return npc.body:faceLocationF(x, y) end
    RemainNative.guard(npc.body, x, y)
    npc.guards = true
end

----- beginning and end -----

-- True, or false and why not: "nohouse", "big"
function C.begin(npc, square, why, before)
    local P, house = T.People, square:getBuilding()
    local s = house and RemainNative.surveyBegin(npc.body, house, true)
    if not s or s.rooms == 0 or s.big then
        T.log(s and s.big and string.format("order refused: %d rooms are too many for one", s.rooms) or "order refused: there is no house", npc)
        return false, s and s.big and "big" or "nohouse"
    end
    npc.retreat, npc.lastHouse = nil, nil
    P.order(npc, { kind = "clear", building = house, cellars = s.cellars, rooms = s.rooms, stage = "approach", tried = {}, since = P.now(), pace = npc.pace, blocked = 0, out = 0, before = before, near = s.near })
    T.log(string.format("I go through the house at %s, %s: %d rooms%s", where(square), why, s.rooms, s.below > 0 and string.format(", %d of them in the basement", s.below) or ""), npc)
    T.Loot.begin(npc, npc.order)
    return true
end

-- After something else
function C.resume(npc, o)
    o.gate, o.x, o.turnAt, o.awaitAt, o.room, o.nextLook = nil, nil, nil, nil, nil, 0
    o.noise = nil               -- that was the one it has heard, most likely
    o.allSeen, o.plain, o.creep = nil, nil, nil
    o.stage = within(o, building(npc.body)) and "rooms" or "approach"
    T.People.order(npc, o)
    T.log("back to the house: " .. (o.stage == "rooms" and "on with the rooms" or "in again"), npc)
end

-- to: at a run to there, whatever was before
local function over(npc, o, why, leaves, to)
    local P, r = T.People, RemainNative.surveyEnd(npc.body) or { rooms = o.rooms, seen = 0, missed = "all" }
    npc.lastHouse = { building = o.building, rooms = r.rooms, seen = r.seen, missed = r.missed, why = why, left = leaves == true }
    T.Loot.ends(npc, o)
    T.log(string.format("%s: %d of %d rooms, %.0f s%s", why, r.seen, r.rooms, (P.now() - o.since) / 1000, r.missed ~= "" and ", not seen: " .. r.missed or ""), npc)
    P.setPace(npc, o.pace)
    if to and P.go(npc, to, "run") then
        npc.order.pace = o.pace
        return
    end
    if o.before then return P.resume(npc, o.before) end
    local here = within(o, building(npc.body))
    if leaves and o.exit and here and P.go(npc, o.exit) then return end
    -- Nobody stays in a basement for nothing; and from there, as from upstairs, it knows of no other house
    if here and o.came and math.floor(npc.body:getZ()) ~= o.came:getZ() and P.go(npc, o.came) then return end
    P.order(npc, { kind = "hold" })
end

-- Out of the house, now, and to that square
function C.leave(npc, why, to) over(npc, npc.order, why, true, to) end

-- It has been driven out, and does not go in again
function C.forsake(npc, o, why) over(npc, o, why, true) end

-- No way to where it was going; People.lua asks
function C.blocked(npc, why)
    local P, o = T.People, npc.order
    P.halt(npc)
    P.forget(npc)
    if T.Loot.blocked(npc, o) then return end
    o.blocked = o.blocked + 1
    T.note(npc, string.format("%s to %s,%s", why, tostring(o.x), tostring(o.y)))
    o.x, o.nextLook = nil, 0
    if o.noise and o.noise.on then
        o.noise = nil
        return
    end
    if o.blocked > C.MOST_BLOCKED then return over(npc, o, "I do not get on in this house", true) end
    if o.stage == "approach" then
        if o.breaks then return over(npc, o, "I do not get into this house", true) end
        if o.way then o.tried[where(o.way.outside)] = true end
        o.way, o.gate = nil, nil
    elseif o.gate then
        RemainNative.surveyShut(npc.body, o.gate.door)
        o.gate = nil
    else
        RemainNative.surveySkip(npc.body)
    end
end

----- at a door -----

local function tired(npc) return npc.body:getMoodles():getMoodleLevel(MoodleType.ENDURANCE) >= T.Head.TIRED end

local function face(npc, square) turn(npc, square:getX() + 0.5, square:getY() + 0.5) end

-- What it is doing there, "far": on its way to it, "open": done, "shut": it does not open
local function door(npc, o, g, now)
    local P, body = T.People, npc.body
    if g.done then
        face(npc, g.far)
        return now - g.done > C.PEEK_MS and "open" or "looking in"
    end
    if not at(body, g.near) then
        if g.at then g.at = nil end
        -- The game would lead it through the house, by the locked door it has just tried
        if g.front and g.route == nil then g.route = RemainNative.surveyAround(body, g.near) or false end
        while g.route and g.route[1] and gapTo(body, g.route[1]) < C.PASSED do table.remove(g.route, 1) end
        aim(npc, o, g.route and g.route[1] or g.near)
        return "far"
    end
    if not g.at then
        P.halt(npc)
        g.at, g.tries = now, 0
    end
    face(npc, g.far)
    -- Once is enough for a door that stands open since
    if now - g.at < (not g.front and C.INNER_MS or o.listened and g.door:IsOpen() and 0 or C.FRONT_MS) then return "listening at the door" end
    o.listened = o.listened or g.front
    if not g.heard then
        g.heard = RemainNative.heard(body, C.HEAR_TILES)
        if g.heard > 0 then T.log(string.format("at the door at %s: I hear %d of them", where(g.near), g.heard), npc) end
        if g.heard > T.Head.courage(npc) then return "danger" end
    end
    local doing = T.Arms.rest(npc, now)
    if doing then return doing end
    if tired(npc) and now - g.at < C.BREATH_MS then return "getting its breath back" end
    if P.busy(npc) then return "opening the door" end
    if g.door:IsOpen() then
        g.done = now
        P.halt(npc)
        if g.tries > 0 then T.note(npc, "the door at " .. where(g.near) .. " is open") end
        return "looking in"
    end
    if now < (g.triedAt or 0) + C.OPEN_MS then return "opening the door" end
    if g.tries >= C.OPENS then
        P.halt(npc)
        return "shut"
    end
    g.tries, g.triedAt = g.tries + 1, now
    P.act(npc, ISOpenCloseDoor:new(body, g.door))
    return "opening the door"
end

----- what it hears in there -----

-- Something to say when it waits for it
local function listens(npc, o, now)
    local body = npc.body
    if now >= (o.hearAt or 0) then
        o.hearAt = now + C.HEAR_MS
        local sound = RemainNative.sound(body)
        o.sound = sound and sound.inside and sound or nil
        if o.sound then
            if now - (o.heardAt or -C.SNEAK_MS) >= C.SNEAK_MS then
                T.log(string.format("I hear %s in the house, %.1f tiles away", sound.what, sound.gap), npc)
                T.Loot.heard(npc, o)
            end
            o.heardAt = now
            if not (o.noise and o.noise.on) then o.noise = { x = o.sound.x, y = o.sound.y, at = now } end
        end
    end
    if not o.sound or o.sound.gap > C.AWAIT then
        o.awaitAt = nil
        return nil
    end
    if now < (o.awaitNext or 0) then return nil end
    if not o.awaitAt then
        o.awaitAt = now
        T.People.halt(npc)
    elseif now - o.awaitAt > C.AWAIT_MS then
        o.awaitAt, o.awaitNext = nil, now + C.AWAIT_AGAIN_MS
        return nil
    end
    turn(npc, o.sound.x, o.sound.y)
    return "letting it come"
end

----- the way in -----

local STAGES = {}

local function nearest(npc, o)
    local best, any
    for _, d in ipairs(RemainNative.entrances(npc.body, o.building)) do
        if not any or d.gap < any.gap then any = d end
        if not o.tried[where(d.outside)] and (not best or d.gap < best.gap) then best = d end
    end
    return best, any
end

function STAGES.approach(npc, o, now)
    local body = npc.body
    if within(o, building(body)) then
        o.stage, o.gate, o.x, o.room = "rooms", nil, nil, nil
        T.log("I am in", npc)
        return STAGES.rooms(npc, o, now)
    end
    o.exit = body:getCurrentSquare() or o.exit
    if o.gate then
        local result = door(npc, o, o.gate, now)
        if result == "danger" then
            over(npc, o, "too many in there for me", true)
            return nil
        elseif result == "shut" then
            T.log("the door at " .. where(o.gate.near) .. " is locked", npc)
            o.tried[where(o.gate.near)] = true
            o.gate, o.way, o.x = nil, nil, nil
        elseif result == "open" then
            o.gate, o.x, o.stage, o.nextLook = nil, nil, "rooms", 0
            return STAGES.rooms(npc, o, now)
        else
            return result
        end
    end
    if o.breaks then return "far" end
    local best, any = nearest(npc, o)
    if best then
        o.way = best
        o.gate = { door = best.door, near = best.outside, far = best.inside, front = true }
        T.note(npc, string.format("to the door at %s, %.1f tiles away", where(best.outside), best.gap))
        return door(npc, o, o.gate, now)
    end
    -- People.lua goes for a window by itself when there is no way to a place inside
    local inside = any and any.inside or o.near
    if not inside then
        over(npc, o, "there is no way in", true)
        return nil
    end
    if not T.Loot.breaksIn(npc, o) then
        over(npc, o, "locked, and I do not need it so badly", true)
        return nil
    end
    o.breaks = true
    T.log("no door lets me in: by a window then", npc)
    aim(npc, o, inside)
    return "far"
end

----- the rooms -----

-- Where to go now; false: that was all of it
local function plan(npc, o)
    local next = RemainNative.surveyNext(npc.body)
    if not next then return false end
    if next.door then
        o.gate = { door = next.door, near = next.near, far = next.far }
        T.note(npc, string.format("a shut door at %s, behind it: %s", where(next.near), next.room))
        return true
    end
    local square = getCell():getGridSquare(next.x, next.y, next.z)
    if not square then return false end
    if next.room ~= o.towards then T.note(npc, string.format("to the %s, %d,%d,%d", next.room, next.x, next.y, next.z)) end
    o.towards = next.room
    aim(npc, o, square)
    return true
end

-- Every room is seen, but zombies walk about: where it has heard one last it has a look before it calls the house clear
local function checksNoise(npc, o, now)
    local body, n = npc.body, o.noise
    if not n then return nil end
    if not n.on then
        local square = now - n.at < C.NOISE_MS and (o.noises or 0) < C.NOISES and getCell():getGridSquare(math.floor(n.x), math.floor(n.y), math.floor(body:getZ()))
        square = square and within(o, square:getBuilding()) and T.People.standable(square)
        if not square then
            o.noise = nil
            return nil
        end
        n.on, n.square, o.noises, o.gate = now, square, (o.noises or 0) + 1, nil
        T.note(npc, string.format("all rooms seen, but there was somebody at %s: I have a look", where(square)))
        aim(npc, o, square)
    end
    if not n.there and gapTo(body, n.square) > 1.5 and now - n.on < C.NOISE_WAY then return "far" end
    if not n.there then
        n.there = now
        T.People.halt(npc)
        -- Round, for it may be behind its back by now
        turn(npc, 2 * body:getX() - n.x, 2 * body:getY() - n.y)
    elseif now - n.there > C.TURN_MS / 2 then
        turn(npc, n.x, n.y)
    end
    if now - n.there < C.TURN_MS then return "looking round" end
    o.noise, o.x = nil, nil
    return nil
end

-- All is seen: the cupboards that are still worth it, and then it is over
local function finish(npc, o, now, why)
    local doing = T.Loot.step(npc, o, now, true, turn)
    if doing then return doing end
    over(npc, o, why)
    return nil
end

function STAGES.rooms(npc, o, now)
    local P, body = T.People, npc.body
    if within(o, building(body)) then o.came = o.came or body:getCurrentSquare() else o.exit = body:getCurrentSquare() or o.exit end
    local look = o.look
    if now >= (o.nextLook or 0) then
        o.nextLook = now + C.LOOK_MS / (P.hurry or 1)
        look = RemainNative.surveyLook(body)
        if not look then
            over(npc, o, "I have lost count of the rooms", true)
            return nil
        end
        o.look = look
        if look.done ~= "" then
            T.log(string.format("looked through: %s. %d rooms left", look.done, look.rooms), npc)
            -- A room is safe: what is in it? Who has the weapon raised sees to all the rooms first
            if o.loot and o.manner ~= "ready" then
                o.rummages = true
                if o.gate and not o.gate.at then o.gate, o.x = nil, nil end
            end
        end
    end
    local waits = not (o.noise and o.noise.on) and listens(npc, o, now)
    if waits then return waits end
    if look.left == 0 then
        local checks = checksNoise(npc, o, now)
        if checks then return checks end
        return finish(npc, o, now, "the house is clear")
    end
    if o.gate then
        local result = door(npc, o, o.gate, now)
        if result == "danger" then
            over(npc, o, "too many in there for me", true)
            return nil
        elseif result == "shut" then
            T.log("the door at " .. where(o.gate.near) .. " does not open", npc)
            RemainNative.surveyShut(body, o.gate.door)
            o.gate, o.x = nil, nil
        elseif result == "open" then
            o.gate, o.x = nil, nil
        else
            return result
        end
    end
    -- The corners first
    if look.place ~= o.room then o.room, o.turnAt, o.turned = look.place, nil, nil end
    if look.turn and not o.turned then
        if not o.turnAt then
            o.turnAt = now
            P.halt(npc)
        end
        if now - o.turnAt < C.TURN_MS then
            turn(npc, look.turn.x, look.turn.y)
            return "looking round"
        end
        o.turned = true         -- enough of that, on
    end
    o.turnAt = nil
    if o.rummages or o.search or npc.action and npc.action.loots then
        local doing = T.Loot.step(npc, o, now, o.allSeen, turn)
        if doing then return doing end
        o.rummages, o.x = nil, nil
    end
    if o.allSeen then return finish(npc, o, now, "I have seen what can be reached") end
    if o.x and look.goal then return "far" end
    if plan(npc, o) then return o.gate and door(npc, o, o.gate, now) or "far" end
    if not within(o, building(body)) and o.out < C.MOST_OUT then
        o.out, o.stage, o.x = o.out + 1, "approach", nil
        return "far"
    end
    o.allSeen = true
    return finish(npc, o, now, "I have seen what can be reached")
end

-- On its way in the house with the weapon raised: step by step, and not by the game's walk. What it does, or nil: as usual then
local function prowls(npc, o, now)
    if o.manner ~= "ready" or o.stage ~= "rooms" or o.search or not within(o, building(npc.body)) then return nil end
    local P, body, goal = T.People, npc.body, string.format("%d,%d,%d", o.x, o.y, o.z)
    if o.plain == goal then return nil end
    if P.busy(npc) then
        if not npc.action.location then return nil end
        P.halt(npc)
    end
    local way = RemainNative.creep(body, o.x, o.y, o.z)
    local c = o.creep
    if way == "on" then
        npc.guards, npc.action = true, nil
        if not c or c.goal ~= goal or P.distance(body, c.x, c.y) > 0.25 then
            if c and c.goal == goal then o.crept = (o.crept or 0) + P.distance(body, c.x, c.y) end
            o.creep = { goal = goal, x = body:getX(), y = body:getY(), at = now }
        elseif now - c.at > C.HELD_MS then
            T.note(npc, "I do not get on like this, the weapon down")
            way = "held"
        end
    end
    if way == "on" then return "going with the weapon raised" end
    o.plain, o.creep = goal, nil
    P.halt(npc)
    return nil
end

-- One thought. "far": on to order.x, y, z; what it is doing meanwhile; nil: it is over, there is another order
function C.step(npc, now)
    local P, body, o = T.People, npc.body, npc.order
    -- At a window, or round something: not now
    if P.inBlow(body) or npc.entry or npc.detour and npc.detour == npc.action and P.busy(npc) then return o.x and "far" or "thinking" end
    local doing = T.Wounds.step(npc, now)
    if doing then return doing end
    if npc.fetch then return T.Arms.rest(npc, now) or "thinking" end
    if now >= (o.healthAt or 0) then
        o.healthAt = now + 1000
        if T.Wounds.enough(npc) then
            over(npc, o, string.format("hurt too badly to go on, health %.0f", body:getBodyDamage():getOverallBodyHealth()), true)
            return nil
        end
    end
    local result = STAGES[o.stage](npc, o, now)
    if npc.order ~= o then return nil end
    local pace = o.stage == "approach" and (not o.x or P.distance(body, o.x, o.y) > C.NEAR) and o.pace
        or (o.manner == "sneak" or o.manner ~= "ready" and now - (o.heardAt or -C.SNEAK_MS) < C.SNEAK_MS) and "sneak" or "walk"
    if npc.pace ~= pace then P.setPace(npc, pace) end
    if result == "far" and o.x then
        local doing = prowls(npc, o, now)
        if doing then return doing end
    end
    return o.x and result or result ~= "far" and result or "thinking"
end

-- Is it somewhere in all that it has in mind? For Head.lua: on the run it takes the way it came in by
function C.exit(npc)
    local o = npc.order
    while o do
        if o.kind == "clear" then return within(o, building(npc.body)) and o.exit or nil end
        o = o.after or o.before
    end
    return nil
end

function C.describe(o)
    return string.format("%s%s", o.gate and "at a door" or o.stage, o.look and string.format(", %d rooms left", o.look.rooms) or "")
end
