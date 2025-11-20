local stat_scale = const.Scale.Stat
local IsKindOf = IsKindOf

ColonistStatReasons["full train"] = T(14422, "<red>Had to wait for the next Train <amount></red>")
ColonistStatReasons["travel time"] = T(14423, "<red>Travel time penalty (-1 per hour) <amount></red>")
ColonistStatReasons["seen forest"] = T(14424, "<green>Seen forest from Train <amount></green>")

DefineClass.TransportTicket = {
	__parents = { "PropertyObject" },
	src_station = false,
	dst_station = false,
	destination = false,
	vehicle = false,
	reason = false,
	timestamp = false,
	param = false,
}

function IsUnitInDomeRange(unit, dome, range)
	local map = dome:GetMap()
	if IsValid(unit) and unit:GetMapSlot() ~= map.slot then return end
	local object_hex_grid = map.object_hex_grid
	if GetDomeAtHex(object_hex_grid, WorldToHex(unit)) == dome then
		return true
	end
	range = range or dome:GetOutsideWorkplacesDist()
	return HexAxialDistance(unit, dome) <= range
end

function Colonist:GetStartingPoint()
	local holder_to_check = self.arriving or self.holder
	if not holder_to_check and (not self:IsValidPos() or not self:GetMap():IsPointInBounds(self)) then
		TrainsLogging.error(self, "invalid pos with no holder")
	end
	return IsUnitInDome(self) or self.dome and IsUnitInDomeRange(self, self.dome, self.dome:GetOutsideWorkplacesDist()) and self.dome
			or holder_to_check or self
end

function IsInWalkingDistFixRocket(pos, other)
	--@devs For rockets there seems to be a bug and GetEntrance() position used in IsInWalkingDist is sometimes pointing at some old rocket location
	--ie. send a rocket to Earth and back and land it in a different place... GetEntrance() can return a point on the previous location
	if IsKindOf(pos, "RocketBase") then
		return IsInWalkingDist(pos:GetPos(), other)
	else
		IsInWalkingDist(pos, other)
	end
end

function GetTransportRoute(pos, building, check_can_use, find_nearest, stations_remote, station_to_avoid)
	local colonist = IsKindOf(pos, "Colonist") and pos
	pos = colonist and colonist:GetStartingPoint() or pos
	local best_s, best_rs, dist
	local best_dist = find_nearest and building:GetDist2D(pos)
	local remote_stations = stations_remote or building:GetConnectedStations()
	for _, rs in ipairs(remote_stations) do
		if rs:CanColonistsFromDifferentDomesWorkServiceTrainHere() then
			for _, s in ipairs(rs:GetReachableStations()) do
				--check if the station can be used by the colonist
				if (not (station_to_avoid == s)) and (not check_can_use or s:CanAcceptColonists()) then
					-- check if the link is reachable from the current position
					dist = find_nearest and s:GetDist2D(pos) + rs:GetDist2D(building)
					if IsKindOf(pos, "Building") and s:IsBuildingConnected(pos) or IsUnitInDomeRange(pos, s)
							or find_nearest and (dist < best_dist) and not IsInWalkingDistFixRocket(pos, building) then
						if find_nearest then
							best_dist = dist
							best_s = s
							best_rs = rs
						else
							return s, rs
						end
					end
				end
			end
		end
	end
	return best_s, best_rs
end

function Colonist:SearchFurtherForTransport(command)
	return command ~= "Work"
end

function Colonist:GetTransportRoute(building, command)
	local remote_stations = building:GetConnectedStations()
	local station_to_avoid = self.station_to_avoid
	self.station_to_avoid = false
	--find routes with stations connected to both pos and building
	local station, remote = GetTransportRoute(self, building, true, false, remote_stations, station_to_avoid)
	if command == "Work" then
		self.work_route = station and {self.workplace, station, remote} or false
	end
	if station or not self:SearchFurtherForTransport(command) then
		return station, remote
	end
	TrainsLogging.warn(self, "looking further for station to", command)
	--find routes with stations reachable from pos and connected to building
	station, remote = GetTransportRoute(self, building, true, true, remote_stations, station_to_avoid)
	if station then
		return station, remote
	end
	local new_stations = {}
	building:MapForEach(building, "hex", g_Consts.DefaultOutsideWorkplacesRadius + 50, "Station", function(station, building)
		if not table.find(remote_stations, station) and IsInWalkingDist(building, station) then
			table.insert(new_stations, station)
		end
	end, building)
	if #new_stations > 0 then
		table.sort(new_stations, function(a, b) return building:GetDist2D(a) < building:GetDist2D(b) end)
		--find routes with stations connected to pos and reachable from building
		station, remote = GetTransportRoute(self, building, true, false, new_stations, station_to_avoid)
		if station then
			return station, remote
		end
		--find routes with stations reachable from pos and building
		return GetTransportRoute(self, building, true, true, new_stations, station_to_avoid)
	end
	return false
