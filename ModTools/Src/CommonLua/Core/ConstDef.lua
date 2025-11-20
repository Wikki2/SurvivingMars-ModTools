local const_types = { 
	"bool", "number", "number_list", "text", "color", "rgbrm", "set", "string_list", "preset_id", "preset_id_list",
	"point", "box", "range", "prop_table", "nested_obj", "choice", "combo", "property_array" }

local not_number_or_range = function(obj) return obj.type ~= "number" and obj.type ~= "range" end

DefineClass.ConstDef = {
	__parents = { "Preset" },
	properties = {
		{ id = "_", editor = "help", help = "<style GedHighlight>Defined in the Lua code; only the value is editable here.",
			no_edit = function(obj) return not obj.from_lua end,
			buttons = { { name = "Edit Code", func = function(obj) OpenFileLineInHaerald(obj.from_file, obj.from_line) end } },
		},
		{ id = "type", editor = "choice", default = "number", items = const_types, },
		{ id = "value", editor = function(obj) return obj.type end, 
			item_default = function(obj) return obj.type == "number_list" and 0 or "" end, 
			indent = "",
			scale = function(obj) return obj.scale end,
			step = function(obj) return obj.step end,
			slider = function(obj) return obj.slider end,
			min = function(obj) return obj.min end,
			max = function(obj) return obj.max end,
			translate = function(obj) return obj.translate end,
			lines = function(obj) return (obj.multiline or obj.type == "prop_table") and 1 end,
			preset_class = function(obj) return obj.preset_class end,
			class = function(obj) return obj.object_class end,
			auto_expand = true,
			add_prop = function(obj) return obj.add_num end,
			value_key = function(obj) return obj.text_key end,
			prop_key = function(obj) return obj.num_key end,
			prop_name = function(obj) return obj.num_key end,
			prop_default = function(obj) return obj.num_default end,
			prop_min = function(obj) return obj.prop_min end,
			prop_max = function(obj) return obj.prop_max end,
			items = function(obj) return obj.items end,
			from = function(obj) return obj.from end,
			prop_meta_update = function(obj) return obj.prop_meta_update end,
			prop_meta = function(obj) return obj.prop_meta end,
			arbitrary_value = function(obj) return not obj.items end,
			default = function(obj) return GetTypeDefaultValue(obj.type) end,
		},
		{ id = "scale", editor = "choice", default = 1, no_edit = not_number_or_range,
			items = ScalesCombo,
		},
		{ id = "step", name = "Step", editor = "number", default = 1, scale = function(obj) return obj.scale end, no_edit = not_number_or_range, },
		{ id = "slider", name = "Slider", editor = "bool", default = false, no_edit = not_number_or_range, },
		{ id = "min", name = "Min", editor = "number", default = min_int64, scale = function(obj) return obj.scale end, no_edit = not_number_or_range, },
		{ id = "max", name = "Max", editor = "number", default = max_int64, scale = function(obj) return obj.scale end, no_edit = not_number_or_range, },
		{ id = "translate", editor = "bool", default = false, no_edit = function(obj) return obj.type ~= "text" end, },
		{ id = "multiline", editor = "bool", default = false, no_edit = function(obj) return obj.type ~= "text" end, },
		
		{ id = "from", editor = "choice", default = 'Table values',
			items = function(self) return DynamicPropsFromItems end,
			no_edit = function(obj) return obj.type ~= "property_array" end,
		},
		
		{ id = "preset_class", editor = "choice", default = false,
			items = function() return table.keys(Presets, true) end,
			no_edit = function(obj) return obj.type ~= "preset_id_list" and obj.type ~= "preset_id" and obj.from ~= "Preset ids" end,
		},
		{ id = "object_class", name = "class", editor = "class", default = false,
			no_edit = function(obj) return obj.type ~= "nested_obj" end,
			filter = function(classname, classdef) return classdef.StoreAsTable end,
		},
		
		
		{ id = "add_num", name = "Add a number to each item", editor = "bool", default = false,
			no_edit = function(obj) return obj.type ~= "string_list" and obj.type ~= "preset_id_list" end, },
		{ id = "text_key", name = "Text key", editor = "text", default = "text", 
			no_edit = function(obj) return not obj.add_num end },
		{ id = "num_default", name = "Number Default", editor = "number", default = 100,
			no_edit = function(obj) return not obj.add_num end },
		{ id = "num_key", name = "Number key", editor = "text", default = "weight", 
			no_edit = function(obj) return not obj.add_num end },
		{ id = "num_min", name = "Number Min", editor = "number", default = false, 
			no_edit = function(obj) return not obj.add_num end },
		{ id = "num_max", name = "Number Max", editor = "number", default = false, 
			no_edit = function(obj) return not obj.add_num end },
			
		-- help
		{ id = "__", editor = "help", help = "This constant is accessible from Lua as:", },
		{ id = "LuaCode", name = "Lua code", editor = "text", read_only = true, dont_save = true, default = "",
			buttons = { { name = "Copy", func = function(obj) CopyToClipboard(obj:GetLuaCode()) GedDisplayTempStatus("clipboard", "Copied to clipboard") end } },
		},
		{ id = "items", editor = "expression", default = false, params = "self, prop",
			no_edit = function(obj) return obj.type ~= "string_list" and obj.type ~= "choice" and obj.type ~= "combo" and obj.type ~= "property_array" and obj.type ~= "set" end,
		},
		{ id = "prop_meta_update", editor = "expression", default = false, params = "self, prop_meta",
			no_edit = function(obj) return obj.type ~= "property_array" end,
		},
		{ id = "prop_meta", editor = "expression", default = false, params = "self, prop",
			no_edit = function(obj) return obj.type ~= "property_array" end,
		},
	},
	EditorView = Untranslated("<id> <color GedName><ValueText><color 128 128 128><opt(u(save_in), ' - ', '')><color 0 128 0><opt(u(Comment),' ','')>"),
	EditorMenubarName = "Consts",
	EditorMenubar = "Editors.Lists",
	EditorIcon = "CommonAssets/UI/Icons/pi.png",
	Documentation = "Allows modifying the global constants used by the game.",
	
	-- for constants defined from the Lua code
	from_file = false,
	from_line = false,
	default_value = false,
	default_scale = false,
}

