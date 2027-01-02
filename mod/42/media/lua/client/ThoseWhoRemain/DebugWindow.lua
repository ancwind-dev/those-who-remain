-- The debug window (key K, only with -debug). Four pages: who is around, where, what they do and why, with the orders for the chosen
-- one; the checks (Checks.lua); what has been seen of them in the game so far (Seen.lua); the end of the journal. Below, on all pages: how
-- things stand, and the button for "something is wrong right now". While it is open, NPCs have their names and what they do above their heads.

require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISScrollingListBox"
require "ThoseWhoRemain/People"
require "ThoseWhoRemain/Checks"
require "ThoseWhoRemain/Watch"
require "ThoseWhoRemain/Seen"

local T = ThoseWhoRemain
local P, J, C, S = T.People, T.Journal, T.Checks, T.Seen

local FONT = UIFont.Small
local PAD = 8
local REFRESH_MS = 200
local LIST_WIDTH = 270
local ROW = 10               -- a button is so much higher than a line
local BINDING = "ThoseWhoRemain_Panel"

ThoseWhoRemainWindow = ISCollapsableWindow:derive("ThoseWhoRemainWindow")
local Window = ThoseWhoRemainWindow

local function text(key, ...)
    return getText("IGUI_TWR_" .. key, ...)
end

-- As the game has it, or as it is: a state without a translation is shown in English
local function word(kind, name)
    return getTextOrNull("IGUI_TWR_" .. kind .. "_" .. tostring(name):gsub("[^%w]", "_")) or tostring(name)
end

local function number(n) return string.format("%d", math.floor(n + 0.5)) end

local function say(key)
    getSpecificPlayer(0):Say(text(key))
end

----- actions -----

function T.report()
    T.log("java: " .. RemainNative.report())
    local silent = RemainNative.silentPatches()
    if #T.people > 0 and silent ~= "" then T.log("WARN patches that never ran: " .. silent) end
    if getPlayer() ~= getSpecificPlayer(0) then T.log("WARN getPlayer() is not the player") end
    for _, npc in ipairs(T.people) do
        T.log(P.snapshot(npc), npc)
        T.log("has: " .. T.Save.outline(npc.body), npc)
        T.log(RemainNative.describe(npc.body), npc)
    end
    J.flush()
end

-- "Something is wrong right now": a line to search for, with the state of everybody at this moment
function T.mark()
    J.marks = J.marks + 1
    T.log("=== MARK " .. J.marks .. ": the player saw a problem ===")
    T.report()
end

function T.spawnZombie(square, sprinter)
    if T.Quiet.busy() and not T.Bench.running then return say("Busy") end
    local made = addZombiesInOutfit(square:getX(), square:getY(), square:getZ(), 1, nil, nil)
    if sprinter and made and made:size() > 0 then made:get(0):doSprinter() end
    T.note(nil, (sprinter and "a sprinter" or "a zombie") .. " was put at " .. square:getX() .. "," .. square:getY())
end

-- Four at once, so that they come together
function T.spawnPack(square)
    local made = 0
    for x = -1, 1 do
        for y = -1, 1 do
            local s = getCell():getGridSquare(square:getX() + x, square:getY() + y, square:getZ())
            if s and s:isFree(false) and made < 4 then
                T.spawnZombie(s, true)
                made = made + 1
            end
        end
    end
end

function T.spawnNpc(square)
    local npc = P.spawn(square)
    if not npc then say("NoSpawn") end
    return npc
end

-- The weapon in its hand: nearly done at the first click, broken at the second
function T.wear(npc)
    local item = npc.body:getPrimaryHandItem()
    if not item then return say("NoWeapon") end
    local left = item:getCondition() > 1 and 1 or 0
    T.log("the player wears out its weapon: " .. item:getType() .. ", " .. left .. " left", npc)
    RemainNative.wear(npc.body, left)
end

-- One after the other
local GUNS = { "Base.Pistol", "Base.Shotgun", "Base.Revolver_Long", "Base.HuntingRifle", "Base.DoubleBarrelShotgun" }
local lastGun = 0

