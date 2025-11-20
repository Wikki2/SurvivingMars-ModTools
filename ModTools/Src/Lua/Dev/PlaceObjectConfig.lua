do return end -- !!!
if Platform.console or not Platform.developer then return end
PlaceObjectConfig = editor.PlaceObjectConfigToUIFormat {
	Decals = {
	},
	Gameplay = {
		"MinimumElevationMarker",
	},
	Lights = {
		"PointLight",
	},
	Units = {
	},
}

ObjectPaletteFilters = {
	{ id = "all", item = nil },
	{ id = "decals",  item = function(x) return g_Classes[x] and g_Classes[x]:IsKindOf("Decal") end },
}
