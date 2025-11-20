DefineClass.ArcologyBase =
{
	__parents = { "ElectricityConsumer", "SpireBase", "Residence" },
}

function ArcologyBase:OnSkinChanged(skin, palette)
	local frame = self:GetAttach("SpireFrame")
	if frame:GetEntity() == "ArcologyCP3Frame" and self.working then
		PlayFX("Working", "end", frame)
	end
	SpireBase.OnSkinChanged(self, skin, palette)
	frame = self:GetAttach("SpireFrame")
	if frame:GetEntity() == "ArcologyCP3Frame" and self.working then
		PlayFX("Working", "start", frame)
	end
end

function ArcologyBase:OnSetWorking(working)
	Building.OnSetWorking(self, working)
	local frame = self:GetAttach("SpireFrame")
	if frame:GetEntity() == "ArcologyCP3Frame" then
		if working then
			PlayFX("Working", "start", frame)		
		else
			PlayFX("Working", "end", frame)
		end
	end
end

function ArcologyBase:BuildingUpdate()
	self:ApplyHiveMindBonus()
end

function ArcologyBase:GetHiveMindBonus()
	local traits = {}
	local trait_defs = TraitPresets
	for _, unit in ipairs(self.colonists) do
		for trait_id in pairs(unit.traits) do
			if trait_id ~= "none" then
				local trait_def = trait_defs[trait_id]
				local cat = trait_def and trait_def.group
				if cat == "Positive" or cat == "Specialization" then
					traits[trait_id] = true
				end
			end
		end
	end
	return table.count(traits)
end

function ArcologyBase:ApplyHiveMindBonus()
	if not self.city.colony:IsTechResearched("HiveMind") then
		return
	end
	local bonus = self:GetHiveMindBonus()
	local display_name = TechDef["HiveMind"].display_name
	for _, unit in ipairs(self.colonists) do
		unit:SetModifier("performance", "hive mind", bonus, 0, T(8570, "<green>Hive Mind <FormatSignInt(amount)></green>"))
	end
end

function ArcologyBase:AddResident(unit)
	Residence.AddResident(self, unit)
	self:Notify("ApplyHiveMindBonus")
end

function ArcologyBase:RemoveResident(unit)
	Residence.RemoveResident(self, unit)
	unit:SetModifier("performance", "hive mind", 0, 0)
	self:Notify("ApplyHiveMindBonus")
end