const.BiomeTileSize = const.BiomeTileSize or const.TypeTileSize
DefineMapGrid("BiomeGrid", 16, const.BiomeTileSize, 64, config.BiomeGridSaveInMap, true)

local consts = const.RandomMap
local max_value = const.MaxBiomeValue -- MAX_BIOME_VALUE in luaRandomMap.cpp, defines the max number of presets; we keep it lower than 2^16 to avoid overallocating memory in the two static arrays in lua_BiomeGridRemap
local height_scale = const.TerrainHeightScale
local height_max = const.MaxTerrainHeight
local type_tile = const.TypeTileSize
local wd_max = consts.BiomeMaxWaterDist
local biome_height_offset = DefineConstIntScaled("RandomMap", "BiomeHeightOffset", height_max, "m", "Maximum height offset for biome matchmaking")
local biome_max_height = height_max + biome_height_offset
local h_max, h_scale = biome_max_height/height_scale, guim/height_scale
local min_sl, max_sl = consts.BiomeMinSeaLevel/height_scale, consts.BiomeMaxSeaLevel/height_scale

assert(guim % height_scale == 0)

BiomeMatchParams = {
	{ id = "Height",    name = "Height",        units = "(m)",   min = 0,         max = h_max,  default = 0, scale = h_scale, use_offset = true, help = "Absolute height value on the map" },
	{ id = "Slope",     name = "Slope",         units = "(deg)", min = 0,         max = 90*60,  default = 0, scale = 60, help = "Slope angle: 0 flat, 90 vertical" },
	{ id = "Wet",       name = "Humidity",      units = "(%)",   min = 0,         max = 100,    default = 50, help = "Humidity % derived from erosion intensity" },
	{ id = "Hardness",  name = "Soil Hardness", units = "(%)",   min = 0,         max = 100,    default = 0, scale = 1, help = "Defines how much rigid is the soil agains erosion: 100% is solid rock without any erosion" },
	{ id = "Orient",    name = "Orientation",                    min = 0,         max = 1000,   default = 0, scale = 1000, help = "Slope orientation towards the sun: 0 Shadow, 1 Sunlit" },
	{ id = "SeaLevel",  name = "Sea Level",     units = "(m)",   min = min_sl,    max = max_sl, default = max_sl, scale = h_scale, help = "Height above or below Sea Level set it MapData" },
	{ id = "WaterDist", name = "Water Dist",    units = "(m)",   min = -wd_max,   max = wd_max, default = wd_max, scale = guim, help = "Distance in (-) or out (+) the water border line" },
}

function BiomeWaterDist(water_grid)
	if not water_grid then return end
	local dist_out = GridDest(water_grid)
	if GridIsFlat(water_grid) then
		local value = GridGet(water_grid, 0, 0)
		dist_out:clear(value == 0 and wd_max or -wd_max)
		return dist_out
	end
	GridInvert(water_grid)
	GridDistance(water_grid, dist_out, type_tile, wd_max)
	GridInvert(water_grid)
	local dist_in = GridDest(water_grid)
	GridDistance(water_grid, dist_in, type_tile, wd_max)
	local dist = GridAddMulDiv(dist_out, dist_in, -1)
	return dist
end

