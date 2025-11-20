DefineClass.PinsDlg = {
	__parents = {"XDrawCacheDialog"},
	
	HAlign = "center",
	VAlign = "bottom",
	LayoutMethod = "HOverlappingList",
	FocusOnOpen = "",
	LayoutHSpacing = 10,
	Margins = box(100, 0, 100, 10),
	MarginPolicy = "FitInSafeArea",
	Dock = "top", -- parent is HUD.idBottom
}

function PinsDlg:InitControls()
	local gamepad = IsUIStyleUsingGamepad()
	local scale = point(800,800)
	local gamepad_image = XTemplateSpawn("XImage", self)
	gamepad_image:SetId("idGamepadImageLeft")
	gamepad_image:SetHAlign("left")
	gamepad_image:SetImage(GetPlatformSpecificImagePath("LB"))
	gamepad_image:SetImageScale(scale)
	gamepad_image:SetMargins(box(0,0,10,0))
	gamepad_image:SetVisible(gamepad)
	gamepad_image:SetDock("left")	
	--gamepad_image:SetFoldWhenHidden()
	--gamepad_image:SetRelativeFocusOrder("skip")
	--gamepad_image:Open()

	local gamepad_image = XTemplateSpawn("XImage", self)
	gamepad_image:SetId("idGamepadImageRight")
	gamepad_image:SetHAlign("right")
	gamepad_image:SetImage(GetPlatformSpecificImagePath("RB"))
	gamepad_image:SetImageScale(scale)
	gamepad_image:SetMargins(box(10,00,0,0))
	gamepad_image:SetVisible(gamepad)
	gamepad_image:SetDock("right")	

	--gamepad_image:SetFoldWhenHidden()
	--gamepad_image:SetRelativeFocusOrder("skip")
	--gamepad_image:Open()
end

function PinsDlg:Open(...)
	self:InitControls()
	
	if CurrentMap then
		self:PinObjects(CurrentMap.pinned, "open")
	end

	self:CreateThread("AutoUpdate", function(self)
		--this 1ms delay is here to quickly update the dialog after the first objects have been added
		Sleep(1)
		while true do
			for _, obj in ipairs(CurrentMap and CurrentMap.pinned) do
				ObjModified(obj)
			end
			Sleep(1000)
		end
	end, self)

	XDialog.Open(self, ...)
end

function PinsDlg:Pin(obj, on_open)
	local pin = XTemplateSpawn("PinButton", self, obj)
	self:InitPinButton(pin)
	if not on_open then
		pin:Open()
		self:ResolveRelativeFocusOrder()
		self:UpdateGamepadHint()
	end
end

function PinsDlg:PinObjects(objs, on_open)
	for _, obj in ipairs(objs) do
		self:Pin(obj, on_open)
	end
end

function PinsDlg:Unpin(obj)
	local win = table.find_value(self, "context", obj)
	if win then
		win:Close()
		self:ResolveRelativeFocusOrder()
		self:UpdateGamepadHint()
	end
end

function PinsDlg:UnpinAll()
	for i = #self, 3, -1 do
		local button = self[i]
		button:Close()
	end
	self:ResolveRelativeFocusOrder()
	self:UpdateGamepadHint()
end

function PinsDlg:OnSetFocus()
	self:UpdateGamepadHint()
	XDialog.OnSetFocus(self)
	--HideGamepadCursor("Pins")
end

function PinsDlg:OnKillFocus()
	self:UpdateGamepadHint()
	XDialog.OnKillFocus(self)
--	ShowGamepadCursor("Pins")
end

