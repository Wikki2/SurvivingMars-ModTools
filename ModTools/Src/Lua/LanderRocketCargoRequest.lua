DefineClass.LanderRocketCargoRequest = {
	__parents = { "CargoRequest" },
}

function LanderRocketCargoRequest:HasAutoMode()
	return false
	--return ObjectIsInEnvironment(self.transporter, "Asteroid")
end

function LanderRocketCargoRequest:GetPassengersRequested()
	if self:GetAutoMode() then
		local colonists = self.cargo_type_totals[CargoType.Colonist]
		return colonists and colonists.predicted_request or 0
	else
		return CargoRequest.GetPassengersRequested(self)
	end
end

function LanderRocketCargoRequest:RetrieveRequests(is_automode)
	local transporter = self.transporter

	if transporter.city == MainCity then
		local destination_requests = transporter.cargo or empty_table
		local total_requested = 0
		for id, request in pairs(destination_requests) do
			total_requested = total_requested + request.requested
			self:SetDestinationRequest(id, request.requested, true)
		end

		if total_requested == 0 then
			local template = g_CargoRequestTemplates and g_CargoRequestTemplates[self.cargo_template_id or false]
			if template then
				for class, amount in pairs(template) do
					self:SetDestinationRequest(class, amount, true)
				end
			else
				for _,entry in pairs(LanderRocketCargoPreset) do
					self:SetDestinationRequest(entry.class, entry.amount, true)
				end
			end
		end
	else
		for class, amount in pairs(transporter.cargo_minimum) do
			self:SetOriginRequest(class, amount, true)
		end
	end
end

function LanderRocketCargoRequest:ClearRequests(silent)
	CargoRequest.ClearRequests(self, false)
	--[[if self.auto_mode then
		self:SetDestinationRequest("WasteRock", CargoPriority.disapprove, false)
	end
	self:CalculateOptimalRequest()--]]
	if not silent then
		ObjModified(self)
	end
end

