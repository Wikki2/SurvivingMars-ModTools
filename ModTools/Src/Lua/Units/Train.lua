local stat_scale = const.Scale.Stat
local ResourceScale = const.ResourceScale
local IsValid = IsValid

DefineClass.TrainCargoTankCCP3 = {
	__parents = {"BuildingEntityClass"},
	entity = "TrainCargoTankCCP3",
}

DefineClass.Train = {
	__parents = {
		"Holder",
		"Vehicle",
		"Demolishable",
		"NightLightObject",
		"AutoAttachObject",
		"TransportStatistics",
		"SharedStorageBaseVisualOnly",
	},
	properties = {
		{ template = true, name = T(696, "Max Shared Storage"),  category = "Storage Space", id = "max_shared_storage",  editor = "number", default = 42*const.ResourceScale, scale = const.ResourceScale, modifiable = true },
	},
	
	storable_resources = {
		"Concrete",
		"Metals",
		"PreciousMetals",
		"PreciousMinerals",
		"Food",
		"Seeds",
		"Fuel",
		"Polymers",
		"Electronics",
		"MachineParts",
		"MysteryResource",
		"BlackCube",
		"WasteRock"
	},
	--storable_fluids = {"Water", "Air"},
	--fluids_capacity = 30 * const.ResourceScale,
	--stored_fluids = false,
	--transport_fluids = false,
	--transporting_fluids = false,
	name = false,
	suffocate = false,
	move_speed = 1000,
	cube_placement_angle = 5400,
	switch_fill_order = true,
	max_x = 7,
	max_y = 3,
	max_z = 2,
	on_demolish_resource_refund = false,
	exclude_from_stats = false,
	current_station = false,
	station_arrival_track = false,
	station_arrival_track_needed = false,
	entity = "TrainCCP3",
	display_name = T(14415, "Train"),
	display_name_pl = T(14367, "Trains"),
	display_icon = "UI/IconsRemaster/Buildings/Train.png",

	max_colonists_to_transport = 8,
	description = T(14416, "An automated vehicle that transports resources and Colonists between Stations. Movement speed is reduced over cold terrains."),
	track = false,
	ip_template = "ipTrain",
	is_stopping = false,
	at_station = true,
	force_reverse = false,
	at_spawn_track = false,

	fx_actor_class = false,
	track_anim_moments_thread = false,
	palette = {"train_track_base","none","none","none"},
	encyclopedia_id = "Trains",

	GetModifiedBSphereRadius = UngridedObstacle.GetModifiedBSphereRadius,
}

function OnMsg.NewHour(hour)
	for _, city in ipairs(Cities) do
		for _, train in ipairs(city.labels.Train) do
			if hour == 0 then
				train:DailyStatsReset()
			end
			if not train.command or train.command == "Idle" then
				--just in case
				train:Start()
			end
		end
	end
end

function Train:GameInit( ... )
	self.fx_actor_class = "Train"
	SetPaletteFromClassMember(self)
	self:SetIsNightLightPossible(true)
	self.units = self.units or {}
	self.resource_storage = self.stockpiled_amount
	self.auto_mode_on = false
	self:InitStats()
end

function Train:Done(done_map)
	if done_map then return end
	self:KickUnitsFromHolder()
	self:RemoveFromCityLabels()
	self:AssignToTrack()
	for res, qty in pairs(self.stockpiled_amount) do
		PlaceResourceStockpile_Delayed(self:GetVisualPos(), self:GetMap(), res, qty, self:GetAngle(), true)
		self:SetStoredAmount(res, 0)
	end
	for _, station in ipairs(self.city.labels.Station) do
		station:RemoveOccupyingTrain(self)
	end
end

function Train:OnResourceCubePlaced(cube, resource)
	if resource == "WasteRock" then
		cube:SetScale(140)
		cube:SetAngle(SessionRandom:Random(21600))
	end
	if resource == "MysteryResource" then
		cube:SetScale(90)
	end
	if resource == "BlackCube" then
		cube:SetScale(110)
	end
end

function Train:AddToCityLabels()
	self.city:AddToLabel("Train", self)
end
function Train:RemoveFromCityLabels()
	self.city:RemoveFromLabel("Train", self)
end

function Train:GetDisplayName()
	return self.name ~= "" and self.name or self.display_name
end

function Train:ProcAutomation()
	Halt()
end

function Train:IsAutoModeEnabled()
	return false
end

function Train:Start()
	for _, station in ipairs(self.city.labels.Station) do
		if station ~= self.current_station then
			station:RemoveOccupyingTrain(self)
		end
	end
	self:SetCommand("LoadTrain")
end

