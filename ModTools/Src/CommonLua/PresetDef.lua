function PresetClassesCombo(base_class, filter, param1, param2)
	return function (obj)
		return ClassDescendantsList(base_class or "Preset", filter, obj, param1, param2)
	end
end

DefineClass.PresetDef = {
	__parents = { "ClassDef" },
	properties = {
		{ category = "Misc", id = "DefGlobalMap", name = "GlobalMap", editor = "text", default = false, 
			no_edit = function(self) return self:DefIsKindOf("PresetConnection") end,
			validate = function(self, value) return ValidateIdentifier(self, value) end, },
		{ category = "Misc", id = "DefHasGroups", name = "Organize in groups", editor = "bool", default = Preset.HasGroups,
			no_edit = function(self) return self:DefIsKindOf("PresetConnection") end, },
		{ category = "Misc", id = "DefPresetGroupPreset", 
			name = function (self) return self:DefIsKindOf("PresetConnection") and "Connect Presets" or "Groups preset class" end, 
			editor = "choice", default = false, items = PresetClassesCombo(), },
		{ category = "Misc", id = "DefGroupByProperty", name = "Group by property", editor = "combo", default = false, items = FuncResolver("GetDefPropsCombo"),
			no_edit = function(self) return self:DefIsKindOf("PresetConnection") end, },
		{ category = "Misc", id = "DefHasSortKey", name = "Has SortKey", editor = "bool", default = Preset.HasSortKey, },
		{ category = "Misc", id = "DefHasParameters", name = "Has parameters", editor = "bool", default = Preset.HasParameters, },
		{ category = "Misc", id = "DefHasCompanionFile", name = "Has companion file", editor = "bool", default = Preset.HasCompanionFile, },
		{ category = "Misc", id = "DefHasObsolete", name = "Has Obsolete", editor = "bool", default = Preset.HasObsolete, },
		{ category = "Misc", id = "DefNoInstances", name = "No Instances", editor = "bool", default = false, },
		{ category = "Misc", id = "DefSingleFile", name = "Store in single file", editor = "bool", default = Preset.SingleFile, },
		{ category = "Misc", id = "DefPropertyTranslation", name = "Translate property names", editor = "bool", default = Preset.PropertyTranslation, },
		{ category = "Misc", id = "DefPresetClass", name = "Preset base class", editor = "choice", default = false, items = PresetClassesCombo(), },
		{ category = "Misc", id = "DefPersistAsReference", name = "Persist as reference", editor = "bool", default = true, help = "When true preset instances will only be referenced by savegames, if false used preset instance data will be saved."},
		{ category = "Misc", id = "DefRequiresLib", name = "Requires lib", editor = "text", default = false, translate = false, help = "Saved presets won't load unless the lib is present."},
		{ category = "Misc", id = "DefModItem", name = "Define ModItem", editor = "bool", default = false, },
		{ category = "Misc", id = "DefModItemName", name = "ModItem name", editor = "text", default = "", no_edit = function(self) return not self.DefModItem end, },
		{ category = "Misc", id = "DefModItemSubmenu", name = "ModItem submenu", editor = "text", default = "Other", no_edit = function(self) return not self.DefModItem end, },
		{ category = "Editor", id = "DefGedEditor", name = "Editor class", editor = "text", default = Preset.GedEditor, },
		{ category = "Editor", id = "DefEditorName", name = "Editor menu name", editor = "text", default = "", },
		{ category = "Editor", id = "DefEditorShortcut", name = "Editor shortcut", editor = "shortcut", default = Preset.EditorShortcut, },
		{ category = "Editor", id = "DefEditorIcon", name = "Editor icon", editor = "browse", folder = "CommonAssets/", default = Preset.EditorIcon, },
		{ category = "Editor", id = "DefEditorMenubar", name = "Editor menu", editor = "combo", default = "Editors", items = ClassValuesCombo("Preset", "EditorMenubar"), },
		{ category = "Editor", id = "DefEditorMenubarSortKey", name = "Editor SortKey", editor = "text", default = "" },
		{ category = "Editor", id = "DefFilterClass", name = "Filter class", editor = "class", base_class = "GedFilter", default = false, inclusive = true},
		{ category = "Editor", id = "DefSubItemFilterClass", name = "Subitems filter class", editor = "class", base_class = "GedFilter", default = false, inclusive = true},
		{ category = "Editor", id = "DefAltFormat", name = "Alternative format string", editor = "text", default = "", },
		{ category = "Editor", id = "DefEditorCustomActions", name = "Custom editor actions", editor = "nested_list", default = false, base_class = "EditorCustomActionDef", inclusive = true },
		{ category = "Editor", id = "DefTODOItems", name = "TODO items", editor = "string_list", default = false, },
		{ category = "Editor", id = "DefCrossRefPresets", name = "Show references from presets", editor = "string_list", default = false,
			items = PresetClassesList, },
		{ category = "Misc", id = "DefEffectsClass", name = "Modifiers class", editor = "class", default = "inherit", IsKindOf = "ContinuousEffectsPreset" },
		{ category = "Misc", id = "DefAutomaticTagsFromGroups", name = "Automatic tag from group", editor = "bool", default = false, IsKindOf = "PresetWithTags" },
		{ category = "PresetTemplate", id = "DefHasCanRepeat", name = "Has CanRepeat", editor = "bool", default = true, IsKindOf = "PresetTemplate" },
		{ category = "PresetTemplate", id = "DefGenerateParams", name = "Generate params", editor = "text", default = "template", IsKindOf = "PresetTemplate", help = "The first param is always the template itself." },
		{ category = "PresetTemplate", id = "DefTemplateClass", name = "Template class", editor = "choice", default = "PropertyObject", 
			items = function(self) return table.keys2(g_Classes, true, "") end,
			IsKindOf = "PresetTemplateClass", },
		{ category = "CompositeDef", id = "DefObjectBaseClass", name = "Object base class", editor = "class", default = false, IsKindOf = "CompositeDef", },
		{ category = "CompositeDef", id = "DefComponentClass", name = "Component class", editor = "class", default = false, IsKindOf = "CompositeDef", },
	},
	group = "PresetDefs",
	DefParentClassList = { "Preset" },
	GlobalMap = "PresetDefs",
	EditorViewPresetPrefix = "<color 75 105 198>[Preset]</color> ",
}

