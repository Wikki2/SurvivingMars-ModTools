----- Tracked Values
--
-- Tracked values are kept up to date by re-evaluating them upon certain messages /
-- message reactions, and invoke a notify callback when their value changes. They are
-- used for effects of the type "Frozen buildings suffer 1 damage per second" - the DPS
-- gameplay modifier is added or removed whenever the "frozen" condition changes value.
--
-- A tracked value is instanced, and attached to an owner object. It can then update on
-- message reactions of that object.
--
-- The simplest tracked value is re-evaluated by invoking a script expression.

DefineClass.TrackedValue = {
	__parents = { "PropertyObject" },
	properties = {
		{ category = "General", id = "ReevaluateEvents", editor = "preset_id_list", default = false, preset_class = "MsgDef", 
			preset_filter = function(preset, obj)
				local tracked_list = GetParentTable(obj, "TrackedObjectList")
				local is_obj_condition = tracked_list and (obj == tracked_list.StaticCondition or obj == tracked_list.DynamicCondition)
				return preset.Target == (is_obj_condition and tracked_list.ObjectClass or obj.DependentObjectClass)
			end,
			sort_order = 1000, -- appear after all properties that define how the value is evaluated
			help = "Specify a list of message reactions upon which to re-evaluate the tracked value.",
		},
	},
	NoInstances = false,
	
	-- settings/overrides
	DependentObjectClass = false, -- define in subclasses
	Evaluate = empty_func,
	
	-- parameters
	dependent_object = false,
	extra_parameters = false,
	notify_target = false,
	
	-- state
	value = false,
}

function TrackedValue:OnEditorNew()
	assert(self.Evaluate ~= empty_func, "Evaluate must be defined in each subclass")
end

function TrackedValue:Reevaluate()
	local old_value = self.value
	local value = self:Evaluate(self.dependent_object, unpack_params(self.extra_parameters))
	assert(not IsKindOf(self, "TrackedObjectList") == (type(value) ~= "table"))
	if value ~= old_value then
		self.value = value
		self:OnValueChanged(value, old_value)
	end
end

function TrackedValue:StartTracking()
	--assert(self.Instance) -- TODO: Nested objects are not marked as instances
	assert(not self.ReevaluateEvents or IsKindOf(self.dependent_object, "ReactionObject"))
	
	self.value = self:Evaluate(self.dependent_object, unpack_params(self.extra_parameters))
	assert(not IsKindOf(self, "TrackedObjectList") == (type(self.value) ~= "table"))
	
	ForEachPresetInList("MsgDef", self.ReevaluateEvents, function(msgdef, dependent_object)
		dependent_object:AddEventReaction(msgdef.id, self, self.Reevaluate)
	end, self.dependent_object)
end

function TrackedValue:StopTracking()
	self.dependent_object:RemoveReactions(self)
end

function TrackedValue:OnValueChanged(value, old_value)
	local target = self.notify_target
	if target then
		target:OnTrackedValueChanged(self, value, old_value)
	end
end


----- TrackedCondition / TrackedScriptCondition

DefineClass("TrackedCondition", "TrackedValue")

DefineClass.TrackedScriptConditionBase = {
	__parents = { "TrackedCondition" },
	properties = {
		{ category = "General", id = "Value", editor = "script", default = return_true, class = "ScriptConditionList",
			help = "The condition to be tracked (re-evaluated whenever any of the events below triggers).",
			params = function(obj) return obj.ScriptParams end,
		},
	},
	ScriptParams = "object", -- to override script parameters in child classes
}

function TrackedScriptConditionBase:Evaluate(obj, ...)
	return self.Value(obj, ...)
end

DefineClass("TrackedScriptCondition", "TrackedScriptConditionBase")

----- TrackedExpression

DefineClass.TrackedExpression = {
	__parents = { "TrackedValue" },
	properties = {
		{ category = "General", id = "Value", editor = "expression", default = empty_func,
			help = "The expression to be tracked (re-evaluated whenever any of the events below triggers).",
		},
	},
}

function TrackedExpression:Evaluate(obj, ...)
	return self.Value(obj, ...) or 0
end


----- TrackedObjectList
--
-- A dynamically evaluated list of objects, for which changes are tracked and OnObjAdded/OnObjRemoved callbacks are called.
--
-- The list of object can be evaluated in a different way by different subclasses. The most common tracked list class evaluates
-- to all objects from a player's label, which satisfy certain conditions.

DefineClass.TrackedObjectList = {
	__parents = { "TrackedValue" },
}

function TrackedObjectList:OnObjAdded(obj)
	local target = self.notify_target
	if target then
		target:OnObjAdded(self, obj)
	end
end

function TrackedObjectList:OnObjRemoved(obj)
	local target = self.notify_target
	if target then
		target:OnObjRemoved(self, obj)
	end
end


----- TrackedLabelWithFilter
--
-- IMPORTANT NOTE: This class does not keep the resulting list in the .value member for performance purposes.

