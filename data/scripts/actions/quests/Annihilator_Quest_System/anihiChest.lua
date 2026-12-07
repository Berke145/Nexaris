local chestIds = {2000, 2001, 2002, 2003}

local removeEvent = MoveEvent()
function removeEvent.onRemoveItem(item, tile, pos)
    return false
end

for _, uid in ipairs(chestIds) do
    removeEvent:uid(uid)
end
removeEvent:register()

local stepEvent = MoveEvent()
function stepEvent.onStepIn(creature, item, pos, fromPosition)
	if creature:isPlayer() then
		creature:teleportTo(fromPosition, false, CONST_ME_NONE)
		fromPosition:sendMagicEffect(CONST_ME_POFF)
	end
    return true
end

for _, uid in ipairs(chestIds) do
    stepEvent:uid(uid)
end
stepEvent:register()
