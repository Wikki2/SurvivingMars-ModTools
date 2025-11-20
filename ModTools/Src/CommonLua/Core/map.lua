if FirstLoad then
	Maps = setmetatable({}, { __index = MapsMetaIndex }) -- mapping of map_slot to Map object
	LoadedMaps = {}
	mapdata = false -- MapData[map_name] for CurrentMap
	ChangingMap = false
	CurrentMap = false
	CurrentMapName = ""
	CurrentMapVariation = false -- if a map variation is loaded, its MapVariationPreset (see MapData.lua)
	MapPatchesApplied = false -- if true, map patch(es) have been applied (map variation or ModItemMapPatch)
	MapPackfile = {}
end
PersistableGlobals.Maps = true
PersistableGlobals.LoadedMaps = true

DefineClass.Map = {
	__parents = { "CooldownObj" },
	properties = {
		{ id = "slot", editor = "number", default = false, },
		{ id = "name", editor = "text", default = false, },
		{ id = "folder", editor = "text", default = false, },
		{ id = "changing", editor = "choice", default = false, items = { false, "loading", "destroying" }, read_only = true },
		{ id = "mapdata", editor = "table", default = false, read_only = true },
	},
	
	MapGet = _MapGet,
	MapGetFirst = _MapGetFirst,
	MapCount = _MapCount,
	MapForEach = _MapForEach,
	MapFindNearest = _MapFindNearest,
	MapFindMin = _MapFindMin,
	MapFilter = _MapFilter,
	MapFindShortestPath = _MapFindShortestPath,
	MapDelete = _MapDelete,
	MapSetEnumFlags = _MapSetEnumFlags,
	MapClearEnumFlags = _MapClearEnumFlags,
	MapClearGameFlags = _MapClearGameFlags,
	MapSetGameFlags = _MapSetGameFlags,
	MapSetHierarchyEnumFlags = _MapSetHierarchyEnumFlags,
	MapClearHierarchyEnumFlags = _MapClearHierarchyEnumFlags,
	MapSetCollectionIndex = _MapSetCollectionIndex,
	
	IsRoad = terrain.IsRoad,
	IsPassable = terrain.IsPassable,
	FindPassable = terrain.FindPassable,
	FindPassableZ = terrain.FindPassableZ,
	FindReachable = terrain.FindReachable,
	FindAreaPassable = terrain.FindAreaPassable,
	GetMapSize = terrain.GetMapSize,
	GetHeight = terrain.GetHeight,
	IsPointInBounds = terrain.IsPointInBounds,
	GetMapBox = GetMapBox,
	IsPassEditSuspended = IsPassEditSuspended,
	SetPartialPassEdits = SetPartialPassEdits,
	RebuildGrids = RebuildGrids,
	RebuildPassability = terrain.RebuildPassability,
	InvalidateHeight = terrain.InvalidateHeight,
	InvalidateType = terrain.InvalidateType,
	SuspendPassEdits = terrain.SuspendPassEdits,
	ResumePassEdits = terrain.ResumePassEdits,

	RestartRepeat = ObjRepeatRestart,
	WakeupRepeat = ObjRepeatWakeup,
	
	TileToWorld = TileToWorld,
	WorldToTile = WorldToTile,
	
	SnapToPath = terrain.SnapToPath,
	
	partial_edit_stop_reasons = false,
}

function Map:Init()
	assert(self.slot)
	self[true] = self.slot
	Maps[self] = self
end

function Map:Done(isCurrentMap)
	Msg("DoneMap", self, isCurrentMap)
	Msg("DoneMapObjects", self, isCurrentMap) -- objects are valid during DoneMap and not valid during PostDoneMap
	Msg("PostDoneMap", self, isCurrentMap)
	self:Unmount()
	Maps[self.slot] = nil
	Maps[self] = nil
	table.remove_value(LoadedMaps, self)
	self[true] = nil
end

function Map:GetMap()
	return self
end

function Map:IsValid()
	return self[true]
end

function Map.__serialize(map)
	return "Map", map[true]
end

function Map.__unserialize(index)
	return Maps[index]
end

--[[function OnMsg.Autorun()
	for _, name in ipairs(MapVars) do
		if PersistableGlobals[name] ~= nil and not OldMapVar[name] then
			print("PersistableGlobals.%s = false should be PersistableMapVars.%s = false", name, name)
		end
	end
end]]

function Map:__persist()
	local map = {
		[true] = self[true],
		name = self.name,
		mapdata = self.mapdata,
		slot = self.slot,
		folder = self.folder,
	}
	local PersistableMapVars = PersistableMapVars
	for _, var_name in ipairs(MapVars) do
		if PersistableMapVars[var_name] then
			map[var_name] = self[var_name]
		end
	end
	for name, def in sorted_pairs(MapGridDefs) do
		if PersistableMapVars[name] then
			map[name] = self[name]
		end
	end
	return setmetatable(map, Map)
