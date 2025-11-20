DefineClass.RareMetalsRefineryBase = {
	__parents = { "OutsideBuildingWithShifts", "ResourceProducer", "ElectricityConsumer" },
	crusher = false,
}

function RareMetalsRefineryBase:GameInit()
	self.crusher= self:GetAttach("RareMetalProcessorCrusher")
	self.force_fx_work_target = self.crusher
end