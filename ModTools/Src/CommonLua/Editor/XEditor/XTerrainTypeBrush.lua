DefineClass.XTerrainTypeBrush = {
	__parents = { "XEditorBrushTool" },
	properties = {
		persisted_setting = true,
		{   id = "FlatOnly", name = "Draw on flat only", editor = "bool", default = false,
			persisted_setting = false, no_edit = function(self) return self.draw_on_height end, },
		{   id = "DrawOnHeight", name = "Draw on height", editor = "number", scale = "m", default = false,
			persisted_setting = false, no_edit = function(self) return not self.draw_on_height end, },
		{   id = "DrawInWorldSpace", name = "Draw In World Space", editor = "bool", default = false,},
		{	id = "Filter", editor = "text", default = "", allowed_chars = EntityValidCharacters, translate = false, },
		{	id = "Texture", name = "Texture <style GedHighlight>(Alt-click sets vertical texture)</style>", editor = "texture_picker", default = false,
			filter_by_prop = "Filter",
			alt_prop = "VerticalTexture", base_color_map = true,
			thumb_width = 101, thumb_height = 49,
			small_font = true, multiple = true, items = GetTerrainTexturesItems,
			help = "Select multiple textures (placed according to pattern's gray levels) by holding Ctrl and/or Shift.\nSelect a vertical texture for sloped terrain by holding Alt.",
		},
		
		{	id = "VerticalTexture", name = "Vertical texture", editor = "text", default = "", no_edit = true },
		{	id = "VerticalTexturePreview", name = "Vertical texture", editor = "image", default = "", base_color_map = true,
			img_width = 101, img_height = 49,
			no_edit = function(self) return self:GetVerticalTexture() == "" end,
			persisted_setting = false,
			buttons = {{name = "Clear", func = function(self)
				self:SetProperty("VerticalTexture", "")
				self:GatherTerrainIndices()
				ObjModified(self)
			end}},
		},
		{	id = "VerticalThreshold", name = "Vertical threshold",
			editor = "number", default = 45 * 60, min = 0, max = 90 * 60, slider = true, scale = "deg",
			no_edit = function(self) return self:GetVerticalTexture() == "" end,
		},
		
		{   id = "ToTerrainConfig", editor = "buttons", no_edit = function(self) local tex = self:GetProperty("Texture") return type(tex) ~= "table" or #tex ~= 1 end, 
			buttons = {{name = "To Terrain Config", func = function(self)
				local preset_id = self:GetProperty("Texture")
				preset_id = type(preset_id) == "table" and preset_id[1] or preset_id
				local ter_preset
				ForEachPreset("TerrainObj", function(preset)
					if preset.id == preset_id then
						ter_preset = preset
						return "break"
					end
				end)
				if ter_preset then
					ter_preset:OpenEditor()
				end
			end}},
		},

		{	id = "Pattern", editor = "texture_picker", default = "CommonAssets/UI/Editor/TerrainBrushesThumbs/default.tga",
			thumb_size = 74,
			small_font = true, max_rows = 2, base_color_map = true,
			items = function(self, prop_meta)
				if self.brush_patterns then
					return self.brush_patterns
				else 
					print("No loaded brush patterns!!!")
					return {}
				end
			end
		},
		{	id = "PatternScale", name = "Pattern scale",
			editor = "number", default = 100, min = 10, max = 1000, step = 10, scale = 100, slider = true, exponent = 2,
			no_edit = function(self) return self:GetPattern() == self:GetDefaultPropertyValue("Pattern") end,
		},
		{	id = "PatternThreshold", name = "Pattern threshold",
			editor = "number", default = 50, min = 1, max = 99, scale = 100, slider = true,
			no_edit = function(self) return self:GetPattern() == self:GetDefaultPropertyValue("Pattern") end,
		},
	},
	
	terrain_indices = false,
	terrain_vertical_index = false,
	pattern_grid = false,
	start_pt = false,
	partial_invalidate_time = 0,
	partial_invalidate_box = false,
	
	draw_on_height = false,
	GetDrawOnHeight = function(self) return self.draw_on_height end,
	SetDrawOnHeight = function(self, v) self.draw_on_height = v self.FlatOnly = v and true end,
	
	ToolSection = "Terrain",
	ToolTitle = "Terrain texture",
	Description = {
		"(<style GedHighlight>hold Ctrl</style> to draw only over a single terrain)\n(<style GedHighlight>Alt-click</style> to pick texture, <style GedHighlight>Ctrl-Alt-click</style> for vertical)"
	},
	ActionSortKey = "19",
	ActionIcon = "CommonAssets/UI/Editor/Tools/Terrain.tga", 
	ActionShortcut = "T",

	brush_patterns = false,
}

