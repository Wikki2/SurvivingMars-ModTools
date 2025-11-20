if FirstLoad then
	s_CameraFadeThread = false
end

function DeleteCameraFadeThread()
	if s_CameraFadeThread then
		DeleteThread(s_CameraFadeThread)
		s_CameraFadeThread = false
	end
end

function CameraShowClose(last_camera)
	DeleteCameraFadeThread()
	if last_camera then
		last_camera:RevertProperties()
	end	
	UnlockCamera("CameraPreset")
end

function SwitchToCamera(camera, old_camera, in_between_callback, dont_lock, ged)
	if not CanYield() then
		DeleteCameraFadeThread()
		s_CameraFadeThread = CreateRealTimeThread(function()
			SwitchToCamera(camera, old_camera, in_between_callback, dont_lock, ged)
		end)
		return
	end

	if IsEditorActive() then
		editor.ClearSel()
		editor.AddToSel({camera})
	end
	if old_camera then
		old_camera:RevertProperties(not(camera.flip_to_adjacent and old_camera.flip_to_adjacent))
	end
	if in_between_callback then
		in_between_callback()
	end
	camera:ApplyProperties(dont_lock, not(camera.flip_to_adjacent and old_camera.flip_to_adjacent), ged)
end

function ShowPredefinedCamera(id, dont_lock, should_fade)
	local cam = PredefinedCameras[id]
	if not cam then
		print("No such camera preset: ", id)
		return
	end
	CreateRealTimeThread(cam.ApplyProperties, cam, dont_lock ~= false, should_fade)
end

function GetGedCameraEditor()
	for i, ged in pairs(GedConnections) do
		if ged and ged.context and ged.context.PresetClass == "Camera" then
			return ged
		end
	end
end

function GedOpCreateCameraDest(ged, selected_camera)
	if not selected_camera or not IsKindOf(selected_camera, "Camera") then return end
	selected_camera:SetDest(ged)
	GedObjectModified(selected_camera)
	Msg("OnGedCameraDestSet", selected_camera, ged)
end

function GedOpUpdateCamera(ged, selected_camera)
	if not selected_camera or not IsKindOf(selected_camera, "Camera") then return end
	selected_camera:QueryProperties(ged)
	GedObjectModified(selected_camera)
	Msg("OnGedCameraUpdated", selected_camera, ged)
end

function GedOpViewMovement(ged, selected_camera)
	if not selected_camera or not IsKindOf(selected_camera, "Camera") then return end
	SwitchToCamera(selected_camera, nil, nil, "don't lock")
end

function GedOpIsViewMovementToggled()
	return not not GetDialog("Showcase")
end

local function TakeCameraScreenshot(ged, path, sector, camera)
	if GetMapName() ~= camera.map then
		ChangeMap(camera.map)
	end
	
	camera:ApplyProperties()
	local oldInterfaceInScreenshot = hr.InterfaceInScreenshot
	hr.InterfaceInScreenshot = camera.interface and 1 or 0
	
	local image = string.format("%s/%s.png", path, sector)
	AsyncFileDelete(image)
	WaitNextFrame(3)
	local store = {}
	Msg("BeforeUpsampledScreenshot", store)
	WaitNextFrame()
	MovieWriteScreenshot(image, 0, 64, false, 3840, 2160)
	WaitNextFrame()
	Msg("AfterUpsampledScreenshot", store)
	
	hr.InterfaceInScreenshot = oldInterfaceInScreenshot
	camera:RevertProperties()
	return image
end

function GedOpTakeScreenshots(ged, camera)
	if not camera then return end
	
	local campaign = Game and Game.Campaign or rawget(_G, "DefaultCampaign") or "HotDiamonds"
	local campaign_presets = rawget(_G, "CampaignPresets") or empty_table
	local sectors = campaign_presets[campaign] and campaign_presets[campaign].Sectors or empty_table
	local map_to_sector = {[false] = ""}
	for _, sector in ipairs(sectors) do
		if sector.Map then
			map_to_sector[sector.Map] = sector.Id
		end
	end
	
	local path = string.format("svnAssets/Source/UI/LoadingScreens/%s", campaign)
	local err = AsyncCreatePath(path)
	if err then
		local os_path = ConvertToOSPath(path)
		ged:ShowMessage("Error", string.format("Can't create '%s' folder!", os_path))
		return
	end
	local ok, result = SVNAddFile(path)
	if not ok then
		ged:ShowMessage("SVN Error", result)
	end
	
	StopAllHiding("CameraEditorScreenshots", 0, 0)
	local size = UIL.GetScreenSize()
	ChangeVideoMode(3840, 2160, 0, false, true)
	WaitChangeVideoMode()
	LockCamera("Screenshot")
	
	local images = {}
	if IsKindOf(camera, "Camera") then
		images[1] = TakeCameraScreenshot(ged, path, map_to_sector[camera.map], camera)
	else
		local cameras = IsKindOf(camera, "GedMultiSelectAdapter") and camera.__objects or camera
		table.sort(cameras, function(a, b) return a.map < b.map end)
		for _, cam in ipairs(cameras) do
			table.insert(images, TakeCameraScreenshot(ged, path, map_to_sector[cam.map], cam))
		end
	end

	UnlockCamera("Screenshot")
	ChangeVideoMode(size:x(), size:y(), 0, false, true)
	WaitChangeVideoMode()
	ResumeAllHiding("CameraEditorScreenshots")
	
	local ok, result = SVNAddFile(images)
	if not ok then
		ged:ShowMessage("SVN Error", result)
	end
	print("Taking screenshots and adding to SubVersion done.")
