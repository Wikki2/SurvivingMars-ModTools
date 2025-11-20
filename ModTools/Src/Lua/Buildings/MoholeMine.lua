DefineClass.MoholeMineBase = {
	__parents = { "ResourceProducer", "BaseHeater", "Building", "ElectricityConsumer", "OutsideBuildingWithShifts" },
	
	exploitation_resource = "Metals",
	heat = 2*const.MaxHeat,
	
	additional_stockpile_params3 = {
		apply_to_grids = false, 
		has_platform = true,
		snap_to_grid = false,
		priority = 2,
		additional_supply_flags = const.rfSpecialDemandPairing
	},
	
	use_shape_selection = false,
}

function MoholeMineBase:GetHeatRange()
	return const.MoholeMineHeatRadius * 10 * guim
end

function MoholeMineBase:GetHeatBorder()
	return const.SubsurfaceHeaterFrameRange
end

function MoholeMineBase:GetSelectionRadiusScale()
	return const.MoholeMineHeatRadius
end

function MoholeMineBase:GetDepositGrade()
	return "Average"
end

function OnMsg.GatherFXActors(list)
	list[#list + 1] = "MoholeMine"
end

function OnMsg.GatherFXTargets(list)
	list[#list + 1] = "MoholeMine"
end
