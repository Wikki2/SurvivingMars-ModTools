local developer = Platform.developer and Platform.desktop

local type_tile = const.TypeTileSize
local work_ratio = const.PrefabWorkRatio
local work_step = work_ratio * type_tile
local height_scale = const.TerrainHeightScale
local max_map_size = const.PrefabMaxMapSize
local grid_packing = const.PrefabGridPacking or 16
local grid_scale = 1
local raster_cache_memory= const.PrefabRasterCacheMemory
local max_play_tan = MulDivRound(4096, sincos(const.PrefabMaxPlayAngle))
local min_play_radius = const.PrefabMinPlayRadius
local unit_weight = 4096
local rm_dprint = CreatePrint{"RM", format = print_format, output = DebugPrint }
local rm_print = developer and CreatePrint{"RM", format = print_format, color = yellow} or rm_dprint
local unpack = table.unpack
local ZONE_BASE = 1
local ZONE_BORD = 2
local ZONE_PLAY = 3
local ZONE_FILL = 4
local ZONE_SLOPE = 5
local ZONE_ANOMALY = 6
local ZONE_DECOR = 7
local ZONE_UNFILL = 8

local zone_info = {}
do
	local zone_defs = {
		{ id = ZONE_BASE,    name = "Base",         rem_obj = true, height_op = '+', place = 10, decor_obstruct = nil,  clamp_distortion = nil },
		{ id = ZONE_BORD,    name = "Border",       rem_obj = nil,  height_op = '+', place = 70, decor_obstruct = true, clamp_distortion = true },
		{ id = ZONE_PLAY,    name = "Playable",     rem_obj = true, height_op = '=', place = 30, decor_obstruct = nil,  clamp_distortion = nil },
		{ id = ZONE_FILL,    name = "Fill",       	rem_obj = nil,  height_op = '+', place = 40, decor_obstruct = nil,  clamp_distortion = nil },
		{ id = ZONE_SLOPE,   name = "Slope",        rem_obj = true, height_op = '+', place = 42, decor_obstruct = true, clamp_distortion = true },
		{ id = ZONE_ANOMALY, name = "Anomaly",      rem_obj = nil,  height_op = nil, place = 60, decor_obstruct = nil,  clamp_distortion = nil },
		{ id = ZONE_DECOR,   name = "Decor",        rem_obj = true, height_op = '+', place = 50, decor_obstruct = nil,  clamp_distortion = nil },
		{ id = ZONE_UNFILL,  name = "Unfilled",     rem_obj = true, height_op = '+', place = 20, decor_obstruct = nil,  clamp_distortion = nil },
	}
	for _, def in ipairs(zone_defs) do
		zone_info[def.id] = def
	end
end

function ZoneAllowsRemoval(zone)
	return zone_info[zone].rem_obj
end

local ToBBox = ToBBox
local MulDivRound = MulDivRound
local Clamp = Clamp
local empty_table = empty_table
local gofPermanent = const.gofPermanent
local IsValidZ = CObject.IsValidZ
local IsValid = IsValid
local IsOutsider = IsOutsider
local IsValidPos = CObject.IsValidPos
local GetVisualPosXYZ = CObject.GetVisualPosXYZ
local GetClassFlags = CObject.GetClassFlags
local SetGameFlags = CObject.SetGameFlags
local SetOpacity = CObject.SetOpacity
local SetPos = CObject.SetPos
local g_Classes = g_Classes
local GridGetMark = GridGetMark
local ClearCachedZ = CObject.ClearCachedZ
local default_offset = Object.GroundOffset
local SetInvalidZ = CObject.SetInvalidZ
local GetCollectionIndex = CObject.GetCollectionIndex
local GetFadeDistances = CObject.GetFadeDistances
local SetCustomFadeDistance = CObject.SetCustomFadeDistance
local bits_height = 16
local bits_type = 8

RandomMapVersion = '2'

DepositLayers = {
	{ id = "surf", name = "Surface",     filter = SurfaceDeposits,    align = false, class = "SurfaceDepositMarker" },
	{ id = "subs", name = "Sub-surface", filter = SubSurfaceDeposits, align = true,  class = "SubsurfaceDepositMarker" },
	{ id = "terr", name = "Terrain",     filter = TerrainDeposits,    align = true,  class = "TerrainDepositMarker" },
}
for i=1,#DepositLayers do
	local info = DepositLayers[i]
	DepositLayers[info.id] = info
end

local function GetDisasterItems(disaster)
	return function()
		return PresetsCombo("MapSettings", disaster, "")
	end
end

local def_cas = range(512*guim, 1024*guim)

local dbg_draw_buttons3
if Platform.editor then
	dbg_draw_buttons3 = {
		{ "Clusters", "PrefabDbgDrawResourceClusters" },
	}
end

local function PrefabFilterTagsCombo()
	return ListToCombo(PrefabFilterTags, "", "")
end

if not Libs.MapGen then

table.iappend(RandomMapDebug.properties, {
	{ category = "Draw",          id = "DbgDraw3",            name = "Draw",               editor = "buttons",         default = "",           dont_save = true, buttons = dbg_draw_buttons3,  },
	{ category = "Results",       id = "PlayRatioResult",     name = "Play Ratio Res (%)", editor = "number",          default = 0,            read_only = true, help = "Resulting percentage playing / total surface generated surface."},
	{ category = "Statistics",    id = "AnomalyStats",        name = "Anomaly Stats",      editor = "text", lines = 3, default = "",           read_only = true, max = 20, font_name = "Consolas", font_size = 8 },
	{ category = "Grids",         id = "HeightMapResult",     name = "Height Map",         editor = "grid",            default = false,        read_only = true, min = 64, max = 512},
})

RandomMapDebug.ClusterStats = false
RandomMapDebug.DepositStats = false

end

local function PrefabStyleSelectionCombo()
	return {
		{ value = "",         text = "Fixed", },
		{ value = "generate", text = "Generatated", },
		{ value = "random",   text = "Random", },
	}
end

local function PrefabStylesCombo()
	return ListToCombo(PrefabStyles, "", T(3609, "Any"))
end

DefineClass.MapPrefabEntry = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "Texture", name = "Texture",         editor = "dropdownlist", default = "", items = GetTerrainNamesCombo },
		{ id = "Select",  name = "Style Selection", editor = "dropdownlist", default = "", items = PrefabStyleSelectionCombo, },
		{ id = "Type",   name = "Prefab Type",    editor = "dropdownlist", default = "", items = PrefabStylesCombo, no_edit = function(self) return self.Select ~= "" end },
		{ id = "Border",  name = "Border Zone",     editor = "bool",         default = false, },
	},
	PropEditorCopy = true,
}

