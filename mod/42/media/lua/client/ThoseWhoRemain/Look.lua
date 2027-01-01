-- A new body becomes a survivor: clothes, a weapon, a few things in the bag.
-- Clothes are the game's own outfits for survivors, in the version for the age of this world (Look.java). The weapon
-- comes from the game's list of what goes with that outfit (AttachedWeaponDefinitions): other mods add theirs there.

require "ThoseWhoRemain/Journal"
require "ThoseWhoRemain/Arms"
require "ThoseWhoRemain/Guns"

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
    -- A gun besides: so many of a hundred have one where guns turn up as often as in the game's own setting "Apocalypse"
    GUN = 25,
    GUN_LOOT = 1.2,         -- that setting: RangedWeaponLootNew; none are found: nobody has one
    GUN_MOST = 60,
    GUNS = { "Base.Pistol", "Base.Pistol2", "Base.Revolver", "Base.Revolver_Short", "Base.Shotgun", "Base.DoubleBarrelShotgun", "Base.HuntingRifle", "Base.VarmintRifle" },
    LONG_GUN = 30,          -- so many of these a long one, from this list; the others as the outfit has it
    MAGAZINES = { 0, 2 },   -- to change
    ROUNDS = { 0.5, 2.5 },  -- for guns without one: so many times what goes in
    AIMING = { 1, 4 },
    RELOADING = { 1, 4 },
    TRIES = 20,
    SKILL = { 2, 5 },       -- with the weapon it carries
    NIMBLE = { 1, 3 },
    WORN = { 40, 95 },      -- condition of the weapon, percent
    FOOD = { "Base.TinnedBeans", "Base.CannedChili", "Base.CannedCorn", "Base.BeefJerky", "Base.Crisps" },
}
T.Look = L

local function one(list) return list[ZombRand(#list) + 1] end

-- For the hand, or a gun
local function weapon(name, gun)
    local item = type(name) == "string" and instanceItem(name) or nil
    if not item or not instanceof(item, "HandWeapon") or item:isBroken() or item:isRanged() ~= (gun == true) then return nil end
    if gun and not (item:isAimedFirearm() and item:getAmmoType()) then return nil end
    return item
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

-- The outfit's own, and what it is carried in
function L.pickGun(outfit)
    local all = AttachedWeaponDefinitions and AttachedWeaponDefinitions.attachedWeaponCustomOutfit
    local mine = all and all[outfit] and all[outfit].weapons
    if mine and #mine > 0 and ZombRand(100) >= L.LONG_GUN then
        for _ = 1, L.TRIES do
            local kind = one(mine)
            local item = kind and kind.weapons and #kind.weapons > 0 and weapon(one(kind.weapons), true)
            if item then return item, kind.ensureItem end
        end
    end
    return weapon(one(L.GUNS), true)
end

local function gunChance()
    local option = getSandboxOptions():getOptionByName("RangedWeaponLootNew")
    local often = option and tonumber(option:getValue()) or L.GUN_LOOT
    return math.min(L.GUN_MOST, L.GUN * often / L.GUN_LOOT)
end

-- Loaded, and with some rounds more
function L.ammo(body, gun)
    local mine, most = body:getInventory(), gun:getMaxAmmo()
    local magazine = gun:getMagazineType()
    local function some() return ZombRand(math.ceil(most / 2), most + 1) end
    gun:setCurrentAmmoCount(some())
    if gun:haveChamber() then gun:setRoundChambered(true) end
    if magazine then
        gun:setContainsClip(true)
        for _ = 1, ZombRand(L.MAGAZINES[1], L.MAGAZINES[2] + 1) do
            local more = instanceItem(magazine)
            if more then
                more:setCurrentAmmoCount(some())
                mine:AddItem(more)
            end
        end
    else
        for _ = 1, ZombRand(math.floor(most * L.ROUNDS[1]), math.floor(most * L.ROUNDS[2]) + 1) do mine:AddItem(gun:getAmmoType():getItemKey()) end
    end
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

-- A few have a gun: in its holster or on the back, not in the hand. Shots are for when it matters
local function gun(body, outfit)
    if ZombRand(100) >= gunChance() then return nil end
    local item, holster = L.pickGun(outfit)
    if not item then return nil end
    body:getInventory():AddItem(item)
    used(item)
    L.ammo(body, item)
    local slot = T.Arms.hang(body, item)
    if not slot and holster then
        local cloth = instanceItem(holster)
        if cloth then
            RemainNative.putOn(body, cloth)
            slot = T.Arms.hang(body, item)
        end
    end
    return item, slot
end

local function pack(body)
    local bag = body:getClothingItem_Back()
    if not instanceof(bag, "InventoryContainer") then bag = nil end
    local inside = bag and bag:getInventory() or body:getInventory()
    for _ = 1, 1 + ZombRand(3) do inside:AddItem(one(L.FOOD)) end
    inside:AddItem("Base.WaterBottle")
    for _ = 1, 3 + ZombRand(4) do body:getInventory():AddItem("Base.RippedSheets") end
    if ZombRand(3) == 0 then inside:AddItem("Base.Bandage") end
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
    if #T.Guns.carried(body) > 0 then
        said = said .. string.format(", aiming %d, reloading %d", learn(Perks.Aiming, ZombRand(L.AIMING[1], L.AIMING[2] + 1)),
            learn(Perks.Reloading, ZombRand(L.RELOADING[1], L.RELOADING[2] + 1)))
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
    local shoots, where = gun(body, outfit)
    local hand = body:getPrimaryHandItem()
    if shoots then T.note(npc, string.format("has a gun: %s (%s), %d more", T.Guns.describe(shoots), where or "among the things", T.Guns.spare(body, shoots))) end
    T.note(npc, string.format("looks: %s, %d pieces, %s; in hand %s, besides %s", outfit, body:getWornItems():size(), bag, hand and hand:getType() or "nothing",
        other and other:getType() .. " (" .. (slot or "among the things") .. ")" or "nothing"))
    L.skills(npc)
end

-- For tests: this gun in its hand, loaded
function L.giveGun(npc, name)
    local body, item = npc.body, weapon(name, true)
    if not item then return nil end
    body:getInventory():AddItem(item)
    L.ammo(body, item)
    RemainNative.equip(body, item, item:isTwoHandWeapon())
    for _, perk in ipairs({ Perks.Aiming, Perks.Reloading }) do
        if body:getPerkLevel(perk) == 0 then
            body:setPerkLevelDebug(perk, 3)
            body:getXp():setXPToLevel(perk, 3)
        end
    end
    npc.arms, npc.guns, npc.gunOff, npc.gunAt = nil, nil, nil, nil
    return item
end
