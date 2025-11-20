EncyclopediaCategoryNames = {
	{value = "Buildings", text = T(3980, "Buildings")},
	{value = "Units", text = T(3981, "Units")},
	{value = "Deposits", text = T(3982, "Deposits")},
	{value = "Disasters", text = T(3983, "Disasters")},
	{value = "Anomalies", text = T(3984, "Anomalies")},
}


function OpenEncyclopedia(encyclopedia_id)
	if GameState.gameplay then
		GameState.Encyclopedia = true
		CreateRealTimeThread(function() 
			if not GameState.IGMainMenu then
				WaitEncyclopedia(encyclopedia_id)
			else
				GameState.Encyclopedia = false
			end
		end)
	end
end

function WaitEncyclopedia(encyclopedia_id, opened_from_menu)
	WaitDialog("Encyclopedia", nil, {encyclopedia_id = encyclopedia_id})
end

DefineClass.Encyclopedia = {
	__parents = {"MarsDialog"},
	InternalModes = "categories, items",
	HandleMouse = true,
	NoTransparentMsgs = true,
}

function Encyclopedia:Init(parent, context)
	self.context = context or {}
	if parent == self.desktop then
		--layers
		XHideInGameInterfaceLayer:new({}, self)
		XPauseLayer:new({}, self)
		XCameraLockLayer:new({}, self)
	end
	--background image
	XImage:new({
		Dock = "box",
		Image = "UI/Encyclopedia Background.tga",
		ImageFit = "largest",
	}, self)
	--margins window
	local container = XWindow:new({
		Margins = box(60, 58, 0, 40),
	}, self)
	container.Open = function(self, ...)
		XWindow.Open(self, ...)
		self:SetMargins(GetSafeMargins(self:GetMargins()))
	end
	--title
	local ctrl = XTemplateSpawn("DialogTitleNew", container, self.context)
	ctrl:SetId("idTitle")
	ctrl:SetMargins(box(53, 0, 0, 0))
	ctrl:SetTitle(T(5473, "ENCYCLOPEDIA"))
	ctrl:SetBigTitle(true)
	ctrl:ResolveId("idFrame"):SetMinWidth(462)
	--action bar
	ctrl = XTemplateSpawn("ActionBarNew", container, self.context)
	ctrl:SetMargins(box(55, 0, 0, 0))
	--left column
	local window_left = XWindow:new({
		Dock = "left",
		Margins = box(0, 55, 0, 40),
	}, container)
	XList:new({
		Id = "idList",
		Margins = box(21, 0, 20, 0),
		BorderWidth = 0,
		MinWidth = 500,
		MaxWidth = 500,
		Clip = false,
		MouseScroll = true,
		Background = RGBA(0,0,0,0),
		FocusedBackground = RGBA(0,0,0,0),
		ShowPartialItems = false,
		VScroll = "idScroll",
		WorkUnfocused = true,
		GamepadInitialSelection = false,
		LayoutVSpacing = 13,
	}, window_left)
	ctrl = XTemplateSpawn("ScrollbarNew", window_left, self.context)
	ctrl:SetId("idScroll")
	ctrl:SetTarget("idList")
	--right description window
	local desc_window = XWindow:new({
		Id = "idDescrWindow",
		Padding = box(0, 48, 150, 0),
		LayoutMethod = "VList",
	}, container)
	desc_window:SetVisible(false)
	XText:new({
		Id = "idArticleTitle",
		Padding = box(18, 0, 0, 0),
		Dock = "top",
		TextStyle = "PGTitle2Big",
		Translate = true,
		HandleMouse = false,
		DrawOnTop = true,
	}, desc_window)
	--description image
	local win = XWindow:new({
		Margins = box(20, -6, 0, 0),
		Dock = "top",
		HAlign = "left",
	}, desc_window)
	HUDDecoration:new({
		Margins = box(0, 0, 0, 16),
		FlipX = true,
		Dock = "top",
		MinWidth = 512,
	}, win)
	win = XWindow:new({
		HAlign = "left",
	}, win)
	XFrame:new({
		Id = "idImageBackground",
		Image = "UI/Encyclopedia/e_shadow_img.png",
		ImageFit = "smallest",
		FoldWhenHidden = true,
		Dock = "box",
		Margins = box(-100, -110, -100, -90),
		FrameBox = box(120, 170, 120, 170),
	}, win)
	XImage:new({
		Id = "idImage",
		Image = "UI/Encyclopedia/Concrete.tga",
		ImageFit = "smallest",
		FoldWhenHidden = true,
		HAlign = "left",
		VAlign = "top",
		MaxHeight = 403,
		Margins = box(0, 0, 0, 20),
	}, win)
	XVideo:new({
		Id = "idVideo",
		HAlign = "left",
		FoldWhenHidden = true,
		MinWidth = 512,
		MaxWidth = 512,
		MinHeight = 384,
		MaxHeight = 384,
		Looping = true,
		Margins = box(0, 0, 0, 20),
	}, win)
	local scroll_area = XScrollArea:new({
		Id = "idDescrTextArea",
		IdNode = false,
		VScroll = "idArticleScroll",
		MouseWheelStep = 40,
	}, desc_window)
	ctrl = XTemplateSpawn("ScrollbarNew", desc_window, self.context)
	ctrl:SetId("idArticleScroll")
	ctrl:SetTarget("idDescrTextArea")
	ctrl:SetPadding(box(0, 0, 10, 0))
	XText:new({
		Id = "idDescription",
		TextStyle = "RolloverDescriptionStyle",
		HandleMouse = false,
		Translate = true,
	}, scroll_area)
