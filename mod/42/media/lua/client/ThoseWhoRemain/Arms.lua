-- What our people fight with: which weapon is the better one, a second one on the belt or in the bag, drawing it when the
-- first is broken or nearly done, and picking up what lies about, on the ground or on the dead.
-- All of it takes the time it takes a player. The game's own actions for this are no good for us: they reach for the quick
-- slots by the number of the player, and our people's number is that of the real one (ISEquipWeaponAction). So these two are
-- ours, with the game's animations and its times.
-- What to strike with is chosen here; whether it is a time for the gun: Guns.lua.

require "ThoseWhoRemain/Journal"
require "TimedActions/ISBaseTimedAction"
require "Hotbar/ISHotbarAttachDefinition"

local T = ThoseWhoRemain
local A = {
    BETTER = 1.5,           -- so many times as good as what is in the hand, or it is not worth the time
    LEAST = 0.2,            -- worth less than this: a fork, a pencil. The bare hands do as well
    POOR = 0.65,            -- worth less than this: a handle, a kitchen knife. Look about for something better
    WORN_OUT = 0.3,         -- what is nearly done (Fight.LAST) is worth so much of what it was
    CHECK_MS = 1500,        -- the things it carries are looked through this often, at most
    BELT = 20,              -- the game's time for a weapon in a quick slot ...
    POCKET = 50,            -- ... for one among the things ...
    BAG = 80,               -- ... and with getting it out of the bag first
    CLEAR = 1.5,            -- tiles between it and the foe before it takes its eyes off them ...
    HASTE_MS = 1200,        -- ... but if that cannot be had for so long, then as it is
    TRIES = 5,              -- cut off so many times: ...
    LATER_MS = 5000,        -- ... leave it for so long
    LOOK_TILES = 5,         -- what lies no further than this
    LOOK_MS = 3000,
    SOON_MS = 1000,         -- driven off by the foe: look again so much later
    SAFE = 4,               -- in a fight only with the foe this far away ...
    CLOSE = 1.6,            -- ... and it is left lying when they are this close
    ARM = 1.2,              -- from so far it can be picked up
    FETCH_MS = 8000,
    WALKS = 2,
}
T.Arms = A

----- which weapon is the better one -----

local function fit(item)
    return item ~= nil and instanceof(item, "HandWeapon") and not item:isRanged() and not item:isBroken()
end

-- What it can strike with; a gun is not for that
function A.inHand(body)
    local item = body:getPrimaryHandItem()
    return fit(item) and item or nil
end

function A.left(weapon) return weapon:getCondition() / math.max(1, weapon:getConditionMax()) end

-- What a blow with it does on average
local function worth(weapon)
    if not weapon then return 0 end
    return (weapon:getMinDamage() + weapon:getMaxDamage()) / 2 * (A.left(weapon) < T.Fight.LAST and A.WORN_OUT or 1)
end

local function better(weapon, hand)
    local w = worth(weapon)
    return w >= A.LEAST and w >= worth(hand) * A.BETTER
end

A.fit, A.worth, A.better = fit, worth, better

-- All it carries to strike with
function A.carried(body)
    local all, list = body:getInventory():getAllEvalRecurse(fit), {}
    for i = 0, all:size() - 1 do table.insert(list, all:get(i)) end
    return list
end

-- The best of what it carries besides what is in the hand, or nil
local function spare(body)
    local hand, best = A.inHand(body), nil
    for _, item in ipairs(A.carried(body)) do
        if item ~= hand and (not best or worth(item) > worth(best)) then best = item end
    end
    return best
end

-- The same, if it is better than what is in the hand
function A.find(body)
    local item = spare(body)
    return item and better(item, A.inHand(body)) and item or nil
end

local function wants(npc, now, gap)
    local gun = T.Guns.wants(npc, now, gap)
    if gun then
        npc.arms = nil
        return gun ~= npc.body:getPrimaryHandItem() and gun or nil
    end
    local a, hand = npc.arms, A.inHand(npc.body) or false
    local low = hand and A.left(hand) < T.Fight.LAST
    if not a or a.hand ~= hand or a.low ~= low or now >= a.at then
        a = { hand = hand, low = low, at = now + A.CHECK_MS, item = A.find(npc.body) }
        npc.arms = a
    end
    return a.item
end

----- on the belt and on the back -----

