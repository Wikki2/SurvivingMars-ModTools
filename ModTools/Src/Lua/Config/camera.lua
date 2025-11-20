if Platform.cmdline then return end

MapVar("CameraState", false)

function OnMsg.CurrentMapChange(map_slot, map)
	if not map or map.changing then return end
	map.CameraState = { GetCamera() }
end

local function ForceSetCamera(state)
	local locked_initially = IsCameraLocked()
	if locked_initially then
		engineUnlockCamera(1)
	end
	SetCamera(state)
	if locked_initially and not IsCameraLocked() then
		engineLockCamera(1)
	end
end

function OnMsg.NewMap(map, mapdata)
	if not map then return end
	local igi_mode = GetInGameInterfaceMode()
	if igi_mode == "overview" then return end
	SetupInitialCamera(map)
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	if not map then return end
	local igi_mode = GetInGameInterfaceMode()
	if igi_mode == "overview" then return end
	SetupInitialCamera(map)
	if map.CameraState then
		ForceSetCamera(map.CameraState)
	else
		map.mapdata:ViewCamera()
	end
end

function OnMsg.SaveGameStart()
	if CurrentMap then
		CurrentMap.CameraState = { GetCamera() }
	end
end

function OnMsg.LoadGame()
	local igi_mode = GetInGameInterfaceMode()
	if CurrentMap and CurrentMap.CameraState and igi_mode ~= "overview" then
		SetupInitialCamera(CurrentMap)
		SetCamera(CurrentMap.CameraState)
	end
end

local function SetCameraBorders(map)
	if (map or CurrentMap) and terrain.GetMapSize(map or CurrentMap) >= 6000*guim then
		hr.CameraRTSBorderAtMinZoom = 1000
		hr.CameraRTSBorderAtMaxZoom = 1000
	else
		hr.CameraRTSBorderAtMinZoom = 120 --Camera constraints only apply to asteroid map
		hr.CameraRTSBorderAtMaxZoom = 150 --Camera constraints only apply to asteroid map
	end
	if cameraRTS.IsActive() then
		cameraRTS.SetMinZ(1, map.mapdata.CameraMinHeight or const.InvalidZ)
	end
end

function SetupInitialCamera(map)
	if not cameraRTS.IsActive(1) then
		SetDefaultCameraRTS(map)
	end
	camera.SetFovX(hr.FovAngle)
	SetCameraBorders(map)
end

function OnMsg.DoneGame()
	camera.Unlock(1)
end

const.DefaultCameraRTS = {
	MinPitch = 3.0, -- min pitch of the camera in degrees
	MaxPitch = 60.0, -- max pitch of the camera in degrees
	LookatHeightZoomIn = 5, -- lookat point height in meters when zoomed in
	LookatHeightZoomOut = 5, -- lookat point height in meters when zoomed out
	MinHeightAboveTerrain = 5, -- camera pos min height above terrain (can restrict pitch)
	HeightInertia = 4,
	MoveSpeedNormal = 80, -- move speed at min height / min zoom
	MoveSpeedFast = 160, -- fast move speed at min height / min zoom
	MoveSpeedHeight = 0, -- move speed increase per 1m camera height
	MoveSpeedZoom = 500, -- move speed increase pct at max zoom
	SensitivityHorizontal = 30, -- %
	SensitivityVertical = 30, -- %
	RotateSpeed = 0.6,
	LookatDistZoomIn = 20, -- distance between camera and lookat in meters when zoomed in
	LookatDistZoomOut = 600, -- distance between camera and lookat in meters when zoomed out
	LowRotationRadius = 40,
	CameraYawRestore = false,
	ZoomStep = 0.25,
	ZoomTime = 0.2, -- in sec
	ZoomEasing = "Sin out",
	BBox = box(point30, point30),
	ScrollBorder = 0.005,
}

hr.CameraRTSScrollOutsideWindow = 1
hr.CameraRTSRelativeZoomingMode = 1
hr.CameraRTSRotationIndependent = 1

hr.XBoxMovementThumb = "left"
hr.XBoxOrbitThumb = "right"
hr.XBoxZoomThumb = "right"
hr.XBoxMovementTrigger = "none"
hr.XBoxOrbitTrigger = "none"
hr.XBoxZoomTrigger =  "not-right"
hr.XBoxTiltTrigger = "right"
hr.XBoxRotateTrigger = "none"
hr.CameraRTSXInputMove = 1.0
hr.CameraRTSXInputFastMoveTime = 50.0

const.Camera3pRealTime = true
const.CameraControlRotationSpeed = 60
const.Camera3pTerrainCollisionHeight = 200

function OnMsg.ShortcutsReloaded()
	-- pan keys
	local pan_up = GetShortcuts("actionPanUp")
	hr.CameraRTSKeyPanUp = GetCameraVKCodeFromShortcut(pan_up and pan_up[1])
	hr.CameraRTSKeyPanUpAlt	 = GetCameraVKCodeFromShortcut(pan_up and pan_up[2])
	
	local pan_down = GetShortcuts("actionPanDown")
	hr.CameraRTSKeyPanDown = GetCameraVKCodeFromShortcut(pan_down and pan_down[1])
	hr.CameraRTSKeyPanDownAlt = GetCameraVKCodeFromShortcut(pan_down and pan_down[2])
	
	local pan_left = GetShortcuts("actionPanLeft")
	hr.CameraRTSKeyPanLeft = GetCameraVKCodeFromShortcut(pan_left and pan_left[1])
	hr.CameraRTSKeyPanLeftAlt = GetCameraVKCodeFromShortcut(pan_left and pan_left[2])
	
	local pan_right = GetShortcuts("actionPanRight")
	hr.CameraRTSKeyPanRight = GetCameraVKCodeFromShortcut(pan_right and pan_right[1])
	hr.CameraRTSKeyPanRightAlt = GetCameraVKCodeFromShortcut(pan_right and pan_right[2])
	-- rot keys
	local rot_left = GetShortcuts("actionRotLeft")
	hr.CameraRTSKeyRotateLeft = GetCameraVKCodeFromShortcut(rot_left and rot_left[1])
	hr.CameraRTSKeyRotateLeftAlt = GetCameraVKCodeFromShortcut(rot_left and rot_left[2])
	
	local rot_right = GetShortcuts("actionRotRight")
	hr.CameraRTSKeyRotateRight = GetCameraVKCodeFromShortcut(rot_right and rot_right[1])
	hr.CameraRTSKeyRotateRightAlt = GetCameraVKCodeFromShortcut(rot_right and rot_right[2])
	-- zoom keys
	local zoom_in = GetShortcuts("actionZoomIn")
	hr.CameraRTSKeyZoomIn = GetCameraVKCodeFromShortcut(zoom_in and zoom_in[1])
	hr.CameraRTSKeyZoomInAlt = GetCameraVKCodeFromShortcut(zoom_in and zoom_in[2])
	
	local zoom_out = GetShortcuts("actionZoomOut")
	hr.CameraRTSKeyZoomOut = GetCameraVKCodeFromShortcut(zoom_out and zoom_out[1])
	hr.CameraRTSKeyZoomOutAlt = GetCameraVKCodeFromShortcut(zoom_out and zoom_out[2])
end

const.DefaultFlyCameraSpeed = 300.0
const.DefaultFlyScrollCameraSpeed = 60.0
