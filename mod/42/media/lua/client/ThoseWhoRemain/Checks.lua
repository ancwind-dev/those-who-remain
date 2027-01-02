-- All there is to try out, in one list for the debug window: what runs by itself and says afterwards whether it was all right,
-- and what somebody has to watch. T.Checks.all() runs all of the first kind, one after the other, each from the place where
-- the player stood when it began: nobody has to sit by. The journal gets one line for each, and a summary.

require "ThoseWhoRemain/SelfTest"
require "ThoseWhoRemain/Scene"
require "ThoseWhoRemain/Sweep"
require "ThoseWhoRemain/Rummage"
require "ThoseWhoRemain/Fallen"
require "ThoseWhoRemain/Eyes"
require "ThoseWhoRemain/Lineup"
require "ThoseWhoRemain/Bench"

local T = ThoseWhoRemain
local C = {
    REST_MS = 4000,         -- between two of them: the game lets go of what is gone
    BACK_MS = 500,
    results = {},           -- key -> { verdict: "ok", "look" or "skip", nil when stopped; brief }
}
T.Checks = C

C.LIST = {
    { key = "Test", of = "SelfTest", alone = true },
    { key = "Scene", of = "Scene", alone = true },
    -- Early: those the alarm has called are taken away by the scenes after it
    { key = "RummageAlarm", of = "Rummage", alone = true, with = "alarm" },
    { key = "Sweep", of = "Sweep", alone = true },
    { key = "SweepLocked", of = "Sweep", alone = true, with = "locked" },
    { key = "SweepFloors", of = "Sweep", alone = true, with = "floors" },
    { key = "SweepCellar", of = "Sweep", alone = true, with = "cellar" },
    { key = "SweepCrowd", of = "Sweep", alone = true, with = "crowd" },
    { key = "RummageCalm", of = "Rummage", alone = true, with = "calm" },
    { key = "RummageReady", of = "Rummage", alone = true, with = "ready" },
    { key = "RummageSneak", of = "Rummage", alone = true, with = "sneak" },
    { key = "Fallen", of = "Fallen", alone = true },
    { key = "Bench", of = "Bench", alone = true },
    { key = "Eyes", of = "Eyes" },
    { key = "Meeting", of = "Eyes", with = true },
    { key = "Hurt", of = "Eyes", with = "wounded" },
    { key = "Lineup", of = "Lineup" },
}

local function find(key)
    for _, check in ipairs(C.LIST) do if check.key == key then return check end end
    return nil
end

-- True when this one is going on
function C.runs(check) return C.now == check and T[check.of].running ~= nil end

local function begin(check)
    C.now = nil
    local module = T[check.of]
    module.last, module.verdict, module.brief = nil, nil, nil
    local good, started = pcall(check.of == "Lineup" and module.click or module.start, check.with)
    if not good then T.log("ERROR " .. check.key .. " did not begin: " .. tostring(started)) end
    if good and started then
        C.now = check
        return true
    end
    C.results[check.key] = { verdict = good and "skip" or "look" }
    return false
end

-- The button next to it: begins it or ends it. False: it did not begin
function C.click(key)
    local check = find(key)
    if C.runs(check) then
        if check.of == "Lineup" then return T.Lineup.click() end
        T[check.of].stop()
        return true
    end
    if C.queue or T.Quiet.busy() then return false end
    return begin(check)
end

local function ended(all, why)
    C.queue = nil
    local n, words = { ok = 0, look = 0, skip = 0 }, {}
    for _, key in ipairs(all.done) do
        local verdict = C.results[key] and C.results[key].verdict or "stopped"
        n[verdict] = (n[verdict] or 0) + 1
        table.insert(words, key .. " " .. verdict)
    end
    T.log(string.format("=== ALL CHECKS %s: %d ok, %d to look at, %d could not be held: %s ===", why, n.ok, n.look, n.skip, table.concat(words, ", ")))
    T.Journal.flush()
    getSpecificPlayer(0):Say(getText("IGUI_TWR_AllDone", string.format("%d", n.ok), string.format("%d", n.look), string.format("%d", n.skip)))
end

-- All that runs by itself. Again: stops it
function C.all()
    if C.queue then
        local all = C.queue
        C.queue = nil
        if C.now then T[C.now.of].stop() end
        C.note()
        ended(all, "stopped")
        return true
    end
    if T.Quiet.busy() then return false end
    local p = getSpecificPlayer(0)
    C.queue = { left = {}, done = {}, x = p:getX(), y = p:getY(), z = p:getZ(), nextAt = 0 }
    for _, check in ipairs(C.LIST) do if check.alone then table.insert(C.queue.left, check) end end
    T.log("=== ALL CHECKS begin, " .. #C.queue.left .. " of them ===")
    return true
end

-- What has come of the last one
function C.note()
    local check = C.now
    if not check or T[check.of].running then return end
    C.now = nil
    local module = T[check.of]
    C.results[check.key] = { verdict = module.verdict, brief = module.brief }
    if module.verdict then T.log(string.format("CHECK %s: %s. %s", check.key, module.verdict, tostring(module.last))) end
end

function C.tick()
    C.note()
    local all, now = C.queue, getTimestampMs()
    if not all or T.Quiet.busy() or getGameSpeed() == 0 then
        if all then all.nextAt = now + C.REST_MS end
        return
    end
    if now < all.nextAt then return end
    local player = getSpecificPlayer(0)
    if player:isDead() then return ended(all, "broken off, the player is dead") end
    -- The scenes put the player somewhere else. Until the next moment the game takes them to be there still, on another floor maybe
    if not all.back then
        player:teleportTo(math.floor(all.x), math.floor(all.y), math.floor(all.z))
        all.back, all.nextAt = true, now + C.BACK_MS
        return
    end
    all.back, all.nextAt = nil, now + C.REST_MS
    local check = table.remove(all.left, 1)
    if not check then return ended(all, "done") end
    table.insert(all.done, check.key)
    begin(check)
end

Events.OnTick.Add(function() if T.running then C.tick() end end)
Events.OnGameStart.Add(function() C.results, C.now, C.queue = {}, nil, nil end)
