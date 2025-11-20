function ScriptVarsCombo(obj, prop_meta)
	return obj:ScriptVarsCombo(prop_meta)
end


----- General statements - code, local, return, break, etc.

DefineClass.ScriptCode = {
	__parents = { "ScriptBlock" },
	properties = {
		{ id = "Code", editor = "func", default = false, params = ResolveParentParams("") },
		{ id = "CustomView", name = "Editor View", editor = "text", default = "", help = "Alternative editor view" },
	},
	EditorName = "Code",
	EditorSubmenu = "Scripting",
}

function ScriptCode:GetEditorView()
	local editor_view = self.CustomView ~= "" and self.CustomView or GetFuncBody(self.Code) or ""
	return editor_view == "" and "<code>" or editor_view
end

function ScriptCode:GenerateCode(pstr, indent)
	pstr:append(GetFuncBody(self.Code, indent), "\n")
end

local ScriptValueTypes
function ScriptValueTypesCombo()
	if not ScriptValueTypes then
		ScriptValueTypes = {""}
		table.iappend(ScriptValueTypes, SimpleTypes)
		table.iappend(ScriptValueTypes, UserDataTypes)
		table.iappend(ScriptValueTypes, TableTypes)
		table.insert(ScriptValueTypes, "")
		local class_list = table.keys(g_Classes, true)
		table.iappend(ScriptValueTypes, class_list)
	end
	return ScriptValueTypes
end

DefineClass.ScriptLocal = {
	__parents = { "ScriptBlock" },
	properties = {
		{ id = "Name", name = "Variable name", editor = "text", default = "", validate = function(self, value) return ValidateIdentifier(self, value) end },
		{ id = "Value", editor = "nested_obj", default = false, base_class = "ScriptValue", auto_expand = true, },
		{ id = "NewType", name = "Change type", editor = "combo", default = "", items = ScriptValueTypesCombo },
	},
	EditorName = "Define local variable",
	EditorSubmenu = "Scripting",
}

function ScriptLocal:GenerateCode(pstr, indent)
	if self.Name == "" then return end
	
	pstr:append(indent, "local ", self.Name)
	if self.Value then
		pstr:append(" = ")
		self:GenerateParamCode(pstr, self.Value)
	end
	pstr:append("\n")
end

function ScriptLocal:GatherVars(vars)
	local stype = (self.NewType or "") ~= "" and self.NewType or InferTypeOfScriptValue(self.Value)
	vars[self.Name] = stype
end

function ScriptLocal:GetEditorView()
	if not self.Value then
		return string.format("<style GedName>local</style> %s", self.Name)
	elseif (self.NewType or "") ~= "" then
		return string.format("<style GedName>local</style> %s = %s <style GedName>as</style> <style GedHighlight>%s</style>", self.Name, self:GetView(self.Value), self.NewType)
	end
	return string.format("<style GedName>local</style> %s = %s", self.Name, self:GetView(self.Value))
end


DefineClass.ScriptReturn = {
	__parents = { "ScriptSimpleStatement" },
	EditorName = "Return value(s)",
	EditorSubmenu = "Scripting",
	EditorView = Untranslated("<style GedName>return</style><GetParamsView()>"),
	Params = "Value1:any?, Value2:any?, Value3:any?",
	ReturnTypes = "any?",
	
	err = false
}

function ScriptReturn:IsReturnStatement()
	return true
end

