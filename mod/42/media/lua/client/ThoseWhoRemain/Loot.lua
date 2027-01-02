-- What it needs, where such things are kept, and taking them: the search of a house (Clear.lua leads it through the rooms).
-- It does not carry off everything. What it lacks decides which cupboards it opens, and whether it goes into a house at all: food is
-- in the kitchen, bandages in the bathroom, tools in the garage. What is really in there it knows only once it has opened one. What it
-- was before has a say as well. What lies about in the open it sees as it goes, and takes what it lacks. What is found is used: bandaged, eaten, put on the back, drawn, loaded; what is worse is put down.
-- The dead are searched in the same way: Remains.lua.
-- It leaves traces: open doors, empty shelves, its old things on the floor.
-- How it goes about it is its manner: "calm", strolling through and looking into things as it goes; "ready", the weapon raised
-- from room to room, and only then the cupboards; "sneak", crouched all the way. Its nature, its past, its state and what it
-- hears decide that; a noise ends the calm. An alarm puts it in a hurry (Siren.lua).
-- The game's own action for taking things is no good for us: it works on the loot window of the real player. So these are ours, with
-- the game's animations, sounds and times (ISInventoryTransferAction, ISWearClothing, ISEatFoodAction).

require "ThoseWhoRemain/Journal"
require "ThoseWhoRemain/Arms"
require "ThoseWhoRemain/Guns"
require "ThoseWhoRemain/Wounds"
require "TimedActions/ISBaseTimedAction"

local T = ThoseWhoRemain
local L = {
    -- Carries no more of each than this; below ENOUGH it counts as lacking
    MOST = { bandage = 5, food = 4, medicine = 3, weapon = 2, gun = 1 },
    ENOUGH = { bandage = 3, food = 3 },
    ROUNDS = 3,             -- times what goes into the gun
    BAG_MORE = 3,           -- a bag has to hold so much more than the one it has
    BAG_GOOD = 15,
    LOAD = 1,               -- of what it can carry without being slowed
    HUNGRY = 0.15,          -- the game's first sign of it
    LEAST = 0.8,            -- a cupboard is worth opening from here on: need times how likely it is in there
    FAR = 0.12,             -- a tile counts so much against it
    FLOOR = 10,             -- tiles for the stairs
    SURE = 2,               -- what lies about is worth so much more than what may be in a cupboard
    NEAR = 10,              -- while there are rooms left: only what is so near
    BOXES = 16,             -- it opens so many in one house, at most
    OPEN = { 50, 8, 130 },  -- the game's time to look through one: at least, for each thing, at most
    GRAB = 50, DROP = 25, WEAR = 50, UNPACK = 40, EAT = 232,
    TRIES = 3,              -- disturbed so often at one cupboard: never mind
    WALK_MS = 20000,
    GLANCE_MS = 900,        -- a look round between two of them ...
    GLANCE = { calm = 20, ready = 60, sneak = 50, hurry = 0 },     -- ... after so many of a hundred
    MESS = 20,              -- so many of a hundred cupboards: something is thrown out on the floor
    GOES = 1,               -- a need like this, and it goes to look for a house
    GOES_MS = { 20000, 45000 },
    RESTS_MS = { 60000, 120000 },   -- between two houses
    BREAKS = 1.3,           -- a need like this, and it breaks a window for it: nothing to eat, yes; a second weapon, no
    GOES_TILES = 35,
    GOES_ROOMS = 25,
    HOME = 18,              -- where the player has been for so many times ten minutes they live: it leaves that alone
    SPRINTERS = 0.4,        -- with those about fewer are calm
    HURT = 70,
}
T.Loot = L

L.MANNERS = { "calm", "ready", "sneak" }

-- How likely, by the kind of cupboard. Anything else, from mods too: OTHER
local OTHER = { food = 0.4, bandage = 0.3, medicine = 0.2, weapon = 0.4, gun = 0.3, ammo = 0.4, bag = 0.4 }
local function kinds(text)
    local t = {}
    for kind, value in text:gmatch("(%a+) ([%d%.]+)") do t[kind] = tonumber(value) end
    return t
