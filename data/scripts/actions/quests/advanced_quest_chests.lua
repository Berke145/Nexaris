-- Keys are persistent per-character quest names. All UIDs in one quest share one claim.
-- Map each chest using a free Unique ID. For multiple items, use a bag as the root
-- (e.g. id = 2853, contents = {{id = 3388}, {id = 3031, count = 50}}).
-- Optional chest fields: experience, mount (mount ID), outfit = {male = 152, female = 156, addon = 1}.
-- Each quest can override this percentage with rarityChance.
local DEFAULT_QUEST_RARITY_CHANCE = 14
local quests = {
    yalaharian_addons = {
        minLevel = 150,
        maxRarity = Rarity.TIERS.COMMON,
        legacyStorage = 20000,
        chests = {
            [20000] = {outfit = {female = 324, male = 325, addon = 3}},
        },
    },
    citizen_training = {
        minLevel = 8,
        maxRarity = Rarity.TIERS.COMMON,
        legacyStorage = 20001,
        chests = {
            [20001] = {
                id = 3043, count = 20, experience = 500000,
                outfit = {female = 136, male = 128, addon = 3},
            },
        },
    },
    crown_equipment = {
        minLevel = 8,
        maxRarity = Rarity.TIERS.RARE,
        legacyStorage = 20002,
        chests = {
            [20002] = {
                id = 2853, experience = 500000,
                contents = {{id = 3385}, {id = 3381}, {id = 3382}},
            },
        },
    },
    mage_equipment = {
        minLevel = 8,
        maxRarity = Rarity.TIERS.RARE,
        legacyStorage = 20003,
        chests = {
            [20003] = {
                id = 2853, experience = 500000,
                contents = {{id = 3210}, {id = 645}, {id = 8075}},
            },
        },
    },
    demon_equipment = {
        minLevel = 80,
        maxRarity = Rarity.TIERS.EPIC,
        legacyStorage = 20004,
        chests = {
            [20004] = {
                id = 2853, experience = 1000000,
                contents = {{id = 3387}, {id = 3420}, {id = 3554}},
            },
        },
    },
    wayfarer_addons = {
        minLevel = 150,
        maxRarity = Rarity.TIERS.COMMON,
        legacyStorage = 20005,
        chests = {
            [20005] = {outfit = {female = 366, male = 367, addon = 3}},
        },
    },
    soft_boots = {
        minLevel = 150,
        maxRarity = Rarity.TIERS.LEGENDARY,
        legacyStorage = 20006,
        chests = {
            [20006] = {id = 6529},
        },
    },
    backpack_of_holding = {
        minLevel = 150,
        maxRarity = Rarity.TIERS.COMMON,
        legacyStorage = 20007,
        chests = {
            [20007] = {id = 3253},
        },
    },
    frozen_starlight = {
        minLevel = 150,
        maxRarity = Rarity.TIERS.COMMON,
        legacyStorage = 20008,
        chests = {
            [20008] = {id = 3249},
        },
    },
    stuffed_dragon = {
        minLevel = 150,
        maxRarity = Rarity.TIERS.COMMON,
        legacyStorage = 20009,
        chests = {
            [20009] = {id = 5791},
        },
    },
    engraved_wedding_ring = {
        minLevel = 150,
        maxRarity = Rarity.TIERS.LEGENDARY,
        legacyStorage = 20010,
        chests = {
            [20010] = {id = 9585},
        },
    },
    bed_decoration = {
        minLevel = 250,
        maxRarity = Rarity.TIERS.COMMON,
        legacyStorage = 20011,
        chests = {
            [20011] = {id = ITEM_DECORATION_KIT, unwrapId = 707},
        },
    },
    mexcalibur = {
        minLevel = 400,
        maxRarity = Rarity.TIERS.COMMON,
        legacyStorage = 20012,
        chests = {
            [20012] = {id = 8152},
        },
    },
    annihilator = {
        minLevel = 100,
        legacyStorage = 20013,
        maxRarity = Rarity.TIERS.EPIC,
        chests = {
            [2000] = {id = 3388},
            [2001] = {id = 3288},
            [2002] = {id = 3319},
            [2003] = {id = 2856, contents = {{id = 3213}}},
        },
    },
}

