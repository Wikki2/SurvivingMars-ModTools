const.BreakDrainModifierPct = 200
const.BreakDrainPowerMin = 10000
const.BreakDrainPowerMax = 15000
const.BreakDrainOxygenMin = 3000
const.BreakDrainOxygenMax = 6000
const.BreakDrainWaterMin = 4000
const.BreakDrainWaterMax = 8000

DefineClass.BreakableSupplyGridElement = {
	__parents = { "TaskRequester", "BuildingRevealDarkness" },
	
	auto_connect = false,
	priority = 5, --very high consumption priority, so that leaks are serviced first by the grid
	
	supply_resource = false,
	air = false, --we are going to create/destroy this element when we break/repair, if we are pipe
	
	repair_resource_request = false,
	repair_work_request = false,
	fx_params = false,
}

function BreakableSupplyGridElement:Init()
	if IsKindOf(self, "ElectricityGridElement") then
		self.supply_resource = "electricity"
	else
		self.supply_resource = "water"
	end
end

function BreakableSupplyGridElement:InternalCreateResourceRequests()
	self.repair_resource_request = self:AddDemandRequest("Metals", 0, 0, 1)
	self.repair_work_request = self:AddWorkRequest("repair", 0, 0, 1)
end

function BreakableSupplyGridElement:InternalDestroyResourceRequests()
	assert(#self.command_centers == 0)
	table.remove_entry(self.task_requests, self.repair_resource_request)
	self.repair_resource_request = nil --lua tables, just kill reference
	table.remove_entry(self.task_requests, self.repair_work_request)
	self.repair_work_request = nil
end

function BreakableSupplyGridElement:GetPriorityForRequest(req)
	if req == self.repair_resource_request or req == self.repair_work_request then
		return 3 --Drones automatically repair cables with the priority of cable construction.
	else
		--we use our priority to force our consumer element to be serviced first, 
		--however asserts will happen if we go above or below known priorities in DroneHub.lua code
		return Clamp(TaskRequester.GetPriorityForRequest(self, req), -1, const.MaxBuildingPriority)
	end
end

function BreakableSupplyGridElement:IsBroken()
	return self.auto_connect == true
end

function BreakableSupplyGridElement:CanBreak()
	if self.auto_connect == true then return false end --broken
	if self.is_switch then return false end --switch
	if self.chain then return false end --in unbuildable
	
	return true
end

function BreakableSupplyGridElement:Break()
	assert(IsValid(self))
	if not self:CanBreak() then return end
	--remove our supply element, upgrade it to a consumption element, add it again
	local element = self[self.supply_resource]
	local grid = element.grid
	grid:RemoveElement(element)
	
	element.variable_consumption = true --consume as much as available
	if self.supply_resource == "electricity" then
		local consumption = self:Random(const.BreakDrainPowerMax - const.BreakDrainPowerMin) + const.BreakDrainPowerMin
		consumption = MulDivRound(consumption, const.BreakDrainModifierPct, 100)
		element.consumption = consumption
	else
		local consumption = self:Random(const.BreakDrainWaterMax - const.BreakDrainWaterMin) + const.BreakDrainWaterMin
		consumption = MulDivRound(consumption, const.BreakDrainModifierPct, 100)
		element.consumption = consumption
		
		self.air = NewSupplyGridConsumer(self, true)
		self.air.is_cable_or_pipe = true
		local air_consumption = self:Random(const.BreakDrainOxygenMax - const.BreakDrainOxygenMin) + const.BreakDrainOxygenMin
		air_consumption = MulDivRound(air_consumption, const.BreakDrainModifierPct, 100)
		self.air:SetConsumption(air_consumption)
	end
	
	grid:AddElement(element)
	
	--create reqs
	self:InternalCreateResourceRequests()
	--post repair request
	self.repair_resource_request:AddAmount(1 * const.ResourceScale)
	self.auto_connect = true
	self:ConnectToCommandCenters()
	
	--presentation
	self:Presentation(true)
end

function BreakableSupplyGridElement:GetLeakParticleScale()
	return 25
end

const.BreakRevealHexRadius = 2

function BreakableSupplyGridElement:Presentation(start)
	local container = g_SplitSupplyGridPositions[self.supply_resource]
	if start then
		assert(IsValid(self), "Trying to break dead cable/pipe!")
		RequestNewObjsNotif(container, self, self:GetMap())
		local leak_spot_id
		if self.supply_resource == "electricity" then
			leak_spot_id = self:GetSpotBeginIndex("Sparks")
		else
			-- NOTE: pfff, emulate obj:GetSpotRange("Leak") !!!
			local leak_spots = 0
			while self:HasSpot("Leak" .. (leak_spots + 1)) do
				leak_spots = leak_spots + 1
			end
			leak_spot_id = self:GetSpotBeginIndex("Leak" .. (1 + self:Random(leak_spots)))
		end
		
		if leak_spot_id == -1 then
			leak_spot_id = self:GetSpotBeginIndex("Origin")
		end
		
		local pos = self:GetSpotPos(leak_spot_id)
		local axis, angle = self:GetSpotAxisAngle(leak_spot_id)
		local particle_axis = RotateAxis(axis_z, axis, angle) --get the z axis of the spot
		PlayFX("OxygenLeak", "start", self, nil, pos, particle_axis)
		self.fx_params = table.pack("OxygenLeak", "end", self, nil, pos, particle_axis)
	elseif self.fx_params then
		DiscardNewObjsNotif(container, self, self:GetMap())
		ResetGridProblemVO(self, self:GetMap(), self.supply_resource, self.supply_resource.."leak")
		PlayFX(table.unpack(self.fx_params))
		self.fx_params = false
	end
	self:UpdateAttachedSigns()
	
	self.reveal_darkness = start
end

function BreakableSupplyGridElement:CanReveal()
	return self.reveal_darkness
end

function BreakableSupplyGridElement:Done(done_map)
	if done_map then return end
	if self.fx_params then
		self:Presentation()
	end
end

function BreakableSupplyGridElement:DroneUnloadResource(drone, request, resource, amount)
	if request == self.repair_resource_request then
		if self.repair_resource_request:GetActualAmount() <= 0 then
			self:StartSupplyGridElementWorkPhase(drone)
		end
	end
end

function BreakableSupplyGridElement:DroneWork(drone, request, resource, amount)
	if request == self.repair_work_request then
		amount = DroneResourceUnits.repair
		drone:PushDestructor(function(drone)
			local self = drone.target
			if IsValid(self) and drone.w_request:GetActualAmount() <= 0 then
				self:Repair()
			end
		end)
		drone:ContinuousTask(request, amount, g_Consts.DroneBuildingRepairBatteryUse, "repairBuildingStart", "repairBuildingIdle", "repairBuildingEnd", "Repair")
		drone:PopAndCallDestructor()
	end
end

function BreakableSupplyGridElement:StartSupplyGridElementWorkPhase(drone)
	self.repair_work_request:AddAmount(g_Consts.DroneRepairSupplyLeak * g_Consts.DroneBuildingRepairAmount)
	if drone then
		drone:SetCommand("Work", self.repair_work_request, "repair", Min(g_Consts.DroneBuildingRepairAmount, self.repair_work_request:GetActualAmount()))
	end
end

function BreakableSupplyGridElement:Repair()
	if not IsValid(self) or self.auto_connect == false then return end
	--remove our element, restore to non-functional element, re-add
	local element = self[self.supply_resource]
	local grid = element.grid
	grid:RemoveElement(element)
	
	element.variable_consumption = false
	element.consumption = false
	self.air = false
	
	grid:AddElement(element)
	
	--disconnect from command centers
	self.auto_connect = false
	self:DisconnectFromCommandCenters()
	--destroy requests
	self:InternalDestroyResourceRequests()
	
	--presentation
	self:Presentation()
	
	Msg("Repaired", self)
	
	if SelectedObj == self then
		SelectObj(false)
	end
	
	if self:IsPinned() then
		self:TogglePin()
	end
end

function BreakableSupplyGridElement:GetDisplayName()
	if self.repair_resource_request then
		return self.supply_resource == "electricity" and T(3890, "Cable Fault") or T(3891, "Pipe Leak")
	elseif IsKindOf(self, "SupplyGridSwitch") then
		return SupplyGridSwitch.GetDisplayName(self)
	else
		return self.display_name
	end
end

function BreakableSupplyGridElement:Getdescription()
	if self.auto_connect then
		return T{3892, "This section of the grid has malfunctioned and it's now leaking. It can be repaired by Drones for <metals(number)>.\n\nLarger networks will malfunction more often.", number = 1000}
	else
		return self.description
	end
end

function BreakableSupplyGridElement:UpdateAttachedSigns()
	local has_repair_work_request = self.repair_work_request and self.repair_work_request:GetActualAmount() > 0
	local has_repair_resource_request = self.repair_resource_request and self.repair_resource_request:GetActualAmount() > 0
	local is_broken = has_repair_work_request or has_repair_resource_request
	if self.supply_resource == "electricity" then
		self:AttachSign(is_broken, "SignBrokenElectricityCable")
	else
		self:AttachSign(is_broken, "SignBrokenPipeConnection")
	end
end

function BreakableSupplyGridElement:CheatBreak()
	self:Break()
end

function BreakableSupplyGridElement:CheatRepair()
	self:Repair()
end

function TestSupplyGridUpdateThreads()
	local total = 0
	local dead = 0
	local function do_work(c)
		for i = 1, #c do
			total = total + 1
			if not IsValidThread(c[i].update_thread) then
				dead = dead + 1
			end
		end
	end
	do_work(UICity.electricity)
	do_work(UICity.water)
	print("<green>total grids", total, "</green>")
	print("<red>dead update threads", dead, "</red>")
	print("<em>ele production thread", IsValidThread(UICity.electricity.production_thread) and "alive" or "dead", "water p thread",  IsValidThread(UICity.water.production_thread) and "alive" or "dead", "air p thread", IsValidThread(UICity.air.production_thread)and "alive" or "dead", "</blue>")
end