end
local TYPES = {
    fridge = kinds "food 3", freezer = kinds "food 1", stove = kinds "food 0.3", microwave = kinds "food 0.3", grocerstand = kinds "food 2",
    counter = kinds "food 1.5 bandage 0.8 medicine 0.6 weapon 0.6 ammo 0.2", overhead = kinds "food 2 bandage 0.4 medicine 0.3", dishescabinet = kinds "food 0.5 weapon 0.3",
    medicine = kinds "bandage 3 medicine 3", sidetable = kinds "gun 0.8 ammo 0.8 medicine 0.4 bandage 0.3",
    wardrobe = kinds "bag 1.6 weapon 0.5 gun 0.7 ammo 0.6", dresser = kinds "bag 0.5 gun 0.7 ammo 0.7 bandage 0.3", clothingrack = kinds "bag 1.2",
    desk = kinds "gun 0.4 ammo 0.4 medicine 0.2", filingcabinet = kinds "gun 0.1", locker = kinds "weapon 1 bag 1 gun 0.8 ammo 0.8 bandage 0.4",
    militarylocker = kinds "weapon 1.5 gun 3 ammo 3 bag 1.5 bandage 1", militarycrate = kinds "weapon 1 gun 3 ammo 3 food 1 bandage 1",
    crate = kinds "weapon 1 food 0.5 bag 0.5 ammo 0.5", metal_shelves = kinds "weapon 1.3 food 0.6 bag 0.5 ammo 0.4", shelves = kinds "food 0.6 weapon 0.4 bandage 0.3",
    toolcabinet = kinds "weapon 2.2", smallbox = kinds "food 0.5 weapon 0.5", cardboardbox = kinds "food 0.5 weapon 0.5", bin = kinds "food 0.1",
    clothingwasher = {}, clothingdryer = {}, clothingdryerbasic = {}, shelvesmag = {}, fireplace = {}, woodstove = {}, barbecue = {}, barbecuepropane = {},
}
-- ... and times so much in this room
local ROOMS = {
    kitchen = kinds "food 1.5 bandage 0.3 medicine 0.5", bathroom = kinds "bandage 2 medicine 2 food 0 weapon 0.1 gun 0.3 ammo 0.3 bag 0.2",
    bedroom = kinds "food 0.3 gun 1.3 ammo 1.3", garage = kinds "weapon 1.8 food 0.3", garagestorage = kinds "weapon 1.8 food 0.3", shed = kinds "weapon 1.8 food 0.1",
    storage = kinds "weapon 1.4 food 0.8", basement = kinds "weapon 1.4 food 0.8", laundry = kinds "food 0.1 bandage 0.7", closet = kinds "bag 1.3",
}
-- What somebody of that past looks for even when nothing is lacking
local PASTS = {
    medic = kinds "medicine 1 bandage 0.4", cook = kinds "food 0.5", hunter = kinds "ammo 0.4 gun 0.3", soldier = kinds "ammo 0.4 gun 0.4", policeman = kinds "ammo 0.4 gun 0.3",
    veteran = kinds "ammo 0.4 gun 0.3", ranger = kinds "ammo 0.3 food 0.2", builder = kinds "weapon 0.4", mechanic = kinds "weapon 0.4", miner = kinds "weapon 0.3",
    camper = kinds "bag 0.3 food 0.2", scavenger = kinds "bag 0.4 weapon 0.3 food 0.3", trapper = kinds "weapon 0.3", athlete = kinds "food 0.3",
}
-- Whose way it is rather
local MANNERS = {
    soldier = { ready = 2.5 }, policeman = { ready = 2.5 }, veteran = { ready = 2 }, fireman = { ready = 1.5 }, hunter = { sneak = 2 }, trapper = { sneak = 2 },
    prisoner = { sneak = 1.5 }, scavenger = { sneak = 1.5 }, ranger = { sneak = 1.5 }, biker = { calm = 1.5 }, trucker = { calm = 1.5 }, punk = { calm = 1.5 }, clerk = { sneak = 1.5 },
}
-- Boxes of rounds, and how many are in one
local ROUNDS = { Bullets9mmBox = 50, Bullets45Box = 50, Bullets38Box = 50, Bullets357Box = 50, Bullets44Box = 20, ["308Box"] = 20, ["556Box"] = 20, ["3030Box"] = 20, ShotgunShellsBox = 25 }

local function off(npc) return L.off or npc.dead or npc.test and not npc.loots end

----- what things are good for -----

local function rag(item) return item:isCanBandage() and not item:getType():find("Dirty") and not item:isInfected() end

-- To the game some of it is food like any other. (0.11.0: cat treats for supper)
local PETS = { CatTreats = true, CatFoodBag = true, DogFoodBag = true, Dogfood = true, DogfoodOpen = true }

-- Ready to eat as it is; nobody lives on salt
local function meal(item)
    return item:IsFood() and not item:isRotten() and item:getHungerChange() < 0 and item:getScriptItem():isCantEat() ~= true
        and not item:isbDangerousUncooked() and not item:isSpice() and not PETS[item:getType()]
end

local function aid(item) return item:getDisplayCategory() == "FirstAid" and not item:isCanBandage() end

local function container(item) return instanceof(item, "InventoryContainer") end

local function forBack(item) return container(item) and item:canBeEquipped() == ItemBodyLocation.BACK end

local function bag(body)
    local worn = body:getClothingItem_Back()
    return worn and container(worn) and worn or nil
end

local function firearm(item) return instanceof(item, "HandWeapon") and item:isAimedFirearm() and not item:isBroken() end

local function named(item, name) return name ~= nil and (item:getFullType() == name or "Base." .. item:getType() == name) end

-- Rounds, a magazine with something in it or a box for this gun
local function feeds(gun, item)
    local kind = gun:getAmmoType()
    if kind and named(item, kind:getItemKey()) then return true end
    if gun:getMagazineType() and named(item, gun:getMagazineType()) then return item:getCurrentAmmoCount() > 0 end
    return ROUNDS[item:getType()] ~= nil and named(item, gun:getAmmoBox())
