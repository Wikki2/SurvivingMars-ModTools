local DefaultColorsPalette = const.DefaultColorsPalette

if Platform.ged then
	function EnvColorizedEvaluateCMs()
		return "stub"
	end
	function ApplyCurrentEnvColorizedToObj(obj)
		return false, "stub"
	end
	return
end

AppendClass.EntitySpecProperties = {
	properties = {
		{ id = "env_colorized", name = "EnvColorized", editor = "bool", category = "Colorization", default = false, entitydata = true, },
	},
}

--------- Environment ------------

function GetEnvColorizedEntities()
	local list = {}
	for entity, entity_data in pairs(EntityData) do
		if entity_data.entity and entity_data.entity.env_colorized then
			table.insert(list, entity)
		end
	end
	return list
end

EnvColorizedGroups = false

local function CollectGroups()
	if not EnvColorizedGroups then
		EnvColorizedGroups = { "EnvColorized" }

		local groups = { ["EnvColorized"] = true }
		for entity, entity_data in pairs(EntityData) do
			if entity_data.entity and entity_data.entity.env_colorized then
				local tags = entity_data.tags
				for tag, value in pairs(tags) do
					if value and not groups[tag] then
						groups[tag] = true
						table.insert(EnvColorizedGroups, tag)
					end
				end
			end
		end
	end
	return EnvColorizedGroups
end

function GetEnvColorizedGroups()
	local list = table.copy(CollectGroups())
	table.insert(list, 1, "")
	return list
end

function GetEnvColorizedFilters(obj, prop_meta, validate_fn)
	if validate_fn == "validate_fn" then
		local class_list = GetAllEntities()
		-- function for preset validation, checks whether the property value is from "items"
		return "validate_fn", function(value, obj, prop_meta)
			return table.find(CollectGroups(), value) or class_list[obj.filter_class]
		end
	end
	
	local list = { }
	for _, group in ipairs(CollectGroups()) do
		local text = "Tag " .. group
		if group == "EnvColorized" then
			text = "All EnvColorized Objects"
		end
		table.insert(list, { text = text, value = group } )
	end

	for _, class in ipairs(GetEnvColorizedEntities()) do
		table.insert(list, { text = class, value = class } )
	end

	return list
end

------------------------------ EnvironmentColorEntryBase ------------------------------
DefineClass.EnvironmentColorEntryBase = {
	__parents = {"ColorizationPropSet"},
	properties = {
		{id = "ColorizationPalette", editor = false, }
	},
	ColorizationPalette = "",
	NoInstances = true,
}

function EnvironmentColorEntryBase:AcceptsClass(obj_class)
	return false
end

function EnvironmentColorEntryBase:AcceptsTerrain(terrain_id)
	return false
end

function EnvironmentColorEntryBase:__eq(b)
	return rawequal(self, b)
end

function ModifyHueByOffset(color, offset, br_offset, sat_offset)
	offset = MulDivRound(offset or 0, 256, 360)
	br_offset = MulDivRound(br_offset or 0, 255, 100)
	sat_offset = MulDivRound(sat_offset or 0, 255, 100)

	local r, g, b = GetRGB(color)
	local h, s, v = UIL.RGBtoHSV(r,g,b)
	h = h + offset
	if h < 0 then
		h = 256 - (h % 256)
	else
		h = h % 256
	end
	v = Clamp(v + br_offset, 0, 255)
	s = Clamp(s + sat_offset, 0, 255)
	return RGB(UIL.HSVtoRGB(h, s, v))
end

