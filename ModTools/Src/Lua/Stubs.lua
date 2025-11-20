DefineClass("ToxicPoolDecal", "Object")
DefineClass("ToxicPool")

DefineClass("RCConstructor")
DefineClass("RCDriller")
DefineClass("RCHarvester")
DefineClass("RCSensor")
DefineClass("RCSolar")
DefineClass("RCTerraformer")

DefineClass("CaveInRubble")

if FirstLoad then
	OpenAirBuildings = false -- Deprecated in favor of GetOpenAirBuildings(...)
	BreathableAtmosphere = false -- Deprecated in favor of GetAtmosphereBreathable(...)
	ColdWavesDisabled = false
	DustStormsDisabled = false
	MeteorStormsDisabled = false
end

function GetAtmosphereBreathable(map)
	return false
end

MsgObjCleanup = empty_func