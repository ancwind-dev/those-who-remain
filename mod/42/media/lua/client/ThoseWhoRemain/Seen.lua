-- What NPCs have been seen to do in the real game, and what nobody has seen yet: kept over all sessions and saves, in
-- mod_storage\thosewhoremain\seen.txt. It listens to the journal (Journal.lua), so nothing has to be tested for its own sake: one plays,
-- and the list fills by itself. What they only do because the self-test tells them to does not count.

require "ThoseWhoRemain/Journal"

local T = ThoseWhoRemain
local S = {
    FILE = "seen.txt",
    -- says: words in the journal, a pattern. first: these must have come before, from the same one, and none of "but" since.
    -- old: was in the journals before this list began (0.9.2)
    ITEMS = {
        { key = "Won", says = "^won: ", old = true },
        { key = "Foot", says = "^finishing it with the foot", old = true },
        { key = "Next", says = "^the next one, ", old = true },
        { key = "Rush", says = " reaches further than I do", old = true },
        { key = "Shot", says = "^worth a shot", old = true },
        { key = "Loaded", says = " done: .* more, ", old = true },
        { key = "Broke", says = "^my .* broke", old = true },
        { key = "Drawn", says = "^drawn: ", old = true },
        { key = "Picked", says = "^picked up ", old = true },
        { key = "Breath", says = "^out of breath" },
        { key = "Circles", says = "^it gets no nearer than" },
        { key = "Round", says = " stands between us: I go round" },
        { key = "Up", says = "^it is busy beating on something" },
        { key = "GoesUp", says = "^it takes its time, and I can take it on" },
        { key = "Around", says = "^I do not get at it from here" },
        { key = "Bogged", says = "^something is in the way: I do not get beside it" },
        { key = "Noise", says = "^all rooms seen, but there was somebody" },
        { key = "Through", says = "^it beats its way through to me" },
        { key = "Lets", says = "^hit ", first = "I let them get up" },
        { key = "Away", says = "^got away, ", old = true },
        { key = "Hidden", says = "^hidden at ", old = true },
        { key = "Ready", says = "^my gun is ready for them" },
        { key = "Stands", says = "they have broken in and are too near" },
        { key = "Lingers", says = "^I still hear them: I wait" },
        { key = "Bandaged", says = "^bandaged, with", old = true },
        { key = "Enough", says = "^I have had enough", old = true },
        { key = "Slip", says = "not over this fence" },
        { key = "Sees", says = "^I see ", old = true },
        { key = "Hears", says = "^I hear .* away, about", old = true },
        { key = "Lost", says = "^nobody here any more", old = true },
        { key = "Knows", says = "I remember: ", old = true },
        { key = "Watch", says = "^I decide to watch", old = true },
        { key = "Follow", says = "^I decide to follow", old = true },
        { key = "Hide", says = "^I decide to hide", old = true },
        { key = "Leave", says = "^I decide to leave", old = true },
        { key = "Attack", says = "^I decide to attack", old = true },
        { key = "House", says = "^the house is clear", old = true },
        { key = "Window", says = "^window: I am through", old = true },
        { key = "Door", says = "^looked through: ", first = "^the door at .* is locked", but = "by a window then" },
        { key = "Stairs", says = "^to the .*,%-?[1-9]$" },
        { key = "Cellar", says = "^to the .*,%-[1-9]$" },
        { key = "Comes", says = "%-> letting it come", old = true },
        { key = "Again", says = "^back to the house: in again", old = true },
        { key = "Danger", says = "^too many in there for me" },
        { key = "Hurt", says = "^hurt too badly to go on" },
        { key = "Goes", says = "^I need something: " },
        { key = "Calm", says = "^I search it at ease" },
        { key = "Raised", says = "^I search it the weapon raised" },
        { key = "Crouched", says = "^I search it crouched" },
        { key = "Strolls", says = "^no more strolling about" },
        { key = "Took", says = "^took " },
        { key = "Floor", says = "^took .* from the floor" },
        { key = "Startled", says = "^I leave the cupboard: " },
        { key = "Wears", says = "^on my back now: " },
        { key = "Drops", says = "^put down .*I have better" },
        { key = "Unpacks", says = "^unpacked " },
        { key = "Eats", says = "^ate " },
        { key = "Spoils", says = "^I go through the things of" },
        { key = "Corpse", says = "^a dead body, and I lack something" },
        { key = "ZombieBag", says = "^a dead zombie has a" },
        { key = "Robs", says = "^took .* from the body of" },
        { key = "Alarm", says = "^the alarm: out of here" },
        { key = "LastLook", says = "^the alarm, but I need something" },
        { key = "Nearby", says = "^the alarm will call them all here" },
        { key = "Forsakes", says = "^there are still .* too many for me" },
    },
    serial = 0,             -- grows with every change: tells the window
    seen = {},              -- key -> { times, version: of the first time }
}
T.Seen = S

local function save()
    local writer = getModStorage():writer(S.FILE)
    for _, item in ipairs(S.ITEMS) do
        local s = S.seen[item.key]
        if s then writer:write(string.format("%s %d %s\r\n", item.key, s.times, s.version)) end
    end
    writer:close()
    S.unsaved = nil
end

local function load()
    S.seen, S.unsaved, S.serial = {}, nil, S.serial + 1
    local reader = getModStorage():reader(S.FILE)
    if not reader then return end
    local line = reader:readLine()
    while line do
        local key, times, version = line:match("^(%a+) (%d+) (%S+)")
        if key then S.seen[key] = { times = tonumber(times), version = version } end
        line = reader:readLine()
    end
    reader:close()
end

function S.known(item) return item.old or S.seen[item.key] ~= nil end

-- How many of how many
function S.count()
    local n = 0
    for _, item in ipairs(S.ITEMS) do if S.known(item) then n = n + 1 end end
    return n, #S.ITEMS
end

function S.hear(npc, text)
    if npc.test and not npc.wits then return end
    for _, item in ipairs(S.ITEMS) do
        local before = npc.before or {}
        if item.first then
            npc.before = before
            if text:find(item.first) then before[item.key] = true
            elseif item.but and text:find(item.but) then before[item.key] = nil end
        end
        if text:find(item.says) and (not item.first or before[item.key]) then
            before[item.key] = nil
            local s, new = S.seen[item.key], not S.known(item)
            s = s or { times = 0, version = tostring(RemainNative.version()) }
            S.seen[item.key] = s
            s.times, S.unsaved, S.serial = s.times + 1, true, S.serial + 1
            if new then
                T.log("SEEN for the first time: " .. item.key)
                save()
            end
        end
    end
end

T.Journal.heard = function(npc, text)
    local ok, err = pcall(S.hear, npc, text)
    if not ok then
        T.Journal.heard = nil       -- it would say so with every line
        T.log("ERROR while listening: " .. tostring(err))
    end
end

Events.OnGameStart.Add(function()
    local ok, err = pcall(load)
    if not ok then T.log("WARN what has been seen cannot be read: " .. tostring(err)) end
end)
Events.OnSave.Add(function() if S.unsaved then pcall(save) end end)