end

function Colonist:GetTravelDestination()
	return self.transport_ticket and self.transport_ticket.destination and self.transport_ticket.destination:GetDisplayName()
end

function Colonist:SelectTravelDestination()
	return self.transport_ticket and IsValid(self.transport_ticket.destination) and self.transport_ticket.destination:Select()
end

function Colonist:GetTravelSrcStation()
	return self.transport_ticket and self.transport_ticket.src_station and self.transport_ticket.src_station:GetDisplayName()
end

function Colonist:SelectTravelSrcStation()
	return self.transport_ticket and IsValid(self.transport_ticket.src_station) and self.transport_ticket.src_station:Select()
end

function Colonist:GetTravelDstStation()
	return self.transport_ticket and self.transport_ticket.dst_station and self.transport_ticket.dst_station:GetDisplayName()
end

function Colonist:SelectTravelDstStation()
	return self.transport_ticket and IsValid(self.transport_ticket.dst_station) and self.transport_ticket.dst_station:Select()
end

TravelReasons = {
	Idle = T(14425, "Returning home"),
	Work = T(14426, "Going to Work"),
	MigrateByTrain = T(14427, "Relocating")
}

function Colonist:GetTravelReason()
	local ticket = self.transport_ticket
	return ticket and ticket.reason and TravelReasons[ticket.reason] or T(130, "N/A")
end

function Colonist:GetTravelTime()
	if not self.transport_ticket then
		return 0
	end
	return GameTime() - self.transport_ticket.timestamp
end

function Colonist:GetTravelTimeInHours()
	return T{721481299542, "<FormatAsFloat(travel_time, scale, 2)>", travel_time = self:GetTravelTime(), scale = const.HourDuration}
end

function Colonist:Idle_TransportDestination(destination)
	return destination and IsKindOf(destination, "Building") and destination or self.dome
end

function Colonist:Arrive_TransportDestination()
	return self.emigration_dome or self.dome
end

function Colonist:ReturnFromExpedition_TransportDestination(rocket, destination)
	self.arriving = rocket
	return destination
end

function Colonist:Work_TransportDestination()
	return self.workplace
end

function Colonist:UseElevator_TransportDestination(dest)
	return dest
end

function Colonist:MigrateByTrain_TransportDestination(destination)
	return destination
end

function Colonist:HasLocalAccess(destination)
	if ResolveMap(self) ~= ResolveMap(destination) then return end
	local current_dome = IsUnitInDome(self)
	if current_dome == destination then
		return true
	end

	-- NOTE: Community labels can have MicroGHabitat or NaturalistHabitat
	local community = FindNearestObject(self.city.labels.Community or empty_table, self.holder or self)
	if IsKindOf(community, "Dome") and (self.holder and IsBuildingInDomeRange(self.holder, community) or IsUnitInDomeRange(self, community)) then
		if IsBuildingInDomeRange(destination, community) then
			return true
		end
		for d in pairs(community:GetConnectedDomes()) do
			if IsBuildingInDomeRange(destination, d) then
				--passages will take priority
				return true
			end
		end
	end

	local to_check = self.holder or self

	return g_Consts.DefaultOutsideWorkplacesRadius >= HexAxialDistance(to_check, destination)
end

function Colonist:DisembarkOnArrival()
	local rocket = self.arriving
	self:PushDestructor(self.OnArrival)
	local expedition = IsKindOf(rocket, "RocketExpeditionBase")
	if not expedition then
		if HintsEnabled then
			HintTrigger("HintDecorations")
			HintTrigger("HintComfortStatAndServices")
		end
		Msg("ColonistArrived", self)
	end
	self:SetOutside(true)
	local spot = rocket:GetSpotBeginIndex("Colonistout")
	local pos, angle = rocket:GetSpotLoc(spot)
	self:SetPos(pos)
	self:SetAngle(angle)
	self:SetHolder(false)
	self:SetDisembarkAnim(rocket)
	self:PushDestructor(function(self)
		Sleep(self:TimeToAnimEnd())
		self:Detach()
		self:SetPos(pos)
		self:SetState("idle")
		if rocket.disembarking then
			table.remove_value(rocket.disembarking, self)
		end
	end)
	self:PopAndCallDestructor()
	self:PopAndCallDestructor() --OnArrival
	self.transport_ticket.command = "MigrateByTrain"
	CommandObject.SetCommand(self, "GoToStation")
end

