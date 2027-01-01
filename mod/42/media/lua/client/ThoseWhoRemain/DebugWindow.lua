-- The debug window (key K, only with -debug): who is around, what they do and why, orders, the end of the journal.

require "ISUI/ISCollapsableWindow"
require "ISUI/ISButton"
require "ISUI/ISScrollingListBox"
require "ThoseWhoRemain/People"
require "ThoseWhoRemain/Bench"
require "ThoseWhoRemain/Lineup"
require "ThoseWhoRemain/Sweep"

local T = ThoseWhoRemain
local P, J = T.People, T.Journal

local FONT = UIFont.Small
local PAD = 8
local REFRESH_MS = 200
local LIST_WIDTH = 210
local BINDING = "ThoseWhoRemain_Panel"

ThoseWhoRemainWindow = ISCollapsableWindow:derive("ThoseWhoRemainWindow")
local Window = ThoseWhoRemainWindow

local function text(key, ...)
    return getText("IGUI_TWR_" .. key, ...)
end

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
    if T.SelfTest.running or T.Scene.running or T.Eyes.running or T.Lineup.running or T.Sweep.running then return say("Busy") end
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

local BUTTONS = {
    { key = "Spawn", pick = function(w, square) w.chosen = T.spawnNpc(square) or w.chosen end },
    { key = "SpawnZombie", pick = function(_, square) T.spawnZombie(square) end },
    { key = "SpawnSprinter", pick = function(_, square) T.spawnZombie(square, true) end },
    { key = "SpawnPack", pick = function(_, square) T.spawnPack(square) end },
    { key = "Walk", npc = true, pick = send("walk") },
    { key = "Run", npc = true, pick = send("run") },
    { key = "Sprint", npc = true, pick = send("sprint") },
    { key = "Come", npc = true, click = function(w) w.chosen.told = true P.go(w.chosen, getSpecificPlayer(0):getCurrentSquare()) end },
    { key = "FightMe", npc = true, click = function(w) w.chosen.told = true P.fight(w.chosen, getSpecificPlayer(0), "told to") end },
    { key = "Fight", npc = true, pick = function(w, square)
        local foe = characterAt(square, w.chosen.body)
        if foe then w.chosen.told = true P.fight(w.chosen, foe, "told to") else say("NobodyThere") end
    end },
    { key = "Hold", npc = true, click = function(w) w.chosen.told = true P.hold(w.chosen) end },
    { key = "Clear", npc = true, pick = function(w, square)
        w.chosen.told = true
        local ok, why = T.Clear.begin(w.chosen, square, "told to")
        if not ok then say(why == "big" and "ClearBig" or "ClearNone") end
    end },
    { key = "Free", npc = true, click = function(w) w.chosen.told, w.chosen.will = nil, nil P.hold(w.chosen) end },
    { key = "Wear", npc = true, click = function(w) T.wear(w.chosen) end },
    { key = "Gun", npc = true, click = function(w) T.arm(w.chosen) end },
    { key = "Remove", npc = true, click = function(w) P.remove(w.chosen, "by the player") end },
    { key = "Test", click = function() if T.SelfTest.running then T.SelfTest.stop() else T.SelfTest.start() end end },
    { key = "Scene", click = function() if T.Scene.running then T.Scene.stop() elseif not T.Scene.start() then say("SceneNot") end end },
    { key = "Sweep", click = function() if T.Sweep.running then T.Sweep.stop() elseif not T.Sweep.start() then say("SceneNot") end end },
    { key = "Eyes", click = function() if T.Eyes.running then T.Eyes.stop() elseif not T.Eyes.start() then say("SceneNot") end end },
    { key = "Meeting", click = function() if T.Eyes.running then T.Eyes.stop() elseif not T.Eyes.start(true) then say("SceneNot") end end },
    { key = "Hurt", click = function() if T.Eyes.running then T.Eyes.stop() elseif not T.Eyes.start("wounded") then say("SceneNot") end end },
    { key = "Lineup", click = function() if not T.Lineup.click() then say("Busy") end end },
    { key = "Bench", click = function() if T.Bench.running then T.Bench.stop() else T.Bench.start() end end },
    { key = "Details", click = function(w) w.showDetails = not w.showDetails; w.shownSerial = -1 end },
    { key = "Report", click = function() T.report(); say("Reported") end },
    { key = "Mark", click = function() T.mark(); say("Marked") end },
}

----- the window -----

