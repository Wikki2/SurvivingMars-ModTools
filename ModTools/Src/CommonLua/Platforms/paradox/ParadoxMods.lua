if not config.Mods then return end

if Platform.ps4 or Platform.ged then
	return
end

local mods_print = CreatePrint{
	"PdxSDKMods",
	format = "printf",
	output = DebugPrint,
}

function PDX_PrepareForUpload(ged_socket, mod, params)
	local function prepare_failed(err)
		local prefix = Untranslated("Upload failed:\n\n")
		err = err ~= "" and Untranslated(err) or Untranslated("Unknown error")
		return false, prefix .. err
	end

	if not g_Pdx or not g_Pdx.account then
		return prepare_failed("Not logged into Paradox account.")
	end
	
	if mod.title == "" then
		local prop_meta = mod:GetPropertyMetadata("title")
		return prepare_failed(Untranslated{"Missing mod <style GedHighlight><name></style>.", prop_meta})
	end
	
	if mod.short_description == "" then
		local prop_meta = mod:GetPropertyMetadata("short_description")
		return prepare_failed(Untranslated{"Missing mod <style GedHighlight><name></style>.", prop_meta})
	end
	
	if mod.description == "" then
		local prop_meta = mod:GetPropertyMetadata("description")
		return prepare_failed(Untranslated{"Missing mod <style GedHighlight><name></style>.", prop_meta})
	end
	
	if mod.image == "" then
		local prop_meta = mod:GetPropertyMetadata("image")
		return prepare_failed(Untranslated{"Missing mod <style GedHighlight><name></style>.", prop_meta})
	end
	
	if mod.lua_revision == "" then
		local prop_meta = mod:GetPropertyMetadata("lua_revision")
		return prepare_failed(Untranslated{"Missing mod <style GedHighlight><name></style>.", prop_meta})
	end
	
	if mod.last_changes == "" and (mod.PdxMod and mod.PdxMod.ModID or mod.pdx_id) then -- only require last changes when updating a mod
		return false, T(263520455087, "Please fill in the 'Last Changes' field of your mod before uploading.")
	end

	return true
end

