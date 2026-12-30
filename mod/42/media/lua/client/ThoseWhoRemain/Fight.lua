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
    KICK = 0.55,            -- one on the ground is kicked from this near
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

-- In the stance: where to step, and whether to strike
local function exchange(npc, o, now, gap)
    local body, foe = npc.body, o.foe
    local reach = reachOf(body)
    local striking = RemainNative.striking(body)
    local ready = not striking and body:getMeleeDelay() <= 0
    local ahead, side = 0, 0
    if o.struck then o.struck, o.reel = nil, now + ZombRand(F.REEL[1], F.REEL[2]) end
    if striking then
        o.pause = now + ZombRand(F.PAUSE[1], F.PAUSE[2])
        o.side = ZombRand(4) - 1
        if o.side > 1 then o.side = 0 end
        if gap > reach * 0.8 then ahead = 1 end
    elseif now < o.reel then
        ahead, side = -1, o.side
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
            if gap <= reach and ready and now >= o.reel then RemainNative.strike(body, false) end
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