end

function OnMsg.PersistLoad(data)
	-- backwards compatibility
	LoadedMaps = data.LoadedMaps or data.Maps
	Maps = data.Maps or data.LoadedMaps
	for i, map in ipairs(LoadedMaps) do
		if getmetatable(map) ~= Map then
			Map:new(map)
		end
	end
	setmetatable(Maps, { __index = MapsMetaIndex })
	--
	CurrentMap = Maps[GetCurrentMapSlot()] or false
	CurrentMapName = CurrentMap and CurrentMap.name or false
	mapdata = CurrentMap and CurrentMap.mapdata or false
end

function OnMsg.PersistGatherPermanents(permanents, op)
	permanents["Maps.meta"] = getmetatable(Maps)
	permanents["Unpersisted MapObject"] = LightUserData(0)
end

function Map:CreateRealTimeThread(...)
	local thread = CreateRealTimeThread(...)
	ThreadSetMapSlot(thread, self.slot)
	return thread
end

function Map:CreateGameTimeThread(...)
	local thread = CreateGameTimeThread(...)
	ThreadSetMapSlot(thread, self.slot)
	return thread
end

function Map:AssociateThread(thread, name)
	ThreadSetMapSlot(thread, self.slot)
end

local PlaceObject = PlaceObject
function Map:PlaceObject(class, luaobj, components, pos)
	return PlaceObject(class, luaobj, self, components, pos)
end

