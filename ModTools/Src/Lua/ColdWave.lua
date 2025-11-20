DefineClass.MapSettings_ColdWave =
{
	__parents = { "MapSettings" },
	properties =
	{
		{ id = "name",            name = "Name",                 editor = "text",    default = "cold wave" },
		{ id = "temp_drop",                                      editor = "number",  default = -55, no_edit = true, dont_save = true, help = "Unused"},
		{ id = "min_temp_drop",   name = "Min Temperature Drop", editor = "number",  default = -100, min = -100, max = -30, help = "Unused"},
		{ id = "max_temp_drop",   name = "Max Temperature Drop", editor = "number",  default = -30, min = -100, max = -30, help = "Unused"},
		{ id = "seasonal",        name = "Seasonal",             editor = "bool",    default = false,},
		{ id = "seasonal_sols",   name = "Seasonal Sols",        editor = "number",  default = 13, no_edit = function(self) return not self.seasonal end },
		{ id = "min_duration",    name = "Min Duration",         editor = "number",  default = 25 * const.HourDuration, scale = const.HourDuration, help = "In Hours" },
		{ id = "max_duration",    name = "Max Duration",         editor = "number",  default = 75 * const.HourDuration, scale = const.HourDuration, help = "In Hours" },
	},
	group = "ColdWave",
	
	noon = "ColdWave_Noon",
	dusk = "ColdWave_Dusk",
	evening = "ColdWave_Evening",
	night = "ColdWave_Night",
	dawn = "ColdWave_Dawn",
	morning = "ColdWave_Morning",
}

GameVar("g_ColdWave", false)
GameVar("g_ColdWaveStartTime", false)
GameVar("g_ColdWaveEndTime", false)
GameVar("g_ColdWaveExtend", false)

function HasColdWave(map)
	return (MainMap == map or not map) and g_ColdWave
end

local hour_duration = const.HourDuration
local day_duration = const.DayDuration
local day_hours = const.HoursPerDay

local function GetColdWaveDescr()
	if MainMap.mapdata.MapSettings_ColdWave == "disabled" then
		return
	end
	
	local data = Presets.MapSettings.ColdWave
	local cold_wave = data[MainMap.mapdata.MapSettings_ColdWave] or data["ColdWave_VeryLow"]
	
	local orig_data = cold_wave and not cold_wave.forbidden and cold_wave
	return OverrideDisasterDescriptor(orig_data)
end

