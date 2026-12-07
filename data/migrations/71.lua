function onUpdateDatabase()
	logMigration("Updating database to version 72 (Account VIP time)")
	local column = db.storeQuery([[SELECT 1 FROM information_schema.COLUMNS
		WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'accounts' AND COLUMN_NAME = 'vip_ends_at']])
	if column then
		result.free(column)
		return true
	end
	return db.query("ALTER TABLE `accounts` ADD COLUMN `vip_ends_at` BIGINT UNSIGNED NOT NULL DEFAULT 0")
end
