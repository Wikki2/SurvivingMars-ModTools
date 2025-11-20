----- Composite objects with components of base class CompositeClass that can be turned on and off
--
-- create the specific classes, setting their components and properties, using the Ged editor that will appear
-- properties of all components that have template = true in their metadata are editable in the Ged editor
-- use AutoResolveMethod to defind how to combine methods present in multiple components

const.ComponentsPropCategory = "Components"

AppendClassMembers.composite_properties = AppendClassMembers.properties
AutoResolveTables.composite_properties = "iappend_unique"

DefineClass.CompositeDef = {
	__parents = { "Preset" },
	properties = {
		{ category = "Preset", id = "object_class", name = "Object Class", editor = "class", default = "", base_class = function(self) return self.ObjectBaseClass end, inclusive = true },
		{ category = "Preset", id = "code", name = "Global Code", editor = "func", default = false, lines = 1, max_lines = 100, params = "",
			no_edit = function(self) return IsKindOf(self, "ModItem") end,
		},
	},
	
	-- Preset settings
	GeneratesClass = true,
	SingleFile = false,
	GedShowTemplateProps = true,
	ShowUnusedPropertyWarnings = true,
	NoInstances = true,
	
	-- CompositeDef settings
	ObjectBaseClass = false,
	ComponentClass = false,
	
	components_cache = false,
	components_sorting = false,
	properties_cache = false,
	
	EditorViewPresetPostfix = Untranslated(" <style GedHighlight><object_class></style>"),
	Documentation = "This is a preset that results in a composite class definition. You can look at it as a template from which objects are created.\n\nThe generated class will inherit the specified Object Class and all component classes.",
}

function CompositeDef.new(class, obj)
	local object = Preset.new(class, obj)
	object.object_class = CompositeDef.GetObjectClass(object)
	return object
end

function CompositeDef:GetObjectClass()
	return self.object_class ~= "" and self.object_class or self.ObjectBaseClass
end

ClassNonInheritableMembers.NotComponent = true
ClassNonInheritableMembers.exclusive_component_group = true

function CompositeDef:GetComponents(filter)
	if not self.ComponentClass then return empty_table end

	local components_cache = self.components_cache
	if not components_cache then
		local sorting_keys = {}
		components_cache = ClassDescendantsList(self.ComponentClass, function(classname, class, base_class, base_def, sorting_keys)
			if class.NotComponent or class:IsKindOf(base_class) or base_def:IsKindOf(classname)
				or IsKindOf(g_Classes[class.__generated_by_class or false], "CompositeDef") then
				return
			end
			if (class.ComponentSortKey or 0) ~= 0 then
				sorting_keys[classname] = class.ComponentSortKey
			end
			return true
		end, self.ObjectBaseClass, g_Classes[self.ObjectBaseClass], sorting_keys)
		local classdef = g_Classes[self.class]
		rawset(classdef, "components_cache", components_cache)
		rawset(classdef, "components_sorting", sorting_keys)
	end
	if filter == "active" then
		return table.ifilter(components_cache, function(_, component) return self:IsComponentActive(component) end)
	elseif filter == "inactive" then
		return table.ifilter(components_cache, function(_, component) return not self:IsComponentActive(component) end)
	end
	return components_cache
end

function CompositeDef:GetComponentsCombo(filter)
	local components = self:GetComponents(filter)
	local items = {}
	for i, classname in ipairs(components) do
		items[i] = { value = classname, text = classname:gsub(self.ObjectBaseClass, ""):gsub("Component", "") }
	end
	return items
end
	
function CompositeDef:IsComponentActive(component)
	local component_def = type(component) == "string" and g_Classes[component] or component
	if component_def.exclusive_component_group then
		return self:GetProperty(component_def.exclusive_component_group) == component
	else
		return self:GetProperty(component)
	end
end

