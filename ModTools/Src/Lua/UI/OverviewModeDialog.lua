DefineClass.OverviewModeDialog = {
	__parents = { "UnitDirectionModeDialog" },
	mode_name = "overview",
	saved_camera = false,
	mouse_pos = false,
	overview_angle = false,
	target_obj = false,
	camera_transition_time = 500,
	sector_obj = false, --selection decal
	sector_objs = false, -- selection decal for advanced probes
	sector_id = false, -- for the sector currently selected
	current_sector = false, --currently selected MapSector object
	gamepad_stored_hovered_sector = false,	-- while opened in-game menu with hovered sector
	exit_to = false, --position to look at when exiting from overview mode
	scan_mode = false,
	dpad_last_sector_change = 0, --used to fix jumping of the sector selection
	rollover_context_cache = false,
	map = false,
}

function OverviewModeDialog:GetRolloverTemplate()
	return "PinRollover"
end

function OverviewModeDialog:GetRolloverText()
	return T{""}
end

function CalcOverviewCameraPos(angle, map)
	map = map or CurrentMap
	if not map then return end
	local map_data = map.mapdata

	if not angle then
		local igi = map == CurrentMap and GetInGameInterface()
		angle = igi and igi:IsInMode("overview") and igi.mode_dialog and igi.mode_dialog.overview_angle or 45*60
	end

	local size_x, size_y = terrain.GetMapSize(map)
	local center = point(size_x / 2, size_y / 2, 0)

	local ov_pos = (map_data.OverviewPos ~= InvalidPos()) and map_data.OverviewPos or const.OverviewCamPos
	local ov_lookat = (map_data.OverviewLookAt ~= InvalidPos()) and map_data.OverviewLookAt or const.OverviewCamLookAt
	local ov_angle = map_data.OverviewOrientation * 60
	
	local size = Max(size_x, size_y)
	local lookat = MulDivRound(ov_lookat, size, 100) - center
	local pos = MulDivRound(ov_pos, size, 100) - center
	
	center = center:SetStepZ(map)

	angle = angle + ov_angle

	lookat = center + Rotate(lookat, angle)
	pos = center + Rotate(pos, angle)

	return pos, lookat
end

function CalcOverviewCurtainsSize(pos, lookat, screen_w, screen_h)
	local mapx, mapy = CurrentMap:GetMapSize()
	local border = 50*guim
	local p = { GameToScreenFromView(pos, lookat, screen_w, screen_h,
		point(border,border):SetTerrainZ(CurrentMap),
		point(mapx-1-border,border):SetTerrainZ(CurrentMap),
		point(mapx-1-border,mapy-1-border):SetTerrainZ(CurrentMap),
		point(border,mapy-1-border):SetTerrainZ(CurrentMap))
	}

	if not (p[1] and p[2] and p[3] and p[4]) then
		return 0, 0
	end
	local idx, minx = 1, p[1]:x()
	for i = 2, 4 do
		if minx > p[i]:x() then
			idx = i
			minx = p[i]:x()
		end
	end

	local x1, y1 = p[1+(idx-1)%4]:xy()
	local x2, y2 = p[1+(idx+0)%4]:xy()
	local x3, y3 = p[1+(idx+1)%4]:xy()
	local x4, y4 = p[1+(idx+2)%4]:xy()

	local height = Max(0, y2, y3, screen_h - y1, screen_h - y4)
	local w1 = x1 - MulDivTrunc(y1 - height, x2 - x1, y2 - y1)
	local w2 = x3 - MulDivTrunc(y3 - height, x4 - x3, y4 - y3)
	local width = Max(0, w1, screen_w - w2)
	local min_size = 600
	if screen_w > min_size and screen_w - 2*width < min_size then
		width = (screen_w - min_size) / 2
	end
	if screen_h > min_size and screen_h - 2*height < min_size then
		height = (screen_h - min_size) / 2
	end
	return width, height
end

if FirstLoad then
	CameraTransitionThread = false
end

function OnMsg.DoneGame()
	DeleteThread(CameraTransitionThread)
	CameraTransitionThread = false
	ShowOverviewMapCurtains(false, true)
end

local function HUDSetToggledOverview()
	local hud = GetHUD()
	if hud then
		if hud:HasMember("idOverview") then
			local is_toggled = hud.idOverview:GetToggled()
			hud.idOverview:SetToggled(not is_toggled)
		end
	end
end

function IsOverviewMode()
	local igi = GetInGameInterface()
	return igi and (igi:IsInMode("overview") or IsKindOf(igi.mode_dialog, "OverviewModeDialog"))
end

function OverviewModeDialog:EnsureSectorObjPresent()
	if IsValid(self.sector_obj) and self.sector_obj:GetMap() ~= CurrentMap then
		DoneObject(self.sector_obj)
	end
	if not IsValid(self.sector_obj) then
		self.sector_obj = PlaceObjectIn("SectorRadius", CurrentMap)
		self.sector_obj:ClearEnumFlags(const.efVisible)
		DeleteOnLoadGame(self.sector_obj)
	end
end

