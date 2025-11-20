DefineClass.JumperShuttleHubBase = {
	__parents = { "ShuttleHubBase", },
	shuttle_class = "JumperShuttle",
}

function OnMsg.BuildTechRequirements()
	local requirements = BuildingTechRequirements.JumperShuttleHub or {}
	BuildingTechRequirements.JumperShuttleHub = requirements
	requirements[#requirements + 1] = { tech = "CO2JetPropulsion" }
end