DefineClass.HUDClass = 
{
	__parents = { "XDrawCacheDialog" },
	FocusOnOpen = "",
	MarginPolicy = "FitInSafeArea",
	
	last_highlight = false,
	last_selected_middle = false,
	ZOrder = 50,
}

function HUDClass:Open(...)
	self:CreateThread("update_stats", function()
		while UICity do
			self:UpdateTimeButtons()
			self:UpdateHUDButtons()	
			Sleep(1000)
		end
	end)
	
	self:UpdateUIStyle()
	self.last_selected_middle = false
	XDialog.Open(self, ...)
end

function HUDClass:UpdateUIStyle()
	local visible = IsUIStyleUsingKeyboard()
	--self.idMiddle:SetVisible(visible)
	--self.idRight:SetVisible(visible)
end

function HUDClass:OnShortcut(shortcut,...)
	if string.find(shortcut,"LeftThumb") then
		return
	end
	return XDrawCacheDialog.OnShortcut(self, shortcut,...)
end
--gamepad mode

local function UpdateHUDUIStyle()
	local hud = GetHUD()
	if hud then
		hud:UpdateUIStyle()
	end
end

OnMsg.GamepadUIStyleChanged = UpdateHUDUIStyle
OnMsg.ControlSchemeChanged = UpdateHUDUIStyle
OnMsg.MouseConnected = UpdateHUDUIStyle
OnMsg.MouseDisconnected = UpdateHUDUIStyle

--hint highlighting

local HUDElementsWithHintHighlights

function HUDClass:UpdateHintHighlight(force)
	if not HUDElementsWithHintHighlights then
		HUDElementsWithHintHighlights = { }
		for name, child in ipairs(self) do
			if type(name) == "string" and IsKindOf(child, "XWindow") and string.ends_with(name, "Highlight") then
				local base_name = string.sub(name, 1, -9 - 1) --"Highlight" is 9 chars long
				HUDElementsWithHintHighlights[base_name] = name
			end
		end
	end

	local id = HintsGetHighlightedID(self.class)
	if not id then
		--hide highlighting
		if self:IsThreadRunning("HintHighlight") then
			for _,element_id in pairs(HUDElementsWithHintHighlights) do
				self[element_id]:SetVisible(false)
			end
			self.last_highlight = false
			self:DeleteThread("HintHighlight")
		end
	else
		--show/change highlighting
		local original = self[id]
		local element_id = HUDElementsWithHintHighlights[id]
		local element = rawget(self, element_id)
		if element and (element ~= self.last_highlight or force) then
			if original:IsVisible() then
				if self.last_highlight then
					self.last_highlight:SetVisible(false)
					self:DeleteThread("HintHighlight")
				end
				
				self.last_highlight = element
				element:SetVisible(true)
				self:CreateThread("HintHighlight", HintHighlightIconAnimation, element)
			else
				if self.last_highlight then
					self.last_highlight:SetVisible(false)
					self:DeleteThread("HintHighlight")
				end
			end
		end
	end
end

function OnMsg.OnScreenHintChanged(hint)
	local hud = GetHUD()
	if hud then
		hud:UpdateHintHighlight("force")
	end
end

--buttons & controls

function OnMsg.NewDay(day)
	local dlg = GetHUD()
	if dlg then
		--dlg.idSol:SetText(T{4031, "Sol <day>", day=day})
	end
end

function OnMsg.NewMinute(hour, minute)
	local dlg = GetHUD()
	if dlg then
		dlg:SetDayProgress(hour * const.MinutesPerHour + minute, hour)
	end
end

local day_start = 6 * const.MinutesPerHour
local day_end = 20 * const.MinutesPerHour
local day_length = const.HoursPerDay * const.MinutesPerHour
function HUDClass:SetDayProgress(value,  hour)
	local image
	local is_day
	if value > day_start and value < day_end then
		image = "UI/HUD/day_shine.tga"
		is_day = true
	else
		is_day = false
		image = "UI/HUD/night_shine.tga"
	end	
	
	--value is hour * const.MinutesPerHour + minute
	local rows = self.idDayIndicator.idDayFrame:GetRows()
	local columns = self.idDayIndicator.idDayFrame:GetColumns()
	if is_day then
		local max = 14 * const.MinutesPerHour
		local part = max/(rows*columns)
		local frame = (value - day_start)/part + 1
		self.idDayIndicator.idNightFrame:SetVisible(false)
		self.idDayIndicator.idDayFrame:SetRow(frame<columns and 1 or frame/columns + (frame%columns==0 and 0 or 1))
		self.idDayIndicator.idDayFrame:SetColumn(frame%columns~=0 and frame%columns or columns)
	else
		self.idDayIndicator.idNightFrame:SetVisible(true)
		local max = 10 * const.MinutesPerHour
		local part = max/(rows*columns)
		local frame, row, column
		if value <= day_start then
			frame = (rows*columns) - day_start/part + value/part + 1
		else
			frame = (value - day_end)/part + 1		
		end
		self.idDayIndicator.idDayFrame:SetRow(rows)
		self.idDayIndicator.idDayFrame:SetColumn(columns)
		self.idDayIndicator.idNightFrame:SetRow(frame<=columns and 1 or frame/columns + (frame%columns==0 and 0 or 1))
		self.idDayIndicator.idNightFrame:SetColumn(frame%columns~=0 and frame%columns or columns)
	end
