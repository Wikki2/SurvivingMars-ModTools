
function OnMsg.PersistGatherPermanents(permanents, op)
	GatherPermanents(permanents, op)
	permanents["point.meta"] = getmetatable(point20)
	permanents["box.meta"] = getmetatable(box(0, 0, 0, 0))
	permanents["quaternion.meta"] = getmetatable(quaternion())
	permanents["range.meta"] = getmetatable(range(0, 0))
	permanents["set.meta"] = getmetatable(set())
	permanents["pstr.meta"] = getmetatable(pstr())
	permanents["grid.meta"] = getmetatable(NewGrid(1, 1, 1))
	if rawget(_G, "PolygonMesh") then
		permanents["mesh.meta"] = getmetatable(PolygonMesh())
	end
	if rawget(_G, "grid") then
		permanents["XMgrid.meta"] = getmetatable(grid(1))
	end
	-- add some functions as permanents so they can be safely stored in upvalues
	permanents["table.find"] = table.find
	permanents["table.ifind"] = table.ifind
	permanents["table.find_value"] = table.find_value
	permanents["table.findfirst"] = table.findfirst
	permanents["table.insert"] = table.insert
	permanents["table.remove"] = table.remove
	permanents["table.remove_value"] = table.remove_value
	permanents["table.equal_values"] = table.equal_values
	permanents["table.clear"] = table.clear
	permanents["table.sort"] = table.sort
	permanents["table.move"] = table.move
	permanents["table.icopy"] = table.icopy
	permanents["table.validate"] = table.validate
	permanents["table.get"] = table.get
	permanents["Min"] = Min
	permanents["Max"] = Max
	permanents["Clamp"] = Clamp
	permanents["MulDivRound"] = MulDivRound
	permanents["AngleDiff"] = AngleDiff
	permanents["IsValid"] = IsValid
	permanents["IsValidPos"] = IsValidPos
	permanents["IsKindOf"] = IsKindOf
	permanents["IsKindOfClasses"] = IsKindOfClasses
	permanents["pack_params"] = pack_params
	permanents["unpack_params"] = unpack_params
	permanents["IsPoint"] = IsPoint
	permanents["IsBox"] = IsBox
	permanents["ResolveMap"] = ResolveMap
end

function __unpersisted_function__() -- persisted instead of unpersistable functions
	assert(false, "Unpersisted function!") -- assert added to track where is the problem
end

function GetLuaSaveGameData()
	local inv_permanents = createtable(0, 32768)
	local t = {}
	setmetatable(t, {
		__newindex = function (t, key, value)
			assert(not inv_permanents[value] or inv_permanents[value] == key, "A value is stored under two different labels")
			inv_permanents[value] = key
		end
	})
	t["_G"] = _G
	Msg("PersistGatherPermanents", t, "save")
	local data = createtable(0, 2048)
	Msg("PersistSave", data)
	setmetatable(inv_permanents, { __index = __indexSavePermanents })
	return inv_permanents, data
end

PersistResolvePermanent = {
	function(id, permanents)
		if type(id) == "string" then
			local colon = id:find(":", 2, true)
			if colon then
				local baseclass = g_Classes[id:sub(1, colon - 1)] or UnpersistedMissingClass
				local func = baseclass.UnpersistMissingClass
				return func and func(baseclass, id, permanents) or UnpersistedMissingClass
			end
		end
	end
}

function LoadMissingPermanent(permanents, id) -- called by __indexLoadPermanents for better performance instead of replacing __indexLoadPermanents
	local permanent
	for _, resolve in ipairs(PersistResolvePermanent) do
		permanent = resolve(id, permanents)
		if permanent ~= nil then
			break
		end
	end
	permanents[id] = permanent or false
	GameTestsPrint("Unpersist missing permanent:", id, "| Fallback permanent:", Debugger_ToString(permanent))
	return permanent
end

