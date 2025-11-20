-- Notifications provide easy way to make lazy updates after certain changes are complete.
-- Multiple notifications within the same millisecond are treated as one.
GameVar("DelayedCallObjects", {})
GameVar("DelayedCallThreads", {})

local function DoNotify(method)
	Sleep(0) Sleep(0)
	local objs = DelayedCallObjects[method]
	if objs then
		local IsValid = IsValid
		local procall = procall
		local i = 1
		if type(method) == "function" then
			while true do
				local obj = objs[i]
				if obj == nil then break end
				if not IsKindOf(obj, "CObject") or IsValid(obj) then
					procall(method, obj)
				end
				i = i + 1
			end
		else
			while true do
				local obj = objs[i]
				if obj == nil then break end
				if not IsKindOf(obj, "CObject") or IsValid(obj) then
					procall(obj[method], obj)
				end
				i = i + 1
			end
		end
	else
		assert(false, "Missing notify list for method " .. tostring(method))
	end
	DelayedCallObjects[method] = nil
	DelayedCallThreads[method] = nil
end

-- calls the func or the obj method when the current thread completes (but within the same millisecond)
-- multiple calls with the same obj/method pair result in one call only
function Notify(obj, method)
	-- UIs must not use Notify, or they will be included in savegames
	assert(not g_Classes.XWindow or not IsKindOf(obj, "XWindow"))
	if not obj then return end
	
	local thread = DelayedCallThreads[method]
	if not IsValidThread(thread) then
		thread = CreateGameTimeThread(DoNotify, method)
		DelayedCallThreads[method] = thread
		DelayedCallObjects[method] = {obj, [obj] = true}
	else
		local objs = DelayedCallObjects[method]
		if not objs[obj] then
			objs[#objs + 1] = obj
			objs[obj] = true
		end
	end
end

--- notifies all objects in <objlist>
function ListNotify(objects_to_call, method)
	if #objects_to_call < 1 then return end
	Notify(objects_to_call[1], method)
	local objs = DelayedCallObjects[method]
	assert(objs)
	for i = 2, #objects_to_call do
		local obj = objects_to_call[i]
		if not objs[obj] then
			objs[#objs + 1] = obj
			objs[obj] = true
		end
	end
end

function CancelNotify(obj, method)
	local objs = DelayedCallObjects[method]
	if objs[obj] then
		objs[obj] = nil
		for i = 1, #objs do
			if objs[i] == obj then
				objs[i] = false
				return
			end
		end
	end
end
