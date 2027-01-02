-- The body tests itself: one button in the debug window, a minute or two, and the journal says what works and what does
-- not ("test ok", "PROBLEM test"). It makes two NPCs and a few zombies, one after the other, near the player and takes them away again; none is
-- ever written to the save. Best outside, on open ground. All zombies around are taken away for it: Quiet.lua.

require "ThoseWhoRemain/People"
require "ThoseWhoRemain/Quiet"

local T = ThoseWhoRemain
local S = {
    WALK = { 5, 9 },        -- tiles from here to there, at least and at most
    ZOMBIE = { 2.5, 4 },    -- close, and the body looks its way: further off it is a matter of luck
    WEAK = 60,              -- below this health it is mended in the middle of a fight
    TARGET = { 4, 6 },      -- for the gun
    BRAVE = 3,              -- dares so many times as much as usual ...
    TIMID = 0.1,            -- ... or as little
    NOTICE = 25,            -- s: a zombie that has not noticed anybody by now is of no use
    AWAY = 5,
    HOUSES = 45,            -- tiles around: a house to hide in
    RUNNER = { 8, 10 },     -- the one that comes running then
    FASTER = 0.85,          -- a run takes no more than this part of the time of the walk, for each tile
}
T.SelfTest = S

local function squareAround(cx, cy, z, range, like, score)
    local best, bestScore
    for x = math.floor(cx) - range[2], math.floor(cx) + range[2] do
        for y = math.floor(cy) - range[2], math.floor(cy) + range[2] do
            local square = getCell():getGridSquare(x, y, z)
            local dx, dy = x + 0.5 - cx, y + 0.5 - cy
            local gap = math.sqrt(dx * dx + dy * dy)
            if square and gap >= range[1] and gap <= range[2] and square:isFree(false) and square:getRoom() == like then
                local s = not score and ZombRand(1000) or score and score(x + 0.5, y + 0.5, square)
                if s and (not best or s > bestScore) then best, bestScore = square, s end
            end
        end
    end
    return best
end
S.squareAround = squareAround

-- One stretch of the way; "there" is kept for the way back
local function stretch(t, pace, goal, seconds, keep)
    if not t.going then
        t.going, t.startX, t.startY, t.started = true, t.npc.body:getX(), t.npc.body:getY(), nil
        if not goal then return "skip", "no free ground to walk on" end
        if not T.People.go(t.npc, goal, pace) then return "fail", "refused the order" end
        t.tiles = T.People.distance(t.npc.body, goal:getX() + 0.5, goal:getY() + 0.5)
        return nil
    end
    local order = t.npc.order
    -- Until then the game was looking for the way
    if not t.started and T.People.distance(t.npc.body, t.startX, t.startY) > 0.2 then t.started = seconds end
    if order.gaveUp then return "fail", "gave up, the reason is a few lines above" end
    if order.kind == "hold" then
        local waited = t.started or 0
        t[keep] = (seconds - waited) / math.max(1, t.tiles)       -- there and back are not quite as far
        return "ok", string.format("%.1f tiles in %.1f s, after %.1f s", t.tiles, seconds - waited, waited)
    end
    return nil
end

local function zombieNear(t, body, range)
    local function find(hidden)
        return squareAround(body:getX(), body:getY(), t.z, range or S.ZOMBIE, t.room, function(x, y, square)
            return (hidden or RemainNative.overlooks(body, square)) and (x - t.x) * (x - t.x) + (y - t.y) * (y - t.y)       -- away from the player
        end)
    end
    local square = find(false) or find(true)        -- not behind a wall if there is a choice
    local made = square and addZombiesInOutfit(square:getX(), square:getY(), square:getZ(), 1, nil, nil)
    return made and made:size() > 0 and T.Quiet.keep(made:get(0)) or nil
end

-- Whether a zombie notices somebody is a matter of luck, and here it is not about that. "skip" when it is of no use for the test
local function lure(zombie, body)
    local target = zombie:getTarget()
    if target == body then return nil end
    if target == getSpecificPlayer(0) then return "skip", "it went for the player instead" end
    if zombie:isUseless() then return "skip", "it is asleep by the will of another mod" end
    RemainNative.sic(zombie, body)
    return nil
end

local takeAway = T.Quiet.takeAway

-- Nobody is to die of a test
local function mend(npc)
    if not npc.body:isDead() then npc.body:getBodyDamage():RestoreToFullHealth() end
