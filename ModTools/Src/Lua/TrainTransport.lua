DefineClass.TrackConnectedObjBase = {
	__parents = { "Object" },
	linked_stations = false,
	power_links = false,
}

function TrackConnectedObjBase:GameInit()
	self.linked_stations = self.linked_stations or {}
	self:CreateConnectorElements()
end

function TrackConnectedObjBase:Done(done_map)
	if done_map then return end
	local map = ResolveMap(self)
	for i = 0, 4 do
		local conspot = self:GetSpotBeginIndex("Trackconnector" .. i)
		if conspot >= 0 then
			local conpos = self:GetSpotPos(conspot)
			local q, r = WorldToHex(conpos)
			local el = HexGetTrackGridElement(map.object_hex_grid, q, r)
			if IsValid(el) then
				local track = el.track_obj
				if #track.elements == 2 and track.elements[1].station and track.elements[2].station then
					-- special case: track-connected object adjacent to another, delete both elements and force the other object to recreate its connector
					local other = (track.elements[1].station ~= self) and track.elements[1].station or track.elements[2].station
					
					CreateGameTimeThread(function()	-- delay the disconnect to make sure rebuilding the power connections code does not try to connect to an object being destroyed (us)
						track:DisconnectStations()
						for _, el in ripairs(track.elements) do
							DoneObject(el)
						end
						other:CreateConnectorElements()
					end)
				else
					track:DisconnectStations()
					DoneObject(el)
					ProcessTrackElements(map, track.elements)
				end
			end
		end
	end
end

function TrackConnectedObjBase:TrainTraverse(train, arrival_track, departure_track)
end

function TrackConnectedObjBase:OrientConnectorElements()
	for i = 0, 4 do
		local el = self:GetConnectorElement(i)
		if el then
			local conspot = self:GetSpotBeginIndex("Trackconnector" .. i)
			local dirspot = self:GetSpotBeginIndex("Trackdirection" .. i)
			local conpos = self:GetSpotLoc(conspot)
			local dirpos = self:GetSpotLoc(dirspot)
			local conq, conr = WorldToHex(conpos)
			local dirq, dirr = WorldToHex(dirpos)
			local dq, dr = dirq - conq, dirr - conr
			
			local found
			local inq, inr = conq - dq, conr - dr
			for _, con in ipairs(el.connections) do
				if con.q == inq and con.r == inr then
					found = true
					break
				end
			end
			if not found then
				table.insert(el.connections, {q = inq, r = inr})
			end
			local track_angle
			if #el.connections > 1 then
				track_angle = GetTrackAngle(el)
			else
				-- when we're not yet connected to a track use the given spots
				-- otherwise we need to use GetTrackAngle for consistency with the rest of the track
				track_angle = CalcOrientation(conpos, dirpos)
			end
			el:SetPos(point(HexToWorld(conq, conr)))
			el:SetAngle(track_angle)
		end
	end
end

function TrackConnectedObjBase:CreateConnectorElements(force)
	-- check track direction spots for track elements and connect them to us
	local map = ResolveMap(self)
	local x, y, z = self:GetPosXYZ()
	for i = 0, 4 do
		local dirspot = self:GetSpotBeginIndex("Trackdirection" .. i)
		local conspot = self:GetSpotBeginIndex("Trackconnector" .. i)
		if conspot >= 0 and dirspot >= 0 then
			local conpos = self:GetSpotPos(conspot)
			local dirpos = self:GetSpotPos(dirspot)
			local q, r = WorldToHex(conpos)
			local el = HexGetTrackGridElement(map.object_hex_grid, q, r)
			if force and IsValid(el) then
				DoneObject(el)
				el = nil
			end
			if not IsValid(el) then
				local el = TrackGridElement:new({
					city = self.city,
					q = q,
					r = r,
					station = self,
					connections = {},
					track_obj = PlaceObjectIn("TrackBase", map),
					node_idx = 1,
				}, map)

				local x, y = HexToWorld(q, r)
				local dirq, dirr = WorldToHex(dirpos)
				local dir = HexGetDirection(q, r, dirq, dirr)
				el:SetPos(x, y, z)
				el:Face(dirpos)
				el:SetGameFlags(const.gofPermanent)			
				el:ClearEnumFlags(const.efVisible)
				el:ApplyToGrids()
				el:AutoConnectTracks("start element")
			end
		end
	end
end

function OnMsg.TrackDemolished(track)
	local map = ResolveMap(track)
	map:MapForEach("map", "TrackConnectedObjBase", function(obj) obj:CreateConnectorElements() end)
