-- AutoAttaches class/entity (will be removed for the DLC support) : Ask Sylvain
DefineClass.TrainStationAntennaCCP3 = { 
	__parents = {"BuildingEntityClass"},
	entity = "TrainStationAntennaCCP3",
}

DefineClass.TrainStationDepotCCP3 = {
	__parents = {"BuildingEntityClass"},
	entity = "StorageDepotAIO",
}

DefineClass.TrainStationDoorCCP3 = {
__parents = {"Door"},
entity = "TrainStationDoorCCP3",
}

DefineClass.TrainStationLargeDoor1CCP3 = {
	__parents = {"Door"},
	entity = "TrainStationLargeDoor1CCP3",
}

DefineClass.TrainStationLargeDoor2CCP3 = {
	__parents = {"Door"},
	entity = "TrainStationLargeDoor2CCP3",
}

--Those seems needed in EntityData in order to show auto attaches after the check in RebuildAutoattach was added
--I see dlcs have a file with those so probably ccp3 will have one too upon conversion
EntityData.TrainStationCCP3 = {
	category_Buildings = true,
	entity = {
		class_parent = "BuildingEntityClass",
		fade_category = "Never",
		material_type = "Metal"
	}
}
EntityData.TrainStationLargeCCP3 = {
	category_Buildings = true,
	entity = {
		class_parent = "BuildingEntityClass",
		fade_category = "Never",
		material_type = "Metal"
	}
}

DefineClass.Station = {
	__parents = {
		"ElectricityConsumer",
		"UniversalStorageDepotBase", --"DualDepotSupport",
		--"FluidsTransportationHub",
		"InteractionController",
		"TransportStatistics",
		"LabelContainer",
		"Workforce",
		"TrackConnectedObjBase",
	},
	properties = {
		{
			template = true,
			id = "work_radius",
			name = Untranslated("Work radius"),
			editor = "number",
			default = 10,
			modifiable = true
		},
		{
			template = true,
			id = "max_colonists_to_transport",
			name = Untranslated("Maximum waiting passengers"),
			default = 36,
			editor = "number",
			modifiable = true
		},
		{ id = "min_dist_to_other", name = "Min Distance to another Station", editor = "number", default = 10*const.HexWidth, scale = "m"},
	},
	flags = { cfConstructible = true },
	serviced_labels = {"Dome", "Workplace", "TrainingBuilding"},
	accumulate_dust = true,
	interaction_mode = false,
	accumulate_maintenance_points = true,
	building_update_time = 10000,
	transport_policy = false,
	prio_button = true,
	on_off_button = true,
	charging_stations = false,
	accept_requester_connects = true,
	play_working_anim_on_this_attach = "TrainStationAntennaCCP3",
	max_storage_per_resource = 10000,
	show_depot_details = true,
	user_include_in_lrt = false,
	waiting_for_train = false,
	colonists_inbound = false,
	fx_actor_class = false,
	-- train construction
	building_update_time = 5000,
	construction_queue = false,
	trains_in_construction = 0,
	construct_train_start = false,
	train_construction_request_metal = false,
	train_construction_request_mp = false,
	transport_request_metal = false,
	transport_request_mp = false,
	train_construction_resource_metal = 0,
	train_construction_resource_mp = 0,
	train_construction_progress = 0,
	train_requests = false,
	track_busy = false,
	--resource storage
	switch_fill_order = true,
	max_x = 2, -- per resource
	max_y = 5,
	max_z = 3,
	placing_res_idx = 1,
}

--to overcome wrong condition in Dome:HasFreeWorkplacesAround
Station.allow_work_in_connected = true

function Station:GetDefaultPlacementOffset()
	return point30
end

function Station:GameInit( ... )
	self.fx_actor_class = "TrainStation"
	self.colonists_inbound = self.colonists_inbound or {}
	self.waiting_for_train = self.waiting_for_train or {}
	self.construction_queue = {}
	self.transport_policy = self.transport_policy or {}
	self.track_busy = self.track_busy or {}
	
	self:InitStats()

	self:AddNearbyBuildingsToLabels()

	PlaceUnderconstructionSigns(self)
	self:UpdateWarningSigns()

	g_DomeVersion = g_DomeVersion + 1
end

function Station:Done(done_map)
	if done_map then return end
	PlaceResourceStockpile_Delayed(self:GetPos(), self:GetMap(), self:GetConstructResourceMetal(), self.train_construction_resource_metal, self:GetAngle(), true)
	PlaceResourceStockpile_Delayed(self:GetPos(), self:GetMap(), self:GetConstructResourceMP(), self.train_construction_resource_mp, self:GetAngle(), true)
	self:MapForEach(self, "hex", g_Consts.DefaultOutsideWorkplacesRadius + 50, "Building",  function(building, station)
		local isInRange = IsKindOf(building, "Dome") and IsBuildingInDomeRange(station, building) or IsBuildingInDomeRange(building, station)
		if not building.parent_dome and isInRange then
			building:LinkToStation(station, true)
		end
	end, self)
	for t, s in pairs(self.linked_stations) do
		if s == self then
			s.linked_stations[t] = nil
		end
	end
	
	for _, train in ripairs(self.city.labels.Train) do
		if train.at_station and train.current_station == self then
			train:DestroySilent()
		end
	end
	
	g_DomeVersion = g_DomeVersion + 1
end

function OnMsg.BuildingDemolished(bld)
	if IsKindOf(bld, "Station") then
		for _, train in ripairs(bld.city.labels.Train) do
			if train.current_station == bld then
				DoneObject(train)
			end
		end
	end
end

function Station:ShowDepotDetails()
	return self.show_depot_details
end

