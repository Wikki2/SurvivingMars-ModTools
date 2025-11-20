OptionsData.VideoPresetsData = {
	Low = {
		Textures = "Low",
		Shadows = "Low",
		Terrain = "Low",
		Effects = "Low",
		ViewDistance = "Low",
		Antialiasing = { "TAA", "FXAA" },
		ResolutionPercent = "77",
		Upscaling = { "DLSS", "FSR2", "XESS", "Bilinear" },
		Anisotropy = "2x",
		Lights = "Low",
		Bloom = "On",
		EyeAdaptation = "On",
		Vignette = "On",
		ObjectDetail = "Low",
		MaxFps = "240",
		SSAO = "Low",
		SSR = "Off",
	},
	Medium = {
		Textures = "Medium",
		Shadows = "Medium",
		Terrain = "Medium",
		Effects = "Medium",
		ViewDistance = "Medium",
		Antialiasing = { "TAA", "FXAA" },
		ResolutionPercent = "77",
		Upscaling = { "DLSS", "FSR2", "XESS", "FSR" },
		Anisotropy = "4x",
		Lights = "Medium",
		Bloom = "On",
		EyeAdaptation = "On",
		Vignette = "On",
		ObjectDetail = "High",
		MaxFps = "240",
		SSAO = "Medium",
		SSR = "Medium",
	},
	High = {
		Textures = "High",
		Shadows = "High",
		Terrain = "High",
		Effects = "High",
		ViewDistance = "High",
		Antialiasing = { "TAA", "SMAA" },
		ResolutionPercent = "100",
		Upscaling = { "DLSS", "FSR2", "XESS", "FSR" },
		Anisotropy = "4x",
		Lights = "High",
		Bloom = "On",
		EyeAdaptation = "On",
		Vignette = "On",
		ObjectDetail = "High",
		MaxFps = "240",
		SSAO = "High",
		SSR = "High",
	},
	Ultra = {
		Textures = "Ultra",
		Shadows = "High",
		Terrain = "Ultra",
		Effects = "Ultra",
		ViewDistance = "Ultra",
		Antialiasing = { "TAA", "SMAA" },
		ResolutionPercent = "100",
		Upscaling = { "DLSS", "FSR2", "XESS", "FSR" },
		Anisotropy = "16x",
		Lights = "High",
		Bloom = "On",
		EyeAdaptation = "On",
		Vignette = "On",
		ObjectDetail = "High",
		MaxFps = "240",
		SSAO = "High",
		SSR = "High",
	},
	XboxSeriesSQuality = {
		Textures = "High",
		Shadows = "High",
		Terrain = "High",
		Effects = "High",
		ViewDistance = "High",
		Antialiasing = "FSR2",
		Anisotropy = "8x",
		ResolutionPercent = "50",
		Lights = "High",
		Bloom = "On",
		EyeAdaptation = "On",
		Vignette = "On",
		FPSCounter = "Off",
		SSAO = "Medium",
		SSR = "High",
	},
	XboxSeriesSPerformance = {
		Textures = "High",
		Shadows = "Medium",
		Terrain = "High",
		Effects = "High",
		ViewDistance = "Medium",
		Antialiasing = "FSR2",
		Anisotropy = "4x",
		ResolutionPercent = "50",
		Lights = "Medium",
		Bloom = "On",
		EyeAdaptation = "On",
		Vignette = "On",
		FPSCounter = "Off",
		SSAO = "Medium",
		SSR = "Medium",
	},
	XboxSeriesXQuality = {
		Textures = "Ultra",
		Shadows = "High",
		Terrain = "Ultra",
		Effects = "Ultra",
		ViewDistance = "Ultra",
		Antialiasing = "FSR2",
		Anisotropy = "16x",
		ResolutionPercent = "100",
		Lights = "High",
		Bloom = "On",
		EyeAdaptation = "On",
		Vignette = "On",
		ObjectDetail = "High",
		FPSCounter = "Off",
		SSAO = "High",
		SSR = "High",
	},
	XboxSeriesXPerformance = {
		Textures = "High",
		Shadows = "High",
		Terrain = "High",
		Effects = "High",
		ViewDistance = "Medium",
		Antialiasing = "FSR2",
		Anisotropy = "8x",
		ResolutionPercent = "77",
		Lights = "High",
		Bloom = "On",
		EyeAdaptation = "On",
		Vignette = "On",
		ObjectDetail = "High",
		FPSCounter = "Off",
		SSAO = "High",
		SSR = "Medium",
	},
	PS5Quality = {
		Textures = "Ultra",
		Shadows = "High",
		Terrain = "Ultra",
		Effects = "Ultra",
		ViewDistance = "Ultra",
		Antialiasing = "FSR2",
		Anisotropy = "16x",
		ResolutionPercent = "100",
		Lights = "High",
		Bloom = "On",
		EyeAdaptation = "On",
		Vignette = "On",
		ObjectDetail = "High",
		FPSCounter = "Off",
		SSAO = "High",
		SSR = "High",
	},
	PS5Performance = {
		Textures = "High",
		Shadows = "Medium",
		Terrain = "Ultra",
		Effects = "High",
		ViewDistance = "High",
		Antialiasing = "FSR2",
		Anisotropy = "8x",
		ResolutionPercent = "77",
		Lights = "High",
		Bloom = "On",
		EyeAdaptation = "On",
		Vignette = "On",
		ObjectDetail = "High",
		FPSCounter = "Off",
		SSAO = "High",
		SSR = "Medium",
	},
	PS5Pro = {
		Textures = "Ultra",
		Shadows = "High",
		Terrain = "Ultra",
		Effects = "Ultra",
		ViewDistance = "Ultra",
		Antialiasing = "FSR2",
		ResolutionPercent = "100",
		Anisotropy = "16x",
		Lights = "High",
		Bloom = "On",
		EyeAdaptation = "On",
		Vignette = "On",
		ObjectDetail = "High",
		MaxFps = "240",
		SSAO = "High",
		SSR = "High",
	},
	SteamDeck = {
		Textures = "High",
		Shadows = "Medium",
		Terrain = "High",
		Effects = "High",
		ViewDistance = "Medium",
		Antialiasing = "FSR2",
		Anisotropy = "2x",
		ResolutionPercent = "77",
		Lights = "High",
		Bloom = "On",
		EyeAdaptation = "On",
		Vignette = "On",
		ObjectDetail = "High",
		SSAO = "High",
		SSR = "Medium",
	},
}

