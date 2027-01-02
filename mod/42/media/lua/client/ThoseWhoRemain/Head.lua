-- The head, its first part: zombies. An NPC knows only those it sees or hears itself (RemainNative.noticed) and remembers
-- them for a few seconds. From those that are after it, how fast they are and how near, it reckons how dangerous things are;
-- from its weapon, skill, wounds, breath, nature and the rules of this world how much it dares to take on. Then it lets them
-- come and fights the most dangerous one first, or it gets away before they are here, and goes on afterwards with what it
-- was doing. Where there is a house it hides in it: Shelter.lua. It is wrong at times, as people are: it does not know what is behind the corner.
-- Zombies that are not after it are left alone, but not those in the same house: it strikes before they notice it. How to fight and how to walk: Fight.lua, People.lua.

require "ThoseWhoRemain/Journal"
require "ThoseWhoRemain/Arms"
require "ThoseWhoRemain/Guns"
require "ThoseWhoRemain/Shelter"
require "ThoseWhoRemain/Senses"

local T = ThoseWhoRemain
local H = {
    LOOK_MS = 300,
    LOOK_TILES = 16,
    MEMORY = 5000,          -- ms: no longer than this it reckons with one it does not see or hear any more ...
    MEMORY_RUN = 10000,     -- ... and on the run for so long: it cannot look back, but knows that they do not give up
    CHASE = { 3.5, 1.2, 0.7 },  -- tiles a second they are taken to come after it meanwhile, by speed
    WANTS = 3000,           -- ... or has seen turning away
    INTRUDER = 6,           -- tiles: one in the same house counts from here on, whomever it is after
    -- How dangerous one is, by the speed the game gives it: 1 runs, 2 fast, 3 slow
    WEIGHT = { 1.6, 1, 0.7 },
    LYING = 0.3,            -- on the ground, or crawling
    FAR = 8,                -- further away than this it counts for half ...
    FAR_FAST = 14,          -- ... one that runs is here in no time
    COMPANY = 0.35,         -- others around that are not after it yet: so much of what they would count for ...
    COMPANY_TILES = 10,     -- ... up to so far away
    ROUND_ME = 3,           -- more of them on their feet and near than this get round it: for each one more ...
    SURROUNDS = 0.1,        -- ... all of them count for so much more
    GRIP = 1.5,             -- tiles: near enough to take hold of it. For each one more than one ...
    GRIPS = 0.25,           -- ... so much more
    BLEEDS = 0.12,          -- for each wound that bleeds, up to three, they count for so much more
    RUNNERS_MS = 120000,    -- it has seen one run: for so long it takes those it only hears for the same
    -- How much it dares
    BARE = 1.1,             -- with nothing in its hands: one that walks
    ARMED = 2.6,            -- three that walk, or one that runs
    SKILL = 0.25,           -- for each level with this weapon
    ROUND = 0.25,           -- for each round in the gun, up to ...
    ROUNDS = 10,            -- ... so many ...
    HASTE = 0.35,           -- ... and only this part of it against those that run: there is time for a few shots
    BREATH = { 0.95, 0.75, 0.5, 0.3 },      -- the game's levels of being out of breath
    LEAST = 0.3,            -- wounds take away no more than down to this part
    NERVE = { 80, 120 },    -- of a hundred: by nature one dares more than another
    TOUGH = 0.85,           -- zombies stronger, or tougher, than normal; the other way round it is so much more:
    WEAK = 1.15,
    HARMLESS = 1.3,         -- a bite does not kill in this world
    -- When to begin
    MEET = 5,               -- tiles: a slow one is awaited from here on, weapon ready ...
    MEET_FAST = 10,         -- ... one that runs
    PASSING = 3.5,          -- on its way somewhere it does not stop for them before this ...
    PASSING_FAST = 8,
    CLOSER = 2.5,           -- in a fight with a human: so close the zombie comes first
    LETS_COME = 6000,       -- ms: one that gets no nearer for so long cannot, or does not want to ...
    IGNORE = 10000,         -- ... and is left alone for so long
    IGNORE_LYING = 60000,   -- on the ground, and no way to get at it: for so long, or until it is up
    GOES_UP = 1500,         -- ms: slow ones that get no nearer for so long: up to them, if that is easy ...
    GOES_UP_INSIDE = 400,   -- ... and in a house no longer than this in all: nobody who clears it stands and waits in a doorway
    EASY = 1.5,             -- easy: it dares to take on so many times as much
    THROUGH = 30000,        -- one that beats its way through to it is awaited for so long ...
    THROUGH_BUSY = 1500,    -- ... but not by somebody who has something to do
    STILL = 2500,           -- on its way to one, and standing before a window or a wall for so long: not this way
    -- On guard
    LISTEN_MS = 1200,       -- it turns to what it hears no more often than this ...
    LOOKS = { 3000, 8000 }, -- ... and otherwise looks somewhere else after so long
    BEHIND = 5,             -- one that beats on what is between them can wait: as if it were so many tiles further away
    STICK = 1,              -- tiles nearer another one must be to change over to it ...
    TURN_MS = 1500,         -- ... and no more often than this
    -- Getting away
    OUTRUN = 4,             -- they run no faster than we do, but nearer than this they are here before it has turned round ...
    OUTRUN_TIRED = 9,       -- ... and somebody out of breath does not get away from them at all
    TIRED = 2,              -- the game's level for that
    REFUGE = { 16, 11, 7 }, -- so far away, the farther the better
    ROOM = 2.5,             -- keep so far from them on the way
    EXIT = 12,              -- the way it came into the house by is worth so many tiles more
    SPRINT = 6,             -- slow ones this near: as fast as it can ...
    SPRINT_FAST = 9,        -- ... and those that run. Further off it runs: as fast as they are, and it saves breath
    SPRINT_ON = 3,          -- once it sprints it does so for so many tiles more
    CAUGHT = 1.4,           -- so near ...
    CAUGHT_MS = 1200,       -- ... for so long: running does not help
    STAND_MS = 8000,        -- then it fights for so long before it thinks of running again
    STUCK_MS = 2000,
    CHANGE_MS = 800,        -- another goal no more often than this
    MOST_FAILS = 4,
    CALM_MS = 10000,        -- nobody after it any more: so long until it goes back to what it was doing
    RETREATS = 2,           -- gone back so often and driven away again ...
    RETREATS_MS = 240000,   -- ... within this time: not once more
}
T.Head = H