function DisasterColdWaveParamsFn(displayed_in_notif)
	local list_items = displayed_in_notif
	local texts = { T(718493387186, "Buildings will consume more electricity"), T{798580968605, "Subsurface Heaters: <subsurface_heater_count> ", subsurface_heater_count =  #UIColony.city_labels.labels.SubsurfaceHeater }}
	local params =  {rollover_title = T(914326470562, "ColdWave"),rollover_text = table.concat(texts, "\n")}
	
	local list_items = {}
	local building_classes = {}
	for _, obj in ipairs(displayed_in_notif) do
		local bldclass = obj.class
		local sub = g_ColdWave and "stopped" or "frozen"
		building_classes[sub] = building_classes[sub] or {}
		building_classes[sub][bldclass] = building_classes[sub][bldclass] or {}
		table.insert(building_classes[sub][bldclass],obj)		
	end
	
	for _, class in pairs(building_classes.stopped) do
		local obj = class[1]
		list_items [#list_items + 1] = {reason =  T{518929963853, "Building stopped: <display_name>", display_name = obj.display_name},obj = obj, obj_icon = obj.display_icon, items = class }
	end
	for _, class in pairs(building_classes.frozen) do
		local obj = class[1]
		list_items [#list_items + 1] = {reason =  T{309307171792, "Building frozen: <display_name>", display_name = obj.display_name},obj = obj, obj_icon = obj.display_icon, items = class}
	end
	params.items = list_items	
	return params
end

function OnMsg.AddToLabel(label, bld)
	local labels = g_SuspendLabels or suspend_labels
	if 	label=="Building" and bld:IsKindOf("ColdSensitive") 
		and (HasColdWave(bld:GetMap()) or g_DisastersPredicted["DisasterColdWave"]) 
	then
		RequestNewObjsNotif(g_DisastersNotif["DisasterColdWave"],bld, bld:GetMap())
	end	
end

function OnMsg.RemoveFromLabel(label,bld)
	if label=="Building" and bld:IsKindOf("ColdSensitive") 
		and (HasColdWave(bld:GetMap()) or g_DisastersPredicted["DisasterColdWave"]) 
	then 
		DiscardNewObjsNotif(g_DisastersNotif["DisasterColdWave"],bld, bld:GetMap())
	end
end

function ExtendColdWave(time)
	if HasColdWave() and g_ColdWaveStartTime and g_ColdWaveEndTime then
		g_ColdWaveEndTime = g_ColdWaveEndTime + time
		AddDisasterNotification("DisasterColdWave","ColdWaveDuration", 
			{	start_time = g_ColdWaveStartTime, 
				expiration = g_ColdWaveEndTime - g_ColdWaveStartTime,
				end_time   = g_ColdWaveEndTime,
				title_right= T(551663011287, "Ends in <countdown>"),
			},
			"extended", MainMap)
		g_ColdWaveExtend = true
		Msg("ColdWaveCancel", MainMap)
	end
end

function StartColdWave(settings, endless)
	local map = MainMap
	local cold_wave = ColdWaveInstance:new({
		settings = settings,
		temp_drop = SessionRandom:Random(settings.min_temp_drop, settings.max_temp_drop),
	}, map)
	local duration = not endless and SessionRandom:Random(settings.min_duration, settings.max_duration)
	if not endless then
		g_ColdWaveStartTime = GameTime()
		g_ColdWaveEndTime = g_ColdWaveStartTime + duration
	end
	if g_ColdWave then
		g_ColdWave:ApplyHeat(false)
	else
		PlayFX({
			actionFXClass = "ColdWave",
			actionFXMoment = "start",
			map = map,
		})
	end
	g_ColdWave = cold_wave
	Msg("ColdWave", map)
	RemoveDisasterNotifications("DisasterColdWave")
	if endless then
		AddDisasterNotification("DisasterColdWave", "ColdWaveEndless", {
			start_time = g_ColdWaveStartTime or 0,
			expiration = duration,
		}, nil, MainMap)
	else
		AddDisasterNotification("DisasterColdWave", "ColdWaveDuration", {
			start_time = g_ColdWaveStartTime or 0,
			expiration = duration,
			title_right = T(551663011287, "Ends in <countdown>"),
			end_time = (g_ColdWaveStartTime or 0) + duration,
		}, nil, MainMap)
	end

	--ShowDisasterDescription("ColdWave", map)
	for i = #map.g_DustDevils, 1, -1 do
		map.g_DustDevils[i]:delete()
	end
	cold_wave:ApplyHeat(true)
	while true do
		if WaitMsg("ColdWaveCancel", duration) then
			if g_ColdWaveExtend then
				duration = g_ColdWaveEndTime - GameTime()
				g_ColdWaveExtend = false
			else
				break
			end
		else
			break
		end
	end
	cold_wave:ApplyHeat(false)
	RemoveDisasterNotifications("DisasterColdWave")
	if g_ColdWave == cold_wave then
		PlayFX({
			actionFXClass = "ColdWave",
			actionFXMoment = "end",
			map = map,
		})
		g_ColdWave = false
		g_ColdWaveStartTime = false
		g_ColdWaveEndTime = false
		Msg("ColdWaveEnded", map)
	end
end

GameVar("FirstColdWave", true)
MapGameTimeRepeat("ColdWave", const.DayDuration, function(dt, map)
	local cold_wave = GetColdWaveDescr()
	if not cold_wave then
		return
	end
	
	local wait_time = 0
	-- find wait time
	if cold_wave.seasonal then
		wait_time = wait_time + cold_wave.seasonal_sols * day_duration
	else
		if FirstColdWave then
			wait_time = cold_wave.birth_hour + SessionRandom:Random(cold_wave.spawntime_random)
		else
			wait_time = wait_time + SessionRandom:Random(cold_wave.spawntime, cold_wave.spawntime_random)
		end
	end
		
	-- wait and show the notification
	local start_time = GameTime()
	local last_check_time = GameTime()
	while ColdWavesDisabled or IsDisasterPredicted() or IsDisasterActive() or (GameTime() - start_time < wait_time) do
		local dt = GameTime() - last_check_time
		last_check_time = GameTime()
		if ColdWavesDisabled or IsDisasterPredicted() or IsDisasterActive() then
			wait_time = wait_time + dt
		else
			local warn_time = GetDisasterWarningTime(cold_wave)
			if last_check_time - start_time > wait_time - warn_time then
				AddDisasterNotification("DisasterColdWave","ColdWave2", {
					start_time = last_check_time, 
					expiration = warn_time,
					end_time = last_check_time + warn_time,
					early_warning = GetEarlyWarningText(warn_time),
					num_of_sensors = GetTowerCountText(),
					title_right = T(742072823095, "Starts in <countdown>"),
					},					
				nil, map)
				local city = map.City		
					for _, bld in ipairs(city.labels.Building) do
						if IsKindOf(bld, "ColdSensitive") then
							RequestNewObjsNotif(g_DisastersNotif["DisasterColdWave"],bld, map)
						end
					end
				--ShowDisasterDescription("ColdWave", map)
				WaitMsg("TriggerColdWave", wait_time - (GameTime() - start_time))
				while IsDisasterActive() do
					WaitMsg("TriggerColdWave", 5000)
				end
				break
			end
		end
		local forced = WaitMsg("TriggerColdWave", 5000)
		if forced then
			break
		end
	end
	FirstColdWave = false
	if not ColdWavesDisabled then
		StartColdWave(cold_wave)
	end
end, function(map)
	return map == MainMap and not IsGameRuleActive("NoDisasters")
end)

----

DefineClass.ColdWaveInstance =
{
	__parents = { "BaseHeater", "Object" },
	settings = false,
	temp_drop = 0,
	heat = -2*const.MaxHeat,
	GetHeatRange = empty_func,
	GetHeatBorder = empty_func,
	GetHeatCenter = empty_func,
}

function ColdWaveInstance:ApplyForm(grid, heat)
	Heat_AddAmbient(grid, heat)
end

----

DefineClass.ColdArea =
{
	__parents = { "EditorMarker", "BaseHeater", "EditorRangeObject" },
	properties =
	{
		{ category = "Cold", name = T(643, "Range"),        id = "Range",       editor = "number", default = 512*guim, scale = guim, min = 0, max = 2048 * guim, slider = true, buttons = {{"Apply", "Reapply"}}},
		{ category = "Cold", name = T(841, "Ice Strength"), id = "IceStrength", editor = "number", default = 100, min = 0, max = 100, slider = true},
	},
	Scale = 1000,
	heat = -const.MaxHeat,
	is_static = true,
	noise = "ColdArea",
	dbg_range_color = cyan,
}

function ColdArea:Init()
	self:SetScale(self.Scale)
end

function ColdArea:Done(done_map)
	if done_map then return end
	SetFrostStrength(self:GetMap(), self, 0)
end

function ColdArea:GameInit()
	self:ApplyHeat(true)
end

function ColdArea:Reapply(self)
	self:ApplyHeat(true)
end

function ColdArea:GetHeatRange()
	return self.Range
end

function ColdArea:EditorGetRange()
	return self.Range
end

function ColdArea:ApplyForm(grid, heat, center_x, center_y, radius, border, map_width, map_height, map_border, grid_tile)
	if radius == 0 then
		return
	end
	local max_size = self.Range / (2 * guim)
	local noise_size = NextPowerOf2(max_size)
	noise_size = Clamp(noise_size / 2, 32, 256)
	local noise_center = point(noise_size / 2, noise_size / 2)
	local form_obj = NoisePresets[self.noise]
	if not form_obj then
		StoreErrorSource(self, "Missing cloud form preset")
		return
	end
	local seed = xxhash64(Maps[self].name, center_x, center_y)
	local pattern = form_obj:GetNoise(seed, NewComputeGrid(noise_size, noise_size, "F"))
	local minx, miny, maxx, maxy = GridMinMaxDist(pattern, noise_center)
	local radius_max = Max(maxx - noise_center:x(), maxy - noise_center:x())
	if radius_max == 0 then
		StoreErrorSource(self, "Cloud form error")
		return
	end
	SetFrostStrength(self:GetMap(), self, self.IceStrength)
	Heat_AddColdArea(grid, pattern, radius_max, center_x, center_y, radius, heat, map_width, map_height, map_border, grid_tile)
	pattern:free()
end

function ColdArea:EditorEnter()
	EditorRangeObject.EditorEnter(self)
	EditorMarker.EditorEnter(self)
end

function ColdArea:EditorExit()
	EditorRangeObject.EditorExit(self)
	EditorMarker.EditorExit(self)
end

function CheatColdWave(setting)
	CheatStopDisaster()
	if not setting and GetColdWaveDescr() then
		Msg("TriggerColdWave")
	else
		CreateGameTimeThread(function()
			setting = setting or MainMap.mapdata.MapSettings_ColdWave
			local data = Presets.MapSettings.ColdWave
			StartColdWave(data[setting] or data["ColdWave_VeryLow"])
		end)
	end
end

function CheatDisasterWarning()
	if IsDisasterPredicted() then 
		return 
	end
	local disaster = "ColdWave2"
	local cold_wave = GetColdWaveDescr()
	if not cold_wave then
		return
	end	
	local warn_time = GetDisasterWarningTime(cold_wave)
	local map = MainMap
	AddDisasterNotification("DisasterColdWave",disaster, {
		start_time = GameTime(),
		expiration = warn_time,
		end_time = GameTime() + warn_time,
		early_warning = GetEarlyWarningText(warn_time),
		num_of_sensors = GetTowerCountText() },
	nil, map)
--	ShowDisasterDescription(disaster, map)
end

function StopColdWave()
	Msg("ColdWaveCancel", MainMap)
end

function OnMsg.CheatStopDisaster()
	if not HasColdWave() then return end
	StopColdWave()
end