local function GetCurrentCamera(transition_time)
	local pos, lookat
	if transition_time > 0 then
		pos = cameraRTS.GetEye()
		lookat = cameraRTS.GetLookAt()
	else
		pos, lookat = cameraRTS.GetPosLookAt()
	end
	return pos, lookat
end

local function StoreView(self, transition_time)
	assert(self.map == CurrentMap, "OverviewModeDialog is supposed to be used on single map")

	local old_eye, old_lookat = GetCurrentCamera(transition_time)
	self.saved_camera = transition_time > 0 and { eye_offset = old_eye - old_lookat, lookat = old_lookat }
	self.overview_angle = 45*60

	if not (Platform.developer and IsEditorActive()) then
		LockCamera("overview")
	end
	self.map:MapForEach("map", "RangeHexRadius", function(o) o:SetVisible(false) end)

	cameraRTS.SetProperties(1, {
		LookatDistZoomOut = 20000,
		ZoomEasing = "Linear",
	})
	
	if transition_time > 0 then
		local eye_offset = self.saved_camera.eye_offset
		eye_offset = RotateAxis(eye_offset, axis_z, 90*60 - CalcOrientation(old_eye, old_lookat))
		old_eye = old_lookat + eye_offset
	end
	
	cameraRTS.SetCamera(old_eye, old_lookat, 0) -- recalcs camera zoom with the new LookatDistZoomOut
	local pos, lookat = CalcOverviewCameraPos(self.overview_angle)
	cameraRTS.SetCamera(pos, lookat, transition_time)
	table.change(hr, "overview", {
		FarZ = 1500000,
		ShadowRangeOverride = 1500000,
		ShadowFadeOutRangePercent = 0
	})
	if IsExplorationAvailable_Sectors(UICity) then
		ShowExploration_Sectors(UICity, transition_time)
		if self.parent then -- might be already switched to a different mode
			self:SelectSectorAtPoint()
		end
	end
	if IsExplorationAvailable_Queue(UICity) then
		ShowExploration_Queue(UICity, true)
	end
	hr.CameraFovEasing = "Quintic out"
	camera.SetAutoFovX(1, transition_time, const.Camera.OverviewFovX_4_3, 4, 3, const.Camera.OverviewFovX_16_9, 16, 9)
	ShowOverviewMapCurtains(true)
	self:ScaleSmallObjects(transition_time, "up")
	hr.NearZ = 1000
	OverviewLightmodelInterpolate("to overview", transition_time)
	if transition_time > 0 then
		Sleep(transition_time)
	end
	hr.CameraFovEasing = "Linear"
	SetSubsurfaceDepositsVisible(true)
	self.sector_id = nil
	Msg("CameraTransitionEnd")
	if CameraTransitionThread == CurrentThread() then
		CameraTransitionThread = false
	end
	if IsUIStyleUsingGamepad() and IsExplorationAvailable_Sectors(UICity) then
		self:SelectSector(self.current_sector)
	end
end

function OverviewModeDialog:GetCameraTransitionTime()
	local transition_time = self.camera_transition_time
	if self.context and self.context.no_camera_transition_time_once then
		transition_time = 0
		self.context.no_camera_transition_time_once = false
	end
	return transition_time
end	

function OverviewModeDialog:Init()
	self.map = CurrentMap
	local transition_time = self:GetCameraTransitionTime()
	if transition_time == 0 then
		StoreView(self, transition_time)
	else
		CameraTransitionThread = CurrentMap:CreateRealTimeThread(function(self, prev_thread)
			if IsValidThread(prev_thread) then
				WaitMsg("CameraTransitionEnd")
			end
			StoreView(self, transition_time)
		end, self, CameraTransitionThread)
	end

	self:EnsureSectorObjPresent()

	HideGamepadCursor("overview")
	ShowResourceIcons("overview")

	self:CreateThread("SectorInfoRefresh", function(self)
		while self.parent do
			if self.current_sector then
				self:UpdateSectorRollover(self.current_sector)
			end
			Sleep(1000)
		end
	end, self)
end

function OverviewModeDialog:Open(...)
	UnitDirectionModeDialog.Open(self, ...)
	if IsUIStyleUsingGamepad() then
		local city = UICity
		local sector = GetMapSector(city, GetTerrainGamepadCursor())
		local probes = city.labels.OrbitalProbe or empty_table
		
		if #probes > 0 and #probes[1].scan_pattern > 1 then
			self.sector_objs = {}
			for i = 1, #probes[1].scan_pattern - 1 do
				self.sector_objs[i] = PlaceObjectIn("SectorRadius", CurrentMap)
			end
		end		
		
		self:SelectSector(sector, nil, "forced")
	end
	HUDSetToggledOverview()	
	Msg("OverviewMode", true)
end

function OverviewModeDialog:OnMouseLeft()
	self.sector_id = nil
	self:SelectSector(false)
end

function OverviewModeDialog:DoneMap()
	self.camera_transition_time = 0
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	local igi = GetInGameInterface()
	if igi and igi:IsInMode("overview") then
		local dlg = igi.mode_dialog
		dlg:EnsureSectorObjPresent()
	end
	InitObjectsUIAttachDialog()
	ShowExploration_Queue(UICity)
