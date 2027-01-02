-- One click, and it can be watched: an NPC with empty pockets and a poor knife before an empty house. In four cupboards, where such
-- things are kept, there is something it lacks: bandages, food, a good axe, a backpack. It knows nothing of that: it has to look where
-- anybody would look (Loot.lua). Kinds: "calm", "ready" and "sneak", its manner. Nobody else about. Ends by itself; afterwards
-- everything is back where it was, but for the doors.

require "ThoseWhoRemain/People"
require "ThoseWhoRemain/Quiet"
require "ThoseWhoRemain/SelfTest"
require "ThoseWhoRemain/Scene"
require "ThoseWhoRemain/Loot"

local T = ThoseWhoRemain
local R = {
    HOUSES = 60,            -- tiles around the player
    ROOMS = { 3, 7 },       -- a small house will do, if there is one
    HIDES = { { kind = "bandage", item = "Base.Bandage", many = 3 }, { kind = "food", item = "Base.Crisps", many = 3 }, { kind = "weapon", item = "Base.Axe", many = 1 },
        { kind = "bag", item = "Base.Bag_Schoolbag", many = 1 } },
    KNIFE = "Base.KitchenKnife",
    WATCH = { 4, 8 },
    READY = 3,              -- s
    LONGEST = 480,
}
T.Rummage = R

local function say(key, ...)
    T.log("rummage: " .. key)
    getSpecificPlayer(0):Say(getText("IGUI_TWR_Rummage" .. key, ...))
end

-- Of what was hidden, what it lacks no more: so it did not have to find it
local function found(c)
    local n, lacks = 0, T.Loot.needs(c.npc)
    for _, h in ipairs(c.hidden) do
        local got = lacks[h.kind] < 1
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
    local good, back = pcall(T.Loot.putBack, npc)
    if not good then T.log("ERROR could not put it back: " .. tostring(back)) end
    for _, h in ipairs(c.hidden) do
        for _, item in ipairs(h.items) do if item:getContainer() then item:getContainer():Remove(item) end end
        h.box:setDrawDirty(true)
    end
    T.Scene.clear(npc)
    T.Quiet.stop()
    R.brief = getText("IGUI_TWR_RummageBrief", string.format("%d", n), string.format("%d", #c.hidden), string.format("%d", r and r.opens or 0))
    say("End", string.format("%d", n), string.format("%d", #c.hidden))
    T.log("=== RUMMAGE done, " .. why .. ": " .. R.last .. (good and string.format("; %d things put back", back) or "") .. " ===")
    T.Journal.flush()
end

local function choose(player)
    local best, bestCost
    for _, d in ipairs(RemainNative.fronts(player, math.min(R.HOUSES, T.People.FAR_TILES - 15), false)) do
        local cost = d.gap + (d.rooms < R.ROOMS[1] and 100 * (R.ROOMS[1] - d.rooms) or d.rooms > R.ROOMS[2] and 15 * (d.rooms - R.ROOMS[2]) or 0)
        if not best or cost < bestCost then best, bestCost = d, cost end
    end
    return best
end

-- Nothing of use on it but a poor knife
local function strip(npc)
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
    local knife = mine:AddItem(R.KNIFE)
    RemainNative.equip(body, knife, false)
    npc.arms, npc.guns = nil, nil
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

-- manner: "calm", "ready" or "sneak"
function R.start(manner)
    if T.Quiet.busy() then return false end
    local player = getSpecificPlayer(0)
    if not player:getCurrentSquare() then return false end
    T.log("=== RUMMAGE begins: what is there to take, " .. manner .. " ===")
    T.Quiet.start()
    local front = choose(player)
    local npc = front and T.People.spawn(front.start)
    if not npc then
        player:Say(getText("IGUI_TWR_SceneNoHouse"))
        T.log("rummage: no house with a door that opens")
        T.Quiet.stop()
        return false
    end
    npc.test, npc.wits, npc.loots, npc.nerve, npc.manner = true, true, true, 1, manner
    strip(npc)
    local sx, sy = front.start:getX() + 0.5, front.start:getY() + 0.5
    local x, y = front.outside:getX() + 0.5, front.outside:getY() + 0.5
    local seat = T.SelfTest.squareAround(sx, sy, front.start:getZ(), R.WATCH, nil, function(a, b) return -((a - x) ^ 2 + (b - y) ^ 2) end)
    if seat then player:teleportTo(seat:getX(), seat:getY(), seat:getZ()) end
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
    if not c then return end
    local now = getTimestampMs()
    local passed = math.min(250, now - c.at) / 1000
    c.at = now
    if getGameSpeed() == 0 then return end
    c.seconds = c.seconds + passed * getGameTime():getTrueMultiplier()
    T.Quiet.atMost(2)
    local npc = c.npc
    if npc.removed or not T.Scene.here(npc) then return finish(c, "the NPC is gone") end
    if npc.dead or npc.body:isDead() then return finish(c, "it died") end
    if not c.sent then
        if c.seconds < R.READY then return end
        c.sent = true
        if not T.Clear.begin(npc, c.front.inside, "for the scene") then return finish(c, "it does not want to") end
        hide(c)
        if #c.hidden == 0 then return finish(c, "there are no cupboards in this house") end
    end
    local o = npc.order
    if o.kind == "clear" and o.took and #o.took ~= c.took then
        c.took = #o.took
        if c.took > 0 then say("Took", string.format("%d", c.took)) end
    end
    if npc.lastHouse then return finish(c, "it is through") end
    if c.seconds > R.LONGEST then finish(c, "time is up") end
end

Events.OnTick.Add(function() if T.running then R.tick() end end)
Events.OnGameStart.Add(function() R.running, R.last, R.verdict, R.brief = nil, nil, nil, nil end)
