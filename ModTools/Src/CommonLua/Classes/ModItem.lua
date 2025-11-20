if not config.Mods then
	DefineModItemPreset = empty_func
	g_FontReplaceMap = false
	return
end

function IsSimpleType(value)
	local vtype = type(value)
	if vtype == "string" or vtype == "number" or vtype == "boolean" or vtype == "nil" then
		return true
	end
	if vtype == "table" then
		return IsT(value) or IsRange(value)
	end
	if vtype == "userdata" then
		return IsPoint(value) or IsBox(value)
	end
end

function SimpleValueToStr(value, max_len)
	local str
	if IsT(value) then
		if IsUserText(T) then
			str = UserTextToLuaCode(value)
		else
			str = IDTextToLuaCode(TGetID(value), TDevModeGetEnglishText(value, not "deep", "no assert"))
		end
	else
		str = IsSimpleType(value) and ValueToLuaCode(value) or type(value)
	end
	if (max_len or 0) > 0 and #str > max_len then
		str = string.sub(str, 1, max_len) .. "..."
	end
	return str
end

DefineClass.ModItemUsingFiles = {
	__parents = { "ModItem" },
	properties = { 
		{category = "Mod", id = "CopyFiles", name = "CopyFileNames", default = false, editor = "prop_table", no_edit = true},
	}
}

function ModItemUsingFiles:GetFilesList()
	-- implement in the specific class to return a list of associated files/folders
end

function ModItemUsingFiles:GetFilesContents(filesList)
	filesList = filesList or self:GetFilesList()
	local serializedFiles = {}
	serializedFiles.mod_content_path = self.mod.content_path
	serializedFiles.mod_id = self.mod.id
	for _, filename in ipairs(filesList) do
		local is_folder = IsFolder(filename)
		local err, data = AsyncFileToString(filename)
		table.insert(serializedFiles, { filename = filename, data = data, is_folder = is_folder })
	end
	return serializedFiles
end

function ModItemUsingFiles.__toluacode(self, indent, pstr, GetPropFunc, injected_props)
	if GedSerializeInProgress then
		self.CopyFiles = self:GetFilesContents()
	end
	local code = ModItem.__toluacode(self, indent, pstr, GetPropFunc, injected_props)
	self.CopyFiles = nil
	return code
end

function ModItemUsingFiles:PasteFiles()
	if not self.CopyFiles then return end -- ResolvePasteFilesConflicts can clear the variable
	for _, file in ipairs(self.CopyFiles) do
		if file.filename and file.filename ~= "" then
			local folder = file.filename
			if not file.is_folder then
				folder = folder:match("^(.*)/[^/]*$")
			end
			
			local err = AsyncCreatePath(folder)
			if err then ModLog("Error creating path:", err) end
				
			if not file.is_folder and file.data then
				local err = AsyncStringToFile(file.filename, file.data)
				if err then ModLog("Error creating file:", err) end
			end
		end
	end
	self.CopyFiles = nil
end

-- replaces the "filename" of self.CopyFiles[index] with the new paths without conflicts
-- may also prompt user for a manual change to resolve the conflict
-- returns any necessary/handy info to be used in OnAfterPasteFiles
function ModItemUsingFiles:ResolvePasteFilesConflicts()
end

