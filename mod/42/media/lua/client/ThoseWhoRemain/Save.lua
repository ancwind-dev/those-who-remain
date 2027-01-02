-- NPCs live as long as the save does. The game itself writes and reads the body, exactly as it does the player's
-- (IsoPlayer.save and load behind RemainNative.pack and unpack): things, wounds, skills, needs, looks, voice. Here is the
-- rest: what the NPC knows, its orders, and who is where.
--   when       with the game (sleep, quit), and every 10 s, as the game does with the player: a crash costs no more
--   far away   the world around an NPC unloads: it waits in S.stored and comes back when the player does. Time stands
--              still for it meanwhile
--   tests      bodies made by the self-test and the measurement are never written
--   trouble    whoever cannot be brought back stays in the file, for a later version of the mod
-- The game does not write such bodies with the map (IsoGridSquare.save knows corpses only), so nobody is there twice.

require "ThoseWhoRemain/Journal"

local T = ThoseWhoRemain
local S = {
    EVERY_MS = 10000,       -- PlayerDB.saveToDbPeriod
    LOOK_MS = 1000,
    BACK_TILES = 6,         -- back so much nearer than it was taken out, or it would come and go
    SLOW_MS = 20,           -- a save that takes longer is written down
    stored = {},            -- records of those who are not in the world now
}
T.Save = S

-- The body in one line: must be the same before and after
function S.outline(body)
    local function name(item) return item and item:getType() or "nothing" end
    local worn, clothes = body:getWornItems(), {}
    for i = 0, worn:size() - 1 do table.insert(clothes, name(worn:getItemByIndex(i))) end
    return string.format("%d things, %.1f kg, %s and %s in hands, health %.0f, fitness %d, strength %d, worn: %s",
        body:getInventory():getItems():size(), body:getInventoryWeight(), name(body:getPrimaryHandItem()),
        name(body:getSecondaryHandItem()), body:getBodyDamage():getOverallBodyHealth(), body:getPerkLevel(Perks.Fitness),
        body:getPerkLevel(Perks.Strength), table.concat(clothes, " "))
end

local function hoursNow()
    return getGameTime():getWorldAgeHours()
end

-- Everything about an NPC that can be written down. What is measured in this session's milliseconds is left out.
local function record(npc)
    local body, o = npc.body, npc.order
    while o.after or o.before do o = o.after or o.before end        -- what it was told, not what came in between
    local packed = RemainNative.pack(body)
    if not packed then
        if not npc.packTold then T.log("PROBLEM cannot be saved: " .. tostring(RemainNative.lastError()), npc) end
        npc.packTold = true
        return npc.lastRecord       -- as it was the last time, better than nothing
    end
    npc.packTold = nil
    npc.lastRecord = { body = packed, id = npc.id, name = npc.name, outfit = npc.outfit, past = npc.past, x = body:getX(), y = body:getY(),
        z = math.floor(body:getZ()), hours = hoursNow(), outline = S.outline(body), losses = npc.losses, knows = npc.knows, nerve = npc.nerve, nature = npc.nature, looted = npc.looted, pace = npc.pace == "sneak" and "walk" or npc.pace, test = npc.test,
        order = o.kind == "go" and { kind = "go", x = o.x, y = o.y, z = o.z } or { kind = "hold" } }
    return npc.lastRecord
end

-- Out of the world, but not lost
function S.put(npc, why, broken)
    local r = record(npc)
    if not r then
        T.log("PROBLEM lost: " .. why, npc)
        return
    end
    r.broken = broken
    table.insert(S.stored, r)
    T.log(string.format("waits outside the world at %.0f,%.0f,%d (%s): %s", r.x, r.y, r.z, why, r.outline), npc)
    return r
end

local lastCount, troubleTold = 0, nil

