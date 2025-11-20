DefineClass.LawOfficeBase = {
	__parents = { "Workplace" },
	modifier_funding_id = false,
	modifier_rp_id = false,
	
	law_prepare_progress = 0,
	law_prepare_full_bar = 3 * const.DayDuration,
}

function LawOfficeBase:Init()
	self.modifier_funding_id = {}
	self.modifier_rp_id = {}
end

function LawOfficeBase:UpdatePerformance()
	local old_performance = self.performance
	Workplace.UpdatePerformance(self)
	local performance = self.performance
	if performance ~= old_performance then
		UIColony.city_labels:SetLabelModifier("Consts", self.modifier_funding_id, nil)
		UIColony.city_labels:SetLabelModifier("Consts", self.modifier_funding_id, Modifier:new{
			prop = "LawUpkeepFundingModifier",
			amount = 0,
			percent = MulDivRound(MissionSponsors.AssemblyOfPlanets.param2, performance, 100),
			id = self.modifier_funding_id,
		})
		UIColony.city_labels:SetLabelModifier("Consts", self.modifier_rp_id, nil)
		UIColony.city_labels:SetLabelModifier("Consts", self.modifier_rp_id, Modifier:new{
			prop = "LawUpkeepRPModifier",
			amount = 0,
			percent = MulDivRound(MissionSponsors.AssemblyOfPlanets.param3, performance, 100),
			id = self.modifier_rp_id,
		})
	end
end

function LawOfficeBase:Done()
	UIColony.city_labels:SetLabelModifier("Consts", self.modifier_funding_id, nil)
	UIColony.city_labels:SetLabelModifier("Consts", self.modifier_rp_id, nil)
end

function LawOfficeBase:BuildingUpdate(delta, day, hour)
	local progress_points = MulDivRound(delta, self.performance, 100)
	
	local law_prepare_full_bar = self.law_prepare_full_bar
	self.law_prepare_progress = self.law_prepare_progress + progress_points
	if self.law_prepare_progress > law_prepare_full_bar then
		local visible_policies = {}
		for _, category in ipairs(g_Legislature:RecalcPoliciesState()) do
			for _, policy in ipairs(category) do
				if policy.state == "visible" and not g_Legislature:IsPolicyPrepared(policy.preset.id) then
					visible_policies[#visible_policies+1] = policy.preset.id
				end
			end
		end
		if next(visible_policies) then
			g_Legislature:PreparePolicy(table.rand(visible_policies))
			self.law_prepare_progress = self.law_prepare_progress - law_prepare_full_bar
		end
	end
end

function LawOfficeBase:GetLawPrepareProgress()
	return Min(100, MulDivRound(self.law_prepare_progress, 100, self.law_prepare_full_bar))
end

