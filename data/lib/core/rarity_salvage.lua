--[[
    Nexaris Rarity System - Salvage Engine
    Destroys eligible rarity equipment to grant persistent Essence.
]]

Rarity = Rarity or {}

-- Calculates expected essence yield for an item
function Rarity.calculateSalvageYield(item)
    if not item or not item:isItem() then
        return 0, 0
    end

    local tier = Rarity.getItemTier(item)
    if not tier or tier <= Rarity.TIERS.COMMON then
        return 0, 0
    end

    local cfg = Rarity.FORGE_CONFIG and Rarity.FORGE_CONFIG.SALVAGE or Rarity.SALVAGE_CONFIG
    local yieldRange = cfg.YIELDS[tier] or { min = 1, max = 2 }

    local cat = Rarity.getItemCategory(item) or "weapon"
    local catMult = cfg.CATEGORY_MULTIPLIERS and (cfg.CATEGORY_MULTIPLIERS[cat] or 1.0) or 1.0

    local minYield = math.max(1, math.floor(yieldRange.min * catMult))
    local maxYield = math.max(minYield, math.ceil(yieldRange.max * catMult))

    return minYield, maxYield, tier
end

-- Validates whether an item can be salvaged
function Rarity.canSalvageItem(player, item)
    if not player or not player:isPlayer() or not item or not item:isItem() then
        return false, "Invalid player or item."
    end

    -- Item must occupy player's inventory or backpack
    local topParent = item:getTopParent()
    if not topParent or topParent:getId() ~= player:getId() then
        return false, "Item must be located in your inventory."
    end

    -- Cannot salvage equipped items directly while being worn in main slots
    for slot = CONST_SLOT_HEAD, CONST_SLOT_AMMO do
        local slotItem = player:getSlotItem(slot)
        if slotItem and slotItem:getUniqueId() == item:getUniqueId() then
            return false, "You cannot salvage an equipped item. Unequip it first."
        end
    end

    -- Must be an eligible rarity equipment
    if not Rarity.isEligible(item) then
        return false, "This item is not an eligible equipment."
    end

    local tier = Rarity.getItemTier(item)
    if not tier or tier <= Rarity.TIERS.COMMON then
        return false, "Only items with an assigned rarity tier can be salvaged."
    end

    -- Unique or quest protection check
    local itemType = item:getType()
    if itemType and (itemType:isKey() or itemType:isFluidContainer()) then
        return false, "Quest or utility items cannot be salvaged."
    end

    if item:getCustomAttribute("CannotSalvage") == 1 then
        return false, "This specific item is protected and cannot be salvaged."
    end

    return true, tier
end

-- Performs atomic salvage operation
function Rarity.salvageItem(player, item)
    local canSalvage, reasonOrTier = Rarity.canSalvageItem(player, item)
    if not canSalvage then
        return false, reasonOrTier
    end

    local tier = reasonOrTier
    local minYield, maxYield = Rarity.calculateSalvageYield(item)
    local grantedEssence = math.random(minYield, maxYield)

    local itemName = item:getName()
    local itemId = item:getId()

    -- Add essence to persistent balance
    local added, newBalance = Rarity.addEssence(player, tier, grantedEssence)
    if not added then
        return false, "Failed to update essence balance."
    end

    -- Remove item permanently
    item:remove(1)

    -- Log transaction
    Rarity.logForgeTransaction(player:getGuid(), "salvage", {
        sourceItemId = itemId,
        sourceItemName = itemName,
        sourceTier = tier,
        essenceTier = tier,
        essenceAmount = grantedEssence,
        goldCost = 0,
        details = string.format("Salvaged for %d Essence. New balance: %d", grantedEssence, newBalance)
    })

    -- Sound / visual effect
    local pos = player:getPosition()
    if pos then
        pos:sendMagicEffect(CONST_ME_POFF)
        pos:sendMagicEffect(CONST_ME_MAGIC_BLUE)
    end

    local tierInfo = Rarity.TIER_INFO[tier]
    local tierName = tierInfo and tierInfo.name or "Rarity"

    return true, {
        essenceAmount = grantedEssence,
        tier = tier,
        tierName = tierName,
        newBalance = newBalance,
        message = string.format("Salvaged %s for %d Magical Dust!", itemName, grantedEssence)
    }
end
