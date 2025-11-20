DefineClass.MapSettings =
{
	__parents = { "Preset" },
	properties =
	{
		{ id = "Group",				editor = false, },
		{ id = "strength",			name = "Strength",					editor = "number",  default = 1, min = 1, max = 4, slider = true, category = "Common", help = "Used to identify the trait level" },
		{ id = "forbidden",			name = "Forbidden",				editor = "bool",    default = false, category = "Common" },
		{ id = "spawntime",			name = "Spawn Time (h)",			editor = "number",  default = 500 * const.HourDuration, scale = const.HourDuration, category = "Common" },
		{ id = "spawntime_random",	name = "Spawn Time Random (h)",	editor = "number",  default = 750 * const.HourDuration, scale = const.HourDuration, category = "Common" },
		{ id = "warning_time",		name = "Warning Time (h)",			editor = "number",	default = 6 * const.HourDuration, scale = const.HourDuration, category = "Common" },
		{ id = "birth_hour",		name = "Birth Hour (h)",			editor = "number",	default = 125 * const.HourDuration, scale = const.HourDuration, category = "Common", help = "This many hours without disaster" },
		{ id = "use_in_gen",		name = "Use in random selection",	editor = "bool",    default = true, category = "Common" },
		-- Disaster Lightmodel
		{ id = "noon",				name = "Noon",		category = "Lightmodel", editor = "dropdownlist", default = "", items = PresetsCombo("LightmodelPreset", nil, "") },
		{ id = "evening",			name = "Evening",	category = "Lightmodel", editor = "dropdownlist", default = "", items = PresetsCombo("LightmodelPreset", nil, "") },
		{ id = "dusk",				name = "Dusk",		category = "Lightmodel", editor = "dropdownlist", default = "", items = PresetsCombo("LightmodelPreset", nil, "") },
		{ id = "night",				name = "Night",		category = "Lightmodel", editor = "dropdownlist", default = "", items = PresetsCombo("LightmodelPreset", nil, "") },
		{ id = "dawn",				name = "Dawn",		category = "Lightmodel", editor = "dropdownlist", default = "", items = PresetsCombo("LightmodelPreset", nil, "") },
		{ id = "morning",			name = "Morning",	category = "Lightmodel", editor = "dropdownlist", default = "", items = PresetsCombo("LightmodelPreset", nil, "") },
	},
	EditorMenubarName = "Map Settings",
	StoreAsTable = false,
	PresetClass = "MapSettings",
	FilePerGroup = true,
	HasSortKey = true,
}

if FirstLoad then
	g_DisastersSettings = false
end

function OverrideDisasterDescriptor(original)
	return original
end

function StartGame(map, map_settings)
	g_DisastersSettings = map_settings
	ChangeMap(map)
end

function OnMsg.PostNewGame()
	if GeneratingMap then
		return
	end	
	if CurrentMap and g_DisastersSettings then
		for disaster, preset in pairs(g_DisastersSettings) do
			CurrentMap.mapdata[disaster] = g_DisastersSettings[disaster]
		end
	end
	g_DisastersSettings = false
end

function OnMsg.MapGenerated()
	if CurrentMap and g_DisastersSettings then
		for disaster, preset in pairs(g_DisastersSettings) do
			CurrentMap.mapdata[disaster] = g_DisastersSettings[disaster]
		end
	end
	g_DisastersSettings = false
end

function GetDisasterWarningTime(disaster)
	local towers = GetNumberOfSensorTowers()
	local warning_time = disaster and disaster.warning_time or MapSettings.warning_time
	return Min(warning_time + const.SensorTowerPredictionAddTime * towers, const.SensorTowerPredictionMaxTime)
end

function GetNumberOfSensorTowers()
	local towers = 0
	local prediction_add_time_ago = Max(GameTime() - const.SensorTowerPredictionAddTime, 0)
	for _, tower in ipairs(UICity.labels.SensorTower) do
		if tower.working or (tower.turn_off_time and tower.turn_off_time - prediction_add_time_ago > 0) then
			towers = towers + 1
		end
	end
	return towers
end

function GetEarlyWarningText(warn_time)
	local sols = warn_time / const.DayDuration
	local hours =(warn_time % const.DayDuration) / const.HourDuration
	local text = sols ~= 0 and ( sols == 1 and T(10975, "1 Sol ") or T{10976, "<sol> Sols ", sol = sols}) or ""
	text = text .. T{10977, "<h> h", h = hours}
	return text
end

