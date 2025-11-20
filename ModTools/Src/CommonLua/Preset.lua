-- Presets
-- Inherit preset class, if GedEditor is provided, a menu entry is created for editing
-- Presets[class] - the array part is a list of all preset groups, the name part maps to group by name
-- Presets[class][group] - the array part is a list of all presets in the group, the name part maps to preset by name
-- Presets[class][group][id] - the preset of <class> with <group> and <id>
-- Preset.id - unique id within the group
-- Preset.group - group id
DefineClass.Preset = {
	__parents = { "GedEditedObject", "Container", "InitDone" },
	properties = {
		{ category = "Preset", id = "Group", editor = "combo", default = "Default", 
			items = function(obj)
				local group_class = g_Classes[obj.PresetGroupPreset]
				if group_class then
					assert(_G[group_class.GlobalMap]) -- groups need to have unique ids
					return PresetsCombo(group_class.PresetClass or group_class.class)()
				else
					return PresetGroupsCombo(obj.PresetClass or obj.class)()
				end
			end,
			validate = function(self, group)
				-- presets in the new group must not have the same id
				local preset = table.get(Presets, self.PresetClass or self.class, group, self.id)
				if preset and preset ~= self and preset.save_in == self.save_in then
					return "A preset with the same id exists in the target group."
				end
				local group_class = g_Classes[self.PresetGroupPreset]
				if group_class then
					local map = _G[group_class.GlobalMap]
					assert(map) -- preset's group class must have a global map
					if not map or not map[group] then
						return "Preset group doesn't exist."
					end
				elseif group == "" then
					return "Preset group can't be empty."
				end
			end,
			no_edit = function (obj) return not obj.HasGroups or obj.GroupByProperty end, 
			buttons = function(self) return g_Classes[self.PresetGroupPreset] and {{ name = "Open Editor", icon = "CommonAssets/UI/Ged/explorer.tga", func = "EditGroupPreset" }} end,
		},

		{ category = "Preset", id = "Id", editor = function(obj)
			if obj.GetIdChoiceItems then
				return "choice"
			end
			return "text"
		end, default = "", items = function(obj) return obj.GetIdChoiceItems and obj:GetIdChoiceItems() or false end, validate = function(self, value) 
			-- ids must be valid identifiers
			if type(value) ~= "string" or not value:match(self.PresetIdRegex) then
				return "Id must be a valid identifier (starts with a letter, contains letters/numbers/_ only)."
			end
			
			return self:IsIdTaken(value)
		end},

		{ category = "Preset", id = "SaveIn", name = "Save in", editor = "choice", default = "", 
			items = function(obj) return obj:GetPresetSaveLocations() end, buttons = IsFSUnpacked() and {{name = "Locate", func = "DbgOpenFolder"}},
			read_only = function(obj) return obj:IsSaveInReadOnly() end, },
		{ category = "Preset", id = "SortKey", name = "Sort key", editor = "number", default = 0, 
			no_edit = function(obj) return not obj.HasSortKey end, 
			dont_save = function(obj) return not obj.HasSortKey end,
			help = "An arbitrary number used to sort items in ascending order" },
		{ category = "Preset", id = "Parameters", name = "Parameters", editor = "nested_list",
			base_class = "PresetParam", default = false, no_edit = function(self) return not self.HasParameters end,
			help = "Create named parameters for numeric values and use them in multiple places.\n\nFor example, if an event checks that an amount of money is present, subtracts this exact amount, and displays it in its text, you can create an Amount parameter and reference it in all three places. When you later adjust this amount, you can do it from a single place.\n\nThis can prevent omissions and errors when numbers are getting tweaked later.",
		},
		-- hidden property for param bindings, injected to all subobjects for saving purposes
		{ id = "param_bindings", editor = "prop_table", default = false, no_edit = true,
			inject_in_subobjects = function(self) return self.HasParameters end, },
		{ category = "Preset", id = "Comment", name = "Comment", editor = "text", default = "", 
			lines = 1, max_lines = 10 },
		{ category = "Preset", id = "TODO", name = "To do", 
			editor = "set", default = false, 
			no_edit = function(self) return not self.TODOItems end, 
			dont_save = function(self) return not self.TODOItems end, 
			items = function (self) return self.TODOItems end, },
		{ category = "Preset", id = "Obsolete", name = "Disabled / obsolete", editor = "bool", default = false, 
			no_edit = function(self) return not self.HasObsolete end, 
			dont_save = function(self) return not self.HasObsolete end, 
			help = "Obsolete presets are kept for backwards compatibility and should not be visible in the game", },
		{ category = "Preset", id = "Documentation", editor = "documentation", dont_save = true, sort_order = 9999999 }, -- display collapsible Documentation at this position
		{ id = "CrossRef", name = "Cross ref", editor = "string_list", default = false, sort_order = 99000,
			read_only = true, dont_save = true, no_validate = true, no_edit = function(self) return #self.CrossRefPresets == 0 end,
			per_item_buttons = {{name = "Open Editor", icon = "CommonAssets/UI/Ged/explorer.tga", func = "OpenCrossRef", read_only = false, }}, },
		{ category = "Preset", id = "from_code", name = "From Code", editor = "bool", default = false, read_only = true, dont_save = true, no_edit = function(self) return not self.from_lua end },
	},
	group = "Default",
	id = "",
	save_in = "",

	StoreAsTable = true, -- to optimize loading times
	PropertyTranslation = false,
	PersistAsReference = true, -- when true preset instances will only be referenced by savegames, if false used preset instance data will be saved
	UnpersistedPreset = false, -- a special preset ID used as a fallback if a preset is missing during savegame loading
	__hierarchy_cache = true,
	
	-- preset settings
	PresetIdRegex = "^[%w_+-]*$",
	HasGroups = true,
	PresetGroupPreset = false,
	GroupByProperty = false, -- specify a string property to serve as the preset group
	HasSortKey = false,
	HasParameters = false,
	HasObsolete = false,
	PresetClass = false, -- override preset class
	FilePerGroup = false, -- save each preset group in a separate file
	SingleFile = true, -- save in a single file or each preset in its own file (if FilePerGroup is false)
	LocalPreset = false, -- if set the file will not be added to subversion
	GlobalMap = false, -- if set the ids will be globally unique and stored in this global table
	FilterClass = false,
	SubItemFilterClass = false,
	AltFormat = "", -- an alternative format string for the preset tree panel in Ged, e.g. to show presets by display name instead of id
	HasCompanionFile = false,
	GeneratesClass = false,
	TODOItems = false,
	NoInstances = false, -- if true, do not allow instantiating the preset in the editor; non-inheritable member
	RequiresLib = false, -- saved presets won't load unless the lib is present

	-- Ged editor settings
	GedEditor = "PresetEditor",
	SingleGedEditorInstance = true, -- at most one editor can be opened at any time
	EditorTreeStartsCollapsed = false, -- enable for Ged performance boost (creating 1000s of XTree nodes in Ged is very slow)
	EditorMenubarName = "", -- name of editor in dev menu, empty string means "use the class name"
	EditorMenubarSortKey = "",
	EditorShortcut = false, -- shortcut to editor
	EditorIcon = false, -- icon of the dev menu entry
	EditorMenubar = "Editors", -- position in the dev menu
	EditorName = false, -- name as viewed inside the editors, e.g. name in the menu for creating a new object/subitem
	EditorCommentColor = "<color 0 128 0>",
	EditorView = Untranslated("<EditorViewPresetPrefix><conditional_color(Obsolete,def(id,'[unnamed preset]'),128,128,128)><EditorViewPresetPostfix><EditorViewTODO><EditorViewInherit><EditorCommentColor><opt(u(Comment),' ','')><color 128 128 128><opt(u(save_in),' - ','')>"),
	EditorViewInherit = "",
	EditorViewPresetPrefix = "",
	EditorViewPresetPostfix = Untranslated("<GetCrossRefText>"),
	EditorCustomActions = false,
	GedTextPreviewTemplate = false, -- set custom preview rollover window template for T texts (as they are edited)
	ShowUnusedPropertyWarnings = false,
	
	EnableReloading = true,
	ValidateAfterSave = false,
	AppearInPresetId = true,
	
	FetchListFromOwner = empty_func, -- function Preset:FetchListFromOwner(owner)
	AddToOwner = empty_func, -- function Preset:AddToOwner(target, ...)
	RemoveFromOwner = empty_func, -- function Preset:RemoveFromOwner(target, ...)
	
	IsSaveInReadOnly = empty_func,
}

if FirstLoad then
	g_PresetParamCache = setmetatable({}, weak_keys_meta)
	g_PresetLastSavePaths = rawget(_G, "g_PresetLastSavePaths") or setmetatable({}, weak_keys_meta)
	g_PresetAllSavePaths = setmetatable({}, weak_keys_meta)
	g_PresetDirtySavePaths = {}
	g_PresetFileTimestampAtSave = {}
	g_PresetCurrentLuaFileSavePath = false
	g_PresetForbidSerialize = false
	g_PresetRefreshingFunctionValues = false
	g_PendingPresetImageAdds = false
	PresetsLoadingFileName = false
end

function Preset:GatherEditorCustomActions(actions)
	table.iappend(actions, self.EditorCustomActions) 
end

function Preset:GetEditorView()
	return self.EditorView
end

function Preset:GetPresetRolloverText()
end

function Preset:GetPresetStatusText()
	return ""
end

function Preset:IsReadOnly()
	return config.ModdingToolsInUserMode
end

function Preset:IsOpenInGed()
	if Platform.cmdline then return end
	local presets = Presets[self.PresetClass or self.class]
	return not not GedObjects[presets] or not not GedObjects[self]
end

function Preset:SkipValidation()
	return self.Obsolete
end

AutoResolveMethods.IsOpenInGed = "or"

local function CheckPresetSerialize(obj)
	local class, group, id = obj.PresetClass or obj.class, obj.group, obj.id
	local preset = table.get(Presets, class, group, id)
	if not preset then
		return false, "Trying to net serialize a missing preset!"
	end
	if preset ~= obj then
		if obj.Instance then
			return false, "Trying to net serialize a preset instance!"
		end
		if not table.equal_values(obj, preset) then
			return false, "Trying to net serialize a modified preset!"
		end
	end
	return true
end

function Preset.__serialize(obj)
	assert(CheckPresetSerialize(obj))
	local class, group, id = obj.PresetClass or obj.class, obj.group, obj.id
	return "Preset", { class, group, id }
end

function Preset.__unserialize(data)
	local class, group, id = data[1], data[2], data[3]
	local preset = table.get(Presets, class, group, id)
	assert(preset, "Trying to net unserialize a missing preset!")
	return preset
end

function Preset:Done()
	local id = self.id
	local groups = Presets[self.PresetClass or self.class]
	local presets = groups[self.group]
	if presets then
		table.remove_entry(presets, self)
		if presets[id] == self then
			presets[id] = nil
			--restore old preset
			for i = #presets,1,-1 do
				local preset_i = presets[i]
				if preset_i ~= self and preset_i.id == id then
					presets[id] = preset_i
					break
				end
			end
		end
		if #presets == 0 then
			table.remove_entry(groups, presets)
			groups[self.group] = nil
		end
	end
	
	local global = rawget(_G, self.GlobalMap)
	if global and global[id] == self then
		global[id] = nil
		--restore old preset
		for i = #groups,1,-1 do
			local group_i = groups[i]
			for j = #group_i,1,-1 do
				local preset_j = group_i[j]
				if preset_j ~= self and preset_j.id == id then
					global[id] = preset_j
					goto found
				end
			end
		end
		::found::
	end
	
	ObjModifiedDelayed(Presets[self.PresetClass or self.class])
end

