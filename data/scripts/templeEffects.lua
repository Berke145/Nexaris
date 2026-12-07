local globalevent = GlobalEvent("positionandtext")
local textcolors = {215}

local effects = {
    {position = Position(1000, 996, 7), text = 'Spawns', effect = CONST_ME_PURPLEENERGY},
    {position = Position(1003, 996, 7), text = 'Quests', effect = CONST_ME_PURPLEENERGY},
    {position = Position(997, 996, 7), text = 'Trainers', effect = CONST_ME_PURPLEENERGY},
    {position = Position(1005, 996, 7), text = 'Depot', effect = CONST_ME_TELEPORT},
    {position = Position(995, 996, 7), text = 'Shop', effect = CONST_ME_TELEPORT},
	{position = Position(1007, 1000, 7), text = 'Events', effect = 232},
	{position = Position(935, 904, 6), text = 'Bomberman', effect = CONST_ME_SMALLCLOUDS},
	{position = Position(923, 901, 6), text = 'Firestorm', effect = CONST_ME_FIREATTACK},
	{position = Position(925, 907, 6), text = 'Zombie!', effect = CONST_ME_CARNIPHILA},
	{position = Position(923, 912, 6), text = 'LMS!', effect = CONST_ME_MORTAREA},
	{position = Position(992, 1003, 7), text = 'Dungeons', effect = CONST_ME_FIREATTACK},
	{position = Position(992, 999, 7), text = 'Frostheim', effect = CONST_ME_ICETORNADO},
}

function globalevent.onThink(interval)
    for i = 1, #effects do
        local settings = effects[i]
        local spectators = Game.getSpectators(settings.position, false, true, 7, 7, 5, 5)
        if #spectators > 0 then
            if settings.text then
                local textcolor = textcolors[math.random(#textcolors)]
                Game.sendAnimatedText(settings.text, settings.position, textcolor)
            end
            if settings.effect then
                settings.position:sendMagicEffect(settings.effect)
            end
            if settings.effect2 then
                settings.position:sendMagicEffect(settings.effect2)
            end
        end
    end
    return true
end

globalevent:interval(2000)
globalevent:register()