function PresetDef:GenerateConsts(code)
	self:AppendConst(code, "HasGroups")
	self:AppendConst(code, "PresetGroupPreset", "")
	self:AppendConst(code, "GroupByProperty", "")
	self:AppendConst(code, "HasSortKey")
	self:AppendConst(code, "HasParameters")
	self:AppendConst(code, "HasCompanionFile")
	self:AppendConst(code, "HasObsolete")
	self:AppendConst(code, "SingleFile")
	self:AppendConst(code, "PropertyTranslation")
	self:AppendConst(code, "GlobalMap", "")
	self:AppendConst(code, "PresetClass", "")
	self:AppendConst(code, "PersistAsReference")
	self:AppendConst(code, "RequiresLib", "")
	self:AppendConst(code, "GedEditor")
	self:AppendConst(code, "EditorMenubarName", false, "DefEditorName")
	self:AppendConst(code, "EditorShortcut")
	self:AppendConst(code, "EditorIcon")
	self:AppendConst(code, "EditorMenubar")
	self:AppendConst(code, "EditorMenubarSortKey")
	self:AppendConst(code, "FilterClass", "")
	self:AppendConst(code, "SubItemFilterClass", "")
	self:AppendConst(code, "AltFormat", "")
	self:AppendConst(code, "TODOItems")
	if self.DefGlobalMap ~= "" then
		self:AppendConst(code, "CrossRefPresets")
	end
	self:AppendConst(code, "HasCanRepeat", nil, "DefHasCanRepeat", "PresetTemplate")
	self:AppendConst(code, "GenerateParams", nil, "DefGenerateParams", "PresetTemplate")
	self:AppendConst(code, "TemplateClass", nil, "DefTemplateClass", "PresetTemplateClass")
	self:AppendConst(code, "ObjectBaseClass", false, "DefObjectBaseClass", "CompositeDef")
	self:AppendConst(code, "ComponentClass", false, "DefComponentClass", "CompositeDef")
	self:AppendConst(code, "EffectsClass", "inherit", "DefEffectsClass", "ContinuousEffectsPreset")
	self:AppendConst(code, "AutomaticTagsFromGroups", false, "DefAutomaticTagsFromGroups", "PresetWithTags")
	
	if self.DefEditorCustomActions and #self.DefEditorCustomActions > 0 then
		local result = {}
		for idx, action in ipairs(self.DefEditorCustomActions) do
			if action.Name ~= "" then
				local action_copy = table.raw_copy(action)
				table.insert(result, action_copy)
			end
		end
		code:append("\tEditorCustomActions = ")
		code:appendt(result, "\t")
		code:append(",\n")
	end
	ClassDef.GenerateConsts(self, code)
