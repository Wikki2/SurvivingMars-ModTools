
DefineClass.XDef = {
	__parents = { "ClassDef" },
	properties = {
		-- TODO: Make the classes other than the first non-XWindow derivatives, wait for a use case first
		{ id = "DefParentClassList", name = "Parent classes", editor = "class_list", base_class = "XWindow", inclusive = true, item_default = "XWindow" },
		{ id = "DefStoreAsTable", name = "Store as table", editor = "choice", default = "inherit", items = { "inherit", "true", "false", no_edit = true } },
		{ id = "__content", name = "Content parent", editor = "expression", params = "parent, context", },
		{ id = "RequireActionSortKeys", name = "Require sort keys", editor = "bool", default = false, },
	},
	DefParentClassList = { "XWindow" },

	FilePerGroup = false,
	ContainerClass = "ClassDefSubItem",
	ContainerTree = true,
	HasCompanionFile = true,
	GeneratesClass = true,
	HasSortKey = true,
	SingleFile = false,
	DefUndefineClass = true,

	PresetClass = "XDef",
	GedEditor = "PresetEditor",
	EditorMenubarName = "XDef Editor",
	EditorShortcut = "Alt-F3",
	EditorName = "XDef",
	EditorMenubar = "Editors.UI",
	EditorIcon = "CommonAssets/UI/Icons/backspace.png",
	Documentation = "Adds a new user interface panel.",
	DocumentationLink = "Docs/LuaUI.md.html",

	GlobalMap = "XDefs",
	EditorView = Untranslated("<def(id,'[unnamed preset]')><EditorViewPresetPostfix><EditorViewTODO><color 0 128 0><opt(u(GedComment),' ','')><color 128 128 128><opt(u(save_in),' - ','')>"),
	
	AppearInPresetId = true,
	GetCompanionFileSavePath = Preset.GetCompanionFileSavePath,
}

function XDef:FilterSubItemClass(class)
	if class.root then
		return IsKindOf(class, self:GetRootClass())
	end
	return not IsKindOf(class, "XDefSubItem")
		and not IsKindOf(class, "ClassMethodDef") -- XDefFunc is ClassMethodDef but better, removed to reduce redundancy and confusion
end

function XDef:GetSaveFolder(save_in)
	save_in = save_in or self.save_in
	if save_in == "Ged" then return "CommonLua/Data/XDef" end
	if save_in == "GameGed" then return "Data/XDef" end
	return Preset.GetSaveFolder(self, save_in)
end

function XDef:GetPresetSaveLocations()
	local locations = Preset.GetPresetSaveLocations(self)
	table.insert(locations, 3, { text = "Ged", value = "Ged" })
	table.insert(locations, 4, { text = "GameGed", value = "GameGed" })
	return locations
end

function XDef:GetSavePath(save_in, group)
	group = group or self.group
	save_in = save_in or self.save_in
	local folder = self:GetSaveFolder(save_in)
	if not folder then return end
	if save_in == "Ged" or save_in == "GameGed" then
		return folder .. "/" .. self.id .. ".lua"
	end
	return Preset.GetSavePath(self, save_in, group)
end

function XDef:GetCompanionFileSavePath(path)
	if not path then return end
	if self.save_in == "Ged" then
		return path:gsub("^CommonLua/Data/XDef", "CommonLua/Ged/XDefClasses")
		           :gsub(".lua$", ".generated.lua")
	elseif self.save_in == "GameGed" then
		return path:gsub("^Data/XDef", "Lua/Ged/XDefClasses")
		           :gsub(".lua$", ".generated.lua")
	end
	return Preset.GetCompanionFileSavePath(self, path)
end

function XDef.__content(parent, context)
	return parent
end

function XDef:GetEditorSubmenuSortKey(submenu)
	if submenu == "UI" then
		return "1"
	end
end

function XDef:EditorItemsMenu()
	local menu_items = Preset.EditorItemsMenu(self)
	table.iappend(menu_items, GedItemsMenu("XDefSubItem"))
	local root_item
	local root_class = self:GetRootClass()
	for i = #menu_items, 1, -1 do
		local menu_item = menu_items[i]
		if g_Classes[menu_item.value].root then
			if menu_item.value == root_class then
				root_item = menu_item
			end
			table.remove(menu_items, i)
		end
	end
	table.sortby_field(menu_items, "text")
	if not self:GetRootSubItem() then
		table.insert(menu_items, 1, root_item)
	end
	return menu_items
end

function XDef:GetRootSubItem()
	local root_class = self:GetRootClass()
	for i = 1, #self do
		if IsKindOf(self[i], root_class) then
			return self[i], i
		end
	end
end