end

function Encyclopedia:Close(...)
	GameState.Encyclopedia = false
	return XDialog.Close(self, ...)
end

function Encyclopedia:Open(...)
	local enc_id = self.context.encyclopedia_id or ""
	local cat_id
	if enc_id ~= "" then
		local article
		ForEachPreset(EncyclopediaArticle, function(preset, list)
			if preset.title_id == enc_id then
				article = preset
			end
		end)
		cat_id = article and article.group
		cat_id = cat_id or BuildingTemplates[enc_id] and "Buildings"
		cat_id = cat_id or OnScreenHintPresets[enc_id] and "Hints"
	end
	XDialog.Open(self, ...)
	self:SetMode(cat_id and "items" or "categories", {category_id = cat_id})
end

function Encyclopedia:OnDialogModeChange(mode, dialog)
	self:RespawnListContent()
	self:RebuildActionbar()
	if self.window_state == "destroying" then return end
	if mode == "categories" then
		self.idTitle:SetTitle(T(5473, "ENCYCLOPEDIA"))
		self.idList:SetLayoutVSpacing(13)
	elseif mode == "items" then
		self.idTitle:SetTitle(self.mode_param.title_text_upper)
		self.idList:SetLayoutVSpacing(5)
	end
end

function Encyclopedia:RespawnListContent()
	local list = self.idList
	list:Clear()
	local items = self:GetListItems()
	local i = 0
	for k, v in ipairs(items) do
		i = i + 1
		local is_category = v.category_id and v.title_id == ""
		local button = XTextButton:new({
			Translate = true,
			Background = RGBA(0,0,0,0),
			FocusedBackground = RGBA(0,0,0,0),
			RolloverBackground = RGBA(0,0,0,0),
			PressedBackground = RGBA(0,0,0,0),
			MouseCursor = "UI/Cursors/Rollover.tga",
			FXMouseIn = "MenuItemHover",
			FXPress = "MenuItemClick",
			FXPressDisabled = "UIDisabledButtonPressed",
			TextStyle = is_category and "ActionSmall" or "ListItem1R",
			FocusOrder = point(0,i),
			Margins = box(10, 0, 0, 0),
			OnPress = function(button, gamepad)
				local n = button.FocusOrder:y()
				if is_category then
					self:SetMode("items", {category_id = v.category_id, title_text_upper = v.title_text_upper})
					self.context.encyclopedia_id = v.category_id
				elseif not gamepad and (not list.selection or list.selection[1] ~= n) then
					list:SetSelection(n)
				end
			end,
			OnShortcut = function(button, shortcut, source)
				if shortcut == "Enter" or shortcut == "Space" or shortcut == "ButtonA" then
					button:Press(false)
					return "break"
				end
			end,
		}, list)
		local text = XText:new({
			Id = "idText",
			Translate = true,
			TextStyle = is_category and "ActionSmall" or "ListItem1R",
			Padding = box(2, 0, 2, 0),
			VAlign = "center",
			CalcTextColor = function (self, ...)
				return self.enabled and 
							(self.parent.rollover and self.RolloverTextColor or self.TextColor)
							or self.DisabledTextColor
			end,
		}, button)
		text:SetText(v.title_text_upper or v.title_text)
		local rollover_image = XImage:new({
			Id = "idRollover",
			ZOrder = 0,
			Margins = box(-3, 0, 0, 0),
			Dock = "box",
			HAlign = "left",
			VAlign = "bottom",
			Image = "UI/CommonRemaster/row_rollover_shine.png",
		}, button)
		rollover_image:SetVisible(false)
		local selected_image = XImage:new({
			Id = "idSelection",
			ZOrder = 0,
			Margins = box(-3, 0, 0, 0),
			Dock = "box",
			HAlign = "left",
			Image = "UI/CommonRemaster/row_selection_shine.png",
		}, button)
		selected_image:SetVisible(false)
		button.SetSelected = function(button, selected)
			button:SetFocus(selected)
			if selected then
				self:SetDescription(v)
			end
			if not is_category then
				button:ResolveId("idSelection"):SetVisible(selected)
				button:ResolveId("idText"):SetTextStyle(selected and "ListItemSelected1R" or "ListItem1R")
			end
		end
		button.OnSetFocus = function(button, ...)
			XCreateRolloverWindow(button, true)
			XTextButton.OnSetFocus(button, ...)
		end
		
		button.OnSetRollover = function(button, rollover)
			XTextButton.OnSetRollover(button, rollover)
			button:SetMargins(box(rollover and 0 or 10, 0, 0, 0))
			if is_category then
				local n = button.FocusOrder:y()
				if rollover and not terminal.desktop.inactive and (not list.selection or list.selection[1] ~= n) then
					list:SetSelection(n)
					self:SetDescription(v)
				end
			end
		end
	end
	local item, idx
	local enc_id = self.context and self.context.encyclopedia_id or ""
	if enc_id ~= "" then
		item, idx = table.find_value(items, "id", enc_id)
	end
	if item then
		list:SetSelection(idx)
		if self.context then
			self.context.encyclopedia_id = item.category_id
		end
	else
		list:SetInitialSelection()
	end