function OnMsg.LoadConsts()
	local published_revisions = const.PublishedAssetsRevisions or {} const.PublishedAssetsRevisions = published_revisions -- written like this to suppress the const modification code
	table.sort(published_revisions)
	const.LastPublishedAssetsRevision = published_revisions[#published_revisions] or 0
end

local ResolveMap = ResolveMap
function IsChangingMap(map)
	if not map then return ChangingMap end
	map = ResolveMap(map)
	return map and map.changing
end

function OnMsg.ApplicationQuit()
	ChangingMap = true
	for _, map in pairs(Maps) do
		map.changing = "destroying"
	end
end

function ListMaps()
	return table.keys2(MapData, true)
end

function GetMapName(map_slot)
	local map = map_slot and Maps[map_slot] or CurrentMap
	return map and map.name or ""
end

function GetMapFolder(map_name)
	if (map_name or "") == "" then return "" end
	local mapDataPreset = MapData[map_name]
	return mapDataPreset and mapDataPreset:GetSaveFolder() or string.format("Maps/%s/", map_name)
end

function WaitLoadBinAssets(map_folder)
	if config.Mods then
		RegisterModDelayedLoadEntities(ModsLoaded)
	end
	LoadBinAssets(map_folder)
	while AreBinAssetsLoading() do
		Sleep(1)
	end
	if config.Mods then
		WaitDelayedLoadEntities()
	end
	Msg("BinAssetsLoaded", map_folder)
end

function OnMsg.BinAssetsLoaded(map_folder)
	Msg("EntitiesLoaded")
end

-- Note that the timeout will not be followed exactly, as we're waiting for frames
function WaitResourceManagerRequests(timeout, frames)
	timeout = timeout or 3000
	frames = frames or 3
	local start = RealTime()
	WaitNextFrame(frames)
	local last_time_with_reads = start
	while RealTime() - start < timeout do
		WaitNextFrame()
		if not ResourceManager.HasRunningRequests() then
			if RealTime() - last_time_with_reads > 300 then
				break
			end
		else
			last_time_with_reads = RealTime()
		end
	end
	return RealTime() - start
end

function Map:Unmount()
	for _, map in pairs(Maps) do
		if map ~= self and map.folder == self.folder then
			return
		end
	end
	UnmountByPath(self.folder)
end

function PreloadMap(map_name, map_folder)
	if (map_name or "") == "" then return end
	map_folder = map_folder ~= "" and map_folder or GetMapFolder(map_name)
	local err = MountMap(map_name, map_folder)
	if #LoadedMaps > 1 then
		local bin_assets = GetMapBinAssetsLocation(map_folder)
		for _, map in ipairs(LoadedMaps) do
			if map.name ~= map_name then
				assert(GetMapBinAssetsLocation(map.folder) == bin_assets, "LoadedMaps require different bin assets")
			end
		end
	end
	return err or WaitLoadBinAssets(map_folder)
end

function MountMap(map_name, folder)
	folder = folder or GetMapFolder(map_name)
	local is_mod_item = IsKindOf(MapData[map_name], "ModItem")
	if not IsFSUnpacked() and not is_mod_item then
		local map_pack = MapPackfile[map_name] or string.format("Packs/Maps/%s.fpk", map_name)
		local err = AsyncMountPack(folder, map_pack)
		assert(not err, "Map data is missing!")
		return err
	elseif not io.exists(folder) then
		assert(false, "Map folder is missing!")
		return "Path Not Found"
	end
end

function OpenMapLoadingScreen(map_name)
	LoadingScreenOpen("idLoadingScreen", map_name)
end

function CloseMapLoadingScreen(map_name)
	if map_name ~= "" and map_name ~= ":UnloadMaps:" and map_name ~= ":DoneGame:" then
		WaitResourceManagerRequests(2000)
	end
	LoadingScreenClose("idLoadingScreen", map_name)
end

local function ChangeMapInternal(map_slot, map_name, map_instance, done_game)
	local map = Maps[map_slot] or false
	if not map and map_name == "" then return end
	local isCurrentMap = GetCurrentMapSlot() == map_slot
	if map then
		map.changing = "destroying"
	end
	if isCurrentMap then
		PauseGame(4)
		OpenMapLoadingScreen(map_name)
		WaitRenderMode("ui")
		SetAllVolumesReason("ChangeMap", 0, 300)
		Msg("CurrentMapChange", map_slot, map)
	end

	assert(DlcFolders) -- instead of WaitInitialDlcLoad(), make sure this is waited for earlier

	if map then -- DoneMap() of previous map
		map:delete(isCurrentMap)
		map = nil
		if not done_game then
			collectgarbage("collect")
		end
	end
	
	if map_name ~= "" then
		assert(map_instance.mapdata)
		local folder = GetMapFolder(map_name)
		map_instance.name = map_instance.name or map_name
		map_instance.folder = map_instance.folder or folder
		map_instance.slot = map_slot
		map_instance.changing = "loading"
		map = Map:new(map_instance)
		Msg("NewMapObject", map)
	end
	Maps[map_slot] = map
	LoadedMaps[#LoadedMaps + 1] = map
	local err
	if map then
		err = PreloadMap(map_name, map.folder)
		if not err then
			if isCurrentMap then
				CurrentMap = map
				CurrentMapName = map_name
				mapdata = map.mapdata
			end

			EngineChangeMap(map_slot, map.folder, map.mapdata)

			if map_name ~= "" then
				map:Load()
				WaitRenderMode("scene")
				PrepareMinimap()
			end
		end
	end
	if not map or err then
		Maps[map_slot] = nil
		EngineChangeMap(map_slot, "", map_name ~= "" and map.mapdata or nil)
		map = nil
		if isCurrentMap then
			CurrentMap = false
			CurrentMapName = ""
			mapdata = false
		end
	end
	if isCurrentMap then
		hr.RenderTerrain = map and map.mapdata.NoTerrain and 0 or 1
		Msg("CurrentMapChangeDone", map_slot, map)
	end

	if map then
		map.changing = nil
	end
	if isCurrentMap then
		if map then
			WaitRenderMode("scene")
		end
		CloseMapLoadingScreen(map_name)
		ResumeGame(4)
		SetAllVolumesReason("ChangeMap", nil, 300)
	end
	return err
end

function ChangeCurrentMapSlot(map_slot, loading_screen)
	assert(ChangingMap == false)
	if not map_slot or map_slot == GetCurrentMapSlot() then return end
	local map = Maps[map_slot]
	if loading_screen ~= false then
		LoadingScreenOpen("idChangeCurrentMapSlot", map_slot)
	end
	WaitRenderMode("ui")
	SetAllVolumesReason("ChangeCurrentMapSlot", 0, 300)

	Msg("CurrentMapChange", GetCurrentMapSlot(), CurrentMap)
	CurrentMap = map or false
	CurrentMapName = map and map.name or ""
	mapdata = map and map.mapdata or false
	EngineSetCurrentMapSlot(map_slot)
	hr.RenderTerrain = mapdata and mapdata.NoTerrain and 0 or 1
	Msg("CurrentMapChangeDone", map_slot, map)

	if map then
		WaitRenderMode("scene")
	end
	if loading_screen ~= false then
		LoadingScreenClose("idChangeCurrentMapSlot", map_slot)
	end
	SetAllVolumesReason("ChangeCurrentMapSlot", nil, 300)
end

function ChangeMap(map_name, map_instance)
	return ChangeMapInSlot(GetCurrentMapSlot(), map_name, map_instance)
end

function StoreLastLoadedMap()
	--do not store mod map as last
	local mapPreset = CurrentMap and CurrentMap.mapdata or nil
	if IsKindOf(mapPreset, "ModItem") then
		return
	end
	LocalStorage.last_map = CurrentMapName
	LocalStorage.last_map_variation = CurrentMapVariation and CurrentMapVariation.id or nil
	SaveLocalStorageDelayed()
end

function RemapMapName(map)
	local remapping = const.MapNameRemapping or empty_table
	while remapping[map or false] do
		map = remapping[map or false]
	end
	return map
end

function ChangeMapInSlot(map_slot, map_name, map_instance, done_game)
	assert(map_slot)
	assert(CanYield())
	if not CanYield() then return end
	assert(map_slot >= 1 and map_slot <= config.MapSlots)
	if map_slot < 1 or map_slot > config.MapSlots then return "Invalid map_slot" end

	local start_time = GetPreciseTicks()
	
	WaitChangeMapDone()
	WaitSaveGameDone()
	
	map_name = RemapMapName(map_name)
	
	map_name = map_name or ""
	if map_name == "" and not Maps[map_slot] then return end
	assert(not string.match(map_name, "aps/"))

	--printf("Changing map to \"%s\"", tostring(map))
	if map_name ~= "" then
		map_instance = map_instance or {}
		local mapdata = map_instance.mapdata or MapData[map_name] or MapDataPreset:new{}
		if mapdata.MapType == "system" then mapdata.GameLogic = false end
		map_instance.mapdata = mapdata
	end

	-- ChangingMap - used from mod tools for a message that asks the user to save the edited map
	local changing_map_handlers = {}
	Msg("ChangingMap", map_slot, map_name, map_instance, changing_map_handlers)
	for _, handler in ipairs(changing_map_handlers) do
		sprocall(handler, map_slot, map_name, map_instance)
	end

	--@@@msg ChangeMap - message fired when a new map loading begins
	Msg("ChangeMap", map_slot, map_name, map_instance)		
	ChangingMap = map_slot

	local ok, err = sprocall(ChangeMapInternal, map_slot, map_name, map_instance, done_game)

	ChangingMap = false
	Msg("ChangeMapDone", map_slot, Maps[map_slot], err)
	
	if map_name ~= "" then
		if err then
			DebugPrint(string.format("Map (slot %d) \"%s\" failed to load: %s\n", map_slot, tostring(map_name), tostring(err)))
		else
			DebugPrint(string.format("Map (slot %d) changed to \"%s\" in %d ms.\n", map_slot, tostring(map_name), GetPreciseTicks() - start_time))
		end
	end

	return err
end

function UnloadMaps(done_game)
	if #LoadedMaps == 0 then return end
	assert(not IsChangingMap())
	OpenMapLoadingScreen(":UnloadMaps:")
	WaitChangeMapDone()
	WaitRenderMode("ui")
	SelectionSet()
	for _, map in ripairs(LoadedMaps) do
		ChangeMapInSlot(map.slot, "", nil, done_game)
	end
	ChangeCurrentMapSlot(1, false)
	CloseMapLoadingScreen(":UnloadMaps:")
end

function UnloadMap(map)
	if not LoadedMaps[map] then 
		return 
	end
	local map = Maps[map]
	if map~=CurrentMap then
		WaitChangeMapDone()
		_ChangeMap(map.slot, "")
	end
end

function WaitChangeMapDone()
	while ChangingMap do
		WaitMsg("ChangeMapDone")
	end
end

MapVar("GameTimeStarted", false)

function Map:GameTime()
	local GameTimeStarted = self.GameTimeStarted
	if GameTimeStarted == true then GameTimeStarted = 0 end -- !!! savegame compatibility
	return GameTimeStarted and GameTime() - GameTimeStarted or 0
end

function WaitMapGameTimeStart(map)
	while not map.GameTimeStarted do
		WaitMsg("MapGameTimeStart")
	end
end

MapVar("MapPassable", false)
function WaitMapPassable(map)
	while not map.MapPassable do
		WaitMsg("NewMapPassable")
	end
end

MapVar("GameTimeAdvanced", false)

function Map:Load()
	PauseInfiniteLoopDetection("LoadMap")
	local mapdata = self.mapdata
	Msg("PreNewMap", self, mapdata)
	if HasGameLogic(self) then
		self:CreateGameTimeThread(function(map)
			PauseInfiniteLoopDetection("MapGameTimeStart")
			map.GameTimeStarted = GameTime()
			Msg("MapGameTimeStart", map, map.mapdata)
			ResumeInfiniteLoopDetection("MapGameTimeStart")
			Sleep(1)
			map.GameTimeAdvanced = true
		end, self)
	end
	Msg("NewMap", self, mapdata)

	-- load objects
	InterruptAdvance()
	InterruptAdvance()

	collectgarbage("stop")

	self:SuspendPartialPassEdits("LoadMap")
	self:SuspendPassEdits("LoadMap", true)

	if io.exists(self.folder .. "objects.lua") then
		self:LoadObjects(self.folder .. "objects.lua")
		InterruptAdvance()
	end

	InterruptAdvance()

	self:MapForEach("map", "Template",
		function(o)
			if o.autospawn then
				o:Spawn()
			end
	end)

	ProcessStaticMapObjects()
	
	--@@@msg NewMapLoadAdditionalObjects - fired after objects.lua
	-- have been executed to allow loading of additional objects before firing NewMapLoaded.
	-- Used by map variations, and by ModItemMapPatch to load map patches
	MapPatchesApplied = false -- will be set if a patch is applied below
	ApplyMapVariation(self.variation)
	Msg("NewMapLoadAdditionalObjects", self, mapdata)
	if #LoadedMaps == 1 then -- loading the first map
		SetObjectDetail(GetObjectDetailsName(), "all hrs")
	else
		SetMapObjectDetail(self, GetObjectDetailsName())
	end
	--@@@msg NewMapLoaded - fired after a new map has been loaded
	Msg("NewMapLoaded", self, mapdata)
	-- free NewMapLoaded temp memory
	collectgarbage("collect")
	collectgarbage("restart")

	self:ResumePassEdits("LoadMap")
	self:ResumePartialPassEdits("LoadMap")
	
	self.MapPassable = true
	Msg("NewMapPassable", self, mapdata)

	self:SuspendPassEdits("GameInit")
	AdvanceGameTime(GameTime()) -- run GameInit methods
	self:ResumePassEdits("GameInit")

	Msg("PostNewMapLoaded", self, mapdata)

	ResumeInfiniteLoopDetection("LoadMap")
	ResumeAnim()
end


function Map:SuspendPartialPassEdits(reason)
	reason = reason or false
	self.partial_edit_stop_reasons = table.set(self.partial_edit_stop_reasons, reason or false, true)
	self:SetPartialPassEdits(false)
end

function Map:ResumePartialPassEdits(reason)
	local reasons = self.partial_edit_stop_reasons
	if reasons then
		reasons[reason or false] = nil
		if next(reasons) then
			return
		end
	end
	self:SetPartialPassEdits(true)
end

function LoadMapObjects(map_slot, filename, mapdata, static_map_objects_only)
	assert(IsRealTimeThread())
	local postload = {}
	local gofPermanent = const.gofPermanent
	local origPersistFlagState = config.PersistLuaFlagsLoaded
	local SetGameFlags = CObject.SetGameFlags
	local HandleSetMapSlot = HandleSetMapSlot
	local ResolveHandle = ResolveHandle

	local function o(handle)
		handle = HandleSetMapSlot(handle, map_slot)
		return ResolveHandle(handle)
	end
	
	local fenv = LuaValueEnv({
		mapdata = mapdata,
		SetNextSyncHandle = function(h)
		end,
		PlaceObj = function (class, props, arr, handle, x, y, z)
			local obj = PlaceObj(class, props, arr, handle, map_slot)
			if not obj then
				return
			end
			if x then
				obj:SetPos(x, y, z)
			end
			local ancestors = obj.__ancestors
			if ancestors and ancestors.CObject then
				SetGameFlags(obj, gofPermanent)
				if ancestors.Object then
					postload[1 + #postload] = obj
				end
			end
			return obj
		end,
		o = o,
		PlaceAndInit4 = PlaceAndInit4,
		PlaceAndInit_v2 = PlaceAndInit_v2,
		PlaceAndInit_v3 = PlaceAndInit_v3,
		PlaceAndInit_v4 = PlaceAndInit_v4,
		PlaceAndInit_v5 = PlaceAndInit_v5,
		PlaceAndInit_v6 = PlaceAndInit_v6,
		PlaceAndInit_v7 = PlaceAndInit_v7,
		LoadPersistFlagTables = LoadPersistFlagTables,
		LoadGrid16 = function(str, ...) return LoadGrid(Decode16(str), ...) end, -- backward compatibility
		LoadGrid = function(str, ...) return LoadGrid(str, ...) end,
		GridReadStr = GridReadStr,
		T = T,
		DisablePersistFlagOverrides = function()
			config.PersistLuaFlagsLoaded = false
		end,
		RestorePersistFlagOverrides = function()
			config.PersistLuaFlagsLoaded = origPersistFlagState
		end,
	})
	
	-- the static objects can only be placed via PlaceAndInit
	if static_map_objects_only then
		fenv.PlaceObj = empty_func
	end
	
	local func, err = loadfile(filename, nil, fenv)
	assert(func, err)
	if not func then return err end
	
	ThreadLockKey("LoadingMapSlot")
	assert(GetEngineVar("", "LoadingMapSlot") == 0)
	SetEngineVar("", "LoadingMapSlot", map_slot)
	config.LoadStaticMapObjectsOnly = not not static_map_objects_only
	SuspendThreadDebugHook("LoadObjects")
	
	func()
	
	ResumeThreadDebugHook("LoadObjects")
	config.LoadStaticMapObjectsOnly = false
	SetEngineVar("", "LoadingMapSlot", 0)
	ThreadUnlockKey("LoadingMapSlot")
	
	assert(not static_map_objects_only or #postload == 0)
	if not static_map_objects_only then
		MapMoveStaticObjectsAtSlotsEnds(map_slot)
		for _, obj in ipairs(postload) do
			procall(obj.PostLoad, obj)
		end
	end
	assert(MapAreStaticObjectsAtSlotsEndOnly(map_slot), "gofStaticMapObject not at the end of the slots!")
end

function Map:LoadObjects(filename, static_map_objects_only)
	return LoadMapObjects(self.slot, filename, self.mapdata, static_map_objects_only)
end

DefineClass.NotStaticMapObject = {
	__parents = { "MapObject" },
	flags = { cfNotStaticMapObject = true },
}

function ResolveEventMap(obj, context)
	return obj and Maps[obj] or context and Maps[context] or CurrentMap
end

----- SuspendPassEdits

MapVar("SuspendPassEditsReasons", {})
PersistableMapVars.SuspendPassEditsReasons = false

function Map:SuspendPassEdits(reason, ignore_errors)
	assert(reason ~= nil)
	local SuspendPassEditsReasons = self.SuspendPassEditsReasons
	assert(ignore_errors or not SuspendPassEditsReasons[reason]) -- a present reason could lead to preliminary resuming later or to indicate that the resume has never happenned
	if next(SuspendPassEditsReasons) == nil then
		engineSuspendPassEdits(self)
		SetSpecialLuaErrorHandling("SuspendPassEdits", true)
		Msg("SuspendPassEdits", self, ignore_errors)
	end
	SuspendPassEditsReasons[reason] = GameTime()
end

function OnMsg.NewMap(map, mapdata)
	map:SuspendTerrainInvalidations("MapLoading", true)
	config.BillboardsSuspendInvalidate = true
end

function OnMsg.NewMapLoaded(map, mapdata)
	map:ResumeTerrainInvalidations("MapLoading", true)
	config.BillboardsSuspendInvalidate = false
end

function Map:ResumePassEdits(reason, ignore_errors)
	assert(reason ~= nil)
	local SuspendPassEditsReasons = self.SuspendPassEditsReasons
	if not SuspendPassEditsReasons[reason] then return end
	-- any suspend/resume should be completed within the millisecond
	assert(ignore_errors or GameTime() == 0 or SuspendPassEditsReasons[reason] == GameTime()) -- GameTime() == 0 handles a NewGame call in-between
	SuspendPassEditsReasons[reason] = nil
	if next(SuspendPassEditsReasons) == nil then
		engineResumePassEdits(self)
		SetSpecialLuaErrorHandling("SuspendPassEdits", false)
		Msg("ResumePassEdits", self, ignore_errors)
	end	
end

-- apply any suspended pass edits, without resuming
function Map:ApplyPassEdits(reason, ignore_errors)
	local suspended = self:IsPassEditSuspended()
	if not suspended then return end
	if reason == nil then
		engineResumePassEdits(self)
		engineSuspendPassEdits(self)
	elseif self.SuspendPassEditsReasons[reason] then
		self:ResumePassEdits(reason, ignore_errors)
		self:SuspendPassEdits(reason, ignore_errors)
	end
end

function Map:WaitResumePassEdits()
	while self[true] and self:IsPassEditSuspended() do
		WaitMsg("ResumePassEdits")
	end
end

function _PrintSuspendPassEditsReasons(map, print_func)
	map = map or CurrentMap
	print_func = print_func or print
	for reason in pairs(map.SuspendPassEditsReasons) do
		if type(reason) == "table" then 
			print_func("\t" .. (reason.class or ValueToLuaCode(reason)))
		else
			print_func("\t" .. tostring(reason))
		end
	end
end

function OnMsg.BugReportStart(print_func)
	for _, map in ipairs(LoadedMaps) do
		if next(map.SuspendPassEditsReasons) ~= nil then
			print_func(string.format("Map %s in slot #%d suspend pass edits reasons:", map.name, map.slot))
			_PrintSuspendPassEditsReasons(map, print_func)
			print_func("")
		end
	end
end

function CheckPassEditsNotSuspended(map)
	map = Maps[map] or CurrentMap
	if not map or not map:IsPassEditSuspended() then
		return true
	end
	local reason = next(map.SuspendPassEditsReasons)
	reason = ObjectClass(reason) and reason.class or tostring(reason)
	return false, "Pass edits suspended: " .. reason
end


----- SuspendTerrainInvalidation

MapVar("SuspendTerrainInvalidationReasons", {})
PersistableMapVars.SuspendTerrainInvalidationReasons = false

function Map:SuspendTerrainInvalidations(reason)
	reason = reason or false
	if next(self.SuspendTerrainInvalidationReasons) == nil then
		terrain.SuspendInvalidation(self)
	end
	self.SuspendTerrainInvalidationReasons[reason] = true
end

function Map:ResumeTerrainInvalidations(reason, reload)
	reason = reason or false
	self.SuspendTerrainInvalidationReasons[reason] = nil
	if next(self.SuspendTerrainInvalidationReasons) == nil then
		if reload then
			hr.TR_ForceReloadNoTextures = 1
		end
		terrain.ResumeInvalidation(self)
	end
end

function ReloadMap(restore_camera, map_slot)
	local map = Maps[map_slot or GetCurrentMapSlot()]
	if not map then return end
	local isCurrentMap = map == CurrentMap
	local camera = isCurrentMap and restore_camera and {GetCamera()}
	local in_editor = isCurrentMap and IsEditorActive()
	-- close all other dialogs
	if isCurrentMap then
		if in_editor then
			XShortcutsSetMode("Game") -- will exit editor mode
			Pause("ReloadMap")
		end
		if map.mapdata and map.mapdata.GameLogic then
			CloseAllDialogs()
		end
		LoadingScreenOpen("idLoadingScreen", "reload map")
	end
	ChangeMapInSlot(map.slot, map.name, { -- whitelist of relevant map_instance values
		mapdata = map.mapdata,
		variation = CurrentMapVariation and CurrentMapVariation.id,
		descriptor = map.descriptor,
	})
	if isCurrentMap then
		if in_editor then
			EditorActivate()
			Resume("ReloadMap")
		end
		if camera then
			SetCamera(table.unpack(camera))
		end
		LoadingScreenClose("idLoadingScreen", "reload map")
	end
end

function GameMapFilter(id, map_data)
	if IsTestMap(id) or IsModEditorMap(id) then
		return
	end
	map_data = map_data or MapData[id]
	return map_data.GameLogic
end

function GetAllGameMaps()
	local maps = {}
	for id, map_data in pairs(MapData) do 
		if GameMapFilter(id, map_data) then
			maps[#maps + 1] = id
		end
	end
	table.sort(maps)
	return maps
end

function GetEmptyMapSlot(min, max)
	local map_slot
	for map_slot = Max(1, min), Min(config.MapSlots, max) do
		if not Maps[map_slot] then
			return map_slot
		end
	end
end

----

function IsTestMap(map_name)
	return map_name:starts_with("__") 
end

function IsOldMap(map_name)
	return map_name:find("_old", 1 ,true) 
end

function IsPrefabMap(map_name, map_data)
	map_data = map_data or MapData[map_name]
	return map_data and map_data.IsPrefabMap
end

function GetOrigMapName(map_name)
	map_name = map_name or GetMapName()
	local idx = IsOldMap(map_name)
	return not idx and map_name or string.sub(map_name, 1, idx - 1)
end

function GetMapdataPath(map)
	return GetMapFolder(map) .. "mapdata.lua"
end

function QueryMapRevision(map)
	local _, svn_info = GetSvnInfo(GetMapdataPath(map))
	return svn_info and svn_info.last_revision or 0
end

-- returns a list of boxes covering an area (patch_size x patch_size), can be shuffled if given a random value
-- the boxes' boundaries always fall on const.MapPatchSize grid boundaries
function GetBoxesCover(area, rand, patch_size)
	local map_patch = const.MapPatchSize
	patch_size = patch_size or const.BoxesCoverPatchSize or map_patch * 8
	patch_size = (patch_size + map_patch - 1) / map_patch * map_patch -- round up to map_patch
	
	local boxes = {}
	for y = area:miny() / map_patch, (area:maxy() - 1) / map_patch, patch_size / map_patch do
		for x = area:minx() / map_patch, (area:maxx() - 1) / map_patch, patch_size / map_patch do
			boxes[#boxes + 1] = IntersectRects(area, sizebox(x * map_patch, y * map_patch, patch_size, patch_size))
		end
	end
	if rand then
		table.shuffle(boxes, rand)
	end
	return boxes
end

function GetMapBoxesCover(map, ...)
	return GetBoxesCover(map:GetTerrainArea(), ...)
end

function Map:GetTerrainArea()
	local width, height = terrain.GetMapSize(self)
	return box(0, 0, width, height)
end

MapVar("PlayArea", false)

function Map:GetPlayArea()
	local area = self.PlayArea
	if area then return area end
	return self:SetPlayArea()
end

function Map:SetPlayArea(area, clamp)
	if not area or clamp then
		local sizex, sizey = terrain.GetMapSize(self)
		if sizex and sizey then
			local PassBorder = self.mapdata.PassBorder
			local limits = box(PassBorder, PassBorder, 0, sizex - PassBorder, sizey - PassBorder, const.MaxTerrainHeight)
			area = area and IntersectRects(area, limits) or limits
		end
	end
	if self.PlayArea ~= area then
		self.PlayArea = area
		Msg("SetPlayArea", self, area)
	end
	return area
end

function Map:IsInsidePlayArea(x, y)
	local area = self:GetPlayArea()
	if not area then return end
	if IsValid(x) then
		return area:Point2DInside(x)
	elseif IsBox(x) then
		return area:Intersect2D(x) == const.irInside
	elseif IsPoint(x) then
		return area:Point2DInside(x)
	else
		return area:Point2DInside(x, y)
	end
end

function Map:HideSpawnedObjects(hide)
	if not hide == not self.HiddenSpawnedObjects then
		return
	end
	
	self:SuspendPassEdits("HideSpawnedObjects")
		
	if hide then
		self.HiddenSpawnedObjects = setmetatable({}, weak_values_meta)
		for template, obj in pairs(self.TemplateSpawn) do
			if IsValid(obj) and obj:GetEnumFlags(const.efVisible) ~= 0 then
				obj:ClearEnumFlags(const.efVisible)
				self.HiddenSpawnedObjects[#self.HiddenSpawnedObjects + 1] = obj
			end
		end
	elseif self.HiddenSpawnedObjects then
		for i=1,#self.HiddenSpawnedObjects do
			local obj = self.HiddenSpawnedObjects[i]
			if IsValid(obj) then
				obj:SetEnumFlags(const.efVisible)
			end
		end
		self.HiddenSpawnedObjects = false
	end
	
	self:ResumePassEdits("HideSpawnedObjects")
end

local box0 = box(0, 0, 0, 0)
function OnMsg.CurrentMapChange()
	hr.CameraRTSBorderBox = box0
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	if map then
		hr.CameraRTSBorderBox = map:GetPlayArea()
	end
end

function OnMsg.LoadGame()
	if not CurrentMap then return end
	hr.CameraRTSBorderBox = CurrentMap:GetPlayArea()
end

function AllMapsForEach(...)
	for _, map in ipairs(LoadedMaps) do
		map:MapForEach(...)
	end
end
----

if Platform.developer then

if Libs.Network == "sync" then

function GetMapsPassHash()
	local hash = false
	for _, map in ipairs(LoadedMaps) do
		local map_hash = terrain.HashPassability(map)
		hash = hash and xxhash(hash, map_hash) or map_hash
	end
	return hash
end

function OnMsg.GatherGameMetadata(metadata)
	metadata.pass_hash = GetMapsPassHash()
end

function OnMsg.GameMetadataLoaded(meta)
	if meta.lua_revision == LuaRevision and meta.assets_revision == AssetsRevision and meta.pass_hash ~= GetMapsPassHash() then
		print("Savegame passability hash mismatch!")
	end
end

end -- Libs.Network == "sync"

function CheckStaticMapObjectsConflicts()
	PauseInfiniteLoopDetection("CheckStaticMapObjectsConflicts")

	local static_map = {}
	local statics = 0
	CurrentMap:MapForEach(true, "CObject", nil, nil, const.gofStaticMapObject, function(obj)
		statics = statics + 1
		local class = obj.class
		local positions = static_map[class] or {}
		static_map[class] = positions
		local pos = obj:GetPos()
		positions[pos] = positions[pos] or {}
		table.insert(positions[pos], obj)
	end)
	printf("%d Statics processed", statics)

	local conflict_positions, conflict_objects = 0, 0
	for class, positions in pairs(static_map) do
		for pos, objects in pairs(positions) do
			if #objects > 1 then
				conflict_positions = conflict_positions + 1
				conflict_objects = conflict_objects + #objects
				StoreErrorSource(pos, string.format("%d gofStaticMapObject(%s) at same position", #objects, class))
			end
		end
	end
	printf("Conflict positions: %d, Conflicting objects in total: %d", conflict_positions, conflict_objects)

	ResumeInfiniteLoopDetection("CheckStaticMapObjectsConflicts")
end

function CheckPassEditsOnLuaError(err)
	for i, map in ipairs(Maps) do
		for reason, _ in pairs(map.SuspendPassEditsReasons) do
			printf("Lua Error during suspended pass edits, resuming: map %d, reason %s", i, tostring(reason))
			map:ResumePassEdits(reason)
		end
	end
end

OnMsg.OnLuaError = CheckPassEditsOnLuaError

end  -- Platform.developer