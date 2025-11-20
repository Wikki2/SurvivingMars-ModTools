DefineClass.LanderRocketBuildingBase = { __parents = { "RocketBuildingBase" }, construction_rocket_class = "LanderRocket" }

DefineConstInt("Asteroids", "EvacuationTime", 48, "h")
DefineConstInt("Asteroids", "LastAllowedVisitTime", 6, "h")
--DefineConstInt("Asteroids", "EmergencyLaunchTime", 2, "h")

DefineClass.LanderRocketBase = {
	__parents = {
		"AutoMode",
		"CargoTransporter",
		"RocketBase",
	},
	
	colonists = false,
	capacity = 5,
	closed = 0,
	reserved = false,
	cargo_capacity = 10000,
	allow_export = false,
	cargo = false,
	category = "lander",
	target_spot = false,
	requested_spot = false,
	initial_landing_completed = false,
	cargo_priority = false,

	cargo_minimum = false,

	launch_valid_cmd = {
		LoadAndLaunch = true,
		WaitLaunchOrder = true,
	},	
	
	GetCargoManifest = CargoTransporter.GetCargoManifest,
	
	supply_r_flags = const.rfPostInQueue,
	additional_supply_flags = 0,
	
	demand_r_flags = const.rfDemand,
	additional_demand_flags = 0,
	desired_amount = 0,
	max_storage_per_resource = 0,
	
	pin_rollover = T(13056, "Carries supplies and vehicles from Mars."),
	
	environment_entity = {
		base = "LanderRocket",
		Asteroid = "LanderRocket_Asteroid",
	},
	
	fx_actor_base_class = "FXRocket",
	fx_actor_class = "SupplyRocket",
	rocket_palette = { "rocket_base", "rocket_accent", "outside_dark", "rocket_accent" },

	asteroids_visited_this_trip = false,
	
	transporting_drones = false,
	rovers = false,
	crew = false,
	
	auto_mode_preference = true,
}

function LanderRocketBase:GetWorkNotPermittedReason()
	return RequiresMaintenance.GetWorkNotPermittedReason(self)
end

function LanderRocketBase:GameInit()
	self.fx_actor_class = "SupplyRocket"
	self:SetCargoPriority("WasteRock", CargoPriority.disapprove)
end

function LanderRocketBase:Done(done_map)
	if done_map then return end
	DoneObjects(self.rovers, true)
	DoneObjects(self.crew, true)
	DoneObjects(self.transporting_drones, true)
end

function LanderRocketBase:GetSkins()
	return empty_table, empty_table
end

function LanderRocketBase:GetRocketType()
	return RocketTypeNames.Lander
end

local function LoadLanderRocket(rocket, quick_load)
	local cargo = NormalizeCargo(rocket.cargo)
	local manifest = CreateManifest(cargo)
	local rovers, drones, crew, prefabs = rocket:Load(manifest, quick_load)
	
	-- AG_TODO: Should we remove the old rovers & crew instead?
	-- Remove them from the manifest so we don't load them?
	rocket.transporting_drones = rocket.transporting_drones or {}
	table.iappend_unique(rocket.transporting_drones, drones)
	
	rocket.rovers = rocket.rovers or {}
	table.iappend_unique(rocket.rovers, rovers)
	
	rocket.crew = rocket.crew or {}
	table.iappend_unique(rocket.crew, crew)
end

function LanderRocketBase:LastSecondLaunch()
	self.target_spot = HomeColonySpot()
	LoadLanderRocket(self, true)
	self:SetCommand("Countdown", self:GetDestinationSpot())
	self:TogglePin(true)
	self:TogglePin(true, self:GetDestinationSpot().map)
end

local function LoadingLaunchIssue(rocket, host)
	CreateRealTimeThread(function(rocket)
		local res = WaitPopupNotification("LaunchIssue_DepartNow", {
				choice1 = T(717, "Launch anyway"), 
				choice2 = T(8014, "Abort the launch sequence."),
			}, false, host)
			
		if res == 1 then
			rocket:SetCommand("DepartNow")
		end
	end, rocket)
end

function LanderRocketBase:GetLaunchIssuePopups()
	local popups = RocketBase:GetLaunchIssuePopups(self)
	popups["loading"] = function(rocket, host) LoadingLaunchIssue(rocket, host) end
	return popups
end

function LanderRocketBase:DepartNow()
	LoadLanderRocket(self, true)
	local target_spot = self:GetTargetSpot()
	self:SetCommand("Countdown", target_spot)
	Msg("RocketManualLaunch", self)
end

function LanderRocketBase:LoadAndLaunch()
	LoadLanderRocket(self)
	
	if not self.target_spot then
		self:SetCommand("WaitLaunchOrder")
		return
	end
	if self.command ~= "Countdown" and self.command ~= "TakeOff" then
		self:SetCommand("Countdown", self.target_spot)
	end