local ExcludeFromPresetCheck =
{
	Vsync = true,
	FPSCounter = true,
}

if FirstLoad then
	PresetVideoOptions = {}
	for preset, vals in pairs(OptionsData.VideoPresetsData) do
		for k, _ in pairs(vals) do
			if not ExcludeFromPresetCheck[k] then
				PresetVideoOptions[k] = true
			end
		end
	end
end

OptionsData.Options.ShowFireworks = {
	{ value = "Off", text = T(6844, "Off"), hr = { ShowFireworks = 0 } },
	{ value = "On", text = T(6847, "On"), hr = { ShowFireworks = 1 } },
}

OptionsData.Options.RightClickAction = {
	{ value = "Build", text = T(383281603855, "Build Menu")},
	{ value = "Move", text = T(3560, "Move Units")},
	{ value = "Both", text = T(3561, "Both")},
}

OptionsData.Options.AutosaveInterval = {
	{ value = const.Scale.h * 6.0 / const.Scale.sols,  text = T(722817487754, "6 Hours"), not_selectable = not Platform.developer  },
	{ value = const.Scale.h * 12.0 / const.Scale.sols,  text = T(432806055911, "12 Hours"), not_selectable = not Platform.developer  },
	{ value = 1,  text = T(4111, "1 Sol") },
	{ value = 2,  text = T{10072, "<number> Sols", number = 2} },
	{ value = 3,  text = T{10072, "<number> Sols", number = 3} },
	{ value = 5,  text = T{10072, "<number> Sols", number = 5} },
	{ value = 10, text = T{10072, "<number> Sols", number = 10} },
}

