DefineClass.ReconCenterBase =
{	__parents = { "ElectricityConsumer", "Workplace" },
	
	properties = {
		{ template = true, modifiable = true, id = "ReconPointsPerDay", name = T(686, "RP/Day"), editor = "number", category = "Recon", default = 1000, help = "Recon Points Generated Per Day", scale = 1000 },
	},
	
	recon_points_lifetime = 0,
	
	OnSetWorking = Building.OnSetWorking,
	
	scan_resource_request = false,
}

table.insert(BuildingCSVColumns, { "ReconPointsPerDay", "Recon Pts Per Day" })
NotWorkingWarning.MaxAsteroids = {sort_key = 600, text = T(12902, "No more astroids can be discovered"),short_text = T(12902, "No more astroids can be discovered") }

function ReconCenterBase:BuildingUpdate(dt, ...)
	if self.working then
		self:AddReconPoints(dt)
	end
end

function ReconCenterBase:AddReconPoints(dt)
	if not self.working then return 0 end
	
	local points_to_add = MulDivRound(self.performance * self.ReconPointsPerDay, dt, const.DayDuration * 100)
	points_to_add = MulDivRound(points_to_add, 100 - self:GetCollaborationLoss(), 100)
	points_to_add = points_to_add + MulDivRound(self:GetBaseReconRatePerCenter(), dt, const.DayDuration)
	
	self.recon_points_lifetime = self.recon_points_lifetime + points_to_add
	
	UIColony:AddReconPoints(points_to_add)
end

function ReconCenterBase:ApplyScanResourceCost(amount)
	return self.Consume_Internal(self, amount)
end

function ReconCenterBase:GetReconProgress()
	return UIColony.recon_progress / const.ReconPointsScale 
end

function ReconCenterBase:GetEstimatedDailyProduction()
	local regular = 0
	local bonus = 0
	local durations = const.DefaultWorkshiftDurations
	for i=1,#durations do
		regular = regular + self:ModifyValue(self:GetWorkshiftPerformance(i), "performance") * durations[i] * self.ReconPointsPerDay
		bonus = bonus + 100 * durations[i] * self:GetBaseReconRatePerCenter()
	end
	local pts = regular / (100 * const.HoursPerDay)
	local bonus_pts = bonus / (100 * const.HoursPerDay)
	local total = pts + bonus_pts

	local res = 0
	local collaboration_loss = 0
	if not ElectricityConsumer.GetWorkNotPossibleReason(self) then 
		res = MulDivRound(pts, 100 - self:GetCollaborationLoss(), 100)
		collaboration_loss = pts - res
		res = res + bonus_pts
	end
	return res, collaboration_loss, total
end

function ReconCenterBase:GetEstimatedDailyLoss()
	local pts, loss, total = self:GetEstimatedDailyProduction()
	return loss
end

function ReconCenterBase:GetEstimatedDailyTotal()
	local pts, loss, total = self:GetEstimatedDailyProduction()
	return total
end

function ReconCenterBase:GetCollaborationLoss()
	return Min(g_Consts.MaxReconCollaborationLoss, (self:CountOtherActiveReconCenters()) * 10)
end

function ReconCenterBase:GetBaseReconRatePerCenter()
	return DivRound(g_Consts.BaseReconRate, 1 + self:CountOtherActiveReconCenters())
end

function ReconCenterBase:CountOtherActiveReconCenters()
	local buildings = self.city.labels[self.class]
	local count = 0
	for _,building in ipairs(buildings) do
		if building ~= self and not ElectricityConsumer.GetWorkNotPossibleReason(building) then
			count = count + 1
		end
	end
	return count
end

function ReconCenterBase:GetStoredResourceCount()
	return self.consumption_stored_resources
end

function ReconCenterBase:GetStoredResourceType()
	return self.consumption_resource_type
end

function ReconCenterBase:GetMaxResourceCount()
	return self.consumption_max_storage
end

function ReconCenterBase:CanConsume()
	return true
end

function ReconCenterBase:UIShowConsumption()
	return false
end

function ReconCenterBase:CheatFillElectronics()
	self.consumption_stored_resources = self.consumption_max_storage
	self.consumption_resource_request:SetAmount(0)
end

function ReconCenterBase:CheatTriggerDiscovery()
	UIColony:OnDiscoveryCompleted()
end

function ReconCenterBase:CheatTriggerAsteroidLocked()
	UIColony:OnDiscoveryCompleted("Asteroid", false, false)
end

function ReconCenterBase:CheatTriggerAsteroidUnlocked()
	UIColony:OnDiscoveryCompleted("Asteroid", false, true)
end

function ReconCenterBase:CheatTriggerAsteroidMystery()
	UIColony:OnDiscoveryCompleted("Asteroid", true, false)
end

function ReconCenterBase:CheatTriggerEvent()
	UIColony:OnDiscoveryCompleted("Event")
end

function ReconCenterBase:CheatTriggerGeneric()
	UIColony:OnDiscoveryCompleted("Generic")
end

function ReconCenterBase:CheatClearAsteroids()
	UIColony:ClearAsteroids()
end

function ReconCenterBase:CheatUnlockAsteroids()
	UIColony:UnlockAsteroids()
end