-- applies whatever changes need to be applied after the files have been created (some change the files' contents, so it need to be after paste)
function ModItemUsingFiles:OnAfterPasteFiles(changes_meta)
end

function ModItemUsingFiles:OnAfterEditorNew(parent, ged, is_paste)
	if self.CopyFiles and #self.CopyFiles > 0 then
		local changes_meta = self:ResolvePasteFilesConflicts(ged)
		self:PasteFiles()
		self:OnAfterPasteFiles(changes_meta)
	end
end

function ModItemUsingFiles:OnEditorDelete(parent, ged)
	AsyncFileDelete(self:GetFilesList())
end


----- ModItemCode

DefineClass.ModItemCode = {
	__parents = { "ModItemUsingFiles" },
	properties = {
		{
			category = "Mod", id = "name", name = "Name", default = "Script", editor = "text", 
			validate = function(self, value)
				value = value:trim_spaces()
				if value == "" then
					return "Please enter a valid name"
				end
				return self.mod:ForEachModItem("ModItemCode", function(item)
					if item ~= self and item.name == value then
						return "A code item with that name already exists"
					end
				end)
			end,
		},
		{ category = "Code", id = "CodeFileName", name = "File name", default = "", editor = "text", read_only = true, buttons = {{name = "Open", func = "OpenCodeFile"}},},
		{ category = "Code", id = "CodeError", name = "Error", default = "", editor = "text", lines = 1, max_lines = 3, read_only = true, dont_save = true, translate = false, code = true },
		{ category = "Code", id = "Preview", name = "Preview", default = "", editor = "text", lines = 10, max_lines = 30, wordwrap = false, read_only = true, dont_save = true, translate = false, code = true },
	},
	EditorName = "Code",
	EditorSubmenu = "Assets",
	preview = "",
	Documentation = "This mod item allows you to load a single file of Lua code in the Lua environment of the game. The code can then directly affect the game, or be used by some other mod items.",
	DocumentationLink = "Docs/ModItemCode.md.html",
	TestDescription = "Reloads lua."
}

function ModItemCode:OnEditorNew()
	self.name = self:FindFreeFilename(self.name)
end

function ModItemCode:EnsureFileExists()
	AsyncCreatePath(self.mod.content_path .. "Code/")
	local file_path = self:GetCodeFilePath()
	if file_path ~= "" and not io.exists(file_path) then
		return AsyncStringToFile(file_path, "")
	end
end

function ModItemCode:GetFilesList()
	self:EnsureFileExists()
	return {self:GetCodeFilePath()}
end

function ModItemCode:ResolvePasteFilesConflicts()
	self.name = self:FindFreeFilename(self.name)
	self.CopyFiles[1].filename = self:GetCodeFilePath()
end

function ModItemCode:OnAfterEditorNew(parent, ged, is_paste)
	self:EnsureFileExists()
end

function ModItemCode:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "name" then
		local old_file_name = self:GetCodeFilePath(old_value)
		local new_file_name = self:GetCodeFilePath()
		AsyncCreatePath(self.mod.content_path .. "Code/")
		local err
		if io.exists(old_file_name) then
			local data
			err, data = AsyncFileToString(old_file_name)
			err = err or AsyncStringToFile(new_file_name, data)
			if err then
				ged:ShowMessage("Error", string.format("Error creating %s", new_file_name))
				self.name = old_value
				ObjModified(self)
				return
			end
			AsyncFileDelete(old_file_name)
		elseif not io.exists(new_file_name) then
			err = AsyncStringToFile(new_file_name, "")
		end
	end
end

function ModItemCode:GetCodeFileName(name)
	name = name or self.name or ""
	if name == "" then return end
	return string.format("Code/%s.lua", name:gsub('[/?<>\\:*|"]', "_"))
end

function ModItemCode:OpenCodeFile(root, prop, ged)
	self:EnsureFileExists()
	ged:OpenFile(self:GetCodeFilePath())
end

function ModItemCode:GetPreview()
	local err, code = AsyncFileToString(self:GetCodeFilePath())
	self.preview = code
	return code or ""
end

function ModItemCode:FindFreeFilename(name)
	if name == "" then return name end
	
	local existing_code_files = {}
	self.mod:ForEachModItem("ModItemCode", function(item)
		if item ~= self then 
			existing_code_files[item.name] = true
		end
	end)
	
	local n = 1
	local folder, file_name, ext = SplitPath(name)
	local matching_digits = file_name:match("(%d*)$")
	local n = matching_digits and tonumber(matching_digits) or -1
	file_name = file_name:sub(1, file_name:len() - matching_digits:len())
	local new_file_name = (file_name .. tostring(n > 0 and n or ""))
	while existing_code_files[new_file_name] or io.exists(folder .. new_file_name .. ext) do
		n = n + 1
		new_file_name = (file_name .. tostring(n > 0 and n or ""))
	end
	return folder .. new_file_name .. ext
end

function ModItemCode:GetError()
	if not io.exists(self:GetCodeFilePath()) then return "No file! Click the 'Open' button to create it." end
	return self.mod:ForEachModItem("ModItemCode", function(item)
		if item ~= self and item.name == self.name then
			return "Multiple ModItemCode items point to the same script!"
		end
	end)
end

function ModItemCode:TestModItem(ged)
	if self.mod:UpdateCode() then
		ReloadLua()
	end
	ObjModified(self)
	ged:ShowMessage("Information", "Your code has been loaded and is currently active in the game.")
end

function OnMsg.ModCodeChanged(file, change)
	for i,mod in ipairs(ModsLoaded) do
		if not mod.packed then
			mod:ForEachModItem("ModItemCode", function(item)
				if string.find_lower(file, item.name) then
					ObjModified(item)
					return "break"
				end
			end)
		end
	end
end


----- T funcs

function TExtractText(T)
	if T == "" then
		return ""
	end
	if not IsT(T) then
		return T
	end
	if type(T) ~= "table" --[[shield for non-debug mode]] then
		local id = LightUserdataToLocId(T)
		return id and TranslationTable[id]
	end
	local ret = type(T[1]) == "number" and T[2] or T[1]
	if type(ret) == "string" then
		return ret
	end
	return TExtractText(ret)
end

function DuplicateT(v)
	if getmetatable(v) == TConcatMeta then
		local ret = {}
		for _, t in ipairs(v) do
			table.insert(ret, DuplicateT(t))
		end
		return setmetatable(ret, TConcatMeta)
	end
	v = TExtractText(v) or TTranslate(v, false, false)
	return T{RandomLocId(), v}
end

function DuplicateTs(obj, visited)
	visited = visited or {}
	for key, value in pairs(obj) do
		if value ~= "" and IsT(value) then
			obj[key] = DuplicateT(value)
		elseif type(value) == "table" and not visited[value] and not MembersReferencingParents[key] then
			visited[value] = true
			DuplicateTs(value, visited)
		end
	end
end


----- ModItemPreset

local function GetModSaveLocations(self)
	local mod = self:GetMod()
	if mod then
		return {{ text = "Mod " .. mod.id, value = "Mod/" .. mod.id }}
	end
end

function DefineModItemPreset(preset, class)
	class = class or {}
	class.ModdedPresetClass = preset
	class.EditorView = ModItem.EditorView
	class.__parents = { "ModItemPreset", preset, }
	class.GetError = ModItemPreset.GetError
	class.GetPresetSaveLocations = GetModSaveLocations
	class.NoInstances = true
	
	local properties = class.properties or {}
	local id_prop = table.copy(table.find_value(Preset.properties, "id", "Id"))
	local group_prop = table.copy(table.find_value(Preset.properties, "id", "Group"))
	id_prop.category = "Mod"
	group_prop.category = "Mod"
	group_prop.default = class.group or group_prop.default
	table.insert(properties, id_prop)
	table.insert(properties, group_prop)
	table.insert(properties, { id = "Comment", no_edit = true, }) -- duplicates with ModItem's comment property
	table.insert(properties, { category = "Mod", id = "Documentation", dont_save = true, editor = "documentation", sort_order = 9999999 }) -- duplicates with ModItem's comment property
	table.insert(properties, { id = "new_in", editor = false })
	class.properties = properties
	
	UndefineClass("ModItem" .. preset)
	DefineClass("ModItem" .. preset, class)
	return class
end

function DefineModItemCompositeObject(preset, class)
	local class = DefineModItemPreset(preset, class)
	class.__parents = { "ModItemCompositeObject", preset, }
	class.new = function(class, obj)
		obj = CompositeDef.new(class, obj)
		obj = ModItemPreset.new(class, obj)
		return obj
	end
	class.GetProperties = ModItemCompositeObject.GetProperties
	return class
end

DefineClass.ModItemCompositeObject = {
	__parents = { "ModItemPreset" },
	mod_properties_cache = false,
	NoInstances = true,
}

function OnMsg.ClassesBuilt()
	ClassDescendantsList("ModItemPreset", function(name, class)
		for idx, prop in ipairs(class.properties) do
			if prop.category == "Preset" then
				prop = table.copy(prop)
				prop.category = "Mod"
				class.properties[idx] = prop
			end
		end
	end)
end

-- making this a local function to avoid duplication in the "Copy from" and "Copy from group"; mostly for the filter func
local function GetFilteredPresetsCombo(obj, group)
	return PresetsCombo(obj.PresetClass or obj.class,
								group,
								nil,
								function(preset) return preset ~= obj and not preset.Obsolete end)()
end

DefineClass.ModItemPreset = {
	__parents = { "PresetWithModdingSupport" },
	properties = {
	},
	EditorView = ModItem.EditorView,
	ModItemDescription = Untranslated("<u(id)>"),
	ModdedPresetClass = false,
	NoInstances = true,
	save_in = "none",
	TestDescription = "Loads the mod item's data in the game.",
}

function ModItemPreset:OnCopyFrom(preset)
end

function ModItemPreset:CopyPreset(ged)
	local preset_class = self.PresetClass or self.class
	local preset_group = self.PresetClass ~= self.ModdedPresetClass and not self.HasGroups and self.ModdedPresetClass or self.__copy_group
	if preset_group == "" and not self.HasGroups then 
		preset_group = self.group
	end
	local id = self.__copy
	local preset
	ForEachPresetExtended(preset_class,
		function(obj)
			if obj.group == preset_group and obj.id == id and obj ~= self then
				preset = obj
				return "break"
			end
		end
	)
	if not preset then
		return
	end
	
	local function do_copy()
		local blacklist = { "Id", "Group", "comment", "__copy" }
		self:GatherPropertiesBlacklisted(blacklist)
		CopyPropertiesBlacklisted(preset, self, blacklist)
		
		--copy even default value props to prevent leftovers from previous copies
		local presetProps = preset:GetProperties()
		for _, prop in ipairs(presetProps) do
			local propId = prop.id
			if not table.find(blacklist, propId) and preset:IsPropertyDefault(propId, prop) then
				self[propId] = nil
			end
		end
		
		table.iclear(self)
		local count = 0
		for _, value in ipairs(preset) do
			local err, copy = CopyValue(value)
			assert(not err, err)
			if not err then
				count = count + 1
				self[count] = copy
			end
		end
		PopulateParentTableCache(self)
		DuplicateTs(self)
		
		self:OnCopyFrom(preset)
		if ged and ged.app_template == "ModEditor" then
			ObjModified(ged:ResolveObj("root"))
		else
			ObjModifiedMod(self.mod)
		end
		ObjModified(self)
	end
	
	self.__copy = nil
	self.__copy_group = nil
	ObjModified(self)
	
	if ged and ged.app_template == "ModEditor" then
		CreateRealTimeThread(function()
			local fmt = "Do you want to copy all properties from %s.%s?\n\nThe current values of the ModItem properties will be lost."
			local msg = string.format(fmt, preset_group, id)
			if ged:WaitQuestion("Warning", msg, "Yes", "No") ~= "ok" then
				self.__copy = nil
				self.__copy_group = nil
				ObjModified(self)
				return
			end
			do_copy()
		end)
	else
		do_copy()
	end
end

function ModItemPreset:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "__copy" then
		self:CopyPreset(ged)
	end
end

function ModItemPreset:OnAfterEditorNew(parent, ged, is_paste, duplicate_id, mod_id)
	-- Mod item presets can be added through Preset Editors (see GedOpClonePresetInMod)
	-- In those cases the reference to the mod will be added from there
	if ged and ged.app_template ~= "ModEditor" then
		if self.mod then
			-- Update the mod manually
			if self.mod:ItemsLoaded() and not self.mod:IsPacked() then
				table.insert(self.mod.items, self)
				self:MarkDirty()
				self.mod:MarkDirty()
			end
			ObjModifiedMod(self.mod)
		end
		return
	end
	
	self:MarkDirty()
end

function ModItemPreset:OnEditorDelete(mod, ged)
	-- Update the mod and Mod Editor tree panel whenever a mod item is deleted from a Preset Editor
	if ged and ged.app_template ~= "ModEditor" then
		if self.mod and self.mod:ItemsLoaded() and not self.mod:IsPacked() then
			local idx = table.find(self.mod.items, self)
			if idx then
				table.remove(self.mod.items, idx)
				self.mod:MarkDirty()
				ObjModifiedMod(self.mod)
			end
		end
		return
	end
	
	if Presets[self.ModdedPresetClass] then
		ObjModified(Presets[self.ModdedPresetClass])
	end
end

function ModItemPreset:TestModItem(ged)
	self:PostLoad()
	if self:GetCodeFileName() then
		self:PostSave()
		if self.mod:UpdateCode() then
			ReloadLua()
		end
		ged:ShowMessage("Information", "The preset has been loaded and is currently active in the game.")
	end
end


function ModItemPreset:GetWarning()
	local warning = g_Classes[self.ModdedPresetClass].GetWarning(self)
	return warning or
		self:IsDirty() and self:GetCodeFileName() and "Use the Test button or save the mod to test your changes."
end

function ModItemPreset:GetError()
	if self.id == "" then
		return "Please specify mod item Id."
	end
	return g_Classes[self.ModdedPresetClass].GetError(self)
end

function ModItemPreset:IsReadOnly()
	return ModItem.IsReadOnly(self)
end

function ModItemPreset:GetAffectedResources()
	if self.ModdedPresetClass and self.id and self.id ~= "" then
		local affected_resources = {}
		table.insert(affected_resources, ModResourcePreset:new({
			mod = self.mod,
			Class = self.ModdedPresetClass,
			Id = self.id,
			ClassDisplayName = self.EditorName,
		}))
		return affected_resources
	end

	return empty_table
end

function OnMsg.ClassesPostprocess()
	ClassDescendantsList("ModItemPreset", function(name, class)
		class.PresetClass = class.PresetClass or class.ModdedPresetClass
	end)
end

function OnMsg.ModsReloaded()
	for class, presets in pairs(Presets) do
		_G[class]:SortPresets()
	end
end

----- ModResourcePreset - Describes a preset affected by a mod. The preset can be either added or replaced, or have a specific property value changed.
DefineClass.ModResourcePreset = {
	__parents = { "ModResourceDescriptor" },
	properties = {
		{ id = "Class", name = "Preset class",    editor = "text", default = false, },
		{ id = "Group", name = "Preset group",    editor = "text", default = false, },
		{ id = "Id",    name = "Preset id",       editor = "text", default = false, },
		{ id = "Prop",  name = "Preset property", editor = "text", default = false, },
		{ id = "ClassDisplayName", name = "Class display name", editor = "text", default = false, },
	},
	EditorView = Untranslated("<color 0 143 0>Preset class:</color><Class> <color o 143 0>Id:</color> <Id>"),
}

function ModResourcePreset:CheckForConflict(other)
	return self.Class and self.Class == other.Class and self.Group == other.Group and self.Id and self.Id == other.Id and ((self.Prop and self.Prop == other.Prop) or (not self.Prop or not other.Prop))
end

function ModResourcePreset:GetResourceTextDescription()
	return string.format("%s \"%s\"", self.ClassDisplayName or self.Class, self.Id)
end

----- ModItemLightmodel

DefineModItemPreset("LightmodelPreset", {
	EditorName = "Lightmodel",
	EditorSubmenu = "Maps",
	properties = {
		{ id = "cubemap_capture_preview" },
		{ id = "exterior_envmap" },
		{ id = "ext_env_exposure" },
		{ id = "ExteriorEnvmapImage" },
		{ id = "interior_envmap" },
		{ id = "int_env_exposure" },
		{ id = "InteriorEnvmapImage" },
		{ id = "env_exterior_capture_sky_exp" },
		{ id = "env_exterior_capture_sun_int" },
		{ id = "env_exterior_capture_pos" },
		{ id = "env_interior_capture_sky_exp" },
		{ id = "env_interior_capture_sun_int" },
		{ id = "env_interior_capture_pos" },
		{ id = "env_capture_map" },
		{ id = "env_capture" },
		{ id = "env_view_site" },
		{ id = "hdr_pano" },
		{ id = "lm_capture" },
		{ id = "__" },
	},
	Documentation = "Define a set of lighting parameters controlling the look of the day/night cycle.",
	TestDescription = "Overrides the current lightmodel."
})

function ModItemLightmodelPreset:GetCubemapWarning()
end

function ModItemLightmodelPreset:TestModItem(ged)
	SetLightmodelOverride(CurrentMap, 1, LightmodelOverride ~= self and self)
end

if FirstLoad then
	EntityLoadEntities = {}
end

function DelayedLoadEntity(mod, entity_name)
	local idx = table.find(EntityLoadEntities, 2, entity_name)
	if idx then
		if mod == EntityLoadEntities[idx][1] then
			return
		end
		ModLog("%s overrides entity %s from %s", mod.id, entity_name, EntityLoadEntities[idx][1].id)
		table.remove(EntityLoadEntities, idx)
	end
	local entity_filename = mod.content_path .. "Entities/" .. entity_name .. ".entjson"
	if not io.exists(entity_filename) then
		ModLog("Failed to open entity file %s", entity_filename)
		return
	end
	EntityLoadEntities[#EntityLoadEntities+1] = {mod, entity_name, entity_filename}
end

function WaitDelayedLoadEntities()
	if #EntityLoadEntities > 0 then
		local list = EntityLoadEntities
		EntityLoadEntities = {}
		AsyncLoadAdditionalEntities( table.map(list, 3) )
		ReloadFadeCategories(true)
		ReloadClassEntities()
		Msg("EntitiesLoaded")
		Msg("AdditionalEntitiesLoaded")

		for i, data in ipairs(list) do
			if not IsValidEntity(data[2]) then
				ModLog("Mod %s failed to load %s", data[1]:GetModLabel("plainText"), data[2])
			end
		end
	end
end

function RegisterModDelayedLoadEntities(mods)
	for i, mod in ipairs(mods) do
		for j, entity_name in ipairs(mod.entities) do
			DelayedLoadEntity(mod, entity_name)
		end
	end
end

function GetModEntities()
	local results = {}
	for _, mod in ipairs(ModsLoaded) do
		table.iappend(results, mod.entities)
	end
	table.sort(results)
	return results
end


----

if Platform.developer then
	g_HgnvCompressPath = "svnSrc/Tools/hgnvcompress/Bin/hgnvcompress.exe"
	g_HgimgcvtPath = "svnSrc/Tools/hgimgcvt/Bin/hgimgcvt.exe"
	g_OpusCvtPath = "svnSrc/ExternalTools/opusenc.exe"
else
	g_HgnvCompressPath = "ModTools/hgnvcompress.exe"
	g_HgimgcvtPath = "ModTools/hgimgcvt.exe"
	g_OpusCvtPath = "ModTools/opusenc.exe"
end


----- ModItemFont

if FirstLoad then
	g_FontReplaceMap = {}
end

DefineClass.FontAsset = {
	__parents = { "InitDone" },
	
	properties = {
		{ id = "FontPath", name = "Font path", editor = "browse", 
			default = false, filter = "Font files|*.ttf;*.otf", 
			mod_dst = function() return GetModAssetDestFolder("Font") end },
	},
}

function FontAsset:Done()
	if self.FontPath then
		AsyncDeletePath(self.FontPath)
	end
end

function FontAsset:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "FontPath" then				
		GedSetUiStatus("mod_import_font_asset", "Importing font...")
		-- Delete the old font file if there's one
		if old_value then
			AsyncDeletePath(old_value)
		end

		-- Load the new font
		if self.FontPath then
			local ok = UIL.LoadFont(self.FontPath)
			if not ok then
				ged:ShowMessage("Failed importing font", "The font file could not be processed correctly. Please try another font file or format. \nRead the mod item font documentation for more details on supported formats.")
				AsyncDeletePath(self.FontPath)
				self.FontPath = nil
			else
				ged:ShowMessage("Success", "Font loaded successfully.")
			end
		end
		
		GedSetUiStatus("mod_import_font_asset")
	end
end

local function font_items()
	return UIL.GetAllFontNames()
end

DefineClass.FontReplaceMapping = {
	__parents = { "InitDone" },
	
	properties = {
		{ id = "Replace", name = "Replace", editor = "choice", default = false, items = font_items },
		{ id = "With", name = "With", editor = "choice", default = false, items = font_items },
	},
}

function FontReplaceMapping:Done()
	if self.Replace and g_FontReplaceMap then
		g_FontReplaceMap[self.Replace] = nil
	end
end

function FontReplaceMapping:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "Replace" then
		if old_value and g_FontReplaceMap then
			g_FontReplaceMap[old_value] = nil
		end
	end
	
	if self.Replace and self.With and g_FontReplaceMap then
		g_FontReplaceMap[self.Replace] = self.With
		Msg("TranslationChanged")
	end
end

DefineClass.ModItemFont = {
	__parents = { "ModItemUsingFiles", },

	properties = {
		{ category = "Font assets", id = "AssetFiles", name = "Font asset files", editor = "nested_list", default = false, 
			base_class = "FontAsset", auto_expand = true, help = "Import TTF and OTF font files to be loaded into the game", },	
		
		{ category = "Font replace mapping", id = "ReplaceMappings", name = "Font replace mappings", editor = "nested_list", 
			default = false, base_class = "FontReplaceMapping", auto_expand = true, 
			help = "Choose fonts to replace and which fonts to replace them with", },
		
		{ category = "Font replace mapping", id = "TextStylesHelp", name = "TextStyles help", editor = "help", default = false, 
			help = "You can also replace individual text styles by adding \"TextStyle\" mod items.", },
	},
	
	EditorName = "Font",
	EditorSubmenu = "Assets",
	Documentation = "Imports new font files and defines which in-game fonts should be replaced by them.",
	DocumentationLink = "Docs/ModItemFont.md.html",
	ModAssetType = "Font",
}

function ModItemFont:OnEditorNew(mod, ged, is_paste)
	self.name = "Font"
end

function ModItemFont:GetFontTargetPath()
	return SlashTerminate(self.mod.content_path) .. "Fonts"
end

function ModItemFont:OnModLoad()
	self:LoadFonts()
	self:ApplyFontReplaceMapping()
	Msg("TranslationChanged")
end

function ModItemFont:OnModUnload()
	self:RemoveFontReplaceMapping()
	Msg("TranslationChanged")
end

function ModItemFont:LoadFonts()
	if not self.AssetFiles then return false end
	
	for _, font_asset in ipairs(self.AssetFiles) do
		if font_asset.FontPath then
			local ok = UIL.LoadFont(font_asset.FontPath)
			if not ok then
				ModLog("Failed to load font %s.", font_asset.FontPath)
			end
		end
	end
end

function ModItemFont:ApplyFontReplaceMapping()
	if not self.ReplaceMappings or not g_FontReplaceMap then return false end
	
	for _, mapping in ipairs(self.ReplaceMappings) do
		if mapping.Replace and mapping.With then
			g_FontReplaceMap[mapping.Replace] = mapping.With
		end
	end
end

function ModItemFont:RemoveFontReplaceMapping()
	if not self.ReplaceMappings or not g_FontReplaceMap then return false end
	
	for _, mapping in ipairs(self.ReplaceMappings) do
		if mapping.Replace then
			g_FontReplaceMap[mapping.Replace] = nil
		end
	end
end

function ModItemFont:GetAffectedResources()
	if self.ReplaceMappings then
		local affected_resources = {}	
		for _, mapping in ipairs(self.ReplaceMappings) do
			if mapping.Replace and mapping.With then
				table.insert(affected_resources, ModResourceFont:new({
					mod = self.mod,
					Font = mapping.Replace
				}))
			end
		end
		return affected_resources
	end
	
	return empty_table
end

function ModItemFont:GetFilesList()
	local slf = self
	local files_list = {}
	for _, font_asset in ipairs(self.AssetFiles) do
		table.insert(files_list, font_asset.FontPath or "")
	end
	return files_list
end

function ModItemFont:FindFreeFilename(name)
	if name == "" then return name end
	local n = 1
	local folder, file_name, ext = SplitPath(name)
	local matching_digits = file_name:match("(%d*)$")
	local n = matching_digits and tonumber(matching_digits) or -1
	file_name = file_name:sub(1, file_name:len() - matching_digits:len())
	while io.exists(folder .. (file_name .. tostring(n > 0 and n or "")) .. ext) do
		n = n + 1
	end
	return folder .. (file_name .. tostring(n > 0 and n or "")) .. ext
end

function ModItemFont:ResolvePasteFilesConflicts()
	for index, _ in ipairs(self.CopyFiles) do
		self.CopyFiles[index].filename = self.CopyFiles[index].filename:gsub(self.CopyFiles.mod_content_path, self.mod.content_path)
		self.CopyFiles[index].filename = self:FindFreeFilename(self.CopyFiles[index].filename)
		if self.CopyFiles[index].data then
			self.AssetFiles[index].FontPath = self.CopyFiles[index].filename
		end
	end
end

function ModItemFont:OnAfterEditorNew(parent, ged, is_paste)
	local err = AsyncCreatePath(self:GetFontTargetPath())
end

----- ModResourceFont - Describes a font replaced by a mod.
DefineClass.ModResourceFont = {
	__parents = { "ModResourceDescriptor" },
	properties = {
		{ id = "Font", name = "Font name", editor = "text", default = false, },
	},
	EditorView = Untranslated("<color 0 143 0>Font:</color><Font>"),
}

function ModResourceFont:CheckForConflict(other)
	return self.Font and self.Font == other.Font
end

function ModResourceFont:GetResourceTextDescription()
	return string.format("\"%s\" font", self.Font)
end

----- ModItemGameValue

DefineClass.ModItemGameValue = {
	__parents = { "ModItem" },
	properties = {
		{ id = "name", default = false, editor = false, },
		{ category = "GameValue", id = "category", name = "Category",  default = "Gameplay", editor = "choice",
			items = ClassCategoriesCombo("Consts")},
		{ category = "GameValue", id = "id",       name = "ID",        default = "", editor = "choice",
			items = ClassPropertiesCombo("Consts", "category", "") },
		{ category = "GameValue", id = "const_name",		name = "Name",          default = "", editor = "text",  read_only = true, dont_save = true},
		{ category = "GameValue", id = "help", 			name = "Help",     default = "", editor = "text",  read_only = true, dont_save = true},
		{ category = "GameValue", id = "default_value", name = "Default value", default = 0, editor = "number", read_only = true, dont_save = true},
		{ category = "GameValue", id = "percent", 		name = "Percent",       default = 0, editor = "number",},
		{ category = "GameValue", id = "amount", 			name = "Amount",        default = 0, editor = "number",},
		{ category = "GameValue", id = "modified_value",name = "Modified value",default = 0, editor = "number", read_only = true, dont_save = true},
	},
	EditorName = "Game value",
	EditorSubmenu = "Gameplay",
	is_data = true,
}

function ModItemGameValue:Getconst_name()
	local metadata = Consts:GetPropertyMetadata(self.id)
	return _InternalTranslate(metadata and metadata.name or "")
end

function ModItemGameValue:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "category" then
		self.id = ""
	end
end

function ModItemGameValue:GetProperties()
	local properties = {}
	for _, prop_meta in ipairs(self.properties) do
		local prop_id = prop_meta.id
		if prop_id == "default_value" or prop_id == "amount" or prop_id == "modified_value" then
			local const_meta = Consts:GetPropertyMetadata(self.id)
			if const_meta then
				prop_meta = table.copy(prop_meta)
				prop_meta.scale = const_meta.scale
			end
		end
		properties[#properties + 1] = prop_meta
	end
	return properties
end

function ModItemGameValue:Gethelp()
	local metadata = Consts:GetPropertyMetadata(self.id)
	return _InternalTranslate(metadata and metadata.help or "")
end

function ModItemGameValue:Getdefault_value()
	return Consts:GetDefaultPropertyValue(self.id) or 0
end

function ModItemGameValue:Getmodified_value()
	local default_value = Consts:GetDefaultPropertyValue(self.id) or 0
	return MulDivRound(default_value, self.percent + 100, 100) + self.amount
end

function ModItemGameValue:ResetProperties()
	self.id = self:GetDefaultPropertyValue("id")
	self.const_name = self:GetDefaultPropertyValue("const_name")
	self.help = self:GetDefaultPropertyValue("help")
	self.default_value = self:GetDefaultPropertyValue("default_value")
	self.modified_value = self:GetDefaultPropertyValue("modified_value")
end

function ModItemGameValue:GetModItemDescription()
	if self.id == "" then return "" end 
	local pct = self.percent ~= 0 and string.format(" %+d%%", self.percent) or ""
	local const_meta = Consts:GetPropertyMetadata(self.id)
	local prefix = self.amount > 0 and "+" or ""
	local amount = self.amount ~= 0 and prefix .. FormatNumberProp(self.amount, const_meta.scale) or ""
	return Untranslated(string.format("%s.%s %s %s", self.category, self.id, pct, amount))
end

function GenerateGameValueDoc()
	if not g_Classes.Consts then return end
	local output = {}
	local categories = ClassCategoriesCombo("Consts")()
	local out = function(...)
		output[#output+1] = string.format(...)
	end
	local props = Consts:GetProperties()
	for _, category in ipairs(categories) do
		out("## %s", category)
		for _, prop in ipairs(props) do
			if prop.category == category then
				out("%s\n:\t*g_Consts.%s*<br>\n\t%s\n", _InternalTranslate(prop.name), prop.id, _InternalTranslate(prop.help or prop.name))
			end
		end
	end
	local err, suffix = AsyncFileToString("svnProject/Docs/ModTools/empty.md.html")
	if err then return err end
	output[#output+1] = suffix
	AsyncStringToFile("svnProject/Docs/ModTools/ModItemGameValue_list.md.html", table.concat(output, "\n"))
end

----

function GenerateObjectDocs(base_class)
	-- extract list of classes
	local list = ClassDescendantsList(base_class)
	
	-- generate documentation using the classes' Documentation property and property metadata
	local output = { string.format("# Documentation for *%s objects*\n", base_class) }
	local base_props = g_Classes[base_class]:GetProperties()
	
	local hidden_dlc_list = {}
	ForEachPreset("DLCConfig", function(p)
		if not p.public then hidden_dlc_list[p.id] = true end
	end)
	
	local hidden_classdef_list = {} 
	ForEachPreset(base_class.."Def", function(p)
		local save_in = p:HasMember("save_in") and p.save_in or nil
		if save_in and hidden_dlc_list[save_in] then 
			hidden_classdef_list[p.id] = p.save_in 
		end
	end)
	
	for _, name in ipairs(list) do
		local class = g_Classes[name]
		if class:HasMember("Documentation") and class.Documentation and not hidden_classdef_list[name] then 
			output[#output+1] = string.format("## %s\n", name)
			output[#output+1] = class.Documentation
			for _, prop in ipairs(class:GetProperties()) do
				if not table.find(base_props, "id", prop.id) then
					if prop.help and prop.help ~= "" then
						output[#output+1] = string.format("%s\n: %s\n", prop.name or prop.id, prop.help)
					else
						--print("Missing documentation for property", prop.name or prop.id, "of class", name)
					end
				end
			end
		else
			--print("Missing documentation for class", name)
		end
	end
	
	OutputDocsFile(string.format("Lua%sDoc.md.html", base_class), output)
end

if config.RunUnpacked and Platform.developer then
	-- Auto-generated docs for effects, conditions, etc.
	function OnMsg.PresetSave(class)
		local classdef = g_Classes[class]
		if IsKindOf(classdef, "ClassDef") then
			GenerateObjectDocs("Effect")
			GenerateObjectDocs("Condition")
		elseif IsKindOf(classdef, "ConstDef") then
			GenerateGameValueDoc()
		end
	end
end

function GetAllLanguages()
	local languages = table.copy(AllLanguages, "deep")
	table.insert(languages, 1, { value = "Any", text = "Any", iso_639_1 = "en" })
	return languages
end

DefineClass.ModItemLocTable = {
	__parents = { "ModItem" },
	properties = {
		{ id = "name", default = false, editor = false },
		{ category = "Mod", id = "language", name = "Language",  default = "Any", editor = "dropdownlist", items = GetAllLanguages() },
		{ category = "Mod", id = "filename", name = "Filename",  editor = "browse",  filter = "Comma separated values (*.csv)|*.csv", default = "" },
	},
	EditorName = "Localization",
	EditorSubmenu = "Assets",
	ModItemDescription = Untranslated("<u(language)>"),
	Documentation = "Adds translation tables to localize the game in other languages.",
	DocumentationLink = "Docs/ModItemLocTable.md.html",
	TestDescription = "Loads the translation table."
}	

function ModItemLocTable:OnModLoad()
	if self.language == GetLanguage() or self.language == "Any" then
		if io.exists(self.filename) then
			LoadTranslationTableFile(self.filename)
			Msg("TranslationChanged")
		end
	end
end

function ModItemLocTable:TestModItem()
	if io.exists(self.filename) then
		LoadTranslationTableFile(self.filename)
		Msg("TranslationChanged")
	end
end


----- XTemplate

DefineModItemPreset("XTemplate", {
	GetSaveFolder = function() end,
	EditorName = "UI Template (XTemplate)",
	EditorSubmenu = "Other",
	TestDescription = "Opens a preview of the template."
})

function ModItemXTemplate:TestModItem(ged)
	GedOpPreviewXTemplate(ged, self, false)
end

function ModItemXTemplate:GetSaveFolder(...)
	return ModItemPreset.GetSaveFolder(self, ...)
end

function ModItemXTemplate:GetSavePath(...)
	return ModItemPreset.GetSavePath(self, ...)
end

------ XDef

DefineModItemPreset("XDef", {
	GetSaveFolder = function() end,
	EditorName = "XDef (UI)",
	EditorSubmenu = "Other",	
	TestDescription = "Opens a preview."	
})

function ModItemXDef:TestModItem(ged)
	GedOpPreviewXTemplate(ged, self, false)
end

function ModItemXDef:GetSaveFolder(...)
	return ModItemPreset.GetSaveFolder(self, ...)
end

function ModItemXDef:GetSavePath(...)
	return ModItemPreset.GetSavePath(self, ...)
end

function ModItemXDef:GenerateCompanionFileCode(code)
	local file_path = self:GetCodeFilePath()
	XDef.GenerateCompanionFileCode(self, code, nil, file_path)
end

------ SoundPreset

DefineModItemPreset("SoundPreset", {
	EditorName = "Sound",
	EditorSubmenu = "Other",
	Documentation = "Defines sound presets which can be played via the ActionFXSound mod item.",
	DocumentationLink = "Docs/ModItemSound.md.html",
	TestDescription = "Plays the sound file.",
	GetSoundFiles = empty_func,
	SoundExtList = {".opus", ".wav"},
	SoundFilter = "Sample File (*.opus;*.wav)|*.opus;*.wav",
	ModAssetType = "Sound",
})

function ModItemSoundPreset:GetSoundFolder()
	if self.mod then
		return self.mod.content_path .. "Sounds/"
	end
end

function ModItemSoundPreset:TestModItem(ged)
	LoadSoundBank(self)
	GedPlaySoundPreset(ged)
end

function ModItemSoundPreset:OnModPresetLoad()
	for _, sample in ipairs(self) do
		if sample.file:find(".") then
			local path, name, ext = SplitPath(sample.file)
			if (ext or "") ~= "" then
				sample.file = path .. name
			end
		end
	end
end

------ ActionFX

local function GenerateUniqueActionFXHandle(mod_item)
	local mod_id = mod_item.mod.id
	local index = mod_item.mod:FindModItem(mod_item)
	while true do
		local handle = string.format("%s_%d", mod_id, index)
		local any_collisions
		mod_item.mod:ForEachModItem("ActionFX", function(other_item)
			if other_item ~= mod_item then
				if other_item.handle == handle then
					any_collisions = true
					return "break"
				end
			end
		end)
		if not any_collisions then
			return handle
		else
			index = index + 1
		end
	end
end

local function GetFilteredPresets(obj, group, class)
	local presets = {}
	for _, preset in ipairs(Presets.FXPreset[group]) do
		if preset ~= obj and not preset.Obsolete and not preset.Disabled and IsKindOf(preset, class) then
			presets[#presets + 1] = {
				value = preset.id,
				text = tostring(preset.Action) .. "-" .. tostring(preset.Moment) .. "-" .. tostring(preset.Actor) .. "-" .. tostring(preset.Target)
			}
		end
	end
	table.sortby_field(presets, "text")
	table.insert(presets, 1, {value = "", text = ""})
	return presets
end

local function HasFilteredPresets(obj, group, class)
	for _, preset in ipairs(Presets.FXPreset[group]) do
		if preset ~= obj and not preset.Obsolete and IsKindOf(preset, class) then
			return true
		end
	end
end

local function GetFilteredGroups(obj, class)
	local groups = {}
	for group in pairs(Presets.FXPreset) do
		if type(group) == "string" and group ~= "Obsolete" and HasFilteredPresets(obj, group, class) then
			groups[#groups + 1] = group
		end
	end
	table.sort(groups)
	table.insert(groups, 1, "")
	return groups
end

function DefineModItemActionFX(class, editor_name)
	local actionfx_mod_class = DefineModItemPreset(class, {
		EditorName = editor_name,
		EditorSubmenu = "ActionFX",
		EditorShortcut = false,
		TestDescription = "Plays the fx with actor and target the selected object."
	})
	
	actionfx_mod_class.SetId = function(self, id)
		self.handle = id
		return Preset.SetId(self, id)
	end

	actionfx_mod_class.GetSavePath = function(self, ...)
		return ModItemPreset.GetSavePath(self, ...)
	end

	actionfx_mod_class.delete = function(self)
		return g_Classes[self.ModdedPresetClass].delete(self)
	end

	actionfx_mod_class.TestModItem = function(self, ged)
		PlayFX(self.Action, self.Moment, SelectedObj, SelectedObj)
	end
	
	actionfx_mod_class.OnCopyFrom = function(self, preset)
		RebuildFXRules()
	end

	actionfx_mod_class.PreSave = function(self)
		if not self.handle and self.mod then
			if self.id == "" then
				self:SetId(self.mod:GenerateModItemId(self))
			end
			self.handle = self.id
		end
		return ModItemPreset.PreSave(self)
	end
	
	local properties = actionfx_mod_class.properties or {}
	table.iappend(properties, {
		{
			category = "Mod", id = "__copy_group", name = "Copy from group", default = "", editor = "combo", dont_save = true,
			items = function(obj)
				return GetFilteredGroups(obj, class)
			end,
			no_edit = function (obj)
				return not obj.HasGroups
			end,
		},
		{
			category = "Mod", id = "__copy", name = "Copy from", default = "", editor = "combo", dont_save = true,
			items = function(obj) 
				return GetFilteredPresets(obj, obj.__copy_group, class) 
			end,
			read_only = function(self)
				return self.__copy_group == ""
			end,
		},
	})
	
	actionfx_mod_class.ModItemDescription = function (self)
		return self:DescribeForEditor()
	end
end

DefineModItemActionFX("ActionFXSound", "ActionFX Sound")
DefineModItemActionFX("ActionFXObject", "ActionFX Object")
DefineModItemActionFX("ActionFXLight", "ActionFX Light")
DefineModItemActionFX("ActionFXColorization", "ActionFX Colorization")
DefineModItemActionFX("ActionFXParticles", "ActionFX Particles")
DefineModItemActionFX("ActionFXRemove", "ActionFX Remove")
DefineModItemActionFX("ActionFXWindMod", "ActionFX Wind Modifier")

------ Particles

DefineClass.ModItemParticleTexture =  {
	__parents = { "ModItem" },
	
	properties ={
		{ category = "Texture", id = "import", name = "Import", editor = "browse", os_path = true, filter = "Image files|*.png;*.tga", default = "",  },
		{ category = "Texture", id = "btn", editor = "buttons", default = false, buttons = {{name = "Import Particle Texture", func = "Import"}}, untranslated = true},
	},
	
	StoreInModItems = false,
}

function ModItemParticleTexture:Import(root, prop_id, ged_socket)
	GedSetUiStatus("mod_import_particle_texture", "Importing...")
	
	local output_dir = ConvertToOSPath(self.mod.content_path)
	
	local w, h = UIL.MeasureImage(self.import)
	if w ~= h then
		assert(false, "Image is not square")
		ged_socket:ShowMessage("Failed importing texture", "The import failed because the image width and height are wrong. Image must be a square and pixel width and height must be power of two (e.g. 1024, 2048, 4096, etc.).")
		GedSetUiStatus("mod_import_particle_texture")
		return
	end
	
	if w <= 0 or band(w, w - 1) ~= 0 then --check if there's only one bit set in the entire number (equivalent to it being a power of 2)
		assert(false, "Image sizes are not power of 2")
		ged_socket:ShowMessage("Failed importing texture", "The import failed because the image width and height are wrong. Image must be a square and pixel width and height must be power of two (e.g. 1024, 2048, 4096, etc.).")
		GedSetUiStatus("mod_import_particle_texture")
		return
	end
	
	-- use the same file name, just add the .dds extension
	local dir, name, ext = SplitPath(self.import)
	local texture_name = name .. ".dds"
	local texture_dir = output_dir .. GetModAssetDestFolder("Particle Texture")
	local texture_output = texture_dir .. "/" .. texture_name
	local fallback_dir = texture_dir .. "Fallbacks/"
	local fallback_output = fallback_dir .. texture_name
		
	local err = AsyncCreatePath(texture_dir)
	if err then
		assert(false, "Failed to create mod textures dir")
		ged_socket:ShowMessage("Failed importing texture", string.format("Failed creating %s directory: %s.", "Textures", err))
		GedSetUiStatus("mod_import_particle_texture")
		return
	end
	
	err = AsyncCreatePath(fallback_dir)
	if err then
		assert(false, "Failed to create mod fallback dir")
		ged_socket:ShowMessage("Failed importing texture", string.format("Failed creating %s directory: %s.", "Fallbacks", err))
		GedSetUiStatus("mod_import_particle_texture")
		return
	end
	
	-- Create the compressed textures that we will use in the game from the uncompressed one provided by the mod	
	local cmdline = string.format("\"%s\" -dds10 -24 bc1 -32 bc3 -srgb \"%s\" \"%s\"", ConvertToOSPath(g_HgnvCompressPath), self.import, texture_output)
	local err = AsyncExec(cmdline, "", true)
	if err then
		assert(false, "Failed to create compressed texture image")
		ged_socket:ShowMessage("Failed importing texture", string.format("Failed creating compressed image: %s.", err))
		GedSetUiStatus("mod_import_particle_texture")
		return
	end
	
	-- Create the fallback for the compressed texture
	cmdline = string.format("\"%s\" \"%s\" \"%s\" --truncate %d", ConvertToOSPath(g_HgimgcvtPath), texture_output, fallback_output, const.FallbackSize)
	err = AsyncExec(cmdline, "", true)
	if err then
		assert(false, "Failed to create texture fallback")
		ged_socket:ShowMessage("Failed importing texture", string.format("Failed creating fallback image: %s.", err))
		GedSetUiStatus("mod_import_particle_texture")
		return
	end
	
	self:OnModLoad()
	
	GedSetUiStatus("mod_import_particle_texture")
	ged_socket:ShowMessage("Success", "Texture imported successfully!")
end

DefineModItemPreset("ParticleSystemPreset", {
	properties = {
		{ id = "ui", name = "UI Particle System" , editor = "bool", default = false, no_edit = true,  },
		{ id = "saving", editor = "bool", default = false, dont_save = true, no_edit = true, },
	},
	EditorName = "Particle system",
	EditorSubmenu = "Other",
	Documentation = "Creates a new particle system and defines its parameters.",
	TestDescription = "Places the particle system on the screen center.",
	UpdateBinStream = empty_func,
	
	TextureFilter = "Texture (*.dds)|*.dds",
	NormalmapFilter = "Texture (*.dds)|*.dds",
	ModAssetType = "Particle Texture",
})

function ModItemParticleSystemPreset:GetTextureBasePath()
	return ""
end

function ModItemParticleSystemPreset:GetTextureTargetPath()
	return ""
end

function ModItemParticleSystemPreset:GetTextureTargetGamePath()
	return ""
end

function ModItemParticleSystemPreset:IsDirty()
	return ModItemPreset.IsDirty(self)
end

function ModItemParticleSystemPreset:PostSave(...)
	ModItem.PostSave(self, ...)
	ParticlesReload(self:GetId())
end

function ModItemParticleSystemPreset:PostLoad()
	ParticlesReload(self:GetId())
end

function ModItemParticleSystemPreset:GetTextureFolder()
	if self.mod then
		return self.mod.content_path .. "Textures/Particles"
	end
end

function ModItemParticleSystemPreset:Getname()
	return ModItemPreset.Getname(self)
end

function ModItemParticleSystemPreset:EditorItemsMenu()
	-- remove particle params from subitems
	local items = Preset.EditorItemsMenu(self)
	local idx = table.find(items, 1, "ParticleParam")
	if idx then
		table.remove(items, idx)
	end
	return items
end

if FirstLoad then
	TestParticleSystem = false
end

function ModItemParticleSystemPreset:TestModItem()
	if IsValid(TestParticleSystem) then
		DoneObject(TestParticleSystem)
	end
	TestParticleSystem = PlaceParticles(CurrentMap, self.id)
	TestParticleSystem:SetPos(GetTerrainGamepadCursor()) -- place at screen center
end

----

local ParentTableCache = ParentTableCache
function GetModFromObj(obj)
	while obj do
		local getter = obj.GetMod
		if getter then
			return getter(obj)
		end
		obj = ParentTableCache[obj]
	end
end

function GetModFromSaveIn(save_in)
	local mod_id = save_in and string.match(save_in, "^Mod/([^/]+)")
	if not mod_id then
		return false, "not_mod"
	end
	local mod = Mods[mod_id]
	if not mod then
		return false, "not_found"
	end
	return mod
end

----- ModItemChangeProp

local forbidden_classes = {
	Achievement = true,
	PlayStationActivity = true,
	RichPresence = true,
	TrophyGroup = true,
}

local function GlobalPresetClasses(self)
	local items = {}
	local classes = g_Classes
	for name in pairs(Presets) do
		if not forbidden_classes[name] then
			items[#items + 1] = name
		end
	end
	table.sort(items)
	table.insert(items, 1, "")
	return items
end

local function IgnoreGroupName(self)
	local def = g_Classes[self.TargetClass]
	return not def or def.GlobalMap
end

local forbidden_props = {
	Id = true,
	Group = true,
	Comment = true,
	TODO = true,
	SaveIn = true,
}

local function PresetPropsCombo(self)
	local preset = self:ResolveTargetPreset()
	local items = {}
	if preset then
		local props = preset:GetProperties()
		for _, prop in ipairs(props) do
			if not forbidden_props[prop.id] and
			   not prop_eval(prop.dont_save, preset, prop) and
			   not prop_eval(prop.no_edit  , preset, prop) and
			   not prop_eval(prop.read_only, preset, prop)
			then
				items[#items + 1] = { value = prop.id, text = prop.id } 
			end
		end
		table.sortby_field(items, "text")
		if (preset.ContainerClass or "") ~= "" then
			table.insert(items, 1, { value = "__children", text = preset.ContainerClass .. " items" } )
		end
		table.insert(items, 1, { value = "", text = "" })
	end
	return items
end

if FirstLoad then
	ModItemChangeProp_OrigValues = {}
end

local function TargetFuncDefault(self, value, default)
	return value
end

local CanAppendToTableListProps = {
	dropdownlist = true,
	string_list = true,
	preset_id_list = true,
	number_list = true,
	point_list = true,
	T_list = true,
	nested_list = true,
	property_array = true,
}

local function CanAppendToTable(self)
	local prop = self:ResolveTargetProp()
	return CanAppendToTableListProps[prop.editor]
end
local function EditTypeItems(self)
	local options = {"Replace", "Code"}
	if CanAppendToTable(self) then
		table.insert(options, "Append To Table")
	end
	return options
end
local EditTypeHelp = [[<style GedHighlight>Replace:</style> completely overwrites property.
<style GedHighlight>Append To Table:</style> adds new entries while keeping existing ones.
<style GedHighlight>Code:</style> modifies the value by using code. Requires Lua knowledge.]]
local TargetFuncHelp = "Property change code. The expression parameters are the mod item, the current property value and the original property value. The current property value may differ from the original one in the presence of other mods, tweaking the same property."

DefineClass.ModItemChangeProp = {
	__parents = { "ModItem" },
	properties = {
		{ category = "Change Property", id = "TargetClass",   name = "Class",          default = "",        editor = "choice", items = GlobalPresetClasses, reapply = true },
		{ category = "Change Property", id = "TargetGroup",   name = "Group",          default = "",        editor = "choice", items = function(self) return PresetGroupsCombo(self.TargetClass, "") end, no_edit = IgnoreGroupName, reapply = true },
		{ category = "Change Property", id = "TargetId",      name = "Preset",         default = "",        editor = "choice", items = function(self, prop_meta) return PresetsCombo(self.TargetClass, self.TargetGroup, "") end, no_edit = function(self) return not self:ResolveTargetMap() end, reapply = true },
		{ category = "Change Property", id = "TargetProp",    name = "Property",       default = "",        editor = "choice", items = PresetPropsCombo, no_edit = function(self) return not self:ResolveTargetPreset() end, reapply = true },
		{ category = "Change Property", id = "OriginalValue", name = "Original Value", default = false,     editor = "bool", no_edit = function(self) return not self:ResolveTargetProp() end, dont_save = true, read_only = true, untranslated = true },
		{ category = "Change Property", id = "EditType",      name = "Edit Type",      default = "Replace", editor = "dropdownlist", items = EditTypeItems, no_edit = function(self) return not self:ResolveTargetProp() end, reapply = true, help = EditTypeHelp,},
		{ category = "Change Property", id = "TargetValue",   name = "Value",          default = false,     editor = "bool", no_edit = function(self) return not self:ResolveTargetProp() or self.EditType == "Code" end, dont_save = function(self) return self.EditType == "Code" end, untranslated = true },
		{ category = "Change Property", id = "TargetFunc",    name = "Change",         default = TargetFuncDefault, editor = "func", params = "self, value, default", no_edit = function(self) return not self:ResolveTargetProp() or self.EditType ~= "Code" end, help = TargetFuncHelp },
	
		{ category = "Mod", id = "NameColor", name = "Name Color", editor = "color", default = false, alpha = false, },
		{ category = "Mod", id = "PropColor", name = "Prop Color", editor = "color", default = false, alpha = false, },
		{ category = "Mod", id = "ValueColor", name = "Value Color", editor = "color", default = false, alpha = false, },
		{ category = "Mod", id = "IgnorePropWarnings", name = "Ignore Warnings", editor = "bool", default = false },
		{ category = "Mod", id = "PreviewValue", name = "Preview Value", editor = "bool", default = true, no_edit = function(self) return not IsSimpleType(self:GetTargetValue()) end },
	},
	
	Documentation = "Changes a specific preset property value. Clicking the test button will apply the change.\n\nIf more than one mod changes the same preset property, the one that has loaded last will decide the final value. Defining the dependency list for a mod will ensure the load order of given mods and allow for some control over this problem.",
	EditorName = "Change property",
	EditorSubmenu = "Gameplay",
	is_data = true,
	TestDescription = "Applies the change to the selected preset.",
	__properties_cache = false,
}

function AddColorTag(color, str)
	if not color then return str end
	local r, g, b = GetRGB(color or 0)
	return string.format("<color %d %d %d>%s</color>", r, g, b, str)
end

function ModItemChangeProp:GetModItemDescription()
	if self.name ~= "" or self.TargetId == "" or self.TargetProp == "" then
		return self.ModItemDescription
	end
	local dscr = AddColorTag(self.NameColor, "<TargetId>")
	if self.TargetProp ~= "__children" then
		dscr = dscr ..  "." .. AddColorTag(self.PropColor, "<TargetProp>")
		local value = self:GetTargetValue()
		if IsSimpleType(value) and self.PreviewValue then
			if type(value) == "number" then
				local prop_meta = self:GetPropertyMetadata("TargetValue")
				if prop_meta.scale then
					value = FormatNumberProp(value, prop_meta.scale)
				end
			else
				value = SimpleValueToStr(value)
			end
			dscr = dscr .. " = " .. AddColorTag(self.ValueColor, value)
		end
	else
		local preset = self:ResolveTargetPreset()
		if (preset and preset.ContainerClass or "") ~= "" then
			dscr = dscr ..  " " .. preset.ContainerClass .. " items"
		end
	end
	return Untranslated(dscr)
end

function ModItemChangeProp:ResolveTargetMap()
	local classdef = g_Classes[self.TargetClass]
	if not classdef then
		return
	end
	local name = classdef.GlobalMap
	if name then
		return _G[name]
	end
	local class = classdef.PresetClass or self.TargetClass
	return table.get(Presets, class, self.TargetGroup)
end

function ModItemChangeProp:ResolveTargetPreset()
	local map = self:ResolveTargetMap()
	return map and map[self.TargetId]
end

function ModItemChangeProp:ResolveTargetProp()
	local preset = self:ResolveTargetPreset()
	if not preset then return end
	local prop_id = self.TargetProp
	if prop_id ~= "__children" then
		local props = preset and preset:GetProperties()
		return props and table.find_value(props, "id", prop_id)
	elseif preset.ContainerClass then
		return {
			id = "__children",
			editor = "nested_list",
			base_class = preset.ContainerClass,
			default = false,
		}
	end
end

function ModItemChangeProp:SetTargetValueData(data)
	return table.set(ModItemChangeProp_OrigValues, self.TargetClass, self.TargetGroup, self.TargetId, self.TargetProp, data)
end

function ModItemChangeProp:GetTargetValueData()
	return table.get(ModItemChangeProp_OrigValues, self.TargetClass, self.TargetGroup, self.TargetId, self.TargetProp)
end

function ModItemChangeProp:SetTargetValue(value)
	self.target_value = value
	if type(value) == "table" then
		PopulateParentTableCache(self)
	end
end

function ModItemChangeProp:GetPropValue()
	local preset = self:ResolveTargetPreset()
	if not preset then return end
	local prop_id = self.TargetProp
	if prop_id ~= "__children" then
		return preset:GetProperty(prop_id)
	else
		return table.icopy(preset)
	end
end

function ModItemChangeProp:GetTargetValue()
	local value = self.target_value
	if value == nil then
		if self.EditType == "Append To Table" then
			return false
		end
		local preset = self:ResolveTargetPreset()
		local prop = preset and self:ResolveTargetProp(preset)
		if prop then
			value = self:GetPropValue(preset, prop)
			local clone = preset:ClonePropertyValue(value, prop)
			if not rawequal(clone, value) then
				self:SetTargetValue(clone)
				value = clone
			end
		end
	end
	return value
end

function ModItemChangeProp:GetOriginalValue()
	local data = self:GetTargetValueData()
	local orig_value = data and data.OrigValue
	if orig_value ~= nil then
		return orig_value
	end
	return self:GetPropValue()
end

function ModItemChangeProp:OverwriteProp(prop_id, props, prop)
	local preset = self:ResolveTargetPreset()
	local my_prop = table.find_value(props, "id", prop_id)
	if not my_prop or not preset then return end -- shield just in case
	local keep = {
		id = my_prop.id,
		name = my_prop.name,
		category = my_prop.category,
		no_edit = my_prop.no_edit,
		dont_save = my_prop.dont_save,
		read_only = my_prop.read_only,
		os_path = my_prop.os_path,
	}
	table.clear(my_prop)
	table.overwrite(my_prop, keep)
	for name, value in pairs(prop) do
		if not keep[name] then
			if type(value) ~= "function" then
				my_prop[name] = value
			elseif name == "preset_filter" then
				my_prop[name] = function(preset_i, self, ...)
					return value(preset_i, preset, ...)
				end
			else
				my_prop[name] = function(self, ...)
					return value(preset, ...)
				end
			end
		end
	end
end

function ModItemChangeProp:GetProperties()
	local prop = self:ResolveTargetProp()
	if not prop then
		return ModItem.GetProperties(self)
	end
	local props = self.__properties_cache
	if not props then
		props = table.icopy(ModItem.GetProperties(self))
		self.__properties_cache = props
	end
	if prop.category == const.ComponentsPropCategory then
		-- disallow changing CompositeDef components via ModItemChangeProp
		local help_prop = table.find_value(props, "id", "TargetValue")
		table.clear(help_prop)
		table.overwrite(help_prop, {
			category = "Mod", id = "TargetValue", editor = "help",
			help = "<center><style GedHighlight>Object components can't be modified with this mod item.\nPlease replace the entire preset instead."
		})
		table.find_value(props, "id", "EditType").no_edit = true
	else
		self:OverwriteProp("TargetValue", props, prop)
		self:OverwriteProp("OriginalValue", props, prop)
	end
	return props
end

function ModItemChangeProp:IsDefaultPropertyValue(prop_id, ...)
	if prop_id == "TargetValue" then
		return
	end
	return ModItem.IsDefaultPropertyValue(self, prop_id, ...)
end

function ModItemChangeProp:ApplyChange(apply)
	local preset = self:ResolveTargetPreset()
	if not preset then return end
	local data = self:GetTargetValueData()
	local new_value
	if apply then
		if not data then
			data = {
				AppliedChanges = {},
				ChangeStack = {},
				OrigValue = false,
			}
			self:SetTargetValueData(data)
		elseif data.AppliedChanges[self] then
			return
		end
		local current_value = self:GetPropValue()
		if #data.ChangeStack == 0 then
			local prop = self:ResolveTargetProp(preset)
			assert(prop, "Missing target property!")
			if not prop then
				return
			end
			data.OrigValue = current_value
		end
		local target_value = self:GetTargetValue()
		if self.EditType == "Code" then
			local orig_value = data and data.OrigValue
			if orig_value == nil then
				orig_value = current_value
			end
			current_value = preset:ClonePropertyValue(current_value, prop)
			local ok, res = procall(self.TargetFunc, self, current_value, orig_value)
			if ok then
				new_value = res
			else
				ModLog("'%s' code property error: %s", self.mod.title, res)
			end
		elseif self.EditType == "Append To Table" then
			local seen = {}
			new_value = {}
			for _, list in ipairs{current_value, target_value} do
				for _, v in ipairs(list) do
					if not seen[v] then
						seen[v] = true
						new_value[#new_value + 1] = v
					end
				end
			end
		else -- Replace
			new_value = target_value
		end
		if not data.AppliedChanges[self] then
			table.insert(data.ChangeStack, self)
			if preset.mod then
				preset.changed_props = table.create_add(preset.changed_props, self.mod.id)
			end
		end
		data.AppliedChanges[self] = new_value
	elseif data and data.AppliedChanges[self] then
		data.AppliedChanges[self] = nil
		table.remove_entry(data.ChangeStack, self)
		if preset.mod then
			table.remove_entry(preset.changed_props, self.mod.id)
		end
		local obj = data.ChangeStack[#data.ChangeStack]
		if not obj then
			new_value = data.OrigValue
		else
			new_value = data.AppliedChanges[obj]
		end
	end
	if new_value ~= nil then
		self:AssignValue(preset, new_value)
	end
end

function ModItemChangeProp:AssignValue(preset, value)
	local prop_id = self.TargetProp
	if prop_id ~= "__children" then
		preset:SetProperty(prop_id, value)
		local target_class = g_Classes[self.TargetId]
		if target_class and target_class.__generated_by_class == preset.class then
			rawset(target_class, self.TargetProp, value)
		end
	else
		assert(preset ~= value)
		table.iclear(preset)
		table.iappend(preset, value)
	end
	preset:PostLoad()
	ModPrint('once', "'%s' property %s.%s = %s", self.mod.title, self.TargetId, self.TargetProp, SimpleValueToStr(value))
end

function ModItemChangeProp:OnEditorSetProperty(prop_id, old_value, ged)
	if self:GetPropertyMetadata(prop_id).reapply then
		self:ApplyChange(false)
		self.target_value = nil
	end
	if self.EditType == "Append To Table" and not CanAppendToTable(self) then
		self.EditType = nil
	end
	self.__properties_cache = nil
end

if FirstLoad then
	ChangePropDelayed = {}
end

function ModItemChangeProp:OnModLoad()
	local err = self:GetChangePropError()
	if err then
		ModLog("'%s' property change collision: %s", self.mod.title, err)
	end
	ChangePropDelayed[#ChangePropDelayed + 1] = self -- apply the changes after all mod items are loaded in case the targets are found in other mods
end

function OnMsg.ModItemsLoaded()
	local items = ChangePropDelayed
	if not next(items) then return end
	ChangePropDelayed = {}
	for _, item in ipairs(items) do
		item:ApplyChange(true)
	end
end

function ModItemChangeProp:OnModUnload()
	self:ApplyChange(false)
end

function ModItemChangeProp:TestModItem()
	self:ApplyChange(false)
	self:ApplyChange(true)
end

function ModItemChangeProp:Done()
	self:ApplyChange(false)
end

local function DoModItemChangePropTargetSameProp(mod1, mod2)
	assert(mod1 and mod2)
	return mod1.TargetId == mod2.TargetId
		and mod1.TargetProp == mod2.TargetProp
		and mod1:ResolveTargetMap() == mod2:ResolveTargetMap()
end

function ModItemChangeProp:GetChangePropError()
	if self.IgnorePropWarnings then
		return
	end
	local target_preset = self:ResolveTargetPreset()
	if target_preset and IsKindOf(target_preset, "ModItem") then
		return string.format("Changing the property '%s' of mod item '%s' is suggested to be done inside the dedicated preset mod item that already exists in this mod.", self.TargetProp, target_preset.id)
	end
	if not target_preset then
		if self.TargetClass ~= "" and self.TargetId ~= "" then
			return "The target preset to modify does not exist."
		end
		return
	end
	
	local ret = self.mod:ForEachModItem("ModItemChangeProp", function(mod_item)
		if mod_item ~= self and DoModItemChangePropTargetSameProp(self, mod_item) then
			return string.format("The property '%s' is already modified in mod item '%s'", self.TargetProp, mod_item.name and mod_item.name ~= "" and mod_item.name or (mod_item.TargetId .. "." .. mod_item.TargetProp))
		end
	end)
	if ret then return ret end
	
	for _, mod in ipairs(ModsLoaded) do
		if mod:ItemsLoaded() then
			local ret = mod:ForEachModItem("ModItemChangeProp", function(mod_item)
				if mod.id ~= self.mod.id then
					if DoModItemChangePropTargetSameProp(self, mod_item) then
						return string.format("The property '%s' is modified in mod '%s' (%s)", self.TargetProp, mod.title, mod.id)
					end
				end
			end)
			if ret then return ret end
		end
	end
end

function ModItemChangeProp:GetWarning()
	return self:GetChangePropError()
end

function ModItemChangeProp:GetAffectedResources()
	if self.TargetClass ~= "" and self.TargetId ~= "" and self.TargetProp ~= "" then
		local display_name
		local mod_item_class = g_Classes["ModItem" .. self.TargetClass]
		if g_Classes[self.TargetClass] and mod_item_class then
			display_name = mod_item_class.EditorName
		end
	
		local affected_resources = {}
		table.insert(affected_resources, ModResourcePreset:new({
			mod = self.mod,
			Class = self.TargetClass,
			Group = self.TargetGroup,
			Id = self.TargetId,
			Prop = self.TargetProp,
			ClassDisplayName = display_name,
		}))
		return affected_resources
	end

	return empty_table
end

function OnMsg.ClassesPostprocess() -- reapply changed properties to generated classes
	for _, mod in ipairs(ModsLoaded) do
		if mod:ItemsLoaded() then
			mod:ForEachModItem("ModItemChangeProp", function(mod_item)
				if mod_item.TargetProp ~= "__children" then
					local preset = mod_item:ResolveTargetPreset()
					local class = g_Classes[mod_item.TargetId]
					if class and preset and class.__generated_by_class == preset.class then
						rawset(class, mod_item.TargetProp, preset[mod_item.TargetProp])
					end
					if preset then
						preset:PostLoad()
					end
				end
			end)
		end
	end
end

------- ModItemConvertAsset

local function UpdateImportedFileStatus(importedFiles, totalFiles)
	GedSetUiStatus("importAssets", string.format("Importing(%s / %s)... ", importedFiles, totalFiles))
end

local function UIImageImport(srcFolder, destFolder, assetTypeInfo, ged_socket, importedFiles)
	--Find files from dest
	local err, assetsForImport = AsyncListFiles(srcFolder)
	local partialSuccess
	
	if err then
		return { string.format("Failed reading files in source folder: %s", srcFolder) }
	end
	
	--Create folders
	err = AsyncCreatePath(destFolder)
	if err then
		return { string.format("Failed creating '%s' directory: %s.", assetTypeInfo.folder, err) }
	end
	
	--Import and Convert found files and do not stop process for specific errors per files
	err = {}
	local totalNumber = assetsForImport and #assetsForImport
	for idx, fileName in ipairs(assetsForImport) do
		UpdateImportedFileStatus(idx, totalNumber)
		local dir, name, ext = SplitPath(fileName)
		
		if next(assetTypeInfo.ext) and not table.find(assetTypeInfo.ext, ext) then
			table.insert(err, string.format("Failed importing file '%s' : file type '%s' not supported", name, ext))
			goto continue
		end
		
		-- use the same file name, just add the .dds extension
		local imageName = name .. ".dds"
		local textureOutput = destFolder .. "/" .. imageName
		
		-- Create the compressed image that we will use in the game from the uncompressed one provided by the mod
		local cmdline = string.format("\"%s\" \"%s\" \"%s\" --mips 0 --compression BC7 --profile slow", ConvertToOSPath(g_HgimgcvtPath), fileName, textureOutput)
		local comprErr = AsyncExec(cmdline, "", true)
		if comprErr then
			table.insert(err, string.format("Failed creating compressed image for '%s': %s.", fileName, comprErr))
			goto continue
		else
			partialSuccess = true
		end
		
		::continue::
	end
	
	return err, partialSuccess
end

local function SoundImport(srcFolder, destFolder, assetTypeInfo, ged_socket, importedFiles)
	--Find files from dest
	local err, assetsForImport = AsyncListFiles(srcFolder)
	local partialSuccess
	
	if err then
		return { string.format("Failed reading files in source folder: %s", srcFolder) }
	end
	
	--Create folders
	err = AsyncCreatePath(destFolder)
	if err then
		return { string.format("Failed creating '%s' directory: %s.", assetTypeInfo.folder, err) }
	end
	
	--Import and Convert found files and do not stop process for specific errors per files
	err = {}
	local totalNumber = assetsForImport and #assetsForImport
	for idx, fileName in ipairs(assetsForImport) do
		UpdateImportedFileStatus(idx, totalNumber)
		local dir, name, ext = SplitPath(fileName)
		
		if next(assetTypeInfo.ext) and not table.find(assetTypeInfo.ext, ext) then
			table.insert(err, string.format("Failed importing file '%s' : file type '%s' not supported", name, ext))
			goto continue
		end
		
		-- use the same file name, just add the .opus extension
		local soundName = name .. ".opus"
		local soundOutput = destFolder .. "/" .. soundName
		
		-- Create the compressed sound that we will use in the game from the uncompressed one provided by the mod
		local cmdline = string.format("\"%s\" --serial 0 \"%s\" \"%s\"", ConvertToOSPath(g_OpusCvtPath), fileName, soundOutput)
		local comprErr = AsyncExec(cmdline, "", true)
		if comprErr then
			table.insert(err, string.format("Failed creating compressed sound for '%s': %s.", fileName, comprErr))
			goto continue
		else
			partialSuccess = true
		end
		
		::continue::
	end
	
	return err, partialSuccess
end

local function TexturesImport(srcFolder, destFolder, assetTypeInfo, ged_socket, importedFiles)
	--Find files from dest
	local err, assetsForImport = AsyncListFiles(srcFolder)
	local partialSuccess
	
	if err then
		return { string.format("Failed reading files in source folder: %s", srcFolder) }
	end
	
	--Create folders
	local fallbackDir = string.gsub(destFolder, "/Textures/", "/Fallbacks/Textures/")
	err = AsyncCreatePath(destFolder)
	if err then
		return { string.format("Failed creating '%s' directory: %s.", assetTypeInfo.folder, err) }
	end
	
	err = AsyncCreatePath(fallbackDir)
	if err then
		return string.format("Failed creating 'Fallbacks' directory: %s.", err)
	end
	
	--Import and Convert found files and do not stop process for specific errors per files
	err = {}
	local totalNumber = assetsForImport and #assetsForImport
	for idx, fileName in ipairs(assetsForImport) do
		UpdateImportedFileStatus(idx, totalNumber)
		local dir, name, ext = SplitPath(fileName)
		
		if next(assetTypeInfo.ext) and not table.find(assetTypeInfo.ext, ext) then
			table.insert(err, string.format("Failed importing file '%s' : file type '%s' not supported", name, ext))
			goto continue
		end
		
		local w, h = UIL.MeasureImage(fileName)
		local errMsg = string.format("The import of '%s' failed because the image width and height are wrong. Image must be a square and pixel width and height must be power of two (e.g. 1024, 2048, 4096, etc.).", fileName)
		if w ~= h then
			table.insert(err, errMsg)
			goto continue
		end
		
		if w <= 0 or band(w, w - 1) ~= 0 then --check if there's only one bit set in the entire number (equivalent to it being a power of 2)
			table.insert(err, errMsg)
			goto continue
		end
		
		-- use the same file name, just add the .dds extension
		local textureName = name .. ".dds"
		local textureOutput = destFolder .. "/" .. textureName
		local fallbackOutput = fallbackDir .. textureName
		
		-- Create the compressed textures that we will use in the game from the uncompressed one provided by the mod	
		local cmdline = string.format("\"%s\" -dds10 -24 bc1 -32 bc3 -srgb \"%s\" \"%s\"", ConvertToOSPath(g_HgnvCompressPath), fileName, textureOutput)
		local comprErr = AsyncExec(cmdline, "", true)
		if comprErr then
			table.insert(err, string.format("Failed creating compressed image for '%s': %s.", fileName, comprErr))
			goto continue
		end
		
		-- Create the fallback for the compressed texture
		cmdline = string.format("\"%s\" \"%s\" \"%s\" --truncate %d", ConvertToOSPath(g_HgimgcvtPath), textureOutput, fallbackOutput, const.FallbackSize)
		local fallbackErr = AsyncExec(cmdline, "", true)
		if fallbackErr then
			table.insert(err, string.format("Failed creating fallback image for '%s': %s.", fileName, fallbackErr))
			goto continue
		else
			partialSuccess = true
		end
		
		::continue::
	end
	
	return err
end

if FirstLoad then
	ModAssetTypeInfo = {
		["UI image"] = {folder = "Images", ext = {".png", ".jpg", ".tga"}, importFunc = UIImageImport},
		["Particle Texture"] = {folder = "Textures/Particles", ext = {".png", ".jpg", ".tga"}, importFunc = TexturesImport},
		["Sound"] = {folder = "Sounds", ext = {".wav"}, importFunc = SoundImport},
		["Font"] = {folder = "Fonts"},--used only for the folder prop that is accessed by the gedpropeditor browse
	}
end

function GetModAssetDestFolder(assetType)
	return ModAssetTypeInfo[assetType].folder
end

DefineClass.ModItemConvertAsset =  {
	__parents = { "ModItem" },
	
	EditorName = "Convert & import assets",
	EditorSubmenu = "Assets",
	Documentation = "Imports your <style GedHighlight>UI images, particle textures, and sound assets</style> into the mod folder. This copies them inside the mod folder and converts them to the specific format that the engine uses.\n\nNOTE: You need only one of these per asset type. Importing <style GedHighlight>always deletes the destination folder</style> before executing on all files in the Source Folder.",
	
	properties = {
		{ id = "assetType", name = "Asset Type", editor = "dropdownlist", default = "UI image", help = "Depending on this choice the import will convert the source files to the correct format for the game engine.",
			items = { "UI image", "Particle Texture", "Sound"}, arbitrary_value = false, 
		},
		{ id = "allowedExt", name = "Allowed Extensions", read_only = true, editor = "text", default = ""},
		{ id = "srcFolder", name = "Source Folder", editor = "browse", os_path = true, filter = "folder", default = "", help = "The folder from which ALL assets of the selected type will be imported.\n<style GedHighlight>Note:</style> Do not give a path inside the mod itself as the import will already copy the files in the mod." },
		{ id = "destFolder", name = "Destination Folder", editor = "browse", filter = "folder", default = "", help = "The folder inside the mod in which the imported assets will be placed." },
		{ id = "btn", editor = "buttons", default = false, buttons = {{name = "Convert & Import Files From Source Folder", func = "Import"}}, untranslated = true},
	},
	
	StoreInModItems = false,
	ModItemDescription = Untranslated("<assetType> - <name>"),
}

function ModItemConvertAsset:Import(root, prop_id, ged_socket)
	CreateRealTimeThread(function()
		if self:GetError() then
			ged_socket:ShowMessage("Fail", "Please resolve the displayed error before importing assets!")
			return
		end
		
		local assetType = self.assetType
		local srcFolderOs = self.srcFolder
		local destFolderOS = ConvertToOSPath(self.destFolder)
		
		if ged_socket:WaitQuestion("Warning", string.format("Before the import, this will <style GedHighlight>DELETE</style> all content in the Destination Folder: <style GedHighlight>%s</style>\n\nAre you sure you want to continue?", destFolderOS), "Yes", "No") ~= "ok" then
			return
		end
		
		GedSetUiStatus("importAssets", "Importing...")
		local importedFiles = 0
		AsyncDeletePath(destFolderOS)
		local err, partialSuccess = ModAssetTypeInfo[assetType].importFunc(srcFolderOs, destFolderOS, ModAssetTypeInfo[assetType], ged_socket, importedFiles)
		
		if not next(err) then
			ged_socket:ShowMessage("Success", "Files imported successfully!")
		else
			local allErrors = table.concat(err, "\n")
			if partialSuccess then
				ged_socket:ShowMessage("Partial Success", string.format("Couldn't import all assets:\n\n%s", allErrors))
			else
				ged_socket:ShowMessage("Fail", string.format("Couldn't import assets:\n\n%s", allErrors))
			end
		end
		
		self:OnModLoad()
		
		GedSetUiStatus("importAssets")
	end)
end

function ModItemConvertAsset:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "assetType" and self.assetType then
		self.destFolder = self.mod.content_path .. ModAssetTypeInfo[self.assetType].folder
		self.allowedExt = table.concat(ModAssetTypeInfo[self.assetType].ext, " | ")
	end
	if not self.assetType then
		self.allowedExt = ""
	end
end

function ModItemConvertAsset:OnEditorNew(mod, ged, is_paste)
	self.name = "ConvertAsset"
	self.destFolder = self.mod.content_path .. ModAssetTypeInfo[self.assetType].folder
	self.allowedExt = table.concat(ModAssetTypeInfo[self.assetType].ext, " | ")
end

function ModItemConvertAsset:GetWarning()
	if self.srcFolder ~= "" then
		local srcFolderFullPath = ConvertToOSPath(self.srcFolder)
		local modFolderFullPath = ConvertToOSPath(self.mod.content_path)
		if string.starts_with(srcFolderFullPath, modFolderFullPath, true) then
			return "Source Folder should not point to a location inside the mod itself."
		end
	end
	
	if not self.mod then return end
	return self.mod:ForEachModItem("ModItemConvertAsset", function(item)
		if item ~= self and self.assetType == item.assetType then
			return "Having more than one Convert Asset mod item for the same asset type is not recommended as both overwrite the destination folder."
		end
	end)
end

function ModItemConvertAsset:GetError()
	if not self.name or self.name == "" then
		return "Set a name for the mod item."
	end
	
	if self.name and self.mod then
		local ret = self.mod:ForEachModItem("ModItemConvertAsset", function(item)
			if item ~= self then
				if item.name == self.name then
					return string.format("The name of the mod item '%s' must be unique!", self.name)
				end
			end
		end)
		if ret then return ret end
	end

	if not self.assetType then
		return "Pick an asset type."
	end
	
	if (self.srcFolder or "") ~= "" and not io.exists(self.srcFolder) then
		return "Source folder does not exist."
	end
end

----- ModResourceMap - Describes a map affected by a mod. 
----- The map can be changed by a map patch, which adds/changes/deletes objects and terrain or it can be replaced entirely.
----- If it's replaced entirely, only the Map property will be set.
DefineClass.ModResourceMap = {
	__parents = { "ModResourceDescriptor" },
	properties = {
		{ id = "Map", name = "Map", editor = "text", default = false, },
		{ id = "Objects", name = "Objects", editor = "prop_table", default = false, },
		{ id = "Grids", name = "Grids", editor = "prop_table", default = false, },
		{ id = "ObjBoxes", name = "Object Boxes", editor = "prop_table", default = false, },
	},
	EditorView = Untranslated("<color 0 143 0>Map:</color><Map>")
}

function ModResourceMap:CheckForConflict(other)
	if self.Map ~= other.Map then return false end

	if self.Objects and other.Objects then
		for _, hash in ipairs(self.Objects) do
			for _, o_hash in ipairs(other.Objects) do
				if hash == o_hash then
					return true, "objects"
				end
			end
		end
	end
	
	if self.Grids and other.Grids then
		for _, grid in ipairs(editor.GetGridNames()) do
			if self.Grids[grid] and other.Grids[grid] then
				local w, h = IntersectSize(self.Grids[grid], other.Grids[grid])
				if w > 0 and h > 0 then -- if only one is > 0 then only the borders are touching
					return true, { grid = grid, intersection_box = IntersectRects(self.Grids[grid], other.Grids[grid]) }
				end
			end
		end
	end
	
	if self.ObjBoxes and other.ObjBoxes then
		for _, bx in ipairs(self.ObjBoxes) do
			for _, o_bx in ipairs(other.ObjBoxes) do
				if bx:Intersect2D(o_bx) > 0 then
					return true, "objects"
				end
			end
		end
	end

	return true, "map_replaced"
end

function ModResourceMap:GetResourceTextDescription(reason)
	if reason == "map_replaced" then
		return string.format("\"%s\" map", self.Map)
	end

	if reason == "objects" then -- objects
		return string.format("Object(s) on the \"%s\" map", self.Map)
	end
	
	if type(reason) == "table" then -- grids
		return string.format("Area(s) of the \"%s\" map", self.Map)
	end
	
	return string.format("Area(s) or object(s) on the \"%s\" map", self.Map)
end


local function NotIsMod(o)
	return not o:GetMod()
end
DefineClass.PresetWithModdingSupport = {
	__parents = { "Preset", "ModItem" },
	properties = {
		{ category = "Mod", id = "_copy_help", editor = "help", no_edit = NotIsMod, help = "Tools to copy from an existing preset. Selecting a value for 'Copy from' will start the copy process." },
		{ category = "Mod", id = "__copy_group", name = "Copy from group", default = "", editor = "combo",
			items = function(obj)
				local candidate_groups = PresetGroupsCombo(obj.PresetClass or obj.class)()
				local groups = {}
				for _, group in ipairs(candidate_groups) do
					local num_presets = #GetFilteredPresetsCombo(obj, group)
					if num_presets ~= 0 and group ~= "Obsolete" then table.insert(groups, group) end
				end
				return groups
			end,
			no_edit = function (obj) return not obj.HasGroups or not obj:GetMod() end, dont_save = true, },
		{ category = "Mod", id = "__copy", name = "Copy from", default = "", editor = "combo", no_edit = NotIsMod,
			items = function(obj) 
				local group = obj.PresetClass ~= obj.ModdedPresetClass and not obj.HasGroups and obj.ModdedPresetClass or obj.__copy_group
				return GetFilteredPresetsCombo(obj, group) 
			end,
			dont_save = true, read_only = function(self) if self.__copy_group == "" and self.HasGroups then return true end end, },
		{ id = "name", default = false, editor = false },
		{ id = "comment", default = false, editor = false },
	},
	EditorView = ModItem.EditorView,
	ModItemDescription = ModItem.ModItemDescription,
	NoInstances = true,
	is_data = true,
	is_source_data = false,
	mod = false,
	TestDescription = "Loads the mod item's data in the game.",
	StoreInModItems = false,
	IsSaveInReadOnly = function(self) return not not self.mod end,
	OnModPresetLoad = empty_func,
}

function PresetWithModdingSupport:Getname()      return self.id end
function PresetWithModdingSupport:Getcomment()   return self.Comment end

function PresetWithModdingSupport:GetCodeFileName(name) -- ModItem hook
	if not self.mod then
		return
	end
	if self.HasCompanionFile or self.GetCompanionFilesList ~= Preset.GetCompanionFilesList then
		local list = self:GetCompanionFilesList(self:GetSavePath())
		if list then
			local path = list[true] or list[""]
			if path then
				local mod, mod_relative_path = IsModPath(path)
				assert(mod)
				return mod_relative_path
			end
		end
	end
end

function PresetWithModdingSupport:GetPresetSaveLocations()
	local locations = GetModSaveLocations(self)
	if locations then
		return locations
	end
	return Preset.GetPresetSaveLocations(self)
end

function PresetWithModdingSupport:GetSaveIn()
	local mod = self:GetMod()
	if mod then
		return "Mod/" .. mod.id
	end
	return Preset.GetSaveIn(self)
end

function PresetWithModdingSupport:SetSaveIn(save_in)
	local mod, err = GetModFromSaveIn(save_in)
	if err == "not_found" then
		-- A Mod/id pattern matched, but mod not found
		assert(false)
		self.mod = nil
		return
	end
	self.mod = mod
	return Preset.SetSaveIn(self, save_in)
end

function PresetWithModdingSupport:SetMod(mod)
	if (mod or false) == self.mod then return end
	ModItem.SetMod(self, mod)
	self.save_in = self:GetSaveIn()
end

function PresetWithModdingSupport:Init()
	local mod = LoadingModDef or GetModFromSaveIn(self.save_in)
	if not mod then
		-- default case
	elseif g_PresetRefreshingFunctionValues then
		self.save_in = "Mod/" .. mod.id
	else
		self:SetMod(mod)
	end
end

function PresetWithModdingSupport:GetSaveFolder(save_in)
	local mod
	if not save_in then
		mod = self:GetMod()
	else
		mod = GetModFromSaveIn(save_in)
	end
	if mod then
		local folder = self.is_source_data and "SourceData" or "Data"
		return mod.content_path .. folder
	end
	return Preset.GetSaveFolder(self, save_in)
end

function PresetWithModdingSupport:OnModLoad()
	self:OnModPresetLoad()
	self:PostLoad()
end

function PresetWithModdingSupport:IsReadOnly()
	if self.mod then
		return ModItem.IsReadOnly(self)
	else
		return Preset.IsReadOnly(self)
	end
end

function PresetWithModdingSupport:OnEditorDelete(_, ged)
	local mod = self.mod
	if not mod then return end
	mod.deleted_presets = table.create_add(mod.deleted_presets, self)
end