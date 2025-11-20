-- sets a new mesh (a parabola between the 2 points) for the given line
function PolylineSetParabola(line, from, to)
	-- no line?
	if not line then return end
	
	-- parabola through (0,0), (50,100), (100,0)
	local function parabola(x)
		return 4*x - (x*x)/25
	end
	
	local parabola_h = Min(from:Dist(to), 10*guim)
	local pos_lerp = ValueLerp(from, to, 100)
	local steps = 10
	
	local vertices = {}
	for i=0,steps,1 do
		local x = i*(100/steps)
		local pos = pos_lerp(x)
		pos = pos:AddZ(parabola(x)*parabola_h/100)
		table.insert(vertices, pos)
	end
	
	line:SetMesh(vertices, RGB(255,255,255))
end

-- namespace
DroneDebug = {}
GameVar("DroneDebugInfo", false)
GameVar("DroneDebugObjects", {})

function getgoto(drone)
	return drone["goto_target"]
end

-- resolves a debug-property for a drone
function DroneDebug.Resolve(drone, property)
	local property_type = type(property)
	if property_type == "string" and drone:HasMember(property) then
		local value = drone[property]
		if IsValid(value) then
			return value:GetVisualPos()
		elseif IsPoint(value) then
			return value
		else
			return property.." = "..tostring(value)
		end
	elseif property_type == "function" then
		return DroneDebug.Resolve(drone, property(drone))
	elseif IsValid(property) then
		return property:GetVisualPos()
	elseif IsPoint(property) then
		return property
	else
		return tostring(property).." (?)"
	end
end

