----- GameStateDef

DefineClass.GameStateDef = {
	__parents = { "DisplayPreset", "PresetWithTags" },
	properties = {
		{ id = "ShowInFilter", name = "Show in filters", 
			editor = "bool", default = true, },
		{ id = "PlayFX", name = "Play FX", 
			editor = "bool", default = true, },
		{ id = "MapState", name = "Is map state", help = "Map states are removed when exiting a map", 
			editor = "bool", default = true, },
		{ id = "PersistInSaveGame", name = "Persist in save game", 
			editor = "bool", default = false, },
		{ id = "Gossip", name = "Gossip", help = "Send gossip on state change", 
			editor = "bool", default = false, },
		{ id = "GroupExclusive", name = "Exclusive for the group", help = "When set, removes any other game states from the same group", 
			editor = "bool", default = false, },
		{ id = "Color", name = "Color", help = "Used for easier visual identification of the game state in editors", 
			editor = "color", default = 4278190080, },
		{ id = "Icon", name = "Icon", 
			editor = "ui_image", default = false, },
		{ id = "AutoSet", name = "Auto set", help = "State is recalculated on every GameStateChange", 
			editor = "nested_list", default = false, base_class = "Condition", },
		{ category = "Debug", id = "CurrentState", name = "Current state", 
			editor = "bool", default = false, dont_save = true, },
	},
	HasSortKey = true,
	GlobalMap = "GameStateDefs",
	EditorMenubarName = "Game States",
	EditorMenubar = "Editors.Lists",
	EditorViewPresetPostfix = Untranslated("<select(AutoSet,'',' [autoset]')><select(CurrentState,'',' [on]')>"),
}

function GameStateDef:GetCurrentState()
	return GameState[self.id]
end

function GameStateDef:SetCurrentState(state)
	return ChangeGameState(self.id, state)
end

function GameStateDef:OnDataUpdated()
	RebuildAutoSetGameStates()
end

----- GameStateDef PlayFX

