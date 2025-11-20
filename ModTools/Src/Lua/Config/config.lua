-------------------------------------------------------------------------------
-------------    General Config    --------------------------------------------
-------------------------------------------------------------------------------

Libs.PropEditor = true
Libs.Sequences = true
Libs.MouseTrackWin = true
Libs.DumbAI = true
Libs.MapGen = true

config.NoUIAspectRatioLimit = true

config.MapSavedGameFlags = {
	const.gofMirrored,
	const.gofWarped,
	const.gofTerrainColorization,
	const.gofDetailClass0,
	const.gofDetailClass1,
	const.gofForcedLODBit0,
	const.gofForcedLODBit1,
	const.gofForcedLODBit2,
}

config.Radio = true

const.HaeraldProjectName = "Mars"
config.NewFeaturesUpdate = nil

-- User-visible version string. Please keep in sync with the string in Src/Project.h!
UserVersion = "Version 0.01"
UserVersionNum = "0.01"

-- configurable for developer convenience
config.Vibration = 1
config.EditorWarnings = 1
config.FullscreenMode = 2

config.RunUnfocused = 1
config.ClipCursor = 2

if not Platform.appstore then
	config.XInput = true
	config.XInputRefreshTime = 30
end

config.LightModelUnusedFeatures = {
	["clouds"] = true,
	["dist_blur_desat"] = true,
}

-- Memory allocation related
config.LocalPoolMem = 256 -- in MiB
config.MemorySavegameSize = 96*1024*1024
config.MemoryScreenshotSize = 16*1024*1024
config.SaveGameScreenshot = true
config.ScreenshotsWithUI = false

config.GedLanguageEnglish = Platform.desktop -- don't mount/load English translation table on non-desktop platforms

config.postProcPredicates = {	
	-- none currently
}

config.FloatingTextEnabled = true
config.ParticleDynamicParams = true

config.FontRasterizer = 1 -- 0 Windows, 1 STB

config.ConsoleDim = 0

config.OSVersionMajorReq = 0
config.OSVersionMinorReq = 0

if Platform.pc then
	config.OSVersionMajorReq = 6
	config.OSVersionMinorReq = 0
elseif Platform.osx then
	config.OSVersionMajorReq = 10
	config.OSVersionMinorReq = 7
elseif Platform.linux then
	config.OSVersionMajorReq = 3
	config.OSVersionMinorReq = 0
end

config.MinimapScreenshotSize = 2048

config.LuaDebugInfo = true

config.ShadowRangeDefault = 50000

hr.D3D11ParallelCompilation = 0

hr.CRProgressBarDistance = 70*guim

hr.RenderTerrainFirst = 1

hr.RenderTerrain = 1

hr.FadeCullRadius = 550

hr.ShowFireworks = 0

-- Statistics settings (To use in Gold Master, define STATISTICS in DefaultEngineConfig.h)
-- hr.RenderStatistics = 1
-- hr.DetailReport = 0

--[[ Extra Statistics -----------------------------------
	hr.StatsDelayedOps = 1
	hr.StatsMemory = 1
	hr.StatsCS = 1 (To use you will need to define DBG_CS as 2 in crCritical.h)
	hr.StatsCSType = 1
	hr.StatsParticles = 1
	hr.StatsTerrain = 1
	hr.StatsPools = 1
	hr.StatsShadows = 1
--]]-----------------------------------------------------

--[[ Extra Statistics settings --------------------------
	hr.StatsDumpToOutput = 1
	hr.StatsInterval = 500
	hr.StatsTextFont = "courier new"
	hr.StatsTextSize = 12
--]]-----------------------------------------------------

const.MovieCorrectionDesaturation = 0
const.MovieCorrectionGamma = 2200

config.TileSizeTerrainBrushStep = false
config.MaxTerrainBrushStrength = 300
config.MinTerrainBrushStrength = 10
config.MaxTerrainBrushSize = 300 			--in meters
config.MinTerrainBrushSize = 10 			--in centimeters
config.MaxTerrainBrushHeightChange = 100	--in meters
config.MinTerrainBrushHeightChange = 100	--in meters
config.SmoothBrushInfluenceMin = 7
config.SmoothBrushInfluenceMax = 100

config.SaveTerrainGridDelta = true

config.DefaultTerrainTileSize = 10000

hr.ShowCollisionsRange = 1500
hr.ShowSurfacesRange = 1500

config.EnableVoiceChat = true

config.DeprecatedParticleNames = {"_old", "test_"}

-- 0 = lz4, 1 = zstd; used by Compress() in luaNetSerialize.cpp; 
-- Decompress() always supports all
config.SerializeCompressAlgo = "lz4" 

config.WalkablesEnumExtend = 120

config.LoadAutoAttachData = true

config.SupportedSavegameLuaRevision = 362937 -- the game can't be loaded if the savegame revision is less than it

config.AllowInvites = false

config.TextureMemoryThresholds = {
	{ threshold = 1500, value = "Low"},
	{ threshold = 3000, value = "Medium"},
}

config.PasswordMinLen = 6
config.PasswordMaxLen = 128
config.PasswordHasMixedDigits = false
config.PasswordAllowCommon = true

config.SavegameRequiredLuaRevision = 359000 -- this goes in savegame metadata as required_lua_revision, and game can't be loaded if current LuaRevision is less than it

config.CrashTestEnabled = false

config.Mods = true

config.BrazeEndpoint = "https://sdk.iad-06.braze.com/api/v3"
config.BrazeApiKey = "f089719e-b867-4765-89b3-0caa0a686610"
config.BrazeSandboxApiKey = "f584e4d0-ed7c-4e47-b730-3f5ca2dfdc25"
config.BrazeSDKVersion = "5.6.1"
config.BrazePdxGameId = "surviving_mars_relaunched"

config.AutoControllerHandling = true
config.AutoControllerHandlingType = "auto"

config.RandomMap = true
config.RandomMapSaveHistory = false
config.MarkRemovedObjects = false

hr.ColorizationLegacyMode = 1
hr.IncompleteEntitiesAreValid = 1

-- photomode
config.PhotoMode_DisablePhotoFilter = false


-- TODO: Either remove this before shipping GM with modding enabled or implement particle UberShaders
config.InferParticleShaders = true

config.AutosaveAllowed = true

config.DeveloperGrids = { "hexgrid" }

const.MaxObjSaveSize = 100*1024*1024

config.DisableTerrainDepositPrefabs = true

config.BugReportCrashesOnStartup = true

config.PdxProjectName = "surviving_mars_relaunched"
config.PdxSandboxProjectName = "spark"

config.ParadoxFeedIds = {
	pc = "surviving_mars_relaunched_steam",
	steam = "surviving_mars_relaunched_steam",
	ps5 = "surviving_mars_relaunched_ps5",
	xbox_series = "surviving_mars_relaunched_xbs",
	epic = "surviving_mars_relaunched_epic",
	windows_store = "surviving_mars_relaunched_ms",
}
