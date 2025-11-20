DefineClass.ObjectPool = {
	__parents = { "InitDone" },
	active_idx = 1,
}

function ObjectPool:Init()
	self[1] = {} -- main objects
	self[2] = {} -- visited objects
end

function ObjectPool:ResetPool()
	local visited = self[2]
	table.clear(visited, true)
end

local efVisible = const.efVisible
function ObjectPool:HideUnusedPoolObjects()
	local IsValid = IsValid
	local objs, visited = self[1], self[2]
	for obj in pairs(objs) do
		if not visited[obj] and IsValid(obj) then
			obj:ClearHierarchyEnumFlags(efVisible)
		end
	end
end

function ObjectPool:GetObjFromPool(hash)
	local objs = self[1]
	local obj = objs[hash]
	if not obj then return end
	local visited = self[2]
	visited[obj] = true
	if IsValid(obj) then
		obj:SetHierarchyEnumFlags(efVisible)
	end
	return obj
end

function ObjectPool:AddObjToPool(obj, hash)
	local objs = self[1]
	objs[obj] = hash
	objs[hash] = obj
end

function ObjectPool:RemoveObjFromPool(obj)
	local objs = self[1]
	local hash = objs[obj]
	if not hash then return end
	objs[obj] = nil
	objs[hash] = nil
end

function ObjectPool:ClearPool()
	for obj in pairs(self[1]) do
		if IsValid(obj) then
			DoneObject(obj)
		end
	end
	self[2] = nil
	self[1] = nil
end

function ObjectPool:Done()
	self:ClearPool()
end
