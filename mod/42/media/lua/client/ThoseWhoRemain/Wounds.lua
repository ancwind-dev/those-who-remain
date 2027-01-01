-- Its own wounds. How bad they are decides whether it goes on with a fight (Will.lua); as soon as nobody is at it any more it
-- bandages them, those that bleed first, with what it carries: bandages, rags, in the worst case dirty ones. A bandage takes the
-- time and has the effect it has for a player, and the game's own rules do the rest. The game's action for it is no good for us:
-- it draws into the health window of the real player (ISApplyBandage), so this one is ours, see Arms.lua.

require "ThoseWhoRemain/Journal"
require "ThoseWhoRemain/Arms"
require "TimedActions/ISBaseTimedAction"

local T = ThoseWhoRemain
local N = {
    QUIT = 40,              -- health: below this it has had enough, one that dares more later, one that dares less sooner ...
    BLEEDS = 6,             -- ... and for each wound that bleeds so much sooner: it goes on losing blood on the way ...
    QUIT_MOST = 75,         -- ... but not above this
    FINISH = 0.6,           -- with the foe on the ground it goes on down to this part of it
    SAFE = 15,              -- tiles: it takes the time for it with nobody in sight this near ...
    SAFE_GUN = 36,          -- ... this near with a gun in the hands ...
    SAFE_CALM = 6,          -- ... or this near, for one it wants nothing of ...
    GONE_MS = 2500,         -- ... and nobody it has seen or heard a moment ago so near that they would be here before it is done:
    THEIRS = 4.5,           -- tiles a second, running ...
    MARGIN = 0.5,           -- ... and so many seconds to get up and away
    TIME = 120,             -- the game's time for a bandage ...
    SKILL = 4,              -- ... for each level in first aid so much less ...
    BAG = 30,               -- ... and to get it out of the bag
    CHECK_MS = 1000,
    TRIES = 4,              -- disturbed so many times: ...
    LATER_MS = 8000,        -- ... later
    NOTHING_MS = 30000,     -- nothing to do it with: look again so much later
}
T.Wounds = N

local function off(npc) return npc.dead or npc.test and not npc.wits end

function N.bleeding(npc) return npc.body:getBodyDamage():getNumPartsBleeding() end

-- Below this health it gives up a fight
function N.limit(npc)
    return math.min(N.QUIT_MOST, N.QUIT / T.Head.nerve(npc) + N.BLEEDS * N.bleeding(npc))
end

-- Has it had enough? part: of the limit
function N.enough(npc, part)
    return npc.body:getBodyDamage():getOverallBodyHealth() < N.limit(npc) * (part or 1)
end

----- what to do it with -----

local function dirty(item) return item:getType():find("Dirty") ~= nil or item:isInfected() end

local function worth(item) return item:getBandagePower() - (dirty(item) and 100 or 0) end

-- The best one, and how many clean ones there are
local function bandage(body)
    local all, best, clean = body:getInventory():getAllEvalRecurse(function(item) return item:isCanBandage() end), nil, 0
    for i = 0, all:size() - 1 do
        local item = all:get(i)
        if not dirty(item) then clean = clean + 1 end
        if not best or worth(item) > worth(best) then best = item end
    end
    return best, clean
end

-- The wound to be seen to first. others: also one that does not bleed
local function worst(body, others)
    local parts, best, bestScore = body:getBodyDamage():getBodyParts(), nil, 0
    for i = 0, parts:size() - 1 do
        local part = parts:get(i)
        if not part:bandaged() then
            local score = part:bleeding() and 1000 + part:getBleedingTime() + part:getDeepWoundTime()
                or others and part:getBiteTime() + part:getDeepWoundTime() + part:getCutTime() + part:getScratchTime() or 0
            if score > bestScore then best, bestScore = part, score end
        end
    end
    return best
end

----- bandaging -----

local Bind = ISBaseTimedAction:derive("ThoseWhoRemainBind")

function Bind:isValid()
    local from = self.item:getContainer()
    return from ~= nil and from:isInCharacterInventory(self.character) and not self.part:bandaged()
end

function Bind:start()
    self:setActionAnim(CharacterActionAnims.Bandage)
    self:setAnimVariable("BandageType", ISHealthPanel.getBandageType(self.part))
    self:setOverrideHandModels(nil, nil)
    self.character:reportEvent("EventBandage")
    self.sound = self.character:getEmitter():playSound("FirstAidApplyBandage")
end

local function silent(action)
    if action.sound then action.character:getEmitter():stopSound(action.sound) end
end

function Bind:stop()
    silent(self)
    ISBaseTimedAction.stop(self)
end

-- As in ISApplyBandage:complete
function Bind:perform()
    silent(self)
    local body, item = self.character, self.item
    local life = dirty(item) and 0 or ZombRandFloat((self.level + 1) * 0.5, self.level + 1) + item:getBandagePower()
    body:getBodyDamage():SetBandaged(self.part:getIndex(), true, life, item:isAlcoholic(), item:getFullType())
    if item:isInfected() then self.part:SetInfected(true) end
    item:getContainer():Remove(item)
    ISBaseTimedAction.perform(self)