OptionsData.Options.AutosaveCount = {
	{ value = 1,  text = T(10073, "1 Autosave") },
	{ value = 2,  text = T{10074, "<number> Autosaves", number = 2} },
	{ value = 3,  text = T{10074, "<number> Autosaves", number = 3} },
	{ value = 5,  text = T{10074, "<number> Autosaves", number = 5} },
	{ value = 10, text = T{10074, "<number> Autosaves", number = 10} },
}

OptionsData.Options.AutoPinMaxNum = {
	{ value = 20, text = Untranslated("20") },
	{ value = 50, text = Untranslated("50") },
	{ value = 100, text = Untranslated("100") },
	{ value = 150, text = Untranslated("150") },
	{ value = 200, text = Untranslated("200") },
}

-- storage is "local", "account", "session"
-- items is Options.OptionsData[id], if not specified
function OnMsg.ClassesGenerate(classdefs)
	local game_properties = {
		-- Account
		{ name = T(3584, "Invert Mouse Wheel"), id = "InvertMouseWheel", category = "Controls", storage = "account", editor = "bool", default = false, filter = FilterKeyboardOption, help_text = T(760563360183, "Reverses the zoom direction when using the mouse wheel."), },
		{ name = T(3585, "Invert Look"), id = "InvertLook", category = "Controls", storage = "account", editor = "bool", default = false, filter = FilterKeyboardOption, help_text = T(118826965255, "Reverses the vertical camera movement."), },
		{ name = T(3586, "Invert Rotation"), id = "InvertRotation", category = "Controls", storage = "account", editor = "bool", default = false, filter = FilterKeyboardOption, help_text = T(348017095104, "Reverses the horizontal camera movement."), },
		{ name = T(3587, "Scroll Outside Window"), id = "MouseScrollOutsideWindow", category = "Controls", storage = "account", editor = "bool", default = true, filter = FilterNonConsoleOption, help_text = T(338191069378, "Allows camera movement when the mouse cursor is outside the game window."), },
		{ name = T(3588, "Right-click Action"), id = "RightClickAction", category = "Controls", storage = "account", editor = "dropdown", default = "Both", filter = FilterKeyboardOption, help_text = T(242845544533, "Choose mouse right-click behavior: open the building menu, move units, or both depending on context."), },
		{ name = T(3590, "Camera Movement Speed %"), id = "CameraMoveSpeedMod", category = "Controls", storage = "account", editor = "number", min = 30, max = 300, slider = true, default = 100, step = 3, help_text = T(138382424139, "Adjusts how fast the camera pans across the map."), },
		{ name = T(656634647356, "Camera Horizontal Sensitivity"), id = "CameraSensitivityHMod", category = "Controls", storage = "account", editor = "number", min = 30, max = 300, slider = true, default = 100, step = 3, help_text = T(922556434002, "Adjusts how fast the camera rotates horizontally."), },
		{ name = T(244366098936, "Camera Vertical Sensitivity"), id = "CameraSensitivityVMod", category = "Controls", storage = "account", editor = "number", min = 30, max = 300, slider = true, default = 100, step = 3, help_text = T(670640569174, "Adjusts how fast the camera rotates vertically."), },
		
		--Gameplay
		{ name = T(3591, "Autosave"), id = "Autosave", category = "Gameplay", storage = "account", editor = "bool", default = true, help_text = T(996625170486, "Automatically saves your game periodically when enabled."), },
		{ name = T(10077, "Autosave Count"), id = "AutosaveCount", category = "Gameplay", storage = "account", editor = "dropdown", default = const.DefaultAutosaveCount, filter = FilterNonConsoleOption, help_text = T(414981529021, "Sets how many autosave files are kept before the oldest is overwritten."), },
		{ name = T(10078, "Autosave Interval"), id = "AutosaveInterval", category = "Gameplay", storage = "account", editor = "dropdown", default = const.DefaultAutosaveInterval, help_text = T(452037647739, "Sets how often the game autosaves."), },
		{ name = T(9764, "Resource bar"), id = "InfobarEnabled", category = "Gameplay", storage = "account", editor = "bool", default = true, help_text = T(829724305427, "Enables or disables the top bar showing resource amounts."), },
		{ name = T(8529, "Save to Cloud"), id = "AutosaveToCloud", category = "Gameplay", storage = "account", editor = "bool", default = false, filter = function() return false end },
		{ name = T(10908, "Auto Pin Domes"), id = "AutoPinDomes", category = "Gameplay", storage = "account", editor = "bool", default = true, help_text = T(979408537396, "When enabled, new Domes are added to Pins for quick access."), },
		{ name = T(10909, "Auto Pin Drone Hubs"), id = "AutoPinDroneHubs", category = "Gameplay", storage = "account", editor = "bool", default = false, help_text = T(290421848784, "When enabled, new Drone Hubs are added to Pins for quick access."), },
		{ name = T(10910, "Auto Pin Rovers"), id = "AutoPinRovers", category = "Gameplay", storage = "account", editor = "bool", default = true, help_text = T(362595025056, "When enabled, new Rovers are added to Pins for quick access."), },
		{ name = T(10911, "Auto Pin Rare Colonists"), id = "AutoPinRareColonists", category = "Gameplay", storage = "account", editor = "bool", default = true, help_text = T(979408537396, "When enabled, new Domes are added to Pins for quick access."), },
		{ name = T(10912, "Auto Pin Founders"), id = "AutoPinFounders", category = "Gameplay", storage = "account", editor = "bool", default = false , help_text = T(657924163324, "When enabled, Founder colonists are added to Pins for quick access."), },
		{ name = T(10913, "Max Number of Auto Pins"), id = "AutoPinMaxNum", category = "Gameplay", storage = "account", editor = "dropdown", default = 50, help_text = T(621078541682, "Limits how many items are automatically pinned."), },
		{ name = T(11518, "Show Fireworks"), id = "ShowFireworks", category = "Gameplay", storage = "account", editor = "bool", on_value = "On", off_value = "Off", default = "On", help_text = T(716032400938, "Enables celebratory fireworks when a milestone is completed."), },
	}
	table.iappend(classdefs.OptionsObject.properties, game_properties)