local function tierWeight(tier)
    local entry = Rarity.LOOT_CONFIG.TIER_WEIGHT_CONFIG[tier]
    if entry then return entry.weight end
    -- Eternal has no monster loot weight. Only quests capped at Eternal include it.
    return tier == Rarity.TIERS.ETERNAL and 1 or 0
end

local function rollEquipment(item, quest)
    if quest.maxRarity == Rarity.TIERS.COMMON or not Rarity.isEligible(item) then
        return
    end
    local chance = quest.rarityChance or DEFAULT_QUEST_RARITY_CHANCE
    if math.random(10000) > chance * 100 then
        return
    end

    local total = 0
    for tier = Rarity.TIERS.UNCOMMON, quest.maxRarity do
        total = total + tierWeight(tier)
    end
    if total == 0 then return end
    local pick = math.random(total)
    for tier = Rarity.TIERS.UNCOMMON, quest.maxRarity do
        pick = pick - tierWeight(tier)
        if pick <= 0 then
            Rarity.applyTierToItem(item, tier, false)
            return
        end
    end
end

-- Build a single detached item tree so failed delivery cannot leave partial rewards.
local function makeReward(spec, quest)
    local item = Game.createItem(spec.id, spec.count or 1)
    if not item then return nil end
    if spec.unwrapId then
        local name = ItemType(spec.unwrapId):getName()
        item:setAttribute(ITEM_ATTRIBUTE_WRAPID, spec.unwrapId)
        item:setAttribute(ITEM_ATTRIBUTE_DESCRIPTION, "Unwrap this decoration kit in your house to place a " .. name .. ".")
    end
    for _, childSpec in ipairs(spec.contents or {}) do
        local child = makeReward(childSpec, quest)
        if not child or not item:isContainer() or item:addItemEx(child) ~= RETURNVALUE_NOERROR then
            item:remove()
            return nil
        end
    end
    rollEquipment(item, quest)
    return item
end

