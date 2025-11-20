PopupPropagateShortcuts = {
	["Ctrl-F1"] = true,
	["F9"] = true,
	["F11"] = true,
	["Shift-F11"] = true,
	["-PrtScr"] = true,
	["Alt-X"] = true,
	["Alt-Shift-C"] = true,
}

DefineClass.XMarsMessageBox =
{
	__parents = {"XDialog"},
	ZOrder = 1000001,
	ContextUpdateOnOpen = true,
	
	template = false,
	override_valign = false,
	--Margins = box(0, 300, 0, 50),
	MarginPolicy = "AddSafeArea",
}

function XMarsMessageBox:Init()
	local template = "MarsMessageBox"
	if XTemplates[self.template] then
		template = self.template
	end
	XTemplateSpawn(template, self, self.context)
end

function XMarsMessageBox:OnContextUpdate(context, ...)
	self.idTitle:SetText(context.title ~= "" and context.title or T(11678, "Notification"))
	if not context.popup_notification then
		self.idDescription:SetText(context.text)
	else
		SetPopupNotificationText(self, context)
	end

	if context.image and context.image ~= "" then
		local background = self:ResolveId("idBackground")
		if background then
			background:SetImage(context.image)
		end
	end
end

function XMarsMessageBox:Open(...)
	PlayFX("Popup", "start")
	Msg("MessageBoxPreOpen")
	XDialog.Open(self, ...)
	self:SetModal()
	local context = self.context
	if (IsUIStyleUsingGamepad() or (context and context.force_ui_style == "gamepad")) then
		local list = self.idList
		if context.initial_focus then
			list:SetSelection(context.initial_focus)
		elseif not list.focused_item then
			list:SetInitialSelection("force_ui_style")
		end
	end
	if not self.context.popup_notification then
		g_OpenMessageBoxes[self] = true
		ShowMouseCursor(self)
	else
		PopupNotificationBegin(self, context)
	end
	Msg("MessageBoxOpened")
end

function XMarsMessageBox:SetLayoutSpace(x, y, width, height)
	-- align up from the bottom safe area margin if it doesn't fit (this will eat up space from the image on the top)
	local safe_area_x1, safe_area_y1, safe_area_x2, safe_area_y2 = self:GetSafeArea()
	self.VAlign = self.override_valign or self.measure_height > safe_area_y2 - safe_area_y1 and "bottom" or "center"
	XWindow.SetLayoutSpace(self, x, y, width, height)
end

function XMarsMessageBox:Close(...)
	PlayFX("Popup", "end")
	if not self.context.popup_notification then
		g_OpenMessageBoxes[self] = nil
		HideMouseCursor(self)
	else
		PopupNotificationEnd(self, ...)
	end
	XDialog.Close(self, ...)
	Msg("MessageBoxClosed")
end

function XMarsMessageBox:PreventClose()
	self.idList:SetVisible(false)
	self.OnShortcut = function() end
end

----- Message

function GetMarsMessageBox()
	return GetDialog("MarsMessageBox")
end

function CreateMarsMessageBox(caption, text, ok_text, parent, image, context, template)
	parent = parent or terminal.desktop
	local subcontext = SubContext(context, {
		title = caption,
		text = text,
		image = image,
		no_ccc_button = true,
	})
	local actions = {}
	actions[#actions + 1] = XAction:new({
		ActionId = "idOk",
		ActionName = ok_text or T(6877, "OK"),
		ActionShortcut = "Escape",
		ActionShortcut2 = "Enter",
		ActionGamepad = "ButtonA",
		ActionIcon = "UI/CommonNew/message_box_ok.tga",
		ActionToolbar = "MessageButtons",
		OnActionEffect = "close",
	})
	local msg = XMarsMessageBox:new({actions = actions, template = template}, parent, subcontext)
	msg.OnShortcut = function(self, shortcut, source)
		if shortcut == "1" then
			self:Close()
			return "break"
		end
		local res = XDialog.OnShortcut(self, shortcut, source)
		return not PopupPropagateShortcuts[shortcut] and not shortcut:starts_with("+") and "break" or res
	end
	msg:Open()
	return msg
end

function CreateMessageBox(parent, caption, text, ok_text, obj, template)
	return CreateMarsMessageBox(caption, text, ok_text, parent, nil, obj, template)
end

--function should always be called from a thread
function WaitMarsMessage(parent, caption, text, ok_text, image, context, template)
	local msg = CreateMarsMessageBox(caption, text, ok_text, parent, image, context, template)
	local result, dataset, xInputStateAtClose = msg:Wait()
	return result, dataset, xInputStateAtClose
end

function WaitMessage(parent, caption, text, ok_text, obj, template)
	return WaitMarsMessage(parent, caption, text, ok_text, nil, obj, template)
end

----- Question

function CreateMarsQuestionBox(caption, text, ok_text, cancel_text, parent, image, context, template)
	parent = parent or terminal.desktop
	local subcontext = SubContext(context, {
		title = caption,
		text = text,
		image = image,
		no_ccc_button = true,
	})
	local actions = {}
	actions[#actions + 1] = XAction:new({
		ActionId = "idOk",
		ActionName = ok_text or T(6878, "OK"),
		ActionShortcut = "Enter",
		ActionShortcut2 = "1",
		ActionIcon = "UI/CommonNew/message_1.tga",
		ActionToolbar = "MessageButtons",
		OnAction = function(self, host, source)
			host:Close("ok")
		end
	})
	actions[#actions + 1] = XAction:new({
		ActionId = "idCancel",
		ActionName = cancel_text or T(6879, "Cancel"),
		ActionShortcut = "Escape",
		ActionShortcut2 = "2",
		ActionIcon = "UI/CommonNew/message_2.tga",
		ActionToolbar = "MessageButtons",
		OnAction = function(self, host, source)
			host:Close("cancel")
		end
	})
	local msg = XMarsMessageBox:new({actions = actions, template = template}, parent, subcontext)
	msg.OnShortcut = function(self, shortcut, source)
		local res = XDialog.OnShortcut(self, shortcut, source)
		return not PopupPropagateShortcuts[shortcut] and not shortcut:starts_with("+") and "break" or res
	end
	msg:Open()
	return msg