end

GameVar("OverviewPhysSkySceneParams", false)

local oldApplyPhysSkySceneParams = ApplyPhysSkySceneParams
function ApplyPhysSkySceneParams(map, view, lm_buf, time, start_offset)
	if OverviewPhysSkySceneParams then
		local pps = table.get(CurrentMap, "CurrentLightmodel", 1, "preset_phys_sky")
		lm_buf = Presets.LightmodelFeaturePreset.phys_sky[pps .. "_Overview"] or lm_buf
	end
	if not lm_buf then return end
	if not lm_buf:IsKindOf("LightmodelAtmosphere") then
		local lm_atmo = {}
		for _, prop_meta in ipairs(lm_buf:GetProperties()) do
			lm_atmo[prop_meta.id] = lm_buf[prop_meta.id] or prop_meta.default
		end
		lm_buf = LightmodelAtmosphere:new(lm_atmo)
	end
	oldApplyPhysSkySceneParams(map, view, lm_buf, time, start_offset)
end

function OverviewLightmodelInterpolate(direction, transition_time)
	OverviewPhysSkySceneParams = direction == "to overview"
	local pps = table.get(CurrentMap, "CurrentLightmodel", 1, "preset_phys_sky")
	ApplyPhysSkySceneParams(CurrentMap, 1, Presets.LightmodelFeaturePreset.phys_sky[pps or false], GetEstimatedGameSpeedState() == "paused" and 0 or transition_time, 0)
end

local function RestoreCamera(self, transition_time)
	local cpos, clookat = GetCurrentCamera(transition_time)
	local cinvdir = (cpos - clookat):SetZ(0)
	local last_lookat = self.saved_camera and self.saved_camera.lookat
	local last_eye_offset = self.saved_camera and self.saved_camera.eye_offset or point(0, - guim * 300, guim * 200)
	local target = self.target_obj
	if IsPoint(target) or IsValid(target) then
		local la = IsPoint(target) and target or target:HasMember("GetLogicalPos") and target:GetLogicalPos() or target:GetVisualPos()
		target = (la ~= InvalidPos()) and la
	else
		target = false
	end
	local lookat = self.exit_to or target or last_lookat or GetTerrainCursor()

	-- clamp to the map borders
	local min_border = cameraRTS.GetBorder()
	local max_border = CurrentMap.Width - min_border
	local dx, dy = 0, 0
	if lookat:x() < min_border then dx = min_border - lookat:x() end
	if lookat:x() > max_border then dx = max_border - lookat:x() end
	if lookat:y() < min_border then dy = min_border - lookat:y() end
	if lookat:y() > max_border then dy = max_border - lookat:y() end
	
	lookat = point(lookat:x() + dx, lookat:y() + dy):SetStepZ(CurrentMap)
	last_eye_offset = RotateAxis(last_eye_offset, axis_z, 90*60 - CalcOrientation(lookat + last_eye_offset, lookat))
	local eye = lookat + last_eye_offset

	cameraRTS.SetCamera(eye, lookat, transition_time)
	Msg("CameraTransitionStart", eye, lookat, transition_time)
	hr.CameraFovEasing = "Sin in"
	camera.SetAutoFovX(1, transition_time, const.Camera.DefaultFovX_16_9, 16, 9)
	local curains_fade_time = OverviewMapCurtains.FadeOutTime
	OverviewLightmodelInterpolate("from overview", transition_time)
	if transition_time > 0 then
		Sleep(transition_time - curains_fade_time)
		Sleep(curains_fade_time)
	end
	hr.NearZ = 100
	hr.CameraFovEasing = "Linear"
	
	--hr.RenderTerrainFog = 0
	while cameraRTS.IsMoving() do
		WaitMsg("OnRender")
	end
	self.saved_camera = nil
	self.target_obj = nil
	
	local camera_speed = GetAccountStorageOptionValue("CameraMoveSpeedMod") or 100
	local camera_props = table.copy(const.DefaultCameraRTS)
	camera_props.MoveSpeedNormal        = camera_speed * camera_props.MoveSpeedNormal/100 
	camera_props.MoveSpeedFast          = camera_speed * camera_props.MoveSpeedFast/100
	camera_props.SensitivityHorizontal  = (GetAccountStorageOptionValue("CameraSensitivityHMod") or 100) * (camera_props.SensitivityHorizontal or 100) / 100
	camera_props.SensitivityVertical    = (GetAccountStorageOptionValue("CameraSensitivityVMod") or 100) * (camera_props.SensitivityVertical or 100) / 100
	cameraRTS.SetProperties(1,camera_props)

	cameraRTS.SetCamera(eye, lookat, 0) -- reset camera zoom with the new settings
	Msg("CameraTransitionEnd")
end