end

function Encyclopedia:RebuildActionbar()
	--delete old actions
	self:ClearActions()
	local close_effect = self.parent ~= self.desktop and "mode" or "close"
	if self.mode_param and self.mode_param.category_id then
		XAction:new({
			ActionName = close_effect == "mode" and T(217595830864, "MAIN MENU") or T(4523, "CLOSE"),
			ActionId = "close",
			ActionToolbar = "ActionBar",
			ActionGamepad = "ButtonX",
			OnActionEffect = close_effect,
			replace_matching_id =  true,
		}, self)
		XAction:new({
			ActionName = T(4254, "BACK"),
			ActionId = "back",
			ActionToolbar = "ActionBar",
			ActionShortcut = "Escape",
			ActionGamepad = "ButtonB",
			OnActionEffect = "mode",
			OnActionParam = "categories",
			replace_matching_id =  true,
		}, self)	else
		XAction:new({
			ActionName = close_effect == "mode" and T(4254, "BACK") or T(4523, "CLOSE"),
			ActionId = "close",
			ActionToolbar = "ActionBar",
			ActionShortcut = "Escape",
			ActionGamepad = "ButtonB",
			OnActionEffect = close_effect,			
			replace_matching_id =  true,
		}, self)
	end
	XAction:new({
		ActionId = "actionScrollAreaDown",
		ActionGamepad = "RightThumbDown",
		OnAction = function(self, host, source)
			if host.idDescrTextArea:GetVisible() then
				return host.idDescrTextArea:OnMouseWheelBack()
			end
		end,
		replace_matching_id =  true,
	}, self)
	XAction:new({
		ActionId = "actionScrollAreaUp",
		ActionGamepad = "RightThumbUp",
		OnAction = function(self, host, source)
			if host.idDescrTextArea:GetVisible() then
				return host.idDescrTextArea:OnMouseWheelForward()
			end
		end,
		replace_matching_id =  true,
	}, self)
	self:UpdateActionViews(self.idActionBar)
end