end

-- Nothing left to strike with
local function disarm(npc)
    local body = npc.body
    RemainNative.equip(body, nil, false)
    for _, item in ipairs(T.Arms.carried(body)) do
        body:removeAttachedItem(item)
        item:getContainer():Remove(item)
    end
    for _, gun in ipairs(T.Guns.carried(body)) do
        body:removeAttachedItem(gun)
        gun:getContainer():Remove(gun)
    end
    npc.arms, npc.guns, npc.fetchAt = nil, nil, nil
    if npc.action and npc.action.draws then npc.action = nil end
end

-- The tests of blows are not to be decided by a shot
local function noGun(npc)
    for _, gun in ipairs(T.Guns.carried(npc.body)) do
        npc.body:removeAttachedItem(gun)
        gun:getContainer():Remove(gun)
    end
    npc.guns = nil
end

-- What hangs on its belt or back to strike with
local function belt(body)
    for _, item in ipairs(T.Arms.carried(body)) do
        if body:isAttachedItem(item) then return item:getType() end
    end
    return "nothing"
end

local function blows(npc)
    return string.format("%d strikes, %d came through", RemainNative.strikes(npc.body), RemainNative.landed(npc.body))
end

-- begin(t) once, then check(t, seconds) each tick until it says "ok", "fail" or "skip"
local STEPS = {
    { name = "a body appears", limit = 2, check = function(t)
        local square = squareAround(t.x, t.y, t.z, { 2, 4 }, t.room)
        if not square then return "fail", "no free ground near the player" end
        t.npc = T.People.spawn(square)
        if not t.npc then return "fail", tostring(RemainNative.lastError()) end
        t.npc.test = true
        noGun(t.npc)
        return "ok", t.npc.name
    end },
    { name = "it is updated, drawn, dressed and armed", limit = 5, check = function(t, seconds)
        if seconds < 3 then return nil end
        local body, wrong = t.npc.body, {}
        if RemainNative.updates(body) < 20 then table.insert(wrong, "updated " .. RemainNative.updates(body) .. " times") end
        if RemainNative.draws(body) < 20 then table.insert(wrong, "drawn " .. RemainNative.draws(body) .. " times") end
        if body:getWornItems():size() == 0 then table.insert(wrong, "naked") end
        if not body:getPrimaryHandItem() then table.insert(wrong, "empty hands") end
        return #wrong == 0 and "ok" or "fail", table.concat(wrong, ", ") .. " " .. RemainNative.describe(body)
    end },
    { name = "every patch has run", limit = 2, check = function()
        local silent = RemainNative.silentPatches()
        return silent == "" and "ok" or "fail", silent == "" and "" or "silent: " .. silent
    end },
    { name = "it walks", limit = 40, check = function(t, seconds)
        if not t.going then
            local b = t.npc.body
            t.back = b:getCurrentSquare()
            t.there = squareAround(b:getX(), b:getY(), t.z, S.WALK, t.room)
        end
        return stretch(t, "walk", t.there, seconds, "walked")
    end },
    { name = "it runs back", limit = 40, check = function(t, seconds)
        local result, text = stretch(t, "run", t.there and t.back, seconds, "ran")
        if result == "ok" and t.walked and t.ran > t.walked * S.FASTER then
            return "fail", string.format("no faster than walking: %.2f and %.2f s a tile", t.ran, t.walked)
        end
        return result, text
    end },
    { name = "out of the world and back, the same", limit = 6, check = function(t, seconds)
        if not t.record then
            t.bodies, t.before, t.belt = RemainNative.count(), T.Save.outline(t.npc.body), belt(t.npc.body)
            t.record = T.People.store(t.npc, "self-test")
            if not t.record then return "fail", "could not be packed" end
            t.record.waits = true
            return nil
        end
        if seconds < 0.5 then return nil end
        if not t.returned then
            local without = RemainNative.count()
            t.npc = T.Save.bringNow(t.record)
            if not t.npc then return "fail", tostring(RemainNative.lastError()) end
            t.returned = true
            local after = T.Save.outline(t.npc.body)
            if without ~= t.bodies - 1 or RemainNative.count() ~= t.bodies then
                return "fail", string.format("bodies: %d before, %d without it, %d after", t.bodies, without, RemainNative.count())
            end
            if after ~= t.before then return "fail", "was: " .. t.before .. "; is: " .. after end
            if belt(t.npc.body) ~= t.belt then return "fail", "on the belt was: " .. t.belt .. "; is: " .. belt(t.npc.body) end
            return nil
        end
        if seconds < 2.5 then return nil end
        if RemainNative.updates(t.npc.body) < 20 or RemainNative.draws(t.npc.body) < 20 then return "fail", RemainNative.describe(t.npc.body) end
        return "ok", string.format("%.0f KB", RemainNative.packedBytes(t.record.body) / 1024)
    end },
    { name = "two of them fight", limit = 45, check = function(t, seconds)
        if not t.other then
            local b = t.npc.body
            local square = squareAround(b:getX(), b:getY(), t.z, { 2, 5 }, t.room)
            if not square then return "skip", "no free ground for another one" end
            t.other = T.People.spawn(square)
            if not t.other then return "fail", tostring(RemainNative.lastError()) end
            t.other.test = true
            noGun(t.other)
            T.People.fight(t.npc, t.other.body, "told to")
            return nil
        end
        if seconds < 1 then return nil end
        -- Both must hurt the other: the one told to, and the one who only strikes back
        local all, text = true, {}
        for _, npc in ipairs({ t.npc, t.other }) do
            local health = npc.body:getBodyDamage():getOverallBodyHealth()
            npc.least = math.min(npc.least or 100, health)
            if npc.least > 99.5 then all = false elseif not npc.body:isDead() and health < S.WEAK then mend(npc) end
            table.insert(text, string.format("%s: %s, health down to %.0f", npc.name, blows(npc), npc.least))
        end
        text = table.concat(text, "; ")
        if t.other.body:isDead() and not all then return "fail", "one is dead and never struck back. " .. text end
        if not all then return nil, text end
        for _, npc in ipairs({ t.npc, t.other }) do
            T.People.hold(npc)
            npc.struckBy = nil
            mend(npc)
        end
        return "ok", string.format("%s; %.0f s", text, seconds)
    end },
    { name = "one who is killed leaves a body with things", limit = 20, check = function(t)
        if not t.other then return "skip", "there was no other one" end
        if not t.killed then
            t.killed, t.things = true, t.other.body:getInventory():getItems():size()
            t.fell = { x = math.floor(t.other.body:getX()), y = math.floor(t.other.body:getY()) }
            if not t.other.body:isDead() then t.other.body:Kill(t.npc.body) end
            return nil
        end
        if RemainNative.isBody(t.other.body) then return nil end
        for x = t.fell.x - 2, t.fell.x + 2 do
            for y = t.fell.y - 2, t.fell.y + 2 do
                local square = getCell():getGridSquare(x, y, t.z)
                local corpse = square and square:getDeadBody()
                if corpse then
                    local left = corpse:getContainer() and corpse:getContainer():getItems():size() or 0
                    square:removeCorpse(corpse, false)
                    return left > 0 and "ok" or "fail", string.format("%d things, %d when alive", left, t.things)
                end
            end
        end
        return nil
    end },
    { name = "it kills a zombie", limit = 60, check = function(t, seconds)
        local body = t.npc.body
        if not t.prey then
            t.prey = zombieNear(t, body)
            if not t.prey then return "skip", "no zombie could be made" end
            t.sofar = { RemainNative.strikes(body), RemainNative.landed(body) }
            T.People.fight(t.npc, t.prey, "told to")
            return nil
        end
        local text = string.format("%d strikes, %d came through", RemainNative.strikes(body) - t.sofar[1], RemainNative.landed(body) - t.sofar[2])
        if not body:isDead() and body:getBodyDamage():getOverallBodyHealth() < S.WEAK then mend(t.npc) end
        if not t.prey:isDead() then return nil, text end
        if t.npc.order.kind == "fight" then return nil, text end      -- it has yet to see that
        mend(t.npc)
        return "ok", string.format("%s, %.0f s", text, seconds)
    end },
    { name = "its weapon breaks and it fights on", limit = 75, check = function(t, seconds)
        local body = t.npc.body
        if not t.second then
            local item = body:getPrimaryHandItem()
            if not item then return "skip", "empty hands" end
            t.second = zombieNear(t, body)
            if not t.second then return "skip", "no zombie could be made" end
            t.broke = item:getType()
            RemainNative.wear(body, 0)
            if not item:isBroken() then return "fail", t.broke .. " did not break" end
            t.sofar = { RemainNative.strikes(body), RemainNative.landed(body) }
            T.People.fight(t.npc, t.second, "told to")
            return nil
        end
        local hand = body:getPrimaryHandItem()
        local text = string.format("%s broke, in hand %s, %d strikes, %d came through", t.broke, hand and hand:getType() or "nothing",
            RemainNative.strikes(body) - t.sofar[1], RemainNative.landed(body) - t.sofar[2])
        if not body:isDead() and body:getBodyDamage():getOverallBodyHealth() < S.WEAK then mend(t.npc) end
        if t.npc.order.gaveUp then return "fail", "gave up. " .. text end
        if not t.second:isDead() or t.npc.order.kind == "fight" then return nil, text end
        mend(t.npc)
        if hand and hand:isBroken() then return "fail", "holds on to what is broken. " .. text end
        return "ok", string.format("%s, %.0f s", text, seconds)
    end },
    { name = "it draws another weapon when its own breaks", limit = 15, check = function(t, seconds)
        local body = t.npc.body
        if not t.spare then
            disarm(t.npc)
            local first = instanceItem("Base.Hammer")
            t.spare = instanceItem("Base.HuntingKnife")
            body:getInventory():AddItem(first)
            RemainNative.equip(body, first, false)
            body:getInventory():AddItem(t.spare)
            t.hangs = T.Arms.hang(body, t.spare) or "among the things"
            RemainNative.wear(body, 0)
            return nil
        end
        local hand = body:getPrimaryHandItem()
        if hand ~= t.spare then return nil, "in hand " .. (hand and hand:getType() or "nothing") .. ", the other one: " .. t.hangs end
        if body:isAttachedItem(hand) then return "fail", "in the hand and still on the belt" end
        return "ok", string.format("%s, %.1f s", t.hangs, seconds)
    end },
    { name = "it picks up a weapon", limit = 25, check = function(t, seconds)
        local body = t.npc.body
        if not t.lying then
            disarm(t.npc)
            local square = squareAround(body:getX(), body:getY(), t.z, { 2, 3 }, t.room)
            if not square then return "skip", "no free ground for it" end
            t.lying = square:AddWorldInventoryItem("Base.HandAxe", 0.5, 0.5, 0)
            t.npc.mayTake = t.lying
            return nil
        end
        if body:getPrimaryHandItem() ~= t.lying then return nil, tostring(t.npc.state) .. (t.lying:getWorldItem() and ", it still lies there" or "") end
        return "ok", string.format("%.1f s", seconds)
    end },
    { name = "it shoots a zombie", limit = 60, check = function(t, seconds)
        local body = t.npc.body
        if not t.mark then
            disarm(t.npc)
            t.mark = zombieNear(t, body, S.TARGET)
            if not t.mark then return "skip", "no free ground for a zombie" end
            t.gun = T.Look.giveGun(t.npc, "Base.Pistol")
            if not t.gun then return "fail", "there is no Base.Pistol" end
            t.gun:setCurrentAmmoCount(t.gun:getMaxAmmo())
            t.rounds, t.whole = T.Guns.rounds(t.gun), t.mark:getHealth()
            T.People.fight(t.npc, t.mark, "told to")
            return nil
        end
        local shots = t.rounds - T.Guns.rounds(t.gun)
        local text = string.format("%d rounds of %d gone, %s", shots, t.rounds, T.Guns.describe(t.gun))
        if not body:isDead() and body:getBodyDamage():getOverallBodyHealth() < S.WEAK then mend(t.npc) end
        if not t.mark:isDead() or t.npc.order.kind == "fight" then return nil, text end
        mend(t.npc)
        if body:getPrimaryHandItem() ~= t.gun then return "fail", "the gun is not in its hand. " .. text end
        if shots <= 0 then return "fail", "it did not shoot. " .. text end
        return "ok", string.format("%s, %.0f s", text, seconds)
    end },
    { name = "it loads its gun", limit = 25, check = function(t, seconds)
        if not t.gun then return "skip", "there was no gun" end
        if not t.emptied then
            t.emptied = true
            t.gun:setCurrentAmmoCount(0)
            t.gun:setRoundChambered(false)
            t.gun:setContainsClip(true)
            local magazine = instanceItem(t.gun:getMagazineType())
            magazine:setCurrentAmmoCount(9)
            t.npc.body:getInventory():AddItem(magazine)
            return nil
        end
        local text = T.Guns.describe(t.gun)
        if T.Guns.loading(t.npc) or not ISReloadWeaponAction.canShoot(t.npc.body, t.gun) then return nil, text end
        disarm(t.npc)
        return "ok", string.format("%s, %.1f s", text, seconds)
    end },
    { name = "it defends itself against a zombie, without an order", limit = 60, check = function(t, seconds)
        local npc, body = t.npc, t.npc.body
        if not t.comer then
            local hammer = instanceItem("Base.Hammer")
            body:getInventory():AddItem(hammer)
            RemainNative.equip(body, hammer, false)
            T.People.hold(npc)
            t.comer = zombieNear(t, body, S.TARGET)
            if not t.comer then return "skip", "no free ground for a zombie" end
            npc.wits, npc.nerve = true, S.BRAVE
            return nil
        end
        local text = T.Head.describe(npc)
        t.defends = t.defends or npc.order.kind == "fight"
        if not body:isDead() and body:getBodyDamage():getOverallBodyHealth() < S.WEAK then mend(npc) end
        if not t.comer:isDead() then
            local result, why = lure(t.comer, body)
            if result and not t.defends or not t.defends and seconds > S.NOTICE then
                npc.wits, npc.nerve = nil, nil
                takeAway(t.comer)
                return "skip", why or "the zombie did not notice it"
            end
            return nil, text
        end
        if npc.order.kind == "fight" then return nil, text end
        npc.wits, npc.nerve = nil, nil
        T.People.hold(npc)
        mend(npc)
        if not t.defends then return "skip", "somebody else killed the zombie" end
        return "ok", string.format("%.0f s", seconds)
    end },
    { name = "it gets away from one it does not dare to fight", limit = 40, check = function(t, seconds)
        local npc, body = t.npc, t.npc.body
        local function done(result, why)
            npc.wits, npc.nerve = nil, nil
            T.People.setPace(npc, "walk")
            T.People.hold(npc)
            mend(npc)
            takeAway(t.hunter)
            return result, why
        end
        if not t.hunter then
            t.hunter = zombieNear(t, body, S.TARGET)
            if not t.hunter then return "skip", "no free ground for a zombie" end
            t.hunter:doShambler()
            npc.wits, npc.nerve = true, S.TIMID
            return nil
        end
        if npc.order.kind == "flee" and not t.fled then t.fled = { x = body:getX(), y = body:getY() } end
        if not t.fled then
            local result, why = lure(t.hunter, body)
            if result or seconds > S.NOTICE then return done("skip", why or "the zombie did not notice it") end
            return nil, T.Head.describe(npc)
        end
        local far = T.People.distance(body, t.fled.x, t.fled.y)
        local gap = T.People.distance(body, t.hunter:getX(), t.hunter:getY())
        local text = string.format("%.1f tiles away from there, %.1f from the zombie", far, gap)
        if npc.order.kind == "fight" then return done("fail", "it fights after all. " .. text) end
        if far < S.AWAY then return nil, text end
        return done("ok", string.format("%s, %.1f s", text, seconds))
    end },
    { name = "it bandages a wound that bleeds", limit = 25, check = function(t, seconds)
        local npc = t.npc
        local function done(result, why)
            npc.wits, npc.nerve, npc.bound = nil, nil, nil
            mend(npc)
            return result, why
        end
        if not t.cut then
            T.People.hold(npc)
            npc.wits, npc.nerve, npc.bound = true, 1, nil
            t.cut = T.Wounds.cut(npc, 0)
            npc.body:getInventory():AddItem("Base.RippedSheets")
            npc.body:getInventory():AddItem("Base.RippedSheets")
            if T.Wounds.bleeding(npc) < t.cut or t.cut == 0 then return done("fail", "no wound that bleeds") end
            return nil
        end
        if npc.order.kind == "flee" or npc.order.kind == "fight" then return done("skip", "a zombie has come in between") end
        if T.Wounds.bleeding(npc) > 0 or (npc.bound or 0) < t.cut then return nil, T.Wounds.bleeding(npc) .. " still bleeding, " .. tostring(npc.state) end
        return done("ok", string.format("%d of %d, %.0f s", npc.bound, t.cut, seconds))
    end },
    -- With a body of its own, before a house nearby whose door is not locked; the others wait
    { name = "it hides in a house and shuts the door", limit = 60, check = function(t, seconds)
        if not t.npc.removed then mend(t.npc) end
        if not t.guest then
            -- Not where it would be taken out of the world for being too far away
            local front, radius = nil, math.min(S.HOUSES, T.People.FAR_TILES - 15)
            for _, d in ipairs(RemainNative.fronts(getSpecificPlayer(0), radius, false)) do
                if not front or d.gap < front.gap then front = d end
            end
            if not front then return "skip", "no empty house with an open or unlocked front door within " .. radius .. " tiles" end
            local dx, dy = front.outside:getX() + 0.5, front.outside:getY() + 0.5
            t.guest = T.People.spawn(front.start)
            if not t.guest then return "fail", tostring(RemainNative.lastError()) end
            t.guest.test = true
            -- It decides nothing by itself in a test, and the zombie would take the nearest (seen in 0.9.5)
            T.People.remove(t.npc, "not needed for the next step")
            local square = squareAround(front.start:getX(), front.start:getY(), t.z, S.RUNNER, nil, function(x, y)
                -- Away from the door
                return (x - dx) * (x - dx) + (y - dy) * (y - dy)
            end)
            local made = square and addZombiesInOutfit(square:getX(), square:getY(), square:getZ(), 1, nil, nil)
            t.runner = made and made:size() > 0 and T.Quiet.keep(made:get(0)) or nil
            if not t.runner then return "skip", "no free ground for a zombie" end
            t.runner:doSprinter()
            t.guest.wits, t.guest.nerve = true, S.TIMID
            T.log(string.format("test: the door at %d,%d, the zombie at %d,%d", front.outside:getX(), front.outside:getY(), square:getX(), square:getY()), t.guest)
            return nil
        end
        local npc, body = t.guest, t.guest.body
        local o = npc.order
        local s = o.shelter
        t.shelter = t.shelter or s
        if npc.dead or body:isDead() then return "fail", "it died" end
        if s and s.stage == "hide" then
            local shut = s.door and not s.door:IsOpen()
            takeAway(t.runner)
            T.People.remove(npc, "seen enough of it")
            return shut and "ok" or "fail", string.format("%s, %.0f s", shut and "the door is shut" or "the door is open", seconds)
        end
        if not t.shelter then
            if not T.People.busy(npc) and t.runner:getTarget() ~= body then body:faceThisObject(t.runner) end
            local result, why = lure(t.runner, body)
            if result or seconds > S.NOTICE then return "skip", why or "it did not try, the reason is a few lines above" end
        elseif not s then
            return "fail", "it did not get in, the reason is a few lines above"
        end
        return nil, T.Shelter.describe(npc) or T.Head.describe(npc)
    end },
    { name = "a zombie notices it", limit = 25, late = "skip", check = function(t)
        if t.npc.removed then
            local square = squareAround(t.x, t.y, t.z, { 2, 4 }, t.room)
            local npc = square and T.People.spawn(square)
            if not npc then return "fail", "no second body for it" end
            npc.test = true
            t.npc = npc
        end
        local body = t.npc.body
        if RemainNative.look(body, 14) > 0 then return "ok", RemainNative.threats(body, 14) end     -- one from around here will do
        if not t.zombie then
            t.zombie = zombieNear(t, body)
            if not t.zombie then return "skip", "no zombie could be made" end
            body:faceThisObject(t.zombie)
            return nil
        end
        if t.zombie:getTarget() == body then return "ok", RemainNative.threats(body, 14) end
        if t.zombie:getTarget() == getSpecificPlayer(0) then return "skip", "it went for the player instead" end
        if t.zombie:isUseless() then return "skip", "it is asleep by the will of another mod" end
        -- With its back to somebody no zombie ever notices them (IsoZombie.spotted), and it is made facing anywhere
        t.zombie:faceThisObject(body)
        if not T.People.busy(t.npc) then body:faceThisObject(t.zombie) end
        return nil
    end },
    { name = "nobody was taken for the player", limit = 2, check = function()
        local same = getPlayer() == getSpecificPlayer(0)
        return RemainNative.leaks() == 0 and same and "ok" or "fail", string.format("leaks %d, getPlayer() is the player: %s", RemainNative.leaks(), tostring(same))
    end },
    -- Last, it takes the body away. A zombie that goes on biting one who is gone crashes the game within a second or two
    { name = "zombies let go of one who is gone", limit = 6, check = function(t, seconds)
        if not t.npc.removed then
            t.hunters = RemainNative.look(t.npc.body, 14)
            T.People.remove(t.npc, "end of the self-test")
        end
        local strays = RemainNative.strays()
        if strays > 0 then return "fail", string.format("%d still want it", strays) end
        if seconds < 4 then return nil end
        if t.hunters == 0 then return "skip", "none was after it" end
        return "ok", string.format("%d were after it", t.hunters)
    end },
}

