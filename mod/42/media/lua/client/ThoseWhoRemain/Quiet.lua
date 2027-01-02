-- Quiet for a test: no zombies but its own, and the player is no prey ("ghost mode" of the game's debug menu). Zombies that
-- are around when it begins, and any that turn up while it lasts, are taken out of the world for good: only for saves made
-- for testing. seen: the test is about the player being seen, no ghost mode then. The ghost mode is put back afterwards, and before every save, so that it never stays in one.
-- Below that: what the scenes have in common.

require "ThoseWhoRemain/Journal"

local T = ThoseWhoRemain
local Q = { SWEEP_MS = 300, SCENES = { "SelfTest", "Scene", "Sweep", "Rummage", "Fallen", "Eyes", "Lineup", "Bench" } }
T.Quiet = Q

-- One test at a time. What is going on right now: its name, or nil
function Q.busy()
    for _, name in ipairs(Q.SCENES) do
        if T[name] and T[name].running then return name end
    end
    return nil
end

function Q.takeAway(zombie)
    if Q.on then Q.on.ours[zombie] = nil end
    if zombie:isDead() then return end
    zombie:removeFromWorld()
    zombie:removeFromSquare()
end

-- This one belongs to the test
function Q.keep(zombie)
    if Q.on and zombie then Q.on.ours[zombie] = true end
    return zombie
end

local function sweep(on)
    for zombie in pairs(on.ours) do
        if zombie:isDead() then on.gone = zombie end
    end
    if on.gone then on.ours[on.gone], on.gone = nil, nil end     -- the game uses the dead ones again
    local all, strangers = getCell():getZombieList(), {}
    for i = 0, all:size() - 1 do
        local zombie = all:get(i)
        if not on.ours[zombie] and not zombie:isDead() then table.insert(strangers, zombie) end
    end
    for _, zombie in ipairs(strangers) do Q.takeAway(zombie) end
    on.removed = on.removed + #strangers
end

-- Nobody can watch a fight at twenty times the speed: 1 as usual, 2 the first button for more
function Q.atMost(speed)
    if getGameSpeed() <= speed then return end
    UIManager.getSpeedControls():ButtonClicked(speed == 1 and "Play" or "Fast Forward x 1")
    T.note(nil, "quiet: time runs at speed " .. speed .. " again, for the test")
end

function Q.start(seen)
    if Q.on then return end
    local player = getSpecificPlayer(0)
    T.Siren.all = {}        -- what rang in the scene before is over
    Q.on = { ours = {}, removed = 0, ghost = player:isGhostMode(), seen = seen, nextSweep = 0 }
    Q.tick()
    T.log(string.format("quiet: %d zombies around taken away, %s", Q.on.removed, seen and "the player can be seen" or "none sees the player"))
end

function Q.stop()
    local on = Q.on
    if not on then return end
    Q.on = nil
    if on.alarm then on.alarm:setAlarmed(true) end
    getSpecificPlayer(0):setGhostMode(on.ghost)
    T.log(string.format("quiet no more, %d zombies were taken away", on.removed))
end

function Q.tick()
    local on, now = Q.on, getTimestampMs()
    if not on or now < on.nextSweep then return end
    on.nextSweep = now + Q.SWEEP_MS
    getSpecificPlayer(0):setGhostMode(not on.seen)
    sweep(on)
end

----- what the scenes share -----

-- scene: "Sweep", say: into the journal, and the player says it
function Q.say(scene, key, ...)
    T.log(scene:lower() .. ": " .. key)
    getSpecificPlayer(0):Say(getText("IGUI_TWR_" .. scene .. key, ...))
end

-- The same, but once in this scene
function Q.once(scene, c, key)
    if c.seen[key] then return end
    c.seen[key] = true
    Q.say(scene, key)
end

-- The nearest front door around. rooms: the fewest and the most the house should have, and how many tiles each one more is
-- worth; fits: it must be one of those. While the scene lasts its alarm is off
function Q.front(player, radius, locked, rooms, fits)
    local best, bestCost
    for _, d in ipairs(RemainNative.fronts(player, math.min(radius, T.People.FAR_TILES - 15), locked)) do
        local cost = d.gap
        if rooms then cost = cost + 100 * math.max(0, rooms[1] - d.rooms) + rooms[3] * math.max(0, d.rooms - rooms[2]) end
        if (not fits or fits(d)) and (not best or cost < bestCost) then best, bestCost = d, cost end
    end
    local def = best and best.building:getDef()
    if def and def:isAlarmed() and Q.on then
        def:setAlarmed(false)
        Q.on.alarm = def
    end
    return best
end

-- The player to where the door can be seen from, so many tiles from the NPC
function Q.seat(player, front, tiles)
    local x, y = front.outside:getX() + 0.5, front.outside:getY() + 0.5
    local seat = T.SelfTest.squareAround(front.start:getX() + 0.5, front.start:getY() + 0.5, front.start:getZ(), tiles, nil, function(a, b) return -((a - x) ^ 2 + (b - y) ^ 2) end)
    if seat then player:teleportTo(seat:getX(), seat:getY(), seat:getZ()) end
end

-- c.seconds goes on with the time of the game. False: it stands still
function Q.clock(c)
    local now = getTimestampMs()
    local passed = math.min(250, now - c.at) / 1000
    c.at = now
    if getGameSpeed() == 0 then return false end
    c.seconds = c.seconds + passed * getGameTime():getTrueMultiplier()
    return true
end

-- Too far away it waits outside the world, and is in nobody's list
function Q.here(npc)
    for _, other in ipairs(T.people) do if other == npc then return true end end
    return false
end

-- Why there is nothing more to be seen of it, or nil; and whether it died
function Q.lost(npc)
    if npc.removed or not Q.here(npc) then return "the NPC is gone", false end
    if npc.dead or npc.body:isDead() then return "it died", true end
    return nil
end

-- The NPC of a scene is gone, wherever it is
function Q.clear(npc)
    if not npc.removed and RemainNative.isBody(npc.body) then pcall(T.People.remove, npc, "end of the scene") end
    for i = #T.Save.stored, 1, -1 do
        if T.Save.stored[i].test then table.remove(T.Save.stored, i) end
    end
end

Events.OnTick.Add(function() if T.running then Q.tick() end end)
Events.OnGameStart.Add(function() Q.on = nil end)
Events.OnSave.Add(function()
    local player = Q.on and getSpecificPlayer(0)
    if player then
        player:setGhostMode(Q.on.ghost)
        Q.on.nextSweep = getTimestampMs() + Q.SWEEP_MS
    end
end)
