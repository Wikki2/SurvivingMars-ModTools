DefineClass.OnScreenNotificationsDlg =
{
	__parents = {"XDialog"},
	Margins = box(60,100,0,220),
	FocusOnOpen = "",
	HAlign = "left",
	VAlign = "top",
	MarginPolicy = "AddSafeArea",
	gamepad_selection = false,
}

function OnScreenNotificationsDlg:Init()
	XWindow:new({
		Id = "idNotifications",
		LayoutMethod = "VOverlappingList",
		LayoutVSpacing = 6,
		IdNode = true,
	}, self)
	local gamepad_controls = XWindow:new({
		Id = "idGamepadControls",
		Dock = "bottom",
		MinWidth = 450,
		MaxWidth = 450,
		FoldWhenHidden = true,
	}, self)
	local rollover = NotificationsHintPanel:new({}, gamepad_controls)
	rollover:SetVisible(false)
end

function OnScreenNotificationsDlg:UpdateRollover()
	local selection = self.gamepad_selection
	local notif = selection and self.idNotifications[selection]
	if not notif then
		return
	end
	
	local descr = {T(7548, "<DPadUp> Navigate <DPadDown>")}
	
	local can_activate = notif.can_be_activated
	if can_activate then
		descr[#descr + 1] = T(7888, "<ButtonA> Expand")
	end
	
	if notif:IsDismissable() then
		descr[#descr + 1] =  T(7889, "<ButtonX> Dismiss")
	end
	if self.idText then
		self.idText:SetText(TList(descr, "\n"))
	end
end

const.ForbidNotificationVoicesBeforeTime = 15*1000 --15 seconds

function OnScreeNotification_PlayVoicedText(preset,params)
	local voiced_text = preset.voiced_text or (not params.popup_notification  and params.voiced_text) or ""
	if voiced_text ~= "" and GameTime() > const.ForbidNotificationVoicesBeforeTime then
		if g_Voice:IsPlaying() or IsValidThread(g_Voice.thread) then
			table.insert(OnScreenNotificationVoicesQueue,{preset.id,voiced_text, params.sub_notif_id}) --enqueue voice
		else
			OnScreenNotificationVoicesQueue = { } --begin new voice queue
			PlayNotificationVoicedText(voiced_text, preset.id, params.sub_notif_id)
		end
	end
end

function OnScreenNotificationsDlg:AddNotification(id, preset, callback, params, cycle_objs, orig_id)
	assert(preset)
	local notif = self:GetNotificationById(id)
	if notif then
		notif:FillData(id, preset, callback, params, cycle_objs, orig_id)
	else
		local class = NotificationClasses[preset.priority]
		local new_item = g_Classes[class]:new({}, self.idNotifications)
		
		OnScreeNotification_PlayVoicedText(preset, params)
		
		new_item:FillData(id, preset, callback, params, cycle_objs,orig_id)
		new_item:Open()
		self:ResolveRelativeFocusOrder()
		self:UpdateGamepadHint()
		if type(params.fx_action) == "string" and params.fx_action ~= "" then
			PlayFX(params.fx_action)
		elseif preset.fx_action ~= "" then
			PlayFX(preset.fx_action)
		end
	end
end

function OnScreenNotificationsDlg:AddCustomNotification(data, callback, params, cycle_objs, orig_id)
	local notif = self:GetNotificationById(data.id)
	if notif then
		notif:FillData(data.id, data, callback, params, cycle_objs, orig_id)
	else
		local class = NotificationClasses[data.priority]
		local new_item = g_Classes[class]:new({}, self.idNotifications)
		
		OnScreeNotification_PlayVoicedText(data, params)
		
		new_item:FillData(data.id, data, callback, params, cycle_objs,orig_id)		
		new_item:Open()
		self:ResolveRelativeFocusOrder()
		self:UpdateGamepadHint()
		
		if type(params.fx_action) == "string" and params.fx_action ~= "" then
			PlayFX(params.fx_action)
		end
	end
end

function OnScreenNotificationsDlg:CancelAllNotifications()
	local notif_container = self.idNotifications
	for i = #notif_container, 1, -1 do
		notif_container[i].idButton:Press(true)
	end
	self:UpdateGamepadHint()
end

function OnScreenNotificationsDlg:RemoveNotification(id)
	local ctrl = self:GetNotificationById(id)
	if ctrl then
		local notif_container = self.idNotifications
		if ctrl:IsThreadRunning("show_thread") then return end
		ctrl:CreateThread("show_thread", function()
			local time = const.InterfaceAnimDuration
			if ctrl.window_state ~= "destroying" then
				ctrl:Show(false, time)
			end
			Sleep(time)
			if ctrl.window_state ~= "destroying" then
				local new_selection
				if self.gamepad_selection then
					local notif_count = #notif_container
					local pos = notif_count == self.gamepad_selection and (notif_count - 1) or Min(self.gamepad_selection + 1, notif_count)
					new_selection = notif_container[pos]
					if new_selection then
						new_selection:SetFocus(true)
					end
				end
				ctrl:Close()
				if #notif_container > 0 then
					self:ResolveRelativeFocusOrder()
					if new_selection then
						self.gamepad_selection = new_selection:GetFocusOrder():y()
					end
				else
					self:SetFocus(false, true)
					self.gamepad_selection = false
				end
				self:UpdateGamepadHint()
			end
		end)
	end
end

function OnScreenNotificationsDlg:PressNotification(id)
	local ctrl = self:GetNotificationById(id)
	if ctrl then
		ctrl.idButton:Press()
	end
end

function OnScreenNotificationsDlg:OnXButtonRepeat(shortcut, source)
	if shortcut == "ButtonX" then
		self:CancelAllNotifications()
		return "break"
	end
end

function OnScreenNotificationsDlg:OnShortcut(shortcut, source)
	if shortcut == "ButtonB" or shortcut == "Escape" then
		self:SetFocus(false, true)
		return "break"
	elseif string.find(shortcut,"LeftThumb") then
		return 
	end	
	XDialog.OnShortcut(self, shortcut, source)
	return source == "gamepad" and not shortcut:starts_with("+") and "break"
end

function OnScreenNotificationsDlg:GetRelativeFocus(order, relation)
	local focus = XDialog.GetRelativeFocus(self, order, relation)
	if not focus then
		local notif_container = self.idNotifications
		if relation == "down" then
			focus = notif_container[1]
		elseif relation == "up" then
			focus = notif_container[#notif_container]
		end
	end
	return focus
end

function OnScreenNotificationsDlg:OnSetFocus(focus)
	local notif_container = self.idNotifications
	if #notif_container == 0 then
		return
	end
	local focus_notif_idx = table.find(self.idNotifications, focus)
	self.gamepad_selection = focus_notif_idx or 1
	if focus_notif_idx then
		self.idNotifications[self.gamepad_selection]:OnSetFocus()
	else
		self.idNotifications[self.gamepad_selection]:SetFocus(true)
	end	
	self.idRolloverWindow:SetVisible(true)
	self:UpdateGamepadHint()
	XDialog.OnSetFocus(self, focus)
	HideGamepadCursor("HUDParts")

end

function OnScreenNotificationsDlg:OnKillFocus()
	if self.window_state ~= "destroying" then
		local notif_container = self.idNotifications
		local selection = self.gamepad_selection
		if selection and #notif_container >= selection then
			notif_container[selection]:SetFocus(false)
		else
			CloseOnscreenNotificationPopup()
		end
		self.gamepad_selection = false
		self.idRolloverWindow:SetVisible(false)
		self:UpdateGamepadHint()
		XDialog.OnKillFocus(self)
		ShowGamepadCursor("HUDParts")
	end
end

function OnScreenNotificationsDlg:UpdateGamepadHint()
	if #self.idNotifications == 0 or not IsUIStyleUsingGamepad() then
		self.idGamepadControls:SetVisible(false)
		self.idRolloverWindow:SetVisible(false)
		return
	end
	
	self.idGamepadControls:SetVisible(true)
	self.idRolloverWindow:SetVisible(true)
end

function OnScreenNotificationsDlg:GetNotificationById(id, map)
	local mapname = map and (map.name .. tostring(map.slot)) or ""
	
	local map_notif_id = id .. mapname
	local orig_id = id
	if mapname~="" and string.ends_with(orig_id, mapname) then
		map_notif_id = orig_id
		orig_id = orig_id:gsub(mapname,"")
	end
	local notif = table.find_value(self.idNotifications, "notification_id", map_notif_id)
	if not notif then
		notif = table.find_value(self.idNotifications, "notification_id", orig_id)
	end
	if not notif then
		notif = table.find_value(self.idNotifications, "notification_origid", orig_id)
	end

	if not notif then return end
	return notif.window_state ~= "destroying" and notif
end

function OnScreenNotificationsDlg:IsActive(id, sub_id)
	local notif = self:GetNotificationById(id)
	if notif and sub_id then
		local context = notif:GetContext()
		local items = context and (context.items or context.params and context.params.items) or empty_table		
		return not next(items) or not not table.find(items, "sub_notif_id", sub_id)
	end
	return not not notif
end

function GetOnScreenNotification(id, map)
	local dlg = GetDialog("OnScreenNotificationsDlg")
	if dlg then
		local notification = dlg:GetNotificationById(id, map)
		return notification
	end
	return false
end
