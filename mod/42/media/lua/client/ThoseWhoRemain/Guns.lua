-- Fighting with a gun: when it is worth the noise, from where to shoot, when to pull the trigger, loading and clearing it.
-- The shot is the game's: it takes the round, makes the noise that calls the zombies, jams the gun and reckons whether it
-- hits, by the same rules as for a player (Shot.java, ISReloadWeaponAction). Loading, too, is done with the game's own
-- actions: they go by the character and not by the number of the player, and other mods change them for everybody at once.
-- All rounds are carried in the pockets, not in the bag: to get them out of there the game goes through the player's windows.

require "ThoseWhoRemain/Journal"
require "TimedActions/ISTimedActionQueue"
require "TimedActions/ISReloadWeaponAction"
require "TimedActions/ISRackFirearm"

local T = ThoseWhoRemain
local G = {
    SURE = 60,              -- so many of a hundred: shoot at once ...
    FAIR = 25,              -- ... from here on when the aim gets no better ...
    CLOSE = 3.5,            -- ... or the foe is this close
    STEADY = 0.15,          -- the aim is as good as it gets: so much of the gun's aiming time is left
    FIRST = { 200, 600 },   -- ms from raising the gun to the first shot, at least ...
    NEXT = { 100, 450 },    -- ... and between two, on top of what the gun takes
    PATIENCE = 2500,        -- ms without a shot worth it: closer
    BEYOND = 2,             -- tiles further than the sights are good for: shoot from there
    MOST = 0.9,             -- of the gun's range, no further
    AGAIN = 1.25,           -- once the gun is raised, so many times as far before it runs after the foe
    HIDDEN = 600,           -- ms out of sight before that
    KEEP = 3,               -- tiles: back off from one who is closer
    PUSH = 0.9,             -- nothing to shoot with and the foe so close: push it away
    NO_TIME = 2.5,          -- an empty gun and the foe this close: another weapon, if there is one
    TIME = 6,               -- draw an empty gun, or go back to it, only with the foe this far away ...
    DRAW = 3.5,             -- ... a loaded one from here on
    AWAY_MS = 4000,         -- having changed to another weapon: not back at once unless there is time
    CHANGE = 12,            -- the gun is in the hand and one that runs is this close: no time for anything else
    CROWD = 3,              -- zombies are not worth the noise unless there are so many on their feet ...
    CROWD_TILES = 8,
    HEALTH = 50,            -- ... or it is as weak as this, or has nothing else
    CHECK_MS = 1000,
    LONGEST = 25000,        -- ms for loading, longer is a mistake somewhere
    TRIES = 6,              -- begun so often and never got anywhere: ...
    LATER_MS = 10000,       -- ... leave the gun alone for so long
    TOP_UP = 0.6,           -- with nobody around: load it when no more than this is left in it
}
T.Guns = G

local function rand(range) return ZombRand(range[1], range[2]) end

local function fit(item)
    return item ~= nil and instanceof(item, "HandWeapon") and item:isRanged() and item:isAimedFirearm() and not item:isBroken()
end

function G.inHand(body)
    local item = body:getPrimaryHandItem()
    return fit(item) and item or nil
end

function G.carried(body)
    local all, list = body:getInventory():getAllEvalRecurse(fit), {}
    for i = 0, all:size() - 1 do table.insert(list, all:get(i)) end
    return list
end

-- Rounds in the gun, the one in the chamber as well
function G.rounds(gun)
    return gun:getCurrentAmmoCount() + (gun:haveChamber() and gun:isRoundChambered() and 1 or 0)
end

-- Rounds loading would bring now
function G.spare(body, gun)
    local ammo = gun:getAmmoType()
    if not ammo then return 0 end
    local loose = body:getInventory():getItemCountRecurse(ammo:getItemKey())
    if not gun:getMagazineType() then return loose end
    local best = gun:getBestMagazine(body)
    local inside = best and best:getCurrentAmmoCount() or 0
    if inside > 0 then return inside > gun:getCurrentAmmoCount() and inside or 0 end
    return (best or gun:isContainsClip()) and loose or 0
end

local function canShoot(body, gun) return ISReloadWeaponAction.canShoot(body, gun) end

local function useful(body, gun) return canShoot(body, gun) or G.rounds(gun) >= gun:getAmmoPerShoot() or G.spare(body, gun) > 0 end

-- Can the gun in its hand still be of use?
function G.good(npc, gun, now)
    return now >= (npc.gunOff or 0) and useful(npc.body, gun)
end