function GetTowerCountText()
	local towers = GetNumberOfSensorTowers()
	towers = towers == 1 and T(10978, "1 Sensor Tower") or T{10979, "<tower_number> Sensor Towers", tower_number = towers} 
	return towers
end

GameVar("g_RainDisaster", false)

function IsDisasterActive()
	return not not (HasColdWave() or HasDustStorm() or g_MysteryDream or g_RainDisaster)
end

GameVar("g_DisastersPredicted", {})
GameVar("g_DisasterDescriptionShown", {})
GameVar("g_DisastersNotif", {})
GameVar("g_DisastersNotifThreads", {})

function ShowDisasterDescription(disaster_type, map)
	if g_DisasterDescriptionShown[disaster_type] then
		return
	end
	local preset_name = "Disaster_" .. disaster_type
	if PopupNotificationPresets[preset_name] then
 		ShowPopupNotification(preset_name, { map = map } )
	end
	g_DisasterDescriptionShown[disaster_type] = true
end

local function GetNotificationId(id, params, map)	
	local id, preset, oid = GetOnScreenNotificationPreset(id, params, map)
	return id
end

local function DisasterParamsFn(params, base_id)
	return function(items)
		table.append(params, _G[base_id.."ParamsFn"](items), "forced")
		return params
	end	
end

function AddDisasterNotification(base_id, id, params, extended, map)	
--	assert(not IsDisasterPredicted() or extended or (params and params.from_cheat))
	local preset = OnScreenNotificationPresets[id]
	if preset then
		params.voiced_text = preset.voiced_text
		params.title = preset.title
	end	
	table.append(params, _G[base_id.."ParamsFn"](g_DisastersNotif[base_id]))
	AddOnScreenNotification(base_id, nil, params, g_DisastersNotif[base_id], map)
 	if extended  and g_DisastersNotifThreads[base_id]then	
		DeleteThread(g_DisastersNotifThreads[base_id])
		g_DisastersNotifThreads[base_id] = false
	end
	
	if not g_DisastersNotifThreads[base_id] then
		g_DisastersNotif[base_id] = {}
		g_DisastersNotifThreads[base_id] = CreateGameTimeThread(function()
			HandleNewObjsNotif(g_DisastersNotif[base_id], base_id, nil, DisasterParamsFn(params, base_id))
		end)
	end

	local disaster_id = GetNotificationId(id, params, map)
	local base_disaster_id = GetNotificationId(base_id, params, map)
	g_DisastersPredicted[base_id] = true
	
	return disaster_id
end

function RemoveDisasterNotifications(id)
	if id then
		RemoveOnScreenNotification(id)
		if g_DisastersNotif[id] then
			g_DisastersNotif[id] = false
			DeleteThread(g_DisastersNotifThreads[id])
			g_DisastersNotifThreads[id] = false
		end
		g_DisastersPredicted[id] = {}
	else
		for base_id in pairs(g_DisastersPredicted) do
			RemoveOnScreenNotification(base_id)
			if g_DisastersNotif[base_id] then
				g_DisastersNotif[base_id] = false
				DeleteThread(g_DisastersNotifThreads[base_id])
				g_DisastersNotifThreads[base_id] = false
			end
		end
		g_DisastersPredicted = {}
	end
end

function IsDisasterPredicted()
	for id in pairs(g_DisastersPredicted) do
		if IsOnScreenNotificationShown(id) then
			 return true
		end
	end
end

function WaitCurrentDisaster()
	while IsDisasterPredicted() or IsDisasterActive() do
		Sleep(const.HourDuration)
	end
end

function GetDisasterLightmodelList()
	if g_MysteryDream then
		return "Dreamers"
	end
	if HasColdWave() then
		return "ColdWave"
	end
	if HasDustStorm() then
		return (g_DustStorm and g_DustStorm.type == "great") and "GreatDustStorm" or "DustStorm"
	end
	if g_RainDisaster == "toxic" then
		return "ToxicRain"
	elseif g_RainDisaster == "normal" then
		return "WaterRain"
	end
	return false
end

function StrengthCombo()
	return {
		{ value = 1, text = "Very Low" },
		{ value = 2, text = "Low" },
		{ value = 3, text = "High" },
		{ value = 4, text = "Very High" },
	}
end