end

function PresetDef:GenerateMethods(code)
	if self.DefModItem then
		code:appendf('DefineModItemPreset("%s", { EditorName = "%s", EditorSubmenu = "%s" })\n\n', self.id, self.DefModItemName, self.DefModItemSubmenu)
	end
	ClassDef.GenerateMethods(self, code)
end

function PresetDef:GetError()
	if self.DefModItem and (self.DefModItemName or "") == "" then
		return "ModItem name must be specified."
	end
	return ClassDef.GetError(self)
end


----- ClassAsGroupPresetDef

DefineClass.ClassAsGroupPresetDef = {
	__parents = { "PresetDef", },
	properties = {
		{ category = "Preset", id = "GroupPresetClass", name = "Preset group class", editor = "choice", default = false, 
			items = PresetClassesCombo("Preset", function(class_name, class) return class.PresetClass == class_name end), 
			help = "Only Presets with .PresetClass == <class_name> are listed here"},
		{ id = "DefHasGroups", editor = false },
		{ id = "DefGedEditor", editor = false },
		{ id = "DefEditorName", editor = false },
		{ id = "DefEditorShortcut", editor = false },
		{ id = "DefEditorIcon", editor = false },
		{ id = "DefEditorMenubar", editor = false },
		{ id = "DefEditorMenubarSortKey", editor = false },
		{ id = "DefFilterClass", editor = false },
		{ id = "DefSubItemFilterClass", editor = false },
		{ id = "DefEditorCustomActions", editor = false },
		{ id = "DefTODOItems", editor = false },
		{ id = "DefPresetClass", editor = false },
	},
	EditorViewPresetPrefix = Untranslated("<color 75 105 198>[<def(GroupPresetClass,'GroupPreset')>]</color> "),
}

function ClassAsGroupPresetDef:Init()
	self.DefParentClassList = rawget(self, "DefParentClassList") or self.GroupPresetClass and { self.GroupPresetClass } or nil
end

function ClassAsGroupPresetDef:GetDefaultPropertyValue(id, prop_meta)
	if id == "DefParentClassList" then
		return { self.GroupPresetClass }
	end
	return PresetDef.GetDefaultPropertyValue(self, id, prop_meta)
end

function ClassAsGroupPresetDef:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "GroupPresetClass" then
		table.remove_entry(self.DefParentClassList, old_value)
		self.DefParentClassList = rawget(self, "DefParentClassList") or {}
		for _, class_name in ipairs(self.DefParentClassList) do
			local class = g_Classes[class_name]
			if class and class.__ancestors[self.GroupPresetClass] then
				return
			end
		end
		table.insert(self.DefParentClassList, 1, self.GroupPresetClass)
	end
end

function ClassAsGroupPresetDef:GenerateConsts(code)
	PresetDef.GenerateConsts(self, code)
	code:appendf("\tgroup = \"%s\",\n", self.id)
end


----- EditorCustomActionDef

