DefineClass.OnScreenNotification =
{
	__parents = {"OnscreenNotificationItem"},
	notification_id = false,
	notification_origid = false,
	dismissable = false,
	expiration = false,
	last_seen = false,
	game_time_expiration_thread = false,
	game_time_validation_thread = false,
	game_time_press_thread = false,
	preset = false,
	show_vignette = false,
	vignette_image = "UI/Onscreen/onscreen_gradient_red.tga",
	vignette_pulse_duration = 2000,
	vignette_thread = false,
	can_be_activated = false,
	popup = false,
	fix_popup = false,
	popup_texts = false,	
}

function OnScreenNotification:Open(...)
	OnscreenNotificationItem.Open(self, ...)
	self:InitControls()
	self:CreateThread("show_thread", function()
		self:Show(true)
	end)
end

function OnScreenNotification:InitControls()
end

function OnScreenNotification:Done()
	if IsValidThread(self.game_time_press_thread) then
		DeleteThread(self.game_time_press_thread)
	end
	self:DeleteDataThreads()
	self:DestroyRolloverPopup()	
end

function OnScreenNotification:DeleteDataThreads()
	local context = self:GetContext()
	local items = context and context.params and context.params.items
	for _, data in ipairs(items) do
		if data and IsValidThread(data.thread) then
			DeleteThread(data.thread)
			data.thread = false
		end
	end
end

function OnScreenNotification:CreateRolloverPopup()	
	if (not self.popup_texts.popup_text or self.popup_texts.popup_text=="") and not next(self.popup_texts.params.items) then
		return 
	end	
	CloseOnscreenNotificationPopup(self)
	if self.popup then return end
	
	local win = XTemplateSpawn("OnScreenNotificationPopup", GetInGameInterface(),self.popup_texts)	
	if not win then return false end
	win:Open()
	self.popup = win
	self.popup:SetAnchorTarget(not IsOverviewMode() and self.idTitle or self.idButton)
	self.popup.control = self		
	
	win.OnShortcut = function(this, shortcut, source, ...)
		if shortcut=="MouseR" or shortcut == "ButtonB" or shortcut == "Escape" then
			this.control.fix_popup = false
			this.control:SetFocus()
			return "break"
		end	
	end
	win.OnKillFocus = function(this,new_focus)
		if new_focus and new_focus==this.control then
			return
		end	
		XPopup.OnKillFocus(this,new_focus)
	end
	return win	
end

function OnScreenNotification:DestroyRolloverPopup()
	if self.popup then
		local  p = self.popup
		self.popup = false
		if p.window_state~="destroying" then
			p:delete()
		end
	end	
	self.fix_popup = false
end

function OnScreenNotification:OnMouseEnter(pos)
	if UseGamepadUI() then return end
	local igi = GetInGameInterface()
	local dlg = igi and igi.mode_dialog
	if dlg and dlg:IsKindOf("UnitDirectionModeDialog") and dlg.unit then
		dlg:HideMouseCursorText(pos)
	end	
	
	self:CreateRolloverPopup()
	return OnscreenNotificationItem.OnMouseEnter(self, pos)	
end

function OnScreenNotification:OnMouseLeft(pos)
	if  not self.fix_popup then
		self:DestroyRolloverPopup()
	end	
	return OnscreenNotificationItem.OnMouseLeft(self, pos)
end

function OnScreenNotification:OnSetFocus()
	OnscreenNotificationItem.OnSetFocus(self)
	local parent = GetDialog(self.parent)
	parent.gamepad_selection = self:GetFocusOrder():y()
	parent:UpdateRollover()
	if not self.popup or self.popup.control~=self then
		self:CreateRolloverPopup()
	end	
end

function OnScreenNotification:OnKillFocus()
	OnscreenNotificationItem.OnKillFocus(self)
	if not self.fix_popup then
		self:DestroyRolloverPopup()
	end
end

function OnScreenNotification:HasPopupWithList()
	return self.popup and self.popup.idContent and self.popup.idContent.context and next(self.popup.idContent.context.params.items)
end

function OnScreenNotification:OnShortcut(shortcut, source)
	if shortcut == "+ButtonA" then
		self.idButton:Press()
		GetDialog(self.parent):SetFocus(false, true)
		return "break"
	elseif shortcut == "+ButtonX" then
		self.idButton:Press(true)
		return "break"
	elseif shortcut == "+DPadRight" then	
		if self:HasPopupWithList() and not self.fix_popup then
			self.fix_popup = true
			self.popup.idContent.idList:SetFocus()
			return "break"
		end
	end
	OnscreenNotificationItem.OnShortcut(self, shortcut, source)
end

function ViewCycledObj(obj)
	if IsPoint(obj) then
		ViewObjectMars(obj)
	elseif IsValid(obj) and obj:IsOnCurrentMap() then
		if obj:GetEnumFlags(const.efVisible) ~= 0 then
			ViewAndSelectObject(obj)
		elseif obj:IsValidPos() then
			ViewObjectMars(obj:GetPos())
		end
	end
end

function CycleObjs(selected,cycle_objs)
	if cycle_objs then
		local idx = (selected or 0) + 1
		if idx > #cycle_objs then
			idx = 1
		end
		local obj = cycle_objs[idx]
		ViewCycledObj(obj)
		selected = idx
		return selected, obj
	end
end

function OnScreenNotification:CycleObjs(cycle_objs)
	if cycle_objs then
		local obj
		self.last_seen, obj = CycleObjs(self.last_seen, cycle_objs)
		return obj
	end
end

function OnScreenNotification:PrepareTexts(preset, params)
	local title = T{params.title or preset.title, params}
	if params and params.count and params.count==1 and preset.title_single then
		title = T{preset.title_single, params}
	end
	local text = params and params.override_text or preset.text or ""
	text = T{text, params}
	if params.additional_text then
		text = text .. T{params.additional_text, params}
	end
	text = T{text, params}
	
	local rollover_title, rollover_text,rollover_hint, rollover_gamepadhint
	
	if params.rollover_title then
		if params.context then
			self:SetContext(params.context)
			text = T{text,params.context}
		end
		rollover_title = params.rollover_title or title
		rollover_text = T{params.rollover_text or "", params} or ""
		rollover_hint = params.rollover_hint or ""
		rollover_gamepadhint = params.rollover_hint_gamepad or ""
	end
	return title, text, rollover_title, rollover_text, rollover_hint, rollover_gamepadhint
end

