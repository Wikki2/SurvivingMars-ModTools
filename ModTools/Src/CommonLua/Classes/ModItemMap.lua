if not config.Mods then return end

local DefaultMap = "__Empty" -- used when creating a new mod item MapDataPreset

DefineModItemPreset("MapDataPreset", {
	properties = {
		-- override Production props to not be visible for the mod item.
		{ category = "Production", id = "Author", default = false, no_edit = true },
		{ category = "Production", id = "Status", default = false, no_edit = true },
		{ category = "Production", id = "ScriptingAuthor", default = false, no_edit = true },
		{ category = "Production", id = "ScriptingStatus", default = false, no_edit = true  },
		{ category = "Production", id = "SoundsStatus", default = false, no_edit = true },
		
		-- override Compatability props to not be visible for the mod item.
		{ category = "Compatability", id = "PublishRevision", default = false, no_edit = true },
		{ category = "Compatability", id = "CreateRevisionOld", default = false, no_edit = true },
		{ category = "Compatability", id = "ForcePackOld", default = false, no_edit = true },
		
		{ category = "Mod", id = "__copy_map", default = false, editor = "buttons", buttons = {
			{ name = "Change map", func = "ModChooseMap" },
			{ name = "Save loaded map", func = "ModSaveLoadedMap", },
			{ name = "Copy loaded map", func = "ModCopyLoadedMap", },
			{ name = "Edit map", func = "EditMap", is_hidden = function(self) return IsEditorActive() end, },
			{ name = "Stop editing", func = "StopEditingMap", is_hidden = function(self) return not IsEditorActive() end, },
		}}
	},
	EditorName = "Map",
	DefModItemName = "ModItemMap",
	EditorSubmenu = "Maps",
	Documentation = "Defines a new map which can be edited (F5 - to change map; F3 - to start the map editor) and saved (Ctrl-S to save the map).",
	TestDescription = "TODO: starts a new game on the map",
	
	-- overrides
	GetSaveFolder = empty_func,
	GetSavePath = empty_func,
	SetSaveIn = empty_func,
	SaveFiles = empty_func,
	GetSaveIn = ModItemPreset.GetSaveIn
})

function ModItemMapDataPreset:GetSaveFolder(save_in)
	return self.mod and string.format("%sMaps/%s/", self.mod:GetModContentPath(), self:GetMapName()) or ""
end

function ModItemMapDataPreset:GetMapName()
	return self.id
end

function ModItemMapDataPreset:CanSaveMap()
	return not self.mod:IsPacked(), "Only unpacked mods can save maps"
end

function ModItemMapDataPreset:GatherPropertiesBlacklisted(blacklist)
	table.iappend(blacklist, { "Author", "Status", "ScriptingAuthor", "ScriptingStatus", "SoundsStatus", "PublishRevision", "CreateRevisionOld", "ForcePackOld" })
end

function ModItemMapDataPreset:ModChooseMap(root, prop_id, ged)
	if ChangingMap then return end
	XEditorChooseAndChangeMap()
end

function ModItemMapDataPreset:ModSaveLoadedMap(root, prop_id, ged)
	if ChangingMap then return end
	XEditorSaveMap()
end

function ModItemMapDataPreset:ModCopyLoadedMap(root, prop_id, ged)
	if not CurrentMap or ChangingMap then return end
	self:CopyRelatedFiles(CurrentMap.name, ged, "ask")
end

function ModItemMapDataPreset:EditMap(root, prop_id, ged)
	if ChangingMap then return end
	CreateRealTimeThread(function()
		if CurrentMap and CurrentMap.name ~= self.id then 
			ChangeMap(self.id)
		end
		EditorActivate()
		ObjModified(self)
	end)
end

function ModItemMapDataPreset:StopEditingMap(root, prop_id, ged)
	if ChangingMap then return end
	EditorDeactivate()
	ObjModified(self)
end

