GameVar("SavegameMeta", false)
GameVar("LoadedRealTime", false)
PersistableGlobals.SavegameMeta = false
PersistableGlobals.LoadedRealTime = false

function GetLoadedModsSavegameData()
	if not config.Mods then return end
	local active_mods = SavegameMeta and SavegameMeta.active_mods or {}
	for _, mod in ipairs(ModsLoaded) do
		local idx = table.find(active_mods, "id", mod.id) or (#active_mods + 1)
		local mod_info = {
			id = mod.id,
			title = mod.title,
			version = mod.version,
			lua_revision = mod.lua_revision,
			saved_with_revision = mod.saved_with_revision,
			optional = mod.optional_mod,
			source = mod.source,
		}
		for i, prop_id in ipairs(ModDebugProps) do
			mod_info[prop_id] = rawget(mod, prop_id)
		end
		active_mods[idx] = mod_info
	end
	return active_mods
end

function GetAllLoadedModsAffectedResources()
	if not config.Mods then return end
	if not ModsAffectedResourcesCache or not ModsAffectedResourcesCache.valid then
		FillModsAffectedResourcesCache()
	end
	
	local affected_resources = {}
	for _, class in pairs(ModsAffectedResourcesCache) do
		if class ~= "valid" then
			for _, affectedObj in ipairs(class) do
				table.insert(affected_resources, affectedObj:GetResourceTextDescription())
			end
		end
	end
	return affected_resources
end

function GatherGameMetadata(params)
	assert(LuaRevision and LuaRevision ~= 0, "LuaRevision should never be 0 at this point")
	params = params or empty_table
	local save_terrain_delta = config.SaveTerrainGridDelta and not params.include_full_terrain
	local map_name = RemapMapName(CurrentMap and CurrentMap.name)
	
	local infos, folders = {}, {}
	for _, map in ipairs(LoadedMaps) do
		local map_name = RemapMapName(map.name)
		local mapdata = MapData[map_name] or empty_table
		local info = {
			map = map_name,
		}
		local slot = map.slot
		if save_terrain_delta then
			folders[slot] = GetMapFolder(map_name)
			info.TerrainHash = mapdata.TerrainHash
			info.BaseMapNetHash = mapdata.NetHash
		end
		infos[slot] = info
	end
	
	local metadata = {
		map = map_name,
		active_mods = GetLoadedModsSavegameData(),
		active_game_rules = table.map( PresetArray("GameRuleDef", function(rule) return IsGameRuleActive(rule.id) end), "id" ),
		mod_affected_resources = GetAllLoadedModsAffectedResources(),
		GameTime = GameTime(),
		broken = SavegameMeta and SavegameMeta.broken or nil,
		ignored_mods = SavegameMeta and SavegameMeta.ignored_mods or nil,
		loaded_maps = infos,
	}
	
	Msg("GatherGameMetadata", metadata)
	SetMapFolders(folders)
	
	return metadata
end

function GetMissingMods(active_mods, missing_mods)
	--check if any mods are missing or outdated
	for i, mod in ipairs(active_mods) do
		--mod is a table, containing id, title, version and lua_revision or is just the id in older saves
		if type(mod) == "string" then
			mod = { id = mod }
			active_mods[i] = mod
		end
		local mod_id = mod.id
		local loaded = table.find_value(ModsLoaded, "id", mod_id)
		local mod_def = loaded or Mods[mod_id]
		--possible problems
		local deprecated = not Platform.developer and GetModBlacklistedReason(mod_id) == "deprecate" --in dev we want to count deprecated as missing
		local missing = not mod_def
		local obsolete = (mod.lua_revision or max_int) < ModMinLuaRevision
		local disabled = not loaded
		local outdated = mod_def and mod_def.version < (mod.version or 0)
		local optional = mod_def and mod_def.optional_mod or mod.optional

		if not (deprecated or optional) and (missing or obsolete or disabled or outdated) then
			missing_mods = missing_mods or {}
			missing_mods[#missing_mods + 1] = table.copy(mod)
		end
	end
	return missing_mods
end

function LoadAnyway(err, alt_option)
	DebugPrint("\nLoad anyway", ":", _InternalTranslate(err), "\n\n")
	if config.SkipPromptLoadAnyway then
		return true
	end
	local parent = GetLoadingScreenDialog() or terminal.desktop
	local choice = WaitMultiChoiceQuestion(parent, T(1000599, "Warning"), err, nil, T(3686, "Load anyway"), T(1000246, "Cancel"), alt_option)
	return choice ~= 2, choice == 3
end

function ValidateSaveMetadata(metadata, broken, missing_mods_list, silent, ignore_errors)
	if metadata.dlcs then
		local missing_dlc = false
		local load_anyway_enabled = Platform.developer
		for _, dlc in ipairs(metadata.dlcs) do
			if not IsDlcAvailable(dlc.id) then
				missing_dlc = true
				if load_anyway_enabled then
					local dlc_preset = DLCConfigPresets[dlc.id]
					load_anyway_enabled = load_anyway_enabled and not dlc_preset or dlc_preset.load_anyway
				end
			end
		end
		
		if missing_dlc and load_anyway_enabled then
			if not ignore_errors and (silent or not LoadAnyway(T(1000849, "The game cannot be loaded because some required downloadable content is not installed."))) then
				return "missing dlc"
			else
				broken = table.create_set(broken, "MissingDLC", true)
			end
		elseif missing_dlc then
			WaitMessage(GetLoadingScreenDialog() or terminal.desktop,
				T(1000599, "Warning"),
				T(1000849, "The game cannot be loaded because some required downloadable content is not installed."),
				T(1000136, "OK"))
			return "missing dlc"
		end
	end
	
	if (metadata.lua_revision or 0) < config.SupportedSavegameLuaRevision then
		if not ignore_errors and (silent or not LoadAnyway(T(3685, "This savegame is from an old version and may not function properly."))) then
			return "old version"
		end
		broken = table.create_set(broken, "WrongLuaRevision", true)
	end
	
	if not broken and metadata.broken then
		if not ignore_errors and (silent or not LoadAnyway(T(1000851, "This savegame was loaded in the past with ignored errors. It may not function properly."))) then
			return "saved broken"
		end
	end
	
	return GameSpecificValidateSaveMetadata(metadata, broken, missing_mods_list)
end

--stub
function GameSpecificValidateSaveMetadata()
end

function LoadMetadataCallback(folder, params)
	local st = GetPreciseTicks()
	local err, metadata = LoadMetadata(folder)
	if err then return err end
	local silent = params and params.silent
	local ignore_errors = params and params.ignore_errors
	
	DebugPrint("Load Game:",
		"\n\tlua_revision:", metadata.lua_revision,
		"\n\tassets_revision:", metadata.assets_revision,
	"\n")
	if metadata.dlcs and #metadata.dlcs > 0 then
		DebugPrint("\n\tdlcs:", table.concat(table.map(metadata.dlcs, "id"), ", "), "\n")
	end
	if metadata.active_mods and #metadata.active_mods > 0 then
		DebugPrint("\n\tmods:", table.concat(table.map(metadata.active_mods, "id"), ", "), "\n")
	end

	DoneGame()

	local broken, change_current_map
	local current_map = RemapMapName(metadata.map)
	
	local folders = {}
	for slot, data in sorted_pairs(metadata.loaded_maps or {{ map = metadata.map }} ) do
		local map_name = RemapMapName(data.map)
		local mapdata = MapData[map_name]
		assert(mapdata, "Savegame trying to load a missing map!")
		local terrain_hash = data.TerrainHash
		local requested_map_hash = terrain_hash or data.BaseMapNetHash
		local map_hash = mapdata and (terrain_hash and mapdata.TerrainHash or mapdata.NetHash)
		local different_map = requested_map_hash ~= map_hash
		if different_map and config.TryRestoreMapVersionOnLoad then
			for map_id, map_data in pairs(MapData) do
				local map_data_hash = terrain_hash and map_data.TerrainHash or map_data.NetHash
				if map_data_hash == requested_map_hash and (not config.CompatibilityMapTest or map_data.ForcePackOld) then
					if map_name == current_map then
						change_current_map = true
						current_map = map_id
					end
					map_name = map_id
					different_map = false
					break
				end
			end
		end
		if different_map then
			if not ignore_errors and (silent or not LoadAnyway(T(840159075107, "The game cannot be loaded because it requires a map that is not present or has a different version."))) then
				return "different map"
			end
			broken = table.create_set(broken, "DifferentMap", true)
			if not mapdata then
				map_name = GetOrigMapName(map_name)
			end
		end
		local folder = GetMapFolder(map_name)
		folders[slot] = folder
		local err = PreloadMap(map_name, folder)
		if err then
			return err
		end
	end
	SetMapFolders(folders)
	
	local missing_mods_list = {}
	local validate_error = ValidateSaveMetadata(metadata, broken, missing_mods_list, silent, ignore_errors)
	if validate_error then
		return validate_error
	end

	-- NOTE: upon save map goes in loaded_map[map.slot]
	local map_slot = table.find(metadata.loaded_maps, "map", current_map)
	if map_slot and map_slot ~= 1 then
		ChangeCurrentMapSlot(map_slot)
	end
	
	err = GameSpecificLoadCallback(folder, metadata, params)
	if err then return err end

	if change_current_map then
		CurrentMapName = map_name
		_G.mapdata = MapData[map_name]
	end

	metadata.broken = metadata.broken or broken or false
	if next(missing_mods_list) then
		metadata.ignored_mods = metadata.ignored_mods or {}
		missing_mods_list = table.filter(missing_mods_list, function(idx, mod) return not table.find(metadata.ignored_mods, "id", mod.id) end)
		table.iappend(metadata.ignored_mods, missing_mods_list)
	end
	metadata.active_mods = GetLoadedModsSavegameData()
	SavegameMeta = metadata
	LoadedRealTime = RealTime()
	DebugPrint("Game Loaded in", GetPreciseTicks() - st, "ms\n")
	Msg("GameMetadataLoaded", metadata)
end

function GetOrigRealTime()
	local orig_real_time = LoadedRealTime and SavegameMeta and SavegameMeta.real_time
	if not orig_real_time then
		return RealTime()
	end
	return (RealTime() - LoadedRealTime) + orig_real_time
end

GameVar("OrigLuaRev", function()
	return LuaRevision
end)
GameVar("OrigAssetsRev", function()
	return AssetsRevision
end)

function OnMsg.BugReportStart(print_func)
	local lua_revision = SavegameMeta and SavegameMeta.lua_revision
	if lua_revision then
		local supported_str = lua_revision >= config.SupportedSavegameLuaRevision and "/" or " (unsupported!) /"
		print_func("Savegame Rev:", lua_revision, supported_str, SavegameMeta.assets_revision)
	end
	if OrigLuaRev and OrigLuaRev ~= LuaRevision then
		print_func("Game Start Rev:", OrigLuaRev, OrigAssetsRev)
	end
	if SavegameMeta and type(SavegameMeta.broken) == "table" then
		print_func("Savegame Errors:", table.concat(table.keys(SavegameMeta.broken, true), ','))
	end
end

if config.Mods then

function GameSpecificValidateSaveMetadata(metadata, broken, missing_mods_list)
	GetMissingMods(metadata.active_mods, missing_mods_list)
	if #missing_mods_list == 0 then
		return
	end
	local missing_mods_titles = table.concat(table.map(missing_mods_list, "title"), "\n")
	local mods_err = T{1000850, "The following mods are missing or outdated:\n\n<mods>\n\nSome features may not work.", mods = Untranslated("<em>" .. missing_mods_titles .. "</em>") }

	if Libs.DevToolsPublic then -- support for downloading missings mods in dev
		local ok, alt = LoadAnyway(mods_err, Untranslated("Download and Enable Missing Mods"))
		if alt then
			DebugDownloadSavegameMods(missing_mods_list)
			--update again the missing mods after the download attemp
			table.clear(missing_mods_list)
			for _, mod in ipairs(metadata.active_mods) do
				if not table.find(ModsLoaded, "id", mod.id) then
					table.insert(missing_mods_list, mod)
				end
			end
			missing_mods_titles = table.concat(table.map(missing_mods_list, "title"), "\n")
			if next(missing_mods_list) then
				WaitMessage(
					GetLoadingScreenDialog() or terminal.desktop, 
					Untranslated("Warning"), 
					Untranslated{"Some of the mods failed to download/enable and will be consider as ignored:\n\n<em><u(mod_list)></em>", mod_list = missing_mods_titles}, 
					Untranslated("Ok")
				)
			end
		elseif not ok then
			return "missing mods"
		end
	else
		local mod_backend = GetModsBackendClass()
		if mod_backend then
			local ok, alt = LoadAnyway(mods_err, T(639324617584, "Download mods"))
			if not ok then
				return "missing mods"
			end
			if alt then
				CreateRealTimeThread(OpenBackendModsUI)
				return "download mods"
			end
		else
			local ok = LoadAnyway(mods_err)
			if not ok then
				return "missing mods"
			end
		end
	end
end

end -- config.Mods