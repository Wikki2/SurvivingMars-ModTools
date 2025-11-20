local hintColor = RGB(210, 255, 210)


----- ContinuousEffect

DefineClass.ContinuousEffect = {
	__parents = { "Effect" },
	RequiresInstance = true, -- true by default, turn it off for effects without state to reduce allocations
	NoInstances = true,
	CanApplyToClasses = false,
	
	OnReapply = empty_func,
}

function ContinuousEffect:CanApplyToClass(class)
	if #(self.CanApplyToClasses) == 0 then
		-- all classes are supported
		return true
	end
	
	for _, supported_class in ipairs(self.CanApplyToClasses) do
		if class == supported_class then
			return true
		end
	end
end

function ContinuousEffect:Execute(object, ...)
	self:ValidateObject(object)
	assert(IsKindOf(object, "ContinuousEffectsOwner"))
	return object:StartEffect(self, ...)
end

function ContinuousEffect:OnStart(owner, context)
	assert(not "not implemented")
end

function ContinuousEffect:OnStop(owner)
end

function ContinuousEffect:GetSourcePreset()
	return GetContinuousEffectSource(self)
end

----- ContinuousEffectDef

DefineClass.ContinuousEffectDef = {
	__parents = { "EffectDef" },
	group = "ContinuousEffects",
	DefParentClassList = { "ContinuousEffect" },
	GedEditor = "ClassDefEditor",
}

function ContinuousEffectDef:OnEditorNew(parent, ged, is_paste)
	if is_paste then return end
	
	-- remove Execute/__exec metod
	for i = #self, 1, -1 do
		if IsKindOf(self[i], "ClassMethodDef") and (self[i].name == "Execute" and self[i].name == "__exec" )then
			table.remove(self, i)
			break
		end	
	end
	-- add OnStart, OnStop
	local idx = #self + 1
	self[idx] = self[idx] or ClassMethodDef:new{ name = "OnStart", params = "obj"}
	idx = idx + 1
	self[idx] = self[idx] or ClassMethodDef:new{ name = "OnStop", params = "obj"}
end

function ContinuousEffectDef:CheckExecMethod()
	local start = self:FindSubitem("Start")
	local stop = self:FindSubitem("Stop")
	if start and (start.class ~= "ClassMethodDef" or start.code == ClassMethodDef.code)  or 
		stop and (stop.class ~= "ClassMethodDef" or stop.code == ClassMethodDef.code) then
		return {[[--== Start & Stop ==--
Add Start and Stop methods that implement the effect. 
]], hintColor, table.find(self, start), table.find(self, stop) }
	end
end


----- ContinuousEffectsOwner

DefineClass.ContinuousEffectsOwner = {
	__parents = {"InitDone"},
	effects = false,
}

function ContinuousEffectsOwner:Done(done_map)
	if done_map then return end
	for _, effect in ipairs(self.effects) do
		effect:OnStop(self)
	end
	self.effects = false
end

function ContinuousEffectsOwner:StartEffect(effect, context, id)
	id = id or effect
	assert(not effect.RequiresInstance or effect.Instance)
	
	local effects = self.effects or {}
	self.effects = effects
	if effects[id] then
		self:StopEffect(id, context)
	end
	effects[id] = effect
	effects[#effects + 1] = effect
	
	effect:OnStart(self, context)
	return effect
end

function ContinuousEffectsOwner:StopEffect(id, context)
	if not self.effects then return end
	local effect = self.effects[id]
	if not effect then return end
	
	effect:OnStop(self, context)
	table.remove_entry(self.effects, effect)
	self.effects[id] = nil
end

function ContinuousEffectsOwner:ReapplyEffect(id, context)
	if not self.effects then return end
	local effect = self.effects[id]
	if not effect then return end
	
	effect:OnReapply(self, context)
end


----- ContinuousEffectsPreset

DefineClass.ContinuousEffectsPreset = {
	__parents = { "Preset", },
	properties = {
		{ category = "Effects", id = "Effects", name = "Effects", no_edit = function(self) return not self.EffectsClass end,
			editor = "nested_list", default = false, base_class = function(self) return self.EffectsClass end, all_descendants = true, inclusive = true, },
	},
	EffectsClass = "ContinuousEffect",
	NoInstances = true,
	PersistAsReference = false,
}

function ContinuousEffectsPreset:CreateInstance(instance, ...)
	instance = Preset.CreateInstance(self, instance, ...)
	if #self.Effects > 0 and not rawget(instance, "Effects") then
		-- if the preset is applied multiple times via instances, its effects should also be applied multiple times as instances (see ApplyEffects)
		local effects = {}
		for i, effect in ipairs(self.Effects) do
			effects[i] = effect:CreateInstance()
		end
		instance.Effects = effects
	end
	return instance
end

function ContinuousEffectsPreset:ApplyEffects(obj)
	assert(IsKindOf(obj, "ContinuousEffectsOwner"))
	for _, effect in ipairs(self.Effects) do
		-- will register the effect using the effect table as id:
		obj:StartEffect(effect, self)
	end
end

function ContinuousEffectsPreset:UnapplyEffects(obj)
	assert(IsKindOf(obj, "ContinuousEffectsOwner"))
	for _, effect in ipairs(self.Effects) do
		obj:StopEffect(effect, self)
	end
end

function ContinuousEffectsPreset:ReapplyEffects(obj)
	assert(IsKindOf(obj, "ContinuousEffectsOwner"))
	for _, effect in ipairs(self.Effects) do
		obj:ReapplyEffect(effect, self)
	end
end

if FirstLoad then
	ContinuousEffectsSource = setmetatable({}, weak_keyvalues_meta)
end

local ContinuousEffectsSource = ContinuousEffectsSource
function ContinuousEffectsPreset:PostLoad()
	for _, effect in ipairs(self.Effects) do
		ContinuousEffectsSource[effect] = self
		effect.__index = effect -- avoid allocating a table in CreateInstance
	end
end

function ContinuousEffectsPreset:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "Effects" then
		for _, effect in ipairs(self.Effects) do
			ContinuousEffectsSource[effect] = self
		end
	end
end

function GetContinuousEffectSource(effect)
	local source = ContinuousEffectsSource[effect]
	while not source and effect do
		effect = getmetatable(effect)
		source = ContinuousEffectsSource[effect]
	end
	return source
end
