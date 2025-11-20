function IsTerrainEntityId(id)
	return id:starts_with("Terrain")
end

function TerrainMaterials()
	local path = "Materials/"
	local files = io.listfiles(path)

	table.sort(files)

	local filtered = {}
	for _, path in ipairs(files) do
		local dir, name, ext = SplitPath(path)
		if string.starts_with(name, "Terrain") then
			table.insert(filtered, "Materials/" .. name .. ext)
		end
	end

	return filtered
end

function MaxTerrainTextureIdx()
	local max_idx = -1
	for idx in pairs(TerrainTextures) do
		max_idx = Max(max_idx, idx)
	end
	return max_idx
end

DefineClass.TerrainObj = {
	__parents = { "PresetWithTags", "ColorizableObject" },
	properties = {
		-- index in the terrain grid, generated per preset and saved (so DLC terrains and deleting terrains won't cause issues)
		{ category = "Terrain", id = "idx", name = "Type index", editor = "number", default = 0, read_only = true, },
		{ category = "Terrain", id = "invalid", name = "Invalid terrain", editor = "bool", default = false, help = "Missing terrains (e.g. disabled in a DLC) will be visualized by the first invalid terrain found", },
		{ category = "Terrain", id = "show_in_palette", name = "Show in editor palette", editor = "bool", default = true },
		{ category = "Terrain", id = "material_name", name = "Material", editor = "combo", default = "", items = TerrainMaterials, help = "The Alpha of the base color is used as 'height' of the terrain, when blending with others. The height should always reach atleast 128(grey), otherwise there will be problems with the blending." },
		{ category = "Terrain", id = "size", name = "Size", editor = "number", scale = "m", default = config.DefaultTerrainTileSize or 10 * guim },
		{ category = "Terrain", id = "offset_x", name = "Offset X", editor = "number", scale = "m", default = 0, },
		{ category = "Terrain", id = "offset_y", name = "Offset Y", editor = "number", scale = "m", default = 0, },
		{ category = "Terrain", id = "rotation", name = "Rotation", editor = "number", scale = "deg", default = 0 },
		{ category = "Terrain", id = "vertical", name = "Vertical", editor = "bool", default = false },
		{ category = "Terrain", id = "inside", name = "Inside", editor = "bool", default = false },
		{ category = "Terrain", id = "blur_radius", name = "Blur radius", editor = "number", default = 2*guim, min = 0, max = 15 * guim, slider = true, scale = "m" },
		{ category = "Terrain", id = "base_height", name = "Base height", editor = "number", default = 0, min = -1000, max = 1000, slider = true },
		{ category = "Terrain", id = "z_order", name = "Z Order", editor = "number", default = 0 },
		{ category = "Terrain", id = "type", name = "FX Surface type", editor = "combo", default = "Dirt", items = PresetsPropCombo("TerrainObj", "type") },
		
		{ category = "Textures", id = "basecolor", editor = "text", default = "", read_only = true, dont_save = true, buttons = {{name = "Locate", func = "EV_LocateFile"}} },
		{ category = "Textures", id = "normalmap", editor = "text", default = "", read_only = true, dont_save = true, buttons = {{name = "Locate", func = "EV_LocateFile"}} },
		{ category = "Textures", id = "rmmap",     editor = "text", default = "", read_only = true, dont_save = true, buttons = {{name = "Locate", func = "EV_LocateFile"}} },
		
		{ category = "Grass", name = "Override Grass Density", id = "grass_density_override", editor="bool", default = false, help = "If true, the map's grass density is ignored and the value from the Grass Density is used directly." },
		{ category = "Grass", name = "Grass Density", id = "grass_density", editor="number", scale = 1000, default = 1000 },
		{ category = "Grass", id = "_grass_debug_colorize", editor = "bool", default = false, no_edit = true, dont_save = true, },
		{ category = "Grass", id = "_grass_debug", editor = "buttons", buttons = {
			{
				name = "Debug Colorize",
				func = function(self)
					self._grass_debug_colorize = not self._grass_debug_colorize
					DelayedCall(nil, 200, ReloadClutterObjectDefs)
				end,
				toggle = true,
				is_toggled = function(self)
					return self._grass_debug_colorize
				end,
			},
			{
				name = "Clear View In Isolation",
				func = function(self)
					for _, grass_def in ipairs(self.grass_list) do
						grass_def:SetProperty("ViewInIsolation", false)
						ObjModified(grass_def)
					end
					ReloadClutterObjectDefs()
				end,
			},		
			{
				name = "Show Noise",
				func = function(self)
					clutter.DebugShowNoise(not clutter.noiseShown.show)
				end,
				toggle = true,
				is_toggled = function(self)
					return clutter.noiseShown.show
				end,
			},		
		}},
		{ category = "Grass", name = "Grass List", id = "grass_list", editor = "nested_list", base_class = "TerrainGrass", default = false, inclusive = true },
		
		{ category = "Debug", id = "overlay_color", name = "Overlay Color", editor = "color", default = false, help = "Color used for the terrain type visualization"},
	},
	
	EditorName = "Terrain Config",
	EditorMenubarName = "Terrain Config",
	EditorIcon = "CommonAssets/UI/Menu/TerrainConfigEditor.tga",
	EditorMenubar = "Editors.Art",
	FilterClass = "TerrainFilter",
	GlobalMap = "TerrainConfigs",

	StoreAsTable = false,
}

function TerrainObj:GetMaxColorizationMaterials()
	if self.material_name == "" then return 0 end
	local material_data = ResourceManager.GetResource(self.material_name)
	local material_data_ref = material_data:AsAnyRef()
	return Max(material_data_ref:get("Colors"), 1)
end

if const.pfTerrainCost then
	function PathfindSurfTypesCombo()
		local items = table.copy(pathfind_pass_types) or {}
		items[1] = "" -- default
		return items
	end
	table.insert(TerrainObj.properties, { category = "Terrain", id = "pass_type", name = "Pass Type", editor = "choice", default = "", items = PathfindSurfTypesCombo })
end

if const.MaxSoils then -- TCFG_SOIL_TYPES defined in exe
	function TerrainSoilTypesCombo()
		local items = {}
		for i, soil in ipairs(const.SoilTypes) do
			items[#items + 1] = { value = i - 1, text = soil }
		end
		return items
	end

	table.insert(TerrainObj.properties,
		{ category = "Terrain", id = "soil", name = "Soil", editor = "choice", default = 0, items = TerrainSoilTypesCombo })
end

function ConvertHgrmTerrainMaterials()
	ForEachPresetExtended(TerrainObj, function(preset) 
		if preset.material_name ~= "" and not preset.material_name:find(".sub_") then
			local folder, name, ext = SplitPath(preset.material_name)
			preset.material_name = folder .. name .. ".sub_0" .. ext
		end
	end)
	ObjModified(Presets.TerrainObj)
	TerrainObj:SaveAll(true)
end

function OnMsg.DataLoaded()
	if string.match(GetAppCmdLine() or "", "-converthgrm") then
		ConvertHgrmTerrainMaterials()
	end
end

local function RefreshMaterials()
	ForEachPresetExtended(TerrainObj, function(preset) 
		preset:RefreshMaterial()
	end)
	ObjModified(Presets.TerrainObj)
	Msg("TerrainMaterialsLoaded")
end

OnMsg.BinAssetsLoaded = RefreshMaterials

function ReloadTerrains()
	local presets = {}
	ForEachPreset("TerrainObj", function(preset)
		if preset.material_name ~= "" then
			presets[#presets + 1] = preset
		end
	end)

	local invalid = presets[1]
	TerrainTextures = {}
	TerrainNameToIdx = {}
	for _, preset in ipairs(presets) do
		local idx = preset.idx
		TerrainTextures[idx] = preset
		TerrainNameToIdx[preset.id] = idx
		if preset.invalid then
			invalid = preset
		end
		if not preset.overlay_color then
			preset.overlay_color = RandColor(xxhash(idx))
		end
	end
	
	-- replace the holes in terrain textures (e.g. terrains moved to a DLC) with an invalid terrain,
	-- so the C side continues to receive a solid array of terrains
	local extended_presets = {}
	for i = 0, MaxTerrainTextureIdx() do
		local preset = TerrainTextures[i]
		if not preset then
			preset = TerrainObj:new()
			preset.SetId = function(self, id) self.id = id end
			preset.SetGroup = function(self, group) self.group = group end
			preset:CopyProperties(invalid)
			preset.idx = i
		end
		extended_presets[i + 1] = preset
	end
	TerrainTexturesLoad(extended_presets)
	Msg("TerrainTexturesLoaded")
end

function OnMsg.DataLoaded()
	ReloadTerrains()
end

function TerrainObj:RefreshMaterial()
	if self.material_name == "" then return false end
	local matId = ResourceManager.GetResourceID(self.material_name)
	local matRes = ResourceManager.GetResource(matId)
	if matRes and matRes:HasObject() then
		local matRef = matRes:AsAnyRef()
		self.basecolor = ResourceManager.GetResourceIDAsString(matRef.BaseColor():GetID()) or ""
		self.normalmap = ResourceManager.GetResourceIDAsString(matRef.Normal():GetID()) or ""
		self.rmmap     = ResourceManager.GetResourceIDAsString(matRef.RM():GetID()) or ""
		matRes:ReleaseRef()
	end
end

function TerrainObj:OnEditorSetProperty(prop_id, ...)
	self:RefreshMaterial()
	ReloadTerrains()
	
	if prop_id == "material_name" then
		hr.TR_ForceReloadTextures = true
	else
		hr.TR_ForceReloadNoTextures = true
	end
end

function OnMsg.GedOpened(ged_id)
	local ged = GedConnections[ged_id]
	if ged and ged:ResolveObj("root") == Presets.TerrainObj then
		CreateRealTimeThread(RefreshMaterials)
	end
end

function TerrainObj:OnEditorNew()
	self.idx = MaxTerrainTextureIdx() + 1
	self:RefreshMaterial()
end

function TerrainObj:PostLoad()
	self:RefreshMaterial()
end

function TerrainObj:SortPresets()
	-- sort terrain alphabetically by id for convenience; terrain indexes that are stored in the grid are saved in the 'idx' property
	local presets = Presets[self.PresetClass or self.class] or empty_table
	for _, group in ipairs(presets) do
		table.sort(group, function(a, b)
			local aid, bid = a.id:lower(), b.id:lower()
			return aid < bid or aid == bid and a.save_in < b.save_in
		end)
	end
	ObjModified(presets)
end

function ApplyTerrainPreview(classdef, objname)
	local previews = {
		{ id = "Height", tex = "basecolor", img_draw_alpha_only = true },
		{ id = "Basecolor", tex = "basecolor" },
		{ id = "Normalmap", tex = "normalmap" },
		{ id = "RM", tex = "rmmap" },
	}

	for i = 1, #previews do
		local preview = previews[i]
		local id = preview.id .. "Preview"
		local getter = function(self)
			local ext = preview.ext or ""
			local obj = objname and self[objname] or self
			if type(obj) == "function" then
				obj = obj(self)
			end
			local condition = not preview.condition or obj and obj[preview.condition]
			return (obj and obj.id ~= "" and condition) and rawget(obj, preview.tex) and obj[preview.tex] or "" 
		end
		classdef["Get" .. id] = getter
		table.insert(classdef.properties, table.find(classdef.properties, "id", preview.tex) + 1, {
			category = "Textures", 
			id = id,
			name = preview.id,
			editor = "image",
			default = "",
			dont_save = true,
			img_size = 128,
			img_box = 1,
			base_color_map = not preview.img_draw_alpha_only,
			img_draw_alpha_only = preview.img_draw_alpha_only,
			no_edit = function(self) return getter(self) == "" end,
		})
	end
end

ApplyTerrainPreview(TerrainObj)

function TerrainObj:GetEditorViewPresetPrefix()
	local preview = self:GetBasecolorPreview()
	local preview_path = preview and preview ~= "" and ConvertToOSPath(preview)
	local preview_scale = preview and preview ~= "" and MulDivRound(128, 1000, Max(UIL.MeasureImage(preview))) or 100
	return (preview_path and string.format("<image '%s' %d rgb>", preview_path, preview_scale) or "") .. "<color 128 128 0>" .. self.idx .. "</color> "
end

function TerrainObj:GetError()
	local preset_error =  Preset.GetError(self)
	if not next(self.grass_list) then
		return
	end
	local err = {}
	for _, grlist in ipairs(self.grass_list) do
		local e = grlist:GetError() 
		if e then
			err[#err+1] = e
		end
	end
	if next(err) then
		return (preset_error or "")..table.concat(err, "\n")
	end
	return preset_error
end

----- Filter for the Terrain editor

DefineClass.TerrainFilter = {
	__parents = { "GedFilter" },
	
	properties = {
		{ id = "Idx", editor = "number", default = -1 },
		{ id = "Material", editor = "choice", default = "", items = TerrainMaterials },
	},
}

function TerrainFilter:FilterObject(o)
	if self.Material ~= "" and o.material_name ~= self.Material then
		return false
	end
	if self.Idx ~= -1 and self.Idx ~= o.idx then
		return false
	end
	return true
end

function TerrainFilter:TryReset(ged, op, to_view)
	return false
end
