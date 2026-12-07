--[[
    Nexaris Rarity System - Network Protocol & Forge API
    Handles client-server synchronization via Extended JSON Opcode 215.
]]

local OPCODE_RARITY_FORGE = 215
local MAX_FORGE_OPCODE_CHUNK = 7000

-- Player.sendExtendedOpcode rejects payloads over 8192 bytes. Large inventories
-- are split using the same S/P/E framing consumed by the client's JSON handler.
local function sendForgeOpcode(player, encoded)
    if #encoded <= MAX_FORGE_OPCODE_CHUNK then
        return player:sendExtendedOpcode(OPCODE_RARITY_FORGE, encoded)
    end

    local chunks = {}
    local offset = 1
    while offset <= #encoded do
        local finish = math.min(offset + MAX_FORGE_OPCODE_CHUNK - 1, #encoded)
        -- Avoid cutting a UTF-8 codepoint between packets.
        while finish < #encoded do
            local nextByte = string.byte(encoded, finish + 1)
            if not nextByte or nextByte < 0x80 or nextByte > 0xBF then
                break
            end
            finish = finish - 1
        end
        chunks[#chunks + 1] = string.sub(encoded, offset, finish)
        offset = finish + 1
    end

    for index, chunk in ipairs(chunks) do
        local marker
        if index == 1 then
            marker = "S"
        elseif index == #chunks then
            marker = "E"
        else
            marker = "P"
        end
        if not player:sendExtendedOpcode(OPCODE_RARITY_FORGE, marker .. chunk) then
            return false
        end
    end
    return true
end

-- Helper to recursively collect all items in player's equipment and containers
local function getAllPlayerItems(player)
    local allItems = {}
    if not player or not player:isPlayer() then return allItems end

    local function scanContainer(c)
        if not c or not c:isContainer() then return end
        local size = c:getSize()
        for i = 0, size - 1 do
            local child = c:getItem(i)
            if child and child:isItem() then
                table.insert(allItems, { item = child, isEquipped = false })
                if child:isContainer() then
                    local subC = child:getContainer() or Container(child:getUniqueId())
                    if subC then
                        scanContainer(subC)
                    end
                end
            end
        end
    end

    for slot = CONST_SLOT_HEAD, CONST_SLOT_AMMO do
        local slotItem = player:getSlotItem(slot)
        if slotItem and slotItem:isItem() then
            table.insert(allItems, { item = slotItem, isEquipped = true })
            if slotItem:isContainer() then
                local c = slotItem:getContainer() or Container(slotItem:getUniqueId())
                if c then
                    scanContainer(c)
                end
            end
        end
    end

    return allItems
end

-- Helper to get or generate a persistent forge_uid on an item
local function getOrCreateForgeUid(item)
    if not item or not item:isItem() then return nil end
    local fUid = item:getCustomAttribute("forge_uid")
    if not fUid or tonumber(fUid) == 0 then
        fUid = math.random(1000000, 999999999)
        item:setCustomAttribute("forge_uid", fUid)
    end
    return tonumber(fUid)
end

-- Helper to scan all eligible equipment in player's inventory
local function scanPlayerInventory(player)
    local items = {}
    local playerItems = getAllPlayerItems(player)

    for _, entry in ipairs(playerItems) do
        local item = entry.item
        local isEquipped = entry.isEquipped

        if Rarity.isEligible(item) then
            local uid = getOrCreateForgeUid(item)
            local tier = Rarity.getItemTier(item) or Rarity.TIERS.COMMON
            local tierInfo = Rarity.TIER_INFO[tier] or { name = "Common", color = "#9ca3af" }
            local affixes = Rarity.getItemAffixes(item) or {}
            local cat = Rarity.getItemCategory(item) or "weapon"

            local affixList = {}
            for _, b in pairs(affixes) do
                local bId = b.id
                local bVal = b.val
                local def = Rarity.BONUS_DEFINITIONS and Rarity.BONUS_DEFINITIONS[bId]
                if def then
                    table.insert(affixList, {
                        id = bId,
                        name = def.name,
                        value = bVal,
                        formatted = string.format(def.format, bVal)
                    })
                end
            end

            table.insert(items, {
                uid = uid,
                id = item:getId(),
                name = item:getName(),
                tier = tier,
                tierName = tierInfo.name,
                tierColor = tierInfo.color,
                category = cat,
                isEquipped = isEquipped,
                hasRarity = tier > Rarity.TIERS.COMMON,
                hasRarityAttribute = item:getCustomAttribute("rarity_tier") ~= nil,
                affixes = affixList,
                awakeningLevel = Rarity.getAwakeningLevel and Rarity.getAwakeningLevel(item) or 0
            })
        end
    end

    return items
end

-- Helper to find an item by uniqueId inside player's inventory
local function findItemInPlayer(player, targetUid)
    if not player or not targetUid then return nil end
    targetUid = tonumber(targetUid)

    local playerItems = getAllPlayerItems(player)
    for _, entry in ipairs(playerItems) do
        local item = entry.item
        local fUid = item:getCustomAttribute("forge_uid")
        if fUid and tonumber(fUid) == targetUid then
            return item
        end
    end

    return nil
end

-- Helper: Convert tier-keyed (0-based Rarity.TIERS) tables to string-keyed tables
-- so the JSON encoder doesn't see them as sparse arrays.
local function tierTableToStr(t)
    if type(t) ~= "table" then return t end
    local out = {}
    for k, v in pairs(t) do
        local sk = tostring(k)
        if type(v) == "table" then
            out[sk] = tierTableToStr(v)
        else
            out[sk] = v
        end
    end
    return out
end

-- Sends full state packet to client
local function sendForgeState(player, actionResponse, message, isSuccess, craftAttempted, craftResult)
    if not player or not player:isPlayer() or not player.sendExtendedOpcode then
        return
    end

    local payload = {
        action    = actionResponse or "state",
        success   = (isSuccess == nil) and true or isSuccess,
        message   = message or "",
        essenceCount = player:getItemCount(Rarity.ESSENCE_ITEM_ID),
        gold      = player:getMoney() + player:getBankBalance(),
        inventory = scanPlayerInventory(player),
        config = {
            -- All tier-keyed tables converted to string keys to avoid sparse-array error
            craftTransitions      = tierTableToStr(Rarity.FORGE_CONFIG.CRAFT.TRANSITIONS),
            craftLossChance       = Rarity.FORGE_CONFIG.CRAFT.TIER_LOSS_CHANCE,
            craftProtectedLossChance = Rarity.FORGE_CONFIG.CRAFT.PROTECTED_LOSS_CHANCE,
            craftNormalSuccessChance = Rarity.FORGE_CONFIG.CRAFT.NORMAL_SUCCESS_CHANCE,
            craftEnhancedEnabled  = Rarity.FORGE_CONFIG.CRAFT.ENHANCED_ENABLED,
            craftEnhancedSuccessChance = Rarity.FORGE_CONFIG.CRAFT.ENHANCED_SUCCESS_CHANCE,
            essenceItemId         = Rarity.ESSENCE_ITEM_ID,
            rollGoldCosts         = tierTableToStr(Rarity.FORGE_CONFIG.ROLL.GOLD_COSTS),
            transferCosts         = tierTableToStr(Rarity.FORGE_CONFIG.TRANSFER.COSTS),
            transferRequireSameCat = Rarity.FORGE_CONFIG.TRANSFER.REQUIRE_SAME_CATEGORY,
            fusionTierConfig      = tierTableToStr(Rarity.FORGE_CONFIG.FUSION.TIER_CONFIG),
            salvageYields         = tierTableToStr(Rarity.FORGE_CONFIG.SALVAGE.YIELDS),
            tierNames = {
                "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Eternal"
            }
        }
    }
    if craftAttempted ~= nil then
        payload.craftAttempted = craftAttempted
    end
    if type(craftResult) == "table" then
        payload.itemName = craftResult.itemName
        payload.successChance = tonumber(craftResult.successChance)
        payload.essenceCost = tonumber(craftResult.essenceCost)
        payload.goldCost = tonumber(craftResult.goldCost) or 0
        payload.tierName = craftResult.tierName
        payload.downgradedTier = tonumber(craftResult.downgradedTier)
    end

    local ok, encoded = pcall(json.encode, payload)
    if not ok then
        -- Fallback: send minimal state without inventory/config to identify problem area
        print("[RarityForge] JSON encode FULL payload failed: " .. tostring(encoded))

        -- Try encoding pieces to find the culprit
        local ok2, e2 = pcall(json.encode, payload.essences)
        if not ok2 then print("[RarityForge] > essences fail: " .. tostring(e2)) end
        local ok3, e3 = pcall(json.encode, payload.inventory)
        if not ok3 then print("[RarityForge] > inventory fail: " .. tostring(e3)) end
        local ok4, e4 = pcall(json.encode, payload.config)
        if not ok4 then print("[RarityForge] > config fail: " .. tostring(e4)) end
        if not ok4 then
            local ok5, e5 = pcall(json.encode, payload.config.craftTransitions)
            if not ok5 then print("[RarityForge] >> craftTransitions fail: " .. tostring(e5)) end
            local ok6, e6 = pcall(json.encode, payload.config.fusionTierConfig)
            if not ok6 then print("[RarityForge] >> fusionTierConfig fail: " .. tostring(e6)) end
            local ok7, e7 = pcall(json.encode, payload.config.salvageYields)
            if not ok7 then print("[RarityForge] >> salvageYields fail: " .. tostring(e7)) end
            local ok8, e8 = pcall(json.encode, payload.config.transferCosts)
            if not ok8 then print("[RarityForge] >> transferCosts fail: " .. tostring(e8)) end
        end

        -- Send a safe minimal payload so the client doesn't hang
        local minPayload = {
            action  = actionResponse or "state",
            success = false,
            message = "[Server] Forge state serialization error - check console.",
            essenceCount = player:getItemCount(Rarity.ESSENCE_ITEM_ID),
            gold = player:getMoney() + player:getBankBalance(),
            inventory = {},
            config = { tierNames = {"Common","Uncommon","Rare","Epic","Legendary","Mythic","Eternal"} }
        }
        local okMin, encMin = pcall(json.encode, minPayload)
        if okMin then
            sendForgeOpcode(player, encMin)
        end
        return
    end
    sendForgeOpcode(player, encoded)
end

-- Extended Opcode CreatureEvent Handler
local forgeEvent = CreatureEvent("RarityForgeExtendedOpcode")

function forgeEvent.onExtendedOpcode(player, opcode, buffer)
    if opcode ~= OPCODE_RARITY_FORGE then
        return true
    end

    if not player or not player:isPlayer() then
        return true
    end

    local status, data = pcall(json.decode, buffer)
    if not status or type(data) ~= "table" then
        return true
    end

    local action = data.action

    -- Open or refresh request
    if action == "open" or action == "refresh" then
        sendForgeState(player, "state")
        return true
    end

    -- Prevent rapid concurrent requests
    if Rarity.isForgeLocked(player) then
        if action == "craft" then
            sendForgeState(player, action, "Please wait a moment before performing another action.", false, false)
        else
            sendForgeState(player, action, "Please wait a moment before performing another action.", false)
        end
        return true
    end
    Rarity.setForgeLock(player, true)

    -- SALVAGE ACTION
    if action == "salvage" then
        local itemUid = tonumber(data.itemUid)
        local item = findItemInPlayer(player, itemUid)
        if not item then
            Rarity.setForgeLock(player, false)
            sendForgeState(player, "salvage", "Item not found in inventory.", false)
            return true
        end

        local ok, res = Rarity.salvageItem(player, item)
        Rarity.setForgeLock(player, false)
        if ok then
            sendForgeState(player, "salvage", res.message, true)
        else
            sendForgeState(player, "salvage", res or "Failed to salvage item.", false)
        end
        return true
    end

    -- CRAFT ACTION (Advance one rarity progression step)
    if action == "craft" then
        local itemUid = tonumber(data.itemUid)
        if data.fusionPricing ~= 3 then
            Rarity.setForgeLock(player, false)
            sendForgeState(player, "craft", "Update your client to view the current craft costs.", false, false)
            return true
        end
        local enhanced = data.enhanced == true
        local item = findItemInPlayer(player, itemUid)
        if not item then
            Rarity.setForgeLock(player, false)
            sendForgeState(player, "craft", "Item not found in inventory.", false, false)
            return true
        end

        local ok, res = Rarity.craftItem(player, item, enhanced, data.protected == true)
        Rarity.setForgeLock(player, false)
        if ok then
            sendForgeState(player, "craft", res.message, true, true, res)
        elseif type(res) == "table" and res.message then
            sendForgeState(player, "craft", res.message, false, true, res)
        else
            sendForgeState(player, "craft", res or "Crafting failed.", false, false)
        end
        return true
    end

    -- ROLL ACTION (Reroll bonuses for Gold)
    if action == "roll" then
        local itemUid = tonumber(data.itemUid)
        local item = findItemInPlayer(player, itemUid)
        if not item then
            Rarity.setForgeLock(player, false)
            sendForgeState(player, "roll", "Item not found in inventory.", false)
            return true
        end

        local ok, res = Rarity.rollItem(player, item)
        Rarity.setForgeLock(player, false)
        if ok then
            sendForgeState(player, "roll", res.message, true)
        else
            sendForgeState(player, "roll", res or "Roll failed.", false)
        end
        return true
    end

    -- TRANSFER ACTION (Move rarity to target item)
    if action == "transfer" then
        local srcUid = tonumber(data.sourceItemUid)
        local tgtUid = tonumber(data.targetItemUid)

        local srcItem = findItemInPlayer(player, srcUid)
        local tgtItem = findItemInPlayer(player, tgtUid)

        if not srcItem or not tgtItem then
            Rarity.setForgeLock(player, false)
            sendForgeState(player, "transfer", "Source or target item not found.", false)
            return true
        end

        local ok, res = Rarity.transferItem(player, srcItem, tgtItem)
        Rarity.setForgeLock(player, false)
        if ok then
            sendForgeState(player, "transfer", res.message, true)
        else
            sendForgeState(player, "transfer", res or "Transfer failed.", false)
        end
        return true
    end

    -- FUSION ACTION (Combine lower-tier essence to higher-tier)
    if action == "fusion" then
        local srcTier = tonumber(data.sourceTier)
        local count = tonumber(data.count) or 1

        local ok, res = Rarity.fuseEssence(player, srcTier, count)
        Rarity.setForgeLock(player, false)
        if ok then
            sendForgeState(player, "fusion", res.message, true)
        else
            sendForgeState(player, "fusion", res or "Fusion failed.", false)
        end
        return true
    end

    Rarity.setForgeLock(player, false)
    return true
end

forgeEvent:type("extendedopcode")
forgeEvent:register()

-- Auto-register opcode on login
local loginEvent = CreatureEvent("RarityForgeLoginRegister")

function loginEvent.onLogin(player)
    player:registerEvent("RarityForgeExtendedOpcode")
    return true
end

loginEvent:type("login")
loginEvent:register()

-- Talkactions /rarityforge and !rarityforge (separated from native Exaltation Forge)
local forgeTalk = TalkAction("/rarityforge", "!rarityforge", "/rforge", "!rforge")

function forgeTalk.onSay(player, words, param)
    sendForgeState(player, "open")
    return false
end

forgeTalk:separator(" ")
forgeTalk:register()
