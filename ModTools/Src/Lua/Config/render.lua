config.VideoPresetAutodetect = {
	{	
		preset = "SteamDeck",
		{
			"amd.*vangogh", -- steam deck
			"amd.*0405", -- steam deck
		},
	},
	{
		preset = "Ultra",
		{
			"geforce.*4%d[789]%d", -- e.g. geforce RTX 4070 - 4090
			"geforce.*3%d[89]%d", -- e.g. geforce RTX 3080 - 3090
			"radeon.*rx.*[67][89]%d%d", -- e.g. radeon rx 6800 - 6950
		},
	},
	{
		preset = "High",
		{
			"titan",
			"vega.*[456]%d", -- e.g. vega 56
			"vii",
			"geforce.*4%d[56]%d", -- e.g. geforce RTX 4050 - 4060
			"geforce.*3%d[567]%d", -- e.g. geforce RTX 3050 - 3070
			"geforce.*2%d[6789]%d", -- e.g. geforce RTX 2060 - 2090
			"geforce.*1%d[789]%d", -- e.g. geforce 1070 - 1090
			"radeon.*rx.*[567][67]%d%d", -- e.g. radeon rx 5600 - 7700
			"radeon.*rx.*5[89]%d", -- e.g. radeon rx 580 - 590
			"intel.*arc.*7%d%d", -- e.g. intel arc 750
		},
	},
	{
		preset = "Medium",
		{
			"geforce.*[12]%d[56]%d", -- e.g. geforce GTX 1050
			"geforce.*9[78]%d", -- e.g. geforce GTX 980
			"radeon.*rx.*6%d%d%d", -- e.g. radeon rx 6400 - 6500
			"radeon.*rx.*5%d%d%d", -- e.g. radeon rx 5500
			"radeon.*rx.*[45][67]%d", -- e.g. radeon rx 570
			"radeon.*rx.*4[678]%d", -- e.g. radeon rx 460 - 480
			"intel.*arc.*3%d%d", -- e.g. intel arc 380
		},
	},
	{
		preset = "Low",
		{
			"intel",
			"vega", -- probably integrated vega, discrete vega is handled above
			"geforce.*%d%d%d", -- e.g. geforce GTX 750
			"radeon.*r9", -- e.g. radeon R9 200 series
			"radeon.*r7", -- e.g. radeon R7 200 series
			"radeon.*hd", -- e.g. radeon HD 6800
		},
	},
}

if not FirstLoad then return end

hr.TrimParticles = 1
hr.MaxVisHeight = 100

hr.EnablePostProcRadialBlur = 0
hr.EnablePostProcDistanceBlur = 0
hr.EnableScreenSpaceAmbientObscurance = 0
hr.EnablePostProcAA = 1
hr.EnableScreenSpaceReflections = 0

hr.Shadowmap = 1

hr.ShadowFromTransparent = 0

hr.ShadowPCFSize = 3
hr.ShadowCSMCascades = 4
hr.ShadowCSMRangeMinimum = 30
hr.ShadowCSMRangeMultiplier = 200
hr.ShadowSDSMEnable = true

hr.SSREnvLodBias = 0
hr.SSRApplyRoughnessMipScale = 2.0
hr.SSRApplyEnvMip0Weight = 0.05

hr.GrassFadeRangeMin = 80
hr.GrassFadeRangeMax = 120

-- camera default parameters
hr.FarZ     = 700000
hr.NearZ    = 100
hr.CameraMaxZoomSlow = "0.05"
hr.CameraMaxZoomSpeed = "0.5"
hr.CameraMaxPanSpeed = 3
hr.CameraMaxPanSpeedFast = 40
hr.CameraMaxClampZ = 1200000
hr.CameraMaxClampXY = 700000

-- ==== Shadowmap bias and rendering settings ===

ShadowBias = {
	Small = {
		clamp  = "0.0",
		slope  = "0.0",
		offset = "0.0",
	},
	Medium = {
		clamp  = "0.0",
		slope  = "0.0",
		offset = "0.0",
	},
	Large = {
		clamp  = "0.0",
		slope  = "0.0",
		offset = "0.0",
	},
	LowSlope = {
		clamp = "0.0",
		slope = "0.0",
		offset = "0.0",
	},
	Terrain = {
		clamp  = "0.0",
		slope  = "0.0",
		offset = "0.0",
	}
}

hr.ShadowmapSize = 4096
hr.LightShadowsSize = 4096
hr.NumberOfLightsWithShadows = 64

if Platform.prospero or Platform.neo or Platform.scorpio or Platform.anaconda then
hr.uiTextureWidth = 4096
hr.uiTextureHeight = 4096
else
hr.uiTextureWidth = 2048
hr.uiTextureHeight = 2048
end

hr.FovAngle = 70*60

hr.FovAngleAutoMinY = 40
hr.FovAngleAutoMaxY = 60
hr.FovAngleAutoLimits = 0

hr.HorizonWaterRange = 3000000

hr.ShadowFrustumNearCapOffset = 130

hr.ShadowFadeOutRangePercent = 30  -- shadows will fade more sharply, but keep their strength at longer distances

hr.TreeWind = 1
hr.ForceRefractionCopy = 1

hr.EnableShaderCompilation = 1

hr.ParticleTexCoordsShrink = 6
hr.MaxDecalParticles = 1500

--  Setup for the sun path. Times assume 24h Earth day
hr.TODSunriseTime = 3*60 + 50
hr.TODSunriseAzi  = 114*60
hr.TODSunsetTime = 20*60 + 10
hr.TODSunsetAzi  = 246*60
hr.TODSunMaxElevation = 60*60
hr.TODSunShadowMinAltitude = 15*60

hr.WhiteColoredTexturePath = "Textures/Misc/white_colored_mars.dds"

-- Change the celestial pole for a different planet
-- Coords are in Equatorial coordinate system, see Wiki
-- Defaults are for the pole on Earth (near Polaris). Example for Sirius:
-- hr.SkyCelestialPoleRightAscension = CSphereRA(6, 45, 9)
-- hr.SkyCelestialPoleDeclination = CSphereDec(-16, 42, 58)

InsertProceduralMeshShaders({
	-- Define project specific mesh shaders.
	{ shaderid = "HexGrid.fx", defines = {}, name = "hex_grid", topology = const.ptTriangleList, cull_mode = const.cullModeFront, blend_mode = const.blendNormal, depth_test = "always", pass_type = const.PassForward },
})


InsertProceduralMeshShaders({
	{ shaderid = "PlanetObject.fx", defines = {}, name = "planet", topology = const.ptTriangleList, cull_mode = const.cullModeBack, blend_mode = const.blendNone, depth_test = "always",
		pass_type = const.PassForward  },
	{ shaderid = "PlanetObject.fx", defines = { "TERRAFORM" }, name = "planet_terraform", topology = const.ptTriangleList, cull_mode = const.cullModeBack, blend_mode = const.blendNone, depth_test = "always",
		pass_type = const.PassForward  },
	{ shaderid = "PlanetObject.fx", defines = {}, name = "planet_clouds", topology = const.ptTriangleList, cull_mode = const.cullModeBack, blend_mode = const.blendNormal, depth_test = "always",
		pass_type = const.PassForward  },
	{ shaderid = "PlanetBackground.fx", defines = { }, name = "planet_background", topology = const.ptTriangleList, cull_mode = const.cullModeNone, blend_mode = const.blendAdditive, depth_test = "always",
		pass_type = const.PassForward  },
})
