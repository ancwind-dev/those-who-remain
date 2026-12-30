-- Getting in through a window. The game's pathfinding takes a shut window for a wall, and a locked door for a way in:
-- even next to an open window it leads to the door (seen in game, Kin 0.0.3). So when a walk ends short of the goal, the
-- NPC picks a window that leads there, walks up to it, opens it, or breaks it and clears the glass, and climbs
-- through by itself. Only then the pathfinder is asked again, from the other side.
-- It opens a window as a player does, not knowing whether it is locked, and holds on until the game has decided: it
-- opens, or the lock breaks and it never will. Only then, or when the arms are tired, it is smashed. The Java side does the last step (WindowOpenHook).

require "ThoseWhoRemain/Journal"
require "TimedActions/ISTimedActionQueue"
require "TimedActions/ISOpenCloseWindow"
require "TimedActions/ISSmashWindow"
require "TimedActions/ISRemoveBrokenGlass"
require "TimedActions/ISClimbThroughWindow"

local T = ThoseWhoRemain
local W = {
    NEAR_NPC = 8,           -- tiles searched around the NPC ...
    NEAR_GOAL = 12,         -- ... and around its goal
    MAX_TRIED = 4,          -- windows per order
    OTHER_ROOM = 5,         -- one that leads into another room than the goal's costs so many tiles more
    OPEN_BONUS = 15,        -- an open window is worth this many tiles more
    PANE = 4,               -- one that cannot be opened, only broken, costs so many tiles more
    MAX_WORK = 5,           -- actions on one window
    MAX_PULLS = 2,          -- times to take hold of it before breaking it
    PULL_MS = 15000,        -- a lock that neither gives nor breaks: tired after this long
    STATE_MS = 12000,       -- no animation at a window lasts longer
    START_MS = 1500,        -- the body may take this long to begin one
    MAX_CLIMBS = 3,         -- tries to get through one window
}
T.Windows = W

local function passable(window)
    return window:IsOpen() or (window:isSmashed() and window:isGlassRemoved())
end

-- Some have no sash at all: a player sees that and does not pull at them
local function onlyGlass(window)
    return window:isPermaLocked() or not (window:IsOpen() or window:canOpen())
end

local function distance(square, x, y)
    local dx, dy = square:getX() - x, square:getY() - y
    return math.sqrt(dx * dx + dy * dy)
end

local function where(square)
    return string.format("%d,%d", square:getX(), square:getY())
end

-- A window stands on the north or the west edge of its square
local function otherSide(window)
    local s = window:getSquare()
    if not s then return nil end
    if window:isNorth() then return getCell():getGridSquare(s:getX(), s:getY() - 1, s:getZ()) end
    return getCell():getGridSquare(s:getX() - 1, s:getY(), s:getZ())
end

-- Would this window help? Its far side must be in the building the goal is in, or outside if the goal is.
local function consider(npc, window, list)
    local a, b = window:getSquare(), otherSide(window)
    if not a or not b or npc.triedWindows[window] then return end
    if window:isInvincible() or window:isBarricaded() then return end
    local body, goal = npc.body, npc.order
    local here = body:getCurrentSquare()
    local target = getCell():getGridSquare(goal.x, goal.y, goal.z)
    if not here or not target then return end
    local room = here:getRoom()
    local near, far = a, b
    local aSame, bSame = a:getRoom() == room, b:getRoom() == room
    if (bSame and not aSame) or (aSame == bSame
            and distance(b, body:getX(), body:getY()) < distance(a, body:getX(), body:getY())) then
        near, far = b, a
    end
    if far:getBuilding() ~= target:getBuilding() then return end
    -- Not back into a room it has found no way from (Kin 0.0.13: in and out of the living room for the garage)
    local into = far:getRoom()
    if into and into ~= target:getRoom() and (into == goal.from or npc.deadEnds[into]) then return end
    table.insert(list, { window = window, near = near, far = far,
        cost = distance(near, body:getX(), body:getY()) + distance(far, goal.x, goal.y)
            - (passable(window) and W.OPEN_BONUS or 0) + (into ~= target:getRoom() and W.OTHER_ROOM or 0)
            + (not window:isSmashed() and onlyGlass(window) and W.PANE or 0) })