-- Where the clothes of this body let such a weapon hang: the place on the body, and the game's slot for it
local function placeFor(body, item)
    local kind = item:getAttachmentType()
    if not kind then return nil end
    local slots, instead = { Back = true }, {}
    local worn = body:getWornItems()
    for i = 0, worn:size() - 1 do
        local cloth = worn:getItemByIndex(i)
        local gives, changes = cloth:getAttachmentsProvided(), cloth:getAttachmentReplacement()
        for k = 0, gives and gives:size() - 1 or -1 do slots[gives:get(k)] = true end
        for _, def in ipairs(changes and ISHotbarAttachDefinition.replacements or {}) do
            if def.type == changes then instead = def.replacement end       -- a bag on the back
        end
    end
    for _, def in ipairs(ISHotbarAttachDefinition) do
        local place = slots[def.type] and def.attachments and def.attachments[kind]
        if place and def.type == "Back" then place = instead[kind] or place end
        if place and place ~= "null" then
            local there = body:getAttachedItem(place)
            if not there or there == item then return place, def end
        end
    end
    return nil
end

-- True when it hangs there for everybody to see
function A.hang(body, item)
    local place, def = placeFor(body, item)
    if not place then return nil end
    body:setAttachedItem(place, item)
    return def.type
end

-- The game does not save what hangs on a body, a player's quick slots put it there again
function A.hangAgain(npc)
    local body = npc.body
    local item = spare(body)
    if item and item:getContainer() == body:getInventory() then A.hang(body, item) end
    for _, gun in ipairs(T.Guns.carried(body)) do
        if gun ~= body:getPrimaryHandItem() and gun:getContainer() == body:getInventory() then A.hang(body, gun) end
    end
end

----- drawing it -----

local Draw = ISBaseTimedAction:derive("ThoseWhoRemainDraw")

function Draw:isValid()
    local box = self.item:getContainer()
    return box ~= nil and box:isInCharacterInventory(self.character) and not self.item:isBroken()
end

function Draw:start()
    if self.slot then
        self.character:setVariable("AttachItemSpeed", self.animSpeed)
        self.character:setVariable("AttachAnim", self.slot.animset)
        self:setActionAnim("DetachItem")
    else
        self:setActionAnim("EquipItem")
    end
    self.character:reportEvent("EventAttachItem")
    local sound = self.item:getEquipSound()
    if sound then self.sound = self.character:getEmitter():playSound(sound) end
end

function Draw:animEvent(event)
    if event ~= "detachConnect" or not self.slot then return end
    self.character:removeAttachedItem(self.item)
    self:setOverrideHandModels(self.item, self.both and self.item or nil)
    self:overrideWeaponType()
end

function Draw:stop()
    if self.sound then self.character:getEmitter():stopSound(self.sound) end
    if self.slot then
        self:restoreWeaponType()
        self.character:setAttachedItem(self.place, self.item)       -- it still hangs there
    end
    ISBaseTimedAction.stop(self)
end

function Draw:perform()
    local body, item = self.character, self.item
    if self.slot then
        body:removeAttachedItem(item)
        self:restoreWeaponType()
    end
    local box, mine = item:getContainer(), body:getInventory()
    if box ~= mine then
        box:Remove(item)
        mine:AddItem(item)
    end
    local before = body:getPrimaryHandItem()
    RemainNative.equip(body, item, self.both)
    -- Still of use: back to where it hangs
    if before and before ~= item and instanceof(before, "HandWeapon") and not before:isBroken() and before:getContainer() == mine then A.hang(body, before) end
    ISBaseTimedAction.perform(self)
end

function Draw:new(body, item)
    local o = ISBaseTimedAction.new(self, body)
    o.item, o.draws, o.both = item, true, item:isTwoHandWeapon()
    if body:isAttachedItem(item) then o.place, o.slot = placeFor(body, item) end
    o.stopOnWalk, o.stopOnAim, o.stopOnRun = false, false, true
    o.useProgressBar, o.ignoreHandsWounds = false, true
    o.maxTime = o.slot and A.BELT or item:getContainer() == body:getInventory() and A.POCKET or A.BAG
    o.animSpeed = o.maxTime / o:adjustMaxTime(o.maxTime)
    return o
end

