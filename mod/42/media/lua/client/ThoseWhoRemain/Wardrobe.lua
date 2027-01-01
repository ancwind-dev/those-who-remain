-- Who somebody was before, and what the time since has made of them: clothes, armour, weapons, what is in the bag. Nobody comes
-- out of a list as a whole: each piece is chosen for itself, from what such a person had, from what anybody finds, and the
-- longer it lasts the more from what people make themselves, each in their own fashion (hides, denim, tarps; armour of bones,
-- tyres, scrap). What was chosen lately is avoided, so that two in a row do not look alike.
-- One of them, the wanderer, wears the game's own outfits for survivors: mods that change these change our people too.
-- All names are items of the game, without "Base."; java/test/NamesRun.java checks that they exist. No jokes and no masks for fun.

local T = ThoseWhoRemain
local W = {
    -- By stage, see Stage.lua. So many of a hundred ...
    MADE = { 3, 15, 40, 65 },           -- ... pieces of clothing are home-made
    MADE_WEAPON = { 5, 30, 50, 65 },
    ARMOUR = { 20, 40, 70, 85 },        -- ... wear some armour ...
    PIECES = { { 1, 1 }, { 1, 2 }, { 1, 3 }, { 2, 4 } },   -- ... so many pieces, left and right count as one
    OWN = 65,                           -- ... pieces are from what they were before
    ODD = 35,                           -- ... pads are only on one side
    MIXED = 30,                         -- ... pieces of armour are of another kind than the rest
    HAT = 60, HANDS = 45, EYES = 18, FACE = 12, NECK = 15, BAG = 85, SECOND = 65, VEST = 60,
    MARKS = { 1, 2 },                   -- things one remembers them by
    KEEPSAKE = 45,
    GUNS = { 1.1, 1, 0.8, 0.55 },       -- times the chance for a gun
    AMMO = { 1, 0.8, 0.6, 0.4 },
    HOT = 24, COLD = 8,                 -- degrees
    COAT = { hot = 12, mild = 55, cold = 100 },
    LATELY = 24,                        -- things not to be repeated
    LATELY_PASTS = 6,
    TRIES = 8,
    only = nil,                         -- for tests: everybody was this
    lately = {}, pasts = {},
}
T.Wardrobe = W

local function words(text)
    local list = {}
    for word in text:gmatch("%S+") do table.insert(list, word) end
    return list
end

----- what anybody finds -----

local ANY = {
    shirt = words [[Tshirt_WhiteTINT Tshirt_DefaultTEXTURE_TINT Tshirt_DefaultDECAL_TINT Tshirt_WhiteLongSleeveTINT Tshirt_Rock Tshirt_Rock2 Tshirt_Metal
        Tshirt_BluesCountry Tshirt_Indie Tshirt_HipHop Tshirt_EMD Tshirt_Sport Tshirt_PoloTINT Tshirt_PoloStripedTINT Vest_DefaultTEXTURE_TINT Tshirt_McCoys
        Tshirt_Fossoil Tshirt_Gas2Go Tshirt_ThunderGas Tshirt_ValleyStation Tshirt_OliveDrab]],
    top = words [[Shirt_Denim Shirt_Lumberjack Shirt_Lumberjack_Green Shirt_Lumberjack_TINT Shirt_FormalTINT Shirt_Workman Jumper_RoundNeck Jumper_PoloNeck Jumper_VNeck
        Jumper_DiamondPatternTINT HoodieDOWN_WhiteTINT HoodieDOWN_WhiteTINT Shirt_OliveDrab Shirt_FormalWhite_ShortSleeveTINT]],
    legs = words [[Trousers_Denim Trousers_JeanBaggy Trousers_WhiteTINT Trousers_Black Trousers_NavyBlue Trousers_Sport Trousers_OliveDrab Trousers
        TrousersMesh_DenimLight Trousers_Padded]],
    short = words [[Shorts_LongDenim Shorts_LongSport Shorts_ShortDenim Shorts_OliveDrabLong]],
    feet = words [[Shoes_TrainerTINT Shoes_BlueTrainers Shoes_RedTrainers Shoes_Brown Shoes_Black Shoes_BlackBoots Shoes_WorkBoots Shoes_HikingBoots Shoes_Strapped
        Shoes_RidingBoots]],
    coat = words [[Jacket_Black Jacket_NavyBlue Jacket_WhiteTINT Jacket_Varsity Jacket_Leather Jacket_LeatherBlack Jacket_LeatherBrown Jacket_PaddedDOWN Jacket_CoatArmy
        Suit_JacketTINT JacketLong_Random JacketLong_Black PonchoGreenDOWN PonchoYellowDOWN Jacket_Shellsuit_TINT]],
    warm = words [[Jacket_PaddedDOWN Jacket_Padded_HuntingCamoDOWN Jacket_CoatArmy JacketLong_Black JacketLong_Random Jacket_SheepSkin]],
    hat = words [[Hat_BaseballCapTINT Hat_BaseballCapBlue Hat_BaseballCapRed Hat_BaseballCapGreen Hat_BaseballCapKY Hat_BaseballCap_Fossoil Hat_BaseballCap_Gas2Go
        Hat_BaseballCap_KnoxDistillery Hat_BaseballCap_LouisvilleBruiser Hat_BaseballCap_AmericanTire Hat_Beany Hat_Bandana Hat_BandanaTINT Hat_BandanaTied
        Hat_BandanaTiedTINT Hat_BucketHat Hat_Fedora Hat_BonnieHat Hat_StrawHat Hat_Beret Hat_Sweatband Hat_BicycleHelmet Hat_GolfHatTINT]],
    warmHat = words [[Hat_WinterHat Hat_WoolyHat Hat_Beany Hat_EarMuffs Hat_Raccoon Hat_WinterHat_SheepSkin]],
    hands = words [[Gloves_FingerlessGloves Gloves_FingerlessLeatherGloves Gloves_FingerlessLeatherGloves_Black Gloves_FingerlessLeatherGloves_Brown
        Gloves_LeatherGloves Gloves_LeatherGlovesBlack Gloves_LeatherGlovesBrown Gloves_WhiteTINT]],
    eyes = words [[Glasses_Aviators Glasses_Sun Glasses_SunCheap Glasses_Macho Glasses_Normal Glasses_Round_Normal Glasses_Round_Shades Glasses_Normal_HornRimmed
        Glasses_SafetyGoggles Glasses_Shooting Glasses_SkiGoggles Glasses_OldWeldingGoggles Glasses_70s_Gold]],
    face = words [[Hat_BandanaMask Hat_BandanaMask_Green Hat_BandanaMaskTINT Hat_RagBandanaMask ShemaghScarfFace ShemaghScarfFace_Green Hat_DustMask Hat_BuildersRespirator]],
    neck = words [[ShemaghScarf ShemaghScarf_Green Scarf_White Scarf_StripeBlackWhite Scarf_StripeBlueWhite Scarf_StripeRedWhite]],
    bag = words [[Bag_Schoolbag Bag_Schoolbag_Travel Bag_Schoolbag_Patches Bag_NormalHikingBag Bag_BigHikingBag Bag_HikingBag_Travel Bag_BigHikingBag_Travel Bag_DuffelBag
        Bag_DuffelBagTINT Bag_SurvivorBag Bag_ALICEpack Bag_WorkerBag]],
    socks = words [[Socks_Ankle Socks_Long Socks_Heavy Socks_Long_Black]],
    vest = words [[Vest_Hunting_Khaki Vest_Hunting_Grey Vest_Leather Vest_HighViz Vest_Trucker Vest_WaistcoatTINT]],
    hand = words [[BaseballBat Crowbar HandAxe Axe Machete Hammer PipeWrench Shovel GardenFork LeadPipe MetalPipe IronBar TireIron Golfclub BaseballBat_Metal Nightstick
        PickAxe WoodAxe FireplacePoker Wrench ClubHammer]],
    belt = words [[HuntingKnife KitchenKnife Hammer HandAxe Screwdriver MeatCleaver LargeKnife BreadKnife Wrench TireIron BallPeenHammer IcePick KnifePocket]],
    guns = words [[Pistol Pistol2 Revolver Revolver_Short Shotgun DoubleBarrelShotgun HuntingRifle VarmintRifle]],
}

