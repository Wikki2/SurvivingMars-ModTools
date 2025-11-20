DefineClass.BaseMicroGExtractor = {
	__parents = {"Mine", "DustGenerator", "SubsurfaceDepositConstructionRevealer"},
	building_update_time = const.HourDuration/4,
	properties = {
		{ template = true, category = "Deposit Requirements", name = T(13698, "Expected exploitation resources"), id = "expected_exploitation_resources", editor = "prop_table", default = {}, help = "The type of resources this extractor can exploit"},
	},

	additional_stockpile_params2 = {
		apply_to_grids = false,
		has_platform = true,
		snap_to_grid = false,
		priority = 2,
		additional_supply_flags = const.rfSpecialDemandPairing
	},
}

local function BaseMicroGExtractorDepositFilterCb(deposit, exploiter)
	return table.find(exploiter.expected_exploitation_resources, deposit.resource)
end

function BaseMicroGExtractor:GatherNearbyDeposits()
	BuildingDepositExploiterComponent.GatherNearbyDeposits(self, BaseMicroGExtractorDepositFilterCb)
end

function BaseMicroGExtractor:CanExploitResource(deposit)
	return BaseMicroGExtractorDepositFilterCb(deposit, self)
end

function BaseMicroGExtractor:GatherConstructionStatuses(statuses)
	BuildingDepositExploiterComponent.GatherConstructionStatuses(self, statuses)
	if #self.nearby_deposits > 0 then
		local amounts = {}
		local grades = {}
		for _, deposit in ipairs(self.nearby_deposits) do
			if self:CanExploitResource(deposit) then
				amounts[deposit.resource] = (amounts[deposit.resource] or 0) + deposit.amount
				grades[deposit.resource] = Max(grades[deposit.resource] or 1, table.find(DepositGradesTable, deposit.grade) or 1)
			end
		end
		
		for res, amount in pairs(amounts) do
			local status = table.copy(ConstructionStatus.DepositInfo)
			local grade = grades[res]
			grade = DepositGradesTable[grade] -- index to name
			grade = DepositGradeToDisplayName[grade] -- name to display name
			status.text = T{status.text, {resource = FormatResource(empty_table, amount, res), grade = grade, col = ConstructionStatusColors.info.color_tag}}
			statuses[#statuses + 1] = status
		end
	end
end

function BaseMicroGExtractor:ConnectToDeposit()
	self:GatherNearbyDeposits(BaseMicroGExtractorDepositFilterCb)
	if #self.nearby_deposits > 0 then
		local deposit_resource = self.nearby_deposits[1].resource
		self.subsurface_deposit_class = "SubsurfaceDeposit" .. deposit_resource
		self.exploitation_resource = deposit_resource
		self.producers[1]:ChangeResourceProduced(deposit_resource)
		return true
	end
end

function BaseMicroGExtractor:GameInit()
	self:ConnectToDeposit()
end

function BaseMicroGExtractor:OnDepositDepleted(deposit)
	if not self:ConnectToDeposit() then
		Mine.OnDepositDepleted(self,deposit)
	end
end

function BaseMicroGExtractor:SetUIWorking(work)
	ShiftsBuilding.SetUIWorking(self,work)
	Mine.SetUIWorking(self, work)
end

function BaseMicroGExtractor:OnChangeActiveDeposit()
	self:ConnectToDeposit()
	Mine.OnChangeActiveDeposit(self)
end

function BaseMicroGExtractor.OnProduce_Any(producer, amount_to_produce)
	amount_to_produce = producer.parent:ExtractResource(amount_to_produce)
	return amount_to_produce
end

function BaseMicroGExtractor.GetPredictedDailyProduction_PreciousMinerals(producer)
	local deposit_multiplier = producer.parent:GetCurrentDepositQualityMultiplier(producer)
	return MulDivRound(SingleResourceProducer.GetPredictedDailyProduction(producer), deposit_multiplier, 100)
end

BaseMicroGExtractor.OnProduce_Metals = BaseMicroGExtractor.OnProduce_Any
BaseMicroGExtractor.OnProduce_PreciousMetals = BaseMicroGExtractor.OnProduce_Any
BaseMicroGExtractor.OnProduce_PreciousMinerals = BaseMicroGExtractor.OnProduce_Any

DefineClass.MicroGExtractorWorkplace =
{
	__parents = {"BaseMicroGExtractor", "Workplace"},
	SetUIWorking = BaseMicroGExtractor.SetUIWorking,
}

function MicroGExtractorWorkplace:GatherConstructionStatuses(statuses)
	Mine.GatherConstructionStatuses(self, statuses)
	if g_ExtractorAIResearched then
		--skip workplace nearby workers check
		Building.GatherConstructionStatuses(self, statuses)
	else
		Workplace.GatherConstructionStatuses(self, statuses)
	end
end

DefineClass.MicroGExtractorBase =
{
	__parents = {"MicroGExtractorWorkplace"},
	track_multiple_hit_moments_in_work_state = {"hit-moment1", "hit-moment2", "hit-moment3"},
}