function OnMsg.ClassesGenerate()
	DefineModItemPreset("ConstDef", {
		EditorName = "Constant",
		EditorSubmenu = "Gameplay",
		GetCodeFileName = function()
			return "__const.lua"
		end
	})
end

function OnMsg.ClassesPostprocess()
	for _, prop in ipairs(ConstDef.properties) do
		if prop.id ~= "value" and prop.id ~= "scale" and prop.id ~= "LuaCode" then
			prop.read_only = prop.read_only or function(obj) return obj.from_lua end
		end
	end
end

GlobalConstGroups = {
	Default = "const",
	const = true,
	hr = true,
	config = true,
	ArtSpecConfig = true,
}
local function GetGlobalGroup(group)
	local global = GlobalConstGroups[group] or GetMetatableName(rawget(_G, group)) == "var_table"
	if global then
		if type(global) == "string" then
			return global
		end
		return group
	end
end
local function GetConstGroup(group)
	local tbl
	local global = GetGlobalGroup(group)
	if global then
		tbl = rawget(_G, global) or {}
		_G[global] = tbl
	else
		tbl = const[group] or {}
		const[group] = tbl
	end
	return tbl
end

function ConstDef:GetLuaCode()
	local group = self.group
	local global = GetGlobalGroup(group)
	if global then
		return string.format("%s.%s", global, self.id)
	end
	local accessor = group:find("%s") and string.format('["%s"]', group) or string.format(".%s", group)
	return string.format("const%s.%s", accessor, self.id)
end

function ConstDef:GetError()
	if GetGlobalGroup(self.group) and (self.id or "") == "" then
		return "Global consts need a name"
	end
end

