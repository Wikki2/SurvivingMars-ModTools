DefineClass.TerrainWaterObject = {
	__parents = { "Object", "EditorVisibleObject", "WaterObjProperties" },
	flags = { efMarker = true, cfEditorCallback = true },
	properties = {
		{ category = "Water", id = "wtype",            name = "Water Type",       editor = "number", default = 0 },
		{ category = "Water", id = "original_area",    name = "Saved Area",       editor = "number", default = -1, read_only = true },
		{ category = "Water", id = "applied_area",     name = "Current Area",     editor = "number", default = -1, read_only = true },
		{ category = "Water", id = "spill_avoid",      name = "Spill Avoid",      editor = "bool", 	 default = true, help = "When spilled, try to lower the water level by that much every time before trying to fill again." },
		{ category = "Water", id = "spill_tolerance",  name = "Spill Tolerance",  editor = "number", default = 5, scale = "%", help = "Defines the allowed error in % in the applied water area before adjusting the level.", no_edit = function(self) return not self.spill_avoid end },
		{ category = "Water", id = "planes",           name = "Planes",           editor = "number", default = 0, read_only = true, dont_save = true },
		{ category = "Water", id = "hborder",          name = "Height Border",    editor = "number", default = guim, scale = "m", help = "Height border to adjusting the water level in the post generation step." },
		{ category = "Water", id = "zoffset",          name = "Level Offset",     editor = "number", default = 0, scale = "m", read_only = true },
		{ category = "Water", id = "twbuttons",                                   editor = "buttons", buttons = {{name = "Move To Deepest Spot", func = "MoveToDeepest"}} },
		{ category = "Water", id = "plane_class",      name = "Plane",            editor = "text" },
	},
	radius = 0,
	plane_class = "WaterPlane",
	invalidation_box = false,
	planes_list = false,
}

function TerrainWaterObject:Init()
	local preset = self.waterpreset
	if preset then
		self.waterpreset = false -- reset the value so the setter doesn't do an early exit
		self:Setwaterpreset(preset)
	end
end

function TerrainWaterObject:SetWaterPlanes(planes)
	self.planes_list = planes
end

function TerrainWaterObject:GetWaterPlanes()
	return self.planes_list or {}
end

function TerrainWaterObject:Getplanes()
	return #self:GetWaterPlanes()
end

function TerrainWaterObject:GetMaxColorizationMaterials()
	return 3
end

function TerrainWaterObject:Done(done_map)
	if done_map then return end
	DoneObjects(self:GetWaterPlanes())
	self:SetWaterPlanes(nil)
end

local water_vertices_density = config.WaterVerticesDensity or 1 -- mesh quads per meter
local baseTileDensity = water_vertices_density * const.WaterTileSize / guim -- mesh quads per water tile

