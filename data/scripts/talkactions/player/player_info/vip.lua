local vip = TalkAction("!vip")

function vip.onSay(player, words, param)
	if not player:isVIP() then
		player:sendTextMessage(MESSAGE_INFO_DESCR, "Your account does not currently have VIP Time.")
		return false
	end

	local expiresAt = player:getVIPEndsAt()
	local remainingDays = math.ceil(math.max(0, expiresAt - os.time()) / 86400)
	local expiration = os.date("%Y-%m-%d %H:%M", expiresAt)
	player:sendTextMessage(MESSAGE_INFO_DESCR,
		string.format("Your account has %d day(s) of VIP Time remaining. VIP grants 10%% bonus experience. Expires: %s.", remainingDays, expiration))
	return false
end

vip:register()