DefineClass.EditorCustomActionDef = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "Name", editor = "text", default = "", },
		{ id = "Rollover", editor = "text", default = "", },
		{ id = "FuncName", editor = "text", default = "", },
		{ id = "IsToggledFuncName", editor = "text", default = "" },
		{ id = "Toolbar", editor = "choice", default = "main", items = { "", "main", "left_panel_status", "middle_panel_bottom", "prop_panel_bottom", } },
		{ id = "Toolbar_help", editor = "help", help = "Buttons in the left panel status bar are only visible when PresetStatusText is not empty.", no_edit = function(self) return self.Toolbar ~= "left_panel_status" end, },
		{ id = "Menubar", editor = "combo", default = "", items = { "", "File", "Edit" }, },
		{ id = "SortKey", editor = "text", default = "", },
		{ id = "Shortcut", editor = "shortcut", default = "", },
		{ id = "Icon", editor = "ui_image", default = "" },
	},
	EditorView = Untranslated("<Name><opt(u(Shortcut),' - ','')>"),
}

function EditorCustomActionDef:GetError()
	if self.Name == "" then
		return "Please specify Name of the action."
	end
	if self.FuncName == "" then
		return "Please specify FuncName to be invoked to do the action."
	end
	if self.Toolbar == "" and self.Menubar == "" then
		return "Both Toolbar and Menubar are empty - the action will not be visible."
	end
end


----- DCLPropertiesDef

local blacklist = {
	ClassDef = true, FXPreset = true, XTemplate = true, AnimMetadata = true,
	SoundPreset = true, SoundTypePreset = true, ReverbDef = true, NoisePreset = true,
}

DefineClass.DLCPropertiesDef = {
	__parents = { "ClassDef" },
	properties = {
		{ id = "SaveIn", name = "Add properties in DLC", editor = "choice", default = "", 
			items = function(obj) return obj:GetPresetSaveLocations() end, },
		{ id = "add_to_preset", name = "In preset class", editor = "class", default = "",
			-- try to list only game-specific presets
			base_class = "Preset", filter = function(name, preset)
				local class = preset.PresetClass or preset.class
				return preset.class == class and next(Presets[class]) and Presets[class][1][1].save_in == "" and not blacklist[class]
			end
		},
		{ id = "DefParentClassList", editor = false, },
		{ id = "DefPropertyTranslation", editor = false, },
		{ id = "DefStoreAsTable", editor = false, },
		{ id = "DefPropertyTabs", editor = false, },
		{ id = "DefUndefineClass", editor = false, },
	},
}

function DLCPropertiesDef:GetObjectClass()
	local preset_class = g_Classes[self.add_to_preset]
	local is_composite = preset_class:IsKindOf("CompositeDef")
	return is_composite and preset_class.ObjectBaseClass or self.add_to_preset, is_composite
end

function DLCPropertiesDef:GeneratePropExtraCode(prop_def)
	local object_class, is_composite = self:GetObjectClass()
	local override_prop = object_class and g_Classes[object_class]:GetPropertyMetadata(prop_def.id)
	assert(not override_prop or override_prop.dlc_override or override_prop.dlc == self.save_in)
	local template_str = is_composite and "template = true, " or ""
	return override_prop and not override_prop.dlc and
		string.format('%sdlc = "%s", maingame_prop_id = "%s", id = "%s%sDLC"', template_str, self.save_in, prop_def.id, prop_def.id, self.save_in) or
		string.format('%sdlc = "%s"', template_str, self.save_in)
end

function DLCPropertiesDef:GenerateGlobalCode(code)
	ClassDef.GenerateGlobalCode(self, code)
	code:appendf('DefineDLCProperties("%s", "%s", "%s", "%s")\n\n',
		self:GetObjectClass(), self.add_to_preset, self.save_in, self.id)
end

local hintColor = RGB(210, 255, 210)
function DLCPropertiesDef:GetError()
	if self.save_in == "" then
		return { "Specify the DLC to add the properties of this class to.", hintColor }
	elseif self.add_to_preset == "" then
		return { "Add the properties to which preset?\n\nIn case of composite objects, specify the CompositDef preset; properties will be added to its ObjectBaseClass.", hintColor }
	end
end
