DefineClass.AutomaticMicroGExtractor = {
	__parents = {"BaseMicroGExtractor", "OutsideBuildingWithShifts"},
}

function AutomaticMicroGExtractor:SetUIWorking(work)
	ShiftsBuilding.SetUIWorking(self,work)
	Mine.SetUIWorking(self, work)
end
