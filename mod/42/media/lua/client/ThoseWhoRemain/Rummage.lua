-- One click, and it can be watched: an NPC with empty pockets and a poor knife before an empty house. In four cupboards, where such
-- things are kept, there is something it lacks: bandages, food, a good axe, a backpack; and a bandage lies on a floor. It knows nothing of that: it has to look where
-- anybody would look (Loot.lua). Kinds: "calm", "ready" and "sneak", its manner; "alarm", the house has one
-- that works, and the NPC has to get away (Siren.lua). Nobody else about. Ends by itself; afterwards
-- everything is back where it was, but for the doors.

require "ThoseWhoRemain/People"
require "ThoseWhoRemain/Quiet"
require "ThoseWhoRemain/SelfTest"
require "ThoseWhoRemain/Scene"
require "ThoseWhoRemain/Loot"

local T = ThoseWhoRemain
local R = {
    HOUSES = 60,            -- tiles around the player
    ROOMS = { 3, 7, 15 },   -- a small house will do, if there is one: see Quiet.front
    HIDES = { { kind = "bandage", item = "Base.Bandage", many = 3 }, { kind = "food", item = "Base.Crisps", many = 3 }, { kind = "weapon", item = "Base.Axe", many = 1 },
        { kind = "bag", item = "Base.Bag_Schoolbag", many = 1 } },
    LIES = { kind = "bandage", item = "Base.Bandage" },
    KNIFE = "Base.KitchenKnife",
    WATCH = { 4, 8 },
    READY = 3,              -- s
    LONGEST = 480,
    AWAY = 15,              -- tiles from the door: that is away from an alarm
    NERVES = { 0.9, 1.15 }, -- out at once, or a last look: one of them
}
T.Rummage = R

local function say(key, ...) T.Quiet.say("Rummage", key, ...) end

-- Of what was hidden, what it lacks no more: so it did not have to find it
local function found(c)
    local n, lacks = 0, T.Loot.needs(c.npc)
    for _, h in ipairs(c.hidden) do
        local got = h.box and lacks[h.kind] < 1
        for _, item in ipairs(h.items) do got = got or item:getContainer() ~= h.box end
        h.got = got
        if got then n = n + 1 end
    end
    return n
end

