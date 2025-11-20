--
--Open city entity requirements:
--
--It's made up of different components:
-- * OpenCityComponent - base class for components
-- * OpenCityComponentRequired - a component without which the city cannot be built.
-- * OpenCityComponentInterior - buildable green areas.
-- * OpenCityComponentRoad - straight road laying between two OpenCityComponentInteriors.
-- * OpenCityComponentCrossroad - a circular crossroad laying between OpenCityComponentRoads (inherits OpenCityComponentRoad).
-- * OpenCityCompoenntEdgeCrossroad - a crossroad at the edge of the dome that has a tube connection spot (inherits OpenCityComponentCrossroad).
--
--Relations between neighbouring components:
-- * An OpenCityComponentInterior must be fully surrounded by OpenCityComponentRoad.
-- * An OpenCityComponentRoad must have at least one neighbour OpenCityComponentInterior.
-- * An OpenCityComponentCrossroad must have at least one OpenCityComponentRoad.
-- * All OpenCityComponentRequired must be placable.
-- * At least one OpenCityCompoenntEdgeCrossroad must be placable.
--
--The main entity shouldn't have any surfaces. It must have separate autoattaches for each component:
-- * All components must inherit from OpenCityComponent.
-- * At the end of their spot annotations they must have a comma and a unique number for that spot:
--   Autoattach;att,OpenCityComponentInterior,show,05432
--
--Component surfaces:
-- * All components must have a HexShape surface.
-- * Make sure that in the final composition hexes do not overlap.
-- * Make sure that in the final composition every component's hex shape touches at least one other component.
-- * Any component can have a Build surface. This goes mainly for OpenCityComponentInteriors.
-- * Most surfaces on the main entity will be overriden by those composed of the ones taken from components.
--
--Spots:
--All building related spots must exist on the main entity: Top, Spire, Tube, ...
-- * Tube and Lifesupportgrid spots must have an annotation which consists of only a number.
--   It must correspond to the unique number in the annotation of the OpenCityCompoenntEdgeCrossroad
--   associated with that tube spot.
-- * The main entity shouldn't have visuals autoattached to it (unless they are on required components).
--   Autoattach visuals to the components themselves so they can dynamically appear and disappear depending on placeability.
--
--Construction (this goes for all domes; open cities are domes):
--If your OpenCityComponentInteriors use a terrain surface to paint the Terrain underneath the dome, then:
--There must be a separate entity for the construction site.
--It should autoattach different OpenCityComponentInteriors, which must not have a Terrain surface.
--Also lamps, benches and other decoration can be removed from roads to conform with the other domes.
--

function OpenCityEntity_SpotsToObjects(open_city, spots)
	local result = { }
	for i,attach in pairs(open_city:GetAttaches()) do
		if spots[attach:GetAttachSpot()] then
			table.insert(result, attach)
		end
	end
	
	return result
end

local open_city_cache = { }

function OnMsg.EntitiesLoaded()
	open_city_cache = { }
end

local function GetCache(entity, name)
	local cache = open_city_cache[entity]
	if not cache then
		open_city_cache[entity] = { }
		return
	end
	
	return cache[name]
end

function OpenCityEntity_GetComponentPos(entity, pos, angle, spot_idx)
	local cache = GetCache(entity, "spot_pos")
	if not cache then
		cache = { }
		open_city_cache[entity].spot_pos = cache
	end
	
	local spot_pos = cache[spot_idx] or GetEntitySpotPos(entity, spot_idx)
	cache[spot_idx] = spot_pos
	local spot_x, spot_y = spot_pos:xy()
	local x, y = Rotate(spot_x, spot_y, angle)
	local pos_x, pos_y = pos:xy()
	return pos_x + x, pos_y + y
end

function OpenCityEntity_GetAttachClass(entity, spot_idx)
	--check cache
	local cache = GetCache(entity, "attach_class")
	if cache then
		return spot_idx and cache[spot_idx] or cache
	end

	local entity_idle_attaches = Attaches[entity]["idle"]
	local attach_classes = {}
	for _, attach in ipairs(entity_idle_attaches) do
		local attach_classdef = g_Classes[attach[2]]
		attach_classes[attach.spot_idx] = attach_classdef
	end	
	open_city_cache[entity].attach_class = attach_classes

	return spot_idx and attach_classes[spot_idx] or attach_classes
