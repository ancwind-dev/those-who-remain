-- Fighting hand to hand, the way an experienced player does it: run up, raise the weapon a few steps away, close in, strike,
-- step back while the arms recover, round the foe a little, in again; out of breath: keep away for a while.
-- Against somebody who reaches further it does not wait outside but goes in close. With a gun in the hand: Guns.lua.
-- Every weapon has its own distance: too close for it and the game makes a shove of the blow, so it makes room first. And it
-- wears out: one that is nearly done is spared, and when it breaks the fight goes on with what is left in the hands.
-- A zombie on the ground is finished. A human is not: it steps back, waits until they are on their feet again, and then goes on.
-- Here it is decided a few times a second what to do. The stance itself, every step and the blow are carried out in Java
-- (Fight.java) by the game's rules: whom a blow hits, what it does and what it costs is the game's business.
-- Whether to fight at all is for the head (Head.lua): by order, when somebody has struck first, or when zombies come for it.

require "ThoseWhoRemain/Journal"
require "ThoseWhoRemain/Arms"
require "ThoseWhoRemain/Guns"
require "ThoseWhoRemain/Senses"
require "ThoseWhoRemain/Memory"

local T = ThoseWhoRemain
local F = {
    NEAR = 3,               -- tiles: from here on in the stance ...
    FAR = 4.2,              -- ... and beyond this running again
    RUNNER = 7,             -- one that comes running is awaited in the stance from here on, standing still ...
    RUNNER_FAR = 9,
    RUNNER_PAUSE = { 30, 180 }, -- ... and gets no more time than this between two blows
    COMES = 0.1,            -- tiles nearer since the last look: it comes ...
    COMES_MS = 700,         -- ... and is taken to do so for so long ...
    COMES_STILL = 2500,     -- ... and longer once the weapon is raised: it only looks round for a moment
    BESIDE = 0.5,           -- walk up to the head of one on the ground this near, weapon down ...
    ALONE_TILES = 4,        -- ... with nobody else on their feet this close
    REACH = 0.95,           -- strike from this part of the weapon's reach
    TIGHT = 0.12,           -- closer than the weapon's shortest range and this: no room for it (the game measures to the nearest limb)
    WINDOW = 0.15,          -- but between too close and too far there is always so much, for knives
    ROOM = 400,             -- ms to step back for that room; the foe comes along: then the shove it is
    LONG = 0.9,             -- shortest range of a weapon that is best used from afar, on one on the ground too: spears
    STOMP = 0.6,            -- the game stomps on one that lies nearer than this, else it is a shove
    CLOSER = 1500,          -- ms to get over the head of one on the ground, then its body, then whatever is there ...
    HURRY = 700,            -- ... with others close by
    CROWD = 2,              -- zombies on their feet, so close: the weapon, it is quicker
    CROWD_TILES = 3,
    FOOT = 50,              -- with nobody else close it is the foot in so many cases of a hundred, which spares the weapon ...
    FOOT_WORN = 80,         -- ... in so many when the weapon has less left than ...
    WORN = 0.4,             -- ... this part of what it can take
    LAST = 0.2,             -- less than this: it is kept for when it is needed. A single zombie is pushed over and stomped on
    CHANGE = 2,             -- after so many blows it is decided anew
    ACHE = 30,              -- so much pain in the arms takes two thirds off a blow with the weapon
    WASTED = 3,             -- blows in a row that took nothing off it: the other way then
    FALL = 5000,            -- ms, nobody falls for longer (seen: 1 to 4.5 s)
    PAUSE = { 150, 700 },   -- ms between the end of one blow and the wish for the next: nobody is a machine
    FLINCH = 200,           -- the foe has come within reach: no longer than this
    REEL = { 250, 600 },    -- ms after a blow has hit it: back, and no blow of its own; then it strikes back
    BACK = 0.3,             -- while waiting stay so far out of one's own reach, and out of a human foe's ...
    LOOSE = 0.8,            -- ... and no further
    SHORTER = 0.12,         -- a human foe reaches so much further, or has a gun: waiting out of reach only gives them free blows.
    RUSH = 1.5,             -- Run up to so close ...
    RUSH_FAR = 2.2,         -- ... again when they get away so far ...
    RUSH_PAUSE = { 30, 250 },   -- ... stay on them, and strike as soon as the arms can
    RUSH_REEL = { 80, 220 },
    BREATHLESS = 3,         -- the game's sign for being out of breath, from this level on ...
    REST = 7000,            -- ... keep away for so long ...
    REST_TILES = 1.5,
    FIGHT_ON = 12000,       -- ... and then fight for so long, however bad it is
    CORNERED = 500,         -- going back and getting nowhere for so long
    ELSEWHERE = 6,          -- tiles the foe must move for closed doors and windows to be tried again
    LETS = 800,             -- ms a human has after getting up before it strikes again ...
    LETS_ROOM = 0.9,        -- ... and so much further than both can reach it stays away until then
    CHASE_MS = 300,         -- the way to a running foe is looked for this often, at most
    LOST_MS = 3000,
    SWING = 900,            -- a zombie that gets no nearer for so long may run round it in circles: the game lets them turn only so fast
                            -- (26 s in 0.9.2, 1.1 tiles away). No waiting for its best distance then, but a blow ...
    LIMB = 0.15,            -- ... from so much further than the weapon's reach: the game measures to the head, and that leans forward
    STALL_TILES = 2.5,      -- the weapon raised, a foe on its feet this near ...
    STALL_SAME = 0.4,       -- ... and neither nearer nor further by so much, no blow ...
    STALL = 2500,           -- ... for so long: something is in between that is no wall. Round it ...
    ROUND_MS = 1500,        -- ... for so long, and then the other way
    READY = 5,              -- tiles: whom it awaits it awaits with the weapon raised, from so near on ...
    READY_MS = 600,         -- ... when that takes longer than this
    BOGGED = 1200,          -- ms: on its way to one on the ground and no step nearer: a bush, a fence. Then in the stance ...
    BOGGED_TILES = 0.15,
    ASIDE = 1500,           -- ... and when there is nothing to hit either, round it for so long ...
    ASIDES = 3,             -- ... and so often, before it gives it up
    BLINK = 1000,           -- ms: a zombie it is fighting is behind a corner for so long: no reason to lower the weapon
    LINE = 0.6,             -- tiles: one who stands this close to the line between the two is in the way
    HELD = 6000,            -- a blow that takes this long will never come
}
T.Fight = F

