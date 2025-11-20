----- Lua-defined grids that can be saved in maps
--
-- To add a new grid, call DefineMapGrid:
--  * the grid will be saved in the map folder if 'save_in_map' is true (otherwise, it gets recreated when the map changes)
--  * the OnMapGridChanged message is invoked when the grid is edited via the Map Editor's XMapGridAreaBrush

if FirstLoad then
	MapGridDefs = {}
end

function DefineMapGrid(name, bits, tile_size, patch_size, save_in_map, create_on_demand)
	assert(type(bits) == "number" and type(tile_size) == "number" and tile_size >= 50*guic) -- just a reasonable tile size limit, feel free to lower
	assert(name:ends_with("Grid"))
	MapGridDefs[name] = {
		bits = bits,
		tile_size = tile_size,
		patch_size = patch_size,
		save_in_map = save_in_map,
		create_on_demand = create_on_demand,
	}
end

function DefineMapHexGrid(name, bits, patch_size, save_in_map)
	assert(const.HexWidth)
	MapGridDefs[name] = {
		bits = bits,
		tile_size = const.HexWidth,
		patch_size = patch_size,
		save_in_map = save_in_map,
		hex_grid = true,
	}
end

function DefineMapComputeGrid(name, bits, tile_size, format, save_in_map, create_on_demand)
	assert((bits == 8 or bits == 16 or bits == 32) and type(tile_size) == "number") -- just a reasonable tile size limit, feel free to lower
	assert(name:ends_with("Grid"))
	MapGridDefs[name] = {
		bits = bits,
		tile_size = tile_size,
		save_in_map = save_in_map,
		create_on_demand = create_on_demand,
		compute_grid = format or "U",
	}
end

if Platform.asserts then
function OnMsg.Autorun()
	for name in pairs(MapGridDefs) do
		assert(not table.find(MapVars, name))
	end
end
end


----- Utilities

function MapGridTileSize(name)
	return MapGridDefs[name] and MapGridDefs[name].tile_size
end

function MapGridSize(grid_def, mapdata)
	local map_width = mapdata.Width * const.HeightTileSize
	local map_height = mapdata.Height * const.HeightTileSize
	local tile_size = grid_def.tile_size
	if grid_def.hex_grid then
		local tile_x = tile_size
		local tile_y = MulDivRound(tile_size, const.HexGridVerticalSpacing, const.HexWidth)
		local width  = (map_width + tile_x - 1) / tile_x
		local height = (map_height + tile_y - 1) / tile_y
		return width, height
	end
	return map_width / tile_size, map_height / tile_size
end

function MapGridGetAt(map, name, pos)
	local data = MapGridDefs[name]
	local grid = data and map[name]
	if not IsGrid(grid) or not IsValidPos(pos) then return 0 end
	local tile = data.tile_size or 1
	local x, y = ResolvePosXYZ(pos)
	return grid:get(x / tile, y / tile)
end

function MapGridWorldToStorageBox(map, name, bbox)
	local data = MapGridDefs[name]
	if not bbox then
		return sizebox(0, 0, MapGridSize(data, map.mapdata))
	end
	if data.hex_grid then
		return HexWorldToStore(bbox)
	end
	return bbox / data.tile_size
end


---- Grid saving/loading with map & when loading a savegame

function ConvertMapGrid(name, data, loaded_grid)
	-- Override this in your project if you change the data format of a map grid, and a conversion is needed
	return loaded_grid
end

function ValidateMapGrid(loaded_grid, grid_def, mapdata)
	local bits, patch_size = loaded_grid:bits()
	if bits ~= grid_def.bits then
		return string.format("expected %d-bit grid, found %d-bit grid.", grid_def.bits, bits)
	end
	local width, height = loaded_grid:size()
	local expected_width, expected_height = MapGridSize(grid_def, mapdata)
	if width ~= expected_width or height ~= expected_height then
		return string.format("expected %dx%d grid, found %dx%d grid.", expected_width, expected_height, width, height)
	end
end

function MapGridCreate(map, name, data)
	local width, height = MapGridSize(data, map.mapdata)
	if data.compute_grid then
		return NewComputeGrid(width, height, data.compute_grid, data.bits)
	end
	return NewHierarchicalGrid(width, height, data.patch_size or 1, data.bits) -- patch_size of 1 would produce a non-hierarchical grid
