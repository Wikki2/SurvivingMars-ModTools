GameVar("ColdWavesDisabled", false)
GameVar("DustStormsDisabled", false)
GameVar("MeteorStormsDisabled", false)

function OnMsg.TerraformThresholdPassed(id, reached)
	local map = MainMap
	if id == "ColdWaveStop" then
		ColdWavesDisabled = reached
		RemoveOnScreenNotification("ColdWaves_Stop", map)
		RemoveOnScreenNotification("ColdWaves_Restart", map)
		if reached then --disable cold wave
			StopColdWave()
			AddOnScreenNotification("ColdWaves_Stop", nil, nil, nil, map)
			RemoveOnScreenNotification("ColdWave2", map)
		else
			AddOnScreenNotification("ColdWaves_Restart", nil, nil, nil, map)
		end
	elseif id == "DustStormStop" then
		DustStormsDisabled = reached
		RemoveOnScreenNotification("DustStorms_Stop", map)
		RemoveOnScreenNotification("DustStorms_Restart", map)
		if reached then --disable dust storm
			StopDustStorm()
			AddOnScreenNotification("DustStorms_Stop", nil, nil, nil, map)
			RemoveOnScreenNotification("normalDustStorm2", map)
			RemoveOnScreenNotification("greatDustStorm2", map)
			RemoveOnScreenNotification("electrostaticDustStorm2", map)
		else
			AddOnScreenNotification("DustStorms_Restart",nil, nil, nil, map)
		end
	elseif id == "MeteorStormStop" then
		MeteorStormsDisabled = reached
		RemoveOnScreenNotification("MeteorStorms_Stop", map)
		RemoveOnScreenNotification("MeteorStorms_Restart", map)
		if reached then
			StopMeteorStorm()
			AddOnScreenNotification("MeteorStorms_Stop", nil, nil, nil, map)
			RemoveDisasterNotifications("DisasterMeteorStorm", map)
		else
			AddOnScreenNotification("MeteorStorms_Restart", nil, nil, nil, map)
		end
	end
end

local disaster_terraforming_params = {
	["MapSettings_Meteor"] = {
		param = "Atmosphere",
		threshold = "MeteorStormStop",
		filter = function(orig, x) return orig.storm_forbidden == x.storm_forbidden end,
	},
	["MapSettings_DustStorm"] = {
		param = "Atmosphere",
		threshold = "DustStormStop",
	},
	["MapSettings_DustDevils"] = {
		param = "Atmosphere",
		threshold = "DustStormStop",
	},
	["MapSettings_ColdWave"] = {
		param = "Temperature",
		threshold = "ColdWaveStop",
	},
}

function OverrideDisasterDescriptor(original)
	if not original or original.forbidden then --special settings?
		return original
	end
	
	local settings_type = original.class
	local group = original.group
	if not disaster_terraforming_params[settings_type] then
		return original
	end
	
	local param_name = disaster_terraforming_params[settings_type].param
	local param = GetTerraformParamPct(param_name)
	local threshold_name = disaster_terraforming_params[settings_type].threshold
	local threshold = GetTerraformingThreshold(param_name, threshold_name)
	if param > threshold then return end
	
	local orig_strength = original.strength
	local filter = disaster_terraforming_params[settings_type].filter
	local all_settings = Presets.MapSettings[group]
	
	local min, max = 4, 1
	for _,settings in ipairs(all_settings) do
		if not settings.forbidden and
			orig_strength >= settings.strength and
			(not filter or filter(original, settings))
		then
			local strength = settings.strength
			min = Min(min, strength)
			max = Max(max, strength)
		end
	end
	
	local new_strength = min + MulDivRound(threshold - param, max - min, threshold)
	if orig_strength == new_strength then
		return original
	end
	
	for _,settings in ipairs(all_settings) do
		if not settings.forbidden and
			settings.strength == new_strength and
			(not filter or filter(original, settings))
		then
			return settings
		end
	end
end

--Rains implementation

function DisasterToxicRainsParamsFn(displayed_in_notif)
	local params = {}
	
	params.rollover_title = T(438616466828, "Toxic Rain")
	params.rollover_text = T{997443977295, "<text1><newline><text2> Disaster starts in (<countdown>)", {
		text1 = T(509225511656, "Lowers soil quality and kills vegetation other than Lichen"),
		text2 = T(986019062340, "May form Toxic Pools that need to be cleared by Drones."),
	}}
	 
	return params
