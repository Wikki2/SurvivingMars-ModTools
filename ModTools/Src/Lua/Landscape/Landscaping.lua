local debug = Platform.debug

DefineClass.LandscapingVisuals = {
	__parents = { "PersistedRenderVars" },
	RetrieveDefaults = true,
	group = "LandscapingVisualsRenderVars",

	properties = {
		{ hr = "LandscapeColorBaseNormal", id = "LandscapeColorBaseNormal", category = "Base Colors", name = "Normal", editor = "color" },
		{ hr = "LandscapeColorBaseInvalid", id = "LandscapeColorBaseInvalid", category = "Base Colors", name = "Invalid", editor = "color" },
		{ hr = "LandscapeColorBaseCurrent", id = "LandscapeColorBaseCurrent", category = "Base Colors", name = "Current", editor = "color" },
		
		{ hr = "LandscapeColorAccentNormal", id = "LandscapeColorAccentNormal", category = "Accent Colors", name = "Normal", editor = "color" },
		{ hr = "LandscapeColorAccentInvalid", id = "LandscapeColorAccentInvalid", category = "Accent Colors", name = "Invalid", editor = "color" },
		{ hr = "LandscapeColorAccentCurrent", id = "LandscapeColorAccentCurrent", category = "Accent Colors", name = "Current", editor = "color" },
    },	
}

GameVar("LandscapeLastMark", 0)
GameVar("LandscapeMark", 0)
GameVar("Landscapes", {})

MapVar("landscape_grid", function(map)
	return HasGameLogic(map) and ResetLandscapeGrid(map) or false
end)

function GetLandscapeGrid(obj)
	return obj:GetMap().landscape_grid
end

local UnbuildableZ = buildUnbuildableZ()

function ResetLandscapeGrid(map)
	local landscape_grid = map.landscape_grid
	
	if not map.mapdata.GameLogic then return end

	map.buildable.GetZ = function(self, q, r)
		if Landscape_Check(landscape_grid, q, r, true) then
			return UnbuildableZ
		end
		return BuildableGrid.GetZ(self, q, r)
	end

	if map.hex_width == 0 or map.hex_height == 0 then
		return
	end
	if not Landscape_IsLandscapeGrid(landscape_grid) then
		local grid = NewGrid(map.hex_width, map.hex_height, 32, 0)
		if landscape_grid then
			grid:copy(landscape_grid)
		end
		landscape_grid = grid
	end
	if map == CurrentMap then
		Landscape_SetGrid(landscape_grid)
		UpdateRenderLandscape()
	end
	return landscape_grid
end

function UpdateRenderLandscape()
	local landscape_found = false
	for mark, landscape in pairs(Landscapes) do
		if landscape and landscape.map == CurrentMap then
			landscape_found = true
			break
		end
	end
	hr.RenderLandscape = landscape_found and 1 or 0
end

function OnMsg.CurrentMapChange(map_slot, map)
	hr.RenderLandscape = 0
	Landscape_SetGrid(false)
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	if map and map.landscape_grid then
		Landscape_SetGrid(map.landscape_grid)
		UpdateRenderLandscape()
	end
end

function OnMsg.PostLoadGame()
	for _, map in ipairs(LoadedMaps) do
		ResetLandscapeGrid(map)
	end
end

function OnMsg.OnPassabilityChanged(rbox, map)
	if Landscapes and map.landscape_grid then
		Landscape_BlockPass(Landscapes, map.landscape_grid, rbox)
	end
end

function LandscapeMarkBuildable(map, pt)
	local buildable = map.buildable
	return BuildableGrid.GetZ(buildable, WorldToHex(pt)) ~= UnbuildableZ
end

function GetLandscapedTextureType(map)
	if map.mapdata.Environment == "Asteroid" then
		return "Asteroid_Gravel_01"
	end
	return "DomeDemolish"
end

