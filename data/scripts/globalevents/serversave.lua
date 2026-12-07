local function savingServer()
    Game.broadcastMessage("Saving server...", MESSAGE_INFO_DESCR)
    saveServer()
    Game.broadcastMessage("Server saved, next save in 30 minutes.", MESSAGE_STATUS_WARNING)
end

local serverSave = GlobalEvent("ServerSave")
function serverSave.onThink(interval, lastExecution)
    Game.broadcastMessage("Automatic server save in 20 seconds!", MESSAGE_STATUS_WARNING)
    addEvent(savingServer, 20000)
    return true
end
serverSave:interval(30 * 60 * 1000)
serverSave:register()