end

local rain_data = {
	rain_types = { "toxic", "normal" },
	fx_names = { toxic = "ToxicRain", normal = "WaterRain" },
	popup_prefix = { toxic = "ToxicRains", normal = "Rains" },
	notif_prefix = { toxic = "ToxicRains", normal = "Rains" },
}

UndefineClass("MapSettings_RainsDisaster")
DefineClass.MapSettings_RainsDisaster =
{
	__parents = { "MapSettings" },
	properties =
	{
		{ id = "type",                name = "Type",                   editor = "combo",  default = "toxic", items = rain_data.rain_types },
		{ id = "soil_change_min",     name = "Min Global Soil Change", editor = "number", default = -10000, scale = const.SoilGridScale },
		{ id = "soil_change_max",     name = "Max Global Soil Change", editor = "number", default = -5000, scale = const.SoilGridScale },
		{ id = "min_duration",        name = "Min Duration (h)",           editor = "number", default = 25 * const.HourDuration, scale = "h" },
		{ id = "max_duration",        name = "Max Duration (h)",           editor = "number", default = 75 * const.HourDuration, scale = "h" },
		{ id = "pools_low",           name = "Min Toxic Pools Per Disaster", editor = "number", default = 3  },
		{ id = "pools_high",          name = "Max Toxic Pools Per Disaster", editor = "number", default = 9  },
		{ id = "veg_growth_percent",  name = "Vegetation Growth (%)",    editor = "number", default = -50, scale = "%" },
		{ id = "pool_expand_chance",  name = "Pool Expand Chance (%)",           editor = "number", default = 30, scale = "%" },
	},
	group = "RainsDisaster",
}

OnMsg.RainDisasterStart = DisasterEventLightmodelHandler
OnMsg.RainDisasterEnd = DisasterEventLightmodelHandler

local function RainsSoilChangeProcedure(map, duration, min_change, max_change, seed)
	assert(min_change <= max_change)
	if min_change == 0 and max_change == 0 then
		Sleep(duration)
	else
		--reduces global soil quality over time at regular intervals
		if min_change == max_change then --small optimization
			local steps_count = Min(50, abs(min_change))
			local step_change = min_change / steps_count
			local step_duration = duration / steps_count
			for i=1,steps_count do
				Sleep(step_duration)
				SoilAddAmbient(step_change)
				for _, obj in ipairs(MainCity.labels.SoilRemove) do
					obj:ClearSoilUnderneath()
				end
				OnSoilGridChanged()
			end
		else
			local noise_obj = NoisePresets.Rain
			local noise_size = 256
			local noise_grid = noise_obj:GetNoise(seed, NewComputeGrid(noise_size, noise_size, "U", 16))
		
			local steps_count = Clamp(abs(max_change - min_change), 1, 10)
			local step_change_min = min_change / steps_count
			local step_change_max = max_change / steps_count
			assert(step_change_min <= step_change_max)
			assert(step_change_min * step_change_max >= 0)
			local step_duration = duration / steps_count
			for i=1,steps_count do
				Sleep(step_duration)
				SoilAddAmbientNoise(map, noise_grid, step_change_min, step_change_max)
				for _, obj in ipairs(MainCity.labels.SoilRemove) do
					obj:ClearSoilUnderneath()
				end
				OnSoilGridChanged()
			end
		end
	end
end

const.MaxToxicRainPools = 30