------------------------------ EnvironmentColorEntry (Entity colorization) ------------------------------
local default_deviation_curve = {
	point(0, 0),
	point(250, 0),
	point(750, 0),
	point(1000, 0)
}
local half_hue_dev = 45
local half_br_dev = 30
local half_sat_dev = 30
DefineClass.EnvironmentColorEntry = {
	__parents = {"EnvironmentColorEntryBase"},
	properties = {
		{ id = "filter_class", editor = "choice", items = GetEnvColorizedFilters, default = "", category = "Filter", },

		{ category = "Hue", id = "hue_deviation1_curve", editor = "curve4", min = -60*half_hue_dev, max = 60*half_hue_dev, scale = 60, ordered_y = true, color_args = function(self, prop_meta)
				return { ModifyHueByOffset(self:GetEditableColor1(), prop_meta.min / 60), self:GetEditableColor1(), ModifyHueByOffset(self:GetEditableColor1(), prop_meta.max / 60)}	
			end
		},
		{ category = "Hue", id = "hue_deviation2_curve", editor = "curve4", min = -60*half_hue_dev, max = 60*half_hue_dev, scale = 60, ordered_y = true, color_args = function(self, prop_meta)
				return { ModifyHueByOffset(self:GetEditableColor2(), prop_meta.min / 60), self:GetEditableColor2(), ModifyHueByOffset(self:GetEditableColor2(), prop_meta.max / 60)}	
			end
		},
		{ category = "Hue", id = "hue_deviation3_curve", editor = "curve4", min = -60*half_hue_dev, max = 60*half_hue_dev, scale = 60, ordered_y = true, color_args = function(self, prop_meta)
				return { ModifyHueByOffset(self:GetEditableColor3(), prop_meta.min / 60), self:GetEditableColor3(), ModifyHueByOffset(self:GetEditableColor3(), prop_meta.max / 60)}	
			end
		},

		{ category = "Brightness", id = "brightness_deviation1_curve", editor = "curve4", min = -10*half_br_dev, max = 10*half_br_dev, scale = 10, ordered_y = true, color_args = function(self, prop_meta)
			return { ModifyHueByOffset(self:GetEditableColor1(), 0, prop_meta.min / 10), self:GetEditableColor1(), ModifyHueByOffset(self:GetEditableColor1(), 0, prop_meta.max / 10)}	
		end
		},
		{ category = "Brightness",id = "brightness_deviation2_curve", editor = "curve4", min = -10*half_br_dev, max = 10*half_br_dev, scale = 10, ordered_y = true, color_args = function(self, prop_meta)
				return { ModifyHueByOffset(self:GetEditableColor2(), 0, prop_meta.min / 10), self:GetEditableColor2(), ModifyHueByOffset(self:GetEditableColor2(), 0, prop_meta.max / 10)}	
			end
		},
		{ category = "Brightness",id = "brightness_deviation3_curve", editor = "curve4", min = -10*half_br_dev, max = 10*half_br_dev, scale = 10, ordered_y = true, color_args = function(self, prop_meta)
				return { ModifyHueByOffset(self:GetEditableColor3(), 0, prop_meta.min / 10), self:GetEditableColor3(), ModifyHueByOffset(self:GetEditableColor3(), 0, prop_meta.max / 10)}	
			end
		},

		{ category = "Saturation", id = "saturation_deviation1_curve", editor = "curve4", min = -10*half_sat_dev, max = 10*half_sat_dev, scale = 10, ordered_y = true, color_args = function(self, prop_meta)
			return { ModifyHueByOffset(self:GetEditableColor1(), 0, 0, prop_meta.min / 10), self:GetEditableColor1(), ModifyHueByOffset(self:GetEditableColor1(), 0, 0, prop_meta.max / 10)}	
		end
		},
		{ category = "Saturation",id = "saturation_deviation2_curve", editor = "curve4", min = -10*half_sat_dev, max = 10*half_sat_dev, scale = 10, ordered_y = true, color_args = function(self, prop_meta)
				return { ModifyHueByOffset(self:GetEditableColor2(), 0, 0, prop_meta.min / 10), self:GetEditableColor2(), ModifyHueByOffset(self:GetEditableColor2(), 0, 0, prop_meta.max / 10)}	
			end
		},
		{ category = "Saturation",id = "saturation_deviation3_curve", editor = "curve4", min = -10*half_sat_dev, max = 10*half_sat_dev, scale = 10, ordered_y = true, color_args = function(self, prop_meta)
				return { ModifyHueByOffset(self:GetEditableColor3(), 0, 0, prop_meta.min / 10), self:GetEditableColor3(), ModifyHueByOffset(self:GetEditableColor3(), 0, 0, prop_meta.max / 10)}	
			end
		},
	},
	NoInstances = true,

	hue_deviation1_curve = default_deviation_curve,
	hue_deviation1_curveobj = false,
	hue_deviation2_curve = default_deviation_curve,
	hue_deviation2_curveobj = false,
	hue_deviation3_curve = default_deviation_curve,
	hue_deviation3_curveobj = false,

	brightness_deviation1_curve = default_deviation_curve,
	brightness_deviation1_curveobj = false,
	brightness_deviation2_curve = default_deviation_curve,
	brightness_deviation2_curveobj = false,
	brightness_deviation3_curve = default_deviation_curve,
	brightness_deviation3_curveobj = false,

	saturation_deviation1_curve = default_deviation_curve,
	saturation_deviation1_curveobj = false,
	saturation_deviation2_curve = default_deviation_curve,
	saturation_deviation2_curveobj = false,
	saturation_deviation3_curve = default_deviation_curve,
	saturation_deviation3_curveobj = false,
}

