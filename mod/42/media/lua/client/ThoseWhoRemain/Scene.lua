-- One click, and it can be watched: an NPC before a house, four that run at it from the other side, nobody else about.
-- The player is put where it can be seen from, no zombie minds them, and they say what happens. Ends by itself.

require "ThoseWhoRemain/People"
require "ThoseWhoRemain/Quiet"
require "ThoseWhoRemain/SelfTest"

local T = ThoseWhoRemain
local C = {
    HOUSES = 45,            -- tiles around the player
    RUNNERS = 4,
    FROM = { 11, 15 },      -- they start so far from the NPC
    WATCH = { 4, 8 },       -- the player so far from it
    READY = 4,              -- s to look around before they come
    SIC = 3,                -- s for them to get on its track; from then on they are on their own
    LONGEST = 300,
}
T.Scene = C

local function say(key)
    T.log("scene: " .. key)
    getSpecificPlayer(0):Say(getText("IGUI_TWR_Scene" .. key))
end

-- Its NPC is gone, wherever it is
function C.clear(npc)
    if not npc.removed and RemainNative.isBody(npc.body) then pcall(T.People.remove, npc, "end of the scene") end
    for i = #T.Save.stored, 1, -1 do
        if T.Save.stored[i].test then table.remove(T.Save.stored, i) end
    end
end

local function finish(c, why)
    C.running = nil
    C.clear(c.npc)
    for _, zombie in ipairs(c.runners) do T.Quiet.takeAway(zombie) end
    T.Quiet.stop()
    local function did(key) return c.seen[key] and "yes" or "no" end
    C.last = string.format("ran for the house %s, shut the door %s, hid %s, they broke in %s, came back %s", did("Run"), did("Shut"), did("Hide"), did("In"), did("Back"))
    -- It is about hiding: in time, and behind a shut door
    C.verdict = why ~= "stopped" and (c.seen.Hide and c.seen.Shut and not c.seen.Dead and "ok" or "look") or nil
    say("End")
    T.log("=== SCENE done, " .. why .. ": " .. C.last .. " ===")
    T.Journal.flush()
end

function C.start()
    if T.Quiet.busy() then return false end
    local player = getSpecificPlayer(0)
    if not player:getCurrentSquare() then return false end
    T.log("=== SCENE begins: a house and " .. C.RUNNERS .. " that run ===")
    T.Quiet.start()
    local front
    for _, d in ipairs(RemainNative.fronts(player, math.min(C.HOUSES, T.People.FAR_TILES - 15), false)) do
        if not front or d.gap < front.gap then front = d end
    end
    local npc = front and T.People.spawn(front.start)
    if not npc then
        say("NoHouse")
        T.Quiet.stop()
        return false
    end
    npc.test, npc.wits, npc.nerve = true, true, 1
    local x, y, z = front.outside:getX() + 0.5, front.outside:getY() + 0.5, front.outside:getZ()
    local around, sx, sy = T.SelfTest.squareAround, front.start:getX() + 0.5, front.start:getY() + 0.5
    -- They come from beyond it, seen from the door
    local from = around(sx, sy, z, C.FROM, nil, function(a, b) return (a - x) * (a - x) + (b - y) * (b - y) end)
    local seat = from and around(sx, sy, z, C.WATCH, nil, function(a, b) return (a - from:getX()) * (a - from:getX()) + (b - from:getY()) * (b - from:getY()) end)
    if seat then player:teleportTo(seat:getX(), seat:getY(), z) end
    C.running = { npc = npc, from = from or front.start, runners = {}, seen = {}, seconds = 0, at = getTimestampMs() }
    T.log(string.format("scene: the door at %d,%d, they come from %d,%d", front.outside:getX(), front.outside:getY(), C.running.from:getX(), C.running.from:getY()), npc)
    say("Ready")
    return true
end

function C.stop()
    if C.running then finish(C.running, "stopped") end
end

local function release(c)
    for x = -1, 1 do
        for y = -1, 1 do
            local s = getCell():getGridSquare(c.from:getX() + x, c.from:getY() + y, c.from:getZ())
            if #c.runners < C.RUNNERS and s and s:isFree(false) then
                local made = addZombiesInOutfit(s:getX(), s:getY(), s:getZ(), 1, nil, nil)
                if made and made:size() > 0 then
                    made:get(0):doSprinter()
                    table.insert(c.runners, T.Quiet.keep(made:get(0)))
                end
            end
        end
    end
    say("Go")
end

-- Too far away it waits outside the world, and is in nobody's list
local function here(npc)
    for _, other in ipairs(T.people) do
        if other == npc then return true end
    end
    return false
end
C.here = here

local function first(c, key)
    if c.seen[key] then return end
    c.seen[key] = true
    say(key)
end

local STAGES = { run = "Run", listen = "Shut", hide = "Hide" }

function C.tick()
    local c = C.running
    if not c then return end
    local now = getTimestampMs()
    local passed = math.min(250, now - c.at) / 1000
    c.at = now
    if getGameSpeed() == 0 then return end
    c.seconds = c.seconds + passed * getGameTime():getTrueMultiplier()
    local npc = c.npc
    if npc.removed or not here(npc) then return finish(c, "the NPC is gone") end
    if npc.dead or npc.body:isDead() then
        first(c, "Dead")
        return finish(c, "it died")
    end
    if c.seconds < C.READY then return T.Quiet.atMost(1) end
    if #c.runners == 0 then
        release(c)
        if #c.runners == 0 then return finish(c, "no zombie could be made") end
    end
    if c.seconds < C.READY + C.SIC then
        for _, zombie in ipairs(c.runners) do
            if not zombie:isDead() and zombie:getTarget() ~= npc.body then RemainNative.sic(zombie, npc.body) end
        end
    end
    local o = npc.order
    local s = o.shelter
    local key = s and STAGES[s.stage]
    if key == "Shut" and s.door and s.door:IsOpen() then key = "Open" end
    if key then first(c, key) end
    -- The waiting may be shortened, but not what happens then
    T.Quiet.atMost(key == "Hide" and not s.intruder and 2 or 1)
    if npc.breached then first(c, "In") end
    if o.kind == "fight" then first(c, "Fight") end
    if o.kind == "go" and (c.seen.Hide or c.seen.In) then first(c, "Back") end
    if c.seen.Back and o.kind == "hold" and not o.backAt then return finish(c, "it is back") end
    if c.seen.Back and o.kind == "flee" then return finish(c, "it went back, and they were still there") end
    if c.seconds > C.LONGEST then finish(c, "time is up") end
end

Events.OnTick.Add(function() if T.running then C.tick() end end)
Events.OnGameStart.Add(function() C.running, C.last, C.verdict = nil, nil, nil end)