end

function OnMsg.GedOnEditorSelect(obj, selected, ged_editor)
	if obj and IsKindOf(obj, "Camera") and selected then 
		SwitchToCamera(obj, IsKindOf(ged_editor.selected_object, "Camera") and ged_editor.selected_object, nil, "don't lock", ged_editor)
	end
end

function GedOpUnlockCamera()
	camera.Unlock()
end

function GedOpMaxCamera()
	cameraMax.Activate(1)
end

function GedOpTacCamera()
	cameraTac.Activate(1)
end

function GedOpRTSCamera()
	cameraRTS.Activate(1)
end

function GedOpSaveCameras()
	local class = _G["Camera"]
	class:SaveAll("save all", "user request")
end

function GedOpCreateReferenceImages()
	CreateReferenceImages()
end

-- run to save a screenshot with every camera at correct video mode!
function CreateReferenceImages()
	if not IsRealTimeThread() then
		CreateRealTimeThread(CreateReferenceImages)
		return
	end
	
	local folder = "svnAssets/Tests/ReferenceImages"
	local cameras = Presets.Camera["reference"]
	SetMouseDeltaMode(true)
	SetLightmodel(CurrentMap, 0, LightmodelPresets.ArtPreview, 0)
	local size = UIL.GetScreenSize()
	ChangeVideoMode(512, 512, 0, false, true)
	WaitChangeVideoMode()
	local created = 0
	for _, cam in ipairs(cameras) do
		if GetMapName() ~= cam.map then
			ChangeMap(cam.map)
		end
		cam:ApplyProperties()
		Sleep(3000)
		AsyncCreatePath(folder)
		local image = string.format("%s/%s.png", folder, cam.id)
		AsyncFileDelete(image)
		if not WriteScreenshot(image, 512, 512) then
			print(string.format("Failed to create screenshot '%s'", image))
		else
			created = created + 1
		end
		Sleep(300)
		cam:RevertProperties()
	end
	SetMouseDeltaMode(false)
	ChangeVideoMode(size:x(), size:y(), 0, false, true)
	WaitChangeVideoMode()
	print(string.format("Creating %d reference images in '%s' finished.", created, folder))
end

function GetShowcaseCameras(context)
	local group
	if type(context) == "string" then
		group = context
	elseif context then
		group = context.group
	end
	local cameras = Presets.Camera[group or "reference"] or {}
	table.sort(cameras, function(a, b) 
		if a.map==b.map then		
			return a.order < b.order 
		else 
			return a.map<b.map 
		end	
	end)
	
	return cameras
end

function OpenShowcase(root, obj, context)
	if GetDialog("Showcase") then
		CloseDialog("Showcase")
		return
	end
	
	if obj and IsKindOf(obj, "Camera") then
		local group = obj.group
		context = context or {}
		context.group = group
	elseif obj and type(obj)== "table" and next(obj) then
		local group = obj[1].group
		context = context or {}
		context.group = group
	end
	OpenDialog("Showcase", nil, context)	
end

DefineClass.CameraDummy = {
	__parents = { "EditorVisibleObject", "MapMarkerObj", "Object" },
	entity = "PointLight", -- needed by the editor
	
	properties = {
		{ id = "cam_lookat_dir", editor = "point", default = InvalidPos() },
	},
}

function PlaceCameraDummy(root, obj, context)
	if obj and IsKindOf(obj, "Camera") then
		local dummy = PlaceObject("CameraDummy", nil, 1, nil, obj.cam_pos)
		dummy.cam_lookat_dir = obj.cam_lookat - obj.cam_pos
		dummy.MarkerName = obj.id
		dummy:SetGameFlags(const.gofPermanent)
	end
