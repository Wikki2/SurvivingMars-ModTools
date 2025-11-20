----------------------------------------------------------------------------------------------------------------------------------------------------
DefineClass.SanatoriumBase = {
	__parents = {"ElectricityConsumer", "TrainingBuilding"},
	properties = {	
	},
	training_type = "curing",
	max_traits = 3,
	total_cured = 0,
}

for i=1, SanatoriumBase.max_traits do
	table.insert(SanatoriumBase.properties, { template = true, id = "trait"..i, name = T{724, "Cure trait <idx>", idx = i},  default = false, category = "Sanatorium", editor = "combo", items = SanatoriumTraitsCombo})
end

function SanatoriumBase:OnTrainingCompleted(unit)	
	-- cure trait
	local traits = {}
	local curable_traits = self:GetSanatoriumTraits()
	for i=1, self.max_traits do
		local id = self["trait"..i]
		if id == "auto" then
			for _, trait_id in ipairs(curable_traits) do
				if unit.traits[trait_id] then
					traits[#traits + 1] = trait_id
				end
			end
		elseif unit.traits[id] then
			traits[#traits + 1] = id
		end
	end
	local rand = 1 + self:Random(#traits)
	local remove_trait = traits[rand]
	unit:RemoveTrait(remove_trait)
	local add_trait
	if self:HasUpgrade("Sanatorium_BehavioralMelding") then
		add_trait = GetRandomTrait(unit.traits, {}, {}, "Positive")	
		unit:AddTrait(add_trait)
	end
	
	-- fire worker
	unit.training_points[self.training_type] = nil
	if not next(unit.training_points) then
		unit.training_points = false
	end
	self:FireWorker(unit)
	self.total_cured = self.total_cured + 1
	Msg("ColonistCured", unit, self, remove_trait, add_trait)
end

function SanatoriumBase:CanTrain(unit)
	if unit.traits.Tourist or not TrainingBuilding.CanTrain(self, unit) then
		return false
	end
	local traits = unit.traits
	local curable_traits = self:GetSanatoriumTraits()
	for k = 1, self.max_traits do
		local id = self["trait"..k]
		if id == "auto" then
			for _, trait_id in ipairs(curable_traits) do
				if unit.traits[trait_id] then
					return true
				end
			end
		elseif traits[ id ] then
			return true
		end
	end
	return false
end

function SanatoriumBase:UpdateVisitors()
	for _, visitors in ipairs(self.visitors) do
		for j = #visitors, 1, -1 do
			local visitor = visitors[j]
			if not self:CanTrain(visitor) then
				self:FireWorker(visitor)
			end
		end
	end
end

function SanatoriumBase:SetTrait(idx, traitname, broadcast)
	if broadcast then
		BroadcastAction(self, "SetTrait", idx, traitname)
		return
	end
	if traitname~= self.trait1 and traitname~= self.trait2 and traitname~= self.trait3 then
		self["trait"..idx] = traitname
	end
	self:UpdateVisitors()
	ObjModified(self)
end


function SanatoriumBase:OnUpgradeToggled(upgrade_id, new_state)
	if upgrade_id == "Sanatorium_JumboCave" then
		if not new_state then
			local not_selected_traits = table.copy(g_SanatoriumTraits)
            for i=1, self.max_traits do
                table.remove_value(not_selected_traits, self["trait"..i])
            end
			local rand = self:Random(#not_selected_traits)
            for i=1, self.max_traits do
                if self["trait"..i] == "Renegade" then
                    self["trait"..i] = not_selected_traits[rand]
                end
            end
		end
	end
end

function SanatoriumBase:GetSanatoriumTraits()
	local ret
	if self:IsUpgradeOn("Sanatorium_JumboCave") or ActiveLaws.Policy_Renegades_Reform then
		ret = ret or table.copy(g_SanatoriumTraits)
		ret[#ret+1] = "Renegade"
	end
	return ret or g_SanatoriumTraits
end