-- Hit, falling, on the ground
function A.helpless(npc)
    local s = npc.bodyState or ""
    return s:find("^hitreaction") or s:find("^fall") or s:find("^climb") or s == "knockeddown" or s == "onground" or s == "getup"
end

-- "drawing": the hands are busy with it; "soon": it wants to, and needs a moment without the foe; or nil
function A.draw(npc, now, gap, stands)
    local P, body = T.People, npc.body
    if npc.fetch then return nil end
    if npc.action and npc.action.draws then
        if P.busy(npc) then return "drawing" end
        local item = npc.action.item
        npc.action, npc.arms, npc.drawSince = nil, nil, nil
        if body:getPrimaryHandItem() == item then
            npc.drawTries = 0
            T.log(string.format("drawn: %s %d/%d", item:getType(), item:getCondition(), item:getConditionMax()), npc)
        else
            npc.drawTries = (npc.drawTries or 0) + 1
            T.note(npc, "could not draw my " .. item:getType() .. " (" .. npc.drawTries .. ")")
            if npc.drawTries >= A.TRIES then npc.drawTries, npc.drawAt = 0, now + A.LATER_MS end
        end
    end
    local item = now >= (npc.drawAt or 0) and wants(npc, now, gap) or nil
    if not item then
        npc.drawSince = nil
        return nil
    end
    npc.drawSince = npc.drawSince or now
    if P.inBlow(body) or A.helpless(npc) then return "soon" end
    if npc.order.stance and stands and gap < A.CLEAR and now - npc.drawSince < A.HASTE_MS then return "soon" end
    local hand, action = body:getPrimaryHandItem(), Draw:new(body, item)
    T.note(npc, string.format("drawing %s from %s, instead of %s", item:getType(), action.slot and action.slot.type or action.maxTime == A.BAG and "the bag" or "my things",
        hand and string.format("%s %d/%d", hand:getType(), hand:getCondition(), hand:getConditionMax()) or "nothing"))
    T.Guns.leave(npc)
    P.act(npc, action)
    return "drawing"
end

----- picking one up -----

local Take = ISBaseTimedAction:derive("ThoseWhoRemainTake")

-- Still where it was seen
local function still(f)
    if f.corpse then return f.corpse:getSquare() ~= nil and f.corpse:getContainer() ~= nil and f.corpse:getContainer():contains(f.item) end
    return f.item:getWorldItem() == f.world and f.world:getSquare() ~= nil
end

function Take:isValid() return still(self.from) end

function Take:start()
    self:setActionAnim("Loot")
    self:setAnimVariable("LootPosition", "Low")
    self:setOverrideHandModels(nil, nil)
    self.character:reportEvent("EventLootItem")
end

function Take:perform()
    local f, item = self.from, self.from.item
    if still(f) then
        if f.corpse then        -- as in ISInventoryTransferAction
            f.corpse:getContainer():Remove(item)        -- the game takes it off the body as well
            item:setAttachedSlot(-1)
            item:setAttachedSlotType(nil)
            item:setAttachedToModel(nil)
        else                    -- as in ISGrabItemAction
            f.world:getSquare():transmitRemoveItemFromSquare(f.world)
            f.world:removeFromWorld()
            f.world:removeFromSquare()
            f.world:setSquare(nil)
            item:setWorldItem(nil)
        end
        self.character:getInventory():AddItem(item)
        ISInventoryPage.renderDirty = true      -- the player may be looking at it
    end
    ISBaseTimedAction.perform(self)
end

-- The time is the game's: ISWorldObjectContextMenu.grabItemTime
function Take:new(body, from)
    local o, mine = ISBaseTimedAction.new(self, body), body:getInventory()
    o.from, o.takes = from, true
    o.stopOnAim, o.useProgressBar = false, false
    o.maxTime = math.max(2, 120 * math.min(3, from.item:getActualWeight()) * math.max(0.4, mine:getCapacityWeight() / mine:getMaxWeight()))
    return o
end

-- Empty hands, or something that will not do for long
local function needy(body)
    local hand = A.inHand(body)
    return (not hand or worth(hand) < A.POOR) and not T.Guns.armed(body)
end