end

local function UpdateHintsOption(hints_enabled)
	hints_enabled = not g_Tutorial and hints_enabled or false
	if HintsEnabled ~= hints_enabled then
		if HasGameLogic(CurrentMap) and hints_enabled then
			RestartPeriodicRepeatThread("PeriodicHintChecks")
		end
		HintsEnabled = hints_enabled
		if g_CurrentMissionParams then
			if hints_enabled and g_CurrentMissionParams.idHintsMode == "off" then
				g_CurrentMissionParams.idHintsMode = "on"
			elseif not hints_enabled and g_CurrentMissionParams.idHintsMode ~= "off" then
				g_CurrentMissionParams.idHintsMode = "off"
			end
		end
		GetOnScreenHintDlg()
	end
end

ProjectOptions = {
		Shadows = {
			{ value = "Low", hr = { LightShadows = 0, }, },
		},
		ViewDistance = {
			{ value = "Low", hr = { BillboardDistanceModifier = 13 }, },
			{ value = "Medium", hr = { BillboardDistanceModifier = 15 }, },
			{ value = "High", hr = { BillboardDistanceModifier = 19 }, },
			{ value = "Ultra", hr = { BillboardDistanceModifier = 23 }, },
		}
}

function ApplyProjectAccountOptions()
	if AccountStorage then
		hr.CameraRTSScrollOutsideWindow = GetAccountStorageOptionValue("MouseScrollOutsideWindow") == false and 0 or 1
		hr.InvertMouseWheel = GetAccountStorageOptionValue("InvertMouseWheel") and 1 or -1
		const.CameraControlInvertLook = GetAccountStorageOptionValue("InvertLook")
		const.CameraControlInvertRotation = GetAccountStorageOptionValue("InvertRotation")
		UpdateHintsOption(GetAccountStorageOptionValue("HintsEnabled"))
		UpdateInfobarVisibility()
		
		local camera_speed = GetAccountStorageOptionValue("CameraMoveSpeedMod") or 100
		local default = const.DefaultCameraRTS
		cameraRTS.SetProperties(1, {
			MoveSpeedNormal = camera_speed * default.MoveSpeedNormal/100, 
			MoveSpeedFast   = camera_speed * default.MoveSpeedFast/100,
			SensitivityHorizontal = (GetAccountStorageOptionValue("CameraSensitivityHMod") or 100) * (default.SensitivityHorizontal or 100) / 100, 
			SensitivityVertical = (GetAccountStorageOptionValue("CameraSensitivityVMod") or 100) * (default.SensitivityVertical or 100) / 100,
		})
		hr.CameraFlySpeed = Clamp((camera_speed / 100.0) * (const.DefaultFlyCameraSpeed or 300), 0, 999)
		hr.CameraFlyScrollSpeed = Clamp((camera_speed / 100.0) * (const.DefaultFlyScrollCameraSpeed or 60), 0, 999)
		hr.ShowFireworks = GetAccountStorageOptionValue("ShowFireworks") == "On" and 1 or 0 
	end
