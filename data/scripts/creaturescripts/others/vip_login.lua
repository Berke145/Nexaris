local vipBenefitsLogin = CreatureEvent("VIPBenefitsLogin")

function vipBenefitsLogin.onLogin(player)
	local playerId = player:getId()
	addEvent(function(id)
		local onlinePlayer = Player(id)
		if not onlinePlayer or not SyncPlayerVIPBenefits then
			return
		end

		local ok, err = pcall(SyncPlayerVIPBenefits, onlinePlayer)
		if not ok then
			print("[VIP] Failed to refresh benefits for " .. onlinePlayer:getName() .. ": " .. tostring(err))
		end
	end, 1, playerId)
	return true
end

vipBenefitsLogin:register()
