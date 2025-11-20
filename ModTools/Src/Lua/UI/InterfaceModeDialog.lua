DefineClass.InterfaceModeDialog = {
	__parents = { "XDialog" },
	MouseCursor = const.DefaultMouseCursor,
	HandleMouse = true,
	
	mode_name = false,
	is_construction = false,
}

function InterfaceModeDialog:Init()
	self:SetZOrder(-1)
	self:SetFocus()
	self:SetId(self.class)
	self:SetRolloverAnchorId(self.class)
end

function InterfaceModeDialog:DoneMap()
end

FocusInfopanel = true
CancelAllNotificationsThread = false
GamepadCheatsMenuThread = false --TEMP trigger GamepadCheatsDlg

local speed_state_before_pause = "play"
local speed_change_block_ms = 50
local infopanel_focus_cancelling_shortcuts = {
	["RightTrigger-RightThumbLeft"] = true,
	["RightTrigger-RightThumbUp"] = true,
	["RightTrigger-RightThumbRight"] = true,
	["RightTrigger-RightThumbDown"] = true,
	["RightTrigger-RightThumbUpLeft"] = true,
	["RightTrigger-RightThumbUpRight"] = true,
	["RightTrigger-RightThumbDownRight"] = true,
	["RightTrigger-RightThumbDownLeft"] = true,
}


