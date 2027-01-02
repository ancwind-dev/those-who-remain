-- Right click on the ground, in debug mode (-debug): the way to the debug window, and what needs a place.

require "ThoseWhoRemain/DebugWindow"

local T = ThoseWhoRemain

Events.OnFillWorldObjectContextMenu.Add(function(playerNum, context, worldobjects, test)
    if test or playerNum ~= 0 or not getDebug() then return end
    local object = worldobjects[1]
    local square = object and object:getSquare()
    if not square then return end
    local problem = T.problem()
    if problem then
        context:addOption(getText("IGUI_TWR_Menu") .. ": " .. getText(problem)).notAvailable = true
        return
    end
    local menu = ISContextMenu:getNew(context)
    context:addSubMenu(context:addOption(getText("IGUI_TWR_Menu")), menu)
    menu:addOption(getText("IGUI_TWR_Panel"), nil, T.togglePanel)
    menu:addOption(getText("IGUI_TWR_SpawnHere"), square, T.spawnNpc)
    menu:addOption(getText("IGUI_TWR_SpawnZombieHere"), square, T.spawnZombie)
    local chosen = T.panel and T.panel.chosen or T.people[1]
    if chosen and not chosen.dead then
        menu:addOption(getText("IGUI_TWR_GoHere", chosen.name), chosen, function(npc, to)
            npc.told = true
            T.People.go(npc, to)
        end, square)
    end
    -- The one that was clicked on, for the window
    for _, npc in ipairs(T.people) do
        if npc ~= chosen and T.People.distance(npc.body, square:getX() + 0.5, square:getY() + 0.5) < 2 then menu:addOption(getText("IGUI_TWR_Choose", npc.name), npc, T.choose) end
    end
end)
