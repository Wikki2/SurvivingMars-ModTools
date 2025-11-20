DefineClass.LogViewerTree = {
	__parents = {"XTree"},
	
	XTextWordWrap = true,
	XTextShorten = true,
}

function LogViewerTree:OnHyperLink(txt_ctrl, hyperlink, argument, hyperlink_box, pos, button)
	if hyperlink == "preset" then
		local preset, group, id = string.match(argument, "^([^%.]+)%.([^%.]*)%.([^%.]+)$")
		if not preset then
			preset, id = string.match(argument, "^([^%.]+)%.([^%.]+)$")
		end
		self.parent.app:Send("Ged_LogViewer_OpenPresetEditor", preset, group, id)
	end
	return XTree.OnHyperLink(self, txt_ctrl, hyperlink, argument, hyperlink_box, pos, button)
end

function LogViewerTree:OnCopyToClipboard(node)
	if node then
		local text = node:GetText()
		CopyToClipboard(IsT(text) and text.text or text)
		return "break"
	end
end

DefineClass.LogViewerPanel = {
	__parents = { "GedTreePanel" },
	ContainerControlClass = "LogViewerTree",
}

function LogViewerPanel:CreateSearchFilterFn()
	local filter_fn = GedTreePanel:CreateSearchFilterFn()
	local on_tags = self.parent.tags
	if not on_tags then
		return filter_fn
	end
	
	return function(item_text, item_id, has_child_nodes, user_data)
		if filter_fn and filter_fn(item_text, item_id, has_child_nodes) then
			return true
		end
		
		local tag_match
		for _, tag in ipairs(user_data.tags) do
			if on_tags[tag] then
				tag_match = true
				break
			end
		end
		if not tag_match then
			return true
		end
	end
end

function LogViewerPanel:ResetDefaultCollapseState()
	local tree = self.idContainer

	local function reset(node, data)
		local is_folded = tree:IsFolded(node)
		local should_be_folded = data.user_data and data.user_data.folded_default
		if should_be_folded then
			if not is_folded then
				tree:CollapseNode(node, "recursive", "user initiated")
			end
		else
			if is_folded then
				tree:ExpandNode(node, nil, "user initiated")
			end
			local parent = tree:GetChildNodes(node)
			for idx, subnode in ipairs(parent) do
				reset(subnode, data[idx])
			end
		end
	end

	local data = self:Obj(self.context .. "|tree")
	reset(tree, data)
	Msg("XWindowRecreated", self)
end

function LogViewerPanel:ExpandUpTo(level)
	local tree = self.idContainer
	local nodes = {tree}
	for i = 0, level do
		local next_nodes = {}
		for _, node in ipairs(nodes) do
			if tree:IsFolded(node) then
				tree:ExpandNode(node)
			end
			local parent = tree:GetChildNodes(node)
			table.iappend(next_nodes, parent)
		end
		nodes = next_nodes
	end
	for _, node in ipairs(nodes) do
		if not tree:IsFolded(node) then
			tree:CollapseNode(node)
		end
	end
	Msg("XWindowRecreated", self)
end

function LogViewerPanel:SetWordWrap(word_wrap)
	local tree = self.idContainer

	local function set_word_wrap(node)
		for _, ctrl in ipairs(node) do
			if ctrl:IsKindOf("XText") then
				ctrl:SetWordWrap(word_wrap)
			end
		end
		local parent = tree:GetChildNodes(node)
		for _, subnode in ipairs(parent) do
			set_word_wrap(subnode)
		end
	end

	set_word_wrap(tree)
	tree.XTextWordWrap = word_wrap
end

function LogViewerAppCreateTagAction(ged_app, tag)
	return XAction:new({
		ActionId = tag,
		ActionTranslate = false,
		ActionToolbar = "main",
		UseAsArgs = true,
		Text = tag,
		Dock = false,
		ActionToggle = true,
		ActionToggled = function(self, host)
			return host.tags and host.tags[self.ActionId]
		end,
		OnAction = function (self, host, source, ...)
			local tag = self.ActionId
			local tag_on = host.tags and host.tags[tag]
			if tag_on then
				host.tags[tag] = nil
				if not next(host.tags) then
					host.tags = false
				end
			else
				host.tags = host.tags or {}
				host.tags[tag] = true
			end
			host.idLogTree:UpdateFilter()
		end,
	}, ged_app)
end

local function fix_folded(node)
	node.folded = node.folded or #node == 0
	for _, subnode in ipairs(node) do
		fix_folded(subnode)
	end
end

-- called in Ged, not in the game - GedTreePanel gets its data from the file directly(not through the socket)
function CreateLogFileTree(log_file)
	local err, file_content = AsyncFileToString(log_file, nil, nil, "lines")
	if err then
		return
	end
	if #file_content == 0 then
		return {}
	end

	local tree = {indent = 0}
	local top = tree
	local tags_all = {}
	for _, line in ipairs(file_content) do
		local line_indent, line_content = string.match(line, "^(%s*)(.*)")
		local mark = string.sub(line_content, 1, 1)
		local folded = mark == "*"
		local rollover = mark == ":"
		if folded or rollover then
			line_content = string.sub(line_content, 2, -1)
		end
		line_indent = #line_indent
		local tags
		for tag in string.gmatch(line_content,"%[([^%[%]]+)%]") do
			tags = tags or {}
			tags[tag] = true
			tags_all[tag] = true
		end
		while top.parent and top.indent >= line_indent do
			top = top.parent
		end
		top = (#top == 0 or line_indent == top[#top].indent) and top or top[#top]
		if mark == "|" then
			top.name = (top.name or "") .. " " .. line_content
		elseif rollover then
			top.rollover = top.rollover and (top.rollover .. "\n" .. line_content) or line_content
		else
			table.insert(top, {
				name = line_content,
				indent = line_indent,
				parent = top,
				collapsed = folded or nil,
				user_data = {tags = table.keys(tags, "sorted"), folded_default = folded or nil},
			})
		end
	end
	tree.tags = tags_all

	fix_folded(tree)

	return tree
end

function OpenLogViewer(log_file, ingame)
	CreateRealTimeThread(function()
		log_file = log_file:gsub("\\", "/")
		local extra_cmd_params = string.format("-monitor_logs=%s", log_file)
		local ged = OpenGedApp("LogViewerApp", false, {log_file = log_file}, nil, ingame, extra_cmd_params)
		ged:Send("rfnParseLog")
	end)
end

function OpenLogViewerOnce(log_file_path, ingame)
	local log_viewer = FindGedApp("LogViewerApp", nil, "log_file", log_file_path)
	if log_viewer then
		log_viewer:Send("rfnParseLog")
		log_viewer:Call("rfnApp", "Activate")
	else
		OpenLogViewer(log_file_path, ingame)
	end
	
	return false
end

function Ged_LogViewer_OpenPresetEditor(ged, preset_class, group, id)
	local preset = FindPreset(preset_class, id, group)
	if preset then
		preset:OpenEditor()
	end
end