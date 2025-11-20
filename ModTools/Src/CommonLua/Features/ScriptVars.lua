DefineClass.ScriptVarsObject = {
	__parents = { "PropertyObject" },
}

DefineClass.VarPreset = {
	__parents = { "Preset" },
	properties = {
		CopyPropertyMeta(Preset, "Group", { items = function(self)
				local list = ClassDescendantsList("ScriptVarsObject")
				table.insert(list, 1, "Global vars")
				return list
			end, 
			default = "Global vars" }),
		{ id = "init_value", name = "Initial value", editor = function(self) return self.var_type end, default = false, },
		{ id = "init_expression", name = "InitialValue", editor = "expression", default = function (self, object) return self.init_value end, params = "self, object", },
	},
	group = "Global vars",
	var_type = false,
	NoInstances = true,
	PresetClass = "VarPreset",
	EditorMenubar = "Scripting",
	EditorMenubarName = "Script variables",
}

DefineClass.VarBool = {
	__parents = { "VarPreset" },
	var_type = "bool",
	EditorName = "Var Bool",
}

DefineClass.VarNumber = {
	__parents = { "VarPreset" },
	var_type = "number",
	init_value = 0,
	EditorName = "Var Number",
}

DefineClass.VarObject = {
	__parents = { "VarPreset" },
	properties = {
		{ id = "init_value", },
		-- { id = "object_class", name = "Object Class", editor = "choice", default = "ScriptVarsObject", items = ClassDescendantsCombo("PropertyObject") }
	},
	var_type = "object",
	EditorName = "Var Object",
}


----- globals

local obj_vars_meta = {
	__index = function(obj_vars, var)
		assert(var == "class", "Access of an undefined var " .. tostring(var))
	end,
	__newindex = function(obj_vars, var)
		assert(false, "Access of an undefined var " .. tostring(var))
	end,
}

local vars_meta = {
	__name = "vars_meta",
	__mode = "k",
	__index = function(vars, obj)
		if obj == "class" then return end
		local obj_vars = {}
		InitScriptVars(obj, obj_vars)
		rawset(vars, obj, obj_vars)
		return setmetatable(obj_vars, obj_vars_meta)
	end,
	__newindex = function(vars, obj, value)
		assert(false, "ScriptVars table should not be modified directly")
	end,
}

GameVar("ScriptVars", 
	{ class = false }, -- to avoid auto-creation of script var associated with the "class" string when the debugger attempts to access ScriptVars.class
	vars_meta)

function UpdateVars()
	for obj, obj_vars in pairs(ScriptVars) do
		if obj_vars then
			InitScriptVars(obj, obj_vars)
		end
	end
end

OnMsg.DataLoaded = UpdateVars
OnMsg.PostLoadGame = UpdateVars

local function InitGroupVars(group, obj, obj_vars)
	for _, preset in ipairs(group) do
		local id = preset.id
		-- use rawget and rawset to make sure new vars are initialized correctly on load game after obj_vars_meta has been set as a metatable
		if (id == "" or group[id] == preset) and not preset.Obsolete and rawget(obj_vars, id) == nil then
			rawset(obj_vars, id, preset:init_expression(obj))
		end
	end
end

function InitScriptVars(obj, obj_vars)
	if not obj then -- global vars
		local group = Presets.VarPreset["Global vars"]
		InitGroupVars(group, obj, obj_vars)
	else
		assert(IsKindOf(obj, "PropertyObject"))
		for index, group in ipairs(Presets.VarPreset) do
			local class = group[1] and group[1].group
			if class and class ~= "Global vars" and obj:IsKindOf(class) then
				InitGroupVars(group, obj, obj_vars)
			end
		end
	end
end

local function GetGroupVarsList(list, group, var_type)
	for _, preset in ipairs(group) do
		local id = preset.id
		if (id == "" or group[id] == preset) and not preset.Obsolete and (not var_type or var_type == preset.var_type) then
			list[#list + 1] = id
		end
	end
end

function GetScriptVarsList(obj_class, var_type)
	if type(obj_class) == "string" then obj_class = g_Classes[obj_class] end
	local list = {}
	if not obj_class then
		GetGroupVarsList(list, Presets.VarPreset["Global vars"], var_type)
	else
		for index, group in ipairs(Presets.VarPreset) do
			local class = group[1] and group[1].group
			if class and class ~= "Global vars" and obj_class:IsKindOf(class) then
				GetGroupVarsList(list, group, var_type)
			end
		end
	end
	return list
end


----- Scripting

DefineClass.ScriptVarValue = {
	__parents = { "ScriptValue", "ScriptObjectClassParam", },

	properties = {
		{ id = "Var", name = "Variable", 
			editor = "combo", default = "", items = function (self) return GetScriptVarsList(self.BaseClass, self.PropEditor) end, },
	},
	Params = "VarObject:any?",
	Param1Help = "The object from which to get the script variable value; skip to get the value of a global one.",
	PropEditor = false,
	ObjectBaseClass = "ScriptVarsObject",
	EditorName = "Script variable value",
	EditorSubmenu = "Values",
	CodeTemplate = "ScriptVars[$self.Param1 or false].$self.Var",
}

function ScriptVarValue:GetEditorView()
	return self.Param1 and
		string.format("Value of %s in %s", self.Var, self:GetView(self.Param1)) or
		string.format("Value of %s global variable", self.Var)
end

DefineClass.ScriptSetVar = {
	__parents = { "ScriptObjectClassParam", },

	properties = {
		{ id = "Var", name = "Variable", 
			editor = "combo", default = "", items = function (self) return GetScriptVarsList(self.BaseClass, self.PropEditor) end, },
	},
	Params = "VarObject:any?, VarValue:any",
	Param1Help = "The object in which to set the script variable; skip to set the value of a global one.",
	PropEditor = false,
	ObjectBaseClass = "ScriptVarsObject",
	EditorName = "Set script variable value",
	EditorSubmenu = "Effects",
	EditorView = Untranslated("<GetView(Param1,'global')>.<Var> = <Param2View>"),
	CodeTemplate = "ScriptVars[$self.Param1 or false].$self.Var = $self.Param2",
}

function ScriptSetVar:GetEditorView()
	return self.Param1 and
		string.format("Set %s variable in %s = %s", self.Var, self:GetView(self.Param1), self:GetView(self.Param2)) or
		string.format("Set %s global variable = %s", self.Var, self:GetView(self.Param1))
end
