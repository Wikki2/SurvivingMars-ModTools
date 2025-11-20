--- Basic lua library functions.
if FirstLoad then
	weak_keys_meta = { __mode = "k", __name = "weak_keys_meta" }
	weak_values_meta = { __mode = "v", __name = "weak_values_meta" }
	weak_keyvalues_meta = { __mode = "kv", __name = "weak_keyvalues_meta" }
	immutable_meta = {
		__newindex = function() assert(false, "Trying to modify an immutable table", 1) end,
		__name = "immutable_meta",
	}
	__empty_meta = {
		__newindex = function() assert(false, "Trying to modify the empty table", 1) end,
		__name = "__empty_meta"
	}
	__empty_meta.__metatable = __empty_meta -- raise an error if the metatable is changed
	empty_table = setmetatable({}, __empty_meta)
	function empty_func() end
	function return_true() return true end
	function return_0() return 0 end
	function return_100() return 100 end
	function return_first(a) return a end
	function return_second(a, b) return b end
	function return_empty_str() return "" end
	empty_box = box()
	box1000 = sizebox(0, 0, 1000, 1000)
	point20 = point(0, 0)
	point30 = point(0, 0, 0)
	box30 = box(0, 0, 0, 1, 1, 1)
	axis_x = point(4096, 0, 0)
	axis_y = point(0, 4096, 0)
	axis_z = point(0, 0, 4096)
	axis_minus_z = point(0, 0, -4096)
	
	local undefined_meta = {
		__newindex = function() assert(false, "Trying to modify the Undefined value", 1) end,
		__toluacode = function(self, indent, pstr)
			local code = "__Undefined"
			if pstr then
				return pstr:append(code)
			else
				return code
			end
		end,
		__tostring = function(self)
			return "__Undefined__"
		end,
		__name = "__Undefined",
	}
	__Undefined = setmetatable({}, undefined_meta)
	undefined_meta.__metatable = undefined_meta -- raise an error if the metatable is changed
end

function Undefined()
	return __Undefined
end
	
local type = type

dbg = empty_func -- WILL BE REMOVED IN GOLD MASTER

function readonlytable(table)
	return setmetatable({}, {
		__index = table,
		__newindex = function(table, key, value)
			assert(false, "Trying to modify a read-only table!")
		end,
	})
end

max_int = 2^31 - 1
min_int = -(2^31)
max_int64 = 2^63 - 1
min_int64 = -(2^63)

local function tostring(val)
	if type(val) == "function" then
		local debug_info = debug.getinfo(val, "Sn")
		return debug_info.short_src .. "(" .. debug_info.linedefined .. ")"
	end
	return _G.tostring(val)
end

function concat_params(sep, ...)
	local p = pack_params(...)
	if p then
		for i = 1, #p do
			p[i] = tostring(p[i])
		end
		return table.concat(p, sep)
	end
	return ""
end

--- Converts the arguments to a string to be printed in the game console in a convenient way.
-- @cstyle string print_format(...).
function print_format(...)
	local count = count_params(...)
	if count == 0 then
		return
	end
	local arg = {...}
	for i = count, 1, -1 do
		if arg[i] ~= nil then
			break
		end
		count = count - 1
	end
	if count == 1 and type(arg[1])=="table" then
		return table.format(arg[1], 3, 175)
	end
	for i = 1, count do
		arg[i] = type(arg[i])=="table" and table.format(arg[i], 1, -1) or tostring(arg[i])
	end
	return table.concat(arg, " ")
end

--- Creates a print function to be used locally within a subsystem
--[[
	my_print = CreatePrint{
		"tag",         -- comment out to disable these prints; all prints will be prefixed with [tag]; "" to print, but without tag
		trace = "line", -- "line" for call line or "stack" for entire call stack
		timestamp = "realtime", -- "realtime", "gametime" or "both"
		output = ConsolePrint, -- OutputDebugString, etc.
		format = "printf", -- use printf format for this print
	}
	usage: my_print("message", table, integer, string, ...)
	usage: my_print("once", "message", table, integer, string, ...)
]]--
if FirstLoad then
	org_print = print
	once_log = {}
end

function OutputDebugStringNL(s) OutputDebugString(s) OutputDebugString("\r\n") end
function DebugPrintNL(str, ...) DebugPrint(str, ...) DebugPrint("\r\n") end
function DebugPrintf(fmt, ...) DebugPrint(string.format(fmt, ...)) end

local function StringFormatSafe(fmt, ...)
	-- string.format causes a Lua crash if the format args are not correct
	local success, text = pcall(string.format, fmt, ...)
	if success then
		return text
	end
	assert(false, text, 2)
	return ""
end

function CreatePrint(options)
	if not options or not options[1] then
		return empty_func
	end
	local tag
	if type(options[1]) == "string" and options[1] ~= "" then
		tag = "[" .. options[1] .. "] "
	else
		tag = ""
	end
	local trace = options.trace
	local timestamp = options.timestamp
	local format = options.format == "printf" and string.format or options.format or print_format
	format = format == string.format and StringFormatSafe or format -- avoid breaking the Lua execution if the format args are incorrect
	local output
	if Platform.cmdline then
		output = org_print
	else
		output = options.output or ConsolePrint
		if output == OutputDebugString then
			output = OutputDebugStringNL
		end
		if output == DebugPrint then
			output = DebugPrintNL
		end
	end
	local append_new_line = options.append_new_line
	local color_tag
	if options.color then
		local r, g, b = GetRGB(options.color)
		color_tag = string.format("<color %d %d %d>", r, g, b)
	end
		
	return function(once, ...)
		local s
		if once == "once" then
			s = format(...) or ""
			if once_log[s] then
				return
			else
				once_log[s] = true
			end
		else
			s = format(once, ...) or ""
		end
		if timestamp == "realtime" then
			s = string.format("%srt %8d\t%s", tag, RealTime(), s)
		elseif timestamp == "gametime" then
			s = string.format("%sgt %8d\t%s", tag, GameTime(), s)
		elseif timestamp == "precise" then
			s = string.format("%spt %8d\t%s", tag, GetPreciseTicks(), s)
		elseif timestamp then
			s = string.format("%srt %8d gt %7d\t%s", tag, RealTime(), GameTime(), s)
		else
			s = tag .. s
		end
		if trace == "line" then
			s = s .. "\n\t" .. GetCallLine()
		elseif trace == "stack" then
			s = s .. "\n" .. GetStack(2, false, "\t")
		end
		if color_tag then
			s = color_tag .. s .. "</color>"
		end
		if append_new_line then
			s = s .. "\n"
		end
		return output(s)
	end
end

print = CreatePrint{
	"",
	--trace = "stack",
}

printf = CreatePrint{
	"",
	--trace = "stack",
	format = string.format,
}

function DebugPrintf(fmt, ...)
	return DebugPrint(string.format(fmt, ...))
end

local function parse_error(err)
	local file, line, err = string.match(tostring(err), "(.-%.lua):(%d+): (.*)")
	if file and line and io.exists(file) then
		return file, line, err
	end
end

function OnMsg.Autorun()
	LoadingBlacklist = {}
end

--- Protected "silent" versions of 'dofile'. Instead of printing an error, returns ok code followed by error text or execution results.
-- @cstyle void pdofile(filename, fenv, mode).
-- @param filename string; the file name.
-- @param fenv table; execution environment, if not present taken from caller function.
-- @param mode string; controls weather the chuck can be text or binary. Possible values are "b", "t" and "bt".
-- @return ok bool, err text or execution results.
function pdofile(name, fenv, mode)
	if LoadingBlacklist[name] then return false, "Blacklisted" end

	local func, err = loadfile(name, mode, fenv or _ENV)
	if not func then
		return false, err
	end

	return pcall(func)
end

local function procall_helper(ok, ...)
	if not ok then return end
	return ...
end

--- Executes a file and returs the results of the execution. Prints in case of any errors.
-- @cstyle void dofile(filename, fenv).
-- @param filename string; the file name.
-- @param fenv table; execution environment, if not present taken from caller function.
-- @return execution results.
function dofile(name, fenv, ...)
	if LoadingBlacklist[name] then return end
	
	local func, err = loadfile(name, nil, fenv or _ENV)
	if not func then
		syntax_error(err, parse_error(err))
		if parse_error(err) and config.DebugIgnoreErrors then
			syntax_error(string.format("[Compile Error]: Lua compilation error in '%s'!", name))
			FlushLogFile()
			quit(1)
		end
		return
	end

	return procall_helper(procall(func, ...))
end

--- dofolder loads a folder tree of lua files. If there is a "__load.lua" file in a folder then only it is loaded instead of loading all lua files.
-- @cstyle void dofolder(folder, fenv).
-- @param folder string; the folder name.
-- @param fenv string; optional, the envoronment for the code execution.
function dofolder(folder, fenv, ...)
	if LoadingBlacklist[folder] then return end
	-- see if the folder has special init
	local load = folder .. "/__load.lua"
	if io.exists(load) then
		dofile(load, fenv, folder, ...)
		return
	end
	dofolder_files(folder, fenv, ...)
	dofolder_folders(folder, fenv, ...)
end

function dofolder_files(folder, fenv, ...)
	if LoadingBlacklist[folder] then return end
	local files = io.listfiles(folder, "*.lua", "non recursive")
	table.sort(files, CmpLower)
	for i = 1, #files do
		local file = files[i]
		if not string.match(file, ".*[/\\]__[^/\\]*$") then
			dofile(file, fenv, ...)
		end
	end
end

function dofolder_folders(folder, fenv, ...)
	if LoadingBlacklist[folder] then return end
	local folders = io.listfiles(folder, "*", "folders")
	table.sort(folders, CmpLower)
	for i = 1, #folders do
		local folder = folders[i]
		if not string.match(folder, ".*[/\\]__[^/\\]*$") then
			dofolder(folder, fenv, ...)
		end
	end
end

--- Executes a string and returs the results of the execution. Prints in case of any errors.
-- @cstyle void dostring(code, fenv).
-- @param code string; the code to execute.
-- @param fenv table; execution environment, if not present taken from caller function.
-- @return execution results.
function dostring(text, fenv)
	local func, err = load(text, nil, nil, fenv or _ENV)
	if not func then
		syntax_error(err, parse_error(err))
		return
	end
	return procall_helper(procall(func))
end

function LoadConfig(cfg, secret)
	local err, file = AsyncFileToString(cfg)
	if not err then
		local err, text = OSDecryptData(file, secret or "")
		file = text or file
	end
	pcall(load(file or ""))
end

--- Returns a string description of the function, file name and file line it was called from.
-- @cstyle string getfileline(depth).
-- @param depth type int; the level of the call stack to get information from.
-- @return string.
function getfileline(depth)
	local info = type(depth) == "function" and debug.getinfo(depth) or debug.getinfo(2 + (depth or 0))
	local file = io.getmetadata(info.short_src, "os_path") or info.short_src
	return info and string.format("%s(%d): %s %s", file, info.currentline or 0, info.namewhat or "", info.name or "<>")
end

function ReloadLua(dlc)
	if not config.DebugLuaLoad then
		SuspendThreadDebugHook("ReloadLua") -- disable any Lua debug hooks (infinite loop detection, backtracing, Lua debugger)
	end
	local start_time = GetPreciseTicks()
	local ct = CurrentThread()
	ReloadForDlc = dlc or false
	--print("Reloading lua files")
	if MountsByLabel("Lua") == 0 and LuaPackfile then
		MountPack("", LuaPackfile, "in_mem,seethrough,label:Lua")
	end
	if MountsByLabel("Data") == 0 and DataPackfile then
		MountPack("Data", DataPackfile, "in_mem,label:Data")
	end
	const.LuaReloads = (const.LuaReloads or 0) + 1
	Msg("ReloadLua")
	collectgarbage("collect")
	dofile("CommonLua/Core/autorun.lua")
	Msg("Autorun")
	Msg("AutorunEnd")
	MsgClear("AutorunEnd")
	printf("Reloading done in %d ms", GetPreciseTicks() - start_time)
	ReloadForDlc = false
	if ct then
		InterruptAdvance()
	end
	if not config.DebugLuaLoad then
		ResumeThreadDebugHook("ReloadLua")
	end