local function npcOf(body)
    for _, npc in ipairs(T.people) do
        if npc.body == body then return npc end
    end
    return nil
end

function F.nameOf(foe)
    local npc = npcOf(foe)
    return npc and npc.name or foe == getSpecificPlayer(0) and "the player" or instanceof(foe, "IsoZombie") and "a zombie" or "somebody"
end

local inHand, left = T.Arms.inHand, T.Arms.left

-- The nearest and the farthest a blow is of use, as the game counts it; bare hands: a shove
local function rangeOf(weapon)
    local far = (weapon and weapon:getMaxRange() or 1) * F.REACH
    return weapon and math.min(weapon:getMinRange() + F.TIGHT, far - F.WINDOW) or 0, far
end

-- The foe has the longer arm: the place to be is right in front of them
local function short(body, foe, bare)
    if instanceof(foe, "IsoZombie") then return false end
    if T.Guns.inHand(foe) then return true end
    local _, mine = rangeOf(not bare and inHand(body) or nil)
    local _, his = rangeOf(inHand(foe))
    return his - mine > F.SHORTER
end

local function between(range) return ZombRand(range[1], range[2]) end

local function outline(weapon)
    return weapon and string.format("%s %d/%d", weapon:getType(), weapon:getCondition(), weapon:getConditionMax()) or "nothing"
end

-- The game wears the weapon out and takes a broken one out of the hands, often leaving a handle or half of it there. What
-- there is to it is to notice: the distance to keep, the way to finish somebody, and the journal. Another weapon: Arms.lua
local function watchWeapon(npc, o)
    local weapon = inHand(npc.body) or T.Guns.inHand(npc.body)
    local worn = weapon and weapon:getCondition()
    if o.armed == nil then
        T.note(npc, "I fight with " .. outline(weapon))
    elseif weapon ~= (o.armed or nil) then
        -- The last one has broken, it has drawn another one, or somebody has taken it
        T.log((o.armed and "my " .. o.armedType .. (o.armed:isBroken() and " broke" or o.armed:getContainer() == npc.body:getInventory() and " is put away" or " is gone")
            or "my hands were empty") .. ", in hand now: " .. outline(weapon), npc)
        o.low = nil
    elseif weapon and worn < o.worn then
        T.note(npc, "my weapon wears out: " .. outline(weapon))
    end
    o.armed, o.armedType, o.worn = weapon or false, weapon and weapon:getType(), worn
