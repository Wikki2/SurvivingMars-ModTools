DefineClass.DistToTag = {
	__parents = { "PropertyObject", },
	properties = {
		{ category = "General", id = "Tag",  name = "Tag",  editor = "preset_id", default = false, preset_class = "PrefabTag" },
		{ category = "General", id = "MinDist", name = "Min Dist", editor = "number", default = false, scale = "m", no_edit = function (self) return self.Op ~= "Between" and self.Op ~= ">" end },
		{ category = "General", id = "MaxDist", name = "Max Dist", editor = "number", default = false, scale = "m", no_edit = function (self) return self.Op ~= "Between" and self.Op ~= "<" end },
		{ category = "General", id = "Op",   name = "Op",   editor = "choice", default = '>', items = {'>', '<', 'Between'} },
	},
}

function DistToTag:EditorView()
	local tag = self.Tag or ""
	if self.Op == "<" then
		return Untranslated(tag .. " < " .. FormatNumberProp(self.MaxDist or 0, "m"))
	elseif self.Op == ">" then
		return Untranslated(tag .. " > " .. FormatNumberProp(self.MinDist or max_int, "m"))
	else
		return Untranslated(tag .. " > " .. FormatNumberProp(self.MinDist or 0, "m") .. " < " .. FormatNumberProp(self.MaxDist or max_int, "m"))
	end
end

function DistToTag:GetError()
	if self.Op == "<" and (self.MaxDist or max_int) >= max_int
	or self.Op == ">" and (self.MinDist or 0) <= 0
	or self.Op == "Between" and (self.MinDist or 0) <= 0 and (self.MaxDist or max_int) >= max_int then
		return "Wrong limits"
	end
end

DefineClass.DistToTypeTag = {
	__parents = { "DistToTag", },
	properties = {
		{ category = "General", id = "MinArea",  name = "Min Area",  editor = "number", default = 0, min = 0, help = "Minimum number of tiles"},
	},
}

DefineClass.PrefabTag = {
	__parents = { "Preset", },
	properties = {
		{ category = "General", id = "Persistable",      name = "Persistable",           editor = "bool",        default = false, help = "POI prefabs with such tag will try to persist their location between map generations." },
		{ category = "General", id = "MapRelated",       name = "Map Related",           editor = "bool",        default = false, help = "Prefabs with such tag will not be normally allowed unless specified by the map." },
		{ category = "General", id = "TagDist",          name = "Dist To Prefab Tags",   editor = "nested_list", default = false, class = "DistToTag", help = "Defines the distances to the border of other POI prefab with specified tags" },
		{ category = "General", id = "TypeTagDist",      name = "Dist To Type Tag",      editor = "nested_list", default = false, class = "DistToTypeTag", help = "Defines the distances to the border of other prefab type areas with specified tags" },
		{ category = "General", id = "TagDistStats",     name = "All Dist Stats",        editor = "text",        default = "", lines = 1, max_lines = 20, dont_save = true, read_only = true },
		{ category = "General", id = "PrefabPOI",        name = "POI Types",             editor = "text",        default = "", lines = 1, max_lines = 20, dont_save = true, read_only = true },
		{ category = "General", id = "PrefabTypes",      name = "Prefab Types",          editor = "text",        default = "", lines = 1, max_lines = 20, dont_save = true, read_only = true },
		{ category = "General", id = "Prefabs",          name = "Prefabs",               editor = "text",        default = "", lines = 1, max_lines = 30, dont_save = true, read_only = true },
	},
	EditorMenubarName = "Prefab Tags",
	EditorIcon = "CommonAssets/UI/Icons/list.png",
	EditorMenubar = "Map.Generate",
	StoreAsTable = false,
	GlobalMap = "PrefabTags",
}


function DistToTag:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "Op" then
		if self.Op == "<" then
			self.MinDist = false
		elseif self.Op == ">" then
			self.MaxDist = false
		end
	end
end

function PrefabTag:GetSaveFileHeader_string(key)
	return MapGenPreset_GetSaveFileHeader_string(self, key)
end

function PrefabTag:GetEditorViewPresetPrefix()
	return self.Persistable and "<color 255 255 0>" or ""
end

function PrefabTag:GetEditorViewPresetPostfix()
	return self.Persistable and "</color>" or ""
end

