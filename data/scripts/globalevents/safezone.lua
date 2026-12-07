-- Nexaris Safezone. Coordinates are inclusive, with the same floor on both corners.
local cfg = {
    entrance = Position(998, 1004, 7),
    from = Position(874, 942, 7), to = Position(889, 955, 7),
    portal = 1949, action = 52931, memberStorage = 52931,
    registrationMinutes = 5, firstTilesDelay = 10, nextTilesDelay = 5,
    minPlayers = 2, maxPlayers = 25, lives = 3,
    dustPerEntrant = {3, 2, 1},
}

local phase, players, floor, marks = "closed", {}, {}, {}
local timer, round, entrants, arrival = nil, 0, 0, 0
local tileColors = {
    {effect = CONST_ME_BLUE_HITAREA, text = TEXTCOLOR_LIGHTBLUE},
    {effect = CONST_ME_RED_HITAREA, text = TEXTCOLOR_RED},
    {effect = CONST_ME_GREEN_HITAREA, text = TEXTCOLOR_LIGHTGREEN},
}

local function key(p) return p.x * 65536 + p.y end

local function inside(p)
    return p.z == cfg.from.z and p.x >= cfg.from.x and p.x <= cfg.to.x
        and p.y >= cfg.from.y and p.y <= cfg.to.y
end

local function availableFloor(p)
    local t = Tile(p)
    return t and t:getGround() and not t:getHouse() and not t:hasFlag(TILESTATE_BLOCKSOLID)
        and not t:hasFlag(TILESTATE_FLOORCHANGE) and not t:hasFlag(TILESTATE_TELEPORT)
end

local function portal()
    local t = Tile(cfg.entrance)
    local item = t and t:getItemById(cfg.portal)
    if item and item:getActionId() == cfg.action then return item end
end

local function removePortal()
    local item = portal()
    if item then item:remove() end
end

local function count()
    local n = 0
    for _ in pairs(players) do n = n + 1 end
    return n
end

local function tell(p, msg) p:sendTextMessage(MESSAGE_EVENT_ADVANCE, msg) end

local function announce(msg)
    for guid in pairs(players) do
        local p = Player(players[guid].id)
        if p and p:getGuid() == guid then tell(p, msg) end
    end
end

local function leave(p, msg)
    players[p:getGuid()] = nil
    if inside(p:getPosition()) then
        if not p:teleportTo(p:getTown():getTemplePosition()) then return end
    end
    p:setStorageValue(cfg.memberStorage, -1)
    if msg then tell(p, msg) end
end

local function close(msg)
    phase = "closed"
    if timer then stopEvent(timer); timer = nil end
    removePortal()
    for guid, entry in pairs(players) do
        local p = Player(entry.id)
        if p and p:getGuid() == guid then leave(p, msg) end
    end
    players, floor, marks = {}, {}, {}
end

local function prune()
    for guid, entry in pairs(players) do
        local p = Player(entry.id)
        if not p or p:getGuid() ~= guid then
            players[guid] = nil
        elseif not inside(p:getPosition()) then
            leave(p, "You have left the Safe Zone arena.")
        end
    end
end

local function finish(p, place)
    local amount = (cfg.dustPerEntrant[place] or 0) * entrants
    if amount > 0 then
        local inbox = p:getStoreInbox()
        if inbox and inbox:addItem(Rarity.ESSENCE_ITEM_ID, amount, INDEX_WHEREEVER, FLAG_NOLIMIT) then
            tell(p, string.format("Safe Zone results: rank %d. Your reward of %d Magical Dust has been delivered to your Store Inbox.", place, amount))
        else
            print(string.format("[Safezone] Reward delivery failed: guid=%d, dust=%d", p:getGuid(), amount))
        end
    end
    if place == 1 then Game.broadcastMessage(p:getName() .. " has won the Safe Zone event!", MESSAGE_EVENT_ADVANCE) end
    leave(p, "Your Safe Zone event has ended.")
end

local function checkWinner()
    if count() > 1 then return false end
    for _, entry in pairs(players) do finish(Player(entry.id), 1) end
    close()
    return true
end

