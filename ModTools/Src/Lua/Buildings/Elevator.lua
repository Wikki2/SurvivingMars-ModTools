DefineClass.ElevatorBase = {
	__parents = {
		"AutoMode",
		"CargoTransporter",
		"DroneControl",
		"ElectricityConsumer",
		"ElectricityTransfer",
		"Holder",
		"ResourceStockKeeping",
		"TaskRequester",
		"LifeSupportTransfer"
	},
	
	other = false,
	
	disembark_anim = "moveWalk",
	disembark_anim_walk = "moveWalk",
	keep_cargo_in_labels = true,
	
	is_tall = false,
	
	supply_r_flags = const.rfPostInQueue,
	additional_supply_flags = 0,
	
	demand_r_flags = const.rfDemand,
	additional_demand_flags = 0,
	desired_amount = 0,
	max_storage_per_resource = 0,
	cargo_capacity = 0,

	animation_thread = false,
	
	starting_drones = 0,
	building_update_time = 1000,
	auto_connect_requesters_at_start = true,
	accept_requester_connects = true,
	total_requested_drones = 0,
	service_area_min = const.CommandCenterMinRadius,
	service_area_max = const.CommandCenterDefaultRadius,

	cargo_minimum = false,
	waiting_resources = false,
	partial_resources = false,
	
	can_provide_requested = true,

	electricity_base_consumption = 0,

	charging_stations = false,
	story_bit_disabled = false,
}

function ElevatorBase:Init()
	self.charging_stations = {}
end

function ElevatorBase:InitAttaches()
	AttachedRechargeStations.Init(self)
end

function ElevatorBase:GameInit()
	self.demand = {}
	self.supply = {}

	DroneControl.GatherOrphanedDrones(self)
	
	local passage = self:MapFindNearest(self, "map", "SurfacePassageBase", "UndergroundPassageBase")
	if passage then
		self.passage = passage
		passage.elevator = self
		passage.elevator_construction = false
		passage:SetVisible(false)
		if IsKindOf(passage, "UndergroundPassageBase") then
			passage:DestroyAttaches()	-- clear all Decals
			AutoAttachObjects(passage)
			self:ChangeEntity("ElevatorSurface")
		else
			passage:ChangeEntity("ElevatorBuildIndicator_UndergroundImprint")
			self:ChangeEntity("ElevatorUnderground")
		end
		self:DestroyAttaches()
		AutoAttachObjects(self)
		self:InitAttaches()				-- recreate destroyed Recharger attaches
		if not IsKindOf(passage, "UndergroundPassageBase") then
			local cabin = self:GetAttach("ElevatorUndergroundCabin")
			-- the underground cabin should start at its high point
			local duration = cabin:GetAnimDuration("up")
			cabin:SetStateText("up")
			cabin:SetAnimPhase(1, duration - 1)
		end
		self:Link(passage.other.elevator)
	else
		print("Elevator without a passage!")
	end
	
	
	if HintsEnabled then
		HintTrigger("HintFirstElevator")
	end

	if self.electricity.grid and self.other then
		self:InitGridTransfer(self.other)
		self:InitElectricityTransfer()
		self:InitLifeSupportTransfer()

		self.other:InitGridTransfer(self)
		self.other:InitElectricityTransfer()
		self.other:InitLifeSupportTransfer()
	end
	
	self.stockpiled_amount = {}
end

function ElevatorBase:AddToCityLabels()
	ResourceStockKeeping.AddToCityLabels(self)
	Building.AddToCityLabels(self)
	GridTransfer.AddToCityLabels(self)
end

function ElevatorBase:RemoveFromCityLabels()
	ResourceStockKeeping.RemoveFromCityLabels(self)
	Building.RemoveFromCityLabels(self)
	GridTransfer.RemoveFromCityLabels(self)
end

local function CreateElevatorConstructionGroup(pos, map, params)
	local group = CreateConstructionGroup("Elevator", pos, map, 2, false, true, false, params)
	local params1 = {construction_group = group, place_stockpile = false}
	local params2 = {construction_group = group, place_stockpile = false}

	params1.linked_obj = params2
	params2.linked_obj = params1
	table.insert(group, params1)
	table.insert(group, params2)
	return group, params1, params2
end

function ElevatorBase:PlaceConstructionSite(city, class_name, pos, angle, params, no_block_pass, no_flatten)
	local map = city:GetMap()
	local group, params1, params2 = CreateElevatorConstructionGroup(pos, map, params)
	params1 = PlaceConstructionSite(city, class_name, pos, angle, params1)

	local passage = map:MapFindNearest(pos, "map", "SurfacePassageBase", "UndergroundPassageBase")
	local other_map = passage.other:GetMap()
	local other_city = other_map.City
	local other_pos = passage.other:GetPos()
	local other_angle = passage.other:GetAngle()
	params2 = PlaceConstructionSite(other_city, class_name, other_pos, other_angle, params2)
	
	if IsKindOf(passage, "UndergroundPassageBase") then
		params1:ChangeEntity("ElevatorSurface")
		params2:ChangeEntity("ElevatorUnderground")
	else
		params1:ChangeEntity("ElevatorUnderground")
		params2:ChangeEntity("ElevatorSurface")
	end
	
	return params1
