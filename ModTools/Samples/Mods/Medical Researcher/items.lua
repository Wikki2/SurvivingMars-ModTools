return {
PlaceObj('ModItemCode', {
	'name', "MedicalResearcher",
	'FileName', "Code/MedicalResearcher.lua",
}),
PlaceObj('ModItemCommanderProfilePreset', {
	SortKey = 1000000,
	challenge_mod = 20,
	display_name = T(634000758109, --[[ModItemCommanderProfilePreset Default MedicalResearcher display_name]] "Medical Researcher"),
	effect = T(954061905133, --[[ModItemCommanderProfilePreset Default MedicalResearcher effect]] "- Medical buildings generate small amounts of research (based on their performance)<newline>- Bonus tech: <em>Microgravity Medicine</em> (unlocks a new Spire building)"),
	filter = function () return true end,
	group = "Default",
	id = "MedicalResearcher",
	name = "MedicalResearcher",
	PlaceObj('Effect_GrantTech', {
		Field = "Biotech",
		Research = "MicrogravityMedicine",
	}),
}),
PlaceObj('ModItemDecalEntity', {
	'name', "MedResLogoDecal",
	'entity_name', "MedResLogoDecal",
	'filename', "med_res_logo_decal.png",
}),
PlaceObj('ModItemMissionLogoPreset', {
	SortKey = 100000,
	decal_entity = "MedResLogoDecal",
	display_name = T(521539520796, --[[ModItemMissionLogoPreset MedResLogo display_name]] "Medical Researcher"),
	entity_name = "MedResLogoDecal",
	filter = function () return true end,
	group = "Default",
	id = "MedResLogo",
	image = "UI/MedResLogoUI.tga",
}),
}
