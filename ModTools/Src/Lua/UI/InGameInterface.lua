GameVar("g_FXBuildingType", false)
GameVar("g_HexRanges", {}, weak_keys_meta)

function IsHUDResupplyEnabled()
	return (not g_Tutorial or g_Tutorial.EnableResupply) and g_Consts.SupplyMissionsEnabled == 1 and true or false
end

function IsHUDResearchEnabled()
	return (not g_Tutorial or g_Tutorial.EnableResearch) and true or false
end

function IsHUDMapOverviewEnabled()
	return CurrentMap and CurrentMap.mapdata.IsAllowedToEnterOverview
end

local function update_hex_range(obj)
	if not obj or not IsValid(obj) then return end
	local rxs = obj:GetAttaches("RangeHexRadius")
	for _, range_hex in ipairs(rxs) do
		range_hex.size = -1
		if obj:HasMember(range_hex.bind_to) then
			range_hex:SetScale(obj[range_hex.bind_to](obj))
		end
		SetClipPlaneByProgress(range_hex, 99, 0, true)
	end
end

function CleanupHexRanges(obj, bind_func)
	for i, range_hex in ripairs(g_HexRanges[obj]) do
		if not bind_func or range_hex.bind_to == bind_func then
			DoneObject(range_hex)
			table.remove(g_HexRanges[obj], i)
		end
	end
end

function ShowBuildingHexes(bld, hex_range_class, bind_func)
	if not IsKindOf(bld, "Building") then
		return false
	end
	if bld:IsValidPos() and not bld.destroyed and bld:HasMember(bind_func) then
		CleanupHexRanges(bld, bind_func)
		local obj = PlaceObjectIn(hex_range_class, bld)
		obj:SetPos(bld:GetPos():SetStepZ(bld)) -- avoid attaching it in air in case of landing rockets
		g_HexRanges[bld] = g_HexRanges[bld] or {}
		table.insert(g_HexRanges[bld], obj)
		g_HexRanges[obj] = bld
		obj.bind_to = bind_func
		obj:SetScale(bld[bind_func](bld))
	end
end

local function ShowConstructionSiteHexes(site, bind_func)
	CleanupHexRanges(site, bind_func)
	local obj = PlaceObjectIn("RangeHexMultiSelectRadius", site)
	site:Attach(obj)
	g_HexRanges[site] = g_HexRanges[site] or {}
	table.insert(g_HexRanges[site], obj)
	g_HexRanges[obj] = site
	obj.bind_to = bind_func
	update_hex_range(site)
end

local s_ConstructionLabels = {"ConstructionSite", "ConstructionSiteWithHeightSurfaces"}

function ShowHexRanges(city, class, cursor_obj, bind_func, single_obj)
	city = city or UICity
	
	bind_func = bind_func or RangeHexRadius.bind_to
	if class and not g_Classes[class] then
		return
	end
	if single_obj and not class then
		if IsKindOf(single_obj, "ConstructionSite") then
			ShowConstructionSiteHexes(single_obj, bind_func)
		else
			ShowBuildingHexes(single_obj, single_obj == SelectedObj and "RangeHexMovableRadius" or "RangeHexMultiSelectRadius", bind_func)
		end
	end
	if class then
		local map = city:GetMap()
		local buildings = city.labels[class] or map:MapGet("map", "Building", function(bld) return bld:IsKindOf(class) end)
		for _, bld in ipairs(buildings) do
			ShowBuildingHexes(bld, bld == SelectedObj and "RangeHexMovableRadius" or "RangeHexMultiSelectRadius", bind_func)
		end
		for _, label in ipairs(s_ConstructionLabels) do
			local constructions = city.labels[label]
			if constructions then
				for _, site in ipairs(constructions) do
					if site.building_class_proto:IsKindOf(class) then
						ShowConstructionSiteHexes(site, bind_func)
					end
				end
			end
		end
	end
	if class and city.labels.ConstructionSite then
		for _, site in ipairs(city.labels.ConstructionSite) do
			if IsKindOf(site.building_class_proto, class) then
				CleanupHexRanges(site, bind_func)
				local obj = PlaceObjectIn("RangeHexMultiSelectRadius", city)
				site:Attach(obj)
				g_HexRanges[site] = g_HexRanges[site] or {}
				table.insert(g_HexRanges[site], obj)
				g_HexRanges[obj] = site
				update_hex_range(site)
			end
		end
	end	
	if IsValid(cursor_obj) and cursor_obj:HasMember(bind_func) then	
		assert(type(cursor_obj[bind_func]) == "number")
		CleanupHexRanges(cursor_obj, bind_func)
		local obj = PlaceObjectIn("RangeHexMultiSelectRadius", city)
		cursor_obj:Attach(obj)
		g_HexRanges[cursor_obj] = g_HexRanges[cursor_obj] or {}
		table.insert(g_HexRanges[cursor_obj], obj)
		g_HexRanges[obj] = cursor_obj
		obj.bind_to = bind_func
		obj:SetScale(cursor_obj[bind_func])
	end
