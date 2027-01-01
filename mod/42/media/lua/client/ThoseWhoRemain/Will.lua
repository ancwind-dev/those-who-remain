-- What an NPC wants of somebody it sees, the player above all: follow them, attack, hide, get away, or leave them be.
-- No dice. It weighs what anybody could see: what they have in their hands and on their back, whether they look its way, whether
-- zombies keep them busy; against that its own weapon, skill, wounds, breath and nature. It wants what they carry, unless it is one that
-- wants nothing of anybody, and it does not forget who has struck it. Strong enough, and the moment is good: it attacks. Strong enough, but
-- not now: it follows, out of their sight, and waits; not for ever. Too strong for it: it hides if they have not seen
-- it, and gets away if they have. Every decision is written down with its reason, and some are said aloud.
-- It does not fight to the death either: badly hurt it breaks off and gets away, and bandages itself (Wounds.lua) where nobody
-- is at it. Whom it has met before it knows again, and what came of it, weeks later too (Memory.lua).
-- Orders of its own are of the kind "way": mode "follow", "hide" or "leave". Attacking: Fight.lua. Zombies come first: Head.lua.
-- One that was told something in the debug window does that and decides nothing, until it gets its own will back.

require "ThoseWhoRemain/Journal"
require "ThoseWhoRemain/Senses"
require "ThoseWhoRemain/Guns"
require "ThoseWhoRemain/Memory"
require "ThoseWhoRemain/Wounds"

local T = ThoseWhoRemain
local W = {
    THINK_MS = 400,
    -- How strong somebody looks, in the same measure as Head.courage: 2.6 is an armed one without any skill
    LOOKS = { gun = 5, ["gun away"] = 3.8, weapon = 3.1, ["weapon away"] = 2.6, nothing = 1.3 },
    COMPANY_TILES = 8,      -- others this close to them count as theirs ...
    COMPANY = 0.5,          -- ... for so much
    WEAK = 0.7,             -- odds: below this it wants nothing but away ...
    EVEN = 1,               -- ... from here on it stands up to them ...
    SURE = 1.25,            -- ... and from here on it does not wait for a good moment
    GRUDGE = 0.8,           -- who has struck it is attacked from here on
    FEAR = 0.8,             -- it had to run from them before: it takes itself to be so much weaker
    AGAIN_HOURS = 0.5,      -- the fight was so long ago: it greets them as somebody it knows
    STAND_MS = 10000,       -- there was no getting away: it fights for so long before it tries again
    -- What it wants
    PEACEFUL = 0.25,        -- greed is between 0 and 1 by nature; below this it wants nothing of anybody
    WANTS = 0.3,            -- so much is enough
    ANYTHING = 0.3, BAG = 0.4, BAG_TOO = 0.15, GUN = 0.5, WEAPON = 0.4,
    -- The good moment
    BACK = 0.2,             -- they look away: the cosine ...
    BACK_TILES = 8,         -- ... and it is this close
    HERE = 3.5,             -- tiles: they are upon it
    OPENLY = 11,            -- it goes for them openly from so near
    -- Whether they have seen it
    MEETS = 0.75,           -- they look straight at it ...
    MEETS_TILES = 22,
    MET_MS = 1000,          -- ... for so long: they know it is there ...
    MET_FOR = 30000,        -- ... and it reckons with that for so long
    -- Following
    PATIENCE = { 60000, 120000 },   -- by nature; then it makes up its mind
    DROPPED_MS = 600000,    -- not worth it: they are left alone for so long
    LAG = 15,               -- tiles: run after them, until it has caught up ...
    SNEAK = 13,             -- ... then at a walk ...
    CREEP = 11,             -- ... and crouch from here on, until they are further than SNEAK again
    MOVED = 3,              -- they are so far from where they were: another place
    AGAIN_MS = 1200,
    LOST_MS = 2500,         -- out of sight for so long: to the last place ...
    LOOK_MS = 9000,         -- ... look around there ...
    GIVE_UP_MS = 45000,     -- ... and no longer than this
    GLANCE_MS = 1500,
    -- Hiding
    HIDE_MS = 25000,        -- nothing seen or heard of them for so long: out again
    FOUND = 3,              -- seen in its hiding place so often: away
    -- Getting away
    AWAY = 24,              -- tiles
    SPRINT = 6,
    FAR = 18,               -- somebody it fears, in sight: no reason to run from this far on, it has time for a bandage ...
    FAR_GUN = 36,           -- ... and from a gun in the hands
    SLIPPED = 3,            -- tiles: where it has slipped off a fence it does not try the same way again ...
    SAME_WAY = 0.5,         -- ... nor nearly the same: the cosine
    GONE_MS = 5000,
    COMING = 12,            -- tiles: it hears them so near to where it has run: on, before they are here
    CAUGHT = 1.8,           -- tiles ...
    CAUGHT_MS = 1500,       -- ... for so long: running does not help
    OPEN_MS = 30000,        -- there was nothing to hide behind: far enough away it does not look for it again so soon
    NOWHERE_MS = 10000,     -- there was no way out: it does not try again so soon
    REST_MS = 30000,        -- before it goes on with what it was doing
    -- Somebody it wants nothing of
    WARN = 6,               -- tiles
    WARNED_MS = 4000,       -- time to go away again
    WARN_AGAIN_MS = 20000,
    STAYS_MS = 2000,        -- a decision stands for so long, but for an attack or to get away
    STUCK_MS = 2500,
    FAILS = 4,
}
T.Will = W

