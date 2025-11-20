if not const.ConnectivitySupported then
	return
end

local function GetCloserToCamera(pt1, pt2)
	return IsCloser(camera.GetEye(), pt1, pt2) and pt1 or pt2
end

function TestConnectivityGetAddress(pos)
	pos = pos or SelectedObj or table.get(Selection, 1) or selo() or GetCloserToCamera(GetCursorPos(), GetTerrainCursor())
	local unit = IsKindOf(pos, "Movable") and pos
	local grid = 0
	if unit then
		grid = table.get(unit:GetPfClassData(), "pass_grid") or 0
	end
	local x, y, z = ResolvePosXYZ(pos)
	local x0, y0, z0 = terrain.SnapToPath(CurrentMap, x, y, z)
	local zt = terrain.GetHeight(CurrentMap, x, y)
	if z then
		if abs(z - zt) <= abs(z - z0) then
			z = nil
		else
			z = z0
		end
	end
	local target = point(x, y, z)
	local address = ConnectivityGameToPatch(CurrentMap, target, grid)
	return address, target, unit
end

function TestConnectivitySpeed(unit, target, pfclass, reverse)
	unit = unit or SelectedObj or table.get(Selection, 1) or selo()
	target = target or GetCloserToCamera(GetCursorPos(), GetTerrainCursor())
	DbgClear()
	
	if not IsValidPos(unit) or not IsValidPos(target) then return end
	
	local map = CurrentMap
	pfclass = pfclass or IsKindOf(unit, "Movable") and unit:GetPfClass() or 0
	
	local unit_pos = map:FindPassable(unit, pfclass)
	local target_pos = map:FindPassable(target, pfclass)
	
	if not IsValidPos(unit_pos) or not IsValidPos(target_pos) then return end
	
	local range, min_range, path_owner, restrict_area_radius, restrict_area
	local GetPreciseTicks = GetPreciseTicks
	local HasPosPath = pf.HasPosPath
	local ConnectivityCheck = ConnectivityCheck
	
	local function Check(unit_pos, target_pos, color)
		ConnectivityClear(map) -- test the uncached connectivity speed, as the cached one is practically zero.
		local stA = GetPreciseTicks(1000000)
		local cdist = ConnectivityCheck(map, unit_pos, target_pos, pfclass)
		local pathA = cdist and true or false
		local timeA = GetPreciseTicks(1000000) - stA
		
		local stB = GetPreciseTicks(1000000)
		local pathB = HasPosPath(map, unit_pos, target_pos, pfclass) or false
		local timeB = GetPreciseTicks(1000000) - stB
		
		print("1 | path:", pathA, "| time:", timeA / 1000.0, " ms | ConnectivityCheck")
		print("2 | path:", pathB, "| time:", timeB / 1000.0, " ms | pf.HasPosPath")
		
		DbgAddPoly(pf.GetPosPath(map, unit_pos, target_pos, pfclass, range) or {}, color, true)
		return cdist
	end
	
	local cdist
	if reverse then
		cdist = Check(target_pos, unit_pos, yellow)
	else
		cdist = Check(unit_pos, target_pos, yellow)
	end
	
	print("Linear dist 2D:", unit_pos:Dist2D(target_pos))
	print("Connectivity dist:", cdist or -1)
	DbgAddSegment(unit_pos, target_pos)
	
end

function TestConnectivityShowPatch(pos)
	hr.DbgAutoClearLimit = Max(20000, hr.DbgAutoClearLimit)
	hr.DbgAutoClearLimitTexts = Max(10000, hr.DbgAutoClearLimitTexts)
	local address, target, obj = TestConnectivityGetAddress(pos)
	local pfclass = 0
	if obj then
		pfclass = obj:GetPfClass()
	end
	print(ValueToStr(ConnectivityPatchInfo(CurrentMap, address, pfclass)))
end

function TestConnectivityRecalcPatch(pos)
	local address = TestConnectivityGetAddress(pos)
	ConnectivityRecalcPatch(CurrentMap, address)
end

function TestConnectivityPerformance(pos, count, pfclass)
	local map = CurrentMap
	local address, pos, obj = TestConnectivityGetAddress(pos)
	local minx, miny, maxx, maxy = map:GetPlayArea():xyxy()
	local seed = GetPosHash(pos)
	local st = GetPreciseTicks(1000000)
	count = count or 100000
	local pts = createtable(count, 0)
	local x, y, z = pos:xyz()
	local FindPassableZ, BraidRandom = terrain.FindPassableZ, BraidRandom
	SuspendThreadDebugHook(1)
	local k = 0
	for i=1,count do
		x, seed = BraidRandom(seed, minx, maxx - 1)
		y, seed = BraidRandom(seed, miny, maxy - 1)
		local z0 = FindPassableZ(map, x, y, z, pfclass)
		if z0 then
			k = k + 1
			pts[k] = point(x, y, z0)
		end
	end
	if k == 0 then return end
	print("Randomize", k, "pts time:", (GetPreciseTicks(1000000) - st) / 1000.0)
	
	local xxhash = xxhash
---[[
	local HasPosPath = pf.HasPosPath
	local hash1, found1 = 0, 0
	local st = GetPreciseTicks(1000000)
	for i=1,k do
		local has_path = HasPosPath(map, pos, pts[i], pfclass) and 1 or 0
		found1 = found1 + has_path
		hash1 = xxhash(hash1, has_path)
	end
	print("[PF] Avg Time:", (GetPreciseTicks(1000000) - st) / (1000.0 * k), "Hash", hash1, "Found", found1, "/", k)
--]]
	local ConnectivityCheck = ConnectivityCheck
	local hash2, found2 = 0, 0
	local st = GetPreciseTicks(1000000)
	for i=1,k do
		local has_path = ConnectivityCheck(map, pos, pts[i], pfclass) and 1 or 0
		found2 = found2 + has_path
		hash2 = xxhash(hash2, has_path)
	end
	print("[CN] Avg Time:", (GetPreciseTicks(1000000) - st) / (1000.0 * k), "Hash", hash2, "Found", found2, "/", k)
	
	print("Connectivity Stats:", ConnectivityStats(map))
	
	ResumeThreadDebugHook(1)
end

function TestConnectivityPath(from, to)
	from = from or SelectedObj
	to = to or GetTerrainCursor()
	local map = ResolveMap(from) or CurrentMap
	ConnectivityClear(map)
	to = map:FindPassable(to)
	DbgClear()
	if ConnectivityCheck(map, from, to) then
		DbgAddSegment(from, to)
	end
	DbgAddPoly(pf.GetPosPath(map, from, to) or {}, green, true)
end
