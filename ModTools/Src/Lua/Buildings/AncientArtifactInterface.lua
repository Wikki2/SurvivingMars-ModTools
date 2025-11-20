DefineClass.AncientArtifactInterfaceBase = {
	__parents = { 
		"TaskRequester", "DroneControl", "ElectricityConsumer"
	},
	
	properties = {
		{template = true, id = "max_drones", name = Untranslated("Max Drones"), editor = "number", default = 50, modifiable = true},
	},
	
	linked_artifact = nil,
	
	building_update_time = 10000,
	
	auto_connect_requesters_at_start = true,
	accept_requester_connects = true,
	
	total_requested_drones = 0,
}

function AncientArtifactInterfaceBase:GetMaxDrones() return self.max_drones end
function AncientArtifactInterfaceBase:ProvidesRemoteBatteryCharging() return true end

function AncientArtifactInterfaceBase:GameInit()
	self:LinkArtifact()
	
	DroneControl.GatherOrphanedDrones(self)
end

function AncientArtifactInterfaceBase:GetEntrance(target, entrance_type, spot_name)
	return {
		self:GetPos(),
		GetRandomPassableAround(self:GetPos(), 2 * const.HexSize, const.HexSize),
	}
end

function AncientArtifactInterfaceBase:LinkArtifact()
	local snap_target_type = self.snap_target_type
	local ancient_artifact = self.city.labels[snap_target_type]
	if #ancient_artifact > 0 then
		self.linked_artifact = ancient_artifact[1]
	end
end

function AncientArtifactInterfaceBase:ConnectTaskRequesters()
	if self.are_requesters_connected then return end
	local resource_search = function (building, center)
		if building.auto_connect and not GameInitThreads[building] then
			building:AddCommandCenter(center)
		end
	end
	self:MapForEach("map", "TaskRequester", resource_search, self)
	self.are_requesters_connected = true
end

function AncientArtifactInterfaceBase:OnSetWorking(working)
	if working then
		DroneControl.GatherOrphanedDrones(self)
		self:SetWaitingDronesIdle()
	end
	ElectricityConsumer.OnSetWorking(self, working)
	self:NotifyWorkingChanged(self.connected_task_requesters)
	
	if self.linked_artifact then
		self.linked_artifact:OnSetWorking(working)
	end
end

function AncientArtifactInterfaceBase:SpawnDrone()
	if #self.drones >= self:GetMaxDrones() then
		return false
	end
	local drone = self.city:CreateDrone()
	drone:SetHolder(self)
	drone:SetCommandCenter(self)
	return true
end

function AncientArtifactInterfaceBase:ShouldShowAvailableDronePrefabInfo()
	return true
end

function AncientArtifactInterfaceBase:GetDronesStatusText()
	if not self.working then
		return T(647, "<red>Not working. Drones won't receive further instructions.</red>")
	else
		return DroneControl.GetDronesStatusText(self)
	end
end

function AncientArtifactInterfaceBase:GetUIRollover()
	return table.concat({
		T{294, "Broken<right><drone(BrokenDronesCount)>", self},
		T{295, "Idle<right><drone(IdleDronesCount)>", self},
	}, "<newline><left>")
end

function AncientArtifactInterfaceBase:IsRestrictingDroneWorkRadius()
	return false
end

GameVar("AncientArtifactGlobalUpgrade", false)
function OnMsg.BuildingUpgraded(upgrade_id, building)
	if upgrade_id == "AncientArtifactInterface_Augment" then
		AncientArtifactGlobalUpgrade = true
	end
end

function AncientArtifactInterfaceBase:OnUpgradeToggled(upgrade_id, new_state)
	if upgrade_id == "AncientArtifactInterface_Augment" then
		AncientArtifactGlobalUpgrade = new_state
	end
end