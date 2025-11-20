----- Common ScriptValues

CommonScriptValues = {
	{ text = "false", category = "Constants", value = "false", ReturnTypes = "bool" },
	{ text = "true",  category = "Constants", value = "true",  ReturnTypes = "bool" },
	{ text = "current player (UIPlayer)", category = "Variables", value = "UIPlayer", ReturnTypes = "Player" },
	{ text = "current game (Game)", category = "Variables", value = "Game", ReturnTypes = "GameClass" },
}


----- Script params auto-fill

ScriptParamsAutofill = {
	["player"] = { "UIPlayer", },
	["map"] = { "character", },
	["object"] = { "obj", "player", "UIPlayer" },
	["container"] = { "player", "UIPlayer" },
}


----- Script optimizations

-- spaces are interpeted as "any number of sequential whitespace characters"
local optimizations = {
	{ "function%b() return true end", "return_true" },
	{ "function%b() return false end", "empty_func" },
	{ "function%b() return end", "empty_func" },
	{ "%(nil or ", "(" },
	{ ",%s?nil or ", ", " },
	{ "%[%s?nil or ", "[" },
	{ " = nil or ", " = " },
}
for _, item in ipairs(optimizations) do
	item[1] = string.gsub(item[1], " ", "%%s+")
end


----- ScriptBlock

DefineClass.ScriptBlock = {
	__parents = { "Container" },
	
	properties = {
		{ id = "Comment", name = "Comment", editor = "text", default = "", translate = false, help = "Comment for what this block achieves.", 
			no_edit = function(self) return not table.find(GetParentTableOfKindNoCheck(self, "ScriptBlock"), self) end },
	},
	
	ContainerClass = "",
	ContainerClassReturnTypes = "any",
	ContainerAddNewButtonMode = "floating_combined",
	EditorName = false,
	EditorSubmenu = false,
	StoreAsTable = true,
	ScriptDomain = false,
}

function ScriptBlock:__fromluacode(table, arr)
	assert(self.StoreAsTable)
	return self:new(table)
end

function ScriptBlock:OnAfterEditorNew(parent, ged, is_paste)
	if is_paste then return end
	self:UpdateDefaultValues()
end