local function RestoreView(self, transition_time)
	assert(self.map == CurrentMap, "OverviewModeDialog is supposed to be used on single map")

	ShowGamepadCursor("overview")
	HideResourceIcons("overview")

	self:ScaleSmallObjects(transition_time, "down")
	SetSubsurfaceDepositsVisible(false)
	SetSubsurfaceDepositsVisibleExpiration(const.OverlaysVisibleDuration)
	HideExploration_Sectors(UICity, transition_time)
	HideExploration_Queue(UICity)
	ShowOverviewMapCurtains(false)

	RestoreCamera(self, transition_time)
	UnlockCamera("overview")
	
	if IsValid(self.sector_obj) then
		DoneObject(self.sector_obj)
	end
	for _, obj in ipairs(self.sector_objs) do
		DoneObject(obj)
	end

	table.restore(hr, "overview")
	CurrentMap:MapForEach("map", "RangeHexRadius", function(o) o:SetVisible(true) end)
end

function OverviewModeDialog:Close(...)
	assert(self.map == CurrentMap, "OverviewModeDialog is supposed to be closed during map switches")
	
	local transition_time = self:GetCameraTransitionTime()

	UnitDirectionModeDialog.Close(self, ...)
	self:DeleteThread("SectorInfoRefresh")
	
	if transition_time == 0 then
		RestoreView(self, transition_time)
	else
		CameraTransitionThread = CurrentMap:CreateRealTimeThread(function(self, prev_thread)
			if IsValidThread(prev_thread) then
				WaitMsg("CameraTransitionEnd")
			end
			RestoreView(self, transition_time)
			if CameraTransitionThread == CurrentThread() then
				CameraTransitionThread = false
			end
		end, self, CameraTransitionThread)
	end
	HUDSetToggledOverview()	
	Msg("OverviewMode", false)
end

function OverviewModeDialog:SetScan(mode)
	if mode == self.scan_mode then
		return
	end
	
	self.scan_mode = mode
	self:SetMouseCursor(mode and "UI/Cursors/Interaction.tga" or "")
	DoneObject(self.sector_obj)
	for _, obj in ipairs(self.sector_objs) do
		DoneObject(obj)
	end
	self.sector_objs = nil
	
	self.sector_obj = mode and PlaceObjectIn("SectorTarget", CurrentMap) or PlaceObjectIn("SectorRadius", CurrentMap)	
	local probes = UICity.labels.OrbitalProbe or empty_table
	
	if mode and #probes > 0 and #probes[1].scan_pattern > 1 then
		self.sector_objs = {}
		for i = 1, #probes[1].scan_pattern - 1 do
			self.sector_objs[i] = PlaceObjectIn("SectorTarget", CurrentMap)
		end
	end
	self.sector_id = nil
	self:SelectSectorAtPoint()
end

function OverviewModeDialog:DeployProbe()
	local probes = UICity.labels.OrbitalProbe or empty_table
	
	local sector = self.current_sector
	if #probes == 0 or not sector or sector:HasBlockers() then
		return
	end
	
	local deep_probe = UIColony:IsTechResearched("AdaptedProbes")
	if sector and (sector.status == "unexplored" or (sector.status == "scanned" and deep_probe)) then
		probes[1]:ScanSector(sector)
		self:SetScan(false)
		self:UpdateSectorRollover(sector)
	end
end

function OverviewModeDialog:CreateRolloverWindow(gamepad, context, pos)
	if not context then
		context = self:GenerateSectorRolloverContext(self.current_sector)
	end
	return XWindow.CreateRolloverWindow(self, gamepad, context, pos)
end

function UpdateSectorsPattern(city, sector, pattern)
	if pattern and #pattern > 0 then
		local labels  = city.labels
		local probes = labels and labels.OrbitalProbe
		local probe = probes and probes[1]
		local list = probe and probe:GetAffectedSectors(sector) or {}
		local i = 1
		local pt = sector.area:Center()
		for idx = 2, #list do
			local s = list[idx]
			pattern[i]:SetPos(s.area:Center())
			pattern[i]:SetEnumFlags(const.efVisible)
			pattern[i]:SetScale(MulDivRound(s.area:sizex(), 100, 100*guim))
			i = i + 1
		end
		for j = i, #pattern do
			pattern[j]:ClearEnumFlags(const.efVisible)
		end
	end
end

function OverviewModeDialog:SelectSector(sector, rollover_pos, forced)
	if not self.sector_obj then return end

	if not IsExplorationAvailable_Sectors(UICity) then return end

	if sector and (forced or not CameraTransitionThread) then
		if self.sector_id ~= sector.id then -- only refresh when a new sector is hovered
			PlayFX("SectorHover", "start") --for sound
			self:SetMouseCursor(self.scan_mode and "UI/Cursors/Interaction.tga" or "")
			self.current_sector = sector
			self.sector_id = sector.id
			
			self.sector_obj:SetPos(sector.area:Center())
			self.sector_obj:SetEnumFlags(const.efVisible)
			self.sector_obj:SetScale(MulDivRound(sector.area:sizex(), 100, 100*guim))
			
			if IsExplorationAvailable_Queue(UICity) then
				UpdateSectorsPattern(UICity, sector, self.sector_objs)
				self:CreateSectorRollover(sector, rollover_pos, forced)
			end
		end
	else
		self:SetMouseCursor("")
		self.sector_obj:ClearEnumFlags(const.efVisible)
		for _, obj in ipairs(self.sector_objs) do
			obj:ClearEnumFlags(const.efVisible)
		end
		if RolloverControl == self then
			XDestroyRolloverWindow()
		end
	end
