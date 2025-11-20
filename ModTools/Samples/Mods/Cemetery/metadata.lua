return PlaceObj('ModDef', {
	'title', "Cemetery: Relaunched",
	'description', "Adds a new building - Cemetery.\nPenalties suffered by colonists' deaths are reduced while there is a cemetery built.\nNewborn colonists gain positive traits from burried colonists.",
	'short_description', "A cemetery for unfortunate colonists.",
	'image', "Mod/yVELLlG/SteamPreviewImage.png",
	'external_links', {
		"https://www.youtube.com/@paradoxinteractive",
	},
	'last_changes', "Bump version",
	'id', "yVELLlG",
	'author', "Haemimont Games",
	'version', 288,
	'lua_revision', 350453,
	'saved_with_revision', 377525,
	'entities', {
		"Cemetery",
		"CemeteryGrave_01",
		"CemeteryGrave_02",
		"CemeteryGrave_03",
	},
	'code', {
		"Code/Cemetery.lua",
		"Code/BuildingTemplate/Cemetery.generated.lua",
		"Code/_EntityData.generated.lua",
	},
	'has_data', true,
	'saved', 1755526073,
	'code_hash', -8907035202254478001,
	'affected_resources', {
		PlaceObj('ModResourcePreset', {
			'Class', "BuildingTemplate",
			'Id', "Cemetery",
			'ClassDisplayName', "BuildingTemplate",
		}),
		PlaceObj('ModResourcePreset', {
			'Class', "ParticleSystemPreset",
			'Id', "CemeteryParticleSystem",
			'ClassDisplayName', "Particle system",
		}),
		PlaceObj('ModResourcePreset', {
			'Class', "SoundPreset",
			'Id', "GravePlacement",
			'ClassDisplayName', "Sound",
		}),
		PlaceObj('ModResourcePreset', {
			'Class', "ActionFXColorization",
			'Id', "autoid_yVELLlG_Ce5ACGk",
			'ClassDisplayName', "ActionFX Colorization",
		}),
		PlaceObj('ModResourcePreset', {
			'Class', "ActionFXObject",
			'Id', "autoid_yVELLlG_mWfRFLs",
			'ClassDisplayName', "ActionFX Object",
		}),
		PlaceObj('ModResourcePreset', {
			'Class', "ActionFXLight",
			'Id', "autoid_yVELLlG_HWCfgCX",
			'ClassDisplayName', "ActionFX Light",
		}),
		PlaceObj('ModResourcePreset', {
			'Class', "ActionFXObject",
			'Id', "autoid_yVELLlG_AAGUFoh",
			'ClassDisplayName', "ActionFX Object",
		}),
		PlaceObj('ModResourcePreset', {
			'Class', "ActionFXParticles",
			'Id', "autoid_yVELLlG_ATWmekV",
			'ClassDisplayName', "ActionFX Particles",
		}),
		PlaceObj('ModResourcePreset', {
			'Class', "ActionFXSound",
			'Id', "autoid_yVELLlG_PgPwUaX",
			'ClassDisplayName', "ActionFX Sound",
		}),
	},
	'pops_desktop_uuid', "8483e266-32b9-4c3c-90e8-dc3fa72bbd98",
	'pops_any_uuid', "3b18b9f8-a1ee-4c06-b2de-e2b431086fd4",
	'TagBuildings', true,
})