end

function ElevatorBase:Destroy()
	Building.Destroy(self)
	Building.Destroy(self.other)
end

function ElevatorBase:OnDestroyed()
	if IsValidThread(self.animation_thread) then
		DeleteThread(self.animation_thread)
	end
	
	ElectricityConsumer.OnDestroyed(self)
	ElectricityTransfer.OnDestroyed(self)
	LifeSupportTransfer.OnDestroyed(self)
end

function ElevatorBase:Done(done_map)
	if done_map then return end
	DoneObjects(self.charging_stations)

	if self.passage then
		self.passage:SetVisible(true)
		self.passage.elevator = false
		self.passage.other:SetVisible(true)
		self.passage.other.elevator = false
	end
	if IsValid(self.other) and not IsBeingDestructed(self.other) then
		DoneObject(self.other)
	end
end

function ElevatorBase:ClearDone()
	self:ClearOwnRubble()
	Building.ClearDone(self)
	Building.ClearDone(self.other)
end

function ElevatorBase:GetCargoWeightCapacity()
	return -1
end

function ElevatorBase:GetPassengerCapacity()
	return -1
end

function ElevatorBase:UpdateInstantTransferCargo(rovers, drones, crew, prefabs)
	local function FixInstantTransferAmount(cargo, class_id, amount)
		self.cargo[class_id].amount = self.cargo[class_id].amount - amount
		self.cargo[class_id].requested = self.cargo[class_id].requested - amount
	end
	
	for _,rover in pairs(rovers) do
		FixInstantTransferAmount(self.cargo, rover.class, 1)
	end
	
	if #drones > 0 then
		FixInstantTransferAmount(self.cargo, "Drone", #drones)
	end
	
	for _,member in pairs(crew) do
		if member.traits.Tourist then
			FixInstantTransferAmount(self.cargo, "Tourist", 1)
		else
			FixInstantTransferAmount(self.cargo, member.specialist, 1)
		end
	end
	
	for _,prefab in pairs(prefabs) do
		FixInstantTransferAmount(self.cargo, prefab.class, prefab.amount)
	end
end

function ElevatorBase:TransportUnits()
	if self.working and self.other then
		CreateGameTimeThread(function(self, CreateManifest)
			Sleep(1) -- A sleep for when the game is paused to prevent confusion of cargo being removed, but being added on the other side.
			local manifest = CreateManifest(self.cargo)
			local transfer_available = true
			local rovers, drones, crew, prefabs = self:Load(manifest, false, transfer_available)
			self:UpdateInstantTransferCargo(rovers, drones, crew, prefabs)
			Sleep(1) -- Give commands set in load a chance to process

			self.other:Arrive(rovers, drones, crew, prefabs)
		end, self, CreateManifest)
	end
end

function ElevatorBase:Arrive(rovers, drones, crew, prefabs)
	for _,entry in pairs(prefabs) do
		self.city:AddPrefabs(entry.class, entry.amount, false)
	end
	
	local rover_disembark_func = function(rover)
		Sleep(3500) -- Give rover time to fully disembark
		local exit_pos = self:GetExitPosition(rover)
		rover:SetCommand("Goto", exit_pos)
	end
	
	local disembark_time = self:Disembark(rovers, 0, rover_disembark_func)
	disembark_time = self:Disembark(drones, disembark_time)
	disembark_time = self:Disembark(crew, disembark_time, function(colonist)
		if not colonist.dome then
			colonist:SetCommand("Abandoned", "same map")
		end
	end)
end

local function GetElevatorMaxTransferable(self, cargo_type, class)
	local minimum = (self:IsAutoModeEnabled() and self.cargo_minimum) and self.cargo_minimum[class] or 0
	local available = GetTotalCargoAvailable(self.city, cargo_type, class)
	return available - minimum
end

local function ClampCargoAmount(min, max)
	return Max(0, Min(min, max))
end

function ElevatorBase:GatherAvailableColonists(amount, label, quick_load, transfer_available)
	local transferable = GetElevatorMaxTransferable(self, CargoType.Colonist, label)
	amount = ClampCargoAmount(transferable, amount)
	return CargoTransporter.GatherAvailableColonists(self, amount, label, quick_load, transfer_available)
end

function ElevatorBase:GatherAvailableDrones(amount, quick_load)
	local transferable = GetElevatorMaxTransferable(self, CargoType.Drone, "Drone")
	amount = ClampCargoAmount(transferable, amount)
	return CargoTransporter.GatherAvailableDrones(self, amount, quick_load)
end

function ElevatorBase:GatherAvailableRovers(class, amount, quick_load, transfer_available)
	local transferable = GetElevatorMaxTransferable(self, CargoType.Rover, class)
	amount = ClampCargoAmount(transferable, amount)
	return CargoTransporter.GatherAvailableRovers(self, class, amount, quick_load, transfer_available)
end

function ElevatorBase:GetAvailableForTransfer(class, amount)
	local waiting = self.waiting_resources[class] or 0
	local cargo_type = GetCargoType(class)
	local destination_available = waiting + GetTotalCargoAvailable(self.other.city, cargo_type, class)
	local destination_remaining = amount - destination_available

	local origin_minimum = self.cargo_minimum and self.cargo_minimum[class] or 0
	local origin_available = GetTotalCargoAvailable(self.city, cargo_type, class)
	local origin_transferable = Min(destination_remaining, Max(0, origin_available - origin_minimum))

	return origin_transferable, destination_remaining
end

function ElevatorBase:CreateAutoCargoRequest(request_remaining)
	request_remaining = request_remaining or false

	local request = {}
	local other_minimum = self.other and self.other.cargo_minimum or {}
	local can_provide_requested = true
	for class, min in pairs(other_minimum) do
		local transferable, remaining = self:GetAvailableForTransfer(class, min)
		if remaining > transferable then
			can_provide_requested = false
		end
		local amount = request_remaining and remaining or transferable
		if amount > 0 then
			table.insert(request, {class = class, amount = amount})
		end
	end

	self.can_provide_requested = can_provide_requested
	self:SetCargoRequest(request, empty_table)
end

function ElevatorBase:UpdateCargoLoadRequest()
	if self:IsAutoModeEnabled() then
		self:CreateAutoCargoRequest(true)
	end

	self:UpdateCargoRequest()
end

function ElevatorBase:TransportResource(resource, amount)
	if self.working then
		self:DeliverResource(resource, amount)
	else
		self.waiting_resources = self.waiting_resources or {}
		local stored = self.waiting_resources[resource] or 0
		self.waiting_resources[resource] = stored + amount
	end
end

function ElevatorBase:DeliverWaitingResources()
	for resource, amount in pairs(self.waiting_resources) do
		self:DeliverResource(resource, amount)
	end
	self.waiting_resources = {}
end

function ElevatorBase:DeliverResource(resource, amount)
	-- add to other supply
	if not self.other.cargo[resource] then
		self.other.cargo[resource] = { 
			class = resource,
			requested = 0,
			amount = 0,
		}
	end
	
	self.other:AddCargoAmount(resource, amount)
	self.other:AddResource(amount * const.ResourceScale, resource)
	
	local cargo_item = self.cargo[resource]
	cargo_item.amount = cargo_item.amount - amount
	cargo_item.requested = cargo_item.requested - amount

	-- DeliverResource is repeatedly called per resource transported, either from DeliverRequestedInsideResources or DeliverWaitingResources.
	-- We make sure to only run UpdateCargoResourceRequests logic once, not once per resource, as it is pretty heavy.
	Notify(self.other, "UpdateOwnResourceRequests")
end

function ElevatorBase:UpdateOwnResourceRequests()
	local resources = table.filter(self.cargo, function(k, v) return GetResourceInfo(k) end)	
	self:UpdateCargoResourceRequests(resources)	
end

function ElevatorBase:GetCargoResourceRequestMax(resource)
	return GetElevatorMaxTransferable(self, CargoType.Resource, resource)
end

function ElevatorBase:UpdateCargoResourceRequests(resources)
	self:DisconnectFromCommandCenters()

	for _,entry in pairs(resources) do
		local resource = entry.class
		local remaining = self.working and (entry.requested - entry.amount) or 0
		if remaining > 0 then
			remaining = ClampCargoAmount(remaining, self:GetCargoResourceRequestMax(resource))
		end

		local demand_request = self:GetCargoDemandRequest(resource)
		local supply_request = self:GetCargoSupplyRequest(resource)
		
		if remaining > 0 then
			local amount = remaining * const.ResourceScale
			if demand_request then
				demand_request:SetAmount(amount)
			else
				local unit_count = g_Consts.CargoRequestDroneAmount
				self:AddCargoDemandRequest(resource, amount, self.demand_r_flags, unit_count)
			end
		elseif demand_request then
			self:RemoveCargoDemandRequest(resource)
		end

		if remaining < 0 then
			local amount = -remaining * const.ResourceScale
			if supply_request then
				supply_request:SetAmount(amount)
			else
				local unit_count = g_Consts.CargoRequestDroneAmount
				self:AddCargoSupplyRequest(resource, amount, self.supply_r_flags, unit_count)
			end
		elseif supply_request then
			self:RemoveCargoSupplyRequest(resource)
		end	
	end
	self:ConnectToCommandCenters()
end

function ElevatorBase:BalanceCargoRequests()
	local other_adjusted = false
	if self.other then
		for cargo_id, cargo_item in pairs(self.cargo) do
			local other_cargo_item = self.other.cargo[cargo_id]
			if cargo_item.requested > 0 and other_cargo_item and other_cargo_item.requested then
				local balance = cargo_item.requested - other_cargo_item.requested
				other_cargo_item.requested = Max(0, -balance)
				cargo_item.requested = Max(0, balance)
				other_adjusted = true
			end
		end
	end
	return other_adjusted
end

function ElevatorBase:UpdateCargoRequest()
	local other_adjusted = false
	if not self:IsAutoModeEnabled() then
		-- Balance normal requests (this also prevents circling of resources back and forth)
		other_adjusted = self:BalanceCargoRequests()
	end

	if next(self.cargo) then
		local resources = table.filter(self.cargo, function(k, v) return GetResourceInfo(k) end)
		if self:ShouldDeliverInsideResources() then self:DeliverRequestedInsideResources(resources) end
		self:UpdateCargoResourceRequests(resources)
	end

	if other_adjusted and next(self.other.cargo) then
		local other_resources = table.filter(self.other.cargo, function(k, v) return GetResourceInfo(k) end)
		if self.other:ShouldDeliverInsideResources() then self.other:DeliverRequestedInsideResources(other_resources) end
		self.other:UpdateCargoResourceRequests(other_resources)
	end

	self:TransportUnits()
end

function ElevatorBase:ShouldDeliverInsideResources()
	local should_deliver = true
	if self:IsAutoModeEnabled() then should_deliver = self.can_provide_requested end
	return should_deliver
end

function ElevatorBase:DeliverRequestedInsideResources(resources)
	for resource, entry in pairs(resources) do
		local amount = Min(entry.requested, entry.amount)
		self:AddResource(-amount * const.ResourceScale, resource)
		self:TransportResource(resource, amount)
	end
end

function ElevatorBase:SetCargoRequest(payload_object, passenger_manifest)
	self.cargo = CreateCargoListFromPayload(payload_object, passenger_manifest, self.cargo)
	self:UpdateCargoRequest()
end

function ElevatorBase:DroneLoadResource(drone, request, resource, amount)
	if self.supply[resource] == request then
		ResourceStockKeeping.RemoveResource(self, amount, resource)
		CargoTransporter.DroneLoadResource(self, drone, request, resource, amount)
	end
	Building.DroneLoadResource(self, drone, request, resource, amount)
end

function ElevatorBase:DroneUnloadResource(drone, request, resource, amount)
	if self.demand[resource] == request then
		-- remove from requester
		local unscaled_amount = amount / const.ResourceScale
		if unscaled_amount == 0 and amount ~= 0 then
			self.partial_resources = self.partial_resources or {}
			local stored = self.partial_resources[resource] or 0
			local total = stored + amount
			unscaled_amount = total / const.ResourceScale
			self.partial_resources[resource] = total - (unscaled_amount * const.ResourceScale)
		end
		
		if unscaled_amount ~= 0 then
			self:AddCargoAmount(resource, unscaled_amount)
			self:TransportResource(resource, unscaled_amount)
		end
	end
	
	Building.DroneUnloadResource(self, drone, request, resource, amount)
end

function ElevatorBase:Disembark(units, start_disembark_time, disembark_func)
	start_disembark_time = start_disembark_time or 0
	if #units > 0 then
		disembark_func = disembark_func or empty_func
		
		local disembark_times = {}
		for _, _ in pairs(units) do
			local start = disembark_times[#disembark_times] or start_disembark_time
			disembark_times[#disembark_times + 1] = start + 1000 + Random(0, 500)
		end
		
		for i = 1, #units do
			local unit = units[i]
			unit:Appear(self)
			unit:SetCommand("DisembarkElevator", self, disembark_func, disembark_times[i])
		end
		
		return disembark_times[#disembark_times] or start_disembark_time
	end

	return start_disembark_time
end

function ElevatorBase:StartAnimationThread()
	local function wait_to_move(elevator, min_wait_duration)
		local function should_wait()
			local has_active_requests = self:HasActiveDemandRequests() or self.other:HasActiveDemandRequests()
			return (not self.working) or (not has_active_requests)
		end
	
		Sleep(min_wait_duration)
		while should_wait() do
			Sleep(1000)
		end
	end

	if IsValidThread(self.animation_thread) then
		DeleteThread(self.animation_thread)
	end

	self.animation_thread = CreateGameTimeThread(function()
		local cabin = self:GetAttach("ElevatorSurfaceCabin") or self:GetAttach("ElevatorUndergroundCabin")
		local other_cabin = self.other:GetAttach("ElevatorUndergroundCabin") or self.other:GetAttach("ElevatorSurfaceCabin")
			
		local wait_duration = 10 * 1000
		while true do
			wait_to_move(self, wait_duration)
			
			cabin:SetStateText("up")
			PlayFX("Moving", "start", self)
			PlayFX("Moving", "start", self.other)
			Sleep(cabin:TimeToAnimEnd())

			other_cabin:SetStateText("up", const.eReverse + const.eKeepPhase, 0)
			Sleep(other_cabin:TimeToAnimEnd())
			PlayFX("Moving", "end", self)
			PlayFX("Moving", "end", self.other)
			
			wait_to_move(self.other, wait_duration)
			
			other_cabin:SetStateText("up")
			PlayFX("Moving", "start", self)
			PlayFX("Moving", "start", self.other)
			Sleep(other_cabin:TimeToAnimEnd())
			
			cabin:SetStateText("up", const.eReverse + const.eKeepPhase, 0)
			Sleep(cabin:TimeToAnimEnd())
			PlayFX("Moving", "end", self)
			PlayFX("Moving", "end", self.other)
		end
	end)
end

function ElevatorBase:Link(other)
	self.other = other

	if other and other.other ~= self then
		self.other.maintenance_threshold_current = self.maintenance_threshold_current
		self.other:Link(self)
		
		local animating_elevator = IsKindOf(self.passage, "UndergroundPassageBase") and self or self.other
		animating_elevator:StartAnimationThread()
	end
end

function ElevatorBase:ShouldShowNoElectricitySign()
	return ElectricityConsumer.ShouldShowNoElectricitySign(self) or self.other and ElectricityConsumer.ShouldShowNoElectricitySign(self.other)
end

function ElevatorBase:ShouldShowNotConnectedToPowerGridSign()
	local my_electricity = self.electricity
	local their_electricity = self.other and self.other.electricity
	local has_electricity_producer = my_electricity and #my_electricity.grid.producers > 0 or their_electricity and #their_electricity.grid.producers > 0
	return not has_electricity_producer and self.electricity_base_consumption > 0
end

function ElevatorBase:ShouldShowNotConnectedToGridSign()
	return false
end

function ElevatorBase:IsFreezing()
	return false
end

function ElevatorBase:HasPower()
	return self:HasPowerThisSide() or self.other and self.other:HasPowerThisSide()
end

function ElevatorBase:HasPowerThisSide()
	local electricity = self.electricity
	return electricity and electricity.consumption >= self.electricity_base_consumption and electricity.consumption <= electricity.current_consumption
end

function ElevatorBase:DroneCanApproach(drone, r)
	if not IsValid(self) then return false end
	if IsKindOf(drone, "Drone") and IsKindOf(self, "ConstructionSite") or self:NeedsMaintenance() then
		return drone:CanReachBuildingSpot(self, drone.work_spot_task)
	else
		return true
	end
end

function ElevatorBase:DroneApproach(drone, r)
	drone:ExitHolder(self)
	if not IsValid(self) then return end
	if IsKindOf(drone, "Drone") and IsKindOf(self, "ConstructionSite") or self:NeedsMaintenance() then
		return drone:GotoBuildingSpot(self, drone.work_spot_task)
	else
		return drone:EnterBuilding(self)
	end
end

function ElevatorBase:ColonistCanInteract(col)
	if self.working and UIColony:IsTechResearched("UndergroundDomes") then
		if not col:CanReachBuilding(self) then
			return false, T(4308, "<red>Out of reach</red>")
		end
		return true, T{13071, "<UnitMoveControl('actionMoveInteract',interaction_mode)> Use Elevator", col}
	end
end

function ElevatorBase:ColonistInteract(col)
	if UIColony:IsTechResearched("UndergroundDomes") then
		col:SetCommand("UseElevator", self)
	end
end

function ElevatorBase:CanTransportCargoType(cargo_type)
	if cargo_type == CargoType.Colonist then
		return UIColony:IsTechResearched("UndergroundDomes")
	end
	
	return CargoTransporter.CanTransportCargoType(self, cargo_type)
end

function ElevatorBase:UseElevator(unit)
	if not IsValid(self) or not IsValid(self.other) or not self.working then
		return false
	end

	unit:PushDestructor(function(unit)
		if IsKindOf(unit, "Demolishable") and unit.demolishing then unit:ToggleDemolish() end
		unit.can_demolish = false
		if not IsValid(self) then return end
		local entrance = self:GetEntrance(self, "entrance")
		self:LeadIn(unit, entrance)
		unit:OnEnterElevator(self)

		if IsValid(self.other) and self.working then
			unit:TransferToMap(self.other)
			local cargo_type = GetObjectCargoType(unit)
			local cargo_ids = GetObjectCargoIDs(unit)
			self.other:UpdateCargoRequestToMinimumFor(cargo_type, cargo_ids)
			Sleep(5000)
			unit:Disembark(self.other, "entrance")
		else
			unit:Disembark(self, "entrance")
		end
		unit.can_demolish = true
	end)

	unit:PopAndCallDestructor()
end

function ElevatorBase:LeadOut(unit, entrance)
	Holder.LeadOut(self, unit, entrance)
end

function ElevatorBase:LeadIn(unit, entrance)
	Holder.LeadIn(self, unit, entrance)
end

function ElevatorBase:SetPriority(priority)
	ElectricityConsumer.SetPriority(self, priority)
	ElectricityConsumer.SetPriority(self.other, priority)
end

function ElevatorBase:OnSetDemolishing(...)
	if self.other and self.other.demolishing ~= self.demolishing then
		self.other:ToggleDemolish()
	end
	return Building.OnSetDemolishing(self, ...)
end

function ElevatorBase:Rebuild()
	local group, params1, params2 = CreateElevatorConstructionGroup(self:GetPos(), self:GetMap())
	
	self:ClearOwnRubble()

	Building.Rebuild(self.other, params2)
	return Building.Rebuild(self, params1)
end

function ElevatorBase:RebuildCancel(dont_propagate)
	if not dont_propagate and self.other then
		self.other:RebuildCancel(true)
	end
	
	Building.RebuildCancel(self)
end

function ElevatorBase:UpdateAttachedSigns()
	ElectricityConsumer.UpdateAttachedSigns(self)
	if self.other then
		ElectricityConsumer.UpdateAttachedSigns(self.other)
	end
end

function ElevatorBase:SetWorking(working)
	Building.SetWorking(self, working)
	if self.other then
		Building.SetWorking(self.other, working)
	end
end

function ElevatorBase:SetUIWorking(working)
	Building.SetUIWorking(self, working)
	Building.SetUIWorking(self.other, working)
end

function ElevatorBase:OnSetWorking(working)
	if working then
		self:GatherOrphanedDrones()
		self:SetWaitingDronesIdle()
	end
	
	self:UpdateCargoLoadRequest()

	self:DeliverWaitingResources()
	
	ElectricityConsumer.OnSetWorking(self, working)

	for i = 1, #self.connected_task_requesters do
		local bld = self.connected_task_requesters[i]
		if bld:HasMember("OnCommandCenterWorkingChanged") then
			bld:OnCommandCenterWorkingChanged(self)
		end
	end

	AttachedRechargeStations.SetWorking(self.charging_stations, working)
end

function ElevatorBase:DestroyedClear(broadcast)
	Building.DestroyedClear(self, broadcast)
	Building.DestroyedClear(self.other, broadcast)
end

function ElevatorBase:CancelDestroyedClear(broadcast)
	Building.CancelDestroyedClear(self, broadcast)
	Building.CancelDestroyedClear(self.other, broadcast)
end

function ElevatorBase:Repair()
	self:ClearOwnRubble()
	RequiresMaintenance.Repair(self)
	RequiresMaintenance.Repair(self.other)
end

function ElevatorBase:SetMalfunction()
	RequiresMaintenance.SetMalfunction(self)
	RequiresMaintenance.SetMalfunction(self.other)
end

function ElevatorBase:SetNeedsMaintenanceState()
	RequiresMaintenance.SetNeedsMaintenanceState(self)
	RequiresMaintenance.SetNeedsMaintenanceState(self.other)
end

function ElevatorBase:TryRequestMaintenance()
	RequiresMaintenance.TryRequestMaintenance(self)
	RequiresMaintenance.TryRequestMaintenance(self.other)
end

function ElevatorBase:AccumulateMaintenancePoints(new_points)
	if self.other then
		RequiresMaintenance.AccumulateMaintenancePoints(self, new_points)
		RequiresMaintenance.AccumulateMaintenancePoints(self.other, new_points)
	end
end

function ElevatorBase:IsMaintenancePrevented()
	return false
end

function ElevatorBase:IsShroudedInRubble()
	return Shroudable.IsShroudedInRubble(self) or (self.other and Shroudable.IsShroudedInRubble(self.other))
end

function ElevatorBase:GetCargoOriginMap()
	local map = self.other:GetMap()
	return IsKindOf(map, "MapDescriptor") and map.map or map
end

function ElevatorBase:GetCargoDestinationMap()
	local map = self:GetMap()
	return IsKindOf(map, "MapDescriptor") and map.map or map
end

function ElevatorBase:GetCargoOriginDisplayName()
	return GetEnvironmentDisplayName(self:GetCargoOriginMap())
end

function ElevatorBase:GetCargoDestinationDisplayName()
	return GetEnvironmentDisplayName(self:GetCargoDestinationMap())
end

function ElevatorBase:GetCargoEnvironments()
	return {"Surface", "Underground"}
end

function ElevatorBase:GetTransportablePrefabs(environments)
	local other_city = self.other and self.other.city
	return GetAccessiblePrefabs({ self.city, other_city }, self:GetCargoEnvironments())
end

function ElevatorBase:HasAutoMode()
	return true
end

function ElevatorBase:SetAutoMode(value)
	AutoMode.SetAutoMode(self, value)
	if self.other:IsAutoModeEnabled() ~= value then
		self.other:SetAutoMode(value)
	end

	self:CreateAutoCargoRequest(value)

	self:UpdateCargoLoadRequest()
	RebuildInfopanel(self)
end

function ElevatorBase:UpdateCargoRequestToMinimumFor(cargo_type, classes)
	for _, class in ipairs(classes) do
		local total = GetTotalCargoAvailable(self.city, cargo_type, class)
		local cargo_request = self.cargo[class]
		if cargo_request then
			cargo_request.requested = 0
		end

		-- Increment the minimum cargo for this instance so that it will remain on this side
		if self:IsAutoModeEnabled() and self.cargo_minimum and self.other and self.other.cargo_minimum then
			local other_is_set = self.other.cargo_minimum[class] and self.other.cargo_minimum[class] > 0
			if other_is_set and (not self.cargo_minimum[class] or total > self.cargo_minimum[class]) then
				self.cargo_minimum[class] = total
			end
		end
	end

	self.other:UpdateCargoLoadRequest()
	self:UpdateCargoLoadRequest()
end

function ElevatorBase:SetMinimumRequest(request)
	self.cargo_minimum = {}
	for _,entry in pairs(request) do
		self.cargo_minimum[entry.class] = entry.amount > 0 and entry.amount or nil
	end
end

function ElevatorBase:UISetCargoRequest(cargo_loading)
	local destination_request = cargo_loading:GetDestinationCargoList()
	local origin_request = cargo_loading:GetOriginCargoList()
		
	self:SetMinimumRequest(destination_request)
	self.other:SetMinimumRequest(origin_request)
	self.other:UpdateCargoLoadRequest()
	self:UpdateCargoLoadRequest()
end

function ElevatorBase:HasReceivingCargo()
	return self.other:HasCargoRequestsOutstanding()
end

function ElevatorBase:HasSendingCargo()
	return self:HasCargoRequestsOutstanding()
end

function ElevatorBase:BuildCargoInfo(cargo)
	return CargoTransporter.BuildCargoInfo(self, cargo, true)
end

function ElevatorBase:GetCargoItemStatus(item)
	local remaining = item.requested - item.amount
	local cargo_type = GetCargoType(item.class)
	local total_pending = GetTotalCargoPending(self.city, item.class)
	local available = GetTotalCargoAvailable(self.city, cargo_type, item.class)
	local restricted = self:IsAutoModeEnabled() and GetElevatorMaxTransferable(self, cargo_type, item.class)
	return GetAvailabilityStatus(remaining, total_pending, available, restricted)
end

ElevatorCargoStatusLevels = {
	Resource = AvailabilityStatus.Limited,
	Drone = AvailabilityStatus.Limited,
	Rover = AvailabilityStatus.Limited,
	Colonist = AvailabilityStatus.Limited,
	Prefab = AvailabilityStatus.Limited,
}

function ElevatorBase:GetCargoManifest()
	local cargo_info = self:BuildCargoInfo(self.cargo)
	return FormatRequestedCargoManifest(cargo_info, ElevatorCargoStatusLevels, true, false, true, true) or T(10887, "No Cargo")
end

function ElevatorBase:GetReceivingCargoManifest()
	local cargo_info = GetRemainingResources(self.other.cargo)
	return FormatInlineCargoManifest(cargo_info)
end

function ElevatorBase:GetCargoManifestHeader()
	local header = T{13835, "Sending to <location>", location = self:GetCargoOriginDisplayName()}
	return header
end

function ElevatorBase:GetReceivingCargoManifestHeader()
	local header = T{13928, "Requested from <location>", location = self:GetCargoOriginDisplayName()}
	return header
end

function ElevatorBase:GetCargoRolloverText()
	local formatted_cargo_request = FormatRequestedCargoManifest(self:BuildCargoInfo(self.cargo), ElevatorCargoStatusLevels, false, true, true) or T("")
	return T(13837, "Resources delivered at the Elevator are instantly transported to the other side.<newline>")
		.. T(316, "<newline>")
		.. T{13937, "<red>Below minimum</red> : The minimum for the <location> is higher than the requested amount. Not everything will be transported.<newline>", location = self:GetCargoDestinationDisplayName()}
		.. T(13936, "<red>Not enough</red> : More is required to fulfil the request.<newline>")
		.. T{13938, "<yellow>Limited</yellow> : There is enough for this Elevator but not for all active requests on the <location>.<newline>", location = self:GetCargoDestinationDisplayName()}
		.. T(316, "<newline>")
		.. formatted_cargo_request
end

function ElevatorBase:GetReceivingCargoRolloverText()
	local formatted_cargo_request = FormatRequestedCargoManifest(self.other:BuildCargoInfo(self.other.cargo), ElevatorCargoStatusLevels, false, false, true) or T("")
	return T(13929, "Resources delivered at the other side of Elevator and anything available are instantly transported to this side.<newline>")
		.. T(316, "<newline>")
		.. T{13937, "<red>Below minimum</red> : The minimum for the <location> is higher than the requested amount. Not everything will be transported.<newline>", location = self:GetCargoOriginDisplayName()}
		.. T(13936, "<red>Not enough</red> : More is required to fulfil the request.<newline>")
		.. T{13938, "<yellow>Limited</yellow> : There is enough for this Elevator but not for all active requests on the <location>.<newline>", location = self:GetCargoOriginDisplayName()}
		.. T(316, "<newline>")
		.. formatted_cargo_request
end

function ElevatorBase:GetUIWarning()
	local warning, reason = Building.GetUIWarning(self)
	if warning and reason and reason == "NotConnectedToAirConsumer" then return false end
	if warning then 
		return warning, reason
	end
	
	if not self.can_provide_requested then
		return T(13796, "Cannot provide the minimum requested amount")
	end
end

function ElevatorBase:UIEditPayloadRequest()
	if self:CanRequestPayload() then
		self:OpenPayloadDialog("PayloadRequest", ElevatorCargoRequest:new{transporter = self})
	end
end

function ElevatorBase:GetUIConsumptionTexts(short)
	local power_not_enough = short and T{9690, "<red><power(electricity_consumption)></red>", electricity_consumption = self.electricity_base_consumption}
		or T{335, "Insufficient Power<right><red><power(electricity_consumption)></red>", electricity_consumption = self.electricity_base_consumption}
	local power_required = short and T{9691, "<power(electricity_consumption)>", electricity_consumption = self.electricity_base_consumption}
		or T{336, "Required Power<right><power(electricity_consumption)>", electricity_consumption = self.electricity_base_consumption}
	local power = short and T{9689, "<green><power(electricity_consumption)></green>", electricity_consumption = self.electricity_base_consumption}
		or T{334, "Power<right><green><power(electricity_consumption)></green>", electricity_consumption = self.electricity_base_consumption}

	local res = Building.GetUIConsumptionTexts(self, short)

	local intentionally_not_consuming = self:IsSupplyGridDemandStoppedByGame()
	local permitted = self:IsWorkPermitted()
	local not_permitted = (not permitted or intentionally_not_consuming)
	local not_enough = self:ShouldShowNoElectricitySign() and not (intentionally_not_consuming or self.suspended)
	
	res.power = not_enough and power_not_enough
		or not_permitted and power_required
		or power
	
	return res
end

function ElevatorBase:UpdateProductionAndConsumption()
	self:UpdateElectricityTransferProduction()
	self:UpdateLifeSupportTransferProduction()
	if self.other and self.disable_electricity_consumption == 0 and not self:IsMalfunctioned() and not self.exceptional_circumstances then
		-- remove consumption of other side if one side is powered and the other not
		if self:HasPowerThisSide() and not self.other:HasPowerThisSide() then 
			self.other.electricity:SetConsumption(0)
			self.other.electricity_consumption = 0
		else
			self.other.electricity:SetConsumption(self.electricity_base_consumption)
			self.other.electricity_consumption = self.electricity_base_consumption
		end
		RebuildInfopanel(self)
	end
end

function ElevatorBase:ResetPowerConsumption()
	if self.other and self.electricity.grid.current_production == 0 and self.other.electricity.grid.current_production == 0 then
		if self.disable_electricity_consumption == 0 and self.electricity.consumption == 0 then
			self.electricity:SetConsumption(self.electricity_base_consumption)
			self.electricity_consumption = self.electricity_base_consumption
			RebuildInfopanel(self)
		end
	end
end

function ElevatorBase:BuildingUpdate(dt, day, hour)
	if self.other then
		if self:GetMap() == MainMap and not self.destroyed and self.grids then
			self:SyncTransferGrids()
			self.other:SyncTransferGrids()

			self:UpdateElectricityTransfer()
			self:UpdateLifeSupportTransfer()
			self.other:UpdateElectricityTransfer()
			self.other:UpdateLifeSupportTransfer()

			self:UpdateProductionAndConsumption()
			self:ResetPowerConsumption()
			self.other:UpdateProductionAndConsumption()
			self.other:ResetPowerConsumption()
		end

		if self.working then 
			self:UpdateCargoLoadRequest()
		end
	end
end

function ElevatorBase:SyncTransferGrids()
	self.grids.electricity = self.electricity
	self.grids.water = self.water
	self.grids.air = self.air
end

function ElevatorBase:CheatNoConsumption()
	ElectricityConsumer.CheatNoConsumption(self)
	ElectricityConsumer.CheatNoConsumption(self.other)
	self.electricity_base_consumption = 0
	self.other.electricity_base_consumption = 0
end

function ElevatorBase:Setexceptional_circumstances(disabled)
	if not disabled then
		self.story_bit_disabled = false
	end
	BaseBuilding.Setexceptional_circumstances(self, disabled)
	BaseBuilding.Setexceptional_circumstances(self.other, disabled)
end

function ElevatorBase:SetExceptionalCircumstancesMaintenance(resource, amount)
	RequiresMaintenance.SetExceptionalCircumstancesMaintenance(self, resource, amount)
	RequiresMaintenance.SetExceptionalCircumstancesMaintenance(self.other, resource, amount)
end

function ElevatorBase:GenerateMaintenanceThreshold()
	RequiresMaintenance.GenerateMaintenanceThreshold(self)
	if self.other then
		self.other.maintenance_threshold_current = self.maintenance_threshold_current
		self.other.last_maintenance_points_accumulation_ts = self.last_maintenance_points_accumulation_ts
	end
end

function ElevatorBase:CustomValidate()
	if self.story_bit_disabled then
		return self
	end
	
	return not self.destroyed and 
		not self.demolishing and 
		not self.refab_work_request and 
		not self.exceptional_circumstances and
		self or false
end

function ElevatorBase:SetStoryBitDisabled(disabled)
	self.story_bit_disabled = disabled
	self:Setexceptional_circumstances(disabled)
end

function ElevatorBase:GetShapeConnections(supply_resource)
	-- don't use the connections cache, as the surface and underground entities have different hex shapes
	return self:GenerateShapeConnections(supply_resource)
end

function ElevatorBase:ClearOwnRubble()
	Building.ClearOwnRubble(self)
	Building.ClearOwnRubble(self.other)
end

function SavegameFixups.BrokenElevatorRechargers()
	for _, map in ipairs(LoadedMaps) do
		map:MapForEach(true, "Elevator", function(elevator)
			for _, recharger in ipairs(elevator.charging_stations) do
				if not IsValid(recharger) then
					elevator:InitAttaches()
					return
				end
			end
		end)
	end
end

function SavegameFixups.BrokenElevatorWirelessRechargers()
	if not g_WirelessPower then
		return
	end

	for _, map in ipairs(LoadedMaps) do
		map:MapForEach(true, "Elevator", function(elevator)
			for _, recharger in ipairs(elevator.charging_stations) do
				if not recharger.pulse_thread then
					recharger:StartAoePulse()
				end
			end
		end)
	end
end