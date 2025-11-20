if FirstLoad then
	dbg_grid = false
end

function DbgShowTerrainGridImmediate(grid, palette, maskGrid, origin, tileSize, tileOffset, valueMin, valueMax)
	grid = grid or false
	palette = palette or false
	dbg_grid = grid
	if hr.TerrainDebugDraw == nil then
		return
	end
	if not grid then
		if DbgGetTerrainOverlay() == "grid" then
			hr.TerrainDebugDraw = 0
		end
		return
	end
	DbgSetTerrainOverlay("grid", palette, grid, maskGrid, origin, tileSize, tileOffset, valueMin, valueMax)
	hr.TerrainDebugDraw = 1
end

function DbgShowTerrainGrid(grid, palette, maskGrid, origin, tileSize, tileOffset, valueMin, valueMax)
	DelayedCall(CurrentMap, 0, DbgShowTerrainGridImmediate, grid, palette, maskGrid, origin, tileSize, tileOffset, valueMin, valueMax)
end

function DbgToggleTerrainGrid(grid, palette)
	if dbg_grid == grid and hr.TerrainDebugDraw ~= 0 then
		DbgShowTerrainGrid(false)
	else
		DbgShowTerrainGrid(grid, palette)
	end
end

function DbgHideTerrainGrid(grid)
	if dbg_grid == grid then
		DbgShowTerrainGrid(false)
	end
end

----

if FirstLoad then
	DbgInspectObjs = false
	DbgInspectThread = false
	DbgInspecting = false
end

function OnMsg.ChangeMap()
	DbgInspectObjs = false
	DbgInspectThread = false
end

