-- What an NPC knows of other people, the player above all: only what it has seen and heard itself.
-- To notice somebody takes a while: Java (Senses.java) says how fast, by distance, light, direction, haste, stealth and cover, and
-- here it adds up, without dice. A bit of it: something has moved there, it looks closer. All of it: it sees them, as long as
-- nothing comes in between. Noises are the game's own, the same ones zombies hear; from them it knows a place, the further
-- away the less exactly, but not who it was.
-- What is left afterwards is a trace: the last place and which way they went. Fight.lua goes there and looks around.
-- Whether to do anything about it at all is not decided here.

require "ThoseWhoRemain/Journal"

local T = ThoseWhoRemain
local S = {
    SUSPECT = 0.35,         -- so much of it: something moves there
    ALERT = 3,              -- on its guard it notices so much faster ...
    ALERT_MS = 60000,       -- ... for so long after it has last seen or heard them
    FADE = 0.12,            -- a second without anything new takes away so much
    HOLDS = 0.05,           -- whom it sees it goes on seeing, down to this
    CLOSE = 3.5,            -- tiles: so near it does not lose them by turning its head
    LOSE_MS = 600,          -- out of sight for so long: lost
    AFTER_LOSS = 0.5,
    AHEAD = 1.2,            -- s: they went on, it reckons, the way they were going ...
    AHEAD_TILES = 5,        -- ... no further than this
    HEARD = { 0.3, 0.5 },   -- a noise makes it notice so much, and so much more the louder it is ...
    HEARD_MOST = 0.8,       -- ... but to see somebody takes eyes
    VAGUE = 0.3,            -- of the distance: so far off is the place of a noise it only just hears
    SHOT = 50,              -- tiles a noise carries: a shot
    STEPS = 30,             -- no further: steps, if they are moving
    AGAIN_MS = 6000,        -- the same noise is written down no more often than this
    WATCH_MS = 20000,       -- it keeps an eye on the place for so long
    TURN_MS = 300,
    MEMORY_MS = 600000,
    -- Fight.lua: somebody it is after and does not see
    THERE = 1.6,            -- tiles: here it was
    SEARCH_MS = 12000,      -- it looks around for so long ...
    GLANCE_MS = 1300,       -- ... in one direction after the other
    SAME = { 2, 0.35 },     -- on its way to a noise: another one so near that place, or within this part of the way, changes nothing
    STALE_MS = 90000,       -- without anything new for so long it does not even go there
}
T.Senses = S

-- The self-test decides itself, but for the steps about the head
local function off(npc) return npc.dead or npc.test and not npc.wits end

local function human(who) return instanceof(who, "IsoPlayer") and not instanceof(who, "IsoAnimal") end

function S.trace(npc, who)
    for _, t in ipairs(npc.traces or {}) do
        if t.who == who then return t end
    end
    return nil
end

local function traceOf(npc, who)
    local t = S.trace(npc, who)
    if not t then
        npc.traces = npc.traces or {}
        t = { who = who, level = 0 }
        table.insert(npc.traces, t)
    end
    return t
end

local function mark(t, now, how, x, y, z)
    t.at, t.how, t.x, t.y, t.z = now, how, x, y, z
    t.toX, t.toY = nil, nil
end

local function nameOf(who) return T.Fight.nameOf(who) end

local function manner(who, g)
    return who:getVehicle() and "in a car" or g.crouches and (g.covered and "crouching behind something" or "crouching")
        or who:isSprinting() and "sprinting" or who:isRunning() and "running" or who:isPlayerMoving() and "walking" or "standing"
end

----- eyes -----

