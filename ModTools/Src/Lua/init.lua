function OpenPreGameMainMenu(mode)
	local use_loading_screen = not GetPreGameMainMenu()
	if use_loading_screen then
		LoadingScreenOpen("idLoadingScreen", "pregame menu")
	end
	ResetGameSession()
	local savegame_count = WaitCountSaveGames()
	if use_loading_screen then
		LoadingScreenClose("idLoadingScreen", "pregame menu")
	end
	local dlg = OpenDialog("PGMainMenu", nil, {savegame_count = savegame_count})
	if dlg and mode then
		dlg:SetMode(mode)
	end
end

function GetPreGameMainMenu()
	return GetDialog("PGMainMenu")
end

function ResetGameSession()
	CloseAllDialogs()
	-- send end session telemetry with valid Sessionid
	if #LoadedMaps > 0 then
		if HasGameLogic(CurrentMap) then
			TelemetryEndSession("main_menu")
		end
	end
	-- reset game mission params
	InitNewGameMissionParams()
	
	DoneGame()
	
	-- reset cheats
	if not Platform.developer then
		config.BuildingInfopanelCheats = false
	end
	
	StopRadioStation()
	SetMusicPlaylist("MainTheme")
end

function OnMsg.UnableToUnlockAchievementReasons(reasons, achievement)
	if g_Tutorial then
		reasons["tutorial active"] = true
	end
end