function Train:CanBeControlled()
	return false
end

function Train:GetDepartedStation()
	return self.current_station
end

function Train:GetNextStation()
	if self.current_station == self.track:GetStartStation() then
		return self.track:GetEndStation() 
	end
	return self.track:GetStartStation()
end

function Train:DestroySilent()
	if not IsValid(self) or self.destroyed then
		return
	end
	if IsValid(self.track) then
		self.track:RemoveTransportLink(self)
	end
	self.demolishing = true
	self.demolishing_countdown = 0
	self:DoDemolish()
	return true
end

function Train:OnDemolish()
	if self.city then
		self.city:AddPrefabs("Train", 1)
	end
end

function Train:SendToStation()
	self.is_stopping = true
	local lamp = PlaceObjectIn("RotatyThing", self)
	self:Attach(lamp)
	lamp:SetAttachOffset(MulDivRound(axis_z, 10 * guim, 4096))
	ObjModified(self)
end

function Train:CancelRefab()
	self.is_stopping = false
	self:ForEachAttach("RotatyThing", DoneObject)
	ObjModified(self)
end

function Train:GetArrivalTrack(station, force_reverse)
	force_reverse = force_reverse or self.force_reverse
	local departure_track = not force_reverse and self.current_station:GetConnectedTrack(self.track)
	if self.at_spawn_track then
		departure_track = self.track
	end
	local track = departure_track and GetArrivalTrack(self.current_station, departure_track, station)
	if not track then
		departure_track, track = self.track, GetArrivalTrack(self.current_station, self.track, station)
	end
	return track, departure_track
end

function Train:AssignToTrack(track)
	if self.track then
		table.remove_value(self.track.assigned_vehicles, self)
	end
	self.track = track
	if track then
		table.insert_unique(track.assigned_vehicles, self)
	end
end

function Train:LoadTrain()
	if not IsValid(self.track) then		
		return self:DestroySilent()
	end
	local time_stamp = GameTime()
	local source_station = self.current_station
	local next_track 
	if not self.at_spawn_track then
		next_track = source_station:GetConnectedTrack(self.track) -- is our track going further?	
	end

	local has_work, next_stop, boarding_colonists
	if IsValid(source_station) then
		-- any cargo?
		if next_track then
			has_work, next_stop, boarding_colonists = self:TransferCargo(next_track)
		end
		--source_station:LoadResourcesToTransport(self, target_station)
		if not has_work then -- we got nothing, maybe reverse?
			next_track = self.track
			has_work, next_stop, boarding_colonists = self:TransferCargo(next_track)
		end
		assert(not has_work or next_stop)
	end
	if not has_work and not next_stop and self.station_arrival_track_needed then
		-- we have nothing to do, but someone else needs to arrive where we are, find another place to go		
		has_work = true
		local fwd_track = source_station:GetConnectedTrack(self.track)
		local fwd_dest, bck_dest
		local fwd_dist, bck_dist
		if fwd_track then
			ForEachStationAlongTrack(source_station, fwd_track, 0, function(dest)
				local arrival_track = self:GetArrivalTrack(dest)				
				if arrival_track and not dest:GetOccupyingTrain(arrival_track, "arrival") then
					fwd_dest = dest
					fwd_dist = GetRouteDist(fwd_track, source_station, dest)
					return "break"
				end
			end)
		end
		ForEachStationAlongTrack(source_station, self.track, 0, function(dest)
			local arrival_track = self:GetArrivalTrack(dest)
			if arrival_track and not dest:GetOccupyingTrain(arrival_track, "arrival") then
				bck_dest = dest
				bck_dist = GetRouteDist(self.track, source_station, dest)
				return "break"
			end
		end)
		if not fwd_dest and not bck_dest then
			--
		elseif not fwd_dest or (bck_dist < fwd_dist) then
			self:ReserveArrivalTrack(bck_dest)
			next_stop = bck_dest
		else
			self:AssignToTrack(fwd_track)
			self:ReserveArrivalTrack(fwd_dest)
			next_stop = fwd_dest
		end		
	end

	if #boarding_colonists > 0 then
		self:PushDestructor(function(self)
			while #boarding_colonists > 0 do
				Sleep(100)
				for i, colonist in ripairs(boarding_colonists) do
					if not colonist.transport_ticket or colonist.transport_ticket.stage ~= "Boarding" or not colonist:ShouldBoardTrain(source_station, next_track) then
						table.remove(boarding_colonists, i)
					end
				end
			end	
		end)
		self:PopAndCallDestructor()
	end
	if not self.station_arrival_track_needed then
		WaitWakeup(Max(const.HourDuration / 5 - GameTime() + time_stamp, 100))
	end
	PlayFX("Loading","start", self)	
	if not has_work then
		-- OnMsg.NewHour will restart the service on its next tick and re-evaluate if there's any work to be serviced
		self:SetCommand("Idle")
	else
		local arrival_track, departure_track
		if next_stop then
			arrival_track, departure_track = self:GetArrivalTrack(next_stop)
		end
		if not arrival_track then
			if self.station_arrival_track_needed then
				self:DestroySilent()
			else
				self:SetCommand("Idle")
			end
		else	
			local prev_track = self.track
			if departure_track then
				self:AssignToTrack(departure_track)
			end
			self.force_reverse = nil
			next_stop:AddOccupyingTrain(self, arrival_track, "arrival")
			self:SetCommand("MoveOnTrack", self.track, prev_track)
		end
	end
