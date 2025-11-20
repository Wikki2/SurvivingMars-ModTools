function ReloadGameRules()
	MissionParams.idGameRules.items = PresetArray("GameRuleDef")
end

AppendClass.GameRuleDef = {
	__parents = { "GameEffectsContainer" },
	properties = {
		{ id = "challenge_mod", name = "Challenge Mod (%)", 
			editor = "number", default = 0, },
	},
}

function GameRuleDef:IsEnabled()
	local sponsor = Presets.MissionSponsorPreset.Default[g_CurrentMissionParams.idMissionSponsor]
	if sponsor and table.find(sponsor.incompatible_game_rules, self.id) then
		return false
	end
	local commander = Presets.CommanderProfilePreset.Default[g_CurrentMissionParams.idCommanderProfile]
	if commander and table.find(commander.incompatible_game_rules, self.id) then
		return false
	end
	return true
end

function GameRuleDef:GetDisabledText()
	local items = {}
	local sponsor = Presets.MissionSponsorPreset.Default[g_CurrentMissionParams.idMissionSponsor]
	if sponsor and table.find(sponsor.incompatible_game_rules, self.id) then
		items[#items + 1] = TLookupTag("<red>") .. T(3474, "Mission Sponsor") .. ": " .. sponsor.display_name .. TLookupTag("</red>")
	end
	local commander = Presets.CommanderProfilePreset.Default[g_CurrentMissionParams.idCommanderProfile]
	if commander and table.find(commander.incompatible_game_rules, self.id) then
		items[#items + 1] = TLookupTag("<red>") .. T(3478, "Commander Profile") .. ": " .. commander.display_name ..  TLookupTag("</red>")
	end
	return table.concat(items, "\n")
end


function GameEffectsContainer:EffectsGatherTech(techs)
	for _, effect in ipairs(self) do
		if IsKindOf(effect, "Effect_GrantTech") then
			techs[effect.Research] = true
		end
	end
end

function ResetAllGameRules()	
	local rules = g_CurrentMissionParams.idGameRules
	for rule_id, rule in pairs(rules) do
		local rule_def = GameRuleDefs[rule_id]		
		if rule_def then
			rules[rule_id] = nil
		end
	end
	ObjModified(g_TitleObj)
end

function ToggleGameRule(id, dialog)
	local rules = g_CurrentMissionParams.idGameRules
	if rules[id] then
		rules[id] = nil
		ObjModified(g_TitleObj)
		return false
	else
		rules[id] = true
		for rule_id,_ in pairs(rules) do
			for _, excl_id in ipairs(GameRuleDefs[rule_id].exclusionlist) do
				rules[excl_id] = nil
			end
		end
		UpdateGameRulesList(dialog)
		ObjModified(g_TitleObj)
		
		if id == "NoPolitics" then
			local obj = GetDialogContext(dialog)
			if g_CurrentMissionParams.idMissionSponsor == "AssemblyOfPlanets" then
				local new_value = random_mission_params.idMissionSponsor and GetRandomMissionParam("idMissionSponsor") or "IMM"
				if obj then
					SetProperty(obj, "idMissionSponsor", new_value)
				end
				g_CurrentMissionParams.idMissionSponsor = new_value
			end
			if g_CurrentMissionParams.idCommanderProfile == "politician" then
				local new_value = random_mission_params.idCommanderProfile and GetRandomMissionParam("idCommanderProfile") or "rocketscientist"
				if obj then
					SetProperty(obj, "idCommanderProfile", new_value)
				end
				g_CurrentMissionParams.idCommanderProfile = new_value
			end
		end
		
		return true
	end
end

function UpdateGameRulesList(dialog)
	for k,v in ipairs(dialog) do
		if IsKindOf(v[1], "XTextButton") then
			v[1]:UpdateImage()
		end
	end
end

function CalcGameRulesChallengeMod(new_rule)
	local mod = 0
	local rules = g_CurrentMissionParams.idGameRules or empty_table
	for rule_id,_ in pairs(rules) do
		mod = mod + (GameRuleDefs[rule_id] and GameRuleDefs[rule_id].challenge_mod or 0)
		if new_rule and rule_id == new_rule then
			new_rule = nil
		end
	end
	local new_rule_mod = GameRuleDefs[new_rule] and GameRuleDefs[new_rule].challenge_mod or 0
	return mod + new_rule_mod
end

function GetGameRuleIncompatibleText(id)
	local preset = GameRuleDefs[id]
	local disabled_text = preset:GetDisabledText()
	if (disabled_text or "") ~= "" then
		return "\n\n" .. disabled_text
	end
	local names = {}
	local rules = g_CurrentMissionParams.idGameRules
	ForEachPreset("GameRuleDef", function(rule)
		if rule.id ~= id then
			if table.find(rule.exclusionlist, id) then
				names[rule.id] = rule.display_name
			end
		else
			for _, exclusion in ipairs(rule.exclusionlist) do
				names[exclusion] = GameRuleDefs[exclusion] and GameRuleDefs[exclusion].display_name
			end
		end
	end)
	names = table.values(names)
	ForEachPreset("MissionSponsorPreset", function(sponsor)
		if table.find(sponsor.incompatible_game_rules, id) then
			names[#names + 1] = T(3474, "Mission Sponsor") .. ": " .. sponsor.display_name
		end
	end)
	ForEachPreset("CommanderProfilePreset", function(commander)
		if table.find(commander.incompatible_game_rules, id) then
			names[#names + 1] = T(3478, "Commander Profile") .. ": " .. commander.display_name
		end
	end)
	if not next(names) then
		return ""
	else
		return "\n\n"..T(3942, "Incompatible") .. T(807845040920, ":\n<bullet>") .. table.concat(names, T(558532534993, "\n<bullet>"))
	end
end

function GetGameRulesNames()
	local text = {}
	local rules = g_CurrentMissionParams.idGameRules or empty_table
	ForEachPreset("GameRuleDef", function(rule)
		if rules[rule.id] then
			text[#text + 1] = rule.display_name
		end
	end)
	return table.concat(text, "\n")
end

function IsGameRuleActive(rule)
	assert(DbgAreDlcsMissing() or GameRuleDefs[rule])
	return g_CurrentMissionParams.idGameRules and g_CurrentMissionParams.idGameRules[rule] and true or false
end

function OnMsg.UnableToUnlockAchievementReasons(reasons, achievement)
	for rule_id in pairs(g_CurrentMissionParams.idGameRules) do
		local rule_def = GameRuleDefs[rule_id]
		if rule_def and rule_def.DisableAchievements then
			reasons["game rule: " .. rule_id] = true
		end
	end
end

function GetCheckboxImage(state)
	return state and "UI/Icons/Research/researched.tga" or "UI/Common/mod_button.tga"
end