function T.arm(npc)
    lastGun = lastGun % #GUNS + 1
    local gun = T.Look.giveGun(npc, GUNS[lastGun])
    if gun then T.log(string.format("the player gives it a gun: %s, %d more", T.Guns.describe(gun), T.Guns.spare(npc.body, gun)), npc) end
end

local function send(pace)
    return function(w, square) if w.chosen and not w.chosen.dead then w.chosen.told = true P.go(w.chosen, square, pace) end end
end

-- Whom a click there means: the nearest NPC or zombie, or the player
local function characterAt(square, but)
    local best, bestGap = nil, 1.6
    local function look(other)
        local gap = P.distance(other, square:getX() + 0.5, square:getY() + 0.5)
        if other ~= but and not other:isDead() and math.floor(other:getZ()) == square:getZ() and gap < bestGap then best, bestGap = other, gap end
    end
    for _, npc in ipairs(T.people) do look(npc.body) end
    local all = getCell():getZombieList()
    for i = 0, all:size() - 1 do look(all:get(i)) end
    look(getSpecificPlayer(0))
    return best
end

-- To look at it from near
local function goTo(npc)
    local b = npc.body
    local here = b:getCurrentSquare()
    local square = here and T.SelfTest.squareAround(b:getX(), b:getY(), here:getZ(), { 1.5, 4 }, here:getRoom(), function(x, y) return -P.distance(b, x, y) end)
    if square then getSpecificPlayer(0):teleportTo(square:getX(), square:getY(), square:getZ()) end
end

-- page: where it is to be found, none: everywhere. row: what stands before it. npc: for the chosen one. click, or pick: a click on
-- the ground is still to come. title: another one than its key
local BUTTONS = {
    { key = "Spawn", page = "People", row = "Create", pick = function(w, square) w.chosen = T.spawnNpc(square) or w.chosen end },
    { key = "SpawnZombie", page = "People", row = "Create", pick = function(_, square) T.spawnZombie(square) end },
    { key = "SpawnSprinter", page = "People", row = "Create", pick = function(_, square) T.spawnZombie(square, true) end },
    { key = "SpawnPack", page = "People", row = "Create", pick = function(_, square) T.spawnPack(square) end },
    { key = "Walk", page = "People", row = "Order", npc = true, pick = send("walk") },
    { key = "Run", page = "People", row = "Order", npc = true, pick = send("run") },
    { key = "Sprint", page = "People", row = "Order", npc = true, pick = send("sprint") },
    { key = "Come", page = "People", row = "Order", npc = true, click = function(w) w.chosen.told = true P.go(w.chosen, getSpecificPlayer(0):getCurrentSquare()) end },
    { key = "Hold", page = "People", row = "Order", npc = true, click = function(w) w.chosen.told = true P.hold(w.chosen) end },
    { key = "Clear", page = "People", row = "Order", npc = true, pick = function(w, square)
        w.chosen.told = true
        local ok, why = T.Clear.begin(w.chosen, square, "told to")
        if not ok then say(why == "big" and "ClearBig" or "ClearNone") end
    end },
    { key = "FightMe", page = "People", row = "Battle", npc = true, click = function(w) w.chosen.told = true P.fight(w.chosen, getSpecificPlayer(0), "told to") end },
    { key = "Fight", page = "People", row = "Battle", npc = true, pick = function(w, square)
        local foe = characterAt(square, w.chosen.body)
        if foe then w.chosen.told = true P.fight(w.chosen, foe, "told to") else say("NobodyThere") end
    end },
    { key = "Gun", page = "People", row = "Battle", npc = true, click = function(w) T.arm(w.chosen) end },
    { key = "Wear", page = "People", row = "Battle", npc = true, click = function(w) T.wear(w.chosen) end },
    { key = "Free", page = "People", row = "Other", npc = true, click = function(w) w.chosen.told, w.chosen.will = nil, nil P.hold(w.chosen) end },
    { key = "GoTo", page = "People", row = "Other", npc = true, click = function(w) goTo(w.chosen) end },
    { key = "Remove", page = "People", row = "Other", npc = true, click = function(w) P.remove(w.chosen, "by the player") end },
    { key = "Details", page = "Journal", row = "Show", title = function(w) return w.showDetails and "Details" or "DetailsOff" end,
        click = function(w) w.showDetails = not w.showDetails; w.shownSerial = -1 end },
    { key = "Only", page = "Journal", row = "Show", title = function(w) return w.onlyChosen and "Only" or "OnlyOff" end,
        click = function(w) w.onlyChosen = not w.onlyChosen; w.shownSerial = -1 end },
    { key = "Mark", click = function() T.mark(); say("Marked") end },
    { key = "Report", click = function() T.report(); say("Reported") end },
    { key = "Labels", title = function(w) return w.labels and "Labels" or "LabelsOff" end, click = function(w) w.labels = not w.labels end },
}