function Preset:SetGroup(group)
	if g_PresetRefreshingFunctionValues then -- reloading after save to refresh function values with correct debug info
		self.group = group
		return
	end
	
	assert(type(group) == "string")
	group = group ~= "" and group or "Default"
	local id = self.id
	local groups = Presets[self.PresetClass or self.class]
	local presets = groups[self.group]
	if presets then
		table.remove_entry(presets, self)
		if presets[id] == self then
			presets[id] = nil
			--restore old preset
			for i=#presets,1,-1 do
				local preset_i = presets[i]
				if preset_i ~= self and preset_i.id == id then
					presets[id] = preset_i
					break
				end
			end
		end
		if #presets == 0 then
			table.remove_entry(groups, presets)
			groups[self.group] = nil
		end
	end
	self.group = group
	presets = groups[group]
	local open_in_ged = self:IsOpenInGed()
	if not presets then
		presets = {}
		groups[group] = presets
		groups[#groups + 1] = presets
		if open_in_ged then
			UpdateParentTable(presets, groups)
		end
	end
	presets[#presets + 1] = self
	if id ~= "" then
		presets[id] = self
		if open_in_ged then
			UpdateParentTable(self, presets, "recursive")
		end
	end
	ObjModified(groups)
end

function Preset:GetGroup()
	return self.group
end

function Preset:SetId(id)
	if g_PresetRefreshingFunctionValues then -- reloading after save to refresh function values with correct debug info
		self.id = id
		return
	end
	
	assert(type(id) == "string")
	local groups = Presets[self.PresetClass or self.class]
	local old_id = self.id
	local global = rawget(_G, self.GlobalMap)
	if global then
		if global[old_id] == self then
			global[old_id] = nil
			--restore old preset
			for i=#groups,1,-1 do
				local group_i = groups[i]
				for j=#group_i,1,-1 do
					local preset_j = group_i[j]
					if preset_j ~= self and preset_j.id == old_id then
						global[old_id] = preset_j
						goto found
					end
				end
			end
			::found::
		end
		if id ~= "" then
			local existing = global[id]
			if existing and existing ~= self then
				assert(self:GetSaveIn() ~= existing:GetSaveIn(),
					string.format("Multiple copies of presets with id %s exist in %s.", id, self.save_in))
			end
			global[id] = self
		end
	end
	local presets = groups[self.group]
	local open_in_ged = self:IsOpenInGed()
	if presets then
		if presets[old_id] == self then
			presets[old_id] = nil
			--restore old preset
			for i=#presets,1,-1 do
				local preset_i = presets[i]
				if preset_i ~= self and preset_i.id == old_id then
					presets[old_id] = preset_i
					break
				end
			end
		end
	else
		assert(false, "You should call :Register() on new presets")
		presets = { }
		groups[self.group] = presets
		groups[#groups + 1] = presets
		if open_in_ged then
			UpdateParentTable(presets, groups)
		end
	end
	self.id = id
	if id ~= "" then
		presets[id] = self
		if open_in_ged then
			UpdateParentTable(self, presets, "recursive")
		end
	end
end

function Preset:GetId()
	return self.id
end

function Preset:SetSaveIn(save_in)
	self.save_in = save_in ~= "" and save_in or nil
end

function Preset:GetSaveIn()
	return self.save_in
end

function Preset:GetSaveLocationType()
	local save_in = self:GetSaveIn()
	if save_in == "Common" or save_in == "Ged" or save_in:starts_with("Lib") then
		return "common"
	end
	return "game"
end

function GetDefaultSaveLocations()
	local locations = DlcComboItems{ text = "Common", value = "Common" }
	local libs = {}
	ForEachLib(nil, function(lib, path, libs)
		libs[#libs + 1] = { text = "lib " .. lib, value = "Libs/" .. lib }
	end, libs)
	table.sortby_field(libs, "text")
	return table.iappend(locations, libs)
end

function IsSaveLocationActive(loc)
	if (loc or "") == "" or loc == "Common" then return true end
	local loc_type, loc_name = loc:match("^([%w_]+)/([%w_]+)$")
	if not loc_type then
		return IsDlcAvailable(loc)
	end
	if loc_type == "Libs" then
		return Libs[loc_name]
	elseif loc_type == "Mod" then
		return table.find(ModsLoaded, "id", loc_name)
	end
end

function Preset:GetPresetSaveLocations()
	return GetDefaultSaveLocations()
end

function Preset:PostLoadPresets(presets) -- this is called once per class with all presets as parameter
	self:SortPresets()
	for _, group in ipairs(presets) do
		for _, preset in ripairs(group) do -- reverse pairs allows PostLoad to change the preset group
			assert(type(Platform.developer) ~= "nil" or not IsFSUnpacked() or g_PresetLastSavePaths[preset] ~= nil, "A preset didn't register the file it was loaded from; use LoadPresetXXX functions to load presets.\n\nThis problem could lead to saving issues when the preset's save location changes.")
			preset:PostLoad()
		end
	end
end

function Preset:PostLoad()
	if #self.Parameters > 0 then
		local cache = {}
		for _, param in ipairs(self.Parameters) do
			cache[param.Name] = param.Value
		end
		g_PresetParamCache[self] = cache
	end
	
	if self.GroupByProperty then
		local group = self:GetProperty(self.GroupByProperty)
		group = (not group or group == "") and "Default" or group
		if group and group ~= self.group then
			self:SetGroup(group)
			self:MarkDirty()
		end
	end
end

function Preset:GetParameterValue(key)
	local cache = g_PresetParamCache[self]
	if cache then
		return cache[key]
	end
	-- the cache will fail if 'self' is restored from a savegame as a table or if self is an instance
	local param = table.find_value(self.Parameters, "Name", key)
	return param and param.Value
end

function Preset:ResolveValue(key)
	local value = self:GetProperty(key)
	if not value then
		return self:GetParameterValue(key)
	end
	return value
end

function Preset:Register(id)
	local group = self.group
	local groups = Presets[self.PresetClass or self.class]
	local presets = groups[group]
	local open_in_ged = self:IsOpenInGed()
	if not presets then
		presets = {}
		groups[group] = presets
		groups[#groups + 1] = presets
		if open_in_ged then
			UpdateParentTable(presets, groups)
		end
	end
	presets[#presets + 1] = self
	
	id = id or self.id
	if id ~= "" then
		presets[id] = self
		if open_in_ged then
			UpdateParentTable(self, presets, "recursive")
		end
		local global = rawget(_G, self.GlobalMap)
		if global then
			global[id] = self
		end
	end
end

-- The preset has just been saved; update its function values from
-- reloaded_obj, so the resaved functions have correct debug info.
function preset_reset_fn_values(preset, reloaded_obj)
	for k, v in pairs(preset) do
		local reloaded_value = reloaded_obj[k]
		if type(v) == "table" and type(reloaded_value) == "table" and k ~= "_G" and not MembersReferencingParents[k] then
			preset_reset_fn_values(v, reloaded_value)
		elseif type(v) == "function" and type(reloaded_value) == "function" then
			preset[k] = reloaded_value
		end
	end
end

function Preset:FindOriginalPreset()
	local presets = Presets[self.PresetClass or self.class][self.group]
	for _, original_preset in ipairs(presets) do
		if original_preset.id == self.id and original_preset.save_in == self.save_in then
			return original_preset
		end
	end
end

function Preset:RefreshFunctionValues()
	local original_preset = self:FindOriginalPreset()
	assert(original_preset, "Unable to find a preset that was just saved")
	if original_preset then
		preset_reset_fn_values(original_preset, self)
		original_preset:MarkClean()
	end
end

function IsModPath(path)
	return string.match(path, "Mod/([^/]+)/(.+)")
end
local IsModPath = IsModPath

-- set up special functions for loading presets, so we can capture the filenames they are loaded from
local function instrument_loading(fn_name)
	return function(...)
		local old_fn = dofile
		dofile = function(name, fenv)
			if IsModPath(name) and not fenv then
				assert(false, "Mod presets should be loaded with fenv")
				return
			end
			PresetsLoadingFileName = name
			old_fn(name, fenv)
			PresetsLoadingFileName = false
		end
		_G[fn_name](...)
		dofile = old_fn
	end
end

LoadPresetFiles = instrument_loading("dofolder_files")
LoadPresetFolders = instrument_loading("dofolder_folders")
LoadPresetFolder = instrument_loading("dofolder")
LoadPresets = function(name, fenv)
	if IsModPath(name) and not fenv then
		assert(false, "Mod presets should be laoded with fenv")
		return
	end
	PresetsLoadingFileName = name
	pdofile(name, fenv)
	PresetsLoadingFileName = false
end

function Preset:StoreLoadedFromPaths()
	if PresetsLoadingFileName and Platform.developer and not Platform.cmdline and not Platform.console and self.class ~= "DLCPropsPreset" then
		g_PresetLastSavePaths[self] = PresetsLoadingFileName
		
		local save_paths = self:GetCompanionFilesList(PresetsLoadingFileName)
		if save_paths then
			for key, name in pairs(save_paths) do
				if key ~= "" and not io.exists(name) then
					assert(false, string.format("Missing auto-generated file\n%s\n\nTry resaving presets to regenerate it.", name))
				end
			end
			save_paths[false] = g_PresetLastSavePaths[self] -- main preset file
			g_PresetAllSavePaths[self] = save_paths
		end
	end
end

function Preset:__fromluacode(data, arr)
	local obj
	if self.StoreAsTable then
		obj = self:new(data)
		if g_PresetRefreshingFunctionValues then -- reloading after save to refresh function values with correct debug info
			obj:RefreshFunctionValues()
			return
		else
			obj:Register()
		end
	else
		obj = self:new(arr)
		if g_PresetRefreshingFunctionValues then -- reloading after save to refresh function values with correct debug info
			-- SetId, SetGroup do not register the preset if g_PresetRefreshingFunctionValues is set
			SetObjPropertyList(obj, data)
			obj:RefreshFunctionValues()
			return
		else
			obj:Register()
			SetObjPropertyList(obj, data)
		end
	end
	obj:StoreLoadedFromPaths()
	return obj
end

function Preset:__toluacode(...)
	assert(not g_PresetForbidSerialize, "Attempt to save preset not from Ged - are you storing presets instead of their ids in a savegame?\nPreset class: " .. self.class .. "\nPreset id: " .. self.id)
	return InitDone.__toluacode(self, ...)
end

-- doesn't register the preset, so we don't wipe the existing preset with the same id (if still present)
function Preset:__paste(table, arr)
	local ret
	if self.StoreAsTable then
		ret = self:new(table)
	else
		ret = self:new(arr)
		ret.SetId = function(self, id) self.id = id end
		ret.SetGroup = function(self, group) self.group = group end
		SetObjPropertyList(ret, table)
		ret.SetId = nil
		ret.SetGroup = nil
	end
	return ret
end

function Preset:GetSaveFolder(save_in)
	save_in = save_in or self.save_in
	if save_in == "" then return "Data" end
	if save_in == "Common" then return "CommonLua/Data" end
	if save_in:starts_with("Libs/") then
		return string.format("CommonLua/%s/Data", save_in)
	end
	-- save_in is a DLC name
	return string.format("svnProject/Dlc/%s/Presets", save_in)
end

function NormalizeGamePath(path)
	if not path then return end
	return path:gsub("%s*[/\\]+[/\\%s]*", "/")
end
local NormalizeSavePath = NormalizeGamePath

function Preset:GetNormalizedSavePath()
	local path = self:GetSavePath()
	if not path or path == "" then return false end
	return NormalizeSavePath(path)
end

function Preset:GetSavePath(save_in, group)
	group = group or self.group
	local class = self.PresetClass or self.class
	local folder = self:GetSaveFolder(save_in)
	if not folder then return end
	if self.FilePerGroup then
		if type(self.FilePerGroup) == "string" then
			return string.format("%s/%s/%s-%s.lua", folder, self.FilePerGroup, class, group)
		else
			return string.format("%s/%s-%s.lua", folder, class, group)
		end
	elseif self.SingleFile then
		return string.format("%s/%s.lua", folder, class)
	elseif self.GlobalMap then
		return string.format("%s/%s/%s.lua", folder, class, self.id)
	else
		return string.format("%s/%s/%s-%s.lua", folder, class, group, self.id)
	end
end

-- constructs the companion file path (the default is "<preset>.generated.lua" in the Lua code folder) from self:GetSavePath()'s return value
function Preset:GetCompanionFileSavePath(path)
	if not path then return end
	if path:starts_with("Data") then
		path = path:gsub("^Data", "Lua") -- save in the game folder
	elseif path:starts_with("CommonLua/Data") then
		path = path:gsub("^CommonLua/Data", "CommonLua/Classes") -- save in common lua
	elseif path:starts_with("CommonLua/Libs/") then -- lib
		path = path:gsub("/Data/", "/Classes/")
	elseif IsModPath(path) then
		local mod = IsModPath(path)
		path = path:gsub("^Mod/" .. mod .. "/Data", "Mod/" .. mod .. "/Code")
		path = path:gsub("^Mod/" .. mod .. "/SourceData", "Mod/" .. mod .. "/Code")
	else
		path = path:gsub("^(svnProject/Dlc/[^/]*)/Presets", "%1/Code") -- save in a DLC
	end
	return path:gsub(".lua$", ".generated.lua")
end

function Preset:GetCompanionFilesList(save_path)
	-- return a table with <key, file_name> pairs if you want to generate multiple companion files for this preset
	-- GenerateCompanionFileCode will be called once for each file, with <key> passed as a parameter
	--assert(self.id ~= "") -- called for the class instead of the object?
	if self.HasCompanionFile then
		return { [true] = self:GetCompanionFileSavePath(save_path) }
	end
end

local generated_preset_files_header = "-- ========== GENERATED BY <PresetClass> Editor<opt(u(EditorShortcut),' (',')')> DO NOT EDIT MANUALLY! ==========\n\n"

function Preset:GetSaveFileHeader_string(key)
	local titleT = T(generated_preset_files_header, { PresetClass = self.PresetClass or self.class, EditorShortcut = self.EditorShortcut })
	local header = _InternalTranslate(titleT, nil, not "check_errors") or exported_files_header_warning
	if self.RequiresLib then
		header = string.format("%sif not Libs.%s then return end\n\n", header, self.RequiresLib)
	end
	return header
end

function Preset:GetSaveFileHeader(key)
	-- returns the initial pstr to which the companion file code will be appended
	return pstr(self:GetSaveFileHeader_string(key), 16384)
end

function Preset:GenerateCompanionFileCode(code, key)
	-- override this to generate companion file code; 'key' is used when multiple companion files exist - see GetCompanionFilesList
end

function Preset:GetError()
	local group_class = g_Classes[self.PresetGroupPreset]
	local groups = group_class and _G[group_class.GlobalMap]
	if groups and not groups[self.group] then
		return "The selected group preset is missing"
	end
	return self:CheckIfIdExistsInGlobal()
end

function Preset:CheckIfIdExistsInGlobal(preset)
	preset = preset or self
	if preset.GeneratesClass then
		-- Check if a class with this id as name has already been generated by another preset
		-- The __generated_by_class prop can be used to check the class of the preset that generated a certain class
		local name = rawget(_G, preset.id)
		local class = g_Classes[preset.id]
		if name and name == class then
			-- Generated class exists and preset is not DLC
			local generated_by = class.__generated_by_class
			if preset.save_in == "" and generated_by and generated_by ~= "EntityClass" and generated_by ~= preset.class then
				return string.format("Another preset (%s - %s) has already generated a class with this name!", preset.id, class.__generated_by_class)
			-- Non-generated class exists
			elseif not generated_by then
				return string.format("The class \"%s\" already exists!", preset.id)
			end
		-- Global name exists
		elseif name and name ~= class then
			return string.format("The id \"%s\" is a reserved global name!", preset.id)
		end
	end
end

function Preset:AppendGeneratedByProps(code, preset)
	preset = preset or self
	-- The __generated_by_class prop can be used to check the class of the preset that generated a certain class
	code:appendf("\t__generated_by_class = \"%s\",\n\n", preset.class)
end

function Preset:GenerateCode(code)
	ValueToLuaCode(self, nil, code, {} --[[ make ValueToLuaCode process property injection ]])
	code:append("\n\n")
end

function Preset:LocalizationContextBase()
	if self.GlobalMap then
		return string.format("%s %s", self.class, self.id)
	else
		return string.format("%s %s %s", self.class, self.group, self.id)
	end
end

function Preset:GetLastSavePath()
	return g_PresetLastSavePaths[self] or self:GetNormalizedSavePath()
end

local function create_name_template_with_id(name_template, id)
	return name_template:gsub("%%s", id)
end

local function is_template_ui_image_property(prop)
	return prop.editor == "ui_image" and prop.placeholder ~= nil and prop.name_template ~= nil
end

local function get_template_ext_dest_path(ui_image, id)
	local _1, _2, ext = SplitPath(ui_image.placeholder) 
	local dest = create_name_template_with_id(ui_image.name_template, id)
	local path = "svnAssets/Source/" .. dest .. ext
	return ext, dest, path
end

function CreateAndSetDefaultUIImage(ui_image, id, object, skipNonDefault)
	local createdProperty = ""
	
	local ext, dest, osPathDest = get_template_ext_dest_path(ui_image, object.id)
	local osPathOrig = ui_image.placeholder
	
	-- has non default id, so we don't want to create anything
	if skipNonDefault and object[ui_image.id] ~= nil and object[ui_image.id] ~= dest then 
		return createdProperty
	end
	
	if not io.exists(osPathDest) then
		local err = AsyncCopyFile(osPathOrig, osPathDest)
		if err then
			print("Failed copying placeholder portrait " .. osPathOrig .. " to " .. osPathDest)
			print(err)
			return err
		else 
			createdProperty = "Created " .. ui_image.id .. " for " .. object.id .. "!"
			local ok, msg = SVNAddFile(osPathDest)
			if not ok then
				print("Failed to add (" .. osPathDest .. ") to SVN!")
				print(msg)
			end
		end
	end
	object[ui_image.id] = dest
	return createdProperty
end

function Preset:CreateNameFromEditorName()
	local name
	if self.EditorName and self.EditorName ~= "" then
		name = "New" .. self.EditorName
	elseif self.id and self.id ~= "" then
		return self.id
	else
		return "New" .. self.class
	end
	
	name = string.split(name, " ")
	
	for idx, seq in ipairs(name) do
		local newSeq = string.gsub(seq, "%(.-%)", "")
		newSeq = string.gsub(newSeq, "%A", "")
		newSeq = string.gsub(newSeq, "^%l", string.upper)
		name[idx]  = newSeq
	end
	
	name = table.concat(name, "")

	return name
end

function Preset:OnEditorNew(parent, ged, is_paste, old_id)
	if Libs.DevToolsPrivate and is_paste then
		for id, prop_meta in pairs(self:GetProperties()) do
			-- when a new template by copy/paste, generate a new image name from the template (if the copy/pasted preset didn't have a custom image name)
			if is_template_ui_image_property(prop_meta) then
				local isDefault = hasDefaultUIImage(prop_meta, self, old_id)
				if isDefault then
					self[prop_meta.id] = create_name_template_with_id(prop_meta.name_template, self.id)
				end
			end
		end
	end
	
	local groups = Presets[self.PresetClass or self.class]
	assert(table.get(groups, self.group, self.id) ~= self) -- preset must NOT be registered already, the code below does that
	
	self.group = (is_paste == "paste" or self.group == Preset.group) and table.get(parent, 1, "group") or self.group
	self.id = self:GenerateUniquePresetId(self.id == "" and self:CreateNameFromEditorName() or self.id)
	self:Register()
	self:PostLoad()
	self:MarkDirty()
	
	local presets = groups[self.group]
	UpdateParentTable(presets, groups)
	UpdateParentTable(self, presets, "recursive")
	
	if is_paste ~= "paste" then self:SortPresets() end -- because GedOpTreePaste already calls it after pasting (one or more) items
end

function Preset:OnAfterEditorNew(parent, ged, is_paste)
	local presets = Presets[self.PresetClass or self.class]
	ObjModified(presets)
end

function Preset:EditGroupPreset()
	local group_class = g_Classes[self.PresetGroupPreset]
	if not group_class then return end
	local map = _G[group_class.GlobalMap]
	assert(map) -- groups need to have unique ids
	local preset = map and map[self.group]
	if preset then
		preset:OpenEditor()
	else
		-- open the editor if the selected group is no longer valid
		group_class:OpenEditor()
	end
end

RecursiveCallMethods.OnPreSave = "call"
function Preset:OnPreSave(by_user_request, ged)
	if Libs.DevToolsPrivate and by_user_request then
		g_PendingPresetImageAdds = g_PendingPresetImageAdds or {}
		
		for id, prop_meta in pairs(self:GetProperties()) do
			if is_template_ui_image_property(prop_meta) then
				local property = CreateAndSetDefaultUIImage(prop_meta, self.id, self, false)
				if property and property ~= "" then
					table.insert(g_PendingPresetImageAdds, property)
				end
			end
		end

		if next(g_PendingPresetImageAdds) == nil then g_PendingPresetImageAdds = false end
	end
end

RecursiveCallMethods.OnPostSave = "call"
function Preset:OnPostSave(by_user_request, ged)
end

function Preset:GetAllFileSavePaths(main_path)
	main_path = main_path or self:GetSavePath()
	local paths = self:GetCompanionFilesList(main_path) or {}
	paths[false] = main_path
	return paths
end

-- Patch the debug info for the existing functional values to the source code being saved,
-- allowing Edit Code and breakpoints to work without reloading any presets after saving
function OnMsg.OnFunctionSerialized(pstr, func)
	-- N.B: THIS CAUSES CORRUPTION, e.g. saved presets have bogus symbols instead of function 'end' clauses
	--[[if g_PresetCurrentLuaFileSavePath then
		local result, count = pstr:str():gsub("\n", "\n") -- find line number
		SetFuncDebugInfo(g_PresetCurrentLuaFileSavePath, count + 1, func)
	end]]
end

-- filters out DLC properties with SaveAsTable == true
function Preset:ShouldCleanPropForSave(id, prop_meta, value)
	local dlc = prop_meta.dlc
	return g_PresetCurrentLuaFileSavePath and dlc and dlc ~= self.save_in or
		PropertyObject.ShouldCleanPropForSave(self, id, prop_meta, value)
end

-- filters out DLC properties with SaveAsTable == false
function Preset:GetPropertyForSave(id, prop_meta)
	local dlc = prop_meta.dlc
	if not (g_PresetCurrentLuaFileSavePath and dlc and dlc ~= self.save_in) then
		return self:GetProperty(id)
	end
end

function Preset:GetSaveData(file_path, preset_list, code_pstr)
	local code = code_pstr or self:GetSaveFileHeader()
	for _, preset in ipairs(preset_list) do
		preset:GenerateCode(code)
	end
	return code
end

function Preset:GetAllFilesSaveData(file_path, preset_list)
	for _, preset in ipairs(preset_list) do
		local save_paths = preset:GetCompanionFilesList(file_path)
		if save_paths then
			save_paths[false] = file_path
			g_PresetAllSavePaths[preset] = save_paths
		end	
		g_PresetLastSavePaths[preset] = file_path
	end
	
	-- prepare a file_path / code structure for all files
	local file_data = preset_list[1]:GetAllFileSavePaths(file_path)
	for key, path in pairs(file_data) do
		file_data[key] = { file_path = path, code = self:GetSaveFileHeader(key, preset_list[1]:GetSaveIn()) }
	end
	
	-- generate main file data
	g_PresetCurrentLuaFileSavePath = "@"..file_path
	file_data[false].code = self:GetSaveData(file_path, preset_list, file_data[false].code)
	g_PresetCurrentLuaFileSavePath = false
	
	-- generate code for companion files
	for _, preset in ipairs(preset_list) do
		for key, data in pairs(file_data) do
			if key then -- skip main file, it's already generated above
				preset:GenerateCompanionFileCode(data.code, key, data.file_path)
			end
		end
	end
	return file_data
end

function Preset:HandleRenameDuringSave(save_path, path_to_preset_list)
	local preset_list = path_to_preset_list[save_path]
	if #preset_list ~= 1 or self.SingleFile or self.FilePerGroup then
		return
	end
	
	local preset = preset_list[1]
	local last_save_path = g_PresetLastSavePaths[preset]
	if not last_save_path or last_save_path == save_path then
		return
	end
	
	local last_save_presets = path_to_preset_list[last_save_path]
	assert(last_save_presets) -- file_map should have been generated by SaveAll
	if not last_save_presets then
		return
	end
	
	local old_paths = g_PresetAllSavePaths[preset] or { [false] = g_PresetLastSavePaths[preset] }
	local new_paths = preset:GetAllFileSavePaths(save_path)
	for key, path in pairs(old_paths) do
		local dest = new_paths[key]
		local ok, msg = SVNMoveFile(path, dest)
		if not ok then
			printf("Failed to move file %s to %s. %s", path, dest, tostring(msg))
		end
	end
end

function PreloadFunctionsSourceCodes(obj)
	local result
	if IsKindOf(obj, "PropertyObject") then
		for _, prop in ipairs(obj:GetProperties()) do
			if prop.editor == "func" or prop.editor == "expression" then
				local func = obj:GetProperty(prop.id)
				if func and not obj:IsDefaultPropertyValue(prop.id, prop, func) then
					local name, params, body = GetFuncSource(func)
					if not body then return "error" end
					result = "preloaded"
				end
			elseif prop.editor == "nested_obj" or prop.editor == "script" then
				local child = obj:GetProperty(prop.id)
				if child then
					local res = PreloadFunctionsSourceCodes(child)
					if res == "error" then return "error" end
					result = res or result
				end
			elseif prop.editor == "nested_list" then
				for _, child in ipairs(obj:GetProperty(prop.id)) do
					local res = PreloadFunctionsSourceCodes(child)
					if res == "error" then return "error" end
					result = res or result
				end
			end
		end
		
		for _, child in ipairs(obj) do
			local res = PreloadFunctionsSourceCodes(child)
			if res == "error" then return "error" end
			result = res or result
		end
	end
	return result
end

function Preset:SaveFiles(file_map, by_user_request, ged)
	SuspendFileSystemChanged("SaveFiles")
	
	local path_to_preset_list = table.map(file_map, function(value) return { } end)
	local class = self.PresetClass or self.class
	ForEachPresetExtended(class, function(preset, group)
		if preset.from_code and not preset:IsDirty() then return end
		local editor_data = preset:EditorData()
		local path = editor_data.save_path or preset:GetNormalizedSavePath()
		local preset_list = path_to_preset_list[path]
		if not preset_list then return end
		-- Check if this preset id exists as a global name/class
		local class_exists_err = self:CheckIfIdExistsInGlobal(preset)
		if class_exists_err then
			print(class_exists_err)
			assert(false, class_exists_err)
		else
			table.insert(preset_list, preset)
		end
	end)
	
	-- fetch the source of any Lua functions here, as we might not be able to do that mid-save
	local msg_displayed
	local lua_source_failed_files = {}
	for path, preset_list in pairs(path_to_preset_list) do
		for _, preset in ipairs(preset_list) do
			Msg("OnPreSavePreset", preset, by_user_request, ged)
			procall(preset.OnPreSave, preset, by_user_request, ged)
			
			local result = PreloadFunctionsSourceCodes(preset)
			if result == "error" then
				table.insert(lua_source_failed_files, path)
			elseif not msg_displayed and result == "preloaded" then
				print("Fetching source code of Lua functions saved in presets...")
				msg_displayed = true
			end
		end
	end
	
	if by_user_request and next(lua_source_failed_files) then
		local files = table.concat(lua_source_failed_files, "\n")
		ged:ShowMessage("Error Saving",
			string.format("Could not fetch a function's source code in file%s:\n\n%s", #files > 1 and "s" or "", files))
	end
	
	local to_delete = {}
	for path, preset_list in sorted_pairs(path_to_preset_list) do
		self:HandleRenameDuringSave(path, path_to_preset_list)
		table.clear(ContextCache)
		
		if #preset_list > 0 then
			DebugPrintf("Saving %s...\r\n", path)
			
			local file_data = self:GetAllFilesSaveData(path, preset_list) -- key => { file_path = "...", code = "..." }
			local errors
			for key, data in pairs(file_data) do
				local err = SaveSVNFile(data.file_path, data.code, self.LocalPreset)
				if err then
					errors = true
					printf("Failed to save %s... %s", data.file_path, err)
				end
			end
			
			if not errors then
				-- reload the file and apply the newly-loaded function values, so that they include the proper debug info
				if Platform.debug and by_user_request and not self:IsKindOfClasses("MapDataPreset", "ConstDef") then
					g_PresetRefreshingFunctionValues = true
					dofile(path)
					g_PresetRefreshingFunctionValues = false
					CacheLuaSourceFile(path, file_data[false].code) -- make sure we have a cached Lua source that matches the loaded Lua file
				end
				
				for _, preset in ipairs(preset_list) do
					preset:MarkClean()
					preset.from_code = nil
				end
				
				local ferr, timestamp = AsyncGetFileAttribute(path, "timestamp")
				if ferr then
					print("Failed to get timestamp for", path)
				else
					g_PresetFileTimestampAtSave[path] = timestamp
				end
			end
		else
			local paths = self:GetAllFileSavePaths(path)
			for key, path in pairs(paths) do
				table.insert(to_delete, path)
			end
		end
	end
	
	local saved_presets = {}
	for path, preset_list in pairs(path_to_preset_list) do
		for _, preset in ipairs(preset_list) do
			Msg("OnPostSavePreset", preset, by_user_request, ged)
			procall(preset.OnPostSave, preset, by_user_request, ged)
			saved_presets[preset] = path
		end
	end
	
	ResumeFileSystemChanged("SaveFiles")
	SVNDeleteFile(to_delete)
	return saved_presets
end

function Preset:SavePresets(presets, by_user_request, ged)
	local preset_class = self.PresetClass or self.class
	Msg("PresetSaveStart", preset_class, not "force_save_all", by_user_request, ged)
	local dirty_paths = {}
	for _, preset in ipairs(presets) do
		if (preset.PresetClass or preset.class) ~= preset_class then
			return "bad preset class"
		end
		local save_path = preset:GetNormalizedSavePath()
		if save_path then
			dirty_paths[save_path] = true
			dirty_paths[preset:GetLastSavePath()] = true
		end
	end
	for path, dirty_preset_class in pairs(g_PresetDirtySavePaths) do
		if dirty_preset_class == preset_class then
			dirty_paths[path] = true
			g_PresetDirtySavePaths[path] = nil
		end
	end
	
	self:SortPresets()
	self:SaveFiles(dirty_paths, by_user_request, ged)
	if by_user_request then
		self:OnDataSaved()
		self:OnDataUpdated()
		Msg("PresetSave", preset_class, not "force_save_all", by_user_request, ged)
	end
end

function Preset:Save(by_user_request, ged)
	return self:SavePresets({self}, by_user_request, ged)
end

function Preset:SaveAllCollectAndRun(force_save_all, by_user_request, ged)
	PauseInfiniteLoopDetection("Preset:SaveAllCollectAndRun")
	
	local dirty_paths = {}
	local class = self.PresetClass or self.class
	ForEachPresetExtended(class, function(preset, group)
		if force_save_all and not preset.from_code or preset:IsDirty() then
			local path = preset:GetNormalizedSavePath()
			if path then
				preset:EditorData().save_path = path
				dirty_paths[path] = true
				dirty_paths[g_PresetLastSavePaths[preset] or path] = true
			end
		end
	end)
	
	for path, preset_class in pairs(g_PresetDirtySavePaths) do
		if preset_class == class then
			dirty_paths[path] = true
			g_PresetDirtySavePaths[path] = nil
		end
	end
	
	local saved_presets = self:SaveFiles(dirty_paths, by_user_request, ged)
	ResumeInfiniteLoopDetection("Preset:SaveAllCollectAndRun")
	return saved_presets
end

function Preset:SaveAll(force_save_all, by_user_request, ged)
	local class = self.PresetClass or self.class
	Msg("PresetSaveStart", class, force_save_all, by_user_request, ged)
	ReloadingDisabled["saveall_" .. class] = "wait"
	
	local start_time = GetPreciseTicks()
	self:SortPresets()
	ForEachPresetExtended(self, CreateDLCPresetsForSaving) -- properties with dlc = ... are saved to the DLC folder by creating fake presets
	local saved_presets = self:SaveAllCollectAndRun(force_save_all, by_user_request, ged)
	CleanupDLCPresetsForSaving()
	self:OnDataSaved()
	self:OnDataUpdated()
	Msg("PresetSave", class, force_save_all, by_user_request, ged)
	DebugPrintf("%s presets saved in %d ms\r\n", class, GetPreciseTicks() - start_time)
	
	ReloadingDisabled["saveall_" .. class] = false
	
	if by_user_request then
		if Libs.DevToolsPrivate and g_PendingPresetImageAdds then
			table.insert(g_PendingPresetImageAdds, "\nDon't forget to commit the assets folder!")
			ged:ShowMessage("Placeholder images were created!", table.concat(g_PendingPresetImageAdds, "\n") )
			g_PendingPresetImageAdds = false
		end
	end
	
	return saved_presets
end

function Preset:RemoveSavedData()
	if not self.SingleFile and not self.FilePerGroup then
		local fn = self.LocalPreset and AsyncFileDelete or SVNDeleteFile
		for key, path in pairs(self:GetAllFileSavePaths()) do
			fn(path)
		end
		g_PresetLastSavePaths[self] = nil
		g_PresetAllSavePaths[self] = nil
	end
	local path = self:GetLastSavePath()
	if path then
		g_PresetDirtySavePaths[path] = self.PresetClass or self.class
	end
	
	if Libs.DevToolsPrivate then
		for k,prop_meta in pairs(self:GetProperties()) do
			-- if the current image matches the template, and it exists, we delete it
			if is_template_ui_image_property(prop_meta) then
				local ext, dest, osPathDest = get_template_ext_dest_path(prop_meta, self.id)
				if self[prop_meta.id] == dest or self[prop_meta.id] == nil and io.exists(osPathDest) then
					local ok, msg = SVNDeleteFile(osPathDest)
					if not ok then
						print("Failed to remove (" .. osPathDest .. ") from SVN!")
						print("SVN MSG: " .. msg)
					end
				end
			end
		end
	end
end

function Preset:OnEditorDelete(group, ged)	
	self:RemoveSavedData()
end

if FirstLoad or ReloadForDlc then
	Presets = rawget(_G, "Presets") or {}
	setmetatable(Presets, {
		__newindex = function(self, key, value)
			assert(key == (_G[key].PresetClass or key))
			rawset(self, key, value)
		end
	})
end

function OnMsg.ClassesBuilt()
	ClassDescendantsList("Preset", function(name, class, Presets)
		local preset_class = class.PresetClass or name
		Presets[preset_class] = Presets[preset_class] or {}
		
		local map = class.GlobalMap
		if map then
			assert(type(map) == "string")
			rawset(_G, map, rawget(_G, map) or {})
		end
	end, Presets)
end

function OnMsg.PersistGatherPermanents(permanents, direction)
	local format = string.format
	
	local global_maps = {}
	for preset_class_name, groups in pairs(Presets) do
		local preset_class = g_Classes[preset_class_name]
		if preset_class and (direction == "load" or preset_class.PersistAsReference) then
			local global_map = preset_class.GlobalMap
			if global_map then
				local prev_class = global_maps[global_map]
				if not prev_class or IsKindOf(g_Classes[prev_class], preset_class_name) then
					global_maps[global_map] = preset_class_name
				end
			end
			if not global_map or direction == "load" then
				for group_name, group in pairs(groups) do
					if type(group_name) == "string" then
						for preset_name, preset in pairs(group) do
							if type(preset_name) == "string" then
								permanents[format("Preset:%s.%s.%s", preset_class_name, group_name, preset_name)] = preset
							end
						end
					end
				end
			end
		end
	end
	
	for global_map, preset_class_name in pairs(global_maps) do
		for preset_name, preset in pairs(_G[global_map]) do
			permanents[format("Preset:%s.%s", preset_class_name, preset_name)] = preset
		end
	end
	
	permanents["Preset:UnpersistedMissingPreset.MissingPreset"] = UnpersistedMissingPreset:new{id = "MissingPreset"}
end

Preset.persist_baseclass = "Preset"
function Preset:UnpersistMissingClass(id, permanents)
	assert(id:starts_with("Preset:"))
	local dot = id:find(".", 9, true)
	local preset_class = g_Classes[id:sub(8, dot and dot - 1)]

	-- IsKindOf(preset_class, "Preset")
	return preset_class and
		preset_class.UnpersistMissingPreset and
		preset_class:UnpersistMissingPreset(id, permanents) or
		permanents["Preset:UnpersistedMissingPreset.MissingPreset"]
end

function Preset:UnpersistMissingPreset(id, permanents)
	if self.GlobalMap and self.UnpersistedPreset then
		local preset = table.get(_G, self.GlobalMap, self.UnpersistedPreset)
		if preset then
			return preset
		end
	end
	local preset_class_name = self.PresetClass or self.class
	for group, presets in sorted_pairs(Presets[preset_class_name]) do
		local preset = presets[1]
		if preset then
			return preset
		end
	end
end

-- Fallback Preset class for when a preset can't be found due to change of group or deletion
DefineClass.UnpersistedMissingPreset = {
	__parents = { "Preset" },
	NoInstances = true,
}

function Preset:OnDataSaved()
end

function Preset:OnDataReloaded()
end

function Preset:OnDataUpdated() -- called after initial load, save and reload
end

function OnMsg.DataLoaded()
	local g_Classes = g_Classes
	for class_name in pairs(Presets) do
		local class = g_Classes[class_name]
		if class then
			class:OnDataUpdated()
		end
	end
end

function PresetGetPath(target)
	if not target then return end
	local groups = Presets[target.PresetClass or target.class]
	local group = groups[target.group]
	assert(group)
	local group_index = table.find(groups, group)
	local preset_index = table.find(group, target)
	return { group_index, preset_index }
end

-- returns true if the current ui_image matches the ui_image template name (with the supplied id)
function hasDefaultUIImage(ui_image, obj, oldId)
	local currentImage = obj[ui_image.id]
	local defaultImage = create_name_template_with_id(ui_image.name_template, oldId)
	
	return currentImage == defaultImage
end

function Preset:OnEditorSetProperty(prop_id, old_value, ged)
	local oldId = prop_id == "Id" and old_value or self.id
	local newId = self.id
	
	-- when user changes the image, if the current image matches the template, we delete it
	local prop_meta = self:GetPropertyMetadata(prop_id)
	if prop_id == prop_meta.id and is_template_ui_image_property(prop_meta) then
		local ext, dest, osPathDest = get_template_ext_dest_path(prop_meta, self.id)
		local patternFileExists = io.exists(osPathDest)
		if self[prop_id] and (old_value == dest or old_value == nil and patternFileExists) then
			local err = AsyncDeletePath(osPathDest)
			if err then
				print(err)
			else
				local ok, msg = SVNDeleteFile(osPathDest)
				if not ok then
					print("Failed to remove file from SVN!")
				end
			end
		end
	elseif prop_id == "Id" then
		for id, prop_meta in pairs(self:GetProperties()) do
			-- when the user changes the id, if the current image matches the template (with old id), and it exists, we rename it
			 if is_template_ui_image_property(prop_meta) then
				
				local ext, prevLocalDest, prevPath = get_template_ext_dest_path(prop_meta, oldId)
				local _, nextLocalDest, nextPath = get_template_ext_dest_path(prop_meta, self.id)
				
				local currentImage = self[prop_meta.id]
				
				if hasDefaultUIImage(prop_meta, self, oldId) then
					self[prop_meta.id] = nextLocalDest
					local ok, msg = SVNMoveFile(prevPath, nextPath)
					if not ok then
						printf("Failed to move file %s to %s. %s", prevPath, nextPath, tostring(msg))
					end
				end
			end
		end
	elseif prop_id == self.GroupByProperty then
		local group = self:GetProperty(self.GroupByProperty)
		group = (not group or group == "") and "Default" or group
		self:SetGroup(group)
	end
	
	if prop_id == "Id" or prop_id == "SortKey" or prop_id == "Group" or prop_id == self.GroupByProperty then
		self:SortPresets()
	end
end

function Preset:Compare(other)
	if self.HasSortKey then
		local k1, k2 = self.SortKey, other.SortKey
		if k1 ~= k2 then
			return k1 < k2
		end
	end
	local k1, k2 = self.id, other.id
	if k1 ~= k2 then
		return k1 < k2
	end
	return self.save_in < other.save_in
end

function Preset:SortPresets()
	local presets = Presets[self.PresetClass or self.class] or empty_table
	for _, group in ipairs(presets) do
		table.sort(group, self.Compare)
	end
	if self.HasSortKey then
		table.sort(presets, function(a, b)
			local k1, k2 = a[1] and a[1].SortKey or 0, b[1] and b[1].SortKey or 0
			if k1 ~= k2 then
				return k1 < k2
			end
			return a[1].group < b[1].group
		end)
	else
		table.sort(presets, function(a, b) return a[1].group < b[1].group end)
	end
	ObjModified(presets)
end

function Preset:DbgOpenFolder(root, prop, ged)
	ged:LocateFile(self:GetSavePath())
end

function GetPresetClass(obj)
	obj = type(obj) == "string" and g_Classes[obj] or obj
	return type(obj) == "table" and (obj.PresetClass or obj.class)
end

preset_print = CreatePrint{
	"preset",
	format = "printf",
	output = DebugPrint,
}

function ValidatePresetDataIntegrity(validate_all, game_tests, verbose)
	if validate_all then
		local dlc = DbgAreDlcsMissing()
		if dlc then
			if GameTestsRunning then
				GameTestsPrint("Presets are validated with DLCs missing:", dlc)
			else
				CreateMessageBox(nil, Untranslated("Warning"), Untranslated{"<color red>Presets were validated with DLCs missing (<dlc>).\n\nInvalid errors about missing references may occur.", dlc = Untranslated(dlc)})
			end
		end
	end
	
	Msg("ValidatingPresets")
	SuspendThreadDebugHook("PresetIntegrity")
	NetPauseUpdateHash("PresetIntegrity")
	
	for class, presets in pairs(Presets) do
		PopulateParentTableCache(presets)
	end
	
	local validation_start = GetPreciseTicks()
	local property_errors = {}
	for class, presets in pairs(Presets) do
		local preset_class = _G[class]
		if preset_class.ValidateAfterSave or validate_all then
			for _, group in ipairs(presets) do
				for _, preset in ipairs(group) do
					local warning = GetDiagnosticMessage(preset, verbose, verbose and "\t")
					if warning then
						table.insert(property_errors, { preset, warning[1], warning[2]})
					end
				end
			end
		end
	end
	
	preset_print("Preset validation took %i ms.", GetPreciseTicks() - validation_start)
	
	NetResumeUpdateHash("PresetIntegrity")
	ResumeThreadDebugHook("PresetIntegrity")
	Msg("ValidatingPresetsDone")
	
	if #property_errors > 0 then
		local indent = verbose and "\n\t" or " "
		for _, err in ipairs(property_errors) do
			local preset = err[1]
			local warn_msg = err[2]
			assert(type(warn_msg) == "string")
			local warn_type = err[3]
			local address = string.format("%s.%s.%s", preset.PresetClass or preset.class, preset.group, preset:GetIdentification())
			
			if game_tests then
				if warn_type == "error" then
					local assert_msg = string.format("[ERROR] %s:%s%s.\n\tUse Debug->ValidatePresetDataIntegrity from the game menu for more info.", address, indent, warn_msg)
					GameTestsErrorf(assert_msg)
				else
					local err_msg = string.format("[WARNING] %s:%s%s", address, indent, warn_msg)
					GameTestsPrintf(err_msg)
				end
			else
				local err_msg = string.format("<color %s>[!]</color> %s:%s%s", warn_type == "warning" and RGB(255, 140, 0) or RGB(240, 0, 0), address, indent, warn_msg)
				StoreErrorSource(preset, err_msg)
			end
		end
	end
	return property_errors
end

function OnMsg.PresetSave(class, force_save_all, by_user_request, ged)
	local preset_class = g_Classes[class]
	if Platform.developer and force_save_all ~= "resave_all" and preset_class.ValidateAfterSave then
		ValidatePresetDataIntegrity(false, false)
	end
end

function OnMsg.DataPostprocess()
	local start = GetPreciseTicks()
	
	for class, presets in pairs(Presets) do
		_G[class]:PostLoadPresets(presets)
	end
	
	preset_print("Preset postprocess took %i ms.", GetPreciseTicks() - start)
end

function ForEachPresetExtended(class, func, ...) -- includes all presets even when with duplicate IDs (due to DLC loading)
	class = g_Classes[class] or class -- get class table
	class = class.PresetClass or class.class
	for group_index, group in ipairs(Presets[class]) do
		for preset_index, preset in ipairs(group) do
			if func(preset, group, ...) == "break" then
				return ...
			end
		end
	end
	return ...
end

function ForEachPreset(class_name, func, ...) -- does not return presets with duplicate IDs (due to DLC loading)
	local class = g_Classes[class_name] or class_name -- get class table
	class = class.PresetClass or class.class
	if not class then
		assert(false, "No presets of class " .. (class_name or "nil"))
	end
	for group_index, group in ipairs(Presets[class]) do
		for preset_index, preset in ipairs(group) do
			local id = preset.id
			if (id == "" or group[id] == preset) and not preset.Obsolete then
				if func(preset, group, ...) == "break" then
					return ...
				end
			end
		end
	end
	return ...
end

function PresetArray(class, func, ...)
	return ForEachPreset(class, function(preset, group, presets, func, ...)
		if not func or func(preset, group, ...) then
			presets[#presets + 1] = preset
		end
	end, {}, func, ...)
end

function PresetGroupArray(class, input_group, func, ...)
	if not input_group then
		return PresetArray(class, func, ...)
	end
	return ForEachPresetInGroup(class, input_group, function(preset, group, presets, func, ...)
		if not func or func(preset, group, ...) then
			presets[#presets + 1] = preset
		end
	end, {}, func, ...)
end

function ForEachPresetInGroup(class, group, func, ...)
	if type(class) == "table" then
		class = class.PresetClass or class.class
	end
	group = (Presets[class] or empty_table)[group]
	for preset_index, preset in ipairs(group) do
		if group[preset.id] == preset and not preset.Obsolete then
			if func(preset, group, ...) == "break" then
				return ...
			end
		end
	end
	return ...
end

function ForEachPresetGroup(class, func, ...)
	if type(class) == "table" then
		class = class.PresetClass or class.class
	end
	for _, group in ipairs(Presets[class]) do
		local group_table = group[1]
		if group_table and group_table.group ~= "" then
			if func(group_table.group, ...) == "break" then
				return ...
			end
		end
	end
	return ...
end

function PresetGroupNames(class)
	local classdef = g_Classes[class]
	class = classdef and classdef.PresetClass or class
	local groups = {}
	for _, group in ipairs(Presets[class]) do
		local group_table = group[1]
		if group_table and group_table.group ~= "" then
			groups[#groups + 1] = group_table.group
		end
	end
	table.sort(groups)
	return groups
end

function PresetGroupsCombo(class, additional)
	return function()
		local groups = PresetGroupNames(class)
		if type(additional) == "table" then
			for i, entry in ipairs(additional) do
				table.insert(groups, i, entry)
			end
		else
			table.insert(groups, 1, "")
			if additional then
				table.insert(groups, 2, additional)
			end
		end
		return groups
	end
end

function PresetsCombo(class, group, additional, filter, format)
	return function(obj, prop_meta)
		local ids = {}
		local encountered = {}
		local ignore = empty_table
		if type(additional) == "table" then
			ignore = table.invert(additional)
		elseif additional ~= nil then
			ignore = { [additional] = true }
		end
		local classdef = class
		if type(class) == "string" then
			classdef = g_Classes[class]
		end
		if type(classdef) == "table" then
			local preset_class = classdef.PresetClass or classdef.class
			local presets = Presets[preset_class] or empty_table
			local target_group
			if group or not classdef.GlobalMap then
				group = group or IsPresetWithConstantGroup(classdef) and classdef.group or #presets == 1 and 1 or false
				assert(group or prop_meta and prop_meta.ignore_group, "PresetsCombo requires a group when presets are not with unique ids (GlobalMap = true) or with a constant group")
				target_group = presets[group]
			end
			class = classdef.class
			local IsKindOf = IsKindOf
			for _, group in ipairs(presets) do
				if not target_group or target_group == group then
					for _, preset in ipairs(group) do
						local id = preset.id
						if id ~= "" and group[id] == preset and not ignore[id] and not encountered[id] and not preset.Obsolete
						and IsKindOf(preset, class) and (not filter or filter(preset, obj, prop_meta)) then
							ids[#ids + 1] = id
							encountered[id] = preset
						end
					end
				end
			end
		end
		table.sort(ids)
		if type(additional) == "table" then
			for i = #additional, 1, -1 do
				table.insert(ids, 1, additional[i])
			end
		elseif additional ~= nil then
			table.insert(ids, 1, additional)
		end
		if format then
			for i, id in ipairs(ids) do
				local preset = encountered[id]
				if preset then
					ids[i] = { value = id, text = _InternalTranslate(format, preset) }
				else
					ids[i] = { value = id, text = id, }
				end
			end
		end
		return ids
	end
end

function PresetMultipleGroupsCombo(class, groups, filter, first_entry, format)
	return function()
		local ids = first_entry ~= "no_empty" and {first_entry or ""} or {}
		local encountered = {}
		local classdef = g_Classes[class or false] or class
		local preset_class = classdef and classdef.PresetClass or classdef.class
		assert(preset_class)
		for _, group in ipairs(groups) do
			for _, preset in ipairs((Presets[preset_class])[group] or empty_table) do
				if preset.id ~= "" and not encountered[preset.id] and (not filter or filter(preset, group)) then
					ids[#ids + 1] = preset.id
					encountered[preset.id] = preset
				end
			end
		end
		if format then
			for i, id in ipairs(ids) do
				local preset = encountered[id]
				if preset then
					ids[i] = { value = id, text = _InternalTranslate(format, preset) }
				else
					ids[i] = { value = id, text = id}
				end
			end
		end
		return ids
	end
end

function PresetsPropCombo(class_or_instance, prop, additional, recursive)
	if type(class_or_instance) == "table" then
		class_or_instance = class_or_instance.PresetClass or class_or_instance.class
	end
	if type(prop) == "table" then
		prop = prop.id
	end
	if type(class_or_instance) ~= "string" then
		return
	end
	
	local function traverse(obj, prop, values, encountered, recursive)
		if not obj then
			return
		end
		local value = obj:ResolveValue(prop)
		if type(value) == "table" then
			for _, value_i in ipairs(value) do
				if not encountered[value_i] then
					values[#values + 1] = value_i
					encountered[value_i] = true
				end
			end
		elseif value and not encountered[value] then -- skip 'false' on purpose
			values[#values + 1] = value
			encountered[value] = true
		end
		if recursive then
			for _, prop_meta in ipairs(obj:GetProperties()) do
				local editor = prop_meta.editor
				if editor == "nested_obj" then
					traverse(obj:GetProperty(prop_meta.id), prop, values, encountered, recursive)
				elseif editor == "nested_list" then
					local value = obj:GetProperty(prop_meta.id)
					for _, subobj in ipairs(value) do
						traverse(subobj, prop, values, encountered, recursive)
					end
				end
			end
			for _, subitem in ipairs(obj) do
				traverse(subitem, prop, values, encountered, recursive)
			end
		end
	end
	
	return function(obj)
		local encountered = {}
		local values = {}
		ForEachPreset(class_or_instance, function(preset, group, prop, values, encountered, recursive)
			traverse(preset, prop, values, encountered, recursive)
		end, prop, values, encountered, recursive)
		
		table.sort(values, function(a, b)
			return (IsT(a) and TDevModeGetEnglishText(a) or a) < (IsT(b) and TDevModeGetEnglishText(b) or b)
		end)
		if additional ~= nil and not table.find(values, additional) then
			table.insert(values, 1, additional)
		end
		return values
	end
end

function Preset:GenerateUniquePresetId(name)
	local id = name or self.id
	local group = self.group
	local class = self.PresetClass or self.class
	local global_map = _G[class].GlobalMap
	global_map = global_map and rawget(_G, global_map)
	group = Presets[class][group]
	if (not global_map or not global_map[id]) and (not group or not group[id]) then
		return id
	end
	
	local new_id
	local n = 0
	local id1, n1 = id:match("(.*)_(%d+)$")
	if id1 and n1 then
		id, n = id1, tonumber(n1)
	end
	repeat
		n = n + 1
		local zeroes = Max(0, #n1 - #tostring(n))
		new_id = id .. "_" .. string.rep("0", zeroes) .. n
	until (not global_map or not global_map[new_id]) and (not group or not group[new_id])
	return new_id
end

function PresetSubClassesList(PresetClass, ...)
	local base_class = g_Classes[PresetClass]
	if not base_class then return end
	local classes = ClassDescendantsList(PresetClass, function(classname, class, PresetClass, editor)
		return class.PresetClass == PresetClass and class.GedEditor == editor and not rawget(class, "NoInstances")
	end, PresetClass, base_class.GedEditor)
	if not rawget(base_class, "NoInstances") then
		table.insert(classes, 1, PresetClass)
	end
	for i = 1, select("#", ...) do
		table.insert(classes, i, select(i, ...))
	end
	return classes
end

function PresetSubClassesCombo(PresetClass, ...)
	return table.map(
		PresetSubClassesList(PresetClass, ...),
		function(class_name)
			local class = g_Classes[class_name]
			return { text = class and class.EditorName or class_name, value = class_name }
		end
	)
end

function Preset:EditorContext()
	local PresetClass = self.PresetClass or self.class
	local classes = PresetSubClassesList(PresetClass)
	local mod_item_class = g_Classes["ModItem" .. PresetClass]
	
	local custom_actions = {}
	self:GatherEditorCustomActions(custom_actions)
	return {
		PresetClass = PresetClass,
		Classes = classes,
		ContainerClass = self.ContainerClass,
		ContainerTree = self.ContainerTree or IsKindOf(g_Classes[self.ContainerClass], "Container")
			and g_Classes[self.ContainerClass].ContainerClass == self.ContainerClass or false,
		ContainerGraphItems = IsKindOf(self, "GraphContainer") and self:EditorItemsMenu(),
		ModItemClass = mod_item_class and mod_item_class.class,
		HostLibsList = table.copy(LibsList),
		EditorShortcut = self.EditorShortcut,
		EditorCustomActions = custom_actions, -- avoid trying to serialize the metamethod
		FilterClass = self.FilterClass,
		SubItemFilterClass = self.SubItemFilterClass,
		AltFormat = self.AltFormat,
		WarningsUpdateRoot = "root",
		ShowUnusedPropertyWarnings = self.ShowUnusedPropertyWarnings,
		PresetIdRegex = self.PresetIdRegex,
		PresetLogFile = IsKindOf(g_Classes[PresetClass], "LogClass") and g_Classes[PresetClass]:GetLogOutputPath(),
		GedTextPreviewTemplate = self.GedTextPreviewTemplate,
	}
end

function FindPresetEditor(preset_class, activate)
	for _, conn in pairs(GedConnections) do
		if conn.context and conn.context.PresetClass == preset_class then
			if not activate then
				return conn
			end
			local activated = conn:Call("rfnApp", "Activate")
			if activated ~= "disconnected" then
				return conn
			end
		end
	end
end

function OpenPresetEditor(class, custom_context_values)
	if type(class) == "string" then
		class = g_Classes[class]
	end
	return class:OpenEditor(custom_context_values)
end

function Preset:OpenEditor(custom_context_values)
	if not IsRealTimeThread() or not CanYield() then
		CreateRealTimeThread(Preset.OpenEditor, self, custom_context_values)
		return
	end
	
	local context = self:EditorContext()
	table.overwrite(context, custom_context_values)
	
	local ged = self.SingleGedEditorInstance and FindPresetEditor(context.PresetClass, "activate")
	if not ged then
		if self.EditorRequireBinAssets and not AreBinAssetsLoaded() then
			LoadBinAssets("")
		end
		local preset_class = g_Classes[self.PresetClass or self.class]
		local presets = Presets[preset_class.class]
		PopulateParentTableCache(presets)
		if preset_class.EditorTreeStartsCollapsed then
			for _, group in ipairs(presets) do
				GedTreePanelCollapsedNodes[group] = true
			end
		end
		ged = OpenGedApp(preset_class.GedEditor, presets, context)
	end
	
	if ged and self.id ~= "" then
		ged:SetSelection("root", PresetGetPath(self))
	end
	return ged
end

-- for ValidatePresetDataIntegrity
function Preset:GetIdentification()
	return self.id
end

-- persist the preset groups that are to be displayed collapsed in Ged
if Platform.debug and not Platform.ged then
	GedSaveCollapsedPresetGroupsThread = false
	
	function SaveCollapsedPresetGroups()
		local collapsed = {}
		for presets_name, groups in pairs(Presets) do
			for group_name, group in pairs(groups) do
				if type(group_name) == "string" and GedTreePanelCollapsedNodes[group] then
					table.insert(collapsed, { presets_name, group_name })
				end
			end
		end
		SetDeveloperOption("CollapsedPresetGroups", collapsed)
	end
	
	function LoadCollapsedPresetGroups()
		local collapsed = GetDeveloperOption("CollapsedPresetGroups")
		if not collapsed then return end
		
		for _,item in ipairs(collapsed) do
			local preset_group = Presets[item[1]]
			local group = preset_group and preset_group[item[2]]
			if group then
				GedTreePanelCollapsedNodes[group] = true
			end
		end
	end
	
	function OnMsg.GedTreeNodeCollapsedChanged()
		if GedSaveCollapsedPresetGroupsThread ~= CurrentThread then
			DeleteThread(GedSaveCollapsedPresetGroupsThread)
		end
		GedSaveCollapsedPresetGroupsThread = CreateRealTimeThread(function() Sleep(250) SaveCollapsedPresetGroups() end)
	end
	
	function OnMsg.DataLoaded()
		LoadCollapsedPresetGroups()
	end
end


----- PropertyCategories

DefineClass.PropertyCategory = {
	__parents = { "Preset" },
	properties = {
		{ category = "Category", id = "SortKey", name = "Sort key", editor = "number", default = 0 },
		{ category = "Category", id = "display_name", name = "Display Name", editor = "text", translate = true, default = T(159662765679, "<u(id)>") },
		{ category = "Category", id = "category_style", name = "Text Style", editor = "preset_id", preset_class = "TextStyle", default = false },
	},
	
	PresetIdRegex = "^[%w _+-]*$",
	HasSortKey = true,
	SingleFile = true,
	EditorViewPresetPostfix = Untranslated("<color 128 128 128> = <SortKey>"),
	EditorMenubarName = "Property categories",
	EditorMenubar = "Editors.Engine",
	EditorIcon = "CommonAssets/UI/Icons/map sitemap structure.png",
	Documentation = "Allows you to create a custom property category sort order.\n\nBy default property categories have SortKey = 0, and are listed in the order they first appear as properties are defined."
}


----- Preset reloading

if FirstLoad then
	ReloadDataFiles = false
	ReloadPresetsThread = false
	ReloadPlannedTime = false
	ReloadingDisabled = {}
end

function OnMsg.ReloadLua()
	ReloadingDisabled["reloadlua"] = "wait"
end

function OnMsg.Autorun()
	ReloadingDisabled["reloadlua"] = false
end

function QueueReloadAllPresets(file, change, force_reload)
	if Platform.ged or not force_reload and not Platform.developer then return end
	if file and not file:ends_with(".lua") then return end
	if IsModPath(file) then return end
	if string.match(file, "svnAssets/Source/Mods/(.+)") then return end
	
	-- The resulting event was produced by us saving presets from the editor. No reason to reload.
	if not force_reload and g_PresetFileTimestampAtSave[file] then
		local err, timestamp = AsyncGetFileAttribute(file, "timestamp")
		if not err and g_PresetFileTimestampAtSave[file] == timestamp then
			return
		end
	end
	
	Msg("DataReload")
	preset_print("----- Reload request %s, %s", file, change)
	ReloadDataFiles = ReloadDataFiles or {}
	ReloadPlannedTime = now() + 500
	if file then
		ReloadDataFiles[file] = true
	end
	
	ReloadPresetsThread = ReloadPresetsThread or CreateRealTimeThread(function()
		while now() < ReloadPlannedTime or table.has_value(ReloadingDisabled, "wait") do
			Sleep(25)
		end
		
		PauseInfiniteLoopDetection("ReloadPresetsFromFiles")
		ReloadPresetsFromFiles()
		ResumeInfiniteLoopDetection("ReloadPresetsFromFiles")
		
		ReloadPresetsThread = false
		Msg("DataReloadDone")
		
		if ReloadDataFiles and table.has_value(ReloadDataFiles, true) then
			QueueReloadAllPresets() -- start the new reload
		end
	end)
end

function ReloadPresetsFromFiles()
	if not Platform.developer and not Platform.cmdline then return end
	print("Reloading presets...")
	
	preset_print("Gathering preset types with (possibly) modified runtime data.")
	local changed_file_paths = ReloadDataFiles
	ReloadDataFiles = false
	local preset_classes_modified_in_ged = {}
	local presets_to_delete = {}
	
	-- do not reload files that do not compile
	local source_lua_files = {}
	local compiled_lua_files = {}
	for name in pairs(changed_file_paths) do
		if io.exists(name) then
			local err, content = AsyncFileToString(name)
			if not content then
				print(string.format("<color red>Unable to read Lua file '%s'</color>", name))
				changed_file_paths[name] = nil
			end
			local func, err = loadfile(name, nil, _ENV)
			if not func then
				print(string.format("<color red>Lua compilation error in '%s'</color>", name))
				changed_file_paths[name] = nil
			end
			if func and content then
				source_lua_files[name] = content
				compiled_lua_files[name] = func
			end
		end
	end
	
	for class_name, groups in pairs(Presets) do
		local class = g_Classes[class_name]
		if class and class.EnableReloading then -- the class might be missing in case of a renamed preset class
			for _, group in ipairs(groups) do
				for _, preset in ipairs(group) do
					if changed_file_paths[preset:GetLastSavePath()] then
						presets_to_delete[preset] = true
						if preset:IsDirty() then
							preset_classes_modified_in_ged[class_name] = "conflict" -- presets from this class have modified runtime copies.
							presets_to_delete[preset] = "modified"
							preset_print("Conflict %s %s: old_hash %s, current_hash %s", class_name, preset.id, preset:EditorData().old_hash, preset:EditorData().current_hash)
						else
							preset_classes_modified_in_ged[class_name] = preset_classes_modified_in_ged[class_name] or "affected" -- No runtime changes, but will need to be reloaded
						end
					end
				end
			end
		end
	end
	
	local conflicted_classes = {}
	for class_name, value in pairs(preset_classes_modified_in_ged) do
		if value == "conflict" then
			table.insert(conflicted_classes, class_name)
		end
		preset_print("Preset file status %s %s", class_name, value)
	end
	
	if #conflicted_classes > 0 then
		if rawget(terminal, "BringToTop") then
			terminal.BringToTop()
		end
		local conflicted_preset_ids = table.map(table.keys(table.filter(presets_to_delete, function(k, v) return v == "modified" end)), function(preset) return preset.id end)
		
		-- The question is in the game and all opened Ged editors
		local title = ("Overwrite preset data?")
		local q = "Preset data loaded from a file is about to overwrite changes made in the editor.\n\n" ..
			"You will lose ALL changes you have made in the following editors: " .. table.concat(conflicted_classes) .. "\n" ..
			"Ged UNDO/REDO will be lost as well.\n\n" ..
			"Modified presets: " .. table.concat(conflicted_preset_ids, ", ") .. "\n\nContinue?"
		
		local result = GedAskEverywhere(title, q)
		if result ~= "ok" then
			print("Reload canceled.")
			Msg("DataReloadDone")
			return false
		end
	end
	
	-- DROP ALL presets from the affected files
	local dropped = 0
	for preset, _ in pairs(presets_to_delete) do
		preset:delete()
		dropped = dropped + 1
	end
	preset_print("Deleted %s presets.", dropped)
	
	-- Load the new presets
	local loaded_presets = {}
	local loaded_preset_count = 0
	local old_place_obj = PlaceObj
	rawset(_G, "PlaceObj", function(class, ...)
		local object_class = _G[class]
		local spawned_preset_class
		if not IsKindOf(object_class, "Preset") then
			return old_place_obj(class, ...)
		end
		spawned_preset_class = object_class.PresetClass or class
		if not _G[spawned_preset_class].EnableReloading then
			return "reloading_disabled"
		end
		preset_classes_modified_in_ged[spawned_preset_class] = preset_classes_modified_in_ged[spawned_preset_class] or "loaded"
		local object = old_place_obj(class, ...)
		loaded_presets[object] = true
		loaded_preset_count = loaded_preset_count + 1
		object:MarkDirty(not "notify") -- make the SaveAll call below re-save the preset
		return object
	end)
	SuspendObjModified("ReloadPresetsFromFiles")
	for name, func in pairs(compiled_lua_files) do
		PresetsLoadingFileName = name
		procall(func)
		CacheLuaSourceFile(name, source_lua_files[name]) -- make sure we have a cached Lua source that matches the loaded Lua file
	end
	PresetsLoadingFileName = false
	ResumeObjModified("ReloadPresetsFromFiles")
	rawset(_G, "PlaceObj", old_place_obj)
	
	preset_print("Loaded %s presets", loaded_preset_count)
	for preset in pairs(loaded_presets) do
		preset:PostLoad()
	end
	
	if not Platform.cmdline then
		preset_print("Updating Geds.")
		for class_name in pairs(preset_classes_modified_in_ged) do
			_G[class_name]:OnDataReloaded()
			_G[class_name]:OnDataUpdated()
			GedRebindRoot(Presets[class_name], Presets[class_name])
			PopulateParentTableCache(Presets[class_name])
		end
		
		preset_print("Resaving for reformatting and companion files.")
		for class_name in pairs(preset_classes_modified_in_ged) do
			_G[class_name]:SaveAll()
		end
	end
	
	preset_print("Data reload done.")
end

if Platform.developer then
	local exclude_presets = {
		-- Presets with frequent deltas
		"MapDataPreset", "ParticleSystemPreset", "PersistedRenderVars", "ThreePointLighting",
		-- HG presets
		"HGPreset", "HGAccount", "HGInventoryAsset",
		"HGMember", "HGMilestone", "HGProjectFeature", "HGTest",
		"Build_Settings",
	} 
	local preset_path_pattern = "([%w:/\\_-]+[/\\]([%w_-]+)[/\\]([%w_-]+).([%w.]+))"
	function ResaveAllPresetsTest(game_tests)
		if not IsRealTimeThread() then
			CreateRealTimeThread(ResaveAllPresetsTest, game_tests)
			return
		end
		
		local errors = {}
		local st = GetPreciseTicks()
		
		local ok, status = SVNStatus("svnProject/", "quiet") -- "quiet" ignores unversioned files
		if not ok then
			table.insert(errors, { nil, " Could not get status of svnProject/" })
			HandleResavePresetErrors(errors, game_tests)
			return
		end
		
		-- Resave all presets
		SuspendThreadDebugHook("ResaveAllPresetsTest")
		SuspendFileSystemChanged("ResaveAllPresetsTest")
		if game_tests then
			ResetGameSession() -- make sure we are not on a map and no UI or game logic is running after this point
		end
		
		-- Populate parent table cache
		for class, presets in pairs(Presets) do
			PopulateParentTableCache(presets)
		end
		
		if not AreBinAssetsLoaded() then
			LoadBinAssets("")
		end
		
		local count = 0
		for preset_name, _ in sorted_pairs(Presets) do
			if not table.find(exclude_presets, preset_name) then
				local preset = _G[preset_name]
				preset:SaveAll("resave_all")
				count = count + 1
			end
		end
		
		Sleep(250)
		ResumeFileSystemChanged("ResaveAllPresetsTest")
		ResumeThreadDebugHook("ResaveAllPresetsTest")
		
		local new_ok, new_status = SVNStatus("svnProject/", "quiet")
		if not new_ok then
			table.insert(errors, { nil, " Could not get status of svnProject/" })
			HandleResavePresetErrors(errors, game_tests)
			return
		end
		
		print("Resaved", count, "preset classes in", GetPreciseTicks() - st, "ms\nDifferences:", status ~= new_status and "Yes!!" or "No")
		if status ~= new_status then
			local ok_diff, str = SVNDiff("svnProject/", "ignore_whitespaces", 20000)
			if not ok_diff then			
				table.insert(errors, { nil, " " .. str })
				
				if str == "Running process time out" then
					table.insert(errors, { nil, "The diff might be too long!" })
				end
				
				HandleResavePresetErrors(errors, game_tests)
				return
			end
			local only_whitespace_changes = str == ""
			local diff = {}
			
			-- Now that we know the diff is only whitespaces, get the details
			if only_whitespace_changes then
				ok_diff, str = SVNDiff("svnProject/")
			end
			
			local in_entity_data_diff = false
			for s in str:gmatch("[^\r\n]+") do
				local starts_with_index = string.sub(s, 1, 6) == "Index:"
				local ends_with_entity_data = string.sub(s, -25) == "_EntityData.generated.lua"
				
				if not in_entity_data_diff then
					-- _EntityData diff start
					in_entity_data_diff = starts_with_index and ends_with_entity_data
				else
					-- _EntityData diff end
					in_entity_data_diff = not (starts_with_index and not ends_with_entity_data)
				end
				
				-- Don't add _EntityData changes to the diff lines
				if not in_entity_data_diff then 
					diff[#diff+1] = s
				end
				if #diff == 30 then break end
			end
			
			-- Save which files are changed but don't count those with only whitespace changes or _EntityData
			-- Those are the files we want to log errors for
			local changed_files = {}
			for full_path, folder, file, ext in str:gmatch("Index:%s+" .. preset_path_pattern) do
				if file ~= "_EntityData" then
					table.insert(changed_files, { full_path = full_path, folder = folder, file = file, ext = ext })
				end
			end
			
			-- [NOTE] The diff is only in _EntityData.generated.lua files. This happens after committing a change in the ArtSpec editor 
			-- because this generates changes in both the Source and the Assets repositories. There's no need to do anything. 
			-- This diff will disappear in one of the next autobuilds.
			local only_entity_data_changes = #diff == 0
			
			-- Ignore changes if they're only in _EntityData files
			if not only_entity_data_changes and not only_whitespace_changes then
				table.insert(errors, { nil, " Resaving all presets created deltas! See changed files below. Use Tools->\"Resave All Presets\" from the game editor menu to test this.", "error" })
				
				-- Summary of changed files
				for full_path, folder, file, ext in new_status:gmatch("M%s+" .. preset_path_pattern) do
					-- Display _EntityData changes as warnings
					local entity_data_file = string.find(file, "_EntityData")
					-- Log errors only for files that have at least one non-whitespace change
					local whitespace_changes_file = not entity_data_file and table.find_value(changed_files, "file", file)
					if whitespace_changes_file and whitespace_changes_file.ext == ext then
						local err = string.format("Preset: %s   |   Preset type: %s   |   File: %s", string.find(file, "ClassDef") and "-" or file, folder, full_path)
						table.insert(errors, { nil, err, entity_data_file and "warning" or "error" })
					end
				end
				
				local err_msg = string.format("\nOld status:\n%s \nNew Status:\n%s \nDiff (up to 30 lines):\n%s", status, new_status, table.concat(diff, "\n"))
				table.insert(errors, { nil, err_msg, "warning" })
			end
		end
		
		--- Additional checks for integrity of the "preset -> generated file" pairs
		local preset_id_to_gen_file = {}
		for preset_name, presets in sorted_pairs(Presets) do
			local preset_class = _G[preset_name]
			
			if preset_class and preset_class.GeneratesClass then
				preset_id_to_gen_file[preset_name] = {}
				assert(preset_class:GetCompanionFileSavePath(preset_class:GetSavePath()))
				local gen_path = preset_class:GetCompanionFileSavePath(preset_class:GetSavePath())
				
				-- Check if generated file is missing for an existing preset entry
				ForEachPresetExtended(preset_name, function(preset, group)
					if preset:GetSavePath() then -- might be nil for mod items
						assert(preset:GetCompanionFileSavePath(preset:GetSavePath()))
						local preset_gen_path = preset:GetCompanionFileSavePath(preset:GetSavePath())
						-- Check if the generated file exists
						if io.exists(preset_gen_path) then
							if not preset_id_to_gen_file[preset_name][preset.save_in] then
								preset_id_to_gen_file[preset_name][preset.save_in] = {}
							end
							preset_id_to_gen_file[preset_name][preset.save_in][preset.id] = preset_gen_path
						else
							local err_msg = string.format("Generated lua file is missing for this preset: %s.%s.%s! Expected: %s", preset_name, preset.group, preset.id, preset_gen_path)
							table.insert(errors, { preset, err_msg })
						end
					end
				end)
				
				-- Check if a preset entry is missing for an existing generated file
				local preset_folder = string.match(gen_path, "(Lua/.+)/")
				if not preset_folder then
					goto continue
				end
				local files = io.listfiles(preset_folder, "*.generated.lua")
				local base_class = preset_class.ObjectBaseClass or preset_class.PresetClass or ""
				local extra_def_id = "__" .. base_class
				
				for _, f_path in ipairs(files) do
					if string.find(f_path, "ClassDef", 1, true) then
						goto skip_file
					end
					
					local id = string.match(f_path, "/.+/(.+)%.generated%.lua$") -- the file name is the preset id
					local dlc = string.match(f_path, "/Dlc/(.+)/Presets/") or "" -- get dlc name (if any)
					
					if id ~= extra_def_id and preset_id_to_gen_file[preset_name][dlc][id] ~= f_path then
						local err_msg = string.format("Preset entry is missing for this generated file: %s! Expected %s preset with id %s", f_path, preset_name, id )
						table.insert(errors, { nil, err_msg })
					end
					
					::skip_file::
				end	
			end
			
			::continue::
		end
		
		-- Process stored errors
		HandleResavePresetErrors(errors, game_tests)
	end
	
	function HandleResavePresetErrors(errors, game_tests)
		if #errors > 0 and not DbgAreDlcsMissing() then
			for idx, err in ipairs(errors) do
				local preset = err[1]
				local msg = err[2]
				assert(type(msg) == "string", "Error message should be a string")
				local err_type = err[3]
				
				if game_tests then
					if err_type == "warning" then
						GameTestsPrint(msg)
					else
						GameTestsError(msg)
					end
				else
					local err_msg = string.format("<color %s>[!]</color> %s", RGB(240, 0, 0), msg)
					if err_type == "warning" then
						StoreWarningSource(preset, err_msg)
					else
						StoreErrorSource(preset, err_msg)
					end
				end
			end
		end
	end
end


-- Bookmarks - preset or preset group unique path

function GetPresetOrGroupUniquePath(obj)
	return IsKindOf(obj, "Preset") and
		{ obj:GetGroup(), obj:GetId() } or
		{ obj[1]:GetGroup() }
end

function PresetOrGroupByUniquePath(class, path)
	local group, id = path[1], path[2]
	local class_table = g_Classes[class]
	local presets = Presets[class_table.PresetClass or class_table.class]
	local group = presets and presets[group]
	if not id then
		return group
	end
	return group and group[id]
end

function PresetClassesList()
	return ClassDescendantsList("Preset", function(class_name, class)
		return (class.PresetClass or class_name) == class_name
	end)
end


----- CrossRef

local IsKindOf = IsKindOf
local prop_eval = prop_eval
function FindPrestRef(refs, preset_class, obj, ...) -- ... is the reverse path that led to obj
	if IsKindOf(obj, "PropertyObject") then
		for _, prop_meta in ipairs(obj:GetProperties()) do
			local editor = prop_meta.editor
			if editor == "preset_id" and prop_eval(prop_meta.preset_class, obj, prop_meta) == preset_class then
				local preset_id = obj:GetProperty(prop_meta.id)
				if (preset_id or "") ~= "" then
					local list = refs[preset_id]
					if not list then
						refs[preset_id] = { { prop_meta.id, ... } }
					else
						list[#list + 1] = { prop_meta.id, ... }
					end
				end
			elseif editor == "preset_id_list" and prop_eval(prop_meta.preset_class, obj, prop_meta) == preset_class then
				local prop_id = prop_meta.id
				for i, preset_id in ipairs(obj:GetProperty(prop_id)) do
					if (preset_id or "") ~= "" then
						local list = refs[preset_id]
						if not list then
							refs[preset_id] = { { i, prop_id, ... } }
						else
							list[#list + 1] = { i, prop_id, ... }
						end
					end
				end
			elseif editor == "nested_obj" then
				local prop_id = prop_meta.id
				FindPrestRef(refs, preset_class, obj:GetProperty(prop_id), prop_id, ...)
			elseif editor == "nested_list" then
				local prop_id = prop_meta.id
				for i, sub_obj in ipairs(obj:GetProperty(prop_id)) do
					FindPrestRef(refs, preset_class, sub_obj, i, prop_id, ...)
				end
			end
		end
	end
	if type(obj) == "table" then
		for i, sub_obj in ipairs(obj) do
			if type(sub_obj) == "table" then
				FindPrestRef(refs, preset_class, sub_obj, i, ...)
			end
		end
	end
end

local PresetRefs = {}
local find = table.find
function OnMsg.GedObjectModified(obj, view)
	if not view and IsKindOf(obj, "Preset") then
		for preset_class in pairs(PresetRefs) do
			local obj_preset_class = obj.PrestClass or obj.class
			if find(g_Classes[preset_class].CrossRefPresets, obj_preset_class) then -- and preset_class ~= obj_preset_class
				PresetRefs[preset_class] = nil
				--print("clear", preset_class)
			end
		end
	end
end

-- return a list of references for each preset of a given class
function GetPresetCrossRef(preset_class, crossref_presets)
	--ExecutionHeatmapStart()
	--local t = GetPreciseTicks()
	local refs = {}
	for _, ref_preset in ipairs(crossref_presets) do
		ForEachPreset(ref_preset, function(preset, group, refs, preset_class, ref_preset)
			FindPrestRef(refs, preset_class, preset, preset.id, preset.group, ref_preset)
		end, refs, preset_class, ref_preset)
	end
	--print("Recalc", GetPreciseTicks() - t)
	--ExecutionHeatmapStop()
	return refs
end

local refs_text = Untranslated(" <color 0 160 0>refs: <GetCrossRefCount>")
local no_refs_text = Untranslated(" <color 160 0 0>refs: none</color>")
function Preset:GetCrossRefText()
	if #self.CrossRefPresets == 0 then return "" end
	local refs = PresetRefs[self.PresetClass or self.class]
	if not refs then return "" end
	return #refs[self.id] == 0 and no_refs_text or refs_text
end

function Preset:GetCrossRefCount()
	local refs = PresetRefs[self.PresetClass or self.class]
	if not refs then return "" end
	return #refs[self.id]
end

local concat = table.concat
local createtable = createtable
local function to_ref(t)
	local len = #t
	local res = createtable(len)
	for i = 1, #t do
		res[i] = t[len - i + 1]
	end
	return concat(res, " ")
end

function Preset:GetCrossRefCached()
	local preset_class = self.PresetClass or self.class
	local refs = PresetRefs[preset_class]
	if not refs then
		refs = GetPresetCrossRef(preset_class, self.CrossRefPresets)
		PresetRefs[preset_class] = refs
	end
	return refs and refs[self.id]
end

function Preset:GetCrossRef()
	return table.imap(self:GetCrossRefCached(), to_ref)
end

function Preset:OpenCrossRef(root, prop_id, ged, param, index)
	local refs = self:GetCrossRefCached()
	local ref = refs and refs[index]
	if not ref then return end
	CreateRealTimeThread(function(ref)
		local preset = table.get(Presets, ref[1], ref[2], ref[3])
		local ged = preset:OpenEditor()
		if ged and type(ref[4]) == "number" then
			local sel = { ref[4] }
			local i = 5
			while type(ref[i]) == "number" do
				sel[#sel + 1] = ref[i]
				i = i + 1
			end
			Sleep(150) -- wait for the preset selection to complete
			ged:SetSelection("SelectedPreset", sel, nil, "notify")
		end
	end, table.reverse(table.icopy(ref)))
end

function Preset:IsIdTaken(value)
	-- ids must be unique in the group
	local groups = Presets[self.PresetClass or self.class]
	local presets = groups and groups[self.group]
	local with_same_id = presets and presets[value]
	if with_same_id and with_same_id ~= self and with_same_id:GetSaveFolder() == self:GetSaveFolder() then
		return "A preset with this Id already exists in this group (for the same save location)."
	end
	-- for some presets ids must be globally unique
	with_same_id = self.GlobalMap and _G[self.GlobalMap][value]
	if with_same_id and with_same_id ~= self and with_same_id:GetSaveFolder() == self:GetSaveFolder() then
		return "A preset with this Id already exists."
	end
end

function FindPreset(preset_class, preset_id, group_id)
	if not preset_class or not preset_id then return end
	local class = g_Classes[preset_class]
	local presets = Presets[class.PresetClass or preset_class] or empty_table
	if class.GlobalMap then
		return _G[class.GlobalMap][preset_id]
	elseif group_id then
		local group = presets[group_id]
		return group and group[preset_id]
	else
		for _, group in ipairs(presets) do
			local preset = group[preset_id]
			if preset then
				return preset
			end
		end
	end
end

function Preset:OnItemDoubleClicked(item)
	if item.OnDoubleClick then
		item:OnDoubleClick()
	else
		-- by default, open the preset editor for the preset in the first preset_id property
		local preset_meta,value
		local props = item:GetProperties()
		for _, prop_meta in ipairs(props) do
			if prop_meta.editor=="preset_id" then
				preset_meta = prop_meta
				value = item:GetProperty(prop_meta.id)
				break
			end
		end	
		if preset_meta then
			local pclass = preset_meta.preset_class
			if type(pclass)=="function" then
				pclass = pclass(item)
			end
			CreateRealTimeThread(function()
				local ged = OpenPresetEditor(pclass)
				if ged and value then
					ged:SetSelection("root", PresetGetPath(FindPreset(pclass, value)))
				end
			end)
		end
	end
end


----- Creating/deleting presets from code

local preset_no_clone_props = { Id = true, Group = true, LastChange = true }

function InitPreset(preset, dont_sort, mark_clean)
	assert(type(preset.id) == "string" and preset.id ~= "")
	assert(preset.id:match(preset.PresetIdRegex))
	assert(not preset:IsIdTaken(preset.id))
	preset:Register()
	preset:PostLoad()
	if mark_clean then
		preset:MarkClean()
	else
		preset:MarkDirty()
	end
	if not dont_sort then
		preset:SortPresets()
	end
	if next(ParentTableCache) then
		PopulateParentTableCache(preset)
	end
	ObjModified(preset)
	return preset
end

local delayed_creation = rawget(_G, "DataLoaded") == false and {}

function OnMsg.DataLoading()
	local list = delayed_creation
	delayed_creation = nil
	for _, entry in ipairs(list) do
		InitPreset(PlaceObject(entry.class, entry.preset), true, entry.mark_clean)
	end
end

function CreatePreset(class, id, group, dont_sort, mark_clean)
	local preset = { id = id, group = group, from_code = true}
	if delayed_creation then
		delayed_creation[#delayed_creation + 1] = { class = class, preset = preset, mark_clean = mark_clean }
		return preset
	end
	return InitPreset(PlaceObject(class, preset), dont_sort, mark_clean)
end

function ClonePreset(preset, id, group, dont_sort)
	assert(not delayed_creation)
	local new_preset = PlaceObject(preset.class, { id = id, group = group or preset.group, from_code = true })
	for i, subitem in ipairs(preset) do
		new_preset[i] = subitem:Clone()
	end
	new_preset:CopyProperties(preset, preset:GetProperties(), preset_no_clone_props)
	return InitPreset(new_preset, dont_sort)
end

function DeletePreset(preset)
	assert(not delayed_creation)
	preset:RemoveSavedData()
	preset:delete()
end

----

DefineClass.PresetRef = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "PresetClass",   name = "Class",  default = "", editor = "class",  base_class = PropGetter("PresetBaseClass") },
		{ id = "PresetGroup",   name = "Group",  default = "", editor = "choice", items = function(self) return PresetGroupsCombo(self.PresetClass) end },
		{ id = "PresetId",      name = "Preset", default = "", editor = "preset_id", preset_class = PropGetter("PresetClass"), preset_group = PropGetter("PresetGroup") },
	},
	EditorView = Untranslated("<PresetClass><opt(PresetGroup, ' ', '')> <PresetId>"),
	PresetBaseClass = "Preset",
}


----- TODOPreset

DefineClass.TODOPreset = {
	__parents = { "Preset", },

	TODOItems = {
		"Implement",
		"Review",
		"Test",
	},
	NoInstances = true,
}

function Preset:GetEditorViewTODO()
	local v
	local todo = self.TODO or empty_table
	for _, item in ipairs(self.TODOItems) do
		if todo[item] then
			if v then
				v[#v + 1] = " "
			else
				local r, g, b = 255, 140, 0
				local color = table.get(const, "TODOItemColors", item)
				if color then
					r, g, b = GetRGB(color)
				end
				v = {string.format(" <color %d %d %d>[", r, g, b)}
			end
			v[#v + 1] = item
		end
	end
	if not v then return "" end
	v[#v + 1] = "]</color>"
	return Untranslated(table.concat(v, ""))
end