end

-- Nearly done, and only one zombie to deal with: the hands and the foot will do
local function spares(npc, o, weapon)
    if not weapon or left(weapon) >= F.LAST or not instanceof(o.foe, "IsoZombie") then return false end
    if RemainNative.standing(npc.body, F.CROWD_TILES) >= F.CROWD or RemainNative.armPain(npc.body) > F.ACHE then return false end
    if not o.spares then
        o.spares = true
        T.note(npc, "my " .. outline(weapon) .. " is nearly done, I spare it")
    end
    return true
end

function F.order(foe)
    return { kind = "fight", foe = foe, name = F.nameOf(foe), reel = 0, pause = 0, rest = 0, on = 0, side = 0, hits = 0, blows = 0 }
end

-- On with another one: the weapon stays raised. new: the last one is dealt with, count from the beginning
function F.turn(npc, foe, new)
    local o = npc.order
    if new then o.since, o.hits, o.blows, o.shots, o.loud = nil, 0, 0, nil, nil end
    o.foe, o.name = foe, F.nameOf(foe)
    o.low, o.tight, o.fallAt, o.backAt, o.sightAt, o.trigger, o.waitAt = nil, nil, nil, nil, nil, nil, nil
    o.x, o.tried, o.nextLook, o.waitUntil = nil, nil, nil, nil
    o.let, o.letsUntil, o.stall, o.circles = nil, nil, nil, nil
    o.awaitsAt, o.still, o.upTo, o.through, o.clearAt = nil, nil, nil, nil, nil
    o.ready, o.up, o.bogged, o.noWay = nil, nil, nil, nil
    o.gapWas, o.comesAt, o.walked = nil, nil, nil
    if o.stance then RemainNative.stance(npc.body, foe) end
end

-- How it went, in words
function F.score(npc, o, now)
    return string.format("%d strikes, %d came through, %d hit, was hit %d times, %.0f s, health %.0f, in hand %s%s", RemainNative.strikes(npc.body) - (o.first or 0),
        RemainNative.landed(npc.body) - (o.landed or 0), o.hits, o.blows, (now - (o.since or now)) / 1000, npc.body:getBodyDamage():getOverallBodyHealth(), outline(inHand(npc.body) or T.Guns.inHand(npc.body)),
        (o.shots or 0) > 0 and string.format(", %d shots", o.shots) or "")
end

local function setStance(npc, o, on)
    if (o.stance or false) == on then return end
    o.stance, o.ready = on, nil
    RemainNative.stance(npc.body, on and o.foe or nil)
    T.note(npc, on and "weapon raised" or "weapon down")
end

-- Going back, but there is a wall
local function cornered(npc, o, now)
    local x, y, at = npc.body:getX(), npc.body:getY(), o.backAt
    if not at or T.People.distance(npc.body, at.x, at.y) > 0.15 then
        o.backAt = { x = x, y = y, since = now }
        return false
    end
    return now - at.since > F.CORNERED
end

-- The foot for one on the ground, not the weapon? A stomp wears out nothing and does not mind aching arms, but one has
-- to stand right over it and it takes more of them. Where neither is clearly better it is now this, now that
local function withFoot(npc, d, crowd)
    local body = npc.body
    local weapon = inHand(body)
    if not weapon then return true, "nothing in hand for it" end
    if d.only ~= nil then return d.only, "the other way does nothing" end
    if RemainNative.armPain(body) > F.ACHE then return true, "my arms ache" end
    if crowd then return false, "others are close" end
    if not body:getWornItem(ItemBodyLocation.SHOES) then return false, "I have no shoes on" end
    if left(weapon) < F.LAST then return true, "my weapon is nearly done" end
    if weapon:getMinRange() >= F.LONG and left(weapon) >= F.WORN then return false, "I reach it from here" end
    if d.choice == nil or d.blows - d.chosen >= F.CHANGE then
        d.choice, d.chosen = ZombRand(100) < (left(weapon) < F.WORN and F.FOOT_WORN or F.FOOT), d.blows
    end
    return d.choice, "nobody else is close"
end

