const.TrackConstructionGroupMaxSize = 2000

function GetTrackConstructionCost(elements)
	if IsGameRuleActive("FreeConstruction") then
		return false
	end
	local cost = {}
	local class = BuildingTemplates["Track"]
	local profile = g_CurrentMissionParams and g_CurrentMissionParams.idCommanderProfile
	for _, resource in ipairs(ConstructionResourceList) do
		local number = UIColony.construction_cost:GetConstructionCost(class, resource)
		if 0 < number then
			cost[resource] = MulDivRound(number, elements, profile == "TransportTycoon" and 2 or 1)
		end
	end
	return cost
end

function IsPointStationTrackConnection(hex_grid, q, r)
	local bld = HexGetBuildingNoDome(hex_grid, q, r)
	bld = bld and IsValid(bld) and IsKindOf(bld, "TrackConnectedObjBase") and bld or false
	local spot = bld and bld:GetTrackConnectionSpot(q, r) or false
	return spot and bld or false, spot
end

function IsPointStationTrackDirection(hex_grid, q, r, qs, rs)
	local bld = HexGetBuildingNoDome(hex_grid, qs, rs)
	bld = bld and IsValid(bld) and IsKindOf(bld, "TrackConnectedObjBase") and bld or false
	local spot = bld and bld:GetTrackConnectionSpot(q, r, "Trackdirection") or false
	return spot and bld or false, spot
end

local hex_verts
max_z_delta_for_track_placement = 3 * guim
function TrackBuildableTest(map, pos, q, r, hv, max_z_delta)
	max_z_delta = max_z_delta or max_z_delta_for_track_placement
	hv = hv or hex_verts
	if map.buildable:IsBuildable(q, r) then
		return true
	end
	
	if not pos then
		pos = point(HexToWorld(q, r))
	end
	--test passability and zd for buildable
	local pt = terrain.FindPassable(map, pos, 0, const.HexSize)
	if not pt then 
		return false 
	end
	-- make sure the found point is in the same hex
	local pq, pr = WorldToHex(pt)
	if pq ~= q or pr ~= r then
		return false
	end
	
	local original_z = GetWalkableZ(map, pos)
	local biggest_z_d = 0
	
	if not hv then --build verts
		local v = point(const.HexSize * 8 / 10, 0)
		hv = { v }
		for i = 1, 5 do
			hv[i + 1] = Rotate(v, i * 60 * 60)
		end
		hex_verts = hv
	end
	
	for _, offset in ipairs(hv) do
		local pt = pos + offset
		biggest_z_d = Max(biggest_z_d, abs(GetWalkableZ(map, pt) - original_z))
	end
	
	return biggest_z_d <= max_z_delta, original_z
end