end

function ResolveHandle(handle)
	if not handle then return end
	local obj = HandleToObject[handle]
	if not obj then
		obj = { handle = handle, [true] = false }
		HandleToObject[handle] = obj
	end
	return obj
end

function GetModifiedProperties(obj, GetPropFunc, ignore_props, props, result)
	GetPropFunc = GetPropFunc or obj.GetProperty
	props = props or obj:GetProperties()
	local prop_eval = prop_eval
	local IsDefaultPropertyValue = obj.IsDefaultPropertyValue
	for i, prop in ipairs(props) do
		if not prop_eval(prop.dont_save, obj, prop) and prop.editor then
			local id = prop.id
			if not ignore_props or not ignore_props[id] then
				local value = GetPropFunc(obj, id, prop)
				if not IsDefaultPropertyValue(obj, id, prop, value) then
					result = result or {}
					result[id] = value
				end
			end
		end
	end
	return result
end

SetObjPropertyList = rawget(_G, "SetObjPropertyList") or function(obj, list)
	if obj and list then
		local SetPropFunc = obj.SetProperty
		for i = 1, #list, 2 do
			SetPropFunc(obj, list[i], list[i + 1])
		end
	end
end

SetArray = rawget(_G, "SetArray") or function(obj, array)
	if obj and array then
		for i = 1, #array do
			rawset(obj, i, array[i])
		end
	end
end

----

local env_defaults = {"PlaceObj", "o", "point", "box", "RGBA", "RGB", "RGBRM", "PackCurveParams", "T", "TConcat", "range", "set"}
function LuaValueEnv(env)
	env = env or {}
	for _, k in ipairs(env_defaults) do
		if env[k] == nil then
			env[k] = rawget(_G, k)
		end
	end
	return setmetatable(env, {
		__index = function (t, key)
			if key ~= "class" then
				assert(false, string.format("missing '%s' used in lua code", key), 1) 
			end
		end})
end