end

function OpenCityEntity_GetAttachEntity(entity, spot_idx)
	local classdef = OpenCityEntity_GetAttachClass(entity, spot_idx)
	return classdef:GetEntity()
end

function OpenCityEntity_GetAttaches(entity, base_class)
	--check cache
	local cache = GetCache(entity, "attaches")
	if cache and cache[base_class] then
		return cache[base_class]
	end
	
	--generate data
	local entity_idle_attaches = Attaches[entity]["idle"]
	local attaches = {}
	for _, attach in ipairs(entity_idle_attaches) do
		local attach_classdef = g_Classes[attach[2]]
		if attach_classdef and IsKindOf(attach_classdef, base_class) then
			table.insert(attaches, attach.spot_idx)
		end
	end
	
	--cache data
	local entity_cache = open_city_cache[entity]
	if not entity_cache.attaches then
		entity_cache.attaches = {
			[base_class] = attaches
		}
	else
		entity_cache.attaches[base_class] = attaches
	end
	
	return attaches
end

--Get bounding box of entity. Includes bboxes of autoattached objs. Also includes the Terrain surface.
local function GetHierarchyEntityBoundingBox(entity, bbox)
	local entity_bbox = GetEntityBBox(entity)
	bbox = bbox and AddRects(bbox, entity_bbox) or entity_bbox
	local surface_bbox = GetEntitySurfacesBBox(entity, EntitySurfaces.Terrain)
	bbox = AddRects(bbox, surface_bbox)
	local attaches = Attaches[entity] and Attaches[entity]["idle"]
	for _, attach in ipairs(attaches) do
		local attach_classdef = g_Classes[attach[2]]
		if attach_classdef and IsKindOf(attach_classdef, "Object") then
			bbox = GetHierarchyEntityBoundingBox(attach_classdef:GetEntity(), bbox)
		end
	end
	
	return bbox
end

function OpenCityEntity_GetBSphereRadius(entity, component_entity)
	--check cache
	local cache = GetCache(entity, "bsphere_radius")
	if cache then return cache[component_entity] end
	
	local entity_idle_attaches = Attaches[entity]["idle"]
	local radii = {}
	for _, attach in ipairs(entity_idle_attaches) do
		local attach_classdef = g_Classes[attach[2]]
		if attach_classdef and IsKindOf(attach_classdef, "OpenCityComponent") then
			local attach_entity = attach_classdef:GetEntity()
			if not radii[attach_entity] then
				local bbox = GetHierarchyEntityBoundingBox(attach_entity)
				local center, radius = bbox:GetBSphere()
				radii[attach_entity] = radius
			end
		end
	end
	
	local bbox = GetHierarchyEntityBoundingBox(entity)
	local center, radius = bbox:GetBSphere()
	radii[entity] = radius	
	open_city_cache[entity].bsphere_radius = radii

	return radii[component_entity]
end

function OpenCityEntity_ResolveNeighbours(entity, pos, angle)
	local cache = GetCache(entity, "connections")
	if cache then return cache end
	
	local attach_classes = OpenCityEntity_GetAttachClass(entity)
	
	local component_map = { }
	local annot_to_spot = { }
	local neghbour_connections = { }
	
	local result = { }
	local oc_q, oc_r = WorldToHex(pos)
	local oc_dir = HexAngleToDirection(angle)
	
	local all_components = OpenCityEntity_GetAttaches(entity, "OpenCityComponent")
	for i=1,#all_components do
		local comp_idx = all_components[i]
		local comp_q, comp_r = WorldToHex(OpenCityEntity_GetComponentPos(entity, pos, angle, comp_idx))
		local comp_offset = point(comp_q - oc_q, comp_r - oc_r)
	
		local attach_entity = attach_classes[comp_idx]:GetEntity()
		local hex_shape = GetEntityOutlineShape(attach_entity)
		local dir = oc_dir + HexAngleToDirection(GetEntitySpotAngle(entity, comp_idx))
		for i=1,#hex_shape do
			local pt = hex_shape[i]
			pt = point(HexRotate(pt, dir))
			local pt_hash = xxhash64(pt + comp_offset)
			
			if component_map[pt_hash] then
				local err = string.format(
					"OpenCityComponents have overlapping hexes (spots: %d, %d)",
					component_map[pt_hash], comp_idx)
				--assert(false, err)
				local vis = PlaceObj("Hex1_Placeholder")
				vis:SetPos(point(HexToWorld((pt + comp_offset):xy())) + pos)
				vis:SetColorModifier(RGB(255,0,0))
			end
			component_map[pt_hash] = comp_idx
		end
	end
	
	local all_hexes = GetEntityOutlineShape(entity)
	for i=1,#all_hexes do
		local pt = all_hexes[i]
		local pt_hash = xxhash64(pt)
		local component = component_map[pt_hash]
		if component then
			local list = neghbour_connections[component]
			if not list then
				list = { }
				neghbour_connections[component] = list
			end
			
			for j,npt in ipairs(HexSurroundingsCheckShape) do
				local npt_hash = xxhash64(pt + npt)
				local neighbour = component_map[npt_hash]
				if neighbour and neighbour ~= component then
					list[neighbour] = true
				end
			end
		end
	end
	
	local entity_cache = open_city_cache[entity]
	entity_cache.connections = neghbour_connections
	return neghbour_connections