function BiomeMatchItems()
	local items = {}
	for _, param in ipairs(BiomeMatchParams) do
		items[#items + 1] = { value = param.id , text = param.name }
	end
	return items
end

DefineClass.Biome = {
	__parents = { "Preset", },
	properties = {
		{ category = "Preset", id = "Group", editor = "combo", default = "Default", 
			items = function(obj)
				local groups = {}
				for _, group in ipairs(Presets.RegionDef) do
					for _, region in ipairs(group) do
						if group[region.id] == region then
							groups[region.id] = region.id .. " (Region)"
						end
					end
				end
				for group in pairs(Presets.Biome) do
					if not groups[group] and type(group) == "string" then
						groups[group] = group .. " (Group)"
					end
				end
				return ToCombo(groups)
			end,
			buttons = function(self) return Regions[self.group] and {{ name = "Open Editor", icon = "CommonAssets/UI/Ged/explorer.tga", func = "EditGroupPreset" }} end,
		},
		
		{ category = "Biome", id = "grid_value",    name = "Grid Value",    editor = "number", default = 0, min = 0, max = max_value, read_only = true, help = "Value stored in the Biome grid." },
		{ category = "Biome", id = "palette_color", name = "Palette Color", editor = "color",  default = -16777216, },
		{ category = "Biome", id = "biome_buttons",                         editor = "buttons", no_edit = function(self) return not self:GetCollisionPreset() end, buttons = {{"Fix Collision", "FixCollision"}} },
		
		{ category = "Prefabs", id = "PrefabTypeWeights",      name = "Prefab Types",     editor = "nested_list", default = false, base_class = "BiomePrefabTypeWeight", inclusive = true },
		{ category = "Prefabs", id = "RandTypeMixing",         name = "Rand Type Mixing", editor = "bool",        default = false, help = "The type mixing will be randoimized even for biomes using the same mixing pattern." },
		{ category = "Prefabs", id = "FilteredPrefabsPreview", name = "Filtered Prefabs", editor = "number",      default = 0, dont_save = true, read_only = true, },
		{ category = "Prefabs", id = "TypeMixingPreset",       name = "Mixing Pattern",   editor = "preset_id",   default = "", preset_class = "NoisePreset", },
		{ category = "Prefabs", id = "TypeMixingPreview",      name = "Mixing Preview",   editor = "grid",        default = false,
			no_edit = function(self) return self.TypeMixingPreset == "" end, frame = 1, min = PropGetter("PreviewSize"),
			dont_save = true, read_only = true, no_validate = true, color = PropGetter("PreviewColor"), palette = PropGetter("PreviewPalette")},
		{ category = "Prefabs", id = "PreviewColor",           name = "Mixing Colors",    editor = "bool",        default = false },
		{ category = "Prefabs", id = "PreviewSize",            name = "Preview Size",     editor = "number",      default = 512, min = 128, max = 1024, dont_save = true },

		{ category = "Matching", id = "CompareParam",  name = "Compare Param",    editor = "set",         default = empty_table, items = BiomeMatchItems, max_items_in_set = 1, dont_save = true },
	},
	
	EditorMenubarName = "Biomes",
	EditorMenubar = "Map.Generate",
	EditorIcon = "CommonAssets/UI/Icons/biology plants seed.png",
	EditorView = Untranslated("<id> <color 0 128 0><grid_value></color>"),
	StoreAsTable = false,
	FilePerGroup = "Biomes",
	
	PreviewPalette = false,
}

function Biome:SetGroup(group)
	local idx = string.find_lower(group, "(")
	if idx then
		group = string.sub(group, 1, idx - 1)
	end
	group = string.trim_spaces(group)
	return Preset.SetGroup(self, group)
end

function Biome:GetSaveFileHeader_string(key)
	return MapGenPreset_GetSaveFileHeader_string(self, key)
end

DefineModItemPreset("Biome", { EditorName = "Biome", EditorSubmenu = "Maps" })

for _, match in ipairs(BiomeMatchParams) do
	local maxw = 200
	local id, name, units, min, max, scale, help = match.id, match.name, match.units or "", match.min, match.max, match.scale, match.help
	local function no_edit(self)
		local cmp_id = self:GetCompareId()
		return cmp_id and cmp_id ~= id
	end
	table.iappend(Biome.properties, {
		{ category = "Matching", id = id .. "From",    name = name .. " From " .. units,      editor = "number", default = false, min = min, max = max,  scale = scale, no_edit = no_edit, slider = true, recalc_curve = id, help = help }, 
		{ category = "Matching", id = id .. "Best",    name = name .. " Best" .. units, editor = "number", default = false, min = min, max = max,  scale = scale, no_edit = no_edit, slider = true, recalc_curve = id, help = help },
		{ category = "Matching", id = id .. "BestEnd", name = name .. " Best End" .. units,   editor = "number", default = false, min = min, max = max,  scale = scale, no_edit = no_edit, slider = true, recalc_curve = id, help = help },
		{ category = "Matching", id = id .. "To",      name = name .. " To " .. units,        editor = "number", default = false, min = min, max = max,  scale = scale, no_edit = no_edit, slider = true, recalc_curve = id, help = help },
		{ category = "Matching", id = id .. "Weight",  name = name .. " Weight",              editor = "number", default = 100,   min = 0,   max = maxw, scale = 100, no_edit = no_edit, slider = true, recalc_curve = id }, 
		{ category = "Matching", id = id .. "Curve",   name = name .. " Curve",               editor = "grid",   default = false, dont_save = true, read_only = true, no_edit = no_edit, no_validate = true, dont_normalize = true, frame = 1, help = help }, 
	})
	Biome["Get" .. id .. "Curve"] = function(self)
		return self[id .. "Curve"] or self["CalcCurve" .. id](self)
	end
	Biome["CalcCurve" .. id] = function(self, notify)
		local grid = self[id .. "Curve"]
		local w, h = 256, 64
		if not grid then
			grid = NewComputeGrid(w, h, "U", 8)
			self[id .. "Curve"] = grid
		end
		grid:clear()
		local weight, x_from, x_best_start, x_best_end, x_to = self[id .. "Weight"], self[id .. "From"], self[id .. "Best"], self[id .. "BestEnd"], self[id .. "To"]
		local x0, x1 = x_from or min, x_to or max
		local x_best = x_best_start or x_best_end
		x_best_start = x_best_start or x_best
		x_best_end = x_best_end or x_best
		local MulDivRound = MulDivRound
		for gx = 0, w-1 do
			local x = min + MulDivRound(max - min, gx, w - 1)
			if x >= x0 and x <= x1 then
				local wi = weight
				if not x_best then
					--
				elseif x_from and x >= x0 and x < x_best_start and x_best_start > x0 then
					wi = MulDivRound(weight, x - x0, x_best_start - x0)
				elseif x_to and x <= x1 and x > x_best_end and x_best_end < x1 then
					wi = MulDivRound(weight, x1 - x, x1 - x_best_end)
				end
				local gy = MulDivRound(h - 1, maxw - wi, maxw)
				GridDrawColumn(grid, gx, gy, 255, 128)
			end
		end
		if notify then
			ObjModified(self)
		end
		return grid
	end
end

AppendClass.MapDataPreset = {
	properties = {    
		{ category = "Random Map", id = "WorldRegion",          name = "Region",                 editor = "preset_id",      default = false, preset_class = "RegionDef" },
		{ category = "Random Map", id = "HeightMin",            name = "Height Black Value",     editor = "number",         default = 10 * guim, scale = "m", min = 0, max = height_max, slider = true, help = "Value corresponding to black grayscale level" },
		{ category = "Random Map", id = "HeightMax",            name = "Height White Value",     editor = "number",         default = height_max - 10 * guim, scale = "m", min = 0, max = height_max, slider = true, help = "Value corresponding to white grayscale level" },
		{ category = "Random Map", id = "HeightOffset",         name = "Height Match Offset",    editor = "number",         default = 0, scale = "m", min = 0, max = biome_height_offset, slider = true, help = "Offsets the height and the sea level for biome matchmaking" },
		{ category = "Random Map", id = "WetMin",               name = "Wet Black Value",        editor = "number",         default = 0, scale = "%", min = 0, max = 100, slider = true, help = "Value corresponding to black grayscale level" },
		{ category = "Random Map", id = "WetMax",               name = "Wet White Value",        editor = "number",         default = 100, scale = "%", min = 0, max = 100, slider = true, help = "Value corresponding to white grayscale level" },
		{ category = "Random Map", id = "SeaLevel",             name = "Sea Level",              editor = "number",         default = 0, scale = "m", min = 0, max = height_max, slider = true, help = "Global water level" },
		{ category = "Random Map", id = "SeaPreset",            name = "Sea Preset",             editor = "preset_id",      default = false, preset_class = "WaterObjPreset", help = "Global water preset" },
		{ category = "Random Map", id = "SeaMinDist",           name = "Sea Min Dist",           editor = "number",         default = 32*guim, scale = "m", min = 0, help = "Global water min border" },
		{ category = "Random Map", id = "MinBumpSlope",         name = "Min Bump Slope",         editor = "number",         default = 10*60, scale = "deg", min = 0, max = 90*60, slider = true },
		{ category = "Random Map", id = "MaxBumpSlope",         name = "Max Bump Slope",         editor = "number",         default = 40*60, scale = "deg", min = 0, max = 90*60, slider = true },
	}
}

function MapDataPreset:GetBiomeGroups()
	local region = self.WorldRegion
	local groups = table.get(Regions, region, "biome_groups")
	if not next(groups) then
		groups = Presets.Biome[region] and { region }
	end
	return groups
end

function MapDataPreset:ShowRiverStart()
	DbgClear()
	for i, pt in ipairs(self.FlowStart) do
		local pt0 = ValidateZ(CurrentMap, pt)
		local pt1 = pt0:AddZ(200*guim)
		DbgAddSegment(pt0, pt1)
		DbgAddCircle(pt0, 2*guim)
		DbgAddText(i, pt1:AddZ(2*guim), nil, nil, black)
	end
	ViewPos(ValidateZ(CurrentMap, AveragePoint(self.FlowStart)):AddZ(100*guim), 500*guim)
end

function Biome:GetCompareId()
	return next(self.CompareParam)
end

function Biome:GetProperties()
	local compare_id = self:GetCompareId()
	if not compare_id then
		return self.properties
	end
	local props = table.icopy(self.properties)
	ForEachPreset("Biome", function(preset)
		if self.id ~= preset.id and self.group == preset.group then
			local id = preset.id .. "_Compare"
			props[#props + 1] = { category = "Matching", id = id,  name = preset.id, editor = "grid", default = false, dont_save = true, read_only = true, no_validate = true, dont_normalize = true, frame = 1 } 
			local getter = function()
				local compare = preset["Get" .. compare_id .. "Curve"]
				return compare and compare(preset)
			end
			rawset(self, "Get" .. id, getter)
		end
	end)
	return props
end

function Biome:GetFilteredPrefabs()
	local types = table.map(self.PrefabTypeWeights or empty_table, "PrefabType")
	types = table.invert(types)
	
	local result = {}
	for i,prefab in ipairs(PrefabMarkers) do
		if types[prefab.type] then
			table.insert(result, prefab.name)
		end
	end
	return result
end

function Biome:GetTypeMixingGrid(result, ptype_to_idx, noise_cache, rand_seed)
	local preset = NoisePresets[self.TypeMixingPreset]
	local weights = self.PrefabTypeWeights or empty_table
	if not preset or #weights < 2 then
		return false
	end
	noise_cache = noise_cache or {}
	local noise = noise_cache.noise
	if not noise then
		noise = GridDest(result)
		rand_seed = rand_seed and BraidRandom(rand_seed) or 0
		preset:GetNoise(rand_seed, noise)
		noise_cache.noise = noise
	end
	local weights_sum = 0
	for i=1,#weights do
		weights_sum = weights_sum + weights[i].Weight
	end
	local marks = 0
	local levels = noise_cache.levels
	if not levels then
		levels = GridLevels(noise)
		noise_cache.levels = levels
	end
	local histogram = noise_cache.histogram
	if not histogram then
		histogram = {}
		for level, count in sorted_pairs(levels) do
			histogram[#histogram + 1] = {count, level}
		end
		noise_cache.histogram = histogram
	end
	local w, h = noise:size()
	local total_area = w * h
	local mask = GridDest(noise)
	local prev_level = -1
	local function Mark(level)
		marks = marks + 1
		local idx = not ptype_to_idx and marks or ptype_to_idx[weights[marks].PrefabType] or 0
		GridMask(noise, mask, prev_level + 1, level)
		prev_level = level
		GridPaint(result, mask, idx)
	end
	
	local idx, area, weight = 1, 0, 0
	for i=1,#weights-1 do
		weight = weight + weights[i].Weight
		local target_area = MulDivRound(total_area, weight, weights_sum)
		while idx <= #histogram do
			local entry = histogram[idx]
			area = area + entry[1]
			idx = idx + 1
			if area >= target_area then
				Mark(entry[2])
				break
			end
		end
	end
	Mark(max_int)
	return noise_cache
end

function Biome:__paste(...)
	local res = Preset.__paste(self, ...)
	res.grid_value = nil
	return res
end

if Libs.DevToolsPublic then
	function Biome:PostLoad()
		self:AssignGridValue()
	end

	function Biome:AssignGridValue(forced)
		if forced then
			self.grid_value = nil
		elseif self.grid_value > 0 then
			return
		end
		local value = 0
		ForEachPreset("Biome", function(p)
			value = Max(value, p.grid_value)
		end)
		if value < max_value then
			self.grid_value = value + 1
			UpdateGridValueToBiomePresetsCache()
			return
		end
		local map = BiomeValueToPreset()
		for i = 1, max_value do
			if not map[i] then
				self.grid_value = i
				UpdateGridValueToBiomePresetsCache()
				return
			end
		end
		assert(false, "No more biome grid values available!")
		self.grid_value = -1
		UpdateGridValueToBiomePresetsCache()
	end
	
	if FirstLoad then
		GridValueToBiomePresets = {}
	end
	
	function UpdateGridValueToBiomePresetsCache()
		local cache = GridValueToBiomePresets
		table.clear(cache)
		ForEachPreset("Biome", function(preset)
			cache[preset.grid_value] = table.create_add(cache[preset.grid_value], preset.id)
		end)
	end
	
	function OnMsg.DataChanged(classes)
		if not classes or classes.Biome then
			UpdateGridValueToBiomePresetsCache()
		end
	end
	
	function Biome:GetCollisionPreset()
		local biomes_with_value = GridValueToBiomePresets[self.grid_value]
		if #biomes_with_value > 1 then
			return biomes_with_value[1] ~= self.id and biomes_with_value[1] or biomes_with_value[2]
		end
	end
	
	function Biome:GetError()
		local collision = self:GetCollisionPreset()
		if collision then
			return print_format("Biome value collision with", collision.group, "-", collision.id)
		end
	end
	
	function Biome:FixCollision()
		if self:GetCollisionPreset() then
			self:AssignGridValue(true)
		end
	end
end -- Libs.DevToolsPublic


----- BiomePrefabTypeWeight

DefineClass.BiomePrefabTypeWeight = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "PrefabType", name = "Type",   editor = "preset_id", default = "",  preset_class = "PrefabType" },
		{ id = "Weight",     name = "Weight", editor = "number",    default = 100, min = 0, max = 100, slider = true },
	},
	EditorView = Untranslated("<PrefabType> (weight: <Weight>)"),
}

