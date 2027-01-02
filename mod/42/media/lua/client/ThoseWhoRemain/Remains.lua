-- Going through the things of the dead. Whom it has fought and seen die, the player as well: that one always, as soon as nobody is at it
-- and its wounds are seen to. Others it comes across only when it has nothing else to do, all is quiet and it lacks something; and a zombie only for
-- what is to be seen on it, a bag on its back, a pistol in its holster. What is in the pockets nobody knows before.
-- It takes what it lacks and no more, as in a house (Loot.lua does that), and what is useless and heavy in a bag stays there. So one
-- may meet it again with one's own backpack and axe. Who dies drops what was in the hands: it looks around the body as well.
-- The order is "strip": dead: of RemainNative.dead; mine: it has fought this one; before: what it goes on with.

require "ThoseWhoRemain/Journal"
require "ThoseWhoRemain/Loot"
require "ThoseWhoRemain/Siren"

local T = ThoseWhoRemain
local R = {
    LOOK_MS = 1500,
    TILES = 12,
    SPOILS_MS = 180000,     -- so long after the fight it still means to ...
    SPOILS_TILES = 4,       -- ... look for them this near to where they fell
    FELL_MS = 2500,         -- it takes a moment until they lie there
    STAYS_MS = 9000,        -- with other things to do it waits so long for that
    TURNS = 3,              -- done with one it looks round for another
    NEED = 0.5,             -- lacks so much: worth a stranger's pockets
    FAR = 0.12,             -- a tile counts so much against it
    AROUND = 2.5,           -- tiles around the body: what they held lies there
    HEAR_MS = 500,
    LONGEST = 60000,
    AGAIN_MS = 30000,       -- disturbed: not again before this
    LIGHT = 0.5,            -- kg: of no use, but it does not bother to throw it out of the bag
    LEAST = 3,              -- kg in the bag it can carry always
}
T.Remains = R

local function off(npc) return R.off or T.Loot.off or npc.dead or npc.test and not npc.loots end

local function gone(d) return d.dead:getStaticMovingObjectIndex() == -1 end

-- Kept with the body, so that it is there after a load
function R.searched(npc, dead)
    local by = dead:getModData().thoseWhoRemainSearched
    return by ~= nil and by:find(npc.id, 1, true) ~= nil
end

local function mark(npc, d)
    local data = d.dead:getModData()
    if not R.searched(npc, d.dead) then data.thoseWhoRemainSearched = (data.thoseWhoRemainSearched or "") .. npc.id .. ";" end
end

-- Fight.lua: somebody it has fought is dead
function R.won(npc, foe)
    npc.spoils = { x = foe:getX(), y = foe:getY(), at = T.People.now() }
    npc.remainsAt = T.People.now() + R.FELL_MS
end

function R.waits(npc) return npc.spoils ~= nil and not off(npc) end

----- which one -----

local function quiet(npc) return #(npc.known or {}) == 0 and RemainNative.heard(npc.body, T.Clear.HEAR_TILES) == 0 end

-- The best thing that is to be seen on it, and what for
local function seen(npc, d, needs)
    local best, kind, most = nil, nil, 0
    for _, item in ipairs(d.shown) do
        local for_, good = T.Loot.use(npc, item)
        -- Whether a gun is loaded is not to be seen
        if T.Loot.firearm(item) then for_, good = #T.Guns.carried(npc.body) == 0 and "gun" or nil, 1 end
        local score = for_ and (needs[for_] + 0.1) * good or 0
        if score > most then best, kind, most = item, for_, score end
    end
    return best, kind, most
end

-- One to go to, and why; mine: whom it has fought
local function choose(npc, now, free)
    local sp, needs = npc.spoils, T.Loot.needs(npc)
    local need, kind = T.Loot.most(npc)
    local best, bestScore, why
    for _, d in ipairs(RemainNative.dead(npc.body, R.TILES) or {}) do
        if not R.searched(npc, d.dead) then
            if sp and d.human and math.sqrt((d.x - sp.x) ^ 2 + (d.y - sp.y) ^ 2) < R.SPOILS_TILES then
                return d, "I go through the things of " .. d.name, true
            end
            local score, says = 0, nil
            if free and d.human and need >= R.NEED then
                score, says = need, string.format("a dead body, and I lack something: %s", kind)
            elseif free and not d.human then
                local item, for_, most = seen(npc, d, needs)
                if item then score, says = most, string.format("a dead zombie has a %s on it: for %s", item:getType(), for_) end
            end
            score = score / (1 + R.FAR * d.gap)
            if score > 0 and (not best or score > bestScore) then best, bestScore, why = d, score, says end
        end
    end
    return best, why, false
end

local function begin(npc, d, why, mine, now)
    local P, o = T.People, npc.order
    -- Nobody has told it to stand where it stands
    local before = (o.kind ~= "hold" or o.after) and P.interrupted(npc) or nil
    T.log(string.format("%s. %.1f tiles away", why, d.gap), npc)
    P.order(npc, { kind = "strip", dead = d, mine = mine, before = before, pace = P.usual(npc), since = now, loot = true, opened = {}, opens = 0, took = {}, manner = "calm" })
    P.setPace(npc, "walk")
end

