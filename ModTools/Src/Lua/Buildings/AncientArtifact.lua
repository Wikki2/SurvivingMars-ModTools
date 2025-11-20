DefineClass.AncientArtifactBase = {
	__parents = { 
		"UndergroundWonder",
	},
	display_icon = "UI/IconsRemaster/Buildings/wonder_ancient_artifact.tga",
}

function AncientArtifactBase:GameInit()
	self:SetWorking(false)
	self:SetDepositionType("Materials/TerrainUnderground_Sand_02_mesh.sub_0.mtljson")
	self:SetDepositionScale(10)
	self:SetDepositionAxis(point(0, 0, 127))
	self:SetDepositionFadeStart(65)
	self:SetDepositionFadeEnd(88)
	self:SetDepositionFadeCurve(10)
	self:SetDepositionAlphaStart(100)
	self:SetDepositionAlphaEnd(97)
end

function AncientArtifactBase:OnSetWorking(working)
	Building.OnSetWorking(self, working)
end