function GenerateWaterTileMeshes(size)
	local lods = {}
	local lodLevel = 0
	while true do
		lodLevel = lodLevel + 1
		local tileDensity = baseTileDensity * size / (2 ^ (lodLevel - 1))
		if tileDensity == 0 then
			break
		end
		local vertices = createtable(tileDensity * tileDensity * 3, 0)
		local tc1 = createtable(tileDensity * tileDensity * 2, 0)
		local normals = {0, 0, 1}
		local tangents = {1, 0, 0}
		local binormals = {0, 1, 0}
		local indices = createtable(tileDensity * tileDensity * 6, 0)

		local vcount = 0
		local tcount = 0
		local coef = const.WaterTileSize * size * inv_guim / (2 * tileDensity)
		local z = 0 
		
		for i = -tileDensity, tileDensity, 2 do
			local x = i * coef
			for j = -tileDensity, tileDensity, 2 do
				local y = j * coef
				
				vertices[vcount + 1] = x
				vertices[vcount + 2] = y
				vertices[vcount + 3] = z
		
				tc1[tcount + 1] = x / tileDensity
				tc1[tcount + 2] = y / tileDensity

				vcount = vcount + 3
				tcount = tcount + 2
			end
		end

		local icount = 0

		for i = 0, tileDensity - 1 do
			for j = 0, tileDensity - 1 do
				local topLeft = i * (tileDensity + 1) + j
				local topRight = topLeft + 1
				local bottomLeft = topLeft + (tileDensity + 1)
				local bottomRight = bottomLeft + 1
		
				if (i + j) % 2 == 0 then
					indices[icount + 1] = topLeft
					indices[icount + 2] = bottomLeft
					indices[icount + 3] = topRight
		
					indices[icount + 4] = topRight
					indices[icount + 5] = bottomLeft
					indices[icount + 6] = bottomRight
				else

					indices[icount + 1] = topLeft
					indices[icount + 2] = bottomRight
					indices[icount + 3] = topRight

					indices[icount + 4] = topLeft
					indices[icount + 5] = bottomLeft
					indices[icount + 6] = bottomRight
				end
				icount = icount + 6
			end
		end

		local data = {
			{name = "pos", format = const.fmt_float32_c3, values = vertices},
			{name = "tc1",  format = const.fmt_float32_c2, values = tc1},
			{name = "normal",  format = const.fmt_float32_c3, values = normals, repeat_values = true},
			{name = "tangent",  format = const.fmt_float32_c3, values = tangents, repeat_values = true},
			{name = "binormal",  format = const.fmt_float32_c3, values = binormals, repeat_values = true},
			indices = indices
		}
		local geom = CreateGeomData(data)
		local meshRes = CreateMesh("WaterTile" .. size .. "_" .. lodLevel, false)
		MeshSetGeomData(meshRes, geom)

		lods[lodLevel] = meshRes
	end
	return lods
end

if FirstLoad then
	WaterLodsCache = false
end