-- Entry order breaks ties on tiles that allow players to stack.
local move = Event()
function move.onStepTile(p, from, to)
    local entry = players[p:getGuid()]
    if entry then
        arrival = arrival + 1
        entry.order = arrival
    end
    return true
end
move:register()

local function owners()
    local held = {}
    for guid, entry in pairs(players) do
        local p = Player(entry.id)
        local k = key(p:getPosition())
        if marks[k] and (not held[k] or players[held[k]].order > entry.order) then held[k] = guid end
    end
    return held
end

local startRound
local function scheduleTiles(delay)
    announce(string.format("[Safe Zone] Round %d begins in %d seconds. Watch for the marked tiles.", round + 1, delay))
    timer = addEvent(startRound, delay * 1000)
end

local function pulse(seconds)
    prune()
    if checkWinner() then return end
    local held = owners()
    if seconds > 0 then
        for _, mark in pairs(marks) do
            local pos = mark.position
            pos:sendMagicEffect(mark.color.effect)
            pos:sendMagicEffect(CONST_ME_TUTORIALSQUARE)
            pos:sendMagicEffect(CONST_ME_TUTORIALARROW)
            Game.sendAnimatedText("SAFE ZONE", pos, mark.color.text)
        end
        if seconds <= 3 then announce(string.format("[Safe Zone] Wave in %d...", seconds)) end
        timer = addEvent(function() pulse(seconds - 1) end, 1000)
        return
    end

    local safe, eliminated = {}, {}
    for _, guid in pairs(held) do safe[guid] = true end
    for _, pos in ipairs(floor) do pos:sendMagicEffect(CONST_ME_FIREAREA) end
    for guid, entry in pairs(players) do
        local player = Player(entry.id)
        if not safe[guid] then
            entry.lives = entry.lives - 1
            if entry.lives == 0 then table.insert(eliminated, guid) end
        end
        local result = safe[guid] and "Protected" or "Damaged"
        Game.sendAnimatedText(result, player:getPosition(), safe[guid] and TEXTCOLOR_LIGHTGREEN or TEXTCOLOR_RED)
        tell(player, string.format("[Safe Zone] %s. Lives remaining: %d/%d.", result, entry.lives, cfg.lives))
    end
    if #eliminated == count() then
        for _, guid in ipairs(eliminated) do players[guid].lives = 1 end
        announce("[Safe Zone] The round ended in a tie. Each remaining player returns with one life.")
    else
        -- Simultaneous eliminations share the same placing.
        local place = count() - #eliminated + 1
        for _, guid in ipairs(eliminated) do finish(Player(players[guid].id), place) end
    end
    marks = {}
    if not checkWinner() then scheduleTiles(cfg.nextTilesDelay) end
end

