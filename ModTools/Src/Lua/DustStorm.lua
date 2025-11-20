DefineClass.MapSettings_DustStorm =
{
	__parents = { "MapSettings" },
	properties =
	{
		{ id = "name",				name = "Name",                		editor = "text",    default = "dust" },
		{ id = "seasonal",			name = "Seasonal",           			editor = "bool",    default = false, },
		{ id = "seasonal_sols",		name = "Seasonal Sols",					editor = "number",	default = 10, no_edit = function(self) return not self.seasonal end },
		{ id = "target_dust",		name = "Dust on Targets(per sec)",	editor = "number",	default = 50 },
		{ id = "solar_penalty",		name = "Solar Penalty(percents)",		editor = "number",	default = 60, min = 0, max = 100 },
		{ id = "min_duration",		name = "Min Duration",					editor = "number",	default = 25 * const.HourDuration, scale = const.HourDuration, help = "In Hours" },
		{ id = "max_duration",		name = "Max Duration",					editor = "number",	default = 75 * const.HourDuration, scale = const.HourDuration, help = "In Hours" },
		{ id = "electrostatic",		name = "Electrostatic Storm Chance",	editor = "number",	default = 3, min = 0, max = 100 },
		{ id = "great",				name = "Great Storm Chance",			editor = "number",	default = 3, min = 0, max = 100 },
		{ id = "strike_interval",	name = "Strikes Interval"		,		editor = "number",	default = 3 * 1000, scale = 1000, category = "Electrostatic Storm", help = "In Seconds"},
		{ id = "strike_random",		name = "Strikes Randomize",			editor = "number",	default = 5 * 1000, scale = 1000, category = "Electrostatic Storm", help = "In Seconds" },
		{ id = "strike_radius",		name = "Strikes Radius",				editor = "number",	default = 20 * guim, scale = guim, category = "Electrostatic Storm", help = "In Meters" },
		{ id = "strike_discharge",	name = "Strikes Discharge",			editor = "number",	default = 100 * 1000, category = "Electrostatic Storm" },
		{ id = "strike_suspend",	name = "Strikes Suspend",				editor = "number",	default = 24 * const.HourDuration, scale = const.HourDuration, category = "Electrostatic Storm", help = "In Seconds" },
	},
	group = "DustStorm",

	noon = "DustStorm_Noon",
	dusk = "DustStorm_Dusk",
	evening = "DustStorm_Evening",
	night = "DustStorm_Night",
	dawn = "DustStorm_Dawn",
	morning = "DustStorm_Morning",
}

GameVar("g_DustStorm", false)
GameVar("g_DustStormType", false)
GameVar("g_DustStormStopped", false)
GameVar("g_DustStormDuration", 0)
GameVar("g_DustStormStart", false)
GameVar("g_DustStormEnd", false)

function HasDustStorm(map)
	return (MainMap == map or map == nil) and g_DustStorm
end

function TFormat.has_duststorm()
	return HasDustStorm(CurrentMap)
end

local hour_duration = const.HourDuration
local day_duration = const.DayDuration

local function GetDustStormDescr()
	local preset_name = MainMap.mapdata.MapSettings_DustStorm
	if preset_name == "disabled" then
		return
	end
	
	local data = Presets.MapSettings.DustStorm
	local dust_storm = data[preset_name] or data["DustStorm_VeryLow"]
	
	local orig_data = (dust_storm and not dust_storm.forbidden) and dust_storm
	return OverrideDisasterDescriptor(orig_data)
end

local function apply_dust(label, dust, batch, batches)
	local IsObjInDome = IsObjInDome
	local count = #label
	local start_i, end_i = 1, count
	if count > batches then
		start_i = 1 + count * (batch - 1) / batches
		end_i = count * batch / batches
	elseif batch > 1 then
		return
	end
	for i = start_i, end_i do
		local obj = label[i]
		if not IsObjInDome(obj) then
			obj:AddDust(dust)
		end
	end
end

