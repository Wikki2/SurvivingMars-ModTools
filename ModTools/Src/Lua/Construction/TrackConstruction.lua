DefineClass.TrackGridConstructionDialog = {
	__parents = {
		"InterfaceModeDialog"
	},
	mode_name = "track_grid",
	MouseCursor = "UI/Cursors/CablePlacement.tga",
	success_sound = "CableConstructionSuccess",
	grid_elements_require_construction = true,
	is_construction = true,
}

function TrackGridConstructionDialog:Init()
	for k, v in pairs(self.context) do
		self[k] = v
	end
	HexGridActivate(true, 130 * guim)
	self:SetModal(true)
	HideGamepadCursor("construction")
	ShowResourceIcons("construction")
	if IsUIStyleUsingGamepad() then
		self:CreateThread("GamepadCursorUpdate", UpdateConstructionCursorObject, GetTracksConstructionController())
	end
end

function OpenTrackConstructionInfopanel()
	local obj = GetTracksConstructionController()
	local constr_dlg = GetInGameInterfaceModeDlg()
	if obj and constr_dlg and constr_dlg:IsKindOf("TrackGridConstructionDialog") then
		OpenXInfopanel(constr_dlg, obj, "ipGridConstruction")
	end
end

function TrackGridConstructionDialog:Open(...)
	InterfaceModeDialog.Open(self, ...)
	local city = UICity
	local controller = GetTracksConstructionController(city)
	controller:SetMode(self.mode_name)
	controller.grid_elements_require_construction = self.grid_elements_require_construction
	controller.last_update_hex = false
	self:OnMousePos()
	DelayedCall(0, OpenTrackConstructionInfopanel)
	Msg("TrackConstruction", true)
end

function TrackGridConstructionDialog:Close(...)
	InterfaceModeDialog.Close(self, ...)
	while not GetTracksConstructionController():Deactivate() do
	end
	HexGridRestore()
	ShowGamepadCursor("construction")
	HideResourceIcons("construction")
	if self:IsThreadRunning("GamepadCursorUpdate") then
		self:DeleteThread("GamepadCursorUpdate")
	end
	local dlg = GetHUD()
	if dlg then
		dlg.idtxtConstructionStatus:SetVisible(false)
	end
	Msg("TrackConstruction", false)
end

function TrackGridConstructionDialog:TryPlace(pos)
	if GetTracksConstructionController():Activate(HexGetNearestCenter(pos)) then
		PlayFX(self.success_sound, "start")
	else
		PlayFX("ConstructionFail", "start")
	end
end

function TrackGridConstructionDialog:OnMouseButtonDown(pt, button)
	if button == "L" then
		self:TryPlace(GetTerrainCursor())
	elseif button == "R" then
		if GetTracksConstructionController():Deactivate(pt) then
			PlayFX("GridConstructionCancel", "start")
			CloseModeDialog()
			return "break"
		end
	elseif button == "M" then
		self:ToggleBuildDirection()
		return "break"
	end
end

function TrackGridConstructionDialog:OnMousePos(pt)
	local terrain_pos = GetConstructionTerrainPos()
	if CurrentMap:IsPointInBounds(terrain_pos) then
		GetTracksConstructionController():UpdateCursor(terrain_pos)
	end
	return "break"
end

function TrackGridConstructionDialog:ToggleBuildDirection()
	GetTracksConstructionController():Rotate()
end

function TrackGridConstructionDialog:OnKbdKeyDown(virtual_key)
	if virtual_key == const.vkEsc then
		self:OnMouseButtonDown(nil, "R")
		return "break"
	end
end

function TrackGridConstructionDialog:OnShortcut(shortcut, source)
	if shortcut == "ButtonA" or shortcut == "LeftTrigger-ButtonA" then
		self:TryPlace(GetTerrainGamepadCursor())
		return "break"
	elseif shortcut == "ButtonB" then
		self:OnMouseButtonDown(nil, "R")
		return "break"
	elseif shortcut == "LeftShoulder" then
		self:ToggleBuildDirection()
		return "break"
	elseif shortcut == "RightShoulder" then
		self:ToggleBuildDirection()
		return "break"
	elseif shortcut == "Back" and DismissCurrentOnScreenHint() then
		return "break"
	end
end

function TrackGridConstructionDialog:OnMouseWheelForward(...)
	GetTracksConstructionController():UpdateShortConstructionStatus()
	return "continue"
end

function TrackGridConstructionDialog:OnMouseWheelBack(...)
	GetTracksConstructionController():UpdateShortConstructionStatus()
	return "continue"
end