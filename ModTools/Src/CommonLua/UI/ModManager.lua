if not config.Mods then return end

if FirstLoad then
	g_InitialMods = false
	g_ParadoxModsContextObj = false
	g_PopsDownloadModsQueue = false
	g_PopsDownloadModsScreenshotsQueue = false
	g_PopsRetrieveModDetailsThread = false
	g_PopsRateFlagThread = false
	g_PopsEnableModThread = false
	g_PopsDisableAllModsThread = false
	g_PdxModIdToHgModId = {}
end

local mods_print = CreatePrint{
	"PdxSDKMods",
	format = print_format,
	output = DebugPrint,
}

local function case_insensitive_pattern(pattern)
  -- find an optional '%' (group 1) followed by any character (group 2)
  local p = pattern:gsub("(%%?)(.)", function(percent, letter)
    if percent ~= "" or not letter:match("%a") then
      -- if the '%' matched, or `letter` is not a letter, return "as is"
      return percent .. letter
    else
      -- else, return a case-insensitive character class of the matched letter
      return string.format("[%s%s]", letter:lower(), letter:upper())
    end
  end)
  return p
end

function TurnModOn(id)
	table.insert_unique(AccountStorage.LoadMods, id)
end

function TurnModOff(id)
	table.remove_entry(AccountStorage.LoadMods, id)
end

function AllModsOff()
	table.clear(AccountStorage.LoadMods)
end

function ModsUIDialogStart()
	AccountStorage.LoadMods = AccountStorage.LoadMods or {}
	local initial_mods = AccountStorage.LoadMods
	--remove from account storage mods that have been removed from the machine
	for i = #initial_mods, 1, -1 do
		if not Mods[initial_mods[i]] then
			table.remove(initial_mods, i)
		end
	end
	g_InitialMods = table.copy(initial_mods)
end

local function ModsUIDialogClose(dialog)
	if dialog.window_state == "destroying" then
		OpenPreGameMainMenu()
	else
		dialog:SetMode("")
	end
	g_InitialMods = false
end

if FirstLoad then
	g_ModUsageAccepted = false
end

function ModsUIUsageAccepted(dialog)
	if LocalStorage.ModUsageAccepted or Platform.debug then
		return true
	end
	local choice = WaitQuestion(dialog, 
		T(6899, "Warning"), 
		T(511699471886, "Mods are player created software packages that modify your game experience. USE THEM AT YOUR OWN RISK! We do not examine, monitor, support or guarantee this user created content. You should take all precautions you normally take regarding downloading files from the Internet before using mods.\n") .. (Platform.playstation and T(160722486077, "Trophies are disabled when there are active mods.") or T(148842657335, "Achievements are disabled when there are active mods.")), 
		T(6900, "OK"), 
		T(4165, "Back"),
		nil,
		GetErrorTemplate(nil, "pdxsdk")
	)
	if choice ~= "ok" then
		return
	end
	LocalStorage.ModUsageAccepted = true
	SaveLocalStorage()
	return true
end

function ModsRestartApp(debug_mode)
	local cmd = GetAppCmdLine() or ""
	if not cmd:match("-nointro") then
		cmd = cmd .. " -nointro"
	end
	
	local modding_exe_tag = "Debug"
	local exe_name = GetExecFilename()
	if debug_mode and not string.find(exe_name, modding_exe_tag) then
		exe_name = string.gsub(exe_name, const.project, const.project .. modding_exe_tag)
	elseif not debug_mode and string.find(exe_name, modding_exe_tag) then
		exe_name = string.gsub(exe_name, const.project .. modding_exe_tag, const.project)
	end
	local executable_path = GetExecDirectory() .. exe_name
	
	if Platform.epic then
		cmd = EpicAddRefreshAuthTokenToCommandLine(cmd)
		EpicDone = empty_func -- Disable deinit so our auth tokens don't expire
	end
	
	printf("Restarting '%s' with command line '%s'.\n\n", executable_path, cmd)
	local err = AsyncExec(executable_path .. " " .. cmd, ".", false, false, nil, -1)
	if err then return err end
	
	quit()
end

function ModsUIDialogEnd(dialog)
	local new_mods = AccountStorage.LoadMods or empty_table
	ModsReloadDefs()
	if table.iequal(new_mods, g_InitialMods or empty_table) then
		ModsUIDialogClose(dialog)
		return
	end
	dialog:DeleteThread("warning")
	dialog:CreateThread("warning", function()
		SaveAccountStorage()
		local to_load = table.invert(new_mods)
		local old_mods = table.invert(g_InitialMods)
		for _,mod_id in ipairs(g_InitialMods) do
			if not to_load[mod_id] and old_mods[mod_id] and (not Mods[mod_id] or Mods[mod_id]:ShouldRestartOnUnload()) then
				if not Platform.pc then
					WaitMessage(dialog, 
						T(6899, "Warning"), 
						T(590187590602, "It is highly recommended to restart the game after unloading mods."),
						T(6900, "OK"), 
						nil,
						GetErrorTemplate(nil, "pdxsdk")
					)
				else
					local res = WaitQuestion(dialog, 
						T(6899, "Warning"), 
						T(590187590602, "It is highly recommended to restart the game after unloading mods."),
						T(746780041006, "Restart"), 
						T(1000909, "Cancel"),
						nil,
						GetErrorTemplate(nil, "pdxsdk")
					)
					if res == "ok" then
						ModsRestartApp()
					end
				end
				break
			end
		end
		LoadingScreenOpen("idLoadingScreen", "reload mods")
		ModsReloadItems()
		ModsUIDialogClose(dialog)
		LoadingScreenClose("idLoadingScreen", "reload mods")
	end)
end

local function ClearInstalledModsCorruptedStatus(update)
	local obj = g_ParadoxModsContextObj
	if obj then
		for _, mod in ipairs(obj.installed_mods) do
			mod.Corrupted = nil
			mod.Warning = nil
			mod.Warning_id = nil
			local browse_mod = table.find_value(obj.mods, "ModID", mod.ModID)
			if browse_mod then
				browse_mod.Corrupted = nil
				browse_mod.Warning = nil
				browse_mod.Warning_id = nil
			end
			mod:UpdateCorruptedStatus()
		end
	end
end

function ModsUIGetModCorruptedStatus(mod)
	if not mod then 
		return true, T(465820471849, "The Mod could not be downloaded."), "no_moddef"
	end
	
	--check for missing dependencies
	local dependency_data = ModDependencyGraph[mod.id]
	if dependency_data then
		local incompatible, soft_missing, hard_missing
		for _, dep in ipairs(dependency_data.outgoing_failed) do
			local dependency_mod = Mods[dep.id]
			local _, fail_reason = dep:ModFits(dependency_mod)
			if fail_reason == "no mod" or fail_reason == "different mod" then
				if dep.required then
					hard_missing = true
				else
					soft_missing = true
				end
			elseif fail_reason == "incompatible" then
				incompatible = true
			end
		end
		if hard_missing then
			return false, T(12446, "Missing dependency"), "hard_missing"
		elseif incompatible then
			return false, T(12606, "The required dependency is outdated"), "incompatible"
		elseif soft_missing then
			return false, T(12446, "Missing dependency"), "soft_missing"
		end
		--check for disabled dependencies
		for _, dep in ipairs(dependency_data.outgoing) do
			if not table.find(AccountStorage.LoadMods, dep.id) then
				return false, T(12447, "Disabled dependencies"), "dependencies_disabled"
			end
		end
	end
	if mod:IsTooOld() then
		return true, T(10931, "Incompatible mod version."), "too_old"
	elseif mod:IsTooNew() then
		return false, T(10932, "Check for a game update!"), "too_new"
	end
	return false
end

function ModsUIIsModCompatible(mod)
	local pdx_details = mod.PdxModDetails
	local version = tonumber((pdx_details and pdx_details.RequiredGameVersion) or mod.RequiredGameVersion) or false
	return version and (version >= ModMinLuaRevision and version <= LuaRevision)
end

local PopsModsUISortItems = false

