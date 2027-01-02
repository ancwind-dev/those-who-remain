-- A flat fake world for the Lua part: a walk moves one step per tick, a wall can stand in the way, a window leads through.
now = 1000
gameSpeed = 1
handlers = { OnMainMenuEnter = {}, OnTick = {}, OnGameStart = {}, OnFillWorldObjectContextMenu = {}, OnMouseDown = {}, OnRightMouseDown = {},
    OnKeyPressed = {}, OnPreUIDraw = {}, OnSave = {}, OnWeaponHitCharacter = {}, OnWeaponSwing = {}, OnWorldSound = {}, EveryTenMinutes = {} }
Events = {}
for name, handled in pairs(handlers) do Events[name] = { Add = function(f) table.insert(handled, f) end } end
function fire(name, ...) for _, f in ipairs(handlers[name]) do f(...) end end
function require() end
function isClient() return false end
function isServer() return false end
function getTimestampMs() return now end
function getGameSpeed() return gameSpeed end
UIManager = { getSpeedControls = function() return { ButtonClicked = function(_, name) gameSpeed = assert(({ Play = 1, ["Fast Forward x 1"] = 2 })[name]) end } end }
function getDebug() return true end
-- Every text there is, in all languages the same (LuaRun), and with as many things to put in as it has places for
function getText(key, ...)
    texts = (texts or 0) + 1
    assert(known[key], "no text " .. key)
    for n in known[key]:gmatch("%d") do assert(type(select(tonumber(n), ...)) == "string", "text " .. key .. " lacks %" .. n) end
    return select("#", ...) > 0 and key .. "(" .. table.concat({ ... }, ",") .. ")" or key
end
-- Without one: what the mod shows as it is
untranslated = {}
function getTextOrNull(key) if known[key] then return key end untranslated[key] = true return nil end
seed = 7
function ZombRand(a, b)
    seed = (seed * 1109 + 12345) % 65536
    local n = math.floor(seed / 16)     -- the low bits go round in tiny circles
    if b then return a + n % math.max(1, b - a) end
    return n % a