function OnMsg.GameStateChanged(changed)
	local fx
	for state, active in pairs(changed) do
		local def = GameStateDefs[state]
		if def and def.PlayFX then
			fx = fx or {}
			fx[#fx + 1] = state
			fx[state] = active
		end
	end
	if not fx then return end
	table.sort(fx)
	-- as certain FX depend on game states, delay the actual FX trigger to allow all of the game state changes to be invoked
	CreateGameTimeThread(function(fx)
		for _, state in ipairs(fx) do
			if fx[state] then
				PlayFX(state, "start")
			else
				PlayFX(state, "end")
			end
		end
	end, fx)
end

function OnMsg.GatherFXActions(list)
	ForEachPreset("GameStateDef", function(state, group, list)
		if state.PlayFX then
			list[#list + 1] = state.id
		end
	end, list)
end

----- GameStateDef GetGameStateFilter

function GetGameStateFilter()
	return ForEachPreset("GameStateDef", function(state, group, items)
		if state.ShowInFilter then
			items[#items + 1] = state.id
		end
	end, {})
end

----- GameStateDef MapState

function OnMsg.DoneMap()
	local map_states = ForEachPreset("GameStateDef", function(state, group, map_states, GameState)
		if state.MapState and GameState[state.id] then
			map_states[state.id] = false
		end
	end, {}, GameState)
	ChangeGameState(map_states)
end

----- GameStateDef Persist

function OnMsg.PersistSave(data)
	local persisted_gamestate = {}
	ForEachPreset("GameStateDef", function(state, group, persisted_gamestate, GameState)
		if state.PersistInSaveGame and GameState[state.id] then
			persisted_gamestate[state.id] = true
		end
	end, persisted_gamestate, GameState)
	if next(persisted_gamestate) then
		data.GameState = persisted_gamestate
	end
end

function OnMsg.PersistLoad(data)
	local persisted_gamestate = data.GameState or empty_table
	ForEachPreset("GameStateDef", function(state, group, persisted_gamestate, GameState)
		if state.PersistInSaveGame then
			GameState[state.id] = persisted_gamestate[state.id] or false
		end
	end, persisted_gamestate, GameState)
end


----- Scripting

DefineClass.ScriptCheckGameState = {
	__parents = { "ScriptCondition", },
	
	properties = {
		{ id = "GameState", name = "Game state", 
			editor = "preset_id", default = "", preset_class = "GameStateDef", required = true, },
	},
	HasNegate = true,
	EditorView = Untranslated("Game state <u(GameState)> is active"),
	EditorViewNeg = Untranslated("Game state <u(GameState)> not active"),
	EditorName = "Check game state",
	EditorSubmenu = "Conditions",
	Documentation = "Checks if a game state is active.",
	CodeTemplate = "GameState[self.GameState]",
}


DefineClass.ScriptChangeGameState = {
	__parents = { "ScriptSimpleStatement", },
	
	properties = {
		{ id = "GameState", name = "Game state", 
			editor = "preset_id", default = "", preset_class = "GameStateDef", required = true, },
		{ id = "Value",
			editor = "bool", default = false, },
	},
	EditorView = Untranslated("<select(Value,'Remove','Add')> game state <GameState>"),
	EditorName = "Add/remove game state",
	EditorSubmenu = "Effects",
	Documentation = "Add or remove a game state, defined in a GameRuleDef.",
	CodeTemplate = "ChangeGameState(self.GameState, self.Value)",
}


----- Global code

if FirstLoad then
	GameState = {}
end

if FirstLoad then
GameStateNotifyThread = false
AutoSetGameStates = false
end

function RebuildAutoSetGameStates()
	AutoSetGameStates = ForEachPreset("GameStateDef", function(state_def, group, states)
		if #state_def.AutoSet > 0 then
			states[#states + 1] = state_def.id
		end
	end, {})
end

function ChangeGameState(state_descr, state)
	local changed
	local GameState = GameState
	if type(state_descr) == "table" then
		for state_id, state in pairs(state_descr) do
			if (GameState[state_id] or false) ~= state then
				changed = changed or {}
				changed[state_id] = state
				GameState[state_id] = state or nil
			end
		end
	elseif (state_descr or "") ~= "" then
		state = state or false
		if (GameState[state_descr] or false) ~= state then
			changed = {[state_descr] = state}
			GameState[state_descr] = state or nil
		end
	end
	
	if changed then
		local GameStateDefs = GameStateDefs
		-- AutoSet
		for _, state_id in ipairs(AutoSetGameStates) do
			local state_def = GameStateDefs[state_id]
			if state_def then
				local state = EvalConditionList(state_def.AutoSet, state_def) or false
				if (GameState[state_id] or false) ~= state then
					assert(changed[state_id] == nil) -- an AutoSet state overwriting ChangeGameState call
					changed[state_id] = state
					GameState[state_id] = state or nil
				end
			end
		end
		-- GroupExclusive
		local excluded
		for state_id, state in pairs(GameState) do
			local state_def = GameStateDefs[state_id]
			if state and state_def and state_def.GroupExclusive then
				local group = state_def.group
				for other_id, other_state in sorted_pairs(changed) do
					if other_state and other_id ~= state_id then
						local other_state_def = GameStateDefs[other_id] 
						if other_state_def and other_state_def.group == group then
							assert(not changed[state_id]) -- Adding two states from the same exclusive group, undefined result
							changed[state_id] = false
							excluded = true
							break
						end
					end
				end
			end
		end
		-- GameState was not changed above because we were iterating on it
		for state_id, state in pairs(excluded and changed) do
			if not state then
				GameState[state_id] = nil
			end
		end

		Msg("GameStateChanged", changed)
		GameStateNotifyThread = GameStateNotifyThread or CreateRealTimeThread(function()
			Msg("GameStateChangedNotify")
			GameStateNotifyThread = false
		end)
	end
	return changed
end

function WaitGameState(states)
	while not MatchGameState(states) do
		WaitMsg("GameStateChanged")
	end
end

function MatchGameState(states)
	local GameState = GameState
	for state, active in pairs(states) do
		local game_state_active = GameState[state] or false
		if active ~= game_state_active then
			return
		end
	end
	
	return true
end

function GetMismatchGameStates(states)
	local GameState = GameState
	local curr_states, mismatches = {}, {}

	for state, active in pairs(GameState) do
		if GameStateDefs[state] then
			curr_states[#curr_states + 1] = state
		end
	end

	for state, active in pairs(states) do
		local game_state_active = GameState[state] or false
		if active ~= game_state_active then
			mismatches[#mismatches + 1] = state
		end
	end
	return string.format("Result: %s\nCurrent states: %s\n%s%s",
		not (#mismatches > 0), 
		table.concat(curr_states, ", "), 
		(#mismatches > 0) and "\nMismatches: " or "No mismatches", table.concat(mismatches, ", "))
end

function OnMsg.BugReportStart(print_func)
	local states = {}
	for state, active in pairs(GameState) do
		if active then
			if type(active) ~= "boolean" then
				state = state .. " (" .. tostring(active) .. ")"
			end
			states[#states + 1] = state
		end
	end
	if #states > 0 then
		table.sort(states)
		print_func("GameState:", table.concat(states, ", "), "\n")
	end
end
