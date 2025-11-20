----- ObjModule

DefineClass.ObjModule = {
	__parents = { "PropertyObject", },
	properties = {
		{ category = "Stack Limit", id = "StackLimit", name = "Stack limit", help = "When the Stack limit count is reached, OnStackLimitReached() is called.", 
			editor = "number", default = 0, 
			no_edit = function (self) return not self.HasStackLimit end, min = 0, },
		{ category = "Stack Limit", id = "StackLimitId", 
			editor = "expression", default = function (self) return self.id end, 
			no_edit = function(self) return not self.OnStackLimitIdProp or self.StackLimit == 0 end,
			dont_save = function(self) return not self.OnStackLimitIdProp or self.StackLimit == 0 end, },
		{ category = "Stack Limit", id = "OnStackLimitReached", 
			editor = "func", params = function(self) return string.format("self, %s, ...", self.OwnerParmName) end,
			no_edit = function(self) return not self.OnStackLimitReachedProp or self.StackLimit == 0 end,
			dont_save = function(self) return not self.OnStackLimitReachedProp or self.StackLimit == 0 end, },

		{ category = "Expiration", id = "Expiration", name = "Auto expire", editor = "bool", default = false, 
			no_edit = function(self) return not self.HasExpiration end, dont_save = function(self) return not self.HasExpiration end, },
		{ category = "Expiration", id = "ExpirationTime", name = "Expiration time", editor = "number", default = 480000, scale = function (self) return self.ExpirationTimeScale end, min = 0,
			no_edit = function(self) return not self.Expiration end, dont_save = function(self) return not self.Expiration end, },
		{ category = "Expiration", id = "ExpirationRandom", name = "Expiration random", editor = "number", default = 0, scale = function (self) return self.ExpirationTimeScale end, min = 0,
			no_edit = function(self) return not self.Expiration end, dont_save = function(self) return not self.Expiration end,
			help = "Expiration time + random(Expiration random)" },
		{ category = "Expiration", id = "OnExpire", editor = "func", params = function(self) return string.format("self, %s, ...", self.OwnerParmName) end,
			no_edit = function(self) return not self.Expiration or not self.OnExpireProp end, 
			dont_save = function(self) return not self.Expiration or not self.OnExpireProp end, },
	},
	StoreAsTable = true,
	PersistAsReference = true,
	
	OwnerParamName = "owner",

	HasStackLimit = false,
	OnStackLimitIdProp = false,
	OnStackLimitReachedProp = false,

	HasExpiration = false,
	OnExpireProp = false,
	ExpirationTimeScale = "h",

	expiration_time = false,
	
	CanAdd = return_true, -- function ObjModule:CanAdd(owner, ...)
	OnAdd = empty_func, -- function ObjModule:OnAdd(owner, ...)
	OnRemove = empty_func, -- function ObjModule:OnRemove(owner, ...)
}

RecursiveCallMethods.CanAdd = "and"
RecursiveCallMethods.OnAdd = "call"
RecursiveCallMethods.OnRemove = "call"

AutoResolveMethods.OnNewInstance = "call"
AutoResolveMethods.OnStackLimitReached = "call"
AutoResolveMethods.OnExpire = "call"

ObjModule.OnNewInstance = empty_func -- function ObjModule:OnNewInstance(owner, ...)
ObjModule.OnStackLimitReached = empty_func -- function ObjModule:OnStackLimitReached(owner, ...)
ObjModule.OnExpire = empty_func -- function ObjModule:OnExpire(owner)

----- ObjModulePreset

DefineClass.ObjModulePreset = {
	__parents = { "ContinuousEffectsPreset", "ObjModule", },
	properties = { CopyPropertyMeta(ContinuousEffectsPreset, "Effects", { help = "Effects applied to the owner when adding the object to it, respectively they are removed from the owner when removing the object from it." }) },
	PersistAsReference = false,
	NoInstances = true,
}

function ObjModulePreset:PostLoad()
	self.__index = self
end