function LandscapeMarkStart(map, pt)
	local landscape = Landscapes[LandscapeMark]
	if not landscape then
		local mark0 = LandscapeLastMark
		local mark = mark0 + 1
		while Landscapes[mark] do
			mark = mark + 1
			if mark == const.LandscapeMaxId then
				mark = 1
			end
			assert(mark ~= mark0)
			if mark == mark0 then
				return
			end
		end
		LandscapeMark = mark
		LandscapeLastMark = mark
		landscape = {
			hexes = 0,
			primes = 0,
			mark = mark,
			accum = 0,
			bbox = box(),
			pass_bbox = false,
			apply_block_pass = false,
			volume = 0,
			material = 0,
			hex_radius = 0,
			volume_delta = 0,
			changed = false,
			collision_objs = setmetatable({}, weak_keys_meta),
			offset_objs = setmetatable({}, weak_keys_meta),
			site = false,
			texture_type = GetLandscapedTextureType(map),
			texture_cover = 75,
			grid = map.landscape_grid,
			map = map,
			start = false,
			finish = false,
		}
		Landscapes[mark] = landscape
		hr.LandscapeCurrentMark = mark
		UpdateRenderLandscape()
	end
	landscape.height = map:GetHeight(pt)
	landscape.start = pt
	return landscape
end

function LandscapeMarkCancel()
	local landscape = Landscapes[LandscapeMark]
	if not landscape then
		return
	end
	local invalidate_grid = landscape.map == CurrentMap
	local count, primes, bbox = Landscape_MarkErase(LandscapeMark, landscape.bbox, landscape.grid, true, invalidate_grid)
	landscape.bbox = bbox
	landscape.primes = primes
	return count
end

function LandscapeMarkSmooth(test, obstruct_handles, obstruct_marks, handle_filter, ...)
	local landscape = Landscapes[LandscapeMark]
	if not landscape or landscape.primes == 0 then
		return 0
	end
	test = test or false
	local success, hexes, bbox = Landscape_MarkSmooth(landscape, landscape.grid, landscape.map.object_hex_grid, test, obstruct_handles, obstruct_marks, handle_filter, ...)
	landscape.bbox = Extend(landscape.bbox, bbox)
	landscape.hexes = hexes
	
	local volume, material = Landscape_GetVolume(landscape, landscape.grid, const.Terraforming.WasteRockPerHexCube)
	landscape.volume = volume
	landscape.material = material
	
	return success
end

function LandscapeMarkEnd(pos)
	local landscape = Landscapes[LandscapeMark]
	landscape.finish = pos
	LandscapeMark = 0
	hr.LandscapeCurrentMark = 0
end

local ClearCachedZ = CObject.ClearCachedZ
local GetVisualPosXYZ = CObject.GetVisualPosXYZ
local IsValidZ = CObject.IsValidZ
local SetPos = CObject.SetPos
local SetPosAndNormalOrientation = CObject.SetPosAndNormalOrientation
local efVisible = const.efVisible
local efCollision = const.efCollision
local ClearEnumFlags = CObject.ClearEnumFlags
local SetEnumFlags = CObject.SetEnumFlags
local GetEnumFlags = CObject.GetEnumFlags
local IsKindOf = IsKindOf
local IsValid = IsValid

local function AdjustObjZ(obj, offsets)
	local collision = GetEnumFlags(obj, efCollision) ~= 0
	assert(not collision or GetEnumFlags(obj, efVisible) == 0)
	if IsValidZ(obj) then
		local dz = offsets[obj] or 0
		local x, y = GetVisualPosXYZ(obj)
		SetPos(obj, x, y, obj:GetMap():GetHeight(x, y) + dz)
	else
		ClearCachedZ(obj)
	end
	if collision then
		SetPosAndNormalOrientation(obj)
	end
end

local function CollectOffsets(obj, offsets)
	if not IsValidZ(obj) then
		return
	end
	if IsKindOf(obj, "Deposit") then
		offsets[obj] = 10
		return
	end
	local x, y, z = GetVisualPosXYZ(obj)
	local dz = z - obj:GetMap():GetHeight(x, y)
	if dz ~= 0 then
		offsets[obj] = dz
	end
end

local foreach_params_collision = {
	collections = true,
	enum_flags = const.efCollision + const.efVisible,
	reject = { "Unit", },
}

local function CollectObjs(obj, objs)
	objs[obj] = true
end

function LandscapeProgressInit(landscape)
	 -- first call of Landscape_Progress will init skip hexes
	local bbox = Landscape_Progress(landscape, landscape.grid)
	landscape.pass_bbox = bbox:grow(const.GridSpacing)
	return landscape.pass_bbox
end