-- Holds a gun that is no mere club
function G.armed(body)
    local gun = G.inHand(body)
    return gun ~= nil and useful(body, gun)
end

-- The one to use: what is in the hand, or the hardest hitting of the others
local function best(npc, now)
    if now < (npc.gunOff or 0) then return nil end
    local body = npc.body
    local hand, kept = G.inHand(body), npc.guns
    if hand and useful(body, hand) then return hand end
    if not kept or now >= kept.at or kept.gun and kept.gun:getContainer() == nil then
        kept = { at = now + G.CHECK_MS }
        for _, gun in ipairs(G.carried(body)) do
            if useful(body, gun) and (not kept.gun or gun:getMaxDamage() > kept.gun:getMaxDamage()) then kept.gun = gun end
        end
        npc.guns = kept
    end
    return kept.gun
end

-- Every shot is heard far away. Once decided it stays with it for this fight
local function worthIt(npc, o, gun, held, gap)
    if o.loud then return true end
    local body, why, t = npc.body, nil, npc.threat
    if not instanceof(o.foe, "IsoZombie") then why = "a human"
    elseif #T.Arms.carried(body) == 0 then why = "nothing else to fight with"
    elseif t and #t.list > 1 and t.danger > t.blows then why = "too many of them for blows"
    elseif held and gap < G.CHANGE and G.rounds(gun) > 0 and RemainNative.runs(o.foe) then why = "no time to change weapons"
    elseif RemainNative.standing(body, G.CROWD_TILES) >= G.CROWD then why = "too many of them"
    elseif body:getBodyDamage():getOverallBodyHealth() < G.HEALTH then why = "I am too weak to go near" end
    if not why then return false end
    o.loud = true
    T.note(npc, "worth a shot: " .. why)
    return true
end

-- Which gun belongs in the hand now, nil: none. gap: to the foe, nil without one
function G.wants(npc, now, gap)
    local gun = best(npc, now)
    if not gun then return nil end
    local body, o = npc.body, npc.order
    local held = body:getPrimaryHandItem() == gun
    -- Hidden, and they beat on the door: those it has run from, and they may be in at any moment
    if o.kind ~= "fight" then return (held or o.shelter and o.shelter.heard) and gun or nil end
    if not worthIt(npc, o, gun, held, gap) then return nil end
    local other = #T.Arms.carried(body) > 0
    if held then
        if G.rounds(gun) >= gun:getAmmoPerShoot() or gap > G.NO_TIME or not other then return gun end
        if now >= (npc.gunAt or 0) then T.note(npc, "the gun is empty and " .. o.name .. " is here: something else") end
        npc.gunAt = now + G.AWAY_MS
        return nil
    end
    if now < (npc.gunAt or 0) and gap < G.TIME then return nil end
    return gap >= (not other and 0 or canShoot(body, gun) and G.DRAW or G.TIME) and gun or nil
end

-- One shot at a time: a burst is a waste
local function single(gun)
    if not gun:isSelectFire() or gun:getFireMode() == "Single" then return end
    local modes = gun:getFireModePossibilities()
    if modes and modes:contains("Single") then gun:setFireMode("Single") end
end

----- loading -----

-- The hands are at the gun: what we began, or the game's own racking after a shot. Walking is no such thing
local function atGun(npc)
    local queue = ISTimedActionQueue.queues[npc.body]
    local action = queue and queue.queue[1]
    return action ~= nil and (npc.loading ~= nil or action.Type == "ISRackFirearm")
end

function G.loading(npc)
    return npc.loading ~= nil
end

-- Never mind the gun
function G.leave(npc)
    if not npc.loading then return end
    npc.loading = nil
    ISTimedActionQueue.clear(npc.body)
end

local function describe(gun)
    return string.format("%s %d/%d%s", gun:getType(), G.rounds(gun), gun:getMaxAmmo(), gun:isJammed() and " (jammed)" or "")
end
G.describe = describe

-- Has it to be seen to, and is it done? "busy", or nil: nothing going on
local function handling(npc, gun, now)
    local l = npc.loading
    if atGun(npc) then
        if l and now - l.at > G.LONGEST then
            T.log("PROBLEM " .. l.what .. " my gun takes for ever: " .. describe(gun), npc)
            G.leave(npc)
            npc.gunOff = now + G.LATER_MS
        end
        return "busy"
    end
    if not l then return nil end
    npc.loading = nil
    if canShoot(npc.body, gun) then
        npc.loadTries = 0
        T.log(string.format("%s done: %s, %d more, %.1f s", l.what, describe(gun), G.spare(npc.body, gun), (now - l.at) / 1000), npc)
    else
        -- One round after the other: cut off, and yet some are in
        npc.loadTries = G.rounds(gun) > l.rounds and 0 or (npc.loadTries or 0) + 1
        T.note(npc, string.format("%s broke off: %s (%d)", l.what, describe(gun), npc.loadTries))
        if npc.loadTries >= G.TRIES then
            npc.loadTries, npc.gunOff = 0, now + G.LATER_MS
            T.log("I get nowhere with my gun: " .. describe(gun), npc)
        end
    end
    return nil
