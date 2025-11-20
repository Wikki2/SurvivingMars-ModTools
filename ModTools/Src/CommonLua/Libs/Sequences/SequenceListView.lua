-- ATTN: available in non-editor builds as well
function OnMsg.ClassesGenerate(classdefs)
	for name, class in pairs(classdefs) do
		if class.properties then
			for i = 1, #class.properties do
				local property = class.properties[i]
				if property.defs_object_of_type then
					property.editor = property.editor or "text"
				end
				if property.refs_object_of_type then
					if type(property.refs_object_of_type) == "string" then
						property.refs_object_of_type = { property.refs_object_of_type }
					end
					property.editor = property.editor or "dropdownlist"
					if Platform.editor then
						property.items = GenerateSequenceListObjectsCombo(property.refs_object_of_type, property.ref_optional, property.items)
					end
					property.no_prop_translate = true
				end
				if property.defs_object_of_type and property.refs_object_of_type then
					property.editor = "combo"
				end
			end
		end
	end
end


if not Platform.editor then
	return
end

--------------------------------------------------------------------------------------------

local copiedAction = false

SequenceList.PropEditorViews = {
	{
		name = "Sequence Actions",
		height = 700,
		caption = "Sequence List - {name}",
		{
			title = "Sequences",
			type = "list",
			items = function(self, index) return self:GetDescription(index) end,
			width = 230,
		},
		{
			title = "Actions",
			type = "list",
			width = 450,
			items = function(self, index, main_obj) return main_obj:GetSequenceActionText(self, self[index]) end,
			obj = 1,
		},
		{
			title = "Action Properties",
			type = "props",
			width = 350,
			obj = 2,
		},
	},
	{
		name = "Sequence Properties",
		height = 700,
		caption = "Sequence Properties - {name}",
		{
			title = "Sequences",
			type = "list",
			items = function(self, index) return self:GetDescription(index) end,
			width = 230,
			multi_selection = true,
		},
		{
			title = "Properties",
			type = "props",
			width = 350,
			obj = 1,
		},
		{
			title = "Common Properties",
			type = "props_multi",
			width = 350,
			obj = 1,
		},
	},
	{
		name = "Sequence Debugger",
		height = 700,
		caption = "Sequence Debugger - {name}",
		{
			title = "Sequences",
			type = "list",
			width = 280,
			items = function(self, index) return self:GetDescription(index, "debugger") end,
		},
		{
			title = "Actions",
			type = "list",
			width = 450,
			items = function(self, index, main_obj) return main_obj:GetSequenceActionText(self, self[index]) end,
			obj = 1,
		},
		{
			title = "Registers",
			type = "props",
			width = 300,
			obj_member = "RegistersWrapper",
		},
		{
			title = "Log",
			type = "list",
			width = 300,
			obj_member = "history_log",
			items = function(log, index, main_obj)
				local time, seq, ip, action, count = unpack_params(log[index])
				if not time then
					return "..."
				end
				local prev = log[index + 1]
				time = prev and prev[1] and (time - prev[1]) or 0
				return string.format("%d.<color 64 64 192>%s</color>[%s]<color 128 64 64>%s</color>\n   %s",
					count,
					seq.name,
					tostring(ip),
					time > 0 and tostring(time) or "",
					string.gsub(action:ShortDescription(), "\n", "\n   "))
			end,
		},
	},
}