end
	
function MapGridsLoad(map, loading_game)
	if not map then return end
	for name, data in sorted_pairs(MapGridDefs) do
		local grid = map[name]
		if not grid and data.save_in_map then
			local filename = map.folder .. name:lower():gsub("grid", ".grid")
			if io.exists(filename) then
				grid = ConvertMapGrid(name, data, GridReadFile(filename))
				local err = ValidateMapGrid(grid, data, map.mapdata)
				if err then
					GameTestsErrorf("Map grid %s failed to load from the map: %s", name, err)
					grid = false
				end
			end
		end
		if not grid and not loading_game and not data.create_on_demand then
			grid = MapGridCreate(map, name, data)
		end
		rawset(map, name, grid or false)
	end
end

function MapGridGetRef(map, name)
	if not map then return end
	local grid = map[name]
	if not grid then
		local data = MapGridDefs[name]
		if not data or not data.create_on_demand then return end
		grid = MapGridCreate(map, name, data)
		rawset(map, name, grid)
	else
		assert(IsGrid(grid), string.format("Property '%s'(%s) conflicts - it is used for grid operations!", name, tostring(grid)))
	end
	return grid
end

function OnMsg.NewMap(map, mapdata)
	MapGridsLoad(map)
end

function OnMsg.PersistLoad()
	for _, map in ipairs(LoadedMaps) do
		MapGridsLoad(map, "loading_game")
	end
end

function OnMsg.SaveMap(map, folder)
	Msg("PrepareMapGridsForSave", map)
	for name, data in sorted_pairs(MapGridDefs) do
		local grid = map[name]
		local filename = string.format("%s/%s", folder, name:lower():gsub("grid", ".grid"))
		if data.save_in_map and grid and not grid:equals(0) then
			grid:compact()
			GridWriteFile(grid, filename)
			SVNAddFile(filename)
		else
			SVNDeleteFile(filename)
		end
	end
end


----- Engine function overrides

if FirstLoad then
	origGetGridRef = editor.GetGridRef
	origGetGrid = editor.GetGrid
	origGetGridNames = editor.GetGridNames
	origSetGrid = editor.SetGrid
	origGetGridDifferenceBoxes = editor.GetGridDifferenceBoxes
end

function editor.GetGridNames()
	local grids = origGetGridNames()
	for name in sorted_pairs(MapGridDefs) do
		table.insert_unique(grids, name)
	end
	return grids
end

function editor.GetGridRef(map, name)
	if MapGridDefs[name] then
		return map[name]
	end
	return origGetGridRef(map, name)
end

-- TODO: support mask_grid for Lua grids
function editor.GetGrid(map, name, bbox, source_grid, mask_grid, mask_grid_tile_size)
	local grid = MapGridGetRef(map, name)
	if grid then
		grid = source_grid or grid -- allow an alternative source grid to be used
		local bxgrid = MapGridWorldToStorageBox(map, name, bbox)
		local new_grid = grid:new_instance(bxgrid:sizex(), bxgrid:sizey())
		new_grid:copyrect(grid, bxgrid, point20)
		return new_grid
	end
	return origGetGrid(map, name, bbox, source_grid, mask_grid, mask_grid_tile_size)
end

-- TODO: support mask_grid for Lua grids
function editor.SetGrid(map, name, source_grid, bbox, mask_grid, mask_grid_tile_size)
	local grid = MapGridGetRef(map, name)
	if grid then
		local bxgrid = MapGridWorldToStorageBox(map, name, bbox)
		grid:copyrect(source_grid, bxgrid - bxgrid:min(), bxgrid:min())
		DbgInvalidateTerrainOverlay(bbox)
		Msg("OnMapGridChanged", map, name, bbox)
		return
	end
	return origSetGrid(map, name, source_grid, bbox, mask_grid, mask_grid_tile_size)
end

function editor.GetGridDifferenceBoxes(map, name, grid1, grid2, bbox)
	local data = MapGridDefs[name]
	return origGetGridDifferenceBoxes(map, name, grid1, grid2, bbox or empty_box, data and data.tile_size or 0)
end