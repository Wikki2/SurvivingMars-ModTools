if config.EnvironmentSoundsEnabled then

const.EnvironmentSoundTileSize = 8 * guim
DefineMapComputeGrid("EnvironmentSoundGrid", 16, const.EnvironmentSoundTileSize, "U", config.BiomeGridSaveInMap, true)
PersistableMapVars.EnvironmentSoundGrid = true

function OnMsg.PrepareMapGridsForSave(map)
	local biome_grid = MapGridGetRef(map, "BiomeGrid")
	local env_sounds_grid = MapGridGetRef(map, "EnvironmentSoundGrid")

	local resample_grid = GridDest(env_sounds_grid)
	GridResampleMode(biome_grid, resample_grid)
	
	local remap = {}
	ForEachPreset("Biome", function(biome_preset) 
		local env_sound_preset = FindPreset("EnvironmentSoundPreset", biome_preset.EnvironmentSoundPreset)
		local env_sound_idx = env_sound_preset and env_sound_preset.grid_value or 0
		remap[biome_preset.grid_value] = env_sound_idx
	end)
	
	GridReplace(resample_grid, env_sounds_grid, remap)
end

DefineConstInt("EnvironmentSounds", "SoundFadeTime", 1, "sec", "Sound fade time.")
DefineConstInt("EnvironmentSounds", "UpdateInterval", 1, "sec", "Update interval for stereo environment sound changes.")
DefineConstInt("EnvironmentSounds", "PositionalUpdateIntervalMin", 2, "sec", "Min update interval for positional environment sound changes.")
DefineConstInt("EnvironmentSounds", "PositionalUpdateIntervalMax", 7, "sec", "Max update interval for positional environment sound changes.")
DefineConstInt("EnvironmentSounds", "SampleStepSize", 6, "m", "EnvironmentSound grid sample step.")
DefineConstInt("EnvironmentSounds", "MaximumWatchedAreaRadius", 300, "m", "Watched radius from screen center at MaxRadiusHeight above terrain. (Added to MinimumWatchedAreaRadius)")
DefineConstInt("EnvironmentSounds", "MinimumWatchedAreaRadius", 30, "m", "Watched radius from screen when closest to terrain.")
DefineConstInt("EnvironmentSounds", "MaxRadiusHeight", 30, "m", "The height at witch the maximum watched radius is applied.")
DefineConstInt("EnvironmentSounds", "MaxAttenuationHeight", 70, "m", "The height at which sounds' volume is completely faded out.")
DefineConstInt("EnvironmentSounds", "UpdateDistThreshold", 2, "m", "The distance at which the listener must move in order for an update in the stereo environment sounds to take place.")
DefineConstInt("EnvironmentSounds", "LoudDistanceRange", 150, "%", "The randomized positional sounds distance as percentage of the loud distances.")
DefineConstInt("EnvironmentSounds", "LoudDistanceMin", 50, "%", "The min positional sounds distance as percentage of the loud distances.")
DefineConstInt("EnvironmentSounds", "CameraMinHigh", 250, "m", "The minimum height at which the camera is considered High.")

local consts = const.EnvironmentSounds
local EnvironmentSoundType = "Environment_Loops"
local EnvironmentSound2Type = "Environment_Loops2"


MapVar("PositionalSoundsThread", false)
MapVar("EnvSoundsSortedCache", false)

if FirstLoad then
	EnvironmentSounds = false
	StereoEnvironmentSounds = false
end

function FillEnvironmentSounds()
	EnvironmentSounds = {}
	ForEachPreset("EnvironmentSoundPreset", function(preset) 
		EnvironmentSounds[preset.grid_value] = preset
	end)
end


----- EnvironmentSoundPreset