function XTerrainTypeBrush:Init()
	self:LoadNoiseBrushes()
	self:InitBrushPatterns()
	self:GatherTerrainIndices()
	self:GatherPattern()
	if not self:GetTexture() then
		self:SetTexture{GetTerrainTexturesItems()[1].value}
	end
end

function XTerrainTypeBrush:Done()
	if self.pattern_grid then
		self.pattern_grid:free()
	end
	if MountsByPath("brushNoiseGrids") ~= 0 then
		local err = UnmountByPath("brushNoiseGrids")
		if err then
			print("Unmouth error:", err)
			return
		end
	end
end

function XTerrainTypeBrush:LoadNoiseBrushes()
	if MountsByPath("brushNoiseGrids") == 0 then
		local err = MountPack("brushNoiseGrids", "", "compress,create", 32*1024*1024)
		if err then
			print("MountPack error:", err)
			return
		end
	end

	for _, noisePreset in ipairs(Presets.NoisePreset["Brushes"]) do
		local name = noisePreset['id']
		local grid_noise = noisePreset:GetNoise()
		local gmin, gmax = GridMinMax(grid_noise)
		if gmin < 0 or gmax > 255 then
			GridNormalize(grid_noise, 0, 255)
		end
		local noise_path = "brushNoiseGrids/Noise_" .. name .. ".tga"
		local err = GridToImage(noise_path, grid_noise, "gray24")
		if err then
			print('Failed to export', noise_path, 'as tga', err)
		end
	end
end