function PrefabTag:GetTagDistStats()
	local tag_to_tag_limits, tag_to_type_limits = GetPrefabTagsLimits(true)
	local stats = {}
	for tag, limits in sorted_pairs(tag_to_tag_limits[self.id]) do
		local min_dist, max_dist = limits.MinDist or 0, limits.MaxDist or max_int
		if min_dist > 0 then
			stats[#stats + 1] = string.format("%s > %d m", tag, min_dist / guim)
		end
		if max_dist < max_int then
			stats[#stats + 1] = string.format("%s < %d m", tag, max_dist / guim)
		end
	end
	
	for tag, limits in sorted_pairs(tag_to_type_limits[self.id]) do
		local min_dist, max_dist = limits.MinDist or 0, limits.MaxDist or max_int
		if min_dist > 0 then
			stats[#stats + 1] = string.format("%s > %d m", tag, min_dist / guim)
		end
		if max_dist < max_int then
			stats[#stats + 1] = string.format("%s < %d m", tag, max_dist / guim)
		end
	end
	table.sort(stats)
	return table.concat(stats, "\n")
end

function PrefabTag:GetPrefabPOI()
	local tag = self.id
	local presets = {}
	ForEachPreset("PrefabPOI", function(preset, group, tag, presets)
		local tags = preset.Tags or empty_table
		if tags[tag] then
			presets[#presets + 1] = preset.id
		end
	end, tag, presets)
	table.sort(presets)
	return table.concat(presets, "\n")
end

function PrefabTag:GetPrefabTypes()
	local tag = self.id
	local presets = {}
	ForEachPreset("PrefabType", function(preset, group, tag, presets)
		local tags = preset.Tags or empty_table
		if tags[tag] then
			presets[#presets + 1] = preset.id
		end
	end, tag, presets)
	table.sort(presets)
	return table.concat(presets, "\n")
end

function PrefabTag:GetPrefabs()
	local tag = self.id
	local presets = {}
	local markers = PrefabMarkers
	for _, marker in ipairs(markers) do
		local tags = marker.tags or empty_table
		if tags[tag] then
			presets[#presets + 1] = markers[marker]
		end
	end
	table.sort(presets)
	return table.concat(presets, "\n")
end

function PrefabTag:GetError()
	local tag_to_tag_limits, tag_to_type_limits = GetPrefabTagsLimits()
	for tag, limits in sorted_pairs(tag_to_tag_limits[self.id]) do
		local min_dist, max_dist = limits[1] or min_int, limits[2] or max_int
		if min_dist >= max_dist then
			return "Invalid limitst"
		end
	end
	for tag, limits in sorted_pairs(tag_to_type_limits[self.id]) do
		local min_dist, max_dist = limits[1] or min_int, limits[2] or max_int
		if min_dist >= max_dist then
			return "Invalid limitst"
		end
	end
end

----

function GetPrefabTagsLimits(mirror)
	local tag_to_tag_limits = {}
	local tag_to_type_limits = {}
	for tag1, tag_info in pairs(PrefabTags) do
		local tag_limits
		local type_limits
		for _, entry in ipairs(tag_info.TagDist) do
			if not tag_limits then
				tag_limits = tag_to_tag_limits[tag1]
				if not tag_limits then
					tag_limits = {}
					tag_to_tag_limits[tag1] = tag_limits
				end
			end
			local tag2 = entry.Tag
			local limits = tag_limits[tag2]
			if not limits then
				limits = {}
				tag_limits[tag2] = limits
				if mirror and tag1 ~= tag2 then
					table.set(tag_to_tag_limits, tag2, tag1, limits)
				end
			end
			limits.MinDist = Max(limits.MinDist or 0, entry.MinDist or 0)
			limits.MaxDist = Min(limits.MaxDist or max_int, entry.MaxDist or max_int)
		end
		
		for _, entry in ipairs(tag_info.TypeTagDist) do
			if not type_limits then
				type_limits = tag_to_type_limits[tag1]
				if not type_limits then
					type_limits = {}
					tag_to_type_limits[tag1] = type_limits
				end
			end
			local tag2 = entry.Tag
			local limits = type_limits[tag2]
			if not limits then
				limits = {}
				type_limits[tag2] = limits
				if mirror and tag1 ~= tag2 then
					table.set(tag_to_type_limits, tag2, tag1, limits)
				end
			end
			limits.MinArea = entry.MinArea
			limits.MinDist = Max(limits.MinDist or 0, entry.MinDist or 0)
			limits.MaxDist = Min(limits.MaxDist or max_int, entry.MaxDist or max_int)
		end
	end
	return tag_to_tag_limits, tag_to_type_limits
end

function GetPrefabTagsPersistable()
	local tags = {}
	for tag, tag_info in pairs(PrefabTags) do
		if tag_info.Persistable then
			tags[tag] = true
		end
	end
	return tags
end

----

function PrefabTagsCombo()
	local tags = {}
	ForEachPreset("PrefabTag", function(preset, group, tags)
		tags[#tags + 1] = preset.id
	end, tags)
	table.sort(tags)
	return tags
end

----

AppendClass.MapDataPreset = { properties = {
	{ category = "Random Map", id = "PersistedPrefabs", editor = "prop_table", default = empty_table, no_edit = true },
	{ category = "Random Map", id = "PersistedPrefabsPreview", name = "Persisted Prefabs", editor = "text", default = "", read_only = true, lines = 1, max_lines = 10 }
}}

function MapDataPreset:GetPersistedPrefabsPreview()
	local text = {}
	for _, entry in ipairs(self.PersistedPrefabs) do
		text[#text + 1] = table.concat(entry, ", ")
	end
	return table.concat(text, "\n")
end