function Colonist:StartTransport(command, destination, param, starting_station, end_station)
	self.transport_ticket = TransportTicket:new({
		src_station = starting_station,
		dst_station = end_station,
		reason = self.arriving and "MigrateByTrain" or command,
		destination = destination,
		param = param,
		stage = "Inbound",
		timestamp = GameTime(),
	})
	return CommandObject.SetCommand(self, self.arriving and "DisembarkOnArrival" or "GoToStation")
end

function Colonist:SetCommand(command, dest, param, ...)
	if type(command) ~= "string" then
		if not IsBeingDestructed(self) then
			TrainsLogging.error(self, command, "why this")
		end
		return CommandObject.SetCommand(self, command, dest, param, ...)
	end
	if command == "Idle" then
		dest = "checked"
	end
	if command == "Work" and self.work_route then
		local station = self.work_route[2]
		local remote = self.work_route[3]
		if self.work_route[1] == self.workplace and IsValid(station) and IsValid(remote)
				and station:CanAcceptColonists() and remote:CanColonistsFromDifferentDomesWorkServiceTrainHere() then
			local start = self:GetStartingPoint()
			if start == self and HexAxialDistance(self, station) <= station:GetOutsideWorkplacesDist() or station:IsBuildingConnected(start) then
				return self:StartTransport(command, self.workplace, param, station, remote)
			end
		end
		TrainsLogging.warn(self, "invalid cached route to work")
		self.work_route = false
	end
	if self:HasMember(command .. "_TransportDestination") then
		local destination = self[command .. "_TransportDestination"](self, dest, param)
		if (not destination) or self:HasLocalAccess(destination) then
			return CommandObject.SetCommand(self, command, dest, param, ...)
		end
		if command == "Idle" and destination and self.work_route then
			local station = self.work_route[3]
			local remote = self.work_route[2]
			if IsValid(station) and IsValid(remote)
					and station:CanAcceptColonists() and remote:CanColonistsFromDifferentDomesWorkServiceTrainHere() then
				local start = self:GetStartingPoint()
				if (start == self and HexAxialDistance(self, station) <= station:GetOutsideWorkplacesDist() or station:IsBuildingConnected(start))
						and remote:IsBuildingConnected(destination) then
					return self:StartTransport(command, destination, param, station, remote)
				end
				TrainsLogging.warn(self, "invalid cached route for idle")
			end
		end
		local starting_station, end_station = self:GetTransportRoute(destination, command)
		if starting_station and end_station then
			return self:StartTransport(command, destination, param, starting_station, end_station)
		else
			if command == "Work" then
				if not param then
					TrainsLogging.warn(self, "can't find station to work, fire", self.workplace:GetRenameInitText())
					if self.user_forced_workplace and self.user_forced_workplace[1] == self.workplace then
						self.user_forced_workplace = false
					end
					self:GetFired()
				else
					if self.leave_early_for_work then
						self.leave_early_for_work = self.leave_early_for_work - 1
					end
				end
				return self:SetCommand("Idle")
			end
		end
	end
	return CommandObject.SetCommand(self, command, dest, param, ...)
end

function Colonist:ShouldBoardTrain(source_station, track)
	local route = self.city.train_track_routes[track]
	local dest = self.transport_ticket and self.transport_ticket.dst_station
	if not dest or not route then return end
	if route.loop then return true end
	
	local source_idx = table.find(route, source_station)
	local dest_idx = table.find(route, dest)
	local next_station = GetNextConnectedStation(track:GetDestStation(source_station))
	local next_idx = table.find(route, next_station)
	return (dest_idx - source_idx) * (next_idx - source_idx) > 0
end

function Colonist:GoToStation()
	local starting_station = self.transport_ticket and self.transport_ticket.src_station
	local end_station = self.transport_ticket and self.transport_ticket.dst_station
	local command = self.transport_ticket and self.transport_ticket.reason
	table.insert_unique(starting_station.colonists_inbound, self)
	if starting_station and end_station then
		if starting_station:GetDist2D(self.transport_ticket.destination) <= end_station:GetDist2D(self.transport_ticket.destination) then
			TrainsLogging.error(self, "starting station closer to destination")
		end
		if command == "Work" then
			self.leave_early_for_work = 3
		end
		local move_speed = self.move_speed or self:GetMoveSpeed()
		self:SetMoveSpeed(move_speed * 2)
		self:SetMoveAnim("moveRun")
		if self:EnterBuilding(starting_station) then
			self:SetMoveSpeed(move_speed)
			self:SetMoveAnim("moveWalk")
			table.insert_unique(starting_station.waiting_for_train, self)
			table.remove_entry(starting_station.colonists_inbound, self)
			RebuildInfopanel(starting_station)
			return CommandObject.SetCommand(self, "WaitForTransport")
		end
		self:SetMoveSpeed(move_speed)
		self:SetMoveAnim("moveWalk")
	end
	if starting_station then
		table.remove_entry(starting_station.colonists_inbound, self)
	end
	self.transport_ticket = false
	if command == "Work" then
		self:SetWorkplace(false)
		self:SetCommand("Idle")
	end
