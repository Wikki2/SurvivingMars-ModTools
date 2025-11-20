DefineClass.ElectrolyzerBase =
{
	__parents = { "OutsideBuildingWithShifts", "ElectricityConsumer", "AirProducer", "WaterConsumer" },
	
	track_multiple_hit_moments_in_work_state = true,
	air_consumption = 0,
}

function ElectrolyzerBase:GetEntityNameForPipeConnections(grid_skin_name)
	return grid_skin_name ~= "Default" and "Moxie" .. grid_skin_name or "Moxie"
end

function ElectrolyzerBase:CreateLifeSupportElements()
	AirProducer.CreateLifeSupportElements(self)
	WaterConsumer.CreateLifeSupportElements(self)
end

function ElectrolyzerBase:SetPriority(priority)
	OutsideBuildingWithShifts.SetPriority(self, priority)
	WaterConsumer.SetPriority(self, priority)
	AirProducer.SetPriority(self, priority)
	ElectricityConsumer.SetPriority(self, priority)
end

function ElectrolyzerBase:GetWorkNotPossibleReason()
	return WaterConsumer.GetWorkNotPossibleReason(self) or ElectricityConsumer.GetWorkNotPossibleReason(self)
end

-- Same as both parents, but may conflict
function ElectrolyzerBase:MoveInside(dome)
	return LifeSupportGridObject.MoveInside(self, dome)
end

function ElectrolyzerBase:OnModifiableValueChanged(prop)
	AirProducer.OnModifiableValueChanged(self, prop)
	WaterConsumer.OnModifiableValueChanged(self, prop)
end

function ElectrolyzerBase:ShouldShowNotConnectedToLifeSupportGridSign()
	return WaterConsumer.ShouldShowNotConnectedToLifeSupportGridSign(self) or 
		AirProducer.ShouldShowNotConnectedToLifeSupportGridSign(self)
end
