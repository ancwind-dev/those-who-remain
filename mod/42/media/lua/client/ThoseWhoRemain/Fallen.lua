-- One click, and it can be watched: an NPC with a poor knife has just killed somebody, and there are three dead before it. The one
-- it has fought: an axe beside him, on his back a bag with food, bandages and something heavy that nobody carries about. A zombie with a pistol in its holster.
-- And a zombie with nothing to be seen on it, which it has to leave alone (Remains.lua). Ends by itself; the dead and their things are gone then.

require "ThoseWhoRemain/People"
require "ThoseWhoRemain/Quiet"
require "ThoseWhoRemain/SelfTest"
require "ThoseWhoRemain/Rummage"
require "ThoseWhoRemain/Remains"

local T = ThoseWhoRemain
local F = {
    START = { 3, 12 },      -- tiles from the player
    OFF = { 4, 7 },         -- the one it has killed, from the NPC
    APART = { 2, 5 },       -- the zombies from that one
    AXE = "Base.Axe", BAG = "Base.Bag_Schoolbag", GUN = "Base.Pistol", HOLSTER = "Holster Right",
    IN_BAG = { "Base.Bandage", "Base.Bandage", "Base.Bandage", "Base.Crisps", "Base.Crisps", "Base.Crisps" },
    HEAVY = "Base.CarBattery1",
    OUTFIT = "Generic01",   -- without a bag
    READY = 3,              -- s
    FALLING = 25,           -- s until all of them have to lie there
    IDLE = 9,               -- s without anything to do: it is through
    LONGEST = 150,
}
T.Fallen = F

local function say(key, ...) T.Quiet.say("Fallen", key, ...) end

local function verdict(c)
    local body = c.npc.body
    local mine, got, missed = body:getInventory(), {}, {}
    local function tell(name, good) table.insert(good and got or missed, name) end
    tell("axe", c.axe:getContainer() == mine)
    tell("backpack", body:getClothingItem_Back() == c.bag)
    tell("pistol", c.gun:getContainer() == mine)
    c.n, c.touched = #got, c.bare ~= nil and T.Remains.searched(c.npc, c.bare)
    F.last = string.format("has %s; missed: %s; the heavy thing %s; the bare zombie %s; %.0f s", #got > 0 and table.concat(got, ", ") or "nothing", #missed > 0 and table.concat(missed, ", ") or "none",
        c.heavy:getContainer() == c.bag:getInventory() and "is still in the bag" or "was left", c.touched and "was searched as well" or "was left alone", c.seconds)
    return #missed == 0 and not c.touched and "ok" or "look"
end

local function finish(c, why)
    F.running = nil
    local npc = c.npc
    F.verdict = nil
    if c.lie then
        local result = verdict(c)
        if why ~= "stopped" then F.verdict = result end
        F.brief = getText("IGUI_TWR_FallenBrief", string.format("%d", c.n))
    else
        F.last = "the dead did not lie there"
        if why ~= "stopped" then F.verdict = "look" end
    end
    -- What lay here before goes back, all that is of this scene goes
    local theirs = {}
    for _, h in ipairs(npc.haul or {}) do if h.square then theirs[h.item] = true end end
    theirs[c.axe] = nil
    local good, err = pcall(T.Loot.putBack, npc)
    if not good then T.log("ERROR could not put it back: " .. tostring(err)) end
    T.Loot.pickUp(c.axe)
    for item in pairs(npc.leftLying or {}) do if not theirs[item] then T.Loot.pickUp(item) end end
    for _, dead in ipairs(c.corpses) do if dead:getSquare() then dead:getSquare():removeCorpse(dead, false) end end
    T.Quiet.clear(npc)
    T.Quiet.clear(c.victim)
    for _, z in ipairs(c.zombies) do if not z:isDead() then T.Quiet.takeAway(z) end end
    T.Quiet.stop()
    say("End")
    T.log("=== FALLEN done, " .. why .. ": " .. F.last .. " ===")
    T.Journal.flush()
end

local function zombie(square)
    local made = addZombiesInOutfit(square:getX(), square:getY(), square:getZ(), 1, F.OUTFIT, nil)
    local z = made and made:size() > 0 and made:get(0) or nil
    if not z then return nil end
    T.Quiet.keep(z)
    z:setUseless(true)
    z:clearAttachedItems()
    return z
end

-- Places for the three of them, all to be seen from where it stands
local function places(npc)
    local body, used, found = npc.body, {}, {}
    local function free(x, y, square)
        for s in pairs(used) do if math.abs(s:getX() - square:getX()) < 2 and math.abs(s:getY() - square:getY()) < 2 then return nil end end
        return T.gapTo(body, square) > 2 and RemainNative.overlooks(body, square) and ZombRand(1000) or nil
    end
    local x, y, range = body:getX(), body:getY(), F.OFF
    for i = 1, 3 do
        local s = T.SelfTest.squareAround(x, y, math.floor(body:getZ()), range, body:getCurrentSquare():getRoom(), free)
        if not s then return nil end
        used[s], found[i] = true, s
        if i == 1 then x, y, range = s:getX() + 0.5, s:getY() + 0.5, F.APART end
    end
    return found