end

-- returns "ok", "cancel"  or false (if killed prematurely)
function WaitMarsQuestion(parent, caption, text, ok_text, cancel_text, image, context, template)
	local msg = CreateMarsQuestionBox(caption, text, ok_text, cancel_text, parent, image, context, template)
	local result, dataset, xInputStateAtClose = msg:Wait()
	return result, dataset, xInputStateAtClose
end

function WaitQuestion(parent, caption, text, ok_text, cancel_text, obj, template)
	return WaitMarsQuestion(parent, caption, text, ok_text, cancel_text, nil, obj, template)
end

----- Overrides and other members for the "Switch to controller?" question box (special case)

if FirstLoad then
	SwitchToControllerQuestionThread = false
	SwitchControlSchemeQuestionThread = false
end

local except_dlg = {
	["OnScreenHintDlg"] = true,
	["MarsPauseDlg"] = true,
	["OverviewMapCurtains"] = true,
	["PlanetaryView"] = true,
}

function OnUIStyleChangedDialogs()
	local igi = GetInGameInterface()
	for name, dlg in pairs(Dialogs) do
		if type(name) == "string" then	
			local host = GetActionsHost(dlg)
			if host then
				local action_bar = GetChildrenOfKind(host, "XToolBar")
				if action_bar then
					host:UpdateActionViews(action_bar)
				end
			end	
			if igi and not dlg:IsWithin(igi) and dlg ~= igi.mode_dialog and not except_dlg[name] then
				local mode = dlg:GetMode()
				if mode and mode~="" then
					if mode~="Options" then
						dlg:SetMode(mode, dlg.mode_param)
					end
				end
			end	
			if dlg:HasMember("OnGamepadUIStyleChanged") then
				dlg:OnGamepadUIStyleChanged()
			end
		end
	end		
end
--[[
local function RollBackDialogs()
	if GameState.gameplay then --during gameplay phase
		--close all dialogs and leave only InGameInterface
		local igi = GetInGameInterface()
		local dlgs_to_close = { }
		for name,dlg in pairs(Dialogs) do
			if type(name) == "string" then
				--hints dlg can change its parent
				if not dlg:IsWithin(igi) and dlg ~= igi.mode_dialog and name ~= "OnScreenHintDlg" and name ~= "MarsPauseDlg" and name ~= "OverviewMapCurtains" or name == "PlanetaryView" then
					dlgs_to_close[#dlgs_to_close + 1] = dlg
					--also remove popups, which are children to this dialog
					for i = #g_PopupQueue, 1, -1 do
						if 	g_PopupQueue[i].parent == dlg then
							table.remove(g_PopupQueue, i)
						end
					end
				end
			end
		end
		for i,dlg in ipairs(dlgs_to_close) do
			if dlg.window_state ~= "destroying" then
				dlg:Close()
			end
		end
	else --in pregame menu
		local main_menu = GetPreGameMainMenu()
		if main_menu then
			CloseDialog("Achievements")
			if main_menu:GetMode() == "Mission" then
				main_menu:SetMode("Mission")
			else
				main_menu:SetMode("")
			end
		end
	end
end
--]]
function ShowControlsSwitchQuestion(parent)		
	AccountStorage.Options.ControlScheme = "gamepad"
	ChangeGamepadUIStyle({ "gamepad" })
	SaveAccountStorage(5000)
	OnUIStyleChangedDialogs()
end

local oldMouseEvent = XDesktop.MouseEvent
function XDesktop:MouseEvent(event, ...)
	return oldMouseEvent(self, event, ...)
end

function CloseAllMessagesAndQuestions()
	for window,dummy in pairs(g_OpenMessageBoxes) do
		if window.window_state ~= "destroying" then
			window:Close()
		end
	end
end

function AreMessageBoxesOpen()
	return next(g_OpenMessageBoxes) or GetDialog("PopupNotification")
end

-- trancparency reasons
if FirstLoad then
	g_UINoTransparencyReasons = {}	
end

function SetNoTransparencyUIReason(ctrl, value)
	if value then
		table.insert_unique(g_UINoTransparencyReasons, ctrl)
	else
		table.remove_entry(g_UINoTransparencyReasons, ctrl)
	end
end

DefineClass.MarsDialog =
{
	__parents = {"XDialog"},
	properties = {
		{ category = "General", id = "NoTransparentMsgs", editor = "bool", default = false },
	}	
}

function MarsDialog:Open(...)
	self:SetNoTransparentMsgs(self.NoTransparentMsgs)
	XDialog.Open(self,...)
end

function MarsDialog:Done(...)
	table.remove_entry(g_UINoTransparencyReasons,self)
	return XDialog.Done(self,...)
end

function MarsDialog:SetNoTransparentMsgs(value)
	SetNoTransparencyUIReason(self, value)
	self.NoTransparentMsgs = value
end