function ObjModulePreset:OnAdd(owner, ...)
	self:ApplyEffects(owner)
end

function ObjModulePreset:OnRemove(owner, ...)
	self:UnapplyEffects(owner)
end


----- ObjModuleDef

ObjModuleDefStackLimits = {
	{ value = -1, text = "Not supported" }, 
	{ value = 0, text = "Editable per instance" },
	{ value = 1, text = "Fixed to 1" }, 
}

DefineClass.ObjModuleDef = {
	__parents = { "ClassDef" },
	properties = {
		{ category = "Module", id = "DefOwnerMember", name = "Member array in owner", editor = "text", default = "",
			help = "Where the modules attached to an owner are held."},
		{ category = "Module", id = "DefOwnerParamName", name = "Owner parameter name", editor = "combo", default = ObjModule.OwnerParamName, items = { "owner", "unit", "character", },
			help = "More readable parameter name." },
		{ category = "Module", id = "CallCanAdd", name = "Call :CanAdd()",
			editor = "bool", default = false, },
		{ category = "Module", id = "DefAlwaysAddInstances", name = "Always add instances",
			editor = "bool", default = false, },
		{ category = "Module", id = "CallOnNewInstance", name = "Call :OnNewInstance()", editor = "bool", default = false,
			no_edit = function(self) return not self.DefAlwaysAddInstances end, },
		{ category = "Module", id = "DefModuleStackLimit", name = "Stack limit", editor = "choice", default = -1, 
			items = ObjModuleDefStackLimits, help = "Is there a limit on the number of modules that can be added to the owner?" },
		{ category = "Module", id = "DefStackLimitIsId", name = "StackLimitId is object id", editor = "bool", default = false,
			no_edit = function(self) return self.DefModuleStackLimit == -1 end, },
		{ category = "Module", id = "DefOnStackLimitIdProp", name = "OnStackLimitId() property", editor = "bool", default = false,
			no_edit = function(self) return self.DefModuleStackLimit == -1 or self.DefStackLimitIsId end, },
		{ category = "Module", id = "DefOnStackLimitReachedProp", name = "OnStackLimitReached() property", editor = "bool", default = false,
			no_edit = function(self) return self.DefModuleStackLimit == -1 end, },
		{ category = "Module", id = "DefOnStackLimitReachedReplaceOldest", name = "OnStackLimitReached() replace oldest", editor = "bool", default = false,
			no_edit = function(self) return self.DefModuleStackLimit == -1 or self.DefOnStackLimitReachedProp end, },
		{ category = "Module", id = "DefHasExpiration", name = "Has expiration", editor = "bool", default = false },
		{ category = "Module", id = "DefExpirationTimeScale", name = "Expiration time scale", editor = "choice", default = "h", items = ScalesCombo,
			no_edit = function(self) return not self.DefHasExpiration end, },
		{ category = "Module", id = "DefOnExpireProp", name = "OnExpire() property", editor = "bool", default = false,
			no_edit = function(self) return not self.DefHasExpiration end, },
		{ category = "Module", id = "DefScripting", name = "Scripting integration submenu", editor = "text", default = "", help = "If specified, allows scripts to add, change or remove modules." },
		{ category = "Module", id = "DefUpdateHash", name = "Net Update Hash", editor = "bool", default = false },
	},
	DefParentClassList = { "ObjModule" },
	EditorViewPresetPrefix = "<color 75 105 198>[ObjModule]</color> ",
}

function ObjModuleDef:GetError()
	local id = self.id
	if id == id:lower() then
		return "Id should have at least one capital letter"
	end
	if self.DefOwnerMember == "" then
		return "Member array in owner is required"
	end
	if self.DefOwnerParamName == "" then
		return "Owner parameter name is required"
	end
	if self.DefOwnerMember == id or self.DefOwnerMember == id:lower() then
		return "Member array should be different than Id and lowercase Id"
	end
end

function ObjModuleDef:GenerateConsts(code)
	ClassDef.GenerateConsts(self, code)
	return self:GenerateModuleConsts(code)