function LandscapeProgressStep(landscape, forced)
	local remaining = landscape.volume - landscape.accum
	local volume_delta = Min(landscape.volume_delta, remaining)
	if volume_delta == 0 then
		return
	end
	local min_delta = Min(remaining, landscape.volume / 100)
	--print(volume_delta, "/", min_delta, "|",  landscape.accum, "/", landscape.volume)
	if not forced and volume_delta < min_delta then
		-- skip progress for small volume deltas and wait to accum
		return
	end
	if not landscape.changed then
		Landscape_ForEachObject(landscape, landscape.grid, foreach_params_default, CollectOffsets, landscape.offset_objs)
	end
	local changed = Landscape_Progress(landscape, landscape.grid, volume_delta)
	if not changed or changed:IsEmpty() then
		return
	end
	local collected = Landscape_ForEachObject(landscape, landscape.grid, foreach_params_collision, CollectObjs, landscape.collision_objs)
	if collected > 0 or not landscape.changed then
		landscape.changed = landscape.changed or changed
		local map = landscape.map
		map:SuspendPassEdits(landscape)
		for obj in pairs(landscape.collision_objs) do
			if IsValid(obj) then
				ClearEnumFlags(obj, efVisible)
			end
		end
		if not landscape.pass_bbox then
			landscape.pass_bbox = changed:grow(const.GridSpacing)
			if landscape.apply_block_pass then
				landscape.map:RebuildPassability(landscape.pass_bbox)
			end
		end
		map:ResumePassEdits(landscape)
	end
	landscape.volume_delta = 0
	landscape.accum = Min(landscape.accum + volume_delta, landscape.volume)
	Landscape_ForEachObject(landscape, landscape.grid, foreach_params_default, AdjustObjZ, landscape.offset_objs)
	landscape.map.FlightCache:OnHeightChanged()
	return true
end

function LandscapeDamageSoil(map, mark)
end

function LandscapeIsFinishBiggerSize(landscape)
	local map = landscape.map
	local z_grid = landscape.map.buildable.z_grid
	-- TODO: implemented levels() for regular grid - we have it for ComputeGrid only
	local width, height = z_grid:size()
	local size = {}
	for y = 0, height - 1 do
		for x = 0, width - 1 do
			local z = z_grid:get(x, y)
			size[z] = (size[z] or 0) + 1
		end
	end

	-- NOTE:	we can't use GetBuildableZ() or map.buildable:GetZ()
	--			ResetLandscapeGrid(map) overrides map.Buildable.GetZ to return UnbuildableZ for landscapes
	local build_z_start = BuildableGrid.GetZ(map.buildable, WorldToHex(landscape.start))
	local build_z_finish = BuildableGrid.GetZ(map.buildable, WorldToHex(landscape.finish))
	
	return size[build_z_finish] > size[build_z_start]
end

function LandscapeFixBuildable(landscape)
	local map = landscape.map
	Landscape_FixBuildable(landscape, landscape.grid, map.buildable.z_grid, UnbuildableZ, guim / 3)
	map.City:UpdateBuildableRatio(HexStoreToWorld(landscape.bbox, const.GridSpacing))
	BumpDroneUnreachablesVersion()
end

local function LandscapeDelete(landscape)
	local mark = landscape.mark
	
	local map = landscape.map
	if landscape.changed or landscape.pass_bbox then
		map:SuspendPassEdits(landscape)
	end
	
	if landscape.changed then
		for obj in pairs(landscape.collision_objs) do
			if IsValid(obj) then
				SetEnumFlags(obj, efVisible)
			end
		end
		LandscapeDamageSoil(landscape.map, mark)
		LandscapeFixBuildable(landscape)
		
		if debug then
			local invalidate = hr.TerrainDebugDraw == 1 and DbgLastBuildableColors
			DbgLastBuildableGrid = false
			if invalidate then
				DbgToggleBuildableGrid()
			end
		end
	end
	
	Landscapes[mark] = nil
	UpdateRenderLandscape()
	
	local invalidate_grid = landscape.map == CurrentMap
	Landscape_MarkErase(mark, landscape.bbox, landscape.grid, false, invalidate_grid)
	
	if landscape.pass_bbox then
		landscape.map:RebuildPassability(landscape.pass_bbox)
	end

	if landscape.changed or landscape.pass_bbox then
		map:ResumePassEdits(landscape)
	end
end

function LandscapeProgress(mark, volume_delta, volume_max)
	local landscape = Landscapes[mark]
	if not landscape then
		return
	end
	if volume_delta then
		if volume_max then
			volume_delta = MulDivRound(landscape.volume, volume_delta, volume_max)
		end
		landscape.volume_delta = landscape.volume_delta + volume_delta
	end
	LandscapeProgressStep(landscape)
