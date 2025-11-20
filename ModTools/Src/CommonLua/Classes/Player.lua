GameVar("Players", false)
GameVar("UIPlayer", false)


----- Player

DefineReactionsPreset("Player", "player", "player_reactions", "MsgReactionsPreset") -- DefineClass.PlayerReactionsPreset

DefineClass.Player = {
	__parents = { "CooldownObj", "LabelContainer", "PlayerStatusContainer", "RecentEvents", },
	player = false,
	game_over = false,
}

function Player:Init()
	self.player = self
	-- assert(not IsKindOf(self, "MapObject"))
	if self.handle then
		assert(not HandleToObject[self.handle] or HandleToObject[self.handle] == self)
		HandleToObject[self.handle] = self -- so the player can be sent over the network
	end
end

function Player:Done()
	if self.handle then
		HandleToObject[self.handle] = nil
	end
end

local ResolveMap = ResolveMap
function Player:GetMapPlayer(map)
	map = ResolveMap(map)
	return map and map.MapPlayers[self]
end

-- GameOver support

function Player:CheckForGameOver()
end

function CheckForGameOver()
	for _, player in ipairs(Players) do
		if not player.game_over then
			player.game_over = player:CheckForGameOver() or false
			if player.game_over then
				Msg("GameOver", player, player.game_over)
			end
		end
	end
end

GameTimeRepeat("UpdateGameOver", 2000, function(delta)
	if delta then
		CheckForGameOver()
	end
end)

function OnMsg.CanSaveGameQuery(query, request)
	if not Platform.developer and UIPlayer and UIPlayer.game_over then
		query.game_over = true
	end
end


----- PlayerObject - an object on the map that belongs to a player

DefineClass.PlayerObject = {
	__parents = { "Object" },
	properties = {
		{ id = "player", editor = "object", default = false, read_only = true, },
	},
}

function PlayerObject:PostLoad(reason)
	if Game and reason ~= "undo" then -- loading a map saved in game mode
		self:MakeSync()
		self:OnSetPlayer(self.player, false)
	end
end

function PlayerObject:GetMapPlayer()
	local map = self:GetMap()
	return map and map.MapPlayers[self.player]
end

RecursiveCallMethods.OnSetPlayer = true
PlayerObject.OnSetPlayer = empty_func

function PlayerObject:SetPlayer(player)
	local old_player = self.player
	if old_player == player then return end
	self.player = player
	self:OnSetPlayer(player, old_player)
end


-----

function CreatePlayerObjects()
	return { Player:new({ handle = 1 }) }
end

function OnMsg.NewGame(game)
	local players = CreatePlayerObjects()
	for _, player in ipairs(players) do
		Msg("PlayerInit", player)
	end
	SetPlayers(players)
end

function OnMsg.DoneGame()
	DoneObjects(Players)
end

function SetPlayers(players, ui_player)
	Players = players or {}
	UIPlayer = ui_player or players and players[1] or false
	Msg("SetPlayers", players)
end

function ResolveEventPlayer(obj, context)
	if type(obj) == "number" then
		obj = Players and Players[obj]
	end
	return obj and rawget(obj, "player") or context and rawget(context, "player") or Players and Players[1] or obj
end


----- MapPlayer - an object created per-map, per-player to contain map/player specific data

MapVar("MapPlayers", {}) -- the MapPlayers corresponding to Player
MapVar("UIMapPlayer", false) -- the MapPlayer corresponding to the UIPlayer on the map

DefineClass.MapPlayer = {
	__parents = { "PlayerObject", },
}

function MapPlayer:GetMapPlayer()
	return self
end

function CreateMapPlayer(player, map_slot)
	return MapPlayer:new({ player = player }, map_slot)
end

-- create MapPlayers at the end of Msg.NewMap
function OnMsg.Autorun() -- hook the handler below after everything else
function OnMsg.NewMap(map, mapdata)
	if HasGameLogic(map) then
		local map_slot = map.slot
		local ui_player = UIPlayer and UIPlayer.player
		for i, player in ipairs(Players) do
			local map_player = player and CreateMapPlayer(player, map_slot) or false
			if map_player then
				Msg("MapPlayerInit", map_player, map)
			end
			map.MapPlayers[i] = map_player
			map.MapPlayers[player] = map_player
			if player == ui_player then
				map.UIMapPlayer = map_player
			end
		end
	end
end
end