local function apply_dust_elements(grid, dust, batch, batches)
	local IsKindOf = IsKindOf
	for i = 1, #grid do
		local elements = grid[i].elements
		local count = #elements
		local start_i, end_i = 1, count
		if count > batches then
			start_i = 1 + count * (batch - 1) / batches
			end_i = count * batch / batches
		elseif batch > 1 then
			end_i = 0 -- continue
		end
		for i = start_i, end_i do
			local obj = elements[i].building
			if IsKindOf(obj, "DustGridElement") then
				obj:AddDust(dust)
			end
		end
	end
end

local suspend_reason = const.DustStormSuspendReason
local suspend_labels = const.DustStormSuspendBuildings

if FirstLoad then
	g_SuspendLabels = false
end

function OnMsg.BuildingTemplatesCreated()
	g_SuspendLabels = {}
	for id, bld in pairs(BuildingTemplates) do
		if bld.suspend_on_dust_storm then
			g_SuspendLabels[#g_SuspendLabels + 1] = id
		end
	end
end

function FuelExplosion(obj)
	PlayFX("FuelExplosion", "start", obj)
	AddOnScreenNotification("FuelDestroyed", nil, {}, {obj}, obj:GetMap())
	local IsObjInDome = IsObjInDome
	local in_dome = IsObjInDome(obj)
	obj:MapForEach(obj, 30*guim,
		"Colonist",
		function(colonist)
			if not colonist:IsDying() and in_dome == IsObjInDome(colonist) then
				colonist:DieByDisaster("fuel explosion")
			end
		end)
end

function DisasterDustStormParamsFn(displayed_in_notif)
	local texts = {T(737620184404, "May damage pipes and cables"),T(940640063762, "Buildings will need maintenance sooner")}
	local params = {rollover_title = T(163124749403, "Dust Storm"), rollover_text = table.concat(texts, "\n") }
	
	local building_classes = {}
	for _, obj in ipairs(displayed_in_notif) do
		local bldclass = obj.class
		local sub = g_DustStormDuration > 0 and not g_DustStormStopped and "stopped" or "affected"
		building_classes[sub] = building_classes[sub] or {}
		building_classes[sub][bldclass] = building_classes[sub][bldclass] or {}
		table.insert(building_classes[sub][bldclass],obj)		
	end
	
	local list_items = {}
	for _, class in pairs(building_classes.stopped) do
		local obj = class[1]
		list_items [#list_items + 1] = {reason =  T{518929963853, "Building stopped: <display_name>", display_name = obj.display_name}, obj = obj, obj_icon = obj.display_icon, items = class}
	end		
	for _, class in pairs(building_classes.affected) do
		local obj = class[1]
		list_items [#list_items + 1] = {reason =  T{626791562040, "Building affected: <display_name>", display_name = obj.display_name}, obj = obj, obj_icon = obj.display_icon, items =   class}
	end
	params.items = list_items
	return params
end

function ExtendDustStorm(time)
	if HasDustStorm() then
		g_DustStormDuration = g_DustStormDuration + time
		g_DustStormEnd = g_DustStormEnd + time
		AddDisasterNotification("DisasterDustStorm", g_DustStorm.type .. "DustStormDuration", {
			start_time = g_DustStormStart,
			expiration = g_DustStormEnd - g_DustStormStart,
			end_time = g_DustStormEnd,
			title_right = T(551663011287, "Ends in <countdown>"),
		}, "extend", MainCity:GetMap())
	end
end

function StartDustStorm(storm_type, dust_storm, map)
	assert(not HasDustStorm(), "Dust storm is already present!")
	g_DustStormDuration = SessionRandom:Random(dust_storm.min_duration, dust_storm.max_duration)
	g_DustStorm = { type = storm_type, descr = dust_storm, start_time = GameTime(), duration = g_DustStormDuration }
	Msg("DustStorm", map)
	RemoveDisasterNotifications("DisasterDustStorm")
	local preset = storm_type .. "DustStormDuration"
	g_DustStormStart = GameTime()
	g_DustStormEnd = g_DustStormStart + g_DustStormDuration
	local id = AddDisasterNotification("DisasterDustStorm", preset, {
		start_time = g_DustStormStart,
		expiration = g_DustStormDuration,
		end_time = g_DustStormEnd,
		title_right = T(551663011287, "Ends in <countdown>"),
	}, nil, map)
	g_DisastersNotif["DisasterDustStorm"] = {}

	--ShowDisasterDescription("DustStorm", map)
	local target_dust = g_DustStorm.type == "great" and 2 * dust_storm.target_dust or dust_storm.target_dust
	local time = 0
	local next_strike = GameTime() + dust_storm.strike_interval + SessionRandom:Random(dust_storm.strike_random)
	if g_DustStorm.type == "electrostatic" then
		PlayFX({
			actionFXClass = "ElectrostaticStorm", 
			actionFXMoment = "start",
			map = map,
		})
	elseif g_DustStorm.type == "great" then
		PlayFX({
			actionFXClass = "GreatStorm", 
			actionFXMoment = "start",
			map = map,
		})
	else
		PlayFX({
			actionFXClass = "DustStorm", 
			actionFXMoment = "start",
			map = map,
		})
	end
	g_DustStormStopped = false
	-- dust is applied to objects in batches
	local city = map.City
	local interval = 100
	local dust_labels = { "Building", "Drone", "Rover", "Dome" }
	local dust_grids = { "water", "electricity" }
	local max_count = 0
	local city = map.City
	for _, label_name in ipairs(dust_labels) do
		max_count = Max(#city.labels[label_name], max_count)
	end
	for _, grid_name in ipairs(dust_grids) do
		for _, grid in ipairs(city[grid_name]) do
			max_count = Max(#grid.elements, max_count)
		end
	end
	local period = Max(max_count / 2, 1000)
	local period_dust = target_dust * period / 1000
	local batches = period / interval
	local batch = 1
	while not g_DustStormStopped and g_DustStormDuration > 0 do
		for _, label_name in ipairs(dust_labels) do
			apply_dust(city.labels[label_name], period_dust, batch, batches)
		end
		for _, grid_name in ipairs(dust_grids) do
			apply_dust_elements(city[grid_name], period_dust, batch, batches)
		end
		if g_DustStorm.type == "electrostatic" and GameTime() > next_strike then
			next_strike = GameTime() + dust_storm.strike_interval + SessionRandom:Random(dust_storm.strike_random)
			local strike_pos = GetRandomPassable(map):SetTerrainZ(map)
			local strike_radius = dust_storm.strike_radius
			PlayFX({
				actionFXClass = "ElectrostaticStormArea", 
				actionFXMoment = "start", 
				action_pos = strike_pos,
				map = map,
			})
			PlayFX({
				actionFXClass = "ElectrostaticStorm", 
				actionFXMoment = "hit-moment" .. tostring(1 + SessionRandom:Random(4)), 
				action_pos = strike_pos,
				map = map,
			})
			local fuel_explosions
			local IsObjInDome = IsObjInDome
			local IsKindOf = IsKindOf
			local IsCloser2D = IsCloser2D
			local FuelExplosion = FuelExplosion
			map:MapForEach(strike_pos, strike_radius + GetEntityMaxSurfacesRadius(), 
				"Colonist", "Building", "Drone", "RCRover", "ResourceStockpileBase",
				function(obj)
					if not IsCloser2D(obj, strike_pos, strike_radius) or IsObjInDome(obj) then
						return
					end
					if IsKindOf(obj, "Building") and obj.disasters_strike_immunity then
						return
					end
					PlayFX({
						actionFXClass = "ElectrostaticStormObject",
						actionFXMoment = "start",
						target = obj,
						action_pos = strike_pos,
					})
					if IsKindOf(obj, "Drone") then
						obj:UseBattery(obj.battery)
					elseif IsKindOf(obj, "RCRover") then
						obj:SetCommand("Malfunction")
					elseif IsKindOf(obj, "UniversalStorageDepotBase") then
						if not IsKindOf(obj, "RocketBase") and obj:GetStoredAmount("Fuel") > 0 then
							obj:CheatEmpty()
							fuel_explosions = fuel_explosions or {}
							fuel_explosions[#fuel_explosions + 1] = obj
						end
					elseif IsKindOf(obj, "ResourceStockpileBase") then
						local amount = obj:GetStoredAmount()
						if obj.resource == "Fuel" and amount > 0 then
							obj:AddResourceAmount(-amount, true)
							fuel_explosions = fuel_explosions or {}
							fuel_explosions[#fuel_explosions + 1] = obj
						end
					elseif IsKindOf(obj, "Building") then
						obj:SetSuspended(true, "Suspended", dust_storm.strike_suspend)
						RequestNewObjsNotif(g_DisastersNotif["DisasterDustStorm"],obj, map)
						if IsKindOf(obj, "ElectricityStorage") then
							obj.electricity.current_storage = Max(0, obj.electricity.current_storage - dust_storm.strike_discharge)
						end
					elseif IsKindOf(obj, "Colonist") then
						if not obj:IsDying() then
							assert(not obj:IsInDome())
							obj:DieByDisaster("lighting strike")
						end
					end
				end)
			for _, obj in ipairs(fuel_explosions) do
				if IsValid(obj) then
					FuelExplosion(obj)
				end
			end
		end
		if batch == 1 and time > hour_duration then
			for _, label in ipairs(g_SuspendLabels or suspend_labels) do
				for _, bld in ipairs(city.labels[label]) do
					if not bld.suspended and not IsObjInDome(bld) then
						bld:SetSuspended(true, suspend_reason)
 						RequestNewObjsNotif(g_DisastersNotif["DisasterDustStorm"],bld, map)
					end
				end
			end
		end
		local delta = Min(g_DustStormDuration, interval)
		Sleep(delta)
		time = time + delta
		g_DustStormDuration = g_DustStormDuration - delta
		batch = batch < batches and (batch + 1) or 1
	end
	
	local actionFXClass = "DustStorm"
	if g_DustStorm.type == "electrostatic" then
		actionFXClass = "ElectrostaticStorm"
	elseif g_DustStorm.type == "great" then
		actionFXClass = "GreatStorm"
	end
	
	PlayFX({
		actionFXClass = actionFXClass, 
		actionFXMoment = "end",
		map = map,
	})
	
	g_DustStorm = false
	g_DustStormStart = false
	g_DustStormEnd = false
	RemoveDisasterNotifications("DisasterDustStorm")
	Msg("DustStormEnded", map)
end

function OnMsg.DustStormEnded(map)
	local buildings = map.City.labels.Suspended or ""
	for i = #buildings, 1, -1 do
		local bld = buildings[i]
		bld:SetSuspended(false, suspend_reason)
		DiscardNewObjsNotif(g_DisastersNotif["DisasterDustStorm"] or {},bld, map)
	end
end

function OnMsg.AddToLabel(label, bld)
	local labels = g_SuspendLabels or suspend_labels
	if not table.find(labels, label) then
		return
	end	
	if not IsObjInDome(bld) and HasDustStorm(bld:GetMap()) or g_DisastersPredicted["DisasterDustStorm"] then
		RequestNewObjsNotif(g_DisastersNotif["DisasterDustStorm"],bld, bld:GetMap())
	end
end

function OnMsg.RemoveFromLabel(label, bld)
	local labels = g_SuspendLabels or suspend_labels
	if not table.find(labels, label) then
		return
	end	
	if not IsObjInDome(bld) and HasDustStorm(bld:GetMap()) or g_DisastersPredicted["DisasterDustStorm"] then
		DiscardNewObjsNotif(g_DisastersNotif["DisasterDustStorm"],bld, bld:GetMap())
	end
end

GlobalGameTimeThread("DustStorm", function()
	if IsGameRuleActive("NoDisasters") then return end
	if GeneratingMap then
		WaitMsg("MapGenerated")	
	end	
	local dust_storm = GetDustStormDescr()
	if not dust_storm then
		return
	end
	
	-- wait a few sols
	local wait_time = 0
	if not dust_storm.seasonal then
		wait_time = dust_storm.birth_hour + SessionRandom:Random(dust_storm.spawntime_random)
	end
	
	local first = true
	while true do
		-- find wait time and next storm type
		if dust_storm.seasonal then
			wait_time = wait_time + dust_storm.seasonal_sols * day_duration
		else
			if not first then
				wait_time = wait_time + SessionRandom:Random(dust_storm.spawntime, dust_storm.spawntime_random)
			end
		end
		if not g_DustStormType then
			local rand = SessionRandom:Random(101)
			if rand < dust_storm.electrostatic then
				g_DustStormType = "electrostatic"
			elseif rand < dust_storm.electrostatic + dust_storm.great then
				g_DustStormType = "great"
			else	
				g_DustStormType = "normal"
			end
		end
		
		-- wait and show the notification
		local start_time = GameTime()
		local last_check_time = GameTime()
		while DustStormsDisabled or IsDisasterPredicted() or IsDisasterActive() or (GameTime() - start_time < wait_time) do
			local dt = GameTime() - last_check_time
			last_check_time = GameTime()
			if DustStormsDisabled or IsDisasterPredicted() or IsDisasterActive() then
				wait_time = wait_time + dt
			else
				local warn_time = GetDisasterWarningTime(dust_storm)
				if last_check_time - start_time > wait_time - warn_time then
					local map = MainMap
					AddDisasterNotification("DisasterDustStorm",g_DustStormType .. "DustStorm2",
						{ 	start_time = last_check_time,
							expiration = warn_time,
							end_time = last_check_time+warn_time,
							early_warning = GetEarlyWarningText(warn_time),
							num_of_sensors = GetTowerCountText(),
							title_right = T(742072823095, "Starts in <countdown>"),
						}, nil, map)
					--ShowDisasterDescription("DustStorm", map)
						-- potencially affected buildings
					local city = map.City		
					for _, label in ipairs(g_SuspendLabels or suspend_labels) do
						for _, bld in ipairs(city.labels[label]) do
							if not IsObjInDome(bld) then
								RequestNewObjsNotif(g_DisastersNotif["DisasterDustStorm"],bld, map)
							end
						end
					end

					WaitMsg("TriggerDustStorm", wait_time - (GameTime() - start_time))
					while IsDisasterActive() do
						WaitMsg("TriggerDustStorm", 5000)
					end
					break
				end
			end
			local forced = WaitMsg("TriggerDustStorm", 5000)
			if forced then
				break
			end
		end
		first = false
		wait_time = 0
		local next_storm = g_DustStormType
		g_DustStormType = false
		if not DustStormsDisabled then
			StartDustStorm(next_storm, dust_storm, MainMap)
		end
		
		local new_dust_storm = GetDustStormDescr()
		while not new_dust_storm do
			Sleep(const.DayDuration)
			new_dust_storm = GetDustStormDescr()
		end
		dust_storm = new_dust_storm
	end
end)

function CheatDustStorm(storm_type, setting)
	CheatStopDisaster()
	if not setting and GetDustStormDescr() then
		g_DustStormType = storm_type
		Msg("TriggerDustStorm")
	else
		CreateGameTimeThread(function()
			setting = setting or MainMap.mapdata.MapSettings_DustStorm
			local data = Presets.MapSettings.DustStorm
			StartDustStorm(storm_type, data[setting] or data["DustStorm_VeryLow"], MainMap)
		end)
	end
end

function StopDustStorm()
	g_DustStormStopped = true
end

function OnMsg.CheatStopDisaster()
	if not HasDustStorm() then return end
	StopDustStorm()
end
