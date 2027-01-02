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

T.Will.off, T.Remains.off = true, true  -- until it is about that
T.Wardrobe.only = "wanderer"          -- until it is about the others
T.Look.SIDEARM, T.Look.GUN = 0, 0      -- one weapon each, until it is about the second
-- All that NPCs are ever doing here is to have words in the window
local states = {}
Events.OnTick.Add(function() player.stale = nil for _, one in ipairs(T.people) do if one.state then states[one.state] = true end end end)
fire("OnGameStart")
check(T.running and J.file == "journal_1.txt", "starts")
check(journal("no NPCs in this save"), "an empty save")

-- Appears, dressed and armed with something that is no gun
local npc = P.spawn(square(3, 3, 0))
check(npc and npc.body.hand and npc.body.hand.class == "HandWeapon" and not npc.body.hand:isRanged(), "armed")
check(npc.body:getWornItems():size() >= 1, "dressed")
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
gameSpeed = 40 tick(1) check(P.hurry == 4, "looks out more often when time flies") gameSpeed = 1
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
-- ... but a new character after a death is no fault: as often as they like
restart() tick(200)
for _ = 1, P.MAX_LOSSES + 1 do
    local health = player.health
    player.health = 0
    live[T.people[1].body] = nil
    tick(1)
    check(#T.people == 0 and journal("the world is loaded again for a new character"), "stored while the player is dead")
    player.health = health
    tick(200)
end
check(#T.people == 1 and not T.people[1].losses, "comes back for every new character")
P.store(T.people[1], "test")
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
check(a.body.skills.Strength >= 4 and a.body.skills.LongBlade == nil == (a.body.hand:getType() == "Nonsense") and a.body.skills.Nimble, "has the skills of a survivor")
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
check(widest <= 1 and journal("reaches further than I do: I go in close"), "does not wait before a spear, stays on the foe: " .. widest)
-- Runs up to a longer weapon, into arm's length, instead of walking the last steps with the weapon raised
player.x = a.body.x + 6
check(until_(function() return not a.body.foe end, 100), "away again")
check(until_(function() return a.body.foe == player end, 1000) and P.distance(a.body, player.x, player.y) <= T.Fight.RUSH, "runs in under the spear")
-- A longer weapon of its own: keeps the foe at a distance
a.body.hand, player.hand = spear(), instanceItem("Base.Knife")
player.hand.far = 0.8
check(until_(function() return not RemainNative.striking(a.body) end, 200), "done")
player.x, widest = a.body.x + 1.2, 0
a.order.reel, a.order.pause = 0, now + 5000
for _ = 1, 150 do tick(1) a.order.pause = now + 5000 widest = math.max(widest, P.distance(a.body, player.x, player.y)) end
check(widest > 1.5, "waits out of reach with a spear: " .. widest)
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
walled = "behind"      -- it does not get back, but sees as before
check(until_(function() return a.order.backAt and a.body.side ~= 0 end, 3000), "steps aside at a wall")
walled, harmless, a.body.tired = nil, nil, nil
-- A human on the ground is let up: not a blow, out of their reach, and on when they are on their feet
player.god = nil player.x, player.y = a.body.x + 1, a.body.y
until_(function() return not RemainNative.striking(a.body) end, 200)
player.down, player.health, a.body.wish, spoken = true, 1000, nil, nil
local struck = a.body.strikes
tick(600)
check(player.health == 1000 and a.body.strikes == struck and a.order.stance, "does not touch a human on the ground")
check(P.distance(a.body, player.x, player.y) > 1.9 and spoken == "IGUI_TWR_Say_Up" and journal("is on the ground: I let them get up"), "makes room for them: " .. P.distance(a.body, player.x, player.y))
player.down = nil tick(30)
check(a.body.strikes == struck, "and a moment to get up")
check(until_(function() return player.health < 1000 end, 2000), "then it goes on")
local held2 = T.Look.giveGun(a, "Base.Pistol")
player.health = 100000 check(until_(function() return (a.body.shots or 0) > 0 end, 3000), "with a gun")
until_(function() return not RemainNative.striking(a.body) end, 200)
player.down, player.health = true, 1000 tick(5) struck = a.body.shots tick(600)
check(player.health == 1000 and a.body.shots == struck and a.order.stance and P.distance(a.body, player.x, player.y) > 3, "nor does it shoot at them: " .. P.distance(a.body, player.x, player.y))
player.down, a.body.shots = nil, nil
a.body:getInventory():Remove(held2) RemainNative.equip(a.body, held, held:isTwoHandWeapon()) a.arms, a.guns = nil, nil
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
a.body:getInventory():Remove(whole)      -- or it would draw that one
how = finished(prey(true), "with a spear")
check(how.foot == 0 and journal("I reach it from here"), "a spear is long enough")
-- Nearly done: a single zombie is pushed over and stomped on, with others close it is no time to spare anything
a.body.hand.left, a.body.pushes = 1, true
how = finished(prey(false), "with a weapon that is nearly done")
check(how.weapon == 0 and how.foot > 1 and journal("my Spear 1/10 is nearly done, I spare it"), "spares what is nearly done")
local y1, y2 = addZombiesInOutfit(a.body.x + 1.5, a.body.y + 1.5, 0):get(0), addZombiesInOutfit(a.body.x - 1.5, a.body.y + 1.5, 0):get(0)
check(finished(prey(false), "with others about").weapon > 0, "but not among others")
y1:removeFromWorld() y2:removeFromWorld()
a.body:getInventory():AddItem(whole)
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
-- A second weapon: on the belt, drawn when the first is broken or nearly done, not in the middle of a blow
do
    local A = T.Arms
    local held = a.body.hand
    local function carry(kind) return a.body:getInventory():AddItem(instanceItem("Base." .. kind)) end
    local function arm(item) RemainNative.equip(a.body, item, item:isTwoHandWeapon()) a.arms = nil end
    local function away(item) a.body:removeAttachedItem(item) if a.body.hand == item then a.body.hand = nil end a.body:getInventory():Remove(item) a.arms = nil end
    for _, item in ipairs(A.carried(a.body)) do away(item) end
    a.body.hand, a.body.other = nil, nil
    local hammer, knife, fork = carry("Hammer"), carry("HuntingKnife"), carry("Fork")
    arm(hammer)
    check(A.hang(a.body, knife) == "SmallBeltLeft" and a.body:isAttachedItem(knife), "hangs on the belt")
    check(A.hang(a.body, fork) == nil, "a fork does not")
    tick(300)
    check(a.body.hand == hammer, "a little better is not worth the time")
    RemainNative.wear(a.body, 1)
    check(until_(function() return a.body.hand == knife end, 200) and not a.body:isAttachedItem(knife), "draws the other one when its own is nearly done")
    check(hammer:getContainer() == a.body:getInventory() and journal("drawing HuntingKnife from SmallBeltLeft, instead of Hammer 1/10"), "and keeps the old one")
    check(a.state == "holding" or until_(function() return a.state == "holding" end, 20), "stands again")
    -- Hit while drawing: once more
    A.hang(a.body, knife) arm(hammer)
    a.body.shaken = true tick(40)
    check(a.body.hand == hammer and a.body:isAttachedItem(knife) and a.drawTries > 0, "cut off: it still hangs there")
    a.body.shaken = nil
    check(until_(function() return a.body.hand == knife end, 1200), "then draws it")
    -- With both hands, then with one
    local bat = carry("BaseballBat")
    arm(bat)
    check(a.body.other == bat, "with both hands")
    A.hang(a.body, knife) RemainNative.wear(a.body, 0)
    check(until_(function() return a.body.hand == knife end, 200) and a.body.other == nil, "with one hand after both")
    -- In a fight: first off with the foe, then the other weapon, then on with it
    away(bat) hammer:setCondition(10) arm(hammer) A.hang(a.body, knife)
    a.body.health = 1000
    local z = prey(false)
    z.health = 100000
    z.x = a.body.x + 1
    check(until_(function() return a.body.foe == z and RemainNative.striking(a.body) end, 500), "in the fight")
    RemainNative.wear(a.body, 0)
    check(until_(function() return a.body.hand == knife end, 600) and a.body.foe == z, "draws in the stance")
    local n = a.body.strikes
    z.down = nil
    check(until_(function() return a.body.strikes > n and not a.body.shove end, 2000), "and strikes with it")
    check(journal("my Hammer broke, in hand now: ") , "says so")
    P.hold(a) z:removeFromWorld()
    -- Nothing at all: what lies on the ground, but not a fork, and not what the self-test must not take
    away(knife) a.body.other = nil
    local x, y = math.floor(a.body.x), math.floor(a.body.y)
    square(x + 1, y, 0):AddWorldInventoryItem("Base.Fork")
    tick(300)
    check(a.body.hand == nil and not a.fetch, "leaves the fork")
    local axe = square(x + 3, y, 0):AddWorldInventoryItem("Base.HandAxe")
    a.test = true tick(300)
    check(not a.fetch and axe:getWorldItem(), "the self-test takes nothing away with it")
    a.test = nil
    check(until_(function() return a.body.hand == axe end, 1500) and not axe:getWorldItem() and #square(x + 3, y, 0).lying == 0, "picks up what lies about")
    check(journal("picked up HandAxe") and journal("drawn: HandAxe"), "and draws it")
    -- From the dead
    away(axe)
    local dead = newBody(a.body.x - 2, a.body.y, 0)
    local sword = dead:getInventory():AddItem(instanceItem("Base.Machete"))
    local grave = square(math.floor(dead.x), y, 0)
    grave.corpse = corpse(dead)
    check(until_(function() return a.body.hand == sword end, 1500) and #dead.things == 0, "takes it from the dead")
    grave.corpse = nil
    -- In a fight only with the foe far away, and not at any price
    away(sword)
    axe = square(math.floor(a.body.x) + 2, y, 0):AddWorldInventoryItem("Base.HandAxe")
    z = addZombiesInOutfit(a.body.x + 3, a.body.y, 0):get(0) z.health = 100000
    a.fetchAt = nil P.fight(a, z, "told to") tick(30)
    check(not a.fetch and a.body.foe == z, "no time with the foe so near")
    P.hold(a) a.fetchAt = now * 2       -- not before the next order
    z.x = a.body.x + 9
    P.fight(a, z, "told to") a.fetchAt = nil
    check(until_(function() return a.fetch end, 100), "time enough")
    z.x = a.body.x + 1 tick(12)
    check(not a.fetch and a.body.foe == z and journal("no time for HandAxe"), "leaves it when the foe comes")
    z.x = a.body.x + 9
    check(until_(function() return a.body.hand == axe end, 3000), "gets it when there is time")
    P.hold(a) z:removeFromWorld()
    -- A way that ends short of it is no way, and that is that
    away(axe)
    a.body.x = 80
    axe = square(math.floor(a.body.x) + 3, y, 0):AddWorldInventoryItem("Base.HandAxe")
    fenced, a.fetchAt = true, nil
    check(until_(function() return journal("leaving HandAxe where it is") end, 3000) and not a.fetch, "cannot get there")
    fenced = nil tick(600)
    check(a.body.hand == nil and a.state == "holding", "does not try for ever")
    square(math.floor(axe.world.at:getX()), y, 0).lying = {}
    a.body:getInventory():AddItem(held) arm(held)
    T.Look.SIDEARM = 100
    local two = P.spawn(square(60, 5, 0))
    check(#A.carried(two.body) >= 1 and journal("besides "), "a second weapon from the start")
    P.remove(two, "test")
    -- The better of the two is in the hand from the start, the other one hangs or lies among the things
    local pick, sidearms = T.Look.pickWeapon, T.Look.SIDEARMS
    for _, pair in ipairs({ { "Fork", "HuntingKnife" }, { "BaseballBat", "HuntingKnife" } }) do
        T.Look.pickWeapon = function() return instanceItem("Base." .. pair[1]) end
        T.Look.SIDEARMS = { "Base." .. pair[2] }
        two = P.spawn(square(60, 5, 0))
        local hand = two.body:getPrimaryHandItem()
        check(#A.carried(two.body) == 2 and not A.find(two.body) and not two.body:isAttachedItem(hand), "the better one in the hand: " .. hand:getType())
        check(hand:getType() == (pair[1] == "Fork" and "HuntingKnife" or "BaseballBat"), "of " .. pair[1] .. " and " .. pair[2])
        -- Back from the file: the game does not keep what hangs, it is no better than what is in the hand and hangs there all the same
        if pair[1] ~= "Fork" then
            two.body.attached = {}
            A.hangAgain(two)
            local hung = 0
            for _, item in ipairs(A.carried(two.body)) do if item ~= hand and two.body:isAttachedItem(item) then hung = hung + 1 end end
            check(hung == 1, "hangs on the belt again")
        end
        P.remove(two, "test")
    end
    T.Look.pickWeapon, T.Look.SIDEARMS = pick, sidearms
    T.Look.SIDEARM = 0
end
-- With a gun
do
    local G, A = T.Guns, T.Arms
    local body = a.body
    local inventory = body:getInventory()
    local held = body.hand
    local function away(item) body:removeAttachedItem(item) if body.hand == item then body.hand, body.other = nil, nil end inventory:Remove(item) a.arms, a.guns = nil, nil end
    local function empty() for i = #body.things, 1, -1 do local k = body.things[i].kind if k == "9mmClip" or k == "Shells" then inventory:Remove(body.things[i]) end end end
    local function clip(n) local c = inventory:AddItem("Base.9mmClip") c.rounds = n return c end
    P.hold(a)
    for _, item in ipairs(A.carried(body)) do away(item) end
    body.x, body.y, body.health = 80, 5, 1000
    player.x, player.y, player.health, player.hand, player.down = 70, 5, 100000, nil, nil
    for i = #zombies, 1, -1 do zombies[i]:removeFromWorld() end
    local gun = T.Look.giveGun(a, "Base.Pistol")
    empty()
    gun.rounds, gun.chamber = 3, true
    check(body.hand == gun and G.armed(body) and body.skills.Aiming, "holds a gun")
    tick(100)
    check(body.hand == gun and a.state == "holding", "keeps it with nobody about")
    -- A human: shoots from afar, does not run up
    P.fight(a, player, "told to")
    local stops, was = 0, nil
    check(until_(function()
        if was == "running" and a.state ~= "running" then stops = stops + 1 end
        was = a.state
        return (body.shots or 0) >= 1
    end, 2000) and P.distance(body, player.x, player.y) > 5, "shoots from afar")
    check(stops == 1, "runs up to there in one go: " .. stops)
    check(gun.mode == "Single" and journal("worth a shot: a human"), "one shot at a time")
    clip(12)
    check(until_(function() return gun.rounds == 11 and gun.chamber end, 2000) and body.shots == 4, "loads when it is empty: " .. body.shots)
    tick(12)
    check(journal("loading done: Pistol 12/15"), "and says so")
    check(until_(function() return body.shots >= 6 end, 2000), "and shoots on")
    -- Jammed
    gun.jam = true racked = 0
    check(until_(function() return not gun.jam end, 600) and racked == 1 and journal("clearing Pistol"), "clears a jam")
    -- Too close: backs off, and shoots all the same
    player.x = body.x - 1.5
    local shots = body.shots
    check(until_(function() return body.ahead == -1 end, 200), "backs off")
    check(until_(function() return body.shots > shots end, 600), "and shoots")
    -- Out of sight: after them, and raises it again
    hidden = true
    check(until_(function() return not body.foe end, 300), "nothing to shoot at: goes on")
    hidden = nil
    check(until_(function() return body.foe == player end, 600), "there they are")
    -- Empty with the foe in front of it: the other weapon; and back to the gun when there is time
    local knife = inventory:AddItem(instanceItem("Base.HuntingKnife")) A.hang(body, knife)
    empty() clip(9)
    gun.rounds, gun.chamber = 0, false
    player.x = body.x - 1
    check(until_(function() return body.hand == knife end, 600) and journal("the gun is empty and the player is here"), "takes the knife")
    check(gun:getContainer() == inventory, "keeps the gun")
    local n = body.strikes
    check(until_(function() return body.strikes > n and not body.shove end, 1000), "fights with it")
    player.x = body.x - 14
    check(until_(function() return body.hand == gun end, 1500) and body:isAttachedItem(knife), "the gun again when there is time")
    check(until_(function() return G.rounds(gun) == 9 end, 600), "loads it")
    -- Nothing left at all: the knife, for good
    empty() gun.rounds, gun.chamber = 0, false
    check(until_(function() return body.hand == knife end, 600), "no rounds left: the knife")
    player.x = body.x - 14 tick(600)
    check(body.hand == knife, "and no gun any more")
    P.hold(a)
    -- Cut off again and again
    away(knife)
    a.guns, a.gunAt = nil, nil RemainNative.equip(body, gun, false) clip(9)
    clumsy = true
    check(until_(function() return a.gunOff end, 2000) and journal("I get nowhere with my gun"), "gives up on a gun that will not be loaded")
    clumsy, a.gunOff = nil, nil
    -- A zombie: not worth the noise, a crowd is, and so is a single one with nothing else at hand
    knife = inventory:AddItem(instanceItem("Base.HuntingKnife"))
    gun.rounds, gun.chamber = 14, true
    local z = prey(false) z.x, z.y, z.health = body.x + 6, body.y, 40
    P.fight(a, z, "told to")
    shots = body.shots
    check(until_(function() return z.health <= 0 end, 3000) and body.shots == shots and body.hand == knife, "a zombie is for the knife")
    tick(20)
    local crowd = {}
    for i = 1, 3 do crowd[i] = prey(false) crowd[i].x, crowd[i].y, crowd[i].health = body.x + 6, body.y + i, 40 end
    P.fight(a, crowd[2], "told to")
    check(until_(function() return crowd[2].health <= 0 end, 3000) and body.shots > shots and journal("worth a shot: too many of them"), "a crowd is for the gun")
    P.hold(a)
    for _, one in ipairs(crowd) do one:removeFromWorld() end
    away(knife)
    -- A pump gun: the game racks it after each shot
    away(gun)
    a.gunAt = nil
    gun = T.Look.giveGun(a, "Base.Shotgun")
    empty() gun.rounds, gun.chamber = 1, true
    for _ = 1, 4 do inventory:AddItem("Base.Shells") end
    z = prey(false) z.x, z.y, z.health = body.x + 6, body.y, 130
    shots = body.shots
    P.fight(a, z, "told to")
    check(until_(function() return z.health <= 0 end, 6000) and body.shots >= shots + 6 and body.other == gun, "the pump gun")
    tick(300)
    -- From the start
    away(gun) empty()
    T.Look.GUN, T.Look.GUN_MOST, T.Look.LONG_GUN = 1000, 100, 0
    local outfits = T.Wardrobe.PASTS.wanderer.outfits
    T.Wardrobe.PASTS.wanderer.outfits = { "Survivalist02" }      -- the one with a pistol and its holster
    local two = P.spawn(square(60, 5, 0))
    local has = G.carried(two.body)[1]
    check(has and has ~= two.body.hand and G.rounds(has) > 7 and two.body.skills.Aiming and journal("has a gun: Pistol"), "has one from the start")
    check(two.body:isAttachedItem(has) and journal("(HolsterRight)"), "in a holster")
    two.body.attached = {} A.hangAgain(two)
    check(two.body:isAttachedItem(has), "and there again after a load")
    P.remove(two, "test")
    loot = 0
    two = P.spawn(square(60, 5, 0))
    check(#G.carried(two.body) == 0, "no guns in a world without")
    P.remove(two, "test")
    loot, T.Look.GUN, T.Wardrobe.PASTS.wanderer.outfits = 1.2, 0, outfits
    inventory:AddItem(held) RemainNative.equip(body, held, held:isTwoHandWeapon())
    a.arms, a.guns, player.health = nil, nil, 1000
end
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

-- The head: zombies that come for it
do
    wits = true
    player.x, player.y = 60, 20
    local H, far = T.Head, P.FAR_TILES
    P.FAR_TILES = 500       -- it may run as far as it likes
    local n = P.spawn(square(60, 40, 0))
    local body = n.body
    local hammer = instanceItem("Base.Hammer")
    while #body.things > 0 do body:getInventory():Remove(body.things[1]) end
    body.attached = {}
    body:getInventory():AddItem(hammer) body.hand, body.other = hammer, nil
    n.arms, n.guns, n.nerve = nil, nil, 1
    body.health = 1000
    local function zombie(dx, dy, speed)
        local z = addZombiesInOutfit(body.x + dx, body.y + dy, 0):get(0)
        z.speed, z.health = speed or 3, 40
        return z
    end
    local function clear() while #zombies > 0 do table.remove(zombies) end n.known, n.threat, n.standUntil = nil, nil, nil end
    local function home()
        clear() P.hold(n) body.x, body.y = 60.5, 40.5 tick(5)
    end
    -- One comes: it stays where it is, lets it come, makes an end of it
    home()
    local other
    local z = zombie(8, 0)
    tick(60)
    check(n.order.kind == "hold", "still far away")
    check(until_(function() return n.order.kind == "fight" end, 600) and n.order.foe == z and n.order.wary, "defends itself")
    check(math.abs(body.x - 60.5) < 0.2 and z.x - body.x > 4, "without running up to it")
    check(until_(function() return z:isDead() end, 2000) and until_(function() return n.order.kind == "hold" end, 300), "makes an end of it")
    check(journal("self-defence") and P.distance(body, 60.5, 40.5) < P.POST_TILES + 1, "and is where it was")
    -- One that comes running: the stance in time, without a step towards it, and the blow before it is upon it
    home()
    z = zombie(9.5, 0, 1) z.health = 20
    check(until_(function() return body.foe == z end, 300) and z.x - body.x > 4, "ready early for one that runs")
    check(until_(function() return RemainNative.striking(body) end, 300) and body.at > 1.2 and math.abs(body.x - 60.5) < 0.2, "strikes before it is here: " .. tostring(body.at))
    until_(function() return z:isDead() end, 3000)
    -- One on the ground: up to it at a walk, weapon down; not with others about
    home()
    z = zombie(3, 0) z.down, z.health, body.plain = true, 100, 0
    P.fight(n, z, "told to")
    check(until_(function() return z:isDead() end, 3000) and body.plain > 10 and journal("weapon down, I walk up to it"), "walks up to it")
    home()
    z = zombie(3, 0) z.down, z.health, body.plain = true, 100, 0
    other = zombie(2, 3) other.target, other.stuck = player, true
    P.fight(n, z, "told to") tick(200)
    check(body.plain == 0, "stays on its guard with others about")
    -- One that wants somebody else is none of its business
    home()
    z = zombie(3, 0) z.target = player z.stuck = true
    tick(300)
    check(n.order.kind == "hold", "leaves others alone")
    -- One that turns away in the middle of it
    home()
    z = zombie(4.5, 0) z.stuck = true
    check(until_(function() return n.order.kind == "fight" end, 100), "ready for it")
    z.target = player
    check(until_(function() return n.order.kind == "hold" end, 600) and journal("is no longer after me"), "lets it go")
    -- One that cannot get to it: not for ever, and not again at once
    home()
    z = zombie(4.5, 0) z.stuck, between = true, true
    check(until_(function() return n.order.kind == "fight" end, 100), "waits for it")
    check(until_(function() return n.order.kind == "hold" end, 900) and journal("does not come any nearer"), "waits no longer")
    tick(300)
    check(n.order.kind == "hold", "and does not begin again at once")
    -- ... but it does when nothing is in between any more: a single slow one that does not come is gone up to
    between = nil
    check(until_(function() return n.order.kind == "fight" end, 20), "now the way is free")
    check(until_(function() return z:isDead() end, 1500) and journal("it takes its time, and I can take it on: up to it"), "up to it")
    -- Two slow ones are no more than it can take either: up to them, one after the other
    home()
    z, other = zombie(4.5, 0), zombie(4.5, 1) z.stuck, other.stuck = true, true
    check(until_(function() return z:isDead() and other:isDead() end, 3000), "up to two of them")
    -- Three it awaits where it is, but not idly: the weapon is raised
    home()
    for i = 1, 3 do local one = zombie(4.5, i - 2) one.stuck = true end
    check(until_(function() return n.order.kind == "fight" and n.order.stance end, 200) and not until_(function() return n.order.upTo end, 250), "not up to three")
    check(math.abs(body.x - 60.5) < 0.2 and n.order.stance, "it stands there ready")
    -- One on the ground behind a bush: it does not push against that for ever, but strikes from where it stands
    home()
    z = zombie(0.95, 0) z.down, z.stuck, z.health, mired = true, true, 60, true
    P.fight(n, z, "told to")
    check(until_(function() return z:isDead() end, 1500) and journal("something is in the way: I do not get beside it"), "strikes at it from there")
    -- ... and when nothing helps, it leaves it
    home()
    z = zombie(1.6, 0) z.down, z.stuck = true, true
    P.fight(n, z, "told to")
    check(until_(function() return n.order.kind == "hold" end, 3000) and journal("I do not get at it where it lies, and leave it"), "leaves it")
    mired = nil
    -- It beats its way through to it: nothing else to do, so it waits, and longer than for others
    home()
    z = zombie(2, 0) z.stuck, z.thumps, z.target, between = true, true, body, true
    P.fight(n, z, "self-defence")
    tick(900)
    check(n.order.kind == "fight" and journal("it beats its way through to me: I wait for it here"), "waits for the one at the window")
    between = nil
    check(until_(function() return z:isDead() end, 1000), "and is there when it is through")
    -- In the middle of it the zombie is behind a corner for a moment: the weapon stays up
    home()
    z = zombie(1.3, 0) z.stuck, z.target, z.health = true, body, 1000
    P.fight(n, z, "self-defence")
    check(until_(function() return n.order.stance end, 100), "at it") between = true tick(30)
    check(n.order.stance, "a corner is no reason to lower the weapon") between = nil
    -- Too many: away, wait, back
    home()
    local crowd = {}
    for i = 1, 6 do crowd[i] = zombie(6, i - 3) end
    check(until_(function() return n.order.kind == "flee" end, 100) and journal("I get away from here"), "too many")
    check(until_(function() return body.x < 50 or P.distance(body, 60, 40) > 9 end, 600), "gets away")
    check(P.distance(body, crowd[3].x, crowd[3].y) > 9 and n.pace ~= "walk", "and not past them")
    fire("OnSave")
    check(disk[1].order.kind == "hold", "running away is not saved")
    for _, c in ipairs(crowd) do c.hidden = true end
    check(until_(function() return n.order.kind == "hold" end, 900) and journal("got away") and body.looks and n.pace == "walk", "nobody comes after it")
    tick(300)
    check(n.order.kind == "hold" and P.distance(body, 60.5, 40.5) > 5, "waits a while")
    clear()
    check(until_(function() return n.order.kind == "go" end, 900) and journal("all quiet"), "then back")
    check(until_(function() return n.order.kind == "hold" end, 3000) and P.distance(body, 60.5, 40.5) < 2, "to where it was")
    -- Driven away again and again: that is that
    home() n.retreat = nil
    P.go(n, square(80, 40, 0), "walk") tick(3)
    local runs = 0
    for _ = 1, H.RETREATS + 2 do
        if n.order.kind ~= "go" then break end
        for i = 1, 6 do zombie(5, i - 3) end
        check(until_(function() return n.order.kind == "flee" end, 100), "away again") runs = runs + 1
        fire("OnSave") check(disk[1].order.kind == "go" and disk[1].order.x == 80, "what it was told is saved")
        tick(100) clear()
        check(until_(function() return n.order.kind == "hold" end, 900), "got away") until_(function() return n.order.kind == "go" end, 1200)
    end
    check(runs == H.RETREATS + 1 and n.order.kind == "hold" and journal("I do not go back there"), "gives it up after " .. runs)
    -- Those that run: away in time, but not when they are here already or it has no breath left
    home()
    for i = 1, 3 do zombie(8, i - 2, 1) end
    check(until_(function() return n.order.kind == "flee" end, 100), "gets away in time")
    check(until_(function() return n.pace == "sprint" end, 30), "as fast as it can")
    home()
    body.tired = 2
    for i = 1, 3 do zombie(7, i - 2, 1) end
    check(until_(function() return n.order.kind == "fight" end, 100) and journal("no breath left to run"), "no breath left")
    body.tired = nil
    home()
    for i = 1, 3 do zombie(3.5, i - 2, 1) end
    check(until_(function() return n.order.kind == "fight" end, 100) and journal("too close to run"), "no use running")
    check(until_(function() return #zombies == 0 end, 4000) and until_(function() return n.order.kind == "hold" end, 300), "all of them, one after the other")
    -- Too near to run from, and then no longer
    home()
    z = zombie(3, 0, 1) z.health = 20
    for i = 1, 3 do other = zombie(9, i - 2, 1) other.stuck = true end
    check(until_(function() return n.order.kind == "fight" end, 100) and until_(function() return z:isDead() end, 1000), "the one that is here first")
    check(until_(function() return n.order.kind == "flee" end, 30), "then away from the others")
    -- On guard: turns to what it hears, looks around
    home() body.looks, lookouts = nil, nil
    noise = { x = 50, y = 40, gap = 6, what = "steps" }
    check(until_(function() return body.looks end, 150) and journal("I hear steps, 6.0 tiles away"), "turns to a sound")
    noise = nil tick(100) check(body.fx == player.x, "and back to the one it sees")
    player.ghost = true T.Senses.forget(player) tick(1200) player.ghost = nil
    check(lookouts >= 2, "looks around")
    -- The next one: the weapon stays raised
    home()
    z = zombie(2, 0) z.health = 20
    other = zombie(4, 0)
    check(until_(function() return z:isDead() and n.order.foe == other end, 1500) and journal("the next one"), "on with the next one")
    check(n.order.wary and n.order.stance and n.order.hits <= 1, "in the same stance")
    until_(function() return n.order.kind == "hold" end, 2000)
    -- On the run it cannot see them and yet does not take it to be over at once; far ahead it saves its breath
    home() n.retreat = nil
    for i = 1, 3 do crowd[i] = zombie(7, i - 2, 1) end
    check(until_(function() return n.order.kind == "flee" end, 100), "away from those that run")
    for i = 1, 3 do crowd[i].hidden = true end
    local pace
    for _ = 1, 400 do tick() if n.order.kind == "flee" then pace = n.pace end end
    check(n.order.kind == "flee", "still running after 6 s")
    check(until_(function() return n.order.kind == "hold" end, 500) and pace, "until it hears nothing of them for a while")
    -- A gun counts for little against those that run, and is used when blows will not do
    home()
    local pistol = instanceItem("Base.Pistol")
    pistol.rounds, pistol.chamber, pistol.clip = 14, true, true
    body:getInventory():AddItem(pistol) n.guns = nil
    local much, blows = H.courage(n)
    local less = H.courage(n, true)
    check(much > less and less > blows, "a gun against those that run: less")
    for i = 1, 5 do zombie(6, i - 3) end
    check(until_(function() return n.order.loud end, 400) and journal("too many of them for blows"), "shoots at too many")
    -- In the hand already, and one comes running
    home()
    body.hand, n.arms = pistol, nil
    z = zombie(6, 0, 1)
    check(until_(function() return n.order.loud end, 200) and body.hand == pistol and journal("no time to change weapons"), "shoots with what it has")
    until_(function() return z:isDead() end, 2000) home()
    body:getInventory():Remove(pistol) body.hand, n.guns, n.arms = hammer, nil, nil
    -- It runs round in circles and never comes near: no waiting for that
    home()
    z = zombie(3, 0) z.stuck, z.target = true, body
    z.leans, z.round, z.circles = 0.1, (T.Arms.inHand(body) or hammer):getMaxRange() + 0.05, body
    P.fight(n, z, "told to")
    check(until_(function() return z:isDead() end, 1500) and journal("it gets no nearer than"), "strikes at one that runs round it") z.circles = nil
    -- Somebody looks on and stands between the two: round them, and the blow comes
    home()
    z = zombie(3, 0) z.stuck, z.target = true, body
    barred = true
    player.x, player.y = body.x + 2, body.y
    check(P.fight(n, z, "told to") and until_(function() return n.order.stall and n.order.stall.told end, 200) and journal("the player stands between us: I go round"), "sees who is in the way")
    check(until_(function() return body.side ~= 0 and body.ahead == 0 end, 20), "steps to the side")
    local first = body.side
    check(until_(function() return body.side == -first and body.ahead == 0 end, 400), "then to the other")
    barred = nil check(until_(function() return z:isDead() end, 2000), "and makes an end of it")
    -- Nobody there, and its blow does not end
    home() player.x, player.y = 0.5, 0.5
    z = zombie(3, 0) z.stuck, z.target = true, body
    barred = true
    local was = J.odd
    P.fight(n, z, "told to")
    body.state = "getup" tick(200) check(J.odd == was, "somebody getting up strikes at nobody") body.state = nil
    check(until_(function() return J.odd == was + 1 end, 300) and journal("ODD I do not get at it, and nobody is in the way"), "that is strange")
    body.stuck, body.swing = true, 1e9 n.order.stall = nil
    check(until_(function() return not body.stuck end, 400) and journal("WARN my blow does not end"), "lets go of a blow that never comes") body.swing = nil
    barred = nil until_(function() return z:isDead() end, 2000)
    -- Nowhere to go: neither
    home()
    fenced = true
    for i = 1, 6 do zombie(5, i - 3) end
    check(until_(function() return n.order.kind == "flee" end, 100) and until_(function() return n.order.kind == "fight" end, 1500), "caught")
    check(journal("no more running"), "says so")
    fenced = false
    -- On its way: only what gets in its way, and then on
    home()
    P.go(n, square(75, 40, 0), "walk")
    z = zombie(7, 0)
    tick(20) check(n.order.kind == "go", "walks on")
    check(until_(function() return n.order.kind == "fight" end, 600) and n.order.before.kind == "go", "in its way")
    check(until_(function() return n.order.kind == "go" end, 2000) and n.order.x == 75 and n.pace == "walk", "then on")
    check(until_(function() return n.order.kind == "hold" end, 2000) and body.x > 74, "and gets there")
    -- Another one is more urgent, and the stance stays
    home()
    z = zombie(4.5, 0) z.stuck, z.health = true, 100000
    check(until_(function() return n.order.foe == z end, 100), "the first one")
    other = zombie(-2, 0) other.health = 100000
    local since = n.order.since
    check(until_(function() return n.order.foe == other end, 300) and n.order.since == since and journal("more urgent"), "the nearer one")
    check(until_(function() return body.foe == other end, 200), "and strikes at it")
    -- With a human to fight as well
    home()
    player.x, player.y, player.health = 65, 40.5, 100000
    P.fight(n, player, "told to") tick(30)
    check(n.order.foe == player, "a human first")
    z = zombie(-2, 0)
    check(until_(function() return n.order.foe == z end, 200) and n.order.before.foe == player, "the zombie at its back comes first")
    check(until_(function() return n.order.foe == player end, 2000) and not n.order.wary and journal("back to the player"), "then the human again")
    -- Struck by a human while it has a zombie to deal with
    home()
    z = zombie(3, 0)
    check(until_(function() return n.order.foe == z end, 100), "a zombie")
    fire("OnWeaponHitCharacter", player, body, hammer, 1)
    check(n.order.foe == z, "goes on with it")
    check(until_(function() return n.order.foe == player end, 2000), "and settles with the human then")
    -- What it dares
    home()
    local whole = H.courage(n)
    body.health = 30 check(H.courage(n) < whole * 0.5, "less when wounded") body.health = 100
    body.tired = 3 check(H.courage(n) < whole * 0.6, "less out of breath") body.tired = nil
    lore.Transmission = 4 check(H.courage(n) > whole, "more when a bite is only a bite") lore.Transmission = 1
    hammer.box:Remove(hammer) body.hand = nil check(H.courage(n) < whole * 0.5, "less with nothing in its hands")
    n.nerve = nil
    check(H.courage(n) > 0 and n.nerve >= 0.8 and n.nerve <= 1.2, "by nature")
    n.test = true zombie(3, 0) tick(100)
    check(n.order.kind == "hold", "the self-test decides itself")
    -- A house: in, the door shut, out of sight, until they are gone; and then back
    n.test, n.nerve, n.retreat, body.health = nil, 1, nil, 1000
    body:getInventory():AddItem(hammer) body.hand, n.arms = hammer, nil
    doors = true
    local function outside() clear() P.hold(n) body.x, body.y, door.open, door.locked, n.retreat, n.noWay, n.breached = 90.5, 20.5, nil, nil, nil, nil, nil tick(5) end
    local function stage() return n.order.shelter and n.order.shelter.stage end
    local function runners(gap, speed) for i = 1, 4 do crowd[i] = zombie(-gap, i - 2, speed or 1) end end
    outside() runners(9.5)
    check(until_(function() return stage() == "run" end, 100) and journal("a house: in there, by the shut door at 99,20"), "sees a house")
    check(until_(function() return body.x >= 100 end, 400) and door.open, "gets in")
    check(until_(function() return stage() == "listen" end, 100) and not door.open and journal("the door is shut"), "shuts the door")
    check(until_(function() return stage() == "hide" end, 1500) and P.distance(body, 108.5, 24.5) < 1.2, "goes where nobody sees it")
    check(n.pace == "walk" and n.state == "hiding", "calmly")
    crowd[1].x, crowd[1].thumps = 99, true tick(2500)
    check(stage() == "hide" and journal("I hear them, 1"), "stays while they beat on the door")
    crowd[1].thumps = nil
    check(until_(function() return n.order.kind == "hold" end, 2500) and journal("nothing to be heard of them any more"), "until it is quiet")
    clear()
    check(until_(function() return n.order.kind == "go" end, 900) and until_(function() return n.order.kind == "hold" end, 3000) and body.x < 100, "then back out")
    -- It hears one come in and turns to it
    outside() runners(9.5)
    check(until_(function() return stage() == "hide" end, 2500), "in once more")
    clear() body.looks = nil
    noise = { x = 101, y = 21, gap = 7.5, what = "somebody climbing in", inside = true }
    tick(2500)
    check(stage() == "hide" and body.looks and journal("one is in the house: somebody climbing in, 7.5 tiles away"), "hears one come in")
    noise = nil
    -- One that has not noticed it: it does not wait for that
    z = zombie(-4, 0) z.target, z.stuck = player, true
    check(until_(function() return n.order.kind == "fight" and n.order.foe == z end, 100), "takes on one that has not seen it")
    check(until_(function() return z:isDead() end, 1500), "goes up to it")
    -- More of them at the door: it does not walk out to them
    clear() outside() runners(9.5)
    check(until_(function() return stage() == "hide" end, 2500), "in there again")
    local others = {}
    clear() for i = 1, 4 do other = zombie(-9.5, -3.5 - i / 10) other.stuck, other.thumps, other.target = true, true, player others[i] = other end
    z = zombie(-4, 0)
    check(until_(function() return z:isDead() end, 1500) and until_(function() return n.order.kind == "hold" and n.order.lingers end, 50), "waits after the fight")
    tick(2500)
    check(n.order.kind == "hold" and body.x > 100, "as long as it hears them")
    z = zombie(-3, 0)
    check(until_(function() return z:isDead() end, 1500) and until_(function() return n.order.lingers end, 50), "one more, and it waits on")
    for _, one in ipairs(others) do one.thumps = nil end
    check(until_(function() return n.order.kind == "go" and body.x < 100 end, 3000), "then back out after all")
    -- A single one out there it does not hide from (0.10.0 stood there for a minute)
    clear() outside() runners(9.5)
    check(until_(function() return stage() == "hide" end, 2500), "in there again")
    clear() other = zombie(-9.5, -3.5) other.stuck, other.thumps, other.target = true, true, player
    z = zombie(-4, 0)
    check(until_(function() return z:isDead() end, 1500) and until_(function() return n.order.lingers end, 50), "a breather")
    check(until_(function() return n.order.kind ~= "hold" end, 900), "and on, though it still hears that one")
    -- Too many of them, but they have not noticed it either
    clear() outside() runners(9.5)
    check(until_(function() return stage() == "hide" end, 2500), "and once more")
    clear() for i = 1, 5 do z = zombie(-5, i - 3) z.target, z.stuck = player, true end
    tick(300)
    check(stage() == "hide" and journal("5 of them in the house, they have not seen me"), "keeps still")
    zombies[1].target = body
    check(until_(function() return not stage() end, 100), "until one has")
    -- They break in: one it takes on, too many not
    outside() runners(9.5)
    check(until_(function() return stage() == "hide" end, 2500), "hides again")
    z = zombie(-5, 0)
    check(until_(function() return n.order.kind == "fight" end, 100) and n.order.foe == z and journal("they are in the house"), "one that gets in it fights")
    clear() outside() runners(9.5)
    check(until_(function() return stage() == "hide" end, 2500), "and again")
    for i = 1, 7 do zombie(-6, i - 4) end
    check(until_(function() return not stage() end, 100) and n.order.kind == "flee" and n.breached, "too many: away from there")
    tick(100) check(not stage(), "and not back into that house")
    -- They beat on the door: the gun into the hand. They are in, run, and are that near: nobody gets away from those
    clear() outside() body:getInventory():AddItem(pistol) n.guns = nil runners(9.5)
    check(until_(function() return stage() == "hide" end, 2500) and body.hand == hammer, "hides, the weapon in its hand")
    clear() other = zombie(-9.5, -3.5) other.stuck, other.thumps, other.target = true, true, body
    check(until_(function() return body.hand == pistol end, 200) and journal("my gun is ready for them") and stage() == "hide", "the gun, as long as it hears them")
    other.thumps = nil
    for i = 1, 5 do z = zombie(-3, i - 3, 1) z.stuck = true end
    check(until_(function() return n.order.kind == "fight" end, 20) and journal("they have broken in and are too near"), "stands its ground")
    clear() body:getInventory():Remove(pistol) body.hand, n.guns, n.arms = hammer, nil, nil
    -- Locked: it finds out at the door, and does not try again
    outside() door.locked = true runners(9.5)
    check(until_(function() return stage() == "run" end, 100), "it cannot see that")
    check(until_(function() return journal("no way in at 99,20, locked") end, 400) and not stage(), "finds out")
    tick(70) check(not stage(), "and does not try again")
    -- One beats on it from inside
    outside() beaten = true runners(9.5)
    check(until_(function() return n.order.kind == "flee" end, 100) and not stage(), "not where somebody beats on the door") beaten = nil
    -- No breath to run far, but the door is near
    outside() body.x, body.tired = 98.5, 2 runners(8.8)
    check(until_(function() return stage() == "run" or stage() == "shut" end, 100), "out of breath: to the door") body.tired = nil
    check(until_(function() return stage() == "hide" end, 2500), "and in")
    -- They would be there first
    outside() for i = 1, 4 do crowd[i] = zombie(7, i - 2, 1) end
    check(until_(function() return n.order.kind == "flee" end, 60) and not stage(), "not past them") tick(20) check(not stage(), "nor later")
    -- Slow ones, and with breath enough: no need of a house
    outside() for i = 1, 7 do zombie(-6, i - 4) end
    check(until_(function() return n.order.kind == "flee" end, 100) and not stage(), "slow ones it leaves behind")
    outside() body.tired = 1 for i = 1, 7 do zombie(-6, i - 4) end
    check(until_(function() return stage() == "run" end, 100), "but not when it is getting tired") body.tired = nil
    -- A door that does not shut: hides all the same
    outside() wedged = true runners(8)
    check(until_(function() return stage() == "hide" end, 2500) and journal("WARN the door does not shut"), "hides behind an open door") wedged = nil
    -- In a house already, and the door is open
    outside() body.x, body.y, door.open = 103.5, 20.5, true tick(5)
    through = true
    for i = 1, 4 do z = zombie(-14, i - 2, 1) z.stuck = true end
    check(until_(function() return not door.open and stage() end, 600) and journal("I am in a house: I hide here, and shut the door"), "shuts its own door")
    -- Turned away from those in the same room: that house is no place to hide (0.10.0)
    do
        local before, room = n.breached, body:getCurrentSquare():getBuilding()
        n.breached = nil
        local t = { list = { { z = z, at = P.now() - 900, x = 104, y = 20, house = room, stands = true, speed = 3, gap = 2 } } }
        check(room and not T.Shelter.find(n, P.now(), t, true) and not n.breached, "only asks")
        check(not T.Shelter.find(n, P.now(), t) and n.breached.building == room, "not in the house they are in")
        t.list[1].house, n.breached = nil, nil
        check(T.Shelter.find(n, P.now(), t, true), "but when they are outside it is")
        n.breached = before
    end
    -- Struck by a human in there
    check(until_(function() return stage() == "hide" end, 1500), "hides at home")
    through = nil clear() player.x, player.y, player.health = 109, 24, 100
    fire("OnWeaponHitCharacter", player, body, hammer, 1)
    check(until_(function() return n.order.kind == "fight" and n.order.foe == player end, 50), "strikes back in its hiding place")
    doors = nil door.open, door.locked = nil, nil
    clear() P.remove(n, "test") P.FAR_TILES, wits = far, true
    player.x, player.y, player.health = 0.5, 0.5, 100
    fire("OnSave")
end
check(not journal("ERROR in state fighting") and not journal("ERROR in state getting") and not journal("Head.lua"), "no errors in the head")

-- The self-test: all is well, and nothing of it stays or is written
player.x, player.y = 0.5, 0.5
local before = J.problems
corpses = true
check(T.SelfTest.start() and not T.SelfTest.start() and not T.Bench.start(), "one at a time")
tick(50)
addZombiesInOutfit(30, 30, 0)
tick(40)
check(player.ghost and not zombies[1] and journal("quiet: 0 zombies"), "nobody disturbs it")
fire("OnSave")
check(#disk == 0, "a test body is not saved")
check(not player.ghost, "and no ghost mode either")
check(until_(function() return not T.SelfTest.running end, 9000), "ends")
J.flush()
check(T.SelfTest.last:find("20 ok, 0 failed, 1 skipped") and J.problems == before, "self-test: " .. T.SelfTest.last)
-- Once more in front of a house, with a head that sees zombies
doors, wits, player.x, player.y, P.FAR_TILES = true, true, 60.5, 20.5, 68
check(T.SelfTest.start() and until_(function() return not T.SelfTest.running end, 12000), "ends too")
check(T.SelfTest.last:find("21 ok, 0 failed, 0 skipped", 1, true) and journal("test ok: it hides in a house"), "the self-test at a house: " .. T.SelfTest.last)
doors, wits, door.open, player.x, player.y, P.FAR_TILES = nil, nil, nil, 0.5, 0.5, 45
check(RemainNative.count() == 0 and #T.people == 0 and #zombies == 0 and #T.Save.stored == 0, "cleans up")
check(not player.ghost and not T.Quiet.on, "the player is prey again")
-- The scene: a house, four that run
check(not T.Scene.start() and journal("scene: NoHouse") and not T.Quiet.on, "no house, no scene")
doors, wits, player.x, player.y, P.FAR_TILES = true, true, 60.5, 20.5, 68
check(T.Scene.start() and not T.Scene.start() and not T.SelfTest.start(), "a scene")
check(player.x > 80, "the player is put near it")
gameSpeed = 3 tick(2) check(gameSpeed == 1, "not in a hurry")
check(until_(function() return #zombies == 4 end, 400), "four of them")
check(until_(function() return T.Scene.running.seen.Hide end, 3000) and T.Scene.running.seen.Shut and not door.open, "it hides")
gameSpeed = 3 tick(2) check(gameSpeed == 2 and T.Scene.running, "the waiting may be shortened") gameSpeed = 1
check(until_(function() return not T.Scene.running end, 9000) and journal("ran for the house yes, shut the door yes, hid yes, they broke in no, came back yes"), "ends by itself: " .. tostring(T.Scene.last))
check(#zombies == 0 and #T.people == 0 and not T.Quiet.on and not player.ghost, "cleans up after the scene")
door.open, player.x, player.y = nil, 60.5, 20.5
check(T.Scene.start() and T.Scene.running, "a second time") tick(400) P.store(T.Scene.running.npc, "too far") tick(2)
check(not T.Scene.running and journal("SCENE done, the NPC is gone") and #T.Save.stored == 0, "ends when the NPC is out of the world")
door.open, player.x, player.y = nil, 60.5, 20.5 T.Scene.start() tick(400) T.Scene.stop()
check(#zombies == 0 and #T.people == 0 and not T.Quiet.on, "stopped")
doors, wits, door.open, player.x, player.y, P.FAR_TILES = nil, nil, nil, 0.5, 0.5, 45

-- Eyes and ears: what an NPC knows of the player
eyes, player.x, player.y, player.health = true, 70.5, 0.5, 100
local S = T.Senses
npc = P.spawn(square(80, 0, 0))
local mind = npc.body
npc.looksAt = P.now() + 1e9
local function back() mind.fx, mind.fy = mind.x + 10, mind.y end
local function trace() return S.trace(npc, player) end
local function stage() return S.stage(trace(), P.now()) end
back() tick(300)
check(not trace(), "has no eyes in its back")
mind.fx = 0 dark = true from = now
check(until_(function() return stage() == "sees" end, 3000) and journal("something moves there") and journal("I see the player, 10.0 tiles away"), "sees one before it")
local slow = now - from
check(slow > 3000 and not trace().began, "a glimpse alone does not make it certain: " .. slow)
S.forget(player) dark, mind.fx, from = nil, 0, now
check(until_(function() return stage() == "sees" end, 3000) and (now - from) * 3 < slow, "sooner by day: " .. (now - from) .. " and " .. slow)
player.x = 73.5 tick(60) check(mind.fx == 73.5 and trace().x == 73.5, "keeps an eye on them")
-- Behind a wall: it remembers where, and which way they went
for _ = 1, 40 do player.y = player.y + 0.05 tick(1) end
player.x = 100.5 player.y = 5
check(until_(function() return stage() == "lost" end, 200) and math.abs(trace().x - 73.5) < 0.1 and trace().y < 3, "remembers the last place, not the real one")
check(trace().toY > trace().y and journal("I lose sight of the player at 74,"), "and which way they went")
tick(30) check(math.abs(mind.fx - 73.5) < 0.5 and mind.fy > trace().y and mind.fy < 9, "watches that place")
check(until_(function() return stage() == "calm" end, 2000) and math.abs(trace().x - 73.5) < 0.1, "calms down, and remembers")
P.fight(npc, player, "as before") tick(2)
check(npc.order.kind == "fight" and npc.order.x == 73, "goes to the last place")
check(until_(function() return npc.state == "looking around" end, 3000) and P.distance(mind, 73.5, 2.5) < 2 and journal("nobody here any more"), "looks around there")
check(until_(function() return npc.order.kind == "hold" end, 3000) and journal("I have lost the player"), "and gives them up")
-- Steps behind its back: it turns to them, and then it sees
S.forget(player) player.x, player.y, player.moves = mind.x - 6, mind.y, true back() tick(100)
check(not trace(), "still nothing")
fire("OnWorldSound", math.floor(player.x), math.floor(player.y), 0, 10, 10, player) tick(3)
check(journal("I hear steps, 6") and stage(), "hears steps")
check(until_(function() return stage() == "sees" end, 400), "turns round and sees who it is")
S.forget(player) player.x = 100.5
fire("OnWorldSound", 50, 0, 0, 100, 100, player) check(stage() == "heard" and journal("I hear a shot"), "a shot from afar") S.forget(player)
fire("OnWorldSound", 50, 0, 0, 10, 10, player) check(not trace(), "too far for steps")
fire("OnWorldSound", 80, 0, 0, 10, 10, addZombiesInOutfit(200, 200, 0):get(0)) check(#npc.traces == 0, "zombies are for the head") zombies = {}
fire("OnWorldSound", 80, 0, 0, 10, 10, mind) check(#npc.traces == 0, "its own steps")
-- Hidden in the middle of a fight, in a place nobody can walk to
player.x, player.y, player.god, player.moves = mind.x + 4, mind.y, true, nil
P.fight(npc, player, "told to") check(until_(function() return npc.order.stance end, 900), "at them")
player.x, player.y = 100.5, 5
check(until_(function() return npc.state == "looking around" end, 900) and mind.x < 100 and not npc.order.stance, "does not follow them through the wall")
-- Steps, one after the other, a little apart: no new way for each of them
fire("OnWorldSound", 90, 9, 0, 14, 14, player) tick(20)
check(npc.order.kind == "fight" and npc.state ~= "looking around" and current[mind], "off to the steps")
local gx, gy, goal = npc.order.x, npc.order.y, current[mind].location
trace().x, trace().y, trace().at = trace().x + 1, trace().y + 1, P.now() tick(30)
check(npc.order.x == gx and npc.order.y == gy and current[mind].location == goal, "on the same way")
trace().x, trace().y, trace().at = 70.5, 5.5, P.now() tick(30)
check(npc.order.x == 70 and current[mind].location:getX() == 70, "somewhere else: another way")
P.fight(npc, player, "told to")
player.x, player.y = mind.x + 3, mind.y mind.fx, mind.fy = player.x, player.y
check(until_(function() return npc.order.stance end, 900) and npc.order.kind == "fight", "and on when it finds them") P.hold(npc)
player.ghost = true S.forget(player) tick(200) check(not trace(), "a ghost is not seen") player.ghost, player.god = nil, nil
npc.traces = nil P.remove(npc, "test")
-- The scene for it
player.x, player.y = 70.5, 0.5
check(T.Eyes.start() and not T.Eyes.start() and not T.Scene.start() and not T.SelfTest.start() and not T.Bench.start(), "the scene of the eyes")
npc = T.Eyes.running.npc
tick(200) check(not player.ghost and T.Quiet.on, "the player can be seen in it")
npc.body.fx, npc.body.fy = player.x, player.y
check(until_(function() return T.Eyes.running.said == "sees" end, 900) and marked == "70,0", "says so, and marks it")
player.x = 100.5 check(until_(function() return T.Eyes.running.said == "lost" end, 900) and marked == "70,0", "and that it has lost them")
check(until_(function() return T.Eyes.running.said == "calm" end, 3000), "and calmed down")
T.Eyes.stop() check(journal("EYES done, stopped: saw the player 1 times") and #T.people == 0 and not T.Quiet.on, "cleans up after the eyes")
player.x = 70.5 T.Eyes.start() check(until_(function() return not T.Eyes.running end, 30000) and journal("EYES done, time is up"), "ends by itself")
walled = true check(not T.Eyes.start() and not T.Quiet.on and #T.people == 0, "no place for it") walled = nil
eyes, player.x, player.y = nil, 0.5, 0.5

-- What it wants of the player. Its own strength is the same in all of this: 2.6 with a weapon, no skill
local W = T.Will
W.off, eyes, player.health, P.FAR_TILES = nil, true, 1000, 300
local function meet(gap, greed, nerve)
    if npc then P.remove(npc, "test") end
    player.x, player.y, player.hand, player.bag, player.aims, player.busy, player.down, stare, nook, trapped, spoken = 40.5, 30.5, nil, nil, nil, nil, nil, nil, nil, nil, nil
    npc = P.spawn(square(40 - gap, 30, 0))
    mind = npc.body
    npc.nerve, npc.nature = nerve or 1, { greed = greed, patience = 60000 }
    mind.hand = mind.hand or instanceItem("Base.Hammer")
    mind.fx, mind.fy = player.x, player.y
end
local function decides(mode, why, most)
    local function good() return npc.will and npc.will.mode == mode and (not why or npc.will.why == why) end
    check(until_(good, most or 400), "decides to " .. mode .. " for " .. tostring(why) .. ", not " .. tostring(npc.will and npc.will.mode .. " " .. npc.will.why))
end
npc = nil
local id = { id = "1725-77" }
check(W.nature(id).greed >= 0 and W.nature(id).greed <= 1 and W.nature({ id = "1725-77" }).greed == id.nature.greed, "its nature does not change")
-- Nobody with empty hands is a match for it
meet(10, 1) decides("attack", "things") check(npc.order.kind == "fight" and npc.order.foe == player and not spoken, "attacks, and says nothing as it was not seen")
player.x = 100.5 tick(60) P.hold(npc) check(until_(function() return not npc.will end, 200), "the fight is over, so is that")
-- As strong as itself: it follows, out of sight
meet(18, 1, 1.22) player.hand = instanceItem("Base.Hammer") player.bag = true
decides("follow", "bag") check(npc.order.kind == "way" and npc.order.before.kind == "hold", "follows")
check(until_(function() return npc.order.there end, 2000) and mind.pace == "sneak" and math.abs(P.distance(mind, player.x, player.y) - 10) < 2, "crouches ten tiles behind")
for _ = 1, 400 do player.x = player.x + 0.03 tick(1) end
check(until_(function() return npc.order.there and math.abs(P.distance(mind, player.x, player.y) - 10) < 4.5 end, 2000), "comes along")
check(npc.state == "following them", "says so")
-- They walk off: it runs after them in one go, not by fits and starts
player.x = mind.x + 18
local paces, before = 0, mind.pace
for _ = 1, 260 do
    player.x = player.x + 0.04 tick(1)
    if mind.pace ~= before then paces, before = paces + 1, mind.pace end
end
check(paces >= 1 and paces <= 4 and P.distance(mind, player.x, player.y) < 15, "catches up: " .. paces .. " changes of pace, " .. P.distance(mind, player.x, player.y))
fire("OnSave") check(disk[1].order.kind == "hold", "what it has in mind is not saved")
-- It is out of patience
decides("attack", "patience", 6000) P.hold(npc)
meet(18, 1, 0.95) player.hand = instanceItem("Base.Hammer") decides("follow", "things")
decides("leave", "dropped", 6000) check(journal("it is not worth waiting any longer"), "gives it up")
check(until_(function() return npc.order.kind == "hold" end, 4000) and P.distance(mind, player.x, player.y) > W.AWAY - 2, "and goes away")
mind.fx, mind.fy = player.x, player.y tick(300) check(npc.will == nil or npc.will.mode == "watch", "and lets them be")
-- The good moments
meet(7, 1, 1) player.hand = instanceItem("Base.Hammer") player.busy = 2 stare = 0.5 decides("attack", "busy")
meet(7, 1, 1) player.hand, player.down = instanceItem("Base.Hammer"), true stare = 0.5 tick(200)
check(npc.order.kind ~= "fight", "somebody on the ground is not the moment") player.down = nil
meet(7, 1, 1) player.hand = instanceItem("Base.Hammer") stare = -1 decides("attack", "back")
meet(14, 1, 1) player.hand = instanceItem("Base.Hammer") decides("follow") player.x = mind.x + 3 stare = 0.5 decides("attack", "here")
-- Seen, and not sure of itself: out of their sight. Then on
nook = { x = 20.5, y = 20.5 }
local corner = nook
meet(16, 1, 0.9) nook = corner player.hand = instanceItem("Base.Hammer") decides("follow") stare = 1 decides("hide", "seen")
check(until_(function() return npc.order.there end, 2000) and P.distance(mind, 20.5, 20.5) < 1.5 and npc.state == "hiding from them", "in the corner")
check(until_(function() return npc.order.kind ~= "way" or npc.order.mode ~= "hide" end, 4000) and journal("I come out"), "comes out after a while")
-- A gun: hides unseen, gets away seen
meet(16, 1, 1) nook = corner player.hand = instanceItem("Base.Shotgun") decides("hide", "armed")
meet(16, 1, 1) player.hand = instanceItem("Base.Shotgun") decides("leave", "nowhere")
check(until_(function() return npc.order.kind == "hold" end, 4000) and P.distance(mind, player.x, player.y) > W.AWAY - 2, "far away")
meet(12, 1, 1) nook = corner player.hand = instanceItem("Base.Shotgun") stare = 1 decides("leave", "armed") check(not spoken, "not a word before they know of each other")
meet(12, 0, 1) player.hand = instanceItem("Base.Hammer") stare = 1 decides("watch", "peaceful") tick(120)
player.hand = instanceItem("Base.Shotgun") decides("leave", "armed") check(spoken == "IGUI_TWR_Say_Peace", "says that it goes")
-- ... and with no way out it stands there, and fights when they are upon it
meet(5, 1, 0.5) trapped = true player.hand = instanceItem("Base.Hammer") decides("watch", "nowhere")
meet(5, 1, 0.5) player.hand = instanceItem("Base.Hammer") decides("leave", "stronger") fenced = true
check(until_(function() player.x = mind.x + 1 return npc.will and npc.will.why == "cornered" end, 900) and npc.order.kind == "fight", "cornered") fenced = false
-- Aimed at
meet(8, 0, 1) player.hand = instanceItem("Base.Hammer") player.aims, stare = true, 1 decides("leave", "threat")
meet(8, 0, 1.3) player.hand = instanceItem("Base.Hammer") player.aims, stare = true, 1 decides("attack", "threat") check(spoken == nil, "no words before it is seen")
-- One that wants nothing: watches, warns, goes away. On its way somewhere it just goes on
meet(15, 0, 1) player.bag = true decides("watch", "peaceful") check(npc.order.kind == "hold", "stays")
player.x = mind.x + 4 stare = 1 decides("watch", "warns") check(spoken == "IGUI_TWR_Say_Warn", "warns")
decides("leave", "pushy", 900)
meet(15, 0, 1) P.go(npc, square(30, 30, 0), "walk") decides("watch", "peaceful")
check(until_(function() return npc.order.kind == "hold" end, 2000) and not npc.order.gaveUp and mind.x > 29, "goes on with what it was doing")
-- It does not forget who has struck it
fire("OnWeaponHitCharacter", player, mind, nil, 1) tick(30) check(npc.order.kind == "fight", "strikes back") P.hold(npc) stare = 0.5 decides("attack", "grudge")
-- Hurt badly in a fight: enough, away, and a bandage once nobody is there
local function bloods() return npc.body:getBodyDamage():getNumPartsBleeding() end
meet(2, 1, 1) player.hand = instanceItem("Base.Hammer") player.health = 1000 mind.health = 100
P.fight(npc, player, "my own will") tick(60) check(npc.order.kind == "fight", "fights while it is well")
T.Wounds.cut(npc, 0) mind.health = 51 check(bloods() == 2 and T.Wounds.enough(npc) == true, "two wounds count")
decides("leave", "wounded") check(npc.order.kind == "way" and npc.order.before.kind ~= "fight" and journal("I have had enough") and spoken == "IGUI_TWR_Say_Enough", "has had enough, and says so")
fire("OnWeaponHitCharacter", player, mind, nil, 1) tick(30) check(npc.order.kind == "way" and not npc.struckBy, "struck on the run it runs on")
check(until_(function() return bloods() == 0 end, 6000), "bandages itself: " .. bloods() .. " " .. tostring(npc.state)) tick(10) check(npc.bound == 2 and journal("bandaged, with") and P.distance(mind, player.x, player.y) > 15, "far from them")
check(mind.parts[2].bound and mind.parts[3].bound, "both of them")
-- They come after it, heard but not seen: a bandage that is nearly on is finished, and then it goes on instead of waiting for them
P.remove(npc, "test") meet(2, 1, 1) player.hand = instanceItem("Base.Hammer") player.health = 1000
P.fight(npc, player, "my own will") tick(60) T.Wounds.cut(npc, 0) mind.health = 51 decides("leave", "wounded")
player.x, player.y = 300, 30.5 check(until_(function() return npc.state == "bandaging" and npc.action.binds and npc.action.left and npc.action.left < 20 end, 3000), "at it")
local wasX, wasY = mind.x, mind.y
local function step(gap) local t = T.Senses.trace(npc, player) t.sees, t.level, t.at, t.how, t.x, t.y, t.z, t.toX, t.toY = nil, 0.5, P.now(), "heard", wasX + gap, wasY, 0, nil, nil end
step(10) tick(30) check(npc.bound == 1, "finishes it: " .. tostring(npc.bound) .. " " .. tostring(npc.state)) step(9) tick(40)
check(journal("they are coming") and npc.order.mode == "leave" and P.distance(mind, wasX, wasY) > 1, "goes on before they are there")
check(until_(function() return bloods() == 0 end, 6000), "and sees to the other wound there") tick(10)
-- Somebody far away in sight: it goes on with the bandage, and runs when they come nearer
meet(25, 1, 1) player.hand = instanceItem("Base.Hammer") stare = 1 T.Wounds.cut(npc, 0) mind.health = 45
decides("watch", "far", 900) local bound = npc.bound or 0
check(until_(function() return npc.bound == bound + 2 end, 3000) and npc.order.kind == "hold", "both bandages with them in sight: " .. tostring(npc.bound) .. " " .. tostring(npc.state)) check(npc.will.why == "far" and mind.x < 16, "stays where it is")
player.x = mind.x + 16 decides("leave", "stronger", 900)
-- ... not with a gun in their hands
meet(25, 1, 1) player.hand = instanceItem("Base.Shotgun") stare = 1 T.Wounds.cut(npc, 0) mind.health = 45
check(until_(function() return mind.x < 12 end, 900) and journal("(wounded), 25.0 tiles away, in hand: gun"), "out of its way")
-- They come near while it is at it: what is nearly done is finished, then it runs
meet(25, 1, 1) player.hand = instanceItem("Base.Hammer") stare = 1 T.Wounds.cut(npc, 0) mind.health = 45
check(until_(function() return npc.state == "bandaging" and npc.action.left and npc.action.left < 20 end, 3000), "at it, in their sight")
player.x = mind.x + 14 check(until_(function() return npc.order.kind == "way" end, 600) and npc.bound == 1, "finishes that one first: " .. tostring(npc.bound))
-- Slipped off a tall fence on the run: not over it again, as long as there is another way
aside = true meet(3, 1, 1) player.hand = instanceItem("Base.Hammer") stare = 1 mind.health = 30 decides("leave", "wounded", 900)
check(until_(function() return npc.order.x end, 100) and npc.order.y == 30, "straight away from them")
npc.slipped = true ISTimedActionQueue.clear(mind) tick(20)
check(npc.order.y > 40 and journal("not over this fence"), "another way round: " .. tostring(npc.order.y))
aside = nil npc.slipped = true ISTimedActionQueue.clear(mind) tick(20) check(npc.order.mode == "leave" or npc.will == nil, "and no error without one")
-- Knocked down on the run: that is not the way's fault
meet(2, 1, 1) player.hand = instanceItem("Base.Hammer") P.fight(npc, player, "my own will") tick(60) T.Wounds.cut(npc, 0) mind.health = 51 decides("leave", "wounded") tick(10)
local fell = npc.order.fails mind.state = "knockeddown" ISTimedActionQueue.clear(mind) tick(60) mind.state = nil tick(30)
check(npc.order.kind == "way" and npc.order.fails == fell and P.busy(npc), "up again, and on the same way") fire("OnWeaponHitCharacter", player, mind, nil, 1)
player.x = 300 check(until_(function() return bloods() == 0 end, 6000), "bandaged after all") tick(10) player.x = 40.5
-- It knows them again, after a load as well, and somebody who had a gun has one still
local m = T.Memory.of(npc, player)
check(m.grudge and m.beaten and not m.gun, "remembers that") m.gun, m.foughtAt = true, m.foughtAt - 5
npc.test = nil fire("OnSave") local id = npc.id
local greed, calm = npc.nature, W.odds(npc, { who = player, g = { arms = "nothing" } })
m.gun, m.beaten = nil, nil check(W.odds(npc, { who = player, g = { arms = "nothing" } }) > calm * 3, "takes them for stronger") m.gun, m.beaten = true, true
player.hand = nil restart() npc = T.people[1] mind = npc.body W.off = true
check(npc.id == id and npc.knows[1].grudge and npc.knows[1].beaten and npc.knows[1].gun and T.Memory.of(npc, player) ~= nil, "remembers it after a load")
npc.nature, npc.nerve, spoken, mind.health = greed, 1, nil, 100 player.x, player.y = mind.x + 10, mind.y mind.fx, mind.fy, stare = player.x, player.y, 1
check(until_(function() local t = T.Senses.trace(npc, player) return t and t.sees end, 600), "sees them") T.Senses.trace(npc, player).metAt = P.now() W.off = nil
decides("leave", "beaten", 900) check(spoken == "IGUI_TWR_Say_NotYou", "greets them: " .. tostring(spoken))
T.Memory.forget(npc, player) check(#npc.knows == 0 and T.Memory.of(npc, player) == nil, "forgets")
-- A new character is a stranger
T.Memory.fought(npc, player, "grudge") player:getModData().thoseWhoRemain = nil check(T.Memory.of(npc, player) == nil, "a new character is nobody it knows")
for i = 1, 20 do player:getModData().thoseWhoRemain = "p" .. i T.Memory.note(npc, player) end check(#npc.knows == T.Memory.MOST and T.Memory.of(npc, player), "no more than so many")
player:getModData().thoseWhoRemain = nil
-- Caught on the run: it fights for a while before it tries again
meet(2, 1, 1) player.hand = instanceItem("Base.Hammer") P.fight(npc, player, "my own will") mind.health = 30 fenced = true
check(until_(function() player.x = mind.x + 1 return npc.standsUntil ~= nil end, 1500) and npc.order.kind == "fight", "cornered, hurt as it is")
fenced = false tick(200) check(npc.order.kind == "fight", "stands") check(until_(function() player.x = mind.x + 1 return npc.order.kind == "way" end, 1500), "tries again")
-- Shot at from afar by somebody it is no match for: away, not at them
meet(8, 1, 0.9) player.hand = instanceItem("Base.Shotgun") W.off = true tick(200) W.off = nil
fire("OnWeaponHitCharacter", player, mind, nil, 1) tick(10) check(npc.order.kind == "way" and npc.order.mode == "leave" and npc.will.why == "beaten", "does not run at a gun")
-- The winner sees to its wounds too, on its way back. With the last rag only to what bleeds; without any it says so
meet(20, 1, 1) player.x = 300 for i = #mind.things, 1, -1 do if mind.things[i]:isCanBandage() then table.remove(mind.things, i) end end
mind:getInventory():AddItem("Base.RippedSheets") mind:getInventory():AddItem("Base.RippedSheets") mind.parts[1].open = true
P.go(npc, square(60, 30, 0), "walk") T.Wounds.cut(npc, 0) tick(30) check(npc.state == "bandaging" and mind.x < 24, "stops for it")
check(until_(function() return npc.order.kind == "hold" end, 4000) and mind.x > 59 and bloods() == 0 and npc.bound >= 2, "and goes on") tick(1500) check(not mind.parts[1].bound, "no rag left for a scratch")
mind.parts[2]:setCut(true) check(until_(function() return journal("nothing to bandage myself with") end, 3000), "says that it has nothing")
mind:getInventory():AddItem("Base.RippedSheets") tick(3000) check(bloods() == 0, "and looks again") mind:getInventory():AddItem("Base.RippedSheets") tick(3000) check(not mind.parts[1].bound, "the last one is kept")
mind:getInventory():AddItem("Base.RippedSheets") tick(3000) check(mind.parts[1].bound ~= nil, "one to spare")
-- Disturbed: no bandages with somebody at it
mind.parts[2]:setCut(true) mind:getInventory():AddItem("Base.RippedSheets") check(until_(function() return npc.state == "bandaging" end, 3000), "at it again")
player.x, player.y = mind.x + 7, mind.y mind.fx, mind.fy = player.x, player.y player.hand = instanceItem("Base.Shotgun")
check(until_(function() return npc.order.kind == "way" end, 600), "leaves it, and goes") player.x = 300 player.hand = nil
-- Losing them on the way
meet(18, 1, 1.15) player.hand = instanceItem("Base.Hammer") decides("follow") player.x, player.y = 100.5, 30.5
check(until_(function() return npc.order.kind == "hold" end, 6000) and journal("I follow no longer"), "follows no longer") check(npc.will == nil, "and wants nothing more")
-- Told what to do it has no will of its own; zombies come first
meet(10, 1) npc.told = true P.hold(npc) tick(200) check(not npc.will and npc.order.kind == "hold", "told to stay") npc.told = nil decides("attack")
meet(18, 1, 1.15) player.hand = instanceItem("Base.Hammer") decides("follow")
wits = true local z = addZombiesInOutfit(math.floor(mind.x) + 3, math.floor(mind.y), 0):get(0) z.target = mind z.health = 20
check(until_(function() return npc.order.kind == "fight" and npc.order.foe == z end, 900), "the zombie first")
check(until_(function() return z:isDead() end, 3000) and until_(function() return npc.order.kind ~= "fight" end, 600), "done with it") decides("follow", nil, 900)
wits = nil P.remove(npc, "test") npc = nil
check(J.problems >= 0 and not journal("ERROR in state following") and not journal("ERROR in state hiding"), "no errors on the way")
-- The scene of it, a different one each time
player.hand, player.bag, player.x, player.y, stare = nil, true, 40.5, 30.5, nil
T.Eyes.start(true) check(T.Eyes.running.nature == "peaceful", "the peaceful one first") T.Eyes.stop()
check(T.Eyes.start(true) and not T.Scene.start(), "a meeting")
npc = T.Eyes.running.npc mind = npc.body mind.fx, mind.fy = player.x, player.y
check(until_(function() return T.Eyes.running.mode == "attack" end, 9000), "goes for somebody with empty hands")
T.Eyes.stop() check(journal("greedy and bold: watch 0") and #T.people == 0 and not T.Quiet.on, "its line in the journal")
T.Eyes.start(true) check(T.Eyes.running.nature == "greedy and careful", "another one") T.Eyes.stop()
player.hand = instanceItem("Base.Hammer") check(T.Eyes.start("wounded"), "the wounded one") npc = T.Eyes.running.npc mind = npc.body
check(npc.order.kind == "fight" and mind.health == 70, "attacks") tick(100) mind.health = 45
check(until_(function() return npc.bound == 2 end, 9000), "bandages itself in the scene: " .. tostring(npc.state)) tick(20)
T.Eyes.stop() check(journal("wounded: watch") and journal("bandaged 2"), "says so in its line") player.hand = nil
check(#T.people == 1 and not npc.test, "stays in the world") fire("OnSave") check(#disk == 1 and disk[1].nature.name == "wounded", "and in the save") P.remove(npc, "test")
W.off, eyes, npc, nook, trapped, player.bag, player.x, player.y, player.health, P.FAR_TILES = true, nil, nil, nil, nil, nil, 0.5, 0.5, 100, 45
-- ... and the self-test finds what is wrong
local function broken(what)
    T.SelfTest.start()
    check(until_(function() return not T.SelfTest.running end, 30000), "ends: " .. what)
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
walled = true check(T.SelfTest.start() and until_(function() return not T.SelfTest.running end, 30000) and not T.SelfTest.last:find("[1-9]%d* failed"), "walls all around: " .. T.SelfTest.last) walled = nil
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
T.Bench.start() tick(400) hoards = true
check(until_(function() return not T.Bench.running end, 9000) and journal("memory: 0 bodies removed earlier") and journal("WARN memory: 9 of 16"), "says so when something does")
T.Bench.start()
check(until_(function() return not T.Bench.running end, 9000) and journal("memory: 9 bodies removed earlier") and T.Bench.verdict == "ok", "but not for what others have left")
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
check(T.SelfTest.running and test.title == "IGUI_TWR_Stop", "the button stops it")
press("Scene") check(not T.Scene.running, "one at a time")
press("Test") check(not T.SelfTest.running, "stopped")
tick(1) now = now + 1000 w:prerender() w:render() check(T.Checks.results.Test and not T.Checks.results.Test.verdict, "and no verdict then")
-- All pages, at all sizes, and only what belongs to them
for _, page in ipairs(w.tabs) do
    page.f(page.target, page) w:prerender() w:render()
    for _, b in ipairs(w.buttons) do check(b.visible == (not b.def.page or b.def.page == page.page), b.def.key .. " on page " .. page.page) end
    for _, size in ipairs({ 2000, w.minimumWidth }) do
        w.width, w.height = size, math.max(w.minimumHeight, size / 2) w:prerender() w:render()
        local all = {}
        for _, b in ipairs(w.buttons) do if b.visible then table.insert(all, b) end end
        for i, a in ipairs(all) do
            check(a.x + a.width <= w.width and a.y + a.height <= w.height, a.def.key .. " is inside the window at " .. size)
            for k = i + 1, #all do
                local b = all[k]
                check(a.x + a.width <= b.x or b.x + b.width <= a.x or a.y + a.height <= b.y or b.y + b.height <= a.y, a.def.key .. " and " .. b.def.key .. " at " .. size)
            end
        end
    end
end
check(#w.log.items > 0 and #w.seen.items == #T.Seen.ITEMS, "the journal and what has been seen")
press("Only") press("DetailsOff" and "Details") w:prerender() w:render()
for _, item in ipairs(w.log.items) do check(item.item.who == w.chosen.name, "only about the chosen one") end
press("Only") press("Details") w.tabs[1].f(w, w.tabs[1]) w:prerender() w:render()
-- The card, in all situations
local function shown() now = now + 1000 w:prerender() w:render() local all = "" for _, line in ipairs(w.card) do all = all .. line[1] .. "|" end return all end
local hero = w.chosen
check(shown():find("IGUI_TWR_Past_") and shown():find("IGUI_TWR_Task_hold") and shown():find("IGUI_TWR_LineTold"), "the card of one that stands")
hero.order = { kind = "flee", before = { kind = "go" } } check(shown():find("Task_flee"), "of one that runs away")
hero.order = { kind = "way", mode = "hide" } check(shown():find("IGUI_TWR_Will_hide"), "that hides")
hero.order = { kind = "hold", backAt = now, after = { kind = "clear" } } check(shown():find("TaskWaits"), "that waits")
hero.order = { kind = "clear", stage = "approach" } check(shown():find("TaskApproach"), "that goes to a house")
hero.order = { kind = "clear", stage = "rooms", look = { rooms = 3 } } check(shown():find("TaskRooms"), "that is in one")
hero.threat = { list = { { x = 9, y = 9 } }, danger = 2, courage = 1 } check(shown():find("IGUI_TWR_Zombies"), "with a zombie after it") hero.threat = nil
P.hold(hero)
overhead = nil fire("OnPreUIDraw") check(overhead:find("Ann Lee") and overhead:find("IGUI_TWR_State_"), "its name above its head")
press("Labels") overhead = nil fire("OnPreUIDraw") check(not overhead, "or not") press("Labels")
local far = player.x player.x = hero.body.x + 20 press("GoTo") check(P.distance(hero.body, player.x, player.y) < 5, "to it") player.x, player.y = far, 0.5
local worn = w.chosen.body.hand
press("Wear") check(worn.left == 1, "its weapon is nearly done") press("Wear") check(worn.broken, "and broken")
press("Remove") check(#T.people == 0, "removed")
now = now + 1000 w:prerender() w:render()
ISContextMenu = { getNew = function() return { addOption = function(_, _, a, f, b) options = (options or 0) + 1 return {} end } end }
fire("OnFillWorldObjectContextMenu", 0, { addOption = function() return {} end, addSubMenu = function() end }, { { getSquare = function() return square(4, 4, 0) end } }, false)
check(options == 3, "the menu")
npc = P.spawn(square(4, 4, 0)) P.spawn(square(5, 4, 0)) options = 0
fire("OnFillWorldObjectContextMenu", 0, { addOption = function() return {} end, addSubMenu = function() end }, { { getSquare = function() return square(4, 4, 0) end } }, false)
check(options == 5, "come here, and the other one to choose: " .. options)
T.choose(npc) check(w.chosen == npc, "chosen in the world")
for i = #T.people, 1, -1 do P.remove(T.people[i], "test") end
fire("OnKeyPressed", 37)
check(not w:getIsVisible(), "the window closes")

-- How long it has been going on: by the days, or as the sandbox says
local S, D = T.Stage, T.Wardrobe
for days, stage in pairs({ [0] = 1, [29] = 1, [30] = 2, [89] = 2, [90] = 3, [364] = 3, [365] = 4, [2000] = 4 }) do
    age = days
    local now_, byDays = S.now()
    check(now_ == stage and byDays, "day " .. days .. " is stage " .. tostring(now_))
end
for option = 2, 5 do
    stageOption = option
    local now_, byDays = S.now()
    check(now_ == option - 1 and not byDays, "the sandbox says stage " .. option - 1)
end
stageOption, age = 1, 20
for option, level in pairs({ 1, 3, 5 }) do skillOption = option check(S.level({ 3, 3 }) == level and S.fitness({ 5, 5 }) == 3 + option, "weaker and stronger") end
skillOption = 2
-- Nobody looks like the one before, and the longer it lasts, the more is home-made and the fewer have a gun
D.only = nil
local made, armoured, times, kinds = {}, {}, {}, {}
for stage = 1, 4 do
    local seen, things, same, lastPasts = {}, {}, 0, {}
    made[stage], armoured[stage], times[stage], kinds[stage] = 0, 0, 0, 0
    for i = 1, 300 do
        local plan = D.choose(stage, 15)
        local all = plan.past .. " " .. tostring(plan.outfit) .. " " .. table.concat(plan.clothes, " ")
        if seen[all] then same = same + 1 end
        seen[all] = true
        check(not lastPasts[plan.past] and (stage > 2 or plan.past ~= "trapper" and plan.past ~= "scavenger"), "nobody of the kind was here lately")
        lastPasts[plan.past] = i
        for past, at in pairs(lastPasts) do if i - at >= D.LATELY_PASTS - 1 then lastPasts[past] = nil end end
        for _, name in ipairs(plan.clothes) do things[name] = true end
        if plan.made then made[stage] = made[stage] + 1 end
        if plan.armour then armoured[stage] = armoured[stage] + 1 end
        times[stage] = times[stage] + plan.times
        check(#plan.hand > 0 and #plan.belt > 0 and #plan.guns > 0 and #plan.food > 0 and #plan.rags > 0 and #plan.holsters > 0 and plan.mark, "has all it needs")
    end
    for _ in pairs(things) do kinds[stage] = kinds[stage] + 1 end
    check(same <= 3 and kinds[stage] > 200, "no two alike: " .. same .. " of 300 twice, " .. kinds[stage] .. " different pieces")
    check(stage == 1 or made[stage] > made[stage - 1] and armoured[stage] > armoured[stage - 1] and times[stage] < times[stage - 1], "stage " .. stage .. " differs")
end
-- Everybody can be made, and is who they were after a load
local troubles = J.problems
for _, past in ipairs(D.ORDER) do
    D.only = past
    for stage = 1, 4 do
        stageOption = stage + 1
        local one = P.spawn(square(3, 3, 0))
        check(one.past == past and one.outfit and one.body.hand and one.body:getWornItems():size() > 0, "a " .. past)
        P.remove(one, "test")
    end
end
check(J.problems == troubles and not journal("ERROR could not equip"), "without trouble")
stageOption, D.only = 1, "fisherman"
P.spawn(square(3, 3, 0)) restart()
check(#T.people == 1 and T.people[1].past == "fisherman", "a fisherman after a load too")
P.remove(T.people[1], "test") D.only = nil
-- The row to look at
player.x, player.y = 30.5, 30.5
check(T.Lineup.click() and not T.Scene.start() and not T.Eyes.start() and not T.SelfTest.start() and not T.Bench.start() and T.Quiet.on, "a row")
for stage = 1, 4 do
    check(until_(function() return #T.people == T.Lineup.MANY end, 300) and journal("lineup: stage " .. stage), "stage " .. stage .. " in a row")
    local at, near = {}, 0
    for _, one in ipairs(T.people) do
        local key = math.floor(one.body.x) .. "," .. math.floor(one.body.y)
        check(not at[key] and one.test and one.past, "side by side") at[key] = true
        near = math.max(near, P.distance(one.body, player.x, player.y))
    end
    check(near < 8 and spoken:find("^IGUI_TWR_Past_") and not T.Stage.force, "close by, and say who they were")
    T.Lineup.click()
end
check(not T.Lineup.running and #T.people == 0 and not T.Quiet.on and journal("LINEUP done, all stages shown"), "and all are gone")
fire("OnSave") check(#disk == 0, "none is saved")
player.x, player.y = 0.5, 0.5

----- through a house, room by room -----
local C = T.Clear
local function inner() return { IsOpen = function(d) return d.open == true end, isLocked = function(d) return d.locked == true end, isLockedByKey = function(d) return d.locked == true end,
    setLocked = function(d, on) d.locked = on end, setLockedByKey = function() end } end
local function plan()
    rooms = { { name = "hall", x = 102, y = 20, corner = 101 }, { name = "kitchen", x = 106, y = 20, door = inner(), near = 104 }, { name = "bedroom", x = 102, y = 26, corner = 120 } }
    player.stale = nil
    for _, d in ipairs({ "open", "locked", "broken" }) do door[d] = nil end
    window.open, window.smashed, jammed, noise, wits, blind, beaten, wedged, zombies, doors = nil, nil, nil, nil, true, true, nil, nil, {}, true
    return rooms
end
local function sent(x, y)
    for i = #T.people, 1, -1 do P.remove(T.people[i], "test") end
    player.x, player.y = 90.5, 20.5
    local one = P.spawn(square(x or 90, y or 20, 0))
    one.test, one.wits, one.nerve = true, true, 1
    return one
end
local function ends(one, most) return until_(function() return one.lastHouse ~= nil end, most or 6000) end
plan()
local c = sent()
check(not C.begin(c, square(50, 20, 0), "test") and c.order.kind == "hold", "no house there")
huge = true local ok, why = C.begin(c, square(105, 20, 0), "test") huge = nil
check(not ok and why == "big", "too big for one")
P.setPace(c, "run")
check(C.begin(c, square(105, 20, 0), "test") and c.order.kind == "clear" and c.order.stage == "approach", "goes to the house")
check(until_(function() return c.state == "listening at the door" end, 2000) and not door.open and c.body.x < 100, "listens before it goes in")
check(until_(function() return c.state == "looking in" end, 400) and door.open and c.body.x < 100, "opens it and looks in from the threshold")
check(until_(function() return c.state == "looking round" end, 900) and c.body.x > 100 and not rooms[1].seen and c.pace == "walk", "inside it looks into the corners, at a walk")
check(until_(function() return c.order.gate and c.state == "listening at the door" end, 1500) and rooms[1].seen and not rooms[2].door.open, "before a shut door as well")
check(ends(c) and rooms[1].seen and rooms[2].seen and rooms[3].seen and c.lastHouse.seen == 3 and c.lastHouse.missed == "" and c.lastHouse.why == "the house is clear", "all rooms seen")
check(c.order.kind == "hold" and c.pace == "run" and journal("looked through: kitchen") and journal("the house is clear: 3 of 3 rooms"), "and says so")
-- A door that does not open: the rest, and what it has missed
plan()[2].door.stuck = true
c = sent() C.begin(c, square(105, 20, 0), "test")
check(ends(c) and c.lastHouse.seen == 2 and c.lastHouse.missed == "kitchen" and c.lastHouse.why == "I have seen what can be reached", "a locked room is left out: " .. tostring(c.lastHouse and c.lastHouse.why))
-- The front door is locked: by the window
plan() wedged, door.locked = true, true
rooms[2].door.open = true
c = sent(92, 14) C.begin(c, square(105, 20, 0), "test")
check(ends(c, 9000) and journal("no door lets me in: by a window then") and c.lastHouse.seen == 3 and window.open, "in by the window: " .. tostring(c.lastHouse and c.lastHouse.why))
-- ... or by another door, round the house and not through it
plan() door.stuck, door.locked, rear = true, true, inner()
rear.isLocked = function() return false end
c = sent() C.begin(c, square(105, 20, 0), "test")
check(until_(function() return around ~= nil end, 3000) and c.order.gate.near == square(99, 30, 0), "on to the other door")
check(until_(function() return c.body.x < 96 end, 400) and c.body.y > 22, "round the house")
check(ends(c, 6000) and c.lastHouse.seen == 3 and rear.open and not window.open and not door.open, "in by the other door: " .. tostring(c.lastHouse and c.lastHouse.why))
rear, door.stuck = nil, nil
-- No way in at all
plan() wedged, door.locked = true, true
window.isBarricaded = function() return true end
c = sent(92, 14) C.begin(c, square(105, 20, 0), "test")
check(ends(c, 9000) and c.lastHouse.why == "I do not get into this house" and c.lastHouse.left and c.order.kind == "hold", "no way in: " .. tostring(c.lastHouse and c.lastHouse.why))
window.isBarricaded = function() return false end
-- Somebody is in there: it fights, and goes on where it was
plan()
c = sent() C.begin(c, square(105, 20, 0), "test")
check(until_(function() return rooms[1].seen end, 3000), "in the hall")
local z = addZombiesInOutfit(c.body.x + 3, 21, 0):get(0)
check(until_(function() return c.order.kind == "fight" and c.order.foe == z end, 200) and c.order.before.kind == "clear", "fights the one it finds")
check(ends(c) and z:isDead() and c.lastHouse.seen == 3 and journal("back to the house: on with the rooms"), "then goes on with the rooms")
-- One that beats on a door does not come by itself: it goes up to it. And it does not stand about afterwards because there is another one
plan()
c = sent() C.begin(c, square(105, 20, 0), "test")
check(until_(function() return rooms[1].seen end, 3000), "in the hall, one beats on a door")
z = addZombiesInOutfit(c.body.x + 3.5, 21, 0):get(0) z.stuck, z.thumps, z.target = true, true, c.body
addZombiesInOutfit(114, 30, 0):get(0).thumps = true
local began = now
check(until_(function() return z:isDead() end, 700) and not journal("it does not come any nearer. 0 strikes"), "it goes up to it and ends it")
check(until_(function() return c.order.kind == "clear" end, 60) and ends(c) and c.lastHouse.seen == 3, "and goes on at once")
-- ... from further off too, where it would wait for one that comes
plan()
for _, busy in ipairs({ true, false }) do
    c = sent(106, 20) z = addZombiesInOutfit(110, 20, 0):get(0) z.stuck, z.thumps, z.target = true, busy, c.body
    tick(6) P.fight(c, z, "self-defence")
    local first = until_(function() return c.order.upTo == z end, busy and 20 or 400)
    check(first and until_(function() return z:isDead() end, 500) and journal("it is busy beating on something: up to it"), busy and "up to the busy one" or "up to a slow one as well, a little later")
    zombies = {}
end
-- At a window, the zombie behind it: it does not stand there for ever, but goes on with the house, and deals with it where it can
plan()
c = sent() C.begin(c, square(105, 20, 0), "test")
check(until_(function() return rooms[1].seen end, 3000), "in the hall, one behind a window")
z = addZombiesInOutfit(c.body.x + 2, c.body.y, 0):get(0) z.stuck, z.target, between = true, c.body, true
check(until_(function() return c.order.kind == "fight" end, 100), "sees it")
fenced = true
local seen = J.odd
check(until_(function() return c.order.kind == "clear" end, 800) and journal("I do not get at it from here"), "goes on with the house") fenced = false
tick(100) check(c.order.kind == "clear" and not journal("the next one, 2"), "without beginning again at once")
between = nil
check(until_(function() return z:isDead() end, 1500), "the way is free: an end of it")
check(ends(c) and c.lastHouse.seen == 3 and J.odd == seen, "and the house as well")
-- Too many: out the way it came in by, and back later
plan()
c = sent() C.begin(c, square(105, 20, 0), "test")
check(until_(function() return rooms[1].seen end, 3000), "in the hall again")
for i = 1, 6 do local one = addZombiesInOutfit(c.body.x + 6, 18 + i, 0):get(0) one.target, one.stuck = c.body, true end
check(until_(function() return c.order.kind == "flee" end, 200) and C.exit(c) == square(99, 20, 0), "too many: it runs, and knows the way out")
check(until_(function() return c.body.x < 100 end, 900), "out of the house")
for _, one in ipairs(zombies) do one.health = 0 end     -- somebody has dealt with them
zombies, player.x = {}, 62.5
check(until_(function() return c.order.kind == "clear" end, 6000) and journal("back to the house: in again"), "goes back when it is quiet")
check(ends(c, 9000) and c.lastHouse.seen == 3, "and finishes")
-- Hurt: leaves it at that, and goes out
plan()
c = sent() C.begin(c, square(105, 20, 0), "test")
check(until_(function() return rooms[1].seen end, 3000), "in the hall once more")
c.body.health = 20
check(ends(c, 200) and c.lastHouse.left and c.order.kind == "go" and c.order.x == 99, "hurt: out of here")
-- Steps in the house: it lets them come, and treads softly then
plan()
c = sent() C.begin(c, square(105, 20, 0), "test")
check(until_(function() return rooms[1].seen end, 3000), "in the hall")
noise = { x = 110, y = 20, gap = 4, what = "steps", inside = true }
check(until_(function() return c.state == "letting it come" end, 100) and not P.busy(c) and c.body.fx == 110, "lets it come")
check(until_(function() return c.pace == "sneak" end, 100) and until_(function() return c.state ~= "letting it come" end, 400), "but not for ever")
noise = nil
check(ends(c) and journal("all rooms seen, but there was somebody at 110,20: I have a look"), "has a look there at the end")
-- ... and meets the one it has missed
plan()
c = sent() C.begin(c, square(105, 20, 0), "test")
check(until_(function() return rooms[1].seen end, 3000), "in the hall")
noise = { x = 110, y = 20, gap = 4, what = "steps", inside = true } tick(60) noise = nil
z = addZombiesInOutfit(111, 20, 0):get(0) z.stuck, z.hidden = true, true
check(until_(function() return c.order.noise and c.order.noise.on end, 6000), "all rooms seen, one is left") z.hidden = nil
check(ends(c) and z:isDead() and c.lastHouse.why == "the house is clear", "finds it")
-- Two come slowly while it stands in the doorway: it goes up to them at once
plan()
c = sent() C.begin(c, square(105, 20, 0), "test")
check(until_(function() return rooms[1].seen end, 3000), "in the hall, two of them")
z = addZombiesInOutfit(c.body.x + 4.5, 20, 0):get(0) z.stuck, z.target = true, c.body
local z2 = addZombiesInOutfit(c.body.x + 4.5, 21, 0):get(0) z2.stuck, z2.target = true, c.body
began = now
check(until_(function() return c.order.upTo ~= nil end, 120) and now - began < 1500, "up to them without waiting")
check(ends(c) and z:isDead() and z2:isDead(), "both of them")
-- More behind the door than it dares
plan() blind = true
c = sent() C.begin(c, square(105, 20, 0), "test")
for i = 1, 6 do addZombiesInOutfit(103, 18 + i, 0):get(0).thumps = true end
check(ends(c, 3000) and c.lastHouse.why == "too many in there for me" and c.body.x < 100, "does not go in to all those")
-- The scene, by one click
plan() blind = true
for i = #T.people, 1, -1 do P.remove(T.people[i], "test") end
check(T.Sweep.start() and not T.Sweep.start() and not T.Scene.start() and not T.Eyes.start() and not T.Lineup.click() and not T.SelfTest.start() and not T.Bench.start() and #zombies == 3, "the scene")
check(until_(function() return not T.Sweep.running end, 15000) and journal("=== SWEEP done, it is through: the house is clear; rooms seen 3 of 3, missed: none; zombies 3"), "runs by itself: " .. tostring(T.Sweep.last))
check(#T.people == 0 and #zombies == 0 and not T.Quiet.on, "and leaves nothing behind")
plan() T.Sweep.start() tick(300) T.Sweep.stop() check(not T.Sweep.running and journal("SWEEP done, stopped"), "can be stopped")
doors = false check(not T.Sweep.start() and not T.Quiet.on, "no house, no scene") doors = true
check(T.Sweep.verdict == nil and not T.Quiet.busy(), "nothing to say about it")
-- Its kinds: a locked door, two floors, too many
plan() blind = true
check(not T.Sweep.start("locked") and not T.Quiet.on and journal("no house with two doors"), "two doors are needed")
rear = inner() rear.locked, door.open = true, true
check(T.Sweep.start("locked") and door.locked and not door.open and not rear.locked, "locked for the scene, and the other one not")
check(until_(function() return not T.Sweep.running end, 15000) and T.Sweep.verdict == "ok" and not door.locked and rear.open and not door.open and journal("SWEEP done, it is through: locked: the house is clear"), "in by the other one: " .. tostring(T.Sweep.last))
plan() T.Sweep.start("locked") T.Sweep.stop() check(not door.locked and not T.Sweep.verdict, "and open again when it is stopped") check(rear.locked, "the other one locked again") rear = nil
plan() check(not T.Sweep.start("floors") and journal("no house with a floor above"), "a floor above is needed")
upstairs = true check(T.Sweep.start("floors"), "two floors") local slept = { zombies[1], zombies[2] } T.Sweep.stop()
check(slept[1].useless == false and slept[2].useless == false, "never left asleep: the game uses them again")
plan() door.locked = true check(T.Sweep.start("floors") and not door.locked, "a locked one: the scene unlocks it") T.Sweep.stop() check(door.locked, "and locks it again")
door.locked, upstairs = nil, nil
-- A basement: it goes down when the rooms above are seen, and does not stay there
local function dug() plan() rooms[4] = { name = "storage", x = 110, y = 37, z = -1 } end
dug() c = sent() C.begin(c, square(105, 20, 0), "test") check(journal("4 rooms, 1 of them in the basement"), "knows that there is one")
check(until_(function() return c.body.z == -1 end, 8000) and rooms[3].seen and not c.lastHouse, "down when all above is seen")
check(ends(c) and c.lastHouse.seen == 4 and c.lastHouse.why == "the house is clear" and c.order.kind == "go", "that is the house as well")
check(until_(function() return c.order.kind == "hold" end, 4000) and c.body.z == 0 and c.body.x >= 100, "and up again, it does not stay down there")
c.order = { kind = "clear", building = "house", cellars = { cellar = true }, exit = square(99, 20, 0) } c.body.z = -1
check(C.exit(c) == c.order.exit, "from down there the way out is known too") P.remove(c, "test")
plan() check(not T.Sweep.start("cellar") and journal("no house with a basement"), "a basement is needed")
dug() blind, basement = true, true check(T.Sweep.start("cellar") and #zombies == T.Sweep.ZOMBIES and zombies[1]:getZ() == -1 and zombies[2]:getZ() == -1 and zombies[3]:getZ() == 0, "two of them down there")
for _, z in ipairs(zombies) do z.health = 0 end
check(until_(function() return not T.Sweep.running end, 20000) and T.Sweep.verdict == "ok" and journal("sweep: Down"), "the basement too: " .. tostring(T.Sweep.last))
squares["100,30,0"], huts, rear = nil, true, inner() rear.locked = true dug()
check(T.Sweep.start("cellar") and T.Sweep.running.front.door == door and not rear.locked, "the hut over the stairs is unlocked for the scene, and it does not begin there") T.Sweep.stop() check(rear.locked, "and locked again")
squares["100,30,0"], huts, rear, basement = nil, nil, nil, nil
plan() blind = nil check(T.Sweep.start("crowd") and #zombies == T.Sweep.CROWD, "a crowd: " .. #zombies)
local wakes = {} for i, z in ipairs(zombies) do wakes[i] = z check(z.useless, "asleep until it comes") end
check(until_(function() return not wakes[1].useless end, 4000) and T.gapTo(T.people[1].body, T.Sweep.running.front.outside) <= T.Sweep.WAKES and not door.open, "awake when it is at the door")
check(until_(function() return not T.Sweep.running end, 20000) and T.Sweep.verdict, "ends: " .. tostring(T.Sweep.last))
check(#T.people == 0 and #zombies == 0 and not T.Quiet.on, "and leaves nothing behind")
-- What it takes along: only what it lacks, from where such things are, and it is put to use
local L = T.Loot
local function cupboard(type, room, x, y, ...)
    local c = { class = "IsoObject", type = type, room = room, x = x, y = y, isLockedToCharacter = function(s) return s.locked == true end }
    c.box = box({}) c.box.holds, c.box.parent = { ... }, c
    table.insert(cupboards, c)
    return c
end
local function furnish()
    plan() cupboards = {}
    return cupboard("counter", "kitchen", 107, 18, "Base.Crisps", "Base.Crisps", "Base.Nail", "Base.Rotten", "Base.TinnedBeans"), cupboard("fridge", "kitchen", 108, 21, "Base.Apple", "Base.Apple", "Base.Apple"),
        cupboard("wardrobe", "bedroom", 103, 27, "Base.Bag_Schoolbag", "Base.Hat"), cupboard("medicine", "bathroom?", 101, 18, "Base.Bandage"), cupboard("toolcabinet", "hall", 103, 21, "Base.Crowbar", "Base.Fork")
end
local function looter(manner, past)
    local one = sent()
    for i = #one.body.things, 1, -1 do one.body:getInventory():Remove(one.body.things[i]) end
    one.body.hand, one.body.attached = nil, {}
    for i = #one.body.worn, 1, -1 do table.remove(one.body.worn, i) end
    local knife = one.body:getInventory():AddItem("Base.Handle") RemainNative.equip(one.body, knife)
    one.loots, one.manner, one.past, one.arms, one.guns, one.bindAt = true, manner, past, nil, nil, nil
    return one
end
local function has(one, kind) return one.body:getInventory():getItemCountRecurse("Base." .. kind) end
L.MESS = 0
local counter, fridge, wardrobe, medicine, tools = furnish()
c = looter("calm")
local item, lacks = nil, L.needs(c)
check(lacks.food > 1 and lacks.bandage == 1.5 and lacks.weapon == 2 and lacks.bag > 1 and lacks.ammo == 0, "knows what it lacks")
C.begin(c, square(105, 20, 0), "test")
check(c.order.manner == "calm" and journal("I search it at ease (told to). I lack: "), "says how and for what")
check(until_(function() return c.state == "searching" end, 3000) and tools.box.explored == nil and rooms[1].seen and not rooms[2].seen, "looks into the first cupboard as it goes")
check(until_(function() return tools.box.explored end, 400) and until_(function() return has(c, "Crowbar") == 1 end, 400) and has(c, "Fork") == 0, "takes the better weapon and no fork")
check(until_(function() return c.body.hand.kind == "Crowbar" end, 400) and journal("drawn: Crowbar"), "and has it in its hand at once")
check(ends(c, 15000) and c.lastHouse.seen == 3 and c.lastHouse.why == "the house is clear", "goes on through the house: " .. tostring(c.lastHouse and c.lastHouse.why))
check(c.body:getClothingItem_Back() and journal("on my back now: Bag_Schoolbag") and wardrobe.box.looted, "has put on the bag")
check(has(c, "Apple") == 3 and not counter.box.explored, "enough to eat: the next one is left alone")
item = L.pick(c, box({ instanceItem("Base.Rotten"), instanceItem("Base.TinnedBeans"), instanceItem("Base.Nail") })) check(not item, "nothing that is no good")
check(not medicine.box.explored and c.lastLoot.opens == 3 and #c.lastLoot.took == 5, "knows nothing of what it has not seen: " .. c.lastLoot.opens .. ", " .. table.concat(c.lastLoot.took, " "))
check(c.looted["100,10"] and overlays and journal("searched the house at ease: 3 cupboards, took "), "and remembers the house")
check(L.putBack(c) == 5 and #tools.box.things == 2 and #fridge.box.things == 3 and #c.body.things == 1 and not c.body:getClothingItem_Back(), "for a scene all goes back: " .. #c.body.things)
-- Nothing lacking: the cupboards are left alone
furnish() c = looter("calm")
for _, name in ipairs({ "Crowbar", "Machete", "Crisps", "Crisps", "Crisps", "Bandage", "Bandage", "Bandage", "Pistol" }) do c.body:getInventory():AddItem("Base." .. name) end
RemainNative.putOn(c.body, instanceItem("Base.Bag_Schoolbag")) RemainNative.equip(c.body, c.body.things[2])
for _ = 1, 30 do c.body:getInventory():AddItem("Base.Bullets9mm") end
check(L.needs(c).ammo == 2 and select(2, L.pick(c, box({ instanceItem("Base.9mmClip") }))) == "ammo", "rounds without a magazine are of no use")
for _, i in ipairs(c.body.things) do if i.kind == "Pistol" then i.clip = true end end
lacks = L.most(c) check(lacks < 0.5 and not (L.pick(c, box({ instanceItem("Base.Hammer"), instanceItem("Base.Bag_Small"), instanceItem("Base.Hat") }))), "has all it needs: " .. lacks)
check(L.pick(c, box({ instanceItem("Base.Bag_Big") })) and not L.pick(c, box({ instanceItem("Base.Pistol") })), "a bigger bag is always welcome, a second gun is not")
C.begin(c, square(105, 20, 0), "test")
check(ends(c, 9000) and c.lastLoot.opens == 0 and journal("put down Handle: I have better"), "opens none, and leaves its worst weapon behind: " .. c.lastLoot.opens)
-- What does not fit stays where it is
c = looter("calm") burden = 7.95
local kind, heavy item, kind, heavy = L.pick(c, box({ instanceItem("Base.Machete") })) check(not item and heavy, "too heavy") burden = nil
item, kind = L.pick(c, box({ instanceItem("Base.Fork"), instanceItem("Base.Bandage"), instanceItem("Base.Machete") })) check(item:getType() == "Machete" and kind == "weapon", "what it needs most comes first")
-- What one was before: a medic looks for medicine as well, others leave it
check(not L.pick(c, box({ instanceItem("Base.Pills") }))) c.past = "medic" item, kind = L.pick(c, box({ instanceItem("Base.Pills") })) check(kind == "medicine", "a medic takes the pills")
-- Rounds: a box for its own gun and no other, unpacked at once
c = looter("calm") local gun = T.Look.giveGun(c, "Base.Pistol") gun.rounds = 2
for i = #c.body.things, 1, -1 do if c.body.things[i].kind == "9mmClip" or c.body.things[i].kind == "Bullets9mm" then c.body:getInventory():Remove(c.body.things[i]) end end
check(L.needs(c).ammo == 2, "no rounds left")
item, kind = L.pick(c, box({ instanceItem("Base.ShotgunShellsBox"), instanceItem("Base.Bullets9mmBox") })) check(item:getType() == "Bullets9mmBox" and kind == "ammo", "its own rounds")
c.body:getInventory():AddItem(item)
check(until_(function() return journal("unpacked Bullets9mmBox: 50 rounds") end, 600) and has(c, "Bullets9mmBox") == 0 and has(c, "Bullets9mm") > 20, "unpacks them, without being told to")
-- Hungry: it eats what it carries
c = looter("calm") c.body:getInventory():AddItem("Base.Apple") c.body:getInventory():AddItem("Base.BeefJerky") c.body:getModData().hunger = 0.3
check(until_(function() return c.state == "eating" end, 600) and until_(function() return c.body.ate == 1 end, 600) and has(c, "BeefJerky") == 0 and has(c, "Apple") == 1, "eats, the best first")
-- A bigger bag: all moves over, the old one stays there
c = looter("calm") RemainNative.putOn(c.body, instanceItem("Base.Bag_Small")) c.body:getClothingItem_Back():getInventory():AddItem("Base.Apple") c.body:getInventory():AddItem("Base.Bag_Big")
check(until_(function() return c.body:getClothingItem_Back().kind == "Bag_Big" end, 600) and c.body:getClothingItem_Back():getInventory():getItemCountRecurse("Base.Apple") == 1 and journal("1 things moved over. Bag_Small stays here"), "changes the bag")
-- On guard: all rooms first, the weapon raised from room to room, then the cupboards
counter, fridge, wardrobe, medicine, tools = furnish()
c = looter("ready") C.begin(c, square(105, 20, 0), "test")
check(until_(function() return c.state == "listening at the door" end, 2000) and until_(function() return c.body.guards end, 50), "the weapon raised at the door")
check(until_(function() return c.state == "going with the weapon raised" and c.body.x > 100 end, 2500) and c.body.creeps, "and in the house")
check(until_(function() return c.order.look.left == 0 end, 9000) and c.order.opens == 0 and c.order.crept > 1, "no cupboard before all rooms are seen")
check(ends(c, 15000) and c.lastLoot.opens == 3 and not c.body.guards, "then the cupboards: " .. c.lastLoot.opens)
-- Where that does not work it walks
furnish() stairway = true c = looter("ready") C.begin(c, square(105, 20, 0), "test") check(ends(c, 15000) and c.lastHouse.seen == 3, "stairs: as usual") stairway = nil
furnish() heavyFeet = true c = looter("ready") C.begin(c, square(105, 20, 0), "test") check(ends(c, 15000) and c.lastHouse.seen == 3 and journal("I do not get on like this, the weapon down"), "held up: as usual") heavyFeet = nil
-- Crouched all the way
furnish() c = looter("sneak") C.begin(c, square(105, 20, 0), "test")
check(until_(function() return rooms[1].seen end, 3000) and c.pace == "sneak" and ends(c, 20000) and c.lastLoot.opens == 3, "crouched all the way")
-- A zombie while it is at a cupboard: first that, then back to it
counter, fridge, wardrobe, medicine, tools = furnish() blind = true c = looter("calm") C.begin(c, square(105, 20, 0), "test")
check(until_(function() return c.state == "searching" end, 3000), "at the cupboard")
noise = { x = 110, y = 20, gap = 4, what = "steps", inside = true }
check(until_(function() return c.state == "letting it come" end, 100) and not P.busy(c) and journal("I leave the cupboard: there is somebody") and c.order.manner == "ready" and journal("no more strolling about"), "steps: it turns round") noise = nil
z = addZombiesInOutfit(c.body.x + 3, 21, 0):get(0) z.target = c.body
check(until_(function() return c.order.kind == "fight" end, 200) and until_(function() return z:isDead() end, 3000), "fights")
check(ends(c, 20000) and tools.box.explored and has(c, "Crowbar") == 1, "and sees to the cupboard afterwards")
-- No way to a cupboard: the others
furnish() c = looter("calm") C.begin(c, square(105, 20, 0), "test")
check(until_(function() return c.order.search end, 3000), "on its way to one") local s = c.order.search C.blocked(c, "test") check(c.order.opened[s.box] and not c.order.search and c.order.blocked == 0, "leaves it at that")
check(ends(c, 15000) and c.lastLoot.opens == 3, "the others")
-- One that throws things about
furnish() L.MESS = 100 c = looter("calm") C.begin(c, square(105, 20, 0), "test") check(ends(c, 15000) and journal("threw "), "leaves a mess") L.MESS = 0
-- Its manner is its own: by its nature, its past, its state
local function ways(one) local n = { calm = 0, ready = 0, sneak = 0 } for _ = 1, 200 do local m = L.manner(one) n[m] = n[m] + 1 end return n end
c = looter() local usual = ways(c) check(usual.calm > 20 and usual.ready > 20 and usual.sneak > 20, "all three")
c.nerve = 1.3 local bold = ways(c) c.nerve = 0.7 local shy = ways(c) check(bold.calm > shy.calm and shy.sneak > bold.sneak, "by nature")
c.nerve, c.past = 1, "soldier" check(ways(c).ready > usual.ready, "a soldier on guard") c.past = nil c.body.hand = nil c.body.things[1].box = nil table.remove(c.body.things, 1) check(ways(c).ready == 0, "not with empty hands")
c.body.health = 50 check(ways(c).sneak > usual.sneak, "hurt") c.body.health = 100
addZombiesInOutfit(92, 20, 0):get(0).thumps = true check(ways(c).calm == 0, "nobody strolls with them about") zombies = {}
-- By itself: nothing to do, something lacking, and a house near by. Not if it was told to stay, nor twice, nor where the player lives
furnish() lonely, wits = true, nil c = looter("calm") c.told = true L.GOES_MS = { 2000, 3000 }
tick(400) check(c.order.kind == "hold", "told to stay") c.told = nil
check(until_(function() return c.order.kind == "clear" end, 600) and journal("I need something: weapon. There is a house, 20 tiles away"), "goes by itself")
check(ends(c, 15000) and c.order.kind == "hold", "through it") c.lastHouse = nil
for i = #c.body.things, 1, -1 do c.body:getInventory():Remove(c.body.things[i]) end c.body.hand = nil
c.goesAt = 0 tick(600) check(c.order.kind == "hold" and L.most(c) >= 1, "but not twice")
c.looted = nil player.x, player.y = 105.5, 20.5 for _ = 1, L.HOME do fire("EveryTenMinutes") end player.x = 90.5
tick(600) check(c.order.kind == "hold" and modData.ThoseWhoRemain["100,10"] == L.HOME, "nor where the player lives")
modData.ThoseWhoRemain["100,10"] = nil check(until_(function() return c.order.kind == "clear" end, 600), "otherwise it would") lonely = nil
P.remove(c, "test") wits = true
-- Every door locked: no window is broken for a second weapon, but for something to eat it is, and there it comes back to the same house
furnish() lonely, wits = true, nil c = looter("calm") door.open, door.locked = false, true
local most, lacks = L.most, 1 L.most = function() return lacks, "weapon" end
check(until_(function() return c.order.kind == "clear" end, 600) and ends(c, 4000) and journal("locked, and I do not need it so badly") and not window.open and not window.smashed and c.looted["100,10"] == "shut", "leaves it: " .. tostring(c.lastHouse and c.lastHouse.why))
local wait = c.goesAt - P.now() check(wait > L.GOES_MS[2] and wait <= L.RESTS_MS[2], "a rest before the next one: " .. wait)
c.goesAt = 0 tick(50) check(c.order.kind == "hold", "not again for that")
lacks, c.goesAt, c.lastHouse = L.BREAKS, 0, nil
check(until_(function() return c.order.kind == "clear" end, 600) and until_(function() return window.open or window.smashed end, 6000), "in by the window for what it needs")
L.most, door.locked, lonely = most, nil, nil P.remove(c, "test") wits = true
-- Nobody lives on salt
c = looter("calm") check(not L.pick(c, box({ instanceItem("Base.Salt") })), "no spices") P.remove(c, "test")
-- What lies about: what it lacks it takes, nothing else, and not what it has thrown away itself
furnish() cupboards = {} for _, s in pairs(squares) do s.lying = {} end
c = looter("calm") local rag, fork, mine_ = square(107, 21, 0):AddWorldInventoryItem("Base.Bandage"), square(106, 22, 0):AddWorldInventoryItem("Base.Fork"), square(103, 21, 0):AddWorldInventoryItem("Base.Apple")
c.leftLying = { [mine_] = true } c.test = true
C.begin(c, square(105, 20, 0), "test") check(ends(c, 9000) and has(c, "Bandage") == 1 and not rag:getWorldItem() and journal("took Bandage from the floor in the kitchen, bandage"), "takes the bandage")
check(fork:getWorldItem() and mine_:getWorldItem() and has(c, "Fork") == 0 and has(c, "Apple") == 0, "and nothing else")
check(L.putBack(c) == 1 and rag:getWorldItem() and #square(107, 21, 0).lying == 1 and has(c, "Bandage") == 0, "a scene puts it back where it lay") P.remove(c, "test")
-- To the game cat treats are food
c = looter("calm") meals.CatTreats = 0.05 check(not L.pick(c, box({ instanceItem("Base.CatTreats") })), "no cat food") P.remove(c, "test")
-- The alarm goes off: out, and far away from there
local function gapOff(one) return P.distance(one.body, 105.5, 20.5) end
furnish() cupboards = {} T.Siren.all = {} alarmed = true c = looter("calm") c.nerve = 0.9 spoken = nil P.setPace(c, "walk")
C.begin(c, square(105, 20, 0), "test")
check(until_(function() return ringing end, 4000) and until_(function() return c.lastHouse end, 60) and c.lastHouse.why == "the alarm: out of here" and spoken == "IGUI_TWR_Say_Alarm", "out at once, and says why: " .. tostring(c.lastHouse and c.lastHouse.why))
check(c.order.kind == "go" and c.pace == "run", "at a run") c.test = nil fire("OnSave") check(disk[1].pace == "walk", "but that is not its pace for ever") c.test = true
check(until_(function() return c.order.kind == "hold" end, 4000) and gapOff(c) > T.Siren.NEAR and c.pace == "walk", "far away: " .. gapOff(c))
check(c.looted["100,10"] and #T.Siren.all == 1 and T.Siren.rings("house") and T.Siren.shuns("house") and T.Siren.shuns(nil, 110, 10) and not T.Siren.shuns(nil, 20, 20), "and knows the house")
-- Somebody else set it off: away from there as well, but not one that was told to stay, nor one further off
c.lastHouse = nil P.hold(c) c.body.x, c.body.y, c.told = 95.5, 20.5, true T.Siren.all, ringing = {}, 400
tick(100) check(c.order.kind == "hold" and journal("I hear the alarm of a house, 10 tiles away"), "told to stay") c.told = nil
tick(10) check(c.order.kind == "go" and journal("the alarm will call them all here: away"), "goes away")
check(until_(function() return c.order.kind == "hold" end, 4000) and gapOff(c) > T.Siren.NEAR, "far enough: " .. gapOff(c)) ringing = nil
c.body.x, c.body.y, T.Siren.all, ringing = 60.5, 20.5, {}, 20 tick(40) check(c.order.kind == "hold" and #T.Siren.all == 1, "only hears it") ringing = nil
-- Steps, shots and cars are no alarm
T.Siren.all = {} fire("OnWorldSound", 60, 20, 0, 600, 600, player) fire("OnWorldSound", 60, 20, 0, 150, 150, { class = "BaseVehicle" }) fire("OnWorldSound", 60, 20, 0, 600, 600, nil) check(#T.Siren.all == 0, "no alarm")
-- Good nerves, and something lacking: a last look
counter, fridge, wardrobe, medicine, tools = furnish() T.Siren.all = {} alarmed = true c = looter("calm") c.nerve = 1.15 C.begin(c, square(105, 20, 0), "test")
check(until_(function() return ringing end, 4000) and until_(function() return spoken == "IGUI_TWR_Say_AlarmLast" end, 30) and c.order.manner == "hurry", "one more look")
check(ends(c, 800) and c.lastHouse.why == "the alarm: out of here" and journal("searched the house in haste"), "and then out: " .. tostring(c.lastHouse and c.lastHouse.why))
check(until_(function() return c.order.kind == "hold" and gapOff(c) > T.Siren.NEAR end, 6000) and journal("gave up: no way there") and journal("order: run to 99,20,0"), "no way from in there: by the door, and then away") ringing = nil
-- It does not go to look for things where one has rung
furnish() lonely, wits = true, nil c = looter("calm") c.goesAt = 0 tick(300) check(c.order.kind == "hold", "keeps away from there")
T.Siren.all = {} c.goesAt = 0 check(until_(function() return c.order.kind == "clear" end, 600), "otherwise it would go") lonely, wits = nil, true P.remove(c, "test")
-- Driven out by more than it dares to take on: it does not go back in to them
plan() c = sent() C.begin(c, square(105, 20, 0), "test") tick(5) local was_ = c.order
local five = {} for i = 1, 5 do five[i] = addZombiesInOutfit(150, 150 + i, 0):get(0) end
c.threat = { list = {}, danger = 5, courage = 3 } for i, z_ in ipairs(five) do c.threat.list[i] = { z = z_, stands = true, speed = 3 } end
P.flee(c, P.now(), "test") check(T.Head.outnumbered(c) == 5, "five are too many") for i = 1, 3 do five[i].health = 0 end check(not T.Head.outnumbered(c), "two are not") for i = 1, 3 do five[i].health = 100 end
c.threat = nil P.calm(c, P.now()) check(c.order.after == was_, "waits for things to calm down")
check(until_(function() return c.lastHouse end, 900) and c.lastHouse.why:find("^there are still 5 of them") and c.order.kind == "hold" and not c.order.after, "does not go back: " .. tostring(c.lastHouse and c.lastHouse.why)) zombies = {} P.remove(c, "test")
-- The scene with the alarm; without electricity there is none
furnish() T.Siren.all = {} check(T.Rummage.start("alarm") and not alarmed, "the scene with the alarm")
check(until_(function() return not T.Rummage.running end, 25000) and T.Rummage.verdict == "ok" and journal("rummage: Rings"), "gets away: " .. tostring(T.Rummage.last)) check(not alarmed and not ringing, "silent")
powerless = true check(not T.Rummage.start("alarm") and not T.Quiet.on and journal("no electricity, so no alarm"), "no power") powerless = nil
furnish() alarmed = true T.Rummage.start("calm") check(not alarmed, "no alarm in the other scenes") T.Rummage.stop() check(alarmed, "but afterwards") alarmed = nil T.Siren.all = {}
-- The scene in its three kinds, and all is as before
for _, manner in ipairs(L.MANNERS) do
    counter, fridge, wardrobe, medicine, tools = furnish() medicine.room = "hall"
    for _, s in pairs(squares) do s.lying = {} end
    for i = #T.people, 1, -1 do P.remove(T.people[i], "test") end
    check(T.Rummage.start(manner) and not T.Rummage.start(manner) and not T.Sweep.start(), "the scene, " .. manner)
    check(until_(function() return not T.Rummage.running end, 25000) and T.Rummage.verdict == "ok", "finds what is hidden: " .. tostring(T.Rummage.last))
    check(T.Rummage.last:find("found 5 of 5"), "and what lies in the open: " .. T.Rummage.last)
    check(#T.people == 0 and not T.Quiet.on and #tools.box.things == 2 and #wardrobe.box.things == 2 and #medicine.box.things == 1 and (#counter.box.things == 5 or not counter.box.explored), "and all is back where it was")
    for _, s in pairs(squares) do check(#s.lying == 0, "nothing lies about") end
end
furnish() T.Rummage.start("calm") tick(300) T.Rummage.stop() check(not T.Rummage.running and not T.Rummage.verdict and journal("RUMMAGE done, stopped"), "can be stopped")
cupboards = {} plan() T.Rummage.start("calm") check(until_(function() return not T.Rummage.running end, 1000) and journal("there are no cupboards in this house") and T.Rummage.verdict == "look", "a house without cupboards")
furnish()
-- The dead. Somebody with these things on him lies there
local R = T.Remains
R.off = nil
local function falls(x, y, class, worn, ...)
    local b = newBody(x, y, 0) b.class = class or "IsoPlayer"
    for _, name in ipairs({ ... }) do b:getInventory():AddItem(name) end
    if worn then b.worn[1] = b:getInventory():AddItem(worn) end
    square(x, y, 0).corpse = corpse(b)
    return square(x, y, 0).corpse, b
end
local function holdsOf(dead) local all = "" for _, item in ipairs(dead:getContainer().things) do all = all .. item.kind .. " " end return all end
local function grounds() for _, s in pairs(squares) do s.corpse, s.lying = nil, {} end zombies, blind = {}, true for i = #T.people, 1, -1 do P.remove(T.people[i], "test") end end
local function stander(x, y)
    grounds() plan() local one = looter("calm") one.goesAt = math.huge
    one.body.x, one.body.y = x + 0.5, y + 0.5 P.hold(one) one.body.fx, one.body.fy = x + 10, y + 0.5
    return one
end
-- A stranger: for what it lacks, once, and the rest stays
c = stander(70, 20)
local one = falls(76, 20, nil, nil, "Base.Crisps", "Base.Bandage", "Base.Nail", "Base.Fork")
check(until_(function() return c.order.kind == "strip" end, 300) and journal("a dead body, and I lack something: weapon"), "goes to a dead body")
w = T.DebugWindow check(c.order.before == nil and c.order.dead.name == "Bob Roe", "nothing to go on with")
check(until_(function() return c.order.kind == "hold" end, 3000) and has(c, "Crisps") == 1 and has(c, "Bandage") == 1 and journal("took Crisps from the body of Bob Roe in the open, food"), "takes what it lacks")
check(holdsOf(one) == "Nail Fork " and R.searched(c, one) and journal("done with the body of Bob Roe, nothing more of use: took "), "and no more: " .. holdsOf(one))
check(until_(function() return not c.turns end, 1000), "looks round for others") tick(600) check(c.order.kind == "hold" and c.lastStrip.why == "nothing more of use", "once is enough")
-- Nothing lacking, or somebody about: it is left alone
c = stander(70, 20) falls(76, 20, nil, nil, "Base.Crisps")
for _, name in ipairs({ "Crowbar", "HuntingKnife", "Bandage", "Bandage", "Bandage", "Crisps", "Crisps", "Crisps" }) do c.body:getInventory():AddItem("Base." .. name) end
RemainNative.putOn(c.body, c.body:getInventory():AddItem("Base.Bag_Schoolbag")) c.past = nil
for _, item in ipairs(c.body.things) do if item.kind == "Crowbar" then RemainNative.equip(c.body, item) end end
tick(900) check(c.order.kind == "hold" and not c.lastStrip, "lacks nothing")
c = stander(70, 20) falls(76, 20, nil, nil, "Base.Crisps") local noisy = addZombiesInOutfit(75, 26, 0):get(0) noisy.thumps, noisy.useless, noisy.hidden = true, true, true
tick(900) check(c.order.kind == "hold", "not while there is one about") noisy.thumps = nil
check(until_(function() return c.order.kind == "strip" end, 300), "but when it is quiet") noisy.thumps = true
check(until_(function() return c.order.kind == "hold" end, 300) and journal("there is somebody about: took nothing"), "and leaves it") noisy.thumps = nil
tick(300) check(c.order.kind == "hold", "not at once again") check(until_(function() return c.order.kind == "strip" end, 4000), "later")
-- Zombies: only for what is to be seen on them
c = stander(70, 20) one = falls(76, 20, "IsoZombie", nil, "Base.Crisps", "Base.Axe") tick(900) check(c.order.kind == "hold", "knows nothing of what a zombie has in its pockets")
c = stander(70, 20) one = falls(76, 20, "IsoZombie", "Base.Bag_Schoolbag", "Base.Nail") one:getContainer().explored, one:getContainer().holds = false, { "Base.Crisps" }
check(until_(function() return c.lastStrip end, 4000) and journal("a dead zombie has a Bag_Schoolbag on it: for bag") and c.body:getClothingItem_Back() and has(c, "Crisps") == 1, "but a bag is to be seen: " .. table.concat(c.lastStrip.took, " "))
check(journal("took Bag_Schoolbag from the body of a zombie in the "), "says so")
-- A gun that turns out to be empty stays there
c = stander(70, 20) one = falls(76, 20, "IsoZombie") one.around[1] = one:getContainer():AddItem("Base.Pistol")
check(until_(function() return c.lastStrip end, 4000) and journal("a dead zombie has a Pistol on it: for gun") and has(c, "Pistol") == 0, "an empty gun is no good")
-- Whom it has killed: on the way somewhere, and then it goes on. What was in his hands lies beside him; the heavy things stay
for _, kind in ipairs({ "go", "clear" }) do
    drops = true c = stander(70, 20)
    local dead, him = falls(72, 20, nil, "Base.Bag_Schoolbag")
    square(72, 20, 0).corpse = nil him.hand = him:getInventory():AddItem("Base.Axe")
    local sack = him.worn[1] for _, name in ipairs({ "Base.Crisps", "Base.Bandage", "Base.Brick" }) do sack:getInventory():AddItem(name) end
    local goal
    if kind == "go" then P.go(c, square(70, 35, 0)) else C.begin(c, square(105, 20, 0), "test") end
    goal = c.order
    check(P.fight(c, him, "my own will") and c.order.before == goal, "fights him on its way")
    him.health = 0 square(72, 20, 0).corpse = corpse(him)
    check(until_(function() return c.order.kind == "hold" end, 300) and c.order.after == goal and c.spoils, "stays for his things")
    check(until_(function() return c.order.kind == "strip" end, 600) and c.order.mine and journal("I go through the things of Bob Roe"), "goes through them")
    check(until_(function() return c.order.kind ~= "strip" end, 4000) and c.body.hand.kind == "Axe" and c.body:getClothingItem_Back() == sack, "has his axe and his backpack: " .. c.body.hand.kind)
    check(has(c, "Crisps") == 1 and has(c, "Bandage") == 1 and has(c, "Brick") == 0 and holdsOf(square(72, 20, 0).corpse) == "Brick " and journal("1 things out of the Bag_Schoolbag stay here"), "but not the heavy thing: " .. holdsOf(square(72, 20, 0).corpse))
    check(c.order.kind == kind and not c.spoils, "and goes on: " .. c.order.kind) drops = nil
end
-- He is gone, or it cannot get there
c = stander(70, 20) falls(76, 20, nil, nil, "Base.Crisps") check(until_(function() return c.order.kind == "strip" end, 300), "sees him") square(76, 20, 0).corpse = nil
check(until_(function() return c.order.kind == "hold" end, 50) and journal("it is gone: took nothing"), "somebody else took him away")
c = stander(70, 20) one = falls(76, 20, nil, nil, "Base.Crisps") fenced = true
check(until_(function() return c.lastStrip end, 6000) and R.searched(c, one), "no way there: " .. tostring(c.lastStrip and c.lastStrip.why)) fenced = nil
-- Struck while it is at it
c = stander(70, 20) falls(76, 20, nil, nil, "Base.Crisps") until_(function() return c.state == "searching" end, 1000)
c.struckBy = player player.x, player.y = 77.5, 20.5 tick(20) check(c.order.kind == "fight" and not c.order.before, "fights back") P.hold(c)
-- The scene
grounds() plan() drops = true local hadCorpses = corpses corpses, player.x, player.y = true, 60.5, 20.5
check(T.Fallen.start() and not T.Fallen.start() and not T.Rummage.start("calm"), "the scene with the dead")
check(until_(function() return not T.Fallen.running end, 15000) and T.Fallen.verdict == "ok", "takes the right things: " .. tostring(T.Fallen.last))
for _, s in pairs(squares) do check(#s.lying == 0 and not s.corpse, "nothing lies about") end
check(#T.people == 0 and not T.Quiet.on and #zombies == 0, "all gone")
T.Fallen.start() tick(100) T.Fallen.stop() check(not T.Fallen.running and not T.Fallen.verdict and journal("FALLEN done, stopped") and #T.people == 0, "can be stopped")
walled = true check(not T.Fallen.start() and journal("fallen: no room for it here") and #T.people == 0 and not T.Quiet.on, "no room") walled = nil
grounds() drops, corpses = nil, hadCorpses
furnish()
-- All of them, one after the other, and nobody sits by
plan() blind, wits, upstairs, rear, corpses, basement = true, true, true, inner(), true, true
player.x, player.y, P.FAR_TILES = 60.5, 20.5, 68
check(T.Checks.all() and not T.Checks.click("Eyes"), "all of them")
tick(600) check(T.Quiet.busy() == "SelfTest" and not T.Checks.click("Scene"), "the first one")
local was
check(until_(function()
    if T.Checks.now ~= was then was, rooms[2].door.open, door.open, rear.open = T.Checks.now, nil, nil, nil end
    return not T.Checks.queue
end, 120000), "come to an end: " .. tostring(T.Quiet.busy()))
check(journal("=== ALL CHECKS done: ") and journal("CHECK Sweep: ") and journal("CHECK SweepLocked: ok") and journal("CHECK Bench: ok"), "with a summary")
for _, check_ in ipairs(T.Checks.LIST) do check(not check_.alone == not T.Checks.results[check_.key], check_.key .. " was held, or is for the player") end
check(math.floor(player.x) == 60 and #T.people == 0 and #zombies == 0 and not T.Quiet.on, "and the player is back where it began")
T.Checks.all() tick(600) T.Checks.all() check(not T.Checks.queue and not T.Quiet.busy() and journal("=== ALL CHECKS stopped"), "can be stopped")
plan() rear, upstairs, corpses, basement, P.FAR_TILES = nil, nil, nil, nil, 45
-- The eye on them: what is strange is said once, and what is not strange is not
local O = T.Watch
local function odd() local n = J.odd return function() return J.odd - n end end
c = sent(20, 20) player.x, player.y, wits, blind = 21.5, 20.5, nil, nil
local found = odd()
c.order = { kind = "hold", backAt = now * 10, after = { kind = "clear" } }
local clock = P.now()
for i = 1, 80 do O.look(c, clock + i * 500) end
check(found() == 1 and journal("ODD it has been waiting for"), "waits too long, said once: " .. found())
found = odd() c.odd, c.watch = nil, nil c.order = { kind = "flee" }
for i = 1, 45 do O.look(c, clock + i * 500) end check(found() == 1 and journal("ODD it stands about"), "stands about on the run")
found = odd() c.odd, c.watch = nil, nil
for i = 1, 90 do c.body.x = 20 + i * 0.3 O.look(c, clock + i * 500) end check(found() == 0, "but not while it gets on") c.body.x = 20.5
found = odd() c.odd, c.watch = nil, nil c.order = { kind = "hold" }
for i = 1, 12 do c.threat = { list = { { x = 21, y = 20, at = clock + i * 500, stands = true } }, danger = 1, courage = 2 } O.look(c, clock + i * 500) end
check(found() == 1 and journal("ODD a zombie stands next to it"), "does nothing about one next to it") c.threat = nil
found = odd() c.odd, c.watch = nil, nil
for i = 1, 20 do c.order = { kind = i % 2 == 0 and "hold" or "flee" } O.look(c, clock + i * 500) end check(found() == 1 and journal("ODD it cannot make up its mind"), "cannot make up its mind")
found = odd() c.odd, c.watch, c.state = nil, nil, "fighting" c.order = { kind = "fight", name = "one", foe = newBody(22, 20, 0) }
for i = 1, 30 do O.look(c, clock + i * 500) end check(found() == 1 and journal("ODD neither of them strikes or moves"), "a fight without blows")
found = odd() c.odd, c.watch, c.wits = nil, nil, nil
for i = 1, 30 do O.look(c, clock + i * 500) end check(found() == 1, "in the self-test too") c.wits = true
found = odd() c.odd, c.watch = nil, nil c.order = { kind = "clear", stage = "rooms", look = { rooms = 2 } }
for i = 1, 200 do c.body.x = 20 + i % 5 * 2 O.look(c, clock + i * 500) end check(found() == 1 and journal("ODD no room more for"), "goes round in a house for nothing")
found = odd() c.odd, c.watch, c.wits = nil, nil, nil c.order = { kind = "flee" }
for i = 1, 90 do O.look(c, clock + i * 500) end check(found() == 0, "not in the self-test") P.hold(c)
plan() for i = #T.people, 1, -1 do P.remove(T.people[i], "test") end
-- Saved on the way: it stays where it is after a load
plan()
c = sent() c.test = nil C.begin(c, square(105, 20, 0), "test") tick(200)
restart()
check(#T.people == 1 and T.people[1].order.kind == "hold", "after a load it has given that up")
P.remove(T.people[1], "test")
plan() wits, blind, doors, player.x, player.y = nil, nil, nil, 0.5, 0.5

-- Words for all of it
for state in pairs(states) do getTextOrNull("IGUI_TWR_State_" .. state:gsub("[^%w]", "_")) end
local lacking = {}
for key in pairs(untranslated) do if not key:find("^IGUI_TWR_Tip_") then table.insert(lacking, key) end end
check(#lacking == 0, "no text: " .. table.concat(lacking, ", "))
-- Another floor is one with another number, above or below; the cellar has a line of its own
check(T.Seen.seen.Stairs and T.Seen.seen.Cellar, "the basement counts") T.Seen.seen.Stairs, T.Seen.seen.Cellar = nil, nil
c = sent() T.note(c, string.format("to the %s, %d,%d,%d", "bedroom", 105, 20, 0)) check(not T.Seen.seen.Stairs, "the same floor")
T.note(c, string.format("to the %s, %d,%d,%d", "bedroom", 105, 20, 1)) check(T.Seen.seen.Stairs and not T.Seen.seen.Cellar, "another floor") T.note(c, "to the storage, 105,20,-1") check(T.Seen.seen.Cellar, "a basement") P.remove(c, "test")
-- The list of what has been seen listens to words of the journal: each of them must still be said somewhere
local unheard = {}
for _, item in ipairs(T.Seen.ITEMS) do if not T.Seen.seen[item.key] then table.insert(unheard, item.key) end end
check(#unheard == 0, "never heard: " .. table.concat(unheard, ", "))
local keys = T.Seen.count() restart() check(T.Seen.count() == keys and T.Seen.seen.Door and files["seen.txt"]:find("Door %d+ "), "and is there after a load")

done = tests .. " checks of the hands, the save, the self-test, the measurement and the window"