local function look(npc, who, now)
    local g = RemainNative.glimpse(npc.body, who)
    local t = S.trace(npc, who)
    if not t and not (g and g.rate > 0) then return end
    t = t or traceOf(npc, who)
    local passed = math.min(0.5, (now - (t.lookedAt or now)) / 1000)
    t.lookedAt = now
    if g then
        t.gap = g.gap
        if g.arms then t.g = g end
    end
    local x, y, z = who:getX(), who:getY(), math.floor(who:getZ())
    if t.sees then
        if g and (g.rate > S.HOLDS or g.gap < S.CLOSE) then
            if passed > 0 then
                -- Eased, for people move in jerks
                t.vx = (t.vx or 0) * 0.6 + (x - t.x) / passed * 0.4
                t.vy = (t.vy or 0) * 0.6 + (y - t.y) / passed * 0.4
            end
            t.heldAt = now
            mark(t, now, "seen", x, y, z)
        elseif now - t.heldAt > S.LOSE_MS then
            t.sees, t.level = nil, S.AFTER_LOSS
            local far = math.sqrt((t.vx or 0) ^ 2 + (t.vy or 0) ^ 2) * S.AHEAD
            local part = far > 0 and math.min(1, S.AHEAD_TILES / far) * S.AHEAD or 0
            t.toX, t.toY = t.x + (t.vx or 0) * part, t.y + (t.vy or 0) * part
            t.vx, t.vy = nil, nil
            T.log(string.format("I lose sight of %s at %.0f,%.0f after %.0f s%s", nameOf(who), t.x, t.y, (now - t.since) / 1000,
                far > 0.5 and string.format(", on the way to %.0f,%.0f", t.toX, t.toY) or ""), npc)
        end
        return
    end
    if not g or g.rate <= 0 then
        t.level = math.max(0, t.level - S.FADE * passed)
        if t.level <= 0 then t.suspects, t.began = nil, nil end
        return
    end
    -- A glimpse makes it look closer, it does not yet know that there is anybody
    local alert = npc.order.foe == who or t.at and t.how ~= "glimpse" and now - t.at < S.ALERT_MS
    t.began = t.began or now
    t.level = t.level + g.rate * passed * (alert and S.ALERT or 1)
    if t.level >= 1 then
        t.level, t.sees, t.heldAt, t.since, t.suspects = 1, true, now, now, nil
        mark(t, now, "seen", x, y, z)
        T.log(string.format("I see %s, %.1f tiles away, %s, light %.2f, after %.1f s", nameOf(who), g.gap, manner(who, g), g.light, (now - t.began) / 1000), npc)
        t.began = nil
    elseif t.level >= S.SUSPECT and not t.suspects then
        t.suspects = true
        mark(t, now, "glimpse", x, y, z)
        T.note(npc, string.format("something moves there, %.1f tiles away: %s, light %.2f", g.gap, manner(who, g), g.light))
    end
end

----- ears -----

local function hears(npc, now, x, y, z, radius, who)
    local loud = RemainNative.hears(npc.body, x, y, z, radius)
    if loud <= 0 then return end
    local t = traceOf(npc, who)
    if t.sees then return end
    local what = radius >= S.SHOT and "a shot" or radius <= S.STEPS and who:isPlayerMoving() and "steps" or "a noise"
    local gap = T.People.distance(npc.body, x + 0.5, y + 0.5)
    local off = gap * (1 - loud) * S.VAGUE
    local function about(at) return at + 0.5 + (ZombRand(201) - 100) / 100 * off end
    mark(t, now, "heard", about(x), about(y), z)
    t.level = math.max(t.level, math.min(S.HEARD_MOST, S.HEARD[1] + S.HEARD[2] * loud))
    t.what = what
    if what ~= t.told or now - (t.toldAt or 0) > S.AGAIN_MS then
        t.told, t.toldAt = what, now
        T.log(string.format("I hear %s, %.1f tiles away, about at %.0f,%.0f", what, gap, t.x, t.y), npc)
    end
end

Events.OnWorldSound.Add(function(x, y, z, radius, _, source)
    if not T.running or #T.people == 0 or not source or not human(source) then return end
    local now = T.People.now()
    for _, npc in ipairs(T.people) do
        if npc.body ~= source and not off(npc) and not npc.body:isDead() then hears(npc, now, x, y, z, radius, source) end
    end
end)

-- Struck by them, or sent against them: it knows where they are, now
function S.told(npc, who)
    if off(npc) or not human(who) then return end
    local now, t = T.People.now(), traceOf(npc, who)
    mark(t, now, "told", who:getX(), who:getY(), math.floor(who:getZ()))
    if not t.sees then t.level = S.HEARD_MOST end
end

-- Somebody has left the world: nobody holds on to them
function S.forget(body)
    for _, npc in ipairs(T.people) do
        if npc.will and npc.will.who == body then npc.will = nil end
        for i = #(npc.traces or {}), 1, -1 do
            if npc.traces[i].who == body then table.remove(npc.traces, i) end
        end
    end
end

----- what comes of it -----

-- Every thought
function S.step(npc, now)
    if off(npc) then return end
    local player, foe = getSpecificPlayer(0), npc.order.foe
    look(npc, player, now)
    if foe and foe ~= player and human(foe) then traceOf(npc, foe) end
    for _, t in ipairs(npc.traces or {}) do
        if t.who ~= player then look(npc, t.who, now) end
    end
    for i = #(npc.traces or {}), 1, -1 do
        local t = npc.traces[i]
        if t.who:isDead() or not t.who:getCurrentSquare() or not t.sees and t.level <= 0 and not t.began and (not t.at or now - t.at > S.MEMORY_MS) then
            table.remove(npc.traces, i)
        end
    end