end

function OpenCityEntity_GetComponentNeighbours(entity, pos, angle, spot_idx)
	local data = OpenCityEntity_ResolveNeighbours(entity, pos, angle)
	return spot_idx and data[spot_idx] or data
end

local UnbuildableZ = buildUnbuildableZ()
function OpenCityEntity_CanPlaceComponent(entity, pos, angle, spot_idx, original_z, --[[opt]] obstructors_grid, offset_q, offset_r)
	local GetBuildableZ = GetBuildableZ
	local component_entity = OpenCityEntity_GetAttachEntity(entity, spot_idx)
	local shape = GetEntityOutlineShape(component_entity)
	local component_pos = point(OpenCityEntity_GetComponentPos(entity, pos, angle, spot_idx))
	local q, r = WorldToHex(component_pos)
	local spot_angle = GetEntitySpotAngle(entity, spot_idx)
	local dir = HexAngleToDirection(angle + spot_angle)
	
	local offset_x, offset_y = pos:xy()
	local city_dir = HexAngleToDirection(angle)
	local local_q, local_r = WorldToHex(GetEntitySpotPos(entity, spot_idx))
	
	--check terrain flatness
	for i=1,#shape do
		local x, y = HexRotate(shape[i], dir)
		local z = GetBuildableZ(q + x, r + y)
		original_z = original_z or z
		if z == UnbuildableZ or z ~= original_z then return false end
		if obstructors_grid then
			local grid_q = local_q + x
			local grid_r = local_r + y
			grid_q, grid_r = HexRotate(grid_q, grid_r, city_dir)
			local val = HexGridGet(obstructors_grid, grid_q + offset_q, grid_r + offset_r)
			if val > 0 then return false end
		end
	end
	
	return original_z
end

local function BFS(entity, pos, angle, starting_idx, result, filter, ...)
	local queue
	local next_queue = { [starting_idx] = true }
	local neighours_data = OpenCityEntity_GetComponentNeighbours(entity, pos, angle)
	
	result[starting_idx] = true
	
	while next(next_queue) do
		queue = next_queue
		next_queue = { }
		
		for node_idx in pairs(queue) do
			local neighbours = neighours_data[node_idx] or empty_table
			for neighbour_idx in pairs(neighbours) do
				if not result[neighbour_idx] and filter(entity, pos, angle, neighbour_idx, ...) then
					result[neighbour_idx] = true
					next_queue[neighbour_idx] = true
				end
			end
		end
	end
end