function ModItemMapDataPreset:CopyRelatedFiles(map_to_copy, ged, ask)
	if ask then
		local res = ged:WaitQuestion("Copy map data", string.format("Are you sure you want to copy the map data of '%s'?", map_to_copy))
		if res ~= "ok" then return end
	end
	
	local map_to_copy_preset = map_to_copy and MapData[map_to_copy]
	if not map_to_copy_preset then
		assert(map_to_copy_preset, "Cannot find map data to copy from.")
		return
	end

	local map_to_copy_folder = map_to_copy_preset:GetSaveFolder()
	if not map_to_copy_folder then
		assert(map_to_copy_folder, "Cannot find folder of the map to copy from.")
		return
	end
	
	local folder_path = self:GetSaveFolder()
	if map_to_copy_folder == folder_path then
		ged:ShowMessage("Message", "Trying to copy from self.")
		return
	end
	
	if not io.exists(folder_path) then
		AsyncCreatePath(folder_path)
	end
	
	-- delete old files of in the folder of the mod item map
	local err, old_map_files = AsyncListFiles(folder_path, "*", "recursive")
	if not err then
		for _, map_file in ipairs(old_map_files) do
			AsyncDeletePath(ConvertToOSPath(map_file))
		end
	end
	
	-- copy map data properties
	self.__copy_group = map_to_copy_preset.group
	self.__copy = map_to_copy_preset.id
	ModItemPreset.CopyPreset(self)
	
	-- copy files
	local err, map_files = AsyncListFiles(map_to_copy_folder)
	if err then
		ged:ShowMessage("Message", "Unable to copy the files associated with the map data preset.")
		return
	end
	
	for _, map_file in ipairs(map_files) do
		local dir, file, ext = SplitPath(map_file)
		if file ~= "mapdata" then -- mapdata is a moditem, no need to copy the file
			err = AsyncCopyFile(map_file, folder_path .. file .. ext, "raw")
			if err then
				ModLog("Failed to copy file: %s. Reason: %s", map_file, err)
			end
		end
	end
	
	-- reload map if it is the current map
	if CurrentMap and CurrentMap.name == self.id then
		CreateRealTimeThread(function()
			ChangeMap(self.id)
		end)
	end
	
	return true
end

function ModItemMapDataPreset:CopyPreset(ged)
	CreateRealTimeThread(function()
		local ok = self:CopyRelatedFiles(self.__copy, ged, "ask")
		if not ok then
			self.__copy = nil
			self.__copy_group = nil
			ObjModified(self)
		end
	end)
end

function ModItemMapDataPreset:OnEditorNew(parent, ged, is_paste)
	if not is_paste then
		self:CopyRelatedFiles(DefaultMap, ged)
	end
end

function ModItemMapDataPreset:OnEditorDelete(parent, ged)
	if CurrentMap and self:GetMapName() == CurrentMap.name then
		if not editor.IsModdingEditor() then
			DelayedCall(CurrentMap, 0, WaitLoadModEditorMap)
			EditorDeactivate()
		else
			editor.StopModdingEditor("return to mod map")
		end
	end
	self:DeleteMapFolder()
end

function ModItemMapDataPreset:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "Id" then
		local old_folder_path = string.format("%sMaps/%s/", self.mod:GetModContentPath(), old_value)
		AsyncFileRename(old_folder_path, self:GetSaveFolder())
	end
end

function ModItemMapDataPreset:DeleteMapFolder()
	local folder = self:GetSaveFolder()
	AsyncDeletePath(folder)
end

AppendClass.ModItemMapDataPreset = {
	__parents = { "ModItemUsingFiles" },
}

function ModItemMapDataPreset:__toluacode(...)
	if GedSerializeInProgress then
		self.CopyFiles = self:GetFilesContents()
	end
	local code = Preset.__toluacode(self, ...)
	self.CopyFiles = nil
	return code
end

function ModItemMapDataPreset:GetFilesList()
	local path = self:GetSaveFolder()
	local files_list = io.listfiles(path, "*")
	return files_list
end

function ModItemMapDataPreset:GetFilesContents()
	local files = ModItemUsingFiles.GetFilesContents(self)
	files["prev_dest_folder"] = self:GetSaveFolder()
	return files
end

function ModItemMapDataPreset:ResolvePasteFilesConflicts(ged)
	local new_dest_folder = self:GetSaveFolder()
	for _, copy_file in ipairs(self.CopyFiles) do
		copy_file.filename = copy_file.filename:gsub(self.CopyFiles.prev_dest_folder, new_dest_folder)
	end
end

function ModItemMapDataPreset:GetEditorMessage()
	return string.format("Saved in mod: %s", Literal(self.mod.title)) -- appears in editor's status bar
end

-- mount all maps if in debug mode to enable the correct copy of their files from mod items.
function OnMsg.LoadAllMapData()
	if IsFSUnpacked() and Libs.DevToolsPublic then return end
	
	for map, data in sorted_pairs(MapData) do
		if not IsKindOf(data, "ModItem") then
			MountMap(map)
		end
	end	
end

function ModItemMapDataPreset:OnItemDoubleClicked(item)
	self:EditMap()
end