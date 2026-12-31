-- A new body becomes a survivor: clothes, a weapon, a few things in the bag.
-- Clothes are the game's own outfits for survivors, in the version for the age of this world (Look.java). The weapon
-- comes from the game's list of what goes with that outfit (AttachedWeaponDefinitions): other mods add theirs there.

require "ThoseWhoRemain/Journal"
require "ThoseWhoRemain/Arms"

local T = ThoseWhoRemain
local L = {
    OUTFITS = { "Survivalist", "Survivalist02", "Survivalist03", "Survivalist04", "Survivalist05", "Bandit" },
    DIRT = 4,               -- spots on each piece of clothing, at most
    BLOOD = 2,
    -- When the outfit's own list has nothing for the hand
    WEAPONS = { "Base.BaseballBat", "Base.Crowbar", "Base.HandAxe", "Base.HuntingKnife", "Base.Machete", "Base.Hammer" },
    -- A second one, for when the first is gone: what hangs on a belt
    SIDEARMS = { "Base.HuntingKnife", "Base.HandAxe", "Base.Hammer", "Base.KitchenKnife", "Base.Nightstick", "Base.MeatCleaver", "Base.Screwdriver" },
    SIDEARM = 70,           -- so many of a hundred have one
    TRIES = 20,
    SKILL = { 2, 5 },       -- with the weapon it carries
    NIMBLE = { 1, 3 },
    WORN = { 40, 95 },      -- condition of the weapon, percent
    FOOD = { "Base.TinnedBeans", "Base.CannedChili", "Base.CannedCorn", "Base.BeefJerky", "Base.Crisps" },
}
T.Look = L

local function one(list) return list[ZombRand(#list) + 1] end

-- For the hand and not a gun: those come with the fights (step 2)
local function weapon(name)
    local item = type(name) == "string" and instanceItem(name) or nil
    if item and instanceof(item, "HandWeapon") and not item:isRanged() and not item:isBroken() then return item end
    return nil
end

function L.pickWeapon(outfit)
    local all = AttachedWeaponDefinitions and AttachedWeaponDefinitions.attachedWeaponCustomOutfit
    local mine = all and all[outfit] and all[outfit].weapons
    if mine and #mine > 0 then
        for _ = 1, L.TRIES do
            local kind = one(mine)
            local item = kind and kind.weapons and #kind.weapons > 0 and weapon(one(kind.weapons))
            if item then return item end
        end
    end
    return weapon(one(L.WEAPONS))
end

local function used(item)
    item:setCondition(math.max(1, math.floor(item:getConditionMax() * ZombRand(L.WORN[1], L.WORN[2] + 1) / 100)))
end

local function arm(body, item)
    if not item then return end
    body:getInventory():AddItem(item)
    used(item)
    RemainNative.equip(body, item, item:isTwoHandWeapon())
end

-- The better one is in the hand, the other on the belt if there is one, else among the things
local function second(body)
    if ZombRand(100) >= L.SIDEARM then return nil end
    local first, item = body:getPrimaryHandItem(), weapon(one(L.SIDEARMS))
    if not item or first and item:getType() == first:getType() then return nil end
    body:getInventory():AddItem(item)
    used(item)
    if T.Arms.find(body) == item then
        RemainNative.equip(body, item, item:isTwoHandWeapon())
        item = first
    end
    return item, item and T.Arms.hang(body, item)
end

local function pack(body)
    local bag = body:getClothingItem_Back()
    if not instanceof(bag, "InventoryContainer") then bag = nil end
    local inside = bag and bag:getInventory() or body:getInventory()
    for _ = 1, 1 + ZombRand(3) do inside:AddItem(one(L.FOOD)) end
    inside:AddItem("Base.WaterBottle")
    for _ = 1, 1 + ZombRand(3) do body:getInventory():AddItem("Base.RippedSheets") end
    return bag and bag:getType() or "no bag"
end

-- A new body can do nothing at all, not even what every new player can (the game gives those 5 and 5). One who has lived so
-- long is a fair hand with what they carry. One that has skills already keeps them
function L.skills(npc)
    local body = npc.body
    if body:getPerkLevel(Perks.Strength) > 0 or body:getPerkLevel(Perks.Fitness) > 0 then return end
    local function learn(perk, level)
        body:setPerkLevelDebug(perk, level)
        body:getXp():setXPToLevel(perk, level)
        return level
    end
    learn(Perks.Strength, 5)
    learn(Perks.Fitness, 5)
    local nimble = learn(Perks.Nimble, ZombRand(L.NIMBLE[1], L.NIMBLE[2] + 1))
    local said, known = "", {}
    for _, item in ipairs(T.Arms.carried(body)) do
        for category, perk in pairs({ AXE = "Axe", BLUNT = "Blunt", SMALL_BLUNT = "SmallBlunt", LONG_BLADE = "LongBlade", SMALL_BLADE = "SmallBlade",
                SPEAR = "Spear" }) do
            if not known[perk] and item:getScriptItem():containsWeaponCategory(WeaponCategory[category]) then
                known[perk] = true
                said = said .. string.format(", %s %d", perk, learn(Perks[perk], ZombRand(L.SKILL[1], L.SKILL[2] + 1)))
            end
        end
    end
    T.note(npc, string.format("skills: strength 5, fitness 5, nimble %d%s", nimble, said))
end

function L.make(npc)
    local body = npc.body
    local outfit = RemainNative.outfitForNow(one(L.OUTFITS))
    if not RemainNative.dress(body, outfit) then T.log("PROBLEM the game has no outfit " .. tostring(outfit), npc) end
    RemainNative.wearOut(body, L.DIRT, L.BLOOD)
    npc.outfit = outfit
    arm(body, L.pickWeapon(outfit))
    local bag = pack(body)
    local other, slot = second(body)
    local hand = body:getPrimaryHandItem()
    T.note(npc, string.format("looks: %s, %d pieces, %s; in hand %s, besides %s", outfit, body:getWornItems():size(), bag, hand and hand:getType() or "nothing",
        other and other:getType() .. " (" .. (slot or "among the things") .. ")" or "nothing"))
    L.skills(npc)
end