end

local function search(npc, cx, cy, radius, list, seen)
    local z, cell = npc.order.z, getCell()
    for x = math.floor(cx) - radius, math.floor(cx) + radius do
        for y = math.floor(cy) - radius, math.floor(cy) + radius do
            local square = cell:getGridSquare(x, y, z)
            local window = square and square:getWindow()
            if window and not seen[window] then
                seen[window] = true
                consider(npc, window, list)
            end
        end
    end
end

-- Choose a window for the present order; false when there is none left to try
function W.begin(npc)
    npc.triedWindows = npc.triedWindows or {}
    npc.windowsTried = npc.windowsTried or 0
    if npc.windowsTried >= W.MAX_TRIED or math.floor(npc.body:getZ()) ~= npc.order.z then return false end
    npc.deadEnds = npc.deadEnds or {}
    local here = npc.body:getCurrentSquare() and npc.body:getCurrentSquare():getRoom()
    if here then npc.deadEnds[here] = true end
    -- The last window led in there, and from there it had to come back here
    if npc.gotInto then npc.deadEnds[npc.gotInto] = true end
    local list, seen = {}, {}
    search(npc, npc.body:getX(), npc.body:getY(), W.NEAR_NPC, list, seen)
    search(npc, npc.order.x, npc.order.y, W.NEAR_GOAL, list, seen)
    local best
    for _, c in ipairs(list) do
        if not best or c.cost < best.cost then best = c end
    end
    if not best then
        T.note(npc, "windows: none that would lead there")
        return false
    end
    npc.triedWindows[best.window] = true
    npc.windowsTried = npc.windowsTried + 1
    npc.gotInto = best.far:getRoom()
    npc.entry = { window = best.window, near = best.near, far = best.far, walks = 0, work = 0, climbs = 0, pulls = 0 }
    T.log("trying the window at " .. where(best.window:getSquare()) .. " (" .. #list .. " to choose from), from "
        .. where(best.near) .. " to " .. where(best.far), npc)
    return true
end

local function drop(npc, why, problem)
    T.log((problem and "PROBLEM window: " or "window: ") .. why, npc)
    npc.entry = nil
    return "failed"
end

-- Is the body on the far side of the window by now?
local function across(body, e)
    local s = e.window:getSquare()
    local inside                            -- on the window's own square's side of its edge
    if e.window:isNorth() then inside = body:getY() >= s:getY() else inside = body:getX() >= s:getX() end
    return inside == (e.far == s)
end

local function climb(npc, e, now, start)
    if e.climbs >= W.MAX_CLIMBS then return drop(npc, "could not climb through in " .. e.climbs .. " tries", true) end
    if not e.window:canClimbThrough(npc.body) then
        return drop(npc, "it is open, but the game will not let me climb", true)
    end
    e.climbs = e.climbs + 1
    e.climbAt = now
    T.note(npc, "window: the way is open, climbing")
    start(npc, ISClimbThroughWindow:new(npc.body, e.window, 0))
    return "busy"
end

-- After climb(): nil when it has to be tried again
local function climbing(npc, e, now)
    local body = npc.body
    local state = tostring(body:getCurrentActionContextStateName())
    local spent = now - e.climbAt
    if state:find("climb") or state == "falldown" or state == "onground" or state == "getup" then
        if spent < W.STATE_MS then return "busy" end
        return drop(npc, "stuck in it, body " .. state, true)
    end
    if across(body, e) then
        T.log(string.format("window: I am through, %.1f s", spent / 1000), npc)
        npc.entry = nil
        return "ready"
    end
    if spent < W.START_MS then return "busy" end
    T.note(npc, "window: still on the same side, body " .. state)
    e.climbAt = nil
    return nil
end