end

function ObjModuleDef:GenerateModuleConsts(code)
	if self.DefModuleStackLimit == 0 then
		code:append("\tHasStackLimit = true,\n")
	end
	if self.DefModuleStackLimit == 1 then
		code:append("\tStackLimit = 1,\n")
	end
	if self.DefModuleStackLimit ~= -1 and self.DefOnStackLimitIdProp and not self.DefStackLimitIsId then
		code:append("\tOnStackLimitIdProp = true,\n")
	end
	if self.DefModuleStackLimit ~= -1 and self.DefOnStackLimitReachedProp then
		code:append("\tOnStackLimitReachedProp = true,\n")
	end
	if self.DefHasExpiration then
		code:append("\tHasExpiration = true,\n")
		code:append("\tExpirationTimeScale = ")
		code:appendv(self.DefExpirationTimeScale)
		code:append(",\n")
		if self.DefOnExpireProp then
			code:append("\tOnExpireProp = true,\n")
		end
	end
	code:appendf("\tOwnerClass = \"%sOwner\",\n", self.id)
	if self.DefOwnerParamName ~= ObjModule.OwnerParamName then
		code:appendf("\tOwnerParamName = \"%s\",\n", self.DefOwnerParamName)
	end
end

local function append(pstr, subs, code)
	code = code:gsub("%$%((.-)%)", subs)
	pstr:append(code)
end

function ObjModuleDef:GenerateGlobalCode(code)
	self:GenerateModuleCode(code)
	return ClassDef.GenerateGlobalCode(self, code)
end