local STATES = { follow = "following them", hide = "hiding from them", leave = "keeping away from them" }

local function off(npc) return W.off or npc.dead or npc.told or npc.test and not npc.free end

----- its nature -----

-- The same after a load: out of its number
function W.nature(npc)
    if not npc.nature then
        local a, b = 7, 11
        for i = 1, #npc.id do
            a = (a * 31 + npc.id:byte(i)) % 9973
            b = (b * 37 + npc.id:byte(i)) % 9967
        end
        npc.nature = { greed = a % 101 / 100, patience = W.PATIENCE[1] + b % 101 / 100 * (W.PATIENCE[2] - W.PATIENCE[1]) }
    end
    return npc.nature
end

----- weighing -----

-- Who had a gun once has it still, somewhere
local function looks(npc, t)
    local arms, m = t.g and t.g.arms or "weapon", T.Memory.of(npc, t.who)
    if m and m.gun and arms ~= "gun" then arms = "gun away" end
    return W.LOOKS[arms] or W.LOOKS.weapon
end

-- How many times stronger it thinks it is
function W.odds(npc, t)
    local theirs, m = looks(npc, t), T.Memory.of(npc, t.who)
    for _, other in ipairs(npc.traces) do
        if other ~= t and other.sees and T.People.distance(other.who, t.x, t.y) < W.COMPANY_TILES then theirs = theirs + looks(npc, other) * W.COMPANY end
    end
    return T.Head.courage(npc) / T.Head.world() / theirs * (m and m.beaten and W.FEAR or 1)
end

-- How much it wants what they have, and what above all
function W.wants(npc, t, now)
    local nature, body, g = W.nature(npc), npc.body, t.g
    if nature.greed < W.PEACEFUL or t.droppedAt and now - t.droppedAt < W.DROPPED_MS then return 0 end
    local loot, what = W.ANYTHING, "things"
    if g.bag then
        local own = body:getClothingItem_Back() ~= nil
        loot = loot + (own and W.BAG_TOO or W.BAG)
        what = "bag"
    end
    if g.arms == "weapon" and not T.Arms.inHand(body) then loot, what = loot + W.WEAPON, "weapon" end
    if (g.arms == "gun" or g.arms == "gun away") and not T.Guns.inHand(body) and #T.Guns.carried(body) == 0 then loot, what = loot + W.GUN, "gun" end
    return nature.greed * loot, what
end

-- Is this the moment? In a word, or nil
local function moment(t)
    local g = t.g
    if g.lies then return "down" end
    if g.busy > 0 then return "busy" end
    if t.gap <= W.HERE then return "here" end
    if g.faces < W.BACK and t.gap <= W.BACK_TILES then return "back" end
    return nil
