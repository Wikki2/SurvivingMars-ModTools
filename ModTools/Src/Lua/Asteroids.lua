UndefineClass("Asteroids")
DefineClass.Asteroids = {
	__parents = { "InitDone" },
	asteroid_count = 0, -- ever increasing
	asteroids = false,
	extended_duration = 0,
}

function Asteroids:Init()
	self.asteroids = {}
end

function Asteroids:UIAbandonAsteroid(idx)
	local asteroid = self.asteroids[idx]
	self:NotifyRocketsAsteroidMovingOutOfRange(asteroid)
	LeaveAfterDelay(asteroid)
	self:RemoveAsteroid(idx)
	RemoveAsteroidMapAsync(asteroid)
end

function Asteroids:NotifyRocketsAsteroidMovingOutOfRange(asteroid)
	local city = asteroid.map and asteroid.map.City
	if city then
		for _, rocket in ipairs(city.labels.AllRockets) do
			local last_second_departure = rocket.landed and rocket:HasEnoughFuelToLaunch() and rocket.command ~= "WaitMaintenance"
			if last_second_departure then
				rocket:LastSecondLaunch()
			end
		end
	end
	
	for _, rocket in ipairs(UIColony.city_labels.labels.LanderRocketBase) do
		if rocket:CanCancelFlight() and rocket.target_spot.spot_type == "asteroid" and rocket.target_spot.asteroid == asteroid then
			rocket:CancelFlight()
		end
	end
end

function RemoveAsteroidMap(map)
	if CurrentMap == map then
		ChangeCurrentMapSlot(MainMap.slot)
	end
	local city = map.City
	if city then
		for _,rocket in ipairs(city.labels.AllRockets) do
			Msg("RocketLost",rocket)
		end
	end
	ChangeMapInSlot(map.slot, "")
end

function RemoveAsteroidMapAsync(asteroid)
	CreateGameTimeThread(function()
		local map = asteroid:GetMap()
		local city = map and asteroid:GetMap().City
		if city then
			local rockets_to_depart = #city.labels.AllRockets > 0
			while city and rockets_to_depart do
				Sleep(500)
				rockets_to_depart = false
				for i, rocket in ipairs(city.labels.AllRockets) do
					if rocket:IsDeparting() then
						rockets_to_depart = true
						break
					end
				end
			end
		end
		if map then
			CreateRealTimeThread(RemoveAsteroidMap, map)
		end
	end)
end

function SwitchToAsteroidMap(asteroid)
	if not asteroid.available then return end
	CreateRealTimeThread(function()
		-- Generate the map on first click
		TurnOffOverviewMode()
		Asteroids:GenerateMap(asteroid)
		RemoveOnScreenNotification("AsteroidOutOfRange")
		asteroid:ChangeToMap()
		ChangeCurrentMapSlot(asteroid:GetMap().slot)
	end)
end

function Asteroids:GetRemainingTime(asteroid)
	return not asteroid.caught and asteroid.end_time and asteroid.end_time - GameTime()
end

function Asteroids:HourlyUpdate(hour)
	for idx, asteroid in ipairs(self.asteroids) do
		local remaining_time = self:GetRemainingTime(asteroid)
		
		local time_limit = const.DayDuration * g_Consts.AsteroidOutOfRangeWarningInSols
		if remaining_time and remaining_time > time_limit - const.HourDuration and remaining_time <= time_limit then
			if asteroid.index == 1 and asteroid.map.City and #asteroid.map.City.labels.LanderRocketBase > 0 then
				ShowPopupNotification("FirstAsteroid_Time", {sols = g_Consts.AsteroidOutOfRangeWarningInSols})
			end
		end
		
		if remaining_time and remaining_time <= 0 then
			self:NotifyRocketsAsteroidMovingOutOfRange(asteroid)
			LeaveAfterDelay(asteroid)
			local popup_params = {
				asteroid = asteroid.title, 
				start_minimized = CurrentMap.mapdata.Environment ~= "Asteroid",
			}
			CreateRealTimeThread(function()
				WaitPopupNotification("AsteroidLost", popup_params, false)
				RemoveAsteroidMapAsync(asteroid)
			end)
			self:RemoveAsteroid(idx)
		end
	end
	ObjModified(self.asteroids)
