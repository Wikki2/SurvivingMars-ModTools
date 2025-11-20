local type = type

----- GedFilter

DefineClass.GedFilter = {
	__parents = { "InitDone" },
	properties = {
		{ id = "Match", editor = "nested_list", class = "PresetFilterMatch", default = false, require_prop = "FilteredPreset", auto_expand = true },
	},
	
	ged = false,
	target_name = false,
	supress_filter_reset = false,
	FilterName = Untranslated("Filter"),
	FilteredPreset = false,
}

function GedFilter:ResetTarget(socket)
	if self.target_name and socket then
		local obj = socket:ResolveObj(self.target_name)
		self.supress_filter_reset = true
		ObjModified(obj)
		self.supress_filter_reset = false
	end
end

function GedFilter:OnEditorSetProperty(prop_id, old_value, ged)
	self:ResetTarget(ged)
end

function GedFilter:TryReset(ged)
	if self.supress_filter_reset then return false end
	for _, prop in ipairs(self:GetProperties()) do
		self:SetProperty(prop.id, self:GetDefaultPropertyValue(prop.id, prop))
	end
	GedForceUpdateObject(self)
	ObjModified(self)
	return true
end

RecursiveCallMethods.FilterObject = "and"

function GedFilter:FilterObject(object)
	for _, match in ipairs(self.Match) do
		local prop = match.prop or ""
		if prop ~= "" then
			local value = match.value
			if value ~= nil then
				local obj_value = object:GetProperty(prop)
				if obj_value ~= value then
					local value_type = type(value)
					if value_type ~= "table" or value_type ~= type(obj_value) then
						return false
					end
					local meta = getmetatable(obj_value)
					if meta and meta.__eq then
						return false
					end
					if not table.equal_values(value, obj_value) then
						return false
					end
				end
			end
		end
	end
	return true
end

function GedFilter:PrepareForFiltering()
end

function GedFilter:DoneFiltering(displayed_count, filtered --[[ passed for GedListPanel filters only ]])
end

DefineClass.PresetFilterMatch = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "PropIdx", name = "Prop", editor = "choice", default = 1, items = function(self) return self:UpdateModifiedProps() end },
		{ id = "ValueIdx", name = "Value", editor = "choice", default = 1, items = function(self) return self:UpdateModifiedValues() end  },
	},
	EditorView = Untranslated("<prop_text> = <value_text>"),
	prop_items = false,
	value_items = false,
	prop_text = "",
	value_text = "",
}

function PresetFilterMatch:GetPresetDef()
	local filter = GetParentTableOfKindNoCheck(self, "GedFilter")
	local preset = filter and filter.FilteredPreset or ""
	return g_Classes[preset], filter
end

function PresetFilterMatch:SetPropIdx(idx)
	self.PropIdx = idx
	self.prop = table.get(self.prop_items, self.PropIdx, "prop_id") or nil
	self.prop_text = table.get(self.prop_items, self.PropIdx, "text") or nil
	self:UpdateModifiedValues()
	self:SetValueIdx(nil)
end

function PresetFilterMatch:SetValueIdx(idx)
	self.ValueIdx = idx
	self.value = table.get(self.value_items, self.ValueIdx, "prop_value") or nil
	self.value_text = table.get(self.value_items, self.ValueIdx, "text") or nil
end

