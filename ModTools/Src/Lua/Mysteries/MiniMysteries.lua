DefineClass.MiniMysteries = {
	mini_mystery = false,
	has_mini_mystery = false,
	previous_mini_mysteries = false,
}

function MiniMysteries:StartMiniMystery(map, mini_mystery)
	CreateGameTimeThread(function()
		local seq_list = Scenarios[mini_mystery]
		self.mini_mystery = mini_mystery
		RunSequenceList(seq_list, map)
		self.has_mini_mystery = false
		self.mini_mystery = false
		self.previous_mini_mysteries = self.previous_mini_mysteries or {}
		table.insert(self.previous_mini_mysteries, mini_mystery)
	end, map, mini_mystery)
end

function MiniMysteries:FilterPresets(presets, require_mini_mystery)
	if require_mini_mystery and not self.has_mini_mystery then
		-- Filter for presets with mini mysteries that have not yet occured which is required further down the line
		local previous_mini_mysteries = self.previous_mini_mysteries or {}
		local PresetFilter = function(_,preset)
			local available_sequences = table.subtraction(preset.sequences, previous_mini_mysteries)
			return #available_sequences > 0
		end
		return table.ifilter(presets, PresetFilter)
	else
		return presets
	end
end

function OnMsg.CurrentMapChangeDone(_, map)
	if not UIColony then return end
	
	local asteroid_map_descr = table.find_value(UIColony.asteroids, "map", map)
	local mini_mystery = UIColony.has_mini_mystery
	if mini_mystery and not UIColony.mini_mystery and asteroid_map_descr and asteroid_map_descr.mini_mystery == mini_mystery then
		UIColony:StartMiniMystery(map, mini_mystery)
	end
end

function IsMiniMysteryMap(map, mini_mystery)
	if not UIColony then return end
	
	local map_descr = table.find_value(UIColony.asteroids, "map", map)
	return map_descr and map_descr.mini_mystery == mini_mystery
end