function ObjModuleDef:GenerateModuleCode(code)
	local subs = {
		class = self.id,
		var = self.id:lower(),
		member_array = self.DefOwnerMember,
		global_map = self.DefGlobalMap,
		owner = self.DefOwnerParamName,
	}
	assert(subs.class ~= subs.var)
	if self.DefStackLimitIsId then
		subs["GetStackLimitId"] = subs.var .. ".id"
	else
		subs["GetStackLimitId"] = subs.var .. ":StackLimitId()"
	end

	local reactions
	for _, parent in ipairs(self.DefParentClassList) do
		if parent:ends_with("ReactionsPreset") or parent:ends_with("ReactionsObj") then
			local class = g_Classes[parent]
			if class and (class.ReactionTarget or "") ~= "" and (class.ReactionsMember or "") ~= "" then
				reactions = reactions or {}
				reactions[#reactions + 1] = class.ReactionsMember
			end
		end
	end
	subs.reactions_parent = reactions and ', "ReactionObject"' or ""
	-- owner class definition
	
	if self.DefModuleStackLimit == 0 then
		append(code, subs, [[
function $(class):GetModalInOwner($(owner), id)
	local method = $(owner).GetModal$(class) or empty_func
	return method($(owner), id or self:StackLimitId() or self.id)
end
]])
	elseif self.DefModuleStackLimit == 1 then
		append(code, subs, [[
function $(class):GetModalInOwner($(owner), id)
	local method = $(owner).Get$(class) or empty_func
	return method($(owner), id or self:StackLimitId() or self.id)
end
]])
	else
		append(code, subs, [[
function $(class):GetModalInOwner($(owner), id)
	assert(false, "Not supported!")
end
]])
	end

	append(code, subs, [[
function $(class):AddToOwner($(owner), ...)
	local method = $(owner).Add$(class) or empty_func
	return method($(owner), self, ...)
end

function $(class):RemoveFromOwner($(owner), ...)
	local method = $(owner).Remove$(class) or empty_func
	return method($(owner), self, ...)
end

function $(class):GetFirstByStackLimitId($(owner), id)
	local method = $(owner).First$(class)ByStackLimitId or empty_func
	return method($(owner), id or self:StackLimitId() or self.id)
end

function $(class):FetchListFromOwner($(owner))
	return $(owner).$(member_array)
end


----- $(class)Owner

DefineClass.$(class)Owner = {
	__parents = { "Modifiable"$(reactions_parent) },
	$(member_array) = false,
	can_remove_$(member_array) = true,
}

local find = table.find
local find_value = table.find_value
local remove = table.remove
local remove_value = table.remove_value
local type = type
local setmetatable = setmetatable

]])

	append(code, subs, [[
function $(class)Owner:Add$(class)($(var), ...)
]])
	if (self.DefGlobalMap or "") ~= "" then
		append(code, subs, [[
	if type($(var)) == "string" then
		$(var) = $(global_map)[$(var)]
	end
]])
	end
	if self.CallCanAdd then
		append(code, subs, [[
	if type($(var)) ~= "table" or not $(var):CanAdd(self, ...) then return end
]])
	else
		append(code, subs, [[
	if type($(var)) ~= "table" then return end
]])
	end
	if self.DefAlwaysAddInstances then
		append(code, subs, [[
	if not $(var).Instance then -- $(var) is not an instance
		$(var) = $(var):CreateInstance() -- make an instance
]])
		if self.CallOnNewInstance then
			append(code, subs, [[
		$(var):OnNewInstance(self, ...)
]])
		end
		append(code, subs, [[
	end
]])
	end
	append(code, subs, [[
	local $(member_array) = self.$(member_array)
	if not $(member_array) then
		$(member_array) = {}
		self.$(member_array) = $(member_array)
	end
	
]])
	
	if self.DefModuleStackLimit == 0 then
		append(code, subs, [[
	local limit = $(var).StackLimit
	if limit > 0 then
		local id = $(GetStackLimitId) or false
		assert(type(id) ~= "number")
		local count = $(member_array)[id] or 0
		if limit == 1 then -- for a modal $(class) (StackLimit == 1) keep a reference to the $(class) itself
			if count ~= 0 then
]])
		if self.DefOnStackLimitReachedProp or not self.DefOnStackLimitReachedReplaceOldest then
			append(code, subs, [[
				return $(var):OnStackLimitReached(self, ...)
]])
		else
			append(code, subs, [[
				self:Remove$(class)(count, "OnStackLimitReached")
]])
		end
		append(code, subs, [[
			end
			$(member_array)[id] = $(var)
		else
			if count >= limit then
]])
		if self.DefOnStackLimitReachedProp or not self.DefOnStackLimitReachedReplaceOldest then
			append(code, subs, [[
				return $(var):OnStackLimitReached(self, ...)
]])
		else
			append(code, subs, [[
				for i = 0, count - limit do
					self:Remove$(class)(self:First$(class)ByStackLimitId(id), "OnStackLimitReached")
				end
				count = $(member_array)[id]
]])
		end
		append(code, subs, [[
			end
			$(member_array)[id] = count + 1
		end
	end
]])
	elseif self.DefModuleStackLimit == 1 then
		append(code, subs, [[
	local id = $(GetStackLimitId) or false
	local existing = $(member_array)[id]
	if existing then
]])
		if self.DefOnStackLimitReachedProp or not self.DefOnStackLimitReachedReplaceOldest then
			append(code, subs, [[
		return $(var):OnStackLimitReached(self, ...)
]])
		else
			append(code, subs, [[
		self:Remove$(class)(existing, "OnStackLimitReached")
]])
		end
		append(code, subs, [[
	end
	$(member_array)[id] = $(var)
]])
	end
	
	if self.DefHasExpiration then
		append(code, subs, [[
	if $(var).Expiration then
		assert($(var).Instance) -- a $(class) with expiration has to be instanced
		$(var).expiration_time = GameTime() + $(var).ExpirationTime + self:Random($(var).ExpirationRandom, "Add$(class)")
	end
]])
	end
	for _, member in ipairs(reactions) do
		subs.reactions_member = member
		append(code, subs, [[
	self:AddReactions($(var), $(var).$(reactions_member))
]])
	end
	if self.DefUpdateHash then
		append(code, subs, [[
	self:NetUpdateHash("$(class)Added", $(var).id, ...)
]])
	end
	append(code, subs, [[
	$(member_array)[#$(member_array) + 1] = $(var)
	PostMsg("$(class)Added", self, $(var))
	return $(var):OnAdd(self, ...)
end

]])
	append(code, subs, [[
function $(class)Owner:Remove$(class)($(var), ...)
	assert(self.can_remove_$(member_array))
	local $(member_array) = self.$(member_array)
	local idx
	if type($(var)) == "string" then
		$(var), idx = find_value($(member_array), "id", $(var))
		if not idx then return end
		remove($(member_array), idx)
	else
		idx = remove_value($(member_array), $(var))
		assert(idx) -- removing a $(class) that was not added
		if not idx then return end
	end
]])
	
	if self.DefModuleStackLimit == 0 then
		append(code, subs, [[
	local limit = $(var).StackLimit
	if limit > 0 then
		local id = $(GetStackLimitId) or false
		local count = $(member_array)[id] or 1
		if limit == 1 or count == 1 then
			$(member_array)[id] = nil
		else
			$(member_array)[id] = count - 1
		end
	end
]])
	elseif self.DefModuleStackLimit == 1 then
		append(code, subs, [[
	local id = $(GetStackLimitId) or false
	$(member_array)[id] = nil
]])
	end
	if reactions then
		append(code, subs, [[
	self:RemoveReactions($(var))
]])
	end
	if self.DefUpdateHash then
		append(code, subs, [[
	self:NetUpdateHash("$(class)Removed", $(var).id, ...)
]])
	end
	append(code, subs, [[
	PostMsg("$(class)Removed", self, $(var))
	return $(var):OnRemove(self, ...)
end

]])

	if self.DefModuleStackLimit == 0 then
		append(code, subs, [[
-- A modal $(class) has StackLimit == 1
function $(class)Owner:GetModal$(class)(id)
]])
	elseif self.DefModuleStackLimit == 1 then
		append(code, subs, [[
function $(class)Owner:Get$(class)(id)
]])
	end
	if self.DefModuleStackLimit == 0 or self.DefModuleStackLimit == 1 then
		append(code, subs, [[
	local $(member_array) = self.$(member_array)
	assert(type(id) ~= "number")
	local $(var) = $(member_array) and $(member_array)[id or false]
	assert(not $(var) or type($(var)) == "table" and IsKindOf($(var), "$(class)"))
	return $(var)
end

]])
	end
	append(code, subs, [[
function $(class)Owner:ForEach$(class)(func, ...)
	local can_remove = self.can_remove_$(member_array)
	self.can_remove_$(member_array) = false
	local res
	for _, $(var) in ipairs(self.$(member_array)) do
		res = func($(var), ...)
		if res then break end
	end
	if can_remove then
		self.can_remove_$(member_array) = nil
	end
	return res
end

function $(class)Owner:First$(class)ById(id)
]])
	if self.DefModuleStackLimit == 1 and self.DefStackLimitIsId then
		append(code, subs, [[
	local $(member_array) = self.$(member_array)
	return $(member_array) and $(member_array)[id or false]
]])
	else
		append(code, subs, [[
	return find_value(self.$(member_array), "id", id or false)
]])
	end
	append(code, subs, [[
end

function $(class)Owner:First$(class)ByGroup(group)
	return find_value(self.$(member_array), "group", group or false)
end

]])

	if self.DefModuleStackLimit == 0 then
		append(code, subs, [[
function $(class)Owner:RemoveModal$(class)(stack_limit_id, reason)
	local instance = self:GetModal$(class)(stack_limit_id)
	if instance then
		return self:Remove$(class)(instance, reason)
	end
end

]])
	end

	if self.DefModuleStackLimit ~= -1 and not self.DefStackLimitIsId then
		append(code, subs, [[
function $(class)Owner:First$(class)ByStackLimitId(id)
	local $(member_array) = self.$(member_array)
	local $(var) = $(member_array) and $(member_array)[id or false]
	if type($(var)) == "table" then
		assert($(var):StackLimitId() == id)
		return $(var)
	end
]])
		if self.DefModuleStackLimit == 0 then
			append(code, subs, [[
	for _, $(var) in ipairs($(member_array)) do
		if $(var).StackLimit ~= 1 and $(var):StackLimitId() == id then
			return $(var)
		end
	end
]])
		end
		append(code, subs, [[
end

]])
	else
		append(code, subs, [[
$(class)Owner.First$(class)ByStackLimitId = $(class)Owner.First$(class)ById

]])
	end

	if self.DefHasExpiration then
		append(code, subs, [[
function $(class)Owner:Expire$(class)(time)
	time = time or GameTime()
	local $(member_array) = self.$(member_array)
	local expired
	for _, $(var) in ipairs($(member_array)) do
		if ($(var).expiration_time or time) - time < 0 then
			expired = expired or {}
			expired[#expired + 1] = $(var)
		end
	end
	for i, $(var) in ipairs(expired) do
		if i == 1 or find($(member_array), $(var)) then
			if not $(var):OnExpire(self) then
				self:Remove$(class)($(var), "time")
			end
			$(var).expiration_time = nil
		end
	end
end

]])
	end

	if self.DefScripting ~= "" then
		subs.ScriptingSubmenu = self.DefScripting
		append(code, subs, [[

----- $(class) Scripting

DefineMsgDefFromCode("$(class)Added", "$(ScriptingSubmenu)", "$(owner), $(var)")
DefineMsgDefFromCode("$(class)Removed", "$(ScriptingSubmenu)", "$(owner), $(var)")

DefineClass.ScriptCheck$(class) = {
	__parents = { "ScriptObjModulePresetCheck", },
	PresetClass = "$(class)",
	Params = "$(owner)",
	EditorSubmenu = "$(ScriptingSubmenu)",
}

DefineClass.ScriptAdd$(class) = {
	__parents = { "ScriptObjModulePresetAdd" },
	PresetClass = "$(class)",
	Params = "$(owner)",
	EditorSubmenu = "$(ScriptingSubmenu)",
}

DefineClass.ScriptRemove$(class) = {
	__parents = { "ScriptObjModulePresetRemove" },
	PresetClass = "$(class)",
	Params = "$(owner)",
	EditorSubmenu = "$(ScriptingSubmenu)",
}

]])
	end
end


-----

DefineClass.ScriptObjModulePresetBase = {
	__parents = { "ScriptSimpleStatement" },
	PresetClass = false,
	properties = {
		{ id = "Modal", editor = "bool", default = false, 
			no_edit = function(self) local class = g_Classes[self.PresetClass] return class and not class.HasStackLimit end },
		{ id = "Preset", name = function (self) return self.PresetClass end, editor = "preset_id", default = false, 
			preset_class = function (self) return self.PresetClass end, 
			dont_save = function(self) return self.Modal end, no_edit = function(self) return self.Modal end, },
		{ id = "StackLimitID", name = "Stack limit ID", editor = "choice", default = false, 
			dont_save = function(self) return not self.Modal end, no_edit = function(self) return not self.Modal end, 
			items = function (self, prop_meta) return ModalModuleCombo(self.PresetClass) end, },
	},
	NoInstances = true,
}


DefineClass.ScriptObjModulePresetCheck = {
	__parents = { "ScriptObjModulePresetBase", "ScriptCondition", },
	HasNegate = true,
	EditorName = Untranslated("Check <PresetClass>"),
	NoInstances = true,
}

function ScriptObjModulePresetCheck:GetEditorView()
	local text
	if self.Modal then
		text = string.format("<Param1View>: %s modal %s '%s'", self.Negate and "doesn't have" or "has", self.PresetClass, self.StackLimitID)
	else
		text = string.format("<Param1View>: %s <Preset>", self.Negate and "doesn't have" or "has")
	end
	return Untranslated(text)
end

function ScriptObjModulePresetCheck:GenerateCode(pstr, indent)
	-- $self.Param1:Get$(class)(self.$(class))
	-- $self.Param1:First$(class)ById(self.$(class))
	-- $self.Param1:GetModal$(class)(self.$(class))
	local class = g_Classes[self.PresetClass]
	if not class then return end
	pstr:append(indent, self.Negate and "not " or "")
	self:GenerateParamCode(pstr, self.Param1)
	if self.Modal then
		pstr:append(":GetModal", self.PresetClass, "(")
		pstr:appendv(self.StackLimitID)
	elseif not class.HasStackLimit and class.StackLimit == 1 then
		pstr:append(":Get", self.PresetClass, "(")
		pstr:appendv(self.Preset)
	else
		pstr:append(":First", self.PresetClass, "ById(")
		pstr:appendv(self.Preset, pstr)
	end
	pstr:append(")\n")
end


DefineClass.ScriptObjModulePresetAdd = {
	__parents = { "ScriptObjModulePresetBase" },
	properties = {
		{ id = "Modal", editor = false, default = false, },
		{ id = "Reason", editor = "text", default = false, },
	},
	EditorView = Untranslated("<Param1View>: Add <Preset>"),
	EditorName = Untranslated("Add <PresetClass>"),
	NoInstances = true,
}

function ScriptObjModulePresetAdd:GenerateCode(pstr, indent)
	-- $self.Param1:Add$(class)(self.$(class), self.Reason)
	pstr:append(indent)
	self:GenerateParamCode(pstr, self.Param1)
	pstr:append(":Add", self.PresetClass, "(")
	pstr:appendv(self.Preset)
	if self.Reason then
		pstr:append(", ")
		pstr:appends(self.Reason)
	end
	pstr:append(")\n")
end


DefineClass.ScriptObjModulePresetRemove = {
	__parents = { "ScriptObjModulePresetBase" },
	properties = {
		{ id = "Reason", editor = "text", default = false, },
	},
	EditorName = Untranslated("Remove <PresetClass>"),
	NoInstances = true,
}

function ScriptObjModulePresetRemove:GetEditorView()
	local text
	if self.Modal then
		text = string.format("<Param1View>: Remove modal %s '%s'", self.PresetClass, self.StackLimitID)
	else
		text = "<Param1View>: Remove <Preset>"
	end
	return Untranslated(text)
end

function ScriptObjModulePresetRemove:GenerateCode(pstr, indent)
	-- $self.Param1:Remove$(class)(self.$(class), self.Reason)
	-- $self.Param1:RemoveModal$(class)(self.StackLimitID, self.Reason)
	pstr:append(indent)
	self:GenerateParamCode(pstr, self.Param1)
	if self.Modal then
		pstr:append(":RemoveModal", self.PresetClass, "(")
		pstr:appendv(self.StackLimitID)
	else
		pstr:append(":Remove", self.PresetClass, "(")
		pstr:appendv(self.Preset)
	end
	if self.Reason then
		pstr:append(", ")
		pstr:appendv(self.Reason)
	end
	pstr:append(")\n")
end


----- ObjModulePresetDef

DefineClass.ObjModulePresetDef = {
	__parents = { "ObjModuleDef", "PresetDef" },
	DefParentClassList = { "ObjModulePreset" },
	group = "ModuleDefs",
	EditorViewPresetPrefix = "<color 75 105 198>[ObjModulePreset]</color> ",
}

function ObjModulePresetDef:GenerateConsts(code)
	PresetDef.GenerateConsts(self, code)
	return self:GenerateModuleConsts(code)
end

----

function ModalModuleCombo(preset_class, first)
	return function(self, prop_meta)
		local items = {}
		ForEachPreset(preset_class, function(preset)
			local id = preset.StackLimit == 1 and preset:StackLimitId()
			if id then
				items[id] = true
			end
		end)
		items = table.keys(items, true)
		if first == nil then
			first = prop_meta and prop_meta.default or nil
		end
		if first ~= nil then
			table.insert(items, 1, first)
		end
		return items
	end
end