local max_value = const.MaxBiomeValue
DefineClass.EnvironmentSoundPreset = {
	__parents = { "Preset", },
	properties = {
		{ id = "grid_value", name = "Grid Value", editor = "number", default = 0, min = 0, max = max_value, read_only = true, help = "Value stored in the EnvironmentSound grid.", },
		{ id = "_", editor = "help", help = "The system chooses a sound to play based on a 'match' score, which depends on the game states specified in each rule below.\n\nMatching <frame CommonAssets/UI/round-frame-20.tga 9 9 9 9 82 164 82 2 1>ACTIVE</frame> game states are worth 2 points, and matching <frame CommonAssets/UI/round-frame-20.tga 9 9 9 9 164 82 82 2 1>INACTIVE</frame> states are worth 1. The sound with the highest score is played, and in case of a tie, the one with the highest SortKey 'wins'." },
		{ id = "EnvironmentSounds", name = "Environment sounds", editor = "nested_list", default = false, base_class = "EnvironmentSoundRule", },
	},
	GlobalMap = "EnvironmentSoundPresets",
	EditorView = Untranslated("<id> <color 0 128 0><grid_value></color>"),
	EditorMenubar = "Editors.Audio",
	EditorMenubarName = "Environment sounds",
	EditorCustomActions = {
		{
			FuncName = "ToggleDebugOverlay",
			Icon = "CommonAssets/UI/Ged/camera.tga",
			Name = "Toggle debug overlay.",
			Rollover = "Toggles the debug overlay for the environment sounds grid.",
		},
		{
			FuncName = "ToggleForceSoundPreset",
			Icon = "CommonAssets/UI/Ged/play.tga",
			Name = "Force play selected preset",
			Rollover = "Forces the selected preset to always be played. A second click stops forcing the sound."
		}
	},
}

function EnvironmentSoundPreset:__paste(...)
	local res = Preset.__paste(self, ...)
	res.grid_value = nil
	return res
end

function EnvironmentSoundValueToPreset()
	local map = {}
	ForEachPreset("EnvironmentSoundPreset", function(preset, group, map)
		local value = preset.grid_value
		if value <= 0 then
			--
		elseif map[value] then
			print("EnvironmentSoundPreset value", value, "collision", map[value].id, "/", preset.group, "-", preset.id)
		else
			map[value] = preset
		end
	end, map)
	return map
end

if FirstLoad then
	ForcedPresetId = false
end

function ToggleForceSoundPreset(ged)
	if not IsKindOf(ged.selected_object, "EnvironmentSoundPreset") then return end
	if ForcedPresetId then
		ForcedPresetId = false
		GedSetUiStatus("force_env_sound")
	else
		ForcedPresetId = ged.selected_object.id
		GedSetUiStatus("force_env_sound", "Forcing " .. ForcedPresetId)
	end
end

if Libs.DevToolsPublic then
	function EnvironmentSoundPreset:PostLoad()
		self:AssignGridValue()
	end

	function EnvironmentSoundPreset:AssignGridValue(forced)
		if forced then
			self.grid_value = nil
		elseif self.grid_value > 0 then
			return
		end
		local value = 0
		ForEachPreset("EnvironmentSoundPreset", function(p)
			value = Max(value, p.grid_value)
		end)
		if value < max_value then
			self.grid_value = value + 1
			UpdateGridValueToEnvironmentSoundPresetsCache()
			return
		end
		local map = EnvironmentSoundValueToPreset()
		for i = 1, max_value do
			if not map[i] then
				self.grid_value = i
				UpdateGridValueToEnvironmentSoundPresetsCache()
				return
			end
		end
		assert(false, "No more environment sound grid values available!")
		self.grid_value = -1
		UpdateGridValueToEnvironmentSoundPresetsCache()
	end
	
	if FirstLoad then
		GridValueToEnvironmentSoundPresets = {}
	end
	
	function UpdateGridValueToEnvironmentSoundPresetsCache()
		local cache = GridValueToEnvironmentSoundPresets
		table.clear(cache)
		ForEachPreset("EnvironmentSoundPreset", function(preset)
			cache[preset.grid_value] = table.create_add(cache[preset.grid_value], preset.id)
		end)
	end
	
	function OnMsg.DataChanged(classes)
		if not classes or classes.EnvironmentSoundPreset then
			UpdateGridValueToEnvironmentSoundPresetsCache()
		end
	end
	
	function EnvironmentSoundPreset:GetCollisionPreset()
		local presets_with_value = GridValueToEnvironmentSoundPresets[self.grid_value]
		if #presets_with_value > 1 then
			return presets_with_value[1] ~= self.id and presets_with_value[1] or presets_with_value[2]
		end
	end
	
	function EnvironmentSoundPreset:GetError()
		local collision = self:GetCollisionPreset()
		if collision then
			return print_format("EnvironmentSoundPreset value collision with", collision.group, "-", collision.id)
		end
	end
	
	function EnvironmentSoundPreset:FixCollision()
		if self:GetCollisionPreset() then
			self:AssignGridValue(true)
		end
	end
