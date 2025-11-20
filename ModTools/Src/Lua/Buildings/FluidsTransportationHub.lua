DefineClass.FluidsTransportationHub = {
	__parents = {
		"InitDone"
	},
	available_fluids = {"Water", "Air"},
	pull_fluid = false,
	transport_fluid = false,
	last_pulling_update = false
}

local function GetProductionDelta(grid)
	--can't use grid.current_storage_change cause may be zero when tanks are full/empty
	return grid and grid.production - grid.consumption or 0
end

function FluidsTransportationHub:GameInit()
	self.pull_fluid = {}
	self.transport_fluid = {}
	self.last_pulling_update = GameTime()
end

function FluidsTransportationHub:GetAvailableFluidStorage(decrease_only)
	local free = {}
	for _, resource in pairs(self.available_fluids) do
		if self.transport_fluid[resource] ~= "send" then
			local available, capacity = self["GetAvailable" .. resource](self, decrease_only and (self.transport_fluid[resource] ~= "accept"))
			free[resource] = capacity - available
		else
			free[resource] = 0
		end
	end
	return free
end

function FluidsTransportationHub:GetAvailableWater(decrease_only)
	local available = 0
	local capacity = 0
	for _, storage in ipairs(self.labels.WaterStorage) do
		if storage.water and (not decrease_only or GetProductionDelta(storage.water.grid) <= 0) then
			available = available + storage.water.current_storage
			capacity = capacity + storage.water.storage_capacity
		end
	end
	return available, capacity
end

function FluidsTransportationHub:GetAvailableAir(decrease_only)
	local available = 0
	local capacity = 0
	for _, storage in ipairs(self.labels.AirStorage) do
		if storage.air and (not decrease_only or GetProductionDelta(storage.air.grid) <= 0) then
			available = available + storage.air.current_storage
			capacity = capacity + storage.air.storage_capacity
		end
	end
	return available, capacity
end

function FluidsTransportationHub:IsFluidResourceEnabled(resource)
	return self.pull_fluid[resource]
end

function FluidsTransportationHub:ToggleAcceptFluidResource(resource, all)
	self.pull_fluid[resource] = not self.pull_fluid[resource]
	if all then
		local accept = self.pull_fluid[resource]
		for _,res in pairs(self.available_fluids) do
			self.pull_fluid[res] = accept
		end
	end
end

function FluidsTransportationHub:PullFluidsFromGrid()
	local current_time = GameTime()
	local hour_duration = const.HourDuration
	if current_time - self.last_pulling_update >= hour_duration then
		local multiplier = DivRound(current_time - self.last_pulling_update, hour_duration)
		self.last_pulling_update = current_time - current_time % hour_duration
		for resource, pull in pairs(self.pull_fluid) do
			if pull then
				self["Pull" .. resource](self, multiplier)
			end
		end
	end
end

function FluidsTransportationHub:PullAir(multiplier)
	local amount_to_transfer = const.ResourceScale * multiplier
	for _, storage in ipairs(self.labels.AirStorage) do
		if storage.air and storage.air.storage_capacity - storage.air.current_storage > amount_to_transfer then
			for _, other_storage in ipairs(storage.air.grid.storages) do
				if storage.air.storage_capacity - storage.air.current_storage > amount_to_transfer
						and other_storage.current_storage > amount_to_transfer
						and not self:IsInLabel("AirStorage", other_storage.building) then
					other_storage:SetStoredAmount(other_storage.current_storage - amount_to_transfer, "air")
					storage.air:SetStoredAmount(storage.air.current_storage + amount_to_transfer, "air")
				end
			end
		end
	end
end

function FluidsTransportationHub:PullWater(multiplier)
	local amount_to_transfer = const.ResourceScale * multiplier
	for _, storage in ipairs(self.labels.WaterStorage) do
		if storage.water and storage.water.storage_capacity - storage.water.current_storage > amount_to_transfer then
			for _, other_storage in ipairs(storage.water.grid.storages) do
				if storage.water.storage_capacity - storage.water.current_storage > amount_to_transfer
						and other_storage.current_storage > amount_to_transfer
						and not self:IsInLabel("WaterStorage", other_storage.building) then
					other_storage:SetStoredAmount(other_storage.current_storage - amount_to_transfer, "water")
					storage.water:SetStoredAmount(storage.water.current_storage + amount_to_transfer, "water")
				end
			end
		end
	end
end

function FluidsTransportationHub:LoadToTransportTank(transport_storage, transport_capacity, destination_hub)
	local space = transport_capacity
	local destination_free = destination_hub:GetAvailableFluidStorage(true)
	local added = true
	while added do
		added = false
		for _, resource in pairs(self.available_fluids) do
			local transport_policy = self.transport_fluid[resource]
			local destination_policy = destination_hub.transport_fluid[resource]
			if transport_policy ~= "accept" and destination_policy ~= "send" then
				local change = Min(space, destination_free[resource])
				change = self["Remove" .. resource](self, change, transport_policy ~= "send")
				transport_storage[resource] = transport_storage[resource] + change
				space = space - change
				added = added or change > 0
			end
		end
	end
end

