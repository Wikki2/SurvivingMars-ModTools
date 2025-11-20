if FirstLoad then
	ParentTableCache = setmetatable({}, weak_keyvalues_meta)
end
local ParentTableCache = ParentTableCache
local IsKindOfClasses = IsKindOfClasses

local function no_loops(t)
	local processed = {}
	while t and not processed[t] do
		processed[t] = true
		t = ParentTableCache[t]
	end
	return not processed[t]
end

-- detects values of types that are type()=="table" for Lua but we interpret them differently
-- such tables are treated as values, copied around without table.copy(), and thus are allowed to be multi-parented 
local __value_like_metas = {
	[__sync_set_meta] = true,
	[__array_set_meta] = true,
	[__range_meta] = true,
	[__set_meta] = true,
	[__curve_points_meta] = true,
	[TMeta] = true,
	[TConcatMeta] = true,
}
local getmetatable = getmetatable
local type = type
local function IsValueLikeTable(value)
	return __value_like_metas[getmetatable(value)]
end

local function __PopulateParentTableCache(t, processed, ignore_keys, depth)
	assert(depth < 66, "Recursion too deep in PopulateParentTableCache. Is it traversing the game state?")
	if depth >= 66 then return end
	for key, value in pairs(t) do
		if not ignore_keys[key] and type(value) == "table" and not processed[value] and not IsValueLikeTable(value) then
			if not ParentTableCache[value] then
				ParentTableCache[value] = t
				processed[value] = true
				if no_loops(value) then
					__PopulateParentTableCache(value, processed, ignore_keys, depth + 1)
				else
					assert(false, "A loop in ParentTableCache was just introduced.")
					ParentTableCache[value] = nil
				end
			elseif ParentTableCache[value] ~= t then
				-- only ModItem objects and their subitems are expected to have two conflicting parent tables, e.g. ModItemPreset
				-- if this asserts for something else, please add calls to UpdateParentTable when its parent changes
				local multi_parent_allowed = IsKindOf(value, "ModElement") or GetParentTableOfKind(value, "ModElement")
				if not multi_parent_allowed then
					print("Multi parents for", Debugger_ToString(value))
					for i, parent in ipairs{t, ParentTableCache[value]} do
						print("Parents", i)
						while parent do
							print(Debugger_ToString(parent))
							parent = ParentTableCache[parent]
						end
					end
					assert(false, "Multi parent table!")
				end
			end
		end
	end
end

local processed = {}
function PopulateParentTableCache(t)
	PauseInfiniteLoopDetection("PopulateParentTableCache")
	__PopulateParentTableCache(t, processed, MembersReferencingParents, 0)
	ResumeInfiniteLoopDetection("PopulateParentTableCache")
	table.clear(processed)
end

-- updates the parent table of 'value' if 'value' is a table
function UpdateParentTable(value, parent, recursive)
	if type(value) == "table" and not IsT(value)  then
		assert(value ~= parent)
		if value ~= parent then
			ParentTableCache[value] = parent
			if recursive then
				PopulateParentTableCache(value)
			end
		end
	end
	assert(no_loops(value), "A loop in ParentTableCache was just introduced.")
end


------ Reading functions

function GetParentTable(t)
	assert(ParentTableCache[t] ~= nil) -- table parent cache not built (for Presets it is only available after a Ged editor is started, please call PopulateParentTableCache)
	return ParentTableCache[t]
end

function GetParentTableOfKindNoCheck(t, ...)
	local parent = ParentTableCache[t]
	while parent and not IsKindOfClasses(parent, ...) do
		parent = ParentTableCache[parent]
	end
	return parent
end

function GetParentTableOfKind(t, ...)
	assert(ParentTableCache[t] ~= nil) -- table parent cache not built (for Presets it is only available after a Ged editor is started, please call PopulateParentTableCache)
	return GetParentTableOfKindNoCheck(t, ...)
end

function IsParentTableOf(t, child)
	local parent = ParentTableCache[child]
	while parent do
		if parent == t then return true end
		parent = ParentTableCache[parent]
	end
end

function ParentTableProp(parent_class, prop, default)
	return function(self)
		local parent = GetParentTableOfKindNoCheck(self, parent_class)
		if not parent then return default end
		local prop = GetProperty(parent, prop)
		if prop == nil then return default end
		return prop
	end
end