-- A zombie on the ground: get over the head, where a blow counts three times, and strike with the foot or the weapon.
-- The blow meets what is in front, as a player's does. No way to its head: its body; not that either: whatever is there.
-- Returns the step ahead, and to the side
local function finish(npc, o, now, ready, walks)
    local body, foe = npc.body, o.foe
    local d = o.low
    if not d then
        d = { stage = 1, at = now, seen = now, blows = 0, wasted = 0, landed = RemainNative.landed(body), health = foe:getHealth() }
        o.low = d
    end
    local landed, health = RemainNative.landed(body), foe:getHealth()
    if landed > d.landed then
        d.blows = d.blows + landed - d.landed
        d.wasted = health < d.health and 0 or d.wasted + landed - d.landed
        if d.wasted >= F.WASTED then
            T.note(npc, d.wasted .. " blows in a row took nothing off it")
            d.only, d.wasted = not d.foot, 0
        end
    end
    d.landed, d.health = landed, health
    local crowd = RemainNative.standing(body, F.CROWD_TILES) >= F.CROWD
    local foot, why = withFoot(npc, d, crowd)
    if foot ~= d.foot then
        d.foot, d.stage, d.at = foot, 1, now
        T.note(npc, (foot and "finishing it with the foot: " or "finishing it with the weapon: ") .. why)
    end
    if now - d.seen > 300 then d.at = now end      -- the time of the blows themselves does not count
    d.seen = now
    RemainNative.hips(body, d.stage > 1)
    if walks then
        d.at = now
        return 0
    end
    local part = RemainNative.under(body, foot)
    local meets = part == "head" or d.stage > 1 and part == "body" or d.stage > 2
    if meets and foot then
        local gap = RemainNative.footGap(body)
        meets = gap >= 0 and gap < F.STOMP
    end
    if meets then
        d.at = now
        if ready then RemainNative.strike(body, foot) end
        return 0
    end
    if now - d.at > (crowd and F.HURRY or F.CLOSER) then
        T.note(npc, "no way to " .. (d.stage == 1 and "its head" or d.stage == 2 and "its body" or "it at all") .. ", in front of me: " .. (part == "" and "nothing" or part))
        d.stage, d.at = d.stage + 1, now
        if d.stage > 3 then
            -- With nothing in hand there is no other way than the foot
            if inHand(body) then d.only = not foot end
            d.stage, d.asides, d.aside, d.side = 1, (d.asides or 0) + 1, now + F.ASIDE, -(d.side or 1)
            if d.asides > F.ASIDES then o.noWay = true end
        end
    end
    return 1, now < (d.aside or 0) and d.side or 0
end

-- It falls and no blow gets at it: be over its head by the time it lies there, or keep away when others are close
local function awaitFall(npc, gap, reach, walks)
    if walks then return 0 end
    if RemainNative.standing(npc.body, F.CROWD_TILES) >= F.CROWD then return gap < reach + F.BACK and -1 or 0 end
    return RemainNative.under(npc.body, true) == "head" and 0 or 1
end

-- A zombie on the ground and nobody else around: nobody creeps up to it with the weapon raised. True: on the way there
local function walkUp(npc, o, now, posture)
    local body = npc.body
    if posture == "stands" or not instanceof(o.foe, "IsoZombie") then
        o.walked, o.up, o.bogged = nil, nil, nil
        return RemainNative.walkUp(body, 0)
    end
    -- It pushes against a bush for ever, for its head lies behind it (42 s in 0.9.5)
    if o.bogged then return RemainNative.walkUp(body, 0) end
    local alone = RemainNative.standing(body, F.ALONE_TILES) == 0
    local walks = RemainNative.walkUp(body, alone and F.BESIDE or 0)
    if walks and not o.walked then
        o.walked = true
        T.note(npc, "it is down and nobody else is close: weapon down, I walk up to it")
    end
    local up = o.up
    if not walks or not up or T.People.distance(body, up.x, up.y) > F.BOGGED_TILES or now - up.last > 500 then
        o.up = walks and { x = body:getX(), y = body:getY(), at = now, last = now } or nil
        return walks
    end
    up.last = now
    if now - up.at > F.BOGGED then
        o.bogged = true
        T.note(npc, "something is in the way: I do not get beside it and try from here")
        return RemainNative.walkUp(body, 0)
    end
    return walks
end

-- It runs at us, by what was seen of it since the last look
local function comes(o, now, gap, stands)
    if not stands or not RemainNative.runs(o.foe) then
        o.gapWas = nil
        return false
    end
    if o.gapWas and o.gapWas - gap > F.COMES then o.comesAt = now end
    o.gapWas = gap
    return o.comesAt ~= nil and now - o.comesAt < (o.stance and F.COMES_STILL or F.COMES_MS)
