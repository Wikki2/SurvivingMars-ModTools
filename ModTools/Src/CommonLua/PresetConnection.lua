-- PresetConnection allows defining property values between each two instances (from A to B) of a Preset (in a sparse graph).
-- PresetConnection uses its .group property to store the "from" preset and its .id property to store the "to" preset.
-- Properties that have "reciprocal = true" will be kept in sync between the two reciprocal connections (from A to B and from B to A).
-- By default, "in sync" means "with the same value" but that can be changed by overloading :GetReciprocalValue(prop_id, prop_meta).

DefineClass.PresetConnection = {
	__parents = { "Preset" },
	properties = {
		CopyPropertyMeta(Preset, "Group", { name = "From", }),
		CopyPropertyMeta(Preset, "Id", { name = "To", buttons = { { name = "Open Editor", icon = "CommonAssets/UI/Ged/explorer.tga", func = "EditToPreset" }}}),
	},
	NoInstances = true,
	FilterClass = "PresetConnectionFilter",
}

function PresetConnection:GetIdChoiceItems()
	return PresetsCombo(self.PresetGroupPreset)()
end

function PresetConnection:CreateNameFromEditorName()
end

function PresetConnection:GetConnectPresetMap()
	assert(not self.GlobalMap)
	local preset_class = g_Classes[self.PresetGroupPreset]
	local map = preset_class and preset_class.GlobalMap
	map = map and _G[map]
	assert(map)
	return map
end

function PresetConnection:GetFromToPresets()
	local map = self:GetConnectPresetMap()
	return map and map[self.group], map and map[self.id]
end

function PresetConnection:GetConnection(from_id, to_id)
	local presets = Presets[self.PresetClass or self.class]
	local conn_group = presets and presets[from_id]
	local conn = conn_group and conn_group[to_id]
	return conn
end

function PresetConnection:GetReciprocalConnection()
	return self:GetConnection(self.id, self.group)
end

function PresetConnection:GetReciprocalValue(prop_id, prop_meta)
	return self:GetProperty(prop_id)
end

function PresetConnection:SyncProperties(reciprocal_connection)
	for _, prop_meta in ipairs(reciprocal_connection and self:HasReciprocalProps() and self:GetProperties()) do
		if prop_meta.reciprocal then
			local prop_id = prop_meta.id
			self:SetProperty(prop_id, reciprocal_connection:GetReciprocalValue(prop_id))
		end
	end
end

function PresetConnection:IsSync()
	if not self:HasReciprocalProps() then
		return true
	end
	local connection = self:GetReciprocalConnection()
	if not connection then return end
	for _, prop_meta in ipairs(self:GetProperties()) do
		if prop_meta.reciprocal then
			local prop_id = prop_meta.id
			if connection:GetProperty(prop_id) ~= self:GetReciprocalValue(prop_id, prop_meta) then
				return false
			end
			assert(connection:GetReciprocalValue(prop_id, prop_meta) == self:GetProperty(prop_id))
		end
	end
	return true
end

local HasReciprocalPropsByClass = {}
function PresetConnection:HasReciprocalProps()
	local res = HasReciprocalPropsByClass[self.class]
	if res == nil then
		res = false
		for _, prop_meta in ipairs(self:GetProperties()) do
			res = res or prop_meta.reciprocal
		end
		HasReciprocalPropsByClass[self.class] = res
	end
	return res
end

function PresetConnection:OnEditorSetProperty(prop_id, old_value, ged, multi)
	if self:HasReciprocalProps() and self.group ~= "Default" and self.id ~= "" then
		local reciprocal_connection = self:GetReciprocalConnection()
		if not reciprocal_connection then
			local from, to = self:GetFromToPresets()
			if not from or not to then return end
			reciprocal_connection = g_Classes[self.class]:new{
				id = self.group,
				group = self.id,
			}
			reciprocal_connection:Register()
			reciprocal_connection:MarkDirty()
		end	
		reciprocal_connection:SyncProperties(self)
	end
end

function PresetConnection:EditToPreset()
	local map = self:GetConnectPresetMap()
	local preset = map and map[self.id]
	if preset then
		preset:OpenEditor()
	end
end

function PresetConnection:GetError()
	if not self:IsSync() then
		return "Reciprocal connection is missing or its properties are not in sync."
	end
end


----- PresetConnectionFilter

DefineClass.PresetConnectionFilter = {
	__parents = { "GedFilter", },
	properties = {
		{ id = "preset", name = "Connections of", 
			editor = "preset_id", default = "", preset_class = function(obj) 
				local class = g_Classes[obj.ged.context.PresetClass]
				return class and class.PresetGroupPreset
			end, },
	},
}

function PresetConnectionFilter:FilterObject(obj)
	local preset_id = self.preset or ""
	return preset_id == "" or obj.group == preset_id or obj.id == preset_id
end