-- Every thought: is there something for it?
function R.step(npc, now)
    if off(npc) or now < (npc.remainsAt or 0) then return end
    npc.remainsAt = now + R.LOOK_MS
    local P, body, o = T.People, npc.body, npc.order
    if npc.spoils and now - npc.spoils.at > R.SPOILS_MS then npc.spoils = nil end
    local sp = npc.spoils
    local free = o.kind == "hold" and not npc.told and not o.after and not o.backAt and not npc.will
    if not free and not (sp and (o.kind == "hold" or o.kind == "go" or o.kind == "clear")) then return end
    if npc.will and npc.will.mode ~= "watch" or npc.threat and #npc.threat.list > 0 or npc.struckBy or npc.fetch or npc.loading or npc.entry or npc.detour then return end
    if P.inBlow(body) or T.Arms.helpless(npc) or P.busy(npc) and not npc.action.location or T.Wounds.bleeding(npc) > 0 then return end
    free = free and now >= (npc.stripsAt or 0) and not T.Siren.shuns(nil, body:getX(), body:getY()) and quiet(npc)
    if not free and not sp then return end
    local d, why, mine = choose(npc, now, free)
    if d then return begin(npc, d, why, mine, now) end
    if o.kind ~= "hold" or P.busy(npc) then return end
    if sp then
        body:faceLocationF(sp.x, sp.y)
    elseif free and npc.turns then
        npc.turnTo = npc.turnTo + 2 * math.pi / (R.TURNS + 1)
        body:faceLocationF(body:getX() + 5 * math.cos(npc.turnTo), body:getY() + 5 * math.sin(npc.turnTo))
        npc.turns = npc.turns > 1 and npc.turns - 1 or nil
    end
end

----- at it -----

local function over(npc, o, why)
    local P = T.People
    if o.opened[o.dead.box] then mark(npc, o.dead) end
    if o.mine then npc.spoils = nil end
    T.log(string.format("done with the body of %s, %s: took %s", o.dead.name, why, #o.took > 0 and table.concat(o.took, ", ") or "nothing"), npc)
    npc.lastStrip = { took = o.took, why = why }
    npc.turns, npc.turnTo = R.TURNS, math.atan2(o.dead.y - npc.body:getY(), o.dead.x - npc.body:getX())
    P.setPace(npc, o.pace)
    if o.before then return P.resume(npc, o.before) end
    P.order(npc, { kind = "hold" })
end

-- No way to it; People.lua asks
function R.blocked(npc, why)
    local o = npc.order
    T.People.halt(npc)
    T.People.forget(npc)
    if T.Loot.blocked(npc, o) and (o.opens > 0 or not o.opened[o.dead.box]) then return end
    mark(npc, o.dead)
    over(npc, o, why)
end

-- Loot.lua: what comes next here. First what lies about, for a gun tells which rounds are of use
function R.next(npc, o)
    local d, body = o.dead, npc.body
    local best, bestGap
    for _, s in ipairs(RemainNative.litter(body, d.x, d.y, R.AROUND) or {}) do
        if not o.opened[s.item] and not (npc.leftLying and npc.leftLying[s.item]) then
            local kind = T.Loot.use(npc, s.item, d.box)
            local gap = T.gapTo(body, s.stand)
            if kind and T.Loot.room(npc, s.item, kind) and (not best or gap < bestGap) then
                best, bestGap, s.what, s.type = s, gap, kind, s.item:getType() .. " on the ground"
            end
        end
    end
    if best then return best end
    if o.opened[d.box] then return nil end
    return { box = d.box, dead = d.dead, type = "body of " .. d.name, room = d.room, x = d.x, y = d.y, z = d.z, stand = d.stand, what = "what there is" }
end

-- A bag with all that was in it: what is of no use and heavy stays with the body, and so does what would be too much to carry
function R.shake(npc, bag, box)
    local body, from = npc.body, bag:getInventory()
    local things, total, out = {}, 0, 0
    for i = 0, from:getItems():size() - 1 do
        local item = from:getItems():get(i)
        table.insert(things, item)
        total = total + item:getActualWeight()
    end
    table.sort(things, function(a, b) return a:getActualWeight() > b:getActualWeight() end)
    local most = math.max(R.LEAST, body:getMaxWeight() * T.Loot.LOAD - body:getInventoryWeight())
    local function shed(useful)
        for _, item in ipairs(things) do
            local weight = item:getActualWeight()
            if item:getContainer() == from and (useful or not T.Loot.use(npc, item, box)) and (total > most or not useful and weight > R.LIGHT) then
                from:Remove(item)
                box:AddItem(item)
                total, out = total - weight, out + 1
            end
        end
    end
    shed(false)
    shed(true)
    return out
end

local function face(npc, x, y) npc.body:faceLocationF(x, y) end

-- One thought of it: "far": on to order.x, y, z; what it is doing; nil: it is over
function R.run(npc, now)
    local o = npc.order
    if gone(o.dead) then
        over(npc, o, "it is gone")
        return nil
    end
    if T.People.inBlow(npc.body) then return "thinking" end
    local doing = T.Wounds.step(npc, now)
    if doing then return doing end
    if npc.fetch then return T.Arms.rest(npc, now) or "thinking" end
    if not o.mine and now >= (o.hearAt or 0) then
        o.hearAt = now + R.HEAR_MS
        if not quiet(npc) then
            npc.stripsAt = now + R.AGAIN_MS
            over(npc, o, "there is somebody about")
            return nil
        end
    end
    if now - o.since > R.LONGEST then
        mark(npc, o.dead)
        over(npc, o, "it takes too long")
        return nil
    end
    doing = T.Loot.step(npc, o, now, true, face)
    if doing then return doing end
    over(npc, o, "nothing more of use")
    return nil
end
