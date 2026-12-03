local ITEM_LOOT_POUCH = 23721

local function findLootPouch(container)
	if not container then
		return nil
	end

	for _, item in ipairs(container:getItems()) do
		if item:getId() == ITEM_LOOT_POUCH then
			return item
		end

		local nestedContainer = item:getContainer()
		local nestedPouch = nestedContainer and findLootPouch(nestedContainer)
		if nestedPouch then
			return nestedPouch
		end
	end
	return nil
end

local login = CreatureEvent("LootPouchLogin")
function login.onLogin(player)
	local inbox = player:getStoreInbox()
	if not inbox then
		return true
	end

	if findLootPouch(inbox) then
		return true
	end

	local pouch
	for slot = CONST_SLOT_HEAD, CONST_SLOT_AMMO do
		local slotItem = player:getSlotItem(slot)
		pouch = findLootPouch(slotItem and slotItem:getContainer())
		if slotItem and slotItem:getId() == ITEM_LOOT_POUCH then
			pouch = slotItem
		end
		if pouch then
			break
		end
	end

	if pouch then
		if pouch:moveTo(inbox) then
			player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Your Loot Pouch has been moved to your Store Inbox.")
		end
		return true
	end

	local pouch = Game.createItem(ITEM_LOOT_POUCH, 1)
	if pouch and inbox:addItemEx(pouch) == RETURNVALUE_NOERROR then
		player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "A Loot Pouch has been added to your Store Inbox.")
	elseif pouch then
		pouch:remove()
		player:sendTextMessage(MESSAGE_STATUS_SMALL, "Your Loot Pouch could not be created. Please contact staff.")
	end
	return true
end
login:register()