end

TrainCommands = {
	LoadTrain = T(14417, "Loading cargo for <h SelectNextStation InfopanelSelect><em><NextStationName></em></h>"),
	UnloadTrain = T(14418, "Unloading cargo from <h SelectNextStation InfopanelSelect><em><NextStationName></em></h>"),
	MoveOnTrack = T(14419, "Going to <h SelectNextStation InfopanelSelect><em><NextStationName></em></h>"),
	WaitDestArrivalClear = T(755097538393, "Waiting for a free platform at the destination"),
	[false] = T(6722, "Idle"),
}

function Train:UnloadTrain()
	PlayFX("Moving","end", self)
	local time_stamp = GameTime()
	local destination = self.current_station
	self:PushDestructor(function(self)
		local remaining_passengers = #self.units
		for _, colonist in ripairs(self.units) do
			self.entrance_fallback = false
			if not colonist.transport_ticket or colonist.transport_ticket.dst_station == destination or not IsValid(destination) or not IsValid(colonist.transport_ticket.dst_station) then
				colonist:SetCommand("ExitVehicle", self)				
				remaining_passengers = remaining_passengers - 1
			end
		end
		while #self.units > remaining_passengers do
			Sleep(100)
		end
		if remaining_passengers == 0 and self.is_stopping then
			self:DestroySilent()
		else
			self:QueueCommand("LoadTrain")
		end
	end)
	self:PopAndCallDestructor()
	if not self.station_arrival_track_needed then
		WaitWakeup(Max(const.HourDuration / 5 - GameTime() + time_stamp, 100))
	end
end

function Train:IsStoppingOn(station)
	if IsKindOf(station, "TrackTunnelBase") then
		return false
	end
	
	local has_cargo = self.assigned_resources[station]
	local has_any_cargo = next(self.assigned_resources) ~= nil
	local has_passengers
	for _, passenger in ipairs(self.units) do
		local dest = passenger.transport_ticket and passenger.transport_ticket.dst_station
		has_passengers = has_passengers or (dest == station)
	end
	if not has_passengers and not has_any_cargo then return true end
	
	return has_cargo or has_passengers or not station:GetConnectedTrack(self.track)
end

