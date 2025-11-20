DefineClass.Factory = {
	__parents = { "ResourceProducer", "ElectricityConsumer", "Workplace",},
}

DefineClass.ElectronicsFactoryBase = {
	__parents = { "Factory" },
	resource_produced1 = "Electronics",
}

function ElectronicsFactoryBase.OnCalcProduction_Electronics(producer, amount_to_produce)
	return MulDivRound(producer.parent.performance, amount_to_produce, 100)
end

DefineClass.MachinePartsFactoryBase = {
	__parents = { "Factory" },
	resource_produced1 = "MachineParts",
}

function MachinePartsFactoryBase.OnCalcProduction_MachineParts(producer, amount_to_produce)
	return MulDivRound(producer.parent.performance, amount_to_produce, 100)
end

DefineClass.PolymerPlantBase = {
	__parents = { "Factory", "LifeSupportConsumer"},

	properties = {
		{ template = true, category = "Consumption",   name = T(681, "Water"),                   id = "water_consumption",       editor = "number", default = 5000,   scale = const.ResourceScale, read_only = false, modifiable = true, min = 0, },
		{ template = true, category = "Consumption",   name = T(682, "Oxygen"),                     id = "air_consumption",         editor = "number", default = 0,      scale = const.ResourceScale, read_only = true , modifiable = true, min = 0, },
		{ template = true, category = "Consumption",   name = T(683, "Power Consumption"), id = "electricity_consumption", editor = "number", default = 1000,   modifiable = true, min = 0, },
	},
	
	resource_produced1 = "Polymers",
	stockpile_spots1 = { "Resourcepile" },
}

function PolymerPlantBase.OnCalcProduction_Polymers(producer, amount_to_produce)
	return MulDivRound(producer.parent.performance, amount_to_produce, 100)
end