function RainProcedure(settings, from_cheat)
	local rain_type = settings.type or "normal"
	local disaster_data = RainsDisasterThreads[rain_type]
	disaster_data.main_thread = CurrentThread()
	disaster_data.last_name = settings.name
	disaster_data.duration = disaster_data.duration or AsyncRandRange(settings.min_duration, settings.max_duration)
	local duration = disaster_data.duration
	
	--print("begin", rain_type, "rain")
	g_RainDisaster = rain_type
	Msg("RainDisasterStart", MainMap, rain_type)
	PlayFX({
		actionFXClass = rain_data.fx_names[settings.type], 
		actionFXMoment = "start",
		map = MainMap,
	})
	
	if rain_type == "toxic" then
		local notif_id = rain_data.notif_prefix[rain_type] .. "Duration"
		local params = {start_time = GameTime(), expiration = duration, end_time = GameTime() + duration, from_cheat = from_cheat}
		AddDisasterNotification("DisasterToxicRains", notif_id, params, nil, MainMap)
		MainMap:MapForEach("map", "ToxicPool", ToxicPool.DisableCleanRequest)
	end
	
	--modify vegetation growth speed
	local vegetation_growth_percent = settings.veg_growth_percent
	MainCity:SetLabelModifier("Consts", "Rains Disaster", Modifier:new{
		prop = "VegetationGrowthMultiplier",
		percent = vegetation_growth_percent,
		id = "Rains Disaster",
	})
	
	local number_of_pools = AsyncRandRange(settings.pools_low, settings.pools_high)
	number_of_pools = Min(number_of_pools, const.MaxToxicRainPools - MainMap:MapCount("map", "ToxicPool"))
	local noise_seed = SessionRandom:Random()
	if number_of_pools > 0 then
		--modify soil frequently over time
		disaster_data.soil_thread = CreateGameTimeThread(MainMap, RainsSoilChangeProcedure, duration, settings.soil_change_min, settings.soil_change_max, noise_seed)
		--spawns new pools and expands old ones
		local step_duration = duration / number_of_pools
		for i=1,number_of_pools do
			Sleep(step_duration)
			ExpandToxicPools(settings.pool_expand_chance)
			PlaceToxicPool()
		end
		Sleep(1) --Wait for the GameInit of the last placed pool
	else
		--modify soil frequently over time
		RainsSoilChangeProcedure(MainMap, duration, settings.soil_change_min, settings.soil_change_max, noise_seed)
	end
	
	FinishRainProcedure(rain_type)
end

function FinishRainProcedure(rain_type)
	rain_type = rain_type or "normal"
	local disaster_data = RainsDisasterThreads[rain_type]
	if disaster_data then
		disaster_data.main_thread = false
		disaster_data.soil_thread = false
		disaster_data.last_name = false
		disaster_data.duration = false
	end

	--revert vegetation growth speed
	MainCity:SetLabelModifier("Consts", "Rains Disaster")

	local notif_id = rain_data.notif_prefix[rain_type] .. "Duration"
	RemoveDisasterNotifications("DisasterToxicRains")
	
	if rain_type == "toxic" then
		MainMap:MapForEach("map", "ToxicPool", ToxicPool.EnableCleanRequest)
	end
	
	g_RainDisaster = false
	Msg("RainDisasterEnd", MainMap, rain_type)
	PlayFX({
		actionFXClass = rain_data.fx_names[rain_type], 
		actionFXMoment = "end",
		map = MainMap,
	})
end

function RainsDisasterActivation(settings)
	if IsDisasterActive() or IsDisasterPredicted() then return end
	
	local rain_type = settings.type or "normal"
	local disaster_data = RainsDisasterThreads[rain_type]
	disaster_data.main_thread = CurrentThread()
	disaster_data.last_name = settings.name
	disaster_data.duration = disaster_data.duration or AsyncRandRange(settings.min_duration, settings.max_duration)
	
	local warning_time = GetDisasterWarningTime()
	if rain_type == "toxic" then
		local predicted = warning_time > settings.warning_time
		local notification_preset = rain_data.notif_prefix[rain_type]
		if predicted then
			notification_preset = notification_preset .. "2"
		end
		local params = {
			start_time = GameTime(),
			expiration = warning_time,
			end_time = GameTime() + disaster_data.duration,
			early_warning = GetEarlyWarningText(warning_time),
			num_of_sensors = GetTowerCountText(),
		}
		AddDisasterNotification("DisasterToxicRains", notification_preset, params, nil, MainMap)
		Sleep(warning_time)
		RemoveDisasterNotifications("DisasterToxicRains")
		--ShowDisasterDescription("ToxicRain", MainMap)
	else
		Sleep(warning_time)
	end	
	RainProcedure(settings)
end

