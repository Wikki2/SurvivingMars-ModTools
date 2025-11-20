if FirstLoad then
	HideGamepadCursorReasons = false
end

function ShowGamepadCursor(reason)
	if reason and HideGamepadCursorReasons then
		HideGamepadCursorReasons[reason] = nil
	end
	
	if IsUIStyleUsingGamepad() and not ChangingMap and GetInGameInterface() and g_GamepadObjects then
		if not HideGamepadCursorReasons or not next(HideGamepadCursorReasons) then
			local hud = GetHUD()
			if hud then
				hud.idtxtConstructionStatus:SetVisible(true)
			end	
			OpenDialog("GamepadCursorDlg", GetInGameInterface())
		end
		hr.CameraRTSRelativeZoomingMode = 0
	end
end

function HideGamepadCursor(reason)
	if reason then
		HideGamepadCursorReasons = HideGamepadCursorReasons or {}
		HideGamepadCursorReasons[reason] = true
	end
	local hud = GetHUD()
	if hud then
		hud.idtxtConstructionStatus:SetVisible(false)
	end	
	CloseDialog("GamepadCursorDlg")
	hr.CameraRTSRelativeZoomingMode = 1
end

function IsHybridGamepadCursorHidden()
	return HideGamepadCursorReasons and HideGamepadCursorReasons["HybridNoInput"]
end

function LockHRXboxLeftThumb(reason)
	if not (HideGamepadCursorReasons or empty_table)[reason] then
		hr.XBoxLeftThumbLocked = hr.XBoxLeftThumbLocked + 1
	end
	HideGamepadCursor(reason)
end

function UnlockHRXboxLeftThumb(reason)
	if (HideGamepadCursorReasons or empty_table)[reason] then
		hr.XBoxLeftThumbLocked = hr.XBoxLeftThumbLocked - 1
		assert(hr.XBoxLeftThumbLocked >= 0)
	end
	ShowGamepadCursor(reason)
end

function CalculateGamepadCursorSize(img)
	local GetPosLookAt =
		cameraRTS.IsActive() and cameraRTS.GetPosLookAt or
		cameraMax.IsActive() and cameraMax.GetPosLookAt
	if not GetPosLookAt then return end

	local pos, lookat = GetPosLookAt()
	local dz = abs(pos:z() - lookat:z())
	local d = pos:Dist(lookat)
	local aspect = MulDivRound(dz, 1000, d)	-- aspect is cos function of camera tilt angle
	
	return MulDivRound(img.parent.box:sizex(), aspect*100, 100*GetUIScale())
end

function GetGamepadCursor()
	return GetDialog("GamepadCursorDlg")
end

function OnMsg.GameEnterEditor()
	HideGamepadCursor("editor")
end

function OnMsg.GameExitEditor()
	ShowGamepadCursor("editor")
end

function UseGamepadUI()
	return IsUIStyleUsingGamepad() and not IsHybridGamepadCursorHidden()
end

function OnMsg.ControlSchemeChanged()
	ShowGamepadCursor("HybridNoInput")
end
