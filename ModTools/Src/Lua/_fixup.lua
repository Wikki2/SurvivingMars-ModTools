function DLCConfigPreload(self)
	if not IsDlcOwned(self) then
		return "remove"
	end
end

function GetDLCDisplayName(dlc)
	return g_DlcDisplayNames[dlc] or dlc
end

local oldDelayedCall = DelayedCall
function DelayedCall(map, delay, func, ...)
	if type(map) == "number" and type(delay) == "function" then
		return oldDelayedCall(nil, map, delay, func, ...)
	end
	return oldDelayedCall(map, delay, func, ...)
end

cameraRTS.FollowTerrainBelowZ = empty_func

rawset(hr, "ForcedWaterIce", 0)

function IsDevelopmentSandbox()
	return Platform.developer
end

ModGlobalEffects = {} -- ???

UndefineClass("LabelContainer")
UndefineClass("InGameInterface")
UndefineClass("SaveLoadObject")
UndefineClass("SplashScreen") UndefineClass("XSplashImage") UndefineClass("XSplashMovie") -- !!! do we need these or the generic ones will work?

function PlaceObjectIn(classname, map, luaobj, ...)
	map = ResolveMap(map)
	return PlaceObject(classname, luaobj, map.slot, ...)
end

function RemoveOutdatedMods()
end

function PropEditorGet(class)
	return FindGedApp(class.GedEditor)
end

function FilterGameOption(prop)
	local editable = not prop.no_edit or (type(prop.no_edit)=="function" and not prop.no_edit(prop))
	if editable then
		return (prop.filter == nil or prop.filter == true or (type(prop.filter) == "function" and prop:filter()))
	end
	return false
end

-- !!! Make this class non instanceable, used to have gofSoilInfluenceable = true
DefineClass.SoilInfluenceable = 
{
	__parents = { "EntityClass" },
	flags = {  },
}

local no_achievements
TFormat.NoAchievements = function(context_obj)
	no_achievements = no_achievements or
		Platform.playstation and T(1000778, "Trophies are disabled.")
		or T(1000779, "Achievements are disabled.")
	return no_achievements
end

function FormatTruncateString(value, max)
	local value_length = utf8.len(value)
	if value_length > max then
		value = value:sub(1, max - 1)
		local rev_lastspace = (value:reverse()):find(" ")
		local lastspace = rev_lastspace and max - rev_lastspace
		if lastspace then
			value = value:sub(1, lastspace - 1)
		end
		local ellipsis = "…"
		value = value .. ellipsis
	end
	return value
end

TFormat.truncate = function(context_obj, value, max)
	if IsT(value) then
		value = _InternalTranslate(value, context_obj, false)
	end
	if type(value) ~= "string" then return "" end
	value = FormatTruncateString(value, max)
	return Untranslated(value)
end

--- DynamicPropertiesObject

DefineClass.DynamicPropertiesObject =
{
	__parents = { "PropertyObject" },
}

DynamicPropertiesCache = {}

function DynamicPropertiesObject:GetProperties()
	local properties = self.properties
	if not properties then return end
	local dynamic_properties = DynamicPropertiesCache[self.class]
	if not dynamic_properties then
		dynamic_properties = g_Classes[self.class]:GetDynamicProperties(table.icopy(properties))
		DynamicPropertiesCache[self.class] = dynamic_properties
	end
	return dynamic_properties
end

function DynamicPropertiesObject:GetDynamicProperties(properties)
end

function DynamicPropertiesObject:SetProperty(id, value)
	if PropObjGetProperty(self, id) == nil then
		rawset(self, id, value)
		return
	end
	return PropObjSetProperty(self, id, value)
end

function DynamicPropertiesObject:GetProperty(id)
	local value = PropObjGetProperty(self, id)
	if value ~= nil then
		return value
	end
	return self:GetDefaultPropertyValue(id)
end

-- rebuild properties dependent on presets
function OnMsg.PresetSave()
	DynamicPropertiesCache = {}
end

function OnMsg.DataLoaded()
	DynamicPropertiesCache = {}
end


----- ModEffect

DefineClass.ModEffect = { -- used as parent class for effects available in mods
	__parents = { "GameEffect" },
}


----- stub GetSafeMargins()

function GetSafeMargins(margins)
	return margins or empty_box
end


----- StoreAsTable

function OnMsg.ClassesGenerate()
	Effect.StoreAsTable = false
	Condition.StoreAsTable = false
end


----- post load fixup code

xxhash64 = xxhash

InMarkingVolume = empty_func

function PlaceParticlesIn(preset, map)
	return PlaceParticles(map, preset)
end

DefineSequenceList("Scene",
	-- list (scene) properties
	{
		{ id = "autostart" },
	},
	-- sequence properties
	{
		{ id = "autostart", editor = "bool",     default = true,  name = "Autostart", },
	},
	"Scripting", "Scenes"
)

Scene.sync = false

function cameraRTS.GetZoomLimits()
	return 0, 1000
end

engineLockCamera = camera.Lock
engineUnlockCamera = camera.Unlock

function GetPropertiesArray(object, name)
	local i = 1
	local properties = {}
	while true do
		if not object:HasMember(name .. i) then return properties end
		
		properties[i] = object[name .. i]
		i = i + 1
	end
end

function ConvertSetToFlags(set, flags_to_int)
	local flags = 0
	for i = 1, #set do
		flags = FlagSet(flags, flags_to_int[set[i]] or 0)
	end
	return flags
end