-- The checks have a page of their own: a button each, and next to it what it is about or what came of it
table.insert(BUTTONS, { key = "All", page = "Checks", check = {}, title = function() return C.queue and "AllStop" or "All" end,
    click = function() if not C.all() then say("Busy") end end })
for _, check in ipairs(C.LIST) do
    table.insert(BUTTONS, { key = check.key, page = "Checks", check = check,
        title = function()
            if not C.runs(check) then return check.key end
            return check.of == "Lineup" and T.Lineup.running.stage < T.Lineup.STAGES and "LineupNext" or "Stop"
        end,
        click = function() if not C.click(check.key) then say(T.Quiet.busy() and "Busy" or "SceneNot") end end })
end

local PAGES = { "People", "Checks", "Seen", "Journal" }

----- what there is to say about an NPC -----

local WHITE, GREY = { 0.95, 0.95, 0.95 }, { 0.65, 0.65, 0.65 }
local RED, ORANGE, YELLOW, GREEN, BLUE = { 1, 0.45, 0.35 }, { 1, 0.7, 0.3 }, { 1, 0.9, 0.4 }, { 0.5, 0.95, 0.5 }, { 0.5, 0.8, 1 }
local COLOURS = { fight = RED, flee = ORANGE, way = YELLOW, clear = BLUE, go = WHITE, hold = GREEN }

local function colour(npc) return npc.dead and GREY or COLOURS[npc.order.kind] or WHITE end

local function doing(npc) return npc.dead and text("Dead") or word("State", npc.state or "thinking") end

-- Where it is, as the player sees it on the screen: north is up and to the right there
local SIDES = { "Right", "DownRight", "Down", "DownLeft", "Left", "UpLeft", "Up", "UpRight" }

local function where(npc)
    local p, b = getSpecificPlayer(0), npc.body
    local dx, dy = b:getX() - p:getX(), b:getY() - p:getY()
    local gap = math.sqrt(dx * dx + dy * dy)
    if gap < 1.5 then return text("Beside") end
    local right, down = dx - dy, dx + dy
    local best, most
    for i, side in ipairs(SIDES) do
        local angle = (i - 1) * math.pi / 4
        local along = right * math.cos(angle) + down * math.sin(angle)
        if not most or along > most then best, most = side, along end
    end
    return text("Away", number(gap), text("Dir_" .. best))
end

-- What it is at, in words
local function task(npc)
    local o, b = npc.order, npc.body
    local later = o.after or o.before
    local more = later and later.kind ~= "hold" and " " .. text("Then", text("Task_" .. later.kind)) or ""
    if o.kind == "go" then return text("TaskGo", number(P.distance(b, o.x + 0.5, o.y + 0.5))) end
    if o.kind == "fight" then return text("TaskFight", o.name, number(P.distance(b, o.foe:getX(), o.foe:getY()))) .. more end
    if o.kind == "clear" and o.loot and o.stage == "rooms" and o.look then return text("TaskLoot", text("Manner_" .. o.manner), number(o.look.rooms), number(o.opens)) end
    if o.kind == "clear" then return o.stage == "rooms" and o.look and text("TaskRooms", number(o.look.rooms)) or text("TaskApproach") end
    if o.kind == "strip" then return o.dead.human and text("TaskStrip", o.dead.name) or text("TaskStripZombie") end
    if o.kind == "way" then return text("Will_" .. o.mode) end
    if o.kind == "hold" and o.backAt then return text("TaskWaits") .. more end
    return text("Task_" .. o.kind) .. more
end