function DbgInspectRasterLine(get_height, pos1, pos0, step, zoffset)
	step = step or guim
	zoffset = zoffset or 0
	if not pos0 then
		return
	end
	local diff = pos1 - pos0
	local dist = diff:Len2D()
	local steps = 1 + (dist + step - 1) / step
	local mincol = SetA(yellow, 200)
	local maxcol = SetA(white, 200)
	local max_diff = 10*guim
	local pts, clrs = {}, {}
	for i=1,steps do
		local pos = pos0 + MulDivRound(pos1 - pos0, i - 1, steps - 1)
		local height = get_height(CurrentMap, pos) + zoffset
		local color = InterpolateRGB(mincol, maxcol, Clamp(height - zoffset - terrain.GetHeight(CurrentMap, pos), 0, max_diff), max_diff)
		local point = pos:SetZ(height)

		pts[#pts+1] = point
		clrs[#clrs+1] = color
	end
	local line = PlacePolyLineProc(CurrentMap, pts, clrs)
	DbgInspectObjs = table.create_add(DbgInspectObjs, line)
end

function DbgInspectRasterArea(get_height, pos, size, step, zoffset)
	pos = pos or GetTerrainCursor()
	size = size or 64*const.HeightTileSize
	step = step or const.HeightTileSize
	get_height = get_height or terrain.GetHeight
	local steps = 1 + (size + step - 1) / step
	size = steps * step
	pos = pos - point(size, size) / 2
	for y = 0,steps do
		DbgInspectRasterLine(get_height, pos + point(0, y*step), pos + point(size, y*step), step, zoffset)
	end
	for x = 0,steps do
		DbgInspectRasterLine(get_height, pos + point(x*step, 0), pos + point(x*step, size), step, zoffset)
	end
end

function DbgInspectHeightToggle(get_height, area_size, raster_step, zoffset)
	if DbgStopInspect() or not CurrentMap then
		return
	end
	DbgInspectThread = CurrentMap:CreateRealTimeThread(function()
		raster_step = raster_step or const.HeightTileSize
		local last_pos
		while true do
			local pos = DbgGetInspectPos()
			if not last_pos or not IsCloser2D(last_pos, pos, raster_step) then
				DoneObjects(DbgInspectObjs)
				DbgInspectObjs = false
				DbgInspectRasterArea(get_height, pos, area_size, raster_step, zoffset)
				last_pos = pos
			end
			Sleep(100)
		end
	end)
end

DefineClass.DbgInspectTerminalTarget = {
	__parents = { "TerminalTarget" },
	left_mouse_click = false,
	right_mouse_click = false,
}

function DbgInspectTerminalTarget:OnMouseButtonDown(pt, button, ...)
	if button == "L" then
		self.left_mouse_click = DbgGetInspectPos()
	elseif button == "R" then
		self.right_mouse_click = DbgGetInspectPos()
	end
	return "continue"
end

function DbgStopInspect()
	if DbgInspecting then
		DbgClear(true)
		DbgInspecting = false
	end
	
	DoneObjects(DbgInspectObjs)
	DbgInspectObjs = false
	
	terminal.RemoveTarget(DbgInspectTerminalTarget)
	DbgInspectTerminalTarget.left_mouse_click = false
	DbgInspectTerminalTarget.right_mouse_click = false

	local thread = DbgInspectThread
	DbgInspectThread = false
	return thread
end

function DbgDoneInspectObject(obj)
	if IsValid(obj) then
		DoneObject(obj)
		table.remove_value(DbgInspectObjs, obj)
	end
end

function DbgGetInspectPos()
	local terrain_pos = GetTerrainCursor()
	local obj, pos
	if hr.RenderMapObjects ~= 0 then
		local ef_all = const.efVisible | const.efCollision
		local eye_pos = camera.GetEye()
		if eye_pos:IsValid() then
			obj, pos = IntersectSegmentWithClosestObj(CurrentMap, eye_pos, terrain_pos, ef_all)
		end
	end
	return pos or terrain_pos:SetInvalidZ()
end

local screan_cleared
function OnMsg.ClearScreen()
	screan_cleared = true
end

function DbgStartInspectPos(callbacks, ...)
	DbgStopInspect()
	local map = CurrentMap
	if not map then
		return
	end
	DbgInspecting = true
	local on_move, on_click, on_cancel
	if type(callbacks) == "table" then
		if callbacks.on_move then
			on_move = callbacks.on_move
			on_click = callbacks.on_click
			on_cancel = callbacks.on_cancel
		else
			on_move = callbacks[1]
			on_click = callbacks[2]
			on_cancel = callbacks[3]
		end
	elseif type(callbacks) == "function" then
		on_move = callbacks
	end
	if type(on_move) ~= "function" and type(on_click) ~= "function" and type(on_cancel) ~= "function" then
		return
	end
	if type(on_click) == "function" or type(on_cancel) == "function" then
		terminal.AddTarget(DbgInspectTerminalTarget)
	end
	DbgInspectThread = map:CreateRealTimeThread(function(...)
		local last_pos, last_click
		local text, dbg_draw, fore_color, back_color, font
		local text_obj, marker_obj, click_seg, click_circle
		local IsPointInBounds = terrain.IsPointInBounds
		local DbgGetInspectPos = DbgGetInspectPos
		local IsValid = IsValid
		local thread = CurrentThread()
		local dbg_draw_used
		local last_eye_pos = camera.GetEye()
		while true do
			local cancel = DbgInspectTerminalTarget.right_mouse_click or DbgInspectThread ~= thread or CurrentMap ~= map
			if cancel then
				if DbgInspectThread and DbgInspectThread ~= thread then
					return
				end
				if on_cancel then
					on_cancel()
				end
				return DbgStopInspect()
			end
			
			local eye_pos = round(camera.GetEye(), guim)
			local eye_pos_round = round(eye_pos, guim)
			local update
			if screan_cleared then
				screan_cleared = false
				update = true
			end
			if last_eye_pos ~= eye_pos_round then
				last_eye_pos = eye_pos_round
				update = true
			end
			
			if on_move then
				local pos = DbgGetInspectPos()
				if last_pos ~= pos then
					last_pos = pos
					update = true
					if not IsPointInBounds(map, pos) then
						text = false
					else
						text, dbg_draw, fore_color, back_color, font = on_move(pos, ...)
					end
				end
			end
			if on_click then
				local pos = DbgInspectTerminalTarget.left_mouse_click 
				if not pos or not IsPointInBounds(map, pos) then
					last_click = nil
				elseif pos ~= last_click then
					last_click = pos
					on_click(pos, ...)
					update = true
				end
			end
			if update then
				if dbg_draw_used then
					DbgClear()
				end
				dbg_draw_used = dbg_draw
				if last_click then
					local pos = ValidateZ(map, last_click)
					if dbg_draw then
						DbgAddCircle(pos, const.HeightTileSize/2, fore_color)
						DbgAddSegment(pos, pos:AddZ(80*guim), fore_color)
					else
						if not IsValid(click_seg) then
							click_seg = PlaceObject("Segment", nil, map)
							DbgInspectObjs = table.create_add(DbgInspectObjs, click_seg)
							click_circle = CreateCircleProcMesh(map, const.HeightTileSize * inv_guim / 2, white)
							DbgInspectObjs = table.create_add(DbgInspectObjs, click_circle)
						end
						pos = ValidateZ(map, pos)
						click_seg:SetPos(pos)
						click_seg:Set(pos, pos:AddZ(80*guim))
						click_circle:SetPos(pos)
					end
				else
					DbgDoneInspectObject(click_seg)
					DbgDoneInspectObject(click_circle)
				end
				if last_pos and text then
					local pos = ValidateZ(map, last_pos):AddZ((guim + last_pos:Dist(eye_pos)) / 15)
					if dbg_draw then
						DbgAddText(text, pos, fore_color, font or "Inconsolata, 18, mono", back_color)
						DbgAddSegment(pos, pos:SetTerrainZ(map), back_color or fore_color)
					else
						if not IsValid(text_obj) then
							text_obj = ProcText:new({TextStyle = "ConsoleLog"}, map)
							DbgInspectObjs = table.create_add(DbgInspectObjs, text_obj)
						end
						if not IsValid(marker_obj) then
							marker_obj = PlaceObject("Segment", nil, map)
							DbgInspectObjs = table.create_add(DbgInspectObjs, marker_obj)
						end
						text_obj:SetText(text, true)
						if IsValid(text_obj) then
							text_obj:SetPos(pos)
							marker_obj:Set(pos, pos:SetTerrainZ(marker_obj))
						end
					end
				else
					DbgDoneInspectObject(text_obj)
					DbgDoneInspectObject(marker_obj)
				end
			end
			WaitNextFrame()
		end
	end, ...)
	return DbgInspectThread
end

----

MapVar("DbgOverlayMode", false)
PersistableMapVars.DbgOverlayMode = false

OverlayFuncs.passability = function()
	DbgSetTerrainOverlay("passability")
	hr.TerrainDebugDraw = 1
	EnablePassability3DVisualization(true)
end

OverlayFuncs.type = function()
	DbgSetTerrainOverlay("type")
	hr.TerrainDebugDraw = 1
	local hr_change = {
		RenderMapObjects = 0,
		RenderClutter = false,
		RenderBillboards = 0,
	}
	local function inspect(pos)
		local idx = terrain.GetTerrainType(CurrentMap, pos)
		local preset = TerrainTextures[idx]
		local back_color = preset and preset.overlay_color or white
		local r, g, b = GetRGB(back_color)
		local fore_color = (r + g + b) / 3 > 128 and black or white
		return string.format(" %3d %16s ", idx, preset and preset.id or "?"), true, fore_color, back_color
	end
	return hr_change, inspect, nil, cyan
end

OverlayFuncs.height = function()
	local tile = const.HeightTileSize
	local grid = tile and editor.GetGridRef(CurrentMap, "height")
	if not grid then return end
	DbgSetTerrainOverlay("height")
	hr.TerrainDebugDraw = 1
	local hr_change = {
		RenderMapObjects = 0,
		RenderClutter = false,
		RenderBillboards = 0,
	}
	local function inspect(pos)
		local height = terrain.GetHeight(CurrentMap, pos)
		local slope = terrain.GetTerrainSlope(CurrentMap, pos)
		local height_simple = grid:get((pos - tile/2) / tile)
		return string.format("% 3.2f m (%d) %3.2f deg ", height * 1.0 / guim, height_simple, slope * 1.0 / 60), true, white, black
	end
	return hr_change, inspect, nil, orange
end

OverlayFuncs.grass_density = function()
	local tile = const.GrassTileSize
	local grid = tile and editor.GetGridRef(CurrentMap, "grass")
	if not grid then return end
	DbgSetTerrainOverlay("grass")
	hr.TerrainDebugDraw = 1
	local hr_change = {
		RenderMapObjects = 0,
		RenderBillboards = 0,
	}
	local function inspect(pos)
		local grass = terrain.GetGrassDensity(CurrentMap, pos)
		local grass_simple = grid:get(pos / tile)
		return string.format(" %d (%d) ", grass, grass_simple), true, white, black
	end
	return hr_change, inspect, nil, green
end

OverlayFuncs.grass = OverlayFuncs.grass_density

function OnMsg.DoneMap(map)
	DbgShowOverlay(false, map)
end

function DbgToggleOverlay(mode, map)
	map = map or CurrentMap
	if map.DbgOverlayMode == mode then
		mode = false
	end
	return DbgShowOverlay(mode, map)
end

function DbgCloseOverlay(mode, map)
	map = map or CurrentMap
	if map.DbgOverlayMode == mode then
		return DbgShowOverlay(false, map)
	end
end

function DbgShowOverlay(mode, map)
	map = map or CurrentMap
	
	hr.TerrainDebugDraw = 0
	EnablePassability3DVisualization(false)
	if table.changed(hr, "DbgOverlay") then
		table.restore(hr, "DbgOverlay")
	end
	
	DbgStopInspect()
	map.DbgOverlayMode = mode
	Msg("DbgOverlayChange", mode, map.DbgOverlayMode)
	CloseLegendDialog()
	local func = OverlayFuncs[mode]
	if not func then return end
	CreateRealTimeThread(function()
		local hr_change, inspect, destructor, legend_color = func()
		if hr_change then
			table.change(hr, "DbgOverlay", hr_change)
		end
		if inspect then
			DbgStartInspectPos(inspect)
		end
		if destructor then
			WaitMsg("DbgOverlayChange")
			destructor()
		end
		OpenLegendDialog{mode}
	end)
end

function DbgUpdateOverlay(mode, map)
	mode = mode or map.DbgOverlayMode
	if not mode or map.DbgOverlayMode ~= mode then
		return
	end
	DbgShowOverlay(mode, map)
end

----