function FluidsTransportationHub:RemoveWater(quantity, increase_only)
	local removed = 0
	local res_lot = const.ResourceScale
	local double_res_lot = res_lot * 2
	for _, storage in ipairs(self.labels.WaterStorage) do
		if storage.water then
			local prod_delta = GetProductionDelta(storage.water.grid)
			local should_remove = prod_delta > 0 or storage.water.grid and storage.water.grid.current_consumption == 0
			if not increase_only or should_remove then
				local change = Min((prod_delta > 0 or not increase_only and should_remove) and double_res_lot or res_lot,
						Min(storage.water.current_storage, quantity))
				storage.water:SetStoredAmount(storage.water.current_storage - change, "water")
				removed = removed + change
				quantity = quantity - change
			end
		end
	end
	return removed
end

function FluidsTransportationHub:RemoveAir(quantity, increase_only)
	local removed = 0
	local res_lot = const.ResourceScale
	local double_res_lot = res_lot * 2
	for _, storage in ipairs(self.labels.AirStorage) do
		if storage.air then
			local prod_delta = GetProductionDelta(storage.air.grid)
			local should_remove = prod_delta > 0 or storage.air.grid and storage.air.grid.current_consumption == 0
			if not increase_only or should_remove then
				local change = Min((prod_delta > 0 or not increase_only and should_remove) and double_res_lot or res_lot,
						Min(storage.air.current_storage, quantity))
				storage.air:SetStoredAmount(storage.air.current_storage - change, "air")
				removed = removed + change
				quantity = quantity - change
			end
		end
	end
	return removed
end


function FluidsTransportationHub:UnloadTransportTank(transport_storage)
	local unloaded = true
	while unloaded do
		unloaded = false
		for _, resource in pairs(self.available_fluids) do
			local transport_policy = self.transport_fluid[resource]
			if transport_policy ~= "send" then
				local accepted = self["Add" .. resource](self, transport_storage[resource], transport_policy ~= "accept")
				unloaded = unloaded or accepted > 0
				transport_storage[resource] = transport_storage[resource] - accepted
			end
		end

	end
end

function FluidsTransportationHub:AddWater(quantity, decrease_only)
	local added = 0
	local res_lot = const.ResourceScale
	local double_res_lot = res_lot * 2
	for _, storage in ipairs(self.labels.WaterStorage) do
		if storage.water then
			local prod_delta = GetProductionDelta(storage.water.grid)
			if not decrease_only or prod_delta <= 0 then
				local change = Min(prod_delta < 0 and double_res_lot or res_lot,
						Min(storage.water.storage_capacity - storage.water.current_storage, quantity))
				if change > 0 then
					storage.water:SetStoredAmount(storage.water.current_storage + change, "water")
					added = added + change
					quantity = quantity - change
					storage.supplied_by_train = GameTime()
				end
			end
		end
	end
	return added
end

function FluidsTransportationHub:AddAir(quantity, decrease_only)
	local added = 0
	local res_lot = const.ResourceScale
	local double_res_lot = res_lot * 2
	for _, storage in ipairs(self.labels.AirStorage) do
		if storage.air then
			local prod_delta = GetProductionDelta(storage.air.grid)
			if not decrease_only or prod_delta <= 0 then
				local change = Min(prod_delta < 0 and double_res_lot or res_lot,
						Min(storage.air.storage_capacity - storage.air.current_storage, quantity))
				if change > 0 then
					storage.air:SetStoredAmount(storage.air.current_storage + change, "air")
					added = added + change
					quantity = quantity - change
					storage.supplied_by_train = GameTime()
				end
			end
		end
	end
	return added
end

function FluidsTransportationHub:ToggleTransportFluid(res_id, all)
	if not self.transport_fluid[res_id] or self.transport_fluid[res_id] == "default" then
		self.transport_fluid[res_id] = "send"
	elseif self.transport_fluid[res_id] == "send" then
		self.transport_fluid[res_id] = "accept"
	else
		self.transport_fluid[res_id] = "default"
	end
	if all then
		local accept = self.transport_fluid[res_id]
		for _,res in pairs(self.available_fluids) do
			self.transport_fluid[res] = accept
		end
	end
	ObjModified(self)
end

function UIFluidResourceUpdate(self, building, resource_pos)
	local resource = building.available_fluids[resource_pos]
	self:SetIcon(building:IsFluidResourceEnabled(resource) and "UI/IconsRemaster/Sections/resource_accept.tga" or "UI/IconsRemaster/Sections/resource_no_accept.tga")
	local available, capacity = building["GetAvailable"..resource](building)
	if resource == "Air" then --for some reason Air/Oxygen is not in the Resources/ResourceDescription tables
		self:SetTitle(T(682, "Oxygen") .. T{14569, "<right><resource(available,capacity,res)>",
											 res = resource, available = available, capacity = capacity})
		self:SetRolloverTitle(T(682, "Oxygen"))
	else
		self:SetTitle(T{14570, "<left><resource(res)><right><resource(available,capacity,res)>",
						 res = resource, available = available, capacity = capacity})
		self:SetRolloverTitle(T{883661504598, "<resource(res)>", res = resource})
	end
	self:SetRolloverText(T{14571, "\r\nToggle pulling this resource from nearby grids to the tanks in range.\r\n\r\nStatus: <on_off(IsFluidResourceEnabled(res))>", res = resource})
	function self:OnActivate(context, gamepad)
		building:ToggleAcceptFluidResource(resource)
		ObjModified(building)
	end
	function self:OnAltActivate(context, gamepad)
		building:ToggleAcceptFluidResource(resource, true)
		ObjModified(building)
	end
end