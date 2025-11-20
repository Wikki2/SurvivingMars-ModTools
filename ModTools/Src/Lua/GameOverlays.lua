local OverlayColors = {
	electricity = {
		0,
		RGBA(12 , 94 , 248, 80 ),
		RGBA(12 , 13 , 248, 120),
		RGBA(255, 23 , 255, 120),
		RGBA(253, 11 , 13 , 120),
		RGBA(255, 244, 11 , 120),
		RGBA(26 , 203, 9  , 120),
		RGBA(10 , 203, 192, 180),
		RGBA(240, 240, 240, 80 ),
	},
	water = {
		0,
		RGBA(12 , 94 , 248, 80 ),
		RGBA(12 , 13 , 248, 120),
		RGBA(255, 23 , 255, 120),
		RGBA(253, 11 , 13 , 120),
		RGBA(255, 244, 11 , 120),
		RGBA(26 , 203, 9  , 120),
		RGBA(10 , 203, 192, 180),
		RGBA(240, 240, 240, 80 ),
	},
	soil_at_0 = RGBA(255, 16, 16, 255),
	soil_at_100 = RGBA(16, 255, 16, 255),
}

if FirstLoad then
	OverlaySupplyPallettes = {
		electricity = false,
		water = false,
		custom = false,
	}
end

MapVar("supply_overlay_grid", function(map)
	return HasGameLogic(map) and NewGrid(map.hex_width, map.hex_height, 8, 0) or false
end)

function GetGridOverlayIndex(grid)
	return grid.overlay_id
end