function RainsDisasterLoop(settings)
	while true do
		Sleep(settings.spawntime + AsyncRand(settings.spawntime_random))
		CreateGameTimeThread(RainsDisasterActivation, settings)
		WaitMsg("RainDisasterEnd")
	end
end

--map with rain types as keys:
-- { name = settings name,
--   activation_thread = activation loop (see RainsDisasterLoop),
--   main_thread = actual disaster thread (see RainProcedure),
--   soil_thread = modifies soil, used only for rains with toxic pools }
GameVar("RainsDisasterThreads", { })

function OnMsg.CityStart()
	for i,settings in ipairs(Presets.MapSettings.RainsDisaster) do
		local rain_type = settings.type
		if not RainsDisasterThreads[rain_type] then
			RainsDisasterThreads[rain_type] = {
				name = settings.name,
				last_name = false,
				activation_thread = false,
				main_thread = false,
				soil_thread = false,
			}
		end
	end
end

function UpdateRainsThreads(conditions_imporoved)
	--if a thread for a specific disaster is already running,
	--and a different one must be triggered, the old one is interrupted
	--and the new one starts from the beginning.
	local atmosphere = GetTerraformParamPct("Atmosphere")
	local temperature = GetTerraformParamPct("Temperature")
	local water = GetTerraformParamPct("Water")
	
	local toxic_atmosphere_start = GetTerraformingThreshold("Atmosphere", "ToxicRainStart", 0)
	local toxic_atmosphere_end = GetTerraformingThreshold("Atmosphere", "ToxicRainStop", 101)
	local toxic_temperature_start = GetTerraformingThreshold("Temperature", "ToxicRainStart", 0)
	local toxic_temperature_end = GetTerraformingThreshold("Temperature", "ToxicRainStop", 101)
	local toxic_water_start = GetTerraformingThreshold("Water", "ToxicRainStart", 0)
	local toxic_water_end = GetTerraformingThreshold("Water", "ToxicRainStop", 101)
	
	local normal_atmosphere_start = GetTerraformingThreshold("Atmosphere", "RainStart", 0)
	local normal_atmosphere_end = GetTerraformingThreshold("Atmosphere", "RainStop", 101)
	local normal_temperature_start = GetTerraformingThreshold("Temperature", "RainStart", 0)
	local normal_temperature_end = GetTerraformingThreshold("Temperature", "RainStop", 101)
	local normal_water_start = GetTerraformingThreshold("Water", "RainStart", 0)
	local normal_water_end = GetTerraformingThreshold("Water", "RainStop", 101)
	
	local removed_rains = { } --rain types that have just stopped
	local started_rains = { } --rain types that have just started
	
	local toxic, normal = {}, {}
	for i,settings in ipairs(Presets.MapSettings.RainsDisaster) do
		if settings.type == "toxic" then
			toxic[#toxic + 1] = settings
		elseif settings.type == "normal" then
			normal[#normal + 1] = settings
		end
	end
	table.sortby_field(toxic, "strength")
	table.sortby_field(normal, "strength")

	local old_threads = RainsDisasterThreads
	local new_threads = { } --new value for RainsDisasterThreads
	local keep_threads = { } --old rain activation threads that should be continued (rain type not stopped)
	local function process(settings, i, count)
		local rain_type = settings.type
		if new_threads[rain_type] then
			return --this prevents multiple MapSettings of the same type to be considered at once
		end
		local atmosphere_start, atmosphere_end, temperature_start, temperature_end, water_start, water_end
		if rain_type == "toxic" then
			if IsGameRuleActive("NoDisasters") then
				return
			end
			atmosphere_start, atmosphere_end = toxic_atmosphere_start, toxic_atmosphere_end
			temperature_start, temperature_end = toxic_temperature_start, toxic_temperature_end
			water_start, water_end = toxic_water_start, toxic_water_end
		else
			atmosphere_start, atmosphere_end = normal_atmosphere_start, normal_atmosphere_end
			temperature_start, temperature_end = normal_temperature_start, normal_temperature_end
			water_start, water_end = normal_water_start, normal_water_end
		end
		local atmosphere_start_i = atmosphere_start + MulDivRound(atmosphere_end - atmosphere_start, i - 1, count)
		local temperature_start_i = temperature_start + MulDivRound(temperature_end - temperature_start, i - 1, count)
		local water_start_i = water_start + MulDivRound(water_end - water_start, i - 1, count)
		if (atmosphere < atmosphere_start_i) or (temperature < temperature_start_i) or (water < water_start_i) then
			-- if any param drops below their lo limit - rain stops due to insufficient requirements
			return
		end
		local atmosphere_end_i = atmosphere_start + MulDivRound(atmosphere_end - atmosphere_start, i, count)
		local temperature_end_i = temperature_start + MulDivRound(temperature_end - temperature_start, i, count)
		local water_end_i = water_start + MulDivRound(water_end - water_start, i, count)
		if (atmosphere >= atmosphere_end_i) and (temperature >= temperature_end_i) and (water >= water_end_i) then
			-- if all params go beyound their hi limit - rain stops due to improved overall conditions
			return
		end
		local old_data = old_threads[rain_type]
		if old_data and IsValidThread(old_data.activation_thread) and old_data.name == settings.name then
			--reuse old rain
			keep_threads[rain_type] = true
			new_threads[rain_type] = old_data
		else
			--start rain anew
			started_rains[rain_type] = true
			local activation_thread = CreateGameTimeThread(RainsDisasterLoop, settings)
			new_threads[rain_type] = {
				name = settings.name,
				last_name = old_data and old_data.last_name or false,
				activation_thread = activation_thread,
				main_thread = false,
				soil_thread = false,
			}
		end
	end
	
	for i, settings in ipairs(toxic) do
		process(settings, i, #toxic)
	end
	for i, settings in ipairs(normal) do
		process(settings, i, #normal)
	end
	
	--stop old activation threads
	for rain_type,data in pairs(RainsDisasterThreads) do
		if not keep_threads[rain_type] and IsValidThread(data.activation_thread) then
			if started_rains[rain_type] then
				started_rains[rain_type] = nil
			else
				removed_rains[rain_type] = true
				if data.main_thread then
					StopRainsDisaster(rain_type)
				end
			end
			DeleteThread(data.activation_thread)
		end
	end
	
	--fill in non-activated rains
	for i,rain_type in ipairs(rain_data.rain_types) do
		if not new_threads[rain_type] then
			new_threads[rain_type] = { }
		end
	end
	
	RainsDisasterThreads = new_threads
	
	local rains = {}
	for rain_type in pairs(started_rains) do
		rains[rain_type] = true
	end
	for rain_type in pairs(removed_rains) do
		rains[rain_type] = false
	end
	
	--show start/stop popups
	for rain_type, started in pairs(rains) do
		local prefix = rain_data.popup_prefix[rain_type]
		local preset_start = prefix .. "_Start"
		local preset_restart = prefix .. "_Restart"
		local preset_stop = prefix .. "_Stop"
		RemoveOnScreenNotification(preset_start, MainMap)
		RemoveOnScreenNotification(preset_restart, MainMap)
		RemoveOnScreenNotification(preset_stop, MainMap)
		if started then
			AddOnScreenNotification(conditions_imporoved and preset_start or preset_restart, nil, nil, nil, MainMap)
			Msg("RainStart", rain_type)
		else
			AddOnScreenNotification(preset_stop, nil, nil, nil, MainMap)
			Msg("RainStop", rain_type)
		end
	end
end

function OnMsg.TerraformParamChanged(name, value, old_value)
	if name ~= "Atmosphere" and name ~= "Temperature" then return end
	DelayedCall(0, UpdateRainsThreads, value >= old_value)
end

function CheatRainsDisaster(settings_name)
	CheatStopDisaster()
	local settings = Presets.MapSettings.RainsDisaster[settings_name]
	CreateGameTimeThread(RainProcedure, settings, "from cheat")
end

function StopRainsDisaster(rain_type)
	rain_type = rain_type or g_RainDisaster
	local disaster_data = RainsDisasterThreads[rain_type]
	if not disaster_data then
		return
	end
	DeleteThread(disaster_data.soil_thread)
	DeleteThread(disaster_data.main_thread)
	FinishRainProcedure(rain_type)
end

function OnMsg.CheatStopDisaster()
	if not g_RainDisaster then return end
	StopRainsDisaster()
end