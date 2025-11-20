DefineClass.JumboCaveBase = {
	__parents = { "UndergroundWonder" },
	flags = { gofAlwaysRenderable = true },
	display_icon = "UI/IconsRemaster/Buildings/wonder_jumbo_cave.tga",
}

function JumboCaveBase:GameInit()
	self:SetDepositionType("Materials/TerrainUnderground_Sand_02_mesh.sub_0.mtljson")
	self:SetDepositionScale(10)
	self:SetDepositionAxis(point(0, 0, 127))
	self:SetDepositionFadeStart(67)
	self:SetDepositionFadeEnd(87)
	self:SetDepositionFadeCurve(20)
	self:SetDepositionAlphaStart(100)
	self:SetDepositionAlphaEnd(84)
end

local jumbo_cave_upgrades = {
	"Arcology_JumboCave",
	"CloningVats_JumboCave",
	"HangingGardens_JumboCave",
	"MedicalCenter_JumboCave",
	"NetworkNode_JumboCave",
	"Sanatorium_JumboCave",
	"WaterReclamationSystem_JumboCave"
}

function IsJumboCaveUpgrade(id)
	return table.find(jumbo_cave_upgrades, id)
end


DefineClass.JumboCaveReinforcementStructureBase = {
	__parents = { "Building" },
	flags = { gofAlwaysRenderable = true },
}