function Station:AddNearbyBuildingsToLabels()
	self:MapForEach(self, "hex", g_Consts.DefaultOutsideWorkplacesRadius + 50, "Building",  function(building, station)
		local isInRange = IsKindOf(building, "Dome") and IsBuildingInDomeRange(station, building) or IsBuildingInDomeRange(building, station)
		if not building.parent_dome and isInRange then
			building:LinkToStation(station)
		end
	end, self)
end

function Station:IsBuildingInWorkRange(bld, range)
	return Dome.IsBuildingInWorkRange(self, bld, range)
end

function Station:GetSelectionRadiusScale()
	return self.work_radius
end

function Station:GetOutsideWorkplacesDist()
	return self.work_radius
end

function Station:IsBuildingConnected(building)
	local dome
	if IsKindOf(building, "Dome") then
		dome = building
	elseif IsKindOf(building, "Building") then
		dome = building.parent_dome
	end
	if dome then
		if self:IsInLabel("Dome", dome) then
			return true
		end
		for cd in pairs(dome:GetConnectedDomes()) do
			if self:IsInLabel("Dome", cd) then
				return true
			end
		end
	end
	return self:IsInAnyLabel(self.serviced_labels, building)
end

function Station:GetLinkedTracks()
	return table.filter(self.linked_stations, function(track, station)
		if IsValid(track) and IsValid(station) then
			return true
		else
			return false
		end
	end)
end