function OnScreenNotification:SetTexts(preset, params)
	local title, text, rollover_title, rollover_text, rollover_hint, rollover_gamepadhint = self:PrepareTexts(preset, params)
	local number = params.count or params.countdown
	if self.idTitle then
		self.idTitle:SetNameText(title)
		self.idTitle:SetValueText(params.title_right and T{params.title_right, params} or number and Untranslated(number) or "")
	end
	
	--self.idText:SetText(text or "")
	
	if rollover_text and rollover_text~="" then
		rollover_text = rollover_text.."\n"..text
	else
		rollover_text = text
	end
	if params.rollover_title then
	--	self:SetRolloverTitle(rollover_title)
	--	self:SetRolloverText(rollover_text)
	--	self:SetRolloverHint(rollover_hint)
	--	self:SetRolloverHintGamepad(rollover_gamepadhint)
	end
	
	self.popup_texts = 
		{	popup_title = rollover_title or title, 
			popup_text = rollover_text,
			hint = rollover_hint,
			hint_gamepad = rollover_gamepadhint,
			items = params.items,
			params = params,
		}
	if self.popup and self.popup.idContent then
		self.popup.idContent:SetContext(self.popup_texts)
	end
end

function OnScreenNotification:AcceptNotification(id, preset, callback, params, cycle_objs)
	if self:IsThreadRunning("press_btn") then return end
	
	self:CreateThread("press_btn", function()
		local encyclopedia_id = preset.encyclopedia_id
		if encyclopedia_id and encyclopedia_id ~= "" then
			OpenEncyclopedia(encyclopedia_id)
		else
			local popup_preset = preset.popup_preset
			local popup_notification = params.popup_notification

			local res
			if (popup_preset or "") ~= "" or popup_notification then
				if type(params.GetPopupPreset)== "function" then 
					popup_preset = params.GetPopupPreset(params)
				end
				if not popup_notification and not params.params then
					params = {params = params}
				end
				if (popup_preset and PopupNotificationPresets[popup_preset]) or popup_notification then
					params.start_minimized = false
					res = WaitPopupNotification(popup_preset, params)
				end
			end
			local cur_obj = self:CycleObjs(cycle_objs)
			if self:HasPopupWithList() then
				self.popup:SelectItem(cur_obj)
			end
			if callback then
				callback(cur_obj, params, res)
			end
			if preset.close_on_read then
				PlayFX("NotificationDismissed", "start")
				RemoveOnScreenNotification(id)
			end
		end
	end)
end

function OnScreenNotification:FillData(id, preset, callback, params, cycle_objs, orig_id)
	assert(preset)
	self.preset = preset
	self.notification_id = id
	self.notification_origid = orig_id
	self.show_vignette = preset.ShowVignette
	self.vignette_image = preset.VignetteImage
	self.vignette_pulse_duration = preset.VignettePulseDuration
	if preset.image ~= "" then
		self.default_icon = preset.image
		self.idButton.idIcon:SetImage(preset.image)
	end
	
	self:SetTexts(preset, params)
	
	local popup_preset = preset.popup_preset
	local popup_notification = params.popup_notification
	local encyclopedia_id = preset.encyclopedia_id
	local has_id = encyclopedia_id and encyclopedia_id ~= ""
	local can_cycle = cycle_objs and not not next(cycle_objs)
	local has_callback = not not callback
	self.can_be_activated = has_id or popup_preset ~= "" or can_cycle or has_callback or preset.close_on_read or next(params.items)

	self.idButton.OnPress = function()
		if self:HasPopupWithList() and not self.fix_popup then
			self.fix_popup = true
			local list = self.popup.idContent.idList
			if not list:SelectFirstValidItem() then
				list:SetSelection(1)
			end
			list:SetFocus(true)	
		else
			self:AcceptNotification(id, preset, callback, params, cycle_objs)
		end
	end
	if popup_notification then
		assert(not params.parent,
			"Notification " .. id .. " with parent should either have explicit 'start_minimized = false' in preset or have no parent")
		params.press_time = params.press_time or (GameTime() + 8 * const.HourDuration)

		local function delayed_press_button()
			Sleep(Max(params.press_time - GameTime(), 0)) --sleep for one Sol
			local idx = table.find(g_ActiveOnScreenNotifications, 1, id)
			if idx then
				local notification = GetOnScreenNotification(id)
				if notification then
					notification:AcceptNotification(id, preset, callback, params, cycle_objs)
				end
				RemoveOnScreenNotification(id)
			end
		end
		DeleteThread(self.game_time_press_thread)
		self.game_time_press_thread = CreateGameTimeThread(delayed_press_button)
	end

	local validate = preset.validate_context or params.validate_context
	if type(validate) == "function" then
		local function validate_params()
			assert(not params.parent)
			while(true) do
				Sleep(1000)
				if not validate(params) then
					RemoveOnScreenNotification(id)
					return
				end
			end
		end
		if preset.game_time then
			DeleteThread(self.game_time_validation_thread)
			self.game_time_validation_thread = CreateGameTimeThread(validate_params)
		else
			self:DeleteThread("validate")
			self:CreateThread("validate", validate_params)
		end
	end
		
	-- Overwrite dismissable from params
	if params and params.dismissable then
		self.dismissable = params.dismissable
	end

	--Assign initial expiration time
	if not self.expiration then
		self.expiration = preset.expiration
	end
	-- Overwrite expiration from params
	local current_expiration = self.expiration
	if params and params.expiration then
		current_expiration = params.expiration
	end
	--Close after the expiration time is over (self.expiration is subject to change)
	local is_game_time = preset.game_time
	local cur_time = is_game_time and GameTime or RealTime
	local expiration = preset.expiration ~= -1 and Min(current_expiration, preset.expiration) or current_expiration
	if expiration and expiration ~= -1 then
		local start_time = params.start_time or cur_time()
		local end_time = params.end_time or (start_time + expiration)
		params.end_time = end_time
		
		if preset.display_countdown then
			assert(is_game_time, "'Display Countdown' must be used only on 'Game Time' notifications!")
			self:DeleteThread("countdown")
			self:CreateThread("countdown", function(self, preset, params, start_time, end_time)
				while true do
					for i = 1, 3 do
						local st, et = start_time, end_time
						local cd_param = "countdown"
						
						if i > 1 then 
							if params["start_time"..i] then
								st = params["start_time"..i]
							end
							if params["end_time"..i] then
								et = params["end_time"..i]
							elseif params["expiration"..i] then
								et = st + params["expiration"..i]
							end
							cd_param = "countdown"..i
						end
						
						params[cd_param] = GetFormattedExpirationString(cur_time(), et)
					end
					self:SetTexts(preset, params)
					Sleep(1000)
				end
			end, self, preset, params, start_time, end_time)
		end
		
		local function remove_notif()
			assert(not params.parent)
			local  curtime = preset.game_time and GameTime() or RealTime()
			Sleep(Max(end_time - curtime, 0))
			RemoveOnScreenNotification(id)
		end
		if not params or not params.no_thread then
			if preset.game_time then
				DeleteThread(self.game_time_expiration_thread)
				self.game_time_expiration_thread = CreateGameTimeThread(remove_notif)
			else
				self:DeleteThread("expire")
				self:CreateThread("expire", remove_notif)
			end
		end
	end
