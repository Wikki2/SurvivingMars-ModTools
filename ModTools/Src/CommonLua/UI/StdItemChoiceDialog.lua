local function CreateTagButton(tag, parent)
	local button = XToggleButton:new({
		Image = "CommonAssets/UI/round-frame-50.tga",
		ImageScale = point(300, 300),
		FrameBox = box(24, 24, 24, 24),
		Toggled = parent.filter_tags[tag.text] or false,
		ToggledBackground = RGB(204, 232, 255),
		RolloverBackground = RGBA(0, 0, 0, 0),
		RolloverAnchor = "live-mouse",
		RolloverTemplate = "GedPropRollover",
		Padding = box(1, 1, 1, 1),
		Margins = box(1, 1, 1, 1),
		CalcBackground = function(button)
			if tag.color then
				local HSBMax = 1020
				button:SetImage(button.Toggled and "CommonAssets/UI/round-frame-50.tga" or "CommonAssets/UI/empty-round-frame-50.tga")
				local luminosity = HSBMax / 2 + (GetDarkModeSetting() and 0 or 325)
				if button.state == "mouse-in" or button:IsFocused() then
					luminosity = Min(HSBMax, luminosity + 125)
				end
				return SetLuminosity(tag.color, luminosity)
			end
			return XToggleButton.CalcBackground(button)
		end,
		OnPress = function(button)
			parent.filter_tags[tag.text] = not button.Toggled or nil
			button:SetText(tag.text)
			parent:UpdateVisibility()
			XToggleButton.OnPress(button)
		end,
		AltPress = true,
		OnAltPress = function(button)
			if parent.filter_tags[tag.text] ~= false then
				parent.filter_tags[tag.text] = false
				button:SetText("<strike>" .. tag.text .. "</strike>")
			else
				parent.filter_tags[tag.text] = nil
				button:SetText(tag.text)
			end
			button:SetToggled(false)
			parent:UpdateVisibility()
			XToggleButton.OnAltPress(button)
		end,
	}, parent.idTagButtonContainer)
	button:SetUseXTextControl(true)
	button:SetText(tag.text)
	if tag.icon and tag.icon ~= "" then
		button.idIcon:SetMaxHeight(button.idLabel.font_height + 8)
		button.idIcon:SetPadding(box(3, 0, 0, 0))
		button:SetIcon(tag.icon)
	end
	if parent.filter_tags[tag.text] == false then
		button:SetText("<strike>" .. tag.text .. "</strike>")
	end
	return button
end

DefineClass.StdItemChoiceDialog = {
	__parents = { "StdItemChoiceDialogBase" },
	
	items = false,
	item_to_button = false,
	current_highlight = false,
	filter_tags = false,
	preset_class = false,
}

function FillUsageSegments(list, segments)
	local sum = 0
	local sorted = {}
	for _, item in ipairs(list) do
		if item.use_count then
			sum = sum + item.use_count
			table.insert(sorted, item)
		end
	end
	
	table.sortby_field(sorted, "use_count")
	
	local tally, target, segment = 0, 0, 0
	for _, item in ipairs(sorted) do
		tally = tally + item.use_count
		if tally > target then
			segment = segment + 1
			target = MulDivTrunc(sum, segment, segments)
		end
		item.usage_segment = segment
	end
	return sum
end

-- function for searching and matching current items
function StdItemChoiceDialog:SearchItem()
	local to_find = self.idSearch:GetText():lower()
	local matched_item
	local fuzzy_matched_item
	local focus_order
	local fuzzy_focus_order
	for _, item in ipairs(self.items) do
		if to_find == "" then
			return false
		elseif item.text:lower():find(to_find, 1, true) then
			local new_focus_order = self.item_to_button[item].FocusOrder:y()
			if not focus_order or new_focus_order < focus_order then
				matched_item = item
				focus_order = new_focus_order
			end
		elseif string.fuzzy_match(to_find, item.text) then
			local new_focus_order = self.item_to_button[item].FocusOrder:y()
			if not fuzzy_focus_order or new_focus_order < fuzzy_focus_order then
				fuzzy_matched_item = item
				fuzzy_focus_order = new_focus_order
			end
		end
	end
	if matched_item then
		return matched_item
	end
	if fuzzy_matched_item then
		return fuzzy_matched_item
	end
end