function EnvironmentColorEntry:CreateCurveParams()
	self.hue_deviation1_curveobj = CreateCurveRangeFromPts(self.hue_deviation1_curve, 60 * 360)
	self.hue_deviation2_curveobj = CreateCurveRangeFromPts(self.hue_deviation2_curve, 60 * 360)
	self.hue_deviation3_curveobj = CreateCurveRangeFromPts(self.hue_deviation3_curve, 60 * 360)

	self.brightness_deviation1_curveobj = CreateCurveRangeFromPts(self.brightness_deviation1_curve, 10 * 100)
	self.brightness_deviation2_curveobj = CreateCurveRangeFromPts(self.brightness_deviation2_curve, 10 * 100)
	self.brightness_deviation3_curveobj = CreateCurveRangeFromPts(self.brightness_deviation3_curve, 10 * 100)

	self.saturation_deviation1_curveobj = CreateCurveRangeFromPts(self.saturation_deviation1_curve, 10 * 100)
	self.saturation_deviation2_curveobj = CreateCurveRangeFromPts(self.saturation_deviation2_curve, 10 * 100)
	self.saturation_deviation3_curveobj = CreateCurveRangeFromPts(self.saturation_deviation3_curve, 10 * 100)
end

function EnvironmentColorEntry:GetEditorView()
	local filter_name = ""
	if self.filter_class == "EnvColorized" then filter_name = "All EnvColorized Objects"
	elseif rawget(_G, self.filter_class) then filter_name = "Entity " .. self.filter_class
	else filter_name = "Group " .. self.filter_class end

	return Untranslated(filter_name .. " " .. _InternalTranslate(ColorizationPropSet.GetEditorView(self)))
end

function EnvironmentColorEntry:AcceptsClass(obj_class)
	local filter_value = self.filter_class
	if not filter_value or filter_value == "" then
		return false
	end
	
	if filter_value == "EnvColorized" then
		return true
	end

	local entity_data = EntityData[obj_class]
	if entity_data and entity_data.tags and entity_data.tags[filter_value] then
		return true
	end

	if obj_class == filter_value then
		return true
	end

	return false
end

------------------------------ EnvironmentTerrainColorEntry (Terrain colorization) ------------------------------
DefineClass.EnvironmentTerrainColorEntry = {
	__parents = {"EnvironmentColorEntryBase"},
	properties = {
		{ id = "terrain_id", editor = "choice", items = PresetsCombo("TerrainObj"), default = "", },
	},
	NoInstances = true,
}

function EnvironmentTerrainColorEntry:GetEditorView()
	local filter_name = string.format("Terrain %s - %s", self.terrain_id,  _InternalTranslate(ColorizationPropSet.GetEditorView(self)))
	return filter_name
end

function EnvironmentTerrainColorEntry:AcceptsTerrain(terrain_id)
	return terrain_id == self.terrain_id
end

