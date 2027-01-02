-- What do bodies cost? One button in the debug window: 1, 5 and 10 of them walk and run about the player, each time for so
-- many seconds, with nobody there before, between and after, and the journal gets a table. Compare each with the empty
-- stages next to it: the game itself gets slower and faster meanwhile. Stand still outside, away from zombies. A frame
-- time at the limit of frames says nothing; the time spent in our bodies is always right.

require "ThoseWhoRemain/SelfTest"
require "ThoseWhoRemain/Scene"
require "ThoseWhoRemain/Eyes"
require "ThoseWhoRemain/Zombies"

local T = ThoseWhoRemain
local B = {
    SIZES = { 0, 1, 0, 5, 0, 10, 0 },
    SETTLE_MS = 5500,       -- models are loaded, all are on the way; the game keeps the sounds of the removed for 5 s
    MEASURE_MS = 6000,
    LEAVE_MS = 8000,        -- at the end: until the game has let the last ones go (their sounds 5 s, our Java 3 s),
    COLLECT_MS = 5000,      -- then the memory is cleaned, and no removed body may be left in it. Before the beginning too:
                            -- what other scenes have left behind is not ours
    KEPT = 6,               -- but for so many: scratch lists of the game name the last few until it writes over them
    ROOM = { 2, 9 },        -- they stay so many tiles about the player
}
T.Bench = B

local function wander(b)
    for i, npc in ipairs(b.people) do
        if npc.order.kind == "hold" and not npc.dead and RemainNative.isBody(npc.body) then
            local square = T.SelfTest.squareAround(b.x, b.y, b.z, B.ROOM, b.room)
            if square then T.People.go(npc, square, i % 2 == 0 and "run" or "walk") end
        end
    end
end

local function clear(b)
    for _, npc in ipairs(b.people) do
        if not npc.removed and RemainNative.isBody(npc.body) then T.People.remove(npc, "measured") end
    end
    b.people = {}
end

local function finish(why)
    local b = B.running
    B.running = nil
    pcall(RemainNative.measureEnd)
    local ok, err = pcall(clear, b)
    if not ok then T.log("PROBLEM measurement: could not clean up: " .. tostring(err)) end
    for _, line in ipairs(b.table) do T.log("MEASURED " .. line) end
    B.verdict = not why and (b.kept or 0) <= B.KEPT and "ok" or why ~= "by the player" and "look" or nil
    B.last = why or "done"
    T.log("=== MEASUREMENT " .. (why and "stopped: " .. why or "done") .. " ===")
    T.Journal.flush()
    getSpecificPlayer(0):Say(getText(why and "IGUI_TWR_BenchStopped" or "IGUI_TWR_BenchDone"))
end

local function stage(b, now)
    clear(b)
    local wanted = B.SIZES[b.stage]
    for _ = 1, wanted do
        local square = T.SelfTest.squareAround(b.x, b.y, b.z, B.ROOM, b.room)
        local npc = square and T.People.spawn(square)
        if npc then
            npc.test = true
            table.insert(b.people, npc)
            b.removed = b.removed + 1
        end
    end
    if #b.people < wanted then T.log(string.format("PROBLEM measurement: %d bodies of %d", #b.people, wanted)) end
    b.measuring, b.next = false, now + B.SETTLE_MS
end

function B.start()
    if T.Quiet.busy() then return false end
    local player = getSpecificPlayer(0)
    local here = player:getCurrentSquare()
    if not here then return false end
    if #T.people > 0 then
        player:Say(getText("IGUI_TWR_BenchCrowd"))
        return false
    end
    B.running = { stage = 1, before = true, next = getTimestampMs() + B.COLLECT_MS, people = {}, table = {}, removed = 0, x = player:getX(), y = player:getY(), z = math.floor(player:getZ()), room = here:getRoom() }
    T.log(string.format("=== MEASUREMENT begins: PZ_Optimization %s, limit %d fps, %d NPCs and %d zombies here already ===", RemainNative.pzopt(),
        getPerformance():getFramerate(), #T.people, getCell():getZombieList():size()))
    RemainNative.collect()
    return true
end

function B.stop()
    if B.running then finish("by the player") end
end

function B.tick()
    local b = B.running
    if not b then return end
    if getGameSpeed() ~= 1 then return finish("the speed of the game was changed") end
    local now = getTimestampMs()
    wander(b)
    if now < b.next then return end
    if b.before == true then
        b.before = RemainNative.kept()
        T.log(string.format("memory: %d bodies removed earlier are still in it", b.before))
        return stage(b, now)
    end
    if b.leaving then
        RemainNative.collect()
        b.leaving, b.collecting, b.next = nil, true, now + B.COLLECT_MS
        return
    end
    if b.collecting then
        local kept = math.max(0, RemainNative.kept() - b.before)
        b.kept = kept
        T.log(string.format("%s: %d of %d removed bodies stay in the memory after cleaning it", kept > B.KEPT and "WARN memory" or "memory", kept, b.removed))
        return finish()
    end
    if not b.measuring then
        b.measuring, b.next = true, now + B.MEASURE_MS
        RemainNative.measureBegin()
        return
    end
    table.insert(b.table, string.format("%2d bodies: %s | %s", #b.people, RemainNative.measureEnd(), RemainNative.scene()))
    b.stage = b.stage + 1
    if b.stage > #B.SIZES then
        clear(b)
        b.leaving, b.next = true, now + B.LEAVE_MS
        return
    end
    stage(b, now)
end

Events.OnTick.Add(function()
    if not T.running or not B.running then return end
    local ok, err = pcall(B.tick)
    if not ok then finish("ERROR " .. tostring(err)) end
end)
Events.OnGameStart.Add(function() B.running, B.last, B.verdict = nil, nil, nil end)