function GetPopsModsUISortItems(mode)
	PopsModsUISortItems = PopsModsUISortItems or {}
	if PopsModsUISortItems[mode] then return PopsModsUISortItems[mode] end
	local items = {}
	items[#items + 1] = {id = "displayName_asc",  name = T(12402, "Alphabetically (A-Z)"), name_uppercase = T(12403, "ALPHABETICALLY (A-Z)")}
	items[#items + 1] = {id = "displayName_desc", name = T(12404, "Alphabetically (Z-A)"), name_uppercase = T(12405, "ALPHABETICALLY (Z-A)")}
	if mode == "installed" then
		items[#items + 1] = {id = "enabled_desc",  name = T(10973, "Enabled first"), name_uppercase = T(10991, "ENABLED FIRST")}
		items[#items + 1] = {id = "enabled_asc", name = T(10974, "Disabled first"), name_uppercase = T(10992, "DISABLED FIRST")}
	end
	if IsUserCreatedContentAllowed() then
		items[#items + 1] = {id = "created_asc",       name = T(10937, "Oldest first"),         name_uppercase = T(10938, "OLDEST FIRST")}
		items[#items + 1] = {id = "created_desc",      name = T(903527812930, "Most recent first"),    name_uppercase = T(778271544992, "MOST RECENT FIRST")}
		items[#items + 1] = {id = "rating_asc",        name = T(10941, "Rating (ASC)"),         name_uppercase = T(10942, "RATING (ASC)")}
		items[#items + 1] = {id = "rating_desc",       name =  T(10943, "Rating (DESC)"),       name_uppercase = T(10944, "RATING (DESC)")}
	end
	PopsModsUISortItems[mode] = items
	return items
end

function ModsUIChooseSort(parent)
	local dlg = GetDialog(parent)
	local obj = dlg.context
	obj.popup_shown = "sort"
	local wnd = XTemplateSpawn("ModsUISortFilter", parent, obj)
	wnd:Open()
	wnd.idTitle:SetText(T(10124, "Sort"))
	return wnd
end

function ModsUIChooseFilter(parent)
	local dlg = GetDialog(parent)
	local obj = dlg.context
	obj.popup_shown = "filter"
	obj.temp_only_compatible = obj.only_compatible
	obj.temp_only_compatible_installed = obj.only_compatible_installed
	local wnd = XTemplateSpawn("ModsUISortFilter", parent, obj)
	wnd:Open()
	table.clear(obj.temp_tags)
	for k,v in pairs(obj.set_tags) do
		obj.temp_tags[k] = v
	end
	wnd.idTitle:SetText(T(10426, "Filter by"))
end

if FirstLoad then
	ModsUIGameCompatibleTagContext = {}
end

function ModsUIClearFilter(mode)
	local obj = g_ParadoxModsContextObj
	if not obj then return end
	local t = mode == "browse" and "temp_tags" or "temp_installed_tags"
	t = obj[t]
	local changed = next(t)
	table.clear(t)
	for _, item in ipairs(PredefinedModTags) do
		ObjModified(item)
	end
	local temp_compatible = mode == "browse" and "temp_only_compatible" or "temp_only_compatible_installed"
	if obj[temp_compatible] then
		obj[temp_compatible] = false
		changed = true
		ObjModified(ModsUIGameCompatibleTagContext)
	end
	return changed
end

function ModsUIToggleSortPC(parent)
	local dlg = GetDialog(parent)
	local label = dlg:ResolveId("idCtrlsSort")
	
	local txt = dlg:ResolveId("idSortLabel")
	local btn = dlg:ResolveId("idSortButton")
	local back = dlg:ResolveId("idSortBack")
	local img = btn.idSortTriangle

	local obj = dlg.context
	if obj.popup_shown == "sort" then
		back:SetVisible(false)
		txt:SetTextStyle("ModsUISortTitle")
		btn:SetTextStyle("ModsUISortText")
		img:SetRow(1)
		ModsUIClosePopup(dlg)
		return
	end
	back:SetVisible(true)
	txt:SetTextStyle("ModsUISortTitlePopupShown")
	btn:SetTextStyle("ModsUISortTextPopupShown")
	img:SetRow(2)

	obj.popup_shown = "sort"
	local wnd = XTemplateSpawn("ModsUIPopupPC", parent, obj)
	wnd:Open()
	wnd:SetAnchor(label.box)	
	return wnd
end

function ModsUIChooseFlagReason(parent)
	local dlg = GetDialog(parent)
	local obj = dlg.context
	local context = dlg.mode_param
	local wnd = XTemplateSpawn("ModsUIFlag", parent, context)
	wnd:Open()
	obj.popup_shown = "flag"
	wnd.idTitle:SetText(T{12406, "Report <ModName>", ModName = Untranslated(context.DisplayName)})
end

function ModsUIFlagMod(win)
	g_PopsRateFlagThread = IsValidThread(g_PopsRateFlagThread) and g_PopsRateFlagThread or CreateRealTimeThread(function(win)
		local dlg = GetDialog(win)
		local obj = dlg.context
		local context = dlg.mode_param
		local description = {
			ModID = context:PdxModId(),
			Reason = context.flag_reason,
			Description = context.flag_description
		}
		local err = AsyncPdxReportMod(description)
		context.flag_reason = nil
		context.flag_description = nil
		ModsUIClosePopup(win)
		local wnd = XTemplateSpawn("ModsUIFlagThankYou", dlg.idContentWrapper)
		wnd:Open()
		obj.popup_shown = "flagged"
		local host = GetActionsHost(dlg)
		host:UpdateActionViews(host)
	end, win)
end

function ModsUIChooseModRating(parent)
	CreateRealTimeThread(function(parent)
	local dlg = GetDialog(parent)
	local obj = dlg.context
	local context = dlg.mode_param
	local err, mod_details = AsyncPdxGetModDetails({ModID = context:PdxModId(), })
	context.rating = mod_details.Rating
	local wnd = XTemplateSpawn("ModsUIRate", parent, context)
	wnd:Open()
	obj.popup_shown = "rate"
	wnd.idTitle:SetText(T{10385, "Rate <ModName>", ModName = Untranslated(context.DisplayName)})
	wnd.idText:SetText(T{10386, "Use the stars below to rate the <game_title> mod <ModName> by <AuthorName>", game_title = g_BuildLocStrings.GameTitle, ModName = Untranslated(context.DisplayName), AuthorName = Untranslated(context.Author)})
	end, parent)
end

function ModsUIRateMod(win, rating)
	g_PopsRateFlagThread = IsValidThread(g_PopsRateFlagThread) and g_PopsRateFlagThread or CreateRealTimeThread(function(win, rating)
		local dlg = GetDialog(win)
		local obj = dlg.context
		local context = dlg.mode_param
		local err = AsyncPdxRateMod(context:PdxModId(), rating)
		ModsUIClosePopup(win)
		local wnd = XTemplateSpawn("ModsUIRateThankYou", dlg.idContentWrapper)
		wnd:Open()
		wnd.idText:SetText(T{10388, "Your rating for <ModName> was submitted.\nThank you for helping the Paradox family.", ModName = Untranslated(context.DisplayName)})
		obj.popup_shown = "rated"
		local host = GetActionsHost(dlg)
		host:UpdateActionViews(host)
	end, win, rating)
end

function ModsUIOpenLoginPopup(parent)
	local dlg = GetDialog(parent)
	local obj = dlg.context
	obj.popup_shown = "login"
	OpenDialog("ModsUIParadoxAccount", parent)
end

function ModsUIClosePopup(win)
	local dlg = GetDialog(win)
	local obj = dlg.context
	obj.popup_shown = false
	local wnd = dlg:ResolveId("idPopUp")
	if wnd and wnd.window_state ~= "destroying" then
		wnd:Close()
		dlg:UpdateActionViews(dlg)
	end
end

function ModsUIDownloadScreenshots(mod)
	assert(IsKindOf(mod, "ModUI_Entry"))
	g_PopsDownloadModsScreenshotsQueue:PushTask(false, function()
		WaitDownloadModScreenshots(mod)
	end)
end

function ModsUIInstallMod(mod_entry, quiet)
	mod_entry = mod_entry or g_ParadoxModsContextObj and g_ParadoxModsContextObj:GetSelectedMod()
	mod_entry = mod_entry.ModEntry
	if mod_entry and not g_PopsDownloadModsQueue:GetTask(mod_entry.Pdx.ModID) then
		assert(IsKindOf(mod_entry, "ModUI_Entry"))
		CreateRealTimeThread(function()
			if not quiet and not ModsUIIsModCompatible(mod_entry) then
				local res = WaitQuestion(
					nil,
					T(6779, "Warning"),
					T{12428, "The mod <name> is not compatible with the current game version. Once installed, it might not be loaded or work correctly. Do you want to install it anyway?", name = Untranslated(mod_entry.DisplayName)},
					T(1138, "Yes"),
					T(1139, "No"),
					nil,
					GetErrorTemplate(nil, "pdxsdk")
				)
				if res ~= "ok" then return end
			end
			g_PopsDownloadModsQueue:PushTask({id = mod_entry.Pdx.ModID, type = "install"}, function()
				if g_ParadoxModsContextObj then
					g_ParadoxModsContextObj:GetInstalledMods(mod_entry, "skip_install")
				end
				WaitInstallPdxMod(mod_entry)
			end)
			mod_entry:ObjModified()
		end)
	end
end

function ModsUIUninstallMod(mod, quiet)
	if not CanYield() then
		CreateRealTimeThread(function()
			ModsUIUninstallMod(mod, quiet)
		end)
		return
	end
	mod = mod or g_ParadoxModsContextObj and g_ParadoxModsContextObj:GetSelectedMod()
	if not mod then return end
	mod = mod.ModEntry
	if not mod then return end
	local modID = mod:PdxModId()
	if not quiet then
		local res = WaitQuestion(nil, T(6779, "Warning"), T{790395100341, "Do you want to uninstall the mod <ModName>?", ModName = Untranslated(mod.DisplayName)}, T(1138, "Yes"), T(1139, "No"), nil, GetErrorTemplate(nil, "pdxsdk"))
		if res ~= "ok" then return end
	end

	g_PopsDownloadModsQueue:PushTask({id = modID, type = "uninstall"}, function()
		mod:Uninstall()
		ModsReloadDefs()
		if g_ParadoxModsContextObj then
			g_ParadoxModsContextObj:GetInstalledMods(mod)
		elseif not GetPreGameMainMenu() then
			OpenPreGameMainMenu("ModManager")
		end
	end)
	mod:ObjModified()
end

function ModsUISetAllModsEnabledState(host, state)
	g_PopsDisableAllModsThread = IsValidThread(g_PopsEnableModThread) and g_PopsEnableModThread or CreateRealTimeThread(function(host)
		local obj = g_ParadoxModsContextObj
		if not obj then return end
		for _, mod in ipairs(obj.installed_mods) do
			local enabled = mod.Enabled
			if enabled ~= state and mod.mod_def then
				local modId = mod and mod.Pdx and mod.Pdx.ModID
				if not g_PopsDownloadModsQueue:GetTask(modId) then
					if IsValidThread(g_PopsEnableModThread) then
						WaitMsg("PopsEnableModThreadEnd")
					end
					if not g_ParadoxModsContextObj then return end
					ModsUIToggleEnabled(mod, host, "silent")
				end
			end
		end
	end, host)
end

function ModsUIToggleEnabled(mod, win, silent)
	mod = mod or g_ParadoxModsContextObj:GetSelectedMod()
	assert(IsKindOf(mod, "ModUI_Entry"))
	g_PopsEnableModThread = IsValidThread(g_PopsEnableModThread) and g_PopsEnableModThread or CreateRealTimeThread(function(mod, win)
		local id = mod and mod.Pdx and mod.Pdx.ModID
		local enabled = not mod.Enabled
		local choice, question
		local mod_def = mod.mod_def
		local dependency_data
		if mod_def then
			-- check which enabled mods rely on this one
			dependency_data = ModDependencyGraph[mod_def.id]
			if not enabled and not silent then
				local hard, soft
				for _, dep in ipairs(dependency_data.incoming) do
					local own_mod = dep.own_mod
					if table.find(AccountStorage.LoadMods, own_mod.id) then
						if dep.required then
							hard = hard or {}
							hard[#hard + 1] = own_mod.title
						else
							soft = soft or {}
							soft[#soft + 1] = dep.own_mod.title
						end
					end
				end
				if #hard > 0 then
					hard = table.concat(hard, "\n")
				end
				if #soft > 0 then
					soft = table.concat(soft, "\n")
				end
				if (hard or "") ~= "" or (soft or "") ~= "" then
					question = T{12448, "<if(hard)>The following mods require <u(name)> and will not be loaded if you disable it:\n\n<hard>\n\n</if><if(soft)>The following mods might not work correctly if you disable <u(name)>:\n\n<soft>\n\n</if>Do you want to disable this mod anyway?", name = mod.DisplayName, hard = Untranslated(hard), soft = Untranslated(soft)}
				end
			end
		end
		if mod.Warning and enabled and not silent then
			if mod.Warning_id == "too_new" then
				question = T{12407, "The mod <u(name)> has been created with a newer version of the game and might not work correctly. Please, check for a game update. If a game update is currently not available, it might be forthcoming.\n\nDo you want to enable this mod anyway?", name = mod.DisplayName}
			elseif mod.Warning_id == "dependencies_disabled" then
				local dependencies = {}
				for _, dep in ipairs(dependency_data.outgoing) do
					if not table.find(AccountStorage.LoadMods, dep.id) then
						dependencies[#dependencies + 1] = Mods[dep.id].title
					end
				end
				dependencies = table.concat(dependencies, "\n")
				question = T{12449, "The following dependencies have not been enabled:\n\n<dependencies>\n\nThe mod <u(name)> will not be loaded unless you enable all necessary mods.\n\nDo you want to enable this mod anyway?", name = mod.DisplayName, dependencies = Untranslated(dependencies)}
			elseif mod.Warning_id == "hard_missing" then
				local dependencies = {}
				for _, dep in ipairs(dependency_data.outgoing_failed) do
					if dep.required then
						dependencies[#dependencies + 1] = dep.title
					end
				end
				dependencies = table.concat(dependencies, "\n")
				question = T{12450, "The following dependencies are missing:\n\n<dependencies>\n\nThe mod <u(name)> will not be loaded.\n\nDo you want to enable this mod anyway?", name = mod.DisplayName, dependencies = Untranslated(dependencies)}
			elseif mod.Warning_id == "soft_missing" then
				local dependencies = {}
				for _, dep in ipairs(dependency_data.outgoing_failed) do
					if not dep.required then
						dependencies[#dependencies + 1] = dep.title
					end
				end
				dependencies = table.concat(dependencies, "\n")
				question = T{12451, "The following optional dependencies are missing:\n\n<dependencies>\n\nThe mod <u(name)> might not work correctly.\n\nDo you want to enable this mod anyway?", name = mod.DisplayName, dependencies = Untranslated(dependencies)}
			end
		end
		if question and not silent then
			choice = WaitQuestion(GetDialog(win), T(6899, "Warning"), question, T(1138, "Yes"), T(1139, "No"), nil, GetErrorTemplate(nil, "pdxsdk"))
			if choice ~= "ok" then
				g_PopsEnableModThread = false
				Msg("PopsEnableModThreadEnd")
				return
			end
		end
		
		mod:SetEnabledAndSync(enabled)

		if not g_ParadoxModsContextObj then
			g_PopsEnableModThread = false
			Msg("PopsEnableModThreadEnd")
			return
		end
		mod:ObjModified()
		if win and win.window_state ~= "destroying" then
			local dlg = GetDialog(win)
			dlg:UpdateActionViews(dlg)
		end
		g_PopsEnableModThread = false
		Msg("PopsEnableModThreadEnd")
		ObjModified(g_ParadoxModsContextObj)
	end, mod, win)
end

function ModsUIIsPopupShown(host)
	local obj = GetDialog(host).context
	return obj and obj.popup_shown or false
end

function ModsUIShowItemAction(host, action, value, mod_id)
	if ModsUIIsPopupShown(host) then return false end
	local obj = g_ParadoxModsContextObj
	local id = mod_id or obj.selected_mod
	if not id then return false end
	if not action then return true end

	local mod_entry = obj.selected_mod
	if not mod_entry then return false end
	if action == "enabled" then
		if mod_entry.Enabled == value then
			if not mod_entry.Installed then
				local installed = ModsUIShowItemAction(host, "installed", true, mod_id)
				if not installed then return false end				
			end
			local corrupted = false
			local mod_def = mod_entry.mod_def
			if mod_def then
				corrupted = ModsUIGetModCorruptedStatus(mod_def)
			end
			return mod_def and not corrupted
		end
		return false
	elseif action == "installed" then
		if mod_entry.Source == "pops" then
			if value == not not mod_entry.mod_def then
				return true
			end
		end
	end
	return false
end

function ModsUIGetEnableAllButtonState()
	local obj = g_ParadoxModsContextObj
	if not obj then return end
	local enabled = false
	for _, mod in ipairs(obj.installed_mods) do
		if mod.Enabled then
			enabled = true
		end
	end
	return enabled
end

function ModsUISetSelectedMod(mod_entry)
	if not g_ParadoxModsContextObj or g_ParadoxModsContextObj.selected_mod == mod_entry then
		return false
	end
	g_ParadoxModsContextObj.selected_mod = mod_entry
	return true
end

function ModsUISetTags()
	local obj = g_ParadoxModsContextObj
	table.clear(obj.set_tags)
	for k,v in pairs(obj.temp_tags) do
		obj.set_tags[k] = v
	end
	obj.only_compatible = obj.temp_only_compatible
end

function ModsUISetInstalledTags()
	local obj = g_ParadoxModsContextObj
	table.clear(obj.set_installed_tags)
	for k,v in pairs(obj.temp_installed_tags) do
		obj.set_installed_tags[k] = v
	end
	obj.only_compatible_installed = obj.temp_only_compatible_installed
end

local function ModsUISetDialogModeInternal(win, mode, mode_param)
	local dlg = GetDialog(win)
	local list = win:ResolveId("idList")
	if list then
		local current_mode = dlg:GetMode()
		if current_mode == "browse" then
			g_ParadoxModsContextObj.last_browse_y = list.OffsetY
			g_ParadoxModsContextObj.last_browse_item = list.focused_item
		elseif current_mode == "installed" then
			g_ParadoxModsContextObj.last_installed_y = list.OffsetY
			g_ParadoxModsContextObj.last_installed_item = list.focused_item
		end
		list:ScrollTo(0,0)
	end
	if g_ParadoxModsContextObj.offline and mode == "browse" then
		g_ParadoxModsContextObj:GetMods()
	end
	ModsUISetSelectedMod(false)
	dlg:SetMode(mode, mode_param)
end
		
function ModsUISetDialogMode(win, mode, mode_param)
	if mode == "details" and not next(mode_param or empty_table) then return end
	local dlg = GetDialog(win)
	local current_mode = dlg:GetMode()
	local force_browse_reopen = g_ParadoxModsContextObj and g_ParadoxModsContextObj.offline and mode == "browse"
	if current_mode ~= mode or force_browse_reopen then
		if mode == "browse" then
			if Platform.playstation then
				win:CreateThread("PlatformUGCChecks", function(win, mode, mode_param)
					local signed_in = g_PSNStateSignedIn
					if not signed_in then
						signed_in = AsyncPlayStationCheckSignedIn("show_dialog")
						if not signed_in then return end
					end
					local err, is_restricted = AsyncPSNUpdateCommunicationRestrictionStatus("show_dialog")
					if err or is_restricted then return end
					ModsUISetDialogModeInternal(win, mode, mode_param)
				end, win, mode, mode_param)
				return
			elseif Platform.gdk and WaitCheckUserCreatedContentPrivilege() then
				win:CreateThread("PlatformUGCChecks", function(win, mode, mode_param)
					local is_restricted = WaitCheckUserCreatedContentPrivilege("show_dialog")
					if is_restricted then return end
					ModsUISetDialogModeInternal(win, mode, mode_param)
				end, win, mode, mode_param)
				return
			end
		end
		ModsUISetDialogModeInternal(win, mode, mode_param)
	end
end

function OnMsg.PlayStationSigninChanged(signed_in)
	if not signed_in then
		local main_menu = GetPreGameMainMenu()
		if main_menu and main_menu.Mode == "ModManager" then
			main_menu:SetMode("Main")
		end
	end
end

local MarkdownProperties = {
	TextColor = RGB(26,26,26),
}

local function ParseDescriptionAsHTML(text)
	text = string.gsub(text, "</?br%s*/?>", "<br/>")
	return ParseHTML(text, MarkdownProperties)
end

function ModsUIRetrieveModDetails(mod)
	DeleteThread(g_PopsRetrieveModDetailsThread)
	g_PopsRetrieveModDetailsThread = CreateRealTimeThread(function(mod)
		mod.details_retrieved = true
		if mod.Pdx then
			local err, result = AsyncPdxGetModDetails({ModID = mod:PdxModId(), })
			local external_links = table.map(result.ExternalLinks, "URL") or {}
			table.iappend(external_links, result.ForumLinks)
			if not err then
				local changelog = result.ChangeLog and table.reverse(result.ChangeLog)
				mod.ChangeLog = changelog
				for i = 1, #changelog do
					local entry = changelog[i]
					entry.Details = ParseHTML(string.gsub(entry.Details, "\r\n", "\n"), {TextColor = RGB(135, 135, 135)})
					entry.Released = string.match(entry.ReleaseDate, "^(%d%d%d%d%-%d%d%-%d%d).*")
				end
				mod.LongDescription = ParseDescriptionAsHTML(result.LongDescription)
				mod.ShortDescription = ParseDescriptionAsHTML(result.ShortDescription)
				mod.Rating = result.Rating
				mod.RatingsTotal = result.RatingsTotal
				mod.RequiredGameVersion = result.RequiredGameVersion
				mod.LatestVersion = result.LatestVersion
				mod.Author = result.Author
				mod.FileSize = result.FileSize
				mod.Tags = result.Tags
				mod.ExternalLinks = external_links

				mod.PdxModDetails = result

				local requirements = result.ModDependencies or ""
				for i = 1, #requirements do
					local product = string.lower(requirements[i].DependencyType)
					if product == "dlc" then
						mod.RequiredDlcs = mod.RequiredDlcs or {}
						mod.RequiredDlcs[#mod.RequiredDlcs + 1] = requirements[i].Name
					else
						mod.RequiredMods = mod.RequiredMods or {}
						mod.RequiredMods[#mod.RequiredMods + 1] = {requirements[i].Name}
					end
				end
				
				-- todo: this is not working
				local screenshots = result.Screenshots
				local unique_images = {}
				for i = 1, #screenshots do
					local url = screenshots[i].Image
					local dir, name, ext = SplitPath(url)
					if (name or "") ~= "" and (ext or "") ~= "" then
						unique_images[url] = true
					end
				end
				if next(unique_images) then
					mod.ScreenshotUrls = table.keys(unique_images)
					table.sort(mod.ScreenshotUrls)
					ModsUIDownloadScreenshots(mod)
				end
			end
		end
		mod:ObjModified()
	end, mod)
end

function ModsUIGetRequiredMods(mod)
	local mod_def = mod.mod_def
	if mod_def then
		local required = table.copy(mod.RequiredMods or {})
		local mod_data = table.values(Mods)
		for _, dep in ipairs(required) do
			if not table.find(mod_data, "title", dep[1]) then
				dep[2] = "soft"
			end
		end
		local dependency_data = ModDependencyGraph[mod_def.id]
		for _, dep in ipairs(dependency_data.outgoing) do
			local title = Mods[dep.id].title
			local idx = table.find(required, 1, title)
			if not idx then
				required[#required + 1] = {title}
			end
		end
		for _, dep in ipairs(dependency_data.outgoing_failed) do
			local title = dep.title
			local idx = table.find(required, 1, title)
			local state = dep.required and "hard" or "soft"
			if idx then
				required[idx][2] = state
			else
				required[#required + 1] = {title, state}
			end
		end
		if #required > 0 then
			return required
		end
	else
		return mod.RequiredMods
	end
end

local ModsUIPageSize = 20
function ModsUILoadModInfo(list_item_id)
	local obj = g_ParadoxModsContextObj
	if obj then
		local page = ((list_item_id-1) / ModsUIPageSize)
		if not obj.retrieved_mod_pages[page] then
			obj.mods_info_queue:PushTask(false, function()
				obj:AsyncGetModInfo(page)
			end)
			obj:GetModsInfo()
		end
	end
end

function ModsUIPCGamepadSearch(parent)
	local dlg = GetDialog(parent)
	local obj = dlg.context
	obj.popup_shown = "search"
	local wnd = XTemplateSpawn("ModsUIPCGamepadSearch", parent, obj)
	wnd:Open()
	wnd.idTitle:SetText(T(10123, "Search"))
	local query = dlg.Mode == "browse" and obj.query or obj.installed_query
	wnd.idEdit:SetText(query or "")
end

function ModsUIConsoleSearch(parent)
	local obj = g_ParadoxModsContextObj
	if obj then
		if Platform.desktop and IsUIStyleUsingGamepad() then
			ModsUIPCGamepadSearch(parent)
			return
		end
		local mode = GetDialogMode(parent)
		CreateRealTimeThread(function(obj, mode)
			local query_name = mode == "browse" and "query" or "installed_query"
			local current = obj[query_name]
			local text, err = WaitControllerTextInput(current, T(10485, "Search mods..."), "", 255, false)
			if not err then
				text = text:trim_spaces()
				local query_func = mode == "browse" and "GetMods" or "GetInstalledMods"
				if current ~= text then
					obj[query_name] = text
					obj[query_func](obj)
				end
			end
		end, obj, mode)
	end
end

DefineClass.PDXModsObject = {
	__parents = { "InitDone", "ProtectedPropertyObject" },
	mods = false,
	counted = false,
	offline = false,
	installed_retrieved = false,
	installed_mods = false,
	local_mods = false,

	mod_entries = false,
	
	temp_tags = false,
	set_tags = false,
	temp_installed_tags = false,
	set_installed_tags = false,
	
	only_compatible = false,
	only_compatible_installed = false,
	
	temp_only_compatible = false,
	temp_only_compatible_installed = false,
	
	set_sort = "created_desc",
	set_installed_sort = "created_desc",
	popup_shown = false,
	
	get_mods_thread = false,
	installed_thread = false,
	
	mods_info_thread = false,
	mods_info_queue = false,
	retrieved_mod_pages = false,
	retrieved_mod_infos = false,
	
	query = "",
	mod_query_count = 0,
	mod_author_count = 0,
	last_retrieved_index = 0,
	last_retrieved_by_author_index = 0,
	installed_query = "",
	temp_query = "",
	selected_mod = false,
	
	last_browse_y = 0,
	last_browse_item = false,
	last_installed_y = 0,
	last_installed_item = false,
}

function PDXModsObject:Init()
	self.temp_tags = {}
	self.set_tags = {}
	self.temp_installed_tags = {}
	self.set_installed_tags = {}
	self.mods_info_queue = PdxTaskQueue:new{push_message = "PopsModGetInfoPush"}
	self.retrieved_mod_pages = {}
	self.retrieved_mod_infos = {}
	self.mod_entries = {}
	if not IsUserCreatedContentAllowed() then
		self.set_sort = "displayName_asc"
		self.set_installed_sort = "displayName_asc"
	else
		self.set_sort = LocalStorage.PdxModsSort or self.set_sort
		self.set_installed_sort = LocalStorage.PdxModsInstalledSort or self.set_installed_sort
	end
	if not g_PopsAttemptingLogin then
		self:GetInstalledMods()
		self:GetMods()
	end
end

function PDXModsObject:GetSelectedMod()
	return self.selected_mod
end

function PDXModsObject:GetModsCount()
	return #self.mods
end

function PDXModsObject:GetFilterCount()
	local count = 0
	local tags = self.temp_tags
	if next(tags or empty_table) then
		count = count + #table.keys(tags)
	end
	if self.temp_only_compatible then
		count = count + 1
	end
	return count
end

DefineClass.ModBrowseContext = {
	__parents = {"ProtectedPropertyObject"},
	ModEntry = false,
	ModPosition = false,
}

function ModBrowseContext:PdxModId()
	if not self.ModEntry then return false end
	return self.ModEntry:PdxModId()
end

function PDXModsObject:GetMods()
	if not IsUserCreatedContentAllowed() then return end
	DeleteThread(self.get_mods_thread)
	self.get_mods_thread = CreateRealTimeThread(function(self)
		--clear scroll params for browsing
		self.last_browse_y = false
		self.last_browse_item = false
		collectgarbage("collect")
		self.mods = {}
		self.selected_mod = false
		self.counted = false
		ObjModified(self) --show spinner while self.counted == false
		DeleteThread(self.mods_info_thread)
		table.iclear(self.mods_info_queue)
		table.clear(self.retrieved_mod_pages)
		table.clear(self.retrieved_mod_infos)
		self.mod_query_count = 0
		self.mod_author_count = 0
		self.last_retrieved_index = 0
		self.last_retrieved_by_author_index = 0
		local mods = self.mods
		local sortby, orderby = string.match(self.set_sort, "^([^_]*)_(.*)$")
		local query_params = {
			Query = self.query,
			Tags = table.keys(self.set_tags),
			SortBy = sortby or "",
			OrderBy = orderby or "",
		}
		local err, data = AsyncPdxSearchMods(query_params)
		if not err then
			self.mod_query_count = data.TotalCount
		end
		local count = self.mod_query_count
		if not err and self.query ~= "" then
			--second request to search by Author
			local additional
			query_params.Query = nil
			query_params.Author = self.query
			err, additional = AsyncPdxSearchMods(query_params)
			if not err then
				count = count + additional.TotalCount
				self.mod_author_count = additional.TotalCount
			end
		end
		if err then
			self.offline = true
		else
			self.offline = false
			for i = 1, count do
				mods[i] = ModBrowseContext:new{ModPosition = i} --this will be the context of each item
			end
		end
		self.counted = true
		self.last_browse_y = 0
		ObjModified(self)
	end, self)
end

function PDXModsObject:AsyncGetModInfo(page)
	if not self.retrieved_mod_pages[page] then
		local sortby, orderby = string.match(self.set_sort, "^([^_]*)_(.*)$")
		local query_params = {
			Query = self.query,
			Tags = table.keys(self.set_tags),
			SortBy = sortby or "",
			OrderBy = orderby or "",
			Page = page,
			PageSize = ModsUIPageSize,
		}
		local modify_obj = false
		local err, results = false, {}
		local mods = self.mods
		if self.mod_query_count > page * ModsUIPageSize then
			err, results = AsyncPdxSearchMods(query_params)
			if not err then
				self.last_retrieved_index = self.last_retrieved_index + #results
				local seen = self.retrieved_mod_infos
				for _, res in ipairs(results) do
					seen[res.ModID] = true
				end
			end
		end
		local function RetrieveAdditionalModInfos()
			local additional
			query_params.Query = nil
			query_params.Author = self.query
			query_params.Page = self.last_retrieved_by_author_index / ModsUIPageSize
			err, additional = AsyncPdxSearchMods(query_params)
			if not err then
				local seen = self.retrieved_mod_infos
				local count = 0
				for i = (self.last_retrieved_by_author_index % ModsUIPageSize) + 1, #additional do
					local res = additional[i]
					if not seen[res.ModID] then
						results[#results + 1] = res
						seen[res.ModID] = true
					else
						mods[#mods] = nil
						modify_obj = true
					end
					count = count + 1
					if #results >= ModsUIPageSize then
						break
					end
				end
				self.last_retrieved_by_author_index = self.last_retrieved_by_author_index + count
			end
		end
		while not err and self.query ~= "" and #results < ModsUIPageSize and self.mod_author_count > self.last_retrieved_by_author_index do
			--add mods by Author
			RetrieveAdditionalModInfos()
		end
		if err then
			mods_print("Error searching mods: "..err)
		else
			self.retrieved_mod_pages[page] = true
			for i = 1, #results do
				local result = results[i]
				local idx = table.find(mods, "ModPosition", page * ModsUIPageSize + i)
				local compatible = not self.only_compatible or ModsUIIsModCompatible(result)
				if not compatible then
					table.remove(mods, idx)
					modify_obj = true
				else
					local mod_details
					err, mod_details = AsyncPdxGetModDetails({ModID = result.ModID})
					local modEntry = ModUI_Entry:FromPdxModDetails(not err and mod_details or result)
					if mods[idx] ~= modEntry.BrowseObj then
						modEntry.BrowseObj = mods[idx]
						mods[idx].ModEntry = modEntry
						modEntry:ObjModified()
					end
					local mod = mods[idx]

					
					--download image
					ModsUIDownloadScreenshots(modEntry)
					ObjModified(mod)
				end
			end
		end
		if modify_obj then
			ObjModified(self)
		end
	end
end

function PDXModsObject:GetModsInfo()
	self.mods_info_thread = IsValidThread(self.mods_info_thread) and self.mods_info_thread or CreateRealTimeThread(function()
		self.mods_info_queue:WorkerThread()
	end)
end

function PDXModsObject:GetInstalledModsCount()
	return #self.installed_mods
end

function PDXModsObject:GetInstalledFilterCount()
	local count = 0
	local tags = self.temp_installed_tags
	if next(tags or empty_table) then
		count = count + #table.keys(tags)
	end
	if self.temp_only_compatible_installed then
		count = count + 1
	end
	return count
end

function PDXModsObject:HandleSubscribedMod(j, subscribed_mod, skip_install, mods)
	local mod_entry = ModUI_Entry:FromPdxSubscribedMod(subscribed_mod)

	local metadata = table.find_value(mod_entry.MetaData, "Key", "size_in_memory")
	if metadata then
		local value = string.gsub(metadata.Value, ",", "")
		mod_entry.FileSize = tonumber(value)
	end
	ModsUIDownloadScreenshots(mod_entry)
	
	
	local mod_def = mod_entry:PdxFindMatchingModDef()
	if not mod_def then -- Insert only if there is no associated local mod
		table.insert(mods, mod_entry)
		mod_entry.Installed = true
	end
	mod_entry:UpdateCorruptedStatus()
	
	if mod_def then
		local enabled = subscribed_mod.IsEnabled 
		if enabled == nil then
			enabled = true
		end
		if subscribed_mod.IsPublished and enabled then
			TurnModOn(mod_def.id)
		else
			TurnModOff(mod_def.id)
			if subscribed_mod.IsPublished ~= nil and not subscribed_mod.IsPublished then
				WaitMessage(nil, T(6884, "Warning"), T{983818822804, "Mod <u(name)> has been removed due to content restrictions.", name = mod_entry.DisplayName}, T(1000136, "OK"), nil, GetErrorTemplate(nil, "pdxsdk"))
				mod_entry:Uninstall()
				enabled = false
				ModsReloadDefs()
			end
		end
	end

	if not skip_install then
		local data = LocalStorage.PdxMods and LocalStorage.PdxMods[subscribed_mod.ModID]
		if not data or not data.ActionTimestamps.Uninstall then
			ModsUIInstallMod(mod_entry, "quiet")
		end
	end
end

DefineClass.ModUI_Entry = {
	__parents = {"ProtectedPropertyObject"},

	-- Since we don't have XReplaceObject function, this is the temporary proxy object assigned in the browse panel.
	-- Once we know the ModID(which comes later) ModUI_Entry is created and linked both ways, so ObjModified can notify all views.
	BrowseObj = false,
	ModEntry = false, -- self reference, .ModEntry is always available
	mod_def = false, -- Our mod_def, if the mod's metadata was successfuly loaded.
	Pdx = false, -- All Pdx data, as it came from the Pdx backend.
	PdxModDetails = false, -- All Pdx ModDetails, as it came from the Pdx backend

	Enabled = false, -- Toggled state in the UI. TODO: Remove this and use getter as this is always synced with mods to load
	Installed = false, -- Should we show "Corrupted" flag + uninstall + toggle. Equivalent to having mod_def
	Source = false, -- Steam/Pops/Local
	Local = false, -- Obsolete?

	IsPublished = false, -- Used to force disable from the WebPortal
	DisplayName = false,
	DisplayImagePath = false,
	ModVersion = false,
	Author = false,
	Thumbnail = false,
	ScreenshotPaths = false,
	ChangeLog = false,
	LongDescription = false,
	ShortDescription = false,
	Rating = 0,
	RatingsTotal = 0,
	RequiredGameVersion = 0,
	LatestVersion = 0,
	FileSize = 0, -- Size in bytes
	RequiredMods = false,
	ExternalLinks = false,
	rating = 1,
	Tags = false,
	flag_reason = false,
	flag_description = false,

	details_retrieved = false,-- Have details been fetched already?

	Corrupted = false,
	Warning = false,
	Warning_id = false,
}

if FirstLoad then
	g_ModUIEntries = setmetatable({}, weak_keys_meta)
end

function ModUI_Entry:ObjModified()
	ObjModified(self)
	if self.BrowseObj then
		ObjModified(self.BrowseObj)
	end
end

function ModUI_Entry:GetExchangeBrowseObj(new_browse_obj)
	if not new_browse_obj then
		new_browse_obj = {}
	end
	self.BrowseObj = new_browse_obj
	new_browse_obj.entry = self
	return new_browse_obj
end

function ModUI_Entry:FindOnDiskMetadata(modId)
	local function getDefaultOnDiskMetadata()
		return {
			InstalledPath = "",
			ActionTimestamps = {},
		}
	end
	if not modId and not self.Pdx then
		return getDefaultOnDiskMetadata()
	end
	local modId = modId or self:PdxModId()
	LocalStorage.PdxMods = LocalStorage.PdxMods or {}
	local modLocalStorage = LocalStorage.PdxMods[modId]
	if not modLocalStorage then
		modLocalStorage = getDefaultOnDiskMetadata()
		LocalStorage.PdxMods[modId] = modLocalStorage
	end
	return modLocalStorage
end

function ModUI_Entry:FromModDef(mod_def)
	local found = false
	for entry in pairs(g_ModUIEntries) do
		if entry.mod_def == mod_def then
			found = entry
			break
		end
	end

	if mod_def.PdxMod and not found then 
		for entry in pairs(g_ModUIEntries) do
			if entry.Pdx and entry.Pdx.ModID == mod_def.PdxMod.ModID then
				found = entry
				break
			end
		end
	end

	if not found then
		found = ModUI_Entry:new({})
		found.ModEntry = found
		g_ModUIEntries[found] = true
	end
	found.mod_def = mod_def
	found:UpdateEntryVisualProperties()
	return found
end

function ModUI_Entry:FromPdxSubscribedMod(subscribed_mod)
	local found = false
	for entry in pairs(g_ModUIEntries) do
		local pdxModId = entry:PdxModId()
		if pdxModId and pdxModId == subscribed_mod.ModID then
			found = entry
			break
		end
	end

	if not found then
		found = ModUI_Entry:new({})
		found.ModEntry = found
		g_ModUIEntries[found] = true
	end
	found.Pdx = subscribed_mod
	found:UpdateEntryVisualProperties()
	return found
end

function ModUI_Entry:FromPdxModDetails(mod_details)
	local found = false
	for entry in pairs(g_ModUIEntries) do
		local pdxModId = entry:PdxModId()
		if pdxModId and pdxModId == mod_details.ModID then
			found = entry
			break
		end
	end

	if not found then
		found = ModUI_Entry:new({})
		found.ModEntry = found
		g_ModUIEntries[found] = true
	end
	found.PdxModDetails = mod_details
	found:UpdateEntryVisualProperties()
	return found
end

function ModUI_Entry:GetByPdxModID(lookup_pdxModId)
	local found = false
	for entry in pairs(g_ModUIEntries) do
		local pdxModId = entry:PdxModId()
		if pdxModId and pdxModId == lookup_pdxModId then
			found = entry
			break
		end
	end
	return found
end

function ModUI_Entry:UpdateEntryVisualProperties()
	if self.mod_def then
		self:UpdateEntryFromModDef()
	elseif self.Pdx or self.PdxModDetails then
		self:UpdateEntryFromSubscribedMod()
	end
end

function ModUI_Entry:UpdateEntryFromModDef()
	local v = self.mod_def
	self.DisplayName = v.title
	local author = v.author ~= "" and v.author or "Unknown"
	self.Author = author
	self.Thumbnail = v.image ~= "" and v.image or "UI/Common/Placeholder.tga"
	self.ModVersion = v:GetVersionString()
	self.Local = true
	self.Source = v.source
	self.LongDescription = ParseDescriptionAsHTML(v.description)
	self.Tags = v:GetTags()
	self.ExternalLinks = v:GetValidatedExternalLinks()
	self.ScreenshotPaths = v:GetScreenshots()
	self.mod_def = v
	self.Installed = true

	self.Enabled = not not table.find(AccountStorage.LoadMods, v.id)
end

function ModUI_Entry:UpdateEntryFromSubscribedMod()
	local subscribed_mod = self.PdxModDetails or self.Pdx
	self.Source = "pops"
	self.Pdx = subscribed_mod
	self.IsPublished = subscribed_mod.IsPublished
	self.DisplayName = subscribed_mod.DisplayName
	self.DisplayImagePath = subscribed_mod.DisplayImagePath
	self.ModVersion = subscribed_mod.Version or subscribed_mod.VersionToInstall
	self.Installed = subscribed_mod.IsSubscribed or (not not self.mod_def)

	local mod_def = self.mod_def
	if mod_def then
		self.Enabled = not not table.find(AccountStorage.LoadMods, mod_def.id)
	end
end

function ModUI_Entry:PdxFindMatchingModDef()
	local mod_def = false
	local pdxModId = self:PdxModId()
	local knownHgModId = g_PdxModIdToHgModId[pdxModId]
	for _, v in pairs(Mods) do
		if v.PdxMod and pdxModId and v.PdxMod.ModID == pdxModId then
			mod_def = v
			break
		end
		if knownHgModId and knownHgModId == v.id then
			mod_def = v
			break
		end
	end

	self.mod_def = mod_def
	self:UpdateEntryVisualProperties()
	return mod_def
end

function ModUI_Entry:UpdateCorruptedStatus()
	self.Corrupted, self.Warning, self.Warning_id = ModsUIGetModCorruptedStatus(self.mod_def)
	return self.Corrupted, self.Warning, self.Warning_id
end

function ModUI_Entry:PdxModId()
	if self.Pdx then
		return self.Pdx.ModID
	end
	if self.PdxModDetails then
		return self.PdxModDetails.ModID
	end
	if self.mod_def then
		return self.mod_def.PdxMod and self.mod_def.PdxMod.ModID or self.mod_def.pdx_id
	end
	return false
end

function ModUI_Entry:GetAuthor(detailed_text)
	local mod_details = self.PdxModDetails
	if mod_details and mod_details.Author then
		local pdx_author = g_PdxPlatformsLogos.pdx .. mod_details.Author

		local platform_author
		local error_text = Untranslated("")
		local platform_details = mod_details.AuthorPlatformAccountDetails
		
		local IsEmpty = function(text)
			return not text or text == ""
		end
		
		if platform_details then
			if platform_details.DisplayName ~= "" then
				platform_author = platform_details.DisplayName
				platform_author = (g_PdxPlatformsLogos[platform_details.Provider] or "") .. platform_author
			end
			if detailed_text and IsEmpty(platform_author) and (platform_details.ID ~= "" or platform_details.Provider ~= "") then
				platform_author = T(274961390743, "<style ModsUIItemStatusWarningConsole>not found</style>")
				error_text =  T(489917273160, "<newline><style ModsUIItemStatusWarningConsole>Could not get Online ID. Reopen to try again.</style>")
			end
		end

		if detailed_text and not IsEmpty(platform_author) then
			return T{741294284884, "<pdx_author> (<platform_author>)<error_text>", pdx_author = Untranslated(pdx_author), platform_author = Untranslated(platform_author), error_text = error_text}
		elseif not IsEmpty(platform_author) then
			return pdx_author .. " (" .. platform_author .. ")"
		else
			return detailed_text and Untranslated(pdx_author) or pdx_author
		end
	end
	return ""
end

function ModUI_Entry:CanBeInstalled()
	return self.Source == "pops" and self:PdxModId() and not self.mod_def and g_Pdx.account
end

function ModUI_Entry:CanBeUninstalled()
	return self.Source == "pops" and self:PdxModId() and self.mod_def
end

function ModUI_Entry:Uninstall()
	local mod_def = self.mod_def
	local mod = self
	local pdxModID = self:PdxModId()
	local err

	-- Log that we want to delete the mod. To be used by upstream sync
	self:FindOnDiskMetadata().ActionTimestamps.Uninstall = os.time()
	SaveLocalStorage()

	if g_Pdx.account and pdxModID then
		err = AsyncPdxUnsubscribeMods({ModID = pdxModID})
		if err then
			mods_print("Failed to unsubscribe from mod", pdxModID, err)
		end
	end

	err = SyncUpdatePdxMod(pdxModID, false)
	if err then
		mods_print("Failed to uninstall mod", pdxModID, err)
	else
		mod.mod_def = false
		mod.Installed = nil
		mod.Corrupted = nil
		mod.Warning = nil
		mod.Warning_id = nil
	end
end

function ModUI_Entry:SetEnabledAndSync(enabled, silent)
	if self.Pdx and not self.Pdx.IsPublished and enabled then
		if not silent then
			WaitMessage(nil, T(6884, "Warning"), T{12102, "Mod <u(name)> has been disabled and is no longer available.", name = self.DisplayName}, T(1000136, "OK"), nil, GetErrorTemplate(nil, "pdxsdk"))
		end
		enabled = false
	end
	local mod_def = self.mod_def
	if not mod_def then
		enabled = false
	end

	--add/remove from AccountStorage
	if mod_def then 
		local hg_mod_id = mod_def.id
		if enabled then
			TurnModOn(hg_mod_id)
		else
			TurnModOff(hg_mod_id)
		end
	end

	self.Enabled = enabled

	local pdxModID = self:PdxModId()
	if pdxModID and g_Pdx.account and mod_def then
		if enabled then
			local err = AsyncPdxEnableMods({{ModID = pdxModID}})
			if err then 
				mods_print("Failed to enable mod with PdxModId", pdxModID, err)
			end
		else
			local err = AsyncPdxDisableMods({{ModID = pdxModID}})
			if err then 
				mods_print("Failed to disable mod with PdxModId", pdxModID, err)
			end
		end
	end

	ClearInstalledModsCorruptedStatus("update")
end

function PDXModsObject:GetInstalledMods(modify_obj, skip_install)
	DeleteThread(self.installed_thread)
	self.installed_thread = CreateRealTimeThread(function(self)
		--clear scrolling params for installed mods
		self.last_installed_y = false
		self.last_installed_item = false
		collectgarbage("collect")
		self.local_mods = {}
		if not modify_obj then
			self.installed_retrieved = false
			ObjModified(self)
		end
		local mods = {}
		local tags = table.keys(self.set_installed_tags)
		local sortby, orderby = string.match(self.set_installed_sort, "^([^_]*)_(.*)$")
		local seen = {}
		if g_ParadoxAccountLoggedIn and IsUserCreatedContentAllowed() then
			local err, pdx_subscribed = AsyncPdxGetAllSubscribedMods()
			if not err then 
				for j, mod in ipairs(pdx_subscribed) do
					if (not seen[mod.ModID] and mod.IsSubscribed ) then
						self:HandleSubscribedMod(j, mod, skip_install, mods)
						seen[mod.ModID] = true
					end
				end
			else
				mods_print("Failed to fetch subscribed mods list!")
			end
		end
		local local_mods = {}
		local pattern = self.installed_query ~= "" and case_insensitive_pattern(self.installed_query)
		for k, v in sorted_pairs(Mods) do
			local mod_tags = v:GetTags()
			if not seen[k] and table.array_isubset(tags, mod_tags) and (not pattern or string.match(v.title, pattern) or string.match(v.author, pattern) or string.match(v.description, pattern)) then
				--local corrupted, warning, warning_id = ModsUIGetModCorruptedStatus(v)
				local compatible = not self.only_compatible_installed or (not v:IsTooOld() and not v:IsTooNew())
				if compatible then
					local local_mod = ModUI_Entry:FromModDef(v)
					local_mod:UpdateCorruptedStatus()
					local_mods[#local_mods+1] = local_mod
				end
				self.local_mods[k] = true
			end
		end
		local sort_func
		if sortby ~= "enabled" then
			if orderby == "asc" or sortby ~= "displayName" then
				sort_func = function(a, b)
					if a.Source == "pops" and b.Source ~= "pops" then
						return true
					elseif a.Source ~= "pops" and b.Source == "pops" then
						return false
					end
					return a.DisplayName < b.DisplayName 
				end
			else
				sort_func = function(a, b)
					if a.Source == "pops" and b.Source ~= "pops" then
						return false
					elseif a.Source ~= "pops" and b.Source == "pops" then
						return true
					end
					return a.DisplayName > b.DisplayName
				end
			end
			table.stable_sort(local_mods, sort_func)
		end
		table.iappend(mods, local_mods)
		
		if sortby == "enabled" then
			local sort_func = function(a, b)
				local aenabled = a.Enabled and 1 or 0
				local benabled = b.Enabled and 1 or 0
				if aenabled ~= benabled then
					if orderby == "asc" then 
						return aenabled < benabled
					else
						return aenabled > benabled
					end
				end
				return a.DisplayName < b.DisplayName
			end
			table.stable_sort(mods, sort_func)
		end
		
		self.installed_retrieved = true
		if modify_obj then
			ObjModified(modify_obj)
		end
		self.last_installed_y = 0
		self.installed_mods = mods
		ObjModified(self)
	end, self)
end

function PDXModsObject:SetSortMethod(id)
	if self.set_sort ~= id then
		self.set_sort = id
		self:GetMods()
		LocalStorage.PdxModsSort = id
		SaveLocalStorage()
	end
end

function PDXModsObject:SetInstalledSortMethod(id)
	if self.set_installed_sort ~= id then
		self.set_installed_sort = id
		self:GetInstalledMods()
		LocalStorage.PdxModsInstalledSort = id
		SaveLocalStorage()
	end
end

function PDXModsObject:GetSortTextUppercase()
	local item = table.find_value(GetPopsModsUISortItems("browse"), "id", self.set_sort)
	if item then
		return item.name_uppercase
	end
	return ""
end

function PDXModsObject:GetInstalledSortTextUppercase()
	local item = table.find_value(GetPopsModsUISortItems("installed"), "id", self.set_installed_sort)
	if item then
		return item.name_uppercase
	end
	return ""
end

function PDXModsObjectCreateAndLoad()
	g_ParadoxModsContextObj = g_ParadoxModsContextObj or PDXModsObject:new()
	return g_ParadoxModsContextObj
end

function WaitDisableAllPDXMods()
	if g_ParadoxAccountLoggedIn then
		local err, pops_installed = AsyncPdxGetSubscribedMods(empty_table)
		if not err then
			for _, mod in ipairs(pops_installed) do
				err = AsyncPdxDisableMods({{ModID = mod.ModID}})
			end
		end
	end
end

function OnMsg.ChangeMap(map_slot, map_name, map_instance)
	if g_ParadoxModsContextObj and HasGameLogic(map_instance) then
		g_ParadoxModsContextObj = false
	end
end

function OnMsg.PdxStartedUp()
	StartPopsModsScreenshotDownloadThread()
	StartPopsModsDownloadThread()
end

function OnMsg.PdxAutoLoginFailed()
	if not IsUserCreatedContentAllowed() then return end
	local obj = g_ParadoxModsContextObj
	if obj then
		obj:GetMods()
		obj:GetInstalledMods()
	end
end

function AsyncPdxGetAllSubscribedMods()
	local page = 1
	local pageSize = 256
	local mods = {}
	while true do
		local err, new_mods = AsyncPdxGetSubscribedMods({Page = page, PageSize = pageSize})
		if #new_mods == 0 then
			break
		end
		if err then 
			return err, mods
		end
		table.iappend(mods, new_mods)
		page = page + 1
	end

	return false, mods
end


function SyncUpdatePdxMod(modId, subscribed_mod, installed_mods)
	local err
	if not installed_mods then
		installed_mods = PdxGetInstalledMods()
		installed_mods = table.ifilter(installed_mods, "ModID", modId)
	end
	if subscribed_mod == nil and modId then
		local err, subscribed_mods = AsyncPdxGetAllSubscribedMods() -- this is required as the 'Enabled' state is only present here
		subscribed_mod = not err and table.find_value(subscribed_mods, "ModID", modId)

		local err, subscribed_mod_details = AsyncPdxGetModDetails({ModID = modId})
		if subscribed_mod then
			subscribed_mod_details.IsEnabled = subscribed_mod.IsEnabled
			subscribed_mod = subscribed_mod_details
		end
		if err then
			return "failed to fetch subscribed mod info"
		end
		assert(subscribed_mod.RepositoryPath)
	end
	local preferred_ver = -1
	if subscribed_mod then
		preferred_ver = (subscribed_mod.VersionToInstall or subscribed_mod.PreferredVersion or subscribed_mod.LatestVersion)
		assert(preferred_ver ~= -1 and preferred_ver )
	end
	preferred_ver = tostring(preferred_ver)
	local mod_def
	for _, v in pairs(Mods) do
		if v.PdxMod and v.PdxMod.ModID == modId then
			mod_def = v
			break
		end
	end
	for _, mod in ipairs(installed_mods) do
		if mod.Version ~= tostring(preferred_ver) then
			if mod_def then
				mod_def:delete()
				TurnModOff(mod_def.id)
			end
			local err = AsyncPdxUninstallMod({ModID = modId, Version = mod.Version})
			if err then
				mods_print("Failed to uninstall mod", modId, mod.Version, err)
			else
				mods_print("SyncUpdatePdxMod - uninstalled mod", modId, mod.Version)
			end
		end
	end

	if preferred_ver == "-1" then
		return
	end

	local installed = mod_def and table.find_value(installed_mods, "Version", preferred_ver)
	if installed then
		assert(installed.ModID == modId)
		mods_print("Mod", modId, "v", preferred_ver, "is up to date. Nothing to download.")
		installed.KeepMod = true
		ModUI_Entry:FromPdxSubscribedMod(subscribed_mod)
		return
	end

	assert(subscribed_mod.RepositoryPath)
	local err, data = AsyncPdxInstallMod({
		ModID = modId,
		Version = tostring(preferred_ver),
		RepositoryPath = subscribed_mod.RepositoryPath,
	})
	if err then
		mods_print("Failed to install mod", modId, "v", preferred_ver, err)
		return
	end

	local modLocalStorage = ModUI_Entry:FindOnDiskMetadata(modId)
	if Platform.playstation or Platform.xbox then
		local path = data.InstalledPath
		assert(path and path ~= "")
		modLocalStorage.InstalledPath = path
		SaveLocalStorage()
	end

	if AreModSignaturesRequired() then
		local modContent = table.find_value(data, "RelativePath", "ModContent.fpk")
		if not modContent then
			mods_print("[Mods] Mod does not contain modContent. No signature needed.")
		else
			local filePath = data.InstalledPath .. "/" .. modContent.RelativePath
			assert(io.exists(filePath))
			local sha256_hash = modContent.Digest and Decode16(modContent.Digest) or ""
			CreateModPackSignature(filePath, sha256_hash)
		end
	end

	mods_print("Updated/installed mod", modId, " to version ", preferred_ver, data)
	local mod_entry = ModUI_Entry:FromPdxSubscribedMod(subscribed_mod)
	if subscribed_mod.IsEnabled ~= nil then 
		mod_entry.Enabled = subscribed_mod.IsEnabled
	else
		mod_entry.Enabled = true
	end
end

local function SyncPdxMods()
	local err, subscribed_mods = AsyncPdxGetAllSubscribedMods()
	if err then
		mods_print("Failed to get subscribed mods for sync.")
		return
	end

	local installed_mods = PdxGetInstalledMods("require_fpk")
	for _, subscribed_mod in ipairs(subscribed_mods) do
		local installed = table.ifilter(installed_mods, "ModID", subscribed_mod.ModID) 
		for _, mod in ipairs(installed) do
			mod.KeepMod = true
		end
		g_PopsDownloadModsQueue:PushTask(false, SyncUpdatePdxMod, subscribed_mod.ModID, subscribed_mod, installed)
	end

	for _, mod in ipairs(installed_mods) do
		if not mod.KeepMod then
			g_PopsDownloadModsQueue:PushTask(false, SyncUpdatePdxMod, mod.ModID, false, {mod})
		end
	end
end

function OnMsg.PackedModDefLoaded(pack_path, def)
	local modId, version = string.match(pack_path, "pdx_([^_]+)_([^_/\\]+)")
	modId = tonumber(modId)
	if not modId then
	else
		def.PdxMod = {
			ModID = modId,
			Version = version,
		}
		def.pdx_id = modId
		def.pdx_version = version
		g_PdxModIdToHgModId[modId] = def.id
	end
end

function OnMsg.PdxLogin()
	--check for missing installed mods and download them
	--if mods are disabled, do not try to update, install or sync any data to mitigate issues
	if config.Mods then
		g_PopsDownloadModsQueue:PushTask(false, SyncPdxMods)
	end
	local main = GetPreGameMainMenu()
	if main and g_ParadoxModsContextObj then
		local dlg = main.idContent:ResolveId("idModsUIDialog")
		if dlg then
			ModsUIClosePopup(dlg)
			g_ParadoxModsContextObj:GetMods()
			g_ParadoxModsContextObj:GetInstalledMods()
			return
		end
	end
	--user might have changed, new context is required, clear the old one
	g_ParadoxModsContextObj = false
end

function OnMsg.PdxLogout()
	--context is no longer relevant
	g_ParadoxModsContextObj = false
	if g_PopsDownloadModsQueue then
		g_PopsDownloadModsQueue:Clear()
	end
end

function OnMsg.PdxModInstalled(mod)
	CreateRealTimeThread(function(mod)
		ModsReloadDefs() --after this we can get the mod def for this mod
		local mod_def = mod:PdxFindMatchingModDef()
		local corrupted, warning, warning_id = mod:UpdateCorruptedStatus()
		local err
		if not corrupted then
			--force clear corrupted, warning for all installed
			ClearInstalledModsCorruptedStatus()
			local enabled = true
			if mod.Pdx and mod.Pdx.IsEnabled ~= nil then
				enabled = mod.Pdx.IsEnabled
			end
			local func = enabled and AsyncPdxEnableMods or AsyncPdxDisableMods
			err = func({{ModID = mod.Pdx.ModID}})
			if err then
				mods_print(string.format("Error enabling mod %s: error message %s" , mod.DisplayName, err))
			elseif mod_def then
				if enabled then
					TurnModOn(mod_def.id)
				else
					TurnModOff(mod_def.id)
				end
			end
		end
		if not err and g_ParadoxModsContextObj then
			g_ParadoxModsContextObj:GetInstalledMods(mod, "skip_install")
		elseif not g_ParadoxModsContextObj and not GetPreGameMainMenu() and not IsValidThread(g_SaveLoadThread) and not GameState.gameplay then
			OpenPreGameMainMenu("ModManager")
		end
	end, mod)
end

function StartPopsModsDownloadThread()
	if g_PopsDownloadModsQueue then return end
	CreateRealTimeThread(function()
		g_PopsDownloadModsQueue = PdxTaskQueue:new{push_message = "PopsDownloadModPush"}
		g_PopsDownloadModsQueue:WorkerThread()
	end)
end

function StartPopsModsScreenshotDownloadThread()
	if g_PopsDownloadModsScreenshotsQueue then return end
	CreateRealTimeThread(function()
		AsyncCreatePath(PdxModsScreenshotsPath)
		g_PopsDownloadModsScreenshotsQueue = PdxTaskQueue:new{push_message = "PopsDownloadModScreenshotsPush"}
		g_PopsDownloadModsScreenshotsQueue:WorkerThread()
	end)
end

function OnMsg.PdxModsThumbnailDownloaded(mod)
	mod:ObjModified()
end

function OnMsg.PopsModsScreenshotsDownloaded(mod)
	mod:ObjModified()
end

---------Flags------------
PopsModsUIFlagReasons = {
	--{ name = T{10439, "Nudity"},       id = "nudity" },
	--{ name = T{10440, "Violence"},     id = "violence" },
	--{ name = T{10441, "Harassment"},   id = "harassment" },
	--{ name = T{10442, "Spam"},         id = "spam" },
	{ name = T(10443, "Copyright infringement"), id = "copyright" },
	--{ name = T{10444, "Hate speech"},  id = "hate" },
	{ name = T(10541, "Inappropriate"), id = "inappropriate" },
	{ name = T(12301, "Something else"),id = "other" },
}