function Window:createChildren()
    ISCollapsableWindow.createChildren(self)
    self.people = ISScrollingListBox:new(PAD, 0, LIST_WIDTH, 100)
    self.log = ISScrollingListBox:new(PAD, 0, 100, 100)
    for _, list in ipairs({ self.people, self.log }) do
        list:initialise()
        list:instantiate()
        list:setFont(FONT, 2)
        list.drawBorder = true
        self:addChild(list)
    end
    self.people:setOnMouseDownFunction(self, function(target, npc) target.chosen = npc; target.shownSerial = -1 end)
    self.buttons = {}
    for _, def in ipairs(BUTTONS) do
        local title = text(def.key)
        local width = getTextManager():MeasureStringX(FONT, title) + 20
        local button = ISButton:new(0, 0, width, self.line + 8, title, self, Window.onButton)
        button.def = def
        button:initialise()
        button:instantiate()
        self:addChild(button)
        table.insert(self.buttons, button)
    end
    self:arrange()
end

function Window:arrange()
    self.arrangedWidth, self.arrangedHeight = self.width, self.height
    local x, y = PAD, self:titleBarHeight() + PAD
    for _, button in ipairs(self.buttons) do
        if x + button.width > self.width - PAD and x > PAD then
            x, y = PAD, y + button.height + 4
        end
        button:setX(x)
        button:setY(y)
        x = x + button.width + 4
    end
    self.hintY = y + self.line + 8 + 4
    self.top = self.hintY + self.line + 4
    self.middle = self.line * 13
    self.people:setY(self.top)
    self.people:setHeight(self.middle)
    local logY = self.top + self.middle + PAD
    self.log:setY(logY)
    self.log:setWidth(self.width - PAD * 2)
    self.log:setHeight(math.max(self.line * 2, self.height - logY - self:resizeWidgetHeight() - PAD))
    for _, list in ipairs({ self.people, self.log }) do
        if list.vscroll then
            list.vscroll:setX(list.width - list.vscroll.width)
            list.vscroll:setHeight(list.height)
        end
    end
end

function Window:onButton(button)
    local def = button.def
    if def.npc and not self.chosen then return end
    self.picking = def.pick and def or nil
    if def.click then def.click(self) end
end

function Window:refresh()
    local alive = {}
    for _, npc in ipairs(T.people) do alive[npc] = true end
    if not alive[self.chosen] then
        self.chosen = T.people[1]
        self.shownSerial = -1
    end
    self.people:clear()
    for i, npc in ipairs(T.people) do
        self.people:addItem(npc.name .. (npc.dead and " +" or "") .. ": " .. tostring(npc.state), npc)
        if npc == self.chosen then self.people.selected = i end
    end
    for _, button in ipairs(self.buttons) do
        button:setEnable(not button.def.npc or self.chosen ~= nil)
        local key = button.def.key
        local other = key == "Test" and T.SelfTest.running and "TestStop" or key == "Scene" and T.Scene.running and "SceneStop" or key == "Sweep" and T.Sweep.running and "SceneStop" or (key == "Eyes" or key == "Meeting") and T.Eyes.running and "SceneStop" or key == "Bench" and T.Bench.running and "BenchStop"
            or key == "Lineup" and T.Lineup.running and (T.Lineup.running.stage < T.Lineup.STAGES and "LineupNext" or "LineupStop")
            or key == "Details" and not self.showDetails and "DetailsOff" or key
        if other ~= button.shown then
            button.shown = other
            button:setTitle(text(other))
            button:setWidth(getTextManager():MeasureStringX(FONT, button.title) + 20)
        end
    end
    self:arrange()
    -- While the mouse is over the journal it stands still, to be read
    if not self.log:isMouseOver() then self:showJournal() end
end

local PROBLEM, MATTERS, DETAIL = { 1, 0.5, 0.3 }, { 1, 1, 1 }, { 0.6, 0.6, 0.6 }

