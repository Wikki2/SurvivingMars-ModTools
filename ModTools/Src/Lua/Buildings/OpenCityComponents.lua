DefineClass.OpenCityComponent = {
	__parents = { "ComponentAttach", "AutoAttachObject" },
	
	require_neighbour_class = false,
	require_neighbour = false,
}

function OpenCityComponent:GetNeighbours()
	local neighbours = { }
	return neighbours
end

----

DefineClass.OpenCityComponentRequired = {
	__parents = { "OpenCityComponent" },
}

DefineClass.OpenCityComponentInterior = {
	__parents = { "OpenCityComponent" },
	
	require_neighbour_class = "OpenCityComponentRoad",
	require_neighbour = "all",
}

DefineClass.OpenCityComponentRoad = {
	__parents = { "OpenCityComponent" },
	
	require_neighbour_class = "OpenCityComponentInterior",
	require_neighbour = "any",
}

DefineClass.OpenCityComponentCrossroad = {
	__parents = { "OpenCityComponentRoad" },
	
	require_neighbour_class = "OpenCityComponentRoad",
	require_neighbour = "any",
}

DefineClass.OpenCityComponentEdgeCrossroad = {
	__parents = { "OpenCityComponentCrossroad" },
}
