----- functions used in property metadata that need to be loaded early


-- PresetWithTags.lua

function PresetTagsCombo(preset_class)
	return function(obj, prop_meta, validate_fn)
		local class = g_Classes[preset_class]
		if class then
			return class:GetTagsCombo(validate_fn) -- return all values, as the validate function is returned second
		end
	end
end

function PresetsWithTagCombo(preset_class, default_tag, tag_member)
	return function(obj)
		local tag = tag_member and obj[tag_member] or default_tag
		return GetPresetsWithTag(preset_class, tag)
	end
end

function ModifyPropertyMeta(class, prop_id, values)
	assert(type(class) == "table")
	local prop_meta = table.find_value(class.properties, "id", prop_id)
	assert(prop_meta)
	for key, value in pairs(values) do
		prop_meta[key] = value
	end
end

function CopyPropertyMeta(class, prop_id, values)
	assert(type(class) == "table")
	local prop_meta = table.find_value(class.properties, "id", prop_id)
	assert(prop_meta)
	values = values or {}
	for key, value in pairs(prop_meta) do
		if values[key] == nil then
			values[key] = value
		end
	end
	return values
end
