if FirstLoad then
	Mods = {}
	ModsList = false -- in list form sorted by title, used for editing in Ged
	ModsLoaded = false -- an array of the loaded mods in the order of loading
	ModsPackFileName = "ModContent.fpk"
	ModContentPath = "Mod/"
	ModMountNextLabelIdx = 0
	--screenshots are copied to another folder and renamed
	--this way we can distinguish them from shots uploaded from outside the mod editor
	ModsScreenshotPrefix = "ModScreenshot_"
	ModMessageLog = {}
	
	--Bumped whenever a major change to mods has been made.
	--One that breaks backward compatibility.
	ModMinLuaRevision = 350453
	
	--Min game version required to load mods created using the current game version.
	--Bumped whenever forward compatibility is broken for older game versions.
	ModRequiredLuaRevision = 350453
	
	--Mod blacklist support
	--These mods will not show in the UI and will not be loaded
	--Two types of blacklisting:
	--deprecate -> mod is present in the base game and no longer needed, saves will work without it, no warnings for missing in saves, warning in ui that is deprecated, can be loaded again
	--ban -> mod is banned from the game, saves with this mod missing are not guaranteed to work, doesn't show in the ui at all
	ModIdBlacklist = {} -- { [id] = "deprecate", [id] = "ban" }
	AutoDisabledModsAlertText = {}

	if Platform.goldmaster and Libs.DevToolsPublic and io.exists("ModTools") then
		function OnMsg.Autorun()
			CreateRealTimeThread(function()
				local out_path = ConvertToOSPath("ModTools/Src/ModTools.code-workspace")
				if io.exists(out_path) then return end
				local template_path = ConvertToOSPath("ModTools/Src/ModTools.code-workspace.template")
				local err, contents = AsyncFileToString(template_path)
				if err then return end
				local mods_path = ConvertToOSPath("AppData/Mods/")
				contents = string.gsub(contents, "Mods", string.gsub(mods_path, "\\", "\\\\"))
				local err = AsyncStringToFile(out_path, contents)
			end)
		end
	end
end

function IsUserCreatedContentAllowed()
	return not string.match(GetAppCmdLine() or "", "-nomods")
end

function AreModSignaturesRequired()
	--return true
	return Platform.playstation
end

function GetAccountModPackKey()
	if not AccountStorage.symmetric_mod_key then
		AccountStorage.symmetric_mod_key = Encode64(Encode64(SecureRandomBytes(16))) -- Double encoded as PDXSDK works with strings only.
		SaveAccountStorage()
	end
	if AccountStorage.symmetric_mod_key then
		local decoded_symmetric = Decode64(AccountStorage.symmetric_mod_key)
		return decoded_symmetric
	end
	return false
end

function CreateModPackSignature(modFilePath, provided_hash)
	local key = GetAccountModPackKey()
	local err, sha256_hash = AsyncHmacFile(modFilePath, key)
	if err then
		print("[Mods] Failed to read file")
		return err, false
	end

	if provided_hash and provided_hash ~= "" then
		assert(provided_hash == sha256_hash)
	else
		provided_hash = sha256_hash
	end

	local err = AsyncStringToFile(modFilePath .. ".sign", Encode64(provided_hash))
	if not err then
		assert(not CheckModPackSignature(modFilePath))
	end
	return err
end

function CheckModPackSignature(modFilePath)
	if not AreModSignaturesRequired() then
		return false, true
	end

	local key = GetAccountModPackKey()
	local err, sha256_hash = AsyncHmacFile(modFilePath, key)
	if err then
		print("[Mods] Failed to read file")
		return err, false
	end

	local err, signcontent = AsyncFileToString(modFilePath .. ".sign")
	if err then
		return err
	end
	if Decode64(signcontent) ~= sha256_hash then
		return "invalid hash", false
	end
	return false, true
end

ModPrint = CreatePrint{
	"mod",
	format = "printf",
	output = DebugPrint,
}