end -- Libs.DevToolsPublic


----- EnvironmentSoundRule

DefineClass.EnvironmentSoundRule = {
	__parents = { "PropertyObject", },
	__generated_by_class = "ClassDef",

	properties = {
		{ id = "EnvironmentSound", name = "Environment sound", 
			editor = "preset_id", default = false, preset_class = "SoundPreset", preset_group = "Environment_Loops", },
		{ id = "EnvironmentSound2", name = "Environment sound 2", 
			editor = "preset_id", default = false, preset_class = "SoundPreset", preset_group = "Environment_Loops", },
		{ id = "PeriodicSounds", name = "Periodic sounds", 
			editor = "preset_id_list", default = {}, preset_class = "SoundPreset", preset_group = "Environment_Positional", item_default = "", add_prop = true, prop_default = 100, },
		{ id = "GameStates", name = "Game states", 
			editor = "set", default = false, three_state = true, items = function (self) return GetGameStateFilter() end, },
		{ id = "SortKey", name = "Sort key", editor = "number", default = 0, 
			help = "A number used to sort items in ascending order when there are ties scores." },
		{id = "CameraHeight", name = "Camera height", editor = "choice", default = "Low", items = {"Low", "High", "Any"},
			help = "If the current camera height matches this property then it adds +2 to the score. Any means that the current camera height is disregarded and the +2 is added."},
	},
	
	EditorView = Untranslated("<def(EnvironmentSound,'[none]')>, <def(EnvironmentSound2,'[none]')><threestateset(GameStates,', ','not ',' when [',']')><opt_amount(count(PeriodicSounds),', ',' periodic')>"),
}

local function WeightSounds(sounds_table, game_state)
	game_state = game_state or GameState
	local _, _, z = GetListenerPos()
	local camera_height = (z / guim) >= consts.CameraMinHigh and "High" or "Low"

	local weighted_sounds = {}
	for _, rule in ipairs(sounds_table) do
		local weight = 0
		for state, active in pairs(rule.GameStates) do
			local game_state_active = game_state[state] or false
			if active ~= game_state_active then
				goto skip_rule
			else
				-- matching active game states gives bigger bonus than inactive
				local bonus = active and 2 or 1
				weight = weight + bonus
			end
		end

		if rule.CameraHeight == "Any" or camera_height == rule.CameraHeight then
			weight = weight + 2
		end
		
		table.insert_sortedby_field(weighted_sounds, { rule = rule, weight = weight }, "weight")
		::skip_rule::
	end
	
	return weighted_sounds
end

