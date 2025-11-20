if config.Mods then

DefineModItemPreset("TechPreset", {
	group = "Breakthroughs",
	EditorName = "Technology",	
	GedEditor = false,
})

function ModItemTechPreset:TestModItem(ged)
	if not UICity then return end
	RebuildTechRequirements()
	UIColony:AddTech(self.id, self.cost, self.group)
	UIColony:SetTechResearched(self.id)
end

DefineModItemPreset("TechFieldPreset", {
	EditorName = "TechField",
	GedEditor = false,
})

end