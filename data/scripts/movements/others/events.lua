local spawns = MoveEvent()
spawns:type("stepin")

function spawns.onStepIn(creature, item, position, fromPosition)
	local player = creature:getPlayer()
	if not player then
		return false
	end

	if player:getLevel() < 100 then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "You need level 100 to go through here.")
		creature:teleportTo(fromPosition)
		fromPosition:sendMagicEffect(CONST_ME_TELEPORT)
		return true
	end

	local accessPosition = Position(929, 903, 6)
	player:teleportTo(accessPosition)
	fromPosition:sendMagicEffect(CONST_ME_TELEPORT)
	accessPosition:sendMagicEffect(CONST_ME_HOLYAREA)
    return true
end

spawns:aid(49375)
spawns:register()