end

function HUDUpdateTimeButtons()
	local dlg = GetHUD()
	if dlg then
		dlg:UpdateTimeButtons()
	end
end

function HUDClass:UpdateTimeButtons()
	self.idDayIndicator:OnContextUpdate(UIColony)
	local factor = GetTimeFactor()
	local paused = IsPaused() or factor == 0
	local speed_state = GetEstimatedGameSpeedState()
	self.idPause:SetToggled(paused)
	self.idPlay:SetToggled(speed_state == "play")
	self.idMedium:SetToggled(speed_state == "medium")
	self.idFast:SetToggled(speed_state == "fast" or speed_state == "ultra")
end

function GameSpeedShortcut(shortcut)
-- Game speed manipulation
	if shortcut == "RightThumbClick" or shortcut == "Space" or shortcut == "Pause" then --Slow down
		ToggleGamePausedState()
		return "break"
	elseif shortcut == "LeftTrigger-DPadRight" or shortcut == "+" or shortcut == "Numpad +"  then --Speed up
		XGamepadShortcutLeftTrigger = true
		ChangeGameSpeedState(1)
		return "break"
	elseif shortcut == "LeftTrigger-DPadLeft" or shortcut == "-" or shortcut == "Numpad -" then --Speed down
		XGamepadShortcutLeftTrigger = true
		ChangeGameSpeedState(-1)
		return "break"
	end
end

function HUDClass.UpdateDesatModifier(ctrl)
	if not ctrl:GetEnabled() then
		ctrl:AddInterpolation{id = "desat", type = const.intDesaturation, startValue = 255}
	else
		ctrl:RemoveModifier("desat")
	end
end

function HUDClass:UpdateHUDButtons()
	ObjModified(self)
	ObjModified(g_Classes.HUDClass)
	ObjModified("IndependenceProgress")
end

--button callbacks

function HUDClass.idBuildOnPress()
	if IsUIStyleUsingKeyboard() then
		g_BuildMenuHUDClicksCount = g_BuildMenuHUDClicksCount + 1
	end
	ToggleXBuildMenu(false, "close")
end

function HUDClass.idOverviewOnPress()
	if CurrentMap.mapdata.IsAllowedToEnterOverview and not GameState.IGMainMenu then
		ToggleOverviewMode()
	end
end

function HUDClass.idResupplyOnPress()
	if not IsValidThread(CameraTransitionThread) and not GameState.IGMainMenu then
		OpenDialog("Resupply")
	end
end

function HUDClass.idResearchOnPress()
	if not GameState.IGMainMenu then
		OpenResearchDialog()
	end
end

function HUDClass:GetCurrentResearchName()
	local current_research = UIColony and UIColony:GetResearchInfo()
	local tech = current_research and TechDef[current_research]
	return tech and tech.display_name or T(6868, "None")
end

function HUDClass:GetCurrentResearchProgress()
	return UIColony:GetResearchProgress()
end

function HUDClass.idColonyControlCenterOnPress()
	if not GameState.IGMainMenu then
		OpenCommandCenter()
	end
end

function HUDClass.idElectionsOnPress(alt)
	if not GameState.IGMainMenu then
		OpenElections(nil, nil, alt)
	end
end

function HUDClass.idHintsOnPress()
	if not GameState.IGMainMenu then
		OpenEncyclopedia(LastDisabledHint or "HintGameStart")
	end
end

function HUDClass.idMilestonesOnPress()
	if not GameState.IGMainMenu then
		if GetDialog("Milestones") then
			CloseDialog("Milestones")
		else
			OpenDialog("Milestones")
		end
	end
end

function HUDClass.idGoalsOnPress()
	if not GameState.IGMainMenu then
		OpenDialog("MissionProfileDlgRemastered")
	end
end

