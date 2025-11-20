DefineClass.BottomlessPitBase = {
	__parents = {
		"UndergroundWonder",
	},
	display_icon = "UI/IconsRemaster/Buildings/wonder_bottomless_pit.tga",
}

function BottomlessPitBase:GameInit()
	self:SetDepositionType("Materials/TerrainUnderground_Sand_02_mesh.sub_0.mtljson")
	self:SetDepositionScale(10)
	self:SetDepositionAxis(point(0, 0, 127))
	self:SetDepositionFadeStart(35)
	self:SetDepositionFadeEnd(100)
	self:SetDepositionFadeCurve(100)
	self:SetDepositionAlphaStart(100)
	self:SetDepositionAlphaEnd(95)
end

function RemoveRockFromDumpingSites(dumping_sites, waste_rock_requested)
	local rock_to_remove = waste_rock_requested
	for _, dumping_site in ipairs (dumping_sites) do
		local dumping_site_stored = dumping_site:GetStored_WasteRock()
		local rock_available = Min(dumping_site_stored, rock_to_remove)
		dumping_site:AddDepotResource(-rock_available, "WasteRock")
		rock_to_remove = rock_to_remove - rock_available
		if rock_to_remove <= 0 then return end
	end
end