--[[
    Nexaris Rarity System - Shared inventory material helpers and audit history.
]]

Rarity = Rarity or {}
Rarity.FORGE_LOCKS = Rarity.FORGE_LOCKS or {}

-- Initialize SQL tables if they do not exist
function Rarity.initStorage()
    if not db then
        return
    end

    db.query([[
        CREATE TABLE IF NOT EXISTS `rarity_forge_history` (
            `id` INT AUTO_INCREMENT PRIMARY KEY,
            `player_id` INT NOT NULL,
            `action_type` VARCHAR(32) NOT NULL,
            `source_item_id` INT DEFAULT 0,
            `source_item_name` VARCHAR(128) DEFAULT '',
            `source_tier` INT DEFAULT 0,
            `target_item_id` INT DEFAULT 0,
            `target_item_name` VARCHAR(128) DEFAULT '',
            `target_tier` INT DEFAULT 0,
            `essence_tier` INT DEFAULT 0,
            `essence_amount` BIGINT DEFAULT 0,
            `gold_cost` BIGINT DEFAULT 0,
            `details` TEXT,
            `timestamp` INT NOT NULL,
            KEY `idx_player_action` (`player_id`, `action_type`),
            KEY `idx_timestamp` (`timestamp`)
        ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
    ]])
end

-- Initialize tables immediately
Rarity.initStorage()

-- Essence is a regular inventory item. The tier argument remains accepted so
-- existing forge operations can share one item without database balances.
local function getEssenceItemCount(player)
    if not player or not player:isPlayer() then return 0 end
    return math.max(0, tonumber(player:getItemCount(Rarity.ESSENCE_ITEM_ID)) or 0)
end

function Rarity.getEssence(player, tier)
    return getEssenceItemCount(player)
end

function Rarity.addEssence(player, tier, amount)
    amount = math.floor(tonumber(amount) or 0)
    if not player or not player:isPlayer() or amount <= 0 then return false end
    local added = player:addItem(Rarity.ESSENCE_ITEM_ID, amount)
    if not added then return false end
    return true, getEssenceItemCount(player)
end

function Rarity.removeEssence(player, tier, amount)
    amount = math.floor(tonumber(amount) or 0)
    if not player or not player:isPlayer() or amount <= 0 then return false end
    local current = getEssenceItemCount(player)
    if current < amount then return false, "Insufficient Rarity Essence items." end
    if not player:removeItem(Rarity.ESSENCE_ITEM_ID, amount) then
        return false, "Failed to remove Rarity Essence items."
    end
    return true, getEssenceItemCount(player)
end

-- Logs an economic transaction to MySQL audit history
function Rarity.logForgeTransaction(playerId, actionType, data)
    if not db then
        return
    end

    data = data or {}
    local sourceId = data.sourceItemId or 0
    local sourceName = db.escapeString(data.sourceItemName or "")
    local sourceTier = data.sourceTier or 0
    local targetId = data.targetItemId or 0
    local targetName = db.escapeString(data.targetItemName or "")
    local targetTier = data.targetTier or 0
    local essenceTier = data.essenceTier or 0
    local essenceAmt = data.essenceAmount or 0
    local goldCost = data.goldCost or 0
    local details = db.escapeString(data.details or "")
    local now = os.time()

    local sql = string.format([[
        INSERT INTO `rarity_forge_history` 
        (`player_id`, `action_type`, `source_item_id`, `source_item_name`, `source_tier`,
         `target_item_id`, `target_item_name`, `target_tier`, `essence_tier`, `essence_amount`,
         `gold_cost`, `details`, `timestamp`)
        VALUES (%d, '%s', %d, %s, %d, %d, %s, %d, %d, %d, %d, %s, %d)
    ]], playerId, actionType, sourceId, sourceName, sourceTier, targetId, targetName, targetTier, essenceTier, essenceAmt, goldCost, details, now)

    db.asyncQuery(sql)
end

-- Concurrency lock mechanism to prevent double-click / rapid packet exploits
function Rarity.isForgeLocked(player)
    if not player then return true end
    local pId = player:getGuid()
    local lockTime = Rarity.FORGE_LOCKS[pId]
    if not lockTime then
        return false
    end
    local now = (os.mtime and os.mtime()) or (os.time() * 1000)
    return (now - lockTime < 600)
end

function Rarity.setForgeLock(player, locked)
    if not player then return end
    local pId = player:getGuid()
    if locked then
        Rarity.FORGE_LOCKS[pId] = (os.mtime and os.mtime()) or (os.time() * 1000)
    else
        Rarity.FORGE_LOCKS[pId] = nil
    end
end

-- Clears the player's active forge lock on logout.
function Rarity.clearPlayerStorage(player)
    if player and player:isPlayer() then
        Rarity.FORGE_LOCKS[player:getGuid()] = nil
    end
end