function HUDClass.idPlanetaryViewOnPress()
	if not GameState.IGMainMenu then
		if GetDialog("PlanetaryView") then
			ClosePlanetaryView()
		else
			OpenPlanetaryView()
		end
	end
end

function HUDClass.idRadioOnPress()
	if not GameState.IGMainMenu then
		OpenDialog("RadioStationDlg")
	end
end

function HUDClass.idMenuOnPress()
	if not GetDialog("PopupNotification") then
		OpenIngameMainMenu()
	end
end

local default_hint_texts = {
		T(692041045889, "Hold <imagescale_small><LT>/<imagescale_small><RT> Shortcuts"),
}
local default_hint_texts_overview = {		
		T(984239323607, "<imagescale_small><DPad> or <LS> Select a sector"),
		T(508964941964, "<imagescale_small><ButtonB> Exit Overview"),		
		T(692041045889, "Hold <imagescale_small><LT>/<imagescale_small><RT> Shortcuts"),
}

local default_hint_texts_LT ={
	T(813752870239, "<imagescale_small><DPadLeft><DPadRight> Change game speed"),
	T(908393343140, "<imagescale_small><DPadUp> Overview"),
	T(255787739642, "<imagescale_small><ButtonX> Research"),
	T(174886893657, "<imagescale_small><ButtonY> Resupply"),
}

local default_hint_texts_RT ={
	T(264190597116, "<imagescale_small><ButtonA> Build Cables"),
	T(358323392908, "<imagescale_small><ButtonX> Build Pipes"),
	T(615711286816, "<imagescale_small><ButtonY> Build Tracks"),
	T(365821798610, "<imagescale_small><ButtonB> Salvage mode"),
}

function UpdateHintPanel()
	local hud = GetHUD()
	if hud then
		hud:UpdateHintPanel()
	end	
end

function OnMsg.GamepadUIStyleChanged()
	UpdateHintPanel()
end

function OnMsg.SelectedObjChange(obj)
	UpdateHintPanel()	
end

