-- debug functions only

function dp()
	local pt = GetTerrainCursor()
	local q, r = WorldToHex(pt:x(), pt:y())
	local object_hex_grid = GetActiveObjectHexGrid()
	local obj = HexGetBuilding(object_hex_grid, q, r)
	local pipe = HexGetPipe(object_hex_grid, q, r)
	ptprintf({pos = point(HexToWorld(q, r))}, 
	"%d %d %s %s", q, r, IsKindOf(obj, "Building") and obj.class, pipe and "pipe" or "")
end

function pe()
	local pt = GetTerrainCursor()
	local supply_connection_grid = CurrentMap.supply_connection_grid
	local v = HexGridGet(supply_connection_grid.electricity, point(WorldToHex(pt:x(), pt:y())))
	local s = ""
	for i = 0, 7 do
		s = (band(v, shift(1, i)) ~= 0 and "1" or "0") .. s
	end
	s = "-" .. s
	for i = 8, 15 do
		s = (band(v, shift(1, i)) ~= 0 and "1" or "0") .. s
	end
	print(s)
end

function pw()
	local pt = GetTerrainCursor()
	local supply_connection_grid = CurrentMap.supply_connection_grid
	local v = HexGridGet(supply_connection_grid.water, point(WorldToHex(pt:x(), pt:y())))
	local s = ""
	for i = 0, 5 do
		s = (band(v, shift(1, i)) ~= 0 and "1" or "0") .. s
	end
	s = "-" .. s
	for i = 8, 15 do
		s = (band(v, shift(1, i)) ~= 0 and "1" or "0") .. s
	end
	print(s)
end

function pb(shape_method)
	local pt = GetTerrainCursor()
	local obj = HexGetBuilding(GetActiveObjectHexGrid(), WorldToHex(pt))
	shape_method = shape_method or "GetShapePoints"
	if obj then
		local q, r = WorldToHex(obj)
		local dir = HexAngleToDirection(obj)
		local shape = obj[shape_method](obj)
		for _, pt in ipairs(shape) do
			local q1, r1 = HexRotate(pt:x(), pt:y(), dir)
			ptprintf({pos = point(HexToWorld(q + q1, r + r1))}, "%d", _)
		end
	end
end

function hgo()
	local q, r = WorldToHex(GetTerrainCursor())
	return GetActiveObjectHexGrid():GetObject(q, r)
end