-- The best weapon that lies about, the nearer the better
local function look(npc, most)
    local body = npc.body
    local here, hand, mine = body:getCurrentSquare(), A.inHand(body), body:getInventory()
    local best, bestScore
    if not here then return nil end
    local function consider(item, square, world, corpse)
        if npc.test and item ~= npc.mayTake then return end     -- it is taken away after the test, with all it has
        if not fit(item) or npc.leftLying and npc.leftLying[item] or not better(item, hand) or not mine:hasRoomFor(body, item) then return end
        local gap = T.People.distance(body, square:getX() + 0.5, square:getY() + 0.5)
        local score = worth(item) / (1 + 0.15 * gap)
        if gap <= most and (not best or score > bestScore) then
            best, bestScore = { item = item, square = square, world = world, corpse = corpse, walks = 0 }, score
        end
    end
    for x = here:getX() - A.LOOK_TILES, here:getX() + A.LOOK_TILES do
        for y = here:getY() - A.LOOK_TILES, here:getY() + A.LOOK_TILES do
            local square = getCell():getGridSquare(x, y, here:getZ())
            if square and square:getRoom() == here:getRoom() then
                local lying, dead = square:getWorldObjects(), square:getDeadBodys()
                for i = 0, lying:size() - 1 do consider(lying:get(i):getItem(), square, lying:get(i), nil) end
                for i = 0, dead:size() - 1 do
                    local box = dead:get(i):getContainer()
                    for k = 0, box and box:getItems():size() - 1 or -1 do consider(box:getItems():get(k), square, nil, dead:get(i)) end
                end
            end
        end
    end
    return best
end

-- Never mind that one
local function leave(npc, why)
    T.note(npc, "leaving " .. npc.fetch.item:getType() .. " where it is: " .. why)
    npc.leftLying = npc.leftLying or {}
    npc.leftLying[npc.fetch.item] = true
    npc.fetch = nil
    T.People.halt(npc)
end

-- Is there something to be fetched now? gap: to the foe, nil without one
function A.fetches(npc, now, gap, stands)
    if npc.fetch then
        if not gap or gap >= A.CLOSE or not stands then return true end
        T.note(npc, "no time for " .. npc.fetch.item:getType() .. ", " .. npc.order.name .. " is here")
        npc.fetch, npc.fetchAt = nil, now + A.SOON_MS
        T.People.halt(npc)
        return false
    end
    if gap and gap < A.SAFE or now < (npc.fetchAt or 0) or not needy(npc.body) then return false end
    npc.fetchAt = now + A.LOOK_MS
    npc.fetch = look(npc, gap and math.min(A.LOOK_TILES, gap - 2) or A.LOOK_TILES)
    if not npc.fetch then return false end
    npc.fetch.at = now
    T.log(string.format("there is a weapon, %s, %s, %.1f tiles away: I get it", npc.fetch.item:getType(), npc.fetch.corpse and "on a dead body" or "on the ground",
        T.People.distance(npc.body, npc.fetch.square:getX() + 0.5, npc.fetch.square:getY() + 0.5)), npc)
    return true
end

-- One step on the way to it
function A.fetch(npc, now)
    local P, f = T.People, npc.fetch
    if npc.action and npc.action.takes then
        if P.busy(npc) then return end
        npc.action, npc.arms = nil, nil
        if f.item:getContainer() == npc.body:getInventory() then
            T.log("picked up " .. f.item:getType(), npc)
            npc.fetch = nil
            return
        end
    end
    if not still(f) then return leave(npc, "it is gone") end
    if now - f.at > A.FETCH_MS then return leave(npc, "it takes too long") end
    if P.inBlow(npc.body) or A.helpless(npc) then return end
    local here = npc.body:getCurrentSquare()
    if P.distance(npc.body, f.square:getX() + 0.5, f.square:getY() + 0.5) <= A.ARM and here and not here:isBlockedTo(f.square) then
        P.start(npc, Take:new(npc.body, f))
    elseif not P.busy(npc) then
        local goal = P.standable(f.square)
        if not goal or f.walks >= A.WALKS then return leave(npc, "no way there") end
        f.walks = f.walks + 1
        P.walk(npc, goal)
    end
end

-- With nobody to fight: see to the weapon. What it is doing about that, or nil
function A.rest(npc, now)
    if A.draw(npc, now, A.LOOK_TILES, false) then return "drawing a weapon" end
    local doing = T.Guns.rest(npc, now)
    if doing then return doing end
    if not A.fetches(npc, now) then return nil end
    A.fetch(npc, now)
    return "getting a weapon"
end
