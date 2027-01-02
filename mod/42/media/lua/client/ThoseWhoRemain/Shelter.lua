-- Hiding in a house. One that runs from zombies looks out for a front door it can reach before they do; it goes in, shuts the
-- door behind it, keeps away from doors and windows, gets its breath back and waits until nothing is to be heard or seen
-- of them for a while. It cannot see whether a shut door is locked: it finds out when it gets there, and remembers.
-- A shut door only wins time, they beat it down: as long as it hears them it has its gun in the hand. When they are in, Head.lua
-- decides again: fight or run. From those that run and are that near already nobody gets away: it stands and fights.
-- The order stays "flee"; its "shelter" says how far this has got: run, shut, listen, deep, hide.

require "ThoseWhoRemain/Journal"
require "ThoseWhoRemain/Arms"
require "ThoseWhoRemain/Wounds"
require "TimedActions/ISTimedActionQueue"
require "TimedActions/ISOpenCloseDoor"

local T = ThoseWhoRemain
local S = {
    LOOK_TILES = 18,
    AGAIN_MS = 1000,        -- on the run it looks out for a house so often
    SPRINT = 5,             -- tiles a second, with the start and the turns ...
    RUN = 3.3,              -- ... and out of breath
    THEIRS = { 4, 1.5, 1 },   -- how fast they come after it, by speed: rather too fast than too slow
    SHUT = 1,               -- s: to stop, turn round and shut the door
    OPEN = 0.6,             -- to open one that is shut ...
    UNSURE = 1.5,           -- ... and as it may be locked, an open one may be so many seconds further away
    HOUSE = 1,              -- more than two rooms: worth so many seconds
    ROOM = 2.5,             -- tiles: not past them
    LOCKED_MS = 600000,     -- a door it did not get in by is left alone for so long ...
    BREACHED_MS = 120000,   -- ... and a house they got into
    BESIDE = 1.8,           -- from here it reaches the door
    SHUTS = 4,              -- tries to shut it
    LISTEN_MS = 1200,       -- the game lets nobody through a door properly right after they have shut one (IsoPlayer.timeSinceCloseDoor)
    DEEP_TILES = 12,
    STUCK_MS = 2500,
    HEAR_TILES = 15,
    HEAR_MS = 500,
    LINGER_MS = 120000,     -- after a fight in a house it does not walk out to those it still hears, for no longer than this
    QUIET_MS = 30000,       -- nothing seen or heard for so long: they are gone. (They forget in 5 to 30 s)
}
T.Shelter = S

local WORDS = { run = "running for a house", shut = "shutting the door", listen = "shutting the door", deep = "looking for a place to hide", hide = "hiding" }

-- For the journal and the window; nil when it does not hide
function S.describe(npc)
    local s = npc.order.shelter
    return s and WORDS[s.stage]
end

local function distance(body, square) return T.People.distance(body, square:getX() + 0.5, square:getY() + 0.5) end

local function where(square) return string.format("%d,%d", square:getX(), square:getY()) end

local function building(body)
    local square = body:getCurrentSquare()
    return square and square:getBuilding() or nil
end

local function tired(npc) return npc.body:getMoodles():getMoodleLevel(MoodleType.ENDURANCE) end

-- How dangerous those are that it sees now in this house, the nearest, and whether one of them is after it; nil: nobody
local function within(t, house, now)
    local danger, first, after, fast
    for _, k in ipairs(t.list) do
        local square = k.at == now and k.z:getCurrentSquare()
        if square and square:getBuilding() == house then
            danger = (danger or 0) + T.Head.weight(k)
            if not first or k.gap < first.gap then first = k end
            after = after or k.me and not k.awayAt
            if k.stands and k.speed == 1 and (not fast or k.gap < fast) then fast = k.gap end
        end
    end
    return danger, first, after, fast
end

-- It has run from those in this house, and has only turned its back on them
local function haunted(t, house)
    for _, k in ipairs(t.list) do if k.house == house then return true end end
    return false
end

local function shunned(npc, d, now)
    if d.beaten and not d.open then return true end      -- there is one behind it, or before it
    local way, breached = npc.noWay and npc.noWay[where(d.outside)], npc.breached
    return way and now - way < S.LOCKED_MS or breached and breached.building == d.building and now - breached.at < S.BREACHED_MS
