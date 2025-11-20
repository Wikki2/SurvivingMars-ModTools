const.AutosavePeriod = const.DayDuration * 5 --save compat with rev 225026 saves

function OnMsg.GatherGameMetadata(metadata)
	table.append(metadata, {
		latitude = g_CurrentMapParams.latitude,
		longitude = g_CurrentMapParams.longitude,
		elapsed_sols = UIColony.day,
		mission_sponsor_id = g_CurrentMissionParams.idMissionSponsor,
		commander_profile_id = g_CurrentMissionParams.idCommanderProfile,
		paradox_user_hash = g_Pdx and g_Pdx.account and g_Pdx.account.HashedId or nil,
		active_game_rules = GetActiveGameRules(),
		game_mode = g_CurrentMissionParams.GameMode,
	}, "force overwrite")
end

function OnMsg.SavegameDeleted(name)
	EnqueuePdxCloudAction({
		action = "delete",
		savename = name,
	})
	ObjModified(g_SaveGameObj)
end

function OnMsg.SaveGameDone(name)
	EnqueuePdxCloudAction({
		action = "upload",
		savename = name,
	})
end

function OnMsg.AutosaveStart()
	--make sure the ingame interface is NOT in a UnitDirection Mode before saving
	--switch to selection mode if needed
	local igi = GetInGameInterface()
	if igi and not igi.mode_dialog:IsKindOf("UnitDirectionModeDialog") then
		igi:SetMode("selection")
	end
	CloseXBuildMenu()
end

local old_GameSpecificValidateSaveMetadata = GameSpecificValidateSaveMetadata

function GameSpecificValidateSaveMetadata(metadata, broken, missing_mods_list)
	local sponsor = metadata.mission_sponsor_id and Presets.MissionSponsorPreset.Default[metadata.mission_sponsor_id]
	if sponsor then
		local allowed, reason = sponsor:filter()
		if not allowed and not Platform.developer then
			return reason or "not available"
		end
	end
	return old_GameSpecificValidateSaveMetadata(metadata, broken, missing_mods_list)
end

function OnMsg.PostLoadGame()
	CreateRealTimeThread(function()
		RestoreInGameInterfaceOnLoadGame()
	end)		
end

function GetAutosaveName()
	return T{795438038303, "Autosave Sol <day>", UIColony}
end

function OnMsg.CanSaveGameQuery(query, request)
	if GetPreGameMainMenu() then
		query.pre_game_menu = true
	end
	if GetDialog("PlanetaryView") then
		query.planetary_view = true
	end
end

function LaunchActivity(ignore_saves)
	local pre_game_menu = GetPreGameMainMenu()
	if pre_game_menu and pre_game_menu.Mode == "Mission" and g_CurrentMissionParams.GameMode == "regular" then
		return
	end
		
	local save_load_obj = g_SaveGameObj or SaveLoadObjectCreateAndLoad()	
	if not save_load_obj.initialized then
		LoadingScreenOpen("idLoadingScreen", "launching activity")
		save_load_obj:WaitGetSaveItems()
		LoadingScreenClose("idLoadingScreen", "launching activity")
	end
	
	local latest_save
	for _, save in ipairs(save_load_obj.items) do
		local metadata = save.metadata
		if (save.metadata.lua_revision or 0) >= config.SupportedSavegameLuaRevision then
			if not Platform.desktop or (not ConvertToOSPath(GetSavePath(save.savename)):match("TestSaves[\\/]")) then
				if metadata.game_mode == "regular" then
					if not latest_save or (latest_save.metadata.timestamp or 0) < metadata.timestamp then
						latest_save = save
					end
				end
			end
		end
	end
	
	if latest_save and not ignore_saves then
		WaitDataLoaded()
		local err = LoadGame(GetSavePath(latest_save.savename), { save_as_last = true })
		if not err then
			return
		end
	end
	
	OpenPreGameMainMenu()
	StartNewGame(GetPreGameMainMenu(), "Mission", "regular", GetDefaultGameRules(), "ignore tutorial")
end