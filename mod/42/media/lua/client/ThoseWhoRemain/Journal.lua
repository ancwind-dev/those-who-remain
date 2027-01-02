-- The journal: the story of every NPC, written to be read afterwards, when nobody can look at the screen any more.
-- %USERPROFILE%\Zomboid\mod_storage\thosewhoremain\journal_<1..30>.txt (the game gives each mod its own
-- folder), a new one each session, the oldest is overwritten.
--   T.log   what matters: marked with *, also goes to console.txt
--   T.note  everything else: the journal only
--   J.fact  how things stand: only when it is not what was written the last time
--   ODD ... the mod itself finds something strange about what an NPC does (Watch.lua): marked with ?
-- Write down changes and reasons, not repetitions. Lines that begin with PROBLEM, WARN or ERROR (a failed test is one too) are marked with ! and are
-- what to look for. The story without the details: every line that does not begin with a space.

require "ThoseWhoRemain/Core"

local T = ThoseWhoRemain
local J = {
    FOLDER = "Zomboid/mod_storage/thosewhoremain/",
    SLOTS = 30,             -- a run of seven days takes many sessions, and the first shall still be there at the end
    FLUSH_MS = 1000,        -- the file is closed after every write, so a crash loses a second at most; a problem is written at once
    FLUSH_LINES = 500,      -- ... or so many wait
    MAX_LINES = 150000,     -- about 20 MB; from here on only what matters ...
    MAX_ALL = 200000,       -- ... and here it ends
    MAX_WAITING = 2000,     -- lines kept while the file cannot be written
    RECENT = 400,           -- lines kept for the debug window
    NAME = 16,
    recent = {},
    pending = {},
    lines = 0,
    problems = 0,
    odd = 0,
    marks = 0,
    serial = 0,             -- grows with every line: tells the window there is something new
}
T.Journal = J

local function isProblem(text)
    return text:find("^PROBLEM") ~= nil or text:find("^WARN") ~= nil or text:find("^ERROR") ~= nil
end

-- When: real seconds since the start, and the game's calendar (its months and days begin with 0)
function J.now()
    local time = getGameTime()
    return { seconds = (getTimestampMs() - (J.startedAt or getTimestampMs())) / 1000, month = time:getMonth() + 1, day = time:getDay() + 1,
        hour = time:getHour(), minute = time:getMinutes(), year = time:getYear() }
end

function J.stamp(at)
    return string.format("%02d-%02d %02d:%02d %8.2f", at.month, at.day, at.hour, at.minute, at.seconds)
end

