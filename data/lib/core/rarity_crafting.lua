-- Rarity Forge Crafting
-- Craft resources, success chances, and enhancement behavior are defined in
-- Rarity.FORGE_CONFIG.CRAFT.

Rarity = Rarity or {}

local function getCraftStep(item)
    local tierAttribute = item:getCustomAttribute("rarity_tier")
    if tierAttribute == nil then
        return true, Rarity.TIERS.COMMON, Rarity.TIERS.COMMON
    end

    local currentTier = Rarity.getItemTier(item)
    if currentTier >= Rarity.TIERS.ETERNAL then
        return false, currentTier, nil
    end

    return true, currentTier, currentTier + 1
end

-- Validates the next progression step and returns its configured costs.
function Rarity.canCraftItem(player, item, enhanced, protected)
    if not player or not player:isPlayer() or not item or not item:isItem() then
        return false, "Invalid player or item."
    end

    local topParent = item:getTopParent()
    if not topParent or topParent:getId() ~= player:getId() then
        return false, "Item must be located in your inventory."
    end

    for slot = CONST_SLOT_HEAD, CONST_SLOT_AMMO do
        local slotItem = player:getSlotItem(slot)
        if slotItem and slotItem:getUniqueId() == item:getUniqueId() then
            return false, "You cannot craft an equipped item. Unequip it first."
        end
    end

    if not Rarity.isEligible(item) then
        return false, "This item is not an eligible equipment slot type."
    end

    local canAdvance, currentTier, targetTier = getCraftStep(item)
    if not canAdvance then
        return false, "Eternal rarity is already the highest tier."
    end

    local cfg = Rarity.FORGE_CONFIG.CRAFT
    if enhanced and not cfg.ENHANCED_ENABLED then
        return false, "Enhanced Craft is currently disabled."
    end

    local step = cfg.TRANSITIONS[targetTier]
    if not step then
        return false, "Craft progression is not configured for this rarity step."
    end

    local canLoseTier = currentTier > Rarity.TIERS.COMMON
    if protected and not canLoseTier then
        return false, "This item cannot lose a rarity tier."
    end
    local baseDust = tonumber(step.BASE_DUST_COST)
    local optionCost = tonumber(step.DUST_PER_OPTION)
    local reqGold = tonumber(step.GOLD_COST)
    local successChance = tonumber(enhanced and cfg.ENHANCED_SUCCESS_CHANCE or cfg.NORMAL_SUCCESS_CHANCE)
    local lossChance = tonumber(protected and cfg.PROTECTED_LOSS_CHANCE or cfg.TIER_LOSS_CHANCE)
    if not baseDust or baseDust <= 0 or not optionCost or optionCost <= 0 or not reqGold or reqGold <= 0
        or not successChance or successChance < 0 or successChance > 100
        or not lossChance or lossChance < 0 or lossChance > 100 then
        return false, "Craft costs or chances are not configured for this tier."
    end
    local reqEssence = baseDust + optionCost * ((enhanced and 1 or 0) + (protected and 1 or 0))
    local currentEssence = Rarity.getEssence(player, targetTier)
    if currentEssence < reqEssence then
        return false, string.format("You need %d Magical Dust (you have %d).", reqEssence, currentEssence)
    end
    if player:getMoney() + player:getBankBalance() < reqGold then
        return false, string.format("You need %d gold for this craft.", reqGold)
    end

    return true, {
        currentTier = currentTier,
        targetTier = targetTier,
        essenceCost = reqEssence,
        goldCost = reqGold,
        successChance = successChance,
        lossChance = canLoseTier and lossChance or 0,
        enhanced = enhanced == true,
        hadRarityAttribute = item:getCustomAttribute("rarity_tier") ~= nil
    }
end

-- A valid attempt consumes its configured resources even when the roll fails.
function Rarity.craftItem(player, item, enhanced, protected)
    enhanced = enhanced == true
    local canCraft, craftInfo = Rarity.canCraftItem(player, item, enhanced, protected)
    if not canCraft then
        return false, craftInfo
    end

    if not player:removeMoneyBank(craftInfo.goldCost) then
        return false, "Failed to pay the craft cost."
    end
    if craftInfo.essenceCost > 0 and not Rarity.removeEssence(player, craftInfo.targetTier, craftInfo.essenceCost) then
        player:setBankBalance(player:getBankBalance() + craftInfo.goldCost)
        return false, "Magical Dust could not be consumed. The gold was returned to your bank."
    end

    local oldName = item:getName()
    local itemId = item:getId()
    local succeeded = math.random(100) <= craftInfo.successChance
    local resultTier = craftInfo.hadRarityAttribute and craftInfo.currentTier or nil

    if succeeded then
        Rarity.applyTierToItem(item, craftInfo.targetTier, true)
        resultTier = craftInfo.targetTier
    elseif craftInfo.lossChance > 0 and math.random(100) <= craftInfo.lossChance then
        resultTier = craftInfo.currentTier - 1
        local existingBonuses = Rarity.getBonuses(item)
        Rarity.setItemTier(item, resultTier)
        local maxSlots = Rarity.TIER_INFO[resultTier].maxSlots
        for slot = 1, 6 do
            local bonus = slot <= maxSlots and existingBonuses[slot] or nil
            Rarity.setBonus(item, slot, bonus and bonus.id or nil, bonus and bonus.val or nil)
        end
    end

    local resultName = succeeded and Rarity.TIER_INFO[craftInfo.targetTier].name or "Blank"
    if not succeeded and resultTier ~= nil then
        resultName = Rarity.TIER_INFO[resultTier].name
    end

    Rarity.logForgeTransaction(player:getGuid(), "craft", {
        sourceItemId = itemId,
        sourceItemName = oldName,
        sourceTier = craftInfo.currentTier,
        targetItemId = itemId,
        targetItemName = item:getName(),
        targetTier = succeeded and craftInfo.targetTier or resultTier,
        essenceTier = craftInfo.targetTier,
        essenceAmount = craftInfo.essenceCost,
        goldCost = craftInfo.goldCost,
        details = string.format("%s Craft %s -> %s (%d%%). Paid %d Essence and %d Gold.",
            craftInfo.enhanced and "Enhanced" or "Normal",
            craftInfo.hadRarityAttribute and Rarity.TIER_INFO[craftInfo.currentTier].name or "Blank",
            succeeded and Rarity.TIER_INFO[craftInfo.targetTier].name or resultName,
            craftInfo.successChance,
            craftInfo.essenceCost,
            craftInfo.goldCost)
    })

    local tierName = Rarity.TIER_INFO[craftInfo.targetTier].name
    if succeeded then
        return true, {
            item = item,
            itemName = oldName,
            targetTier = craftInfo.targetTier,
            tierName = tierName,
            successChance = craftInfo.successChance,
            essenceCost = craftInfo.essenceCost,
            goldCost = craftInfo.goldCost,
            message = string.format("Craft succeeded! %s advanced to [%s] Rarity (%d%% chance).", oldName, tierName, craftInfo.successChance)
        }
    end

    local downgradedTo = resultTier and Rarity.TIER_INFO[resultTier].name or "Blank"
    return false, {
        item = item,
        itemName = oldName,
        targetTier = craftInfo.targetTier,
        downgradedTier = resultTier,
        successChance = craftInfo.successChance,
        essenceCost = craftInfo.essenceCost,
        goldCost = craftInfo.goldCost,
        message = string.format("Craft failed. Resulting rarity: %s. Spent %d gold and %d Magical Dust.",
            downgradedTo, craftInfo.goldCost, craftInfo.essenceCost)
    }
end
