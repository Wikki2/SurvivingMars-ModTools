DefineClass.SSSParameters = {
	__parents = { "PropertyObject" },
	properties = {
		{ name = "Samples", id = "SSSSamples", editor = "number", slider = true, min = 3, max = 35, step = 2, default = hr.SSSSamples },
		{ name = "Filter Width", id = "SSSFilterWidth", editor = "number", float = true, slider = true, step = 0.0001, min = 0.001, max = 0.05, default = hr.SSSFilterWidth },
		
		{ name = "Strength Red", id = "SSSStrengthR", editor = "number", float = true, slider = true, step = 0.001, min = 0.0, max = 1.0, default = hr.SSSStrengthR },
		{ name = "Strength Green", id = "SSSStrengthG", editor = "number", float = true, slider = true, step = 0.001, min = 0.0, max = 1.0, default = hr.SSSStrengthG },
		{ name = "Strength Blue", id = "SSSStrengthB", editor = "number", float = true, slider = true, step = 0.001, min = 0.0, max = 1.0, default = hr.SSSStrengthB },
		
		{ name = "Falloff Red", id = "SSSFalloffR", editor = "number", float = true, slider = true, step = 0.001, min = 0.0, max = 1.0, default = hr.SSSFalloffR },
		{ name = "Falloff Green", id = "SSSFalloffG", editor = "number", float = true, slider = true, step = 0.001, min = 0.0, max = 1.0, default = hr.SSSFalloffG },
		{ name = "Falloff Blue", id = "SSSFalloffB", editor = "number", float = true, slider = true, step = 0.001, min = 0.0, max = 1.0, default = hr.SSSFalloffB },
    },
	
	EditorMenubar = "Editors.Art",
	EditorMenubarName = "SSS Profile",
}

function SSSParameters:OnEditorSetProperty(prop_id, old_value, ged)
    hr[prop_id] = self[prop_id]
end

function OpenSSSParametersEditor()
	OpenGedApp("GedPropertyObject", SSSParameters:new())
end

DefineClass.ObjectMarkingParameters = {
	__parents = { "Preset" },
	properties = {
		{ id = "Group", editor = false },
		{ id = "ScanlineActiveTime", name = "Scanline Active Time", editor = "number", slider = true, min = 1, max = 10 * 1000, default = 1000 },
		{ id = "ScanlineInactiveTime", name = "Scanline Inctive Time", editor = "number", slider = true, min = 1, max = 10 * 1000, default = 1000 },
		{ id = "ScanlineHeight", name = "Scanline Height", editor = "number", slider = true, min = 1, max = 2 * guim, default = MulDivRound(guim, 4, 100) },
		{ id = "GrainStrength", name = "Grain Strength", editor = "number", slider = true, min = 0, max = 100, default = 50 },
	},
	
	EditorMenubar = "Editors.Art",
	EditorMenubarName = "Object Marking",
}

for i = 0, const.MaxObjectMarkingIDs - 1 or -1 do
	local propertyCategory = string.format("ID: %d", i)
	
	table.iappend(ObjectMarkingParameters.properties, {
		{
			id = string.format("color_%d", i),
			category = propertyCategory,
			name = "Color",
			editor = "color", default = RGBA(128, 128, 128, 128),
		},
		{
			id = string.format("interlaced_color_%d", i),
			category = propertyCategory,
			name = "Interlaced Color",
			editor = "color", default = RGBA(128, 128, 128, 128),
		},
		{
			id = string.format("rim_light_color_%d", i),
			category = propertyCategory,
			name = "Rim Light Color",
			editor = "color", default = RGBA(128, 128, 128, 128),
		},
		{
			id = string.format("scanline_color_%d", i),
			category = propertyCategory,
			name = "Scanline Color",
			editor = "color", default = RGBA(128, 128, 128, 255),
		},
	})
end

local function SetupObjectMarkingParameters(params)
	local paramsPerID = {}
	for i = 0, const.MaxObjectMarkingIDs - 1 or -1 do
		paramsPerID[i] = {
			color = params[string.format("color_%d", i)],
			interlaced_color = params[string.format("interlaced_color_%d", i)],
			rim_light_color = params[string.format("rim_light_color_%d", i)],
			scanline_color = params[string.format("scanline_color_%d", i)]
		}
	end
	SetObjectMarkingParams(params.ScanlineActiveTime, params.ScanlineInactiveTime, params.ScanlineHeight, params.GrainStrength, paramsPerID)