SequenceList.PropEditorActions = {
	{ "Save"                     , "Save"       , "Ctrl-S"      , "save"    },
	{ "New Sequence"             , "AddNew"     , "Ctrl-N"      , false     , {"SequenceList"}},
	{ "Delete Sequence"          , "DeleteSeq"  , false         , false     , {"SequenceList"}}, -- deletes sequence
	{ "Move Up"                  , "MoveUp"     , "Ctrl-Up"     , "up"      , {"Sequence" , "SequenceList"}},
	{ "Move Down"                , "MoveDown"   , "Ctrl-Down"   , "down!"   , {"Sequence" , "SequenceList"}},
	{ "Delete Action"            , "Delete"     , "Shift-Delete", "delete!" , {"Sequence"}},    -- deletes sequence action
	{ "Edit Sequence Properties" , "SwitchView" , false         , false     , {"Sequence" , "SequenceList"}, view = 1, switch_to_view = 2},
	{ "Edit Sequence Actions"    , "SwitchView" , false         , false     , {"Sequence" , "SequenceList"}, view = 2, switch_to_view = 1},
	{ "Dump Translation Texts"   , "Dump"       , false         , false     , {"SequenceList"}, },
	{ "Find Text"                , "FindText"   , "Ctrl-F"      , "view"     , {"SequenceList"}, },
	{ "Clear Find"               , "FindClear"  , false         , "moviedelete!"    , {"SequenceList"}, },
	{ "Clear History Log"        , "LogClear"  , false          , "write!"    , {"SequenceList"}, view = 3, },
}

function AddTemplateSequencesToActions()
	local templates = Scenarios.Templates or {}
	local meta = getmetatable(Scenario.PropEditorActions)
	setmetatable(Scenario.PropEditorActions, {})
	for i = 1, #templates do
		table.insert(Scenario.PropEditorActions, {templates[i].name, "AddTemplate", false, false, classes = {"SequenceList"}, MenuSection = 3})
	end
	setmetatable(Scenario.PropEditorActions, meta)
end

OnMsg.DataLoaded = AddTemplateSequencesToActions

SequenceList.seq_update_thread = false
SequenceList.seq_list_update_thread = false
SequenceList.register_object = false
SequenceList.initial_selection = 1

if FirstLoad then
	SequenceListIDEs = setmetatable({}, {__mode = "k"})
end

--=== Visuals ===--

local status_map = {
	waiting = "",
	started = "started",
	stopped = "stopped",
	done    = "finished",
	["manually started"] = "manually started",
	["manually stopped"] = "manually stopped",
	["single started"] = "single started",
}
local markup_map = {
	started = SequenceMarkup_CurrentLine,
	stopped = SequenceMarkup_ExecutedLine,
	done    = SequenceMarkup_ExecutedLine,
	["manually started"] = SequenceMarkup_CurrentLine,
	["manually stopped"] = SequenceMarkup_ExecutedLine,
	["single started"] = SequenceMarkup_CurrentLine,
}

function SequenceList:GetDescription(index, debugger)
	local seq_player = GetSequenceListPlayerForDebug(self)
	local seq_list -- ATTN: not necesserilly == self!
	if seq_player then
		assert(seq_player.seq_list.id == self.name)
		seq_list = seq_player.seq_list
	else
		seq_list = self
	end
	local seq			 = seq_list[index]
	local seq_state  = seq_player and seq_player.seq_states[seq.name]
	local status     = seq_state and seq_state.status
	local name       = seq.name
	local text       = ""

	if debugger and seq_player then
		if status and status ~= "waiting" then
			text = name .. ' [' .. status_map[status] .. ']'
		else
			text = name
		end
	else
		if seq.loop then
			text = text .. "[loop]"
		end
		if text ~= "" then
			text = " " .. text
		end
		text = string.format("%s %s", name, text)
	end

	if self:MatchSeq(seq) then
		text = "<color blue>[<b>MATCH</b>]</color>" .. text
	end
	
	if seq_state and seq_state.errors and next(seq_state.errors) then
		text = "<color red>" .. text
	end
	if seq_player and status and markup_map[status] then
		text = markup_map[status](text)
	end
	text = text .. seq:GetDisplaySuffix()
	return text
end