function MapPrefabEntry:GetDisplayText()
	if self.Texture == "" then
		return "<invalid texture>"
	end
	local selection = table.find_value(PrefabStyleSelectionCombo(), "value", self.Select)
	if not selection then
		return "<invalid selection>"
	end
	local style = table.find_value(PrefabStylesCombo(), "value", self.Type)
	if not style then
		return "<invalid style>"
	end
	local texts = {self.Texture, '-', selection.text}
	if self.Select == "" then
		texts[#texts + 1] = _InternalTranslate(style.text)
	end
	if self.Border then
		texts[#texts + 1] = '-'
		texts[#texts + 1] = "Border Zone"
	end
	return table.concat(texts, " ")
end

local max_map_height = terrain.GetMaxHeight()
local type_tile = terrain.TypeTileSize()
local work_ratio = const.PrefabWorkRatio
local work_step = work_ratio * type_tile

local def_gs = 512*guim
local def_pm = range(300*guim, 1000*guim)
local def_maxh = max_map_height - 10*guim
local def_minh = 10*guim
local def_th1 = range(80*guim, 100*guim)
local def_th2 = range(120*guim, 150*guim)
local gw_def = 100

local max_border = 256*guim

local function CreateRandHelpers(state)
	local rand = function(min, max)
		return state:GetStableMars(min, max)
	end
	local rrand = function(value)
		return state:GetStableMars(value.from, value.to)
	end
	local trand = function(tbl, weight)
		tbl = tbl or empty_table
		local res, idx
		if weight then
			return table.weighted_rand(tbl, weight, state:Get(), true)
		else
			local idx = state:GetStableMars(#tbl) + 1
			return tbl[idx], idx
		end
	end
	local crand = function(chance)
		return state:Get(100) < chance
	end
	local grand = function(grid, params)
		params = params or empty_table
		local mask = params.mask
		local count = params.count or 1
		local spacing = params.spacing or 0
		local min = params.min or 0
		local max = params.max or max_int
		local weighted = params.weighted or false
		local find_all = params.mode == "find_all"
		local dont_apply = params.mode == "dont_apply"
		local grid_buff = grid
		if dont_apply or count > 1 and find_all then
			grid_buff = grid:clone()
		end
		local pos_list, is_pt
		if count == 1 and min == 0 and max == max_int and spacing == 0 and not mask then
			is_pt = true
			pos_list = GridStableRandomPosSimple(grid_buff, state:Get(), weighted)
			--pos_list = point(GridRandom(grid_buff, state:Get(), weighted, true)) -- TODO: WHY it hangs up !?!
		else
			pos_list = GridStableRandomPos(grid_buff, state:Get(), count, spacing, min, max, weighted, mask)
		end
		local remaining = find_all and spacing > 0 and (count - (is_pt and 1 or #pos_list)) or 0
		if not pos_list then
			if remaining > 0 then
				rm_print("No random positions found. Calculated grid weight is 0. Failed to find any of", remaining, params.resource)
			else
				-- rm_print("No random positions found. Calculated weight is 0. OK.")
			end
		elseif remaining > 0 then
			rm_print("Removing spacing criteria to find place for", remaining, "out of", count, params.resource)
			local new_pos_list = GridStableRandomPos(grid_buff, state:Get(), remaining, 0, min, max, weighted, mask) or empty_table
			if #new_pos_list > 0 then
				is_pt = false
				pos_list = pos_list or {}
				table.iappend(pos_list, new_pos_list)
			end
			remaining = (count - (is_pt and 1 or #pos_list)) or remaining
			rm_print("Could not find place for", remaining, "out of", count, params.resource)
		end

		if grid_buff ~= grid then
			grid_buff:free()
		end
		
		-- make sure the final random state is the same in case of failure
		for i=(is_pt and 1 or #pos_list), count - 1 do
			-- NOTE: GridStableRandomPos/GridStableRandomPosSimple are requesting 2 rands
			rand() rand() -- 2 rands for each grid rand (XY)
		end
		
		if not pos_list then
			return
		elseif params.count then
			return is_pt and {pos_list} or pos_list
		else
			if is_pt then
				return pos_list
			else
				return unpack(pos_list)
			end
		end
	end
	return rand, rrand, trand, crand, grand
end

local function BlankMapsCombo()
	local maps = {}
	for map, data in pairs(MapData) do
		if data.IsRandomMap then
			maps[#maps + 1] = map
		end
	end
	table.sort(maps)
	table.insert(maps, 1, "")
	return maps
end

DefineClass.RandomMapGenerator = {
	__parents = { "InitDone" },
	properties = {
		{ category = "Generate", id = "Seed",               name = "Seed",                    editor = "number",       default = 0,      buttons = {{"Generate", "ActionGenerate"}, {"Update", "ActionUpdate"}, {"Rand", "ActionRandSeed"}}, help = "Seed used for generation" },
		{ category = "Generate", id = "Weight",             name = "Weight",                  editor = "number",       default = 100,    min = 1, help = "Used by the preset mixer when choosing presets from each group" },
		{ category = "Generate", id = "Dlc",                name = "Required Dlc",            editor = "dropdownlist", default = "",     items = DlcCombo()},
		{ category = "Generate", id = "PrefabVersion",      name = "Prefab Version",          editor = "number",       default = 0,      help = "Used to filter the used prefabs" },
		{ category = "Generate", id = "PlayRatioTarget",    name = "Play Ratio Target",       editor = "number",       default = 10,     min = 0, max = 100, slider = true, help = "Percentage of playing surface from the total generated surface." },
		{ category = "Generate", id = "PlayDist",           name = "Approx Play Dist (m)",    editor = "range",        default = def_pm, min = 0, max = 2048*guim, scale = guim, slider = true, help = "Defines the desirable min and max distance between playable prefabs, if possible" },
		{ category = "Generate", id = "DistErrCompens",     name = "Dist Err Compensate (%)", editor = "number",       default = 15,     min = 0, max = 30, slider = true, help = "Compensate distance errors by adding tolerance to avoid prefab colisions" },
		{ category = "Generate", id = "RepeatReductPlay",   name = "Repeat Reduct Play (%)",  editor = "number",       default = 70,     min = 0, max = 100, slider = true, help = "Reduce the chance of having multiple equal playable prefabs." },
		{ category = "Generate", id = "RepeatReductOther",  name = "Repeat Reduct Other (%)", editor = "number",       default = 30,     min = 0, max = 100, slider = true, help = "Reduce the chance of having multiple equal non-playable prefabs." },
		{ category = "Generate", id = "GroupSimilarDist",   name = "Group Similar Dist (m)",  editor = "number",       default = def_gs, min = 0, max = 2048*guim, scale = guim, slider = true, granularity = work_step, help = "Defines a prefab radius where the chance of placing similar prefabs is higher. The chance is decreasing with the distance." },
		{ category = "Generate", id = "GroupSimilarWeight", name = "Group Similar Weight",    editor = "number",       default = gw_def, min = 0, max = 1000, slider = true, help = "Defines the grouping chance for similar prefabs." },
		{ category = "Generate", id = "DecorationPasses",   name = "Decoration Passes",       editor = "number",       default = 2,      min = 0, max = 5, slider = true, help = "Number of passes to place decors." },
		{ category = "Generate", id = "DecorationRatio",    name = "Decoration Ratio (%)",    editor = "number",       default = 70,     min = 0, max = 100, slider = true, help = "Chance for a decoration marker to apply a decor." },
		{ category = "Generate", id = "Id",					name = "RMG Preset Id",			  editor = "text",		   default = "",	 read_only = true, },
		
		{ category = "Map", id = "BlankMap",         name = "Blank Map",               editor = "dropdownlist", default = "",          items = BlankMapsCombo, help = "Blank map where the random map will be created", },
		{ category = "Map", id = "MapSize",          name = "Map Size",                editor = "number",       default = 0,           read_only = true, dont_save = true },
		{ category = "Map", id = "Horizont",         name = "Horizont",                editor = "bool",         default = false,       help = "Is the horizont visible or should be hidden"  },
		{ category = "Map", id = "SlopeExcessDist",  name = "Slope Excess Dist (m)",   editor = "number",       default = 1*work_step, min = 0, max = 256*guim, scale = guim, granularity = work_step, slider = true, help = "Defines a border for the playable zone when placed next to a slope zone, where no playable prefabs would be placed." },
		{ category = "Map", id = "EdgeMaxEmptyDist", name = "Max Empty Edge Dist (m)", editor = "number",       default = 64*guim,     min = 0, max = 128*guim, slider = true, scale = guim, granularity = work_step, help = "Maximum empty distance allowed at the map edges if no horizont should be visible." },
		{ category = "Map", id = "BordMaxGenSpill",  name = "Bord Max Gen Spill (m)",  editor = "number",       default = 256*guim,    min = 0, max = 1024*guim, slider = true, scale = guim, granularity = work_step, help = "Maximum spill of the border mountains over the generation area." },
		{ category = "Map", id = "MaxMapHeight",     name = "Max Map Height (m)",      editor = "number",       default = def_maxh,    min = 0, max = max_map_height, slider = true, scale = guim, help = "Maximum allowed height" },
		{ category = "Map", id = "MinMapHeight",     name = "Min Map Height (m)",      editor = "number",       default = def_minh,    min = 0, max = max_map_height, slider = true, scale = guim, help = "Minimum allowed height"  },
		{ category = "Map", id = "SteepSlope",       name = "Steep Slope",             editor = "number",      	default = 0, slider = true, min = 0, max = 90 * 60, scale = "deg", help = "Slope threshold to start deleting objects marked to be removed on steep slopes" },	

		{ category = "Types", id = "Type1",			name = "Prefab Type Black",	editor = "dropdownlist",	default = "",	items = function() return ListToCombo(PrefabTypes, "") end, help = "Type of the prefabs to use in the black mixing zone" },
		{ category = "Types", id = "TypeWeight1",	name = "Type Black Weight",	editor = "number",			default = 50,	min = 1, max = 100, slider = true, help = "Controls the type mixing" },
		{ category = "Types", id = "Type2",			name = "Prefab Type White",	editor = "dropdownlist",	default = "",	items = function() return ListToCombo(PrefabTypes, "") end, help = "Type of the prefabs to use in the white mixing zone" },
		{ category = "Types", id = "TypeWeight2",	name = "Type White Weight",	editor = "number",			default = 50,	min = 1, max = 100, slider = true, help = "Controls the type mixing" },

		{ category = "Terraces", id = "Terracing",        name = "Terracing",             editor = "bool",   default = false,         object_update = true, help = "Enables blank map terracing. Disables existing height field!", },
		{ category = "Terraces", id = "Terrace1Chance",   name = "Terrace 1 Chance (%)",  editor = "number", default = 100,           min = 0, max = 100, slider = true, object_update = true },
		{ category = "Terraces", id = "Terrace1Height",   name = "Terrace 1 Height (m)",  editor = "range",  default = def_th1,       min = 10*guim, max = 256*guim, scale = guim },
		{ category = "Terraces", id = "Terrace1Ratio",    name = "Terrace 1 Ratio (%)",   editor = "range",  default = range(45, 55), min = 0, max = 100, object_update = true, help = "Defines the higher and the lower part of the terrace"  },
		{ category = "Terraces", id = "Terrace2Chance",   name = "Terrace 2 Chance (%)",  editor = "number", default = 0,             min = 0, max = 100, slider = true, object_update = true, },
		{ category = "Terraces", id = "Terrace2Height",   name = "Terrace 2 Height (m)",  editor = "range",  default = def_th2,       min = 10*guim, max = 256*guim, scale = guim },
		{ category = "Terraces", id = "Terrace2Ratio",    name = "Terrace 2 Ratio (%)",   editor = "range",  default = range(60, 80), min = 0, max = 100, object_update = true, help = "Defines the higher and the lower part of the terrace"  },
		{ category = "Terraces", id = "TerraceSharpness", name = "Terrace Sharpness",     editor = "number", default = 2,             min = 1, max = 3, slider = true, object_update = true, help = "Makes the terrace slopes sharper." },
		{ category = "Terraces", id = "TerraceShowBuild", name = "Show Buildable",        editor = "bool",   default = false,         object_update = true, dont_save = true },
		
		{ category = "Terrains", id = "TextureSetup",  name = "Texture Setup", editor = "text", lines = 3, default = "", max = 20, buttons = {{"Edit", "ActionEditMapPrefab"}}, font_name = "Consolas", font_size = 8, help = "Manual texture selection for prefab maps", dont_save = true },
		{ category = "Terrains", id = "TTypeSetup",                            editor = "prop_table", default = false, no_edit = true },
		{ category = "Terrains", id = "TTypeGen",      name = "Generate",      editor = "dropdownlist",    default = "", items = GetTerrainNamesCombo, help = "Defines the default generation space if the texture setup is missing. Any if not specified." },
		{ category = "Terrains", id = "TTypeBord",     name = "Border",        editor = "dropdownlist",    default = "Prefab_Violet", items = GetTerrainNamesCombo, help = "Defines the default border space if the texture setup is missing" },
		
		{ category = "Zones", id = "ZonePlayable",  name = "Playable",     editor = "set",    default = set(), items = PresetsCombo("PrefabPOI"), help = "Prefab types for the playable zone: Flat terrain / Generation area / Operator '='" },
		{ category = "Zones", id = "ZoneBase",      name = "Base",         editor = "set",    default = set(), items = PresetsCombo("PrefabPOI"), help = "Prefab types used as a base around playable prefabs: Flat terrain / Generation area / Operator '='" },
		{ category = "Zones", id = "ZoneFiller",    name = "Filler white", editor = "set",    default = set(), items = PresetsCombo("PrefabPOI"), help = "Prefab types (white mask) for the zone between playable zones: Masked area / Operator '+'" },
		{ category = "Zones", id = "ZoneFillerAlt", name = "Filler black", editor = "set",    default = set(), items = PresetsCombo("PrefabPOI"), help = "Prefab types (black mask) for the zone between playable zones: Unmasked area / Operator '+'" },
		{ category = "Zones", id = "ZoneBorder",    name = "Border",       editor = "set",    default = set(), items = PresetsCombo("PrefabPOI"), help = "Prefab types for the border zone: Border area / Operator '+'" },
		{ category = "Zones", id = "ZoneSlope",     name = "Slope white",  editor = "set",    default = set(), items = PresetsCombo("PrefabPOI"), help = "Prefab types (white mask) used at terrains with denivelation: Sloping terrain / Operator '+'." },
		{ category = "Zones", id = "ZoneSlopeAlt",  name = "Slope black",  editor = "set",    default = set(), items = PresetsCombo("PrefabPOI"), help = "Prefab types (black mask) used at terrains with denivelation: Sloping terrain / Operator '+'." },
		{ category = "Zones", id = "ZoneUnfill",    name = "Unfilled",     editor = "set",    default = set(), items = PresetsCombo("PrefabPOI"), help = "Prefab types used for the remaining unfilled space: Operator '+'" },
		{ category = "Zones", id = "ZoneMasking",   name = "Zone Masking", editor = "number", default = 100,   min = 0, max = 100, slider = true, help = "Separate certain zones into two subzones based on pattern" },
		
		{ category = "Recovery", id = "GenerationHash",     name = "Generation Hash", editor = "number", default = false, read_only = true },
		{ category = "Recovery", id = "LuaRevision",        name = "Lua Revision",    editor = "number", default = false, read_only = true },
		{ category = "Recovery", id = "AssetsRevision",     name = "Assets Revision", editor = "number", default = false, read_only = true },

		{ category = "Cold", id = "ColdAreaChance",   name = "Cold Area Chance (%)",    editor = "number",       default = 30,          min = 0, max = 100, slider = true },
		{ category = "Cold", id = "ColdAreaCount",    name = "Cold Area Max Count",     editor = "number",       default = 2,           min = 0, max = 4, slider = true,  },
		{ category = "Cold", id = "ColdAreaSize",     name = "Cold Area Size (m)",      editor = "range",        default = def_cas,     min = 64*guim, max = 2048*guim, slider = true, scale = guim  },
		{ category = "Cold", id = "ColdAreaMargin",   name = "Cold Area Margin (m)",    editor = "number",       default = 64*guim,     min = 0, max = 1024*guim, slider = true, scale = guim, help = "Min distance between the cold zone centre and the play zone border." },
		{ category = "Cold", id = "ColdFeatureType",  name = "Cold Feature Type",       editor = "combo",        default = "Cold Area", items = PresetsCombo("PrefabFeaturePreset"), help = "Feature to place in the area." },
		{ category = "Cold", id = "ColdFeatureRadius",name = "Cold Feature Radius (%)", editor = "number",       default = 50,          min = 0, max = 100, slider = true, help = "Percentage from the cold area radius." },
	
		{ category = "Anomalies", id = "AnomalySpacing" ,            name = "Anomaly Spacing (m)",        editor = "number", default = 200*guim,      min = 32*guim, max = 256*guim, scale = guim, granularity = work_step, slider = true, help = "Defines the minimum distance between two anomalies" },
		{ category = "Anomalies", id = "AnomalyRepulseSubs",         name = "Anomaly Repulse Subs (m)",   editor = "number", default = 32*guim,       min = 32*guim, max = 128*guim, scale = guim, granularity = work_step, slider = true,  help = "Defines the minimum distance between an anomaly and anything placed in the subsurface layer" },
		{ category = "Anomalies", id = "AnomalyRepulseAll",          name = "Anomaly Repulse Other (m)",  editor = "number", default = 32*guim,       min = 32*guim, max = 128*guim, scale = guim, granularity = work_step, slider = true,  help = "Defines the minimum distance between an anomaly and anything placed in surface/terrain layer" },
		{ category = "Anomalies", id = "AnomEventCount",             name = "Event Anomalies",            editor = "range",  default = range(3, 7),   min = 0, max = 100, help = "Event anomalies count." },
		{ category = "Anomalies", id = "AnomTechUnlockCount",        name = "Unlock Tech Count",          editor = "range",  default = range(17, 20), min = 0, max = 100, help = "Unlock tech anomalies count." },
		{ category = "Anomalies", id = "AnomFreeTechCount",          name = "Free Tech Anomalies",        editor = "range",  default = range(3, 7),   min = 0, max = 100, help = "Free tech anomalies count." },
		{ category = "Anomalies", id = "AnomBreakthroughCount",      name = "Breakthrough Anomalies",     editor = "number", default = const.BreakThroughTechsPerGame, min = 0, max = 13, help = "Breakthrough anomalies count." },
		{ category = "Anomalies", id = "DeepAnomBreakthroughChance", name = "Deep Breakthrough Anom (%)", editor = "number", default = 50,            min = 0, max = 100, slider = true, help = "Chance for a Breakthrough Anomaly to be spawned deep" },
		{ category = "Anomalies", id = "DeepAnomEventChance",        name = "Deep Event Anom (%)",        editor = "number", default = 50,            min = 0, max = 100, slider = true, help = "Chance for an Event Anomaly to be spawned deep" },
		{ category = "Anomalies", id = "DeepAnomTechUnlockChance",   name = "Deep Tech Unlock Anom (%)",  editor = "number", default = 50,            min = 0, max = 100, slider = true, help = "Chance for an Unlock Tech Anomaly to be spawned deep" },
		{ category = "Anomalies", id = "DeepAnomFreeTechChance",     name = "Deep Free Tech Anom (%)",    editor = "number", default = 50,            min = 0, max = 100, slider = true, help = "Chance for a Free Tech Anomaly to be spawned deep" },
		{ category = "Anomalies", id = "BonusCountBreakthrough",     no_edit = true,                      editor = "range",  default = range(0, 0) },
		{ category = "Anomalies", id = "BonusCountEvent",            no_edit = true,                      editor = "range",  default = range(0, 0) },
		{ category = "Anomalies", id = "BonusCountFreeTech",         no_edit = true,                      editor = "range",  default = range(0, 0) },
		
		{ category = "Effect Deposit", id = "BeautyEffectMaxCount", name = "Beauty Effect Deposit Max Count", editor = "number", default = 6, min = 0, max = 8, slider = true, help = "Maximum number of Beauty Effect deposits." },
		{ category = "Effect Deposit", id = "ResearchEffectCount",  name = "Research Effect Deposit Count",   editor = "number", default = 5, min = 0, max = 9, slider = true, help = "Number of Research Effect deposits." },
		{ category = "Effect Deposit", id = "EffectDepSpacing",    name = "Effect Deposit Spacing (m)",       editor = "number", default = 200*guim, min = 32*guim, max = 256*guim, scale = guim, granularity = work_step, slider = true, help = "Defines the minimum distance between two anomalies" },
		{ category = "Effect Deposit", id = "EffectDepRepulse",    name = "Effect Deposit Repulse (m)",       editor = "number", default = 32*guim,  min = 32*guim, max = 128*guim, scale = guim, granularity = work_step, slider = true,  help = "Defines the minimum distance between an anomaly and anything placed in the subsurface layer" },
		{ category = "Effect Deposit", id = "EffectDepRepulseAll", name = "Effect Deposit Repulse Other (m)", editor = "number", default = 32*guim,  min = 32*guim, max = 128*guim, scale = guim, granularity = work_step, slider = true,  help = "Defines the minimum distance between an anomaly and anything placed in surface/terrain layer" },
	
		{ category = "Resources", id = "DepBorderSurf",    name = "Surf Dep Border (m)",     editor = "number", default = 6*work_step,   min = 0, max = max_border, scale = guim, granularity = work_step, slider = true, help = "Defines the surface deposit/anomaly margin from the playable zone border." },
		{ category = "Resources", id = "DepBorderSubs",    name = "Subs Dep Border (m)",     editor = "number", default = 6*work_step,   min = 0, max = max_border, scale = guim, granularity = work_step, slider = true, help = "Defines the subsurface deposit/anomaly margin from the playable zone border." },
		{ category = "Resources", id = "DepBorderTerr",    name = "Terr Dep Border (m)",     editor = "number", default = 6*work_step,   min = 0, max = max_border, scale = guim, granularity = work_step, slider = true, help = "Defines the terrain deposit/anomaly margin from the playable zone border." },
		{ category = "Resources", id = "DepBorderAnomaly", name = "Anomaly Dep Border (m)",  editor = "number", default = max_border,    min = 0, max = max_border, scale = guim, granularity = work_step, slider = true, help = "Defines the anomalies deposit margin from the playable zone border." },
		{ category = "Resources", id = "DepBorderEffects", name = "Effects Dep Border (m)",  editor = "number", default = max_border,    min = 0, max = max_border, scale = guim, granularity = work_step, slider = true, help = "Defines the effects deposit margin from the playable zone border." },
		{ category = "Resources", id = "ClusterMargin",    name = "Cluster Margin (m)",      editor = "number", default = 25*work_step,  min = 0, max = 1024*guim, scale = guim, granularity = work_step, slider = true, help = "Min distance between anomaly clusters. Defines a margin between their borders. Not valid for feature related clusters." },
		{ category = "Resources", id = "MaxClustAnomDist", name = "Max Clust Anom Dist (m)", editor = "number", default = 25*work_step,  min = 0, max = 512*guim, scale = guim, granularity = work_step, slider = true, help = "Max distance between anomaliles in a cluster. Defines the maximum cluster diameter." },
		{ category = "Resources", id = "FeaturesRatio",    name = "Features Ratio (%)",      editor = "number", default = 50,            min = 0, max = 100, slider = true, help = "How many of the resources are created by prefab features." },
		{ category = "Resources", id = "SurfPrefabMargin", name = "Surf Prefab Margin (m)",  editor = "number", default = work_step,     min = 0, max = 50*guim, scale = guim, granularity = work_step, slider = true, help = "Defines a safety margin around the surface deposit prefabs." },
		{ category = "Resources", id = "DepositTag",       name = "Deposit Tag",             editor = "combo",  default = "deposit",     items = PrefabFilterTagsCombo },
		{ category = "Resources", id = "SmallTag",         name = "Small Tag",               editor = "combo",  default = "small",       items = PrefabFilterTagsCombo },
		{ category = "Resources", id = "MediumTag",        name = "Medium Tag",              editor = "combo",  default = "mid",         items = PrefabFilterTagsCombo },
		{ category = "Resources", id = "LargeTag",         name = "Large Tag",               editor = "combo",  default = "big",         items = PrefabFilterTagsCombo },
		{ category = "Resources", id = "TerrainZoneMaskSubs",  name = "Subs Terrain Zone Mask",   editor = "dropdownlist", default = "", items = GetTerrainNamesCombo, help = "Masks the deposit zone with the specified terrain type grid values." },
	
		{ category = "Disasters", id = "MapSettings_DustStorm", name = "Dust Storm",  editor = "dropdownlist", default = "", items = GetDisasterItems("MapSettings_DustStorm")},
		{ category = "Disasters", id = "MapSettings_DustDevils",name = "Dust Devils", editor = "dropdownlist", default = "", items = GetDisasterItems("MapSettings_DustDevils")},
		{ category = "Disasters", id = "MapSettings_Meteor",    name = "Meteor",      editor = "dropdownlist", default = "", items = GetDisasterItems("MapSettings_Meteor")},
		{ category = "Disasters", id = "MapSettings_ColdWave",  name = "Cold Wave",   editor = "dropdownlist", default = "", items = GetDisasterItems("MapSettings_ColdWave")},
		
		{ category = "Terrains", id = "TAltitudeStyle", name = "Altitude Style", editor = "bool", default = true, help = "Defines whether to use planet altitude to mix with Dark or Slate" },
		{ category = "Zones",    id = "ZoneDeposit",    name = "Deposits",       editor = "set",  default = set(), items = PresetsCombo("PrefabPOI"), help = "Prefab types used for resource deposits: Flat terrain / Generation area" },
		{ category = "Recovery", id = "MissionParams",  name = "Mission Params", editor = "prop_table",  default = false, read_only = true },
	},
	
	serialize_version = false,
	serialize_string = false,
	timer_stack = 0,
	timers = false,
	current_timer = false,
	rand_state = false,
	debug_info = false,
	debugging = false,
	texture_setup = false,
	recovery_needed = false,
	no_recovery = false,
	init_mysteries = false,
	
	HeightSafeMargin = 32*guim,
	ClampDistortAmp = 50*guim,
	ClampDistortDist = 500*guim,
}

do
	local props = {}
	for i=1,#DepositResources do
		local resource = DepositResources[i]
		local function items()
			return PresetsCombo("ResourcePreset", false, "", function(item)
				return item.resource == resource
			end)
		end
		props[#props + 1] = { category = "Resources", id = "ResEnabled_" .. resource, name = resource .. " Enabled", editor = "bool",         default = function() return true end  }
		props[#props + 1] = { category = "Resources", id = "ResPreset_" .. resource,  name = resource .. " Preset",  editor = "dropdownlist", default = "", items = items, buttons = {{"Edit", "ActionEditResources"}}, }
		props[#props + 1] = { category = "Resources", id = "ResTag_" .. resource,     name = resource .. " Tag",     editor = "combo",        default = resource, items = PrefabFilterTagsCombo }
	end
	table.iappend(RandomMapGenerator.properties, props)
end

--function RandomMapGenerator:Init()
	--self.debug_info = RandomMapDebug:new{gen = self}
--end

local function RandomMapProps(obj)
	local result = {}
	local props = RandomMapGenerator.properties
	for i = 1, #props do
		local prop = props[ i ]
		if not prop.dont_save and prop.editor then
			local id = prop.id
			local value = obj:GetProperty(id)
			if value ~= nil and value ~= obj:GetDefaultPropertyValue(id, prop) then
				result[id] = value
			end
		end
	end
	return result
end

function PrefabEvalPlayableArea(height_map, invalid_mask, tile_size, query_grid, border)
	local flat_zone = GridSlopeMars(height_map, 4096 * height_scale, tile_size)
	GridMask(flat_zone, 0, max_play_tan, 1)
	if invalid_mask then
		GridPaint(flat_zone, invalid_mask, 0)
	end
	border = border and (border + tile_size - 1) / tile_size or 0
	if border > 0 then
		assert(border >= 0 and 2 * border < height_map:size(), "Invalid border size")
		GridFrame(flat_zone, border, 0)
	end
	local flat_zone_width, flat_zone_height = flat_zone:size()
	local play_zone = query_grid and NewComputeGrid(flat_zone_width, flat_zone_height, query_grid == 32 and "F" or "U", query_grid)
	local play_area = 0
	local min_radius = min_play_radius / tile_size
	local min_area = min_radius * min_radius * 22 / 7
	local zones = GridEnumZones(flat_zone, min_area)
	for i=1,#zones do
		local zone = zones[i]
		assert(zone.size >= min_area)
		local level_dist = GridDest(flat_zone)
		GridMask(flat_zone, level_dist, zone.level)
		GridNot(level_dist)
		GridDistanceMars(level_dist, 1, 1)

		local minv, maxv = GridMinMax(level_dist, 1, false)
		if maxv >= min_radius then
			play_area = play_area + zone.size
			if play_zone then
				GridOrSmooth(play_zone, level_dist)
			end
		end
		level_dist:free()
	end
	return play_area, play_zone
end

local function GetPlayableArea(height_map, pass_border, invalid_mask, step)
	step = step or work_step
	return PrefabEvalPlayableArea(height_map, invalid_mask, step, grid_packing, pass_border)
end

function RandomMapGenerator:GetMapSize()
	local data = MapData[self.BlankMap]
	return data and data.Width or 0
end

local function AddPatternProp(cat, id, name, defs)
	defs = defs or false
	name = (name or id) .. " Pattern"
	local action = "ActionEdit" .. id
	local props_id = id .. "Props"
	local obj_id = id .. "Obj"
	local obj_get = "Get" .. obj_id
	local props = {
		{ category = cat, id = id .. "Grid",  name = name, editor = "grid",   default = false, min = 64, max = 128, dont_save = true, buttons = {{"Edit", "ActionEdit" .. id}} },
		{ category = cat, id = obj_id,                     editor = "object", default = false, no_edit = true, dont_save = true },
		{ category = cat, id = props_id,                   editor = "prop_table",  default = defs,  no_edit = true },
	}
	local obj_getter = function(self)
		local obj = self[obj_id] or PerlinNoise:new(table.copy(defs, "deep"))
		self[obj_id] = obj
		obj.OnNoiseChanged = function() DelayedCall(100, ObjModified, self) end
		return obj
	end
	RandomMapGenerator["Get" .. obj_id] = obj_getter
	RandomMapGenerator["Get" .. props_id] = function(self)
		return self[obj_id] and GetModifiedProperties(self[obj_id]) or defs
	end
	RandomMapGenerator["Set" .. props_id] = function(self, new)
		obj_getter(self):SetProperties(new or empty_table)
	end
	if Platform.editor then
		RandomMapGenerator[action] = function(self, obj)
			obj = obj or self
			obj_getter(obj):EditorOpen()
		end
	end
	table.iappend(RandomMapGenerator.properties, props)
end

AddPatternProp("Terraces", "Terrace", false, {
	Octaves = 3,
})
AddPatternProp("Styles", "StyleMixing", "Mixing", {
	Octaves = 5,
})
AddPatternProp("Zones", "ZoneMasking", "Masking", {
	Octave_1 = 64,
	Octave_2 = 128,
	Octave_3 = 256,
	Octave_4 = 512,
	Octave_5 = 1024,
	Octave_6 = 512,
	Octave_7 = 256,
	Octave_8 = 128,
	Octave_9 = 64,
})

function RandomMapGenerator:GetZoneMaskingGrid(size, rand_state)
	size = size or (self:GetMapSize() / work_ratio)
	if size == 0 then
		return
	end
	local masking = self.ZoneMasking or 100
	if masking <= 0 or masking >= 100 then
		return
	end
	rand_state = rand_state or RandState(self:ProcSeed("FindPrefabPos"))
	local noise = self:GetZoneMaskingObj():GetNoise(rand_state:Get(), NewComputeGrid(size, size, "F"))
	GridNormalize(noise, 0, 1024, 1)
	local level = MulDivRound(1024, 100 - masking, 100)
	local thres = GridLevelMars(noise, level, 1024)
	GridMask(noise, thres + 1, max_int, 1024)
	
	return noise, masking
end

local function fix_packing(grid)
	local gtype, gpacking = IsComputeGrid(grid)
	if gtype and gpacking ~= grid_packing then
		grid = GridRepack(grid, grid_packing == 32 and "F" or "U", grid_packing)
	end
	return grid
end

function RandomMapGenerator:GetStyleMixingGrid(size, rand_state)
	size = size or (self:GetMapSize() / work_ratio)
	if size == 0 or self.Type1 == "" or self.Type2 == "" then
		return false
	end
	rand_state = rand_state or RandState(self:ProcSeed("SetupStyles"))
	local noise = self:GetStyleMixingObj():GetNoise(rand_state:Get(), NewComputeGrid(size, size, "F"))
	GridNormalize(noise, 0, 1024, 1)
	local weight1 = self.TypeWeight1
	local weight2 = self.TypeWeight2
	local level = MulDivRound(1024, weight1, weight1 + weight2)
	local thres = GridLevelMars(noise, level, 1024)
	GridMask(noise, thres + 1, max_int, 1024)
	return fix_packing(noise)
end

function RandomMapGenerator:GenTerraceGrid(size, rand_state)
	if size == 0 or not self.Terracing then
		return false
	end
	rand_state = rand_state or RandState(self:ProcSeed("InitPlayZone"))
	local total
	local terraces = {}
	if rand_state:Get(100) < self.Terrace1Chance then
		terraces[#terraces + 1] = {height = self.Terrace1Height, ratio = self.Terrace1Ratio}
	end
	if rand_state:Get(100) < self.Terrace2Chance then
		terraces[#terraces + 1] = {height = self.Terrace2Height, ratio = self.Terrace2Ratio}
	end
	if #terraces == 0 then
		return
	end
	local count = 0
	local max_height = 0
	local sharpness = self.TerraceSharpness
	--local noises = { self:GetTerraceObj():GetNoise(size, rand_state, #terraces) }
	-- NOTE: old perlin() was supporting count=#terraces parameter for how many grids to generate
	local noises = {}
	for i = 1, #terraces do
		noises[i] = self:GetTerraceObj():GetNoise(rand_state:Get(), NewComputeGrid(size, size, "F"))
	end
	for i=1,#noises do
		local ratio = terraces[i].ratio
		local level_min = MulDivRound(1024, ratio.from, 100)
		local level_max = MulDivRound(1024, ratio.to, 100)
		if level_min < level_max then
			local noise = noises[i]
			GridNormalize(noise, 0, 1024, 1)
			local tmin = GridLevelMars(noise, level_min, 1024)
			local tmax = GridLevelMars(noise, level_max, 1024)
			if tmin < tmax then
				GridClamp(noise, tmin, tmax, 1024)
				GridNormalize(noise, -4096, 4096, 1)
				GridSin(noise, 4096, 1)		-- NOTE: this may need GridSinMars
				local height = terraces[i].height
				height = rand_state:GetStableMars(height.from, height.to)
				if sharpness > 1 then
					GridNormalize(noise, 0, 1)		-- NOTE: this may need GridNormalizeMars
					GridPow(noise, sharpness, 1)
					GridMulDivAdd(noise, height, 1, 0)
				else
					GridNormalize(noise, 0, height, 1)
				end
				max_height = Max(max_height, height)
				if not total then
					total = noise
				else
					GridMax(total, noise)
				end
				count = count + 1
			end
		end
	end
	if not total then
		return false
	end
	return total, max_height, count
end

function RandomMapGenerator:GetTextureSetup()
	local items = {}
	for texture, props in sorted_pairs(self:GetTTypeSetup() or empty_table) do
		items[#items + 1] = string.format("%s = %s", texture, TableToLuaCode(props, ' '))
	end
	return table.concat(items, ",\n")
end

function RandomMapGenerator:SetTextureSetup(tbl)
	local tbl = dostring("return {" .. tbl .. "}") or {}
	self:SetTTypeSetup(tbl)
end

function RandomMapGenerator:SetTTypeSetup(tbl)
	if not tbl then
		self.texture_setup = nil
	else
		local tgen = {}
		for texture, props in pairs(tbl) do
			local entry = MapPrefabEntry:new{Texture = texture}
			entry:SetProperties(props)
			tgen[#tgen + 1] = entry
		end
		table.sortby_field(tgen, "Texture")
		self.texture_setup = tgen
	end
end

function RandomMapGenerator:GetTTypeSetup()
	local tgen = self.texture_setup or empty_table
	if not next(tgen) then
		return false
	end
	local to_ignore = {Texture = true}
	local tbl = {}
	for i=1,#tgen do
		local entry = tgen[i]
		if entry.Texture == "" then
			--
		elseif tbl[entry.Texture] then
			assert(false, "Texture " .. entry.Texture .. " is specified multiple times!")
		else
			tbl[entry.Texture] = GetModifiedProperties(entry, false, to_ignore) or {}
		end
	end
	return tbl
end

local function LoadCamSettings(cam_params, editor_mode)
	if editor_mode then
		EditorActivate()
	elseif editor_mode ~= nil then
		EditorDeactivate()
	end
	if cam_params then
		SetCamera(unpack(cam_params))
	end
end

if FirstLoad then
	GeneratingMap = false
	GenerateNextMap = false
	GeneratedMaps = false
end

function OnMsg.MapGenerated(map)
	GeneratedMaps = GeneratedMaps or {}
	table.insert(GeneratedMaps, map)
end

function OnMsg.GenerateRandomMapsFinished()
	for _, map in ipairs(GeneratedMaps) do
		map.obj_prefab_marker = false
		if not developer then
			map:MapForEach(true, "PrefabMarker", function(prefab_marker)
				prefab_marker.spawned_objects = false
			end)
		end
		UpdateTerrainStats(map)
	end
	GeneratedMaps = false
end

function RandomMapGenerator:Generate(params)
	GeneratingMap = true
	
	params = params or {}

	self:GenerateStart(params)

	self:ProcStart("ChangeMap")

	--ExecutionHeatmapStart()
	--FunctionProfilerStart()

	--[[
	if self.debug_info:GetGridStats() then
		GridStatsReset()
	end
	if self.debug_info:GetGenerateHeatmap() then
		ExecutionHeatmapStart()
	end
	if self.debug_info:GetFunctionProfiler() then
		FunctionProfilerStart()
	end
	--]]

	LoadingScreenOpen("idLoadingScreen", "RandomMapGenerate")
	PauseInfiniteLoopDetection("RandomDungeon")
	
	local cam_params = params.camera
	local editor_mode = params.editor
	local is_in_editor = Platform.editor and IsEditorActive()
	if is_in_editor then
		if editor_mode == nil then
			editor_mode = true
		end
		if cam_params == nil and GetMapName() == self.BlankMap then
			cam_params = { GetCamera() }
		end
		XShortcutsSetMode("Game")
	end
	CloseMenuDialogs()
	
	self.serialize_string = params.serialize_string
	self.no_recovery = params.no_recovery
	
	self:SetGlobalDisasterSettings()
	
	RandomMapGenSchedule = self
	local map
	if params.map_slot then
		assert(not Maps[params.map_slot])
		params.RandomMapGenObject = self
		ChangeMapInSlot(params.map_slot, params.map_name, params)
		map = Maps[params.map_slot]
	else
		if not params.skip_map_change then
			ChangeMap(self.BlankMap, { RandomMapGenObject = self })
		end
		map = CurrentMap
	end
	RandomMapGenerate(map, params.skip_map_change)
	if params.on_map_generated then
		params.on_map_generated(map)
	end
	RandomMapGenSchedule = false
	
	if not is_in_editor and not params.dont_gen_additional then
		GenerateAdditionalMaps()
	end
	--todo: handle the error case
	
	LoadCamSettings(cam_params, editor_mode)
	
	if not params.no_new_game then
		Msg("PostNewGame")
	end
	
	ResumeInfiniteLoopDetection("RandomDungeon")
	LoadingScreenClose("idLoadingScreen", "RandomMapGenerate")
	
	GridOpsFree()
	
	--[[
	if self.debug_info:GetFunctionProfiler() then
		FunctionProfilerStop()
	end
	if self.debug_info:GetGenerateHeatmap() then
		ExecutionHeatmapStop()
	end
	if self.debug_info:GetGridStats() then
		DebugPrint("Grid ops statistics:\n")
		DebugPrint(print_format(GridStatsUsage()))
		DebugPrint("\n")
	end
	--]]

	--FunctionProfilerStop()
	--ExecutionHeatmapStop()
	
	self:ProcEnd("ChangeMap")
	
	local proc_timers_stat
	if self.debugging then
		local list = {}
		local function print_timers(timers, indent)
			local next_indent = indent .. "-  "
			for i=1,#timers do
				local timer = timers[i]
				list[#list + 1] = string.format("%s%s: %d", indent, timer.tag, timer.time or -1)
				print_timers(timer.timers, next_indent)
			end
		end
		print_timers(self.timers, "")
		proc_timers_stat = table.concat(list, '\n')
	end
	--self.debug_info.ProcTimers = proc_timers_stat
	
	FlushLogFile()
	
	PropEditorObjChanged(self)
	PropEditorObjChanged(self.debug_info)
	GeneratingMap = false
	Msg("MapGenerated", map)
end

function RandomMapGenerator:GenerateStart(params)
	self.debugging = developer and not rawget(_G, "RandomMapHeatmap") and not rawget(_G, "RandomMapFunctionProfiler")
	self.debug_info = self.debugging and {}
	if self.debug_info then
		self.debug_info.SaveHistory = config.RandomMapSaveHistory or nil
		self.debug_info.MarkRemovedObjects = config.MarkRemovedObjects or nil
	end
	
	self.rand_state = RandState(params.Seed or self.Seed)
	
	self:OnGenerateStart()
	self:TimerInit()
	
	if self.BlankMap == "" then
		rm_print("no blank map specified!")
		return
	end
	
	local mdata = MapData[self.BlankMap] or {}
	if not mdata.IsRandomMap then
		rm_print("blank map specified is not designed for random map generation!")
	end
end

function RandomMapGenerator:SetGlobalDisasterSettings()
	for _, meta in ipairs(self.properties) do
		local disaster = meta.category == "Disasters" and self:GetProperty(meta.id) or ""
		if disaster ~= "" and self[meta.id] then
			g_DisastersSettings = g_DisastersSettings or {}
			g_DisastersSettings[meta.id] = self[meta.id]
		end
	end
end

function RandomMapGenerate(map, force)
	local gen = RandomMapGenSchedule
	if not gen then
		return
	end
	
	local map_tag = string.format("RMG %s: '%s' preset", map.name, gen.Id)
	rm_dprint = CreatePrint{map_tag, format = print_format, output = DebugPrint }
	rm_print = developer and CreatePrint{map_tag, format = print_format, color = yellow} or rm_dprint

	gen:ProcStart("Generate")
	map:SuspendPassEdits("RandomMapGenerate")
	gen:DoGenerate(map, force)
	UpdateMapMaxObjRadius(map)
	map:ResumePassEdits("RandomMapGenerate")
	gen:ProcEnd("Generate")
end

function OnMsg.PreNewMap(map, mapdata)
	if mapdata.IsRandomMap then
		mapdata.MapType = "game"
		--mapdata.GameLogic = not not GetRandomMapGenerator(map)
	end
end

function RandomMapGenerator:RecoverRevision()
end

function RandomMapGenerator:TimerInit()
	if not self.debugging then
		return
	end
	self.timers = {}
	self.timer_start = {}
	self.timer_stack = 0
	self.current_timer = false
end

function RandomMapGenerator:ProcStart(tag)
	if not self.debugging then
		return
	end
	local start_time = GetPreciseTicks()
	local timer = {
		prev_timer = self.current_timer,
		tag = tag,
		start_time = start_time,
		time = -1,
		start_memory = GridStats.Memory or 0,
		start_grids = GridStats.Count or 0,
		memory = -1,
		timers = {},
	}
	table.insert((self.current_timer or self).timers, timer)
	self.current_timer = timer
	if config.RandomMapProcStats then
		local head = string.rep("- ", self.timer_stack)
		rm_dprint(head, "procedure", tag, "started")
	end
	self.timer_stack = self.timer_stack + 1
end

function RandomMapGenerator:ProcEnd(tag)
	if not self.debugging then
		return
	end
	while self.current_timer and tag and tag ~= self.current_timer.tag do
		self.current_timer = self.current_timer.prev_timer
	end
	local timer = self.current_timer
	if not timer then
		return
	end
	self.current_timer = timer.prev_timer
	local time = GetPreciseTicks() - timer.start_time
	local memory = ((GridStats.Memory or 0) - timer.start_memory) / 1024
	local grids = (GridStats.Count or 0) - timer.start_grids
	timer.time = time
	timer.memory = memory
	self.timer_stack = self.timer_stack - 1
	if config.RandomMapProcStats then
		local head = string.rep("- ", self.timer_stack)
		rm_dprint(head, "procedure", tag, "time", time, "ms, memory", memory, "KB, grids", grids)
	end
end

function RandomMapGenerator:ProcSeed(tag)
	return xxhash(self.Seed, tag)
end

function RandomMapGenerator:DoGenerate(map, force)
	local debugging = self.debugging and Platform.debug

	DbgClearVectors()
	DbgClearTexts()

	if not IsRealTimeThread() then
		rm_print("real time thread required!")
		return
	end
	
	local prev_gen = debugging and GetRandomMapGeneratorHolder(map)
	if prev_gen then
		rm_print("map already generated!")
		return
	end
	
	local mw, mh = map:GetMapSize()
	assert(mw == mh)
	if mw > max_map_size then
		rm_print("Blank map larger than", max_map_size)
		return
	end
	if work_step <= 0 or mw / work_step == 0 or mw % work_step ~= 0 or work_step % type_tile ~= 0 then
		rm_print("invalid work step!")
		return
	end
	local work_size = mw / work_step

	local function new_grid(packing)
		packing = packing or grid_packing

		return NewComputeGrid(work_size, work_size, packing == 32 and "F" or "U", packing)
	end
	
	local rand_state = self.rand_state
	if not rand_state then
		rm_print("PRNG not initialized!")
		return
	end
	
	local rand, rrand, trand, crand, grand = CreateRandHelpers(rand_state)
	
	local version = self.PrefabVersion > 0 and self.PrefabVersion or max_int
	local revision = self.AssetsRevision or AssetsRevision
	
	local debug_info = self.debug_info or {}
	local mark_removed_objects
	local history, tags_count
	local obj_loc_list
	local AddObjList = empty_func
	local AddHistory = empty_func
	
	if debugging then
		mark_removed_objects = debug_info.MarkRemovedObjects
		history = debug_info.SaveHistory and {}
		if history then
			tags_count = {}
			AddHistory = function(tag, id, pos, fmt, ...)
				local count = (tags_count[tag] or 0) + 1
				tags_count[tag] = count
				local str = string.format("%6s %4d | %10s | ", tag, count, id)
				if pos then
					local x, y = pos:xy()
					str = str .. string.format("point(%6d, %6d) | ", x, y)
				end
				if fmt then
					str = str .. string.format(fmt, ...)
				end
				history[#history + 1] = str .. "\n"
			end
		end
		obj_loc_list = {}
		local orig_print = rm_print
		local entries = {}
		debug_info.LogEntries = entries
		rm_print = function(...)
			local txt = print_format(...)
			entries[#entries + 1] = txt
			orig_print(txt)
		end
		AddObjList = function(classdef, pos, id)
			local class = classdef.class
			local x, y = pos:xy()
			obj_loc_list[#obj_loc_list + 1] = {class, id, x, y}
		end
		if history then
			local function Instrument(id, func)
				return function(...)
					local last = rand_state:Last()
					local info = debug.getinfo(2)
					AddHistory("RAND", id, nil, "line %4d | last %13d", info.currentline, last)
					return func(...)
				end
			end
			rand = Instrument("rand", rand)
			rrand = Instrument("rrand", rrand)
			trand = Instrument("trand", trand)
			crand = Instrument("crand", crand)
			grand = Instrument("grand", grand)
		end
	end
	
	debug_info.prev_obj_loc_list = debug_info.ObjLocList
	debug_info.ObjLocList = obj_loc_list
	
	local rand_state_none = "none"
	local rand_state_orig = rand_state
	local function ProcInvoke(tag, func, randless)
		local rand_state0 = rand_state
		if randless then
			rand_state = rand_state_none
		else
			rand_state = rand_state_orig
			rand_state:Set(self:ProcSeed(tag))
		end
		self:ProcStart(tag)
		if history then
			tags_count = {}
			history[#history + 1] = "\n" .. tag .. "\n\n"
		end
		local result = func()
		self:ProcEnd(tag)
		rand_state = rand_state0
		return result
	end
	
	local type_family = self.Id:match("Asteroid") or self.Id:match("Underground") or ""
	local styles, smap
	local style_mask = {}
	local type_grid
	local gen_zone, bord_zone
	local gen_area_unscaled, gen_area
	local all_types = {}
	local function Proc_SetupStyles()
		if #PrefabTypes == 0 then
			rm_print("no prefab styles defined!")
			return
		end
		local gen_types, bord_types = {}, {}
		local ttype_setup = self.texture_setup or ""
		local type_map = {}
		for i=1,#ttype_setup do
			local entry = ttype_setup[i]
			local ttype = GetTerrainTextureIndex(entry.Texture)
			if not ttype then
				rm_print("invalid terrain texture", entry.Texture)
				return
			elseif type_map[ttype] then
				rm_print("duplicated terrain texture", entry.Texture)
				return
			else
				type_map[ttype] = entry
				all_types[#all_types + 1] = ttype
				if entry.Border then
					bord_types[#bord_types + 1] = ttype
				else
					gen_types[#gen_types + 1] = ttype
				end
			end
		end
		if #gen_types == 0 and self.TTypeGen ~= "" then
			local ttype_gen = GetTerrainTextureIndex(self.TTypeGen)
			if not ttype_gen then
				rm_print("terrain texture for generation not found!")
				return
			else
				gen_types[1] = ttype_gen
			end
		end
		if #bord_types == 0 then
			local ttype_bord = GetTerrainTextureIndex(self.TTypeBord)
			if not ttype_bord then		-- TODO: Why not registered as a fallback if found?!?!
				bord_types[1] = ttype_bord
			end
		end

		type_grid = new_grid()
		terrain.GetTypeGrid(map, type_grid, work_step)

		local function GetSubZone(ttype)
			local sub_zone = GridDest(type_grid)
			GridMask(type_grid, sub_zone, ttype)
			local levels = GridLevels(sub_zone)
			local count = levels[1] or 0
			if count < 100 then
				local entry = type_map[ttype]
				if count == 0 then
					rm_print(string.format("Terrain Type(%s: %s) not found in map terrain grid!", entry.Type, entry.Texture))
				else
					rm_print(string.format("Insufficient amount(%d tiles) Terrain Type(%s: %s) found in map terrain grid!", count, entry.Type, entry.Texture))
				end
			end

			return sub_zone
		end

		local function CreateZone(types)
			if #types == 0 then
				return
			end

			local zone = GetSubZone(types[1])
			for i=2,#types do
				local mask = GetSubZone(types[i])
				GridOr(zone, mask)
				mask:free()
			end
			
			return fix_packing(zone)
		end
		bord_zone = CreateZone(bord_types)
		gen_zone = CreateZone(gen_types)
		if not bord_zone then
			if map.mapdata.Environment ~= "Underground" then
				rm_print("No border zone")
			end
		end
		if not gen_zone then
			rm_print("Creating fallback generation zone")
			if bord_zone then
				gen_zone = GridDest(bord_zone)
				GridNot(bord_zone, gen_zone)
			else
				gen_zone = new_grid()
				GridNot(gen_zone)
			end
		end
		gen_area_unscaled = GridCount(gen_zone, 0, 1)
		gen_area = gen_area_unscaled * work_ratio * work_ratio
		if gen_area == 0 then
			rm_print("Too small generation zone!")
			return
		end
		
		styles = {}
		local function add_style(style)
			if style ~= "" and not styles[style] then
				styles[style] = #styles
				styles[#styles + 1] = style
			end
		end
		add_style(self.Type1)
		add_style(self.Type2)
		if #styles == 0 then
			if type_family ~= "Asteroid" then
				-- NOTE: all Asteroid presets don't have Type1 AND Type2 props set
				-- TODO: why then there are Any.Asteroid.Decor prefabs (the only Any ones)?
				rm_print("No styles set, falling back to \"Any\" style")
				add_style("Any")
			end
		elseif #styles > 1 then
			smap = self:GetStyleMixingGrid(work_size, rand_state)
		end
		local rstyles = table.icopy(PrefabTypes)
		local invalid_type = 0xFFFF -- NOTE: was -1 with old grids but now we don't support negative values in grids(so far)
		for i=1,#all_types do
			local ttype = all_types[i]
			local entry = type_map[ttype]
			local style, idx
			if entry.Select == "generate" then
				-- inherit default procedural styles
			elseif entry.Select ~= "random" then
				style = entry.Type
			elseif #rstyles == 0 then
				style = trand(PrefabTypes)
			else
				style, idx = trand(rstyles)
				table.remove(rstyles, idx)
			end
			if style then
				add_style(style)
				local mark = styles[style] or invalid_type
				smap = smap or new_grid()
				local mask = GridDest(type_grid)
				GridMask(type_grid, mask, ttype)
				if GridEquals(mask, 0) then
					rm_print(string.format("Terrain type(%s) not found: %s", entry.Type, entry.Texture))
				else
					GridPaint(smap, mask, mark, 1)
				end
				mask:free()
			end
		end

		if smap and not GridEquals(smap, invalid_type) then
			local any_mask = GridDest(smap)
			GridMask(smap, any_mask, invalid_type)
			for i=1,#styles do
				local style = styles[i]
				local mark = styles[style]
				local mask = GridDest(smap)
				GridMask(smap, mask, mark)
				GridOr(mask, any_mask)
				if GridEquals(mask, 1) then
					mask:free()
				else
					style_mask[style] = mask
				end
			end
			any_mask:free()
		end
		return true
	end
	
	local max_rotation = 360*60
	local orientation
	local play_zone, play_area_start, hmin0, hmax0
	local function Proc_InitPlayZone()
		local ttype_def = debugging and GetTerrainTextureIndex(debug_info.TTypeDefault)
		if ttype_def then
			terrain.SetTerrainType(map, {
				type = ttype_def,
				dont_invalidate = true,
			})
		end
		orientation = rand(max_rotation)
		local is_terrace
		local height_grid, terrace_maxh, terrace_count = self:GenTerraceGrid(work_size, rand_state)
		if height_grid then
			is_terrace = true
			if terrace_count > 1 then
				local smooth_filter = {
					 7, 10, 7,
					 10, 7,10,
					 7, 10, 7
				}
				height_grid:filter_i(smooth_filter, 0, 3)
			end
			hmin0, hmax0 = 0, terrace_maxh
		else
			height_grid = NewComputeGrid(work_size, work_size, "F")
			terrain.GetHeightGrid(map, height_grid, work_step)
			hmin0, hmax0 = GridMinMax(height_grid, 1, false)
		end
		local total_area = height_grid:size() * height_grid:size()
		play_area_start, play_zone = GetPlayableArea(height_grid, map.mapdata.PassBorder or 0)
		if play_area_start == total_area then
			play_zone = GridOpFree(play_zone)
		end
		if is_terrace then
			local csize = height_grid:size()
			local hsize = terrain.HeightMapSize(map)
			local gsize = (hsize % 2 == 0) and hsize or (hsize - 1)
			if IsPowerOf2(gsize) or (gsize % csize == 0) then
				height_grid = GridOpFree(height_grid, GridFastGrowRepack, gsize, 16) -- fast bicubic
			else
				rm_print("Incorrect map size!")
				height_grid = GridOpFree(height_grid, "resize", hsize, "bilinear")
			end
			terrain.SetHeightGrid(map, {
				height_grid = height_grid,
				unscaled = true,
				dont_invalidate = true,
				set_mode = const.tsmSetIgnoreRestore,
			})
		end
		height_grid:free()
	end
	
----

	if not ProcInvoke("SetupStyles", Proc_SetupStyles) then
		return
	end
	ProcInvoke("InitPlayZone", Proc_InitPlayZone)
	
----
	
	local prefabs_list, prefabs_count = {}, {}
	local is_zone_hidden = rawget(debug_info, "HiddenZones") or {}	-- NOTE: was RandomMapDebug.HiddenZones
	local group_dist = self.GroupSimilarDist / work_step
	local group_attract = self.GroupSimilarWeight
	local similar_grids = group_dist > 0 and group_attract > 0 and {}
	local function similar_mark(prefab, x, y)
		if not similar_grids then
			return
		end
		for tag in pairs(prefab.group_tags) do
			local sgrid = similar_grids[tag]
			if not sgrid then
				sgrid = new_grid()
				sgrid:clear(1)	-- sgrid:paint_i(1, 1)
				similar_grids[tag] = sgrid
			end
			local radius = prefab.max_radius / work_ratio
			GridCircleMax(sgrid, group_attract * grid_scale, x, y, radius + group_dist, group_dist, 1)
		end
	end
	local function similar_apply(prefab, dest)
		if not similar_grids then
			return
		end
		for tag in pairs(prefab.group_tags) do
			local sgrid = similar_grids[tag]
			if sgrid then
				GridMulDivAdd(dest, sgrid, gw_def, 0, 1)	-- dest:mul_i(sgrid, 1, gw_def)
			end
		end
	end
	local function similar_weight(prefab, x, y)
		if not similar_grids then
			return 0
		end
		local weight = 0
		for tag in pairs(prefab.group_tags) do
			local sgrid = similar_grids[tag]
			if sgrid then
				weight = weight + sgrid:get(x, y) - 1
			end
		end
		return weight
	end
	local function prefab_add(prefab, pos, zone)
		prefabs_count[prefab] = (prefabs_count[prefab] or 0) + 1
		local x, y = pos:xy()
		local mx, my = x * work_step, y * work_step
		local mz = map:GetHeight(mx, my)
		local map_pos = point(mx, my, mz)
		assert(terrain.IsPointInBounds(map, map_pos))
		prefabs_list[#prefabs_list + 1] = {
			prefab = prefab,
			pos = pos,
			map_pos = map_pos,
			zone = zone,
		}
		similar_mark(prefab, x, y)
		if history then
			local name = PrefabMarkers[prefab]
			local zone_name = zone_info[zone].name
			AddHistory("PREFAB", zone_name, map_pos, name)
		end
	end
	
	local function prefab_weight(prefab)
		return MulDivRound(unit_weight, prefab.weight, 100)
	end
	local repeat_reduct = self.RepeatReductOther
	local rstep = repeat_reduct / 10
	local function prefab_weight_repeat_other(prefab)
		local weight = prefab_weight(prefab)
		local count = prefabs_count[prefab] or 0
		local reduct = repeat_reduct
		for i=1,count do
			weight = weight * (100 - reduct) / 100
			reduct = reduct - rstep
			if reduct <= 0 then
				break
			end
		end
		return Max(1, weight)
	end
	
	local function prefab_filter_max_radius(prefabs, work_radius)
		local res = {}
		local radius = work_radius * work_ratio
		for i=1,#prefabs do
			local prefab = prefabs[i]
			local prefab_radius = prefab.max_radius or 0
			if prefab_radius > 0 and prefab_radius < radius then
				res[#res + 1] = prefab
			end
		end
		return res
	end
	
	local function prefab_filter_min_radius(prefabs, work_radius)
		local radius = work_radius * work_ratio
		local res = {}
		for i=1,#prefabs do
			local prefab = prefabs[i]
			local prefab_radius = prefab.min_radius or 0
			if prefab_radius > radius then
				res[#res + 1] = prefab
			end
		end
		return res
	end
	
	local curr_play_area = 0
	local target_play_area = MulDivRound(gen_area, self.PlayRatioTarget, 100)
	local min_play_area = PrefabDimensions.MinPlayArea
	local function prefab_weight_play(prefab)
		local weight = prefab_weight_repeat_other(prefab)
		local play_area = prefab.play_area or 0
		if play_area == 0 then
			weight = MulDivRound(weight, curr_play_area, target_play_area)
		elseif target_play_area > curr_play_area then
			weight = MulDivRound(weight, play_area, min_play_area)
			weight = MulDivRound(weight, target_play_area - curr_play_area, target_play_area)
		end
		return Max(1, weight)
	end
	
	local function prefab_filter_type(ptype)
		local prefabs
		if next(ptype) then
			prefabs = PrefabFilter(type_family, styles, ptype, revision, version)
			if #prefabs == 0 then
				rm_print(print_format("No prefabs found of type ", ptype, " with style(s) ", styles))
			end
		end
		return prefabs or ""
	end
	
	local function Proc_FindPrefabPos()
		local zone_mask, zone_ratio = self:GetZoneMaskingGrid(work_size, rand_state)
		local zone_mask_alt = zone_mask and GridDest(zone_mask)
		if zone_mask_alt then
			GridNot(zone_mask, zone_mask_alt)
		end
		
		local function Proc_FindPrefabPos_Border()
			if not bord_zone then
				return
			end
			local useful_prefabs = table.ifilter(prefab_filter_type(self.ZoneBorder), function(_, prefab)
				return prefab.min_radius > 0
			end)
			if #useful_prefabs == 0 then
				return
			end
			local dimensions = PrefabCalcStats(useful_prefabs)
			local place_grid = GridDest(bord_zone)
			GridNot(bord_zone, place_grid)
			GridDistanceMars(place_grid, 1, 1)
			local bord_spill = self.BordMaxGenSpill / work_step
			local target_height = dimensions.AvgMaxHeight
			local target_radius = dimensions.AvgRadius
			local max_height = dimensions.MaxHeight
			assert(max_height > 0, "Prefabs have invalid height. Must be greater than 0.")
			local height_weight = 100
			local radius_weight = 100
			local function prefab_weight_target_radius(prefab)
				local weight = prefab_weight(prefab)
				local height_err = MulDivRound(abs(prefab.max:z() - target_height), height_weight, 100)
				local radius_err = MulDivRound(abs(prefab.min_radius - target_radius), radius_weight, 100)
				local height_coef = MulDivRound(1024, target_height, target_height + height_err)
				local radius_coef = MulDivRound(1024, target_radius, target_radius + radius_err)
				local coef2 = height_coef * radius_coef
				for i=1,3 do
					weight = MulDivRound(weight, coef2, 1024*1024)
				end
				return Max(1, weight)
			end
			local border_prefabs = table.icopy(useful_prefabs)
			local random_params = {}
			while true do
				local prefab, idx = trand(border_prefabs, prefab_weight_target_radius)
				if not prefab then
					break
				end
				local radius = prefab.max_radius
				local work_radius = radius / work_ratio - bord_spill
				local remaining_zone
				if work_radius > 0 then
					remaining_zone = GridDest(place_grid)
					GridMask(place_grid, remaining_zone, work_radius, max_int, 1)
				else
					remaining_zone = place_grid
				end
				local mask = style_mask[prefab.type]
				random_params.mask = mask
				local prefab_pos = grand(remaining_zone, random_params)
				if not prefab_pos then
					table.remove(border_prefabs, idx)
					for j=#border_prefabs,1,-1 do
						local prefab = border_prefabs[j]
						if prefab.max_radius >= radius and style_mask[prefab.type] == mask then
							table.remove(border_prefabs, j)
						end
					end
				else
					GridCircleSet(place_grid, 0, prefab_pos, 2 * prefab.min_radius / work_ratio)
					prefab_add(prefab, prefab_pos, ZONE_BORD)
				end
				if remaining_zone ~= place_grid then
					remaining_zone:free()
				end
			end
			if not self.Horizont then
				radius_weight = 30
				place_grid:clear()
				for i=1,#prefabs_list do
					local pinfo = prefabs_list[i]
					if pinfo.zone == ZONE_BORD then
						local radius = MulDivRound(pinfo.prefab.min_radius, pinfo.prefab.max:z(), max_height)
						GridCircleSet(place_grid, grid_scale, pinfo.pos, radius / work_ratio)
					end
				end
				GridDistanceMars(place_grid, 1, 1)
				local max_empty_radius = self.EdgeMaxEmptyDist / (2*work_step)
				--local border_frame = new_grid():frame_i(1, 1):mul_i(bord_zone)
				local border_frame = new_grid()
				GridFrame(border_frame, 1, 1)
				GridMulDivAdd(border_frame, bord_zone, 1, 0)
				target_height = max_height
				local place_grid_masked = GridDest(place_grid)
				while true do
					-- NOTE: grid:minmax() with mask was silently returning when no masked value was found
					-- for GridMinMax with mask not to assert we have to do that manually
					GridMulDivAdd(place_grid, place_grid_masked, border_frame, 1, 0)
					if GridEquals(place_grid_masked, 0) then
						break
					end
					local mind, maxd, minp, maxp = GridMinMax(place_grid_masked, 1, true)
					if not mind or mind >= maxd or maxd <= max_empty_radius then
						break
					end
					target_radius = maxd * work_ratio
					local prefab, idx = trand(useful_prefabs, prefab_weight_target_radius)
					if not prefab then
						break
					end
					prefab_add(prefab, maxp, ZONE_BORD)
					local radius = MulDivRound(prefab.min_radius, prefab.max:z(), max_height)
					GridCircleSet(place_grid, 0, maxp, radius / work_ratio)
				end
				GridOpFree(place_grid_masked)
				GridOpFree(border_frame)
			end
			--]]
			GridOpFree(place_grid)
		end
	
		local function Proc_FindPrefabPos_Playable()
			local useful_prefabs = prefab_filter_type(self.ZonePlayable)
			if #useful_prefabs == 0 then
				return
			end
			local dist_err_compensation = 100 + self.DistErrCompens
			local slope_excess = self.SlopeExcessDist / work_step
			local play_dist_min = self.PlayDist.from / work_step
			local play_dist_max = self.PlayDist.to / work_step
			local bounds
			if not play_zone then
				bounds = GridDest(gen_zone)
				GridNot(gen_zone, bounds)
			elseif slope_excess > 0 then
				bounds = GridDest(play_zone)
				GridMask(play_zone, bounds, slope_excess + 1, max_int, 1)
				GridAnd(bounds, gen_zone)
				GridNot(bounds)
			else
				bounds = GridDest(play_zone)
				GridAnd(play_zone, bounds, gen_zone)
				GridNot(bounds)
			end
			local place_grid = new_grid()
			assert(IsComputeGrid(place_grid) == "U")
			local play_prefabs = useful_prefabs
			local count = 0
			local dist_grid, minr, maxr
			local repeat_reduct = self.RepeatReductPlay
			local function prefab_weight_radius(prefab)
				local weight = prefab_weight(prefab)
				local count = prefabs_count[prefab] or 0
				local reduct = repeat_reduct
				for i=1,count do
					weight = weight * (100 - reduct) / 100
				end
				weight = MulDivRound(weight, prefab.max_radius, maxr)
				return Max(1, weight)
			end
			local random_params = {weighted = true}
			while true do
				if not dist_grid then
					-- TODO: do not destroy/create every time - reuse mem
					dist_grid = GridDest(place_grid)
					GridOr(place_grid, dist_grid, bounds)
					GridDistanceMars(dist_grid, 1, 1)
					minr, maxr = GridMinMax(dist_grid, 1, false)
					play_prefabs = prefab_filter_max_radius(play_prefabs, maxr)
				end
				local prefab, idx = trand(play_prefabs, prefab_weight_radius)
				if not prefab then
					break
				end
				local prefab_pos
				local radius = prefab.max_radius
				local work_radius = radius / work_ratio
				local remaining_zone = GridDest(dist_grid)		-- TODO: reuse mem
				GridMask(dist_grid, remaining_zone, work_radius, max_int, 1)
				local mask = style_mask[prefab.type]	-- was prefab.style
				if mask then
					GridAnd(remaining_zone, mask)
				end
				local zone_empty = GridEquals(remaining_zone, 0)
				if not zone_empty then
					if count > 0 then
						local bounds_zone = GridDest(place_grid)		-- TODO: reuse mem, don't recreate each time
						GridDistanceMars(place_grid, bounds_zone, 1, 1)
						local min_bounds = Max(work_radius + play_dist_min, work_radius * dist_err_compensation / 100) -- distance transform error compensation
						local max_bounds = Max(work_radius + play_dist_max, min_bounds + 2) -- avoid having a band narrower than the distance step
						GridMask(bounds_zone, min_bounds + 1, max_bounds, 1)
						-- NOTE: for non-float grids the scale(2nd unit_weight) is not used
						-- bounds_zone:muladd_i(unit_weight, 1, unit_weight)
						-- remaining_zone:mul_i(bounds_zone)
						GridMulAddScaled(bounds_zone, unit_weight, 1, 1)
						GridMulDivAdd(remaining_zone, bounds_zone, 1, 0)
						bounds_zone:free()
					end
					similar_apply(prefab, remaining_zone)
					prefab_pos = grand(remaining_zone, random_params)
				end
				remaining_zone:free()		-- TODO: don't free, reuse mem
				if not prefab_pos then
					table.remove(play_prefabs, idx)
					if zone_empty then
						for j=#play_prefabs,1,-1 do
							local prefab = play_prefabs[j]
							if prefab.max_radius >= radius and style_mask[prefab.type] == mask then
								table.remove(play_prefabs, j)
							end
						end
					end
				else
					assert(target_play_area >= curr_play_area)
					local new_play_area = curr_play_area + (prefab.play_area or 0)
					if abs(target_play_area - curr_play_area) < abs(target_play_area - new_play_area) then
						break
					end
					curr_play_area = new_play_area
					GridCircleSet(place_grid, grid_scale, prefab_pos, work_radius)
					prefab_add(prefab, prefab_pos, ZONE_PLAY)
					count = count + 1
					if curr_play_area >= target_play_area then
						break
					end
					dist_grid = GridOpFree(dist_grid)	-- TODO: don't free, reuse mem
				end
			end
			GridOpFree(bounds)
			GridOpFree(place_grid)
			GridOpFree(dist_grid)
		end
	
		local function get_zone_masks(ptypes1, ptypes2)
			local zones = {}
			if table.hash(ptypes1) == table.hash(ptypes2) then
				zones[#zones + 1] = {mask = false, ptype = ptypes1}
			elseif zone_ratio then 
				if zone_ratio ~= 0 then
					zones[#zones + 1] = {mask = zone_mask, ptype = ptypes1}
				end
				if zone_ratio ~= 100 then
					zones[#zones + 1] = {mask = zone_mask_alt, ptype = ptypes2}
				end
			end
			return zones
		end
		
		local function Proc_FindPrefabPos_Filler()
			local place_grid = new_grid()
			for i=1,#prefabs_list do
				local pinfo = prefabs_list[i]
				if pinfo.zone == ZONE_PLAY then
					GridCircleSet(place_grid, grid_scale, pinfo.pos, pinfo.prefab.max_radius / work_ratio)
				end
			end
			local distance_grid = GridDest(place_grid)
			GridDistanceMars(place_grid, distance_grid, 1, 1)
			assert(IsComputeGrid(distance_grid) == "U")
			local minr, maxr = GridMinMax(distance_grid)
			GridNot(place_grid)
			GridAnd(place_grid, gen_zone)
			for i=1,#prefabs_list do
				local pinfo = prefabs_list[i]
				if pinfo.zone ~= ZONE_PLAY then
					GridCircleSet(place_grid, 0, pinfo.pos, pinfo.prefab.max_radius / work_ratio)
				end
			end
			local random_params = {weighted = true}
			local zones = get_zone_masks(self.ZoneFiller, self.ZoneFillerAlt)
			for i=1,#zones do
				local zinfo = zones[i]
				local zone_mask = zinfo.zone
				local useful_prefabs = prefab_filter_type(zinfo.ptype)
				useful_prefabs = prefab_filter_max_radius(useful_prefabs, maxr)
				while true do
					local prefab, idx = trand(useful_prefabs, prefab_weight_repeat_other)
					if not prefab then
						break
					end
					local radius = prefab.max_radius
					local work_radius = radius / work_ratio
					local remaining_zone = GridDest(distance_grid)
					GridMask(distance_grid, remaining_zone, work_radius, max_int, 1)
					GridAnd(remaining_zone, place_grid)
					if zone_mask then
						GridAnd(remaining_zone, zone_mask)
					end
					if GridEquals(remaining_zone, 0) then
						table.remove(useful_prefabs, idx)
						for j=#useful_prefabs,1,-1 do
							local prefab = useful_prefabs[j]
							if prefab.max_radius >= radius then
								table.remove(useful_prefabs, j)
							end
						end
					else
						similar_apply(prefab, remaining_zone)
						random_params.mask = style_mask[prefab.type]
						local prefab_pos = grand(remaining_zone, random_params)
						if not prefab_pos then
							table.remove(useful_prefabs, idx)
						else
							GridCircleSet(place_grid, 0, prefab_pos, work_radius)
							prefab_add(prefab, prefab_pos, ZONE_FILL)
						end
					end
					remaining_zone:free()
				end
			end
			GridOpFree(place_grid)
		end
	
		local function Proc_FindPrefabPos_Slope()
			if not play_zone then
				return
			end
			local place_grid = new_grid()
			for i=1,#prefabs_list do
				local pinfo = prefabs_list[i]
				if pinfo.zone == ZONE_PLAY then
					GridCircleSet(place_grid, grid_scale, pinfo.pos, pinfo.prefab.max_radius / work_ratio)
				end
			end
			local distance_grid = GridDest(place_grid)
			GridDistanceMars(place_grid, distance_grid, 1, 1)
			assert(IsComputeGrid(distance_grid) == "U")
			local minr, maxr = GridMinMax(distance_grid, 1, false)
			local not_play_zone = GridDest(play_zone)
			GridNot(play_zone, not_play_zone)
			GridNot(place_grid)
			GridAnd(place_grid, not_play_zone)
			for i=1,#prefabs_list do
				local pinfo = prefabs_list[i]
				if pinfo.zone ~= ZONE_PLAY then
					GridCircleSet(place_grid, 0, pinfo.pos, pinfo.prefab.max_radius / work_ratio)
				end
			end
			local dmin, dmax
			local weight_func = function(prefab)
				local weight = prefab_weight_repeat_other(prefab)
				local min_err = dmax - prefab.min_radius
				local max_err = prefab.max_radius - dmax
				if min_err < 0 then
					min_err = min_err * min_err
				end
				if max_err < 0 then
					max_err = max_err * max_err
				end
				local coef = MulDivRound(4096, dmax, dmax + min_err + max_err)
				for i=1,2 do
					weight = MulDivRound(weight, coef, 4096)
				end
				return weight
			end
			local slope_dist = GridDest(play_zone)
			GridDistanceMars(play_zone, slope_dist, 1, 1)
			local zones = get_zone_masks(self.ZoneSlope, self.ZoneSlopeAlt)
			for i=1,#zones do
				local zinfo = zones[i]
				local zone_mask = zinfo.zone
				local useful_prefabs = prefab_filter_type(zinfo.ptype)
				useful_prefabs = prefab_filter_max_radius(useful_prefabs, maxr)
				while true do
					if not dmax then
						-- NOTE: Mars grid:minmax(false, work_ratio) where work_ratio is scale is not used for integer grids
						assert(IsComputeGrid(slope_dist) == "U")
						dmin, dmax = GridMinMax(slope_dist, 1, false)
					end
					local prefab, idx = trand(useful_prefabs, weight_func)
					if not prefab then
						break
					end
					local work_radius = prefab.max_radius / work_ratio
					local remaining_zone = GridDest(distance_grid)
					GridMask(distance_grid, remaining_zone, work_radius, max_int, 1)
					GridAnd(remaining_zone, place_grid)
					if zone_mask then
						GridAnd(remaining_zone, zone_mask)
					end
					local mask = style_mask[prefab.type]
					if mask then
						GridAnd(remaining_zone, mask)
					end
					local prefab_pos = GridBestRandomPos(remaining_zone, slope_dist, work_radius, rand_state)
					if not prefab_pos then
						table.remove(useful_prefabs, idx)
					else
						GridCircleSet(place_grid, 0, prefab_pos, work_radius)
						GridCircleSet(slope_dist, 0, prefab_pos, work_radius)
						dmin, dmax = nil, nil
						prefab_add(prefab, prefab_pos, ZONE_SLOPE)
					end
					remaining_zone:free()
				end
			end
			GridOpFree(distance_grid)
			GridOpFree(slope_dist)
			GridOpFree(place_grid)
		end
	
		local function Proc_FindPrefabPos_Unfilled()
			local useful_prefabs = prefab_filter_min_radius(prefab_filter_type(self.ZoneUnfill), 0)
			if #useful_prefabs == 0 then
				return
			end
			local min_radius_from, min_radius_to = max_int, 0
			for i = 1,#useful_prefabs do
				local radius = useful_prefabs[i].min_radius
				min_radius_to = Max(min_radius_to, radius)
				min_radius_from = Min(min_radius_from, radius)
			end
			local target_style
			local target_radius
			local max_err
			local function prefab_weight_unfilled(prefab)
				local prefab_style = prefab.type or ""
				if target_style ~= "" and prefab_style ~= "" and target_style ~= prefab_style then
					return 0
				end
				local weight = prefab_weight(prefab)
				local err = abs(target_radius - prefab.min_radius)
				assert(max_err > err)
				return MulDivRound(weight, max_err - err, max_err)
			end
			local place_grid
			if bord_zone then
				place_grid = GridDest(gen_zone)
				GridOr(gen_zone, place_grid, bord_zone)
			else
				place_grid = gen_zone:clone()
			end
			for i=1,#prefabs_list do
				local pinfo = prefabs_list[i]
				GridCircleSet(place_grid, 0, pinfo.pos, pinfo.prefab.min_radius / work_ratio)
			end
			GridNot(place_grid)
			GridDistanceMars(place_grid, 1, 1)
			while true do
				local prefab_pos = grand(place_grid)
				if not prefab_pos then
					break
				end
				local radius = place_grid:get(prefab_pos)	-- place_grid:get(prefab_pos, work_ratio) -- NOTE: scale is not used for non-float grids
				local mark = smap and smap:get(prefab_pos) or invalid_type
				target_style = styles[mark] or ""
				target_radius = radius or 0
				max_err = 1 + Max(abs(target_radius - min_radius_to), abs(target_radius - min_radius_from))
				local prefab = trand(useful_prefabs, prefab_weight_unfilled)
				if prefab then
					GridCircleSet(place_grid, 0, prefab_pos, prefab.min_radius / work_ratio)
					prefab_add(prefab, prefab_pos, ZONE_UNFILL)
				elseif prefab_weight_unfilled == prefab_weight then
					rm_print("Failed to fill all prefab holes!")
					break
				else
					local unfill_types = table.keys(self.ZoneUnfill, "sorted")
					rm_print(string.format("No Unfill prefab(of type%s: %s) found with style '%s'- switching to regular searching!", #unfill_types > 1 and "s" or "", table.concat(unfill_types, " "), target_style))
					prefab_weight_unfilled = prefab_weight
				end
			end
			GridOpFree(place_grid)
		end
	
		local function Proc_FindPrefabPos_Base()
			local useful_prefabs = prefab_filter_min_radius(prefab_filter_type(self.ZoneBase), 0)
			if #useful_prefabs == 0 then
				return
			end
			local min_radius = max_int
			for i=1,#useful_prefabs do
				min_radius = Min(min_radius, useful_prefabs[i].min_radius or max_int)
			end
			min_radius = min_radius / work_ratio
			local place_grid
			if not play_zone then
				place_grid = gen_zone:clone()
			else
				place_grid = GridDest(play_zone)
				GridNot(play_zone, place_grid)
				GridDistanceMars(place_grid, 1, 1)
				GridMask(place_grid, min_radius + 1, max_int, 1)
				GridAnd(place_grid, gen_zone)
			end
			for i=1,#prefabs_list do
				local pinfo = prefabs_list[i]
				GridCircleSet(place_grid, 0, pinfo.pos, pinfo.prefab.min_radius / work_ratio)
			end
			local random_params = {}
			while true do
				local prefab, idx = trand(useful_prefabs, prefab_weight_play)
				if not prefab then
					break
				end
				random_params.mask = style_mask[prefab.type]
				local prefab_pos = grand(place_grid, random_params)
				if not prefab_pos then
					if GridEquals(place_grid, 0) then
						break
					end
					table.remove(useful_prefabs, idx)
				else
					GridCircleSet(place_grid, 0, prefab_pos, prefab.min_radius / work_ratio)
					prefab_add(prefab, prefab_pos, ZONE_BASE)
					local play_area = prefab.play_area or 0
					if play_area > 0 then
						curr_play_area = curr_play_area + MulDivRound(play_area, 1 * prefab.min_radius, 5 * prefab.max_radius) -- empirical estimate
					end
				end
			end
			GridOpFree(place_grid)
		end
	
		ProcInvoke("FindPrefabPos_Border",   Proc_FindPrefabPos_Border)
		ProcInvoke("FindPrefabPos_Playable", Proc_FindPrefabPos_Playable)
		ProcInvoke("FindPrefabPos_Slope",    Proc_FindPrefabPos_Slope)
		ProcInvoke("FindPrefabPos_Filler",   Proc_FindPrefabPos_Filler)
		ProcInvoke("FindPrefabPos_Base",     Proc_FindPrefabPos_Base)
		ProcInvoke("FindPrefabPos_Unfilled", Proc_FindPrefabPos_Unfilled)
	
		GridOpFree(smap)
		GridOpFree(zone_mask)
		GridOpFree(zone_mask_alt)
	end
	
	local first_handle, handle_size = GetHandlesAutoLimits()
	local first_handle_pool, handle_pool_size, handle_pool = GetHandlesAutoPoolLimits()
	local last_handle = first_handle + handle_size - 1
	local last_handle_pool = first_handle_pool + handle_pool_size - handle_pool
	
	local system_handles = 1000
	local start_marker_handle = first_handle
	local finish_marker_handle = first_handle + 1
	
	local next_handle = first_handle + system_handles + 1
	local next_handle_pool = first_handle_pool
	
	local current_prefab
	local handle_collisions = 0
	local handle_to_prefab = {}
	local function handle_provider(classname, values, reserved_handles, backwards)
		if not reserved_handles then
			local classdef = classname and g_Classes[classname]
			if classdef and not IsKindOf(classdef, "Object") then
				return
			end
			if values then
				reserved_handles = values.reserved_handles
				if not reserved_handles then
					local idx = table.find(values, "reserved_handles")
					reserved_handles = idx and values[idx + 1]
				end
			end
			reserved_handles = reserved_handles or classdef and classdef.reserved_handles
		end
		local handle
		if not reserved_handles or reserved_handles == 0 then
			if last_handle <= next_handle then
				assert(false, "No more handles!")
				return false, "handles"
			elseif backwards then
				handle = last_handle
				last_handle = handle - 1
			else
				handle = next_handle
				next_handle = handle + 1
			end
		else
			if last_handle_pool <= next_handle_pool then
				assert(false, "No more handle pools!")
				return false, "handles"
			elseif backwards then
				handle = last_handle_pool
				last_handle_pool = handle - handle_pool
			else
				handle = next_handle_pool
				next_handle_pool = handle + handle_pool
			end
		end
		assert(handle > 0)
		local existing_obj = HandleToObject[handle]
		if IsValid(existing_obj) then
			handle_collisions = handle_collisions + 1
			if handle_collisions == 100 then
				assert(false, "Blank map used for generation isn't empty!")
				return false, "map"
			end
			if backwards then
				return false, "collision"
			end
			if handle_collisions < 100 and classname then
				local prev_prefab = handle_to_prefab[handle]
				rm_print("Duplicated handle", handle, "\nNew object is", classname, "from", PrefabMarkers[current_prefab], "\nExisting object is", existing_obj.class, "from", PrefabMarkers[prev_prefab] or "map", "\n")
			end
			local new_handle, handle_err
			if handle - start_marker_handle > system_handles then
				while true do
					new_handle, handle_err = handle_provider(existing_obj.class, false, existing_obj.reserved_handles, true)
					if handle_err ~= "collision" then
						break
					end
				end
			end
			if new_handle then
				existing_obj.handle = new_handle
				HandleToObject[handle] = nil
				HandleToObject[new_handle] = existing_obj
			else
				rm_print("Replacing existing object", existing_obj.class, existing_obj.handle, "by", classname)
				DoneObject(existing_obj)
			end
		end
		handle_to_prefab[handle] = current_prefab
		return handle
	end
	local coll_next_idx = 1
	local coll_remap = {}
	local max_collection_idx = const.GameObjectMaxCollectionIndex
	local idx_to_coll = map.Collections
	local function collection_index_provider(idx)
		local new_idx = idx and coll_remap[idx]
		if not new_idx then
			while true do
				new_idx = coll_next_idx
				if new_idx == max_collection_idx then
					assert(false, "Max collection index reached!")
					new_idx = 0
					break
				end
				coll_next_idx = coll_next_idx + 1
				if not idx_to_coll[new_idx] then
					break
				end
			end
			if idx then
				coll_remap[idx] = new_idx
			end
		end
		return new_idx
	end
	local gsize = mw / type_tile
	local mark = 0
	local obj_to_mark = {}
	local obj_can_rem = {}
	local obj_prefab_marker = setmetatable({}, weak_keyvalues_meta)
	map.obj_prefab_marker = obj_prefab_marker
	local cache_max_size = 1024 * 1024
	local ground_offsets = {}
	local steep_slope_cos = cos(self.SteepSlope)
	local prefab_stats, object_stats, zone_stats
	local OBJS, LOAD = 1,2
	local PLACED, REMOVED = 1,2
	if debugging then
		prefab_stats = {}
		object_stats = {}
		zone_stats = {}
	end
	local function get_prefab_stat(prefab)
		local prefab_stat = prefab_stats[prefab]
		if not prefab_stat then
			prefab_stat = {0, 0, 0}
			prefab_stats[prefab] = prefab_stat
		end
		return prefab_stat
	end
	local raster_list = {}
	local prefab_features = {}
	local prefab_decors = {}
	local placed_objects = {}
	local function PlacedObject(obj)
		placed_objects[obj] = true
		placed_objects[#placed_objects + 1] = obj
		SetGameFlags(obj, gofPermanent)
	end
	if object_stats then
		local orig_placed_obj = PlacedObject
		PlacedObject = function(obj)
			local stat = object_stats[obj.class]
			if not stat then
				object_stats[obj.class] = {0, 0}
			else
				stat[PLACED] = stat[PLACED] + 1
			end
			orig_placed_obj(obj)
		end
	end
	local break_handle = debugging and debug_info.BreakOnPlaceObj or -1
	if break_handle ~= -1 then
		local orig_placed_obj = PlacedObject
		PlacedObject = function(obj)
			bp(rawget(obj, "handle") == break_handle)
			orig_placed_obj(obj)
		end
	end
	local is_hidden = empty_func
	if debugging then
		local only_prefab = PrefabMarkers[debug_info.OnlyPrefab]
		is_hidden = function(prefab, zone)
			return zone and is_zone_hidden[zone] or prefab and only_prefab and only_prefab ~= prefab
		end
	end
	
	local prefab_hash
	local prefab_defs_cache = {}
	local prefab_raster_params_cache = {}
	local prefab_placed_count = {}

	local function PlaceZonePrefab(prefab, map_pos, map, zone, mark)
		assert((prefab.revision or 0) <= revision)
		assert((prefab.version or 1) <= version)
		if not map_pos:IsValidZ() then
			local height = map:GetHeight(map_pos)
			map_pos = map_pos:SetZ(height)
		end
		local name = PrefabMarkers[prefab]
		if history then
			local zone_name = zone_info[zone].name
			AddHistory("PLACE", zone_name, map_pos, name)
		end
		local angle = rand(prefab.rotation or max_rotation) - (prefab.orientation or 0)
		if not prefab.ignore_map_angle then
			angle = angle + orientation
		end
		prefab_placed_count[name] = (prefab_placed_count[name] or 0) + 1
		local defs = prefab_defs_cache[name]
		if not defs then
			local err
			err, defs = GetPrefabDefs(name)
			if err then
				StoreErrorSource(map_pos, string.format("Prefab '%s' defs loading failed: %s", name, err))
				return
			end
			prefab_defs_cache[name] = defs
		end
		local raster_params = prefab_raster_params_cache[name]
		if not raster_params then
			raster_params = PrefabPreload(prefab)
			if not raster_params then
				StoreErrorSource(map_pos, string.format("Prefab '%s' pre-loading failed!", name))
				return
			end
			prefab_raster_params_cache[name] = raster_params
		end
		raster_params = table.copy(raster_params)
		local place_params = {
			raster_params = raster_params,
			defs = defs,
			dont_change_terrain = true,
			allow_outsiders = true,
			ground_offsets = ground_offsets,
			max_slope_cos = prefab.delete_on_steep_slope and steep_slope_cos or nil,
		}
		local err, objs = PlacePrefab(map, name, map_pos, angle, nil, place_params)
		if #objs == 0 then
			return
		end
		local prefab_marker
		local col_fade_min, col_fade_max = {}, {}
		for _, obj in ipairs(objs) do
			local class = obj.class
			if class == "PrefabMarker" then
				if prefab_marker then
					rm_print("Multiple prefab markers found in prefab", name)
				else
					prefab_marker = obj
					prefab_marker.zone = zone
				end
			elseif class == "PrefabFeatureMarker" then
				prefab_features[#prefab_features + 1] = obj
			elseif class == "PrefabDecorMarker" then
				prefab_decors[#prefab_decors + 1] = obj
			end
			if obj ~= prefab_marker and IsValidPos(obj) and IsOutsider(obj) then
				DoneObject(obj)
			else
				PlacedObject(obj)
				local col_idx = GetCollectionIndex(obj)
				if col_idx ~= 0 then
					local fade_min, fade_max = GetFadeDistances(obj)
					local col_min, col_max = col_fade_min[col_idx], col_fade_max[col_idx]
					if col_min ~= -1 and (not col_min or (fade_min == -1 or fade_min > col_min) or (fade_min == col_min and (fade_max == -1 or fade_max > col_max))) then
						col_fade_min[col_idx] = fade_min
						col_fade_max[col_idx] = fade_max
					end
				end
			end
		end
		if next(col_fade_min) then
			for _, obj in ipairs(objs) do
				if IsValid(obj) then
					local col_idx = GetCollectionIndex(obj)
					if col_idx ~= 0 then
						SetCustomFadeDistance(obj, col_fade_min[col_idx], col_fade_max[col_idx])
					end
				end
			end
		end
		local can_be_removed = ZoneAllowsRemoval(zone)
		for _, obj in ipairs(objs) do
			if can_be_removed and not obj.__ancestors.PrefabObj then
				obj_can_rem[obj] = true
			end
			obj_prefab_marker[obj] = prefab_marker
		end
		local hide = is_hidden(prefab, zone)
		if hide then
			for _, obj in ipairs(objs) do
				if IsValid(obj) then
					SetOpacity(obj, 0)
				end
			end
		end
		if mark then
			for _, obj in ipairs(objs) do
				obj_to_mark[obj] = mark
			end
			if not prefab_marker then
				rm_print("No prefab marker found in prefab", name)
			elseif not hide then
				prefab_marker.apply_pos = map_pos
				prefab_marker.place_mark = mark
				local mx, my, mz = map_pos:xyz()
				local radius = prefab.max_radius * type_tile
				local bbox = box(mx - radius, my - radius, 0, mx + radius, my + radius, 0)
				local zinfo = zone_info[zone]
				local height_op = prefab.height_op ~= '!' and zinfo.height_op or prefab.height_op
				local height_offset = height_op == '+' and 0 or height_op == '=' and mz or nil
				raster_params.place_idx = mark
				raster_params.height_op = height_op
				raster_params.clamp_distortion = zinfo.clamp_distortion
				--raster_params.height_offset = height_offset
				raster_params.prefab_marker = prefab_marker
				raster_list[#raster_list + 1] = {raster_params, prefab, bbox}
			end
		end
		if prefab_marker then
			prefab_marker:AssignSpawnedObjects(objs)
			if not hide and not IsCloser2D(map_pos, prefab_marker:GetCaptureCenter(), work_step) then
				StoreErrorSource(prefab_marker, "Prefab placement position error")
			end
		end
		if zone_stats then
			zone_stats[zone] = (zone_stats[zone] or 0) + 1
		end
		return objs
	end
	local function prefab_list_sort(a, b)
		if a.zone ~= b.zone then
			return zone_info[a.zone].place < zone_info[b.zone].place
		end
		local play_area_a = a.prefab.play_area or 0
		local play_area_b = b.prefab.play_area or 0
		if play_area_a ~= play_area_b then
			return play_area_a < play_area_b
		end
		local objs_a = a.prefab.obj_count or 0
		local objs_b = b.prefab.obj_count or 0
		if objs_a ~= objs_b then
			return objs_a < objs_b
		end
		return PrefabMarkers[a.prefab] < PrefabMarkers[b.prefab]
	end
	
	local next_mark = 1
	local function Proc_PlacePrefabs()
		table.sort(prefabs_list, prefab_list_sort)
		map:SuspendPassEdits("Proc_PlacePrefabs")
		for i=1,#prefabs_list do
			local info = prefabs_list[i]
			if PlaceZonePrefab(info.prefab, info.map_pos, map, info.zone, next_mark) then
				next_mark = next_mark + 1
			end
		end
		map:ResumePassEdits("Proc_PlacePrefabs")
	end
	
	local function Proc_PlaceDecors()
		local min_prefab_radius = PrefabDimensions.MinRadius
		local x, y = 0, 0
		local function prefab_weight_decor(prefab)
			local weight = prefab_weight_play(prefab)
			local rweight = MulDivRound(weight, prefab.max_radius, min_prefab_radius)
			local sweight = similar_weight(prefab, x, y)
			return rweight + MulDivRound(rweight, sweight, gw_def)
		end
		local decor_grid = new_grid(8)
		local obstruct_grid = new_grid(8)
		for _, pinfo in ipairs(prefabs_list) do
			if zone_info[pinfo.zone].decor_obstruct then
				GridCircleSet(obstruct_grid, grid_scale, pinfo.pos, pinfo.prefab.max_radius / work_ratio)
			end
		end
		for i=1,self.DecorationPasses do
			local decors_to_apply = prefab_decors
			if #decors_to_apply == 0 then
				break
			end
			prefab_decors = {}
			local count = MulDivRound(#decors_to_apply, self.DecorationRatio, 100)
			while count > 0 do
				local decor, idx = trand(decors_to_apply)
				if not decor then
					break
				end
				table.remove(decors_to_apply, idx)
				local prefabs = IsValid(decor) and decor:GetMatchingMarkers(revision, version) or ""
				while #prefabs > 0 do
					local mx, my = decor:GetVisualPosXYZ()
					local zone_radius = decor.DecorRadius
					local result, min, max = GridCircleMinMax(obstruct_grid, mx, my, zone_radius, work_step)
					if max ~= 0 then
						break
					end
					local prefab, idx = trand(prefabs, prefab_weight_decor)
					if not prefab then
						break
					end
					local obstructed
					local result, min, max = GridCircleMinMax(decor_grid, mx, my, zone_radius, work_step)
					if max ~= 0 then
						table.remove(prefabs, idx)
						obstructed = true
					end
					if not obstructed then
						local prefab_radius = prefab.max_radius * type_tile
						local max_offset = Max(0, zone_radius - prefab_radius)
						local dx, dy = RotateRadius(rand(max_offset), rand(max_rotation), point20, true)
						local pos = point(mx + dx, my + dy)
						if PlaceZonePrefab(prefab, pos, map, ZONE_DECOR, next_mark) then
							decor.DecorTestPrefab = PrefabMarkers[prefab]
							prefabs_count[prefab] = (prefabs_count[prefab] or 0)+ 1
							x, y = mx / work_step, my / work_step
							similar_mark(prefab, x, y)
							next_mark = next_mark + 1
							count = count - 1
							if prefab.decor_obstruct then
								GridCircleSet(obstruct_grid, grid_scale, pos, prefab_radius, 0, work_step)
							end
							GridCircleSet(decor_grid, grid_scale, pos, prefab_radius, 0, work_step)
							break
						end
					end
				end
			end
		end
		GridOpFree(obstruct_grid)
		GridOpFree(decor_grid)
	end
	
	local mark_grid, overlap_grid, bx_changes

	local function apply_terrain(mode)
		mark_grid = new_grid(16)
		overlap_grid = debugging and new_grid(16) or nil
		bx_changes = box()
		
		local mark_only = mode == "mark only"
		local skip_orphaned = mode == "skip orphaned"

		local common_params = {
			place_grid = mark_grid,
			overlap_grid = overlap_grid,
			dither_seed = rand(),
			height_max = self.MaxMapHeight,
			height_min = self.MinMapHeight,
			invalid_types = all_types,
			mark_only = mark_only,
		}
		local params_meta = {__index = common_params}
		local prefab_cache = {}
		local cache_info = {}
		local current_memory = 0
		local peak_memory = 0
		local map_divs = const.PrefabRasterParallelDiv
		local tasks_count = map_divs * map_divs
		
		local function FreeCache(prefab)
			local cache = prefab_cache[prefab]
			if not cache then
				assert(false, "Missing cache")
				return
			end
			local data = cache.__index
			GridOpFree(data.height_grid)
			GridOpFree(data.type_grid)
			GridOpFree(data.mask_grid)
			prefab_cache[prefab] = nil
			current_memory = current_memory - (prefab.required_memory or 0)
			assert(current_memory >= 0, "Wrong memory estimation")
		end
		local function LoadCache(prefab)
			local cache, ignore_memory_limits
			while true do
				cache = prefab_cache[prefab]
				if cache then
					break
				elseif cache == false then -- load error
					return
				end
				local required_memory = prefab.required_memory or 0
				if ignore_memory_limits or current_memory + required_memory <= raster_cache_memory then
					local data = PrefabPreload(prefab, params_meta)
					cache = data and {__index = data} or false
					if cache then
						current_memory = current_memory + required_memory
						peak_memory = Max(peak_memory, current_memory)
					end
					prefab_cache[prefab] = cache
					break
				end
				local min_prefab
				local min_required_memory = max_int
				local locked = 0
				for i=1,#cache_info do
					local prefab_i = cache_info[i]
					if prefab_cache[prefab_i] then
						local required_memory_i = prefab_i.required_memory or 0
						if min_required_memory > required_memory_i then
							if cache_info[prefab_i].locks == 0 then
								min_prefab = prefab_i
								min_required_memory = required_memory_i
							else
								locked = locked + 1
							end
						end
					end
				end
				if min_prefab then
					FreeCache(min_prefab)
				elseif locked > 0 then
					WaitMsg("PrefabCacheUnloaded")
				else
					rm_print("Unable to free enough memory for rasterization!")
					ignore_memory_limits = true
				end
			end
			if not cache then
				return
			end
			local info = cache_info[prefab]
			assert(info, "Load cache error")
			if info then
				info.locks = info.locks + 1
			end
			return cache
		end
		local function UnloadCache(prefab)
			local info = cache_info[prefab]
			if not info or info.locks <= 0 or info.count <= 0 then
				assert(false, "Unload cache error")
				return
			end
			info.locks = info.locks - 1
			info.count = info.count - 1
			Msg("PrefabCacheUnloaded")
			if info.count ~= 0 then
				return
			end
			assert(info.locks == 0, "Invalid lock count")
			FreeCache(prefab)
		end
	
		local gen_thread = CurrentThread()
		local waiting = {}
		local thread_idx = 0
		local outside = const.irOutside
		local y0 = 0
		if not mark_only then
			terrain.ClearTypeRestore(map)
			terrain.ClearHeightRestore(map)
		end
		for y=1,map_divs do
			local y1 = MulDivRound(mh, y, map_divs)
			assert(y1 % type_tile == 0)
			local x0 = 0
			for x=1,map_divs do
				local x1 = MulDivRound(mw, x, map_divs)
				assert(x1 % type_tile == 0)
				local mbox = box(x0, y0, 0, x1, y1, 0)
				for i=1,#raster_list do
					local params, prefab, bbox = unpack(raster_list[i])
					if bbox and bbox:Intersect2D(mbox) ~= outside then
						local info = cache_info[prefab]
						if not info then
							info = {
								count = 1,
								locks = 0,
							}
							cache_info[prefab] = info
							cache_info[#cache_info + 1] = prefab
						else
							info.count = info.count + 1
						end
					end
				end

				local function apply_prefab_terrains(skip_orphaned)
					for i=1,#raster_list do
						local params, prefab, bbox = unpack(raster_list[i])
						local orphaned = skip_orphaned and params.prefab_marker.orphaned
						if not orphaned and bbox and bbox:Intersect2D(mbox) ~= outside then
							local cache = LoadCache(prefab)
							if cache then
								setmetatable(params, cache)
								local err, ibox = AsyncGridSetTerrain(params, mbox)
								if err then
									rm_print("Failed to rasterize prefab", PrefabMarkers[prefab], err)
								elseif ibox then
									bx_changes = Extend(bx_changes, ibox)
								end
								UnloadCache(prefab)
							end
						end
					end
					waiting[CurrentThread()] = nil
					Wakeup(gen_thread)
				end

				if tasks_count == 1 then
					-- NOTE: for easier debugging with const.PrefabRasterParallelDiv=1 to get rid of parallelism
					apply_prefab_terrains(skip_orphaned)
				else
					local thread = CreateRealTimeThread(apply_prefab_terrains, skip_orphaned)
					thread_idx = thread_idx + 1
					waiting[thread] = thread_idx
				end
				x0 = x1
			end
			y0 = y1
		end
		while next(waiting) do
			WaitWakeup(1000)
			for thread in pairs(waiting) do
				if not IsValidThread(thread) then
					waiting[thread] = nil
				end
			end
		end
		if not mark_only then
			raster_list = nil
		end

		if overlap_grid then
			local _, max = GridMinMax(overlap_grid)
			local all = GridCount(overlap_grid, 0, max_int)
			local overlap = GridCount(overlap_grid, 1, max_int)
			debug_info.OverlapMax = max
			debug_info.OverlapPct = MulDivRound(100, overlap, all)
		end
		debug_info.RasterCacheMemory = peak_memory
	end

	local function Proc_ApplyTerrainMarkOnly()
		apply_terrain("mark only")
	end

	local remove_object = DoneObject

	if mark_removed_objects then
		remove_object = function(obj)
			obj:SetColorModifier(red)
			obj:SetOpacity(60)
		end
	end

	if object_stats then
		local orig_remove_object = remove_object
		remove_object = function(obj)
			if obj_to_mark[obj] then
				local stat = object_stats[obj.class]
				stat[REMOVED] = stat[REMOVED] + 1
			end
			orig_remove_object(obj)
		end
	end

	local removed_cols = {}

	local function remove_overlapping_object(obj)
		local current_mark = GridGetMark(mark_grid, obj)
		if current_mark == 0 or not placed_objects[obj] then
			return
		end
		local mark = obj_can_rem[obj] and obj_to_mark[obj]
		if mark and mark ~= current_mark then
			-- object from another prefab
			local coll = GetCollectionIndex(obj)
			if coll ~= 0 then
				removed_cols[coll] = true
			end
			remove_object(obj)
		end
	end

	local function Proc_RemoveOverlappedObjects()
		map:MapForEach(bx_changes, "attached", false, remove_overlapping_object)
		for _, obj in ipairs(placed_objects) do
			if IsValid(obj) then
				if obj_can_rem[obj] and IsValidPos(obj) then
					local coll = GetCollectionIndex(obj)
					if coll ~= 0 and removed_cols[coll] then
						remove_object(obj)
					end
				end
			end
		end
		removed_cols = nil

		for _, obj in ipairs(placed_objects) do
			if IsValid(obj) and IsKindOf(obj, "PrefabMarker") then
				if #obj.spawned_objects > 1 then
					for idx, pm_obj in ripairs(obj.spawned_objects) do
						if not IsValid(pm_obj) or DeletedCObjects[pm_obj] then
							assert(not IsValid(pm_obj) and DeletedCObjects[pm_obj])
							table.remove(obj.spawned_objects, idx)
						end
					end
					if table.icount(obj.spawned_objects) == 1 then
						obj.spawned_objects = false
						obj.orphaned = true
					end
				end
			end
		end
	end

	local function adjust_ground_offset(obj)
		local current_mark = GridGetMark(mark_grid, obj)
		if current_mark == 0 then
			-- existing map object outside the prefab zone
			ClearCachedZ(obj)
			return
		end
		if not placed_objects[obj] then
			-- ignore existing map object inside the prefab zone
			return
		end
		if not IsValidZ(obj) then
			ClearCachedZ(obj)
			return
		end
		local dz = rawget(obj, "GroundOffset") or ground_offsets[obj] or default_offset
		if dz == default_offset then
			-- missing ground offset information
			return
		end
		local x, y = GetVisualPosXYZ(obj)
		local z = map:GetHeight(x, y) + dz
		SetPos(obj, x, y, z)
	end

	-- NOTE:	sadly terrain slope is not yet available prior placing the prefab(as with biomes)
	--			so we need extra step for removing objects on steep slopes
	local function delete_on_steep_slope(obj)
		local prefab_marker = obj_prefab_marker[obj]
		if not prefab_marker then
			-- only objects from prefabs can be deleted on steep slope, e.g. AsteroidSkirt survives
			return
		end
		if obj == prefab_marker or not prefab_marker:GetProperty("DeleteOnSteepSlope") then
			return
		end

		local normal = terrain.GetTerrainNormal(map, obj)
		if normal:z() < steep_slope_cos then
			local coll = GetCollectionIndex(obj)
			assert(coll == 0, "Consider propagating Steep Slope removal for the whole collection!")
			remove_object(obj)
		end
	end
	
	local function Proc_ApplyTerrain()
		--apply_terrain("skip orphaned")
		apply_terrain()
	end
	
	local function Proc_AdjustObjects()
		--DbgAddTerrainRect(bx_changes, red)
		map:MapForEach(bx_changes, "attached", false, adjust_ground_offset)
		if steep_slope_cos then
			map:MapForEach(bx_changes, "attached", false, delete_on_steep_slope)
		end
		for _, obj in ipairs(placed_objects) do
			if IsValid(obj) and obj.__ancestors.Object then
				obj:PostLoad()
			end
		end
	end

	local function GenMarkerObj(map, classdef, map_pos, lua_obj, debug_id)
		AddObjList(classdef, map_pos, debug_id)
		lua_obj = lua_obj or {}
		lua_obj.handle = handle_provider(false, false, classdef.reserved_handles)
		local obj = classdef:new(lua_obj, map)
		SetPos(obj, map_pos)
		PlacedObject(obj)
		return obj
	end
	
	----

	ProcInvoke("FindPrefabPos",    Proc_FindPrefabPos)
	ProcInvoke("PlacePrefabs",     Proc_PlacePrefabs)
	ProcInvoke("PlaceDecors",      Proc_PlaceDecors)
	
	for tag, sgrid in pairs(similar_grids) do
		--GridSave(string.format("grids/%s.jpg", tag),sgrid)
		GridOpFree(sgrid)
	end
	similar_grids = false
	
	ProcInvoke("ApplyTerrainMarkOnly",	Proc_ApplyTerrainMarkOnly)
	ProcInvoke("ApplyTerrain",			Proc_RemoveOverlappedObjects)
	ProcInvoke("ApplyTerrain",			Proc_ApplyTerrain)
	ProcInvoke("AdjustObjects",			Proc_AdjustObjects, true)
	
	self:OnGenerateLogic{
		map = map,
		mapdata = map.mapdata,
		new_grid = new_grid,
		ProcInvoke = ProcInvoke,
		GenMarkerObj = GenMarkerObj,
		PlaceZonePrefab = PlaceZonePrefab,
		GetPlayableArea = GetPlayableArea,
		FixTag = FixTag,
		rhelpers = {rand, rrand, trand, crand, grand},
		prefabs_count = prefabs_count,
		prefab_features = prefab_features,
		prefab_weight_repeat_other = prefab_weight_repeat_other,
		prefab_filter_type = prefab_filter_type,
		debug_info = debug_info,
		rm_print = rm_print,
		history = history,
		AddHistory = AddHistory,
		is_zone_hidden = is_zone_hidden,
		type_grid = type_grid,
		gen_zone = gen_zone,
		gen_area_unscaled = gen_area_unscaled,
	}

	type_grid:free()

	if not debugging then
		GridOpFree(mark_grid)
		mark_grid = false
	end
	debug_info.PlaceGrid = mark_grid
	debug_info.PlayRatioEstimate = MulDivRound(100, curr_play_area, gen_area)
	
	terrain.InvalidateHeight(map, bx_changes)
	terrain.InvalidateType(map, bx_changes)
	terrain.RebuildPassability(map, bx_changes)
	
	map:MapForEach("map", "PrefabObj", function(obj)
		if obj.leave_on_map then
			return
		elseif developer then
			obj:ClearGameFlags(gofPermanent)
		else
			DoneObject(obj)
		end
	end)
	
	self:OnGenerateEnd()
	
	local generation_hash = xxhash(rand(), prefab_hash, map.mapdata.terrain_hash, map.mapdata.NetHash)
	if not self.GenerationHash then
		self.GenerationHash = generation_hash
		self.LuaRevision = LuaRevision
		self.AssetsRevision = AssetsRevision
	elseif self.GenerationHash ~= generation_hash and not self.no_recovery then
		rm_print("Resulting map may be different from the previous generation!")
		if debugging then
			self.recovery_needed = self.LuaRevision ~= LuaRevision or self.AssetsRevision ~= AssetsRevision
		end
	end
	
	if not debug_info.CreateBlankMap then
		local props = RandomMapProps(self)
		local gen_holder = GenMarkerObj(map, RandomMapGeneratorHolder, point20)
		gen_holder:SetProperties(props)
	end
	
	if prefab_stats then
		local function DbgGetStats_Prefab()
			local list = {}
			for prefab, count in pairs(prefabs_count) do
				local name = PrefabMarkers[prefab]
				local w, h = prefab.size:xy()
				local area = MulDivRound(w, h, guim * guim)
				local stat = prefab_stats[prefab] or empty_table
				list[#list + 1] = {
					prefab = prefab,
					name = name,
					count = count,
					objs = stat[OBJS] or 0,
					load = stat[LOAD] or 0,
					size = sqrt(area)
				}
			end
			table.sort(list, function(a, b)
				return a.count > b.count or a.count == b.count and a.name < b.name
			end)
			
			local fmts = "%33s | %4s | %5s | %5s | %3s |"
			local fmtn = "%33s | %4d | %5d | %5d | %3d |"
			local hlist = {
				string.format(fmts, "NAME", "SIZE", "OBJS", "LOAD", "NUM"),
				string.format(fmts, "",        "m",     "",   "ms",    ""),
			}
			for i=1,#list do
				local stat = list[i]
				hlist[#hlist + 1] = string.format(fmtn, stat.name, stat.size, stat.objs, stat.load, stat.count)
			end
			return table.concat(hlist, '\n')
		end
	
		debug_info.PrefabStats = prefab_stats and DbgGetStats_Prefab()
		
		local function DbgGetStats_Zone()
			local list = {}
			for zone, count in pairs(zone_stats) do
				list[#list + 1] = {name = zone_info[zone].name, count = count}	
			end
			table.sort(list, function(a, b)
				return a.count > b.count or a.count == b.count and a.name < b.name
			end)
			local fmt = "%15s | %5s |"
			local hlist = {
				string.format(fmt, "ZONE", "COUNT"),
				string.format(fmt, "",          ""),
			}
			for i=1,#list do
				local stat = list[i]
				hlist[#hlist + 1] = string.format(fmt, stat.name, stat.count)
			end
			return table.concat(hlist, '\n')
		end
		debug_info.ZoneStats = zone_stats and DbgGetStats_Zone()
		
		local function DbgGetStats_Object()
			local list = {}
			local total_count = 0
			for class, stat in pairs(object_stats) do
				local placed = stat[PLACED]
				total_count = total_count + placed
				list[#list + 1] = {
					class = class,
					placed = placed,
					removed = stat[REMOVED],
				}
			end
			table.sortby_field_descending(list, "placed")
			local fmt = "%30s | %7s | %3s | %7s |"
			local hlist = {
				string.format(fmt, "NAME", "PLACED", "PCT", "REMOVED"),
				string.format(fmt,     "",       "",   "%",        ""),
			}
			for i=1,#list do
				local stat = list[i]
				local pct = MulDivRound(100, stat.placed, total_count)
				hlist[#hlist + 1] = string.format(fmt, stat.class, stat.placed, pct, stat.removed)
			end
			return table.concat(hlist, '\n')
		end
		debug_info.ObjectStats = object_stats and DbgGetStats_Object()
		
		local function DbgGetStats_Markers()
			local fmt0 = "%25s | %4s | %4s | %s"
			local entries = {
				string.format(fmt0, "NAME", "X", "Y", "ID"),
				string.format(fmt0, "", "m", "m", ""),
			}
			local fmt = "%25s | %4d | %4d | %s"
			for _, entry in ipairs(obj_loc_list) do
				local class, hash, x, y = unpack(entry)
				entries[#entries + 1] = string.format(fmt, class, x/guim, y/guim, hash)
			end
			return table.concat(entries, '\n')
		end
		debug_info.MarkerStats = DbgGetStats_Markers()
		
		local function DbgGetStats_Features()
			local feature_stats = {}
			for i=1,#prefab_features do
				local marker = prefab_features[i]
				if IsValid(marker) then
					local x, y = marker:GetVisualPosXYZ()
					feature_stats[#feature_stats + 1] = {
						pos = point(x, y),
						type = marker.FeatureType,
						radius = marker.FeatureRadius,
					}
				end
			end
			return feature_stats
		end
		debug_info.FeatureStats = DbgGetStats_Features()
		
		local prefabs = table.keys(prefab_placed_count)
		table.sort(prefabs, function(a, b) return prefab_placed_count[a] > prefab_placed_count[b] end)
		local total_prefabs = 0
		for _, prefab in ipairs(prefabs) do
			local count = prefab_placed_count[prefab]
			total_prefabs = total_prefabs + count
			AddHistory("PREFABS", string.format("%s: %d", prefab, count))
		end
		AddHistory("PREFABS", string.format("Total Prefabs Placed: %d", total_prefabs))

		if #history > 0 then
			local rand_list_file = "History_" .. abs(self.GenerationHash) .. "_" .. os.date("%y_%m_%d_%H_%M_%S") .. ".txt"
			AsyncStringToFile(rand_list_file, history)
		end
	end
end

function PrefabMarker:IsSpawnedObject(obj)
	return not not table.find_value(self.spawned_objects, obj)
end

function GetPrefabSpawner(obj)
	return obj and obj:GetMap():MapGetFirst(true, "PrefabMarker", function(prefab_marker)
		if prefab_marker:IsSpawnedObject(obj) then
			return true
		end
	end)
end

function FindPrefabSpawner(objs)
	for _, obj in ipairs(objs) do
		local spawner = GetPrefabSpawner(obj)
		if spawner then
			return spawner
		end
	end
end

----

DefineClass.RandomMapPreset = {
	__parents = { "RandomMapGenerator", "Preset" },

	properties = {
		{ category = "Types", id = "Type1",			name = "Prefab Type Black",	editor = "dropdownlist",	default = "",	items = function() return ListToCombo(PrefabTypes, "") end, help = "Type of the prefabs to use in the black mixing zone" },
		{ category = "Types", id = "TypeWeight1",	name = "Type Black Weight",	editor = "number",			default = 50,	min = 1, max = 100, slider = true, help = "Controls the type mixing" },
		{ category = "Types", id = "Type2",			name = "Prefab Type White",	editor = "dropdownlist",	default = "",	items = function() return ListToCombo(PrefabTypes, "") end, help = "Type of the prefabs to use in the white mixing zone" },
		{ category = "Types", id = "TypeWeight2",	name = "Type White Weight",	editor = "number",			default = 50,	min = 1, max = 100, slider = true, help = "Controls the type mixing" },
		
		{ category = "Map",   id = "SteepSlope",    name = "Steep Slope",       editor = "number",      	default = 0, slider = true, min = 0, max = 90 * 60, scale = "deg", help = "Slope threshold to start deleting objects marked to be removed on steep slopes" },
	},

	StoreAsTable = false,
	GlobalMap = "RandomMapPresets",
	EditorMenubarName = "Random map presets",
	EditorCustomActions = {
		{
			Name = "Randomize Seed",
			FuncName = "ActionRandSeed",
			Shortcut = "Ctrl-R",
			Icon = "CommonAssets/UI/Ged/preview.tga",
		},
		{
			Name = "Update Editor",
			FuncName = "ActionUpdate",
			Shortcut = "Ctrl-Space",
			Icon = "CommonAssets/UI/Ged/preview.tga",
		},
		{
			Name = "Generate Map",
			FuncName = "ActionGenerate",
			Shortcut = "Ctrl-G",
			Icon = "CommonAssets/UI/Ged/play.tga",
		},
		{
			Name = "Import Current",
			FuncName = "ActionImport",
			Shortcut = "Ctrl-I",
			Icon = "CommonAssets/UI/Ged/preview.tga",
		},
		{
			Name = "Revert Changes",
			FuncName = "ActionRevertChanges",
			Icon = "CommonAssets/UI/Ged/preview.tga",
		},
	},
}

for _, prop in ipairs(RandomMapGenerator.properties) do
	if prop.category == "Recovery" then
		table.insert(RandomMapPreset.properties, { id = prop.id, default = prop.default, no_edit = true, dont_save = true })
	end
end

function RandomMapPreset:SortPresets()
end

function RandomMapGenerator:OnGenerateStart()
	if self.MissionParams then
		assert(g_CurrentMissionParams == false)
		g_CurrentMissionParams = self.MissionParams
		GenerateRocketCargo()
	end
end

function RandomMapGenerator:OnGenerateEnd()
	for _, meta in ipairs(self.properties) do
		local disaster = meta.category == "Disasters" and self:GetProperty(meta.id) or ""
		if disaster ~= "" then
			g_DisastersSettings = g_DisastersSettings or {}
			g_DisastersSettings[meta.id] = disaster
		end
	end
end

function RandomMapGenerator:OnGenerateLogic(env)
	local map = env.map
	local new_grid = env.new_grid
	local GenMarkerObj = env.GenMarkerObj
	local ProcInvoke = env.ProcInvoke
	local PlaceZonePrefab = env.PlaceZonePrefab
	local GetPlayableArea = env.GetPlayableArea
	local FixTag = env.FixTag
	local rand, rrand, trand, crand, grand = table.unpack(env.rhelpers)
	local play_zone = env.play_zone
	local prefab_features = env.prefab_features
	local prefab_weight_repeat_other = env.prefab_weight_repeat_other
	local prefab_filter_type = env.prefab_filter_type
	local prefabs_count = env.prefabs_count
	local debug_info = env.debug_info
	local rm_print = env.rm_print
	local history = env.history
	local AddHistory = env.AddHistory
	local is_zone_hidden = env.is_zone_hidden
	local type_grid = env.type_grid
	local gen_zone = env.gen_zone
	local gen_area_unscaled = env.gen_area_unscaled
	
	local debugging = self.debugging
	
	local IsCloser2D = IsCloser2D
	local MulDivRound = MulDivRound
	local empty_table = empty_table
	local SetOpacity = CObject.SetOpacity
	local g_Classes = g_Classes
	local grid_scale = 1
	local cluster_categories = { "Big", "Small" }
	local breakthrough_anomalies_count = self.AnomBreakthroughCount
	
	local play_area_result, play_zone
	local function Proc_ResolveBuildable()
		local invalid_mask = GridDest(gen_zone)
		GridNot(gen_zone, invalid_mask)

		RefreshBuildableGrid(map)
		if map.buildable.z_grid then
			MaskBuildableGrid(map, map.buildable.z_grid, invalid_mask, buildUnbuildableZ())
		end
		if self.init_mysteries then
			local colony = self.init_mysteries
			self.init_mysteries = false
			colony:InitMysteries()
		end

		local height_grid_result = new_grid(32)
		terrain.GetHeightGrid(map, height_grid_result, work_step)
		play_area_result, play_zone = GetPlayableArea(height_grid_result, map.mapdata.PassBorder or 0, invalid_mask)
		invalid_mask:free()

		local minh, maxh = GridMinMax(height_grid_result, play_zone, 1, false)
		if not debugging then
			GridOpFree(height_grid_result)
			height_grid_result = false
		end
		map.MapLowestZ = minh
		map.MapHighestZ = maxh
		debug_info.HeightMapResult = height_grid_result
		debug_info.PlayRatioResult = MulDivRound(100, play_area_result, gen_area_unscaled)
	end
	
	local function Proc_PlaceColdAreas()
		local count = self.ColdAreaChance > 0 and self.ColdAreaCount or 0
		if count == 0 then
			return
		end
		local feature_type = self.ColdFeatureType
		local feature_radius_pct = self.ColdFeatureRadius
		local cold_zone = GridDest(play_zone)
		GridMask(play_zone, cold_zone, self.ColdAreaMargin + 1, max_int, work_step)
		while count > 0 and crand(self.ColdAreaChance) do
			local max_radius = self.ColdAreaSize.to / work_step
			cold_zone = cold_zone or play_zone:clone()
			local pos = grand(cold_zone)
			if not pos then
				break
			end
			local size = rrand(self.ColdAreaSize)
			GridCircleSet(cold_zone, 0, pos, max_radius + size / work_step)
			local map_pos = pos * work_step
			GenMarkerObj(map, ColdArea, map_pos, {Range = size})
			if feature_type ~= "" and feature_radius_pct > 0 then
				local feature_radius = MulDivRound(size, feature_radius_pct, 100)
				local marker = GenMarkerObj(map, PrefabFeatureMarker, map_pos, {FeatureRadius = feature_radius, FeatureType = feature_type})
				prefab_features[#prefab_features + 1] = marker
			end
			count = count - 1
		end
		GridOpFree(cold_zone)
	end
	
	local dep_to_spawn = {}
	local anomaly_info = {
		--anomalies that trigger a specific sequence action
		Event = {
			list = {},
			count = rrand(self.AnomEventCount) + rrand(self.BonusCountEvent),
			max_count = self.AnomEventCount.to + self.BonusCountEvent.to,
			deep_chance = self.DeepAnomEventChance,
		},
		--anomalies that unlock technologies for researching
		TechUnlock = {
			list = {},
			count = rrand(self.AnomTechUnlockCount),
			max_count = self.AnomTechUnlockCount.to,
			deep_chance = self.DeepAnomTechUnlockChance,
		},
		--anomalies that grant the player a technology (auto-researching it)
		FreeTech = {
			list = {},
			count = rrand(self.AnomFreeTechCount) + rrand(self.BonusCountFreeTech),
			max_count = self.AnomFreeTechCount.to + self.BonusCountFreeTech.to,
			deep_chance = self.DeepAnomFreeTechChance,
		},
		--anomalies that unlock a breakthrough technology
		Breakthrough = {
			list = {},
			count = breakthrough_anomalies_count + rrand(self.BonusCountBreakthrough),
			max_count = breakthrough_anomalies_count + self.BonusCountBreakthrough.to,
			deep_chance = self.DeepAnomBreakthroughChance,
		},
	}
	
	local effect_deps_info
	do
		local research_meta = self:GetPropertyMetadata("ResearchEffectCount")
		effect_deps_info =
		{
			BeautyEffectDeposit = { min = 0, max = self.BeautyEffectMaxCount },
			ResearchEffectDeposit = { min = self.ResearchEffectCount, max = research_meta.max },
		}
	end
	
	local dep_layers = {
		surf = { },
		subs = { },
		terr = { },
	}
	local cluster_info = {}
	----
	local anomaly_types = table.keys(anomaly_info, true)
	local function Proc_PlaceAnomalies()
		local features_ratio = self.FeaturesRatio
		local deposit_res = GetDepositResourcesList(self)
		local res_info = self:GetProperty("ResInfo") or GenerateResourceInfo(rrand, rm_print, cluster_categories, deposit_res, self)

		local max_anom_dist = self.MaxClustAnomDist / work_step
		local clust_margin = self.ClusterMargin / work_step
		local clust_zone = GridDest(play_zone)
		GridMask(play_zone, clust_zone, self.DepBorderSurf / work_step + 1, max_int, 1)
		local function clust_cat_weight(ccat)
			return ccat.count - #ccat.clusters
		end
		
		do
			local function RegisterDepositLayer(layer, res, zone, repulse_same, repulse_layer, repulse_all, border, cluster_spacing)
				cluster_spacing = (cluster_spacing and cluster_spacing > 0) and cluster_spacing or repulse_same
				local cat_info = dep_layers[layer]
				assert(cat_info)
				assert(not cat_info[res])
				assert((repulse_same % work_step) == 0, res .. " repulse same " .. repulse_same .. " must be divisible by " .. work_step)
				assert((repulse_layer % work_step) == 0, res .. " repulse layer " .. repulse_layer .. " must be divisible by " .. work_step)
				assert((repulse_all % work_step) == 0, res .. " repulse all " .. repulse_all .. " must be divisible by " .. work_step)
				local resource_zone = GridDest(zone)
				GridMask(zone, resource_zone, border / work_step + 1, max_int, 1)

				cat_info[res] = {
					resource = res,
					zone = resource_zone,
					repulse_same    = repulse_same / work_step,
					repulse_layer   = repulse_layer / work_step,
					repulse_all     = repulse_all    / work_step,
					cluster_spacing = cluster_spacing / work_step,
				}
			end
			
			local borders = {
				surf = self.DepBorderSurf,
				subs = self.DepBorderSubs,
				terr = self.DepBorderTerr,
			}

			local function GetMaskedTerrainTypeZone(base_zone, terrain_zone)
				local ttype = GetTerrainTextureIndex(terrain_zone)
				if ttype then
					local zone = GridDest(type_grid)
					GridMask(type_grid, zone, ttype)
					GridMulDivAdd(zone, base_zone, 1, 0)
					return zone
				else
					return base_zone
				end
			end

			local zones = {
				surf = play_zone,
				subs = GetMaskedTerrainTypeZone(play_zone, self.TerrainZoneMaskSubs),
				terr = play_zone,
			}

			local res_presets = Presets.ResourcePreset.Default
			for res, r_info in pairs(res_info) do
				local preset = table.find_value(res_presets, "id", r_info.preset_name)
				local spacing = preset.ClusterSpacing or preset.RepulseSame

				for layer in pairs(dep_layers) do
					if r_info[layer].count > 0 then
						local zone = zones[layer]
						local border = borders[layer]
						RegisterDepositLayer(layer, res, zone, preset.RepulseSame, preset.RepulseSameLayer, preset.RepulseAll, border, preset.ClusterSpacing)
					end
				end
			end

			local anomaly_border = (self.DepBorderAnomaly and self.DepBorderAnomaly ~= max_border) and self.DepBorderAnomaly or self.DepBorderSubs
			RegisterDepositLayer("subs", "Anomaly", play_zone, self.AnomalySpacing, self.AnomalyRepulseSubs, self.AnomalyRepulseAll, anomaly_border)

			local effects_border = (self.DepBorderEffects and self.DepBorderEffects ~= max_border) and self.DepBorderEffects or self.DepBorderSurf
			RegisterDepositLayer("surf", "Effects", play_zone, self.EffectDepSpacing, self.EffectDepRepulse, self.EffectDepRepulseAll, self.DepBorderEffects)
		end
		
		local function MarkDepositLayers(pos, layer, res)
			local rinfo = dep_layers[layer][res]
			local map_width, map_height = terrain.GetMapSize(map)
			for layer_i, linfo_i in pairs(dep_layers) do
				for res_i, rinfo_i in pairs(linfo_i) do
					local repulse_radius
					if layer_i ~= layer then
						repulse_radius = rinfo.repulse_all + rinfo_i.repulse_all
					elseif res_i ~= res then
						repulse_radius = rinfo.repulse_layer + rinfo_i.repulse_layer
					else
						repulse_radius = rinfo.repulse_same + rinfo_i.repulse_same
					end
					if repulse_radius == 0 then
						-- NOTE: resource presets can have some of these 0, e.g. Asteroids
						-- In Mars it was setting just the center of the circle in such cases
						local x, y = pos:xy()
						GridPixelSet(rinfo_i.zone, 0, x, y, map_width, map_height)
					else
						GridCircleSet(rinfo_i.zone, 0, pos, repulse_radius)
					end
				end
			end
		end
		
		local search_deposit_params = {}
		local function SearchDepositLayer(layer, resource, count, mode, min, max, spacing)
			local layer_info = dep_layers[layer]
			local res_info = layer_info and layer_info[resource]
			if not res_info then
				assert(false, "No such resource layer")
				return
			end
			local zone, spacing = res_info.zone, spacing or res_info.repulse_same
			search_deposit_params.resource = layer .. " " .. resource
			search_deposit_params.count = count
			search_deposit_params.spacing = spacing
			search_deposit_params.mode = mode
			search_deposit_params.min = min
			search_deposit_params.max = max
			
			local positions = grand(zone, search_deposit_params)
			if debugging then
				for _, pos in ipairs(positions) do
					assert(zone:get(pos) > 0)
				end
			end
			
			return positions
		end
		
		local to_align = {}
		local function NewAnomaly(pos, anom_type, scenario)
			MarkDepositLayers(pos, "subs", "Anomaly")
			local a_info = anomaly_info[anom_type]
			local list = a_info.list
			if #list >= a_info.count then
				return
			end
			local entry
			if anom_type == "Event" then
				entry = { pos = pos, scenario = scenario }
			else
				entry = { pos = pos }
			end
			list[#list + 1] = entry
			to_align[#to_align + 1] = entry
			if history then
				AddHistory("ANOM", anom_type, pos * work_step, scenario)
			end
			return true
		end
		
		local function NewEffectDeposit(pos, effect_type)
			MarkDepositLayers(pos, "surf", "Effects")
			local list = effect_deps_info[effect_type] or { }
			effect_deps_info[effect_type] = list
			local entry = { pos = pos }
			table.insert(list, entry)
			table.insert(to_align, entry)
		end
		
		local function NewDep(pos, layer, res, cinfo)
			local dinfo = {
				layer = layer,
				pos = pos, 
				cinfo = cinfo,
				res = res,
				radius = 0,
			}
			local rlinfo = res_info[res][layer]
			local list = rlinfo.deposits
			list[#list + 1] = dinfo
			if history then
				AddHistory("DEP", layer, pos * work_step, res)
			end
			assert(#list <= rlinfo.count , "Too many deposits created")
			dep_to_spawn[#dep_to_spawn + 1] = dinfo
			if DepositLayers[layer].align then
				to_align[#to_align + 1] = dinfo
			end
			MarkDepositLayers(pos, layer, res)
			return dinfo
		end
		
		--Place a new cluster and place the surface deposits for that cluster
		local function NewClust(center, resource, max_count, feature)
			--choose category
			local clust_categories = res_info[resource].surf.clust or empty_table
			local ccat, ccat_idx = trand(clust_categories, clust_cat_weight)
			if not ccat then
				return
			end
			
			local idx = #cluster_info + 1
			local cinfo = {
				--index in the 'cluster_info' table
				idx = idx,
				--center point
				center = center,
				--types of resource deposits in this cluster (set)
				resource = resource,
				--positions of deposits in this cluster
				pos_list = {},
			}
			
			--register in category
			table.insert(ccat.clusters, cinfo)
			local size = Min(ccat.sizes[#ccat.clusters], max_count)
			cinfo.size = size
			
			--check size
			if size > 0 then
				GridCircleSet(clust_zone, 0, center, max_anom_dist + clust_margin)
				
				--rm_print("Spawn ",ccat.name,"cluster of", resource)
				cinfo.cat_name = ccat.name
				
				--get info for the deposit layer
				local linfo = dep_layers.surf[resource]
				local res_zone = linfo.zone
				
				--mark cluster onto resource zone
				GridCircleAdd(res_zone, grid_scale, center, max_anom_dist / 2)
				
				--find deposit positions
				local points = SearchDepositLayer("surf", resource, size, false, 1, 2, linfo.cluster_spacing)
				if #points < size then
					rm_print("Failed to find places for all", resource, "deposits in a", ccat.name, "cluster (idx:"..idx.."):", #points.."/"..size)
				end

				--place deposits
				for i=1,#points do
					local pos = points[i]
					local dinfo = NewDep(pos, "surf", resource, cinfo)
					if debugging then
						dinfo.feature = feature
					end
					table.insert(cinfo.pos_list, pos)
				end
				
				GridCircleAdd(res_zone, -grid_scale, center, max_anom_dist / 2)
				
				cluster_info[idx] = cinfo
			end
			if history then
				AddHistory("CLUST", ccat.name, center * work_step, resource)
			end
			return cinfo
		end
		
		--place features
		local function Proc_PlaceAnomalies_FindFeatures()
			local feature_chars = {
				--list of features with deposits
				PrefabFeatureCharPreset_Deposit = {},
				--list of features with anomalies
				PrefabFeatureCharPreset_Anomaly = {},
				--list of features with deposit repulsion
				PrefabFeatureCharPreset_RepulseDeposits = {},
				
				--list of features for effect deposits
				PrefabFeatureCharPreset_Effect = {},
			}
			for i=#prefab_features,1,-1 do
				if not IsValid(prefab_features[i]) then
					table.remove(prefab_features, i)
				end
			end
			local weight_prec = 4096
			local weight_mods = {}
			for i=1,#prefab_features do
				local marker_i = prefab_features[i]
				local feature_i = marker_i.FeatureType
				local radius_i = marker_i.FeatureRadius
				for j=i+1,#prefab_features do
					local marker_j = prefab_features[j]
					if feature_i == marker_j.FeatureType then
						local radius_j = marker_j.FeatureRadius
						local no_penalty_dist = radius_i + radius_j
						if IsCloser2D(marker_i, marker_j, no_penalty_dist) then
							local dist = marker_i:GetDist2D(marker_j)
							local penalty = MulDivRound(weight_prec, no_penalty_dist - dist, no_penalty_dist)
							local mod_i = weight_prec - MulDivRound(penalty, radius_j, no_penalty_dist)
							local mod_j = weight_prec - MulDivRound(penalty, radius_i, no_penalty_dist)
							weight_mods[marker_i] = MulDivRound(mod_i, weight_mods[marker_i] or weight_prec, weight_prec)
							weight_mods[marker_j] = MulDivRound(mod_j, weight_mods[marker_j] or weight_prec, weight_prec)
						end
					end
				end
			end
			local feature_anomalies = {}
			--iterate all feature templates
			local all_features = PrefabFeaturePresets
			for i=1,#prefab_features do
				local marker = prefab_features[i]
				--the actual feature
				local feature = all_features[marker.FeatureType].chars
				--iterate characteristics in this feature
				for _, char_name in ipairs(feature) do
					local char = PrefabFeatureCharPresets[char_name]
					local list = feature_chars[char.class]
					if list then
						local count = marker:GetCharCount(char)
						if count == 0 then
							StoreErrorSource(marker, "Feature radius too small to fit", char.class)
						else
							local weight_mod = weight_mods[marker] or weight_prec
							assert(weight_mod > 0)
							--add the feature's characteristic to its list
							list[#list + 1] = {
								marker = marker,
								char = char,
								weight = MulDivRound(char.Weight, weight_mod, weight_prec),
								count = count,
								max_count = count,
							}
						end
					end
				end
			end
			
			local function Proc_PlaceAnomalies_FindFeatures_RepulseDeposits()
				local repulsions = feature_chars.PrefabFeatureCharPreset_RepulseDeposits
				for i=1,#repulsions do
					local repulsion = repulsions[i]
					local marker = repulsion.marker
					local char = repulsion.char
					local fx, fy = marker:GetVisualPosXYZ()
					local layer = char.DepositLayer or ""
					local res = char.DepositResource or ""
					local repulse_radius = marker.FeatureRadius + char.RepulseDist
					for layer_i, l_info in pairs(dep_layers) do
						if layer == "" or layer == layer_i then
							for res_i, r_info in pairs(l_info) do
								if res == "" or res == res_i then
									GridCircleSet(r_info.zone, 0, fx, fy, repulse_radius, 0, work_step)
								end
							end
						end
					end
				end
			end
			
			--place deposits on these features
			local function Proc_PlaceAnomalies_FindFeatures_Deposits()
				local deposit_chars = {}
				do
					-- weighted shuffle
					local function feature_weight(feature)
						return MulDivRound(feature.weight, feature.count, feature.max_count)
					end
					local list = feature_chars.PrefabFeatureCharPreset_Deposit
					while true do
						local deposit_char, idx = trand(list, feature_weight)
						if not deposit_char then
							break
						end
						local res = deposit_char.char.DepositResource
						
						table.remove(list, idx)
						if table.find(deposit_res, res) then
							deposit_char.count = deposit_char.count - 1
							deposit_chars[#deposit_chars + 1] = deposit_char
						end
					end
					for _, deposit_char in ipairs(deposit_chars) do
						deposit_char.count = deposit_char.max_count
					end
				end
				local function count_placed_dep(rinfo)
					return #rinfo.surf.deposits + #rinfo.subs.deposits + #rinfo.terr.deposits
				end
				local random_params = {min = 2, max = 3}
				while #deposit_chars > 0 do
					for i=#deposit_chars,1,-1 do
						local spawn_pos
						local deposit_char = deposit_chars[i]
						local marker = deposit_char.marker
						local res = deposit_char.char.DepositResource
						local rinfo = res_info[res]
						local layer = deposit_char.char.DepositLayer or ""
						local rlinfo = rinfo[layer]
						local glinfo = DepositLayers[layer]
						if not glinfo then
							assert(false, "Invalid deposit layer '" .. layer .. "' in feature " .. marker.FeatureType)
						elseif not glinfo.filter[res] then
							assert(false, "Invalid resource '" .. res .. "' associated to " .. glinfo.name .. " deposit in feature " .. marker.FeatureType)
						elseif deposit_char.count > 0 and #rlinfo.deposits < rlinfo.count and count_placed_dep(rinfo) < rinfo.features_count then
							local fx, fy = marker:GetVisualPosXYZ()
							local fr = marker.FeatureRadius
							local linfo = dep_layers[layer][res]
							local res_zone = linfo.zone
							GridCircleAdd(res_zone, 2 * grid_scale, fx, fy, fr, 0, work_step)
							spawn_pos = grand(res_zone, random_params)
							assert(not spawn_pos or res_zone:get(spawn_pos) > 0)
							GridCircleAdd(res_zone, -2 * grid_scale, fx, fy, fr, 0, work_step)
						end
						if spawn_pos then
							--print(string.format("placing %s deposit of type %s at %s because of %s feature at %s", layer, res, tostring(spawn_pos), marker.FeatureType, tostring(marker:GetVisualPos())))
							--features place clusters on the surface
							local clust = layer == "surf" and NewClust(spawn_pos, res, deposit_char.count, marker)
							if clust then
								deposit_char.count = deposit_char.count - #clust.pos_list
							else
								--terrain and subsurface deposits are not in clusters
								local dinfo = NewDep(spawn_pos, layer, res)
								if debugging then
									dinfo.feature = marker
								end
								deposit_char.count = deposit_char.count - 1
							end
						else
							table.remove(deposit_chars, i)
						end
					end
				end
			end
			
			local function Proc_PlaceAnomalies_FindFeatures_Anomalies()
				local feature_anomalies = {}
				do
					-- weighted shuffle
					local list = feature_chars.PrefabFeatureCharPreset_Anomaly
					while true do
						local feature_char, idx = trand(list, "weight")
						if not feature_char then
							break
						end
						table.remove(list, idx)
						feature_anomalies[#feature_anomalies + 1] = feature_char
					end
				end
				local total_count = 0
				for atype, ainfo in pairs(anomaly_info) do
					total_count = total_count + ainfo.count
				end
				local count = 0
				local features_count = MulDivRound(total_count, features_ratio, 100)
				local linfo = dep_layers.subs.Anomaly
				local res_zone = linfo.zone
				local random_params = {min = 2, max = 3}
				while #feature_anomalies > 0 and count < features_count do
					for i=#feature_anomalies,1,-1 do
						local spawn_pos
						local feature_char = feature_anomalies[i]
						local atype = feature_char.char.AnomalyType
						if not anomaly_info[atype] then
							if atype ~= "" then
								rm_print("once", "Unknown anomaly type", atype)
							end
							atype = trand(anomaly_types)
						end
						local ainfo = anomaly_info[atype]
						local list = ainfo.list
						if feature_char.count > 0 and #list < ainfo.count then
							local marker = feature_char.marker
							local fx, fy = marker:GetVisualPosXYZ()
							local fr = marker.FeatureRadius
							GridCircleAdd(res_zone, 2 * grid_scale, fx, fy, fr, 0, work_step)
							spawn_pos = grand(res_zone, random_params)
							GridCircleAdd(res_zone, -2 * grid_scale, fx, fy, fr, 0, work_step)
						end
						if spawn_pos then
							NewAnomaly(spawn_pos, atype, feature_char.scenario)
							feature_char.count = feature_char.count - 1
						else
							table.remove(feature_anomalies, i)
						end
					end
				end
			end
			
			local function Proc_PlaceAnomalies_FindFeatures_EffectDeposits()
				local feature_effects = {}
				do -- weighted shuffle					
					local list = feature_chars.PrefabFeatureCharPreset_Effect
					while true do
						local feature_char, idx = trand(list, "weight")
						if not feature_char then
							break
						end
						table.remove(list, idx)
						table.insert(feature_effects, feature_char)
					end
				end
				
				local linfo = dep_layers.surf.Effects
				local res_zone = linfo.zone
				local random_params = {min = 2, max = 3}
				
				local total_count = #feature_chars.PrefabFeatureCharPreset_Effect
				local features_count = MulDivRound(total_count, features_ratio, 100)
				while #feature_effects > 0 do
					for i=#feature_effects,1,-1 do
						local spawn_pos
						local feature_char = feature_effects[i]
						local effect_type = feature_char.char.EffectType
						
						local einfo = effect_deps_info[effect_type] or empty_table
						local max_count = einfo.max or 5
						if #einfo < max_count then
							local marker = feature_char.marker
							local fx, fy = marker:GetVisualPosXYZ()
							local fr = marker.FeatureRadius
							
							GridCircleAdd(res_zone, 2 * grid_scale, fx, fy, fr, 0, work_step)
							spawn_pos = grand(res_zone, random_params)
							GridCircleAdd(res_zone, -2 * grid_scale, fx, fy, fr, 0, work_step)
							
							if spawn_pos then
								NewEffectDeposit(spawn_pos, effect_type)
							else
								table.remove(feature_effects, i)
							end
						else
							table.remove(feature_effects, i)
						end
					end
				end
			end
			
			ProcInvoke("PlaceAnomalies_FindFeatures_RepulseDeposits", Proc_PlaceAnomalies_FindFeatures_RepulseDeposits)
			ProcInvoke("PlaceAnomalies_FindFeatures_Deposits",        Proc_PlaceAnomalies_FindFeatures_Deposits)
			ProcInvoke("PlaceAnomalies_FindFeatures_Anomalies",       Proc_PlaceAnomalies_FindFeatures_Anomalies)
			ProcInvoke("PlaceAnomalies_FindFeatures_EffectDeposits",  Proc_PlaceAnomalies_FindFeatures_EffectDeposits)
			
			for layer, linfo in pairs(dep_layers) do
				for res, rinfo in pairs(linfo) do
					GridMask(rinfo.zone, 1, max_int)
				end
			end
		end
	
		local function Proc_PlaceAnomalies_FindClusters()
			--Calculate total number of clusters for all resource types
			local total = 0
			for i=1,#deposit_res do
				local res = deposit_res[i]
				local cinfo = res_info[res].surf.clust
				if cinfo then
					for i=1,#cluster_categories do
						total = total + cinfo[cluster_categories[i]].count
					end
				end
			end
			local points_needed = total - #cluster_info
			if points_needed <= 0 then
				return
			end
			--Find positions for all of them
			local random_params = {
				count = points_needed,
				spacing = max_anom_dist + clust_margin,
				mode = "find_all",
				resource = "anomalies",
			}
			local pos_list = grand(clust_zone, random_params) or {}
			local pos_idx = 1
			local function PlaceClusters(res)
				local rinfo = res_info[res].surf
				local cinfo = rinfo.clust
				for j=1,#cluster_categories do
					local ccat = cinfo[cluster_categories[j]]
					local clusters_needed = ccat.count - #ccat.clusters
					while clusters_needed > 0 do
						local deposits_needed = rinfo.count - #rinfo.deposits
						if deposits_needed <= 0 then
							return
						end
						local pos = pos_list[pos_idx]
						if not pos or not NewClust(pos, res) then
							return
						end
						pos_idx = pos_idx + 1
						clusters_needed = ccat.count - #ccat.clusters
					end
				end
			end
			for i=1,#deposit_res do
				PlaceClusters(deposit_res[i])
			end
			--Error checking
			if #cluster_info < total then
				rm_print(string.format("Failed to find a place for all clusters: %d/%d", #cluster_info, total))
			end
			GridOpFree(clust_zone)
		end
		
		local function Proc_PlaceAnomalies_FindAnomalies_Breakthrough()
			local linfo = dep_layers.subs.Anomaly
			local res_zone, anomaly_min_dist = linfo.zone, linfo.repulse_same
			local bta_zone = new_grid()
			for i=1,#cluster_info do
				local cinfo = cluster_info[i]
				GridCircleSet(bta_zone, grid_scale, cinfo.center, max_anom_dist / 2)
			end
			for i=1,#dep_to_spawn do
				local dinfo = dep_to_spawn[i]
				GridCircleSet(bta_zone, grid_scale, dinfo.pos, anomaly_min_dist)
			end
			local ainfo = anomaly_info.Breakthrough
			local found_count = #ainfo.list
			local max_count = ainfo.max_count
			for i=found_count+1,max_count do
				local bta_dist = bta_zone:clone()
				GridDistanceMars(bta_dist, 1, 1)
				GridMulDivAdd(bta_dist, res_zone, 1, 0)
				local mind, maxd, minp, maxp = GridMinMax(bta_dist, 1, true)
				bta_dist:free()
				if not maxp then
					rm_print("Failed to find a place for all breakthrough anomalies!")
					break
				end
				NewAnomaly(maxp, "Breakthrough")
				GridCircleSet(bta_zone, grid_scale, maxp, anomaly_min_dist)
				--DbgAddVector(maxp * work_step, 100*guim)
			end
			bta_zone:free()
		end

		-- Place the rest of the resource deposits (surface deposits are handled by clusters - see NewClust() and PlaceAnomalies_FindClusters())
		local function Proc_PlaceAnomalies_FindDeposits()
			--iterate deposit layers
			for k = 1,#DepositLayers do
				--layer info
				local glinfo = DepositLayers[k]
				--layer name
				local layer = glinfo.id
				--deposit layer data
				local linfo = dep_layers[layer] --layer info
				--iterate each resource type
				for i=1,#deposit_res do
					local res = deposit_res[i]
					local rinfo = res_info[res] --resource category info
					if rinfo then
						local dinfo = rinfo[layer] --resource dep layer requirements info
						if dinfo.count > 0 and not glinfo.filter[res] then
							--Filter out deposit of types invalid for this layer
							rm_print("Trying to place", res, "as", glinfo.name, "deposit" )
						elseif dinfo.count > #dinfo.deposits then
							local tag = string.format("PlaceAnomalies_FindDeposits_%s_%s", layer, res)
							ProcInvoke(tag, function()
								local needed = dinfo.count - #dinfo.deposits
								local pos_list = SearchDepositLayer(layer, res, needed, "find_all")
								for _, pos in ipairs(pos_list) do
									NewDep(pos, layer, res)
								end
								if #dinfo.deposits < dinfo.count then
									rm_print("Failed to find a place for all", glinfo.name, res, "deposits. Placed", #dinfo.deposits, "out of", dinfo.count)
								end
							end)
						end
					end
				end
			end
		end
		
		local function Proc_PlaceAnomalies_FindAnomalies()
			for _, anom_type in ipairs{"TechUnlock", "Event", "FreeTech"} do
				local info = anomaly_info[anom_type]
				local points_needed = info.max_count - #info.list
				if points_needed > 0 then
					local tag = string.format("PlaceAnomalies_FindAnomalies_%s", anom_type)
					ProcInvoke(tag, function()
						local points = SearchDepositLayer("subs", "Anomaly", points_needed, "find_all")
						for _, pos in ipairs(points) do
							NewAnomaly(pos, anom_type)
						end
						if #points < points_needed then
							rm_print("Failed to find a place for all", anom_type, "anomalies!")
						end
					end)
				end
			end
		end
		
		local function Proc_PlaceAnomalies_FindEffectDeposits()
			for e_type, e_list in pairs(effect_deps_info) do
				local points_needed = (e_list.min or 0) - #e_list
				if points_needed > 0 then
					local tag = string.format("PlaceAnomalies_FindEffectDeposits_%s", e_type)
					ProcInvoke(tag, function()
						local points = SearchDepositLayer("surf", "Effects", points_needed, "find_all")
						for _, pos in ipairs(points) do
							NewEffectDeposit(pos, e_type)
						end
						if #points < points_needed then
							rm_print("Failed to find a place for all", e_type, "anomalies!")
						end
					end)
				end
			end
		end
		
		local function Proc_PlaceAnomalies_AlignToHexGrid()
			local pos_to_info = {}
			for _, info in ipairs(to_align) do
				local map_pos = info.pos * work_step
				local align_pos = HexGetNearestCenter(map_pos)
				if debugging then
					local pos_hash = xxhash(align_pos)
					local prev_info = pos_to_info[pos_hash]
					if prev_info then
						rm_print("Two markers aligned on the same hex!")
						DbgAddVector(align_pos, 100*guim, red)
					end
					pos_to_info[pos_hash] = info
				end
				info.align_pos = align_pos
			end
		end
		
		local prefab_margin = self.SurfPrefabMargin / work_step
		local function Proc_PlaceAnomalies_PlaceDeposits()
			local hide = is_zone_hidden[ZONE_ANOMALY]
			local function check_game_tag(tags, tag, ...)
				if tag == nil then
					return true
				elseif not tags[tag] then
					return false
				end
				return check_game_tag(tags, ...)
			end
			local function depth_weight(dinfo)
				return Max(0, dinfo.count - dinfo.spawned)
			end
			local dep_tag = FixTag(self.DepositTag)
			local small_tag = FixTag(self.SmallTag)
			local medium_tag = FixTag(self.MediumTag)
			local large_tag = FixTag(self.LargeTag)
			local sinfo
			local function prefab_weight_size(prefab)
				local weight = prefab_weight_repeat_other(prefab)
				local tags = prefab.filter_tags or empty_table
				local small_weight = small_tag ~= "" and tags[small_tag] and Max(0, sinfo[1].count - sinfo[1].spawned) or 0
				local medium_weight = medium_tag ~= "" and tags[medium_tag] and Max(0, sinfo[2].count - sinfo[2].spawned) or 0
				local large_weight = large_tag ~= "" and tags[large_tag] and Max(0, sinfo[3].count - sinfo[3].spawned) or 0
				return weight * (small_weight + medium_weight + large_weight)
			end
			
			--find max size of all deposit prefabs
			local max_radius = 0
			local useful_prefabs = prefab_filter_type(self.ZoneDeposit)
			for i=1,#useful_prefabs do
				local prefab = useful_prefabs[i]
				local radius = Max(prefab.size:xy()) / 2
				max_radius = Max(max_radius, radius)
				if debugging and prefab.capture and IsFlagSet(prefab.capture, 1) then
					rm_print(PrefabMarkers[prefab], "should not contain height map data")
				end
			end
			
			--distance between two prefabs
			local max_dist = MulDivRound(2, max_radius, work_step) + prefab_margin
			
			--calculate distances between each two deposits
			local dep_dist_surf = {}
			for i=1,#dep_to_spawn do
				local dinfo = dep_to_spawn[i]
				local map
				for j=i+1,#dep_to_spawn do
					local dinfo_j = dep_to_spawn[j]
					if dinfo_j.layer == "surf" then
						local dist
						if j > i then
							dist = dinfo_j.pos:Dist2D(dinfo.pos)
						elseif j < i then
							dist = dep_dist_surf[dinfo_j][dinfo]
						end
						if dist and dist <= max_dist then
							map = map or {}
							map[dinfo_j] = dist
						end
					end
				end
				dep_dist_surf[dinfo] = map
			end
			
			--spawn deposits
			local tags_list = {small_tag, medium_tag, large_tag}
			local dep_prefabs = {}
			local function filter_dep_prefabs(prefabs, ...)
				local results = {}
				for j=1,#prefabs do
					local prefab = prefabs[j]
					if check_game_tag(prefab.filter_tags or empty_table, dep_tag, ...) then
						results[#results + 1] = prefab
					end
				end
				return results
			end
			local function get_dep_prefabs(res_tag, layer_tag)
				if dep_tag == "" or res_tag == "" then
					return ""
				end
				local prefabs = dep_prefabs[res_tag]
				--fill prefabs for this resource if they're not 'loaded' already
				if not prefabs then
					prefabs = filter_dep_prefabs(useful_prefabs, res_tag, layer_tag)
					dep_prefabs[res_tag] = prefabs
				end
				return prefabs
			end
			local add_dbg_info, fmarker, cidx, cluster_pos
			if debugging then
				add_dbg_info = function(dep, pname)
					rawset(dep, "dbg_feature", fmarker)
					rawset(dep, "dbg_cluster", cidx)
					rawset(dep, "dbg_cluster_pos", cluster_pos)
					rawset(dep, "dbg_prefab", pname)
				end
			end
			for i=1,#dep_to_spawn do
				local dinfo = dep_to_spawn[i]
				local res = dinfo.res
				local res_tag = res_info[res].res_tag or ""
				if debugging then
					fmarker = dinfo.feature or nil
					cidx = dinfo.cinfo and dinfo.cinfo.idx or nil
					cluster_pos = dinfo.cinfo and dinfo.cinfo.center or nil
					if fmarker then
						fmarker.dbg_objs = fmarker.dbg_objs + 1
					end
				end
				local prefab
				--surface deposits need prefabs
				if dinfo.layer == "surf" then
					local prefabs = get_dep_prefabs(res_tag, dinfo.layer)
					if #prefabs == 0 then
						rm_print("No prefabs found for surface deposit", res_tag)
					else
						local min_dist
						local dist_map = dep_dist_surf[dinfo]
						if dist_map then
							for j=1,#dep_to_spawn do
								local dinfo_j = dep_to_spawn[j]
								local dist = dist_map[dinfo_j]
								if dist then
									min_dist = Min(dist - dinfo_j.radius, min_dist or max_int)
								end
							end
						end
						local max_radius = play_zone:get(dinfo.pos)
						if min_dist then
							max_radius = Min(max_radius, min_dist - prefab_margin)
						end
						if max_radius > 0 then
							local matched
							for j=1,#prefabs do
								local prefab = prefabs[j]
								if 2 * max_radius * work_step >= Max(prefab.size:xy()) then
									matched = matched or {}
									matched[#matched + 1] = prefab
								end
							end
							sinfo = res_info[res].surf
							prefab = trand(matched, prefab_weight_size)
						end
					end
				end
				--position on the map
				local map_pos = dinfo.align_pos or dinfo.pos * work_step
				local prefab_objs = prefab and PlaceZonePrefab(prefab, map_pos, map, ZONE_ANOMALY)
				if prefab_objs then
					--DbgAddVector(map_pos, 100*guim, green) --deposit with prefab (surface)
					dinfo.prefab = prefab
					prefabs_count[prefab] = (prefabs_count[prefab] or 0)+ 1
					local tags = prefab.filter_tags or empty_table
					if small_tag ~= "" and tags[small_tag] then
						sinfo[1].spawned = sinfo[1].spawned + 1
					end
					if medium_tag ~= "" and tags[medium_tag] then
						sinfo[2].spawned = sinfo[2].spawned + 1
					end
					if large_tag ~= "" and tags[large_tag] then
						sinfo[3].spawned = sinfo[3].spawned + 1
					end
					sinfo.spawned = sinfo.spawned + 1
					if sinfo.volumes and sinfo.volumes[sinfo.spawned] then
						local volume = sinfo.volumes[sinfo.spawned] * const.ResourceScale
						local deposit_prefabs = table.ifilter(prefab_objs, function(index, obj) return obj.class == "SurfaceDepositMarker" end)
						local num_prefabs = #deposit_prefabs
						if num_prefabs > 0 then
							-- TODO: Randomly distribute among prefabs
							local average_volume = volume / num_prefabs
							for _,deposit_prefab in ipairs(deposit_prefabs) do
								deposit_prefab.max_amount = average_volume
							end
						end
					else
						local deposit_prefabs = table.ifilter(prefab_objs, function(index, obj) return obj.class == "SurfaceDepositMarker" end)
						local num_prefabs = #deposit_prefabs
						if num_prefabs > 0 then
							local default_range = DepositsDefaultAmountRange[res]
							for _,deposit_prefab in ipairs(deposit_prefabs) do
								local rand_amount = rrand(default_range) * const.ResourceScale
								deposit_prefab.max_amount = deposit_prefab.max_amount or rand_amount
							end
						end
					end

					if debugging then
						local pname = PrefabMarkers[prefab]
						for _, obj in ipairs(prefab_objs) do
							add_dbg_info(obj, pname)
						end
					end
				else
					local params = { resource = res }
					if debugging then
						params.dbg_cluster = cidx
						params.dbg_cluster_pos = cluster_pos
					end
					if dinfo.layer == "surf" then
						local surf = res_info[res].surf
						surf.spawned = surf.spawned + 1
						if surf.volumes and surf.volumes[surf.spawned] then
							params.max_amount = surf.volumes[surf.spawned] * const.ResourceScale
						else
							params.max_amount = rrand(surf.volume) * const.ResourceScale
						end
					elseif dinfo.layer == "subs" then
						sinfo = res_info[res].subs
						local sdinfo, depth_idx = trand(sinfo, depth_weight)
						assert(sdinfo)
						if sdinfo then
							sdinfo.spawned = sdinfo.spawned + 1
							params.depth_layer = depth_idx
							if sdinfo.volumes and sdinfo.volumes[sdinfo.spawned] then
								params.max_amount = sdinfo.volumes[sdinfo.spawned] * const.ResourceScale
							else
								params.max_amount = rrand(sdinfo.volume) * const.ResourceScale
							end
							local _, grade = trand(sdinfo, "weight")
							params.grade = DepositGradesTable[grade]
						end
					elseif dinfo.layer == "terr" then
						sinfo = res_info[res].terr
						local sdinfo, size_idx = trand(sinfo, depth_weight)
						assert(sdinfo)
						if sdinfo then
							local tag = tags_list[size_idx]
							local prefabs = get_dep_prefabs(res_tag, dinfo.layer)
							local useful_prefabs = filter_dep_prefabs(prefabs, tag)
							local prefab
							while not config.DisableTerrainDepositPrefabs do
								local prefab_idx
								prefab, prefab_idx = trand(useful_prefabs, prefab_weight_size)
								if not prefab then
									break
								end
								local radius = prefab.max_radius or 0
								if radius > 0 then
									break
								end
								rm_print("Invalid terrain deposit prefab", PrefabMarkers[prefab])
								table.remove(useful_prefabs, prefab_idx)
							end
							params.prefab = prefab and PrefabMarkers[prefab] -- get the name
							local _, grade_idx = trand(sinfo.grades, "weight")
							local grade = DepositGradesTable[grade_idx]
							params.grade = grade
							local grade_modifier = GetDepositGradeToMultiplier(grade)
							params.density = MulDivRound(sinfo.density, grade_modifier, 100)
							params.density2 = MulDivRound(sinfo.density2, grade_modifier, 100)

							sdinfo.spawned = sdinfo.spawned + 1
							if sdinfo.volumes and sdinfo.volumes[sdinfo.spawned] then
								params.max_amount = sdinfo.volumes[sdinfo.spawned] * const.ResourceScale
							else
								params.max_amount = rrand(sdinfo.volume) * const.ResourceScale -- in case that the prefab fails to apply itself
							end
						end
					end
					local classdef = g_Classes[DepositLayers[dinfo.layer].class]
					local obj = GenMarkerObj(map, classdef, map_pos, params, res)
					if hide then
						SetOpacity(obj, 0)
					end
					if debugging then
						add_dbg_info(obj)
					end
					--DbgAddVector(map_pos, 100*guim, red) --deposit without prefab (subsurface or terrain)
				end
			end
		end
				
		local function PlaceTechActionAnomalies(anom_type, tech_action)
			local hide = is_zone_hidden[ZONE_ANOMALY]
			local taa_info = anomaly_info[anom_type]
			local taa_list = taa_info.list
			for i=1,#taa_list do
				local info = taa_list[i]
				local is_deep = crand(taa_info.deep_chance)
				local map_pos = info.align_pos or info.pos * work_step
				local lua_obj = {
					tech_action = tech_action,
					depth_layer = is_deep and 2 or 1,
				}
				local obj = GenMarkerObj(map, SubsurfaceAnomalyMarker, map_pos, lua_obj, tech_action)
				if hide then
					obj:SetOpacity(0)
				end
			end
		end
		local function Proc_PlaceAnomalies_PlaceBreakthroughAnomalies()
			return PlaceTechActionAnomalies("Breakthrough", "breakthrough")
		end
		local function Proc_PlaceAnomalies_PlaceTechUnlockAnomalies()
			return PlaceTechActionAnomalies("TechUnlock", "unlock")
		end
		local function Proc_PlaceAnomalies_PlaceFreeTechAnomalies()
			return PlaceTechActionAnomalies("FreeTech", "complete")
		end
		local function Proc_PlaceAnomalies_GetScenarios()
			local list_names = table.ifilter(GetPropertiesArray(map.mapdata, "anomaly_sequence_list_names"), function(k, v) return v ~= "" end)
			local scenarios = {}
			local scenario_sequence_lists = {}
			for _,list_name in ipairs(list_names) do
				local new_sequences = Scenarios[list_name]
				scenarios = table.iappend(scenarios, new_sequences)
				for _,sequence in ipairs(new_sequences) do 
					scenario_sequence_lists[sequence.name] = list_name
				end
			end
			return scenarios, scenario_sequence_lists
		end

		local function Proc_PlaceAnomalies_PlaceEventAnomalies()
			local scenarios, scenario_sequence_lists = Proc_PlaceAnomalies_GetScenarios()
			local scenario_map = table.map(scenarios, "name")
			local ea_info = anomaly_info.Event
			local ea_list = ea_info.list
			-- fill missing scenarios
			while #scenarios < #ea_list do
				scenarios[#scenarios + 1] = trand(scenarios)
			end
			local hide = is_zone_hidden[ZONE_ANOMALY]
			local count = Min(#ea_list, #scenarios)
			for i=1,count do
				local info = ea_list[i]
				local is_deep = crand(ea_info.deep_chance)
				if not scenario_map[info.scenario or ""] then
					local scenario, idx = trand(scenarios)
					table.remove(scenarios, idx)
					info.scenario = scenario.name
				end
				local map_pos = info.align_pos or info.pos * work_step
				local lua_obj = {
					sequence = info.scenario,
					sequence_list = scenario_sequence_lists[info.scenario],
					depth_layer = is_deep and 2 or 1,
				}
				local obj = GenMarkerObj(map, SubsurfaceAnomalyMarker, map_pos, lua_obj, info.scenario)
				if hide then
					obj:SetOpacity(0)
				end
			end
		end
		
		local function Proc_PlaceAnomalies_PlaceEffectDeposits()
			for effect_type,list in pairs(effect_deps_info) do
				for i,entry in ipairs(list) do
					GenMarkerObj(map, EffectDepositMarker, entry.align_pos, { deposit_type = effect_type })
				end
			end
		end
		
		ProcInvoke("PlaceAnomalies_FindFeatures",               Proc_PlaceAnomalies_FindFeatures, true)
		ProcInvoke("PlaceAnomalies_FindClusters",               Proc_PlaceAnomalies_FindClusters)
		ProcInvoke("PlaceAnomalies_FindAnomalies_Breakthrough", Proc_PlaceAnomalies_FindAnomalies_Breakthrough)
		ProcInvoke("PlaceAnomalies_FindDeposits",               Proc_PlaceAnomalies_FindDeposits, true)
		ProcInvoke("PlaceAnomalies_FindAnomalies",              Proc_PlaceAnomalies_FindAnomalies, true)
		ProcInvoke("PlaceAnomalies_FindEffectDeposits",         Proc_PlaceAnomalies_FindEffectDeposits)

		for layer, info in pairs(dep_layers) do
			for res, rinfo in pairs(info) do
				GridOpFree(rinfo.zone)
			end
		end
		
		ProcInvoke("PlaceAnomalies_AlignToHexGrid",             Proc_PlaceAnomalies_AlignToHexGrid, true)
		ProcInvoke("PlaceAnomalies_PlaceDeposits",              Proc_PlaceAnomalies_PlaceDeposits)
		ProcInvoke("PlaceAnomalies_PlaceBreakthroughAnomalies", Proc_PlaceAnomalies_PlaceBreakthroughAnomalies)
		ProcInvoke("PlaceAnomalies_PlaceTechUnlockAnomalies",   Proc_PlaceAnomalies_PlaceTechUnlockAnomalies)
		ProcInvoke("PlaceAnomalies_PlaceFreeTechAnomalies",     Proc_PlaceAnomalies_PlaceFreeTechAnomalies)
		ProcInvoke("PlaceAnomalies_PlaceEventAnomalies",        Proc_PlaceAnomalies_PlaceEventAnomalies)
		ProcInvoke("PlaceAnomalies_PlaceEffectDeposits",        Proc_PlaceAnomalies_PlaceEffectDeposits)
	end
	
	local function Proc_PlaceArtefacts()
		Msg("RandomMapGen_PlaceArtefacts", env)
	end
	
	local function Proc_PlaceObstructions()
		Msg("RandomMapGen_PlaceObstructions", env)
	end
	
	ProcInvoke("ResolveBuildable",  Proc_ResolveBuildable)
	ProcInvoke("PlaceColdAreas",    Proc_PlaceColdAreas)
	ProcInvoke("PlaceArtefacts",    Proc_PlaceArtefacts)
	ProcInvoke("PlaceAnomalies",    Proc_PlaceAnomalies)
	ProcInvoke("PlaceObstructions", Proc_PlaceObstructions)

	if debugging then
		local function DbgGetStats_Deposits()
			local deposit_stats = {}
			for i=1,#dep_to_spawn do
				local dep = dep_to_spawn[i]
				local dinfo = dep_layers[dep.layer]
				local origin = dep.cinfo and dep.cinfo.center*work_step
				deposit_stats[#deposit_stats + 1] = {
					pos = dep.pos*work_step,
					res = dep.res,
					layer = dep.layer,
					origin = origin,
				}
			end
		end
		debug_info.DepositStats = DbgGetStats_Deposits()

		local function DbgGetStats_Clusters()
			local cluster_stats = {}
			for i=1,#cluster_info do
				local cinfo = cluster_info[i]
				local pos_list = cinfo.pos_list
				if #pos_list > 0 then
					local center = AveragePoint2D(pos_list)
					local best_pt = pos_list[1]
					for j=2,#pos_list do
						local pt = pos_list[j]
						if not IsCloser2D(center, pt, best_pt) then
							best_pt = pt
						end
					end
					local sizetxt = tostring(cinfo.size)
					if cinfo.size ~= #cinfo.pos_list then
						sizetxt = sizetxt .. "(got "..#cinfo.pos_list..")";
					end
					local ctxt = {
						"id: " .. cinfo.idx,
						cinfo.cat_name.." cluster",
						"res: " .. cinfo.resource,
						"size: " .. sizetxt,
					}
					cluster_stats[#cluster_stats + 1] = {
						center = center * work_step,
						radius = best_pt:Dist2D(center) * work_step,
						color = white,
						txt = table.concat(ctxt, "\n"),
					}
				end
			end
			return cluster_stats
		end
		debug_info.ClusterStats = DbgGetStats_Clusters()
		
		local function DbgGetStats_Anomaly()
			local list = {}
			
			local stats = {}
			for i=1,#dep_to_spawn do
				local dinfo = dep_to_spawn[i]
				local name = string.format("%s %s%s", dinfo.res, dinfo.layer, dinfo.prefab and " prefab" or "")
				stats[name] = (stats[name] or 0) + 1
			end
			for name, placed in pairs(stats) do
				list[#list + 1] = {name = name, placed = placed, atype = "Depos"}
			end
			
			stats = {}
			local ea_list = anomaly_info.Event.list
			for i=1,#ea_list do
				local ainfo = ea_list[i]
				local name = ainfo.scenario
				stats[name] = (stats[name] or 0) + 1
			end
			for name, placed in pairs(stats) do
				list[#list + 1] = {name = name, placed = placed, atype = "Event"}
			end
			
			local bta_list = anomaly_info.Breakthrough.list
			list[#list + 1] = {name = "Breakthrough", placed = #bta_list, atype = "Break"}
			
			table.sortby_field_descending(list, "placed")
			local fmt = "%30s | %5s | %6s |"
			local hlist = {
				string.format(fmt, "ANOMALY", "TYPE", "PLACED"),
				string.format(fmt,        "",     "",       ""),
			}
			for i=1,#list do
				local stat = list[i]
				hlist[#hlist + 1] = string.format(fmt, stat.name, stat.atype, stat.placed)
			end
			return table.concat(hlist, '\n')
		end
		debug_info.AnomalyStats = DbgGetStats_Anomaly()
	end
end

function RandomMapGenerator:ActionRandSeed(ged)
	self.Seed = AsyncRand()
	ObjModified(self)
end

function RandomMapGenerator:ActionGenerate(ged)
	self.Id = self.id
	local params = GetModifiedProperties(Presets.MapDataPreset.Default[self.BlankMap])
	params.map_name = self.BlankMap
	params.map_slot = GetCurrentMapSlot()
	params.Seed = self.Seed
	params.skip_map_change = true
	params.dont_gen_additional = true
	params.no_new_game = true
	params.suppress_game_logic = true
	CreateRealTimeThread(function(params)
		if CurrentMap then
			ChangeMapInSlot(CurrentMap.slot, "")
		end
		GenerateRandomMap(self.BlankMap, self.Id, params)
		if self.Id:match("Underground") then
			CheatRevealDarkness()
		end
		ShowInGameInterface(true)
		HUDClass.idOverviewOnPress()
	end, params)
end

function RandomMapGenerator:ActionUpdate(ged)
	ObjModified(self)
end

function RandomMapGenerator:ActionRevertChanges(ged, selection_index, ...)
	local result = ged:WaitQuestion("Warning", string.format("This will revert all unsaved changes in preset '%s'", self.id))
	if result == "cancel" then
		return
	end
	local ignore_props = { Id = true }
	local props = self.saved_props or empty_table
	local all_props = self:GetProperties()
	for _, meta in ipairs(all_props) do
		local id = meta.id
		if not ignore_props[id] and not meta.dont_save then
			local value = props[id]
			if value == nil then
				value = meta.default == nil and RandomMapPreset[id] or meta.default or false
			end
			self:SetProperty(id, value)
		end
	end
	ObjModified(self)
end

function RandomMapPreset:ActionImport(ged)
	local gen = GetRandomMapGenerator() or GetRandomMapGeneratorHolder()
	if not gen then
		ged:ShowMessage("Error", "No random map generated!")
		return
	end
	local props = GetModifiedProperties(gen) or {}
	props.Id = self:GenerateUniquePresetId(string.format("%s_Imported", props.Id))
	if gen.debug_info then
		local dbg_props = GetModifiedProperties(gen.debug_info) or {}
		for id, prop_value in pairs(dbg_props) do
			props[id] = prop_value
		end
	end
	local init_props = {}
	for id, prop_value in pairs(props) do
		table.insert(init_props, id)
		table.insert(init_props, prop_value)
	end
	local preset = PlaceObj('RandomMapPreset', init_props)

	return { preset }
end

if FirstLoad then
	RandomMapGenSchedule = false
end

function GetRandomMapGenerator(map)
	return map and map.RandomMapGenObject or RandomMapGenSchedule or (not map and CurrentMap) and CurrentMap.RandomMapGenObject
end

DefineClass.RandomMapGeneratorHolder = {
	__parents = { "RandomMapGenerator", "Object", "EditorVisibleObject" },
	flags = { efWalkable = false, efCollision = false, efApplyToGrids = false },
	entity = "WayPoint",
}

function GetRandomMapGeneratorHolder(map)
	return map and map:MapGetFirst("map", "RandomMapGeneratorHolder")
end
