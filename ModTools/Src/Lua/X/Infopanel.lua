--[[@@@
@class InfopanelObj
class overview...
--]]

DefineClass.InfopanelObj = {
	__parents = { "PropertyObject", "InitDone" },
	ip_template = false,
}

function InfopanelObj:Done()
	SelectionRemove(self)
end

function InfopanelObj:GetInfopanelTemplate()
	return self.ip_template
end

function InfopanelObj:GetUIWarning()
end

function InfopanelObj:CreateCheatActions(win)
	local t = self
	local cheats
	local seen = {}
	while type(t) == "table" do
		for name, value in pairs(t) do
			if type(name) == "string" and not seen[name] and type(value) == "function" and name:starts_with("Cheat") then
				cheats = cheats or {}
				cheats[#cheats + 1] = name:sub(6, -1)
				seen[name] = true
			end
		end
		t = getmetatable(t)
		t = t and t.__index
	end
	if not cheats then return IsKindOf(self, "Modifiable") end
	table.sort(cheats)
	win = GetActionsHost(win)
	for _, name in ipairs(cheats) do
		XAction:new({
			ActionId = name,
			ActionToolbar = "cheats",
			OnAction = function(action, host)
				self["Cheat" .. name](self)
			end
		}, win)
	end
	return true
end

function InfopanelObj:GetCheatsRollover()
	if not IsKindOf(self, "Modifiable") then
		return ""
	end
	local descr = {}
	for name, mods in pairs(self.modifications) do
		descr[#descr + 1] = string.format("<left>%s<right>%d, %d%%", name, mods.amount, mods.percent - 100)
		for i=1,#mods do
			local mod = mods[i]
			descr[#descr + 1] = string.format("<left>    %d. %s<right>%d, %d%%", i, mod.id, mod.amount, mod.percent)
		end
	end
	return Untranslated(table.concat(descr, '\n'))
end

function InfopanelObj:CheatShowSpots()
	ToggleSpotVisibility({self})
end

----- InfopanelDlg

DefineClass.InfopanelDlg = {
	__parents = { "XDrawCacheDialog" },
	RolloverTemplate = "InfopanelRollover",
	RolloverTitle = T(7331, "Info Panel"),
	MarginPolicy = "AddSafeArea",
}

if FirstLoad then
	InfopanelSlideIn = true
	InfopanelFocused = false
end

local box1000offset = Offset(box1000, 400, 0)
function InfopanelDlg:Open(...)
	if InfopanelFocused then
		self:SetFocus()
	--	self:ShowIPRollover()
	end
	InfopanelFocused = false
	if InfopanelSlideIn then
		self:AddInterpolation{
			type = const.intRect,
			duration = 100,
			originalRect = box1000,
			targetRect = box1000offset,
			flags = const.intfInverse,
			autoremove = true,
		}
	end
	InfopanelSlideIn = true
	self:CreateThread("update", function(self)
		while true do
			RebuildInfopanel(ResolvePropObj(self.context), 999)
			Sleep(1000)
		end
	end, self)
	ObjModified("hint panel")
	return XDialog.Open(self, ...)
end

function InfopanelDlg:ResolveRelativeFocusOrder()
	local order = XDrawCacheDialog.ResolveRelativeFocusOrder(self)
	local warning = self.idWarningSection
	if warning then
		warning:SetFocusOrder(point(1, 0))
	end	
	self.idInfopanelIcon:SetFocusOrder(point(1, 1))
	for i, btn in ipairs(self.idMainButtons) do
		btn:SetFocusOrder(point(i,2))
	end	
	return order
end

function InfopanelDlg:GetRelativeFocus(order, relation)
	if relation == "up" or relation == "down" and order:x()>1 then		
		return XDrawCacheDialog.GetRelativeFocus(self, point(1,order:y()), relation)
	end
	return XDrawCacheDialog.GetRelativeFocus(self, order, relation)
end

function InfopanelDlg:ShowIPRollover()
	local items = {
		T(7557, "<DPad>    Navigates the Info Panel sections"),
	}
	if self.context:GetPropertyMetadata("UIWorkRadius") or self.context:GetPropertyMetadata("UIRange") then
		items[#items + 1] = T(878121461044, "<LB> / <RB>    Decrease / increase service radius")
	end
	if self.context:IsKindOf("CycleMember") then
		items[#items + 1] = T(289747653735, "<LB> / <RB>    Previous / next colonist")
	end
	local intro = T(7558, "<newline><center>Selection specific shortcuts")
	for _, action in ipairs(XShortcutsTarget.actions) do
		if action.ActionToolbar == "SelectedObj" 
			and action.ActionGamepad ~= "" 
			and action:ActionState(XShortcutsTarget) ~= "disabled"
		then
			items[#items + 1] = intro
			intro = nil
			items[#items + 1] = T{906559469009, "<ShortcutName(ActionId)>    <name>", action}
		end
	end
	local rollover_win = XCreateRolloverWindow(self, true, true, { RolloverText = table.concat(items, "<newline><left>") })
	local margins = rollover_win:GetMargins()
	rollover_win:SetMargins(box(margins:minx(), 0, margins:maxx(), margins:maxy()))
end

function InfopanelDlg:OnKillFocus()
	--UnlockHRXboxLeftThumb(self.class)
	ShowGamepadCursor("infopanel")
	if self == RolloverControl then
		XDestroyRolloverWindow()
	end
	self.desktop:RemoveKeyboardFocus(self, true)
	XDialog.OnKillFocus(self)
	ObjModified("hint panel")
end

function InfopanelDlg:OnMouseButtonUp(pt, button)
	if button ~= "L" then return end
	local mode_dlg = GetInGameInterfaceModeDlg()
	if not IsKindOf(mode_dlg, "SelectionModeDialog") then return end
	mode_dlg:CancelMultiselection()
end

function InfopanelDlg:OnMouseEnter(pos)
	if UseGamepadUI() then return end

	local igi = GetInGameInterface()
	local dlg = igi and igi.mode_dialog
	if dlg and dlg:IsKindOf("UnitDirectionModeDialog") and dlg.unit then
		dlg:HideMouseCursorText(pos)
	end	
	return XDialog.OnMouseEnter(self, pos)
end

function InfopanelDlg:OnShortcut(button, source)
	local obj = self.context
	if string.find(button,"LeftThumb") then
		return 	
	elseif button == "LeftShoulder" then
		local prop_meta = obj:GetPropertyMetadata("UIWorkRadius") or obj:GetPropertyMetadata("UIRange") or obj:GetPropertyMetadata("DesiredAmountSlider")
		if prop_meta then
			local radius = obj:GetProperty(prop_meta.id)
			radius = Max(prop_meta.min, radius - 1)
			obj:SetProperty(prop_meta.id, radius)
			ObjModified(obj)
		end
		if obj:IsKindOf("CycleMember") then
			obj:CyclePrev(true)
		end
		return "break"
	elseif button == "RightShoulder" then
		local prop_meta = obj:GetPropertyMetadata("UIWorkRadius") or obj:GetPropertyMetadata("UIRange") or obj:GetPropertyMetadata("DesiredAmountSlider")
		if prop_meta then
			local radius = obj:GetProperty(prop_meta.id)
			local max = type(prop_meta.max) == "function" and prop_meta.max(obj) or prop_meta.max
			radius = Min(max, radius + 1)
			obj:SetProperty(prop_meta.id, radius)
			ObjModified(obj)
		end
		if obj:IsKindOf("CycleMember") then
			obj:CycleNext(true)
		end
		return "break"
	elseif button == "ButtonB" then
		self:SetFocus(false, true)
		return "break"
	else	
		if IsKindOf(obj,"ResourceOverview") then
			local result = obj:OnShortcut(button, source)
			if result then
				return result
			end
		end
	end
	if XShortcutToRelation[button] then
		XDialog.OnShortcut(self, button)
		return "break"
	end		
end

function SetFocusInfopanel(button_idx)
	local infopanel = GetDialog("Infopanel")
	if infopanel then
		local child
		if infopanel.idMainButtons and #infopanel.idMainButtons>0 then
			child = infopanel.idMainButtons[button_idx or 1] -- select specific button when relaod the infopanel -  cycling colonists			
			if not child or not child.visible then
				local buttons = next(infopanel.idMainButtons) and infopanel.idMainButtons
				local buttons_count = 0
				for _, btn in ipairs(buttons) do
					if btn.visible then
						child = btn
						break
					end	
				end
			end
		end	
		if not child or not child.visible then
			if infopanel.idActionButtons and #infopanel.idActionButtons>=3 then -- 'rename' button
				child = infopanel.idActionButtons[3]
			end
		end
		if not child or not child.visible then
			child = infopanel:GetRelativeFocus(point(0,0), "right")
		end
		if child and child.visible then
			child:SetFocus()
			HideGamepadCursor("infopanel")
			ObjModified("hint panel")
		end
	end	
end		
function IsFocusInInfopanel()
	local focus = terminal.desktop:GetKeyboardFocus()
	local infopanel = GetDialog("Infopanel") 
	return infopanel and focus and focus:IsWithin(infopanel)
end
----- XSection

DefineClass.XSection = {
	__parents = { "XContextControl" },
	properties = {
		{ category = "General", id = "InternalLeftRightNav", editor = "bool", default = true, }
	},
}

function XSection:Open(...)
	self:ResolveRelativeFocusOrder()
	return XContextControl.Open(self, ...)
end

function XSection:OnActivate(context, gamepad)
end

function XSection:OnAltActivate(context, gamepad)
end

function XSection:OnMouseButtonDown(pos, button)
	if button == "L" then
		self:OnActivate(self.context)
		return "break"
	end
	if button == "R" then
		self:OnAltActivate(self.context)
		return "break"
	end
end

function XSection:OnShortcut(shortcut, source)
	if shortcut == "+ButtonA" then
		self:OnActivate(self.context, true)
		return "break"
	end
	if shortcut == "+ButtonY" then
		self:OnAltActivate(self.context, true)
		return "break"
	end
	if self.InternalLeftRightNav and (XShortcutToRelation[shortcut] == "left" or XShortcutToRelation[shortcut] == "right") then
		local focus = self.desktop and self.desktop.keyboard_focus
		local order = focus and (focus == self and point(0, 1) or focus:GetFocusOrder())
		focus = self:GetRelativeFocus(order, XShortcutToRelation[shortcut])
		local result = self.RelativeFocusOrder == "new-line" and "break" or nil --because of the Command Center UI
		if focus then
			focus:SetFocus()
			if RolloverControl ~= focus then
				XCreateRolloverWindow(focus, true)
			end
			result = "break"
		end
		if XShortcutToRelation[shortcut] == "left" and not focus and not self:IsFocused() then
			self:SetFocus()
			if RolloverControl ~= self then
				XCreateRolloverWindow(self, true)
			end
			result = "break"
		end
		return result
	end
	if shortcut == "DPadUp" or shortcut == "DPadDown" then
		self:SetFocus()
	end
end


----- globals

function OpenXInfopanel(parent, context, template)
	template = template or IsKindOf(context, "InfopanelObj") and context:GetInfopanelTemplate()
	if not template then
		CloseXInfopanel()
		return
	end
	if not XTemplates[template] then return end
	parent = parent or GetInGameInterface()
	CloseXInfopanel()
	return OpenDialog(template, parent, context, nil, "Infopanel")
end

function CloseXInfopanel()
	CloseDialog("Infopanel")
	ObjModified("hint panel")
end

function OnMsg.CurrentMapChange(map_slot, map)
	CloseXInfopanel()
end

function ReopenSelectionXInfopanel(obj, slide_in)
	local mode, template
	if obj == nil then
		obj = SelectedObj
	end
	if IsValid(obj) then
		if not slide_in then InfopanelSlideIn = false end
		local infopanel = OpenXInfopanel(nil, obj, template)
		if mode and mode ~= infopanel.Mode then
			infopanel:SetMode(mode)
		end
		return
	end
	if not GetDialog("XBuildMenu") then
		CloseXInfopanel()
	end
end

function OnMsg.ReloadLua()
	if not SelectedObj then return end
	CreateGameTimeThread(function()
		local obj = SelectedObj
		SelectObj(false)
		CloseInfopanelItems()
		SelectObj(obj)
	end)
end

function RebuildInfopanel(obj, time)
	if obj == SelectedObj then
		if time == "now" then
			ObjModified(obj)
			local electricity = rawget(obj, "electricity")
			ObjModified(electricity)
			ObjModified(electricity and electricity.grid)
			local water = rawget(obj, "water")
			ObjModified(water) 
			ObjModified(water and water.grid)
			local air = rawget(obj, "air")
			ObjModified(air)
			ObjModified(air and air.grid)
		else
			DelayedCall(time or 20, RebuildInfopanel, obj, "now")
		end
	end
end

function ActivateControlModeDlgAction()
	local dlg = GetInGameInterfaceModeDlg()
	if dlg and dlg:IsKindOf("UnitDirectionModeDialog") then
		local gamepad = IsUIStyleUsingGamepad()
		local cursor_pos = gamepad and GetTerrainGamepadCursor() or GetTerrainCursor()
		local selection = gamepad and (dlg.interaction_obj or SelectionGamepadObj()) or SelectionMouseObj()
		dlg:UpdateInteractionObj(selection, cursor_pos)
		dlg:Interact(cursor_pos)
		SetUnitControlInteractionMode(dlg.unit, false)
	end
end

function IsMassUIModifierPressed()
	return terminal.IsKeyPressed(const.vkControl)
end

function CopyBuilding(obj)
	if not obj:CanCopy() then
		return
	end	
	local template = ResolveBaseBuildingTemplate(obj)
	if not template then return end
	local use_prefab = UICity:GetPrefabs(template.class) > 0
	local variants = {}
	local subcategory = BuildMenuSubcategories[template.build_category]
	if subcategory and subcategory.allow_template_variants then
		local items = UIItemMenu(template.build_category, true)
		for _, item in ipairs(items) do
			if item.enabled then
				table.insert(variants, item.name)
			end
		end
	end
	
	local template_name = template.template_name
	local ent = obj.alternative_entity_t and obj.alternative_entity_t.entity or obj:GetEntity()
	local skins, palettes = GetBuildingSkins(template_name)
	local class = BuildingTemplates[template_name] or g_Classes[template_name]
	local is_open_air = GetOpenAirBuildings(obj:GetMap())
	if class and is_open_air then
		local open_entity, closed_entity = class:CalcOpenAirEntity(ent)
		ent = closed_entity or ent
	end
	local is_dome = IsKindOf(class, "Dome")
	local idx = table.find(skins, is_dome and 1 or ent, is_dome and ent or nil)
	local pelette = palettes[idx]
	local entity = skins[idx]
	if class and is_open_air then
		entity = class:CalcOpenAirSkin(entity) or entity
	end
	
	GetInGameInterface():SetMode(
		template.construction_mode, { 
			template = template_name, 
			params = { supplied = use_prefab, prefab = use_prefab, alternative_entity_t = is_dome and entity or { entity = entity, palette = pelette } },
			selected_dome = next(UICity.selected_dome),
			template_variants = variants
		}
	)
end