DefineClass.ObjContainerDef = {
	__parents = { "ClassDef" },
	properties = {
		{ category = "Container", id = "DefContainedMember", name = "Contained member in container",
			editor = "text", default = "", expect_input = true },
		{ category = "Container", id = "DefContainerMember", name = "Container member in contained",
			editor = "text", default = "", expect_input = true },
		{ category = "Container", id = "DefContainedClass", name = "Contained class name",
			editor = "text", default = "", expect_input = true },
		{ category = "Container", id = "DefPropertyCategory", name = "Property Category",
			editor = "text", default = false },
		{ category = "Container", id = "MultipleContainers", name = "Multiple Containers",
			editor = "bool", default = false, },
		{ category = "Container", id = "RecursionAllowed", name = "Recursion Allowed",
			editor = "bool", default = false },
		{ category = "Container", id = "NotifyOnChange", name = "Notify On Change",
			editor = "bool", default = false },
	},
	EditorViewPresetPrefix = "<color 75 105 198>[ObjContainer]</color> ",
}

function ObjContainerDef:GetSubMap()
	return {
		container_class = self.id,
		contained_class = self.DefContainedClass,
		contained = self.DefContainedMember,
		container = self.DefContainerMember,
		category = self.DefPropertyCategory,
	}
end

function ObjContainerDef:GenerateExtraProperties(code)
	ClassDef.GenerateExtraProperties(self, code)
	self:AppendSub(code, [[
		{ category = "$(category)", id = "$(contained)", editor = "objects", default = false, dont_save = true, no_edit = true },
		{ category = "$(category)", id = "$(contained)Str", name = "$(contained)", editor = "text", default = "",
			lines = 1, max_lines = 6, dont_save = true, read_only = true, },]])
end

