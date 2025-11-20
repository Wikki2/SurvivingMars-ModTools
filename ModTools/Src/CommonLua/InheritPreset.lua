DefineClass.InheritPreset = {
	__parents = { "Preset" },
	
	properties = {
		{ category = "Preset", id = "__inherit_from", name = "Inherit from", editor = "preset_id", default = "",
			preset_class = function(self) return self.PresetClass or self.class end,
			preset_group = function(self) return self.InheritFromGroup end,
		}
	},
	InheritFromGroup = false,
	NoInstances = true,
}

function InheritPreset:PostLoadPresets(presets)
	for _, group in ipairs(presets) do
		for _, preset in ipairs(group) do
			preset:SetInheritPreset()
		end
	end
	Preset.PostLoadPresets(self, presets)
end

function InheritPreset:OnAfterEditorNew(...)
	self:SetInheritPreset()
end

function InheritPreset:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "__inherit_from" then
		local type = type
		local prop_eval = prop_eval
		-- reset default table values so they can be inherited
		-- IsDefaultPropertyValue() considers the values from the old inherited preset since self:SetInheritPreset() has not being called yet
		for _, prop_meta in ipairs(self:GetProperties()) do
			local prop_id = prop_meta.id
			local value = self:GetProperty(prop_id)
			if type(value) == "table" 
			and (prop_meta.read_only == nil or not prop_eval(prop_meta.read_only, self, prop_meta)) 
			and self:IsDefaultPropertyValue(prop_id, prop_meta, value) then
				self:SetProperty(prop_id, nil)
			end
		end
		self:SetInheritPreset()
		ObjModified(self)
	end
end

local rawget = rawget
local function GetParentPreset(preset, global_map, __inherit_from)
	__inherit_from = __inherit_from or preset.__inherit_from or ""
	if __inherit_from == "" or __inherit_from == preset.id then
		return
	end
	if global_map then
		return global_map and global_map[__inherit_from]
	else
		assert(preset.InheritFromGroup)
		local preset_class = preset.PresetClass or preset.class
		local presets = Presets[preset_class]
		presets = presets and presets[preset.InheritFromGroup] or empty_table
		return presets[__inherit_from]
	end
end

local function IsInLoop(preset, global_map)
	if preset.id == preset.__inherit_from then return true end
	local parent = GetParentPreset(preset, global_map)
	local trailing = preset
	local even
	while parent and parent ~= trailing and parent ~= preset do
		parent = GetParentPreset(parent, global_map)
		even = not even
		trailing = even and GetParentPreset(trailing, global_map) or trailing
	end
	return parent and parent == preset
end

function InheritPreset:SetInheritPreset()
	local class = g_Classes[self.class]
	local global_map = class.GlobalMap
	global_map = global_map and _G[global_map]
	local parent = GetParentPreset(self, global_map)
	if parent and not IsInLoop(parent, global_map) then
		parent.__index = parent
		setmetatable(self, parent)
	else
		setmetatable(self, class)
	end
end

function InheritPreset:GetDefaultPropertyValue(prop_id, prop_meta)
	if g_Classes[self.class] == self or prop_id == "Group" or prop_id == "Id" then
		return Preset.GetDefaultPropertyValue(self, prop_id, prop_meta)
	else
		local meta = getmetatable(self)
		return meta:GetProperty(prop_id, prop_meta)
	end
end

function InheritPreset:GetError()
	local global_map = g_Classes[self.class].GlobalMap
	global_map = global_map and _G[global_map]
	if IsInLoop(self, global_map) then
		return "This preset is part of an inheritance loop"
	end
end

function InheritPreset:GetEditorViewInherit() -- referenced from Preset.EditorView
	return self.__inherit_from ~= "" and string.format("<color 128 128 128> (from %s)</color>", self.__inherit_from) or ""
end