end

function Asteroids:AddAsteroid(asteroid_preset, force_unlock)
	self.asteroid_count = self.asteroid_count + 1
	local discovered_map = SessionRandom:TableRand(asteroid_preset.map)
	local map_data = MapData[discovered_map]:CreateInstance()

	map_data.RandomMapPreset = asteroid_preset.mappreset
	map_data.OverviewOrientation = SessionRandom:Random(0, 5) * 60

	local preset = RandomMapPresets[map_data.RandomMapPreset]
	local props = GetModifiedProperties(preset)
	local res_info = PreGenerateResourceInfo(props)
	map_data.res_info = res_info

	local asteroid_duration = Random(asteroid_preset.minDuration, asteroid_preset.maxDuration) * const.DayDuration
	
	if not self.has_mini_mystery then
		local candidate_sequences = table.subtraction(asteroid_preset.sequences, self.previous_mini_mysteries or empty_table)
		local mini_mystery = table.rand(candidate_sequences)
		if mini_mystery then
			self.has_mini_mystery = mini_mystery
		end
	end

	local asteroid_name = GenerateAsteroidName()

	table.insert(self.asteroids, MapDescriptor:new{
		mini_mystery = self.has_mini_mystery,
		map_name = discovered_map,
		mapdata = map_data,
		title = asteroid_name,
		description = asteroid_preset.description,
		duration = asteroid_duration,
		start_time = GameTime(),
		end_time = GameTime() + asteroid_duration,
		available = force_unlock or false,
		scanned = force_unlock or false,
		caught = false,
		catch_reasons = {},
	})

	ObjModified(self.asteroids)
	return self.asteroids[#self.asteroids]
end

function Asteroids:RemoveAsteroid(idx)
	local asteroid = self.asteroids[idx]
	for _, f in ipairs(asteroid.done_funcs) do
		f(asteroid.map)
	end
	asteroid.done_funcs = nil
	asteroid.poi.left_away = true
	Msg("AsteroidLost", asteroid)

	DoneObject(asteroid.poi)
	table.remove(self.asteroids, idx)
	ObjModified(self.asteroids)
	
	RemoveOnScreenNotification("ArriveAsteroid")
	RemoveOnScreenNotification("popupReconCenterDiscoveryAsteroid")
	RemoveOnScreenNotification("popupFirstAsteroid")
end

function Asteroids:ClearAsteroids()
	for idx, asteroid in ripairs(self.asteroids) do
		self:RemoveAsteroid(idx)
		RemoveAsteroidMapAsync(asteroid)
	end
end

function Asteroids:UnlockAsteroids()
	for _,asteroid in ipairs(self.asteroids) do
		asteroid.available = true
	end
end

function Asteroids:SpawnAsteroid(discovery_preset, force_unlock)
	local asteroid = self:AddAsteroid(discovery_preset, force_unlock)
	SpawnAsteroidPoI(MainCity, asteroid)
	Msg("SpawnedAsteroid", asteroid)
end

function Asteroids:GetNumAsteroids()
	return #self.asteroids
end

function Asteroids:GenerateMap(asteroid)
	if asteroid.map then
		return	-- already generated
	end

	local map_slot = asteroid:GenerateMapSlot()
	local params = {
		map_name = asteroid.map_name,
		map_slot = map_slot,
		skip_map_change = true,
		dont_gen_additional = true,
		no_new_game = true,
		variation = asteroid.map_variation,
		descriptor = asteroid,
		on_map_generated = function(map)
			asteroid.map = map
			asteroid[true] = map_slot
			for _, f in ipairs(asteroid.poi.map.load_funcs) do
				f(map)
			end
		end,
	}
	GenerateRandomMap(asteroid.map_name, asteroid.mapdata.RandomMapPreset, params)
end

function Asteroids:LoadAsteroid(asteroid)
	TurnOffOverviewMode()
	Asteroids:GenerateMap(asteroid)
	RemoveOnScreenNotification("ArriveAsteroid")
	asteroid:ChangeToMap(false)
end

GameVar("CaptureAsteroids", false)

function Asteroids:CaptureAsteroid(asteroid, reason)
	asteroid.catch_reasons = asteroid.catch_reasons or {}
	assert(not asteroid.catch_reasons[reason])
	asteroid.catch_reasons[reason] = true

	if not asteroid.caught then
		asteroid.caught = asteroid.end_time - GameTime()
	end
	asteroid.end_time = false
end

function Asteroids:ReleaseAsteroid(asteroid, reason)
	assert(asteroid.catch_reasons and asteroid.catch_reasons[reason])
	if not asteroid.catch_reasons then
		return
	end

	asteroid.catch_reasons[reason] = nil
	if next(asteroid.catch_reasons) == nil then
		asteroid.end_time = GameTime() + asteroid.caught
		asteroid.caight = false
	end
end

function Asteroids:IsAsteroidCaptured(asteroid, reason)
	return asteroid.catch_reasons and (not reason or asteroid.catch_reasons[reason])
end

function LeaveAfterDelay(map_to_leave, time)
	time = time or 30*1000
	CreateGameTimeThread(function()
		Sleep(time)
		if CurrentMap == map_to_leave then
			CreateRealTimeThread(ChangeCurrentMapSlot, MainMap.slot)
		end
	end)
end

function UpgradeAsteroidDuration(self, colony, amount)
	local game_time = GameTime()
	for _, asteroid in ipairs(colony.asteroids) do
		if asteroid.end_time then
			local elapsed_duration = game_time - asteroid.start_time
			local current_duration = asteroid.end_time - asteroid.start_time
			local extended_duration = MulDivRound(current_duration, 100 + amount, 100)
			asteroid.end_time = asteroid.start_time + extended_duration
		end
	end
	colony.extended_duration = amount
	ObjModified(colony.asteroids)
end

--[[@@@
Instantly grant recon points, as if a recon center generated them.
@function void Gameplay@GrantReconPoints(int amount)
@param int amount - amount of points to grant.
]]
function GrantReconPoints(amount)
	UIColony:AddReconPoints(amount)
end

function OnMsg.TechResearched(tech_id, research)
	if (tech_id == "ReconCenter" and not research:IsTechResearched("MicroGLanders"))
	or (tech_id == "MicroGLanders" and not research:IsTechResearched("ReconCenter")) then
		UIColony:SpawnAsteroid(Presets.DiscoveryAsteroidPreset.Default["Asteroid_C"], false)
		MainCity:AddPrefabs("MicroGAutoExtractor", 1)
		if HintsEnabled then
			HintTrigger("HintAsteroids")
		end
	end
end

function OnMsg.TechResearched(tech_id, research)
	if (tech_id == "AdvancedPassengerModule" and research:IsTechResearched("MicroGLanders")) 
	or (tech_id == "MicroGLanders" and research:IsTechResearched("AdvancedPassengerModule")) then
		UnlockBuilding("LanderRocketBuilding")
	end
end

function OnMsg.SpawnedAsteroid(asteroid)
	if UIColony.asteroid_count == 1 then	-- this always increases
		-- make sure the pop-up is shown only the first time
		ShowPopupNotification("FirstAsteroid")
	end
end

function SavegameFixups.RecoverAsteroidsCatchReasons()
	for _, city in ipairs(Cities) do
		local colony = city.colony
		for _, asteroid_catcher in ipairs(city.labels.AsteroidCatcher) do
			for _, capture in ipairs(asteroid_catcher.captures) do
				if not colony:IsAsteroidCaptured(capture.asteroid, asteroid_catcher) then
					colony:CaptureAsteroid(capture.asteroid, asteroid_catcher)
				end
			end
		end
	end
end