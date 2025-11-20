-- Automatically decorate 'number' properties with the button for picking a StoryBit param, support for ResolveValue

DefineClass.StoryBitsParamSupport = {
	__parents = { "PropertyObject" },
}

function StoryBitsParamSupport:ResolveValue(key, context)
	local value = PropertyObject.ResolveValue(self, key)
	if context and context:HasMember("ResolveParam") then
		return context:ResolveParam(value)
	end
	return value
end

function StoryBitsParamSupport:CreateInstance(storybit_state, class, ged)
	local obj = PropertyObject.Clone(self, class)
	for _, prop in ipairs(obj:GetProperties()) do
		if prop.editor == "number" then
			obj[prop.id] = StoryBit_ResolveParam(StoryBits[storybit_state.id], obj[prop.id], ged)
		end
	end
	return obj
end

function StoryBit_ResolveParam(root, value, ged)
	if type(value) == "string" then
		local param = value
		if value:starts_with("<") and value:ends_with(">") then
			param = value:sub(2, -2)
		end
		for _, item in ipairs(root) do
			if item:IsKindOf("StoryBitParam") and item.Name == param then
				return item.Value
			end
		end
		for _, item in ipairs(root.Parameters) do
			if item:IsKindOf("StoryBitParam") and item.Name == param then
				return item.Value
			end
		end
	end
	return value
end