end

-- A human on the ground, or only just up again: they are let up
local function lets(npc, o, now, gap)
    if instanceof(o.foe, "IsoZombie") then return false end
    if RemainNative.posture(o.foe) ~= "stands" then
        o.letsUntil = now + F.LETS
        if not o.let and gap <= F.FAR * 2 then
            o.let = true
            T.log(o.name .. " is on the ground: I let them get up", npc)
            T.Will.say(npc, "Up")
        end
    end
    return now < (o.letsUntil or 0)
end

-- Meanwhile: out of reach, the weapon ready, nothing else
local function makeRoom(npc, o, now)
    local body = npc.body
    local _, mine = rangeOf(inHand(body))
    local _, his = rangeOf(inHand(o.foe))
    local room = math.max(mine, his, T.Guns.inHand(body) and T.Guns.KEEP or 0) + F.LETS_ROOM
    o.struck, o.hurt, o.low, o.tight, o.trigger, o.reel, o.stall = nil, nil, nil, nil, nil, 0, nil
    local ahead, side = T.People.distance(body, o.foe:getX(), o.foe:getY()) < room and -1 or 0, 0
    if ahead == 0 then o.backAt = nil elseif cornered(npc, o, now) then ahead, side = 0, o.side ~= 0 and o.side or 1 end
    RemainNative.step(body, ahead, side)
end

-- Somebody who looks on stands between the two: another NPC, or the player
local function inLine(body, foe)
    local x, y = foe:getX(), foe:getY()
    local function there(other)
        return other ~= body and other ~= foe and not other:isDead() and math.floor(other:getZ()) == math.floor(body:getZ())
            and T.People.distance(other, x, y) < T.People.distance(body, x, y)
            and T.Head.passes(body, x, y, { x = other:getX(), y = other:getY() }) < F.LINE
    end
    for _, other in ipairs(T.people) do if there(other.body) then return other.name end end
    local player = getSpecificPlayer(0)
    return player and there(player) and "the player" or nil
end

-- A blow that began and never ends: as long as it lasts there is no other
local function letGo(npc, o, now)
    local body = npc.body
    local strikes = RemainNative.strikes(body)
    if not RemainNative.striking(body) or o.heldBlow ~= strikes then
        o.heldBlow, o.heldAt = strikes, now
    elseif now - o.heldAt > F.HELD then
        T.log("WARN my blow does not end: I let go of it. State " .. tostring(body:getCurrentStateName()), npc)
        body:setAttackStarted(false)
        body:setPerformingAttackAnimation(false)
        o.heldAt = now
    end
end

-- Face to face, and nothing comes of it: to which side to go round, 1 or -1, or 0
local function stalled(npc, o, now, gap, stands)
    local body, s = npc.body, o.stall
    local strikes, striking = RemainNative.strikes(body), RemainNative.striking(body)
    if s and stands and s.strikes == strikes and now < s.round then return s.side end
    -- Somebody thrown to the ground or reeling strikes at nobody, and that is not strange
    if not s or not stands or T.Arms.helpless(npc) or now < o.rest or gap > F.STALL_TILES or s.strikes ~= strikes or math.abs(s.gap - gap) > F.STALL_SAME then
        o.stall = { strikes = strikes, gap = gap, at = now, round = 0, side = s and s.side or ZombRand(2) * 2 - 1 }
        return 0
    end
    if now - s.at < F.STALL then return 0 end
    if not s.told then
        s.told = true
        local who = inLine(body, o.foe)
        T.log(string.format("%s: I go round. %.2f tiles, striking %s, attack %s, its animation %s, arms %.1f, recoil %.1f, state %s", who and who .. " stands between us" or "ODD I do not get at it, and nobody is in the way",
            gap, tostring(striking), tostring(body:isAttackStarted()), tostring(body:isPerformingAttackAnimation()), body:getMeleeDelay(), body:getRecoilDelay(), tostring(body:getCurrentStateName())), npc)
    end
    s.side, s.round = -s.side, now + F.ROUND_MS
    s.at = s.round
    return s.side
end