startRound = function()
    prune()
    if checkWinner() then return end
    if round >= 60 then close("The Safe Zone event has reached its round limit and ends in a draw."); return end
    round = round + 1
    local n = count()
    local candidates = {}
    for _, p in ipairs(floor) do
        if availableFloor(p) and not Tile(p):getTopCreature() then table.insert(candidates, p) end
    end
    local needed = math.min(n - 1, math.max(1, math.floor(n * 0.75)), #candidates)
    if needed == 0 then close("The Safe Zone event has been cancelled because no arena tiles are available."); return end
    for i = 1, needed do
        local j = math.random(i, #candidates)
        candidates[i], candidates[j] = candidates[j], candidates[i]
        local pos = candidates[i]
        marks[key(pos)] = {position = pos, color = tileColors[(round + i - 2) % #tileColors + 1]}
    end
    local seconds = math.max(4, 8 - math.floor((round - 1) / 2))
    announce(string.format("[Safe Zone] Round %d: %d safe %s appeared. Take a marked tile within %d seconds. Each tile protects one player.",
        round, needed, needed == 1 and "tile has" or "tiles have", seconds))
    pulse(seconds)
end

local function registrationTick(minutes)
    prune()
    local n = count()
    if minutes > 0 then
        local message
        if minutes == cfg.registrationMinutes then
            message = string.format("The teleporter to the Safe Zone event is now open!\nEnter the teleporter in the Events Room within %d minutes to join.", minutes)
        else
            message = string.format("[Safe Zone] The event starts in %d %s. %d %s registered. The Events Room teleporter closes when the event begins.",
                minutes, minutes == 1 and "minute" or "minutes", n, n == 1 and "participant" or "participants")
        end
        Game.broadcastMessage(message, MESSAGE_EVENT_ADVANCE)
        timer = addEvent(registrationTick, 60000, minutes - 1)
        return
    end
    removePortal()
    if n < cfg.minPlayers then
        Game.broadcastMessage("The teleporter to the Safe Zone event has now closed. The event was cancelled because fewer than two players registered.", MESSAGE_EVENT_ADVANCE)
        close()
        return
    end
    entrants, phase = n, "running"
    Game.broadcastMessage(string.format("The teleporter to the Safe Zone event has now closed!\nThe event has begun with %d participants.", n), MESSAGE_EVENT_ADVANCE)
    scheduleTiles(cfg.firstTilesDelay)
end

local function open()
    if phase ~= "closed" then return "A Safe Zone event is already in progress." end
    if not availableFloor(cfg.entrance) then return "The Safe Zone entrance tile is unavailable." end
    floor = {}
    for x = cfg.from.x, cfg.to.x do
        for y = cfg.from.y, cfg.to.y do
            local p = Position(x, y, cfg.from.z)
            if availableFloor(p) and Tile(p):hasFlag(TILESTATE_PROTECTIONZONE) then table.insert(floor, p) end
        end
    end
    if #floor < cfg.maxPlayers + 1 then return "Not enough walkable protection-zone tiles in the arena." end
    local item = Game.createItem(cfg.portal, 1, cfg.entrance)
    if not item then return "Could not create the entrance portal." end
    item:setActionId(cfg.action)
    phase, round, arrival = "registration", 0, 0
    registrationTick(cfg.registrationMinutes)
    return "Safe Zone registration is now open."
end

local entrance = MoveEvent()
entrance:type("stepin")
function entrance.onStepIn(creature, item, pos, from)
    local p = creature:getPlayer()
    if not p or phase ~= "registration" or pos ~= cfg.entrance then return true end
    prune()
    if players[p:getGuid()] or count() >= cfg.maxPlayers or p:isPzLocked() then
        tell(p, "You cannot enter the Safe Zone arena at this time.")
        p:teleportTo(from)
        return true
    end
    local dest, nearest
    for _, tilePos in ipairs(floor) do
        local tile = Tile(tilePos)
        local distance = (tilePos.x - (cfg.from.x + cfg.to.x) / 2)^2 + (tilePos.y - (cfg.from.y + cfg.to.y) / 2)^2
        if (not nearest or distance < nearest) and not tile:getTopCreature() and tile:queryAdd(p) == RETURNVALUE_NOERROR then
            dest, nearest = tilePos, distance
        end
    end
    if dest and p:teleportTo(dest) then
        arrival = arrival + 1
        players[p:getGuid()] = {id = p:getId(), lives = cfg.lives, order = arrival}
        p:setStorageValue(cfg.memberStorage, 1)
        tell(p, "Welcome to Safe Zone! You have three lives. Stay in the arena until the first round begins.")
    else
        p:teleportTo(from)
        tell(p, "There is no room to enter the arena right now. Please try again shortly.")
    end
    return true
end
entrance:aid(cfg.action)
entrance:register()

local command = TalkAction("/safezone")
function command.onSay(p, words, param)
    if param == "open" then tell(p, open())
    elseif param == "close" then close("The Safe Zone event has been closed by a game master."); tell(p, "The Safe Zone event is closed.")
    else tell(p, string.format("Safe Zone status: %s. Registered players: %d. Commands: /safezone open or /safezone close.", phase, count())) end
    return false
end
command:separator(" ")
command:accountType(4)
command:access(true)
command:register()

local login = CreatureEvent("SafezoneRecovery")
function login.onLogin(p)
    if p:getStorageValue(cfg.memberStorage) == 1 then leave(p, "Your previous Safe Zone session has ended.") end
    return true
end
login:register()

local shutdown = GlobalEvent("SafezoneShutdown")
function shutdown.onShutdown() close() return true end
shutdown:register()

-- Release the previous session before adopting its map position on reload.
if SafezoneCloseSession then SafezoneCloseSession("The Safe Zone event has been reset.") end
SafezoneCloseSession = close
removePortal()
