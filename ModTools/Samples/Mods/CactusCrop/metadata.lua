return PlaceObj('ModDef', {
	'title', "Cactus Crop",
	'description', "The Cactus Crop yields very low food output but increases the beauty of the dome.",
	'short_description', "The Cactus Crop yields very low food output but increases the beauty of the dome.",
	'image', "Mod/pBEyC8C/SteamPreviewImage.png",
	'last_changes', "Bump version",
	'id', "pBEyC8C",
	'author', "Haemimont Games",
	'version', 38,
	'lua_revision', 350453,
	'saved_with_revision', 380799,
	'has_data', true,
	'saved', 1761040739,
	'affected_resources', {
		PlaceObj('ModResourcePreset', {
			'Class', "CropPreset",
			'Id', "Cactus",
			'ClassDisplayName', "Crop",
		}),
	},
	'TagCrops', true,
})