function SequenceList:GetSequenceActionText(seq, action)
	local player = GetSequenceListPlayerForDebug(self)
	local seq_state   = player and player.seq_states[seq.name]
	local idx         = table.find(seq, action)
	local line, color = seq:ActionTextAndColor(idx)
	
	local pattern = string.lower(self.search_pattern)
	if pattern ~= "" then
		local line_test = string.lower(line)
		local i, j = string.find(line_test, pattern, 1, true)
		if i and j then
			line = string.sub(line, 1, i-1) .. "<color blue><b>" .. string.sub(line, i, j) .. "</b></color>" .. string.sub(line, j+1)
		end
	end

	line = "<font mono>"..line.."</font>"
	if seq_state then
		if seq_state.errors and seq_state.errors[action] then
			local errtext = string.format("WARNING - %s", seq_state.errors[action])
			if seq_state.ip == idx then
				return SequenceMarkup_CurrentLine(line).."\n"..SequenceMarkup_ErrorLine(errtext)
			else
				return SequenceMarkup_ErrorLine(line).."\n"..SequenceMarkup_ErrorLine(errtext)
			end
		elseif seq_state.ip == idx then
			return SequenceMarkup_CurrentLine(line)
		elseif seq_state.executed and seq_state.executed[action] and not seq[idx]:IsKindOf("SA_Section") then
			return SequenceMarkup_ExecutedLine(line)
		end
	end
	return SequenceMarkup_Line(line, color)
end

--=== PropEditorOpen ===--

function SequenceList:OnPropEditorOpen()
	if not rawget(self, 1) then
		local seq = _G[self.EditClass]:new()
		rawset(self, 1, seq)
		Msg("NewSequence", self, seq)
	end

	self:CreateSequenceUpdateThread(self[1])

	local player = GetSequenceListPlayerForDebug(self)
	if player then
		self.seq_list_update_thread = CreateMapRealTimeThread(function()
			while PropEditor_GetWindow(self) do
				if WaitMsg(player, 12347) then
					PropEditorObjChanged(self)
				end
			end
		end)

		SequenceListIDEs[player] = self
	end	
end

function SequenceList:GetInitialSelection(object, identifier, view)
	if object == self then
		return self.initial_selection
	end
end

--=== Actions ===--

function SequenceList:NewAction(obj, column, sel, a1, a2, a3, a4, data)
	assert(data.class)
	if #self == 0 then
		self:AddNew(obj)
		sel[1] = 1
	end
	if not sel[1] then return end
	local sequence = self[sel[1]]

	local action = g_Classes[data.class]:new()
	local idx = (sel[2] or 0) + 1
	if idx > #sequence + 1 then idx = #sequence + 1 end
	table.insert(sequence, idx, action)
	local error = action:OnCreate(sequence, idx, self)
	if error then
		table.remove(sequence, idx)
		PropEditorShowMessage(self, error)
		return
	end

	PropEditorObjChanged(sequence)
	Msg("NewSequenceAction", self, sequence, action)

	local new_sel = table.copy(sel)
	new_sel[2] = idx
	return new_sel
end

function SequenceList:OnDoubleClickedItem(obj, selected_index, sel, view_index, column_index, multi_sel, data, action_meta, windowID)
	if column_index == 1 then
		local new_view_index = 1
		if view_index == 1 then
			new_view_index = 2
		end
		PropEditor_SwitchView(windowID, new_view_index)
	end
	return "Ignore"
end