function S.write(why)
    if not S.open then return end
    local began, all, live = getTimestampMs(), {}, 0
    for _, npc in ipairs(T.people) do
        if not npc.test and not npc.dead and not npc.body:isDead() then
            local r = record(npc)
            if r then
                table.insert(all, r)
                live = live + 1
            end
        end
    end
    for _, r in ipairs(S.stored) do
        if not r.test then table.insert(all, r) end
    end
    -- Nobody now and nobody before: no file in saves without NPCs
    if #all == 0 and lastCount == 0 then return end
    local trouble = RemainNative.store(all)
    if trouble ~= "" then
        if trouble ~= troubleTold then T.log("PROBLEM NPCs are not saved: " .. trouble) end
        troubleTold = trouble
        return
    end
    local took = getTimestampMs() - began
    if why or troubleTold or #all ~= lastCount or took > S.SLOW_MS then
        T.note(nil, string.format("saved%s: %d NPCs here, %d outside the world, %.0f KB in %d ms",
            why and " " .. why or "", live, #S.stored, RemainNative.storedBytes() / 1024, took))
    end
    lastCount, troubleTold, S.savedAt = #all, nil, getTimestampMs()
end

local function gapTo(player, r)
    local dx, dy = player:getX() - r.x, player:getY() - r.y
    return math.sqrt(dx * dx + dy * dy)
end

-- Into the world again. Something may stand there now: then next to it. Returns the NPC, or nil.
local function bring(r, square)
    for _, npc in ipairs(T.people) do
        if npc.id == r.id then
            T.log("PROBLEM a twin: is here already, the one from the file is thrown away", npc)
            return nil
        end
    end
    local free = T.People.standable(square)
    local x, y = r.x, r.y
    if free and free ~= square then x, y = free:getX() + 0.5, free:getY() + 0.5 end
    local body = RemainNative.unpack(r.body, x, y, r.z)
    if not body then
        r.broken = true
        T.log("PROBLEM cannot come back, stays in the file: " .. tostring(RemainNative.lastError()), r)
        return nil
    end
    local npc = T.People.adopt(body, r.name, r.id)
    npc.outfit, npc.past, npc.losses, npc.test, npc.knows = r.outfit, r.past, r.losses, r.test, r.knows
    npc.nerve, npc.nature, npc.looted = r.nerve, r.nature, r.looted
    npc.lastRecord = r          -- until there is a newer one
    T.People.setPace(npc, r.pace or "walk")
    local now = S.outline(body)
    T.log(string.format("is back at %.1f,%.1f,%d after %.1f h: %s", x, y, r.z, hoursNow() - r.hours, now), npc)
    if now ~= r.outline then T.log("PROBLEM not the same as before: " .. tostring(r.outline), npc) end
    T.Arms.hangAgain(npc)
    T.Look.skills(npc)          -- those saved before 0.1.0 have none
    local o = r.order or {}
    if o.kind == "go" then
        local goal = getCell():getGridSquare(o.x, o.y, o.z)
        if goal then T.People.go(npc, goal) else T.log("the place I was sent to is not loaded, staying here", npc) end
    end
    return npc
end

-- One that waits comes back now, wherever the player is; for the self-test
function S.bringNow(r)
    local square = getCell():getGridSquare(math.floor(r.x), math.floor(r.y), r.z)
    for i = #S.stored, 1, -1 do
        if S.stored[i] == r and square then
            table.remove(S.stored, i)
            local npc = bring(r, square)
            if r.broken then table.insert(S.stored, r) end
            return npc
        end
    end
    return nil
end

local nextLook, nextWrite = 0, 0
function S.tick(player)
    local now = getTimestampMs()
    if now >= nextLook then
        nextLook = now + S.LOOK_MS
        for i = #S.stored, 1, -1 do
            local r = S.stored[i]
            if not r.broken and not r.waits and gapTo(player, r) <= T.People.FAR_TILES - S.BACK_TILES then
                local square = getCell():getGridSquare(math.floor(r.x), math.floor(r.y), r.z)
                if square then
                    table.remove(S.stored, i)
                    local ok, err = pcall(bring, r, square)
                    if not ok then T.log("ERROR while coming back: " .. tostring(err), r) end
                    if r.broken then table.insert(S.stored, r) end
                    break       -- one at a time
                end
            end
        end
    end
    if now >= nextWrite then
        nextWrite = now + S.EVERY_MS
        S.write()
    end
end

-- The save's own mod list (mods.txt) is written from "currentGame" when a game starts. The game fills that from
-- "default" on the button for a solo game, but not when the last save is deleted and the new game screen opens by
-- itself (LoadGameScreen:onDeleteModalClick): the save then plays with mods once, and without them ever after.
local function listed()
    return ActiveMods.getById("currentGame"):isModActive("ThoseWhoRemain")
end

-- We run, so a list without us is not the one in use: do what the button does
Events.OnMainMenuEnter.Add(function()
    S.listFilled = nil
    local default = ActiveMods.getById("default")
    if listed() or not default:isModActive("ThoseWhoRemain") then return end
    ActiveMods.getById("currentGame"):copyFrom(default)
    S.listFilled = true
end)

-- A save has been loaded
function S.load()
    S.stored, S.open, S.savedAt = {}, true, nil
    lastCount, troubleTold, nextLook, nextWrite = 0, nil, 0, getTimestampMs() + S.EVERY_MS
    if S.listFilled then T.note(nil, "the game's mod list for a new save was without us, filled in the menu") end
    if not listed() then T.log("PROBLEM this save does not list our mod: the next time it is loaded without mods and NPCs") end
    local list = RemainNative.recall()
    local trouble = RemainNative.lastError()
    if trouble then T.log("PROBLEM with the saved NPCs: " .. tostring(trouble)) end
    for _, r in ipairs(list or {}) do
        r.broken, r.losses = nil, nil       -- another try each time the game is loaded
        table.insert(S.stored, r)
        T.note(r, string.format("in the save: at %.0f,%.0f,%d, %s", r.x, r.y, r.z, tostring(r.outline)))
    end
    lastCount = #S.stored
    T.log(#S.stored == 0 and "no NPCs in this save" or #S.stored .. " NPCs in this save")
end

-- For the debug window: how many wait elsewhere, seconds since the last save
function S.status()
    return #S.stored, S.savedAt and math.floor((getTimestampMs() - S.savedAt) / 1000) or nil
end

Events.OnSave.Add(function()
    if not T.running then return end
    S.write("with the game")
    T.Journal.flush()       -- there may be no next tick
end)