local function clean(t)
    local left = t.lying and t.lying:getWorldItem()
    if left and left:getSquare() then
        left:getSquare():transmitRemoveItemFromSquare(left)
        left:removeFromWorld()
        left:removeFromSquare()
    end
    -- Those on their way back, and one that got too far from the player
    for i = #T.Save.stored, 1, -1 do
        if T.Save.stored[i].test then table.remove(T.Save.stored, i) end
    end
    for _, npc in ipairs({ t.npc or t.other, t.other or t.npc, t.guest }) do
        if not npc.removed and RemainNative.isBody(npc.body) then T.People.remove(npc, "end of the self-test") end
    end
    for _, zombie in pairs({ first = t.prey, second = t.second, third = t.zombie, fourth = t.mark, fifth = t.comer, sixth = t.hunter, seventh = t.runner }) do takeAway(zombie) end
end

local function finish(t, why)
    S.running = nil
    local ok, err = pcall(clean, t)
    T.Quiet.stop()
    if not ok then T.log("PROBLEM test: could not clean up: " .. tostring(err)) end
    local left = RemainNative.count()
    if left ~= t.start then T.log(string.format("PROBLEM test: %d bodies before, %d after", t.start, left)) end
    T.log("java: " .. RemainNative.report())
    S.last = string.format("%d ok, %d failed, %d skipped%s", t.ok, t.fail, t.skip, why and " (" .. why .. ")" or "")
    S.verdict = t.fail > 0 and "look" or not why and "ok" or nil
    S.brief = getText("IGUI_TWR_TestDone", string.format("%d", t.ok), string.format("%d", t.fail), string.format("%d", t.skip))
    T.log("=== SELF-TEST done: " .. S.last .. " ===")
    T.Journal.flush()
    getSpecificPlayer(0):Say(S.brief)