function GetSelectedObjActions(hint_texts)
	local added = {}
	local press_param = {}
	for _, action in ipairs(XShortcutsTarget.actions) do
		if action.ActionToolbar == "SelectedObj" 
			and action.ActionGamepad ~= "" 			
		then
			local enabled, ipbutton = action:ActionState(XShortcutsTarget)
			if enabled~="disabled" and (not action.ActionId or not added[action.ActionId]) and (not action.OnPressParam or action.OnPressParam == "" or not press_param[action.OnPressParam]) then
				local hint_text
				if action.ActionId=="actionMoveInteract" or action.ActionId=="actionAssignToBuilding" or action.ActionId=="actionReassignDrone" then
				elseif action.ActionId=="actionPriority" then
					hint_text = T{652466791765, "<imagescale_small><ShortcutName(actionId)>/<imagescale_small><DPadDown> <name>", actionId = action.ActionId, name = action.ActionName }
				elseif( action.ActionId=="actionIPAction_rtA" 
					 or action.ActionId=="actionIPAction_rtB" 
					 or action.ActionId=="actionIPAction_rtX" 
					 or action.ActionId=="actionIPAction_rtY") 
					 and ipbutton then
					hint_text = T{808665542244, "<imagescale_small><GamepadShortcutName(shortcut)> <name>",  shortcut = action.ActionGamepad, name = ipbutton.RolloverTitle }--Untranslated(action.ActionId)..
				elseif action.ActionId~="actionTogglePin" and action.ActionId~="actionCopyBuilding" then
					hint_text = T{788521344584, "<imagescale_small><ShortcutName(actionId)> <name>", actionId =  action.ActionId , name = action.ActionName}
				end
				if action.OnPressParam then
					press_param[action.OnPressParam] = true
				end
				added[action.ActionId] = true				
				hint_texts[#hint_texts + 1] = hint_text
			end	
		end
	end
end

function HUDClass:UpdateHintPanel()
	local text_ctrl = self.idHintPanel.idText
	local bm = GetDialog("XBuildMenu")
	local pins = GetDialog("PinsDlg")
	local xstate = XInput.CurrentState[0]
	local LT_pressed = (xstate.LeftTrigger or 0) > XInput.GetButtonTreshold("LeftTrigger")		
	local RT_pressed = (xstate.RightTrigger or 0) > XInput.GetButtonTreshold("RightTrigger") 
	
	if IsUIStyleUsingKeyboard() or (bm and bm.window_state~="destroying") then
		self.idHintPanel:SetVisible(false)
		text_ctrl:SetText("")
		if pins then 
			pins:InvalidateLayout()
		end
		return 
	end
	self.idHintPanel:SetVisible(true)
	local hint_texts = IsOverviewMode() and default_hint_texts_overview or default_hint_texts
	
	local focus = self.desktop:GetKeyboardFocus()
	local infopanel = GetDialog("Infopanel") 
	if infopanel then
		hint_texts = {}
		if focus and focus:IsWithin(infopanel) then
			hint_texts[#hint_texts + 1] = T(589680030724, "<imagescale_small><DPad> Navigate Info Panel")
			if self.context:GetPropertyMetadata("UIWorkRadius") or self.context:GetPropertyMetadata("UIRange") then
				hint_texts[#hint_texts + 1] = T(7680, "<imagescale_small><LB> / <imagescale_small><RB>    Decrease / increase service radius")
			end
			if self.context:IsKindOf("CycleMember") then
				hint_texts[#hint_texts + 1] = T(7681, "<imagescale_small><LB> / <imagescale_small><RB>    Previous / next colonist")
			end
	
			GetSelectedObjActions(hint_texts)
			hint_texts[#hint_texts + 1] = T(129514553321, "<imagescale_small><ButtonB> Exit Info Panel")
		else
			hint_texts[#hint_texts + 1] = T(849682882486, "<imagescale_small><DPadRight> Enter Info Panel")
			local txt = ""
			local igi = GetInGameInterface()
			if igi and igi.mode_dialog:IsKindOf("UnitDirectionModeDialog") then
				txt = igi.mode_dialog:GetCursorHintText()
			end
			if txt and txt~="" and txt~= Untranslated("\n") then
				hint_texts[#hint_texts + 1] = txt
			end	
			GetSelectedObjActions(hint_texts)
			hint_texts[#hint_texts + 1] = T(520727943325, "<imagescale_small><ButtonB> Deselect")
		end
	elseif  LT_pressed then
		 hint_texts = default_hint_texts_LT
	elseif  RT_pressed then
		hint_texts = default_hint_texts_RT		
	end

	text_ctrl:SetText(table.concat(hint_texts, "\n"))
	if pins then 
		pins:InvalidateLayout()
	end
end
--others

GameVar("UISpeedState", "play")

function ChangeGameSpeedState(delta)
	local is_gamepad = IsUIStyleUsingGamepad()-- without pause and cycle 
	local states = {"pause", "play", "medium", "fast"}
	if IsDevelopmentSandbox() then
		states[#states + 1] = "ultra"
	end
	if table.find(states, delta) then
		SetGameSpeedState(delta)
		return
	end
	local idx = table.find(states, UISpeedState)
	local new_idx = idx + delta
	new_idx = Clamp(idx + delta, 1, #states)
	if new_idx ~= idx then
		local new_state = states[new_idx]
		SetGameSpeedState(new_state)
	end
end

function ChangeGameSpeedStateIndicator(delta)
	local states 
	states = {"pause", "play", "medium", "fast"}
	if IsDevelopmentSandbox() then
		states[#states + 1] = "ultra"
	end
	local idx = table.find(states, UISpeedState)
	local new_idx = idx + delta
	if new_idx>#states then new_idx = 1 end
	if new_idx<1       then new_idx = #states end
	if new_idx ~= idx then
		local new_state = states[new_idx]
		SetGameSpeedState(new_state)
	end	
end

local SpeedToImage = {
	["pause"]  = "UI/IconsRemaster/speed_pause",
	["play"]   = "UI/IconsRemaster/speed_normal",
	["medium"] = "UI/IconsRemaster/speed_fast",
	["fast"]   =  "UI/IconsRemaster/speed_double_fast",
	["ultra"]  =  "UI/IconsRemaster/speed_double_fast",
}

function GetSpeedStateToImage(state)
	state = state or "play"
	return SpeedToImage[state]
end

function ToggleGamePausedState()
	if GetTimeFactor() == 0 then
		UIColony:SetGameSpeed(false)
		UISpeedState = GetEstimatedGameSpeedState()
	else
		UIColony:SetGameSpeed(0)
		UISpeedState = "pause"
	end
end

function SetGameSpeedState(speed)
	HintDisable("HintGameSpeed")
	local hud = GetHUD()
	if not hud then
		return
	end
	if speed == "pause" then
		ToggleGamePausedState()
	elseif speed == "play" then
		UIColony:SetGameSpeed(1)
	elseif speed == "medium" then
		UIColony:SetGameSpeed(const.mediumGameSpeed)
	elseif speed == "fast" then
		UIColony:SetGameSpeed(const.fastGameSpeed)
	elseif speed == "ultra" then
		UIColony:SetGameSpeed(const.ultraGameSpeed)
	end
	UISpeedState = speed
end

function GetEstimatedGameSpeedState()
	local time_factor = GetTimeFactor()
	if IsPaused() or time_factor==0 then
		return "paused"
	elseif time_factor > 0 and time_factor < const.DefaultTimeFactor * const.mediumGameSpeed then
		return "play"
	elseif time_factor >= const.DefaultTimeFactor * const.mediumGameSpeed and time_factor < const.DefaultTimeFactor * const.fastGameSpeed then
		return "medium"
	elseif time_factor >= const.DefaultTimeFactor * const.fastGameSpeed and time_factor < const.DefaultTimeFactor * const.ultraGameSpeed then
		return "fast"
	elseif time_factor >= const.DefaultTimeFactor * const.ultraGameSpeed then
		return "ultra"
	end
end

function TogglePause()
	local factor = GetTimeFactor() / const.DefaultTimeFactor
	if UIColony then
		if factor == 0 then
			UIColony:SetGameSpeed() -- restore to last speed
		else
			UIColony:SetGameSpeed(0)
		end
	end
end

function OnMsg.GatherFXActions(list)
	list[#list + 1] = "Overlays"
end

function GetHUD()
	return GetDialog("HUD")
end

DefineClass.HUDButton = {
	__parents = { "XContextWindow" },
	properties = {
		{ category = "HUD", id = "Image", editor = "ui_image", default = "" },
		{ category = "HUD", id = "ImageShine", editor = "ui_image", default = "" },
		{ category = "HUD", id = "FXMouseIn", editor = "text", default = "UIButtonMouseIn" },
		{ category = "HUD", id = "FXPress", editor = "text", default = "" },
		{ category = "HUD", id = "Rows", editor = "number", default = 1 },
		{ category = "HUD", id = "OnPress", editor = "func", params = "self, gamepad" },
		{ category = "HUD", id = "OnAltPress", editor = "func", params = "self, gamepad" },
		{ category = "HUD", id = "OnContextUpdate", editor = "func", params = "self, context, ..." },
		{ category = "HUD", id = "ImageScale", editor = "number", default = 1000 },
	},
	selected = false,
}

function HUDButton:OnContextUpdate(context, ...)
end

function HUDButton:OnPress(gamepad)
end

function HUDButton:OnAltPress(gamepad)
end

function HUDButton:GetButtonAndHighLight()
	local btn = self[1]
	local img = self[2]
	return btn, img
end

function HUDButton:Open()
	local btn,img = self:GetButtonAndHighLight()
	
	local id = self.Id
	self:SetId("")
	btn:SetId(id)
	img:SetId(id .. "Highlight")
	
	btn:SetImage(self.Image)
	img:SetImage(self.ImageShine)
	btn:SetFXPress(self.FXPress)
	btn:SetRows(self.Rows)
	btn:SetOnPress(self.OnPress)
	btn:SetOnAltPress(self.OnAltPress)
	btn:SetOnContextUpdate(self.OnContextUpdate)
	btn:SetImageScale(point(self.ImageScale, self.ImageScale))
	btn:SetContext(self:GetContext())
	
	btn:SetRolloverText(self.RolloverText)
	btn:SetRolloverDisabledText(self.RolloverDisabledText)
	btn:SetRolloverTitle(self.RolloverTitle)
	btn:SetRolloverDisabledTitle(self.RolloverDisabledTitle)
	btn:SetRolloverHint(self.RolloverHint)
	btn:SetRolloverHintGamepad(self.RolloverHintGamepad)
	btn.RolloverAnchor = self.RolloverAnchor
	btn.RolloverAnchorId = self.RolloverAnchorId
	
	btn.OnSetFocus =  function(this, focus)
		XToggleButton.OnSetFocus(this, focus)
		this:SetSelected(true)
		if  IsUIStyleUsingGamepad() then
			self:OnMouseEnter()
		end
	end
	btn.OnKillFocus =  function(this)
		XToggleButton.OnKillFocus(this)
		this:SetSelected(false)
		if  IsUIStyleUsingGamepad() then
			self:OnMouseLeft()
		end
	end
	btn.SetSelected =  function(this, selected)
		this:SetFocus(selected)
		self.selected = selected
		local rollover = this.rollover
		rollover = rollover or selected
		this:SetRollover(rollover)
		if selected then
			local hud = GetHUD()
			if hud and hud.idMiddle:GetVisible() then
				hud.last_selected_middle = this.Id
			end
		end
	end
end