local function CheckHexForBlockingTracks(object_hex_grid, q, r, placed_elements, obsrtuctors)
	local blocked, sharp
	
	-- get tracks in range of two hexes to allow turn elements to have Notrack spots more than 1 hex away
	local tracks = HexGridGetObjectsInRange(object_hex_grid, q, r, 1, "TrackGridElement")
	for _, track in ipairs(tracks) do
		if track.q == q and track.r == r then
			-- track in the tested hex
			if not IsKindOf(track, "TrackConstructionSite") or placed_elements[track] then
				table.insert_unique(obsrtuctors, track)
				blocked = true
			end
		else
			-- track nearby, see if it blocks this exact hex
			local bi, ei = track:GetSpotRange("Notrack")
			for i = bi, ei do
				local pos = track:GetSpotPos(i)
				local sq, sr = WorldToHex(pos)
				if sq == q and sr == r then
					table.insert_unique(obsrtuctors, track)
					blocked = true
					if #placed_elements > 0 then
						sharp = sharp or (q == placed_elements[#placed_elements].q and r == placed_elements[#placed_elements].r)
					end
					if track.station then
						sharp = true
					end
				end
			end
		end
	end
	return blocked, sharp
end

function PlaceTrackLine(city, start_q, start_r, dir, steps, test, elements_require_construction, input_constr_grp, input_data, skin_name, entrance_hexes, supplied, placed_elements, scratch)
	local dq, dr = HexNeighbours[dir + 1]:xy()
	local angle = dir * 60 * 60
	local construction_group = false
	if not test and elements_require_construction or input_constr_grp then
		if input_constr_grp then
			construction_group = input_constr_grp
		else
			construction_group = CreateConstructionGroup("TrackGridElement", point(HexToWorld(start_q, start_r)), city:GetMap(), 3, not elements_require_construction)
		end
	end
	local clean_group = function(construction_group)
		if construction_group and construction_group[1]:CanDelete() then
			DoneObject(construction_group[1])
			construction_group = false
		end
		return construction_group
	end
	local last_status = false
	local last_placed_data_cell
	local last_pass_idx = 0
	local total_data_count = 0
	local has_group_with_no_hub = true
	if input_data and (0 < #input_data or input_data[0]) then
		last_placed_data_cell = input_data[#input_data]
		last_pass_idx = last_placed_data_cell.idx
		last_status = last_placed_data_cell.status
		local decrement = input_data[0] and 1 or 0
		total_data_count = #input_data + decrement
		steps = Min(const.TrackConstructionGroupMaxSize - total_data_count, steps)
		total_data_count = total_data_count - 1
		has_group_with_no_hub = input_data.has_group_with_no_hub
	end
	local data = {}
	local unbuildable_chunks = {} --unbuildable_chunks = {chunk_start, chunk_end, status}
	local obstructors = {}
	local all_rocks = {}
	local can_build_anything = true
	local surf_deps_filter = function(obj)
		return not table.find(obstructors, obj)
	end
	local stockpile_filter = function(obj)
		return obj:GetParent() == nil and IsKindOf(obj, "DoesNotObstructConstruction") and not IsKindOf(obj, "Unit")
	end
	local build_connections = function(data_idx, ret)
		ret = ret or {}
		local build_connection = function(idx, ret)
			if data[idx] then
				local cell = data[idx]
				table.insert(ret, {
					q = cell.q,
					r = cell.r
				})
				return true
			end
			return false
		end
		local prev_idx = data_idx - 1
		if build_connection(prev_idx, ret) then
			build_connection(data_idx, data[prev_idx].connections)
		end
		return ret
	end
	local map = city:GetMap()
	local object_hex_grid = map.object_hex_grid
	local buildable = map.buildable
	local start_track = HexGetTrackGridElement(object_hex_grid, start_q, start_r)
	local start_idx = 0
	local chunk_idx = 0
	local start_connection, end_q, end_r
	scratch.placed_elements = scratch.placed_elements or {}

	for i = start_idx, steps do
		local q = start_q + i * dq
		local r = start_r + i * dr

		local bld = HexGetBuildingNoDome(object_hex_grid, q, r)
		local passage = bld and (IsKindOf(bld, "PassageGridElement") or IsKindOf(bld, "PassageConstructionSite"))
		local entrance = GetEntranceHex(entrance_hexes, q, r)
		local cable = HexGetCable(object_hex_grid, q, r)
		local pipe = HexGetPipe(object_hex_grid, q, r)
		local track = HexGetTrackGridElement(object_hex_grid, q, r)
		local dome = GetDomeAtHex(object_hex_grid, q, r)
		local world_pos = point(HexToWorld(q, r))
		local is_buildable = buildable:IsBuildableZone(world_pos)
		local is_buildable2 = track and track.pillar or TrackBuildableTest(map, world_pos, q, r)
		local surf_deps = is_buildable and HexGetUnits(map, nil, nil, world_pos, 0, nil, surf_deps_filter, "SurfaceDeposit") or empty_table
		local anomalies = is_buildable and HexGetUnits(map, nil, nil, world_pos, 0, nil, surf_deps_filter, "SubsurfaceAnomaly") or empty_table
		local rocks = is_buildable and HexGetUnits(map, nil, nil, world_pos, 0, false, nil, "WasteRockObstructor") or empty_table
		table.iappend(all_rocks, rocks)
		local stockpiles = is_buildable and HexGetUnits(map, nil, nil, world_pos, 0, false, stockpile_filter, "ResourceStockpileBase") or empty_table
		
		if start_track and start_track.q == q and start_track.r == r then
			is_buildable2 = true -- the construction site makes it impassable so TrackBuildableTest will fail, but we want to make sure we can continue from this point
		end
		
		local prev_world_pos
		if i == 0 then
			if last_placed_data_cell then
				prev_world_pos = point(HexToWorld(last_placed_data_cell.q, last_placed_data_cell.r))
			end
		else
			prev_world_pos = point(HexToWorld(data[i-1].q, data[i-1].r))
		end
		if prev_world_pos then
			if not prev_world_pos:IsValidZ() then prev_world_pos = prev_world_pos:SetTerrainZ(map) end
			local wpos = world_pos:IsValidZ() and world_pos or world_pos:SetTerrainZ(map)
		end
		
		if i == 0 and last_placed_data_cell ~= nil then
			data[i] = last_placed_data_cell
			bld = data[i].bld
		else
			data[i] = {
				q = q,
				r = r,
				status = SupplyGridElementHexStatus.clear,
				cable = cable,
				rocks = rocks,
				stockpiles = stockpiles,
				pipe = pipe,
				idx = last_pass_idx + i,
				bld = bld,
				track = track,
				is_buildable = is_buildable,
				is_buildable_slope = is_buildable2,
			}
		end
		if has_group_with_no_hub and DoesAnyDroneControlServiceAtPoint(map, world_pos) then
			has_group_with_no_hub = false
		end
		data[i].place_construction_site = elements_require_construction or 0 < #rocks or 0 < #stockpiles
		data[i].connections = build_connections(i, data[i].connections)
		data[i].chunk = data[i].chunk or unbuildable_chunks[chunk_idx] and (not unbuildable_chunks[chunk_idx].chunk_end or unbuildable_chunks[chunk_idx].chunk_end < 0) and unbuildable_chunks[chunk_idx] or nil
		if i == 0 and start_connection and #data[i].connections < 2 then
			table.insert(data[i].connections, start_connection)
		end
		if bld and not passage and (i ~= 0 and i ~= steps or not IsPointStationTrackConnection(object_hex_grid, q, r)) then
			table.insert(obstructors, bld)
			data[i].status = SupplyGridElementHexStatus.blocked
		end
		if entrance then
			table.insert(obstructors, entrance)
			data[i].status = SupplyGridElementHexStatus.blocked
			data[i].block_reason = "block_entrance"
		end
		if dome then
			table.insert(obstructors, dome)
			data[i].status = SupplyGridElementHexStatus.blocked
		end

		if test and i > 0 then
			local blocked, sharp = CheckHexForBlockingTracks(object_hex_grid, q, r, scratch.placed_elements, obstructors)			
			if blocked then
				data[i].status = SupplyGridElementHexStatus.blocked
				data[i].block_reason = sharp and "sharp_turn" or "blocking_track"
			end
		end
		if IsValid(data[i].track) then
			table.insert(scratch.placed_elements, data[i].track)
			scratch.placed_elements[data[i].track] = true
		end

		if pipe and pipe.pillar then
			table.insert(obstructors, pipe)
			data[i].status = SupplyGridElementHexStatus.blocked
		end
		if surf_deps and 0 < #surf_deps then
			table.iappend(obstructors, surf_deps)
			data[i].status = SupplyGridElementHexStatus.blocked
		end
		if anomalies and 0 < #anomalies then
			table.iappend(obstructors, anomalies)
			data[i].status = SupplyGridElementHexStatus.blocked
		end
		local prev_cell = data[i - 1]
		local curr_cell = data[i]
				
		if not is_buildable and not is_buildable2 and (i == start_idx or i == steps) then
			data[i].status = SupplyGridElementHexStatus.unbuildable
			data[i].block_reason = "unbuildable"
		end

		if can_build_anything and data[i].status ~= SupplyGridElementHexStatus.clear then
			can_build_anything = false
		end
		total_data_count = total_data_count + 1
		last_status = data[i].status
	end
	local total_cost = GetTrackConstructionCost(total_data_count)
	data.has_group_with_no_hub = has_group_with_no_hub
	SetPillars(data)
	
	if test or not can_build_anything then
		construction_group = clean_group(construction_group)
		return can_build_anything, {
			construction_group = construction_group, 
			obstructors = obstructors, 
			data = data, 
			unbuildable_chunks = unbuildable_chunks, 
			total_cost = total_cost,
		}
	end
	local first_obj_z = input_data and input_data.first_obj_z or false
	local track_obj = input_data and input_data.track_obj-- or PlaceObjectIn("TrackBase", map, {})

	-- look for a track we're extending from
	for idx = 0, steps do
		local cell_data = data[idx]
		local q = cell_data.q
		local r = cell_data.r
		if cell_data.status == SupplyGridElementHexStatus.clear then
			local other_track = object_hex_grid:GetObject(q, r, "TrackGridElement")
			if other_track then
				cell_data.element = other_track
				track_obj = track_obj or other_track.track_obj
				construction_group = IsKindOf(other_track, "TrackConstructionSite") and other_track.construction_group or construction_group
			end
		end
	end
	track_obj = track_obj or PlaceObjectIn("TrackBase", map, {})
	
	local place_track_cs = function(map, data_idx, cg)
		local params = {}
		local cell_data = data[data_idx]
		if cell_data.element then
			cell_data.existing = true
			return cell_data.element
		end
		local q = cell_data.q
		local r = cell_data.r
		params.construction_group = cg
		cg[#cg + 1] = params
		params.q = q
		params.r = r
		params.station = IsKindOf(cell_data.bld, "TrackConnectedObjBase") and cell_data.bld
		params.pillared = cell_data.pillared
		params.connections = cell_data.connections
		params.track_obj = track_obj
		track_obj.last_node_idx = track_obj.last_node_idx + 1
		params.node_idx = track_obj.last_node_idx
		local pos = point(HexToWorld(q, r))
		if not first_obj_z then
			pos = FixConstructPos(map, pos)
			first_obj_z = pos:z()
		else
			pos = pos:SetZ(first_obj_z)
		end
		local cs = PlaceConstructionSite(city, "TrackGridElement", pos, angle, params, nil, not buildable:IsBuildable(q, r))
		cs:AppendWasteRockObstructors(cell_data.rocks)
		cs:AppendStockpilesUnderneath(cell_data.stockpiles)
		cell_data.element = cs
		return cs
	end
	local cm1, cm2, cm3, cm4 = GetPipesPalette()
	local place_track = function(data_idx)
		local cell_data = data[data_idx]
		if cell_data.element then
			return cell_data.element
		end
		local q = cell_data.q
		local r = cell_data.r
		track_obj.last_node_idx = track_obj.last_node_idx + 1
		local el = TrackGridElement:new({
			city = city,
			q = q,
			r = r,
			station = cell_data.bld,
			connections = cell_data.connections,
			track_obj = track_obj,
			node_idx = track_obj.last_node_idx
		}, map)
		local x, y = HexToWorld(q, r)
		local z = first_obj_z or map:GetHeight(x, y)
		first_obj_z = first_obj_z or z
		el:SetPos(x, y, z)
		el:SetAngle(angle)
		el:SetGameFlags(const.gofPermanent)
		if not cell_data.station then
			FlattenTerrainInBuildShape(nil, el)
		end
		SetObjectPaletteRecursive(el, cm1, cm2, cm3, cm4)
		cell_data.element = el
		return el
	end
	local i = 0
	local last_placed_obj
		
	while steps >= i do
		local cell_data = data[i]
		local q = cell_data.q
		local r = cell_data.r
		if data[i].status == SupplyGridElementHexStatus.clear then
			local placed = false
			if cell_data.place_construction_site then
				if not construction_group or #construction_group > const.TrackConstructionGroupMaxSize then
					if construction_group and construction_group[1]:CanDelete() then
						DoneObject(construction_group[1])
					end
					construction_group = false
					if elements_require_construction or 0 < #data[i].rocks or 0 < #data[i].stockpiles then
						construction_group = CreateConstructionGroup("TrackGridElement", point(HexToWorld(q, r)), map, 3, not elements_require_construction)
					end
				end
				if construction_group then
					last_placed_obj = place_track_cs(map, i, construction_group)
					placed = last_placed_obj
				end
			end
			if not placed then
				last_placed_obj = place_track(i)
			end
		end
		if last_placed_obj and #track_obj.elements + #track_obj.elements_under_construction == 1 then
			track_obj.start_el = last_placed_obj
		end
		i = i + 1
	end
	construction_group = clean_group(construction_group)
	if track_obj:CanDelete() then
		DoneObject(track_obj)
	else
		data.track_obj = track_obj
		data.first_obj_z = first_obj_z
		track_obj.end_el = last_placed_obj
		if not track_obj:IsValidPos() then
			track_obj:SetPos(data[0].element:GetPos())
		end
		if construction_group then
			construction_group[1].construction_cost_multiplier = not elements_require_construction and 0 or (#construction_group - 1) * 100
			local profile = g_CurrentMissionParams and g_CurrentMissionParams.idCommanderProfile
			if profile == "TransportTycoon" then
				construction_group[1].construction_cost_multiplier = DivRound(construction_group[1].construction_cost_multiplier, 2)
			end
		end
	end
	return true, {
		construction_group = construction_group, 
		obstructors = obstructors, 
		data = data, 
		unbuildable_chunks = unbuildable_chunks, 
		last_placed_obj = last_placed_obj, 
		total_cost = total_cost
	}
end

function GetTracksConstructionController(city)
	local city_construction = GetCityConstructionControllers(city or UICity)
	return city_construction:GetConstructionController("GridConstructionController")
end

function GetAdjacentTrackElementToConnect(map, element, c1)
	local object_hex_grid = map.object_hex_grid
	for _, d in ipairs(HexNeighbours) do
		local dq, dr = d:xy()
		local q = element.q + dq
		local r = element.r + dr
		local e
		if not c1 or c1.q ~= q or c1.r ~= r then
			e = HexGetTrackGridElement(object_hex_grid, q, r)
		end
		if IsValid(e) and element.track_obj ~= e.track_obj then
			return e
		end		
	end
end

function IsTrackElementStraightAfterAutoConnect(map, element)
	local c1 = element.connections[1]
	local c2 = element.connections[2]
	if not c2 then
		local other_el = GetAdjacentTrackElementToConnect(map, element)
		if other_el then
			c2 = {q = other_el.q, r = other_el.r }
		end
	end
	return IsTrackElementStraight(element, c1, c2), c1, c2
end

function OrderTrackElements(map, elements, start_element)
	local start_el = start_element
	local object_hex_grid = map.object_hex_grid
	local num_elements = #elements
	
	local dq = {-1,-1, 0, 0, 1, 1}
	local dr = { 0, 1,-1, 1,-1, 0}
			
	if not start_el then
		-- try to find a station connection and start from it
		local endpoint
		for _, el in ipairs(elements) do
			if el:IsValidPos() and IsKindOf(el, "TrackGridElement") then 
				local q, r = WorldToHex(el:GetPos())
				if IsPointStationTrackConnection(object_hex_grid, q, r) then
					start_el = el
					break
				end
				local count = 0
				for k = 1, 6 do
					local q = el.q + dq[k]
					local r = el.r + dr[k]
					local adj = HexGetTrackGridElement(object_hex_grid, q, r)
					if adj then
						if adj.track_obj ~= el.track_obj then
							if not endpoint or endpoint.q > el.q or (endpoint.q == el.q and endpoint.r > el.r) then
								endpoint = el
							end
						end
						count = count + 1
					end
				end
				if count == 1 then
					endpoint = endpoint or el -- prioritize endpoint next to a connection element
				end
			end
		end
		start_el = start_el or endpoint
	end
	local is_track_element = {}
	local first_el, last_el
	if start_el then
		for _, el in ipairs(elements) do
			is_track_element[el] = true
		end
		table.clear(elements)
		elements[1] = start_el
		elements[start_el] = true
		start_el.connections = {}
		start_el.node_idx = 1
		first_el, last_el = start_el, start_el
	else
		assert(false, "Failed to find a starting element of the track!")
	end	
		

	local function find_adjacent_el(el)
		for _, pt in ipairs(HexNeighbours) do
			local dq, dr = pt:xy()
			local q = el.q + dq
			local r = el.r + dr
			local e = HexGetTrackGridElement(object_hex_grid, q, r)
			if IsValid(e) and not elements[e] and is_track_element[e] then
				return e
			end
		end
	end

	while #elements < num_elements do
		local last_el = elements[#elements]
		local el = find_adjacent_el(last_el)
		if el then
			table.insert(last_el.connections, {q = el.q, r = el.r})
			el.connections = { {q = last_el.q, r = last_el.r} }
			table.insert(elements, el)
			elements[el] = true
			last_el = el
		else
			el = find_adjacent_el(first_el)
			if el then
				table.insert(first_el.connections, {q = el.q, r = el.r})
				el.connections = { {q = first_el.q, r = first_el.r} }
				table.insert(elements, 1, el)
				elements[el] = true
				first_el = el
			else
				assert(false, "unable to find the expected number of track elements")
			end
		end
	end
	for i, el in ipairs(elements) do
		el.node_idx = i
	end
end

local max_track_height_diff = 15*guim
local max_track_negative_diff = 5*guim

local function element_len(el)
	if not IsValid(el) then return const.HexWidth end
	local entity = el:GetEntity()
	return (entity == "TrackLeftCCP3" or entity == "TrackRightCCP3") and MulDivRound(853, guim, 100) or const.HexWidth
end

local function eval_section_placement(map, section)
	local pos = 0
	local cur_len = 0
	local total_dz = 0
	local limit_break, limit_break_idx = 0, nil
	local placement_ok = true
	local total_len = 0
	for _, el in ipairs(section.elements) do
		total_len = total_len + element_len(el)
	end
	
	for idx, sel in ipairs(section.elements) do
		local el_len = element_len(sel)
		if sel.pillared then
			pos = cur_len + el_len / 2
			local place_z = section.start_z + MulDivRound(pos, section.z_diff, total_len)
			local terrain_z
			if IsValid(sel) then
				terrain_z = terrain.GetHeight(map, sel:GetPos())
			else
				local x, y = HexToWorld(sel.q, sel.r)
				terrain_z = terrain.GetHeight(map, x, y)
			end
			local minz = terrain_z - max_track_negative_diff
			local maxz = terrain_z + max_track_height_diff
			local lbreak = 0
			if place_z < minz then
				lbreak = minz - place_z
			elseif place_z > maxz then
				lbreak = place_z - maxz	
			end
			if lbreak > limit_break then
				limit_break, limit_break_idx, placement_ok = lbreak, idx, false	
			end
			total_dz = total_dz + abs(place_z - terrain_z)
		end
		cur_len = cur_len + el_len
	end
	return placement_ok, total_dz, limit_break_idx
end

local function get_element_pos(element)
	if IsValid(element) then
		return element:GetPos()
	end
	return point(HexToWorld(element.q, element.r))
end

function AdjustSectionPlacements(map, sections, elements, adjust_iter)
	local iter = 1
	local adjusted = true
	while adjusted and (iter <= (adjust_iter or iter)) do
		adjusted = false
		for i, section in ipairs(sections) do
			section.z_diff = section.end_z - section.start_z
			-- check the placement offsets for all elements to see if the placement is ok
			local ok, ref_dz, break_idx = eval_section_placement(map, section)
			if not ok then
				--printf("section %d break point element: %d", i, break_idx)
				-- make sure break_idx is valid
				if break_idx < 2 then
					break_idx = #section.elements / 2
				end
				if break_idx < 2 then
					break_idx = nil
				end
			end
			if break_idx then
				-- update section ids for the remaining sections
				for j = i + 1, #sections do
					sections[j].id = j + 2
				end
				
				-- insert a flat section consisting of the cut element
				local el = section.elements[break_idx]
				local breakz = terrain.GetHeight(map, get_element_pos(el))
				local el_idx = table.find(elements, el)
				local len = element_len(el)

				table.insert(sections, i + 1, {
					id = i + 1,
					start_z = breakz,
					end_z = breakz,
					start_idx = el_idx,
					end_idx = el_idx,
					elements = { el },
					len = len,
				})
				sections[el] = sections[i + 1]
				-- move the rest of the elements to a new sloped section
				local rem = {
					id = i + 2,
					elements = {},
					start_z = breakz,
					end_z = section.end_z,
					len = 0,
					world_len = 0,
				}
				section.end_z = breakz
				for i = break_idx + 1, #section.elements do
					local el = section.elements[i]
					local z = terrain.GetHeight(map, get_element_pos(el))
					local el_idx = table.find(elements, el)
					local len = element_len(el)
					rem.start_idx = rem.start_idx or el_idx
					rem.end_idx = el_idx
					rem.z_diff = z - rem.start_z
					rem.len = rem.len + len
					rem.elements[#rem.elements + 1] = el
					sections[el] = rem
				end
				if rem.len > 0 then
					table.insert(sections, i + 2, rem)
				end
				
				while #section.elements >= break_idx do
					table.remove(section.elements)
				end
				
				adjusted = true
				break
			end
		end		
	end
end

function AddSectionFromElements(map, sections, elements, start_idx, end_idx, cursor_elements)
	local start_z, end_z
	if cursor_elements or start_idx == 1 or start_idx == #elements then
		start_z = terrain.GetHeight(map, get_element_pos(elements[start_idx]))
	else
		start_z = terrain.GetHeight(map, get_element_pos(elements[start_idx - 1]))
	end
	if cursor_elements or end_idx == #elements or end_idx == 1 then
		end_z = terrain.GetHeight(map, get_element_pos(elements[end_idx]))
	else
		end_z = terrain.GetHeight(map, get_element_pos(elements[end_idx + 1]))
	end
	local section = {
		id = #sections + 1,
		start_z = start_z,
		end_z = end_z,
		start_idx = start_idx,
		end_idx = end_idx,
		elements = {},
		len = 0,		
	}
	for i = start_idx, end_idx do
		local el = elements[i]
		table.insert(section.elements, el)
		local len = element_len(el)
		section.len = section.len + len
		sections[el] = section
	end
	sections[#sections + 1] = section
end

function ProcessTrackElements(map, elements, start_element, adjust_iter)
	if #elements == 0 then return end
	--DbgClearTexts()
	local cursor_elements = not IsValid(elements[1]) or IsKindOf(elements[1], "CursorGridElement")
	local num_elements = #elements
	if not cursor_elements and #elements > 1 then
		OrderTrackElements(map, elements, start_element)
		local track = elements[1].track_obj
		track.start_el = elements[1]
		track.end_el = elements[#elements]
		track:SetPos(track.start_el:GetPos())
	else
		num_elements = 0
		for i, el in ripairs(elements) do
			if not IsValid(el) or el:IsValidPos() then
				num_elements = i
				break
			end
		end
		if num_elements < 1 then
			return
		end
	end	
	-- check first and last elements, if they're station connector elements they need their own sections as they can't be moved or tilted
	local sections = {}
	local start_idx, end_idx = 1, num_elements
	if elements[1].station then
		AddSectionFromElements(map, sections, elements, 1, 1, cursor_elements)
		start_idx = 2
	end
	if elements[end_idx].station then
		end_idx = end_idx - 1
	end
	-- assign the rest to a single "starting" section, then adjust the problematic elements to split and create new sections
	AddSectionFromElements(map, sections, elements, start_idx, end_idx, cursor_elements)
	if elements[num_elements].station then
		AddSectionFromElements(map, sections, elements, num_elements, num_elements, cursor_elements)
	end
	AdjustSectionPlacements(map, sections, elements, adjust_iter)
	
	for i, section in ipairs(sections) do
		--printf("Section %d: [%d] -> [%d]", i, section.start_z, section.end_z)
		section.z_diff = section.end_z - section.start_z
		section.world_len = 0
		section.elem_len = {}
		section.elem_pos = {}
		for _, el in ipairs(section.elements) do
			local len = element_len(el)
			section.elem_len[el] = len
			section.elem_pos[el] = section.world_len + len / 2
			section.world_len = section.world_len + len
		end
	end
	
	SetPillars(elements, "pillared ends")
	local skew_scale = const.SkewScale
	
	local object_hex_grid = map.object_hex_grid
	for idx, el in ipairs(elements) do
		local section = sections[el]
		if section then
			local section_idx = idx - section.start_idx
			
			--DbgAddText(string.format("[%d]%d:%d", idx, table.find(sections, section), section_idx), el:GetPos(), const.clrYellow)
			
			local z = section.start_z + MulDivRound(section.elem_pos[el], section.z_diff, section.world_len)
			local q, r
			if IsValid(el) then
				el:SetPos(el:GetPos():SetZ(z))
				q, r = WorldToHex(el:GetPos())
			else
				q, r = el.q, el.r
			end
			local z_offs = MulDivRound(section.z_diff, skew_scale, section.world_len)
			
			local section_dir
			local element = IsKindOf(el, "CursorGridElement") and el.node or el
			local c1 = element.connections[1]
			local c2 = element.connections[2]
			if not c1 then
				local other_el = GetAdjacentTrackElementToConnect(map, element)
				if other_el then
					--printf("element %d/%d connects to other track", idx, #elements)
					c1 = {q = other_el.q, r = other_el.r }
				end
			end
			if not c2 then -- check if we need to visually adjust the under construction elements before they are actually connected to that other track
				local other_el = GetAdjacentTrackElementToConnect(map, element, c1)
				if other_el then
					--printf("element %d/%d connects to other track", idx, #elements)
					c2 = {q = other_el.q, r = other_el.r }
				end
			end
			
			local entity, track_angle, turn_dir = GetTrackEntity(element, c1, c2, el.pillared)
			local track_dir = HexAngleToDirection(track_angle)
			
			if section_idx > 0 then		
				local prev_el = section.elements[section_idx] -- section_idx is 0-based
				local pq, pr
				if IsValid(prev_el) then
					pq, pr = WorldToHex(prev_el:GetPos())
				else
					pq, pr = prev_el.q, prev_el.r
				end
				section_dir = HexGetDirection(pq, pr, q, r)
			elseif #section.elements > 1 then
				local next_el = section.elements[2] -- section_idx is 0-based and we're on idx 0
				local nq, nr
				if IsValid(next_el) then
					nq, nr = WorldToHex(next_el:GetPos())
				else
					nq, nr = el.q, el.r
				end
				section_dir = HexGetDirection(q, r, nq, nr)
			else
				section_dir = track_dir
			end
			el.direction = turn_dir
			el.traverse_pitch = atan(z_offs, skew_scale)
			
			if turn_dir == 0 and track_dir ~= section_dir then
				z_offs = -z_offs
			end
			
			if IsValid(el) then
				if entity ~= el:GetEntity() then
					el:ChangeEntity(entity)
					el.entity = entity
					local proxy = GetConstructionProxy(el, "dont add")
					if IsValid(proxy) then -- force recreate the proxy
						DoneObject(proxy)
						GetConstructionProxy(el)
					end
				end
				if not el.station then
					el:SetAngle(track_angle)
					el:SetSkewX(z_offs)
				end
			else
				el.track_entity = entity
				el.track_skew = z_offs
			end
		end
	end
end