function ConstDef:GetDefaultPropertyValue(prop, prop_meta)
	if prop == "value" then
		if self.from_lua then
			return self.default_value
		end
		return GetTypeDefaultValue(self.type)
	end
	if self.from_lua and prop == "scale" then
		return self.default_scale
	end
	return Preset.GetDefaultPropertyValue(self, prop, prop_meta)
end

function GetTypeDefaultValue(type)
	type = type or "number"
	if type == "number" then
		return 0
	elseif type == "text" then
		return ""
	elseif type == "color" then
		return white
	elseif type == "bool" then
		return true
	elseif type == "point" then
		return point30
	elseif type == "box" then
		return box30
	elseif type == "range" then
		return range00
	end
	return false
end

function ConstDef:GetValueText()
	local value = self.value
	local t = self.type
	if t == "number" then
		return FormatNumberProp(tonumber(value) or 0, self.scale)
	elseif t == "color" then
		return FormatColorProp(value)
	elseif t == "range" then
		return FormatRangeProp(value, self.scale)
	elseif t == "preset_id" then
		return value or ""
	elseif t == "prop_table" or t == "property_array" or t == "preset_id_list" or t == "string_list" then
		return type(value) == "table" and next(value) and "{...}" or ""
	elseif t == "nested_obj" then
		return type(value) == "table" and value.class or ""
	end
	return ValueToStr(value)
end

function ConstDef:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "translate" then
		self:UpdateLocalizedProperty("value", self.translate)
	end
	if prop_id == "type" then
		self.value = GetTypeDefaultValue(self.type)
		self.add_prop = nil
	end
	if prop_id == "slider" and self.slider then
		if self.min == ConstDef.min then self.min = 0 end
		if self.max == ConstDef.max then self.max = 100 * (const.Scale[self.scale] or self.scale) end
	end
end

function ConstDef:GetSavePath(save_in)
	save_in = save_in or self.save_in
	if save_in == "" then return "Lua/__const.lua" end
	if save_in == "Common" then return "CommonLua/Data/__const.lua" end
	if save_in:starts_with("Libs/") then return string.format("CommonLua/%s/Data/__const.lua", save_in) end
	if save_in:starts_with("Mod/") then return string.format("%s/__const.lua", save_in) end
	return string.format("svnProject/Dlc/%s/Code/__const.lua", save_in)
end

function ConstDef:ShouldCleanPropForSave(id, prop_meta, value)
	if id == "value" then
		return
	end
	return Preset.ShouldCleanPropForSave(self, id, prop_meta, value)
end

function ConstDef:GetSaveData(file_path, presets, code_pstr)
	local code = code_pstr or pstr(exported_files_header_warning, 16384)
	for idx, preset in ipairs(presets) do
		if not preset.from_lua or ValueToLuaCode(preset.value) ~= ValueToLuaCode(preset.default_value) then
			local restore_meta
			if preset.type == "nested_obj" then
				local class = ObjectClass(preset.value)
				if class then
					assert(preset.value.StoreAsTable)
					restore_meta = getmetatable(preset.value)
					setmetatable(preset.value, nil)
				end
			end
			local restore_data
			if preset.from_lua then
				-- only save the editable values for consts defined with DefineConstFromCode
				local copy = setmetatable({}, g_Classes.ConstDef)
				table.set_values(copy, preset, "id", "group", "value", "scale", "type", "Comment")
				preset = copy
			else
				restore_data = preset:CleanupForSave()
			end
			
			-- clear defaults
			if not preset.translate then preset.translate = nil end
			if not preset.preset_class then preset.preset_class = nil end
			if preset.scale == 1 then preset.scale = nil end
			if preset.group == ConstDef.group then preset.group = nil end
			if preset.id == "" then preset.id = nil end
			if preset.Comment == "" then preset.Comment = nil end
			if preset.type == "number" then preset.type = nil end
			if preset.save_in == "" then preset.save_in = nil end
			
			code:append("DefineConst")
			preset:GenerateLocalizationContext(preset)
			TableToLuaCode(preset, nil, code)
			code:append("\n")
			
			if restore_meta then
				setmetatable(preset.value, restore_meta)
			end
			if restore_data then
				preset:RestoreAfterSave(restore_data)
			end
		end
	end
	return code