function ObjContainerDef:GenerateGlobalCode(code)
	-- container class definition
	self:AppendSub(code, [[

function $(container_class):Add$(contained)(obj, reciprocal, silent)
	if not obj then
		return
	end]])

	if not self.RecursionAllowed then
		self:AppendSub(code, [[

	assert(obj ~= self and not obj:Check$(contained)(self))]])
	end
	
	self:AppendSub(code, [[

	local objs = self.$(contained)
	if not objs then
		objs = sync_set()
		self.$(contained) = objs
	elseif objs[obj] then
		return
	end
	objs:insert(obj)]])
	
	
	if self.NotifyOnChange then
		self:AppendSub(code, [[
		
	if not silent then
		self:On$(contained)Changed()
	end]])
	end
	
	self:AppendSub(code, [[
	
	if reciprocal then
		return obj:Add$(container)(self)
	end
end

function $(container_class):Check$(contained)(obj)
	local objs = obj and self.$(contained)
	return objs and objs[obj]
end

AutoResolveMethods.Check$(container) = "or"
$(container_class).Check$(container) = empty_func

function $(container_class):Remove$(contained)(obj, reciprocal, silent)
	if not obj then
		return
	end
	local objs = self.$(contained)
	if not objs or not objs[obj] then
		return
	end
	objs:remove(obj)]])
	
	if self.NotifyOnChange then
		self:AppendSub(code, [[
		
	if not silent then
		self:On$(contained)Changed()
	end]])
	end
	
	self:AppendSub(code, [[
	
	if #objs == 0 then
		self.$(contained) = nil
	end
	if reciprocal then
		return obj:Remove$(container)(self)
	end
end

function $(container_class):Reset$(contained)()
	local objs = self.$(contained)
	if objs then
		self.$(contained) = nil
		for _, obj in ipairs(objs) do
			obj:Remove$(container)(self)
		end
	end
end

-- For GED

function $(container_class):Get$(contained)Str()
	local list = {}
	for i, obj in ipairs(self.$(contained)) do
		list[i] = ObjToStr(obj)
	end
	return table.concat(list, "\n")
end

]])

	if self.NotifyOnChange then
		self:AppendSub(code, [[
		
$(container_class).On$(contained)Changed = empty_func]])
	end
	
	self:AppendSub(code, [[
	
----- $(contained_class)
]])

	if self.DefUndefineClass then
		self:AppendSub(code, [[
		
UndefineClass('$(contained_class)')
]])
	end

	
	-- contained class definition
	self:AppendSub(code, [[
DefineClass.$(contained_class) = {
	__parents = { "PropertyObject" },
	properties = {
]])
		
	if self.MultipleContainers then
		self:AppendSub(code, [[
		{ category = "$(category)", id = "$(container)", editor = "objects", default = false, no_edit = true },
		{ category = "$(category)", id = "$(container)Str", name = "$(container)", editor = "text", default = "",
			lines = 1, max_lines = 6, dont_save = true, read_only = true, },
	}
}

function $(contained_class):Add$(container)(obj, reciprocal, silent)
	if not obj then
		return
	end]])
	
		if not self.RecursionAllowed then
			self:AppendSub(code, [[

	assert(obj ~= self and not obj:Check$(container)(self))]])
		end
	
	self:AppendSub(code, [[

	local objs = self.$(container)
	if not objs then
		objs = sync_set()
		self.$(container) = objs
	elseif objs[obj] then
		return
	end
	objs:insert(obj)]])
	
	if self.NotifyOnChange then
		self:AppendSub(code, [[
		
	if not silent then
		self:On$(container)Changed()
	end]])
	end
	
	self:AppendSub(code, [[
	
	if reciprocal then
		return obj:Add$(contained)(self)
	end
end

function $(contained_class):Remove$(container)(obj, reciprocal, silent)
	if not obj then
		return
	end
	local objs = self.$(container)
	if not objs or not objs[obj] then
		return
	end
	objs:remove(obj)]])
	
	if self.NotifyOnChange then
		self:AppendSub(code, [[
		
	if not silent then
		self:On$(container)Changed()
	end]])
	end
	
	self:AppendSub(code, [[
	
	if #objs == 0 then
		self.$(container) = nil
	end
	if reciprocal then
		return obj:Remove$(contained)(self)
	end
end

function $(contained_class):Reset$(container)()
	local objs = self.$(container)
	if objs then
		self.$(container) = nil
		for _, obj in ipairs(objs) do
			obj:Remove$(contained)(self)
		end
	end
end

function $(contained_class):Check$(container)(obj)
	local objs = obj and self.$(container)
	return objs and objs[obj]
end

AutoResolveMethods.Check$(contained) = "or"
$(contained_class).Check$(contained) = empty_func

-- Map save compatibility:

function $(contained_class):Set$(container)(list)
	local objs = sync_set()
	for _, obj in ipairs(list) do
		if obj then
			objs:insert(obj)
		end
	end
	self.$(container) = #objs > 0 and objs or nil
end

function $(contained_class):Get$(container)()
	return table.icopy(self.$(container))
end

function $(contained_class):PostLoad()
	if #self.$(container) > 0 then
		if self.StoreAsTable then
			self:Set$(container)(self.$(container))
		end
		for _, obj in ipairs(self.$(container)) do
			if obj and obj.Add$(contained) then
				obj:Add$(contained)(self)
			end
		end
	end
end

-- For GED

function $(contained_class):Get$(container)Str()
	local items = {}
	for i, obj in ipairs(self.$(container)) do
		items[i] = ObjToStr(obj)
	end
	return table.concat(items, "\n")
end]])

	else
		self:AppendSub(code, [[
		{ category = "$(category)", id = "$(container)", editor = "object", default = false, read_only = true },
	}
}

function $(contained_class):Add$(container)(obj, reciprocal, silent)
	if not obj then
		return
	end]])
	
		if not self.RecursionAllowed then
			self:AppendSub(code, [[

	assert(obj ~= self and not obj:Check$(container)(self))]])
		end
		
		self:AppendSub(code, [[

	local prev_obj = self.$(container)
	if prev_obj == obj then
		return
	end
	self.$(container) = obj
	if prev_obj then
		prev_obj:Remove$(contained)(self)
	end]])
	
	if self.NotifyOnChange then
		self:AppendSub(code, [[
		
	if not silent then
		self:On$(container)Changed()
	end]])
	end
	
	self:AppendSub(code, [[

	if reciprocal then
		return obj:Add$(contained)(self)
	end
end

function $(contained_class):Remove$(container)(obj, reciprocal, silent)
	if not obj or self.$(container) ~= obj then
		return
	end
	self.$(container) = nil]])
	
	if self.NotifyOnChange then
		self:AppendSub(code, [[
		
	if not silent then
		self:On$(container)Changed()
	end]])
	end
	
	self:AppendSub(code, [[
	
	if reciprocal then
		return obj:Remove$(contained)(self)
	end
end

function $(contained_class):Reset$(container)()
	local obj = self.$(container)
	if obj then
		self.$(container) = nil
		return obj:Remove$(contained)(self)
	end
end

function $(contained_class):Check$(container)(obj)
	return obj and self.$(container) == obj
end

AutoResolveMethods.Check$(contained) = "or"
$(contained_class).Check$(contained) = empty_func

-- Map save compatibility:

function $(contained_class):PostLoad()
	local obj = self.$(container)
	if obj and obj.Add$(contained) then
		obj:Add$(contained)(self)
	end
end]])
	end
	
	if self.NotifyOnChange then
		self:AppendSub(code, [[
		
$(contained_class).On$(container)Changed = empty_func]])
	end
	
	self:AppendSub(code, [[
	
	
	-----
]])
	return ClassDef.GenerateGlobalCode(self, code)
end
