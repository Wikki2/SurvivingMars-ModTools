-- compatibility
DefineClass.Marker = {
	__parents = { "MarkerInfo" },
	properties = {
		{ id = "data", editor = "prop_table", default = false, read_only = true },
		{ id = "data_version", editor = "text", default = "", read_only = true },
	},
	StoreAsTable = false,
}

function Marker:__fromluacode(table)
	local obj = InitDone.__fromluacode(self, table)
	obj:Register()
	return obj
end

----

DefineClass.MarkerInfo = {
	__parents = { "InitDone" },

	properties = {
		{ id = "name", name = "Name", editor = "text", read_only = true, default = false, },
		{ id = "type", editor = "text", default = "", read_only = true },
		{ id = "map", editor = "text", default = "", read_only = true },
		{ id = "handle", editor = "number", default = false, read_only = true, buttons = {{name = "Teleport", func = "ViewMarker"}}},
		{ id = "pos", editor = "point", default = point(-1,-1)},
		{ id = "marker", editor = "text", default = "", read_only = true },
	},
	StoreAsTable = true,
}

if FirstLoad or ReloadForDlc then
	Markers = {}
	MarkersByType = {}
end

function MarkerInfo:Register()
	local name = self.name or ""
	if name == "" then 
		return
	end
	local markers = Markers
	local old = markers[name]
	if old then
		if old == self then
			return
		end
		StoreErrorSource(self:GetMarkerObj() or self, "Duplicating an existing marker")
		StoreErrorSource(old:GetMarkerObj() or self, "Duplicated existing marker")
		old:delete()
	end
	markers[name] = self
	local marker_list = MarkersByType[self.type]
	if not marker_list then
		marker_list = {}
		MarkersByType[self.type] = marker_list
		MarkersByType[#MarkersByType + 1] = marker_list
	end
	marker_list[#marker_list + 1] = self
end

function MarkerInfo:Unregister()
	if Markers[self.name] then
		Markers[self.name] = nil
		table.remove_value(MarkersByType[self.type], self)
	end
end

local function GetMarkerGroupName(group)
	return group[1] and group[1].type or ""
end

local function SortMarkers()
	table.sort(MarkersByType, function(g1, g2)
		return CmpLower(GetMarkerGroupName(g1), GetMarkerGroupName(g2))
	end)
	for _, list in ipairs(MarkersByType) do
		table.sort(list, function(m1, m2)
			return CmpLower(m1.name, m2.name)
		end)
	end
end

function OnMsg.DataChanged(classes)
	if not classes then
		SortMarkers()
	end
end

function MarkerInfo:GetEditorView()
	return self.name
end

function MarkerInfo:Init()
	self:Register()
end

function MarkerInfo:Done()
	self:Unregister()
end

function MarkerInfo:GetMarkerObj()
	return HandleToObject[self.handle]
end

function MarkerInfo:GetProperties()
	local properties = self.properties
	local marker_def = g_Classes[self.marker]
	if not marker_def then
		return properties
	end
	local marker_props = table.ifilter(marker_def.properties, "storage", "mapdata")
	marker_def.AppendMarkerInfoProperties(self, marker_props)
	return table.imerge(properties, marker_props)
end

function DeleteMapMarkers(map)
	if map.mapdata.LockMarkerChanges then
		print("Marker changes locked!")
		return 0
	end

	local deleted = 0
	local map_name = map.name
	for name, marker in pairs(Markers) do
		if marker.map == map_name then
			marker:delete()
			deleted = deleted + 1
		end
	end
	if deleted > 0 then
		ObjModified(MarkersByType)
	end
	return deleted
end

function RebuildMapMarkers(map)
	local t = GetPreciseTicks()
	Msg("MarkersRebuildStart", map)
	local deleted = DeleteMapMarkers(map)
	local count = map:MapForEach("map", "MapMarkerObj", nil, nil, const.gofPermanent, function(obj)
		obj:CreateMarker()
	end)
	Msg("MarkersRebuildEnd", map)
	if deleted == 0 and count == 0 then
		return
	end
	SortMarkers()
	ObjModified(MarkersByType)
	if map.mapdata.LockMarkerChanges then
		print("Marker changes locked!")
		return
	end

	local map_name = map.name
	local markers = {}
	for _, list in ipairs(MarkersByType) do
		for _, marker in ipairs(list) do
			if marker.map == map_name then
				markers[#markers + 1] = marker
			end
		end
	end
	map.mapdata.markers = markers
	Msg("MarkersChanged", map)
	DebugPrint(string.format("%d map markers rebuilt in %d ms\n", count, GetPreciseTicks() - t))
end

OnMsg.SaveMap = RebuildMapMarkers

----

function GedMarkersTree(obj, filter, format)
	format = format and format ~= "" and T{format} or nil
	local group_format = function(group, displayed_in_group) return string.format("%s <color 75 105 198>(%d)", GetMarkerGroupName(group), displayed_in_group) end
	local tree = {}
	if filter then
		filter:PrepareForFiltering()
	end
	local total_displayed_items = 0
	for i, group in ipairs(obj) do
		local tree_group = {}
		local displayed_in_group = 0
		for j, marker in ipairs(group) do
			local item = {
				id = tostring(marker),
				name = format and GedTranslate(format, marker, not "check") or marker.name,
			}
			if filter and not filter:FilterObject(preset) then
				item.filtered = true
			else
				displayed_in_group = displayed_in_group + 1
			end
			tree_group[j] = item
		end
		tree_group.name = group_format(group, displayed_in_group)
		tree_group.collapsed = GedTreePanelCollapsedNodes[group]
		tree_group.id = tostring(group)
		tree_group.filtered = filter and displayed_in_group == 0
		total_displayed_items = total_displayed_items + displayed_in_group
		tree[i] = tree_group
	end
	if filter then
		filter:DoneFiltering(total_displayed_items)
	end
	return tree
end

function GedMarkerSave(ged, marker)
	local data = MapData[marker.map]
	if not data then return end
	for _, map in ipairs(LoadedMaps) do
		local objs = map.MarkerObjs and map.MarkerObjs[marker.name]
		for _, obj in ipairs(objs) do
			if marker == obj:GetMarker() then
				obj:ApplyMarkerInfo(marker)
				ObjModified(obj)
			end
		end
	end
	WaitSaveOp(function()
		MapDataPreset:SavePresets({data}, "by_user_request", ged)
	end)
end

function OpenMarkerViewer()
	OpenGedApp("GedMarkerViewer", MarkersByType)
end

----

DefineClass.MarkerBase = {
	__parents = { "CObject", "EditorObject", "EditorCallbackObject" },
	flags = { efMarker = true },
}

MapVar("MarkerObjs", false)
	
DefineClass.MapMarkerObj = {
	__parents = { "Object", "MarkerBase", "MinimapObject", "EditorTextObject" },
	properties = {
		{ category = "Gameplay", id = "MarkerName", name = "Marker Name", editor = "text", default = "" },
	},
	marker_type = "",
	marker_name = false,
	editor_text_member = "MarkerName",
	AppendMarkerInfoProperties = empty_func,
}

function MapMarkerObj:GetMarker()
	return Markers[self.MarkerName]
end

function MapMarkerObj:ApplyMarkerInfo(data)
	if not data then return end
	for _, prop in ipairs(self:GetProperties()) do
		if prop.storage == "mapdata" then
			local prop_id = prop.id
			self:SetProperty(prop_id, data[prop_id])
		end
	end
end

function MapMarkerObj:FillMarkerInfo(data)
	for _, prop in ipairs(self:GetProperties()) do
		if prop.storage == "mapdata" then
			local prop_id = prop.id
			local value = self:GetProperty(prop_id)
			if not self:IsDefaultPropertyValue(prop_id, prop, value) then
				data[prop_id] = value
			end
		end
	end
end

function MapMarkerObj:SetMarkerName(name)
	name = name or ""
	local prev_name = self.MarkerName
	if name == prev_name then
		return
	end
	local map = self:GetMap()
	if prev_name ~= "" and map.MarkerObjs then
		table.remove_value(map.MarkerObjs[prev_name], self)
	end
	self.MarkerName = name ~= "" and name or nil
	if name ~= "" then
		map.MarkerObjs = table.create_add_named_list(map.MarkerObjs, name, self)
	end
end

function MapMarkerObj:PostLoad()
	self:ApplyMarkerInfo(self:GetMarker())
end

function MapMarkerObj:VisibleOnMinimap()
	return self.MarkerName ~= ""
end

function MapMarkerObj:SetMinimapRollover()
	self.minimap_rollover = nil -- resetting to the default value
end

local marker_types
function MapMarkerTypes()
	if not marker_types then
		marker_types = {}
		ClassDescendants("MapMarkerObj", function(name, def)
			marker_types[def.marker_type] = true
		end)
		marker_types = table.keys(marker_types, true)
	end
	return marker_types
end

function MapMarkerNames(marker_type)
	local markers = {}
	for _, list in ipairs(MarkersByType) do
		if #list > 0 and (not marker_type or marker_type == list[1].type) then
			for _, marker in ipairs(list) do
				markers[marker.name] = true
			end
		end
	end
	return table.keys(markers, true)
end

local ResolveMap = ResolveMap
function GetMapMarkers(map, name)
	map = ResolveMap(map)
	local markers = map and map.MarkerObjs
	markers = markers and markers[name]
	return #markers > 0 and markers
end

function GetMapMarker(map, name)
	map = ResolveMap(map)
	local markers = map and map.MarkerObjs
	markers = markers and markers[name]
	return markers and markers[1]
end


DefineClass.ScriptGetMapMarkers = {
	__parents = { "ScriptValue", },
	
	properties = {
		{ id = "MarkerType", name = "Marker Type", editor = "choice", default = false, items = MapMarkerTypes, },
		{ id = "MarkerName", name = "Marker Name", editor = "choice", default = false, items = function(self) return MapMarkerNames(self.MarkerType) end, },
	},
		
	Params = "Map:MapOrMapObject",
	ReturnTypes = "{MapObject}?",

	EditorSubmenu = "Values",
	EditorName = "Map markers",
	EditorView = Untranslated("Map markers <MarkerName>"),
	CodeTemplate = "GetMapMarkers($self.Param1, self.MarkerName)"
}


DefineClass.ScriptGetMapMarker = {
	__parents = { "ScriptValue", },
	
	properties = {
		{ id = "MarkerType", name = "Marker Type", editor = "choice", default = false, items = MapMarkerTypes, },
		{ id = "MarkerName", name = "Marker Name", editor = "choice", default = false, items = function(self) return MapMarkerNames(self.MarkerType) end, },
	},
		
	Params = "Map:MapOrMapObject",
	ReturnTypes = "MapObject?",

	EditorSubmenu = "Values",
	EditorName = "Map Marker by name",
	EditorView = Untranslated("Map marker '<MarkerName>'"),
	CodeTemplate = "GetMapMarker($self.Param1, self.MarkerName)"
}



function MapMarkerObj:CreateMarker()
	if self:GetGameFlags(const.gofGenerated) ~= 0 then
		return
	end
	local map = self:GetMap()
	if map.mapdata.LockMarkerChanges then
		print("Marker changes locked!")
		return
	end
	local marker_name = self.MarkerName
	if marker_name == "" then return end
	local data = {
		name = marker_name,
		type = self.marker_type,
		map = map.name,
		handle = self.handle,
		pos = self:GetPos(),
		marker = self.class
	}
	self:FillMarkerInfo(data)
	return MarkerInfo:new(data)
end

----

DefineClass.PlayableAreaMarker = {
	__parents = { "EditorMarker" },
	entity = "WayPointBig",
	properties = {
		{ category = "Gameplay", id = "Area", name = "Area", editor = "point", default = point(20 * guim, 20 * guim),
			scale = "m", helper = "terrain_rect", terrain_rect_color = RGBA(64, 196, 0, 96),
			terrain_rect_step = guim / 2, terrain_rect_zoffset = guim / 4,
			terrain_rect_depth_test = true, terrain_rect_grid = true,
		},
	},
}

function PlayableAreaMarker:GameInit()
	Maps[self]:SetPlayArea(self:GetBBox())
end

function PlayableAreaMarker:GetBBox()
	local bbox
	local x, y = self:GetVisualPosXYZ()
	local w, h = self.Area:xy()
	
	return box(x - w / 2, y - h / 2, x + w / 2, y + h / 2)
end

function PlayableAreaMarker:SetPos(pos, ...)
	EditorMarker.SetPos(self, pos, ...)
end

local box40 = box(0, 0, 0, 0)

function PlayableAreaMarker:Done(done_map)
	if done_map then return end
	local marker = self:MapGetFirst(true, "PlayableAreaMarker", function(marker) return marker ~= self end)
	if marker then
		Maps[self]:SetPlayArea(marker:GetBBox())
	else
		Maps[self]:SetPlayArea()
	end
end

function PlayableAreaMarker:SetArea(area)
	self.Area = area
	Maps[self]:SetPlayArea(self:GetBBox())
end

function OnMsg.ValidateMap(map, mapdata)
	local markers = map:MapGet(true, "PlayableAreaMarker")
	if #markers > 1 then
		for _, marker in ipairs(markers) do
			StoreErrorSource(marker, "PlayableAreaMarker should be max 1 per map!")
		end
	end
end

function ViewMarker(root, marker, prop_id, ged)
	local map = marker.map
	local handle = marker.handle
	EditorWaitViewMapObjectByHandle(marker.handle, marker.map, ged)
end

function ViewMarkerProp(editor_obj, obj, prop_id)
	local name = obj[prop_id]
	local marker = Markers[name]
	if marker then
		ViewMarker(editor_obj, marker)
	end
end

DefineClass.PosMarkerObj = { 
	__parents = { "MapMarkerObj", "EditorVisibleObject", "StripCObjectProperties" },
	entity = "WayPoint",
	marker_type = "pos",
	flags = { efCollision = false, efApplyToGrids = false, },
}

----

DefineClass.EditorMarker = {
	__parents = { "Object", "MarkerBase", "EditorVisibleObject", "EditorTextObject", "EditorColorObject", },
	
	properties = {
		{ id = "DetailClass", name = "Detail Class", editor = "dropdownlist", default = "From Entity",
			items = {{text = "From Entity", value = 0}}, no_edit = true
		},
	},
	
	flags = { efWalkable = false, efCollision = false, efApplyToGrids = false },
	entity = "WayPoint",
}

----

DefineClass.RadiusMarker = {
	__parents = { "MarkerBase", "EditorColorObject", "EditorSelectedObject" },
	editor_color = RGB(150, 150, 0),
	radius_mesh = false,
	radius_last = 0,
	radius_show = false,
	radius_prop = false,
	show_radius_on_select = false,
}

function RadiusMarker:EditorSelect(selected)
	if self.show_radius_on_select then
		self:ShowRadius(selected)
	end
end

function RadiusMarker:GetMeshRadius()
	return self.radius_prop and self[self.radius_prop]
end

function RadiusMarker:GetMeshColor()
	return self.editor_color
end

function RadiusMarker:UpdateMeshRadius()
	local radius = self.radius_show and self:GetMeshRadius() or 0
	if radius <= 0 then
		DoneObject(self.radius_mesh)
		self.radius_mesh = nil
		return
	end
	if self.radius_last ~= radius or not IsValid(self.radius_mesh) then
		local radius_mesh = CreateCircleProcMesh(self, radius * inv_guim, self:GetMeshColor())
		self:Attach(radius_mesh)
		DoneObject(self.radius_mesh)
		self.radius_mesh = radius_mesh
		self.radius_last = radius
	end
end

function RadiusMarker:ShowRadius(show)
	self.radius_show = show or nil
	self:UpdateMeshRadius()
end

function RadiusMarker:EditorEnter(...)
	if not self.show_radius_on_select or editor.IsSelected(self)  then
		self:ShowRadius(true)
	end
end

function RadiusMarker:EditorExit(...)
	self:ShowRadius(false)
end

function RadiusMarker:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == self.radius_prop then
		self:UpdateMeshRadius()
	end
end

----

DefineClass.EnumMarker = {
	__parents = { "RadiusMarker", "EditorTextObject" },
	properties = {
		{ category = "Enum", id = "EnumClass",      name = "Class",      editor = "text",       default = false, help = "Accept children from the given class only" },
		{ category = "Enum", id = "EnumCollection", name = "Collection", editor = "bool",       default = false, help = "Use the marker's collection to filter children" },
		{ category = "Enum", id = "EnumRadius",     name = "Radius",     editor = "number",     default = 64*guim, scale = "m", min = 0, max = function(self) return self.EnumRadiusMax end, slider = true, help = "Max children distance" },
		{ category = "Enum", id = "EnumInfo",       name = "Objects",    editor = "prop_table", default = false, read_only = true, dont_save = true, lines = 3, indent = "" },
	},
	editor_text_color = white,
	editor_color = white,
	radius_prop = "EnumRadius",
	children_highlight = false,
	EnumRadiusMax = 64*guim,
}

function EnumMarker:GetEnumInfo()
	local class_to_count = {}
	for _, obj in ipairs(self:GatherObjects()) do
		if IsValid(obj) then
			class_to_count[obj.class] = (class_to_count[obj.class]or 0) + 1
		end
	end
	return class_to_count
end

function EnumMarker:HightlightObjects(enable)
	local prev_highlight = self.children_highlight
	if not enable and not prev_highlight then
		return
	end
	for _, obj in ipairs(prev_highlight) do
		if IsValid(obj) then
			ClearColorModifierReason(obj, "EnumMarker")
		end
	end
	self.children_highlight = enable and self:GatherObjects() or nil
	for _, obj in ipairs(self.children_highlight) do
		SetColorModifierReason(obj, "EnumMarker", white)
	end
	return prev_highlight
end

function EnumMarker:EditorSelect(selected)
	if IsValid(self) then
		self:HightlightObjects(selected)
	end
	return RadiusMarker.EditorSelect(self, selected)
end

function EnumMarker:GatherObjects(radius)
	radius = radius or self.EnumRadius
	local collection = self:GetCollectionIndex()
	if not self.EnumCollection then
		return self:MapGet(self, radius, "attached", false, self.EnumClass or nil)
	elseif collection == 0 then
		return self:MapGet(self, radius, "attached", false, "collected", false, self.EnumClass or nil)
	else
		return self:MapGet(self, radius, "attached", false, "collection", collection, self.EnumClass or nil)
	end
end

function EnumMarker:GetError()
	if self.EnumRadius ~= self.EnumRadiusMax then
		local t1 = self:GatherObjects() or ""
		local t2 = self:GatherObjects(self.EnumRadiusMax) or ""
		if #t1 ~= #t2 then
			return "Not all collection objects are inside the enum radius!"
		end
	end
end

----

MapVar("ForcedImpassableMarkers", false)

DefineClass.ForcedImpassableMarker = {
	__parents = { "EditorMarker", "EditorSelectedObject", "EditorCallbackObject" },
	properties = {
		{ category = "Area", id = "SizeX", editor = "number", default = 0, scale = "m", min = 0 },
		{ category = "Area", id = "SizeY", editor = "number", default = 0, scale = "m", min = 0 },
		{ category = "Area", id = "SizeZ", editor = "number", default = 0, scale = "m", min = 0 },
	},
	editor_color = RGB(255, 0, 0),
	editor_text_color = white,
	mesh_obj = false,
	area = false,
}

function ForcedImpassableMarker:Init()
	local map = self:GetMap()
	if not map.ForcedImpassableMarkers then
		map.ForcedImpassableMarkers = {}
	end
	self:SetColorModifier(self.editor_color)
	table.insert(map.ForcedImpassableMarkers, self)
end

function ForcedImpassableMarker:EditorGetText()
	return self.class
end

function ForcedImpassableMarker:Done(done_map)
	if done_map then return end
	local map = self:GetMap()
	table.remove_value(map.ForcedImpassableMarkers, self)
	if self.area then
		map:RebuildGrids(self.area)
	end
end

function ForcedImpassableMarker:GetArea()
	if not self.area then
		if self:IsValidPos() then
			local posx, posy, posz = self:GetVisualPosXYZ()
			local sizex, sizey, sizez = self.SizeX, self.SizeY, self.SizeZ
			if sizez > 0 then
				-- clear terrain and slab passability inside the box
				self.area = box(
					posx - sizex/2,
					posy - sizey/2,
					posz - sizez/2,
					posx + sizex/2 + 1,
					posy + sizey/2 + 1,
					posz + sizez/2 + 1)
			else
				-- clear terrain only passability inside the 2D box
				self.area = box(
					posx - sizex/2,
					posy - sizey/2,
					posx + sizex/2 + 1,
					posy + sizey/2 + 1)
			end
		else
			self.area = box()
		end
	end
	return self.area
end

function OnMsg.OnPassabilityRebuilding(map, clip)
	for i, marker in ipairs(map.ForcedImpassableMarkers) do
		local bx = marker:GetArea()
		if clip:Intersect2D(bx) ~= const.irOutside then
			terrain.ClearPassabilityBox(map, bx)
		end
	end
end

function ForcedImpassableMarker:ShowArea(show)
	DoneObject(self.mesh_obj)
	self.mesh_obj = nil
	if show then
		self.mesh_obj = PlaceBoxProc(self, self:GetArea(), self.editor_color, false, "depth test")
		self:Attach(self.mesh_obj)
	end
end

function ForcedImpassableMarker:EditorSelect(selected)
	self:ShowArea(selected)
end

function ForcedImpassableMarker:RebuildArea()
	local map = self:GetMap()
	map:SuspendPassEdits("ForcedImpassableMarker")
	if self.area then
		map:RebuildGrids(self.area)
		self.area = false
	end
	map:RebuildGrids(self:GetArea())
	map:ResumePassEdits("ForcedImpassableMarker")
	if self.mesh_obj then
		self:ShowArea(true)
	end
end

function ForcedImpassableMarker:EditorCallbackPlace()
	self:RebuildArea()
end

function ForcedImpassableMarker:EditorCallbackMove()
	self:RebuildArea()
end

function ForcedImpassableMarker:OnEditorSetProperty(prop_id, old_value, ged)
	self:RebuildArea()
end