function PDX_Upload(ged_socket, mod, params)
	local function upload_failed(err, delete_path)
		if delete_path then
			AsyncDeletePath(delete_path)
		end
		local prefix = Untranslated("Upload failed:\n\n")
		err = err ~= "" and Untranslated(err) or Untranslated("Unknown error")
		return false, prefix .. err
	end
	
	-- create folder
	-- todo: instead of pdx_id use the title and fetch the mod from getmods; 
	-- this will prevent case where mod is uploaded and deleted locally and downloaded and trying to update it
	local pdx_mod_id = mod.PdxMod and mod.PdxMod.ModID or mod.pdx_id
	local err, mod_details = AsyncPdxGetModDetails({ModID = pdx_mod_id or 0})
	local pdx_mod_name = mod_details and mod_details.Name ~= "" and mod_details.Name
	local err, mod_publish_data = AsyncPdxSetupModForPublish(pdx_mod_name and { FolderName = pdx_mod_name } or empty_table)
	if err then return upload_failed(err) end
	local mod_name = pdx_mod_name or mod_publish_data.ModName
	local publish_mod_folder_path = mod_publish_data.ModFolderPath
	
	-- copy mod to folder
	local mod_size = io.getsize(params.os_pack_path)
	local max_mod_size = 5*1024*1024*1024 --5GB
	if mod_size > max_mod_size then
		return upload_failed(Untranslated{"Mod size is greater than 5GB (current size <FormatSize(filesize,2)>).", filesize = mod_size}, publish_mod_folder_path)
	end
	err = AsyncCopyFile(params.os_pack_path, publish_mod_folder_path .. "/" .. ModsPackFileName)
	if err then return upload_failed(Untranslated("Failed to copy mod"), publish_mod_folder_path) end
	
	-- upload thumbnail and screenshots
	local max_image_size = 2*1024*1024 --2MB, used for both thumbnails and screenshots
	local thumbnail_path = ConvertToOSPath(mod.image)
	local thumbnail_size = io.getsize(thumbnail_path)
	if thumbnail_size > max_image_size then
		return upload_failed(Untranslated{"Thumbnail file size is greater than 2MB (current size <FormatSize(filesize,2)>).", filesize = thumbnail_size}, publish_mod_folder_path)
	end
	local err, asset_upload_res = AsyncPdxUploadModAsset({ ModName = mod_name, FilePath = thumbnail_path })
	if err then return upload_failed(err, publish_mod_folder_path) end
	local thumbnail_file_name = asset_upload_res.FileName
	
	local screenshot_ids = {}
	for idx, screenshot_path in ipairs(mod:GetScreenshots()) do
		screenshot_path = ConvertToOSPath(screenshot_path)
		local screenshot_size = io.getsize(screenshot_path)
		if screenshot_size > max_image_size then
			return upload_failed(Untranslated{"Screenshot<idx> file size is greater than 2MB (current size <FormatSize(filesize,2)>).", idx = idx, filesize = screenshot_size}, publish_mod_folder_path)
		end
		err, asset_upload_res = AsyncPdxUploadModAsset({ ModName = mod_name, FilePath = ConvertToOSPath(screenshot_path) })
		if err then
			return upload_failed(err, publish_mod_folder_path)
		else
			table.insert(screenshot_ids, asset_upload_res.FileName)
		end
	end
	
	-- upload mod content
	local err, mod_upload_res = AsyncPdxUploadModContent({ ModName = mod_name, ModFolderName = mod_name })
	if err then return upload_failed(err, publish_mod_folder_path) end
	local mod_content_file_name = mod_upload_res.FileName
	
	-- publish mod
	local dependencies = {}
	for _, dep in ipairs(mod.dependencies) do
		if dep.required then
			local mod_def = Mods[dep.id]
			local pdx_def = mod_def and mod_def.PdxMod
			if pdx_def then
				dependencies[pdx_def.ModID] = pdx_def.Version
			end
		end 
	end
	
	local external_links, pdx_forum_link = {}
	for _, link in ipairs(mod.external_links) do
		local def = GetLinkDef(link)
		if def.LinkType == "paradox" then
			pdx_forum_link = link
		elseif def.LinkType then
			external_links[def.LinkType] = link
		end
	end
	
	local upload_func, last_changes
	if pdx_mod_id then
		mod_name = nil
		last_changes = mod.last_changes
		upload_func = AsyncPublishNewModVersion
	else
		pdx_mod_id = nil
		upload_func = AsyncPdxPublishMod
	end
	local err, res = upload_func({
		ModName = mod_name,
		ModId = pdx_mod_id,
		ChangeLog = last_changes,
		DisplayName = mod.title,
		RecommendedGameVersion = tostring(mod.lua_revision),
		ShortDescription = mod.short_description,
		LongDescription = mod.description,
		VersionDisplayName = tostring(mod.version),
		ContentFileName = mod_content_file_name,
		ThumbnailAssetFileName = thumbnail_file_name,
		ScreenshotAssetFileNames = screenshot_ids,
		Tags = mod:GetTags(),
		ForumLink = pdx_forum_link,
		ExternalLinks = external_links,
		ModDependencies = dependencies,
	})
	if err then return upload_failed(err, publish_mod_folder_path) end
	
	mod.PdxMod = {
		ModID = res.ModId,
		Version = res.Version
	}
	mod.pdx_id = res.ModId
	mod.pdx_version = res.Version
	mod:SaveWholeMod()

	AsyncDeletePath(publish_mod_folder_path)
	return true
end

