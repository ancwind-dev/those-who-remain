-- One click: an NPC with its back to the player, in the open, no zombies about. The player walks around it, sneaks, runs,
-- hides behind a house, and their character says what the NPC has noticed; a mark on the ground shows where it takes the
-- player to be: red while it sees them, yellow when it only remembers. It attacks when told to, or struck. Ends by the button.

require "ThoseWhoRemain/People"
require "ThoseWhoRemain/Quiet"
require "ThoseWhoRemain/SelfTest"
require "ThoseWhoRemain/Scene"

local T = ThoseWhoRemain
local E = {
    FROM = { 12, 17 },      -- tiles between them
    LONGEST = 300,          -- s
    SAY = 1,                -- s between two things said; what is over by then is not said
}
T.Eyes = E

local WORDS = { glimpse = "Glimpse", heard = "Heard", sees = "Sees", lost = "Lost", calm = "Calm" }

local function say(key)
    T.log("eyes: " .. key)
    getSpecificPlayer(0):Say(getText("IGUI_TWR_Eyes" .. key))
end

local function finish(c, why)
    E.running = nil
    T.Scene.clear(c.npc)
    T.Quiet.stop()
    local n = c.times
    E.last = string.format("saw the player %d times, first after %s, lost them %d times, heard them %d times, noticed something %d times",
        n.sees or 0, c.first and string.format("%.0f s", c.first) or "-", n.lost or 0, n.heard or 0, n.glimpse or 0)
    say("End")
    T.log("=== EYES done, " .. why .. ": " .. E.last .. " ===")
    T.Journal.flush()
end

function E.start()
    if E.running or T.Scene.running or T.SelfTest.running or T.Bench.running then return false end
    local player = getSpecificPlayer(0)
    local here = player:getCurrentSquare()
    if not here then return false end
    T.log("=== EYES begins: what an NPC sees and hears of the player ===")
    local x, y = player:getX(), player:getY()
    local place = T.SelfTest.squareAround(x, y, here:getZ(), E.FROM, here:getRoom(), function(_, _, square)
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
    E.running = { npc = npc, times = {}, seconds = 0, saidAt = 0, at = getTimestampMs() }
    say("Ready")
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
    if stage and stage ~= c.said and c.seconds - c.saidAt > E.SAY then
        c.said, c.saidAt = stage, c.seconds
        say(WORDS[stage])
    end
    if c.seconds > E.LONGEST then finish(c, "time is up") end
end

Events.OnTick.Add(function() if T.running then E.tick() end end)
Events.OnGameStart.Add(function() E.running, E.last = nil, nil end)