function ConvertFlagsToSet(flags, int_to_flags)
	local bins = set()
	local j = 1
	for i = 1, #int_to_flags do
		if IsFlagSet(flags, j) then
			bins[#bins + 1] = int_to_flags[i]
		end
		j = j * 2
	end
	return bins
end

function WaitOneMsGameTime()
	if not CurrentMap then return end
	assert(not GameState.pause_disabled, "It's not correct call this during MP. Anyway, it won't work when we cant pause")
	if GameState.pause_disabled then return end
	if GetTimeFactor() == 0 then return end

	local thread = CurrentThread()
	CurrentMap:CreateGameTimeThread(function(thread)
		Sleep(1)
		Wakeup(thread)
		InterruptAdvance()
	end, thread)
	
	local pause = GetGamePause()
	ResumeGame(-1)
	WaitWakeup()
	PauseGame(pause)
end

function table.iequals(t1, t2)
	if #t1 ~= #t2 then
		return
	end
	for i=1,#t1 do
		if t1[i] ~= t2[i] then
			return
		end
	end
	return true
end

function table.ifind_if(t, f)
	for i = 1, #t do
		if f(t[i]) then
			return i
		end
	end
end

function table.find_if(t, f)
	for k, v in pairs(t) do
		if f(v) then
			return k, v
		end
	end
end

function table.iappend_unique(t1, t2)
	for i = 1, #t2 do
		table.insert_unique(t1, t2[i])
	end
end


 -- backward compatibility
 function CObject:GetBlockPass()
	return self:GetApplyToGrids()
end
function CObject:SetBlockPass(value)
	return self:SetApplyToGrids(value)
end

--- Map class
AppendClass.Map = {
	GetPassablePointNearby = GetPassablePointNearby,
	GetRandomPassablePoint = GetRandomPassablePoint,

	obj_prefab_marker = false,
}

const.MaxScale = 600

-- Random Map
const.RandomMap.PrefabAvgObjRadius = 1000
const.RandomMap.PrefabHeightRoughnessError = 2000

local min_prefab_scale = 10
local max_prefab_scale = 400

--[[
const.GameObjectMaxRadius = 60 * guim * max_prefab_scale / 100
--]]

config.DisableObjectTooLargeVME = true

--------------------------------------------------------------------------------------------------------------------
-- RANDOM MAP FIXUPS - copy all old consts to const.RandomMap table
--------------------------------------------------------------------------------------------------------------------
const.RandomMap.PrefabWorkRatio = 8 -- defines the precision reduction for processing acceleration
const.RandomMap.PrefabMaxPlayAngle = 3*60 -- defines the maximum terrain denivelation which is considered "playable"
const.RandomMap.PrefabMinPlayRadius = 40*guim -- defines the minimum radius inside a zone to be considered "playable"
const.RandomMap.PrefabInvalidTerrain = "Prefab_Yellow" -- default prefab invalid terrain texture
const.RandomMap.PrefabMinObjRadius = 6 * guim -- controls the maximum allowed object density in the prefabs
const.RandomMap.PrefabRasterParallelDiv = 8 -- controls the number of map quadrants for parallel prefab rasterization
const.RandomMap.PrefabMaxMapSize = (2^13) * guim
-- number of characteristics spawned in a feature zone according to its radius
const.RandomMap.PrefabFeatureDensity = {
	{ radius = 0,        count = 1 },
	{ radius = 50*guim,  count = 2 },
	{ radius = 150*guim, count = 3 },
}
-- maximum memory allowed for caching grids during the raster phase
if Platform.desktop then
	const.RandomMap.PrefabRasterCacheMemory = 128 * 1024 * 1024
else
	const.RandomMap.PrefabRasterCacheMemory = 64 * 1024 * 1024 
end
const.RandomMap.PrefabVersionOverride = false

AppendClass.PerlinNoise = {
	properties = {
		{ id = "MaskNeg", name = "Mask Area Negate", editor = "bool", default = true, category = "Post Process", help = "Creates the mask using the area above the mask level" },
	}
}

function PrefabComposeType(prefab_family, prefab_style, forbid_any)
	local family = (prefab_family or "") ~= "" and prefab_family
	local style = (prefab_style or "") ~= "" and prefab_style
	local style_type = (family and style) and (family .. "_" .. style) or (family or style) or (forbid_any and  "" or "Any")

	return style_type
end

function PrefabComposeName(props)
	local prefab_name = props.name or ""
	if #prefab_name > 0 then
		local prefab_type = props.type or ""
		if prefab_type == "" then
			prefab_type = "Any"
		end
		prefab_name = prefab_type .. "." .. prefab_name
		local prefab_poi_type = props.poi_type or ""
		if #prefab_poi_type ~= 0 then
			prefab_name = prefab_poi_type .. "." .. prefab_name
		end
	end

	return prefab_name
end

function PrefabStylesToType()
	local types = {}
	for _, m in ipairs(Markers) do
		if m.type == "Prefab" then
			local data = dostring(m.data)
			local family = (data.style_family or "") ~= "" and data.style_family
			local style = (data.style or "") ~= "" and data.style
			local style_type = PrefabComposeType(family, style)
			types[style_type] = true
		end
	end
	
	return table.keys(types, "sorted")
end

function PrefabGetTags(tag_type, obj, member)
	local tags = {}
	local markers = PrefabMarkers
	for i=1,#markers do
		local map = markers[i][tag_type] or empty_table
		for tag in pairs(map) do
			tags[tag] = true
		end
	end
	local list = obj and member and obj[member] or empty_table
	for tag in pairs(list) do
		tags[tag] = true
	end
	return table.keys(tags, true)
end

local function PrefabGroupTagsCombo(self)
	return PrefabGetTags("group_tags", self, "GroupTags")
end

local function PrefabFilterTagsCombo(self)
	return PrefabGetTags("filter_tags", self, "FilterTags")
end

capture_items = {"Height", "Terrain", "Pass", "Grass"}	-- NOTE: order should be the same as in old PrefabMarker for correct transfer
local def_capt = set("Height", "Terrain", "Pass")

AppendClass.PrefabMarker = {
	properties = {
		-- Terrain
		{ id = "HeightOp",         	name = "Apply Height",      	editor = "dropdownlist", default = '=',			category = "Terrain", export = "height_op", items = function() return ApplyHeightOpCombo() end, help = "Specify how the captured terrain height would be applied over the existing" },
		{ id = "CaptureSet",       	name = "Capture",       	    editor = "set",          default = def_capt,	category = "Terrain", items = capture_items },
		
		-- Prefab
		{ id = "DecorObstruct",     name = "Decor Obstruct",        editor = "bool",         default = false,       category = "Prefab", export = "decor_obstruct", compatibility = true, help = "Obstruct placement of other decor prefabs in its area. Option valid only when placed as decor." },
		{ id = "HasDummy",         	name = "Has Dummy",				editor = "bool",		default = false,		category = "Prefab", help = "Check if a building is placing the prefab." },
		{ id = "SavePrefabMarkers",	name = "Save Prefab Markers",	editor = "bool",		default = true,			category = "Prefab", export = "save_prefab_markers", help = "If specified, the PrefabObj markers will be saved along with other objects(removed otherwise)." },		

		-- Checks - disable them all
		{ category = "Checks", id = "CheckObjCount",     name = "Objects Count",         editor = "bool",         default = false,      help = "Perform check of the object's density on export" },
		{ category = "Checks", id = "CheckObjRadius",    name = "Objects Radius",        editor = "bool",         default = false,      help = "Perform check of the object's max radius on export" },
		{ category = "Checks", id = "CheckRougness",     name = "Height Rougness",       editor = "bool",         default = false,      help = "Perform check of the height map rougness" },
		{ category = "Checks", id = "CheckRadiusRatio",  name = "Radius Ratio",          editor = "bool",         default = false,      help = "Perform check of the max to min radius ratio" },
		{ category = "Checks", id = "CheckVisibility",   name = "Objects Visibility",    editor = "bool",         default = false,      help = "Search for invisible or completely transparent objects" },

		-- Tags(Mars Prefabs)
		{ id = "GroupTags",         name = "Group Tags",            editor = "set",          default = false,     category = "Tags",    member = "group_tags", items = PrefabGroupTagsCombo, buttons = {{"New", "ActionAddTag"}}, help = "Keywords used to group similar prefabs" },
		{ id = "FilterTags",        name = "Filter Tags",           editor = "set",          default = false,     category = "Tags",    member = "filter_tags", items = PrefabFilterTagsCombo, buttons = {{"New", "ActionAddTag"}}, help = "Keywords used to identify specific prefabs" },

		-- backward compatibility - needed to transfer grid sets(TODO: delete after conversion to new PrefabMarker is done)
		{ id = "CaptureType",   editor = "number",	default = 0,		no_edit = true, dont_save = true },

		-- Debug
		{ id = "place_mark",        name = "Place Mark",            editor = "number",       default = -1,        category = "Debug",  read_only = true, dont_save = true, buttons = {{"Objects", "ActionViewObjects"}} },
	},

	export_prefab_markers = true,

	orphaned = false,

	-- debug
	spawned_objects = false,
	objects_show_thread = false,
	zone = false,
}

local debug_show_meta = table.find_value(PrefabMarker.properties, "id", "DebugShow")
if debug_show_meta then
	debug_show_meta.default = set()
end

function PrefabMarker:EditorEnter()
	if mapdata.IsPrefabMap and not next(self.DebugShow) then
		self.DebugErrorShow = "capture_box"
		self:EditorObjectsDestroy()
		self:EditorObjectsShow(true)
	end
	if self.orphaned then
		local pos = self:GetPos() + Rotate(self.CaptureSize / 2, self:GetAngle())
		--DbgAddVector(pos, axis_z, const.clrRed)
		--DbgAddSegment(pos, self:GetPos(), const.clrGreen)
		--DbgAddCircle(pos, self:GetMapRadiusMax(), const.clrRed)
	end
end

function PrefabMarker:EditorExit()
	self.DebugErrorShow = false
	self:EditorObjectsShow(false)
	self:EditorObjectsDestroy()
end

function PrefabMarker:GetScaleLimits()
	if self:GetMap().mapdata.ArbitraryScale then
		return 10, const.GameObjectMaxScale
	end
	
	return min_prefab_scale, max_prefab_scale
end

function PrefabMarker:GetPrefabName()
	local name = PrefabComposeName{name = self.MarkerName, type = self.PrefabType, poi_type = self.PoiType}
	if self.orphaned then
		name =  "(Orphaned) " .. name
	end

	return name
end

function PrefabMarker:AddAdditionalProps(props, objs)
	if self.HasDummy then
		for _, obj in ipairs(objs) do
			if obj.class == "PrefabDummyObj" then
				props["dummy_offset"] = obj:GetVisualPos() - self:GetCaptureCenter()
				props["dummy_angle"] = obj:GetAngle()
				break
			end
		end
	end
	props["group_tags"] = self:GetProperty("GroupTags")
	props["filter_tags"] = self:GetProperty("FilterTags")
	props["delete_on_steep_slope"] = self:GetProperty("DeleteOnSteepSlope") or nil
end

function PrefabMarker:ActionViewObjects(obj)
	obj = obj or self
	if IsValidThread(self.objects_show_thread) then
		return
	end
	local objects = obj.spawned_objects or empty_table
	local mods = {}
	for _, obj_i in ipairs(objects) do
		if IsValid(obj_i) and obj_i ~= obj then
			mods[obj_i] = obj_i:GetColorModifier()
			obj_i:SetColorModifier(green)
			DbgAddVector(obj_i:GetPos(), obj_i:GetRadius() + 10*guim, green)
		end
	end
	DbgAddVector(obj:GetPos(), 100*guim, green)
	obj.objects_show_thread = CreateRealTimeThread(function()
		Sleep(3000)
		DbgClearVectors()
		for obj, mod in pairs(mods) do
			if IsValid(obj) then
				obj:SetColorModifier(mod)
			end
		end
	end)
	ViewObject(self)
end

function PrefabMarker:ActionAddTag(selection, prop_id, ged)
	DelayedCall(self:GetMap(), 0, CreateRealTimeThread, function()
		local tag, err = ged:WaitUserInput("Type a new tag", "")
		if not tag or tag == "" then
			return
		end
		tag = (tag:gsub("%s", "") or ""):lower()
		for _, obj in ipairs(selection) do
			if obj:IsKindOf(self.class) then
				local tags = obj:GetProperty(prop_id) or set()
				tags[tag] = true
				obj:SetProperty(prop_id, tags)
				ObjModified(obj)
			end
		end
	end)
end

function PrefabMarker:AssignSpawnedObjects(objs)
	self.spawned_objects = {}
	for _, obj in ipairs(objs) do
		if IsValid(obj) and not DeletedCObjects[obj] then
			table.insert(self.spawned_objects, obj)
		end
	end
end

function PrefabMarker:CheckMissingObjects()
	if not self.zone or not self.SaveCollections or ZoneAllowsRemoval(self.zone) then
		return
	end

	local stats = {}
	local classes = {}
	for _, obj in ipairs(self.spawned_objects) do
		if stats[obj.class] then
			stats[obj.class] = stats[obj.class] + 1
		else
			stats[obj.class] = 1
			table.insert(classes, obj.class)
		end
	end
	if #classes == 1 then
		if classes[1] ~= "PrefabMarker" then
			StoreErrorSource(self, string.format("The only object is not PrefabMarker: %s", classes[1]))
		end
		return
	end

	local missing = {}
	for class, expected in pairs(self.ClassToCount) do
		local placed = stats[class] or 0
		if placed ~= expected then
			table.insert(missing, string.format("%s: %d", class, expected - placed))
		end
		stats[class] = nil
	end
	for extra, count in pairs(stats) do
		table.insert(missing, "%s: extra +%d", extra, count)
	end
	if #missing > 0 then
		StoreErrorSource(self, string.format("%s has missing: %s", self.MarkerName, table.concat(missing, ", ")))
	end
end

function PrefabMarkerPostProcessObjects(map, bbox, ground_offsets, additional_z)
	local default_offset = Object.GroundOffset
	map:MapForEach(bbox, "attached", false, function(obj)
		local dz = rawget(obj, "GroundOffset") or ground_offsets[obj] or default_offset
		if additional_z then
			dz = dz + additional_z
		end
		if dz ~= default_offset then
			local x, y = obj:GetVisualPosXYZ()
			local z = map:GetHeight(x, y) + dz
			obj:SetPos(x, y, z)
		end
	end)
end

function PrefabVersions()
	local versions = {}
	for _, prefab_marker in ipairs(PrefabMarkers) do
		if prefab_marker.marker then
			local version = GetPrefabVersion(prefab_marker.marker.map)
			versions[version] = true
		end
	end

	return table.keys(versions, true)
end

if FirstLoad then
	l_PrefabDataThread = false
end

function ExportPrefabData(filename, version)
	filename = filename or "AppData/PrefabData.lua"

	if IsValidThread(l_PrefabDataThread) then
		return
	end
	l_PrefabDataThread = CreateRealTimeThread(function()
		local start_time = GetPreciseTicks()
		PauseGame(64)
		GedSetUiStatus("ExportPrefabData", "Exporting Prefab Data...")
		SuspendThreadDebugHook("ExportPrefabData")
		local prefab_maps = {}
		for map, data in pairs(MapData) do
			if data.IsPrefabMap then
				if not (map:match("Prefab%a*Underground") or map:match("Prefab%a*Asteroid")) then
					prefab_maps[map] = true
				end
			end
		end
		for _, marker in ipairs(Markers) do
			if marker.type == "Prefab" and MapData[marker.map] then
				local map = marker.map
				if not (map:match("Prefab%a*Underground") or map:match("Prefab%a*Asteroid")) then
					prefab_maps[map] = true
				end
			end
		end
		if version then
			for map in pairs(prefab_maps) do
				if version ~= GetPrefabVersion(map) then
					prefab_maps[map] = nil
				end
			end
		end
		prefab_maps = table.keys(prefab_maps, true)

		local prefab_data = {}
		local resave_thread = CurrentThread()
		for idx, map in ipairs(prefab_maps) do
			local success
			local thread = CreateRealTimeThread(function()
				print(string.format("Exporting prefab data from map %d/%d: %s", idx, #prefab_maps, map))
				UnloadMaps()
				ChangeMap(map)
				WaitRenderMode("ui")
				local map_key = string.format("Maps/%s/", map)
				prefab_data[map_key] = {}
				CurrentMap:MapForEach("map", "PrefabMarker", function(marker)
					table.insert(prefab_data[map_key], {
						prefab = marker.ExportedName,
						transition_zone = marker:GetProperty("TransitionZone"),
					})
				end)
				table.sort(prefab_data[map_key], function(a, b) return a.prefab < b.prefab end)
				success = true
				Wakeup(resave_thread)
			end)
			while not success and IsValidThread(thread) do
				WaitWakeup(100)
			end
			if not success then
				print("Failed to export prefab data from map", map)
			end
		end
		AsyncStringToFile(filename, "return " .. TableToLuaCode(prefab_data))
		
		ResumeThreadDebugHook("ExportPrefabData")
		GedSetUiStatus("ExportPrefabData")
		WaitRenderMode("scene")
		ResumeGame(64)
		
		l_PrefabDataThread = false
		
		local time = DivRound(GetPreciseTicks() - start_time, 1000)
		print(string.format("Exported all prefab data from %d maps(completed in %s sec)", #prefab_maps, time))
	end)
end

local function ExportMapPrefabDataFromObjects(map_folder, map_key, prefab_data)
	local filename = map_folder .. "objects.lua"
	local env = {
		PlaceObj = function(class, data, ...)
			if class == "PrefabMarker" then
				local name, transition_zone
				for k = 1, #data, 2 do
					local key, value = data[k], data[k + 1]
					if key == "ExportedName" then
						name = value
					elseif key == "TransitionZone" then
						transition_zone = value
					end
					if name and transition_zone then
						local pfamily, ptype, ppoi, pname = name:match("([%w_%-]+)%.([%w_%-]+)%.([%w_%-]+)%.([%w_%-]+)")
						local spark_name
						if not pfamily then
							ptype, ppoi, pname = name:match("([%w_%-]+)%.([%w_%-]+)%.([%w_%-]+)")
							spark_name = string.format("%s.%s.%s", ppoi, ptype, pname)
						else
							spark_name = string.format("%s.%s_%s.%s", ppoi, pfamily, ptype, pname)
						end
						table.insert(prefab_data[map_key], {
							prefab = spark_name,
							transition_zone = transition_zone,
						})
						break
					end
				end
			end
		end,
		RGBRM = empty_func,
		RGBA = empty_func,
		LoadGrid = empty_func,
		point = empty_func,
		box = empty_func,
		set = empty_func,
		DisablePersistFlagOverrides = empty_func,
		RestorePersistFlagOverrides = empty_func,
		SetNextSyncHandle = empty_func,
		PlaceAndInit = empty_func,
		o = empty_func,
	}
	for k = 2, 9 do
		env["PlaceAndInit_v" .. k] = empty_func
		env["PlaceAndInit" .. k] = empty_func
	end
	setmetatable(env, {__index = _ENV})
	local func, err = loadfile(filename, nil, env)
	if err or not func then
		print(string.format("<color red>Lua compilation error in '%s'</color>", filename))
	end

	prefab_data[map_key] = {}
	func()
	if not next(prefab_data[map_key]) then
		prefab_data[map_key] = nil
	else
		table.sort(prefab_data[map_key], function(a, b) return a.prefab < b.prefab end)
	end
end

function ExportPrefabDataFromObjects(maps_folder, filter)
	local err, files = AsyncListFiles(maps_folder, "objects.lua", "recursive")
	if err then
		print(string.format("<color red>Error while reading in '%s'</color>", maps_folder))
	end

	local mask = string.format("%s/([%%w_%%-%%s]+)/objects.lua$", maps_folder)
	local maps = {}
	for _, file in ipairs(files) do
		local map = file:match(mask)
		if not filter or filter(map) then
			table.insert(maps, map)
		end
	end
	table.sort(maps)

	local prefab_data = {}
	for _, map in ipairs(maps) do
		local map_folder = maps_folder .. "/" .. map .. "/"
		local map_key = "Maps/" .. map .. "/"
		ExportMapPrefabDataFromObjects(map_folder, map_key, prefab_data)
	end

	AsyncStringToFile("AppData/PrefabData_Objects.lua", "return " .. TableToLuaCode(prefab_data))
end

local function GetDiffMaps(diffs)
	local diff_maps = {}
	for _, diff in ipairs(diffs) do
		local map = diff.map:match("Maps/([%w_%-]+)/")
		diff_maps[map] = true
	end
	
	return table.keys(diff_maps, "sorted")
end

function FindPrefabMarkerDiffs(armstrong_filename, spark_filename, diffs_filename)
	diffs_filename = diffs_filename or "AppData/PrefabData_Diffs.lua"

	local armstrong_func, err = loadfile(armstrong_filename)
	if err or not armstrong_func then
		print(string.format("<color red>Lua compilation error in '%s'</color>", armstrong_filename))
	end
	local spark_func, err = loadfile(spark_filename)
	if err or not spark_func then
		print(string.format("<color red>Lua compilation error in '%s'</color>", spark_filename))
	end

	local prefabs_armstrong = armstrong_func()
	local prefabs_spark = spark_func()
	
	local diffs = {}
	local total_prefabs = 0
	for map, prefabs in pairs(prefabs_armstrong) do
		if not prefabs_spark[map] then
			print(string.format("<color red>%s does not exist in Spark", map))
		else
			total_prefabs = total_prefabs + #prefabs
			for _, armstrong_prefab in ipairs(prefabs) do
				local spark_prefab = table.find_value(prefabs_spark[map], "prefab", armstrong_prefab.prefab)
				if not spark_prefab then
					print(string.format("<color red>%s does not exist in Spark map '%s'", armstrong_prefab.prefab, map))
				else
					if spark_prefab.transition_zone ~= armstrong_prefab.transition_zone then
						table.insert(diffs, {
							map = map,
							prefab = spark_prefab.prefab,
							transition_zone = spark_prefab.transition_zone,
							armstrong_transition_zone = armstrong_prefab.transition_zone,
						})
						--print(string.format("<color red>%s TransitionZone=%d instead of %d on map '%s'",
						--	spark_name, spark_prefab.transition_zone, armstrong_prefab.transition_zone, map))
					end
				end
			end
		end
	end

	local diff_maps = GetDiffMaps(diffs)
	print(string.format("<color red> Armstrong Prefabs: %d, %d Diffs on %d maps found!", total_prefabs, #diffs, #diff_maps))

	AsyncStringToFile(diffs_filename, "return " .. TableToLuaCode(diffs))
end

function FixPrefabData(diffs_filename, diff_tolerance, check_only)
	diffs_filename = diffs_filename or "AppData/PrefabData_Diffs.lua"
	diff_tolerance = diff_tolerance or 0		-- percents

	if IsValidThread(l_PrefabDataThread) then
		return
	end

	local func, err = loadfile(diffs_filename)
	if err or not func then
		print(string.format("<color red>Lua compilation error in '%s'</color>", diffs_filename))
		return
	end
	local diffs = func()

	l_PrefabDataThread = CreateRealTimeThread(function(diffs)
		local start_time = GetPreciseTicks()
		PauseGame(64)
		GedSetUiStatus("FixPrefabData", "Fixing Prefab Data...")
		SuspendThreadDebugHook("FixPrefabData")
		
		local diff_maps = GetDiffMaps(diffs)

		local total_diffs, total_fixed_diffs = 0, 0
		local resave_thread = CurrentThread()
		for idx, map in ipairs(diff_maps) do
			local success
			local thread = CreateRealTimeThread(function()
				print(string.format("Fixing prefab data on map %d/%d: %s", idx, #diff_maps, map))
				UnloadMaps()
				ChangeMap(map)
				WaitRenderMode("ui")
				EditorActivate()
				local map_key = string.format("Maps/%s/", map)
				local map_diffs, map_fixed_diffs = 0, 0
				CurrentMap:MapForEach("map", "PrefabMarker", function(marker)
					local diff = table.find_value(diffs, "prefab", marker.ExportedName)
					if diff then
						assert(diff.map == map_key)
						assert(diff.transition_zone ~= diff.armstrong_transition_zone)
						assert(marker:GetProperty("TransitionZone") == diff.transition_zone)
						local diff_percents = 100.0 * math.abs(diff.transition_zone - diff.armstrong_transition_zone) / diff.armstrong_transition_zone
						if diff_percents > diff_tolerance then
							marker:SetProperty("TransitionZone", diff.armstrong_transition_zone)
							map_fixed_diffs = map_fixed_diffs + 1
						else
							print(string.format("Skipping prefab '%s' fix on map %d/%d: %s", marker.ExportedName, idx, #diff_maps, map))
						end
						map_diffs = map_diffs + 1
					end
				end)
				print(string.format("%s Fixed Diffs: %d/%d", map, map_fixed_diffs, map_diffs))
				total_diffs = total_diffs + map_diffs
				total_fixed_diffs = total_fixed_diffs + map_fixed_diffs
				if not check_only then
					SaveMap("no backup")
				end
				success = true
				Wakeup(resave_thread)
			end)
			while not success and IsValidThread(thread) do
				WaitWakeup(100)
			end
			if not success then
				print("Failed to fix prefab data on map", map)
			end
		end
		
		ResumeThreadDebugHook("FixPrefabData")
		GedSetUiStatus("FixPrefabData")
		WaitRenderMode("scene")
		ResumeGame(64)
		
		l_PrefabDataThread = false
		
		local time = DivRound(GetPreciseTicks() - start_time, 1000)
		print(string.format("Fixed %d/%d diffs on %d maps(completed in %s sec)", total_fixed_diffs, total_diffs, #diff_maps, time))
	end, diffs)
end

function FindNodeIndex(scene, root_node, name)
	local node_data = scene:GetNodeData(root_node)
	if node_data.name == name then
		return root_node, node_data
	end
	for _, child_node_idx in ipairs(node_data.children_ids) do
		local match_node_idx, match_node_data = FindNodeIndex(scene, child_node_idx, name)
		if match_node_idx then
			return match_node_idx, match_node_data
		end
	end
end

local DefaultUnitLODDistances = { 0, 50, 110 }

function GenerateUnitEntitiesAndImportItems(scene_path, lod_distances)
	assert(not lod_distances or #lod_distances == 3)
	lod_distances = lod_distances or DefaultUnitLODDistances
	
	local err, scene = SceneDesc.Load(ConvertToOSPath(scene_path))
	if err then return err end
	
	local origin_node_idx = FindNodeIndex(scene, 0, "Origin")
	local colonist_classes = table.copy(ColonistClasses)
	colonist_classes.none = "Colonist"
	
	local age_to_suffixes = {
		Child = { body = "_Child", head = "_Child", hands = "_Child" },
		Adult = { body = "", head = "", hands = "" },
		Retiree = { body = "", head = "_OLD", hands = "" },
	}
	
	PauseInfiniteLoopDetection("GenerateUnitEntitiesAndImportItems")
	for _, gender in ipairs({ "Male", "Female" }) do		
		for age, age_suffixes in pairs(age_to_suffixes) do
			for specialization, class in pairs(colonist_classes) do
				local base_body_node_name = string.format("%sBody_%s%s", gender, class, age_suffixes.body)
				local body_node_idx = FindNodeIndex(scene, origin_node_idx, base_body_node_name .. "_LOD0")
				if not body_node_idx then goto continue_classes end
				
				for _, race in ipairs(table.union(ColonistRace, { "An" })) do
					local base_hands_node_name = string.format("%sHands_%s%s", gender, race, age_suffixes.hands)
					local hands_node_idx = FindNodeIndex(scene, origin_node_idx, base_hands_node_name .. "_LOD0")
					if not hands_node_idx then goto continue_races end
					
					local entity_variant = 0
					for variant = 1, 9 do
						local base_head_node_name = string.format("%sHead_%s%02d%s", gender, race, variant, age_suffixes.head)
						local head_node_idx = FindNodeIndex(scene, origin_node_idx, base_head_node_name .. "_LOD0")
						if not head_node_idx then goto continue_variants end
						entity_variant = entity_variant + 1
						
						local entity_name = string.format("Unit_%s_%s_%s_%s_%02d", class, gender, race, age, entity_variant)
						local entity_spec = EntitySpecPresets[entity_name]
						if not entity_spec then
							entity_spec = CreatePreset("EntitySpec", entity_name)
							entity_spec.inherit_entity = age == "Child" and age or gender
							entity_spec.editor_category = "Units"
							entity_spec[1] = MeshSpec:new{ name = "mesh", animated = true, lod_limits = { 0, 0, 0, } }
							entity_spec[2] = StateSpec:new{ name = "_mesh", mesh = "mesh" }
							PopulateParentTableCache(entity_spec)
						elseif #entity_spec[1].lod_limits < 3 then
							entity_spec[1].lod_limits = { 0, 0, 0, }
							entity_spec:MarkDirty()
						end
						entity_spec:ForEachImportItem(function(import_item)
							import_item.ScenePath = scene_path
							import_item.LodDistance = lod_distances[import_item.Lod + 1]
							local lod_postfix = string.format("_LOD%d", import_item.Lod)
							
							table.iclear(import_item)
							SIE_Root:CreateSelectorsByNode({ "RootNode" }, import_item)
							
							local new_selectors = {}
							SIE_Root:CreateSelectorsByNode({ "RootNode", "Origin" }, import_item, new_selectors)
							
							local selector = new_selectors[1]
							if selector then
								assert(selector.name == "Origin")
								selector.UseAsOrigin = true
							end
							
							table.clear(new_selectors)
							local body_node_name = base_body_node_name .. lod_postfix
							SIE_Root:CreateSelectorsByNode({ "RootNode", "Origin", body_node_name }, import_item, new_selectors)
							
							local selector = new_selectors[1]
							if selector then
								assert(selector.name == body_node_name)
								selector.ImportMesh = true
								selector.Material = string.format("Unit_%sBody_%s", gender, class)
								if age == "Child" then
									selector.Material = selector.Material .. "_Child"
								end
							end
							
							table.clear(new_selectors)
							local hands_node_name = base_hands_node_name .. lod_postfix
							SIE_Root:CreateSelectorsByNode({ "RootNode", "Origin", hands_node_name }, import_item, new_selectors)
							
							selector = new_selectors[1]
							if selector then
								assert(selector.name == hands_node_name)
								selector.ImportMesh = true
								if race == "An" then
									selector.Material = string.format("Unit_%sAndroid", gender)
								else
									selector.Material = string.format("Unit_%sHands", gender)
								end
								if age == "Child" then
									selector.Material = selector.Material .. "_Child"
								end
							end
							
							table.clear(new_selectors)
							local head_node_name = base_head_node_name .. lod_postfix
							SIE_Root:CreateSelectorsByNode({ "RootNode", "Origin", head_node_name }, import_item, new_selectors)
							
							selector = new_selectors[1]
							if selector then
								assert(selector.name == head_node_name)
								selector.ImportMesh = true
								if race == "An" then
									selector.Material = string.format("Unit_%sAndroid", gender)
								else
									selector.Material = string.format("Unit_%sHeads", gender, class)
									if age == "Retiree" then
										selector.Material = selector.Material .. "_Old"
									elseif age == "Child" then
										selector.Material = selector.Material .. "_Child"
									elseif gender == "Male" and entity_variant % 2 == 0 then
										selector.Material = selector.Material .. "_Beard"
									end
								end
							end
						end)
						::continue_variants::
					end
					::continue_races::
				end
				::continue_classes::
			end
		end
	end
	ResumeInfiniteLoopDetection("GenerateUnitEntitiesAndImportItems")
end

function CObject:SetZClip(z)
	return self:SetClipPlane(PlaneFromPoints(0, 0, z, 0, guim, z, guim, 0, z, true))
end

function CopyColorizationMaterial(source, dest)
	local cm1, cm2, cm3, cm4 = source:GetColorizationMaterial4()
	return dest:SetColorizationMaterial4(cm1, cm2, cm3, cm4)
end

function Map:SnapToStep(pt, offset)
	return pt:SetStepZ(self, offset)
end

function Map:SnapToTerrain(pt, offset)
	return pt:SetTerrainZ(self, offset)
end

function SoundSourceAutoResolve:ReportUndergroundError(errors)
	if self:GetMap().mapdata.IsPrefabMap then
		return
	end

	table.insert(errors, "SoundSource underground - move it manually up!")
end

function CommandObject:IsCurrentCommandPartOfQueue()
	return self.command_queue
end

function IsObjectSelected(object)
	return SelectedObj == object or (IsKindOf(SelectedObj, "MultiSelectionWrapper") and table.find(SelectedObj.objects, object))
end


function AsyncRandRange(min, max)
	return min + AsyncRand(max - min + 1)
end

function AsyncRandElement(array)
	return array[AsyncRandRange(1, #array)]
end

function PlacePolyline(points, color, step, offset)
	return PlaceTerrainProcPoly(CurrentMap, points, color, step, offset)
end

function PlaceTerrainGrid(grid, step, amplitude, color_max, color_min, depth_test)
	if not IsComputeGrid(grid) or grid:size() == 0 then return end

	local map = CurrentMap
	local msize = map.Width
	step = step or msize / grid:size()

	amplitude = amplitude or 0
	color_max = color_max or RGBA(0, 255, 0, 196)
	color_min = color_min or RGBA(255, 0, 0, 196)

	local pmesh = {}
	local cmesh = {}
	local gsize = grid:size()
	local gmin, gmax = GridMinMax(grid)
	local delta = gmax - gmin
	local N = 0
	local offset, color = guim, color_max
	for y = 0, gsize-1 do
		for x = 0, gsize-1 do
			local dv = grid:get(x, y) - gmin
			local mx, my = MulDivTrunc(x, msize, gsize), MulDivTrunc(y, msize, gsize)
			if delta ~= 0 then
				offset = guim + MulDivRound(amplitude, dv, delta)
				color = InterpolateRGB(color_min, color_max, dv, delta)
			end
			local mz = map:GetHeight(mx, my) + offset
			pmesh[N] = point(mx, my, mz)
			cmesh[N] = color
			N = N + 1
		end
	end
	if N == 0 then
		return
	end
	local points, colors = {}, {}
	for k = 1,2 do
		for i = 0, gsize-1 do
			local pt0, clr0
			for j = 0, gsize-1 do
				local o = k == 1 and (i + j * gsize) or (j + i * gsize)
				local pt = pmesh[o]
				local clr = cmesh[o]
				local N = #points
				points[N + 1] = pt0 or points[N] or pt
				colors[N + 1] = clr0 or 0
				points[N + 2] = pt
				colors[N + 2] = pt0 and clr or 0
				pt0 = pt
				clr0 = clr
			end
		end
	end
	
	return PlacePolyLineProc(map, points, colors)
end

function BitGridToComputeGrid(bgrid, bits)
	bits = bits or 32
	
	local sizex, sizey = bgrid:size()
	local grid = NewComputeGrid(sizex, sizey, (bits == 32) and "F" or "U", bits)
	for x = 0, sizex - 1 do
		for y = 0, sizey - 1 do
			grid:set(x, y, bgrid:get(x, y))
		end
	end
	
	return grid
end

function GridSave(filename, grid, palette)
	return GridToImage(filename, GridRepack(grid, "F", 32), palette and "palette" or "gray24", nil, true, palette)
end

function GridTests()
	local chess = NewComputeGrid(100, 100, "U", 16)	
	for i = 1, 10 do
		for j = 1, 10 do
			local value = (i + j) % 2 == 0 and 65535 or 0
			for x = (i - 1) * 10, i * 10 - 1 do
				for y = (j - 1) * 10, j * 10 - 1 do
					chess:set(x, y, value)
				end
			end
		end
	end
	local full = NewComputeGrid(100, 100, "F", 32)
	full:clear(65535)
	local chess_invert = GridDest(chess)
	GridNot(chess, chess_invert)
	
	local chess_or_full = GridDest(chess)
	GridOrSmooth(chess, chess_or_full, full)
	local chess_and_full = GridDest(chess)
	GridAndSmooth(chess, chess_and_full, full)

	local chess_and_invert = GridDest(chess)
	GridAndSmooth(chess, chess_and_invert, chess_invert)
	local chess_or_invert = GridDest(chess)
	GridOrSmooth(chess, chess_or_invert, chess_invert)

	GridSave("chess.jpg", chess)
	GridSave("chess_invert.jpg", chess_invert)
	GridSave("full.jpg", fulll)
	GridSave("chess_OR_full.jpg", chess_or_full)
	GridSave("chess_AND_full.jpg", chess_and_full)
	GridSave("chess_AND_invert.jpg", chess_and_invert)
	GridSave("chess_OR_invert.jpg", chess_or_invert)
end

const.DirtyFlagPassability = 0

function GetActiveGameRules()
	return ForEachPreset("GameRuleDef", function(rule, group, list, active_rules)
		if active_rules and active_rules[rule.id] then
			list[#list + 1] = rule.id
		end
	end, {}, g_CurrentMissionParams.idGameRules)
end

AppendClass.ActionFX = {
	properties = {
		{ id = "Environment", category = "Match", default = "any", editor = "combo", items = function (fx) return table.union({"any"}, EnvironmentTypes) end, },
	}
}

AppendClass.ActionFXBehavior = {
	Environment = "any",
}

function FXShouldPlay(fx, actor, target)
	if fx.Environment ~= "any" then
		local obj = IsKindOf(fx, "ActionFX") and fx:GetLocObj(actor, target) or actor or target
		local fx_map = obj and obj:GetMap() or CurrentMap
		if fx_map.mapdata.Environment ~= fx.Environment then
			return false
		end
	end

	local chance = fx.Chance
	
	return chance >= 100 or AsyncRand(100) < chance
end


-- from Picard's map.lua:
-- !!! table.insert(ClassesOwnedByOtherObjects, "SupplyGridFragment")
-- !!! table.insert(ClassesOwnedByOtherObjects, "PlaceholderSupplyGrid")

-- also from Picard
AppendClass.ResourcePreset = {
	properties = {
		-- Abstraction have this set to 0
		{ category = "Repulsing", id = "RepulseSameLayer", name = "Repulse same layer (m)",    editor = "number", default = 32*guim, min = 0, max = 256*guim, scale = guim, slider = true, help = "Repulsion distance for resource deposits of other types AND in the same layer" },
		{ category = "Repulsing", id = "RepulseAll",       name = "Repulse all (m)",           editor = "number", default = 32*guim, min = 0, max = 256*guim, scale = guim, slider = true, help = "Repulsion distance for resource deposits of other types OR in other layers" },
	},
}

AppendClass.Light = {
	properties = {
		{ category = "Visuals", id = "ConstantIntensity", editor = "number", default = 0, autoattach_prop = true, slider = true, max = 127, min = -128, no_edit = true }, 
		{ category = "Visuals", id = "AttenuationShape", editor = "number", default = 0, autoattach_prop = true, slider = true, max = 255, min = 0, no_edit = true }, 
	}
}

-- needed by the meteors hitting domes via IntersectRayWithObject()
if FirstLoad then
	DomeCrackMaterial = false
	VisualizeTransparentDecals = false
end

function OnMsg.BinAssetsLoaded()
	DomeCrackMaterial = ResourceManager.GetResource(ResourceManager.GetResourceID("Materials/DecBrokenGlass_mesh.sub_0.mtljson"))
end

function SetTransparentDecalsData(obj, data)
	if VisualizeTransparentDecals then
		if type(VisualizeTransparentDecals) == "table" then
			for _,o in ipairs(VisualizeTransparentDecals) do
				o:delete()
			end
		end
		VisualizeTransparentDecals = {}
	end
	local dataVal = TypeInfo.CreateValue("std::vector<TransparentDecalData>")
	dataVal:resize(#data)
	for i,dec in ipairs(data) do
		dataVal:set(i, TransparentDecalGetData(dec.obb, dec.material))
		if VisualizeTransparentDecals then
			local obbObj = CreateObb(obj, dec.obb)
			VisualizeTransparentDecals[#VisualizeTransparentDecals + 1] = obbObj
			obbObj:SetPos(dec.obb:center():point())
		end
	end
	PerObjDataSet(obj, dataVal)
end

function SetDomeCrackDecalsData(obj, data)
	local objPos = vec3f(obj:GetPos())
	local up = vec3f(0, 0, 1)
	for i,dec in ipairs(data) do
		if not dec.normal then
			dec.normal = (dec.position - objPos):normalize()
		end
		if not dec.rot_angle then
			dec.rot_angle = AsyncRand(360) * 2 * const.pi / 360
		end
		local rot = quatf(up, dec.normal) * quatf(dec.rot_angle, up)
		dec.obb = obb3f(dec.position, vec3f(dec.radius, dec.radius, Max(dec.radius, 2.0)), rot)
		if not dec.material then
			dec.material = DomeCrackMaterial
		end
	end
	SetTransparentDecalsData(obj, data)
end	

-- Construction visualization

if FirstLoad then
	ConstructionProxies = {}
end

local function proxy_clone_attaches(obj, proxy)
	obj:ForEachAttach(function(attach, parent)
		if IsKindOf(attach, "SharedStorageBaseVisualOnly") then
			local _, _, z = attach:GetVisualPosXYZ()
			attach:SetClipPlane(PlaneFromPoints(0, 0, z, 1, 0, z, 0, 1, z)) -- make sure the parent's clip plane doesn't hide this attach
			return
		elseif IsKindOfClasses(attach, "TerrainDecal", "BuildingSign") then -- skip
			return
		elseif IsKindOf(attach, "RangeHexRadius") then
			local clone = PlaceObjectIn(attach.class, parent)
			parent.GetSelectionRadiusScale = obj.GetSelectionRadiusScale
			parent:Attach(clone, attach:GetAttachSpot())
			return
		elseif IsKindOf(attach, "Dome_Entrance") then 
			-- special-case this so we can make the entrances work for any drones that could get trapped inside the construction site otherwise
			local clone = PlaceObjectIn(attach.class, parent)
			parent:Attach(clone, attach:GetAttachSpot())
			clone:SetAttachOffset(attach:GetAttachOffset())
			clone:SetAttachAxis(attach:GetAttachAxis())
			clone:SetAttachAngle(attach:GetAttachAngle())
			return
		end
		local clone = PlaceObjectIn("Shapeshifter", parent)
		clone:ClearGameFlags(const.gofPermanent)
		clone:ClearEnumFlags(const.efCollision | const.efApplyToGrids | const.efWalkable | const.efSelectable | const.efShadow)
		clone:ChangeEntity(attach:GetEntity(), attach:GetState(), "keep_flags")
		parent:Attach(clone, attach:GetAttachSpot())
		clone:SetAttachOffset(attach:GetAttachOffset())
		clone:SetAttachAxis(attach:GetAttachAxis())
		clone:SetAttachAngle(attach:GetAttachAngle())
		
		if not IsKindOfClasses(attach, "BuildingSign", "RangeHexRadius") then
			clone:SetGameFlags(const.gofUnderConstruction)
			clone:ClearGameFlags(const.gofInheritColorization)
		end
		proxy_clone_attaches(attach, clone)
	end, proxy)
end

DefineClass("ConstructionProxyBase", "Object")
DefineClass("ConstructionProxy", "ConstructionProxyBase", "Shapeshifter")
DefineClass("ConstructionWaypoinsProxy", "ConstructionProxyBase", "WaypointsObj")

function GetConstructionProxy(obj, dontAdd)
	local attaches = obj:GetAttaches("ConstructionProxyBase") or empty_table
	local proxy = attaches[1] or ConstructionProxies[obj]
	
	if not IsValid(proxy) then
		ConstructionProxies[obj] = nil
		proxy = nil
	end
	if not proxy and not dontAdd then
		obj:ClearHierarchyGameFlags(const.gofUnderConstruction)
		if IsKindOf(g_Classes[obj.building_class or false], "Dome") then
			proxy = PlaceObjectIn("ConstructionWaypoinsProxy", obj)
		else
			local map = ResolveMap(obj)
			proxy = PlaceObject("ConstructionProxy", {flags = { cofComponentExtraTransform = true }}, map.slot)
		end
		proxy:ClearGameFlags(const.gofPermanent | const.gofInheritColorization)
		proxy:SetGameFlags(const.gofUnderConstruction)
		proxy:ClearEnumFlags(const.efCollision | const.efApplyToGrids | const.efWalkable | const.efSelectable | const.efShadow)
		proxy:ChangeEntity(obj:GetEntity(), obj:GetState(), "keep_flags")
		
		proxy_clone_attaches(obj, proxy)
		obj:Attach(proxy)
		CallRecursive(proxy, function(obj)
			if IsKindOf(obj, "Dome_Entrance") then
				-- BuildWaypointChains and AddPFTunnel need the object on valid pos, so this must happen after we attach the proxy to the actual site
				obj:BuildWaypointChains()
				obj:SetHierarchyGameFlags(const.gofUnderConstruction)
				obj:ClearHierarchyGameFlags(const.gofInheritColorization)
				obj:AddPFTunnel("force")
			end
		end)
		
		--ConstructionProxies[obj] = proxy
	end
	return proxy
end

function UpdateHierarchyObjectFlags(obj, gofSet, gofClear, efSet, efClear, filter)
	if not filter or filter(obj) then
		if gofSet ~= 0 then
			obj:SetGameFlags(gofSet)
		end
		if gofClear ~= 0 then
			obj:ClearGameFlags(gofClear)
		end
		if efSet ~= 0 then
			obj:SetEnumFlags(efSet)
		end
		if efClear ~= 0 then
			obj:ClearEnumFlags(efClear)
		end
		obj:ForEachAttach(UpdateHierarchyObjectFlags, gofSet, gofClear, efSet, efClear, filter)
	end
end

function CObject:SetConstruction(percent, stage, box)
	stage = stage or 0
	local proxy = GetConstructionProxy(self)
	if percent >= 100 then
		if proxy then
			proxy:delete()
		end
		ConstructionProxies[self] = nil
		self:ClearHierarchyGameFlags(const.gofUnderConstruction)
		self:SetClipPlane(0)
	
		return
	end
	
	local stageColor = GetConstructionStageColor(stage + 1)
	local _,_,_,stageA = GetRGBA(stageColor)

	CallRecursive(proxy, function(obj, color, opacity)
		obj:SetColorModifier(color)
		obj:SetOpacity(opacity)
	end, stageColor, stageA)
	
	SetClipPlaneByProgress(self, percent, 0, false)
	SetClipPlaneByProgress(proxy, percent, 0, true)
end

local function MapUpdateMaxObjSurfRadius(map)
	if map.mapdata.MaxObjRadius == 0 then
		UpdateMapMaxObjRadius(map)
	end
	local max_radius, max_surf = GetMapMaxObjRadius(map)
	map.mapdata.MaxObjRadius = max_radius
	map.mapdata.MaxSurfRadius2D = max_surf
end

OnMsg.NewMapLoaded = MapUpdateMaxObjSurfRadius

function OnMsg.LoadGame()
	for _, map in ipairs(LoadedMaps) do
		MapUpdateMaxObjSurfRadius(map)
	end
end

if FirstLoad then
	DepositionTypes = {}
end

function OnMsg.BinAssetsLoaded()
	DepositionTypes ={}
	for i = 0, #TerrainTextures do
		DepositionTypes[i] = TerrainTextures[i].material_name
	end
end

function table.union_map(t1, t2)
	local used = {}
	local union = {}

	for name, obj in pairs(t1) do
		if not used[obj] then
			union[name] = obj
			used[name] = true
		end
	end

	for name, obj in pairs(t2) do
		if not used[obj] then
			union[name] = obj
			used[name] = true
		end
	end

	return union
end

OptionsCategories[table.find(OptionsCategories, "id", "Credits")].filter = function() return not GameState.gameplay end

function DivAsFloats(a, b)
	return (a + 0.0) / b
end

function DbgToggleTerrainGrid(grid, palette)
	if hr.TerrainDebugDraw == nil then
		return
	end
	grid = grid or false
	local overlay = IsComputeGrid(grid) and "grid" or "hex_grid"
	local same_overlay = dbg_grid == grid and DbgGetTerrainOverlay() == overlay
	local enabled = false
	if same_overlay then
		enabled = hr.TerrainDebugDraw == 0
		hr.TerrainDebugDraw = enabled and 1 or 0
	else
		dbg_grid = grid
		if grid then
			DbgSetTerrainOverlay(overlay, palette, dbg_grid)
			hr.TerrainDebugDraw = 1
			enabled = true
		else
			hr.TerrainDebugDraw = 0
		end
	end

	return enabled
end

local pfmDestlock = const.pfmDestlock
local pfmDestlockSmart = const.pfmDestlockSmart
local pfmDestlockAll = pfmDestlock + pfmDestlockSmart

function Movable:UpdatePathFlagsAndPushDestructor(flags)
    self:ChangePathFlags(0, flags)
    if flags == pfmDestlock then
        self:PushDestructor(function(self)
            self:ChangePathFlags(pfmDestlock, 0)
        end)
    elseif flags == pfmDestlockSmart then
        self:PushDestructor(function(self)
            self:ChangePathFlags(pfmDestlockSmart, 0)
        end)
    else
        self:PushDestructor(function(self)
            self:ChangePathFlags(pfmDestlockAll, 0)
        end)
    end
end

function Movable:HasPath_NoDestlock(...)
    local flags = self:GetPathFlags(pfmDestlockAll)
    if flags == 0 then
        return self:HasPath(...)
    end
    self:UpdatePathFlagsAndPushDestructor(flags)
    local res = self:HasPath(...)
    self:PopDestructor()
    self:ChangePathFlags(flags, 0)
    return res
end

function Movable:FindClosestPoint(...)
	local task_sleep
	while true do
		local has_path, closest_pos = pf.HasPosPath(self, self, ...)
		if has_path then
			return closest_pos
		end
		if not task_sleep then
			local pfclass = self:GetProperty("pfclass")
			task_sleep = pathfind[pfclass + 1].task_sleep
		end
		Sleep(task_sleep)
	end
end

if Platform.ps5 then
	g_PopsSyncQueue = {}
	g_PopsSynchronizing = false
end

local s_origPlayFX = PlayFX

function PlayFX(params, actionFXMoment, actor, target, action_pos, action_dir, action_map_id)
	local actionFXClass = params
	if type(params) == "table" then
		actionFXClass = params.actionFXClass
		actionFXMoment = params.actionFXMoment
		actor = params.actor
		target = params.target
		action_pos = params.action_pos
		action_dir = params.action_dir
		action_map_id = params.action_map_id
	end
	
	return s_origPlayFX(actionFXClass, actionFXMoment, actor, target, action_pos, action_dir, action_map_id)
end

function OnMsg.PreSaveMap(map)
	local mapdata = map.mapdata
	if mapdata.IsRandomMap and GetRandomMapGeneratorHolder() then
		mapdata.IsRandomMap = false
		print("Saving a generated map!!! It will not be usable as a blank map for generation anymore!")
	end
	if mapdata.IsRandomMap then
		local gofPermanent = const.gofPermanent
		if map:MapCount("map", "Building", nil, nil, gofPermanent) ~= 0 then
			print("Blank maps cannot have placed buildings!")
		end
		local type_grid = terrain.GetTypeGrid(map)
		local levels = GridLevels(type_grid)
		local size = type_grid:size()
		local type_info = {}
		for level, count in pairs(levels) do
			local texture = TerrainTextures[level]
			assert(texture)
			if texture then
				local perc = MulDivRound(100, count, size * size)
				if perc == 0 then
					StoreErrorSource(texture, string.format("%s has too low percentage %d%% - check for terrain holes!", texture.id, perc))
				else
					type_info[texture.id] = perc
				end
			end
		end
		mapdata.type_info = type_info
		mapdata.terrain_hash = terrain.HashGrids(map)
	end
end

if FirstLoad then
	l_ResaveAllMapsThread = false
end

function ResaveAllBlankMaps()
	if IsValidThread(l_ResaveAllMapsThread) then
		return
	end
	l_ResaveAllMapsThread = CreateRealTimeThread(function()
		print("Resaving maps...")
		local maps = {}
		local valid_files = {"mapdata.lua", "height.grid", "type.grid", "objects.lua"}
		for map, data in pairs(MapData) do
			if data.IsRandomMap then
				maps[map] = true
				local folder = "Maps/" .. map .. "/"
				local err, files = AsyncListFiles(folder)
				for _, file in ipairs(files) do
					local valid
					for _, valid_file in ipairs(valid_files) do
						if string.ends_with(file, valid_file) then
							valid = true
							break
						end
					end
					local filename = string.sub(file, #folder + 1)
					if not valid then
						AsyncFileDelete(file)
					end
				end
			end
		end
		maps = table.keys(maps, true)

		PauseGame(64)
		GedSetUiStatus("ResaveAllBlankMaps", "Resaving All Blank Maps...")
		--SuspendThreadDebugHook("ResaveAllBlankMaps")
		SuspendObjModified("ResaveAllBlankMaps")
		ClearErrorSource()
		table.change(config, "ResaveAllBlankMaps", {
			SilentVME = true,
			SilentVMEStack = true,
			SkipVMEClearOnMapChange = true,
		})
		local starting_errors = #MarkedErrors

		local resave_thread = CurrentThread()
		for _, map in ipairs(maps) do
			local success
			local thread = CreateRealTimeThread(function()
				print("Resaving blank map", map)
				if not config.ResaveAllGameMapsKeepsGameLogic then
					-- avoid starting game stuff that could spawn objects / modify the map
					local mapdata = MapData[map]
					local logic = mapdata.GameLogic
					mapdata.GameLogic = false
					ChangeMap(map)
					mapdata.GameLogic = logic
				else
					ChangeMap(map)
				end
				WaitRenderMode("ui")
				EditorActivate()
				SaveMap("no backup")
				success = true
				Wakeup(resave_thread)
			end)
			while not success and IsValidThread(thread) do
				WaitWakeup(100)
			end
			if not success then
				print("Failed to resave blank map", map)
			end
		end

		table.restore(config, "ResaveAllBlankMaps")
		ResumeObjModified("ResaveAllBlankMaps")
		--ResumeThreadDebugHook("ResaveAllBlankMaps")
		GedSetUiStatus("ResaveAllBlankMaps")
		WaitRenderMode("scene")
		ResumeGame(64)

		l_ResaveAllMapsThread = false
		if not config.SilentVME and #MarkedErrors > starting_errors then
			OpenVMEViewer()
		end

		print("Resaving all blank maps complete.")
	end)
end

local g_Palette_255_RYGBP = false

function GetColorPalette_255_RYGBP()
	if g_Palette_255_RYGBP then
		return g_Palette_255_RYGBP
	end

	g_Palette_255_RYGBP = {}
	
	local palette_sz = 255
	local hue_red = 0
	local hue_purple = 212
	local saturation = 255
	local brightness = 255

	for i = 0, palette_sz do
		local i_normalized_flt = i/1.0/palette_sz
		local hue_range = hue_purple - hue_red
		local hue_curr = hue_red + floatfloor(i_normalized_flt * hue_range)
		local r,g,b = UIL.HSVtoRGB(hue_curr, 255, 255)
		local color = RGB(r,g,b)
		table.insert(g_Palette_255_RYGBP, color)
	end

	return g_Palette_255_RYGBP
end

function GridPixelSet(grid, value, x, y, map_width, map_height, max_value)
	local grid_size = grid:size()
	local gx = MulDivTrunc(x, grid_size, map_width)
	local gy = MulDivTrunc(y, grid_size, map_height)
	grid:set(gx, gy, max_value and Max(value, grid:get(gx, gy)) or value)
end

function GridPixelMax(grid, value, x, y, map_width, map_height)
	GridPixelSet(grid, x, y, value, map_width, map_height, "max value")
end

function DbgDrawShape(shape, world_pos, angle, color)
	local q, r = WorldToHex(world_pos)
	local hex_angle = HexAngleToDirection(angle)
	local radius = const.HexSize
	for _, hex in ipairs(shape) do
		local x, y = HexRotate(hex:x(), hex:y(), hex_angle)
		local pt_q, pt_r = q + x, r + y
		local pos = point(HexToWorld(pt_q, pt_r))
		DbgAddCircle(pos, radius, color)
	end
end

function SavegameFixups.GedUpdateDirtyStatus()
	for thread, src in pairs(ThreadsRegister) do
		if src == "GedUpdateDirtyStatus CommonLua/GedEditedObject.lua(57)" then
			DeleteThread(thread)
		end
	end
	PeriodicRepeatUpdateThreads()
end

Player.GetMapSlot = g_CObjectFuncs.GetMapSlot

function SavegameFixups.AnomalyBreaktroughTechs()
	BreakthroughOrder = table.ifilter(Presets.TechPreset.Breakthroughs, function(_, tech)
		return not UIColony:IsTechDiscovered(tech.id)
	end)
	StableShuffle(BreakthroughOrder, UIColony:CreateResearchRand("ShuffleBreakThroughTech"), 100)
end

function SavegameFixups.NewColonistsIcons()
	local list = UIColony.city_labels.labels.Colonist 
	if not next(list) then
		return
	end
	if string.starts_with(list[1].pin_icon, "UI/Icons/Colonists") then
		for idx, col in ipairs(list) do
			col.infopanel_icon = col.infopanel_icon:gsub( "UI/Icons/Colonists", "UI/IconsRemaster/Colonists" )
			col.pin_icon = col.pin_icon:gsub( "UI/Icons/Colonists", "UI/IconsRemaster/Colonists" )
			if col.ip_specialization_icon then
				col.ip_specialization_icon = col.ip_specialization_icon:gsub( "UI/Icons/Colonists", "UI/IconsRemaster/Colonists" )
			end
			if col.pin_specialization_icon then
				col.pin_specialization_icon = col.pin_specialization_icon:gsub( "UI/Icons/Colonists", "UI/IconsRemaster/Colonists" ) 
			end	
		end
	end
	local list =	g_ApplicantPool
	if not next(list) then
		return
	end
	if string.starts_with(list[1][1].pin_icon, "UI/Icons/Colonists") then
		for idx, data in ipairs(list) do
		local col = data[1]
			col.infopanel_icon = col.infopanel_icon:gsub( "UI/Icons/Colonists", "UI/IconsRemaster/Colonists" )
			col.pin_icon = col.pin_icon:gsub( "UI/Icons/Colonists", "UI/IconsRemaster/Colonists" )
			if col.ip_specialization_icon then
				col.ip_specialization_icon = col.ip_specialization_icon:gsub( "UI/Icons/Colonists", "UI/IconsRemaster/Colonists" )
			end
			if col.pin_specialization_icon then
				col.pin_specialization_icon = col.pin_specialization_icon:gsub( "UI/Icons/Colonists", "UI/IconsRemaster/Colonists" ) 
			end	
		end
	end

end

function SavegameFixups.RemoveOrphanConstructionGroupLeaders()
	for _, map in ipairs(Maps) do
		map:MapForEach("map", "ConstructionGroupLeader", function(o)
			if #o.construction_group == 1 then
				DoneObject(o)
			end
		end)
	end
end

function SavegameFixups.InitStationTrackBusyTracking()
	for _, map in ipairs(Maps) do
		map:MapForEach("map", "Station", function(o)
			o.track_busy = o.track_busy or {}
		end)
	end
end

function SavegameFixups.RebuildTrainRoutes()
	RebuildTrainRoutes()
end

function SavegameFixups.DomeConstructionSites()
	local list = UIColony.city_labels.labels.ConstructionSiteWithHeightSurfaces
	for _, site in ipairs(list) do
		if IsKindOf(g_Classes[site.building_class or false], "Dome") then
			local proxy = GetConstructionProxy(site, "dont add")
			if IsValid(proxy) then
				DoneObject(proxy)
			end
			GetConstructionProxy(site)
		end
	end
end

function SavegameFixups.FixSkew()
	for _, map in ipairs(Maps) do
		map:MapForEach("map", "CObject", function(obj)
			obj:SetSkewX(1000 * obj:GetSkewX() / guim)
			obj:SetSkewY(1000 * obj:GetSkewY() / guim)
		end)
	end
	
end

function SavegameFixups.SuspendedPassEdits()
	for _, map in ipairs(Maps) do
		for reason, _ in pairs(map.SuspendPassEditsReasons) do
			map:ResumePassEdits(reason)
		end
	end
end

DefineClass("ModItemEntity", "ModItem")
DefineClass("ModItemDecalEntity", "ModItem")

DebugFXReplacements = false

function ProjectSpecificFontConversion(textstyle_id, fontName, fontSize)
	local language = GetLanguage()
	if language == "Schinese" then
		fontName = "Noto Sans CJK SC Regular"
	end
	return fontName, fontSize
end

function OnMsg.LoadGame()
	for _, map in ipairs(LoadedMaps) do
		UpdateTerrainStats(map)
	end
end

if FirstLoad then
	__a, __b, __diff = false,false,false
end

function FindSerializeError(serialized_data, original_data)
	local unserialized_data = Unserialize(serialized_data)
	if not compare(original_data, unserialized_data, nil, true) then
		__a = original_data
		__b = unserialized_data
		__diff = {}
		GetDeepDiff(original_data, unserialized_data, __diff)
		
		return #__diff
	end
end

-- NOTE: GameTest fixes
if FirstLoad then
	__SetTimeFactor = SetTimeFactor
	__GetTimeFactor = GetTimeFactor
end

function DbgSyncTestStop()
	DeleteThread(DbgSyncTestThread)
	DbgSyncTestThread = false
	DbgSyncTestHash = false
	DbgSyncTestLog = false
	DbgSyncTestID = false
	DbgSyncTestActive = false
	DbgSyncTestCount = 0
	DbgSyncTestCountMax = -1
	DbgSyncTestSuspend()
	--NetSetUpdateHash()		-- no Libs.Network
end

function Effect:Execute(...)
	return sprocall(self.__exec, self, ...)
end