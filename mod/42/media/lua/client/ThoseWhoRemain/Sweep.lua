-- One click, and it can be watched: an NPC before a house with a few rooms, somewhere in it some slow zombies, nobody else about. It
-- goes through the house by itself (Clear.lua). No zombie minds the player: they may walk in behind it. They say how
-- far it has got. Ends by itself; the journal says how many rooms it has seen and whether it missed anybody.
-- Kinds, for what hardly ever happens by itself: "locked", the door it stands before is locked and there is another one, or a window;
-- "floors", a house with a floor above; "crowd", so many in one room that it had better get out.

require "ThoseWhoRemain/People"
require "ThoseWhoRemain/Quiet"
require "ThoseWhoRemain/SelfTest"
require "ThoseWhoRemain/Scene"

local T = ThoseWhoRemain
local W = {
    HOUSES = 45,            -- tiles around the player; as far as it goes for a kind of house that is rare
    ROOMS = { 4, 12 },      -- a house with so many rooms, if there is one
    ZOMBIES = 3,
    CROWD = 6,
    UNHURT = 90,            -- health: it has come through those without trouble
    DOORS = 3,              -- tiles between two doors at least
    APART = 5,              -- tiles from the door at least
    WATCH = { 4, 8 },
    READY = 3,              -- s
    LONGEST = 480,
}
T.Sweep = W

local function say(key, ...)
    T.log("sweep: " .. key)
    getSpecificPlayer(0):Say(getText("IGUI_TWR_Sweep" .. key, ...))
end

-- Did it do what this kind is about? "ok", or "look": something to look at. (To come through is not always possible)
local function judge(c, r, left)
    if c.seen.Dead then return "look" end
    -- It got out in time, or had no need to
    if c.variant == "crowd" then return (c.fled > 0 or r and r.left or left == 0 and not c.hurt) and "ok" or "look" end
    local all = r and r.seen == r.rooms
    if c.variant == "locked" then return all and c.turned and "ok" or "look" end
    return all and left == 0 and "ok" or "look"
end

-- The lock of the scene, not of the house
local function lock(door, on)
    door:setLocked(on)
    door:setLockedByKey(on)
end