function OpenCityEntity_GatherObstructors(map, entity, pos, angle, test)
	--if "test" is true, only an obstructor test will be executed
	--otherwise it will return a  grid with all obstructor hexes marke

	local obstructors
	local shape = OpenCityEntity_GenerateFullHexShape(entity, GetEntityOutlineShape)
	local dir = HexAngleToDirection(angle)
	local x, y = pos:xy()
	local grid, q, r
	if not test then
		local minq, maxq, minr, maxr = 0, 0, 0, 0
		local HexRotate = HexRotate
		for _, shape_pt in ipairs(shape) do
			local q, r = HexRotate(shape_pt, dir)
			if q < minq then minq = q elseif q > maxq then maxq = q end
			if r < minr then minr = r elseif r > maxr then maxr = r end
		end
		
		local total_x, total_y = abs(minq) + abs(maxq) + 1, abs(minr) + abs(maxr) + 1
		total_x = total_x + total_y / 2
		q, r = abs(minq), abs(minr)
	
		grid = NewGrid(total_x, total_y, 1)
	end
	
	local object_hex_grid = map.object_hex_grid
	obstructors = HexGridShapeGetObjectList(object_hex_grid, pos, angle, shape, nil, "DoesNotObstructConstruction")
	if test then
		if obstructors and next(obstructors) then return false end
	else
		for i,obstr in ipairs(obstructors) do
			if IsKindOf(obstr, "GridObject") then
				local obstr_shape = obstr:GetShapePoints()
				local obstr_angle = obstr:GetAngle()
				local obstr_pos = obstr:GetPos()
				local obstr_x, obstr_y = obstr_pos:xy()
				local obstr_q, obstr_r = WorldToHex(obstr_x - x, obstr_y - y)
				HexGridShapeSetValue(grid, obstr_pos, obstr_angle, obstr_shape, 1, q + obstr_q, r + obstr_r)
			end
		end
	end
	
	local force_extend_bb = OpenCityEntity_GetBSphereRadius(entity, entity) * 2 --TODO why *2 ?

	obstructors = HexGetUnits(map, nil, nil, pos, angle, test,
		nil,
		OpenCityConstructionController.AllUngridedBlockers, force_extend_bb, shape)
	if test then
		if obstructors then return false end
	else
		for i,obstr in ipairs(obstructors) do
			local obstr_shape = obstr:GetRotatedShapePoints()
			local obstr_pos = obstr:GetPos()
			local obstr_x, obstr_y = obstr_pos:xy()
			local obstr_q, obstr_r = WorldToHex(obstr_x - x, obstr_y - y)
			HexGridShapeSetValue(grid, obstr_pos, 0, obstr_shape, 1, q + obstr_q, r + obstr_r)
		end
	end
	
	obstructors = HexGetUnits(map, nil, nil, pos, angle, test,
		OpenCityConstructionController.BlockingUnitsFilter,
		OpenCityConstructionController.BlockingUnitClasses, force_extend_bb, shape)
	if test then
		if obstructors then return false end
	else
		for i,obstr in ipairs(obstructors) do
			local obstr_shape = obstr:GetRotatedShapePoints()
			local obstr_pos = obstr:GetPos()
			local obstr_x, obstr_y = obstr_pos:xy()
			local obstr_q, obstr_r = WorldToHex(obstr_x - x, obstr_y - y)
			HexGridShapeSetValue(grid, obstr_pos, 0, obstr_shape, 1, q + obstr_q, r + obstr_r)
		end
	end
	
	if test then
		return false --no obstructors
	else
		return grid, q, r
	end
end