end

function OnScreenNotification:Show(bShow, time)
	time = time or const.InterfaceAnimDuration
	EdgeAnimation(bShow, self, -(self.box:minx() + self.box:sizex()), 0, time)
	if bShow then
		if self.show_vignette then
			self:PulseVignette()
		end
		local sound_effect = self.preset and self.preset.SoundEffectOnShow
		if sound_effect and sound_effect ~= "" then
			PlayFX(sound_effect, "start")
		end
		PlayFX("NotificationIn", "start")
	else
		PlayFX("NotificationOut", "start")
	end
end

function OnScreenNotification:PulseVignette()
	DeleteThread(self.vignette_thread)
	self.vignette_thread = CreateRealTimeThread(function()
		local vignette = GetInGameInterface():GetVignette()
		if vignette then
			vignette:SetVisible(true)
			vignette:SetImage(self.vignette_image)
			vignette:Pulse(self.vignette_pulse_duration)
			Sleep(self.vignette_pulse_duration)
			vignette:SetVisible(false)
		end
	end)
end

function OnScreenNotification:IsDismissable()
	return self.dismissable or self.preset and self.preset.dismissable
end

DefineClass.OnScreenNotificationImportant =
{
	__parents = { "OnScreenNotification" },
	default_icon = "UI/IconsRemaster/Notifications/placeholder.tga",
	background_image = "UI/CommonNew/notification_red.tga",
	background_icon = "UI/IconsRemaster/Notifications/circle_red.tga",
	title_style = "OnScreenTitleImportant",

	button_shine = "UI/IconsRemaster/Notifications/select_red.tga",
	color = "red",
}

DefineClass.OnScreenNotificationCritical =
{
	__parents = { "OnScreenNotificationImportant" },
	show_vignette = true,
	
	background_image = "UI/CommonNew/notification_red.tga",
	background_icon = "UI/IconsRemaster/Notifications/circle_red.tga",
	title_style = "OnScreenTitleCritical",
	text_style = "OnScreenTextCritical",
	color = "red",
}

function OnScreenNotificationCritical:InitControls()
	self.idButton:SetBlinking(true)
end

DefineClass.OnScreenNotificationCriticalBlue = {
	__parents = { "OnScreenNotificationCritical" },
	default_icon = "UI/IconsRemaster/Notifications/placeholder.tga",
	background_image = "UI/CommonNew/notification_blue.tga",
	background_icon = "UI/IconsRemaster/Notifications/circle_blue.tga",
	title_style = "OnScreenTitleCriticalBlue",
	text_style = "OnScreenTextCriticalBlue",
	
	button_shine = "UI/IconsRemaster/Notifications/select.tga",
	color = "blue",
}

DefineClass.OnScreenNotificationNormalDiscovery = {
	__parents = { "OnScreenNotification" },
	default_icon = "UI/IconsRemaster/Notifications/asteroid.tga",
	background_image = "UI/CommonNew/notification_blue.tga",
	background_icon = "UI/IconsRemaster/Notifications/circle_blue.tga",
	title_style = "OnScreenTitleNormalTerraforming",
	text_style = "OnScreenTextNormalTerraforming",
	
	button_shine = "UI/IconsRemaster/Notifications/select_green.tga",
	color = "blue",
}

DefineClass.OnScreenNotificationCriticalDiscovery = {
	__parents = { "OnScreenNotification" },
	default_icon = "UI/IconsRemaster/Notifications/asteroid.tga",
	background_image = "UI/CommonNew/notification_red.tga",
	background_icon = "UI/IconsRemaster/Notifications/circle_red.tga",
	title_style = "OnScreenTitleNormalTerraforming",
	text_style = "OnScreenTextNormalTerraforming",
	
	button_shine = "UI/IconsRemaster/Notifications/select_green.tga",
	color = "red",	
}

DefineClass.OnScreenNotificationNormalTerraforming = {
	__parents = { "OnScreenNotification" },
	default_icon = "UI/IconsRemaster/Notifications/placeholder.tga",
	background_image = "UI/CommonNew/notification_green.tga",
	background_icon = "UI/IconsRemaster/Notifications/circle_green.tga",
	title_style = "OnScreenTitleNormalTerraforming",
	text_style = "OnScreenTextNormalTerraforming",
	
	button_shine = "UI/IconsRemaster/Notifications/select_green.tga",
	color = "green",
}

DefineClass.OnScreenNotificationCriticalTerraforming = {
	__parents = { "OnScreenNotificationCritical" },
	default_icon = "UI/IconsRemaster/Notifications/placeholder.tga",
	background_image = "UI/CommonNew/notification_green.tga",
	background_icon = "UI/IconsRemaster/Notifications/circle_green.tga",

	title_style = "OnScreenTitleCriticalTerraforming",
	text_style = "OnScreenTextCriticalTerraforming",
	
	button_shine = "UI/IconsRemaster/Notifications/select_green.tga",
	color = "green",
}

NotificationClasses = {
	Normal = "OnScreenNotification",
	Important = "OnScreenNotificationImportant",
	Critical = "OnScreenNotificationCritical",
	CriticalBlue = "OnScreenNotificationCriticalBlue",
	NormalTerraforming = "OnScreenNotificationNormalTerraforming",
	CriticalTerraforming = "OnScreenNotificationCriticalTerraforming",
	NormalDiscovery = "OnScreenNotificationNormalDiscovery",
	CriticalDiscovery = "OnScreenNotificationCriticalDiscovery",
}

GameVar("OnScreenNotificationVoicesQueue",{ })
GameVar("OnScreenNotificationVoicesCooldown",{ })
function OnScreenNotificationsDlgPlayNextVoice()
	-- This fn. is called from within Voice:Play() (this is the callback).
	-- This creates a sort of loop that goes on until the voices queue is empty
	--     or the notif. voice is interrupted by someone else calling Voice:Play().
	-- Note: the queue is cleared before starting the loop.
	local notif_dlg = GetDialog("OnScreenNotificationsDlg")
	while next(OnScreenNotificationVoicesQueue) do
		local data = OnScreenNotificationVoicesQueue[1]
		local id,voiced_text, sub_id = data[1],data[2], data[3] 
		table.remove(OnScreenNotificationVoicesQueue, 1)
		--skip over voices for notifs. that have been dismissed
		if notif_dlg and notif_dlg:IsActive(id,sub_id) then
			if PlayNotificationVoicedText(voiced_text, id, sub_id) then
				break
			end
		end
	end
