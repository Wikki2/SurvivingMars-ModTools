function GetRandomPassable(map)
	local pfClass = 0
	local city = map and map.City or MainCity
	local seed = city:Random()
	return map:GetRandomPassablePoint(seed)
end

function GetRandomPassableAwayFromBuilding(map)
	local pfClass = 0
	local seed = map.City:Random()
	local city = map and map.City or MainCity
	local object_hex_grid = GetObjectHexGrid(city)
	local buildable_grid = GetBuildableGrid(city)
	local filter = function(x, y)
		return buildable_grid:IsBuildableZone(x, y) and not IsPointNearBuilding(object_hex_grid, x, y)
	end
	return map:GetRandomPassablePoint(seed, pfClass, filter)
end

local UnbuildableZ = buildUnbuildableZ()
function FindBuildableAround(object_hex_grid, buildable_grid, x, y, ...)
	local q, r = WorldToHex(x, y)
	local bq, br, depth = HexGridFindBuildable(q, r, object_hex_grid, buildable_grid.z_grid, UnbuildableZ, ...)
	if not bq then return end
	local x, y = HexToWorld(bq, br)
	return x, y, depth
end

function FindBuildableAreaAround(object_hex_grid, buildable_grid, position, angle, shape)
	local original_z = false

	local shape_pos_filter = function(x, y)
		local z = buildable_grid:GetZ(x, y)
		original_z = original_z or z
		if z == UnbuildableZ or z ~= original_z then
			return false
		end

		local blds = object_hex_grid and object_hex_grid:GetBuildObstructions(x, y) or empty_table
		if #blds > 0 then 
			return false
		end
		
		return true
	end

	local filter = function(q, r)
		local pos = point(HexToWorld(q, r))
		local validated = ValidateEachShapeHexPos(shape, pos, angle, shape_pos_filter)
		return validated ~= true
	end

	local q, r = WorldToHex(position)
	local bq, br, depth = HexGridFindBuildable(q, r, object_hex_grid, buildable_grid.z_grid, UnbuildableZ, filter)
	if not bq then return end
	local x, y = HexToWorld(bq, br)
	return x, y, depth
end

function IsInMapPlayableArea(map, x, y)
	if not x then
		return
	elseif not y then
		x, y = x:xy()
	end

	local width, height = map.Width, map.Height
	local mapdata = map.mapdata
	local border = mapdata.PassBorder or 0
	local within_xy = x >= border and x < width - border and y >= border and y < height - border

	if within_xy then
		local range = mapdata.playable_height_range
		if range and range.from < range.to then
			local z = map:GetHeight(x, y)
			return z >= range.from * guim and z <= range.to * guim
		else
			return true
		end
	else
		return false
	end
end

local function IsTerrainFlatForPlacement_NoGather(buildable_grid, shape, pos, angle)
	assert(buildable_grid)
	local original_z = false

	local shape_pos_filter = function(x, y)
		local z = buildable_grid:GetZ(x, y)
		original_z = original_z or z
		if z == UnbuildableZ or z ~= original_z then
			return false
		end
		return true
	end

	return ValidateEachShapeHexPos(shape, pos, angle, shape_pos_filter)
end

local function IsTerrainFlatForPlacement_GatherInvalid(buildable_grid, shape, pos, angle, gather_invalid)
	assert(buildable_grid)
	local unbuildable_z = false
	local used_z = {}
	local most_used_z_count, most_used_z = 0

	local shape_pos_filter = function(x, y, preprocess)
		local z = buildable_grid:GetZ(x, y)
		if z == UnbuildableZ then
			unbuildable_z = true
		else
			if preprocess then
				used_z[z] = (used_z[z] or 0) + 1
				if used_z[z] > most_used_z_count then
					most_used_z_count = used_z[z]
					most_used_z = z
				end
			end
		end

		return not (z == UnbuildableZ or z ~= most_used_z)
	end

	local is_valid = ValidateEachShapeHexPos(shape, pos, angle, shape_pos_filter, gather_invalid)
	
	return is_valid, most_used_z, unbuildable_z
end

function IsTerrainFlatForPlacement(buildable_grid, shape, pos, angle, gather_invalid)
	if gather_invalid then
		return IsTerrainFlatForPlacement_GatherInvalid(buildable_grid, shape, pos, angle, gather_invalid)
	else
		return IsTerrainFlatForPlacement_NoGather(buildable_grid, shape, pos, angle)
	end
end

function GetPlayableAreaNearby(map, position, max_radius, min_radius, filter)
	local mapdata = map.mapdata
	local range = map.playable_height_range
	filter = filter or return_true

	local _filter = function(x, y)
		local range = mapdata.playable_height_range
		if range and range.from < range.to then
			local z = map:GetHeight(x, y)
			return z >= range.from * guim and z <= range.to * guim and filter(x, y)
		else
			return filter(x, y)
		end
	end

	return map:GetPassablePointNearby(position, 0, max_radius or 0, min_radius or 0, _filter)
end

function GetRandomPassableAroundOnMap(map, center, max_radius, min_radius, random, filter, ...)
	local pfClass = 0
	max_radius = max_radius or Max(map:GetMapSize()) / 2
	min_radius = min_radius or 0
	random = random or SessionRandom
	local seed = random:Random()
	return map:GetRandomPassablePoint(center, max_radius, min_radius, seed, pfClass, filter, ...)
end

function GetRandomPassableAround(center, max_radius, min_radius, random, filter, ...)
	local map = IsPoint(center) and MainMap or center:GetMap()
	return GetRandomPassableAroundOnMap(map, center, max_radius, min_radius, random, filter, ...)
end

--------------------------------------------

MapVar("PathCache", {})
PersistableMapVars.PathCache = false

function PathLenCacheValidate(map)
	local path_cache = map.PathCache
	if path_cache then
		local pass_id = map.PassVersion
		path_cache.pass_id = pass_id
	end
end

function PathLenCached(map, pt1, pt2, pfclass, max_radius)
	if lessthan(pt1, pt2) then
		pt1, pt2 = pt2, pt1
	end

	local dist
	local key = xxhash64(pt1, pt2, pfclass)
	local pass_id = map.PassVersion
	local path_cache = map.PathCache

	if not path_cache or path_cache.pass_id ~= pass_id then
		if path_cache then
			-- print("reset pass_id", pass_id, "hits", path_cache.hits, "misses", table.count(path_cache.lengths or empty_table))
		end
		path_cache = {
			pass_id = pass_id,
			lengths = {},
			hits = 0,
		}
		map.PathCache = path_cache
	else
		dist = path_cache.lengths and path_cache.lengths[key]
	end

	if dist == nil then
		local has_path, len = pf.PosPathLen(map, pt1, pt2, pfclass, max_radius)
		dist = has_path and len or false
		path_cache.lengths = path_cache.lengths or {}
		path_cache.lengths[key] = dist
	else
		path_cache.hits = (path_cache.hits or 0) + 1
	end

	return not not dist, dist or 0
end
