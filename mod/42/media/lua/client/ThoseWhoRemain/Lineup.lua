-- To look at them: a row of NPCs in front of the player, as they are in the first month, and with every further click as they
-- are at the next stage (Stage.lua). Above their heads: who they were. After the last stage all is as before; none of them stays.

require "ThoseWhoRemain/People"
require "ThoseWhoRemain/Quiet"
require "ThoseWhoRemain/SelfTest"
require "ThoseWhoRemain/Scene"
require "ThoseWhoRemain/Eyes"

local T = ThoseWhoRemain
local U = {
    MANY = 7,
    STAGES = 4,
    AWAY = 3,               -- tiles up the screen from the player
    EVERY = 150,            -- ms between two of them: not all in one frame
    TELLS = 9000,           -- ms until they say it again
    LONGEST = 600000,       -- ms, for one stage
}
T.Lineup = U

local function clear(c)
    for _, npc in ipairs(c.people) do T.Scene.clear(npc) end
    c.people, c.used = {}, {}
end

local function finish(c, why)
    U.running = nil
    clear(c)
    T.Quiet.stop()
    getSpecificPlayer(0):Say(getText("IGUI_TWR_LineupEnd"))
    T.log("=== LINEUP done, " .. why .. " ===")
    T.Journal.flush()
end

local function next(c)
    clear(c)
    c.stage, c.made, c.failed, c.nextAt, c.since = c.stage + 1, 0, 0, 0, getTimestampMs()
    T.log("lineup: stage " .. c.stage)
    getSpecificPlayer(0):Say(getText("IGUI_TWR_LineupStage" .. c.stage))
end

-- The row goes from left to right on the screen; where there is no room, the next best place
local function place(c, i)
    local k = i - (U.MANY + 1) / 2
    local x, y = c.x - U.AWAY + k, c.y - U.AWAY - k
    return T.SelfTest.squareAround(x, y, c.z, { 0, 3 }, c.room, function(sx, sy, square)
        return not c.used[square] and T.People.distance(getSpecificPlayer(0), sx, sy) > 1.5 and -((sx - x) ^ 2 + (sy - y) ^ 2) or nil
    end)
end

local function tell(npc) npc.body:addLineChatElement(getText("IGUI_TWR_Past_" .. npc.past)) end

local function make(c, now)
    c.made, c.nextAt = c.made + 1, now + U.EVERY
    local square = place(c, c.made)
    T.Stage.force = c.stage
    local ok, npc = pcall(function() return square and T.People.spawn(square) end)
    T.Stage.force = nil
    if not ok or not npc then
        c.failed = c.failed + 1
        T.log("lineup: " .. (ok and "no room for one of them" or "ERROR " .. tostring(npc)))
        return
    end
    c.used[square] = true
    npc.test = true
    table.insert(c.people, npc)
    npc.body:faceLocationF(npc.body:getX() + 5, npc.body:getY() + 5)
    if npc.past then tell(npc) end
end

-- The button: begins, goes on to the next stage, and ends
function U.click()
    local c = U.running
    if c then
        if c.stage >= U.STAGES then finish(c, "all stages shown") else next(c) end
        return true
    end
    if T.Sweep.running or T.Eyes.running or T.Scene.running or T.SelfTest.running or T.Bench.running then return false end
    local player = getSpecificPlayer(0)
    local here = player:getCurrentSquare()
    if not here then return false end
    T.log("=== LINEUP begins ===")
    T.Quiet.start()
    c = { stage = 0, people = {}, used = {}, x = player:getX(), y = player:getY(), z = here:getZ(), room = here:getRoom() }
    U.running = c
    next(c)
    return true
end

function U.stop()
    if U.running then finish(U.running, "stopped") end
end

function U.tick()
    local c, now = U.running, getTimestampMs()
    if not c then return end
    if c.made < U.MANY then
        if now >= c.nextAt then make(c, now) end
        c.tellAt = now + U.TELLS
    elseif now >= c.tellAt then
        c.tellAt = now + U.TELLS
        for _, npc in ipairs(c.people) do
            if npc.past and T.Scene.here(npc) and not npc.body:isDead() then tell(npc) end
        end
    end
    if now - c.since > U.LONGEST then finish(c, "time is up") end
end

Events.OnTick.Add(function() if T.running then U.tick() end end)
Events.OnGameStart.Add(function() U.running, T.Stage.force = nil, nil end)