function InterfaceModeDialog:OnShortcut(shortcut, source)
	--Trigger gamepad cheats (hold both triggers for 1sec)
	if shortcut=="L" then
		CloseOnscreenNotificationPopup()
	end	

	if CheatsEnabled() then
		-- cheats can only be triggered by the active player
		if shortcut == "+LeftTrigger-RightTrigger" then
			DeleteThread(GamepadCheatsMenuThread)
			GamepadCheatsMenuThread = CreateRealTimeThread(function()
				Sleep(1000)
				GamepadCheatsMenuThread = false
				OpenDialog("GamepadCheatsDlg")
			end)
		end
		if shortcut == "-LeftTrigger-RightTrigger" then
			DeleteThread(GamepadCheatsMenuThread)
		end

		if shortcut == "Ctrl-~" then
			OpenDialog("GamepadCheatsDlg")
		end
	end

	--Trigger in-game gamepad menu
	if shortcut == "DPadDown" then
		--if not XGamepadShortcutLeftTrigger then
			-- focus middle HUD
			local hud = GetDialog("HUD")
			if hud and hud:ResolveId("idMiddleList") then
				hud.idMiddleList:SetFocus()
			end
		--end
		--XGamepadShortcutLeftTrigger = false
		return "break"
	end
	--Focusing the infopanel
	local infopanel = GetDialog("Infopanel")
	if shortcut == "DPadRight" then
		FocusInfopanel = true
	elseif shortcut == "-DPadRight" then
		if FocusInfopanel then
			SetFocusInfopanel()
		end
		FocusInfopanel = false
	--right trigger + right thumbstick (tilt camera) disables focusing the infopanel (same as infopanel quick actions)
	elseif infopanel_focus_cancelling_shortcuts[shortcut] then
		XGamepadShortcutRightTrigger = true 
		FocusInfopanel = false
		if infopanel then
			if RolloverControl == infopanel and IsKindOf(infopanel:GetContext(), "ResourceOverview") then
				XDestroyRolloverWindow()
			end
		end
		return "break"
	
	--Tutorial hint dismissing
	elseif shortcut == "Back" then
		local dlg = GetOnScreenHintDlg()
		if dlg and not dlg.minimized then
			dlg:DismissCurrentHint()
			return "break"
		elseif not GameState.IGMainMenu then
			OpenEncyclopedia(LastDisabledHint or "HintGameStart")
			return "break"
		end
	end
	
	--Common gamepad button actions (selection/build menu)
	local igi = GetInGameInterface()
	local focus = self.desktop:GetKeyboardFocus()
	local is_sel_mode = (self == focus or (focus==igi and (igi.Mode=="selection" or self.mode_name==igi.Mode)))
	local cursor = g_GamepadObjects and GetGamepadCursor()
	local invertLook = const.CameraControlInvertLook
	if shortcut == "+ButtonA" and cursor then
		SelectObj(g_GamepadObjects:GetObjectOrUnit())
		StartGamepadMultiselectionThread()
		return "break"
	--elseif shortcut == "+ButtonA" and cursor then
	--	SelectObj(g_GamepadObjects:GetUnit())
	--	StartGamepadMultiselectionThread()
	--	return "break"
	elseif shortcut == "-ButtonA" or shortcut == "-ButtonA" then
		StopGamepadMultiselectionThread()
	elseif shortcut == "ButtonB" then
		if SelectedObj then
			SelectObj(nil)
		end
		return "break"
	end
	
	if shortcut == "ButtonY" then
		if cursor then
			if not XGamepadShortcutRightTrigger then
				if GetInGameInterfaceMode() == "selection" then
					ToggleXBuildMenu(false, "close")
				end
			end
			XGamepadShortcutRightTrigger = false
			return "break"
		end	
		XGamepadShortcutRightTrigger = false
		
	--Zoom-out to overview
	elseif ((shortcut == "+RightThumbDown" and not invertLook) or (shortcut == "+RightThumbUp" and invertLook)) and GetInGameInterfaceMode() ~= "overview" and cameraRTS.IsActive() then
		local minZoom, maxZoom = cameraRTS.GetZoomLimits()
		if cameraRTS.GetZoom() * 1000 >= maxZoom and CurrentMap.mapdata.IsAllowedToEnterOverview then
			if not self:IsThreadRunning("ZoomOutToOverview") then
				self:CreateThread("ZoomOutToOverview", function(self)
					Sleep(300)
					GetInGameInterface():SetMode("overview")
				end, self)
			end
		end
	elseif (shortcut == "-RightThumbDown" and not invertLook) or (shortcut == "-RightThumbUp" and invertLook) then
		if self:IsThreadRunning("ZoomOutToOverview") then
			self:DeleteThread("ZoomOutToOverview")
		end		
	--Focusing the on-screen notifications dialog	
	elseif shortcut == "+DPadLeft" and is_sel_mode and not IsOverviewMode() then
		DeleteThread(CancelAllNotificationsThread)
		CancelAllNotificationsThread = CreateRealTimeThread(function ()
			Sleep(800)
			CancelAllNotificationsThread = false
			local notifications = GetDialog("OnScreenNotificationsDlg")
			if notifications then
				notifications:CancelAllNotifications()
			end
		end)
	-- Game speed manipulation
	elseif GameSpeedShortcut(shortcut)=="break" then --pause
		return "break"
	elseif shortcut == "DPadUp" then
		UpdateInfobarVisibility("force")
		SetInfobarFocus("idFunding")
		HideGamepadCursor("HUDParts")
		return "break"
	elseif shortcut == "-DPadLeft" and is_sel_mode then
		if IsValidThread(CancelAllNotificationsThread) then
			DeleteThread(CancelAllNotificationsThread)
			local notifications = GetDialog("OnScreenNotificationsDlg")
			if notifications and #notifications.idNotifications > 0 then
				notifications:SetFocus(true)
			end
		end
		return "break"
	--Map switching
	elseif shortcut == "LeftTrigger-DPadDown" and  cursor then
		XGamepadShortcutLeftTrigger = true
		local hud = GetHUD()
		if hud and hud:ResolveId("idMapSwitch") then
			hud.idMapSwitch:SetFocus()
		end
		return "break"
	--Focusing the pin dialog
	elseif shortcut == "LeftShoulder" then
		local pins_dlg = GetDialog("PinsDlg")
		if terminal.desktop.keyboard_focus:IsWithin(pins_dlg)then
			pins_dlg:OnShortcut("LeftShoulder", source)
		elseif pins_dlg and #pins_dlg >= 3 then 
			pins_dlg[3]:SetFocus(true)
		end
		return "break"
	elseif shortcut == "RightShoulder" then
		local pins_dlg = GetDialog("PinsDlg")
		if terminal.desktop.keyboard_focus:IsWithin(pins_dlg)then
			pins_dlg:OnShortcut("LeftShoulder", source)
		elseif pins_dlg and #pins_dlg >= 3 then 
			pins_dlg[#pins_dlg]:SetFocus(true) 
		end
		return "break"
	elseif shortcut == "LeftThumbClick" then --Object cycling using thumb-stick clicks
		local obj = SelectedObj
		if SelectedObj and SelectedObj:IsKindOf("CycleMember") then
			SelectedObj:CyclePrev(true)
		elseif IsKindOf(obj, "Dome") then
			CycleDomes()
		elseif IsKindOf(obj, "Building") then
			SelectNextBuildingOfSameType(-1)
		else
			CycleRovers()
		end
		return "break"
--	elseif shortcut == "RightThumbClick" then
--		CycleRovers()
--		return "break"
	end
end

function InterfaceModeDialog:OnSetFocus()
	local pins = GetDialog("PinsDlg")
	if pins then pins:UpdateGamepadHint() end
	local notifs = GetDialog("OnScreenNotificationsDlg")
	if notifs then notifs:UpdateGamepadHint() end
	local infobar = GetDialog("Infobar")
	if infobar then infobar:UpdateGamepadHint() end
	ShowGamepadCursor("HUDParts")
end

function InterfaceModeDialog:OnKillFocus()
	local pins = GetDialog("PinsDlg")
	if pins then pins:UpdateGamepadHint() end
	local notifs = GetDialog("OnScreenNotificationsDlg")
	if notifs then notifs:UpdateGamepadHint() end
	local infobar = GetDialog("Infobar")
	if infobar then infobar:UpdateGamepadHint() end
	HideGamepadCursor("HUDParts")
end

function SetGetInGameInterfaceModeDlgFocus()
	local dlg = GetInGameInterfaceModeDlg()
	dlg:SetFocus(true,true)
end

function InterfaceModeDialog:AllowExitToOverview()
	return true
end