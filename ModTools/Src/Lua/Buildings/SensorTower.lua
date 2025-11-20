DefineClass.SensorTowerWorking = {
	__parents = { "CityObject", "ComponentAnim" },
	turn_off_time = false,
}

function SensorTowerWorking:OnSetWorking(working)
	if not working then
		self.turn_off_time = GameTime()
	elseif HintsEnabled then
		HintTrigger("HintScanningSectors")
	end
end

function SensorTowerWorking:GetSensorTowerWorking()
	return self.working and T(11230, "Working") or T(7326, "Not Working")
end

function SensorTowerWorking:GetWorkingSensorTowersCount()
	local city = self.city or MainCity
	local towers = city.labels["SensorTower"] or empty_table
	local count = 0
	for i = 1, #towers do
		if towers[i].working then
			count = count + 1
		end
	end
	return T{11231, "Working Sensor Towers:<right><count>", count = count}
end

function SensorTowerWorking:GetCurrentPredictionTime()
	local warn_time = GetDisasterWarningTime()
	return T{11232, "Disaster Early Warning:<right><time>", time = GetEarlyWarningText(warn_time)}
end

DefineClass.SensorTowerBase = {
	__parents = { "ElectricityConsumer", "OutsideBuildingWithShifts", "SensorTowerWorking", "SoilOverlayInfopanelButtonBuilding" },
}

function SensorTowerBase:GameInit()
	if self.disable_maintenance > 0 then
		self.accumulate_dust = false
		self.accumulate_maintenance_points = false
	end
end

function SensorTowerBase:IsSoilOverlayAvailable()
	return not not ActiveLaws["Policy_SensorTowers_SoilImprovement"]
end

function SensorTowerBase:OnModifiableValueChanged(prop)
	if prop == "disable_maintenance" then
		self:ResetDust()
		self.accumulate_dust = false
		self.accumulate_maintenance_points = false
		self:UpdateNoCCSign()
	end
end

function SensorTowerBase:GetSelectionRadiusScale()
	if IsKindOf(UIColony.mystery, "BlackCubeMystery") and g_BCHexRangeEnable[self.class] then
		return UIColony.mystery.tower_protect_range
	end
	local law = 
		ActiveLaws.Policy_SensorTowers_SoilImprovement or
		ActiveLaws.Policy_SensorTowers_ResearchStation or
		ActiveLaws.Policy_SensorTowers_Navigation
	if law then
		return law:GetParameterValue("hex_range")
	end
	return 0
end

function SensorTowerBase:GetBlackCubeProtectionRange()
	if IsKindOf(UIColony.mystery, "BlackCubeMystery") and UIColony:IsTechResearched("BlackCubesNegation") then
		return UIColony.mystery.tower_protect_range * const.GridSpacing
	end
	return 0
end

function SensorTowerBase:ShowUISectionConsumption()
	if UIColony:IsTechResearched("AutonomousSensors") then
		return false
	end	
	return Building.ShowUISectionConsumption(self)
end

function OnMsg.GatherFXActors(list)
	list[#list + 1] = "SensorTowerBase"
end

function SensorTowerBase:BuildingUpdate(delta)
	if IsGameRuleActive("NoTerraforming") then
		return
	end
	local law = ActiveLaws.Policy_SensorTowers_SoilImprovement
	if not law then
		return
	end

	local daily_soil_improvement = law:GetParameterValue("soil_improvement")
	local soil_improvement = daily_soil_improvement * delta / const.DayDuration
	if soil_improvement > 0 then
		local hex_range = law:GetParameterValue("hex_range")
		ForEachHexInHexCircleUnordered(self, hex_range, function(q, r, soil_improvement)
			SoilAdd(q, r, soil_improvement)
		end, soil_improvement)
		OnSoilGridChanged()
	end
end