function ScriptBlock:EditorItemsMenu()
	if not g_Classes[self.ContainerClass] then return end
	
	local list = {}
	ClassLeafDescendantsList(self.ContainerClass, function(name, class, list, excludeScriptValue, type_info)
		if class.NoInstances or excludeScriptValue and class.__ancestors.ScriptValue then return end
		if ParamTypeCanBeAssignedTo(type_info, class.ReturnTypes) then
			list[#list + 1] = ScriptClassGetItemEntry(class)
		end
	end, list, self.ContainerClass == "ScriptBlock", self.ContainerClassReturnTypes)
	if self.ContainerClass == "ScriptValue" then
		ScriptAdditionalValues(self, list, self.ContainerClassReturnTypes)
	end
	return list
end

function ScriptBlock:ScriptVarsCombo(prop_meta)
	return table.keys2(self:VarsInScope(), "sorted", "")
end

function ScriptBlock:VarsInScope()
	local vars = {}
	self:GatherVarsFromParentStatements(vars)
	vars[""] = nil -- skip "" vars due to unset properties
	vars[false] = nil
	return vars
end

function ScriptBlock:GatherVarsFromParentStatements(vars)
	local parent = GetParentTableOfKindNoCheck(self, "ScriptBlock")
	if not parent then return vars end
	parent:GatherVarsFromParentStatements(vars)
	parent:GatherVars(vars)
	for _, item in ipairs(parent) do
		if item == self then break end
		if type(item) ~= "string" then
			item:GatherVars(vars)
		end
	end
end

RecursiveCallMethods.GatherVars = true
ScriptBlock.GatherVars = empty_func

function ScriptBlock:FilterSubItemClass(class)
	if self.ContainerClass == "ScriptBlock" and IsKindOf(class, "ScriptValue") then
		return false
	end
	if IsKindOf(class, "ScriptProgram") then
		return false
	end
	return true
end

function ScriptBlock:IsValidSubItem(item_or_class)
	if type(item_or_class) == "string" or type(item_or_class.instance) == "string" then return true end
	local class = type(item_or_class) == "table" and item_or_class or g_Classes[item_or_class]
	return self.ContainerClass ~= "" and (not self.ContainerClass or IsKindOf(class, self.ContainerClass)) and self:FilterSubItemClass(class)
end

function ScriptBlock:GenerateValueArrayCode(pstr, indent, binary_op, when_empty)
	if #self == 0 then
		pstr:append(when_empty or "")
		return
	end
	local op = ""
	for _, item in ipairs(self) do
		pstr:append(op)
		if type(item) == "string" then
			pstr:append(item)
		else
			assert(IsKindOf(item, "ScriptValue"))
			item:GenerateCode(pstr, "")
		end
		op = binary_op
	end
end

function ScriptBlock:GenerateConditionFuncParam(pstr, indent, params, prefix, when_empty)
	if #self == 0 then
		if when_empty then
			pstr:append(when_empty)
		end
		return
	end
	pstr:append(prefix or ", ", "function(", params, ")\n", indent, "\treturn ")
	self:GenerateValueArrayCode(pstr, indent, string.format("\n%s\t\tand ", indent))
	pstr:append("\n", indent, "end")
end

function ScriptBlock:GenerateCode(pstr, indent)
	indent = indent and indent .. "\t" or ""
	for _, block in ipairs(self) do
		if type(block) == "string" then
			pstr:append(indent, block, "\n")
		else
			block:GenerateCode(pstr, indent)
		end
	end
end

function ScriptBlock:GenerateParamCode(pstr, param, brackets)
	if IsKindOf(param, "ScriptValue") then
		if brackets then pstr:append("(") end
		param:GenerateCode(pstr, "")
		if brackets then pstr:append(")") end
	else
		pstr:append(param or "nil")
	end
end

function ScriptBlock:GetHumanReadableScript(pstr, indent)
	pstr:append(indent, _InternalTranslate(self:GetProperty("EditorView"), self, false), "\n")
	indent = indent .. "\t"
	for _, block in ipairs(self) do
		if type(block) == "string" then
			pstr:append(indent, block, "\n")
		else
			block:GetHumanReadableScript(pstr, indent)
		end
	end
end

function ScriptBlock:GetEditedScriptStatusText()
	local preset = GetParentTableOfKind(g_EditedScript, "Preset")
	return string.format("<style GedHighlight>Located in %s %s", preset.class, preset.id)
end

function GedScriptDescription(obj, filter, format)
	local prop_meta = g_EditedScriptPropMeta
	if prop_meta then
		local prop_name = prop_eval(prop_meta.name, g_EditedScriptParent, prop_meta) or prop_meta.id
		return string.format("%s(%s)", prop_name, obj.Params)
	end
	return string.format("Script(%s)", obj.Params)
end

function ScriptBlock:GetView(value, default, param_idx)
	if not value then return default or "" end
	
	if param_idx then
		local vars_in_scope = self.VarsInScope and self:VarsInScope()
		local param_list = self:GetParamList()
		local param = param_list[param_idx]
		if param then
			local value_type = InferTypeOfScriptValue(value, vars_in_scope)
			local can_be_assigned, cast_template, cast_template_help = ParamTypeCanBeAssignedTo(param, value_type)
			if cast_template_help then
				local value_string = type(value) == "string" and value or TTranslate(Untranslated("<EditorView>"), value, false)
				value = cast_template_help:gsub("$Param", value_string)
			end
		end
	end
	if type(value) == "string" then return value end
	
	return TTranslate(Untranslated("<EditorView>"), value, false) or ""
end


----- ScriptValues

function ScriptValueGetClassList(obj, list, type_info)
	ClassDescendantsList("ScriptValue", function(classname, class, type_info)
		if not class.NoInstances and ParamTypeCanBeAssignedTo(type_info, class.ReturnTypes) then
			list[#list + 1] = ScriptClassGetItemEntry(class)
		end
	end, type_info)
	ScriptAdditionalValues(obj, list, type_info)
end

function ScriptClassGetItemEntry(class)
	local category = class.EditorSubmenu or ""
	local documentation = GedGetDocumentation(class) or ""
	local text = GedTranslate(class.EditorName or class.class, class, false)
	return {
		text = text,
		value = class.class,
		category = category ~= "" and category or nil,
		documentation = documentation ~= "" and documentation
			or string.format("<style GedTitleSmall><center>%s</style><left>\n\n<style GedPropertyName>ReturnTypes: </style><style GedMultiLine>%s</style>", text, class.ReturnTypes),
	}
end

function ScriptAdditionalValues(obj, list, type_info)
	for i, item in ipairs(CommonScriptValues) do
		if ParamTypeCanBeAssignedTo(type_info, item.ReturnTypes) then
			list[#list + 1] = {
				text = item.text,
				value = { instance = item.value },
				category = item.category,
				documentation = string.format("<style GedTitleSmall><center>%s</style><left>\n\n<style GedPropertyName>Resolves To: </style><style GedMultiLine>%s</style>\n<style GedPropertyName>ReturnTypes: </style><style GedMultiLine>%s</style>", item.text, item.value, item.ReturnTypes),
			}
		end
	end
	
	for var, var_type in sorted_pairs(obj:VarsInScope()) do
		var_type = type(var_type) == "string" and var_type or "any"
		if ParamTypeCanBeAssignedTo(type_info, var_type) then
			list[#list + 1] = {
				text = var,
				value = { instance = var },
				category = "Variables",
				documentation = string.format("<style GedTitleSmall><center>%s</style><left>\n\n<style GedPropertyName>ReturnTypes: </style><style GedMultiLine>%s</style>", var, var_type),
			}
		end
	end
end

function MatchParamVar(vars, param)
	if (param or "") == "" then return end
	if param:starts_with("Param") then return end
	if vars[param] then return param end
	for var, value in pairs(vars) do
		if param:cmp_lower(var) == 0 then
			return var, value
		end
	end
end

function ScriptBlock:UpdateDefaultValues()
	local vars
	for _, prop_meta in ipairs(self:GetProperties()) do
		if prop_meta.editor == "nested_obj" and prop_meta.base_class == "ScriptValue" and not self:GetProperty(prop_meta.id) then
			local param_name = prop_meta.name or prop_meta.id
			param_name = param_name:lower()
			vars = vars or self:VarsInScope()
			local var = MatchParamVar(vars, param_name)
			if var then
				self:SetProperty(prop_meta.id, var)
			else
				for _, value in ipairs(ScriptParamsAutofill[param_name]) do
					if vars[value] or table.find(CommonScriptValues, "instance", value) then
						self:SetProperty(prop_meta.id, value)
						break
					end
				end
			end
		end
	end
end


DefineClass.ScriptProgram = {
	__parents = { "ScriptBlock", "InitDone" },
	properties = {
		{ id = "eval", editor = "func", default = empty_func, read_only = true, params = function(self) return self.Params end, },
	},
	ContainerClass = "ScriptBlock",
	ContainerAddNewButtonMode = "docked",
	NoInstances = true,
	EditorView = Untranslated("script(<u(Params)>)"),
	
	-- For "script" properties these are obtained from the property metadata (GedCreateOrEditScript)
	Params = "",
	ReturnTypes = "",
	
	upvalues = false, -- name => code & code => name
	last_code = false,
	err = false,
}

function ScriptProgram:Init()
	if not self.eval then
		self:Compile()
	end
	
	if #self == 0 and self.ReturnTypes ~= "" then
		self[#self + 1] = PlaceObj("ScriptReturn", { Params = self.ReturnTypes })
	end
end

function ScriptProgram:RequestUpvalue(prefix, upvalue, is_code)
	local code = is_code and upvalue or ValueToLuaCode(upvalue)
	local code_key = " " .. code
	local upvalues = self.upvalues
	local existing = upvalues[code_key]
	if existing then
		return existing
	end
	
	local n = 1
	local name = prefix .. tostring(n)
	while upvalues[name] do
		n = n + 1
		name = prefix .. tostring(n)
	end
	
	upvalues[name] = code
	upvalues[code_key] = name
	return name
end

function ScriptProgram:__call(...)
	local ok, ret, ret2, ret3 = procall(self.eval, ...)
	if ok then
		return ret, ret2, ret3
	end
end

function CallScript(script, ...)
	local f = script and script.eval
	if f then
		local ok, ret, ret2, ret3 = procall(f, ...)
		if ok then
			return ret, ret2, ret3
		end
	end
end

function ScriptProgram:Serialize(indent_num, code, fn_eval)
	local old_eval, old_code = self.eval, self.last_code
	self.eval = fn_eval or nil
	self.last_code = nil
	local ret = ScriptBlock.__toluacode(self, indent_num, code)
	self.eval, self.last_code = old_eval, old_code
	return ret
end

function ScriptProgram:__toluacode(indent_num, code)
	if not code then
		return self:Serialize(indent_num) -- used in copy/paste scenarios; doesn't include the 'eval' function, it is regenerated in OnEditorNew
	end
	
	local indent = string.rep("\t", indent_num + 1)
	local fn, err, fn_code, upvalue_line_count = self:Compile(indent)
	if err then
		self:Serialize(indent_num, code, nil)
	elseif not upvalue_line_count then
		self:Serialize(indent_num, code, fn)
	else
		local object_code = pstr()
		self:Serialize(indent_num, object_code)
		
		assert(object_code:sub(-3, -1) == "\t})")
		code:append(object_code:sub(1, -5), "\n", indent, "eval = (function()\n")
		-- N.B: THIS CAUSES CORRUPTION, e.g. saved presets have bogus symbols instead of function 'end' clauses
		--[[local result, line_count = code:str():gsub("\n", "\n") -- find line number
		SetFuncDebugInfo(g_PresetCurrentLuaFileSavePath, line_count + upvalue_line_count + 1, self.eval)]]
		code:append(fn_code, "\n", indent, "end)(),\n", indent:sub(1, -2), "})")
	end
	
	ObjModified(self)
	return code
end

function ScriptProgram:OnEditorNew(parent, ged, is_paste)
	if is_paste then
		self:Compile()
	end
end

function ScriptProgram:Clone()
	local clone = ScriptBlock.Clone(self)
	clone.Params = self.Params
	clone.ReturnTypes = self.ReturnTypes
	clone.eval = self.eval
	for idx, obj in ipairs(self) do
		clone[idx] = IsKindOf(obj, "PropertyObject") and obj:Clone() or obj
	end
	return clone
end

function ScriptProgram:GatherVars(vars)
	local _, params = ParseParametersList(self.Params)
	for _, param in ipairs(params) do
		vars[param.Name] = param:GetFullTypeName()
	end
end

function ScriptProgram:GetHumanReadableScript()
	local pstr = pstr("", 256)
	for _, block in ipairs(self) do
		if type(block) == "string" then
			pstr:append(block)
		else
			block:GetHumanReadableScript(pstr, "")
		end
	end
	return pstr:str():sub(1, -2) -- remove trailing new line
end

function ScriptProgram:GenerateCodeInternal(pstr, indent)
	return ScriptBlock.GenerateCode(self, pstr, indent)
end

function ScriptProgram:GenerateCode(pstr_in, indent)
	assert(pstr_in == nil) -- use ScriptProgram:GenerateCode to get a string returned value
	
	local code = pstr("", 256)
	self.upvalues = {}
	-- fills upvalues in 'self.upvalues', if any
	self:GenerateCodeInternal(code, indent) -- N.B: Don't change 'indent' to 'indent or ""'
	
	local upvalues = self.upvalues
	local _, upvalue_line_count
	if next(upvalues) then
		indent = indent or ""
		local pstr = pstr("", 256)
		for name, value in sorted_pairs(upvalues) do
			if not name:starts_with(" ") then
				value = value:gsub("\n", "\n"..indent)
				pstr:appendf("%slocal %s = %s\n", indent, name, value)
			end
		end
		_, upvalue_line_count = pstr:str():gsub("\n", "\n")
		local lua_params = TypedParametersToLuaParameters(self.Params)
		pstr:append(indent, "return function(", lua_params, ")\n", code, indent, "end")
		code = pstr
	end
	self.upvalues = nil
	
	local str = code:str()
	if str:ends_with("\n") then
		str = str:sub(1, -2)
	end
	for _, item in ipairs(optimizations) do
		str = str:gsub(item[1], item[2])
	end
	return str, upvalue_line_count
end

-- generates code and compiles the resulting function in the 'eval' member without saving the code to a Lua file (used by Test Harness)
function ScriptProgram:Compile(indent)
	PopulateParentTableCache(self) -- required during code generation (e.g. to call ScriptProgram:RequestUpvalue)
	
	local code, has_upvalues = self:GenerateCode()
	if self.last_code ~= code then -- don't modify the object if code didn't change, or it will be marked as modified in Ged
		local lua_params = TypedParametersToLuaParameters(self.Params)
		if has_upvalues then
			code = self:GenerateCode(nil, (indent or "") .. "\t") -- get code with proper indent
			self.eval, self.err = CompileFunc("eval", "", code)
			if not self.err then
				self.eval = self.eval()
				FuncSource[self.eval] = { "eval", lua_params, code }
			end
		else
			self.eval, self.err = CompileFunc("eval", lua_params, code)
		end
		self.last_code = self.err or code
	end
	self.err = self.err and self.err:match("^[^:]+:(.*)") or nil
	return self.eval, self.err, code, has_upvalues
end

function ScriptProgram:GetError()
	if self.err then
		return self.err
	end

	if self.ReturnTypes ~= "" then
		local _, program_return_expected = ParseParametersList(self.ReturnTypes, true)

		local has_any_return = false
		
		for _, block in ipairs(self) do
			if IsKindOf(block, "ScriptSimpleStatement") and block:IsReturnStatement() then
				local _, block_return_params = ParseParametersList(block.ReturnTypes, true)
				for  __, program_return_param in ipairs(program_return_expected) do
					for ___, block_return_param in ipairs(block_return_params) do
						if not ParamTypeCanBeAssignedTo(block_return_param, program_return_param) then
							return string.format("Return value of script is %s, but the program expects it to be a value of type '%s'", block.ReturnTypes, self.ReturnTypes)
						end
					end
				end

				has_any_return = true
				break
			end
		end
		
		if not has_any_return then
			return string.format("Script must return a value of type '%s'", self.ReturnTypes)
		end
	end

	return false
end

function ScriptProgram:SetParams(params)
	self.Params = params
	self.last_code = false
end

DefineClass.ScriptConditionList = {
	__parents = { "ScriptProgram" },
	ContainerClass = "ScriptValue",
	ContainerClassReturnTypes = "bool",
	EditorView = Untranslated("condition(<Params>)"),
	NoInstances = true,
}

--[[function ScriptConditionList:OnEditorNew(parent, ged, is_paste)
	if not is_paste then
		self[1] = ScriptReturn:new{
			Param1 = ScriptAND:new(),
		}
	end
end

function ScriptConditionList:GetError()
	local last = self[#self]
	if not IsKindOf(last, "ScriptReturn") or not IsKindOf(last.Param1, "ScriptValue") or not InferTypeOfScriptValue(last.Param1, self:VarsInScope()):starts_with("bool") then
		return "A script condition list must end with a return statement that returns a boolean result."
	end
end

function ScriptConditionList:__fromluacode(table, arr)
	local self = self:new(table)
	local script_and = PlaceObj('ScriptAND')
	for idx, subobj in ipairs(self) do
		script_and[idx] = self[idx]
		self[idx] = nil
	end
	self[1] = PlaceObj('ScriptReturn', { script_and })
	return self
end]]

function ScriptConditionList:GenerateCodeInternal(pstr, indent)
	indent = indent and indent .. "\t" or ""
	pstr:append(indent, "return ")
	indent = indent .. "\t"
	local n = #self
	if n == 0 then
		pstr:append("true")
		return
	end
	for i = 1, n do
		local value = self[i]
		if type(value) == "string" then
			pstr:append(value)
		else
			pstr:append("(")
			value:GenerateCode(pstr, "")
			pstr:append(")\n")
		end
		if i ~= n then
			pstr:append(indent, "and ")
		end
	end
end


----- Errors

DefineClass.ScriptError = {
	__parents = { "ScriptValue" },
	
	ReturnTypes = "error",
	
	-- all these properties must be defined when adding a new condition
	EditorView = Untranslated("<EditorName>"),
	EditorName = false,
	EditorSubmenu = "Errors",
}

DefineClass.ScriptErrorList = {
	__parents = { "ScriptProgram" },
	ContainerClass = "ScriptValue",
	ContainerClassReturnTypes = "error",
	EditorView = Untranslated("error(<Params>)"),
	NoInstances = true,
}

function ScriptErrorList:GenerateCodeInternal(pstr, indent)
	indent = indent and indent .. "\t" or ""
	pstr:append(indent, "return ")
	indent = indent .. "\t"
	local n = #self
	if n == 0 then
		return
	end
	for i = 1, n do
		local value = self[i]
		if type(value) == "string" then
			pstr:append(value)
		else
			pstr:append("(")
			value:GenerateCode(pstr, "")
			pstr:append(")\n")
		end
		if i ~= n then
			pstr:append(indent, "or ")
		end
	end
end


----- Simple statements with support to generate code via CodeTemplate

DefineClass.ScriptSimpleStatement = {
	__parents = { "ScriptBlock" },
	properties = {
		{ id = "Params", editor = "text", default = false, no_edit = true, help = function(self) return self.Params end },
	},
	
	CodeTemplate = "",
	NewLine = true,
	RequireVariable = false,
}

-- Values that require allocation will be made upvalues, so they are not allocated with each call to the script.
-- Common values such as point30 will be used as well.
function ScriptSimpleStatement:ValueToLuaCode(value)
	if value == empty_func then return "empty_func" end
	if value == empty_box  then return "empty_box" end
	if value == point20    then return "point20" end
	if value == point30    then return "point30" end
	if value == axis_x     then return "axis_x" end
	if value == axis_y     then return "axis_y" end
	if value == axis_z     then return "axis_z" end
	
	if type(value) == "table" or type(value) == "userdata" then
		local program = GetParentTableOfKind(self, "ScriptProgram")
		local prefix =
			IsPoint(value) and "pt" or
			IsBox(value) and "bx" or
			type(value) == "table" and "t" or "v"
		return program:RequestUpvalue(prefix, value)
	end
	
	return ValueToLuaCode(value)
end


function ScriptSimpleStatement:GetParam1View()
	return self:GetView(self.Param1, false, 1)
end

function ScriptSimpleStatement:GetParam2View()
	return self:GetView(self.Param2, false, 2)
end

function ScriptSimpleStatement:GetParam3View()
	return self:GetView(self.Param3, false, 3)
end

function ScriptSimpleStatement:GetParamsView(prefix)
	if self.Param3 then
		return string.format("%s%s, %s, %s", prefix or " ",
			self:GetView(self.Param1 or "false"),
			self:GetView(self.Param2 or "false"),
			self:GetView(self.Param3))
	end
	if self.Param2 then
		return string.format("%s%s, %s", prefix or " ",
			self:GetView(self.Param1 or "false"),
			self:GetView(self.Param2))
	end
	if self.Param1 then
		return string.format("%s%s", prefix or " ",
			self:GetView(self.Param1))
	end
	return ""
end

function ScriptSimpleStatement:GenerateParamsList(pstr, initial)
	local params = self:GetParamList()
	
	local param_values = false
	local highest_value_index = 0
	for i, param in ipairs(params) do
		local param_member = string.format("Param%d", i)
		local value = self[param_member]
		if value then
			param_values = param_values or {}
			param_values[i] = value
			highest_value_index = i
		end
	end
	
	if highest_value_index ~= 0 then
		pstr:append(initial or "")
	end
	
	for i = 1, highest_value_index do
		if i ~= 1 then pstr:append(", ") end
		
		local value = param_values[i] or "false"
		self:GenerateParamCode(pstr, value)
	end
end

function ScriptSimpleStatement:UpdateParams(params)
	if params == "" then params = false end
	self.Params = params
	self:ResetPropertyCache()
end

local skip_saving = {
	"Param1Name", "Param1Optional", "Param1Help",
	"Param2Name", "Param2Optional", "Param2Help",
	"Param3Name", "Param3Optional", "Param3Help",
}
function ScriptSimpleStatement:GatherCleanupForSave(restore_data)
	local rawget = rawget
	for _, key in ipairs(skip_saving) do
		local value = rawget(self, key)
		if value ~= nil then
			restore_data = restore_data or {}
			restore_data[#restore_data + 1] = { obj = self, key = key }
		end
	end
	return restore_data
end

PropEditorToScriptValue = {
	["bool"] = "ScriptConstBool",
	["number"] = "ScriptConstNumber",
	["text"] = "ScriptConstText",
	["preset_id"] = "ScriptValuePresetId",
}

function ScriptValueFromPropMeta(prop_meta, obj)
	local class = PropEditorToScriptValue[prop_meta and prop_meta.editor or false]
	if not class then return nil end
	local value = g_Classes[class]:new()
	value:InitFromPropMeta(prop_meta, obj)
	return value
end

function ScriptSimpleStatement:UpdateParamsPropList(props, obj)
	local typed_props = {}
	for i, prop_meta in ipairs(props) do
		local name = prop_meta and (prop_meta.name ~= "" and prop_meta.name or prop_meta.id) or nil
		
		local param_name = string.format("Param%d", i)
		local param_help_member = param_name .. "Help"

		self[param_name] = name and (self[param_name] or ScriptValueFromPropMeta(prop_meta, obj)) or nil
		self[param_help_member] = name and prop_meta.help or nil
	
		typed_props[#typed_props + 1] = ScriptParameter:new({
			TypeName = "any",
			Optional = false,
			Name = name,
		})
	end
	local prop_string = ParsedParamsToList(typed_props)
	self:UpdateParams(prop_string)
	ObjModifiedDelayed(self)
end

local global_scratch = pstr("", 256)
function GetValueCodeString(value)
	if value then
		local scratch = global_scratch
		if scratch then
			global_scratch = nil
			scratch:clear()
			value:GenerateCode(scratch, "")
			global_scratch = scratch
		else
			scratch = pstr("", 256) 
			value:GenerateCode(scratch, "")
		end
		local res = scratch:str()
		scratch:clear()
		return res
	else
		return "nil"
	end
end

function ScriptSimpleStatement:IsReturnStatement()
	return false
end

function ScriptSimpleStatement:GenerateCode(pstr, indent)
	self:AddCodeTemplate(pstr, indent, self.CodeTemplate)
	pstr:append(self.NewLine and "\n" or "")
end

function ScriptSimpleStatement:AddCodeTemplate(pstr_out, indent, code)
	-- self[conjunction] case, output all subitem ScriptBlocks separated with a conjunction such as 'and'
	code = code:gsub("self(%b[])", function(conjunction)
		local str = pstr("", 64)
		self:GenerateValueArrayCode(str, indent, string.format(" %s ", conjunction:sub(2, -2)))
		if #str ~= 0 then
			return str:str()
		end
		if     conjunction == "[and]" then return "true"
		elseif conjunction == "[or]"  then return "false"
		elseif conjunction == "[+]"   then return "0"
		elseif conjunction == "[*]"   then return "1"
		end
		return ""
	end)
	
	local vars_in_scope = self.VarsInScope and self:VarsInScope()
	local param_list = self:GetParamList()
	local cast_params = {}
	for i, param in ipairs(param_list) do
		local param_member = string.format("Param%d", i)
		local param_value = self[param_member]
		local param_value_type = InferTypeOfScriptValue(param_value, vars_in_scope)
		local can_be_assigned, cast_template = ParamTypeCanBeAssignedTo(param, param_value_type)
		if can_be_assigned and cast_template then
			local param_value_string = type(param_value) == "string" and param_value or GetValueCodeString(param_value)
			cast_params[param_member] = cast_template:gsub("$Param", param_value_string)
		else
			-- cant be assigned? what do we do? warning?
		end
	end
	
	code = code:gsub("(%$?)self%.([%w_]+)", function(prefix, identifier)
		if identifier == "GenerateParamsList" then
			local text = pstr("", 100)
			self:GenerateParamsList(text, ", ")
			return text:str()
		end

		local cast_identifier = cast_params[identifier]
		if cast_identifier then
			return cast_identifier
		end
	
		-- self.prop, where prop is another ScriptBlock nested_obj
		local value = self[identifier]
		if IsKindOf(value, "ScriptBlock") then
			return GetValueCodeString(value)
		end

		-- $self.prop means we have a variable name in self.prop (output directly, not enclosed in quotes)
		if prefix == "$" then
			return value ~= "" and value or "nil"
		end
		
		-- default case - output the property value
		return self:ValueToLuaCode(value) -- the method will request upvalues for tables, points, boxes, etc.
	end)
	if indent ~= "" then code = code:gsub("\n", "\n"..indent) end
	pstr_out:append(indent, code)
end

function ScriptSimpleStatement:GetError()
	if IsKindOf(self, "ScriptPrint") then return end
	
	local params = self:GetParamList()
	for i, param in ipairs(params) do
		local value_set = self[string.format("Param%d", i)]
		if not param.Optional and not value_set then
			return string.format("Please specify parameter %s.", param.Name)
		end
		
		local value_set_type = value_set and InferTypeOfScriptValue(value_set, self:VarsInScope())
		if value_set_type and not ParamTypeCanBeAssignedTo(param, value_set_type) then
			return string.format("Value set in paramater '%s' is not of the correct type.", param.Name)
		end
	end

	local var = self.RequireVariable or ""
	if var ~= "" then
		local vars = {}
		self:GatherVarsFromParentStatements(vars)
		if not vars[var] then
			return string.format("Can be used only when '%s' is defined", var)
		end
	end
end

function ScriptSimpleStatement:GetParamList()
	-- Parse params and cache them
	if self.Params then
		local _, param_list = ParseParametersList(self.Params)
		return param_list
	end

	-- Legacy conversion that is "optional" aware
	local param_data = {}
	for i = 1, 4 do
		local param_name_key = string.format("Param%dName", i)
		local param_name = self[param_name_key]
		if not param_name then goto continue end
	
		local param_optional_key = string.format("Param%dOptional", i)
		local optional = not not self[param_optional_key]
		
		param_data[#param_data + 1] = ScriptParameter:new({
			TypeName = "any",
			TypeQualifier = false,
			Optional = optional,
			Name = param_name,
		})

		::continue::
	end
	return param_data
end

function ScriptSimpleStatement:OnBeforeGenerateProperties()

end

function ScriptSimpleStatement:ResetPropertyCache()
	ScriptSimpleStatementGeneratedProperties[self] = false
	self:UpdateDefaultValues()
end

ScriptSimpleStatementGeneratedProperties = {}
function ScriptSimpleStatement:GetProperties()
	if g_Classes[self.class] ~= self then -- is this an instance of a class?
		-- Clear out broken param properties from instances
		if self.Params == "" or self.Params == false then
			self.Params = nil
		end
	end
	
	if not ScriptSimpleStatementGeneratedProperties[self] then
		self:OnBeforeGenerateProperties()
		
		local props = table.copy(self.properties)
		for param_idx, param in ipairs(self:GetParamList()) do
			props[#props + 1] = {
				id = string.format("Param%d", param_idx),
				name = param.Name,
				editor = "nested_obj",
				base_class = "ScriptValue",
				default = false,
				help = function(self) return self[string.format("Param%dHelp", param_idx)] end,
				type_info = param
			}
		end
		ScriptSimpleStatementGeneratedProperties[self] = props
	end
	
	return ScriptSimpleStatementGeneratedProperties[self]
end


----- ScriptValue

DefineClass.ScriptValue = {
	__parents = { "ScriptSimpleStatement" },
	properties = {
		{ id = "ReturnTypes", editor = "text", default = "any", no_edit = true, },
	},
	NewLine = false,
}


DefineClass.ScriptCondition = {
	__parents = { "ScriptValue" },
	properties = {
		{ id = "Negate", editor = "bool", default = false, no_edit = function(self) return not self.HasNegate end }
	},
	
	ReturnTypes = "bool",
	
	-- all these properties must be defined when adding a new condition
	HasNegate = false,
	EditorView = Untranslated("<class>"),
	EditorViewNeg = false,
	EditorName = false,
	EditorSubmenu = false,
}

function ScriptCondition:GenerateCode(pstr, indent)
	if self.Negate then pstr:append("not (") end
	ScriptValue.GenerateCode(self, pstr, indent)
	if self.Negate then pstr:append(")") end
end

local evaluating
function ScriptCondition:GetEditorView()
	if self.Negate and self.EditorViewNeg == false then
		if not evaluating then
			evaluating = true
			local ret = TTranslate(Untranslated("not <EditorView>"), self, false)
			evaluating = false
			return ret
		end
		return self.EditorView
	end
	return self.Negate and self.EditorViewNeg or self.EditorView
end


----- ScriptHost

DefineClass.ScriptHost = {
	__parents = { "PropertyObject", },
}

AppendClass.Preset = {
	__parents = { "ScriptHost" },
}
