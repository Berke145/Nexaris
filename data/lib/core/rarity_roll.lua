--[[
    Nexaris Rarity System - Roll Engine
    Rerolls all affixes of an existing rarity item for Gold (No Essence consumed).
]]

Rarity = Rarity or {}

-- Validates whether an item can be rolled (bonus reroll)
function Rarity.canRollItem(player, item)
    if not player or not player:isPlayer() or not item or not item:isItem() then
        return false, "Invalid player or item."
    end

    -- Item must occupy player's inventory
    local topParent = item:getTopParent()
    if not topParent or topParent:getId() ~= player:getId() then
        return false, "Item must be located in your inventory."
    end

    -- Cannot roll equipped items directly
    for slot = CONST_SLOT_HEAD, CONST_SLOT_AMMO do
        local slotItem = player:getSlotItem(slot)
        if slotItem and slotItem:getUniqueId() == item:getUniqueId() then
            return false, "You cannot reroll an equipped item. Unequip it first."
        end
    end

    -- Must be an existing rarity item
    local currentTier = Rarity.getItemTier(item)
    if not currentTier or currentTier <= Rarity.TIERS.COMMON then
        return false, "Only existing rarity equipment can be rerolled."
    end

    -- Future compatibility hook: check level or skill requirements
    if Rarity.checkRollRequirements then
        local reqOk, reqReason = Rarity.checkRollRequirements(player, item, currentTier)
        if not reqOk then
            return false, reqReason
        end
    end

    -- Calculate Gold requirement
    local cfg = Rarity.FORGE_CONFIG.ROLL
    local goldCost = cfg.GOLD_COSTS[currentTier] or 50000

    local playerGold = player:getMoney() + player:getBankBalance()
    if playerGold < goldCost then
        return false, string.format("You need %d Gold to reroll this item (you have %d).", goldCost, playerGold)
    end

    return true, goldCost, currentTier
end

-- Performs atomic bonus reroll
function Rarity.rollItem(player, item)
    local canRoll, goldCostOrErr, currentTier = Rarity.canRollItem(player, item)
    if not canRoll then
        return false, goldCostOrErr
    end

    local goldCost = goldCostOrErr

    -- Deduct Gold only (Essence is NOT consumed!)
    if goldCost > 0 then
        if not player:removeMoneyBank(goldCost) then
            return false, "Failed to deduct gold from wallet/bank."
        end
    end

    local itemName = item:getName()
    local itemId = item:getId()

    -- 1. Wipe old bonuses and generate brand new affixes from scratch for the EXACT SAME currentTier
    -- CRITICAL RULES: Rarity MUST NOT change! Base attributes MUST NOT change!
    Rarity.applyTierToItem(item, currentTier, false)
    local newBonuses = Rarity.getBonuses(item)

    -- Log transaction
    Rarity.logForgeTransaction(player:getGuid(), "roll", {
        sourceItemId = itemId,
        sourceItemName = itemName,
        sourceTier = currentTier,
        targetItemId = itemId,
        targetItemName = itemName,
        targetTier = currentTier,
        essenceTier = 0,
        essenceAmount = 0,
        goldCost = goldCost,
        details = string.format("Rerolled bonuses for tier %s for %d Gold.", Rarity.TIER_INFO[currentTier].name, goldCost)
    })

    -- Magic effect
    local pos = player:getPosition()
    if pos then
        pos:sendMagicEffect(CONST_ME_MAGIC_RED)
    end

    local tierInfo = Rarity.TIER_INFO[currentTier]
    return true, {
        item = item,
        tier = currentTier,
        tierName = tierInfo.name,
        newBonuses = newBonuses,
        goldPaid = goldCost,
        message = string.format("Successfully rerolled bonuses for %s!", itemName)
    }
end
