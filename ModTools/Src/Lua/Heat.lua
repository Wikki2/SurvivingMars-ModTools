local map_border = const.HeatGridBorder
local grid_tile = const.HeatGridTileSize
local max_heat = const.MaxHeat
local heat_step_percent = 1
local heat_step_min = 1
local Heat_Get = Heat_Get

MapVar("heat_grid", function(map)
	if HasGameLogic(map) and GetEnvironment(map) == "Surface" then 
		return HeatGrid:new(map)
	else
		return false
	end
end)


DefineClass.HeatGrid = {
	__parents = {},
	map = false,
	map_width = -1,
	map_height = -1,
	grid = false,
	grid_target = false,
	heat_changed = false,
	heaters = {},
	lerp_grid_thread = false,
}

function HeatGrid.new(class, map)
	local self = setmetatable({}, class)
	self.map = map
	self.map_width = map.Width
	self.map_height = map.Height
	local width = map.Width - 2 * map_border
	local height = map.Height - 2 * map_border
	assert(width ~= 0 and height ~= 0)
	local grid_width = width / grid_tile + ((width % grid_tile) == 0 and 0 or 1)
	local grid_height = height / grid_tile + ((height % grid_tile) == 0 and 0 or 1)

	self.grid = NewComputeGrid(grid_width, grid_height, "u", 8, max_heat)
	self.grid_target = NewComputeGrid(grid_width, grid_height, "s", 16, max_heat)
	self.heat_changed = false
	self.heaters = {}

	return self
end

function HeatGrid:delete(...)
	TemperatureVisualization.SetHeatGrid(nil)
end

function HeatGrid:GetHeatAtXY(x, y)
	return Heat_Get(x, y, self.grid, map_border, grid_tile)
end

function HeatGrid:GetHeatAt(obj)
	return Heat_Get(obj, self.grid, map_border, grid_tile)
end

function HeatGrid:GetAverageHeatIn(area)
	return Heat_Average(area, self.grid, self.map_width, self.map_height, map_border, grid_tile)
end

function HeatGrid:GetAverageHeatShape(shape, obj)
	return Heat_AverageInShape(shape, obj, self.grid, map_border, grid_tile)
end

function HeatGrid:ApplyHeatForm(heater, heat, center_x, center_y, radius, border, progress)
	radius = radius or 0
	border = border or 0
	progress = progress or -1
	return heater:ApplyForm(self.grid_target, heat, center_x, center_y, radius - border / 2, border, self.map_width, self.map_height, map_border, grid_tile, progress)
end

function HeatGrid:ApplyHeaters(static)
	for heater, info in pairs(self.heaters) do
		if static and heater.is_static or not static and not heater.is_static then
			local heat, center_x, center_y, radius, border = table.unpack(info)
			local progress = self:ApplyHeatForm(heater, -heat, center_x, center_y, radius, border)
			info[6] = progress
		end
	end
end

function HeatGrid:FixHeatValues()
	for heater, info in pairs(self.heaters) do
		assert(heater.heat == GetClassValue(heater, "heat"))
		info[1] = -heater.heat
	end
end

function HeatGrid:WaitLerpFinish()
	while self.grid and self.grid_target do
		local game_speed = IsPaused() and 0 or GetTimeFactor()
		if game_speed == 0 then
			WaitMsg("MarsResume", 200)
		else
			local err, changed = AsyncLerpHeatGrid(self.grid, self.grid_target, heat_step_percent, heat_step_min)
			if err or not changed then
				if err then
					print("LerpHeatGrid error: ", err)
				end
				break
			end
			if self == CurrentMap.heat_grid then
				TemperatureVisualization.Invalidate()
			end
			Sleep(200 * (1000 / game_speed))
		end
	end
	SetFrostStrength(self.map, "LerpHeatGrid", 0)
end

function HeatGrid:OnHeatGridChanged()
	if IsValidThread(self.lerp_grid_thread) then
		return
	end
	SetFrostStrength(self.map, "LerpHeatGrid", GetSceneParam("FrostStrength"))
	self.lerp_grid_thread = self.map:CreateRealTimeThread(function() self:WaitLerpFinish() end)
end

function OnMsg.GenerateRandomMapsFinishing(params)
	if params and params.suppress_game_logic then
		return
	end
	for _, generated_map in ipairs(GeneratedMaps) do
		if generated_map.heat_grid then
			local heat_grid = generated_map.heat_grid
			heat_grid:FixHeatValues()
			heat_grid:ApplyHeaters(true)
			Msg("ApplyHeaters", heat_grid)
			heat_grid:ApplyHeaters(false)
			
			AsyncLerpHeatGrid(heat_grid.grid, heat_grid.grid_target, 100)
		end
	end
	TemperatureVisualization.Invalidate()
