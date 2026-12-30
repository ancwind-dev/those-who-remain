-- The zombies' own log, next to the journal and with the same number: zombies_<1..30>.txt. Only with -debug.
-- What is written comes from Watch.java, here it only gets its time and its file.

require "ThoseWhoRemain/Journal"

local T = ThoseWhoRemain
local Z = {
    LOOK_MS = 250,
    FLUSH_MS = 1000,
    MAX_LINES = 100000,
}
T.Zombies = Z

local function flush()
    if #Z.pending == 0 then return end
    local writer = getModStorage():appender(Z.file)
    if not writer then return end
    writer:write(table.concat(Z.pending, "\r\n") .. "\r\n")
    writer:close()
    Z.pending = {}
end

function Z.start()
    Z.started = true
    Z.file, Z.pending, Z.lines, Z.nextLook, Z.nextFlush = nil, {}, 0, 0, 0
    if not getDebug() or not T.Journal.slot or T.problem() then return end
    local name = string.format("zombies_%d.txt", T.Journal.slot)
    local writer = getModStorage():writer(name)
    if not writer then return end
    writer:write("Those Who Remain, the zombies within 30 tiles of the player or an NPC. Every change once\r\n"
        .. "Columns: date and clock in the game, real seconds | zombie and our hand in it | place: what it does and whom it wants\r\n"
        .. "Our hand: - we never touched it, s it was let look at an NPC, n it has hunted an NPC. To look for: STUCK, PROBLEM\r\n")
    writer:close()
    Z.file = name
    T.note(nil, "zombies: " .. T.Journal.FOLDER .. name)
end

function Z.tick()
    if not Z.started then Z.start() end
    if not Z.file or getGameSpeed() == 0 then return end
    local now = getTimestampMs()
    if now >= Z.nextLook then
        Z.nextLook = now + Z.LOOK_MS
        RemainNative.watch()
        local at = T.Journal.now()
        local line = RemainNative.takeZombie()
        while line do
            if Z.lines < Z.MAX_LINES and #Z.pending < 5000 then
                Z.lines = Z.lines + 1
                table.insert(Z.pending, T.Journal.stamp(at) .. " | " .. line)
            end
            line = RemainNative.takeZombie()
        end
    end
    if now >= Z.nextFlush then
        Z.nextFlush = now + Z.FLUSH_MS
        flush()
    end
end

-- Begins with the first tick: by then the journal has its number, whoever was loaded first
Events.OnGameStart.Add(function() Z.started = false end)
Events.OnTick.Add(function() if T.running then Z.tick() end end)
