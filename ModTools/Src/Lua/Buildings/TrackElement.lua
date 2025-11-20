function HexGetTrackGridElement(hex_grid, q, r)
	return hex_grid:GetObject(q, r, "TrackGridElement")
end

DefineClass("TrackCCP3", { __parents = {"EntityClass", "ComponentCustomData"}, entity = "TrackCCP3" })
DefineClass("TrackPillarCCP3", { __parents = {"EntityClass", "ComponentCustomData"}, entity = "TrackPillarCCP3" })
DefineClass("TrackLeftCCP3", { __parents = {"EntityClass", "ComponentCustomData"}, entity = "TrackLeftCCP3" })
DefineClass("TrackRightCCP3", { __parents = {"EntityClass", "ComponentCustomData"}, entity = "TrackRightCCP3" })


DefineClass.TrackPillarBase = {
	__parents = { "EntityClass", "ComponentCustomData", "ComponentAttach" }
}
DefineClass("TrackPillarCCP3_Base", { __parents = { "TrackPillarBase"}, entity = "TrackPillarCCP3_Base" })
DefineClass("TrackLeftCCP3_Base", { __parents = { "TrackPillarBase"}, entity = "TrackLeftCCP3_Base" })
DefineClass("TrackRightCCP3_Base", { __parents = { "TrackPillarBase"}, entity = "TrackRightCCP3_Base" })

local track_entities = {
	straight = "TrackCCP3",
	straightPillar = "TrackPillarCCP3",
	left = "TrackLeftCCP3",
	right = "TrackRightCCP3"
}