end

AppendClass.FrostDef = {
	properties = {
		{ id = "HeatPreview", editor = "grid", default = false, interpolation = "nearest", frame = 1, min = 128, max = 512, dont_save = true, read_only = true, no_validate = true },
		{ id = "TargetPreview", editor = "grid", default = false, interpolation = "nearest", frame = 1, min = 128, max = 512, dont_save = true, read_only = true, no_validate = true },
	},
	
	GetHeatPreview = function()
		return CurrentMap and CurrentMap.heat_grid and CurrentMap.heat_grid.grid
	end,
	GetTargetPreview = function()
		return CurrentMap and CurrentMap.heat_grid and CurrentMap.heat_grid.grid_target
	end,
}

function GetHeatAt(obj)
	local heat_grid = obj:GetMap().heat_grid
	return heat_grid and heat_grid:GetHeatAt(obj) or const.MaxHeat
end

function GetHeatAtXY(x, y)
	if IsPoint(x) then
		x, y = x:xy()
	end
	
	local heat_grid = CurrentMap.heat_grid
	
	return heat_grid and heat_grid:GetHeatAtXY(x, y) or const.MaxHeat
end

function GetAverageHeatShape(shape, obj)
	local heat_grid = obj:GetMap().heat_grid
	return heat_grid and heat_grid:GetAverageHeatShape(shape, obj) or const.MaxHeat
end

function FreezeEntireMap()
	if CurrentMap and CurrentMap.heat_grid then
		local heat_grid = CurrentMap.heat_grid
		GridFill(heat_grid.grid, 0)
		TemperatureVisualization.Invalidate()
		SetFrostStrength(CurrentMap, "FreezeMap", 100, nil, 0, 0)
	end
end

function UnfreezeEntireMap()
	if CurrentMap and CurrentMap.heat_grid then
		local heat_grid = CurrentMap.heat_grid
		GridFill(heat_grid.grid, const.MaxHeat)
		TemperatureVisualization.Invalidate()
		SetFrostStrength(CurrentMap, "FreezeMap", 0, nil, 0, 0)
	end
end

local function ChangeHeatGrid(map)
	local heat_grid = map and map.heat_grid
	if heat_grid then
		TemperatureVisualization.SetHeatGrid(heat_grid.grid, map_border, grid_tile)
		TemperatureVisualization.Invalidate()
	end
	hr.EnableTemperatureVisualization = heat_grid
end

function OnMsg.PostLoadGame()
	ChangeHeatGrid(CurrentMap)
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	ChangeHeatGrid(map)
end

function OnMsg.DoneGame()
	TemperatureVisualization.SetHeatGrid()
end

function SavegameFixups.ComputeHeatGrids()
	for _, map in ipairs(Maps) do
		local heat_grid = map.heat_grid
		if heat_grid then
			local new_grid = NewComputeGrid(0, 0, "u", 8, max_heat)
			local new_grid_target = NewComputeGrid(0, 0, "s", 16, max_heat)
			
			new_grid:copy(heat_grid.grid)
			new_grid_target:copy(heat_grid.grid_target)
			
			heat_grid.grid = new_grid
			heat_grid.grid_target = new_grid_target
			
			if map == CurrentMap then
				TemperatureVisualization.SetHeatGrid(new_grid, map_border, grid_tile)
			end
		end
	end
	StartVegGrowThread(CurrentMap)
end

if Platform.developer then

if FirstLoad then
	DbgLastHeatGrid = false
	DbgLastHeatColors = false
end

local function GeatHeatPalette()
	local palette = {}
	for i = 0, 255 do
		palette[i] = RGB(i, 0, 0)
	end

	return palette
end

function Heat_DbgToggleGrid(grid, palette)
	if not CurrentMap then return end
	
	local thread = DbgStopInspect()
	if thread then
		DeleteThread(thread)
	end

	if not DbgLastHeatGrid or not DbgLastHeatColors then
		DbgLastHeatGrid = grid
		DbgLastHeatColors = palette or GeatHeatPalette()
	end

	if not DbgToggleTerrainGrid(DbgLastHeatGrid, DbgLastHeatColors) then
		DbgLastHeatGrid = false
		DbgLastHeatColors = false
	else
		DbgStartInspectPos(function(pos)
			return string.format("Heat %s = %d", pos, GetHeatAtXY(pos))
		end)
	end
end

end