end

-- Begins with it; false: there is nothing to be done
local function load(npc, gun, now)
    local body = npc.body
    if T.People.inBlow(body) then return false end
    local rack = not canShoot(body, gun) and (gun:isJammed() or G.rounds(gun) >= gun:getAmmoPerShoot())
    if not rack and G.spare(body, gun) <= 0 then return false end
    if T.People.busy(npc) then T.People.halt(npc) end
    npc.loading = { at = now, rounds = G.rounds(gun), what = rack and (gun:isJammed() and "clearing" or "racking") or "loading" }
    T.note(npc, npc.loading.what .. " " .. describe(gun))
    if rack then ISTimedActionQueue.add(ISRackFirearm:new(body, gun)) else ISReloadWeaponAction.BeginAutomaticReload(body, gun) end
    return true
end

-- With nobody to fight. What it is doing, or nil
function G.rest(npc, now)
    local gun = G.inHand(npc.body)
    if not gun or now < (npc.gunOff or 0) then return nil end
    if handling(npc, gun, now) then return npc.loading and "loading" or nil end
    if canShoot(npc.body, gun) and G.rounds(gun) > gun:getMaxAmmo() * G.TOP_UP then return nil end
    return load(npc, gun, now) and "loading" or nil
end

----- the fight -----

-- From here it shoots: as far as the sights are good for and a little more
local function reachOf(body, gun)
    return math.min(gun:getMaxRange(body) * G.MOST, gun:getMaxSightRange(body) + G.BEYOND)
end

-- With a gun in the hand and a foe on its feet. False: nothing to be done from here, on to the foe.
-- setStance, halt, cornered: Fight.lua
function G.step(npc, o, gun, now, gap, setStance, halt, cornered)
    local body, foe = npc.body, o.foe
    local chance, reach = RemainNative.chance(body, foe), reachOf(body, gun)
    single(gun)
    if chance >= 0 then o.sightAt = now end
    local seen = chance >= 0 or o.stance and now - (o.sightAt or 0) < G.HIDDEN
    local near = seen and gap <= (o.stance and reach * G.AGAIN or reach)
    local busy = handling(npc, gun, now) ~= nil
    local ready = canShoot(body, gun)
    if not busy and not ready and gap > G.PUSH then busy = load(npc, gun, now) end
    if not near and not busy then return false end
    if not o.stance then
        if not npc.loading then halt(npc) end
        npc.entry, npc.detour, npc.fails = nil, nil, 0
        if not near then return true end        -- the gun first, then on
        setStance(npc, o, true)
        o.trigger, o.shotAt = nil, nil
    end
    o.trigger, o.shotAt = o.trigger or now + rand(G.FIRST), o.shotAt or now
    o.struck, o.reel = nil, 0
    local ahead, side = 0, 0
    if RemainNative.striking(body) then
        o.trigger, o.shotAt = now + rand(G.NEXT), now
    elseif busy or not ready then
        if gap <= G.PUSH and body:getMeleeDelay() <= 0 then
            G.leave(npc)
            RemainNative.strike(body, true)
        elseif gap < G.KEEP then ahead = -1 end
    else
        local steady = body:getAimingDelay() <= gun:getAimingTime() * G.STEADY
        if now >= o.trigger and chance >= 0 and (chance >= G.SURE or chance >= G.FAIR and (steady or gap <= G.CLOSE) or gap <= 1.5) then
            local strikes = RemainNative.strikes(body)
            if o.asked ~= strikes then
                o.asked, o.shots = strikes, (o.shots or 0) + 1
            end
            RemainNative.strike(body, false)
        elseif gap < G.KEEP then ahead = -1
        elseif steady and now - o.shotAt > G.PATIENCE then ahead = 1 end
    end
    if ahead == -1 and cornered(npc, o, now) then ahead, side = 0, 1 end
    if ahead ~= -1 and side == 0 then o.backAt = nil end
    RemainNative.step(body, ahead, side)
    return true
end
