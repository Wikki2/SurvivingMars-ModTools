DefineClass.LabelContainer = {
	__parents = { "InitDone", "ReactionObject" },
	labels = false,
	label_effects = false,
}

function LabelContainer:Init()
	self.labels = {}
	self.label_effects = {}
end

function LabelContainer:InitEmptyLabel(label)
	self.labels[label] = self.labels[label] or {}
end

function LabelContainer:AddToLabel(label, obj)
	if not label or not obj then return end
	local label_list = self.labels[label]
	if label_list then
		if label_list[obj] then return end -- already added
		label_list[#label_list + 1] = obj
		label_list[obj] = true
	else
		self.labels[label] = { obj, [obj] = true }
	end
	
	local effects = self.label_effects[label]
	for _, effect in ipairs(effects) do
		local id
		for _, key in ipairs(table.keys2(effects)) do
			if effects[key] == effect then
				id = key
				break
			end
		end
		
		obj:StartEffect(effect, nil, id)
	end
	self:CallReactions("AddedToLabel", obj, label)
	return true
end

function LabelContainer:RemoveFromLabel(label, obj)
	if not label or not obj then return end
	local label_list = self.labels[label]
	if label_list and label_list[obj] then
		table.remove_entry(label_list, obj)
		label_list[obj] = nil
		
		local effects = self.label_effects[label]
		for _, effect in ipairs(effects) do
			local id
			for _, key in ipairs(table.keys2(effects)) do
				if effects[key] == effect then
					id = key
					break
				end
			end
			
			obj:StopEffect(id or effect)
		end
		self:CallReactions("RemovedFromLabel", obj, label)
		return true
	end
end

function LabelContainer:ClearLabel(label)
	if not label then return end
	local effects = self.label_effects[label]
	for _, obj in ipairs(#effects > 0 and self.labels[label]) do
		for _, effect in ipairs(effects) do
			obj:StopEffect(effect)
		end
	end
	self.labels[label] = {}
end

function LabelContainer:IsInLabel(label, obj)
	local label_list = self.labels[label]
	return label_list and label_list[obj]
end

function LabelContainer:AttachEffectToLabel(label, effect, make_permanent, id)
	id = id or effect
	assert(IsKindOf(effect, "ContinuousEffect"))

	if make_permanent ~= false then
		local effects = self.label_effects[label] or {}
		self.label_effects[label] = effects
		effects[id] = effect
		effects[#effects + 1] = effect
	end
	for _, obj in ipairs(self.labels[label]) do
		obj:StartEffect(effect, nil, id) -- this will stop the old effect with the id if it exists
	end
end

function LabelContainer:DetachEffectFromLabel(label, id)
	local effects = self.label_effects[label]
	if not effects then return end
	local effect = effects[id]
	if not effect then return end
	
	table.remove_value(effects, effect)
	effects[id] = nil
	for _, obj in ipairs(self.labels[label]) do
		obj:StopEffect(id)
	end	
end

function LabelContainer:ForEachInLabel(label, func, ...)
	local is_method = type(func) == "string"
	for _, obj in ipairs(self.labels[label]) do
		if is_method then
			assert(obj:HasMember(func))
			(obj[func] or empty_func)(obj, ...)
		else
			func(obj, ...)
		end
	end
end

function LabelContainer:GetFirstInLabel(label, filter, ...)
	for _, obj in ipairs(self.labels[label]) do
		if not filter or filter(obj, ...) then
			return obj
		end
	end
end

function LabelContainer:ResetLabels()
	for name, _ in pairs(self.labels) do
		self.labels[name] = {}
	end
end

function LabelContainer:ForEachInLabels(func, ...)
	local is_method = type(func) == "string"
	for _, label in pairs(self.labels) do
		for _, obj in ipairs(label) do
			if is_method then
				assert(obj:HasMember(func))
				(obj[func] or empty_func)(obj, ...)
			else
				func(obj, ...)
			end
		end
	end
end

local function convert_labels(container)
	for _, label in pairs(container.labels) do
		for _, obj in ipairs(label) do
			label[obj] = true
		end
	end
end

function OnMsg.Autorun()
SavegameFixups.LabelFormat = function()
	for _, player in pairs(Players) do
		convert_labels(player)
		for _, container in pairs(player.protos_containers) do
			convert_labels(container)
		end
		for _, map in ipairs(LoadedMaps) do
			local map_player = player:GetMapPlayer(map)
			if IsKindOf(map_player, "LabelContainer") then
				convert_labels(map_player)
			end
		end
	end
end
end


---- LabelElement

function LabelGetter(obj)
	if obj.ObjectBaseClass and obj.id then obj = g_Classes[obj.id] end
	if not obj then return empty_table end
	local labels = {}
	if obj:HasMember("ForEachLabel") then
		obj:ForEachLabel(function(label, labels)
			labels[label] = true
		end, labels)
	end
	return table.keys(labels, true)
end

DefineClass.LabelElement = {
	__parents = { "PropertyObject" },
	properties = {
		{ category = "Labels", id = "AllLabelNames", name = "All labels", editor = "string_list", default = empty_table, read_only = true, dont_save = true, template = true, getter = LabelGetter },
	}
}

function LabelElement:GetAllLabelNames()
	local labels = {}
	self:ForEachLabel(function(label, labels)
		labels[label] = true
	end, labels)
	return table.keys(labels, true)
end

function LabelElement:AddToLabels(container)
	if not container then return end
	self:ForEachLabel(function(label, self, container)
		container:AddToLabel(label, self)
	end, self, container)
end

function LabelElement:RemoveFromLabels(container)
	if not container then return end
	self:ForEachLabel(function(label, self, container)
		container:RemoveFromLabel(label, self)
	end, self, container)
end

local __found = false
local function __CheckLabelName(label, self, name)
	__found = __found or name == label
end
function LabelElement:CheckLabelName(name)
	__found = false
	self:ForEachLabel(__CheckLabelName, self, name)
	return __found
end

RecursiveCallMethods.ForEachLabel = "call"
LabelElement.ForEachLabel = empty_func

local all_labels_combo_items_cache = false

function ClearLabelsCache()
	all_labels_combo_items_cache = false
end

function AllLabelsComboItems()
	if not all_labels_combo_items_cache then
		local labels = {}
		-- collect auto labels
		ClassDescendants("LabelElement", function(name, def, labels)
			def:ForEachLabel(function(label, labels)
				labels[label] = true
			end, labels)
		end, labels)
		-- collect runtime custom labels
		Msg("GatherAllLabels", labels)
		labels[""] = nil
		labels[false] = nil
		labels = table.keys(labels)
		table.sort(labels, CmpLower)
		all_labels_combo_items_cache = labels
	end
	return all_labels_combo_items_cache
end

OnMsg.DataLoaded = ClearLabelsCache


DefineClass.ScriptLabelValue = {
	__parents = { "ScriptValue", },
	properties = {
		{ id = "Label", name = "Label", editor = "choice", default = "", items = AllLabelsComboItems, },
	},
	Params = "Object:LabelContainer",
	ReturnTypes = "{MapObject...}?",
	EditorView = Untranslated("<Param1View>: label '<Label>'"),
	EditorName = "Label objects",
	EditorSubmenu = "Label",
	CodeTemplate = "$self.Param1.labels.$self.Label",
}


DefineClass.ScriptCheckLabelCount = {
	__parents = { "ScriptCondition", },
	__generated_by_class = "ScriptConditionDef",

	properties = {
		{ id = "Label", name = "Label", editor = "choice", default = "", items = AllLabelsComboItems, },
		{ id = "Condition", editor = "choice", default = ">=", items = { ">=", "<=", ">", "<", "==", "~=" }, },
		{ id = "Value", editor = "number", default = 0 },
	},
	Params = "Object:LabelContainer",
	EditorView = Untranslated("<Param1View>: '<Label>' count <Condition> <Value>"),
	EditorName = "Check label objects' count",
	EditorSubmenu = "Label",
	CodeTemplate = "#$self.Param1.labels.$self.Label $self.Condition $self.Value",
}


DefineClass.ScriptLabelEnumBase = {
	__parents = { "ScriptSimpleStatement", },
	properties = {
		{ id = "Label", name = "Label", editor = "choice", default = "", items = AllLabelsComboItems, required = true, },
		{ id = "LabelObjVar", name = "Label obj variable", editor = "text", default = "obj", required = true, },
		{ id = "Map", name = "Map (optional)", editor = "nested_obj", base_class = "ScriptValue", type_info = "Map?", default = false, help = "If provided, only objects on the same map will be considered." },
	},
	EditorSubmenu = "Label",
	Params = "Player:Player",
	ContainerClass = "ScriptValue",
}

function ScriptLabelEnumBase:GatherVarsFromParentStatements(vars)
	vars[self.LabelObjVar] = true
	return ScriptBlock.GatherVarsFromParentStatements(self, vars)
end

function ScriptLabelEnumBase:GetError()
	if self.label == "" then return "Missing label" end
	if self.LabelObjVar == "" then return "Invalid label variable" end
end


DefineClass.ScriptCheckLabel = {
	__parents = { "ScriptLabelEnumBase", "ScriptCondition", },
	HasNegate = true,
	EditorName = "Check label",
	EditorSubmenu = "Label",
	Documentation = "Checks whether the label contains an object that satisfied all conditions, nested in this script condition.",
}

function ScriptCheckLabel:GenerateCode(pstr, indent)
	local label = self.Label or ""
	if label == "" then return end
	if self.LabelObjVar == "" then return end
	if self.Negate then
		pstr:append("not ")
	end
	pstr:append("LabelGetFirst(")
	self:GenerateParamCode(pstr, self.Param1)
	pstr:append(", '", label, "', ")
	self:GenerateParamCode(pstr, self.Map)
	self:GenerateConditionFuncParam(pstr, indent, self.LabelObjVar)
	pstr:append(")")
end

function ScriptCheckLabel:GetEditorView()
	return string.format("Label '%s' %s an object%s", self.Label, self.Negate and "doesn't contain" or "contains", #self > 0 and " satisfying all conditions" or "")
end

local ResolveMap = ResolveMap
function LabelGetFirst(label_container, label, map, filter, ...)
	label_container = not IsKindOf(label_container, "LabelContainer") and label_container and label_container.player or label_container or UIPlayer
	local labels = label_container and label_container.labels
	map = ResolveMap(map)
	for _, obj in ipairs(labels and labels[label or false]) do
		if (not map or map == ResolveMap(obj)) and 
			(not filter or filter(obj, ...))
		then
			return obj
		end
	end
end

function LabelGetRandom(label_container, label, map, filter, ...)
	label_container = not IsKindOf(label_container, "LabelContainer") and label_container and label_container.player or label_container or UIPlayer
	local labels = label_container and label_container.labels
	map = ResolveMap(map)
	for _, obj in random_ipairs(labels and labels[label or false], "LabelGetRandom") do
		if (not map or map == ResolveMap(obj)) and 
			(not filter or filter(obj, ...))
		then
			return obj
		end
	end
end


DefineClass.ScriptSelectFromLabel = {
	__parents = { "ScriptLabelEnumBase", "ScriptValue" },
	properties = {
		{ id = "Random", name = "Randomize order", editor = "bool", default = false, help = "If not set, the first object matching the conditions is returned." },
	},
	ReturnTypes = "MapObject?",
	EditorView = Untranslated("Select from label '<Label>'"),
	EditorName = "Select from label",
	Documentation = "Select an object from a label that satisfies all conditions, nested in this script condition.",
}

function ScriptSelectFromLabel:GenerateCode(pstr, indent)
	local label = self.Label or ""
	if label == "" or self.LabelObjVar == "" then return end

	pstr:append(self.Random and "LabelGetRandom(" or "LabelGetFirst(", self.Param1, ", '", label, "', ")
	self:GenerateParamCode(pstr, self.Map)
	self:GenerateConditionFuncParam(pstr, indent, self.LabelObjVar)
	pstr:append(")")
end


DefineClass.ScriptAddToLabel = {
	__parents = { "ScriptSimpleStatement", },
	properties = {
		{ id = "Label", name = "Label", editor = "combo", default = "", items = AllLabelsComboItems, },
		{ id = "Obj", name = "Object", editor = "nested_obj", base_class = "ScriptValue", type_info = "MapObject", default = false, },
	},
	Params = "Container:LabelContainer",
	Param1Help = "A label container. Typically a player or the Game object.",
	EditorView = Untranslated("Add <GetView(Obj)> to <Param1View> label '<Label>'"),
	EditorName = "Add to label",
	EditorSubmenu = "Label",
	CodeTemplate = "$self.Param1:AddToLabel(self.Label, $self.Obj)",
}

function ScriptAddToLabel:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "Label" then
		ClearLabelsCache()
	end
end


DefineClass.ScriptRemoveFromLabel = {
	__parents = { "ScriptSimpleStatement", },
	properties = {
		{ id = "Label", name = "Label", editor = "choice", default = "", items = AllLabelsComboItems, },
		{ id = "Obj", name = "Object", editor = "nested_obj", base_class = "ScriptValue", type_info = "MapObject", default = false, },
	},
	Params = "Container:LabelContainer",
	Param1Help = "A label container. Typically a player or the Game object.",
	EditorView = Untranslated("Remove <GetView(Obj)> from <Param1View> label '<Label>'"),
	EditorName = "Remove from label",
	EditorSubmenu = "Label",
	CodeTemplate = "$self.Param1:RemoveFromLabel(self.Label, $self.Obj)",
}


DefineClass.ScriptForEachInLabel = {
	__parents = { "ScriptLabelEnumBase",  },
	EditorView = Untranslated("<keyword>for each</keyword> <LabelObjVar> <keyword>in label</keyword> '<Label>'"),
	EditorName = "For each object in a label",
	ContainerClass = "ScriptBlock",
}

function ScriptForEachInLabel:GenerateCode(pstr, indent)
	local label = self.Label or ""
	if label == "" or self.LabelObjVar == "" then return end

	self:AddCodeTemplate(pstr, indent, "for i, $self.LabelObjVar in ipairs($self.Param1.labels[self.Label]) do")
	pstr:append("\n")
		ScriptBlock.GenerateCode(self, pstr, indent)
	pstr:append(indent, "end\n")
end

DefineClass.ScriptCheckIsInLabel = {
	__parents = { "ScriptCondition", },
	
	properties = {
		{ id = "Label", name = "Label", editor = "string_list", default = false, items = AllLabelsComboItems, required = true, },
	},
	
	Params = "LabelContainer:LabelContainer, Object:LabelElement",
	HasNegate = true,
	EditorView = Untranslated("Check if <Param2View> is in <Param1View>'s labels - <list(Label)>"),
	EditorName = "Check object is in label",
	EditorSubmenu = "Label",
	CodeTemplate = "IsObjectInLabels($self.Param1, $self.Param2, self.Label)",
}

function IsObjectInLabels(label_container, element, label_list)
	for _, label in ipairs(label_list) do
		if label_container:IsInLabel(label, element) then return true end
	end
	return false
end