end

-- They look at it: do they know of it by now?
local function meets(t, now)
    local passed = now - (t.metLooked or now)
    t.metLooked = now
    if t.g.faces > W.MEETS and t.gap < W.MEETS_TILES then
        t.meeting = (t.meeting or 0) + math.max(1, math.min(passed, 1000))
        if t.meeting >= W.MET_MS then t.metAt = now end
    else
        t.meeting = 0
    end
    return t.metAt ~= nil and now - t.metAt < W.MET_FOR
end

-- Somebody on the ground it finishes, if it has the strength left
local function finishes(npc, t)
    return t.g ~= nil and t.g.lies and t.odds >= W.EVEN and not T.Wounds.enough(npc, T.Wounds.FINISH)
end

-- So far away that they are no danger yet. In 0.7.1 it dropped five bandages because of somebody crouching 25 tiles away
local function far(t) return t.g ~= nil and t.gap > (t.g.arms == "gun" and W.FAR_GUN or W.FAR) end

-- Somebody it fears: out of their way, unless they are that far and there is nothing better to do than to keep an eye on them
local function shuns(t, away, why, now, bleeds)
    if far(t) and (away == "leave" or bleeds or t.openAt and now - t.openAt < W.OPEN_MS) then return "watch", "far" end
    return away, why
end

-- mode, reason. The reasons are keys: for the journal as they are, for the window and the scene translated
function W.judge(npc, t, now)
    local g, met = t.g, meets(t, now)
    local odds = W.odds(npc, t)
    local wants, what = W.wants(npc, t, now)
    t.odds, t.wants, t.met = odds, wants, met
    if t.who:getVehicle() then return "watch", "car" end
    -- Nobody hides under somebody's eyes, even if it is not sure that they have noticed
    local away = (met or t.meeting > 0 or t.gap < W.WARN) and "leave" or "hide"
    if away == "leave" and t.nowhereAt and now - t.nowhereAt < W.NOWHERE_MS then return "watch", "nowhere" end
    local m = T.Memory.of(npc, t.who)
    if T.Wounds.enough(npc) and (wants >= W.WANTS or m and m.grudge or t.gap < W.WARN * 2) and not finishes(npc, t) then
        -- Hidden it can see to its wounds as well, but those that bleed do not wait for that
        return shuns(t, away, "wounded", now, T.Wounds.bleeding(npc) > 0)
    end
    if m and m.grudge then
        if odds >= W.GRUDGE then return "attack", "grudge" end
        return shuns(t, away, "beaten", now)
    end
    if odds < W.WEAK then
        -- Somebody who is down or has zombies at them is not that strong
        if wants >= W.WANTS and (g.lies or g.busy > 0) and odds >= W.WEAK / 2 and t.gap <= W.BACK_TILES then return "attack", moment(t) end
        return shuns(t, away, (g.arms == "gun" or g.arms == "gun away") and "armed" or "stronger", now)
    end
    if g.aims and g.faces > W.MEETS and t.gap < W.OPENLY then
        if odds >= W.EVEN then return "attack", "threat" end
        return "leave", "threat"
    end
    if wants < W.WANTS then
        -- It lets everybody be who lets it be
        if t.gap < W.WARN and met then
            if not t.warnedAt or now - t.warnedAt > W.WARN_AGAIN_MS then return "watch", "warns" end
            if now - t.warnedAt > W.WARNED_MS and t.gap < W.HERE + 1 then return "leave", "pushy" end
        end
        return "watch", "peaceful"
    end
    local good = moment(t)
    if good then return "attack", good end
    if odds >= W.SURE and (t.gap <= W.OPENLY or met and t.gap <= W.OPENLY * 1.5) then return "attack", what end
    if odds >= W.EVEN and met and t.gap <= W.OPENLY then return "attack", what end
    local w = npc.will
    if w and w.followed and now - w.followed > W.nature(npc).patience then
        if odds >= W.EVEN then return "attack", "patience" end
        t.droppedAt = now
        T.log("it is not worth waiting any longer for " .. T.Fight.nameOf(t.who), npc)
        return "leave", "dropped"
    end
    -- It has been seen and is not sure of itself: out of their sight first
    if met and odds < W.EVEN then return "hide", "seen" end
    return "follow", what
