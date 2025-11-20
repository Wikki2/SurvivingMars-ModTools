config.Music = 1
config.Sound = 1
config.Voice = 1

config.SoundGroups = {"Sound", "Music", "Voice", "SoundDome", "UI"}
config.SoundOptionGroups = {
	Sound = {"Sound", "SoundDome", "UI"},
	Music = {"Music"},
	Voice = {"Voice"}
}
config.SoundVoiceReduce = {"Sound", "SoundDome", "Music"}

DefaultMusicSilenceDuration = 20*1000

config.SoundStatsPerObject = 0 -- slow
config.SoundListenerMinUpdatePeriod = 50

config.SoundDomeReductedPct = 20
config.SoundDomeFadeTime = 1500

listener = {
	UpdateTime = 16,
	ViewListenMask = 1,
	ViewFollowMask = 1,
	MainView = 0,
	
	-- Camera3p params related to the listener position relative to the camera:
	Camera3pLookAtContribution = "0.8",
	Camera3pVerticalOffset = "-2", -- listener offset against hero visual position
	
	-- CameraRTS params related to the listener position relative to the camera:
	RTSLookAtContribution = "0.6",
	DistanceFromCamera = "2",
	
	SoundPosZFactor = "1", -- used to modulate the sound position elevation (both for sounds and listener)
	
	Radius = "50", -- defines a radius (meters) around the listener position, where objects are processed
	HeightRadiusIncrease = "200", -- change in the listener radius (meters) when the listener is elevated at HighHeight above the terrain
	LowHeight = "5",
	HighHeight = "100",
	
	PlayThreshold = "16", -- multiplier for the sound's 'mindistance' value, forming the maximum hearing distance for a sound
	StopHysteresis = "2", -- increase in PlayThreshold when checking if a sound has exited its hearing distance
	FadeSoundsTime = 1500, -- used to fade the sound volume when stopping a sound outside its hearing distance
}

SetupVarTable(listener, "listener.")

--g_ReverbTestSound = "Hero Step Stone"
g_ReverbTestInterval = 1000
config.UseReverb = false

const.MusicMaxVolume = 500
const.MusicDefaultVolume = 250
const.MasterMaxVolume = 1000
const.MasterDefaultVolume = 1000
const.MusicDefaultRadioStation = "SurvivingMars"
const.SoundMaxVolume = 1000
const.SoundDefaultVolume = 800
const.VoiceMaxVolume = 1000
const.VoiceDefaultVolume = 800
const.UIMaxVolume = 1000
const.UIDefaultVolume = 1000
const.AmbienceMaxVolume = 1000
const.AmbienceDefaultVolume = 1000
