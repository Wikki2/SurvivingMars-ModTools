----- KeyValuePair

DefineClass.KeyValuePair = {
	__parents = { "PropertyObject", },

	properties = {
		{ id = "name", name = "Name", editor = "text", default = "", },
		{ id = "type", name = "Type", editor = "choice", default = "bool", items = { "bool", "text", "number", }, },
		{ id = "value", name = "Value", default = true, editor = function(self) return self:Gettype() end, translate = false },
	},
	StoreAsTable = true,
}

function KeyValuePair:Gettype()
	local t = type(self.value)
	if t == "string" then
		return "text"
	elseif t == "number" then
		return "number"
	end
	return "bool"
end

function KeyValuePair:Settype(t)
	if t == "text" then
		self.value = ""
	elseif t == "number" then
		self.value = 0
	else
		self.value = true
	end
end

function KeyValuePair:GetEditorView()
	if self.value ~= true then
		return Untranslated(string.format("%s = %s", self.name, tostring(self.value)))
	else
		return Untranslated(self.name)
	end
end

function ApplyKeyValueList(list, params)
	params = params or {}
	for _, param in ipairs(list) do
		params[param.name] = param.value
	end
	return params
end
