DefineClass.MartianUniversityBase = {
	__parents = { "ElectricityConsumer", "TrainingBuilding", "InteriorAmbientLife" },
	properties = {	
		{ template = true, id = "specialization", name = T(668, "Gain specialization"),  default = "auto", category = "University", editor = "combo",  items = GetColonistSpecializationCombo(false, "auto")},
	},

	training_policy = "auto train",
	training_type = "specialization",
	trained_specialists = false,
}

function MartianUniversityBase:Init()	
	self.trained_specialists = {}
end

function MartianUniversityBase:SetTrainedSpecialization(specialization, broadcast)
	if broadcast then
		BroadcastAction(self, "SetTrainedSpecialization", specialization)
		return
	end
	self.specialization = specialization
end

function MartianUniversityBase:OnTrainingCompleted(unit)	
	local specialization = self.specialization
	if specialization == "auto" then
		local most = GetMostNeededSpecialistAround(unit.dome)
		specialization = most or table.interaction_rand(ColonistSpecializationList, "specialization")
	end
	unit:AddTrait(specialization)
	Msg("ColonistGraduated", unit, self)
	unit.training_points[self.training_type] = nil
	if not self.trained_specialists then
		self.trained_specialists = {}
	end	
	self.trained_specialists[specialization] = (self.trained_specialists[specialization] or 0) + 1
	if not next(unit.training_points) then
		unit.training_points = false
	end
	self:FireWorker(unit)
end

function MartianUniversityBase:GetEstimatedGraduatesNextDay()
	if not self.working then return 0 end
	local training_type = self.training_type
	local gain_point = self.gain_point
	local martianborn_adaptability = self.city.colony:IsTechResearched("MartianbornAdaptability") and TechDef.MartianbornAdaptability.param1
	local count = 0
	local target_points = self.evaluation_points
	for shift = 1, self.max_shifts do
		for _, colonist in ipairs(self.visitors[shift]) do
			local cur_points = colonist.training_points and colonist.training_points[self.training_type] or 0
			local unit_gain_point = gain_point + MulDivRound(colonist.performance, gain_point, 100)
			if martianborn_adaptability and colonist.traits.Martianborn then
				unit_gain_point = unit_gain_point + MulDivRound(martianborn_adaptability, gain_point, 100)
			end
			if cur_points + unit_gain_point > target_points then
				count = count + 1
			end
		end
	end
	return count
end

function MartianUniversityBase:CanTrain(unit)
	if not unit.traits.none or unit.traits.Tourist or unit.traits.Senior and not g_SeniorsCanWork then
		return
	end
	if not TrainingBuilding.CanTrain(self, unit) then
		return false
	end

	if self.training_policy == "train as needed" then
		local needed = GetNeededSpecialistAround(self.parent_dome)
		local trainees = 0
		for _, shift in ipairs(self.visitors) do
			trainees = trainees + #shift
		end

		if self.specialization ~= "auto" then
			if trainees >= needed[self.specialization] then
				-- no need of this spec exactly
				return false
			end
		else
			local total_count = 0
			for _, count in pairs(needed) do
				total_count = total_count + count
			end
			if trainees >= total_count then
				-- currently training more than needed
				return false
			end
		end
	end
	
	return true
end

function MartianUniversityBase:GetSpecialization()
	local spec = self.specialization
	return spec == "auto" and T(669, "Auto") or GetSpecialization(spec).display_name_plural
end

function MartianUniversityBase:GetNeededSpecializations()
	local needed = GetNeededSpecialistAround(self.parent_dome)
	local items = {}
	for i, spec in ipairs(ColonistSpecializationList) do
		items[#items + 1] = T{532, "<specialists><right><count>", 
			specialists = GetSpecialization(spec).display_name_plural, 
			count = needed[spec] or 0}
	end
	return table.concat(items, "<newline><left>")
end

function MartianUniversityBase:GetTrainedRollover()
	local texts = {}
	texts[#texts+1] = T(241, "Students will be trained to receive the selected specialization or to automatically get specializations desired in your colony.")
	texts[#texts+1] = Untranslated("")
	for i, spec in ipairs(ColonistSpecializationList) do
		local trained = self.trained_specialists[spec]
		if trained then
			local spec_info = GetSpecialization(spec)
			texts[#texts +1] = T{7948, "<specialist><right><count>",specialist = spec_info.display_name_plural, count = trained}
		end
	end	
	return table.concat(texts, "<newline><left>")
end

function MartianUniversityBase:SetTrainPolicy(policy, broadcast)
	if broadcast then
		for _, uni in ipairs(self.city.labels.MartianUniversity) do
			if uni.training_policy ~= policy and self:GetUIInteractionState() then
				uni.training_policy = policy
				ObjModified(uni)
			end
		end
	else
		self.training_policy = policy
	end
end

function MartianUniversityBase:CycleTrainPolicy(broadcast)
	local policy = (self.training_policy == "auto train") and "train as needed" or "auto train"
	self:SetTrainPolicy(policy, broadcast)
end

function GetNeededSpecialistAround(dome, for_specialization)
	local city = dome and dome.city or UICity

	local needed_specialist = {}
	for i, building in ipairs(city.labels.Workplace) do
		local spec = building.specialist
		if (not for_specialization or for_specialization==spec) 
		    and spec ~= "none" 
			 and not building.destroyed 
			 and not building.demolishing 
			 and not building.bulldozed 
		then
			local count = 0
			if building.active_shift>0 then
				count = building.max_workers - (building.closed_workplaces[building.active_shift] or 0)
			else
				local max = building.max_workers
				for i = 1, building.max_shifts do
					count = count + Max(0, max - (building.closed_workplaces[i] or 0))
				end
			end	
			needed_specialist[spec] = (needed_specialist[spec] or 0) + count			
		end
	end
	local list = for_specialization and {for_specialization} or ColonistSpecializationList
	for _, spec in ipairs(list) do
		local specs_count = 0
		local specs = city.labels[spec] or empty_table
		for _, colonist in ipairs(specs) do
			if colonist:CanWork() then
				specs_count = specs_count + 1
			end
		end
		needed_specialist[spec] =  Max(0,(needed_specialist[spec] or 0) - specs_count)
	end
	if for_specialization then 
		return needed_specialist[for_specialization] or 0
	else	
		return needed_specialist
	end	
end

function GetMostNeededSpecialistAround(dome)
	local best_v, best_s = 0
	local needed = GetNeededSpecialistAround(dome) or empty_table
	for spec, count in pairs(needed) do
		if count > best_v then
			best_s = spec
			best_v = count
		end
	end
	return best_s
end