DefineClass.EnvironmentColorPalette = {
	__parents = { "Preset" },

	properties = {
		{ category = "Match (AND)", id = "GameStates", name = "Game States", editor = "set", default = false, three_state = true, items = function (self) return GetGameStateFilter() end, },
		{ category = "Match (AND)", id = "MapTags", name = "Map Tags", editor = "set", default = false, three_state = true, items = function(self) return MapDataPreset:GetTagsCombo() end,  },
		{ category = "Match (AND)", id = "enabled", editor = "bool", default = true, help = "Should match?" },
	},
	
	GlobalMap = "EnvironmentColorPalettes",
	ContainerClass = "EnvironmentColorEntryBase",
	HasSortKey = true,
	HasGroups = false,
	EditorMenubar = "Editors.Art",
	EditorMenubarName = "Environment color palettes",
	EditorIcon = "CommonAssets/UI/Icons/colour creativity palette.png",
	EditorCustomActions = {
		{
			FuncName = "ApplyOnCurrentMap",
			Icon = "CommonAssets/UI/Ged/play",
			Menubar = "Test",
			Name = "Apply the currently selected palette",
			Toolbar = "main",
		},
		{
			FuncName = "ApplyEnvironmentColorPalette",
			Icon = "CommonAssets/UI/Ged/pause",
			Menubar = "Test",
			Name = "Apply gameplay chosen palette",
			Toolbar = "main",
		},
	},
	Documentation = "Changes the color of various aspects of the environment like vegetation, terrains or rocks.",
}

local function TagsFilterToString(tags_filter, prefix)
	local str = table.concat(table.map(table.keys(tags_filter), function(key) return (tags_filter[key] and "+" or "-") .. key end), ", ")
	return (prefix or "") .. (str == ""and "any" or str)
end

function EnvironmentColorPalette:GetEditorView()
	local gamestates = self.GameStates
	
	local act_string = false
	if not self.enabled then
		act_string = "disabled"
	else
		act_string = TagsFilterToString(self.GameStates, "GS: ")
		act_string = act_string .. " " .. TagsFilterToString(self.MapTags, "MT: ")
	end

	local preset_name = self.id
	local is_active = LastEnvColorizedCache and LastEnvColorizedCache.EnvColorSource == self.id
	if is_active then
		preset_name = "<color 89 192 98>" .. preset_name .. "</color>"
	end
	return Untranslated(preset_name .. "<color 128 128 168> - " .. act_string .. "</color>")
end

if FirstLoad then
	LastEnvColorizedCache = false
end


envpalette_print = CreatePrint{
	"envpalette",
	format = "printf",
	output = function() end,
}

function EnvironmentColorPalette:CalcEnvCache()
	local class_to_color = {}
	local entities = GetEnvColorizedEntities()
	for _, entity in ipairs(entities) do
		class_to_color[entity] = false
	end

	local rules_inititialized = {}
	
	local terrain_to_color = {}
	ForEachPreset("TerrainObj", function(preset) terrain_to_color[preset.id] = false end)

	for _, child in ipairs(self) do
		for _, class in ipairs(entities) do
			if child:AcceptsClass(class) then
				class_to_color[class] = child
				if not rules_inititialized[child] then
					rules_inititialized[child] = true
					child:CreateCurveParams()
				end
			end
		end

		ForEachPreset("TerrainObj", function(preset)
			if child:AcceptsTerrain(preset.id) then
				terrain_to_color[preset.id] = child
			end
		end)
	end

	return {
		EnvColorizedToColor = class_to_color,
		TerrainToColor = terrain_to_color,
		EnvColorSource = self.id,
		EnvColorizedHash = table.hash(class_to_color),
		TerrainHash = table.hash(terrain_to_color),
	}
end

local DeviateRGBRM = DeviateRGBRM
function EnvColorizedEvaluateCMs(class_to_color, entity, seed)
	if not class_to_color then
		class_to_color = LastEnvColorizedCache and LastEnvColorizedCache.EnvColorizedToColor
		if not class_to_color then
			return "no_active_palette"
		end
	end
	local palette = class_to_color[entity]
	if not palette then
		if palette == false then
			return "clear"
		else
			return "notenvcoloried"
		end
	end
	local DeviateRGBRM = DeviateRGBRM
	local cm1 = DeviateRGBRM(seed,     palette.hue_deviation1_curveobj, palette.saturation_deviation1_curveobj, palette.brightness_deviation1_curveobj, palette:GetEditableColorizationMaterial1())
	local cm2 = DeviateRGBRM(seed + 1, palette.hue_deviation2_curveobj, palette.saturation_deviation2_curveobj, palette.brightness_deviation2_curveobj, palette:GetEditableColorizationMaterial2())
	local cm3 = DeviateRGBRM(seed + 2, palette.hue_deviation3_curveobj, palette.saturation_deviation3_curveobj, palette.brightness_deviation3_curveobj, palette:GetEditableColorizationMaterial3())
	return false, cm1, cm2, cm3
