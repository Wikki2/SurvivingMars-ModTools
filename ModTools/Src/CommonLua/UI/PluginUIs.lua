local RolloverName = "RolloverWindow"
local HintColor = RGB(210, 255, 210)

local function CheckMatchingObject(object1, object2)
	if object1 == object2 then
		return true
	end
	-- check for instances of presets
	if getmetatable(object1) == object2 then
		return true
	end
	if object1 == getmetatable(object2) then
		return true
	end
end

local function MatchContext(win_context, context_obj)
	-- if no context_obj is given, then anything is accepted
	if not context_obj then return true end
	if IsKindOf(win_context, "PropertyObject") then
		return CheckMatchingObject(win_context, context_obj)
	end
	if IsKindOf(win_context, "Context") then
		for _, sub_context in ipairs(win_context) do
			local obj = ResolvePropObj(sub_context)
			if CheckMatchingObject(obj, context_obj) then
				return true
			end
		end
	end
end

AppendClass.XWindow = {
	ResolveUILocationChildWindow = function(self, id, context_obj)
		if id == RolloverName then
			-- try to match the current rollover window if it is attached to this window
			return self == RolloverControl and MatchContext(RolloverWin:GetContext(), context_obj) and RolloverWin
		end
		if (id or "any") == "any" then
			for _, win in ipairs(self) do
				if MatchContext(win:GetContext(), context_obj) then
					return win
				end
			end
			return
		end
		
		assert(type(id) == "number" or self.IdNode)
		local win = self[id]
		if not win then return end
		return MatchContext(win:GetContext(), context_obj) and win
	end
}

--[[@@@
Find a UI window using a location path preset
@param location_preset_id - the UILocationsPreset used for the search
@param params - a table such as { building_def = BuildingDefs.FarmBarley, work_mode = WorkModePresets.PlutoFarmGold } used to resolve contexts specified in the location entries
@result XWindow win - the UI window matching the location path
]]
function ResolveUILocation(location_preset_id, params, dlg)
	local location_preset = UILocations[location_preset_id]
	if not location_preset then return end
	
	if not dlg then
		if location_preset.RequiresRollover and not RolloverWin then
			-- skip all the checks if no rollover is currently open
			return
		end
		local dlg_name = location_preset.DialogName
		if dlg_name == RolloverName then
			dlg = RolloverWin
		else
			dlg = GetDialog(dlg_name)
		end
	end
	if not dlg then return end
	
	local win = dlg
	for _, entry in ipairs(location_preset.LocationPath) do
		-- if the entry has a ParamName, we should fail the search if no such object is given
		win = win:ResolveUILocationChildWindow(entry.Id, params and params[entry.ParamName] or entry.ParamName)
		if not win then break end
	end
	if win and not win:IsVisible() then
		win = false
	end
	
	local attach_to, attach_spot
	if location_preset.AttachToObject then
		local obj = params and params[location_preset.AttachToObject]
		if IsValid(obj) then
			attach_to, attach_spot = obj, location_preset.AttachToSpot
		end
	end
		
	if win or attach_to and location_preset.CanAttachDirectly then
		return win, attach_to, attach_spot
	end
end

DefineClass.UILocationEntry = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "Id", editor = "combo", default = false, items = function (self) return PresetsPropCombo("UILocationsPreset", "Id", "any") end, help = "The Id of the control to address.", },
		{ id = "ParamName", name = "Param name", editor = "text", default = false, help = "The parameter to use as context.", },
	}
}

function UILocationEntry:GetEditorView()
	local id = self.Id
	if id == RolloverName then
		id = string.format("[%s]", id)
	end
	if id and self.ParamName then
		return string.format("%s (%s)", id, self.ParamName)
	elseif id then
		return string.format("%s", id)
	else
		return string.format("any (%s)", self.ParamName)
	end
end

function UILocationEntry:GetError()
	if not self.Id then
		return { "Specify the Id of a control to match, or 'any' to match by context.", HintColor }
	end
	if self.Id == "any" and not self.ParamName then
		return { "The control must be matched by its context, supplied externally as a parameter. Specify the name of the parameter to use.", HintColor }
	end
end