end

function PlayNotificationVoicedText(voiced_text, id, sub_id)
	local text_id =  TGetID(voiced_text)
	local now = GameTime()
	local last_played = OnScreenNotificationVoicesCooldown[sub_id] or OnScreenNotificationVoicesCooldown[id] --or OnScreenNotificationVoicesCooldown[text_id]
	if not last_played or (last_played + const.NotificationVoiceCooldown) <= now then
		PlayVoicedText(voiced_text, OnScreenNotificationsDlgPlayNextVoice)
		--OnScreenNotificationVoicesCooldown[text_id] = now
		if sub_id then
			OnScreenNotificationVoicesCooldown[sub_id] = now
		else	
			OnScreenNotificationVoicesCooldown[id] = now
		end
		return true
	end
end

function OnMsg.GamepadUIStyleChanged()
	local notifs = GetDialog("OnScreenNotificationsDlg")
	if notifs then notifs:UpdateGamepadHint() end
end

function IsAddedNotificationObj(container, data, map)
	return table.find(container[map], data)
end

function RequestNewObjsNotif(container, data, map, allow_duplicates)
	assert(IsKindOf(map, "Map"))
	assert(not container or type(container) == "table")
	container = container or {}
	container[map] = container[map] or {}
	if allow_duplicates then
		table.insert(container[map], data)
	else
		table.insert_unique(container[map], data)
	end
end
				
function DiscardNewObjsNotif(container, data, map)
	assert(IsKindOf(map, "Map"))
	if not container or type(container) ~= "table" then
		return
	end	
	container[map] = container[map] or {}
	local found = table.remove_entry(container[map], data)
	local list = container[map]
	if not found and data and data.obj and next(container[map]) and container[map][1] and container[map][1].obj then
		local value = table.find_value(container[map], "obj", data.obj)
		if value then
			table.remove_value(container[map], value)
		end
	end
end

function RequestDataNotif(container, sub_notif, data, map, allow_duplicates)
	map =  map or false
	container[map] = container[map] or {}
	data.sub_notif_id = sub_notif
	data._start_time_ = GameTime()
	if allow_duplicates then
		table.insert(container[map], data)
	else
		local obj = data.obj
		local reason_id = data.reason_id
		if obj or reason_id then
			for i = #container[map],1,-1 do
				local d = container[map][i]
				if d.obj==obj and d.reason_id==reason_id then
					table.remove(container[map],i)
				end
			end
		end
		table.insert_unique(container[map], data)
	end	
end
				
function DiscardDataNotif(container, data, map)
	map =  map or false
	container[map] = container[map] or {}
	local obj = data.obj
	local reason_id = data.reason_id
	if obj or reason_id then
		for i, d in ripairs(container[map]) do
			if (not obj or d.obj == obj) and (not reason_id or d.reason_id == reason_id) then
				table.remove(container[map], i)
			end
		end
	else
		table.remove_entry(container[map], data)
	end	
end

function RequestStaticDataNotif(container, notif_id, sub_notif_id, params_func, data, map, allow_duplicates)
	map =  map or false
	container[map] = container[map] or {items = {}, threads = {}}
	data.sub_notif_id = sub_notif_id
	if allow_duplicates then
		local nxt = #container[map].items + 1
		container[map].items[nxt] =  data
		container[map].threads[nxt] =  false
		data.thread = container[map].threads[nxt]
	else
		local items = container[map].items
		local nxt = #items + 1
		local found = false
		for _, itm in ipairs(items) do
			if data.reason_id and itm.reason_id==data.reason_id  
				or data.obj and itm.obj == data.obj
				or  itm == data
			then
				found = true 
				break
			end
		end
		if not found then
			container[map].items[nxt] =  data
			container[map].threads =  container[map].threads or {}
			container[map].threads[nxt] = false
			data.thread = container[map].threads[nxt]
		end
	end
	-- update
	UpdateDataNotif(container, notif_id, params_func, data, map)	
end