end

function ObjectMarkingParameters:OnEditorSetProperty(prop_id, old_value, ged)
	SetupObjectMarkingParameters(self)
end

function OnMsg.DataLoaded()
	local preset = Presets.ObjectMarkingParameters and Presets.ObjectMarkingParameters.Default and Presets.ObjectMarkingParameters.Default[1]
	if preset then
		SetupObjectMarkingParameters(preset)
	end
end

DefineClass.ContourOuterParameters = {
	__parents = { "PropertyObject" },
	properties = {
		{
			id = "id",
			name = "ID",
			editor = "number", default = 1,
			min = 1, max = const.MaxContourOuterIDs,
			help = "higher number ID means also higher priority"
		},
		{
			id = "color",
			name = "Color",
			editor = "color", default = RGBA(128, 128, 128, 128),
		},
		{
			id = "size",
			name = "Pixel Width",
			editor = "number", min = 0, max = 100, default = 2,
			slider = true,
		},
		{
			id = "overlay",
			name = "Overlay Blending",
			editor = "bool", default = false,
		},
		{
			id = "blink_period",
			name = "Blink Period",
			editor = "number", min = 0, max = 240 * const.Scale.sec, default = 0, scale = "sec",
			slider = true, exponent = 3,
		},
		{
			id = "fadeout_rate",
			name = "Fadeout Rate",
			editor = "number", min = 0.0, max = 1.0, default = 0.0, step = 0.001,
			slider = true, float = true,
		},
	},
	StoreAsTable = true,
}

function ContourOuterParameters:OnEditorSetProperty(prop_id, old_value, ged)
	SetContourOuterIDParams{ [self.id] = self }
end

function OnMsg.DataLoaded()
	local paramsPerID = {
		[0] = { size = 0, color = RGBA(0, 0, 0, 0), overlay = false, blink_period = 0, fadeout_rate = 0.0, }
	}
	for name, data in pairs(const.ContourOuter) do
		paramsPerID[data.id] = data
	end
	SetContourOuterIDParams(paramsPerID)
end

DefineClass.ContourInnerParameters = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "Group", editor = false },
		{ id = "filler_color", name = "Filler", editor = "color", default = RGBA(100, 100, 100, 30), },
		{ id = "contour_color", name = "Contour", editor = "color", default = RGBA(100, 100, 100, 200), },
		
		{ id = "effect_strength", name = "Effect Strength", editor = "number", slider = true, min = 0, max = 255, default = 128, },		
		{ id = "interlacing_strength", name = "Interlacing Strength", editor = "number", slider = true, min = 0, max = 255, default = 128, },
		{ id = "grain_strength", name = "Grain Strength", editor = "number", slider = true, min = 0, max = 255, default = 128, },
		
		{ id = "aberration_shift", name = "Chromatic Aberration Shift", editor = "number", slider = true, min = 0, max = 20, default = 4, },
		{ id = "aberration_strength", name = "Chromatic Aberration Strength", editor = "number", slider = true, min = 0, max = 255, default = 128, },
	},
	
	StoreAsTable = true,
}

local function SetupContourInnerParameters(params)
	hr.ContourInnerFillerColor = params.filler_color
	hr.ContourInnerContourColor = params.contour_color
	hr.ContourInnerGrainAndAberration = RGBA(
		params.grain_strength,
		params.aberration_shift,
		params.aberration_strength,
		0
	)
	hr.ContourInnerMisc = RGBA(
		params.effect_strength,
		params.interlacing_strength,
		0, 0
	)
end

function ContourInnerParameters:OnEditorSetProperty(prop_id, old_value, ged)
	SetupContourInnerParameters(self)
end

function OnMsg.DataLoaded()
	local preset = const.ContourInner and const.ContourInner.Default
	if preset then
		SetupContourInnerParameters(preset)
	end
end


