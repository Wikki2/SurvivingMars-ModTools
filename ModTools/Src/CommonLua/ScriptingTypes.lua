--- Parameter parsing and conversion

-- BFN
--[[
<simple_type> ::= "any" | "nil" | "boolean" | "string" | "number"
<userdata_type> ::= "point" | "box" | "T" | "range"
<object_type> ::= IDENTIFIER
<preset_id> ::= "id-" IDENTIFIER

<member> ::= IDENTIFIER ":" <type>
<member_list> ::= <member> ["," <member_list>]
<table_type> ::= "{" [<type> "->" <type> | <type_list> | <member_list>] "}"

<type_base> ::= <simple_type> | <userdata_type> | <object_type> | <preset_id> | <table_type>
<type_union> ::= <type_base> ["|" <type_union>]
<type> ::= <type_union> ["?"]
<type_list> ::= <type> ["..." | "," <type_list>]

<parameter> ::= IDENTIFIER [":" <type>]
<parameter_list> ::= <parameter> ["," <parameter_list> ] | "..."

<function> ::= "function" IDENTIFIER "(" [<parameter_list>] ")" [":" <type_list>]
]]

TypeDefs = {
	["error"] = "string?", -- because it is more expressive
	["bool"] = "boolean", -- because it is shorter
	["int"] = "number" -- because it is shorter and more expressive
}

SimpleTypes = {
	"any",
	"nil",
	"boolean",
	"string",
	"number",
	"preset_id"
}

UserDataTypes = {
	["point"] = IsPoint,
	["box"] = IsBox,
	["T"] = IsT,
	["range"] = IsRange,
	["set"] = IsSet
}

TableTypes = {
	"list",
	"map",
	"tuple"
}

local function lIsOptionalTypeByDefault(type_name)
	-- We use boolean and boolean? interchangeable
	return type_name == "any" or type_name == "boolean" or type_name == "nil"
end

DefineClass.ScriptType = {
	__parents = { "PropertyObject" },
	
	properties = {
		{ id = "TypeName", editor = "text", default = false },
		{ id = "TypeQualifier", editor = "text", default = false }, -- Used by preset_id to store the preset class
		{ id = "TypeDefName", editor = "text", default = false }, -- When the type was parsed via typedef this is the def name used
		{ id = "Optional", editor = "bool", default = false },
		{ id = "TypeArguments", editor = "nested_list", base_class = "ScriptType", default = false } -- <table_type> stores its item types here
	}
}

function ScriptType:EqualTo(other_type)
	if self.TypeName ~= other_type.TypeName then return false end
	
	local args = self.TypeArguments
	local other_args = other_type.TypeArguments
	if #args ~= #other_args then return false end
	
	for i, arg in ipairs(args) do
		if not arg:EqualTo(other_args[i]) then
			return false
		end
	end
	
	return true
end

function ScriptType:IsValidType()
	local type_name = self.TypeName
	if not type_name or type_name == "" then
		return false, "Empty type defined"
	end

	if table.find(SimpleTypes, type_name) then
		if type_name == "preset_id" then
			local preset_type = self.TypeQualifier
			if preset_type == "any" then
				return true
			end
			
			local preset_class = g_Classes[preset_type]
			if not preset_class or not IsKindOf(preset_class, "Preset") then
				return false, "Invalid preset class " .. preset_class
			end
			return true
		end
		
		return true
	end

	if UserDataTypes[type_name] then
		return true
	end
	
	if type_name == "union" or table.find(TableTypes, type_name) then
		if #self.TypeArguments > 0 then
			local ok, err = AreTypesValid(self.TypeArguments)
			if err then
				return false, err
			end
			
			return true
		end
		
		return false, "Table type " .. type_name .. " doesn't have enough type arguments"
	end
	
	local object_class = g_Classes[type_name]
	if not object_class then
		return false, "Unknown object class " .. type_name
	end

	return true
end

function ScriptType:GetLuaType()
	if table.find(SimpleTypes, self.TypeName) then
		if self.TypeName == "preset_id" then
			return "string"
		end
		return self.TypeName
	end
	if UserDataTypes[self.TypeName] then
		return "userdata"
	end
	return "table"
end