end

----- saying and doing -----

-- Above its own head. Only to somebody who has seen it: nobody gives itself away
local LINES = { attack = { grudge = "Grudge", threat = "Threat", gun = "Gun", bag = "Bag" }, leave = { threat = "Peace", armed = "Peace", beaten = "Peace", stronger = "Peace", wounded = "Enough" } }
function W.say(npc, key)
    npc.body:addLineChatElement(getText("IGUI_TWR_Say_" .. key))
    T.note(npc, "says: " .. key)
end

local function speaks(npc, t, mode, why)
    if mode == "watch" then
        if why == "warns" then
            t.warnedAt = T.People.now()
            W.say(npc, "Warn")
        end
        return
    end
    if not t.met or t.gap > W.OPENLY * 1.5 or not LINES[mode] then return end
    local line = LINES[mode][why] or mode == "attack" and "Things"
    local m = T.Memory.of(npc, t.who)
    if mode == "leave" and (T.Memory.since(m) or 0) > W.AGAIN_HOURS then line = "NotYou" end
    if line then W.say(npc, line) end
end

-- For the window and the scene: what it has decided, and why; nil: nothing
function W.describe(npc)
    local w = npc.will
    if not w or off(npc) then return nil end
    return w.mode, w.why
end

-- Back to what it was doing
local function done(npc, why)
    local o = npc.order
    T.log(why, npc)
    T.People.setPace(npc, o.pace)
    npc.will = nil
    if o.mode == "leave" then
        local go = o.before and o.before.kind == "go" and o.before
        T.People.order(npc, { kind = "hold", after = go or nil, backAt = go and T.People.now() + W.REST_MS or nil })
    else
        T.People.resume(npc, o.before)
    end
end

local function begin(npc, t, mode, why, now)
    local P, o, w = T.People, npc.order, npc.will
    local name = T.Fight.nameOf(t.who)
    local m = mode ~= "watch" and T.Memory.note(npc, t.who) or T.Memory.of(npc, t.who)
    if m and t.g and (t.g.arms == "gun" or t.g.arms == "gun away") then m.gun = true end
    local known = T.Memory.describe(m)
    local said = string.format("%s: %s (%s), %.1f tiles away, in hand: %s; odds %.2f, I want it %.2f%s%s", mode, name, why, t.gap, t.g and t.g.arms or "I have not seen", t.odds, t.wants,
        t.met and ", they have seen me" or "", known ~= "" and "; I remember: " .. known or "")
    if not w or w.mode ~= mode then T.log("I decide to " .. said, npc) else T.note(npc, "still " .. said) end
    speaks(npc, t, mode, why)
    npc.will = { mode = mode, why = why, who = t.who, at = now, followed = w and w.who == t.who and w.followed or mode == "follow" and now or nil }
    if mode == "watch" then
        if o.kind == "way" then done(npc, "I let them be") npc.will = { mode = mode, why = why, who = t.who, at = now } end
    elseif mode == "attack" then
        P.fight(npc, t.who, "my own will")
    elseif o.kind == "way" then
        if o.mode ~= mode then
            P.halt(npc)
            o.mode, o.t, o.since, o.places, o.x, o.there, o.lookAt, o.fails, o.found, o.caughtAt = mode, t, now, nil, nil, nil, nil, 0, 0, nil
        end
    else
        -- Not back into a fight it has given up
        local before = P.interrupted(npc)
        while before and before.kind == "fight" and not instanceof(before.foe, "IsoZombie") do before = before.before end
        P.order(npc, { kind = "way", mode = mode, t = t, before = before, pace = P.usual(npc), since = now, fails = 0, found = 0 })
    end
end

local function weigh(npc, t)
    t.gap = T.People.distance(npc.body, t.x, t.y)
    t.odds, t.wants = W.odds(npc, t), t.g and W.wants(npc, t, T.People.now()) or 0