local function PopulateAvailableEnvSoundsCache(map)
	map = map or CurrentMap
	if not map or map.EnvSoundsSortedCache then return end
	
	map.EnvSoundsSortedCache = {}
	for id, env_sound_preset in pairs(EnvironmentSounds) do
		local weighted_sounds = WeightSounds(env_sound_preset.EnvironmentSounds)
		if #weighted_sounds > 0 then
			-- get all sound rules with weight equal to the best weight and apply the SortKey
			weighted_sounds = table.imap(table.ifilter(weighted_sounds, function(_, value) return value.weight == weighted_sounds[#weighted_sounds].weight end),
											function(value) value.weight = value.weight + (value.rule.SortKey or 0) return value end)
			table.sortby_field_descending(weighted_sounds, "weight")
		end
		
		map.EnvSoundsSortedCache[id] = weighted_sounds
	end
end

function EnvironmentSoundRule:GetError()
	local parent = GetParentTable(self)
	local rules = table.ifilter(parent, function(n, item) return item.EnvironmentSound end)
	-- check if sounds are the correct type
	for _, rule in ipairs(rules) do
		if rule.EnvironmentSound and SoundPresets[rule.EnvironmentSound] and SoundPresets[rule.EnvironmentSound].type ~= EnvironmentSoundType then
			return "Environment sound should have type Environment_Loops"
		end
		if rule.EnvironmentSound2 and SoundPresets[rule.EnvironmentSound2] and SoundPresets[rule.EnvironmentSound2].type ~= EnvironmentSound2Type then
			return "Environment sound 2 should have type Environment_Loops2"
		end
	end

	-- checks for multiple EnvironmentSoundRules with the same evaluation, which presents an ambiguity over which sound is chosen
	if #rules > 1 then
		local game_states = {} -- only care about game states that are actually checked by the EnvironmentSoundRules
		local camera_heights
		for _, rule in ipairs(rules) do
			for key in pairs(rule.GameStates) do
				game_states[key] = true
			end
			camera_heights = table.create_add_unique(camera_heights, rule.CameraHeight)
		end
		game_states = table.keys(game_states)
		if #game_states > 0 or #camera_heights > 1 then
			for i = 0, 2^#game_states - 1 do
				local binary_state = i
				local test_state = {}
				for state_idx, state_id in ripairs(game_states) do
					if (binary_state % 2) > 0 then
						test_state[state_id] = true
					end
					binary_state = binary_state / 2
				end
				
				local weighted_sounds = WeightSounds(rules, test_state)
				if #weighted_sounds > 1 then
					local first_choice = weighted_sounds[#weighted_sounds]
					local second_choice = weighted_sounds[#weighted_sounds - 1]
					if (first_choice.rule == self or second_choice.rule == self) and (first_choice.weight + first_choice.rule.SortKey) == (second_choice.weight + second_choice.rule.SortKey) then
						return "Equivalent weights when GameState = { " .. table.concat(table.keys(test_state), ", ") .. " }. Use the Sort Key property to resolve."
					end
				end
			end
		else
			return "Multiple environment sounds are defined, but no Game States are checked for any of them and the Camera Heights are the same.\nThe first sound will always be played."
		end
	end
end


----- Biome preset

AppendClass.Biome = {
	properties = {
		{ category = "EnvironmentSounds", id = "EnvironmentSoundPreset", name = "Environment sound preset", editor = "preset_id", default = false, preset_class = "EnvironmentSoundPreset"},
	},
}

function SelectEnvironmentSound(map, env_sound_id, positional)
	local env_sound_preset = EnvironmentSounds[env_sound_id]
	if not env_sound_preset then return end
	
	PopulateAvailableEnvSoundsCache(map)
	local weighted_sounds = map.EnvSoundsSortedCache[env_sound_id]
	if #weighted_sounds > 0 then
		local rule = weighted_sounds[1].rule
		if positional then
			local sound = table.weighted_rand(rule.PeriodicSounds, 2)
			return sound and sound[1]
		end
		return rule.EnvironmentSound, rule.EnvironmentSound2
	end
	
	return false
end

function GetEnvironmentSounds(map, positional, sounds, sounds2)
	local sound_grid = map.EnvironmentSoundGrid
	if not sound_grid then return end
	if not EnvironmentSounds then FillEnvironmentSounds() end
	if ForcedPresetId then 
		local sound, sound2 = SelectEnvironmentSound(map, table.find(EnvironmentSounds, "id", ForcedPresetId), positional)
		return (sound and table.create_set({}, sound, 100)), (sound2 and table.create_set({}, sound2, 100))
	end

	local x, y, z = GetListenerPos()
	assert(z)
	if not z then return end
	
	local height = z - terrain.GetSurfaceHeight(map, x, y)
	local radius = MapRange(height, consts.MaximumWatchedAreaRadius, consts.MinimumWatchedAreaRadius, consts.MaxRadiusHeight, 0) -- compute radius according to listener pos height above the terrain
	local sample_step = consts.SampleStepSize
	local channels = table.get(SoundTypePresets, EnvironmentSoundType, "channels") or 1 -- this is the maximum number of mixed env stereo sounds
	local w, h = map:GetMapSize()
	-- include the center point
	
	local sound_counters = sound_grid:levels_around(x, y, radius, w, h, sample_step, channels) 
	if not next(sound_counters) then return end
	
	local total_number, max_count = 0, 0 -- used to calculate the percent coverage(weight)
	for id, count in pairs(sound_counters) do
		total_number = total_number + count
		if not EnvironmentSounds[id] then
			sound_counters[id] = nil
		else
			max_count = Max(max_count, count)
		end
	end
	sounds = sounds or {}
	sounds2 = sounds2 or {}
	local normalize_coef = 100 - MulDivRound(max_count, 100, total_number)
	for id, count in pairs(sound_counters) do
		local sound, sound2 = SelectEnvironmentSound(map, id, positional)
		if sound then
			local percent_coverage = MulDivRound(count, 100, total_number) -- normalized volume based on the occurrence frequency of the sound preset in the radius
			local weight = percent_coverage + normalize_coef
			sounds[sound] = Max(sounds[sound] or 0, weight)
			if sound2 then 
				sounds2[sound2] = sounds[sound] 
			end
		end
	end
	
	return sounds, sounds2
end

local function calc_attenuation(map)
	map = map or CurrentMap
	local x, y, z = GetListenerPos()
	local height = z - terrain.GetSurfaceHeight(map, x, y)
	return MapRange(height, 100, 0, consts.MaxAttenuationHeight, 0)
end

function PlayPositionalEnvironmentSound(map, sound, percent_coverage)
	local sound_preset = SoundPresets[sound]
	if not sound_preset then return false end
	percent_coverage = percent_coverage or 100
	local loud_dist = sound_preset.loud_distance == 0 and table.get(SoundTypePresets, sound_preset.type, "loud_distance") or sound_preset.loud_distance
	local x, y = GetListenerPos()
	local radius = (consts.LoudDistanceMin * loud_dist + AsyncRand(consts.LoudDistanceRange * loud_dist)) / 100
	local dx, dy = RotateRadius(radius, AsyncRand(360*60), point30, true)
	local pos = point(x + dx, y + dy, terrain.GetSurfaceHeight(map, x, y))
	local attenuation = Min(percent_coverage, calc_attenuation(map))
	return PlaySound(sound, sound_preset.type, MulDivRound(sound_preset.volume, percent_coverage - attenuation, 100), 0, false, pos, loud_dist)
end

function PlayEnvironmentSound(map, sound, percent_coverage)
	local sound_preset = SoundPresets[sound]
	if not sound_preset then return false end
	percent_coverage = percent_coverage or 100
	local attenuation = Min(percent_coverage, calc_attenuation(map))
	return PlaySound(sound, sound_preset.type, MulDivRound(sound_preset.volume, percent_coverage - attenuation, 100), consts.SoundFadeTime)
end

function StopEnvironmentSound(sound_handle) 
	SetSoundVolume(sound_handle, -1, consts.SoundFadeTime)
end

function SetEnvironmentSoundVolume(map, sound, sound_handle, percent_coverage)
	local sound_preset = SoundPresets[sound]
	if not sound_preset or not sound_handle then return false end
	percent_coverage = percent_coverage or 100
	local attenuation = Min(percent_coverage, calc_attenuation(map))
	SetSoundVolume(sound_handle, MulDivRound(sound_preset.volume, percent_coverage - attenuation, 100), consts.SoundFadeTime)
end

local ListenerPos
local CameraHeight

if not config.DisableEnvironmentSounds then

local function PlaySounds(map, env_sounds, playing_count, channels, playing)
	-- play new sounds if there are free channels
	for env_sound_id, weight in pairs(env_sounds) do
		-- no more sounds than channels!
		if playing_count >= channels then
			return
		end
		if not playing[env_sound_id] then
			local sound_handle = PlayEnvironmentSound(map, env_sound_id, weight)
			if sound_handle then
				playing[env_sound_id] = sound_handle
				playing_count = playing_count + 1
			end
		end
	end
end

RealTimeRepeat("EnvironmentSounds", consts.UpdateInterval, function()
	local map = CurrentMap
	if not map or not map.EnvironmentSoundGrid then
		WaitMsg("CurrentMapChangeDone")
		return -1
	end
	
	-- TODO: make update frequency adaptive to the camera movement speed - using a fixed interval is inadequate
	local x, y, z = GetListenerPos()
	-- don't update unless there is a sufficient change in the listener's pos
	if not ListenerPos then
		ListenerPos = point(x, y, z)
	elseif IsCloser(ListenerPos, x, y, z, consts.UpdateDistThreshold) then
		return
	else
		ListenerPos:InplaceSet(x, y, z)
	end

	local camera_height = (ListenerPos:z() >= consts.CameraMinHigh) and "High" or "Low"
	if not CameraHeight or CameraHeight ~= camera_height then
		CameraHeight = camera_height
		CurrentMap.EnvSoundsSortedCache = false
	end

	local env_sounds, env_sounds2 = GetEnvironmentSounds(map)
	local channels = table.get(SoundTypePresets, EnvironmentSoundType, "channels") or 1
	local channels2 = table.get(SoundTypePresets, EnvironmentSound2Type, "channels") or 1
	local playing = StereoEnvironmentSounds or {}
	StereoEnvironmentSounds = playing
	local playing_count, playing_count2 = 0, 0
	
	for env_sound_id, sound_handle in pairs(playing) do
		local weight = table.get(env_sounds, env_sound_id) or table.get(env_sounds2, env_sound_id)
		if not weight then
			-- remove sounds that are no longer in the radius
			StopEnvironmentSound(sound_handle)
			playing[env_sound_id] = nil
		else
			if not IsSoundPlaying(sound_handle) then
				--assert(false, string.format("Sound with id = %s and handle = %d marked as playing is actually not playing!", env_sound_id, sound_handle))
				playing[env_sound_id] = nil
				goto continue
			end
			SetEnvironmentSoundVolume(map, env_sound_id, sound_handle, weight)

			if table.get(env_sounds, env_sound_id) then 
				playing_count = playing_count + 1
			else
				playing_count2 = playing_count2 + 1
			end
		end
		::continue::
	end
	
	PlaySounds(map, env_sounds, playing_count, channels, playing)
	PlaySounds(map, env_sounds2, playing_count2, channels2, playing)
end)

RealTimeRepeat("EnvironmentPositionalSounds", nil, function()
	local map = CurrentMap
	if not map or not map.EnvironmentSoundGrid then
		WaitMsg("CurrentMapChangeDone")
		return
	end
	
	local positional_sounds = GetEnvironmentSounds(map, "positional")
	for sound, weight in pairs(positional_sounds) do
		-- no need to keep track for now, they will be played if there is a free channel
		PlayPositionalEnvironmentSound(map, sound, weight)
	end
		
	return AsyncRand(consts.PositionalUpdateIntervalMin, consts.PositionalUpdateIntervalMax)
end)

end -- if not config.DisableEnvironmentSounds then

-- stop any leftover sounds when loading a new map
function ResetEnvironmentSounds()
	local playing = StereoEnvironmentSounds
	for sound_id, sound_handle in pairs(playing) do
		StopEnvironmentSound(sound_handle)
		playing[sound_id] = nil
	end
	
	ListenerPos = false
end

function OnMsg.CurrentMapChange(map_slot, map)
	ResetEnvironmentSounds()
	if map then
		map.EnvSoundsSortedCache = false
	end
end

function OnMsg.GameStateChanged(changed)
	for _, map in ipairs(LoadedMaps) do
		map.EnvSoundsSortedCache = false
	end
end


----- Environmment sounds grid debug overlay

if FirstLoad then
	EnvironmentSoundsGridInspector = false
end

function ToggleDebugOverlay()
	if not EnvironmentSoundsGridInspector then
		EnvironmentSoundsGridInspector = EnvironmentSoundsGridInspect:new()
	end
	EnvironmentSoundsGridInspector:ToggleInspect()
end

DefineClass.EnvironmentSoundsGridInspect = {
	__parents = {"GridInspect"},
}

function EnvironmentSoundsGridInspect:GetInspectInfo()
	local grid = MapGridGetRef(CurrentMap, "EnvironmentSoundGrid")
	if not grid then return end
	
	local ValueToPreset = EnvironmentSoundValueToPreset()
	local on_move = function(pos)
		local mx, my = pos:xy()
		local gvalue = GridMapGet(grid, mx, my)
		local tmp = { "Grid value: " .. gvalue, "Preset id: " .. (ValueToPreset[gvalue] and ValueToPreset[gvalue].id or "") }
		return table.concat(tmp, "\n")
	end
	local palette = {}
	FillColorTableHSB(palette, 1, #ValueToPreset)
	table.shuffle(palette)

	return grid, palette, on_move
end

function EnvironmentSoundsGridInspect:GetFullName()
	return "Environment sounds grid"
end

function OnMsg.GedClosing(ged_id)
	if GedConnections[ged_id].app_template == EnvironmentSoundPreset.GedEditor then
		if EnvironmentSoundsGridInspector and IsValidThread(EnvironmentSoundsGridInspector.inspect_thread) then
			DbgStopInspect()
			DbgShowTerrainGrid(false)
			return
		end
	end
end

function OnMsg.EnvironmentSoundGridModified()
	if EnvironmentSoundsGridInspector then
		EnvironmentSoundsGridInspector:RestartInspect()
	end
end

end -- if config.EnvironmentSoundsEnabled