-- updates a single debug line
DroneDebug.LineUpdateThreshold = (2*2)*(guim*guim) --squared
function DroneDebug.UpdateSingleLine(drone, idx, line_end)
	-- get the line
	local all_lines = DroneDebugObjects[drone].lines
	if #all_lines < idx then
		all_lines[idx] = PlaceObject("Polyline", nil, CurrentMap)
		all_lines[idx]:SetDepthTest(true)
	end
	local line = all_lines[idx]
	
	-- check if line has changed too much
	local line_begin = drone:GetVisualPos()
	if line.vertices and #line.vertices > 0 then
		if line_begin:Dist2(line.vertices[1]) < DroneDebug.LineUpdateThreshold and
			line_end:Dist2(line.vertices[#line.vertices]) < DroneDebug.LineUpdateThreshold
		then
			return
		end
	end
	
	PolylineSetParabola(line, line_begin, line_end)
	line:SetPos(AveragePoint2D(line.vertices))
end

-- updates all debug lines for a drone, effectivly removing unused and adding new ones
function DroneDebug.UpdateLines(drone, props)
	-- check for correctness
	if not IsValid(drone) or not props then return end
	
	-- create non-existing objects (first time for this drone)
	if not DroneDebugObjects[drone] then
		DroneDebugObjects[drone] = {}
	end
	local objs = DroneDebugObjects[drone]
	if not objs.lines then
		objs.lines = {}
	end
	
	-- update each line
	local curr_line = 1
	for i,prop in ipairs(props) do
		local value = DroneDebug.Resolve(drone, prop)
		if IsPoint(value) then
			DroneDebug.UpdateSingleLine(drone, curr_line, value)
			curr_line = curr_line + 1
		end
	end
	
	-- remove unused lines
	-- curr_line-1 because curr_line was incremented one more time
	if #objs.lines > curr_line - 1 then
		for i=curr_line,#objs.lines,1 do
			DoneObject(objs.lines[i])
			table.remove(objs.lines,  i)
		end
	end
end

-- updates drone properties, effectivly updating the floating text
DroneDebug.TopSpot= false
function DroneDebug.UpdateProperties(drone, props)
	-- check for correctness
	if not IsValid(drone) or not props then return end
	
	-- create non-existing objects (first time for this drone)
	if not DroneDebugObjects[drone] then
		DroneDebugObjects[drone] = {}
	end
	local objs = DroneDebugObjects[drone]
	local has_top_spot = drone:HasSpot("Resource") 
	if not objs.text then
		if not DroneDebug.TopSpot then
			local spot = has_top_spot and drone:GetSpotBeginIndex("Resource") or drone:GetSpotBeginIndex("Origin")
			DroneDebug.TopSpot = spot
		end
		objs.text = PlaceObject("Text", nil, CurrentMap)
		objs.text:SetDepthTest(has_top_spot)
		drone:Attach(objs.text, DroneDebug.TopSpot)
	end
	
	-- get the new contents
	local content = {}
	for i,prop in ipairs(props) do
		local value = DroneDebug.Resolve(drone, prop)
		if not IsPoint(value) then
			content[#content+1] = tostring(value)
			-- not a property
		end
	end
	content = table.concat(content, "\n")
	
	-- no changes in the actual text content
	if content == objs.text:GetText() then return end
	
	-- update the text object
	objs.text:SetPos(drone:GetVisualPos())
	objs.text:SetText(content)
end

-- removes unused text and lines for not visited drones
function DroneDebug.CleanObjects(visited_drones)
	DroneDebug.TopSpot = false
	-- no objects, don't waste time
	if not next(DroneDebugObjects) then return end
	
	-- set of visited drones
	local visited_set = {}
	for i,drone in ipairs(visited_drones) do
		visited_set[drone] = true
	end
	
	-- gather unused drones
	for drone,objs in pairs(DroneDebugObjects) do
		if not visited_set[drone] then
			local objs = DroneDebugObjects[drone]
			DoneObject(objs.text)
			-- clean lines
			for i,line in ipairs(objs.lines) do
				DoneObject(line)
			end
			
			DroneDebugObjects[drone] = nil
		end
	end
end

-- shows the information for all drones
function DroneDebug.ShowInfo()
	-- configuration must be ON
	if not DroneDebugInfo then
		-- remove all debug objects before quitting
		DroneDebug.CleanObjects({})
		return
	end
	
	-- find all drones
	local label = DroneDebugInfo.label or "Drone"
	local all_drones = UICity.labels[label]
	
	-- no drones? :(
	if all_drones then
		for i,drone in ipairs(all_drones) do
			DroneDebug.UpdateProperties(drone, DroneDebugInfo)
			DroneDebug.UpdateLines(drone, DroneDebugInfo)
		end
	end
	
	DroneDebug.CleanObjects(all_drones)
end


-- start the drone-debugging thread
function StartDroneDebug()
	DroneDebug.thread = CreateGameTimeThread(function()
		while DroneDebug.thread == CurrentThread() do
			procall(DroneDebug.ShowInfo)
			Sleep(1000)
		end
	end)
end

----

if FirstLoad then
	g_MapObjectStats = false
end

function BuriedObjectStats(maps)
	local list = ObjectStatsInit(maps)
	if #list == 1 and list[1] == GetMapName() then
		ObjectStatsForCurrentMap()
		ObjectStatsDone()
	else
		CreateRealTimeThread(function()
			ForEachMap(list, ObjectStatsForCurrentMap)
			ObjectStatsDone()
		end)
	end
end

function ObjectStatsInit(maps)
	g_MapObjectStats = {}
	local list = {}
	if type(maps) == "string" and maps == "prefabs" then
		local mapsPath = "Maps"
		local prefabsTable = io.listfiles(mapsPath, "Prefab*", "folders")
		for i,v in ipairs(prefabsTable) do
			local name = string.match(v, mapsPath .. "/(.*)")
			table.insert(list,  name)
		end
	elseif type(maps) == "table" then
		list = maps
	else
		list[1] = GetMapName()
	end
	return list
end

function ObjectStatsForCurrentMap()
	local objs = CurrentMap:MapGet("map")
	local map = GetMapName()
	for i = 1, #objs do
		local o = objs[i]
		local entry = {}
		entry.map = map
		entry.class = o.class
		local pos = o:GetVisualPos()
		entry.objectZ = pos:z()
		entry.terrainHeight = terrain.GetSurfaceHeight(map, pos)
		entry.heightDiff = entry.objectZ and (entry.objectZ - entry.terrainHeight) or 0
		entry.validz = o:IsValidZ() and "true" or "false"
		entry.rotAxisZ = o:GetAxis():z()
		entry.vertical = entry.rotAxisZ >= 3950 and "true" or "false"
		entry.angle = o:GetAngle()/60 --in degrees
		local bbox = o:GetObjectBBox()
		entry.minZ = bbox:minz()
		entry.maxZ = bbox:maxz()
		entry.sizeZ = bbox:sizez()
		entry.buriedPercent = entry.sizeZ ~= 0 and ((entry.terrainHeight - entry.minZ) * 100 / entry.sizeZ) or 0
		g_MapObjectStats[#g_MapObjectStats + 1] = entry
	end
end

function ObjectStatsDone()
	local fields = { "map", "class", "objectZ", "terrainHeight", "heightDiff", "validz", "rotAxisZ", "vertical", "angle", "minZ", "maxZ", "sizeZ", "buriedPercent" }
	local captions = { "Map name", "Object class", "Object Z value", "Terrain Height", "Height Difference", "Is valid Z", "Rotation Axis Z", "Vertical", "Angle", "Min Z", "Max Z", "Z Size", "Buried Percent" }
	local filename = "MapObjectStats.csv"
	SaveCSV(filename, g_MapObjectStats, fields, captions)
end

function CutTerrainObjects()
	local obj_to_change = "Cliff_01, Cliff_02, Cliff_03, CliffDark_01, CliffDark_02, CliffDark_03, Rocks_01, Rocks_02, Rocks_03"
	local obj_changed = 0
	local map = CurrentMap
	local objs = map:MapGet("map", obj_to_change)
	for _, o in ipairs(objs) do
		local rotAxisZ = o:GetAxis():z()
		local vertical = rotAxisZ >= 3950
		local tilted = not vertical and rotAxisZ >= 3000
		if vertical or tilted then
			local pos = o:GetVisualPos()
			local min_height = terrain.GetSurfaceHeight(map, pos)
			local bbox = o:GetObjectBBox()
			local half_width = (bbox:maxx() - bbox:minx()) / 2
			local half_height = (bbox:maxy() - bbox:miny()) / 2
			for y = 0, 2 do
				for x = 0, 2 do
					local x_coord = pos:x() - ((x % 2) and 1 or -1) * half_width
					local y_coord = pos:y() - ((y % 2) and 1 or -1) * half_height
					local curr_pos = point(x_coord, y_coord)
					min_height = Min(terrain.GetSurfaceHeight(map, curr_pos), min_height)
				end
			end
			local minZ = bbox:minz()
			local sizeZ = bbox:sizez()
			local buriedPercent = sizeZ ~= 0 and ((min_height - minZ) * 100 / sizeZ) or 0
			
			if (buriedPercent > 38 and not tilted) or buriedPercent > 72 then
				local new_obj
				if buriedPercent > 72 and not tilted or buriedPercent > 88 then
					new_obj= PlaceObject(o.class .. "_66", nil, CurrentMap)
				else
					new_obj = PlaceObject(o.class .. "_33", nil, CurrentMap)
				end
				new_obj:CopyProperties(o)
				new_obj:SetGameFlags(const.gofPermanent)
				DoneObject(o)
				obj_changed = obj_changed + 1
			end
		end
	end
		
	print("Changed " .. obj_changed .. " objects.")
end


local UnbuildableZ = buildUnbuildableZ()

function VisBuildable(pt)
	pt = pt or GetTerrainCursor()
	local used = {}
	local h, s, v = UIL.RGBtoHSV( 200, 150, 150 )
	for x=-100,100 do
		for y=-100,100 do
			local q, r = WorldToHex(pt + point(x*guim, y*guim))
			local q_r = tonumber(q) .. ":" .. tonumber(r)
			if not used[q_r] then
				used[q_r] = true
				local pos = point(HexToWorld(q, r))
				local z = GetBuildableZ(q, r)
				local color
				if z ~= UnbuildableZ then
					color = RGB(UIL.HSVtoRGB( xxhash64(z) % 200, xxhash64(z+1) % 200 + 50, xxhash64(z+2) % 200 + 50))
					ptprintf( { pos = pos, color = color, radius = guim*3, depth_test=true }, "%d", GetBuildableZ(q, r) )
				end
			end
		end
	end
end

config.ShowBuildablePlanes = true
if FirstLoad then
	DbgLastBuildableGrid = false
	DbgLastBuildableColors = false
	DbgLastShowBuildablePlanes = config.ShowBuildablePlanes
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	DbgLastBuildableGrid = false
	DbgLastBuildableColors = false
end

function DbgToggleBuildableGrid()
	if not CurrentMap or not CurrentMap.buildable.z_grid or hr.TerrainDebugDraw == nil then
		return
	end

	local src = CurrentMap.buildable.z_grid
	local UnbuildableZ = buildUnbuildableZ()
	local value_to_level
	local size = {}
	if not DbgLastBuildableColors or not DbgLastBuildableGrid or DbgLastShowBuildablePlanes ~= config.ShowBuildablePlanes then
		if config.ShowBuildablePlanes then
			value_to_level = {[UnbuildableZ] = 0}
			local colors = {RGBA(255, 255, 255, 255)}
			local width, height = src:size()
			local res = NewComputeGrid(width, height, "U", 8, 0)
			for y = 0, height - 1 do
				for x = 0, width - 1 do
					local z = src:get(x, y)
					size[z] = (size[z] or 0) + 1
					local level = value_to_level[z]
					if not level then
						level = #colors % 256
						if level == 0 then
							level = level + 1
						end
						value_to_level[z] = level
						colors[level + 1] = RGB(UIL.HSVtoRGB(50 + xxhash64(z) % 150, 255, 255))
					end
					res:set(x, y, level)
				end
			end
			DbgLastBuildableGrid = res
			DbgLastBuildableColors = colors
		else
			DbgLastBuildableGrid = HexGridMask(src, UnbuildableZ)
			DbgLastBuildableGrid:resize(DbgLastBuildableGrid:size(), 1)
			DbgLastBuildableColors = {green}
		end
		DbgLastShowBuildablePlanes = config.ShowBuildablePlanes 
	end

	if not DbgToggleTerrainGrid(DbgLastBuildableGrid, DbgLastBuildableColors) then
		DbgLastBuildableGrid = false
		DbgLastBuildableColors = false
	else
		DbgStartInspectPos(function(pos)
			local mx, my = pos:xy()
			local build_z = BuildableGrid.GetZ(CurrentMap.buildable, WorldToHex(pos))
			local level = value_to_level and value_to_level[build_z]
			local height = terrain.GetHeight(CurrentMap, mx, my)

			if level then
				return string.format("Build Z(%d, %d) = %d\nLevel: %d, Size: %d\nHeight: %d", mx, my, build_z, level, size[build_z], height)
			else
				return string.format("Build Z(%d, %d) = %d\nSize: %d\nHeight: %d", mx, my, build_z, size[build_z], height)
			end
		end)
	end
end

function tprof(n)
	CreateRealTimeThread( function()
		if GetMapName() ~= "POCMap_Alt_04" then
			CloseDialog("PGMainMenu")
			ChangeMap("POCMap_Alt_04")
			Sleep(500)
		end
		GetInGameInterface():SetMode("selection")
		Sleep(500)
		if n == 1 then
			SetCamera(point(154680, 426162, 9178), point(155586, 430058, 7550), "RTS", 8000 )
		elseif n == 2 then
			SetCamera(point(110318, 515016, 11645),point(113192, 512234, 11245),"RTS", 1825 )
		elseif n == 3 then
			SetCamera(point(144166, 444370, 11547),point(147851, 445924, 7547),"RTS",  7104 )
		elseif n == 4 then
			SetCamera(point(138935, 447055, 8694),point(142623, 448603, 7550),"RTS",2149 )
		end
		LockCamera()
	end)
end

if Platform.developer then

function CycleAllUnitEntitiesStates()
	local _, pos = GetCamera()
	if not pos then
		print("Move camera to look at passable!")
		return
	end
	
	local obj = PlaceObject("Shapeshifter", nil, CurrentMap)
	obj:SetPos(pos)
	--obj:SetScale(500)
	
	local entites = GetAllEntities()
	local count, errors = 0, 0
	for entity, _ in pairs(entites) do
		local entity_data = EntityData[entity]
		if entity_data and entity_data.category_Units then
			local states = GetStates(entity)
			if #states > 0 then
				obj:ChangeEntity(entity)
				for _, state in ipairs(states) do
					if not HasState(entity, state) then
						print(string.format("%s:%s is invalid", entity, state))
					else
						if not string.match(state, "^_") then	
							if IsErrorState(entity, GetStateIdx(state)) then
								errors = errors + 1						 
							 else
								obj:SetState(state)
								count = count + 1
							end
						end
					end
				end
			end
		end
	end
	DoneObject(obj)
	
	print("Valid states", count, "Error states", errors)
end

function debugTerrainDeposit(marker)
	if not marker or not marker.placed_obj then return end
	
	DbgClearTexts()
	DbgClearVectors()
	
	local info = TerrainDepositsInfo[marker.resource]
	local prop = PlaceObject("Object", nil, CurrentMap)
	
	local shown, queue = {}, { {WorldToHex(marker:GetPos())} }
	local bb = marker.placed_obj.bbox
	
	local total = 0
	
	while #queue > 0 do
		local q, r = queue[1][1], queue[1][2]
		
		local center = point(HexToWorld(q, r))
		
		if bb:Dist2D(center) < const.HexSize and not (shown[q] and shown[q][r]) then
			prop:SetPos(center)
			local amount = TerrainDeposit_GetAmount(FallbackOutline, prop, TerrainDepositGrid, info)
			
			local text = (amount / const.ResourceScale) .. "." .. (amount % const.ResourceScale)
			DbgAddText(text, center + point(0,0,30*guic), RGB(0, 0, 255))
			
			total = total + amount
			
			shown[q] = shown[q] or {}
			shown[q][r] = true
			
			for i = 1, #HexSurroundingsCheckShape do
				local dq, dr = HexSurroundingsCheckShape[i]:xy()
				if not (shown[q+dq] and shown[q+dq][r+dr]) then
					table.insert(queue, { q+dq, r+dr })				
				end
			end
		end
		table.remove(queue, 1)
	end
	
	print("total resource from this marker: " .. total/const.ResourceScale .. " " .. marker.resource)
	
	DoneObject(prop)
end

end -- Platform.developer


function OptimizeFadeCullForView()
	local min, max = 999999999, -1
	for k, kt in pairs(FadeCategories) do
		min = Min(min, kt.min > 0 and kt.min or 999999999)
		max = Max(max, kt.max < 999999999 and kt.max or -1)
	end
	min = min / 3
	max = max * 3
	local step = Max((max - min) / 10, 1)
	local iter = min
	local optimal_value = -1
	local optimal_count = 999999999
	
	hr.RCounters = 1
	hr.Shadowmap = 0
	while iter < max do
		hr.FadeCullRadius = iter
		WaitNextFrame(1)
		hr.FadeCullRadiusDebug = -1
		while hr.FadeCullRadiusDebug < 0 do
			WaitNextFrame(1)
		end
		if hr.FadeCullRadiusDebug < optimal_count then
			optimal_count = hr.FadeCullRadiusDebug
			optimal_value = iter
		end
		iter = iter + step
	end		
	print("FCR: ", optimal_value, " ObjCount: ", optimal_count)
end

function ScreenshotAllLM(cameraPreset)
	CreateRealTimeThread(function()
		local sets = { "TheMartian", "ColdWave", "DustStorm", "GreatDustStorm", "Terraformed", "WaterRain", "ToxicRain", "Dreamers", }
		local times = { "Dawn", "Morning", "Noon", "Evening", "Dusk", "Night", }
		
		cameraPreset = cameraPreset or Presets.Camera.Default.LMScreenshot

		if GetMapName() ~= cameraPreset.map then
			ChangeMap(cameraPreset.map)
		end
		cameraPreset:ViewStart() 
		
		local w, h = (UIL.GetScreenSize()/#times):xy()

		local function changeLm(setIndex, timeIndex, ...)
			local curr_lm = LightmodelPresets[sets[setIndex] .. "_" .. times[timeIndex]]
			SetLightmodelOverride(CurrentMap, 1, curr_lm)
			if curr_lm.night then
				NightLightsOn(CurrentMap, 100)
			else
				NightLightsOff(CurrentMap, 100)
			end
			Sleep(1000)
			return nil, sets[setIndex] .. "_" .. times[timeIndex]
		end 

		local image_path = ConvertToOSPath(string.format("AppData/Lightmodels/%s.png",cameraPreset.id))
		AsyncCreatePath("AppData/Lightmodels/")
		WriteScreenshotAtlas(image_path, point(w, h), point(#sets, #times), changeLm)
	end)
end

function TestFactionGeneration(choice_id, founding_faction_id, seed)
	PauseInfiniteLoopDetection("TestFactionGeneration")

	g_Legislature.IsSponsorFactions = empty_func
	g_Legislature.legislature_size = 100

	local results = { choice_id, founding_faction_id, tostring(seed), "" }
	
	local colonists = UIColony.city_labels.labels.Colonist
	local ncol = 100
	if #colonists < ncol then
		CheatSpawnNColonists(100 - #colonists)
	end
	for _, colonist in ipairs(colonists) do
		colonist.traits = { Male = true, Adult = true }
	end
	UIColony.city_labels.labels.FactionObject = colonists

	local seed, _ = seed or 0
	local orig_seed = seed
	
	for iteration=1,10 do
		g_FactionsHolder.assembly_choice = choice_id
		local weights = g_FactionsHolder:GetAssemblyChoiceFactionWeights(choice_id, founding_faction_id, seed)
		_, seed = BraidRandom(seed)
		g_FactionsHolder.assembly_choice_faction_weights = weights
		table.sortby_field_descending(weights, "weight")
		results[#results+1] = "  Weights: " .. table.concat(table.imap(weights, function(v) return string.format("%s:%d",v.faction_id, v.weight) end), ", ") .. string.format("    Seed:%d", seed)

		for votes = 1,10 do
			for i,colonist in ipairs(colonists) do
				InitFactionStandings(colonist, seed)
				_, seed = BraidRandom(seed)
			end
			g_FactionsHolder.active_factions = {}
			g_FactionsHolder:RecalcActiveFactions()
			-- results[#results+1] = "    Active: " .. table.concat(table.keys2(g_FactionsHolder.active_factions, "sorted"), ", ")
			g_Legislature:ElectMembers()
			local members = {}
			for k,v in pairs(g_Legislature.legislature_members) do
				members[#members+1] = { faction_id = k, seats = v }
			end
			table.sortby_field_descending(members, "seats")
			results[#results+1] = "    Seats: " .. table.concat(table.imap(members, function(v) return string.format("%s:%d",v.faction_id, v.seats) end), ", ")
		end
	end
	
	local filename = choice_id .. "-" .. founding_faction_id .. "-" .. tostring(orig_seed) .. ".txt"
	AsyncStringToFile(filename, table.concat(results, "\n"))
	OpenTextFileWithEditorOfChoice(filename)

	ResumeInfiniteLoopDetection("TestFactionGeneration")
end

function ColonyColorSchemesAtlas(filename)
	CreateRealTimeThread(function()
		AsyncCreatePath("AppData/ColonyColorSchemes/")
		local ccss = table.keys2(ColonyColorSchemes)		
		WriteScreenshotAtlas(
			ConvertToOSPath(string.format("AppData/ColonyColorSchemes/%s.png", filename or "ccs")), 
			UIL.GetScreenSize()/2, 
			point(#ccss, 1), 
			function(i)
				OverrideColonyColorScheme(ccss[i])
				Sleep(1000)
				return nil, ccss[i]
			end)
	end)
end

function ColonyColorSchemesScreenshots()
	CreateRealTimeThread(function()
		AsyncCreatePath("AppData/ColonyColorSchemes/")
		ForEachWriteScreenshot(table.keys2(ColonyColorSchemes), function(ccs_id)
			OverrideColonyColorScheme(ccs_id)
			Sleep(1000)
			return nil, string.format("AppData/ColonyColorSchemes/%s.png", ccs_id)
		end)
	end)
end