local function finish(c, why)
    W.running = nil
    if c.front.lock then pcall(lock, c.front.door, false) end
    if c.front.opened then pcall(lock, c.front.opened, true) end
    local left = 0
    for i = 1, #c.zombies do if not c.killed[i] and not c.zombies[i]:isDead() then left = left + 1 end end
    local r, body = c.npc.lastHouse, c.npc.body
    c.hurt = body:isDead() or body:getBodyDamage():getOverallBodyHealth() < W.UNHURT or body:getBodyDamage():getNumPartsBitten() > 0
    W.verdict = why ~= "stopped" and judge(c, r, left) or nil
    W.last = string.format("%s%s; rooms seen %s, missed: %s; zombies %d, %d left alive; driven away %d times, %.0f s",
        c.variant and c.variant .. ": " or "", r and r.why or "did not finish", r and string.format("%d of %d", r.seen, r.rooms) or "-", r and r.missed ~= "" and r.missed or "none", #c.zombies, left, c.fled, c.seconds)
    T.Scene.clear(c.npc)
    for i, zombie in ipairs(c.zombies) do if not c.killed[i] then T.Quiet.takeAway(zombie) end end
    T.Quiet.stop()
    local killed, all = string.format("%d", #c.zombies - left), string.format("%d", #c.zombies)
    W.brief = getText("IGUI_TWR_SweepBrief", r and string.format("%d", r.seen) or "-", r and string.format("%d", r.rooms) or "-", killed, all)
    say("End", killed, all)
    T.log("=== SWEEP done, " .. why .. ": " .. W.last .. " ===")
    T.Journal.flush()
end

-- Another way in, locked or not: the scene opens it
local function another(player, d)
    for _, other in ipairs(RemainNative.entrances(player, d.building)) do
        if other.door ~= d.door and T.People.distance(other.outside, d.outside:getX(), d.outside:getY()) >= W.DOORS then return other.door end
    end
    return nil
end

-- The nearest of those with the right number of rooms, or the nearest of all
local function choose(player, variant)
    local best, bestCost
    local most = T.People.FAR_TILES - 15
    -- Those with a floor above are few, and nearly every front door is locked (0.10.0 found none): the scene unlocks it
    local all = RemainNative.fronts(player, variant and variant ~= "crowd" and most or math.min(W.HOUSES, most), variant == "floors")
    for _, d in ipairs(all) do
        local fits = variant ~= "locked" or another(player, d) ~= nil
        if variant == "floors" then fits = d.building:getDef():getMaxLevel() > 0 end
        local cost = d.gap + (d.rooms < W.ROOMS[1] and 100 * (W.ROOMS[1] - d.rooms) or d.rooms > W.ROOMS[2] and 50 * (d.rooms - W.ROOMS[2]) or 0)
        if fits and (not best or cost < bestCost) then best, bestCost = d, cost end
    end
    return best
end

-- Where they wait: each in another room, or all in one
local function places(front, variant)
    if variant ~= "crowd" then return RemainNative.roomPlaces(front.building, front.inside, W.APART, W.ZOMBIES) end
    -- The largest room that is not right behind the door
    local first, used, list = nil, {}, {}
    for _, square in ipairs(RemainNative.roomPlaces(front.building, front.inside, W.APART, front.rooms)) do
        if not first or square:getRoom():getSquares():size() > first:getRoom():getSquares():size() then first = square end
    end
    for _ = 1, first and W.CROWD or 0 do
        local square = T.SelfTest.squareAround(first:getX() + 0.5, first:getY() + 0.5, first:getZ(), { 0, 4 }, first:getRoom(), function(x, y, s)
            return not used[s] and -T.People.distance(first, x - 0.5, y - 0.5) or nil
        end)
        if square then
            used[square] = true
            table.insert(list, square)
        end
    end
    return list
end

-- variant: nil, "locked", "floors" or "crowd"
function W.start(variant)
    if T.Quiet.busy() then return false end
    local player = getSpecificPlayer(0)
    if not player:getCurrentSquare() then return false end
    T.log("=== SWEEP begins: through a house, room by room" .. (variant and ", " .. variant or "") .. " ===")
    T.Quiet.start()
    local front = choose(player, variant)
    local npc = front and T.People.spawn(front.start)
    if not npc then
        player:Say(getText(variant == "locked" and "IGUI_TWR_SweepNoDoors" or variant == "floors" and "IGUI_TWR_SweepNoFloors" or "IGUI_TWR_SceneNoHouse"))
        T.log("sweep: no house with " .. (variant == "locked" and "two doors that open" or variant == "floors" and "a floor above" or "a door that opens"))
        if variant == "floors" then T.log("sweep: " .. RemainNative.tall(player, T.People.FAR_TILES - 15)) end
        T.Quiet.stop()
        return false
    end
    npc.test, npc.wits, npc.nerve = true, true, 1
    if variant == "locked" then
        front.lock = true
        -- Left open by the one before it, a lock keeps nobody out
        if front.door:IsOpen() then front.door:ToggleDoorSilent() end
        lock(front.door, true)
        local other = another(player, front)
        if other:isLocked() or other:isLockedByKey() then
            front.opened = other
            lock(other, false)
        end
    end
    if variant == "floors" and (front.door:isLocked() or front.door:isLockedByKey()) then
        front.opened = front.door
        lock(front.door, false)
    end
    local c = { npc = npc, front = front, variant = variant, zombies = {}, killed = {}, seen = {}, seconds = 0, fled = 0, rooms = -1, at = getTimestampMs() }
    for _, square in ipairs(places(front, variant)) do
        local made = addZombiesInOutfit(square:getX(), square:getY(), square:getZ(), 1, nil, nil)
        if made and made:size() > 0 then
            made:get(0):doShambler()
            table.insert(c.zombies, T.Quiet.keep(made:get(0)))
            T.note(nil, string.format("sweep: one waits at %d,%d,%d, %s", square:getX(), square:getY(), square:getZ(), tostring(square:getRoom() and square:getRoom():getName())))
        end
    end
    local sx, sy = front.start:getX() + 0.5, front.start:getY() + 0.5
    local x, y = front.outside:getX() + 0.5, front.outside:getY() + 0.5
    local seat = T.SelfTest.squareAround(sx, sy, front.start:getZ(), W.WATCH, nil, function(a, b) return -((a - x) ^ 2 + (b - y) ^ 2) end)
    if seat then player:teleportTo(seat:getX(), seat:getY(), seat:getZ()) end
    W.running = c
    T.log(string.format("sweep: the door at %d,%d, %d rooms, %d zombies in them", front.outside:getX(), front.outside:getY(), front.rooms, #c.zombies), npc)
    say("Ready", string.format("%d", #c.zombies))
    return true
end

function W.stop()
    if W.running then finish(W.running, "stopped") end
end

local function first(c, key)
    if c.seen[key] then return end
    c.seen[key] = true
    say(key)
end

function W.tick()
    local c = W.running
    if not c then return end
    local now = getTimestampMs()
    local passed = math.min(250, now - c.at) / 1000
    c.at = now
    if getGameSpeed() == 0 then return end
    c.seconds = c.seconds + passed * getGameTime():getTrueMultiplier()
    T.Quiet.atMost(2)
    -- At once: the game uses the dead ones again, and they look alive then
    for i, zombie in ipairs(c.zombies) do c.killed[i] = c.killed[i] or zombie:isDead() end
    local npc = c.npc
    if npc.removed or not T.Scene.here(npc) then return finish(c, "the NPC is gone") end
    if npc.dead or npc.body:isDead() then
        first(c, "Dead")
        return finish(c, "it died")
    end
    if not c.sent then
        if c.seconds < W.READY then return end
        c.sent = true
        if not T.Clear.begin(npc, c.front.inside, "for the scene") then return finish(c, "it does not want to") end
    end
    local o = npc.order
    if o.kind == "flee" and c.kind ~= "flee" then
        c.fled = c.fled + 1
        say("Flees")
    end
    if o.kind == "fight" and c.kind ~= "fight" then say("Fights") end
    c.kind = o.kind
    if o.kind == "clear" then
        c.window = c.window or o.breaks
        for _ in pairs(o.tried) do c.turned = true end      -- it has stood before a locked one
        if o.gate and o.gate.front then first(c, "Door") end
        if o.stage == "rooms" and o.look then
            local done = o.rooms - o.look.rooms
            if done ~= c.rooms then
                c.rooms = done
                say("Rooms", string.format("%d", done), string.format("%d", o.rooms))
            end
        end
    end
    if npc.lastHouse then return finish(c, npc.lastHouse.left and "it gave up" or "it is through") end
    if o.kind == "hold" and not o.after and not o.backAt then return finish(c, "it does not go back in") end
    if c.seconds > W.LONGEST then finish(c, "time is up") end
end

Events.OnTick.Add(function() if T.running then W.tick() end end)
Events.OnGameStart.Add(function() W.running, W.last, W.verdict, W.brief = nil, nil, nil, nil end)