local function checkItem(spec)
    local itemType = ItemType(spec.id)
    assert(itemType and itemType:getId() > 0, "Unknown quest reward item " .. tostring(spec.id))
    if spec.unwrapId then
        assert(spec.id == ITEM_DECORATION_KIT and ItemType(spec.unwrapId):getId() > 0, "Invalid wrapped quest reward")
    end
    local count = spec.count or 1
    assert(count >= 1 and count == math.floor(count) and
        (count == 1 or (itemType:isStackable() and count <= itemType:getStackSize())), "Invalid quest reward count")
    if spec.contents then
        assert(itemType:isContainer() and #spec.contents <= itemType:getCapacity(), "Invalid quest reward container")
        for _, child in ipairs(spec.contents) do checkItem(child) end
    end
end

local byUid = {}
local action = Action()
for name, quest in pairs(quests) do
    assert(Rarity.TIER_INFO[quest.maxRarity], "Invalid maxRarity for " .. name)
    assert(not quest.rarityChance or (quest.rarityChance >= 0 and quest.rarityChance <= 100), "Invalid rarityChance for " .. name)
    for uid, reward in pairs(quest.chests) do
        assert(not byUid[uid], "Duplicate quest chest UID " .. uid)
        if reward.id then checkItem(reward) end
        assert(reward.id or reward.experience or reward.mount or reward.outfit, "Empty quest chest " .. uid)
        if reward.experience then assert(math.type(reward.experience) == "integer" and reward.experience > 0, "Invalid chest experience") end
        if reward.mount then assert(math.type(reward.mount) == "integer" and reward.mount > 0, "Invalid quest reward mount ID") end
        if reward.outfit then
            local outfit = reward.outfit
            assert(type(outfit.male) == "number" and type(outfit.female) == "number", "Missing quest outfit IDs")
            assert(not outfit.addon or outfit.addon == 1 or outfit.addon == 2 or outfit.addon == 3, "Invalid quest outfit addon")
        end
        byUid[uid] = {name = name, quest = quest, reward = reward}
        action:uid(uid)
    end
end

local function describeItem(item)
    local tier = Rarity.getItemTier(item)
    local prefix = tier > Rarity.TIERS.COMMON and Rarity.TIER_INFO[tier].name .. " " or ""
    if item:getCount() > 1 and item:getType():isStackable() then
        return item:getCount() .. " " .. prefix .. item:getPluralName()
    end
    return prefix .. item:getName()
end

local function outfitName(sex, lookType)
    for _, outfit in ipairs(Game.getOutfits(sex)) do
        if outfit.lookType == lookType then return outfit.name end
    end
    return "Outfit " .. lookType
end

function action.onUse(player, chest)
    local entry = byUid[chest.uid]
    local progress = player:questKV(entry.name)
    if progress:get("reward") or (entry.quest.legacyStorage and player:getStorageValue(entry.quest.legacyStorage) == 1) then
        player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "The chest is empty.")
        return true
    end
    if player:getLevel() < (entry.quest.minLevel or 1) then
        player:sendCancelMessage("You need level " .. entry.quest.minLevel .. " to claim this reward.")
        return true
    end

    local reward = entry.reward
    local summary = {}
    if reward.id then
        local item = makeReward(reward, entry.quest)
        if not item then
            player:sendCancelMessage("The reward could not be prepared.")
            return true
        end
        summary[1] = describeItem(item)
        if reward.contents then
            local contents = {}
            for _, child in ipairs(item:getItems()) do
                contents[#contents + 1] = describeItem(child)
            end
            summary[1] = summary[1] .. " (" .. table.concat(contents, ", ") .. ")"
        elseif reward.unwrapId then
            summary[1] = summary[1] .. " (" .. ItemType(reward.unwrapId):getName() .. ")"
        end
        if player:addItemEx(item, false) ~= RETURNVALUE_NOERROR then
            item:remove()
            player:sendCancelMessage("You need more capacity or inventory space to claim this reward.")
            return true
        end
    end

    if reward.experience then
        local before = player:getExperience()
        player:addExperience(reward.experience, true)
        local gained = tostring(player:getExperience() - before)
        local formatted = gained:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
        summary[#summary + 1] = formatted .. " XP"
    end
    local outfit = reward.outfit
    if outfit then
        local lookType = player:getSex() == PLAYERSEX_FEMALE and outfit.female or outfit.male
        local name = outfitName(player:getSex(), lookType)
        if outfit.addon then
            player:addOutfitAddon(lookType, outfit.addon)
            summary[#summary + 1] = name .. (outfit.addon == 3 and " outfit (addons 1 & 2)" or " outfit (addon " .. outfit.addon .. ")")
        else
            player:addOutfit(lookType)
            summary[#summary + 1] = name .. " outfit"
        end
    end
    if reward.mount then
        player:addMount(reward.mount)
        local name = tostring(reward.mount)
        for _, mount in ipairs(Game.getMounts()) do
            if mount.id == reward.mount then name = mount.name break end
        end
        summary[#summary + 1] = name .. " mount"
    end
    progress:set("reward", true)
    if entry.quest.legacyStorage then player:setStorageValue(entry.quest.legacyStorage, 1) end
    progress:set("completedAt", os.time())
    player:sendTextMessage(MESSAGE_INFO_DESCR, "Quest rewards: " .. table.concat(summary, ", ") .. ".")
    player:getPosition():sendMagicEffect(30)
    return true
end

action:register()

-- Characters may already have a reward claim from before the XML log used storage IDs.
local syncLog = CreatureEvent("SyncChestQuestLog")
function syncLog.onLogin(player)
    for name, quest in pairs(quests) do
        local storage = quest.legacyStorage
        if storage and player:getStorageValue(storage) ~= 1 and player:questKV(name):get("reward") then
            player:setStorageValue(storage, 1)
        end
    end
    return true
end
syncLog:register()
