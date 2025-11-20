GameVar("ProhibitPresetTemplates", {})

----- PresetTemplate

DefineClass("PresetTemplateAutoResolve")

DefineClass.PresetTemplate = {
	__parents = { "Preset", "LogClass", "PresetTemplateAutoResolve" },
	properties = {
		category = "Prerequisites",
		{ id = "exclude_from_generation", name = "Exclude from generation",
			editor = "bool", default = false,
			help = "The template is never used in random generation. It can only be activated with code/scripts." },
		{ id = "ProhibitReason", name = "Current prohibit reason", 
			editor = "text", default = "", read_only = true, 
			help = "Displays a reason set from the code, which currently prohibits this template from being generated.",
			no_edit = function(self) return self.exclude_from_generation end, },
		{ id = "can_repeat", name = "Can repeat", 
			editor = "bool", default = true, 
			no_edit = function(self) return not self.HasCanRepeat or self.exclude_from_generation end },
		{ id = "game_states", name = "Game states", 
			editor = "set", three_state = true, default = set(), 
			items = PresetsWithTagCombo("GameStateDef", "Prerequisites"), 
			buttons = { {name = "Test", func = "PropertyDefGameStatefSetCheck"}, },
			no_edit = function(self) return self.exclude_from_generation or #PresetsWithTagCombo("GameStateDef", "Prerequisites")(self) == 0 end, },
		{ id = "prerequisites", name = "Prerequisites", 
			editor = "script", default = false, class = "ScriptConditionList",
			params = function(self) return self.GenerateParams end,
			no_edit = function(self) return self.exclude_from_generation end, },
	},
	HasCanRepeat = true,
	GenerateParams = "template",
	NoInstances = true,
	DisallowGeneratorsIfExcluded = false,
	EditorCustomActions = {
		{
			FuncName = "TestGenerate",
			Icon = "CommonAssets/UI/Ged/play.tga",
			Menubar = "Actions",
			Name = "Test",
			Rollover = "Test generate the selected preset",
		},
		{
			FuncName = "TestGenerateStats",
			Icon = "CommonAssets/UI/Ged/check.tga",
			Menubar = "Actions",
			Name = "Stats",
			Rollover = "Eval stats about the selected preset",
		}
	},
}

function PresetTemplateAutoResolve:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "exclude_from_generation" and self.exclude_from_generation then
		self.can_repeat = nil
		self.game_states = nil
		self.prerequisites = nil
	end
end

function PresetTemplate:CheckPrerequisites(...)
	if MatchGameState(self.game_states) then
		dbg(next(self.game_states) and self:Log("CheckPrerequisites GameState match"))
		local prerequisites = self.prerequisites
		local ok = not prerequisites or prerequisites(...)
		dbg(not ok and self:Log("CheckPrerequisites prerequisites script fail"))
		return ok
	end
	dbg(self.game_states and self:Log("CheckPrerequisites GameState mis-match"))
end

function PresetTemplate:CreateInstance(...)
	return {}
end

function PresetTemplate:OnInstanceCreated(instance, ...)
end

function PresetTemplate:OnInstanceGenerated(instance, ...)
end

function PresetTemplate:GenerateInstance(ignore_err, seed, ...)
	dbg(self:LogLevel(-1, "%s:GenerateInstance %s", self.class, self.id))
	if not ignore_err and not self:CheckPrerequisites(self, ...) then return end
	local instance = self:CreateInstance(...)
	instance.__generated_by = self
	instance.generation_seed = seed
	local err = self:OnInstanceCreated(instance, ...)
	for _, generator in ipairs(self) do
		local err = generator:Generate(self, instance, seed, ...)
		if err then
			dbg(self:Log("| <color red>%s:Generate: %s</color>", generator:LogName(), tostring(err)))
			if not ignore_err then
				return false, err
			end
		end
	end
	err = not ignore_err and err or self:OnInstanceGenerated(instance, ...)
	dbg(err and self:Log("| <color red>%s</color>", err) or self:Log("| <color green>OK</color>"))
	return (ignore_err or not err) and instance, err
end

function PresetTemplate:GetParams(first)
	local params = self.GenerateParams
	if (first or "") == "" then return params end
	if (params or "") == "" then return first end
	return string.format("%s, %s", first, params)
end

function PresetTemplate:GenerateRandomInstances(count, group_or_ids, seed, filter, ...)
	assert(Game)
	if (count or 0) <= 0 then return end
	if type(seed) == "string" then seed = InteractionRand(nil, seed) end
	seed = seed or InteractionRand(nil, "GenerateRandomInstances")
	local preset_class = self.PresetClass or self.class
	local templates
	if type(group_or_ids) == "string" then
		dbg(self:LogLevel(-1, "%s:GenerateRandomInstances group %s %d", preset_class, group_or_ids, count))
		local presets = Presets[preset_class]
		templates = presets and presets[group_or_ids]
		templates = templates and table.copy(templates)
	elseif type(group_or_ids) == "table" then
		dbg(self:LogLevel(-1, "%s:GenerateRandomInstances id_list { %s } %d", preset_class, table.concat(group_or_ids, " "), count))
		for _, preset_id in ipairs(group_or_ids) do
			local template = FindPreset(preset_class, preset_id)
			if template then
				templates = table.create_add(templates, template)
			end
		end
	else
		dbg(self:LogLevel(-1, "%s:GenerateRandomInstances %d", preset_class, count))
		templates = PresetArray(preset_class)
	end
	if #templates == 0 then
		dbg(self:Log("| No templates"))
		return
	end
	table.shuffle(templates, seed)
	local ProhibitTemplates = ProhibitPresetTemplates[preset_class] or {}
	ProhibitPresetTemplates[preset_class] = ProhibitTemplates
	
	local generated
	for _, template in ipairs(templates) do
		if not ProhibitTemplates[template.id] and not template.exclude_from_generation then
			local instance = template:GenerateInstance(false, seed, ...)
			if instance then
				local filter_res = not filter or filter(instance, ...)
				dbg(filter and not filter_res and self:LogLevel(1, "| <color red>filter rejected</color>"))
				if filter_res then
					if filter_res ~= "count_only" then
						if not template.can_repeat then
							ProhibitTemplates[template.id] = "used"
						end
						generated = generated or {}
						generated[#generated + 1] = instance
					end
					count = count - 1
					if count <= 0 then
						break
					end
				end
			end
		end
	end
	return generated
end

function PresetTemplate:GetProhibitReason()
	local preset_class = self.PresetClass or self.class
	local ProhibitTemplates = ProhibitPresetTemplates and ProhibitPresetTemplates[preset_class]
	return ProhibitTemplates and ProhibitTemplates[self.id] or ""
end

function PresetTemplate:SetProhibitReason(reason, force)
	local preset_class = self.PresetClass or self.class
	local ProhibitTemplates = ProhibitPresetTemplates and ProhibitPresetTemplates[preset_class] or {}
	ProhibitPresetTemplates[preset_class] = ProhibitTemplates
	reason = reason ~= "" and reason or nil
	if force or not ProhibitTemplates[self.id] or not reason then -- do not overwrite an already existing reason unless forced
		ProhibitTemplates[self.id] = reason
	end
end

function PresetTemplate:ClearProhibitReason(reason) -- clears the prohibit reason only if it matches the one provided
	if not reason or reason == "" then return end
	local preset_class = self.PresetClass or self.class
	local ProhibitTemplates = ProhibitPresetTemplates and ProhibitPresetTemplates[preset_class] or {}
	ProhibitPresetTemplates[preset_class] = ProhibitTemplates
	if ProhibitTemplates[self.id] == reason then
		ProhibitTemplates[self.id] = false
	end
end

function PresetTemplate:ProhibitTemplates(list, reason, force) -- list can be preset id list, preset list, or generated items list
	local preset_class = self.PresetClass or self.class
	local ProhibitTemplates = ProhibitPresetTemplates and ProhibitPresetTemplates[preset_class] or {}
	ProhibitPresetTemplates[preset_class] = ProhibitTemplates
	reason = reason ~= "" and reason or nil
	for _, item in ipairs(list) do
		item = item.__generated_by or item
		local id = type(item) == "string" and item or item.id
		if force or not reason or not ProhibitTemplates[id] then -- do not overwrite an already existing reason unless forced
			ProhibitTemplates[id] = reason
		end
	end
end

function PresetTemplate:GetError()
	-- warn about properties that are generated (on the root generators level) that also have values set
	if self.template then
		local overwritten_props = {}
		for _, obj in ipairs(self) do
			if IsKindOf(obj, "TemplateGeneratorProp") and obj:OverwritesPropValue() then
				overwritten_props[obj.prop_id] = true
			end
		end
		for _, prop in ipairs(self.template:GetProperties()) do
			if overwritten_props[prop.id] and not self.template:IsPropertyDefault(prop.id) then
				return string.format("Property '%s' is set by a generator.\nIts current value in the Template object has no effect.", prop.id)
			end
		end
	end
	if self.DisallowGeneratorsIfExcluded and self.exclude_from_generation and #self > 0 then
		return "Presets excluded from generation are meant to be started explicitly, and should not have generators in the middle panel, as this may cause this to fail."
	end
end

function PresetTemplate:TestGenerate(ged)
	dbg(self:ClearLogOutput())
	local instance, err = self:GenerateInstance()
	if not instance then
		print("Failed:", err)
		return
	end
	for _, prop in ipairs(instance:GetProperties()) do
		print(prop.id, "=", ValueToStr(instance:GetProperty(prop.id)))
	end
end

local test_stubs = {
	LogLevel = empty_func,
	Log = empty_func,
	LogPushIndent = empty_func,
	LogPopIndent = empty_func,
}

function PresetTemplate:TestGenerateStats(ged)
	for name, value in pairs(test_stubs) do
		self[name] = value
	end
	
	local seed = 1234
	local interaction_seeds = {}
	local function InteractionRandStub(max, int_type)
		if type(max) == "number" and max <= 1 then
			return 0
		end
		local rand, interaction_seed = BraidRandom(interaction_seeds[int_type] or xxhash(seed, int_type), max)
		interaction_seeds[int_type] = interaction_seed
		return rand, interaction_seed
	end
	local origInteractionRand = InteractionRand
	InteractionRand = InteractionRandStub
	
	PauseInfiniteLoopDetection("GetSuccessChance")
	ged:SetUiStatus("TestGenerateStats", "Please wait...")
	
	local st = GetPreciseTicks(1000000)
	
	local tests = 1000
	local instances, err_to_count = {}, {}
	local function test()
		for i=1,tests do
			seed = BraidRandom(seed)
			interaction_seeds = {}
			local instance, err = self:GenerateInstance()
			if instance then
				instances[#instances + 1] = instance
			else
				err = err or "?"
				err_to_count[err] = (err_to_count[err] or 0) + 1
			end
		end
	end
	procall(test)
	
	ResumeInfiniteLoopDetection("GetSuccessChance")
	
	local time = GetPreciseTicks(1000000) - st
	InteractionRand = origInteractionRand
	
	for name, value in pairs(test_stubs) do
		self[name] = nil
	end
	
	local stats = { 
		string.format("success chance = %d %%", 100 * #instances / tests),
	}
	local err_count = tests - #instances
	if err_count > 0 then
		stats[#stats + 1] = ""
		for err, count in sorted_pairs(err_to_count) do
			stats[#stats + 1] = string.format("error: %s = %.1f %%", err, count * 100.0 / err_count)
		end
	end
	
	Msg("ExtractGenStats", stats, instances, tests)
	
	stats[#stats + 1] = ""
	stats[#stats + 1] = string.format("avg gen time = %.1f ms", time * 0.001 / tests)
	
	local msg = table.concat(stats, "\n")
	local show_in_ged = #msg < 512
	if show_in_ged then
		ged:ShowMessage("Generation stats", msg)
	end
	AsyncStringToFile("AppData/GenerateStats.txt", msg)
	if not show_in_ged then
		OpenTextFileWithEditorOfChoice("AppData/GenerateStats.txt")
	end
	
	ged:SetUiStatus("TestGenerateStats")
end
	
function OnMsg.PresetTags(class, tags)
	if class == "GameStateDef" then
		tags.Prerequisites = true
	end
end

function GetPresetTemplateFromInstance(instance)
	return instance.__generated_by
end


----- PresetTemplateClass

DefineClass.PresetTemplateClass = {
	__parents = { "PresetTemplate" },
	properties = {
		{ category = "Generate", id = "template", name = "Template",
			editor = "nested_obj", default = false, base_class = function(self) return self.TemplateClass end, auto_expand = true, all_descendants = true },
	},
	TemplateClass = "PropertyObject",
	ContainerClass = "TemplateGenerator",
	ContainerTree = true,
	NoInstances = true,
}

function PresetTemplateClass:GetTemplateClass()
	local template = self.template
	return type(template) == "table" and template.class or self.TemplateClass
end

local ClassTemplateProperies = {}
function PresetTemplateClass:GetTemplateClassProps(prop_editor)
	local template_class = self:GetTemplateClass()
	local id = string.format("%s|%s", template_class, prop_editor or "")
	local props = ClassTemplateProperies[id]
	if not props then
		props = {}
		ClassTemplateProperies[id] = props
		assert(g_Classes[template_class])
		for _, prop_meta in ipairs(g_Classes[template_class]:GetProperties()) do
			if not prop_editor or prop_meta.editor == prop_editor then
				props[#props + 1] = prop_meta
			end
		end
	end
	return props
end

function PresetTemplateClass:GetTemplatePropMeta(prop_id, field)
	local template_class = g_Classes[self:GetTemplateClass()]
	local prop_meta = template_class and table.find_value(template_class:GetProperties(), "id", prop_id)
	if not field then return prop_meta end
	return prop_meta and prop_meta[field]
end

function PresetTemplateClass:GenerateInstance(ignore_err, seed, ...)
	dbg(self:LogLevel(-1, "%s:GenerateInstance <color TextEmphasis>%s</color>", self.class, self.id))
	local instance = self.template
	if not self:CheckPrerequisites(instance, ...) then
		dbg(self:Log("| <color red>Prerequisites</color>"))
		if not ignore_err then
			return nil, "Prerequisites"
		end
	end
	if not instance then
		local template_class = g_Classes[self.TemplateClass]
		assert(template_class)
		instance = template_class:new()
	else
		instance = instance:Clone()
	end
	instance.generation_seed = seed
	instance.__generated_by = self
	local err = self:OnInstanceCreated(instance, ...)
	if err then
		dbg(self:Log("| <color red>OnInstanceCreated: %s</color>", tostring(err)))
		if not ignore_err then
			return nil, err
		end
	end
	for _, generator in ipairs(self) do
		local err = generator:Generate(self, instance, seed, ...)
		if err then
			dbg(self:Log("| <color red>%s:Generate: %s</color>", generator:LogName(), tostring(err)))
			if not ignore_err then
				return nil, err
			end
		end
	end
	local err = self:OnInstanceGenerated(instance, ...)
	if err then
		dbg(self:Log("| <color red>OnInstanceGenerated: %s</color>", tostring(err)))
		if not ignore_err then
			return nil, err
		end
	end
	dbg(self:Log("| <color green>OK</color>"))
	return instance
end

function PresetTemplateClass:ApplyGeneratorInfluencer(preset, instance, ...)
	if preset and preset.ApplyToGeneratedInstance then
		dbg(self:Log("Apply <color TextEmphasis>%s</color>", preset.id))
		dbg(self:LogPushIndent())
		preset.ApplyToGeneratedInstance(preset, instance, self, ...)
		dbg(self:LogPopIndent())
	end
end

----- TemplateGenerator

DefineClass.TemplateGenerator = {
	__parents = { "PropertyObject", "Container" },
	ContainerClass = "",
	EditorView = Untranslated("<EditorName>"),
}

function TemplateGenerator:Generate(template, instance, seed, ...)
end

function TemplateGenerator:LogName()
	return self.class
end

DefineClass.TemplateGeneratorCondition = {
	__parents = { "TemplateGenerator", },
	properties = {
		{ id = "condition", name = "Condition", editor = "script", default = false, class = "ScriptConditionList", params = ResolveParentParams("instance"), },
	},
	EditorView = Untranslated("<style GedHighlight><EditorName></style> <ConditionText>"),
	ContainerClass = "TemplateGenerator",
}

function TemplateGeneratorCondition:GetConditionText()
	return self.condition and self.condition:GetHumanReadableScript() or ""
end

function TemplateGeneratorCondition:LogName()
	return self.condition and string.format("%s %s", self.EditorName, self.condition:GetHumanReadableScript()) or self.EditorName
end


----- TemplateGeneratorIf

DefineClass.TemplateGeneratorIf = {
	__parents = { "TemplateGeneratorCondition", },
	EditorName = "If",
}

function TemplateGeneratorIf:Generate(template, instance, seed, ...)
	local condition = self.condition
	if condition and not condition(instance, ...) then
		dbg(template:Log("If %s failed", condition:GetHumanReadableScript()))
		return -- failing the condition is considered ok, and leads to ignoring the nested generators
	end
	for _, generator in ipairs(self) do
		local err = generator:Generate(template, instance, seed, ...)
		if err then
			return string.format("sub-item %s: %s", generator:LogName(), err)
		end
	end
end



----

DefineClass.TemplateGeneratorWhile = {
	__parents = { "TemplateGeneratorCondition", },
	EditorName = "While",
	properties = {
		{ id = "MaxLoops", name = "Max Loops", editor = "number", default = 100 },
	}
}

function TemplateGeneratorWhile:Generate(template, instance, seed, ...)
	local condition = self.condition
	local loop = 0
	while true do
		if loop == self.MaxLoops then
			dbg(template:Log("While %s reached max loops %d!", condition:GetHumanReadableScript(), loop))
			return
		end
		if condition and not condition(instance, ...) then
			dbg(template:Log("While %s failed", condition:GetHumanReadableScript()))
			return -- failing the condition is considered ok, and leads to ignoring the nested generators
		end
		for _, generator in ipairs(self) do
			local err, interrupt = generator:Generate(template, instance, seed, ...)
			if err then
				return string.format("sub-item %s: %s", generator:LogName(), err)
			end
			if interrupt then
				break
			end
		end
		loop = loop + 1
	end
end

----- TemplateGeneratorProp

DefineClass.TemplateGeneratorProp = {
	__parents = { "TemplateGenerator", },

	properties = {
		{ id = "prop_id", name = "Property", editor = "choice", default = false, items = function (self)
				local parent = GetParentTableOfKind(self, "PresetTemplateClass")
				if not parent then return empty_table end
				
				local template_prop = parent:GetPropertyMetadata("template")
				local suppress_props = prop_eval(template_prop.suppress_props, parent, template_prop) or empty_table
				
				local obj = parent.template or g_Classes[parent.TemplateClass]
				local props = parent:GetTemplateClassProps(self.PropEditor)
				local filtered_props = table.ifilter(props, function(_, p)
					return self.PropFilter(p, obj) and
						not suppress_props[p.id] and
						not prop_eval(p.read_only, obj, p) and
						not prop_eval(p.no_edit, obj, p)
				end)
				return table.imap(filtered_props, function(p)
					return { id = p.id, name = p.name or p.id }
				end)
			end, },
	},
	EditorView = Untranslated("<style GedIdentifier><PropName></style> = <ValueText>"),
	NoInstances = true,
	ValueText = "",
	PropEditor = false,
	PropFilter = return_true,
}

function TemplateGeneratorProp:GetTemplatePropMeta(field)
	local parent = GetParentTableOfKind(self, "PresetTemplateClass")
	return parent and parent:GetTemplatePropMeta(self.prop_id, field)
end

function TemplateGeneratorProp:ResolvePresetClass()
	local parent = GetParentTableOfKind(self, "PresetTemplateClass")
	return GetPropPresetClass(parent and parent:GetTemplateClass(), self.prop_id)
end

function TemplateGeneratorProp:GetPropName()
	local prop_meta = self:GetTemplatePropMeta()
	return prop_meta and (prop_meta.name or prop_meta.id)
end

function TemplateGeneratorProp:LogName()
	return string.format("%s %s", self.class, self.prop_id)
end

function TemplateGeneratorProp:OverwritesPropValue()
	return true
end


----- TemplateGeneratorPropExpr

DefineClass.TemplateGeneratorPropExpr = {
	__parents = { "TemplateGeneratorProp", },

	properties = {
		{ id = "value", name = "Value", editor = "expression", default = false, params = function(self)
				local parent = GetParentTableOfKind(self, "PresetTemplateClass")
				return parent and parent:GetParams() or "instance"
			end, },
	},
	EditorName = "Property expression",
}

function TemplateGeneratorPropExpr:GetValueText()
	local value = GetFuncBody(self.value)
	return value:starts_with("return ") and value:sub(8) or value
end

function TemplateGeneratorPropExpr:Generate(template, instance, seed, ...)
	local prop_id = self.prop_id
	if prop_id then
		local value = self.value(instance, ...)
		if value == nil then return "nil result" end
		instance:SetProperty(prop_id, value)
	end
end


----- TemplateGeneratorChoice

DefineClass.TemplateGeneratorChoice = {
	__parents = { "TemplateGeneratorProp", },

	properties = {
		{ id = "items", editor = "string_list", name = "Items", default = {}, item_default = "", 
			arbitrary_value = function(self)
				local parent = GetParentTableOfKind(self, "PresetTemplateClass")
				local editor = GetClassPropMeta(parent and parent:GetTemplateClass(), self.prop_id, "editor")
				return editor ~= "choice"
			end,
			items = function(self)
				local parent = GetParentTableOfKind(self, "PresetTemplateClass")
				local items = GetClassPropMeta(parent and parent:GetTemplateClass(), self.prop_id, "items")
				for i, item in ipairs(items) do
					assert(not IsT(item))
					if type(item) == "table" then
						items[i] = item.value or false
					end
				end
				return items or nil
			end,
			add_prop = true, prop_default = 100, prop_key = "weight", value_key = "id", prop_min = 1 },
	},
	ValueText = Untranslated("random"),
	EditorName = "Property random",
	PropFilter = function(prop_meta, obj)
		local editor = prop_eval(prop_meta.editor, obj, prop_meta)
		local translate = prop_eval(prop_meta.translate, obj, prop_meta)
		return (editor == "text" and not translate) or editor == "choice" or editor == "combo"
	end,
}

function TemplateGeneratorChoice:Generate(template, instance, seed, ...)
	local prop_id = self.prop_id
	if prop_id then
		local preset_class = GetPropPresetClass(template:GetTemplateClass(), prop_id)
		local item = table.weighted_rand(self.items, "weight", seed or InteractionRand(nil, "TemplateGeneratorChoice"))
		if not item then return "no valid choice" end
		instance:SetProperty(prop_id, item.id)
	end
end

function TemplateGeneratorChoice:GetValueText()
	local items = {}
	for i, item in ipairs(self.items) do
		items[i] = string.format("%s (%d)", item.id, item.weight)
	end
	return string.format("\n\t%s", items and table.concat(items, "\n\t") or "?")
end


----- TemplateGeneratorPresetId

DefineClass.BaseGeneratorPresetId = {
	__parents = { "TemplateGeneratorProp", },
	properties = {
		{ id = "list_mode", name = "Predefined list", editor = "bool", default = false },
		{ id = "group", name = "Group filter", editor = "choice", default = "", items = function (self)
				local preset_class = self:ResolvePresetClass()
				return preset_class and PresetGroupsCombo(preset_class)
			end, 
			no_edit = function(self) return self.list_mode end, },
		{ id = "filter_tags", name = "Tags filter", editor = "set", default = set(), items = function (self)
				local classdef = g_Classes[self:ResolvePresetClass()]
				return classdef and classdef:GetTagsList()
			end,
			three_state = true, help = "Select only presets with ANY of the tags matching",
			no_edit = function(self) return self.list_mode or not IsKindOf(g_Classes[self:ResolvePresetClass()], "PresetWithTags") end, },
		{ id = "items_list", editor = "string_list", name = "List items", default = {}, item_default = "", items = function(self)
				local preset_class = self:ResolvePresetClass()
				return preset_class and PresetsCombo(preset_class, nil, "<none>")()
			end,
			no_edit = function(self) return not self.list_mode end, 
			add_prop = true, prop_default = 100, prop_key = "weight", value_key = "id", prop_min = 1, },
		{ id = "filter", name = "Filter", editor = "script", default = false, class = "ScriptConditionList", params = function(self)
				local parent = GetParentTableOfKind(self, "PresetTemplateClass")
				return parent and parent:GetParams(self.prop_id or "preset") or "preset, instance"
			end, },
	},
}

function BaseGeneratorPresetId:GetItemListStr()
	local items = {}
	for i, item in ipairs(self.items_list) do
		items[i] = string.format("%s (%d)", item.id, item.weight)
	end
	return string.format(" among:\n\t%s", table.concat(items, "\n\t"))
end

function BaseGeneratorPresetId:GetFilterGroupStr()
	if (self.group or "") == "" then
		return ""
	end
	return string.format(" (%s)", self.group)
end

function BaseGeneratorPresetId:GetFilterTagsStr()
	if not next(self.filter_tags) then
		return ""
	end
	local tags = table.keys(self.filter_tags, true)
	local tag_str = {}
	local has_neg
	for tag, value in sorted_pairs(self.filter_tags) do
		has_neg = has_neg or not value
	end
	for tag, value in sorted_pairs(self.filter_tags) do
		tag_str[#tag_str + 1] = has_neg and string.format("%s = %s", tag, tostring(value)) or tag
	end
	return string.format(" [%s]", table.concat(tag_str, ", "))
end

local MatchThreeStateSet = MatchThreeStateSet

function BaseGeneratorPresetId:FilterPreset(preset, instance, ...)
	local cond = preset.generation_condition
	if cond and not cond(preset, instance, ...) then
		return
	end
	local filter = self.filter
	if filter and not filter(preset, instance, ...) then
		return
	end
	local can_add = preset.CanAdd
	if can_add and not can_add(preset, instance, ...) then
		return
	end
	return MatchThreeStateSet(preset.tags, self.filter_tags)
end

function BaseGeneratorPresetId:HasFilter(classdef)
	local filter = self.filter or return_true
	if filter ~= return_true then return true end
	local can_add = classdef.CanAdd or return_true
	if can_add ~= return_true then return true end
	return IsKindOf(classdef, "PresetGeneration")
end
	
DefineClass.TemplateGeneratorPresetId = {
	__parents = { "BaseGeneratorPresetId"},
	PropEditor = "preset_id",
	ValueText = Untranslated("random preset"),
	EditorName = "Property random preset",
}

function TemplateGeneratorPresetId:Generate(template, instance, seed, ...)
	local prop_id = self.prop_id
	if not prop_id then return end
	local preset_class = GetPropPresetClass(template:GetTemplateClass(), prop_id)
	local preset_classdef = g_Classes[preset_class]
	local preset
	seed = seed or InteractionRand(nil, "generator")
	if self.list_mode then
		local global_map = preset_classdef.GlobalMap and _G[preset_classdef.GlobalMap]
		assert(global_map, "Predefined list mode should only be used on presets with global map!")
		if not global_map then
			return "No valid preset"
		end
		local items = self.items_list
		if self:HasFilter(preset_classdef) then
			items = {}
			for _, item in ipairs(self.items_list) do
				local preset_i = global_map[item.id]
				if self:FilterPreset(preset_i, instance, ...) then
					items[#items + 1] = item
				end
			end
		end
		local item = table.weighted_rand(items, "weight", seed)
		if not item then return "No valid preset" end
		if item.id == "<none>" then return end
		preset = global_map[item.id]
	else
		local items = PresetGenerationArray(preset_class, self.group)
		if self:HasFilter(preset_classdef) then
			table.shuffle(items, seed)
			local tags = next(self.filter_tags) and self.filter_tags
			for _, preset_i in ipairs(items) do
				if self:FilterPreset(preset_i, instance, ...) then
					preset = preset_i
					break
				end
			end
		else
			preset = table.rand(items, seed)
		end
	end
	if not preset then return "No valid preset" end
	instance:SetProperty(prop_id, preset.id)
	
	template:ApplyGeneratorInfluencer(preset, instance, ...)
end

function TemplateGeneratorPresetId:GetValueText()
	local parent = GetParentTableOfKind(self, "PresetTemplateClass")
	local preset_class = GetPropPresetClass(parent and parent:GetTemplateClass(), self.prop_id)
	
	if self.list_mode then
		return string.format("random %s%s", preset_class, self:GetItemListStr())
	else
		return string.format("random %s%s%s", preset_class, self:GetFilterGroupStr(), self:GetFilterTagsStr())
	end
end


----- TemplateGeneratorPresetIdList

DefineClass.TemplateGeneratorPresetIdList = {
	__parents = { "BaseGeneratorPresetId" },

	properties = {
		{ id = "add_values", name = "Add values", editor = "bool", default = false },
		{ id = "amount", name = "Amount", editor = "range", default = range(0, 1), min = 0 },
	},
	PropEditor = "preset_id_list",
	ValueText = Untranslated("random preset list"),
	EditorName = "Property random preset list",
	EditorView = Untranslated("<style GedIdentifier><PropName></style> <if(add_values)>+</if>= <ValueText>"),
}

function TemplateGeneratorPresetIdList:Generate(template, instance, seed, ...)
	local prop_id = self.prop_id
	if not prop_id then return end
	local preset_class = GetPropPresetClass(template:GetTemplateClass(), prop_id)
	local preset_classdef = g_Classes[preset_class]
	local min, max = self.amount.from, self.amount.to
	seed = seed or InteractionRand(nil, "generator")
	local num
	num, seed = BraidRandom(seed, min, max)
	if num == 0 then return end
	
	local items
	local list = {}
	if self.list_mode then
		local global_map = preset_classdef.GlobalMap and _G[preset_classdef.GlobalMap]
		assert(global_map, "Predefined list mode should only be used on presets with global map!")
		if not global_map then
			return "No valid preset"
		end
		if self:HasFilter(preset_classdef) then
			items = {}
			for _, item in ipairs(self.items_list) do
				local preset = global_map[item.id]
				if self:FilterPreset(preset, instance, ...) then
					items[#items + 1] = item
				end
			end
			if #items == 0 then return "No valid preset" end
		else
			items = table.icopy(self.items_list)
		end
		for i=1,num do
			local item, idx
			item, idx, seed = table.weighted_rand(items, "weight", seed)
			if not item then break end
			if item.id ~= "<none>" then
				list[#list + 1] = item.id
			end
			table.remove_rotate(items, idx)
		end
	else
		local items = PresetGenerationArray(preset_class, self.group)
		if self:HasFilter(preset_classdef) then
			table.shuffle(items, seed)
			local tags = next(self.filter_tags) and self.filter_tags
			for _, preset in ipairs(items) do
				if self:FilterPreset(preset, instance, ...) then
					list[#list + 1] = preset.id
					if #list == num then
						break
					end
				end
			end
		else
			for i=1,num do
				local preset, idx
				preset, idx, seed = table.rand(items, seed)
				if not preset then break end
				list[#list + 1] = preset.id
				table.remove_rotate(items, idx)
			end
		end
	end
	if self.add_values then
		local new_list = table.copy(instance:GetProperty(prop_id))
		for idx, id in ripairs(list) do
			if table.find(new_list, id) then
				table.remove(list, idx) -- so list contains only the items actually added, and not already present
			else
				table.insert(new_list, id)
			end
		end
		instance:SetProperty(prop_id, new_list)
	else
		instance:SetProperty(prop_id, list)
	end
	
	if preset_classdef.ApplyToGeneratedInstance then
		local preset_map
		if self.group == "" then
			preset_map = _G[preset_classdef.GlobalMap]
		else
			preset_map = Presets[preset_class][self.group]
		end
		assert(preset_map)
		if preset_map then
			for _, id in ipairs(list) do
				template:ApplyGeneratorInfluencer(preset_map[id], instance, ...)
			end
		end
	end
end

function TemplateGeneratorPresetIdList:GetValueText()
	local parent = GetParentTableOfKind(self, "PresetTemplateClass")
	local preset_class = GetPropPresetClass(parent and parent:GetTemplateClass(), self.prop_id)
	
	local add_text = self.add_values and "add " or ""
	if self.list_mode then
		return string.format("%s(%d-%d) random %s%s", add_text, self.amount.from, self.amount.to, preset_class, self:GetItemListStr())
	else
		return string.format("%s(%d-%d) random %s%s%s", add_text, self.amount.from, self.amount.to, preset_class, self:GetFilterGroupStr(), self:GetFilterTagsStr())
	end
end

function TemplateGeneratorPresetIdList:OverwritesPropValue()
	return not self.add_values
end

function TemplateGeneratorPresetIdList:GetError()
	if self.amount.from == 0 and self.list_mode and table.find_value(self.items_list, "id", "<none>") then
		return "Zero items can be picked from the list, which also contains <none> entries.\nWhile this is technically okay, a 1-x range should be used for clarity."
	end
end

----- TemplateGeneratorCopy

DefineClass.TemplateGeneratorCopy = {
	__parents = { "TemplateGenerator", },
	properties = {
		{ id = "copy_from", name = "Run generators from", editor = "preset_id", default = false, preset_class = function(self, a, b) return GetParentTableOfKind(self, "PresetTemplate").class end},
	},
	EditorName = "Run generators from template",
	EditorView = Untranslated("Run generators from template <copy_from>"),
	ContainerClass = "TemplateGenerator",
}

function TemplateGeneratorCopy:Generate(template, instance, seed, ...)
	if not self.copy_from then return end
	
	local class = g_Classes[template.class]
	local global_map = class and _G[class.GlobalMap]
	if not global_map then return string.format("%s: Class must have GlobalMap", template.class or " ") end
	local copy_from = global_map[self.copy_from]
	if not copy_from then return string.format("%s is not a valid instance of class %s", self.copy_from, template.class) end

	for _, generator in ipairs(copy_from) do
		local err = generator:Generate(template, instance, seed, ...)
		if err then
			return string.format("sub-item %s: %s", generator:LogName(), err)
		end
	end
end

function TemplateGeneratorCopy:GetError()
	if not self.copy_from then
		return "Select template to run generators from."
	end
end

----

DefineClass.TemplateGeneratorClass = {
	__parents = { "TemplateGeneratorProp", },

	PropEditor = "class",
	ValueText = Untranslated("random class"),
	EditorName = "Property random class",
}

function TemplateGeneratorClass:Generate(template, instance, seed, ...)
	local prop_id = self.prop_id
	if prop_id then
		local classes = g_Classes
		local target_class = template:GetTemplateClass()
		local classdef = classes[target_class]
		local items = GedGetClassItems(classdef, prop_id)
		local class = ChooseRandomItem(items, seed or "generator", function(class) return classes[class] end)
		if not class then return "no valid class" end
		instance:SetProperty(prop_id, class)
	end
end

function TemplateGeneratorClass:GetValueText()
	local parent = GetParentTableOfKind(self, "PresetTemplateClass")
	local base_class = GetClassPropMeta(parent and parent:GetTemplateClass(), self.prop_id, "base_class")
	return string.format("random %s class", base_class)
end

----- TemplateGeneratorNumberRange

DefineClass.TemplateGeneratorNumberRange = {
	__parents = { "TemplateGeneratorProp", },

	properties = {
		{ id = "from", name = "From", editor = "number", default = 0, scale = function(self) return self:GetTemplatePropMeta("scale") end, min = function(self) return self:GetTemplatePropMeta("min") end, max = function(self) return self:GetTemplatePropMeta("max") end },
		{ id = "to", name = "To", editor = "number", default = 0, scale = function(self) return self:GetTemplatePropMeta("scale") end, min = function(self) return self:GetTemplatePropMeta("min") end, max = function(self) return self:GetTemplatePropMeta("max") end },
	},
	PropEditor = "number",
	ValueText = Untranslated("<from>-<to>"),
	EditorName = "Property random number",
}

function TemplateGeneratorNumberRange:Generate(template, instance, seed, ...)
	local prop_id = self.prop_id
	if prop_id then
		local rand = seed and LerpRandRange(xxhash(seed, prop_id), self.from, self.to) or InteractionRandRange(self.from, self.to, "TemplateGeneratorNumberRange")
		instance:SetProperty(prop_id, rand)
	end
end


----- TemplateGeneratorCode

DefineClass.TemplateGeneratorCode = {
	__parents = { "TemplateGenerator", },

	properties = {
		{ name = "Name", id = "name", editor = "text", default = "", },
		{ name = "Generate", id = "generate", editor = "func", default = empty_func, 
			params = function (self)
				local parent = GetParentTableOfKind(self, "PresetTemplateClass")
				return parent and parent:GetParams("template, seed") or "template, seed, instance"
			end, },
	},
	EditorView = Untranslated("<style GedHighlight>Code</style><opt(name,': ','')>"),
	EditorName = "Code",
}

function TemplateGeneratorCode:Generate(template, instance, seed, ...)
	return self.generate(template, seed, instance, ...)
end


----- TemplateGeneratorScript

DefineClass.TemplateGeneratorScript = {
	__parents = { "TemplateGeneratorProp", },
	
	properties = {
		{ name = "Generate", id = "generate", editor = "script", default = false, 
			params = function (self)
				local parent = GetParentTableOfKind(self, "PresetTemplateClass")
				return parent and parent:GetParams("template, seed") or "template, seed, instance"
			end, },
	},
	EditorName = "Script",
}

function TemplateGeneratorScript:GetValueText()
	return Untranslated(self.generate and TTranslate(Untranslated{"<u(EditorView)>"}, self.generate) or "")
end

function TemplateGeneratorScript:Generate(template, instance, seed, ...)
	instance[self.prop_id] = self.generate(template, seed, instance, ...)
end


----

DefineClass.TemplateGeneratorComment = {
	__parents = { "TemplateGenerator", },

	properties = {
		{ name = "Comment", id = "comment", editor = "text", default = "", lines = 3, max_lines = 10 },
	},
	EditorView = Untranslated("<style GedComment>-- <comment></style>"),
	EditorName = "Comment",
}


----- PresetWithCondition, PresetGeneration

DefineClass.PresetWithCondition = {
	__parents = { "Preset" },

	properties = {
		{ category = "Condition", id = "condition", name = "Condition", 
			editor = "script", default = return_true, class = "ScriptConditionList", params = function(self) return self.ConditionParams end },
	},
	ConditionParams = "self, obj",
	NoInstances = true,
}

DefineClass.PresetGeneration = {
	__parents = { "Preset" },

	properties = {
		{ category = "Generation", id = "use_in_generation", name = "Use in generation", editor = "bool", default = true, },
		{ category = "Generation", id = "generation_condition", name = "Condition", 
			editor = "script", default = return_true, class = "ScriptConditionList", params = function(self) return self.ConditionParams end },
	},
	ConditionParams = "self, obj",
	NoInstances = true,
}


----- global

function PresetWithConditionArray(class, func, ...)
	return ForEachPreset(class, function(preset, group, presets, func, ...)
		local cond = preset.condition
		if (not cond or cond(preset, ...)) and (not func or func(preset, group, ...)) then
			presets[#presets + 1] = preset
		end
	end, {}, func, ...)
end

function PresetGenerationArray(preset_class, group, filter, ...)
	return PresetGroupArray(preset_class, (group or "") ~= "" and group, function(preset, group, filter, ...)
		return preset.use_in_generation ~= false and (not filter or filter(preset, group, ...))
	end, filter, ...)
end

function ChooseRandomPreset(preset_class, group, seed, filter, ...)
	local presets = PresetGenerationArray(preset_class, group)
	if IsKindOf(preset_class, "PresetGeneration") then
		return ChooseRandomItem(presets, seed, function(preset, filter, ...)
			local cond = preset.generation_condition
			return (not cond or cond(preset, ...)) and (not filter or filter(preset, ...))
		end, filter, ...)
	end
	return ChooseRandomItem(presets, seed, filter, ...)
end

function ChooseRandomItem(items, seed, filter, ...) -- modifies order of items
	if type(seed) == "string" then seed = InteractionRand(nil, seed) end
	seed = seed or InteractionRand(nil, "ChooseRandomItem")
	table.shuffle(items, seed)
	for _, item in ipairs(items) do
		if item and (not filter or filter(item, ...)) then
			return item
		end
	end
end

local PropMetaCache = {}
function GetClassPropMeta(class_name, prop_id, field)
	if not class_name then return end
	local cache = PropMetaCache[class_name]
	if not cache then
		cache = {}
		PropMetaCache[class_name] = cache
	end
	local prop_meta = cache[prop_id]
	local class = g_Classes[class_name]
	if prop_meta == nil then
		prop_meta = class and class:GetPropertyMetadata(prop_id) or false
		cache[prop_id] = prop_meta
	end
	if not field or not prop_meta then
		return prop_meta
	end
	return prop_eval(prop_meta[field], class, prop_meta)
end

function GetPropPresetClass(class_name, prop_id)
	return GetClassPropMeta(class_name, prop_id, "preset_class")
end


----- TemplateGeneratorValidate

DefineClass.TemplateGeneratorValidate = {
	__parents = { "TemplateGenerator", },

	properties = {
		{ id = "validate", name = "Validate", editor = "script", default = false, class = "ScriptConditionList", params = ResolveParentParams("instance"), },
		{ id = "GetGenerationError", name = "Error", editor = "script", default = empty_func, class = "ScriptErrorList", params = ResolveParentParams("instance"), },
	},
	EditorView = Untranslated("Validate result"),
	EditorName = "Validate result",
}

function TemplateGeneratorValidate:Generate(template, instance, seed, ...)
	local validate = self.validate
	if validate and not validate(instance, ...) then
		return "validate"
	end
	local err = self.GetGenerationError(instance, ...)
	if err then
		return err
	end
end

----- Log

LogIndentMethod(PresetTemplate, "GenerateInstance")
LogIndentMethod(PresetTemplate, "GenerateRandomInstances")
LogIndentMethod(PresetTemplateClass, "GenerateInstance")

----

DefineClass.TemplateGeneratorInfluencer = {
	__parents = { "PropertyObject", },
	ApplyToGeneratedInstance = empty_func, -- function TemplateGeneratorInfluencer:ApplyToGeneratedInstance(instance, template, ...)
	CanAdd = return_true, -- function TemplateGeneratorInfluencer:CanAdd(instance, ...)
}
	
RecursiveCallMethods.ApplyToGeneratedInstance = true

----