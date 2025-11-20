DefineClass.PriorityToggle = {
	__parents = { "XContextControl" },
	properties = {
		{ category = "General", id = "Value", editor = "number", default = 0, no_edit = true },
		{ category = "General", id = "Group", editor = "boolean", default = false, no_edit = true },
		{ category = "General", id = "OnValueChanged", name = "On value changed", editor = "func", params = "self, value" },
		{ category = "General", id = "OnGroupValueChanged", name = "On value changed", editor = "func", params = "self, value" },
	},
	
	group_values = false,
}

function PriorityToggle:Open()
	self:UpdateButtons()
	
	local control = self
	self.idPositive.OnPress = function (self, gamepad)
		return control:Toggle(1)
	end

	self.idNegative.OnPress = function (self, gamepad)
		return control:Toggle(-1)
	end
end

function PriorityToggle:UpdateButtons()
	local value = self.Value
	if self.Group and (self.group_values and table.count(self.group_values) > 1) then
		local positive_count = self:GetGroupValue(1) or (value > 0 and 1 or 0)
		local negative_count = self:GetGroupValue(-1) or (value < 0 and 1 or 0)
		self.idPositive:SetImage(positive_count > 0 and "UI/Icons/traits_random_approve.tga" or "UI/Icons/traits_disable.tga")
		self.idNegative:SetImage(negative_count > 0 and "UI/Icons/traits_random_disapprove.tga" or "UI/Icons/traits_disable.tga")
	else
		self.idPositive:SetImage(value > 0 and "UI/Icons/traits_approve.tga" or "UI/Icons/traits_approve_disable.tga")
		self.idNegative:SetImage(value < 0 and "UI/Icons/traits_disapprove.tga" or "UI/Icons/traits_disapprove_disable.tga")
	end
end

function PriorityToggle:GetGroupValue(group)
	local group_count = self.group_values and self.group_values[group]
	return group_count and group_count or 0
end

function PriorityToggle:GetLowestGroup()
	local found_group = 0
	local found_count = max_int
	for group, count in pairs(self.group_values) do
		if count < found_count then
			found_count = count
			found_group = group
		end
	end
	return found_group
end

function PriorityToggle:GetHighestGroup()
	local found_group = 0
	local found_count = 0
	for group, count in pairs(self.group_values) do
		if count > found_count then
			found_count = count
			found_group = group
		end
	end
	return found_group
end

function PriorityToggle:Toggle(group)
	local old = self.Value == group and group or 0
	if self.Group then
		old = self:GetGroupValue(group) > 0 and group or 0
		if old == 0 and self:GetGroupValue(0) == 0 and self:GetGroupValue(-group) > 0 then
			old = -group
		end
	end
	self:SetValue(old == group and 0 or group, old)
end

function PriorityToggle:Cycle()
	local old = self.Value
	if self.Group then
		old = self:GetLowestGroup()
	end

	local value = old + 1
	if value > 1 then
		value = -1
	end
	self:SetValue(value, old)
end

function PriorityToggle:SetGroupValues(values)
	self.group_values = values
	self.Value = self:GetHighestGroup()
	self:UpdateButtons()
end

function PriorityToggle:SetValue(value, from)
	if self.Value ~= value or self.Group then
		self.Value = value
		self:OnValueChanged(value, from)
		self:UpdateButtons()
	end
end

function PriorityToggle:SetGroup(group)
	if self.Group ~= group then
		self.Group = group
		self:UpdateButtons()
	end
end

function PriorityToggle:OnValueChanged(value, old)
end

function PriorityToggle:OnShortcut(shortcut, source)
	if (shortcut == "DPadRight" or shortcut == "LeftThumbRight" or shortcut == "+" or shortcut == "Numpad +" or shortcut == "Right") and self.idPositive:GetEnabled() then
		self.idPositive:Press()
		return "break"
	elseif (shortcut == "DPadLeft" or shortcut == "LeftThumbLeft" or shortcut == "-" or shortcut == "Numpad -" or shortcut == "Left") and self.idNegative:GetEnabled() then
		self.idNegative:Press()
		return "break"
	elseif shortcut == "Space" then
		self:Cycle()
		return "break"
	end
end
