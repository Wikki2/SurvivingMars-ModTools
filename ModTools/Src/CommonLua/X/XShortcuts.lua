if FirstLoad then
	XShortcutsTarget = false
	XShortcutsThread = false
	XShortcutsModeExitFunc = empty_func
end

function ReloadShortcuts()
	XShortcutsThread = XShortcutsThread or CreateRealTimeThread(function()
		if not XShortcutsTarget then
			XShortcutsTarget = DeveloperInterface:new({}, terminal.desktop)
			XShortcutsTarget:SetUIVisible(false)
			XShortcutsTarget:Open()
		end
		if not Platform.ged then
			WaitDataLoaded()
			-- Wait for default action shortcuts from AccountStorage.Shortcuts
			while not AccountStorage and not PlayWithoutStorage() do
				WaitMsg("AccountStorageChanged")
			end
		end
		ReloadShortcutsImmediate()
		NonBindableKeys = GatherNonBindableKeys()
	end)
end
ReloadShortcuts()

function OnMsg.DataChanged(classes)
	if not classes or classes.XTemplate or classes.XDef then
		ReloadShortcuts()
	end
end

local s_XDef_Shortcuts = {
	"CommonShortcuts",
	"HGShortcuts",
	"GedShortcuts",
}

function ReloadShortcutsImmediate()
	PauseInfiniteLoopDetection("ReloadShortcuts")
	table.clear(XShortcutsTarget.actions)
	table.clear(XShortcutsTarget.shortcut_to_actions)
	table.clear(XShortcutsTarget.menubar_actions)
	table.clear(XShortcutsTarget.toolbar_actions)
	
	if Platform.ged then
		if XTemplates.CommonShortcuts then
			XTemplateSpawn("CommonShortcuts", XShortcutsTarget)
		end
		if XTemplates.GedShortcuts then
			XTemplateSpawn("GedShortcuts", XShortcutsTarget)
		end
		for _, shortcuts in ipairs(s_XDef_Shortcuts) do
			local class = g_Classes[shortcuts]
			if class then
				procall(class.new, class, nil, XShortcutsTarget)
			end
		end
	else
		ForEachPresetInGroup("XTemplate", "Shortcuts", function(preset)
			XTemplateSpawn(preset.id, XShortcutsTarget)
		end)
		ForEachPresetInGroup("XDef", "Shortcuts", function(preset)
			local class = g_Classes[preset.id]
			if class then
				procall(class.new, class, nil, XShortcutsTarget)
			end
		end)
		Msg("Shortcuts", XShortcutsTarget)
	end

	ResumeInfiniteLoopDetection("ReloadShortcuts")
	Msg("ShortcutsReloaded")
	XShortcutsTarget:UpdateToolbar()
	XShortcutsThread = false
end