function XDef:RedirectNewTreeItemPath(path, new_item_class)
	local class = g_Classes[new_item_class]
	local root_class = self:GetRootClass()
	if IsKindOf(class, "XDefSubItem") and not IsKindOf(class, root_class) then
		if #path > 1 and IsKindOf(self[path[1]], root_class) then
			return path
		end
		local root, root_idx = self:GetRootSubItem()
		if not root then return end
		return { root_idx, #root + 1 }
	end
	return path
end

function XDef:GetGedComment()
	local root_window = self:GetRootSubItem()
	if root_window then
		if #self.Comment > 0 then
			return self.Comment .. " " .. root_window.__comment
		else
			return root_window.__comment
		end
	else
		return self.Comment
	end
end

function XDef:GetRootClass()
	local parent_class = self:GetFirstCodegenParentClass()
	if parent_class == "InitDone" then
		return "XDefGroupRoot"
	else
		return "XDefWindowRoot"
	end
end

function XDef:GetFirstCodegenParentClass()
	if #self.DefParentClassList > 0 then
		return self.DefParentClassList[1]
	end
	return "InitDone"
end

function XDef:SetProperty(id, value)
	ClassDef.SetProperty(self, id, value)
	if id == "DefParentClassList" then
		-- Here instead of in OnEditorSetProperty to support undo
		local ged = FindGedApp(self.GedEditor, self.PresetClass)
		if ged then
			local root, root_idx
			for i = 1, #self do
				if self[i].root then
					root, root_idx = self[i], i
					break
				end
			end
			local root_class = self:GetRootClass()
			if root then
				if not IsKindOf(root, root_class) then
					-- Change the root class on mismatch
					GedOpTreeNewItemInContainer(ged, self, {0}, root_class)
					local new_root = self[1]
					for _, prop in ipairs(XDefGroupBase:GetProperties()) do
						local value = rawget(root, prop.id)
						if value ~= nil then
							new_root:SetProperty(prop.id, value)
						end
					end
					if #root > 0 then
						local root_subitem_selection = {{ root_idx + 1, 1 }, {}}
						for i = 1, #root do
							root_subitem_selection[2][i] = i
						end
						RelocateTreeNodes(ged, self, root_subitem_selection, {1, 1})
					end
					GedOpTreeDeleteItem(ged, self, { root_idx + 1 })
					root = new_root
				end
				if root_class == "XDefWindowRoot" then
					local parent_class = self:GetFirstCodegenParentClass()
					if parent_class ~= "InitDone" and root.__class ~= parent_class then
						GedSetProperty(ged, root, "__class", parent_class)
					end
				end
			else
				GedOpTreeNewItemInContainer(ged, self, {0}, root_class)
			end
		end
	end
end

function XDef:OnEditorNew(parent, ged, is_paste, old_id)
	if not is_paste then
		GedOpTreeNewItemInContainer(ged, self, {0}, self:GetRootClass())
	end
end

function XDef:GetError()
	if #self.DefParentClassList > 0 then
		if not IsKindOf(g_Classes[self.DefParentClassList[1]], "XWindow") then
			return "XDef " .. self.id .. "'s first parent must derive from XWindow"
		end
		local parents_with_custom_new
		for _, parent_class in ipairs(self.DefParentClassList) do
			if g_Classes[parent_class].new ~= InitDone.new then
				parents_with_custom_new = parents_with_custom_new or {}
				parents_with_custom_new[#parents_with_custom_new + 1] = parent_class
			end
			if #parents_with_custom_new > 1 then
				break
			end
		end
		if #parents_with_custom_new > 1 then
			return "XDef " .. self.id .. "'s parents " .. table.concat(parents_with_custom_new, ", ") .. " both have a custom new method. Only one parent with a custom new method is allowed."
		end
	end
end

local function AppendComment(code, indent, comment)
	if type(comment) ~= "string" or #comment == 0 then return end
	indent = indent or ""
	local lines = string.split(comment, "\n")
	for _, line in ipairs(lines) do
		code:append(indent, "-- ", line, "\n")
	end
end

local function GetFuncSourceIndented(func, indent)
	local name, params, body = GetFuncSource(func)
	if not body then
		return "", "", ""
	else
		indent = indent or ""
		if type(body) == "table" then
			body = table.concat(body, "\n" .. indent)
		elseif indent ~= "" then
			body = body:gsub("\n", "\n" .. indent)
		end
		return name, params, body
	end
end

function XDef:GenerateContentParentMethod(code)
	if self.__content == XDef.__content then return end
	code:append("\nfunction ", self.id, ".__content(parent, context)\n")
	local _, _, body = GetFuncSourceIndented(self.__content, "\t")
	if body ~= "" then
		code:append("\t", body)
	end
	code:append("\nend\n")
end

function XDef:GenerateCompanionFileCode(code, dlc, file_path)
	local class_exists_err = self:CheckIfIdExistsInGlobal()
	if class_exists_err then
		return class_exists_err
	end
	CurrentXDefGenerateFileLocation = file_path
	AppendComment(code, "", self:GetGedComment())
	if self.DefUndefineClass then
		code:append("UndefineClass('", self.id, "')\n")
	end
	code:append("DefineClass.", self.id, " = {\n")
	if #self.DefParentClassList > 0 then
		code:append('\t__parents = { "')
		code:append_table_concat(self.DefParentClassList, '", "')
		code:append('" },\n')
	else
		code:append("\t__parents = { \"InitDone\" },\n")
	end
	self:AppendGeneratedByProps(code)
	self:GenerateProps(code)
	self:GenerateConsts(code)
	code:append("}\n")
	local root = self:GetRootSubItem()
	if root then
		root:GenerateRootCode(code, self)
	end
	self:GenerateContentParentMethod(code)
	code:append("\n")
	self:GenerateMethods(code)
	self:GenerateGlobalCode(code)
	CurrentXDefGenerateFileLocation = false
	DelayedCall(nil, 250, SaveXDefFuncSources)
end

function XDef:GenerateConsts(code)
	ClassDef.GenerateConsts(self, code)
	local root = self:GetRootSubItem()
	if root and root.GetCodegenMembers then
		local members = root:GetCodegenMembers("skip xdeffuncs")
		for i = #members, 1, -1 do
			if type(root[members[i]]) == "function" then
				table.remove(members, i)
			end
		end
		GenerateMembersCode(root, code, "\t", members, "skip xdeffuncs", "self")
	end
end

function XDef:GenerateMethods(code)
	ClassDef.GenerateMethods(self, code)
	local root = self:GetRootSubItem()
	if root then
		if root.GetCodegenMembers then
			local members = root:GetCodegenMembers("skip xdeffuncs")
			for i = 1, #members do
				local member_id = members[i]
				local member_value = root[member_id]
				if type(member_value) == "function" then
					table.set(XDefFuncSources, root, member_id, {
						line = CountNewLines(code) + 1,
						file = CurrentXDefGenerateFileLocation,
						column = 1,
					})
					local _, params, body = GetFuncSourceIndented(member_value, "\t")
					params = params:gsub("^self,?%s*", "")
					code:append("function ", self.id, ":", member_id, "(", params, ")\n")
					if body ~= "" then
						code:append("\t", body, "\n")
					end
					code:append("end\n\n")
				end
			end
		end
		root:GenerateRootMethods(code, self)
	end
	-- prop defs Set and Get function
	local t_PropFns =  {"Set", "Get"}
	for i, prop in ipairs(self) do
		if prop:IsKindOf("PropertyDef") then
			for _, fn_name in ipairs(t_PropFns) do
				local fn = prop:GetProperty(fn_name)
				if fn then
					table.set(XDefFuncSources, prop, fn_name..prop.id, {
						line = CountNewLines(code) + 1,
						file = CurrentXDefGenerateFileLocation,
						column = 1,
					})
					local _, params, body = GetFuncSourceIndented(fn, "\t")
					params = params:gsub("^self,?%s*", "")
					code:append("function ", self.id, ":",fn_name,prop.id, "(", params, ")\n")
					if body ~= "" then
						code:append("\t", body, "\n")
					end
					code:append("end\n\n")
				end
			end
		end
	end
end

function XDef:EditorContext()
	local context = ClassDef.EditorContext(self)
	context.ShowItemDetailsButton = true
	return context
end

if FirstLoad then
	XDefFuncSources = setmetatable({}, weak_keys_meta)
	CurrentXDefGenerateFileLocation = false
end

if Platform.developer and not Platform.ged then
	function SaveXDefFuncSources()
		local xdef_func_sources = {}
		local function GetParentAndPath(item, parent_class)
			local path = {}
			local parent = ParentTableCache[item]
			local child = item
			while parent and not IsKindOf(parent, parent_class) do
				path[#path + 1] = table.find(parent, child)
				child = parent
				parent = ParentTableCache[parent]
			end
			path[#path + 1] = 1
			table.reverse(path)
			return parent, path
		end

		for subitem, func_sources in pairs(XDefFuncSources) do
			local xdef, path = GetParentAndPath(subitem, "XDef")
			if xdef then
				local path_str = ValueToLuaCode(path)
				path_str = path_str:sub(2, #path_str - 1)
				table.set(xdef_func_sources, xdef.id, path_str, table.copy(func_sources))
			end
		end
		SetDeveloperOption("XDefFuncSources", xdef_func_sources)
	end
	
	function LoadXDefFuncSources()
		local xdef_func_sources = GetDeveloperOption("XDefFuncSources")
		if not xdef_func_sources then return end
		for xdef_id, paths in pairs(xdef_func_sources) do
			local xdef = XDefs[xdef_id]
			if xdef then
				for path_str, func_sources in pairs(paths) do
					local path = path_str:split(",")
					local subitem = xdef
					for i = 1, #path do
						local idx = tonumber(path[i])
						subitem = subitem[idx]
						-- can happen when xdefs are changed
						if not subitem then
							break
						end
					end
					if subitem then
						XDefFuncSources[subitem] = func_sources
					end
				end
			end
		end
	end
	
	function OnMsg.DataLoaded()
		LoadXDefFuncSources()
	end
else
	SaveXDefFuncSources = empty_func
	LoadXDefFuncSources = empty_func
end

local NonDefaultValuesTextPstrCache = pstr("", 256)
function TFormat.NonDefaultValuesText(context_obj, concise)
	if context_obj.GetNonDefaultValuesText then
		local code = NonDefaultValuesTextPstrCache or pstr("", 256)
		NonDefaultValuesTextPstrCache = code
		code:clear()
		context_obj:GetNonDefaultValuesText(code, concise)
		return code:str()
	end
end

DefineClass.XDefSubItem = {
	__parents = { "ClassDefSubItem", "Container", },
	properties = {
		{ category = "Def", id = "__comment", name = "Comment", editor = "text", default = "", },
	},
	TreeView = Untranslated("<class> <color 0 128 0><__comment>"),
	EditorView = Untranslated("<TreeView><NonDefaultValuesText(true)>"),
	ExpandedEditorView = Untranslated("<TreeView><NonDefaultValuesText()>"),
	EditorName = "Sub Item",
	EditorSubmenu = "UI",
	ContainerClass = "XDefSubItem",
	preview_ignore_props = sync_set("__comment"),
}

function XDefSubItem:FilterSubItemClass(class)
	return not class.root
end

function XDefSubItem:GedEditFunction(func_name, ged)
	local func_source = table.get(XDefFuncSources, self, func_name)
	if not func_source then
		local xdef = GetParentTableOfKind(self, "XDef")
		if not xdef then
			ged:ShowMessage("Error", "Couldn't get the parent XDef of this subitem.\nThe ParentTableCache is not populated.")
			return
		end
		local file_path = xdef:GetNormalizedSavePath()
		local ok = procall(xdef.GetAllFilesSaveData, xdef, file_path, { xdef })
		if not ok then
			ged:ShowMessage("Error", "Running the XDef codegen to determine the source of \"" .. func_name .. "\" resulted in an error.")
			return
		end
		func_source = table.get(XDefFuncSources, self, func_name)
		if not func_source then
			ged:ShowMessage("Error", "Ran the XDef codegen but still can't get where \"" .. func_name .. "\"'s source is.\nThis is very unlikely.")
			return
		end
	end
	if config.EnableHaerald and g_LuaDebugger then
		g_LuaDebugger:OpenFile(func_source.file, func_source.line, func_source.column)
	else
		OpenTextFileWithEditorOfChoice(func_source.file, func_source.line, func_source.column)
	end
end

prop_preview_funcs = {}

function TryAppendPropPreview(code, self, prop_id)
	local value = self[prop_id]
	local prop_meta = self:GetPropertyMetadata(prop_id)
	if self:IsDefaultPropertyValue(prop_id, prop_meta, value) then return end
	return AppendPropPreview(code, self, prop_id)
end

local function AppendPropName(code, prop_meta, name)
	if not name and prop_meta then
		name = prop_meta.name or prop_meta.id
	end
	code:append("\n<color 128 128 220>", name, "<color 158 158 158>: ")
end

function AppendPropPreview(code, self, prop_id, value, prop_meta)
	value = value or self[prop_id]
	prop_meta = prop_meta or self:GetPropertyMetadata(prop_id)
	AppendPropName(code, prop_meta)
	local prop_preview_func = prop_meta and prop_preview_funcs[prop_meta.editor]
	if prop_preview_func then
		prop_preview_func(code, value, prop_meta, self)
	else
		prop_preview_funcs.default(code, value, prop_meta, self)
	end
end

-- Magic that makes the translation parser works
-- All the text around the symbols ()<> is wrapped in a <literal(..., true)> tag 
local function SubstituteTextTags(text)
	text = text:gsub("<right>", "< right>")
	text = text:gsub("<left>", "< left>")
	text = text:gsub("([%(%)<>])", "', true)>%1<literal('")
	return "<literal('" .. text .. "', true)>"
end

function prop_preview_funcs.default(code, value)
	if type(value) == "string" then
		if value == "" then
			return code:append("''")
		end
		value = SubstituteTextTags(value)
		return code:append(value)
	else
		return ValueToLuaCode(value, nil, code)
	end
end

function prop_preview_funcs.color(code, color)
	return FormatColorProp(color, code)
end

function prop_preview_funcs.text(code, text, prop_meta, obj)
	local is_t = prop_meta and prop_eval(prop_meta.translate, obj, prop_meta)
	if prop_meta and prop_eval(prop_meta.translate, obj, prop_meta) then
		text = TDevModeGetEnglishText(text, not "deep", "no assert")
		code:append("T(\"")
	end
	prop_preview_funcs.default(code, text, prop_meta)
	if is_t then
		code:append("\")")
	end
end

function prop_preview_funcs.func(code, func)
	local func_text, params = GetFuncBodyPreviewText(func, "\t")
	code:append("function (", params or "", ")\n", func_text or "Couldn't fetch func text")
end
prop_preview_funcs.expression = prop_preview_funcs.func

function prop_preview_funcs.ui_image(code, image)
	local max_width, max_height = 250, 30
	image = GetImageIDString(image)
	local size_x, size_y = UIL.MeasureImage(image)
	local scale_x, scale_y = 1000, 1000
	if size_y ~= 0 then
		scale_y = 1000 * max_height / size_y
	end
	if size_x ~= 0 then
		scale_x = 1000 * max_width / size_x
	end
	code:append("<image ", image," ", Min(scale_x, scale_y),"> ")
	code:append(image)
end

function prop_preview_funcs.point2d(code, point2d)
	code:append(point2d:x(), ", ", point2d:y())
end

function prop_preview_funcs.preset_id(code, preset_id, prop_meta, obj)
	local is_text_style = prop_meta and prop_eval(prop_meta.preset_class, obj, prop_meta) == "TextStyle"
	if is_text_style then
		code:append("<style ", preset_id, ">")
	end
	prop_preview_funcs.default(code, preset_id, prop_meta)
	if is_text_style then
		code:append("</style>")
	end
end

local function preview_coords(code, coords, icons)
	local start
	icons = icons or empty_table
	for i = 1, #coords do
		if start then
			code:append(", ")
		end
		start = true
		local icon = icons[i]
		if icon then
			code:append(TFormat.EditorIcon(nil, icon, ""))
		end
		code:append(coords[i])
	end
end

function prop_preview_funcs.margins(code, margins)
	return preview_coords(code, { margins:xyxy() }, GedPropMargins.icons)
end

function prop_preview_funcs.padding(code, padding)
	return preview_coords(code, { padding:xyxy() }, GedPropPadding.icons)
end

local function GetCodegenMembers(self, class, skip_xdeffunc, properties)
	if not class then return end
	local members = array_set()
	properties = properties or class:GetProperties()
	for _, prop_meta in ipairs(properties) do
		local prop_id = prop_meta.id
		local value = self[prop_id]
		if value ~= nil and not class:IsDefaultPropertyValue(prop_id, prop_meta, value) then
			members:insert(prop_id, value)
		end
	end
	if not skip_xdeffunc then
		for key, value in ipairs(self) do
			if IsKindOf(value, "XDefFunc") then
				members:insert(value.name, value)
			elseif IsKindOf(value, "XDefPropExpression") then
				members:insert(value.id, value)
			end
		end
	end
	return members
end

function XDefSubItem:GetNonDefaultValuesText(code, concise)
	local preview_important_props = self.preview_important_props or empty_table
	local preview_ignore_props = self.preview_ignore_props or empty_table
	for _, prop_id in ipairs(preview_important_props) do
		TryAppendPropPreview(code, self, prop_id)
	end
	if not concise then
		local members = self.GetCodegenMembers
			and self:GetCodegenMembers("skip xdeffunc")
			or GetCodegenMembers(self, g_Classes[self.class], "skip xdeffunc")
		for _, prop_id in ipairs(members) do
			if prop_id ~= "__index" and not preview_ignore_props[prop_id] and not preview_important_props[prop_id] then
				AppendPropPreview(code, self, prop_id)
			end
		end
	end
end

function XDefSubItem:GetGedClipboardBaseClass()
	return "XDefSubItem"
end

function XDefSubItem:GenerateChildrenCode(code, indent, ids, id, parent_action, first_result)
	local array_cnt = #self
	for i = 1, array_cnt do
		local child = self[i]
		if not IsKindOf(child, "XDefFunc") and (not IsKindOf(child, "XDefPropExpression") or self.root) then
			child:GenerateCode(code, indent, ids, id, parent_action, first_result)
			if i ~= array_cnt then
				code:append("\n")
			end
		end	
	end
end

DefineClass.XDefGroupBase = {
	__parents = { "XDefSubItem" },
	properties = {
		{ category = "Def", id = "__context_of_kind", name = "Require context of kind", editor = "combo", default = "", items = function (self) return ClassList() end },
		{ category = "Def", id = "__context", name = "Context", editor = "expression", params = "parent, context" },
		{ category = "Def", id = "__parent", name = "Parent", editor = "expression", params = "parent, context" },
		{ category = "Def", id = "__condition", name = "Condition", editor = "expression", params = "parent, context", },
		{ category = "Def", id = "__group", name = "Parent Group", editor = "choice", default = "", show_recent_items = 7,
		items = function()
			local group_xdefs = { "" }
			for _, xdef in pairs(XDefs) do
				if #xdef.DefParentClassList == 0 then
					group_xdefs[#group_xdefs + 1] = xdef.id
				end
			end
			table.sort(group_xdefs)
			return group_xdefs
		end, },
	},
	preview_ignore_props = sync_set("__comment", "__context_of_kind", "__context", "__parent", "__condition"),
	TreeView = Untranslated("<EditorIcon('CommonAssets/UI/XWindow/Group')>Group<opt(__group,' <color 128 128 128>','')> <color 0 128 0><__comment>"),
	EditorName = "Group",
}

function XDefGroupBase.__parent(parent, context)
	return parent
end

function XDefGroupBase.__context(parent, context)
	return context
end

function XDefGroupBase.__condition(parent, context)
	return true
end

function GetFuncBodyPreviewText(func, indent)
	local _, params, body = GetFuncSourceIndented(func, indent)
	local body_substituted = body:match("^%s*return%s*(.*)") or body
	body_substituted = SubstituteTextTags(body_substituted)
	return "<color 158 158 158>" .. (indent or "") .. body_substituted, params, body
end

local function TryAppendInlineFuncPropPreview(code, self, func)
	if self[func] == g_Classes[self.class][func] then return end
	local body = GetFuncBodyPreviewText(self[func])
	if #body > 0 then
		local prop_meta = self:GetPropertyMetadata(func)
		AppendPropName(code, prop_meta)
		code:append(body)
	end
end

function XDefGroupBase:GetNonDefaultValuesText(code, concise)
	TryAppendPropPreview(code, self, "__context_of_kind")
	TryAppendInlineFuncPropPreview(code, self, "__context")
	TryAppendInlineFuncPropPreview(code, self, "__parent")
	TryAppendInlineFuncPropPreview(code, self, "__condition")
	return XDefSubItem.GetNonDefaultValuesText(self, code, concise)
end

function XDefGroupBase:GenerateContextOfKindCode(code, indent, local_param)
	if self.__context_of_kind ~= "" then
		if local_param then
			code:append(indent, "if IsContextOfKind(context, \"", self.__context_of_kind,"\") then\n")
		else
			code:append(indent, "if not IsContextOfKind(context, \"", self.__context_of_kind,"\") then return end\n")
		end
		return true
	end
end

function SubstituteUIFunctionParent(str, parent_id)
	if not parent_id or parent_id == "parent" then
		return str
	end
	local has_parent_statements = str == "parent"
								or str:find("[^%w_]parent[^%w_]")
								or str:find("[^%w_]parent$")
								or str:find("^parent[^%w_]")
	if not has_parent_statements then	
		return str
	end	
	
	local changed_str = ""
	local str_len = #str
	local first, last = 1, 1
	local new_str  = ""
	while last <= str_len do
		local comment_first, new_last = str:find("--", last, true)
		if comment_first then			
			local gsub = str:sub(last, comment_first - 1)
			gsub = ReplaceIdentifier(gsub, "parent", parent_id)
			changed_str = changed_str..gsub
			
			first = comment_first
			local mlcomment_first = str:starts_with("[[", false, new_last + 1)
			local comment_end_pattern = "\n"
			if mlcomment_first then
				comment_end_pattern = "]]"
				new_last = new_last + 2
			end
			comment_first, new_last = str:find(comment_end_pattern, new_last + 1, true)
			if not new_last then
				new_last = str_len
			end
		else
			local str_first, string_start
			str_first, new_last, string_start = str:find("([\"'%[])", last)
			if not string_start then
				break
			end
			local gsub = string.sub(str, last, new_last - 1)
			gsub = ReplaceIdentifier(gsub, "parent", parent_id)
			changed_str = changed_str..gsub
			
			first, last = str_first, new_last
			if string_start == '"' or string_start == "'" then
				str_first, new_last = str:find("[^\\]" .. string_start, last)
			else -- [
				local eq_signs
				str_first, new_last, eq_signs = str:find("^(=*)%[", last + 1)
				if not str_first then
					-- it's [] for indexing, not a string
					local gsub = string.sub(str, last, last)
					gsub = ReplaceIdentifier(gsub, "parent", parent_id)
					changed_str = changed_str..gsub

					last = last + 1
					goto continue
				end
				str_first, new_last = str:find("]" .. eq_signs .. "]", new_last, true)
			end
			if not new_last then
				break
			end
		end
		last = new_last
		changed_str = changed_str..str:sub(first, last)

		last = last + 1
		::continue::
	end
	local gsub = string.sub(str,last, str_len)
	gsub = ReplaceIdentifier(gsub, "parent", parent_id)
	changed_str = changed_str..gsub
	return changed_str
end

function IsUIFunctionInlineable(str)
	local starts_with_return = str:find("^%s*return")
	if not starts_with_return then
		local has_return_statements = str:find("%s+return%s+")
		return not has_return_statements, starts_with_return
	end
	return true, starts_with_return
end

function ReplaceIdentifier(str, id, repl)
	if id == repl then
		return str
	end
	if str == id then
		return repl
	end
	str = string.gsub(str, "([^%w_.:])" .. id .. "([^%w_])", "%1" .. repl .. "%2")
	str = string.gsub(str, "^" .. id .. "([^%w_])", repl .. "%1")
	str = string.gsub(str, "([^%w_.:])" .. id .. "$", "%1" .. repl)
	return str
end

local inline_func_cnt = 0
local function AppendUIFunctionCode(code, indent, obj, func_name, identifier, local_param, parent_id, assignment, can_start_with_return, func_prefix, func_postfix, params)
	if not obj then return end
	local func = obj[func_name]
	if func == g_Classes[obj.class][func_name] then return end
	table.set(XDefFuncSources, obj, func_name, {
		line = CountNewLines(code) + 1,
		file = CurrentXDefGenerateFileLocation,
		column = #indent + 1,
	})
	local _, _, body = GetFuncSourceIndented(func, indent)
	local inline, starts_with_return = IsUIFunctionInlineable(body)
	if inline and starts_with_return then
		inline = can_start_with_return
	end
	if inline then
		if starts_with_return then
			body = body:gsub("^%s*return%s+", "")
		end
		body = SubstituteUIFunctionParent(body, parent_id)
		code:append(indent)
		if assignment then
			code:append(local_param and "local " or "", identifier, " = ")
		end
		code:append(body, "\n")
		return true
	else
		body = body:gsub("\n", "\n\t")
		inline_func_cnt = inline_func_cnt + 1
		params = params or "parent, context"
		code:append(indent, "funcs[", inline_func_cnt, "] = funcs[", inline_func_cnt, "] or function(", params, ")\n")
		code:append(indent, "\t", body, "\n")
		code:append(indent, "end\n")
		code:append(indent)
		if func_prefix then
			code:append(func_prefix)
		elseif assignment then
			code:append(local_param and "local " or "", identifier, " = ")
		end
		if parent_id and parent_id ~= "parent" then
			params = ReplaceIdentifier(params, "parent", parent_id)
		end
		code:append("funcs[", inline_func_cnt, "](", params, ")", func_postfix or "", "\n")
		return "func"
	end
end

function GenerateContextExpressionCode(self, code, indent, local_param, parent_id)
	return AppendUIFunctionCode(code, indent, self, "__context", "context", local_param, parent_id, true, true)
end

function GenerateParentExpressionCode(self, code, indent, local_param, parent_id)
	return AppendUIFunctionCode(code, indent, self, "__parent", "parent", local_param, parent_id, true, true)
end

function GenerateConditionExpressionCode(self, code, indent, local_param, parent_id, params, cond_func, cond)
	local prefix, postfix
	if local_param then
		prefix, postfix = "if ", " then"
	else
		prefix, postfix = "if not ", " then return end"
	end
	cond = cond or "cond"
	local appended = AppendUIFunctionCode(code, indent, self, cond_func or "__condition", cond, "local", parent_id, true, true, prefix, postfix, params)
	if appended then
		if appended == "func" then
			if local_param then
				indent = indent .. "\t"
			end
		elseif local_param then
			code:append(indent, "if ", cond, " then\n")
			indent = indent .. "\t"
		else
			code:append(indent, "if not ", cond, " then return end\n")
		end
	end
	return indent
end

function XDefGroupBase:GenerateGroupExpressionsStartCode(code, indent, local_param, parent_id)
	local class = g_Classes[self.class]
	if self:GenerateContextOfKindCode(code, indent, local_param) and local_param then
		indent = indent .. "\t"
	elseif local_param and (self.__parent ~= class.__parent or self.__context ~= class.__context) then
		code:append(indent, "do\n")
		indent = indent .. "\t"
	end
	GenerateContextExpressionCode(self, code, indent, local_param, parent_id)
	GenerateParentExpressionCode(self, code, indent, local_param, parent_id)
	if self.__parent ~= class.__parent then
		parent_id = "parent"
	end
	indent = GenerateConditionExpressionCode(self, code, indent, local_param, parent_id)
	return indent, parent_id
end

function GenerateEndCode(code, indent, indent_start)
	for i = 1, #indent - #indent_start do
		local indent_end = indent:sub(1, #indent - i)
		code:append(indent_end, "end\n")
	end
end

function XDefGroupBase:GenerateBodyCode(code, indent, ids, parent_id, parent_action, first_result)
	if #self.__group > 0 then
		code:append(indent, self.__group, ":new(nil, ", parent_id, ", context)\n")
	end
	return self:GenerateChildrenCode(code, indent, ids, parent_id, parent_action, first_result)
end

function XDefGroupBase:GenerateCode(code, indent, ids, parent_id, parent_action, first_result)
	local indent_start = indent
	indent, parent_id = self:GenerateGroupExpressionsStartCode(code, indent, "local", parent_id)
	self:GenerateBodyCode(code, indent, ids, parent_id, parent_action, first_result)
	return GenerateEndCode(code, indent, indent_start)
end

function XDefGroupBase:GenerateNewMethodCode(code, xdef)
	if self.__context_of_kind == ""
	and self.__context == XDefGroupBase.__context
	and self.__parent == XDefGroupBase.__parent
	and self.__condition == XDefGroupBase.__condition then
		return
	end
	code:append("\nfunction ", xdef.id, ":new(args, parent, context)\n")
	self:GenerateGroupExpressionsStartCode(code, "\t", nil, "parent")
	local parent_class = xdef:GetFirstCodegenParentClass()
	code:append("\treturn ", parent_class, ".new(self, args, parent, context)\n")
	code:append("end\n")
end

DefineClass("XDefGroup", "XDefGroupBase")

DefineClass.XDefGroupRoot = {
	__parents = { "XDefGroupBase" },
	EditorName = "Root Group",
	root = true,
}

function XDefGroupBase:GenerateInitMethodCode(code, xdef)
	if #self == 0 then return end
	code:append("\nfunction ", xdef.id, ":Init(parent, context)\n")
	self:GenerateBodyCode(code, "\t", {}, "parent")
	code:append("end\n")
end

local function ForEachSubItem(obj, func, ...)
	if func(obj, ...) == "break" then
		return "break"
	end
	for _, subitem in ipairs(obj) do
		if ForEachSubItem(subitem, func, ...) == "break" then
			return "break"
		end
	end
end

local root_code = pstr()
function XDefGroupBase:GenerateRootCode(code, xdef)
	root_code:clear()
	inline_func_cnt = 0
	self:GenerateNewMethodCode(root_code, xdef)
	self:GenerateInitMethodCode(root_code, xdef)
	if inline_func_cnt > 0 then
		code:append("\nlocal funcs = {}\n")
	end
	local pre_append_newlines = CountNewLines(code)
	code:append(root_code)
	ForEachSubItem(self, function(subitem)
		for _, func_source in pairs(XDefFuncSources[subitem]) do
			func_source.line = func_source.line + pre_append_newlines
		end
	end)
end

function XDefGroupBase:GenerateRootMethods(code, xdef)
	for i = 1, #self do
		local subitem = self[i]
		if IsKindOf(subitem, "XDefFunc") then
			subitem:GenerateCode(code, "", xdef.id)
		end
	end
end

function TFormat.EditorIcon(context_obj, icon, space, scale)
	if not icon then
		return ""
	end
	local image_tag = "<image " .. icon .. " " .. (scale or "1300")
	if GetDarkModeSetting() then
		image_tag = image_tag .. " 129 129 129"
	else
		image_tag = image_tag .. " 36 36 36"
	end
	return image_tag .. ">" .. (space or " ")
end

function TFormat.WinEditorIcon(context_obj)
	local __class = g_Classes[context_obj.__class]
	return TFormat.EditorIcon(context_obj, __class and __class.EditorIcon)
end

DefineClass.XDefWindowBase = {
	__parents = { "XDefGroupBase" },
	properties = {
		{ category = "Def", id = "__class", name = "Class", editor = "class", default = "XWindow", show_recent_items = 7,
		base_class = "XWindow", inclusive = true },
		{ category = "Def", id = "__group", name = "Parent Group", editor = "choice", default = "", no_edit = true, },
	},
	TreeView = Untranslated("<WinEditorIcon()><IdNodeColor><__class><opt(Id,' <color 128 128 128>','')><opt(__comment,' <color 0 128 0>')>"),
	EditorName = "Window",
	preview_important_props = sync_set("Dock", "Layer", "Mode", "Image", "Icon"),
	preview_ignore_props = sync_set("__comment", "Id", "IdNode"),
}

function XDefWindowBase:GetPropertyTabs()
	return XWindowPropertyTabs
end

local prop_eval = prop_eval
local XDefWindowBase_Properties = {}
function XDefWindowBase:GetProperties()
	local properties = XDefWindowBase_Properties[self.__class]
	if not properties then
		properties = table.icopy(self.properties)
		XDefWindowBase_Properties[self.__class] = properties
		local class = g_Classes[self.__class]
		for _, prop_meta in ipairs(class and class:GetProperties()) do
			if not prop_eval(prop_meta.dont_save, class, prop_meta) then
				properties[#properties + 1] = prop_meta
			end
		end
	end
	return properties
end

function XDefWindowBase:SetProperty(id, value)
	rawset(self, id, value)
end

function XDefWindowBase:GetProperty(id)
	if self:HasMember(id) then
		return self[id]
	end
	local __class = g_Classes[self.__class]
	return __class and __class:GetDefaultPropertyValue(id)
end

function XDefWindowBase:GetDefaultPropertyValue(id, prop_meta)
	local class = g_Classes[self.class]
	if class:HasMember(id) then
		return class[id]
	end
	local __class = g_Classes[self.__class]
	return __class and __class:GetDefaultPropertyValue(id, prop_meta) or false
end

function XDefWindowBase:OnEditorSetProperty(prop_id, old_value, ged)
	local class = g_Classes[self.__class]
	if class and class.OnXDefSetProperty then
		class.OnXDefSetProperty(self, prop_id, old_value, ged)
	end
end

local function GenerateUniqueId(ids, id)
	id = id:gsub("[^%w_]", "_")
	if id:match("^%d") then
		id = "_" .. id
	end
	if not ids[id] then
		ids[id] = true
		return id
	end
	for i = 1, 1000 do
		local temp_id = id .. i
		if not ids[temp_id] then
			id = temp_id
			ids[id] = true
			break
		end
	end
	return id
end

local function GenerateUniqueWindowId(self, ids)
	local id = ""
	id = self:GetProperty("Id")
	if id == "" then
		id = "_" .. self.__class
	end
	return GenerateUniqueId(ids, id)
end

local function HasMembers(self, members)
	return #members > 0 or IsKindOf(g_Classes[self.__class], "XContentTemplate") and #self > 0
end

function XDefWindowBase:GenerateBodyStartCode(code, indent, members, ids, first_result)
	indent = indent or ""
	code:append(indent)
	local window_class = g_Classes[self.__class]
	local id
	local append_id = first_result
	if not append_id then
		append_id = not IsKindOf(window_class, "XContentTemplate") and #self > 0
	end
	if append_id then
		id = GenerateUniqueWindowId(self, ids)
		code:append("local ", id, " = ")
	end
	local has_members = HasMembers(self, members)
	code:append(self.__class, ":new(", has_members and "{" or "nil")
	return id
end

function XDefWindowBase:GenerateBodyEndCode(code, indent, members, parent_id, id, first_result)
	if HasMembers(self, members) then
		code:append(indent, "}")
	end
	code:append(", " .. parent_id .. ", context)\n")
	if first_result then
		code:append(indent, "child = child or ", id, "\n")
	end
end

function XDefWindowBase:GenerateChildrenCode(code, indent, ids, id, parent_action, first_result)
	id = id or "parent"
	local window_class = g_Classes[self.__class]
	if window_class and window_class.__generated_by_class == "XDef" and window_class.__content and #self > 0 then
		code:append(indent, "local parent = ", self.__class, ".__content(", id, ", context)\n")
		id = "parent"
	end
	return XDefGroupBase.GenerateChildrenCode(self, code, indent, ids, id, parent_action, first_result)
end

function GenerateMembersCode(self, code, indent, members, skip_xdeffuncs, parent_id, parent_action)
	local indent_cnt = #indent
	for i, key in ipairs(members) do
		if key ~= "__index" then
			local subitem = members[key]
			if IsKindOfClasses(subitem, "XDefFunc", "XDefPropExpression") and not skip_xdeffuncs then
				subitem:GenerateCode(code, indent, nil, parent_id, parent_action)
			else
				local value = self[key]
				if type(value) == "function" then
					table.set(XDefFuncSources, self, key, {
						line = CountNewLines(code) + 1,
						file = CurrentXDefGenerateFileLocation,
						column = indent_cnt + 1,
					})
				end 
				code:append(indent, key, " = ")
				ValueToLuaCode(value, indent_cnt, code)
				code:append(",\n")
			end
		end
	end
end

function XDefWindowBase:GetCodegenMembers(skip_xdeffunc)
	return GetCodegenMembers(self, g_Classes[self.__class], skip_xdeffunc)
end

function XDefWindowBase:GenerateBodyCode(code, indent, ids, parent_id, parent_action, first_result)
	AppendComment(code, indent, self.__comment)
	local window_class = g_Classes[self.__class]
	local members = self:GetCodegenMembers()
	local members_indent = indent .. "\t"
	if window_class:IsKindOf("XContentTemplate") then
		local id = self:GenerateBodyStartCode(code, indent, members, ids, first_result)
		if HasMembers(self, members) then
			code:append("\n")
		end
		GenerateMembersCode(self, code, members_indent, members, nil, parent_id, parent_action)
		if #self > 0 then
			code:append(members_indent, "SpawnChildWindows = function(parent, context)\n")
			if XDefs[self.__class] then
				code:append(members_indent, "\t", self.__class, ".SpawnChildWindows(parent, context)\n")
			end
			self:GenerateChildrenCode(code, members_indent .. "\t", ids, "parent", parent_action, first_result)
			code:append(members_indent, "end,\n")
		end
		self:GenerateBodyEndCode(code, indent, members, parent_id, id, first_result)
	else
		local id = self:GenerateBodyStartCode(code, indent, members, ids, first_result)
		if #members > 0 then
			code:append("\n")
		end
		GenerateMembersCode(self, code, members_indent, members, nil, parent_id, parent_action)
		self:GenerateBodyEndCode(code, indent, members, parent_id, id, first_result)
		if #self > 0 then
			code:append("\n")
		end
		local children_indent, children_indent_start = indent, indent
		if #self > 1 then
			code:append(indent, "do\n")
			children_indent = indent .. "\t"
		end
		self:GenerateChildrenCode(code, children_indent, ids, id, parent_action, first_result)
		GenerateEndCode(code, children_indent, children_indent_start)
	end
end

function XDefWindowBase:GetError()
	local class = g_Classes[self.__class]
	if class and class.GetXDefError then
		return class.GetXDefError(self)
	end
end

function XDefWindowBase:IdNodeColor()
	local idNode = rawget(self, "IdNode")
	if idNode == false or (idNode == nil and not _G[self.__class].IdNode) then
		return ""
	end
	local has_group_subitem = ForEachSubItem(self, function(subitem, self)
		if subitem ~= self and IsKindOf(subitem, "XDefGroupBase") then
			return "break"
		end
	end, self)
	if has_group_subitem then
		return "<color 75 105 198>"
	end
	return ""
end

DefineClass("XDefWindow", "XDefWindowBase")

DefineClass.XDefWindowRoot = {
	__parents = { "XDefWindowBase", },
	EditorName = "Root Window",
	root = true,
}

function XDefWindowRoot:SetProperty(id, value)
	-- The root window class is taken from the first XDef parent class
	if id == "__class" and self[id] ~= value then
		local xdef = GetParentTableOfKindNoCheck(self, "XDef")
		if xdef then
			XDefWindowBase.SetProperty(self, id, value)
			local parent_class_list = table.copy(xdef.DefParentClassList) or {}
			parent_class_list[1] = self:GetProperty(id)
			return xdef:SetProperty("DefParentClassList", parent_class_list)
		end
	end
	return XDefWindowBase.SetProperty(self, id, value)
end

function XDefWindowRoot:GenerateInitMethodCode(code, xdef)
	local init_properties

	local properties
	for i, prop in ipairs(xdef) do
		if IsKindOf(prop, "PropertyDef") then
			properties = properties or {}
			properties[prop.id] = prop
			if prop.Set ~= PropertyDef.Set then
				init_properties = table.create_add(init_properties, prop.id)
			end
		end
	end

	local xdeffunc_cnt = 0
	for _, subitem in ipairs(self) do
		if IsKindOf(subitem, "XDefFunc") then
			xdeffunc_cnt = xdeffunc_cnt + 1
			if not subitem.name:starts_with("Set") then
				local prop_id = subitem.name:sub(4)
				if properties and properties[prop_id] then
					init_properties = table.create_add(init_properties, prop_id)
				end
			end
		end
	end
	
	if not init_properties and #self - xdeffunc_cnt == 0 then return end
	if IsKindOf(g_Classes[self.__class], "XContentTemplate") then
		code:append("\nfunction ", xdef.id, ":SpawnChildWindows(context)\n")
	else
		code:append("\nfunction ", xdef.id, ":Init(parent, context)\n")
	end
	self:GenerateChildrenCode(code, "\t", {}, "self")
	if init_properties then
		if IsKindOf(g_Classes[self.__class], "XContentTemplate") then
			code:append("end\n\n")
			code:append("function ", xdef.id, ":Init(parent, context)\n")
		elseif #self - xdeffunc_cnt > 0 then
			code:append("\n")
		end
		for i = 1, #init_properties do
			code:append("\t", "self:InitProperty(\"", init_properties[i], "\")\n")
		end
	end
	code:append("end\n")
end

DefineClass.XDefMode = {
	__parents = { "XDefSubItem" },
	properties = {
		{ category = "Def", id = "mode", name = "Mode", editor = "text", default = "", help = "A single mode or a list of modes."},
	},
	preview_ignore_props = sync_set("mode"),
	TreeView = Untranslated("<EditorIcon('CommonAssets/UI/XWindow/Mode')><color 178 16 16>Mode <mode> <color 0 128 0><__comment>"),
	EditorName = "Mode",
}

function XDefMode:GenerateCode(code, indent, ids, parent_id, parent_action, first_result)
	AppendComment(code, indent, self.__comment)
	code:append(indent, "local dialog = GetParentOfKind(", parent_id, ", \"XDialog\")\n")
	code:append(indent, "assert(dialog)\n")
	code:append(indent, "if dialog and (dialog.Mode == \"", self.mode,"\" or MatchDialogMode(dialog.Mode, \"", self.mode,"\")) then\n")
	self:GenerateChildrenCode(code, indent .. "\t", ids, parent_id, parent_action, first_result)
	code:append(indent, "end\n")
end

DefineClass.XDefLayer = {
	__parents = { "XDefGroupBase" },
	properties = {
		{ category = "Layer", id = "layer", name = "Layer", editor = "class", default = "", base_class = "XLayer" },
		{ category = "Layer", id = "layer_id", name = "Layer Id", editor = "text", default = "", },
		{ category = "Layer", id = "mode", name = "Mode", editor = "text", default = false, },
	},
	preview_important_props = sync_set("layer_id", "mode"),
	TreeView = Untranslated("<EditorIcon('CommonAssets/UI/XWindow/XLayer')>Layer <layer> <color 0 128 0><__comment>"),
	EditorName = "Layer",
}

function XDefLayer:GatherLayerProperties(properties)
	properties = properties or {}
	local layer_props = {}
	for _, prop_meta in ipairs(XLayer:GetProperties()) do
		layer_props[prop_meta.id] = true
	end
	local class = g_Classes[self.layer]
	for _, prop_meta in ipairs(class and class:GetProperties()) do
		if not layer_props[prop_meta.id] and not prop_eval(prop_meta.dont_save, self, prop_meta) then
			properties[#properties + 1] = prop_meta
		end
	end
	return properties
end

function XDefLayer:GetProperties()
	return self:GatherLayerProperties(table.icopy(self.properties))
end

function XDefLayer:SetProperty(id, value)
	rawset(self, id, value)
end

function XDefLayer:GetProperty(id)
	if self:HasMember(id) then
		return self[id]
	end
	local layer = g_Classes[self.layer]
	return layer and layer:GetDefaultPropertyValue(id)
end

function XDefLayer:GetDefaultPropertyValue(id, prop_meta)
	local class = g_Classes[self.class]
	if class:HasMember(id) then
		return class[id]
	end
	local layer = g_Classes[self.layer]
	return layer and layer:GetDefaultPropertyValue(id, prop_meta) or false
end

function XDefLayer:GetCodegenMembers(skip_xdeffunc)
	return GetCodegenMembers(self, g_Classes[self.layer], skip_xdeffunc, self:GatherLayerProperties())
end

function XDefLayer:GenerateBodyCode(code, indent, ids, parent_id, parent_action, first_result)
	AppendComment(code, indent, self.__comment)
	local layer = g_Classes[self.layer]
	if not layer then return end
	code:append(indent)
	local id = "parent"
	local has_children
	for _, value in ipairs(self) do
		if not IsKindOf(value, "XDefFunc") then
			has_children = true
			break
		end
	end
	if has_children then
		id = GenerateUniqueId(ids, self.layer)
		code:append("local ", id," = ")
	end
	code:append("XOpenLayer:new({\n")
	local members_indent = indent .. "\t"
	code:append(members_indent, "Layer = \"", self.layer, "\",\n")
	if #self.layer_id > 0 then
		code:append(members_indent, "LayerId = \"", self.layer_id, "\",\n")
	end
	if #self.mode > 0 then
		code:append(members_indent, "Mode = \"", self.mode, "\",\n")
	end
	local members = self:GetCodegenMembers("skip_xdeffunc")
	if #members > 0 then
		code:append(members_indent, "layer_args = {\n")
		GenerateMembersCode(self, code, members_indent .. "\t", members, nil, parent_id, parent_action)
		code:append(members_indent, "},\n")
	end
	local xdeffunc_members = GetCodegenMembers(self, empty_table, not "skip_xdeffunc", empty_table)
	GenerateMembersCode(self, code, members_indent, xdeffunc_members, nil, parent_id, parent_action)
	code:append(indent, "}, ", parent_id,", context)\n")
	local indent_start = indent
	if has_children then
		code:append(indent, "do\n")
		indent = indent .. "\t"
	end
	self:GenerateChildrenCode(code, indent, ids, id, parent_action, first_result)
	GenerateEndCode(code, indent, indent_start)
end

DefineClass.XDefAction = {
	__parents = { "XDefSubItem", "XAction" },
	properties = {
		{ category = "Def", id = "__condition", name = "Condition", editor = "expression", params = "parent, context", },
		{ category = "Def", id = "replace_matching_id", name = "Replace matching Id", editor = "bool", default = false, },

		{ category = "Action", id = "InheritedActionModes", editor = "text", default = "", read_only = true, help = "ActionModes inherited from parent if ActionMode is empty", dont_save = true },
	},
	TreeView = Untranslated("<EditorIcon('CommonAssets/UI/XWindow/Action')>Action <color 128 128 128><ActionId> <color 200 128 128><ActionShortcut> <color 200 200 128><ActionShortcut2> <color 64 164 164><ActionGamepad><color 0 128 0><__comment>"),
	EditorName = "Action",
	preview_important_props = sync_set("ActionIcon"),
	preview_ignore_props = sync_set("__comment", "ActionId", "ActionShortcut", "ActionShortcut2", "ActionGamepad"),
}

function XDefAction.__condition(parent, context)
	return true
end

function XDefAction:GetNonDefaultValuesText(code, concise)
	TryAppendPropPreview(code, self, "ActionMode")
	TryAppendInlineFuncPropPreview(code, self, "__condition")
	return XDefSubItem.GetNonDefaultValuesText(self, code, concise)
end

function XDefAction:GetProperty(id)
	if id == "InheritedActionModes" then
		local parent = GetParentTableOfKindNoCheck(self, "XDefAction")
		return parent and parent.ActionMode or ""
	end
	return XAction.GetProperty(self, id)
end

function XDefAction:GetCodegenMembers(skip_xdeffunc)
	return GetCodegenMembers(self, XAction, skip_xdeffunc)
end

local function GenerateUniqueActionId(self, ids)
	local id = self.ActionId
	if #id == 0 then
		id = IsT(self.ActionName) and TDevModeGetEnglishText(self.ActionName, "deep", "no_assert") or self.ActionName
	end
	if #id == 0 then
		id = "action"
	end
	return GenerateUniqueId(ids, id)
end

local function HasSubItems(self, ...)
	for i = 1, #self do
		if IsKindOfClasses(self[i], ...) or HasSubItems(self[i], ...) then
			return true
		end
	end
end

function XDefAction:GenerateCode(code, indent, ids, parent_id, parent_action, first_result)
	local indent_start = indent
	indent = GenerateConditionExpressionCode(self, code, indent, "local", parent_id)
	AppendComment(code, indent, self.__comment)
	local members = self:GetCodegenMembers()
	local has_subitems = HasSubItems(self, "XDefAction", "XDefWindow", "XDefGroup")
	local has_id = first_result or has_subitems
	local current_action = has_id and GenerateUniqueActionId(self, ids) or nil
	code:append(indent)
	if has_id then
		code:append("local " .. current_action .. " = ")
	end
	code:append("XAction:new(")
	if #members == 0 then
		code:append("nil")
	else
		code:append("{\n")
		GenerateMembersCode(self, code, indent .. "\t", members, nil, parent_id, parent_action)
		code:append(indent, "}")
	end
	code:append(", ", parent_id,", context", self.replace_matching_id and ", true" or "", ")\n")
	if first_result then
		code:append(indent, "child = child or ", current_action, "\n")
	end
	local children_indent = indent
	if #self > 1 or has_subitems then
		code:append(indent, "do\n")
		children_indent = indent .. "\t"
		if has_subitems then
			code:append(children_indent, "local context = SubContext(context, { __action = ", current_action, " })\n")
		end
	end
	self:GenerateChildrenCode(code, children_indent, ids, parent_id, has_subitems and current_action)
	GenerateEndCode(code, children_indent, indent_start)
end

function XDefAction:OnEditorSetProperty(prop_id, old_value, ged)
	return XAction.OnXDefSetProperty(self, prop_id, old_value, ged)
end

function XDefAction:GetWarning()
	local preset = GetParentTableOfKind(self, "XDef")
	if preset.RequireActionSortKeys and self.ActionId ~= "" and self.ActionSortKey == "" then
		return "Sort keys are required for all Actions within this XDef."
	end
end

function XDefAction:OnEditorNew(parent, ged, is_paste)
	if is_paste then
		self:SetActionSortKey("") -- don't allow duplicated sort keys
	end
end

DefineClass.XDefCode = {
	__parents = { "XDefSubItem" },
	properties = {
		{ category = "Def", id = "__run", name = "Run", editor = "func", params = "parent, context", lines = 2, max_lines = 40 },
	},
	TreeView = Untranslated("<EditorIcon('CommonAssets/UI/XWindow/Code')>Code <color 0 128 0><__comment>"),
	ExpandedEditorView = Untranslated("<TreeView><FuncBodyPreviewText>"),
	EditorName = "Code",
	ContainerClass = "", -- disallow children
}

function XDefCode:GetFuncBodyPreviewText()
	if self.__run == XDefCode.__run then
		return ""
	end
	return Untranslated{"\n<func>", func = GetFuncBodyPreviewText(self.__run, "\t")}
end

function XDefCode:GenerateCode(code, indent, ids, parent_id, parent_action)
	if table.get(UncompilableFuncPropsSources, self, "__run") then return end
	AppendComment(code, indent, self.__comment)
	return AppendUIFunctionCode(code, indent, self, "__run", nil, nil, parent_id, false, false)
end

function XDefCode:__run(parent, context)
end

local default_methods = {
	"",
	"OnContextUpdate(context, ...)",
	"OnMouseButtonDown(pos, button)",
	"OnShortcut(shortcut, source, ...)",
	"OnPress()",
	"OnSetRollover(rollover)",
	"SetEnabled(enabled)",
}

-- TODO: XDefFuncs shouldn't be placeable under groups
function XDefKnownFuncsCombo(xdef_func)
	local defaults = { delete = true }
	for _, method in ipairs(default_methods) do
		local name = method:match("(.+)%(")
		if name then defaults[name] = true end
	end

	local methods = {}
	local parent = GetParentTableOfKind(xdef_func, "XDefSubItem")
	local classes
	if IsKindOf(parent, "XDefWindowBase") then
		classes = classes or {}
		classes[#classes + 1] = parent.__class
	elseif IsKindOf(parent, "XDefAction") then
		classes = classes or {}
		classes[#classes + 1] = "XAction"
	end
	for _, class_name in ipairs(classes) do
		local class = g_Classes[class_name]
		while class and class.class ~= "PropertyObject" and class.class ~= "Preset" do
			for k, v in pairs(class) do
				if type(v) == "function" then
					local name, params, body = GetFuncSource(v)
					local sep_idx = name and name:find(":", 1, true)
					if sep_idx then
						name = name:sub(sep_idx + 1)
						if not defaults[name] then
							methods[#methods + 1] = string.format("%s(%s)", name, params:trim_spaces())
						end
					end
				end
			end
			class = getmetatable(class)
		end
	end
	table.sort(methods)
	return #methods == 0 and default_methods or table.imerge(default_methods, {"---"}, methods)
end

DefineClass.XDefFunc = {
	__parents = { "XDefSubItem" },
	properties = {
		{ category = "Def", id = "name", name = "Name", editor = "combo", default = "", items = XDefKnownFuncsCombo,
		validate = function(self, value)
			local sep_idx = type(value) == "string" and value:find("(", 1, true)
			local name = sep_idx and value:sub(1, sep_idx - 1) or value
			if type(value) ~= "string" or not name:match("^[%w_]*$") then
				return "Value must be a valid identifier or a function prototype."
			end
		end, },
		{ category = "Def", id = "params", name = "Params", editor = "text", default = "", },
		{ category = "Def", id = "func", name = "Func", editor = "func", default = false, lines = 1, max_lines = 100,
		params = function (self) return self.params == "" and "self" or "self, " .. self.params end, },
	},
	TreeView = Untranslated("<EditorIcon('CommonAssets/UI/XWindow/Function','')><color 75 105 198>func</color> <name>(<params>) <color 0 128 0><__comment>"),
	ExpandedEditorView = Untranslated("<TreeView><FuncBodyPreviewText>"),
	EditorName = "Func",
	ContainerClass = "", -- disallow children
}

function XDefFunc:GetFuncBodyPreviewText()
	if self.func == XDefCode.func then
		return ""
	end
	return Untranslated{"\n<func>", func = GetFuncBodyPreviewText(self.func, "\t")}
end

function CountNewLines(pstr)
	if not pstr then
		return 0
	end
	local cnt = 0
	local offset, _ = 0
	while offset do
		_, offset = pstr:find_newline(offset)
		cnt = cnt + (offset and 1 or 0)
	end
	return cnt
end

function XDefFunc:GenerateCode(code, indent, class_name)
	if not self.name:match("^[%w_]+$") then return end
	AppendComment(code, indent, self.__comment)
	table.set(XDefFuncSources, self, "func", {
		line = CountNewLines(code) + 1,
		file = CurrentXDefGenerateFileLocation,
		column = #indent + 1,
	})
	if #indent > 0 then
		code:append(indent, self.name, " = ")
		ValueToLuaCode(self.func, #indent, code)
		code:append(",\n")
	else
		code:append("function ", class_name, ":", self.name, "(", self.params, ")\n")
		local _, _, body = GetFuncSourceIndented(self.func, "\t")
		if body ~= "" then
			code:append("\t", body, "\n")
		end
		code:append("end\n\n")
	end
end

function XDefFunc:OnEditorSetProperty(prop_id, old_value, ged)
	local func = self.name
	if prop_id == "name" and func:find("(", 1, true) then
		self.name = func:match("(.+)%(")
		self.params = func:sub(#self.name + 2, -2)
	end
end

-- TODO: make the property readonly in the parent
DefineClass.XDefPropExpression = {
	__parents = { "XDefSubItem" },
	properties = {
		{ category = "Def", id = "id", name = "Id", editor = "combo", default = "", items = function(self)
			-- TODO: blacklist id, save_in, group and the like
			local items = { "" }
			local parent = GetParentTable(self)
			if parent then
				local prop_metas = parent:GetProperties()
				for i = 1, #prop_metas do
					local prop_meta = prop_metas[i]
					if not prop_eval(prop_meta.dont_save, parent, prop_meta) then
						items[#items + 1] = prop_meta.id
					end
				end
			end
			return items
		end, },
		{ category = "Def", id = "expression", name = "Expression", editor = "expression", default = false, lines = 1, max_lines = 100, params = "parent, context", },
	},
	TreeView = Untranslated("<EditorIcon('CommonAssets/UI/XWindow/Function','')><color 75 105 198>prop expression</color> <id> <color 0 128 0><__comment>"),
	ExpandedEditorView = Untranslated("<TreeView><FuncBodyPreviewText>"),
	EditorName = "Prop expression",
	ContainerClass = "", -- disallow children
}

function XDefPropExpression:GetFuncBodyPreviewText()
	if self.expression == XDefPropExpression.expression then
		return ""
	end
	return Untranslated{"\n<func>", func = GetFuncBodyPreviewText(self.expression, "\t")}
end

function XDefPropExpression:GenerateCode(code, indent, _, parent_id, parent_action)
	if not IsIdentifierName(self.id) then return end
	AppendComment(code, indent, self.__comment)
	table.set(XDefFuncSources, self, "expression", {
		line = CountNewLines(code) + 1,
		file = CurrentXDefGenerateFileLocation,
		column = #indent + 1,
	})
	local _, _, body = GetFuncSourceIndented(self.expression, indent)
	body = body ~= "" and body or "nil"
	parent_id = parent_action or parent_id
	local inline = IsUIFunctionInlineable(body)
	local root_expression = indent == "\t" and parent_id == "self" and not parent_action
	if root_expression then
		code:append(indent, "self:Set", self.id, "(")
	else
		code:append(indent, self.id, " = ")
	end
	if inline then
		body = body:gsub("^%s*return%s+", "")
		body = SubstituteUIFunctionParent(body, parent_id)
		code:append(body)
	else
		code:append("(function (parent, context)\n")
		if body ~= "" then
			code:append(indent, "\t", body, "\n")
		end
		code:append(indent, "end)(", parent_id, ", context)")
	end
	if root_expression then
		code:append(")\n")
	else
		code:append(",\n")
	end
end

DefineClass.XDefLocalParam = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "id", name = "Id", editor = "text", default = "", validate = ValidateIdentifier, },
		{ id = "value_func", name = "Value", editor = "expression", params = "parent, context", },
		{ id = "validate", name = "Validate", editor = "expression", params = function (self)
			return IsIdentifierName(self.id) and self.id or "param"
		end, },
	},
	EditorView = Untranslated("<id><ValueFormat>"),
}

function XDefLocalParam:value_func(parent, context)
end

function XDefLocalParam:validate(param)
	return true
end

function XDefLocalParam:GetValueFormat()
	local formatted_body, _, body = GetFuncBodyPreviewText(self.value_func)
	if formatted_body == "" then
		return " = nil"
	end
	if body:find("^%s*return") then
		return " = " .. formatted_body
	else
		return " =\n" .. formatted_body
	end
end

function XDefLocalParam:GetError()
	if #self.id > 0 and not IsIdentifierName(self.id) then
		return self.id .. " is not a valid identifier"
	end
end


local function GetParamsWithLocals(self, params)
	for _, locl in ipairs(self.locals) do
		if IsIdentifierName(locl.id) then
			params = params .. ", " .. locl.id
		end
	end
	return params
end

local function params_with_locals(params)
	return function(self)
		return GetParamsWithLocals(self, params)
	end
end

local function AppendLocalsAndEarlyOut(self, code, indent, parent_id)
	local make_inline_func = self.early_out ~= g_Classes[self.class].early_out
	if not make_inline_func then
		for _, locl in ipairs(self.locals) do
			if IsIdentifierName(locl.id) then
				make_inline_func = locl.validate ~= XDefLocalParam.validate
				if make_inline_func then
					break
				end
			end
		end
	end
	local func_idx
	if make_inline_func then
		inline_func_cnt = inline_func_cnt + 1
		func_idx = inline_func_cnt
		code:append(indent, "funcs[", func_idx, "] = funcs[", func_idx, "] or function(parent, context", ")\n")
		parent_id = "parent"
		indent = indent .. "\t"
	end
	for _, locl in ipairs(self.locals) do
		if IsIdentifierName(locl.id) then
			AppendUIFunctionCode(code, indent, locl, "value_func", locl.id, "local", parent_id, true, true)
			if make_inline_func then
				local validate_id = "is_" .. locl.id .. "_valid"
				GenerateConditionExpressionCode(locl, code, indent, not "local", parent_id, locl.id, "validate", validate_id)
			end
		end
	end 
	if make_inline_func then
		local early_out_params = GetParamsWithLocals(self, "parent, context")
		if AppendUIFunctionCode(code, indent, self, "early_out", "early_out", "local", parent_id, true, true, nil, nil, early_out_params) then
			code:append(indent, "if early_out then return end\n")
		end
	end
	return func_idx, indent, parent_id
end

DefineClass.XDefForEach = {
	__parents = { "XDefSubItem" },
	properties = {
		{ category = "Def", id = "locals", name = "Locals", editor = "nested_list", default = {}, base_class = "XDefLocalParam", },
		{ category = "Def", id = "array", name = "Array", editor = "expression", params = params_with_locals("parent, context"), },
		{ category = "Def", id = "early_out", name = "Early out", editor = "expression", params = params_with_locals("parent, context"), },
		{ category = "Def", id = "map", name = "Map array index", editor = "expression", params = params_with_locals("parent, context, array, i"), help = "map(parent, context, array, i) - maps index to an item\nBy default returns array and array[i]", },
		{ category = "Def", id = "__condition", name = "Condition", editor = "expression", params = params_with_locals("parent, context, item, i"), help = "condition(parent, context, item, i) - returns whether the item should be processed\nBy default returns true", },
		{ category = "Def", id = "unique", name = "Unique items only", editor = "bool", default = false, },
		{ category = "Def", id = "item_in_context", name = "Store item in context field", editor = "text", default = "", },
		{ category = "Def", id = "__context", name = "Context", editor = "expression", params = params_with_locals("parent, context, item, i, n"), },
		{ category = "Def", id = "run_before", name = "Run before", editor = "func", params = params_with_locals("parent, context, item, i, n, last"), },
		{ category = "Def", id = "run_after", name = "Run after", editor = "func", params = params_with_locals("child, context, item, i, n, last"), },
	},
	TreeView = Untranslated("<EditorIcon('CommonAssets/UI/XWindow/Loop')>For each <color 0 128 0><__comment>"),
	EditorView = Untranslated("<TreeView>"),
	EditorName = "For each",
	preview_ignore_props = sync_set("__comment", "locals", "group", "break_on_first"),
}

function XDefForEach.array(parent, context)
	return context
end

function XDefForEach.early_out(parent, context)
end

function XDefForEach.map(parent, context, array, i)
	return array and array[i]
end

function XDefForEach.__condition(parent, context, item, i)
	return true
end

function XDefForEach.run_before(parent, context, item, i, n, last)
end

function XDefForEach.run_after(child, context, item, i, n, last)
end

function XDefForEach.__context(child, context, item, i, n)
	return context
end

function XDefForEach:GenerateCode(code, indent, ids, parent_id, parent_action)
	AppendComment(code, indent, self.__comment)
	local parent_id_orig, indent_start, func_idx = parent_id, indent
	func_idx, indent, parent_id = AppendLocalsAndEarlyOut(self, code, indent, parent_id)
	local array_params = GetParamsWithLocals(self, "parent, context")
	if not AppendUIFunctionCode(code, indent, self, "array", "array, first, last, step", "local", parent_id, true, true, nil, nil, array_params) then
		code:append(indent, "local array, first, last, step = context\n")
	end
	if func_idx then
		code:append(indent, "if type(array) ~= \"table\" then return end\n")
	else
		code:append(indent, "if type(array) == \"table\" then\n")
		indent = indent .. "\t"
	end
	code:append(indent, "local n = 1\n")
	if self.unique then
		code:append(indent, "local seen = {}\n")
	end
	code:append(indent, "last = last or #array\n")
	code:append(indent, "for i = first or 1, last, step or 1 do\n")
	indent = indent .. "\t"
	local map_params = GetParamsWithLocals(self, "parent, context, array, i")
	if not AppendUIFunctionCode(code, indent, self, "map", "item", "local", parent_id, true, true, nil, nil, map_params) then
		code:append(indent, "local item = array[i]\n")
	end
	local continue_id
	if self.unique then
		continue_id = GenerateUniqueId(ids, "continue")
		code:append(indent, "if seen and seen[item] then\n")
		code:append(indent, "\tgoto ", continue_id, "\n")
		code:append(indent, "end\n")
	end
	local condition_params = GetParamsWithLocals(self, "parent, context, item, i")
	local appended = AppendUIFunctionCode(code, indent, self, "__condition", "cond", "local", parent_id, true, true, "if not ", " then", condition_params)
	if appended then
		if appended ~= "func" then
			code:append(indent, "if not cond then\n")
		end
		continue_id = continue_id or GenerateUniqueId(ids, "continue")
		code:append(indent, "\tgoto ", continue_id, "\n")
		code:append(indent, "end\n")
	end
	if self.unique then
		code:append(indent, "if seen then seen[item] = true end\n")
	end
	local has_item_in_context = self.item_in_context ~= ""
	if has_item_in_context then
		code:append(indent, "local context = SubContext(context, {", self.item_in_context," = item})\n")
	end
	local context_params = GetParamsWithLocals(self, "parent, context, item, i, n")
	AppendUIFunctionCode(code, indent, self, "__context", "context", not has_item_in_context, parent_id, true, true, nil, nil, context_params)
	local run_before_params = GetParamsWithLocals(self, "parent, context, item, i, n")
	AppendUIFunctionCode(code, indent, self, "run_before", nil, nil, parent_id, nil, nil, nil, nil, run_before_params)
	if #self > 0 then
		code:append(indent, "local child\n")
		code:append(indent, "do\n")
		self:GenerateChildrenCode(code, indent .. "\t", ids, parent_id, parent_action, "child")
		code:append(indent, "end\n")
		local run_after_params = GetParamsWithLocals(self, "child, context, item, i, n, last")
		AppendUIFunctionCode(code, indent, self, "run_after", nil, nil, parent_id, nil, nil, nil, nil, run_after_params)
	end
	code:append(indent, "n = n + 1\n")
	if continue_id then
		code:append(indent, "::", continue_id, "::\n")
	end
	GenerateEndCode(code, indent, indent_start)
	if func_idx then
		code:append(indent_start, "funcs[", func_idx, "](", parent_id_orig, ", context", ")\n")
	end
end

function XDefForEach:GetNonDefaultValuesText(code, concise)
	if not concise then
		for _, locl in ipairs(self.locals) do
			if IsIdentifierName(locl.id) then
				AppendPropName(code, nil, locl.id)
				local formatted_body, _, body = GetFuncBodyPreviewText(locl.value_func)
				if formatted_body == "" then
					code:append("nil")
				elseif body:find("^%s*return") then
					code:append(formatted_body)
				else
					formatted_body = formatted_body:gsub("\n", "\n\t")
					code:append("function (parent, context)\n\t", formatted_body)
				end
			end
		end
	end
	return XDefSubItem.GetNonDefaultValuesText(self, code, concise)
end

DefineClass.XDefForEachAction = {
	__parents = { "XDefSubItem" },
	properties = {
		{ category = "Def", id = "menubar", name = "Menubar", editor = "text", default = "", },
		{ category = "Def", id = "toolbar", name = "Toolbar", editor = "text", default = "", },
		{ category = "Def", id = "__condition", name = "Condition", editor = "expression", params = "parent, context, action, i", help = "condition(parent, context, action, i) - returns whether the action should be processed\nBy default returns true", },
		{ category = "Def", id = "__context", name = "Context", editor = "expression", params = "parent, context, action, n", },
		{ category = "Def", id = "run_after", name = "Run after", editor = "func", params = "child, context, action, n", },
	},
	TreeView = Untranslated("<EditorIcon('CommonAssets/UI/XWindow/Loop')>For each action <toolbar><menubar> <color 0 128 0><__comment>"),
	EditorView = Untranslated("<TreeView>"),
	EditorName = "For each action",
	preview_ignore_props = sync_set("__comment", "menubar", "toolbar"),
}

function XDefForEachAction.__condition(parent, context, action, i)
	return true
end

function XDefForEachAction.__context(parent, context, action, n)
	return context
end

function XDefForEachAction.run_after(child, context, action, n)
end

function XDefForEachAction:GenerateCode(code, indent, ids, parent_id, parent_action)
	AppendComment(code, indent, self.__comment)
	code:append(indent, "local host = GetActionsHost(", parent_id, ", true)\n")
	code:append(indent, "local actions = host and host:GetActions()\n")
	code:append(indent, "local action_cnt = #actions\n")
	code:append(indent, "if action_cnt > 0 then\n")
	local indent_start = indent
	indent = indent .. "\t"
	code:append(indent, "local n = 1\n")
	code:append(indent, "for i = 1, action_cnt do\n")
	indent = indent .. "\t"
	code:append(indent, "local action = actions[i]\n")
	code:append(indent, "if ")
	local cond_indent
	if self.toolbar ~= "" then
		code:append("\"", self.toolbar,"\" ~= action.ActionToolbar\n")
		cond_indent = true
	end
	if self.menubar ~= "" then
		if cond_indent then
			code:append(indent, "\tor ")
		end
		code:append("\"", self.menubar,"\" ~= action.ActionMenubar\n")
		cond_indent = true
	end
	if cond_indent then
		code:append(indent, "\tor ")
	end
	code:append("not host:FilterAction(action) then\n")
	local continue_id = GenerateUniqueId(ids, "continue")
	code:append(indent, "\tgoto ", continue_id,"\n")
	code:append(indent, "end\n")
	local appended = AppendUIFunctionCode(code, indent, self, "__condition", "cond", "local", parent_id, true, true, "if not ", " then", "parent, context, action, i")
	if appended then
		if appended ~= "func" then
			code:append(indent, "if not cond then\n")
		end
		continue_id = continue_id or GenerateUniqueId(ids, "continue")
		code:append(indent, "\tgoto ", continue_id, "\n")
		code:append(indent, "end\n")
	end
	AppendUIFunctionCode(code, indent, self, "__context", "context", "local", parent_id, true, true, nil, nil, "parent, context, action, n")
	if #self > 0 then
		code:append(indent, "local child\n")
		code:append(indent, "do\n")
		self:GenerateChildrenCode(code, indent .. "\t", ids, parent_id, parent_action, "child")
		code:append(indent, "end\n")
		AppendUIFunctionCode(code, indent, self, "run_after", nil, nil, parent_id, nil, nil, nil, nil, "child, context, action, n")
	end
	code:append(indent, "n = n + 1\n")
	code:append(indent, "::", continue_id, "::\n")
	GenerateEndCode(code, indent, indent_start)
end

DefineClass.XDefForEachInGroup = {
	__parents = { "XDefSubItem" },
	properties = {
		{ category = "Def", id = "locals", name = "Locals", editor = "nested_list", default = {}, base_class = "XDefLocalParam", },
		{ category = "Def", id = "group", name = "Group", editor = "choice", default = "Default", 
		items = function() return PresetGroupsCombo("XDef") end, },
		{ category = "Def", id = "break_on_first", name = "Break on first", editor = "bool", default = false, },
		{ category = "Def", id = "early_out", name = "Early out", editor = "expression", params = params_with_locals("parent, context"), },
		{ category = "Def", id = "__condition", name = "Condition", editor = "expression", params = params_with_locals("parent, context, def_preset, i"), help = "condition(parent, context, def_preset, i) - returns whether the def should be processed\nBy default returns true", },
		{ category = "Def", id = "item_in_context", name = "Store item in context field", editor = "text", default = "", },
		{ category = "Def", id = "__context", name = "Context", editor = "expression", params = params_with_locals("parent, context, def_preset, n"), },
		{ category = "Def", id = "run_after", name = "Run after", editor = "func", params = params_with_locals("def, context, n"), },
	},
	TreeView = Untranslated("<EditorIcon('CommonAssets/UI/XWindow/Loop')><EditorName><opt(group,' <color 128 128 128>','')><color 0 128 0><__comment>"),
	EditorView = Untranslated("<TreeView>"),
	EditorName = "For each in group",
	preview_ignore_props = sync_set("__comment", "locals", "group", "break_on_first"),
	GetNonDefaultValuesText = XDefForEach.GetNonDefaultValuesText,
}

function XDefForEachInGroup:GetEditorName()
	return self.break_on_first and "First in group" or "For each in group"
end

function XDefForEachInGroup.early_out(parent, context)
end

function XDefForEachInGroup.__condition(parent, context, def_preset, i)
	return true
end

function XDefForEachInGroup.run_after(def, context, n)
end

function XDefForEachInGroup.__context(parent, context, def_preset, n)
	return context
end

function XDefForEachInGroup:GenerateCode(code, indent, ids, parent_id, parent_action, first_result)
	AppendComment(code, indent, self.__comment)
	local parent_id_orig, indent_start, func_idx = parent_id, indent
	func_idx, indent, parent_id = AppendLocalsAndEarlyOut(self, code, indent, parent_id)
	local has_n = self.__context ~= XDefForEachInGroup.__context or self.run_after ~= XDefForEachInGroup.run_after
	if has_n then
		code:append(indent, "local n = 1\n")
	end
	code:append(indent, "for i, def_preset in ipairs(Presets.XDef[\"", self.group, "\"]) do\n")
	indent = indent .. "\t"
	local continue_id = GenerateUniqueId(ids, "continue")
	local condition_params = GetParamsWithLocals(self, "parent, context, def_preset, i")
	local appended = AppendUIFunctionCode(code, indent, self, "__condition", "cond", "local", parent_id, true, true, "if not ", " then", condition_params)
	if appended then
		if appended ~= "func" then
			code:append(indent, "if not cond then\n")
		end
		code:append(indent, "\tgoto ", continue_id, "\n")
		code:append(indent, "end\n")
	end
	code:append(indent, "local def_class = g_Classes[def_preset.id]\n")
	code:append(indent, "if not def_class then\n")
	code:append(indent, "\tgoto ", continue_id, "\n")
	code:append(indent, "end\n")
	local has_item_in_context = self.item_in_context ~= ""
	if has_item_in_context then
		code:append(indent, "local context = SubContext(context, {", self.item_in_context," = item})\n")
	end
	local context_params = GetParamsWithLocals(self, "parent, context, def_preset, n")
	AppendUIFunctionCode(code, indent, self, "__context", "context", not has_item_in_context, parent_id, true, true, nil, nil, context_params)
	local args, func_indent
	for i = 1, #self do
		if IsKindOf(self[i], "XDefFunc") then
			if not args then
				code:append(indent, "local args = {\n")
				args = true
			end
			func_indent = func_indent or (indent .. "\t")
			self[i]:GenerateCode(code, func_indent)
		end
	end
	if args then
		code:append(indent, "}\n")
	end
	code:append(indent, "local ok, def = procall(def_class.new, def_class, ", args and "args" or "nil", ", ", parent_id, ", context)\n")
	if self.break_on_first or self.run_after ~= XDefForEachInGroup.run_after or first_result then
		code:append(indent, "if not ok or not def then\n")
		code:append(indent, "\tgoto ", continue_id, "\n")
		code:append(indent, "end\n")
	end
	if first_result then
		code:append(indent, "child = child or def\n")
	end
	self:GenerateChildrenCode(code, indent, ids, "def", parent_action)
	local run_after_params = GetParamsWithLocals(self, "def, context, n")
	AppendUIFunctionCode(code, indent, self, "run_after", nil, nil, parent_id, nil, nil, nil, nil, run_after_params)
	if self.break_on_first then
		code:append(indent, "break\n")
	elseif has_n then
		code:append(indent, "n = n + 1\n")
	end
	if continue_id then
		code:append(indent, "::", continue_id, "::\n")
		ids[continue_id] = nil
	end
	GenerateEndCode(code, indent, indent_start)
	if func_idx then
		code:append(indent_start, "funcs[", func_idx, "](", parent_id_orig, ", context", ")\n")
	end
end

function XDefForEachInGroup:GetError()
	if not Presets.XDef[self.group] then
		return "There is no XDef group " .. self.group
	end
end

-----

DefineClass.XContentTemplate = {
	__parents = { "XActionsHost" },
	properties = {
		{ category = "Interaction", id = "RespawnOnContext", name = "Respawn on context update", editor = "bool", default = true, },
		{ category = "Interaction", id = "RespawnOnDialogMode", name = "Respawn on mode change", editor = "bool", default = true, },
		{ category = "Interaction", id = "RespawnExpression", name = "Respawn on expression change", editor = "expression", default = empty_func, params = "self, context", 
			dont_save = function(self) return self.RespawnOnContext end },
	},
	EditorIcon = "CommonAssets/UI/XWindow/XContentTemplate.png",
	IdNode = true,
	HostInParent = true,
	xtemplate = false,
	respawn_value = false,
	request_respawn = false,
	SpawnChildWindows = empty_func,
}

function XContentTemplate:Init(parent, context, xtemplate)
	self.xtemplate = xtemplate
	self.respawn_value = self:RespawnExpression(context)
	self:RequestRespawn()
end

function XContentTemplate:RequestRespawn()
	self.request_respawn = true
	self:InvalidateMeasure()
end

function XContentTemplate:OnContextUpdate(context, ...)
	if self.RespawnOnContext then
		if self.window_state == "open" then
			self:RequestRespawn()
		end
	else
		local respawn_value = self:RespawnExpression(context)
		if rawget(self, "respawn_value") ~= respawn_value then
			self.respawn_value = respawn_value
			if self.window_state == "open" then
				self:RequestRespawn()
			end
		end
	end
end

function XContentTemplate:OnDialogModeChange(mode, dialog)
	if self.RespawnOnDialogMode then
		self:RequestRespawn()
	end
end

function XContentTemplate:Measure(max_width, max_height)
	if self.request_respawn then
		self:RespawnContent()
	end
	return XActionsHost.Measure(self, max_width, max_height)
end

function XContentTemplate:RecreateRollover(focus_order, gamepad_rollover, mouse_rollover)
	local focus = self:GetRelativeFocus(focus_order, "nearest")
	if focus then
		focus:SetFocus()
	end
	if focus and gamepad_rollover then
		XCreateRolloverWindow(focus, true, true)
	elseif mouse_rollover then
		local win = XGetRolloverControl()
		if win and win:IsWithin(self) then
			XCreateRolloverWindow(win, false, true)
		end
	end
end

function XContentTemplate:RespawnContent()
	local xtemplate = self.xtemplate

	local desktop = self.desktop
	local focus = desktop.keyboard_focus
	local focus_order = focus and focus:IsWithin(self) and focus:GetFocusOrder()
	local gamepad_rollover = RolloverControl and RolloverControl == focus and RolloverGamepad
	local mouse_rollover = RolloverControl and RolloverControl == desktop.last_mouse_target and RolloverControl:IsWithin(self)
	self:DeleteChildren()
	self:ClearActions()
	if xtemplate then
		xtemplate:EvalChildren(self, self.context)
	else
		self:SpawnChildWindows(self.context)
	end
	for _, win in ipairs(self) do
		win:Open()
	end
	self:InvalidateMeasure()
	self:InvalidateLayout()
	local host = GetActionsHost(self, true)
	if not host or host == self then
		self:ResolveRelativeFocusOrder()
	elseif host and not host:GetThread("resolve_focus") then
		host:CreateThread("resolve_focus", host.ResolveRelativeFocusOrder, host)
	end
	self:DeleteThread("rollover")
	if xtemplate then
		self:CreateThread("rollover", function(self, focus_order, gamepad_rollover, mouse_rollover)
			local focus = self:GetRelativeFocus(focus_order, "nearest")
			if focus then
				focus:SetFocus()
			end
			if focus and gamepad_rollover then
				XCreateRolloverWindow(focus, true, true)
			elseif mouse_rollover then
				local win = XGetRolloverControl()
				if win and win:IsWithin(self) then
					XCreateRolloverWindow(win, false, true)
				end
			end
		end, self, focus_order, gamepad_rollover, mouse_rollover)		
	else
		self:CreateThread("rollover", self.RecreateRollover, self, focus_order, gamepad_rollover, mouse_rollover)
	end
	Msg("XWindowRecreated", self)
	self.request_respawn = nil
end

----- XContentScrollArea

DefineClass.XContentScrollArea = {
	__parents = { "XScrollArea", "XContentTemplate" },
	EditorIcon = XContentTemplate.EditorIcon,
}

function XContentScrollArea:Measure(max_width, max_height)
	if self.request_respawn then
		self:RespawnContent()
	end
	return XScrollArea.Measure(self, max_width, max_height)
end

----- XContentTList

DefineClass.XContentList = {
	__parents = { "XList", "XContentTemplate" },
	MouseScroll = false,
	properties = {
		{ category = "General", id = "KeepSelectionOnRespawn", editor = "bool", default = false },
	},
	EditorIcon = XContentTemplate.EditorIcon,
}

function XContentList:OnShortcut(shortcut, source, ...)
	if XList.OnShortcut(self, shortcut, source, ...) == "break" then
		return "break"
	end
	return XActionsHost.OnShortcut(self, shortcut, source, ...)
end

function XContentList:Open(...)
	self:GenerateItemHashTable()
	XContentTemplate.Open(self, ...)
	self:CreateThread("SetInitialSelection", self.SetInitialSelection, self)
end

function XContentList:Measure(max_width, max_height)
	if self.request_respawn then
		self:RespawnContent()
	end
	return XList.Measure(self, max_width, max_height)
end

function XContentList:RespawnContent()
	local last_selection
	if self.KeepSelectionOnRespawn and next(self.selection) then
		last_selection = self.selection[1]
	end
	XContentTemplate.RespawnContent(self)
	self:GenerateItemHashTable()
	self:DeleteThread("SetInitialSelection")
	self:CreateThread("SetInitialSelection", self.SetInitialSelection, self, last_selection)
end

function CreateXDefFromXTemplate(xtemplate_id)
	local xtemplate = type(xtemplate_id) ~= "string" and xtemplate_id or XTemplates[xtemplate_id] 
	if not xtemplate then return end
	if XDefs[xtemplate.id] then
		print("XDef", xtemplate.id, "already exists")
	end
	local ged = FindGedApp(XDef.GedEditor, XDef.PresetClass)
	if not ged then return end
	local xdef_root = ged:ResolveObj("root")
	local path = GedOpNewPreset(ged, xdef_root, nil, "XDef")
	local function ObjFromPath(path, root)
		local obj = root
		for i = 1, #path do
			obj = obj[path[i]]
		end
		return obj
	end
	local xdef = ObjFromPath(path, xdef_root)
	local function SetProp(obj, id, value)
		if type(value) == "function" then
			local _, _, body = GetFuncSourceIndented(value)
			value = body
		end
		local prop_meta = obj:GetPropertyMetadata(id)
		if prop_meta then
			value = GedToGameValue(value, prop_meta, obj)
			obj:SetProperty(id, value)
			--GedSetProperty(ged, obj, id, value)
		end
	end
	for _, id in ipairs({ "Id", "SaveIn", "Group", "SortKey", "Parameters", "Comment", "RequireActionSortKeys" }) do
		SetProp(xdef, id, xtemplate:GetProperty(id))
	end
	if xtemplate.__content ~= XTemplate.__content then
		SetProp(xdef, "__content", xtemplate:GetProperty("__content"))
	end

	local copy_funcs = {}

	function copy_funcs.CopyXDefWindowProps(xtemplatewindow, xdefwindow)
		if #xtemplatewindow.__class > 0 then
			local __class = xtemplatewindow.__class == "XContentWindow" and "XContentTemplate" or xtemplatewindow.__class
			SetProp(xdefwindow, "__class", __class)
		elseif #xtemplatewindow.__template > 0 then
			SetProp(xdefwindow, "__class", xtemplatewindow.__template)
		end
		for key, value in sorted_pairs(xtemplatewindow) do
			if key == "comment" then
				SetProp(xdefwindow, "__comment", value)
			elseif key == "__class" then
				--
			elseif key == "__template" then
				--
			elseif type(key) == "string" then
				SetProp(xdefwindow, key, value)
			end
		end
	end
	
	function copy_funcs.CopyXDefCodeProps(xtemplatecode, xdefcode)
		for key, value in sorted_pairs(xtemplatecode) do
			if key == "comment" then
				SetProp(xdefcode, "__comment", value)
			elseif key == "run" then
				SetProp(xdefcode, "__run", value)
			end
		end
	end

	function copy_funcs.CopyXDefFuncProps(xtemplatefunc, xdeffunc)
		SetProp(xdeffunc, "__comment", xtemplatefunc:GetProperty("comment"))
		local func = rawget(xtemplatefunc, "func")
		if func then
			local _, params, body = GetFuncSourceIndented(func)
			SetProp(xdeffunc, "name", ParseFuncDecl(xtemplatefunc.name))
			SetProp(xdeffunc, "params", params:gsub("^self,?%s*", ""))
			SetProp(xdeffunc, "func", body)
		end
	end

	local function CopyXDefSubItemProps(xtemplateelement, xdefsubitem)
		for key, value in sorted_pairs(xtemplateelement) do
			if key == "comment" then
				SetProp(xdefsubitem, "__comment", value)
			elseif type(key) == "string" then
				SetProp(xdefsubitem, key, value)
			end
		end
	end

	function copy_funcs.CopyXDefLayerProps(xtemplatelayer, xdeflayer)
		if #xtemplatelayer.layer > 0 then
			SetProp(xdeflayer, "layer", xtemplatelayer.layer)
		end
		for key, value in sorted_pairs(xtemplatelayer) do
			if key == "comment" then
				SetProp(xdeflayer, "__comment", value)
			elseif key == "layer" then
				--
			elseif type(key) == "string" then
				SetProp(xdeflayer, key, value)
			end
		end
	end

	function copy_funcs.CopyXDefActionProps(...)
		return CopyXDefSubItemProps(...)
	end

	function copy_funcs.CopyXDefModeProps(...)
		return CopyXDefSubItemProps(...)
	end

	function copy_funcs.CopyXDefGroupProps(...)
		return CopyXDefSubItemProps(...)
	end

	function copy_funcs.CopyPropertyDefProps(...)
		return CopyXDefSubItemProps(...)
	end

	function copy_funcs.CopyXDefForEachProps(xtemplateforeach, xdefforeach)
		for key, value in sorted_pairs(xtemplateforeach) do
			if key == "comment" then
				SetProp(xdefforeach, "__comment", value)
			elseif key == "condition" then
				SetProp(xdefforeach, "__condition", value)
			elseif key == "run_after" then
				local _, _, body = GetFuncSourceIndented(value)
				SetProp(xdefforeach, "run_after", body)
			elseif type(key) == "string" then
				SetProp(xdefforeach, key, value)
			end
		end
	end

	local function CreateXDefSubItemFromXTemplateElement(path_from, path_to)
		local xtemplate_element = ObjFromPath(path_from, xtemplate)
		if not xtemplate_element then return end
		local xdef_subitem_class
		local is_prop_def
		if xtemplate_element.class == "XTemplateTemplate" then
			if XDefs[xtemplate_element.__template] then
				xdef_subitem_class = "XDefWindow"
			else
				print("XTemplateTemplate in", xtemplate_id, "for template", xtemplate_element.__template, "has no xdef equivalent")
				return
			end
		elseif xtemplate_element.class == "XTemplateProperty" then 
			local first = string.sub(xtemplate_element.editor, 1, 1)
			local upper =  string.upper(first) .. string.sub(xtemplate_element.editor, 2)
			xdef_subitem_class = "PropertyDef"..upper
			is_prop_def = true
		else
			xdef_subitem_class = xtemplate_element.class:gsub("^XTemplate", "XDef")
		end
		if not g_Classes[xdef_subitem_class] then
			print("class", xdef_subitem_class, "doesn't exist")
			return
		end
		local xdef_subitem = ObjFromPath(path_to, xdef)
		if not xdef_subitem then
			GedOpTreeNewItemInContainer(ged, xdef, path_to, xdef_subitem_class)
			xdef_subitem = ObjFromPath(path_to, xdef)
		end
		local copy_fn_name = "Copy"..xdef_subitem_class.."Props"
		if is_prop_def then copy_fn_name = "CopyPropertyDefProps" end
		local copy_func = copy_funcs[copy_fn_name]
		if type(copy_func) == "function" then
			copy_func(xtemplate_element, xdef_subitem)
		else
			print("can't copy", xdef_subitem_class, "in", xtemplate_id)
			return
		end
		local children_copied = 0
		for i in ipairs(xtemplate_element) do
			local child_path_from = table.copy(path_from)
			local child_path_to = table.copy(path_to)
			child_path_from[#child_path_from + 1] = i
			child_path_to[#child_path_to + 1] = children_copied + 1
			if CreateXDefSubItemFromXTemplateElement(child_path_from, child_path_to) then
				children_copied = children_copied + 1
			end
		end
		return true
	end

	if xtemplate[1].class == "XTemplateWindow" then
		GedSetProperty(ged, xdef, "DefParentClassList", {xtemplate[1].__class})
		CreateXDefSubItemFromXTemplateElement({1}, {1})
	elseif xtemplate[1].class == "XTemplateTemplate" then
		if not XDefs[xtemplate[1].__template] then
			print("xtemplate", xtemplate.id, "has XTemplateTemplate root", xtemplate[1].__template, "which has no corresponding xdef")
			return
		end
		GedSetProperty(ged, xdef, "DefParentClassList", {xtemplate[1].__template})
		CreateXDefSubItemFromXTemplateElement({1}, {1})
	else	
		if IsKindOf(xtemplate[1], "XTemplateProperty") or IsKindOf(xtemplate[1], "XTemplateElement") then
			CreateXDefSubItemFromXTemplateElement({1}, {1,1})
		end
	end
	--GedSetProperty(ged, xdef, "DefParentClassList", {})
	local j = 1
	for i = 2, #xtemplate do
		if IsKindOf(xtemplate[i], "XTemplateProperty") or IsKindOf(xtemplate[i], "XTemplateElement") then
			j = j + 1
			CreateXDefSubItemFromXTemplateElement({j}, {1,j})
		end
	end
				
	print("created xdef", xtemplate_id)
end