function OpenPreGameMainMenu(mode, context)
	LoadingScreenOpen("idLoadingScreen", "pregame menu")
	ResetGameSession()
	local dlg = OpenDialog(config.PreGameMenuDialogId or "PreGameMenu")
	if dlg and mode then
		dlg:SetMode(mode, context)
	end
	LoadingScreenClose("idLoadingScreen", "pregame menu")
	if ChangingMap then
		WaitMsg("ChangeMapDone")
	end
	
	TryConnectToServer()
	
	ChangeGameState("setpiece_playing", false) -- in case a setpiece was still playing due to some error
	
	Msg("PreGameMenuOpen")
end

function GetPreGameMainMenu()
	return GetDialog(config.PreGameMenuDialogId or "PreGameMenu")
end

function ResetGameSession()
	Msg("ResetGameSession")
	CloseAllDialogs()
	DoneGame()
end

function OpenIngameMainMenu()
	-- This menu usually opens on pressing "Escape" which is the same key used to skip setpieces.
	-- People spam the key and there is a short time window in which you can pause during the setpiece
	-- and break stuff.
	if IsSetpiecePlaying() then return end

	if not GameState.pregame_menu then
		local menu = GetInGameMainMenu()
		if menu then
			CloseIngameMainMenu()
		else
			CreateRealTimeThread(function()
				if config.SaveGameScreenshot then
					WaitCaptureCurrentScreenshot()
				end
				Msg("InGameMenuOpen")
				OpenDialog("InGameMenu")
			end)
		end
	end
end

function GetInGameMainMenu()
	return GetDialog("InGameMenu")
end

function CloseIngameMainMenu()
	CloseDialog("InGameMenu")
end

function OnMsg.DialogClose(dlg)
	if dlg == GetInGameMainMenu() then
		CreateRealTimeThread(function()
			WaitFreeCurrentScreenshot()
		end)
	end
end

function CloseMenuDialogs()
	local menu = GetPreGameMainMenu() or GetInGameMainMenu()
	if menu and menu.window_state ~= "destroying" then
		CloseDialog(menu)
	end
end