function BiomeValueToPreset()
	local map = {}
	ForEachPreset("Biome", function(preset, group, map)
		local value = preset.grid_value
		if value <= 0 then
			--
		elseif map[value] then
			print("Biome value", value, "collision", map[value].id, "/", preset.group, "-", preset.id)
		else
			map[value] = preset
		end
	end, map)
	return map
end

-- takes a biome grid, with biomes between 0-4k, but limited to a single group, and remaps the grid values to 0-255, also returns maps from biome to index, index to biome, and a palette (index to color)
-- for a partial update, pass color_grid and bxgrid as parameters - it creates a new patch of the biome_grid in a tmp_grid of bxgrid size and copies it into the existing color_grid
function RemapBiome(biome_grid, biome_groups, color_grid, bxgrid)
	local biome_to_index = {}
	local index_to_biome = {}
	local index_to_color = {}
	for _, group in ipairs(biome_groups) do
		ForEachPresetInGroup("Biome", group, function(preset)
			if not biome_to_index[preset.grid_value] then
				local idx = #index_to_biome + 1
				biome_to_index[preset.grid_value] = idx
				index_to_biome[idx] = preset.grid_value
				index_to_color[idx] = preset.palette_color
			end
		end)
	end
	
	assert(#index_to_color <= 256)
	
	if color_grid and bxgrid then
		local tmp_grid = NewComputeGrid(bxgrid:sizex(), bxgrid:sizey(), "U", 16)
		tmp_grid:copyrect(biome_grid, bxgrid, point20)
		GridReplace(tmp_grid, biome_to_index)
		color_grid:copyrect(tmp_grid, bxgrid - bxgrid:min(), bxgrid:min())
	else
		local width, height = biome_grid:size()
		color_grid = NewComputeGrid(width, height, "U", 16)
		color_grid:copy(biome_grid)
		GridReplace(color_grid, biome_to_index)
	end
	
	return color_grid, index_to_color, biome_to_index, index_to_biome
end

function RemapPrefabGrid(prefab_grid)
	local prefab_to_idx = {}
	local palette = {}
	local ptype_list = PrefabTypeIdxToId
	local level_map = GridLevels(prefab_grid)
	local ptype_to_preset = PrefabTypeToPreset
	local prefab_type_count = 0
	local color_overflow = false
	for ptype_idx in pairs(level_map) do
		local ptype = ptype_list[ptype_idx]
		local preset = ptype_to_preset[ptype]
		local color = preset and preset.OverlayColor or RandColor(xxhash(ptype))
		if prefab_type_count == 256 then
			color_overflow = true
			prefab_type_count = 0
		end
		prefab_to_idx[ptype_idx] = prefab_type_count
		palette[prefab_type_count] = color
		prefab_type_count = prefab_type_count + 1
	end
	assert(not color_overflow, "There are more than 256 prefab types in this map, some overlay colors will mismatch!")
	local color_grid = GridDest(prefab_grid)
	GridReplace(prefab_grid, color_grid, prefab_to_idx)
	return color_grid, palette
end

function Biome:GetPreviewSize()
	return GetDeveloperOption("PreviewSize", nil, self.class, 512)
end
function Biome:SetPreviewSize(value)
	return SetDeveloperOption("PreviewSize", value, nil, self.class)
end