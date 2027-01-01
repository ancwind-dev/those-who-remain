-- What an NPC keeps about people it has had to do with: who has struck it, who it had to run from, who has a gun somewhere.
-- It goes into the save with the NPC (Save.lua) and is there after weeks. What it sees and hears at the moment is in Senses.lua,
-- what it makes of both in Will.lua. A new character of the player is somebody else: nobody knows them yet.

require "ThoseWhoRemain/Journal"

local T = ThoseWhoRemain
local M = {
    MOST = 12,              -- so many people; then the one it has met longest ago is forgotten
}
T.Memory = M

local function hoursNow() return getGameTime():getWorldAgeHours() end

-- The same after a load. Nil for zombies and the like
function M.idOf(who)
    for _, npc in ipairs(T.people) do
        if npc.body == who then return npc.id end
    end
    if who ~= getSpecificPlayer(0) then return nil end
    local data = who:getModData()
    if not data.thoseWhoRemain then data.thoseWhoRemain = string.format("player-%.0f-%d", getTimestampMs(), ZombRand(1000000)) end
    return data.thoseWhoRemain
end

-- { id, grudge, beaten, gun, foughtAt, metAt }, or nil: a stranger
function M.of(npc, who)
    local id = npc.knows and M.idOf(who)
    if not id then return nil end
    for _, m in ipairs(npc.knows) do
        if m.id == id then return m end
    end
    return nil
end

-- The same, but it makes a note of a stranger
function M.note(npc, who)
    local id = M.idOf(who)
    if not id then return nil end
    local m = M.of(npc, who)
    if not m then
        npc.knows = npc.knows or {}
        m = { id = id }
        table.insert(npc.knows, m)
        if #npc.knows > M.MOST then
            local oldest = 1
            for i = 2, #npc.knows - 1 do
                if npc.knows[i].metAt < npc.knows[oldest].metAt then oldest = i end
            end
            table.remove(npc.knows, oldest)
        end
    end
    m.metAt = hoursNow()
    return m
end

-- They have had a fight, now. key: "grudge", they have struck it; "beaten", it had to run
function M.fought(npc, who, key)
    local m = M.note(npc, who)
    if m then m[key], m.foughtAt = true, m.metAt end
end

function M.forget(npc, who)
    local m = M.of(npc, who)
    for i = #(npc.knows or {}), 1, -1 do
        if npc.knows[i] == m then table.remove(npc.knows, i) end
    end
end

-- How long ago the last fight was, in hours of the game, or nil
function M.since(m)
    return m and m.foughtAt and hoursNow() - m.foughtAt or nil
end

-- For the journal: "", or what it remembers
function M.describe(m)
    local all = {}
    if m and m.grudge then table.insert(all, "they have struck me") end
    if m and m.beaten then table.insert(all, "I had to run from them") end
    if m and m.gun then table.insert(all, "they have a gun") end
    return table.concat(all, ", ")
end
