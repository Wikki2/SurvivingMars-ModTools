--[==[

DLC OS-specific files have the following structure:
 
DLC content is:
 |- autorun.lua
 |- revisions.lua
 |- Lua.fpk (if containing newer version of Lua, causes reload) 
 |- Data.fkp (if containing newer version of Data)
 |- Data/... (additional data)
 |- Maps/...
 |- ...

The Autorun returns a table with a description of the dlc:
return {
	name = "Colossus",
	display_name = T{"Colossus"}, -- optional, must be a T with an id if present
	pre_load = function() end,
	post_load = function() end,
	required_lua_revision = 12345, -- skip loading this DLC below this revision
}


DLC mount steps:

1. Enumerate and mount OS-specific DLC packs (validating them on steam/pc)
	-- result is a list of folders containing autorun.lua files
	
2. Execute autorun.lua and revisions.lua;
	
3. Check required_lua_revision and call dlc:pre_load() for each dlc that passes the check

4. If necessary reload localization, lua and data from the lasest packs (it can update the follow up Dlc load steps)

5. If necessary reload the latest Dlc assets
	-- reload entities
	-- reload BinAssets
	-- reload sounds
	-- reload music

6. Call the dlc:post_load() for each dlc
]==]

if FirstLoad then
	-- "" and false are "no dlc" values for the missions and achievements systems respectively
	g_AvailableDlc = {} -- [dlc name] = true ; DLC code is expected to properly init this!
	g_DlcDisplayNames = {} -- [dlc name] = "translated string"
	DlcFolders = false
	DlcDefinitions = false
	DlcListReady = false
	DataLoaded = false
end

if FirstLoad and Platform.playstation then
	local err, list = AsyncPlayStationAddcontList(0)
	g_AddcontStatus = {}
	if not err then
		for _, addcont in ipairs(list) do
			g_AddcontStatus[addcont.label] = addcont.status
		end
	end
end
	
dlc_print = CreatePrint{
	--"dlc" 
}

--[[@@@
Returns if the player has a specific DLC installed.
@function bool IsDlcAvailable(string dlc)
@param dlc - The ID of a DLC.
@result bool - If the DLC is available and loaded.
]]
function IsDlcAvailable(dlc)
	assert(DlcListReady)
	return (dlc or "") == "" or g_AvailableDlc[dlc]
end

function IsDlcOwned(dlc)
end

function DLCPath(dlc)
	if not dlc or dlc == "" then return "" end
	return "DLC/" .. dlc
end

-- Use, for example, for marking savegames. In all other cases use IsDlcAvailable
function GetAvailableDlcList()
	assert(DlcListReady)
	return table.keys(g_AvailableDlc, true)
end

function GetDeveloperDlcs()
	local dlcs = Platform.developer and IsFSUnpacked() and io.listfiles("svnProject/Dlc/", "*", "folders") or empty_table
	for i, folder in ipairs(dlcs) do
		dlcs[i] = string.gsub(folder, "svnProject/Dlc/", "")
	end
	table.sort(dlcs)
	return dlcs
end

DbgAllDlcs = false
DbgAreDlcsMissing = return_true
DbgIgnoreMissingDlcs = rawget(_G, "DbgIgnoreMissingDlcs") or {}

if Platform.developer and IsFSUnpacked() then
	DbgAllDlcs = GetDeveloperDlcs()
	function DbgAreDlcsMissing()
		assert(DlcListReady)
		for _, dlc in ipairs(DbgAllDlcs) do
			if not DbgIgnoreMissingDlcs[dlc] and not g_AvailableDlc[dlc] then
				return dlc
			end
		end
	end
end