end

local function count(body, fits) return body:getInventory():getAllEvalRecurse(fits):size() end

-- Rounds it carries for it, in the pockets and in magazines; without any magazine they are of no use yet
local function rounds(body, gun)
    local magazine, n = gun:getMagazineType(), 0
    local all = body:getInventory():getAllEvalRecurse(function(i) return feeds(gun, i) end)
    for i = 0, all:size() - 1 do
        local item = all:get(i)
        n = n + (magazine and named(item, magazine) and item:getCurrentAmmoCount() or ROUNDS[item:getType()] or 1)
    end
    return n, magazine ~= nil and not gun:isContainsClip() and gun:getBestMagazine(body) == nil
end

function L.hungry(npc) return npc.body:getStats():get(CharacterStat.HUNGER) >= L.HUNGRY end

-- What it lacks, and how badly: kind -> 0 (nothing) to 3
function L.needs(npc)
    local body, n = npc.body, {}
    local rags, meals = count(body, rag), count(body, meal)
    n.bandage = math.max(0, L.ENOUGH.bandage - rags) / L.ENOUGH.bandage * 1.5
    if rags == 0 and T.Wounds.bleeding(npc) > 0 then n.bandage = 3 end
    n.food = math.max(0, L.ENOUGH.food - meals) / L.ENOUGH.food + (meals == 0 and (L.hungry(npc) and 1.5 or 0.3) or 0)
    local carried = T.Arms.carried(body)
    local hand = T.Arms.inHand(body) or carried[1]
    n.weapon = (not hand or T.Arms.worth(hand) < T.Arms.POOR) and 2 or #carried < 2 and 0.6 or 0.25
    local gun = T.Guns.carried(body)[1]
    n.gun = gun and 0 or 0.3
    n.ammo = 0
    if gun then
        local has, useless = rounds(body, gun)
        n.ammo = useless and 2 or math.max(0, 2 - has / math.max(1, gun:getMaxAmmo()))
    end
    local back = bag(body)
    n.bag = not back and 1.3 or back:getCapacity() < L.BAG_GOOD and 0.4 or 0
    n.medicine = 0
    for kind, more in pairs(PASTS[npc.past] or {}) do
        if kind ~= "medicine" or count(body, aid) < L.MOST.medicine then n[kind] = n[kind] + more end
    end
    return n
end

-- The greatest of them and which it is
function L.most(npc)
    local best, kind = 0, nil
    for k, value in pairs(L.needs(npc)) do if value > best then best, kind = value, k end end
    return best, kind
end