end

function OnMsg.AccountStorageLoaded()
	AccountStorage.LastPlayedOSTime = os.time()
	SaveAccountStorage()
end

local function RecursiveUpdateTTexts(root)
	if IsKindOf(root, "XTranslateText") and root.Translate and IsT(root:GetText()) then
		root:SetText(root:GetText())
		root:SetTextStyle(root:GetTextStyle())
	end
	for i=1,#root do
		RecursiveUpdateTTexts(root[i])
	end
end

function OnMsg.EngineOptionsSaved()
	if terminal.desktop then
		-- this will resize dialogs if impacted by any options
		terminal.desktop:InvalidateLayout()
	end
end

function OnMsg.ShortcutsReloaded()
	-- pan keys
	local pan_up = GetShortcuts("actionPanUp")
	hr.CameraRTSKeyPanUp = GetCameraVKCodeFromShortcut(pan_up and pan_up[1])
	hr.CameraRTSKeyPanUpAlt	 = GetCameraVKCodeFromShortcut(pan_up and pan_up[2])
	hr.CameraFlyKeyMoveForward = hr.CameraRTSKeyPanUp
	hr.CameraFlyKeyMoveForwardAlt = hr.CameraRTSKeyPanUpAlt
	local pan_down = GetShortcuts("actionPanDown")
	hr.CameraRTSKeyPanDown = GetCameraVKCodeFromShortcut(pan_down and pan_down[1])
	hr.CameraRTSKeyPanDownAlt = GetCameraVKCodeFromShortcut(pan_down and pan_down[2])
	hr.CameraFlyKeyMoveBackward = hr.CameraRTSKeyPanDown
	hr.CameraFlyKeyMoveBackwardAlt = hr.CameraRTSKeyPanDownAlt
	local pan_left = GetShortcuts("actionPanLeft")
	hr.CameraRTSKeyPanLeft = GetCameraVKCodeFromShortcut(pan_left and pan_left[1])
	hr.CameraRTSKeyPanLeftAlt = GetCameraVKCodeFromShortcut(pan_left and pan_left[2])
	hr.CameraFlyKeyMoveLeft = hr.CameraRTSKeyPanLeft
	hr.CameraFlyKeyMoveLeftAlt = hr.CameraRTSKeyPanLeftAlt
	local pan_right = GetShortcuts("actionPanRight")
	hr.CameraRTSKeyPanRight = GetCameraVKCodeFromShortcut(pan_right and pan_right[1])
	hr.CameraRTSKeyPanRightAlt = GetCameraVKCodeFromShortcut(pan_right and pan_right[2])
	hr.CameraFlyKeyMoveRight = hr.CameraRTSKeyPanRight
	hr.CameraFlyKeyMoveRightAlt = hr.CameraRTSKeyPanRightAlt
	-- rot keys
	local rot_left = GetShortcuts("actionRotLeft")
	hr.CameraRTSKeyRotateLeft = GetCameraVKCodeFromShortcut(rot_left and rot_left[1])
	hr.CameraRTSKeyRotateLeftAlt = GetCameraVKCodeFromShortcut(rot_left and rot_left[2])
	hr.CameraFlyKeyMoveUp = hr.CameraRTSKeyRotateLeft
	hr.CameraFlyKeyMoveUpAlt = hr.CameraRTSKeyRotateLeftAlt
	local rot_right = GetShortcuts("actionRotRight")
	hr.CameraRTSKeyRotateRight = GetCameraVKCodeFromShortcut(rot_right and rot_right[1])
	hr.CameraRTSKeyRotateRightAlt = GetCameraVKCodeFromShortcut(rot_right and rot_right[2])
	hr.CameraFlyKeyMoveDown = hr.CameraRTSKeyRotateRight
	hr.CameraFlyKeyMoveDownAlt = hr.CameraRTSKeyRotateRightAlt
	local rot_up = GetShortcuts("actionRotUp")
	hr.CameraRTSKeyRotateUp = GetCameraVKCodeFromShortcut(rot_up and rot_up[1])
	hr.CameraRTSKeyRotateUpAlt = GetCameraVKCodeFromShortcut(rot_up and rot_up[2])
	local rot_down = GetShortcuts("actionRotDown")
	hr.CameraRTSKeyRotateDown = GetCameraVKCodeFromShortcut(rot_down and rot_down[1])
	hr.CameraRTSKeyRotateDownAlt = GetCameraVKCodeFromShortcut(rot_down and rot_down[2])
	-- zoom keys
	local zoom_in = GetShortcuts("actionZoomIn")
	hr.CameraRTSKeyZoomIn = GetCameraVKCodeFromShortcut(zoom_in and zoom_in[1])
	hr.CameraRTSKeyZoomInAlt = GetCameraVKCodeFromShortcut(zoom_in and zoom_in[2])
	local zoom_out = GetShortcuts("actionZoomOut")
	hr.CameraRTSKeyZoomOut = GetCameraVKCodeFromShortcut(zoom_out and zoom_out[1])
	hr.CameraRTSKeyZoomOutAlt = GetCameraVKCodeFromShortcut(zoom_out and zoom_out[2])
	-- orbit camera
	local orbit = GetShortcuts("actionOrbitCamera")
	hr.CameraRTSKeyOrbitCamera = GetCameraVKCodeFromShortcut(orbit and orbit[1])
	hr.CameraRTSKeyOrbitCameraAlt = GetCameraVKCodeFromShortcut(orbit and orbit[2])
	
	if OptionsObj then
		OptionsObj.shortcuts = {}
	end
