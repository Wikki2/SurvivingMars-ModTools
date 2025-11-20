local function XPopupListWithSearch(anchor, create_children_func)
	local popup = XPopup:new({}, terminal.desktop)
	popup.OnKillFocus = function(self)
		if self.window_state == "open" then
			popup:Close()
		end
	end
	popup.OnShortcut = function(self, shortcut)
		if shortcut == "Escape" then
			popup:Close()
			return "break"
		elseif shortcut == "Down" then
			popup.idPopupList:SetFocus()
		end
	end
	local list = XPopupList:new({
		Id = "idPopupList",
		AutoFocus = false,
		Dock = "bottom",
		MaxItems = 10,
		BorderWidth = 0,
		min_width = false,
		OnShortcut = function(list, shortcut, source, ...) -- let the popup handle escapes
			if shortcut == "Escape" then
				return
			end
			return XPopupList.OnShortcut(list, shortcut, source, ...)
		end,
		Measure = function(self, max_width, max_height) -- do not fold the search popup after items have been filtered
			local _, height
			if not self.min_width then
				self.min_width, height = XPopupList.Measure(self, max_width, max_height)
			else
				_, height =  XPopupList.Measure(self, max_width, max_height)
			end
			return self.min_width, height
		end,
		OnKillFocus = function(self, new_focus) end,
	}, popup)
	
	local edit = XEdit:new({
		Dock = "top",
		Id = "idSearch",
		Margins = box(2, 2, 2, 2),
		OnTextChanged = function(edit) 
			create_children_func(popup, list.idContainer, edit:GetText())
		end,
		OnShortcut = function(list, shortcut, source, ...)
			if shortcut == "Escape" then
				return
			end
			return XEdit.OnShortcut(list, shortcut, source, ...)
		end,
	}, popup)
	
	popup:SetAnchor(anchor.box)
	popup:SetAnchorType("drop-right")
	popup:SetScaleModifier(anchor.scale)
	popup:SetOutsideScale(point(1000, 1000))
	popup:Open()
	
	create_children_func(popup, list.idContainer, "")
	if #list.idContainer > 5 then
		edit:SetFocus()
	else
		edit:delete()
		popup:SetFocus()
	end
end

function GedOpenCreateItemPopup(panel, title, items, button, create_callback)
	if items and #items == 1 then
		create_callback(items[1].value)
		return
	end
	
	local defined = 0
	for i = 1, #items do
		local cat = items[i].category
		if cat and cat ~= "" and cat ~= "General" then
			defined = defined + 1
		end
	end
	if defined >= 3 then
		local value = WaitItemChoice(title, items)
		if value then
			create_callback(value)
		end
	else
		XPopupListWithSearch(button, function(popup, container, search_text)
			container:DeleteChildren()
			local to_find = string.lower(search_text)
			for i, item in ipairs(items) do
				if string.lower(item.text):find(to_find, 1, true) then
					local button = XTemplateSpawn("XComboListItem", container, false)
					button:SetFocusOrder(point(1, i))
					button:SetFontProps(XCombo)
					button:SetText(item.text)
					button:SetMinHeight(button:GetFontHeight())
					button.OnPress = function(button)
						button:SetFocus()
						create_callback(item.value)
						button:SetFocus(false)
						if popup.window_state ~= "destroying" then
							popup:Close()
						end
					end
				end
			end
			if #container == 0 then
				XText:new({}, container):SetText("No items to choose from.")
			end
			panel.app:UpdateChildrenDarkMode(popup)
		end)
	end
end