DefineClass.PresetWithAddRemove = {
	__parents = { "Preset", },
	properties = {
		{ category = "Effects", id = "ScriptOnAdd",    name = "OnAdd",    editor = "script", params = PropGetter("AddRemoveParams"), default = empty_func },
		{ category = "Effects", id = "ScriptOnRemove", name = "OnRemove", editor = "script", params = PropGetter("AddRemoveParams"), default = empty_func },
	},
	NoInstances = true,
	AddRemoveParams = "self, owner, reason, source",
}

function PresetWithAddRemove:OnAdd(...)
	return self:ScriptOnAdd(...)
end

function PresetWithAddRemove:OnRemove(...)
	return self:ScriptOnRemove(...)
end