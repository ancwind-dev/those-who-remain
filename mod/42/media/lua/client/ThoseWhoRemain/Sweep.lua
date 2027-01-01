-- One click, and it can be watched: an NPC before a house with a few rooms, somewhere in it some slow zombies, nobody else about. It
-- goes through the house by itself (Clear.lua). No zombie minds the player: they may walk in behind it. They say how
-- far it has got. Ends by itself; the journal says how many rooms it has seen and whether it missed anybody.

require "ThoseWhoRemain/People"
require "ThoseWhoRemain/Quiet"
require "ThoseWhoRemain/SelfTest"
require "ThoseWhoRemain/Scene"

local T = ThoseWhoRemain
local W = {
    HOUSES = 45,            -- tiles around the player
    ROOMS = { 4, 12 },      -- a house with so many rooms, if there is one
    ZOMBIES = 3,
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

local function finish(c, why)
    W.running = nil
    local left = 0
    for i = 1, #c.zombies do if not c.killed[i] and not c.zombies[i]:isDead() then left = left + 1 end end
    local r = c.npc.lastHouse
    W.last = string.format("%s; rooms seen %s, missed: %s; zombies %d, %d left alive; driven away %d times, %.0f s",
        r and r.why or "did not finish", r and string.format("%d of %d", r.seen, r.rooms) or "-", r and r.missed ~= "" and r.missed or "none", #c.zombies, left, c.fled, c.seconds)
    T.Scene.clear(c.npc)
    for i, zombie in ipairs(c.zombies) do if not c.killed[i] then T.Quiet.takeAway(zombie) end end
    T.Quiet.stop()
    say("End", string.format("%d", #c.zombies - left), string.format("%d", #c.zombies))
    T.log("=== SWEEP done, " .. why .. ": " .. W.last .. " ===")
    T.Journal.flush()
end

-- The nearest of those with the right number of rooms, or the nearest of all
local function choose(player)
    local best, bestCost
    for _, d in ipairs(RemainNative.fronts(player, math.min(W.HOUSES, T.People.FAR_TILES - 15))) do
        local cost = d.gap + (d.rooms < W.ROOMS[1] and 100 * (W.ROOMS[1] - d.rooms) or d.rooms > W.ROOMS[2] and 50 * (d.rooms - W.ROOMS[2]) or 0)
        if not best or cost < bestCost then best, bestCost = d, cost end
    end
    return best
end

function W.start()
    if W.running or T.Scene.running or T.Lineup.running or T.Eyes.running or T.SelfTest.running or T.Bench.running then return false end
    local player = getSpecificPlayer(0)
    if not player:getCurrentSquare() then return false end
    T.log("=== SWEEP begins: through a house, room by room ===")
    T.Quiet.start()
    local front = choose(player)
    local npc = front and T.People.spawn(front.start)
    if not npc then
        player:Say(getText("IGUI_TWR_SceneNoHouse"))
        T.log("sweep: no house with a door that opens")
        T.Quiet.stop()
        return false
    end
    npc.test, npc.wits, npc.nerve = true, true, 1
    local c = { npc = npc, front = front, zombies = {}, killed = {}, seen = {}, seconds = 0, fled = 0, rooms = -1, at = getTimestampMs() }
    for _, square in ipairs(RemainNative.roomPlaces(front.building, front.inside, W.APART, W.ZOMBIES)) do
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
Events.OnGameStart.Add(function() W.running, W.last = nil, nil end)
