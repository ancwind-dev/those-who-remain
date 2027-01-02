-- The alarm of a house: whoever goes in may set it off, an NPC as well as the player, and every zombie far around comes. Nobody makes
-- that noise, so Senses.lua, which listens for people, does not hear it.
-- In the house itself it gets out and well away: at once, or, one with good nerves that lacks something, after a last look into the
-- cupboards. Near by, with nothing else to do, it goes away too. Further off it only knows of it. For some time afterwards it keeps away
-- from that place: no searching there, and no hiding. One that was told something in the debug window leaves a house, but not its post.

require "ThoseWhoRemain/Journal"
require "ThoseWhoRemain/Loot"
require "ThoseWhoRemain/Clear"

local T = ThoseWhoRemain
local S = {
    CARRIES = 400,          -- tiles: the game's alarm carries 600; a shot, a car or its siren less than this
    RINGS_MS = 4000,        -- the last sound of it was so long ago: silent
    DANGER_MS = 60000,      -- silent for so long: nobody has to run any more
    SHUN_MS = 300000,       -- ... but those it has called are still there
    SHUN = 40,              -- tiles around it
    NEAR = 25,              -- tiles: too near to stay
    AWAY = { 40, 32, 26 },  -- so far from the house, the farther the better
    WAY = 0.6,              -- a tile to walk counts so much against it
    ROOM = 4,               -- keep so far from zombies on the way
    BOLD = 1.05,            -- nerve: from here on it takes a last look ...
    LAST_MS = 9000,         -- ... for so long
    START_MS = 700,         -- to get over the fright
    TRIES = 5,
    OTHER = 12,             -- tiles from where it did not get to: another way then
    all = {},
}
T.Siren = S

local function off(npc) return npc.dead or npc.test and not npc.wits end

-- The middle of the room it went off in may lie in a wall or outside, when that has a corner
local function houseAt(x, y)
    for far = 0, 3 do
        for dx = -far, far, math.max(1, far) do
            for dy = -far, far, math.max(1, far) do
                local square = getCell():getGridSquare(x + dx, y + dy, 0)
                if square and square:getBuilding() then return square:getBuilding() end
            end
        end
    end
    return nil
end

-- The game says it again in every frame for as long as it rings
Events.OnWorldSound.Add(function(x, y, _, radius, _, source)
    if radius < S.CARRIES or not T.running or #T.people == 0 or not source or instanceof(source, "IsoObject") then return end
    local now = T.People.now()
    for _, s in ipairs(S.all) do
        if s.fromX == x and s.fromY == y and now - s.at < S.DANGER_MS then
            s.at = now
            return
        end
    end
    local s = { fromX = x, fromY = y, x = x + 0.5, y = y + 0.5, first = now, at = now, building = houseAt(x, y), known = {} }
    table.insert(S.all, s)
    T.log(string.format("the alarm of a house goes off at %d,%d", x, y))
end)

-- Is it ringing in this house
function S.rings(house)
    for _, s in ipairs(S.all) do if s.building == house and T.People.now() - s.at < S.RINGS_MS then return true end end
    return false
end

-- Has it rung there, or near there, not long ago
function S.shuns(house, x, y)
    for _, s in ipairs(S.all) do
        if T.People.now() - s.at < S.SHUN_MS and (house and s.building == house or x and math.sqrt((s.x - x) ^ 2 + (s.y - y) ^ 2) < S.SHUN) then return true end
    end
    return false
end

-- Somewhere outside, far from the house, not far from here and not past zombies; not where it has tried to go already
local function refuge(npc, s, k)
    local body, best, bestScore = npc.body, nil, nil
    for i = 0, 15 do
        local angle = i * math.pi / 8
        for _, tiles in ipairs(S.AWAY) do
            local square = getCell():getGridSquare(math.floor(s.x + math.cos(angle) * tiles), math.floor(s.y + math.sin(angle) * tiles), 0)
            if square and not square:getRoom() and square:isFree(false) then
                local score = tiles - S.WAY * T.gapTo(body, square)
                for _, zombie in ipairs(npc.known or {}) do
                    score = score - 6 * math.max(0, S.ROOM - T.Head.passes(body, square:getX() + 0.5, square:getY() + 0.5, zombie))
                end
                for _, tried in ipairs(k.tried) do
                    if math.sqrt((tried:getX() - square:getX()) ^ 2 + (tried:getY() - square:getY()) ^ 2) < S.OTHER then score = score - 100 end
                end
                if not best or score > bestScore then best, bestScore = square, score end
            end
        end
    end
    if best then table.insert(k.tried, best) end
    return best
end

local function react(npc, s, now)
    local body, o = npc.body, npc.order
    local gap, k = T.People.distance(body, s.x, s.y), s.known[npc.id]
    -- It was sent in there afterwards: then it knows what it does
    local clears = o.kind == "clear" and o.since <= s.first
    local mine = s.building ~= nil and (clears and T.Clear.within(o, s.building) or T.building(body) == s.building)
    if not k then
        if now - s.at > S.RINGS_MS or RemainNative.hears(body, s.fromX, s.fromY, 0, S.CARRIES) <= 0 then return end
        k = { tries = 0, tried = {} }
        s.known[npc.id] = k
        T.log(mine and "the alarm of this house goes off" or string.format("I hear the alarm of a house, %.0f tiles away", gap), npc)
        if not mine and o.kind == "hold" and not T.People.busy(npc) then body:faceLocationF(s.x, s.y) end
    end
    if not mine and gap >= S.NEAR or npc.told and not clears then return end
    if clears then
        if not k.leaveAt then
            local last = mine and T.Clear.within(o, T.building(body)) and o.loot and T.Head.nerve(npc) >= S.BOLD and T.Loot.most(npc) >= T.Loot.GOES
            k.leaveAt = now + (last and S.LAST_MS or S.START_MS)
            if last then
                o.manner = "hurry"
                T.log("the alarm, but I need something: one more look, quickly", npc)
            end
            if mine then T.Will.say(npc, last and "AlarmLast" or "Alarm") end
        end
        if now >= k.leaveAt then
            k.exit = o.exit
            T.Clear.leave(npc, mine and "the alarm: out of here" or "an alarm close by: away from here", refuge(npc, s, k))
        end
    elseif o.kind == "hold" and not o.after and not o.backAt and now - s.at < S.DANGER_MS and k.tries < S.TRIES and not T.People.busy(npc) and not npc.loading then
        k.tries = k.tries + 1
        -- No way from in here: by the door it came in by, then
        local to, pace = k.exit and T.building(body) and k.exit or refuge(npc, s, k), T.People.usual(npc)
        k.exit = nil
        if to and T.People.go(npc, to, "run") then
            npc.order.pace = pace
            T.log("the alarm will call them all here: away", npc)
        end
    end
end

-- Every thought
function S.step(npc, now)
    if #S.all == 0 or off(npc) or T.People.inBlow(npc.body) then return end
    for i = #S.all, 1, -1 do
        if now - S.all[i].at > S.SHUN_MS then table.remove(S.all, i) end
    end
    for _, s in ipairs(S.all) do react(npc, s, now) end
end

Events.OnGameStart.Add(function() S.all = {} end)
