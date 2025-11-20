local function LandscapeMarkShape(map, shape, obj)
	local landscape = Landscapes[LandscapeMark]
	if not landscape then
		return
	end
	local primes, bbox = Landscape_MarkShape(map, LandscapeMark, shape, obj, map.landscape_grid, map.object_hex_grid)
	if not primes then
		return
	end
	landscape.bbox = Extend(landscape.bbox, bbox)
	landscape.primes = landscape.primes + primes
	return true
end

local function ClearObstructions(obj, obj_prefab_marker, landscape_pos)
	local map = obj:GetMap()
	local pos = obj:GetPos()
	local angle = obj:GetAngle()
	local shape = obj:GetFlattenShape()

	--DrawHexesShape(shape, pos, obj:GetAngle(), const.clrYellow)

	LandscapeMarkCancel()
	
	local landscape = LandscapeMarkStart(map, landscape_pos or pos)
	assert(landscape)
	local success = LandscapeMarkShape(map, shape, obj)
	assert(success)

	local function ClearObstruction(obj)
		--DbgAddCircle(obj:GetVisualPos(), obj:GetRadius(), green)
		local col = obj:GetCollectionIndex()
		local prefab_marker = col ~= 0 and obj_prefab_marker[obj]
		if prefab_marker and prefab_marker.SaveCollections then
			-- NOTE: don't respect ZONE removal allowance - garbage them all
			for idx, obj in ripairs(prefab_marker.spawned_objects) do
				if IsValid(obj) then
					if obj:GetCollectionIndex() == col then
						RemoveUnderConstruction(obj)
						DoneObject(obj)
						table.remove(prefab_marker.spawned_objects, idx)
					end
				else
					table.remove(prefab_marker.spawned_objects, idx)
				end
			end
			if table.icount(prefab_marker.spawned_objects) == 1 then
				prefab_marker.spawned_objects = false
				prefab_marker.oprhaned = true
			end
		else
			RemoveUnderConstruction(obj)
			DoneObject(obj)
		end
	end

	LandscapeForEachObstructor(landscape.mark, ClearObstruction)
	Landscape_FixBuildable(landscape, landscape.grid, map.buildable.z_grid, buildUnbuildableZ(), guim / 3)
	LandscapeFinish(landscape.mark)
end

local function ApplyMarkerProperties(object, marker)
	local pos = marker:GetPos():SetInvalidZ()
	object:SetPos(pos)
	object:SetMirrored(marker:GetMirrored())
	object:SetAxis(marker:GetAxis())
	object:SetAngle(marker:GetAngle())
	object:SetScale(marker:GetScale())
	object:SetColorModifier(marker:GetColorModifier())
	object:SetGameFlags(const.gofPermanent)
end

local function SpawnMarkerBuilding(marker, class, map)
	local building = PlaceBuildingIn(class, map)
	ApplyMarkerProperties(building, marker)
	return building
end

local function SpawnMarkerObject(marker, class, map)
	local object = PlaceObjectIn(class, map)
	ApplyMarkerProperties(object, marker)
	return object
end

function UnionHexesShape(hexes, union, used)
	for _, hex in ipairs(hexes) do
		local x, y = hex:xy()
		if not (used[x] and used[x][y]) then
			used[x] = used[x] or {}
			used[x][y] = true
			table.insert(union, hex)
		end
	end
end

function DrawHexesShape(shape, pos, angle, color)
	local q, r = WorldToHex(pos)
	local hex_angle = HexAngleToDirection(angle)
	for _, hex in ipairs(shape) do
		local x, y = HexRotate(hex:x(), hex:y(), hex_angle)
		local pt_q, pt_r = q + x, r + y
		local hex_center = point(HexToWorld(pt_q, pt_r))
		DbgAddVector(hex_center, axis_z, color)
	end
end