DefineClass.PersistedRenderVars = {
	__parents = { "Preset" },
	properties = {
		{ id = "Group", editor = false },
		{ id = "Active", editor = "bool", help = "Is this the currently active instance of the current PersistedRenderVar group?", default = false, }
	},
	EditorViewPresetPostfix = Untranslated("<select(Active,'',' [active]')>"),
	EditorMenubar = "Editors.Engine",
	EditorMenubarName = "Render vars",
	PresetClass = "PersistedRenderVars",
	group = "PersistedRenderVars",
}

function PersistedRenderVars:GetGroup()
	return self.class
end

function PersistedRenderVars:CopyHRVars()
	for _, prop in ipairs(self.properties) do
		if prop.hr == true then
			hr[prop.id] = self:GetProperty(prop.id)
		elseif type(prop.hr) == "string" then
			hr[prop.hr] = self:GetProperty(prop.id)
		end
	end
end

function PersistedRenderVars:Apply()
	self:CopyHRVars()
end

function PersistedRenderVars:OnEditorSetProperty(prop_id, old_value, ged)
	self:Apply()
end

function PersistedRenderVars:GetActiveInstance()
	local group_list = Presets[self.PresetClass or "PersistedRenderVars"]
	if not group_list then return false end
	local relevant_group = group_list[self.group]
	if not relevant_group then return false end
	for idx, preset in ipairs(relevant_group) do
		if preset.Active then
			return preset
		end
	end
	return relevant_group[1]
end

function PersistedRenderVars:GetById(id, use_any_group)
	local group_list = Presets[self.PresetClass or "PersistedRenderVars"]
	if not group_list then return false end
	local relevant_group = group_list[self.group]
	if relevant_group then
		local found = relevant_group[id]
		if found then return found end
	end

	if use_any_group then
		for _, group in ipairs(group_list) do
			if group[id] then
				return group[id]
			end
		end
	end
end

function PersistedRenderVars:SetActive(value)
	local old_value = self.Active
	local active_preset = self:GetActiveInstance()

	self.Active = value
	if value ~= old_value then
		if value and active_preset ~= self and active_preset then
			active_preset.Active = false
		end
		if not value then
			active_preset = self:GetActiveInstance()
			if active_preset then
				active_preset.Active = true
			end
		end
	end
end

function PersistedRenderVars:GetActive()
	return self.Active
end

function OnMsg.ClassesGenerate(classDefs)
	for name, class in pairs(classDefs) do
		if table.find(class.__parents, "PersistedRenderVars") and class.RetrieveDefaults then
			for _,prop in ipairs(class.properties) do
				if prop.hr and prop.default == nil then
					prop.default = hr[type(prop.hr) == "string" and prop.hr or prop.id]
				end
			end
		end
	end
end

function OnMsg.DataLoaded()
	local classes = ClassLeafDescendantsList("PersistedRenderVars")
	for _, class_name in ipairs(classes) do
		local class = _G[class_name]
		local preset = class:GetActiveInstance() or
			CreatePreset(class_name, class:GenerateUniquePresetId("New" .. class_name))
		preset:SetActive(true)
		preset:Apply()
	end
end

function ColorGradingLUTColorSpaceItems()
	local items = {}
	for item=1,const.ColorSpaceCount do
		items[item] = {
			text = GetColorSpaceName(item - 1),
			value = item - 1
		}
	end
	return items
end

function ColorGradingLUTColorGammaItems()
	local items = {}
	for item=1,const.ColorGammaCount do
		items[item] = {
			text = GetColorGammaName(item - 1),
			value = item - 1
		}
	end
	return items
end