-- function for adding shortcuts for the popup window and search bar
function StdItemChoiceDialog:Init()
	self.item_to_button = {}
	
	-- function for leaving popup window with Escape
	self.OnShortcut = function(shortcut)
		if shortcut == "Escape" then
			self:Close()
			return "break"
		end
	end
	
	local edit = self.idSearch
	local container = self.idRightList
	
	-- function for highlighting matching buttons with text in the search bar
	edit.OnTextChanged = function(edit) 
		self:SetItems(self.items, self.category_settings)
		local item = self:SearchItem()
		if item then
			self.current_highlight = self.item_to_button[item]
			self:Invalidate()
		else
			self.current_highlight = false
			self:Invalidate()
		end
	end
	
	-- function for adding shortcuts to the search bar
	edit.OnShortcut = function(edit, shortcut, source, ...)
		
		--function to move currently selected button
		if shortcut == "Up" then
			if self.current_highlight then
				local new_highlight = self:GetRelativeFocus(self.current_highlight.FocusOrder, "up")
				if new_highlight then
					self.current_highlight = new_highlight
					new_highlight.parent:ScrollIntoView(new_highlight)
					self:Invalidate()
				end
			end
			return "break"
		elseif shortcut == "Down" then
			if self.current_highlight then
				local new_highlight = self:GetRelativeFocus(self.current_highlight.FocusOrder, "down")
				if new_highlight then
					self.current_highlight = new_highlight
					new_highlight.parent:ScrollIntoView(new_highlight)
					self:Invalidate()
				end
			end
			return "break"
		end
		
		if shortcut == "Escape" then
			self:Close()
			return "break"
		elseif shortcut == "Enter" then -- enter selects the currently highlighted item
			self:Close(self.current_highlight and self.current_highlight.item.value)
			return "break"
		end
		return XEdit.OnShortcut(edit, shortcut, source, ...)
	end
end

-- function for setting a title
function StdItemChoiceDialog:SetTitle(title)
	self.idTitle:SetText(title)
end

-- table for signs how used a button is
local suffixes = {
		"",
		"<right>•",
		"<right>••",
		"<right>•••",
	}

-- function for making and adding a button to a list
function StdItemChoiceDialog:AddButton(idx, item, sublist)
	local least_dim = GetDarkModeSetting() and 255 or 32
	local most_dim = GetDarkModeSetting() and 128 or 140
	local modifiable_zone = most_dim - least_dim

	local to_find = self.idSearch:GetText():lower()
	local button = XTextButton:new({ UseXTextControl = true }, sublist)
	button:SetFocusOrder(point(1, idx))
	button:SetLayoutMethod("Box")
	button.idLabel:SetHAlign("stretch")
	button:SetBorderWidth(1)
	if to_find == "" then
		if item.use_count then
			local gamma = most_dim - MulDivRound(modifiable_zone, item.usage_segment, 3)
			button:SetText(string.format("<color %d %d %d>%s%s", gamma, gamma, gamma, item.text, suffixes[item.usage_segment + 1]))
		else 
			button:SetText(item.text)
		end
		button:SetEnabled(true)
	else
		local match, fuzzy_score, match_indices = string.fuzzy_match(to_find, item.text)
		local item_text = HighlightFuzzyMatches(item.text, match_indices, "<color 32 196 32>", "</color>")
		
		local exact_match = item.text:lower():find(to_find, 1, true)
		local prefix = exact_match and "<style GedHighlight>" or ""
		
		if item.use_count then
			button:SetText(prefix .. item_text .. suffixes[(item.usage_segment or 0) + 1])
		else
			button:SetText(prefix .. item_text)
		end
		
		button:SetEnabled(match)
	end
	button.OnPress = function(button)
		self:Close(item.value)
	end
	button.GetFocusOrder = function(button)
		return button.enabled and button.FocusOrder
	end
	button.CalcBackground = function(button)
		if button == self.current_highlight then
			return GetDarkModeSetting() and RGB(70, 70, 70) or RGB(204, 232, 255)
		end
		if button.state ~= "mouse-out" then
			return GetDarkModeSetting() and RGB(64, 64, 64) or RGB(204, 232, 255)
		end
		return GetDarkModeSetting() and RGB(52, 52, 52) or RGB(242, 242, 242)
	end
	
	button.CalcBorderColor = function(button)
		if button == self.current_highlight then
			return GetDarkModeSetting() and RGB(100, 100, 100) or RGB(0, 0, 0)
		end
		return 0
	end
	
	if item.documentation or item.use_count then
		local texts = {}
		table.insert(texts, item.documentation or string.format("<style GedTitle><center>%s</style>", item.value))
		table.insert(texts, item.use_count and string.format("<style GedSmall>Used %d times.", item.use_count))
		button:SetRolloverText(table.concat(texts, "\n\n"))
		button:SetRolloverTemplate("GedToolbarRollover")
		button:SetRolloverAnchor("bottom")
	end
	self.item_to_button[item] = button
	button.item = item
	button.FoldWhenHidden = true
	return button
end

