if Platform.ged then return end

if FirstLoad then
	Game = false
end
PersistableGlobals.Game = true

DefineClass("GameSettings", "CommonGameSettings")

DefineClass.GameClass = {
	__parents = { "CooldownObj", "GameSettings", "LabelContainer", "ReactionObject" },
}

function OnMsg.ClassesGenerate()
	DefineReactionsPreset("Game", "game", "game_reactions", "MsgReactionsPreset") -- DefineClass.GameReactionsPreset
end

function NewGame(game, keep_maps)
	DoneGame(keep_maps)
	if not IsKindOf(game, "GameClass") then
		game = GameClass:new(game)
	end
	if (game.seed_text or "") == "" then
		game.seed_text = random_encode64(48)
	end
	game.save_id = nil
	Game = game
	Msg("NewGame", game)
	NetGossip("NewGame", game.id, GetGameSettingsTable(game))
	return game
end

function DoneGame(keep_maps, no_loading_screen)
	assert(not IsChangingMap())
	local game = Game
	local show_loading_screen = not no_loading_screen and (game or (not keep_maps and #LoadedMaps > 0))
	if show_loading_screen then
		OpenMapLoadingScreen(":DoneGame:")
	end
	PauseGame(32)
	if not keep_maps then
		WaitRenderMode("ui")
		UnloadMaps(true)
	end
	if game then
		NetGossip("DoneGame", GameTime(), game.id)
		Game = false
		Msg("DoneGame", game, keep_maps)
		game:delete()
	end
	if show_loading_screen then
		collectgarbage("collect")
		CloseMapLoadingScreen(":DoneGame:")
	end
	ResumeGame(32)
end

function RestartGame()
	CreateRealTimeThread(function()
		LoadingScreenOpen("idLoadingScreen", "RestartGame")
		local map = GetOrigMapName()
		local game2 = CloneObject(Game)
		NewGame(game2)
		ChangeMap(map)
		LoadingScreenClose("idLoadingScreen", "RestartGame")
	end)
end

-- restarting the mission does not necessarily mean restarting the Game
-- override in project specific code to alter this behaviour
function RestartMission()
	RestartGame()
end

function RestartGameFromMenu(host, parent)
	CreateRealTimeThread(function(host, parent)
		if WaitQuestion(parent or host, T(354536203098, "<RestartMapText()>"), T(1000852, "Are you sure you want to restart the map? Any unsaved progress will be lost."), T(147627288183, "Yes"), T(1139, "No")) == "ok" then
			LoadingScreenOpen("idLoadingScreen", "RestartMap")
			if host.window_state ~= "destroying" then
				host:Close()
			end
			CloseAllDialogs()
			RestartMission()
			LoadingScreenClose("idLoadingScreen", "RestartMap")
		end
	end, host, parent)
end

function CreateDefaultGame(map_slot, map_name, map_instance)
	NewGame({ dev_test_map = map_name }, true)
end

function OnMsg.ChangeMap(map_slot, map_name, map_instance)
	if not Game and map_name ~= "" and HasGameLogic(map_instance) then
		CreateDefaultGame(map_slot, map_name, map_instance)
	end
end

function OnMsg.CurrentMapChange()
	ChangeGameState("gameplay", false)
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	if HasGameLogic(map) then
		ChangeGameState("gameplay", true)
	end
end

function OnMsg.LoadGame()
	if HasGameLogic(CurrentMap) then
		ChangeGameState("gameplay", true)
	end
	if not Game then return end
	Game.loaded_from_id = Game.save_id
	NetGossip("LoadGame", Game.id, Game.loaded_from_id, GetGameSettingsTable(Game))
end

function OnMsg.SaveGameStart()
	if not Game then return end
	Game.save_id = random_encode64(48)
	NetGossip("SaveGame", GameTime(), Game.id, Game.save_id)
end

function GetGameSettingsTable(game)
	local settings = {}
	assert(IsKindOf(game, "GameSettings"))
	for _, prop_meta in ipairs(GameSettings:GetProperties()) do
		settings[prop_meta.id] = game:GetProperty(prop_meta.id)
	end
	return settings
end

function OnMsg.NewMap(map)
	NetGossip("map", map.slot, map.name, map.MapLoadRandom)
end

function OnMsg.ChangeMap(map_slot, map_name, map_instance)
	if map_name == "" then
		NetGossip("map", map_slot, map_name)
	end
end

function OnMsg.NetConnect()
	if Game then
		NetGossip("GameInProgress", GameTime(), Game.id, Game.loaded_from_id, GetMapName(), GameSeed, GetGameSettingsTable(Game))
	end
end

function OnMsg.BugReportStart(print_func)
	if Game then
		print_func("\nGameSettings:", TableToLuaCode(GetGameSettingsTable(Game), " "), "\n")
	end
end

----

GameVar("LastPlaytime", 0)
if FirstLoad then
	PlaytimeCheckpoint = false
end
function OnMsg.SaveGameStart()
	LastPlaytime = GetCurrentPlaytime()
	PlaytimeCheckpoint = GetPreciseTicks()
end
function OnMsg.LoadGame()
	PlaytimeCheckpoint = GetPreciseTicks()
end
function OnMsg.NewGame()
	PlaytimeCheckpoint = GetPreciseTicks() -- also called on LoadGame
end
function OnMsg.DoneGame()
	PlaytimeCheckpoint = false
end
function GetCurrentPlaytime()
	return PlaytimeCheckpoint and (LastPlaytime + (GetPreciseTicks() - PlaytimeCheckpoint)) or 0
end
function FormatElapsedTime(time, format)
	format = format or "dhms"
	local sec = 1000
	local min = 60 * sec
	local hour = 60 * min
	local day = 24 * hour
	
	local res = {}
	if format:find_lower("d") then
		res[#res + 1] = time / day
		time = time % day
	end
	if format:find_lower("h") then
		res[#res + 1] = time / hour
		time = time % hour
	end
	if format:find_lower("m") then
		res[#res + 1] = time / min
		time = time % min
	end
	if format:find_lower("s") then
		res[#res + 1] = time / sec
		time = time % sec
	end
	res[#res + 1] = time
	
	return table.unpack(res)
end

if Platform.asserts then

function OnMsg.NewMapLoaded()
	if not Game then return end
	local last_game = LocalStorage.last_game
	local count = 0
	for _, prop_meta in ipairs(GameSettings:GetProperties()) do
		if prop_meta.remember_as_last then
			local value = Game[prop_meta.id]
			last_game = last_game or {}
			if value ~= last_game[prop_meta.id] then
				last_game[prop_meta.id] = value
				count = count + 1
			end
		end
	end
	if count == 0 then return end
	LocalStorage.last_game = last_game
	SaveLocalStorageDelayed()
end

end -- Platform.asserts