function GenerateMeshLods(size, material)
	local lodMeshes = GenerateWaterTileMeshes(size)

	local meshLods = TypeInfo.CreateValue("RCPtr<MeshLodsData>", true)
	--meshLods.lods={{meshes={{mesh = mesh, material = mat}}, maxDistance = i * 500}}
	meshLods:resize("lods", #lodMeshes)

	for i = 1, #lodMeshes do
		meshLods:resize("lods", i, "meshes", 1)
		meshLods:set("lods", i, "maxDistance", i * 500)
		meshLods:set("lods", i, "meshes", 1, "mesh", lodMeshes[i])
		meshLods:set("lods", i, "meshes", 1, "material", material)
	end
	

	return meshLods
end

function OnMsg.EntitiesLoaded()
	if WaterLodsCache then
		return
	end

	WaterLodsCache = {}

	local entity = TerrainWaterObject.plane_class

	local water_entity_mesh_data = GetStateLODMeshData(entity, EntityStates.idle, 0)
	local material_filename = water_entity_mesh_data[1].material
		
	local material_resource_id = ResourceManager.GetResourceID(material_filename)
	local material = ResourceManager.GetResource(material_resource_id)

	local i = 1
	
	local maxWaterTileSize = config.BigWaterTileMaxSize or const.MaxVisibleObjectRadius or (32 * const.HeightTileSize)
	local maxTileScaleRatio = Min(16, 2 ^ LastSetBit(maxWaterTileSize / const.WaterTileSize))
	while i <= maxTileScaleRatio do
		WaterLodsCache[i] = GenerateMeshLods(i, material)
		i = i * 2
	end
	config.BigWaterTileMaxRatio = maxTileScaleRatio
end

function TerrainWaterObject:UpdateWaterTileMesh(obj, size)
	SetRenderingMeshLods(obj, WaterLodsCache[size])
end

function TerrainWaterObject:RecreateWaterObjs(waterTiles)
	local invalidation_box = self.invalidation_box
	if not invalidation_box then
		return
	end
	
	local object_list = self:GetWaterPlanes() or {}
	local prev_count = #object_list
	self:SetWaterPlanes(object_list)
	local x0, y0, z0 = self:GetPosXYZ()
	z0 = (z0 or terrain.GetHeight(self, x0, y0)) + self.zoffset
	local count = 0;
	local wtile = const.WaterTileSize
	for tile, tileSize in pairs(waterTiles) do
		local gridX, gridY = point_unpack(tile)
		local x = MulDivRound(gridX * 2 + tileSize, wtile, 2)
		local y = MulDivRound(gridY * 2 + tileSize, wtile, 2)
		
		count = count + 1
		local plane = object_list[count]
		
		if not plane then
			plane = PlaceObject("WaterObj", { waterpreset = self.waterpreset }, self)
			plane:Setsort_priority(-128)
			object_list[count] = plane
		end
		
		self:UpdateWaterTileMesh(plane, tileSize)
		plane:SetPos(x, y, z0)
	end
	
	for i = prev_count, count + 1, -1 do
		DoneObject(object_list[i])
		object_list[i] = nil
	end
	
	self:WaterPropChanged()
	-- we can't invoke a EditorCallback for placing here, as it triggers a new water update and causes an infinite loop
	if IsEditorActive() then
		XEditorFilters:UpdateObjectList(object_list)
	end
end

function TerrainWaterObject:UpdateGridAndVisuals(avoid_spill, silent_spill)
	local zoffset = self.zoffset
	local max_area = -1
	local zstep = 0
	if avoid_spill then
		zstep = self.spill_avoid and guim / 10 or 0
		max_area = self.original_area
		if max_area > 0 then
			max_area = MulDivRound(max_area, 100 + self.spill_tolerance, 100)
		end
	end
	
	local updatedTiles = {}
	local new_inv_box, applied_area, newZoffset = terrain.UpdateWaterGridFromObject(self, self.wtype, zoffset, max_area, updatedTiles, zstep)
	if not new_inv_box then
		StoreErrorSource(self, "A WaterFill marker didn't generate any water - it's most likely under the terrain.")
	elseif newZoffset ~= zoffset then
		if not silent_spill then
			StoreErrorSource(self, "A WaterFill marker created a map-wide water spill, and needed to be adjusted by the code. Please revise the marker.")
		end
		self.zoffset = newZoffset
	end
	
	local prev_invalid_box = self.invalidation_box
	local invalid_box = false
	if prev_invalid_box and new_inv_box then
		invalid_box = Extend(new_inv_box, prev_invalid_box)
	elseif new_inv_box then
		invalid_box = new_inv_box
	elseif prev_invalid_box then
		invalid_box = prev_invalid_box
	end
	self.invalidation_box = new_inv_box
	self.applied_area = applied_area
	if invalid_box then
		self:RecreateWaterObjs(updatedTiles)
	end
end

function TerrainWaterObject:MoveToDeepest()
	return MoveObjToDeepest2D(self)
end

local WaterPassTypes = {
	{ text = "Impassable" , value = 0 }, -- impassable below certain level from water plane
	{ text = "Passable" , value = 1 },   -- do not affect passability
	{ text = "Water Pass" , value = 2 }, -- special pass type
}


function ApplyAllWaterObjects(map, bbox, avoid_spill)
	map:SuspendPassEdits("ApplyAllWaterObjects")
	if not bbox then
		terrain.ClearWater(map)
		map:MapForEach("map", "TerrainWaterObject", TerrainWaterObject.UpdateGridAndVisuals, avoid_spill)
		terrain.CompactWater(map)
	else
		-- Collect all water objects, whose boxes intersect with the changed terrain height box
		-- AND, recursively, water objects whose boxes intersect with those.
		local water_objs = map:MapGet("map", "TerrainWaterObject")
		local added_objs = {}
		local dirty = true
		while dirty do
			dirty = false
			for _, water_obj in ipairs(water_objs) do
				local inv_box = water_obj.invalidation_box
				if inv_box and not added_objs[water_obj] and bbox:Intersect2D(inv_box) ~= const.irOutside then 
					bbox = AddRects(inv_box, bbox)
					added_objs[water_obj] = true
					dirty = true
				end
			end
		end
		
		-- Then, clear the water grid in the resulting union box, and rebuild all water object within it.
		terrain.ClearWater(map, bbox)
		map:MapForEach(bbox, "TerrainWaterObject", TerrainWaterObject.UpdateGridAndVisuals, avoid_spill)
		terrain.CompactWater(map, bbox)
	end
	
	
	if const.pfWater then
		-- Remember old TerrainWaterMod hashes and boxes
		local old_hashes = table.copy(TerrainWaterModHashes)
		local old_boxes = table.copy(TerrainWaterModOldBoxes)
		-- Apply all TerrainWaterMod objects to the water grid, calculate new hashes
		map:MapForEach("map", "TerrainWaterMod", nil, nil, const.gofPermanent, function(water_mod)
			if IsKindOf(water_mod, "HorizonWater") then
				return
			end
			terrain.MarkWaterArea(map, water_mod, water_mod.Passability)
			water_mod:UpdatePassabilityHash()
		end)
		-- Rebuild passability for all objects for which the PassabilityHash changed (including newly appeared and deleted objects)
		for obj, hash in pairs(TerrainWaterModHashes) do
			local old_hash = old_hashes[obj]
			if old_hash ~= hash then
				map:RebuildGrids(obj:GetObjectBBox())
				if old_hash then
					map:RebuildGrids(old_boxes[obj])
				end
			end
			old_hashes[obj] = nil
		end
		for obj, hash in pairs(old_hashes) do
			map:RebuildGrids(old_boxes[obj])
		end
	end
	
	map:ResumePassEdits("ApplyAllWaterObjects")
end

function OnMsg.EditorCallback(id, objects, ...)
	if id == "EditorCallbackMove" or id == "EditorCallbackPlace" or id == "EditorCallbackClone" or id == "EditorCallbackDelete" then
		objects = table.ifilter(objects, function(i, obj) return obj:IsKindOf("TerrainWaterObject") end)
		local bbox
		for _, obj in ipairs(objects) do
			local inv_box = obj.invalidation_box
			if inv_box then 
				bbox = AddRects(inv_box, bbox or empty_box)
			else
				ApplyAllWaterObjects(CurrentMap)
				return
			end
		end
		if bbox then
			ApplyAllWaterObjects(CurrentMap, bbox)
		end
	end
end

function SaveTerrainWaterObjArea(map, hm)
	local markers = Maps[map]:MapGet("map", "TerrainWaterObject")
	if #markers == 0 then
		return
	end
	for _, m in ipairs(markers) do
		m.original_area = m.applied_area
	end
end


function OnMsg.NewMapLoaded(map, mapdata)
	ApplyAllWaterObjects(map)
end

function OnMsg.Autorun()
	CObjectAllowedMembers.waterpreset = true
end

DefineClass.WaterObjProperties = {
	__parents = {"PropertyObject",  "ColorizableObject" },

	properties = {
		{ category = "Colorization Palette", id = "ColorizationPalette", editor = false },
		{ category = "Water", id = "waterpreset", name = "Water preset", editor = "preset_id", preset_class = "WaterObjPreset", autoattach_prop = true, }
	},
	ColorizationPalette = "",
	waterpreset = "Water_Default",
}

function WaterObjProperties:GetMaxColorizationMaterials()
	return 3
end

local water_obj_prop_ids
function WaterObjProperties:Setwaterpreset(value)
	if self.waterpreset == value then
		return
	end
	self.waterpreset = value
	local props_values = WaterObjPresets[value]
	if not props_values then return end
	for _, id in ipairs(water_obj_prop_ids) do
		self:SetProperty(id, props_values:GetProperty(id))
	end
	if props_values:AreColorsModified() then
		self:SetColorization(props_values)
	end
	self:WaterPropChanged()
end

function WaterObjProperties:WaterPropChanged()
end

function WaterObjProperties:ColorizationReadOnlyReason()
	return self.waterpreset and self.waterpreset ~= "" and "Object is WaterObj and waterpreset is set to a valid value." or false
end

function WaterObjProperties:ColorizationPropsDontSave(i)
	return self.waterpreset and self.waterpreset ~= ""
end


--------- WaterObj to inherit from for the planes ----------------

-- Will not be persisted in saved games!!!

DefineClass.WaterObj = {
	__parents = { "CObject", "ComponentCustomData", "WaterObjProperties" },

	flags = {
		cfWaterObj = true, efSelectable = false,
	},
	properties = {
		{ id = "ColorModifier", editor = "rgbrm", default = RGB(100, 100, 100),
			read_only = function(obj) return (obj.waterpreset or "") ~= "" end,
			dont_save = function(obj) return (obj.waterpreset or "") ~= "" end,
		},
	},
	
	fade_category = "Never",
}


-- Do not reorder; Just rename
local property_names = {
	"Water Flow Speed",
	"Foam Spread",
	"Foam Intensity",
	"Water Flow Turbulence",
	"Wave Normal Tiling",
	"Wave Normal Intensity",
	"Specular Contribution",
	"Env Refl Contribution",
	"Color Depth Gradient",
	"Opacity Depth Gradient",
	"Opacity Depth Scale",
	"Foam Tiling",
	"Wave Displacement Tiling",
	"Wave Displacement Intensity"
}
assert(#property_names == 4 * 3 + 2)
water_obj_prop_ids = {
	"ColorModifier"
}
for i = 1, 14 do
	local int_offset = (i - 1) / 4
	local ccd = 3 + int_offset
	local bit_offset = ((i - 1) % 4) * 8
	local mask = 0xFF
	if i == 13 or i == 14 then
		int_offset = 3
		ccd = 6
		bit_offset = (i - 13) * 16
		mask = 0xFFFF
	end
	local id = "WaterParam" .. i
	table.insert(WaterObjProperties.properties, {
		id = id, editor = "number",
		slider = true, min = 0, max = mask, scale = mask,
		default = 0, name = property_names[i], category = "Water",
		read_only = function(obj) return (obj.waterpreset or "") ~= "" end,
		dont_save = function(obj) return (obj.waterpreset or "") ~= "" end,
	})
	WaterObj["Get" .. id] = function(self)
		return (self:GetCustomData(ccd) >> bit_offset) & mask
	end
	WaterObj["Set" .. id] = function(self, value)
		value = value & mask
		local old = self:GetCustomData(ccd) & ~(mask << bit_offset)
		self:SetGameFlags(const.gofDirtyVisuals)
		local result = self:SetCustomData(ccd, old | (value << bit_offset))
		self:WaterPropChanged()
		return result
	end

	table.insert(water_obj_prop_ids, id)

	if not WaterObjProperties[id] then
		WaterObjProperties[id] = 0
	end
	WaterObjProperties["Get" .. id] = function(self)
		return self[id]
	end
	WaterObjProperties["Set" .. id] = function(self, value)
		self[id] = value
	end
end

function WaterObjProperties:OnEditorSetProperty(prop_id, old_value, ged)
	if table.find(water_obj_prop_ids, prop_id) then
		self:WaterPropChanged()
	end
	if string.starts_with(prop_id, "EditableColor") or string.starts_with(prop_id, "EditableRoughness") or string.starts_with(prop_id, "EditableMetallic") then
		self:WaterPropChanged()
	end
end

function TerrainWaterObject:WaterPropChanged()
	for _, plane in ipairs(self:GetWaterPlanes()) do
		for _, id in ipairs(water_obj_prop_ids) do
			plane:SetProperty(id, self:GetProperty(id))
		end
		plane:SetColorization(self)
	end
end

DefineClass.WaterObjPreset = {
	__parents = {"Preset", "WaterObjProperties"},
	properties = {
		{id = "ColorModifier", editor = "rgbrm", default = RGB(100, 100, 100) },
		{id = "waterpreset", editor = false,},
	},
	waterpreset = false,
	GlobalMap = "WaterObjPresets",
	EditorMenubarName = "Water presets",
	EditorMenubar = "Editors.Art",
	EditorIcon = "CommonAssets/UI/Icons/blood drink drop water.png",
}

function WaterObjPreset:WaterPropChanged()
	local patchWaterProps = function(obj) 
		if obj.waterpreset == self.id then
			obj:Setwaterpreset(false)
			obj:Setwaterpreset(self.id)
			ObjModified(obj)
		end
	end
	CurrentMap:MapForEach("map", "TerrainWaterObject", patchWaterProps)
	CurrentMap:MapForEach("map", "IndependentWaterPlane", patchWaterProps)
	if IsValid(CurrentMap.HorizonWaterObj) then
		patchWaterProps(CurrentMap.HorizonWaterObj)
	end

	for obj in pairs(GedObjects) do
		if IsKindOf(obj, "GedMultiSelectAdapter") then
			ObjModified(obj)
		end
	end
end

function WaterObjPreset:OnPresetIdNew(water_obj)
	if not IsKindOf(water_obj, "WaterObjProperties") then return end
	for _, id in ipairs(water_obj_prop_ids) do
		self:SetProperty(id, water_obj:GetProperty(id))
	end
	if water_obj:AreColorsModified() then
		self:SetColorization(water_obj)
	end
end

function AdjustTerrainWaterObjLevels(hm, map, markers)
	markers = markers or Maps[map]:MapGet("map", "TerrainWaterObject")
	if #markers == 0 then
		return
	end
	terrain.ClearWater(map)
	for _, m in ipairs(markers) do
		m:UpdateGridAndVisuals(true, true)
	end
end

function PlaceWaterMarkers(water_mask, height_grid, map)
	if not water_mask or not height_grid then
		return "Missing input grids!"
	end
	map = ResolveMap(map)
	local mw, mh = map:GetMapSize()
	local gw, gh = water_mask:size()
	local tile = mw / gw
	local preset = map.mapdata.SeaPreset
	local level = map.mapdata.SeaLevel
	if level == 0 then
		return false, "Map Sea Level should be set!"
	end
	local min_dist = map.mapdata.SeaMinDist
	local min_grid_dist = min_dist / tile
	local min_area = min_grid_dist * min_grid_dist * 22 / 7
	local zone_map = GridRepack(water_mask, "u", 16, true)
	local zones = GridEnumZones(zone_map, min_area)
	local level_mask = GridDest(zone_map)
	local level_dist = GridRepack(level_mask, "f", 32, true)
	local height_mask = GridRepack(height_grid, "f", 32, true)
	GridMulDivAdd(height_mask, -1, 1, level / const.TerrainHeightScale)
	GridMask(height_mask, 0, max_int)
	local flags = const.gofGenerated | const.gofPermanent
	local visible = IsEditorActive()
	local deleted_count = map:MapDelete("map", "WaterFillBig", nil, nil, const.gofGenerated)
	for i=1,#zones do
		local zone = zones[i]
		assert(zone.size >= min_area)
		GridMask(zone_map, level_mask, zone.level)
		GridFrame(level_mask, 1, 0)
		GridRepack(level_mask, level_dist)
		GridAnd(level_dist, height_mask)
		GridDistance(level_dist, tile)
		local minv, maxv, minp, maxp = GridMinMax(level_dist, true)
		if maxv > min_dist then
			local wobj = WaterFillBig:new(nil, map)
			wobj:SetGameFlags(flags)
			wobj:SetVisible(visible)
			maxp = maxp * tile
			maxp = maxp:SetZ(level)
			wobj:SetPos(maxp)
			wobj:Setwaterpreset(preset)
			--DbgAddCircle(maxp, maxv) DbgAddVector(maxp, 100*guim)
		end
	end
end

function MoveObjToDeepest2D(obj)
	local step = const.HeightTileSize / 2
	local x0, y0, z0 = obj:GetVisualPosXYZ()
	local GetHeight = terrain.GetHeight
	local bbox = GetMapBox(obj)
	local Point2DInside = bbox.Point2DInside
	local x, y = x0, y0
	local zt = GetHeight(obj, x, y)
	local steps = 0
	while true do
		local xt, yt
		for dy = -step,step,step do
			local yi = y + dy
			for dx = -step,step,step do
				local xi = x + dx
				local zi = Point2DInside(bbox, xi, yi) and GetHeight(obj, xi, yi) or zt
				if zi < zt then
					xt, yt, zt = xi, yi, zi
				end
			end
		end
		if not xt then
			break
		end
		x, y = xt, yt
		steps = steps + 1
	end
	if steps > 0 then
		obj:SetPos(x, y, z0)
		--print("Deepest location found in", steps, "steps")
	end
end

function MoveWaterfillMarkersToDeepest2D(objs)
	for _, obj in ipairs(objs) do
		if IsKindOf(obj, "TerrainWaterObject") then
			MoveObjToDeepest2D(obj)
		end
	end
end

----

function OnMsg.ClassesGenerate()
	AppendClass.MapDataPreset = { properties = {
		{ category = "Water Flow", id = "FlowType",     name = "Water Flow Type",    editor = "choice",     default = "", items = { "", "river", "sea" }, },
		{ category = "Water Flow", id = "FlowGrid",     name = "Water Flow Grid",    editor = "number",     default = 512 },
		{ category = "Water Flow", id = "FlowStart",    name = "Water Flow Origins", editor = "point_list", default = false, item_default = point20, scale = "m", min = 0, buttons = {{"Show", "ShowRiverStart"}}, no_edit = PropChecker("FlowType", ""), help = "Global water flow start" },
	}}
end

----

if const.pfWater then

-- A base class for the objects that modify the water grid, and need to be reapplied to it when rebuilding the water grid
-- Also, ApplyAllWaterObjects call RebuildGrids for such objects when a certain hash changes (see below), in order to rebuild passability
DefineClass.TerrainWaterMod = {
	__parents = { "Object" },
	flags = { cfEditorCallback = true },
	properties = {
		{ id = "Passability", editor = "dropdownlist", default = 1, items = WaterPassTypes },
	},
}

AppendClass.WaterObj = {
	__parents = { "TerrainWaterMod" },
	flags = {
		gofGhostMapObject = false,
	},
}

if FirstLoad then
	TerrainWaterModHashes = setmetatable({}, weak_keys_meta)
	TerrainWaterModOldBoxes = setmetatable({}, weak_keys_meta)
end

-- ApplyAllWaterObjects call RebuildGrids for such objects when a certain hash changes (see below), in order to rebuild passability

function TerrainWaterMod:SetPassability(value)
	self.Passability = value
	if not IsChangingMap() then
		DelayedCall(self:GetMap(), 0, ApplyAllWaterObjects, self)
	end
end

function TerrainWaterMod:UpdatePassabilityHash()
	TerrainWaterModHashes[self] = xxhash(self:GetPos(), self.Passability)
	TerrainWaterModOldBoxes[self] = self:GetObjectBBox()
end

function TerrainWaterMod:Done()
	TerrainWaterModHashes[self] = nil
	TerrainWaterModOldBoxes[self] = nil
end

end -- const.pfWater

MapVar("HorizonWaterObj", false)

function PlaceHorizonWater(map)
	if map.mapdata.GameLogic and map.mapdata.SeaPreset and not IsValid(map.HorizonWaterObj) then
		local obj = PlaceObject("HorizonWater", nil, map)
		map.HorizonWaterObj = obj
		obj:Setwaterpreset(map.mapdata.SeaPreset)
		obj:SetCustomData(7, map.mapdata.SeaLevel)
		obj:Setsort_priority(-127)
		map.g_CameraObj:Attach(obj)
	end
end

function OnMsg.NewMapLoaded(map)
	PlaceHorizonWater(map)
end

function OnMsg.LoadGame()
	for _, map in ipairs(Maps) do
		PlaceHorizonWater(map)
	end
end

function SavegameFixups.RemoveHorizonIfNoPreset2()
	for _, map in ipairs(Maps) do
		local obj = map:MapGetFirst("map", "HorizonWater")
		if not map.mapdata.SeaPreset then
			DoneObject(obj)
		else 
			map.HorizonWaterObj = obj
		end
	end
end

function SavegameFixups.RestoreWaterGrid()
	for _, map in ipairs(LoadedMaps) do
		ApplyAllWaterObjects(map)
	end
end

-- WaterObj but with :Init so it can be freely placed by the autoattach system.

DefineClass.IndependentWaterPlane = {
	__parents = {"WaterObj", "Object"},

}

function IndependentWaterPlane:Init()
	local preset = self.waterpreset
	if preset then
		self.waterpreset = false -- reset the value so the setter doesn't do an early exit
		self:Setwaterpreset(preset)
	end
end