function Train:MoveOnTrack(track, prev_track, teleport_to_next)
	if not IsValid(track) then
		self:DestroySilent()
		return
	end
	self:AssignToTrack(track)
	PlayFX("Moving","start",self)
	local last_departure_time = GameTime()
	self:PushDestructor(function(self)
		local next_station
		self.current_station:TrainDepart(self, track)
		self.station_arrival_track_needed = false
		
		while track do
			if not IsValid(self) then
				return
			end
			track.seen_forest = (#self.units > 0) and GoesThroughForest(track)
			self:Traverse(track, teleport_to_next)
			if not IsValid(self) then return end
			teleport_to_next = false
			self.holder = nil
			next_station = self:GetNextStation()
			
			if not IsValid(next_station) then
				self:DestroySilent()
				break
			elseif self:IsStoppingOn(next_station) then
				assert(IsKindOf(next_station, "Station"))
				next_station:TrainArrive(self, track)
				break
			else
				assert(IsKindOf(next_station, "TrackConnectedObjBase"))
				local next_segment = next_station:GetConnectedTrack(track)
				if not next_segment then
					self:DestroySilent()
					break
				end
				next_station:TrainTraverse(self, track, next_segment)
				if IsKindOf(next_station, "TrackTunnelBase") then
					self.current_station = next_station.linked_obj
				else
					self.current_station = next_station
				end
				table.remove_value(track.assigned_vehicles, self)
				table.insert_unique(next_segment.assigned_vehicles, self)
				track = next_segment
				self:AssignToTrack(track)
				teleport_to_next = true
			end
		end
		self:QueueCommand("UnloadTrain")
	end)
	self:PopAndCallDestructor()
	if not self.exclude_from_stats then
		self.exclude_from_stats = false --exclude stuck on damaged track
		self.trip_time = GameTime() - last_departure_time
		if self.track then
			self.track.trip_time = self.trip_time --for CCC
		end
	end
end

function Train:WaitChangeDir(final_pitch, middle_pitch, final_yaw, move_time, max_time_pct)
	local row0, pitch0, yaw0 = self:GetRollPitchYaw()
	yaw0 = round(yaw0, 3600)
	final_yaw = final_yaw and round(final_yaw, 3600) or yaw0
	middle_pitch = middle_pitch or final_pitch
	local changed_yaw = final_yaw ~= yaw0
	local changed_pitch = pitch0 ~= final_pitch or middle_pitch ~= final_pitch
	if changed_yaw or changed_pitch then
		local dt = 50
		local time = 0
		while time + dt <= move_time do
			time = time + dt
			local pitchi, yawi = pitch0, yaw0
			if changed_yaw then
				yawi = yaw0 + (final_yaw - yaw0) * time / move_time
			end
			if changed_pitch then
				if middle_pitch == final_pitch then
					pitchi = pitch0 + (final_pitch - pitch0) * time / move_time
				elseif time <= move_time / 2 then
					pitchi = pitch0 + (middle_pitch - pitch0) * 2 * time / move_time
				else
					pitchi = middle_pitch + (final_pitch - middle_pitch) * (2 * time - move_time) / move_time
				end
			end
			self:SetRollPitchYaw(0, pitchi, yawi, dt)
			Sleep(dt)
			if not IsValid(self) or max_time_pct and time * 100 >= move_time * max_time_pct then
				return
			end
		end
		move_time = move_time - time
		self:SetRollPitchYaw(0, final_pitch, final_yaw, move_time)
	end
	return Sleep(move_time)
end

function Train:GotoSpot(building, spot, final_speed, start_speed, final_pitch, max_time_pct)
	if not IsValid(self) then return end
	final_speed = final_speed or pf.GetSpeed(self)
	local spot_pos = building:GetSpotPos(building:GetSpotBeginIndex(spot))
	local accel, move_time = self:GetAccelerationAndTime(spot_pos, final_speed, start_speed)
	self:SetPos(spot_pos, move_time) -- use SetPos over sl Goto because the latter would break our traverse pitch
	self:SetAcceleration(accel)
	if not final_pitch or move_time == 0 then
		return Sleep(move_time)
	end
	local pitch = GetPitchYaw(self, spot_pos)
	return self:WaitChangeDir(final_pitch, pitch, nil, move_time, max_time_pct)
end

function Train:WaitTraverseElement(track, elements, element_idx, velocity, step,
											starting_angle, teleport_to_next, enter_spot, exit_spot,
											move_speed, turn_anim_speed, freeze_speed, freeze_turn)
	local el = elements[element_idx]
	element_idx = element_idx + step
	local next_el = elements[element_idx]
	if not IsValid(next_el) then
		self:DestroySilent()
		return
	end
	if not IsValid(self) or HandleTrainOnBrokenTrack(track, next_el, self) then
		return
	end
	local is_freezing = GetHeatAt(next_el) <= 90
	local speed = is_freezing and freeze_speed or move_speed
	local speed_law = ActiveLaws and ActiveLaws.TrainSpeedStandards
	if speed_law then
		speed = MulDivRound(speed, 100 + speed_law:ResolveValue("SpeedIncrease"), 100)
	end
	self:SetMoveSpeed(speed)
	local pitch = next_el.traverse_pitch * -step
	local direction = IsValid(el) and el.direction or 0
	if direction ~= 0 then
		local turn_right = direction * step > 0
		local enter_pos = el:GetSpotPos(el:GetSpotBeginIndex(enter_spot))
		self:SetState(turn_right and "turnRight" or "turnLeft", 0, 0)
		self:SetAnimSpeed(1, is_freezing and freeze_turn or turn_anim_speed)
		local move_time = self:TimeToAnimEnd()
		local next_pos = el:GetSpotPos(el:GetSpotBeginIndex(exit_spot))
		--DbgAddText(direction .. " | " .. step, self) DbgAddVector(self) DbgAddVector(next_pos) DbgAddSegment(self, next_pos, yellow)
		local roll0, pitch0, yaw0 = self:GetRollPitchYaw()
		local yaw = round(yaw0 + (turn_right and 60 or -60) * 60, 3600)
		self:SetPos(next_pos, move_time)
		self:SetAcceleration(0)
		self:WaitChangeDir(pitch, nil, yaw, move_time)
		if not IsValid(self) then return end
		self:SetState("moveWalk", 0, 0)
	else
		local spot_pos = next_el:GetSpotPos(next_el:GetSpotBeginIndex(enter_spot))
		local accel, move_time = 0, 0
		if not teleport_to_next then
			local new_velocity = pf.GetSpeed(self)
			accel, move_time = self:GetAccelerationAndTime(spot_pos, new_velocity, velocity)
			velocity = new_velocity
		else
			-- reorient, this should be a Trackconnector element
			starting_angle = starting_angle or next_el:GetAngle()
			self:SetAngle(starting_angle)
		end
		if IsValid(el) then
			local angle_offset = (step == 1) and 10800 or 0
			local row0, pitch0 = self:GetRollPitchYaw()
			local yaw = el:GetAngle() + angle_offset
			yaw = round(yaw, 3600)
			self:SetRollPitchYaw(0, pitch0, yaw)
		end
		self:SetPos(spot_pos, move_time) -- use SetPos over sl Goto because the latter would break our traverse pitch
		self:SetAcceleration(accel)
		self:WaitChangeDir(pitch, nil, nil, move_time)
		if not IsValid(self) then return end
	end
	return element_idx, velocity
end

function Train:Traverse(track, teleport_to_next)
	local speed_percent = UIColony:IsTechResearched("FasterTrains") and TechDef.FasterTrains.param1 or TechDef.FasterTrains.param2 or 100
	local move_speed = MulDivRound(Train.move_speed, speed_percent, 100)
	local turn_anim_speed = MulDivRound(move_speed, 45, 15) --correction for the animation in the model
	local safe_freeze = UIColony:IsTechResearched("SafeTransport") and 2 or 1
	local freeze_speed = MulDivRound(move_speed, safe_freeze, 3)
	local freeze_turn = MulDivRound(turn_anim_speed, safe_freeze, 3)
	local step = (self:GetDepartedStation() == track:GetStartStation()) and 1 or -1
	local elements = track.elements
	local element_idx = (step == 1) and 1 or #elements
	local starting_angle
	if teleport_to_next then
		local start_element = elements[element_idx]
		local q, r = WorldToHex(start_element)
		local object_hex_grid = ResolveMap(self).object_hex_grid
		local bld, spotidx = IsPointStationTrackConnection(object_hex_grid, q, r)
		if bld then
			local dirpos = bld:GetSpotPos(bld:GetSpotBeginIndex("Trackdirection"..spotidx))
			starting_angle = CalcOrientation(start_element:GetPos(), dirpos)
		end
	end
	local velocity
	local enter_spot = "Enter" .. ((step == 1) and "1" or "2")
	local exit_spot = "Exit" .. ((step == 1) and "1" or "2")
	self:SetState("moveWalk", 0, 0)
	while element_idx and ((step < 0) and (1 < element_idx) or (step > 0) and (element_idx < #elements)) do
		element_idx, velocity = self:WaitTraverseElement(	track, elements, element_idx, velocity, step,
																		starting_angle, teleport_to_next, enter_spot, exit_spot,
																		move_speed, turn_anim_speed, freeze_speed, freeze_turn)
		teleport_to_next = false
	end
end

function Train:GetNextStationName()
	local station = self:GetNextStation()
	return station and station:GetDisplayName() or ""
end

function Train:SelectNextStation()
	return IsValid(self:GetNextStation()) and self:GetNextStation():Select()
end

function Train:Getui_command()
	return TrainCommands[self.command] or RCConstructorBase.Getui_command(self)
end

function Train:TransferResources(storage_depot, interaction_type, resource, amount_to_transfer, allow_set_command)
	if not IsValid(storage_depot) then
		return false
	end
	local rinfo = Resources[resource]
	local uses_storable_tbl = storage_depot:HasMember("storable_resources") and type(storage_depot.storable_resources) == "table"
	if not (not uses_storable_tbl or table.find(storage_depot.storable_resources, resource)) or not uses_storable_tbl and storage_depot.resource ~= resource then
		return false
	end
	local s_req, d_req
	if storage_depot:HasMember("supply") then
		s_req = storage_depot.supply[resource]
		d_req = storage_depot.demand[resource]
	else
		s_req = storage_depot.supply_request
		d_req = storage_depot.demand_request
	end
	local space_available = self:GetEmptyStorage(resource)
	if interaction_type == "load" and space_available <= 0 or interaction_type == "unload" and 0 >= self.resource_storage[resource] then
		Sleep(10)
		return false, "nothing to do"
	end
	local space_left = interaction_type == "load" and s_req:GetActualAmount() or d_req and d_req:GetActualAmount() or storage_depot:GetEmptyStorage(resource)
	local amount = Min(space_left, rinfo and rinfo.unit_amount or ResourceScale, amount_to_transfer)
	local arg_req1 = interaction_type == "load" and s_req or d_req
	local arg_req2 = interaction_type == "load" and d_req or s_req
	if not arg_req1 then
		arg_req1 = arg_req2
		arg_req2 = nil
		amount = amount * -1
	end
	if not arg_req1 then
		return false
	end
	storage_depot:RoverWork(self, arg_req1, resource, amount, arg_req2, interaction_type, amount_to_transfer)
	return true
end

function Train:ReserveArrivalTrack(station)
	local arrival_track, departure_track = self:GetArrivalTrack(station)
	if not arrival_track then
		self:SetCommand("Idle")
	else
		local train = station:GetOccupyingTrain(arrival_track, "arrival") or self
		if train ~= self then
			local at, dt = self:GetArrivalTrack(station, "reverse")
			if at and not station:GetOccupyingTrain(at, "arrival") then
				arrival_track, departure_track = at, dt
				self.force_reverse = true
			end
		end
		
		-- check if we're on the correct platform for this departure track
		local dep_platform = self.current_station:GetConnectionSpot(departure_track)
		local train_at_platform = self.current_station.track_busy[dep_platform]
		if not train_at_platform then
			self:ChangePlatform(dep_platform)
		end
		
		if train ~= self then
			train.station_arrival_track_needed = true
			if train.command then
				Wakeup(train.command_thread)
			else
				train:Start()
			end
			self:SetCommand("WaitDestArrivalClear", station)
		end
	end
	station:AddOccupyingTrain(self, arrival_track, "arrival")
end

local ttPrioBalance = 0
local ttPrioForbidden = 1
local ttPrioShortage = 2

local function add_transport_task(tasks, res, amount, dest, priority)
	local new_task = { priority = priority, res = res, amount = amount, dest = dest }
	for i, task in ipairs(tasks) do
		if task.priority < priority then
			table.insert(tasks, i, new_task)
			return
		end
	end
	tasks[#tasks + 1] = new_task
end

function Train:LoadResourceForStation(res, amount, dest)
	if amount <= 0 then 
		return 
	end
	if not dest.demand[res]:CanAssignUnit(amount) then
		return
	end
	local station = self.current_station
	assert(dest and dest ~= station)
	assert(station.supply[res]:GetTargetAmount() >= amount)
	
	self:LogCargo(res, amount, dest, station.supply[res]:GetTargetAmount())

	local cargo_list = self.assigned_resources[dest] or {}
	self.assigned_resources[dest] = cargo_list
	local current_load = cargo_list[res] or 0
	if current_load > 0 then
		-- because shortages are prioritized, we can have two separate loads for the same destination:
		-- 	one to address the shortage and one to balance the total amounts
		RequestUnassignUnit(dest.demand[res], self, current_load, false)
	end
	cargo_list[res] = current_load + amount

	self:AddResource(amount, res)
	station:AddResource(-amount, res)
	if not RequestAssignUnit(dest.demand[res], self, amount + current_load) then
		assert(false, "AssignUnit failed")
	end	
end

function Train:UnloadAll()
	local station = self.current_station

	-- cancel all our "inbound" assignments, we'll recreate them
	for dest, cargo_list in pairs(self.assigned_resources) do
		for res, amount in pairs(cargo_list) do
			RequestUnassignUnit(dest.demand[res], self, amount, false)
		end
	end
	self.assigned_resources = {}
	
	for _, res in ipairs(station.storable_resources) do
		local carried = self:GetStoredAmount(res)
		local station_cap = station.demand[res]:GetTargetAmount()
		local unload_amnt = Min(carried, station_cap)
		if unload_amnt > 0 then
			station:AddResource(unload_amnt, res)
			self:AddResource(-unload_amnt, res)
		end
	end
end

function Train:LogCargo(res, amount, dest, total_stored)
	if not self.worklog then return end
	table.insert(self.worklog, {
		res = res, 
		amount = amount, 
		dest = dest,
		total_stored = total_stored,
	})
end

function Train:WaitDestArrivalClear(station)
	WaitMsg("TrainDepart", 5000)
	self:Start() -- retry, we might be the one who needs to move after all
end

function Train:ChangePlatform(platform)
	local station = self.current_station
	station:RemoveOccupyingTrain(self)
	station:AddOccupyingTrain(self, platform)
	
	local spot = station:GetSpotBeginIndex("Spawn"..platform)
	local pos, angle = station:GetSpotLoc(spot)
	self:SetPos(pos)
	self:SetAngle(angle)
	
	Msg("TrainDepart")
end

function Train:TransferCargo(next_track)
	local track = next_track or self.track
	local station = self.current_station
	local route = self.city.train_track_routes[track]
	local next_station = track:GetDestStation(station)
	next_station = GetNextConnectedStation(next_station)

	local cur_route_idx = table.find(route, station)
	local next_route_idx = next_station and table.find(route, next_station)
	
	self:UnloadAll()

	if not cur_route_idx or not next_route_idx then return end
	
	local next_stop, boarding_colonists
	
	local has_any_work
	local scale = ResourceScale
	local res_data = {
		total = {},
		desired = {},
		storage = {},
		forbidden = {},
	}
	for _, res in ipairs(station.storable_resources) do
		res_data.total[res] = self:GetStoredAmount(res) / scale
		res_data.desired[res] = 0
		res_data.storage[res] = 0
		res_data.forbidden[res] = 0
		ForEachStationAlongTrack(station, track, const.trfInclusive | const.trfBidirectional, function(st, mode, res_data, res)
			res_data.total[res] = res_data.total[res] + (st.supply[res]:GetTargetAmount() / scale)
			if st:IsResourceEnabled(res) then
				res_data.desired[res] = res_data.desired[res] + st:GetResDesiredAmount(res) / scale
				res_data.storage[res] = res_data.storage[res] + st:GetMaxStorage(res) / scale
			else
				res_data.forbidden[res] = res_data.forbidden[res] + st.supply[res]:GetTargetAmount()
			end
		end, res_data, res)
	end
		
	local waiting_station, free_station
	local tasks = {}
	ForEachStationAlongTrack(station, track, 0, function(dest, transport_mode)
		local arrival_track = self.station_arrival_track_needed and self:GetArrivalTrack(dest)
		if arrival_track and not dest:GetOccupyingTrain(arrival_track, "arrival") then
			next_stop = next_stop or dest -- force a stop here regardless if we have a job to do or not in order to free our platform for whoever needs it
			has_any_work = true
		end

		if transport_mode ~= "people" and not self.is_stopping then -- don't load new cargo if we're headed for refabbing
			for _, res in ipairs(station.storable_resources) do
				-- keep track of the first station we'd need to visit for whatever reason if we don't have anything to do where we currently are
				if not dest:IsResourceEnabled(res) and dest.supply[res]:GetTargetAmount() > 0 then
					waiting_station = waiting_station or dest
				end
				
				local available = 0
				local forbidden_excess = 0 -- unlike 'available' this can be fractional, it's stored in separate value only for clarity
				if res_data.desired[res] > 0 then
					available = Min(station.supply[res]:GetTargetAmount(), station.supply[res]:GetActualAmount()) / scale
				elseif res_data.storage[res] > 0 and res_data.forbidden[res] > 0 then
					-- nobody wants this resource, but we have to move it out of the forbidden stations regardless
					forbidden_excess = station.supply[res]:GetTargetAmount() -- don't scale it down, we're allowed to carry fractional resources in this case
				end
				
				if res_data.desired[res] > 0 then
					-- load amount, etc
					local stored = dest.supply[res]:GetTargetAmount() / scale
					local desired = dest:GetResDesiredAmount(res) / scale
					local storage = dest.demand[res]:GetTargetAmount() / scale
					local target
					target = dest:IsResourceEnabled(res) and MulDivRound(res_data.total[res], storage, res_data.storage[res]) or 0
					target = Min(target, dest:GetMaxStorage(res) / scale)
					local load_amount = Min(target - stored, available)
					load_amount = Min(load_amount, self:GetEmptyStorage(res) / scale)
					load_amount = Min(load_amount, dest.demand[res]:GetTargetAmount() / scale)
					if load_amount > 0 then
						add_transport_task(tasks, res, load_amount * scale, dest, ttPrioBalance)
						available = available - load_amount
					elseif stored > target then
						-- there's an excess elsewhere, we need to move regardless if we load up anything here
						has_any_work = true
						waiting_station = waiting_station or dest
					end	
				elseif forbidden_excess > 0 then -- storage is already checked
					-- load amount, etc
					if dest:IsResourceEnabled(res) then 
						local storage = dest.demand[res]:GetTargetAmount()
						local load_amount = Min(storage, forbidden_excess)
						load_amount = Min(load_amount, self:GetEmptyStorage(res))
						if load_amount > 0 then
							add_transport_task(tasks, res, load_amount, dest, ttPrioForbidden)
							forbidden_excess = forbidden_excess - load_amount
						end
					end
				end
			end
		end

		if transport_mode ~= "cargo" then
			if not next_stop then 
				-- check existing passengers
				for _, colonist in ipairs(self.units) do
					local ticket_dest = colonist.transport_ticket and colonist.transport_ticket.dst_station
					if ticket_dest == dest then
						next_stop = dest -- these are processed in order, the first we mark is the closest
						break
					end
				end
			end
			
			if not self.is_stopping then -- we're headed for refabbing, not taking new passengers
				for _, colonist in ripairs(station.waiting_for_train) do
					local ticket_dest = colonist.transport_ticket and colonist.transport_ticket.dst_station
					if not IsValid(ticket_dest) then
						station:RemoveColonist(colonist)
					elseif ticket_dest == dest and colonist.transport_ticket.stage == "Waiting" then
						next_stop = next_stop or dest -- these are processed in order, the first we mark is the closest
						if #boarding_colonists + #self.units < self.max_colonists_to_transport then
							colonist.transport_ticket.stage = "Boarding"
							self.entrance_fallback = false
							colonist:SetCommand("BoardVehicle", self)
							boarding_colonists = boarding_colonists or {}
							boarding_colonists[#boarding_colonists + 1] = colonist
						else
							colonist:ChangeComfort(-5 * stat_scale, "full train")
							self.full_today = self.full_today + 1
							self.track.full_today = self.track.full_today + 1
							station.full_today = station.full_today + 1
						end
					end
				end
			end
			if #dest.waiting_for_train > 0 then
				has_any_work = true
				waiting_station = waiting_station or dest
			end
		end
	end)
	
	self:PushDestructor(function()
		-- in case reserving the arrival track needs us to wait here
		self:UnloadAll()
	end)
	
	local next_stop_dist = next_stop and GetRouteDist(track, station, next_stop)

	-- process created tasks in order of priority (shortage -> forbidden -> balance)
	if not self.is_stopping then
		for _, task in ipairs(tasks) do
			local dest, res, amount = task.dest, task.res, task.amount
			local desired = station:GetResDesiredAmount(res) / scale
			local stored = station.supply[res]:GetTargetAmount() / scale
			local excess = stored * scale
			local load_amount = Min(excess, amount)
			load_amount = Min(load_amount, self:GetEmptyStorage(res))
			if load_amount > 0 then
				self:LoadResourceForStation(res, load_amount, dest)
				local dist = GetRouteDist(track, station, dest)
				if not next_stop or next_stop_dist > dist then
					next_stop, next_stop_dist = dest, dist
				end
			end		
		end	
	end
	
	-- reserve the first stop
	next_stop = next_stop or waiting_station
	if next_stop then
		self:ReserveArrivalTrack(next_stop)
	end
	
	self:PopDestructor()
	
	return has_any_work or (next(self.assigned_resources) ~= nil) or (#boarding_colonists > 0), next_stop, boarding_colonists
end

function Train:OnContinuousTaskTick(amount, total_amount)
end

function Train:ContinuousTask(request, amount, anim_start, anim_idle, anim_end, fx, fx_work_moment, work_time, add_res, reciprocal_request, total_amount, custom_add_r_functor, force_empty_storage)
	-- remove the animations so loading/unloading happen with no delays
	RCTransport.ContinuousTask(self, request, amount, false, false, false, false, false, 10, add_res, reciprocal_request, total_amount, custom_add_r_functor, force_empty_storage)
end

function Train:Face(something, ...)
	if not IsKindOf(something, "Building") then
		RCTransport.Face(self, something, ...)
	end
	-- do nothing so it won't turn during ContinuousTask
end

function Train:SetState(anim, ...)
	--so it won't log an error in ContinuousTask
	return anim and RCTransport.SetState(self, anim, ...)
end

function Train:PlayState(anim, ...)
	--so it won't log an error in ContinuousTask
	return anim and RCTransport.PlayState(self, anim, ...)
end

function Train:Gossip(...)
	return Unit.Gossip(self, ...)
end

function Train:GossipName(...)
	return Unit.GossipName(self, ...)
end

function UpdateTransportedResourceRow(row, train, resource)
	row:SetText(T{14574, "<left><resource(res)><right><resource(transported,res)>",
				   res = resource, transported = train["GetStored_" .. resource](train)})
end--]]

function SavegameFixups.CleanupDeadTrains()
	for _, city in ipairs(Cities) do
		for _, track in ipairs(city.labels.TrackBase) do
			for idx, train in ripairs(track.assigned_vehicles) do
				if not IsValid(train) then
					table.remove(track.assigned_vehicles, idx)
				end
			end
		end
	end
end