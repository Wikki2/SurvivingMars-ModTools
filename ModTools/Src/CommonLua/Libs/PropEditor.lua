-- PropEditor is a base editor definition meant to be inheried by all PropEditors
DefineClass.PropEditor = {
	__parents = { "InitDone" },
	PropEditorActions = empty_table,
	PropEditorViews = empty_table,
}

function PropEditor:Refresh()
end

function PropEditor:OnNewObject(context_obj, obj, index)
end

function PropEditor:ActionNew(class, obj, index)
	local o = _G[class]:new()
	if index then
		table.insert(obj, index, o)
	else
		table.insert(obj, o)
		index = #obj
	end
	self:OnNewObject(obj, o, index)
	self:Refresh()
	index = table.find(obj, o)
	return
		index,
		function()
			self:ActionDelete(obj, index)
		end
end

function PropEditor:ActionDelete(context_obj, selected_idx, sel, view_index, column_index, multi_selection)
	local selection = multi_selection and multi_selection[column_index] or {selected_idx}
	if not selection or not selection[1] then return end
	local new_sel, new_sel_obj = selection[1] or false
	local undo_data = {}
	local tree = view_index and self.PropEditorViews[view_index][column_index].type == "tree"
	if tree then
		local t = {}
		local getParent = self.PropEditorViews[view_index][column_index].GetParent or function() end
		local parents = {}
		for i = 1, #context_obj do
			parents[i] = getParent(context_obj, i) or false
		end
		
		local function GatherChildren(parent_idx)
			for i = 1, #context_obj do
				if parents[i] == parent_idx then
					GatherChildren(i)
					t[#t+1] = i
				end
			end
		end
		for i = 1, #selection do
			GatherChildren(selection[i])
			t[#t+1] = selection[i]
		end
		local first_item = table.min(selection)
		local parent = parents[first_item]
		local to_delete = table.reindex(t)
		
		while to_delete[parent] do
			first_item = parent
			parent = parents[parent] or false
		end
		
		local new_sel, found = parent
		for i = 1, #context_obj do
			if parents[i] == parent and not to_delete[i] then
				new_sel = i
				if found then
					break
				end
			end
			if i == first_item then
				found = true
			end
		end
		
		new_sel_obj = new_sel and context_obj[new_sel]
		
		selection = t
	end
	table.sort(selection)

	local code
	for i = #selection, 1, -1 do
		local idx = selection[i]
		code = (code or pstr("", 1024)):clear():append("return ")
		ValueToLuaCode(context_obj[idx], nil, code)
		undo_data[#undo_data + 1] = { idx = idx, obj_data = tostring(code) }
		self:Remove(context_obj, idx)
	end
	
	if #selection > 0 then
		PropEditorObjChanged(context_obj)
		self:Refresh()
	end
	
	if #undo_data > 0 then
		if new_sel_obj then
			new_sel = table.find(context_obj, new_sel_obj)
		end
		return 
			new_sel,
			function()
				for i = #undo_data, 1, -1 do
					local obj = dostring(undo_data[i].obj_data)
					table.insert(context_obj, undo_data[i].idx, obj)
					self:OnNewObject(context_obj, obj, undo_data[i].idx)
				end
				PropEditorObjChanged(context_obj)
				self:Refresh()
			end
	end
end
	
function PropEditor:Copy(context_obj, selected_idx, sel, view_index, column_index, multi_selection)
	local selection = multi_selection and multi_selection[column_index] or {selected_idx}
	local clip = {}
	for i = 1, #selection do
		local idx = selection[i]
		if idx then
			if context_obj[idx].PropEditorCopy then
				clip[#clip + 1] = context_obj[idx]
			end
		end
	end
	if #clip > 0 then
		clip.__clipboard_string__ = true
		local code = ValueToLuaCode(clip, nil, pstr("", 1024))
		CopyToClipboard(tostring(code))
		return false, false, false, true
	else
		print "Copy failed."
	end
end
	
function PropEditor:Cut(context_obj, selected_idx, sel, view_index, column_index, multi_selection)
	local _, _, _, copy_ok = self:Copy(context_obj, selected_idx, sel, view_index, column_index, multi_selection)
	if not copy_ok then 
		print("Cut failed!")
		return 
	end
	return self:ActionDelete(context_obj, selected_idx, sel, view_index, column_index, multi_selection)
end
	
function PropEditor:Paste(context_obj, selection_index)
	local clip = GetFromClipboard(-1)
	local success = false
	if type(clip) ~= "string" then
		return
	end

	if not string.find(clip, "__clipboard_string__") then
		return 
	end

	local func = load("return " .. clip)
	if not func then
		return
	end

	local ok, r = pcall(func)
	
	if not ok then
		return
	end

	selection_index = selection_index or #context_obj
	local pasted
	local redo_function
	if type(r) == "table" and rawget(r, "__clipboard_string__") then
		redo_function = function()
			pasted = {}
			local paste_index = selection_index + 1
			for i = 1, #r do
				local obj = r[i]
				if type(obj) == "table" and context_obj:CanPaste(obj) then
					StripLocalizationIDs(obj)
					table.insert(context_obj, paste_index, obj)
					self:OnNewObject(context_obj, obj, paste_index)
					pasted[#pasted+1] = obj
					paste_index = paste_index + 1
				elseif IsKindOf(obj, "InitDone") then
					obj:delete()
				end
			end
			if #pasted > 0 then
				PropEditorObjChanged(context_obj)
				self:Refresh()
			end
		end
		redo_function()
		if #pasted == 0 then
			PropEditorShowMessage(self, "No objects in clipboard that can be pasted", "Paste failed")
			return
		end
		selection_index = table.find(context_obj, pasted[1])
		return
			selection_index,
			function()
				for i = 1, #pasted do
					local idx = table.find(context_obj, pasted[i])
					if idx then
						self:Remove(context_obj, idx)
					end
				end
			end,
			redo_function
	end
end

function PropEditor:Duplicate(context_obj, selection_index)
	if not selection_index then
		return
	end
	local o = context_obj[selection_index]
	if not rawget(context_obj, "CanPaste") or  context_obj:CanPaste(o) then
		local new = StripLocalizationIDs(o:Clone())
		for i = 1, #o do
			table.insert(new, StripLocalizationIDs(o[i]:Clone()))
		end
		selection_index = selection_index or #context_obj
		table.insert(context_obj, selection_index + 1, new)
		self:OnNewObject(context_obj, new, selection_index + 1)
		self:Refresh()
		local selection_index = table.find(context_obj, new)
		PropEditorObjChanged(context_obj)
		return
			selection_index,
			function()
				return self:ActionDelete(context_obj, selection_index)
			end
	end
	print "Duplicate failed!"
end
	
function PropEditor:Remove(obj, idx)
	local o = obj[idx]
	local is_class = ObjectClass(o)
	if is_class and o:HasMember("OnDelete") then
		o:OnDelete(obj, idx)
	end
	table.remove(obj, idx)
	if is_class then
		DoneObject(o)
		self:Refresh()
		PropEditorObjChanged(obj)
	end
end

function PropEditor:MoveUp(obj, selected_index)
	if not selected_index then
		return
	end
	if #obj < selected_index then
		return
	end
	if selected_index == 1 then
		return
	end
	obj[selected_index], obj[selected_index-1] = obj[selected_index-1], obj[selected_index]
	PropEditorObjChanged(obj)
	return 
		selected_index-1,
		function()
			self:MoveDown(obj, selected_index-1)
		end
end

function PropEditor:MoveDown(obj, selected_index)
	if not selected_index then
		return
	end
	if #obj < selected_index then
		return
	end
	if selected_index == #obj then
		return
	end
	obj[selected_index], obj[selected_index+1] = obj[selected_index+1], obj[selected_index]
	PropEditorObjChanged(obj)
	return 
		selected_index+1,
		function()
			self:MoveUp(obj, selected_index+1)
		end
end
	
function PropEditor:SwitchView(obj, selection, selection, view_index, column_index, multi_selection, content, action_meta, windowID)
	PropEditor_SwitchView(windowID, action_meta.switch_to_view)
end

function PropEditor:SetSelection(selection, multi_selection)
	selection = selection or {}
	assert(type(selection) == "table", "Invalid editor selection parameter")
	return PropEditor_SetNewSelectionForObject(self, selection or {}, multi_selection)
end
	
function PropEditor:GetSelection()
	return PropEditor_GetSelection(self)
end
	
function PropEditor:ShowMessage(text, caption, context_obj)
	return PropEditorShowMessage(self, text, caption, context_obj or self)
end
	
function PropEditor:WaitQuestion(text, caption, context_obj)
	return PropEditorWaitQuestion(self, text, caption, context_obj or self)
end
	
function PropEditor:WaitUserInput(text, caption, combo_items, context_obj)
	return PropEditorWaitUserInput(self, text, caption, combo_items, context_obj or self)
end
	
function PropEditor:OnWindowClosed(win_id)
end