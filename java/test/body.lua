-- What the hands and feet must do, in the fake world of world.lua.
local T = ThoseWhoRemain
local P, J = T.People, T.Journal
local tests = 0
local function check(good, what)
    tests = tests + 1
    if not good then J.flush() end
    assert(good, what)
end
local function journal(words)
    J.flush()
    return files[J.file]:find(words, 1, true) ~= nil
end
local function restart()
    fire("OnSave") fire("OnMainMenuEnter") current, live = {}, {} fire("OnGameStart") tick(2)
end

fire("OnGameStart")
check(T.running and J.file == "journal_1.txt", "starts")
check(journal("no NPCs in this save"), "an empty save")

-- Appears, dressed and armed with something that is no gun
local npc = P.spawn(square(3, 3, 0))
check(npc and npc.body.hand and npc.body.hand.class == "HandWeapon" and not npc.body.hand:isRanged(), "armed")
check(npc.body:getWornItems():size() == 1, "dressed")
for _ = 1, 30 do check(T.Look.pickWeapon("Survivalist02_Late"):getType() ~= "Pistol", "no gun, no bedroll") end

-- Walks, and runs faster
P.go(npc, square(13, 3, 0), "walk")
local from = now
check(until_(function() return npc.order.kind == "hold" end, 2000) and not npc.order.gaveUp, "walks there")
local walked = now - from
P.go(npc, square(3, 3, 0), "run")
from = now
check(until_(function() return npc.order.kind == "hold" end, 2000) and now - from < walked * 0.7, "runs back")

-- A goal under furniture: next to it. Nowhere to stand: refused
square(6, 6, 0).taken = true
check(P.go(npc, square(6, 6, 0)) and (npc.order.x ~= 6 or npc.order.y ~= 6), "next to it")
P.hold(npc)

-- A pause is no walking on the spot
P.go(npc, square(20, 3, 0), "walk")
tick(20)
gameSpeed = 0 tick(1000) gameSpeed = 1
check(J.problems == 0, "a pause is no problem")
check(until_(function() return npc.order.kind == "hold" end, 3000), "goes on after it")

-- Held up: tries to go round, then gives up and says so
P.go(npc, square(30, 3, 0), "walk")
tick(5)
fenced = true
check(until_(function() return npc.order.gaveUp end, 4000) and journal("round it, by way of"), "gives up at a fence")
fenced = false

-- Into the house: only the window leads there. It opens
player.x, player.y = 100, 10
npc.body.x, npc.body.y = 90.5, 12.5
P.go(npc, square(105, 10, 0), "run")
check(until_(function() return npc.order.kind == "hold" end, 9000) and not npc.order.gaveUp and npc.body.x > 104, "in through the window")
check(window.open and not window.smashed, "opened, not broken")
P.go(npc, square(95, 10, 0), "run")
check(until_(function() return npc.order.kind == "hold" end, 9000) and npc.body.x < 100, "and out again")
-- Bitten at the window: it waits, and that is no failure
window.open = false
P.go(npc, square(105, 10, 0), "run")
check(until_(function() return npc.entry and npc.entry.pullAt end, 9000), "at the window")
npc.body.state = "hitreaction-bite" tick(300)
check(npc.entry and npc.entry.hit and npc.entry.work == 0 and journal("I am being hit"), "waits while it is hit")
npc.body.state = nil
check(until_(function() return npc.order.kind == "hold" end, 9000) and npc.body.x > 104 and not window.smashed, "then goes on")
P.go(npc, square(95, 10, 0), "run")
check(until_(function() return npc.order.kind == "hold" end, 9000) and npc.body.x < 100, "out once more")
-- A stuck one is broken and cleared
window.open, jammed = false, true
P.go(npc, square(105, 10, 0), "run")
check(until_(function() return npc.order.kind == "hold" end, 9000) and window.smashed and npc.body.x > 104, "breaks a stuck window")
check(J.problems == 0, "no problems so far: " .. J.problems)

