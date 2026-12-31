-- Fighting hand to hand, the way an experienced player does it: run up, raise the weapon a few steps away, close in, strike,
-- step back while the arms recover, round the foe a little, in again; out of breath: keep away for a while.
-- Here it is decided a few times a second what to do. The stance itself, every step and the blow are carried out in Java
-- (Fight.java) by the game's rules: whom a blow hits, what it does and what it costs is the game's business.
-- Whether to fight at all is for the head (step 3 of the roadmap): so far by order, or when somebody has struck first.

require "ThoseWhoRemain/Journal"

local T = ThoseWhoRemain
local F = {
    NEAR = 3,               -- tiles: from here on in the stance ...
    FAR = 4.2,              -- ... and beyond this running again
    REACH = 0.95,           -- strike from this part of the weapon's reach
    KICK = 0.55,            -- a human on the ground is kicked from this near
    STOMP = 0.6,            -- the game stomps on one that lies nearer than this, else it is a shove
    CLOSER = 1500,          -- ms to get over the head of a zombie on the ground, then its body, then whatever is there ...
    HURRY = 700,            -- ... with others close by
    CROWD = 2,              -- zombies on their feet, so close: the weapon, it is quicker
    CROWD_TILES = 3,
    FOOT = 50,              -- with nobody else close it is the foot in so many cases of a hundred, which spares the weapon ...
    FOOT_WORN = 80,         -- ... in so many when the weapon has less left than ...
    WORN = 0.4,             -- ... this part of what it can take
    CHANGE = 2,             -- after so many blows it is decided anew
    ACHE = 30,              -- so much pain in the arms takes two thirds off a blow with the weapon
    WASTED = 3,             -- blows in a row that took nothing off it: the other way then
    FALL = 5000,            -- ms, nobody falls for longer (seen: 1 to 4.5 s)
    PAUSE = { 150, 700 },   -- ms between the end of one blow and the wish for the next: nobody is a machine
    FLINCH = 200,           -- the foe has come within reach: no longer than this
    REEL = { 250, 600 },    -- ms after a blow has hit it: back, and no blow of its own; then it strikes back
    BACK = 0.3,             -- while waiting stay so far out of one's own reach ...
    LOOSE = 0.8,            -- ... and no further
    BREATHLESS = 3,         -- the game's sign for being out of breath, from this level on ...
    REST = 7000,            -- ... keep away for so long ...
    REST_TILES = 1.5,
    FIGHT_ON = 12000,       -- ... and then fight for so long, however bad it is
    CORNERED = 500,         -- going back and getting nowhere for so long
    ELSEWHERE = 6,          -- tiles the foe must move for closed doors and windows to be tried again
    CHASE_MS = 300,         -- the way to a running foe is looked for this often, at most
    LOST_MS = 3000,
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

local function inHand(body)
    local item = body:getPrimaryHandItem()
    return item and instanceof(item, "HandWeapon") and item or nil
end

-- The same reach the game counts with; bare hands and guns: a shove
local function reachOf(body)
    local weapon = inHand(body)
    return (weapon and not weapon:isRanged() and weapon:getMaxRange() or 1) * F.REACH
end

function F.order(foe)
    return { kind = "fight", foe = foe, name = F.nameOf(foe), reel = 0, pause = 0, rest = 0, on = 0, side = 0, hits = 0, blows = 0 }
end

-- How it went, in words
function F.score(npc, o, now)
    return string.format("%d strikes, %d came through, %d hit, was hit %d times, %.0f s, health %.0f, in hand %s", RemainNative.strikes(npc.body) - (o.first or 0),
        RemainNative.landed(npc.body) - (o.landed or 0), o.hits, o.blows, (now - (o.since or now)) / 1000, npc.body:getBodyDamage():getOverallBodyHealth(), inHand(npc.body) and inHand(npc.body):getType() or "nothing")
end

local function setStance(npc, o, on)
    if (o.stance or false) == on then return end
    o.stance = on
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

-- The foot for a zombie on the ground, not the weapon? A stomp wears out nothing and does not mind aching arms, but one has
-- to stand right over it and it takes more of them. Where neither is clearly better it is now this, now that
local function withFoot(npc, d, crowd)
    local body = npc.body
    local weapon = inHand(body)
    if not weapon or weapon:isRanged() or weapon:isBroken() then return true, "nothing in hand for it" end
    if d.only ~= nil then return d.only, "the other way does nothing" end
    if RemainNative.armPain(body) > F.ACHE then return true, "my arms ache" end
    if crowd then return false, "others are close" end
    if not body:getWornItem(ItemBodyLocation.SHOES) then return false, "I have no shoes on" end
    if d.choice == nil or d.blows - d.chosen >= F.CHANGE then
        local worn = weapon:getCondition() < F.WORN * weapon:getConditionMax()
        d.choice, d.chosen = ZombRand(100) < (worn and F.FOOT_WORN or F.FOOT), d.blows
    end
    return d.choice, "nobody else is close"
end

-- A zombie on the ground: get over its head, where a blow counts three times, and strike with the foot or the weapon.
-- The blow meets what is in front, as a player's does. No way to its head: its body; not that either: whatever is there.
-- Returns the step ahead
local function finish(npc, o, now, ready)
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
        if d.stage > 3 then d.only, d.stage = not foot, 1 end
    end
    return 1
end

-- It falls and no blow gets at it: be over its head by the time it lies there, or keep away when others are close
local function awaitFall(npc, gap, reach)
    if RemainNative.standing(npc.body, F.CROWD_TILES) >= F.CROWD then return gap < reach + F.BACK and -1 or 0 end
    return RemainNative.under(npc.body, true) == "head" and 0 or 1
end

-- In the stance: where to step, and whether to strike
local function exchange(npc, o, now, gap)
    local body, foe = npc.body, o.foe
    local reach = reachOf(body)
    local striking = RemainNative.striking(body)
    local ready = not striking and body:getMeleeDelay() <= 0
    local ahead, side = 0, 0
    local posture = RemainNative.posture(foe)
    if posture ~= "falls" then o.fallAt = nil else o.fallAt = o.fallAt or now end
    if posture == "falls" and now - o.fallAt > F.FALL then posture = "stands" end
    if posture == "stands" then o.low = nil end
    if o.struck then o.struck, o.reel, o.hurt = nil, now + ZombRand(F.REEL[1], F.REEL[2]), true end
    if o.hurt and not striking then o.hurt, o.pause = nil, now end
    if striking then
        -- Hit during the blow: anger, not another pause on top of the reeling
        o.pause = o.hurt and now or now + ZombRand(F.PAUSE[1], F.PAUSE[2])
        o.side = ZombRand(4) - 1
        if o.side > 1 then o.side = 0 end
        -- A human may step back out of a blow: it is not followed until the weapon has come down
        if posture == "stands" and gap > reach * 0.8 and instanceof(foe, "IsoZombie") then ahead = 1 end
    elseif now < o.reel then
        ahead, side = -1, o.side
    elseif posture == "lies" then
        ahead = finish(npc, o, now, ready)
    elseif posture == "falls" then
        ahead = awaitFall(npc, gap, reach)
    elseif foe:isOnFloor() then
        if gap > F.KICK then ahead = 1 elseif ready then RemainNative.strike(body, true) end
    elseif now < o.rest then
        if gap < reach + F.REST_TILES then ahead = -1 end
    elseif now < o.pause or not ready then
        if gap < reach + F.BACK then ahead = -1 elseif gap > reach + F.LOOSE then ahead = 1 end
        side = o.side
        if gap <= reach then o.pause = math.min(o.pause, now + F.FLINCH) end
    elseif gap <= reach then
        RemainNative.strike(body, false)
    else
        ahead = 1
    end
    if ahead == -1 then
        if cornered(npc, o, now) then
            ahead, side = 0, o.side ~= 0 and o.side or 1
            if posture == "stands" and gap <= reach and ready and now >= o.reel then RemainNative.strike(body, false) end
        end
    else
        o.backAt = nil
    end
    RemainNative.step(body, ahead, side)
end

local function breath(npc, o, now)
    if now < o.on or npc.body:getMoodles():getMoodleLevel(MoodleType.ENDURANCE) < F.BREATHLESS then return end
    o.rest = now + F.REST
    o.on = o.rest + F.FIGHT_ON
    T.note(npc, "out of breath: keeping away for " .. F.REST / 1000 .. " s")
end

-- "over", "near" (all is done for now) or "far": the way to order.x, order.y, order.z is to be walked.
-- halt stops the feet and lowers the weapon
function F.step(npc, now, halt)
    local body, o = npc.body, npc.order
    local foe = o.foe
    if not o.since then o.since, o.first, o.landed, o.seen = now, RemainNative.strikes(body), RemainNative.landed(body), now end
    if foe:isDead() then
        T.log("won: " .. o.name .. " is dead. " .. F.score(npc, o, now), npc)
        return "over"
    end
    local there = foe:getCurrentSquare()
    if there then o.seen = now end
    if now - o.seen > F.LOST_MS then
        T.log(o.name .. " is gone. " .. F.score(npc, o, now), npc)
        return "over"
    end
    if not there or foe:getVehicle() and not o.stance then
        halt(npc)
        return "near"
    end
    breath(npc, o, now)
    local gap = T.People.distance(body, foe:getX(), foe:getY())
    local most = now < o.rest and F.FAR * 2 or o.stance and F.FAR or F.NEAR
    if gap <= most and RemainNative.clearWay(body, foe) then
        if not o.stance then
            halt(npc)
            npc.entry, npc.detour, npc.fails = nil, nil, 0
            setStance(npc, o, true)
        end
        exchange(npc, o, now, gap)
        return "near"
    end
    setStance(npc, o, false)
    local pace = now < o.rest and "walk" or "run"
    if npc.pace ~= pace then T.People.setPace(npc, pace) end
    return "far"
end

-- Where the foe is now. "moved": another goal for the same way; "elsewhere": all that was tried before counts no more
function F.follow(npc, now)
    local o = npc.order
    local there = o.foe:getCurrentSquare()
    if not there or now < (o.nextLook or 0) then return nil end
    there = T.People.standable(there) or there
    local x, y, z = there:getX(), there:getY(), there:getZ()
    if o.x == x and o.y == y and o.z == z then return nil end
    -- Busy with a window or on the way round something: go on with that unless the foe is elsewhere by now
    local tried = o.tried
    local elsewhere = not tried or tried.room ~= there:getRoom() or tried.z ~= z or math.abs(tried.x - x) + math.abs(tried.y - y) > F.ELSEWHERE
    if (npc.entry or npc.detour) and not elsewhere then return nil end
    o.x, o.y, o.z, o.nextLook = x, y, z, now + F.CHASE_MS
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
        if from ~= to then RemainNative.flinch(to) end
        if hurt.order.kind == "fight" then
            hurt.order.blows = hurt.order.blows + 1
            hurt.order.struck = true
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