end

-- It has tried to get away, and that does not work
local function stands(npc, t, now)
    return now < (npc.standsUntil or 0) or t.nowhereAt and now - t.nowhereAt < W.NOWHERE_MS
end

-- In a fight with a human: is it enough?
local function quits(npc, now)
    local o = npc.order
    local t = T.Senses.trace(npc, o.foe)
    if o.wary or not t or not t.at or not T.Wounds.enough(npc) or stands(npc, t, now) or T.People.inBlow(npc.body) or T.Arms.helpless(npc) then return end
    weigh(npc, t)
    if t.sees and finishes(npc, t) then return end
    T.log(string.format("I have had enough: health %.0f, %d wounds bleeding. %s", npc.body:getBodyDamage():getOverallBodyHealth(), T.Wounds.bleeding(npc), T.Fight.score(npc, o, now)), npc)
    T.Memory.fought(npc, o.foe, "beaten")
    t.met, t.metAt = true, now
    begin(npc, t, "leave", "wounded", now)
end

-- Struck, and not in a fight: true when it gets away, or goes on doing so, instead of striking back. One that is hurt badly, or
-- shot at by somebody it is no match for
function W.evades(npc, who, now)
    local o, t = npc.order, T.Senses.trace(npc, who)
    if off(npc) or not t or not t.at or o.kind == "flee" or stands(npc, t, now) then return false end
    weigh(npc, t)
    local hurt = T.Wounds.enough(npc)
    if not hurt and (t.odds >= W.WEAK or t.gap < W.HERE) then return false end
    T.Memory.fought(npc, who, "beaten")
    t.met, t.metAt = true, now
    if o.kind == "way" and o.mode == "leave" and o.t == t then
        if o.there then o.x = nil end       -- found: on
    else begin(npc, t, "leave", hurt and "wounded" or "beaten", now) end
    return true
end

-- A few times a second: may give a new order
function W.step(npc, now)
    if off(npc) or now < (npc.willAt or 0) then return end
    npc.willAt = now + W.THINK_MS / (T.People.hurry or 1)
    local o = npc.order
    if o.kind == "fight" then return quits(npc, now) end
    if o.kind == "flee" or npc.struckBy or npc.threat and #npc.threat.list > 0 or T.People.inBlow(npc.body) then return end
    -- The fight is over, or something has come in between
    if npc.will and npc.will.mode ~= "watch" and o.kind ~= "way" then npc.will = nil end
    local t = T.Senses.watched(npc, now)
    if not t or not t.sees or not t.g then
        if not t and npc.will and o.kind ~= "way" then npc.will = nil end
        return
    end
    local mode, why = W.judge(npc, t, now)
    -- A bandage that will be on before they are here is finished first
    if mode ~= "attack" and mode ~= "watch" and why ~= "threat" and T.Wounds.finishing(npc, now) then return end
    local w = npc.will
    if w and w.who == t.who and w.mode == mode and (w.why == why or mode ~= "watch") then return end
    if w and w.who == t.who and mode ~= "attack" and mode ~= "leave" and why ~= "warns" and now - w.at < W.STAYS_MS then return end
    -- Once on the run it does not stop to hide or to follow before it is away, and hidden it does not creep out while they look
    if o.kind == "way" and o.t == t then
        if o.mode == "leave" and mode ~= "attack" then return end
        if o.mode == "hide" and mode == "follow" and t.met then return end
    end
    begin(npc, t, mode, why, now)
end

----- the ways -----

-- Would it have to get over the fence again that it has just slipped off?
local function behindFence(body, o, place)
    local s = o.slip
    if not s or T.People.distance(body, s.x, s.y) > W.SLIPPED then return false end
    local dx, dy = place.x + 0.5 - s.x, place.y + 0.5 - s.y
    return dx * s.dx + dy * s.dy > W.SAME_WAY * math.sqrt(dx * dx + dy * dy)
end