-- In the stance: where to step, and whether to strike. room: it wants to draw another weapon, so the foe is to be got off
local function exchange(npc, o, now, gap, room, coming)
    local body, foe = npc.body, o.foe
    local weapon = inHand(body)
    local bare = not weapon or room or spares(npc, o, weapon)
    local near, reach = rangeOf(not bare and weapon or nil)
    -- Waiting for the next blow one stays out of the reach of both weapons
    local guard = reach
    if not instanceof(foe, "IsoZombie") then
        local _, his = rangeOf(inHand(foe))
        guard = math.max(guard, his)
    end
    local rush = not room and short(body, foe, bare)
    if rush and not o.rushes then T.note(npc, o.name .. " reaches further than I do: I go in close") end
    o.rushes = rush
    local striking = RemainNative.striking(body)
    local ready = not striking and body:getMeleeDelay() <= 0
    local ahead, side = 0, 0
    local posture = RemainNative.posture(foe)
    if posture ~= "falls" then o.fallAt = nil else o.fallAt = o.fallAt or now end
    if posture == "falls" and now - o.fallAt > F.FALL then posture = "stands" end
    if posture == "stands" then o.low = nil end
    local runs = posture == "stands" and RemainNative.runs(foe)
    local walks = walkUp(npc, o, now, posture)
    if gap >= near then o.tight = nil end
    if o.struck then o.struck, o.reel, o.hurt = nil, now + between(rush and F.RUSH_REEL or F.REEL), true end
    if o.hurt and not striking then o.hurt, o.pause = nil, now end
    if striking then
        -- Hit during the blow: anger, not another pause on top of the reeling
        o.pause = o.hurt and now or now + between(rush and F.RUSH_PAUSE or runs and F.RUNNER_PAUSE or F.PAUSE)
        o.side = ZombRand(4) - 1
        if o.side > 1 then o.side = 0 end
        if posture == "stands" then ahead = gap > math.max((near + reach) / 2, reach * 0.8) and 1 or gap < near and -1 or 0 end
    elseif now < o.reel then
        ahead, side = rush and (gap > reach and 1 or 0) or -1, o.side
    elseif posture == "lies" then
        ahead, side = finish(npc, o, now, ready, walks)
        side = side or 0
    elseif posture == "falls" then
        ahead = awaitFall(npc, gap, reach, walks)
    elseif room then
        if ready and gap <= reach then RemainNative.strike(body, true) else ahead = -1 end
    elseif now < o.rest then
        if gap < guard + F.REST_TILES then ahead = -1 end
    elseif now < o.pause or not ready then
        if rush then ahead = gap > reach and 1 or gap < near and -1 or 0
        elseif gap < guard + F.BACK then ahead = -1 elseif gap > guard + F.LOOSE then ahead = 1 end
        side = o.side
        if gap <= reach then o.pause = math.min(o.pause, now + F.FLINCH) end
    -- One that runs is upon it again before there is any room: off with it at once
    elseif gap < near and not runs and now - (o.tight or now) < F.ROOM then
        o.tight = o.tight or now
        ahead = -1
    elseif gap <= reach then
        RemainNative.strike(body, bare)
    else
        ahead = coming and 0 or 1
        -- The blow begins before it is here, or it will be too close for the weapon by then
        if instanceof(foe, "IsoZombie") then
            local s, longest = o.stall, reach / F.REACH + F.LIMB
            if s and now - s.at > F.SWING and gap <= longest then
                ahead = 0
                RemainNative.meet(body, bare, longest)
                if not o.circles then
                    o.circles = true
                    T.note(npc, string.format("it gets no nearer than %.2f tiles: I strike from here", gap))
                end
            else
                RemainNative.meet(body, bare, reach)
            end
        end
    end
    if ahead == -1 then
        if cornered(npc, o, now) then
            ahead, side = 0, o.side ~= 0 and o.side or 1
            if posture == "stands" and gap <= reach and ready and now >= o.reel then RemainNative.strike(body, bare) end
        end
    else
        o.backAt = nil
    end
    letGo(npc, o, now)
    local round = stalled(npc, o, now, gap, posture == "stands")
    if round ~= 0 then ahead, side = 0, round end
    RemainNative.step(body, ahead, side)
end

local function breath(npc, o, now)
    if now < o.on or npc.body:getMoodles():getMoodleLevel(MoodleType.ENDURANCE) < F.BREATHLESS then return end
    o.rest = now + F.REST
    o.on = o.rest + F.FIGHT_ON
    T.note(npc, "out of breath: keeping away for " .. F.REST / 1000 .. " s")
end