DefineClass.SA_StartDisaster =
{
	__parents = { "SequenceAction" },
	
	properties =
	{
		{category = "General", id = "disaster",	name = "Disaster",  default = "", editor = "dropdownlist", items = { "Dust Storm", "Cold Wave", "Dust Devils", "Meteors" }, },
		{category = "General", id = "storm",		name = "Storm Type",  default = "normal", editor = "dropdownlist", items = { "normal", "great", "electrostatic" }, no_edit = function(self) return self.disaster ~= "Dust Storm" end,},
		{category = "General", id = "strength",		name = "Strength",  default = 2, editor = "dropdownlist", items = StrengthCombo,},
		{category = "General", id = "meteors",	name = "Meteors Type",default = "single", editor = "dropdownlist", items = { "single", "multispawn", "storm" }, no_edit = function(self) return self.disaster ~= "Meteors" end,},
		{category = "General", id = "endless", name = "Endless", default = false, editor = "bool", no_edit = function(self) return self.disaster ~= "Cold Wave" end,},
		{category = "General", id = "wait", name = "Wait to Finish", default = false, editor = "bool", no_edit = function(self) return self.disaster == "Dust Devils" end, },
	},

	Menu = "Gameplay",
	MenuName = "Start Disaster",
	RestrictToList = "Scenario",
	PropertyTranslation = false,
	MenuSection = "Disasters",
}

function SA_StartDisaster:Exec(sequence_player, ip, seq, registers)
	local disaster_to_data = {
		["Dust Storm"] = Presets.MapSettings.DustStorm,
		["Cold Wave"] = Presets.MapSettings.ColdWave,
		["Meteors"] = Presets.MapSettings.Meteor,
		["Dust Devils"] = Presets.MapSettings.DustDevils,
	}
	local list = table.ifilter(disaster_to_data[self.disaster], function(_, data)
		return data.strength == self.strength
	end)
	local data = SessionRandom:TableRand(list)
	if not data then
		sequence_player:Error(self, "No such disaster preset!")
		return
	end
	if self.disaster == "Dust Storm" then
		if self.wait then
			StartDustStorm(self.storm, data, MainMap)
		else
			CreateGameTimeThread(function()
				StartDustStorm(self.storm, data, MainMap)
			end)
		end
	elseif self.disaster == "Cold Wave" then
		if self.wait then
			StartColdWave(data, self.endless)
		else
			CreateGameTimeThread(function()
				StartColdWave(data, self.endless)
			end)
		end
	elseif self.disaster == "Meteors" then
		if self.wait then
			MeteorsDisaster(data, self.meteors)
		else
			CreateGameTimeThread(function()
				MeteorsDisaster(data, self.meteors)
			end)
		end
	elseif self.disaster == "Dust Devils" then
		local pos = GetRandomPassable(MainMap)
		if not pos then
			sequence_player:Error(self, "No passable pos found!")
			return
		end
		local devil = GenerateDustDevilIn(pos, MainMap, data)
		if devil then
			devil:Start()
		end
	end
end

function SA_StartDisaster:ShortDescription()
	if self.disaster == "Dust Storm" then
		return string.format("Start %s %s disaster", self.storm, self.disaster)
	elseif self.disaster == "Meteors" then
		if self.meteors == "single" then
			return string.format("Start single Meteor disaster")
		elseif self.meteors == "multispawn" then
			return string.format("Start multi spawn Meteors disaster")
		elseif self.meteors == "storm" then
			return string.format("Start Meteor storm disaster")
		end
	elseif self.disaster == "Cold Wave" then
		if self.endless then
			return string.format("Start Endless Cold Wave disaster")
		end
	end
	
	return string.format("Start %s disaster", self.disaster)
end

----

DefineClass.SA_StopDisaster =
{
	__parents = { "SequenceAction" },
	
	properties =
	{
		{category = "General", id = "disaster",	name = "Disaster",  default = "", editor = "dropdownlist", items = { "Dust Storm", "Cold Wave" }, },
	},

	Menu = "Gameplay",
	MenuName = "Stop Disaster",
	RestrictToList = "Scenario",
	PropertyTranslation = false,
	MenuSection = "Disasters",
}

function SA_StopDisaster:Exec(sequence_player, ip, seq, registers)
	if self.disaster == "Dust Storm" then
		if not HasDustStorm() then
			sequence_player:Error(self, "No active dust storm disaster to stop!")
		end
		StopDustStorm()
	elseif self.disaster == "Cold Wave" then
		if not HasColdWave() then
			sequence_player:Error(self, "No active cold wave disaster to stop!")
		end
		StopColdWave()
	end
end

function SA_StopDisaster:ShortDescription()
	return string.format("Stop %s disaster", self.disaster)
end
