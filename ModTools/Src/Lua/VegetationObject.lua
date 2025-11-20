DefineClass.VegetationObject = {
	__parents = { "CObject" },
	flags = { efSelectable = false, efCollision = true },
}

DefineClass.VegetationBillboardObject = {
	__parents = { "VegetationObject", "BillboardObject" },
}


DefineClass.VegetationGrass_01 = {
	__parents = { "VegetationObject" },
	entity = "GrassArm_01",
}

DefineClass.VegetationGrass_02 = {
	__parents = { "VegetationObject" },
	entity = "GrassArm_02",
}

DefineClass.VegetationTree = {
	__parents = { "VegetationBillboardObject" },
}

DefineClass.VegetationTree_01 = {
	__parents = { "VegetationTree" },
	entity = "TreeArm_01",
}

DefineClass.VegetationTree_02 = {
	__parents = { "VegetationTree" },
	entity = "TreeArm_02",
}

DefineClass.VegetationTree_03 = {
	__parents = { "VegetationTree" },
	entity = "TreeArm_03",
}

DefineClass.VegetationTree_04 = {
	__parents = { "VegetationTree" },
	entity = "TreeArm_04",
}

DefineClass.VegetationBush_01 = {
	__parents = { "VegetationBillboardObject" },
	entity = "BushArm_01",
}

DefineClass.VegetationBush_02 = {
	__parents = { "VegetationBillboardObject" },
	entity = "BushArm_02",
}

DefineClass.VegetationBush_03 = {
	__parents = { "VegetationBillboardObject" },
	entity = "BushArm_03",
}

DefineClass.VegetationHerbs = {
	__parents = { "VegetationObject" },
	entity = "CropHerbsArm",
}

DefineClass.VegetationPotatoes = {
	__parents = { "VegetationObject" },
	entity = "CropPotatoesArm",
}

DefineClass.VegetationRapeseed = {
	__parents = { "VegetationObject" },
	entity = "CropRapeSeedsArm",
}

DefineClass.VegetationSpinach = {
	__parents = { "VegetationObject" },
	entity = "CropSpinachArm",
}

DefineClass.VegetationWheat = {
	__parents = { "VegetationObject" },
	entity = "CropWheatArm",
}

function GetVegetationClasses()
	return ClassDescendantsList("VegetationObject", nil, "")
end
