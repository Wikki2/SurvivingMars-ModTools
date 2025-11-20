local CheckExecutionTimestamp = empty_func
local CheckRemainingReason = empty_func
local ResolveMap = ResolveMap
local table_unpack = table.unpack
local insert_unique = table.insert_unique
local insert = table.insert

if FirstLoad then
	__process_params_meta = {
		__eq = function(t1, t2)
			if type(t1) ~= type(t2) or not rawequal(getmetatable(t1), getmetatable(t2)) then
				return false
			end
			local count = t1[1]
			if count ~= t2[1] then
				return false
			end
			for i=2,count do
				if t1[i] ~= t2[i] then
					return false
				end
			end
			return true
		end
	}
end

local function PackProcessParams(obj, ...)
	local count = select("#", ...)
	if count == 0 then
		return obj or false
	end
	return setmetatable({count + 2, obj, ...}, __process_params_meta)
end

local function UnpackProcessParams(params)
	if type(params) ~= "table" or getmetatable(params) ~= __process_params_meta then
		return params
	end
	return table_unpack(params, 2, params[1])
end

MapVar("SuspendProcessReasons", false)
MapVar("SuspendedProcessing", false)
PersistableMapVars.SuspendProcessReasons = false
PersistableMapVars.SuspendedProcessing = false

function OnMsg.DoneMap(map)
	CheckRemainingReason(map)
	for process in sorted_pairs(map.SuspendProcessReasons) do
		CancelProcessing(map, process)
	end
end

local __method_name = ""
local function CallObjMethod(obj, ...)
	return obj[__method_name](obj, ...)
end
local function ResolveProcessFunc(funcname)
	local func = rawget(_G, funcname)
	if func then
		return func
	end
	__method_name = funcname
	return CallObjMethod
end

local function ExecuteSuspended(map, process)
	local delayed = map.SuspendedProcessing
	local funcs_to_params = delayed and delayed[process]
	if not funcs_to_params then
		return
	end
	delayed[process] = nil
	local procall = procall
	for _, funcname in ipairs(funcs_to_params) do
		local func = ResolveProcessFunc(funcname)
		for _, params in ipairs(funcs_to_params[funcname]) do
			dbg(CheckExecutionTimestamp(process, funcname, params, true))
			procall(func, UnpackProcessParams(params))
		end
	end
end

function CancelProcessing(map, process)
	map = ResolveMap(map)
	if not map.SuspendProcessReasons or not map.SuspendProcessReasons[process] then
		return
	end
	if map.SuspendedProcessing then
		map.SuspendedProcessing[process] = nil
	end
	map.SuspendProcessReasons[process] = nil
	Msg("ProcessingResumed", map, process, "cancel")
end

--[[@@@
Checks if the processing of routines from a named process is currently suspended
@function bool IsProcessingSuspended(Map map, string process)
--]]
function IsProcessingSuspended(map, process)
	local process_to_reasons = map.SuspendProcessReasons
	return process_to_reasons and next(process_to_reasons[process])
end

--[[@@@
Suspends the processing of routines from a named process. Multiple suspending with the same reason would lead to an error.
@function void SuspendProcessing(Map map, string process, type reason, bool ignore_errors)
@param Map map - the map on which processing should be suspended.
@param string process - the name of the process, which routines should be suspended.
@param type reason - the reason to be used in order to resume the processing later. Could be any type.
@param bool ignore_errors - ignore suspending errors (e.g. process already suspended).
--]]
function SuspendProcessing(map, process, reason, ignore_errors)
	reason = reason or ""
	map = ResolveMap(map)
	local reasons = map.SuspendProcessReasons and map.SuspendProcessReasons[process]
	if reasons and reasons[reason] then
		assert(ignore_errors)
		return
	end
	local now = GameTime()
	if reasons then
		reasons[reason] = now
		return
	end
	map.SuspendProcessReasons = table.set(map.SuspendProcessReasons, process, reason, now)
	Msg("ProcessingSuspended", map, process)
end

--[[@@@
Resumes the processing of routines from a named process. Resuming an already resumed process, or resuming it with time delay, would lead to an error.
@function void ResumeProcessing(Map map, string process, type reason, bool ignore_errors)
@param Map map - the map on which processing should be resumed.
@param string process - the name of the process, which routines should be resumed.
@param type reason - the reason for resuming the processing. Could be any type.
@param bool ignore_errors - ignore resume errors (e.g. process already resumed).
--]]
function ResumeProcessing(map, process, reason, ignore_errors)
	reason = reason or ""
	map = ResolveMap(map)
	local reasons = map.SuspendProcessReasons and map.SuspendProcessReasons[process]
	local suspended = reasons and reasons[reason]
	if not suspended then
		return
	end
	assert(ignore_errors or suspended == GameTime())
	reasons[reason] = nil
	if next(reasons) ~= nil then
		return
	end
	assert(not IsProcessingSuspended(map, process))
	ExecuteSuspended(map, process)
	Msg("ProcessingResumed", map, process)
end