-- In self-defence nobody runs up to those that are too many for it: they come by themselves. "near", "over", or nil: on to it
-- (Head.lua says when). raises: with the weapon raised when they are near; not to aim a gun at a wall
local function await(npc, o, now, gap, stands, halt, raises)
    local waits, why = T.Head.awaits(npc, now, gap, stands)
    if not waits or waits == "over" then
        setStance(npc, o, false)
        if not waits then return nil end
        T.log(why .. ". " .. F.score(npc, o, now), npc)
        return "over"
    end
    if T.People.busy(npc) then halt(npc) end
    raises = raises and not npc.loading and gap <= F.READY and now - (o.awaitsAt or now) > F.READY_MS
    if raises then
        if not o.stance then
            setStance(npc, o, true)
            o.ready = true
        end
        RemainNative.step(npc.body, 0, 0)
    else
        setStance(npc, o, false)
        if not npc.loading then npc.body:faceThisObject(o.foe) end
    end
    return "near"
end

-- "over", "near" (all is done for now), "search" (it does not see them and looks around), "fetch": there is a weapon to be picked up first (Arms.fetch), or "far": the way
-- to order.x, order.y, order.z is to be walked.
-- halt stops the feet and lowers the weapon
function F.step(npc, now, halt)
    local body, o = npc.body, npc.order
    local foe = o.foe
    if not o.since then o.since, o.first, o.landed, o.seen = now, RemainNative.strikes(body), RemainNative.landed(body), now end
    watchWeapon(npc, o)
    if foe:isDead() then
        T.log("won: " .. o.name .. " is dead. " .. F.score(npc, o, now), npc)
        T.Memory.forget(npc, foe)
        if not instanceof(foe, "IsoZombie") then T.Remains.won(npc, foe) end
        return "over"
    end
    local there = foe:getCurrentSquare()
    if there then o.seen = now end
    if now - o.seen > F.LOST_MS then
        T.log(o.name .. " is gone. " .. F.score(npc, o, now), npc)
        return "over"
    end
    if there and not T.Senses.knows(npc, foe) then
        setStance(npc, o, false)
        o.trigger, o.sightAt, o.waitAt, o.awaitsAt = nil, nil, nil, nil
        local result = T.Senses.search(npc, o, now, halt)
        if result == "far" and npc.pace ~= "run" then T.People.setPace(npc, "run") end
        return result == "near" and "search" or result
    end
    o.newsAt, o.searchAt = nil, nil
    if not there or foe:getVehicle() and not o.stance then
        halt(npc)
        return "near"
    end
    if o.wary and T.Head.over(npc, now, T.People.distance(body, foe:getX(), foe:getY())) then
        T.log(o.name .. " is no longer after me. " .. F.score(npc, o, now), npc)
        return "over"
    end
    breath(npc, o, now)
    local gap, stands = T.People.distance(body, foe:getX(), foe:getY()), RemainNative.posture(foe) == "stands"
    local arms = T.Arms.draw(npc, now, gap, stands)
    local gun = T.Guns.inHand(body)
    local let = lets(npc, o, now, gap)
    if arms == "drawing" then
        -- Backwards, if anything, and the eyes on the foe
        if o.stance then RemainNative.step(body, stands and gap < F.NEAR and -1 or 0, 0) end
        return "near"
    end
    if not arms and T.Arms.fetches(npc, now, gap, stands) then
        setStance(npc, o, false)
        return "fetch"
    end
    if let and RemainNative.clearWay(body, foe) and (o.stance or gap <= F.NEAR) then
        if not o.stance then
            halt(npc)
            npc.entry, npc.detour, npc.fails = nil, nil, 0
            setStance(npc, o, true)
        end
        makeRoom(npc, o, now)
        return "near"
    end
    if not arms and stands and gun and T.Guns.good(npc, gun, now) then
        if T.Guns.step(npc, o, gun, now, gap, setStance, halt, cornered) then return "near" end
        setStance(npc, o, false)
        local waits = o.wary and await(npc, o, now, gap, stands, halt)
        if waits then return waits end
        local pace = o.upTo == foe and "walk" or "run"
        if npc.pace ~= pace then T.People.setPace(npc, pace) end
        return "far"
    end
    if o.noWay then
        setStance(npc, o, false)
        T.Head.ignore(npc, foe, now)
        T.log("I do not get at it where it lies, and leave it. " .. F.score(npc, o, now), npc)
        return "over"
    end
    local rush = stands and short(body, foe)
    local coming = comes(o, now, gap, stands)
    local most = coming and (o.stance and F.RUNNER_FAR or F.RUNNER) or now < o.rest and F.FAR * 2 or o.stance and not o.ready and (rush and F.RUSH_FAR or F.FAR) or rush and F.RUSH or F.NEAR
    local clear = gap <= most and RemainNative.clearWay(body, foe)
    if clear then o.clearAt = now end
    if clear or gap <= most and o.stance and o.wary and now - (o.clearAt or 0) < F.BLINK then
        if not o.stance then
            halt(npc)
            npc.entry, npc.detour, npc.fails = nil, nil, 0
            setStance(npc, o, true)
        end
        o.ready = nil
        exchange(npc, o, now, gap, arms == "soon", coming)
        return "near"
    end
    local waits = o.wary and await(npc, o, now, gap, stands, halt, true)
    if waits then return waits end
    setStance(npc, o, false)
    local pace = (now < o.rest or o.upTo == foe) and "walk" or "run"
    if npc.pace ~= pace then T.People.setPace(npc, pace) end
    return "far"