function XTerrainTypeBrush:InitBrushPatterns()
	local noise_files = io.listfiles("CommonAssets/UI/Editor/TerrainBrushes", "*")
	table.iappend(noise_files, io.listfiles("brushNoiseGrids/", "*"))
	local items = {}
	local default

	for _, pattern_file in pairs(noise_files) do
		local name, ext = pattern_file:match("/([%w_]+)%.([A-Za-z0-9]+)$")
		local brush_grid = ImageToGrids(pattern_file)

		local w, h = brush_grid:size()
		local patternProp = self.properties[table.find(self.properties, "id", "Pattern")]
		assert(patternProp, "No pattern property found on XTypeBrush")
		local desired_w = patternProp.thumb_size or patternProp.thumb_width or 64
		local desired_h = patternProp.thumb_size or patternProp.thumb_height or 64

		local thumb_path = pattern_file

		if w ~= desired_w or h ~= desired_h then
			AsyncCreatePath("brushNoiseGrids/thumb_tmp")
			thumb_path = "brushNoiseGrids/thumb_tmp/img_" .. name .. ".tga"
			local grid_thumb = GridResample(brush_grid, desired_w, desired_h)
			local err = GridToImage(thumb_path, grid_thumb, "gray24")
			if err then
				print('Failed to export', thumb_path, 'as tga', err)
			end
		end 
		if name then
			if name == "default" then
				default = pattern_file
			else
				items[#items + 1] = { text = name, image = thumb_path, value = pattern_file, }
			end
		end	
	end

	table.sortby_field(items, "text")
	if default then
		table.insert(items, 1, { text = "default", image = default, value = default, })
	end
	self.brush_patterns = items
end

local function GetTerrainIndex(texture)
	for idx, preset in pairs(TerrainTextures) do
		if preset.id == texture then
			return idx
		end
	end
end

function XTerrainTypeBrush:GatherTerrainIndices()
	self.terrain_indices = {}
	local textures = self:GetTexture()
	for _, texture in ipairs(textures) do
		local index = GetTerrainIndex(texture)
		if index then
			table.insert(self.terrain_indices, index)
		end
	end
	self.terrain_vertical_index = GetTerrainIndex(self:GetProperty("VerticalTexture")) or -1
end

function XTerrainTypeBrush:GatherPattern()
	if self.pattern_grid then
		self.pattern_grid:free()
		self.pattern_grid = false
	end
	if self:GetPattern() ~= self:GetDefaultPropertyValue("Pattern") then
		self.pattern_grid = ImageToGrids(self:GetPattern(), false)
	end
end

function XTerrainTypeBrush:GetVerticalTexturePreview()
	local terrain_data = table.find_value(GetTerrainTexturesItems(), "value", self:GetVerticalTexture())
	return terrain_data and GetTerrainImage(terrain_data.image)
end

function XTerrainTypeBrush:IsTerrainSlopeVertical(pt)
	local cos = cos(self:GetVerticalThreshold())
	local tile = const.TypeTileSize / 2
	local GetTerrainNormal = terrain.GetTerrainNormal
	local map = CurrentMap
	local x, y = pt:xy()
	return GetTerrainNormal(map, pt):z() <= cos and
		GetTerrainNormal(map, x - tile, y - tile):z() <= cos and
		GetTerrainNormal(map, x + tile, y - tile):z() <= cos and
		GetTerrainNormal(map, x - tile, y + tile):z() <= cos and
		GetTerrainNormal(map, x + tile, y + tile):z() <= cos
end

function XTerrainTypeBrush:OnMouseButtonDown(pt, button)
	if button == "L" and terminal.IsKeyPressed(const.vkAlt) then
		local index = terrain.GetTerrainType(CurrentMap, self:GetWorldMousePos())
		if not TerrainTextures[index] then
			return "break"
		end
		local texture = TerrainTextures[index].id
		if terminal.IsKeyPressed(const.vkControl) then
			self:SetVerticalTexture(texture)
		else
			self:SetTexture({texture})
		end
		self:GatherTerrainIndices()
		ObjModified(self)
		return "break"
	end
	return XEditorBrushTool.OnMouseButtonDown(self, pt, button)
end

function XTerrainTypeBrush:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "Texture" or prop_id == "VerticalTexture" then
		self:GatherTerrainIndices()
	elseif prop_id == "Pattern" then
		self:GatherPattern()
	end
end

function XTerrainTypeBrush:StartDraw(pt)
	self.start_pt = pt
	self.start_terrain = terminal.IsKeyPressed(const.vkControl) and terrain.GetTerrainType(CurrentMap, pt)
	self.partial_invalidate_time = 0
	self.partial_invalidate_box = box()
	if self.FlatOnly then
		self.draw_on_height = self.draw_on_height or terrain.GetHeight(CurrentMap, pt)
		ObjModified(self)
	end
	XEditorUndo:BeginOp{terrain_type = true, name = "Changed terrain type"}
end

function XTerrainTypeBrush:Draw(pt1, pt2)
	if #self.terrain_indices == 0 then return end
	
	local startPoint = self:GetDrawInWorldSpace() and point(0,0) or self.start_pt
	local bbox = editor.SetTerrainTypeInSegment(
		startPoint, self.start_terrain or -1, pt1, pt2, self:GetSize() / 2,
		self.terrain_indices, self.terrain_vertical_index, self:GetProperty("VerticalThreshold"),
		self.pattern_grid or nil, self:GetProperty("PatternScale"), self:GetProperty("PatternThreshold"),
		self.draw_on_height or nil)
	
	-- the call above does not invalidate the terrain; take care to not invalidate it too often
	local time = GetPreciseTicks()
	self.partial_invalidate_box:InplaceExtend(bbox)
	if time - self.partial_invalidate_time > 30 then
		terrain.InvalidateType(CurrentMap, self.partial_invalidate_box)
		self.partial_invalidate_time = time
		self.partial_invalidate_box = box()
	end
	
	hr.TemporalReset()
end

function XTerrainTypeBrush:EndDraw(pt1, pt2, invalid_box)
	terrain.InvalidateType(CurrentMap, self.partial_invalidate_box)
	Msg("EditorTerrainTypeChanged", invalid_box)
	XEditorUndo:EndOp(nil, invalid_box)
	self.start_pt = false
end

function XTerrainTypeBrush:OnShortcut(shortcut, source, ...)
	if shortcut == "+" or shortcut == "-" or shortcut == "Numpad +" or shortcut == "Numpad -" then
		local textures = self:GetTexture()
		if #textures ~= 1 then return end
		
		local terrains = GetTerrainTexturesItems()
		local index = table.find(terrains, "value", textures[1])
		if shortcut == "+" or shortcut == "Numpad +" then
			index = index + 1
			index = index > #terrains and 1 or index
		else
			index = index - 1
			index = index < 1 and #terrains or index
		end
		self:SetTexture({terrains[index].value})
		self:GatherTerrainIndices()
		
		return "break"
	else
		return XEditorBrushTool.OnShortcut(self, shortcut, source, ...)
	end
end

function XTerrainTypeBrush:GetCursorRadius()
	local radius = self:GetSize() / 2
	return radius, radius
end