DefineClass.CommonPersistedRenderVars = {
	__parents = {"PersistedRenderVars"},
	group = "CommonPersistedRenderVars",
	properties = {
		{ hr = true, id = "TerrainDistortedMinNormalRange", editor = "number", slider = true, min = 0, max = 10000, scale = 1000, default = 100 },
		{ hr = true, id = "TerrainDistortedMaxNormalRange", editor = "number", slider = true, min = 0, max = 20000, scale = 1000, default = 10 * 1000 },
				
		{ hr = true, id = "ColorGradingLUTSize", editor = "dropdownlist", items = { 16, 32, 64 }, default = hr.ColorGradingLUTSize },
		{ hr = true, id = "ColorGradingLUTColorSpace", editor = "dropdownlist", items = ColorGradingLUTColorSpaceItems, default = hr.ColorGradingLUTColorSpace },
		{ hr = true, id = "ColorGradingLUTColorGamma", editor = "dropdownlist", items = ColorGradingLUTColorGammaItems, default = hr.ColorGradingLUTColorGamma },
		
		{ category = "Atmosphere", name = "Planet Radius", id = "atmosphere_planet_radius", editor = "number", slider = true, scale = "km", default = 6360 * const.Scale.km, min = 100  * const.Scale.km, max = 8000 * const.Scale.km, help = "Default value for that atmosphere simulation parameter." },
		{ category = "Atmosphere", name = "Atmosphere Height", id = "atmosphere_height", editor = "number", slider = true, scale = "km", default = 100 * const.Scale.km, min = 10 * const.Scale.km, max = 150 * const.Scale.km, help = "Default value for that atmosphere simulation parameter." },
		{ category = "Atmosphere", name = "Ozone Layer Height Range", id = "atmosphere_ozone_range", editor = "range", slider = true, scale = "km", default = range(10, 40) * const.Scale.km, min = 1 * const.Scale.km, max = function(self) return self.atmosphere_height end, help = "Default value for that atmosphere simulation parameter." },
		{ category = "Atmosphere", name = "Planet Scale", id = "atmosphere_planet_scale", editor = "number", slider = true, scale = "m", default = 40 * const.Scale.m, min = 1 * const.Scale.m, max = 1000 * const.Scale.m, help = "Default value for that atmosphere simulation parameter." },
		
		{ hr = true, category = "Geometry Heatmap", name = "Color Max", id = "GeometryHeatmapColorMax", editor = "color", default = RGBA(255, 0, 0, 130), },
		{ hr = true, category = "Geometry Heatmap", name = "Color Min", id = "GeometryHeatmapColorMin", editor = "color", default = RGBA(0, 255, 0, 80), },
		{ hr = true, category = "Geometry Heatmap", name = "Vertex Per Pixel Threshold", id = "GeometryHeatmapVertexPerPixelThreshold", editor = "number", min = 1, default = 4, },
		{ hr = true, category = "Geometry Heatmap", name = "Resolution", id = "GeometryHeatmapResolution", editor = "number", min = 1, default = 4, },
		
		{ category = "Debug", id = "UVDensityGridResolution", name = "UV Density Grid Resolution", editor = "number", slider = true, min = 4, max = 4096, default = 32, help = "In pixels.", },
		{ category = "Debug", id = "TextureDensityGridResolution", name = "Texture Density Grid Resolution", editor = "number", slider = true, min = 4, max = 4096, default = 16, help = "In pixels.", },
		
		{ category = "Disable Material Map", id = "DisableBaseColorMap", name = "Base Color", editor = "color", default = RGBA(188, 188, 188, 255), },
		{ category = "Disable Material Map", id = "DisableRMMap", name = "RM", editor = "color", default = RGBA(255, 0, 0, 255), },
		{ category = "Disable Material Map", id = "DisableNormalMap", name = "Normal", editor = "color", alpha = false, default = RGB(0, 0, 255), },
		{ category = "Disable Material Map", id = "DisableAOMap", name = "AO", editor = "number", slider = true, min = 0, max = 255, default = 255, scale = 255, },
		{ category = "Disable Material Map", id = "DisableSIMap", name = "SI", editor = "number", slider = true, min = 0, max = 255, default = 0, scale = 255, },
		{ category = "Disable Material Map", id = "DisableColorizationMap", name = "Colorization", editor = "color", alpha = true, default = RGB(0, 0, 0), },
		
		{ hr = true, category = "Secondary Colorization", id = "SecondaryColorizationPalette1", name = "Palette 1", editor = "rgbrm", alpha = true, default = RGBRM(const.ColorPaletteWhitePoint, 0, 0) },
		{ hr = true, category = "Secondary Colorization", id = "SecondaryColorizationPalette2", name = "Palette 2", editor = "rgbrm", alpha = true, default = RGBRM(const.ColorPaletteWhitePoint, 0, 0) },
  		{ hr = true, category = "Secondary Colorization", id = "SecondaryColorizationPalette3", name = "Palette 3", editor = "rgbrm", alpha = true, default = RGBRM(const.ColorPaletteWhitePoint, 0, 0) },
		-- feel free to insert any other misc/common engine hr vars
	},
}