-- Only what is new goes into the list; all of it again when something else is to be shown, or when it gets too long
function Window:showJournal()
    if self.shownSerial == J.serial then return end
    local list = self.log
    if self.shownSerial < 0 or self.shownSerial > J.serial or #list.items > J.RECENT * 2 then
        list:clear()
        self.shownSerial = -1
    end
    for _, entry in ipairs(J.recent) do
        if entry.serial > self.shownSerial and (self.showDetails or entry.mark ~= " ") then
            local at = entry.at
            local line = string.format("%02d:%02d  %s%s%s", at.hour, at.minute, entry.who and entry.who .. ": " or "", entry.text,
                entry.times > 1 and "  (x" .. entry.times .. ")" or "")
            local last = list.items[#list.items]
            if last and last.item == entry then
                last.text, last.tooltip = line, J.line(entry)       -- the same once more
            else
                list:addItem(line, entry, J.line(entry))
                local c = entry.problem and PROBLEM or entry.matters and MATTERS or DETAIL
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

-- The chosen one, and how things stand
local function describe(npc)
    local out = {}
    if npc then
        local b, o = npc.body, npc.order
        table.insert(out, text("LineName", npc.name .. (npc.dead and " +" or ""), tostring(npc.outfit or "-")))
        table.insert(out, text("LineState", tostring(npc.state), o.kind == "go" and string.format("%d,%d,%d", o.x, o.y, o.z)
            or o.kind == "fight" and o.kind .. ", " .. o.name or o.kind == "clear" and o.kind .. ", " .. T.Clear.describe(o) or o.kind, npc.pace))
        table.insert(out, text("LineBody", string.format("%.1f, %.1f, %d", b:getX(), b:getY(), math.floor(b:getZ())),
            tostring(b:getCurrentActionContextStateName()), string.format("%.0f", b:getBodyDamage():getOverallBodyHealth())))
        local stage, place, ago = T.Senses.describe(npc, getSpecificPlayer(0))
        table.insert(out, place and text("LineKnows", text("Knows_" .. stage), place, ago) or text("LineKnowsNot", stage or "0 %"))
        local what, why = T.Eyes.decision(npc)
        table.insert(out, what and text("LineWill", what, why) or text(npc.told and "LineTold" or "LineNoWill"))
        local known = T.Memory.of(npc, getSpecificPlayer(0))
        local all = {}
        for _, key in ipairs({ "grudge", "beaten", "gun" }) do
            if known and known[key] then table.insert(all, text("Memory_" .. key)) end
        end
        table.insert(out, text("LineMemory", #all > 0 and table.concat(all, ", ") or known and text("Memory_met") or text("Memory_none")))
        table.insert(out, text("LineZombies", string.format("%d", npc.chasers)))
        local near = RemainNative.threats(b, P.LOOK_TILES)
        for part in near:gmatch("[^;]+") do table.insert(out, "  " .. part:gsub("^%s+", "")) end
    end
    local waiting, ago = T.Save.status()
    table.insert(out, text("LineSaved", string.format("%d", waiting), ago and string.format("%d", ago) or "-"))
    local test = T.SelfTest.running and string.format("%d", T.SelfTest.running.step) or T.SelfTest.last or "-"
    table.insert(out, text("LineTest", test, string.format("%d", J.problems)))
    return out
end

function Window:prerender()
    ISCollapsableWindow.prerender(self)
    if self.isCollapsed then return end
    local now = getTimestampMs()
    if now >= self.nextRefresh or self.width ~= self.arrangedWidth or self.height ~= self.arrangedHeight then
        self.nextRefresh = now + REFRESH_MS
        self:refresh()
        self.lines = describe(self.chosen)
    end
end

function Window:render()
    ISCollapsableWindow.render(self)
    if self.isCollapsed then return end
    local hint = self.picking and text("PickHint", text(self.picking.key))
        or text("Status", string.format("%d", #T.people), string.format("%d", J.problems), J.file and (J.FOLDER .. J.file) or "-")
    self:drawText(hint, PAD, self.hintY, 1, self.picking and 0.8 or 1, self.picking and 0.3 or 1, 1, FONT)
    local x, y = PAD * 2 + LIST_WIDTH, self.top
    self:setStencilRect(x, y, self.width - x - PAD, self.middle)
    for i, line in ipairs(self.lines or {}) do
        self:drawText(line, x, y + (i - 1) * self.line, 0.9, 0.9, 0.9, 1, FONT)
    end
    self:clearStencilRect()
end

function Window:close()
    self.picking = nil
    self:setVisible(false)
    self:removeFromUIManager()
end

function Window:new(x, y, width, height)
    local o = ISCollapsableWindow.new(self, x, y, width, height)
    o.line = getTextManager():getFontHeight(FONT)
    o.minimumWidth, o.minimumHeight = 480, 360
    o.nextRefresh, o.shownSerial, o.showDetails = 0, -1, true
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
        w = Window:new(60, 120, 760, 560)
        w:initialise()
        T.panel = w
    end
    w:addToUIManager()
    w:setVisible(true)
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

----- the key -----

if getDebug() then
    table.insert(keyBinding, { value = "[ThoseWhoRemain]" })
    table.insert(keyBinding, { value = BINDING, key = Keyboard.KEY_K })
    Events.OnKeyPressed.Add(function(key)
        if getCore():isKey(BINDING, key) and getSpecificPlayer(0) then T.togglePanel() end
    end)
end

Events.OnGameStart.Add(function() T.panel = nil end)