function ModMessage(fmt, ...)
	local msg = fmt or ""
	if select("#", ...) ~= 0 then
		local success
		success, msg = pcall(string.format, msg, ...)
		if not success then return end
	end
	ModMessageLog[#ModMessageLog + 1] = msg
	ObjModifiedDelayed(ModMessageLog)
	return msg
end

function ModLog(fmt, ...)
	local msg = ModMessage(fmt, ...)
	if msg then
		ModPrint(msg)
	end
end

function OnMsg.Autorun()
	ObjModified(ModMessageLog)
end

if not config.Mods then 
	AreModdingToolsActive = empty_func
	DefineClass("ModLinkDef", "PropertyObject")
	return
end

function AreModdingToolsActive()
	return not not (IsModEditorOpened() or IsModManagerOpened() or IsModEditorMap() or (Game and Game.testModGame))
end

----- ModElement

DefineClass.ModElement = {
	PreSave = empty_func,
	PostSave = empty_func,
	NeedsResave = empty_func,
	IsMounted = empty_func,
	IsPacked = empty_func,
	GetModRootPath = empty_func,
	GetModContentPath = empty_func,
}


----- ModLinkDef

function LinkTypesCombo()
	-- pdx allowed link types
	return { "discord", "x", "youtube", "github", "paypal", "patreon", 
		"twitch", "buymeacoffee", "crowdin", "kofi", "gitlab", "gofundme", "paradox" }
end

DefineClass.ModLinkDef = {
	__parents = { "Preset", },
	properties = {
		{ id = "Patterns", 
			editor = "string_list", default = {}, item_default = "", items = false, arbitrary_value = true, help = "A link should match any of these patterns. The pattern capture (in brackets) defines how the link will be displayed. Add a capture to remove the typical 'https://www.' at the start." },
		{ id = "Icon", 
			editor = "ui_image", default = false, },
		{ category = "Preset", id = "display_name", name = "Display Name", 
			editor = "text", default = "" },
		{ id = "LinkType", name = "Link Type", default = false, editor = "choice", items = LinkTypesCombo,
			help = "Only links with set LinkType will be passed to the PDX api and will be visible in the PDX mods portal." },
	},
	GlobalMap = "ModLinkDefs",
	EditorMenubarName = "Mod links",
	EditorMenubar = "Editors.Engine",
	StoreAsTable = true,
}

function ModLinkDef:GetEditorViewPresetPostfix()
	return self.LinkType and " <style GedHighlight>[supported by PDX]</style>" or ""
end

function NormalizeLink(link)
	if not link or link == "" then return "" end
	return link:starts_with("https://") and link or "https://" .. link
end

function GetLinkDef(link)
	link = NormalizeLink(link)
	local link_def, link_short
	ForEachPreset("ModLinkDef", function(def)
		for _, pattern in ipairs(def.Patterns) do
			link_short = link:match(pattern)
			if link_short then
				link_def = def
				return "break"
			end
		end
	end)
	return link_def, link_short
end

function GetLinkShort(link)
	local def, short = GetLinkDef(link)
	return short
end


----- ModDef

DefineClass("ModDefAutoResolve")

DefineClass.ModDef = {
	__parents = { "GedEditedObject", "ModElement", "Container", "InitDone", "ModDefAutoResolve" },
	properties =
	{
		{ category = "Mod",  id = "title",         name = "Title",        editor = "text",   default = "", max_len = 60 },
		-- NB!! the max_len of 8000 is to prevent fail of upload to steam and pdx
		{ category = "Mod",  id = "description",   name = "Description",  editor = "text",   default = "", lines = 5, max_lines = 15, max_len = 8000, },
		{ category = "Mod",  id = "short_description",   name = "Summary (PDX only)",  editor = "text",   default = "", lines = 5, max_lines = 15, max_len = 200, help = "This short description will only be shown in the Paradox Mods portal." },
		{ category = "Mod",  id = "tags",          name = "Tags",         editor = false,    default = "" },
		{ category = "Mod",  id = "image",         name = "Preview image",editor = "ui_image", default = "", filter = "Image files|*.png;*.jpg" },
		{ category = "Mod",  id = "external_links",name = "Links",        editor = "string_list", default = {}, arbitrary_value = true, help = function(obj, prop_meta)
			local sites = {}
			ForEachPreset("ModLinkDef", function(def)
				sites[#sites + 1] = " • " .. (def.display_name ~= "" and def.display_name or def.id)
			end)
			return "Allows including links in the mod description to the following sites:\n\n" .. table.concat(sites, "\n")
		end },
		{ category = "Mod",  id = "last_changes",  name = "Last changes",  editor = "text",   default = "", lines = 3, },
		{ category = "Mod",  id = "ignore_files",  name = "Ignore files",  editor = "string_list", default = { "*.git/*", "*.svn/*", "*/Source/*", "*/SourceData/*" },
			help = "Files in the mod folder that must not be included in the packaged mod."
		},
		{ category = "Mod",  id = "dependencies",  name = "Dependencies",  editor = "nested_list", default = false, base_class = "ModDependency", inclusive = true,
			help = "Allows specifying a list of mods required for this mod to work,\nor mods that must be loaded before it, if present."
		},
		{ category = "Mod",  id = "id",            name = "ID",            editor = "text",   default = "", read_only = true },
		{ category = "Mod",  id = "content_path",  name = "Content path",  editor = "text",   default = false, read_only = true, help = "Folder to access the mod files.", buttons = {{name = "Copy", func = "CopyContentPath"}}, dont_save = true },
		{ category = "Mod",  id = "author",        name = "Author",        editor = "text",   default = "", read_only = true }, -- platform specific author name
		{ category = "Mod",  id = "version_major", name = "Major version", editor = "number", default =  0 },
		{ category = "Mod",  id = "version_minor", name = "Minor version", editor = "number", default =  0 },
		{ category = "Mod",  id = "version",       name = "Revision",      editor = "number", default =  0, read_only = true },
		{ category = "Mod",  id = "lua_revision",      name = "Required game version", editor = "number", default =  0, read_only = true },
		{ category = "Mod",  id = "saved_with_revision", name = "Saved with game version",      editor = "number", default =  0, read_only = true },
		{ category = "Mod",  id = "restart_on_unload", name = "Restart on unload", editor = "choice", default = "auto", items = { false, true, "auto" }, },
		{ category = "Mod",  id = "optional_mod", name = "Optional", editor = "bool", default = false, help = "Optional mod are not required in saved games if missing" },
		
		-- not displayed, used for saving only
		{ category = "Mod",  id = "entities",      editor = "prop_table",  default = false, no_edit = true },
		{ category = "Mod",  id = "code",          editor = "prop_table",  default = false, no_edit = true },
		{ category = "Mod",  id = "loctables",     editor = "prop_table",  default = false, no_edit = true },
		{ category = "Mod",  id = "default_options",   editor = "prop_table",        default = false, no_edit = true },
		{ category = "Mod",  id = "has_data",      editor = "bool",        default = false, no_edit = true },
		{ category = "Mod",  id = "saved",         editor = "number", default = false, no_edit = true },
		{ category = "Mod",  id = "code_hash",     editor = "number", default = false, no_edit = true },
		
		{ category = "Screenshot", id = "screenshot1", name = "Screenshot", editor = "ui_image", default = "", filter = "Image files|*.png;*.jpg" },
		{ category = "Screenshot", id = "screenshot2", name = "Screenshot", editor = "ui_image", default = "", filter = "Image files|*.png;*.jpg" },
		{ category = "Screenshot", id = "screenshot3", name = "Screenshot", editor = "ui_image", default = "", filter = "Image files|*.png;*.jpg" },
		{ category = "Screenshot", id = "screenshot4", name = "Screenshot", editor = "ui_image", default = "", filter = "Image files|*.png;*.jpg" },
		{ category = "Screenshot", id = "screenshot5", name = "Screenshot", editor = "ui_image", default = "", filter = "Image files|*.png;*.jpg" },
		
		{ category = "Conflict Detection",  id = "affected_resources", name = "Affected resources", editor = "nested_list", default = false, base_class = "ModResourceDescriptor", inclusive = true, read_only = true,
			help = "Lists the game content affects by the mod, used to detect potential conflicts as mods are loaded.",
			sort_order = 1000000,
		},
	},
	path = "", -- source folder, this is where the metadata and ModContent.fpk is located
	source = "appdata",
	env = false,
	packed = false,
	mounted = false,
	mount_label = false,
	status = "alive",
	items = false,
	items_file_timestamp = 0,
	options = false,
	dev_message = "",
	ContainerClass = "ModItem",
	force_reload = false,
	mod_opening = false,
	mod_ged_id = false,
	
	outsider_items = false,
	deleted_presets = false,
	consts = false,

	-- Mods Editor
	GedTreeChildren = function (self) return self.items end,
}

if FirstLoad then
	__optional_mod_warning = false
end

function ModDefAutoResolve:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "title" then
		local new_title = "Mod Editor - " .. self[prop_id]
		ged:Send("rfnApp", "SetTitle", new_title)
	elseif prop_id == "optional_mod" and not old_value and self.optional_mod and not __optional_mod_warning then
		__optional_mod_warning = true
		ged:ShowMessage("Warning", "Optional mods that are actually needed in a saved game may break or even crash the game!")
	end
end

function ModDef:CopyContentPath()
	CopyToClipboard(self.content_path)
end

function ModDef:Init()
	self.options = ModOptionsObject:new({ __mod = self })
end

function ModDef:delete()
	if self.status == "deleted" then
		return
	end

	self:UnloadItems()
	self:UnmountContent()
	self.status = "deleted"
end

function ModDef:IsOpenInGed()
	if Platform.cmdline then return end
	return not not GedObjects[ParentTableCache[self]] or not not GedObjects[self]
end

function ModDef:CalculatePersistHash()
	local hash = PropertyObject.CalculatePersistHash(self)
	self:ForEachModItem(function(mod_item)
		mod_item:TrackDirty() -- calculate the current hash, if not already calculated
		hash = xxhash(hash, mod_item:EditorData().current_hash) -- consider the mod changed if any mod item is changed
	end)
	return hash
end

function ModDef:__eq(rhs)
	return
		self.id == rhs.id and
		self.source == rhs.source and
		self.version == rhs.version
end

function ModDef:GetTags()
	assert(false, "override this method in game-specific code")
	return { }
end

function ModDef:GetEditorView()
	if self:ItemsLoaded() then
		return Untranslated("<u(literal(title))> (loaded)\nid <u(id)>, version <VersionString>")
	else
		return Untranslated("<color 128 128 128><u(literal(title))>\nid <u(id)>, version <VersionString></color>")
	end
end

local ModIdCharacters = "ACDEFGHJKLMNPQRSTUVWXYabcdefghijkmnopqrstuvwxyz345679"
function ModDef:GenerateId()
	local id = ""
	for i = 1, 7 do
		local rand = AsyncRand(i > 1 and #ModIdCharacters or #ModIdCharacters - 10)
		id = id .. ModIdCharacters:sub(rand, rand)
	end
	return id
end

function ModDef:GetExternalLinkError()
	local seen = {}
	for i, link in ipairs(self.external_links) do
		if link ~= "" then
			local def = GetLinkDef(link)
			if not def then return "Unrecognized link: " .. link, i end
			if seen[def] then
				return "Duplicate link to: " .. def.id
			end
			seen[def] = true
		end
	end
end

function ModDef:GetError()
	local link_err = self:GetExternalLinkError()
	local tags_count = #self:GetTags()
	local tags_err = tags_count > 10 and "Up to 10 tags are allowed for a mod! (current: " ..  tags_count .. " )"
	return link_err or tags_err
end

function ModDef:GetValidatedExternalLinks()
	local seen, validated = {}, {}
	for _, link in ipairs(self.external_links) do
		local def = GetLinkDef(link)
		if def and not seen[def] then
			validated[#validated + 1] = link
			seen[def] = true
		end
	end
	return validated
end

function ModDef:GenerateMountLabel()
	ModMountNextLabelIdx = ModMountNextLabelIdx + 1
	return "mod_" .. ModMountNextLabelIdx
end

function ModDef:ChangePaths(mod_path)
	self.path = mod_path
end

function ModDef:NeedsResave()
	return self:ForEachModItem(function(item)
		if item:NeedsResave() then
			return true
		end
	end)
end

function ModDef:GetWarning()
	if self:NeedsResave() then
		return "Please resave this mod for optimization reasons."
	end
end

function ModDef:ItemsLoaded()
	return not not self.items
end

function ModDef:GenerateModItemId(mod_item)
	return string.format("autoid_%s_%s", self.id, self:GenerateId())
end

function ModDef:GetMod()
	return self
end

function ModDef:GetDefaultOptions()
	local options_items = { }
	if not self.items then return options_items end
	
	self:ForEachModItem("ModItemOption", function(item)
		if item.name and item.name ~= "" then
			options_items[item.name] = item.DefaultValue
		end
	end)
	return options_items
end

function ModDef:HasOptions()
	return next(self.default_options)
end

function ModDef:GetOptionItems(test)
	local options_items = not test and { }
	if not self.items then return options_items end
	self:ForEachModItem("ModItemOption", function(item)
		if item.name and item.name ~= "" then
			if test then return true end
			table.insert(options_items, item)
		end
	end)
	
	return options_items
end

function ModDef:LoadCode()
	if not LuaLoadedForMods[self.id] then
		rawset(self.env, "FirstLoad", true)
		LuaLoadedForMods[self.id] = true
	end
	
	-- load classes generated from Presets (e.g. composite classes) first
	local errs = {}
	for _, filename in ipairs(self.code) do
		if not filename:starts_with("Code/") and filename ~= "__const.lua" then
			local ok, err = pdofile(self.content_path .. filename, self.env, "t")
			if not ok then
				err = err and err:gsub(self.content_path, ""):gsub("cannot read ", ""):gsub(": ", " - ")
				table.insert(errs, err or string.format("%s: Unknown error", filename))
			end
		end
	end
	
	-- load Code mod items last, to allow them define methods of classes loaded above, etc.
	for _, filename in ipairs(self.code) do
		if filename:starts_with("Code/") then
			local ok, err = pdofile(self.content_path .. filename, self.env, "t")
			if not ok then
				err = err and err:gsub(self.content_path, ""):gsub("cannot read ", ""):gsub(": ", " - ")
				table.insert(errs, err or string.format("%s: Unknown error", filename))
			end
		end
	end
	
	rawset(self.env, "FirstLoad", false)
	return next(errs) and errs
end

function ModDef:StoreItemsFileModifiedTime()
	self.items_file_timestamp = io.getmetadata(self.content_path .. "items.lua", "modification_time")
end

function ModDef:IsItemsFileModified()
	return self.items_file_timestamp ~= io.getmetadata(self.content_path .. "items.lua", "modification_time")
end

if FirstLoad then
	LoadingModDef = false
end

function ModDef:ResolveModItemRefs(handle_to_item)
	local to_remove
	self:ForEachModItem("ModItemRef", function(item, list, idx)
		local handle = item[1]
		local outsider = handle_to_item[handle]
		if not outsider or not outsider.ShowInModItems then
			to_remove = to_remove or {}
			to_remove[item] = list
		else
			list[idx] = outsider
			handle_to_item[handle] = nil
		end
	end)
	for item, list in pairs(to_remove) do
		table.remove_value(list, item)
	end
	for handle, item in sorted_pairs(handle_to_item) do
		if item.ShowInModItems then
			table.insert(self.items, item)
		end
	end
end

function ModDef:ReplaceModItem(replace_with)
	local success = self:ForEachModItem(replace_with.class, function(item, list, idx)
		if item.mod_handle == replace_with.mod_handle then
			list[idx] = replace_with
			return true
		end
	end)
	if success then
		ObjModified(self)
	end
end

local FixRelativePaths
FixRelativePaths = function(item, child_items, content_path)
	for i, prop in ipairs(item.properties) do
		local editor = prop.editor
		if (editor == "browse" or editor == "ui_image") and not prop.os_path then
			local prop_id = prop.id
			local path = item[prop_id]
			if (path or "") ~= "" and not path:starts_with(ModContentPath)
			and not item["Get" .. prop_id] and not item["Set" .. prop_id]  -- avoid complex props
			and not io.exists(path) and io.exists(content_path .. path)
			then
				item[prop_id] = content_path .. path
			end
		end
	end
	for _, child_item in ipairs(child_items) do
		FixRelativePaths(child_item, child_item, content_path)
	end
end

function ModDef:LoadItems()
	if self:ItemsLoaded() then return end
	
	self.outsider_items = nil
	self.items = {}
	
	LoadingModDef = self
	
	local content_path = self.content_path or ""
	assert(content_path ~= "")
	local path = content_path .. "items.lua"
	local ok, items = pdofile(path, self.env)
	if ok then
		self.items = items
	end
	
	-- cache the source file to make sure it matches with the debug info of loaded functions
	-- (and we can get their source code even if items.lua is edited externally)
	local err, source = AsyncFileToString(path, nil, nil, "lines")
	if not err then CacheLuaSourceFile(path, source) end
	
	-- load items stored outside items.lua
	local outsiders = self.consts or {}
	self.outsider_items = outsiders
	
	-- load the source items
	pdofile(content_path .. "Source/items.lua", self.env)
	
	LoadPresetFolder(content_path .. "SourceData/", self.env)
	LoadPresetFolder(content_path .. "Data/", self.env)
	
	self.outsider_items = nil
	self.consts = nil
	LoadingModDef = false
	
	local handle_to_item = {}
	local max_handle = 0
	for _, item in ipairs(outsiders) do
		local handle = item.mod_handle
		if handle then
			max_handle = Max(max_handle, handle)
			local prev = handle_to_item[handle]
			handle_to_item[handle] = item
			if prev then
				assert(false, string.format("Mod handle %d collision %s / %s", handle, prev.class, item.class))
			end
		end
	end
	for _, item in ipairs(outsiders) do
		local handle = item.mod_handle
		if not handle or handle_to_item[handle] ~= item then
			max_handle = max_handle + 1
			handle_to_item[max_handle] = item
		end
	end
	self:ResolveModItemRefs(handle_to_item)
	
	self:StoreItemsFileModifiedTime()
	
	-- Compatibility with old mods:
	FixRelativePaths(self, self.items, self.content_path)

	local has_data
	self:ForEachModItem(function(item)
		assert(item.mod == self)
		sprocall(item.OnModLoad, item, self)
		has_data = has_data or item.is_data
	end)
	self.has_data = has_data
end

function ModDef:ShouldRestartOnUnload()
	if self.restart_on_unload == "auto" then
		return self.has_data
	end
	return self.restart_on_unload
end

function ModDef:LoadOptions()
	if not self:HasOptions() then
		self:UnloadOptions()
		return
	end
	
	if AccountStorage then
		local options_in_storage = AccountStorage.ModOptions and AccountStorage.ModOptions[self.id]
		self:UnloadOptions()
		table.overwrite(self.options, options_in_storage)
		-- initialize option defaults
		-- so mod code can use it without GetProperty
		for id, default_value in pairs(self.default_options) do
			if rawget(self.options, id) == nil then
				rawset(self.options, id, default_value)
			end
		end
		Msg("ApplyModOptions", self.id)
	end
end

function ModDef:UnloadOptions()
	local options_obj = self.options
	options_obj.properties = nil
	options_obj.__defaults = nil
	table.clear(options_obj)
	options_obj.__mod = self
end

function ModDef:UnloadItems()
	if not self:ItemsLoaded() then
		return
	end
	
	self:ForEachModItem(function(item)
		item:OnModUnload(self)
		item:delete()
	end)
	
	self.items = nil
end

function ModDef:ForEachModItem(classname, fn, ...)
	if not self.items then return end
	if type(classname) == "function" then
		return self:ForEachModItem(nil, classname, fn, ...)
	end
	local items = self.items
	local count = #items
	for i = 1,count do
		local item = items[i]
		assert(item)
		if item then
			local ret = item:__ForEachModItem(items, i, classname, fn, ...)
			if ret ~= nil then
				return ret
			end
		end
	end
	assert(count == #items)
end

function ModDef:FindModItem(mod_item)
	return table.find(self.items, mod_item)
end

function ApplyModOptions(host)
	CreateRealTimeThread(function(host)
		local mod = GetDialogModeParam(host)
		local options = mod.options
		if not options then return end
		--@@@msg ApplyModOptions,mod_id- fired when loading the mod options and when the user applies changes to their mod options.
		Msg("ApplyModOptions", mod.id)
		
		AccountStorage.ModOptions = AccountStorage.ModOptions or { }
		local storage_table = AccountStorage.ModOptions[mod.id] or { }
		for _, prop in ipairs(options:GetProperties()) do
			local value = options:GetProperty(prop.id)
			value = type(value) == "table" and table.copy(value) or value
			storage_table[prop.id] = value
		end
		AccountStorage.ModOptions[mod.id] = storage_table
		SaveAccountStorage(100)
		
		SetBackDialogMode(host)
	end, host)
end

function CancelModOptions(host)
	CreateRealTimeThread(function(host)
		local mod = GetDialogModeParam(host)
		local original_obj = ResolvePropObj(host:ResolveId("idOriginalModOptions").context)
		if not mod or not original_obj then return end
		local properties = mod.options:GetProperties()
		for i = 1, #properties do
			local prop = properties[i]
			local original_value = original_obj:GetProperty(prop.id)
			mod.options:SetProperty(prop.id, original_value)
		end
		SetBackDialogMode(host)
	end, host)
end

function ResetModOptions(host)
	CreateRealTimeThread(function(host)
		local mod = GetDialogModeParam(host)
		local options = mod and mod.options
		if not options then return end
		local properties = mod.options:GetProperties()
		for i = 1, #properties do
			local prop = properties[i]
			local default_value = mod.options:GetDefaultPropertyValue(prop.id, prop)
			mod.options:SetProperty(prop.id, default_value)
		end
		ObjModified(mod.options)
	end, host)
end

function HasModsWithOptions()
	local mods_to_load = AccountStorage and AccountStorage.LoadMods
	if not mods_to_load then return end
	for i,id in ipairs(mods_to_load) do
		local mod_def = Mods[id]
		if mod_def and mod_def:HasOptions() then
			return true
		end
	end
end

function ModDef:UpdateEntities()
	local dirty, entities
	self:ForEachModItem("EntitySpec", function(item)
		if item.id ~= "" then
			entities = entities or {}
			table.insert(entities, item.id)
			dirty = dirty or item:IsDirty()
		end
	end)
	self.entities = entities
	return dirty
end

function ModDef:UpdateCode()
	if not self.items then return end
	local dirty
	local code = false
	local code_hash = false
	local code_existing = false
	self:ForEachModItem(function(item)
		local name = item:GetCodeFileName() or ""
		if name ~= "" then
			code = code or {}
				code_existing = code_existing or {}
				if not code_existing[name] then
					code_existing[name] = true
					local err, hash = AsyncFileToString(item:GetCodeFilePath(), nil, nil, "hash")
					code[#code + 1] = name
					code_hash = xxhash(code_hash, name, hash)
					dirty = dirty or err or item:IsDirty()
				end
		end
	end)
	dirty = dirty or code_hash ~= self.code_hash
	self.code = code
	self.code_hash = code_hash
	return dirty
end

function ModDef:UpdateLocTables()
	if self.items then
		local loctables
		self:ForEachModItem("ModItemLocTable", function(item)
			loctables = loctables or {}
			loctables[#loctables + 1] = { filename = item.filename, language = item.language }
		end)
		self.loctables = loctables
	end
end

function ModDef:MountContent()
	if not self.mounted then
		self.mounted = true
		self.mount_label = self.mount_label or self:GenerateMountLabel()
		if self.packed then
			if not CheckModPackSignature(self.path .. ModsPackFileName) then
				MountPack(self.content_path, self.path .. ModsPackFileName,self.mount_label)
			end
		else
			MountFolder(self.content_path, self.path, "label:" .. self.mount_label)
		end
	end

	local binAssetsLabel = self.mount_label .. "BinAssets"

	if self.packed and MountsByLabel(binAssetsLabel) == 0 then
		MountFolder("BinAssets/Materials", self.content_path .. "BinAssets", "seethrough label:" .. binAssetsLabel)
	end
end

function ModDef:UnmountContent()
	if not self.mounted then return end
	local binAssetsLabel = self.mount_label .. "BinAssets"
	if self.packed and MountsByLabel(binAssetsLabel) > 0 then 
		UnmountByLabel(binAssetsLabel)
	end
	UnmountByLabel(self.mount_label)
	self.mounted = false
end

function ModDef:IsMounted()
	return self.mounted
end

function ModDef:IsPacked()
	return self.packed
end

--root path is where the mod exists on the OS
function ModDef:GetModRootPath()
	return ConvertToOSPath(SlashTerminate(self.path))
end

--content path is the path where content can be accessed
function ModDef:GetModContentPath()
	return self.content_path
end

function ModDef:IsTooOld()
	return self.lua_revision < ModMinLuaRevision
end

function ModDef:IsTooNew()
	return self.lua_revision > LuaRevision
end

function ModDef:RefreshAffectedResources()
	if not self.items then return end

	local all_affected_res = {}
	self:ForEachModItem(function(item)
		table.iappend(all_affected_res, item:GetAffectedResources() or empty_table)
	end)

	-- If there are changes to the affected resources, clear the cache
	if not self.affected_resources or not table.iequal(self.affected_resources, all_affected_res) then
		ClearModsAffectedResourcesCache()
	end
	
	self.affected_resources = all_affected_res
end

function ModDef:EditorItemsMenu()
	local items = Preset.EditorItemsMenu(self)
	local mod_items = GedItemsMenu("ModItem", true, function(class, classdef)
		return not classdef.NoModInstances
	end)
	return mod_items
end


----- Saving

function ModDef:CanSaveMod(ged, ask_for_save_question)
	assert(self.items)
	if not self.items then return end
	
	local title = "Mod "..self.title
	if ask_for_save_question and ged:WaitQuestion(title, ask_for_save_question, "Yes", "No") ~= "ok" then
		return
	end
	if self:IsItemsFileModified() and ged:WaitQuestion(title,
	   "The items.lua file was modified externally.\n\nSaving will overwrite the external changes. Continue?", "Yes", "No") ~= "ok" then
		return
	end
	if PreloadFunctionsSourceCodes(self) == "error" and ged:WaitQuestion(title,
	   "Unable to get the code of all Lua functions.\n\nThe code of some functions will be lost. Continue?", "Yes", "No") ~= "ok" then
		return
	end
	return true
end

function ModDef:PreSave()
	ModElement.PreSave(self)
	self:RefreshAffectedResources()
end

function ModDef:SaveDef(serialize_only)
	self.external_links = self:GetValidatedExternalLinks()
	if self.content_path then
		local code_dirty
		if not serialize_only then
			Msg("ModDefUpdate", self)
			self.lua_revision = ModRequiredLuaRevision
			self.saved_with_revision = LuaRevision
			self.version = self.version + 1
			self.saved = os.time()
			self.default_options = self:GetDefaultOptions()
			self:UpdateEntities()
			self:UpdateLocTables()
			code_dirty = self:UpdateCode()
		end
		
		local data = pstr("return ", 32768)
		self:PreSave()
		data:appendv(self, "")
		self:PostSave()
		local err = AsyncStringToFile(self.content_path .. "metadata.lua", data)
		
		if not serialize_only then
			CreateRealTimeThread(function()
				Sleep(200)
				self:ForEachModItem(function(item)
					item:MarkClean()
				end)
				self:MarkClean()
				ObjModified(self)
			end)
			DelayedCall(nil, 50, SortModsList)
		end
		return err, code_dirty
	end
end

function ModDef:GetModSaveError()
	local ged = GedConnections[self.mod_ged_id]
	assert(ged)
	if not ged then return end
	local mod_ids
	self:ForEachModItem(function(item)
		for _, mod_id in ipairs(item.changed_props) do
			mod_ids = mod_ids or {}
			mod_ids[mod_id] = true
		end
	end)
	if not mod_ids then return end
	local mods = {}
	for mod_id in pairs(mod_ids) do
		local mod = Mods[mod_id]
		mods[#mods + 1] = mod and string.format("%s (%s)", mod.title, mod_id) or mod_id
	end
	table.sort(mods)
	mods = table.concat(mods, ", ")
	local res = ged:WaitQuestion("Warning", "<center>The mod has properties changed from mods:\n\n" .. mods .. "\n\nSaving it will result in persistent modification!\nAre you sure you want to save the mod?", "Yes", "No")
	if res ~= "ok" then
		return "cancelled"
	end
end

function ModDef:SaveItems()
	if not self:ItemsLoaded() then return "not loaded" end

	local save_err = self:GetModSaveError()
	if save_err then return save_err end
	
	local outsiders = {}
	self:ForEachModItem(function(item, folder, idx)
		item:PreSave()
		local handle
		if not item.StoreInModItems and not outsiders[item] then
			handle = #outsiders + 1
			outsiders[handle] = item
			folder[idx] = ModItemRef:new{ mod = self, mod_item = item, handle }
		end
		item.mod_handle = handle
	end)
	
	local persited = {}
	local presets_by_presetclass = {}
	local function RegisterPreset(item, deleted)
		local preset_class = item.PresetClass or item.class
		local list = presets_by_presetclass[preset_class]
		if not list then
			list = {}
			presets_by_presetclass[preset_class] = list
		end
			
		assert(item.mod == self or deleted)
		assert(IsKindOf(item, "ModItem"))
		assert(IsKindOf(item, "Preset"))
		if not deleted then
			persited[item] = true
			local save_path = item:GetSavePath()
			if save_path then
				save_path = string.gsub(save_path, "[\\/]+", "/")
				assert(string.starts_with(save_path, self.content_path))
				table.insert_unique(list, item)
			end
		end
	end
	for _, item in ipairs(outsiders) do
		if item:IsKindOf("Preset") then
			RegisterPreset(item)
		end
	end
	for _, item in ipairs(self.deleted_presets) do
		RegisterPreset(item, true)
	end
	local err
	for preset_class, presets in sorted_pairs(presets_by_presetclass) do
		local err_preset = _G[preset_class]:SavePresets(presets, true, false)
		if err_preset then
			assert(false, string.format("Failed to save preset %s: %s", preset_class, err_preset))
		end
		err = err or err_preset
	end
	self.deleted_presets = nil

	local data_source
	for _, item in ipairs(outsiders) do
		if not persited[item] then
			persited[item] = true
			data_source = data_source or pstr("return {\n\n", 65536/4)
			data_source:appendv(item)
			data_source:append(",\n")
		end
	end
	
	local data = pstr("return ", 65536)
	data:appendv(self.items)
	
	self:ResolveModItemRefs(outsiders)
	self:ForEachModItem(function(item)
		item:PostSave()
	end)

	-- save to file
	local path_items = self.content_path .. "items.lua"
	local err_items = AsyncStringToFile(path_items, data)
	if err_items then
		assert(false, string.format("Failed to save %s: %s", path_items, err_items))
	end
	err = err or err_items
	data:free()
	
	local path_source = self.content_path .. "Source/items.lua"
	local err_source
	if data_source then
		AsyncCreatePath(self.content_path .. "Source/")
		data_source:append("\n}")
		err_source = AsyncStringToFile(path_source, data_source)
		data_source:free()
	elseif io.exists(path_source) then
		err_source = AsyncStringToFile(path_source, "")
	end
	if err_source then
		assert(false, string.format("Failed to save %s: %s", path_source, err_source))
	end
	err = err or err_source

	self:StoreItemsFileModifiedTime()
	
	local container = GetParentTable(self)
	if container then
		ObjModified(container) -- Unregister/Register will likely reorder the presets
	end
	CacheModDependencyGraph()
	return err
end

function ModDef:SaveOptions()
	if self.options then
		self.options.properties = nil
		self.options.__defaults = nil
	end
end

function ModDef:SaveWholeMod()
	GedSetUiStatus("mod_save", "Saving...")
	SuspendDiagnosticMessages("SaveMod")
	PauseInfiniteLoopDetection("SaveMod")
	LoadingModDef = self
	sprocall(function()
		local err, code_dirty = self:SaveDef()
		self:SaveItems()
		self:SaveOptions()
		if code_dirty then
			DelayedCall(nil, 0, ReloadLua)
		end
	end)
	LoadingModDef = false
	ResumeInfiniteLoopDetection("SaveMod")
	ResumeDiagnosticMessages("SaveMod")
	GedSetUiStatus("mod_save")
end

function ModDef:CompareVersion(other_mod, ignore_revision)
	assert(other_mod)
	local version_diffs = {
		self.version_major - (other_mod.version_major or self.version_major),
		self.version_minor - (other_mod.version_minor or self.version_minor),
		ignore_revision and 0 or (self.version - (other_mod.version or 0)),
	}
	
	for i = 1, #version_diffs do
		local diff = version_diffs[i]
		if diff ~= 0 then
			return diff
		end
	end
	return 0
end

function ModDef:GetVersionString()
	return string.format("%d.%02d-%03d", self.version_major, self.version_minor, self.version)
end

function ModDef:GetModLabel(plainText)
	local text = string.format("%s (id %s, v%s)", self.title, self.id, self:GetVersionString())
	return plainText and text or Untranslated(text)
end

function ModDef:GetScreenshots()
	local screenshot_paths = { }
	if (self.screenshot1 or "") ~= "" then table.insert(screenshot_paths, self.screenshot1) end
	if (self.screenshot2 or "") ~= "" then table.insert(screenshot_paths, self.screenshot2) end
	if (self.screenshot3 or "") ~= "" then table.insert(screenshot_paths, self.screenshot3) end
	if (self.screenshot4 or "") ~= "" then table.insert(screenshot_paths, self.screenshot4) end
	if (self.screenshot5 or "") ~= "" then table.insert(screenshot_paths, self.screenshot5) end
	return screenshot_paths
end

function ModDefPersist(mod_info)
	setmetatable(mod_info, ModDef)
	local mod_def = Mods[mod_info.id]
	if not mod_def then
		ModLog("Savegame references Mod %s which is not present", mod_info:GetModLabel("plainText"))
		return mod_info
	end
	if not mod_def.items then
		ModLog("This savegame tries to load Mod %s, which is present, but not loaded", mod_def:GetModLabel("plainText"))
	elseif mod_def:CompareVersion(mod_info) ~= 0 then
		ModLog("This savegame tries to load Mod %s, which is loaded with a different version %s", mod_info:GetModLabel("plainText"), mod_def:GetVersionString())
	else
		ModMessage("This savegame loads Mod %s", mod_def:GetModLabel("plainText"))
	end
	return mod_def
end

function ModDef:__persist()
	local mod_info = {
		title = self.title,
		id = self.id,
		version_major = self.version_major,
		version_minor = self.version_minor,
		version = self.version,
		lua_revision = self.lua_revision,
	}
	return function()
		return ModDefPersist(mod_info)
	end
end

function OnMsg.PersistSave(data)
	data["ModsLoaded"] = ModsLoaded
end

function OnMsg.BugReportStart(print_func)
	local active_mods = {}
	for i,mod in ipairs(ModsLoaded) do
		table.insert(active_mods, string.format("%s (id %s, v%s, source %s, required Lua: %d, saved with Lua: %d",
			mod.title, mod.id, mod:GetVersionString(),  mod.source,
			mod.lua_revision, mod.saved_with_revision))
	end
	table.sort(active_mods)
	print_func("Active Mods:" .. (next(active_mods) and ("\n\t" .. table.concat(active_mods, "\n\t")) or "None") .. "\n")
	local ignored_mods = {}
	if SavegameMeta then
		for _, mod in ipairs(SavegameMeta.ignored_mods) do
			table.insert(ignored_mods, string.format("%s (id %s, v%s, source %s, required Lua: %d, saved with Lua: %d",
				mod.title or "no info", mod.id or "no info", mod.version or "no info",  mod.source or "no info",
				mod.lua_revision or 0, mod.saved_with_revision or 0))
		end
	end
	print_func("Ignored Mods:" .. (next(ignored_mods) and ("\n\t" .. table.concat(ignored_mods, "\n\t")) or "None") .. "\n")
	local affected_resources = GetAllLoadedModsAffectedResources()
	if next(affected_resources) then
		print_func("Affected resources from mods (doesn't include ignored mods and custom code):\n\t" .. table.concat(affected_resources, "\n\t"))
	end
	
	local codes = { }
	Msg("GatherModDownloadCode", codes)
	if next(codes) then
		print_func("Paste in the console to download active mods:")
		for source,code in pairs(codes) do
			print_func("\t", code)
		end
		print_func("\n")
	end
end


----- loading

ModEnvBlacklist = {
	--HG values
	IsDlcOwned = true,
	AccountStorage = true,
	async = true,
	AsyncOpWait = true,
	FirstLoad = true,
	InitDefaultAccountStorage = true,
	AdditionalSources = true,
	ReloadLua = true,
	GetAllClassesMeta = true,
	SetAccountStorage = true,
	SaveAccountStorage = true,
	XPlayerActivate = true,
	XPlayersReset = true,
	WaitLoadAccountStorage = true,
	WaitSaveAccountStorage = true,
	_DoSaveAccountStorage = true,
	ConsoleExec = true,
	Crash = true,
	Stomp = true,
	Msg = true,
	OnMsg = true,
	ModMsgBlacklist = true,
	RegisterMsgReaction = true,
	MsgReactions = true,
	GetAutoCompletionList = true,
	GedOpInspectorSetGlobal = true,
	getfileline = true,
	CompileExpression = true,
	CompileFunc = true,
	GetFuncSourceString = true,
	GetFuncSource = true,
	FuncSource = true,
	LoadConfig = true,
	SVNDeleteFile = true,
	SVNAddFile = true,
	SVNMoveFile = true,
	SVNLocalInfo = true,
	SVNShowLog = true,
	SVNShowBlame = true,
	SVNShowDiff = true,
	SaveSVNFile = true,
	GetSvnInfo = true,
	GetCallLine = true,
	SaveLuaTableToDisk = true,
	LoadLuaTableFromDisk = true,
	insideHG = true,
	SaveLanguageOption = true,
	GetMachineID = true,
	SaveDLCOwnershipDataToDisk = true,
	LoadDLCOwnershipDataFromDisk = true,
	GetLuaSaveGameData = true,
	GetLuaLoadGamePermanents = true,
	--file operations
	DbgPackMod = true,
	AsyncAchievementUnlock = true,
	AsyncCopyFile = true,
	AsyncCreatePath = true,
	AsyncDeletePath = true,
	AsyncExec = true,
	AsyncFileClose = true,
	AsyncFileDelete = true,
	AsyncFileFlush = true,
	AsyncFileOpen = true,
	AsyncFileRead = true,
	AsyncFileRename = true,
	AsyncFileToString = true,
	AsyncFileWrite = true,
	AsyncGetFileAttribute = true,
	AsyncGetInfoMap = true,
	AsyncListFiles = true,
	AsyncMountPack = true,
	AsyncPack = true,
	AsyncStringToFile = true,
	AsyncSetFileAttribute = true,
	AsyncUnmount = true,
	AsyncUnpack = true,	
	CheatPlatformUnlockAllAchievements = true,
	CheatPlatformResetAllAchievements = true,
	CopyFile = true,
	DeleteFolderTree = true,
	EV_OpenFile = true,
	FileToLuaValue = true,
	LoadFilesForSearch = true,
	MountFolder = true,
	MountPack = true,
	PreloadFiles = true,
	StringToFileIfDifferent = true,
	Unmount = true,
	DeleteMod = true,
	--web operations
	AsyncWebRequest = true,
	AsyncWebSocket = true,
	hasRfnPrefix = true,
	LocalIPs = true,
	HostName = false,
	GetHostName = false,
	sockAdvanceDeadline = true,
	sockConnect = true,
	sockDelete = true,
	sockDisconnect = true,
	sockEncryptionKey = true,
	sockGenRSAEncryptedKey = true,
	sockGetGroup = true,
	sockGetHostName = true,
	sockGroupStats = true,
	sockListen = true,
	sockNew = true,
	sockProcess = true,
	sockResolveName = true,
	sockSend = true,
	sockSetGroup = true,
	sockSetOption = true,
	sockSetRSAEncryptedKey = true,
	sockStr = true,
	sockStructs = true,
	--mod loading
	ModEnvBlacklist = true,
	LuaModEnv = true,
	ModsReloadDefs = true,
	ModsPackFileName = true,
	ModsScreenshotPrefix = true,
	CanUnlockAchievement = true,
	ModIdBlacklist = true,
	ModsReloadItems = true,
	ProtectedModsReloadItems = true,
	ContinueModsReloadItems = true,
	DebugWaitDownloadExternalMods = true,
	DebugWaitCopyExternalMods = true,
	DebugDownloadSavegameMods = true,
	LoadMissingPermanent = true,
	PersistResolvePermanent = true,
	
	ModEnvMeta = true,
	
	--built-ins
	_G = true,
	getfenv = true,
	setfenv = true,
	getmetatable = true,
	--setmetatable = true,
	rawget = true,
	collectgarbage = true,
	load = true,
	loadfile = true,
	loadstring = true,
	dofile = true,
	pdofile = true,
	dofolder = true,
	dofolder_files = true,
	dofolder_folders = true,
	dostring = true,
	module = true,
	require = true,
	--libraries
	debug = true,
	io = true,
	os = true,
	package = true,
	lfs = true,
}

ModMsgBlacklist = {
	PersistGatherPermanents = true,
	PersistLoad = true,
	PersistSave = true,
	ModBlacklistPrefixes = true,
	ModBlacklistGather = true,
	DebugDownloadExternalMods = true,
	DebugCopyExternalMods = true,
	PasswordChanged = true,
	UnableToUnlockAchievementReasons = true,
}

function OnMsg.Autorun()
	local string_starts_with = string.starts_with
	local prefixes = {}
	Msg("ModBlacklistPrefixes", prefixes)
	if next(prefixes) then
		prefixes = table.keys(prefixes)
		for key, value in pairs(_G) do
			if type(key) == "string" then
				for _, prefix in ipairs(prefixes) do
					if string_starts_with(key, prefix, true) then
						ModEnvBlacklist[key] = true
						break
					end
				end
			end
		end
	end
	Msg("ModBlacklistGather", ModEnvBlacklist, ModMsgBlacklist)
end

const.MaxModDataSize = 32 * 1024

--[[@@@
Writes data into a persistent storage, that can be accessed between different game sessions.
The data must be a string/pstr, no longer than *const.MaxModDataSize* - make sure to always check if you're exceeding this size.
This storage is not shared, but is per mod. Anything stored here can only be read by the same mod using [ReadModPersistentData](#ReadModPersistentData).
@function err WriteModPersistentData(mod, data)
@param data - the data to be stored (as a string or pstr).
@result err - error message or nil, if successful.
See also: [TupleToLuaCode](#TupleToLuaCode), [Compress](#Compress), [AsyncCompress](#AsyncCompress);
]]
local max_data_length = const.MaxModDataSize
local function WriteModPersistentData(mod, data)
	if not (type(data) == "string" or IsPStr(data)) then
		return "data must be a string/pstr"
	end

	if #data > max_data_length then
		return string.format("data longer than const.MaxModDataSize (%d bytes)", max_data_length)
	end
	
	if not AccountStorage.ModPersistentData then
		AccountStorage.ModPersistentData = { }
	end
	
	if AccountStorage.ModPersistentData[mod.id] == data then return end
	AccountStorage.ModPersistentData[mod.id] = data
	SaveAccountStorage(1000)
end

--[[@@@
Reads data from a persistent storage, that can be accessed between different game sessions.
This storage is not shared, but is per mod. Anything read here has been previously stored only by the same mod using [WriteModPersistentData](#WriteModPersistentData).
@function err, data ReadModPersistentData(mod)
@result err - error message or nil, if successful.
@result data - data previously stored or nil.
See also: [LuaCodeToTuple](#LuaCodeToTuple), [Decompress](#Decompress), [AsyncDecompress](#AsyncDecompress);
]]
local function ReadModPersistentData(mod)
	return nil, AccountStorage.ModPersistentData and AccountStorage.ModPersistentData[mod.id]
end

--[[@@@
Writes `CurrentModStorageTable` into a persistent storage, that can be accessed between different game sessions.
This is an ease-of-use function for the most common use case of persistent storage - when storing data in a table.
It uses [WriteModPersistentData](#WriteModPersistentData) internally, thus the *const.MaxModDataSize* limit applies.
@function err WriteModPersistentStorageTable(mod)
@result err - error message or nil, if successful.
]]
local function WriteModPersistentStorageTable(mod)
	local storage = rawget(mod.env, "CurrentModStorageTable")
	if type(storage) ~= "table" then
		storage = {}
	end

	local data = TupleToLuaCodePStr(storage)

	return WriteModPersistentData(mod, data)
end

local function CreateModPersistentStorageTable(mod)
	if not AccountStorage then
		WaitLoadAccountStorage()
	end
	local storage
	local err, data = ReadModPersistentData(mod)
	if not err then
		err, storage = LuaCodeToTuple(data, mod.env)
	end
	if type(storage) ~= "table" then
		storage = {}
	end
	return storage
end


if FirstLoad then
	ModEnvMeta = { __name = "ModEnv" } -- common mod env meta
end

local original_G = _G
local env_blacklist = ModEnvBlacklist

--setup environment metatable
ModEnvMeta.__index = function(env, key)
	if env_blacklist[key] then return end
	local value = rawget(original_G, key)
	if value ~= nil then
		return value
	end
	if key == "class" then return "" end
	if key == "__ancestors" then return empty_table end
	assert(false, "Attempt to use an undefined global '" .. tostring(key) .. "'", 1)
end

ModEnvMeta.__newindex = function(env, key, value)
	if env_blacklist[key] then return end
	if not Loading and PersistableGlobals[key] == nil and rawget(original_G, key) == nil then
		assert(false, "Attempt to create a new global '" .. tostring(key) .. "'", 1)
	end
	rawset(original_G, key, value)
end

local env_meta = ModEnvMeta
local function safe_getmetatable(t)
	local meta = getmetatable(t)
	if meta == original_G or meta == env_meta then return end
	return meta
end
local function safe_setmetatable(t, new_meta)
	local meta = getmetatable(t)
	if meta == original_G or meta == env_meta then return end
	return setmetatable(t, new_meta)
end

local function safe_rawget(t, key)
	local t_value = rawget(t, key)
	if t_value == nil and getmetatable(t) == env_meta and not env_blacklist[key] then
		return rawget(original_G, key)
	end
	return t_value
end
	
local function safe_Msg(name, ...)
	if ModMsgBlacklist[name] then return end
	local raw_Msg = original_G.Msg
	return raw_Msg(name, ...)
end
local safe_OnMsg = {}
setmetatable(safe_OnMsg, { __newindex = 
	function(_, name, func)
		if ModMsgBlacklist[name] then return end
		local raw_OnMsg = original_G.OnMsg
		raw_OnMsg[name] = func
	end
})

function LuaModEnv(env)
	assert(ModEnvBlacklist[1] == nil, "All entries in 'ModEnvBlacklist' must be keys")

	env = env or {}
	env._G = env
	env.getmetatable = safe_getmetatable
	--env.setmetatable = safe_setmetatable
	env.rawget = safe_rawget
	env.os = { time = os.time }
	env.Msg = safe_Msg
	env.OnMsg = safe_OnMsg
	
	setmetatable(env, ModEnvMeta)
	return env
end

function ModDef:SetupEnv()
	local env = self.env
	rawset(env, "CurrentModPath", self.content_path)
	rawset(env, "CurrentModId", self.id)
	rawset(env, "CurrentModDef", self)
	rawset(env, "CurrentModStorageTable", CreateModPersistentStorageTable(self))
	rawset(env, "CurrentModOptions", self.options)
	
	rawset(env, "WriteModPersistentData", function(...)
		return WriteModPersistentData(self, ...)
	end)
	rawset(env, "ReadModPersistentData", function(...)
		return ReadModPersistentData(self, ...)
	end)
	rawset(env, "WriteModPersistentStorageTable", function(...)
		return WriteModPersistentStorageTable(self, ...)
	end)
end

function OnMsg.PersistGatherPermanents(permanents)
	permanents["func:getmetatable"] = getmetatable
	permanents["func:setmetatable"] = setmetatable
	permanents["func:os.time"] = os.time
	permanents["func:Msg"] = Msg
	permanents["_ModEnvMeta"] = ModEnvMeta
	permanents["_ModEnvBlacklist"] = ModEnvBlacklist
	permanents["_ModMsgBlacklist"] = ModMsgBlacklist
	for _, mod in ipairs(ModsLoaded) do
		permanents["Mod/" .. mod.id] = mod.env
	end
end

function OnMsg.Autorun()
	PersistResolvePermanent[#PersistResolvePermanent + 1] = function(id)
		if type(id) == "string" and string.starts_with(id, "Mod/") then
			local mod_id = string.sub(id, 5)
			return LuaModEnv{
				CurrentModId = mod_id
			}
		end
	end
end

function CanLoadUnpackedMods()
	return not Platform.console --or Platform.developer
end

function ListModFolders(path, source)
	path = SlashTerminate(path)
	local folders = io.listfiles(path, "*", "folders")
	table.sort(folders, CmpLower)
	
	if next(folders) then
		local folder_names = table.imap(folders, string.sub, #path + 1)
	end
	
	for i=1,#folders do
		folders[i] = { path = folders[i], source = source }
	end
	
	return folders
end

function SortModsList()
	if #ModsList <= 1 then return end
	table.sort(ModsList, function(a, b)
		if b:ItemsLoaded() then
			return a:ItemsLoaded() and a.title < b.title
		end
		return a:ItemsLoaded() or a.title < b.title
	end)
	ObjModified(ModsList)
end

if FirstLoad then
	g_ModDefSourceNotified = {}
end

function ModsReloadDefs()
	--load all places where a mod can be found
	local folders = { }
	if Platform.desktop then
		local f = ListModFolders("AppData/Mods/", "appdata")
		table.iappend(folders, f)
	end
	if config.AdditionalModFolder then
		local f = ListModFolders(config.AdditionalModFolder, "additional")
		table.iappend(folders, f)
	end
	Msg("GatherModDefFolders", folders)
	
	--to avoid issues, when loading metadata, mods are allowed to access only this function
	--nothing else exists in their environment
	local descriptor_classes = ClassDescendantsList("ModResourceDescriptor")
	local metadata_env = {
		PlaceObj = function(class, ...)
			if class ~= "ModDef" and class ~= "ModDependency" and not table.find(descriptor_classes, class) then return end
			return PlaceObj(class, ...)
		end,
		box = box,
	}

	local new_mods = { }
	
	local multiple_sources
	for i,folder in ipairs(folders) do
		--execute the mod metadata.lua file
		local env, ok, def
		local source = folder.source
		local pack_path = folder.path .. "/" .. ModsPackFileName
		--Get last subfolder from a path or complete path if it has no slash in it
		--SplitPath does not work for paths containing a dot
		local folder_name = string.sub(folder.path, (string.match(folder.path, "^.*()/") or 0) + 1)
		if io.exists(pack_path) and not CheckModPackSignature(pack_path) then
			local prev_id = LocalStorage.ModIdCache and LocalStorage.ModIdCache[folder.path]
			local hpk_mounted_path = ModContentPath .. (prev_id or folder_name) .. "/"
			local mount_label = ModDef:GenerateMountLabel()
			local err = MountPack(hpk_mounted_path, pack_path, "label:" .. mount_label)
			if not err then
				env = LuaModEnv()

				ok, def = pdofile(hpk_mounted_path .. "metadata.lua", metadata_env, "t")
				if ok and IsKindOf(def, "ModDef") then
					def.packed = true
					def.mount_label = mount_label
					Msg("PackedModDefLoaded", pack_path, def)
					if prev_id ~= def.id then
						UnmountByLabel(mount_label)
						LocalStorage.ModIdCache = LocalStorage.ModIdCache or {}
						LocalStorage.ModIdCache[folder.path] = def.id
						SaveLocalStorage()
					else
						def.mounted = true
					end
				else
					UnmountByLabel(mount_label)
				end
			end
		elseif (folder.source == "appdata" or folder.source == "additional") or CanLoadUnpackedMods() then
			env = LuaModEnv()
			ok, def = pdofile(folder.path .. "/metadata.lua", metadata_env, "t")
		end
		
		--finilize loading the mod definition and replace old definitions, if needed
		if env and IsKindOf(def, "ModDef") then
			def.env = env
			def.path = folder.path .. "/" --don't need to use 'ChangePaths()' here
			def.content_path = ModContentPath .. def.id .. "/"
			def.source = source
			
			local mod_used
			if def:IsTooOld() then
				ModLog("Outdated definition for %s loaded from %s. (Unsupported game version)", def:GetModLabel("plainText"), def.source)
			end
			
			local old = new_mods[def.id]
			if old then
				multiple_sources = table.create_set(multiple_sources, def.id, true)
				local cmp = old:CompareVersion(def)
				if cmp < 0 or (cmp == 0 and old.packed and not def.packed) then
					mod_used = true
				end
			else
				mod_used = true
			end
			
			if mod_used then
				if old then
					old:delete()
				end
				
				new_mods[def.id] = def
				def:SetupEnv()
				def:MountContent()
			else
				def:delete()
			end
		else
			local err = def
			if err == nil or not err:ends_with("File Not Found") then
				ModLog("Failed to load mod metadata from %s. Error: %s", folder.path, err)
			end
		end
	end

	for id in pairs(multiple_sources) do
		local def = new_mods[id]
		if g_ModDefSourceNotified[id] ~= def.path then
			g_ModDefSourceNotified[id] = def.path
			local packed_str = def.packed and "packed" or "unpacked"
			ModMessage("Mod %s loaded from %s (%s)", def:GetModLabel("plainText"), def.source, packed_str)
		end
	end

	local old_mods = Mods
	local new_ids, old_ids = table.keys(new_mods), table.keys(old_mods)
	local any_changes = not (table.is_subset(new_ids, old_ids) and table.is_subset(old_ids, new_ids))
	if not any_changes then
		for id, new_mod in pairs(new_mods) do
			local old_mod = old_mods[id]
			if not old_mod or new_mod ~= old_mod then
				any_changes = true
				break
			end
		end
	end
	if not any_changes then
		for id, new_mod in pairs(new_mods) do
			new_mod:delete()
		end
	
		ModsList = ModsList or {}
		return
	end

	--delete all old mods
	local any_loaded = not not next(ModsLoaded)
	for id,mod in pairs(Mods) do
		mod:delete()
	end

	Mods = new_mods
	
	-- add a reference to the mod in affected resources
	for id, mod in pairs(Mods) do
		if mod.affected_resources then
			for _, res in ipairs(mod.affected_resources) do
				res.mod = mod
			end
		end
	end
	
	-- if new mod defs are loaded/unloaded, clear the affected resources cache
	ClearModsAffectedResourcesCache()
	
	ModsList = {}
	for id, mod in pairs(Mods) do
		ModsList[#ModsList+1] = mod
		ModPrint("once", "Loaded mod def %s (id %s, v%s) %s from %s", mod.title, mod.id, mod:GetVersionString(), mod.packed and "packed" or "unpacked", mod.source)
	end
	SortModsList()
	CacheModDependencyGraph()
	Msg("ModDefsLoaded")

	if any_loaded then
		ModsReloadItems()
	end
end

local function GetModAllDependencies(mod)
	local result = { }
	
	--local dependencies
	for i,dep in ipairs(mod.dependencies) do
		if dep.id and dep.id ~= "" and not table.find(result, "id", dep.id) then
			table.insert(result, dep)
		end
	end
	return result
end

local function GetModDependenciesList(mod, result)
	result = result or { }
	if mod then
		local dependencies = GetModAllDependencies(mod)
		for i,dep in ipairs(dependencies) do
			local dep_id = dep.id
			local dep_mod = Mods[dep_id]
			if dep_mod then
				if table.find(result, dep_mod) then
					return "cycle"
				end
				table.insert(result, dep_mod)
				local err = GetModDependenciesList(dep_mod, result)
				if err then return err end
			else
				table.insert(result, dep_id)
			end
		end
	end
	return false, result
end

local function GetLoadingQueue(list)
	local queue = {}
	local visited = {}
	local visiting = {}
	local path = {}
	local failed = {}
	
	local function detect_dep_error(dep, parent_mod_id)
		local mod_id = dep.id
		local mod = Mods[mod_id]
		local dependency_mod_label = mod and mod:GetModLabel("plain_text") or mod_id
		local parent_mod_label = Mods[parent_mod_id] and Mods[parent_mod_id]:GetModLabel("plain_text") or parent_mod_id
		
		if failed[mod_id] then
			return string.format("Cannot load '%s' because dependency mod '%s' was not loaded successfully.", parent_mod_label, dependency_mod_label)
		end
		if not mod then
			return string.format("Cannot load '%s' because dependency mod '%s' is not found.", parent_mod_label, dependency_mod_label)
		end
		
		if not table.find(list, mod_id) then
			return string.format("Cannot load '%s' because dependency mod '%s' is not loaded.", parent_mod_label, dependency_mod_label)
		end
		
		if visiting[mod_id] then
			local cycle = {}
			local in_cycle = false
			for _, id in ipairs(path) do
				if id == mod_id then in_cycle = true end
				if in_cycle then table.insert(cycle, id) end
			end
			table.insert(cycle, mod_id)
			return string.format("Mod '%s' creates circular dependency cycle: '%s'.", dependency_mod_label, table.concat(cycle, " -> "))
		end
		
		if not dep:ModFits(mod) then
			return string.format("Cannot load '%s' because dependency mod '%s' is not compatible.", parent_mod_label, dependency_mod_label)
		end
	end
	
	local function finish_visit_mod(mod_id, mod, err)
		visiting[mod_id] = nil
		visited[mod_id] = true
		table.remove(path)
		if err then
			failed[mod_id] = true
		else
			table.insert(queue, mod_id)
			queue[mod_id] = mod
		end
		return err
	end
	
	local function visit_mod(mod_id)
		local mod = Mods[mod_id]
		if visited[mod_id] then return end
		
		visiting[mod_id] = true
		table.insert(path, mod_id)
		local dependencies = GetModAllDependencies(mod)
		for _, dep in ipairs(dependencies) do
			-- forced mods don't go through dependency checks
			local err = not mod.force_reload and detect_dep_error(dep, mod_id)
			if dep.required and err then
				return finish_visit_mod(mod_id, mod, err)
			end
			
			err = visit_mod(dep.id)
			if not mod.force_reload and err then
				return finish_visit_mod(mod_id, mod, err)
			end
		end
		
		return finish_visit_mod(mod_id, mod)
	end
	
	for _, mod_id in ipairs(list) do
		if not visited[mod_id] then
			local err = visit_mod(mod_id)
			if err then
				ModMessage(err)
			end
		end
	end
	
	return queue
end

function GetModsToLoad()
	if not IsUserCreatedContentAllowed() then
		return empty_table
	end

	local list
	if (AccountStorage and AccountStorage.LoadAllMods) or config.LoadAllMods then
		list = table.keys(Mods)
		table.sort(list)
	end
	list = list or AccountStorage and table.icopy(AccountStorage.LoadMods) or {}

	-- Autodisable blacklisted mods
	AutoDisabledModsAlertText = { ["ban"] = {}, ["deprecate"] = {}}
	for idx, modId in ripairs(list) do
		local blacklistReason = GetModBlacklistedReason(modId)
		LocalStorage.AutoDisableDeprecated = LocalStorage.AutoDisableDeprecated or {} 
		local disableMod = (not LocalStorage.AutoDisableDeprecated[modId] and blacklistReason and blacklistReason == "deprecate") or (blacklistReason and blacklistReason == "ban")
		if disableMod and blacklistReason and Mods[modId] then
			table.insert(AutoDisabledModsAlertText[blacklistReason], Mods[modId]:GetModLabel("plainText"))
			TurnModOff(modId)
			LocalStorage.AutoDisableDeprecated = LocalStorage.AutoDisableDeprecated or {} 
			LocalStorage.AutoDisableDeprecated[modId] = true
			for _, presetData in pairs(LocalStorage.ModPresets) do
				if presetData.mod_ids[modId] then
					RemoveModFromModPreset(presetId, modId)
				end
			end
			table.remove(list, idx)
		end
	end
	
	SaveLocalStorage()
	
	list = table.ifilter(list, function(i, id)
		local mod = Mods[id]
		if not mod then
			ModMessage("Couldn't find mod %s from your account storage.", id)
			return
		end
		if not mod:IsTooOld() or mod.force_reload then
			return true
		else
			ModMessage("Outdated mod %s cannot be loaded. (Unsupported game version)", mod:GetModLabel("plainText"))
		end
	end)

	return GetLoadingQueue(list)
end

ErrorLoadingModsT = T(164802745041, "The following mods couldn't be loaded. Open the mod manager for more information:\n")
function WaitErrorLoadingMods(customErrorMsg)
	local errorMsg = customErrorMsg or ErrorLoadingModsT
	local modsToLoad = GetModsToLoad()
	local modsEnabledByUser
	if (AccountStorage and AccountStorage.LoadAllMods) or config.LoadAllMods then
		modsEnabledByUser = table.keys(Mods)
		table.sort(modsEnabledByUser)
	end
	modsEnabledByUser = modsEnabledByUser or AccountStorage and table.icopy(AccountStorage.LoadMods) or {}
	
	local modsFailedToLoad
	for idx, mod_id in ipairs(modsEnabledByUser) do
		if not table.find(modsToLoad, mod_id) then
			modsFailedToLoad = table.create_add(modsFailedToLoad, "<space>" .. (Mods[mod_id] and Mods[mod_id].title or mod_id))
			TurnModOff(mod_id, "updatePreset")
		end
	end
	
	if modsFailedToLoad then
		SaveAccountStorage(500)
		modsFailedToLoad = table.concat(modsFailedToLoad, "\n")
		WaitMessage(
			terminal.dekstop,
			T(824112417429, "Warning"),
			T{675270242132, "<errorT><em><mods_list></em>", errorT = errorMsg, mods_list = Untranslated(modsFailedToLoad)},
			T(325411474155, "OK")
		)
	end
end

function IsSafeToReloadItems(socket, ignore)
	for _, mod in ipairs(ModsLoaded) do
		if ignore ~= mod and not mod.packed and mod:IsDirty() then
			if not socket or "ok" ~= socket:WaitQuestion("Warning", "There are mods with unsaved changes that will be lost. Continue?", "OK", "Cancel")  then
				return false
			end
		end
	end
	return true
end

function ModsReloadItems(map_folder, force_reload, first_load)
	if not config.Mods then return end
	assert(IsRealTimeThread())
	
	local queue = GetModsToLoad()
	local list = table.copy(queue)
	table.sort(list)

	if not force_reload then
		--no changes to mods list?
		local loaded_ids = ModsLoaded and table.map(ModsLoaded, "id") or {}
		table.sort(loaded_ids)
		if table.iequal(loaded_ids, list) then
			return
		end
	end
	
	local reload_assets
	local reload_lua
	local has_data
	
	--unload old mods
	for _,mod in ipairs(ModsLoaded) do
		if mod:ItemsLoaded() or mod.status == "deleted" then
			has_data = has_data or mod.has_data
			mod:UnloadItems()
			mod:UnloadOptions()
			--print("Unload mod", mod.id)
			if next(mod.code) then reload_lua = true end
			if next(mod.entities) then reload_assets = true end
		end
	end
	
	--fill ModsLoaded with the new mods
	local old_loaded = ModsLoaded
	ModsLoaded = {}

	for i, id in ipairs(queue) do
		local mod = Mods[id]
		mod.force_reload = false
		assert(not table.find(ModsLoaded, mod))
		ModsLoaded[#ModsLoaded + 1] = mod
		if next(mod.code) then reload_lua = true end
		if next(mod.entities) then reload_assets = true end
	end

	--reload bin assets, if needed
	if reload_assets then
		RegisterModDelayedLoadEntities(ModsLoaded)
		if not first_load then
			ModsLoadAssets(map_folder)
			WaitDelayedLoadEntities()
		end
	end
	
	--loading options happens before the items and code to allow for access of CurrentModOptions
	for _, mod in ipairs(ModsLoaded) do
		mod:LoadOptions()
	end
	
	--reload Lua, if needed
	if first_load then
		return --will be continued during ReloadForDlc
	end
	
	for i,mod in ipairs(old_loaded) do
		if mod.code and not queue[mod.id] then
				--@@@msg ModUnloadLua, mod_id - fired just before unloading a mod with Lua code.
			Msg("ModUnloadLua", mod.id)
		end
	end
	
	if reload_lua then
		ReloadLua()
	end

	return ContinueModsReloadItems(map_folder, reload_assets, has_data)
end

function ContinueModsReloadItems(map_folder, reload_assets, has_data)
	--load the items of the new mods
	for _, mod in ipairs(ModsLoaded) do
		if not mod:ItemsLoaded() then
			mod:LoadItems()
		end
		has_data = has_data or mod.has_data
	end
	
	Msg("ModItemsLoaded")
	ModPrint("Loaded mod items for: %s", table.concat(table.map(ModsLoaded, "id"), ", "))

	if reload_assets then
		ReloadClassEntities()
	end
	
	for _, mod in ipairs(ModsLoaded) do
		if mod:HasOptions() then
			Msg("ApplyModOptions", mod.id) --throw the msg here to make sure it is called after the lua is reloaded and everything for the mod is loaded
		end
	end

	if next(ParentTableCache) then
		PopulateParentTableCache(ModsLoaded)
	end
	ObjModified(ModsList)
	
	for _, mod in ipairs(ModsList) do
		local editor = GedConnections[mod.mod_ged_id]
		if not editor then
			--
		elseif not mod:ItemsLoaded() then
			CloseGedApp(editor)
		else
			editor:RebindAll()
		end
	end
	
	--@@@msg ModsReloaded - fired right after mods are loaded, unloaded or changed.
	Msg("ModsReloaded", has_data)
end

function ProtectedModsReloadItems(map_folder, force_reload)
	LoadingScreenOpen("idLoadingScreen", "reload mod items")
	local old_render_mode = GetRenderMode()
	WaitRenderMode("ui")
	ModsReloadItems(map_folder, force_reload)
	WaitRenderMode(old_render_mode)
	LoadingScreenClose("idLoadingScreen", "reload mod items")
end

function ModsLoadAssets(map_folder)
	LoadingScreenOpen("idModEntitesReload", "ModEntitesReload")
	local old_render_mode = GetRenderMode()
	WaitRenderMode("ui")
	local lastMap = CurrentMapName -- force reload the map to prevent issues with spawned objects from the mod on the current map
	ResetGameSession()
	ForceReloadBinAssets()
	DlcReloadAssets(DlcDefinitions)
	--actually reload the assets
	LoadBinAssets("")
	--wait & unmount
	while AreBinAssetsLoading() do
		Sleep(1)
	end
	ChangeMap(lastMap)
	WaitRenderMode(old_render_mode)
	hr.TR_ForceReloadNoTextures = 1
	LoadingScreenClose("idModEntitesReload", "ModEntitesReload")
end

if FirstLoad then
	LuaLoadedForMods = {}
	ModsPreGameMenuOpen = false
	ModsLoadCodeErrorsMessage = false
	ModsDisplayingMessage = false
end

local loadedWithErrorsT = T(306573510595, "Mod Loaded with Errors")

function OnMsg.PreGameMenuOpen()
	CreateRealTimeThread(function()
		ModsDisplayingMessage = true
		-- display mods that were loaded with errors
		if ModsLoadCodeErrorsMessage then
			WaitMessage(nil, loadedWithErrorsT, ModsLoadCodeErrorsMessage, T(1000136, "OK"))
			ModsLoadCodeErrorsMessage = false
		end
		-- display mods that were rejected (because of dependencies, blacklisting, etc.)
		WaitErrorLoadingMods()
		ModsDisplayingMessage = false
	end)
end

function DisplayModsLoadCodeErrorsMessage()
	CreateRealTimeThread(function()
		ModsDisplayingMessage = true
		WaitMessage(nil, loadedWithErrorsT, ModsLoadCodeErrorsMessage, T(1000136, "OK"))
		ModsLoadCodeErrorsMessage = false
		ModsDisplayingMessage = false
	end)
end

function ModsLoadCode() -- called while reloading Lua (in autorun.lua)
	local collected_errors = {}
	for _, mod in ipairs(ModsLoaded) do
		local loading_errors = mod:LoadCode()
		if loading_errors then
			local errs = table.concat(loading_errors, "\n")
			ModLog("Errors while loading mod %s:\n%s", mod.title, errs) -- log in the mods log
			
			-- collect all mod loading errors to display to the user in a single message box
			table.insert(collected_errors,
				T{560233458867, "Mod <em><u(literal(title))></em>:\n<u(literal(errs))>", title = mod.title, errs = errs })
		end
	end
	
	if next(collected_errors) then
		ModsLoadCodeErrorsMessage = table.concat(collected_errors, "\n\n")
		--- if the pre-game menu hasn't been opened yet, the message will be displayed when it is
		if ModsPreGameMenuOpen and not ModsDisplayingMessage then
			DisplayModsLoadCodeErrorsMessage()
		end
	end
end

function ModsLoadLocTables()
	local list
	if not config.Mods then return end
	if AccountStorage and AccountStorage.LoadAllMods or config.LoadAllMods then
		list = table.keys(Mods)
		table.sort(list)
	end
	list = list or AccountStorage and AccountStorage.LoadMods or {}
	
	local loctables_loaded
	for i, id in ipairs(list) do
		local mod = Mods[id]
		if mod then
			if mod:IsTooOld() then
				ModLog("Outdated mod %s cannot be loaded. (Unsupported game version)", mod:GetModLabel("plainText"))
			else
				for _, loctable in ipairs(mod.loctables) do
					if loctable.language == GetLanguage() or loctable.language == "Any" then
						local file_path = mod.content_path .. loctable.filename
						if io.exists(file_path) then
							LoadTranslationTableFile(file_path)
							loctables_loaded = true
						end
					end
				end
			end
		end
	end
	if loctables_loaded then
		Msg("TranslationChanged")
	end
end

local function DebugWaitThreads(msg, ...)
	local threads = {}
	Msg(msg, threads, ...)
	while next(threads) do
		for i = #threads, 1, -1 do
			if not IsValidThread(threads[i]) then
				table.remove(threads, i)
			end
		end
		Sleep(100)
	end
end

function DebugWaitDownloadExternalMods(mods)
	DebugWaitThreads("DebugDownloadExternalMods", mods)
end

function DebugWaitCopyExternalMods(mods)
	DebugWaitThreads("DebugCopyExternalMods", mods)
end

function DebugDownloadSavegameMods(missings_mods)
	if not IsRealTimeThread() then
		CreateRealTimeThread(DebugDownloadSavegameMods)
		return
	end
	local mods = {}
	for _, mod in ipairs(missings_mods or SavegameMeta.active_mods) do
		if not Mods[mod.id] then
			mods[#mods + 1] = mod
		else
			printf("Mod with ID %s is already present in your local files.", mod.id)
		end
	end
	DebugWaitDownloadExternalMods(mods)
	DebugWaitCopyExternalMods(mods)
	for _, mod in ipairs(missings_mods or SavegameMeta.active_mods) do
		TurnModOn(mod.id)
	end
	SaveAccountStorage()
	ModsReloadDefs()
	ModsReloadItems()
end


----- ModItem

function GetModFolderNames(self)
	local folders = {""}
	if self.mod then
		self.mod:ForEachModItem("ModItemFolder", function(folder)
			local path = folder:FindInModItems()
			if not path then
				path = folder.name
			else
				table.insert(path, folder.name)
				path = table.concat(path, "/")
			end
			table.insert(folders, path)
		end)
	end
	return folders
end

DefineClass.ModItem = {
	__parents = { "GedEditedObject", "InitDone", "ModElement", "Container", },
	properties = {
		{ category = "Mod", id = "name", name = "Name", default = "", editor = "text", },
		{ category = "Mod", id = "comment", name = "Comment", default = "", editor = "text", },
		{ category = "Mod", id = "PathInModItems", name = "Folder", default = "", editor = "choice", dont_save = true, items = GetModFolderNames },
		{ category = "Mod", id = "mod_handle", default = false, editor = "number", no_edit = true },
		{ category = "Mod", id = "Documentation", editor = "documentation", dont_save = true, sort_order = 9999999, }, -- display collapsible Documentation at this position
	},
	mod = false,
	EditorName = false,
	ModEditorLabel = Untranslated("<color 128 128 128><u(EditorName)></color> "),
	EditorView = Untranslated("<opt(ModItemDescription,' ','')><opt(u(comment),' <color 75 105 198>','</color>')>"),
	ModItemDescription = Untranslated("<u(name)>"),
	ContainerAddNewButtonMode = "children", -- add a + button to add child item in the tree view (if the ModItem can have children)
	GedTreeCollapsedByDefault = true,
	StoreInModItems = true,
	ShowInModItems = true,
}

function ModItem:SetMod(mod)
	self.mod = mod
end

function ModItem:GetMod()
	return self.mod
end

function ModItem:IsOpenInGed()
	if Platform.cmdline then return end
	return not not GedObjects[ParentTableCache[self.mod]] or not not GedObjects[self]
end

function ModItem:OnEditorNew(parent, ged, is_paste, duplicate_id, mod_id)
	-- Mod item presets can also be added through Preset Editors (see GedOpClonePresetInMod)
	-- In those cases the reference to the mod will be set from the mod_id parameter

	local mod = GetModFromObj(parent) or mod_id and Mods and Mods[mod_id]
	self:SetMod(mod)
end

function ModItem:Init()
	local mod = LoadingModDef
	if mod then
		self:SetMod(mod)
		local outsiders = mod.outsider_items
		if outsiders then
			table.insert(outsiders, self)
		end
	end
end

-- only used for ModItemPreset, which is not a ModItemUsingFiles
function ModItem:OnEditorDelete(mod, ged)
	local path = self:GetCodeFilePath()
	if path and path ~= "" then
		AsyncFileDelete(path)
	end
end

function ModItem:IsMounted()
	return self.mod and self.mod:IsMounted()
end

function ModItem:IsPacked()
	return self.mod and self.mod:IsPacked()
end

function ModItem:GetModRootPath()
	return self.mod and self.mod:GetModRootPath()
end

function ModItem:GetModContentPath()
	return self.mod and self.mod:GetModContentPath()
end

ModItem.OnModLoad = empty_func -- function ModItem:OnModLoad(mod)
ModItem.OnModUnload = empty_func -- function ModItem:OnModUnload(mod)

RecursiveCallMethods.OnModLoad = true
RecursiveCallMethods.OnModUnload = true

AutoResolveMethods.TestModItem = true
ModItem.TestModItem = empty_func -- function ModItem:TestModItem(ged)

function ModItem:GetCodeFileName(name)
end

function ModItem:GetCodeFilePath(name)
	name = self:GetCodeFileName(name)
	if not name or name == "" then return "" end
	return self.mod and self.mod.content_path .. name
end

function ModItem:FindFreeFilename(name)
	local n = 1
	local file_name = name
	while io.exists(self:GetCodeFilePath(file_name)) do
		n = n + 1
		file_name = name .. tostring(n)
	end
	return file_name
end

function ModItem:GatherCleanupForSave(restore_data)
	return table.create_add(restore_data, { obj = self, key = "mod" })
end

function ModItem:GetAffectedResources()
	return empty_table
end

function ModItem:GetMapName()
	-- return the map name if the mod item contains an editor map
end

function ModItem:__ForEachModItem(folder, idx, classname, fn, ...)
	if classname and not IsKindOf(self, classname) then
		return
	end
	return fn(self, folder, idx, ...)
end

local mod_blacklist_ids = table.map(ModItem.properties, "id")
function ModItem:GatherPropertiesBlacklisted(blacklist)
	table.iappend(blacklist, mod_blacklist_ids)
end

function ModItem:GenTTable()
	local tTables = {}
	self:ForEachSubObject("PropertyObject", function(obj, parents)
		obj:GenerateLocalizationContext(obj)
		for _, propMeta in ipairs(obj.GetProperties and obj:GetProperties()) do
			local propVal = obj:GetProperty(propMeta.id)
			if propVal ~= "" and IsT(propVal) then
				local context, voice = match_and_remove(ContextCache[propVal], "voice:")
				if getmetatable(propVal) == TConcatMeta then
					for _, t in ipairs(propVal) do
						tTables[#tTables+1] = { id = TGetID(t), text = TDevModeGetEnglishText(t), context = context, voice = voice }
					end
				else
					tTables[#tTables+1] = { id = TGetID(propVal), text = TDevModeGetEnglishText(propVal), context = context, voice = voice }
				end
			end
		end
	end)
	return tTables
end

function ModItem:IsReadOnly()
	local mod = self.mod
	if mod and (not mod:ItemsLoaded() or mod:IsPacked()) then
		return true
	end
	
	return false
end

function ModItem:GetModFolder()
	local parent = ParentTableCache[self]
	if IsKindOf(parent, "ModItemFolder") then
		return parent
	end
end

function ModItem:GetPathInModItems()
	return table.concat(self:FindInModItems(), " / ")
end
function ModItem:SetPathInModItems(path_str)
	self:AddToModItems(string.tokenize(path_str, "/", nil, true))
end

-- Used only in Ged to make possible to set the folder via a property choice
function ModItem:FindInModItems()
	local mod = self.mod
	if not mod then return end
	local segments
	local folder = self:GetModFolder()
	while folder do
		segments = segments or {}
		segments[#segments + 1] = folder.name
		folder = folder:GetModFolder()
	end
	table.reverse(segments)
	return segments
end

-- Used only in Ged to make possible to set the folder via a property choice
function ModItem:AddToModItems(path)
	local mod = self.mod
	if not mod then
		return
	end
	local prev_folder = self:GetModFolder() or mod.items
	local new_folder = mod.items
	for _, segment in ipairs(path) do
		local folder = table.find_value(new_folder, "name", segment)
		if not folder then
			folder = ModItemFolder:new({
				name = segment,
				mod = mod,
			})
			table.insert(new_folder, folder)
			UpdateParentTable(folder, new_folder)
		end
		new_folder = folder
	end
	if prev_folder == new_folder then
		return
	end
	table.remove_value(prev_folder, self)
	table.insert(new_folder, self)
	UpdateParentTable(self, new_folder, true)
	ObjModified(mod)
end

----

DefineClass.ModItemRef = {
	__parents = { "ModItem" },
	StoreAsTable = true,
}

function ModItemRef:__toluacode(indent, pstr)
	local handle = self[1] or 0
	local item = self.mod_item
	local comment = item and TTranslate(Untranslated("<opt(u(ModEditorLabel))><EditorView>"), item, false) or ""
	comment = string.strip_tags(comment)
	local idx = string.find(comment, "\n", 1, true)
	if idx then
		comment = string.sub(comment, 1, idx - 1)
	end
	if not pstr then
		return string.format("PlaceObj('%s', {%d} --[[%s]])", self.class, self[1], comment)
	end
	pstr:appendf("PlaceObj('%s', {%d} --[[%s]])", self.class, self[1], comment)
	return pstr
end

----- ModOptions

function ModOptionEditorContext(context, prop_meta)
	local value_fn = function() return context:GetProperty(prop_meta.id) end
	local prop_meta_subcontext = SubContext(prop_meta, {
		context_override = context,
	})
	local new_context = SubContext(context, {
		prop_meta = prop_meta_subcontext,
		value = value_fn,
	})
	
	if prop_meta.help and prop_meta.help ~= "" then
		new_context.RolloverTitle = Untranslated(prop_meta.name)
		new_context.RolloverText = Untranslated(prop_meta.help)
	end
	
	return new_context
end

DefineClass.ModOptionsObject = {
	__parents = { "PropertyObject" },
	
	__defaults = false,
	__mod = false,
}

function ModOptionsObject:Clone(class, parent)
	class = class or self.class
	local obj = g_Classes[class]:new(parent)
	obj.__mod = self.__mod
	obj:CopyProperties(self)
	return obj
end

function ModOptionsObject:GetProperties()
	local properties = rawget(self, "properties")
	if properties then return properties end
	
	local properties = {}
	self.properties = properties
	self.__defaults = {}

	local option_items = self.__mod and self.__mod:GetOptionItems()
	for i,option in ipairs(option_items) do
		local option_prop_meta = option:GetOptionMeta()
		table.insert(properties, option_prop_meta)
		self.__defaults[option.name] = option.DefaultValue
	end

	return properties
end

function ModOptionsObject:GetProperty(id)
	self:GetProperties()
	local value = rawget(self, id)
	if value ~= nil then return value end
	return self.__defaults[id]
end

function ModOptionsObject:SetProperty(id, value)
	rawset(self, id, value)
end

DefineClass.ModItemOption = {
	__parents = { "ModItem" },
	properties = {
		{ id = "name", name = "Id", editor = "text", default = "", translate = false, validate = ValidateIdentifier },
		{ id = "DisplayName", name = "Display Name", editor = "text", default = "", translate = false },
		{ id = "Help",        name = "Tooltip",      editor = "text", default = "", translate = false },
		{ category = "Mod", id = "NameColor", name = "Name Color", editor = "color", default = false, alpha = false, },
		{ category = "Mod", id = "ValueColor", name = "Value Color", editor = "color", default = false, alpha = false, },
	},
	
	mod_option = false,
	ValueEditor = false,
	EditorSubmenu = "Mod options",
}

function ModItemOption:GetModItemDescription()
	local dscr = "NewOption"
	if not self:IsPropertyDefault("name") then
		dscr = AddColorTag(self.NameColor, "<TargetId>") .. " = " .. AddColorTag(self.NameColor, "<DefaultValue>")
	end
	return Untranslated(dscr)
end

function ModItemOption:OnEditorNew(parent, ged, is_paste)
	self.mod:LoadOptions()
end

function ModItemOption:OnModLoad()
	self.mod_option = self.class
end

function ModItemOption:GetOptionMeta()
	local display_name = self.DisplayName
	if not display_name or display_name == "" then
		display_name = self.name
	end
	
	return {
		id = self.name,
		name = T(display_name),
		editor = self.ValueEditor,
		default = self.DefaultValue,
		help = self.Help,
	}
end

DefineClass.ModItemOptionToggle = {
	__parents = { "ModItemOption" },
	properties = {
		{ id = "DefaultValue", name = "Default Value", editor = "bool", default = false },
	},
	
	ValueEditor = "bool",
	EditorName = "Option Toggle",
	Documentation = "Creates a UI entry which toggles between the 2 defined values when pressed.",
}

function ModItemOptionToggle:GetModItemDescription()
	return string.format("%s = %s", self.name, self.DefaultValue and "On" or "Off")
end

DefineClass.ModItemOptionNumber = {
	__parents = { "ModItemOption" },
	properties = {
		{ id = "DefaultValue", name = "Default Value", editor = "number", default = 0 },
		{ id = "MinValue",     name = "Min",           editor = "number", default = 0 },
		{ id = "MaxValue",     name = "Max",           editor = "number", default = 100 },
		{ id = "StepSize",     name = "Step Size",     editor = "number", default = 1 },
	},
	
	ValueEditor = "number",
	EditorName = "Option Number",
	Documentation = "Creates a UI entry with a slider.",
}

function ModItemOptionNumber:GetOptionMeta()
	local meta = ModItemOption.GetOptionMeta(self)
	meta.min = self.MinValue
	meta.max = self.MaxValue
	meta.step = self.StepSize
	meta.slider = true
	meta.show_value_text = true
	return meta
end

DefineClass.ModItemOptionChoice = {
	__parents = { "ModItemOption" },
	properties = {
		{ id = "DefaultValue", name = "Default Value", editor = "choice", default = "", items = function(self) return self.ChoiceList end },
		{ id = "ChoiceList",   name = "Choice List",   editor = "string_list", default = false }
	},
	
	ValueEditor = "choice",
	EditorName = "Option Choice",
	Documentation = "Creates a UI entry with a dropdown that contains all listed options.",
}

function ModItemOptionChoice:GetOptionMeta()
	local meta = ModItemOption.GetOptionMeta(self)
	meta.items = { }
	for i,item in ipairs(self.ChoiceList) do
		table.insert(meta.items, { text = T(item), value = item })
	end
	return meta
end


----- ModDependency

local function GetModDependencyDescription(mod)
	return string.format("%s - %s - v %d.%d", mod.title, mod.id, mod.version_major, mod.version_minor)
end

function ModDependencyCombo(item)
	local result = { }
	local exclude = GetModFromObj(item)
	for id,mod in pairs(Mods) do
		if mod ~= exclude then
			local text = GetModDependencyDescription(mod)
			local entry = { id = id, text = text }
			table.insert(result, entry)
		end
	end
	table.sortby_field(result, "text")
	return result
end

DefineClass.ModDependency = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "id",             name = "Mod",            editor = "combo",  default = "", items = ModDependencyCombo },
		{ id = "title",          name = "Title",          editor = "text",   default = "", translate = false,
			read_only = function(dep) return dep.id ~= "" end,
			no_edit = function(dep) return dep.title == "" or dep.id == "" or Mods[dep.id] end }, --editor visible when mod is selected but is missing
		{ id = "version_major",  name = "Major Version",  editor = "number", default = 0 },
		{ id = "version_minor",  name = "Minor Version",  editor = "number", default = 0 },
		{ id = "required",       name = "Required",       editor = "bool",   default = true, help = "A non-required dependency mod will be loaded before your mod, if it is present." },
	},
	own_mod = false, --used for display purposes, assigned in CacheModDependencyGraph
}

function ModDependency:ModFits(mod_def)
	if not mod_def then return false, "no mod" end
	if self.id ~= mod_def.id then return false, "different mod" end
	if mod_def:CompareVersion(self, "ignore_revision") < 0 then return false, "incompatible" end
	return true
end
	
function ModDependency:GetEditorView()
	local mod = Mods[self.id]
	if mod then
		return GetModDependencyDescription(self) --needs to be self, so the correct version is displayed
	end
	
	return self.class
end

function ModDependency:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "id" then
		local mod = Mods[self.id]
		if mod then
			local err, list = GetModDependenciesList(mod)
			if err == "cycle" then
				ged:ShowMessage("Warning: Cycle", "This mod dependency creates a cycle (or refers to an already existing cycle)")
			end
			self.title = mod.title
			self.version_major = mod.version_major
			self.version_minor = mod.version_minor
		else
			self.title = nil
			self.version_major = nil
			self.version_minor = nil
		end
	end
end

-----

if FirstLoad then
	ModDependencyGraph = false
end

local function CollapseDependencyGraph(node, direction, root_id, all_nodes, visited, list, list_failed)
	list = list or { }
	list_failed = list_failed or { }
	visited = visited or { }
	
	if not visited[node] then
		visited[node] = true
		for i,dep in ipairs(node[direction]) do
			local dep_mod = Mods[dep.id]
			local successful = dep:ModFits(dep_mod)
			local target_list = successful and list or list_failed
			
			--avoid having two entries that have the same mod member
			local idx 
			if direction == "incoming" then
				idx = table.find(target_list, "own_mod", dep.own_mod)
			else
				idx = table.find(target_list, "id", dep.id)
			end
			if idx then
				--strive to have a required entry, instead of an optional one
				if not target_list[idx].required then
					target_list[idx] = dep
				end
			else
				--issues between other mods are not reported only if the direction is 'outgoing'
				--others do not interfere with the workings of this mod
				if direction == "outgoing" or successful or dep.id == root_id then
					table.insert(target_list, dep)
				end
			end
			
			if successful then
				local next_id = (direction == "outgoing") and dep.id or dep.own_mod.id
				CollapseDependencyGraph(all_nodes[next_id], direction, root_id, all_nodes, visited, list, list_failed)
			end
		end
	end
	
	return list, list_failed
end

function CacheModDependencyGraph()
	--'incoming' are mods that depend on this one
	--'outgoing' are mods that this one depends on
	
	local nodes = { }
	for id,mod in pairs(Mods) do
		local entry = nodes[id] or { incoming = { }, outgoing = { } }
		nodes[id] = entry
		entry.outgoing = GetModAllDependencies(mod)
		for i,dep in ipairs(entry.outgoing) do
			dep.own_mod = mod
			local dep_entry = nodes[dep.id] or { incoming = { }, outgoing = { } }
			nodes[dep.id] = dep_entry
			table.insert(dep_entry.incoming, dep)
		end
	end
	
	ModDependencyGraph = { }
	for id,mod in pairs(Mods) do
		local root_id = mod.id
		local outgoing, outgoing_failed = CollapseDependencyGraph(nodes[root_id], "outgoing", root_id, nodes)
		local incoming, incoming_failed = CollapseDependencyGraph(nodes[root_id], "incoming", root_id, nodes)
		ModDependencyGraph[id] = {
			outgoing = outgoing,
			incoming = incoming,
			outgoing_failed = outgoing_failed,
			incoming_failed = incoming_failed,
		}
	end
end

function WaitWarnAboutSkippedMods()
	local all_mods = AccountStorage and AccountStorage.LoadMods
	local skipped_mods = {}
	for _, id in ipairs(all_mods) do
		local dependency_data = ModDependencyGraph and ModDependencyGraph[id]
		if dependency_data then
			for _, dep in ipairs(dependency_data.outgoing) do
				if dep.required and not table.find(AccountStorage.LoadMods, dep.id) then
					table.insert_unique(skipped_mods, dep.own_mod.title)
				end
			end
			for _, dep in ipairs(dependency_data.outgoing_failed) do
				if dep.required then
					table.insert_unique(skipped_mods, dep.own_mod.title)
				end
			end
		end
	end
	if #skipped_mods > 0 then
		local skipped = table.concat(skipped_mods, "\n")
		WaitMessage(terminal.desktop, 
			T(824112417429, "Warning"),
			T{949870544095, "The following mods will not be loaded because of missing or incompatible mods that they require:\n\n<skipped>", skipped = Untranslated(skipped)},
			T(325411474155, "OK")
		)
	end
end

----

if not Platform.asserts then -- show mod error UI only when there are no asserts

if FirstLoad then
	ReportedMods = false
	ModsToReport = false
end

function ReportModLuaError(mod, err, stack)
	if config.DisableErrorReporting then -- TODO: create an option for that
		return
	end
	ReportedMods = ReportedMods or {}
	if ReportedMods[mod.id] then
		return
	end
	ReportedMods[mod.id] = RealTime()
	if ModsToReport then
		ModsToReport[#ModsToReport + 1] = mod
		return
	end
	ModsToReport = {mod}
	CreateRealTimeThread(function()
		local list = ModsToReport
		ModsToReport = false
		local mods = {}
		for _, mod in ipairs(list) do
			local v_major = mod.version_major or ModDef.version_major
			local v_minor = mod.version_minor or ModDef.version_minor
			local v = mod.version or ModDef.version
			local ver_str = string.format("%d.%02d-%03d", v_major or 0, v_minor or 0, v or 0)
			ModPrint("Error in mod %s (id %s, v%s) from %s", mod.title, mod.id, ver_str, mod.source)
			mods[#mods + 1] = mod.title
		end
		local mods_str = table.concat(mods, "\n")
		local err = table.concat{
			T(12646, "Mod-related problem detected in the game logic. Try disabling the mods in case of unexpected game behavior."),
			Untranslated("\n\n"),
			T(796336029093, "Mod Flagged"),
			Untranslated(": "),
			Untranslated("\n\n"),
			Untranslated(mods_str)
		}
		CreateMessageBox(false, T(6902, "Warning"), err, T(1000136, "OK"))
	end)
end

function OnMsg.ModsReloaded()
	SetSpecialLuaErrorHandling("Mods", #ModsLoaded > 0)
end

-- inform the player about a problematic mod (rough estimation based on call stack)
function OnMsg.OnLuaError(err, stack, os_paths)
	for _, mod in ipairs(ModsLoaded) do
		local path = mod.content_path
		if path then
			if os_paths then
				local os_path = ConvertToOSPath(path)
				path = io.exists(os_path) and os_path or path
			end
			if string.find_lower(err, path) or string.find_lower(stack, path) then
				ReportModLuaError(mod, err, stack)
			end
		end
	end
end

end -- not Platform.asserts

---

if not Platform.developer then
	if Platform.debug then
		OnMsg.EngineStarted = function()
			ConsoleSetEnabled(true)
		end
	end
	function OnMsg.CurrentMapChangeDone(map_slot, map)
		local dev_tools_visible = IsModEditorMap() or IsEditorActive()
		if dev_tools_visible then
			print("once", "Press Enter to execute arbitrary Lua code.\nPress F9 to clear this log")
		end
		if not Platform.debug then
			ConsoleSetEnabled(dev_tools_visible)
			local dev_interface = GetDialog(GetDevUIViewport())
			if dev_interface then
				dev_interface:SetUIVisible(dev_tools_visible)
			end
		end
	end
end

--Gossip loaded mods info
function GossipMods()
	local loadedMods = {}
	for _, mod in ipairs(ModsLoaded) do
		table.insert(loadedMods, {id = mod.id, name = mod.title, version = mod.version})
	end
	NetGossip("Mods", loadedMods)
end

OnMsg.ModsReloaded = GossipMods
OnMsg.NetConnect = GossipMods

function GetModBlacklistedReason(modId)
	return ModIdBlacklist[modId]
end

function TFormat.BlacklistedMods(deprecatedMods, bannedMods)
	local deprecatedT = T{711775436656, "The following mods are now deprecated. They have been integrated into the base game and will be automatically disabled:\n<em><u(mods_list)></em>", mods_list = deprecatedMods}
	local bannedT = T{872385252314, "The following mods have been blacklisted and automatically blocked:\n<em><u(mods_list)></em>", mods_list = bannedMods}
	if deprecatedMods and bannedMods then
		return T{942032529432, "<deprecated>\n\n<banned>", deprecated = deprecatedT, banned = bannedT}
	elseif deprecatedMods then
		return deprecatedT
	elseif bannedMods then
		return bannedT
	end
end

function CheckBlacklistedMods()
	local deprecatedMods = next(AutoDisabledModsAlertText["deprecate"]) and table.concat(AutoDisabledModsAlertText["deprecate"], "\n") or false
	local bannedMods = next(AutoDisabledModsAlertText["ban"]) and table.concat(AutoDisabledModsAlertText["ban"], "\n") or false
	if not deprecatedMods and not bannedMods then return end
	
	CreateRealTimeThread(function()
		local textT = TFormat.BlacklistedMods(deprecatedMods, bannedMods)
		WaitMessage(
			terminal.dekstop,
			T(824112417429, "Warning"),
			textT,
			T(784547514723, "Ok")
		)
		AutoDisabledModsAlertText = {}
	end)
end

OnMsg.PreGameMenuOpen = CheckBlacklistedMods


----- ModResourceDescriptor

DefineClass.ModResourceDescriptor = {
	__parents = { "PropertyObject" },
	properties = {
	},
	mod = false, -- reference to the mod which affected the described resource
}

function ModResourceDescriptor:CheckForConflict(other)
	return false
end

function ModResourceDescriptor:GetResourceTextDescription(conflict_reason)
	return ""
end


----- Mod Conflicts

function ClearModsAffectedResourcesCache()
	ModsAffectedResourcesCache = { valid = false }
end

if FirstLoad then
	ModsAffectedResourcesCache = false
	ClearModsAffectedResourcesCache()
end

-- Populate the affected resources cache using the loaded mods
function FillModsAffectedResourcesCache()
	ClearModsAffectedResourcesCache()
	
	for idx, mod in ipairs(ModsLoaded) do
		if mod.affected_resources then
			for _, res in ipairs(mod.affected_resources) do
				if not ModsAffectedResourcesCache[res.class] then
					ModsAffectedResourcesCache[res.class] = {}
				end
				table.insert(ModsAffectedResourcesCache[res.class], res)
			end
		end
	end
	
	ModsAffectedResourcesCache.valid = true
end

-- Add the given to-be-loaded mod's affected resources to the affected resources cache if they aren't already in it
function AddToModsAffectedResourcesCache(mod)
	if not mod.affected_resources then return end
	
	for _, res in ipairs(mod.affected_resources) do
		if not ModsAffectedResourcesCache[res.class] then
			ModsAffectedResourcesCache[res.class] = {}
		end
		table.insert_unique(ModsAffectedResourcesCache[res.class], res)
	end
end

-- Remove the given to-be-loaded mod's affected resources from the affected resources cache if they are in it
function RemoveFromModsAffectedResourcesCache(mod)
	if not mod.affected_resources then return end
	
	for _, res in ipairs(mod.affected_resources) do
		if ModsAffectedResourcesCache[res.class] then
			local idx = table.find(ModsAffectedResourcesCache[res.class], res)
			
			if idx then
				table.remove(ModsAffectedResourcesCache[res.class], idx)
			end
		end
	end
end

-- Get the conflicts between all loaded (and to-be-loaded) mods.
-- There's a conflict when the two mods affect the same game resource described by ModResourceDescriptors.
function GetAllLoadedModsConflicts()
	if not ModsAffectedResourcesCache or not ModsAffectedResourcesCache.valid then
		FillModsAffectedResourcesCache()
	end
	
	local conflicts = {}
	for idx, mod in ipairs(ModsLoaded) do
		local mod_conflicts = GetSingleModConflicts(mod)
		table.iappend(conflicts, mod_conflicts)
	end

	return conflicts
end

-- Get the conflicts the given mod has with other loaded (and to-be-loaded) mods.
-- There's a conflict when the two mods affect the same game resource described by ModResourceDescriptors.
function GetSingleModConflicts(mod)
	if not ModsAffectedResourcesCache or not ModsAffectedResourcesCache.valid then
		FillModsAffectedResourcesCache()
	end
	
	local conflicts = {}
	for _, res in ipairs(mod.affected_resources) do
		if ModsAffectedResourcesCache[res.class] then
		
			local resources_to_check = ModsAffectedResourcesCache[res.class] or empty_table
			for _, other_res in ipairs(resources_to_check) do
				if res ~= other_res and mod.id ~= other_res.mod.id then
					local conflict, reason = res:CheckForConflict(other_res)
					if conflict then
						local msg =  res:GetResourceTextDescription(reason)
						
						-- Check if this msg and mod pair has already been recorded
						-- This is for mods that conflict on the same resource multiple times
						local duplicate_msg = false
						for _, conf in ipairs(conflicts) do
							if conf.msg == msg and conf.mod1 == mod.id and conf.mod2 == other_res.mod.id then
								duplicate_msg = true
								break
							end
						end
						
						if not duplicate_msg then
							table.insert(conflicts, { mod1 = mod.id, mod2 = other_res.mod.id, msg = msg })
						end
					end
				end
			end

		end
	end
	
	table.sortby_field(conflicts, "mod2")
	return conflicts
end

-- Creates a formatted message about the given mod's conflicts based on the result of GetSingleModConflicts()
function GetModConflictsMessage(mod, conflicts)
	local msg = ""
	local prev_mod2 
	for _, conf in ipairs(conflicts) do
		local title2 = Mods[conf.mod2] and Mods[conf.mod2].title
		if not prev_mod2 then
			msg = string.format("<em>%s</em>:\n", title2)
			prev_mod2 = conf.mod2
		end
		
		if prev_mod2 == conf.mod2 then
			msg = string.format("%s\n - %s", msg, conf.msg)
		else
			msg = string.format("%s\n\n<em>%s</em>:\n - %s", msg, title2, conf.msg)
		end
		
		prev_mod2 = conf.mod2
	end
	
	return msg
end

function OnMsg.GameEnterEditor()
	ReloadShortcuts()
end

function OnMsg.GameExitEditor()
	ReloadShortcuts()
end

function GetModdingConfig(var)
	return table.get(LocalStorage, "Modding")
end
function GetModdingConfigValue(var)
	return table.get(LocalStorage, "Modding", var)
end
function SetModdingConfigValue(var, value)
	table.set(LocalStorage, "Modding", var, value)
	local ged = FindGedApp("ModManager")
	if ged then
		ged:Send("rfnApp", "SetActionToggled", var, value)
	end
	SaveLocalStorageDelayed(100)
end

if FirstLoad then
	ModDebugProps = {}
end

function OnMsg.ClassesBuilt()
	for i, prop_meta in ipairs(ModDef.properties) do
		if prop_meta.modid then
			table.insert(ModDebugProps, prop_meta.id)
		end
	end
end