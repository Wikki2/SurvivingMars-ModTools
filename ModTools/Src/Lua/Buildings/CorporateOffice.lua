DefineClass.GenerateFundingBuildingBase = {
	__parents = { "Workplace"},
	properties = {
		{ template = true, modifiable = true, id = "FundingPerDay", name = T(10329, "Funding/Day"), editor = "number", default = 1, help = "Funding Generated Per Day", scale = 1000000 },
	},
	lifetime_production = 0,
	daily_production = 0,
	last_day_production = 0,
}
function GenerateFundingBuildingBase:BuildingUpdate(dt, ...)
	if self.working then
		self:AddFunding(dt)
	end
end

function GenerateFundingBuildingBase:AddFunding(dt)
	if not self.working or self.FundingPerDay<=0 then return end
	local amount = MulDivRound(self.performance * self.FundingPerDay, dt, const.DayDuration * 100)
	self.lifetime_production = self.lifetime_production + amount
	self.daily_production = self.daily_production + amount
	UIColony.funds:ChangeFunding(amount, "Building")
end

function GenerateFundingBuildingBase:DailyUpdate()	
	self.last_day_production = self.daily_production
	self.daily_production = 0
end

function GenerateFundingBuildingBase:AddToCityLabels()
	self.city:AddToLabel("GenerateFundingBuildings", self) 
	Workplace.AddToCityLabels(self)
end

function GenerateFundingBuildingBase:RemoveFromCityLabels()
	self.city:RemoveFromLabel("GenerateFundingBuildings", self)
	Workplace.RemoveFromCityLabels(self)
end

function OnMsg.GatherAllLabels(labels)
	labels.GenerateFundingBuildings = true
end

function OnMsg.NewDay()
	for _, office in ipairs(MainCity.labels.GenerateFundingBuildings) do
		office:DailyUpdate()	
	end
end

function GenerateFundingBuildingBase:GetEstimatedDailyProduction()
	if not self.working then return 0 end
	local total = 0
	local durations = const.DefaultWorkshiftDurations
	for i=1,#durations do
		total = total + self:ModifyValue(self:GetWorkshiftPerformance(i), "performance") * durations[i] * self.FundingPerDay
	end
	local pts = total / (100 * const.HoursPerDay)
	return pts
end

function GenerateFundingBuildingBase:GetLifetimeProduction()
	return self.lifetime_production
end

function GenerateFundingBuildingBase:GetLastDayProduction()
	return self.last_day_production
end

DefineClass.CorporateOfficeBase = {
	__parents = { "ElectricityConsumer", "GenerateFundingBuildingBase"},
}

function CorporateOfficeBase:OnChangeWorkshift(old, new)
	local working = self.working
	if old then
		local workers = self.workers[old]
		local comfort_decline = Min(MulDivRound(g_Consts.WorkInCorporateOfficeComfortDecrease, self.performance, 100), 100*const.Scale.Stat)
		for _, worker in ipairs(workers) do
			if working then
				worker:ChangeComfort(-comfort_decline, "work in corporate office")
			end
			worker:UpdateMorale(worker)
		end
	end
	Workplace.OnChangeWorkshift(self, old, new)
end

