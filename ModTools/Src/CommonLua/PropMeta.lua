DefineClass.PropMeta = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "category", name = "Category", editor = "combo", items = function() return GetCategoryItems() end, default = false, },
		{ id = "id", name = "Id", editor = "text", default = "", validate = function(self, value) return ValidateIdentifier(self, value) end },
		{ id = "name", name = "Name", editor = "text", default = false },
		{ id = "help", name = "Help", editor = "text", lines = 1, max_lines = 3, default = false },
	},
	StoreAsTable = true,
	default = false,
	validate = false,
	context = false,
	gender = false,
	os_path = false,
	translate_in_ged = false,
	EditorView = Untranslated("<id>: <editor>")
}

function PropMeta:GetError()
	if self.id == "" then
		return "Id required."
	end
end

local function param_args(t, index)
	index = index or 1
	local param = t and t[index]
	if not param then return end
	return param.id == "" and "_" or param.id, param_args(t, index + 1)
end

function PropMetaListAsParams(list)
	return string.concat(", ", param_args(list))
end


DefineClass.PropMetaBool = {
	__parents = { "PropMeta" },
	properties = {
		{ id = "default", name = "Default", editor = "bool", default = false, },
	},
	editor = "bool",
	EditorName = Untranslated("Bool"),
}

DefineClass.PropMetaNumber = {
	__parents = { "PropMeta" },
	properties = {
		{ id = "scale", name = "Scale", editor = "combo", default = 1, items = ScalesCombo },
		{ id = "slider", name = "Slider", editor = "bool", default = false, },
		{ id = "step", name = "Step", editor = "number", default = 1, scale = function(obj) return obj.scale end, },
		{ id = "min", name = "Min", editor = "number", default = min_int64, scale = function(obj) return obj.scale end, },
		{ id = "max", name = "Max", editor = "number", default = max_int64, scale = function(obj) return obj.scale end, },
		{ id = "default", name = "Default", editor = "number", default = 0, scale = function(obj) return obj.scale end, },
	},
	editor = "number",
	EditorName = Untranslated("Number"),
}

DefineClass.PropMetaText = {
	__parents = { "PropMeta" },
	properties = {
		{ id = "translate", name = "Translate", editor = "bool", default = false, },
		{ id = "default", name = "Default", editor = "text", default = "", translate = function(obj) return self.translate end, },
	},
	editor = "text",
	EditorName = Untranslated("Text"),
}

DefineClass.PropMetaPoint = {
	__parents = { "PropMeta" },
	editor = "point",
	default = point(0, 0),
	EditorName = Untranslated("Point"),
}

DefineClass.PropMetaPresetIdBase = {
	__parents = { "PropMeta" },
	properties = {
		{ category = "PresetId", id = "preset_class", name = "Preset class", editor = "class", default = "",
			base_class = "Preset", filter = function(name, class)
				return class.AppearInPresetId and class.class == (class.PresetClass or class.class)
			end,
		},
		{ category = "PresetId", id = "preset_group", name = "Preset group", editor = "choice", default = "",
			help = "Restricts the choice to the specified group of the preset class.",
			items = function(self)
				local class = g_Classes[self.preset_class]
				local preset_class = class.PresetClass or self.preset_class
				return class and PresetGroupsCombo(preset_class) or empty_table
			end,
			no_edit = function(self) -- disable group restriction for classes with uneditable "Group" property
				local class = g_Classes[self.preset_class]
				return not class or IsPresetWithConstantGroup(class)
			end, },
	},
}

DefineClass.PropMetaPresetId = {
	__parents = { "PropMetaPresetIdBase" },
	properties = {
		{ id = "default", name = "Default", editor = "preset_id", default = "", preset_class = function(self) return self.preset_class end, preset_group = function(self) return self.preset_group end, },
	},
	editor = "preset_id",
	EditorName = Untranslated("Preset id"),
	EditorView = Untranslated("<id>: Preset '<preset_class>'")
}

DefineClass.PropMetaPresetIdList = {
	__parents = { "PropMetaPresetIdBase" },
	properties = {
		{ id = "default", name = "Default", editor = "preset_id_list", default = false, preset_class = function(self) return self.preset_class end, preset_group = function(self) return self.preset_group end, },
	},
	editor = "preset_id_list",
	EditorName = Untranslated("Preset id list"),
	EditorView = Untranslated("<id>: Preset list '<preset_class>'")
}

DefineClass.PropMetaFuncBase = {
	__parents = { "PropMeta" },
	properties = {
		{ id = "params", name = "Params", editor = "text", default = "", },
	},
	default = empty_func,
}

DefineClass.PropMetaFunc = {
	__parents = { "PropMetaFuncBase" },
	editor = "func",
	EditorName = Untranslated("Function"),
}

DefineClass.PropMetaExpression = {
	__parents = { "PropMetaFuncBase" },
	editor = "expression",
	EditorName = Untranslated("Expression"),
}