local function weapons(npc)
    local b, all = npc.body, {}
    local held = b:getPrimaryHandItem()
    table.insert(all, held and text("Held", held:getDisplayName(), number(held:getCondition()), number(held:getConditionMax())) or text("HeldNone"))
    local gun = T.Guns.inHand(b) or T.Guns.carried(b)[1]
    if gun then table.insert(all, text("HasGun", gun:getDisplayName(), number(T.Guns.rounds(gun)), number(T.Guns.spare(b, gun)))) end
    return table.concat(all, ", ")
end

-- What it lacks, the worst first
local function needs(npc)
    local all = {}
    for kind, need in pairs(T.Loot.needs(npc)) do if need >= 0.5 then table.insert(all, { kind, need }) end end
    table.sort(all, function(a, b) return a[2] > b[2] end)
    for i, one in ipairs(all) do all[i] = text("Need_" .. one[1]) end
    return #all > 0 and table.concat(all, ", ") or text("Need_none")
end

local function zombies(npc)
    local t, near = npc.threat, nil
    if not t or #t.list == 0 then return npc.chasers > 0 and text("ZombiesUnseen", number(npc.chasers)) or text("ZombiesNone"), npc.chasers > 0 and YELLOW or GREY end
    for _, k in ipairs(t.list) do near = math.min(near or 1000, P.distance(npc.body, k.x, k.y)) end
    return text("Zombies", number(#t.list), number(near), string.format("%.1f", t.danger), string.format("%.1f", t.courage)), t.danger > t.courage and RED or ORANGE
end

-- The card of the chosen one: lines of { text, colour }
local function card(npc)
    local out = {}
    local function line(t, c) table.insert(out, { t, c or WHITE }) end
    if not npc then
        line(text("Nobody"), GREY)
        return out
    end
    local b, player = npc.body, getSpecificPlayer(0)
    line(npc.name .. (npc.past and ", " .. text("Past_" .. npc.past) or ""))
    line(text("LineNow", doing(npc)), colour(npc))
    if npc.dead then return out end
    line(text("LineTask", task(npc)))
    local here = b:getCurrentSquare()
    line(text("LineWhere", where(npc), text(here and here:getRoom() and "Inside" or "Outside"), number(math.floor(b:getZ()) + 1)))
    local health, bleeds = b:getBodyDamage():getOverallBodyHealth(), T.Wounds.bleeding(npc)
    line(text("LineHealth", number(health), number(bleeds)), (health < 50 or bleeds > 0) and RED or health < 85 and YELLOW or WHITE)
    line(text("LineWeapons", weapons(npc)))
    line(text("LineNeeds", needs(npc)))
    local z, c = zombies(npc)
    line(text("LineZombies", z), c)
    local stage, _, ago = T.Senses.describe(npc, player)
    line(ago and text("LineKnows", text("Knows_" .. stage), ago) or text(stage and "LineNotices" or "LineKnowsNot", stage), ago and WHITE or GREY)
    local what, why = T.Eyes.decision(npc)
    line(what and text("LineWill", what, why) or text(npc.told and "LineTold" or "LineNoWill"), what and WHITE or GREY)
    local known, all = T.Memory.of(npc, player), {}
    for _, key in ipairs({ "grudge", "beaten", "gun" }) do
        if known and known[key] then table.insert(all, text("Memory_" .. key)) end
    end
    line(text("LineMemory", #all > 0 and table.concat(all, ", ") or known and text("Memory_met") or text("Memory_none")), known and WHITE or GREY)
    return out
end

----- the window -----

-- Two lines each: who and how far away, and what they are doing
local function drawPerson(list, y, item)
    local npc = item.item
    if y + list:getYScroll() + item.height >= 0 and y + list:getYScroll() < list.height then
        if list.selected == item.index then list:drawSelection(0, y, list:getWidth(), item.height - 1) end
        list:drawRectBorder(0, y, list:getWidth(), item.height, 0.5, 0.4, 0.4, 0.4)
        local c, half = colour(npc), item.height / 2
        list:drawText(item.text, 8, y + 2, 1, 1, 1, 1, FONT)
        list:drawText(item.doing, 8, y + half, c[1], c[2], c[3], 1, FONT)
    end
    return y + item.height
end

function Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    self.people = ISScrollingListBox:new(PAD, 0, LIST_WIDTH, 100)
    self.log = ISScrollingListBox:new(PAD, 0, 100, 100)
    self.seen = ISScrollingListBox:new(PAD, 0, 100, 100)
    for _, list in ipairs({ self.people, self.log, self.seen }) do
        list:initialise()
        list:instantiate()
        list:setFont(FONT, 2)
        list.drawBorder = true
        self:addChild(list)
    end
    self.people.itemheight = self.line * 2 + 6
    self.people.doDrawItem = drawPerson
    self.people:setOnMouseDownFunction(self, function(target, npc) target.chosen = npc; target.shownSerial = -1 end)
    self.tabs, self.buttons = {}, {}
    local function button(title, f)
        local b = ISButton:new(0, 0, self:widthOf(title), self.line + ROW, title, self, f)
        b:initialise()
        b:instantiate()
        self:addChild(b)
        return b
    end
    for _, page in ipairs(PAGES) do
        local b = button(text("Page_" .. page), Window.onTab)
        b.page = page
        table.insert(self.tabs, b)
    end
    self.before = 0         -- the widest of what stands before a row
    for _, def in ipairs(BUTTONS) do
        local b = button(text(def.key), Window.onButton)
        b.def, b.tooltip = def, getTextOrNull("IGUI_TWR_Tip_" .. def.key)
        if def.row then self.before = math.max(self.before, getTextManager():MeasureStringX(FONT, text("Row_" .. def.row)) + PAD) end
        table.insert(self.buttons, b)
    end
    self:arrange()
end

function Window:widthOf(title) return getTextManager():MeasureStringX(FONT, title) + 20 end

-- The buttons of a page in their rows, from y downwards; where the next thing goes
function Window:rows(y, only)
    local x, row = PAD, nil
    for _, b in ipairs(self.buttons) do
        local def = b.def
        if def.page == self.page and def.row and (only and def.row == only or not only and def.row ~= "Create") then
            if def.row ~= row then
                if row then y = y + b.height + 4 end
                row, x = def.row, PAD + self.before
                table.insert(self.headings, { text("Row_" .. row), y + ROW / 2 })
            elseif x + b.width > self.width - PAD then
                x, y = PAD + self.before, y + b.height + 4
            end
            b:setX(x)
            b:setY(y)
            x = x + b.width + 4
        end
    end
    return row and y + self.line + ROW + 4 or y
end

local function place(list, x, y, width, height)
    list:setX(x)
    list:setY(y)
    list:setWidth(width)
    list:setHeight(math.max(20, height))
    if list.vscroll then
        list.vscroll:setX(list.width - list.vscroll.width)
        list.vscroll:setHeight(list.height)
    end
end

function Window:arrange()
    self.arrangedWidth, self.arrangedHeight = self.width, self.height
    self.headings = {}
    local high, wide = self.line + ROW, self.width - PAD * 2
    local x, y = PAD, self:titleBarHeight() + 4
    for _, b in ipairs(self.tabs) do
        b:setX(x)
        b:setY(y)
        x = x + b.width + 2
        local on = b.page == self.page
        b.backgroundColor = { r = on and 0.35 or 0, g = on and 0.3 or 0, b = on and 0.15 or 0, a = 1 }
    end
    self.top = y + high + PAD
    -- On all pages, at the bottom
    self.barY = self.height - self:resizeWidgetHeight() - high - 4
    self.statusY = self.barY - self.line - 6
    x = PAD
    for _, b in ipairs(self.buttons) do
        b:setVisible(not b.def.page or b.def.page == self.page)
        if not b.def.page then
            b:setX(x)
            b:setY(self.barY)
            x = x + b.width + 4
        end
    end
    local bottom = self.statusY - PAD
    self.people:setVisible(self.page == "People")
    self.seen:setVisible(self.page == "Seen")
    self.log:setVisible(self.page == "Journal")
    if self.page == "People" then
        y = self:rows(self.top, "Create")
        -- The rows of orders at the bottom; how high they are shows only when they are there
        self.cardY = y + 4
        local first = #self.headings
        local height = self:rows(0) - 0
        for i = #self.headings, first + 1, -1 do table.remove(self.headings, i) end
        self.cardHeight = math.max(self.line * 4, bottom - height - self.cardY)
        self:rows(self.cardY + self.cardHeight + PAD)
        place(self.people, PAD, self.cardY, LIST_WIDTH, self.cardHeight)
    elseif self.page == "Checks" then
        self.checkWidth = 0
        for _, b in ipairs(self.buttons) do if b.def.check then self.checkWidth = math.max(self.checkWidth, b.width) end end
        y = self.top
        local alone
        for _, b in ipairs(self.buttons) do
            local check = b.def.check
            if check then
                if check.key and check.alone ~= alone then
                    alone = check.alone
                    table.insert(self.headings, { text(alone and "ChecksAlone" or "ChecksWatch"), y + 4 })
                    y = y + self.line + 8
                end
                b:setX(PAD)
                b:setY(y)
                b:setWidth(self.checkWidth)
                y = y + high + 3
            end
        end
        self.lowest = y
    elseif self.page == "Seen" then
        place(self.seen, PAD, self.top + self.line + 6, wide, bottom - self.top - self.line - 6)
    else
        y = self:rows(self.top)
        place(self.log, PAD, y, wide, bottom - y)
    end
end

function Window:onTab(button)
    self.page, self.picking = button.page, nil
    self.shownSerial, self.shownSeen = -1, -1
    self:arrange()
    self.nextRefresh = 0
end

function Window:onButton(button)
    local def = button.def
    if def.npc and not self.chosen then return end
    self.picking = def.pick and def or nil
    if def.click then def.click(self) end
    self.nextRefresh = 0
end

function Window:refresh()
    local alive = {}
    for _, npc in ipairs(T.people) do alive[npc] = true end
    if not alive[self.chosen] then
        self.chosen = T.people[1]
        self.shownSerial = -1
    end
    for _, button in ipairs(self.buttons) do
        local def = button.def
        -- While something is tried out only its own button does anything
        local free = not def.check or def.key == "All" or C.runs(def.check) or not C.queue and not T.Quiet.busy()
        button:setEnable((not def.npc or self.chosen ~= nil and not self.chosen.dead) and free)
        local title = def.title and def.title(self) or def.key
        if title ~= button.shown then
            button.shown = title
            button:setTitle(text(title))
            button:setWidth(self:widthOf(text(title)))
        end
    end
    self:arrange()
    if self.page == "People" then
        self.people:clear()
        for i, npc in ipairs(T.people) do
            local item = self.people:addItem(npc.name .. ", " .. where(npc), npc)
            item.doing = doing(npc)
            if npc == self.chosen then self.people.selected = i end
        end
        self.card = card(self.chosen)
    elseif self.page == "Seen" then
        self:showSeen()
    elseif self.page == "Journal" and not self.log:isMouseOver() then      -- it stands still to be read
        self:showJournal()
    end
end

-- What nobody has seen yet comes first
function Window:showSeen()
    if self.shownSeen == S.serial then return end
    self.shownSeen = S.serial
    local list = self.seen
    list:clear()
    for _, known in ipairs({ false, true }) do
        for _, item in ipairs(S.ITEMS) do
            if S.known(item) == known then
                local s, what = S.seen[item.key], text("Seen_" .. item.key)
                list:addItem(s and text("SeenTimes", what, number(s.times), s.version) or text(known and "SeenOld" or "SeenNot", what), item)
                local c = known and GREY or YELLOW
                list:setItemTextColorRGBA(#list.items, c[1], c[2], c[3], 1)
            end
        end
    end
end

-- Only what is new goes into the list; all of it again when something else is to be shown, or when it gets too long
function Window:showJournal()
    if self.shownSerial == J.serial then return end
    local list, name = self.log, self.onlyChosen and self.chosen and self.chosen.name
    if self.shownSerial < 0 or self.shownSerial > J.serial or #list.items > J.RECENT * 2 then
        list:clear()
        self.shownSerial = -1
    end
    for _, entry in ipairs(J.recent) do
        if entry.serial > self.shownSerial and (self.showDetails or entry.mark ~= " ") and (not name or entry.who == name) then
            local at = entry.at
            local line = string.format("%02d:%02d  %s%s%s", at.hour, at.minute, entry.who and entry.who .. ": " or "", entry.text,
                entry.times > 1 and "  (x" .. entry.times .. ")" or "")
            local last = list.items[#list.items]
            if last and last.item == entry then
                last.text, last.tooltip = line, J.line(entry)       -- the same once more
            else
                list:addItem(line, entry, J.line(entry))
                local c = entry.problem and RED or entry.odd and YELLOW or entry.matters and WHITE or GREY
                list:setItemTextColorRGBA(#list.items, c[1], c[2], c[3], 1)
            end
        end
    end
    self.shownSerial = J.serial
    if #list.items > 0 then
        list.selected = #list.items
        list:ensureVisible(#list.items)
    end
end

function Window:prerender()
    ISCollapsableWindow.prerender(self)
    if self.isCollapsed then return end
    local now = getTimestampMs()
    if now >= self.nextRefresh or self.width ~= self.arrangedWidth or self.height ~= self.arrangedHeight then
        self.nextRefresh = now + REFRESH_MS
        self:refresh()
    end
end

function Window:write(t, x, y, c) self:drawText(t, x, y, c[1], c[2], c[3], 1, FONT) end

-- Next to each button: what is going on, what came of it, or what it is about
function Window:renderChecks()
    local x = PAD * 2 + self.checkWidth
    for _, b in ipairs(self.buttons) do
        local check = b.def.check
        if check then
            local result, t, c = check.key and C.results[check.key], text("About_" .. b.def.key), GREY
            if check.key and C.runs(check) then
                t, c = check.of == "SelfTest" and text("RunsStep", number(T.SelfTest.running.step)) or text("Runs"), BLUE
            elseif b.def.key == "All" and C.queue then
                t, c = text("AllLeft", number(#C.queue.left)), BLUE
            elseif result then
                local verdict = result.verdict or "stopped"
                t = text("Verdict_" .. verdict) .. (result.brief and ". " .. result.brief or "")
                c = verdict == "ok" and GREEN or verdict == "look" and ORANGE or GREY
            end
            self:write(t, x, b.y + ROW / 2, c)
        end
    end
end

function Window:render()
    ISCollapsableWindow.render(self)
    if self.isCollapsed then return end
    for _, heading in ipairs(self.headings) do self:write(heading[1], PAD, heading[2], GREY) end
    if self.page == "People" then
        local x = PAD * 2 + LIST_WIDTH
        self:setStencilRect(x, self.cardY, self.width - x - PAD, self.cardHeight)
        for i, line in ipairs(self.card or {}) do self:write(line[1], x, self.cardY + (i - 1) * (self.line + 2), line[2]) end
        self:clearStencilRect()
    elseif self.page == "Checks" then
        self:renderChecks()
    elseif self.page == "Seen" then
        local n, all = S.count()
        self:write(text("SeenCount", number(n), number(all)), PAD, self.top, WHITE)
    end
    if self.picking then return self:write(text("PickHint", text(self.picking.key)), PAD, self.statusY, YELLOW) end
    local waiting = T.Save.status()
    self:write(text("Status", number(#T.people), number(waiting), number(getCell():getZombieList():size()), number(J.problems), number(J.odd), J.file or "-"),
        PAD, self.statusY, J.problems > 0 and RED or J.odd > 0 and YELLOW or WHITE)
end

function Window:close()
    self.picking = nil
    self:setVisible(false)
    self:removeFromUIManager()
end

function Window:new(x, y, width, height)
    local o = ISCollapsableWindow.new(self, x, y, width, height)
    o.line = getTextManager():getFontHeight(FONT)
    o.page, o.labels, o.headings = "People", true, {}
    -- As high as the longest page needs: that of the checks
    o.minimumWidth = 720
    o.minimumHeight = (#C.LIST + 1) * (o.line + ROW + 3) + (o.line + 8) * 2 + (o.line + ROW) * 2 + o.line + 70
    o.width, o.height = math.max(width, o.minimumWidth), math.max(height, o.minimumHeight)
    o.nextRefresh, o.shownSerial, o.shownSeen = 0, -1, -1
    o:setTitle(text("Menu") .. " " .. tostring(RemainNative.version()))
    return o
end

function T.togglePanel()
    local problem = T.problem()
    if problem then
        getSpecificPlayer(0):Say(text("Menu") .. ": " .. getText(problem))
        return
    end
    local w = T.panel
    if w and w:getIsVisible() then
        w:close()
        return
    end
    if not w then
        w = Window:new(60, 60, 860, 600)
        w:initialise()
        T.panel = w
    end
    w:addToUIManager()
    w:setVisible(true)
end

-- The one clicked on in the world: for the context menu
function T.choose(npc)
    if not (T.panel and T.panel:getIsVisible()) then T.togglePanel() end
    if T.panel then T.panel.chosen, T.panel.shownSerial, T.panel.nextRefresh = npc, -1, 0 end
end

----- picking a square with the mouse -----

local function squareUnderMouse()
    local z = math.floor(getSpecificPlayer(0):getZ())
    local x, y = ISCoordConversion.ToWorld(getMouseXScaled(), getMouseYScaled(), z)
    return getCell():getGridSquare(math.floor(x), math.floor(y), z)
end

local function highlight(square, r, g, b)
    if not square then return end
    local x, y = square:getX(), square:getY()
    addAreaHighlightForPlayer(0, x, y, x + 1, y + 1, square:getZ(), r, g, b, 0.6)
end

local function open()
    local w = T.panel
    return w and w:getIsVisible() and getSpecificPlayer(0) and w or nil
end

Events.OnMouseDown.Add(function()
    local w = open()
    if not w or not w.picking or w:isMouseOver() then return end
    local square = squareUnderMouse()
    if square then w.picking.pick(w, square) end
    if not isKeyDown(Keyboard.KEY_LSHIFT) then w.picking = nil end
end)

Events.OnRightMouseDown.Add(function()
    local w = open()
    if w then w.picking = nil end
end)

-- On the ground: where a click would land, where the chosen one is going and which window it is after
Events.OnTick.Add(function()
    local w = open()
    if not w then return end
    if w.picking and not w:isMouseOver() then highlight(squareUnderMouse(), 1, 0.8, 0.3) end
    local npc = w.chosen
    if not npc or npc.dead then return end
    highlight(npc.body:getCurrentSquare(), 0.3, 1, 0.3)
    if npc.order.kind == "go" or (npc.order.kind == "flee" or npc.order.kind == "way" or npc.order.kind == "clear") and npc.order.x then
        highlight(getCell():getGridSquare(npc.order.x, npc.order.y, npc.order.z), 0.3, 0.6, 1)
    end
    T.Senses.show(npc)
    if npc.entry then highlight(npc.entry.near, 1, 1, 0.3) end
end)

-- Above their heads, as long as the window is open, be it only its title: who it is and what it is doing. Through walls too
local HEAD = 0.95           -- so high above its feet, in floors

local function write(line, x, y, c)
    local m = getTextManager()
    m:DrawStringCentre(FONT, x + 1, y + 1, line, 0, 0, 0, 1)
    m:DrawStringCentre(FONT, x, y, line, c[1], c[2], c[3], 1)
end

local function labels()
    local w = open()
    if not w or not w.labels or not T.running then return end
    for _, npc in ipairs(T.people) do
        local b = npc.body
        if not npc.dead and RemainNative.isBody(b) then
            local x, y = isoToScreenX(0, b:getX(), b:getY(), b:getZ() + HEAD), isoToScreenY(0, b:getX(), b:getY(), b:getZ() + HEAD)
            write(npc == w.chosen and "> " .. npc.name .. " <" or npc.name, x, y - w.line * 2, npc == w.chosen and GREEN or WHITE)
            write(doing(npc), x, y - w.line, colour(npc))
        end
    end
end

Events.OnPreUIDraw.Add(labels)

----- the key -----

if getDebug() then
    table.insert(keyBinding, { value = "[ThoseWhoRemain]" })
    table.insert(keyBinding, { value = BINDING, key = Keyboard.KEY_K })
    Events.OnKeyPressed.Add(function(key)
        if getCore():isKey(BINDING, key) and getSpecificPlayer(0) then T.togglePanel() end
    end)
end

Events.OnGameStart.Add(function() T.panel = nil end)
