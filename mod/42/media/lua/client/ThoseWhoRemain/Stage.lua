-- How long it has been going on, in four stages, and how good people are by now. By the days that have passed (the months before
-- the start count as well), or as the sandbox says: media/sandbox-options.txt. The game changes the clothes of its own
-- survivors after 10, 30 and 90 days; the fourth stage is ours.

local T = ThoseWhoRemain
local S = {
    DAYS = { 30, 90, 365 },     -- from here on the next stage
    SKILL = 2,                  -- levels up or down for "stronger" and "weaker" ...
    BODY = 1,                   -- ... and for strength and fitness
    force = nil,                -- for tests and the line-up
}
T.Stage = S

local function option(name)
    local o = getSandboxOptions():getOptionByName("ThoseWhoRemain." .. name)
    return o and tonumber(o:getValue()) or nil
end

-- 1: the first month, 2: up to three months, 3: up to a year, 4: more. And whether it follows the days
function S.now()
    if S.force then return S.force, false end
    local chosen = option("Stage") or 1
    if chosen > 1 then return math.min(chosen - 1, #S.DAYS + 1), false end
    local days, stage = getGameTime():getWorldAgeDaysSinceBegin(), 1
    for _, from in ipairs(S.DAYS) do
        if days >= from then stage = stage + 1 end
    end
    return stage, true
end

-- -1 weaker, 0 as the stage has it, 1 stronger
function S.shift() return (option("Skill") or 2) - 2 end

-- A level out of that range
function S.level(range, more)
    local n = ZombRand(range[1], range[2] + 1) + (more or 0) + S.shift() * S.SKILL
    return math.max(0, math.min(10, n))
end

function S.fitness(range)
    return math.max(2, math.min(9, ZombRand(range[1], range[2] + 1) + S.shift() * S.BODY))
end
