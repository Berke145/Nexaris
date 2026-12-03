-- Essence fusion is obsolete now that Magical Dust is a single shared item.
-- Keep these functions for compatibility with old callers and reject requests.
Rarity = Rarity or {}

function Rarity.canFuseEssence(player, sourceTier, count)
    if not player or not player:isPlayer() then
        return false, "Invalid player."
    end
    return false, "Magical Dust is a single shared material and cannot be tier-fused."
end

function Rarity.fuseEssence(player, sourceTier, count)
    local canFuse, reason = Rarity.canFuseEssence(player, sourceTier, count)
    return false, reason
end
