DefineClass.OnScreenIndication = {
	__parents = { "XDialog" },
	mode = "no_mode",
	temp_icon_remove = 0,
	Margins = box(200,80,200,100),
	MarginPolicy = "AddSafeArea",
	FocusOnOpen = "",
	ZOrder = 1, 
	Dock = "box",
}

local mode_to_img = {
	no_mode = false,
	play = "UI/Onscreen/onscreen_normalspeed.tga",
	medium = "UI/Onscreen/onscreen_fastspeed.tga",
	fast = "UI/Onscreen/onscreen_super_fastspeed.tga",
	ultra = "UI/Onscreen/onscreen_super_fastspeed.tga",
	paused = "UI/Onscreen/onscreen_pause.tga",
}

function OnScreenIndication:Init()
	XImage:new({
		Id = "idImage",
		Image = "UI/Onscreen/onscreen_pause.tga",
		FadeInTime = 200,
		FadeOutTime = 200,
		HAlign = "center",
		VAlign = "top",
		ScaleModifier = point(700,700),
	}, self)
	self:CreateThread(function()
		while true do
			self:UpdateIcon()
			Sleep(500)
		end
	end)
end

function OnScreenIndication:GetTimeMode()
	return GetEstimatedGameSpeedState()
end

function OnScreenIndication:UpdateIcon()
	local time_mode = self:GetTimeMode()
	local mode = time_mode
	local img = mode_to_img[mode or self.mode]
	if img then
		self.idImage:SetImage(img)
	end
	if time_mode == "paused" then
		self.idImage:SetVisible(true)
	elseif self.mode ~= time_mode then
		self.temp_icon_remove = RealTime() + 3000
		self.idImage:SetVisible(true)
	elseif self.temp_icon_remove < RealTime() then
		self.idImage:SetVisible(false)
	end
	self.mode = mode
end

DefineClass.MarsPauseDlg = {
	__parents = {"XDialog"},
	FadeInTime = 300,
	FadeOutTime = 300,
	FocusOnOpen = "",
	ZOrder = -1,
	Dock = "box",
}

function MarsPauseDlg:Init()
	XImage:new({
		Id = "idVignette",
		Image = "UI/Vignette.tga",
		ImageFit = "stretch",
	}, self)
	self.idVignette:SetTransparency(155)
	XVignetteOverlay:new({}, self)
end

function MarsPauseDlg:Close()
	XWindow.Close(self)
end

function MarsPauseDlg:ForceDelete()
	--delete the dialog during fade out interpolation
	local modifier = self:FindModifier("fade")
	if modifier then
		modifier.on_complete = function() end
	end
	self:delete()
end

DialogsHidingPauseDlg = {
	["Resupply"] = true,
	["PlanetaryView"] = true,
	["MissionProfileDlgRemastered"] = true,
	["IGMainMenu"] = true,
	["Milestones"] = true,
	["RadioStationDlg"] = true,
	["ColonyControlCenter"] = true,
}

local function ShouldHidePauseDlg()
	local hide = false
	local dlgs = ListDialogs()
	for _, open_dlg in ipairs(dlgs) do
		if DialogsHidingPauseDlg[open_dlg] then
			hide = true
			break
		end
	end
	return hide
end

function ShowPauseDialog(bShow, force)
	if bShow then
		local dlg = GetMarsPauseDlg()
		if not dlg or dlg and dlg.window_state == "closing" then
			if dlg then
				dlg:ForceDelete()
			end
			dlg = OpenMarsPauseDlg()
		elseif dlg and ShouldHidePauseDlg() then
			dlg:SetVisible(false)
		end
	else
		if IsEditorActive() or force then
			CloseMarsPauseDlg()
		elseif GetTimeFactor() > 0 then
			Msg("MarsResume")
		else
			local dlg = GetMarsPauseDlg()
			if dlg and not ShouldHidePauseDlg() then
				dlg:SetVisible(true)
			end
		end
	end
end

function OpenMarsPauseDlg()
	if not ShouldHidePauseDlg() and GameState.gameplay then
		return OpenDialog("MarsPauseDlg", GetInGameInterface() or terminal.desktop)
	end
end

function GetMarsPauseDlg()
	return GetDialog("MarsPauseDlg")
end

function OnMsg.MarsPause()
	ShowPauseDialog(true)
end

function OnMsg.MarsResume()
	CloseMarsPauseDlg()
end

function OnMsg.DoneGame()
	local dlg = GetMarsPauseDlg()
	if dlg then
		dlg:SetFadeOutTime(0)
		CloseMarsPauseDlg()
	end
end

function CloseMarsPauseDlg()
	CloseDialog("MarsPauseDlg")
end