local NOBODY = { list = {}, danger = 0, courage = 0 }

-- The self-test wants to decide itself, but for the steps about the head
local function off(npc) return npc.test and not npc.wits end

local function asleep(npc) return off(npc) or npc.dead end

local function distance(body, x, y) return T.People.distance(body, x, y) end

----- what it knows -----

local function entry(npc, zombie)
    for _, k in ipairs(npc.known or {}) do
        if k.z == zombie then return k end
    end
    return nil
end

local function notice(npc, now)
    local known, memory = {}, npc.order.kind == "flee" and H.MEMORY_RUN or H.MEMORY
    for _, k in ipairs(npc.known or {}) do
        if now - k.at <= memory and not k.z:isDead() then table.insert(known, k)
        elseif k.me then npc.lastSeen = { x = k.x, y = k.y } end
    end
    npc.known = known
    for _, seen in ipairs(RemainNative.noticed(npc.body, H.LOOK_TILES)) do
        local k = entry(npc, seen.z)
        if not k then
            k = { z = seen.z }
            table.insert(known, k)
        end
        k.at, k.x, k.y, k.speed, k.stands, k.thumps = now, seen.z:getX(), seen.z:getY(), seen.speed, seen.stands, seen.thumps
        k.inside = seen.inside and seen.stands and seen.gap < H.INTRUDER
        local square = seen.z:getCurrentSquare()
        k.house = square and square:getBuilding()
        if seen.speed == 1 then npc.runnersAt = now end
        if seen.me then k.me, k.awayAt = true, nil else k.awayAt = k.awayAt or now end
    end
end

-- Those it runs from now, together with those it ran from just before
function H.counts(npc, r)
    r.from = r.from or {}
    for _, k in ipairs(npc.threat and npc.threat.list or {}) do
        if k.stands then r.from[k.z] = H.weight(k) end
    end
end

