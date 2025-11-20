DefineClass.XSpinBox = {
	__parents = { "XContextControl" },
	properties = {
		{ category = "General", id = "Value", editor = "number", default = 0, no_edit = true },
		{ category = "General", id = "Min", editor = "number", default = min_int, no_edit = true },
		{ category = "General", id = "Max", editor = "number", default = max_int, no_edit = true },
		{ category = "General", id = "OnIncrement", name = "On increment", editor = "func", params = "self, gamepad" },
		{ category = "General", id = "OnDecrement", name = "On decrement", editor = "func", params = "self, gamepad" },
		{ category = "General", id = "OnValueChanged", name = "On value changed", editor = "func", params = "self, value" },
	}
}

function XSpinBox:Open()
	local control = self
	self.idValue:SetText(tostring(self.Value))

	self.idAdd.OnPress = function (self, gamepad)
		control:Increment(1, gamepad)
	end

	self.idRemove.OnPress = function (self, gamepad)
		control:Decrement(1, gamepad)
	end
end

function XSpinBox:UpdateButtons()
	self.idAdd:SetEnabled(self.Value < self.Max)
	self.idRemove:SetEnabled(self.Value > self.Min)
end

function XSpinBox:SetControlsVisible(visible)
	self.idAdd:SetVisible(visible)
	self.idRemove:SetVisible(visible)
end

function XSpinBox:SetValue(value)
	value = Clamp(value, self.Min, self.Max)

	if self.Value ~= value then
		self.Value = value
		self.idValue:SetText(tostring(value))
		self:OnValueChanged(value)
	end
	
	self:UpdateButtons()
end

function XSpinBox:SetMin(value)
	if self.Min ~= value then
		self.Min = value
		self:UpdateButtons()
	end
end

function XSpinBox:SetMax(value)
	if self.Max ~= value then
		self.Max = value
		self:UpdateButtons()
	end
end

function XSpinBox:Increment(delta, gamepad --[[ for events ]])
	delta = delta or 1
	local value = self.Value + delta
	self:SetValue(value)
	if value == self.Value then
		self:OnIncrement(gamepad)
	end
end

function XSpinBox:Decrement(delta, gamepad --[[ for events ]])
	delta = delta or 1
	local value = self.Value - delta
	self:SetValue(value)
	if value == self.Value then
		self:OnDecrement(gamepad)
	end
end

function XSpinBox:OnIncrement(gamepad)
end

function XSpinBox:OnDecrement(gamepad)
end

function XSpinBox:OnValueChanged(value)
end

function XSpinBox:OnShortcut(shortcut, source)
	if (shortcut == "DPadRight" or shortcut == "LeftThumbRight" or shortcut == "+" or shortcut == "Numpad +" or shortcut == "Right") and self.idAdd:GetEnabled() then
		self.idAdd:Press()
		return "break"
	elseif (shortcut == "DPadLeft" or shortcut == "LeftThumbLeft" or shortcut == "-" or shortcut == "Numpad -" or shortcut == "Left") and self.idRemove:GetEnabled() then
		self.idRemove:Press()
		return "break"
	end
end