function CompositeDef:GetProperties()
	local object_class = self:GetObjectClass()
	local object_def = g_Classes[object_class]
	assert(not object_class or object_def)
	if not object_def then
		return self.properties
	end
	local cache = self.properties_cache or {}
	if not cache[object_class] then
		local props, prop_data = {}, {}
		local function add_prop(prop, default, class, ignore_default_conflict)
			local data = prop_data[prop.id]
			if data then
				if not ignore_default_conflict then
					assert(data.default == default, string.format("Default value conflict for property '%s' in classes '%s' and '%s'", prop.id, prop_data[prop.id].class, class))
				end
				table.insert(data.owners, class)
				data.owners[class] = default
				return data.orig_meta
			end
			if prop.default ~= default then
				prop = table.copy(prop)
				prop.default = default
			end
			props[#props + 1] = prop
			local owners = {class}
			owners[class] = default
			prop_data[prop.id] = { default = default, class = class, orig_meta = prop, owners = owners }
			return prop
		end
		
		local components = self:GetComponents()
		local is_component_class = table.invert(components)
		
		for _, prop in ipairs(self.properties) do
			if prop.id ~= "code" then add_prop(prop, prop.default, self.class) end
		end
		local object_props = {}
		for _, prop in ipairs(object_def.properties) do
			if prop.template or prop.template ~= false and is_component_class[prop.defined_in] then
				add_prop(prop, object_def:GetDefaultPropertyValue(prop.id), object_def.class)
				object_props[prop.id] = true
			end
		end
		for _, prop in ipairs(object_def.composite_properties) do
			if prop.template or prop.template ~= false then
				add_prop(prop, prop.default, object_def.class)
			end
		end
		local exclusive_groups = {}
		for _, classname in ipairs(components) do
			local inherited = object_def:IsKindOf(classname)
			local component_def = g_Classes[classname]
			local help = component_def.Documentation
			if inherited then
				help = help and (help .. "\n") or ""
				help = help .. "Inherited from the base class"
			end
			local exclusive_group = component_def.exclusive_component_group
			if exclusive_group then
				local group_name = exclusive_group:gsub(self.ObjectBaseClass, ""):gsub("Component", "")
				if not exclusive_groups[exclusive_group] then
					exclusive_groups[exclusive_group] = {{text = "", value = false }}
					local default = object_def[exclusive_group] or false
					local prop = { category = const.ComponentsPropCategory, id = exclusive_group, name = group_name, editor = "choice", default = default, items = exclusive_groups[exclusive_group], component_group_flag = true }
					add_prop(prop, default, self.class)
				end
				local choice_name = classname:gsub(self.ObjectBaseClass, ""):gsub("Component", ""):gsub(group_name, "")
				table.insert(exclusive_groups[exclusive_group], {text = choice_name, value = classname })
				if inherited then
					local data = prop_data[exclusive_group]
					data.default = classname
					data.orig_meta.default = classname
					data.orig_meta.read_only = true
				end
			else
				local name = component_def.ComponentName or classname:gsub(self.ObjectBaseClass, ""):gsub("Component", "")
				local default = inherited or object_def[classname] or false
				local prop = { category = const.ComponentsPropCategory, id = classname, name = name, editor = "bool", default = default, read_only = inherited, help = help, component_flag = true }
				add_prop(prop, default, self.class)
			end
		end
		add_prop(table.find_value(self.properties, "id", "code"), self:GetDefaultPropertyValue("code"), self.class)
		for _, classname in ipairs(components) do
			if not object_def:IsKindOf(classname) then
				local component_def = g_Classes[classname]
				local component_group = component_def.exclusive_component_group
				for _, prop in ipairs(component_def.properties) do
					local component_prop = prop.defined_in == classname
					local template_prop = prop.template ~= false and (prop.template or component_prop)
					if template_prop then
						local orig_no_edit = prop.no_edit
						local orig_dont_save = prop.dont_save
						prop = table.copy(prop)
						prop.category = prop.category or classname
						local default_value = component_def:GetDefaultPropertyValue(prop.id)
						local initial_prop_add = prop_data[prop.id]
						local ignore_default_conflict = component_group or object_props[prop.id]
						prop = add_prop(prop, default_value, classname, ignore_default_conflict)
						local data = prop_data[prop.id]
						if component_group and initial_prop_add then
							prop.default = function(self, prop_meta)
								local owners = data.owners
								for _, owner in ipairs(owners) do
									if is_component_class[owner] then
										if self:IsComponentActive(owner) then
											return owners[owner]
										end
									else
										return owners[owner]
									end
								end
								return default_value
							end
						end
						if is_component_class[data.class] then
							local owners = data.owners
							local function IsHidden(self, prop)
								bp(prop.id == "is_snow_disabled")
								if component_prop then
									if not self:IsComponentActive(classname) then
										return true
									end
								else
									local set
									for _, owner in ipairs(owners) do
										if is_component_class[owner] then
											-- If the component inherits the prop
											if self:IsComponentActive(owner) then
												set = true
												break
											end
										elseif self:GetProperty(owner) then
											set = true
											break
										end
									end
									if not set then
										return true
									end
								end
							end
							prop.no_edit = function(self, prop, ...)
								if IsHidden(self, prop) then
									return true
								end
								return orig_no_edit
							end
							prop.dont_save = function(self, prop, ...)
								if IsHidden(self, prop) then
									return true
								end
								return orig_dont_save
							end
						end
					end
				end
				for _, prop in ipairs(component_def.composite_properties) do
					if prop.template then
						local orig_no_edit = prop.no_edit
						local orig_dont_save = prop.dont_save
						prop = table.copy(prop)
						prop.category = prop.category or classname
						prop = add_prop(prop, prop.default, classname)
						prop.no_edit = function(self, ...)
							bp(prop.id == "is_snow_disabled")
							if not self:IsComponentActive(classname) then
								return true
							end
							return orig_no_edit
						end
						prop.dont_save = function(self, ...)
							bp(prop.id == "is_snow_disabled")
							if not self:IsComponentActive(classname) then
								return true
							end
							return orig_dont_save
						end
					end
				end
			end
		end
		
		-- store the cache in the class, this auto-invalidates it on Lua reload
		rawset(g_Classes[self.class], "properties_cache", cache)
		rawset(cache, object_class, props)
		return props
	end
	
	return cache[object_class]
end

function CompositeDef:SetProperty(prop_id, value)
	local prop_meta = self:GetPropertyMetadata(prop_id)
	if prop_meta and prop_meta.template and prop_meta.setter then
		return prop_meta.setter(self, value, prop_id, prop_meta)
	end
	if table.find(self.properties, "id", prop_id) then
		return Preset.SetProperty(self, prop_id, value)
	end
	if value and table.find(self:GetComponents(), prop_id) and _G[prop_id]:HasMember("OnEditorNew") then
		_G[prop_id].OnEditorNew(self) -- OnEditorNew can initialize component property defaults of e.g. nested_obj/list component properties
	end	
	rawset(self, prop_id, value)
end

function CompositeDef:GetProperty(prop_id)
	local prop_meta = self:GetPropertyMetadata(prop_id)
	if prop_meta and prop_meta.template and prop_meta.getter then
		return prop_meta.getter(self, prop_id, prop_meta)
	end
	local value = Preset.GetProperty(self, prop_id)
	if value ~= nil then
		return value
	end
	return self:GetDefaultPropertyValue(prop_id, prop_meta)
end

function CompositeDef:OnEditorSetProperty(prop_id, old_value, ged)
	local prop_meta = self:GetPropertyMetadata(prop_id)
	if prop_meta and prop_meta.template and prop_meta.edited then
		return prop_meta.edited(self, old_value, prop_id, prop_meta)
	end
end

function CompositeDef:__toluacode(...)
	-- clear properties of the inactive components
	local properties = self:GetProperties()
	local find = table.find
	local rawget = rawget
	for _, classname in ipairs(self:GetComponents("inactive")) do
		for _, prop in ipairs(g_Classes[classname].properties) do
			if rawget(self, prop.id) ~= nil and not find(properties, "id", prop.id) then
				self[prop.id] = nil
			end
		end
	end
	return Preset.__toluacode(self, ...)
end

-- supports generating a different class for each DLC, including property values for this DLC; see PresetDLCSplitting.lua
-- return a table with <key, file_name> pairs to generate multiple companion files, where key = dlc
function CompositeDef:GetCompanionFilesList(save_path)
	local files = { }
	for _, prop in pairs(self:GetProperties()) do
		local save_in = prop.dlc or ""
		if not files[save_in] then
			-- GetSavePath depends on self.group and self.id
			files[save_in] = self:GetCompanionFileSavePath(prop.dlc and self:GetSavePath(prop.dlc) or save_path)
		end
	end
	return files
end

function CompositeDef:GenerateCompanionFileCode(code, dlc)
	local class_exists_err = self:CheckIfIdExistsInGlobal()
	if class_exists_err then
		return class_exists_err
	end
	
	code:appendf("UndefineClass('%s')\nDefineClass.%s = {\n", self.id, self.id)
	self:GenerateParents(code)
	self:AppendGeneratedByProps(code)
	self:GenerateFlags(code)
	self:GenerateConsts(code, dlc)
	code:append("}\n\n")
	self:GenerateGlobalCode(code)
end

function CompositeDef:GenerateParents(code)
	local object_class = self:GetObjectClass()
	
	local list = self:GetComponents("active")
	if #list > 0 then
		assert(list ~= self.components_cache)
		local object_def = g_Classes[object_class]
		assert(object_def)
		if object_def then
			list = table.ifilter(list, function(_, classname) return not object_def:IsKindOf(classname) end)
		end
	end
	if #list == 0 then
		code:appendf('\t__parents = { "%s" },\n', object_class)
		return
	end
	
	if next(self.components_sorting) then
		table.insert(list, 1, object_class)
		local sorting_keys = self.components_sorting
		table.stable_sort(list, function(class1, class2)
			return (sorting_keys[class1] or 0) < (sorting_keys[class2] or 0)
		end)
		code:append('\t__parents = { "')
	else
		code:appendf('\t__parents = { "%s", "', object_class)
	end
	code:append_table_concat(list, '", "')
	code:append('" },\n')
end

ClassNonInheritableMembers.composite_flags = true

function GetObjCompositeFlags(self, obj, flags)
	if not obj then return end
	for flag, set in pairs(obj.composite_flags) do
		assert(flags[flag] == nil)
		flags[flag] = set
	end
	for _, prop in ipairs(obj:GetProperties()) do
		if prop.template and prop.composite_flags then
			for _, flag in ipairs(prop.composite_flags) do
				local set = self:GetProperty(prop.id)
				if set ~= nil and not obj:IsDefaultPropertyValue(prop.id, prop, set) then
					assert(flags[flag] == nil)
					flags[flag] = set
				end
			end
		end
	end
	for _, prop in ipairs(obj.composite_properties) do
		if prop.template and prop.composite_flags then
			for _, flag in ipairs(prop.composite_flags) do
				local set = self:GetProperty(prop.id)
				if set ~= nil and prop.default ~= set then
					assert(flags[flag] == nil)
					flags[flag] = set
				end
			end
		end
	end
end

function CompositeDef:GenerateFlags(code)
	local object_def = g_Classes[self:GetObjectClass()]
	local flags = {}
	GetObjCompositeFlags(self, object_def, flags)
	for _, component in ipairs(self:GetComponents("active")) do
		GetObjCompositeFlags(self, g_Classes[component], flags)
	end
	if not next(flags) then
		return
	end
	code:append('\tflags = { ')
	for flag, set in sorted_pairs(flags) do
		code:appendf("%s = %s, ", flag, set and "true" or "false")
	end
	code:append('},\n')
end

function CompositeDef:IncludePropAs(prop, dlc)
	local id = prop.id
	if Preset:GetPropertyMetadata(id) or id == "code" or prop.composite_flags then
		return false
	end
	if not prop.dlc and not (dlc ~= "" and prop.dlc_override) or prop.dlc == dlc then
		if prop_eval(prop.dont_save, self, prop) then
			return false
		end
		return prop.maingame_prop_id or prop.id
	end
end

function CompositeDef:GenerateConsts(code, dlc)
	local props = self:GetProperties()
	code:append(#props > 0 and "\n" or "")
	local class = g_Classes[self:GetObjectClass()]
	for _, prop in ipairs(props) do
		local id = prop.id
		if prop.component_flag then
			if self:GetProperty(id) then
				code:append("\t", id, " = true,\n")
			end
		elseif prop.component_group_flag then
			local component = self:GetProperty(id)
			if component then
				code:append("\t", component, " = true,\n")
			end
		else
			local value = self[id]
			local include_as = value ~= nil and self:IncludePropAs(prop, dlc)
			if include_as and not class:IsDefaultPropertyValue(id, prop, value) then
				code:append("\t", include_as, " = ")
				code:appendv(value, 1, empty_table --[[ enable property injection ]])
				code:append(",\n")
			end
		end
	end
end

function CompositeDef:GenerateGlobalCode(code)
	if self.code and self.code ~= "" then
		code:append("\n")
		local name, params, body = GetFuncSource(self.code)
		if type(body) == "table" then
			for _, line in ipairs(body) do
				code:append(line, "\n")
			end
		elseif type(body) == "string" then
			code:append(body)
		end
		code:append("\n")
	end
	for _, classname in ipairs(self:GetComponents("active")) do
		local class = g_Classes[classname]
		if class.GenerateGlobalCode then
			class:GenerateGlobalCode(code, self)
		end
	end
end

function CompositeDef:GetObjectClassLuaFilePath(path)
	if self.save_in == "" then
		return string.format("Lua/%s/__%s.generated.lua", self.class, self.ObjectBaseClass)
	elseif self.save_in == "Common" then
		return string.format("CommonLua/Classes/%s/__%s.generated.lua", self.class, self.ObjectBaseClass)
	elseif self.save_in:starts_with("Libs/") then -- lib
		return string.format("CommonLua/%s/%s/__%s.generated.lua", self.save_in, self.class, self.ObjectBaseClass)
	else -- save_in is a DLC name
		return string.format("svnProject/Dlc/%s/Presets/%s/__%s.generated.lua", self.save_in, self.class, self.ObjectBaseClass)
	end
end

function CompositeDef:GetWarning()
	if not g_Classes[self.id] then
		return "The class for this preset has not been generated yet.\nIt needs to be saved before it can be used or referenced from elsewhere."
	end
end

function CompositeDef:GetError()
	for _, component in ipairs(self:GetComponents()) do
		if self[component] then
			local err = g_Classes[component].GetError(self)
			if err then
				return err
			end
		end
	end
end

function CompositeDef:EditorResolveEntity()
	local resolve_entity = table.get(g_Classes, self:GetObjectClass(), "EditorResolveEntity")
	return resolve_entity and resolve_entity(self)
end

function OnMsg.ClassesPreprocess(classdefs)
	for name, classdef in pairs(classdefs) do
		if classdef.__parents and classdef.__parents[1] == "CompositeDef" then
			classdefs[classdef.ObjectBaseClass].__hierarchy_cache = true
		end
	end	
end

function OpenCompositeDef(defs)
	return function(self)
		local def = table.get(_G, defs, self.class)
		if not def then
			print("No such definition:", self.class)
			return
		end
		def:OpenEditor()
	end
end

function GetCompositeEntity(self)
	local entity = IsValid(self) and self:GetEntity()
	if IsValidEntity(entity) then
		return entity
	end
	local class = self.id or self.class
	local classdef = g_Classes[class]
	if not classdef then return end
	entity = classdef.entity or classdef.class
	return IsValidEntity(entity) and entity
end

function GetCompositeSpots(self)
	local entity = GetCompositeEntity(self)
	if not entity then return {} end
	local spots = {{ value = false, text = "" }}
	local seen = {}
	local spbeg, spend = GetAllSpots(entity)
	for spot = spbeg, spend do
		local name = GetSpotName(entity, spot)
		if not seen[name] then
			seen[name] = true
			spots[#spots + 1] = { value = name, text = name }
		end
	end
	table.sortby_field(spots, "text")
	return spots
end

ComponentObjectClasses = {}
function OnMsg.ClassesPostprocess()
	ClassDescendants("CompositeDef", function(class_name, class)
		if IsKindOf(class, "ModItem") then return end
		
		local objclass = class.ObjectBaseClass
		local objdef = g_Classes[objclass]
		
		-- a) make GetComponents callable from the object class
		objdef.components_cache = false
		objdef.GetComponents = class.GetComponents
		objdef.ComponentClass = class.ComponentClass
		objdef.ObjectBaseClass = objclass
		objdef.CompositeDefClass = class_name
		
		if Platform.debug then
			objdef.AsyncCheatPreset = OpenCompositeDef(class.GlobalMap)
		end
		
		ComponentObjectClasses[objclass] = true
		
		Msg("CompositePrepareClass", objdef, class)
		
		-- b) add default property values for ALL component properites, so accessing them is fine from the object class
		local objprops = objdef.properties
		for _, prop in ipairs(class:GetProperties()) do
			local name = prop.id
			if objdef[name] == nil and not table.find(class.properties, "id", name) and not table.find(objprops, "id", name) then
				objdef[name] = class:GetDefaultPropertyValue(name, prop)
			end
		end
		
		-- c) add default component methods, so calling them is fine from the object class
		for _, component in ipairs(class:GetComponents()) do
			for name, member in pairs(g_Classes[component]) do
				if objdef[name] == nil and type(member) == "function" then
					local resolve_type = RecursiveCallMethods[name] or AutoResolveMethods[name]
					if resolve_type then
						objdef[name] = CombinedMethodDefault[resolve_type] or empty_func
					end
				end
			end
		end
	end)
	for object_class in sorted_pairs(ComponentObjectClasses) do
		ClassLeafDescendantsList(object_class, function(class_name, classdef)
			for required_class, status in sorted_pairs(classdef.component_require) do
				local inherited = classdef:IsKindOf(required_class) 
				if status and not inherited then
					assert(false, class_name .. " class is required to inherit " .. required_class)
				elseif not status and inherited then
					assert(false, class_name .. " class is forbidden to inherit " .. required_class)
				end
			end
		end)
	end
	MsgClear("CompositePrepareClass")