end

function OverviewModeDialog:SelectSectorAtPoint(terrain_point, rollover_position)
	if Platform.console or IsUIStyleUsingGamepad() then
		terrain_point = terrain_point or GetTerrainGamepadCursor()
		--rollover_position for gamepads is the center of the sector (calculated in self:SelectSector())
	else
		terrain_point = terrain_point or GetTerrainCursor()
		rollover_position = rollover_position or terminal.GetMousePos()
	end
	
	local sector = GetMapSector(UICity, terrain_point)
	self:SelectSector(sector, rollover_position)
end

function OverviewModeDialog:OnMousePos(pt)
	self:SelectSectorAtPoint(GetTerrainCursor(), pt)
	UnitDirectionModeDialog.OnMousePos(self, pt)
end

function OverviewModeDialog:CreateSectorRollover(sector, rollover_pos, forced)
	--Don't show the rollover if there's a notification displayed right now
	if not GetDialog("PopupNotification") then
		local rollover_context = self:GenerateSectorRolloverContext(sector, forced)
		
		-- rollover position might be given before hand - if not -> take the center of the sector
		if not rollover_pos then
			local center, success = sector.area:Center(), false
			success, rollover_pos = GameToScreen(center:SetZ(CurrentMap:GetHeight(center)))
			if not success then
				rollover_pos = point20
			end
		end
		local x, y = rollover_pos:xy()
		rollover_context.anchor = sizebox(x, y, 1, 1)
		
		local rollover = XCreateRolloverWindow(self, UseGamepadUI(), "immediate", rollover_context)
	end
end

