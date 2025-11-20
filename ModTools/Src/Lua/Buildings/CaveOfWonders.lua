DefineClass.CaveOfWondersBase = {
	__parents = {
		"UndergroundWonder",
	},
	display_icon = "UI/IconsRemaster/Buildings/wonder_cave_wonder.tga",
}

function CaveOfWondersBase:GameInit()
	self:SetDepositionType("Materials/TerrainUnderground_Sand_02_mesh.sub_0.mtljson")
	self:SetDepositionScale(10)
	self:SetDepositionAxis(point(0, 0, 127))
	self:SetDepositionFadeStart(65)
	self:SetDepositionFadeEnd(88)
	self:SetDepositionFadeCurve(10)
	self:SetDepositionAlphaStart(100)
	self:SetDepositionAlphaEnd(97)
end

function CaveOfWondersBase:GetColonistCountInNearbyDomes(range)
	local colonist_count = 0
	for _, dome in ipairs(self.city.labels.Dome) do
		if dome then
			local dist = self:GetPos() - dome:GetPos()
			if dist:Len() < range then
				colonist_count = colonist_count + #dome.labels.Colonist
			end
		end
	end
	return colonist_count
end