-- Take the hands off a window that is being pulled at
function W.letGo(body)
    if tostring(body:getCurrentActionContextStateName()) == "openwindow" then body:setVariable("bOpenWindow", false) end
end

-- After taking hold of it: true while there is nothing to do but wait
local function pulling(npc, e, now)
    local body = npc.body
    local state = tostring(body:getCurrentActionContextStateName())
    if e.held and now - e.heldAt > 1000 then
        T.note(npc, "window: I was disturbed, once more")
        e.pullAt, e.pulls, e.work = nil, e.pulls - 1, e.work - 1
        return false
    end
    local spent = now - e.pullAt
    if state == "openwindow" then
        e.held, e.heldAt = true, now
        if spent > W.PULL_MS and not e.window:IsOpen() and not e.tired then
            e.tired = true
            T.note(npc, string.format("window: does not give in %.0f s", spent / 1000))
            W.letGo(body)
        end
        return true
    end
    if not e.held and spent < W.START_MS then return true end
    if not passable(e.window) then
        if not e.held then T.note(npc, "WARN window: the body did not take hold of it, body " .. state) end
        if e.held and not e.tired then
            T.note(npc, string.format("window: it will not open, I know after %.1f s", spent / 1000))
        end
        if e.held or e.pulls >= W.MAX_PULLS then e.force = true end
    end
    e.pullAt = nil
    return false
end

-- One step of the present window; called while no action is running. "busy", "ready" (on the other side) or "failed".
-- start(npc, action) and walk(npc, square) come from People.lua.
function W.step(npc, now, start, walk)
    local e, body = npc.entry, npc.body
    local window = e.window
    if e.climbAt then
        local result = climbing(npc, e, now)
        if result then return result end
    end
    if window:getObjectIndex() == -1 then return drop(npc, "it is gone") end
    -- Hit or bitten meanwhile: that try does not count, and the next one waits for the body
    if tostring(body:getCurrentActionContextStateName()):find("^hitreaction") then
        if not e.hit then
            e.hit = true
            T.note(npc, "window: I am being hit, it has to wait")
            if e.pullAt or e.smashAt and not window:isSmashed() then e.work = math.max(0, e.work - 1) end
            if e.pullAt then e.pulls = math.max(0, e.pulls - 1) end
            e.walks = math.max(0, e.walks - 1)
            e.pullAt, e.smashAt = nil, nil
        end
        return "busy"
    end
    e.hit = nil
    if e.pullAt and pulling(npc, e, now) then
        if now - e.pullAt < W.PULL_MS + W.STATE_MS then return "busy" end
        return drop(npc, "stuck pulling at it", true)
    end
    if body:getCurrentActionContextStateName() == "smashwindow" and now - (e.smashAt or now) < W.STATE_MS then return "busy" end
    local here = body:getCurrentSquare()
    if here ~= e.near then
        if e.walks >= 3 then return drop(npc, "cannot get to it") end
        e.walks = e.walks + 1
        walk(npc, e.near)
        return "busy"
    end
    if window:isBarricaded() then return drop(npc, "it is barricaded") end
    if passable(window) then return climb(npc, e, now, start) end
    if e.work >= W.MAX_WORK then return drop(npc, "still shut after " .. e.work .. " tries", true) end
    e.work = e.work + 1
    if window:isSmashed() then
        T.note(npc, "window: clearing the glass")
        start(npc, ISRemoveBrokenGlass:new(body, window))
    elseif e.force or onlyGlass(window) then
        T.note(npc, "window: " .. (e.pulls > 0 and "it does not give way" or onlyGlass(window) and "only glass, nothing to open" or window:isLocked() and "locked" or "does not open") .. ", breaking it")
        e.smashAt = now
        start(npc, ISSmashWindow:new(body, window))
    else
        T.note(npc, "window: trying to open it")
        e.pullAt, e.held, e.tired = now, false, false
        e.pulls = e.pulls + 1
        start(npc, ISOpenCloseWindow:new(body, window))
    end
    return "busy"
end
