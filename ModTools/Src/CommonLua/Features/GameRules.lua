----- GameRuleDef

DefineClass.GameRuleDef = {
	__parents = { "Preset", "DisplayPreset", "MsgReactionsPreset" },
	properties = {
		{ id = "init_as_active", name = "Active by default", 
			editor = "bool", default = false, },
		{ id = "option", name = "Add as option", 
			editor = "bool", default = false, },
		{ id = "ResetRuleOnNewMap", name = "Reset rule on new map", 
			editor = "bool", default = false, },
		{ id = "DisableAchievements", name = "Disable unlocking achievements", 
			editor = "bool", default = false, },
		{ id = "exclusionlist", name = "Exclusion List", help = "List of other game rules that are not compatible with this one. If this rule is active the player won't be able to enable the rules in the exclusion list.", 
			editor = "preset_id_list", default = {}, preset_class = "GameRuleDef", item_default = "", },
		{ category = "Effects", id = "OnActivate", name = "On activate", editor = "script", default = false,
			params = "self, map", help = "Called when a map is loaded and this rule is active or when added while on the map." },
		{ category = "Effects", id = "OnDeactivate", name = "On deactivate", editor = "script", default = false,
			params = "self, map", help = "Called while on the map and the rule is active." },
	},
	HasGroups = false,
	HasSortKey = true,
	HasParameters = true,
	GlobalMap = "GameRuleDefs",
	EditorMenubarName = "Game Rules",
	EditorIcon = "CommonAssets/UI/Icons/bullet list.png",
	EditorMenubar = "Editors.Lists",
	Documentation = "Defines a new game rule that can be activated by players when starting a new game.",
}

DefineModItemPreset("GameRuleDef", { EditorName = "Game rule", EditorSubmenu = "Gameplay" })

function GameRuleDef:IsCompatible(active_rules)
	local exclusions = table.invert(self.exclusionlist or empty_table)
	local id = self.id
	for rule_id in pairs(active_rules) do
		if exclusions[rule_id] or table.find(GameRuleDefs[rule_id].exclusionlist or empty_table, id) then
			return false
		end
	end
	return true
end

function IsGameRuleActive(rule_id)
	local game = Game
	return (game and game.game_rules or empty_table)[rule_id]
end

function OnMsg.NewMapLoaded(map, mapdata)
	if not mapdata.GameLogic or not Game then return end
	ForEachPreset("GameRuleDef", function(rule)
		if IsGameRuleActive(rule.id) and rule.OnActivate then
			rule:OnActivate(map)
		end
	end)
end

function OnMsg.PreNewMap(map, mapdata)
	for rule_id in pairs(Game and Game.game_rules) do
		local rule_def = GameRuleDefs[rule_id]
		if rule_def and rule_def.ResetRuleOnNewMap then
			Game:RemoveGameRule(rule_id)
		end
	end
end

function OnMsg.UnableToUnlockAchievementReasons(reasons, achievement)
	for rule_id in pairs(Game and Game.game_rules) do
		local rule_def = GameRuleDefs[rule_id]
		if rule_def and rule_def.DisableAchievements then
			reasons["game rule: " .. rule_id] = true
		end
	end
end


----- ScriptCheckGameRule

DefineClass.ScriptCheckGameRule = {
	__parents = { "ScriptCondition", },
	
	properties = {
		{ id = "Rule",
			editor = "preset_id", default = false, preset_class = "GameRuleDef", },
	},
	HasNegate = true,
	EditorView = Untranslated("Game rule <Rule> is active"),
	EditorViewNeg = Untranslated("Game rule <Rule> is not active"),
	EditorName = "Check game rule",
	EditorSubmenu = "Conditions",
	Documentation = "Checks if a game rule is active.",
	CodeTemplate = "IsGameRuleActive(self.Rule)",
}


----- ScriptAddRemoveGameRule

DefineClass.ScriptAddRemoveGameRule = {
	__parents = { "ScriptSimpleStatement", },
	
	properties = {
		{ id = "Rule",
			editor = "preset_id", default = false, preset_class = "GameRuleDef", },
		{ id = "Action", 
			editor = "choice", default = "add", items = function (self) return { "add", "remove" } end, },
	},
	EditorName = "Add/remove game rule",
	EditorSubmenu = "Effects",
	Documentation = "Add or remove a game rule, defined in a GameRuleDef.",
}

function ScriptAddRemoveGameRule:GetEditorView()
	if not self.Rule then return "Game rule not selected" end
	if self.Action == "add" then
		return string.format("Add game rule %s", self.Rule)
	elseif self.Action == "remove" then
		return string.format("Remove game rule %s", self.Rule)
	end
end

function ScriptAddRemoveGameRule:GenerateCode(pstr, indent)
	if not self.Rule then return end
	pstr:append(indent)
	if self.Action == "add" then
		pstr:appendf("Game:AddGameRule('%s')\n", self.Rule)
	elseif self.Action == "remove" then
		pstr:appendf("Game:RemoveGameRule('%s')\n", self.Rule)
	end
end