DefineClass.UILocationsPreset = {
	__parents = { "Preset" },
	
	properties = {
		{ id = "DisplayName", name = "Display name", editor = "text", default = false, help = "A human-readable text to show in editors." },
		{ id = "DialogName", name = "Dialog name", editor = "choice", default = false, items = function()
			local list = ClassDescendantsList("XDialog")
			table.insert(list, 1, RolloverName)
			return list
		end, help = "Used as the root for the search." },
		{ id = "LocationPath", name = "Location path", editor = "nested_list", base_class = "UILocationEntry", default = false,
			help = "The sequence of ids and contexts to follow in order to match the needed window.",  },
		{ id = "AttachToObject", name = "Attach to object", editor = "text", default = false, 
			no_edit = function(self) return self.DialogName ~= "ObjectsUIAttachDialog" end, },
		{ id = "CanAttachDirectly", name = "Can attach directly", editor = "bool", default = false,
			help = "Attach the popup directly to the object if the object exists, but the UI control specified doesn't.",
			no_edit = function(self) return self.DialogName ~= "ObjectsUIAttachDialog" or (self.AttachToObject or "") == "" end,	},
		{ id = "AttachToSpot", name = "Attach to spot", editor = "combo", default = "Top", items = { "Top", "Origin" },
			no_edit = function(self) return self.DialogName ~= "ObjectsUIAttachDialog" or (self.AttachToObject or "") == "" end, },
		
		{ id = "FullPath", name = "Full path", editor = "text", lines = 5, max_lines = 20, default = false, dont_save = true, read_only = true, },
		{ id = "RequiresRollover", editor = "bool", default = false, no_edit = true, },
	},
	
	GlobalMap = "UILocations",
	EditorMenubarName = "UI Locations",
	EditorMenubar = "Editors.UI",
	EditorViewPresetPostfix = Untranslated("<style GedHighlight> <DisplayName></style>"),
	EditorName = Untranslated("<u(DisplayName)>"),
}

