-- A new body becomes a survivor: clothes, a weapon, a few things in the bag. Who it was and what that means for all this is
-- chosen in Wardrobe.lua; how long it has been going on says Stage.lua. One in the game's own outfit gets a weapon from
-- the game's list of what goes with it (AttachedWeaponDefinitions): other mods add theirs there.

require "ThoseWhoRemain/Journal"
require "ThoseWhoRemain/Arms"
require "ThoseWhoRemain/Guns"
require "ThoseWhoRemain/Stage"
require "ThoseWhoRemain/Wardrobe"

local T = ThoseWhoRemain
local L = {
    -- By stage
    DIRT = { 2, 4, 6, 8 },  -- spots on each piece of clothing, at most
    BLOOD = { 1, 2, 3, 3 },
    HOLES = { 3, 8, 15, 20 },   -- so many of a hundred pieces have one
    WORN = { { 60, 100 }, { 45, 95 }, { 35, 85 }, { 25, 80 } },     -- condition of the weapons, percent
    SKILL = { { 1, 3 }, { 1, 4 }, { 2, 5 }, { 3, 6 } },             -- with the weapon it carries
    SHOOTS = { { 0, 2 }, { 1, 3 }, { 1, 4 }, { 2, 5 } },            -- aiming and reloading
    NIMBLE = { { 0, 2 }, { 1, 3 }, { 1, 3 }, { 2, 4 } },
    BODY = { { 4, 6 }, { 4, 6 }, { 4, 7 }, { 5, 7 } },              -- strength, fitness
    SIDEARMS = nil,         -- for tests: instead of those that go with who it was
    SIDEARM = 70,           -- a second weapon, for when the first is gone: so many of a hundred have one
    -- A gun besides: so many of a hundred have one where guns turn up as often as in the game's own setting "Apocalypse"
    GUN = 25,
    GUN_LOOT = 1.2,         -- that setting: RangedWeaponLootNew; none are found: nobody has one
    GUN_MOST = 60,
    LONG_GUN = 30,          -- so many of these from Wardrobe.lua; the others as the game's outfit has it
    MAGAZINES = { 0, 2 },   -- to change
    ROUNDS = { 0.5, 2.5 },  -- for guns without one: so many times what goes in
    TRIES = 20,
}
T.Look = L

