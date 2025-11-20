DefineClass.UndergroundWonder = {
	__parents = {
		"Building",
		"BuildingRevealDarkness",
		"SpawnsAnomalyOnCityInit",
		"Deposition", 
		"Object", 
		"ExplorableObject",
	},
	flags = {
		efSelectable = false,
		efApplyToGrids = true,
		efCollision = true,
		efWalkable = false,
	},
	maintenance_resource_type = "no_maintenance",
	count_as_building = false,
	is_complete = false,
	anomaly_rare = true,
	-- !!!
	CustomDataType = "UndergroundWonder"
}

const.BuriedWonders = { "AncientArtifact", "CaveOfWonders", "BottomlessPit", "JumboCave" }

function UndergroundWonder:CanGetDamagedBy(object)
	return false
end

function UndergroundWonder:CanReveal()
	return self:IsRevealed(self)
end

function UndergroundWonder:CompleteSequence(value)
	self.is_complete = value
	Msg("BuriedWonderSequenceDone", self)
end

function UndergroundWonder:IsSequenceComplete()
	return self.is_complete
end