end

-- removes every camera dummy from the map and recreates the ones in the map editor for that map
function ReplaceAllCameraDummies()
	if not CurrentMap then return end
	
	local objs = CurrentMap:MapGet("map", "CameraDummy")
	DoneObjects(objs)
	
	for camera_name, camera in pairs(PredefinedCameras) do
		if camera.map == CurrentMap.name then
			PlaceCameraDummy(nil, camera, nil)
		end
	end
end

function OnMsg.GameEnterEditor()
	CloseDialog("Showcase")
end

function IsCameraEditorOpen()
	local ged = FindGedApp("PresetEditor")
	if not ged then return end
	
	local sel = type(ged.selected_object) == "table" and ged.selected_object[1] or ged.selected_object
	
	return IsKindOf(sel, "Camera")
end


----- Camera DOF properties

DefineClass.CameraDOFProperties = {
	__parents = { "PropertyObject" },
	properties = {
		category = "Camera DOF Settings",
		{ id = "DOFStrengthNear", editor = "number", default = 0, slider = true, scale = "%",  min = 0, max = 100, },
		{ id = "DOFStrengthFar",  editor = "number", default = 0, slider = true, scale = "%",  min = 0, max = 100, },
		{ id = "DOFNear",         editor = "number", default = 0, slider = true, scale = "m",  min = 0, max = 1000 * guim, },
		{ id = "DOFFar",          editor = "number", default = 0, slider = true, scale = "m",  min = 0, max = 1000 * guim, },
		{ id = "DOFNearSpread",   editor = "number", default = 0, slider = true, scale = 1000, min = 0, max = 1000, },
		{ id = "DOFFarSpread",    editor = "number", default = 0, slider = true, scale = 1000, min = 0, max = 1000, },
		{ id = "buttonsDof", editor = "buttons", buttons = {
			{ name = "Test DOF settings", func = function(obj) obj:TestDOF(true)  end, is_hidden = function(obj) return obj.testing_DOF end, },
			{ name = "Stop testing DOF",  func = function(obj) obj:TestDOF(false) end, is_hidden = function(obj) return not obj.testing_DOF end, },
		}, },
	},
	
	testing_DOF = false,
	stored_DOF_params = false,
}

function CameraDOFProperties:OnPreSave()
	self:TestDOF(false)
end

function CameraDOFProperties:CanTestDOF()
	return true
end

function CameraDOFProperties:ApplyDOF()
	hr.EnablePostProcDOF = 1
	CameraDOFProperties.SetDOFParams(self.DOFStrengthNear, self.DOFStrengthFar, self.DOFNear, self.DOFFar, self.DOFNearSpread, self.DOFFarSpread)
end

function CameraDOFProperties:TestDOF(testing)
	if testing and not self:CanTestDOF() then return end
	
	if (self.testing_DOF or false) ~= testing then
		self.testing_DOF = testing or nil
		if testing then
			self.stored_DOF_params = CameraDOFProperties.StoreDOFParams()
			self:ApplyDOF()
		else
			CameraDOFProperties.RestoreDOFParams(self.stored_DOF_params)
			self.stored_DOF_params = nil
		end
		ObjModified(self) -- update property buttons
	end
end

function CameraDOFProperties:OnEditorSetProperty(prop_id, old_value, ged)
	if self.testing_DOF and prop_id:starts_with("DOF") then
		self:ApplyDOF() -- update the camera DOF parameters when they are edited during testing
	end
end

-- deselecting the object in Ged => restore the previous DOF settings if testing
function CameraDOFProperties:OnEditorSelect(selected, ged)
	if not selected then
		self:TestDOF(false)
	end
end

-- static members to set/store/restore DOF parameters

function CameraDOFProperties.SetDOFParams(DOFStrengthNear, DOFStrengthFar, DOFNear, DOFFar, DOFNearSpread, DOFFarSpread)
	local defocus_near = MulDivRound(DOFNear, DOFNearSpread, 1000)
	local defocus_far  = MulDivRound(DOFFar , DOFFarSpread , 1000)
	SetDOFParams(DOFStrengthNear, DOFNear - defocus_near, DOFNear,DOFStrengthFar, DOFFar, DOFFar + defocus_far, 0)
end

function CameraDOFProperties.StoreDOFParams() 
	return { hr.EnablePostProcDOF, GetDOFParams() }
end
	
function CameraDOFProperties.RestoreDOFParams(param_table) -- static
	if not param_table then return end
	hr.EnablePostProcDOF = param_table[1]
	local params = table.copy(param_table)
	table.insert(params, 0) -- interpolation time
	SetDOFParams(table.unpack(params, 2))
end