function UILocationsPreset:GetFullPath()
	if not self.DialogName then return "" end
	local texts = {}
	texts[#texts + 1] = string.format("[%s]", self.DialogName)
	for _, entry in ipairs(self.LocationPath) do
		texts[#texts + 1] = entry:GetEditorView()
	end
	return table.concat(texts, " => ")
end

function UILocationsPreset:OnPreSave(by_user_request, ged)
	local requires_rollover
	if self.DialogName == RolloverName then
		requires_rollover = true
	end
	if not requires_rollover then
		for _, entry in ipairs(self.LocationPath) do
			if entry.Id == RolloverName then
				requires_rollover = true
				break
			end
		end
	end
	-- cache for faster search when a rollover is required but is not open
	self.RequiresRollover = requires_rollover
end

function UILocationsPreset:GetError()
	if #self.LocationPath > 0 and not self.DisplayName then
		for _, item in ipairs(self.LocationPath) do
			if item:GetError() then goto continue end
		end
		return { "Please set a display name to be used in combo boxes where a UI location is chosen.", HintColor }
	end
::continue::
end


----- Ged support in the XWindow Inspector

function GedCreateUILocation(ged)
	CreateRealTimeThread(function()
		local id, err
		repeat
			id = ged:WaitUserInput("Enter location name:")
			if not id then return end
			if not id:match(UILocationsPreset.PresetIdRegex) then
				ged:ShowMessage("Error", "<center>The name must be an identifier\n(starts with a letter, contains letters/numbers/_ only).")
				return
			end
			if UILocations[id] and ged:WaitQuestion("Error", "<center>A UI location preset with that name already exists.\n\nOverwrite?", "Yes", "No") == "ok" then
				break
			end
		until not UILocations[id]
		if UILocations[id] then
			UILocations[id]:delete()
		end
		
		local win = ged:ResolveObj("SelectedWindow")
		local preset = UILocationsPreset:new{ LocationPath = {} }
		while win and not Dialogs[win] do
			if win == RolloverWin then
				table.insert(preset.LocationPath, 1, UILocationEntry:new{ Id = win.Id })
				win = RolloverControl
			else
				local id = win.Id
				if not id or id == "" then
					id = "any"
					win = win.parent -- for a control matched by context, we must match its direct parent control
				else
					win = win:ResolveId("node")
				end
				table.insert(preset.LocationPath, 1, UILocationEntry:new{ Id = id })
			end
		end
		if not win then
			ged:ShowMessage("Error", "<center>Unable to create a UI location - can't find a root parent dialog.")
			return
		end
		
		-- search for duplicates
		local result = "ok"
		ForEachPreset("UILocationsPreset", function(other)
			if other.DialogName == win.class and #other.LocationPath == #preset.LocationPath then
				for idx, entry in ipairs(other.LocationPath) do
					if preset.LocationPath[idx].Id ~= entry.Id then
						return
					end
				end
				result = ged:WaitQuestion("Duplicate Found", string.format("<center>An existing UI location matches this location's path.\n\nCreate a new location anyway?", "Yes", "No"))
				return "break"
			end
		end)
		if result ~= "ok" then return end
		
		preset.DialogName = win.class
		preset:SetGroup(preset.DialogName)
		preset:SetId(id)
		preset:SortPresets()
		preset:OpenEditor()
	end)
end


----- Registering of plugin UIs

GameVar("RegisteredPluginUIs", {})

if FirstLoad then
	PluginUIContainers = {}
end

local unpack = table.unpack
local find = table.find
local find_value = table.find_value
local remove = table.remove
local remove_entry = table.remove_entry
local insert = table.insert
function OnMsg.ChangeMap()
	PluginUIContainers = {}
	-- remove whatever should be cleared on map change
	for dialog_name, dialog_entries in pairs(RegisteredPluginUIs) do
		for location_preset, loc_preset_entries in pairs(dialog_entries) do
			for params, container_entries in pairs(loc_preset_entries) do
				for container_location, container_location_entries in pairs(container_entries) do
					for container_class, plugin_entries in pairs(container_location_entries) do
						for _, entry in ripairs(plugin_entries) do
							local plugin_id, plugin_ui_class, context, remove_on_map_change = unpack(entry)
							if remove_on_map_change then
								UnregisterPluginUI(location_preset, params, container_location, container_class, plugin_id)
							end
						end
					end
				end
			end
		end
	end
end

local function MatchParamsEntry(entries, params)
	local params_entry
	for temp_params, entry in pairs(entries) do
		if table.equal_values(temp_params, params) then
			params_entry = entry
			params = temp_params
			break
		end
	end
	return params_entry, params
end

function RegisterPluginUI(location_preset, params, container_location, container_class, plugin_id, plugin_ui_class, context, remove_on_map_change)
	assert(location_preset)
	if not location_preset then return end
	-- get the dialog name specified in the location preset
	local dlg_name = location_preset.DialogName
	
	-- list of plugins for the given dialog
	local dialog_entries = RegisteredPluginUIs[dlg_name] or {}
	RegisteredPluginUIs[dlg_name] = dialog_entries
	
	-- entries for the given location preset
	local loc_preset_entries = dialog_entries[location_preset] or {}
	dialog_entries[location_preset] = loc_preset_entries
	
	-- try to find an entry with the same params (not necessarily the same table)
	local params_entry
	params_entry, params = MatchParamsEntry(loc_preset_entries, params)
	params_entry = params_entry or {}
	loc_preset_entries[params] = params_entry
	
	local container_location_entries = params_entry[container_location] or {}
	params_entry[container_location] = container_location_entries
	
	local container_class_entries = container_location_entries[container_class] or {}
	container_location_entries[container_class] = container_class_entries
	
	-- don't add plugins with the same id multiple times
	if not find(container_class_entries, 1, plugin_id) then
		container_class_entries[#container_class_entries + 1] = { plugin_id, plugin_ui_class, context, remove_on_map_change }
	end
	-- force-update the affected dialog
	UpdatePluginLocation(location_preset, params, GetDialog(dlg_name), params_entry)
end

local function GetContainerId(location_preset, params, container_location, container_class)
	return xxhash(location_preset.id, tostring(params), container_location, container_class)
end

function UnregisterPluginUI(location_preset, params, container_location, container_class, plugin_id)
	assert(location_preset)
	if not location_preset then return end
	local dlg_name = location_preset.DialogName
	local dialog_entries = RegisteredPluginUIs[dlg_name]
	if not dialog_entries then return end
	local loc_preset_entries = dialog_entries[location_preset]
	local params_entry
	params_entry, params = MatchParamsEntry(loc_preset_entries, params)
	if not params_entry then return end
	local container_location_entries = params_entry[container_location]
	if not container_location_entries then return end
	local container_class_entries = container_location_entries[container_class]
	local container_id = GetContainerId(location_preset, params, container_location, container_class)
	if remove_entry(container_class_entries, 1, plugin_id) then
		local container = PluginUIContainers[container_id]
		local win = find_value(container, "Id", plugin_id)
		if win and win.window_state ~= "destroying" then
			win:delete()
		end
	end
	if #container_class_entries <= 0 then
		-- clean up all the empty entry tables
		container_location_entries[container_class] = nil
		if not next(container_location_entries) then
			params_entry[container_location] = nil
		end
		if not next(params_entry) then
			loc_preset_entries[params] = nil
		end
		if not next(loc_preset_entries) then
			dialog_entries[location_preset] = nil
		end
		if not next(dialog_entries) then
			RegisteredPluginUIs[dlg_name] = nil
		end
		local container = PluginUIContainers[container_id]
		if container and container.window_state ~= "destroying" then
			container:delete()
		end
	end
end


----- Creating and updating plugin UIs

function UpdatePluginLocation(location_preset, params, dialog, container_entries)
	local win, attach, attach_spot = ResolveUILocation(location_preset.id, params, dialog)
	for container_location, container_location_entries in pairs(container_entries) do
		for container_class, plugin_entries in pairs(container_location_entries) do
			local container_id = GetContainerId(location_preset, params, container_location, container_class)
			local container = PluginUIContainers[container_id]
			local container_state = container and container.window_state
			if container and (not win or container_state == "destroying") then
				if container_state ~= "destroying" then
					container:delete()
				end
				container = nil
				PluginUIContainers[container_id] = nil
			end
			if not win then goto continue end
			-- create the container if none is already present
			if not container then
				if container_location == "before" or container_location == "after" then
					-- copy the ZOrder of the sibling to preserve the sorting order after insertion
					local ZOrder = win.ZOrder
					local parent = win.parent
					local idx = find(parent, win)
					container = g_Classes[container_class]:new({
						ZOrder = ZOrder,
					}, parent)
					local new_idx = find(parent, container)
					local target_location = container_location == "after" and idx + 1 or idx
					-- insert in the proper location
					if target_location ~= new_idx then
						remove(parent, new_idx)
						insert(parent, target_location, container)
					end
				else
					container = g_Classes[container_class]:new({
						Dock = container_location,
					}, win)
				end
				
				if attach then
					container:AddDynamicPosModifier({
						id = "attached_ui",
						target = attach,
						spot_type = IsValid(attach) and EntitySpots[attach_spot]
					})
				end
				
				container:Open()
				PluginUIContainers[container_id] = container
			end
			-- go over all container entries
			for _, entry in ipairs(plugin_entries) do
				local plugin_id, plugin_ui_class, context = unpack(entry)
				if not find(container, "Id", plugin_id) then
					local plugin = g_Classes[plugin_ui_class]:new({
						Id = plugin_id,
					}, container, context)
					plugin:Open()
				end
			end
			::continue::
		end
	end
end

local function lUpdateDialog(dialog, name, force)
	if not RegisteredPluginUIs then return end
	local RegisteredPluginUIs = RegisteredPluginUIs
	local RolloverWin = RolloverWin
	
	if next(RegisteredPluginUIs[name]) then
		-- go over the entries for this dialog specifically
		for location_preset, loc_preset_entries in pairs(RegisteredPluginUIs[name]) do
			if force or (location_preset.RequiresRollover and RolloverWin and
				(RolloverWin.measure_update or RolloverWin.layout_update) or
				(dialog.measure_update or dialog.layout_update)) then
				for params, container_entries in pairs(loc_preset_entries) do
					UpdatePluginLocation(location_preset, params, dialog, container_entries)
				end
			end
		end
	end
end
	
function ForceUpdateRegisteredPluginDialog(dialog)
	if not RegisteredPluginUIs or not dialog or not Dialogs[dialog] then return end
	lUpdateDialog(dialog, Dialogs[dialog], "force")
end

function OnMsg.DesktopUpdate(desktop)
	if not RegisteredPluginUIs then return end
	for name, dialog in pairs(Dialogs) do
		if type(name) == "string" then
			lUpdateDialog(dialog, name)
		end
	end
	-- check the rollover as well
	lUpdateDialog(RolloverWin, RolloverName)
end


-- container classes

DefineClass.HPluginContainer = {
	__parents = { "XWindow" },
	LayoutMethod = "HList",
}

DefineClass.VPluginContainer = {
	__parents = { "XWindow" },
	LayoutMethod = "VList",
}