end

function Colonist:WaitForTransport()
	local ticket = self.transport_ticket
	if ticket and ticket.stage == "Inbound" then
		local station = ticket.src_station
		station:IncreasePassengersCount()
		ticket.start_wait = GameTime()
		TrainsLogging.info(self, ticket.reason,
				string.format("%.2f", (ticket.start_wait - ticket.timestamp + 0.0) / const.HourDuration), "to station")
		ticket.stage = "Waiting"
	end
	self:PlayState("idle", -1000)
	CommandObject.SetCommand(self, "WaitForTransport")
end

function Colonist:BoardVehicle(vehicle)
	self.holder:AddSpentTime(GameTime() - self.transport_ticket.start_wait)
	self:PushDestructor(function(self)
		self:SetHolder(vehicle)
		vehicle:IncreasePassengersCount()
		vehicle.track:IncreasePassengersCount()
		table.remove_entry(self.transport_ticket.src_station.waiting_for_train, self)
		self.transport_ticket.vehicle = vehicle
		self.transport_ticket.stage = "Traveling"
		RebuildInfopanel(vehicle.track)
	end)
	self:PopAndCallDestructor()
	RebuildInfopanel(self.transport_ticket.src_station)
	self:SetState("idle")
	while self.holder == vehicle do
		self:PlayPrg(PrgAmbientLife.VisitDefault, const.HourDuration, vehicle)
	end
end

function Colonist:ExitVehicle(vehicle)
	if not self.holder or self.holder ~= vehicle or self:GetMap() ~= vehicle:GetMap() then
		--abducted by CargoTransporter?
		TrainsLogging.warn(self, "not in train", self.command)
		table.remove(vehicle.units, self)
		self.transport_ticket = false
		return
	end
	local station = self.transport_ticket.dst_station
	local ticket = self.transport_ticket
	self.transport_ticket = false
	local travel_time = GameTime() - ticket.start_wait
	self:PushDestructor(function(self)
		self:SetHolder(station)
		self:ExitBuilding(station)
		if not UIColony:IsTechResearched("LuxuriousTrains") then
			self:ChangeComfort(0 - MulDivRound(stat_scale, travel_time, const.HourDuration), "travel time")
		end
		if vehicle.track.seen_forest then
			self:ChangeSanity(TechDef.GreenView.param1, "seen forest")
		end
		if IsValid(ticket.destination) then
			return CommandObject.SetCommand(self, ticket.reason, ticket.destination, ticket.param)
		else
			return self:SetCommand("Idle", true)
		end
	end)
	RebuildInfopanel(vehicle.track)
	vehicle:AddSpentTime(travel_time)
	vehicle.track:AddSpentTime(travel_time)
	self:PopAndCallDestructor()
end

function Colonist:EnterBuilding(building, ...)
	local building_map_slot = building:GetMapSlot()
	if self:GetMapSlot() ~= building_map_slot then
		local best_elevator, best_dist
		for _, elevator in ipairs(self.city.labels.Elevator) do
			if elevator.working and elevator.other and elevator.other:GetMapSlot() == building_map_slot then
				local is_walking, dist = IsInWalkingDist(self, elevator)
				if is_walking and dist then
					local is_walking, dist2 = IsInWalkingDist(elevator.other, building)
					if is_walking and dist2 and (not best_dist or best_dist > dist + dist2) then
						best_elevator = elevator
						best_dist = dist + dist2
					end
				end
			end
		end
		if not best_elevator then return false end
		self:UseElevator(best_elevator)
		if self:GetMapSlot() ~= building_map_slot then
			return false
		end
	end
	if self.command == "Abandoned" and IsKindOf(building, "Dome") and not IsInWalkingDist(self, building) then
		if self:GetMapSlot() ~= building:GetMapSlot() then
			TrainsLogging.error(self, "wrong map ", building)
			return Unit.EnterBuilding(self, building, ...)
		end
		TrainsLogging.warn(self, "abandoned far from dome")
		self:SetCommand("Idle", true)
	else
		return Unit.EnterBuilding(self, building, ...)
	end
end

function Colonist:SetHolder(building)
	if building and self.transport_ticket and not IsKindOfClasses(building, "Train", "Station") then
		TrainsLogging.warn(self, "taken somewhere during transportation", self.command)
		self.transport_ticket = false
	end
	return Unit.SetHolder(self, building)
end

function Colonist:TryToEmigrateByTrain(current_dome, dest_dome, dist)
	self:ClearTransportRequest()
	dest_dome:ReserveResidence(self)
	self:SetCommand("MigrateByTrain", dest_dome)
end