----- what they make themselves, each in one fashion -----

local MADE = {
    hide = { coat = words [[Jacket_Hide Jacket_DeerHide Jacket_CowHide Jacket_AngusHide Jacket_HolsteinHide Jacket_SimmentalHide Jacket_SheepSkin JacketLong_Hide JacketLong_CowHide
            JacketLong_SheepSkin LongCoat_Hide]], top = words [[Vest_Hide Vest_DeerHide Vest_AngusHide Vest_HolsteinHide Hoodie_Hide_DOWN]],
        legs = words [[Trousers_Hide Trousers_DeerHide Trousers_FaunHide Trousers_LeatherCrafted Trousers_SheepSkin]],
        feet = words [[Shoes_HideBoots Shoes_CrudeLeatherFootwear Shoes_LeatherWrap]], hat = words [[Hat_HideHat Hat_Raccoon Hat_WinterHat_SheepSkin Hat_Cowboy_CowHide Hat_Cowboy_Angus
            Hat_Cowboy_Holstein Hat_LeatherStripTied]], hands = words [[Gloves_LeatherWrap]], bag = words [[Bag_CrudeLeatherBag Bag_HideSlingBag Bag_CraftedFramepack_Large]],
        neck = words [[Gorget_Leather Gorget_LeatherWrap]] },
    denim = { coat = words [[Vest_Leather Jacket_Leather_Punk]], top = words [[Shirt_Crafted_Denim Shirt_Crafted_DenimBlack Shirt_Crafted_DenimLight Shirt_NoSleeves_Crafted_Denim
            Shirt_NoSleeves_Crafted_DenimBlack]], legs = words [[Trousers_Crafted_Denim Trousers_Crafted_DenimLight Trousers_Crafted_DenimBlack Trousers_Crafted_DenimRandom]],
        feet = words [[Shoes_DenimWrap Shoes_TireSandals]], hat = words [[Hat_RagBandana Hat_RagBandanaTied]], hands = words [[Gloves_DenimWrap]],
        bag = words [[Bag_SheetSlingBag Bag_CraftedFramepack_Small]], neck = words [[Gorget_Denim]] },
    burlap = { coat = words [[PonchoTarpDOWN Jacket_Hide]], top = words [[Shirt_Crafted_Burlap Shirt_Crafted_Cotton Shirt_NoSleeves_Crafted_Burlap Shirt_NoSleeves_Crafted_Cotton]],
        legs = words [[Trousers_Crafted_Burlap Trousers_Crafted_Cotton]], feet = words [[Shoes_BurlapWrap Shoes_RagWrap Shoes_Twine]], hat = words [[Hat_RagBandana Hat_RagBandanaTied
            Hat_ShemaghFull_Burlap Hat_ShemaghFull_Cotton Hat_ShemaghFace_Burlap]], hands = words [[Gloves_BurlapWrap Gloves_RagWrap]],
        bag = words [[Bag_SheetSlingBag Bag_CraftedFramepack_Small Bag_CraftedFramepack_Large2]], neck = words [[Gorget_Burlap Gorget_Rag]] },
    tarp = { coat = words [[PonchoTarpDOWN PonchoGarbageBagDOWN]], top = words [[Vest_Tarp Vest_Garbage]], legs = words [[Trousers_Crafted_DenimRandom Trousers_Crafted_Cotton]],
        feet = words [[Shoes_TarpWrap Shoes_TireSandals]], hat = words [[Hat_TarpHat Hat_RagBandana]], hands = words [[Gloves_TarpWrap]],
        bag = words [[Bag_CrudeTarpBag Bag_TarpSlingBag Bag_TarpFramepack_Small Bag_TarpFramepack_Large]], neck = words [[Gorget_Rag]] },
}
local FASHIONS = { { "denim", "burlap" }, { "denim", "burlap", "tarp" }, { "hide", "denim", "burlap", "tarp" }, { "hide", "hide", "denim", "burlap", "tarp" } }

