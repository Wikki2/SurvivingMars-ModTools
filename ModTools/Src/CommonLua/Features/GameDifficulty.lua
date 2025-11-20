----- GameDifficultyDef 

DefineClass.GameDifficultyDef = {
	__parents = { "MsgReactionsPreset", "DisplayPreset", },
	properties = {
		{ id = "effects", name = "Effects on NewMapLoaded", 
			editor = "nested_list", default = false, base_class = "Effect", all_descendants = true, auto_expand = true, },
	},
	HasGroups = false,
	HasSortKey = true,
	HasParameters = true,
	GlobalMap = "GameDifficulties",
	EditorMenubarName = "Game Difficulty",
	EditorIcon = "CommonAssets/UI/Icons/bullet list.png",
	EditorMenubar = "Editors.Lists",
	Documentation = "Creates a custom game difficulty and sets custom effects on the loaded map.\nHigher SortKey means the difficulty is consider 'harder'.",
}

DefineModItemPreset("GameDifficultyDef", { EditorName = "Game difficulty", EditorSubmenu = "Gameplay" })

function GameDifficultyDef:GetError()
	for _, game_diff_preset in pairs(GameDifficulties) do
		if game_diff_preset ~= self and game_diff_preset.SortKey == self.SortKey then
			return game_diff_preset.id .. " and " .. self.id .. " cannot share the same sort key!"
		end
	end
	table.find(GameDifficulties, "SortKey", self.SortKey)
end

function GetGameDifficulty()
	local game = Game
	return game and game.game_difficulty or false
end

function OnMsg.NewGame(game)
	local difficulty = GameDifficulties[GetGameDifficulty()]
	ExecuteEffectList(difficulty and difficulty.effects, game)
end

function AddDifficultyLootConditions()
	ForEachPreset("GameDifficultyDef", function(preset, group)
		local difficulty = preset.id
		LootCondition["Difficulty " .. difficulty] = function() return (Game and Game.game_difficulty) == difficulty end
	end)
end

OnMsg.DataChanged = AddDifficultyLootConditions

function IsDifficultyHarderThan(difficulty)
	local current_difficulty = GameDifficulties[GetGameDifficulty()]
	difficulty = GameDifficulties[difficulty or false] or difficulty
	if not current_difficulty or not difficulty then return end
	
	return current_difficulty.SortKey >= difficulty.SortKey
end


----- ScriptCheckDifficulty

DefineClass.ScriptCheckDifficulty = {
	__parents = { "ScriptCondition", },
	properties = {
		{ id = "Condition", editor = "choice", default = "==", items = { "==", "~=", ">=", "<=", ">", "<" } },
		{ id = "Difficulty", editor = "preset_id", default = "", preset_class = "GameDifficultyDef", required = true, },
	},
	EditorView = Untranslated("Game difficulty <Condition> <Difficulty>"),
	EditorName = "Check game difficulty",
	EditorSubmenu = "Conditions",
}

function ScriptCheckDifficulty:GenerateCode(pstr, indent)
	if self.Condition == "==" or self.Condition == "~=" then
		pstr:append(indent, "GetGameDifficulty() ", self.Condition, " \"", self.Difficulty, "\"")
	else
		pstr:append(indent, "DifficultyKey(GetGameDifficulty()) ", self.Condition, " DifficultyKey(\"", self.Difficulty, "\")")
	end
end

function DifficultyKey(difficulty)
	difficulty = GameDifficulties[difficulty or false] or difficulty
	return difficulty and difficulty.SortKey or -1
end