function PresetFilterMatch:UpdateModifiedProps()
	local items = {}
	self.prop_items = items
	local def = self:GetPresetDef()
	if def then
		local values = {}
		local all_props = def:GetProperties()
		ForEachPresetExtended(def, function(preset)
			for _, prop in ipairs(all_props) do
				local value = preset:GetProperty(prop.id)
				if value ~= nil then
					table.set(values, prop.id, value, true)
				end
			end
		end)
		local blacklisted_editors = {
			property_array = true, nested_list = true, nested_obj = true, expression = true,
			func = true, prop_table = true, script = true,
		}
		local props = {}
		for _, meta in ipairs(all_props) do
			local editor = meta.editor or ""
			if editor ~= ""
			and not blacklisted_editors[editor]
			and table.count(values[meta.id]) > 1
			then
				props[meta.id] = IsT(meta.name) and TTranslate(meta.name) or meta.name or meta.id
			end
		end
		props.id = nil
		props.group = nil
		for prop_id, name in pairs(props) do
			items[#items + 1] = { prop_id = prop_id, text = name }
		end
	end
	if #items == 0 then
		items[1] = { value = 1, text = "" }
	else
		table.sortby_field(items, "text")
		for i, item in ipairs(items) do
			item.value = i
		end
	end
	return items
end

function PresetFilterMatch:UpdateModifiedValues()
	local items = {}
	self.value_items = items
	local prop = self.prop or ""
	local def = prop ~= "" and self:GetPresetDef()
	if def then
		local values = {}
		ForEachPresetExtended(def, function(preset)
			local value = preset:GetProperty(prop)
			if value ~= nil then
				values[value] = true
			end
		end)
		local value_to_text
		local meta = def:GetPropertyMetadata(prop)
		local editor = meta and meta.editor
		local prop_items = meta.items and prop_eval(meta.items, def, meta)
		if #prop_items > 0 and type(prop_items[1]) == "table" and (prop_items[1].id or prop_items[1].value) then
			value_to_text = {}
			for _, item in ipairs(prop_items) do
				value_to_text[item.id or item.value] = item.text
			end
		end
		local texts = {}
		for value in pairs(values) do
			local text = value_to_text and value_to_text[value]
				or IsSet(value) and table.concat(table.keys(value, true), ", ")
				or ListProperties[editor] and table.concat(value, ", ")
				or editor == "color" and string.format("RGBA(%d %d %d %d)", GetRGBA(value))
				or editor == "rgbrm" and string.format("RGBRM(%d %d %d %d %d)", GetRGBRM(value))
				or tostring(value)
			if not texts[text] then
				texts[text] = value
				items[#items + 1] = { text = text, prop_value = value }
			end
		end
	end
	if #items == 0 then
		items[1] = { value = 1, text = "" }
	else
		table.sortby_field(items, "text")
		for i, item in ipairs(items) do
			item.value = i
		end
	end
	return items
end

----

if FirstLoad then
	GedConnections = setmetatable({}, weak_values_meta)
	GedObjects = {} -- global mapping object -> { name1, socket1, name2, socket1, name3, socket2, ... }
	GedTablePropsCache = {} -- caches properties of the bound objects; this prevents issues when editing nested_obj/list props that work via Get/Set functions
	g_gedListener = false

	GedTreePanelCollapsedNodes = setmetatable({}, weak_keys_meta)
end

config.GedPort = config.GedPort or 44000

function ListenForGed(search_for_port)
	StopListenForGed()
	g_gedListener = BaseSocket:new{
		socket_type = "GedGameSocket",
	}
	local port_start = config.GedPort or 44000
	local port_end = port_start + (search_for_port and 100 or 1)
	for port = port_start, port_end do
		local err = g_gedListener:Listen("*", port)
		if not err then
			g_gedListener.port = port
			return true
		elseif err == "address in use" then
			print("ListenForGed: Address in use. Trying with another port...")
		else
			return false
		end
	end
	return false
end

function StopListenForGed()
	if g_gedListener then
		g_gedListener:delete()
		g_gedListener = false
	end
end

if config.GedLanguageEnglish then
	if FirstLoad or ReloadForDlc then
		TranslationTableEnglish = false -- for the Mod Editor on PC
	end

	function GedTranslate(T, context_obj, check)
		local old_table = TranslationTable
		TranslationTable = TranslationTableEnglish
		local ret = _InternalTranslate(T, context_obj, check)
		TranslationTable = old_table
		return ret
	end
else
	GedTranslate = _InternalTranslate
end

function OpenGed(id, in_game, extra_cmd_params)
	if not g_gedListener then
		ListenForGed(true)
	end
	if config.GedLanguageEnglish and not TranslationTableEnglish then
		if GetLanguage() == "English" then
			TranslationTableEnglish = TranslationTable
		else
			TranslationTableEnglish = {}
			LoadTranslationTablesFolder("EnglishLanguage/CurrentLanguage/", "English", TranslationTableEnglish)
		end
	end
	local port = g_gedListener.port
	if not port then
		print("Could not start the ged listener")
		return
	end
	id = id or AsyncRand()
	if in_game then
		assert(GedSocket, "Ged source files not loaded")
		local socket = GedSocket:new() -- if GedSocket is missing the Ged sources are not loaded
		local err = socket:WaitConnect(10000, "localhost", port)
		if err then
			socket:delete()
		else
			socket:Call("rfnGedId", id)
		end
	else
		local exe_name = GetExecFilename()
		local exe_dir = GetExecDirectory()
		if config.NoDebugInGed and Platform.debug then
			-- start GED without debugging
			local modding_exe_tag = "Debug"
			local no_debug_exe = string.gsub(exe_name, modding_exe_tag, "")
			if no_debug_exe ~= exe_name and io.exists(exe_dir .. no_debug_exe) then
				exe_name = no_debug_exe
			end
		end
		local exec_path = exe_dir .. exe_name
		local path = string.format('"%s" %s -ged=%s -address=127.0.0.1:%d %s %s', exec_path, config.DebugIgnoreErrors and "-no_interactive_asserts" or "", tostring(id), port, config.RunUnpacked and "-unpacked" or "", extra_cmd_params or "")
		local start_func
		if Platform.linux or Platform.osx then
			start_func = function(path)
				local exit_code, _, std_error  = os.execute(path .. " &")
				return exit_code, std_error
			end
		else
			start_func = function(path)
				local err, exit_code, output, err_message = AsyncExec(path, nil, false, false, nil, -1)
				if err then return false, err end
				return exit_code, err_message
			end
		end
		local exit_code, std_error  = start_func(path)
		if exit_code ~= 0 then
			print("Could not launch Ged from:", path, "\nExec error:", std_error)
			return
		end
	end
	local timeout = 60000 
	while timeout do
		if GedConnections[id] then
			return GedConnections[id]
		end
		timeout = WaitMsg("GedConnection", timeout)
	end
end

local ged_print = CreatePrint{
	"ged",
	format = "printf",
	output = DebugPrint,
}

function OpenGedApp(template, root, context, id, in_game, extra_cmd_params)
	assert(root ~= nil)
	if not IsRealTimeThread() or not CanYield() then
		CreateRealTimeThread(OpenGedApp, template, root, context, id, in_game)
		return
	end
	if in_game == nil then
		local class = g_Classes[template]
		if class then
			if class.__generated_by_class == "XDef" then
				local xdef = XDefs[template]
				if not xdef then
					in_game = false
				else
					in_game = xdef.save_in ~= "Ged" and xdef.save_in ~= "GameGed"
				end
			else
				in_game = true
			end
		else
			in_game = XTemplates[template] and XTemplates[template].save_in ~= "Ged" and XTemplates[template].save_in ~= "GameGed"
		end
	end
	context = context or {}
	if context.dark_mode == nil then
		context.dark_mode = GetDarkModeSetting()
	end
	local g_GedApp = rawget(_G, "g_GedApp")
	context.color_picker_palette = g_GedApp and g_GedApp.color_picker_palette or const.ColorPickerPalette:ColorsPlainObj()
	context.color_picker_scale = g_GedApp and g_GedApp.color_picker_scale or EditorSettings:GetColorPickerScale()
	context.game_ui_scale = GetUIScale() -- used for displaying T previews in text properties (see GedTextPreviewRollover)
	context.ui_scale = g_GedApp and g_GedApp.ui_scale or EditorSettings:GetGedUIScale()
	context.max_fps = g_GedApp and g_GedApp.max_fps or hr.MaxFps
	context.in_game = in_game
	context.game_real_time = RealTime()
	context.mantis_project_id = GetMantisProjectId()
	context.mantis_copy_url_btn = config.MantisCopyUrlButton
	context.bug_report_tags = GetBugReportTagsForGed()
	local ged = OpenGed(id, in_game, extra_cmd_params)
	if not ged then return end
	ged.app_template = template
	ged.context = context
	ged.in_game = in_game
	ged:BindObj("root", root)
	local err = ged:Call("rfnOpenApp", template, context, id)
	if err then
		printf("OpenGedApp('%s') error: %s", tostring(template), tostring(err))
	end
	Msg("GedOpened", ged.ged_id)

	local preset_class = context and context.PresetClass
	ged_print("Opened %s with class %s, id %s", tostring(template), tostring(preset_class), tostring(ged.ged_id))
	return ged
end

function CloseGedApp(gedsocket, wait)
	if GedConnections[gedsocket.ged_id] then
		gedsocket:Close()
		if wait then
			local id
			repeat
				local _, id = WaitMsg("GedClosing")
			until id == gedsocket.ged_id
		end
	end
end

function FindGedApp(template, preset_class, context_param_name, context_param_value)
	for id, conn in pairs(GedConnections) do
		if conn.app_template == template and 
			(not preset_class or conn.context.PresetClass == preset_class) and
			(not context_param_name or conn.context[context_param_name] == context_param_value) then
			return conn
		end
	end
end

function FindAllGedApps(template, preset_class)
	local connections = setmetatable({}, weak_values_meta)
	for id, conn in pairs(GedConnections) do
		if conn.app_template == template and 
			(not preset_class or conn.context.PresetClass == preset_class) then
			table.insert(connections, conn)
		end
	end
	
	return connections
end

function OpenGedAppSingleton(template, root, context, id, in_game)
	local app = FindGedApp(template)
	if app then
		app:Call("rfnApp", "Activate", context)
		app:BindObj("root", root)
		if app.last_app_state and app.last_app_state.root then
			local sel = app.last_app_state.root.selection
			if sel and type(sel[1]) == "table" then
				app:SetSelection("root", {1}, {1}) -- tree panel
			else
				app:SetSelection("root", 1, {1}) -- list panel
			end
		end
		app:ResetUndoQueue()
		app.last_app_state = false -- the last app state won't make sense for a new root object
		return app
	end
	return OpenGedApp(template, root, context, id, in_game)
end

function OnMsg.BugReportStart(print_func)
	local list = {}
	for key, ged in sorted_pairs(GedConnections) do
		local preset_class = ged.context and ged.context.PresetClass
		list[#list+1] = "\t" .. tostring(ged.app_template) .. " with preset class " .. tostring(preset_class) .. " and id " ..  tostring(ged.ged_id)
	end
	if #list == 0 then
		return
	end
	print_func("Opened GedApps:\n" .. table.concat(list, "\n") .. "\n")
end


----- GedGameSocket

DefineClass.GedGameSocket = {
	__parents = { "MessageSocket" },
	msg_size_max = 256*1024*1024,
	call_timeout = false,
	ged_id = false,
	app_template = false,
	context = false,
	
	root_names = false, -- array of the names of root objects; these are always updated when any object is edited
	bound_objects = false, -- mapping name -> object
	bound_objects_svalue = false, -- mapping name -> cached value (string)
	bound_objects_func = false, -- mapping name -> process_function
	bound_objects_path = false, -- mapping name -> list of BindObj calls from root to this object
	bound_objects_filter = false, -- mapping name -> GedFilter object
	prop_bindings = false,
	
	last_app_state = false,
	selected_object = false,
	selection_table = false, -- a table of all selected objects (including selected_object)
	op_panel_context = false, -- stores the object name of the currently executed op (to be used by the op_fn)
	tree_panel_collapsed_nodes = false,
	
	-- undo/redo support
	undo_position = 0, -- idx of the next undo entry that will be executed with Ctrl-Z
	undo_queue = false,
	redo_in_progress = false,
	
	-- browse history
	history_list = false,
	history_current_obj = false -- the object in current preset
}

function GedGameSocket:Init()
	self.root_names = { "root" }
	self.bound_objects = {}
	self.bound_objects_svalue = {}
	self.bound_objects_func = {}
	self.bound_objects_path = {}
	self.bound_objects_filter = {}
	self.prop_bindings = {}
	self:ResetUndoQueue()
end

function GedGameSocket:Done()
	Msg("GedClosing", self.ged_id)
	ged_print("Closed %s with id %s", tostring(self.app_template), tostring(self.ged_id))
	GedNotify(self.selected_object, "OnEditorSelect", false, self)
	Msg("GedOnEditorSelect", self.selected_object, false, self)
	for name in pairs(self.bound_objects) do
		self:UnbindObj(name, "leave_values")
	end
	Msg("GedClosed", self)
	GedSetUiStatus("ged_multi_select")
end

function GedGameSocket:Close()
	self:Send("rfnGedQuit")
end

function GedGameSocket:ResetUndoQueue()
	self.undo_position = 0
	self.undo_queue = {}
end

function GedGameSocket:rfnGedId(id)
	assert(not GedConnections[id], "Duplicate Ged id " .. tostring(id))
	GedConnections[id] = self
	self.ged_id = id
	Msg("GedConnection", id)
end

function GedGameSocket:OnDisconnect(reason)
	if GedConnections[self.ged_id] then
		self:delete()
		GedConnections[self.ged_id] = nil
	end
end

local prop_prefix = "prop:"
function TreeNodeByPath(root, key1, key2, ...)
	if key1 == nil or not root then
		return root
	end
	
	local key_type = type(key1)
	assert(key_type == "number" or key_type == "string")
	if key_type == "number" then
		local f = root.GedTreeChildren
		root = f and f(root) or root
	end
	
	local prop_name = type(key1) == "string" and key1:starts_with(prop_prefix) and key1:sub(#prop_prefix + 1)
	if prop_name then
		if GedTablePropsCache[root] and GedTablePropsCache[root][prop_name] ~= nil then
			root = GedTablePropsCache[root][prop_name]
		else
			root = root:GetProperty(prop_name)
		end
		if key2 == nil then
			return root, prop_name
		end
	else
		root = rawget(root, key1)
	end
	return TreeNodeByPath(root, key2, ...)
end

function GedGameSocket:ResolveObj(name, ...)
	if name then
		local idx = string.find(name, "|")
		if idx then
			name = string.sub(name, 1, idx - 1)
		end
	end
	return TreeNodeByPath(self.bound_objects[name or false], ...)
end

function GedGameSocket:ResolveName(obj)
	if not obj then return end
	for name, bobj in pairs(self.bound_objects) do
		if obj == bobj then
			return name
		end
	end
end

function GedGameSocket:FindFilter(name)
	local filter = self.bound_objects_filter[name]
	if filter then return filter end
	
	local obj_name, view = name:match("(.+)|(.+)")
	if obj_name and view then
		return self.bound_objects_filter[obj_name]
	end
	
	for filter_name, filter in pairs(self.bound_objects_filter) do
		local obj_name, view = filter_name:match("(.+)|(.+)")
		if obj_name and view and obj_name == name then
			return filter
		end
	end
end

function GedGameSocket:ResetFilter(obj_name)
	local filter = self:FindFilter(obj_name)
	if filter and filter:TryReset(self) then
		filter:ResetTarget(self)
	end
end

function GedGameSocket:BindObj(name, obj, func, dont_send)
	assert(type(name) == "string")
	if not obj or not name then return end
	
	obj = GedRemapBinding(obj, self)
	if not func and rawequal(obj, self.bound_objects[name]) then return end
	self:UnbindObj(name)
	
	func = func or function(obj, filter) return tostring(obj) end
	local sockets = GedObjects[obj] or {}
	GedObjects[obj] = sockets
	sockets[#sockets + 1] = name
	sockets[#sockets + 1] = self
	self.bound_objects[name] = obj
	self.bound_objects_func[name] = func
	if not dont_send then
		local ok, values = procall(func, obj, self:FindFilter(name))
		if not ok then return end
		local vpstr = ValueToLuaCode(values, nil, pstr("", 1024))
		if vpstr ~= self.bound_objects_svalue[name] then
			self.bound_objects_svalue[name] = vpstr
			self:Send("rfnObjValue", name, vpstr, true)
		end
	end
	Msg("GedBindObj", obj, name, self)
end

function GedGameSocket:UnbindObj(name, leave_values)
	local obj = self.bound_objects[name]
	if obj then
		local sockets = GedObjects[obj]
		if sockets then
			for i = 1, #sockets - 1, 2 do
				if sockets[i] == name and sockets[i + 1] == self then
					table.remove(sockets, i)
					table.remove(sockets, i)
				end
			end
			if #sockets == 0 then
				GedObjects[obj] = nil
			end
		end
		self.prop_bindings[obj] = nil
		GedTablePropsCache[obj] = nil
		if IsKindOf(obj, "GedMultiSelectAdapter") then
			GedMultiSelectAdapters[obj] = nil
		end
	end
	if leave_values then return end
	self.bound_objects[name] = nil
	self.bound_objects_svalue[name] = nil
	self.bound_objects_func[name] = nil
	self.bound_objects_path[name] = nil
end

function GedGameSocket:UnbindObjs(name_prefix, leave_values)
	for name in pairs(self.bound_objects) do
		if string.starts_with(name, name_prefix) then
			self:UnbindObj(name, leave_values)
		end
	end
end

function GedGameSocket:GetParentOfKind(name, type_name)
	-- find object's bind name if we are searching by object
	if type(name) == "table" then
		for objname, obj in pairs(self.bound_objects) do
			if name == obj then
				name = objname
				break
			end
		end
		if type(name) == "table" then return end
	end

	local bind_path = self.bound_objects_path[name:match("(.+)|.+") or name]
	if not bind_path then return end

	-- return the last parent that matches
	local indexes_flattened = {}
	for i = 2, #bind_path do
		local subpath = bind_path[i]
		if type(subpath) == "table" then
			for u = 1, #subpath do
				-- a table here represents multiple selection handled by GedMultiSelectAdapter; we can't find bind parents below that level
				if type(subpath[u]) == "table" then
					goto completed
				end
				table.insert(indexes_flattened, subpath[u])
			end
		else
			table.insert(indexes_flattened, subpath)
		end
	end
::completed::

	local obj, last_matching = self.bound_objects[bind_path[1]], nil
	for _, key in ipairs(indexes_flattened) do
		obj = TreeNodeByPath(obj, key)
		if IsKindOf(obj, type_name) then
			last_matching = obj
		end
	end
	return last_matching
end

function GedGameSocket:GetParentsList(name)
	local all_parents = {}
	local bind_path = self.bound_objects_path[name:match("(.+)|.+") or name]
	if bind_path then
		local obj = self.bound_objects[bind_path[1]]
		table.insert(all_parents, obj)
		for i = 2, #bind_path - 1 do
			table.insert(all_parents, self.bound_objects[bind_path[i].name])
		end
	end
	return all_parents
end

function GedGameSocket:OnParentsModified(name)
	local all_parents = self:GetParentsList(name)
	-- call in reverse order, so a preset would be marked as dirty before the preset tree is refreshed
	for i = #all_parents, 1, -1 do
		ObjModified(all_parents[i])
	end
	assert(next(SuspendObjModifiedReasons)) -- assume that SuspendObjModified is called and will prevent multiple updates of the same object
	for _, name in ipairs(self.root_names) do
		ObjModified(self.bound_objects[name])
	end
end

function GedGameSocket:GatherAffectedGameObjects(obj)
	local ret = {}
	local objs_and_parents = self:GetParentsList(self:ResolveName(obj))
	table.insert(objs_and_parents, obj)
	for _, obj in ipairs(objs_and_parents) do
		if IsValid(obj) then
			table.insert(ret, obj)
		elseif IsKindOf(obj, "GedMultiSelectAdapter") then
			table.iappend(ret, obj.__objects)
		end
	end
	ret = table.validate(table.get_unique(ret))
	return #ret > 0 and ret
end

function GedGameSocket:RestoreAppState(undo_entry)
	-- 1. Set pending selection in all panels (will be set when panel data arrives)
	local app_state = undo_entry and undo_entry.app_state or self.last_app_state
	for context, state in pairs(app_state) do
		local sel = state.selection
		if sel then
			self:SetSelection(context, sel[1], sel[2], not "notify", "restoring_state", app_state.focused_panel == context)
		end
	end
	
	-- 2. Rebind each panel to its former object
	if undo_entry then
		self.bound_objects_path = table.copy(undo_entry.bound_objects_path, "deep")
		self.bound_objects_func = table.copy(undo_entry.bound_objects_func)
		self:SetLastAppState(app_state)
	end
	self:RebindAll()
end

function GedGameSocket:RebindAll()
	-- iterate a copy of the keys as the bound_objects changes while iterating
	for idx, name in ipairs(table.keys(self.bound_objects)) do
		if not name:find("|", 1, true) then
			local obj_path = self.bound_objects_path[name]
			local obj = self.bound_objects[obj_path and obj_path[1] or name]
			if obj then
				if obj_path then
					for i = 2, #obj_path do
						local path = obj_path[i]
						local last_entry = #path > 0 and path[#path]
						if type(last_entry) == "table" then
							obj = TreeNodeByPath(obj, unpack_params(path, 1, #path - 1))
							obj = GedMultiSelectAdapter:new{ __objects = table.map(last_entry, function(idx) return TreeNodeByPath(obj, idx) end) }
						else
							obj = TreeNodeByPath(obj, unpack_params(path))
						end
					end
				end
				if obj then
					local func = self.bound_objects_func[name]
					self:UnbindObj(name)
					self:UnbindObjs(name .. "|") -- unbind all views, Ged will rebind them
					self:BindObj(name, obj, func)
					self.bound_objects_path[name] = obj_path -- restore bind path as UnbindObj removes it
				elseif not self.bound_objects_filter[name] then
					self:UnbindObj(name)
				end
			end
		end
	end
end

function GedGameSocket:rfnBindFilterObj(name, filter_name, filter_class_or_instance)
	local filter = filter_class_or_instance
	if type(filter) == "string" then
		filter = _G[filter]:new()
	elseif not filter then
		filter = self:ResolveObj(filter_name)
	end
	assert(IsKindOf(filter, "GedFilter"))
	filter.ged = self
	filter.target_name = name
	filter.FilteredPreset = table.get(self, "context", "PresetClass")
	self:BindObj(filter_name, filter)
	
	self.bound_objects_filter[name] = filter
end

function GedGameSocket:rfnBindObj(name, obj_address, func_name, ...)
	if func_name and not (type(func_name) == "string" and string.starts_with(func_name, "Ged")) then
		assert(not "func_name should start with 'Ged'")
		return
	end
	local parent_name, path
	if type(obj_address) == "table" then
		parent_name, path = obj_address[1], table.copy(obj_address)
		table.remove(path, 1)
	else
		parent_name, path = obj_address, empty_table
	end
	
	local params = pack_params(...)
	local obj, prop_id = self:ResolveObj(parent_name, unpack_params(path))
	self:BindObj(name, obj, func_name and function(obj, filter) return _G[func_name](obj, filter, unpack_params(params)) end)
	
	if next(path) then
		local bind_path = self.bound_objects_path[parent_name]
		bind_path = bind_path and table.copy(bind_path, "deep") or { parent_name }
		path.name = name
		table.insert(bind_path, path)
		self.bound_objects_path[name] = bind_path
	end
	if obj and prop_id and not name:find("|", 1, true) then
		assert(#path == 1)
		self.prop_bindings[obj] = { parent = self.bound_objects[parent_name], prop_id = prop_id }
	end
end

function GedGameSocket:SetLastAppState(app_state)
	self.last_app_state = app_state
	for key, value in pairs(app_state) do
		if type(value) == "table" and value.selection then
			self:UpdateObjectsFromPanelSelection(key)
		end
	end
end

function GedGameSocket:GetSelectedObjectsParent(panel, selection)
	local parent = self:ResolveObj(panel)
	if not parent then return end
	local path = selection[1]
	if type(path) == "table" then
		local children_fn = function(obj) return obj.GedTreeChildren and obj.GedTreeChildren(obj) or obj end
		for i = 1, #path - 1 do
			parent = children_fn(parent)[path[i]]
			if not parent then return end
		end
		parent = children_fn(parent)
	end
	return parent
end

function GedGameSocket:UpdateObjectsFromPanelSelection(panel)
	local state = self.last_app_state[panel]
	local selection = state.selection
	if type(selection[2]) == "table" and next(selection[2]) then
		local objects = {}
		local parent = self:GetSelectedObjectsParent(panel, selection)
		if not parent then return end
		for i, idx in ipairs(selection[2]) do
			objects[i] = parent[idx]
		end
		state.selected_objects = objects
	else
		state.selected_objects = nil
	end
end

function GedGameSocket:UpdatePanelSelectionFromObjects(panel)
	if not self.last_app_state then return end
	
	panel = panel:match("(.+)|.+")
	local state = self.last_app_state[panel]
	local selection = state.selection
	local objects = state.selected_objects
	if selection and type(objects) == "table" then
		local objects_idxs = {}
		local parent = self:GetSelectedObjectsParent(panel, selection)
		if not parent then return end
		if type(parent) == "table" then
			for _, obj in ipairs(objects) do
				objects_idxs[#objects_idxs + 1] = table.find(parent, obj) or nil
			end
		end
		if #objects_idxs ~= #objects then
			-- we failed finding the objects in their former parent, perform a fully recursive search
			local root = self:ResolveObj(panel)
			local path, selected_idxs = RecursiveFindTreeItemPaths(root, objects)
			if path then
				self:SetSelection(panel, path, selected_idxs, not "notify")
				return
			end
		end
		if not table.iequal(state.selection[2], objects_idxs) then
			if type(selection[1]) == "table" then
				selection[1][#selection[1]] = objects_idxs[1]
			end
			selection[2] = objects_idxs
			self:SetSelection(panel, selection[1], selection[2], not "notify")
		end
	end
end

function GedGameSocket:rfnStoreAppState(app_state)
	self:SetLastAppState(app_state)
end

function GedGameSocket:OnObjectSelectedStatusChange(obj, was_selected, is_selected, panel_context)
	assert(type(was_selected) == "boolean" and type(is_selected) == "boolean") -- true/false are expected, see if condition below
	if was_selected ~= is_selected then
		GedNotify(obj, "OnEditorMultiSelect", is_selected, self)
		Msg("GedOnEditorMultiSelect", obj, is_selected, self, panel_context)
	end
	
	local sel = self.selected_object
	if not is_selected and obj == sel or -- current single selection is unselected
	       is_selected and not sel       -- a new object is selected, and we have no single selection
	then
		GedNotify(obj, "OnEditorSelect", is_selected, self)
		Msg("GedOnEditorSelect", obj, is_selected, self, panel_context)
		self.selected_object = is_selected and obj or false
	end
end

function GedGameSocket:OnSelectionChange(name, panel_context, new_selection)
	if #new_selection == 1 and self.selected_object == new_selection[1] then
		GedNotify(self.selected_object, "OnEditorReselect", self)
		Msg("GedOnEditorReselect", self.selected_object, self, panel_context)
		return
	end
	
	local is_selected = table.invert(new_selection)
	for _, obj in ipairs(self.selection_table) do
		self:OnObjectSelectedStatusChange(obj, true, not not is_selected[obj], panel_context) -- clears self.selected_object if encountered
	end
	local was_selected = table.invert(self.selection_table or empty_table)
	for _, obj in ipairs(new_selection) do
		self:OnObjectSelectedStatusChange(obj, not not was_selected[obj], true, panel_context) -- sets self.selected_object if it's empty
	end
	self.selection_table = new_selection
	
	if self.last_app_state and self.last_app_state[name] then
		self.last_app_state[name].selection = nil
	end
end

function GedGameSocket:rfnSelectAndBindObj(name, obj_address, func_name, ...)
	self:rfnBindObj(name, obj_address, func_name, ...)
	
	local new_selection = { self:ResolveObj(name) }
	local panel_context = obj_address and obj_address[1]
	self:OnSelectionChange(name, panel_context, new_selection)
end

function GedGameSocket:rfnSelectAndBindMultiObj(name, obj_address, obj_children_list, func_name, ...)
	PauseInfiniteLoopDetection("BindMultiObj")
	if #obj_children_list > 80 then
		GedSetUiStatus("ged_multi_select", "Please wait...") -- cleared in GedGetValues
	end
	
	self:rfnBindMultiObj(name, obj_address, obj_children_list, func_name, ...)
	
	local new_selection = self:ResolveObj(name).__objects
	local panel_context = obj_address and obj_address[1]
	self:OnSelectionChange(name, panel_context, new_selection)
	
	ResumeInfiniteLoopDetection("BindMultiObj")
end

function GedGameSocket:rfnBindMultiObj(name, obj_address, obj_children_list, func_name, ...)
	local parent_name, path
	if type(obj_address) == "table" then
		parent_name, path = obj_address[1], obj_address
		table.remove(path, 1)
	else
		parent_name, path = obj_address, {}
	end 
	local obj = self:ResolveObj(parent_name, unpack_params(path))
	if not obj then
		return
	end
	
	table.sort(obj_children_list)
	local obj_list = table.map(obj_children_list, function(el) return TreeNodeByPath(obj, el) end)
	if #obj_list == 0 then
		return
	end
	obj = GedMultiSelectAdapter:new{ __objects = obj_list }
	
	local params = pack_params(...)
	self:BindObj(name, obj, func_name and function(obj) return _G[func_name](obj, unpack_params(params)) end)
	
	local bind_path = self.bound_objects_path[parent_name]
	bind_path = bind_path and table.copy(bind_path, "deep") or { parent_name }
	table.insert(path, obj_children_list)
	path.name = name
	table.insert(bind_path, path)
	self.bound_objects_path[name] = bind_path
end
	
function GedGameSocket:rfnUnbindObj(name, to_prefix)
	self:UnbindObj(name)
	if to_prefix then
		self:UnbindObjs(name .. to_prefix)
	end
end

function GedGameSocket:rfnGedActivated(initial)
	Msg("GedActivated", self, initial)
end

function GedGameSocket:NotifyEditorSetProperty(obj, prop_id, old_value, multi)
	Msg("GedPropertyEdited", self.ged_id, obj, prop_id, old_value)
	GedNotify(obj, "OnEditorSetProperty", prop_id, old_value, self, multi)
end

function GedGameSocket:Op(app_state, op_name, obj_name, params)
	local op_fn = _G[op_name]
	if not op_fn then
		print("Ged - unrecognized op", op_name)
		return "not found"
	end
	
	SuspendObjModified("GedOp")
	self.op_panel_context = obj_name
	
	local obj = self:ResolveObj(obj_name)
	local game_objects = IsEditorActive() and obj and self:GatherAffectedGameObjects(obj)
	local editor_undo_queue
	if game_objects then
		local name = "Edit objects"
		if op_name == "GedSetProperty" then
			local prop_id = params[1]
			local prop_meta = obj:GetPropertyMetadata(prop_id)
			name = string.format("Edit %s", prop_meta.name or prop_id)
		end
		XEditorUndo:BeginOp{ name = name, objects = game_objects, collapse_with_previous = (op_name == "GedSetProperty") }
		editor_undo_queue = XEditorUndo -- it changes when, for example, the map gets changed
	end
	
	local op_params = table.copy(params, "deep") -- keep a copy for the undo queue
	local ok, new_selection, undo_fn, slider_drag_id = sprocall(op_fn, self, obj, unpack_params(params))
	if ok then
		if type(new_selection) == "string" then -- error
			local error_msg = new_selection
			self:Send("rfnApp", "GedOpError", error_msg)
			ResumeObjModified("GedOp")
			if game_objects and editor_undo_queue == XEditorUndo then
				XEditorUndo:EndOp(game_objects)
			end
			return new_selection
		elseif new_selection then
			self:ResetFilter(obj_name)
		end
		
		if undo_fn then
			assert(type(undo_fn) == "function")
			while #self.undo_queue ~= self.undo_position do
				table.remove(self.undo_queue)
			end
			local current = self.undo_queue[self.undo_position]
			if not (slider_drag_id and current and current.slider_drag_id == slider_drag_id) then
				self.undo_position = self.undo_position + 1
				self.undo_queue[self.undo_position] = {
					app_state = app_state,
					op_fn = op_fn,
					obj_name = obj_name,
					op_params = op_params,
					bound_objects_path = table.copy(self.bound_objects_path, "deep"),
					bound_objects_func = table.copy(self.bound_objects_func),
					clipboard = table.copy(GedClipboard),
					slider_drag_id = slider_drag_id,
					undo_fn = undo_fn,
				}
			end
		end
	end
	
	obj = self:ResolveObj(obj_name) -- might change, e.g. new list item in a nested_list that was false
	if not slider_drag_id and ObjModifiedIsScheduled(obj) then
		self:OnParentsModified(obj_name) -- the change might affect how our object is displayed in the parent object(s)
	end
	ResumeObjModified("GedOp")
	
	if game_objects and editor_undo_queue == XEditorUndo then
		XEditorUndo:EndOp(game_objects)
	end
	if ok and new_selection then
		self:SetSelection(obj_name, new_selection)
	end
end

function GedGameSocket:rfnGetLastError()
	return GetLastError()
end

function GedGameSocket:rfnOp(app_state, op_name, obj_name, ...)
	local params = table.pack(...)
	
	-- execute SetProperty immediately; it is sent as the selection is being changed and affects the newly selected object otherwise
	if op_name == "GedSetProperty" then
		self:Op(app_state, op_name, obj_name, params)
		return
	end
	
	CreateRealTimeThread(self.Op, self, app_state, op_name, obj_name, params)
end

function GedGameSocket:rfnUndo()
	if self.undo_position == 0 or self.redo_in_progress then return end
	
	local entry = self.undo_queue[self.undo_position]
	self.undo_position = self.undo_position - 1
	
	SuspendObjModified("GedUndo")
	local ok, err = procall(entry.undo_fn)
	if not ok then
		self:ShowMessage("Undo Failed", tostring(err))
	end
	self:RestoreAppState(entry)
	self:ResetFilter(entry.obj_name)
	
	self:OnParentsModified(entry.obj_name)
	ResumeObjModified("GedUndo")
end

function GedGameSocket:Redo(entry)
	SuspendObjModified("GedRedo")
	
	local clipboard = GedClipboard
	GedClipboard = entry.clipboard
	self:RestoreAppState(entry)
	self:ResetFilter(entry.obj_name)
	
	local obj = self:ResolveObj(entry.obj_name)
	local params = table.copy(entry.op_params, "deep") -- make sure 'entry.op_params' is not modified
	local ok, new_selection, undo_fn = sprocall(entry.op_fn, self, obj, unpack_params(params))
	if ok then
		assert(undo_fn and type(new_selection) ~= "string") -- no errors are expected with redo
		if new_selection then
			self:SetSelection(entry.obj_name, new_selection)
		end
		entry.undo_fn = undo_fn
	end
	self:OnParentsModified(entry.obj_name)
	
	GedClipboard = clipboard
	ResumeObjModified("GedRedo")
end

function GedGameSocket:rfnRedo()
	if self.undo_position == #self.undo_queue then return end
	
	self.undo_position = self.undo_position + 1
	local entry = self.undo_queue[self.undo_position]
	
	CreateRealTimeThread(function()
		if self.redo_in_progress then
			WaitMsg("GedRedoCompleted")
		end
		self.redo_in_progress = true
		local ok, err = sprocall(self.Redo, self, entry)
		self.redo_in_progress = false
		Msg("GedRedoCompleted")
		if not ok then
			self:ShowMessage("Redo Failed", tostring(err))
		end
	end)
end

function GedGameSocket:SetSelection(panel_context, selection, multiple_selection, notify, restoring_state, focus)
	assert(not selection or type(selection) == "number" or type(selection) == "table")
	assert(not string.find(panel_context, "|"))
	self:Send("rfnApp", "SetSelection", panel_context, selection, multiple_selection, notify, restoring_state, focus)
end

function GedGameSocket:SetUiStatus(id, text, delay)
	self:Send("rfnApp", "SetUiStatus", id, text, delay)
end

function GedGameSocket:SetSearchString(search_string, panel)
	self:Send("rfnApp", "SetSearchString", panel or "root", search_string)
end

function GedGameSocket:SelectAll(panel)
	local objects, selection = self:ResolveObj(panel), {}
	if #objects > 0 then
		for i, _ in ipairs(objects) do
			table.insert(selection, i)
		end
		assert(not string.find(panel, "|"))
		self:Send("rfnApp", "SetSelection", panel, { 1 }, selection)
	end
end

function GedGameSocket:SelectSiblingsInFocusedPanel(selection, selected)
	self:Send("rfnApp", "SelectSiblingsInFocusedPanel", selection, selected)
end

function GedGameSocket:rfnRunGlobal(func_name, ...)
	if not string.starts_with(func_name, "Ged") then
		assert(not "func_name should start with 'Ged'")
		return
	end
	local fn = _G[func_name]
	if not fn then
		print("Ged - function not found", func_name)
		return "not found"
	end
	return fn(self, ...)
end

function GedGameSocket:rfnInvokeMethod(obj_name, func_name, ...)
	local obj = self:ResolveObj(obj_name)
	if not obj or IsKindOf(obj, "GedMultiSelectAdapter") then return false end
	if PropObjHasMember(obj, func_name) then
		if CanYield() then -- :Call() expects the result of the method call
			return obj[func_name](obj, self, ...)
		else
			CreateRealTimeThread(obj[func_name], obj, self, ...)
		end
	else
		print("The object has no method: ", func_name)
	end
end

function GedCustomEditorAction(ged, obj_name, func_name)
	local obj = ged:ResolveObj(obj_name)
	if not obj then return false end
	if PropObjHasMember(obj, func_name) then
		CreateRealTimeThread(function() obj[func_name](obj, ged) end)
	elseif rawget(_G, func_name) then
		CreateRealTimeThread(function() _G[func_name](ged, obj) end)
	else
		print("Could not find CustomEditorAction's method by name", func_name)
	end
end

function GedGetToggledActionState(ged, func_name)
	return _G[func_name](ged)
end

function GedGameSocket:ShowMessage(title, text)
	title = GedTranslate(title or "", nil, false)
	text = GedTranslate(text or "", nil, false)
	self:Send("rfnApp", "ShowMessage", title, text)
end

function GedGameSocket:WaitQuestion(title, text, ok_text, cancel_text)
	title = GedTranslate(title or "", nil, false)
	text = GedTranslate(text or "", nil, false)
	ok_text = GedTranslate(ok_text or "", nil, false)
	cancel_text = GedTranslate(cancel_text or "", nil, false)
	return self:Call("rfnApp", "WaitQuestion", title, text, ok_text, cancel_text)
end

function GedGameSocket:DeleteQuestion()
	return self:Call("rfnApp", "DeleteQuestion")
end

function GedGameSocket:WaitUserInput(title, default_text, combo_items)
	title = GedTranslate(title or "", nil, false)
	default_text = GedTranslate(default_text or "", nil, false)
	return self:Call("rfnApp", "WaitUserInput", title, default_text, combo_items)
end

function GedGameSocket:WaitListChoice(items, caption, start_selection, lines)
	if not caption or caption == "" then caption = "Please select:" end
	if not items or type(items) ~= "table" or #items == 0 then items = {""} end
	if not start_selection then start_selection = items[1] end
	return self:Call("rfnApp", "WaitListChoice", items, caption, start_selection, lines)
end


function GedGameSocket:WaitBrowseDialog(folder, filter, create, multiple)
	return self:Call("rfnApp", "WaitBrowseDialog", folder, filter, create, multiple)
end

function GedGameSocket:SetProgressStatus(text, progress, total_progress)
	self:Send("rfnApp", "SetProgressStatus", text, progress, total_progress)
end

function GedGameSocket:rfnItemDoubleClicked(context, selection)
	local root = self:ResolveObj(context)
	local item = type(selection) == "table" and self:ResolveObj(context, unpack_params(selection)) or self:ResolveObj(context, selection)
	if IsKindOf(root, "Preset") then
		root:OnItemDoubleClicked(item)
	else
		if item.OnItemDoubleClicked then
			item:OnItemDoubleClicked()
		end
	end
end

-- We only send the text representation of the items for combo & choice props (assuming uniqueness),
-- as the actual values could be complex objects that can't go through the socket.
local function GedFormatComboItem(item, obj)
	if type(item) == "table" and not IsT(item) then
		return GedTranslate(item.name or item.text or Untranslated(item.id), obj, false)
	else
		return IsT(item) and GedTranslate(item, obj) or tostring(item)
	end
end

local function ComboGetItemIdByName(value, items, obj, allow_arbitrary_values, translate)
	if type(value) ~= "string" then return end
	for _, item in ipairs(items) do
		if GedFormatComboItem(item, obj) == value then
			if type(item) == "table" then
				return item.id or (item.value ~= nil and item.value)
			else
				return item
			end
		end
	end
	if not allow_arbitrary_values then return end
	return translate and T{RandomLocId(), value} or value
end

local function ComboGetItemById(id, items)
	if id == nil then return end
	for _, item in ipairs(items) do
		if type(item) == "table" then
			if item.id == id or item.value == id then
				return item
			end
		elseif tostring(item) == id then
			return item
		end
	end
end

local function ComboGetItemNameById(id, items, obj, allow_arbitrary_values)
	if not items then return end
	for _, item in ipairs(items) do
		if item == id or type(item) == "table" and not IsT(item) and (item.id or (item.value ~= nil and item.value)) == id then
			return GedFormatComboItem(item, obj)
		end
	end
	return IsT(id) and GedTranslate(id, obj) or id
end

local eval = prop_eval

function GedGameSocket:rfnGetPropItems(obj_name, prop_id)
	local obj = self:ResolveObj(obj_name)
	if not obj then return empty_table end

	local meta = obj:GetPropertyMetadata(prop_id)
	local items = meta and eval(meta.items, obj, meta, {})
	if not items then return empty_table end
	
	-- translate all Ts to safely send the items over the network
	local ret = {}
	for i, item in ipairs(items) do
		local entry
		if IsT(item) then
			entry = IsT(item) and GedTranslate(item, obj)
		elseif type(item) == "table" then
			entry  = {}
			for key, value in pairs(item) do
				entry[key] = IsT(value) and GedTranslate(value) or value
			end
		else
			entry = tostring(item)
		end
		ret[#ret + 1] = entry
	end
	return ret
end	

function GedGameSocket:rfnGetPresetItems(obj_name, prop_id, include_tags)
	local obj = self:ResolveObj(obj_name)
	local meta = GedIsValidObject(obj) and obj:GetPropertyMetadata(prop_id)
	if not meta then return empty_table end -- can happen when the selected object in Ged changes and GetPresetItems RPC is sent after that
	
	local preset_class = g_Classes[eval(meta.preset_class, obj, meta) or false]
	if not preset_class then return empty_table end
	
	local default_item =
		meta.editor == "preset_id" and obj:GetDefaultPropertyValue(prop_id, meta) or
		meta.editor == "preset_id_list" and eval(meta.item_default, obj, meta) or nil
	local extra_item = eval(meta.extra_item, obj, meta)
	if type(extra_item) == "table" then
		table.remove_value(extra_item, default_item)
	elseif extra_item == default_item then
		extra_item = nil
	end
	
	local preset_items = {}
	local preset_group = eval(meta.preset_group, obj, meta)
	if preset_group then
		local enumerator = PresetsCombo(preset_class, preset_group, extra_item, meta.preset_filter)
		preset_items = eval(enumerator, obj, meta)
	else
		-- add tags, but only if each preset with that tag conforms to the preset filter
		local preset_filter = meta.preset_filter
		if include_tags and IsKindOf(preset_class, "PresetWithTags") then
			for _, tag_item in ipairs(preset_class:GetTagsCombo()) do
				local tag, ok = tag_item.value, true
				if preset_filter then
					for _, preset in ipairs(GetPresetsWithTag(preset_class, tag)) do
						if not preset_filter(preset, obj, meta) then
							ok = false
							break
						end
					end
				end
				if ok then
					table.insert(preset_items, tag_item)
				end
			end
		end
		
		local enumerator = PresetsCombo(preset_class, nil, extra_item, preset_filter)
		table.iappend(preset_items, eval(enumerator, obj, meta))
	end
	
	if default_item and not table.find(preset_items, default_item) then
		table.insert(preset_items, 1, default_item)
	end
	return preset_items
end

function GedGetClassItems(obj, prop_id, prop_meta)
	local meta = GedIsValidObject(obj) and (prop_meta or obj:GetPropertyMetadata(prop_id))
	if not meta then return empty_table end -- can happen when the selected object in Ged changes and GetPresetItems RPC is sent after that
	local filter = meta.filter
	local default = eval(meta.default, obj, meta)
	local base_class = eval(meta.base_class, obj, meta) or "PropertyObject"
	local inclusive = eval(meta.inclusive, obj, meta) or false
	local leafs = eval(meta.leafs, obj, meta) or false
	local list
	if base_class == "" then
		list = ClassList(filter, obj)
	else
		if leafs then
			list = ClassLeafDescendantsList(base_class, filter, obj)
		else
			list = ClassDescendantsList(base_class, filter, obj)
		end
		if inclusive or (leafs and #list == 0) and (not filter or filter(base_class, g_Classes[base_class], obj)) then
			table.insert(list, 1, base_class)
		end
	end
	if default ~= nil and not table.find(list, default) then
		table.insert(list, 1, default)
	end
	return list
end

function GedGameSocket:rfnGetClassItems(obj_name, prop_id)
	local obj = self:ResolveObj(obj_name)
	return GedGetClassItems(obj, prop_id)
end

function GedGameSocket:MapGetGameObjects(obj_name, prop_id)
	local obj = self:ResolveObj(obj_name)
	if not obj then return empty_table end

	local meta = obj:GetPropertyMetadata(prop_id)
	
	if not meta.base_class then return empty_table end
		
	local base_class = eval(meta.base_class, obj, meta) or "Object"
	local objects = CurrentMap:MapGet("map", base_class) or {}

	return objects
end

function GetObjectPropEditorFormatFuncDefault(gameobj)
	if gameobj and IsValid(gameobj) then
		local x, y = gameobj:GetPos():xy()
		local label = gameobj:GetProperty("EditorLabel") or gameobj.class
		return string.format("%s x:%d y:%d", label, x, y)
	else
		return ""
	end
end

function GetObjectPropEditorFormatFunc(prop_meta)
	local format_func = GetObjectPropEditorFormatFuncDefault
	if prop_meta.format_func then
		format_func = prop_meta.format_func
	end
	return format_func
end

function GedGameSocket:rfnMapGetGameObjects(obj_name, prop_id)
	local obj = self:ResolveObj(obj_name)
	if not obj then return { {value = false, text = ""} } end

	local meta = obj:GetPropertyMetadata(prop_id)
	local objects = self:MapGetGameObjects(obj_name, prop_id)
	local format_func = GetObjectPropEditorFormatFunc(meta)
	local items = { {value = false, text = ""} }
	for key, value in ipairs(objects) do
		table.insert(items, {
			value = value.handle,
			text = format_func(value),
		})
	end
	return items
end

function GedGameSocket:rfnTreePanelNodeCollapsed(obj_name, path, collapsed)
	local obj = self:ResolveObj(obj_name, unpack_params(path))
	if not obj then return end
	GedTreePanelCollapsedNodes[obj] = collapsed or nil
	if self.context.PresetClass then
		Msg("GedTreeNodeCollapsedChanged")
	end
end

function GedGameSocket:GetMatchingBoundObjects(view_to_function)
	local results = {}
	for name, object in ipairs(self.bound_objects) do
		local name = name:match("^([%w_]+)$")
		if not name then
			goto no_match
		end
		for view, func in pairs(view_to_function) do
			local full_name = name .. "|" .. view
			if not self.bound_objects_func[full_name] ~= func then
				goto no_match
			end
		end
		
		table.insert(results, object)
		::no_match::
	end
	
	return results
end

function GedGameSocket:LocateFile(path)
	if (path or "") == "" then
		return
	end
	local err = LocateFile(path)
	if err then
		self:ShowMessage("Error", "Error locating path: " .. err)
	end
end

function GedGameSocket:OpenFile(path)
	if (path or "") == "" then
		return
	end
	if not Platform.desktop then
		self:ShowMessage("Error", "Unsupported on this platform!")
		return
	end
	local os_path, err = ConvertToOSPath(path)
	if (os_path or "") == "" or err then
		self:ShowMessage("Error", "Error locating path: " .. tostring(err))
		return
	end
	CreateRealTimeThread(AsyncExec, 'explorer "' .. os_path .. '"')
end

function GedForceUpdateObject(obj)
	local sockets = GedObjects[obj]
	if not sockets then return end
	for i = 1, #sockets - 1, 2 do
		local name, socket = sockets[i], sockets[i + 1]
		if socket.bound_objects[name] == obj then
			socket.bound_objects_svalue[name] = nil
		end
	end
end

function GedUpdateObjectValue(socket, obj, name)
	local func = socket.bound_objects_func[name]
	if not func then return end
	
	local ok, values = procall(func, obj or socket.bound_objects[name], socket:FindFilter(name))
	if not ok then return end
	local vpstr = ValueToLuaCode(values, nil, pstr("", 1024))
	if vpstr ~= socket.bound_objects_svalue[name] then
		socket.bound_objects_svalue[name] = vpstr
		socket:Send("rfnObjValue", name, vpstr, true)
		
		if name:ends_with("|list") or name:ends_with("|tree") then
			socket:UpdatePanelSelectionFromObjects(name)
		end
	end
end

function GedObjectModified(obj, view)
	local sockets = GedObjects[obj]
	if not sockets then
		-- update the properties of the adapter when one of it objects is modified
		for adapter in pairs(GedMultiSelectAdapters) do
			if adapter.__property_objects[obj] then
				ObjModifiedDelayed(adapter)
			end
		end
		return
	end
	
	Msg("GedObjectModified", obj, view)
	
	sockets = table.copy(sockets) -- rfnBindObj and other calls could be received during socket:Send in GedUpdateObjectValue
	for i = 1, #sockets - 1, 2 do
		local name, socket = sockets[i], sockets[i + 1]
		if socket.bound_objects[name] == obj and (not view or name:ends_with("|" .. view)) then
			GedUpdateObjectValue(socket, obj, name)
		end
		
		-- when a nested_obj / nested_list changes, call its property setter
		-- this allow nested_obj/nested_list properties implemented via Get/Set to work
		local prop_binding = socket.prop_bindings[obj]
		if prop_binding then
			local old_value = prop_binding.parent:GetProperty(prop_binding.prop_id)
			GedSetPropAndNotify(socket, prop_binding.parent, prop_binding.prop_id, obj, old_value)
		end
	end
end

function OnMsg.ObjModified(obj)
	GedObjectModified(obj)
end

function GedObjectDeleted(obj)
	if GedObjects[obj] then
		for id, conn in pairs(GedConnections) do
			if conn:ResolveObj("root") == obj then
				conn:Send("rfnClose")
			end
		end
	end
end

-- delayed rebinding of root in all GedApps
-- can now be used with any bind name, not only root
function GedRebindRoot(old_value, new_value, bind_name, func, dont_restore_app_state)
	if not old_value then return end
	bind_name = bind_name or "root"
	CreateRealTimeThread(function()
		for id, conn in pairs(GedConnections) do
			if conn:ResolveObj(bind_name) == old_value then
				conn:BindObj(bind_name, new_value, func)
				
				if not dont_restore_app_state then
					-- Will rebind all panels; everything that was bound "relatively" from the root might be invalidated as well.
					-- Keeps the selection and last focused panel the same (as stored in last_app_state).
					conn:RestoreAppState()
					conn:ResetUndoQueue()
				end
			end
		end
	end)
end

RecursiveCallMethods.OnEditorSetProperty = true
RecursiveCallMethods.OnEditorNew = "sprocall"
RecursiveCallMethods.OnAfterEditorNew = "sprocall"
RecursiveCallMethods.OnEditorDelete = "sprocall"
RecursiveCallMethods.OnAfterEditorDelete = "sprocall"
RecursiveCallMethods.OnAfterEditorSwap = "sprocall"
RecursiveCallMethods.OnAfterEditorDragAndDrop = "procall"
AutoResolveMethods.OnEditorSelect = true
AutoResolveMethods.OnEditorMultiSelect = true
AutoResolveMethods.OnEditorDirty = true

function GedNotify(obj, method, ...)
	if not IsKindOf(obj, "PropertyObject") then return end
	Msg("GedNotify", obj, method, ...)
	if PropObjHasMember(obj, method) then
		local ok, result = sprocall(obj[method], obj, ...)
		return ok and result
	end
end

function GedNotifyRecursive(obj, method, parent, ...)
	if not IsKindOf(obj, "PropertyObject") then return end
	assert(type(parent) == "table")
	obj:ForEachSubObject(function(obj, parents, key, ...)
		GedNotify(obj, method, parents[#parents] or parent, ...)
	end, ...)
end


----- Remapping of bindings

GedBindingRemapFns = {}

function OnMsg.Autorun()
	Msg("GatherGedBindingRemapFns", GedBindingRemapFns)
end

function GedRemapBinding(obj, ged)
	for _, fn in ipairs(GedBindingRemapFns) do
		obj = fn(obj, ged) or obj
	end
	return obj
end

-- bind a preset group to the "group preset" instead (if PresetGroupPreset is set)
function OnMsg.GatherGedBindingRemapFns(fns)
	table.insert(fns, function(obj, ged)
		local preset_class = table.get(ged, "context", "PresetClass")
		local group_preset = preset_class and g_Classes[preset_class].PresetGroupPreset
		if group_preset then
			for _, group in ipairs(Presets[preset_class]) do
				if obj == group then
					return GetPresetGroupPreset(group) or CreatePreset(group_preset, group[1].group)
				end
			end
		end
	end)
end

-- saving will auto-save dirty group presets
function OnMsg.PresetSaveStart(preset_class)
	local group_preset = g_Classes[preset_class].PresetGroupPreset
	if group_preset then
		local dirty_paths = {}
		for obj in pairs(g_DirtyObjects) do
			local obj_preset_class = obj.PresetClass or obj.class
			if obj_preset_class == group_preset then
				dirty_paths[obj:GetNormalizedSavePath()] = true
				dirty_paths[obj:GetLastSavePath()] = true
			end
		end
		_G[group_preset]:SaveFiles(dirty_paths)
	end
end


----- Data formatting functions

function GedIsValidObject(obj)
	return IsKindOf(obj, "PropertyObject") and (not IsKindOf(obj, "CObject") or IsValid(obj))
end

local function GetCategoryData(data, categories)
	for id, cat in pairs(categories) do
		if type(id) == "string" and not data[id] then
			data[id] = {
				id = id,
				SortKey = cat.SortKey,
				display_name = cat.display_name,
				category_style = cat.category_style or nil, }
		end
	end
	return data
end

function GedGlobalPropertyCategories(root, filter, class)
	local data = GetCategoryData({}, Presets.PropertyCategory[class or root.class])
	data = GetCategoryData(data, Presets.PropertyCategory["Default"])
	Msg("GatherPropertyCategoryData", data)
	return data
end

local prop_eval = prop_eval
function GedPresetPropertyUsageStats(root, filter, preset_class)
	local stats, used_in = {}, {}
	ForEachPreset(preset_class, function(preset)
		for _, prop_meta in ipairs(preset:GetProperties()) do
			local id = prop_meta.id
			local no_edit = prop_eval(prop_meta.no_edit, preset, prop_meta)
			local no_validate = prop_eval(prop_meta.no_validate, preset, prop_meta)
			if not no_edit and not no_validate then
				stats[id] = stats[id] or 0
				if not preset:IsPropertyDefault(id, prop_meta) then
					stats[id] = (stats[id] or 0) + 1
					used_in[id] = preset.id
				end
			end
		end
	end)
	for id, count in pairs(stats) do
		if count == 1 then
			stats[id] = used_in[id]
		elseif count ~= 0 then
			stats[id] = nil
		end
	end
	return stats
end

local function ConvertSlashes(path)
	return string.gsub(path, "\\", "/")
end

local function OSFolderObject(os_path)
	local os_path, err = ConvertToOSPath(os_path)
	-- if an error occurred, then this path doesn't exist in the OS filesystem.
	-- if we return nil, the result will not be added to the list of paths for this control (see GedGetFolders)
	-- thus a button will not be created for it
	if not err then
		return { os_path = ConvertSlashes(os_path) }
	end
end

local function GameFolderObject(game_path)
	local os_path, err = ConvertToOSPath(SlashTerminate(game_path))
	if not err then
		return { game_path = game_path, os_path = ConvertSlashes(os_path) }
	end
end

local function ToFolderObject(path, path_type)
	path = SlashTerminate(path)
	return path_type == "os" and OSFolderObject(path) or GameFolderObject(path)
end

local function GedGetFolders(obj, prop_meta, mod_def)
	local result = {}
	local folder = eval(prop_meta.folder, obj, prop_meta)
	local os_path = eval(prop_meta.os_path, obj, prop_meta)
	if folder then
		local default_type = os_path and "os" or "game"
		if type(folder) == "string" then
			result = { ToFolderObject(folder, default_type) }
		elseif type(folder) == "table" then
			for i,entry in ipairs(folder) do
				if type(entry) == "string" then
					table.insert(result, ToFolderObject(entry, default_type))
				elseif type(entry) == "table" then
					local path_type = entry.os_path and "os" or entry.game_path and "game" or default_type
					table.insert(result, ToFolderObject(entry[1], path_type))
				end
			end
		end
	end
	
	if not os_path then
		-- add built-in paths for image files
		if prop_meta.editor == "ui_image" then
			local preset = GetParentTableOfKindNoCheck(obj, "Preset")
			local common_preset = preset and preset:GetSaveLocationType() == "common"
			local builtin_paths = common_preset and { "CommonAssets/UI/" } or { "UI/", "CommonAssets/UI/" }
			for i, path in ipairs(builtin_paths) do
				if not table.find_value(result, "game_path", path) then
					table.insert(result, {
						game_path = path,
						os_path = ConvertToOSPath(path),
					})
				end
			end
		elseif not next(result) then
			table.insert(result, OSFolderObject("./"))
		end
		
		if mod_def then
			table.insert(result, {
				game_path = mod_def.content_path,
				os_path = ConvertToOSPath(mod_def.content_path),
			})
		end
	end

	return result
end

local function GedPopulateClassUseCounts(class_list, obj)
	local parent = IsKindOf(obj, "Preset") and obj or GetParentTableOfKindNoCheck(obj, "Preset")
	if not parent then return end
	
	local counts = {}
	local iterations = 1
	ForEachPreset(parent.class, function(preset)
		preset:ForEachSubObject(function(obj)
			local class = obj.class
			if obj.class then
				counts[class] = (counts[class] or 0) + 1
			end
			iterations = iterations + 1
			if iterations > 9999 then return "break" end
		end)
		if iterations > 9999 then return "break" end
	end)
	for _, item in ipairs(class_list) do
		item.use_count = counts[item.value] or 0
	end
end

function GedGetSubItemClassList(socket, obj, path, prop_script_domain)
	local obj = socket:ResolveObj(obj, unpack_params(path))
	if not obj then return end
	local items = obj:EditorItemsMenu()
	if prop_script_domain then
		local filtered_items = {}
		for _, item in ipairs(items) do
			-- Filter script blocks by script domain
			if not item.ScriptDomain or item.ScriptDomain == prop_script_domain then
				filtered_items[#filtered_items + 1] = item
			end
		end
		items = filtered_items
	end
	GedPopulateClassUseCounts(items, obj)
	return items
end

function GedGetSiblingClassList(socket, obj, path)
	table.remove(path)
	return GedGetSubItemClassList(socket, obj, path)
end

function GedGetNestedClassItems(socket, obj, prop_id)
	local obj = socket:ResolveObj(obj)
	local prop_meta = obj:GetPropertyMetadata(prop_id)

	local base_class = eval(prop_meta.base_class, obj, prop_meta) or eval(prop_meta.class, obj, prop_meta)
	local def = base_class and g_Classes[base_class]
	if not def or base_class == "PropertyObject" then
		assert(false, "Invalid base_class or class for a nested obj/list property")
		return {}
	end
	
	local list = {}
	local function GedAddClassListItem(list, class)
		local category = class.EditorSubmenu or ""
		local documentation = GedGetDocumentation(class) or ""

		list[#list + 1] = {
			text = GedTranslate(class.EditorName or class.class, class, false),
			value = class.class,
			documentation = documentation ~= "" and documentation or nil,
			category = category ~= "" and category or nil,
		}
	end

	if base_class == "ScriptValue" then
		local type_info = prop_eval(prop_meta.type_info, obj, prop_meta)
		ScriptValueGetClassList(obj, list, type_info)
	elseif prop_meta.base_class then
		local inclusive = eval(prop_meta.inclusive, obj, prop_meta)
		local class_filter = prop_meta.class_filter
		if not eval(prop_meta.no_descendants, obj, prop_meta) then
			local all_descendants = eval(prop_meta.all_descendants, obj, prop_meta)
			local descendants_func = all_descendants and ClassDescendantsList or ClassLeafDescendantsList
			descendants_func(base_class, function(name, class)
				if not class.NoInstances and
					(not class_filter or class_filter(name, class, obj)) and
					not class:IsKindOf("Preset")
				then
					GedAddClassListItem(list, class)
				end
			end)
		end
		if inclusive or #list == 0 and not def.NoInstances and (not class_filter or class_filter(base_class, def, obj)) then
			GedAddClassListItem(list, def)
		end
		table.sortby_field(list, "value")
	else
		GedAddClassListItem(list, def)
	end
	list.category_popup = eval(prop_meta.category_popup, obj, prop_meta) or nil

	GedPopulateClassUseCounts(list, obj)
	return list
end

local ClassHasDescendantsCache = {}
function ClassHasDescendants(class_name)
	local v = ClassHasDescendantsCache[class_name]
	if v ~= nil then return v end
	
	for _, class in pairs(g_Classes) do
		local ancestors = class.__ancestors
		if ancestors and ancestors[class_name] then
			ClassHasDescendantsCache[class_name] = true
			return true
		end
	end
	ClassHasDescendantsCache[class_name] = false
end

local function mod_asset_dst(obj)
	while true do
		obj = ParentTableCache[obj]
		if not obj then return end
		if obj.ModAssetType then return GetModAssetDestFolder(obj.ModAssetType) end
	end
end

local function GedGetProperty(obj, prop_meta)
	if eval(prop_meta.no_edit, obj, prop_meta) or not prop_meta.editor then
		return
	end
	
	local prop_id = prop_meta.id
	local name = eval(prop_meta.name, obj, prop_meta, "")
	if name and not IsT(name) then
		name = tostring(name)
	end
	local help = eval(prop_meta.help, obj, prop_meta, "")
	local editor = eval(prop_meta.editor, obj, prop_meta, "")
	local lines
	
	local scale = eval(prop_meta.scale, obj, prop_meta)
	local scale_name
	if scale and type(scale) == "string" then
		scale_name = scale
	elseif prop_meta.translate == true or editor == "T_list" then
		scale_name = "T"
	end
	scale = type(scale) == "string" and const.Scale[scale] or scale
	scale = scale ~= 1 and scale or nil
	
	local buttons = eval(prop_meta.buttons, obj, prop_meta) or nil
	local buttons_data
	if editor == "number" then
		local preset = IsKindOf(obj, "Preset") and obj or GetParentTableOfKindNoCheck(obj, "Preset")
		if preset and preset.HasParameters then
			buttons_data = { { name = "Param", func = "PickParam" } }
		end
	end
	if buttons then
		buttons_data = buttons_data or {}
		for _, button in ipairs(buttons) do
			button.name = button.name or button[1]
			button.func = button.func or button[2] or button[1]
			assert(not table.find(buttons_data, "name", button.name), "Duplicate property button names!")
			if not button.is_hidden or not button.is_hidden(obj, prop_meta) then
				table.insert(buttons_data, {
					name = button.name,
					func = type(button.func) == "string" and button.func or nil,
					param = button.param,
					icon = button.icon,
					icon_scale = button.icon_scale,
					toggle = button.toggle,
					toggled = button.toggle and button.is_toggled and button.is_toggled(obj, prop_meta),
					rollover = button.rollover,
				})
			end
		end
		
		if editor == "buttons" and not next(buttons_data) then
			return
		end
	end
	
	local editor_class = g_Classes[GedPropEditors[editor]]
	local items = rawget(prop_meta, "items") and eval(prop_meta.items, obj, prop_meta) or nil
	local prop = {
		id = prop_id,
		category = eval(prop_meta.category, obj, prop_meta),
		editor = editor,
		script_domain = eval(prop_meta.script_domain, obj, prop_meta),
		default = GameToGedValue(obj:GetDefaultPropertyValue(prop_id, prop_meta), prop_meta, obj, items),
		sort_order = eval(prop_meta.sort_order, obj, prop_meta) or nil,
		name_on_top = eval(prop_meta.name_on_top, obj, prop_meta) or nil,
		name = name ~= "" and (IsT(name) and GedTranslate(name, obj) or name) or nil,
		help = help ~= "" and (IsT(help) and GedTranslate(help, obj) or help) or nil,
		read_only = eval(prop_meta.read_only, obj, prop_meta) or editor == "image" or editor == "grid" or nil,
		hide_name = eval(prop_meta.hide_name, obj, prop_meta) or nil,
		buttons = buttons_data,
		scale = scale,
		scale_name = scale_name,
		dlc_name = prop_meta.dlc,
		priority = eval(prop_meta.priority, obj, prop_meta),
		min = (editor == "number" or editor == "range" or editor == "point" or editor == "box" or editor == "point_list") and eval(prop_meta.min, obj, prop_meta) or nil,
		max = (editor == "number" or editor == "range" or editor == "point" or editor == "box" or editor == "point_list") and eval(prop_meta.max, obj, prop_meta) or nil,
		step = (editor == "number" or editor == "range" or editor == "point" or editor == "box" or editor == "point_list") and eval(prop_meta.step, obj, prop_meta) or nil,
		float = (editor == "number" or editor == "range") and eval(prop_meta.float, obj, prop_meta) or nil,
		buttons_step = (editor == "number" or editor == "range") and prop_meta.slider and eval(prop_meta.buttons_step, obj, prop_meta) or nil,
		slider = (editor == "number" or editor == "range") and eval(prop_meta.slider, obj, prop_meta) or nil,
		params = (editor == "func" or editor == "expression") and eval(prop_meta.params, obj, prop_meta) or nil,
		translate = editor == "text" and eval(prop_meta.translate, obj, prop_meta) or nil,
		lines = (editor == "text" or editor == "func" or editor == "prop_table") and (eval(prop_meta.lines, obj, prop_meta) or lines) or nil,
		max_lines = (editor == "text" or editor == "func" or editor == "prop_table") and eval(prop_meta.max_lines, obj, prop_meta) or nil,
		max_len = editor == "text" and eval(prop_meta.max_len, obj, prop_meta) or nil,
		trim_spaces = editor == "text" and eval(prop_meta.trim_spaces, obj, prop_meta) or nil,
		realtime_update = editor == "text" and eval(prop_meta.realtime_update, obj, prop_meta) or nil,
		allowed_chars = editor == "text" and eval(prop_meta.allowed_chars, obj, prop_meta) or nil,
		size = editor == "flags" and (eval(prop_meta.size, obj, prop_meta) or 32) or nil,
		ignore_nameless = editor == "flags" and eval(prop_meta.ignore_nameless, obj, prop_meta) or nil,
		items = (editor == "flags" or editor == "set" or editor == "number_list" or editor == "string_list" or editor == "texture_picker" or editor == "text_picker")
			and items or nil, -- N.B: 'items' for combo properties are fetched on demand as an optimization,
		arbitrary_value = (editor == "string_list" and items) and eval(prop_meta.arbitrary_value, obj, prop_meta) or nil,
		exponent = editor == "number" and eval(prop_meta.exponent, obj, prop_meta) or nil,
		lock_ratio = IsKindOf(editor_class, "GedCoordEditor") and prop_meta.lock_ratio or nil,
	}
	
	if ListProperties[editor] then
		prop.max_items = eval(prop_meta.max_items, obj, prop_meta) or nil
		prop.item_default = eval(prop_meta.item_default, obj, prop_meta) or nil
		prop.per_item_buttons = prop_meta.per_item_buttons
		
		if eval(prop_meta.add_prop, obj, prop_meta) then
			prop.add_prop = true
			prop.prop_default = eval(prop_meta.prop_default, obj, prop_meta) or nil
			prop.prop_key = eval(prop_meta.prop_key, obj, prop_meta) or nil
			prop.prop_name = eval(prop_meta.prop_name, obj, prop_meta) or nil
			prop.value_key = eval(prop_meta.value_key, obj, prop_meta) or nil
			prop.prop_min = eval(prop_meta.prop_min, obj, prop_meta) or nil
			prop.prop_max = eval(prop_meta.prop_max, obj, prop_meta) or nil
			local prop_scale = eval(prop_meta.prop_scale, obj, prop_meta) or nil
			local prop_scale_name
			if prop_scale and type(prop_scale) == "string" then
				prop_scale_name = prop_scale
			end
			prop_scale = type(prop_scale) == "string" and const.Scale[prop_scale] or prop_scale
			prop_scale = prop_scale ~= 1 and prop_scale or nil
			prop.prop_scale = prop_scale
			prop.prop_scale_name = prop_scale_name or nil
		end
	end
	
	if items then -- all kinds or properties that use a combo box, including *_list properties
		prop.show_recent_items = eval(prop_meta.show_recent_items, obj, prop_meta) or nil
		prop.mru_storage_id = prop.show_recent_items and (prop_meta.mru_storage_id or string.format("%s.%s", obj.class, prop_meta.id)) -- ideally would use the class where the property was defined
	end
	if editor == "number" or editor == "text" or editor == "prop_table" or editor == "object" or editor == "range" or
	   editor == "point" or editor == "box" or editor == "rect" or editor == "expression" or editor == "func"
	then
		prop.auto_select_all = eval(prop_meta.auto_select_all, obj, prop_meta) or nil
		prop.no_auto_select  = eval(prop_meta.no_auto_select,  obj, prop_meta) or nil
	end
	if editor == "nested_list" or editor == "nested_obj" then
		local base_class = eval(prop_meta.base_class, obj, prop_meta)
		local class      = eval(prop_meta.class, obj, prop_meta)
		base_class = base_class or class
		prop.base_class = base_class -- used for clipboard class when copying items
		if editor == "nested_obj" then
			prop.no_descendants = eval(prop_meta.no_descendants, obj, prop_meta) or not ClassHasDescendants(base_class)
		end
		prop.format         = eval(prop_meta.format, obj, prop_meta) or nil
		prop.auto_expand    = eval(prop_meta.auto_expand, obj, prop_meta) or nil
		prop.suppress_props = eval(prop_meta.suppress_props, obj, prop_meta) or nil
	end
	if editor == "class" or editor == "class_list" then
		prop.base_class = eval(prop_meta.base_class, obj, prop_meta)
		prop.inclusive  = eval(prop_meta.inclusive, obj, prop_meta)
	end
	
	if editor == "property_array" then
		prop.base_class     = "GedDynamicProps"
		prop.auto_expand    = true
	end
	if editor == "texture_picker" or editor == "text_picker" then
		prop.max_rows       = eval(prop_meta.max_rows, obj, prop_meta) or nil
		prop.multiple       = eval(prop_meta.multiple, obj, prop_meta) or nil
		prop.small_font     = eval(prop_meta.small_font, obj, prop_meta) or nil
		prop.filter_by_prop = eval(prop_meta.filter_by_prop, obj, prop_meta) or nil
		if editor == "texture_picker" then
			prop.thumb_size     = eval(prop_meta.thumb_size, obj, prop_meta) or nil
			prop.thumb_width    = eval(prop_meta.thumb_width, obj, prop_meta) or nil
			prop.thumb_height   = eval(prop_meta.thumb_height, obj, prop_meta) or nil
			prop.thumb_zoom     = eval(prop_meta.thumb_zoom, obj, prop_meta) or nil
			prop.alt_prop       = eval(prop_meta.alt_prop, obj, prop_meta) or nil
			prop.base_color_map = eval(prop_meta.base_color_map, obj, prop_meta) or nil
		else -- text_picker
			prop.horizontal     = eval(prop_meta.horizontal, obj, prop_meta) or nil
			prop.virtual_items  = eval(prop_meta.virtual_items, obj, prop_meta) or nil
			prop.bookmark_fn    = eval(prop_meta.bookmark_fn, obj, prop_meta) or nil
		end
	end
	if editor == "set" then
		prop.horizontal  = eval(prop_meta.horizontal,  obj, prop_meta) or nil
		prop.small_font  = eval(prop_meta.small_font,  obj, prop_meta) or nil
		prop.three_state = eval(prop_meta.three_state, obj, prop_meta) or nil
		prop.max_items_in_set = eval(prop_meta.max_items_in_set, obj, prop_meta) or nil
		prop.arbitrary_value = eval(prop_meta.arbitrary_value, obj, prop_meta) or nil
	end
	if editor == "preset_id" or editor == "preset_id_list" then
		prop.preset_class = eval(prop_meta.preset_class, obj, prop_meta)
		prop.preset_group = eval(prop_meta.preset_group, obj, prop_meta)
		prop.editor_preview = eval(prop_meta.editor_preview, obj, prop_meta)
		if prop.editor_preview == true then
			prop.editor_preview = g_Classes[prop.preset_class].EditorPreview
		end
		prop.editor_preview = prop.editor_preview and TDevModeGetEnglishText(prop.editor_preview, not "deep", "no_assert") or nil
	end
	if editor == "browse" or editor == "ui_image" or editor == "font" then
		local mod_def = GetModFromObj(obj)
		prop.image_preview_size = eval(prop_meta.image_preview_size, obj, prop_meta) or nil
		prop.filter = eval(prop_meta.filter, obj, prop_meta) or nil
		prop.no_validate = eval(prop_meta.no_validate, obj, prop_meta) or nil
		prop.os_path = eval(prop_meta.os_path, obj, prop_meta) or nil
		prop.folder = GedGetFolders(obj, prop_meta, mod_def) or nil
		prop.allow_missing = eval(prop_meta.allow_missing, obj, prop_meta) or nil
		prop.force_extension = eval(prop_meta.force_extension, obj, prop_meta) or nil
		prop.mod_dst = eval(prop_meta.mod_dst or mod_asset_dst, obj, prop_meta) or nil
	end
	if editor == "text" then -- nil means 'true' for wordwrap, so we need a separate if statement
		prop.wordwrap = eval(prop_meta.wordwrap, obj, prop_meta)
		prop.text_style = eval(prop_meta.text_style, obj, prop_meta)
		prop.code = eval(prop_meta.code, obj, prop_meta)
		prop.trim_spaces = eval(prop_meta.trim_spaces, obj, prop_meta)
	end
	if editor == "func" then
		prop.trim_spaces = false
	end
	if editor == "image" then
		prop.img_back = eval(prop_meta.img_back, obj, prop_meta) or nil
		prop.img_size = eval(prop_meta.img_size, obj, prop_meta) or nil
		prop.img_width = eval(prop_meta.img_width, obj, prop_meta) or nil
		prop.img_height = eval(prop_meta.img_height, obj, prop_meta) or nil
		prop.img_box = eval(prop_meta.img_box, obj, prop_meta) or nil
		prop.img_draw_alpha_only = eval(prop_meta.img_draw_alpha_only, obj, prop_meta) or nil
		prop.img_polyline_color = eval(prop_meta.img_polyline_color, obj, prop_meta) or nil
		prop.img_polyline = eval(prop_meta.img_polyline, obj, prop_meta) or nil
		local img_polyline_closed = eval(prop_meta.img_polyline_closed, obj, prop_meta) or nil
		if img_polyline_closed and prop.img_polyline and prop.img_polyline_color then
			prop.img_polyline = table.copy(prop.img_polyline, "deep")
			for _, v in ipairs(prop.img_polyline) do
				if type(v) == "table" then
					v[#v+1] = v[1]
				end
			end
		end
		prop.base_color_map = eval(prop_meta.base_color_map, obj, prop_meta) or nil
	end
	if editor == "grid" then
		prop.frame = eval(prop_meta.frame, obj, prop_meta) or nil
		prop.color = eval(prop_meta.color, obj, prop_meta) or nil
		prop.palette = eval(prop_meta.palette, obj, prop_meta) or nil
		prop.min = eval(prop_meta.min, obj, prop_meta) or nil
		prop.max = eval(prop_meta.max, obj, prop_meta) or nil
		prop.invalid_value = eval(prop_meta.invalid_value, obj, prop_meta) or nil
		prop.grid_offset = eval(prop_meta.grid_offset, obj, prop_meta) or nil
		prop.dont_normalize = eval(prop_meta.dont_normalize, obj, prop_meta) or nil
	end
	if editor == "color" then
		prop.alpha = (prop_meta.alpha == nil) or eval(prop_meta.alpha, obj, prop_meta) or false
	end
	if editor == "packedcurve" then
		prop.display_scale_x = eval(prop_meta.display_scale_x, obj, prop_meta) or nil
		prop.max_amplitude = eval(prop_meta.max_amplitude, obj, prop_meta) or nil
		prop.min_amplitude = eval(prop_meta.min_amplitude, obj, prop_meta) or nil
		prop.color_args = eval(prop_meta.color_args, obj, prop_meta) or nil
	end
	if editor == "curve4" then
		prop.scale_x = eval(prop_meta.scale_x, obj, prop_meta) or nil
		prop.max_x = eval(prop_meta.max_x, obj, prop_meta) or nil
		prop.min_x = eval(prop_meta.min_x, obj, prop_meta) or nil
		prop.color_args = eval(prop_meta.color_args, obj, prop_meta) or nil
		prop.no_minmax = eval(prop_meta.no_minmax, obj, prop_meta) or nil
		prop.max = eval(prop_meta.max, obj, prop_meta) or nil
		prop.min = eval(prop_meta.min, obj, prop_meta) or nil
		prop.scale = eval(prop_meta.scale, obj, prop_meta) or nil
		prop.control_points = eval(prop_meta.control_points, obj, prop_meta) or nil
		prop.fixedx = eval(prop_meta.fixedx, obj, prop_meta) or nil
		prop.ordered_y = eval(prop_meta.ordered_y, obj, prop_meta) or nil
		prop.raws = eval(prop_meta.raws, obj, prop_meta) or nil
		prop.columns = eval(prop_meta.columns, obj, prop_meta) or nil
	end
	if editor == "script" then
		prop.name = string.format("%s(%s)", prop.name or prop.id, eval(prop_meta.params, obj, prop_meta) or "")
		if g_EditedScript and g_EditedScript == obj:GetProperty(prop.id) then
			prop.name = "<style GedHighlight>" .. prop.name
		end
		prop.class = eval(prop_meta.class, obj, prop_meta) or "ScriptProgram"
	end
	if editor == "linked_presets" then
		assert(IsKindOfClasses(obj, "Preset", "GedMultiSelectAdapter"))
		prop.preset_classes = eval(prop_meta.preset_classes, obj, prop_meta) or nil
		
		local data_exists
		for _, preset_class in ipairs(prop.preset_classes) do
			data_exists = data_exists or FindLinkedPresetOfClass(obj, preset_class)
		end
		
		-- setup .buttons, .help, .suppress_props in props
		local name = prop.name or prop.id
		prop.buttons = prop.buttons or {}
		table.insert(prop.buttons, not data_exists and
			{ name = "Create " .. name, func = "GedCreateLinkedPresets" } or
			{ name = "Delete " .. name, func = "GedDeleteLinkedPresets" })
		prop.help = "<center><style GedHighlight>" .. (prop.help or name)
		prop.suppress_props = table.copy(eval(prop_meta.suppress_props, obj, prop_meta) or empty_table)
		for _, id in ipairs({ "Id", "SaveIn", "Group", "SortKey", "Parameters", "Comment", "TODO" }) do
			assert(not prop.suppress_props[id]) -- preset class name coincides with one of the strings above?
			prop.suppress_props[id] = true
		end
	end
	if editor == "shortcut" then
		prop.shortcut_type = eval(prop_meta.shortcut_type, obj, prop_meta) or nil
	end
	if editor == "documentation" then
		local documentation = obj:GetProperty("Documentation")
		if not documentation or documentation == Undefined() then return end -- no documentation to show
		prop.help = not IsDocumentationHidden(obj) and documentation
		prop.buttons = prop.buttons or {}
		if prop.help then
			if obj.DocumentationLink then
				table.insert(prop.buttons, { name = "Read More", func = "GedOpenDocumentationLink" })
			end
			table.insert(prop.buttons, { name = "Hide Help", func = "GedHideDocumentation" })
		else
			table.insert(prop.buttons, { name = "Show Help", func = "GedShowDocumentation" })
		end
	end
	if editor == "histogram" then
		prop.color = eval(prop_meta.color, obj, prop_meta) or nil
		prop.img_back = eval(prop_meta.img_back, obj, prop_meta) or nil
		prop.img_width = eval(prop_meta.img_width, obj, prop_meta) or nil
		prop.img_height = eval(prop_meta.img_height, obj, prop_meta) or nil
	end
	return prop
end

function GedGetProperties(obj, filter, suppress_props)
	local ged_props = {}
	if not GedIsValidObject(obj) then return ged_props end
	
	obj:PrepareForEditing()
	suppress_props = suppress_props or empty_table
	for _, prop_meta in ipairs(obj:GetProperties()) do
		if not suppress_props[prop_meta.id] then
			local ok, prop_or_err = procall(GedGetProperty, obj, prop_meta)
			if not ok then
				assert(false, string.format("[Ged] Failed to send property %s, likely a metadata function such as 'items' crashed. Internal err:\n%s", prop_meta.id, tostring(prop_or_err)))
			end
			ged_props[#ged_props + 1] = prop_or_err
		end
	end
	ged_props.tabs =
		obj:HasMember("PropertyTabs") and obj.PropertyTabs or
		obj:HasMember("GetPropertyTabs") and obj:GetPropertyTabs()
	ged_props.read_only = not not obj:IsReadOnly()
	ged_props.is_source_data = obj.is_source_data
	return ged_props
end

function GedGetValues(obj)
	local values = {}
	if not GedIsValidObject(obj) then return values end
	
	obj:PrepareForEditing()
	for _, prop_meta in ipairs(obj:GetProperties()) do
		if not eval(prop_meta.no_edit, obj, prop_meta) then
			local prop_id = prop_meta.id
			local value = obj:GetProperty(prop_id)
			if (TableProperties[prop_meta.editor] or ListProperties[prop_meta.editor]) and type(value) == "table" then
				GedTablePropsCache[obj] = GedTablePropsCache[obj] or {}
				GedTablePropsCache[obj][prop_id] = value
			end
			if not obj:IsDefaultPropertyValue(prop_id, prop_meta, value) then
				if obj.param_bindings and obj.param_bindings[prop_id] then
					values[prop_id] = obj.param_bindings[prop_id]
				else
					values[prop_id] = GameToGedValue(value, prop_meta, obj)
				end
			end
		end
	end
	GedSetUiStatus("ged_multi_select")
	return values
end

function GedGetReadOnly(obj)
	repeat
		if obj and type(obj.IsReadOnly) == "function" then
			if obj:IsReadOnly() then
				return true
			end
		end
		obj = ParentTableCache[obj]
	until obj == nil
	
	return false
end

function GedListObjects(obj, filter, format, allow_objects_only)
	if allow_objects_only and (not GedIsValidObject(obj) or IsKindOf(obj, "GedMultiSelectAdapter")) then
		return {}
	end
	
	if not filter and IsKindOf(obj, "GedFilter") then
		filter = obj
	end
	
	local format = T{format}
	local objects, ids = {}, {}
	local filtered = filter and {}
	if filter then
		filter:PrepareForFiltering()
	end
	local displayed_items = 0
	for i = 1, #obj do
		local item = obj[i]
		ids[i] = tostring(item)
		objects[i] = type(item) == "string" and item or GedTranslate(format, item, not "check")
		if filter and not filter:FilterObject(item) then
			filtered[i] = true
		else
			displayed_items = displayed_items + 1
		end
	end
	if filter then
		objects.filtered = filtered
		filter:DoneFiltering(displayed_items, filtered)
	end
	objects.ids = ids
	return objects
end

function GedGetGraphData(obj)
	if GedIsValidObject(obj) then
		assert(IsKindOf(obj, "GraphContainer"))
		return obj:GetGraphData()
	end
end

function GedSetGraphData(socket, obj, data)
	assert(IsKindOf(obj, "GraphContainer"))
	obj:SetGraphData(data)
end

function GedBindGraphNode(socket, graph_name, node_handle, bind_name)
	local graph = socket:ResolveObj(graph_name)
	local node_idx = table.find(graph, "handle", node_handle)
	if node_idx then
		socket:rfnBindObj(bind_name, { graph_name, node_idx })
	end
end

local function GedDeduceSubitemMenus(node, obj, parent)
	local button_mode = IsKindOf(obj, "Container") and obj:GetContainerAddNewButtonMode()
	if not button_mode then return end
	
	local obj_container = IsKindOf(obj, "Container") and obj.ContainerClass ~= ""
	local parent_container = IsKindOf(parent, "Container") and parent.ContainerClass ~= ""
	if not obj_container and not parent_container then return end
	
	node.child_button_mode = button_mode
	node.child_class = obj_container and obj.ContainerClass or nil
	node.sibling_class = parent_container and parent.ContainerClass or nil
	node.child_name = node.child_class and g_Classes[node.child_class].EditorName
	node.child_name = node.child_name and GedTranslate(node.child_name, g_Classes[node.child_class], false) or nil
	node.sibling_name = node.sibling_class and g_Classes[node.sibling_class].EditorName
	node.sibling_name = node.sibling_name and GedTranslate(node.sibling_name, g_Classes[node.sibling_class], false) or nil
end

local function GedCreateNode(obj, parent, format_fn, enable_rollover)
	local collapsed = GedTreePanelCollapsedNodes[obj]
	if collapsed == nil and IsKindOf(obj, "PropertyObject") and obj:HasMember("GedTreeCollapsedByDefault") then
		collapsed = obj.GedTreeCollapsedByDefault or nil
	end
	local node = {
		id = tostring(obj),
		name = format_fn(obj),
		collapsed = collapsed,
		class = obj.class,
		rollover = enable_rollover and GedGetDocumentation(obj),
	}
	local ExpandedEditorView = IsKindOf(obj, "PropertyObject") and obj:GetProperty("ExpandedEditorView")
	if ExpandedEditorView then
		node.name_expanded = GedTranslate(ExpandedEditorView, obj, not "check")
	end
	GedDeduceSubitemMenus(node, obj, parent)
	return node
end

function GedExpandNode(obj, parent, format_fn, children_fn, filter_fn, enable_rollover)
	if type(obj) ~= "table" then
		return tostring(obj), 1
	end
	
	local node = GedCreateNode(obj, parent, format_fn, enable_rollover)
	local total_displayed_items = 0
	local children_table = children_fn(obj) or empty_table
	for i = 1, #children_table do
		local item = children_table[i]
		if not IsKindOf(item, "CObject") or IsValid(item) then
			local child_node, displayed_items = GedExpandNode(item, obj, format_fn, children_fn, filter_fn, enable_rollover)
			total_displayed_items = total_displayed_items + displayed_items
			node[#node + 1] = child_node
		end
	end
	node.filtered = filter_fn and not filter_fn(obj) and total_displayed_items == 0 or nil
	return node, total_displayed_items + (node.filtered and 0 or 1)
end

function GedObjectTree(obj, filter, format, allow_objects_only, enable_rollover)
	if allow_objects_only and (not GedIsValidObject(obj) or IsKindOf(obj, "GedMultiSelectAdapter")) then
		return {}
	end
	
	if filter then
		filter:PrepareForFiltering()
	end
	
	local format = type(format) == "string" and T{format} or format
	local format_fn   = function(obj) return GedTranslate(format, obj, not "check") end
	local children_fn = function(obj) return obj.GedTreeChildren and obj.GedTreeChildren(obj) or obj end
	local filter_fn   = function(obj) return not filter or filter:FilterObject(obj) end
	local tree, total_displayed_items = GedExpandNode(obj, nil, format_fn, children_fn, filter_fn, enable_rollover)
	
	if filter then
		filter:DoneFiltering(total_displayed_items or 0)
	end
	return tree
end

function GedFormatObject(obj, filter, format)
	if type(obj) == "string" then
		if format == "<EditorView>" or format == "<class>" then -- nested_obj with a ScriptValue that is a string
			local value = table.find_value(CommonScriptValues, "value", obj)
			return value and value.text or obj
		end
		return format == "" and obj or format
	end
	if not string.find(format, "<", 1, true) then
		return format
	end
	return GedIsValidObject(obj) and GedTranslate(T{format}, obj, not "check") or ""
end

function GedFormatObjectWithCount(obj, filter, format)
	local str = GedFormatObject(obj, filter, format)
	if type(obj) == "table" then
		str = string.format("%s (%s)", str, #obj)
	end
	return str
end


----- Handling T values for Ged
--
-- Ged is sent the actual T values, always in the { id, text } format (even in Gold Master).
-- This allows Ged to preserve loc IDs of Ts as they are edited.

local function GedToGameT(value)
	return type(value) == "table" and setmetatable(value, TMeta) or value
end

local function GameToGedT(value)
	if type(value) == "userdata" then
		return { TGetID(value), TDevModeGetEnglishText(value, not "deep", "no_assert") }
	elseif type(value) == "table" then
		-- strip T metatables and arguments (they can't pass through sockets and cause an assert); Ged can only show/edit plain Ts
		return table.raw_copy(TStripArgs(value))
	else
		return value -- could be "" or maybe false
	end
end


----- Handling function values for Ged
--
-- The user can abandon editing a function that doesn't compile and can't be saved. In this case:
--  * the last compilable source is in the FuncSource cache - this is what will be saved
--  * the user's uncompilable version is stored aside and is sent to Ged when the prop value is requested

if FirstLoad then
	UncompilableFuncPropsSources = {} -- object -> prop_id -> source code
end

function GedCompileCode(compile_func, source, prop_meta, obj)
	assert(type(source) == "string" or not source)
	if not source or source:match("^%s*$") then return nil end
	
	local prop_id = prop_meta.id
	local storage = UncompilableFuncPropsSources[obj]
	local param_string = eval(prop_meta.params, obj, prop_meta) or "self"
	param_string = TypedParametersToLuaParameters(param_string)
	local fn, err = compile_func(prop_id, param_string, source)
	if err then
		storage = storage or {}
		storage[prop_id] = source
		UncompilableFuncPropsSources[obj] = storage
		return obj:GetProperty(prop_id) -- return previous valid function
	end
	if storage then
		storage[prop_id] = nil
	end
	return fn
end

local env
function GedToGameValue(value, prop_meta, object)
	local prop_type = eval(prop_meta.editor, object, prop_meta)
	if prop_type == "func" or prop_type == "expression" then
		return GedCompileCode(prop_type == "func" and CompileFunc or CompileExpression, value, prop_meta, object)
	elseif prop_type == "text" and eval(prop_meta.translate, object, prop_meta) then
		return GedToGameT(value)
	elseif prop_type == "T_list" and type(value) == "table" then
		for idx, item in ipairs(value) do
			value[idx] = GedToGameT(item)
		end
		return setmetatable(value, TConcatMeta)
	elseif prop_type == "browse" then
		if value == "" or value == nil then
			return value
		end
		local existence_check_path = value
		local vbar_idx = string.find(existence_check_path, "|")
		if vbar_idx then
			existence_check_path = string.sub(existence_check_path, 1, vbar_idx - 1)
		end
		if io.exists(existence_check_path) then
			return value
		else
			return value, "File does not exist."
		end
	elseif prop_type == "prop_table" then
		env = env or LuaValueEnv{}
		local str = "return " .. (value or "")
		return dostring(str, env) or false
	elseif prop_type == "choice" or prop_type == "combo" or prop_type == "dropdownlist" then
		local items = eval(prop_meta.items, object, prop_meta)
		local translate = eval(prop_meta.translate, object, prop_meta)
		return ComboGetItemIdByName(value, items, object, prop_type == "combo", translate) or ComboGetItemById(value, items) and value
	elseif prop_type == "object" then
		return HandleToObject[value and value.handle] or false
	elseif prop_type == "packedcurve" then
		if not value then return value end
		return PackCurveParams(value[1], value[2], value[3], value[4], value.range_y)
	elseif prop_type == "range" then
		if not value then return value end
		return range(value.from, value.to)
	end
	return value
end

function GameToGedValue(value, prop_meta, object, items)
	if rawequal(value, Undefined()) then return value end
	
	local prop_type = eval(prop_meta.editor, object, prop_meta)
	if prop_type == "script" then
		return IsKindOf(value, "PropertyObject") and
			value:GetHumanReadableScript() or
			(prop_meta.class == "ScriptConditionList" and "empty condition list" or "empty script")
	elseif prop_type == "bool" then
		return value and true
	elseif prop_type == "func" or prop_type == "expression" then
		local storage = UncompilableFuncPropsSources[object]
		if storage and storage[prop_meta.id] then
			return storage[prop_meta.id] -- return last-entered code for uncompilable functions
		end
		
		if type(value) ~= "function" then return false end
		local name, params, body = GetFuncSource(value)
		if type(body) == "table" then
			body = table.concat(body, "\n")
		end
		if prop_type == "expression" and body then
			body = body:match("^%s*(.-)%s*$")
			if body:starts_with("return ") and not body:find("return ", 8, true) then
				body = body:match("^return%s*(.*)")
			end
		end
		return body or ""
	elseif prop_type == "browse" then
		value = value or ""
		value = const.XboxToPlayStationButtons[value] and GetPlatformSpecificImagePath(value) or value
		return value
	elseif prop_type == "prop_table" then
		local indent = eval(prop_meta.indent, object, prop_meta) or " "
		return type(value) == "table" and TableToLuaCode(value, indent) or not value and "" or Undefined()
	elseif prop_type == "choice" or prop_type == "combo" or prop_type == "dropdownlist" then
		items = items or eval(prop_meta.items, object, prop_meta)
		return ComboGetItemNameById(value, items, object, prop_type == "combo")
	elseif prop_type == "text" and eval(prop_meta.translate, object, prop_meta) then
		return GameToGedT(value)
	elseif prop_type == "T_list" and type(value) == "table" then
		local temp = {}
		for _, item in ipairs(value) do
			temp[#temp + 1] = GameToGedT(item)
		end
		return temp
	elseif prop_type == "object" then
		if value and IsValid(value) and rawget(value, "handle") then
			local formatter = GetObjectPropEditorFormatFunc(prop_meta)
			return { handle = value.handle, text = formatter(value) }
		else
			return false
		end
	elseif prop_type == "objects" then
		return false -- not supported in Ged, but don't try to send it over the network
	elseif prop_type == "grid" then
		if IsGrid(value) then
			local w, h = value:size()
			if not (w and h) then return "" end
			
			local size, max_size = Max(w, h), eval(prop_meta.max, object, prop_meta)
			local resample
			if max_size and size > max_size then
				resample = true
				value = GridResample(value, w * max_size / size, h * max_size / size, false)
			end
			local str, err = GridWriteStr(value)
			if not err then
				return resample and { str, w, h } or str
			end
		end
		return ""
	elseif prop_type == "nested_obj" or prop_type == "property_array" then
		if prop_type == "property_array" and value then
			value = GedDynamicProps:Instance(object, value, prop_meta)
		end
		return type(value) == "table" and value:CalculatePersistHash() or value
	elseif prop_type == "nested_list" then
		local addresses = { table_addr = tostring(value) }
		for idx, item in ipairs(value) do
			addresses[idx] = tostring(item)
		end
		return addresses
	elseif prop_type == "packedcurve" then
		local pt1, pt2, pt3, pt4, range_y = UnpackCurveParams(value)
		return { pt1, pt2, pt3, pt4, range_y = range_y }
	elseif prop_type == "curve4" then
		if not value then return value end
		if type(value) == "number" then return false end
		return value
	end
	assert(value == "" or not IsT(value)) -- T values should pass through GedToGameT (maybe a property with translate == false has a T value?)
	return value
end

function GedItemsMenu(base_class, all_descendants, class_filter, ...)
	local gather = all_descendants and ClassDescendantsList or ClassLeafDescendantsList
	local menu = {}
	local classes = gather(base_class, class_filter, ...)
	if #classes == 0 and base_class and base_class ~= "" then
		classes = { base_class }
	end
	for _, class_name in ipairs(classes) do
		local class = g_Classes[class_name]
		local hasEditorName = class:HasMember("EditorName")
		if not hasEditorName or (class.EditorName or "") ~= "" then
			local name = hasEditorName and GedTranslate(class.EditorName, class, false) or class_name
			menu[#menu + 1] = {
				text = name,
				value = class_name,
				icon = rawget(class, "EditorIcon"),
				shortcut = rawget(class, "EditorShortcut"),
				category = class.EditorSubmenu or "New "..GedTranslate(g_Classes[base_class].EditorName or base_class, nil, false),
				documentation = class.Documentation and string.format("<style GedTitleSmall><center>%s</style><left>\n%s", name, class.Documentation),
			}
		end
	end
	table.sortby_field(menu, "text")
	return menu
end

function GedGetClassItemsMenu(socket, base_class, class_filter, ...)
	return GedItemsMenu(base_class, nil, class_filter, ...)
end

function GedDynamicItemsMenu(obj, filter, class, path)
	local parent = (not class or IsKindOf(obj, class)) and obj
	for i, key in ipairs(path) do
		obj = obj and rawget(TreeNodeChildren(obj), key)
		if IsKindOf(obj, class) then
			parent = obj
		end
	end
	
	local checkObj = parent
	repeat
		if checkObj and type(checkObj.IsReadOnly) == "function" then
			if checkObj:IsReadOnly() then
				return true
			end
		end
		checkObj = ParentTableCache[checkObj]
	until checkObj == nil
	
	return IsKindOf(parent, "Container") and parent:EditorItemsMenu()
end

function GedExecMemberFunc(obj, filter, member, ...)
	if obj and obj:HasMember(member) then
		return obj[member](obj, ...)
	end
end

function GedGetWarning(obj, filter)
	if not GedIsValidObject(obj) then return end
	if obj.param_bindings then
		local preset = IsKindOf(obj, "Preset") and obj or GetParentTableOfKind(obj, "Preset")
		for property, param in pairs(obj.param_bindings) do
			if not ResolveValue(preset, param) then
				return "Undefined parameter '"..param.."' for property '"..property.."'"
			end
		end
	end
	
	local diag_msg = GetDiagnosticMessage(obj)
	if diag_msg and type(diag_msg) == "table" and type(diag_msg[1]) == "table" then
		return diag_msg[1]
	end
	return diag_msg
end

function GedGetDocumentation(obj)
	if IsKindOfClasses(obj, "ScriptBlock", "FunctionObject") then
		local documentation = GetDocumentation(obj)
		local docs = { string.format("<style GedTitleSmall><center>%s</style><left>", obj.class) }
		if (documentation or "") ~= "" then
			docs[#docs+1] =  string.format("<style GedMultiLine>%s</style>\n", documentation)
		end
		for _, prop in ipairs(obj:GetProperties()) do
			if not prop_eval(prop.no_edit, obj, prop) then
				local name = prop_eval(prop.name, obj, prop) or prop.id
				if name ~= "Comment" and (obj.HasNegate or name ~= "Negate") then 
					local help = prop_eval(prop.help, obj, prop, "") or ""
					if help ~= "" then
						docs[#docs + 1] = string.format("<style GedPropertyName>%s</style>: <style GedMultiLine>%s</style>", name, help:strip_tags())
					else
						docs[#docs + 1] = string.format("<style GedPropertyName>%s</style>", name)
					end
				end
			end
		end
		return table.concat(docs, "\n")
	end
	return GetDocumentation(obj)
end

function GedGetDocumentationLink(obj)
	return GetDocumentationLink(obj)
end

-- hide/show functions for inline documentation at the place of the editor = "documentation" property (for Presets and Mod Items)
function GedHideDocumentation(root, obj, prop_id, ged, btn_param, idx)
	local hidden = LocalStorage.DocumentationHidden or {}
	hidden[obj.class] = true
	LocalStorage.DocumentationHidden = hidden
	SaveLocalStorageDelayed()
	ObjModified(obj)
end

function GedShowDocumentation(root, obj, prop_id, ged, btn_param, idx)
	local hidden = LocalStorage.DocumentationHidden or {}
	hidden[obj.class] = nil
	LocalStorage.DocumentationHidden = hidden
	SaveLocalStorageDelayed()
	ObjModified(obj)
end

function IsDocumentationHidden(obj)
	return LocalStorage.DocumentationHidden and LocalStorage.DocumentationHidden[obj.class]
end

function GedTestFunctionObject(socket, obj_name)
	local obj = socket:ResolveObj(obj_name)
	local subject = obj:HasMember("RequiredObjClasses") and SelectedObj or nil
	obj:TestInGed(subject, socket)
end

function GedOpenObjectProperties(socket, obj_name)
	OpenGedApp("GedPropertyObject", socket:ResolveObj(obj_name), nil, nil, not "in_game")
end

function GedPickerItemDoubleClicked(socket, obj_name, prop_id, item_id)
	local obj = socket:ResolveObj(obj_name)
	GedNotify(obj, "OnPickerItemDoubleClicked", prop_id, item_id, socket)
end

function OnMsg.LuaFileChanged() GedSetUiStatus("lua_reload", "Reloading Lua...") end -- unable to make remote calls in OnMsg.ReloadLua
function OnMsg.Autorun() GedSetUiStatus("lua_reload") end
function OnMsg.ChangeMap() GedSetUiStatus("change_map", "Changing map...") end
function OnMsg.ChangeMapDone() GedSetUiStatus("change_map") end
function OnMsg.PreSaveMap() GedSetUiStatus("save_map", "Saving map...") end
function OnMsg.SaveMapDone() GedSetUiStatus("save_map") end
function OnMsg.DataReload() GedSetUiStatus("data_reload", "Reloading presets...") end
function OnMsg.DataReloadDone() GedSetUiStatus("data_reload") end
function OnMsg.ValidatingPresets() GedSetUiStatus("validating_presets", "Validating presets...") end
function OnMsg.ValidatingPresetsDone() GedSetUiStatus("validating_presets") end
function OnMsg.DebuggerBreak() GedSetUiStatus("pause", "Debugger Break") end
function OnMsg.DebuggerContinue() GedSetUiStatus("pause") end

function OnMsg.DoneMap(map)
	local map_slot = map.slot
	assert(map_slot)
	for _, socket in pairs(GedConnections) do
		if IsValid(socket.selected_object) and socket.selected_object:GetMapSlot() == map_slot then
			socket.selected_object = nil
		end
	end
end

function GedSetUiStatus(id, text, delay)
	for _, socket in pairs(GedConnections) do
		socket:SetUiStatus(id, text, delay)
	end
end

function OnMsg.ApplicationQuit()
	for _, socket in pairs(GedConnections) do
		socket:Send("rfnGedQuit")
	end
end


----- GedDynamicProps
--
-- A dummy class to generate the properties of the nested_obj that represents the value of a property_array property

DefineClass.GedDynamicProps = {
	__parents = { "PropertyObject" },
	prop_meta = false,
	parent_obj = false,
}

function GedDynamicProps:Instance(parent, value, prop_meta)
	local meta = { prop_meta = prop_meta, parent_obj = parent }
	meta.__index = meta
	setmetatable(meta, self)
	return setmetatable(value, meta)
end

function GedDynamicProps:__toluacode(indent, pstr, ...)
	-- remove default values from the table
	for _, prop_meta in ipairs(self:GetProperties()) do
		if rawget(self, prop_meta.id) == prop_meta.default then
			rawset(self, prop_meta.id, nil)
		end
	end
	return TableToLuaCode(self, indent, pstr)
end

DynamicPropsFromItems = { "Table keys", "Table values", "Table field values", "Preset ids" }

function GedDynamicProps:GetProperties()
	local props = {}
	local meta = self.prop_meta
	if not meta then
		return props
	end
	local parent_obj = self.parent_obj
	local prop_meta = prop_eval(meta.prop_meta, parent_obj, meta)
	local from = prop_eval(meta.from, parent_obj, meta)
	local idx = 1
	local prop_meta_update = meta.prop_meta_update or empty_func
	local preset_class = from == "Preset ids" and prop_eval(meta.preset_class, parent_obj, meta) or from
	if IsKindOf(g_Classes[preset_class], "Preset") then
		ForEachPreset(preset_class, function(preset)
			local prop = table.copy(prop_meta)
			prop.id = preset.id
			prop.index = idx
			prop.preset = preset
			if prop_meta_update then
				prop_meta_update(parent_obj, prop)
			end
			props[idx] = prop
			idx = idx + 1
		end)
		return props
	end
	local items = eval(meta.items, parent_obj, meta)
	for k, v in sorted_pairs(items) do
		local prop = table.copy(prop_meta)
		prop.id =
			from == "Table keys" and k or 
			from == "Table values" and v or 
			from == "Table field values" and type(v) == "table" and v[meta.field]
		if type(prop.id) == "string" or type(prop.id) == "number" then
			prop.index = idx
			prop.value = v
			if prop_meta_update then
				prop_meta_update(parent_obj, prop, items)
			end
			props[idx] = prop
			idx = idx + 1
		end
	end
	return props
end

function GedDynamicProps:Clone(class, ...)
	class = class or self.class
	local obj = g_Classes[class]:new(...)
	setmetatable(obj, getmetatable(self))
	obj:CopyProperties(self)
	return obj
end


----- Support for cached incremental recursive search in property values

if FirstLoad then
	ValueSearchCache = false
	ValueSearchCacheInProgress = false
end

local function populate_texts_cache_simple(obj, value, prop_meta)
	if type(value) == "table" and not IsT(value) then
		for k, v in pairs(value) do
			populate_texts_cache_simple(obj, k, prop_meta)
			populate_texts_cache_simple(obj, v, prop_meta)
		end
		return
	end
	
	local str, _
	if type(value) == "string" and value ~= "" then
		str = value
	elseif type(value) == "number" then
		str = tostring(value) -- TODO: Properly format the number values as Ged would display them?
	elseif type(value) == "function" then
		-- don't search in functions/expressions that are defaults (slow and these matches are of no interest most of the time)
		if value ~= (prop_meta.default or obj:HasMember(prop_meta.id) and obj[prop_meta.id]) then
			_, _, str = GetFuncSource(value)
			str = type(str) == "table" and table.concat(str, "\n") or str
		end
	elseif IsT(value) then
		str = TDevModeGetEnglishText(value, "deep", "no_assert")
	end
	if str and str ~= "" then
		local cache = ValueSearchCache
		table.insert(cache.objs, obj)
		table.insert(cache.texts, string.lower(str))
		table.insert(cache.props, prop_meta.id)
	end
end

local function populate_texts_cache(obj, parent)
	ValueSearchCache.obj_parent[obj] = parent
	
	for _, subobj in ipairs(obj) do
		if type(subobj) == "table" then
			populate_texts_cache(subobj, obj)
		end
	end
	
	if IsKindOf(obj, "PropertyObject") then
		for _, prop_meta in ipairs(obj:GetProperties()) do
			local id, editor = prop_meta.id, prop_meta.editor
			local value = obj:GetProperty(id)
			if editor == "nested_obj" and value then
				populate_texts_cache(value, obj)
			elseif editor == "nested_list" then
				for _, subobj in ipairs(value) do
					populate_texts_cache(subobj, obj)
				end
			else
				populate_texts_cache_simple(obj, value, prop_meta)
			end
		end
	end
end

local function search_in_cache(root, search_text, results)
	local cache = ValueSearchCache
	local old_text = cache.search_text
	local objs, texts, props = cache.objs, cache.texts, cache.props
	cache.search_text = search_text
	
	local match_idxs, i = { n = 0 }, 1
	if not old_text or old_text == search_text or not search_text:starts_with(old_text) then
		for idx, text in ipairs(cache.texts) do
			if string.find(text, search_text, 1, true) then
				match_idxs[i] = idx
				match_idxs.n = i
				i = i + 1
			end
		end
	else -- incremental search
		match_idxs = cache.matches
		local texts = cache.texts
		for i = 1, match_idxs.n do
			local idx = match_idxs[i]
			if idx and not string.find(texts[idx], search_text, 1, true) then
				match_idxs[i] = nil
			end
		end
	end
	cache.matches = match_idxs
	
	local hidden = {}
	for obj in pairs(cache.obj_parent) do
		hidden[tostring(obj)] = true
	end
	
	local objs, parents = cache.objs, cache.obj_parent
	for i = 1, match_idxs.n do
		local idx = match_idxs[i]
		if idx then
			local obj, prop = objs[idx], props[idx]
			local obj_id = tostring(obj)
			local result = results[obj_id] or {}
			if type(result) == "string" then -- there is a match both in an object's property, and its children
				result = { __match = result }
			end
			result[#result + 1] = prop
			
			local parent, obj = parents[obj], obj
			local match_path = { tostring(obj) }
			while parent do
				local parent_id = tostring(parent)
				results[parent_id] = results[parent_id] or tostring(obj)
				hidden[parent_id] = nil
				match_path[#match_path + 1] = parent_id
				obj = parent
				parent = parents[parent]
			end
			
			hidden[obj_id] = nil
			results[obj_id] = result
			results[#results + 1] = { prop = prop, path = table.reverse(match_path) }
		end
	end
	results.hidden = hidden
	return results
end

local function repopulate_cache(obj)
	PauseInfiniteLoopDetection("rfnPopulateSearchValuesCache")
	ValueSearchCache = {
		search_text = false,
		obj_parent = {}, -- obj -> parent
		matches = false, -- indexes in the tables below
		
		-- the following tables have one entry for each property text that was found recursively in 'root'
		objs = {},
		texts = {},
		props = {}, -- prop name where the text was found
	}
	populate_texts_cache(obj)
	ResumeInfiniteLoopDetection("rfnPopulateSearchValuesCache")
end

function GedGameSocket:rfnPopulateSearchValuesCache(obj_context)
	local root = self:ResolveObj(obj_context)
	if root then
		if ValueSearchCacheInProgress then return end
		ValueSearchCacheInProgress = true
		CreateRealTimeThread(function(obj)
			local success, err = sprocall(repopulate_cache, obj)
			if not success then
				assert(false, err)
			end
			ValueSearchCacheInProgress = false
			Msg("ValueSearchCacheUpdated")
		end, root)
	end
end

function GedGameSocket:rfnSearchValues(obj_context, text)
	local root = self:ResolveObj(obj_context)
	if root and text and text ~= "" then
		local results = {}
		PauseInfiniteLoopDetection("rfnSearchValues")
		if ValueSearchCacheInProgress then
			WaitMsg("ValueSearchCacheUpdated")
		elseif text == ValueSearchCache.search_text then
			repopulate_cache(root) -- refresh results button pressed
		end
		search_in_cache(root, text, results)
		ResumeInfiniteLoopDetection("rfnSearchValues")
		return results
	end
end

function GedGameSocket:rfnGetTranslatedText(obj_context, text, prop_editor)
	if not text or text == "" then return "" end
	local obj = self:ResolveObj(obj_context)
	if prop_editor == "T_list" then
		for _, item in ipairs(text) do
			if item ~= "" then
				setmetatable(item, TMeta)
			end
		end
		return TTranslate(table.concat(text, "\n\n"), obj, not "check_errors")
	end
	return TTranslate(setmetatable(text, TMeta), obj, not "check_errors")
end


----- Bookmarks

if FirstLoad then
	g_Bookmarks = {}
end

-- Rebuild bookmarks from local storage
function RebuildBookmarks()
	local bookmark_data = LocalStorage.editor.bookmarks or {}
	for class, preset_paths in pairs(bookmark_data) do
		local presets = g_Bookmarks[class] or {}
		table.iclear(presets) -- reuse the same table in case that Preset Editor is open
		for idx, path in ripairs(preset_paths) do
			local bookmark = PresetOrGroupByUniquePath(class, path)
			if bookmark then
				table.insert(presets, bookmark)
			else
				table.remove(preset_paths, idx)
			end
		end
		if not next(preset_paths) then
			bookmark_data[class] = nil
		end
		g_Bookmarks[class] = next(presets) and presets or nil
		ObjModified(g_Bookmarks[class])
	end
	LocalStorage.editor.bookmarks = bookmark_data
end

OnMsg.DataChanged = RebuildBookmarks

function OnMsg.GedPropertyEdited(ged_id, object, prop_id, old_value)
	if not IsKindOf(object, "Preset") then return end
	if not object.class or not LocalStorage.editor.bookmarks or not LocalStorage.editor.bookmarks[object.class] then return end
	if not table.find(g_Bookmarks[object.class], object) then return end
	
	local old_value_idx
	if prop_id == "Group" then
		old_value_idx = 1
	elseif prop_id == "Id" then
		old_value_idx = 2
	else
		return
	end
	-- Recreate the old path
	local old_path = GetPresetOrGroupUniquePath(object)
	old_path[old_value_idx] = old_value
	
	local change_idx
	for idx, path in ipairs(LocalStorage.editor.bookmarks[object.class]) do
		if path[1] == old_path[1] and path[2] == old_path[2] then
			change_idx = idx
			break
		end
	end
	
	if change_idx then
		-- Replace with the new path
		LocalStorage.editor.bookmarks[object.class][change_idx] = GetPresetOrGroupUniquePath(object)
		
		ObjModified(g_Bookmarks[object.class])
		SaveLocalStorageDelayed()
	end
end

function GedGameSocket:rfnBindBookmarks(name, class)
	if not g_Bookmarks[class] then
		g_Bookmarks[class] = {}
		LocalStorage.editor.bookmarks[class] = {}
	end
	
	self:BindObj(name, g_Bookmarks[class])
	table.insert_unique(self.root_names, name)
end

-- can bookmark a preset or a preset group
function GedToggleBookmark(ged, bind_name, class)
	local bookmark = ged:ResolveObj(bind_name)
	local preset_root = ged:ResolveObj("root")
	if not bookmark or not IsKindOf(bookmark, "Preset") and not table.find(preset_root, bookmark) then
		return
	end
	
	if not GedAddBookmark(bookmark, class, ged) then
		GedRemoveBookmark(bookmark, class,ged)
	end
end

local function GedSortBookmarks(bookmarks)
	table.sort(bookmarks, function(a, b)
		local id1 = IsKindOf(a, "Preset") and a.id or a[1].group
		local id2 = IsKindOf(b, "Preset") and b.id or b[1].group
		return id1 < id2
	end)
end

function GedAddBookmark(obj, class, ged)
	local bookmarks = g_Bookmarks[class]
	if not table.find(bookmarks, obj) then
		if not bookmarks then
			bookmarks = {}
			g_Bookmarks[class] = bookmarks
			LocalStorage.editor.bookmarks[class] = {}
		end
		
		local bookmarks_size = #bookmarks
		bookmarks[bookmarks_size + 1] = obj
		GedSortBookmarks(bookmarks)
		ObjModified(bookmarks)
		
		ged:SetSelection("bookmarks", { table.find(bookmarks, obj) }, nil, "notify")
		
		LocalStorage.editor.bookmarks[class][bookmarks_size + 1] = GetPresetOrGroupUniquePath(obj)
		SaveLocalStorageDelayed()
		return true
	end
	return false
end

function GedRemoveBookmark(obj, class)
	local index = table.find(g_Bookmarks[class], obj)
	if index then
		local removed_path = GetPresetOrGroupUniquePath(g_Bookmarks[class][index])
		
		local stored_bookmarks = LocalStorage.editor.bookmarks[class]
		local idx = table.findfirst(stored_bookmarks, function(idx, path, removed_path)
			return path[1] == removed_path[1] and path[2] == removed_path[2]
		end, removed_path)
		if idx then
			table.remove(stored_bookmarks, idx)
		end
		
		table.remove(g_Bookmarks[class], index)
		ObjModified(g_Bookmarks[class])
		SaveLocalStorageDelayed()
	end
end

function GedBookmarksTree(obj, filter, format)
	local format = type(format) == "string" and T{format} or format
	local format_fn = function(obj)
		return IsKindOf(obj, "Preset") and GedTranslate(format, obj, not "check") or obj and obj[1] and obj[1].group or "[Invalid bookmark]"
	end
	local children_fn = function(obj)
		return not IsKindOf(obj, "Preset") and obj
	end
	return next(obj) and GedExpandNode(obj, nil, format_fn, children_fn) or "empty tree"
end

function GedPresetWarningsErrors(obj)
	-- find the preset class by the object that's selected (it could be a preset, a preset group, or GedMultiSelectAdapter)
	local preset_class
	if IsKindOf(obj, "Preset") then
		preset_class = obj.class
	elseif IsKindOf(obj, "GedMultiSelectAdapter") and next(obj.__objects) then
		preset_class = obj.__objects[1].class
	else -- preset group
		preset_class = obj[1] and obj[1].class
	end
	
	local warnings, errors = 0, 0
	if preset_class then
		ForEachPresetExtended(preset_class, function(preset)
			local msg = DiagnosticMessageCache[preset]
			if msg then
				if msg[#msg] == "warning" then
					warnings = warnings + 1
				else
					errors = errors + 1
				end
			end
		end)
	end
	return warnings + errors, warnings, errors
end

function GedModWarningsErrors(obj)
	local parent = IsKindOf(obj, "GedMultiSelectAdapter") and obj.__objects[1] or obj
	if not IsKindOf(parent, "ModItem") and not IsKindOf(parent, "ModDef") then parent = GetParentTableOfKind(parent, "ModItem") end
	if IsKindOf(parent, "ModItem") then
		parent = parent.mod
		if not parent then -- may happen for deleted presets
			return
		end
	end
	
	local warnings, errors = 0, 0
	local msg = DiagnosticMessageCache[parent]
	if msg then
		if msg[#msg] == "warning" then
			warnings = warnings + 1
		else
			errors = errors + 1
		end
	end
	
	assert(IsKindOf(parent, "ModDef"))
	parent:ForEachModItem(function(item)
		local msg = DiagnosticMessageCache[item]
		if msg then
			if msg[#msg] == "warning" then
				warnings = warnings + 1
			else
				errors = errors + 1
			end
		end
	end)
	return warnings + errors, warnings, errors
end

function GedGenericStatusText(obj, filter, format, warningErrorsFunction)
	if obj and not obj.class and obj[1].class and IsKindOf(obj[1], "Preset") then
		obj = obj[1] -- get the first preset from a group that's currently selected
	end
	
	local status = obj and obj.class and obj:GetProperty("PresetStatusText")
	status = status and status ~= "" and string.format("<style GedHighlight>%s</style>", status) or ""
	if not obj then return status end
	
	local total, warnings, errors = warningErrorsFunction(obj)
	if (total or 0) == 0 then return status end
	
	local texts = {}
	texts[#texts + 1] = errors   > 0 and string.format("<color 255   0 0>%d error%s</color>"  , errors  , errors   == 1 and "" or "s") or nil
	texts[#texts + 1] = warnings > 0 and string.format("<color 255 140 0>%d warning%s</color>", warnings, warnings == 1 and "" or "s") or nil
	return table.concat(texts, ", ") .. "\n" .. status
end

function GedPresetStatusText(obj, filter, format)
	if IsKindOf(obj, "GedMultiSelectAdapter") then
		obj = obj.__objects[1]
	end
	return GedGenericStatusText(obj, filter, format, GedPresetWarningsErrors)
end

function GedModStatusText(obj, filter, format)
	return GedGenericStatusText(obj, filter, format, GedModWarningsErrors)
end

-- Upon selecting a bookmark, select it in the root panel
function OnMsg.GedBindObj(obj, name, ged)
	if name == "SelectedBookmark" then
		local path = IsKindOf(obj, "Preset") and
			PresetGetPath(obj) or                       -- a bookmarked preset
			{ table.find(ged:ResolveObj("root"), obj) } -- a bookmarked preset group
		if next(path) then
			ged:SetSelection("root", path, nil, "notify")
		end
	end
	if name == "SelectedPreset" then
		local bookmark_idx = table.find(g_Bookmarks[obj.PresetClass or obj.class], obj)
		if bookmark_idx then
			ged:SetSelection("bookmarks", { bookmark_idx }, nil, not "notify")
		end
	end
end


----- Ask everywhere function (pops a message in-game and in all Ged windows)

local function wait_any(functions)
	local thread = CurrentThread()
	local result = false
	
	for key, value in ipairs(functions) do
		CreateRealTimeThread(function()
			local worker_result = table.pack(value())
			if not result then
				result = worker_result
				Wakeup(thread)
			end
		end)
	end
	
	return WaitWakeup() and table.unpack(result)
end

function GedAskEverywhere(title, question)
	local game_question = StdMessageDialog:new({}, terminal.desktop, {
		question = true, title = title, text = question,
		ok_text = "Yes", cancel_text = "No",
	})
	game_question:Open()
	
	local questions = { function() return game_question:Wait() end }
	for id, ged in pairs(GedConnections) do
		if not ged.in_game then
			table.insert(questions, function() return ged:WaitQuestion(title, question, "Yes", "No") end)
		end
	end
	local result = wait_any(questions)
	
	-- close all dialogs
	if game_question.window_state ~= "destroying" then
		game_question:Close(false)
	end
	for id, ged in pairs(GedConnections) do
		if not ged.in_game then
			ged:DeleteQuestion()
		end
	end
	
	return result
end


----- Browse history

local function GedFindItemInHistory(ged_editor,selected_preset_obj)
	if not ged_editor.history_current_obj or not next(ged_editor.history_current_obj) then
		return false
	end	
	local selected_preset = IsKindOf(selected_preset_obj, "Preset") and selected_preset_obj or GetParentTableOfKindNoCheck(selected_preset_obj,"Preset")	
	if not selected_preset then
		return false
	end
	for idx, obj in ipairs(ged_editor.history_list) do
		local preset = IsKindOf(obj, "Preset") and obj or GetParentTableOfKindNoCheck(obj,"Preset")
		if preset and preset:GetId() == selected_preset:GetId() and preset:GetGroup() == selected_preset:GetGroup() then
			return idx, preset
		end
	end
end

local function GedAddToHistoryList(ged_editor)
	ged_editor.history_list = ged_editor.history_list or {}
	local gpreset = ged_editor.history_current_obj
--	print("add", gpreset:GetId())
	table.insert(ged_editor.history_list,gpreset)
end

function OnMsg.GedOnEditorSelect(obj, selected, ged_editor, panel_context)
	if not selected or not ged_editor.context.PresetClass then return end
	if panel_context == "SceneDescNodes" then return end
	if panel_context == "SceneDescGlobals" then return end
	
	local selected_preset
	if panel_context == "root" then --  preset
		if not IsKindOf(obj, "Preset") then
			return 
		end	
		selected_preset = obj
	elseif panel_context == "SelectedPreset" then -- preset
		selected_preset = GetParentTableOfKind(obj,"Preset")
	end
	selected_preset = selected_preset or ged_editor:ResolveObj("SelectedPreset")
	
	if not selected_preset then 
		return
	end
	
	local gpreset = ged_editor.history_current_obj
	local current = gpreset and (IsKindOf(gpreset, "Preset") and gpreset or GetParentTableOfKind(gpreset,"Preset"))
	local update_buttons
	if selected_preset ~= current then
--		print("selected", selected_preset:GetId(), "current", current and current:GetId())
		if gpreset then
			ged_editor.history_list = ged_editor.history_list or {}
			local idx,p = GedFindItemInHistory(ged_editor,ged_editor.history_current_obj)
			if idx then
				for i=#ged_editor.history_list, idx+1, -1 do
--					print("remove", i,ged_editor.history_list[i]:GetId())
					table.remove(ged_editor.history_list, i)
				end
				ged_editor.history_list[idx] = gpreset
			else
--				print("add", gpreset:GetId())
				table.insert(ged_editor.history_list,gpreset)
			end
			update_buttons = true
		end
	end
	ged_editor.history_current_obj = obj
	if update_buttons then
		ged_editor:Send("rfnApp", "SetHistoryButtonsState", GedHasPresetHistory(ged_editor, -1), GedHasPresetHistory(ged_editor, 1))
	end
end

local function GedFindItemPath(obj)
	local item = obj
	local path = {}
	local parent = GetParentTable(item)
	while parent and not IsKindOf(parent, "Preset") do
		local idx = table.find(parent, item)
		table.insert(path,idx)
		item = parent
		parent = GetParentTable(item)
	end
	if IsKindOf(parent, "Preset") then
		local idx = table.find(parent, item)
		table.insert(path,idx)
	end
	table.reverse(path)
	return path
end

local function GedHistorySetPreset(ged_editor, dir)
	if not ged_editor.history_current_obj or not next(ged_editor.history_current_obj) then
		return
	end	
	local idx, preset = GedFindItemInHistory(ged_editor, ged_editor.history_current_obj)
	if not next(ged_editor.history_list) then 
		return
	elseif not idx then
		GedAddToHistoryList(ged_editor)
		idx = (dir<0 and (#ged_editor.history_list) or 0)
	end
	idx = idx+dir
	local new = ged_editor.history_list[idx]
	if new then
		-- send select obj
		ged_editor.history_current_obj = new
		local is_preset = IsKindOf(new, "Preset")
		local new_preset = is_preset and new or GetParentTableOfKind(new,"Preset")
		ged_editor:SetSelection("root", PresetGetPath(new_preset))
		ged_editor:Send("rfnApp", "SetHistoryButtonsState", GedHasPresetHistory(ged_editor, -1), GedHasPresetHistory(ged_editor, 1))
		if not is_preset then
			CreateRealTimeThread(function()
				local path = GedFindItemPath(new)
				if next(path) then
					Sleep(200)
					ged_editor:SetSelection("SelectedPreset", path)
				end
			end)
		end
	end
end

function GedHasPresetHistory(ged_editor, dir)
	if not ged_editor.history_current_obj or not next(ged_editor.history_current_obj) or not next(ged_editor.history_list) then
		return false
	end	
	local idx, preset = GedFindItemInHistory(ged_editor, ged_editor.history_current_obj)
	if not idx then 
		return dir<0
	end
	return (dir>0 and (idx+dir)<=#ged_editor.history_list) or (dir<0 and (idx+dir)>=1) 
end

function GedHistorySetNext(ged_editor)
	return GedHistorySetPreset(ged_editor, 1)
end

function GedHistorySetPrev(ged_editor)
	return GedHistorySetPreset(ged_editor, -1)
end