-- The best place for it, but for those it did not get to; false: there is none
local function choose(npc, o, kind)
    local t = o.t
    local g = t.g or { fx = 0, fy = 0 }
    for _, place in ipairs(RemainNative.places(npc.body, kind, t.x, t.y, t.z, g.fx, g.fy)) do
        local bad = false
        for _, b in ipairs(o.bad or {}) do bad = bad or math.abs(b.x - place.x) + math.abs(b.y - place.y) < 3 end
        bad = bad or behindFence(npc.body, o, place)
        if not bad then
            o.x, o.y, o.z, o.there = place.x, place.y, place.z, nil
            o.forX, o.forY, o.goalAt = t.x, t.y, nil
            return true
        end
    end
    return false
end

-- On the way to the place. "there", "way" or "failed"
local function walks(npc, o, now)
    local P, body = T.People, npc.body
    if T.People.distance(body, o.x + 0.5, o.y + 0.5) < 0.9 then
        if not o.there then
            P.halt(npc)
            o.there = now
        end
        return "there"
    end
    -- A blow or a fall ends the walk, and says nothing about the way
    if T.Arms.helpless(npc) then
        npc.moved = nil
        if npc.action and not P.busy(npc) then npc.action = nil end
        return "way"
    end
    local busy = P.busy(npc)
    if npc.action and not busy or busy and npc.moved and now - npc.moved.at > W.STUCK_MS then
        o.bad = o.bad or {}
        table.insert(o.bad, { x = o.x, y = o.y })
        o.fails = o.fails + 1
        if npc.slipped then
            local dx, dy = o.x + 0.5 - body:getX(), o.y + 0.5 - body:getY()
            local way = math.max(0.1, math.sqrt(dx * dx + dy * dy))
            o.slip = { x = body:getX(), y = body:getY(), dx = dx / way, dy = dy / way }
            npc.slipped = nil
        end
        T.note(npc, string.format("no getting to %d,%d%s", o.x, o.y, o.slip and ": not over this fence" or ""))
        P.halt(npc)
        o.x = nil
        return "failed"
    end
    if not busy or npc.action.location and (npc.action.location:getX() ~= o.x or npc.action.location:getY() ~= o.y) then
        local square = getCell():getGridSquare(o.x, o.y, o.z)
        if square then P.walk(npc, square) end
    end
    return "way"
end

local function pace(npc, wanted)
    if npc.pace ~= wanted then T.People.setPace(npc, wanted) end
end

local WAYS = {}

-- Not by fits and starts: in 0.6.0 it ran for a moment, walked, ran again, and never came near enough to do anything
local function gait(o, gap)
    local was = o.gait
    if o.there then o.gait = gap > W.SNEAK and was or "sneak"
    elseif gap > W.LAG or was == "run" and gap > W.SNEAK then o.gait = "run"
    elseif gap > W.SNEAK or (was == "run" or was == "walk") and gap > W.CREEP then o.gait = "walk"
    else o.gait = "sneak" end
    return o.gait or "walk"
end

function WAYS.follow(npc, o, t, now)
    if o.fails >= W.FAILS then return done(npc, "I do not get near them") end
    if not t.sees and now - t.at > W.LOST_MS then
        if now - t.at > W.GIVE_UP_MS then return done(npc, "I have lost them, I follow no longer") end
        if o.newsAt ~= t.at and T.Senses.same(npc, o, t) then o.newsAt = t.at end
        if o.newsAt ~= t.at then
            -- To where they were, or went
            local square = getCell():getGridSquare(math.floor(t.toX or t.x), math.floor(t.toY or t.y), t.z)
            square = square and T.People.standable(square)
            if not square then return done(npc, "I have lost them, and do not get there") end
            o.newsAt, o.x, o.y, o.z, o.there, o.forX, o.goalAt = t.at, square:getX(), square:getY(), square:getZ(), nil, nil, t.at
            T.note(npc, string.format("out of sight: I go and look at %d,%d", o.x, o.y))
        end
        if not o.x then return done(npc, "I have lost them") end
        pace(npc, "walk")
        if walks(npc, o, now) ~= "there" then return end
        if now - o.there > W.LOOK_MS then return done(npc, "they are not here any more, I follow no longer") end
        if now >= (o.lookAt or 0) then
            o.lookAt = now + W.GLANCE_MS
            local there = RemainNative.lookout(npc.body)
            if there then npc.body:faceLocationF(there.x, there.y) end
        end
        return
    end
    o.newsAt = nil
    local moved = not o.forX or math.abs(t.x - o.forX) + math.abs(t.y - o.forY) > W.MOVED
    if (not o.x or moved) and now >= (o.nextAt or 0) then
        o.nextAt = now + W.AGAIN_MS
        if not choose(npc, o, "follow") then o.forX, o.forY = t.x, t.y end
    end
    if not o.x then return T.Senses.attend(npc, now, t) end
    pace(npc, gait(o, t.gap))
    if walks(npc, o, now) == "there" then T.Senses.attend(npc, now, t) end
