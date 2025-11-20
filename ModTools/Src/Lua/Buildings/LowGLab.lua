DefineClass.LowGLabBase = {
	__parents = { "ResearchBuilding" },
}
GameVar("g_FirstWorkingLowGLab", false)

function LowGLabBase:OnSetWorking()
	if not g_FirstWorkingLowGLab and self.working then
		g_FirstWorkingLowGLab = true
		BoostTechField("Physics", 20)
		BoostTechField("Biotech", 20)
	end
end

function LowGLabBase:GetSelectionRadiusScale()
	return 12
end

function OnMsg.GatherFXActors(list)
	list[#list + 1] = "LowGLab"
end
