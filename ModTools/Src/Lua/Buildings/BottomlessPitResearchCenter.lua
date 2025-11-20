DefineClass.BottomlessPitResearchCenterBase = {
	__parents = {
		"Building", 
		"ElectricityConsumer", 
		"Workplace", 
		"WaypointsObj"
	},
	stored_resources = false,
	accepted_resources = false,
	enabled_resources = false,
	demand = false,
	research_points_lifetime = 0,
	max_storage_per_resource = 5,
	research_points_per_resource = 12,
	building_update_time = const.HourDuration,
	resources_processed_per_update = 10,
}

function BottomlessPitResearchCenterBase:Init()
	self.stored_resources = {}
	self.accepted_resources = { "Metals", "Concrete", "Food", "PreciousMetals", "Polymers", "Electronics", "MachineParts", "Fuel", "Seeds", "PreciousMinerals", "WasteRock" }
	self.enabled_resources = { "WasteRock" }
end

function BottomlessPitResearchCenterBase:CreateResourceRequests()
	self.demand = {}
	for _, resource in ipairs(self.accepted_resources) do
		self.demand[resource] = self:AddDemandRequest(resource, self.max_storage_per_resource * const.ResourceScale, const.rfDemand)
		table.insert(self.stored_resources, {
			class = resource,
			amount = 0
		})
	end
end

function BottomlessPitResearchCenterBase:BuildingUpdate()
	if self.working then
		self:ProcessStoredResources()
	end
	self:UpdateDemandRequests()
end

function BottomlessPitResearchCenterBase:ProcessStoredResources()

	local resources_to_process = MulDivRound(self.performance, self.resources_processed_per_update, 100)
	local total_research_points = 0
	local idx = 1
	
	local found_resource = false
	while resources_to_process do
		if self.stored_resources[idx].amount > 0 then 
			self.stored_resources[idx].amount = self.stored_resources[idx].amount - 1
			resources_to_process = resources_to_process - 1
			
			total_research_points = total_research_points + self.research_points_per_resource
			found_resource = true
		end		
		
		idx = idx + 1
		if idx > #self.stored_resources then
			if found_resource then
				found_resource = false
				idx = 1
			else
				break
			end
		end
	end
	
	if total_research_points > 0 then
		self.city.colony:AddResearchPoints(total_research_points)
		self.research_points_lifetime = self.research_points_lifetime + total_research_points
	end
end

function BottomlessPitResearchCenterBase:GetResAcceptIcon(res_id)
	return "UI/IconsRemaster/Sections/resource_accept.tga"
end

function BottomlessPitResearchCenterBase:ResourceRolloverText(res)
	return T{376908863267, "Toggle storage of this resource.\n\nStatus: <on_off(IsResourceEnabled(res))>", res = res}
end

function BottomlessPitResearchCenterBase:UpdateDemandRequests()
	for _, entry in pairs(self.stored_resources) do
		if table.find(self.enabled_resources, entry.class) then
			local unit_demand = self.max_storage_per_resource - entry.amount
			self.demand[entry.class]:SetAmount(unit_demand * const.ResourceScale)
		else
			self.demand[entry.class]:SetAmount(0)
		end
	end
end

function BottomlessPitResearchCenterBase:DoesAcceptResource(resource)
	return table.find(self.accepted_resources, resource)
end

function BottomlessPitResearchCenterBase:GetStoredAmount(resource)
	local idx = table.find(self.stored_resources, "class", resource)
	if idx then
		return self.stored_resources[idx].amount * const.ResourceScale
	end
	return 0
end

function BottomlessPitResearchCenterBase:GetMaxStorage(resource)
	return self.max_storage_per_resource * const.ResourceScale
end

function BottomlessPitResearchCenterBase:IsResourceEnabled(resource)
	return table.find(self.enabled_resources, resource)
end

function BottomlessPitResearchCenterBase:ToggleAcceptResource(resource, broadcast)
	if table.find(self.enabled_resources, resource) then
		table.remove_entry(self.enabled_resources, resource)
	else
		table.insert(self.enabled_resources, resource)
	end
end

function BottomlessPitResearchCenterBase:DroneUnloadResource(drone, request, resource, amount)
	drone:PushDestructor(function(drone)
		local target = drone:IsValidPos() and drone or RotateRadius(100*guim, AsyncRand(360*60), self:GetPos())
		local entrance_type = drone.entrance_type or "entrance"
		local entrance = self:GetEntrance(target, entrance_type, nil, drone)
		self:LeadOut(drone, entrance)
	end)
	
	drone:SetCarriedResource(false)
	if self.demand[resource] and self.demand[resource] == request then
		local idx = table.find(self.stored_resources, "class", resource)
		self.stored_resources[idx].amount = self.stored_resources[idx].amount + (amount / const.ResourceScale)
	end
	Building.DroneUnloadResource(self, drone, request, resource, amount)
	drone:PopAndCallDestructor()
end

function BottomlessPitResearchCenterBase:DroneCanApproach(drone, resource)
	if not IsValid(self) then return false end
	if IsKindOf(drone, "Drone") and IsKindOf(self, "ConstructionSite") then
		return drone:CanReachBuildingSpot(self, drone.work_spot_task)
	else
		return true
	end
end

function BottomlessPitResearchCenterBase:DroneApproach(drone, r)
	drone:ExitHolder(self)
	if not IsValid(self) then return end
	if IsKindOf(drone, "Drone") and IsKindOf(self, "ConstructionSite") then
		return drone:GotoBuildingSpot(self, drone.work_spot_task)
	else
		return drone:EnterBuilding(self)
	end
end

GameVar("g_AwardedBottomlessPitUpgrades", {})
function OnMsg.BuildingUpgraded(upgrade_id, building)
	if not g_AwardedBottomlessPitUpgrades[upgrade_id] and building:IsKindOf("BottomlessPitResearchCenterBase") then
		local amount = building:GetUpgradeValue(upgrade_id, "add_value_1")
		UIColony:UnlockBreakthroughs(amount, "BottomlessPitResearchCenter", building:GetMap())
		g_AwardedBottomlessPitUpgrades[upgrade_id] = true
	end
end

DefineClass.BottomlessPitResearchCenterInterior = {
	__parents = {"WaypointsObj", "ComponentAttach"}
}

function BottomlessPitResearchCenterInterior:WorkLightsOn()
	self:SetSIModulation(255)
end