end
OBJECTS = { IsoPlayer = true, IsoZombie = true, BaseVehicle = true }
function instanceof(o, class) return o ~= nil and (o.class == class or class == "IsoObject" and OBJECTS[o.class] == true) end
function list(t) return { size = function() return #t end, get = function(_, i) return t[i + 1] end } end

----- squares: everything with x >= 100 is the inside of a house, its west wall has one window at y 10 -----
unloaded = function() return false end
house = { getBuilding = function() return "house" end, getName = function() return "hall" end, getSquares = function() return list({ 1, 2, 3, 4, 5, 6 }) end }
hut = { getBuilding = function() return "house" end, getName = function() return "hall" end, getSquares = function() return list({ 1, 2, 3, 4 }) end }
squares, zombies = {}, {}
function square(x, y, z)
    local key = x .. "," .. y .. "," .. z
    if not squares[key] then
        local room = x >= 100 and (y == 30 and x == 100 and huts and hut or house) or nil
        squares[key] = { getX = function() return x end, getY = function() return y end, getZ = function() return z end,
            hasGridPower = function() return not powerless end, isFree = function(s) return not s.taken end, getRoom = function() return room end, getWindow = function(s) return s.window end, getIsoDoor = function(s) return s.door end,
            getBuilding = function() return room and (z < 0 and "cellar" or "house") or nil end, getDeadBody = function(s) return s.corpse end, getStaticMovingObjects = function(s) return s:getDeadBodys() end,
            removeCorpse = function(s) s.corpse = nil end, lying = {}, getWorldObjects = function(s) return list(s.lying) end,
            getDeadBodys = function(s) return list(s.corpse and { s.corpse } or {}) end, isBlockedTo = function(_, other) return (other:getX() >= 100) ~= (x >= 100) end,
            AddWorldInventoryItem = function(s, item)
                if type(item) == "string" then item = instanceItem(item) end
                item.world = { getItem = function() return item end, getSquare = function(w) return w.at end, setSquare = function(w, at) w.at = at end, removeFromWorld = function() end,
                    removeFromSquare = function() end, at = s }
                table.insert(s.lying, item.world)
                return item
            end,
            transmitRemoveItemFromSquare = function(s, w) for i = #s.lying, 1, -1 do if s.lying[i] == w then table.remove(s.lying, i) end end end }
    end
    return squares[key]
end
theCell = { getGridSquare = function(_, x, y, z) if unloaded(x, y) then return nil end return square(x, y, z) end,
    getChunkMap = function() return { getWidthInTiles = function() return 104 end } end, getZombieList = function() return list(zombies) end }
function getCell() return theCell end
window = { getSquare = function() return square(100, 10, 0) end, isNorth = function() return false end, isInvincible = function() return false end,
    isBarricaded = function() return false end, IsOpen = function(w) return w.open == true end, isSmashed = function(w) return w.smashed == true end,
    isGlassRemoved = function() return false end, isPermaLocked = function() return false end, canOpen = function() return true end,
    getObjectIndex = function() return 1 end, canClimbThrough = function() return true end, isLocked = function() return false end }
square(100, 10, 0).window = window
-- ... and one door, at y 20
door = { IsOpen = function(d) return d.open == true end, getObjectIndex = function(d) return d.broken and -1 or 1 end, isBarricaded = function() return false end,
    ToggleDoorSilent = function(d) d.open = not d.open end,
    isLockedByKey = function(d) return d.locked == true end, isLocked = function(d) return d.locked == true end, isObstructed = function() return false end,
    setLocked = function(d, on) assert(type(on) == "boolean") d.bolted = on d.locked = on or nil end, setLockedByKey = function(d, on) assert(type(on) == "boolean") d.locked = on or nil end }
-- A building is its name here; how many floors it has
function string.getDef() return { getX = function() return 100 end, getY = function() return 10 end, getMaxLevel = function() return upstairs and 1 or 0 end,
    isAlarmed = function() return alarmed == true end, setAlarmed = function(_, on) alarmed = on or nil end } end
square(100, 20, 0).door = door
local function atDoor(y) return y > 19.8 and y < 21.2 end

----- files, the clock, mods -----
files = {}
local function out(name) return { write = function(_, t) files[name] = (files[name] or "") .. t end, close = function() end } end
function getModStorage()
    return { writer = function(_, name) files[name] = "" return out(name) end, appender = function(_, name) return out(name) end,
        reader = function(_, name) local next = files[name] and files[name]:gmatch("[^\r\n]+") return next and { readLine = function() return next() end, close = function() end } end }
end
hours = 12
age, degrees = 20, 20
function getClimateManager() return { getTemperature = function() return degrees end } end
function getGameTime() return { getWorldAgeDaysSinceBegin = function() return age end, getWorldAgeHours = function() return hours end, getDay = function() return 8 end, getMonth = function() return 6 end,
    getYear = function() return 1994 end, getHour = function() return 12 end, getMinutes = function() return 5 end, getTrueMultiplier = function() return gameSpeed end } end
listed = true
ActiveMods = { getById = function() return { isModActive = function() return listed end, copyFrom = function() listed = true end } end }
function getCore() return { getVersion = function() return "test" end, isKey = function(_, _, key) return key == 37 end } end
function getWorld() return { getWorld = function() return "a save" end } end
function getActivatedMods() return list({ "ZombieBuddy", "ThoseWhoRemain" }) end
function getPerformance() return { getFramerate = function() return 60 end } end

----- the interface: enough to run -----
function isoToScreenX(_, x, y) assert(x and y) return (x - y) * 10 end
function isoToScreenY(_, x, y, z) assert(z) return (x + y) * 5 end
function getTextManager() return { DrawStringCentre = function(_, font, x, y, t, r, g, b, a) assert(font and x and y and type(t) == "string" and r and g and b and a) overhead = (overhead or "") .. t .. ";" end, getFontHeight = function() return 14 end, MeasureStringX = function(_, _, t) return #t * 7 end } end
function getMouseXScaled() return 0 end
function getMouseYScaled() return 0 end
function isKeyDown() return false end
function addAreaHighlightForPlayer(_, x, y) marked = x .. "," .. y end
ISCoordConversion = { ToWorld = function() return 4, 4 end }
Keyboard = { KEY_K = 37, KEY_LSHIFT = 42 }
UIFont = { Small = 1 }
keyBinding = {}
Element = {}
Element.__index = Element
function Element:derive() local c = {} setmetatable(c, self) c.__index = c self.__index = self return c end
function Element:new(x, y, w, h)
    local o = { x = x, y = y, width = w, height = h, children = {}, visible = true, items = {} }
    setmetatable(o, self) self.__index = self return o
end
for _, name in ipairs({ "initialise", "instantiate", "setFont", "prerender", "render", "setStencilRect", "clearStencilRect", "removeFromUIManager",
    "ensureVisible", "setItemTextColorRGBA", "createChildren", "setOnMouseDownFunction", "drawSelection", "drawRectBorder" }) do Element[name] = function() end end
function Element:addChild(c) table.insert(self.children, c) end
function Element:addToUIManager() if #self.children == 0 then self:createChildren() end end
function Element:setX(v) self.x = v end
function Element:setY(v) self.y = v end
function Element:setWidth(v) self.width = v end
function Element:setHeight(v) self.height = v end
function Element:setVisible(v) self.visible = v end
function Element:getIsVisible() return self.visible end
function Element:isMouseOver() return false end
function Element:titleBarHeight() return 16 end
function Element:resizeWidgetHeight() return 8 end
function Element:setTitle(t) self.title = t end
function Element:getYScroll() return 0 end
function Element:getWidth() return self.width end
function Element:setEnable(v) self.enable = v end
function Element:drawText(t) assert(type(t) == "string") drawn = (drawn or 0) + 1 end
ISCollapsableWindow = Element:derive()
ISScrollingListBox = Element:derive()
function ISScrollingListBox:clear() self.items = {} end
function ISScrollingListBox:addItem(t, item) assert(type(t) == "string") local i = { text = t, item = item, index = #self.items + 1, height = self.itemheight or 18 } table.insert(self.items, i) return i end
ISButton = Element:derive()
function ISButton:new(x, y, w, h, title, target, f)
    local o = Element.new(self, x, y, w, h) o.title, o.target, o.f = title, target, f return o
end

----- things -----
Perks = { Doctor = "Doctor", Fitness = "Fitness", Strength = "Strength", Nimble = "Nimble", Axe = "Axe", Blunt = "Blunt", SmallBlunt = "SmallBlunt", LongBlade = "LongBlade",
    SmallBlade = "SmallBlade", Spear = "Spear", Aiming = "Aiming", Reloading = "Reloading" }
loot = 1.2
stageOption, skillOption = 1, 2
function getSandboxOptions() return { getOptionByName = function(_, name) return { getValue = function()
    if name == "ThoseWhoRemain.Stage" then return stageOption end if name == "ThoseWhoRemain.Skill" then return skillOption end
    if name == "RangedWeaponLootNew" then return loot end return lore[name:match("^ZombieLore%.(%a+)$")] end } end } end
lore = { Strength = 2, Toughness = 4, Transmission = 1 }
WeaponCategory = { AXE = "a", BLUNT = "b", SMALL_BLUNT = "sb", LONG_BLADE = "lb", SMALL_BLADE = "s", SPEAR = "sp" }
MoodleType = { ENDURANCE = "breath" }
ItemBodyLocation = { SHOES = "shoes", BACK = "back" }
ISHotbarAttachDefinition = { { type = "SmallBeltLeft", animset = "belt left", attachments = { Knife = "Belt Left Upside" } },
    { type = "HolsterRight", animset = "holster right", attachments = { Holster = "Holster Right" } },
    { type = "Back", animset = "back", attachments = { BigWeapon = "Big Weapon On Back" } }, replacements = {} }
ISInventoryPage = {}
CharacterStat = { HUNGER = "hunger" }
modData = {}
ModData = { getOrCreate = function(name) modData[name] = modData[name] or {} return modData[name] end }
-- What is in a cupboard is decided when somebody opens it
ItemPicker = { fillContainer = function(b, c) assert(c.class == "IsoPlayer" and not b.explored, "filled twice") for _, name in ipairs(b.holds or {}) do b:AddItem(name) end end,
    updateOverlaySprite = function(o) assert(o) overlays = (overlays or 0) + 1 end }
meals = { Salt = 0.1, Crisps = 0.15, Apple = 0.1, BeefJerky = 0.2, Rotten = 0.2, TinnedBeans = 0.3 }
sizes = { Bag_Schoolbag = 15, Bag_Big = 25, Bag_Small = 5 }
CharacterActionAnims = { Bandage = "bandage", Eat = "eat" }
ISHealthPanel = { getBandageType = function(part) return assert(part.kind) end }
function ZombRandFloat(a, b) return (a + b) / 2 end
-- A part of the body, and what can be wrong with it
function newPart(kind, i)
    return { kind = kind, getType = function() return kind end, getIndex = function() return i end, bleeding = function(s) return s.blood == true end, bandaged = function(s) return s.bound ~= nil end,
        getBleedingTime = function(s) return s.blood and 5 or 0 end, getDeepWoundTime = function() return 0 end, getBiteTime = function() return 0 end, getScratchTime = function() return 0 end,
        getCutTime = function(s) return s.open and 10 or 0 end, setCut = function(s, on) s.open, s.blood, s.bound = on, on or nil, nil end }
end
damages = { Axe = 1.5, BaseballBat = 1, Crowbar = 0.9, HandAxe = 1.1, HuntingKnife = 0.9, Knife = 0.9, Machete = 1.3, Hammer = 0.75, Spear = 1.2, Handle = 0.4, KitchenKnife = 0.5,
    Nightstick = 0.85, MeatCleaver = 0.6, Screwdriver = 0.5, Pistol = 0.8, Shotgun = 1.9, Fork = 0.1 }
function instanceItem(name)
    local kind = name:gsub("^Base%.", "")
    if kind == "Nonsense" then return nil end
    local rag = kind:find("^RippedSheets") or kind == "Bandage"
    local gun, cloth = kind == "Pistol" or kind == "Shotgun", damages[kind] == nil
    local clip = kind == "Pistol"
    local inside = sizes[kind] and box({})
    return { IsFood = function() return meals[kind] ~= nil end, isRotten = function() return kind == "Rotten" end, getHungerChange = function() return -meals[kind] end, isbDangerousUncooked = function() return false end, isSpice = function() return kind == "Salt" end,
        getDisplayCategory = function() return kind == "Pills" and "FirstAid" or "Junk" end, canBeEquipped = function() return sizes[kind] and "back" or nil end, getCapacity = function() return sizes[kind] end,
        getInventory = function() return inside end, getAmmoBox = function() return clip and "Base.Bullets9mmBox" or "Base.ShotgunShellsBox" end, getCustomEatSound = function() return nil end, getEatType = function() return "eatbox" end, getDisplayName = function() return kind end, isCanBandage = function() return rag ~= nil and rag ~= false end, getBandagePower = function() return kind == "Bandage" and 4 or 2 end, isAlcoholic = function() return false end, isInfected = function() return false end,
        getFullType = function() return name end, isAimedFirearm = function() return gun end, getAmmoType = function() return { getItemKey = function() return clip and "Base.Bullets9mm" or "Base.Shells" end } end,
        getMagazineType = function() return clip and "Base.9mmClip" or nil end, getMaxAmmo = function() return clip and 15 or 5 end, getAmmoPerShoot = function() return 1 end,
        getCurrentAmmoCount = function(s) return s.rounds or 0 end, setCurrentAmmoCount = function(s, n) assert(n == math.floor(n) and n >= 0 and n <= 15) s.rounds = n end,
        haveChamber = function() return true end, isRoundChambered = function(s) return s.chamber == true end, setRoundChambered = function(s, on) s.chamber = on end,
        isContainsClip = function(s) return s.clip == true end, setContainsClip = function(s, on) s.clip = on end, isJammed = function(s) return s.jam == true end,
        isSelectFire = function() return clip end, getFireMode = function(s) return s.mode or "Auto" end, setFireMode = function(s, m) s.mode = m end,
        getFireModePossibilities = function() return { contains = function(_, m) return m == "Single" end } end, getAimingTime = function() return 25 end,
        getMaxSightRange = function(_, b) assert(b) return 6 end,
        getBestMagazine = function(_, b) local best for _, i in ipairs(b.things) do if i.kind == "9mmClip" and (not best or i.rounds > best.rounds) then best = i end end return best end, class = sizes[kind] and "InventoryContainer" or cloth and "InventoryItem" or "HandWeapon", getMinDamage = function() return damages[kind] end, getMaxDamage = function() return damages[kind] end,
        getContainer = function(s) return s.box end, getAttachmentType = function() return kind == "HuntingKnife" and "Knife" or clip and "Holster" or gun and "Rifle" or nil end,
        getAttachmentsProvided = function() return kind == "Jacket" and list({ "SmallBeltLeft" }) or kind == "HolsterSimple" and list({ "HolsterRight" }) or nil end, getAttachmentReplacement = function() return nil end,
        getEquipSound = function() return "draw" end, getActualWeight = function() return rag and 0.1 or meals[kind] and 0.2 or (kind == "Hat" or kind == "Nail") and 0.1 or 1.5 end, getWorldItem = function(s) return s.world end,
        setWorldItem = function(s, w) s.world = w end, setAttachedSlot = function() end, setAttachedSlotType = function() end, setAttachedToModel = function() end, kind = kind, getType = function() return kind end, isRanged = function() return gun end,
        isBroken = function(s) return s.broken == true end, getConditionMax = function() return 10 end, getCondition = function(s) return s.left or 10 end, setCondition = function(s, v) assert(v >= 0 and v <= 10) s.left, s.broken = v, v == 0 end,
        getMaxRange = function(s) return gun and 15 or s.far or 1.25 end, getMinRange = function(s) return s.near or 0.61 end, getScriptItem = function() return { isCantEat = function() return kind == "TinnedBeans" end, containsWeaponCategory = function(_, c) assert(c) return c == "lb" end } end,
        isTwoHandWeapon = function() return kind == "BaseballBat" or kind == "Shotgun" end }
end
AttachedWeaponDefinitions = { attachedWeaponCustomOutfit = { Survivalist02_Late = { weapons = { { weapons = { "Base.Pistol" }, ensureItem = "Base.HolsterSimple" }, { weapons = { "Base.Bedroll" } },
    { weapons = { "Base.Nonsense", "Base.Machete" } }, {} } } } }

-- What holds things: a body's pockets, a corpse, a bag, a cupboard
function box(things)
    local b
    for _, item in ipairs(things) do item.box = nil end
    b = { isExplored = function(s) return s.explored == true end, setExplored = function(s, on) s.explored = on end, setHasBeenLooted = function(s, on) s.looted = on end, setDrawDirty = function() end,
        getParent = function(s) return s.parent end, getContainerPosition = function() return nil end, getOpenSound = function() return "open" end, getCloseSound = function() return "close" end, things = things, AddItem = function(s, item) if type(item) == "string" then item = instanceItem(item) end item.box = s table.insert(things, item) return item end,
        Remove = function(_, item) for i = #things, 1, -1 do if things[i] == item then table.remove(things, i) item.box = nil end end end,
        contains = function(_, item) return item.box == b end, getItems = function() return list(things) end, isInCharacterInventory = function(_, c) return c:getInventory() == b end,
        getItemCountRecurse = function(s, key) return s:getAllEvalRecurse(function(i) return "Base." .. i.kind == key end):size() end,
        hasRoomFor = function() return not full end, getCapacityWeight = function() return 6 end, getMaxWeight = function() return 12 end,
        getAllEvalRecurse = function(_, f) local found = {} local function into(all) for _, item in ipairs(all) do if f(item) then table.insert(found, item) end if item:getInventory() then into(item:getInventory().things) end end end into(things) return list(found) end }
    for _, item in ipairs(things) do item.box = b end
    return b
end

----- a body -----
function s_hunger(data) return data.hunger or 0 end
function newBody(x, y, z)
    local things, worn, skills = {}, {}, {}
    local inventory = box(things)
    local parts, data = { newPart("Hand_L", 0), newPart("ForeArm_L", 1), newPart("UpperArm_R", 2) }, {}
    local b = { class = "IsoPlayer", parts = parts, getModData = function() return data end, x = x, y = y, z = z, things = things, worn = worn, health = 100,
        getX = function(s) return s.x end, getY = function(s) return s.y end, getZ = function(s) return s.z end,
        isDead = function(s) return s.health <= 0 end, getCurrentSquare = function(s) return not s.gone and square(math.floor(s.x), math.floor(s.y), s.z) or nil end,
        getCurrentActionContextStateName = function(s) return s.state or "idle" end,
        getCurrentStateName = function(s) return (s.swing or 0) > 0 and "SwipeStatePlayer" or "IdleState" end, setVariable = function() end, getVehicle = function() return nil end,
        getInventory = function() return inventory end, getInventoryWeight = function() return #things * 0.1 + (burden or 0) end, getMaxWeight = function() return 8 end,
        getStats = function() return { get = function(_, what) assert(what == "hunger") return s_hunger(data) end } end, Eat = function(s, item, part) assert(part == 1 and item.box == inventory) data.hunger, s.ate = 0, (s.ate or 0) + 1 inventory:Remove(item) end,
        getClothingItem_Back = function() for _, item in ipairs(worn) do if item.class == "InventoryContainer" then return item end end return nil end, removeWornItem = function(_, item) for n, i in ipairs(worn) do if i == item then table.remove(worn, n) return end end error("not worn") end,
        getWornItems = function() return { size = function() return #worn end, getItemByIndex = function(_, i) return worn[i + 1] end } end,
        getWornItem = function(s, where) assert(where == "shoes") return not s.barefoot and {} or nil end,
        attached = {}, getAttachedItem = function(s, place) assert(place) return s.attached[place] end, setAttachedItem = function(s, place, item) assert(place and item) s.attached[place] = item end,
        removeAttachedItem = function(s, item) for place, i in pairs(s.attached) do if i == item then s.attached[place] = nil end end end,
        isAttachedItem = function(s, item) for _, i in pairs(s.attached) do if i == item then return true end end return false end,
        reportEvent = function() end, getEmitter = function() return { playSound = function() return 1 end, stopSound = function() end } end,
        getPrimaryHandItem = function(s) return s.hand end, setPrimaryHandItem = function(s, i) s.hand = i end,
        getSecondaryHandItem = function(s) return s.other end, setSecondaryHandItem = function(s, i) s.other = i end,
        getPerkLevel = function(_, perk) assert(perk) return skills[perk] or 0 end, setPerkLevelDebug = function(_, perk, level) assert(perk) skills[perk] = level end,
        getXp = function() return { setXPToLevel = function(_, perk, level) assert(skills[perk] == level) end } end, skills = skills,
        isOnFloor = function(s) return s.down == true end, isGodMod = function(s) return s.god == true end, getMeleeDelay = function(s) return s.delay or 0 end, getRecoilDelay = function() return 0 end,
        isAttackStarted = function(s) return s.stuck == true end, setAttackStarted = function(s, on) assert(on == false) s.stuck = nil end,
        isPerformingAttackAnimation = function() return false end, setPerformingAttackAnimation = function(_, on) assert(on == false) end, getAimingDelay = function(s) return s.blur or 25 end,
        getMoodles = function(s) return { getMoodleLevel = function(_, m) assert(m == "breath") return s.tired or 0 end } end,
        Kill = function(s) s.health = 0 end, isGhostMode = function(s) return s.ghost == true end, setGhostMode = function(s, on) assert(type(on) == "boolean") s.ghost = on end,
        teleportTo = function(s, x, y) s.x, s.y, s.stale = x + 0.5, y + 0.5, true end, getClimbingFailChanceInt = function() return 5 end,
        getDescriptor = function() return { getForename = function() return "Ann" end, getSurname = function() return "Lee" end,
            getVoicePrefix = function() return "VoiceFemale" end, getVoiceType = function() return 1 end } end,
        getBodyDamage = function(s) return { RestoreToFullHealth = function() s.health = 100 for _, p in ipairs(parts) do p:setCut(nil) end end, getBodyParts = function() return list(parts) end,
            ReduceGeneralHealth = function(_, n) s.health = s.health - n end, SetBandaged = function(_, i, on, life, _, what) assert(on and life > 0 and what) parts[i + 1].bound, parts[i + 1].blood = what, nil end, getOverallBodyHealth = function() return s.health end, getNumPartsBitten = function() return 0 end,
            getNumPartsScratched = function() return 0 end, getNumPartsBleeding = function() local n = 0 for _, p in ipairs(parts) do if p.blood then n = n + 1 end end return n end, IsInfected = function() return false end } end,
        getWeaponLevel = function(_, weapon) assert(weapon) return 0 end, addLineChatElement = function(s, t) assert(t) spoken = t end, faceLocationF = function(s, x, y) assert(x and y) s.looks, s.fx, s.fy = true, x, y end,
        isInvisible = function() return false end, isSneaking = function(s) return s.sneaks == true end, isRunning = function() return false end, isSprinting = function() return false end,
        isPlayerMoving = function(s) return s.moves == true end,
        getPathFindBehavior2 = function() return { pathToLocation = function() end } end, faceThisObject = function(s, o) s.fx, s.fy = o.x, o.y end, Say = function(s) said = (said or 0) + 1 end }
    return b
end
player = newBody(0.5, 0.5, 0)
function getSpecificPlayer() return player end
function getPlayer() return player end

----- the queue: what a body does -----
BehaviorResult = { Working = "working" }
current = {}
local Action = {}
Action.__index = Action
function Action:derive(type) local c = { Type = type } setmetatable(c, self) c.__index = c self.__index = self return c end
function Action:new(character) local o = { character = character } setmetatable(o, self) return o end
ISWalkToTimedAction = Action:derive("ISWalkToTimedAction")
function ISWalkToTimedAction:isValid() return gameSpeed <= 2 end
function ISWalkToTimedAction:new(c, location) local o = Action.new(self, c) o.location = location return o end
local function atWindow(kind, ticks, does)
    local a = Action:derive(kind)
    a.new = function(self, c, w) local o = Action.new(self, c) o.window, o.ticks, o.does = w, ticks, does return o end
    return a
end
ISOpenCloseDoor = atWindow("door", 1, function(a) if not wedged and not a.window.stuck and not (a.window.bolted and a.character.x < 100) then a.window.open = not a.window.open end end)
ISOpenCloseWindow = atWindow("open", 5, function(a) if not jammed then a.window.open = true else a.character.state, a.character.holds = "openwindow", 100 end end)
ISSmashWindow = atWindow("smash", 5, function(a) a.window.smashed = true end)
ISRemoveBrokenGlass = atWindow("clear", 5, function(a) a.window.isGlassRemoved = function() return true end end)
ISClimbThroughWindow = atWindow("climb", 5, function(a) a.character.x = a.character.x < 100 and 100.5 or 99.5 end)
-- The game's own kind of action: so much time, 48 a second
ISBaseTimedAction = Action:derive("ISBaseTimedAction")
function ISBaseTimedAction:new(c) local o = Action.new(self, c) o.maxTime = -1 return o end
function ISBaseTimedAction:adjustMaxTime(t) return t end
function ISBaseTimedAction:getJobDelta() return 1 - self.left / self.maxTime end
for _, name in ipairs({ "setActionAnim", "setAnimVariable", "setOverrideHandModels", "overrideWeaponType", "restoreWeaponType", "start", "stop", "animEvent" }) do
    ISBaseTimedAction[name] = function() end
end
function ISBaseTimedAction:perform() current[self.character] = nil end
local function cut(c)
    local a = current[c]
    current[c] = nil
    if a and a.begun then a:stop() end
end
ISTimedActionQueue = { queues = setmetatable({}, { __index = function(_, c) return { queue = { current[c] } } end }), clear = function(c) cut(c) end, add = function(a) current[a.character] = a end,
    hasAction = function(a) return current[a.character] == a end }
-- Loading and racking as ISReloadWeaponAction and ISRackFirearm do it, in one go
local function handle(b, gun, does)
    local a = ISBaseTimedAction.new(setmetatable({ Type = "gun" }, { __index = ISBaseTimedAction }), b)
    a = setmetatable({ character = b, maxTime = 40, Type = "gun", isValid = function() return b.hand == gun end }, { __index = ISBaseTimedAction })
    a.perform = function(s) if not clumsy then does() end ISBaseTimedAction.perform(s) end
    return a
end
local function rack(gun)
    gun.jam = nil
    if not gun.chamber and gun.rounds > 0 then gun.chamber, gun.rounds = true, gun.rounds - 1 end
end
ISRackFirearm = { new = function(_, b, gun)
    local a = handle(b, gun, function() racked = (racked or 0) + 1 rack(gun) end)
    a.Type = "ISRackFirearm"
    return a
end }
ISReloadWeaponAction = { canShoot = function(b, gun) assert(b) return gun.chamber == true and not gun.jam end,
    BeginAutomaticReload = function(b, gun)
        ISTimedActionQueue.add(handle(b, gun, function()
            loadings = (loadings or 0) + 1
            local magazine, mine = gun:getBestMagazine(b), b:getInventory()
            if gun:getMagazineType() then
                if gun.clip then mine:AddItem("Base.9mmClip").rounds = gun.rounds or 0 end
                gun.rounds, gun.clip = magazine.rounds, true
                mine:Remove(magazine)
            else
                while gun.rounds < 5 and mine:getItemCountRecurse("Base.Shells") > 0 do
                    for _, i in ipairs(b.things) do if i.kind == "Shells" then mine:Remove(i) break end end
                    gun.rounds = gun.rounds + 1
                end
            end
            rack(gun)
        end))
    end }
local function act(c, a)
    if (c.swing or 0) > 0 or c.shaken then cut(c) return end      -- as the game does in every frame of a blow: SwipeStatePlayer.execute
    if not a:isValid() then cut(c) return end
    assert(not c.guards, "the weapon raised and the hands busy")
    if a.maxTime then
        assert(a.maxTime > 1)
        if not a.begun then a.begun, a.left, a.action = true, a.maxTime, {} a:start() end
        a.left = a.left - 0.8
        if a.left <= 0 then a:animEvent("detachConnect") a:perform() end
        return
    end
    if not a.location then
        a.ticks = a.ticks - 1
        if a.ticks <= 0 then current[c] = nil a.does(a) end
        return
    end
    a.result = BehaviorResult.Working
    if fenced then return end
    local gx, gy = a.location:getX() + 0.5, a.location:getY() + 0.5
    local dx, dy = gx - c.x, gy - c.y
    local far, step = math.sqrt(dx * dx + dy * dy), c.pace == "walk" and 0.05 or c.pace == "sneak" and 0.03 or 0.12
    if far <= step then c.x, c.y, c.z = gx, gy, a.location:getZ() current[c] = nil return end
    local nx, ny = c.x + dx / far * step, c.y + dy / far * step
    -- The wall of the house: the pathfinder ends the walk there
    if (nx >= 100) ~= (c.x >= 100) then
        if rear and rear.open and c.y > 24 and c.y < 31.2 then c.x, c.y = nx, ny return end
        if not atDoor(c.y) or door.locked and not door.open and c.x < 100 then current[c] = nil return end
        door.open = true
    end
    c.x, c.y, c.fx, c.fy = nx, ny, nx + dx, ny + dy
end
ISTimedActionQueue.isValid = nil
function Action:isValid() return true end

----- the Java side -----
live, disk, leaks = {}, nil, 0
RemainNative = {
    apiVersion = function() return 27 end, version = function() return "test" end, isReady = function() return true end, startError = function() return nil end,
    pzopt = function() return "not installed" end, patchProblems = function() return "" end, lastError = function() return lastError end,
    spawn = function(x, y, z, female)
        assert(type(female) == "boolean")
        local b = newBody(x + 0.5, y + 0.5, z) b.pace = "walk" live[b] = { updates = 0, draws = 0 } return b
    end,
    despawn = function(b)
        live[b], current[b] = nil, nil
        b.gone = true
        for _, z in ipairs(zombies) do if z.target == b and not clinging then z.target = nil end end
    end,
    strays = function() local n = 0 for _, z in ipairs(zombies) do if z.target and not live[z.target] then n = n + 1 end end return n end, isBody = function(b) return live[b] ~= nil end,
    count = function() local n = 0 for _ in pairs(live) do n = n + 1 end return n end, sweep = function() return 0 end, reset = function() live = {} end,
    pace = function(b, pace) assert(pace == "walk" or pace == "run" or pace == "sprint" or pace == "sneak") b.pace = lame and "walk" or pace end, solid = function(b, on) b.solid = on end,
    -- The weapon raised without a foe
    guard = function(b, x, y) assert(x and y and not current[b] and not b.foe, "raises the weapon while it is busy") b.guards, b.creeps, b.fx, b.fy, b.guarded = true, nil, x, y, (b.guarded or 0) + 1 end,
    atEase = function(b) b.guards, b.creeps = nil, nil end,
    creep = function(b, x, y, z)
        assert(z == 0 and not current[b] and not b.foe, "creeps while it is busy")
        if (x + 0.5 - b.x) ^ 2 + (y + 0.5 - b.y) ^ 2 < 0.09 then b.creeps = nil return "there" end
        if stairway then return "none" end
        b.guards, b.creeps = true, { x = x + 0.5, y = y + 0.5 }
        return "on"
    end,
    stores = function(b, all)
        assert(b.survey)
        local found = {}
        for _, c in ipairs(cupboards or {}) do
            local seen = all
            for _, r in ipairs(rooms) do seen = seen or r.name == c.room and r.seen end
            if seen then table.insert(found, { box = c.box, object = c, type = c.type, room = c.room, x = c.x + 0.5, y = c.y + 0.5, z = 0, stand = square(c.x, c.y + 1, 0) }) end
        end
        return found
    end,
    -- What lies about in the house, as far as the room next to it is seen
    lying = function(b)
        assert(b.survey)
        local found = {}
        for _, s in pairs(squares) do
            if s.getX() >= 100 and #s.lying > 0 then
                local near, gap
                for _, r in ipairs(rooms) do
                    local d = (r.x - s.getX()) ^ 2 + (r.y - s.getY()) ^ 2
                    if (r.z or 0) == s.getZ() and (not gap or d < gap) then near, gap = r, d end
                end
                if near and near.seen then
                    for _, w in ipairs(s.lying) do table.insert(found, { item = w.getItem(), room = near.name, x = s.getX() + 0.5, y = s.getY() + 0.5, z = s.getZ(), stand = s }) end
                end
            end
        end
        return found
    end,
    houses = function(b, radius) assert(radius > 0) return lonely and { { building = "house", inside = square(100, 20, 0), gap = 20, rooms = 4, x = 100, y = 10 } } or {} end,
    stance = function(b, foe) b.guards, b.creeps = nil, nil assert(not foe or not current[b], "raises the weapon while it walks") b.foe, b.ahead, b.side, b.wish, b.hips, b.walks, b.beside = foe, 0, 0, nil, nil, nil, nil end,
    wear = function(b, left)
        b.hand:setCondition(left)
        if left == 0 and handles then b.hand = instanceItem("Base.Handle") b.hand.far = 1.1 end
    end,
    posture = function(foe) return foe.falls and "falls" or foe.down and "lies" or "stands" end,
    hips = function(b, on) assert(type(on) == "boolean") b.hips = on end, armPain = function(b) return b.ache or 0 end,
    under = function(b, foot)
        assert(type(foot) == "boolean")
        if (b.foe.x - b.x) ^ 2 + (b.foe.y - b.y) ^ 2 > (foot and 0.3 or 1) then return "" end
        return not headless and "head" or b.hips and "body" or "legs"
    end,
    -- Only while the head is being tested: everything else is about the hands and feet
    noticed = function(b, radius)
        local found = {}
        for _, z in ipairs(wits and zombies or {}) do
            local gap = math.sqrt((z.x - b.x) ^ 2 + (z.y - b.y) ^ 2)
            if gap <= radius and not z.hidden and not asleep and ((z.x >= 100) == (b.x >= 100) or through and door.open) then
                table.insert(found, { z = z, gap = gap, me = z.target == b, speed = z.speed or 3, stands = not z.down and not z.falls, inside = z.x >= 100 and b.x >= 100, thumps = z.thumps == true })
            end
        end
        return found
    end,
    doors = function(b, radius)
        local gap, inside = math.sqrt((99.5 - b.x) ^ 2 + (20.5 - b.y) ^ 2), b.x >= 100
        if gap > radius or door.broken or not doors then return {} end
        return { { door = door, building = "house", inside = square(100, 20, 0), outside = square(99, 20, 0), open = door.open == true, gap = gap, rooms = 4, beaten = beaten == true } }
    end,
    rare = function(b, radius, below) assert(type(below) == "boolean") return "0 of them" end,
    cellars = function(house) assert(house == "house") return basement and { "cellar" } or {} end,
    fronts = function(b, radius, locked)
        assert(type(locked) == "boolean")
        if not doors or door.locked and not locked or beaten or b.stale then return {} end
        local all = { { door = door, building = "house", inside = square(100, 20, 0), outside = square(99, 20, 0), gap = 10, rooms = 4, start = square(92, 20, 0) } }
        if rear then all[2] = { door = rear, building = "house", inside = square(100, 30, 0), outside = square(99, 30, 0), gap = 20, rooms = 4, start = square(92, 30, 0) } end
        return all
    end,
    -- Going through a house: its rooms are spots to get to, "rooms" in the test: { name, x, y, door, near, corner }
    entrances = function(b, house)
        assert(house == "house")
        if not doors then return {} end
        local all = { { door = door, inside = square(100, 20, 0), outside = square(99, 20, 0), open = door.open == true, gap = math.sqrt((99.5 - b.x) ^ 2 + (20.5 - b.y) ^ 2) } }
        if rear then all[2] = { door = rear, inside = square(100, 30, 0), outside = square(99, 30, 0), open = rear.open == true, gap = math.sqrt((99.5 - b.x) ^ 2 + (30.5 - b.y) ^ 2) } end
        return all
    end,
    surveyBegin = function(b, house, again)
        assert(live[b] and house == "house" and again == true)
        if huge then return { rooms = 90, squares = 5000, big = true } end
        for _, r in ipairs(rooms) do r.seen, r.skipped, r.looked, r.told = nil, nil, nil, nil end
        b.survey = { shut = {} }
        local below = 0
        for _, r in ipairs(rooms) do if r.z then below = below + 1 end end
        return { rooms = #rooms, squares = #rooms * 9, big = false, near = square(100, 12, 0), below = below, cellars = below > 0 and { cellar = true } or {} }
    end,
    surveyLook = function(b)
        if not b.survey then return nil end
        local left, done, turn, place = 0, {}, nil, -1
        for i, r in ipairs(rooms) do
            if b.z == (r.z or 0) and (r.x + 0.5 - b.x) ^ 2 + (r.y + 0.5 - b.y) ^ 2 < 1.5 then
                place = i
                if r.corner and not r.looked then
                    if b.fx == r.corner and not current[b] then r.looked = true else turn = { x = r.corner, y = b.y } end
                end
                r.seen = r.looked or not r.corner
            end
            if r.seen and not r.told then r.told = true table.insert(done, r.name) end
            if not r.seen and not r.skipped then left = left + 1 end
        end
        local goal = b.survey.goal
        return { left = left, rooms = left, place = place, goal = goal ~= nil and not goal.seen and not goal.skipped, done = table.concat(done, ", "), turn = turn }
    end,
    surveyNext = function(b)
        b.survey.goal = nil
        for _, r in ipairs(rooms) do
            if not r.seen and not r.skipped and not (r.door and b.survey.shut[r.door]) and not (b.x < 98 or b.x < 100 and not door.open and not (rear and rear.open)) then
                b.survey.goal = r
                local shut = r.door and not r.door.open
                return { x = r.x, y = r.y, z = r.z or 0, room = r.name, cost = 5, door = shut and r.door or nil, near = shut and square(r.near, r.y, 0) or nil, far = shut and square(r.near + 1, r.y, 0) or nil }
            end
        end
        return nil
    end,
    surveyAround = function(b, to) assert(to) around = b.y < 25 and to:getY() == 30 and { square(95, 24, 0), square(95, 28, 0), to } or nil return around end,
    surveyShut = function(b, d) assert(d) b.survey.shut[d] = true end, surveySkip = function(b) b.survey.goal.skipped = true end,
    surveyEnd = function(b)
        if not b.survey then return nil end
        local n, missed = 0, {}
        for _, r in ipairs(rooms) do if r.seen then n = n + 1 else table.insert(missed, r.name) end end
        b.survey = nil
        return { rooms = #rooms, seen = n, missed = table.concat(missed, ", ") }
    end,
    roomPlaces = function(house, from, apart, many) assert(from and apart) local found = {} if house == "cellar" then for i = 1, many do found[i] = square(109 + i, 40, -1) end return found end assert(house == "house") for i = 1, many do found[i] = square(104 + 3 * i, 30, 0) end return found end,
    sic = function(z, b) assert(live[b]) if not blind and not asleep then z.target = b end end,
    overlooks = function(b, s) assert(s) return not walled end,
    -- Which way it looks counts only while the eyes are being tested
    glimpse = function(b, who)
        local function out(c) return nook and (c.x - nook.x) ^ 2 + (c.y - nook.y) ^ 2 < 2 end
        if who.ghost or walled == true or out(b) ~= out(who) or (b.x >= 100) ~= (who.x >= 100) then return nil end
        local dx, dy = who.x - b.x, who.y - b.y
        local gap = math.sqrt(dx * dx + dy * dy)
        local rate = 4
        if eyes then
            if gap > 40 then return nil end
            rate = 4 * (1 - gap / 40) * (dark and 0.1 or 1) * (who.sneaks and 0.25 or 1)
            local ahead = b.fx and dx * (b.fx - b.x) + dy * (b.fy - b.y) or 1
            if ahead < 0 and gap > 1.2 then rate = 0 end
        end
        return { rate = rate, gap = gap, light = dark and 0.1 or 1, crouches = who.sneaks == true, covered = false, faces = stare or 0, fx = 1, fy = 0, aims = who.aims == true,
            lies = who.down == true, arms = not who.hand and "nothing" or who.hand:isRanged() and "gun" or "weapon", bag = who.bag == true, busy = who.busy or 0 }
    end,
    places = function(b, kind, x, y, z, fx, fy)
        assert(x and y and z and fx and fy)
        local dx, dy = b.x - x, b.y - y
        local gap = math.max(0.1, math.sqrt(dx * dx + dy * dy))
        if kind == "hide" then return nook and { { x = math.floor(nook.x), y = math.floor(nook.y), z = 0, unseen = true } } or {} end
        if kind == "leave" and trapped then return {} end
        local far = kind == "follow" and 10 or gap + 15
        local list = { { x = math.floor(x + dx / gap * far), y = math.floor(y + dy / gap * far), z = 0, unseen = false } }
        if kind == "leave" and aside then list[2] = { x = math.floor(b.x), y = math.floor(b.y + 20), z = 0, unseen = false } end
        return list
    end,
    hears = function(b, x, y, z, radius) return math.max(0, 1 - ((x + 0.5 - b.x) ^ 2 + (y + 0.5 - b.y) ^ 2) / radius ^ 2) end,
    sound = function(b) return noise end, lookout = function(b) lookouts = (lookouts or 0) + 1 return { x = b.x + 5, y = b.y } end,
    hideouts = function(b) assert(b.x >= 100, "hides outside") return { square(108, 24, 0), square(104, 28, 0) } end,
    -- Their dead: near or in front of it; on this side of the wall
    dead = function(b, radius)
        local found = {}
        for _, s in pairs(squares) do
            local d = s.corpse
            if d and d.around then
                local dx, dy = s.getX() + 0.5 - b.x, s.getY() + 0.5 - b.y
                local gap = math.sqrt(dx * dx + dy * dy)
                if gap <= radius and (s.getX() >= 100) == (b.x >= 100) and (gap < 2.5 or not b.fx or dx * (b.fx - b.x) + dy * (b.fy - b.y) > 0) then
                    local shown = {}
                    for _, item in ipairs(d.around) do if item.box == d:getContainer() then table.insert(shown, item) end end
                    table.insert(found, { dead = d, box = d:getContainer(), x = s.getX() + 0.5, y = s.getY() + 0.5, z = s.getZ(), gap = gap, stand = square(s.getX() - 1, s.getY(), s.getZ()), human = not d:isZombie(),
                        name = d:isZombie() and "a zombie" or "Bob Roe", room = "open", shown = shown })
                end
            end
        end
        return found
    end,
    litter = function(b, x, y, radius)
        local found = {}
        for _, s in pairs(squares) do
            if #s.lying > 0 and math.sqrt((s.getX() + 0.5 - x) ^ 2 + (s.getY() + 0.5 - y) ^ 2) <= radius then
                for _, w in ipairs(s.lying) do table.insert(found, { item = w.getItem(), x = s.getX() + 0.5, y = s.getY() + 0.5, z = s.getZ(), stand = s, room = "open" }) end
            end
        end
        return found
    end,
    heard = function(b, radius)
        local n = 0
        for _, z in ipairs(zombies) do if z.thumps and (z.x - b.x) ^ 2 + (z.y - b.y) ^ 2 < radius * radius then n = n + 1 end end
        return n
    end,
    footGap = function(b) return math.sqrt((b.foe.x - b.x) ^ 2 + (b.foe.y - b.y) ^ 2) end,
    standing = function(b, radius)
        local n = 0
        for _, z in ipairs(zombies) do if not z.down and not z.falls and (z.x - b.x) ^ 2 + (z.y - b.y) ^ 2 <= radius * radius then n = n + 1 end end
        return n
    end,
    step = function(b, ahead, side) assert(ahead and side) b.ahead, b.side = ahead, side end,
    runs = function(foe) return foe.class == "IsoZombie" and foe.speed == 1 and foe.target ~= nil end,
    meet = function(b, shove, reach) assert(type(shove) == "boolean" and reach > 0.5) b.wish, b.shove, b.reach = 20, shove, reach end,
    walkUp = function(b, near)
        assert(near >= 0) b.beside = near
        local far = b.foe and (b.foe.down or b.foe.falls) and near > 0 and math.sqrt((b.foe.x - b.x) ^ 2 + (b.foe.y - b.y) ^ 2) or 0
        b.walks = far > near + 0.3 or b.walks and far > near
        return b.walks
    end,
    strike = function(b, shove) assert(type(shove) == "boolean") b.wish, b.shove, b.reach = 20, shove, nil end, strikes = function(b) return b.strikes or 0 end, landed = function(b) return b.landed or 0 end,
    striking = function(b) return (b.swing or 0) > 0 end, chance = function(b, foe)
        local gap = math.sqrt((foe.x - b.x) ^ 2 + (foe.y - b.y) ^ 2)
        if (b.x >= 100) ~= (foe.x >= 100) or gap > 15 or hidden then return -1 end
        return math.max(5, math.min(95, 90 - gap * 5 - (b.blur or 25)))
    end,
    putOn = function(b, cloth) if cloth.class == "InventoryContainer" then for i = #b.worn, 1, -1 do if b.worn[i].class == cloth.class then table.remove(b.worn, i) end end end table.insert(b.worn, cloth) if cloth.box ~= b:getInventory() then b:getInventory():AddItem(cloth) end end,
    clearWay = function(b, foe) return not between and (b.x >= 100) == (foe.x >= 100) end,
    equip = function(b, item, both)
        assert(not item or item.box == b:getInventory(), "holds what it does not have")
        if b.other and (both or b.other == b.hand or b.other == item) then b.other = nil end
        b.hand = item if both then b.other = item end
    end,
    outfitForNow = function(o) return o .. "_Late" end, wearOut = function(_, dirt, blood, holes) assert(dirt and blood and holes) end, groom = function(_, stage, wild) assert(stage >= 1 and stage <= 4 and type(wild) == "boolean") end,
    dressIn = function(b, names) for _, name in ipairs(names) do local item = instanceItem(name) table.insert(b.worn, item) b:getInventory():AddItem(item) end return "" end,
    dress = function(b) table.insert(b.worn, instanceItem("Base.Jacket")) b:getInventory():AddItem(b.worn[1]) return true end,
    look = function(b) local n = 0 for _, z in ipairs(zombies) do if z.target == b then n = n + 1 end end return n end, threats = function() return "" end,
    pack = function(b) assert(b.health > 0, "packs a dead one") return { bytes = b } end, packedBytes = function() return 2048 end,
    unpack = function(p, x, y, z)
        if ruined then lastError = "unpack failed" return nil end
        local b = newBody(x, y, z)
        for i, item in ipairs(p.bytes.things) do if not (forgetful and i == 1) then b:getInventory():AddItem(item) end end
        for _, item in ipairs(p.bytes.worn) do table.insert(b.worn, item) end
        for perk, level in pairs(p.bytes.skills) do b.skills[perk] = level end
        b.hand, b.other, b.health, b.pace = p.bytes.hand, p.bytes.other, p.bytes.health, "walk"
        live[b] = { updates = 0, draws = 0 }
        return b
    end,
    recall = function() lastError = nil return disk end, store = function(all) disk = all return "" end, storedBytes = function() return 1000 end,
    tick = function() end, leaks = function() return leaks end, measureBegin = function() begun = (begun or 0) + 1 end, measureEnd = function() return "frames=1" end,
    updates = function(b) return live[b] and live[b].updates or 0 end, draws = function(b) return live[b] and live[b].draws or 0 end,
    describe = function() return "fine" end, scene = function() return "quiet" end,
    collect = function() collected = true end, kept = function() return hoards and 9 or 0 end,
    watch = function() zombieLines = { "z1 - | idle" } end, takeZombie = function() return table.remove(zombieLines or {}) end, takeNote = function() return nil end, takeNews = function() return nil end, report = function() return "" end,
    silentPatches = function() return silent or "" end,
}
function addZombiesInOutfit(x, y, z)
    local zombie = { class = "IsoZombie", x = x, y = y, health = 100, getHealth = function(s) return s.health end, getX = function(s) return s.x end, getY = function(s) return s.y end, getZ = function() return z end,
        isOnFloor = function(s) return s.down == true end, isGodMod = function() return false end, getVehicle = function() return nil end,
        getCurrentSquare = function(s) return square(math.floor(s.x), math.floor(s.y), z) end,
        getTarget = function(s) return s.target end, isUseless = function(s) return asleep == true or s.useless == true end, setUseless = function(s, on) s.useless = on end, isDead = function(s) return s.health <= 0 end,
        removeFromWorld = function(s) for i = #zombies, 1, -1 do if zombies[i] == s then table.remove(zombies, i) end end end, removeFromSquare = function() end,
        attached = {}, clearAttachedItems = function(s) s.attached = {} end, setAttachedItem = function(s, place, item) assert(place and item) s.attached[place] = item end,
        Kill = function(s)
            s.health, s.things = 0, {}
            for _, item in pairs(s.attached) do table.insert(s.things, item) end
            s:removeFromWorld()
            s:getCurrentSquare().corpse = corpse(s)
        end,
        faceThisObject = function(s) s.faces = true end, doSprinter = function(s) s.speed = 1 end, doShambler = function(s) s.speed = 3 end }
    table.insert(zombies, zombie)
    return list({ zombie })
end

function corpse(b)
    local held, at = box(b.things), square(math.floor(b.x), math.floor(b.y), b:getZ())
    local data, around, zombie = {}, {}, b.class == "IsoZombie"
    for _, item in ipairs(b.worn or {}) do if item.class == "InventoryContainer" then table.insert(around, item) end end
    for _, item in pairs(b.attached or {}) do table.insert(around, item) end
    local d = { class = "IsoDeadBody", around = around, isZombie = function() return zombie end, getModData = function() return data end, getX = function() return b.x end, getY = function() return b.y end,
        getContainer = function() return held end, getSquare = function(s) return at.corpse == s and at or nil end, getStaticMovingObjectIndex = function(s) return at.corpse == s and 0 or -1 end }
    held.explored, held.parent = not zombie, d
    if drops and b.hand and not zombie then held:Remove(b.hand) at:AddWorldInventoryItem(b.hand) end
    return d
end

-- A blow: 30 ticks, it lands in the middle, and then the arms rest
local function fight(b)
    local foe = b.foe
    b.delay = math.max(0, (b.delay or 0) - 1)
    b.blur = foe and math.max(0, (b.blur or 25) - 0.6) or 25
    local shot = b.hand and b.hand:isRanged() and not b.shove
    if (b.swing or 0) > 0 then
        b.swing = b.swing - 1
        if b.swing == 15 and not harmless then b.landed = (b.landed or 0) + 1 end
        if b.swing == 15 and foe and not foe.god then
            local gap = math.sqrt((foe.x - b.x) ^ 2 + (foe.y - b.y) ^ 2)
            if shot then
                assert(b.hand.chamber, "pulls the trigger of an empty gun")
                b.shots, b.hand.chamber = (b.shots or 0) + 1, false
                if b.hand.kind == "Pistol" then rack(b.hand) else pumps = b end
                b.blur = 15
            end
            if (shot or gap <= math.max(1.25, not b.shove and b.hand and b.hand:getMaxRange() or 0) + (foe.leans or 0)) and not harmless then
                local prey = foe.class == "IsoZombie"
                if not b.shove or foe.down and not painless then foe.health = foe.health - 20 end
                if b.shove and not foe.down and (b.pushes or prey and b.landed % 3 == 0) then foe.down = true end
                if prey or foe.down then
                    assert(not foe.falls, "strikes at one that falls")
                    b.how = b.how or { foot = 0, weapon = 0 }
                    local how = b.shove and "foot" or "weapon"
                    b.how[how] = b.how[how] + 1
                end
                if foe.health <= 0 and foe.removeFromWorld then foe:removeFromWorld() end
                fire("OnWeaponHitCharacter", b, foe, b.hand, 1)
            end
        end
        if b.swing == 0 then
            b.delay = 10
            local gun = b.hand
            if pumps == b then pumps = nil ISTimedActionQueue.add(handle(b, gun, function() rack(gun) end)) end     -- OnPlayerAttackFinished
        end
        return
    end
    if not foe or foe.health <= 0 then return end
    local dx, dy = foe.x - b.x, foe.y - b.y
    local far = math.max(0.01, math.sqrt(dx * dx + dy * dy))
    if b.walks then
        if mired then return end
        if far <= b.beside then b.walks = false else b.x, b.y = b.x + dx / far * 0.05, b.y + dy / far * 0.05 end
        b.plain, b.wish = (b.plain or 0) + 1, nil
        return
    end
    if not (walled and b.ahead < 0) and not (barred and far < 1.9 and b.ahead > 0) and not mired and (far > 0.4 or b.ahead < 0) then
        b.x, b.y = b.x + (dx * b.ahead - dy * b.side) / far * 0.03, b.y + (dy * b.ahead + dx * b.side) / far * 0.03
    end
    if b.wish then
        b.wish = b.wish - 1
        if b.delay == 0 and b.hand and b.hand.broken then b.hand = nil end      -- as the game does: IsoGameCharacter.CanAttack
        if b.delay == 0 and (not b.reach or far - (foe.speed == 1 and 0.8 or 0) <= b.reach) then b.wish, b.swing, b.strikes, b.at = nil, 30, (b.strikes or 0) + 1, far fire("OnWeaponSwing", b, b.hand) elseif b.wish == 0 then b.wish = nil end
    end
end

function tick(times)
    for _ = 1, times or 1 do
        now = now + 16
        if gameSpeed > 0 then
            for c, a in pairs(current) do if live[c] then act(c, a) end end
            for b in pairs(live) do
                fight(b)
                if b.health <= 0 and corpses then
                    square(math.floor(b.x), math.floor(b.y), b.z).corpse = corpse(b)
                    live[b] = nil
                end
            end
            for b in pairs(live) do
                local to = b.creeps
                if to and not heavyFeet then
                    local dx, dy = to.x - b.x, to.y - b.y
                    local far = math.sqrt(dx * dx + dy * dy)
                    if far > 0.04 then b.x, b.y, b.fx, b.fy = b.x + dx / far * 0.04, b.y + dy / far * 0.04, to.x + dx, to.y + dy end
                end
                if b.holds then b.holds = b.holds - 1 if b.holds == 0 then b.holds, b.state = nil, nil end end
            end
            for _, n in pairs(live) do n.updates, n.draws = n.updates + 1, n.draws + 1 end
            for _, z in ipairs(zombies) do
                if not blind and not z.target then      -- the nearest
                    local nearest = math.huge
                    for b in pairs(live) do
                        local gap = (b.x - z.x) ^ 2 + (b.y - z.y) ^ 2
                        if gap < nearest then z.target, nearest = b, gap end
                    end
                end
                local at = z.target
                if z.circles then
                    z.turned = (z.turned or 0) + 0.02
                    z.x, z.y = z.circles.x + math.cos(z.turned) * z.round, z.circles.y + math.sin(z.turned) * z.round
                end
                if wits and at and not z.down and not z.stuck and (z.x >= 100) == (at.x >= 100) then
                    local dx, dy = at.x - z.x, at.y - z.y
                    local far, step = math.sqrt(dx * dx + dy * dy), z.speed == 1 and 0.1 or 0.02
                    if far > 0.7 then z.x, z.y = z.x + dx / far * step, z.y + dy / far * step end
                end
            end
        end
        -- The alarm of the house: whoever goes in sets it off, and it is said again in every frame
        for b in pairs(live) do if alarmed and b.x >= 100 then alarmed, ringing = nil, 1500 end end
        if ringing then
            ringing = ringing > 1 and ringing - 1 or nil
            fire("OnWorldSound", 105, 20, 0, 600, 600, { class = "Alarm" })
        end
        fire("OnTick")
    end
end
function until_(what, most)
    for _ = 1, most do
        if what() then return true end
        tick()
    end
    return false
end
