local quests = MoveEvent()
quests:type("stepin")

function quests.onStepIn(creature, item, position, fromPosition)
	local player = creature:getPlayer()
	if not player then
		return false
	end

	if player:getLevel() < 1 then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You need level 1 to go through here.")
		creature:teleportTo(fromPosition)
		fromPosition:sendMagicEffect(CONST_ME_TELEPORT)
		return true
	end

	local accessPosition = Position(955, 1266, 7)
	player:teleportTo(accessPosition)
	fromPosition:sendMagicEffect(CONST_ME_TELEPORT)
	accessPosition:sendMagicEffect(CONST_ME_HOLYAREA)
    return true
end

quests:aid(49367)
quests:register()
