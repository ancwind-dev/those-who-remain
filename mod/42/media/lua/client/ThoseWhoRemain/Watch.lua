-- An eye on what NPCs do, all the time, in scenes and out of them: what the player would mark as a problem when they saw it.
-- It stands about, waits for ever, lets a zombie stand next to it, neither strikes nor moves in a fight, strikes the air, cannot make up its
-- mind. Each is a line that begins with ODD, with the state at that moment: a hint where to look, not yet a mistake.

require "ThoseWhoRemain/People"

local T = ThoseWhoRemain
local O = {
    EVERY_MS = 500,
    AGAIN_MS = 60000,       -- the same about the same one no more often
    SPOT = 1,               -- tiles: still the same place
    STANDS_MS = 20000,      -- on its way somewhere and not moving
    WAITS_MS = 60000,       -- waiting for things to calm down ...
    WAITS_HOUSE_MS = 35000, -- ... with a house to go on with ...
    LINGERS_MS = 130000,    -- ... and while it still hears them (Shelter.LINGER_MS)
    BESIDE = 2,             -- a zombie this near ...
    BESIDE_MS = 4000,       -- ... for so long, and it neither fights nor runs
    DUEL = 8,               -- a foe this near ...
    DUEL_MS = 12000,        -- ... nobody moves, nobody strikes
    AIR = 8,                -- blows in a row that hit nothing
    CHANGES = 9,            -- other orders ...
    CHANGES_MS = 20000,     -- ... in this time
    ROOMS_MS = 90000,       -- going through a house and no room more
}
T.Watch = O

local function tell(npc, now, key, text)
    npc.odd = npc.odd or {}
    if npc.odd[key] and now - npc.odd[key] < O.AGAIN_MS then return end
    npc.odd[key] = now
    T.log("ODD " .. text .. ". " .. T.People.snapshot(npc), npc)
end

-- For how long this has been so; on false it begins anew
local function lasts(w, key, on, now)
    if not on then
        w[key] = nil
        return 0
    end
    w[key] = w[key] or now
    return now - w[key]
end

-- For how long it has been within a step of the same place
local function stays(w, key, x, y, now)
    local s = w[key]
    if not s or math.abs(s.x - x) > O.SPOT or math.abs(s.y - y) > O.SPOT then
        w[key] = { x = x, y = y, at = now }
        return 0
    end
    return now - s.at
end

local function changes(npc, w, o, now)
    if w.kind == o.kind then return end
    w.kind = o.kind
    w.changed = w.changed or {}
    table.insert(w.changed, now)
    if #w.changed > O.CHANGES then table.remove(w.changed, 1) end
    if #w.changed == O.CHANGES and now - w.changed[1] < O.CHANGES_MS then
        tell(npc, now, "changes", string.format("it cannot make up its mind: %d orders in %.0f s", O.CHANGES, (now - w.changed[1]) / 1000))
    end
end

local function beside(npc, now)
    for _, k in ipairs(npc.threat and npc.threat.list or {}) do
        if k.stands and now - k.at < 1000 and T.People.distance(npc.body, k.x, k.y) < O.BESIDE then return true end
    end
    return false
end

local function fights(npc, w, o, now)
    local body, foe = npc.body, o.foe
    local strikes, landed = RemainNative.strikes(body), RemainNative.landed(body)
    if landed ~= w.landed then w.landed, w.strikes = landed, strikes end
    if strikes - w.strikes >= O.AIR then
        tell(npc, now, "air", string.format("%d blows in a row hit nothing", strikes - w.strikes))
    end
    -- One who lies there is let up, and loading takes its time
    local quiet = npc.state == "fighting" and now >= (o.letsUntil or 0) and T.People.distance(body, foe:getX(), foe:getY()) < O.DUEL
    if not quiet or strikes ~= w.struck then w.me, w.foe, w.struck = nil, nil, strikes end
    if not quiet then return end
    local mine, theirs = stays(w, "me", body:getX(), body:getY(), now), stays(w, "foe", foe:getX(), foe:getY(), now)
    if math.min(mine, theirs) > O.DUEL_MS then tell(npc, now, "duel", "neither of them strikes or moves") end
end

function O.look(npc, now)
    local body, o = npc.body, npc.order
    if npc.dead or body:isDead() or body:getVehicle() then return end
    npc.watch = npc.watch or {}
    local w = npc.watch
    -- The self-test decides for its bodies, but how they fight is their own affair
    if npc.test and not npc.wits then
        if o.kind == "fight" then fights(npc, w, o, now) end
        return
    end
    changes(npc, w, o, now)
    -- These take as long as they take
    if npc.loading or npc.entry or npc.fetch or npc.action and (npc.action.binds or npc.action.draws or npc.action.loots) or tostring(npc.bodyState):find("^climb") then
        w.spot, w.me, w.foe, w.beside, w.waits = nil, nil, nil, nil, nil
        return
    end
    local goes = o.kind == "go" or o.kind == "clear" or o.kind == "flee" and not o.shelter
    if not goes then w.spot = nil elseif stays(w, "spot", body:getX(), body:getY(), now) > O.STANDS_MS then
        tell(npc, now, "stands", string.format("it stands about for %.0f s on its way", (now - w.spot.at) / 1000))
    end
    local most = o.after and o.after.kind == "clear" and O.WAITS_HOUSE_MS or o.lingers and O.LINGERS_MS or O.WAITS_MS
    if lasts(w, "waits", o.kind == "hold" and o.backAt ~= nil, now) > most then
        tell(npc, now, "waits", string.format("it has been waiting for %.0f s for things to calm down", (now - w.waits) / 1000))
    end
    if lasts(w, "beside", o.kind ~= "fight" and o.kind ~= "flee" and not T.People.inBlow(body) and beside(npc, now), now) > O.BESIDE_MS then
        tell(npc, now, "beside", "a zombie stands next to it and it does nothing")
    end
    if o.kind == "fight" then fights(npc, w, o, now) else w.landed, w.me, w.foe = nil, nil, nil end
    local left = o.kind == "clear" and o.stage == "rooms" and o.look and o.look.rooms or nil
    if left ~= w.left or o.search then w.left, w.rooms = left, nil end
    if lasts(w, "rooms", left ~= nil, now) > O.ROOMS_MS then
        tell(npc, now, "rooms", string.format("no room more for %.0f s", (now - w.rooms) / 1000))
    end
end

local nextLook = 0
Events.OnTick.Add(function()
    if not T.running or #T.people == 0 or getGameSpeed() == 0 then return end
    local now = T.People.now()
    if now < nextLook then return end
    nextLook = now + O.EVERY_MS
    for _, npc in ipairs(T.people) do
        local ok, err = pcall(O.look, npc, now)
        if not ok and not O.broken then
            O.broken = true
            T.log("ERROR while watching: " .. tostring(err), npc)
        end
    end
end)
Events.OnGameStart.Add(function() nextLook, O.broken = 0, nil end)
