local resetQuests = TalkAction("/resetquests")

function resetQuests.onSay(player)
    local progress = player:kv():scoped("quests")
    for _, key in ipairs(progress:keys()) do
        progress:remove(key)
    end

    local storages = {}
    for _, quest in ipairs(Game.getQuests()) do
        if quest.storageId then storages[quest.storageId] = true end
        for _, mission in ipairs(quest.missions) do
            if mission.storageId then storages[mission.storageId] = true end
        end
    end
    for storage in pairs(storages) do
        player:removeStorageValue(storage)
    end

    player:sendQuestLog()
    player:sendTextMessage(MESSAGE_EVENT_ADVANCE, "Your quest progress has been reset. You can claim the quest chests again.")
    return false
end

resetQuests:accountType(ACCOUNT_TYPE_GOD)
resetQuests:access(true)
resetQuests:register()