end

function WAYS.hide(npc, o, t, now)
    if now - t.at > W.HIDE_MS then return done(npc, "nothing seen or heard of them for a while, I come out") end
    -- It sees them, so they can see it
    if o.there and t.sees and now - o.there > W.MET_MS then
        o.found, o.x = o.found + 1, nil
        T.note(npc, "I can be seen here")
    end
    if not o.x and (o.found >= W.FOUND or o.fails >= W.FAILS or not choose(npc, o, "hide")) then
        t.openAt = now
        if far(t) then return done(npc, "there is nowhere to hide from them, but they are far enough away") end
        T.log("there is nowhere to hide from them: away", npc)
        npc.will.mode, npc.will.why, npc.will.at = "leave", "nowhere", now
        o.mode, o.fails, o.bad, o.there = "leave", 0, nil, nil
        return
    end
    pace(npc, (o.there or not t.met and t.gap < W.SNEAK) and "sneak" or t.met and "run" or "walk")
    if walks(npc, o, now) == "there" and not T.Wounds.step(npc, now) then T.Senses.attend(npc, now, t) end
end

function WAYS.leave(npc, o, t, now)
    local P, body = T.People, npc.body
    local gap = P.distance(body, t.x, t.y)
    if t.sees and gap < W.CAUGHT then
        o.caughtAt = o.caughtAt or now
        if now - o.caughtAt > W.CAUGHT_MS then
            npc.will = { mode = "attack", why = "cornered", who = t.who, at = now }
            npc.standsUntil = now + W.STAND_MS
            W.say(npc, "Cornered")
            T.log("they are upon me, I do not get away: I fight", npc)
            return P.fight(npc, t.who, "cornered")
        end
    else
        o.caughtAt = nil
    end
    if gap > W.AWAY and not (t.sees and t.met) and (not t.sees or o.there) or not t.sees and o.there and now - t.at > W.GONE_MS then
        return done(npc, string.format("I am away from them, %.0f tiles", gap))
    end
    if o.there and not t.sees then
        if T.Wounds.step(npc, now) then return end
        if t.at <= o.there or gap > W.COMING then return T.Senses.attend(npc, now, t) end
        -- In 0.7.0 it stood there and listened to them coming, for 16 seconds
        T.note(npc, string.format("they are coming, %.1f tiles away: on", gap))
        o.x = nil
    end
    if o.fails < W.FAILS and (not o.x or o.there) then
        o.x = nil
        if not choose(npc, o, "leave") and o.slip then
            o.slip = nil        -- there is only the way over the fence
            choose(npc, o, "leave")
        end
    end
    if not o.x then
        t.nowhereAt = now
        return done(npc, "there is no getting further away")
    end
    pace(npc, gap < W.SPRINT and "sprint" or "run")
    walks(npc, o, now)
end

-- One thought on the way: People.lua
function W.run(npc, now)
    local o = npc.order
    local t = o.t
    if T.People.inBlow(npc.body) then return end
    if T.Senses.trace(npc, t.who) ~= t or not t.at then return done(npc, "they are gone") end
    if npc.action and npc.action.binds and T.Wounds.step(npc, now) then return "bandaging" end
    WAYS[o.mode](npc, o, t, now)
    return STATES[o.mode]
end
