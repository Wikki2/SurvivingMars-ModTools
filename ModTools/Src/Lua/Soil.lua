local soil_grid_zero = const.SoilZeroTarget
local soil_grid_scale = const.SoilGridScale

GameVar("SoilGrid", false)

function TestSoilGrid(amb)
	SoilGrid = NewGrid(CurrentMap.hex_width, CurrentMap.hex_height, 16, soil_grid_zero)
	hr.SoilTextureIdx = GetTerrainTextureIndex("TerraSoilQuality")
	SoilAddAmbient(amb or 50*100)
	SetSoilGrid(SoilGrid, soil_grid_zero, soil_grid_scale, 0, 100)
	hr.RenderSoilGrid = 1
end

function OnMsg.NewMap(map, mapdata)
	if map == MainMap then
		SoilGrid = NewGrid(map.hex_width, map.hex_height, 16, soil_grid_zero)
	end
end

function OnMsg.PostLoadGame()
	UpdateSoilGridVisibility()
end

function OnSoilGridChanged()
	if SoilGrid then
		SetSoilGrid(SoilGrid, soil_grid_zero, soil_grid_scale, 0, 100)
		RefreshSupplyGridOverlay(SoilGrid)
	end
end

function OnMsg.ConstructionComplete(bld, dome)
	if not IsKindOf(bld, "Building") then return end
	if not bld.clear_soil_underneath then return end
	bld:ClearSoilUnderneath()
end

function OnMsg.AddToCityLabels(bld)
	if bld.clear_soil_underneath then
		bld.city:AddToLabel("SoilRemove", bld)
	end
end

function OnMsg.RemoveFromCityLabels(bld)
	if bld.clear_soil_underneath then
		bld.city:RemoveFromLabel("SoilRemove", bld)
	end
end

--------------------------------------------------------------------------------------------------------------------------------------
--overlay
--------------------------------------------------------------------------------------------------------------------------------------

function ShowSoilTransparentOverlay()
	show_overlay = "soil_transparent"
	RefreshSupplyGridOverlay(SoilGrid)
end

function ToggleSoilTransparentOverlay()
	if show_overlay == "soil_transparent" then
		HideOverlay()
	else
		ShowSoilTransparentOverlay()
	end
end

function ShowSoilSolidOverlay()
	show_overlay = "soil_solid"
	RefreshSupplyGridOverlay(SoilGrid)
end

function ToggleSoilSolidOverlay()
	if show_overlay == "soil_solid" then
		HideOverlay()
	else
		ShowSoilSolidOverlay()
	end
end

function OnMsg.TerrainTexturesChanged()
	local soil_terrain_idx = GetTerrainTextureIndex("TerraSoilQuality")
	assert(soil_terrain_idx)
	hr.SoilTextureIdx = soil_terrain_idx or -1
	UpdateSoilGridVisibility()
end

function UpdateSoilGridVisibility()
	local enable_soil = CurrentMap and CurrentMap == MainMap and hr.SoilTextureIdx ~= -1
	hr.RenderSoilGrid = enable_soil and 1 or 0
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	UpdateSoilGridVisibility()
	if map == MainMap then
		OnSoilGridChanged()
	end
end

OnMsg.NewMap = OnSoilGridChanged
OnMsg.PostLoadGame = OnSoilGridChanged

function GetSoilQualityXY(x, y)
	if not y then
		x, y = x:xy()
	end
	return GetSoilQuality(WorldToHex(x, y))
end

function GetSoilQuality(q, r)
	return (SoilGrid:get(q + r/2, r) - soil_grid_zero) / soil_grid_scale
end

function GetSoilQualityObj(obj)
	return GetSoilQuality(WorldToHex(obj))
end

function SoilAdd(...)
	return Soil_Add(SoilGrid, ...)
end
function SoilAddAmbient(...)
	return Soil_AddAmbient(SoilGrid, ...)
end
function SoilAddAmbientNoise(map, ...)
	return Soil_AddAmbientNoise(map, SoilGrid, ...)
end
function SoilAddCircleNoise(...)
	return Soil_AddCircleNoise(SoilGrid, ...)
end

function LandscapeDamageSoil(map, mark)
	local landscape_grid = Landscapes[mark].grid
	
	if map == MainMap then
		LandscapeForEachHex(map, mark, function(q, r)
			local mark, height, border, skip = LandscapeCheck(landscape_grid, q, r, true)
			if skip then
				return
			end
			local sx = q + r/2
			local sy = r
			local target_zero = 1 << 15
			local orig_value = SoilGrid:get(sx, sy)
			local value = orig_value - target_zero
			if value <= 0 then
				return
			end
			local new_value = MulDivRound(value, 100 - const.Terraforming.LandscapeSoilDamagePct, 100) - const.Terraforming.LandscapeSoilDamageAmount
			if new_value == value then
				return
			end
			local delta = new_value - value
			SoilGrid:set(sx, sy, Soil_Clamp(orig_value, delta))
		end)
		OnSoilGridChanged()
	end
end

----

function dbg_GetSoilQuality(pt)
	pt = pt or GetTerrainCursor()
	return GetSoilQuality(WorldToHex(pt))
end

function dbg_ChangeSoilQuality(change)
	Soil_AddAmbient(SoilGrid, change * soil_grid_scale, -1000)
	OnSoilGridChanged()
end