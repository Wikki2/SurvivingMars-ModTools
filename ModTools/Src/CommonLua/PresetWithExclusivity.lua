DefineClass("PresetWithExclusivityAutoResolve")

DefineClass.PresetWithExclusivity = {
	__parents = { "Preset", "PresetWithExclusivityAutoResolve", },
	properties = {
		{ category = "Exclusivity", id = "IncompatiblePresets", name = "Incompatible", editor = "preset_id_list", default = {}, preset_class = GetPresetClass, item_default = "",
			help = "Defines mutually exclusive presets that cannot coexist. A preset cannot be added if there are exclusive ones already present. The relationship is symmetric - if preset A is incompatible with preset B, than preset B is also incompatible with preset A.", },
		{ category = "Exclusivity", id = "ReplacePresets", name = "Replace", editor = "preset_id_list", default = {}, preset_class = GetPresetClass, item_default = "", require_prop = "CanReplace",
			help = "Presets to be removed when this one is added. A removed preset cannot be added later if the current preset is present, unless they are set to replace each other. Therefore if preset A replaces preset B, preset B is incompatible with preset A.", },
		{ category = "Exclusivity", id = "ExclusivePresets", name = "Exclusive", editor = "preset_id_list", default = {}, preset_class = GetPresetClass, dont_save = true, read_only = true,
			help = "Final list with all presets that would prevent this preset to be added", },
	},
	CanReplace = true,
	NoInstances = true,
}

if FirstLoad then
	ExclusivePresets, ReplacePresets = {}, {}
end

function BuildPresetsExclusivityMaps()
	local exclusive_presets, replace_presets = ExclusivePresets, ReplacePresets
	table.clear(exclusive_presets)
	table.clear(replace_presets)
	for name, class in pairs(ClassDescendants("PresetWithExclusivity")) do
		if class.GlobalMap then
			local exclusive = exclusive_presets[name] or {}
			local replace = replace_presets[name] or {}
			ForEachPreset(name, function(preset)
				local id1 = preset.id
				for _, id2 in ipairs(preset.IncompatiblePresets) do
					exclusive[id1] = table.create_set(exclusive[id1], id2, true)
					exclusive[id2] = table.create_set(exclusive[id2], id1, true)
				end
				for _, id2 in ipairs(preset.ReplacePresets) do
					replace[id1] = table.create_set(replace[id1], id2, true)
					local back_referenced = table.get(replace, id2, id1)
					if back_referenced then
						exclusive[id1] = nil
					else
						exclusive[id2] = table.create_set(exclusive[id2], id1, true)
					end
				end
			end)
			exclusive_presets[name] = exclusive
			replace_presets[name] = replace
		end
	end
end

OnMsg.ModsReloaded = BuildPresetsExclusivityMaps
OnMsg.DataLoaded = BuildPresetsExclusivityMaps

function PresetWithExclusivityAutoResolve:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "IncompatiblePresets" or prop_id == "ReplacePresets" then
		BuildPresetsExclusivityMaps()
	end
end

function PresetWithExclusivity:GetExclusivePresets()
	return table.keys(table.get(ExclusivePresets, self.class, self.id), true)
end

function PresetWithExclusivity:IsExclusiveWith(other)
	if type(other) == "table" then
		other = other.id
	end
	return table.get(ExclusivePresets, self.class, self.id, other)
end

function PresetWithExclusivity:CheckForExclusivePresets(owner)
	local my_exclusive = table.get(ExclusivePresets, self.class, self.id)
	if not next(my_exclusive) then
		return
	end
	local others = self:FetchListFromOwner(owner)
	if others and type(others[1]) == "table" then
		for _, other in ipairs(others) do
			if my_exclusive[other.id] then
				return true
			end
		end
	else
		for _, other in ipairs(others) do
			if my_exclusive[other] then
				return true
			end
		end
	end
end

function PresetWithExclusivity:ReplacePresetsInOwner(owner)
	local to_replace = table.get(ReplacePresets, self.class, self.id) or empty_table
	local exclusive_map = ExclusivePresets[self.class] -- handle the case where the preset is added despite being incompatible with existing presets
	local id = self.id
	local table_get = table.get
	local others = self:FetchListFromOwner(owner)
	if others and type(others[1]) == "table" then
		for _, other in ripairs(others) do
			if to_replace[other.id] or table_get(exclusive_map, other.id, id) then
				other:RemoveFromOwner(owner)
			end
		end
	else
		local global_map = _G[self.GlobalMap]
		assert(global_map)
		if not global_map then return end
		for _, other in ripairs(others) do
			if to_replace[other] or table_get(exclusive_map, other, id) then
				local def = global_map[other]
				assert(def)
				if def then
					def:RemoveFromOwner(owner)
				end
			end
		end
	end
end

function PresetWithExclusivity:CanAdd(owner)
	return not self:CheckForExclusivePresets(owner)
end

function PresetWithExclusivity:OnAdd(owner)
	self:ReplacePresetsInOwner(owner)
end

function ArePresetsExclusive(id1, id2, preset_class)
	return table.get(ExclusivePresets, preset_class, id1, id2)
end