function LanderRocketCargoRequest:GetTransportableCargo(transporter, template_id)
	local cargo_items, cargo_type_items = CargoRequest:GetTransportableCargo(transporter, template_id)
	
	-- Sort resource priority
	local prioritized_items = {}
	local resource_items = cargo_type_items[CargoType.Resource]
	for _,resource in ipairs(transporter.storable_resources) do
		local idx = table.find(resource_items, "id", resource) 
		prioritized_items[#prioritized_items + 1] = resource_items[idx]
	end
	cargo_type_items[CargoType.Resource] = table.copy(prioritized_items)
	
	return cargo_items, cargo_type_items
end

function LanderRocketCargoRequest:CalculateOptimalRequest()
	if not self:GetAutoMode() then return end

	local cargo_items = self.cargo_items
	local cargo_type_items = self.cargo_type_items
	local cargo_type_totals = self.cargo_type_totals
	
	for id, item in pairs(cargo_items) do
		item.predicted_request = 0
	end

	for id, item in pairs(cargo_type_totals) do
		item.predicted_request = 0
	end

	-- Colonists
	local colonists = cargo_type_items[CargoType.Colonist] or empty_table
	local remaining_passenger_capacity = self.passenger_limit

	local colonist_totals = cargo_type_totals[CargoType.Colonist]
	for current_priority = CargoPriority.approve, CargoPriority.neutral, -1 do
		for _,item in pairs(colonists) do
			if item.destination_requested == current_priority then
				local amount = item.origin_available
				if amount > remaining_passenger_capacity then amount = remaining_passenger_capacity end
				remaining_passenger_capacity = remaining_passenger_capacity - amount
				item.predicted_request = item.predicted_request + amount
				colonist_totals.predicted_request = colonist_totals.predicted_request + amount
			end
		end
	end
	
	local function GetMaxCargoItemsWeight(cargo_space, id, count)
		if count <= 0 then return 0, 0 end
	
		local meta = GetResupplyItem(id)
		count = Min(count, const.CargoRequestItemMax)
		
		local weight = GetResupplyItemWeight(meta)
		local packs = count / meta.pack
		if cargo_space < weight * packs then
			packs = cargo_space / weight
		end

		local total_weight = (packs * weight)
		return packs, total_weight 
	end
	
	local function GetReservedPayload(id)
		local reserved = 0
		for _,rocket in ipairs(self.transporter.city.labels.LanderRocketBase) do
			if rocket ~= self.transporter then
				reserved = reserved + rocket:GetCargoRequested(id)
			end
		end
		return reserved
	end

	local remaining_cargo_capacity = self.cargo_weight_limit
	
	local function CalculateWeightedCargoItemRequest(cargo_item, current_priority, reserved_amount)
		if cargo_item and cargo_item.destination_requested == current_priority then
			reserved_amount = reserved_amount or 0
			local amount, weight = cargo_item.origin_available - GetReservedPayload(cargo_item.id) - reserved_amount, 0
			amount, weight = GetMaxCargoItemsWeight(remaining_cargo_capacity, cargo_item.id, amount)
			cargo_item.predicted_request = cargo_item.predicted_request + amount
			local totals = cargo_type_totals[cargo_item.type]
			if cargo_item ~= totals then
				totals.predicted_request = totals.predicted_request + amount
			end
			remaining_cargo_capacity = remaining_cargo_capacity - weight
		end
	end

	for current_priority = CargoPriority.approve, CargoPriority.neutral, -1 do
		-- Prefabs
		local prefab_items = cargo_type_items[CargoType.Prefab]
		for _,cargo_item in ipairs(prefab_items) do
			CalculateWeightedCargoItemRequest(cargo_item, current_priority)
		end
		
		-- RC Vehicles
		local vehicle_items = cargo_type_items[CargoType.Rover]
		for _,cargo_item in ipairs(vehicle_items) do
			CalculateWeightedCargoItemRequest(cargo_item, current_priority)
		end
	
		-- Drones
		local drone_item = self.cargo_items["Drone"]
		CalculateWeightedCargoItemRequest(drone_item, current_priority)
		
		-- Resources
		local transporter = self.transporter
		local map = transporter:GetMap()
		local depots = map:MapGet("map", "UniversalStorageDepot")
		
		local resource_items = cargo_type_items[CargoType.Resource]
		for _,cargo_item in ipairs(resource_items) do
			local resource = cargo_item.id
			local desired_total = 0
			for _,depot in ipairs(depots) do
				local desired_amount = depot.desired_amount / const.ResourceScale
				if (depot.counters and depot.counters[resource]) or false then --only check desired amount if depot can store this resource
					desired_total = desired_total + desired_amount
				end
			end
			
			CalculateWeightedCargoItemRequest(cargo_item, current_priority, desired_total)
		end
	end
	
	self.destination_weight_requested = self.cargo_weight_limit - remaining_cargo_capacity
end

function LanderRocketCargoRequest:SetDestinationRequest(id, amount, silent)
	local changed = CargoRequest.SetDestinationRequest(self, id, amount, false)
	if changed then
		self:CalculateOptimalRequest()
		if not silent then
			ObjModified(self)
		end
	end
	return changed
end

function LanderRocketCargoRequest:GetDestinationRequestRemaining(item)
	if self:GetAutoMode() then
		return item.predicted_request
	else
		return item.destination_requested
	end
end

function LanderRocketCargoRequest:GetPrioritizedCargoList()
	if self:GetAutoMode() then
		local cargo = {}
		for id, item in pairs(self.cargo_items) do
			if item.predicted_request ~= 0 then
				cargo[id] = { type=item.type, class=id, amount=item.predicted_request }
			end
		end
		return cargo
	else
		return empty_table
	end
end

function LanderRocketCargoRequest:Cancel()
	self.transporter.requested_spot = false
end

function LanderRocketCargoRequest:Apply()
	local cargo_request = self

	local set_cargo_request_cb = function()
		local transporter = cargo_request.transporter
		transporter.target_spot = transporter.requested_spot or transporter.target_spot
		transporter.requested_spot = false
		CargoRequest.Apply(cargo_request)
	end

	local reset_cargo_request_cb = function()
		cargo_request.transporter.requested_spot = false
	end

	CreateRealTimeThread(function()
		local cargo_list = self:GetAutoMode() and self:GetPrioritizedCargoList() or self:GetDestinationCargoList()
		local res = PromptLanderRocketLaunchIssue(cargo_request.transporter, cargo_list)
		if not res or res == 1 then
			set_cargo_request_cb()
		else
			reset_cargo_request_cb()
		end
	end)
end

function PromptLanderRocketLaunchIssue(rocket, cargo)
	local requested_cargo = 0
	local requested_passengers = 0
	for _, v in pairs(cargo) do
		if v.type == CargoType.Colonist then
			requested_passengers = requested_passengers + v.amount
		else
			requested_cargo = requested_cargo + v.amount
		end
	end

	local res = 1
	if requested_cargo == 0 and requested_passengers == 0 then
		if rocket.requested_spot then
			res = WaitPopupNotification("LaunchIssue_CargoEmpty", {}, false, terminal.desktop)
		end
	elseif rocket.requested_spot and requested_passengers > 0 then
		local map = rocket.requested_spot.map
		local is_asteroid_target = map.mapdata.Environment == "Asteroid"
		if is_asteroid_target then
			if not rocket.requested_spot.asteroid.available then
				res = WaitPopupNotification("LaunchIssue_AsteroidHabitat", {number1 = requested_passengers, number2 = BuildingTemplates["MicroGHabitat"].capacity}, false, terminal.desktop)
			elseif requested_passengers > GetAvailableResidences(map.City) then
				res = WaitPopupNotification("LaunchIssue_AsteroidHabitatRepeat", {number1 = requested_passengers, number2 = GetAvailableResidences(map.City)}, false, terminal.desktop)
			end
		end
	end	
	return res
end
