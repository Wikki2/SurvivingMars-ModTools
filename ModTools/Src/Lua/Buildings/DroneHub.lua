DefineClass.DroneHubBase = {
	__parents = { "TaskRequester", "DroneControl", "ElectricityConsumer" },
	properties = {
		{ id = "service_area_min", name = "Min service area range", editor = "number", default = const.CommandCenterMinRadius, no_edit = true, modifiable = true, scale = 1, },
		{ id = "service_area_max", name = "Max service area range", editor = "number", default = const.CommandCenterDefaultRadius, no_edit = true, modifiable = true, scale = 1, },
	},

	building_update_time = 10000,
	work_radius = const.CommandCenterDefaultRadius,

	charging_stations = false,
	auto_connect_requesters_at_start = true,
	accept_requester_connects = true,

	play_working_anim_on_this_attach = "DroneHubAntenna",

	total_requested_drones = 0,
}

function DroneHubBase:Init()
	self.charging_stations = {}
end

function DroneHubBase:InitAttaches()
	AttachedRechargeStations.Init(self)

	local c = self:GetAttaches("CableHardLeft")
	local cm1, cm2, cm3, cm4 = GetCablesPalette()
	for i = 1, #c do
		c[i]:SetColorizationMaterial4(cm1, cm2, cm3, cm4)
	end
end

function DroneHubBase:OnSkinChanged(skin, palette)
	Building.OnSkinChanged(self, skin, palette)
	self:InitAttaches()
end

function DroneHubBase:GameInit()
	self:InitAttaches()
	self:GatherOrphanedDrones()
	self.work_radius = self.service_area_max
	self.UIWorkRadius = self.service_area_max
end

function DroneHubBase:Done(done_map)
	if done_map then return end
	for _, station in ipairs(self.charging_stations) do
		DoneObject(station)
	end
end

function DroneHubBase:OnRefabricate()
	-- Destroy drones when refabbing
	local num_drones = self.starting_drones
	local found_drones = {}
	
	-- Prefer own drones
	while #found_drones < num_drones and #self.drones > 0 do
		local drone = GetBestAvailableDroneFrom(self, found_drones)
		if not drone then
			break
		end
		table.insert(found_drones, drone)
	end
	-- Look in other command centers
	GatherBestAvailableDrones(found_drones, num_drones, self.city)
	
	for _, drone in ipairs(found_drones) do
		drone:DespawnNow()
	end
	
	Building.OnRefabricate(self)
end

function DroneHubBase:OnSetWorking(working)
	if working then
		self:GatherOrphanedDrones()
		self:SetWaitingDronesIdle()
	end
	
	ElectricityConsumer.OnSetWorking(self, working)
	self:NotifyWorkingChanged(self.connected_task_requesters)
	
	AttachedRechargeStations.SetWorking(self.charging_stations, working)
end

function DroneHubBase:OnModifiableValueChanged(prop, old_val, new_val)
	if prop == "service_area_max" and IsObjectSelected(self) then
		ChangeHexRanges(self)
	end
end

function DroneHubBase:GetMaxDrones()
	return g_Consts.CommandCenterMaxDrones
end

function DroneHubBase:SpawnDrone()
	if #self.drones >= self:GetMaxDrones() then
		return false
	end
	local drone = self.city:CreateDrone()
	drone:SetHolder(self)
	drone:SetCommandCenter(self)
	return true
end

function DroneHubBase:GetSelectionRadiusScale()
	return GetSignalBoostersSelectionRadiusScale(self)
end

function DroneHubBase:ShowUISectionConsumption()
	if self.city.colony:IsTechResearched("AutonomousHubs") then
		return false
	end	
	return Building.ShowUISectionConsumption(self)
end

function OnMsg.GatherFXActors(list)
	list[#list + 1] = "DroneHub"
end

function DroneHubBase:GetFreeConstructionSlotsForDrones()
	return self:GetMaxDrones() - self:GetDronesCount()
end

function DroneHubBase:GetUISectionDroneHubRollover()
	return table.concat({
		T{293, "Low Battery<right><drone(DischargedDronesCount)>", self},
		T{294, "Broken<right><drone(BrokenDronesCount)>", self},
		T{295, "Idle<right><drone(IdleDronesCount)>", self},
	}, "<newline><left>")
end

function DroneHubBase:ShouldShowAvailableDronePrefabInfo()
	return true
end

DroneHubBase.GetConstructDroneCost = DroneFactoryBase.GetConstructDroneCost
DroneHubBase.GetConstructResource = DroneFactoryBase.GetConstructResource

function DroneHubBase:GetDronesStatusText()
	if not self.working then
		return T(647, "<red>Not working. Drones won't receive further instructions.</red>")
	else
		return DroneControl.GetDronesStatusText(self)
	end
end

function DroneHubBase:GetFactoryNearby()
	if #self.city.labels.DroneFactory > 0 then
		return self:MapFindNearest(self, self, g_Consts.DroneHubOrderDroneRange, "DroneFactoryBase", function(o) return o.destroyed == false end)
	end
	
	return false
end

function DroneHubBase:OrderDroneConstructionAtClosestFactory()
	local f = self:GetFactoryNearby()
	
	if f then
		f:ConstructDrone(1, self)
		self.total_requested_drones = self.total_requested_drones + 1
		RebuildInfopanel(self)
	end
end

function DroneHubBase:OnDroneRemovedFromQueue()
	self.total_requested_drones = self.total_requested_drones - 1
	RebuildInfopanel(self)
end

function DroneHubBase:GetOrderedDronesCount()
	return T{8492, "Drones ordered: <num>", num = self.total_requested_drones}
end

function BulkObjModifiedInCityLabels(...)
	local lbls = table.pack(...)
	local city_labels = UICity.labels
	for i = 1, #lbls do
		local container = city_labels[lbls[i]] or empty_table
		for _, obj in ipairs(container) do
			ObjModified(obj)
		end
	end
end

function OnMsg.DepositsSpawned()
	if UICity then
		local arr = UICity.labels.DroneHub --template name label
		
		for i = 1, #arr do
			if arr[i].are_requesters_connected then
				arr[i]:ReconnectTaskRequesters()
			else
				arr[i]:ConnectTaskRequesters()
			end
		end
	end
end

function DroneHubBase:CheatSpawnDrone()
	self:SpawnDrone()
end