function Encyclopedia:SetDescription(article)
	self.idDescrTextArea:ScrollTo(0, 0)
	self.idArticleTitle:SetText(article.title_text)
	local has_image
	--images are overriden by videos and videos are looked up in the corresponding hint preset (if any)
	local hint_preset = OnScreenHintPresets[article.id]
	local video = hint_preset and hint_preset:GetVideoDef()
	video = video ~= "" and video
	if video then
		if video ~= self.idVideo:GetVideoDefId() or self.idVideo.state ~= "playing" then
			self.idVideo:ClearVideo()
			self.idVideo:SetVideoDefId(video)
			self.idVideo:Play()
		end
	else
		self.idVideo:Stop()
		has_image = article.image and article.image ~= ""
		if has_image then
			self.idImage:SetImage(article.image)
		end
	end
	self.idVideo:SetVisible(video)
	self.idImage:SetVisible(not video and has_image)
	self.idImageBackground:SetVisible(video or has_image)
	self.idDescription:SetText(UseGamepadUI() and article.text_gamepad or article.text)
	self.idDescrWindow:SetVisible(true)
end

function Encyclopedia:GetListItems()
	local items = {}
	local param = self.mode_param
	local cat_id = param and param.category_id
	if cat_id then
		if cat_id == "Buildings" then
			param.title_text_upper = T(1152, "BUILDINGS")
			local buildings = table.values(BuildingTemplates or empty_table)
			TSort(buildings, "display_name")
			for _, template in ipairs(buildings) do
				if template.encyclopedia_id == template.class then
					local construction_cost = GetConstructionDescription(template, nil, true)
					local class = g_Classes[template.object_class]
					local description = class and class.GetIPDescription(template) or T{template.description, template}
					if construction_cost~="" then
						description = description..Untranslated("\n\n")..construction_cost
					end
					local text = template.encyclopedia_text
					if text ~= "" then
						description = description .. Untranslated("\n\n") .. text
					end
					local image = template.encyclopedia_image ~= "" and template.encyclopedia_image or "UI/Common/Placeholder.tga"
					items[#items + 1] = {
						id = template.class,
						title_text = template.display_name,
						text = description,
						image = image,
						category_id = cat_id,
					}
				end	
			end
		elseif cat_id == "Hints" then
			param.title_text_upper = T(5402, "HINTS")
			local tutorial = g_Tutorial and g_Tutorial.Map or "none"
			local check_if_passed = (tutorial ~= "none")
			ForEachPreset(OnScreenHint, function(v)
				if v.platform and not Platform[v.platform] then return end
				if v.tutorial == tutorial then
					if not check_if_passed or g_ActiveHints[v.id] then
						local body_text = v.text
						body_text = T{body_text, g_Classes[v.id]}
						local text = (v.voiced_text ~= "") and (v.voiced_text.."\n\n"..body_text) or body_text
						local body_text_gamepad = v.gamepad_text ~= "" and v.gamepad_text or v.text
						body_text_gamepad = T{body_text_gamepad, g_Classes[v.id]}
						local text_gamepad = (v.voiced_text ~= "") and (v.voiced_text.."\n\n"..body_text_gamepad) or body_text_gamepad
						items[#items + 1] = {
							id = v.id,
							title_text = v.title,
							text = text,
							text_gamepad = text_gamepad,
							image = v.encyclopedia_image ~= "" and v.encyclopedia_image or "UI/Encyclopedia/Hints.tga",
							category_id = cat_id,
						}
					end
				end
			end)
		else
			ForEachPreset(EncyclopediaArticle, function(article, list)
				if article.group == cat_id then
					if article.title_id and article.title_id ~= "" then
						items[#items + 1] = {
							id = article.title_id,
							title_text = article.title_text,
							text = article.text,
							image = article.image,
							category_id = cat_id,
						}
					else
						param.title_text_upper = article.title_text_upper
					end
				end
			end)
		end
	else
		--categories
		ForEachPreset(EncyclopediaArticle, function(article, list)
			if article.title_id == "" or not article.title_id then
				items[#items + 1] = {
					id = article.group,
					category_id = article.group,
					title_id = article.title_id or "",
					title_text = article.title_text,
					title_text_upper = article.title_text_upper,
					text = article.text,
					image = article.image,
				}
			end
		end)
	end
	return items
end