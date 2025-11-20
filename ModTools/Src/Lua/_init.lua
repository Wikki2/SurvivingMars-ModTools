if FirstLoad then
	g_SessionSeed = false
end
GameVar("g_InitialSessionSeed", false)
GameVar("SessionRandom", function()
	g_SessionSeed = g_SessionSeed or AsyncRand()
	g_InitialSessionSeed = g_SessionSeed
	return GameRandom:new(nil, g_SessionSeed)
end)

GameVar("UICity", false)
function OnMsg.CurrentMapChangeDone(map_slot, map, err)
	UICity = map and map.City or UICity or false
end

GameVar("MainCity", false)
GameVar("MainMap", false)
function OnMsg.NewMap(map, mapdata)
	if not MainMap and map.City then
		assert(map.slot == 1)
		MainMap = map
		MainCity = map.City
		UICity = MainCity
		Msg("CityStart", MainCity)
	end
end

function OnMsg.CityStart()
	ResumeGame(16)
end

function OnMsg.NewGame()
	PauseGame(16)
end

function OnMsg.Autorun() -- register message after all files are loaded
function OnMsg.ChangeMapDone(map_slot, map, err)
	if map and MainMap == map and not map.RandomMapGenObject then
		Msg("PostNewGame")
	end
end
end

MapVar("Width", function(map)
	local map_width, map_height = map:GetMapSize()
	return map_width or 0
end)
MapVar("Height", function(map)
	local map_width, map_height = map:GetMapSize()
	return map_height or 0
end)

MapVar("hex_width", function(map)
	return ((map.Width or 0) + const.GridSpacing - 1) / const.GridSpacing
end)
MapVar("hex_height", function(map)
	return ((map.Height or 0) + const.HexGridVerticalSpacing - 1) / const.HexGridVerticalSpacing
end)

function CreateDefaultGame(map_slot, map_name, map_instance)
	local mapdata = map_instance.mapdata
	local game = {}
	g_DisastersSettings = false
	NewGame(game, true)
end