function ScriptType:GetFullTypeName()
	local optional_sign = self.Optional and "?" or ""
	
	if self.TypeDefName then
		return string.format("%s%s", self.TypeDefName, optional_sign)
	end
	
	local type_name = self.TypeName
	if type_name == "tuple" then
		local type_params = {}
		for i, param in ipairs(self.TypeArguments) do
			type_params[#type_params + 1] = param:GetFullTypeName()
		end
		return string.format("{%s}%s", table.concat(type_params, ", "), optional_sign)
	end
	
	if type_name == "list" then
		local item_type = self.TypeArguments and self.TypeArguments[1]
		item_type = item_type and item_type:GetFullTypeName() or "any"
		return string.format("{%s...}%s", item_type, optional_sign)
	end
	
	if type_name == "map" then
		local key_type = self.TypeArguments and self.TypeArguments[1]
		key_type = key_type and key_type:GetFullTypeName() or "any"
		
		local value_type = self.TypeArguments and self.TypeArguments[2]
		value_type = value_type and value_type:GetFullTypeName() or "any"
		
		return string.format("{%s->%s}%s", key_type, value_type, optional_sign)
	end
	
	if type_name == "preset_id" then
		return string.format("id-%s%s", self.TypeQualifier, optional_sign)
	end
	
	if type_name == "union" then
		local type_params = {}
		for i, param in ipairs(self.TypeArguments) do
			type_params[#type_params + 1] = param:GetFullTypeName()
		end
		return string.format("%s", table.concat(type_params, " | "))
	end

	return string.format("%s%s", self.TypeName, optional_sign)
end

DefineClass.ScriptParameter = {
	__parents = { "ScriptType" },
	
	properties = {
		{ id = "Name", editor = "text", default = false },
	},
}

function ScriptParameter:GetFullParamName()
	local full_type_name = self:GetFullTypeName()
	return string.format("%s:%s", self.Name, full_type_name)
end

function ParseParamType(param_type_string, with_name)
	-- Split member into name and type
	-- with_name tells us whether this is expected as a <member_list> or <type_list>
	local name = false
	local type_string = false
	if not param_type_string or param_type_string == "" then
		type_string = "any"
	else
		local name_and_type = param_type_string:split(":")
		if #name_and_type == 1 then
			if with_name then -- if expecting <member_list> then a single item is a name, otherwise it's a type
				name = name_and_type[1]
				name = name:trim_spaces()
				
				type_string = "any"
			else
				type_string = name_and_type[1]
				type_string = type_string:trim_spaces()
			end
		elseif #name_and_type == 2 then
			name = name_and_type[1]
			type_string = name_and_type[2]
			
			name = name:trim_spaces()
			type_string = type_string:trim_spaces()
		end
	end
	
	local type_name, optional
	local table_type, type_arguments = false, empty_table
		
	-- Determine if <type_union>
	if type_string:match("|") then
		type_name = "union"
	
		local union_types = string.split(type_string, "|")
		type_arguments = {}
		for i, variant_string in ipairs(union_types) do
			local parsed_variant = ParseParamType(variant_string, false)
			optional = optional or parsed_variant.Optional
			type_arguments[#type_arguments + 1] = parsed_variant
		end
	else
		-- Determine <table_type> or <simple_type>/<userdata_type>/<object_type>/<preset_id>
		table_type, optional = type_string:match("^%{(.+)%}(%??)$")
		optional = optional == "?"
		if table_type then
			local list_type = table_type:match("^(.+)%.%.%.$")
			if list_type then
				type_name = "list"
				local list_type = ParseParamType(list_type, false)
				type_arguments = { list_type }
			else
				local map_type_key, map_type_value = table_type:match("^(.+)->(.+)$")
				if map_type_key and map_type_value then
					type_name = "map"
					
					local key_type = ParseParamType(map_type_key, false)
					local value_type = ParseParamType(map_type_value, false)
					type_arguments = { key_type, value_type }
				else
					-- <type_list>
					type_name = "tuple"

					local _, types = ParseParametersList(table_type, "just_types")
					type_arguments = types
				end
			end
		else--
			type_name, optional = type_string:match("^(.-)(%??)$")
			optional = optional == "?"
			local type_def = TypeDefs[type_name]
			if type_def then
				local type_def_parsed = ParseParamType(type_def)
				if with_name and name then
					type_def_parsed = ScriptParameter:new(type_def_parsed)
					type_def_parsed.Name = name
				end
				type_def_parsed.TypeDefName = type_name
				type_def_parsed.Optional = type_def_parsed.Optional or optional
				return type_def_parsed
			end
		end
	end

	-- fallback
	if not type_name then type_name = "any" end
	
	-- Check if has qualifier (currently only preset ids have it)
	local type_qualifier = false
	if type_name:sub(1, 3) == "id-" then
		type_qualifier = type_name:sub(4)
		type_name = "preset_id"
	end
	
	if with_name then
		return ScriptParameter:new({
			TypeName = type_name,
			TypeQualifier = type_qualifier,
			Optional = optional,
			Name = name,
			TypeArguments = type_arguments
		})
	else
		return ScriptType:new({
			TypeName = type_name,
			TypeQualifier = type_qualifier,
			Optional = optional,
			TypeArguments = type_arguments
		})
	end
end

-- We need a custom iterator as :gmatch("[^,]+") will treat
-- every comma as a top level separator, which breaks tuples
local function param_iterator(s)
	local len, pos = #s, 1

	return function()
		if pos > len then return nil end

		local token_start = pos
		local token_length = 0
		local depth = 0
		while pos <= len do
			local c = s:sub(pos, pos)
			pos = pos + 1
			
			if c == "{" then
				depth = depth + 1
				token_length = token_length + 1
			elseif c == "}" then
				depth = depth - 1
				token_length = token_length + 1
			elseif c == "," and depth == 0 then
				token_length = token_length - 1
				break  -- top-level comma
			else
				token_length = token_length + 1
			end
		end

		return string.sub(s, token_start, token_start + token_length)
	end
end

ParsedParameterCache = {}
function ParseParametersList(param_string, just_types)
	if not param_string or type(param_string) ~= "string" or #param_string == 0 then
		return empty_table, empty_table
	end
	
	local param_string_cache_hash = xxhash(param_string, not not just_types)
	local already_parsed = ParsedParameterCache[param_string_cache_hash]
	if already_parsed then
		return already_parsed[1], already_parsed[2]
	end

	local params_have_names = not just_types
	local name_only_list = {}
	local meta_list = {}
	for part in param_iterator(param_string) do
		part = part:trim_spaces()

		local type_parsed = ParseParamType(part, params_have_names)
		meta_list[#meta_list + 1] = type_parsed
		name_only_list[#name_only_list + 1] = type_parsed.Name
	end
	
	name_only_list.together = table.concat(name_only_list, ", ")
	ParsedParameterCache[param_string_cache_hash] = { name_only_list, meta_list }
	return name_only_list, meta_list
end

-- Return types are not named
function ParseReturnTypeList(param_string)
	return ParseParametersList(param_string, "just_types")
end

-- Converts the passed parameters back to a param string
function ParsedParamsToList(meta_list)
	local construct = {}
	for i, param in ipairs(meta_list) do
		-- Add types only where needed, to make the diff smaller
		if param.TypeName == "any" and not param.Optional then
			construct[#construct + 1] = param.Name
		else
			construct[#construct + 1] = param:GetFullParamName()
		end
	end
	if #construct == 0 then return "" end
	return table.concat(construct, ", ")
end

function TypedParametersToLuaParameters(param_string)
	local names = ParseParametersList(param_string)
	return names.together or ""
end


--- Type Casting

TypeCastingData = {}

function OnMsg.ClassesBuilt()
	local register_cast = function(from, to, code_template, template_view_help)
		local from_table = TypeCastingData[from]
		if not from_table then
			from_table = {}
			TypeCastingData[from] = from_table
		end
		
		from_table[#from_table + 1] = { to = to, code_template = code_template, template_view_help = template_view_help }
	end
	Msg("GatherTypeCasting", register_cast)
end


--- Assign Checks

-- Can an object of type "other_param" be assigned to a field of type "param"
function ParamTypeCanBeAssignedTo(param, other_param)
	if not param or param == "" or param == "any" or param == "any?" then return true end
	if not other_param or other_param == "" or other_param == "any" or other_param == "any?" then return true end

	if type(param) == "string" then
		local _, parsed_params = ParseReturnTypeList(param)
		-- We just check the first for now, maybe we map them in the future?
		param = parsed_params and parsed_params[1]
		if not param then
			return false
		end
	end
	if type(other_param) == "string" then
		local _, parsed_params = ParseReturnTypeList(other_param)
		other_param = parsed_params and parsed_params[1]
		if not other_param then
			return false
		end
	end

	assert(IsKindOf(param, "ScriptType"))
	assert(IsKindOf(other_param, "ScriptType"))
	-- todo: should we check if the types are valid?
	-- todo: handle optionals

	local my_type = param.TypeName	
	local other_type = other_param.TypeName
	
	if my_type == "any" or other_type == "any" then
		return true
	end
	
	if my_type == "union" or other_type == "union" then
		if my_type == "union" and other_type == "union" then
			return param:EqualTo(other_param)
		end
	
		if my_type == "union" then
			local type_args = param.TypeArguments
			for i, variant in ipairs(type_args) do
				if ParamTypeCanBeAssignedTo(variant, other_param) then
					return true
				end
			end
			return false
		end
		
		-- other_type == "union"
		return false
	end
	
	if my_type == "list" or my_type == "map" or my_type == "tuple" then
		if other_type ~= my_type then
			return false
		end
		if #param.TypeArguments ~= #other_param.TypeArguments then
			return false
		end
	
		local type_args = param.TypeArguments
		for i, arg in ipairs(type_args) do
			local other_param_arg = other_param.TypeArguments[i]
			if not ParamTypeCanBeAssignedTo(arg, other_param_arg) then
				return false
			end
		end
		
		return true
	end
	
	-- Matching preset ids
	if my_type == other_type and my_type == "preset_id" then
		local qualifier = param.TypeQualifier
		local other_qualifier = other_param.TypeQualifier
		-- todo: do presets inherit each other?
		return qualifier == other_qualifier or qualifier == "any" or other_qualifier == "any"
	end

	if my_type == other_type then
		-- todo: check optional
		return true
	end
	
	-- Optionals can be cast to boolean
	if my_type == "boolean" and other_param.Optional then
		return true, "(not not $Param)"
	end
	
	-- Try implicitly casting
	local my_type_full_name = param:GetFullTypeName()
	local other_type_full_name = other_param:GetFullTypeName()
	local other_can_be_cast_to = TypeCastingData[other_type_full_name]
	local cast_pair = false
	if other_can_be_cast_to then
		cast_pair = table.find_value(other_can_be_cast_to, "to", my_type_full_name)
	else
		-- If we didn't find a cast for this type, 
		-- check if any ancestor is castable
		local is_object_class = g_Classes[other_type_full_name]
		if is_object_class then
			local ancestors = is_object_class.__ancestors
			for ancestor, _ in sorted_pairs(ancestors) do
				local ancestor_casts = TypeCastingData[ancestor]
				cast_pair = ancestor_casts and table.find_value(ancestor_casts, "to", my_type_full_name)
				if cast_pair then
					break
				end
			end
		end
	end
	
	if cast_pair then
		return true, cast_pair.code_template, cast_pair.template_view_help
	end
	
	local simple_type = table.find(SimpleTypes, my_type) or table.find(SimpleTypes, other_type)
	if simple_type then -- If types didn't match above
		if (my_type == "nil" and other_type == "boolean") or
			(my_type == "boolean" and other_type == "nil") then
			return true
		end
		
	--[[	if my_type == "preset_id" then
			local qualifier = param.TypeQualifier
			return qualifier == other_type
		end]]
		if other_type == "preset_id" then
			local qualifier = other_param.TypeQualifier
			return qualifier == my_type, "$Param.id"
		end
		
		return false
	end

	-- If any of the two types are user data types, and we didn't match above - it's false
	local user_data_type = UserDataTypes[my_type] or UserDataTypes[other_type]
	if user_data_type then
		return false
	end
	
	-- At this point we are objects
	local my_class = g_Classes[my_type]
	local other_class = g_Classes[other_type]
	if my_class and other_class then
		-- I inherit the other type - yeah I can be assigned to it
		local ancestor = IsKindOf(other_class, my_type)
		if ancestor then return true end
		
		-- The other type inherits me - possible via upcast
		local up_cast = IsKindOf(my_class, other_type)
		if up_cast then
			return true, string.format("(IsKindOf($Param, \"%s\") and $Param)", my_type)
		end
		
		return false
	end
	
	return false
end

function CanObjectBeAssignedToType(obj, param)
	local type_name = param.TypeName
	if type_name == "any" then
		return true
	end
	
	if not param:IsValidType() then
		return false
	end
	
	local isNil = obj == nil or obj == false -- We use these two interchangeably at Haemi
	if isNil then
		return param.Optional or lIsOptionalTypeByDefault(type_name)
	end
	
	local object_type = type(obj)
	local lua_type = param:GetLuaType()
	if lua_type ~= object_type then
		return false
	end
	
	if type_name == "preset_id" then
		local type_qualifier = param.TypeQualifier
		local preset_lists = Presets[type_qualifier] or empty_table

		local id_found = false
		for i, list in ipairs(preset_lists) do
			for i, preset in ipairs(list) do
				if preset.id == obj then
					id_found = true
					break
				end
			end
		end
		
		return id_found
	elseif type_name == "list"  then
		local item_param = param.TypeArguments[1]
		for i, item in ipairs(obj) do
			if not CanObjectBeAssignedToType(item, item_param) then
				return false
			end
		end
		
		return true
	elseif type_name == "map" then
		local key_param = param.TypeArguments[1]
		local value_param = param.TypeArguments[2]
		for key, value in pairs(obj) do
			if not CanObjectBeAssignedToType(key, key_param) then
				return false
			end
			if not CanObjectBeAssignedToType(value, value_param) then
				return false
			end
		end
		
		return true
	elseif type_name == "tuple" then
		local types = param.TypeArguments
		for i, items in ipairs(obj) do
			if #items ~= #types then
				return false
			end
			
			for tupleIndex, item in ipairs(items) do
				if not CanObjectBeAssignedToType(item, types[tupleIndex]) then
					return false
				end
			end
		end
		
		return true
	elseif table.find(SimpleTypes, type_name) then
		return true -- Lua type check has already passed
	elseif type_name == "union" then
		local types = param.TypeArguments
		for _, variant_type in ipairs(types) do
			if CanObjectBeAssignedToType(obj, variant_type) then
				return true
			end
		end
		return false
	end
	
	local user_type_check = UserDataTypes[type_name]
	if user_type_check then
		return user_type_check(obj)
	end

	return IsKindOf(obj, type_name)
end


--- Other Helpers

function DevModeTypeCheck(param_string, ...)
	if not Platform.developer then return true end

	local _, param_meta = ParseParametersList(param_string)
	local params = {...}
	for i, meta in ipairs(param_meta) do
		if not CanObjectBeAssignedToType(params[i], meta) then
			return false, i, meta
		end
	end
	return true
end

function InferTypeOfScriptValue(value, vars_in_scope)
	if type(value) == "string" then	
		-- if it's not a common script, how do we determine type?
		local is_common_script = table.find_value(CommonScriptValues, "value", value)
		if is_common_script and is_common_script.ReturnTypes then
			return is_common_script.ReturnTypes
		end
		
		local var_type = vars_in_scope and vars_in_scope[value]
		if var_type then
			if var_type == true then
				return "any?"
			end
			return var_type
		end
	
		return "any?"
	elseif IsKindOf(value, "ScriptBlock") then
		return value.ReturnTypes
	end
	
	return "any?"
end

PropMetaEditorToTypeDirect = {
	"number",
	"boolean",
	"bool",
	"string",
	"set",
	"range",
	"point"
}
function InferTypeFromPropMeta(prop_meta)
	if not prop_meta then return "any" end
	
	local editor = prop_meta.editor
	
	-- Direct conversion
	if table.find(PropMetaEditorToTypeDirect, editor) then
		return editor
	end
	
	if editor == "text" then
		return "string"
	end
	
	if editor == "preset_id" then
		return string.format("id-%s", prop_meta.preset_class)
	end
	
	-- todo: choice, nested_object, combo, class, lists
	
	return "any"
end

function GetTypeOfTypeArgument(type_string, index)
	local _, parsed_type = ParseParametersList(type_string, "just_types")
	local first = parsed_type[1]
	if not first then return "any?" end
	
	local argument_at_index = first.TypeArguments and first.TypeArguments[index]
	if not argument_at_index then return "any?" end
	return argument_at_index:GetFullTypeName()
end

function AreTypesValid(type_list)
	for i, paramTyp in ipairs(type_list) do
		local _, err = paramTyp:IsValidType()
		if err then
			return false, err
		end
	end
end

function IsParamStringValid(param_string)
	local _, type_list = ParseParametersList(param_string)
	return AreTypesValid(type_list)
end

function IsTypeStringValid(type_string)
	local _, type_list = ParseParametersList(type_string, "just_types")
	return AreTypesValid(type_list)
end

function OnMsg.ClassesBuilt()
	if not Platform.developer then return end

	local descendants = ClassDescendantsList("ScriptSimpleStatement")
	for i, class_name in ipairs(descendants) do
		local script_class = g_Classes[class_name]
		
		local params = script_class.Params
		local _, parsed_params = ParseParametersList(params)
		for i, param in ipairs(parsed_params) do
			if not param:IsValidType() then
				print("Invalid script type '" .. param:GetFullTypeName() .. "' parameter in '" .. class_name .. "'.")
			end
		end
		
		local return_params = script_class.ReturnTypes
		local _, parsed_return_params = ParseParametersList(return_params, "just_types")
		for i, param in ipairs(parsed_return_params) do
			if not param:IsValidType() then
				print("Invalid script type '" .. param:GetFullTypeName() .. "' return type in '" .. class_name .. "'.")
			end
		end
	end
end


--- Testing

function RunParamTypeTestEssential()
	local names, parsed_params, params_as_string
	
	----------------
	-- Basic Types
	----------------
	names, parsed_params = ParseParametersList("count: number , check: bool?,  mission:any")
	assert(#names == 3)
	assert(#parsed_params == 3)
	
	-- Name checks
	assert(names[1] == "count")
	assert(names[2] == "check")
	assert(names[3] == "mission")
	assert(names.together == "count, check, mission")
	for i, param in ipairs(parsed_params) do
		assert(IsKindOf(param, "ScriptParameter"))
		assert(IsKindOf(param, "ScriptType"))
		assert(param.Name == names[i])
	end
	
	-- Verify types
	assert(parsed_params[1].TypeName == "number")
	assert(not parsed_params[1].Optional)
	
	assert(parsed_params[2].TypeName == "boolean") -- Typedef bool to boolean, but serialization should keep the type def name
	assert(parsed_params[2].Optional)

	assert(parsed_params[3].TypeName == "any")
	assert(not parsed_params[3].Optional)
	
	params_as_string = ParsedParamsToList(parsed_params)
	assert(params_as_string == "count:number, check:bool?, mission")
	
	----------------
	-- Objects and Ids
	----------------
	names, parsed_params = ParseParametersList("character:CampaignCharacter , relative_to: CampaignCharacter?, mission:Mission?, tag:id-TagDef?")
	assert(#names == 4)
	assert(#parsed_params == 4)
	
	-- Name checks
	assert(names[1] == "character")
	assert(names[2] == "relative_to")
	assert(names[3] == "mission")
	assert(names[4] == "tag")
	assert(names.together == "character, relative_to, mission, tag")
	for i, param in ipairs(parsed_params) do
		assert(IsKindOf(param, "ScriptParameter"))
		assert(IsKindOf(param, "ScriptType"))
		assert(param.Name == names[i])
	end
	
	-- Verify types
	assert(parsed_params[1].TypeName == "CampaignCharacter")
	assert(not parsed_params[1].Optional)
	
	assert(parsed_params[2].TypeName == "CampaignCharacter")
	assert(parsed_params[2].Optional)

	assert(parsed_params[3].TypeName == "Mission")
	assert(parsed_params[3].Optional)
	
	assert(parsed_params[4].TypeName == "preset_id")
	assert(parsed_params[4].TypeQualifier == "TagDef")
	assert(parsed_params[4].Optional)
	
	params_as_string = ParsedParamsToList(parsed_params)
	assert(params_as_string == "character:CampaignCharacter, relative_to:CampaignCharacter?, mission:Mission?, tag:id-TagDef?")
	
	----------------
	-- Tuples, maps, and lists
	----------------
	names, parsed_params = ParseParametersList("character_list : {CampaignCharacter...}, mission_to_number: {id-MissionDef? -> number}?, tuple_of_stuff:{ number , XWindow }, other_param")
	assert(#names == 4)
	assert(#parsed_params == 4)
	
	-- Name checks
	assert(names[1] == "character_list")
	assert(names[2] == "mission_to_number")
	assert(names[3] == "tuple_of_stuff")
	assert(names[4] == "other_param")
	assert(names.together == "character_list, mission_to_number, tuple_of_stuff, other_param")
	for i, param in ipairs(parsed_params) do
		assert(IsKindOf(param, "ScriptParameter"))
		assert(IsKindOf(param, "ScriptType"))
		assert(param.Name == names[i])
	end
	
	-- Verify types
	assert(parsed_params[1].TypeName == "list")
	assert(not parsed_params[1].Optional)
	assert(#parsed_params[1].TypeArguments == 1)
	assert(parsed_params[1].TypeArguments[1].TypeName == "CampaignCharacter")
	assert(not parsed_params[1].TypeArguments[1].Optional)
	
	assert(parsed_params[2].TypeName == "map")
	assert(parsed_params[2].Optional)
	assert(#parsed_params[2].TypeArguments == 2)
	assert(parsed_params[2].TypeArguments[1].TypeName == "preset_id")
	assert(parsed_params[2].TypeArguments[1].TypeQualifier == "MissionDef")
	assert(parsed_params[2].TypeArguments[1].Optional)
	assert(parsed_params[2].TypeArguments[2].TypeName == "number")
	assert(not parsed_params[2].TypeArguments[2].Optional)

	assert(parsed_params[3].TypeName == "tuple")
	assert(not parsed_params[3].Optional)
	assert(#parsed_params[3].TypeArguments == 2)
	assert(parsed_params[3].TypeArguments[1].TypeName == "number")
	assert(not parsed_params[3].TypeArguments[1].Optional)
	assert(parsed_params[3].TypeArguments[2].TypeName == "XWindow")
	assert(not parsed_params[3].TypeArguments[2].Optional)
	
	assert(parsed_params[4].TypeName == "any")
	assert(not parsed_params[4].Optional)
	
	params_as_string = ParsedParamsToList(parsed_params)
	assert(params_as_string == "character_list:{CampaignCharacter...}, mission_to_number:{id-MissionDef?->number}?, tuple_of_stuff:{number, XWindow}, other_param")
	
	----------------
	-- No type definitions (Legacy)
	----------------
	names, parsed_params = ParseParametersList("a, b, c, d, e")
	assert(#names == 5)
	assert(#parsed_params == 5)
	
	-- Name checks
	assert(names[1] == "a")
	assert(names[2] == "b")
	assert(names[3] == "c")
	assert(names[4] == "d")
	assert(names[5] == "e")
	assert(names.together == "a, b, c, d, e")
	for i, param in ipairs(parsed_params) do
		assert(IsKindOf(param, "ScriptParameter"))
		assert(IsKindOf(param, "ScriptType"))
		assert(param.Name == names[i])
		assert(param.TypeName == "any")
		assert(not param.Optional)
	end
	
	params_as_string = ParsedParamsToList(parsed_params) -- shouldn't add types
	assert(params_as_string == "a, b, c, d, e")
	
	----------------
	-- Union types
	----------------
	names, parsed_params = ParseParametersList("zLevel: number | point? , map: MapObject|Map,  something:   PropertyObject     |  {PropertyObject...}")
	assert(#names == 3)
	assert(#parsed_params == 3)
	
	-- Name checks
	assert(names[1] == "zLevel")
	assert(names[2] == "map")
	assert(names[3] == "something")
	assert(names.together == "zLevel, map, something")
	for i, param in ipairs(parsed_params) do
		assert(IsKindOf(param, "ScriptParameter"))
		assert(IsKindOf(param, "ScriptType"))
		assert(param.Name == names[i])
	end
	
	-- Verify types
	assert(parsed_params[1].TypeName == "union")
	assert(parsed_params[1].Optional)
	assert(#parsed_params[1].TypeArguments == 2)
	assert(parsed_params[1].TypeArguments[1].TypeName == "number")
	assert(parsed_params[1].TypeArguments[2].TypeName == "point")
	
	assert(parsed_params[2].TypeName == "union") -- Typedef bool to boolean, but serialization should keep the type def name
	assert(not parsed_params[2].Optional)
	assert(parsed_params[2].TypeArguments[1].TypeName == "MapObject")
	assert(parsed_params[2].TypeArguments[2].TypeName == "Map")

	assert(parsed_params[3].TypeName == "union")
	assert(not parsed_params[3].Optional)
	assert(parsed_params[3].TypeArguments[1].TypeName == "PropertyObject")
	assert(parsed_params[3].TypeArguments[2].TypeName == "list")
	assert(parsed_params[3].TypeArguments[2].TypeArguments[1].TypeName == "PropertyObject")
	
	params_as_string = ParsedParamsToList(parsed_params)
	assert(params_as_string == "zLevel:number | point?, map:MapObject | Map, something:PropertyObject | {PropertyObject...}")
end

-- Extra tests for hardening the implementation and testing helpers etc.
function RunParamTypeTestExtra()
	-- Validity
	assert(ParseParamType("number"):IsValidType())
	assert(ParseParamType("TextStyle"):IsValidType())
	assert(not ParseParamType("BlaBla"):IsValidType())
	assert(ParseParamType("{TextStyle...}"):IsValidType())
	assert(not ParseParamType("{BlaBla...}"):IsValidType())
	assert(ParseParamType(""):IsValidType()) -- parsed into any

	-- Casting
	assert(ParamTypeCanBeAssignedTo(ParseParamType("number"), ParseParamType("number")))
	-- assert(ParamTypeCanBeAssignedTo(ParseParamType("preset_id"), ParseParamType("string"))) should it be id-any?
	assert(not ParamTypeCanBeAssignedTo(ParseParamType("bool"), ParseParamType("number")))
	assert(not ParamTypeCanBeAssignedTo(ParseParamType("TextStyle"), ParseParamType("UILocationsPreset")))
	assert(ParamTypeCanBeAssignedTo(ParseParamType("TextStyle"), ParseParamType("id-TextStyle")))
	assert(not ParamTypeCanBeAssignedTo(ParseParamType("{TextStyle...}"), ParseParamType("TextStyle")))
	
	-- Object type checks
	assert(CanObjectBeAssignedToType(1, ParseParamType("number")))
	assert(not CanObjectBeAssignedToType(1, ParseParamType("bool")))
	assert(CanObjectBeAssignedToType(nil, ParseParamType("any")))
	assert(not CanObjectBeAssignedToType(nil, ParseParamType("number")))
	assert(CanObjectBeAssignedToType(nil, ParseParamType("number?")))
	assert(CanObjectBeAssignedToType("GedButton", ParseParamType("id-TextStyle")))
	assert(not CanObjectBeAssignedToType("BlaBla", ParseParamType("id-TextStyle")))
	assert(CanObjectBeAssignedToType(TextStyles.GedButton, ParseParamType("TextStyle")))
	assert(CanObjectBeAssignedToType(box(), ParseParamType("box")))
	
	assert(CanObjectBeAssignedToType({ 4, 5, 6 }, ParseParamType("{number...}")))
	assert(not CanObjectBeAssignedToType({ 7, 8, 9 }, ParseParamType("{bool...}")))
	assert(not CanObjectBeAssignedToType({ ["GedButton"] = 1, ["BlaBla"] = 2 }, ParseParamType("{id-TextStyle->number}"))) -- invalid preset id
	assert(CanObjectBeAssignedToType({ ["GedButton"] = 1, ["Console"] = 2 }, ParseParamType("{id-TextStyle->number}")))
	assert(CanObjectBeAssignedToType({ {"GedButton", 1}, {"Console", 2} }, ParseParamType("{id-TextStyle, number}")))
	assert(not CanObjectBeAssignedToType({ {"GedButton", 1}, {"BlaBla", 2} }, ParseParamType("{id-TextStyle, number}")))
	
	-- Union type checks
	assert(ParamTypeCanBeAssignedTo(ParseParamType("{number...}|number"), ParseParamType("{number...}")))
	assert(not ParamTypeCanBeAssignedTo(ParseParamType("{number...}"), ParseParamType("bool|{number...}"))) -- Not possible currently, what if its a bool?
	assert(not ParamTypeCanBeAssignedTo(ParseParamType("{number...}|number"), ParseParamType("bool")))
	assert(ParamTypeCanBeAssignedTo(ParseParamType("{number...}|number"), ParseParamType("{number...}|number")))
	
	assert(ParamTypeCanBeAssignedTo(ParseParamType("id-any"), ParseParamType("id-TextStyle")))
	assert(not ParamTypeCanBeAssignedTo(ParseParamType("id-SoundPreset"), ParseParamType("id-TextStyle")))
end