end

function TrackConnectedObjBase:GetTrackConnectionSpot(q, r, spotName)
	for i = 0, 4 do
		local spot = self:GetSpotBeginIndex((spotName or "Trackconnector") .. i)
		if spot >= 0 then
			local pos = self:GetSpotPos(spot)
			local qq, rr = WorldToHex(pos)
			if q == qq and r == rr then
				return i
			end
		end
	end
	return false
end

function TrackConnectedObjBase:GetConnectorElement(idx)
	local map = ResolveMap(self)
	local spot = self:GetSpotBeginIndex("Trackconnector" .. idx)
	if spot >= 0 then
		local pos = self:GetSpotPos(spot)
		local qq, rr = WorldToHex(pos)
		return HexGetTrackGridElement(map.object_hex_grid, qq, rr), qq, rr
	end
end

function TrackConnectedObjBase:GetConnectorElementDirection(idx)
	local spot = self:GetSpotBeginIndex("Trackdirection" .. idx)
	if spot >= 0 then
		local pos = self:GetSpotPos(spot)
		return WorldToHex(pos)
	end	
end

function TrackConnectedObjBase:GetConnectedTrack(current_track)
end

function TrackConnectedObjBase:GetConnectedObject(track)
end

function TrackConnectedObjBase:GetConnectionSpot(track)
	return 0
end

function TrackConnectedObjBase:UpdateWarningSigns()
end

function TrackConnectedObjBase:GetTrackIPRollover()
	return ""
end

local TunnelMask = 32768

function TrackConnectedObjBase:CreatePowerLink(other, track)
	self.power_links = self.power_links or {}
	local p1, p2
	if not self.power_links[other] or not other.power_links[self] then
		for _, el in ipairs(track.elements) do
			if el.station == self then
				p1 = point(el.q, el.r)
			elseif el.station == other then
				p2 = point(el.q, el.r)
			end
		end
		self.power_links[other] = p1
		other.power_links = other.power_links or {}
		other.power_links[self] = p2
	end
	p1 = self.power_links[other]
	p2 = other.power_links[self]
	
	local supply_connection_grid = GetSupplyConnectionGrid(self)
	local conn = HexGridGet(supply_connection_grid.electricity, p1)
	HexGridSet(supply_connection_grid.electricity, p1, bor(conn, TunnelMask))	

	supply_connection_grid = GetSupplyConnectionGrid(other)
	conn = HexGridGet(supply_connection_grid.electricity, p2)
	HexGridSet(supply_connection_grid.electricity, p2, bor(conn, TunnelMask))	

	self:MergeGrids(other)
	SetTunnelAdjacency(p1, p2)
	SetTunnelAdjacency(p2, p1)
end

function TrackConnectedObjBase:MergeGrids(other)
	local my_grid = self.electricity and self.electricity.grid
	local his_grid = other.electricity and other.electricity.grid
	if my_grid and his_grid and my_grid ~= his_grid then
		--both objs are connected in diff grids
		
		local smaller_grid = #my_grid.elements < #his_grid.elements and my_grid or his_grid
		local other_grid = smaller_grid == my_grid and his_grid or my_grid
		assert(smaller_grid ~= other_grid) --todo:rem

		local map = self:GetMap()
		local supply_connection_grid = map.supply_connection_grid
		local supply_overlay_grid = map.supply_overlay_grid
		MergeGrids(supply_overlay_grid, supply_connection_grid, other_grid, smaller_grid) --merge smaller into bigger, should be faster
	end
end

function TrackConnectedObjBase:DestroyPowerLink(other)
	local pt = (self.power_links or empty_table)[other or false]
	if pt then
		local supply_connection_grid = GetSupplyConnectionGrid(self)
		local conn = HexGridGet(supply_connection_grid.electricity, pt)
		if band(conn, TunnelMask) ~= 0 then
			HexGridSet(supply_connection_grid.electricity, pt, band(conn, bnot(TunnelMask)))
		end
		self.power_links[other] = nil
		SetTunnelAdjacency(pt, nil)
	end
end

function TraceToStation(station, track)
	while IsKindOf(station, "TrackTunnelBase") do
		assert(IsValid(station.linked_obj))
		track = station:GetConnectedTrack(track)
		station = station.linked_obj.linked_stations[track]
	end
	return station, track
end