function DiscardStaticDataNotif(container, notif_id, sub_notif_id, params_func, data, map)
	map =  map or false
	container[map] = container[map] or {items = {}, threads = false}
	local idx = table.remove_entry(container[map].items, data )
	if not idx then
		for i, itm in ipairs(container[map].items) do
			if data.reason_id and itm.reason_id==data.reason_id  
				or data.obj and itm.obj == data.obj
				or  itm == data
			then
				table.remove(container[map].items, i)
				idx = i 
				break
			end
		end
	end
	if idx then
		local thread =  container[map].threads and container[map].threads[idx]
		if thread and IsValidThread(thread) then
			DeleteThread(thread)
			container[map].threads[idx] = false
		end
		data.thread = false
	end
	table.remove(container[map].threads or {}, idx )
	
	if #container[map].items == 0 then 
		RemoveOnScreenNotification(notif_id, map)
	else
		local params = params_func and type(params_func) == "function" and params_func(container[map].items) or {count = #container[map].items}	
		AddOnScreenNotification(notif_id, nil, params, container[map].items, map)
	end	
end
--[[
	one container
	add new item to the container with other 
	 == item
	  -  sub notif id
	   - voice over, 
	   - expiration
	   - format string
	   - fx action
	update - add on screen notification with all items with param to Filldata add sub_item 	
	voice over 
	start expiration thread  connected to the container
	
--]]
function PrepareNotificationExpiration(preset, params)
	-- Overwrite expiration from params
	local current_expiration = preset.expiration
	if params and params.expiration then
		current_expiration = params.expiration
	end
	--Close after the expiration time is over (ctrl.expiration is subject to change)
	local is_game_time = preset.game_time
	local cur_time = is_game_time and GameTime or RealTime
	
	local start_time,end_time
	local expiration = preset.expiration ~= -1 and Min(current_expiration, preset.expiration) or current_expiration
	if expiration and expiration ~= -1 then
		start_time = params.start_time or cur_time()
		end_time = params.end_time or (start_time + expiration)
	end
	return start_time, end_time
end

function UpdateDataNotif(container, notif_id, params_func, data, map)	
	if not Game then return end
	
	local preset = OnScreenNotificationPresets[notif_id]	
	local sub_preset = OnScreenNotificationPresets[data.sub_notif_id]

	--local duration = preset.expiration~=0 and preset.expiration or 60000 
	-- remove invalid objects
	local objs = container[map].items 
	for i = #objs, 1, -1 do
		local obj = objs[i]
		if not IsValid(obj) and IsKindOfClasses(obj, "BaseBuilding", "Unit") then
			table.remove(objs, i)
		end
	end
	-- add to notification
		-- voiced _text
	local start_time, end_time, game_time	
	if sub_preset then
		OnScreeNotification_PlayVoicedText(sub_preset,data)
		start_time, end_time  = PrepareNotificationExpiration(sub_preset, data)
		game_time = sub_preset.game_time
	end	
	if not start_time or not end_time and not sub_preset then
		start_time, end_time = PrepareNotificationExpiration(preset, data)
		game_time = preset.game_time
	end
	if start_time and end_time then
		local last = table.find(container[map].items, data) or #container[map].items
		local function remove_notif(end_time)
			local  curtime = game_time and GameTime() or RealTime()
			Sleep(Max(end_time - curtime, 0))
			if not next(container[map]) and Game then
				RemoveOnScreenNotification(notif_id, map)
				return	
			end		
			local idx = table.remove_entry(container[map].items, data )			
			if not idx then
				for i, itm in ipairs(container[map].items) do
					if data.reason_id and itm.reason_id==data.reason_id  
						or data.obj and itm.obj == data.obj
						or  itm == data
					then
						idx = i 
						table.remove(container[map].items, i)
						break
					end
				end
			end
			if idx then 
				container[map].threads = container[map].threads or {}
				container[map].threads[idx] = false
			end	
			data.thread = false
			if idx then
				table.remove(container[map].threads, idx )
			end
			if Game then
				if #container[map].items == 0 then 
					RemoveOnScreenNotification(notif_id, map)
				else
					local params = params_func and type(params_func) == "function" and params_func(container[map].items) or {count = #container[map].items}	
					params.no_thread = true
					AddOnScreenNotification(notif_id, nil, params, container[map].items, map)
				end
			end
		end
		local thread 
		if game_time then
			thread = CreateGameTimeThread(function(end_time)return remove_notif(end_time) end,end_time)
		else
			thread = CreateRealTimeThread(function(end_time)return remove_notif(end_time) end,end_time)
		end
		container[map].threads = container[map].threads  or {}
		container[map].threads[last] =  thread
		data.thread = thread	
	end
	local params = params_func and type(params_func) == "function" and params_func(container[map].items) or {count = #container[map].items}	

	local dismissfn = function(map)
		for _, th in ipairs(container[map] and container[map].threads) do
			if IsValidThread(th) then
				DeleteThread(th)
			end	
		end
		for _, th in ipairs(container[false] and container[false].threads) do
			if IsValidThread(th)then
				DeleteThread(th)
			end	
		end
		container[map] = false
		container[false] = false
	end
	params.dismissfn = dismissfn
	AddOnScreenNotification(notif_id, nil, params, container[map].items, map)
	
	if #container[map].items == 0 then 
		RemoveOnScreenNotification(notif_id, map)
	end
end

function CombineBuildingByClassParamsFn(displayed_in_notif, additional)
	local params = {}	
	local building_classes = {}
	for _, obj in ipairs(displayed_in_notif) do
		local bldclass = obj.class
		building_classes[bldclass] = building_classes[bldclass] or {}
		table.insert(building_classes[bldclass],obj)		
	end
	
	local list_items = {}
	for _, class in pairs(building_classes) do
		local obj = class[1]
		local item_tbl = { display_name = obj.display_name, obj = obj, obj_icon = obj.display_icon, items = class}
		if next(additional) then
			table.append(item_tbl, additional)
		end
		list_items [#list_items + 1] = item_tbl
	end		
	params.items = list_items
	return params
end

function __HandleNewObjsNotif(container, notif_id, bExpire, params_func, contains_objects, keep_destroyed, cycle_prevent, compare_objs, 
									 displayed_in_notif,params_notif,expiration)
	
	contains_objects = (contains_objects ~= false) and true or false
	local preset = OnScreenNotificationPresets[notif_id]	
	local duration = preset.expiration~=0 and preset.expiration or 60000 

	local now = GameTime()
	local change = {}
	local params_recalced = {}
	if contains_objects or bExpire then			
		for map, objs in pairs(container) do
			for i = #objs, 1, -1 do
				local obj = objs[i].obj or objs[i]
				if contains_objects then
					if not IsValid(obj) or IsKindOf(obj, "BaseBuilding") and obj.destroyed and not keep_destroyed then
						table.remove(objs, i)
					end
				end
				if bExpire and obj._start_time_ and (obj._start_time_ + (obj.expiration or duration)) < now then
					table.remove(objs, i)
				end
			end
		end
	end
	
	for map, objs in pairs(container) do
		displayed_in_notif[map] = displayed_in_notif[map] or {}			
		if not table.array_isubset(objs, displayed_in_notif[map]) then
			expiration[map] = now + duration
			change[map] = true
		elseif #objs ~= #displayed_in_notif[map] then
			change[map] = true
		else				
			for i =1, #objs do
				local obj = objs[i]
				if obj.update then
					change[map] = true
					break
				end
			end
			if not change[map] and params_func then
				displayed_in_notif[map] = table.copy(container[map])
				local params = params_func and type(params_func) == "function" and params_func(displayed_in_notif[map])
				if params.items then
					for _, new_value in ipairs(params.items) do
						if new_value.items then
							change[map] = true
							break
						end
						
						local new_obj = new_value.obj
						local old_data = table.find_value(params_notif[map] and params_notif[map].items,"obj", new_obj)
						if old_data and (compare_objs and not compare_objs(old_data, new_value) or new_value.reason_id~=old_data.reason_id) then
							change[map] = true
							break
						end
					end
				end
				params_notif[map] = params
				params_recalced[map] = true
			end
		end
	end

	for map, changed in pairs(change) do
		if changed then
			local params
			if not params_recalced[map] then
				displayed_in_notif[map] = table.copy(container[map])
				params = params_func and type(params_func) == "function" and params_func(displayed_in_notif[map]) or {count = #displayed_in_notif[map]}	
				params_notif[map] = params
			else
				params = params_notif[map]
			end
			local dismissfn = function(map)
				container[map] = false
				container[false] = false
				displayed_in_notif[map] = false
				displayed_in_notif[false] = false
			end
			params.dismissfn = params.dismissfn  or dismissfn
			if cycle_prevent then
				AddOnScreenNotification(notif_id, nil, params, nil, map)
			else
				AddOnScreenNotification(notif_id, nil, params, displayed_in_notif[map], map)
			end
		end
	end
	Sleep(1000)
	ObjModified("UpdateSubNotif")
	
	local now = GameTime()
	for map, changed in pairs(change) do
		if bExpire and (expiration[map] > 0 and expiration[map] < now) or not bExpire and #container[map] == 0 and not preset.display_countdown then
			RemoveOnScreenNotification(notif_id, map)
			for i = #container[map], 1, -1 do
				table.remove(container[map], i)
			end
			displayed_in_notif[map] = {}
			expiration[map] = 0
		end
	end
	
	return displayed_in_notif,params_notif,expiration
end

function HandleNewObjsNotif(container, notif_id, bExpire, params_func, contains_objects, keep_destroyed, cycle_prevent, compare_objs)
	contains_objects = (contains_objects ~= false) and true or false
	local preset = OnScreenNotificationPresets[notif_id]	
	local duration = preset.expiration~=0 and preset.expiration or 60000 
	local displayed_in_notif = {}
	local params_notif = {}
	local expiration = {}
	while true do
		displayed_in_notif,params_notif,expiration = __HandleNewObjsNotif(container, notif_id, bExpire, params_func, contains_objects, keep_destroyed, cycle_prevent, compare_objs, displayed_in_notif,params_notif,expiration)
	end	
end

function GenerateColonistsListNotificationsParamFunc(rollover_title)
	return function(displayed_in_notif)
		local list_items = {}
		for _, unit in ipairs(displayed_in_notif) do
			list_items[#list_items+1] = {reason = unit.name, obj = unit}
		end
		return {count = #displayed_in_notif, rollover_title = rollover_title, items = list_items}
	end
end

function GenerateDefaultNotifiParamFunc(rollover_title, no_count)
	return function(displayed_in_notif)
		local count = #displayed_in_notif
		if no_count then
			count = nil
		end
		return {count = #displayed_in_notif, rollover_title = rollover_title, items = displayed_in_notif}
	end
end

function CalcNotificationMap(preset,map)
	if not preset or not preset.map then return map end
	if preset.map == "all" then
		return false
	elseif preset.map=="map" then
		return map
	elseif preset.map=="CurrentMap" then
		return CurrentMap	
	elseif preset.map=="MainMap" then
		return MainMap	
	else
		return preset.map
	end
end

function GetOnScreenNotificationPreset(id, params, map)	
	local preset = false
	local id = id
	local orig_id = id
	local notif_map = map	
	if params.popup_notification then
		local title = params.title or ""
		local text = params.text or ""
		local preset_name = params.preset or ""
		local title_id = IsT(title) and TGetID(title)
		local text_id = IsT(text) and TGetID(text)
		local notification_id = params.id or (preset_name ~= "" and preset_name) or 
			((title_id or text_id) and (tostring(title_id) .. tostring(text_id))) or 
			(text ~= "" and tostring(xxhash(text))) or 
			(title ~= "" and tostring(xxhash(title))) or ""
		orig_id = "popup" .. notification_id
		
		local popupPreset = PopupNotificationPresets[params.id ]
		if popupPreset then
			notif_map = CalcNotificationMap(popupPreset,map)
		end
		local notif_map_id = notif_map and (notif_map.name .. tostring(notif_map.slot)) or ""
		id = orig_id.. notif_map_id
		preset = OnScreenNotificationPreset:new{
			title = title,
			text = T(10918, "View Message"),
			dismissable = false,
			popup_preset = params.id,
			id = id,
			close_on_read = true,
			priority = params.minimized_notification_priority 
					or (popupPreset and popupPreset.minimized_notification_priority) 
					or "Critical",
			ShowVignette = true,
			VignetteImage = params.vignette_img or (popupPreset and popupPreset.vignette_img),
			VignettePulseDuration = 2000,
			image = params.minimized_image or (popupPreset and popupPreset.minimized_image) or nil
		}
	else
		preset = OnScreenNotificationPresets[params.preset_id or id]		
		params.preset_id = params.preset_id or id
		orig_id = (params.override_id or params.preset_id) 
		notif_map = CalcNotificationMap(preset,map)
		local notif_map_id = notif_map and (notif_map.name .. tostring(notif_map.slot)) or ""
		id = orig_id.. notif_map_id
	end
	return id, preset, orig_id, notif_map
end

local function UpdateDisplayedNotifications(map)
	local function visible_notification_filter(k, v)
		local map_idx = ActiveOnScreenNotifications_MapIdx()
		local notification_map = v[map_idx]
		return not notification_map or notification_map == map
	end

	local function hidden_notification_filter(k, v)
		return not visible_notification_filter(k,v)
	end

	local dlg = GetDialog("OnScreenNotificationsDlg")
	if not dlg then
		return
	end
	local notifications_hidden = table.ifilter(g_ActiveOnScreenNotifications, hidden_notification_filter)
	for _,notification in ipairs(notifications_hidden) do
		local id = notification[1]
		dlg:RemoveNotification(id)
	end
	
	local notifications_visible = table.ifilter(g_ActiveOnScreenNotifications, visible_notification_filter)
	for _,notification in ipairs(notifications_visible) do
		local id, callback, params, cycle_objs, map, orig_id = unpack_params(notification)
		params = params or {}
		local preset, oid
		id, preset, oid = GetOnScreenNotificationPreset(orig_id, params, map)
		if not preset then
			preset = notification.custom_preset
		end
		assert(preset, "Failed to find on screen notification preset for " .. id)
		if preset then
			dlg:AddNotification(id, preset, callback, params, cycle_objs, orig_id)
		end
	end
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	UpdateDisplayedNotifications(map)
end

function OnMsg.OverviewMode(bOMode)
	local dlg = GetDialog("OnScreenNotificationsDlg")
	if not dlg then
		return
	end
	local notifications = dlg.idNotifications
	for i, notif in ipairs(notifications) do
		notif.idContent:SetVisible(not bOMode)
	end
end

function OnMsg.ClassesGenerate(classdefs)
	local hint_notifications_option = { name = T(3592, "Gameplay Hints"), id = "HintsEnabled", category = "Gameplay", storage = "account", editor = "bool", default = true}
	table.insert(classdefs.OptionsObject.properties, 1, hint_notifications_option)
	local terraforming_hint_option = { name = T(12637, "Terraforming Hints"), id = "TerraformingHintsEnabled", category = "Gameplay", storage = "account", editor = "bool", default = true}
	table.insert(classdefs.OptionsObject.properties, 1, terraforming_hint_option)
end

GameVar("g_ActiveOnScreenNotifications", {}) -- currently active onscreen notifications
GameVar("g_ShownOnScreenNotifications",{})-- show once notifications support
GameVar("TerraformingNotificationQueue", {})
GameVar("LastTerraformingQueueTime", false)

local function TerraformingHintsEnabled()
	return not g_Tutorial and GetAccountStorageOptionValue("TerraformingHintsEnabled") ~= false
end

GameTimeRepeat("CheckDelayedNotifications", 2000, function(dt)
	if TerraformingHintsEnabled() then
		local val = TerraformingNotificationQueue[#TerraformingNotificationQueue]
		if val and val.time <= GameTime() then
			TerraformingNotificationQueue[#TerraformingNotificationQueue] = nil
			PreArmstrong_AddOnScreenNotification(unpack_params(val.entry))
		end
	end
end)

local function AddToNotificationQueue(entry)
	LastTerraformingQueueTime = LastTerraformingQueueTime or GameTime()
	local delay = 6 * const.HourDuration
	local time = Max(LastTerraformingQueueTime + delay, GameTime() + delay)
	table.insert(TerraformingNotificationQueue, 1, {entry = entry, time = time})
	LastTerraformingQueueTime = time
end

function AddOnScreenNotification(id, ...)
	local preset = id and OnScreenNotificationPresets[id]
	if preset and preset.group == "Terraforming" then
		if not TerraformingHintsEnabled() then return end -- don't show the notifications if the user does not want them
		local count = 0
		for _, notif in ipairs(g_ActiveOnScreenNotifications) do
			local orig_id_idx = ActiveOnScreenNotifications_OrigIdIdx()
			local item = notif[orig_id_idx] and OnScreenNotificationPresets[notif[orig_id_idx]]
			if item and item.group == "Terraforming" then
				count = count + 1
			end
		end
		if count >= 2 then
			AddToNotificationQueue(pack_params(id, ...))
			return
		end
	end
	return PreArmstrong_AddOnScreenNotification(id, ...)
end

local function is_same_entry(entry, other)
	if not entry or not other then
		return entry == other
	end	
	if IsT(entry) and not IsT(other) or not IsT(entry) and IsT(other) then
		return
	end	
	if type(entry)~=type(other) then
		return
	end
	
	for k, v in pairs(entry) do
		if k~= "count" and k~="items" then
			local otherk = other[k]
			if type(v) == "table" then
				if v ~= otherk then
					local objv, objk = IsKindOf(v,"CObject"),IsKindOf(otherk,"CObject")
					if (objv and objk) or (objv ~= objk) then
						return
					end
					return otherk and not is_same_entry(v, otherk)				
				end
			elseif type(v) ~= "function" and v ~= otherk then
				return
			end
		end
	end	
	return true
end

function PreArmstrong_AddOnScreenNotification(id, callback, params, cycle_objs, map)
	assert(not cycle_objs or type(cycle_objs) == "table")
	params = params or {}
	local preset, notif_map
	local orig_id = id
	id, preset, orig_id, notif_map = GetOnScreenNotificationPreset(orig_id, params, map)
	if not preset then
		return
	end
	if preset.show_once and g_ShownOnScreenNotifications[id] then
		return
	end
		
	-- edit the existing one instead of creating new one on each update, e.g. SA_CustomNotification
	-- change the orig_id idx in ActiveOnScreenNotifications_OrigIdIdx
	-- change the map index in ActiveOnScreenNotifications_MapIdx()
	notif_map = notif_map or map
	local entry = pack_params(id or false, callback or false, params or false, cycle_objs or false, notif_map or false, orig_id or false)
	local idx = table.find(g_ActiveOnScreenNotifications, 1, id) or (#g_ActiveOnScreenNotifications + 1)
	local same_entry = is_same_entry(params, (g_ActiveOnScreenNotifications[idx] or empty_table)[3])
	
	g_ActiveOnScreenNotifications[idx] = entry
	
	if not notif_map or notif_map == "all" or notif_map == CurrentMap then
		local dlg = GetDialog("OnScreenNotificationsDlg")
		if not dlg then
			if not GetInGameInterface() then
				return
			end
			dlg = OpenDialog("OnScreenNotificationsDlg", GetInGameInterface())
		end
		dlg:AddNotification(id, preset, callback, params, cycle_objs, orig_id)
		g_ShownOnScreenNotifications[id] = true
		UpdateDisplayedNotifications(CurrentMap)
	end

	return id
end

function ActiveOnScreenNotifications_OrigIdIdx()
	return 6
end

function ActiveOnScreenNotifications_MapIdx()
	return 5
end

--[[@@@
Display a custom on-screen notification.
@function void AddCustomOnScreenNotification(string id, string title, string text, string image, function callback, table params)
@param string id - unique identifier of the notification.
@param string title - title of the notification.
@param string text - body text of the notification.
@param string image - path to the notification icon.
@param function callback - optional. Function called when the user clicks the notification.
@param table params - optional. additional parameters.
@param string map - map the notification belongs to. Use false for global notifications (default=MainMap).
Additional parameters are supplied to the translatable texts, but can also be used to tweak the functionality of the notification:
- _'cycle_objs'_ will cause the camera to cycle through a list of _GameObjects_ or _points_ when the user clicks the notification.
- _'priority'_ changes the priority of the notification (choose between _"Normal"_, _"Important"_ and _"Critical"_; default=_"Normal"_).
- _'dismissable'_ dictates the dismissability of the notification (default=_true_)
- _'close_on_read'_ will cause the notification to disappear when the user clicks on it (default=_false_).
- _'expiration'_ is the amount of time (in _milliseconds_) that the notification will stay on the screen (default=_-1_).
- _'game_time'_ decides if the expiration countdown is done in _RealTime_ or _GameTime_ (default=_false_).
- _'display_countdown'_ must be _true_ if the _expiration_ countdown will be displayed in the notification texts (will be formatted and supplied to the translatable texts as _'countdown'_ parameter; this requires _'game_time'_ to be _true_).
]]
function AddCustomOnScreenNotification(id, title, text, image, callback, params, map)
	assert(not OnScreenNotificationPresets[id], string.format("Custom OnScreenNotification: Duplicates the id of preset.(id - %s).",tostring(id)))
	params = params or {}
	local cycle_objs = params.cycle_objs
	local orig_id = id
	if map == nil then
		map = MainMap
	end
	
	local mapname = map and (map.name .. tostring(map.slot)) or ""
	id = id .. mapname
	local entry = pack_params(id or false, callback or false, params or false, cycle_objs or false, map or false, orig_id or false)

	--The difference between this function and the original 'AddOnScreenNotification()' is that here we create a mock preset:
	--Note: this function is useful for modding, but not all functionality is documented.
	local data = {
		id = id,
		name = id,
		title = title,
		text = text,
		image = image, 
	}
	table.set_defaults(data, params)
	setmetatable(data, OnScreenNotificationPreset)
	entry.custom_preset = data
	-- edit the existing one instead of creating new one on each update
	local idx = table.find(g_ActiveOnScreenNotifications, 1, id) or #g_ActiveOnScreenNotifications + 1
	g_ActiveOnScreenNotifications[idx] = entry
	
	local dlg = GetDialog("OnScreenNotificationsDlg")
	if not dlg then
		if not GetInGameInterface() then
			return
		end
		dlg = OpenDialog("OnScreenNotificationsDlg", GetInGameInterface())
	end
	dlg:AddCustomNotification(data, callback, params, cycle_objs, orig_id)
	g_ShownOnScreenNotifications[id] = true
end

function LoadCustomOnScreenNotification(notification)
	local data = notification.custom_preset or empty_table
	local id, callback, params, cycle_objs, map, orig_id = unpack_params(notification)

	g_ActiveOnScreenNotifications[#g_ActiveOnScreenNotifications + 1] = notification
	
	local dlg = GetDialog("OnScreenNotificationsDlg")
	if not dlg then
		if not GetInGameInterface() then
			return
		end
		dlg = OpenDialog("OnScreenNotificationsDlg", GetInGameInterface())
	end
	--data.id = id
	dlg:AddCustomNotification(data, callback, params, cycle_objs, orig_id)
	g_ShownOnScreenNotifications[id] = true
end

function FindOnScreenNotification(id, map)
	local mapname =  map and (map.name .. tostring(map.slot)) or ""
	local orig_id = id
	id = id .. mapname
	
	local orig_id_idx = ActiveOnScreenNotifications_OrigIdIdx()
	local map_idx = ActiveOnScreenNotifications_MapIdx()
	for idx, entry in ipairs(g_ActiveOnScreenNotifications) do
		if (entry[1]==id or entry[1]==orig_id) or (entry[orig_id_idx]==orig_id and (not entry[map_idx] or entry[map_idx]==map)) then
			return idx
		end
	end
end

function RemoveOnScreenNotification(id, map)
	local dlg = GetDialog("OnScreenNotificationsDlg")
	local orig_id = id
	local preset = OnScreenNotificationPresets[id]	
	local calc_map = CalcNotificationMap(preset, map)
	local notif_id
	local idx = FindOnScreenNotification(orig_id, calc_map)
	
	local dlg = GetDialog("OnScreenNotificationsDlg")
	if idx then
		notif_id = g_ActiveOnScreenNotifications[idx][1] or orig_id
		table.remove(g_ActiveOnScreenNotifications, idx)
	end	
	
	if dlg then
		if notif_id then
			dlg:RemoveNotification(notif_id)
			if not calc_map or calc_map == CurrentMap then
				UpdateDisplayedNotifications(CurrentMap)
			end
		else	
		--	assert(not dlg:GetNotificationById(id, calc_map), string.format("Notification %s found only in dlg", id))
		end
	end
end

function IsOnScreenNotificationShown(notif_id, subnotif_id)
	local dlg = GetDialog("OnScreenNotificationsDlg")
	return dlg and dlg:IsActive(notif_id, subnotif_id)
end

function ShowNotifications() -- called on load game
	local notifications = g_ActiveOnScreenNotifications
	g_ActiveOnScreenNotifications = {}
	for _, notification in ipairs(notifications) do
		if notification.custom_preset then
			LoadCustomOnScreenNotification(notification)
		else	
			local id, callback, params, cycle_objs, map, orig_id = unpack_params(notification)
			AddOnScreenNotification(orig_id, callback, params, cycle_objs, map)
		end
	end
	UpdateDisplayedNotifications(CurrentMap)
end

function GetOnScreenNotificationCountForMap(map)
	local map_notifications = table.ifilter(g_ActiveOnScreenNotifications, function(k, v) return not map or v[5] == map end)
	return #map_notifications
end

function HasOnScreenNotficationsOnMap(map)
	return GetOnScreenNotificationCountForMap(map) > 0
end

function HasOnScreenNotficationsOnMapOfPriority(map, priority)
	local map_notifications = table.ifilter(g_ActiveOnScreenNotifications, function(k, v) return not map or v[5] == map end)
	for _, notification in ipairs(map_notifications) do
		local id, callback, params, cycle_objs, map , orig_id = unpack_params(notification)
		local preset, oid 
		id, preset, oid = GetOnScreenNotificationPreset(orig_id, params, map)
		if not preset then
			preset = notification.custom_preset
		end
		if preset and table.find(priority, preset.priority) then
			return true
		end
	end
	return false
end

OnMsg.InGameInterfaceCreated = ShowNotifications

local function AchievementUnlockedParamFunc(displayed_in_notif)
	return {count = #displayed_in_notif, rollover_title = T(222329795507, "Achievement Unlocked"), items = displayed_in_notif or empty_table}
end

if FirstLoad then
	g_AchievementUnlockedNotif = {}
end

function OnMsg.AchievementUnlocked( achievement)
	if HasInGameAchievementUI() then
		local data = AchievementPresets[achievement]
		local data = {achievement = data.display_name, description = data.description,
					 		reason =  T(767659358331, "<achievement> - <description>"), }
		RequestStaticDataNotif(g_AchievementUnlockedNotif, "AchievementUnlocked", false, AchievementUnlockedParamFunc,data, false, true)
		--local params = { achievement = data.display_name, description = data.description }
		--AddOnScreenNotification("AchievementUnlocked", nil, params)
	end
end

function OnMsg.GatherFXActions(list)
	list[#list + 1] = "NotificationDismissed"
end

function GetOnScreenNotificationDismissable(id, map)
	local notification = GetOnScreenNotification(id, map)
	if notification then
		return notification.dismissable
	end
end

function GetFormattedExpirationString(start_time, end_time, raw, min_one_hour)
	if not end_time then
		return T{""}
	end
	
	local text
	local time = end_time - start_time
	local sols = time / const.DayDuration
	local hours = (time % const.DayDuration) / const.HourDuration
	hours = min_one_hour and sols == 0 and Max(hours, 1) or hours
	if time >= const.DayDuration then
		if hours > 0 then
			text = sols > 1 and T{4108, "<sols> Sols <hours> h", sols = sols, hours = hours} or T{4109, "1 Sol <hours> h", hours = hours}
		else
			text = sols > 1 and T{4110, "<sols> Sols", sols = sols} or T(4111, "1 Sol")
		end
	else
		text = T{4112, "<hours> h", hours = hours}
	end
	
	return raw and { sols = sols > 0 and sols or "", sols_text = sols > 1 and T(3779, "Sols") or sols == 1 and T(709957446161, "Sol") or "", hours = hours > 0 and hours or "", hours_text = hours > 0 and T(213818079254, "h") or "" } or text
end

function CloseOnscreenNotificationPopup(except)
	local dlg = GetDialog("OnScreenNotificationsDlg")
	local ctrls = dlg and dlg.idNotifications
	for _, ctrl in ipairs(ctrls) do
		if ctrl~=except and ctrl.popup then
			ctrl.fix_popup = false
			ctrl:DestroyRolloverPopup()
		end
	end
end