-- function for making making a panel of categorized lists full of buttons
function StdItemChoiceDialog:SetItems(items, category_settings, tag_data)
	local container = self.idRightList
	local uses_total = FillUsageSegments(items, 3)
	local tag_storage = LocalStorage.ItemChoiceDialog
	tag_storage = tag_storage and tag_storage[self.preset_class]
	if tag_data and not self.filter_tags then
		self.filter_tags = {}
		for _, tag in ipairs(tag_data) do
			self.filter_tags[tag.text] = tag_storage and tag_storage[tag.text]
			CreateTagButton(tag, self)
		end
	end
	
	-- Makes a list of categories
	local categories_list = {}
	for i, item in ipairs(items) do
		local category = item.category ~= "" and item.category or "General"
		local list = categories_list[category] or {}
		list[#list + 1] = item
		categories_list[category] = list
	end
	
	-- Sorts all categories and elements in them
	local categories_list_indexed = {}
	for name, list in sorted_pairs(categories_list) do
		table.sortby_field(list, "text")
		categories_list_indexed[#categories_list_indexed + 1] = { category = name, elements = list }
	end
	local button_idx = 1
	for idx, info in ipairs(categories_list_indexed) do
		local win
		for _, pane in ipairs(container) do
			local title = pane:ResolveId("idCategoryTitle")
			if title and title:GetText() == info.category then
				win = pane
				break
			end
		end
		if not win then
			win = XTemplateSpawn("StdItemChoiceDialogCategory", container)
			win:ResolveId("idCategoryTitle"):SetText(info.category)
			if category_settings then
				local settings = category_settings[info.category]
				if settings then
					win:ResolveId("idCategoryIcon"):SetImage(settings.Icon)
					win:SetZOrder(settings.SortKey)
				else
					win:SetZOrder(0)
				end
			end
		end
		
		local sublist = win:ResolveId("idCategoryElements")
		sublist:DeleteChildren()
		for i, item in ipairs(info.elements) do
			self:AddButton(button_idx, item, sublist)
			button_idx = button_idx + 1
		end
	end
	
	self.items = items
	self.category_settings = category_settings
	Msg("XWindowRecreated", container)
	
	local to_find = self.idSearch:GetText():lower()
	if to_find == "" then
		self.current_highlight = false
		self:Invalidate()
	end
	
	if next(self.filter_tags) then
		self:UpdateVisibility()
	end
end

function StdItemChoiceDialog:UpdateVisibility()
	self:HideUntaggedButtons()
	self:HideEmptyCategories()
	self:Invalidate()
end

function StdItemChoiceDialog:HideUntaggedButtons()
	if next(self.filter_tags) then
		for _, item in ipairs(self.items) do
			self.item_to_button[item]:SetVisible(MatchThreeStateSet(item.tags, self.filter_tags))
		end
	else
		for _, item in ipairs(self.items) do
			self.item_to_button[item]:SetVisible(true)
		end
	end
end

function StdItemChoiceDialog:HideEmptyCategories()
	local container = self.idRightList
	if next(self.filter_tags) then
		for _, category_container in ipairs(container) do
			if IsKindOf(category_container, "StdItemChoiceDialogCategory") then
				local visibility = false
				for _, button in ipairs(category_container.idCategoryElements) do
					if button:GetVisible() then
						visibility = true
						break
					end
				end
				category_container:SetVisible(visibility)
			end
		end
	else
		for _, category_container in ipairs(container) do
			if IsKindOf(category_container, "StdItemChoiceDialogCategory") then
				category_container:SetVisible(true)
			end
		end
	end
end

function StdItemChoiceDialog:Open()
	self:SetModal(true)
	StdItemChoiceDialogBase.Open(self)
	self.idSearch:SetFocus(true)
end

function StdItemChoiceDialog:OnDelete()
	LocalStorage.ItemChoiceDialog = LocalStorage.ItemChoiceDialog or {}
	LocalStorage.ItemChoiceDialog[self.preset_class] = self.filter_tags
	SaveLocalStorageDelayed()
	StdItemChoiceDialogBase.OnDelete(self)
end

-- function to set up completely the popup window of type StdItemChoiceDialogCategory
function WaitItemChoice(title, items, category_settings, tag_data, preset_class)
	local dlg = OpenDialog("StdItemChoiceDialog", GetDevUIViewport())
	dlg:SetTitle(title)
	dlg.preset_class = preset_class
	dlg:SetItems(items, category_settings, tag_data)
	if not items[1].use_count then
		dlg:ResolveId("idBottomText"):SetText("")
	end
	return dlg:Wait()
end

function WaitPresetChoice(title, preset_class)
	local items = {}
	local class = g_Classes[preset_class]
	local tag_data = IsKindOf(class, "PresetWithTags") and class:GetTagItems()
	ForEachPreset(preset_class, function(preset)
		local new_item = {
			text = preset.id,
			value = preset.id,
			category = preset.group,
			tags = preset.tags,
		}
		table.insert(items, new_item)
	end)
	return WaitItemChoice(title, items, Presets.ChoiceCategory[preset_class], tag_data, preset_class)
end