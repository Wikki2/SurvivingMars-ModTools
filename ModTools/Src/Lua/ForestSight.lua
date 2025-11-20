DefineClass.ForestSight = {
	__parents = { "SafariSight" },
	sight_name = T(12719, "Forest"),
	sight_category = "Additional Buildings",
	sight_satisfaction = 3,
}

function ForestSight:GetVisibleSize()
	--	ForestSight is currently not instanced in an actual position
	-- So doesn't have a radius
	return 0
end

function CanSeeForest(map, observation_pt, sight_range)
	local trees = map:MapGet(observation_pt, "hex", sight_range, "VegetationTree")
	local trees_in_forest = 10
	return #trees > trees_in_forest
end