-- A base list is evaluated once - upon StartTracking. From there, changes can occur when the base list changes
-- (tracked via the AddedToLabel / RemovedFromLabel reaction events), or DynamicCondition for an object changes value.
DefineClass.TrackedLabelWithFilter = {
	__parents = { "TrackedObjectList" },
	properties = {
		category = "General", 
		{ id = "Labels", editor = "string_list", default = false, items = function() return BuildingLabelComboItems() end,
		  help = "The labels for the base object list (must not overlap!), which is then filtered by the conditions below.",
		},
		{ id = "StaticCondition", name = "Object static condition", editor = "script", class = "ScriptConditionList", params = "object", default = return_true, auto_expand = true,
		  help = "A filter condition that remains constant during gameplay, e.g. the building is in a certain radius around the Townhall (assuming it can't move or be destroyed).",
		},
		{ id = "DynamicCondition", name = "Object dynamic condition", editor = "nested_obj", base_class = "TrackedCondition", default = false, auto_expand = true,
		  help = "Filter condition that can change during gameplay, specified as a tracked value.",
		},
		
		{ id = "ReevaluateEvents", editor = false, }, -- we don't need custom reactions to respond to for updating the list
	},
	
	-- settings
	ObjectClass = false, -- define in subclasses
	
	-- state
	label_set = false, -- label => true, for faster checks
	tracked_values = false, -- object => instance of the DynamicCondition tracked value
}

function TrackedLabelWithFilter:OnEditorNew()
	assert(self.ObjectClass)
end

function TrackedLabelWithFilter:GetLabelsText()
	return (#self.Labels == 1 and "label " or "labels ") .. table.concat(self.Labels, ", ")
end

function TrackedLabelWithFilter:Evaluate(dependent_object, ...)
	assert(self.value == false) -- Evaluate must be called only once (ReevaluateEvents is false for tracked labels)
	assert(select("#", ...) == 0) -- TrackedLabelWithFilter ignores any extra parameters
	
	-- evaluate the base list, and track the dynamic condition for each entry
	self.tracked_values = {}
	self.label_set = {}
	for _, label in ipairs(self.Labels) do
		for _, obj in ipairs(dependent_object.labels[label]) do
			if self.StaticCondition(obj) then
				self:AddTrackedValue(obj)
			end
		end
		self.label_set[label] = true
	end
	
	-- subscribe for added/removed from label reactions
	dependent_object:AddEventReaction("AddedToLabel", self, self.AddedToLabel)
	dependent_object:AddEventReaction("RemovedFromLabel", self, self.RemovedFromLabel)
	return empty_table -- don't keep the actual list of objects, the OnObjAdded/OnObjRemoved calls are enough
end

function TrackedLabelWithFilter:StartTracking()
	assert(IsKindOf(self.dependent_object, "LabelContainer") and IsKindOf(self.dependent_object, "ReactionObject"))
	return TrackedValue.StartTracking(self)
end

function TrackedLabelWithFilter:StopTracking()
	if not self.DynamicCondition then
		local labels = self.dependent_object.labels
		for _, label in ipairs(self.Labels) do
			for _, obj in ipairs(labels[label]) do
				if self.StaticCondition(obj) then
					self:OnObjRemoved(obj)
				end
			end
			self.label_set[label] = true
		end
	else
		for obj, tracked_value in pairs(self.tracked_values) do
			if tracked_value.value then
				self:OnObjRemoved(obj)
			end
			tracked_value:StopTracking()
		end
		table.clear(self.tracked_values)
	end
	TrackedValue.StopTracking(self)
end

function TrackedLabelWithFilter:AddTrackedValue(obj)
	assert(not self.tracked_values[obj], "Labels used in TrackedLabelWithFilter must not overlap!")
	if not self.DynamicCondition then
		self:OnObjAdded(obj)
		return
	end
	
	local condition = self.DynamicCondition:CreateInstance{ dependent_object = obj, notify_target = self }
	condition:StartTracking()
	self.tracked_values[obj] = condition
	if condition.value then
		self:OnObjAdded(obj)
	end
end

function TrackedLabelWithFilter:RemoveTrackedValue(obj)
	local tracked_value = self.tracked_values[obj]
	assert(not self.DynamicCondition or tracked_value)
	if not tracked_value then -- no DynamicCondition present
		self:OnObjRemoved(obj)
		return
	end
	
	if tracked_value.value then
		self:OnObjRemoved(obj)
	end
	tracked_value:StopTracking()
	self.tracked_values[obj] = nil
end

function TrackedLabelWithFilter:AddedToLabel(dependent_object, obj, label)
	if self.label_set[label] and self.StaticCondition(obj) then
		self:AddTrackedValue(obj)
	end
end

function TrackedLabelWithFilter:RemovedFromLabel(dependent_object, obj, label)
	if self.label_set[label] and self.StaticCondition(obj) then
		self:RemoveTrackedValue(obj)
	end
end

function TrackedLabelWithFilter:OnTrackedValueChanged(tracked_value, value, old_value)
	local obj = tracked_value.dependent_object
	assert(self.StaticCondition(obj), "The static condition must NOT change its value.")
	if value then
		self:OnObjAdded(obj)
	else
		self:OnObjRemoved(obj)
	end
end