end

-- Where the foe is now, or was when it last saw or heard them. "moved": another goal for the same way; "elsewhere": all that was tried before counts no more
function F.follow(npc, now)
    local o = npc.order
    if now < (o.nextLook or 0) then return nil end
    local sees, trace = T.Senses.knows(npc, o.foe)
    if not sees and trace and T.Senses.same(npc, o, trace) then
        o.goalAt = trace.at
        return nil
    end
    local there
    if sees then there = o.foe:getCurrentSquare() elseif trace then there = getCell():getGridSquare(math.floor(trace.x), math.floor(trace.y), trace.z) end
    if not there then return nil end
    there = T.People.standable(there) or there
    local x, y, z = there:getX(), there:getY(), there:getZ()
    if o.x == x and o.y == y and o.z == z then
        o.goalAt = trace and trace.at
        return nil
    end
    -- Busy with a window or on the way round something: go on with that unless the foe is elsewhere by now
    local tried = o.tried
    local elsewhere = not tried or tried.room ~= there:getRoom() or tried.z ~= z or math.abs(tried.x - x) + math.abs(tried.y - y) > F.ELSEWHERE
    if (npc.entry or npc.detour) and not elsewhere then return nil end
    o.x, o.y, o.z, o.nextLook, o.goalAt = x, y, z, now + F.CHASE_MS, trace and trace.at
    if not elsewhere then return "moved" end
    o.tried = { x = x, y = y, z = z, room = there:getRoom() }
    return "elsewhere"
end

----- blows, whoever deals them -----

Events.OnWeaponHitCharacter.Add(function(from, to, weapon, damage)
    if not T.running or #T.people == 0 then return end
    local by, hurt = npcOf(from), npcOf(to)
    if not by and not hurt then return end
    local how = string.format("%s, force %.2f", weapon and weapon:getType() or "?", tonumber(damage) or 0)
    if by then
        if by.order.kind == "fight" then by.order.hits = by.order.hits + 1 end
        T.note(by, "hit " .. F.nameOf(to) .. ": " .. how)
    end
    if hurt then
        if from and from ~= to and not to:isDead() then
            T.Senses.told(hurt, from)
            T.Memory.fought(hurt, from, "grudge")
        end
        if hurt.order.kind == "fight" then
            hurt.order.blows = hurt.order.blows + 1
            hurt.order.struck = true
            -- By a human while it has a zombie to deal with: that one next
            local o = hurt.order
            if from and from ~= to and from ~= o.foe and instanceof(o.foe, "IsoZombie") and not instanceof(from, "IsoZombie")
                    and not (o.before and o.before.foe == from) then
                o.before = { kind = "fight", foe = from, before = o.before }
            end
        elseif from and from ~= to and not to:isDead() then
            hurt.struckBy = from        -- strikes back at its next thought
        end
        T.log("was hit by " .. (from and F.nameOf(from) or "nobody") .. ": " .. how, hurt)
    end
end)

-- One of ours strikes at another one who stands by: that is enough, it need not hit
Events.OnWeaponSwing.Add(function(from)
    if not T.running or #T.people == 0 then return end
    local by = npcOf(from)
    if not by or by.order.kind ~= "fight" then return end
    local at = npcOf(by.order.foe)
    if at and at.order.kind ~= "fight" and not at.body:isDead() then at.struckBy = from end
end)