end

function HideHexRanges(city, class)
	city = city or UICity
	assert(#class > 0)
	
	local map = city:GetMap()
	local buildings = city.labels[class] or map:MapGet("map", "Building", function(bld) return bld:IsKindOf(class) end)
	for _, bld in ipairs(buildings) do
		for _, hex in ipairs(g_HexRanges[bld]) do
			if IsValid(hex) then
				DoneObject(hex)
			end
		end
		g_HexRanges[bld] = nil
	end
	for _, label in ipairs(s_ConstructionLabels) do
		if city.labels[label] then
			for _, site in ipairs(city.labels[label]) do
				if IsKindOf(site.building_class_proto, class) then
					for _, hex in ipairs(g_HexRanges[site]) do
						if IsValid(hex) then
							DoneObject(hex)
						end
					end
					g_HexRanges[site] = nil
				end
			end
		end	
	end
end

function UpdateHexRanges(city, class)
	assert(#class > 0)

	if city.labels[class] then
		for _, bld in ipairs(city.labels[class]) do
			update_hex_range(bld)
		end
	end
	if city.labels.ConstructionSite then
		for _, site in ipairs(city.labels.ConstructionSite) do			
			if IsKindOf(site.building_class_proto, class) then
				update_hex_range(site)
			end
		end
	end	
end

local function ClearBuildingHexRanges(bld)
	for _, range in ipairs(g_HexRanges[bld]) do
		DoneObject(range)
	end
	g_HexRanges[bld] = nil
end

function OnMsg.Demolished(bld)
	ClearBuildingHexRanges(bld)
end

function OnMsg.Refabricated(bld)
	ClearBuildingHexRanges(bld)
end

local function UpdateHexRangeClass(obj, prev)
	obj = GetBuildingObj(obj)
	prev = GetBuildingObj(prev)
	local hide_range_class = nil
	if prev and prev:HasMember("show_range_class") and #prev.show_range_class > 0 then
		hide_range_class = prev.show_range_class
	end

	if obj and obj:HasMember("show_range_class") and #obj.show_range_class > 0 then
		UpdateHexRanges(UICity, obj.show_range_class)
		if hide_range_class == obj.show_range_class then
			hide_range_class = nil
		end
	end

	if hide_range_class then
		HideHexRanges(UICity, hide_range_class)
	end
end

function ChangeHexRanges(obj, prev)
	if g_FXBuildingType then
		if not obj or obj.class ~= g_FXBuildingType.class then
			HideHexRanges(UICity, g_FXBuildingType.class)
		else
			UpdateHexRanges(UICity, g_FXBuildingType.class)
		end

		-- ignore 'prev' so "end" is not fired twice
		g_FXBuildingType = false
	end
	
	UpdateHexRangeClass(obj, prev)
		
	for _, hex_range in ipairs(g_HexRanges[prev]) do
		if IsValid(hex_range) then
			DoneObject(hex_range)
		end
		g_HexRanges[prev] = nil
	end

	local bld = GetBuildingObj(obj)
	if bld then
		if bld.show_range and not bld.show_range_all then
			ShowHexRanges(nil, nil, nil, nil, obj)
		end
		if bld.show_range_all or g_BCHexRangeEnable[bld.class] then
			g_FXBuildingType = { city = obj.city, class = bld.class }
			ShowHexRanges(UICity, bld.class)
		end
		if bld.show_range_class then
			ShowHexRanges(UICity, bld.show_range_class)
		end
		if obj:IsValidPos() and IsKindOfClasses(bld, "RocketBase", "DustGenerator") then
			g_FXBuildingType = { city = obj.city, class = bld.class }
			local bind_func = "GetDustRadius"
			local range = PlaceObjectIn("RangeHexMultiSelectRadius", obj)
			range:SetPos(obj:GetPos():SetStepZ(obj))
			g_HexRanges[obj] = g_HexRanges[obj] or {}
			table.insert(g_HexRanges[obj], range)
			g_HexRanges[range] = obj
			range.bind_to = bind_func
			range:SetScale(bld[bind_func](bld))
		end
	end
end

OnMsg.SelectedObjChange = ChangeHexRanges

function ResetRTSCamera()
	local igi = GetInGameInterface()
	if not CameraTransitionThread and igi and igi:GetVisible() and GetInGameInterfaceMode() ~= "overview" then
		local eye = cameraRTS.GetEye()
		local lookat = cameraRTS.GetLookAt()

		local defaults = GetRTSCameraDefaultProperties()
		local lookatDist = defaults.LookatDistZoomOut

		local v = SetLen(eye:SetInvalidZ() - lookat, lookatDist*guim)
		v = RotateAxis(v, axis_z, 90*60 - CalcOrientation(lookat + v, lookat))
		eye = lookat + v
		
		local sin_pitch_4096 = sin(MulDivRound(60,defaults.MaxPitch,1))
		eye = eye:SetZ(lookat:z() + MulDivRound(lookatDist * guim, sin_pitch_4096, 4096))
		
		local _, zoom_max = cameraRTS.GetZoomLimits()
		local transition_time = 100
		cameraRTS.SetCamera(eye, lookat, transition_time)
		cameraRTS.SetZoom(zoom_max, transition_time)
	end
end

function ViewObjectMars(obj, ...)
	if not IsValid(obj) and not IsPoint(obj) then return end
	CreateRealTimeThread(function(obj, ...)
		local dlg = GetInGameInterface()
		if dlg and dlg:IsInMode("overview") then
			dlg.mode_dialog.target_obj = obj
			dlg:SetMode("selection")
		elseif not CameraTransitionThread then
			ViewObjectRTS(obj, ...)
		end
	end, obj, ...)
end

function ViewAndSelectObject(obj)
	SelectObj(obj)
	ViewObjectMars(obj)
end

function ViewAndSelectDome(obj)
	SelectObj(obj)
	
	local cur_pos, cur_la = cameraRTS.GetPosLookAt()
	local radius = ObjectHierarchyBSphere(obj)
	local dx, dy = (cur_la - cur_pos):xy()
	local norm = SetLen(point(-dy, dx, 0), radius)
	local la = obj:GetVisualPos() + norm
	local pos = la - SetLen(point(dx, dy, 0), radius/3) + point(0, 0, radius/3)
	
	ViewObjectMars(la, nil, pos, 7000)
end

IGIModeClasses = {}
function OnMsg.ClassesBuilt()
	ClassDescendantsList("InterfaceModeDialog", function(class, classdef)
		if classdef.mode_name then
			IGIModeClasses[classdef.mode_name] = class
		end
	end)
end

DefineClass.InGameInterface = {
	__parents = { "XDialog" }, 
	mode = false,
	switching_mode = false,
	mode_dialog = false,
	Dock = "box",
}

function InGameInterface:Init(...)
	XWindow:new({
		Id = "idTopCenter",
		HAlign = "center",
		MarginPolicy = "FitInSafeArea",
		LayoutMethod = "VList"
	}, self)
end

function InGameInterface:Open(...)
	XDialog.Open(self, ...)
	XVignetteOverlay:new({}, self)
	self.idVignetteOverlay:SetVisible(false)
	self:SetFocus()
	self:SetMode("selection")
	ShowMouseCursor("InGameInterface")
	OpenDialog("HUD", self, UICity)
	OpenDialog("PinsDlg", GetHUD().idBottom)
	OpenDialog("OnScreenIndication", self.idTopCenter)
	
	HideGamepadCursorReasons = false
	if IsUIStyleUsingGamepad() then 
		-- instead of ShowGamepadCursor because the ingameinterface is not created yet and creates gamepad cursor as child of desktop
		local dlg = GetGamepadCursor()
		if dlg then
			dlg:SetParent(self)
		end
	end
	local popup = GetDialog("PopupNotification")
	if popup and popup.parent ~= self then
		popup:SetParent(self)
		popup:SetFocus()
		popup:SetModal()
	end
	local infopanel = GetDialog("Infopanel")
	if infopanel and infopanel.parent ~= self then
		infopanel:SetParent(self)
	end
	Msg("InGameInterfaceCreated", self)
end

function InGameInterface:GetVignette()
	return self.idVignetteOverlay
end

function InGameInterface:Close(...)
	XDialog.Close(self, ...)
	HideMouseCursor("InGameInterface")
end

local LastZoomOut = 0
local ZoomOutCount = 0

local FirstZoomAll = now()
local FirstZoom = 0

function OnMsg.NewMap()
	LastZoomOut = 0
	ZoomOutCount = 0
	FirstZoomAll = 0
	FirstZoom = 0
end

function InGameInterface:CheckAboveZoomLimit()
	if self:IsInMode("selection") and not editor.Active and self.mode_dialog and self.mode_dialog:AllowExitToOverview() and not CameraTransitionThread and cameraRTS.IsActive() then
		if now() - FirstZoomAll > 500 then
			FirstZoomAll = now()
			FirstZoom = cameraRTS.GetZoom() * 1000
		end
		local minZoom, maxZoom = cameraRTS.GetZoomLimits()
		if cameraRTS.GetZoom() * 1000 >= maxZoom then
			if now() - LastZoomOut < 500 then
				ZoomOutCount = ZoomOutCount + 1
			else
				ZoomOutCount = 1
			end
			LastZoomOut = now()
			if ZoomOutCount > 4 and FirstZoom == maxZoom and CurrentMap.mapdata.IsAllowedToEnterOverview then
				self:SetMode("overview")
				LastZoomOut = now()
				return "break"
			end
		end
	end

	return "continue"
end

function InGameInterface:OnXNewPacket(event, controller_id, last_state, current_state)
	ShowGamepadCursor("HybridNoInput")
	local hud = GetHUD()
	if hud then
		if last_state.RightTriger~=current_state.RightTrigger 
		or last_state.LeftTriger~=current_state.LeftTrigger then
			hud:UpdateHintPanel()
		end	
	end	
end

function InGameInterface:CheckBelowZoomLimit()
	if self:IsInMode("overview") and not CameraTransitionThread then
		self.mode_dialog.exit_to = GetTerrainCursor()
		self:SetMode("selection")
		return "break"
	end

	return "continue"
end

function InGameInterface:OnMouseWheelForward(...)
	if GetAccountStorageOptionValue("InvertMouseWheel") then
		return self:CheckAboveZoomLimit()
	end
	return self:CheckBelowZoomLimit()
end

function InGameInterface:OnMouseWheelBack(...)
	if GetAccountStorageOptionValue("InvertMouseWheel") then
		return self:CheckBelowZoomLimit()
	end
	return self:CheckAboveZoomLimit()
end

function InGameInterface:OnXButtonDown(button, controller_id)
	if self.desktop:GetModalWindow() == self.desktop and self.mode_dialog then
		if self.mode_dialog:OnXButtonDown(button, controller_id)=="break" then
			return "break"
		end
		local dlg = GetDialog("Infopanel")
		if dlg and IsKindOf(dlg.context,"ResourceOverview") then
			return GetCityResourceOverview(UICity):OnShortcut(button)
		end
	end
	return "continue"
end

function InGameInterface:OnXButtonUp(button, controller_id)
	if self.desktop:GetModalWindow() == self.desktop and self.mode_dialog then
		return self.mode_dialog:OnXButtonUp(button, controller_id)
	end

	return "continue"
end

function InGameInterface:OnShortcut(shortcut, source)
	local desktop = self.desktop
	if desktop:GetModalWindow() == desktop and self.mode_dialog and self.mode_dialog:GetVisible() and desktop.keyboard_focus and not desktop.keyboard_focus:IsWithin(self.mode_dialog) then
		if self.mode_dialog:OnShortcut(shortcut, source)=="break" then
			return "break"
		end	
	end
	local dlg = GetDialog("Infopanel")
	if dlg and IsKindOf(dlg.context,"ResourceOverview") then
		return GetCityResourceOverview(UICity):OnShortcut(shortcut, source)
	end
end

function OnMsg.SystemSize()
	if IsUIStyleUsingGamepad() then
		HideGamepadCursor()
		ShowGamepadCursor()
	end
end

function OnMsg.GamepadUIStyleChanged(...)
	if IsUIStyleUsingGamepad() then
		HideGamepadCursor()
		ShowGamepadCursor()
	end
end

function InGameInterface:IsInMode(mode)
	return mode and self.Mode == mode 
end

function InGameInterface:SetMode(mode, context)
	self.switching_mode = true
	if self.mode_dialog then
		if context then
			self.mode_dialog:SetContext(context)
		end
		self.mode_dialog:Close()
	end
	local class_name = IGIModeClasses[mode]
	local class = class_name and g_Classes[class_name]
	assert(class and class:IsKindOf("InterfaceModeDialog"))
	Msg("PreUIModeChange", mode)
	self.mode_dialog = OpenDialog(class_name, self, context)
	--self.mode = mode - replace "self.mode" with "self.Mode" used in Common XDialog
	self.Mode = mode 
	if self.mode_dialog:IsKindOf("UnitDirectionModeDialog") then
		if IsKindOf(SelectedObj, "InteractionController") or
			(IsKindOf(SelectedObj, "MultiSelectionWrapper") and
			(SelectedObj:IsClassSupported("DroneBase") or SelectedObj:IsClassSupported("Colonist")))
		then
			self.mode_dialog:ActivateUnitControl(SelectedObj, SelectedObj.start_player_controllable)
		end
	end
	if self.Mode == "selection" then
		--resurrect infopanel
		if SelectedObj then
			ReopenSelectionXInfopanel()
		end
	end
	if self.Mode == "overview" then
		--close any open infopanels
		CloseXInfopanel()
		if self.mode_dialog.unit then
			SetUnitControlInteractionMode(self.mode_dialog.unit, false)
		end
	end

	--close the gamepad menu when switching modes
	self.switching_mode = false
	Msg("UIModeChange", mode)
end

function InGameInterface:SetVisible(bShow, instant)
	XDialog.SetVisible(self, bShow, instant)
	if bShow then
		ShowGamepadCursor("ingame_interface_hidden")
	else
		HideGamepadCursor("ingame_interface_hidden")
	end
end

function InGameInterface:OnSetFocus()
	local pins = GetDialog("PinsDlg")
	if pins then pins:UpdateGamepadHint() end
	local notifs = GetDialog("OnScreenNotificationsDlg")
	if notifs then notifs:UpdateGamepadHint() end
	local infobar = GetDialog("Infobar")
	if infobar then infobar:UpdateGamepadHint() end
end

function InGameInterface:OnKillFocus()
	local pins = GetDialog("PinsDlg")
	if pins then pins:UpdateGamepadHint() end
	local notifs = GetDialog("OnScreenNotificationsDlg")
	if notifs then notifs:UpdateGamepadHint() end
	local infobar = GetDialog("Infobar")
	if infobar then infobar:UpdateGamepadHint() end
end

-- deactivate mode dialog and set it to select
function CloseModeDialog(mode)
	local igi = GetInGameInterface()
	if igi and (not mode or igi:IsInMode(mode)) then
		local dlg = GetHUD()
		if dlg then dlg.idtxtConstructionStatus:SetVisible(false) end
		if GetInGameInterfaceMode() ~= "selection" then
			igi:SetMode("selection")
		end
	end
end

function RefreshSectorInfopanel(sector)
	if IsKindOf(sector, "MapSector") then
		local dlg = GetInGameInterfaceModeDlg()
		if dlg and dlg.mode_name == "overview" then
			dlg:UpdateSectorRollover(sector)
		end
	end
end

function ShowNewFeaturesNotif()
	if config.NewFeaturesUpdate and AccountStorage.NewFeaturesUpdate ~= config.NewFeaturesUpdate then
		AccountStorage.NewFeaturesUpdate = config.NewFeaturesUpdate
		SaveAccountStorage(5000)
		AddOnScreenNotification("NewFeatures")
	end
end

function OnMsg.CityStart()
	ShowInGameInterface(true)
	CreateRealTimeThread(function()
		-- wait for the game to boot so we have the camera properly initialized
		LoadingScreenOpen("idLoadingScreen", "OverviewCameraInit")
		WaitRenderMode("scene")
		WaitNextFrame()
		Sleep(100)
		while true do
			local eye, lookat = cameraRTS.GetEye(), cameraRTS.GetLookAt()
			
			if eye and eye ~= InvalidPos() and lookat and lookat ~= InvalidPos() then
				break
			end
			Sleep(5)
		end
		
		LoadingScreenClose("idLoadingScreen", "OverviewCameraInit")

		local igi = GetInGameInterface()
		if not igi then return end

		if CurrentMap.mapdata.IsAllowedToEnterOverview then
			igi:SetDialogMode("overview", { exit_to = UICity.InitialSector and UICity.InitialSector.area:Center() })
		else
			ResetRTSCamera()
		end

		igi.mode_dialog.camera_transition_time = nil -- restore to default for a smooth zoom in
		WaitLoadingScreenClose()
		igi = GetInGameInterface()
		if not igi then return end
		if not g_Tutorial then
			ShowNewFeaturesNotif()
			ShowStartGamePopup()
		end
	end)
end

function OnMsg.DoneMap(map, isCurrentMap)
	if not isCurrentMap then 
		return
	end	
	local dlg = GetInGameInterface()
	if dlg then
		if dlg.mode_dialog then
			dlg.mode_dialog:DoneMap()
		end
		dlg:delete()
	end
end

function InGameInterface:SetDialogMode(mode, additional_context)
	additional_context = additional_context or {}
	if not mode or mode == "" then
		return
	end
	local dlg = GetInGameInterface()
	if dlg and not dlg:IsInMode(mode) then
		additional_context = table.union_map(additional_context, dlg.context or {})
		additional_context.no_camera_transition_time_once = true
		dlg:SetMode(mode, additional_context)
	end
end

function OnMsg.CurrentMapChange(map_slot, map)
	local city = map and map.City
	if city then
		local igi = GetInGameInterface()
		city.DialogType = GetInGameInterfaceMode()
		if igi then
			igi:SetDialogMode("selection")
		end
	end
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	local city = map and map.City
	if city then
		if not city.DialogType or city.DialogType == "" then
			city.DialogType = map.mapdata.IsAllowedToEnterOverview and "overview" or "selection"
		end
		local igi = GetInGameInterface()
		if igi then
			igi:SetDialogMode(city.DialogType)
		end
	end
end

function OnGameEnterEditor()
	ShowInGameInterface(false)
	HideExploration_Queue(UICity)
	HideExploration_Sectors(UICity)
	ShowPauseDialog(false, "force")
	if GetInGameInterfaceMode() == "overview" then
		local dlg = GetInGameInterfaceModeDlg()
		if dlg and IsValid(dlg.sector_obj) then
			dlg.sector_obj:ClearEnumFlags(const.efVisible)
		end
		local dlgOverviewMapCurtains = GetDialog("OverviewMapCurtains")
		if dlgOverviewMapCurtains then
			dlgOverviewMapCurtains:SetVisible(false)
		end
	end
	UnlockCamera("overview")
end

function OnGameExitEditor()
	ShowInGameInterface(true)
	if GetTimeFactor() == 0 then
		ShowPauseDialog(true)
	end
	if GetInGameInterfaceMode() == "overview" then
		local dlg = GetInGameInterfaceModeDlg()
		LockCamera("overview")
		ShowExploration_Queue(UICity, true)
		ShowExploration_Sectors(UICity)
		if dlg and IsValid(dlg.sector_obj) then
			dlg.sector_obj:SetEnumFlags(const.efVisible)
			dlg:OnMousePos()
		end
		local dlgOverviewMapCurtains = GetDialog("OverviewMapCurtains")
		if dlgOverviewMapCurtains then
			dlgOverviewMapCurtains:SetVisible(true)
		end
	end
end

OnMsg.GameEnterEditor = OnGameEnterEditor
OnMsg.GameExitEditor = OnGameExitEditor

oldReloadMap = ReloadMap
function ReloadMap()
	oldReloadMap(true)
end

function OnMsg.DesignerWindowMode(window)
	ShowInGameInterface(not window)
end

function OnMsg.SelectionChange()
	local dlg = GetInGameInterfaceModeDlg()
	if IsKindOf(dlg, "UnitDirectionModeDialog") then
		if IsKindOfClasses(SelectedObj, "InteractionController", "MultiSelectionWrapper")
			and SelectedObj ~= dlg.unit then
			
			if dlg.mode_name == "overview" then
				dlg.target_obj = SelectedObj
			end
			SetUnitControlInteractionMode(dlg.unit, false)
			if SelectedObj:CanBeControlled(false) then
				dlg:ActivateUnitControl(SelectedObj, SelectedObj.start_player_controllable)
			else
				dlg:DeactivateUnitControl()
			end
		else
			dlg:DeactivateUnitControl()
		end
	end

	ReopenSelectionXInfopanel()
end

function OnMsg.PersistSave(data)
	if GetInGameInterfaceMode() == "overview" then
		local dlg = GetInGameInterfaceModeDlg()
		data.InGameInterface_OverviewState = {
			camera_transition_time = 0,
			exit_to = dlg.exit_to,
			saved_camera = dlg.saved_camera,
			saved_angle = dlg.saved_angle,
			saved_dist = dlg.saved_dist,
		}
	end
end

InGameInterface_OverviewState = false

function OnMsg.PersistLoad(data)
	InGameInterface_OverviewState = data.InGameInterface_OverviewState or false
end

function RestoreInGameInterfaceOnLoadGame()
	ShowInGameInterface(true)
	CameraTransitionThread = false
	for reason, _ in pairs(s_CameraLockReasons) do
		UnlockCamera(reason)
	end
	
	if InGameInterface_OverviewState then
		SetDefaultCameraRTS() -- initialize, needed when game is loaded without ever going on a map
		local igi = GetInGameInterface()
		
		-- set overview camera
		igi:SetMode("overview", { camera_transition_time = 0 } )
		WaitMsg("CameraTransitionEnd")
		
		-- restore parameters to return to normal camera
		local dlg = igi.mode_dialog
		dlg.exit_to = InGameInterface_OverviewState.exit_to
		dlg.saved_camera = InGameInterface_OverviewState.saved_camera
		dlg.saved_angle = InGameInterface_OverviewState.saved_angle
		dlg.saved_dist = InGameInterface_OverviewState.saved_dist
		dlg.camera_transition_time = nil 
	end
	
	SelectObj()
	
	local time_factor = GetTimeFactor()
	SetTimeFactor(time_factor)
	GetOnScreenHintDlg()
	UpdateInfobarVisibility()
	
	--DO NOT use IsPaused() here, it always returns 1
	if time_factor == 0 then
		OpenMarsPauseDlg()
	end
end

function CloseMenuDialogs()
	local menu = GetPreGameMainMenu() or GetInGameMainMenu()
	if menu and menu.window_state ~= "destroying" then
		CloseDialog(menu)
	end
end

function ToggleOverviewMode()
	local dlg = GetInGameInterface()
	if dlg and not CameraTransitionThread then
		dlg:SetMode(dlg:IsInMode("overview") and "selection" or "overview")
	end
end

function TurnOffOverviewMode()
	local dlg = GetInGameInterface()
	if dlg and dlg:IsInMode("overview") then
		DeleteThread(CameraTransitionThread)
		dlg:SetMode("selection", {no_camera_transition_time_once = true})
	end
end

function DeployOrbitalProbe()
	local dlg = GetInGameInterface()
	if dlg and dlg:IsInMode("overview") then
		dlg.mode_dialog:DeployProbe()
	end
end

if Platform.developer then

GameVar("g_OffgameOverview", false)

function ToggleOffGameOverview()
	local map = GetMapName()
	if IsEditorActive() or map == "" or map == "PreGame" then
		return
	end

	if not g_OffgameOverview then
		g_OffgameOverview = {}
		local old_pos = cameraRTS.GetEye()
		local old_lookat = cameraRTS.GetLookAt()
		local angle = 45*60
		
		local pos, lookat = CalcOverviewCameraPos(angle)
		
		g_OffgameOverview.saved_camera = { 
			eye_offset = old_pos - old_lookat,
			lookat = old_lookat,
		}
		
		LockCamera("overview")
		cameraRTS.SetProperties(1, {
			LookatDistZoomOut = 20000,
		})
		cameraRTS.SetCamera(old_pos, old_lookat, 0) -- recalcs camera zoom with the new LookatDistZoomOut
		table.change(hr, "overview", {
			FarZ = 1500000,
			ShadowRangeOverride = 1500000,
			ShadowFadeOutRangePercent = 0,
			NearZ = 1000
		})
		cameraRTS.SetCamera(pos, lookat, 0)
		camera.SetAutoFovX(1, 0, const.Camera.OverviewFovX_4_3, 4, 3, const.Camera.OverviewFovX_16_9, 16, 9)
	else
		cameraRTS.SetCamera(g_OffgameOverview.saved_camera.lookat + g_OffgameOverview.saved_camera.eye_offset, g_OffgameOverview.saved_camera.lookat, 0)
		camera.SetAutoFovX(1, 0, const.Camera.DefaultFovX_16_9, 16, 9)
		table.restore(hr, "overview")
		UnlockCamera("overview")
		g_OffgameOverview = false
	end
end

function AddModifiersRolloverInfo(infopanel, obj)
	if not config.BuildingInfopanelCheats then
		return
	end
	
	if not IsKindOf(obj, "Modifiable") then
		return
	end
	local descr = {}
	for name, mods in pairs(obj.modifications) do
		descr[#descr + 1] = string.format("<left>%s<right>%d, %d%%", name, mods.amount, mods.percent - 100)
		for i=1,#mods do
			local mod = mods[i]
			descr[#descr + 1] = string.format("<left>    %d. %s<right>%d, %d%%", i, mod.id, mod.amount, mod.percent)
		end
	end
	descr = Untranslated(table.concat(descr, '\n'))
	local rollover_t = { content = {title = T(4064, "Modifiers"), descr = descr}, }
	local name = T(27, "Cheats")
	local text = TDevModeGetEnglishText(name)
	local cheats_entry
	for i=1,#infopanel do
		local entry = infopanel[i]
		if type(entry)=="function" then
			entry = entry(obj)
		end
		if entry then
			for j=1,#entry do
				if type(entry[j]) == "table" and entry[j].section then
					entry = entry[j]
					break
				end
			end
		end
		if entry and type(entry.section) == "table" and TDevModeGetEnglishText(entry.section.name) == text then
			cheats_entry = entry
			break
		end
	end
	if not cheats_entry then
		cheats_entry = { section = { name = name, icon = "UI/IconsRemaster/Sections/dust.tga" } }
		infopanel[#infopanel + 1] = cheats_entry
	end
	cheats_entry.section.rollover_t = rollover_t
	if #cheats_entry == 0 then
		cheats_entry[#cheats_entry + 1] = {id = false, ui = "space"}
	end
end

end -- Platform.developer