end

-- Seconds to get there, or nil when they would be there first or are in the way
local function reach(npc, d, t, now)
    local seconds = d.gap / (tired(npc) >= T.Head.TIRED and S.RUN or S.SPRINT) + (d.open and 0 or S.OPEN)
    local x, y = d.outside:getX() + 0.5, d.outside:getY() + 0.5
    for _, k in ipairs(t.list) do
        local dx, dy, speed = x - k.x, y - k.y, S.THEIRS[k.speed] or S.THEIRS[3]
        -- One it has not seen for a while has come nearer since
        if math.sqrt(dx * dx + dy * dy) / speed - (now - k.at) / 1000 < seconds + S.SHUT then return nil end
        if T.Head.passes(npc.body, x, y, k) < math.min(S.ROOM, k.gap - 0.5) then return nil end
    end
    return seconds
end

-- Slow ones are left behind with less trouble: a house is for when they run, or when it is getting out of breath
local function wanted(npc, t)
    return t.fast or tired(npc) >= 1
end

-- What to put into the order, or nil. quiet: it only asks itself whether there is one
function S.find(npc, now, t, quiet)
    local house, best, bestCost, gaping = building(npc.body), nil, nil, false
    if house then
        if haunted(t, house) then
            if not quiet then npc.breached = { building = house, at = now } end
            return nil
        end
        if within(t, house, now) or npc.breached and npc.breached.building == house and now - npc.breached.at < S.BREACHED_MS then return nil end
    elseif not wanted(npc, t) then
        return nil
    end
    for _, d in ipairs(RemainNative.doors(npc.body, S.LOOK_TILES)) do
        -- In a house already: only the door that stands open is of interest
        if (not house or d.building == house and d.open) and not shunned(npc, d, now) then
            local seconds = reach(npc, d, t, now)
            local cost = seconds and seconds + (d.open and 0 or S.UNSURE) - (d.rooms > 2 and S.HOUSE or 0)
            if cost and (not best or cost < bestCost) then best, bestCost = d, cost end
            gaping = gaping or not cost
        end
    end
    if house then
        if gaping and not best then return nil end     -- open, and they are there first: no place to hide
        if not quiet then T.log("I am in a house: I hide here" .. (best and ", and shut the door at " .. where(best.inside) or ""), npc) end
        return { stage = best and "shut" or "listen", building = house, door = best and best.door, inside = best and best.inside, tries = 0, at = now, quietAt = now }
    end
    if not best then return nil end
    if not quiet then T.log(string.format("a house: in there, by the %s door at %s, %.1f tiles away", best.open and "open" or "shut", where(best.outside), best.gap), npc) end
    return { stage = "run", building = best.building, door = best.door, inside = best.inside, outside = best.outside, tries = 0, quietAt = now }
end

-- It did not get in there
function S.failed(npc, now)
    local s = npc.order.shelter
    if s.outside then
        npc.noWay = npc.noWay or {}
        npc.noWay[where(s.outside)] = now
        T.log("no way in at " .. where(s.outside) .. (s.door and not s.door:IsOpen() and distance(npc.body, s.outside) < S.BESIDE and ", locked" or ""), npc)
    end
    npc.order.shelter = nil
end

local function gone(door) return door:getObjectIndex() == -1 end

-- It may have come in by another door than it meant to
local function behind(npc, s)
    local best, bestGap = nil, S.BESIDE + 1
    for _, d in ipairs(RemainNative.doors(npc.body, 4)) do
        local gap = distance(npc.body, d.inside)
        if d.open and d.building == s.building and gap < bestGap then best, bestGap = d, gap end
    end
    if best then s.door, s.inside = best.door, best.inside end
end

local STEPS = {}

function STEPS.shut(npc, s, now)
    local P, body = T.People, npc.body
    if not s.door or gone(s.door) or not s.door:IsOpen() then
        T.log("the door is " .. (s.door and not gone(s.door) and "shut" or "gone"), npc)
        s.stage, s.at = "listen", now
        P.halt(npc)
    elseif P.busy(npc) then
        return
    elseif s.tries >= S.SHUTS then
        T.log("WARN the door does not shut", npc)
        s.stage, s.at = "listen", now
    else
        s.tries = s.tries + 1
        if distance(body, s.inside) > S.BESIDE then P.walk(npc, s.inside) else P.act(npc, ISOpenCloseDoor:new(body, s.door)) end
    end