local requirement_check_order = {
	"OpenCityComponentInterior",
	"OpenCityComponentRoad",
	"OpenCityComponentCrossroad",
}
function OpenCityEntity_GetPlacableComponents(map, entity, pos, angle)
	local build_z

	local grid, offset_q, offset_r = OpenCityEntity_GatherObstructors(map, entity, pos, angle)
	assert(grid)
	
	--check that all required components can be placed
	local required_components = OpenCityEntity_GetAttaches(entity, "OpenCityComponentRequired")
	assert(#required_components > 0, "OpenCities must have at least one required component")
	for i=1,#required_components do
		local comp_idx = required_components[i]
		build_z = OpenCityEntity_CanPlaceComponent(entity, pos, angle, comp_idx, build_z, grid, offset_q, offset_r)
		if not build_z then return false, "required component" end
	end

	local starting_node = required_components[1]
	local placable = { }
	
	--list all initially placable components (check terrain flatness, etc.)
	BFS(entity, pos, angle, starting_node, placable, OpenCityEntity_CanPlaceComponent, build_z, grid, offset_q, offset_r)
	
	--check component neighbour requirements (they depend on each other)
	local attach_classes = OpenCityEntity_GetAttachClass(entity)
	local neighours_data = OpenCityEntity_GetComponentNeighbours(entity, pos, angle)
	for i=1,#requirement_check_order do
		local component_type = requirement_check_order[i]
		local invalid = { }
		for comp_idx in pairs(placable) do
			local comp_class = attach_classes[comp_idx]
			if IsKindOf(comp_class, component_type) then
				
				local neighbour_type = comp_class.require_neighbour_class
				local req_type = comp_class.require_neighbour
				
				if neighbour_type then
					local neighbours = neighours_data[comp_idx] or empty_table
					local total, placable_cnt = 0, 0
					for neighbour_idx in pairs(neighbours) do
						local neighbour = attach_classes[neighbour_idx]
						if IsKindOf(neighbour, neighbour_type) then
							total = total + 1
							if placable[neighbour_idx] then
								placable_cnt = placable_cnt + 1
							end
						end
					end
					
					if req_type == "all" then
						if total > placable_cnt then
							table.insert(invalid, comp_idx)
						end
					elseif req_type == "any" then
						if placable_cnt == 0 then
							table.insert(invalid, comp_idx)
						end
					else
						assert(false, "Unknown neighbour requirement type: " .. tostring(req_type))
					end
				end
			end
		end
		
		for j=1,#invalid do
			local comp_idx = invalid[j]
			placable[comp_idx] = nil
		end
	end
	
	--mark all unreachable components (may have been disconnected during last step)
	local unreachable, reachable = { }, { }
	BFS(entity, pos, angle, starting_node, reachable,
		function(_, _, _, node_idx) return placable[node_idx] end)
	for comp_idx in pairs(placable) do
		if not reachable[comp_idx] then
			table.insert(unreachable, comp_idx)
		end
	end
	for i=1,#unreachable do
		local comp_idx = unreachable[i]
		placable[comp_idx] = nil
	end
	
	--at least one edge crossroad must be placable (for pipe connections)
	local any_edges
	for comp_idx in pairs(placable) do
		local classdef = attach_classes[comp_idx]
		if IsKindOf(classdef, "OpenCityComponentEdgeCrossroad") then
			any_edges = true
			break
		end
	end
	if not any_edges then
		return false, "edge component"
	end
	
	--list unplacable components
	local unplacable = { }
	local all_components = OpenCityEntity_GetAttaches(entity, "OpenCityComponent")
	for i=1,#all_components do
		local comp_idx = all_components[i]
		if not placable[comp_idx] then
			unplacable[comp_idx] = true
		end
	end
	
	--all required components must be placable
	for i=1,#required_components do
		local comp_idx = required_components[i]
		if unplacable[comp_idx] then
			return false, "required component"
		end
	end
	
	return placable, unplacable
end

function OpenCityEntity_GenerateFullHexShape(entity, shape_getter)
	local cache = GetCache(entity, "full_shape")
	if cache and cache[shape_getter] then return cache[shape_getter] end
	
	local all_components = OpenCityEntity_GetAttaches(entity, "OpenCityComponent")
	local full_shape = OpenCityEntity_GenerateHexShape(entity, table.invert(all_components), shape_getter)
	
	--cache data
	local entity_cache = open_city_cache[entity]
	if not entity_cache.full_shape then
		entity_cache.full_shape = {
			[shape_getter] = full_shape
		}
	else
		entity_cache.full_shape[shape_getter] = full_shape
	end
	
	return full_shape
end

function OpenCityEntity_GenerateHexShape(entity, placable_components, shape_getter)
	local result = { }
	local n = 1
	
	for comp_idx in pairs(placable_components) do
		local component_entity = OpenCityEntity_GetAttachEntity(entity, comp_idx)
		local shape = shape_getter(component_entity)
		local q, r = WorldToHex(OpenCityEntity_GetComponentPos(entity, point20, 0, comp_idx))
		local spot_angle = GetEntitySpotAngle(entity, comp_idx)
		local dir = HexAngleToDirection(spot_angle)
		
		for i=1,#shape do
			local x, y = HexRotate(shape[i], dir)
			local pt = point(q + x, r + y)
			--assert(not table.find(result, pt))
			result[n] = pt
			n = n + 1
		end
	end
	return result
end