-- After it. One that has turned away may look round again at once; one it does not see it takes to be coming still
local function wants(k, now)
    if k.inside and now - k.at < H.WANTS then return true end
    return k.me and not (k.awayAt and now - k.awayAt > H.WANTS)
end

----- how bad it is -----

-- Its nature, the same after a load: out of its number
function H.nerve(npc)
    if not npc.nerve then
        local sum = 0
        for i = 1, #npc.id do sum = sum + npc.id:byte(i) * i end
        npc.nerve = (H.NERVE[1] + sum % (H.NERVE[2] - H.NERVE[1] + 1)) / 100
    end
    return npc.nerve
end

-- 1: worse than normal, 3: better; anything else, random too, is normal
local function lore(name)
    local option = getSandboxOptions():getOptionByName("ZombieLore." .. name)
    return option and option:getValue() or 0
end

local function world()
    local factor = 1
    for _, name in ipairs({ "Strength", "Toughness" }) do
        local value = lore(name)
        factor = factor * (value == 1 and H.TOUGH or value == 3 and H.WEAK or 1)
    end
    return lore("Transmission") == 4 and factor * H.HARMLESS or factor
end
H.world = world

-- Also: how much of it is for blows, without the gun. fast: they run
function H.courage(npc, fast)
    local body = npc.body
    local weapon = T.Arms.inHand(body) or T.Arms.carried(body)[1]
    local dares = weapon and H.ARMED + H.SKILL * math.max(0, body:getWeaponLevel(weapon)) or H.BARE
    local gun, shots = T.Guns.inHand(body) or T.Guns.carried(body)[1], 0
    if gun then shots = H.ROUND * math.min(H.ROUNDS, T.Guns.rounds(gun)) * (fast and H.HASTE or 1) end
    local health = math.max(H.LEAST, math.min(1, body:getBodyDamage():getOverallBodyHealth() * 1.25 / 100))
    local breath = H.BREATH[body:getMoodles():getMoodleLevel(MoodleType.ENDURANCE)] or 1
    local state = health * breath * H.nerve(npc) * world()
    return (dares + shots) * state, dares * state
end

-- How dangerous one is by itself
function H.weight(k)
    return k.stands and (H.WEIGHT[k.speed] or H.WEIGHT[3]) or H.LYING
end

-- It did not get at this one, or it did not come: no more of it for a while. Until it is close, or nothing is in between any more
local function ignores(npc, k, now)
    if now >= (k.ignored or 0) then return false end
    return not k.stands or not ((k.noWay or k.gap < H.CLOSER) and RemainNative.clearWay(npc.body, k.z))
end

-- Those after it, all together
local function judge(npc, now)
    local t, near, grips = { list = {}, danger = 0, courage = 0, blows = 0 }, 0, 0
    for _, k in ipairs(npc.known) do
        k.gap = distance(npc.body, k.x, k.y)
        if npc.order.kind == "flee" and k.at < now then k.gap = math.max(1, k.gap - (H.CHASE[k.speed] or H.CHASE[3]) * (now - k.at) / 1000) end
        if wants(k, now) and not ignores(npc, k, now) then
            t.danger = t.danger + H.weight(k) * (k.gap > (k.speed == 1 and H.FAR_FAST or H.FAR) and 0.5 or 1)
            table.insert(t.list, k)
            if k.stands and k.gap <= H.FAR then near = near + 1 end
            k.behind = k.thumps and now - k.at < H.WANTS and not RemainNative.clearWay(npc.body, k.z)
            if k.stands and not k.behind and (not t.near or k.gap < t.near.gap) then t.near = k end
            if k.stands and not k.behind and k.gap <= H.GRIP then grips = grips + 1 end
            if k.stands and not k.behind and k.speed == 1 and (not t.fast or k.gap < t.fast) then t.fast = k.gap end
        end
    end
    if #t.list > 0 then
        -- In 0.11.0 one stood between three of them, was bitten, and fought on until it was half dead
        t.danger = t.danger * (1 + H.SURROUNDS * math.max(0, near - H.ROUND_ME)) * (1 + H.GRIPS * math.max(0, grips - 1)) * (1 + H.BLEEDS * math.min(3, T.Wounds.bleeding(npc)))
        for _, k in ipairs(npc.known) do
            if k.at == now and k.stands and not wants(k, now) and k.gap < H.COMPANY_TILES then
                t.danger = t.danger + (H.WEIGHT[k.speed] or H.WEIGHT[3]) * H.COMPANY
            end
        end
        t.courage, t.blows = H.courage(npc, t.fast ~= nil)
    end
    npc.threat = t
    return t