function LuaCodeToObjs(map, script, params)
	params = params or empty_table
	
	local mapx, mapy = terrain.GetMapSize(map)
	local pos = params.pos
	local invalid_center = not pos or pos == InvalidPos() or pos:x() < 0 or pos:y() < 0 or pos:x() > mapx or pos:y() > mapy
	local xc, yc, zc = 0, 0, 0
	if not invalid_center then
		xc, yc, zc = pos:xyz()
	end
	
	local HandleToObject = HandleToObject
	local gofPermanent = const.gofPermanent
	local PlaceObj = PlaceObj
	local g_Classes = g_Classes
	local CObject = CObject
	local InvalidZ = const.InvalidZ
	local SetGameFlags = CObject.SetGameFlags
	local GetCollectionIndex = CObject.GetCollectionIndex
	local SetCollectionIndex = CObject.SetCollectionIndex
	local SetPos = CObject.SetPos
	local SetScale = CObject.SetScale
	local SetAngle = CObject.SetAngle
	local SetAxis = CObject.SetAxis
	local CObject_new = CObject.new
	local IsKindOf = IsKindOf
	local HandleSetMapSlot = HandleSetMapSlot
	local map_slot = map.slot
	local ResolveHandle = ResolveHandle
	local function o(handle)
		handle = HandleSetMapSlot(handle, map_slot)
		return ResolveHandle(handle)
	end
	
	local AdjustPos, AdjustPosXY, AdjustPosXYZ
	if params.no_pos_clamp then
		AdjustPosXY = function(x, y)
			return x + xc, y + yc
		end
		AdjustPosXYZ = function(x, y, z)
			return x + xc, y + yc, z and zc and (z + zc) or InvalidZ
		end
	else
		AdjustPosXY = function(x, y)
			return Clamp(x + xc, 0, mapx), Clamp(y + yc, 0, mapy)
		end
		AdjustPosXYZ = function(x, y, z)
			return Clamp(x + xc, 0, mapx), Clamp(y + yc, 0, mapy), z and zc and (z + zc) or InvalidZ
		end
	end
	if params.no_z then
		AdjustPos = function(pt)
			if pt then
				return point(AdjustPosXY(pt:xy()))
			end
		end
	else
		AdjustPos = function(pt)
			if pt then
				return point(AdjustPosXYZ(pt:xyz()))
			end
		end
	end
	
	local exec = params.exec
	local handle_provider = params.handle_provider
	local no_collections = params.no_collections
	local collection_index_provider = params.collection_index_provider
	local ground_offsets = params.ground_offsets
	local normal_offsets = params.normal_offsets
	
	local func, err
	local objs = {}
	local collection_remap = {}
	if type(script) == "string" then
		local comment_tag = params.comment_tag or "--[[HGE place script]]--"
		if not params.is_file and comment_tag ~= "" and not string.starts_with(script, comment_tag) then
			return false, "invalid script"
		end

		local env = {
			SetObjectsCenter = function(center)
				if invalid_center then
					xc, yc, zc = center:xyz()
				end
			end,
			PlaceObj = function (class, values, arr, handle, ...)
				local is_collection = class == "Collection"
				if no_collections and is_collection then
					return
				end
				
				-- handle nested objects properties
				if not IsKindOf(g_Classes[class], "CObject") then
					return PlaceObj(class, values, arr, handle, ...)
				end

				if handle_provider then
					handle = handle_provider(class, values)
					handle = HandleSetMapSlot(handle, map_slot)
				else
					handle = HandleSetMapSlot(handle, map_slot)
					handle = handle and not HandleToObject[handle] and handle
				end
				local col_idx
				if is_collection then
					for i = 1, #values, 2 do
						if values[i] == "Index" then
							col_idx = values[i + 1]
							if collection_index_provider then
								values[i + 1] = collection_index_provider(col_idx)
							end
							break
						end
					end
				else
					for i = 1, #values, 2 do
						if values[i] == "Pos" then
							values[i + 1] = AdjustPos(values[i + 1])
							break
						end
					end
				end
				
				local obj = PlaceObj(class, values, arr, handle, map_slot)
				if is_collection and col_idx and col_idx ~= 0 then
					collection_remap[col_idx] = obj.Index
				end
				if exec then exec(obj) end
				objs[#objs + 1] = obj
			end,
			PlaceGrass = function(class, x, y, s, a, ox, oy, oz)
				local classdef = g_Classes[class]
				if not classdef then
					assert(false, "No such class: " .. class)
					return
				end
				local obj = CObject_new(classdef)
				x, y = AdjustPosXY(x, y)
				SetPos(obj, x, y, InvalidZ)
				if s then SetScale(obj, s) end
				if a then SetAngle(obj, a) end
				if ox then SetAxis(obj, ox, oy, oz) end
				if exec then exec(obj) end
				objs[#objs + 1] = obj
			end,
			PlaceCObjects = function(data)
				local new_objs = exec and {} or objs
				local err = PlaceAndInitBin(data, point(xc, yc, zc), new_objs, ground_offsets, normal_offsets, params.no_pos_clamp)
				if err then
					assert(false, "Failed to decode object stream " .. comment_tag .. ": " .. err)
					return
				end
				if exec then
					for i=1,#new_objs do
						local obj = new_objs[i]
						exec(obj)
						objs[#objs + 1] = obj
					end
				end
			end,
			o = o,
			point = point,
			box = box,
			LoadGrid = function (data, ...)
				data = data or ""
				local grid, err = LoadGrid(data, ...)
				if not grid and data ~= "" then
					assert(false, err)
				end
				return grid
			end,
			GridReadStr = function (data, ...)
				data = data or ""
				local grid, err = GridReadStr(data, ...)
				if not grid and data ~= "" then
					assert(false, err)
				end
				return grid
			end,
			InvalidPos = InvalidPos,
			RGBA = RGBA,
			RGB = RGB,
			RGBRM = RGBRM,
			T = T,
			range = range,
			set = set,
			PlaceAndInit4 = PlaceAndInit4,
			PlaceAndInit_v2 = PlaceAndInit_v2,
		}
		if params.is_file then
			func, err = loadfile(script, nil, env)
		else
			func, err = load(script, nil, nil, env)
		end
		assert(func, err)
		if not func then
			return false, err
		end
	elseif type(script) == "function" then
		func = script
	else
		return false, "invalid script"
	end

	map:SuspendPassEdits("LuaCodeToObjs")
	func()
	
	table.validate(objs)
	
	local locked_idx = editor.GetLockedCollectionIdx()
	for i = 1,#objs do
		local obj = objs[i]
		if not handle_provider then
			SetGameFlags(obj, gofPermanent)
		end
		if not no_collections then
			local idx = GetCollectionIndex(obj)
			idx = idx ~= 0 and collection_remap[idx] or locked_idx
			SetCollectionIndex(obj, idx)
		end
		if obj.__ancestors.Object then
			obj:PostLoad("paste")
		end
	end

	UpdateCollectionsEditor()
	map:ResumePassEdits("LuaCodeToObjs")
	
	return objs
end

local empty_func = empty_func
function sorted_pairs(t)
	if not t then return empty_func end
	local first_key = next(t)
	if first_key == nil then 
		return empty_func -- the table has no elements
	elseif next(t, first_key) == nil then 
		return pairs(t) -- the table has only one element
	end
	local keys = table.keys(t, true)
	local n = 1
	return function(t, key)
		key = keys[n]
		assert(type(key) ~= "table") --cant sort table keys, it will cause desyncs
		n = n + 1
		if key == nil then return end
		return key, t[key]
	end, t, nil
end

function sorted_handled_obj_key_pairs(t) --note that it traverses only obj keys and skips the rest
	if not t then return empty_func end
	local first_key = next(t)
	if first_key == nil then 
		return empty_func
	elseif next(t, first_key) == nil then 
		return pairs(t) 
	end
	local handleToVal = {}
	local handleToKey = {}
	local orderT = {}
	local n = 1
	for k, v in pairs(t) do
		if IsKindOf(k, "Object") then
			local h = k.handle
			handleToVal[h] = v
			handleToKey[h] = k
			orderT[n] = h
			n = n + 1
		end
	end
	
	table.sort(orderT, lessthan)
	n = 1
	
	return function(t, key)
		local h = orderT[n]
		n = n + 1
		if h == nil then return end
		return handleToKey[h], handleToVal[h]
	end, t, nil
end

if FirstLoad then
	g_old_pairs = pairs
end
function totally_async_pairs(t)
	if not t then return empty_func end
	local first_key = next(t)
	if first_key == nil then 
		return empty_func -- the table has no elements
	elseif next(t, first_key) == nil then 
		return g_old_pairs(t) -- the table has only one element
	end
	local keys = table.keys(t)
	local rand_idx = AsyncRand(#keys - 1) + 1
	keys[1], keys[rand_idx] = keys[rand_idx], keys[1]
	local n = 1
	return function(t, key)
		key = keys[n]
		n = n + 1
		if key == nil then return end
		return key, t[key]
	end, t, nil
end

if Platform.developer then
function simple_key_pairs(t)
		for key in g_old_pairs(t) do
			local tkey = type(key)
			assert(tkey == "number" or tkey == "boolean")
		end
	return g_old_pairs(t)
end
else
	simple_key_pairs = pairs
end


----- random array iterator

local large_primes = { -- using different primes improves somewhat the possible permutations received
	2000000011, 2000025539, 2000049899, 2000074933, 2000092243, 2000130467, 2000193983, 2000233049, 2000258899, 2000323693, 
	2000398357, 2000424479, 2000449897, 2000493491, 2000541203, 2000553461, 2000574853, 2000610511, 2000685233, 2000699957,
	2000776051, 2000802673, 2000854319, 2000892217, 
}
-- if seed is string it is used as an InteractionRand() parameter
-- if seed is nil or false then AsyncRand() is used
function random_ipairs(list, seed) -- iterates over list items in random(ish) order
	if not list or #list < 2 then
		return ipairs(list)
	end
	if type(seed) == "string" then seed = InteractionRand(#list * #large_primes, seed) end
	seed = abs(seed or AsyncRand(#list * #large_primes))
	local last
	local large_prime = large_primes[1 + (seed / #list) % #large_primes]
	return function(list, index)
		index = 1 + (index - 1 + large_prime) % #list
		if index == last then return end
		last = last or index
		return index, list[index]
	end, list, seed % #list + 1
end

-- if seed is string it is used as an InteractionRand() parameter
-- if seed is nil or false then AsyncRand() is used
function random_index(max, seed) -- returns values from [0 .. max - 1] in random(ish) order
	if (max or 0) < 1 then 
		return empty_func
	end
	if type(seed) == "string" then seed = InteractionRand(max * #large_primes, seed) end
	seed = abs(seed or AsyncRand(max * #large_primes))
	local last
	local large_prime = large_primes[1 + (seed / max) % #large_primes]
	return function(max, index)
		index = (index + large_prime) % max
		if index == last then return end
		last = last or index
		return index
	end, max, seed % max
end

function GetMetatableName(tbl)
	local meta = type(tbl) == "table" and getmetatable(tbl)
	return meta and rawget(meta, "__name")
end

--- Makes certain fields in a table refer to engine exported variables (LuaVars)
-- The values of all matching fields are set to the corresponding engine exported variable (LuaVar)
-- Any further read/writes to matching fields are redirected to LuaVar get/set calls
-- @cstyle void SetupVarTable(table table, string prefix).
-- @param table - the table to be modified; modifies metatable.
-- @param prefix - a prefix used to match engine exported vars (LuaVars) to table fields - a field matches when <engine var> == <prefix><field>

function SetupVarTable(table, prefix)
	if FirstLoad and getmetatable(table) then
		error("SetupVarTable requires a table without a metatable", 1)
		return
	end
	
	setmetatable(table, nil)

	local vars = {}
	for key, value in pairs(EnumEngineVars(prefix)) do
		vars[key] = true
		local new_value = table[key]
		if new_value == nil then
			local subtable_key = string.match(key, "([%w_]*)%.")
			local subtable = subtable_key and table[subtable_key]
			if subtable_key and not (subtable and getmetatable(subtable)) then
				subtable = subtable or {}
				SetupVarTable(subtable, prefix .. subtable_key .. ".")
				table[subtable_key] = subtable
			end
		elseif new_value ~= nil and new_value ~= value then
			SetEngineVar(prefix, key, new_value)
		end
		table[key] = nil
	end

	local meta = {
		__name = "var_table",
		
		__index = function (table, key)
			if vars[key] then
				return GetEngineVar(prefix, key)
			end
		end,

		__newindex_locked = function (table, key, value)
			if vars[key] then
				SetEngineVar(prefix, key, value)
			else
				error("Trying to create new value " .. prefix .. key, 1)
			end
		end,

		__newindex_unlocked = function (table, key, value)
			if vars[key] then
				SetEngineVar(prefix, key, value)
			else
				rawset(table, key, value)
			end
		end,

		__enum = function(table)
			local bVars = true
			return function(table, key)
				if bVars then
					key = next(vars, key)
					if key ~= nil then
						return key, GetEngineVar(prefix, key)
					end
					bVars = false
				end
				return next(table, key)
			end,
			table,
			nil
		end,
	}
	meta.__newindex = meta.__newindex_unlocked
	setmetatable(table, meta)
	
	return vars
end

function SetVarTableLock(table, bLock)
	local meta = getmetatable(table)
	meta.__newindex = bLock and meta.__newindex_locked or meta.__newindex_unlocked
end

function parallel_foreach(array, func, timeout, threads)
	local thread = CurrentThread()
	assert(thread)
	if not array or not thread or not func then return "bad params" end
	if #array == 0 then return end
	threads = threads or tonumber(os.getenv("NUMBER_OF_PROCESSORS"))
	threads = Min(threads or #array, #array)
	local err
	local counter = 1
	local items = #array

	local function worker()
		while not err and counter <= items do
			local idx = counter
			counter = counter + 1
			err = err or func(array[idx], idx)
		end
		threads = threads - 1
		if threads == 0 then
			Wakeup(thread)
		end
	end

	for i = 1, threads do
		CreateRealTimeThread(worker)
	end

	if WaitWakeup(timeout) then
		return err
	end
	-- in case of a timeout stop threads from making additional calls
	counter = items + 1
	threads = -1
	return "timeout"
end

function ConvertFromOSPath(path, base_folder)
	-- find a suffix of path which starts with base_folder; preserves case; flips slashes to forward
	-- e.g. ConvertFromOSPath("C:\\Src\\GangsAssets\\source\\Textures\\Particles\\pesho.tga", "Textures") -> "Textures/Particles/pesho.tga"
	if not base_folder then return path end
	if not string.ends_with(base_folder, "/") and not string.ends_with(base_folder, "\\")  then
		base_folder = base_folder .. "/"
	end
	base_folder = string.gsub(base_folder, "/", "\\")
	
	local re = string.format(".*\\%s(.*)$", string.lower(base_folder))
	local filename = string.match(string.lower(path):gsub("/", "\\"), re)
	if filename then
		return string.gsub(base_folder .. string.sub(path, -#filename), "\\", "/")
	end
	return path
end

function SplitFilePathToSegments(path)
	path = path:gsub("[\\/]+", '/')
	local segments = {}
	for segment in string.gmatch(path, '[^/]+') do
		table.insert(segments, segment)
	end
	return segments
end

function GetRelativePath(path, base, game_path)
	if not path then return path end
	path = SplitFilePathToSegments(path)
	base = SplitFilePathToSegments(base)
	game_path = SplitFilePathToSegments(game_path)

	for key, value in ipairs(base) do
		if value ~= path[key] then
			return false
		end
	end

	local moved = table.move(path, #base + 1, #path, #game_path + 1, game_path)
	return table.concat(moved, '/')
end


----- MapVars (persistable, reset at map change)

MapVars = {}
PersistableMapVars = {}
MapVarValues = {}
OldMapVar = {} -- !!! multi-map compatibility
dofile("CommonLua/__OldMapVar.lua")

function MapVar(name, value, meta)
	if type(value) == "table" then
		local org_value = value
		value = function()
			local v = table.copy(org_value, false)
			setmetatable(v, getmetatable(org_value) or meta)
			return v
		end
	end
	if (FirstLoad or rawget(_G, name) == nil) and OldMapVar[name] then
		rawset(_G, name, false)
	end
	if MapVarValues[name] == nil then
		MapVars[#MapVars + 1] = name
	else
		assert(false, "Map var " .. name .. " already registered!")
	end
	MapVarValues[name] = value or false
	PersistableGlobals[name] = OldMapVar[name]
	PersistableMapVars[name] = true
end

local function InitMapVarValue(map, var_name)
	--assert(map[var_name] == nil)
	local value = MapVarValues[var_name]
	if type(value) == "function" then
		value = value(map)
	end
	map[var_name] = value or false
	if map.slot == 1 and OldMapVar[var_name] then -- !!! multi-map compatibility
		_G[var_name] = value or false
	end
end

function OnMsg.NewMap(map, mapdata)
	for _, var_name in ipairs(MapVars) do
		InitMapVarValue(map, var_name)
	end
end

function OnMsg.PersistPostLoad(data)
	for _, var_name in ipairs(MapVars) do
		for _, map in ipairs(LoadedMaps) do
			if map[var_name] == nil then
				InitMapVarValue(map, var_name)
			end
		end
	end
end

function OnMsg.Autorun() -- hook the handler below after everything else -- !!! multi-map compatibility
function OnMsg.PostDoneMap(map)
	if map.slot ~= 1 then return end
	for _, name in ipairs(MapVars) do
		if OldMapVar[name] then
			_G[name] = false
		end
	end
end
end


----- GameVars (persistable, reset on new game)

GameVars = {}
GameVarValues = {}

function GameVar(name, value, meta)
	if type(value) == "table" then
		local org_value = value
		value = function()
			local v = table.copy(org_value, false)
			setmetatable(v, getmetatable(org_value) or meta)
			return v
		end
	end
	if FirstLoad or rawget(_G, name) == nil then
		rawset(_G, name, false)
	end
	GameVars[#GameVars + 1] = name
	GameVarValues[name] = value or false
	PersistableGlobals[name] = true
end

function OnMsg.NewGame()
	for _, name in ipairs(GameVars) do
		local value = GameVarValues[name]
		if type(value) == "function" then
			value = value()
		end
		_G[name] = value or false
	end
end

function OnMsg.Autorun() -- hook the handler below after everything else
function OnMsg.DoneGame()
	for _, name in ipairs(GameVars) do
		_G[name] = false
	end
end
end

function OnMsg.PersistPostLoad(data)
	-- create missing game vars (unexisting at the time of the save)
	for _, name in ipairs(GameVars) do
		if data[name] == nil then
			local value = GameVarValues[name]
			if type(value) == "function" then
				value = value()
			end
			_G[name] = value or false
		end
	end
end

function GetCurrentGameVarValues()
	local gvars = {}
	for _, name in ipairs(GameVars) do
		gvars[name] = _G[name]
	end
	return gvars
end

function GetPersistableGameVarValues()
	local gvars = {}
	for _, name in ipairs(GameVars) do
		if PersistableGlobals[name] then
			gvars[name] = _G[name]
		end
	end
	return gvars
end


function LoadLogfile(max_lines, as_table)
	FlushLogFile()
	local f, err = io.open(GetLogFile(), "r")
	if not f then
		return err
	end

	local lines = {}
	local first_err = false
	for line in f:lines() do
		lines[#lines + 1] = line
		if max_lines and #lines > max_lines then
			table.remove(lines, 1)
		end
		if not first_err and (string.find(line, "Error%]") or string.find(line, "%[Console%]")) then
			first_err = line
		end
	end
	f:close()
	return as_table and lines or table.concat(lines, "\n"), first_err
end

function BraidRandomCreate(...)
	local seed, _ = xxhash(...)
	_, seed = BraidRandom(seed)
	_, seed = BraidRandom(seed)
	return function (...)
		local rand
		rand, seed = BraidRandom(seed, ...)
		return rand
	end
end

function RandPoint(ampx, ampy, ampz, seed)
	ampy = ampy or ampx
	ampz = ampz or ampx
	seed = seed or AsyncRand()
	local x, y, z
	x, seed = BraidRandom(seed, -ampx, ampx)
	y, seed = BraidRandom(seed, -ampy, ampy)
	z, seed = BraidRandom(seed, -ampz, ampz)
	return point(x, y, z) 
end

local keep_ref_thread
local keep_ref_objects

function KeepRefForRendering(obj, free_handler)
	if not keep_ref_thread then
		keep_ref_thread = CreateRealTimeThread(function()
			local f1, f2, f3
			repeat
				WaitMsg("OnRender")
				for i=1,#f1 do
					local handler = type(f1[i]) == "table" and rawget(f1[i], "__free_handler")
					if handler then
						handler(f1[i].__obj)
					end
				end
				f1, f2, f3 = f2, f3, keep_ref_objects
				keep_ref_objects = nil
			until not (f1 or f2 or f3)
			keep_ref_thread = false
		end)
	end
	if free_handler then
		obj = { __obj = obj, __free_handler = free_handler }
	end
	if keep_ref_objects then
		keep_ref_objects[#keep_ref_objects + 1] = obj
	else
		keep_ref_objects  = {obj}
	end
end

----

if FirstLoad then
	g_ReleaseNextFrame = { [1] = {} , [2] = {} }
end
local g_ReleaseNextFrame = g_ReleaseNextFrame

function OnMsg.OnRender()
	if #g_ReleaseNextFrame[1] == 0 and #g_ReleaseNextFrame[2] == 0 then return end
	
	g_ReleaseNextFrame[1] = g_ReleaseNextFrame[2]
	g_ReleaseNextFrame[2] = {}
end

function KeepRefOneFrame(obj)
	if obj then
		table.insert(g_ReleaseNextFrame[#g_ReleaseNextFrame], obj)
	end
end

----

function SetupFuncCallTable(func)
	local table = {}
	setmetatable(table, {
		__newindex = function (table, key, value)
			return func(key, value)
		end,
		__call = function (table, ...)
			return func(...)
		end,
	})
	return table
end

function AsyncEmptyPath(path)
	if (path or "") == "" or path == "./" or path == "../" then return "Cannot delete path " .. tostring(path) end
	local err, files = AsyncListFiles(path, "*", "recursive")
	if err then return err end
	if #files > 0 then
		err = AsyncFileDelete(files)
		if err then return err end
	end
	local err, folders = AsyncListFiles(path, "*", "recursive,folders")
	if err then return err end
	if #folders > 0 then
		table.sort(folders) -- so we can be sure to delete subfolders before root folders
		table.reverse(folders)
		err = AsyncFileDelete(folders)
		if err then return err end
	end
	return nil, #files, #folders
end

function AsyncDeletePath(path)
	local err = AsyncEmptyPath(path)
	if err then return err end
	return AsyncFileDelete(path)
end


-- SVN stub
function SVNDeleteFile(path)
	local err = AsyncFileDelete(path)
	if err then return false, err end
	return true
end
function SVNAddFile() end
function SVNMoveFile(old_path, new_path)
	local err = AsyncCopyFile(old_path, new_path, "raw")
	return err or AsyncFileDelete(old_path)
end

function SVNShowCommit(path, message)
	local logmsg = ""
	local TempSvnFolder = "TmpData/SVN/"
	local TempFile = TempSvnFolder .. "svnmsgtemp.txt"
	if message and message ~= "" then
		AsyncCreatePath(TempSvnFolder)
		local err = AsyncStringToFile(TempFile, message)
		if not err then
			logmsg = string.format("/logmsgfile:\"%s\"", ConvertToOSPath(TempFile))
		end
	end
	local path = ConvertToOSPath(path)
	local cmd = string.format('TortoiseProc /command:commit /notempfile /closeonend /path:"%s" %s', path, logmsg)
	return AsyncExec(cmd)
end

function SVNShowLog(path)
	CreateRealTimeThread(function()
		AsyncExec(string.format('TortoiseProc /command:log /notempfile /closeonend /path:"%s"', ConvertToOSPath(path)))
	end)
end

function SVNShowBlame(path)
	local path = ConvertToOSPath(path)
	local rev = LuaRevision
	local cmd = string.format('TortoiseProc /command:blame /notempfile /closeonend /ignoreeol /ignoreallspaces /startrev:1 /endrev:%d /path:"%s"', rev, path)
	AsyncExec(cmd)
end

function SVNShowDiff(path)
	local path = ConvertToOSPath(path)
	local cmd = string.format('TortoiseProc /command:diff /notempfile /closeonend /path:"%s"', path)
	AsyncExec(cmd)
end

local ExtractedSvnInfoValues = {
	{ key = "localPath", re = "Working Copy Root Path: (.-)[\r\n]+"},
	{ key = "branch", re = "URL: (.-)[\r\n]+"},
	{ key = "relative_url", re = "Relative URL: (.-)[\r\n]+"},
	{ key = "root", re = "Repository Root: (.-)[\r\n]+"},
	{ key = "revision", re = "Revision: (%d+)", number = true},
	{ key = "kind", re = "Node Kind: ([%w_]+)"},
	{ key = "depth", re = "Depth: ([%w_]+)", default = "infinity" },
	{ key = "author", re = "Last Changed Author: ([%w_]+)"},
	{ key = "last_revision", re = "Last Changed Rev: (%d+)", number = true},
	{ key = "date", re = "Last Changed Date: (%d%d%d%d%-%d%d%-%d%d %d%d:%d%d:%d%d)"},
	{ key = "text_date", re = "Text Last Updated: (%d%d%d%d%-%d%d%-%d%d %d%d:%d%d:%d%d)"},
	{ key = "checksum", re = "Checksum: (%w+)"}
}

local SvnInfoCache = {} -- GetSvnInfo is dev only so it's ok having such cache

function GetSvnInfo(target, env)
	local svn_info_values = SvnInfoCache[target]
	if not svn_info_values then
		local folder, filename, ext = SplitPath(target)
		local file = filename .. ext
		if file == "" then
			file = "."
		end
		local err, exit_code, output, err_messsage = AsyncExec("svn info " .. file, ConvertToOSPath(folder), true, true, "belownormal")
		if err then
			return err, nil, exit_code, output, err_messsage
		end

		svn_info_values = {}
		for _, value in ipairs(output and ExtractedSvnInfoValues) do
			local m = string.match(output, value.re) or value.default
			if m then
				svn_info_values[value.key] = value.number and tonumber(m) or m
			end
		end
		SvnInfoCache[target] = svn_info_values
	end
	return nil, svn_info_values
end

function AsyncSVNCheckout(targets, root, address)
	root = SlashTerminate(root:gsub("[\\/]+", "/"))
	local err, root_svn_info = GetSvnInfo(root)
	if err then return err end
	if not next(root_svn_info) or not io.exists(root) then
		if not address then return "missing repository address" end
		local root = ConvertToOSPath(root):gsub("[\\/]+", "/")
		local cmd = string.format('svn checkout --non-interactive "%s" "%s" --depth immediates', address, root)
		local err, error_code, stdout, stderr = AsyncExec(cmd, "", true, true)
		if err or error_code ~= 0 then
			return err or "error_code != 0", stderr
		end
	elseif address then
		if not root_svn_info.branch == address then
			return "Specified repository root is already checked out with another address: \n" .. root_svn_info.branch
		end
	end

	local enum_to_depth = {
		[SourceControl.DepthEmpty] = "empty",
		[SourceControl.DepthFiles] = "files",
		[SourceControl.DepthImmediates] = "immediates",
		[SourceControl.DepthInfinity] = "infinity",
	}
	table.append(enum_to_depth, table.invert(enum_to_depth))

	local paths_to_update = {}
	parallel_foreach(targets, function(input)
		local file, checkout_depth
		if type(input) ~= "string" then
			file = input.path
			checkout_depth = input.depth or SourceControl.DepthInfinity
		else
			file = input
			checkout_depth = SourceControl.DepthInfinity
		end
			
		local file_name = file:gsub("[\\/]+", "/")
		if file_name[#file_name] == "/" then
			file_name = file_name:sub(1, -2)
		end
		
		local err, file_svn_info = GetSvnInfo(file_name)

		if not next(file_svn_info) then
			local parent_path = root:sub(1, -2)
			for _, folder in ipairs(file_name:sub(#root, -1):split("/")) do
				if folder ~= "" then
					parent_path = parent_path .. "/" .. folder
					if not paths_to_update[parent_path] then
						local err, info = GetSvnInfo(parent_path)
						if not next(info) or info.depth == "exclude" then
							paths_to_update[parent_path] = SourceControl.DepthEmpty
						end
					end
				end
			end
			paths_to_update[parent_path] = checkout_depth
		elseif not enum_to_depth[file_svn_info.depth] or enum_to_depth[file_svn_info.depth] < checkout_depth then
			paths_to_update[file_name] = checkout_depth
		end
	end)

	for path, depth in sorted_pairs(paths_to_update) do
		local err, error_code, stdout, stderr = AsyncExec(string.format('svn update --force --set-depth=%s "%s"', enum_to_depth[depth], ConvertToOSPath(path)), "", true, true)
		if err or error_code ~= 0 then
			return err or "error_code != 0", stderr
		end
		SvnInfoCache[path] = nil
	end
end

function StringToFileIfDifferent(filename, data)
	local err, old_data = AsyncFileToString(filename, nil, nil, "pstr")
	if not err then
		local same = old_data:equals(data)
		old_data:free()
		if same then return end
	end
	local dir = SplitPath(filename)
	AsyncCreatePath(dir)
	return AsyncStringToFile(filename, data)
end

function SaveSVNFile(file_path, data, is_local)
	local exists = io.exists(file_path)
	if not exists then
		local path = SplitPath(file_path)
		AsyncCreatePath(path)
		if not is_local then
			SVNAddFile(path)
		end
		if path:starts_with("CommonLua/Libs/") then
			local idx1 = path:find("/Data/", 1, true)
			local idx2 = path:find("/XTemplates/", 1, true)
			local idx = (idx1 and idx1 + #"/Data") or (idx2 and idx2 + #"/XTemplates")
			if idx then
				local load_lua_path = path:sub(1, idx - 1) .. "/__load.lua"
				if not io.exists(load_lua_path) then
					AsyncStringToFile(load_lua_path, "")
					if not is_local then
						SVNAddFile(load_lua_path)
					end
				end
			end
		end
	end
	local err = StringToFileIfDifferent(file_path, data)
	if err then return err end
	if not exists and not is_local then
		SVNAddFile(file_path)
	end
	if file_path:ends_with(".lua") then
		CacheLuaSourceFile(file_path, data)
	end
end

function GetUnusedLibs()
	local libs = {}
	local paths = {}
	table.iappend(paths, io.listfiles("CommonLua/Libs/", "*", "non recursive"))
	table.iappend(paths, io.listfiles("CommonLua/Libs/", "*", "folders"))
	for i, path in ripairs(paths) do
		local _, lib, _ = SplitPath(path)
		if not Libs[lib] and not string.starts_with(lib, "__") then
			libs[lib] = true
		end
	end
	return libs
end

function GetUnpackedLuaRevision(env, path, fallback_revision)
	if not Platform.cmdline and not config.RunUnpacked then
		return false
	end
	if env then
		path = expand_vars(path or "$(project)/..", env)
	else
		path = path or "svnSrc/."
	end
	local dir = ConvertToOSPath(path)
	local err, exit_code, output, err_messsage = AsyncExec("svn info .", dir, true, true)
	if not err and exit_code ~= 0 then
		err = "Exit code (" .. tostring(exit_code) .. ")"
		if (err_messsage or "") ~= "" then
			err = err .. ": " .. tostring(err_messsage)
		end
	end
	if not err then
		local rev = string.match(output or "", "Last Changed Rev: (%d+)")
		rev = tonumber(rev) or -1
		assert(rev ~= -1)
		if rev == -1 then
			return false, "Failed to parse revision info"
		end
		return rev
	elseif type(fallback_revision) == "number" then
		return fallback_revision
	else
		if env then
			env:error("svn info '%s' err '%s'", dir, err)
		else
			assert(false, string.format("svn info '%s' err '%s'", dir, err))
		end
		return false, err
	end
end

function ShowLog()
	CreateRealTimeThread(function()
		FlushLogFile()
		OpenTextFileWithEditorOfChoice(GetLogFile())
	end)
end

function OpenTextFileWithEditorOfChoice(file, line, column)
	file = file or ""
	if file == "" then return end
	file = ConvertToOSPath(file)
	line = line or 0
	column = column or 0
	if config.EditorVSCode then
		AsyncExec("cmd /c code -r -g \"" .. file .. ":" .. line .. ":" .. column .. "\"", nil, true)
	elseif config.EditorGed or not Platform.desktop then
		OpenGedApp("GedFileEditor", false, { file_name = file })
	else
		local err = AsyncExec("explorer " .. file)
		if err then
			print(err)
			LocateFile(file)
		end
	end
end

function GenerateColor(color, variation)
	local r, g, b = GetRGB(color)
	local vr, vg, vb = GetRGB(variation)
	local red = r + AsyncRand(2*vr+1) - vr
	local green = g + AsyncRand(2*vg+1) - vg
	local blue = b + AsyncRand(2*vb+1)- vb
	return RGB(red, green, blue)
end

local invalid_pos = InvalidPos()
function InvalidPos()
	return invalid_pos
end


-- PeriodicRepeat

PeriodicRepeatNames = {}
PeriodicRepeatInfo = {}
if FirstLoad then
	PeriodicRepeatThreads = {}
end
PersistableGlobals.PeriodicRepeatThreads = true

function DefineRepeat(class, create_thread, name, interval, func, condition)
	assert(not PeriodicRepeatInfo[name], "Duplicated repeat")
	PeriodicRepeatInfo[name] = {
		create_thread,
		interval,
		func,
		condition,
		class or false,
	}
	PeriodicRepeatNames[#PeriodicRepeatNames + 1] = name
end

local function has_game()
	return rawget(_G, "Game")
end

function GameTimeRepeat(name, interval, func, condition)
	return DefineRepeat(nil, CreateGameTimeThread, name, interval, func, condition or has_game)
end

function RealTimeRepeat(name, interval, func, condition)
	return DefineRepeat(nil, CreateRealTimeThread, name, interval, func, condition or has_game)
end

local function PeriodicRepeatCreateThread(name, obj, info)
	if not info then
		info = PeriodicRepeatInfo[name]
		if info[4] and not info[4](obj) then return end -- condition failed
	end
	local thread = info[1](function(name, obj)
		local sleep
		while true do
			do
				local info = PeriodicRepeatInfo[name]
				if not info then -- Lua reload after a Repeat was deleted
					if obj then
						if obj.RepeatThreads[name] == CurrentThread() then
							obj.RepeatThreads[name] = nil
						end
					else
						if PeriodicRepeatThreads[name] == CurrentThread() then
							PeriodicRepeatThreads[name] = nil
						end
					end
					return
				end
				sleep = info[3](sleep, obj) or info[2] or -1
			end
			Sleep(sleep)
		end
	end, name, obj)
	MakeThreadPersistable(thread)
	DeleteThreadWithGame(thread)
	if obj then
		obj.RepeatThreads[name] = thread
		obj:AssociateThread(thread, name)
	else
		PeriodicRepeatThreads[name] = thread
	end
	if not Platform.goldmaster then
		ThreadsSetThreadSource(thread, name, PeriodicRepeatInfo[name][3])
	end
	return thread
end

GlobalRepeatThreadCondition = return_true

function PeriodicRepeatUpdateThreads()
	local PeriodicRepeatThreads = PeriodicRepeatThreads
	local IsValidThread = IsValidThread
	local PeriodicRepeatCreateThread = PeriodicRepeatCreateThread
	local DeleteThread = DeleteThread
	for _, name in ipairs(PeriodicRepeatNames) do
		local info = PeriodicRepeatInfo[name]
		assert(info)
		if info and not info[5] then -- global thread
			if (not info[4] or info[4]()) and GlobalRepeatThreadCondition(name) then -- if thread should be running
				if not IsValidThread(PeriodicRepeatThreads[name]) then
					PeriodicRepeatCreateThread(name, nil, info)
				end
			else
				DeleteThread(PeriodicRepeatThreads[name])
				PeriodicRepeatThreads[name] = nil
			end
		end
	end
end

OnMsg.NewGame = PeriodicRepeatUpdateThreads
OnMsg.DoneGame = PeriodicRepeatUpdateThreads
OnMsg.ReloadLua = PeriodicRepeatUpdateThreads
OnMsg.PersistPostLoad = PeriodicRepeatUpdateThreads

function RestartPeriodicRepeatThread(name)
	DeleteThread(PeriodicRepeatThreads[name])
	local info = PeriodicRepeatInfo[name]
	if info and not info[5] then
		PeriodicRepeatCreateThread(name)
	end
end

function WakeupPeriodicRepeatThread(name, ...)
	local thread = PeriodicRepeatThreads[name]
	return Wakeup(thread, ...)
end

function ObjRepeatCreateThreads(class, obj)
	assert(class and obj)
	local RepeatThreads = obj.RepeatThreads
	local IsValidThread = IsValidThread
	local PeriodicRepeatCreateThread = PeriodicRepeatCreateThread
	for _, name in ipairs(RepeatThreads and PeriodicRepeatNames) do
		local info = PeriodicRepeatInfo[name]
		assert(info)
		if info and info[5] == class and not IsValidThread(RepeatThreads[name]) then
			PeriodicRepeatCreateThread(name, obj)
		end
	end
end

function ObjRepeatDeleteThreads(class, obj)
	local DeleteThread = DeleteThread
	for name, thread in pairs(obj.RepeatThreads) do
		DeleteThread(thread)
	end
end

function ObjRepeatRestart(obj, name)
	DeleteThread(obj and obj.RepeatThreads and obj.RepeatThreads[name])
	local info = PeriodicRepeatInfo[name]
	assert(info)
	if obj and info and info[5] then
		PeriodicRepeatCreateThread(name, obj)
	end
end

function ObjRepeatWakeup(obj, name, ...)
	return Wakeup(obj and obj.RepeatThreads[name], ...)
end

----- MapRepeats

MapVar("RepeatThreads", {})

function HasGameLogic(map)
	local mapdata = IsKindOf(map, "MapDataPreset") and map or (map and map.mapdata)
	return mapdata and mapdata.GameLogic and mapdata.MapType ~= "system"
end

function MapGameTimeRepeat(name, interval, func, condition)
	return DefineRepeat("Map", CreateGameTimeThread, name, interval, func, condition)
end

function MapRealTimeRepeat(name, interval, func, condition)
	return DefineRepeat("Map", CreateRealTimeThread, name, interval, func, condition)
end

function AllMapsCreateThreads()
	for _, map in ipairs(LoadedMaps) do
		ObjRepeatCreateThreads("Map", map)
	end
end

function OnMsg.NewMapLoaded(map)
	ObjRepeatCreateThreads("Map", map)
end

function OnMsg.DoneMap(map)
	ObjRepeatDeleteThreads("Map", map)
end

OnMsg.ReloadLua = AllMapsCreateThreads
OnMsg.PersistPostLoad = AllMapsCreateThreads

---- PostMsg

--- Calls all static messages (and wakes up threads) from a GameTime thread before the end of the current millisecond.
-- @cstyle void PostMsg(message, ...).
-- @param message any value used as message name.
function PostMsg(message, ...)
	local list = PostMsgList
	if list then
		list[#list + 1] = pack_params(message, ...)
		WakeupPeriodicRepeatThread("PostMsgThread")
	else
		Msg(message, ...)
	end
end

function PostMsgClear(message, ...)
	local prev_msg, idx = table.ifind(PostMsgList, message, ...)
	if idx then table.remove(PostMsgList, idx) end
end

GameVar("PostMsgList", {})
local remove = table.remove
local clear = table.clear
GameTimeRepeat("PostMsgThread", 0, function()
	while true do
		local i, list = 1, PostMsgList
		while i <= #list do
			local msg = list[i]
			list[i] = false
			if msg then
				Msg(unpack_params(msg))
			end
			i = i + 1
		end
		clear(list)
		WaitWakeup()
	end
end)


---- DelayedCall

if FirstLoad then
	DelayedCallTime = {}
	DelayedCallParams = {}
	DelayedCallThread = {}
end

local function call_method(self, method, ...)
	self[method](self, ...)
end

function DelayedCall(map, delay, func, ...)
	assert(delay >= 0)
	if not func then return end

	local DelayedCallThread = DelayedCallThread
	local DelayedCallTime = DelayedCallTime
	local DelayedCallParams = DelayedCallParams
	if map then
		if not DelayedCallThread[map] then
			DelayedCallThread[map] = {}
			DelayedCallTime[map] = {}
			DelayedCallParams[map] = {}
		end
		DelayedCallThread = DelayedCallThread[map]
		DelayedCallTime = DelayedCallTime[map]
		DelayedCallParams = DelayedCallParams[map]
	end

	if not IsValidThread(DelayedCallThread[func]) then
		local thread_func = function()
			while WaitWakeup(DelayedCallTime[func] - now()) do
			end
			local params = DelayedCallParams[func]
			DelayedCallTime[func] = nil
			DelayedCallParams[func] = nil
			DelayedCallThread[func] = nil
			local typ = type(func)
			if typ == "function" then
				func(unpack_params(params))
			elseif typ == "table" then
				assert(params and params[1], "Method name required for tables")
				call_method(func, unpack_params(params))
			elseif typ == "string" then
				_G[func](unpack_params(params))
			else
				assert(false, "DelayedCall invalid function type")
			end
		end
		if map then
			DelayedCallThread[func] = map:CreateRealTimeThread(thread_func)
		else
			DelayedCallThread[func] = CreateRealTimeThread(thread_func)
		end
	end
	DelayedCallParams[func] = pack_params(...)
	DelayedCallTime[func] = RealTime() + (delay or 0)
	Wakeup(DelayedCallThread[func])
end

function OnMsg.PostDoneMap(map)
	if not DelayedCallThread[map] then return end

	for _, thread in pairs(DelayedCallThread[map]) do
		DeleteThread(thread)
	end
	DelayedCallTime[map] = nil
	DelayedCallParams[map] = nil
	DelayedCallThread[map] = nil
end

function CallMember(obj_list, member, ...)
	for _, obj in ipairs(obj_list) do
		if obj[member] then obj[member](obj, ...) end
	end
end

function log() end

function TrimUserInput(input, min_len, max_len)
	if type(input) ~= "string" then return end
	input = input:trim_spaces()
	if #input < (min_len or 1) or #input > (max_len or 80) then return end
	return input
end

function IsValidEmail(email)
	if type(email) ~= "string" or (not Platform.developer and email:match("%@example%.com$")) then
		return
	end
	--return email:match(config.EmailPattern or "^[%w\128-\255%!%#%$%%%&%'%*%+%-%/%=%?%^%_%`%{%|%}%~]+%@[%w\128-\255%-%.]+%.[%w\128-\255]+$") or nil
	return email:match(config.EmailPattern or "[^@]+%@[^@]+%.[^@]+$") or nil -- at most one @ and at least one dot after it
end

function IsValidPassword(pass, username)
	if not utf8.IsStrMoniker(pass, config.PasswordMinLen or 8, config.PasswordMaxLen or 128) then
		return false, "bad-password-length"
	end
	if config.PasswordHasMixedDigits ~= false and (not pass:find("%d") or not pass:find("%D")) then
		return false, "no-mixed-digits"
	end
	if not config.PasswordAllowCommon and CommonPasswords and CommonPasswords[pass] then
		return false, "common-pass"
	end
	if not config.PasswordAllowUsername and username and pass:find(username, 1, true) then
		return false, "username-in-pass"
	end
	
	return true
end

function IsValidUserName(name)
	if not utf8.IsStrMoniker(name, config.UsernameMin or 4, config.UsernameMax or 30) then
		return
	end

	return name:match(config.UsernamePattern or "^[%w\128-\255_%-%/%+][%w\128-\255%s_%-%/%+]+[%w\128-\255_%-%/%+]$") and true or false
end

-- the checksum check in this function should be the same in the functions ParseSerial and GenerateSerial
function IsSerialNumberValid(serial, charset)
	serial = tostring(serial):upper()
	local charset = config.SerialCharset or 'ABCDEFGHJKLMNPRTUVWXY346789'
	local set, checksum, g1, g2, g3, g4 = string.match(serial, "^(%w%w%w)(%w)-(%w%w%w%w)-(%w%w%w%w)-(%w%w%w%w)-(%w%w%w%w)$")
	if set then
		local n = abs(xxhash(set, g1, g2, g3, g4)) % #charset + 1
		return charset:sub(n, n) == checksum
	end
end

-- HMAC SHA1 HASH ---------------------------
local last_key, last_ipad, last_opad, last_hash
function Hmac(str, key, fHash)
	fHash = fHash or SHA256
	local ipad, opad = last_ipad, last_opad
	if key ~= last_key or last_hash ~= fHash then
		local key = #key > 64 and fHash(key) or key
		local aipad, aopad = {}, {}
		for i = 1, #key do
			local k = string.byte(key, i)
			aipad[i] = bxor(k, 0x36)
			aopad[i] = bxor(k, 0x5c)
		end
		for i = #key+1, 64 do
			aipad[i] = 0x36
			aopad[i] = 0x5c
		end
		ipad = string.char(unpack_params(aipad))
		opad = string.char(unpack_params(aopad))
		last_key, last_ipad, last_opad = key, ipad, opad
		last_hash = fHash
	end
	str = fHash(opad .. fHash(ipad .. str))
	return str
end

function Hmac64(str, key, fHash)
	return Encode64(Hmac(str, key, fHash))
end

function HashXUID(XUID)
	if type(XUID) ~= "string" then return end
	return Encode64(SHA256("XUID" .. XUID))
end

function MatchIPMask(ip, mask_list)
	if type(ip) ~= "string" then return end
	if not mask_list then return true end
	for i = 1, #mask_list do
		if ip:match(mask_list[i]) then
			return true
		end
	end
end

function IsFSUnpacked()
	return (Platform.pc or Platform.osx or Platform.linux or Platform.ps4) and config.RunUnpacked
end

-- allow the engine to provide its own func
if not rawget(_G, "LocalIPs") then
function LocalIPs()
	return sockResolveName(GetHostName())
end
end

local function IPListInsideHG(item, ...)
	if type(item) ~= "string" then return end
	if item:match("^213%.240%.234%.%d+$") or item:match("^10%.34%.%d+%.%d+$") then return true end
	return IPListInsideHG(...)
end
function insideHG()	
	if Platform.console then return Platform.developer end
	return IPListInsideHG(LocalIPs())
end

if FirstLoad then
	HostName = false
end
function GetHostName()
	HostName = HostName or sockGetHostName() or "unknown"
	return HostName
end

function PlatformName()
	return 	Platform.pc and "pc" or 
				Platform.linux and "linux" or 
				Platform.osx and "osx" or 
				Platform.ios and "ios" or 
				Platform.ps4 and "ps4" or 
				Platform.ps5 and "ps5" or 
				Platform.xbox_one and "xbox_one" or
				Platform.xbox_series and "xbox_series" or
				Platform.switch and "switch" or  
				''
end

function ProviderName()
	return ''
end

function VariantName()
	return Platform.publisher and "publisher" or Platform.demo and "demo" or Platform.beta and "beta" or Platform.developer and "developer" or ''
end

function EncodeHGRunUrl(text)
	local url = Encode64(text)
	url = string.gsub(url, "[\n\r]", "")
	url = string.gsub(url, "=", "%%3D")
	return "hgrun://" .. url
end

function DecodeHGRunUrl(url)
	url = string.match(url, "hgrun://(.*)/")
	url = string.gsub(url, "%%3D", "=")
	url = Decode64(url)
	return url
end

function OpenUrl(url, force_external_browser)
	if Platform.steam and SteamIsOverlayEnabled() and IsSteamLoggedIn() and not force_external_browser then
		SteamActivateGameOverlayToWebPage(url)
	elseif Platform.pc then
		local os_command = string.format("explorer \"%s\"", url)
		os.execute(os_command)
	elseif Platform.osx then
		url = string.gsub(url, "%^", "") -- strip win shell escapes
		OpenNSURL(url)	
	elseif Platform.linux then
		AsyncExec("xdg-open " .. url)
	elseif Platform.xbox then
		XboxLaunchUri(url)
	elseif Platform.playstation then
		AsyncPlayStationShowBrowserDialog(url)
	end
end

-- Helper functions for getting coords on the night sky
function CSphereRA(h, m, s)
	local correction = -2*60 - 27 -- offset from input stars data
	return h*60*60 + m*60 + s + correction
end

function CSphereDec(d, m, s)
	local value = abs(d) * 60*60 + abs(m)*60 + abs(s)
	return d > 0 and value or -value
end

---- Infinite Loop Detection

if FirstLoad then
	IFD_PauseReasons = {}
end

if not rawget(_G, "SetInfiniteLoopDetectionHook") then

ResumeInfiniteLoopDetection = empty_func
PauseInfiniteLoopDetection = empty_func

else

function ResumeInfiniteLoopDetection(reason)
	local reasons = IFD_PauseReasons
	if next(reasons) == nil then
		return
	end
	reason = reason or ""
	reasons[reason] = nil
	if next(reasons) ~= nil then
		return
	end
	config.InfiniteLoopDetection = true
end

function PauseInfiniteLoopDetection(reason)
	reason = reason or ""
	local reasons = IFD_PauseReasons
	if next(reasons) == nil then
		if not config.InfiniteLoopDetection then
			-- disabled by default
			return
		end
		config.InfiniteLoopDetection = false
	elseif reasons[reason] then
		return
	end
	reasons[reason] = true
	return true
end

end -- SetInfiniteLoopDetectionHook

----

function AESEncryptThenHmac(key, data)
	local err, encrypted = AESEncrypt(key, data)
	if err then return err end
	local hmac = Hmac(tostring(encrypted), SHA256(key), SHA256) -- just in case do not reuse the key directly
	if not hmac then return "hmac err" end
	return nil, encrypted .. hmac
end

function AESHmacThenDecrypt(key, data)
	assert(type(data) == "string")
	local hmac_key = SHA256(key)
	local hmac_len = hmac_key:len() -- also a SHA256
	-- sanity-check data size to be at least an AES block + hmac and to be a whole number of AES blocks
	if #data < 16 + hmac_len or #data % 16 ~= 0 then
		return "data err"
	end
	local encrypted = data:sub(1, -(hmac_key:len() + 1))
	local hmac = data:sub(-hmac_key:len())
	local calculated_hmac = Hmac(encrypted, hmac_key, SHA256)
	if not calculated_hmac or calculated_hmac ~= hmac then 
		return "hmac err"
	end
	local err, data = AESDecrypt(key, encrypted)
	return err, data
end

EncryptAuthenticated = AESEncryptThenHmac
DecryptAuthenticated = AESHmacThenDecrypt

if not Platform.cmdline then
	g_encryption_key = SHA256(GetAppId() .. (config.ProjectKey or "1ac7d4eb8be00f1bf6ae7af04142b8fc"))
end

--filename expects full relative path
function SaveLuaTableToDisk(t, filename, key)
	local shouldCompress =         not Platform.console and not Platform.developer
	local shouldEncrypt  = key and not Platform.console and not Platform.developer
	
	local data, success
	data = pstr("return ", 1024)
	local len0 = #data
	ValueToLuaCode(t, nil, data)
	success = #data > len0
	
	if not success then
		IgnoreError("empty data", "SaveLuaTableToDisk")
		return false, "empty data"
	end

	if shouldCompress then
		data = CompressPstr(data)
	end
	
	if shouldEncrypt then
		local err, result = EncryptAuthenticated(key, data)
		if err then
			IgnoreError(err, "SaveLuaTableToDisk")
			-- ATTN: we keep the original data on error
		else
			data = result
		end
	end	
	
	local err = AsyncStringToFile(filename, data, -2, 0, nil) -- -2 = overwrite entire file
	
	if err then
		IgnoreError(err, "SaveLuaTableToDisk")
		return false, err
	end
	
	return true
end

function LoadLuaTableFromDisk(filename, env, key)
	local shouldDecrypt    = key and not Platform.console
	local shouldDecompress =         not Platform.console
	
	local err, data, result
	err, data = AsyncFileToString(filename)
	
	if err then
		IgnoreError(err, "LoadLuaTableFromDisk")
		return false, err
	end
	
	if shouldDecrypt then
		err, result = DecryptAuthenticated(key, data)
		if not err then
			data = result
		else
			-- ATTN: leave original data
		end
	end
	
	local decompressedData = shouldDecompress and not data:starts_with("return ") and Decompress(data)
	if decompressedData then data = decompressedData end
	-- inlined dofile
	local func, err = load(data, nil, nil, env or _ENV)
	if not func then
		return false, "invalid data"
	end
	return procall_helper(procall(func))
end

function RSACreateKeyNoErr(data)
	local err, key = RSACreate(data)
	if err then
		assert(false, "RSA create key err: " .. err)
		return
	end
	return key
end

---- ObjModified

if FirstLoad then
	DelayedObjModifiedList = {}
	DelayedObjModifiedThread = false
	SuspendObjModifiedReasons = {}
	SuspendObjModifiedList = false
end

function ObjListModified(list)
	local IsKindOf, IsValid = IsKindOf, IsValid
	local i = 1
	while true do
		local obj = list[i]
		if obj == nil then
			break
		end
		if obj and (type(obj) ~= "table" or not obj.__ancestors or not obj.__ancestors.CObject or (IsValid(obj) and not IsBeingDestructed(obj))) then
			ObjModified(obj, true)
		end
		i = i + 1
	end
end

function ObjModifiedDelayed(obj)
	if SuspendObjModifiedList then
		return ObjModified(obj)
	end
	local list = DelayedObjModifiedList
	assert(list)
	if not obj or not list or list[obj] then
		return
	end
	list[obj] = true
	list[#list + 1] = obj
	if IsValidThread(DelayedObjModifiedThread) then
		Wakeup(DelayedObjModifiedThread)
		return
	end
	DelayedObjModifiedThread = CreateRealTimeThread(function(list)
		while true do
			procall(ObjListModified, list)
			table.clear(list)
			WaitWakeup()
		end
	end, list)
end

function ObjModifiedIsScheduled(obj)
	return SuspendObjModifiedList and SuspendObjModifiedList[obj] or DelayedObjModifiedList and DelayedObjModifiedList[obj]
end

function ObjModified(obj, instant)
	if not obj then return end
	local objs = SuspendObjModifiedList
	if not objs or instant then
		Msg("ObjModified", obj)
		return
	end
	if objs[obj] then
		table.remove_value(objs, obj)
	else
		objs[obj] = true
	end
	objs[#objs + 1] = obj
end

function SuspendObjModified(reason)
	if next(SuspendObjModifiedReasons) == nil then
		SuspendObjModifiedList = {}
	end
	SuspendObjModifiedReasons[reason] = true
end

function ResumeObjModified(reason)
	if not SuspendObjModifiedReasons[reason] then
		return
	end
	SuspendObjModifiedReasons[reason] = nil
	if next(SuspendObjModifiedReasons) == nil then
		local objs = SuspendObjModifiedList
		SuspendObjModifiedList = false
		procall(ObjListModified, objs)
	end
end

----

function ScaleToFit(child_size, parent_size, clip)
	local x_greater = parent_size:x() * child_size:y() > parent_size:y() * child_size:x()
	if x_greater == not not clip then
		return point(parent_size:x(), child_size:y() * parent_size:x() / child_size:x())
	else
		return point(child_size:x() * parent_size:y() / child_size:y(), parent_size:y())
	end
end

function FitBoxInBox(inner, outer)
	local result = inner
	if result:maxx() > outer:maxx() then
		result = Offset(result, point(outer:maxx() - result:maxx(), 0))
	end
	if result:minx() < outer:minx() then
		result = Offset(result, point(outer:minx() - result:minx(), 0))
	end
	if result:maxy() > outer:maxy() then
		result = Offset(result, point(0, outer:maxy() - result:maxy()))
	end
	if result:miny() < outer:miny() then
		result = Offset(result, point(0, outer:miny() - result:miny()))
	end
	return result
end

function MulDivRoundPoint(point_in, multiplier, divisor)
	if type(multiplier) == "number" then
		multiplier = point(multiplier, multiplier)
	end
	if type(divisor) == "number" then
		divisor = point(divisor, divisor)
	end
	return point(MulDivRound(point_in:x(), multiplier:x(), divisor:x()), MulDivRound(point_in:y(), multiplier:y(), divisor:y()))
end

function ExtractMethodNames(class, method_prefix, exclude_inherited, items)
	items = items or {}
	method_prefix = method_prefix or ""
	local classdef = g_Classes[class]
	if classdef then
		local inherited
		if exclude_inherited then
			for parent in pairs(classdef.__ancestors) do
				inherited = ExtractMethodNames(parent, method_prefix, false, inherited)
			end
		end
		for name, value in pairs(classdef) do
			if type(value) == "function" and type(name) == "string"
			and (not inherited or value ~= inherited[name])
			and (method_prefix == "" or name:starts_with(method_prefix)) then
				items[name] = value
			end
		end
	end
	return items
end

local class_methods_cache = {}

function ClassMethodsCombo(class, method_prefix, additional, exclude_inherited)
	local hash = xxhash(class, method_prefix, additional, exclude_inherited)
	local list = class_methods_cache[hash]
	if not list then
		list = ExtractMethodNames(class, method_prefix, exclude_inherited)
		if additional then
			list[additional] = nil
		end
		list = table.keys(list, true)
		if additional then
			table.insert(list, 1, additional)
		end
		class_methods_cache[hash] = list
	end
	return list
end

function FormatNumberProp(number, scale, precision)
	local suffix = ""
	number = number or 0
	scale = scale or 1
	if type(scale) ~= "number" then
		suffix = " " .. scale
		scale = GetPropScale(scale)
	end
	
	local full_units = number / scale
	if number < 0 and number % scale ~= 0 then
		full_units = full_units + 1
	end
	local fractional_part = abs(number - full_units * scale)
	local number_str = full_units == 0 and number < 0 and "-0" or tostring(full_units)
	
	-- guess precision
	if not precision then
		precision = 1
		local s = scale
		while s > 10 do
			s = s / 10
			precision = precision + 1
		end
	end
	
	if precision > 0 and scale > 1 then
		local frac = ""
		local power = 1
		for i = 1, precision do
			power = power * 10
			frac = frac .. MulDivTrunc(fractional_part, power, scale) % 10
		end
		frac = frac:gsub("0*$", "") -- remove trailing zeroes
		if #frac > 0 then
			number_str = number_str .. "." .. frac
		end
	end
	return number_str .. suffix
end

function FormatColorProp(color, code)
	if code then
		local r, g, b, a = GetRGBA(color)
		if a == 255 then
			return code:append("<image CommonAssets/UI/frame-20.tga 1500 ", r, " ", g, " ", b, "> RGB(", r, ", ", g, ", ", b,")")
		else
			return code:append("<image_color_overlay CommonAssets/UI/checker-pattern-20.tga 1500 ", r, " ", g, " ", b, " ", a, "> RGBA(", r, ", ", g, ", ", b, ", ", a, ")")
		end
	else
		local r, g, b, a = GetRGBA(color)
		if a == 255 then
			return string.format("<image CommonAssets/UI/frame-20.tga 1500 %d %d %d> RGB(%d %d %d)", r, g, b, r, g, b)
		else
			return string.format("<image_color_overlay CommonAssets/UI/checker-pattern-20.tga 1500 %d %d %d %d> RGBA(%d %d %d %d)", r, g, b, a, r, g, b, a)
		end
	end
end

function FormatRangeProp(_range, scale, precision)
	return "range(" .. FormatNumberProp(_range.from, scale, precision) .. ", " .. FormatNumberProp(_range.to, scale, precision) .. ")"
end

function MatchThreeStateSet(set_to_match, set_any, set_all)
	local next, pairs = next, pairs
	if not next(set_to_match) then
		for _, is_set in pairs(set_any) do
			if is_set then
				return
			end
		end
		for _, is_set in pairs(set_all) do
			if is_set then
				return
			end
		end
		return true
	end
	if next(set_any) then
		local require_any, found_any
		for tag, is_set in pairs(set_any) do
			local found = set_to_match[tag]
			if found then
				if not is_set then
					return
				end
				found_any = true -- at least one of the required flags is present
			else
				if is_set then
					require_any = true -- there are required flags to match
				end
			end
		end
		if require_any and not found_any then
			return
		end
	end
	if next(set_all) then
		local has_disable, disable_missing
		for tag, is_set in pairs(set_all) do
			local found = set_to_match[tag]
			if is_set then
				if not found then
					return
				end
			else
				has_disable = true -- there are rejected flags to match
				if not found then
					disable_missing = true -- at least one of the rejected flags isn't present
				end
			end
		end
		if has_disable and not disable_missing then
			return
		end
	end
	return true
end

local function HasThreeStates(filter_tags)
	for key, value in pairs(filter_tags) do
		if not value then
			return true
		end
	end
end

-- faster match not supporting three state sets
function MatchTags(tags_to_check, filter_tags)
	assert(not HasThreeStates(filter_tags))
	if not tags_to_check or not next(tags_to_check) then
		return
	end
	for tag in pairs(filter_tags) do
		if tags_to_check[tag] then
			return true
		end
	end
end

function PropGetter(prop_name)
	return function(self)
		return self:GetProperty(prop_name)
	end
end

function PropChecker(prop_id, prop_value, neg)
	if prop_value == nil then
		prop_value = false
	end
	return function(self)
		if neg then
			return prop_value ~= self:GetProperty(prop_id)
		else
			return prop_value == self:GetProperty(prop_id)
		end
	end
end

function PropIsFalse(prop_name)
	return function(self)
		return not self:GetProperty(prop_name)
	end
end

function FuncResolver(name)
	return function(self)
		if type(self[name]) == "function" then
			return self[name]
		elseif type(rawget(_G, name)) == "function" then
			return _G[name]
		end
	end
end

function ExecuteWithStatusUI(status, fn, wait)
	CreateRealTimeThread(function()
		local ui = StdStatusDialog:new({}, terminal.desktop, { status = status })
		ui:Open()
		WaitNextFrame(3)
		fn(ui)
		ui:Close()
		if wait then Msg("ExecuteWithStatusUI") end
	end)
	if wait then WaitMsg("ExecuteWithStatusUI") end
end

--[[
	ic - fancy print-debugging loosely inspired by https://github.com/gruns/icecream
		ic()     -- prints the current file/line
		ic(a, b) -- prints a = <value of a>, b = <value of b>; not a real parser so don't get fancy
		ic "foo" -- prints foo
	each ic() also prints time elapsed since the previous ic() in the same function, if >= 2 ms 
]]

ic = {
	print_func = print,
	prefix = "[ic] ",
	file_cache = {}, -- clear on reload
	read_file = function(self, file)
		if not self.file_cache[file] then
			local err, lines = async.AsyncFileToString(nil, file, nil, nil, "lines")
			self.file_cache[file] = { err, lines }
		end
		return table.unpack(self.file_cache[file])
	end,
	file_line = function(self, file, line)
		local err, lines = self:read_file(file)
		if err then 
			return err 
		end
		return false, tostring(lines[line])
	end,
	file_line_parsed_cache = {}, -- clear on reload
	parse_file_line = function(self, call_line)
		local file, line = call_line:match("^(.-)%((%d+)%)$")
		line = tonumber(line)
		if not file and not line then
			return "can't parse file/line from " .. call_line
		end
		local err, source_line = self:file_line(file, line)
		if err then 
			return err 
		end
		local source_args = source_line:match("ic%s*(%b())") or source_line:match([[ic%s*(%b"")]])
		if not source_args then 
			return "can't parse arguments from " .. call_line
		end
		if source_args:starts_with("(") then
			source_args = source_args:sub(2, -2)
		end
		return false, source_args:split("%s*,%s*")
	end,
	file_line_args = function(self, call_line)
		if not self.file_line_parsed_cache[call_line] then
			self.file_line_parsed_cache[call_line] = { self:parse_file_line(call_line) }
		end
		return table.unpack(self.file_line_parsed_cache[call_line])
	end,
	__call = function(self, ...)
		local args = {...}
		local call_line = GetCallLine(2)
		local ret
		if not next(args) then
			ret = call_line
		else
			local err, source_args = self:file_line_args(call_line)
			if err then 
				ret = err
			else
				local rets = {}
				for i, source_arg in ipairs(source_args) do
					if source_arg:starts_with([["]]) and source_arg:ends_with([["]]) then
						rets[i] = source_arg:match([["(.-)"]])
					elseif source_arg:match("^%d+$") then
						rets[i] = source_arg
					else
						rets[i] = source_arg .. " = " .. ValueToLuaCode(args[i], ' ')
					end
				end
				ret = table.concat(rets, ", ")
			end
		end

		local func = debug.getinfo(2).func
		if self.profile_func ~= func then
			self.profile_time = GetPreciseTicks()
			self.profile_func = func
		else
			local t = GetPreciseTicks()
			local elapsed = t - self.profile_time
			if elapsed > 1 then
				ret = ret .. " (+" .. tostring(elapsed) .. " ms)"
				self.print_func(self.prefix .. ret)
			end
			self.profile_time = t
		end

	end,
}

setmetatable(ic, ic)


----- Pausing threads (used by XWindowInspector)

if FirstLoad then
	PauseLuaThreadsOldGT = false
	PauseLuaThreadsOldRT = false
	PauseLuaThreadsReasons = {}
end

function PauseLuaThreads(reason)
	if next(PauseLuaThreadsReasons) then return end
	PauseLuaThreadsReasons[reason or ""] = true
	
	PauseLuaThreadsOldGT = AdvanceGameTime
	PauseLuaThreadsOldRT = AdvanceRealTime
	AdvanceGameTime = function(time) -- time is ignored
		PauseLuaThreadsOldGT(GameTime())
	end
	AdvanceRealTime = function(time) -- time is ignored
		PauseLuaThreadsOldRT(now())
		local desktop = terminal.desktop
		if desktop.measure_update or desktop.layout_update then
			desktop:MeasureAndLayout()
		end
		if rawget(_G, "g_LuaDebugger") and g_LuaDebugger.update_thread then
			g_LuaDebugger:DebuggerTick()
		end
		if rawget(_G, "LuaReloadRequest") then
			LuaReloadRequest = false
			ReloadLua()
		end
	end
	Msg("LuaThreadsPaused", true)
end

function ResumeLuaThreads(reason)
	if not next(PauseLuaThreadsReasons) then return end
	
	PauseLuaThreadsReasons[reason or ""] = nil
	if next(PauseLuaThreadsReasons) then return end
	
	AdvanceGameTime = PauseLuaThreadsOldGT
	AdvanceRealTime = PauseLuaThreadsOldRT
	Msg("LuaThreadsPaused", false)
end

function AreLuaThreadsPaused()
	return not not next(PauseLuaThreadsReasons)
end

function RoundUp(x, period)
	if x % period == 0 then
		return x
	end
	return ((x / period) + 1) * period
end

function ConvertToFileServerProjectPath(path)
	path = string.gsub(path or "", "/", "\\")
	if string.starts_with(path, "\\") then
		path = string.sub(path, 2)
	end
	local fspp = config.FileServerProjectPath or ("\\\\bender.haemimontgames.com\\" .. (const.project or ProjectEnv.project))
	return fspp .. "\\" .. path
end

ConvertToBenderProjectPath = ConvertToFileServerProjectPath -- deprecated, please don't use

if FirstLoad then
	SearchStringsInFilesCache = false
end

function SearchStringsInFiles(strings, files, string_to_files, threads, silent)
	threads = Max(1, threads or tonumber(os.getenv("NUMBER_OF_PROCESSORS")))
	
	local st = GetPreciseTicks()
	local count = 0
	string_to_files = string_to_files or {}
	local function SearchForStringsInFile(file)
		local data
		local err, src_modified, src_size = AsyncGetFileAttribute(file)
		SearchStringsInFilesCache = SearchStringsInFilesCache or {}
		local cache = SearchStringsInFilesCache[file]
		if not err and cache and cache.src_modified == src_modified and cache.src_size == src_size then
			data = cache.data
		end
		if not data then
			local err
			err, data = AsyncFileToString(file, nil, nil, "pstr")
			if err then
				return
			end
			cache = {
				data = data,
				src_modified = src_modified,
				src_size = src_size,
			}
			SearchStringsInFilesCache[file] = cache
		end
		if #data == 0 then
			return
		end
		for _, str in ipairs(strings) do
			local files = string_to_files[str] or {}
			if not files[file] then
				local searches = cache.searches or {}
				local search = searches[str]
				if not search then
					search = ""
					local err, idx = AsyncStringSearch(data, str, false, true)
					if idx then
						local code = string.byte('\n')
						local len = #data
						local from = idx - 1
						while from > 0 and data:byte(from) ~= code do
							from = from - 1
						end
						from = from + 1
						local to = idx + #str
						while to <= len and data:byte(to) ~= code do
							to = to + 1
						end
						to = to - 1
						search = data:sub(from, to)
					end
					searches[str] = search
					cache.searches = searches
				end
				if search ~= "" then
					files[file] = search
					string_to_files[str] = files
				end
			end
		end
		count = count + 1
		if not silent then
			print("Files processed:", count, "/", #files)
		end
	end
	parallel_foreach(files, SearchForStringsInFile, nil, threads)
	if not silent then
		printf("All files processed in %.1f s", (GetPreciseTicks() - st) / 1000.0)
	end
	return string_to_files
end

function WaitCopyDir(src, dest)
	src = ConvertToOSPath(SlashTerminate(src))
	dest = ConvertToOSPath(SlashTerminate(dest))
	local err, files = AsyncListFiles(src, nil, "recursive,relative")
	for _, file in ipairs(files) do
		local path, filename, ext = SplitPath(file)
		err = err or AsyncCreatePath(dest .. path)
		err = err or AsyncCopyFile(src .. file, dest .. file, "raw")
	end
	return err
end

function MakeLine(start_y, end_y, max_x)
	start_y = start_y or 1000
	end_y = end_y or 1000
	max_x = max_x or 1000

	local points = {}
	local slope = end_y - start_y
	for i = 0, 3 do
		local y = start_y + MulDivRound(i, slope, 3)
		table.insert(points, point(MulDivRound(i, max_x, 3), y, y))
	end
	return points
end

----

function GetPlatformName()
	if Platform.pc then
		return "win32"
	elseif Platform.osx then
		return "osx"
	elseif Platform.linux then
		return "linux"
	elseif Platform.ios then
		return "ios"
	elseif Platform.ps4 then
		return "ps4"
	elseif Platform.ps5 then
		return "ps5"
	elseif Platform.xbox_one then
		return "xbox_one"
	elseif Platform.xbox_series then
		return "xbox_series"
	elseif Platform.switch then
		return "switch"
	else
		return "unknown"
	end
end

----

SuspendErrorOnMultiCall = empty_func
ResumeErrorOnMultiCall = empty_func
ErrorOnMultiCall = empty_func

if Platform.developer then
	MultiCallRegistered = {}
	ErrorOnMultiCall = function(func_name, count, class_name)
		local idx = table.find(MultiCallRegistered, 1, func_name) or (#MultiCallRegistered + 1)
		MultiCallRegistered[idx] = {func_name, count, class_name}
	end
end

function GetSVNConflictFiles(folders, gather_conflicts)
	local conflicts
	for _, folder in ipairs(folders) do
		local err, status_map = GetStatusMap(folder, SourceControl.DepthInfinity)
		if err then
			return "SVN query error"
		end
		for filepath, info in pairs(status_map) do
			if info.Status == SourceControl.StatusInvalid then
				if gather_conflicts then
					conflicts = conflicts or {}
					table.insert(conflicts, filepath)
				else
					conflicts = true
					break
				end
			end
		end
		if conflicts then
			break
		end
	end

	return nil, conflicts
end

---- Shared debugger tools:

Debugger_UpdateWindowTitle = empty_func

if Platform.debug then

local function Debugger_UpdateWindowTitleInstant()
	local getter = rawget(_G, "terminal") and terminal.GetOSWindowTitle
	local title = getter and getter()
	if not title then return end
	local orig_title = title
	local tag = " - Debuggers"
	local dbg_idx = string.find_lower(title, tag)
	if dbg_idx then
		title = string.sub(title, 1, dbg_idx - 1)
	end
	local debugging = DebuggerIsHookEnabled() and ResolveThreadDebugHook() == DebuggerSetHook
	if debugging then
		local dbgCount = 0
		local DAServer = rawget(_G, "DAServer")
		if DAServer then
			for i, dbg in ipairs(DAServer.debuggers) do
				if dbg.initialized then
					dbgCount = dbgCount + 1
				end
			end
		end
		if rawget(_G, "g_LuaDebugger") then
			dbgCount = dbgCount + 1
		end
		title = string.format("%s%s(%d)", title, tag, dbgCount)
	end
	if orig_title ~= title then
		AsyncSetOSWindowTitle(title)
	end
end

function Debugger_UpdateWindowTitle(delay)
	return DelayedCall(nil, delay or 50, Debugger_UpdateWindowTitleInstant)
end

end -- Platform.debug

if FirstLoad then
	__tuple_meta = { __name = "tuple" }
end

function Debug_ResolveMeta(value)
	local meta = getmetatable(value)
	if meta and LightUserDataValue(value) and not IsT(value) then
		return -- because LightUserDataSetMetatable(TMeta)
	end
	return meta
end

function Debug_ResolveObjId(obj)
	local id = rawget(obj, "id") or rawget(obj, "Id") or PropObjHasMember(obj, "GetId") and obj:GetId() or ""
	if id ~= "" and type(id) == "string" then
		return id
	end
end

function Debugger_ToString(value, max_len)
	local vtype = type(value)
	local meta = Debug_ResolveMeta(value)
	local str
	if vtype == "string" then
		str = value
	elseif vtype == "thread" then
		local str_value = tostring(value)
		if IsRealTimeThread(value) then
			str_value = "real " .. str_value
		elseif IsGameTimeThread(value) then
			str_value = "game " .. str_value
		end
		if not IsValidThread(value) then
			str_value = "dead " .. str_value
		elseif CurrentThread() == value then
			str_value = "current " .. str_value
		end
		return str_value
	elseif vtype == "function" then
		if IsCFunction(value) then
			return "C " .. tostring(value)
		end
		local name = PredefinedFuncs[value]
		if name then
			return name
		end
		return "Lua " .. tostring(value)
	elseif IsT(value) then
		str = TDevModeGetEnglishText(value, "deep", "no_assert")
		if str == "Missing text" then
			str = TTranslate(value, nil, false)
		end
	elseif vtype == "table" then
		if rawequal(value, _G) then
			return "_G"
		end
		local class = meta and value.class or ""
		str = tostring(value)
		if class ~= "" and type(class) == "string" then
			if g_Classes[class] == value then
				return "class " .. class
			end
			local id = Debug_ResolveObjId(value) or ""
			if id ~= "" then
				id = ' "' .. id .. '"'
			end
			local suffix, num = string.gsub(str, "^table", "")
			if num == 0 then
				suffix = ""
			end
			str = class .. id .. suffix
			if g_Classes.CObject and IsKindOf(value, "CObject") then
				if not IsValid(value) then
					return "invalid object " .. str
				else
					return "object " .. str
				end
			end
		else
			local name = rawget(value, "__name")
			if type(name) == "string" then
				return name
			end
			local id = rawget(value, "id")
			local editor = rawget(value, "editor")
			if type(id) == "string" and type(editor) == "string" then
				return editor .. " property '" .. id .. "'"
			end
			local count = table.count(value)
			if count > 0 then
				local len = #value
				if len > 0 then
					str = str .. " #" .. len
				end
				if len ~= count then
					str = str .. " [" .. count .. "]"
				end
			end
		end
	elseif vtype == "userdata" then
		if __cobjectToCObject and __cobjectToCObject[value] then
			return "GameObject " .. tostring(value)
		elseif IsGrid(value) then
			local pid = GridGetPID(value)
			local w, h = value:size()
			local gtype, gbits = IsComputeGrid(value)
			if gtype and gbits then
				return string.format("grid %s %dx%d (%s: %d bits)", pid, w, h, gtype, gbits)
			else
				local patch
				gbits, patch = value:bits()
				gtype = patch > 1 and (patch .. ": ") or ""
				return string.format("grid %s %dx%d (%s%d bits)", pid, w, h, gtype, gbits)
			end
		end
	end
	if meta then
		if rawget(meta, "__tostring") ~= nil then
			local ok, result = pcall(meta.__tostring, value)
			if ok then
				str = result
			end
		elseif meta == __tuple_meta then
			return "tuple #" .. table.count(value) .. ""
		end
	end
	str = str or tostring(value)
	max_len = max_len or config.MaxWatchLenValue or 512
	if #str > max_len then
		str = string.sub(str, 1, max_len) .. "..."
	end
	return str
end

function OnMsg.ModBlacklistGather(blacklist)
	blacklist.Debug_ResolveMeta = true
	blacklist.Debugger_UpdateWindowTitle = true
end

function ResolveParentParams(default)
	return function(obj)
		local child
		while obj do
			local params = obj.GetParams and obj:GetParams()
			if params then
				return params
			end
			if child and obj.GetProperties then
				for _, prop in ipairs(obj:GetProperties()) do
					if prop.params and child == obj:GetProperty(prop.id) then
						params = prop_eval(prop.params, obj, prop)
						if params then
							return params
						end
					end
				end
			end
			child = obj
			obj = ParentTableCache[obj]
		end
		return default
	end
end