-- What it would do with this one: kind and how good it is, or nil. box: what else there is to take with it
local function use(npc, item, box)
    local body = npc.body
    if firearm(item) then
        local all = body:getInventory()
        if #T.Guns.carried(body) > 0 then return nil end
        -- An empty one with nothing to put in is an iron bar
        local function fits(i) return feeds(item, i) end
        local loaded = T.Guns.rounds(item) > 0 or all:getAllEvalRecurse(fits):size() > 0 or box and box:getAllEvalRecurse(fits):size() > 0
        return loaded and "gun" or nil, 1
    end
    if T.Arms.fit(item) then
        local hand, carried = T.Arms.inHand(body), T.Arms.carried(body)
        table.sort(carried, function(a, b) return T.Arms.worth(a) > T.Arms.worth(b) end)
        local worst = carried[L.MOST.weapon]        -- of those it would keep
        if T.Arms.better(item, hand) or T.Arms.worth(item) >= T.Arms.POOR and (#carried < L.MOST.weapon or T.Arms.better(item, worst)) then return "weapon", T.Arms.worth(item) end
        return nil
    end
    if forBack(item) then
        local back = bag(body)
        return item:getCapacity() >= (back and back:getCapacity() + L.BAG_MORE or 1) and "bag" or nil, item:getCapacity() / L.BAG_GOOD
    end
    if item:isCanBandage() then return rag(item) and count(body, rag) < L.MOST.bandage and "bandage" or nil, item:getBandagePower() / 4 end
    for _, gun in ipairs(T.Guns.carried(body)) do
        local has, useless = rounds(body, gun)
        if useless and named(item, gun:getMagazineType()) then return "ammo", 2 end
        if feeds(gun, item) then return has < gun:getMaxAmmo() * L.ROUNDS and "ammo" or nil, 1 end
    end
    if item:IsFood() then return meal(item) and count(body, meal) < L.MOST.food and "food" or nil, math.min(1.5, 0.5 - item:getHungerChange() * 3) end
    if aid(item) then return PASTS[npc.past] and PASTS[npc.past].medicine and count(body, aid) < L.MOST.medicine and "medicine" or nil, 1 end
    return nil
end

L.use, L.firearm = use, firearm

-- Where it would go: the hands need weapons, rounds and bandages in the pockets, the rest is for the bag
local function room(npc, item, kind)
    local body = npc.body
    if kind ~= "bag" and body:getInventoryWeight() + item:getActualWeight() > body:getMaxWeight() * L.LOAD then return nil end
    local back = bag(body)
    if (kind == "food" or kind == "medicine") and back and back:getInventory():hasRoomFor(body, item) then return back:getInventory() end
    return body:getInventory():hasRoomFor(body, item) and body:getInventory() or nil
end

L.room = room

-- The thing it wants most of what is in there, and what for; heavy: one that it would want but cannot carry. deep: in the bags in there as well
function L.pick(npc, box, deep)
    local needs, all = L.needs(npc), deep and box:getAllEvalRecurse(function() return true end) or box:getItems()
    local best, bestKind, bestScore, heavy = nil, nil, 0, nil
    for i = 0, all:size() - 1 do
        local item = all:get(i)
        local kind, good = use(npc, item, box)
        if kind then
            local score = (needs[kind] + 0.1) * good
            if score > bestScore then
                if room(npc, item, kind) then best, bestKind, bestScore = item, kind, score else heavy = heavy or item end
            end
        end
    end
    return best, bestKind, heavy
end

-- What it is better off without: broken, or the worst of more weapons than it needs
local function surplus(npc)
    local body = npc.body
    local broken = body:getInventory():getAllEvalRecurse(function(i) return instanceof(i, "HandWeapon") and i:isBroken() end)
    for i = 0, broken:size() - 1 do if broken:get(i) ~= body:getPrimaryHandItem() then return broken:get(i) end end
    local carried, worst = T.Arms.carried(body), nil
    if #carried <= L.MOST.weapon then return nil end
    for _, w in ipairs(carried) do
        if w ~= body:getPrimaryHandItem() and w ~= body:getSecondaryHandItem() and (not worst or T.Arms.worth(w) < T.Arms.worth(worst)) then worst = w end
    end
    return worst
end

----- with the hands -----

-- One kind of action for all of it: what it looks like, how long it takes, what has happened at the end
local Hands = ISBaseTimedAction:derive("ThoseWhoRemainHands")

function Hands:isValid() return not self.valid or self.valid() end

function Hands:start()
    self:setActionAnim(self.anim)
    for name, value in pairs(self.vars or {}) do self:setAnimVariable(name, value) end
    self:setOverrideHandModels(nil, self.model)
    if self.event then self.character:reportEvent(self.event) end
    if self.opens then self.character:getEmitter():playSound(self.opens) end
    if self.loop then self.sound = self.character:getEmitter():playSound(self.loop) end
end

local function silent(action)
    if action.sound then action.character:getEmitter():stopSound(action.sound) end
    action.sound = nil
end

function Hands:stop()
    silent(self)
    ISBaseTimedAction.stop(self)
end

function Hands:perform()
    silent(self)
    self.done = true
    self.does()
    ISBaseTimedAction.perform(self)
end

-- a: anim, vars, model, event, opens, loop, time, valid, does; says: the state meanwhile
function Hands:new(body, a)
    local o = ISBaseTimedAction.new(self, body)
    for key, value in pairs(a) do o[key] = value end
    o.loots = true
    o.stopOnWalk, o.stopOnAim, o.stopOnRun = false, false, true
    o.useProgressBar, o.ignoreHandsWounds = false, true
    o.maxTime = math.max(2, a.time)
    return o
end

local function begin(npc, a)
    T.People.start(npc, Hands:new(npc.body, a))
    npc.moved = nil
    return a.says
end

local function refresh(box)
    box:setDrawDirty(true)
    ISInventoryPage.renderDirty = true      -- the player may be looking at it
    if box:getParent() and not instanceof(box:getParent(), "IsoDeadBody") then ItemPicker.updateOverlaySprite(box:getParent()) end     -- the shelf looks emptier
end

-- For a scene, which puts everything back: into the box, or onto the square
local function remember(npc, item, box, square)
    if not npc.test then return end
    npc.haul = npc.haul or {}
    table.insert(npc.haul, { item = item, box = box, square = square })
end

local function lay(npc, item, square)
    square:AddWorldInventoryItem(item, 0.3 + ZombRand(5) / 10, 0.3 + ZombRand(5) / 10, 0)
    npc.leftLying = npc.leftLying or {}
    npc.leftLying[item] = true
end

local function low(anim) return { LootPosition = anim or "Low" } end

local function drop(npc, item)
    local body = npc.body
    return begin(npc, { anim = "Loot", vars = low(), time = L.DROP, says = "putting something down",
        valid = function() return item:getContainer() ~= nil and body:getCurrentSquare() ~= nil end,
        does = function()
            body:removeAttachedItem(item)
            item:getContainer():Remove(item)
            lay(npc, item, body:getCurrentSquare())
            remember(npc, item, nil)
            T.log("put down " .. item:getType() .. ": I have better", npc)
        end })
end

local function wear(npc, item)
    local body = npc.body
    return begin(npc, { anim = "WearClothing", vars = { WearClothingLocation = "" }, event = "EventWearClothing", loop = "RummageInInventory", time = L.WEAR, says = "putting on a bag",
        valid = function() return item:getContainer() == body:getInventory() end,
        does = function()
            local old = bag(body)
            RemainNative.putOn(body, item)
            if not old then
                T.log("on my back now: " .. item:getType(), npc)
                return
            end
            local from, things = old:getInventory(), {}
            for i = 0, from:getItems():size() - 1 do table.insert(things, from:getItems():get(i)) end
            for _, thing in ipairs(things) do
                local to = item:getInventory():hasRoomFor(body, thing) and item:getInventory() or body:getInventory()
                from:Remove(thing)
                to:AddItem(thing)
            end
            if bag(body) == old then body:removeWornItem(old) end
            if old:getContainer() then old:getContainer():Remove(old) end
            lay(npc, old, body:getCurrentSquare())
            remember(npc, old, nil)
            T.log(string.format("on my back now: %s, %d things moved over. %s stays here", item:getType(), #things, old:getType()), npc)
        end })
end

local function unpack(npc, item)
    local body = npc.body
    return begin(npc, { anim = "Loot", vars = low("Mid"), loop = "RummageInInventory", time = L.UNPACK, says = "unpacking rounds",
        valid = function() return item:getContainer() ~= nil end,
        does = function()
            local kind, n = nil, ROUNDS[item:getType()]
            for _, gun in ipairs(T.Guns.carried(body)) do if feeds(gun, item) then kind = gun:getAmmoType():getItemKey() end end
            if not kind then return end
            item:getContainer():Remove(item)
            for _ = 1, n do body:getInventory():AddItem(kind) end
            T.log(string.format("unpacked %s: %d rounds", item:getType(), n), npc)
        end })
end

local function eat(npc, item)
    local body = npc.body
    local sound = item:getCustomEatSound()
    return begin(npc, { anim = CharacterActionAnims.Eat, vars = { FoodType = item:getEatType() or "" }, model = item, event = "EventEating", loop = sound ~= "" and sound or "Eating",
        time = L.EAT, says = "eating",
        valid = function() return item:getContainer() ~= nil end,
        does = function()
            local mine, box = body:getInventory(), item:getContainer()
            if box ~= mine then
                box:Remove(item)
                mine:AddItem(item)
            end
            body:Eat(item, 1)
            T.log("ate " .. item:getType(), npc)
        end })
end

-- What it carries is put to use. What it is doing, or nil. sheds: what is worse is put down as well, only among cupboards
function L.uses(npc, now, sheds)
    local body = npc.body
    if T.People.inBlow(body) or T.Arms.helpless(npc) then return nil end
    local all = body:getInventory():getAllEvalRecurse(function(i) return forBack(i) or ROUNDS[i:getType()] ~= nil end)
    local back = bag(body)
    for i = 0, all:size() - 1 do
        local item = all:get(i)
        if forBack(item) then
            if item ~= back and item:getContainer() == body:getInventory() and item:getCapacity() >= (back and back:getCapacity() + L.BAG_MORE or 1) then return wear(npc, item) end
        else
            for _, gun in ipairs(T.Guns.carried(body)) do if feeds(gun, item) then return unpack(npc, item) end end
        end
    end
    local useless = sheds and surplus(npc)
    if useless then return drop(npc, useless) end
    if L.hungry(npc) then
        local food, best = body:getInventory():getAllEvalRecurse(meal), nil
        for i = 0, food:size() - 1 do
            if not best or food:get(i):getHungerChange() < best:getHungerChange() then best = food:get(i) end
        end
        if best then return eat(npc, best) end
    end
    return nil
end

----- a cupboard -----

local function open(npc, o, s)
    local body, box = npc.body, s.box
    local looks = box:isExplored() and box:getItems():size() or 4
    return begin(npc, { anim = "Loot", vars = low(box:getContainerPosition() or "Mid"), event = "EventLootItem", opens = not s.dead and box:getOpenSound() or nil, loop = "RummageInInventory", says = "searching",
        time = math.min(L.OPEN[3], L.OPEN[1] + L.OPEN[2] * looks),
        does = function()
            if not box:isExplored() then        -- the game fills it only now, as for a player
                ItemPicker.fillContainer(box, body)
                box:setExplored(true)
            end
            s.opened, o.opens = true, o.opens + 1
            refresh(box)
            local things = box:getItems()
            T.note(npc, string.format("searched %s in the %s: %d things", s.type, s.room, things:size()))
            if s.dead or o.manner == "sneak" or things:size() == 0 or ZombRand(100) >= L.MESS then return end
            local light, junk = {}, nil
            for i = 0, things:size() - 1 do
                if things:get(i):getActualWeight() <= 1 and not use(npc, things:get(i)) then table.insert(light, things:get(i)) end
            end
            if #light == 0 or not body:getCurrentSquare() then return end
            junk = light[ZombRand(#light) + 1]
            box:Remove(junk)
            lay(npc, junk, body:getCurrentSquare())
            remember(npc, junk, box)
            refresh(box)
            T.note(npc, "threw " .. junk:getType() .. " on the floor")
        end })
end

local function grab(npc, o, s, item, kind)
    local body, box, from = npc.body, s.box, item:getContainer()
    local mine = body:getInventory()
    return begin(npc, { anim = "Loot", vars = low(box:getContainerPosition() or "Mid"), event = "EventLootItem", loop = "RummageInInventory", says = "taking something",
        time = L.GRAB * math.min(3, item:getActualWeight()) * math.max(0.4, mine:getCapacityWeight() / math.max(1, mine:getMaxWeight())),
        valid = function() return item:getContainer() == from and (not s.dead or s.dead:getStaticMovingObjectIndex() ~= -1) end,
        does = function()
            local to = room(npc, item, kind)
            if not to then return end
            local left = s.dead and container(item) and T.Remains.shake(npc, item, box) or 0
            from:Remove(item)       -- the game takes it off a dead body as well
            if s.dead then
                item:setAttachedSlot(-1)
                item:setAttachedSlotType(nil)
                item:setAttachedToModel(nil)
            end
            to:AddItem(item)
            box:setHasBeenLooted(true)
            if left > 0 then T.note(npc, string.format("%d things out of the %s stay here", left, item:getType())) end
            refresh(box)
            remember(npc, item, box)
            table.insert(o.took, item:getType())
            npc.arms, npc.guns = nil, nil       -- look again what is the best of it
            if kind == "bandage" then npc.bindAt = 0 end
            body:getEmitter():playSound("StoreItemPlayerInventory")
            T.log(string.format("took %s from the %s in the %s, %s", item:getType(), s.type, s.room, kind), npc)
        end })
end

-- Off the ground, so that it can go somewhere else. The square it lay on, or nil
function L.pickUp(item)
    local world = item:getWorldItem()
    local square = world and world:getSquare()
    if not square then return nil end
    square:transmitRemoveItemFromSquare(world)
    world:removeFromWorld()
    world:removeFromSquare()
    world:setSquare(nil)
    item:setWorldItem(nil)
    return square
end

-- The same with what lies about; it has seen already what it is
local function take(npc, o, s, kind)
    local body, item = npc.body, s.item
    return begin(npc, { anim = "Loot", vars = low(), event = "EventLootItem", says = "taking something", time = L.GRAB * math.min(3, item:getActualWeight()),
        valid = function() return item:getWorldItem() ~= nil end,
        does = function()
            local to = room(npc, item, kind)
            local square = to and L.pickUp(item)
            if not square then return end
            to:AddItem(item)
            remember(npc, item, nil, square)
            table.insert(o.took, item:getType())
            npc.arms, npc.guns = nil, nil
            if kind == "bandage" then npc.bindAt = 0 end
            body:getEmitter():playSound("StoreItemPlayerInventory")
            T.log(string.format("took %s from the floor in the %s, %s", item:getType(), s.room, kind), npc)
        end })
end

-- How good the chances are in this one, for what is needed
function L.likely(s, kind)
    local room_ = ROOMS[s.room]
    return ((TYPES[s.type] or OTHER)[kind] or 0) * (room_ and room_[kind] or 1)
end

local function gapTo(body, s)
    return T.People.distance(body, s.x, s.y) + L.FLOOR * math.abs(s.z - math.floor(body:getZ()))
end

-- The next one worth it among those it has seen. all: the whole house, not only what is near
local function choose(npc, o, all)
    if o.dead then return T.Remains.next(npc, o) end
    if o.opens >= L.BOXES then return nil end
    local body, needs = npc.body, L.needs(npc)
    local best, bestScore
    for _, s in ipairs(RemainNative.stores(body, false) or {}) do
        local gap = gapTo(body, s)
        local locked = instanceof(s.object, "IsoThumpable") and s.object:isLockedToCharacter(body)
        if not o.opened[s.box] and not locked and (all or gap <= L.NEAR) then
            local score, what, most = 0, nil, 0
            for kind, need in pairs(needs) do
                local chance = need * L.likely(s, kind)
                score = score + chance
                if chance > most then what, most = kind, chance end
            end
            if score >= L.LEAST and (not best or score / (1 + L.FAR * gap) > bestScore) then
                best, bestScore = s, score / (1 + L.FAR * gap)
                best.what = what
            end
        end
    end
    for _, s in ipairs(RemainNative.lying(body) or {}) do
        local gap, item = gapTo(body, s), s.item
        if not o.opened[item] and not (npc.leftLying and npc.leftLying[item]) and (all or gap <= L.NEAR) then
            local kind, good = use(npc, item)
            local score = kind and room(npc, item, kind) and (needs[kind] + 0.1) * good * L.SURE / (1 + L.FAR * gap)
            if score and (not best or score > bestScore) then
                best, bestScore = s, score
                best.what, best.type = kind, item:getType() .. " on the floor"
            end
        end
    end
    return best
end

local function leave(npc, o, why)
    local s = o.search
    o.opened[s.box or s.item] = true
    if s.opened and not s.dead and s.box:getCloseSound() then npc.body:getEmitter():playSound(s.box:getCloseSound()) end
    if why then T.note(npc, string.format("leaving the %s in the %s: %s", s.type, s.room, why)) end
    o.search, o.x = nil, nil
end

-- No way to it: Clear.lua asks. False: it was not on its way to one
function L.blocked(npc, o)
    if not o.search then return false end
    leave(npc, o, "I do not get there")
    return true
end

-- One thought of the search. "far": on its way to o.x, y, z; what it is doing; nil: nothing more worth it here
-- face: how it turns to a point (Clear.lua)
function L.step(npc, o, now, all, face)
    local P, body = T.People, npc.body
    if not o.loot or off(npc) then return nil end
    local s = o.search
    if npc.action and npc.action.loots then
        if P.busy(npc) then return npc.action.says end
        if not npc.action.done and s then
            s.tries = s.tries + 1
            if s.tries >= L.TRIES then leave(npc, o, "always disturbed") s = nil end
        end
        npc.action = nil
    end
    if P.inBlow(body) or T.Arms.helpless(npc) then return "thinking" end
    if P.busy(npc) and not npc.action.location then return "thinking" end
    if not P.busy(npc) then
        local doing = T.Arms.rest(npc, now) or L.uses(npc, now, true)
        if doing then return doing end
    end
    if o.glanceAt then
        if now - o.glanceAt < L.GLANCE_MS then return "looking round" end
        o.glanceAt = nil
    end
    if not s then
        s = choose(npc, o, all)
        if not s then return nil end
        s.tries, s.at, o.search, o.gate = 0, now, s, nil
        o.x, o.y, o.z = s.stand:getX(), s.stand:getY(), s.stand:getZ()
        P.halt(npc)
        P.forget(npc)
        T.note(npc, string.format("to the %s in the %s, for %s", s.type, s.room, s.what))
    end
    if body:getCurrentSquare() ~= s.stand or P.distance(body, s.stand:getX() + 0.5, s.stand:getY() + 0.5) > 0.9 then
        if now - s.at > L.WALK_MS and not s.opened then
            leave(npc, o, "it takes too long")
            return "thinking"
        end
        o.x, o.y, o.z = s.stand:getX(), s.stand:getY(), s.stand:getZ()
        return "far"
    end
    if P.busy(npc) then P.halt(npc) end
    o.x = nil
    face(npc, s.x, s.y)
    if s.item then
        local kind = s.item:getWorldItem() and use(npc, s.item, o.dead and o.dead.box)
        if kind and room(npc, s.item, kind) then return take(npc, o, s, kind) end
        leave(npc, o)
        return "thinking"
    end
    if not s.opened then return open(npc, o, s) end
    local item, kind, heavy = L.pick(npc, s.box, s.dead ~= nil)
    if item then return grab(npc, o, s, item, kind) end
    leave(npc, o, heavy and heavy:getType() .. " is too heavy for me now")
    if ZombRand(100) < L.GLANCE[o.manner] then
        local there = RemainNative.lookout(body)
        if there then
            o.glanceAt = now
            face(npc, there.x, there.y)
            return "looking round"
        end
    end
    return "thinking"
end

----- its manner -----

local function key(house) return string.format("%d,%d", house.x, house.y) end

-- How it goes through this house, and why
function L.manner(npc)
    if npc.manner or L.force then return npc.manner or L.force, "told to" end
    local body, nerve = npc.body, T.Head.nerve(npc)
    local w, why = { calm = nerve * nerve, ready = 1, sneak = 1 / (nerve * nerve) }, "my way"
    for manner, times in pairs(MANNERS[npc.past] or {}) do w[manner] = w[manner] * times end
    if not T.Arms.inHand(body) and not T.Guns.armed(body) then w.ready, why = 0, "nothing in my hands" end
    if getSandboxOptions():getOptionByName("ZombieLore.Speed"):getValue() == 1 then w.calm = w.calm * L.SPRINTERS end
    if body:getBodyDamage():getOverallBodyHealth() < L.HURT then w.calm, w.sneak, why = w.calm * 0.3, w.sneak * 2, "I am hurt" end
    if RemainNative.heard(body, T.Clear.HEAR_TILES) > 0 then w.calm, why = 0, "there is somebody about" end
    local all = w.calm + w.ready + w.sneak
    local pick = ZombRand(1000) / 1000 * all
    for _, manner in ipairs(L.MANNERS) do
        pick = pick - w[manner]
        if pick < 0 then return manner, why end
    end
    return "sneak", why
end

local WORDS = { calm = "at ease", ready = "the weapon raised", sneak = "crouched", hurry = "in haste" }

-- Together with the order to go through a house
function L.begin(npc, o)
    if off(npc) then return end
    local why
    o.loot, o.opened, o.opens, o.took = true, {}, 0, {}
    o.key = key({ x = o.building:getDef():getX(), y = o.building:getDef():getY() })
    o.manner, why = L.manner(npc)
    local said = {}
    for kind, need in pairs(L.needs(npc)) do if need > 0.5 then table.insert(said, string.format("%s %.1f", kind, need)) end end
    table.sort(said)
    T.log(string.format("I search it %s (%s). I lack: %s", WORDS[o.manner], why, #said > 0 and table.concat(said, ", ") or "nothing much"), npc)
end

-- Steps in the house: no more strolling
function L.heard(npc, o)
    if not o.loot then return end
    if o.search or npc.action and npc.action.loots then T.log("I leave the cupboard: there is somebody", npc) end
    if o.manner ~= "calm" then return end
    o.manner = T.Head.nerve(npc) >= 1 and (T.Arms.inHand(npc.body) or T.Guns.armed(npc.body)) and "ready" or "sneak"
    T.log("no more strolling about: on with it " .. WORDS[o.manner], npc)
end

-- The house is done with, one way or another
function L.ends(npc, o)
    if not o.loot then return end
    npc.looted = npc.looted or {}
    npc.looted[o.key] = o.leftShut and "shut" or true
    npc.goesAt = T.People.now() + ZombRand(L.RESTS_MS[1], L.RESTS_MS[2])
    npc.lastLoot = { opens = o.opens, took = o.took, manner = o.manner, crept = o.crept }
    T.log(string.format("searched the house %s: %d cupboards, took %s", WORDS[o.manner], o.opens, #o.took > 0 and table.concat(o.took, ", ") or "nothing"), npc)
end

----- of its own accord -----

-- All doors are locked: is it worth a window?
function L.breaksIn(npc, o)
    if not o.own or L.most(npc) >= L.BREAKS then return true end
    o.leftShut = true
    return false
end

local homes

-- Where the player spends their time
local function home(house)
    homes = homes or ModData.getOrCreate("ThoseWhoRemain")
    return (homes[key(house)] or 0) >= L.HOME
end

local function lives()
    local player = getSpecificPlayer(0)
    local square = player and not player:isDead() and player:getCurrentSquare()
    local house = square and square:getBuilding()
    if not house or not house:getDef() then return end
    homes = homes or ModData.getOrCreate("ThoseWhoRemain")
    local at = string.format("%d,%d", house:getDef():getX(), house:getDef():getY())
    homes[at] = math.min(L.HOME, (homes[at] or 0) + 1)
end

-- Nothing to do: see to what it carries, and when something is lacking, off to a house. What it is doing, or nil
function L.rest(npc, now)
    if off(npc) then return nil end
    if npc.action and npc.action.loots then
        if T.People.busy(npc) then return npc.action.says end
        npc.action = nil
    end
    local o = npc.order
    if npc.threat and #npc.threat.list > 0 or npc.will or o.backAt then return nil end
    if now >= (npc.usesAt or 0) then
        npc.usesAt = now + 5000
        local doing = L.uses(npc, now)
        if doing then return doing end
    end
    if npc.told or o.after then return nil end
    npc.goesAt = npc.goesAt or now + L.GOES_MS[1]
    if now < npc.goesAt then return nil end
    npc.goesAt = now + ZombRand(L.GOES_MS[1], L.GOES_MS[2])
    if T.Wounds.enough(npc) or npc.body:getMoodles():getMoodleLevel(MoodleType.ENDURANCE) >= T.Head.TIRED then return nil end
    local need, kind = L.most(npc)
    if need < L.GOES then return nil end
    local best
    local function done(house)
        local was = npc.looted and npc.looted[key(house)]
        return was and (was ~= "shut" or need < L.BREAKS)
    end
    for _, house in ipairs(RemainNative.houses(npc.body, L.GOES_TILES)) do
        if house.rooms <= L.GOES_ROOMS and not done(house) and not home(house) and not T.Siren.shuns(house.building, house.x, house.y) and (not best or house.gap < best.gap) then best = house end
    end
    if not best then return nil end
    T.log(string.format("I need something: %s. There is a house, %.0f tiles away", kind, best.gap), npc)
    if T.Clear.begin(npc, best.inside, "for " .. kind) then
        npc.order.own = true
    else
        npc.looted = npc.looted or {}
        npc.looted[key(best)] = true
    end
    return "thinking"
end

----- for a scene -----

-- All it has taken or thrown about is where it was, and what it has put down is gone
function L.putBack(npc)
    local back, done = 0, {}
    for _, h in ipairs(npc.haul or {}) do
        local item = h.item
        local holds = item:getContainer()
        if not done[item] and (item:getWorldItem() or holds and holds ~= h.box) then
            done[item] = true
            L.pickUp(item)
            -- The box lets go of what is in the hands, not of what is worn
            if npc.body:getClothingItem_Back() == item then npc.body:removeWornItem(item) end
            npc.body:removeAttachedItem(item)
            if holds then holds:Remove(item) end
            if h.square then
                h.square:AddWorldInventoryItem(item, 0.5, 0.5, 0)
                back = back + 1
            elseif h.box then
                h.box:AddItem(item)
                refresh(h.box)
                back = back + 1
            end
        end
    end
    npc.haul = nil
    return back
end

Events.EveryTenMinutes.Add(function() if T.running then lives() end end)
Events.OnGameStart.Add(function() homes = nil end)