function XDumpShortcuts(filename)
	local shortcut_to_actions = {}
	local action_to_shortcuts = {}
	local function Add(action, shortcut)
		if (shortcut or "") == "" then
			return
		end
		local name = action.ActionName or ""
		if name == "" then
			name = action.ActionId or "?"
		end
		if IsT(name) then
			name = TTranslate(name, action)
		end
		local menu = action.ActionMenubar or ""
		if menu ~= "" then
			name = name .. " (" .. menu .. ")"
		end
		shortcut_to_actions[shortcut] = table.create_add_unique(shortcut_to_actions[shortcut], name)
		action_to_shortcuts[name] = table.create_add_unique(action_to_shortcuts[name], shortcut)
	end
	for _, action in ipairs(XShortcutsTarget:GetActions()) do
		Add(action, action.ActionShortcut)
		Add(action, action.ActionShortcut2)
	end
	
	local list = {}
	for shortcut, actions in pairs(shortcut_to_actions) do
		list[#list + 1] = shortcut .. ": " .. table.concat(actions, ", ")
	end

	table.sort(list, function(a, b) 
		local function Sort(a, b)
			local order = {"Alt", "Ctrl", "Shift"}
			local a_first_key = string.match(a, "[^-]+")
			local b_first_key = string.match(b, "[^-]+")

			if not a_first_key and not b_first_key then -- Handle shortcuts that start with -
				if #a == #b then
					return b > a
				end
				return #b > #a
			elseif not a_first_key then
				return false
			elseif not b_first_key then
				return true
			end
			
			if a_first_key == a and b_first_key == b then -- Single key shortcuts
				if #a == #b then
					return b > a
				end
				return #b > #a
			elseif a_first_key == a then 
				return true
			elseif b_first_key == b then 
				return false
			end 
	
			for _, pref in ipairs(order) do 
				if a_first_key == pref and b_first_key == pref then
					return Sort(string.match(a, "-.+"):sub(2, -1), string.match(b, "-.+"):sub(2, -1))
				elseif a_first_key == pref then 
					return true
				elseif b_first_key == pref then
					return false
				end
			end
		end
		return Sort(string.match(a, ".+:"):sub(1, -2), string.match(b, ".+:"):sub(1, -2)) 
	end)

	local shortcut_to_actions_result = table.concat(list, "\n")
	
	local list = {}
	for name, shortcuts in pairs(action_to_shortcuts) do
		list[#list + 1] = name .. ": " .. table.concat(shortcuts, ", ")
	end
	table.sort(list)
	local action_to_shortcuts_result = table.concat(list, "\n")
	
	local result = {
		"Shortcut to Actions:\n",
		"----------------------------------------------------------------------------------\n",
		"\n",
		shortcut_to_actions_result,
		"\n\n\n\n\n\n\n\n\n\n\n\n\n\n",
		"Action to Shortcuts:\n",
		"----------------------------------------------------------------------------------\n",
		"\n",
		action_to_shortcuts_result
	}
	filename = filename or "XShortcuts.txt"
	AsyncStringToFile(filename, result)
	OpenTextFileWithEditorOfChoice(filename)
end

function XShortcutsSetMode(mode, exit_func)
	if XShortcutsTarget and XShortcutsTarget:GetActionsMode() ~= mode then
		XShortcutsTarget:SetActionsMode(mode)
		XShortcutsTarget:SetUIVisible(mode == "Editor")
		local old_exit_func = XShortcutsModeExitFunc
		XShortcutsModeExitFunc = exit_func or empty_func
		old_exit_func()
	end
end

function SplitShortcut(shortcut)
	local keys
	if shortcut ~= "" then
		keys = string.split(shortcut, "-")
		local count = #keys
		--fix for when the last key is "-" or "Numpad -"
		if keys[count] == "" then
			keys[count] = nil
			keys[count-1] = keys[count-1] .. "-"
		end
	end
	return keys or {}
end

if FirstLoad then
	s_XShortcutsTargetCache = {}
end

function GetShortcuts(action_id) --cpy paste from sim/ui/shortcuts
	local action = s_XShortcutsTargetCache[action_id]
	if not action then
		action = XShortcutsTarget and XShortcutsTarget:ActionById(action_id)
		s_XShortcutsTargetCache[action_id] = action
	end
	local saved = AccountStorage and AccountStorage.Shortcuts[action_id]
	if saved or action then
		local shortcut = (saved and saved[1]) or (action and action.ActionShortcut)
		local shortcut2 = (saved and saved[2]) or (action and action.ActionShortcut2)
		local shortcut_gamepad = (saved and saved[3]) or (action and action.ActionGamepad)
		if (shortcut or "") ~= "" or (shortcut2 or "") ~= "" or (shortcut_gamepad or "") ~= "" then
			return {shortcut, shortcut2, shortcut_gamepad}
		end
	end
	return false
end

function GetGamepadShortcut(action_id)
	local shortcuts = GetShortcuts(action_id)
	return shortcuts and shortcuts[3]
end

function OnMsg.ShortcutsReloaded()
	s_XShortcutsTargetCache = {}
end

function CheckShortcutBinding(binding, shortcut_id)
	return table.find(GetShortcuts(shortcut_id) or empty_table, binding)
end