function OnMsg.RandomMapGen_PlaceArtefacts(env)
	local rand, rrand, trand, crand, grand = table.unpack(env.rhelpers)
	local map = env.map		-- currently being random-generated undeground map

	local function RandomMapGen_PlaceArtefacts_UndergroundWonders()
		map:SuspendPassEdits("RandomMapGen_PlaceArtefacts_Underground")
		local markers = map:MapGet("map", "BuriedWonderMarker")
		if #markers > 0 then
			local shuffled_wonders = table.copy(const.BuriedWonders)
			local num_wonders = #shuffled_wonders
			table.shuffle(shuffled_wonders, rand)
			local spawned_wonders = {}

			for index,marker in ipairs(markers) do
				local wrapped_index = 1 + ((index-1) % num_wonders)
				local wonder_class = shuffled_wonders[wrapped_index]
				spawned_wonders[#spawned_wonders + 1] = wonder_class
				local wonder = SpawnMarkerBuilding(marker, wonder_class, map)

				ClearObstructions(wonder, map.obj_prefab_marker)
				DoneObject(marker)
			end

			-- rm_print("Spawned underground wonders:", spawned_wonders, "from", const.BuriedWonders)
		end
		map:ResumePassEdits("RandomMapGen_PlaceArtefacts_Underground")
	end
	
	local function RandomMapGen_PlaceArtefacts_Passages(env)
		local rm_print = env.rm_print
		
		local main_mapdata = MainMap and MainMap.mapdata		-- this seems to be the main "Surface" map
		local main_loaded = main_mapdata and main_mapdata.Environment == "Surface"

		local map = env.map		-- this is the currently being random-generated undeground map
		map:SuspendPassEdits("RandomMapGen_PlaceArtefacts_Passages")
		local markers = map:MapGet("map", "SurfacePassageMarker")

		if main_loaded then
			table.shuffle(markers, rand)

			local successfull_passages = {}
			local desired_amount_of_passages = 2
			while #successfull_passages < desired_amount_of_passages and #markers > 0 do
				local marker = table.remove(markers)
				-- TODO: how can the marker in the Underground map be OK on the Surface map as position?!?!
				local underground_passage = SpawnUndergroundPassage(MainMap, marker:GetPos(), marker:GetAngle(), const.RandomMap.UndergroundPassagesMinDistance, successfull_passages)
				if underground_passage then
					ClearObstructions(underground_passage, MainMap.obj_prefab_marker)
					local passage = SpawnMarkerBuilding(marker, "SurfacePassage", map)
					passage:Link(underground_passage)
					table.insert(successfull_passages, passage)

					local landscape_pos
					local UnbuildableZ = buildUnbuildableZ()
					if map.buildable:GetZ(WorldToHex(passage)) == UnbuildableZ then
						local shape = passage:GetFlattenShape()
						local q, r = WorldToHex(passage)
						local hex_angle = HexAngleToDirection(passage:GetAngle())
						local closest_2d2
						for _, hex in ipairs(shape) do
							local hx, hy = hex:xy()
							local x, y = HexRotate(hx, hy, hex_angle)
							local pt_q, pt_r = q + x, r + y
							local build_z = map.buildable:GetZ(pt_q, pt_r)
							if build_z ~= UnbuildableZ then
								local hex_dist2d2 = hx * hx + hy * hy
								if not landscape_pos or hex_dist2d2 < closest_2d2 then
									landscape_pos = point(HexToWorld(pt_q, pt_r))
									closest_2d2 = hex_dist2d2
								end
							end
						end
					end
					ClearObstructions(passage, map.obj_prefab_marker, landscape_pos)
					
					local is_valid = passage:IsValidPlacement()
					if is_valid then
						DoneObject(marker)
					else
						marker.editor_text_color = RGB(255,0,0)
					end
				end
			end

			if #successfull_passages < desired_amount_of_passages then
				rm_print("Failed to spawn desired amount of underground passages. Spawned", #successfull_passages, "/", desired_amount_of_passages)
			end
		else
			rm_print("Missing surface map. Cannot spawn passages.")
		end

		for _,marker in ipairs(markers) do
			DoneObject(marker)
		end
		
		map:ResumePassEdits("RandomMapGen_PlaceArtefacts_Passages")
	end

	local mapdata = env.map.mapdata
	if not IsGameRuleActive("NoUndergroundAndAsteroids") and mapdata.Environment == "Underground" then 
		RandomMapGen_PlaceArtefacts_UndergroundWonders(env)
		RandomMapGen_PlaceArtefacts_Passages(env)
	end
end

function OnMsg.RandomMapGen_PlaceObstructions(env)
	local rand, rrand, trand, crand, grand = table.unpack(env.rhelpers)

	local function RandomMapGen_PlaceObstructions_CaveIns(map)
		map:SuspendPassEdits("RandomMapGen_PlaceObstructions_CaveIns")
		local markers = map:MapGet("map", "CaveInMarker")
		for index,marker in ipairs(markers) do
			local blocker = SpawnMarkerObject(marker, "CaveInRubble", map)
			ClearObstructions(blocker, map.obj_prefab_marker)
			DoneObject(marker)
		end
		
		map:ResumePassEdits("RandomMapGen_PlaceObstructions_CaveIns")
	end
	
	local function RandomMapGen_PlaceObstructions_TunnelBlockers(map)
		map:SuspendPassEdits("RandomMapGen_PlaceObstructions_TunnelBlockers")
		local markers = map:MapGet("map", "TunnelBlockerMarker")
		for index,marker in ipairs(markers) do
			local blocker = SpawnMarkerObject(marker, "TunnelBlockerRubble", map)
			ClearObstructions(blocker, map.obj_prefab_marker)
			DoneObject(marker)
		end
		
		map:ResumePassEdits("RandomMapGen_PlaceObstructions_TunnelBlockers")
	end

	local map = env.map
	if not IsGameRuleActive("NoUndergroundAndAsteroids") and map.mapdata.Environment == "Underground" then
		RandomMapGen_PlaceObstructions_CaveIns(map)
		RandomMapGen_PlaceObstructions_TunnelBlockers(map)
	end
end

local function PickUndergroundMap()
	local gen = GetRandomMapGenerator(MainMap)
	local seed = gen and gen.Seed or AsyncRand()

	local underground_maps = { 
		"BlankUnderground_01",
		"BlankUnderground_02",
		"BlankUnderground_03",
		"BlankUnderground_04",
	}
	return table.rand(underground_maps, seed)
end

GameVar("UndergroundMap", false)

function GenerateAdditionalMaps()
	if IsGameRuleActive("NoUndergroundAndAsteroids") then return end

	assert(not UndergroundMap)
	if CurrentMap.mapdata.Environment == "Surface" then
		local underground_map = PickUndergroundMap()
		local underground_map_data = MapData[underground_map]:CreateInstance()
		underground_map_data.map_randomizeseed = false
		underground_map_data.Seed = UIColony.map_seed
		local underground_preset = underground_map_data.RandomMapPreset or "Underground"
		local params = {
			map_name = underground_map,
			map_slot = 2,
			map_preset = underground_preset,
			mapdata = underground_map_data,
			dont_gen_additional = true,
			no_new_game = true,
			on_map_generated = function(map)
				UndergroundMap = map
			end,
		}
		if GeneratingMap then
			GenerateNextMap = params
		else
			GenerateRandomMap(underground_map, underground_preset, params)
		end
	end
end