end

-- "sees"; "lost", "heard" or "glimpse": there was somebody, and it keeps an eye on the place; "calm": it only remembers; or nil
function S.stage(t, now)
    if not t or not t.at then return nil end
    if t.sees then return "sees" end
    if now - t.at > S.WATCH_MS then return "calm" end
    return (t.how == "seen" or t.how == "told") and "lost" or t.how
end

-- Whom it keeps an eye on, or nil: one it sees, or the last one it has seen or heard
function S.watched(npc, now)
    local best
    for _, t in ipairs(npc.traces or {}) do
        local stage = S.stage(t, now)
        if stage and stage ~= "calm" and (not best or t.sees and not best.sees or (t.sees or false) == (best.sees or false) and t.at > best.at) then best = t end
    end
    return best
end

-- Nothing else to do: it looks at them, or where they were
function S.attend(npc, now, t)
    if now < (npc.turnAt or 0) then return end
    npc.turnAt = now + S.TURN_MS
    if t.sees then npc.body:faceThisObject(t.who) else npc.body:faceLocationF(t.toX or t.x, t.toY or t.y) end
end

-- For a fight: does it see them? If not: the trace, or nil
function S.knows(npc, foe)
    if off(npc) or not human(foe) then return true end
    local t = S.trace(npc, foe)
    return t ~= nil and t.sees == true, t and t.at and t or nil
end

-- It is on its way to where it heard them, and hears them again: no new way for every step (seen in 0.5.0: over a fence and
-- back, three times)
function S.same(npc, o, t)
    if t.how ~= "heard" or not o.x or o.z ~= t.z or not o.goalAt or not T.People.busy(npc) then return false end
    local dx, dy = o.x + 0.5 - t.x, o.y + 0.5 - t.y
    return math.sqrt(dx * dx + dy * dy) < math.max(S.SAME[1], S.SAME[2] * T.People.distance(npc.body, t.x, t.y))
end

-- A fight with somebody it does not see: to the last place, and there it looks around. "far": on the way; "near": busy
-- with that; "over": it has lost them
function S.search(npc, o, now, halt)
    local _, t = S.knows(npc, o.foe)
    if not t or now - t.at > S.STALE_MS then
        T.log("I have lost " .. o.name .. ". " .. T.Fight.score(npc, o, now), npc)
        return "over"
    end
    if t.at ~= o.newsAt then
        -- Something new: there, then
        o.newsAt, o.searchAt = t.at, nil
        T.note(npc, string.format("I do not see %s, to where I last %s them: %.0f,%.0f", o.name, t.how == "heard" and "heard" or "saw", t.x, t.y))
    end
    if not o.searchAt then
        local body, z = npc.body, math.floor(npc.body:getZ())
        -- The place itself may be a wall or a wardrobe: then the square next to it, see Fight.follow
        local there = T.People.distance(body, t.x, t.y) <= S.THERE and z == t.z
            or o.goalAt == t.at and z == o.z and T.People.distance(body, o.x + 0.5, o.y + 0.5) <= S.THERE
        if not there then return "far" end
        halt(npc)
        o.searchAt, o.glanceAt = now, now + S.GLANCE_MS
        T.log("nobody here any more, I look around", npc)
        if t.toX then npc.body:faceLocationF(t.toX, t.toY) end
        return "near"
    end
    if now - o.searchAt > S.SEARCH_MS then
        T.log("I have lost " .. o.name .. ". " .. T.Fight.score(npc, o, now), npc)
        return "over"
    end
    if now >= o.glanceAt then
        o.glanceAt = now + S.GLANCE_MS
        local there = RemainNative.lookout(npc.body)
        if there then npc.body:faceLocationF(there.x, there.y) end
    end
    return "near"
end

-- On the ground: where it takes the player to be
function S.show(npc)
    local t = S.trace(npc, getSpecificPlayer(0))
    if not t or not t.at then return end
    local x, y, green = math.floor(t.x), math.floor(t.y), t.sees and 0.2 or 0.9
    addAreaHighlightForPlayer(0, x, y, x + 1, y + 1, t.z, 1, green, 0.2, 0.7)
end

-- One line for the window
function S.describe(npc, who)
    local t = S.trace(npc, who)
    local stage = S.stage(t, T.People.now())
    if not stage then return t and t.level > 0 and string.format("%.0f %%", t.level * 100) or nil end
    return stage, string.format("%.0f, %.0f", t.x, t.y), string.format("%.0f", (T.People.now() - t.at) / 1000)
end