local function finish(c, why)
    R.running = nil
    local npc, r, names = c.npc, c.npc.lastLoot, {}
    local n = npc.body:isDead() and 0 or found(c)
    for _, h in ipairs(c.hidden) do if not h.got then table.insert(names, string.format("%s in the %s in the %s", h.kind, h.type, h.room)) end end
    local crept = not (c.manner == "ready") or r and (r.crept or 0) > 1
    R.last = string.format("%s: %s; found %d of %d, missed: %s; cupboards %d, took %s%s; %.0f s", c.manner, npc.lastHouse and npc.lastHouse.why or "did not finish", n, #c.hidden,
        #names > 0 and table.concat(names, ", ") or "none", r and r.opens or 0, r and #r.took > 0 and table.concat(r.took, ", ") or "nothing",
        c.manner == "ready" and string.format(", %.0f tiles with the weapon raised", r and r.crept or 0) or "", c.seconds)
    if why ~= "stopped" then R.verdict = r and #c.hidden > 0 and n == #c.hidden and crept and "ok" or "look" else R.verdict = nil end
    if c.manner == "alarm" then
        c.front.building:getDef():setAlarmed(false)     -- it may not have rung
        local away = T.gapTo(npc.body, c.front.outside)
        R.last = string.format("%s. The alarm: %s, nerve %.2f, %.0f tiles away from the door", R.last, c.rang and "rang" or "did not ring", npc.nerve, away)
        if R.verdict then R.verdict = not c.rang and "skip" or r and not npc.body:isDead() and away >= R.AWAY and "ok" or "look" end
    end
    local good, back = pcall(T.Loot.putBack, npc)
    if not good then T.log("ERROR could not put it back: " .. tostring(back)) end
    for _, h in ipairs(c.hidden) do
        for _, item in ipairs(h.items) do
            T.Loot.pickUp(item)
            if item:getContainer() then item:getContainer():Remove(item) end
        end
        if h.box then h.box:setDrawDirty(true) end
    end
    T.Quiet.clear(npc)
    T.Quiet.stop()
    R.brief = getText("IGUI_TWR_RummageBrief", string.format("%d", n), string.format("%d", #c.hidden), string.format("%d", r and r.opens or 0))
    say("End", string.format("%d", n), string.format("%d", #c.hidden))
    T.log("=== RUMMAGE done, " .. why .. ": " .. R.last .. (good and string.format("; %d things put back", back) or "") .. " ===")
    T.Journal.flush()
end

-- Nothing of use on it but this weapon
function R.strip(npc, weapon)
    local body, mine, gone = npc.body, npc.body:getInventory(), {}
    RemainNative.equip(body, nil, false)
    local worn = {}
    for i = 0, body:getWornItems():size() - 1 do worn[body:getWornItems():getItemByIndex(i)] = true end
    for i = 0, mine:getItems():size() - 1 do
        local item = mine:getItems():get(i)
        if not worn[item] or item == body:getClothingItem_Back() then table.insert(gone, item) end
    end
    for _, item in ipairs(gone) do
        body:removeAttachedItem(item)
        mine:Remove(item)
    end
    local held = mine:AddItem(weapon)
    RemainNative.equip(body, held, held:isTwoHandWeapon())
    npc.arms, npc.guns = nil, nil
    return held
end

-- Each where it is most likely: in the cupboard anybody would try first
local function hide(c)
    local body, used = c.npc.body, {}
    local stores = RemainNative.stores(body, true) or {}
    for _, h in ipairs(R.HIDES) do
        local best, bestChance = nil, 0
        for _, s in ipairs(stores) do
            local chance = T.Loot.likely(s, h.kind) * (used[s.box] and 0.5 or 1)
            local locked = instanceof(s.object, "IsoThumpable") and s.object:isLockedToCharacter(body)
            if not locked and chance > bestChance then best, bestChance = s, chance end
        end
        if best and bestChance * 1.3 >= T.Loot.LEAST then
            used[best.box] = true
            if not best.box:isExplored() then
                ItemPicker.fillContainer(best.box, body)
                best.box:setExplored(true)
            end
            local one = { kind = h.kind, box = best.box, type = best.type, room = best.room, items = {} }
            for _ = 1, h.many do table.insert(one.items, best.box:AddItem(h.item)) end
            table.insert(c.hidden, one)
            T.note(nil, string.format("rummage: %s in the %s in the %s, %.0f,%.0f,%d", h.item, best.type, best.room, best.x, best.y, best.z))
        else
            T.note(nil, "rummage: no cupboard here for " .. h.kind)
        end
    end
end

-- ... and one in the open, in some room
local function lay(c)
    local square = RemainNative.roomPlaces(c.front.building, c.front.inside, 2, 1)[1]
    if not square then return end
    local item = square:AddWorldInventoryItem(R.LIES.item, 0.5, 0.5, 0)
    table.insert(c.hidden, { kind = R.LIES.kind, type = "open", room = tostring(square:getRoom() and square:getRoom():getName()), items = { item } })
    T.note(nil, string.format("rummage: %s on the floor, %d,%d,%d", R.LIES.item, square:getX(), square:getY(), square:getZ()))
end

-- manner: "calm", "ready", "sneak" or "alarm"
function R.start(manner)
    if T.Quiet.busy() then return false end
    local player = getSpecificPlayer(0)
    if not player:getCurrentSquare() then return false end
    T.log("=== RUMMAGE begins: what is there to take, " .. manner .. " ===")
    T.Quiet.start()
    local front = T.Quiet.front(player, R.HOUSES, false, R.ROOMS)
    local dead = front and manner == "alarm" and not front.inside:hasGridPower()
    local npc = front and not dead and T.People.spawn(front.start)
    if not npc then
        player:Say(getText(dead and "IGUI_TWR_RummageNoPower" or "IGUI_TWR_SceneNoHouse"))
        T.log("rummage: " .. (dead and "no electricity, so no alarm" or "no house with a door that opens"))
        T.Quiet.stop()
        return false
    end
    npc.test, npc.wits, npc.loots, npc.nerve, npc.manner = true, true, true, 1, manner
    if manner == "alarm" then npc.nerve, npc.manner = R.NERVES[ZombRand(#R.NERVES) + 1], "calm" end
    R.strip(npc, R.KNIFE)
    T.Quiet.seat(player, front, R.WATCH)
    R.running = { npc = npc, front = front, manner = manner, hidden = {}, seconds = 0, rooms = -1, at = getTimestampMs() }
    T.log(string.format("rummage: the door at %d,%d, %d rooms", front.outside:getX(), front.outside:getY(), front.rooms), npc)
    say("Go")
    return true
end

function R.stop()
    if R.running then finish(R.running, "stopped") end
end

function R.tick()
    local c = R.running
    if not c or not T.Quiet.clock(c) then return end
    T.Quiet.atMost(2)
    local npc = c.npc
    local lost = T.Quiet.lost(npc)
    if lost then return finish(c, lost) end
    if not c.sent then
        if c.seconds < R.READY then return end
        c.sent = true
        if not T.Clear.begin(npc, c.front.inside, "for the scene") then return finish(c, "it does not want to") end
        hide(c)
        if #c.hidden == 0 then return finish(c, "there are no cupboards in this house") end
        lay(c)
        if c.manner == "alarm" then c.front.building:getDef():setAlarmed(true) end
    end
    local o = npc.order
    if o.kind == "clear" and o.took and #o.took ~= c.took then
        c.took = #o.took
        if c.took > 0 then say("Took", string.format("%d", c.took)) end
    end
    if c.manner == "alarm" and T.Siren.rings(c.front.building) then
        if not c.rang then say("Rings") end
        c.rang = true
        if c.seconds < R.LONGEST then return end        -- those it calls are taken away as long as the scene lasts
    end
    if npc.lastHouse and (not c.rang or o.kind == "hold") then return finish(c, "it is through") end
    if c.seconds > R.LONGEST then finish(c, "time is up") end
end

Events.OnTick.Add(function() if T.running then R.tick() end end)
Events.OnGameStart.Add(function() R.running, R.last, R.verdict, R.brief = nil, nil, nil, nil end)