end

function STEPS.listen(npc, s, now)
    if now - s.at < S.LISTEN_MS then return end
    s.stage, s.places = "deep", RemainNative.hideouts(npc.body, S.DEEP_TILES)
    T.People.setPace(npc, "walk")
end

function STEPS.deep(npc, s, now)
    local P = T.People
    local arrived = s.place and distance(npc.body, s.place) < 1
    if not arrived and P.busy(npc) and not (npc.moved and now - npc.moved.at > S.STUCK_MS) then return end
    if not arrived and #s.places > 0 then
        P.halt(npc)
        s.place = table.remove(s.places, 1)
        npc.order.x, npc.order.y, npc.order.z = s.place:getX(), s.place:getY(), s.place:getZ()
        P.walk(npc, s.place)
        return
    end
    P.halt(npc)
    s.stage, s.places = "hide", nil
    npc.struckBy = nil          -- whoever hit it on the way here: it hides from them as well
    T.log(string.format("hidden at %.1f,%.1f, I wait until they are gone", npc.body:getX(), npc.body:getY()), npc)
end

function STEPS.hide(npc, s, now)
    if T.Wounds.step(npc, now) then return end
    T.Arms.rest(npc, now)
    if s.heard and not s.armed and T.Guns.armed(npc.body) then
        s.armed = true
        T.note(npc, "my gun is ready for them")
    end
    if now - s.quietAt > S.QUIET_MS then
        T.log("nothing to be heard of them any more", npc)
        T.People.calm(npc, now)
    end
end

-- A fight in a house is over, and there are more of them at the doors. After a breather it waits only for those it had better
-- not meet: one or two it goes out to
function S.lingers(npc, now, since)
    if now - since >= S.LINGER_MS or building(npc.body) == nil then return false end
    local heard = RemainNative.heard(npc.body, S.HEAR_TILES)
    return heard > 0 and (now == since or not T.Head.takes(npc, heard, now))
end

-- One thought of one that hides, or is on its way there. True: that was all; otherwise Head.run goes on
function S.step(npc, now, t)
    local P, o, body = T.People, npc.order, npc.body
    local s = o.shelter
    local home = building(body) == s.building
    if s.stage == "run" then
        if not home then return false end
        s.stage = "shut"
        P.halt(npc)
        behind(npc, s)
    end
    local danger, first, after, fast = within(t, s.building, now)
    -- Too many of them, but none has noticed it: it keeps still
    local still = home and danger and danger > t.courage and not after
    if still and not s.still then T.note(npc, string.format("%d of them in the house, they have not seen me: I keep still", #t.list)) end
    s.still = still
    if not home or danger and not still then
        npc.breached = { building = s.building, at = now }
        o.shelter, o.x = nil, nil
        P.halt(npc)
        T.log(home and "they are in the house" or "I am out of the house again", npc)
        -- Those left behind the door do not count now
        local dares = home and danger <= t.courage
        if dares or home and T.Head.close(npc, { fast = fast }) then
            T.Head.stand(npc, now, t, dares and "I can take these on" or "they have broken in and are too near", first)
            return true
        end
        return false
    end
    if now >= (s.hearAt or 0) then
        s.hearAt = now + S.HEAR_MS / (P.hurry or 1)
        local heard, sound = RemainNative.heard(body, S.HEAR_TILES), RemainNative.sound(body)
        local inside = sound and sound.inside or false
        if inside then heard = math.max(1, heard) end
        if inside and not s.intruder then T.log(string.format("one is in the house: %s, %.1f tiles away, I turn to it", sound.what, sound.gap), npc) end
        s.intruder = inside
        if sound and s.stage == "hide" and not P.busy(npc) then body:faceLocationF(sound.x, sound.y) end
        if heard > 0 then s.quietAt = now end
        if (heard > 0) ~= (s.heard or false) then
            s.heard = heard > 0
            T.note(npc, heard > 0 and string.format("I hear them, %d", heard) or "I do not hear them any more")
        end
    end
    for _, k in ipairs(t.list) do if k.at == now then s.quietAt = now end end
    STEPS[s.stage](npc, s, now)
    return true
end
