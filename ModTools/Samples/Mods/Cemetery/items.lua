return {
	PlaceObj('ModItemCode', {
		'name', "Cemetery",
		'CodeFileName', "Code/Cemetery.lua",
	}),
	PlaceObj('ModItemRef', {1} --[[BuildingTemplate  Cemetery]]),
	PlaceObj('ModItemRef', {2} --[[Particle system  CemeteryParticleSystem]]),
	PlaceObj('ModItemRef', {3} --[[Sound  GravePlacement]]),
	PlaceObj('ModItemFolder', {
		'name', "FX",
	}, {
		PlaceObj('ModItemRef', {4} --[[ActionFX Colorization  GraveAdded-start-any-any  - Mod/yVELLlG]]),
		PlaceObj('ModItemRef', {5} --[[ActionFX Object  GraveAdded-start-any-any  - Mod/yVELLlG]]),
		PlaceObj('ModItemRef', {6} --[[ActionFX Light  GraveAdded-start-any-ignore  - Mod/yVELLlG]]),
		PlaceObj('ModItemRef', {7} --[[ActionFX Object  GraveAdded-start-any-ignore  - Mod/yVELLlG]]),
		PlaceObj('ModItemRef', {8} --[[ActionFX Particles  GraveAdded-start-any-any  - Mod/yVELLlG]]),
		PlaceObj('ModItemRef', {9} --[[ActionFX Sound  GraveAdded-start-any-ignore  - Mod/yVELLlG]]),
		}),
	PlaceObj('ModItemFolder', {
		'name', "Models",
	}, {
		PlaceObj('ModItemRef', {10} --[[Art Spec  Cemetery]]),
		PlaceObj('ModItemRef', {11} --[[Art Spec  CemeteryGrave_01]]),
		PlaceObj('ModItemRef', {12} --[[Art Spec  CemeteryGrave_02]]),
		PlaceObj('ModItemRef', {13} --[[Art Spec  CemeteryGrave_03]]),
		PlaceObj('ModItemRef', {14} --[[GFXMaterial  Cemetery]]),
		PlaceObj('ModItemRef', {15} --[[GFXMaterial  CemeteryGrave]]),
		PlaceObj('ModItemRef', {16} --[[GFXMaterial  CemeteryGrave_3 Material with Normal Map only]]),
		}),
}