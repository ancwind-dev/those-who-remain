-- One click: an NPC with its back to the player, in the open, no zombies about. The player walks around it, sneaks, runs,
-- hides behind a house, and their character says what the NPC has noticed; a mark on the ground shows where it takes the
-- player to be: red while it sees them, yellow when it only remembers. It attacks when told to, or struck. Ends by the button.
-- "Meeting" is the same with a will of its own (Will.lua): what it decides about the player, and why, is said as well. Each
-- time it is somebody of another nature. "Wounded" begins in the middle of it: cut and bleeding it goes for the player at once. It
-- should soon have enough, get away, bandage itself, and know the player again when they come back.

require "ThoseWhoRemain/People"
require "ThoseWhoRemain/Quiet"
require "ThoseWhoRemain/SelfTest"
require "ThoseWhoRemain/Scene"

local T = ThoseWhoRemain
local E = {
    FROM = { 12, 17 },      -- tiles between them
    LONGEST = 300,          -- s
    FAR = { 18, 26 },       -- at a meeting
    NEAR = { 7, 12 },       -- when it attacks at once
    HURT = 30,              -- so much health it has lost by then
    SAY = 1,                -- s between two things said; what is over by then is not said
}
T.Eyes = E

-- How they differ, one after the other. nerve: how much it dares, 1 is normal
local NATURES = {
    { name = "peaceful", nerve = 1, greed = 0, patience = 90000 },
    { name = "greedy and bold", nerve = 1.2, greed = 1, patience = 60000 },
    { name = "greedy and careful", nerve = 0.9, greed = 1, patience = 90000 },
    { name = "timid", nerve = 0.5, greed = 0.5, patience = 90000 },
}
local met = 0

local WORDS = { glimpse = "Glimpse", heard = "Heard", sees = "Sees", lost = "Lost", calm = "Calm" }

local function say(key)
    T.log("eyes: " .. key)
    getSpecificPlayer(0):Say(getText("IGUI_TWR_Eyes" .. key))
end

-- What it has decided, and why, in words
function E.decision(npc)
    local mode, why = T.Will.describe(npc)
    return mode and getText("IGUI_TWR_Will_" .. mode), mode and getText("IGUI_TWR_Why_" .. why), mode
end

local WOUNDED = { name = "wounded", nerve = 1, greed = 1, patience = 60000 }

local function finish(c, why)
    E.running = nil
    -- The wounded one stays, as anybody else would: what it remembers is to be seen later, after a load too
    if c.stays then
        if T.Scene.here(c.npc) and not c.npc.body:isDead() then T.log("stays in the world after the scene", c.npc) end
    else
        T.Scene.clear(c.npc)
    end
    T.Quiet.stop()
    local n = c.times
    E.last = string.format("saw the player %d times, first after %s, lost them %d times, heard them %d times, noticed something %d times",
        n.sees or 0, c.first and string.format("%.0f s", c.first) or "-", n.lost or 0, n.heard or 0, n.glimpse or 0)
    if c.meeting then
        local all = {}
        for _, mode in ipairs({ "watch", "follow", "hide", "leave", "attack" }) do table.insert(all, mode .. " " .. (c.modes[mode] or 0)) end
        if c.npc.bound then table.insert(all, "bandaged " .. c.npc.bound) end
        E.last = c.nature .. ": " .. table.concat(all, ", ") .. "; " .. E.last
    end
    say(c.stays and T.Scene.here(c.npc) and not c.npc.body:isDead() and "Stays" or "End")
    T.log("=== EYES done, " .. why .. ": " .. E.last .. " ===")
    T.Journal.flush()
end

