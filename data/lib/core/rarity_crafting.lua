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
function Rarity.canCraftItem(player, item, enhanced)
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

    local reqEssence = tonumber(step.ESSENCE_COST)
    if not reqEssence or reqEssence < 0 then
        return false, "Craft Essence cost is not configured for this rarity step."
    end

    local reqGold = 0
    local successChance = tonumber(cfg.NORMAL_SUCCESS_CHANCE)
    if enhanced then
        reqGold = tonumber(step.ENHANCED_GOLD_COST)
        successChance = tonumber(cfg.ENHANCED_SUCCESS_CHANCE)
        if not reqGold or reqGold < 0 then
            return false, "Enhanced Gold cost is not configured for this rarity step."
        end
    end
    if not successChance or successChance < 0 or successChance > 100 then
        return false, "Craft success chance is not configured correctly."
    end

    local currentEssence = Rarity.getEssence(player, targetTier)
    if currentEssence < reqEssence then
        return false, string.format("You need %d Magical Dust (you have %d).", reqEssence, currentEssence)
    end

    -- Normal Craft deliberately skips every Gold check.
    if enhanced then
        local playerGold = player:getMoney() + player:getBankBalance()
        if playerGold < reqGold then
            return false, string.format("You need %d Gold for Enhanced Craft (you have %d).", reqGold, playerGold)
        end
    end

    return true, {
        currentTier = currentTier,
        targetTier = targetTier,
        essenceCost = reqEssence,
        goldCost = reqGold,
        successChance = successChance,
        enhanced = enhanced == true,
        hadRarityAttribute = item:getCustomAttribute("rarity_tier") ~= nil
    }
end

-- A valid attempt consumes its configured resources even when the roll fails.
function Rarity.craftItem(player, item, enhanced)
    enhanced = enhanced == true
    local canCraft, craftInfo = Rarity.canCraftItem(player, item, enhanced)
    if not canCraft then
        return false, craftInfo
    end

    local deductedEssence = true
    if craftInfo.essenceCost > 0 then
        deductedEssence = Rarity.removeEssence(player, craftInfo.targetTier, craftInfo.essenceCost)
    end
    if not deductedEssence then
        return false, "Failed to deduct essence balance."
    end

    if craftInfo.enhanced and craftInfo.goldCost > 0 and not player:removeMoneyBank(craftInfo.goldCost) then
        if craftInfo.essenceCost > 0 then
            Rarity.addEssence(player, craftInfo.targetTier, craftInfo.essenceCost)
        end
        return false, "Failed to deduct Gold. No resources were consumed."
    end

    local oldName = item:getName()
    local itemId = item:getId()
    local succeeded = math.random(100) <= craftInfo.successChance
    local resultTier

    if succeeded then
        Rarity.applyTierToItem(item, craftInfo.targetTier, true)
        resultTier = craftInfo.targetTier
    elseif craftInfo.hadRarityAttribute then
        -- Drop one tier from the attempted target.
        resultTier = math.max(Rarity.TIERS.COMMON, craftInfo.targetTier - 1)
        local existingBonuses = Rarity.getBonuses(item)
        Rarity.setItemTier(item, resultTier)
        local maxSlots = Rarity.TIER_INFO[resultTier].maxSlots
        for slot = 1, 6 do
            local bonus = slot <= maxSlots and existingBonuses[slot] or nil
            Rarity.setBonus(item, slot, bonus and bonus.id or nil, bonus and bonus.val or nil)
        end
    else
        -- Blank -> Common failure remains blank.
        resultTier = nil
        Rarity.clearBonuses(item)
        item:removeCustomAttribute("rarity_tier")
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
    local resourceMessage
    if craftInfo.enhanced then
        resourceMessage = string.format("%d Essence and %d Gold were consumed", craftInfo.essenceCost, craftInfo.goldCost)
    else
        resourceMessage = string.format("%d Essence was consumed; no Gold was consumed", craftInfo.essenceCost)
    end
    return false, {
        item = item,
        itemName = oldName,
        targetTier = craftInfo.targetTier,
        downgradedTier = resultTier,
        successChance = craftInfo.successChance,
        essenceCost = craftInfo.essenceCost,
        goldCost = craftInfo.goldCost,
        message = string.format("Craft failed (%d%% chance). %s was downgraded to %s. %s.",
            craftInfo.successChance,
            oldName,
            downgradedTo,
            resourceMessage)
    }
end
