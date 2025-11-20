DefineClass.MapSwitchClass = {
	__parents = {"XDrawCacheDialog"},
	
	seen_underground = false,
}

function MapSwitchClass:IsAvailable()
	local underground_available = UIColony.underground_map_unlocked
	local asteroids_available = UIColony.asteroid_count > 0
	
	return underground_available or asteroids_available
end

function MapSwitchClass:ShouldShowNotifications(map)
	return HasOnScreenNotficationsOnMap(map)
end

function MapSwitchClass:GetNotificationCountForMap(map)
	return GetOnScreenNotificationCountForMap(map)
end

function MapSwitchClass:GetNotificationBackgroundForMap(map)
	local has_critical = HasOnScreenNotficationsOnMapOfPriority(map, { "Important", "Critical", "CriticalTerraforming", })
	return has_critical and "UI/HUDRemaster/warning_hex" or "UI/HUDRemaster/warning_hex.png"
end

function MapSwitchClass:GetNotificationTypeForMap(map)
	local has_critical = HasOnScreenNotficationsOnMapOfPriority(map, { "Important", "Critical", "CriticalTerraforming", })
	return has_critical
end

function MapSwitchClass.GetEntries()
	local surface = {
		Image = "UI/HUDRemaster/mars",
		Map = MainMap,
		RolloverText = T(573379047351, --[[XTemplate MapSwitch RolloverText]] "The main location of your colonization efforts"),
		RolloverTitle = T(823579669948, --[[XTemplate MapSwitch RolloverTitle]] "Martian Surface"),
		RolloverHint = T(204620924604, --[[XTemplate MapSwitch RolloverHint]] "<left_click> Go to Mars"),
		RolloverHintGamepad = T(327539620258, --[[XTemplate MapSwitch RolloverHintGamepad]] "<ButtonA> Go to Mars<newline><DPad> Navigate <RB> Menus <ButtonB> Close"),
		Enabled = true,
		ShowNotifications = MapSwitchClass.ShouldShowNotifications(MainMap),
		NotificationBackground = MapSwitchClass.GetNotificationBackgroundForMap(MainMap),
		NotificationCritical = MapSwitchClass.GetNotificationTypeForMap(MainMap),
		NotificationCount = MapSwitchClass.GetNotificationCountForMap(MainMap)
	}
	local underground = {
		Image = "UI/HUDRemaster/underground",
		Map = UndergroundMap,
		RolloverText = T(203464585890, --[[XTemplate MapSwitch RolloverText]] "Dark tunnels and caves hide a wealth of resources and new challenges"),
		RolloverTitle = T(123247125814, --[[XTemplate MapSwitch RolloverTitle]] "Martian Underground"),
		RolloverHint = T(101105304136, --[[XTemplate MapSwitch RolloverHint]] "<left_click> Go to the Underground"),
		RolloverHintGamepad = T(594099113571, --[[XTemplate MapSwitch RolloverHintGamepad]] "<ButtonA> Go to the Underground<newline><DPad> Navigate <RB> Menus <ButtonB> Close"),
		Enabled = true,
		ShowNotifications = MapSwitchClass:ShouldShowNotifications(UndergroundMap),
		NotificationBackground = MapSwitchClass.GetNotificationBackgroundForMap(UndergroundMap),
		NotificationCritical = MapSwitchClass.GetNotificationTypeForMap(MainMap),
		NotificationCount = MapSwitchClass.GetNotificationCountForMap(UndergroundMap)
	}
	
	local entries = {surface}
	if UIColony.underground_map_unlocked then
		table.insert(entries, underground)
	end
	
	for _,asteroid in ipairs(UIColony.asteroids) do
		local progress = false
		if not asteroid.caught then
			progress = asteroid.end_time and MulDivRound(100, GameTime() - asteroid.start_time, asteroid.end_time - asteroid.start_time) or 0
		end
		table.insert(entries, {
			asteroid = asteroid,
			Image = "UI/HUDRemaster/asteroid",
			Map = asteroid:GetMap(),
			RolloverText = asteroid.caught and
				T{13610, "<description> <if(end_time)><newline><newline><em>Captured</em></if>", description = asteroid.description}
				or
				T{262111647626, "<description> <if(end_time)><newline><newline><em>Remaining time: <remaining></em></if>", description = asteroid.description, remaining = GetFormattedExpirationString(GameTime(), asteroid.end_time > GameTime() and asteroid.end_time or GameTime()),  end_time = asteroid.end_time, captured = asteroid.captured},
			RolloverTitle = asteroid.title,
			RolloverHint = T{13608, "<em><left_click></em> Go to <title>", title = asteroid.title},
			RolloverHintGamepad = T{13609, "<em><ButtonA></em> Go to <title><newline><DPad> Navigate <RB> Menus <ButtonB> Close", title = asteroid.title},
			Enabled = asteroid.available,
			Progress = progress,
			ShowNotifications = asteroid.available and MapSwitchClass.ShouldShowNotifications(asteroid.map),
			NotificationBackground = MapSwitchClass.GetNotificationBackgroundForMap(asteroid.map),
			NotificationCritical = MapSwitchClass.GetNotificationTypeForMap(MainMap),
			NotificationCount = MapSwitchClass.GetNotificationCountForMap(asteroid.map)
		})
	end
	return entries
end

function MapSwitchClass.GetOtherEnabledEntries()
	local count = 0
	if UIColony.underground_map_unlocked then
		count = count + 1
	end	
	for _,asteroid in ipairs(UIColony.asteroids) do
		if asteroid.available then
			count = count + 15
		end
	end
	return count
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	if map and map.mapdata.Environment == "Underground" then
		local map_switch = GetDialog("MapSwitch")
		if map_switch and not map_switch.seen_underground then
			local elevators = UICity.labels.Elevator or empty_table
			if #elevators > 0 then
				ViewAndSelectObject(elevators[1])
				map_switch.seen_underground = true
			end
		end
	end
end