local function padded(name)
    return name .. string.rep(" ", math.max(0, J.NAME - #name))
end

function J.line(entry)
    return entry.mark .. " " .. J.stamp(entry.at) .. " | " .. padded(entry.who or "-") .. " | " .. entry.text
        .. (entry.times > 1 and "  (x" .. entry.times .. ")" or "")
end

-- Only words are kept here, the line is made of them when it is written or shown
local function add(npc, text, matters)
    -- The game's own things without their module; those of other mods keep it
    text = tostring(text):gsub("^Base%.", ""):gsub("([^%w_])Base%.", "%1")
    -- The name only: hundreds of lines are kept, and an NPC in one of them would hold its removed body in the memory
    local who = npc and npc.name
    local problem, odd = isProblem(text), text:find("^ODD ") ~= nil
    if problem then J.problems = J.problems + 1 end
    if odd then J.odd = J.odd + 1 end
    if J.heard and npc then J.heard(npc, text) end
    J.serial = J.serial + 1
    local last = J.recent[#J.recent]
    if last and last.waits and last.who == who and last.text == text then
        last.times, last.serial = last.times + 1, J.serial
        return
    end
    local entry = { who = who, text = text, at = J.now(), problem = problem, odd = odd, matters = matters, mark = problem and "!" or odd and "?" or matters and "*" or " ",
        times = 1, serial = J.serial }
    table.insert(J.recent, entry)
    -- Not one by one: each time all the others move up
    if #J.recent > J.RECENT * 1.5 then
        local kept = {}
        for i = #J.recent - J.RECENT + 1, #J.recent do table.insert(kept, J.recent[i]) end
        J.recent = kept
    end
    if not J.file or J.lines >= J.MAX_ALL or J.lines >= J.MAX_LINES and entry.mark == " " or #J.pending >= J.MAX_WAITING then return end
    J.lines = J.lines + 1
    entry.waits = true
    table.insert(J.pending, entry)
    if J.lines == J.MAX_LINES then T.log("the journal is nearly full: from here on only what matters") end
    if problem or #J.pending % J.FLUSH_LINES == 0 then J.flush() end
end

function T.note(npc, text)
    add(npc, text, false)
end

function T.log(text, npc)
    print("[TWR] " .. (npc and (npc.name .. ": ") or "") .. tostring(text))
    add(npc, text, true)
end

function J.fact(npc, what, text)
    npc.facts = npc.facts or {}
    if npc.facts[what] == text then return end
    npc.facts[what] = text
    add(npc, what .. ": " .. text, false)
end

function J.flush()
    if not J.file or #J.pending == 0 then return end
    local writer = getModStorage():appender(J.file)
    if not writer then return end       -- the next time
    local out = {}
    for _, entry in ipairs(J.pending) do
        local at = entry.at
        local date = string.format("%d-%02d-%02d", at.year, at.month, at.day)
        if date ~= J.date then
            J.date = date
            table.insert(out, "")
            table.insert(out, "======== " .. date .. " " .. string.rep("=", 60))
        end
        table.insert(out, J.line(entry))
        entry.waits = nil
    end
    J.pending = {}
    writer:write(table.concat(out, "\r\n") .. "\r\n")
    writer:close()
end

local function nextSlot()
    local name = "journal_slot.txt"
    local slot = 0
    local reader = getModStorage():reader(name)
    if reader then
        slot = tonumber(reader:readLine() or "") or 0
        reader:close()
    end
    slot = slot % J.SLOTS + 1
    local writer = getModStorage():writer(name)
    writer:write(string.format("%d", slot))
    writer:close()
    return slot
end

local function modList()
    local mods, out = getActivatedMods(), {}
    for i = 0, mods:size() - 1 do table.insert(out, tostring(mods:get(i))) end
    return table.concat(out, ", ")
end

function J.start()
    J.recent, J.pending, J.lines, J.problems, J.odd, J.marks, J.date = {}, {}, 0, 0, 0, 0, nil
    J.startedAt = getTimestampMs()
    J.nextFlush = 0
    local ok, slot = pcall(nextSlot)
    if not ok then
        J.file, J.slot = nil, nil
        T.log("WARN no journal file: " .. tostring(slot))
        return
    end
    J.file = string.format("journal_%d.txt", slot)
    local writer = getModStorage():writer(J.file)   -- empties what the slot held
    writer:write("Those Who Remain, the journal. ! a problem, ? something odd, * what matters, the rest are details\r\n"
        .. "Columns: mark, date and clock in the game, real seconds | who | what\r\n")
    writer:close()
    J.slot = slot
    T.log("journal: " .. J.FOLDER .. J.file)
    T.note(nil, "save: " .. tostring(getWorld():getWorld()))
    T.note(nil, "PZ_Optimization: " .. (RemainNative and RemainNative.pzopt() or "?"))
    T.note(nil, "game " .. getCore():getVersion() .. ", debug " .. tostring(getDebug()) .. ", mods: " .. modList())
end

local function tick()
    if not J.file then return end
    local now = getTimestampMs()
    if now < J.nextFlush then return end
    J.nextFlush = now + J.FLUSH_MS
    J.flush()
end

-- First among our handlers: the others already write
Events.OnGameStart.Add(function()
    J.start()
    local problem = T.problem()
    if problem then
        T.log("WARN off: " .. problem .. (RemainNative and (" " .. tostring(RemainNative.startError())) or ""))
    else
        T.log("ready, version " .. tostring(RemainNative.version()))
        local wrong = RemainNative.patchProblems()
        if wrong ~= "" then T.log("WARN patches: " .. wrong) end
    end
end)
Events.OnTick.Add(tick)
