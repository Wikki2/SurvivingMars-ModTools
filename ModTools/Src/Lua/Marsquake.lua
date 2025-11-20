--This is the building that will trigger and attract marsquakes
local building_label = "MagneticFieldGenerator"

DefineClass.MapSettings_Marsquake = {
	__parents = { "MapSettings" },
	properties = {
		{ id = "min_buildings", name = "Min Buildings",     editor = "number", default = 2,  help = "Used to determine which preset to use depening on the number of buildings" },
		{ id = "max_buildings", name = "Max Buildigns",     editor = "number", default = 6,  help = "Used to determine which preset to use depening on the number of buildings" },
		{ id = "min_range",     name = "Min Hex Range",     editor = "number", default = 10, help = "Min Search range for buildings to affect" },
		{ id = "max_range",     name = "Max Hex Range",     editor = "number", default = 20, help = "Max Search range for buildings to affect" },
		{ id = "min_targets",   name = "Min Targets Count", editor = "number", default = 3,  help = "Min number of buildings to affect" },
		{ id = "max_targets",   name = "Min Targets Count", editor = "number", default = 5,  help = "Max number of buildings to affect" },
	},
	group = "Marsquake",
}

local function DetermineMarsquakeSettings(epicenter_label)
	epicenter_label = epicenter_label or building_label
	local label = MainCity.labels[epicenter_label]
	local cnt = label and #label or 0
	if cnt == 0 then return end

	local settings_to_use
	for _,settings in ipairs(Presets.MapSettings.Marsquake) do
		if settings.min_buildings <= cnt and cnt <= settings.max_buildings then
			return settings
		end
	end
end

function DetermineMarsquakeParams(settings)
	settings = settings or DetermineMarsquakeSettings(building_label)
	if not settings then return 0, 0 end

	local range = AsyncRandRange(settings.min_range, settings.max_range)
	local targets_count = AsyncRandRange(settings.min_targets, settings.max_targets)

	return range, targets_count
end

GameVar("MagneticFieldMarsquakeThread", false)
function OnMsg.ConstructionComplete(bld, dome)
	if IsGameRuleActive("NoDisasters") then return end
	if not IsKindOf(bld, building_label) or MagneticFieldMarsquakeThread then
		return
	end
	
	MagneticFieldMarsquakeThread = CreateGameTimeThread(function()
		while true do
			local settings = DetermineMarsquakeSettings(building_label)
			if not settings then
				Sleep(const.DayDuration)
			else
				Sleep(settings.spawntime + AsyncRand(settings.spawntime_random))
				local range, targets_count = DetermineMarsquakeParams(settings)
				TriggerMarsquake(building_label, range, targets_count)
			end
		end
	end)
end

GameVar("g_MarsquakeActive", false)

local function grid_obj_filter(obj)
	return obj:DoesRequireMaintenance() and not obj:IsMalfunctioned() and not obj.destroyed
end