function PinsDlg:SetVisible(visible, instant, ...)
	if self.window_state == "destroying" then return end
	
	if self:IsThreadRunning("SetVisibleThread") then
		self:DeleteThread("SetVisibleThread")
		XDrawCacheDialog.SetVisible(self, false, "instant", ...)
	end
	
	if self:GetVisible() == visible then
		return
	end

	if instant then
		XDrawCacheDialog.SetVisible(self, visible, "instant", ...)
	end

	local function ButtonAnimation(button, start_time, show)
		local box = button.box
		button:AddInterpolation{
			id = "drop",
			type = const.intRect,
			originalRect = Offset(box, 0, -box:sizey()),
			targetRect = box,
			start = start_time,
			duration = 250,
			flags = show and const.intfInverse or nil,
			easing = "Cubic in",
			autoremove = true,
		}
		button:AddInterpolation{
			id = "fade",
			type = const.intAlpha,
			startValue = 0,
			endValue = 255,
			start = start_time + 50,
			duration = 150,
			autoremove = not not show,
			flags = not show and const.intfInverse or nil,
		}
	end
	
	if visible then
		XDrawCacheDialog.SetVisible(self, true, "instant", ...)
	end
	
	local half = (#self - 1) / 2
	local delay = 30
	local start_time = GetPreciseTicks() + half * delay
	for i, button in ipairs(self) do
		ButtonAnimation(button, start_time, visible)
		start_time = start_time + (i <= half and -delay or delay)
	end
	
	if not visible then
		self:CreateThread("SetVisibleThread", function(self, visible, instant, ...)
			Sleep(30 * (#self / 2) + 250)
			XDrawCacheDialog.SetVisible(self, false, "instant", ...)
		end, self, visible, instant, ...)
	end
end

function PinsDlg:UpdateGamepadHint()
	if not self.idGamepadImageLeft then
		return
	end	
	if #CurrentMap.pinned<=1 or not IsUIStyleUsingGamepad() then
		self.idGamepadImageLeft:SetVisible(false)
		self.idGamepadImageRight:SetVisible(false)
		return
	end
	
	local focus = self.desktop:GetKeyboardFocus()	
	self.idGamepadImageLeft:SetVisible(focus and focus:IsWithin(self))
	self.idGamepadImageRight:SetVisible(focus and focus:IsWithin(self))
end

function PinsDlg:OnXButtonDown(button)
	if button == "ButtonB" then
		self:SetFocus(false, true)
		return "break"
	elseif XShortcutToRelation[button] then
		self:OnShortcut(button)
		return "break"
	elseif button == "RightTrigger" then
		if SelectedObj then
			self:SetFocus(false, true)
			return "continue"
		end
	end
end

blocked_xbox_shortcuts = {
	["LeftThumbLeft"] = true,
	["LeftThumbDownLeft"] = true,
	["LeftThumbUpLeft"] = true,
	["LeftThumbRight"] = true,
	["LeftThumbDownRight"] = true,
	["LeftThumbUpRight"] = true,
	["LeftThumbUp"] = true,
	["LeftThumbDown"] = true,
}

function PinsDlg:OnMouseEnter(pos)
	if UseGamepadUI() then return end
	local igi = GetInGameInterface()
	local dlg = igi and igi.mode_dialog
	if dlg and dlg:IsKindOf("UnitDirectionModeDialog") and dlg.unit then
		dlg:HideMouseCursorText(pos)
	end	
	return XDialog.OnMouseEnter(self, pos)
end

function PinsDlg:OnShortcut(shortcut, source)
	if shortcut == "Escape" then
		self:SetFocus(false, true)
		return "break"
	elseif shortcut =="DPadRight" then
		self:SetFocus(false, true)
		SetFocusInfopanel()
		return "break"
	elseif shortcut =="DPadLeft" then
		return "break"
	elseif shortcut == "LeftShoulder" then
		--implements looping around the ends of the pins dlg
		
		local focus = self.desktop:GetKeyboardFocus()
		if focus:IsWithin(self) then
			local idx = focus:GetFocusOrder():x()			
			if idx <= 1 then
				self[#self]:SetFocus(true)			
			else
				idx = idx - 1 
				self[idx+2]:SetFocus(true)			
			end	
			return "break"
		end
	elseif shortcut == "RightShoulder"  then
		--implements looping around the ends of the pins dlg
		
		local focus = self.desktop:GetKeyboardFocus()
		
		--thus focus orders of pins start from 1 and end at #self
		if focus:IsWithin(self) then
			local idx = focus:GetFocusOrder():x()			
			if idx >= #self-2 then
				self[3]:SetFocus(true)
			else
				idx = idx + 1
				self[idx+2]:SetFocus(true)
			end
			return "break"
		end
	elseif blocked_xbox_shortcuts[shortcut] then
		--block thumbstick from navigating the pins
		return "break"
	end
	return XDialog.OnShortcut(self, shortcut, source)
end

function PinsDlg:GetPinConditionImage(obj)
	if not obj then return end
	local img
	if obj:IsKindOf("RocketBase") then
		img = obj.pin_status_img
	elseif (obj:HasMember("ui_working") and not obj.ui_working)  or (obj:HasMember("switched_state") and obj.switched_state) then
		img = "UI/Icons/pin_turn_off.tga"
	elseif obj:IsKindOf("Demolishable") and obj.demolishing then
		img = "UI/Icons/pin_salvage.tga"
	elseif obj:HasMember("IsMalfunctioned") and obj:IsMalfunctioned() then
		img = "UI/Icons/pin_malfunction.tga"
	elseif obj:IsKindOf("ElectricityConsumer") and obj:ShouldShowNoElectricitySign() then
		img = "UI/Icons/pin_power.tga"
	elseif obj:IsKindOf("AirConsumer") and obj:ShouldShowNoAirSign() then
		img = "UI/Icons/pin_oxygen.tga"
	elseif obj:IsKindOf("WaterConsumer") and obj:ShouldShowNoWaterSign() then
		img = "UI/Icons/pin_water.tga"
	elseif obj:IsKindOf("BaseRover") then
		if obj:IsDead() then
			img = "UI/Icons/pin_not_working.tga"
		end
		if obj:IsStorageFull() then
			img = "UI/Icons/pin_full.tga"
		elseif	obj.command == "Idle" or obj.command == "LoadingComplete" then
			img = "UI/Icons/pin_idle.tga"
		end
		if obj.goto_target then
			img = "UI/Icons/pin_moving.tga"
		elseif obj.command == "Analyze" then
			img = "UI/Icons/pin_scan.tga"
		elseif obj.command == "DumpCargo" or obj.command == "Unload" then
			img = "UI/Icons/pin_unload.tga"
		elseif obj.command == "PickupResource" or obj.command == "Load" then
			img = "UI/Icons/pin_load.tga"
		elseif obj:IsKindOf("RCTerraformer") and obj.command == "Construct" then
			img = "UI/Icons/pin_landscaping.tga"
		end
	elseif obj:IsKindOf("Drone") and obj.command == "Idle" then
		img = "UI/Icons/pin_idle.tga"
	elseif IsKindOf(obj, "Building") and obj:ShouldShowNoCCSign() then
		img = "UI/Icons/pin_drone.tga"
	elseif obj:HasMember("working") and not obj.working then
		img = "UI/Icons/pin_not_working.tga"
	elseif obj:IsKindOf("Dome") and obj.overpopulated then
		img = "UI/Icons/pin_overpopulated.tga"
	end
	return img
end

local function resolve_pin_rollover_hint(obj, gamepad)
	local hint_property = gamepad and "pin_rollover_hint_xbox" or "pin_rollover_hint"
	local hint = obj:GetProperty(hint_property) or PinnableObject[hint_property]
	if gamepad and (obj:CanBeUnpinned() or obj:IsKindOf("InfopanelObj")) then
		return T{10988, "<hint> <ButtonY> Select Info Panel", hint = hint}
	end
	return hint
end

function PinsDlg:InitPinButton(pin)
	local obj = pin.context
	local button = pin.idButton
	button.keep_highlighted = false
		
	if obj.pin_summary2 ~= "" then
		button.idTextBackground:SetImage("UI/Common/pin_shadow_2.tga")
	end
	
	local icon = obj:GetPinIcon()
	button:SetIcon(icon)
	if obj:IsKindOf("Colonist") then
		button.idSpecialization:SetImage(obj.pin_specialization_icon)
	end
	
	local old_SetRollover = button.SetRollover
	function button:SetRollover(rollover)
		old_SetRollover(self, rollover or self.keep_highlighted)
		self.idIcon:SetColumn(button:GetColumn())
	end
	
	function button:OnPress(gamepad)
		if self.context:OnPinClicked(gamepad) then
			return
		end
		if gamepad then
			if obj and IsValid(obj) and obj:IsKindOf("InfopanelObj") and obj:HasMember("GetPos") and
				self.context:GetPos() ~= InvalidPos() 
			then
				SelectObj(self.context)
				ViewObjectMars(self.context)				
			else
				SelectObj()
			end		
			pin:SetFocus(false)
			pin:OnSetRollover(false)
			pin:SetFocus(false, true)
			local dlg = GetDialog(self)
			dlg:SetFocus(false, true)
			return
		end
		
		if SelectedObj == obj then
			ViewObjectMars(self.context)
		else
			SelectObj(self.context)
		end
	end
	
	local old_OnShortcut = button.OnShortcut
	function button:OnShortcut(shortcut, soruce, repeated)
		if shortcut=="+ButtonY" then			
			self:OnPress(true)
			self:CreateThread(function()
				Sleep(110)
				SetFocusInfopanel()
				FocusInfopanel = false
			end)	
			return "break"
		end
		if shortcut=="ButtonX" or shortcut=="-ButtonX" or shortcut=="+ButtonX"then 
			return
		end
		return old_OnShortcut(self, shortcut, soruce, repeated)
	end
	pin.OnShortcut = function(this,...)
		button:OnShortcut(...)
	end
	
	function button:OnAltPress(gamepad)
		if gamepad then return end
		if SelectedObj and self.context and IsKindOf(SelectedObj, "Drone")
			and IsKindOf(self.context, "DroneControl") and SelectedObj.interaction_mode == "reassign"
			and self.context:CanHaveMoreDrones() and SelectedObj.command_center ~= self.context then
			
			SelectedObj:SetCommandCenterUser(self.context)
		end
	end
	
	--achieve proper highlighting of pin btn - highlight when interacting with it, zoom-in in other cases
	local old_OnMouseLeft = button.OnMouseLeft
	function button:OnMouseLeft(pt)
		old_OnMouseLeft(self)
		local mouse_pos = self.desktop.last_mouse_pos
		if mouse_pos and not self:MouseInWindow(mouse_pos) and not self.blinking then
			self.idRollover:SetVisible(false)
		end
	end
	pin.OnMouseLeft = function(this,...)
		button:OnMouseLeft(...)
		this.idBack:OnMouseLeft(...)
	end
	
	--achieve proper highlighting of pin btn - highlight when interacting with it, zoom-in in other cases
	local old_OnMouseEnter = button.OnMouseEnter
	function button:OnMouseEnter(pt)
		old_OnMouseEnter(self)
		local mouse_pos = self.desktop.last_mouse_pos
		if mouse_pos and self:MouseInWindow(mouse_pos) then
			self.idRollover:SetVisible(true)
		end
	end
	pin.OnMouseEnter = function(this,...)
		button:OnMouseEnter(...)
		this.idBack:OnMouseEnter(...)
	end
	
	function button:OnContextUpdate(context)
		local icon = context:GetPinIcon()
		if icon ~= self:GetIcon() then
			self:SetIcon(icon)
			if context:IsKindOf("Colonist") then
				self.idSpecialization:SetImage(obj.pin_specialization_icon)
			end		
		end
		local condition_icon = pin.parent:GetPinConditionImage(context)
		self.idCondition:SetVisible(not not condition_icon)
		if condition_icon then
			self.idCondition:SetImage(condition_icon)
		end
		if context.pin_blink ~= self.blinking then
			self:SetBlinking(context.pin_blink, context.pin_obvious_blink)
		end
		assert(obj.pin_rollover~="" or (type(obj.description)== "string" and obj.description~="")or obj:GetProperty("description"), "Add pin description for object: ".. tostring(obj.class))
		local text = "" 
		local rollover = obj.pin_rollover
		if type(rollover) == "function" then 
			rollover =  rollover(obj)
		end
		if rollover == "" then
			text = (obj.description ~= "" and T{obj.description, obj}) or obj:GetProperty("description") or ""
		elseif IsT(rollover) or type(rollover) == "string" then
			text = T{rollover, obj}
		end
		
		self:SetRolloverTitle(T{8108, "<Title>", obj})
		self:SetRolloverText(text)
		self:SetRolloverHint(resolve_pin_rollover_hint(obj))
		self:SetRolloverHintGamepad(resolve_pin_rollover_hint(obj, "gamepad"))
	
		return XTextButton.OnContextUpdate(self, context)
	end
		
	local old_OnSetFocus = button.OnSetFocus
	if obj and IsValid(obj) and obj:IsKindOf("InfopanelObj") and obj:HasMember("GetPos") then
		function button:OnSetFocus(...)
			if self.context:GetPos() ~= InvalidPos() then
		--		SelectObj(self.context)
			else
		--		SelectObj()
			end
			return old_OnSetFocus(self, ...)
		end
	else
		function button:OnSetFocus(...)
		--	SelectObj()
			return old_OnSetFocus(self, ...)
		end
	end	
	
	pin.OnSetFocus = function(this, ...)
		button:OnSetFocus(this,...)
		button:OnSetRollover(this,true)
	end
	--achieve proper highlighting of pin btn - highlight when interacting with it, zoom-in in other cases
	local old_OnKillFocus = button.OnKillFocus
	function button:OnKillFocus()
		old_OnKillFocus(self)
		if not self.blinking then
			self.idRollover:SetVisible(false)
		end
	end
	pin.OnKillFocus = function(this, ...)
		button:OnKillFocus(this,...)
	end
end

function PinsDlg:UpdateLayout()
	if IsUIStyleUsingKeyboard()  then
		return XDrawCacheDialog.UpdateLayout(self)
	end
	local hud = GetHUD()
	if hud then
		if not hud.idHintPanel:GetVisible() then
			return XDrawCacheDialog.UpdateLayout(self)
		else
			local hint = hud.idHintPanel.box
			local x, y = self.box:minxyz()
			local width, height = self.box:sizex(), self.box:sizey()
			if hint:minx() < (x + width) and hint:miny()<(y+height) then
				width = width - (x + width - hint:minx()) 
			end
			self:SetBox(x, y, width, height)	
			return XDrawCacheDialog.UpdateLayout(self)
		end
	end	
end

function OnMsg.PinsSorted(map)
	if map ~= CurrentMap then return end

	--update order of ctrls in the pins dialog
	local pins_dlg = GetDialog("PinsDlg")
	if pins_dlg then
		local obj_to_ctrl = {}
		for i=3, #pins_dlg do
			local ctrl = pins_dlg[i]
			obj_to_ctrl[ctrl.context] = ctrl
			rawset(pins_dlg, i, nil)
		end
		for i,obj in ipairs(map.pinned) do
			rawset(pins_dlg, i+2, obj_to_ctrl[obj])
		end
		pins_dlg:InvalidateLayout()
		pins_dlg:ResolveRelativeFocusOrder()
	end
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	local pins_dlg = GetDialog("PinsDlg")
	if pins_dlg then
		pins_dlg:UnpinAll()
		if map then
			pins_dlg:PinObjects(map.pinned)
		end
	end
end

function OnMsg.GamepadUIStyleChanged()
	local pins_dlg = GetDialog("PinsDlg")
	if pins_dlg and pins_dlg.idGamepadImageLeft then
		local gamepad = IsUIStyleUsingGamepad()
		local focus = pins_dlg.desktop:GetKeyboardFocus()
		local visible = gamepad and focus and focus:IsWithin(pins_dlg)
		pins_dlg.idGamepadImageLeft:SetVisible(visible)
		pins_dlg.idGamepadImageRight:SetVisible(visible)
	end
end

function OnMsg.OnControllerTypeChanged(controller_type)
	local pins_dlg = GetDialog("PinsDlg")
	if pins_dlg  and pins_dlg.idGamepadImageLeft then
		pins_dlg.idGamepadImageLeft:SetImage(GetPlatformSpecificImagePath("LB"))
		pins_dlg.idGamepadImageRight:SetImage(GetPlatformSpecificImagePath("RB"))
	end
end

function OnMsg.SelectionAdded(obj)
	local pins_dlg = GetDialog("PinsDlg")
	if not pins_dlg then return end
	
	for i,pin in ipairs(pins_dlg) do
		if not pin.Dock and pin.context == obj then
			pin.idButton.keep_highlighted = true
			local focus = pin.desktop:GetKeyboardFocus()
			if focus and focus:IsWithin(pins_dlg) then
				pin:SetFocus(true)
			else
				pin:OnMouseEnter()
			end
		end
	end
end

function OnMsg.SelectionRemoved(obj)
	local pins_dlg = GetDialog("PinsDlg")
	if not pins_dlg then return end
	
	for i,pin in ipairs(pins_dlg) do
		if not pin.Dock and pin.context == obj then
			pin.idButton.keep_highlighted = false
			pin:OnMouseLeft()
			pin:SetFocus(false, true)
		end
	end
end