function SequenceList:AddNewSequence(seq, view_index, windowID)
	table.insert(self, seq)
	self:Refresh()
	PropEditor_SetNewSelection(windowID, {#self, false})
	if view_index ~= 2 then
		PropEditor_SwitchView(windowID, 2)
	else
		PropEditorObjChanged(self)
	end
	Msg("NewSequence", self, seq)
end

function SequenceList:AddNew(obj, column, selection, view_index, column_index, multi_selection, content, action_meta, windowID)
	self:AddNewSequence(_G[self.EditClass]:new(), view_index, windowID)
end

function SequenceList:DuplicateTemplate(context_obj, selection_index)
	if not selection_index then
		return
	end

	local insert_index = #self	
	local o = context_obj[selection_index]
	if self:CanPaste(o) then
		local new = StripLocalizationIDs(o:Clone())
		for i = 1, #o do
			table.insert(new, StripLocalizationIDs(o[i]:Clone()))
		end
		table.insert(self, insert_index + 1, new)
		self:OnNewObject(self, new, insert_index + 1)
		self:Refresh()
		local selection_index = table.find(self, new)
		PropEditorObjChanged(self)
		return
			selection_index,
			function()
				return self:ActionDelete(self, selection_index)
			end
	end
	print "Duplicate failed!"
end

function SequenceList:AddTemplate(obj, column, selection, view_index, column_index, multi_selection, content, action_meta, windowID)
	local name = action_meta[1]
	local templates = Scenarios.Templates
	local template_idx = table.find(templates, "name", name)
	local idx, undo_f, redo_f = self:DuplicateTemplate(templates, template_idx)
	if idx then
		self[idx].name = "No Name"
		Msg("NewSequence", self, self[idx])
		return idx, undo_f, redo_f
	end
end

function SequenceList:OnObjectModified(obj, prop_id, old_value)
	if obj:IsKindOf("SequenceAction") then
		local seq, idx -- find action's sequence and index here
		for i = 1, #self do
			idx = table.find(self[i], obj)
			if idx then
				seq = self[i]
				break
			end
		end

		if prop_id == "Form" then
			obj:RebuildForm(seq, idx)
		end

		-- reset sequence action warnings upon editing
		local seq_player = GetSequenceListPlayerForDebug(self)
		local seq_state = seq_player and seq_player.seq_states[seq.name]
		if seq_state then
			if seq_state.errors then
				seq_state.errors[obj] = nil
			end
			obj:WarningsCheck(seq_player, seq, seq_state.registers)
		end
		
		obj:PropertyChanged(prop_id, old_value)
	end

	if prop_id == "excludes" then
		local old_seq = table.find(self, "name", old_value)
		if old_seq then
			self[old_seq].excludes = ""
		end
		local new_seq = table.find(self, "name", obj.excludes)
		if new_seq then
			self[new_seq].excludes = obj.name
		end
	end

	if prop_id == "name" and obj:IsKindOf("SequenceTimeline") then
		UpdateTimelineTemplates()
	end

	local property = obj:GetPropertyMetadata(prop_id)
	if property and property.defs_object_of_type and not property.refs_object_of_type and old_value ~= "" then
		self:ReflectObjectIDChange(obj, property.defs_object_of_type, old_value, obj:GetProperty(prop_id))
	end

	PropEditorObjChanged(self)
end

-- PropEditor uses ActionNew to undo cut/delete; override it to notify about a new sequence
function SequenceList:ActionNew(class, properties, content, obj, index)
	local idx, undo_f, redo_f = PropEditor.ActionNew(self, class, properties, content, obj, index)
	Msg("NewSequence", self, self[idx])
	return idx, undo_f, redo_f
end

function SequenceList:Delete(obj, column, sel, view_index, column_index) -- deletes sequence Action
	local idx = sel[2]
	if not idx then
		return
	end
	local sequence = self[sel[1]]
	local action   = sequence[idx]
	local sel_idx  = idx
	-- deleting a block deletes the parent action (for easier undo support)
	if action:IsKindOf("SA_Block") then
		idx, action = sequence:FindById(action.parent)
	end
	table.remove(sequence, idx)
	action:OnDelete(sequence, idx)
	PropEditorObjChanged(sequence)
	Msg("DeleteSequenceAction", self, sequence, action)
	return sel_idx, function()
		table.insert(sequence, idx, action)
		action:UndoDelete(sequence)
		PropEditorObjChanged(sequence)
	end
end

function SequenceList:Copy(obj, sel_col, sel, view_index, column_index)
	if column_index == 1 and sel[1] then
		return PropEditor.Copy(self, self, sel_col, sel, view_index, column_index)
	elseif column_index == 2 and sel[2] then
		local sequence, idx = self[sel[1]], sel[2]
		if sequence[idx]:IsKindOf("SA_Block") then
			idx = sequence:FindById(sequence[idx].parent)
		end
		copiedAction = sequence[idx]
	end
end

function SequenceList:Cut(obj, sel_col, sel, view_index, column_index)
	local sequence = self[sel[1]]
	if column_index == 1 and sel[1] then
		local idx, undo_f, redo_f = PropEditor.Cut(self, self, sel_col, sel, view_index, column_index)
		if idx then Msg("DeleteSequence", self, sequence) end
		return idx, undo_f, redo_f
	elseif column_index == 2 and sel[2] then
		local idx = sel[2]
		if sequence[idx]:IsKindOf("SA_Block") then
			idx = sequence:FindById(sequence[idx].parent)
		end
		copiedAction = table.remove(sequence, idx)
		copiedAction:OnDelete(sequence, idx)
		Msg("DeleteSequenceAction", self, sequence, copiedAction)
	end
	PropEditorObjChanged(self)
end

function SequenceList:Paste(obj, sel_col, sel, view_index, column_index)
	local sequence = self[sel[1]]
	if column_index == 1 then
		local idx, undo_f, redo_f = PropEditor.Paste(self, self, sel_col, sel, view_index, column_index)
		if idx then Msg("NewSequence", self, self[idx]) end
		return idx, undo_f, redo_f
	elseif column_index == 2 and sel[1] and copiedAction then
		local idx = sel[2] or #sequence
		local obj = StripLocalizationIDs(copiedAction:Clone())
		table.insert(sequence, idx + 1, obj)
		local error = obj:OnCreate(sequence, idx + 1, self)
		if error then
			table.remove(sequence, idx + 1)
			PropEditorShowMessage(self, error)
			return idx
		end
		Msg("NewSequenceAction", self, sequence, obj)
		PropEditorObjChanged(self)
		return idx + 1
	end
end

function SequenceList:Duplicate(obj, sel_col, sel, view_index, column_index)
	local sequence = self[sel[1]]
	if column_index == 1 then
		local idx, undo_f, redo_f = PropEditor.Duplicate(self, self, sel_col, sel, view_index, column_index)
		if idx then Msg("NewSequence", self, self[idx]) end
		return idx, undo_f, redo_f
	elseif column_index == 2 and sel[1] then
		local old_copied = copiedAction
		self:Copy(obj, sel_col, sel, view_index, column_index)
		local idx = self:Paste(obj, sel_col, sel, view_index, column_index)
		copiedAction = old_copied
		Msg("NewSequenceAction", self, sequence, sequence[idx])
		return idx
	end
end

function SequenceList:FindText(obj, sel_col, sel)
	local new_text = self:WaitUserInput(self.search_pattern, "Enter search pattern")
	if not new_text then
		return
	end
	self.search_pattern = new_text
	PropEditorObjChanged(self)
end

function SequenceList:FindClear(obj, sel_col, sel)
	if self.search_pattern == "" then
		return
	end
	self.search_pattern = ""
	PropEditorObjChanged(self)
end

function SequenceList:LogClear()
	if #self.history_log == 0 then
		return
	end
	self.history_count = 0
	self.history_log = empty_table
	PropEditorObjChanged(self)
end

function SequenceList:DeleteSeq(obj, sel_col, sel)
	local seq = rawget(self, sel[1])
	if seq then
		local idx, undo_f, redo_f = PropEditor.ActionDelete(self, self, sel_col)
		Msg("DeleteSequence", self, seq)
		return idx, undo_f, redo_f
	end
end

function SequenceList:MoveDown(obj, sel_col, sel, view_index, column_index)
	if column_index == 2 then
		local idx = sel[2]
		if not idx or not sel[1] or idx >= #self[sel[1]] then
			return
		end

		local seq = self[sel[1]]
		local dest = idx + 1
		if seq[idx]:HasMember("MoveTo") then
			dest = seq[idx]:MoveTo(seq, idx, dest) or dest
		else
			-- moving an 'if-while' or 'repeat' after its 'end' or 'else' block
			if rawget(seq[idx], "end_block") and rawget(seq[idx + 1], "parent") == seq[idx].sa_id then
				return idx
			end

			-- moving an 'else' after an 'end'
			if rawget(seq[idx], "parent") and rawget(seq[idx + 1], "parent") == seq[idx].parent then
				return idx
			end

			-- moving an 'end' block outside parent 'end'
			if rawget(seq[idx], "parent") and rawget(seq[idx + 1], "parent") then
				return idx
			end

			-- moving an 'end', 'else', 'repeat' or 'if/while' block within another if/while
			if rawget(seq[dest], "end_block") and (rawget(seq[idx], "parent") or rawget(seq[idx], "end_block")) then
				dest = seq:FindById(seq[dest].end_block)
				if not dest then return idx end
			end

			table.insert(seq, dest + 1, seq[idx])
			table.remove(seq, idx)
		end

		PropEditorObjChanged(self)
		Msg("MoveSequenceAction", self, seq, seq[dest])
		return dest
	else
		local idx = sel[1]
		if not idx or #self == 0 then return end
		idx = Min(idx, #self)
		local dest = idx == #self and 1 or (idx + 1)
		if idx == dest then return end
		table.insert(self, dest, table.remove(self, idx))
		self:Refresh()
		Msg("MoveSequence", self, self[dest])
		return dest
	end
end

function SequenceList:MoveUp(obj, sel_col, sel, view_index, column_index)
	if column_index == 2 then
		local idx = sel[2]
		if not idx or idx <= 1 or not sel[1] then
			return
		end

		local seq = self[sel[1]]
		local dest = idx - 1
		if seq[idx]:HasMember("MoveTo") then
			dest = seq[idx]:MoveTo(seq, idx, dest) or dest
		else
			-- moving an 'end' or 'else' block before its parent
			if rawget(seq[idx], "parent") and rawget(seq[idx - 1], "sa_id") == seq[idx].parent then
				return idx
			end

			-- moving an 'end' block before 'else'
			if rawget(seq[idx], "parent") and rawget(seq[idx - 1], "parent") == seq[idx].parent then
				return idx
			end

			-- moving an 'if-when' or 'repeat' block outside parent 'end'
			if rawget(seq[idx], "end_block") and rawget(seq[idx - 1], "end_block") then
				return idx
			end

			-- moving an 'end', 'else', 'repeat' or 'if/while' block within another if/while
			if rawget(seq[dest], "parent") and (rawget(seq[idx], "parent") or rawget(seq[idx], "end_block")) then
				dest = seq:FindById(seq[dest].parent)
				if not dest then return end
			end

			table.insert(seq, dest, table.remove(seq, idx))
		end

		PropEditorObjChanged(self)
		Msg("MoveSequenceAction", self, seq, seq[dest])
		return dest
	else
		local idx = sel[1]
		if not idx or #self == 0 then return end
		idx = Max(idx, 1)
		local dest = idx == 1 and #self or (idx - 1)
		if idx == dest then return end
		table.insert(self, dest, table.remove(self, idx))
		self:Refresh()
		Msg("MoveSequence", self, self[dest])
		return dest
	end
end

function SequenceList:Save(...)
	-- remove temporary editor state kept in the data instance itself
	local register_object = self.register_object
	self.register_object = nil
	Preset.Save(self, ...)
	self.register_object = false
end

--=== Debugger Features ===--

function SequenceList:UIStartSequence(obj, column, sel)
	local idx = sel[1]
	if idx then
		local seq = self[idx]
		local seq_player = GetSequenceListPlayerForDebug(self) or StartSequenceList(self)
		assert(seq_player)
		
		local seq_state = seq_player:InitSequenceState(seq)
		local registers = seq_state.registers
		for i = 1, #seq do
			seq[i]:WarningsCheck(seq_player, seq, registers)
		end
		seq_player:StartSequence(seq.name, "manually started")
		PropEditorObjChanged(self)
	end
end

function SequenceList:UIStopSequence(obj, column, sel)
	local idx = sel[1]
	if idx then
		local seq = self[idx]
		local player = GetSequenceListPlayerForDebug(self)
		if player then
			player:StopSequence(seq.name, "manually stopped")
		end
		PropEditorObjChanged(self)
	end
end

function SequenceList:UISkip(obj, column, sel)
	local idx = sel[1]
	if idx then
		local seq = self[idx]
		local seq_name = seq.name
		local player = GetSequenceListPlayerForDebug(self)
		local seq_state = player and player.seq_states[seq_name]
		if seq_state and seq_state.ip then
			local next_ip = seq_state.ip + 1
			local max_ip = #seq
			if seq.loop and next_ip > max_ip then
				next_ip = 1
			end
			player:StopSequence(seq_name)
			if next_ip <= max_ip then
				player:StartSequence(seq_name, seq_state.status, next_ip)
			end
		end
	end
end

function SequenceList:CreateSequenceUpdateThread(sequence)
	DeleteThread(self.seq_update_thread)
	if not sequence then return end
	self.seq_update_thread = CreateMapRealTimeThread(function()
		while PropEditor_GetWindow(sequence) do
			if WaitMsg(sequence, 12347) then
				PropEditorObjChanged(sequence)
				PropEditorObjChanged(self.register_object)
			end
		end
	end)
end

function SequenceList:OnSelectionChanged(obj, last_selected_column, selection, view_index)
	DeleteThread(self.seq_update_thread)
	if selection[1] and rawget(self, selection[1]) then
		self:CreateSequenceUpdateThread(self[selection[1]])
	end
end

function SequenceList:RegistersWrapper(selection)
	local seq_player = GetSequenceListPlayerForDebug(self)
	if not seq_player then
		return
	end

	-- Use the player's actual sequence list, not self
	local seq_list = seq_player.seq_list
	assert(seq_list.id == self.name)

	self.register_object = SeqListDebugRegisterWrapper:new{
		seq_player = seq_player,
		sequence  = seq_list[selection[1]],
	}

	return self.register_object
end

function SequenceList:OnViewChange(new_idx, old_idx, window_id)
	if new_idx == 3 and not GetSequenceListPlayerForDebug(self) then
		PropEditorShowMessage(self, "Sequence debugger is not functional because this sequence list isn't started yet", "Error")
		CreateRealTimeThread(function()
			PropEditor_SwitchView(window_id, 1)
		end)
	end
end

DefineClass.SeqListDebugRegisterWrapper = {
	__parents = { "PropertyObject" },

	seq_player = false,
	sequence = false,
	
	LuaTypesToProperties = {
		boolean = function(i,v) return { id = tostring(i), editor = "bool", default = false } end,
		number = function(i,v) return { id = tostring(i), editor = "number", default = 0 } end,
		string = function(i,v) return { id = tostring(i), editor = "text", lines = 3, default = "" } end,
		table = function(i,v) 
			if IsValid(v) then
				return { id = tostring(i), editor = "object", default = false }
			end
			if IsKindOf(v, "Label") and v:HasMember("objs") then
				return { id = tostring(i), editor = "objlist", default = false, read_only = true, base_class = "objects" }
			end
		end,
		userdata = function(i,v)
			if IsPoint(v) then
				return { id = tostring(i), editor = "point", default = point20 }
			end
		end,
	},

	FillProperties = function(self, properties, category, registers)
		for id, v in pairs(registers) do
			local prop_meta = self.LuaTypesToProperties[type(v)](id, v)
			if prop_meta then
				prop_meta.category = category
				table.insert(properties, prop_meta)
			end
		end
	end,

	GetProperties = function(self)
		local properties = {}
		self:FillProperties(properties, "Global", GlobalRegisters)
		self:FillProperties(properties, "Sequence List", self.seq_player.registers)
		local seq_state = self.seq_player.seq_states[self.sequence.name]
		if seq_state then
			self:FillProperties(properties, "Sequence", seq_state.registers)
		end
		table.sort(properties, function(a,b) return tostring(a.id) < tostring(b.id) end)
		return properties
	end,

	GetProperty = function(self, prop_id)
		local seq_state = self.seq_player.seq_states[self.sequence.name]
		if not seq_state then return end
		local v
		if seq_state then
			v = seq_state.registers[prop_id]
		else
			v = self.seq_player.registers[prop_id]
		end
		if IsKindOf(v, "Label") and v:HasMember("objs") then
			return v.objs
		end
		return v
	end,
	
	SetProperty = function(self,prop_id,value)
		local seq_state = self.seq_player.seq_states[self.sequence.name]
		if seq_state and rawget(seq_state.registers, prop_id) ~= nil then
			seq_state.registers[prop_id] = value
		elseif rawget(self.seq_player.registers, prop_id) then
			self.seq_player.registers[prop_id] = value
		else
			GlobalRegisters[prop_id] = value
		end
	end,
}

function SequenceListNotifyError(seq_player, seq)
	local IDE = SequenceListIDEs[seq_player]
	if not IDE then
		local seq_idx = table.find(seq_player.seq_list, seq)
		PropEditorOpen(SequenceList:new{obj = seq_player.seq_list, initial_selection = seq_idx})
	end
end

--=== defs_object_of_type and refs_object_of_type ===--

-- Support for properties designating object IDs in sequence actions that create objects (e.g. label, task, register)
-- and properties that reference such objects by ID:
--   - drop-down lists of the referencing type are auto-generated
--   - if the user changes a property of the creating type, all referencing properties are auto-updated with the new ID

local class_to_define_object_property = {}

function GenerateSequenceListObjectsCombo(types, optional, default_items)
	local type_table = {}
	for i = 1, #types do
		type_table[types[i]] = true
	end
	local us = string.byte("_")
	return function(obj, seq_list)
		local items, added = {}, {}
		if optional then
			table.insert(items, "")
		end
		local seq_idx = false
		for i = 1, #seq_list do
			local seq = seq_list[i]
			local idx = table.find(seq, obj)
			if idx then
				seq_idx = i
				break
			end
		end

		for i = 1, #seq_list do
			local seq = seq_list[i]
			for j = 0, #seq do -- also check the properties of the sequence (when j==0)
				local obj = j==0 and seq or seq[j]
				local property = class_to_define_object_property[obj.class]
				if property and type_table[property.defs_object_of_type] then
					local value = obj:GetProperty(property.id)
					if not added[value] and (property.defs_global_objects or (i == seq_idx or string.byte(value, 2) == us or string.byte(value, 1) == us)) then
						table.insert(items, value)
						added[value] = true
					end
				end
			end
		end
		
		if default_items then
			table.insert(items, "---")
			table.iappend(items, type(default_items) == "function" and default_items(obj, seq_list) or default_items)
			return items
		end
		return items
	end
end

function OnMsg.ClassesBuilt()
	local function Process(classes)
		for i = 1, #classes do
			local props = _G[classes[i]].properties
			for j = 1, #props do
				local property = props[j]
				if property.defs_object_of_type then
					assert(not class_to_define_object_property[classes[i]], "Only one property per sequence action may define an object with ID")
					class_to_define_object_property[classes[i]] = property
				end
			end
		end
	end
	Process(ClassDescendantsList("SequenceAction"))
	Process(ClassDescendantsList("Sequence"))
end
