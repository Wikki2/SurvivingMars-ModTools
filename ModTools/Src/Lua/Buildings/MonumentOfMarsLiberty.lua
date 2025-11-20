DefineClass.MonumentOfMarsLibertyBase = {
	__parents = {"FactionTargetBuilding"},
}

function MonumentOfMarsLibertyBase:BuildingDailyUpdate()
	self.factions_target = {}
	local factions = g_FactionsHolder and g_FactionsHolder:GetFactionsSorted("active only")
	if not factions then
		return
	end

	for _, faction in ipairs(factions) do
		self.factions_target[faction.faction_id] = true
	end
	ObjModified(self)
end

function MonumentOfMarsLibertyBase:BecomeFactionSupporter(colonist, faction_standings)
	if self:Random(100) >= const.MonumentOfMarsLibertyBecomeSupporterChance then
		return
	end

	faction_standings = faction_standings or colonist.faction_standings
	local faction = table.rand(table.keys(table.map(self.factions_target, function(active)
		return active or nil
	end)))
	if faction then
		local max_standing = 3
		for _, faction_standing in pairs(faction_standings) do
			max_standing = Max(faction_standing, max_standing)
		end
		for faction_id, faction_standing in pairs(faction_standings) do
			if faction_standing == max_standing then
				faction_standings[faction_id] = max_standing - 1
			end
		end
		faction_standings[faction] = max_standing
	end
end