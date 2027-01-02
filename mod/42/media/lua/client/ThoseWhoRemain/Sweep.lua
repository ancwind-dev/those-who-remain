-- One click, and it can be watched: an NPC before a house with a few rooms, somewhere in it some slow zombies, nobody else about. It
-- goes through the house by itself (Clear.lua). No zombie minds the player: they may walk in behind it. They say how
-- far it has got. Ends by itself; the journal says how many rooms it has seen and whether it missed anybody.
-- Kinds, for what hardly ever happens by itself: "locked", the door it stands before is locked and there is another one, or a window;
-- "floors", a house with a floor above; "cellar", one with a basement, and somebody down there; "crowd", so many in one room that it had better get out.

require "ThoseWhoRemain/People"
require "ThoseWhoRemain/Quiet"
require "ThoseWhoRemain/SelfTest"

local T = ThoseWhoRemain
local W = {
    HOUSES = 45,            -- tiles around the player; as far as it goes for a kind of house that is rare
    ROOMS = { 4, 12, 50 },  -- a house with so many rooms, if there is one: see Quiet.front
    ZOMBIES = 3,
    CROWD = 6,
    UNHURT = 90,            -- health: it has come through those without trouble
    DOORS = 3,              -- tiles between two doors at least
    APART = 5,              -- tiles from the door at least
    WATCH = { 4, 8 },
    READY = 3,              -- s
    WAKES = 3,              -- tiles from the door: until then those in the house stay where they are
    LONGEST = 480,
    UNLOCKS = { floors = true, cellar = true },
    HUT = 4,                -- squares: no more than that is no house, but a roof over the stairs to a basement
    DEEP = 2,               -- zombies in the basement, of ZOMBIES
}
T.Sweep = W

local function say(key, ...) T.Quiet.say("Sweep", key, ...) end

-- Did it do what this kind is about? "ok", or "look": something to look at. (To come through is not always possible)
local function judge(c, r, left, out)
    if c.seen.Dead then return "look" end
    -- It got out in time, or had no need to
    if c.variant == "crowd" then
        if c.fled > 0 or r and r.left or left == 0 and not c.hurt then return "ok" end
        return left > 0 and out == left and "skip" or "look"        -- they had gone out before it came
    end
    local all = r and r.seen == r.rooms
    if c.variant == "locked" then return all and c.turned and "ok" or "look" end
    -- Who has wandered out of the house is no concern of its
    return all and left == out and (c.variant ~= "cellar" or c.seen.Down) and "ok" or "look"
end

-- The lock of the scene, not of the house
local function lock(door, on)
    door:setLocked(on)
    door:setLockedByKey(on)
end

-- A noise outside draws them out by a window before the NPC is there (0.10.2: all six). So they sleep until it is at the door. Only those
-- of the scene; and always woken, for the game uses them again as they are
local function sleep(c, on)
    c.asleep = on
    for _, zombie in ipairs(c.zombies) do zombie:setUseless(on) end
end

