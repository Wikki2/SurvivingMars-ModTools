DefineClass.FrostDef = {
	__parents = { "Preset" },

	lightmodel_feature = "frost",
	lightmodel_category = "Frost",
	group = "LightmodelFrost",
	properties = {
		{ name = "Curve", id = "frost_curve", editor = "curve4", default = MakeLine(0, 1000), ordered_y = true, },
		{ id = "_frost_help", editor = "help", help = "Use both the texture (CommonAssets/System/FrostNoise.dds) and the lightmodel frost settings to tweak the new algorithm.", dont_save = true, read_only = true, },
		{ name = "Strength", id = "frost_strength", editor = "number", slider = true, scale = 100, min = 0, max = 100, default = 0, help = "How strong will the frost get" },
		
		{ name = "Base Color", id = "material_base_color", editor = "color", default = RGB(203, 203, 203), scale = 100, },
		{ name = "Roughness", id = "material_roughness", editor = "number", float = true, step = 0.001, slider = true, default = 0, min = 0, max = 1, },
		{ name = "Metallic", id = "material_metallic", editor = "number", float = true, step = 0.001, slider = true, default = 0, min = 0, max = 1, },
	
		{ category = "Default Noise", name = "Iterations", id = "default_noise_iterations", editor = "number", slider = true, default = 7, min = 1, max = 7, },
		{ category = "Default Noise", name = "Base Frequency", id = "default_noise_base_frequency", editor = "number", float = true, step = 0.0001, exponent = 2, slider = true, default = 0.4, min = 0, max = 1 },
		{ category = "Default Noise", name = "Base Amplitude", id = "default_noise_base_amplitude", editor = "number", float = true, step = 0.001, exponent = 2, slider = true, default = 3.5, min = 0, max = 16, },
		{ category = "Default Noise", name = "Persistance", id = "default_noise_persistance", editor = "number", float = true, step = 0.0001, exponent = 2, slider = true, default = 1, min = 0, max = 16, },
		
		{ category = "Terrain Noise", name = "Iterations", id = "terrain_noise_iterations", editor = "number", slider = true, default = 3, min = 1, max = 4, },
		{ category = "Terrain Noise", name = "Base Frequency", id = "terrain_noise_base_frequency", editor = "number", float = true, step = 0.0001, exponent = 2, slider = true, default = 2.0, min = 0, max = 16 },
		{ category = "Terrain Noise", name = "Base Amplitude", id = "terrain_noise_base_amplitude", editor = "number", float = true, step = 0.001, exponent = 2, slider = true, default = 3.5, min = 0, max = 16, },
		{ category = "Terrain Noise", name = "Persistance", id = "terrain_noise_persistance", editor = "number", float = true, step = 0.0001, exponent = 2, slider = true, default = 1, min = 0, max = 16, },
	},
	CrossRefPresets = {
		"LightmodelPreset",
	},
	
	GlobalMap = "FrostPresets"
}

if FirstLoad then
	EngineDefineSceneParam({ id = "FrostCurveX", elements = 4, type = "float" })
	EngineDefineSceneParam({ id = "FrostCurveY", elements = 4, type = "float" })
end

AppendClass.Lightmodel = {
	properties = {
		{ category = "Frost", id = "frost", name = "Frost", editor = "preset_id", default = false, preset_class = "FrostDef" },
	},
}

function OnMsg.LightmodelSetSceneParams(map, view, lm_buf, time, start_offset)
	local preset = FrostPresets[lm_buf.frost] or FrostPresets.Default or FrostDef
	
	SetFrostStrength(map, "Lightmodel", preset.frost_strength, view, time, start_offset)
	for key, value in ipairs(preset.frost_curve) do
		SetSceneParamVector(view, "FrostCurveX", key - 1, value:x() / 1000.0, time, start_offset)
		SetSceneParamVector(view, "FrostCurveY", key - 1, value:y() / 1000.0, time, start_offset)
	end
	
	SetSceneParamColor(view, "FrostColor", preset.material_base_color, time, start_offset)
	SetSceneParam(view, "FrostRoughness", preset.material_roughness, time, start_offset)
	SetSceneParam(view, "FrostMetallic", preset.material_metallic, time, start_offset)
	
	SetSceneParam(view, "FrostNoiseTerrainIterations", preset.terrain_noise_iterations, time, start_offset)
	SetSceneParam(view, "FrostNoiseTerrainBaseFrequency", preset.terrain_noise_base_frequency, time, start_offset)
	SetSceneParam(view, "FrostNoiseTerrainBaseAmplitude", preset.terrain_noise_base_amplitude, time, start_offset)
	SetSceneParam(view, "FrostNoiseTerrainPersistance", preset.terrain_noise_persistance, time, start_offset)
	
	SetSceneParam(view, "FrostNoiseDefaultIterations", preset.default_noise_iterations, time, start_offset)
	SetSceneParam(view, "FrostNoiseDefaultBaseFrequency", preset.default_noise_base_frequency, time, start_offset)
	SetSceneParam(view, "FrostNoiseDefaultBaseAmplitude", preset.default_noise_base_amplitude, time, start_offset)
	SetSceneParam(view, "FrostNoiseDefaultPersistance", preset.default_noise_persistance, time, start_offset)
end

function FrostDef:OnEditorSetProperty(prop_id, old_value, ged)
	local lightmodel = CurrentMap and CurrentMap.CurrentLightmodel[1]
	if lightmodel and lightmodel:EditorCheck() and lightmodel.frost == self:GetId() then
		DoSetLightmodel(CurrentMap, 1, lightmodel, 0)
		DelayedCall(CurrentMap, 300, function(object)
			Msg("LightmodelChange", CurrentMap, 1, object, 0, object)
		end, lightmodel)
	end
end

DefineClass.TemperatureVisualizationInvariant = {
	__parents = { "Object" },
	flags = { cofComponentCustomData = true },
}

function TemperatureVisualizationInvariant:Init()
	self:SetHeat(255)
end

function HeatCursor(value)
	local map_size = point(terrain.GetMapSize())
	local grid_size = point(g_HeatGrid:size())
	local cursor_pos = GetTerrainCursor()
	local grid_pos_x = cursor_pos:x() / (map_size:x() / grid_size:x())
	local grid_pos_y = cursor_pos:y() / (map_size:y() / grid_size:y())
	g_HeatGrid:set(grid_pos_x, grid_pos_y, value)
	TemperatureVisualization.Invalidate()
end

MapVar("s_FrostStrengths", setmetatable({}, weak_keys_meta))

local function FindActiveFrostStrength(map)
	local result = 0
	for _, s in pairs(map.s_FrostStrengths) do
		if result < s then
			result = s
		end
	end
	return result
end

function OnMsg.PostLoadGame()
	if not CurrentMap then return end
	SetSceneParam(1, "FrostStrength", FindActiveFrostStrength(CurrentMap), 0, 0)
end

function SetFrostStrength(map, reason, strength, view, time, offset)
	reason = reason or false
	view = view or 1
	time = time or GameTime() > 0 and 30000 or 0
	offset = offset or 0
	if strength > 0 then
		map.s_FrostStrengths[reason] = strength
		if strength < FindActiveFrostStrength(map) then
			return
		end
	else
		if map.s_FrostStrengths[reason] == nil then
			return
		end
		map.s_FrostStrengths[reason] = nil
		strength = FindActiveFrostStrength(map)
	end
	SetSceneParam(view, "FrostStrength", strength, time, offset)
end