end

function LandscapeCheck(landscape_grid, ...)
	return Landscape_Check(landscape_grid, ...)
end

function LandscapeFinish(mark)
	local landscape = Landscapes[mark]
	if not landscape then
		return
	end
	LandscapeProgressStep(landscape, true)
	LandscapeChangeTerrain(mark)
	LandscapeDelete(landscape)
end

----

foreach_params_default = {
	reject = { "FlyingObject", "AsteroidSkirt" },
}

local foreach_params_decals = {
	enum_flags = const.efBakedTerrainDecal,
	reject = { "ToxicPoolDecal", "GeyserObject", },
}
local remove_classes = { "WasteRockObstructor", "Deposition", }
local except_classes = { "BaseBuilding", "Unit", "GridObject", "Destlock", "FlyingObject", }
local foreach_params_no_surf = {
	accept = remove_classes,
	reject = except_classes,
}
local foreach_params_surf = {
	collections = true,
	enum_flags = const.efCollision,
	surfaces = EntitySurfaces.Collision,
	reject = except_classes,
}

function LandscapeForEachObstructor(mark, callback, ...)
	local landscape = Landscapes[mark]
	if not landscape then
		return
	end

	local map = landscape.map
	map:SuspendPassEdits("LandscapeForEachObstructor")
	Landscape_ForEachObject(landscape, landscape.grid, foreach_params_decals, callback, ...)
	Landscape_ForEachObject(landscape, landscape.grid, foreach_params_no_surf, callback, ...)
	Landscape_ForEachObject(landscape, landscape.grid, foreach_params_surf, callback, ...)
	map:ResumePassEdits("LandscapeForEachObstructor")
end

local foreach_params_stock = {
	accept = { "ResourceStockpileBase", },
	reject = { "Unit", },
}

function LandscapeForEachStockpile(mark, callback, ...)
	local landscape = Landscapes[mark]
	if not landscape then
		return
	end
	
	local passed = {}
	local function filter_parent(o, ...)
		if IsValid(o) and not passed[o] and o:GetParent() == nil and IsKindOf(o, "DoesNotObstructConstruction") then
			passed[o] = true
			callback(o, ...)
		end
	end
	Landscape_ForEachObject(landscape, landscape.grid, foreach_params_stock, filter_parent, ...)
end

local foreach_params_unit = {
	accept = { "Unit", },
}
function LandscapeForEachUnit(mark, callback, ...)
	local landscape = Landscapes[mark]
	if not landscape then
		return
	end
	
	local passed = {}
	local function filter_embark(o, ...)
		if IsValid(o) and not passed[o] and o.command ~= "Embark" then
			passed[o] = true
			callback(o, ...)
		end
	end
	Landscape_ForEachObject(landscape, landscape.grid, foreach_params_unit, callback, ...)
end

local exclude_terrains = { "Regolith", "Regolith_02", "Spider" }

function LandscapeChangeTerrain(mark, perc)
	local landscape = Landscapes[mark]
	if not landscape or (not perc and landscape.accum == 0 and not landscape.completed) or not landscape.texture_type then
		return
	end
	perc = perc or nil
	local noise_max, noise_grid
	local noise_obj = NoisePresets[landscape.texture_pattern]
	if noise_obj then
		noise_max = noise_obj.Max
		noise_grid = noise_obj:GetNoise(xxhash(landscape.bbox), NewComputeGrid(256, 256, "F"))
	end
	local inv = Landscape_SetTerrainType(landscape, landscape.grid, exclude_terrains, noise_max, noise_grid, perc)
	if noise_grid then
		noise_grid:free()
	end
	landscape.map:InvalidateType(inv)
	return inv
end

----

function LandscapeForEachHex(map, param, callback, ...)
	local mark, bbox, landscape_grid
	if IsBox(param) then
		-- enum any landscape in a specific region
		bbox = HexWorldToStore(param)
		mark = -1
		landscape_grid = map.landscape_grid
	else
		local landscape = Landscapes[param] or param
		if not landscape then
			return
		end
		assert(landscape.map == map) -- If these are different we're trying to do something weird
		
		-- enum a specific landscape in its region
		mark = landscape.mark
		bbox = landscape.bbox
		landscape_grid = landscape.grid
	end
	return Landscape_ForEachHex(mark, bbox, landscape_grid, callback, ...)
end