local function SelectBuildings(epicenter_label, radius, targets_count)
	local label = MainCity.labels[epicenter_label]
	if not label or not next(label) then return end
	local center_building = table.rand(label)
	
	--prefer working buildings (TODO ask windmiller)
	if not center_building.working then
		for i,bld in ipairs(label) do
			if bld.working then
				center_building = bld
				break
			end
		end
	end
	
	--no working buildings
	if not center_building.working then return end
	
	--find all surrounding buildings
	local q, r = WorldToHex(center_building:GetPos())
	local buildings_in_range = HexGridGetObjectsInRange(GetObjectHexGrid(center_building), q, r, radius, "RequiresMaintenance", nil, grid_obj_filter)
	
	targets_count = Min(targets_count, #buildings_in_range)
	
	--choose buildings to destroy
	local affected_buildings = { }
	for i=1,targets_count do
		affected_buildings[i] = buildings_in_range[i]
	end
	for i=targets_count+1,#buildings_in_range do
		local j = AsyncRand(i)
		if j <= targets_count then
			affected_buildings[j] = buildings_in_range[i]
		end
	end
	
	return center_building, affected_buildings
end

function TriggerMarsquake(epicenter_label, radius, targets_count)
	if g_MarsquakeActive then return end

	local center_building, affected_buildings = SelectBuildings(epicenter_label, radius, targets_count)
	if not center_building then return end
	
	local destroy_force = 500
	local shake_force = destroy_force / 2
	
	local durations = { }
	local total_duration = 0
	for i=1,#affected_buildings do
		local duration = 300 + AsyncRand(1200)
		table.insert(durations, duration)
		total_duration = total_duration + duration
	end
	
	g_MarsquakeActive = true
	PlayFX("Marsquake", "start", center_building)
	MarsquakeShakeCamera(durations[1], 0, shake_force, MainMap)
	CreateGameTimeThread(MarsquakeShakeCamera, total_duration, shake_force, nil, MainMap)
	for i=1,#affected_buildings do
		Sleep(durations[i])
		local bld = affected_buildings[i]
		if IsValid(bld) then
			PlayFXAroundBuilding(bld, "Demolish")
			PlayFX("MarsquakeMalfunction", "start", bld)
			bld:SetMalfunction()
		end
	end
	local list_items = {}
	for i, bld in ipairs(affected_buildings) do
		list_items[i] = {reason = T{450006882603, "Building damaged: <display_name>", bld},display_name = bld.display_name,  obj = bld}
	end
	AddOnScreenNotification("Marsquake", nil, { count = #affected_buildings, items = list_items }, affected_buildings, MainMap)
	
	PlayFX("Marsquake", "end", center_building)
	MarsquakeShakeCamera(2000, shake_force, 0, MainMap)
	g_MarsquakeActive = false
end

function MarsquakeShakeCamera(total_time, start_force, end_force, map)
	total_time = total_time or 1000
	start_force = start_force or 300
	end_force = end_force or start_force
	local force_lerp = ValueLerp(start_force, end_force, total_time)
	
	local starting_pos, starting_lookat, dir2D_original
	if not IsCameraLocked() and not CameraTransitionThread then
		starting_pos, starting_lookat = cameraRTS.GetPosLookAt()
		dir2D_original = starting_lookat:SetZ(0)- starting_pos:SetZ(0)
	end
	
	local shake = true
	
	local start_time = now()
	local end_time = now() + total_time
	while true do
		local passed_time = now() - start_time
		if passed_time >= total_time then
			break
		end
		
		if not IsCameraLocked() and not CameraTransitionThread and CurrentMap == map then
			local dir2D
			local next_pos, next_lookat
			
			if starting_pos and starting_lookat then
				--calculate where the camera will move next
				if shake then
					--calculate interpolated force
					local force = force_lerp(passed_time)
					local offset = MulDivRound(force, guim, 100)
					dir2D = SetLen(dir2D_original, offset)
					next_pos = starting_pos + dir2D
					next_lookat = starting_lookat + dir2D
				else
					--return to starting position
					next_pos, next_lookat = starting_pos, starting_lookat
				end
				
				--shake the camera
				cameraRTS.SetCamera(next_pos, next_lookat)
			else
				starting_pos, starting_lookat = cameraRTS.GetPosLookAt()
				dir2D = starting_lookat:SetZ(0)- starting_pos:SetZ(0)
			end
			
			local duration = 30 + AsyncRand(40)
			Sleep(duration)
			
			--allow the player to control the camera
			local cam_pos, cam_lookat = cameraRTS.GetPosLookAt()
			
			if not IsCameraLocked() and not CameraTransitionThread then
				if cam_pos ~= next_pos or cam_lookat ~= next_lookat then
					if shake then
						starting_pos = cam_pos - dir2D
						starting_lookat = cam_lookat - dir2D
					else
						starting_pos = cam_pos
						starting_lookat = cam_lookat
					end
					dir2D_original = starting_lookat:SetZ(0)- starting_pos:SetZ(0)
				end
			else
				starting_pos, starting_lookat = false, false
			end
			
			shake = not shake
		else
			Sleep(100)
		end
	end
	
	if starting_pos and starting_lookat and map == CurrentMap then
		cameraRTS.SetCamera(starting_pos, starting_lookat)
	end
end

function CheatTriggerMarsquake(settings_name)
	local settings = Presets.MapSettings.Marsquake[settings_name]
	local range, targets_count = DetermineMarsquakeParams(settings)
	CreateGameTimeThread(TriggerMarsquake, "Building", range, targets_count)
end

DefineClass.MapSettings_UndergroundMarsquake = {
	__parents = { "MapSettings" },
	group = "UndergroundMarsquake",
}

local spawn_area_radius = 300 * guim
local rubble_count = 10

local function FindEpicentre(map, map_width, map_height)
	local pos = GetRandomPassable(map)

	return GetPlayableAreaNearby(map, pos)
end

local function UndergroundMarsquake_SpawnFX(map, earthshift)
	PlayFX("UndergroundMarsquake", "start", earthshift)
end

local function TriggerUndergroundMarsquake(map, epicentre)
	assert(epicentre)
	local shake_force = 250
	
	local durations = { }
	local total_duration = 0
	for i = 1, rubble_count do
		local duration = 300 + AsyncRand(1200)
		table.insert(durations, duration)
		total_duration = total_duration + duration
	end
	
	MarsquakeShakeCamera(durations[1], 0, shake_force, map)
	CreateGameTimeThread(MarsquakeShakeCamera, total_duration, shake_force, nil, map)
	local all_shifts = {}
	for _,duration in ipairs(durations) do
		local pos = FindCaveInLocation(map, epicentre, spawn_area_radius)
		--pos = point(413500, 288378)
		if pos then
			local shift = TriggerCaveIn(map, pos)
			if shift then
				UndergroundMarsquake_SpawnFX(map, shift)
				table.insert(all_shifts, shift)
			end
		end

		Sleep(duration)
	end
	
	local list_items = {}
	if #all_shifts==1 then
	else
		for i, bld in ipairs(all_shifts) do
			list_items[i] = {reason = T{466101232983, "Cave-in <num>", num = i}, obj_icon = CaveInRubble.display_icon, obj_icon_columns = 2, obj = bld}
		end
	end
	AddOnScreenNotification("UndergroundMarsquake", false,  { count = #all_shifts, items = list_items }, all_shifts, map)	
	MarsquakeShakeCamera(2000, shake_force, 0, map)
end

function CheatTriggerUndergroundCaveIn(pos)
	if CurrentMap.mapdata.Environment == "Underground" then
		CreateGameTimeThread(function()
			TriggerCaveIn(CurrentMap, pos)
		end)
	end
end

function CheatTriggerUndergroundMarsquake()
	local map = CurrentMap
	if map.mapdata.Environment == "Underground" then
		CreateGameTimeThread(function(map)
			local map_width = map.Width
			local map_height = map.Height
			local epicentre = FindEpicentre(map, map_width, map_height)
			if epicentre then
				TriggerUndergroundMarsquake(map, epicentre)
			end
		end, map)
	end
end

local function UndergroundMarsquakeThread(map, map_width, map_height)
	local spawntime = g_Consts.MarsquakeSpawnTime * const.HourDuration
	local spawntime_random = g_Consts.MarsquakeRandomTime * const.HourDuration
	while true do
		local time_until_next = spawntime + SessionRandom:Random(spawntime_random)
		Sleep(time_until_next)
		local epicentre = FindEpicentre(map, map_width, map_height)
		if epicentre then
			TriggerUndergroundMarsquake(map, epicentre)
		end
	end
end

MapVar("UndergroundMarsquakeThreads", false)
function OnMsg.NewMapLoaded(map)
	if IsGameRuleActive("NoDisasters") then return end
	if CurrentMap.mapdata.Environment == "Underground" and HasGameLogic(CurrentMap) then
		local map_width = CurrentMap.Width
		local map_height = CurrentMap.Height
		
		map.UndergroundMarsquakeThreads = CurrentMap:CreateGameTimeThread(function()
			UndergroundMarsquakeThread(map, map_width, map_height)
		end)
	end
end