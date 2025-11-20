DefineClass.ConstructionStageData = {
	__parents = {"PropertyObject"},
	properties = {
		{ id = "Color", editor = "color", default = RGBA(40,  125, 130, 190), },
	},
}

DefineClass.ConstructionVisuals = {
	__parents = {"PersistedRenderVars"},
	group = "ConstructionVisualsRenderVars",
	RetrieveDefaults = true,
	EditorMenubarName = "ConstructionVisuals",

	properties = {
		{ hr = "ConstructionStripe1Thickness", 		name = "Stripe 1 Thickness",	id = "Stripe1Thickness",	category = "Stripes",		editor = "number", float = true,	},
		{ hr = "ConstructionStripe1Scale", 			name = "Stripe 1 Scale",		id = "Stripe1Scale",		category = "Stripes",		editor = "number", float = true,	},
		{ hr = "ConstructionStripe1Weight", 		name = "Stripe 1 Weight",		id = "Stripe1Weight",		category = "Stripes",		editor = "number", float = true,	},
		{ hr = "ConstructionStripe2Thickness", 		name = "Stripe 2 Thickness",	id = "Stripe2Thickness",	category = "Stripes",		editor = "number", float = true,	},
		{ hr = "ConstructionStripe2Scale", 			name = "Stripe 2 Scale",		id = "Stripe2Scale",		category = "Stripes",		editor = "number", float = true,	},
		{ hr = "ConstructionStripe2Weight", 		name = "Stripe 2 Weight",		id = "Stripe2Weight",		category = "Stripes",		editor = "number", float = true,	},
		{ hr = "ConstructionStripesFadeoutStart", 	name = "Stripe Fadeout Start",	id = "StripeFadeoutStart",	category = "Stripes",		editor = "number", float = true,	},
		{ hr = "ConstructionStripesFadeoutRange", 	name = "Stripe Fadeout Range",	id = "StripeFadeoutRange",	category = "Stripes",		editor = "number", float = true,	},

		{ hr = "ConstructionColorDeltaR", 			name = "Color Delta R",			id = "ColorDeltaR",			category = "Animation",		editor = "number", float = true, slider = true, step = 0.001, min = -1.0, max = 1.0	},
		{ hr = "ConstructionColorDeltaG", 			name = "Color Delta G",			id = "ColorDeltaG",			category = "Animation",		editor = "number", float = true, slider = true, step = 0.001, min = -1.0, max = 1.0	},
		{ hr = "ConstructionColorDeltaB", 			name = "Color Delta B",			id = "ColorDeltaB",			category = "Animation",		editor = "number", float = true, slider = true, step = 0.001, min = -1.0, max = 1.0	},
		{ hr = "ConstructionColorDeltaSpeed", 		name = "Color Delta Speed",		id = "ColorDeltaSpeed",		category = "Animation",		editor = "number", float = true,	},

		{ hr = "ConstructionPulseSpeed1", 			name = "Pulse Speed 1",		id = "PulseSpeed1",		category = "Animation",		editor = "number", float = true,	},
		{ hr = "ConstructionPulseStrength1",		name = "Pulse Strength 1",	id = "PulseStrength1",	category = "Animation",		editor = "number", float = true,	},
		{ hr = "ConstructionPulseSpeed2", 			name = "Pulse Speed 2",		id = "PulseSpeed2",		category = "Animation",		editor = "number", float = true,	},
		{ hr = "ConstructionPulseStrength2",		name = "Pulse Strength 2",	id = "PulseStrength2",	category = "Animation",		editor = "number", float = true,	},

		{ id = "Stages", category = "Stages", editor = "nested_list", base_class = "ConstructionStageData", inclusive = true, default = false, auto_expand = true, },
    },
	
}

function GetConstructionStageColor(stage)
	return ConstructionVisuals:GetActiveInstance().Stages[stage or 1].Color
end