end

local function outline(t)
    return string.format("%d after me, danger %.1f, I dare %.1f", #t.list, t.danger, t.courage)
end

-- For the journal
function H.describe(npc)
    local t = npc.threat
    return t and #t.list > 0 and outline(t) or "calm"
end

----- fight -----

-- The lower the sooner: near ones, those that run, and last those on the ground
local function urgency(k)
    return k.gap - (k.speed == 1 and 1 or 0) + (k.stands and 0 or 2.5) + (k.behind and H.BEHIND or 0)
end

-- Only one it knows of at this moment
local function worst(t, now)
    local best
    for _, k in ipairs(t.list) do
        if k.at == now and (not best or urgency(k) < urgency(best)) then best = k end
    end
    return best
end

local function meets(k, passing)
    if k.speed == 1 then return k.gap <= (passing and H.PASSING_FAST or H.MEET_FAST) end
    return k.gap <= (passing and H.PASSING or H.MEET)
end

local function defend(npc, k, t)
    T.note(npc, "I defend myself: " .. outline(t))
    return T.People.fight(npc, k.z, "self-defence")
end

local function consider(npc, now, t)
    local o, best = npc.order, worst(t, now)
    if not best then return end
    if o.kind ~= "fight" then
        if meets(best, o.kind == "go") then defend(npc, best, t)
        elseif o.kind == "hold" and not T.People.busy(npc) and not npc.loading then npc.body:faceThisObject(best.z) end
        return
    end
    if o.foe == best.z or o.foe:isDead() then return end
    local gap = distance(npc.body, o.foe:getX(), o.foe:getY())
    if not instanceof(o.foe, "IsoZombie") then
        if best.gap < H.CLOSER and best.gap < gap + 0.5 then defend(npc, best, t) end
        return
    end
    if now < (o.turnAt or 0) then return end
    local stands = RemainNative.posture(o.foe) == "stands"
    local present = entry(npc, o.foe)
    if urgency(best) + H.STICK > urgency({ gap = gap, stands = stands, speed = present and present.speed, behind = present and present.behind }) then return end
    if not o.wary then return defend(npc, best, t) end
    o.turnAt = now + H.TURN_MS
    T.Fight.turn(npc, best.z)
    T.note(npc, string.format("another one is more urgent, %.1f tiles away", best.gap))
end

-- On its way to one, and nothing comes of it: it stands before a shut window, say
local function held(npc, o, now, clear)
    local body, s = npc.body, o.still
    if clear or npc.entry or (npc.bodyState or ""):find("^climb") or not s or now - s.last > 1000 or distance(body, s.x, s.y) > 0.3 then
        o.still = { x = body:getX(), y = body:getY(), at = now, last = now }
        return false
    end
    s.last = now
    return now - s.at > H.STILL
end

-- Slow ones only, and it dares to take on so many times as much
local function easy(npc, times)
    local t = npc.threat or NOBODY
    return not t.fast and t.danger * times <= t.courage
end

-- Of those it has run from: so many are left that it does not go back to them; nil: it dares to
function H.outnumbered(npc)
    local danger, n, fast = 0, 0, false
    for zombie, weight in pairs(npc.retreat and npc.retreat.from or {}) do
        if not zombie:isDead() and zombie:getCurrentSquare() then
            danger, n, fast = danger + weight, n + 1, fast or weight == H.WEIGHT[1]
        end
    end
    danger = danger * (1 + H.SURROUNDS * math.max(0, n - H.ROUND_ME))
    return danger > H.courage(npc, fast) and n or nil
end

-- So many it only hears: would it take them on without much trouble?
function H.takes(npc, heard, now)
    local fast = npc.runnersAt ~= nil and now - npc.runnersAt < H.RUNNERS_MS
    return heard * (fast and H.WEIGHT[1] or H.WEIGHT[3]) * H.EASY <= H.courage(npc, fast)
end

-- Why it goes up to this one by itself, or nil
local function goesUp(npc, o, k, now, clear)
    -- Busy beating on something, and nothing in between: it will not come, now is the time
    if k.thumps and clear then return "it is busy beating on something: up to it" end
    -- In the same house and it has not noticed yet: no waiting for that
    if k.inside and (not k.me or k.awayAt) then return "it has not noticed me: up to it" end
    -- Slow ones, not too many. To stand in a doorway until they are here at last is no caution
    local inside = k.inside or o.before and o.before.kind == "clear"
    if k.speed == 1 or k.behind or not easy(npc, H.EASY) or not (clear or inside) or k.awayAt and not inside then return nil end
    if RemainNative.strikes(npc.body) > (o.first or 0) then return "it does not come back: after it" end
    if inside and now - o.awaitsAt > H.GOES_UP_INSIDE or now - o.waitAt > H.GOES_UP then return "it takes its time, and I can take it on: up to it" end
    return nil
end

-- One it awaits. True: let it come; "over": it does not want to or cannot; nil: up to it and make an end of it
function H.awaits(npc, now, gap, stands)
    local o = npc.order
    local k = entry(npc, o.foe)
    if not stands then return nil end
    o.awaitsAt = o.awaitsAt or now
    if not o.waitAt or gap < o.waitGap - 0.5 then o.waitAt, o.waitGap = now, gap end
    local clear, most = RemainNative.clearWay(npc.body, o.foe), H.LETS_COME
    if k and now - k.at < H.WANTS then
        local busy = o.before and (o.before.kind == "clear" or o.before.kind == "go")
        -- Once on its way it goes on, unless more of them come than it dares to take on
        local why = o.upTo == o.foe and easy(npc, 1) and (k.inside or not k.awayAt) and "" or goesUp(npc, o, k, now, clear)
        if why then
            if o.upTo ~= o.foe then
                o.upTo = o.foe
                T.note(npc, why)
            end
            if not held(npc, o, now, clear) then return nil end
            k.ignored, k.noWay = now + H.IGNORE, true
            return "over", "I do not get at it from here"
        end
        if k.thumps and not clear then
            most = busy and H.THROUGH_BUSY or H.THROUGH
            if o.through ~= o.foe then
                o.through = o.foe
                T.note(npc, "it beats its way through to me: " .. (busy and "I do not wait for that" or "I wait for it here"))
            end
        end
    end
    if now - o.waitAt <= most then return true end
    if k then k.ignored, k.noWay = now + H.IGNORE, not clear end
    return "over", "it does not come any nearer"
end

-- It did not get at it: no more of it for a while
function H.ignore(npc, foe, now)
    local k = entry(npc, foe)
    if k then k.ignored, k.noWay = now + H.IGNORE_LYING, true end
end

-- In self-defence: has it lost interest, or got lost?
function H.over(npc, now, gap)
    local k = entry(npc, npc.order.foe)
    return gap > 2 and (not k or not wants(k, now))
end

----- or get away -----

-- One that runs is too near to get away from. Also: has it no breath left
function H.close(npc, t)
    local tired = npc.body:getMoodles():getMoodleLevel(MoodleType.ENDURANCE) >= H.TIRED
    return t.fast ~= nil and t.fast < (tired and H.OUTRUN_TIRED or H.OUTRUN), tired
end

local function scared(npc, now, t)
    if t.danger <= t.courage or now < (npc.standUntil or 0) then return false end
    local close, tired = H.close(npc, t)
    -- Too near to run far, but there may be a door nearer still
    if close and not T.Shelter.find(npc, now, t, true) then
        npc.standUntil, npc.standsFor = now + H.STAND_MS, "too near"
        T.log((tired and "too many of them, and I have no breath left to run: " or "too many of them, and too close to run: ") .. outline(t), npc)
        return false
    end
    return true
end

-- How close the straight way from here to there passes by it
function H.passes(body, x, y, k)
    local fx, fy = body:getX(), body:getY()
    local dx, dy = x - fx, y - fy
    local along = ((k.x - fx) * dx + (k.y - fy) * dy) / math.max(0.01, dx * dx + dy * dy)
    along = math.max(0, math.min(1, along))
    local px, py = fx + dx * along - k.x, fy + dy * along - k.y
    return math.sqrt(px * px + py * py)
end

-- The best place around to run to: far from all of them, and not past them
local function refuge(npc)
    local body, o = npc.body, npc.order
    local here, z = body:getCurrentSquare(), math.floor(body:getZ())
    local best, bestScore
    if not here then return nil end
    local function consider(square, more)
        if not square or not square:isFree(false) then return end
        local x, y = square:getX() + 0.5, square:getY() + 0.5
        local score, least = more, 100
        for _, k in ipairs(npc.known) do
            local dx, dy = x - k.x, y - k.y
            least = math.min(least, math.sqrt(dx * dx + dy * dy))
            score = score - 6 * math.max(0, H.ROOM - H.passes(body, x, y, k))
        end
        for _, bad in ipairs(o.bad) do
            if math.abs(bad.x - x) + math.abs(bad.y - y) < 5 then score = score - 20 end
        end
        score = score + least
        if not best or score > bestScore then best, bestScore = square, score end
    end
    for i = 0, 15 do
        local angle = i * math.pi / 8
        for _, tiles in ipairs(H.REFUGE) do
            local square = getCell():getGridSquare(math.floor(body:getX() + math.cos(angle) * tiles), math.floor(body:getY() + math.sin(angle) * tiles), z)
            consider(square, square and square:getRoom() == here:getRoom() and 0 or -3)
        end
    end
    -- In a house it has gone into by itself it knows the way out
    consider(T.Clear.exit(npc), H.EXIT)
    return best
end

local function spoiled(npc, o)
    local mine = distance(npc.body, o.x + 0.5, o.y + 0.5)
    for _, k in ipairs(npc.known) do
        local dx, dy = o.x + 0.5 - k.x, o.y + 0.5 - k.y
        if math.sqrt(dx * dx + dy * dy) < math.min(mine, 4) then return true end
    end
    return false
end

local function stand(npc, now, t, why, first)
    npc.order.shelter = nil
    npc.standUntil, npc.standsFor = now + H.STAND_MS, nil
    T.log("no more running, " .. why .. ": " .. outline(t), npc)
    local k = first or t.near or t.list[1]
    if not T.People.fight(npc, k.z, "self-defence") then T.People.calm(npc, now) end
end

H.stand = stand

-- Got away: is there anybody coming after it?
function H.lookBack(npc)
    local last = npc.lastSeen
    if last then npc.body:faceLocationF(last.x, last.y) end
end

-- One thought on the run. The way itself: People.lua
function H.run(npc, now)
    local P, body, o, t = T.People, npc.body, npc.order, npc.threat or NOBODY
    if P.inBlow(body) then return end
    if o.shelter and T.Shelter.step(npc, now, t) then return end
    if #t.list == 0 then return P.calm(npc, now) end
    if t.near and distance(body, t.near.z:getX(), t.near.z:getY()) < H.CAUGHT then
        o.caughtAt = o.caughtAt or now
        if now - o.caughtAt > H.CAUGHT_MS then return stand(npc, now, t, "they are upon me") end
    else
        o.caughtAt = nil
    end
    local busy = P.busy(npc)
    -- At a door it is not there before it is inside
    local there = o.x and not o.shelter and distance(body, o.x + 0.5, o.y + 0.5) < 1.5
    if o.x and not there and (npc.action and not busy or busy and npc.moved and now - npc.moved.at > H.STUCK_MS) then
        table.insert(o.bad, { x = o.x + 0.5, y = o.y + 0.5 })
        T.note(npc, string.format("no getting away to %d,%d", o.x, o.y))
        P.halt(npc)
        if o.shelter then T.Shelter.failed(npc, now) end
        o.x, busy = nil, false
        if #o.bad >= H.MOST_FAILS then return stand(npc, now, t, "I do not get away") end
    end
    local late = o.x and now >= (o.changeAt or 0) and spoiled(npc, o)
    if late and o.shelter then
        T.note(npc, "they are at the door before me")
        o.shelter, o.x = nil, nil
    end
    if not o.shelter and now >= (o.houseAt or 0) then
        o.houseAt = now + T.Shelter.AGAIN_MS
        o.shelter = T.Shelter.find(npc, now, t)
        if o.shelter then
            local s = o.shelter.inside
            o.changeAt, busy = now + H.CHANGE_MS, false
            if s then o.x, o.y, o.z = s:getX(), s:getY(), s:getZ() end
            if o.shelter.stage ~= "run" then return P.halt(npc) end
        end
    end
    if not o.shelter and (not o.x or there or late) then
        local square = refuge(npc)
        if not square then return stand(npc, now, t, "there is nowhere to go") end
        o.x, o.y, o.z, o.changeAt = square:getX(), square:getY(), square:getZ(), now + H.CHANGE_MS
        busy = false
        T.note(npc, string.format("away from here, to %d,%d", o.x, o.y))
    end
    local more = npc.pace == "sprint" and H.SPRINT_ON or 0
    local pace = (t.fast and t.fast < H.SPRINT_FAST + more or t.near and t.near.gap < H.SPRINT + more) and "sprint" or "run"
    if npc.pace ~= pace then P.setPace(npc, pace) end
    if not busy then
        local square = getCell():getGridSquare(o.x, o.y, o.z)
        if square then P.walk(npc, square) else o.x = nil end
    end
end

----- on guard -----

-- Nobody after it, nothing to do: it turns to what it hears, keeps an eye on people (Senses.lua) and looks around from time
-- to time. With somebody to watch it only glances at a sound that is new
local function guard(npc, now)
    local body = npc.body
    if T.People.busy(npc) or npc.loading then return end
    local watches = T.Senses.watched(npc, now)
    if now >= (npc.listenAt or 0) then
        npc.listenAt = now + H.LISTEN_MS
        local sound = RemainNative.sound(body)
        if sound and not (watches and npc.hears) then
            if not npc.hears then T.note(npc, string.format("I hear %s, %.1f tiles away, and look there", sound.what, sound.gap)) end
            npc.hears = true
            npc.looksAt = now + ZombRand(H.LOOKS[1], H.LOOKS[2])
            body:faceLocationF(sound.x, sound.y)
            npc.turnAt = now + H.LISTEN_MS
            return
        end
        if not sound then npc.hears = nil end
    end
    if watches then return T.Senses.attend(npc, now, watches) end
    if now < (npc.looksAt or 0) then return end
    local there = npc.looksAt and RemainNative.lookout(body)
    npc.looksAt = now + ZombRand(H.LOOKS[1], H.LOOKS[2])
    if there then body:faceLocationF(there.x, there.y) end
end

----- thinking -----

-- A few times a second: may give a new order
function H.step(npc, now)
    if asleep(npc) or now < (npc.nextMind or 0) then return end
    npc.nextMind = now + H.LOOK_MS / (T.People.hurry or 1)
    notice(npc, now)
    local t = judge(npc, now)
    if #t.list == 0 and npc.order.kind == "hold" and not T.People.inBlow(npc.body) then return guard(npc, now) end
    if #t.list == 0 or npc.order.kind == "flee" or T.People.inBlow(npc.body) then return end
    if scared(npc, now, t) then return T.People.flee(npc, now, outline(t)) end
    consider(npc, now, t)
end

-- A fight is over: is there another one to be dealt with first? True: there is a new order
function H.next(npc, now)
    if asleep(npc) then return false end
    notice(npc, now)
    local t = judge(npc, now)
    if #t.list == 0 then return false end
    -- They were too near to run from: now that one is dead that may be different
    if npc.standsFor then npc.standUntil, npc.standsFor = nil, nil end
    if scared(npc, now, t) then
        T.People.flee(npc, now, outline(t))
        return true
    end
    local best = worst(t, now)
    if not best or not meets(best) then return false end
    if npc.order.wary then
        T.log(string.format("the next one, %.1f tiles away: %s", best.gap, outline(t)), npc)
        T.Fight.turn(npc, best.z, true)
        return true
    end
    return defend(npc, best, t)
end
