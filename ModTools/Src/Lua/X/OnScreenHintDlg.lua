local function TutorialsCombo()
	local combo = { }
	for name in pairs(g_TutorialScenarios) do
		table.insert(combo, name)
	end
	table.sort(combo)
	table.insert(combo, 1, "none")
	
	return combo
end

DefineClass.OnScreenHint = {
	__parents = {"Preset"},
	properties = {
		{  id = "save_in", editor = false,},
		{ category = "General", id = "title",        name = T(1000016, "Title"),        editor = "text",           default = "", translate = true },
		{ category = "General", id = "voiced_text",  name = T(6855, "Voiced Text"),        editor = "text", lines = 1, default = "", translate = true, context = VoicedContextFromField("actor")},
		{ category = "General", id = "actor",        name = T(6857, "Voice Actor"),        editor = "combo",           default = "narrator", items = VoiceActors },
		{ category = "General", id = "text",         name = T(1000145, "Text"),         editor = "text", lines = 1, default = "", translate = true },
		{ category = "General", id = "gamepad_text", name = T(4094, "Gamepad text"), editor = "text", lines = 1, default = "", translate = true },
		{ category = "General", id = "tutorial",     name = T(8982, "Tutorial"),                 editor = "combo",           default = "none", items = TutorialsCombo },
		{ category = "Misc", id = "encyclopedia_image",     name = T(161, "Encyclopedia Image"),         editor = "browse",           default = "", folder = "UI" },
		{ category = "Misc", id = "video",           name = T(1000124, "Video"),            editor = "preset_id", preset_class = "VideoDef", default = false },
		{ category = "Misc", id = "video_xbox",      name = T(11832, "Xbox Video"),         editor = "preset_id", preset_class = "VideoDef", default = false },
		{ category = "Misc", id = "video_ps4",       name = T(11833, "PS4 Video"),          editor = "preset_id", preset_class = "VideoDef", default = false },
		{ category = "Misc", id = "video_ps5",       name = T(524498145150, "PS5 Video"),   editor = "preset_id", preset_class = "VideoDef", default = false },
		{ category = "Misc", id = "platform", editor = "text", default = false },
	},

	GlobalMap = "OnScreenHintPresets",
	EditorMenubarName = "On-Screen Hints",
	EditorMenubar = "Editors",
	HasSortKey = true,
	Dock = "bottom",
}

function OnScreenHint:GetVideoDef()
	if IsUIStyleUsingGamepad() then
		return
			ShouldShowPS4Images() and self.video_ps4 or
			ShouldShowPS5Images() and self.video_ps5 or
			self.video_xbox
	else
		return self.video
	end
end

GameVar("g_ShownOnScreenHints", {})
DefineClass.OnScreenHintDlg = {
	__parents = { "OnScreenHintDlgUI" },
}

function OnScreenHintDlg:SetParent(parent)
	XDialog.SetParent(self, parent)
	if parent then
		local igi = GetInGameInterface()
		if igi and igi.idTopCenter == parent then
			self:SetMargins(box(0,  -20, 0, 0))
		else	
			self:SetMargins(box(0,  0, 0, 0))
		end
	end
end

function OnScreenHintDlg:CurrentHintId()
	return g_ShownOnScreenHints[self.current_page]
end

function OnScreenHintDlg:ShowHint(hint_id)
	local page = table.find(g_ShownOnScreenHints, hind_id)
	if not page then
		return
	end
	
	self:ShowPage(page)
	return true
end

