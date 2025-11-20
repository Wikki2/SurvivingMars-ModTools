if not config.BiomeGridSaveInMap then return end

function OnMsg.PresetSave(class)
	local brush = XEditorGetCurrentTool()
	local classdef = g_Classes[class]
	if IsKindOf(classdef, "Biome") and IsKindOf(brush, "XBiomeBrush") then
		brush:UpdateItems()
	end
end

function OnMsg.OnMapGridChanged(map, grid_name, bbox)
	if not bbox and grid_name == "BiomeGrid" and map == CurrentMap then
		local brush = XEditorGetCurrentTool()
		if IsKindOf(brush, "XBiomeBrush") then
			brush:UpdateBiomeRemapping()
		end
	end
end

DefineClass.XBiomeBrush = {
	__parents = { "XMapGridAreaBrush" },
	properties = {
		{	id = "edit_button", editor = "buttons", default = false,
			buttons = { { name = "Edit selected biome preset", func = function(self)
				local item = table.find_value(self:GetGridPaletteItems(), "value", self:GetProperty("WriteValue"))
				local preset = table.get(Presets, "Biome", item.group, item.id)
				if preset then
					preset:OpenEditor()
				else
					OpenPresetEditor("Biome")
				end
			end } },
			no_edit = function(self) return self.selection_available end,
		},
	},
	
	GridName = "BiomeGrid",
	
	BiomeToIndex = false,
	IndexToBiome = false,
	Palette = false,
	
	ToolSection = "Terrain",
	ToolTitle = "Biome",
	Description = {
		"Defines the biome areas on the map.",
		"(<style GedHighlight>Ctrl-click</style> to select & lock areas)\n" ..
		"(<style GedHighlight>Shift-click</style> to select entire biomes)\n" ..
		"(<style GedHighlight>Alt-click</style> to get the biome at the cursor)"
	},
	ActionSortKey = "22",
	ActionIcon = "CommonAssets/UI/Editor/Tools/TerrainBiome.tga", 
	ActionShortcut = "B",
}

function XBiomeBrush:GetGridPaletteItems()
	local white = "CommonAssets/System/white.dds"
	local items = {{text = "Blank", value = 0, image = white, color = RGB(0, 0, 0)}}
	local only_id = #Presets.Biome < 2
	for _, group in ipairs(mapdata:GetBiomeGroups()) do
		ForEachPresetInGroup("Biome", group, function(preset)
			table.insert(items, {
				id = preset.id,
				text = only_id and preset.id or (preset.id .. "\n" .. preset.group),
				value = preset.grid_value,
				image = white,
				color = preset.palette_color,
				group = group,
			})
		end)
	end
	return items
end

function XBiomeBrush:GetPalette()
	return self.Palette
end

function XBiomeBrush:UpdateBiomeRemapping()
	local biome_grid = self.GridName and MapGridGetRef(CurrentMap, self.GridName)
	if not biome_grid then
		assert(false, "Biome grid not found!")
		return
	end
	local biome_groups = mapdata and mapdata:GetBiomeGroups()
	if not biome_groups then
		assert(false, "Biome groups not found in mapdata!")
		return
	end
	local color_remap_grid, palette, biome_to_index, index_to_biome = RemapBiome(biome_grid, biome_groups)
	self.VisualGrid = color_remap_grid
	self.Palette = palette
	self.BiomeToIndex = biome_to_index
	self.IndexToBiome = index_to_biome
end

function XBiomeBrush:UpdateItems()
	-- Upload new palette to the debug overlay
	self:UpdateBiomeRemapping()
	DbgSetTerrainOverlay("grid", self:GetPalette(), self.VisualGrid, self.selection_grid)
	-- Update UI
	ObjModified(self)
end

function XBiomeBrush:Done()
	XMapGridAreaBrush.Done(self)
	if self.VisualGrid then self.VisualGrid:free() end
end

-----

function XBiomeBrush:OnMouseButtonDown(pt, button)
	if button == "L" then
		local selecting = self.add_connected_area or self.add_every_tile
		if selecting then
			local world_pt = self:GetWorldMousePos()
			if self.add_every_tile then
				self:SelectionOp("add every tile", world_pt)
			elseif self.add_connected_area then
				self:SelectionOp("add connected area", world_pt)
			end
			self.selection_available = true
			ObjModified(self)
			return "break"
		elseif terminal.IsKeyPressed(const.vkAlt) then
			local tile_size = MapGridTileSize(self.GridName)
			local value = self.VisualGrid:get(GetTerrainCursor() / tile_size)
			self:SetWriteValue(self.IndexToBiome[value])
			ObjModified(self)
			return "break"
		end
	elseif button == "R" then
		if self.selection_available then
			self:ClearSelection()
			return "break"
		end
	end
	
	return XEditorBrushTool.OnMouseButtonDown(self, pt, button)
end


----- Draw disabled because of the mapping between grid values (4k) and "color values" (256)

-- returns the biome index, the value that is to be written in the biome grid (CurrentMap[self.GridName])
-- but the visual grid (self.VisualGrid) also needs to be updated with the color remap from the biome index to the color index
function XBiomeBrush:GetWriteValue()
	local biome_idx
	if type(self.WriteValue) == "number" then
		biome_idx = self.WriteValue 
	else
		local items = self:GetGridPaletteItems()
		local entry = table.find_value(items, "id", self.WriteValue)
		biome_idx = entry and entry.value or 0
	end
	return biome_idx
end

-- take the changes of the original grid and remap them to the visual grid
function OnMsg.OnMapGridChanged(map, grid_name, bbox)
	if grid_name == "BiomeGrid" and map == CurrentMap and bbox then
		local brush = XEditorGetCurrentTool()
		if not IsKindOf(brush, "XBiomeBrush") then return end
		
		local biome_grid = brush.GridName and MapGridGetRef(map, brush.GridName)
		if not biome_grid then
			assert(false, "Biome grid not found!")
			return
		end
		local biome_groups = mapdata and mapdata:GetBiomeGroups()
		if not biome_groups then
			assert(false, "Biome groups not found in mapdata!")
			return
		end
		
		local bxgrid = MapGridWorldToStorageBox(map, brush.GridName, bbox)
		RemapBiome(biome_grid, biome_groups, brush.VisualGrid, bxgrid)
		DbgSetTerrainOverlayGridValues(brush.VisualGrid, const.BiomeTileSize, bbox)
		DbgInvalidateTerrainOverlay(bbox)
	end
end