function GetLuaLoadGamePermanents()
	local permanents = createtable(0, 32768)
	local t = {}
	setmetatable(t, {
		__newindex = function (t, key, value)
			assert(not permanents[key] or permanents[key] == value, "A label references two different values")
			permanents[key] = value
		end
	})
	t["_G"] = _G
	Msg("PersistGatherPermanents", t, "load")
	Msg("PersistPreLoad")
	setmetatable(permanents, { __index = __indexLoadPermanents })
	return permanents
end

function LuaLoadGameData(data)
	Msg("PersistLoad", data)
	Msg("PersistPostLoad", data)
end

-- easy syntax for persist (save/load) of global variables
-- PersistableGlobals.<var_name> = true

function OnMsg.PersistSave(data)
	local threadFlagPersist = 2 ^ 20
	local IsValidThread = IsValidThread
	local ThreadHasFlags = ThreadHasFlags
	local _G = _G
	for k, v in pairs(PersistableGlobals) do
		if v then
			local value = rawget(_G, k)
			data[k] = value
			-- only certain realtime threads can be persisted
			if IsValidThread(value) and not ThreadHasFlags(value, threadFlagPersist) then
				assert(false, "Persistable global var '" .. k .. "' has value a non-persistable realtime thread")
			end
		end
	end
end

function OnMsg.PersistLoad(data)
	local _G = _G
	for k, v in pairs(PersistableGlobals) do
		if v and data[k] ~= nil then
			_G[k] = data[k]
		end
	end
end

function OnMsg.PersistGatherPermanents(permanents, direction)
	permanents["__pairs_aux__"] = pairs{}
	permanents["__ipairs_aux__"] = ipairs{}
	permanents["__ripairs_aux__"] = ripairs{}
	permanents["__pairs"] = pairs
	permanents["__ipairs"] = ipairs
	permanents["__ripairs"] = ripairs
	permanents["__procall"] = procall
	permanents["__sprocall"] = sprocall
	permanents["__finish_sprocall"] = __finish_sprocall
	permanents["__procall_errorhandler"] = __procall_errorhandler
	permanents["__select"] = select
	permanents["g_Classes"] = g_Classes
	local concat = string.concat
	for name, class in pairs(g_Classes) do
		local baseclass = class.persist_baseclass or "class"
		permanents[concat(":", baseclass, name)] = class
		if direction == "load" and baseclass ~= "class" then -- !!! backwards compatibility
			permanents["class:" .. name] = class
		end
	end
end

DefineClass.UnpersistedMissingClass = {
	__parents = { "ComponentAttach" },
}

function OnMsg.ClassesPreprocess()
	-- register known methods in UnpersistedMissingClass
	local blacklist = { GameInit = true, Init = true, Done = true }
	for _, methods in ipairs{RecursiveCallMethods, AutoResolveMethods} do
		for method_name, resolve_type in pairs(methods) do
			if not blacklist[method_name] then
				UnpersistedMissingClass[method_name] = CombinedMethodDefault[resolve_type] or empty_func
			end
		end
	end
end

GameVar("ObjsToDeleteOnLoadGame", {}, weak_keys_meta)

function OnMsg.PersistPostLoad()
	for obj in pairs(ObjsToDeleteOnLoadGame) do
		DoneObject(obj)
	end
	table.clear(ObjsToDeleteOnLoadGame)
end

function DeleteOnLoadGame(obj)
	if not IsValid(obj) then return end
	ObjsToDeleteOnLoadGame[obj] = true
end

function CancelDeleteOnLoadGame(obj)
	if not obj then return end
	ObjsToDeleteOnLoadGame[obj] = nil
end

function ValidateDeleteOnLoadGame()
	table.validate_map(ObjsToDeleteOnLoadGame)
end

OnMsg.SaveGameStart = ValidateDeleteOnLoadGame

DefineClass.DeleteOnLoadGameObj = {
	__parents = { "InitDone" },
	Init = DeleteOnLoadGame,
	Done = CancelDeleteOnLoadGame,
}