local function finish(c, why)
    W.running = nil
    sleep(c, false)
    if c.front.lock then pcall(lock, c.front.door, false) end
    if c.front.opened then pcall(lock, c.front.opened, true) end
    for _, door in ipairs(c.front.huts or {}) do pcall(lock, door, true) end
    local left, out = 0, 0
    for i, zombie in ipairs(c.zombies) do
        if not c.killed[i] and not zombie:isDead() then
            left = left + 1
            if T.building(zombie) ~= c.front.building then out = out + 1 end
        end
    end
    local r, body = c.npc.lastHouse, c.npc.body
    c.hurt = body:isDead() or body:getBodyDamage():getOverallBodyHealth() < W.UNHURT or body:getBodyDamage():getNumPartsBitten() > 0
    W.verdict = why ~= "stopped" and judge(c, r, left, out) or nil
    W.last = string.format("%s%s; rooms seen %s, missed: %s; zombies %d, %d left alive, %d of them out of the house; driven away %d times, %.0f s",
        c.variant and c.variant .. ": " or "", r and r.why or "did not finish", r and string.format("%d of %d", r.seen, r.rooms) or "-", r and r.missed ~= "" and r.missed or "none", #c.zombies, left, out, c.fled, c.seconds)
    T.Quiet.clear(c.npc)
    for i, zombie in ipairs(c.zombies) do if not c.killed[i] then T.Quiet.takeAway(zombie) end end
    T.Quiet.stop()
    local killed, all = string.format("%d", #c.zombies - left), string.format("%d", #c.zombies)
    W.brief = getText("IGUI_TWR_SweepBrief", r and string.format("%d", r.seen) or "-", r and string.format("%d", r.rooms) or "-", killed, all)
    say("End", killed, all)
    T.log("=== SWEEP done, " .. why .. ": " .. W.last .. " ===")
    T.Journal.flush()
end

-- Another way in, locked or not: the scene opens it
local function another(player, d)
    for _, other in ipairs(RemainNative.entrances(player, d.building)) do
        if other.door ~= d.door and T.People.distance(other.outside, d.outside:getX(), d.outside:getY()) >= W.DOORS then return other.door end
    end
    return nil
end

local function hut(d) return d.inside:getRoom() ~= nil and d.inside:getRoom():getSquares():size() <= W.HUT end

-- The nearest of those with the right number of rooms, or the nearest of all
local function choose(player, variant)
    -- Those with a floor above are few, and nearly every front door is locked (0.10.0 found none): the scene unlocks it
    local unlocks = W.UNLOCKS[variant] == true
    return T.Quiet.front(player, (unlocks or variant == "locked") and T.People.FAR_TILES or W.HOUSES, unlocks, W.ROOMS, function(d)
        if variant == "cellar" then return not hut(d) and #RemainNative.cellars(d.building) > 0 end
        if variant == "floors" then return d.building:getDef():getMaxLevel() > 0 end
        return variant ~= "locked" or another(player, d) ~= nil
    end)
end

-- Where they wait: each in another room, or all in one
local function places(front, variant)
    if variant == "cellar" then
        local list = {}
        for _, cellar in ipairs(RemainNative.cellars(front.building)) do
            for _, square in ipairs(RemainNative.roomPlaces(cellar, front.inside, 0, W.DEEP - #list)) do table.insert(list, square) end
        end
        for _, square in ipairs(RemainNative.roomPlaces(front.building, front.inside, W.APART, W.ZOMBIES - #list)) do table.insert(list, square) end
        return list
    end
    if variant ~= "crowd" then return RemainNative.roomPlaces(front.building, front.inside, W.APART, W.ZOMBIES) end
    -- The largest room that is not right behind the door
    local first, used, list = nil, {}, {}
    for _, square in ipairs(RemainNative.roomPlaces(front.building, front.inside, W.APART, front.rooms)) do
        if not first or square:getRoom():getSquares():size() > first:getRoom():getSquares():size() then first = square end
    end
    for _ = 1, first and W.CROWD or 0 do
        local square = T.SelfTest.squareAround(first:getX() + 0.5, first:getY() + 0.5, first:getZ(), { 0, 4 }, first:getRoom(), function(x, y, s)
            return not used[s] and -T.People.distance(first, x - 0.5, y - 0.5) or nil
        end)
        if square then
            used[square] = true
            table.insert(list, square)
        end
    end
    return list
end

local NONE = { locked = { "IGUI_TWR_SweepNoDoors", "two doors that open" }, floors = { "IGUI_TWR_SweepNoFloors", "a floor above" }, cellar = { "IGUI_TWR_SweepNoCellar", "a basement" } }

-- variant: nil, "locked", "floors", "cellar" or "crowd"
function W.start(variant)
    if T.Quiet.busy() then return false end
    local player = getSpecificPlayer(0)
    if not player:getCurrentSquare() then return false end
    T.log("=== SWEEP begins: through a house, room by room" .. (variant and ", " .. variant or "") .. " ===")
    T.Quiet.start()
    local front = choose(player, variant)
    local npc = front and T.People.spawn(front.start)
    if not npc then
        local none = NONE[variant] or { "IGUI_TWR_SceneNoHouse", "a door that opens" }
        player:Say(getText(none[1]))
        T.log("sweep: no house with " .. none[2])
        if W.UNLOCKS[variant] then T.log("sweep: " .. RemainNative.rare(player, T.People.FAR_TILES - 15, variant == "cellar")) end
        T.Quiet.stop()
        return false
    end
    npc.test, npc.wits, npc.nerve = true, true, 1
    if variant == "locked" then
        front.lock = true
        -- Left open by the one before it, a lock keeps nobody out
        if front.door:IsOpen() then front.door:ToggleDoorSilent() end
        lock(front.door, true)
        local other = another(player, front)
        if other:isLocked() or other:isLockedByKey() then
            front.opened = other
            lock(other, false)
        end
    end
    if W.UNLOCKS[variant] and (front.door:isLocked() or front.door:isLockedByKey()) then
        front.opened = front.door
        lock(front.door, false)
    end
    if variant == "cellar" then
        front.huts = {}
        for _, d in ipairs(RemainNative.entrances(player, front.building)) do
            if hut(d) and (d.door:isLocked() or d.door:isLockedByKey()) then
                lock(d.door, false)
                table.insert(front.huts, d.door)
            end
        end
    end
    local c = { npc = npc, front = front, variant = variant, zombies = {}, killed = {}, seen = {}, seconds = 0, fled = 0, rooms = -1, at = getTimestampMs() }
    for _, square in ipairs(places(front, variant)) do
        local made = addZombiesInOutfit(square:getX(), square:getY(), square:getZ(), 1, nil, nil)
        if made and made:size() > 0 then
            made:get(0):doShambler()
            table.insert(c.zombies, T.Quiet.keep(made:get(0)))
            T.note(nil, string.format("sweep: one waits at %d,%d,%d, %s", square:getX(), square:getY(), square:getZ(), tostring(square:getRoom() and square:getRoom():getName())))
        end
    end
    sleep(c, true)
    T.Quiet.seat(player, front, W.WATCH)
    W.running = c
    T.log(string.format("sweep: the door at %d,%d, %d rooms, %d zombies in them", front.outside:getX(), front.outside:getY(), front.rooms, #c.zombies), npc)
    say("Ready", string.format("%d", #c.zombies))
    return true
end

function W.stop()
    if W.running then finish(W.running, "stopped") end
end

local function first(c, key) T.Quiet.once("Sweep", c, key) end

function W.tick()
    local c = W.running
    if not c or not T.Quiet.clock(c) then return end
    T.Quiet.atMost(2)
    -- At once: the game uses the dead ones again, and they look alive then
    for i, zombie in ipairs(c.zombies) do c.killed[i] = c.killed[i] or zombie:isDead() end
    local npc = c.npc
    local lost, died = T.Quiet.lost(npc)
    if died then first(c, "Dead") end
    if lost then return finish(c, lost) end
    if not c.sent then
        if c.seconds < W.READY then return end
        c.sent = true
        if not T.Clear.begin(npc, c.front.inside, "for the scene") then return finish(c, "it does not want to") end
    end
    local o = npc.order
    if c.asleep and (o.kind ~= "clear" or o.stage ~= "approach" or o.breaks or T.gapTo(npc.body, c.front.outside) < W.WAKES) then sleep(c, false) end
    if o.kind == "flee" and c.kind ~= "flee" then
        c.fled = c.fled + 1
        say("Flees")
    end
    if o.kind == "fight" and c.kind ~= "fight" then say("Fights") end
    c.kind = o.kind
    if o.kind == "clear" then
        c.window = c.window or o.breaks
        for _ in pairs(o.tried) do c.turned = true end      -- it has stood before a locked one
        if o.gate and o.gate.front then first(c, "Door") end
        if c.variant == "cellar" and npc.body:getZ() < -0.9 then first(c, "Down") end
        if o.stage == "rooms" and o.look then
            local done = o.rooms - o.look.rooms
            if done ~= c.rooms then
                c.rooms = done
                say("Rooms", string.format("%d", done), string.format("%d", o.rooms))
            end
        end
    end
    if npc.lastHouse then return finish(c, npc.lastHouse.left and "it gave up" or "it is through") end
    if o.kind == "hold" and not o.after and not o.backAt then return finish(c, "it does not go back in") end
    if c.seconds > W.LONGEST then finish(c, "time is up") end
end

Events.OnTick.Add(function() if T.running then W.tick() end end)
Events.OnGameStart.Add(function() W.running, W.last, W.verdict, W.brief = nil, nil, nil, nil end)
