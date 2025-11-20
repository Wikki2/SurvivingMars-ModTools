DefineClass.CommandDef = {
	__parents = { "Preset" },
	properties = {
		{ id = "Params", name = "Params", editor = "text", default = "", read_only = true, dont_save = true, },
		{ id = "ParamsList", name = "Params", editor = "nested_list", default = false, base_class = "PropMeta" },
		{ id = "Class", editor = "class", default = "", base_class = "CommandObject"},
		{ id = "Description", editor = "text", default = "" },
		{ id = "CommandFunc", editor = "func", default = empty_func, params = function(self) return self:GetParams() end, 
			help = "Optional. If provided SetCommand is called with this function instead of with the preset id." },
	},
	GlobalMap = "CommandDefs",
	EditorMenubarName = "Commands",
	EditorMenubar = "Editors.Engine",
	EditorIcon = "CommonAssets/UI/Icons/message typing.png",
}

function CommandDef:GetParams()
	return PropMetaListAsParams(self.ParamsList)
end


DefineClass.ScriptSetCommandProperties = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "Object", name = "Object", editor = "nested_obj", base_class = "ScriptValue", type_info = "MapObject", default = false, },
		{ id = "Command", editor = "preset_id", default = "", preset_class = "CommandDef", 
			preset_filter = function (preset, self, prop_meta) return self:FilterCommandDef(preset) end },
		{ id = "Action", editor = "choice", default = "Queue", items = { "Queue", "Try Set", "Force" }, help = "'Try Set' considers the command importance and may not actually set the command." },
		{ id = "Importance", editor = "number", default = false, help = "Override the command importance", },
	},
}

function ScriptSetCommandProperties:FilterCommandDef(command_def)
	return true
end

DefineClass.ScriptSetCommandBase = {
	__parents = { "ScriptBlock", "ScriptSetCommandProperties", "ScriptSimpleStatement" },
	EditorSubmenu = "Effects",
}

function ScriptSetCommandBase:PrepareForEditing()
	local command_def = CommandDefs[self.Command]
	self:UpdateParamsPropList(command_def and command_def.ParamsList)
end

function ScriptSetCommandBase:OnEditorSetProperty(prop_id, old_value, ged, multi)
	if prop_id == "Command" then
		local command_def = CommandDefs[self.Command]
		self:UpdateParamsPropList(command_def and command_def.ParamsList)
	end
end

function ScriptSetCommandBase:GenerateCode(pstr, indent)
	local command_def = CommandDefs[self.Command]
	if not self.Object or not command_def then return end
	pstr:append(indent)
	self:GenerateParamCode(pstr, self.Object)
	if self.Importance then
		if self.Action == "Queue" then
			pstr:append(":QueueCommandImportance(")
		elseif self.Action == "Force" then
			pstr:append(":SetCommandImportance(")
		else
			pstr:append(":TrySetCommandImportance(")
		end
		pstr:appendv(self.Importance)
		pstr:append(", ")
	else
		if self.Action == "Queue" then
			pstr:append(":QueueCommand(")
		elseif self.Action == "Force" then
			pstr:append(":SetCommand(")
		else
			pstr:append(":TrySetCommand(")
		end
	end
	if command_def.CommandFunc ~= empty_func then -- immediate function provided
		pstr:append("CommandDefs[")
		pstr:appendv(self.Command)
		pstr:append("].CommandFunc")
	else
		pstr:appendv(self.Command)
	end
	self:GenerateParamsList(pstr, ", ")
	pstr:append(")\n")
end

DefineClass.ScriptSetCommand = {
	__parents = { "ScriptSetCommandBase" },
	EditorName = "Set command",
	EditorSubmenu = "Effects",
	EditorView = Untranslated("<GetView(Object)>: <Action> command '<Command>'<GetParamsView()>"),
}