function WaitInstallPdxMod(mod)
	if not mod then return "no-mod" end
	assert(IsKindOf(mod, "ModUI_Entry"))

		-- Log that we want to install the mod. To be used by upstream sync
	mod:FindOnDiskMetadata().ActionTimestamps.Install = os.time()
	SaveLocalStorage()

	local preferred_ver = mod.Pdx.PreferredVersion or mod.Pdx.LatestVersion or -1
	mods_print("Starting install of mod: %s, version: %s, ModID: %d", mod.DisplayName, preferred_ver, mod.Pdx.ModID)
	local err = AsyncPdxSubscribeMods({{ModID = mod.Pdx.ModID, ModVer = preferred_ver}})
	if err then
		print("Failed to subscribe", err)
	end
	err = SyncUpdatePdxMod(mod.Pdx.ModID, nil)
	if err then
		print("Failed to sync mod", mod.Pdx.ModID, err)
	end

	if err then
		mods_print("Error getting mod download info for mod %s: error message %s" , mod.DisplayName, err)
		if g_ParadoxModsContextObj then
			g_ParadoxModsContextObj:GetInstalledMods(mod, "skip_install")
		end
	else
		Msg("PdxModInstalled", mod) -- Enable after the mod is downloaded
		if g_ParadoxModsContextObj then
			g_ParadoxModsContextObj:GetInstalledMods(mod, "skip_install")
		end
	end
	mods_print("Installation of mod: %s, version: %s, ModID: %d completed with status: %s", mod.DisplayName, preferred_ver, mod.Pdx.ModID, (err or "installed"))
	return err
end

