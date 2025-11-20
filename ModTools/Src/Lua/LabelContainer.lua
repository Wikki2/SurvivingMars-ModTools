DefineClass.LabelContainer = {
	__parents = { "InitDone" },
	labels = false,
	label_modifiers = false,
}

function LabelContainer:Init()
	self.labels = {}
	self.label_modifiers = {}
end

function LabelContainer.Copy(self, other)
	self.labels = table.raw_copy(other.labels, 2)
	self.label_modifiers = table.raw_copy(other.label_modifiers, 2)
end

function LabelContainer:InitEmptyLabel(label)
	self.labels[label] = self.labels[label] or {}
end

function LabelContainer:ApplyLabel(label, obj, add)
	if not obj or not label or label == "" then return end
	if add then
		return self:AddToLabel(label, obj)
	else
		return self:RemoveFromLabel(label, obj)
	end
end

function LabelContainer:AddToLabel(label, obj)
	if not label or not obj then return end
	--print("AddToLabel", label, obj.class)
	local label_list = self.labels[label]
	if label_list then
		if not table.find(label_list, obj) then
			--insert into label
			label_list[#label_list + 1] = obj
		else
			--obj already in label
			--exit so we don't modify properties multiple times
			return
		end
	else
		label_list = { obj }
		self.labels[label] = label_list
	end
	Msg("AddToLabel", label, obj)
	local modifiers = self.label_modifiers[label]
	if modifiers then
		for id, mod in pairs(modifiers) do
			obj:UpdateModifier("add", mod, mod.amount, mod.percent)
		end
	end
	return true
end

function LabelContainer:RemoveFromLabel(label, obj, leave_modifiers)
	if not label or not obj then return end
	--print("RemoveFromLabel", label, obj.class)
	local label_list = self.labels[label]
	if label_list and table.remove_entry(label_list, obj) then
		if not leave_modifiers then
			local modifiers = self.label_modifiers[label]
			if modifiers then
				for id, mod in pairs(modifiers) do
					obj:UpdateModifier("remove", mod, - mod.amount, - mod.percent)
				end
			end
		end
		Msg("RemoveFromLabel", label, obj)
		return true
	end
end

function LabelContainer:IsInLabel(label, obj)
	if label and obj and table.find(self.labels[label], obj) then
		return true
	end
	return false
end

function LabelContainer:IsInAnyLabel(labels, obj)
	if not labels or not obj then
	elseif type(labels) == "string" then
		if table.find(self.labels[labels], obj) then
			return labels
		end
	else
		for i = 1, #labels do
			local label = labels[i]
			if table.find(self.labels[label], obj) then
				return label 
			end
		end
	end
	return false
end

function LabelContainer:ForEachLabelObject(label, func, ...)
	if type(func) == "string" then
		for _, obj in ipairs(self.labels[label]) do
			obj[func](obj, ...)
		end
	else
		for _, obj in ipairs(self.labels[label]) do
			func(obj, ...)
		end
	end
end

local function UpdateModWithoutCheck(obj, ...) 
	return obj:UpdateModifier(...) 
end

local function UpdateModWithCheck(obj, action, mod, ...)
	if obj:HasMember(mod.prop) then
		return obj:UpdateModifier(action, mod, ...)
	end
end

function LabelContainer:SetLabelModifier(label, id, modifier, check_if_prop_exists)
	local f = check_if_prop_exists and UpdateModWithCheck or UpdateModWithoutCheck

	self.label_modifiers[label] = self.label_modifiers[label] or {}
	local modifiers = self.label_modifiers[label]
	local old_mod = modifiers[id]

	local labels = self.labels[label]
	if old_mod and labels then
		for _, obj in ipairs(labels) do
			f(obj, "remove", old_mod, - old_mod.amount, - old_mod.percent)
		end
	end
	modifiers[id] = modifier or nil
	if modifier and labels then
		for _, obj in ipairs(labels) do
			f(obj, "add", modifier, modifier.amount, modifier.percent)
		end
	end
end

function LabelContainer:UpdateFilteredLabel(label, filtered_label, filter)
	local labels = self.labels
	local inv_label = labels[label] and table.invert(labels[label])
	local inv_filtered = labels[filtered_label] and table.invert(labels[filtered_label])
	local to_add, to_remove
	for _, obj in ipairs(labels[label]) do
		if inv_filtered and inv_filtered[obj] then
			if not filter(obj) then
				to_remove = to_remove or {}
				to_remove[obj] = true
			end
		else
			if filter(obj) then
				to_add = to_add or {}
				to_add[obj] = true
			end
		end
	end
	if inv_label then
		for _, obj in ipairs(labels[filtered_label]) do
			if not inv_label[obj] then
				to_remove = to_remove or {}
				to_remove[obj] = true
			end
		end
	end
	for obj in pairs(to_remove) do
		self:RemoveFromLabel(filtered_label, obj)
	end
	for obj in pairs(to_add) do
		self:AddToLabel(filtered_label, obj)
	end
end

if Platform.developer then
	function DbgTestLabelAccess(label, container)
		container = container or UICity
		local labels = container.labels
		container.labels = setmetatable({}, {
			__index = function(_, name)
				assert(name ~= label)
				return labels[name]
			end,
			__newindex = function(_, name, new_label)
				labels[name] = new_label
			end,
		})
	end
end
