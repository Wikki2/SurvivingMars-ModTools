function DefineSequenceList(list_name, list_props, sequence_props, menu, menu_name, shortcut)
	DefineClass[list_name] = {
		__parents = { "SequenceList" },
		properties = list_props,
		
		ContainerClass = list_name .. "Sequence",
		EditorMenubar = menu,
		EditorMenubarName = menu_name,
		EditorShortcut = shortcut,
	}
	DefineClass[list_name .. "Sequence"] = {
		__parents = { "Sequence" },
		properties = sequence_props,
	}

--[=[
	function OnMsg.ClassesBuilt()
			local list = ClassDescendantsList("SequenceAction", function (name, class)
				return class.Menu and class.MenuName and (not class.RestrictToList or class.RestrictToList == list_name)
			end)
			
			local list_editor = g_Classes[list_name]
			rawset(list_editor, "PropEditorActions", table.copy(SequenceList.PropEditorActions))
			
			table.sort(list, function(a,b)
				local a1 = g_Classes[a]
				local a2 = g_Classes[b]
				local m1 = IsT(a1.Menu) and _InternalTranslate(a1.Menu) or a1.Menu
				local m2 = IsT(a2.Menu) and _InternalTranslate(a2.Menu) or a2.Menu
				if m1 == m2 then
					local s1 = tostring(a1.MenuSection)
					local s2 = tostring(a2.MenuSection)
					if s1 == s2 then
						local n1 = IsT(a1.MenuName) and _InternalTranslate(a1.MenuName) or a1.MenuName
						local n2 = IsT(a2.MenuName) and _InternalTranslate(a2.MenuName) or a2.MenuName
						return n1 < n2
					else
						return s1 < s2
					end
				else
					return m1 < m2
				end
				return m1 < m2 or m1 == m2 and tostring(a1.MenuSection) < tostring(a2.MenuSection)
			end)
			
			local last_menu, last_section = 1
			for i = 1, #list do
				local action = g_Classes[list[i]]
				if last_menu ~= action.Menu then
					last_section = 1
					last_menu = action.Menu
				end
				if last_section ~= action.MenuSection then
					table.insert(list_editor.PropEditorActions, {
						view = 1,
						menu = action.Menu,
						"---",
						false,
					})
					last_section = action.MenuSection
				end
				assert( action.MenuName )
				table.insert(list_editor.PropEditorActions, {
					menu = action.Menu,
					class = action.class,
					view = 1,
					action.MenuName,
					"NewAction",
					action.Shortcut,
					action.Button,
					no_translate = not action.PropertyTranslation,
				})
			end
		end,
	end
--]=]
end

DefineClass.SequenceList = {
	__parents = { "Preset" },

	properties = {
		{ id = "seed", name = "Seed", editor = "number", default = 0, help = "If seed is 0 the sequence list will use a random seed."},
		{ id = "sync", name = "Sync", editor = "bool", default = true, },
		{ id = "autostart", name = "Autostart", editor = "bool", default = false, help = "Should we start the autostart sequences in this list automatically?"},
		{ id = "singleton", name = "Singleton", editor = "bool", default = true, help = "Non-singleton lists can be started multiple times in different players."},
		{ id = "logsize", name = "Log size", editor = "number", default = 100, developer = true, dont_save = true, help = "Set the size of history log."},
	},

	ContainerClass = "Sequence",
	ContainerTree = true,
	StoreAsTable = false,
	SingleFile = false,
	HasGroups = false,

	EditorMenubar = "Scripting",
	NoInstances = true,

	user_sequence_list = false, -- set for challenges; changes Eval semantics to only accept registers and numbers
	search_pattern = "",
	history_log = empty_table,
	history_count = 0,
}

function SequenceList:MatchSeq(seq)
	local pattern = string.lower(self.search_pattern)
	if pattern == "" then
		return false
	end
	for i=1,#seq do
		local descr = string.lower(seq[i]:ShortDescription())
		if string.find(descr, pattern, 1, true) then
			return true
		end
	end
	return false
end

function SequenceList:GetEditorItemText()
	local text = self.name .. (self.autostart and " [A]" or "")
	local seq_player = GetSequenceListPlayerForDebug(self)
	return seq_player and (seq_player:IsRunning() and SequenceMarkup_CurrentLine(text) or SequenceMarkup_ExecutedLine(text)) or text
end

function SequenceList:HasSequence(seq)
	return table.find(self, seq)
end

function SequenceList:Refresh()
	PropEditorObjChanged(self)
end

function SequenceList:ReflectObjectIDChange(action, type, old_value, new_value)
	local seq_local_id = old_value:sub(1, 1) ~= "_" and new_value:sub(1, 1) ~= "_"
	for i = 1, #self do
		local seq = self[i]
		if not seq_local_id or table.find(seq, action) then
			for j = 1, #seq do
				local action = seq[j]
				local props = action:GetProperties()
				for k = 1, #props do
					local property = props[k]
					local types = property.refs_object_of_type
					if types then
						for l = 1, #types do
							local value = action:GetProperty(property.id)
							if types[l] == type and value == old_value then
								action:SetProperty(property.id, new_value)
							end
						end
					end
				end
			end
		end
	end
end

function SequenceList:Dump()
	local filename = self.file_name .. ".trans.txt"
	local f = io.open(filename, "w")
	if not f then
		return
	end
	
	for i = 1, #self do
		local seq = self[i]
		for k = 1, #seq do
			local action = seq[k]
			if action:Dump(f, seq) then
				f:write("\n\n")
			end
		end
	end
	
	f:close()
	
	print(string.format("Translation texts saved to '%s'.", filename))
end

if FirstLoad then
	Scenarios = {}
end

function OnMsg.DataLoaded()
	Scenarios = PresetArray("Scenario")
	for i, scenario in ipairs(Scenarios) do
		Scenarios[scenario.id] = scenario
	end
end

function OnMsg.DoneMap()
	StopScenarios()
end

function StopScenarios()
	for i, scenario in ipairs(Scenarios) do
		StopAllSequenceListPlayers(scenario)
	end
end

function StartScenarios()
	for i, slist in ipairs(Scenarios) do
		if slist.autostart and slist.singleton then
			StartSequenceList(slist)
		end
	end
end

-- does DefineClass.Scenario = { ... }
DefineSequenceList("Scenario", {
	{ category = "Misc", id = "Dlc", name = "Dlc", editor = "dropdownlist", default = "", items = DlcCombo() },
	{ id = "loc_section", name = "Loc Section", editor = "text", translate = true, default = T{""}, context = SectionContext },
}, {}, "Scripting", "Scenarios")

Scenario.GlobalMap = "ScenarioMap"

if Platform.editor then

function OnMsg.ClassesBuilt()
	-- !!! table.insert(Scenario.PropEditorActions, 	{ "Skip Current Action"      , "UISkip"       , false         , "override", {"SequenceList"}})
	-- !!! table.insert(Scenario.PropEditorActions, 	{ "Force Start Sequence"     , "UIStartSequence", "Ctrl-F5"   , "play"    , {"SequenceList"}})
	-- !!! table.insert(Scenario.PropEditorActions, 	{ "Force Stop Sequence"      , "UIStopSequence", "Shift-F5"   , "stop"    , {"SequenceList"}})
end

end