function RebuildOverlaySupplyPalettes()
	OverlaySupplyPallettes.electricity = {}
	local e = OverlaySupplyPallettes.electricity
	local ce = OverlayColors.electricity
	OverlaySupplyPallettes.water = {}
	local w = OverlaySupplyPallettes.water
	local cw = OverlayColors.water
	--[[
	OverlaySupplyPallettes.all = {}
	local a = OverlaySupplyPallettes.all

	local function MixRGBA(col_1, col_2)
		local r1, g1, b1, a1 = GetRGBA(col_1)
		local r2, g2, b2, a2 = GetRGBA(col_2)
		return RGBA((r1 + r2) / 2,
					  (g1 + g2) / 2,
					  (b1 + b2) / 2,
					  (a1 + a2) / 2)
	end
	]]
	for i = 1, 256 do
		e[i] = ce[band(i - 1, 15) % #ce + 1]
		w[i] = cw[shift(i - 1, -4) % #cw + 1]
		--a[i] = MixRGBA(e[i], w[i])
	end
end

function GetOverlaySupplyGridValAtTerrainCursor()
	local p = GetTerrainCursor()
	local q, r = WorldToHex(p:x(), p:y())
	local supply_overlay_grid = CurrentMap.supply_overlay_grid
	return supply_overlay_grid:get(q+r/2, r)
end

show_overlay = false
local overlay_grid_dirty = false

function GetOverlayPalette()
	if show_overlay == "soil_transparent" or show_overlay == "soil_solid" then
		local r1, g1, b1, a1 = GetRGBA(OverlayColors.soil_at_0)
		local r2, g2, b2, a2 = GetRGBA(OverlayColors.soil_at_100)
		if show_overlay == "soil_transparent" then
			a1 = Min(a1, 175) --max 64 alpha for transparent palette
			a2 = Min(a2, 175)
		end
		local max = 100
		local palette = {0}
		for i = 2, max + 1 do --min max soil values - 1
			local imo = i - 1
			local r = Lerp(r1, r2, imo, max)
			local g = Lerp(g1, g2, imo, max)
			local b = Lerp(b1, b2, imo, max)
			local a = Lerp(a1, a2, imo, max)
			palette[i] = RGBA(r, g, b, a)
		end
		return palette
	end
	return show_overlay == "water" and OverlaySupplyPallettes.water or show_overlay == "custom_supply" and OverlaySupplyPallettes.custom or
			show_overlay == "electricity" and OverlaySupplyPallettes.electricity or empty_table
end

function GetOverlayGrid()
	if CurrentMap == MainMap and show_overlay == "soil_transparent" or show_overlay == "soil_solid" then
		return SoilGrid
	end
	local supply_overlay_grid = CurrentMap.supply_overlay_grid
	return (show_overlay == "water" or show_overlay == "custom_supply" or show_overlay == "electricity") and supply_overlay_grid
end

function GetOverlayTransform()
	if show_overlay == "soil_transparent" or show_overlay == "soil_solid" then
		return const.SoilZeroTarget, const.SoilGridScale
	end
	return 0, 1
end

function GetOverlayBorder()
	if show_overlay == "soil_transparent" or show_overlay == "soil_solid" then
		return RGBA(255, 255, 255, 0)
	end
	return RGBA(255, 255, 255, 255)
end

function RefreshSupplyGridOverlay_Exec()
	if show_overlay then
		if overlay_grid_dirty then
			local grid = GetOverlayGrid()
			local border = GetOverlayBorder()
			if type(overlay_grid_dirty) == "boolean" or overlay_grid_dirty == grid then
				local offset, scale = GetOverlayTransform()
				SetOverlayGrid(GetOverlayPalette(), grid, border, offset, scale)
			end
		end
		if hr.RenderOverlayGrid == 0 then
			hr.RenderOverlayGrid = 1
		end
	elseif hr.RenderOverlayGrid == 1 then
		hr.RenderOverlayGrid = 0
	end
	
	overlay_grid_dirty = false
end

function RefreshSupplyGridOverlay(grid)
	overlay_grid_dirty = not overlay_grid_dirty and grid or true
	DelayedCall(CurrentMap, 0, RefreshSupplyGridOverlay_Exec)
end

function ShowWaterOverlay()
	show_overlay = "water"
	local supply_overlay_grid = CurrentMap.supply_overlay_grid
	RefreshSupplyGridOverlay(supply_overlay_grid)
end

function HideOverlay()
	show_overlay = false
	DelayedCall(CurrentMap, 0, RefreshSupplyGridOverlay_Exec)
end

HideAllSupplyOverlays = HideOverlay

function ShowElectricityOverlay()
	show_overlay = "electricity"
	local supply_overlay_grid = CurrentMap.supply_overlay_grid
	RefreshSupplyGridOverlay(supply_overlay_grid)
end

function CycleElectricityOverlay()
	local electricity_grids = GetCommandCenterPowerGrids()
	CycleGrids(electricity_grids)
	ShowElectricityOverlay()
end

local last_sel_obj = false
local last_seen_grid = 0
function CycleGrids(grids)
	local idx = last_seen_grid + 1
	if idx > #grids then
		idx = 1
	end
	last_seen_grid = idx
	
	local grid = grids[idx]
	if grid then
		local root = CommandCenterChooseGridBuilding(grid)
		ViewAndSelectObject(root)
		last_sel_obj = root
	end
end

function CycleWaterOverlay()
	local lifesupport_grids = GetCommandCenterLifeSupportGrids()
	local water_grids = table.map(lifesupport_grids, "water")
	CycleGrids(water_grids)
	ShowWaterOverlay()
end

function OnMsg.OverlaySupplyGridChanged()
	local supply_overlay_grid = CurrentMap.supply_overlay_grid
	RefreshSupplyGridOverlay(supply_overlay_grid)
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	if Game then
		RebuildOverlaySupplyPalettes()
		HideAllSupplyOverlays()
	end
end

local function ClearLastSelObj()
	last_sel_obj = false
end
function OnMsg.SelectionChange()
	if hr.RenderOverlayGrid then
		if SelectedObj and SelectedObj ~= last_sel_obj then
			last_sel_obj = SelectedObj
			HideAllSupplyOverlays()
		elseif not SelectedObj then
			DelayedCall(CurrentMap, 1000, ClearLastSelObj)
		end
	end
end

local last_custom_grid = false
function ShowOverlayForSupplyGrid(supply_type, overlay_id, color)
	local arg_hash = xxhash64(supply_type, overlay_id, color)
	if last_custom_grid ~= arg_hash then
		OverlaySupplyPallettes.custom = {}
		local c = OverlaySupplyPallettes.custom
		for i = 1, 256 do
			c[i] = 0
		end
		
		overlay_id = supply_type == "water" and shift(overlay_id, 4) or overlay_id
		local sft = supply_type == "water" and 0 or 4
		for i = 0, 8 do
			c[bor(overlay_id, shift(i, sft)) + 1] = color
		end
		
		last_custom_grid = arg_hash
	end
	
	show_overlay = "custom_supply"
	local supply_overlay_grid = CurrentMap.supply_overlay_grid
	RefreshSupplyGridOverlay(supply_overlay_grid)
end