function GetArrivalTrack(curr_station, departure_track, dest_station)
	local route = curr_station.city.train_track_routes[departure_track]
	if not route then return end
	
	local curr_idx = table.find(route, curr_station)
	local dest_idx = table.find(route, dest_station)
	if not curr_idx or not dest_idx then return end
	
	--local next_station = GetNextConnectedStation(departure_track:GetDestStation(curr_station))
	while departure_track and curr_station and curr_station ~= dest_station do
		local next_building = departure_track:GetDestStation(curr_station)
		if not next_building then return end
		if IsKindOf(next_building, "TrackTunnel") then
			curr_station = next_building.linked_obj
			departure_track = next_building:GetConnectedTrack(departure_track)
		elseif next_building == dest_station then
			return departure_track
		else
			curr_station = next_building
			departure_track = next_building:GetConnectedTrack(departure_track)
		end	
	end
end

function FindTrackToStation(train, dest_station)
	local route = train.city.train_track_routes[train.track]	
	if not route then return end
	
	local curr_idx = table.find(route, train.current_station)
	local dest_idx = table.find(route, dest_station)
	if not curr_idx or not dest_idx then return end
	
	local next_station
	if curr_idx > dest_idx then
		-- go "backwards"
		next_station = route[curr_idx - 1]
	elseif curr_idx < dest_idx then
		-- go "forwards"
		next_station = route[curr_idx + 1]
	end
	
	for _, edge in ipairs(route.edges) do
		if edge.start == train.current_station and edge.dest == next_station then
			return edge.tracks[1]
		elseif edge.start == next_station and edge.dest == train.current_station then
			return edge.tracks[#edge.tracks]
		end		
	end
end

function EnumRouteTracks(start_station, start_track)
	local station, track = start_station, start_track
	local next_struct = start_track:GetDestStation(start_station)
	local dest = GetNextConnectedStation(next_struct)
	local route = { [1] = start_station, loop = false, edges = {}, }

	local edge = dest and {start = station, dest = dest, total_length = 0, tracks = {}}
	
	-- go forth on the connected track until either it runs out or we end up back in our starting station	
	while dest do
		table.insert(edge.tracks, track)
		edge.total_length = edge.total_length + #track.elements
		table.insert(edge.tracks, track)
		
		if IsKindOf(next_struct, "TrackTunnelBase") then
			-- continue the edge
			track = next_struct:GetConnectedTrack()
			local exit = next_struct.linked_obj
			next_struct = track:GetDestStation(exit)
			dest = GetNextConnectedStation(next_struct)
		else
			-- finish the edge and start new one
			assert(next_struct == dest)
			table.insert(route.edges, edge)
			
			if dest == start_station then
				-- we looped back to the start, mark the route and finish
				route.loop = true
				break
			end
			
			-- add the station to the route array
			route[#route + 1] = dest
			
			station = dest
			track = station:GetConnectedTrack(track)
			next_struct = track and track:GetDestStation(station)
			dest = GetNextConnectedStation(next_struct)
			edge = dest and {start = station, dest = dest, total_length = 0, tracks = {}}
		end
	end
	
	if #route > 1 then
		return route
	end
end

function RebuildTrainRoutes()
	local seen = {}
	for _, city in ipairs(Cities) do
		local map = ResolveMap(city)
		local routes = {}
		city.train_track_routes = routes
		
		for _, station in ipairs(city.labels.Stations) do
			for track, other in pairs(station.linked_stations) do
				local target = GetNextConnectedStation(other)
				if not routes[track] and target and track:CanTrainsRun() then
					local connected_track = station:GetConnectedTrack(track)
					if connected_track and routes[connected_track] then
						-- we're in the middle of a non-looping route, delete the existing segment and do not trace the current one
						-- the whole route will be correctly initialized when it is started from one of its endpoints
						for _, edge in ipairs(routes[connected_track].edges) do
							for _, segment in ipairs(edge.tracks) do
								routes[segment] = nil
							end
						end
					else
						local current_station, current_track, next_station = station, track, other
						local route = EnumRouteTracks(station, track)
						if route then
							for _, edge in ipairs(route.edges) do
								for _, segment in ipairs(edge.tracks) do
									routes[segment] = route
								end
							end
						end
					end
				end
			end
		end
	end
end

OnMsg.StationsConnected = RebuildTrainRoutes
OnMsg.StationsDisconnected = RebuildTrainRoutes
OnMsg.TrackBroken = RebuildTrainRoutes

const.trfInclusive = 1
const.trfPassengerTransport = 2
const.trfBidirectional = 4

local stations_visited = false

function ForEachStationAlongTrack(station, track, flags, callback, ...)
	local route = station.city.train_track_routes[track]	
	local start_idx = table.find(route, station)
	if not start_idx then return end	
	local next_station = GetNextConnectedStation(track:GetDestStation(station))
	local next_idx = table.find(route, next_station)
	if not next_idx then return end
	local traverse_dir = next_idx - start_idx
	flags = flags or 0

	local n = #route
	local inclusive = (flags & const.trfInclusive) ~= 0
	local passenger = (flags & const.trfPassengerTransport) ~= 0
	local prev_idx = start_idx
	local idx = start_idx + (inclusive and 0 or traverse_dir)	
	local count = n - (inclusive and 0 or 1)
	local loop = route.loop or ((flags & const.trfBidirectional) ~= 0)
	local transport_mode = "all"
	
	stations_visited = stations_visited or {}
	table.clear(stations_visited)
	if not inclusive then
		stations_visited[station] = true -- big stations can exist more than once in the same route if the track loops back into them
	end
	
	local total_trains = GetTrainsOnRoute(track)
	if passenger and total_trains <= 0 then
		return
	end
	
	for i = 1, count do
		if idx > n then
			if loop then
				idx = 1
			else
				return
			end
		elseif idx < 1 then
			if loop then
				idx = n
			else
				return
			end
		end
		if prev_idx ~= idx then
			-- update the transport mode with the tracks along the edge
			local source_station = route[prev_idx]
			local dest_station = route[idx]
			local link_edge
			for _, edge in ipairs(route.edges) do
				if (edge.start == source_station and edge.dest == dest_station) or (edge.start == dest_station and edge.dest == source_station) then
					link_edge = edge
					break
				end
			end
			if not link_edge then return end
			
			for _, track in ipairs(link_edge.tracks) do
				if #track.elements_under_construction > 0 then
					return
				end
				if track.transport_mode ~= "all" then
					if transport_mode == "all" then
						transport_mode = track.transport_mode
					else
						-- some tracks restricted us the one way, now we're being restricted the other, we can't transport anything further
						return
					end
				end
			end
			
			if passenger and transport_mode == "cargo" then
				return
			end
		end
		local next_station = route[idx]
		if route[idx].working and not stations_visited[next_station] then
			stations_visited[next_station] = true
			if callback(next_station, transport_mode, ...) == "break" then
				return
			end
		end
		prev_idx = idx
		idx = idx + traverse_dir
	end
end

function ForEachTrackInRoute(track, callback, ...)
	local route = track.city.train_track_routes and track.city.train_track_routes[track]
	if not route then return end
	for _, edge in ipairs(route.edges) do
		for _, segment in ipairs(edge.tracks) do
			callback(segment, ...)
		end
	end
end

local seen_table

function GetTrainsOnRoute(track, seen)
	if not seen then
		seen = seen_table or {}
		seen_table = seen
		table.clear(seen, true)		-- keep reserved memory
	end

	local route = track.city.train_track_routes and track.city.train_track_routes[track]
	if not route or seen[route] then return 0, 0 end
	seen[route] = true
	
	local num_stations = 0
	local num_trains = 0
	local max_trains = 0
	
	for _, station in ipairs(route) do
		if not seen[station] then -- check them because large stations can exist twice in the same route if the tracks loop back into it
			seen[station] = true
			num_stations = num_stations + 1
		end
	end
	if num_stations >= 2 then
		if num_stations == 2 then
			max_trains = 2
		else
			max_trains = num_stations - (route.loop and 0 or 1)
		end
	end
		
	ForEachTrackInRoute(track, function(t, seen)
		if not seen[t] then
			seen[t] = true
			num_trains = num_trains + #t.assigned_vehicles
		end
	end, seen)
	return num_trains, max_trains
end

function GetRouteDist(track, station, dest)
	local route = track.city.train_track_routes[track]
	local i1 = table.find(route, station)
	local i2 = table.find(route, dest)
	return i1 and i2 and abs(i1 - i2)
end

function CheckStationRequestIntegrity()
	AllMapsForEach("map", "Station", function(station)	
		for _, res in ipairs(station.storable_resources) do
			if station.demand[res] then
				assert(station.demand[res]:GetActualAmount() == station.demand[res]:GetTargetAmount())
			end
			if station.supply[res] then
				assert(station.supply[res]:GetActualAmount() == station.supply[res]:GetTargetAmount())
			end
		end
	end)
end