end

function F.start()
    if T.Quiet.busy() then return false end
    local player = getSpecificPlayer(0)
    local here = player:getCurrentSquare()
    if not here then return false end
    T.log("=== FALLEN begins: who searches the dead ===")
    T.Quiet.start()
    local start = T.SelfTest.squareAround(player:getX(), player:getY(), here:getZ(), F.START, nil)
    local npc = start and T.People.spawn(start)
    local at = npc and places(npc)
    local victim = at and T.People.spawn(at[1])
    local armed, bare = victim and zombie(at[2]), victim and zombie(at[3])
    if not armed or not bare then
        player:Say(getText("IGUI_TWR_FallenNoRoom"))
        T.log("fallen: no room for it here")
        for _, one in ipairs({ npc or false, victim or false }) do if one then T.Quiet.clear(one) end end
        for _, z in ipairs({ armed or false, bare or false }) do if z then T.Quiet.takeAway(z) end end
        T.Quiet.stop()
        return false
    end
    npc.test, npc.nerve, victim.test = true, 1, true        -- no wits yet: it would see to the zombies
    npc.goesAt = T.People.now() + 1000 * F.LONGEST * 10       -- no houses now
    T.Rummage.strip(npc, T.Rummage.KNIFE)
    local axe = T.Rummage.strip(victim, F.AXE)
    local bag, gun = victim.body:getInventory():AddItem(F.BAG), instanceItem(F.GUN)
    RemainNative.putOn(victim.body, bag)
    for _, name in ipairs(F.IN_BAG) do bag:getInventory():AddItem(name) end
    local heavy = bag:getInventory():AddItem(F.HEAVY)
    gun:setContainsClip(true)
    gun:setCurrentAmmoCount(gun:getMaxAmmo())
    gun:setRoundChambered(true)
    armed:setAttachedItem(F.HOLSTER, gun)
    npc.body:faceLocationF(at[1]:getX() + 0.5, at[1]:getY() + 0.5)
    F.running = { npc = npc, victim = victim, zombies = { armed, bare }, at = getTimestampMs(), places = at, seconds = 0, corpses = {}, axe = axe, bag = bag, gun = gun, heavy = heavy }
    T.log(string.format("fallen: the one it has killed at %d,%d, the zombie with a pistol at %d,%d, the one without anything at %d,%d", at[1]:getX(), at[1]:getY(), at[2]:getX(), at[2]:getY(),
        at[3]:getX(), at[3]:getY()), npc)
    say("Go")
    return true
end

function F.stop()
    if F.running then finish(F.running, "stopped") end
end

-- All that lie around here
local function bodies(c, does)
    local seen = {}
    for _, at in ipairs(c.places) do
        for x = at:getX() - 2, at:getX() + 2 do
            for y = at:getY() - 2, at:getY() + 2 do
                local s = getCell():getGridSquare(x, y, at:getZ())
                local all = s and s:getDeadBodys()
                for i = 0, all and all:size() - 1 or -1 do
                    local dead = all:get(i)
                    if not seen[dead] then
                        seen[dead] = true
                        does(dead)
                    end
                end
            end
        end
    end
end

-- The one it has killed, as soon as all three have come to lie here
local function lie(c)
    local one
    c.corpses, c.bare = {}, nil
    bodies(c, function(dead)
        local box = dead:getContainer()
        if c.before[dead] or not box then return end
        table.insert(c.corpses, dead)
        if box:contains(c.bag) then one = dead elseif not box:contains(c.gun) then c.bare = dead end
    end)
    return #c.corpses == 3 and c.bare and one
end

function F.tick()
    local c = F.running
    if not c or not T.Quiet.clock(c) then return end
    T.Quiet.atMost(2)
    local npc = c.npc
    local lost = T.Quiet.lost(npc)
    if lost then return finish(c, lost) end
    if not c.killed then
        if c.seconds < F.READY then return end
        c.killed, c.before = true, {}
        bodies(c, function(dead) c.before[dead] = true end)
        c.victim.body:Kill(npc.body)
        for _, z in ipairs(c.zombies) do z:Kill(npc.body) end
        return
    end
    if not c.lie then
        c.lie = lie(c)
        if not c.lie then
            if c.seconds > F.READY + F.FALLING then finish(c, "only " .. #c.corpses .. " of them lie there") end
            return
        end
        T.log("fallen: all three lie there", npc)
        npc.wits, npc.loots = true, true
        T.Remains.won(npc, c.lie)
    end
    if npc.order.kind ~= "hold" or T.People.busy(npc) or npc.turns or not npc.lastStrip then c.idle = c.seconds end
    if c.seconds - c.idle > F.IDLE then return finish(c, "it is through") end
    if c.seconds > F.LONGEST then finish(c, "time is up") end
end

Events.OnTick.Add(function() if T.running then F.tick() end end)
Events.OnGameStart.Add(function() F.running, F.last, F.verdict, F.brief = nil, nil, nil, nil end)