end

function S.start()
    if T.Quiet.busy() then return false end
    local player = getSpecificPlayer(0)
    local here = player:getCurrentSquare()
    if not here then return false end
    S.running = { step = 1, seconds = 0, at = getTimestampMs(), ok = 0, fail = 0, skip = 0, start = RemainNative.count(),
        x = player:getX(), y = player:getY(), z = math.floor(player:getZ()), room = here:getRoom() }
    T.log("=== SELF-TEST begins ===")
    T.Quiet.start()
    return true
end

function S.stop()
    if S.running then finish(S.running, "stopped") end
end

local WORDS = { ok = "test ok: ", fail = "PROBLEM test: ", skip = "test skipped: " }

function S.tick()
    local t = S.running
    if not t then return end
    local now = getTimestampMs()
    local passed = math.min(250, now - t.at) / 1000
    t.at = now
    if getGameSpeed() == 0 then return end
    T.Quiet.atMost(1)
    t.seconds = t.seconds + passed
    if t.npc and (t.npc.dead or t.npc.body:isDead()) then
        t.fail = t.fail + 1
        T.log("PROBLEM test: the body died")
        return finish(t, "died")
    end
    local step = STEPS[t.step]
    local good, result, text = pcall(step.check, t, t.seconds)
    if not good then result, text = "fail", "ERROR " .. tostring(result) end
    if not result and t.seconds > step.limit then
        result, text = step.late or "fail", string.format("not within %d s%s", step.limit, text and ". " .. text or "")
    end
    if not result then return end
    t[result] = t[result] + 1
    T.log(WORDS[result] .. step.name .. (text and text ~= "" and ". " .. text or ""))
    -- Without a body there is nothing more to test
    if result == "fail" and not (t.npc and RemainNative.isBody(t.npc.body)) then return finish(t, "no body") end
    t.step, t.seconds, t.going = t.step + 1, 0, nil
    if t.step > #STEPS then finish(t) end
end

Events.OnTick.Add(function() if T.running then S.tick() end end)
Events.OnGameStart.Add(function() S.running, S.last, S.verdict, S.brief = nil, nil, nil, nil end)