end

function Bind:new(body, item, part)
    local o = ISBaseTimedAction.new(self, body)
    o.item, o.part, o.binds, o.level = item, part, true, body:getPerkLevel(Perks.Doctor)
    o.stopOnWalk, o.stopOnAim, o.stopOnRun = false, false, true
    o.useProgressBar, o.ignoreHandsWounds = false, true
    o.maxTime = N.TIME - N.SKILL * o.level + (item:getContainer() == body:getInventory() and 0 or N.BAG)
    return o
end

-- Seconds it still takes
local function left(action)
    return (1 - (action.action and action:getJobDelta() or 0)) * action.maxTime / 48
end

-- Nobody is at it, and nobody will be before it is done. In 0.7.0 steps ten tiles away made it drop a bandage half a second
-- before the end
local function safe(npc, now)
    local binding = npc.action and npc.action.binds and npc.action
    local reach = ((binding and left(binding) or N.TIME / 48) + N.MARGIN) * N.THEIRS
    if npc.threat and #npc.threat.list > 0 then return false end
    for _, t in ipairs(npc.traces or {}) do
        local calm = npc.will and npc.will.who == t.who and npc.will.mode == "watch" and npc.will.why ~= "nowhere" and npc.will.why ~= "far"
        local armed = t.sees and t.g and (t.g.arms == "gun" or t.g.arms == "gun away")
        local near = calm and N.SAFE_CALM or t.sees and t.g and t.g.arms == "gun" and N.SAFE_GUN or t.sees and (armed or not binding) and math.max(reach, N.SAFE) or reach
        if t.at and t.how ~= "glimpse" and (t.sees or now - t.at < N.GONE_MS) and T.People.distance(npc.body, t.x, t.y) < near then return false end
    end
    return true
end

-- At a bandage, and there is time to finish it? Or just done with it
function N.finishing(npc, now)
    return npc.action ~= nil and npc.action.binds == true and (not T.People.busy(npc) or safe(npc, now))
end

local function ended(npc, now)
    local a = npc.action
    npc.action = nil
    if a.part:bandaged() then
        npc.binds, npc.bound = 0, (npc.bound or 0) + 1
        T.log(string.format("bandaged, with %s. Health %.0f, %d more bleeding", a.item:getType(), npc.body:getBodyDamage():getOverallBodyHealth(), N.bleeding(npc)), npc)
    else
        npc.binds = (npc.binds or 0) + 1
        T.note(npc, "did not get to bandage it (" .. npc.binds .. ")")
        if npc.binds >= N.TRIES then npc.binds, npc.bindAt = 0, now + N.LATER_MS end
    end
end

-- For tests: two cuts that bleed, and so much health less
function N.cut(npc, less)
    local damage = npc.body:getBodyDamage()
    local done = 0
    for i = 0, damage:getBodyParts():size() - 1 do
        local part, kind = damage:getBodyParts():get(i), nil
        kind = tostring(part:getType())
        if done < 2 and (kind == "ForeArm_L" or kind == "UpperArm_R") then
            part:setCut(true)
            done = done + 1
        end
    end
    if less > 0 then damage:ReduceGeneralHealth(less) end
    return done
end

-- Whenever there is time for it. What it is doing about it, or nil. On its way somewhere it stops only for what bleeds
function N.step(npc, now)
    local P, body = T.People, npc.body
    if off(npc) then return nil end
    if npc.action and npc.action.binds then
        if P.busy(npc) then
            if safe(npc, now) then return "bandaging" end
            T.note(npc, "no time for bandages now")
            P.halt(npc)
            return nil
        end
        ended(npc, now)
    end
    if now < (npc.bindAt or 0) or npc.fetch or npc.loading or P.busy(npc) and not npc.action.location then return nil end
    local resting = npc.order.kind == "hold"
    local part = worst(body, resting)
    if not part then
        npc.bindAt = now + N.CHECK_MS
        return nil
    end
    if P.inBlow(body) or T.Arms.helpless(npc) or not safe(npc, now) then return nil end
    local item, clean = bandage(body)
    if not part:bleeding() and (clean < 2 or dirty(item)) then      -- the last one is for a wound that bleeds
        npc.bindAt = now + N.NOTHING_MS
        return nil
    end
    if not item then
        npc.bindAt = now + N.NOTHING_MS
        T.log(string.format("nothing to bandage myself with, %d wounds bleeding", N.bleeding(npc)), npc)
        return nil
    end
    T.note(npc, string.format("I bandage a wound%s, with %s", part:bleeding() and " that bleeds" or "", item:getType()))
    P.start(npc, Bind:new(body, item, part))
    npc.moved = nil
    return "bandaging"
end