-- Helper function for tying a savegame to a set of required DLCs
--	metadata = FillDlcMetadata(metadata, dlcs)
function FillDlcMetadata(metadata, dlcs)
	metadata = metadata or {}
	dlcs = dlcs or GetAvailableDlcList()
	local t = {}
	for _, dlc in ipairs(dlcs) do
		t[#t+1] = {id = dlc, name = g_DlcDisplayNames[dlc] or dlc}
	end
	metadata.dlcs = t
	return metadata
end

-- Step 1. Enumerate and mount DLCs

function DlcMountPlatform(folders)
end

function DlcMount()
	local folders = {}
	if Platform.demo then
		dlc_print("DlcMount: no Dlcs in demo")
		return nil, folders
	end
	local err = DlcMountPlatform(folders)
	local _err = DlcMountEmbeded(folders)
	err = err or _err
	dlc_print("DlcMount folders: ", err, folders)
	return err, folders
end

function DlcMountEmbeded(folders)
	if not DlcFolders then -- Load the embedded DLCs only once
		if Platform.developer and IsFSUnpacked() then
			local dev_list = Platform.developer and IsFSUnpacked() and io.listfiles("svnProject/Dlc/", "*", "folders") or empty_table
			for _, folder in ipairs(dev_list) do
				local dlc = string.gsub(folder, "svnProject/Dlc/", "")
				if not (LocalStorage.DisableDLC and LocalStorage.DisableDLC[dlc]) then
					folders[#folders + 1] = folder
				end
			end
		else
			local files = io.listfiles("AppData/DLC/", "*.fpk", "non recursive") or {}
			table.iappend(files, io.listfiles("DLC/", "*.fpk", "non recursive"))
			if Platform.linux then
				table.iappend(files, io.listfiles("dlc/", "*.fpk", "non recursive"))
			end
			if Platform.pgo_train then
				table.iappend(files, io.listfiles("../win32-dlc", "*.fpk", "non recursive"))
			end
			dlc_print("Dlc os packs: ", files)
			for i=1,#files do
				local folder = "Dlc" .. tostring(#folders+1)
				local err = MountPack(folder, files[i])
				if not err then
					folders[#folders + 1] = folder
				end
			end	
		end
	end
end

-- 2. Execute autorun.lua and revisions.lua
function DlcAutoruns(folders)
	dlc_print("Dlc Autoruns")
	local dlcs = {}
	
	-- dlc.folder points to the autorun mount
	for i = 1, #folders do
		local folder = folders[i]
		local dlc = dofile(folder .. "/autorun.lua")
		if type(dlc) == "function" then
			dlc = dlc(folder)
		end
		if type(dlc) == "table" then
			dlc_print("Autorun executed for", dlc.name)
			dlc.folder = folder
			if Platform.developer and folder:starts_with("svnProject/Dlc") then
				dlc.lua_revision, dlc.assets_revision = LuaRevision, AssetsRevision
			else
				dlc.lua_revision, dlc.assets_revision = dofile(folder .. "/revisions.lua")
			end
			table.insert(dlcs, dlc)
			DebugPrint(string.format("DLC %s loaded, lua revision %d, assets revision %d\n", tostring(dlc.name), dlc.lua_revision or 0, dlc.assets_revision or 0))
		else
			print("Autorun failed:", folder)
		end
	end
	return dlcs
end

-- 3. Call the dlc:pre_load() to all dlcs. Let a DLC decide that it doesn't want to be installed
function DlcPreLoad(dlcs)
	local revision
	for i = #dlcs, 1, -1 do
		local required_lua_revision = dlcs[i].required_lua_revision
		if required_lua_revision and required_lua_revision <= LuaRevision then
			required_lua_revision = nil -- the required revision is lower, ignore condition
		end
		revision = Max(revision, required_lua_revision)
		local pre_load = dlcs[i].pre_load or empty_func
		if required_lua_revision or pre_load(dlcs[i]) == "remove" then
			dlc_print("Dlc removed:", dlcs[i].name, required_lua_revision or "")
			table.remove_value(DlcFolders, dlcs[i].folder)
			table.remove(dlcs, i)
		end
	end
	DlcListReady = true
	for _, dlc in ipairs(dlcs) do
		local name = dlc.name or ""
		if name ~= "" then
			g_AvailableDlc[name] = true
		end
	end
	return revision
end

function GetDlcRequiresTitleUpdateMessage()
	local id = TGetID(MessageText.DlcRequiresUpdate)
	if id and TranslationTable[id] then
		return TranslationTable[id]
	end
	
	-- fallback
	local language, strMessage = GetLanguage(), nil
	if     language == "French" then
		strMessage = "Certains contenus téléchargeables nécessitent l'installation d'une mise à jour du jeu pour fonctionner."
	elseif language == "Italian" then
		strMessage = "Alcuni contenuti scaricabili richiedono un aggiornamento del titolo per essere utilizzati."
	elseif language == "German" then
		strMessage = "Bei einigen Inhalten zum Herunterladen ist ein Update notwendig, damit sie funktionieren."
	elseif language == "Spanish" or language == "Latam" then
		strMessage = "Ciertos contenidos descargables requieren una actualización para funcionar."
	elseif language == "Polish" then
		strMessage = "Część zawartości do pobrania wymaga aktualizacji gry."
	elseif language == "Russian" then
		strMessage = "Загружаемый контент требует обновления игры."
	else
		strMessage = "Some downloadable content requires a title update in order to work."
	end
	return strMessage
end


local function find(dlcs, path, rev, rev_name)
	local found
	for i = #dlcs, 1, -1 do
		local dlc = dlcs[i]
		if dlc[rev_name] > rev and io.exists(dlc.folder .. path) then
			rev = dlc[rev_name]
			found = dlc
		end
	end
	if found then
		return found.folder .. path, found
	end
end

-- 4. If necessary reload localization, lua and data from the lasest packs (it can update the follow up Dlc load steps)
function DlcReloadLua(dlcs, late_dlc_reload)
	local lang_reload
	local reload = late_dlc_reload
	
	-- mount latest localization
	local lang_pack = find(dlcs, "/Local/" .. GetLanguage() .. ".fpk", LuaRevision, "lua_revision")
	if lang_pack then
		dlc_print(" - localization:", lang_pack)
		MountPack("", lang_pack, "", "CurrentLanguage")
		lang_reload = true
	end
	
	-- English language for e.g. the Mod Editor on PC
	if config.GedLanguageEnglish then
		local engl_pack = find(dlcs, "/Local/English.fpk", LuaRevision, "lua_revision")
		if engl_pack then
			MountPack("", engl_pack, "", "EnglishLanguage")
		end
	end
	
	-- reload entities
	local binassets_path = "/BinAssets.fpk"
	local binassets_pack = find(dlcs, binassets_path, AssetsRevision, "assets_revision")
	if binassets_pack then
		dlc_print(" - BinAssets:", binassets_pack)
		UnmountByPath("BinAssets")
		local err = MountPack("BinAssets", binassets_pack)
		dlc_print(" - BinAssets:", binassets_pack, "ERROR", err)
		ReloadEntities("BinAssets/entities.dat")
		ReloadTextureHeaders()
		reload = true
	end
	
	-- reload Lua
	if late_dlc_reload then -- clean the global tables to prevent duplication
		Presets = {}
		ClassDescendants("Preset", function(name, class)
			if class.GlobalMap then
				_G[class.GlobalMap] = {}
			end
		end)
	end
	
	local lua_pack, dlc = find(dlcs, "/Lua.fpk", LuaRevision, "lua_revision")
	if lua_pack then
		dlc_print(" - lua:", dlc.folder .. "/Lua.fpk")
		assert(not config.RunUnpacked)
		UnmountByLabel("Lua")
		LuaPackfile = lua_pack
		reload = true
	end
	local data_pack, dlc = find(dlcs, "/Data.fpk", LuaRevision, "lua_revision")
	if data_pack then
		assert(io.exists(dlc.folder .. "/Data.fpk"))
		UnmountByLabel("Data")
		DataPackfile = data_pack
	end
	for i = 1, #dlcs do
		if io.exists(dlcs[i].folder .. "/Code/") then
			reload = true
			break
		end
	end

	reload = reload or config.Mods and next(ModsLoaded)
	if reload then
		ReloadLua(true)
	end
	
	if lang_reload and not reload then
		LoadTranslationTables()
	end
end

function DlcMountVoices(dlcs, skip_sort)
	UnmountByLabel("DlcVoices")
	if not dlcs then return end
	-- Mount all available voices packs in the multi (order by assets revision in case we want to fix a voice from one DLC from a later one)
	local sorted_dlcs
	if not skip_sort then
		sorted_dlcs = table.copy(dlcs)
		table.stable_sort(sorted_dlcs, function (a, b) return a.assets_revision < b.assets_revision end)
	end
	for i, dlc in ipairs(sorted_dlcs or dlcs) do
		local voice_pack = string.format("%s/Local/Voices/%s.fpk", dlc.folder, GetVoiceLanguage())
		if MountPack("CurrentLanguage/Voices", voice_pack, "seethrough,label:DlcVoices") then
			dlc_print(" - localization voice: ", voice_pack)
		end
	end
end

function DlcMountMapPacks(dlcs)
	for _, dlc in ipairs(dlcs) do
		for _, map_pack in ipairs(io.listfiles(dlc.folder .. "/Maps", "*.fpk")) do
			local map_name = string.match(map_pack, ".*/Maps/([^/]*).fpk")
			if map_name then
				MapPackfile[map_name] = map_pack
			end
		end
	end
end

function DlcMountFolder(dlc, folder)
	local path = dlc.folder .. "/" .. folder
	if io.exists(path) then
		local err = MountFolder(folder, path, "seethrough")
		dlc_print(" - " .. folder .. ":", path, err and "ERROR" or "", err or "")
		return not err
	end
end

function DlcMountNonEntityTextures(dlcs)
	local asset_path = find(dlcs, "/AdditionalNETextures.fpk", AssetsRevision, "assets_revision")
	if asset_path then
		UnmountByLabel("AdditionalNETextures")
		local err = MountPack("", asset_path, "priority:high,seethrough,label:AdditionalNETextures")
		dlc_print(" - non-entity textures:", asset_path, "ERROR", err)
	end
end

function DlcMountAdditionalEntityTextures(dlcs)
	local asset_path = find(dlcs, "/AdditionalTextures.fpk", AssetsRevision, "assets_revision")
	if asset_path then
		UnmountByLabel("AdditionalTextures")
		local err = MountPack("", asset_path, "priority:high,seethrough,label:AdditionalTextures")
		dlc_print(" - entity textures:", asset_path, "ERROR", err)
	end
end

function DlcReloadShaders(dlcs)	
	local asset_path, dlc = find(dlcs, "/ShaderCache" .. config.GraphicsApi .. ".fpk", AssetsRevision, "assets_revision")
	if asset_path then
		dlc_print(" - ShaderCache:", asset_path)
		UnmountByPath("ShaderCache")
		MountPack("ShaderCache", asset_path, "seethrough,in_mem,priority:high")
		-- NOTE: new shader cache will be reloaded not on start up(main menu) but on next map/savegame load
		hr.ForceShaderCacheReload = true
	end
end

function DlcMountMisc(dlcs)
	UnmountByLabel("DlcMisc")
	for _, dlc in ipairs(dlcs) do
		local path = dlc.folder .. "/Misc/"
		if io.exists(path) then
			local err = MountFolder("Misc/", path, "seethrough,label:DlcMisc")
			dlc_print(" - DlcMisc:", path, err and "ERROR", err)
		end
	end
end

-- 5. If necessary reload the latest Dlc assets
function DlcReloadAssets(dlcs)
	dlcs = table.copy(dlcs)
	table.stable_sort(dlcs, function (a, b) return a.assets_revision < b.assets_revision end)
	
	-- mount map packs found in Maps/
	DlcMountMapPacks(dlcs)

	-- mount the most recent additional non-entity textures
	DlcMountNonEntityTextures(dlcs)
	-- mount the most recent additional entity textures
	DlcMountAdditionalEntityTextures(dlcs)
	
	-- mount assets from each DLC
	UnmountByLabel("DlcMisc")
	for i, dlc in ipairs(dlcs) do
		for _, folder in ipairs{ 
			"Meshes", "Animations", "Skeletons", "Materials", 
			"BinAssets", "Textures", "Sounds", "UI", 
			"Movies", "Misc", "Fallbacks" } do
			DlcMountFolder(dlc, folder)
		end
		-- mount the dlc music to the default playlist
		if DlcMountFolder(dlc, "Music") then
			Playlists[dlc.name] = PlaylistCreate("Music/" .. dlc.name)
		end
	end

	--common assets should be processed before the rest
	UnmountByLabel("CommonAssets")
	MountPack("", "Packs/CommonAssets.fpk", "seethrough,label:CommonAssets")
	
	-- find latest shaders
	DlcReloadShaders(dlcs)
	
	-- mount voices
	DlcMountVoices(dlcs, true)
end

-- 6. Call the dlc.post_load() for each dlc
function DlcPostLoad(dlcs)
	for _, dlc in ipairs(dlcs) do
		if dlc.post_load then dlc:post_load() end
	end
end

function DlcErrorHandler(err)
	print("DlcErrorHandler", err, GetStack())
end

function WaitInitialDlcLoad() -- does nothing on reloads (like what happens on Xbox)
	if not DlcFolders then
		WaitMsg("DlcsLoaded")
	end
end

function LoadDlcs(force_reload)
	if Platform.developer and (LuaRevision == 0 or AssetsRevision == 0) then
		for i=1, 50 do
			Sleep(50)
			if LuaRevision ~= 0 and AssetsRevision ~= 0 then break end
		end
		if LuaRevision == 0 or AssetsRevision == 0 then
			print("Couldn't get LuaRevision or AssetsRevision, DLC loading may be off")
		end
	end

	if DlcFolders and not force_reload then
		return
	end
	
	if force_reload then
		DlcFolders = false
	end
	
	if Platform.appstore then
		local err = CopyDownloadedDLCs()
		if err then
			print("Failed to copy downloaded DLCs", err)
		end
	end
	
	LoadingScreenOpen("idDlcLoading", "dlc loading", T(808151841545, "Checking for downloadable content... Please wait."))
	
	-- 1. Mount DLC packs
	local bCorrupt = false
	local err, folders = DlcMount()
	if err == "File is corrupt" then
		bCorrupt = true
		err = false
	end
	
	if err then 
		DlcErrorHandler(err)
	end
	
	local dlcs = DlcAutoruns(folders)
	table.stable_sort(dlcs, function (a, b) return a.lua_revision < b.lua_revision end)

	UnmountByLabel("Dlc")
	local seen_dlcs = {}
	for i, dlc in ripairs(dlcs) do
		if seen_dlcs[dlc.name] then
			table.remove(dlcs, i)
		else
			seen_dlcs[dlc.name] = true
			dlc.title = dlc.title or dlc.display_name and _InternalTranslate(dlc.display_name) or dlc.name
			if not dlc.folder:starts_with("svnProject/Dlc/") then
				local org_folder = dlc.folder
				dlc.folder = "Dlc/" .. dlc.name
				MountFolder(dlc.folder, org_folder, "priority:high,label:Dlc")
			end
		end
	end
	DlcFolders = table.map(dlcs, "folder")
	DlcDefinitions = table.copy(dlcs)

	local bRevision = DlcPreLoad(dlcs)
	dlc_print("Dlc tables after preload:\n", table.map(dlcs, "name"))
	
	if config.Mods then
		-- load mod items in the same loading screen
		ModsReloadDefs()
		ModsReloadItems(nil, nil, true)
	end

	DlcReloadLua(dlcs, force_reload)
	DlcReloadAssets(dlcs)


	local metaCheck = const.PrecacheDontCheck
	if Platform.test then
		metaCheck = Platform.pc and const.PrecacheCheckUpToDate or const.PrecacheCheckExists
	end
	for _, dlc in ipairs(dlcs) do
		ResourceManager.LoadPrecacheMetadata("BinAssets/resources-" .. dlc.name .. ".meta", metaCheck)
	end
	
	DlcPostLoad(dlcs)
	
	-- Collect and translate the DLC display names. 
	--	We are just after the step that would reload the localization, so this would handle the case
	--		where a DLC display name is translated in the new DLC-provided localization
	local dlc_names = GetAvailableDlcList()
	for i=1, #dlc_names do
		local dlc_metadata = table.find_value(dlcs, "name", dlc_names[i])
		assert(dlc_metadata)
		local display_name = dlc_metadata.display_name
		if display_name then
			if not IsT(display_name) or not TGetID(display_name) then
				print("DLC", dlc_names[i], "display_name must be a localized T!")
			end
			display_name = _InternalTranslate(display_name)
			assert(type(display_name)=="string")
			g_DlcDisplayNames[ dlc_names[i] ] = display_name
		end
	end
	
	local dlc_names = GetAvailableDlcList()
	if next(dlc_names) then
		local infos = {}
		for i=1, #dlc_names do
			local dlcname = dlc_names[i]
			infos[i] = string.format("%s(%s)", dlcname, g_DlcDisplayNames[dlcname] or "")
		end
		DebugPrint("Available DLCs:", table.concat(infos, ","), "\n")
	end
	Msg("DlcsLoaded")

	LoadData(dlcs)

	if config.Mods and next(ModsLoaded) then
		ContinueModsReloadItems()
	end

	-- the mod creation (available on PC only) needs the sources to be able to copy functions
	local code_editing = Platform.developer or config.Mods and Platform.pc
	if not code_editing then
		UnmountByLabel("Lua") 
		UnmountByLabel("Data")
	end

	-- Messages should be shown after LoadData(), as there are UI presets that need to be present
	local interactive = not (Platform.developer and config.DebugIgnoreErrors)
	if interactive then
		if bCorrupt then
			WaitMessage(GetLoadingScreenDialog() or terminal.desktop, "", T(619878690503, --[[error_message]] "A downloadable content file appears to be damaged and cannot be loaded. Please delete it from the Memory section of the Dashboard and download it again."), nil, terminal.desktop)
		end
		if bRevision then
			local message = Untranslated(GetDlcRequiresTitleUpdateMessage())
			WaitMessage(GetLoadingScreenDialog() or terminal.desktop, "", message)
		end
	end
	
	if force_reload then
		ForceReloadBinAssets()
		LoadBinAssets("")
	end

	LoadingScreenClose("idDlcLoading", "dlc loading")
	UIL.Invalidate()
end

function LoadData(dlcs)
	PauseInfiniteLoopDetection("LoadData")
	collectgarbage("collect")
	collectgarbage("stop")

	Msg("DataLoading")
	MsgClear("DataLoading")

	LoadPresetFiles("CommonLua/Data")
	LoadPresetFolders("CommonLua/Data")
	ForEachLib("Data", function (lib, path)
		assert(io.exists(path .. "/__load.lua"), "Create and add to SVN an empty Data/__load.lua")
		LoadPresetFiles(path)
		LoadPresetFolders(path)
	end)
	LoadPresetFolder("Data")
	
	for _, dlc in ipairs(dlcs) do
		LoadPresetFolder(dlc.folder .. "/Presets")
	end
	Msg("DataPreprocess")
	MsgClear("DataPreprocess")
	Msg("DataPostprocess")
	MsgClear("DataPostprocess")
	Msg("DataLoaded")
	MsgClear("DataLoaded")
	DataLoaded = true
	
	local mem = collectgarbage("count")
	collectgarbage("collect")
	collectgarbage("restart")
	-- printf("Load Data mem %dk, peak %dk", collectgarbage("count"), mem)
	ResumeInfiniteLoopDetection("LoadData")
end

function WaitDataLoaded()
	if not DataLoaded then
		WaitMsg("DataLoaded")
	end
end

---- DataChanged is posted after any data changes
local NotifyDataChanged
local function PostDataChanged()
	local changed = NotifyDataChanged ~= "all" and NotifyDataChanged
	NotifyDataChanged = false
	Msg("DataChanged", changed)
	assert(not NotifyDataChanged)
end
function OnDataChanged(class)
	if not NotifyDataChanged then
		NotifyDataChanged = class and {} or "all"
		CreateRealTimeThread(PostDataChanged)
	end
	if class and NotifyDataChanged ~= "all" and not NotifyDataChanged[class] then
		ExtractDataClasses(class, NotifyDataChanged)
	end
end
function ExtractDataClasses(class, results)
	local classes = g_Classes
	local ancestors = classes[class].__ancestors
	if ancestors.Preset then
		results = results or {}
		results[class] = true
		for ancestor in pairs(ancestors) do
			if classes[ancestor].__ancestors.Preset then
				results[ancestor] = true
			end
		end
	end
	return results
end
function WaitDataChanged()
	while NotifyDataChanged do
		WaitMsg("DataChanged", 100)
	end
end

function OnMsg.DataLoaded()
	OnDataChanged()
end
function OnMsg.DataReloadDone()
	OnDataChanged()
end
function OnMsg.ModsReloaded(has_data)
	if has_data then
		OnDataChanged()
	end
end
function OnMsg.PresetSave(class)
	OnDataChanged(class)
end

----

function OnMsg.BugReportStart(print_func)
	if Platform.ged then return end
	local list = GetAvailableDlcList()
	table.sort(list)
	print_func("Dlcs: " .. table.concat(list, ", "))
end

function DlcComboItems(additional_item)
	local items = {{ text = "", value = ""}}
	for _, def in ipairs(DlcDefinitions) do
		if not def.deprecated then
			local name, title = def.name, def.title
			if name ~= title then
				title = name .. " (" .. title .. ")"
			end
			items[#items + 1] = {text = title, value = name}
		end
	end
	if additional_item then
		table.insert(items, 2, additional_item)
	end
	return items
end

function DlcCombo(additional_item)
	return function()
		return DlcComboItems(additional_item)
	end
end

function RedownloadContent(list, progress)
	if not NetIsConnected() then return "disconnected" end
	progress(0)
	AsyncCreatePath("AppData/DLC")
	AsyncCreatePath("AppData/DownloadedDLC")
	for i = 1, #list do
		local dlc_name = list[i]
		local name = dlc_name .. ".fpk"
		local download_file = string.format("AppData/DownloadedDLC/%s.download", dlc_name)
		local dlc_file = string.format("AppData/DLC/%s.fpk", dlc_name)
		local err, def = NetCall("rfnGetContentDef", name)
		if not err and def then
			local err, local_def = CreateContentDef(download_file, def.chunk_size)
			if err == "Path Not Found" or err == "File Not Found" then
				err, local_def = CreateContentDef(dlc_file, def.chunk_size)
			end
			if local_def then local_def.name = name end
			local start_progress = 100 * (i - 1) / #list
			local file_progress = 100 * i / #list - start_progress
			start_progress = start_progress + file_progress / 10
			progress(start_progress)
			err = NetDownloadContent(download_file, def, 
				function (x, y) 
					progress(start_progress + MulDivRound(file_progress * 9 / 10, x, y))
				end, 
				local_def)
			if not err then
				local downloaded_dlc_file = string.format("AppData/DownloadedDLC/%s.fpk", dlc_name)
				os.remove(downloaded_dlc_file)
				os.rename(download_file, downloaded_dlc_file)
			end
		end
		progress(100 * i / #list)
	end
end

function CopyDownloadedDLCs()
	AsyncCreatePath("AppData/DLC")
	AsyncCreatePath("AppData/DownloadedDLC")
	local err, new_dlcs = AsyncListFiles("AppData/DownloadedDLC", "*.fpk", "relative")
	if err then return err end
	for i = 1, #new_dlcs do
		local src = "AppData/DownloadedDLC/" .. new_dlcs[i]
		if not AsyncCopyFile(src, "AppData/DLC/" .. new_dlcs[i], "raw") then
			AsyncFileDelete(src)
		end
	end
end

function DlcsLoadCode()
	for i = 1, #DlcFolders do
		dofolder(DlcFolders[i] .. "/Code/")
	end
end

function ReloadDevDlcs()
	CreateRealTimeThread(function()
		OpenPreGameMainMenu()
		DlcFolders = false
		assert(DlcListReady)
		for dlc in pairs(LocalStorage.DisableDLC) do
			g_AvailableDlc[dlc] = nil
		end
		SaveLocalStorage()
		ClassDescendants("Preset", function(name, preset, Presets)
			--purge presets, which are saved in Data, we are reloading it
			if preset:GetSaveFolder() == "Data" then
				if preset.GlobalMap then
					_G[preset.GlobalMap] = {}
				end
				Presets[preset.PresetClass or name] = {}
			end
		end, Presets)
		LoadDlcs("force reload")
	end)
end

function SetAllDevDlcs(enable)
	local disabled  = not enable
	LocalStorage.DisableDLC = LocalStorage.DisableDLC or {}
	for _, file in ipairs(io.listfiles("svnProject/Dlc/", "*", "folders")) do
		local dlc = string.gsub(file, "svnProject/Dlc/", "")
		if (LocalStorage.DisableDLC[dlc] or false) ~= disabled then
			LocalStorage.DisableDLC[dlc] = disabled
			DelayedCall(nil, 0, ReloadDevDlcs)
		end
	end
end

function SaveDLCOwnershipDataToDisk(data, file_path)
	local machine_id = GetMachineID()
	if (machine_id or "") ~= "" then -- don't save to disk without machine id
		data.machine_id = machine_id
		--encrypt data and machine id and save to disk
		SaveLuaTableToDisk(data, file_path, g_encryption_key)
	end
end

function LoadDLCOwnershipDataFromDisk(file_path)
	if io.exists(file_path) then
		--decrypt the file
		local data, err = LoadLuaTableFromDisk(file_path, nil, g_encryption_key)
		if not err then
			if data and (data.machine_id or "") == GetMachineID() then -- check against current machine id
				data.machine_id = nil -- remove the machine_id from the data, no need for it
				return data
			end
		end
	end
	return {}
end