function Station:GetReachableStations()
	local stations = {}	
	for track, _ in pairs(self.linked_stations) do
		ForEachStationAlongTrack(self, track, const.trfPassengerTransport, function(station)
			if station:CanColonistsFromDifferentDomesWorkServiceTrainHere() then
				stations[#stations + 1] = station
			end
		end)
	end
	return stations
end

function Station:ForEachReachableStation(flags, callback, ...)
	for track, _ in pairs(self.linked_stations) do
		ForEachStationAlongTrack(self, track, flags, callback, ...)
	end
end

function Station:GetConnectionSpot(track)
	local element = self == track:GetStartStation() and track:GetStartElement() or track:GetEndElement()
	return element and self:GetTrackConnectionSpot(element.q, element.r, "Trackconnector")
end

function Station:CanColonistsFromDifferentDomesWorkServiceTrainHere()
	return self:IsWorkPossible()
end

function Station:CanAcceptColonists()
	return self:IsWorkPossible() and #self.waiting_for_train + #self.colonists_inbound < self.max_colonists_to_transport
end

function Station:GetScoreFor(traits)
	return -5000 --avoid emigration attempt
end

-- train construction
local train_construction_progress_delim = 100000

function Station:CreateResourceRequests()
	UniversalStorageDepotBase.SetStorableResources(self, "force")
	UniversalStorageDepotBase.CreateResourceRequests(self)
	self.train_construction_request_metal = self:AddDemandRequest(self:GetConstructResourceMetal(), 0)
	self.transport_request_metal = self:AddSupplyRequest(self:GetConstructResourceMetal(), 0)
	self.train_construction_request_mp = self:AddDemandRequest(self:GetConstructResourceMP(), 0)
	self.transport_request_mp = self:AddSupplyRequest(self:GetConstructResourceMP(), 0)
end

function Station:BuildingDailyUpdate(day)
	self:DailyStatsReset(day)
	for track, _ in pairs(self:GetLinkedTracks()) do
		track:DailyStatsReset(day)
	end
end

function Station:BuildingUpdate(delta)
	self:UpdateTrainConstruction(delta)
	self:RemoveNoDestPassengers()
	--self:PullFluidsFromGrid()
	self:SelfService()
end

local FindSupplyReq = function(obj, resource)
	for i = 1, #obj.task_requests do
		local req = obj.task_requests[i]
		if req:GetResource() == resource and req:IsAnyFlagSet(const.rfSupply) then
			return req
		end
	end
	return false
end

function Station:SelfService()
	local res_scale = const.ResourceScale
	if self.maintenance_phase == "demand" then
		local maintenanceResource = self.maintenance_resource_request:GetResource()
		if self:GetStoredAmount(maintenanceResource) >= res_scale then
			local req = FindSupplyReq(self, maintenanceResource)
			if not req then
				return
			end
			local sent = false
			for _, commandCenter in pairs(self.command_centers) do
				if sent then
					break
				end
				if commandCenter.working then
					for _, drone in pairs(commandCenter.drones) do
						if drone.command == "EmergencyPower" or drone.command == "Charge" or drone.battery <= g_Consts.DroneEmergencyPower * 2
								or drone.resource == maintenanceResource then
							--don't interrupt
						elseif self.priority == 3 or self.priority == 2 and not drone.resource or drone.command == "Idle" then
							sent = true
							drone:SetCommand("PickUp", req, false, maintenanceResource, res_scale)
							break
						end
					end
				end
			end
		end
	elseif self.trains_in_construction and self.trains_in_construction > 0 then
		local trainBasicResource = self:GetConstructResourceMetal()
		local trainAdvancedResource = self:GetConstructResourceMP()
		local neededBasicResource = self.train_construction_request_metal:GetTargetAmount()
		local neededAdvancedResource = self.train_construction_request_mp:GetTargetAmount()
		if neededBasicResource > 0 and self:GetStoredAmount(trainBasicResource) >= res_scale then
			local req = FindSupplyReq(self, trainBasicResource)
			if req then
				for _, commandCenter in pairs(self.command_centers) do
					if neededBasicResource <= 0 or neededAdvancedResource > neededBasicResource
							or self:GetStoredAmount(trainBasicResource) < res_scale then
						break
					end
					if commandCenter.working then
						for _, drone in pairs(commandCenter.drones) do
							if drone.command == "EmergencyPower" or drone.command == "Charge" or drone.battery <= g_Consts.DroneEmergencyPower * 2
									or drone.resource == trainBasicResource or drone.resource == trainAdvancedResource then
								--don't interrupt
							elseif self.priority == 3 or self.priority == 2 and not drone.resource or drone.command == "Idle" then
								local carry = Min(neededBasicResource, res_scale * g_Consts.DroneResourceCarryAmount)
								neededBasicResource = neededBasicResource - carry
								drone:SetCommand("PickUp", req, false, trainBasicResource, carry)
								if neededBasicResource <= 0 or neededAdvancedResource > neededBasicResource then
									break
								end
							end
						end
					end
				end
			end
		end
		if neededAdvancedResource > 0 and self:GetStoredAmount(trainAdvancedResource) >= res_scale then
			local req = FindSupplyReq(self, trainAdvancedResource)
			if req then
				for _, commandCenter in pairs(self.command_centers) do
					if neededAdvancedResource <= 0 or neededBasicResource > neededAdvancedResource * 3
							or self:GetStoredAmount(trainAdvancedResource) < res_scale then
						break
					end
					if commandCenter.working then
						for _, drone in pairs(commandCenter.drones) do
							if drone.command == "EmergencyPower" or drone.command == "Charge" or drone.battery <= g_Consts.DroneEmergencyPower * 2
									or drone.resource == trainBasicResource or drone.resource == trainAdvancedResource then
								--don't interrupt
							elseif self.priority == 3 or self.priority == 2 and not drone.resource or drone.command == "Idle" then
								local carry = Min(neededAdvancedResource, res_scale * g_Consts.DroneResourceCarryAmount)
								neededAdvancedResource = neededAdvancedResource - carry
								drone:SetCommand("PickUp", req, false, trainAdvancedResource, carry)
								if neededAdvancedResource <= 0 or neededBasicResource > neededAdvancedResource * 3 then
									break
								end
							end
						end
					end
				end
			end
		end
	end
end

function Station:OnSetWorking(working)
	if working then
		self:StartTrainConstruction()
	else
		self:StopTrainConstruction(true)
	end
	Building.OnSetWorking(self, working)
end

function Station:StartTrainConstruction()
	self.construction_queue = self.construction_queue or {}
	if self.working and #self.construction_queue > 0 and not self.construct_train_start
			and self.train_construction_resource_metal >= g_Consts.TrainMetalCost and self.train_construction_resource_mp >= g_Consts.TrainMPCost then
		self.construct_train_start = GameTime()
		PlayFX("ConstructingDrones", "start", self)
	end
end

function Station:StopTrainConstruction(save_progress)
	if self.construct_train_start then
		self.construct_train_start = false
		if not save_progress then
			self.train_construction_progress = 0
		end
		PlayFX("ConstructingDrones", "end", self)
	end
end

function Station:UpdateTrainConstruction(delta)
	if not (self.working and self.construct_train_start) or self.trains_in_construction <= 0 then
		return
	end
	local total_t = g_Consts.TrainConstructionTime
	total_t = Max(total_t, 1)
	local progress_pts = MulDivRound(delta, train_construction_progress_delim, total_t)
	self.train_construction_progress = self.train_construction_progress + progress_pts
	if self.train_construction_progress >= train_construction_progress_delim then
		self:ConstructTrainInternal()
	end
	RebuildInfopanel(self)
end

function Station:GetRequestedTrainsCount(requestor)
	return self.train_requests and self.train_requests[requestor] or 0
end

function Station:DecrementRequestedTrains()
	if self.train_requests then
		local r, c = next(self.train_requests)
		if r then
			c = c - 1
			if c <= 0 then
				c = nil
			end
			self.train_requests[r] = c
			r:OnTrainRemovedFromQueue()
		else
			self.train_requests = false
		end
	end
end

function Station:ConstructTrainInternal(is_cheat)
	table.remove(self.construction_queue, 1)

	if not is_cheat then
		self.trains_in_construction = self.trains_in_construction - 1
		self.train_construction_resource_metal = self.train_construction_resource_metal - g_Consts.TrainMetalCost
		self.train_construction_resource_mp = self.train_construction_resource_mp - g_Consts.TrainMPCost
	end
	self.city:AddPrefabs("Train", 1)
	
	-- if there's one, and only one, route that can take this train, assign it automatically
	local found_track
	local seen = {}
	for track, _ in pairs(self.linked_stations) do
		local route = self.city.train_track_routes[track]
		local trains, cap = GetTrainsOnRoute(track, seen)
		if trains < cap then
			if found_track then
				found_track = false -- we found a second eligible route, we don't know where to assign the train so we don't assign it
				break
			end
			found_track = track
		end
	end
	if found_track then
		found_track:AssignTrain(self)
	end
	
	self:DecrementRequestedTrains()

	self:StopTrainConstruction()
	self:StartTrainConstruction()
end

function Station:DroneUnloadResource(drone, request, resource, amount)
	if self.train_construction_request_metal == request then
		self.train_construction_resource_metal = self.train_construction_resource_metal + amount
		self:StartTrainConstruction()
	elseif self.train_construction_request_mp == request then
		self.train_construction_resource_mp = self.train_construction_resource_mp + amount
		self:StartTrainConstruction()
	elseif IsKindOf(self, "ConstructionSite") then
		Building.DroneUnloadResource(self, drone, request, resource, amount)
	else
		UniversalStorageDepotBase.DroneUnloadResource(self, drone, request, resource, amount)
	end
end

function Station:DroneLoadResource(drone, request, resource, amount, ...)
	if self.transport_request_metal == request then
		self.train_construction_resource_metal = self.train_construction_resource_metal - amount
	elseif self.transport_request_mp == request then
		self.train_construction_resource_mp = self.train_construction_resource_mp - amount
	elseif IsKindOf(self, "ConstructionSite") then
		Building.DroneLoadResource(self, drone, request, resource, amount, ...)
	else
		UniversalStorageDepotBase.DroneLoadResource(self, drone, request, resource, amount, ...)
	end
end

function Station:CanRefab()
	return self:CanDemolish() and Building.CanRefab(self)
end

function OnMsg.ConstructionSitePlaced(site)
	if IsKindOf(site, "TrackConstructionSite") and site.station then
		site:SetVisible(false) --hide graphic glitch
		local station = site.station
		if station.refab_work_request then
			station:ToggleRefab()
		end
		if station.demolishing then
			station:ToggleDemolish()
		end
	end
end

function Station:CheatSpawnTrain()
	self:ConstructTrainInternal("cheat")
end

function Station:ConstructTrain(change, requestor)
	if 0 < change then
		self.trains_in_construction = self.trains_in_construction + change
		while 0 < change do
			self.construction_queue[#self.construction_queue + 1] = "Train"
			if requestor then
				self.train_requests = self.train_requests or {}
				self.train_requests[requestor] = (self.train_requests[requestor] or 0) + 1
			end
			change = change - 1
		end
	else
		while change < 0 do
			if 0 < self.trains_in_construction then
				for i = #self.construction_queue, 1, -1 do
					if self.construction_queue[i] == "Train" then
						table.remove(self.construction_queue, i)
						if i == 1 then
							self:StopTrainConstruction()
						end
						self:DecrementRequestedTrains()
						break
					end
				end
				self.trains_in_construction = self.trains_in_construction - 1
			elseif 0 < self.city:GetPrefabs("Train") then
				self.city:AddPrefabs("Train", -1)
				self.train_construction_resource_metal = self.train_construction_resource_metal + g_Consts.TrainMetalCost / 2
				self.train_construction_resource_mp = self.train_construction_resource_mp + g_Consts.TrainMPCost / 2
			end
			change = change + 1
		end
	end
	self:StartTrainConstruction()
	self.train_construction_request_metal:SetAmount(self:GetConstructResourceTotalMetal() - self.train_construction_resource_metal)
	self.transport_request_metal:SetAmount(Max(0, self.train_construction_resource_metal - self:GetConstructResourceTotalMetal()))
	self.train_construction_request_mp:SetAmount(self:GetConstructResourceTotalMP() - self.train_construction_resource_mp)
	self.transport_request_mp:SetAmount(Max(0, self.train_construction_resource_mp - self:GetConstructResourceTotalMP()))
end

function Station:GetTrainConstructionProgress()
	if not self.ui_working or self.train_construction_progress <= 0 then
		return 0
	end
	return MulDivRound(self.train_construction_progress, 100, train_construction_progress_delim)
end

function Station:GetConstructTrainCostMetal()
	return g_Consts.TrainMetalCost
end

function Station:GetConstructTrainCostMP()
	return g_Consts.TrainMPCost
end

function Station:GetConstructResourceMetal()
	return "Metals"
end

function Station:GetConstructResourceMP()
	--intentional change but didn't rename the function already in lots of places
	return "Electronics"
end

function Station:GetConstructResourceAmountMetal()
	return self.train_construction_resource_metal
end

function Station:GetConstructResourceAmountMP()
	return self.train_construction_resource_mp
end

function Station:GetConstructResourceTotalMetal()
	return self.trains_in_construction * g_Consts.TrainMetalCost
end

function Station:GetConstructResourceTotalMP()
	return self.trains_in_construction * g_Consts.TrainMPCost
end

function Station:ToggleCreateRouteMode_Update(button)
	local to_mode = self.interaction_mode ~= "route"
	button:SetEnabled(self.city:GetPrefabs("Train") > 0)
	button:SetRolloverTitle(T(14381, "Send out Train"))
	button:SetRolloverText(T(14382, "Assign a Train to a connected Track."))
	button:SetRolloverHint(to_mode and T(14383, "<left_click> Select Track") or T(14384, "<left_click> Cancel"))
	button:SetRolloverHintGamepad(to_mode and T(14385, "<ButtonA> Select Track") or T(7512, "<ButtonA> Cancel"))
end

function Station:ToggleCreateRouteMode()
	if self.interaction_mode ~= "assign_train" then
		local dlg = GetInGameInterfaceModeDlg()
		dlg:ActivateUnitControl(self)
		self:SetInteractionState("assign_train")
	else
		self:SetInteractionState(false)
	end
end

function Station:CanInteractWithObject(obj)
	local isOnTrack = obj and IsKindOf(obj, "TrackBase")
	if not isOnTrack then
		return false, T(14544, "<yellow>Select a Track</yellow>")
	elseif not IsValid(obj) or obj:IsDemolishing() then
		return false, T(14545, "<red>Track is invalid or getting destroyed</red>")
	elseif not self.linked_stations[obj] then
		return false, T(14546, "<red>Track not connected to Station</red>")
	elseif obj.repair_cgs and #obj.repair_cgs > 0 then
		return false, T(14547, "<red>Track is broken and needs repairs</red>")
	else
		if not obj:CanAddVehicle() then
			return false, T(14549, "<red>Maximum number of Trains on this route</red>")
		else
			-- check if the spawn point for this track is free
			local platform = self:GetConnectionSpot(obj)
			if self.track_busy[platform] then
				return false, T(377231465737, "<red>Track busy</red>")
			end
			return true, T(14548, "<green>Assign to this Track</green>")
		end
	end
end

function Station:InteractWithObject(obj, mode, point)
	if obj and mode == "assign_train" and IsKindOf(obj, "TrackBase") and not obj:IsDemolishing() then
		obj:AssignTrain(self)
		self:SetInteractionState(false)
		return true
	end
end

function Station:OnInteractionModeChanged(old, new)
	self.interaction_mode = new
end

function Station:CanBeControlled()
	return self.interaction_mode == "assign_train"
end

function Station:RemoveNoDestPassengers()
	local reachable = self:GetReachableStations()
	for _, s in ipairs(reachable) do
		reachable[s] = true
	end
	for i, c in ripairs(self.waiting_for_train) do
		local tt = c.transport_ticket
		if not IsValid(c) then
			table.remove_entry(self.waiting_for_train, c)
		elseif c.holder and not (IsKindOf(c.holder, "Train") or c.holder == self) or self:GetMapSlot() ~= c:GetMapSlot() then
			--abducted by CargoTransporter?
			TrainsLogging.warn(c, "not in station...", c.command)
			table.remove_entry(self.waiting_for_train, c)
			c.transport_ticket = false
		elseif not tt or not self:IsWorkPossible() or c.command ~= "WaitForTransport" and c.command ~= "BoardVehicle" then
			self:RemoveColonist(c)
		else
			if not reachable[tt.dst_station] then -- doesn't have route
				self:RemoveColonist(c)
			end
		end
	end
end

function Station:RemoveColonist(colonist)
	table.remove_entry(self.waiting_for_train, colonist)
	if colonist.transport_ticket and colonist.transport_ticket.reason == "Work" then
		colonist:SetWorkplace(false)
	elseif not colonist.transport_ticket then
		TrainsLogging.warn(colonist, "no ticket in station...", colonist.command, GetStack())
	end
	colonist.transport_ticket = false
	colonist.station_to_avoid = self
	if colonist.command == "WaitForTransport" then
		colonist:SetCommand("Idle", true)
	else
		TrainsLogging.warn(colonist, "not waiting in station...", colonist.command)
	end
end

function Station:GetConnectedObject(track)
	return self.linked_stations[track]
end

function Station:GetConnectedTrack(current_track)
	local idx = table.find(current_track.elements, "station", self)
	if not idx then return end
	
	local q, r = WorldToHex(current_track.elements[idx])
	local map = ResolveMap(self)
	for i = 0, 4 do
		local el, qq, rr = self:GetConnectorElement(i)
		if el and el ~= current_track.elements[idx] then
			-- check directions
			local dir = HexAngleToDirection(el:GetAngle())
			local el2eldir = HexGetDirection(q, r, qq, rr)
			if el2eldir and (el2eldir == dir or abs(el2eldir - dir) == 3) then
				-- todo: check if the track is connected to another station, return it				
				local linked = self.linked_stations[el.track_obj] 
				if IsValid(linked) and linked ~= self then
					return el.track_obj
				end
			end
		end
	end
end

function Station:SetDesiredAmount(amount)
	if amount == self.desired_amount then return end
	
	local max = self:GetMaxStorageForAnyOneResource()	
	amount = Clamp(amount, 0, max)
	self.desired_amount = amount
	
	local req_desire = max - amount
	local supply = self.supply
	for res, req in pairs(self.demand) do
		local policy = self:GetTrainTransportPolicy(res)
		
		if policy == "accept" then
			-- we accept by train, we want to only take the resource away from here by other means, set as if desired is 0
			req:SetDesiredAmount(max)
			if supply[res] then
				supply[res]:SetDesiredAmount(0)
			end
		elseif policy == "send" then
			-- we send by train, we want to only bring the resource here by other means, set as if desired is max
			req:SetDesiredAmount(0)
			if supply[res] then
				supply[res]:SetDesiredAmount(max)
			end
		else
			req:SetDesiredAmount(req_desire)
			if supply[res] then
				supply[res]:SetDesiredAmount(amount)
			end
		end
	end
end

function Station:GetResDesiredAmount(res_id)
	local req = self.supply[res_id]
	assert(req)
	return req:GetDesiredAmount()
end

function Station:GetResAcceptIcon(res_id)
	return "UI/IconsRemaster/Sections/resource_storing.tga"
end

function Station:ResourceRolloverText(res)
	local req = self.demand[res]
	local enabled = req and table.find(self.task_requests, req)
	local accepted = self:GetResDesiredAmount(res) > 0
	
	if not enabled then
		return T(387687118248, "This resource will not be stored or accepted at this station")
	elseif not accepted then
		return T(409086212821, "Drones will attempt to fill the station at least to its desired amount.<newline><newline>Trains will balance the resource between all stations that accept it regardless of the desired amount in the Stations")
	else
		return T(409086212821, "Drones will attempt to fill the station at least to its desired amount.<newline><newline>Trains will balance the resource between all stations that accept it regardless of the desired amount in the Stations")
	end
end

function Station:SetAcceptResourceState(res_id, state, broadcast)
	if broadcast then
		for _, station in ipairs(self.city.labels.Station) do
			station:SetAcceptResourceState(res_id, state)
		end
		return
	end
	local d_req = self.demand[res_id]
	local s_req = self.supply[res_id]
	local max = self:GetMaxStorageForAnyOneResource()
	assert(d_req and s_req)
	local enabled = table.find(self.task_requests, d_req)
	local desired = d_req:GetDesiredAmount()
		
	if state == "store" then
		if not enabled then
			self:SetAcceptResource(res_id, true) -- toggle enabled/disabled
		end
		d_req:SetDesiredAmount(max - self.desired_amount)
		s_req:SetDesiredAmount(self.desired_amount)
	elseif state == "export" then
		if not enabled then
			self:SetAcceptResource(res_id, true) -- toggle enabled/disabled
		end
		d_req:SetDesiredAmount(max)
		s_req:SetDesiredAmount(0)
	else
		if enabled then
			self:SetAcceptResource(res_id, true) -- toggle enabled/disabled
		end
	end
end

function Station:ToggleAcceptResource(res_id, broadcast)
	local req = self.demand[res_id]
	assert(req)
	local enabled = table.find(self.task_requests, req)
	local desired = self:GetResDesiredAmount(res_id)
	
	self:SetAcceptResourceState(res_id, enabled and "disabled" or "store", broadcast)
end

function Station:ToggleTransportResource(res_id, all)
	if not self.transport_policy[res_id] or self.transport_policy[res_id] == "default" then
		self.transport_policy[res_id] = "send"
	elseif self.transport_policy[res_id] == "send" then
		self.transport_policy[res_id] = "accept"
	else
		self.transport_policy[res_id] = "default"
	end
	if all then
		local accept = self.transport_policy[res_id]
		for _,res in pairs(self.storable_resources) do
			self.transport_policy[res] = accept
		end
	end
	ObjModified(self)
end

function Station:GetTrainTransportPolicy(res)
	if not self:IsResourceEnabled(res) then
		return "send"
	end
	return self.transport_policy[res] or "default"
end

function Station:TrainTraverse(train, arrival_track, departure_track)
	local idx = self:GetConnectionSpot(departure_track)
	local departure_el = idx and self:GetConnectorElement(idx)	
	if departure_el then
		local step = (self == departure_track:GetStartStation()) and 1 or -1
		local enter_spot = "Enter" .. ((step == 1) and "1" or "2")
		train:GotoSpot(departure_el, enter_spot)
	end
end

function Station:TrainArrive(train, arrival_track)
	local trackidx = self:GetConnectionSpot(arrival_track)
	if trackidx then
		local speed = pf.GetSpeed(train)
		local arrive_spot = "Ramparrive" .. trackidx
		local stop_spot = "Stop" .. trackidx

		train:GotoSpot(self, arrive_spot, speed / 2, speed, 0, 50)
		train:GotoSpot(self, stop_spot, 0, nil, 0)
		
		train:StopInterpolation()
		train.current_station = self
		train.station_arrival_track = trackidx
		train.at_station = true
	end	
end

function Station:AddOccupyingTrain(train, platform, arrival)
	platform = platform or train.track
	platform = IsValid(platform) and self:GetConnectionSpot(platform) or platform
	if arrival then
		-- when arriving we occupy the Stop spot, not the Spawn one, so we're at the Spawn/departure platform 
		-- of the other track (regardless if it exists or not)
		if platform % 2 == 0 then
			platform = platform - 1
		else
			platform = platform + 1
		end
	end
	
	self.track_busy[platform] = train
end

function Station:RemoveOccupyingTrain(train)
	local busy = {}
	for key, stopped_train in pairs(self.track_busy) do
		if stopped_train ~= train then
			busy[key] = stopped_train
		end
	end
	self.track_busy = busy
	Msg("TrainDepart")
end

function Station:GetOccupyingTrain(track, arrival)
	local platform = IsValid(track) and self:GetConnectionSpot(track) or track
	if arrival then
		-- when arriving we occupy the Stop spot, not the Spawn one, so we're at the Spawn/departure platform 
		-- of the other track (regardless if it exists or not)
		if platform % 2 == 0 then
			platform = platform - 1
		else
			platform = platform + 1
		end
	end
	local train = self.track_busy[platform]
	return IsValid(train) and train or nil
end

function Station:TrainDepart(train, departure_track)
	local idx = self:GetConnectionSpot(departure_track)
	if idx == train.station_arrival_track then
		-- the train is departing via the same track it arrived from, we need to reverse it
		local spot = self:GetSpotBeginIndex("Spawn"..idx)
		if spot >= 0 then
			local pos = self:GetSpotPos(spot)
			local axis, angle = self:GetSpotAxisAngle(spot)
			train:SetPos(pos)
			train:SetAngle(angle)
		end
	end
	
	local departure_el = idx and self:GetConnectorElement(idx)	
	if departure_el then
		local speed = pf.GetSpeed(train)
		local step = (self == departure_track:GetStartStation()) and 1 or -1
		local enter_spot = "Enter" .. ((step == 1) and "1" or "2")
		local depart_spot = "Rampdepart" .. idx
		
		train:GotoSpot(self,         depart_spot, speed/4, 0)
		train:GotoSpot(departure_el, enter_spot,  speed/3, nil, 0)
		
		train.station_arrival_track = nil
		train.at_station = false
		train.at_spawn_track = false
	end
	self:RemoveOccupyingTrain(train)
end

function Station:SetCountInternal(new_count, count, resource, ...)
	self.placing_res_idx = table.find(self.storable_resources, resource) or 1
	return ResourceStockpileBase.SetCountInternal(self, new_count, count, resource, ...)
end

function Station:GetCubePosRelative(idx, placement_offset) --zero based
	local depots = self:GetAttaches("TrainStationDepotCCP3") or empty_table
	local num_depots = Max(1, depots and #depots or 1)
	local stack = idx / 10
	local rem = idx % 10
	local depot_idx = stack % num_depots
	local depot_cube_idx = (stack / num_depots) * 10 + rem

	local rel_pos = ResourceStockpileBase.GetCubePosRelative(self, depot_cube_idx, placement_offset)

	local depot = depots[depot_idx + 1]
	if depot then
		local ridx = self.placing_res_idx
		local spot_pos = depot:GetSpotPos(depot:GetSpotBeginIndex("Box"..ridx))		
		rel_pos = rel_pos + Rotate(spot_pos - self:GetPos(), -self:GetAngle())
	end

	return rel_pos
end

function Station:GetUIEffectsRow()
	return T(14391, "<count(waiting_for_train)>/<colonist(max_colonists_to_transport)>")
		.. Untranslated(" ") .. UniversalStorageDepot.GetUIEffectsRow(self)
end

local seen_table
function Station:GetTrainsOnConnectedTracks()
	local trains_on_tracks = 0
	local max_trains = 0
	local seen = seen_table or {}
	seen_table = seen
	table.clear(seen)
	
	for track, _ in pairs(self.linked_stations) do
		local trains, cap = GetTrainsOnRoute(track, seen)
		trains_on_tracks = trains_on_tracks + trains
		max_trains = max_trains + cap
	end
	return trains_on_tracks, max_trains
end

function Station:GetTrainsSectionRollover()
	local rows = {T(416783686005, "Available Trains can be assigned to connected Tracks.")}
	local trains_on_track, max_trains = self:GetTrainsOnConnectedTracks()
	local available_trains = self.city:GetPrefabs("Train")
	rows[#rows + 1] = T{14480, "On connected Tracks<right><trains>/<max> <icon_Train>", trains = trains_on_track, max = max_trains}
	rows[#rows + 1] = T{14393, "Available Trains<right><available_trains> <icon_Train>", available_trains = available_trains}
	if self.trains_in_construction > 0 then	
		rows[#rows + 1] = T{905073154788, "Under construction<right><trains_in_construction> <icon_Train>", self}
	end
	return table.concat(rows, "<newline><left>")
end

function Station:GetPassengersSectionRollover()
	local rows = {}
	rows[#rows + 1] = T(14395, "<center><em>Passengers</em>")
	rows[#rows + 1] = T(529, "Today<right><colonist(visitors_per_day)>")
	rows[#rows + 1] = T(530, "Lifetime<right><colonist(visitors_lifetime)>")
	rows[#rows + 1] = T(14396, "Waiting time (rolling average)<right><SpentTimeAverageInHours> hours")
	rows[#rows + 1] = T(14397, "Waiting another Train (today/y-day)<right><full_today>/<colonist(full_yesterday)>")
	return table.concat(rows, "<newline><left>")
end

function Station:GetAvailableTrains()
	return self.city:GetPrefabs("Train")
end

function Station:GetUIWarning()
	local warning, reason_id = Building.GetUIWarning(self)
	if warning then
		return warning, reason_id
	end	
	local any_track, any_trains
	for track, _ in pairs(self.linked_stations) do
		any_track = true
		ForEachTrackInRoute(track, function(t)
			any_trains = any_trains or #t.assigned_vehicles > 0
		end)
	end
	if not any_track then
		warning = T(563527717571, "Not connected to other Station")
	elseif not any_trains then 
		warning = T(412333418987, "No trains on connected Tracks")
	end
	return warning
end

function Station:GetTrackIPRollover()
	return T{654633486596, "Available Trains:<right><trains><newline><left>Waiting passengers:<right><passengers><newline><left>Stored resources:<right><resource(resources)>",
		 trains = self.city:GetPrefabs("Train"),
		 passengers = #self.waiting_for_train or 0,
		 resources = self:GetStoredAmount() or empty_table,
	}
end

function Station:UpdateWarningSigns()
	local tracks = self:GetLinkedTracks()
	self:AttachSign((next(tracks) == nil), "SignBrokenChain")
	local has_trains
	for track, _ in pairs(tracks) do
		has_trains = has_trains or (GetTrainsOnRoute(track) > 0)
	end
	self:AttachSign(not has_trains, "SignMissingTrain")	
end

local function disconnect_track_power(station, visited)
	if not station or visited[station] then return end
	visited[station] = true
	
	for track, other in pairs(station.linked_stations) do
		station:DestroyPowerLink(other)
		disconnect_track_power(other, visited)
	end
end

local function rebuild_track_power(stations_visited)
	for station, _ in pairs(stations_visited) do
		station:SupplyGridDisconnectElement(station.electricity, ElectricityGrid)
		station:SupplyGridConnectElement(station.electricity, ElectricityGrid)
	end
	
	for station, _ in pairs(stations_visited) do
		for track, other in pairs(station.linked_stations) do
			local power_link = (station.power_links or empty_table)[other]
			if not power_link then
				station:CreatePowerLink(other, track)
			end
		end
	end
end

function OnMsg.StationsConnected(station1, station2, link)
	station1:UpdateWarningSigns()
	station2:UpdateWarningSigns()
	local visited = {}
	disconnect_track_power(station1, visited)
	disconnect_track_power(station2, visited)
	rebuild_track_power(visited)
end

function OnMsg.StationsDisconnected(station1, station2, link)
	if IsValid(station1) then
		station1:UpdateWarningSigns()
		station1:DestroyPowerLink(station2)
	end
	if IsValid(station2) then
		station2:UpdateWarningSigns()
		station2:DestroyPowerLink(station1)
	end
	local visited = {}
	disconnect_track_power(station1, visited)
	disconnect_track_power(station2, visited)
	rebuild_track_power(visited)
end

function OnMsg.TransportLinkChanged(track)
	local route = track.city.train_track_routes and track.city.train_track_routes[track]
	for _, station in ipairs(route) do
		station:UpdateWarningSigns()
	end
end

DefineClass.TrainsLogging = {
	__parents = { "PropertyObject" },
	level = "error",
	stack = "error",
	info = function(...)
		if (TrainsLogging.level == "info") then TrainsLogging.log("INFO", TrainsLogging.stack == "info", ...) end
	end,
	warn = function(...)
		if (TrainsLogging.level and TrainsLogging.level ~= "error") then TrainsLogging.log("WARN", TrainsLogging.stack ~= "error", ...) end
	end,
	error = function(...)
		if (TrainsLogging.level) then TrainsLogging.log("ERROR", TrainsLogging.stack, ...) end
	end,
	log = function(level, stack, obj, ...)
		print("[" .. level .. "]", (IsKindOf(obj, "Building") or IsKindOf(obj, "Unit")) and obj:GetRenameInitText() or obj, ...)
		if (stack) then print(GetStack()) end
	end,
}

const.TagLookupTable.icon_Train = "<image UI/Icons/res_train.tga 1300>"
const.TagLookupTable.icon_Train_orig = "<image UI/Icons/res_train.tga>"
const.TagLookupTable.icon_Train_small = "<image UI/Icons/res_train.tga 800>"
const.TagLookupTable.icon_Train_large = "<image UI/Icons/res_train.tga 1600>"
const.TagLookupTable.icon_Resources_large = "<image UI/Icons/res_all.tga 1600>"
const.TagLookupTable.icon_Transport_default = "<image UI/Infopanel/transport_default_single.tga 800>"
const.TagLookupTable.icon_Transport_accept = "<image UI/Infopanel/transport_accept_single.tga 800>"
const.TagLookupTable.icon_Transport_send = "<image UI/Infopanel/transport_send_single.tga 800>"
const.TagLookupTable.icon_Drone_red = "<image UI/Icons/res_drone_red.tga 1300>" --already in game files
const.TagLookupTable.icon_Colonist_large = "<image UI/Icons/res_colonist.tga 1600>" --already in game files

function StationCycle(obj)
	local station = obj.holder
	local objs = station and station.waiting_for_train
	local index = type(objs) == "table" and table.find(objs, obj)
	if index then
		return index, objs, T{7679, "<name><right><index> / <max>",
			name = station:GetDisplayName(),
			index = index,
			max = #objs
		}
	end
end

function TrainCycle(obj)
	local train = obj.holder
	local objs = train and train.units
	local index = type(objs) == "table" and table.find(objs, obj)
	if index then
		return index, objs, T{7679, "<name><right><index> / <max>",
			name = train:GetDisplayName(),
			index = index,
			max = #objs
		}
	end
end

function OnMsg.GetAdditionalBuildingLocks(template, locks)
	local environment = CurrentMap.mapdata.Environment
	locks.disabled_on_map_type = not IsBuildingAllowedIn(template.class, {environment})
	local classdef = g_Classes[template.object_class]
	if (IsKindOf(classdef, "Station") or IsKindOf(classdef, "TrackBase"))
			and environment == "Underground" and not IsTechResearched("UndergroundTrains") then
		locks.needs_underground_trains = true
	end
end

function OnMsg.LoadGame(...)
	if IsGameRuleActive("RestrictedFootWalk") then
		const.ColonistMaxDomeWalkDist = 240 * guim
		const.ColonistMinDistToIgnorePassage = 720 * guim
	end
end

function OnMsg.BuildTechRequirements()
	BuildingTechRequirements["StationBig"] = {{ tech = "BigStations", hide = false } }
end

function OnMsg.StationsConnected(s1, s2)
	if s1 then
		s1:OrientConnectorElements()
	end
	if s2 then
		s2:OrientConnectorElements()
	end
end

function SavegameFixups.StationIPDetails()
	for _, city in ipairs(Cities) do
		for _, station in ipairs(city.labels.Station) do
			station.show_depot_details = true
		end
	end
end

function SavegameFixups.StationExportDisable()
	for _, city in ipairs(Cities) do
		for _, station in ipairs(city.labels.Station) do
			for res_id, req in pairs(station.demand) do
				local enabled = table.find(station.task_requests, req)			
				station:SetAcceptResourceState(res_id, enabled and "store" or "disabled")
			end
		end
	end
end

function SavegameFixups.StationConnectorElements()
	for _, city in ipairs(Cities) do
		for _, station in ipairs(city.labels.Station) do
			for i = 0, 4 do
				local el = station:GetConnectorElement(i)
				if IsValid(el) and el.track_obj and #el.track_obj.elements == 1 then
					DoneObject(el)
				end
			end
			station:CreateConnectorElements()
		end
	end
end

function SavegameFixups.StationOccupiedPlatforms()
	for _, city in ipairs(Cities) do
		for _, station in ipairs(city.labels.Station) do
			local busy = station.track_busy
			station.track_busy = {}
			for track, train in pairs(busy) do
				station:AddOccupyingTrain(train, track)
			end
		end
	end
end

function SavegameFixups.StationConnectorOrient()
	for _, city in ipairs(Cities) do
		for _, station in ipairs(city.labels.Station) do
			station:OrientConnectorElements()
		end
	end
end

function SavegameFixups.StationPowerAndRebuildOverlaySupplyGrid()
	for _, city in ipairs(Cities) do
		for _, track in ipairs(city.labels.TrackBase) do
			for _, el in ipairs(track.elements) do
				if el.electricity then
					rawset(el, "city", el.track_obj.city) -- for the purpose of the next call only
					SupplyGridObject.SupplyGridDisconnectElement(el, el.electricity, ElectricityGrid)
					el.electricity:delete()
					el.electricity = nil
				end
			end
		end
		
		local visited = {}
		for _, station in ipairs(city.labels.Station) do
			disconnect_track_power(station, visited)
		end
		rebuild_track_power(visited)
	end

	local supply_connection_grid = CurrentMap.supply_connection_grid
	local supply_overlay_grid = CurrentMap.supply_overlay_grid
	BuildOverlaySupplyGrid(supply_overlay_grid, supply_connection_grid.electricity, supply_connection_grid.water)
end