end

local EnvColorizedEvaluateCMs = EnvColorizedEvaluateCMs

local xxhash = xxhash
local function ApplyToObject(class_to_color, obj)
	local x, y = obj:GetPosXYZ()
	local seed = xxhash(x, y)
	local err, cm1, cm2, cm3 = EnvColorizedEvaluateCMs(class_to_color, obj:GetEntity(), seed)
	if err then
		return err
	end
	obj:SetColorizationPaletteName(DefaultColorsPalette)
	obj:SetEditableColorizationMaterial1(cm1)
	obj:SetEditableColorizationMaterial2(cm2)
	obj:SetEditableColorizationMaterial3(cm3)
	return false
end

function ApplyCurrentEnvColorizedToObj(obj)
	if not LastEnvColorizedCache then
		return false
	end
	return ApplyToObject(LastEnvColorizedCache.EnvColorizedToColor, obj)
end

function EnvColorizedToDefaultColors(envcache)
	envcache = envcache or LastEnvColorizedCache
	if not envcache then
		return
	end
	CurrentMap:MapForEach("map", "CObject", function(obj, entity_to_color)
		if entity_to_color[obj:GetEntity()] ~= nil then
			obj:SetColorizationPaletteName(DefaultColorsPalette)
		end
	end, envcache.EnvColorizedToColor)
end

function EnvironmentColorPalette:ApplyOnCurrentMap(force)
	local oldEnvCache = LastEnvColorizedCache
	local envcache = self:CalcEnvCache()
	LastEnvColorizedCache = envcache

	if force or not oldEnvCache or oldEnvCache.EnvColorizedHash ~= envcache.EnvColorizedHash then
		--EnvColorizedToDefaultColors(envcache)
		ApplyLatestColorPalettes()
		InvalidateBillboards(CurrentMap.slot, sizebox(0, 0, CurrentMap.width or 10000000, CurrentMap.height or 10000000))
	end

	if force or not oldEnvCache or oldEnvCache.TerrainHash ~= envcache.TerrainHash then
		ReloadTerrains() -- Moves terrain data form lua to C
		hr.TR_ForceReloadNoTextures = 1 -- Updates the terrain itself
	end

	ObjModified(Presets.EnvironmentColorPalette)
end

local function MatchTagsFilter(tags, three_state_filter_tags)
	if not three_state_filter_tags or not next(three_state_filter_tags) then
		return true
	end

	for tag, value in pairs(three_state_filter_tags) do
		if value then
			if not tags[tag] then
				return false
			end
		elseif value == false then -- false is a special value that means this should not exist!
			if tags[tag] then
				return false
			end
		end
	end

	return true
end

local function ChooseEnvColorPalette()
	local currentMapData = MapData[CurrentMap.name]

	local best_match = false
	ForEachPreset(EnvironmentColorPalette, function(preset)
		if preset.enabled and not best_match then
			if MatchGameState(preset.GameStates) and MatchTagsFilter(currentMapData and currentMapData.tags, preset.MapTags) then
				best_match = preset
			end
		end
	end)
	return best_match
end

function ApplyEnvironmentColorPalette(force)
	local envpalette = ChooseEnvColorPalette()
	envpalette_print("Applying palette '%s' forced '%s'. Previous '%s'",
		envpalette and envpalette.id or "none", not not force, LastEnvColorizedCache and LastEnvColorizedCache.EnvColorSource or "none")
	if envpalette then
		envpalette:ApplyOnCurrentMap(force)
		return true
	end
end

-- Chooses the new currently active envcolorpalette as it will be used by all objects that are about to be loaded
function OnMsg.NewMap()
	LastEnvColorizedCache = false
	ApplyEnvironmentColorPalette(true)
end