end

local DontReset = {}

if FirstLoad then
	Presets = rawget(_G, "Presets") or {}
	PresetsLoadingFileName = false
	g_PresetLastSavePaths = rawget(_G, "g_PresetLastSavePaths") or {}
else
	DontReset = { hr = true }
end

-- as Lua is reloaded, invalididate the constants, ensuring a Lua crash if a constant is used before it is defined via DefineConstXXX
function ResetConstants()
	for _, group in ipairs(Presets.ConstDef) do
		if not DontReset[group] then
			for _, preset in ipairs(group) do
				local const_group = GetConstGroup(preset.group)
				if rawget(const_group, preset.id) ~= nil then -- might be a LuaVar table (set up with SetupVarTable)
					const_group[preset.id] = nil
				end
			end
		end
	end
	local old_presets = Presets.ConstDef
	Presets.ConstDef = {}
	return old_presets
end

local old_root = ResetConstants()
local groups = Presets.ConstDef
local const = const
function DefineConst(obj)
	local group_name = obj.group or "Default"
	assert(obj.group ~= "")
	local group = groups[group_name]
	if group then
		group[#group + 1] = obj
	else
		group = { obj }
		groups[group_name] = group
		groups[#groups + 1] = group
	end
	local const_group = GetConstGroup(group_name)
	local value = obj.value
	if value == nil then
		value = GetTypeDefaultValue(obj.type) -- classes are not yet build at this point
	end
	local id = obj.id or ""
	local old_value
	if id == "" then
		const_group[#const_group + 1] = value
	else
		old_value = const_group[id]
		if old_value == nil or not DontReset[group_name] then
			const_group[id] = value
		end
		group[id] = obj
	end
	g_PresetLastSavePaths[obj] = PresetsLoadingFileName
	return old_value
end

-- compatibility
LoadCommonConsts = empty_func
LoadDlcConsts = empty_func

local function loadconsts(filename, fenv)
	if not io.exists(filename) then return end
	PresetsLoadingFileName = filename
	dofile(filename, fenv)
	PresetsLoadingFileName = false
end

function LoadConsts()
	-- common consts
	loadconsts("CommonLua/Data/__const.lua")
	ForEachLib("", function (lib, path)
		loadconsts(path .. "__GameConst.lua")
		loadconsts(path .. "Data/__const.lua")
	end)
	
	-- project consts
	loadconsts("Lua/__GameConst.lua")
	loadconsts("Lua/__const.lua")
	
	-- DLC consts
	for _, dlc_folder in ipairs(rawget(_G, "DlcFolders")) do
		loadconsts(dlc_folder .. "/Code/__const.lua")
	end
	
	-- Mod consts
	for _, mod in ipairs(config.Mods and rawget(_G, "ModsLoaded")) do
		loadconsts(mod.content_path .. "__const.lua", mod.env)
	end
	Msg("LoadConsts")
end

if not Platform.ged then
	LoadConsts() -- load constants as early as possible, so their values (possibly project-redefined) can be used on the global Lua scope
end

function OnMsg.PresetSave(class)
	local classdef = g_Classes[class]
	if IsKindOf(classdef, "ConstDef") then
		DelayedCall(nil, 0, ReloadLua) -- handles the case where a ConstDef preset for a const, defined from the Lua code, was deleted
	end
end

local function FixConstMetatables()
	ForEachPresetExtended("ConstDef", function(preset, group, ConstDef)
		local mod = GetModFromSaveIn(preset.save_in)
		if mod then
			setmetatable(preset, ModItemConstDef)
			preset:SetMod(mod)
			if mod:ItemsLoaded() then
				mod:ReplaceModItem(preset)
			else
				mod.consts = table.create_add(mod.consts, preset)
			end
		else
			setmetatable(preset, ConstDef)
		end
		if preset.type == "nested_obj" and type(preset.value) == "table" then
			local classdef = g_Classes[preset.object_class]
			assert(classdef)
			setmetatable(preset.value, classdef)
		end
	end, ConstDef)
	
	ConstDef:SortPresets()
	GedRebindRoot(old_root, Presets.ConstDef)
end

OnMsg.ClassesBuilt = FixConstMetatables
ConstDef.OnDataReloaded = FixConstMetatables

function GetConst(group, name, default)
	local tbl = const[group]
	local value = tbl and tbl[name]
	if value == nil then
		printf("once", "No such const: %s.%s", group, name)
		return default
	end
	return value
end


-- Use to define a constant and its default value from Lua code.
-- It appears in the ConstDef editor, and its value can be tweaked from there.
function DefineConstFromCode(obj)
	assert(Loading)
	
	local def_scale, def_value = obj.scale, obj.value
	local group = groups[obj.group]
	local preset = group and group[obj.id]
	if preset then -- const was redefined from the Const editor, and has been loaded from file
		preset.Comment = obj.Comment
		obj = preset -- use the value/scale from the redefined Const preset; fill in rest of the data in it
	end
	
	local info = debug.getinfo(3)
	obj.from_lua = true
	obj.from_file = info.short_src
	obj.from_line = info.currentline
	obj.default_value = def_value
	obj.default_scale = def_scale
	if not preset then
		local old_value = DefineConst(obj)
		if old_value ~= nil and old_value ~= obj.value then
			assert(false, string.format("%s redefined with a different value, likely as LuaVar in C++ and then in Lua.", ConstDef.GetLuaCode(obj)))
		end
	end
	return obj.value
end

function DefineConstIntScaled(group, id, value, scale, comment, min, max, slider, step)
	return DefineConstFromCode{ type = "number", group = group, id = id, value = value, scale = scale, Comment = comment, min = min, max = max, slider = slider, step = step, }
end

function DefineConstInt(group, id, value, scale, comment, min, max, slider, step)
	if not scale or scale == "" then scale = 1 end
	assert(type(scale) ~= "string" or const.Scale[scale]) -- maybe const.Scale is not yet defined for the scale you are trying to use
	local scale_num = (const.Scale[scale] or tonumber(scale) or 1)
	value = value * scale_num
	min = min and min * scale_num or nil
	max = max and max * scale_num or nil
	step = step and step * scale_num or nil
	return DefineConstIntScaled(group, id, value, scale, comment, min, max, slider, step)
end

function DefineConstRangeScaled(group, id, value, scale, comment, min, max, slider, step)
	return DefineConstFromCode{ type = "range", group = group, id = id, value = value, scale = scale, Comment = comment, min = min, max = max, slider = slider, step = step, }
end

function DefineConstRange(group, id, value, scale, comment, min, max, slider, step)
	if not scale or scale == "" then scale = 1 end
	assert(type(scale) ~= "string" or const.Scale[scale])
	local scale_num = (const.Scale[scale] or tonumber(scale) or 1)
	value = value * scale_num
	min = min and min * scale_num or nil
	max = max and max * scale_num or nil
	step = step and step * scale_num or nil
	return DefineConstRangeScaled(group, id, value, scale, comment, min, max, slider, step)
end

function DefineConstString(group, id, value, comment)
	return DefineConstFromCode{ type = "text", group = group, id = id, value = value, Comment = comment }
end

function DefineConstBool(group, id, value, comment)
	return DefineConstFromCode{ type = "bool", group = group, id = id, value = value, Comment = comment }
end

function DefineConstColor(group, id, value, comment)
	return DefineConstFromCode{ type = "color", group = group, id = id, value = value, Comment = comment }
end

function DefineConstObject(class, group, id, value, comment)
	return DefineConstFromCode{ type = "nested_obj", object_class = class, group = group, id = id, value = value, Comment = comment }
end

function DefineConstType(ctype, group, id, value, comment)
	return DefineConstFromCode{ type = ctype, group = group, id = id, value = value, Comment = comment }
end