function OverviewModeDialog:GenerateSectorRolloverContext(sector, forced)
	if (not forced and CameraTransitionThread) or not sector or sector.id ~= self.sector_id then -- only refresh when called for the selected sector
		return
	end
			
	local texts = {}
	local deep = g_Consts.DeepScanAvailable ~= 0
	local scanned = sector.status ~= "unexplored"
	local deep_scanned = sector.status == "deep scanned"
	
	if UICity.ExplorationQueue[1] ~= sector then
		local status = sector.status
		if deep and scanned and not deep_scanned then
			status = "deep available"
		end
		if sector:HasBlockers() then
			texts[#texts + 1] = T(10411, "<em>An Alien Crystal is blocking the scanning of this sector</em>")
		else
			texts[#texts + 1] = T{4049, "<em><status></em>", status = SectorStatusToDisplay[status]}
		end
	else		
		local target = deep and const.SectorDeepScanPoints or const.SectorScanPoints
		texts[#texts + 1] = T{4050, "Scanning: <em><percent(number)></em>", number = MulDivRound(sector.scan_progress, 100, target)}
	end
	texts[#texts + 1] = T{""}
	
	texts[#texts + 1] = T{4051, "Buildable area: <em><percent(number)></em>", number = sector.play_ratio}
				
	local exp_shown = {}
				
	sector:GatherDiscoveredDepositsTexts(texts)
	
	local hint, hint_gamepad
	local deep_probes = UIColony:IsTechResearched("AdaptedProbes")
	local has_probes = (not scanned or deep_probes) and #UICity.labels.OrbitalProbe > 0
								
	if sector:CanBeScanned() or ((self.scan_mode and not scanned) or IsUIStyleUsingGamepad()) then
		local expected = {}
		
		for i = 1, #sector.exp_resources do
			local res = sector.exp_resources[i]
			local desc = GetResourceInfo(res)
			local name = desc and desc.display_name
			
			if name then
				if (not scanned or desc.deep_available) then
					expected[#expected + 1] = name
					exp_shown[res] = true
				end
			else
				local classdef = g_Classes[res]
				if IsKindOf(classdef, "EffectDeposit") then
					expected[#expected + 1] = classdef.sector_expected_name
					exp_shown[res] = true
				end
			end
		end
		
		local bonus = sector:GetTowerBoost(UICity)
		if bonus > 0 then
			texts[#texts + 1] = T{4052, "Sensor towers boost: <em><percent(bonus)></em>", bonus = bonus}
		end
		
		if #expected > 0 then			
			local expected_texts = {}
			for i = 1, #expected do
				expected_texts[#expected_texts + 1] = T{4054, "<em><name></em>", name = expected[i]}
			end
			texts[#texts + 1] = T{4053, "<newline>High chance of: <expected_list>", expected_list = table.concat(expected_texts,", ")}
		end

		local max = const.ExplorationQueueMaxSize
		local queued = #UICity.ExplorationQueue 
		local queue_idx = table.find(UICity.ExplorationQueue, sector)
		if not scanned or (deep and not deep_scanned) then
			local texts = {}
			if not self.scan_mode then
				if queue_idx  or  queued < max then
					texts = {T(4056, "<ButtonY> Add/Remove sector from scan queue")}
				end
				if queued>=1 and (queue_idx  and queue_idx>1 or queued < max) then
					texts[#texts +1] = T(10889, "<RightTrigger><ButtonY> Queue first")
				end	
			end
			if has_probes then
				texts[#texts +1] = T(10536, "<ButtonX> Deploy an Orbital Probe to scan this sector")
				texts[#texts +1] = T(7908, "<ButtonA> Zoom in")
				texts[#texts +1] = Untranslated("\n")
			else
				texts[#texts +1] = T(7908, "<ButtonA> Zoom in")
			end
			hint_gamepad = table.concat(texts, "\n")	
				
			if not self.scan_mode then
				if queue_idx then
					hint = T(4057, "<right_click> Remove from queue")
				elseif queued < max then
					hint = T(4058, "<left_click> Add to queue")
				end				 
				if queued>=1 and (queue_idx  and queue_idx>1 or queued < max) then
					hint = (hint or "").."\n".. T(10537, "Ctrl + <left_click> Queue first")
				end					
			end
			if has_probes then
				hint = hint and hint .. "<newline>" or ""
				if self.scan_mode then
					if deep_probes then
						hint = hint .. T(10985, "<left_click> Deploy an Orbital Probe and deep scan this Sector")
					else
						hint = hint .. T(4060, "<left_click> Deploy an Orbital Probe and scan this Sector")
					end
				else
					if deep_probes then
						hint = hint .. T(4061, "<em><ShortcutName('actionDeployProbe')></em> Deploy an Orbital Probe and deep scan this Sector")
					else
						hint = hint .. T(4062, "<em><ShortcutName('actionDeployProbe')></em> Deploy an Orbital Probe and scan this Sector")
					end
				end
			end
		elseif deep_probes and not deep_scanned and has_probes then
			if self.scan_mode then
				hint = T(10986, "<left_click> Deploy an Orbital Probe and deep scan this Sector")
			else
				hint = T(4061, "<em><ShortcutName('actionDeployProbe')></em> Deploy an Orbital Probe and deep scan this Sector")
			end
		else
			hint_gamepad = T(7908, "<ButtonA> Zoom in")
		end
	elseif deep_probes and not deep_scanned and has_probes then
		if self.scan_mode then
			hint = T(4059, "<left_click> to deploy an Orbital Probe and deep scan this Sector")
		else
			hint = T(4061, "<em><ShortcutName('actionDeployProbe')></em> Deploy an Orbital Probe and deep scan this Sector")
		end
	end
	
	local old_rollover_context = self.rollover_context_cache
	self.rollover_context_cache = {
		RolloverTitle = T{4063, "Sector <u(display_name)>", sector}, 
		RolloverText = table.concat(texts, "<newline><left>"),
		RolloverHint = hint,
		RolloverHintGamepad = hint_gamepad,
		RolloverAnchor = "smart",
	}
	
	return self.rollover_context_cache, old_rollover_context
end
		
function OverviewModeDialog:UpdateSectorRollover(sector)
	if not RolloverWin or RolloverControl ~= self or sector ~= self.current_sector then
		return
	end
	
	if IsExplorationAvailable_Queue(UICity) then
		local context, old_context = self:GenerateSectorRolloverContext(self.current_sector)
		if context then
			context.anchor = old_context and old_context.anchor or nil
			XCreateRolloverWindow(self, UseGamepadUI(), "immediate", context)
		else
			XDestroyRolloverWindow()
		end
	end
end

function OverviewModeDialog:OnMouseButtonDown(pt, button)
	local result = UnitDirectionModeDialog.OnMouseButtonDown(self, pt, button)
	local city = UICity
	if not IsExplorationAvailable_Queue(city) then return end
	if button == "L" then
		if result ~= "break" then
			local sector = GetMapSector(city, GetTerrainCursor())
			if not sector then
				return
			end
			
			if self.scan_mode and not sector:HasBlockers() then
				local deep_probe = UIColony:IsTechResearched("AdaptedProbes")
				if sector.status == "unexplored" or (sector.status == "scanned" and deep_probe) then
					local probes = #city.labels.OrbitalProbe
					assert(probes > 0)
					city.labels.OrbitalProbe[1]:ScanSector(sector)
					if probes <= 1 then
						self:SetScan(false)
					end
				end
				return "break"
			end
			
			if sector:QueueForExploration(terminal.IsKeyPressed(const.vkControl)) then
				self:UpdateSectorRollover(sector)
				return "break"
			end
		end
	elseif button == "R" then
		if result ~= "break" then
			if self.scan_mode then
				self:SetScan(false)
				return "break"
			end

			local sector = GetMapSector(city, GetTerrainCursor())
			if not sector then return end
			
			if sector:RemoveFromExplorationQueue() then
				self:UpdateSectorRollover(sector)
			end
				
			return "break"
		end
	end
	return result
end

--divides the numbers and then round the result
local function divround(x, divisor)
	local sign = (x == 0) and 0 or (x > 0 and 1 or -1)
	return sign * ((abs(x) + divisor/2) / divisor)
end

local gamepad_directional_buttons = {
	LeftThumbDownRight = true,
	LeftThumbDownLeft = true,
	LeftThumbUpRight = true,
	LeftThumbUpLeft = true,
	LeftThumbLeft = true,
	LeftThumbDown = true,
	LeftThumbUp = true,
	LeftThumbRight = true,

	DPadRight = true,
	DPadLeft  = true, 
	DPadDown  = true,
	DPadUp    = true,	
}

local sector_change_min_time = 1 --the sector change with the gamepad will not happen twice within this timespan(ms)
function OverviewModeDialog:OnShortcut(shortcut, source)
	if source == "gamepad" then
		local invertLook = const.CameraControlInvertLook
		--Zoom-in from overview
		if (shortcut == "+RightThumbUp" and not invertLook) or (shortcut == "+RightThumbDown" and invertLook) then
			if not self:IsThreadRunning("ZoomInFromOverview") then
				self:CreateThread("ZoomInFromOverview", function(self)
					Sleep(300)
					local sector = self.sector_obj
					self.exit_to = sector and sector:GetPos() or GetTerrainGamepadCursor()
					self.parent:SetMode("selection")
				end, self)
			end
		elseif (shortcut == "-RightThumbUp" and not invertLook) or (shortcut == "-RightThumbDown" and invertLook) then
			if self:IsThreadRunning("ZoomInFromOverview") then
				self:DeleteThread("ZoomInFromOverview")
			end
		end
		--exit - focus sector in middle of the screen
		if shortcut == "ButtonA" then
			local sector = self.sector_obj
			self.exit_to = sector and sector:GetPos() or GetTerrainGamepadCursor()
			self.parent:SetMode("selection")
			return "break"
		end
		
		--exit - focus sector from which overview was activated
		if shortcut == "ButtonB" then
			self.exit_to = false
			self.parent:SetMode("selection")
			return "break"
		end
		
		--toggle sector in scan queue
		if shortcut == "RightTrigger-ButtonY" then
			local sector = self.current_sector
			if sector and sector:QueueForExploration("add first") then
				self:UpdateSectorRollover(sector)
			end	
		elseif shortcut == "ButtonY" then
			local sector = self.current_sector
			if sector then
				if sector:QueueForExploration() then
					self:UpdateSectorRollover(sector)
				elseif sector:RemoveFromExplorationQueue() then
					self:UpdateSectorRollover(sector)
				end
			end
			return "break"
		end
		
		--sector selection change
		if gamepad_directional_buttons[shortcut] then
			shortcut = XInput.LeftThumbToDirection[shortcut] or shortcut
			local city = UICity
			if not self.current_sector then
				local sector = GetMapSector(city, GetTerrainGamepadCursor())
				self:SelectSector(sector, nil, "forced")
				-- If we still don't have a sector we're not allowed to select one right now so return.
				if not self.current_sector then return "break" end
			end
			
			--sector change with gamepad must not happen twice in some time X to avoid jumps of the selection
			local time = now()
			if (time - self.dpad_last_sector_change) >= sector_change_min_time then
				self.dpad_last_sector_change = time
				--get direction
				local dpad_dir
				if shortcut == "DPadRight"          then dpad_dir =  90  end
				if shortcut == "DPadLeft"           then dpad_dir = -90  end
				if shortcut == "DPadDown"           then dpad_dir =  0   end
				if shortcut == "DPadUp"             then dpad_dir =  180 end
				if shortcut == "LeftThumbDownRight" then dpad_dir =  45  end
				if shortcut == "LeftThumbDownLeft"  then dpad_dir = -45  end
				if shortcut == "LeftThumbUpRight"   then dpad_dir =  135 end
				if shortcut == "LeftThumbUpLeft"    then dpad_dir = -135 end
				
				if dpad_dir then
					local exploration = city
					--correct for camera rotation
					local sin, cos = sincos(camera.GetYaw() - dpad_dir*60)
					local dx, dy = divround(-cos, 4096), divround(-sin, 4096)

					--select new sector
					local col = Clamp(self.current_sector.col + dx, 1, #exploration.MapSectors)
					local row = Clamp(self.current_sector.row + dy, 1, #exploration.MapSectors[col])
					local sector = exploration.MapSectors[col][row]
					self:SelectSector(sector, nil)
				end
			end
			return "break"
		end
		
		if shortcut == "Back" then
			if DismissCurrentOnScreenHint() then
				return "break"
			end
		end

		if shortcut == "Start" then
			self.gamepad_stored_hovered_sector = self.current_sector
			self:SelectSector(false)
		end
		
		--block accessing of the HUD
		if shortcut == "LeftTrigger" then
			return "break"
		end
	end
	local bindings = GetShortcuts("actionZoomIn")
	if bindings and (shortcut == bindings[0] or shortcut == bindings[1] or shortcut == bindings[2]) then
		return self.parent:CheckBelowZoomLimit()
	end
	
	return UnitDirectionModeDialog.OnShortcut(self, shortcut, source)
end

function OverviewModeDialog:SetCameraAngle(angle, time)
	angle = angle % (360*60)
	if angle < 0 then
		angle = angle + 360*60
	end
	self.overview_angle = angle
	local pos, lookat = CalcOverviewCameraPos(self.overview_angle)
	pos = lookat + (pos - lookat) * Max(cameraRTS.GetZoom(), 0.0)
	cameraRTS.SetCamera(pos, lookat, time or 0)
end

function OnMsg.SelectedObjChange(obj, prev)
	if prev and IsKindOfClasses(prev, "SubsurfaceDeposit", "TerrainDeposit") then
		prev:SetOpacity(g_CurrentDepositOpacity)
	elseif obj and IsKindOfClasses(obj, "SubsurfaceDeposit", "TerrainDeposit") then
		obj:SetOpacity(100)
	end
end

local function SetOpacityScale(signs, arrows, ropes, signs_opacity, signs_scale, ropes_scale, signs_visible, disableZ)
	for _, sign in ipairs(signs) do
		if IsValid(sign) then
			if signs_visible ~= nil then
				sign:SetVisible(signs_visible and sign.revealed)
			end
			if disableZ ~= nil then
				sign:SetNoDepthTest(disableZ)
			end
			sign:SetOpacity(signs_opacity)
			sign:SetScale(signs_scale)
		end
	end
	for _, arrow in ipairs(arrows) do
		if IsValid(arrow) then
			if signs_visible ~= nil then
				arrow:SetVisible(signs_visible)
			end
			if disableZ ~= nil then
				arrow:SetNoDepthTest(disableZ)
			end
			arrow:SetScale(signs_scale)
		end
	end
	for _, rope in ipairs(ropes) do
		if IsValid(rope) then
			rope:SetScale(ropes_scale)
		end
	end
end

function OverviewModeDialog:ScaleSmallObjects(time, direction)
	local map = CurrentMap
	map:CreateRealTimeThread(function()
		local signs = map:MapGet(true, "SubsurfaceDeposit", "TerrainDeposit", "SurfaceUndergroundTunnelSign")
		local arrows = map:MapGet(true, "ArrowTutorialBase")
		local ropes = map:MapGet("map", "SpaceElevatorRope")
		local up = direction == "up"
		 
		g_CurrentDepositScale = up and const.SignsOverviewCameraScaleUp or const.SignsOverviewCameraScaleDown
		g_CurrentDepositOpacity = up and const.SignsOverviewCameraOpacityUp or const.SignsOverviewCameraOpacityDown
		
		local signs_visible = up and g_SignsVisible or g_SignsVisible and g_ResourceIconsVisible
		local signs_opacity = not up and const.SignsOverviewCameraOpacityUp or const.SignsOverviewCameraOpacityDown
		local signs_scale = not up and const.SignsOverviewCameraScaleUp or const.SignsOverviewCameraScaleDown
		local ropes_scale = not up and const.ElevatorRopesOverviewCameraScaleUp or const.ElevatorRopesOverviewCameraScaleDown
		SetOpacityScale(signs, arrows, ropes, signs_opacity, signs_scale, ropes_scale, signs_visible)

		if time ~= 0 then -- there needs to be smooth transition
			local step = 33
			local i = step
			repeat
				Sleep(step)
				signs_scale = const.SignsOverviewCameraScaleDown + MulDivRound(up and i or time-i, const.SignsOverviewCameraScaleUp - const.SignsOverviewCameraScaleDown, time)
				signs_opacity = const.SignsOverviewCameraOpacityDown + MulDivRound(up and i or time-i, const.SignsOverviewCameraOpacityUp - const.SignsOverviewCameraOpacityDown, time)
				ropes_scale = const.ElevatorRopesOverviewCameraScaleDown + MulDivRound(up and i or time-i, const.ElevatorRopesOverviewCameraScaleUp - const.ElevatorRopesOverviewCameraScaleDown, time)
				SetOpacityScale(signs, arrows, ropes, signs_opacity, signs_scale, ropes_scale)
				i = i + step
			until i > time or not CameraTransitionThread
		end
		
		local signs_scale = up and const.SignsOverviewCameraScaleUp or const.SignsOverviewCameraScaleDown
		local signs_opacity = up and const.SignsOverviewCameraOpacityUp or const.SignsOverviewCameraOpacityDown
		local ropes_scale = up and const.ElevatorRopesOverviewCameraScaleUp or const.ElevatorRopesOverviewCameraScaleDown
		local disableZ = up
		SetOpacityScale(signs, arrows, ropes, signs_opacity, signs_scale, ropes_scale, nil, disableZ)
	end)
end

function OverviewModeDialog:RestoreGamepadHoveredSector()
	if not self.gamepad_stored_hovered_sector then
		return
	end

	local sector = self.gamepad_stored_hovered_sector
	self.gamepad_stored_hovered_sector = false
	self.sector_id = false
	self:SelectSector(sector, nil, "forced")
end

local function TryRestoreGamepadHoveredSector()
	local overview = GetDialog("OverviewModeDialog")
	if overview then
		overview:RestoreGamepadHoveredSector()
	end
end

function OnMsg.DialogClose(dlg)
	if dlg == GetInGameMainMenu() and IsUIStyleUsingGamepad() then
		TryRestoreGamepadHoveredSector()
	end
end

--[[
function OnMsg.LoadGame()
	if IsUIStyleUsingGamepad() then
		TryRestoreGamepadHoveredSector()
	end
end
--]]