--[[@@@
Execute a routine from a named process. If the process is currently suspended, the call will be registered in ordered to be executed once the process is resumed. Multiple calls with the same context will be registered as one.
@function void ExecuteProcess(Map map, string process, string funcname, table obj)
@param Map map - the map on which the process should be executed.
@param string process - the name of the process, which routines should be suspended.
@param string funcname - the function name or method name to be executed.
@param table obj - optional function context.
--]]
function ExecuteProcess(map, process, funcname, obj, ...)
	map = ResolveMap(map)
	if not IsProcessingSuspended(map, process) then
		dbg(CheckExecutionTimestamp(map, process, funcname, obj))
		local func = ResolveProcessFunc(funcname)
		return procall(func, obj, ...)
	end
	local params = PackProcessParams(obj, ...)
	local suspended = map.SuspendedProcessing
	if not suspended then
		suspended = {}
		map.SuspendedProcessing = suspended
	end
	local funcs_to_params = suspended[process]
	if not funcs_to_params then
		if not params or params ~= obj then
			funcs_to_params = { funcname, [funcname] = {params} }
		else
			funcs_to_params = { funcname, [funcname] = {obj, [obj] = true} }
		end
		suspended[process] = funcs_to_params
		return
	end
	local objs = funcs_to_params[funcname]
	if not objs then
		if not params or params ~= obj then
			objs = {params}
		else
			objs = {obj, [obj] = true}
		end
		funcs_to_params[#funcs_to_params + 1] = funcname
		funcs_to_params[funcname] = {params}
		return
	end
	if not params or params ~= obj then
		insert_unique(objs, params)
	elseif not objs[obj] then
		objs[obj] = true
		insert(objs, obj)
	end
end

function OnMsg.Autorun()
	local processes = {
		{ id = "Passability", weight = 0 },
	}
	Msg("GatherMapChangeProcesses", processes)
	table.sortby_field(processes, "weight")
	const.MapChangeProcesses = table.imap(processes, "id")
end

function OnMsg.SuspendPassEdits(map, ignore_errors)
	SuspendProcessing(map, "Passability", "PassEdits", ignore_errors)
end

function OnMsg.ResumePassEdits(map, ignore_errors)
	ResumeProcessing(map, "Passability", "PassEdits", ignore_errors)
end

function MapChangeBegin(map, reason)
	for _, process in ipairs(const.MapChangeProcesses) do
		SuspendProcessing(map, process, reason)
	end
end

function MapChangeEnd(map, reason)
	for _, process in ripairs(const.MapChangeProcesses) do
		ResumeProcessing(map, process, reason)
	end
end

function MapChangeCancel(map)
	for _, process in ipairs(const.MapChangeProcesses) do
		CancelProcessing(map, process)
	end
end

MapVar("DoneInSuspendPassObjs", false)
-- important for all logic (e.g. path tunnels) triggered on passability changes
MapGameTimeRepeat("DoneInSuspendPass", nil, function(dt, map)
	if not map.DoneInSuspendPassObjs then
		WaitWakeup()
	end
	map:SuspendPassEdits("DoneInSuspendPass")
	MapChangeBegin(map, "DoneInSuspendPass")
	local objs = map.DoneInSuspendPassObjs
	map.DoneInSuspendPassObjs = false
	DoneObjects(objs)
	MapChangeEnd(map, "DoneInSuspendPass")
	map:ResumePassEdits("DoneInSuspendPass")
end, HasGameLogic)

function DoneInSuspendPass(obj)
	local map = obj:GetMap()
	map.DoneInSuspendPassObjs = table.create_add_set(map.DoneInSuspendPassObjs, obj, true)
	map:WakeupRepeat("DoneInSuspendPass")
end

----

if Platform.asserts then

MapVar("ExecutionTimestamps", false)
PersistableMapVars.ExecutionTimestamps = false

-- Rise an error if a routine from a process is executed twice in the same time
CheckExecutionTimestamp = function(map, process, funcname, obj, delayed)
	if not config.DebugSuspendProcess then
		return
	end
	if not map.ExecutionTimestamps then
		map.ExecutionTimestamps = {}
		CreateRealTimeThread(function()
			Sleep(1)
			map.ExecutionTimestamps = false
		end)
	end
	local func_to_objs = map.ExecutionTimestamps[process]
	if not func_to_objs then
		func_to_objs = {}
		map.ExecutionTimestamps[process] = func_to_objs
	end
	local objs_to_timestamp = func_to_objs[funcname]
	if not objs_to_timestamp then
		objs_to_timestamp = {}
		func_to_objs[funcname] = objs_to_timestamp
	end
	obj = obj or false
	local rtime, gtime = RealTime(), GameTime()
	local timestamp = xxhash(rtime, gtime)
	if timestamp == objs_to_timestamp[obj] then
		print("Duplicated processing:", process, funcname, "time:", gtime, "obj:", obj and obj.class, obj and obj.handle)
		assert(false, string.format("Duplicated process routine: %s.%s", process, funcname))
	else
		objs_to_timestamp[obj] = timestamp
		--[[
		if IsValid(obj) then
			local pos = obj:GetVisualPos()
			local seed = xxhash(obj and obj.handle)
			local len = 5*guim + BraidRandom(seed, 10*guim)
			DbgAddVector(pos, len, RandColor(seed))
			DbgAddText(funcname, pos + point(0, 0, len), RandColor(obj and obj.handle))
		end
		--]]
	end
end

CheckRemainingReason = function(map)
	local process = next(map.SuspendProcessReasons)
	local reason = process and next(map.SuspendProcessReasons[process])
	if reason then
		assert(false, string.format("Process '%s' not resumed: %s", process, ValueToStr(reason)))
	end
end

end -- Platform.asserts