end

AutoResolveTables.component_require = "append"

----- Test/sample code below

--[[DefineClass.TestClass = {
	__parents = { "PropertyObject" },
	properties = {
		{ category = "General", id = "BaseProp1", editor = "text", default = "", translate = true, lines = 1, max_lines = 10, },
		{ category = "General", id = "BaseProp2", editor = "bool", default = true, },
	},
	Value = true,
	TestMethod = true,
}

DefineClass.TestClassComponent = {
	__parents = { "PropertyObject" }
}

DefineClass.TestClassComponent1 = {
	__parents = { "TestClassComponent" },
	properties = {
		{ id = "Component1Prop1", editor = "text", default = "", translate = true, lines = 1, max_lines = 10 },
		{ id = "Component1Prop2", editor = "bool", default = true },
	},
}

function TestClassComponent1:Value()
	return 1
end

function TestClassComponent1:TestMethod()
	return 1
end

DefineClass.TestClassComponent2 = {
	__parents = { "TestClassComponent" },
	properties = {
		{ id = "Component2Prop", editor = "number", default = 0 },
	},
}

function TestClassComponent2:Value()
	return 2
end

RecursiveCallMethods.Value = "+"
RecursiveCallMethods.TestMethod = "call"

DefineClass.TestCompositeDef = {
	__parents = { "CompositeDef" },
	
	-- composite def
	ObjectBaseClass = "TestClass",
	ComponentClass = "TestClassComponent",
	
	-- preset
	EditorMenubarName = "TestClass Composite Objects Editor",
	EditorMenubar = "Editors",
	EditorShortcut = "Ctrl-T",
	GlobalMap = "TestCompositeDefs",
}]]