-- meeting: nil, true or "wounded"
function E.start(meeting)
    local wounded = meeting == "wounded"
    if E.running or T.Lineup.running or T.Sweep.running or T.Scene.running or T.SelfTest.running or T.Bench.running then return false end
    local player = getSpecificPlayer(0)
    local here = player:getCurrentSquare()
    if not here then return false end
    T.log(wounded and "=== EYES begins, a wounded one attacks the player ===" or meeting and "=== EYES begins, a meeting: what an NPC makes of the player ===" or "=== EYES begins: what an NPC sees and hears of the player ===")
    local x, y = player:getX(), player:getY()
    local place = T.SelfTest.squareAround(x, y, here:getZ(), wounded and E.NEAR or meeting and E.FAR or E.FROM, here:getRoom(), function(_, _, square)
        return RemainNative.overlooks(player, square) and ZombRand(1000) or nil
    end)
    local npc = place and T.People.spawn(place)
    if not npc then
        say("NoPlace")
        return false
    end
    T.Quiet.start(true)
    npc.test, npc.wits, npc.nerve = true, true, 1
    npc.body:faceLocationF(2 * npc.body:getX() - x, 2 * npc.body:getY() - y)
    if player:isInvisible() then T.log("WARN eyes: the player is invisible, a cheat of the debug mode is on: nobody will see them") end
    local nature
    if meeting then
        if not wounded then met = met % #NATURES + 1 end
        nature = wounded and WOUNDED or NATURES[met]
        npc.free, npc.nerve, npc.nature = true, nature.nerve, nature
        T.log("eyes: this one is " .. nature.name, npc)
    end
    E.running = { npc = npc, meeting = meeting, nature = nature and nature.name, modes = {}, times = {}, seconds = 0, saidAt = 0, at = getTimestampMs() }
    if wounded then
        E.running.stays, npc.test = true, nil
        T.Wounds.cut(npc, E.HURT)
        T.Senses.told(npc, player)
        npc.will = { mode = "attack", why = "things", who = player, at = T.People.now() }
        T.People.fight(npc, player, "my own will")
    end
    say(wounded and "Wounded" or meeting and "Meeting" or "Ready")
    return true
end

function E.stop()
    if E.running then finish(E.running, "stopped") end
end

function E.tick()
    local c = E.running
    if not c then return end
    local now = getTimestampMs()
    local passed = math.min(250, now - c.at) / 1000
    c.at = now
    if getGameSpeed() == 0 then return end
    T.Quiet.atMost(1)
    c.seconds = c.seconds + passed
    local npc = c.npc
    if npc.removed or not T.Scene.here(npc) then return finish(c, "the NPC is gone") end
    if npc.dead or npc.body:isDead() then
        say("Dead")
        return finish(c, "it died")
    end
    T.Senses.show(npc)
    local stage = T.Senses.stage(T.Senses.trace(npc, getSpecificPlayer(0)), T.People.now())
    if stage and stage ~= c.stage then
        c.times[stage] = (c.times[stage] or 0) + 1
        if stage == "sees" then c.first = c.first or c.seconds end
    end
    c.stage = stage
    local bound = npc.bound or 0
    if c.meeting and npc.state == "bandaging" and not c.binding then
        c.binding = true
        say("Binds")
    elseif c.meeting and bound > (c.bound or 0) and T.Wounds.bleeding(npc) == 0 then
        say("Bound")
        c.bound, c.saidAt = bound, c.seconds
    elseif c.binding and npc.state ~= "bandaging" then
        c.binding = nil
    end
    if c.meeting then
        local what, why, mode = E.decision(npc)
        local key = mode and mode .. why
        if key and key ~= c.decided and (not c.saidAt or c.seconds - c.saidAt > E.SAY) then
            if mode ~= c.mode then c.modes[mode] = (c.modes[mode] or 0) + 1 end
            c.decided, c.mode, c.saidAt = key, mode, c.seconds
            getSpecificPlayer(0):Say(what .. ": " .. why)
        elseif not key and c.decided then
            c.decided, c.mode = nil, nil
        end
    elseif stage and stage ~= c.said and c.seconds - c.saidAt > E.SAY then
        c.said, c.saidAt = stage, c.seconds
        say(WORDS[stage])
    end
    if c.seconds > E.LONGEST then finish(c, "time is up") end
end

Events.OnTick.Add(function() if T.running then E.tick() end end)
Events.OnGameStart.Add(function() E.running, E.last = nil, nil end)
