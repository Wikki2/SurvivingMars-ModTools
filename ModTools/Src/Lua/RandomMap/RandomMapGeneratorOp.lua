local type_tile = terrain.TypeTileSize()

--------------------------------------------------------------------------------
------------------------------ PrefabDecorMarker -------------------------------
--------------------------------------------------------------------------------

if FirstLoad then
	PrefabFilterTags = {}
end

function OnMsg.PrefabMarkersChanged()
	PrefabFilterTags = PrefabGetTags("filter_tags")
end

local function PrefabZoneCombo(zone)
	return PrefabsCombo(zone:GetMatchingMarkers())
end

local function ZoneTestOpCombo()
	local items = ApplyHeightOpCombo()
	table.insert(items, 1, {value = '',  text = ""})
	return items
end

local function GetPrefabFilterTags()
	return PrefabFilterTags
end

DefineClass.PrefabDecorMarker = {
	__parents = { "PrefabObj" },
	entity = "WayPoint",
	properties = {
		{ category = "Decor", id = "DecorStyle",      name = "Types",      editor = "set",          default = set(),     items = PrefabTypes, },
		{ category = "Decor", id = "DecorType",       name = "POIs",       editor = "set",          default = set(),     items = PrefabPOIs, },
		{ category = "Decor", id = "DecorOp",         name = "Ops",         editor = "set",          default = set(),     items = function() return ApplyHeightOpCombo() end, },
		{ category = "Decor", id = "DecorTags",       name = "Tags",        editor = "set",          default = set(),     items = GetPrefabFilterTags, },
		{ category = "Decor", id = "DecorRadius",     name = "Radius",      editor = "number",       default = 0,         min = 0, max = 512*guim, slider = true, scale = guim, helper = "sradius", },
		
		{ category = "Decor", id = "DecorTestOp",     name = "Test Op",     editor = "dropdownlist", default = false,     items = ZoneTestOpCombo, dont_save = true },
		{ category = "Decor", id = "DecorTestPrefab", name = "Test Prefab", editor = "dropdownlist", default = "",        items = PrefabZoneCombo, dont_save = true, buttons = {{"Test", "ActionTestZone"}} },
	},
	zone_objects = "",
	zone_bbox = false,
}

function PrefabDecorMarker:Init()
	self:SetColorModifier(RGB(0, 255, 64))
end

function PrefabDecorMarker:GetMatchingMarkers(revision, version)
	local pstyles = self.DecorStyle
	local ptypes = self.DecorType
	local pops = self.DecorOp
	local pradius = self.DecorRadius / type_tile
	local zone_tags = self.DecorTags
	revision = revision or AssetsRevision
	version = version or max_int
	local markers
	local all_markers = PrefabMarkers
	for i=1,#all_markers do
		local marker = all_markers[i]
		local mstyle = marker.type
		local mtype = marker.poi_type
		if (mstyle == "" or pstyles[mstyle]) and (mtype == "" or ptypes[mtype])
		and pops[marker.height_op] and revision >= (marker.revision or 0)
		and version >= (marker.version or 1) then
			local radius = marker.max_radius or 0
			if pradius == 0 or radius > 0 and radius <= pradius then
				local match
				local filter_tags = marker.filter_tags or empty_table
				if not next(zone_tags) then
					match = not next(filter_tags)
				else
					for tag in pairs(filter_tags) do
						if zone_tags[tag] then
							match = true
							break
						end
					end
				end
				if match then
					markers = markers or {}
					markers[#markers + 1] = marker
				end
			end
		end
	end
	return markers or empty_table
end

function PrefabDecorMarker:CheckForErrors()
	if #self:GetMatchingMarkers() == 0 then
		StoreErrorSource("silent", self, "Zone marker with no matched decors!")
	end
end

function PrefabDecorMarker:ActionTestZone(obj)
	obj = obj or self
	editor.BegOperation{
		height = true,
		terrain_type = true,
		passability = true,
		objects = self:MapGet(obj, obj.DecorRadius ,"attached", false, nil, nil,gofPermanent ),
	}
	procall(function(self)
		local prefab = PrefabMarkers[self.DecorTestPrefab]
		if not prefab then
			prefab = table.rand(self:GetMatchingMarkers())
			if not prefab then
				StoreErrorSource("silent", self, "No prefab found matching the zone requirements!")
				return
			end
		end
		local angle = AsyncRand(360*60)
		local name = PrefabMarkers[prefab]
		local map = obj:GetMap()
		local place_params = {
			apply_op = self.DecorTestOp,
			ignore_objs = {[self] = true},
			ground_offsets = {},
		}
		local err, objs, bbox, _, _, raster_params = PlacePrefab(map, name, self:GetVisualPos(), angle, nil, place_params)
		if err then
			StoreErrorSource("silent", self, err, name)
			return
		end
		local ground_offsets = raster_params.height_grid and place_params.ground_offsets
		if ground_offsets then
			PrefabMarkerPostProcessObjects(map, bbox, ground_offsets)
		end
	end, obj)
	editor.EndOperation(obj:MapGet(obj, obj.DecorRadius, "attached", false, nil, nil, gofPermanent))
end

function PrefabDbgDrawDecorCircles()
	DbgSetVectorOffset(guim)
	CurrentMap:MapForEach("map", "PrefabDecorMarker",
		function(obj)
			if obj:GetOpacity() > 0 then
				--local clr_mod = SetA(obj:GetColorModifier(), 255)
				--local color = clr_mod ~= clrNoModifier and clr_mod or white
				local pos = obj:GetPos():SetInvalidZ()
				DbgAddCircle(pos, obj.DecorRadius, white, 128)
			end
		end)
end

function PrefabFilter(ptype_family, ptypes, poi_types, revision, version)
	revision = revision or AssetsRevision
	version = version or max_int
	ptype_family = ptype_family or ""

	local ptype_family_mask = "^" .. ptype_family
	local ptype_mask = ptype_family_mask .. "_(.+)"

	local prefab_types = ptypes and {}
	if prefab_types then
		for _, ptype in ipairs(ptypes) do
			if ptype_family ~= "" then
				local prefab_type_family = ptype:match(ptype_family_mask)
				local prefab_type = prefab_type_family and ptype:match(ptype_mask)
				prefab_types[prefab_type or ptype] = true
			else
				prefab_types[ptype] = true
			end
		end
	end

	local matched
	for _, marker in ipairs(PrefabMarkers) do
		local marker_type_family, marker_type
		if ptype_family ~= "" then
			marker_type_family = marker.type:match(ptype_family_mask)
			marker_type = marker_type_family and marker.type:match(ptype_mask)
		else
			marker_type = marker.type
		end
		if (ptype_family == (marker_type_family or ""))
		and (not prefab_types or (marker_type or "") == "" or prefab_types[marker_type])
		and (not poi_types or (marker.poi_type or "") == "" or poi_types[marker.poi_type])
		and revision >= (marker.revision or 0)
		and version >= (marker.version or 1) then
			matched = matched or {}
			matched[#matched + 1] = marker
		end
	end

	return matched or empty_table
end

------ performs a grid op, free the original grid and return the new one 
function GridOpFree(grid, op, ...)
	if not IsComputeGrid(grid) then return end
	if type(op) == "string" then op = _G[op] end
	local tmp = op and op(grid, ...)
	if tmp ~= grid then
		grid:free()
	end
	return tmp
end

function FixTag(tag)
	return string.lower(string.gsub(tag, "%s", "") or "")
end