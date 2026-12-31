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

-- Fights: runs up, strikes, wins, and the foe strikes back although nobody told it to
player.x, player.y = 90, 5
local function pair(gap)
    local one, two = P.spawn(square(80, 5, 0)), P.spawn(square(80 + gap, 5, 0))
    return one, two
end
local a, b = pair(12)
check(a.body.skills.Strength == 5 and a.body.skills.LongBlade == nil == (a.body.hand:getType() == "Nonsense") and a.body.skills.Nimble >= 1, "has the skills of a survivor")
check(P.fight(a, b.body, "told to") and a.order.kind == "fight", "takes the order")
check(not P.fight(a, a.body, "told to"), "not against itself")
tick(30)
check(a.pace == "run" and not a.body.foe and current[a.body], "runs up")
check(until_(function() return a.body.foe == b.body end, 2000) and P.distance(a.body, b.body.x, b.body.y) <= 3.01, "raises the weapon close by")
b.body.health = 60
check(until_(function() return b.order.kind == "fight" end, 2000) and b.order.foe == a.body, "strikes back")
check((a.body.landed or 0) == 0, "at the first blow already, before it hits")
a.body.health = 1000
check(until_(function() return b.body:isDead() end, 9000), "kills")
tick(20)
check(a.order.kind == "hold" and not a.body.foe and a.pace == "walk" and journal("won: ") and journal("died. Fought "), "and that is the end of it")
live[b.body] = nil tick(20)
check(#T.people == 1, "the dead one is gone")

-- A foe that is taken away, or runs away, or cannot be hurt
b = P.spawn(square(85, 5, 0))
P.fight(a, b.body, "told to") tick(30)
P.remove(b, "test")
check(a.order.kind == "hold" and not a.body.foe, "nobody left to fight")
player.x, player.god = 88, true
P.fight(a, player, "told to")
check(journal("WARN the player cannot be hurt"), "says that a god cannot be hurt")
check(until_(function() return a.body.foe == player end, 2000), "close to the player")
player.x = 75
check(until_(function() return not a.body.foe end, 200) and a.order.x == 75, "runs after them")
check(until_(function() return a.body.foe == player end, 3000), "and catches up")
-- Hit by a blow: back a step first, no blow of its own at once, and then it strikes back
player.x, player.god, harmless = a.body.x + 0.6, nil, true
check(until_(function() return not RemainNative.striking(a.body) and a.body.foe == player end, 2000), "between two blows")
a.body.wish = nil
fire("OnWeaponHitCharacter", player, a.body, player.hand, 1) tick(8)
check(a.order.reel > 0 and (a.body.ahead == -1 or RemainNative.striking(a.body)) and a.order.blows > 0, "gives ground when hit")
n0 = a.body.strikes
check(until_(function() return a.body.strikes > n0 end, 400), "and strikes back")
-- Hit while it raises the weapon: the blow lands all the same, as a player's does
harmless = nil
player.health = 1000
check(until_(function() return (a.body.swing or 0) > 20 end, 2000), "raises the weapon")
local came = a.body.landed
fire("OnWeaponHitCharacter", player, a.body, player.hand, 1)
check(until_(function() return not RemainNative.striking(a.body) end, 200) and a.body.landed == came + 1, "a hit does not break off its blow")
-- Every weapon has its distance: with a spear not too close, and when somebody presses in, room first
local held = a.body.hand
local function spear() local s = instanceItem("Base.Spear") s.near, s.far = 0.98, 1.4 return s end
a.body.hand = spear()
player.x, player.y = a.body.x + 3, a.body.y
for _ = 1, 4 do
    local n = a.body.strikes
    check(until_(function() return a.body.strikes > n end, 2000) and a.body.at >= 1.05 and a.body.at <= 1.4 and not a.body.shove, "stabs from where a spear is of use: " .. tostring(a.body.at))
end
check(until_(function() return not RemainNative.striking(a.body) and a.order.pause < now end, 2000), "ready again")
player.x, player.y = a.body.x + 0.7, a.body.y
a.order.reel, a.order.pause = 0, 0
n0 = a.body.strikes
tick(12)
check(a.body.strikes == n0 and a.body.ahead == -1, "too close for a spear: a step back first")
check(until_(function() return P.distance(a.body, player.x, player.y) > 1.05 end, 400), "and there is room again")
walled = true
player.x, player.y = a.body.x + 0.7, a.body.y
check(until_(function() return a.body.strikes > n0 and a.body.at < 0.98 end, 600), "no room to be had: strikes, and the game makes a shove of it")
walled = nil
-- Waits out of the reach of the longer weapon, be it the other one's
a.body.hand, player.hand = instanceItem("Base.Knife"), spear()
a.body.hand.far = 0.8
harmless = true
player.x = a.body.x + 0.7
check(until_(function() return RemainNative.striking(a.body) end, 2000), "a knife is for close by")
check(a.body.at <= 0.8 and a.body.at >= 0.5, "within the reach of a knife")
check(until_(function() return not RemainNative.striking(a.body) end, 200), "done")
a.order.pause = now + 5000
local widest = 0
for _ = 1, 150 do tick(1) a.order.pause = now + 5000 widest = math.max(widest, P.distance(a.body, player.x, player.y)) end
check(widest > 1.5, "waits out of the reach of a spear: " .. widest)
a.order.pause, player.hand, harmless = 0, nil, nil
-- The weapon wears out and breaks in the middle of the fight
a.body.hand = held
handles = true
tick(12)
held:setCondition(3) tick(12)
check(journal("my weapon wears out: " .. held:getType() .. " 3/10"), "sees it wear out")
RemainNative.wear(a.body, 0) tick(12)
check(journal("my " .. held:getType() .. " broke, in hand now: Handle 10/10"), "sees it break and goes on with the handle")
n0 = a.body.strikes
check(until_(function() return a.body.strikes > n0 and not a.body.shove and a.body.at <= 1.1 end, 2000), "strikes with it")
handles = nil
RemainNative.wear(a.body, 0) tick(12)
check(journal("my Handle broke, in hand now: nothing"), "nothing is left")
player.x, player.y = a.body.x + 1, a.body.y
check(until_(function() return a.body.strikes > n0 + 1 and a.body.shove and a.body.at <= 1 end, 2000), "the bare hands then")
check(until_(function() return not RemainNative.striking(a.body) end, 200), "done")
held:setCondition(10)
a.body.hand = held
player.health, harmless = 100, true
player.x, harmless = 75, nil
-- Out of breath: keeps away, but not for ever; with its back to the wall it strikes
harmless, player.god = true, nil
a.body.tired = 4 tick(100)
check(a.order.rest > 0 and P.distance(a.body, player.x, player.y) > 1.8, "keeps away to get its breath")
local n = a.body.strikes
check(until_(function() return a.body.strikes > n end, 2000), "fights on")
walled = true
check(until_(function() return a.order.backAt and a.body.side ~= 0 end, 3000), "steps aside at a wall")
walled, harmless, a.body.tired = nil, nil, nil
-- A human on the ground: as a zombie there, and it hurts
player.down, player.health, a.body.how = true, 100, nil
check(until_(function() return player.health < 70 end, 3000) and journal("finishing it with"), "finishes a human on the ground")
player.down, player.health = nil, 1000
check(until_(function() return a.order.low == nil end, 100), "until they are up again")
player.health = 100
-- A zombie on the ground: with the foot or the weapon, over its head, and never while it still falls
local F = T.Fight
local function prey(down)
    P.hold(a)
    local z = addZombiesInOutfit(math.floor(a.body.x) + 1.5, a.body.y, 0):get(0)
    z.down, a.body.how, a.body.health = down, nil, 1000
    P.fight(a, z, "told to")
    return z
end
local function finished(z, what)
    check(until_(function() return z:isDead() end, 3000) and a.body.how, "finishes it " .. what)
    return a.body.how or { foot = 0, weapon = 0 }
end
player.x = 60
F.FOOT = 100
local how = finished(prey(true), "with the foot")
check(how.foot == 5 and how.weapon == 0 and journal("finishing it with the foot: nobody else is close"), "the foot spares the weapon")
F.FOOT = 0
how = finished(prey(true), "with the weapon")
check(how.weapon == 5 and how.foot == 0 and journal("finishing it with the weapon"), "the weapon as well")
F.FOOT, F.FOOT_WORN, a.body.hand.left = 0, 100, 2
how = finished(prey(true), "sparing a worn weapon")
check(how.weapon == 0, "a worn weapon is spared")
-- With a spear from afar, the foot is not for that
F.FOOT, F.FOOT_WORN = 100, 80
local whole = a.body.hand
a.body.hand, whole.left = spear(), nil
how = finished(prey(true), "with a spear")
check(how.foot == 0 and journal("I reach it from here"), "a spear is long enough")
-- Nearly done: a single zombie is pushed over and stomped on, with others close it is no time to spare anything
a.body.hand.left, a.body.pushes = 1, true
how = finished(prey(false), "with a weapon that is nearly done")
check(how.weapon == 0 and how.foot > 1 and journal("my Spear 1/10 is nearly done, I spare it"), "spares what is nearly done")
local y1, y2 = addZombiesInOutfit(a.body.x + 1.5, a.body.y + 1.5, 0):get(0), addZombiesInOutfit(a.body.x - 1.5, a.body.y + 1.5, 0):get(0)
check(finished(prey(false), "with others about").weapon > 0, "but not among others")
y1:removeFromWorld() y2:removeFromWorld()
a.body.hand, a.body.pushes = whole, nil
-- The next foe while the last blow is still going on: no walk begins before it is over, and none is counted as failed
finished(prey(false), "before the next one")
check(RemainNative.striking(a.body), "still in the blow")
local far = addZombiesInOutfit(a.body.x + 8, a.body.y, 0):get(0)
P.fight(a, far, "told to")
local worst = 0
check(until_(function() worst = math.max(worst, a.fails) return a.body.foe == far or a.order.gaveUp end, 2000) and a.body.foe == far, "goes for the next one")
check(worst == 0, "a blow is no failed walk")
P.hold(a) far:removeFromWorld()
-- No way to the foe: waits and tries again, fights when it comes by itself, and gives up only in the end
far = addZombiesInOutfit(a.body.x + 8, a.body.y, 0):get(0)
far.health = 100000
fenced = true
P.fight(a, far, "told to")
check(until_(function() return a.order.waits == 1 end, 9000) and a.order.kind == "fight" and journal("I wait for it"), "waits for a foe it cannot get at")
far.x = a.body.x + 1.5
check(until_(function() return a.body.foe == far end, 20) and a.order.waits == 0, "fights when it comes")
P.hold(a) P.setPace(a, "walk") far.x = a.body.x + 8
P.fight(a, far, "told to")
check(until_(function() return a.order.gaveUp end, 40000) and a.pace == "walk", "gives up in the end")
fenced = nil far:removeFromWorld()
F.FOOT, F.FOOT_WORN, a.body.hand.left, a.body.barefoot = 100, 80, nil, true
check(finished(prey(true), "barefoot").foot == 0, "not with bare feet")
a.body.ache = 50
check(finished(prey(true), "with aching arms").weapon == 0, "aching arms: the foot")
a.body.ache, a.body.barefoot, a.body.hand.broken = nil, nil, true
check(finished(prey(true), "with a broken weapon").weapon == 0, "a broken weapon is no use")
check(not a.body.hand, "and the game takes it out of the hand")
whole.broken, a.body.hand = nil, whole
local z1, z2 = addZombiesInOutfit(a.body.x + 1.5, a.body.y + 1.5, 0):get(0), addZombiesInOutfit(a.body.x - 1.5, a.body.y + 1.5, 0):get(0)
check(finished(prey(true), "among others").foot == 0, "with others close: the weapon")
z1:removeFromWorld() z2:removeFromWorld()
painless = true
how = finished(prey(true), "although stomps do nothing")
check(how.foot == F.WASTED and how.weapon == 5 and journal("took nothing off it"), "does not go on with what does nothing")
painless, headless = nil, true
finished(prey(true), "without getting to its head")
check(journal("no way to its head, in front of me: legs"), "its body then")
headless = nil
local z = prey(false)
z.falls = true tick(200)
check(not z:isDead() and (a.body.how or { foot = 0 }).foot == 0 and a.order.fallAt, "waits while it falls")
z.falls, z.down = nil, true
finished(z, "as soon as it lies there")
F.FOOT, F.FOOT_WORN = 50, 80
P.hold(a)
-- Through a window after somebody
window.open, window.smashed, jammed = false, nil, nil
square(100, 10, 0).window = window
P.hold(a) a.body.x, a.body.y = 95.5, 10.5
player.x, player.y = 104, 10
P.fight(a, player, "told to")
check(until_(function() return a.body.foe == player end, 9000) and a.body.x >= 100, "gets into the house for it")
P.hold(a)
check(not a.body.foe and a.order.kind == "hold", "stops when told to")
-- Struck on its way: deals with that, then goes on
player.x = 200
a.body.x, a.body.y = 80, 5 player.x, player.y = 85, 5
b = P.spawn(square(82, 5, 0))
P.go(b, square(95, 5, 0), "walk") tick(5)
fire("OnWeaponHitCharacter", a.body, b.body, a.body.hand, 1) tick(10)
check(b.order.kind == "fight" and b.order.before, "struck on its way")
a.body.health = 0 tick(20)
check(b.order.kind == "go" and b.order.x == 95 and b.pace == "walk", "goes on afterwards")
live[a.body] = nil tick(20)
P.fight(b, player, "told to") tick(5)
fire("OnSave")
check(disk[1].order.kind == "hold" and not disk[1].order.foe, "a fight is not saved")
P.remove(b, "test")
check(J.problems > 0 and not journal("ERROR in state fighting"), "no errors in the fights")
player.health = 100
fire("OnSave")

-- The self-test: all is well, and nothing of it stays or is written
player.x, player.y = 0.5, 0.5
local before = J.problems
corpses = true
check(T.SelfTest.start() and not T.SelfTest.start() and not T.Bench.start(), "one at a time")
tick(50)
fire("OnSave")
check(#disk == 0, "a test body is not saved")
check(until_(function() return not T.SelfTest.running end, 9000), "ends")
J.flush()
check(T.SelfTest.last:find("13 ok, 0 failed, 0 skipped") and J.problems == before, "self-test: " .. T.SelfTest.last)
check(RemainNative.count() == 0 and #T.people == 0 and #zombies == 0 and #T.Save.stored == 0, "cleans up")
-- ... and it finds what is wrong
local function broken(what)
    T.SelfTest.start()
    check(until_(function() return not T.SelfTest.running end, 16000), "ends: " .. what)
    check(journal(what), "finds: " .. what .. " " .. T.SelfTest.last)
    check(RemainNative.count() == 0 and #T.people == 0 and #zombies == 0 and #T.Save.stored == 0, "cleans up after: " .. what)
end
lame = true broken("no faster than walking") lame = nil
silent = "render" broken("silent: render") silent = nil
leaks = 3 broken("leaks 3") leaks = 0
forgetful = true broken("PROBLEM test: out of the world and back, the same") forgetful = nil
ruined = true broken("unpack failed") ruined = nil
fenced = true broken("gave up, the reason") fenced = nil
harmless = true broken("PROBLEM test: two of them fight. not within 45 s") harmless = nil
corpses = nil broken("PROBLEM test: one who is killed leaves a body with things. not within 20 s") corpses = true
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
press("Come") press("FightMe") check(w.chosen.order.foe == player, "attacks the player") now = now + 1000 w:prerender() w:render()
press("Hold") press("Fight") fire("OnMouseDown") press("Hold") press("Details") press("Report") press("Mark") tick(2)
check(journal("=== MARK 1"), "marked")
local test = press("Test") now = now + 1000 w:prerender()
check(T.SelfTest.running and test.title == "IGUI_TWR_TestStop", "the button stops it")
press("Test") check(not T.SelfTest.running, "stopped")
local worn = w.chosen.body.hand
press("Wear") check(worn.left == 1, "its weapon is nearly done") press("Wear") check(worn.broken, "and broken")
press("Remove") check(#T.people == 0, "removed")
now = now + 1000 w:prerender() w:render()
ISContextMenu = { getNew = function() return { addOption = function(_, _, a, f, b) options = (options or 0) + 1 return {} end } end }
fire("OnFillWorldObjectContextMenu", 0, { addOption = function() return {} end, addSubMenu = function() end }, { { getSquare = function() return square(4, 4, 0) end } }, false)
check(options == 3, "the menu")
fire("OnKeyPressed", 37)
check(not w:getIsVisible(), "the window closes")

done = tests .. " checks of the hands, the save, the self-test, the measurement and the window"
