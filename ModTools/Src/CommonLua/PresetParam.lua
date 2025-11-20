DefineClass.PresetParam = {
	__parents = { "PropertyObject", },
	properties = {
		{ id = "Name", editor = "text", default = false, validate = function(self, value) ValidateIdentifier(self, value) end, },
		{ id = "Value", editor = "number", default = 0, },
		{ id = "Tag", editor = "text", translate = false, read_only = true, default = "", help = "Paste this tag into texts to display the parameter's value.", },
	},
	EditorView = Untranslated("Param <Name> = <Value>"),
	Type = "number",
}

function PresetParam:GetTag()
	return "<" .. (self.Name or "") .. ">"
end

function PresetParam:GetError()
	if not self.Name then
		return "Please name your parameter."
	end
end

DefineClass.PresetParamNumber = {
	__parents = { "PresetParam", },
	properties = {
		{ id = "Value", editor = "number", default = 0, },
	},
	EditorName = "New Param (number)",
}

DefineClass.PresetParamClass = {
	__parents = { "PresetParam", },
	properties = {
		{ id = "Value", editor = "class", default = false, base_class = "PropertyObject" },
	},
	EditorName = "New Param (class)",
}

DefineClass.PresetParamT = {
	__parents = { "PresetParam", },
	properties = {
		{ id = "Value", editor = "text", translate = true, default = "", },
	},
	EditorName = "New Param (text (T))",
}

DefineClass.PresetParamDistance = {
	__parents = { "PresetParam", },
	properties = {
		{ id = "Value", editor = "number", default = 0, scale = "m" },
	},
	EditorView = Untranslated("Param <Name> = <FormatScale(Value,'m')>m"),
	EditorName = "New Param (distance)",
}

function PresetParamDistance:GetTag()
	return "<FormatScale(" .. (self.Name or "") .. ",'m')>"
end

DefineClass.PresetParamPercent = {
	__parents = { "PresetParam", },
	properties = {
		{ id = "Value", editor = "number", default = 0, scale = "%" },
	},
	EditorView = Untranslated("Param <Name> = <Value>%"),
	EditorName = "New Param (percent)",
}

function PresetParamPercent:GetTag()
	return "<" .. (self.Name or "") .. ">%"
end

DefineClass.PresetParamPresetIdList = {
	__parents = { "PresetParam" },
	properties = {
		{ id = "Value", editor = "preset_id_list", default = {},
			preset_class = function(obj) return obj.PresetClass end, 
			preset_group = function(obj) return obj.PresetGroup end, },
		{ id = "PresetClass", name = "Preset class", editor = "class", default = "",
			base_class = "Preset", filter = function(name, class)
				return class.AppearInPresetId
			end,
		},
		{ id = "PresetGroup", name = "Preset group", editor = "choice", default = false,
			help = "Restricts the choice to the specified group of the preset class.",
			items = function(obj)
				local class = g_Classes[obj.PresetClass]
				local preset_class = class.PresetClass or obj.PresetClass
				return class and PresetGroupsCombo(preset_class) or empty_table
			end,
			no_edit = function(obj) -- disable group restriction for classes with uneditable "Group" property
				local class = g_Classes[obj.PresetClass]
				return not class or IsPresetWithConstantGroup(class)
			end,
		},
	},
	EditorView = Untranslated("Param <Name> (preset id list)"),
	EditorName = "New Param (preset id list)",
}

function PickParam(root, obj, prop_id, ged)
	local preset = IsKindOf(obj,"Preset") and obj or GetParentTableOfKind(obj, "Preset")
	local param_obj = preset and preset.Parameters
	local params = {}
	local params_to_num = {}
	for _,item in ipairs(param_obj) do
		if item.Name then
			params[#params + 1] = item.Name
			params_to_num[item.Name] = item.Value
		end
	end
	
	if #params == 0 then
		ged:ShowMessage("Error", "There are no Parameters defined for the parent Preset.")
		return
	end
	
	local pick = obj.param_bindings and obj.param_bindings[prop_id] or params[1]
	if #params > 1 then
		pick = ged:WaitUserInput("Select Param", pick, params)
		if not pick then return end
	end
	obj.param_bindings = obj.param_bindings or {}
	obj.param_bindings[prop_id] = pick
	obj:SetProperty(prop_id, params_to_num[pick])
	GedForceUpdateObject(obj)
	ObjModified(obj)
	ObjModified(root)
end

local function PresetParamOnAfterEditorNew(obj, parent, ged)
	local preset = IsKindOf(obj, "Preset") and obj or GetParentTableOfKindNoCheck(obj, "Preset")
	if not preset then
		return
	end
	if obj:IsKindOf("PresetParam") then
		local preset_param_cache = g_PresetParamCache[preset] or {}
		preset_param_cache[obj.Name] = obj.Value
		g_PresetParamCache[preset] = preset_param_cache
	end
end

local function PresetParamOnEditorSetProperty(obj, prop_to_change, prev_value, ged)
	local preset = ged.selected_object
	if not preset then return end
	
	if obj:IsKindOf("PresetParam") then
		local preset_param_cache = g_PresetParamCache[preset] or {}
		
		if prop_to_change == "Value" then
			preset:ForEachSubObject(function(subobj, parents, key, param_name, new_value)
				for prop, param in pairs(subobj.param_bindings) do
					if param == param_name then
						subobj:SetProperty(prop, new_value)
						ObjModified(subobj)
					end
				end
			end, obj.Name, obj.Value)
		elseif prop_to_change == "Name" then
			preset:ForEachSubObject(function(subobj, parents, key, new_name, old_name)
				for prop, param in pairs(subobj.param_bindings) do
					if param == old_name then
						subobj.param_bindings[prop] = new_name
						ObjModified(subobj)
					end
				end
			end, obj.Name, prev_value)
			
			preset_param_cache[prev_value] = nil
		end
		
		preset_param_cache[obj.Name] = obj.Value
		g_PresetParamCache[preset] = preset_param_cache
	elseif obj.param_bindings and obj.param_bindings[prop_to_change] then
		obj.param_bindings[prop_to_change] = nil
		if not next(obj.param_bindings) then
			obj.param_bindings = nil
		end
	end
end

local function PresetParamOnEditorDelete(obj, parent, ged)
	local preset = ged.selected_object
	if not preset then return end
	
	if obj:IsKindOf("PresetParam") then
		preset:ForEachSubObject(function(subobj, parents, key, deleted_param)
			for prop, param in pairs(subobj.param_bindings) do
				if param == deleted_param then
					subobj.param_bindings[prop] = nil
					if not next(subobj.param_bindings) then
						obj.param_bindings = nil
					end
					ObjModified(subobj)
				end
			end
		end, obj.Name)
		
		if g_PresetParamCache[preset] then
			g_PresetParamCache[preset][obj.Name] = nil
		end
	end
end

function OnMsg.GedNotify(obj, method, ...)
	if method == "OnAfterEditorNew" then
		PresetParamOnAfterEditorNew(obj, ...)
	elseif method == "OnEditorSetProperty" then
		PresetParamOnEditorSetProperty(obj, ...)
	elseif method == "OnAfterEditorDelete" then
		PresetParamOnEditorDelete(obj, ...)
	end
end
