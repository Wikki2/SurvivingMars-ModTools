function GetHUDButtonIdsCombo()
	return	{	"idOverview","idColonyControlCenter","idGoals","idBuild", 
				"idResearch", "idResupply", "idElections", "idPlanetaryView", 
				"idMilestones","idHints","idMenu", 
				"idIndependence",
			 }
end

GameVar("g_HUDNotifications", {})

function AddHUDNotification(notif_id, context)
	local preset = HUDNotifications[notif_id]
	local button_id = preset.button_id
	assert(button_id)
	if not button_id then 
		return 
	end
	
	g_HUDNotifications = g_HUDNotifications or {}
	local list = g_HUDNotifications[button_id] or {}
	if preset.warning then
		list.warnings = list.warnings or {}
		table.insert(list.warnings,{id = notif_id, context = context or false})
	else	
		list.notifications = list.notifications or {}
		table.insert(list.notifications,{id = notif_id, context = context or false})
	end
	g_HUDNotifications[button_id] = list
	UpdateHUDNotificationUI(button_id)
	local sub = preset.warning and "Warning" or "Notification"
	PlayFX("AddHUDNotification"..sub, "start",button_id)
	
	-- voiced_text
	HUDNotificationPlayVoicedText(preset)
end

GameVar("HUDNotificationVoicesQueue",{ })
GameVar("HUDNotificationVoicesCooldown",{ })
function HUDNotificationPlayVoicedText(preset)
	local voiced_text = preset.voiced_text
	if voiced_text and voiced_text ~= "" and GameTime() > const.ForbidNotificationVoicesBeforeTime then
		if g_Voice:IsPlaying() or IsValidThread(g_Voice.thread) then
			table.insert(HUDNotificationVoicesQueue,{preset.id,voiced_text}) --enqueue voice
		else
			HUDNotificationVoicesQueue = { } --begin new voice queue
			PlayHUDNotificationVoicedText(voiced_text, preset.id)
		end
	end
end

function PlayHUDNotificationVoicedText(voiced_text, id)
	local text_id =  TGetID(voiced_text)
	local now = GameTime()
	local last_played = HUDNotificationVoicesCooldown[id]  --or HUDNotificationVoicesCooldown[text_id]
	if not last_played or (last_played + const.NotificationVoiceCooldown) <= now then
		PlayVoicedText(voiced_text, HUDNotificationPlayNextVoice)
		--HUDNotificationVoicesCooldown[text_id] = now
		HUDNotificationVoicesCooldown[id] = now
		return true
	end
end

function HUDNotificationPlayNextVoice()
	-- This fn. is called from within Voice:Play() (this is the callback).
	-- This creates a sort of loop that goes on until the voices queue is empty
	--     or the notif. voice is interrupted by someone else calling Voice:Play().
	-- Note: the queue is cleared before starting the loop.
	local notif_dlg = GetDialog("OnScreenNotificationsDlg")
	while next(HUDNotificationVoicesQueue) do
		local data = HUDNotificationVoicesQueue[1]
		local notif_id,voiced_text = data[1],data[2] 
		table.remove(HUDNotificationVoicesQueue, 1)
		--skip over voices for notifs. that have been dismissed
		if  IsHUDNotificationShown(notif_id) then
			if PlayHUDNotificationVoicedText(voiced_text, notif_id) then
				break
			end
		end
	end
end

function UpdateHUDNotification(notif_id, func)
	local preset = HUDNotifications[notif_id]
	local button_id = preset.button_id
	assert(button_id)
	if not button_id then
		return
	end
	
	g_HUDNotifications = g_HUDNotifications or {}
	local list = g_HUDNotifications[button_id] or {}
	
	if preset.warning then
		list = list.warnings or {}
		local idx = table.find(list, "id", notif_id) or (#list+1)
		list[idx] = { id = notif_id, context = func(list[idx] and list[idx].context or {}) }
		g_HUDNotifications[button_id] = g_HUDNotifications[button_id] or {}
		g_HUDNotifications[button_id].warnings = list
		PlayFX("AddHUDNotificationWarning", "start", button_id)
	else
		list = list.notifications or {}
		local idx = table.find(list, "id", notif_id) or (#list+1)
		list[idx] = { id = notif_id, context = func(list[idx] and list[idx].context or {}) }
		g_HUDNotifications[button_id] = g_HUDNotifications[button_id] or {}
		g_HUDNotifications[button_id].notifications = list
		PlayFX("AddHUDNotificationNotification", "start", button_id)
	end
	
	UpdateHUDNotificationUI(button_id)
end

function RemoveHUDNotification(notif_id, context)
	local button_id = HUDNotifications[notif_id].button_id
	local preset = HUDNotifications[notif_id]
	local list = g_HUDNotifications[button_id]
	local change = false
	if list then
		local sub = preset.warning and "warnings" or "notifications"
		if context then
			for i=#(list[sub]),1,-1 do
				local itm = list[sub][i]
				if itm.id==notif_id and table.equal_values(itm.context,context) then
					table.remove(list[sub],i)
					change = true
					break
				end
			end
		else
			table.remove_value(list[sub] or {}, "id" , notif_id)
			change = true
		end
		if change and not next(list[sub]) then
			list[sub] = nil
			change = true
		end
		if change and not next(list) then
			list = nil
			change = true
		end	
		if change then
			g_HUDNotifications[button_id] = list
			UpdateHUDNotificationUI(button_id)
			local sub = preset.warning and "Warning" or "Notification"
			PlayFX("RemoveHUDNotification"..sub, "start",button_id)
		end
	end	
end

function IsHUDNotificationShown(notif_id)
	local preset = HUDNotifications[notif_id]
	local button_id = preset.button_id
	local sub = preset.warning and "warnings" or "notifications"
	local list = g_HUDNotifications[button_id]
	if not list then return false end
	return table.find(list[sub], "id", notif_id)
end

function RemoveHUDNotificationByButtonId(button_id, sub_type)
	if not g_HUDNotifications[button_id] then
		return 
	end
	if sub_type then
		g_HUDNotifications[button_id][sub_type] = nil
	else	
		g_HUDNotifications[button_id] =  nil
	end
	UpdateHUDNotificationUI(button_id)
end

function UpdateHUDNotificationUI(button_id)
	local hud = GetHUD()
	local ctrl = hud and hud[button_id]
	if not ctrl then return end	
	if ctrl.Update then
		ctrl:Update() -- independence
	else	
		ctrl.parent:Update()-- bottom buttons
	end
end

function FindHUDNotificationIconForButton(button_id)
	if not g_HUDNotifications or not next(g_HUDNotifications[button_id]) then
		return
	end	
	
	return next(g_HUDNotifications[button_id].warnings) and "warning" or "notification"
end

function PrepareHUDNotificationText(button_id)
	if not g_HUDNotifications[button_id] then
		return ""
	end
	local list = g_HUDNotifications[button_id]
	local warnings = ""
	for _, w in ipairs(list.warnings) do
		local preset = HUDNotifications[w.id]
		if preset then
			warnings = warnings..Untranslated("\n")..T{preset.text, w.context}
		end
	end
	local notifications = ""
	for _, n in ipairs(list.notifications) do
		local preset = HUDNotifications[n.id]
		if preset then
			notifications = notifications ..Untranslated("\n").. T{preset.text, n.context}
		end
	end
	local text = ""
	if warnings~="" then
		text = TLookupTag("<red>")..warnings..TLookupTag("</red>")
	end	
	if notifications ~="" then
		text = text..Untranslated("\n")..TLookupTag("<yellow>")..notifications..TLookupTag("</yellow>")
	end	
	return text
end	