DefineClass.TerritoryVisualizationPersistentRenderVars = {
	__parents = {"PersistedRenderVars"},
	group = "TerritoryVisualizationPersistentRenderVars",
	properties = {
		{ hr = hr.TerritoryAllowedDifference and true or false, id = "TerritoryAllowedDifference", name = "TerritoryBorder_DetailLevel", editor = "number", slider = true, min = 0, max = 10000, scale = 1000, default = 5000 },
		
		{ hr = hr.TerritoryLineWidth and true or false, id = "TerritoryLineWidth", name = "TerritoryBorder_Width", editor = "number", slider = true, min = 500, max = 10000, scale = 1000, default = 2000 },
		{ hr = hr.TerritoryPercentageOfBorderActive and true or false, id = "TerritoryPercentageOfBorderActive", name = "TerritoryBoder_OutlinePercentage", editor = "number", slider = true, min = 100, max = 900, scale = 1000, default = 300 },
		{ hr = hr.TerritoryLineColorNeutral and true or false, id = "TerritoryLineColorNeutral", name = "TerritoryBorder_MainColor", editor = "color", default = white },
		{ hr = hr.TerritoryPercentageOfBorderActiveSpecial and true or false, id = "TerritoryPercentageOfBorderActiveSpecial", name = "TerritoryBorderControl_Width", editor = "number", slider = true, min = 100, max = 900, scale = 1000, default = 300 },
		{ hr = hr.TerritoryLinesColorPlayer and true or false, id = "TerritoryLinesColorPlayer", name = "TerritoryBorder_PlayerColor", editor = "color", default = white },
		{ hr = hr.TerritoryLinesColorEnemy and true or false, id = "TerritoryLinesColorEnemy", name = "TerritoryBorder_EnemyColor", editor = "color", default = white },
		{ hr = hr.TerritoryBlendAtmosphereTransmittance and true or false, id = "TerritoryBlendAtmosphereTransmittance", name = "TerritoryBlendAtmosphereTransmittance_Percent", editor = "number", default = 50, slider = true, min = 0, max = 100 },
		
		{ hr = hr.TerritoryPercentageOfBorderActiveOuter and true or false, id = "TerritoryPercentageOfBorderActiveOuter", name = "TerritoryBorder_OutlineBlackPercentage", editor = "number", slider = true, min = 0, max = 100, scale = 1000, default = 50 },
		{ hr = hr.TerritoryOuterLineColor and true or false, id = "TerritoryOuterLineColor", name = "TerritoryBorder_OutlineBlackColor", editor = "color", default = black },
		
		{ hr = hr.TerritoryBorderWidth and true or false, id = "TerritoryBorderWidth", editor = "number", name = "MapBorder_Width", slider = true, min = 0, max = 15000, scale = 1000, default = 5000 },
		
		{ hr = hr.TerritoryFogInnerRadius and true or false, id = "TerritoryFogInnerRadius", name = "TerritoryHighlight_RadiusInner", editor = "number", slider = true, min = 0, max = 800000, scale = 1000, default = 20000 },
		{ hr = hr.TerritoryFogOuterRadius and true or false, id = "TerritoryFogOuterRadius", name = "TerritoryHighlight_RadiusOuter", editor = "number", slider = true, min = 0, max = 800000, scale = 1000, default = 40000 },
		{ hr = hr.TerritoryFogColor and true or false, id = "TerritoryFogColor", name = "TerritoryHighlight_Color", editor = "color", default = white },
		
		{ hr = hr.TerritoryDottedLineSegmentLength and true or false, id = "TerritoryDottedLineSegmentLength", name = "TerritoryDottedLine_SegmentLength", editor = "number", slider = true, min = 1000, max = 20000, scale = 1000, default = 5000 },
		{ hr = hr.TerritoryDottedLineSegmentEmptyLength and true or false, id = "TerritoryDottedLineSegmentEmptyLength", name = "TerritoryDottedLine_SegmentEmptyLength", editor = "number", slider = true, min = 1000, max = 20000, scale = 1000, default = 3000 },
		{ hr = hr.TerritoryDottedLineGeometryWidth and true or false, id = "TerritoryDottedLineGeometryWidth", name = "TerritoryDottedLine_GeometryWidth", editor = "number", slider = true, min = 500, max = 10000, scale = 1000, default = 2000 },
		{ hr = hr.TerritoryDottedLineColor and true or false, id = "TerritoryDottedLineColor", name = "TerritoryDottedLine_Color", editor = "color", default = white },
		{ hr = hr.TerritoryDottedLinePercentageOfGeometryForColor and true or false, id = "TerritoryDottedLinePercentageOfGeometryForColor", name = "TerritoryDottedLine_PercentageOfGeometryForColor", editor = "number", slider = true, min = 10, max = 90, default = 90 },
		{ hr = hr.TerritoryDottedLinePercentageOfGeometryForOutline and true or false, id = "TerritoryDottedLinePercentageOfGeometryForOutline", name = "TerritoryDottedLine_PercentageOfGeometryForOutline", editor = "number", slider = true, min = 1, max = 10, default = 10 },
		{ hr = hr.TerritoryDottedLineOutlineColor and true or false, id = "TerritoryDottedLineOutlineColor", name = "TerritoryDottedLineOutline_Color", editor = "color", default = black },
		
		{ hr = true, id = "IsoLinesHeightDensity", editor = "number", slider = true, min = 1000, max = 20000, scale = 1000, default = 5000 },
		{ hr = true, id = "IsoLineAllowedMagnitude", editor = "number", slider = true, min = 1000, max = 20000, scale = 1000, default = 3000 },
		{ hr = true, id = "IsoLinesColor", editor = "color", default = white },
	},
}