function ScriptReturn:GatherCleanupForSave(restore_data)
	restore_data = restore_data or {}
	restore_data[#restore_data + 1] = { obj = self, key = "ReturnTypes" }
	restore_data[#restore_data + 1] = { obj = self, key = "err" }
	return restore_data
end

function ScriptReturn:OnBeforeGenerateProperties()
	local in_program = GetParentTableOfKindNoCheck(self, "ScriptProgram")
	if in_program and in_program.ReturnTypes ~= "" then
		local _, program_params = ParseReturnTypeList(in_program.ReturnTypes)
		local return_types_needed = {}
		for i, param in ipairs(program_params) do
			return_types_needed[#return_types_needed + 1] = string.format("Param%d:%s", i, param:GetFullTypeName())
		end
		local string_param_list = #return_types_needed > 0 and table.concat(return_types_needed, ", ") or "Param1:any?"
		self.Params = string_param_list
	end
end

function ScriptReturn:UpdateReturnTypes()
	local value = self.Param1
	local vars_in_scope = self.VarsInScope and self:VarsInScope()
	self.ReturnTypes = InferTypeOfScriptValue(value, vars_in_scope)
	self:ResetPropertyCache()
end

function ScriptReturn:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "Param1" then
		self:UpdateReturnTypes()
	end
end

function ScriptReturn:GenerateCode(pstr, indent)
	self:UpdateReturnTypes()
	
	local err = false
	local in_program = GetParentTableOfKindNoCheck(self, "ScriptProgram")
	if in_program and in_program.ReturnTypes ~= "" then
		local _, program_params = ParseReturnTypeList(in_program.ReturnTypes)
		local _, my_returns = ParseReturnTypeList(self.ReturnTypes)
		
		local return_needs_cast = {}
		for i, program_return in ipairs(program_params) do
			local my_return_match = my_returns[i]
			local assign, cast_template = ParamTypeCanBeAssignedTo(program_return, my_return_match)
			if not assign then
				err = err or string.format("Return value of type '%s' is not assignable to the script return type '%s'", self.ReturnTypes, in_program.ReturnTypes)
			end
			return_needs_cast[i] = cast_template
			if cast_template then
				pstr:append(indent)
				pstr:appendf("local return_val_%d = ", i)
				
				local param_member = string.format("Param%d", i)
				local param_value = self[param_member] or "false"
				self:GenerateParamCode(pstr, param_value)
				
				pstr:append("\n")
			end
		end
		
		pstr:append(indent, "return ")
		for i, program_return in ipairs(program_params) do
			if i ~= 1 then pstr:append(", ") end
		
			local param_member = string.format("Param%d", i)
			local param_value = self[param_member] or "false"
			
			local cast_template = return_needs_cast[i]
			if cast_template then
				local return_var = string.format("return_val_%d", i)
				local cast_value = cast_template:gsub("$Param", return_var)
				pstr:append(cast_value)
			else
				self:GenerateParamCode(pstr, param_value)
			end
		end
		pstr:append("\n")
	else
		pstr:append(indent, "return")
		self:GenerateParamsList(pstr, " ")
		pstr:append("\n")
	end
	self.err = err
end

function ScriptReturn:GetError()
	return self.err
end

----- Compound statements (e.g. if-then-else)

-- All elements of a compound statements are selected at once, so it can't be partially moved or deleted in Ged
DefineClass.ScriptCompoundStatementElement = {
	__parents = { "ScriptBlock" },
}

function ScriptCompoundStatementElement:FindMainBlock()
	local parent = GetParentTableOfKind(self, "ScriptBlock")
	local idx = table.find(parent, self)
	if not idx then return end
	while idx > 0 and not IsKindOf(parent[idx], "ScriptCompoundStatement") do
		idx = idx - 1
	end
	return parent, idx
end

function ScriptCompoundStatementElement:OnEditorSelect(selected, ged)
	local parent, idx = self:FindMainBlock()
	if parent then
		ged:SelectSiblingsInFocusedPanel(parent[idx]:GetCompleteSelection{ idx }, selected)
	end
end

function ScriptCompoundStatementElement:GetContainerAddNewButtonMode()
	-- only the last compound statement element allows adding siblings
	local parent, idx = self:FindMainBlock()
	local my_idx = table.find(parent, self)
	return my_idx == idx + parent[idx]:GetExtraStatementCount() and "floating_combined" or "floating"
end


DefineClass.ScriptCompoundStatement = {
	__parents = { "ScriptCompoundStatementElement" },
	ExtraStatementClass = "",
}

function ScriptCompoundStatement:GetCompleteSelection(selection)
	local idx = selection[#selection]
	for i = idx + 1, idx + self:GetExtraStatementCount() do
		selection[#selection + 1] = i
	end
	return selection
end

function ScriptCompoundStatement:OnAfterEditorNew(parent, ged, is_paste)
	if not is_paste then
		local parent = GetParentTableOfKind(self, "ScriptBlock")
		local idx = table.find(parent, self)
		if not IsKindOf(parent[idx + 1], self.ExtraStatementClass) then -- TODO: Undo issue, this check doesn't work because the 'then' is not yet restored
			table.insert(parent, idx + 1, g_Classes[self.ExtraStatementClass]:new())
			UpdateParentTable(parent[idx + 1], parent)
		end
	end
end

function ScriptCompoundStatement:GetExtraStatementCount()
	return 1
end


----- If-then-else

DefineClass.ScriptIf = {
	__parents = { "ScriptCompoundStatement" },
	properties = {
		{ id = "HasElse", name = "Has else", editor = "bool", default = false, },
	},
	ContainerClass = "ScriptValue",
	ContainerClassReturnTypes = "bool",
	ExtraStatementClass = "ScriptThen",
	
	EditorView = Untranslated("<style GedName>if</style>"),
	EditorName = "if-then-else",
	EditorSubmenu = "Scripting",
	
	else_backup = false,
}

function ScriptIf:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "HasElse" then
		local parent, idx = self:FindMainBlock()
		if self.HasElse then
			table.insert(parent, idx + 2, self.else_backup or ScriptElse:new())
			UpdateParentTable(parent[idx + 2], parent)
		else
			self.else_backup = table.remove(parent, idx + 2)
		end
		
		local selected_path, nodes = unpack_params(ged.last_app_state.root.selection)
		ged:SetSelection("root", selected_path, self:GetCompleteSelection{ nodes[1] }, false, "restoring_state")
		ObjModified(self)
	end
end

function ScriptIf:GetExtraStatementCount()
	return self.HasElse and 2 or 1
end

function ScriptIf:GenerateCode(pstr, indent)
	pstr:append(indent, "if ")
	self:GenerateValueArrayCode(pstr, indent, " and ", "true")
end

DefineClass.ScriptThen = {
	__parents = { "ScriptCompoundStatementElement" },
	ContainerClass = "ScriptBlock",
	NoInstances = true,
	EditorView = Untranslated("<style GedName>then</style>"),
}

function ScriptThen:GenerateCode(pstr, indent)
	pstr:append(" then\n")
	ScriptCompoundStatementElement.GenerateCode(self, pstr, indent)
	local parent, index = self:FindMainBlock()
	if not parent[index].HasElse then
		pstr:append(indent, "end\n")
	end
end

DefineClass.ScriptElse = {
	__parents = { "ScriptCompoundStatementElement" },
	ContainerClass = "ScriptBlock",
	NoInstances = true,
	EditorView = Untranslated("<style GedName>else</style>"),
}

function ScriptElse:GenerateCode(pstr, indent)
	pstr:append(indent, "else\n")
	ScriptCompoundStatementElement.GenerateCode(self, pstr, indent)
	pstr:append(indent, "end\n")
end


----- Loops

DefineClass.ScriptForEach = {
	__parents = { "ScriptBlock" },
	properties = {
		{ id = "IPairs",     name = "Array", editor = "bool", default = true, },
		{ id = "CounterVar", name = "Store index in",    editor = "text", default = "i",     no_edit = function(self) return not self.IPairs end, },
		{ id = "ItemVar",    name = "Store value in",    editor = "text", default = "item",  no_edit = function(self) return not self.IPairs end, },
		{ id = "KeyVar",     name = "Store key in",      editor = "text", default = "key",   no_edit = function(self) return     self.IPairs end, },
		{ id = "ValueVar",   name = "Store value in",    editor = "text", default = "value", no_edit = function(self) return     self.IPairs end, },
		{ id = "Table", editor = "nested_obj", default = false, base_class = "ScriptValue", auto_expand = true },
	},
	ContainerClass = "ScriptBlock",
	EditorName = "for-each",
	EditorSubmenu = "Scripting"
}

function ScriptForEach:GetEditorView()
	if self.IPairs then
		return Untranslated("<keyword>for each</keyword> (<CounterVar>, <ItemVar>) <keyword>in the array</keyword> <GetView(Table)>")
	else
		return Untranslated("<keyword>for each</keyword> (<KeyVar>, <ValueVar>) <keyword>key/value in the table</keyword> <GetView(Table)>")
	end
end

function ScriptForEach:GenerateCode(pstr, indent)
	local key_var = self.IPairs and self.CounterVar or self.KeyVar
	local val_var = self.IPairs and self.ItemVar    or self.ValueVar
	local iterate = self.IPairs and "ipairs"        or "pairs"
	pstr:appendf("%sfor %s, %s in %s(", indent, key_var, val_var, iterate)
	self:GenerateParamCode(pstr, self.Table or "empty_table")
	pstr:append(") do\n")
	ScriptBlock.GenerateCode(self, pstr, indent)
	pstr:append(indent, "end\n")
end

function ScriptForEach:GatherVars(vars)
	local type_of_table = InferTypeOfScriptValue(self.Table)
	if self.IPairs then
		vars[self.CounterVar] = "number"
		vars[self.ItemVar] = GetTypeOfTypeArgument(type_of_table, 1) or "any"
	else
		vars[self.KeyVar] = GetTypeOfTypeArgument(type_of_table, 1) or "any"
		vars[self.ValueVar] = GetTypeOfTypeArgument(type_of_table, 2) or "any"
	end
end

function ScriptForEach:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "IPairs" then
		self.KeyVar = nil
		self.ValueVar = nil
		self.CounterVar = nil
		self.ItemVar = nil
	end
end


DefineClass.ScriptLoop = {
	__parents = { "ScriptBlock" },
	properties = {
		{ id = "CounterVar", name = "Store index in", editor = "text", default = "i", },
		{ id = "StartIndex", name = "Start index", editor = "expression", params = "", default = function() return 1 end, },
		{ id = "EndIndex", name = "End index",     editor = "expression", params = "", default = function() return 1 end, },
		{ id = "Step",                             editor = "expression", params = "", default = function() return 1 end, },
	},
	ContainerClass = "ScriptBlock",
	EditorName = "for",
	EditorSubmenu = "Scripting",
}

function ScriptLoop:GenerateCode(pstr, indent)
	local startidx = GetExpressionBody(self.StartIndex)
	local endidx = GetExpressionBody(self.EndIndex)
	local step = GetExpressionBody(self.Step)
	if step == "1" or step == "" then
		pstr:appendf("%sfor %s = %s, %s do\n", indent, self.CounterVar, startidx ~= "" and startidx or "1", endidx)
	else
		pstr:appendf("%sfor %s = %s, %s, %s do\n", indent, self.CounterVar, startidx, endidx, step)
	end
	ScriptBlock.GenerateCode(self, pstr, indent)
	pstr:append(indent, "end\n")
end

function ScriptLoop:GetEditorView()
	local startidx = GetExpressionBody(self.StartIndex)
	local endidx = GetExpressionBody(self.EndIndex)
	local step = GetExpressionBody(self.Step)
	return string.format("<style GedName>for</style> %s <style GedName>from</style> %s <style GedName>to</style> %s%s",
		self.CounterVar, startidx, endidx, step ~= "1" and " <style GedName>step</style> "..step or "")
end


DefineClass.ScriptBreak = {
	__parents = { "ScriptSimpleStatement" },
	EditorName = "break loop",
	EditorSubmenu = "Scripting",
	EditorView = Untranslated("<style GedName>break loop</style>"),
	CodeTemplate = "break",
}


DefineClass.ScriptPrint = {
	__parents = { "ScriptSimpleStatement" },
	Params = "Param1:any?, Param2:any?, Param3:any?",
	EditorName = "Print",
	EditorSubmenu = "Effects",
	EditorView = Untranslated("print(<opt(GetView(Param1),'','')><opt(GetView(Param2),', ','')><opt(GetView(Param3),', ','')>)"),
	CodeTemplate = "print($self.Param1, $self.Param2, $self.Param3)",
}


----- Values

DefineClass.ScriptExpression = {
	__parents = { "ScriptValue" },
	properties = {
		{ id = "ReturnTypes", editor = "text", translate = false, default = "any" },
		{ id = "Value", editor = "expression", default = empty_func, params = ResolveParentParams("") },
	},
	EditorName = "Expression",
	EditorSubmenu = "Values",
}

function ScriptExpression:GetEditorView()
	return self.Value ~= empty_func and GetExpressionBody(self.Value) or "nil"
end

function ScriptExpression:GenerateCode(pstr, indent)
	local value = self.Value ~= empty_func and GetExpressionBody(self.Value) or "nil"
	pstr:append(value)
end

function str_toluacode(pstr, str)
	if pstr then
		pstr:append(str)
		return pstr
	else
		return str
	end
end

function ScriptExpression:__toluacode(indent, pstr)
	if self.Value ~= empty_func then
		local value = GetExpressionBody(self.Value)
		if value == "true" then
			return str_toluacode(pstr, '"true"')
		elseif value == "false" then
			return str_toluacode(pstr, '"false"')
		elseif tostring(tonumber(value)) == value then
			local indent_str = string.rep("\t", indent or 0)
			return str_toluacode(pstr, string.format("PlaceObj('ScriptConstNumber', {\n%s\tValue = %s,\n%s})", indent_str, value, indent_str))
		elseif IsIdentifierName(value) then
			local vars = self:VarsInScope()
			if vars[value] then
				return str_toluacode(pstr, string.format('"%s"', value))
			end
		end
	end
	return ScriptValue.__toluacode(self, indent, pstr)
end




DefineClass.ScriptConst = {
	__parents = { "ScriptValue" },
	EditorSubmenu = "Constants",
	Documentation = "Returns a constant value",
	NoInstances = true,
}

function ScriptConst:GetEditorView()
	return ValueToLuaCode(self.Value)
end

function ScriptConst:GenerateCode(pstr, indent)
	pstr:appendv(self.Value)
end

function ScriptConst:InitFromPropMeta(prop_meta, obj)
	self.Value = prop_meta.default
end


DefineClass.ScriptConstBool = {
	__parents = { "ScriptConst" },
	properties = {
		{ id = "Value", name = "Value", editor = "bool", default = false, },
	},
	ReturnTypes = "bool",
	EditorName = "Bool",
	NoInstances = true,
}

function ScriptConstBool:__toluacode(indent, pstr, GetPropFunc, injected_props)
	if pstr then
		pstr:append(self.Value and '"true"' or '"false"')
		return pstr
	else
		return self.Value and '"true"' or '"false"'
	end
end

DefineClass.ScriptConstNumber = {
	__parents = { "ScriptConst" },
	properties = {
		{ id = "Scale", name = "Scale", editor = "choice", default = 1, items = ScalesCombo },
		{ id = "Value", name = "Value", editor = "number", default = 0, scale = function(self) return self:GetScale() end, },
	},
	ReturnTypes = "number",
	EditorName = "Number",
}

function ScriptConstNumber:GetScale()
	return self.Scale
end

function ScriptConstNumber:GetEditorView()
	return ViewNum(self.Value, self:GetScale())
end

function ScriptConstNumber:InitFromPropMeta(prop_meta, obj)
	self.Scale = prop_eval(prop_meta.scale, obj, prop_meta)
	self.Value = prop_meta.default
end


DefineClass.ScriptConstNumberParentScale = {
	__parents = { "ScriptConstNumber" },
	properties = {
		{ id = "Scale", editor = false },
	},
	NoInstances = true,
}

function ScriptConstNumberParentScale:GetScale()
	local parent = GetParentTable(self)
	return parent and parent.Scale
end

DefineClass.ScriptGetPercentOfNumber = {
	__parents = { "ScriptValue" },
	properties = {
		{ id = "Value", editor = "nested_obj", default = false, base_class = "ScriptValue", type_info = "int", },
		{ id = "Percent", editor = "number", default = 100, min = 1 },
	},
	EditorName = "Percent of number",
	EditorSubmenu = "Operators",
	EditorView = Untranslated("<Percent>% of <GetView(Value)>"),
	CodeTemplate = "MulDivRound($self.Value, self.Percent, 100)",
	ReturnTypes = "number"
}

DefineClass.ScriptNumberOperation = {
	__parents = { "ScriptValue" },
	properties = {
		{ id = "LeftNumber", editor = "nested_obj", default = false, base_class = "ScriptValue", type_info = "int", },
		{ id = "RightNumber", editor = "nested_obj", default = false, base_class = "ScriptValue", type_info = "int", },
		{ id = "Operation", editor = "choice", items = { "+", "-", "*", "/" }, default = "+" },
	},
	EditorName = "Number operation",
	EditorSubmenu = "Operators",
	EditorView = Untranslated("<GetView(LeftNumber)> <Operation> <GetView(RightNumber)>"),
	CodeTemplate = "$self.LeftNumber $self.Operation $self.RightNumber",
	ReturnTypes = "number"
}

DefineClass.ScriptConstText = {
	__parents = { "ScriptConst" },
	properties = {
		{ id = "Value", name = "Value", editor = "text", default = "", },
	},
	ReturnTypes = "string",
	EditorName = "Text",
}

DefineClass.ScriptConstLabel = {
	__parents = { "ScriptConst" },
	properties = {
		{ id = "Value", name = "Label", editor = "choice", default = false, items = AllLabelsComboItems },
	},
	EditorName = "Label name",
	ReturnTypes = "string",
}

----- ScriptValuePresetId

DefineClass.ScriptValuePresetId = {
	__parents = { "ScriptValue", },

	properties = {
		{ id = "PresetClass", name = "Preset class", editor = "class", default = "", base_class = "Preset", 
			filter = function(name, preset, self)
				return self:PresetFilter(name, preset)
			end, },
		{ id = "PresetGroup", name = "Preset group", editor = "choice", default = "", items = function(self)
				local class = g_Classes[self.PresetClass]
				local preset_class = class and class.PresetClass or self.PresetClass
				return preset_class and PresetGroupsCombo(preset_class) or empty_table
			end, },
		{ id = "Preset", editor = "preset_id", default = "", 
			preset_class = function(self) return self.PresetClass end, preset_group = function(self) return self.PresetGroup ~= "" and self.PresetGroup end, },
	},
	EditorName = "Preset Id",
	EditorSubmenu = "Constants",
	EditorView = Untranslated("<PresetClass> '<Preset>'"),
	CodeTemplate = "self.Preset",
	ReturnTypes = "id-any"
}

function ScriptValuePresetId:PresetFilter(name, preset)
	return preset.class == (preset.PresetClass or preset.class)
end

function ScriptValuePresetId:OnEditorNew(parent, ged, is_paste)
	parent = GetParentTableOfKindNoCheck(parent, "Preset")
	self.PresetClass = self.PresetClass or parent and (parent.PresetClass or parent.class) or nil
end

function ScriptValuePresetId:InitFromPropMeta(prop_meta, obj)
	self.PresetClass = prop_eval(prop_meta.preset_class, obj, prop_meta) or self.PresetClass
	self.PresetGroup = prop_eval(prop_meta.preset_group, obj, prop_meta) or self.PresetGroup
	self.Preset = prop_meta.default or ""
end


DefineClass.ScriptCheckPresetIdLockState = {
	__parents = { "ScriptCondition", "ScriptValuePresetId", },
	properties = {
		{ id = "Enabled", editor = "bool", default = true },
		{ id = "Locked", editor = "bool", default = false },
		{ id = "Hidden", editor = "bool", default = false, },
	},
	Param1Name = "Player",
	ReturnTypes = "bool",
	EditorName = "Check preset lock state",
	EditorSubmenu = "Conditions",
	EditorView = Untranslated("<PresetClass> '<Preset>' is<select(Enabled,'',' enabled')><select(Locked,'',' locked')><select(Hidden,'',' hidden')>"),
	CodeTemplate = "CheckPresetLockState($self.Param1, self.PresetClass, self.PresetGroup, self.Preset, self.Enabled, self.Locked, self.Hidden)",
}

function ScriptCheckPresetIdLockState:PresetFilter(name, preset)
	local class = preset.class
	return class == (preset.PresetClass or class) and g_Classes[class]:IsKindOf("LockablePreset")
end

function ScriptCheckPresetIdLockState:GetError()
	if not self.Enabled and not self.Locked and not self.Hidden then
		return "Specify at least one state"
	end
end

function CheckPresetLockState(player, preset_class, preset_group, preset_id, enabled, locked, hidden)
	local preset = FindPreset(preset_class, preset_id, preset_group)
	if not preset then return end
	local state = GetPresetLockStateAndText(preset, player)
	return state == "enabled" and enabled or state == "locked" and locked or state == "hidden" and hidden
end


DefineClass.ScriptVariableValue = {
	__parents = { "ScriptValue" },
	properties = {
		{ id = "Variable", editor = "choice", default = "", items = ScriptVarsCombo, no_edit = true }
	},
	EditorName = Untranslated("<Variable>"),
	EditorSubmenu = "Variables",
	EditorView = Untranslated("<Variable>"),
	NoInstances = true,
	CodeTemplate = "$self.Variable",
}

DefineClass.ScriptObjectClassParam = {
	__parents = { "ScriptSimpleStatement", },

	properties = {
		{ id = "BaseClass", name = "Class", 
			editor = "combo", default = "", items = function (self) return ClassDescendantsList(self.ObjectBaseClass) end, 
			no_edit = function(self) return not self.Param1 end, },
	},
	Param1Name = "Object",
	ReturnTypes = "any",
	ObjectBaseClass = "PropertyObject",
	EditorName = false,
}

function ScriptObjectClassParam:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "Param1" and type(self.Param1) == "string" then -- try to guess the class from the param name
		local hints = {}
		Msg("ScriptParamToClassHint", self.Param1, hints)
		hints[1] = g_Classes[hints[1] or false] and hints[1]
		if not hints[1] then
			local search = self.Param1:gsub("_", "")
			ClassDescendants(self.ObjectBaseClass, function (class_name, class, search, hints)
				if class_name:find_lower(search) and (not hints[1] or #hints[1] > #class_name) then
					hints[1] = class_name
				end
			end, search, hints)
		end
		self.BaseClass = hints[1]
	end
end

function ScriptObjectClassParam:GetPropertyList(editor)
	local class = g_Classes[self.BaseClass]
	local props = {}
	for _, prop_meta in ipairs(class and class:GetProperties()) do
		if not editor or prop_meta.editor == editor then
			props[#props + 1] = prop_meta.id
		end
	end
	return props
end

function ScriptObjectClassParam:GetPropMeta(field, default)
	local class = g_Classes[self.BaseClass]
	local prop_meta = class and class:GetPropertyMetadata(self.PropId)
	if prop_meta then return prop_meta[field] end
	return default
end

function ScriptObjectClassParam:GetError()
	local class = g_Classes[self.BaseClass]
	if self.Param1 and not class then
		return "No such class"
	end
end


DefineClass.ScriptPropertyValue = {
	__parents = { "ScriptObjectClassParam", },

	properties = {
		{ id = "PropId", name = "Property", 
			editor = "combo", default = "", items = function (self) return self:GetPropertyList(self.PropEditor) end, },
		{ id = "NonMatchingValue", name = "Value for non-matching objects", 
			help = "Value used when the object does not match the provided class. Leave to false to skip the check entirely.", 
			editor = function(self) return self:GetPropMeta("editor", self.PropEditor) end, default = false, 
			scale = function(self) return self:GetPropMeta("scale") end, 
			translate = function(self) return self:GetPropMeta("translate") end, 
			preset_class = function(self) return self:GetPropMeta("preset_class") end, 
			preset_group = function(self) return self:GetPropMeta("preset_group") end, },
	},
	PropEditor = false,
}

function ScriptPropertyValue:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "PropId" then
		local class = g_Classes[self.BaseClass]
		local prop = self.PropId
		local prop_meta = table.find_value(class.properties or empty_table, "id", prop)
		self.ReturnTypes = InferTypeFromPropMeta(prop_meta)
	end
end

function ScriptPropertyValue:GetError()
	local err = ScriptObjectClassParam.GetError(self)
	if err then return err end
	local class = g_Classes[self.BaseClass]
	local prop_meta = class:GetPropertyMetadata(self.PropId)
	if not prop_meta then
		return "No such property"
	end
end

local IsKindOf = IsKindOf
function SafeGetProperty(object, class, prop_id, default)
	if IsKindOf(object, class) then
		return object:GetProperty(prop_id)
	else
		return default
	end
end

function ScriptPropertyValue:GenerateCode(pstr, indent)
	if not self.Param1 or self.PropId == "" then
		pstr:append("nil")
		return
	end
	local class = g_Classes[self.BaseClass]
	if self.NonMatchingValue and class then
		pstr:append('SafeGetProperty(')
		self:GenerateParamCode(pstr, self.Param1)
		pstr:append(', "', self.BaseClass, '", "', self.PropId, '", ')
		pstr:appendv(self.NonMatchingValue)
		pstr:append(')')
		return
	end
	if class and class:HasMember("Get" .. self.PropId) then
		self:GenerateParamCode(pstr, self.Param1, true)
		pstr:append(':Get', self.PropId, '()')
	else
		self:GenerateParamCode(pstr, self.Param1, true)
		pstr:append('.', self.PropId)
	end
end


DefineClass.ScriptPropValue = {
	__parents = { "ScriptValue", "ScriptPropertyValue", },

	EditorView = Untranslated("<Param1View>.<PropId>"),
	EditorName = "Property value",
	EditorSubmenu = "Values",
}


----- Conditions

DefineClass.ScriptCheckNumber = {
	__parents = { "ScriptCondition" },
	properties = {
		{ id = "Value", editor = "nested_obj", default = false, base_class = "ScriptValue", type_info = "int", },
		{ id = "Condition", editor = "choice", default = "==", items = { ">=", "<=", ">", "<", "==", "~=" }, },
		{ id = "Amount", editor = "nested_obj", default = false, base_class = "ScriptValue", type_info = "int", },
	},
	EditorName = "Check number",
	EditorSubmenu = "Conditions",
	CodeTemplate = "$self.Value $self.Condition $self.Amount",
	EditorView = Untranslated("<GetView(Value)> <Condition> <GetView(Amount)>"),
}

function ScriptCheckNumber:OnEditorNew(parent, ged, is_paste)
	if not is_paste then
		self.Amount = ScriptConstNumber:new()
	end
end


DefineClass.ScriptCheckNumberProps = {
	__parents = { "ScriptCondition" },
	properties = {
		{ id = "Condition", editor = "choice", default = "==", items = { ">=", "<=", ">", "<", "==", "~=" }, },
		{ id = "Amount", editor = "nested_obj", base_class = "ScriptValue", type_info = "number", default = false, },
	},
}


DefineClass.ScriptCompare = {
	__parents = { "ScriptCondition" },
	properties = {
		{ id = "Value1", editor = "nested_obj", default = false, base_class = "ScriptValue", },
		{ id = "Condition", editor = "choice", default = "==", items = { ">=", "<=", ">", "<", "==", "~=" }, },
		{ id = "Value2", editor = "nested_obj", default = false, base_class = "ScriptValue", },
	},
	HasNegate = false,
	EditorName = "Compare",
	EditorSubmenu = "Operators",
	CodeTemplate = "$self.Value1 $self.Condition $self.Value2",
	EditorView = Untranslated("<GetView(Value1)> <Condition> <GetView(Value2)>"),
}


DefineClass.ScriptCheckPropNumber = {
	__parents = { "ScriptPropertyValue", "ScriptCondition" },

	properties = {
		{ id = "Condition", name = "Condition", 
			editor = "choice", default = "==", items = { ">=", "<=", ">", "<", "==", "~=" }, },
		{ id = "Amount", name = "Amount", 
			editor = "number", default = 0, 
			scale = function(self) return self:GetPropMeta("scale") end, },
	},
	
	ReturnTypes = "bool",
	EditorView = Untranslated("<Param1View>.<PropId> <Condition> <Amount>"),
	EditorName = "Check a number property",
	EditorSubmenu = "Conditions",
	PropEditor = "number",
}

function ScriptCheckPropNumber:GenerateCode(pstr, indent)
	ScriptPropertyValue.GenerateCode(self, pstr, indent)
	pstr:append(' ', self.Condition, ' ', self.Amount)
end

DefineClass.ScriptCheckPropBool = {
	__parents = { "ScriptPropertyValue", "ScriptCondition" },

	ReturnTypes = "bool",
	EditorView = Untranslated("<Param1View>.<PropId>"),
	EditorViewNeg = Untranslated("not <Param1View>.<PropId>"),
	EditorName = "Check a bool property",
	EditorSubmenu = "Conditions",
	PropEditor = "bool",
	HasNegate = true,
}

function ScriptCheckPropBool:GenerateCode(pstr, indent)
	if self.Negate then pstr:append("not ") end
	ScriptPropertyValue.GenerateCode(self, pstr, indent)
end


DefineClass.ScriptSetProperty = {
	__parents = { "ScriptPropertyValue" },

	properties = {
		{ id = "Value", editor = "nested_obj", default = false, base_class = "ScriptValue", },
		{ id = "NonMatchingValue", editor = false },
		{ id = "TestClass", name = "Test object class", editor = "bool", default = false },
	},
	EditorView = Untranslated("<Param1View>.<PropId> = <GetView(Value)>"),
	EditorName = "Set a property value",
	EditorSubmenu = "Effects",
}

function ScriptSetProperty:GenerateCode(pstr, indent)
	if not self.Param1 or self.PropId == "" then
		return
	end
	indent = indent or ""
	local class = g_Classes[self.BaseClass]
	local test = self.TestClass and class
	if test then
		pstr:append(indent, 'if IsKindOf(')
		self:GenerateParamCode(pstr, self.Param1)
		pstr:append(', "', self.BaseClass, '") then\n\t')
	end
	pstr:append(indent)
	self:GenerateParamCode(pstr, self.Param1, true)
	pstr:append(':SetProperty("', self.PropId, '", ')
	self:GenerateParamCode(pstr, self.Value)
	pstr:append(')\n')
	if test then
		pstr:append(indent, 'end')
	end
end

DefineClass.ScriptCheckPreset = {
	__parents = { "ScriptObjectClassParam", "ScriptCondition" },

	properties = {
		{ id = "PresetId", editor = "preset_id", default = "", preset_class = function (self) return self.BaseClass end },
	},
	
	ReturnTypes = "bool",
	ObjectBaseClass = "Preset",
	EditorView = Untranslated("<Param1View> is <PresetId>"),
	EditorViewNeg = Untranslated("<Param1View> is not <PresetId>"),
	EditorName = "Check preset",
	EditorSubmenu = "Conditions",
	HasNegate = true,
	CodeTemplate = "(($self.Param1.__generated_by or $self.Param1).id == self.PresetId)",
}

DefineClass.ScriptCheckPresetGroup = {
	__parents = { "ScriptObjectClassParam", "ScriptCondition" },

	properties = {
		{ id = "GroupId", editor = "choice", default = "", items = function (self) return PresetGroupsCombo(self.BaseClass) end },
	},
	
	ReturnTypes = "bool",
	ObjectBaseClass = "Preset",
	EditorView = Untranslated("<Param1View> group is <GroupId>"),
	EditorViewNeg = Untranslated("<Param1View> group is not <GroupId>"),
	EditorName = "Check preset group",
	EditorSubmenu = "Conditions",
	HasNegate = true,
	CodeTemplate = "(($self.Param1.__generated_by or $self.Param1).group == self.GroupId)",
}


----- Time related

DefineClass.ScriptWaitMsg = {
	__parents = { "ScriptSimpleStatement", },

	properties = {
		{ id = "Msg", editor = "preset_id", default = "", preset_class = "MsgDef", 
			preset_filter = function (preset, obj, prop_meta)
				return preset.Target == "" -- don't list object reactions, only global messages
			end, },
	},
	EditorView = Untranslated("Wait <Msg>"),
	EditorName = "Wait message",
	EditorSubmenu = "Effects",
	Documentation = "Wait a message (no timeout)",
	CodeTemplate = "WaitMsg(self.Msg)",
}

DefineClass.ScriptSleep = {
	__parents = { "ScriptSimpleStatement", },

	properties = {
		{ id = "TimeScale", name = "Time scale", editor = "choice", default = "sec", items = function (self) return GetTimeScalesCombo() end, },
		{ id = "Duration", editor = "number", default = 1000, scale = function (self) return self.TimeScale end, },
		{ id = "RandomDuration", editor = "number", default = 0, scale = function (self) return self.TimeScale end, },
		{ id = "Modify", name = "Modify (%)", editor = "nested_obj", default = false, base_class = "ScriptValue", type_info = "int?", },
	},
	EditorView = Untranslated("Sleep <FormatScale(Duration,TimeScale)><u(TimeScale)><if(not_eq(RandomDuration,0))> + up to <FormatScale(RandomDuration,TimeScale)><u(TimeScale)></if><if(Modify)> modified</if>"),
	EditorName = "Sleep",
	EditorSubmenu = "Effects",
}

function ScriptSleep:GenerateCode(pstr, indent)
	if self.RandomDuration == 0 then
		pstr:append(indent, "Sleep(", self.Duration)
	else
		pstr:append(indent, "Sleep(", self.Modify and "(" or "", self.Duration, " + InteractionRand(", self.RandomDuration, ", 'ScriptSleep')", self.Modify and ")" or "")
	end
	if self.Modify then
		pstr:append(" * (")
		self.Modify:GenerateCode(pstr, "")
		pstr:append(") / 100")
	end
	pstr:append(")\n")
end


---- ScriptStatementCustomProperties

DefineClass.ScriptStatementCustomProperties = {
	__parents = { "ScriptSimpleStatement", },
}

function ScriptStatementCustomProperties:GetCustomProps()
	return nil
end

function ScriptStatementCustomProperties:OnEditorSetProperty(prop_id, old_value, ged)

end

function ScriptStatementCustomProperties:GetProperties()
	local properties = ScriptSimpleStatement.GetProperties(self)
	local custom_props = self:GetCustomProps()
	if custom_props then
		properties = table.imerge(properties, custom_props)
	end
	return properties
end

function ScriptStatementCustomProperties:AppendCustomPropsTable(pstr, indent) 
	return AppendPropsTable(pstr, indent, self, self:GetCustomProps())
end

function AppendPropsTable(pstr, indent, obj, props)
	-- appends a table with the custom prop values (if there are none returns nil)
	local has_value
	for _, prop_meta in ipairs(props) do
		local prop_id = prop_meta.id
		local value = rawget(obj, prop_id)
		if value ~= nil and not obj:IsDefaultPropertyValue(prop_id, prop_meta, value) then
			if not has_value then
				pstr:append("{\n")
				has_value = true
			end
			pstr:append(indent, "\t", prop_id, " = ")
			pstr:appendv(value, " ")
			pstr:append(",\n")
		end
	end
	if has_value then
		pstr:append(indent, "}")
	else
		pstr:append("nil")
	end
end

function ScriptStatementCustomProperties:GetDefaultPropertyValue(prop_id, prop_meta)
	local custom_prop_meta = table.find_value(self:GetCustomProps(), "id", prop_id)
	if custom_prop_meta then
		return custom_prop_meta.default
	end
	return ScriptSimpleStatement.GetDefaultPropertyValue(self, prop_id, prop_meta)
end


----

local global_funcs
function GetGlobalFuncNames()
	if not global_funcs then
		local starts_with = string.starts_with
		global_funcs = {}
		for name, value in pairs(_G) do
			if type(value) == "function" and type(name) == "string" then
				global_funcs[name] = true
			end
		end
		global_funcs = table.keys(global_funcs, true)
	end
	return global_funcs
end

DefineClass.ScriptGlobalFunction = {
	__parents = { "ScriptBlock" },
	properties = {
		{ id = "Func", editor = "choice", default = false, items = GetGlobalFuncNames },
		{ id = "Args", editor = "nested_list", default = false, base_class = "ScriptValue", auto_expand = true},
	},
	EditorName = "Global function",
	EditorSubmenu = "Scripting",
	Documentation = "Call a global function.",
}

function ScriptGlobalFunction:GenerateCode(pstr, indent)
	if not self.Func then return end
	pstr:append(indent, self.Func, "(")
	for i, arg in ipairs(self.Args) do
		if i > 1 then pstr:append(", ") end
		self:GenerateParamCode(pstr, arg)
	end
	pstr:append(")\n")
end

function ScriptGlobalFunction:GetEditorView()
	local args = {}
	for i, arg in ipairs(self.Args) do
		args[i] = self:GetView(arg, 'nil')
	end
	return Untranslated("<em><Func></em>(" .. table.concat(args, ", ") .. ")")
end


---- Array helpers

DefineClass.ScriptArrayAny = {
	__parents = { "ScriptValue" },

	properties = {
		{ id = "array_item_name", editor = "text", default = "array_item" }
	},

	Params = "array:{any...}",
	ReturnTypes = "bool",
	ContainerClass = "ScriptValue",

	EditorName = "Any in array",
	EditorView = Untranslated("Any <array_item_name> in <Param1View>"),
	EditorSubmenu = "Scripting",
	Documentation = "Run a condition for each item in a list, and return a boolean if any of them are true",
}

function ArrayAny(array, func)
	for _, item in ipairs(array) do
		if func(item) then
			return true
		end
	end
	return false
end

function ScriptArrayAny:GenerateCode(pstr, indent)
	if self.Negate then
		pstr:append("not ")
	end
	pstr:append("ArrayAny(")
	self:GenerateParamCode(pstr, self.Param1)
	pstr:append(", function(", self.array_item_name, ") ")

	for i, statement in ipairs(self) do
		if i ~= 1 then
			pstr:append(" or ")
		else
			pstr:append("return ")
		end
		statement:GenerateCode(pstr, indent)
	end
	pstr:append(" end)")
end

function ScriptArrayAny:GatherVars(vars)
	local type_of_table = InferTypeOfScriptValue(self.Param1)
	vars[self.array_item_name] = GetTypeOfTypeArgument(type_of_table, 1) or "any"
end