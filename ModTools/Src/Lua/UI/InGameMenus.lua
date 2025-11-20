function OpenIngameMainMenu()
	--don't open this over the pregame menu
	if GameState.gameplay then
		local menu = GetInGameMainMenu()
		if menu then
			CloseIngameMainMenu()
		elseif not GameState.Encyclopedia then
			local igi = GetInGameInterface()
			if igi and igi:GetVisible() and igi.mode_dialog:IsKindOf("UnitDirectionModeDialog") then
				hr.RenderUIL = 1 -- keep this while G_ToggleInGameInterface cheat is present				
				GameState.IGMainMenu = true
				CreateRealTimeThread(function()
					if config.SaveGameScreenshot then
						WaitCaptureCurrentScreenshot()
					end
					PlayFX("OpenInGameMenu", "start")
					local savegame_count = WaitCountSaveGames()
					if GetDialog("PopupNotification") then 
						CloseIngameMainMenu()
						return
					end
					if not GameState.Encyclopedia then
						OpenDialog("IGMainMenu", nil, {savegame_count = savegame_count})
					else
						GameState.IGMainMenu = false
					end
				end)
			end
		end
	end
end

function GetInGameMainMenu()
	return GetDialog("IGMainMenu")
end

function CloseIngameMainMenu()
	CloseDialog("IGMainMenu")
	GameState.IGMainMenu = false
end

function OnMsg.DialogClose(dlg)
	if dlg == GetInGameMainMenu() then
		CreateRealTimeThread(function()
			WaitFreeCurrentScreenshot()
		end)
	end
end