function WaitDownloadModScreenshots(mod)
	assert(IsKindOf(mod, "ModUI_Entry"))
	if not mod.Pdx then
		return
	end
	local thumbnailUrl = mod.DisplayImagePath
	if thumbnailUrl then
		local path, file, ext = SplitPath(thumbnailUrl)
		local version = mod.Pdx.PreferredVersion and mod.Pdx.PreferredVersion ~= "" and ("_" .. mod.Pdx.PreferredVersion) or "_1"
		local mod_prefix = PdxModsScreenshotsPath .. mod.Pdx.ModID .. version
		local file_path = mod_prefix .. ext
		local err, temp
		if not io.exists(file_path) then
			temp = PdxModsScreenshotsPath .. "download.temp"
			temp = ConvertToOSPath(temp)
			local err, file = AsyncWebRequest({url = thumbnailUrl})
			if not err then 
				err = AsyncStringToFile(temp, file)
			end
			if not err then
				err = AsyncFileRename(temp, ConvertToOSPath(file_path))
				if err then
					print(string.format("Could not rename file %s", temp))
				end
			else
				print(string.format("Downloading thumbnail failed for mod %s", mod.ModID))
			end
		end
		if not err then
			mod.Thumbnail = file_path
			Msg("PdxModsThumbnailDownloaded", mod)
		end
	end
	
	-- todo: this is not working
	--download screenshots
	local urls = mod.ScreenshotUrls
	if urls then
		mod.ScreenshotPaths = {}
		temp = PdxModsScreenshotsPath .. "screenshot.temp"
		temp = ConvertToOSPath(temp)
		for i = 1, #urls do
			local url = urls[i]
			local path, file, ext = SplitPath(url)
			local file_path = mod_prefix .. "_" .. i .. ext
			err = false
			if not io.exists(file_path) then
				err = AsyncPopsDownloadFile(url, temp)
				if not err then
					err = AsyncFileRename(temp, ConvertToOSPath(file_path))
					if err then
						print(string.format("Could not rename file %s", temp))
					end
				else
					print(string.format("Downloading screenshot failed for mod %s", mod.ModID))
				end
			end
			if not err then
				mod.ScreenshotPaths[#mod.ScreenshotPaths + 1] = file_path
			end
		end
		Msg("PopsModsScreenshotsDownloaded", mod)
	end
end

--------------------------------    EXTENSIONS   ----------------------------------------

if FirstLoad then
	PdxModsScreenshotsPath = "AppData/PdxModsScreenshots/"
end

function OnMsg.ClassesGenerate(classdefs)
	local pops_properties = {
		{
			category = "Mod",
			id = "pdx_id",
			name = "Paradox ID",
			editor = "number",
			default = false,
			read_only = true,
			no_edit = not Platform.paradox,
			modid = true,
		},
		{
			category = "Mod",
			id = "pdx_version",
			name = "Paradox Mod Version",
			editor = "text",
			default = false,
			read_only = true,
			no_edit = not Platform.paradox,
			modid = true,
		},
	}
	for i,pops_prop in ipairs(pops_properties) do
		table.insert(ModDef.properties, pops_prop)
	end
end

function OnMsg.ModBlacklistGather(blacklist)
	blacklist.g_ParadoxAccountDetails = true
	blacklist.g_ParadoxMenuContextObj = true
	blacklist.PdxModsScreenshotsPath = true
end

function OnMsg.ModBlacklistPrefixes(prefixes)
	prefixes.Pops = true
	prefixes.PDX = true
	prefixes.WaitPops = true
	prefixes.AsyncPops = true
	prefixes.AsyncPdx = true
end

function OnMsg.GatherModEditorLogins(context)
	context.paradox_login = g_ParadoxAccountLoggedIn
end

function OnMsg.GatherModAuthorNames(authors)
	if g_Pdx.account and g_Pdx.account.profile then
		authors.pdx = g_Pdx.account.profile.Name
	end
end

local function GatherPopsModsDownloadList(mods, filter)
	local mods_list = { }
	for i,mod in ipairs(mods) do
		if not filter or filter(mod) then
			table.insert(mods_list, mod)
		end
	end
	return mods_list
end

function OnMsg.GatherModDownloadCode(codes)
	local function filter(mod) return mod.source == "pops" end
	local mods = GatherPopsModsDownloadList(ModsLoaded, filter)
	if not next(mods) then return end
	codes.pops = string.format('DebugDownloadPDXMods%s', TableToLuaCode(mods, ' '))
end

function OnMsg.DebugDownloadExternalMods(out_threads, mods)
	local function filter(mod) return mod.pdx_id end
	local mods_list = GatherPopsModsDownloadList(mods, filter)
	if not next(mods_list) then return end
	local thread = DebugDownloadPDXMods(mods_list)
	table.insert(out_threads, thread)
end

function OnMsg.DebugCopyExternalMods(out_threads, mods)
	local function filter(mod) return mod.pdx_id end
	local mods_list = GatherPopsModsDownloadList(mods, filter)
	if not next(mods_list) then return end
	local thread = DebugCopyMods(mods_list)
	table.insert(out_threads, thread)
end

function PdxGetInstalledMods(require_fpk)
	if Platform.playstation or Platform.xbox then
		local installedMods = LocalStorage.PdxMods or {}
		local folders = {}
		for id, metadata in pairs(installedMods) do
			local path = metadata.InstalledPath
			if path and path ~= "" and (not require_fpk or io.exists(path .. "/" .. ModsPackFileName)) then
				local modId, version = string.match(path, "pdx_([^_/\\]+)_([^_/\\]+)")
				if modId then
					table.insert(folders, {
						ModID = id,
						Version = version,
						source = "pops",
						path = path,
					})
				end
			end
		end
		return folders
	end
	local modsBasePath = "AppData/PdxMods/"
	local mod_folders = ListModFolders(modsBasePath, "pops")
	for _, folder in ipairs(table.copy(mod_folders)) do
		local skip = false
		if require_fpk and not io.exists(folder.path .. "/" .. ModsPackFileName) then
			skip = true
		end
		local modId, version = string.match(folder.path, "pdx_([^_/\\]+)_([^_/\\]+)")
		if not modId or skip then
			table.remove_value(mod_folders, folder)
		else
			folder.ModID = tonumber(modId)
			folder.Version = version
		end
	end
	return mod_folders
end

function OnMsg.GatherModDefFolders(folders)
	local f = PdxGetInstalledMods()
	table.iappend(folders, f)
end

function GedOpUploadModToParadox(socket, root)
	local mod = root[1]
	local err = ValidateModBeforeUpload(socket, mod)
	if err then return end
	
	local already_uploaded = mod.PdxMod and mod.PdxMod.ModID or mod.pdx_id
	if "ok" ~= socket:WaitQuestion("Confirmation", Untranslated{"Mod <ModLabel> will be <action_text>", mod, action_text = already_uploaded and "updated." or "uploaded to Paradox." }) then
		return
	end
	
	local params = {}
	UploadMod(socket, mod, params, PDX_PrepareForUpload, PDX_Upload)
end

function GedOpUnpublishFromParadox(socket, root)
	local mod = root[1]
	local pdx_mod_id = mod.PdxMod and mod.PdxMod.ModID or mod.pdx_id
	if not pdx_mod_id then 
		socket:ShowMessage("Error", "Mod is not published.")
		return
	end
	
	if IsValidThread(ModUploadThread) then
		socket:ShowMessage("Error", "Another mod is currently uploading.\n\nPlease wait for the upload to finish.")
		return
	end
	
	if IsValidThread(ModUnpublishThread) then
		socket:ShowMessage("Error", "Another mod is currently being unpublished.\n\nPlease wait for the process to finish.")
		return
	end
	
	if "ok" ~= socket:WaitQuestion("Confirmation", Untranslated{"Mod <ModLabel> will be unpublished from Paradox.", mod}) then
		return
	end
	
	ModUnpublishThread = CreateRealTimeThread(function(socket, mod, pdx_mod_id)
		PauseInfiniteLoopDetection("UnpublishingMod")
		GedSetUiStatus("mod_unpublish", "Unpublishing...")
		
		local err, res = AsyncUnpublishMod(pdx_mod_id)
		if err then
			err = err ~= "" and err or "Unknown"
			ModLog("Mod %s was not unpublished! Error: %s", mod:GetModLabel("plainText") , err)
			socket:ShowMessage("Error", err)
		else
			local msg = string.format("Mod %s was successfully unpublished!", mod:GetModLabel("plainText"))
			ModMessage(msg)
			socket:ShowMessage("Success", msg)
			mod.pdx_id = false
			mod.pdx_version = false
			mod.PdxMod = nil
			mod:SaveWholeMod()
		end
		
		GedSetUiStatus("mod_unpublish")
		ResumeInfiniteLoopDetection("UnpublishingMod")
		ModUnpublishThread = false
	end, socket, mod, pdx_mod_id)
end

if not Libs.DevToolsPublic then return end

function DebugDownloadPDXMods(mods, ...)
	assert(g_ParadoxAccountLoggedIn, "You need to be logged in with a PDX account in order to download mods!")
	if not g_ParadoxAccountLoggedIn then return end
	if type(mods) ~= "table" then
		mods = {mods, ...}
	end
	return CreateRealTimeThread(function(mods)
		for _, mod in ipairs(mods) do
			local id = mod.pdx_id
			assert(type(id) == "number", "Please provide mod titles as numbers!")
			local err, result = AsyncPdxGetModDetails({ModID = id})
			if err or type(result) == "string" then
				printf("Could not install %s, reason: %s", mod.title, err)
			elseif not result.IsPublished then
				printf("Could not install %s, reason: %s", mod.title, "not published")
			else
				local modui_entry = ModUI_Entry:FromPdxModDetails(result)
				WaitInstallPdxMod(modui_entry)
				printf("Installing %s", mod.title)
			end
		end
	end, mods)
end

function DebugCopyMods(mods, ...)
	assert(g_ParadoxAccountLoggedIn, "You need to be logged in with a PDX account in order to download mods!")
	if not g_ParadoxAccountLoggedIn then return end
	if type(mods) ~= "table" then
		mods = {mods, ...}
	end
	return CreateRealTimeThread(function(mods)
		local dest = ConvertToOSPath("AppData/Mods")
		for i, mod in ipairs(mods) do
			printf("\tCopying mod '%s'...", mod.title)
			local mod_name = string.format("pdx_%s_%s", mod.pdx_id, mod.pdx_version)
			local pdx_folder = "AppData/PdxMods/" .. mod_name .. "/"
			local err = AsyncUnpack(pdx_folder .. ModsPackFileName, dest .. "\\Dbg " .. mod_name)
			if err then
				print("\t\tError:", err)
			end
		end
	end, mods)
end

function OnMsg.GatherModDeleteFailReasons(mod, reasons)
	if mod.source == "pops" then
		table.insert(reasons, "This mod was downloaded through Paradox Mods and can’t be deleted here. To delete it, please use the Mod Manager in the Main Menu.")
	end
end