function OnScreenHintDlg:ShowPage(page)
	page = Clamp(page, 1, #g_ShownOnScreenHints)
	self.current_page = page
	
	local hint_id = self:CurrentHintId()
	if hint_id then
		local hint_obj = g_ActiveHints[hint_id]
		self.context = hint_obj
		self:SetMinimized(false)
		UpdateHintHighlight(g_Classes[hint_id].highlight_dialog)
		Msg("OnScreenHintChanged", hint_obj)
	else--if not hint_id then
		self:SetMinimized(true)
		self.current_page = 0
		Msg("OnScreenHintChanged", false)
	end
end

function OnScreenHintDlg:AddHint(hint_id)
	if table.find(g_ShownOnScreenHints, hint_id) then
		return
	end
	local new_page = #g_ShownOnScreenHints + 1
	g_ShownOnScreenHints[new_page] = hint_id
	self:ShowPage(new_page)
end

function OnScreenHintDlg:DismissCurrentHint()
	return HintDisable(self:CurrentHintId())
end

function OnScreenHintDlg:RemoveHint(hint_id)
	if not table.remove_entry(g_ShownOnScreenHints, hint_id) then
		return false
	end
	self:ShowPage(self.current_page)
	return true
end

function OnScreenHintDlg:RemoveMultipleHints(hint_ids_set)
	local new_hints = {}
		
	for i,hint_id in ipairs(g_ShownOnScreenHints) do
		if not hint_ids_set[hint_id] then
			new_hints[#new_hints + 1] = hint_id
		end
	end
	
	g_ShownOnScreenHints = new_hints
	self:ShowPage(self.current_page)
	return true
end

function OnScreenHintDlg:SetMinimized(minimized)
	if self.minimized == minimized then
		self:UpdateVisuals()
		return
	end
	self.minimized = minimized
	if not minimized then
		self.idMaximizedControls:SetVisible(true, "instant")
	end
	self:DeleteThread("HideMinimized")
	self:CreateThread("HideMinimized", function(self)
		local minimized = self.minimized
		local visible_minimized = self:IsMinimizedVisible()
		local duration = const.InterfaceAnimDuration
		local ctrls = {"idMaximizedControls"}
		local prev = self.idVideoContent:GetVisible()
		self.idVideoContent:SetVisible(false)
		for i,id in ipairs(ctrls) do
			local ctrl = self[id]
			local show_this_ctrl = not minimized
			ctrl:AddInterpolation{
				id = "move",
				type = const.intRect,
				duration = duration,
				originalRect = box1000,
				flags = show_this_ctrl and const.intfInverse or 0,
				autoremove = true,
				OnLayoutComplete = function (self, ctrl)
					self.targetRect = Offset(box1000, 0, -ctrl.box:sizey())
				end,
			}
			if show_this_ctrl then
				ctrl:SetVisible(true, "instant")
			end
		end
		Sleep(duration)
		if minimized then
			self.idMaximizedControls:SetVisible(false, "instant")
		end
		self.idVideoContent:SetVisible(prev)
	end, self)
	
	self:UpdateVisuals()
end

function OnScreenHintDlg:SetHiddenMinimized(hidden)
	self.hidden_minimized = self.hidden_minimized + (hidden and 1 or -1)
	--each 'set hidden' call must correspond to exactly one 'set visible' call
	assert(self.hidden_minimized >= 0)
	self:UpdateMinimizedVisibility()
end

------------------------------------------------------------------------------------

function GetOnScreenHintDlg()
	local dlg = GetDialog("OnScreenHintDlg")
	if not dlg and (HintsEnabled or g_Tutorial) and GameState.gameplay and GetInGameInterface()then
		dlg = OpenDialog("OnScreenHintDlg", GetInGameInterface().idTopCenter)	
	elseif not HintsEnabled and not g_Tutorial then
		CloseDialog("OnScreenHintDlg")
		return
	end
	
	return dlg
end

function AddOnScreenHint(hint)
	local dlg = GetOnScreenHintDlg()
	if dlg then
		local hint_id = type(hint) == "string" and hint or hint.class
		dlg:AddHint(hint_id)
	end
end

function RemoveOnScreenHint(hint)
	local dlg = GetDialog("OnScreenHintDlg")
	if dlg then
		local hint_id = type(hint) == "string" and hint or hint.class
		dlg:RemoveHint(hint_id)
	end
end

function RemoveMultipleOnScreenHints(hint_ids_set)
	local dlg = GetOnScreenHintDlg()
	if dlg then dlg:RemoveMultipleHints(hint_ids_set) end
end

function DismissCurrentOnScreenHint()
	local dlg = GetOnScreenHintDlg()
	if dlg and not dlg.minimized then
		dlg:DismissCurrentHint()
		return true
	end
end

function UpdateHintHighlight(dialog_id)
	if not dialog_id then return end
	
	--dialog_id can either be a string (some ID) or a table of dialog IDs
	local dialog_id = type(dialog_id)=="table" and dialog_id or {dialog_id} 
	
	for i=1, #dialog_id do
		local highlight_dialog = GetDialog(dialog_id[i])
		if highlight_dialog and highlight_dialog:HasMember("UpdateHintHighlight") then
			highlight_dialog:UpdateHintHighlight()
		end
	end	
end

function UpdateOnScreenHintDlg()
	local dlg = GetOnScreenHintDlg()
	if dlg then
		dlg:ShowPage(dlg.current_page)
	end
end

ShowLastHint = UpdateOnScreenHintDlg

------------------------------------------------------------------------------------

function OnScreenHintDlg:OnSetFocus()
	--this prevents focusing this dlg in the research dlg (conflicting old/new UI)
	self:SetFocus(false)
end

function OnScreenHintDlg:OnXButtonDown(button, controller_id)
	--We should never be here (see InterfaceModeDialog:OnXButtonDown), but just in case
	assert(false, "Invalid focus on OnScreenHintDlg")
	if button == "Back" then
		self.idClose:Press()
		return "break"
	elseif button == "ButtonB" then
		self:SetFocus(false)
		return "break"
	end
	
	return "break"
end

function OnScreenHintDlg:GetVideoDef(hint)
	hint = hint or OnScreenHintPresets[self:CurrentHintId()]
	return hint:GetVideoDef()
end

function OnScreenHintDlg:UpdateVisuals()
	local gamepad = UseGamepadUI()
	local data = OnScreenHintPresets[self:CurrentHintId()]
	--set texts
	local video
	if data then
		self.idTitle:SetText(data.title)
		local body_text = (gamepad and data.gamepad_text ~= "") and data.gamepad_text or data.text
		body_text = T{body_text, self.context}
		local text = (data.voiced_text ~= "") and (data.voiced_text.."\n\n"..body_text) or body_text
		self.idText:SetText(T{text, self.context})
		self.idPage:SetText(Untranslated(string.format("%d/%d", self.current_page, #g_ShownOnScreenHints)))
		self.idGamepadHint:SetText(self.idGamepadHint:GetText())
		video = self:GetVideoDef(data)
	end
	if video and video ~= "" then
		self.idVideoContent:SetVisible(true)
		if video ~= self.idVideo:GetVideoDefId() or self.idVideo.state ~= "playing" then
			self.idVideo:ClearVideo()
			self.idVideo:SetVideoDefId(video)
			self.idVideo:Play()
		end
		self.idText:SetMaxWidth(360)
		self.idText:SetMinWidth(360)
	else
		self.idText:SetMaxWidth(720)
		self.idText:SetMinWidth(150)
		self.idVideo:Stop()
		self.idVideoContent:SetVisible(false)
	end
	--update pages
	if gamepad or self.minimized then
		self.idNext:SetVisible(false, "instant")
		self.idPrev:SetVisible(false, "instant")
	else
		local bNext = self.current_page < #g_ShownOnScreenHints and #g_ShownOnScreenHints > 1
		self.idNext:SetVisible(bNext, "instant")
		local bPrev = self.current_page > 1 and #g_ShownOnScreenHints > 1
		self.idPrev:SetVisible(bPrev, "instant")
	end
	self.idPage:SetVisible(self.idPrev:GetVisible() or self.idNext:GetVisible())
	local maximized = not self.minimized
	--gamepad ctrls
	self.idGamepadHint:SetVisible(gamepad and maximized)
	self.idGamepadDismiss:SetVisible(gamepad and maximized)
	--non-gamepad ctrls
	self.idEncyclopediaBtn:SetVisible(not gamepad and maximized)
	self.idClose:SetVisible(not gamepad and maximized)
	self:UpdateMinimizedVisibility()
--	self.idMinimized.idActualText:SetText(gamepad and T(8983, "<Back> Hints") or T(4248, "Hints"))
end

function OnScreenHintDlg:UpdateMinimizedVisibility()
end

function OnScreenHintDlg:IsMinimizedVisible()
	return self.minimized and self.hidden_minimized == 0
end

function OnMsg.GamepadUIStyleChanged()
	local hintdlg = GetDialog("OnScreenHintDlg")
	if hintdlg then
		hintdlg:UpdateVisuals()
	end
end

function OnMsg.OnControllerTypeChanged(controller_type)
	local hintdlg = GetDialog("OnScreenHintDlg")
	if hintdlg then
		hintdlg:UpdateVisuals()
	end
end

function HintHighlightIconAnimation(element)
	while true do
		local origianl_size = element.box
		local small_size = origianl_size:grow(-1)
		local big_size = origianl_size:grow(1)
		element:AddInterpolation{
			id = "fadein",
			type = const.intAlpha,
			startValue = 0,
			endValue = 255,
			duration = 150,
			autoremove = true,
		}
		element:AddInterpolation{
			id = "zoomin",
			type = const.intRect,
			originalRect = small_size,
			targetRect = big_size,
			duration = 150,
		}
		Sleep(200)
		element:AddInterpolation{
			id = "fadeout",
			type = const.intAlpha,
			startValue = 255,
			endValue = 0,
			duration = 1000,
			autoremove = true,
		}
		element:AddInterpolation{
			id = "zoomout",
			type = const.intRect,
			originalRect = big_size,
			targetRect = small_size,
			duration = 1000,
		}
		Sleep(1000)
	end
end
