-- create up, down HexItems
DefineClass.HexButtonItem = {
	__parents = {"HexButtonItemBase"},
} 

function HexButtonItem:UpdateSubCategoryIcon()
end

function HexButtonItem:GetMenuControl()
	return GetDialog(self)
end

function HexButtonItem:GetRolloverControl()
	local parent = GetDialog(self)
	if not parent then return end
	return parent.idContainer		
end

function HexButtonItem:FillRollover()
	if self.description then
		local rollover_ctrl = self:GetRolloverControl()
		if not rollover_ctrl then return end
		rollover_ctrl:SetRolloverText(self.description or "")
		rollover_ctrl:SetRolloverTitle(self.display_name or "")
		rollover_ctrl:SetRolloverHint(self.hint or "")
		rollover_ctrl:SetRolloverHintGamepad(self.gamepad_hint or T(3545, "<ButtonA> Select"))
		XUpdateRolloverWindow(rollover_ctrl)	
	end	
end

function HexButtonItem:SetHighlighting(visible)
	local element = self.idButton.idShine
	self.highlighting = visible
	if visible then
		element:SetVisible(true)
		local origianl_size = element.box
		local small_size = origianl_size:grow(-1)
		local big_size = origianl_size:grow(1)
		element:AddInterpolation{
			id = "HighlightAlpha",
			type = const.intAlpha,
			startValue = 80,
			endValue = 255,
			duration = 1500,
			flags = const.intfPingPong + const.intfLooping,
		}
		element:AddInterpolation{
			id = "HighlightZoom",
			type = const.intRect,
			originalRect = small_size,
			targetRect = big_size,
			duration = 1500,
			flags = const.intfPingPong + const.intfLooping,
		}
	else--if not visible then
		element:SetVisible(self:IsFocused())
		element:RemoveModifier("HighlightAlpha")
		element:RemoveModifier("HighlightZoom")
	end
end

----------------------------------------------
DefineClass.HexButtonResource = {
	__parents = {"HexButtonItem"},
}

function HexButtonResource:Init()
	self.idButton.AltPress = true
	self.idText:SetScaleModifier(point(1200, 1200))
	-- align and settings
	local parent = GetDialog(self)
	self.idButton.OnPress = function(this, gamepad)
		if not self:GetEnabled() then return end
		local meta = parent.context.meta_key and (gamepad or terminal.IsKeyPressed(parent.context.meta_key))
		if meta then
			if self.action then
				self.action(parent.context, meta)
				-- refresh rolllover				
				self:FillRollover()	
				XCreateRolloverWindow(parent.idContainer, gamepad, parent.context)
				self:SelectButton()
			end
		else
			UIL.Invalidate()
			if self.action then
				self.action(parent.context, false)
			end
			parent:Close()
		end
	end
	
	self.idButton.OnAltPress = function(this,gamepad)
		if self:GetEnabled() and parent.context.close_on_rmb then
			parent:Close()
		end
	end
end

function HexButtonResource:FillRollover()
	if self.description and self.description~="" then
		local parent = GetDialog(self)
		parent.idContainer:SetRolloverText(self.description)
		parent.idContainer:SetRolloverTitle(self.display_name)
		local gamepad = UseGamepadUI()
		if gamepad then 
			parent.idContainer:SetRolloverHint(self.gamepad_hint or T(3545, "<ButtonA> Select"))
		else
			parent.idContainer:SetRolloverHint(self.hint or "")
		end
		XUpdateRolloverWindow(parent.idContainer)
	end	
end

----------------------------------------------------------------
DefineClass.HexButtonInfopanel = {
	__parents = {"HexButtonItem"},
	lock_image = false
}

function HexButtonInfopanel:Init()
	self.idButton.AltPress = true
	self.idButton.idLock.Image =  self.lock_image or "UI/Icons/bmc_check.tga"
	self.idButton.idLock.Margins = box(57, 0, 0, 67)
--	self.idText:SetScaleModifier(point(1350, 1350))
	
	local parent = GetDialog(self)
	self.idButton.Press = function(this, alt, gamepad)
		if alt and not gamepad then 
			parent:Close() 
			return
		end	
		if not self:GetEnabled() then return end
		if self.action then
			self.action(parent.context, alt and -1 or 1, gamepad)
			-- refresh rolllover
			self:FillRollover()
			parent:Close()
		end
	end	
end

function HexButtonInfopanel:FillRollover()
	if self.description and self.description~="" then
		local parent = GetDialog(self)
		parent.idContainer:SetRolloverText(self.description)
		parent.idContainer:SetRolloverTitle(self.display_name)
		local gamepad = UseGamepadUI()
		if gamepad then 
			parent.idContainer:SetRolloverHint(self.gamepad_hint or "")
		else
			parent.idContainer:SetRolloverHint(self.hint or "")
		end
		XUpdateRolloverWindow(parent.idContainer)
	end	
end
