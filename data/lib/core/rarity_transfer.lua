--[[
    Nexaris Rarity System - Transfer Engine
    Transfers Rarity tier from a source item to a non-rarity target item.
    Consumes source item, costs Gold + Essence, rolls fresh bonuses for target.
]]

Rarity = Rarity or {}

-- Validates whether a Transfer operation can be performed
function Rarity.canTransferItem(player, sourceItem, targetItem)
    if not player or not player:isPlayer() or not sourceItem or not sourceItem:isItem() or not targetItem or not targetItem:isItem() then
        return false, "Invalid player or items."
    end

    if sourceItem:getUniqueId() == targetItem:getUniqueId() then
        return false, "Source and target items must be different."
    end

    -- Both items must be in player inventory
    local sourceTop = sourceItem:getTopParent()
    local targetTop = targetItem:getTopParent()
    if not sourceTop or sourceTop:getId() ~= player:getId() or not targetTop or targetTop:getId() ~= player:getId() then
        return false, "Both items must be located in your inventory."
    end

    -- Cannot transfer from or to equipped items
    for slot = CONST_SLOT_HEAD, CONST_SLOT_AMMO do
        local slotItem = player:getSlotItem(slot)
        if slotItem then
            local uId = slotItem:getUniqueId()
            if uId == sourceItem:getUniqueId() or uId == targetItem:getUniqueId() then
                return false, "Unequip both items before performing a transfer."
            end
        end
    end

    -- Check source eligibility: must be eligible equipment and have rarity
    if not Rarity.isEligible(sourceItem) then
        return false, "Source item is not an eligible equipment."
    end

    local sourceTier = Rarity.getItemTier(sourceItem)
    if not sourceTier or sourceTier <= Rarity.TIERS.COMMON then
        return false, "Source item must already possess a Rarity tier."
    end

    -- Check target eligibility: must be eligible equipment and must NOT have rarity
    if not Rarity.isEligible(targetItem) then
        return false, "Target item is not an eligible equipment."
    end

    local targetTier = Rarity.getItemTier(targetItem)
    if targetTier and targetTier > Rarity.TIERS.COMMON then
        return false, "Target item already possesses Rarity! Transfer is only for items without rarity."
    end

    -- Category compatibility check
    local cfg = Rarity.FORGE_CONFIG.TRANSFER
    if cfg.REQUIRE_SAME_CATEGORY then
        local srcCat = Rarity.getItemCategory(sourceItem)
        local tgtCat = Rarity.getItemCategory(targetItem)
        if srcCat ~= tgtCat then
            return false, string.format("Equipment categories must match (Source is %s, Target is %s).", srcCat or "unknown", tgtCat or "unknown")
        end
    end

    -- Check costs
    local costCfg = cfg.COSTS[sourceTier] or { gold = 50000, essence = 5 }
    local reqGold = costCfg.gold or 0
    local reqEssence = costCfg.essence or 0

    local playerGold = player:getMoney() + player:getBankBalance()
    if playerGold < reqGold then
        return false, string.format("You need %d Gold for this transfer (you have %d).", reqGold, playerGold)
    end

    local currentEssence = Rarity.getEssence(player, sourceTier)
    if currentEssence < reqEssence then
        return false, string.format("You need %d Magical Dust (you have %d).", reqEssence, currentEssence)
    end

    return true, reqGold, reqEssence, sourceTier
end

-- Performs atomic transfer operation
function Rarity.transferItem(player, sourceItem, targetItem)
    local canTransfer, reqGold, reqEssence, sourceTier = Rarity.canTransferItem(player, sourceItem, targetItem)
    if not canTransfer then
        return false, reqGold
    end

    -- Deduct Essence
    if reqEssence > 0 then
        local deductedEssence = Rarity.removeEssence(player, sourceTier, reqEssence)
        if not deductedEssence then
            return false, "Failed to deduct essence balance."
        end
    end

    -- Deduct Gold
    if reqGold > 0 then
        if not player:removeMoneyBank(reqGold) then
            -- Rollback essence
            if reqEssence > 0 then
                Rarity.addEssence(player, sourceTier, reqEssence)
            end
            return false, "Failed to deduct gold from wallet/bank."
        end
    end

    local srcName = sourceItem:getName()
    local srcId = sourceItem:getId()
    local tgtName = targetItem:getName()
    local tgtId = targetItem:getId()

    -- 1. Source item is permanently consumed
    sourceItem:remove(1)

    -- 2. Target item's base properties are preserved, it receives the sourceTier, and brand new bonuses are randomized from scratch
    Rarity.applyTierToItem(targetItem, sourceTier, true)

    -- Log transaction
    Rarity.logForgeTransaction(player:getGuid(), "transfer", {
        sourceItemId = srcId,
        sourceItemName = srcName,
        sourceTier = sourceTier,
        targetItemId = tgtId,
        targetItemName = tgtName,
        targetTier = sourceTier,
        essenceTier = sourceTier,
        essenceAmount = reqEssence,
        goldCost = reqGold,
        details = string.format("Transferred %s rarity from %s to %s. Paid %d Gold + %d Essence.",
            Rarity.TIER_INFO[sourceTier].name, srcName, tgtName, reqGold, reqEssence)
    })

    -- Sound / visual effect
    local pos = player:getPosition()
    if pos then
        pos:sendMagicEffect(CONST_ME_MAGIC_BLUE)
        pos:sendMagicEffect(CONST_ME_FIREWORK_YELLOW)
    end

    local tierInfo = Rarity.TIER_INFO[sourceTier]
    return true, {
        targetItem = targetItem,
        tier = sourceTier,
        tierName = tierInfo.name,
        goldPaid = reqGold,
        essencePaid = reqEssence,
        message = string.format("Successfully transferred [%s] Rarity to %s! (Source was consumed)", tierInfo.name, tgtName)
    }
end
