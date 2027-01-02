-- Those Who Remain. Steps 1 to 3 of the roadmap: the body of a survivor NPC, how it fights, and its head.
-- RemainNative is the Java side (java/src/thosewhoremain); nil when ZombieBuddy did not load our jar.

ThoseWhoRemain = ThoseWhoRemain or {}
local T = ThoseWhoRemain

T.NATIVE_API = 25

-- nil when everything needed is there, otherwise a translation key saying what is missing
function T.problem()
    if isClient() or isServer() then return "IGUI_TWR_SinglePlayerOnly" end
    if not RemainNative then return "IGUI_TWR_NoJava" end
    if RemainNative.apiVersion() ~= T.NATIVE_API or not RemainNative.isReady() then return "IGUI_TWR_BadJava" end
    return nil
end

-- Small things everybody needs
function T.where(square) return string.format("%d,%d", square:getX(), square:getY()) end

function T.gapTo(body, square) return T.People.distance(body, square:getX() + 0.5, square:getY() + 0.5) end

-- The house it is in, or nil
function T.building(body)
    local square = body:getCurrentSquare()
    return square and square:getBuilding() or nil
end