if const.UseDistanceFading then
	AppendClass.CommonPersistedRenderVars = {
		properties = {
			{ hr = true, category = "Distance Fading", name = "Auto Distance (m)", id = "AutoFadeDistance", editor = "number", slider = true, min = 1, max = 500, default = hr.AutoFadeDistance, help = "The distance in meters at which an object with axis aligned bounding box diagonal of one meter [dx dy dz].Len() fades completelly." },
			{ hr = true, category = "Distance Fading", name = "Min Auto Distance (m)", id = "MinAutoFadeDistance", editor = "number", slider = true, min = 1, max = 500, default = hr.MinAutoFadeDistance, help = "Clamps auto fade distance calculations for small objects." },
		},
	}
end

DefineClass.AlignmentGridRenderVars = {
	__parents = {"PersistedRenderVars"},
	group = "AlignmentGridRenderVars",
	properties = {
		{ id = "AlignmentGridActiveMinOpacity", name = "Min visible opacity", editor = "number", slider = true, min = 0, max = 100, scale = 1, default = 40 },
		{ id = "AlignmentGridActiveMaxOpacity", name = "Max visible opacity", editor = "number", slider = true, min = 0, max = 100, scale = 1, default = 80 },
		
		{ id = "AlignmentGridDepthFadeoutDistance", name = "Depth fadeout distance", editor = "number", slider = true, min = 0, max = 1000, scale = 1, default = 100 },
		{ id = "AlignmentGridLineThicknessDefault", name = "Unselected line thickness", editor = "number", slider = true, min = 1, max = 100, scale = 1, default = 10 },
		{ id = "AlignmentGridLineThicknessSelected", name = "Selected line thickness", editor = "number", slider = true, min = 1, max = 100, scale = 1, default = 30 },
		{ id = "AlignmentGridLineOpacity", name = "Line opacity", editor = "number", slider = true, min = 0, max = 1000, scale = 1, default = 1000 },

	},
}

function AlignmentGridRenderVars:Apply()
	if not CurrentMap then return end
	
	ForEachAlignmentGrid(function(grid)
		grid:UpdateShaderUniforms(GetTerrainCursor())
	end)
end

function ToggleHR( param )
	if hr[param] == nil then return end
	if hr[param] == 0 then 
		hr[param] = 1 
	else 
		hr[param] = 0 
	end
	return hr[param] == 1
end