local pillar_spacing = 3
function SetPillars(elements, force_pillared_ends)
	if not elements or #elements == 0 then
		return
	end
	local count = 0
	for i, e in ipairs(elements) do	
		if e.chunk then
			e.pillared = (e.chunk.chunk_start == e.idx or e.chunk.chunk_end == e.idx)
		elseif IsTrackElementStraight(e) then
			count = count + 1
			e.pillared = count % pillar_spacing == 0
		else
			e.pillared = true
		end
		if force_pillared_ends and (i == 1 or i == #elements) then
			e.pillared = true
		end
		if e.pillared then
			count = 0
		end
		if e.element then
			e.element.pillared = e.pillared
		end
	end
end

function IsTrackElementStraight(element, c1, c2)
	local connections = element.connections
	c1 = c1 or (connections and connections[1])
	c2 = c2 or (connections and connections[2])
	--if connections and 2 <= #connections then
	if c1 and c2 then
		--local c1 = connections[1]
		--local c2 = connections[2]
		local q = abs(c1.q - c2.q)
		local r = abs(c1.r - c2.r)
		return (q == 2 or q == 0) and (r == 2 or r == 0)
	end
	return true
end
function GetTrackEntity(self, c1, c2, pillared)
	local t = "straightPillar"	
	local angle, direction = GetTrackAngle(self, c1, c2)
	if direction == 0 then
		if pillared == nil then
			pillared = self.pillared
		end
		t = pillared and "straightPillar" or "straight"
	else
		t = direction > 0 and "right" or "left"
	end
	return track_entities[t], angle, direction
end

function GetTrackAngle(self, c1, c2)
	c1 = c1 or self.connections[1]
	if not c1 then
		return 0, 0
	end
	c2 = c2 or (#self.connections >= 2 and self.connections[2])
	if c2 then
		local q = abs(c1.q - c2.q)
		local r = abs(c1.r - c2.r)
		local is_str = (q == 2 or q == 0) and (r == 2 or r == 0)
		--direction = +1 right, -1 left
		if not is_str then
			local my_pos
			if IsKindOf(self, "CursorGridElement") then
				my_pos = point(HexToWorld(self.node.q, self.node.r))
			else
				my_pos = point(HexToWorld(self.q, self.r))
			end
			local p1 = point(HexToWorld(c1.q, c1.r))
			local p2 = point(HexToWorld(c2.q, c2.r))
			local a1 = CalcOrientation(p1, my_pos)
			local a2 = CalcOrientation(p2, my_pos)
			if abs(a1 - a2) < 10800 then
				if a1 > a2 then
					return Min(a1, a2) + 10800, 1
				else
					return Min(a1, a2) - 10800/3, -1
				end
			else
				if a2 > a1 then
					return Max(a1, a2) + 10800, 1
				else
					return Max(a1, a2) - 10800/3, -1
				end
			end
		end
	end
	local direction = CalcOrientation(point(HexToWorld(c1.q, c1.r)), point(HexToWorld(self.q, self.r)))
	if self.track_obj and (self == self.track_obj.elements[1] or self == self.track_obj.elements_under_construction[1]) then
		return direction, 0
	end
	return direction + 10800, 0
end

DefineClass.TrackGridElement = {
	__parents = {
		"TransportGridObject",
		"Constructable",
		"NightLightObject",
		"AutoAttachObject",
		"WaypointsObj",
		"TaskRequester",
	},
	flags = {efApplyToGrids = false},
	entity = "InvisibleObject",
	broken = false,
	display_name = T(14404, "Track piece"),
	display_name_pl = T(14405, "Track pieces"),
	connections = false,
	is_tall = false,
	q = false,
	r = false,
	station = false,
	pillared = false,
	track_obj = false,
	direction = 0,
	tunnel_linked_element = false,
	traverse_pitch = 0,
	use_demolished_state = false,
	on_off_button = false,
	prio_button = false,
	sign_spot = "Origin",
	is_construction_site = false,
	rename_allowed = false,
	auto_connect = false,
	priority = 5,
	is_construction_complete = false,
	DisconnectPipe = empty_func,
	SetSuspended = empty_func,
	node_idx = false,
	count_as_building = false
}

TrackGridElement.GetShapePoints = GridObject.GetShapePoints
TrackGridElement.GetFlattenShape = GridObject.GetShapePoints
TrackGridElement.GetBuildShape = GridObject.GetShapePoints

function TrackGridElement:GetPriorityForRequest(req)
	return Clamp(TaskRequester.GetPriorityForRequest(self, req), -1, const.MaxBuildingPriority)
end

function TrackGridElement:Init()
	local t = self.is_construction_site and self.track_obj.elements_under_construction or self.track_obj.elements
	table.insert_unique(t, self)
end
function TrackGridElement:Done(done_map)
	if done_map then return end
	if self.is_construction_site and SelectedObj == self.track_obj then
		Msg("SelectionRemoved", self.track_obj)
	end
	local t = self.is_construction_site and self.track_obj.elements_under_construction or self.track_obj.elements
	table.remove_entry(t, self)
	if self.track_obj:CanDelete() then
		DoneObject(self.track_obj)
	end
end

local SetSkewX = CObject.SetSkewX
function TrackGridElement:SetSkewX(skew)
	SetSkewX(self, skew)
	if self.pillared then
		-- TrackPillarBase is terrain distorted, remove the skew
		self:ForEachAttach("TrackPillarBase", SetSkewX, -skew)
	end
end

function TrackGridElement:GameInit()
	-- our visuals are handled by ProcessTrackElements
	self:SetIsNightLightPossible(false, false)
	if not self.is_construction_site then
		self:Notify("TryConnectStations") -- notify self, because self.track_obj can be changed by AutoConnectTracks
	end
end

function TrackGridElement:TryConnectStations()
	self.track_obj:TryConnectStations()
end

function TrackGridElement:GetDisplayName()
	return T(14399, "Track")
end

function TrackGridElement:UpdateVisuals()
	local entity, angle, direction = GetTrackEntity(self)
	if entity and entity ~= self:GetEntity() then
		self:DestroyAttaches()
		self:ChangeEntity(entity)
		AutoAttachObjects(self)
		self.direction = direction
	end
	if angle and angle ~= self:GetAngle() and not self.station then
		self:SetAngle(angle)
	end
	self:BuildWaypointChains()
	if self:GetEnumFlags(const.efApplyToGrids) == 0 then
		QueueForEnableBlockPass(self)
	end
end

function TrackGridElement:ToggleDemolish()
	self.track_obj:ToggleDemolish()
end

function TrackGridElement:AreNightLightsAllowed()
	return self.track_obj:AreNightLightsAllowed()
end

function TrackGridElement:GetWorkNotPermittedReason()
end

function TrackGridElement:DroneApproach(drone, resource)
	return self.track_obj:DroneApproach(drone, resource)
end

TrackGridElement.ConnectPipe = empty_func
TrackGridElement.OnEnterUnit = empty_func

function TrackGridElement:SelectionPropagate()
	return self.track_obj
end

function TrackGridElement:AutoConnectTracks(is_start_element)
	local map = ResolveMap(self)
	if self.track_obj then
		ProcessTrackElements(map, self.track_obj.elements, is_start_element and self or nil)
	end
	if #self.connections > 1 then return end

	local object_hex_grid = map.object_hex_grid
	local q, r = self.q, self.r

	-- look in adjacent tiles for a track to connect
	local element
	local prev_element = #self.connections > 0 and HexGetTrackGridElement(object_hex_grid, self.connections[1].q, self.connections[1].r)
	
	if prev_element and not IsTrackElementStraight(prev_element) then
		-- only allow connection if we're a straight element in this case
		local dq, dr = q - self.connections[1].q, r - self.connections[1].r
		local el = HexGetTrackGridElement(object_hex_grid, q + dq, r + dr)
		if IsValid(el) and not table.find(self.track_obj.elements, el) and #el.connections < 2 then
			element = el
		end
	elseif self.station then
		-- we can only connect in one direction
		local station, spot_idx = IsPointStationTrackConnection(map.object_hex_grid, q, r)
		local spot = station and station:GetSpotBeginIndex("Trackdirection" .. spot_idx) or -1
		if spot >= 0 then
			local pos = station:GetSpotPos(spot)
			local cq, cr = WorldToHex(pos)
			local el = HexGetTrackGridElement(object_hex_grid, cq, cr)
			if IsValid(el) and not table.find(self.track_obj.elements, el) and #el.connections < 2 then
				-- make sure the connection is valid, i.e. the element would be straight, or it is currently connected to a straight element
				if not IsTrackElementStraightAfterAutoConnect(map, el) and #el.connections > 0 then
					local prev_el = HexGetTrackGridElement(object_hex_grid, el.connections[1].q, el.connections[1].r)
					if not IsTrackElementStraightAfterAutoConnect(map, prev_el) then
						el = nil -- no can do, double-turns are not allowed for animation reasons
					end
				end
				element = el
			end	
		end
	else
		for _, pt in ipairs(HexNeighbours) do
			local dq, dr = pt:xy()
			local adj_q, adj_r = q + dq, r + dr
			local el = HexGetTrackGridElement(object_hex_grid, adj_q, adj_r)
			if IsValid(el) and not table.find(self.track_obj.elements, el) and #el.connections < 2 then
				element = el
				break
			end
		end
	end
	
	if element and element.track_obj ~= self.track_obj then
		-- merge our track into the existing track_obj
		local track = element.track_obj
		local track_start = track.start_el
		local track_end = track.end_el
		local cur_start = self.track_obj.start_el
		local cur_end = self.track_obj.end_el
		
		assert(element == track_start or element == track_end or element.station)
		assert(self == cur_start or self == cur_end or self.station)
		
		-- transfer elements to the existing tracks and update their node_idx
		local elements = self.track_obj.elements
		local cs_elements = self.track_obj.elements_under_construction		
		self.track_obj.elements = {}
		self.track_obj.elements_under_construction = {}		
		for _, el in ipairs(elements) do
			track.elements[#track.elements + 1] = el
			track.elements[el] = true
			el.track_obj = track
			el.node_idx = #track.elements
		end
		for _, el in ipairs(cs_elements) do
			track.elements_under_construction[#track.elements_under_construction + 1] = el
			el.track_obj = track
			el.node_idx = #track.elements_under_construction		
		end	
		if #track.elements_under_construction == 0 then
			ProcessTrackElements(map, track.elements, is_start_element and self or nil)
		end
		self:Notify("TryConnectStations")
	elseif element then
		-- add the element to the track
		table.remove_value(element.track_obj, element)
		element.track_obj[element] = nil
		
		self.track_obj.elements[#self.track_obj.elements + 1] = element
		self.track_obj.elements[element] = true
		
		element.track_obj = self.track_obj
		element.node_idx = #self.track_obj.elements
		if #self.track_obj.elements_under_construction == 0 then
			ProcessTrackElements(map, self.track_obj.elements)
		end
		self:Notify("TryConnectStations")
	end
end

function TrackGridElement:ChangeEntity(entity, ...)
	Constructable.ChangeEntity(self, entity, ...)
	self:DestroyAttaches("TrackPillarBase")
	if self.pillared then
		local classname = entity .. "_Base"
		if g_Classes[classname] then
			local base = PlaceObjectIn(classname, self)
			self:Attach(base)
		end
	end
end

function TrackGridElement:Demolish(mass_delete)
	if self.track_obj and (mass_delete or #self.track_obj.elements_under_construction > 0) then
		self.track_obj:OnDemolish()
		return
	end
	local elements = self.track_obj.elements
	local idx = table.find(elements, self)
	if not idx then return end
	
	-- find next and previous pillared elements where the resulting tracks would start/end
	local first, last = idx, idx
	repeat 
		first = first + 1
	until not elements[first] or elements[first].pillared
	repeat
		last = last - 1
	until not elements[last] or elements[last].pillared

	local map = ResolveMap(self)
	if last <= 1 then
		-- shorten the track from the start
		if #elements - first < 2 then
			self.track_obj:OnDemolish()
			return
		end
		map:SuspendPassEdits("TrackElement:Demolish")
		for i, el in ripairs(elements) do
			if i < first then
				DoneObject(el)
			end
		end
		map:ResumePassEdits("TrackElement:Demolish")
		self.track_obj:UpdateEndElements()
	elseif first >= #elements then
		-- shorten the track from the end
		if last < 2 then
			self.track_obj:OnDemolish()
			return
		end
		map:SuspendPassEdits("TrackElement:Demolish")
		for i, el in ripairs(elements) do
			if i <= last then
				break
			else
				DoneObject(el)
			end
		end
		map:ResumePassEdits("TrackElement:Demolish")
		self.track_obj:UpdateEndElements()
	else
		-- split the track
		self.track_obj:DisconnectStations()
		local new_track = PlaceObjectIn("TrackBase", map)
		map:SuspendPassEdits("TrackElement:Demolish")
		for i, el in ripairs(elements) do
			if i >= first then
				-- move element to new track
				table.remove(elements, i)
				table.insert(new_track.elements, el)
				el.track_obj = new_track
			elseif i > last then
				DoneObject(el)
			else
				break
			end
		end
		map:ResumePassEdits("TrackElement:Demolish")
		self.track_obj:UpdateEndElements()
		new_track:UpdateEndElements()
		ProcessTrackElements(map, new_track.elements)
		ProcessTrackElements(map, elements)
	end
end

DefineClass.TrackConstructionSite = {
	__parents = {
		"ConstructionSite",
		"TrackGridElement"
	},
	entity = false,
	broken = false,
	prio_button = false,
	on_off_button = false,
	place_stockpile = false,
	is_construction_site = true,
	count_as_building = false,
	display_name = TrackGridElement.display_name,
	display_name_pl = TrackGridElement.display_name_pl,
	GetBuildShape = TrackGridElement.GetBuildShape,
	GetFlattenShape = TrackGridElement.GetFlattenShape,
	AreNightLightsAllowed = TrackGridElement.AreNightLightsAllowed,
	rename_allowed = false,
	priority = 2,
	temp_stock_container = false
}

function TrackConstructionSite:GetDisplayName()
	return T(14399, "Track")
end

function TrackConstructionSite:SetConstructionSiteEntity()
	local entity = self:PickEntity()
	self:ChangeEntity(entity)
end

function TrackConstructionSite:DroneApproach()
	return ConstructionSite.DroneApproach(self)
end

function TrackConstructionSite:ToggleDemolish()
	ConstructionSite.ToggleDemolish(self)
end

function TrackConstructionSite:ReturnResources()
	ConstructionSite.ReturnResources(self)
end

function TrackConstructionSite:DroneUnloadResource(...)
	ConstructionSite.DroneUnloadResource(self, ...)
end

function TrackConstructionSite:DroneWork(...)
	ConstructionSite.DroneWork(self, ...)
end

function TrackConstructionSite:UpdateVisuals()
	TrackGridElement.UpdateVisuals(self)
	if self.construction_group then
		self.construction_group[1]:QueueConstructionVisualizationRecalc()
	else
		self:QueueConstructionVisualizationRecalc()
	end
end

function TrackConstructionSite:IsBlockerClearenceComplete(ignore_group)
	if ignore_group and self.temp_stock_container and #self.temp_stock_container > 0 then
		return false
	end
	return ConstructionSite.IsBlockerClearenceComplete(self, ignore_group)
end

function TrackConstructionSite:AppendStockpilesUnderneath(arr)
	self.temp_stock_container = table.iappend(self.temp_stock_container or {}, arr)
	self.temp_stock_container = #self.temp_stock_container > 0 and self.temp_stock_container or nil
	self:Notify("ProcessAppendedStocks")
end

function TrackConstructionSite:ProcessAppendedStocks()
	if self.temp_stock_container then
		ConstructionSite.AppendStockpilesUnderneath(self, self.temp_stock_container)
		self.temp_stock_container = nil
		self.construction_group[1]:TestBlockerClearenceProgress()
	end
end

function TrackConstructionSite:Cancel()
	if #self.track_obj.elements > 0 then
		self.track_obj:OnDemolish()
		DoneObject(self.track_obj)
	end
	ConstructionSite.Cancel(self)
end

GameVar("g_ConstructedTracksQueue", {})
MapGameTimeRepeat("ConstructedTracksCheck", 500, function()
	local queue = {}
	for track, time in pairs(g_ConstructedTracksQueue) do
		if IsValid(track) and GameTime() > time and #track.elements_under_construction == 0 then
			if #track.elements > 0 then
				track.elements[1]:AutoConnectTracks()
				track.elements[#track.elements]:AutoConnectTracks()
				track:TryConnectStations()
			end
		elseif IsValid(track) then
			queue[track] = time
		end
	end
	g_ConstructedTracksQueue = queue
end)


function TrackConstructionSite:Complete(quick_build)
	if not IsValid(self) then
		return
	end
	if quick_build then
		self:OnQuickBuild()
	end
	
	-- check if we're completing an element from the currently active construction, cancel the construction in that case to force a clean state
	local igi = GetInGameInterface()
	if igi and igi:IsInMode("track_grid") then
		local controller = GetConstructionController("track_grid")
		if table.find(controller.placed_elements, self) then
			igi:SetMode("selection")
		end
	end
	
	local track = self.track_obj
	local element = self.broken or TrackGridElement:new({
		station = self.station,
		connections = self.connections,
		q = self.q,
		r = self.r,
		track_obj = track,
		node_idx = self.node_idx,
		pillared = self.pillared
	}, track)

	if self.broken then
		element.broken = nil
		element:SetVisible(true)
	else
		element:SetPos(self:GetPos())
		element:SetAngle(self:GetAngle())
		element:SetSkewX(self:GetSkewX())
		element:ChangeEntity(self:GetEntity())
	end	
	local reselect = SelectedObj == track
	if track.end_el == self then
		track.end_el = element
	elseif track.start_el == self then
		track.start_el = element
	end
	self.is_construction_complete = true
	DoneObject(self)
	element:ApplyToGrids()
	local cm1, cm2, cm3, cm4 = GetTracksPalette()
	SetObjectPaletteRecursive(element, cm1, cm2, cm3, cm4)	
	
	if #element.track_obj.elements_under_construction == 0 then
		local track_obj = element.track_obj
		local start_el = self.track_obj.elements[1]
		local end_el = self.track_obj.elements[#self.track_obj.elements]
		g_ConstructedTracksQueue[track_obj] = GameTime() + 500
		if not self.broken then
			local el1, el2 = self.track_obj.start_el, self.track_obj.end_el
			ProcessTrackElements(ResolveMap(self.track_obj), self.track_obj.elements)
			start_el:AutoConnectTracks()
			end_el:AutoConnectTracks()
			track_obj = start_el.track_obj
		end
		if #track_obj.elements_under_construction == 0 then -- autoconnect could have joined us to a segment under construction
			reselect = reselect or (SelectedObj == element.track_obj)
			table.clear(element.track_obj.repair_cgs)
			Msg("TrackBroken", element.track_obj, false)
		end
	end
	if reselect then
		CreateGameTimeThread(function()
			SelectObj(false)
			SelectObj(element.track_obj)
		end)
	end
	return element
end

function SavegameFixups.RebuildBrokenTracksAndConnect()
	for _, city in ipairs(Cities) do
		local map = ResolveMap(city)
		for _, track in ipairs(city.labels.TrackBase) do
			if #track.elements > 0 then
				track.elements[1]:AutoConnectTracks()
			end
			if #track.elements > 0 then
				track.elements[#track.elements]:AutoConnectTracks()
			end
			track:TryConnectStations()
		end
	end	
end