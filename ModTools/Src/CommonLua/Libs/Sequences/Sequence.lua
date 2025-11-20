local function CheckpointRestartCombo()
	return {
		{ value = false, text = "do nothing" },
		{ value = true, text = "restart" },
		{ value = "stop", text = "stop only" },
	}
end

DefineClass.Sequence = {
	__parents = { "InitDone", "Container" },
	__hierarchy_cache = true,

	properties = {
		{ id = "name",  editor = "text", default = "No name", important = true, defs_object_of_type = "sequence", defs_global_objects = true },
		{ id = "autostart", editor = "bool",     default = false,  name = "Autostart", },
		{ id = "force_autostart", editor = "bool", default = false, name = "Force Autostart", help = "Always restart on load map" },
		{ id = "real_time", name = "Real Time", editor = "bool", default = false,  },	
		{ id = "loop", editor = "bool",     default = false,  name = "Loop", },
		{ id = "choose_once", editor = "bool",     default = false,  name = "Choose Once", help = "Run Random Sequence will pick this only once" },
		{ id = "checkpoint_restart", editor = "dropdownlist", default = false, name = "Checkpoint Behavior", items = CheckpointRestartCombo, help = "Should it restart on checkpoint load" },
		{ id = "is_local", editor = "bool", default = false, name = "Is local", help = "Do not copy sequence state when joining network games" },
		{ id = "loc_section", name = "Loc Section", editor = "text", translate = true, default = T{""}, context = SectionContext },
	},
	
	ContainerClass = "SequenceAction",
	PropertyTranslation = false,
	EditorView = Untranslated("ScenarioSequence <color 50 155 50><name></color>")
}

function Sequence:GetDisplaySuffix()
	local suffix = ""
	if self.force_autostart then
		suffix = suffix .. "[F]" 
	end
	if self.autostart then
		suffix = suffix .. "[A]" 
	end
	if self.checkpoint_restart then
		if self.checkpoint_restart == "stop" then
			suffix = suffix .. "[R']"
		else
			suffix = suffix .. "[R]"
		end
	end
	if self.choose_once then
		suffix = suffix .. "[O]"
	end
	if self.is_local then
		suffix = suffix .. "[L]" 
	end
	return suffix ~= "" and ("" .. suffix) or ""
end

function Sequence:Refresh()
	PropEditorObjChanged(self)
end

-- Sequence editor part

SequenceParamTypes = {
	"string",
	"number",
	"bool",
	"class",
	"group",
}

function Sequence:GetRegisterTypes()
	local register_types = {}
	for i = 1, #self do
		self[i]:DeclareRegisters(register_types)
	end
	return register_types
end

function Sequence:GetRegisters()
	return table.keys2(self:GetRegisterTypes(), true, "")
end

function Sequence:GetParams()
	local params = {}
	for i = 1, #self do
		self[i]:DeclareParams(params)
	end
	return params
end

function SequenceMarkup_Line(x, color)
	if color and color ~= RGB(255, 255, 255) then
		local r, g, b = GetRGB(color)
		return string.format("<background %d %d %d>", r, g, b) .. x .. "</background>"
	else
		return x
	end
end

function SequenceMarkup_CurrentLine(x)
	return "<background 255 255 64>" .. x .. "</background>"
end

function SequenceMarkup_ExecutedLine(x)
	return "<background 255 255 192>" .. x .. "</background>"
end

function SequenceMarkup_ErrorLine(x)
	return "<color 255 64 64>" .. x .. "</color>"
end

function SequenceMarkup_Keyword(x)
	return "<color 128 64 64>" .. x .. "</color>"
end

function SequenceMarkup_Parameter(x)
	return "<color 64 64 192>" .. x .. "</color>"
end

function SequenceMarkup_Comment(x)
	return "<color 64 192 64>" .. x .. "</color>"
end

function Sequence:FindById(id)
	if not id then return end
	for i = 1, #self do
		if rawget(self[i], "sa_id") == id then
			return i, self[i]
		end
	end
end

function Sequence:FindFreeId()
	local max_id = 0
	for i = 1, #self do
		max_id = Max(max_id, rawget(self[i], "sa_id") or 0)
	end
	return max_id + 1
end

function Sequence:FindSection(action_idx)
	for i = action_idx, 1, -1 do
		if self[i]:IsKindOf("SA_Section") then
			return self[i]
		end
	end
end

function Sequence:GetSectionBounds(section_name)
	for i = 1, #self do
		if self[i]:IsKindOf("SA_Section") and self[i].name == section_name then
			for j = i+1, #self do
				if self[j]:IsKindOf("SA_Section") then
					return i, j-1
				end
			end
			return i, #self
		end
	end
end

function Sequence:ContainsAllSections(section_names)
	local found = {}
	
	local function AllSectionsMarked()
		local all_found = true
		
		for i = 1, #section_names do
			if not found[i] then
				all_found = false
				break
			end
		end
		
		return all_found
	end
	
	for i = 1, #self do
		if self[i]:IsKindOf("SA_Section") then
			local name = self[i].name
			for k = 1, #section_names do
				if name == section_names[k] then
					found[k] = true
					if AllSectionsMarked(k) then
						return true
					end
					break
				end
			end
		end
	end
end

function Sequence:CalcIndent(n)
	local current = 0
	for i=1,#self do
		local cd, nd = self[i]:IndentChange()
		current = current + cd
		if n == i then return current end
		current = current + nd
	end
	return current
end