local function one(list) return list[ZombRand(#list) + 1] end

-- The game's own outfit for that stage. By the days: what the game makes of it, and mods with it
local LATER = { "", "_Mid", "_Late", "_Late" }
local function outfitFor(outfit, stage, byDays)
    if byDays then return RemainNative.outfitForNow(outfit) end
    return outfit .. (outfit == "Bandit" and stage == 1 and "_Early" or LATER[stage])
end

-- For the hand, or a gun
local function weapon(name, gun)
    local item = type(name) == "string" and instanceItem(name) or nil
    if not item or not instanceof(item, "HandWeapon") or item:isBroken() or item:isRanged() ~= (gun == true) then return nil end
    if gun and not (item:isAimedFirearm() and item:getAmmoType()) then return nil end
    return item
end

local function from(list)
    local name = T.Wardrobe.pick(list)
    return name and weapon("Base." .. name)
end

function L.pickWeapon(outfit, plan)
    local all = AttachedWeaponDefinitions and AttachedWeaponDefinitions.attachedWeaponCustomOutfit
    local mine = all and all[outfit] and all[outfit].weapons
    if mine and #mine > 0 then
        for _ = 1, L.TRIES do
            local kind = one(mine)
            local item = kind and kind.weapons and #kind.weapons > 0 and weapon(one(kind.weapons))
            if item then return item end
        end
    end
    return from(plan and plan.hand) or weapon("Base.Crowbar")
end

-- The outfit's own, and what it is carried in
function L.pickGun(outfit, plan)
    local all = AttachedWeaponDefinitions and AttachedWeaponDefinitions.attachedWeaponCustomOutfit
    local mine = all and all[outfit] and all[outfit].weapons
    if mine and #mine > 0 and ZombRand(100) >= L.LONG_GUN then
        for _ = 1, L.TRIES do
            local kind = one(mine)
            local item = kind and kind.weapons and #kind.weapons > 0 and weapon(one(kind.weapons), true)
            if item then return item, kind.ensureItem end
        end
    end
    local item = weapon("Base." .. T.Wardrobe.pick(plan.guns), true)
    return item, item and not item:isTwoHandWeapon() and "Base." .. one(plan.holsters) or nil
end

local function gunChance(plan)
    local option = getSandboxOptions():getOptionByName("RangedWeaponLootNew")
    local often = option and tonumber(option:getValue()) or L.GUN_LOOT
    return math.min(L.GUN_MOST, L.GUN * plan.times * often / L.GUN_LOOT)
end

-- Loaded, and with some rounds more
function L.ammo(body, gun, part)
    part = part or 1
    local mine, most = body:getInventory(), gun:getMaxAmmo()
    local magazine = gun:getMagazineType()
    local function some() return math.max(1, math.floor(ZombRand(math.ceil(most / 2), most + 1) * part)) end
    gun:setCurrentAmmoCount(some())
    if gun:haveChamber() then gun:setRoundChambered(true) end
    if magazine then
        gun:setContainsClip(true)
        for _ = 1, math.floor(ZombRand(L.MAGAZINES[1], L.MAGAZINES[2] + 1) * part + 0.5) do
            local more = instanceItem(magazine)
            if more then
                more:setCurrentAmmoCount(some())
                mine:AddItem(more)
            end
        end
    else
        for _ = 1, math.floor(ZombRand(math.floor(most * L.ROUNDS[1]), math.floor(most * L.ROUNDS[2]) + 1) * part) do mine:AddItem(gun:getAmmoType():getItemKey()) end
    end
end

local function used(item, stage)
    local worn = L.WORN[stage]
    item:setCondition(math.max(1, math.floor(item:getConditionMax() * ZombRand(worn[1], worn[2] + 1) / 100)))
end

local function arm(body, item, stage)
    if not item then return end
    body:getInventory():AddItem(item)
    used(item, stage)
    RemainNative.equip(body, item, item:isTwoHandWeapon())
end

-- The better one is in the hand, the other on the belt if there is one, else among the things
local function second(body, plan)
    if ZombRand(100) >= L.SIDEARM then return nil end
    local first, item = body:getPrimaryHandItem(), L.SIDEARMS and weapon(one(L.SIDEARMS)) or from(plan.belt)
    if not item or first and item:getType() == first:getType() then return nil end
    body:getInventory():AddItem(item)
    used(item, plan.stage)
    if T.Arms.find(body) == item then
        RemainNative.equip(body, item, item:isTwoHandWeapon())
        item = first
    end
    return item, item and T.Arms.hang(body, item)
end

-- A few have a gun: in its holster or on the back, not in the hand. Shots are for when it matters
local function gun(body, outfit, plan)
    if ZombRand(100) >= gunChance(plan) then return nil end
    local item, holster = L.pickGun(outfit, plan)
    if not item then return nil end
    body:getInventory():AddItem(item)
    used(item, plan.stage)
    L.ammo(body, item, plan.ammo)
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

local function pack(body, plan)
    local bag = body:getClothingItem_Back()
    if not instanceof(bag, "InventoryContainer") then bag = nil end
    local inside = bag and bag:getInventory() or body:getInventory()
    for _ = 1, 1 + ZombRand(3) do inside:AddItem("Base." .. one(plan.food)) end
    inside:AddItem("Base.WaterBottle")
    for _ = 1, 3 + ZombRand(4) do body:getInventory():AddItem("Base." .. one(plan.rags)) end
    for _, thing in ipairs(plan.things) do inside:AddItem("Base." .. thing) end
    return bag and bag:getType() or "no bag"
end

-- A new body can do nothing at all, not even what every new player can (the game gives those 5 and 5). One who has lived so
-- long is a fair hand with what they carry. One that has skills already keeps them
function L.skills(npc, plan)
    local body = npc.body
    local stage = plan and plan.stage or T.Stage.now()
    local more, fit = plan and plan.skills or {}, plan and plan.body or 0
    if body:getPerkLevel(Perks.Strength) > 0 or body:getPerkLevel(Perks.Fitness) > 0 then return end
    local function learn(perk, level)
        body:setPerkLevelDebug(perk, level)
        body:getXp():setXPToLevel(perk, level)
        return level
    end
    local strength, fitness = learn(Perks.Strength, math.min(9, T.Stage.fitness(L.BODY[stage]) + fit)), learn(Perks.Fitness, math.min(9, T.Stage.fitness(L.BODY[stage]) + fit))
    local nimble = learn(Perks.Nimble, T.Stage.level(L.NIMBLE[stage], more.Nimble))
    if more.Doctor then learn(Perks.Doctor, T.Stage.level({ 0, 2 }, more.Doctor)) end
    local said, known = "", {}
    for _, item in ipairs(T.Arms.carried(body)) do
        for category, perk in pairs({ AXE = "Axe", BLUNT = "Blunt", SMALL_BLUNT = "SmallBlunt", LONG_BLADE = "LongBlade", SMALL_BLADE = "SmallBlade",
                SPEAR = "Spear" }) do
            if not known[perk] and item:getScriptItem():containsWeaponCategory(WeaponCategory[category]) then
                known[perk] = true
                said = said .. string.format(", %s %d", perk, learn(Perks[perk], T.Stage.level(L.SKILL[stage], more[perk])))
            end
        end
    end
    if #T.Guns.carried(body) > 0 then
        said = said .. string.format(", aiming %d, reloading %d", learn(Perks.Aiming, T.Stage.level(L.SHOOTS[stage], more.Aiming)),
            learn(Perks.Reloading, T.Stage.level(L.SHOOTS[stage], more.Reloading)))
    end
    T.note(npc, string.format("skills: strength %d, fitness %d, nimble %d%s", strength, fitness, nimble, said))
end

function L.make(npc)
    local body = npc.body
    local stage, byDays = T.Stage.now()
    local plan = T.Wardrobe.choose(stage, getClimateManager():getTemperature())
    local outfit = plan.outfit and outfitFor(plan.outfit, stage, byDays)
    if outfit then
        if not RemainNative.dress(body, outfit) then T.log("PROBLEM the game has no outfit " .. tostring(outfit), npc) end
        for _, name in ipairs(plan.clothes) do
            local item = instanceItem("Base." .. name)
            if item then RemainNative.putOn(body, item) end
        end
    else
        local names = {}
        for i, name in ipairs(plan.clothes) do names[i] = "Base." .. name end
        local missing = RemainNative.dressIn(body, names)
        if missing ~= "" then T.log("PROBLEM the game cannot dress it in " .. missing, npc) end
    end
    RemainNative.groom(body, stage, plan.wild == true)
    RemainNative.wearOut(body, L.DIRT[stage], L.BLOOD[stage], L.HOLES[stage])
    npc.past, npc.outfit = plan.past, outfit or T.Wardrobe.describe(plan)
    arm(body, L.pickWeapon(outfit, plan), stage)
    local bag = pack(body, plan)
    local other, slot = second(body, plan)
    local shoots, where = gun(body, outfit, plan)
    local hand = body:getPrimaryHandItem()
    if shoots then T.note(npc, string.format("has a gun: %s (%s), %d more", T.Guns.describe(shoots), where or "among the things", T.Guns.spare(body, shoots))) end
    T.note(npc, string.format("looks: %s, stage %d%s, mark: %s; %d pieces, %s; in hand %s, besides %s", plan.past == "wanderer" and "wanderer, " .. outfit or npc.outfit, stage, byDays and "" or " (chosen)", plan.mark, body:getWornItems():size(), bag, hand and hand:getType() or "nothing",
        other and other:getType() .. " (" .. (slot or "among the things") .. ")" or "nothing"))
    L.skills(npc, plan)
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
