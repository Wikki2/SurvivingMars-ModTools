DefineClass.XFoldedListCategory = {
	__parents = { "XWindow","XListItem" },

	fold = true,
	IdNode = true,
	LayoutMethod = "VList",
	HandleMouse = true,
	ChildrenHandleMouse = true,
	SelectionBackground = 0,
	BorderWidth = 0,
	CategoryTemplate = "XFoldedListCategoryItem",
	ItemTemplate = "XFoldedListItem",
	ItemsLayoutVSpacing = 0,
	ItemsRespawnOnContext = true,
	parent_list = false,
}	

function XFoldedListCategory:Init(parent, context)
	local category = XTemplateSpawn(self.CategoryTemplate, self, context)
	category:SetId("idCategory")
	
	XContentList:new({
		Id = "idCategoryList",
		LayoutVSpacing = self.ItemsLayoutVSpacing,
		RespawnOnContext = self.ItemsRespawnOnContext,
		GamepadInitialSelection = false,
		FoldWhenHidden = true,
		KeepSelectionOnRespawn = true,
		WorkUnfocused = true,
		Background = 0,
		FocusedBackground = 0,
		BorderColor = 0,
		BorderWidth = 0,
		VScroll = "idScroll",
		SelectionBackground = 0,
		ShowPartialItems = false,

	 SetInitialSelection = function(this,selection, force_ui_style)
			if selection and selection> #this then
				selection = #this
			end
			if selection and selection>=0 and #this<=0 then
				local list = this:GetParentList()
				list:SetFocus(true)	
				list:SetInitialSelection(list.focused_item, force_ui_style)
			else
				XContentList.SetInitialSelection(this,selection, force_ui_style)
			end	
		end, 
		SpawnChildWindows = function(parent, context)
			local propobj = ResolvePropObj(context)
			local array = self.parent_list:GetListItems(context.category_item, context)
			parent:ResolveId("idCategory"):SetEnabled(next(array))
			if not next(array) then				
				return
			end
			for i, item in ipairs(array) do
				local context = SubContext(context, {item = item})
				--local child = NewXVirtualContent(parent, context, self.ItemTemplate, g_Classes[self.ItemTemplate].MinWidth, g_Classes[self.ItemTemplate].MinHeight)
				local child = XTemplateSpawn(self.ItemTemplate, parent, context)
			end
		end,
		RespawnContent =  function(this)
			local last_folded = self.fold
			local last_selection
			if this.KeepSelectionOnRespawn and next(this.selection) then
				last_selection = this.selection[1]
			end
			XContentTemplate.RespawnContent(this)
			this:GenerateItemHashTable()
			self:SetFold(#this>0 and last_folded)
			this:DeleteThread("SetInitialSelection")
			this:CreateThread("SetInitialSelection", this.SetInitialSelection, this, last_selection)
		end,
		GetScrollTarget =  function(this)
			return this:GetParentList()
		end,
		GetParentList = function(this)
			local node = this:ResolveId("node")
			return node.parent_list.idList
		end,
		OnShortcut = function (this, shortcut,source,...)
			if shortcut == "Up" then
				if this.focused_item == this:GetFirstValidItemIdx() then
					this[this.focused_item]:SetSelected(false)
					local list = this:GetParentList()
					list:SetFocus(true)
					list:SetSelection(list.focused_item)
					list:GetScrollTarget():ScrollIntoView(list[list.focused_item].idCategory, nil, "force")
					return "break"
				end
			elseif shortcut == "Down" then
				if this.focused_item == this:GetLastValidItemIdx() then
					this[this.focused_item]:SetSelected(false)
					local list = this:GetParentList()
					list:SetFocus(true)
					list:OnShortcut(shortcut,source,...)
					return "break"
				end
			end	
			local item = this[this.focused_item]
			if item then
				local res = item:OnShortcut(shortcut,source,...)
				if res=="break" then
					return "break"
				end	
			end	
			return XContentList.OnShortcut(this, shortcut,source,...)
		end,		
	}, self, context)
	self:SetFold(self.fold, true)
	local array = self.parent_list:GetListItems(context.category_item, context)
	if not next(array) then
		self:ResolveId("idCategory"):SetEnabled(false)
		return
	end	
end

LinkPropertyToChild(XFoldedListCategory, "ItemsLayoutVSpacing", "idCategoryList", "LayoutVSpacing")
LinkPropertyToChild(XFoldedListCategory, "ItemsRespawnOnContext", "idCategoryList", "RespawnOnContext")

function XFoldedListCategory:OnMouseButtonDown(pos, button)
	if button=="L" then
		self:SetFold(not self.fold)
		return "break"
	end
end

function XFoldedListCategory:SetSelected(selected)
	XListItem.SetSelected(self, selected)	
	self.idCategory:SetSelected(selected)	
end

function XFoldedListCategory:OnShortcut(shortcut,source,...)
	if shortcut=="ButtonA"then
		return self:OnMouseButtonDown(nil, "L")
	end
	if self.idCategory:OnShortcut(shortcut,source,...)=="break" then
		return "break"
	end
	return self.idCategoryList:OnShortcut(shortcut,source,...)
end

function XFoldedListCategory:SetFold(fold, instant)
	if not fold and not self.idCategory.enabled then return end
	self.idCategoryList:SetVisible(not fold, instant)
	--self.idCategoryList:RecalcVisibility()
	self.fold =  fold
	self:OnSetFold(fold)
	ObjModified(self.parent_list)
end

function XFoldedListCategory:OnSetFold(fold)
end

----------------------------------- Items ----------------------------------
DefineClass.XFoldedListItemButton = {
	__parents = {"XListItem", "XTextButton" },

	HandleMouse = true,
	Translate = true,
	FocusedBackground = 0,
	RolloverBackground = 0, 
	PressedBackground  = 0,
	SelectionBackground = 0,
	FocusedBorderColor = 0,
	BorderWidth = 0,
}

function XFoldedListItemButton:CalcBorderColor()
	return XTextButton.CalcBorderColor(self)
end

function XFoldedListItemButton:CalcBackground()
	if not self.enabled then return self.DisabledBackground end
	if self.state == "pressed-in" or self.state == "pressed-out" then
		return self.PressedBackground
	end
	if self.state == "mouse-in" then
		return self.RolloverBackground
	end
	if self.selected then
		return self.SelectionBackground
	end
	if not self.enabled then return self.DisabledBackground end
	local FocusedBackground, Background = self.FocusedBackground, self.Background
	if FocusedBackground == Background then return Background end
	return self:IsFocused() and FocusedBackground or Background
end

DefineClass.XFoldedListCategoryItem = {
	__parents = {"XFoldedListItemButton" },
}

function XFoldedListCategoryItem:OnMouseButtonDown(pos, button)
	if button=="L" then
		local node = self:ResolveId("node")
		node:OnMouseButtonDown(pos, button)
		return "break"
	end
end

DefineClass.XFoldedListItem = {
	__parents = { "XFoldedListItemButton" },
}
function XFoldedListItem:OnShortcut(button)
	if button=="ButtonA" then
		local node = self:ResolveId("node")
		node.parent:OnShortcut(button)
		return "break"
	end
end
--------------------------------FoldedList--------------------
DefineClass.XFoldedList = {
	__parents = { "XWindow" },
	properties = {
		{ category = "General", id = "CategoryTemplate", editor = "choice", default = "XFoldedListCategoryItem", items = function() return XTemplateCombo("XTextButton") end, },
		{ category = "General", id = "ItemTemplate", editor = "choice", default = "XFoldedListItem", items = function() return XTemplateCombo("XTextButton") end, },
		{ category = "Children", id = "CategoryLayoutVSpacing", name = "Category Vertical spacing", editor = "number", default = 0, invalidate = "layout", },
		{ category = "Children", id = "ItemsLayoutVSpacing",    name = "Items Vertical spacing", editor = "number", default = 0, invalidate = "layout", },
		{ category = "Children", id = "ItemsRespawnOnContext",  name = "Items list respawm on context", editor = "bool", default = true, invalidate = "layout", },
		{ category = "Children", id = "CategoryRespawnOnContext",  name = "Category list respawm on context", editor = "bool", default = true, invalidate = "layout", },
		{ category = "Interaction", id = "GetCategoryItems", editor = "func", params = "self, context", default = function(self, context) return context.category_items or {} end, },
		{ category = "Interaction", id = "GetListItems", editor = "func", params = "self, category_item, context", default = function(self, category_item, context) return context.items and context.items[category_item] or {} end, },
	},
	Id = "idFoldedList",
	IdNode = true,
	ChildrenHandleMouse = true,
}

function XFoldedList:Init(parent, context)
	ScrollbarNew:new({
		Id = "idScroll",
		Target = "idList",
		Dock = "right",
	}, self, context)
	
	XContentList:new({
		Id = "idList",
		LayoutVSpacing = self.CategoryLayoutHSpacing,
		GamepadInitialSelection = false,
		Background = 0,
		FocusedBackground = 0,
		BorderColor = 0,
		BorderWidth = 0,
		VScroll = "idScroll",
		KeepSelectionOnRespawn = true,
		WorkUnfocused = true,
		MouseScroll = true,
		SelectionBackground = 0,
		RespawnOnContext = self.CategoryRespawnOnContext,
		
		--ShowPartialItems = false,		
		SpawnChildWindows = function(parent, context)
			local array = self:GetCategoryItems(context)
			for i, item in ipairs(array) do
				local context = SubContext(context, {category_item = item})
				local child = XFoldedListCategory:new({
						CategoryTemplate = self.CategoryTemplate, 
						ItemTemplate = self.ItemTemplate,
						ItemsLayoutVSpacing = self.ItemsLayoutVSpacing,
						ItemsRespawnOnContext = self.ItemsRespawnOnContext,
						parent_list = self,
						}, parent, context)
			end
		end,
		OnShortcut = function (this, shortcut,source,...)
			if shortcut=="ButtonA" or shortcut=="+ButtonA" or shortcut == "Space" then			
				local focused = this[this.focused_item]
				return focused:OnMouseButtonDown(nil, "L")
			end
			if shortcut == "DPadUp" or shortcut == "LeftThumbUp" then
				local idx = this:NextSelectableItem(this.focused_item, -1, -1)
				local new
				if idx then
					this:SetSelection(idx)
					new = this[idx]
				end	
				if new and not new.fold then
					local list = new.idCategoryList
					if not list:SelectLastValidItem() then
						list:SetSelection(#list) 
					end
					list:SetFocus(true)
					list:SetSelection(list.focused_item)
					list:GetScrollTarget():ScrollIntoView(list[list.focused_item], nil, "force")
					return "break"
				end
				return "break"
			elseif shortcut == "DPadDown" or shortcut == "LeftThumbDown" then
				local cur = this[this.focused_item]
				if cur and not cur.fold then
					local list = cur.idCategoryList
					if #list<=0 then
						cur:SetFold(true)
					else
						local list = cur.idCategoryList
						if not list:SelectFirstValidItem() then
							list:SetSelection(1) 
						end
						list:SetFocus(true)
						list:SetSelection(list.focused_item)
						return "break"
					end
				end
			end				
			if XContentList.OnShortcut(this, shortcut,source,...)=="break" then
				return "break"
			end	
			local focused_item = this[this.focused_item]
			return focused_item and focused_item:OnShortcut(shortcut,source,...)
		end,
		RespawnOnContext = false,
	}, self, context)
end