-- Sleep, quit, load: the same one, once, and it goes on with its order
npc.body.x, npc.body.y = 95, 12
P.go(npc, square(80, 12, 0), "run")
tick(5)
restart()
check(#T.people == 1 and T.people[1] ~= npc and T.people[1].id == npc.id and T.people[1].name == npc.name, "back from the save, once")
npc = T.people[1]
check(npc.pace == "run" and npc.order.kind == "go" and npc.order.x == 80, "remembers its order")
check(until_(function() return npc.order.kind == "hold" end, 3000) and npc.body.x < 81, "and carries it out")
check(J.problems == 0 and journal("is back at"), "the same as before")

-- Far away: waits in the save, is written there, comes back when the player does
player.x = 1000
tick(100)
check(#T.people == 0 and #T.Save.stored == 1 and RemainNative.count() == 0, "waits while the player is far")
restart()
check(#T.people == 0 and #T.Save.stored == 1, "waits across a load too")
player.x = 100
tick(200)
check(#T.people == 1 and #T.Save.stored == 0 and RemainNative.count() == 1, "back when the player is")

-- A twin in the file is not let in
fire("OnSave")
table.insert(T.Save.stored, disk[1])
tick(200)
check(#T.people == 1 and RemainNative.count() == 1 and journal("PROBLEM a twin"), "no twins")

-- One that cannot be read stays in the file, and comes back when it can
ruined = true
restart()
tick(200)
check(#T.people == 0 and #T.Save.stored == 1 and journal("cannot come back"), "kept")
ruined = nil
restart()
tick(200)
check(#T.people == 1, "comes back later")

-- The game takes the body away: comes back, but not for ever
for _ = 1, P.MAX_LOSSES do
    live[T.people[1].body] = nil
    tick(200)
end
check(#T.people == 0 and #T.Save.stored == 1, "three times are enough")
T.Save.stored = {}

-- Dies: a corpse now, and not in the save
npc = P.spawn(square(97, 5, 0))
tick(20)
npc.body.health = 0
tick(20)
check(npc.dead and journal("died."), "dies")
live[npc.body] = nil
tick(20)
fire("OnSave")
check(#T.people == 0 and #disk == 0, "the dead are not saved")

-- An error in one NPC does not go on for ever nor stop the others
local good, bad = P.spawn(square(97, 5, 0)), P.spawn(square(97, 7, 0))
bad.body.getBodyDamage = nil
bad.lastRecord = { x = 1, y = 1, z = 0, outline = "as before", body = {} }
RemainNative.pack = (function(pack) return function(b) if b == bad.body then return nil end return pack(b) end end)(RemainNative.pack)
tick(200)
check(#T.people == 1 and T.people[1] == good and #T.Save.stored == 1 and T.Save.stored[1].broken, "a broken one is put away")
T.Save.stored = {}
P.remove(good, "test")

-- The self-test: all is well, and nothing of it stays or is written
player.x, player.y = 0.5, 0.5
local before = J.problems
check(T.SelfTest.start() and not T.SelfTest.start() and not T.Bench.start(), "one at a time")
tick(50)
fire("OnSave")
check(#disk == 0, "a test body is not saved")
check(until_(function() return not T.SelfTest.running end, 9000), "ends")
J.flush()
check(T.SelfTest.last:find("9 ok, 0 failed, 0 skipped") and J.problems == before, "self-test: " .. T.SelfTest.last)
check(RemainNative.count() == 0 and #T.people == 0 and #zombies == 0 and #T.Save.stored == 0, "cleans up")
-- ... and it finds what is wrong
local function broken(what)
    T.SelfTest.start()
    check(until_(function() return not T.SelfTest.running end, 9000), "ends: " .. what)
    check(journal(what), "finds: " .. what .. " " .. T.SelfTest.last)
    check(RemainNative.count() == 0 and #T.people == 0 and #zombies == 0 and #T.Save.stored == 0, "cleans up after: " .. what)
end
lame = true broken("no faster than walking") lame = nil
silent = "render" broken("silent: render") silent = nil
leaks = 3 broken("leaks 3") leaks = 0
forgetful = true broken("PROBLEM test: out of the world and back, the same") forgetful = nil
ruined = true broken("unpack failed") ruined = nil
fenced = true broken("gave up, the reason") fenced = nil
blind = true broken("test skipped: a zombie notices it. not within 25 s") blind = nil
clinging = true broken("PROBLEM test: zombies let go of one who is gone. 1 still want it") clinging = nil
blind, asleep = true, true broken("asleep by the will of another mod") blind, asleep = nil, nil

-- The measurement
npc = P.spawn(square(3, 3, 0))
check(not T.Bench.start(), "no measuring with NPCs about")
P.remove(npc, "test")
check(T.Bench.start(), "measures")
check(until_(function() return RemainNative.count() == 10 end, 9000), "ten bodies")
check(until_(function() return not T.Bench.running end, 9000) and begun == 7 and journal("MEASURED 10 bodies"), "seven stages")
check(RemainNative.count() == 0 and #T.people == 0, "cleans up too")
check(collected and journal("memory: 0 of 16 removed"), "nothing stays in the memory")
hoards = true
T.Bench.start()
check(until_(function() return not T.Bench.running end, 9000) and journal("WARN memory: 9 of 16"), "says so when something does")
hoards = nil
check(files["zombies_" .. J.slot .. ".txt"]:find("z1 - | idle", 1, true), "the zombies have their own log")
T.Bench.start() tick(300)
gameSpeed = 2 tick(2) gameSpeed = 1
check(not T.Bench.running and RemainNative.count() == 0 and journal("the speed of the game was changed"), "stops when time is sped up")

-- Nothing of ours holds a body that is gone: neither the journal nor anything else reachable from our table
local function holds(t, what, seen)
    if t == what then return true end
    if type(t) ~= "table" or seen[t] then return false end
    seen[t] = true
    for k, v in pairs(t) do if holds(k, what, seen) or holds(v, what, seen) then return true end end
    return false
end
npc = P.spawn(square(3, 3, 0))
P.go(npc, square(9, 3, 0), "walk") tick(20)
check(holds(T, npc.body, {}), "ours while it lives")
P.remove(npc, "test")
check(not holds(T, npc.body, {}) and not holds(ISTimedActionQueue.queues, npc.body, {}), "let go of afterwards")

-- The window and the menu
fire("OnKeyPressed", 37)
local w = T.panel
check(w and w:getIsVisible(), "the window opens")
local function press(key)
    for _, b in ipairs(w.buttons) do if b.def.key == key then b.f(b.target, b) return b end end
    error("no button " .. key)
end
w:prerender() w:render()
press("Walk") check(not w.picking, "nobody to send")
press("Spawn") fire("OnMouseDown") check(#T.people == 1 and w.chosen == T.people[1], "a click puts one there")
square(4, 4, 0).taken = nil
now = now + 1000 w:prerender() w:render()
press("Run") fire("OnMouseDown") check(w.chosen.order.kind == "go" and w.chosen.pace == "run", "sent by click")
press("Come") press("Hold") press("Details") press("Report") press("Mark") tick(2)
check(journal("=== MARK 1"), "marked")
local test = press("Test") now = now + 1000 w:prerender()
check(T.SelfTest.running and test.title == "IGUI_TWR_TestStop", "the button stops it")
press("Test") check(not T.SelfTest.running, "stopped")
press("Remove") check(#T.people == 0, "removed")
now = now + 1000 w:prerender() w:render()
ISContextMenu = { getNew = function() return { addOption = function(_, _, a, f, b) options = (options or 0) + 1 return {} end } end }
fire("OnFillWorldObjectContextMenu", 0, { addOption = function() return {} end, addSubMenu = function() end }, { { getSquare = function() return square(4, 4, 0) end } }, false)
check(options == 3, "the menu")
fire("OnKeyPressed", 37)
check(not w:getIsVisible(), "the window closes")

done = tests .. " checks of the hands, the save, the self-test, the measurement and the window"
