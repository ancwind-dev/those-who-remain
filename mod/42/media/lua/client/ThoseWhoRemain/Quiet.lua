-- Quiet for a test: no zombies but its own, and the player is no prey ("ghost mode" of the game's debug menu). Zombies that
-- are around when it begins, and any that turn up while it lasts, are taken out of the world for good: only for saves made
-- for testing. seen: the test is about the player being seen, no ghost mode then. The ghost mode is put back afterwards, and before every save, so that it never stays in one.

require "ThoseWhoRemain/Journal"

local T = ThoseWhoRemain
local Q = { SWEEP_MS = 300, SCENES = { "SelfTest", "Scene", "Sweep", "Rummage", "Eyes", "Lineup", "Bench" } }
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
    Q.on = { ours = {}, removed = 0, ghost = player:isGhostMode(), seen = seen, nextSweep = 0 }
    Q.tick()
    T.log(string.format("quiet: %d zombies around taken away, %s", Q.on.removed, seen and "the player can be seen" or "none sees the player"))
end

function Q.stop()
    local on = Q.on
    if not on then return end
    Q.on = nil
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

Events.OnTick.Add(function() if T.running then Q.tick() end end)
Events.OnGameStart.Add(function() Q.on = nil end)
Events.OnSave.Add(function()
    local player = Q.on and getSpecificPlayer(0)
    if player then
        player:setGhostMode(Q.on.ghost)
        Q.on.nextSweep = getTimestampMs() + Q.SWEEP_MS
    end
end)