end

function LanderRocketBase:WaitLaunchOrder()
	if self.target_spot then
		return self:LoadAndLaunch()
	end
	return RocketBase.WaitLaunchOrder(self)
end

function LanderRocketBase:UIStatusDeparting(template)
	self.pin_blink = false
	self.pin_rollover = T(13057, "<image UI/Icons/pin_rocket_outgoing.tga 1500>Travelling to <Destination>.<newline>Flight progress: <em><ArrivalTimePercent></em>%.")
	self.pin_summary1 = T(708, "<ArrivalTimePercent>%")
	self.pin_rollover_hint = ""
	self.pin_rollover_hint_xbox = ""
	self.pin_status_img = "UI/Icons/pin_rocket_outgoing.tga"
	self.is_demolishable_state = false
	self.can_change_skin = false
end

function LanderRocketBase:RemovePassengers()
	local count = #self.crew
	for _,colonist in ipairs(self.crew) do
		table.remove_entry(self.units, colonist)
		colonist:delete()
	end
	self.crew = {}
	for _,specialization in ipairs(GetSortedColonistSpecializationTable()) do
		if self.cargo[specialization] then
			self.cargo[specialization].amount = 0
			self.cargo[specialization].requested = 0
		end
	end
	return count
end

function LanderRocketBase:WaitInOrbit(arrive_time)
	RocketBase.WaitInOrbit(self, self.crew and #self.crew > 0 and (arrive_time or GameTime()) or false)
end

function LanderRocketBase:CanTransportCargoType(cargo_type)
	if cargo_type == CargoType.Colonist then
		return UIColony:IsTechResearched("AdvancedMicroGMiningOperations")
	end
	
	return CargoTransporter.CanTransportCargoType(self, cargo_type)
end

function LanderRocketBase:GetLaunchIssue(skip_flight_ban)
	local issue = RocketBase.GetLaunchIssue(self, skip_flight_ban) or CargoTransporter.GetLaunchIssue(self, skip_flight_ban)
	if issue then
		return issue
	elseif not self.target_spot then
		return "no_target"
	end
	if self.city ~= MainCity and not self:IsEvacuating() and self:HasCargoSpaceLeft() then
		return "waiting_cargo"
	end
end

function LanderRocketBase:Takeoff(destination)
	RocketBase.Takeoff(self, destination)
end

function LanderRocketBase:UnitDropCargoOnLoad()
	return true
end

function LanderRocketBase:Load(manifest, quick_load)
	while not quick_load do
		local issue = self:GetLaunchIssue("skip flight ban")
		if not issue then break end
		Sleep(1000)
	end
	
	if quick_load then
		self.boarding = false
		self:ClearDepartures()
	else
		self:PushDestructor(function(self)
			while self.boarding and #self.boarding > 0 do
				Sleep(1000)
			end
			
			self:ClearDepartures()
		end, self)
	end
	
	local cargo = NormalizeCargo(self.cargo)
	local manifest = CreateManifest(cargo)	
	local rovers, drones, crew, prefabs = CargoTransporter.Load(self, manifest, quick_load)
	return rovers, drones, crew, prefabs
end

function LanderRocketBase:CreateResourceRequests()
	UniversalStorageDepotBase.CreateResourceRequests(self)
	
	local unit_count = self:GetRequestUnitCount(self:GetLaunchFuel())
	self.refuel_request = self:AddDemandRequest("Fuel", self:GetLaunchFuel(), const.rfRestrictorRocket, unit_count)
	
	self.drones_entering = {}
	self.drones_exiting = {}
end

function LanderRocketBase:DroneLoadResource(drone, request, resource, amount)
	if table.has_value(self.supply, request) then
		local stockpiled = self.stockpiled_amount[resource] or 0
		local unscaled_amount = DivRound(stockpiled - amount, const.ResourceScale)
		self:SetCargoAmount(resource, unscaled_amount)
	end

	if table.has_value(self.supply, request) then
		-- If we don't offset the demand we'll want it replaced
		self.demand[resource]:AddAmount(-amount)
	end
	
	RocketBase.DroneLoadResource(self, drone, request, resource, amount)
end

function LanderRocketBase:RoverLoadResource(amount, resource, request)
	local unscaled_amount = amount / const.ResourceScale
	self:AddCargoAmount(resource, unscaled_amount)
	RocketBase.RoverLoadResource(self, amount, resource, request)
end

function LanderRocketBase:DroneUnloadResource(drone, request, resource, amount)
	if table.has_value(self.demand, request) then
		local stockpiled = self.stockpiled_amount[resource] or 0
		local unscaled_amount = DivRound(stockpiled + amount, const.ResourceScale)
		self:SetCargoAmount(resource, unscaled_amount)
	end
		
	if table.has_value(self.demand, request) then
		-- If we don't offset the supply it'll get loaded
		self.supply[resource]:AddAmount(-amount)
	end
	
	RocketBase.DroneUnloadResource(self, drone, request, resource, amount)
end

local function NormalizePassengerManifest(manifest)
	local new_manifest = {}
	
	for _,specialization in ipairs(GetSortedColonistSpecializationTable()) do
		new_manifest[specialization] = manifest[specialization] or 0
	end
	
	return new_manifest
end

function LanderRocketBase:IsUnloadingCargo()
	return self:GetCargoLoadingStatus() == "unloading"
end

function LanderRocketBase:GetUIRocketStatus()
	if self.command == "FlyToMars" or self.command == "FlyToEarth" then
		return T(709, "In transit")
	end
	if self.command == "LandOnMars" then
		return T(7897, "<green>Landing</green>")
	end
	if self.command == "Unload" or (self.command == "LoadAndLaunch" and self:GetCargoLoadingStatus() == "unloading") then
		return T(7898, "<green>Unloading cargo</green>")
	end
	local items = {}
	
	local destination = self:GetDestination() or T(13058, "none")
	items[#items + 1] = T{13059, "Destination<right><where>", where = destination}

	if self:GetLaunchFuel()~=0 then
		items[#items +1] = T{285, "Refueling<right><current>/<fuel(launch_fuel)>", current = self:GetRefuelProgress() / const.ResourceScale}
	end
	items[#items+1] = T{13697, "Requested cargo<right><current>/<capacity> kg", current = self:CalculatePayloadWeight(), capacity = self.cargo_capacity}
	
	if self.command == "Refuel" then
		items[#items+1] = T(7901, "<green>Waiting to refuel</green>")
	elseif self.command == "LoadAndLaunch" then
		if self.unload_fuel_request and self.unload_fuel_request:GetActualAmount() > 0 then
			items[#items+1] = T(13739, "<green>Waiting for excess fuel to unload</green>")
		elseif self.refuel_request and self.refuel_request:GetActualAmount() > 0 then
			items[#items+1] = T(7901, "<green>Waiting to refuel</green>")
		else
			items[#items+1] = T(13060, "<green>Loading requested resources</green>")
		end
	elseif self.command == "WaitLaunchOrder" then
		if self.target_spot then
			items[#items+1] = T(8033, "<green>Ready for take-off</green>")
		else
			items[#items+1] = T(13061, "<green>Waiting for destination</green>")
		end
	elseif self.command == "WaitMaintenance" then
		local maintenance_request = self.maintenance_request
		local maintenance_requirements = self.maintenance_requirements
		items[#items + 1] = T{11067, "Maintenance<right><current>/<resource(maintenance_amount, maintenance_resource)>", current = (maintenance_requirements.amount - maintenance_request:GetActualAmount()) / const.ResourceScale, maintenance_amount = maintenance_requirements.amount, maintenance_resource = maintenance_requirements.resource}
	elseif self.command == "Countdown" then
		items[#items+1] = T(7900, "<green>Take-off in progress</green>")
	elseif self.command == "Takeoff" then
		items[#items+1] = T(7900, "<green>Take-off in progress</green>")
	end
	return table.concat(items, "<newline><left>")
end

function LanderRocketBase:GetUIWarning()
	if RocketBase.GetUIWarning(self) then
		return RocketBase.GetUIWarning(self)
	elseif self.command == "WaitLaunchOrder" then
		if not self.target_spot then
			return T(13850, "No destination set")
		end
	elseif self.command == "Refuel" or self.command == "LoadAndLaunch" then
		local payload_warning = self:GetPayloadWarning()
		local launch_issue = self:GetLaunchIssue()
		if payload_warning then
			return payload_warning
		elseif launch_issue then
			return RocketLaunchIssues[launch_issue] or T(13951, "Unknown launch issue")
		elseif self:GetCargoLoadingStatus() == "loading" then
			return T(13851, "Loading requested resources")
		else
			return T(13852, "Not enough fuel")
		end
	end
end

function LanderRocketBase:ShouldBePinned()
	local pinned = RocketBase.ShouldBePinned(self)
	local is_on_target_map = (not self.target_spot) or (self.target_spot.map == self:GetMap())
	if not is_on_target_map then
		pinned = false
	end	
	return pinned
end

function LanderRocketBase:UnloadCargoObjects(cargo, out)
	RocketBase.UnloadCargoObjects(self, cargo, out)
	cargo = NormalizeCargo(cargo)
	
	local prefabs = table.filter(cargo, function(k, v) return BuildingTemplates[k] end)
	for _,entry in pairs(prefabs) do
		entry.amount = 0
	end

	self:Disembark(self.crew or empty_table)
	self:WaitToFinishDisembarking(self.crew or empty_table)
end

function LanderRocketBase:Unload()
	-- When unloading cargo we'll add resources so we can clear the stockpile
	self.stockpiled_amount = {}
	self.cargo = NormalizeCargo(self.cargo)
	
	-- Discard old drones, we'll spawn new ones
	DoneObjects(self.transporting_drones or empty_table)
	self.transporting_drones = {}
	
	local specializations = GetSortedColonistSpecializationTable()
	for _,entry in pairs(self.cargo) do
		local classdef = g_Classes[entry.class]
		if (IsKindOf(classdef, "BaseRover") and self.rovers) or
			(table.find(specializations, entry.class) and self.crew) then
			entry.amount = 0
		end
		entry.requested = 0
	end
	
	RocketBase.Unload(self)
end

function LanderRocketBase:Idle()
	if not self:HasEnoughFuelToLaunch() then
		self:SetCommand("Refuel", "initialized")
	else
		self:SetCommand("WaitLaunchOrder")
	end
end

function LanderRocketBase:IsRocketLanded()
	return RocketBase.IsRocketLanded(self) or self.command == "LoadAndLaunch"
end

function LanderRocketBase:CanRequestPayload()
	return self:IsRocketLanded()
end

function LanderRocketBase:UIEditPayloadRequest()
	if self:CanRequestPayload() then
		self:OpenPayloadDialog("PayloadRequest", LanderRocketCargoRequest:new{transporter = self, cargo_template_id = "AsteroidLander"})
	end
end

function LanderRocketBase:HasDestination()
	return self.target_spot
end

function LanderRocketBase:CanCancelFlight()
	return self:IsRocketLanded() and 
		self.command ~= "Countdown" and
		self.command ~= "Takeoff" and
		self.target_spot ~= false
end

function LanderRocketBase:CancelFlight()
	self.target_spot = false
	for item_class in pairs(self.cargo_minimum) do
		self.cargo_minimum[item_class] = 0
	end
	self:SetCommand("Idle")
end

function LanderRocketBase:FlyToSpot(target)
	local flight_time = self:AdjustFlightTime(g_Consts.TravelTimeMarsAsteroid)	
	
	self.launch_time = GameTime()
	self.flight_time = flight_time

	if target:GetMap() ~= self:GetMap() then
		self:UpdateStatus("departing")
	else
		self:UpdateStatus("arriving")
	end
	
	self:OffPlanet()
	
	GetFlightSystem(self):Unmark(self)
	
	WaitMsg("RocketInstantTravel", flight_time)

	if IsKindOf(target.poi, "AsteroidPoI") and target.poi.left_away then
		--print("Target no longer valid, returning to mars")
		self:SetCommand("WaitInOrbit")
		return
	end
	
	self:PrepareLanding(target)
	self:SetCommand("WaitInOrbit")
end

function LanderRocketBase:OnTransferToMapDone(old_map)
	self:TransformToEnvironment(self:GetMap().mapdata.Environment)

	for _, rover in pairs(self.rovers) do
		rover:TransferToMap(self)
	end
	
	for _, member in pairs(self.crew) do
		member:TransferToMap(self)
	end
	
	for _, drone in pairs(self.transporting_drones) do
		drone:TransferToMap(self)
	end
end

function LanderRocketBase:TransformToEnvironment(environment)
	local environment_entity = self.environment_entity[environment] or self.environment_entity.base
	self:ChangeEntity(environment_entity)
end

function LanderRocketBase:PrepareLanding(target)
	local is_asteroid = false
	-- target should be a MapDescriptor
	local idx = table.find(UIColony.asteroids, target)
	if idx then
		is_asteroid = true
		UIColony.asteroids[idx].available = true
		ObjModified(UIColony.asteroids)
	end

	if self:IsPinned() then
		self:TogglePin(true)
	end
	
	local function RemoveRocket(map)
		if self:GetMap() ~= map then
			-- already on another map
			return
		end

		local dest = self:GetDestinationSpot()
		if dest and dest.map ~= map then
			-- launching to escape to another map already initiated
			return
		end

		-- NOTE: destroy the rocket ONLY if it DID NOT manage to escape to another map
		Msg("RocketLost", self)
		DoneObject(self)
	end

	local function TransferRocket(map)
		self:TransferToMap(map)
		if not self:IsPinned() then
			self:TogglePin(true)
		end
	end

	if target:IsLoaded() then
		TransferRocket(target.map)
	else
		target:AddDoneFunc(RemoveRocket)
		target:AddLoadFunc(TransferRocket)
	end

	local function SwitchMap()
		CreateRealTimeThread(function()
			Asteroids:LoadAsteroid(target)
		end)
	end
	
	if is_asteroid and CaptureAsteroids then
		UIColony:CaptureAsteroid(target, "CaptureAsteroids")
		local data = {rocketname = Untranslated(self.name), location = target.poi.display_name}
		AddOnScreenNotification("ArriveAsteroid", SwitchMap, data)
	end
end

function LanderRocketBase:SetMinimumRequest(request, empty_val)
	self.cargo_minimum = {}
	for _,entry in pairs(request) do
		self.cargo_minimum[entry.class] = entry.amount > 0 and entry.amount or empty_val
	end
end

function LanderRocketBase:GetAvailableForTransfer(class, amount)
	local waiting = 0--self.waiting_resources[class] or 0
	local cargo_type = GetCargoType(class)

	local dest_city
	if self.city == MainCity then
		local dest_map = self:GetCargoDestinationMap()
		dest_city = dest_map and dest_map.City
	else
		dest_city = MainCity
	end
	local destination_available = waiting + (dest_city and GetTotalCargoAvailable(dest_city, cargo_type, class) or 0)
	if self.city == MainCity and class == "Drone" then
		-- check if there are still working drones there
		if dest_city then
			local working = 0
			for _, drone in ipairs(dest_city.labels.Drone) do
				working = working + (drone:IsMalfunctioned() and 0 or 1)
			end
			if working == 0 then
				destination_available = 0
			end
		end
	end
	local destination_remaining = amount - destination_available
	local origin_available = GetTotalCargoAvailable(self.city, cargo_type, class)
	local origin_transferable = Min(destination_remaining, Max(0, origin_available))-- - origin_minimum))	
	local origin_minimum = 0
	
	if self.city ~= MainCity then
		origin_minimum = self.cargo_minimum and self.cargo_minimum[class] or 0 -- todo: should be 0 if we're getting ready to leave		
		if self:IsEvacuating() then
			origin_minimum = 0
		end
		origin_transferable = Max(0, origin_available - origin_minimum)
	else
		if self:IsEvacuating() and class ~= "Fuel" then
			origin_transferable = 0
		end
	end
	return origin_transferable, destination_remaining
end

function LanderRocketBase:IsEvacuating()
	local asteroid = self.target_spot and self.target_spot.asteroid
	if not asteroid then return false end
	
	local remaining_time = self.city.colony:GetRemainingTime(asteroid)		
	return remaining_time and remaining_time < const.Asteroids.EvacuationTime
end

function LanderRocketBase:CreateAutoCargoRequest()
	local request_remaining = true

	local request = {}
	local cargo_capacity = self.cargo_capacity
	for class, min in pairs(self.cargo_minimum) do
		local transferable, remaining = self:GetAvailableForTransfer(class, min)
		if transferable > 0 then
			local meta = GetResupplyItem(class)
			if meta ~= nil then
				local pack_weight = GetResupplyItemWeight(meta)
				local transfer_packs = Min(transferable / meta.pack, cargo_capacity / pack_weight)												
				table.insert(request, {class = class, amount = transfer_packs * meta.pack})
				cargo_capacity = cargo_capacity - transfer_packs * pack_weight
			else
				table.insert(request, {class = class, amount = transferable})
			end
		end
	end

	self:SetCargoRequest(request, empty_table)
	self:UpdateCargoRequests()
end

function LanderRocketBase:UISetCargoRequest(cargo_loader)
	if self.city == MainCity then
		local destination_request = cargo_loader:GetDestinationCargoList(true)
		self:SetMinimumRequest(destination_request, 0)
	else
		local origin_request = cargo_loader:GetOriginCargoList(true)
		self:SetMinimumRequest(origin_request, 0)
	end
	self:CreateAutoCargoRequest()
	
	if self.target_spot then
		self:SetCommand("LoadAndLaunch")
	else
		self:SetCommand("Idle")
	end
end

function LanderRocketBase:CanVisitAsteroids()
	local asteroid_num = #UIColony.asteroids
	if self.command ~= "WaitMaintenance" then
		if GetEnvironment(self) == "Asteroid" then
			return asteroid_num > 1
		end
		return asteroid_num > 0
	end
	return false
end

function LanderRocketBase:GetDestinationSpot()
	return self.target_spot or self.requested_spot
end

function LanderRocketBase:GetDestination()
	local spot = self:GetTargetSpot()
	if spot then
		return spot.display_name
	end
	return nil
end

function LanderRocketBase:GetCargoOriginMap()
	local map = self:GetMap()
	return IsKindOf(map, "MapDescriptor") and map.map or map
end

function LanderRocketBase:GetCargoDestinationMap()
	local spot = self:GetTargetSpot()
	if spot then
		local map = spot.map
		return IsKindOf(map, "MapDescriptor") and map.map or map		
	end
	return nil
end

function LanderRocketBase:GetCargoOriginDisplayName()
	return GetMapDisplayName(self:GetCargoOriginMap())
end

function LanderRocketBase:GetCargoDestinationDisplayName()
	local destination_map = self:GetCargoDestinationMap()
	return destination_map and GetMapDisplayName(destination_map)
end

LanderRocketCargoPreset = {
	{class = "Drone",				amount = 4},
	{class = "Fuel",				amount = 35},
	{class = "Concrete",			amount = 5},
	{class = "Metals",				amount = 15},
	{class = "Polymers",			amount = 15},
	{class = "MachineParts",		amount = 5},
}

function OnMsg.InitCargoRequestTemplates(templates)
	templates.AsteroidLander = {}
	for _, entry in pairs(LanderRocketCargoPreset) do
		templates.AsteroidLander[entry.class] = entry.amount
	end	
end

function LanderRocketBase:SetDefaultPayload(payload)
	-- Add default payload for lander rockets going to asteroids
	if ObjectIsInEnvironment(self, "Asteroid") then return end
	for _, entry in pairs(LanderRocketCargoPreset) do
		payload:SetItem(entry.class, entry.amount)
	end
	FixCargoToPayloadObject(payload)
end

function LanderRocketBase:GetCargoEnvironments()
	return {"Asteroid"}
end

function LanderRocketBase:GetTransportablePrefabs()
	return CargoTransporter.GetTransportablePrefabs(self, self:GetCargoEnvironments())
end

function LanderRocketBase:GetTransportableVehicles()
	return CargoTransporter.GetTransportableVehicles(self, {"RCSafari"})
end

function LanderRocketBase:HasAutoMode()
	return ObjectIsInEnvironment(self, "Asteroid")
end

function LanderRocketBase:SetAutoMode(value)
	AutoMode.SetAutoMode(self, value)
	self:UpdateCargoRequests()
	if value then
		self:CreateAutoCargoRequest()
	else
		local resources = table.filter(self.cargo, function(k, v) return GetResourceInfo(k) end)
		self:UpdateCargoResourceRequests(resources)
	end
	if self:HasAutoMode() then
		self.auto_mode_preference = value
	end
end

function LanderRocketBase:IsAutoModeEnabled()
	return not not self.target_spot
end

function LanderRocketBase:GetCargoPriority(cargo_id)
	return self.cargo_priority and self.cargo_priority[cargo_id] or CargoPriority.neutral
end

function LanderRocketBase:SetCargoPriority(cargo_id, priority)
	self.cargo_priority = self.cargo_priority or {}
	self.cargo_priority[cargo_id] = priority
end

function LanderRocketBase:CalculatePayloadWeight()
	local weight = 0
	for _,entry in pairs(self.cargo) do
		if entry.requested > 0 then
			local meta = GetResupplyItem(entry.class)
			if meta ~= nil then
				local pack_weight = GetResupplyItemWeight(meta)
				weight = weight + (pack_weight * (entry.requested / meta.pack))
			end
		end
	end
	return weight
end

function LanderRocketBase:UpdateCargoRequests()
	if self.city ~= MainCity then
		-- Update flags to make lander rocket a storage depot
		self.supply_r_flags = const.rfSupply
		self.demand_r_flags = const.rfSpecialSupplyPairing + const.rfDemand
		for _,resource in ipairs(self.resource) do
			local s_flags = const.rfSupply
			local d_flags = const.rfSpecialSupplyPairing + const.rfDemand
			if self.cargo[resource] and self.cargo[resource].amount <= self.cargo[resource].requested then
				s_flags = s_flags + const.rfStorageDepot
			else
				d_flags = d_flags + const.rfStorageDepot
			end
			self.supply[resource]:SetFlags(s_flags)
			self.demand[resource]:SetFlags(d_flags)
		end
	else
		-- Reset flags
		self.supply_r_flags = const.rfPostInQueue + const.rfSupply
		self.demand_r_flags = const.rfDemand
		for _,resource in ipairs(self.resource) do
			local storage_flag = (self.cargo and self.cargo[resource] and (self.cargo[resource].amount <= self.cargo[resource].requested)) and const.rfStorageDepot or 0
			self.supply[resource]:SetFlags(self.supply_r_flags + storage_flag)
			self.demand[resource]:SetFlags(self.demand_r_flags)
		end
	end
end

function LanderRocketBase:CalculateOptimalPayload()
	local request = LanderRocketCargoRequest:new{transporter = self, cargo_template_id = "AsteroidLander" }
	local cargo_list = request:GetPrioritizedCargoList()
	self:SetCargoRequest(cargo_list, empty_table)
end

function LanderRocketBase:CheckCargoFuel()
	local refuel_amount = self.refuel_request:GetActualAmount()
	if refuel_amount > 0 then
		if self.stockpiled_amount.Fuel and self.stockpiled_amount.Fuel > 0 then
			local cargo_amount = self.stockpiled_amount.Fuel
			local amount = Min(cargo_amount, refuel_amount)
			-- Update requests
			self.refuel_request:SetAmount(refuel_amount - amount)
			self.supply.Fuel:SetAmount(cargo_amount - amount)
			self.stockpiled_amount.Fuel = cargo_amount - amount
			-- Update cargo
			self.cargo.Fuel.amount = (cargo_amount - amount) / const.ResourceScale
			if self:HasEnoughFuelToLaunch() then
				Msg("RocketRefueled", self)
			end
		end
	end
end

function LanderRocketBase:UpdateCargoResourceRequests(resources)
	if self:IsAutoModeEnabled() then
		-- On asteroids lander rockets are treated as storage depots
		self:DisconnectFromCommandCenters()
		for _,entry in pairs(resources) do
			if not self.demand[entry.class] then
				local unit_count = g_Consts.CargoRequestDroneAmount
				self.demand[entry.class] = self:AddDemandRequest(entry.class, 0, self.demand_r_flags, unit_count)
				self.supply[entry.class] = self:AddSupplyRequest(entry.class, 0, self.supply_r_flags, unit_count)
			end
			
			self.supply[entry.class]:SetAmount(entry.amount * const.ResourceScale)
			self.supply[entry.class]:SetDesiredAmount(max_int)
			self.demand[entry.class]:SetAmount((entry.requested - entry.amount) * const.ResourceScale)
		end
		self:ConnectToCommandCenters()
	else
		CargoTransporter.UpdateCargoResourceRequests(self, resources)
	end
end

function LanderRocketBase:HourlyUpdate(hour)
	if self:IsRocketLanded() then
		self:CheckCargoFuel()
		local asteroid = self.target_spot and self.target_spot.asteroid 
		local remaining_time = asteroid and self.city.colony:GetRemainingTime(asteroid)
		if remaining_time and remaining_time < const.Asteroids.LastAllowedVisitTime then
			self.target_spot = false
		end
		self:CreateAutoCargoRequest()
	end
	-- todo: notification when evacuation window starts
 end

function LanderRocketBase:GetTargetSpot()
	if self.city == MainCity then
		return self:GetDestinationSpot()
	end
	return HomeColonySpot()
end

function LanderRocketBase:IsLaunchAutomated()
	if self.city ~= MainCity then
		return true
	end
	
	local asteroid = self.target_spot and self.target_spot.asteroid 
	local remaining_time = asteroid and self.city.colony:GetRemainingTime(asteroid)
	return asteroid and (not remaining_time or remaining_time > const.Asteroids.LastAllowedVisitTime)
end

function LanderRocketBase:HasCargoSpaceLeft()
	if self.city == MainCity or self:IsEvacuating() then
		return RocketBase.HasCargoSpaceLeft(self)
	end	
	return self:CalculatePayloadWeight() < self.cargo_capacity
end

function LanderRocketBase:GetAutoLaunchDestination()
	return self:GetTargetSpot()
end

LanderRocketCargoStatusLevels = {
	Drone = AvailabilityStatus.Loaded,
	Rover = AvailabilityStatus.Loaded,
	Colonist = AvailabilityStatus.Loaded,
	Prefab = AvailabilityStatus.Loaded,
}

function LanderRocketBase:GetCargoManifest()
	local status_levels = not self:IsTransportUnderway() and LanderRocketCargoStatusLevels or empty_table
	return FormatRequestedCargoManifest(self:BuildCargoInfo(self.cargo), status_levels, true, false) or T(10887, "No Cargo")
end

function LanderRocketBase:GetCargoRolloverText()
	local show_status = not self:IsTransportUnderway()
	local status_levels = show_status and LanderRocketCargoStatusLevels or empty_table
	local formatted_cargo_request = FormatRequestedCargoManifest(self:BuildCargoInfo(self.cargo), status_levels, false, true) or T("")
	
	if show_status then
		return T(13770, "<red>Not enough</red> : more is required to depart.<newline>")
			.. T(13771, "<yellow>Limited</yellow> : there is enough for this Asteroid Lander but not for all active requests on this map.<newline>")
			.. T(13772, "<green>Ready</green> : there is enough to depart.<newline>")
			.. T(316, "<newline>")
			.. formatted_cargo_request
	else
		return formatted_cargo_request
	end
end

function LanderRocketBase:IsTransportUnderway()
	return self:IsDeparting() or table.find({"WaitInOrbit", "LandOnMars", "Unload"}, self.command)
end

function LanderRocketBase:GetCargoManifestHeader()
	local header = self:IsTransportUnderway() and T(13853, "Payload") or T(13854, "Requested Payload")
	return header
end

function LanderRocketBase:SpawnDrone()	
	local drone = self.city:CreateDrone()
	local command_center = #self.drones < self:GetMaxDrones() and self or false
	drone:SetCommandCenter(command_center)

	local spawn_pos = self:GetSpotLoc(self:GetSpotBeginIndex(self.drone_spawn_spot))
	drone:SetPos(spawn_pos)
	CreateGameTimeThread(Drone.SetCommand, drone, "Embark")
	
	return drone
end

function LanderRocketBase:OnLanded()
	RocketBase.OnLanded(self)

	self:CreateAutoCargoRequest()

	local has_landed_on_asteroid = ObjectIsInEnvironment(self, "Asteroid")
	if has_landed_on_asteroid then
		Msg("AsteroidRocketLanded", self)
		ShowPopupNotification("FirstAsteroid_Landed")
		if HintsEnabled then
			HintTrigger("HintMiningAsteroids")
		end
		
		self:SetAutoMode(self.auto_mode_preference)
		self.asteroids_visited_this_trip = self.asteroids_visited_this_trip or {}		
		table.insert(self.asteroids_visited_this_trip, self:GetMap())
		
		for _, drone in ipairs(self.city.labels.Drone) do
			if not drone.command_center and not drone:IsMalfunctioned() then
				drone:SetCommandCenter(self)
			end
		end
	else
		if #self.asteroids_visited_this_trip > 0 then
			Msg("AsteroidRocketSafeReturn", self)
			ShowPopupNotification("FirstAsteroid_SafeReturn")
			self.asteroids_visited_this_trip = {}
		end
			
		if HintsEnabled then
			if not self.initial_landing_completed then
				self.initial_landing_completed = true
				HintTrigger("HintLoadingLanderRockets")
			else
				HintTrigger("HintDiscoveringNewAsteroids")
			end
		end
	end
end

function RocketPayloadObject:GetAsteroidLanderPriceText()
	return T{840918019435, "<funding(cost, true)>", cost = g_Consts.AsteroidLanderPrice }
end

function BuyAsteroidLander(host)
	host:CreateThread(function()
		local price = g_Consts.AsteroidLanderPrice
		if UIColony and UIColony.funds and (UIColony.funds:GetFunding() - g_CargoCost) >= price then
			if WaitMarsQuestion(host, T(6880, "Warning"), T{6881, "Are you sure you want to buy a new Asteroid Lander for <funding(price)>?", price = price}, T(1138, "Yes"), T(1139, "No"), "UI/Messages/rocket.tga") == "ok" then
				local price = g_Consts.AsteroidLanderPrice
				UIColony.funds:ChangeFunding(-price)
				local rocket = PlaceBuildingIn("LanderRocket", MainCity:GetMap())
				MainCity:AddToLabel("LanderRocket", rocket) -- add manually to avoid reliance on running game time
				rocket:SetCommand("OnEarth")
				g_RenameRocketObj.rocket_name, g_RenameRocketObj.rocket_name_base = GenerateMachineName("LanderRocket")
				LaunchCargoRocket(host, host.context, function() host.parent.parent:Close() end, 0)
			end
		else
			CreateMarsMessageBox(T(6902, "Warning"), T{7546, "Insufficient funding! You need <funding(price)> to purchase a Asteroid Lander!", price = price}, T(1000136, "OK"), host)
		end
	end)
end

function OnMsg.RocketLost(rocket)
	if rocket:IsKindOf("LanderRocketBase") then
		local is_on_asteroid = ObjectIsInEnvironment(rocket, "Asteroid")
		if is_on_asteroid then
			ShowPopupNotification("FirstAsteroid_Loss")
		end
	end
end

function OnMsg.NewGame()
	LockBuilding("LanderRocketBuilding")
end

function SavegameFixups.LanderRocketEraseWasteRock()
	for _, city in ipairs(Cities) do
		for _, lander in ipairs(city.labels.LanderRocket) do
			if lander.cargo then
				lander.cargo.WasteRock = nil
			end
			if lander.cargo_minimum then
				lander.cargo_minimum.WasteRock = nil
			end
			table.remove_value(lander.storable_resources, "WasteRock")
			local sr, dr = lander.supply.WasteRock, lander.demand.WasteRock
			lander:DisconnectFromCommandCenters()
			if sr then
				table.remove_value(lander.task_requests, sr)
			end
			if dr then
				table.remove_value(lander.task_requests, dr)
			end
			lander.supply.WasteRock = nil 
			lander.demand.WasteRock = nil
			lander:ConnectToCommandCenters()
		end
	end
end