-- "#": left and right; otherwise one piece
local ARMOUR = {
    leather = words [[Vambrace_Leather_# Vambrace_LeatherSpike_# ElbowPad_#_Leather Kneepad_#_Leather Gorget_Leather Codpiece_Leather]],
    bone = words [[Cuirass_Bone VambraceBone_# GreaveBone_# Shoulderpad_Bone_~ ThighBone_~ Necklace_Choker_Bone Hat_BoneMask Gloves_BoneGloves]],
    tyre = words [[Cuirass_Tire VambraceTire_# GreaveTire_# Shoulderpad_Tire_~ ThighTire_~]],
    wood = words [[Cuirass_Wood VambraceWood_# GreaveWood_# Shoulderpad_Wood_~ ThighWood_~]],
    paper = words [[Cuirass_Magazine VambraceMagazine_# GreaveMagazine_# ThighMagazine_~]],
    scrap = words [[Cuirass_MetalScrap VambraceScrap_# VambraceSpikeScrap_# GreaveScrap_# Shoulderpad_MetalScrap_~ Shoulderpad_MetalSpikeScrap_~ ThighScrapMetal_~ Hat_MetalScrapHelmet
        Gloves_MetalScrapArmour]],
    metal = words [[Cuirass_Metal Cuirass_CoatOfPlates Vambrace_# VambraceSpike_# Greave_# Shoulderpad_Metal_~ Shoulderpad_MetalSpike_~ ThighMetal_~ Gorget_Metal Hat_MetalHelmet]],
    sport = words [[Vest_CatcherVest Vest_CatcherVest_Blue Shoulderpad_Football_~ Shoulderpad_Football_Spiked_~ Shinpad_~ ShinKneeGuard_~_Baseball ShinKneeGuard_~_IceHockey Kneepad_#_Sport
        ElbowPad_#_Sport Hat_HockeyHelmet Hat_BaseballHelmet Hat_FootballHelmet Hat_CrashHelmet]],
    workman = words [[Kneepad_#_Workman ElbowPad_#_Workman Hat_HardHat Hat_CrashHelmet]],
    civil = words [[Vest_BulletCivilian Vambrace_BodyArmour_#_Civ GreaveBodyArmour_#_Civ ThighBodyArmour_~_Civ Kneepad_#_Tactical ElbowPad_#_Tactical]],
    police = words [[Vest_BulletPolice Vest_BulletSWAT Vambrace_BodyArmour_#_Police GreaveBodyArmour_#_Police ThighBodyArmour_~_Police Kneepad_#_Tactical Hat_RiotHelmet Hat_CrashHelmet_Police]],
    army = words [[Vest_BulletArmy Vest_BulletOliveDrab Vest_BulletDesertNew Vambrace_BodyArmour_#_Army GreaveBodyArmour_#_Army ThighBodyArmour_~_Army Kneepad_#_Military ElbowPad_#_Military Hat_Army]],
}
local KINDS = { { "workman", "sport", "civil" }, { "sport", "sport", "workman", "leather", "paper", "civil" }, { "leather", "tyre", "wood", "paper", "scrap", "sport", "civil" },
    { "bone", "bone", "leather", "scrap", "scrap", "metal", "tyre", "wood" } }

-- Weapons people make, from that stage on
local MADE_HAND = {
    words [[BaseballBat_Nails Plank_Nails SpearCrafted]],
    words [[BaseballBat_Can TableLeg_Nails SpearKnife SpearScrewdriver SpearHandFork FieldHockeyStick_Nails LongHandle_Nails BaseballBat_ScrapSheet SpearCraftedFireHardened IceHockeyStick_BarbedWire]],
    words [[BaseballBat_Spiked BaseballBat_RakeHead BaseballBat_Sawblade BaseballBat_RailSpike LongHandle_Brake Cudgel_Nails Cudgel_Railspike SpearHuntingKnife SpearLargeKnife ScrapWeaponSpade
        ScrapWeaponGardenFork Axe_Sawblade Morningstar_Scrap ScrapMaul LongSpikedClub Plank_Sawblade LongMace BaseballBat_Metal_Sawblade Machete_Crude]],
    words [[AxeStone StoneAxeLarge JawboneBovide_Axe Spear_BoneLong SpearStoneLong Sword_Scrap ShortSword_Scrap CrudeShortSword MacheteForged WoodAxeForged SpadeForged ShortSword LargeBoneClub_Spiked
        KettleMace_Metal Cudgel_Bone Cudgel_Sawblade PickAxeForged StoneMaul]],
}
local MADE_BELT = {
    words [[KnifeShiv GlassShiv]],
    words [[KnifeShiv Toothbrush_Shiv GlassShiv ShortBat_Nails Handle_Nails]],
    words [[CrudeKnife LongCrudeKnife HandguardDagger RailroadSpikeKnife LargeKnife_Scrap Mace ShortBat_RailSpike MetalPipe_Railspike SpikedShortBat Axe_Sawblade_Hatchet]],
    words [[StoneKnifeLong SharpBone_Long Hatchet_Bone BoneClub_Spiked Mace_Stone HandAxeForged HuntingKnifeForged HammerForged MeatCleaver_Scrap FlintKnife JawboneBovide_Club]],
}

----- who they were -----

-- often: how often in the first two stages, and later. suit: instead of a top and trousers. skills: levels more.
-- gun: times the chance for one; temper of the armour: armour
local PASTS = {
    wanderer = { often = { 2, 2 }, outfits = words [[Survivalist Survivalist02 Survivalist03 Survivalist04 Survivalist05 Bandit]] },
    hunter = { often = { 3, 3 }, gun = 2.2, guns = words [[HuntingRifle VarmintRifle HuntingRifle Shotgun DoubleBarrelShotgun]], skills = { Aiming = 2, SmallBlade = 1 },
        shirt = words [[Tshirt_HuntingCamo Tshirt_LongSleeve_HuntingCamo]], top = words [[Hoodie_HuntingCamo_DOWN Shirt_Lumberjack Shirt_Lumberjack_Green]],
        legs = words [[Trousers_HuntingCamo Trousers_Padded_HuntingCamo Dungarees_HuntingCamo]], feet = words [[Shoes_HikingBoots Shoes_Wellies Shoes_WorkBoots]],
        coat = words [[Jacket_HuntingCamo Jacket_Padded_HuntingCamoDOWN]], vest = words [[Vest_Hunting_Orange Vest_Hunting_Camo Vest_Hunting_CamoGreen Vest_Hunting_Khaki]],
        hat = words [[Hat_BaseballCap_HuntingCamo Hat_BonnieHat_CamoGreen Hat_Raccoon]], hands = words [[Gloves_HuntingCamo]], bag = words [[Bag_BigHikingBag Bag_NormalHikingBag]],
        hand = words [[HandAxe Machete SpearHuntingKnife WoodAxe]], belt = words [[HuntingKnife HuntingKnife HandAxe LargeKnife]], things = words [[BeefJerky TrapSnare CompassDirectional]] },
    policeman = { often = { 2, 1 }, gun = 2, guns = words [[Pistol Pistol Revolver Shotgun]], armour = "police", skills = { Aiming = 2, SmallBlunt = 1 },
        shirt = words [[Tshirt_PoliceBlue Tshirt_PoliceGrey Tshirt_Profession_PoliceBlue Tshirt_Sheriff]], top = words [[Shirt_PoliceBlue Shirt_PoliceGrey Shirt_Sheriff]],
        legs = words [[Trousers_Police Trousers_PoliceGrey Trousers_Sheriff]], feet = words [[Shoes_BlackBoots Shoes_Black]], coat = words [[Jacket_Police Jacket_Sheriff]],
        hat = words [[Hat_Police Hat_Police_Grey Hat_Sheriff Hat_BaseballCap_Police Hat_BaseballCap_Sheriff]], hands = words [[Gloves_LeatherGlovesBlack]],
        bag = words [[Bag_Police Bag_Sheriff Bag_DuffelBag]], hand = words [[Nightstick Nightstick Crowbar BaseballBat]], belt = words [[Nightstick HuntingKnife KnifePocket]],
        things = words [[Whistle HandTorch]] },
    soldier = { often = { 2, 2 }, gun = 2, guns = words [[Pistol Pistol Shotgun HuntingRifle AssaultRifle]], armour = "army", skills = { Aiming = 2, Reloading = 2, Nimble = 1 }, body = 1,
        shirt = words [[Tshirt_ArmyGreen Tshirt_CamoGreen Tshirt_CamoDesertNew Tshirt_OliveDrab Tshirt_Profession_VeterenGreen]], top = words [[Shirt_CamoGreen Shirt_OliveDrab Shirt_CamoDesertNew Shirt_CamoUrban]],
        legs = words [[Trousers_CamoGreen Trousers_OliveDrab Trousers_CamoDesertNew Trousers_CamoUrban]], feet = words [[Shoes_ArmyBoots Shoes_ArmyBoots Shoes_ArmyBootsDesert]],
        coat = words [[Jacket_ArmyCamoGreen Jacket_ArmyOliveDrab Jacket_ArmyCamoDesertNew Jacket_ArmyCamoUrban Jacket_CoatArmy]], vest = words [[Bag_ALICE_BeltSus Bag_ALICE_BeltSus_Camo Bag_ChestRig]],
        hat = words [[Hat_BonnieHat_CamoGreen Hat_BonnieHat_OliveDrab Hat_BeretArmy Hat_BaseballCapArmy Hat_Bandana_Green]], hands = words [[Gloves_FingerlessLeatherGloves_Black Gloves_LeatherGloves]],
        bag = words [[Bag_ALICEpack_Army Bag_ALICEpack Bag_Military]], hand = words [[Machete EntrenchingTool Crowbar Axe]], belt = words [[FightingKnife HuntingKnife EntrenchingTool]],
        things = words [[CanteenMilitary CompassDirectional]] },
    veteran = { often = { 1, 1 }, gun = 1.6, guns = words [[Revolver Revolver_Long Pistol2 Shotgun]], skills = { Aiming = 2, LongBlade = 1 },
        shirt = words [[Tshirt_Profession_VeterenRed Tshirt_Profession_VeterenGreen]], top = words [[Shirt_CamoTigerStripe Shirt_OliveDrab Shirt_Denim]],
        legs = words [[Trousers_CamoTigerStripe Trousers_Denim]], feet = words [[Shoes_ArmyBoots]], coat = words [[Jacket_ArmyCamoTigerStripe Jacket_CoatArmy]],
        vest = words [[Vest_Leather_Veteran]], hat = words [[Hat_BonnieHat_TigerStripeCamo Hat_Bandana_Green Hat_BaseballCapArmy]], bag = words [[Bag_ALICEpack]],
        hand = words [[Machete Axe]], belt = words [[FightingKnife HandguardDagger]], things = words [[Photo Harmonica]] },
    farmer = { often = { 3, 3 }, gun = 1.3, guns = words [[DoubleBarrelShotgun Shotgun VarmintRifle Revolver_Long]], skills = { Spear = 1, Axe = 1 },
        top = words [[Shirt_Lumberjack Shirt_Denim Shirt_Workman]], legs = words [[Dungarees Dungarees Trousers_Denim]], feet = words [[Shoes_Wellies Shoes_WorkBoots Shoes_CowboyBoots]],
        coat = words [[Jacket_LeatherBrown Jacket_SheepSkin]], hat = words [[Hat_StrawHat Hat_Cowboy Hat_Cowboy_White Hat_BaseballCapGreen]], hands = words [[Gloves_LeatherGlovesBrown]],
        bag = words [[Bag_WorkerBag Bag_CrudeTarpBag]], hand = words [[GardenFork Shovel GardenHoe PickAxe Axe Shovel2]], belt = words [[HandScythe HandFork Hammer HuntingKnife]],
        things = words [[Twine Rope]] },
    builder = { often = { 3, 2 }, armour = "workman", skills = { SmallBlunt = 1, Blunt = 1 }, body = 1,
        top = words [[Shirt_Workman Shirt_Denim]], legs = words [[Trousers_Denim Dungarees Trousers_OliveDrab]], feet = words [[Shoes_WorkBoots]], vest = words [[Vest_HighViz Vest_Foreman]],
        hat = words [[Hat_HardHat Hat_HardHat Hat_EarMuff_Protectors]], eyes = words [[Glasses_SafetyGoggles]], face = words [[Hat_DustMask Hat_BuildersRespirator]], bag = words [[Bag_ToolBag Bag_WorkerBag]],
        hand = words [[Sledgehammer Crowbar PickAxe Shovel PipeWrench]], belt = words [[Hammer ClubHammer Screwdriver BallPeenHammer]], things = words [[DuctTape Screwdriver]] },
    mechanic = { often = { 2, 2 }, skills = { SmallBlunt = 1 }, suit = words [[Boilersuit Boilersuit_BlueRed Boilersuit_Yellow]], shirt = words [[Tshirt_Fossoil Tshirt_Gas2Go Tshirt_ThunderGas]],
        feet = words [[Shoes_WorkBoots Shoes_BlackBoots]], coat = words [[Jacket_LeatherBlack]], hat = words [[Hat_BaseballCap_AmericanTire Hat_BaseballCap_Fossoil Hat_BaseballCap_Gas2Go]], bag = words [[Bag_ToolBag]],
        hand = words [[PipeWrench TireIron Crowbar LongHandle_Brake]], belt = words [[Wrench Ratchet Screwdriver]], things = words [[DuctTape Lighter]] },
    medic = { often = { 2, 1 }, skills = { SmallBlade = 1, Doctor = 4 }, shirt = words [[Tshirt_Scrubs]], top = words [[Shirt_Scrubs Jumper_VNeck]], legs = words [[Trousers_Scrubs Trousers_Black]],
        feet = words [[Shoes_TrainerTINT Shoes_Black]], coat = words [[JacketLong_Doctor]], face = words [[Hat_SurgicalMask]], hat = words [[Hat_SurgicalCap]], bag = words [[Bag_MedicalBag Bag_Schoolbag_Medical]],
        hand = words [[FireplacePoker Crowbar BaseballBat]], belt = words [[Scalpel KitchenKnife]], things = words [[Bandage Bandage Disinfectant Pills SutureNeedle]] },
    fireman = { often = { 2, 1 }, skills = { Axe = 2 }, body = 1, shirt = words [[Tshirt_Profession_FiremanBlue Tshirt_Profession_FiremanRed Tshirt_Profession_FiremanWhite]], legs = words [[Trousers_Fireman]],
        feet = words [[Shoes_BlackBoots Shoes_WorkBoots]], coat = words [[Jacket_Fireman]], hat = words [[Hat_Fireman Hat_BaseballCap_FireDept]], hands = words [[Gloves_LeatherGlovesBlack]],
        hand = words [[Axe Axe Crowbar IronBar]], belt = words [[HandAxe Crowbar]], things = words [[HandTorch]] },
    biker = { often = { 2, 2 }, gun = 1.2, guns = words [[Revolver Revolver_Short Pistol ShotgunSawnoff DoubleBarrelShotgunSawnoff]], armour = "leather", skills = { Blunt = 1, SmallBlade = 1 },
        shirt = words [[Tshirt_Metal Tshirt_Rock Tshirt_Rock2]], legs = words [[Trousers_LeatherBlack Trousers_Denim TrousersMesh_Leather]], feet = words [[Shoes_BlackBoots Shoes_RidingBoots]],
        coat = words [[Jacket_LeatherBarrelDogs Jacket_LeatherIronRodent Jacket_LeatherWildRacoons Jacket_LeatherBlack]], vest = words [[Vest_Leather_Biker Vest_Leather_BarrelDogs Vest_Leather_IronRodents Vest_Leather_WildRaccoons]],
        hat = words [[Hat_Bandana Hat_CrashHelmet Hat_BandanaTied]], hands = words [[Gloves_FingerlessLeatherGloves_Black]], eyes = words [[Glasses_Aviators Glasses_Round_Shades]],
        hand = words [[BaseballBat TireIron Crowbar BaseballBat_Nails MetalPipe]], belt = words [[SwitchKnife KnifeButterfly HuntingKnife]], things = words [[Lighter CigarettePack Flask]] },
    trucker = { often = { 2, 1 }, skills = { SmallBlunt = 1 }, top = words [[Shirt_Lumberjack Shirt_Lumberjack_TINT Shirt_Denim]], legs = words [[Trousers_Denim]], feet = words [[Shoes_CowboyBoots_Brown Shoes_WorkBoots]],
        coat = words [[Jacket_LeatherBrown Jacket_PaddedDOWN]], vest = words [[Vest_Trucker]], hat = words [[Hat_BaseballCap_AmericanTire Hat_BaseballCap_KYTransit Hat_Cowboy Hat_BaseballCap_ScarletOakDistillery]],
        hand = words [[TireIron BaseballBat Crowbar Wrench]], belt = words [[TireIron KnifePocket Screwdriver]], things = words [[CigarettePack Lighter]] },
    camper = { often = { 3, 3 }, skills = { Axe = 1, Nimble = 1 }, top = words [[Shirt_Lumberjack_Green Jumper_RoundNeck HoodieDOWN_WhiteTINT]], legs = words [[Trousers_Padded Trousers_OliveDrab Trousers_Denim]],
        feet = words [[Shoes_HikingBoots]], coat = words [[PonchoGreenDOWN Jacket_PaddedDOWN]], hat = words [[Hat_BonnieHat Hat_BucketHatFishing Hat_Beany]], bag = words [[Bag_BigHikingBag Bag_BigHikingBag_Travel Bag_HikingBag_Travel]],
        hand = words [[HandAxe IceAxe WoodAxe Machete]], belt = words [[HuntingKnife HandAxe KnifePocket]], things = words [[CompassDirectional Rope Matches]] },
    fisherman = { often = { 2, 2 }, skills = { Spear = 2, SmallBlade = 1 }, top = words [[Jumper_PoloNeck Shirt_Denim]], legs = words [[Dungarees Trousers_Padded]], feet = words [[Shoes_Wellies]],
        coat = words [[PonchoYellowDOWN PonchoGreenDOWN]], vest = words [[Vest_Hunting_Khaki]], hat = words [[Hat_BucketHatFishing Hat_FishermanRainHat Hat_BonnieHat]], bag = words [[Bag_FishingBasket Bag_NormalHikingBag]],
        hand = words [[Gaffhook CanoePadel SpearCrafted SpearHandFork]], belt = words [[KnifeFillet KnifeFillet HuntingKnife]], things = words [[FishingLine FishingHook]] },
    ranger = { often = { 1, 1 }, gun = 1.6, guns = words [[HuntingRifle VarmintRifle Revolver]], skills = { Aiming = 1, Axe = 1, Nimble = 1 }, shirt = words [[Tshirt_Ranger Tshirt_Profession_RangerGreen Tshirt_Profession_RangerBrown]],
        top = words [[Shirt_Ranger]], legs = words [[Trousers_Ranger]], feet = words [[Shoes_HikingBoots]], coat = words [[Jacket_Ranger]], hat = words [[Hat_Ranger]], bag = words [[Bag_BigHikingBag]],
        hand = words [[HandAxe Axe Machete]], belt = words [[HuntingKnife HandAxe]], things = words [[CompassDirectional HandTorch]] },
    clerk = { often = { 3, 1 }, body = -1, shirt = words [[Tshirt_WhiteTINT]], top = words [[Shirt_FormalWhite Shirt_FormalTINT]], legs = words [[Trousers_Suit Trousers_Black]], feet = words [[Shoes_Black Shoes_Fancy Shoes_Brown]],
        coat = words [[Suit_Jacket Suit_JacketTINT]], vest = words [[Vest_WaistcoatTINT]], eyes = words [[Glasses_Normal Glasses_Normal_HornRimmed Glasses_Round_Normal]], hat = words [[Hat_Fedora]], bag = words [[Bag_Schoolbag Bag_DuffelBag]],
        hand = words [[Golfclub FireplacePoker BaseballBat]], belt = words [[KitchenKnife Scissors LetterOpener]], things = words [[Photo Notebook]] },
    cook = { often = { 2, 1 }, skills = { SmallBlade = 2 }, top = words [[Jacket_Chef]], legs = words [[Trousers_Chef]], vest = words [[Apron_White Apron_Black Apron_Spiffos Apron_Leather]], feet = words [[Shoes_Black Shoes_TrainerTINT]],
        hat = words [[Hat_BandanaTied Hat_BaseballCap_Spiffos]], hand = words [[MeatCleaver LargeKnife BaseballBat]], belt = words [[MeatCleaver KitchenKnife BreadKnife KnifeSushi]], things = words [[Salt Pepper]] },
    athlete = { often = { 2, 2 }, armour = "sport", body = 1, skills = { Blunt = 2, Nimble = 1 }, shirt = words [[Tshirt_Sport Tshirt_SportDECAL]], top = words [[Football_Jersey_Black Football_Jersey_Blue Football_Jersey_White
            Ice_Hockey_Jersey_Black Ice_Hockey_Jersey_Red Shirt_Baseball_KY Shirt_Baseball_Rangers]], legs = words [[Trousers_Sport Shorts_FootballPants_Black Shorts_LongSport_Red]],
        feet = words [[Shoes_TrainerTINT Shoes_RedTrainers Shoes_BlueTrainers]], coat = words [[Jacket_Varsity Jacket_Shellsuit_Black Jacket_Shellsuit_Blue Jacket_Shellsuit_Teal]], hat = words [[Hat_Sweatband Hat_BaseballCap_LSU]],
        bag = words [[Bag_BaseballBag Bag_TennisBag]], hand = words [[BaseballBat BaseballBat_Metal IceHockeyStick LaCrosseStick FieldHockeyStick Golfclub]], belt = words [[ShortBat KnifePocket]] },
    punk = { often = { 2, 2 }, wild = true, skills = { Blunt = 1 }, shirt = words [[Tshirt_Punk Tshirt_Metal]], top = words [[Shirt_NoSleeves_Crafted_DenimBlack]], legs = words [[Trousers_Denim_Punk Trousers_JeanBaggy_Punk]],
        feet = words [[Shoes_BlackBoots Shoes_ArmyBoots]], coat = words [[Jacket_Leather_Punk]], hat = words [[Hat_BandanaTied]], hands = words [[Gloves_FingerlessLeatherGloves_Black]], bag = words [[Bag_Schoolbag_Patches]],
        hand = words [[BaseballBat_Nails Crowbar TableLeg_Chain MetalPipe]], belt = words [[SwitchKnife KnifeButterfly GlassShiv]], things = words [[CigarettePack Lighter]] },
    prisoner = { often = { 1, 1 }, gun = 0.6, guns = words [[Revolver_Short ShotgunSawnoff]], skills = { SmallBlade = 2 }, suit = words [[Boilersuit_Prisoner Boilersuit_PrisonerKhaki]], shirt = words [[Vest_DefaultTEXTURE_TINT]],
        feet = words [[Shoes_BlackBoots Shoes_TrainerTINT]], coat = words [[Jacket_Black Jacket_CoatArmy]], hat = words [[Hat_Beany]], bag = words [[Bag_InmateEscapedBag Bag_DuffelBag]],
        hand = words [[MetalPipe LeadPipe Crowbar]], belt = words [[Toothbrush_Shiv KnifeShiv GlassShiv]] },
    miner = { often = { 1, 1 }, armour = "workman", body = 1, skills = { Axe = 1, Blunt = 1 }, suit = words [[Boilersuit]], top = words [[Shirt_Workman]], legs = words [[Trousers_Denim Dungarees]], feet = words [[Shoes_WorkBoots]],
        hat = words [[Hat_HardHat_Miner]], face = words [[Hat_BuildersRespirator Hat_DustMask]], hand = words [[PickAxe PickAxe Sledgehammer Shovel]], belt = words [[ClubHammer Hammer]], things = words [[HandTorch]] },
    trapper = { often = { 0, 3 }, made = "hide", armour = "bone", skills = { Spear = 2, SmallBlade = 1 }, hat = words [[Hat_Raccoon Hat_DeerHeadress Hat_HideHat]], feet = words [[Shoes_HideBoots]],
        hand = words [[Spear_BoneLong SpearStoneLong SpearHuntingKnife StoneAxeLarge LargeBoneClub_Spiked]], belt = words [[StoneKnifeLong SharpBone_Long HuntingKnife Hatchet_Bone]], things = words [[TrapSnare Thread_Sinew BeefJerky]] },
    scavenger = { often = { 0, 3 }, made = "tarp", armour = "scrap", skills = { Blunt = 1, Axe = 1 }, eyes = words [[Glasses_OldWeldingGoggles Glasses_SafetyGoggles Glasses_SkiGoggles]], face = words [[Hat_RagBandanaMask Hat_BuildersRespirator_nofilter]],
        hand = words [[Axe_Sawblade Morningstar_Scrap ScrapMaul BaseballBat_Sawblade Sword_Scrap Cudgel_Sawblade]], belt = words [[LargeKnife_Scrap Axe_Sawblade_Hatchet MeatCleaver_Scrap]], things = words [[DuctTape Twine]] },
}
W.PASTS = PASTS
local ORDER = words [[wanderer hunter policeman soldier veteran farmer builder mechanic medic fireman biker trucker camper fisherman ranger clerk cook athlete punk prisoner miner trapper scavenger]]
W.ORDER = ORDER

----- what one remembers them by -----

-- From that stage on
local MARKS = {
    words [[Necklace_DogTag Necklace_SilverCrucifix Necklace_Crucifix Glasses_Aviators Earring_LoopLrg_Gold Earring_LoopSmall_Silver_Both Earring_Stud_Gold NoseRing_Silver NoseStud_Gold Ring_Right_MiddleFinger_Signet
        Ring_Left_RingFinger_Gold Bracelet_LeftFriendshipTINT Bracelet_ChainRightSilver Locket Necklace_YingYang Tie_Worn WristWatch_Left_ClassicBlack WristWatch_Right_DigitalBlack WristWatch_Left_ClassicMilitary]],
    words [[Glasses_Eyepatch_Left Glasses_Eyepatch_Right NecklaceLong_Silver Bag_FannyPackFront MakeUp_CamoStripes AmmoStrap_Shells]],
    words [[Necklace_Teeth NecklaceLong_Teeth Necklace_SkullSmall MakeUp_CamoEyes1 MakeUp_CamoEyes2 MakeUp_RedStripes1 Bag_FannyPackFront_Tarp Bag_ChestRig_Tarp AmmoStrap_Bullets]],
    words [[Necklace_SkullMammal NecklaceLong_SkullMammal Necklace_BoarTusk Necklace_BoarTusk_Multi NecklaceLong_SkullSmall_Multi Earring_BirdSkull Earring_BoarTusk MakeUp_RedStripes2 MakeUp_SkullFace1 MakeUp_BraveHeart MakeUp_CamoFullFace1
        Bag_FannyPackFront_Hide]],
}
local KEEPSAKES = words [[Photo Photo_VeryOld Harmonica ToyBear Doll Book_Bible Diary1 Journal LetterHandwritten Dice ToyCar Locket Necklace_Pearl Medal_Silver CatToy Whistle Flask CigarettePack]]

-- From that stage on, and what of the earlier ones is still about
local FOOD = {
    words [[TinnedBeans CannedChili CannedCorn Crisps CannedSardines GranolaBar Peanuts Crackers CannedFruitCocktail TinnedSoup]],
    words [[TinnedBeans CannedPeaches CannedCornedBeef BeefJerky CannedSardines OatsRaw PeanutButter TinnedSoup]],
    words [[BeefJerky DriedApricots TinnedBeans DehydratedMeatStick Rice DriedLentils CannedTomato CannedCarrots]],
    words [[BeefJerky DehydratedMeatStick Acorn DriedApricots CannedPotato CannedCabbage DriedKidneyBeans Honey]],
}
local RAGS = { words [[RippedSheets Bandage]], words [[RippedSheets RippedSheets Bandage]], words [[RippedSheets DenimStrips]], words [[RippedSheets DenimStrips LeatherStrips]] }
local HOLSTERS = { words [[HolsterSimple HolsterSimple_Black HolsterSimple_Brown]], words [[HolsterSimple HolsterSimple_Green Holster_DuctTape]], words [[HolsterSimple Holster_DuctTape Holster_Hide]],
    words [[Holster_Hide Holster_DuctTape HolsterSimple_Brown]] }

----- choosing -----

local function chance(of) return ZombRand(100) < of end

local function remember(list, name, most)
    table.insert(list, name)
    if #list > most then table.remove(list, 1) end
end

local function among(list, name)
    for _, other in ipairs(list) do
        if other == name then return true end
    end
    return false
end

-- One of them, if possible one that has not been seen lately
local function pick(list)
    if not list or #list == 0 then return nil end
    local name
    for _ = 1, W.TRIES do
        name = list[ZombRand(#list) + 1]
        if not among(W.lately, name) then break end
    end
    remember(W.lately, name, W.LATELY)
    return name
end
W.pick = pick

local function pastFor(stage)
    if W.only then return W.only end
    local all = 0
    local function weight(key)
        local often = PASTS[key].often[stage <= 2 and 1 or 2]
        return among(W.pasts, key) and 0 or often
    end
    for _, key in ipairs(ORDER) do all = all + weight(key) end
    local n = ZombRand(all)
    for _, key in ipairs(ORDER) do
        n = n - weight(key)
        if n < 0 then
            remember(W.pasts, key, W.LATELY_PASTS)
            return key
        end
    end
end

-- Left and right, or only one of them
local function sides(name, put)
    local long, short = name:find("#", 1, true) ~= nil, name:find("~", 1, true) ~= nil
    if not long and not short then return put(name) end
    local one = chance(W.ODD) and ZombRand(2) + 1 or nil
    for i, side in ipairs(long and { "Left", "Right" } or { "L", "R" }) do
        if not one or one == i then
            local full = name:gsub(long and "#" or "~", side)
            put(full)
        end
    end
end

local function armour(plan, past, stage, put)
    if not chance(W.ARMOUR[stage]) then return end
    local kinds = KINDS[stage]
    local kind = past.armour and chance(W.OWN) and past.armour or kinds[ZombRand(#kinds) + 1]
    plan.armour = kind
    local most = W.PIECES[stage]
    for _ = 1, ZombRand(most[1], most[2] + 1) do
        local name = pick(ARMOUR[chance(W.MIXED) and kinds[ZombRand(#kinds) + 1] or kind])
        sides(name, put)
    end
end

-- What somebody is, wears and carries: { past, made, armour, outfit (the game's own, instead of clothes), clothes, hand, belt, guns, times, ammo, holsters, food, rags, things, skills, body }.
-- hand, belt, guns: lists to choose from
function W.choose(stage, degrees)
    local key = pastFor(stage)
    local past = PASTS[key]
    local fashions = FASHIONS[stage]
    local plan = { past = key, made = past.made or fashions[ZombRand(#fashions) + 1], clothes = {}, stage = stage, wild = past.wild, skills = past.skills or {}, body = past.body or 0, things = {} }
    local own, homemade = MADE[plan.made], 0
    local function put(name) if name then table.insert(plan.clothes, name) end end
    local function piece(slot, always)
        local list
        if own[slot] and chance(past.made and math.max(W.MADE[stage], 60) or W.MADE[stage]) then
            list, homemade = own[slot], homemade + 1
        elseif past[slot] and chance(W.OWN + (always or 0)) then list = past[slot]
        else list = ANY[slot] end
        put(pick(list))
    end
    local weather = degrees >= W.HOT and "hot" or degrees <= W.COLD and "cold" or "mild"
    if past.outfits then
        plan.outfit = past.outfits[ZombRand(#past.outfits) + 1]
    else
        piece("shirt")
        put(pick(ANY.socks))
        if past.suit and chance(W.OWN) then put(pick(past.suit))
        else
            if weather ~= "hot" or chance(50) then piece("top") end
            if weather == "hot" and chance(25) then put(pick(ANY.short)) else piece("legs", 10) end
        end
        piece("feet", 10)
        put(stage >= 3 and chance(25) and "RopeBelt" or "Belt2")
        if past.vest and chance(W.VEST) then put(pick(past.vest)) elseif chance(10) then put(pick(ANY.vest)) end
        if chance(W.COAT[weather]) then
            if weather == "cold" and chance(50) then put(pick(ANY.warm)) else piece("coat") end
        end
        if weather == "cold" and chance(55) then put(pick(ANY.warmHat)) elseif chance(W.HAT) then piece("hat", 10) end
        if chance(weather == "cold" and 90 or W.HANDS) then piece("hands") end
        if chance(past.eyes and W.EYES * 2 or W.EYES) then piece("eyes") end
        if chance(past.face and W.FACE * 2 or W.FACE) then piece("face") elseif chance(weather == "cold" and 60 or W.NECK) then piece("neck") end
        if chance(W.BAG) then piece("bag") end
    end
    armour(plan, past, stage, put)
    for _ = 1, ZombRand(W.MARKS[1], W.MARKS[2] + 1) do
        local mark = pick(MARKS[ZombRand(stage) + 1])
        plan.mark = plan.mark and plan.mark .. " " .. mark or mark
        put(mark)
    end
    if homemade == 0 then plan.made = nil end
    -- Weapons
    local made = MADE_HAND[math.min(stage, ZombRand(stage) + 2)]
    plan.hand = chance(W.MADE_WEAPON[stage]) and made or past.hand and chance(W.OWN) and past.hand or ANY.hand
    made = MADE_BELT[math.min(stage, ZombRand(stage) + 2)]
    plan.belt = chance(W.MADE_WEAPON[stage]) and made or past.belt and chance(W.OWN) and past.belt or ANY.belt
    plan.guns, plan.holsters = past.guns or ANY.guns, HOLSTERS[stage]
    plan.times, plan.ammo = (past.gun or 1) * W.GUNS[stage], W.AMMO[stage]
    plan.food, plan.rags = FOOD[stage], RAGS[stage]
    for _, thing in ipairs(past.things or {}) do
        if chance(50) then table.insert(plan.things, thing) end
    end
    if chance(W.KEEPSAKE) then table.insert(plan.things, pick(KEEPSAKES)) end
    return plan
end

-- In a few words: who it was, and what it is dressed in
function W.describe(plan)
    return plan.past .. (plan.made and ", " .. plan.made or "") .. (plan.armour and ", armour: " .. plan.armour or "")
end

-- All names there are, for java/test/NamesRun.java: clothes, weapons, things
function W.all()
    local clothes, weapons, things = {}, {}, {}
    local function add(to, list)
        for _, name in ipairs(list or {}) do
            sides(name, function() end)
            for _, pair in ipairs({ { "Left", "L" }, { "Right", "R" } }) do
                local full = name:gsub("#", pair[1]):gsub("~", pair[2])
                to[full] = true
            end
        end
    end
    local function wear(slots)
        for _, slot in ipairs(words "shirt top legs short feet coat warm hat warmHat hands eyes face neck bag socks vest suit") do add(clothes, slots[slot]) end
        for _, slot in ipairs({ "hand", "belt", "guns" }) do add(weapons, slots[slot]) end
        add(things, slots.things)
    end
    wear(ANY)
    for _, slots in pairs(MADE) do wear(slots) end
    for _, past in pairs(PASTS) do wear(past) end
    for _, list in pairs(ARMOUR) do add(clothes, list) end
    for i = 1, 4 do
        add(clothes, MARKS[i]) add(clothes, HOLSTERS[i])
        add(weapons, MADE_HAND[i]) add(weapons, MADE_BELT[i])
        add(things, FOOD[i]) add(things, RAGS[i])
    end
    add(things, KEEPSAKES) add(clothes, { "Belt2", "RopeBelt" })
    return clothes, weapons, things
end

Events.OnGameStart.Add(function() W.lately, W.pasts = {}, {} end)