end

function OnMsg.ChangeMapDone(map_slot, map, err)
		if not map then return end
		local camera_speed = GetAccountStorageOptionValue("CameraMoveSpeedMod") or 100
		local default = const.DefaultCameraRTS
		cameraRTS.SetProperties(1, {
			MoveSpeedNormal = camera_speed * default.MoveSpeedNormal/100, 
			MoveSpeedFast   = camera_speed * default.MoveSpeedFast/100,
			SensitivityHorizontal = (GetAccountStorageOptionValue("CameraSensitivityHMod") or 100) * (default.SensitivityHorizontal or 100) / 100, 
			SensitivityVertical = (GetAccountStorageOptionValue("CameraSensitivityVMod") or 100) * (default.SensitivityVertical or 100) / 100,
		})
end

function OnMsg.ApplyAccountOptions()
	if AccountStorage and AccountStorage.Options then
		local mouse_scroll = IsUIStyleUsingKeyboard()
		hr.CameraRTSDisableMouseScroll = not mouse_scroll
		hr.CameraScrollOutsideWindow = (mouse_scroll and GetAccountStorageOptionValue("MouseScrollOutsideWindow"))
	end
end

function OnMsg.OnXInputControllerConnected(nCtrlId)
	UpdateUIStyleGamepad(GetAccountStorageOptionValue("ControlScheme"))
	ShowGamepadCursor("controller_disconnected")
end

function OnMsg.OnXInputControllerDisconnected(nCtrlId)
	if not Platform.console then
		UpdateUIStyleGamepad(GetAccountStorageOptionValue("ControlScheme"))
		if not IsXInputControllerConnected() then
			HideGamepadCursor("controller_disconnected")
		end
	end
end