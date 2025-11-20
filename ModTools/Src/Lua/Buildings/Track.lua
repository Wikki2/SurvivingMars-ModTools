function OnMsg.ObjModified(obj)
	if IsKindOf(obj, "TrackBase") and #obj.elements_under_construction > 0 then
		XContextUpdate(obj.elements_under_construction[1], "modified")
	end
end

local CopyCostsFromTemplateToClassDef = function()
	if DataLoaded then
		local t = BuildingTemplates.Track
		if not t then
			return
		end
		for _, resource in ipairs(ConstructionResourceList) do
			local key = "construction_cost_" .. resource
			local a = t[key] or 0
			rawset(TrackGridElement, key, a)
		end
	end
end

OnMsg.DataLoaded = CopyCostsFromTemplateToClassDef
OnMsg.ReloadLua = CopyCostsFromTemplateToClassDef
OnMsg.NewGame = CopyCostsFromTemplateToClassDef
OnMsg.LoadGame = CopyCostsFromTemplateToClassDef

DefineClass.TrackBase = {
	__parents = {
		"Building",
		"StationsLink",
	},
	construction_mode = "track_grid",
	entity = "InvisibleObject",
	display_name = T(14399, "Track"),
	on_off_button = false,
	prio_button = false,
	elements_under_construction = false,
	elements = false,
	repair_cgs = false,
	display_icon = "UI/IconsRemaster/Buildings/Track.tga",
	description = T(14400, "Used by Trains to travel between Stations."),
	is_tall = false,
	use_demolished_state = false,
	rename_allowed = false,
	ip_template = "ipTrack",
	encyclopedia_id = "Track",
	start_el = false,
	end_el = false,
	last_node_idx = 0,
	count_as_building = false,
}

function TrackBase:Init()
	self.elements_under_construction = {}
	self.elements = {}
	self.repair_cgs = {}
end

function TrackBase:GameInit()
	self:InitStats()
	local elements = #self.elements + (#self.repair_cgs > 0 and 0 or #self.elements_under_construction)
	self.max_vehicles = (elements == 0) and 0 or (elements < 30) and 1 or 2 * Max(1, DivRound(elements,50))
	self:UpdateWarningSigns()
end

function TrackBase:Done(done_map)
	if done_map then return end
	for _, train in ripairs(self.assigned_vehicles) do
		train:DestroySilent()
	end
	table.clear(self.assigned_vehicles)
end

function TrackBase:GetStartStation()
	return self.start_el and self.start_el.station
end

function TrackBase:GetEndStation()
	return self.end_el and self.end_el.station
end

function TrackBase:CanTransportColonists()
	return #self.elements_under_construction == 0 and self.transport_mode ~= "cargo"
end

function TrackBase:GetSpawnPoint(station)
	local idx = station:GetConnectionSpot(self)
	return station:GetSpotBeginIndex("Spawn"..idx)
end

function TrackBase:DroneApproach(drone)
	return drone:GotoBuildingsSpot(#self.elements_under_construction > 0 and self.elements_under_construction or self.elements, drone.work_spot_task)
end

function TrackBase:ToggleDemolish()
	if #self.elements_under_construction > 0 then
		local e = self.elements_under_construction[1]
		e:Cancel()
	else
		Building.ToggleDemolish(self)
	end
end

function TrackBase:OnSetDemolishing()
	if self.demolishing then
		local att_rot_thing = function(o)
			local lamp = PlaceObjectIn("RotatyThing", self)
			o:Attach(lamp)
			lamp:SetAttachOffset(MulDivRound(axis_z, 10 * guim, 4096))
		end
		att_rot_thing(self)
		att_rot_thing(self:GetEndElement())
	else
		self:TryConnectStations()
		self:DestroyAttaches("RotatyThing")
		self:GetEndElement():DestroyAttaches("RotatyThing")
	end
end

function TrackBase:WakupDemolishThread()
	Wakeup(self.demolishing_thread)
end

local ret_false = function()
	return false
end

function TrackBase:OnDemolish()
	self.CanDelete = ret_false
	self.demolishing = true
	
	for _, train in ripairs(self.assigned_vehicles) do
		train:DestroySilent()
	end
	table.clear(self.assigned_vehicles)
	self:DisconnectStations()
	self:ReturnResources()
	
	local map = self:GetMap()
	map:SuspendPassEdits("Track:OnDemolish")
	for _, element in ripairs(self.elements) do
		DoneObject(element)
	end
	for _, element in ripairs(self.elements_under_construction) do
		DoneObject(element)
	end
	Msg("TrackDemolished", self)
	map:ResumePassEdits("Track:OnDemolish")
end

function TrackBase:GetRefundResources()
	local refund = {}
	if not self.elements or #self.elements == 0 then
		return refund
	end
	local element = self.elements[#self.elements]
	if element.construction_cost_at_completion then
		for r_n, amount in pairs(element.construction_cost_at_completion) do
			local refund_amount = self:CalcRefundAmount(amount)
			self:AddRefundResource(refund, r_n, refund_amount)
		end
	else
		for _, resource in ipairs(ConstructionResourceList) do
			local amount = UIColony.construction_cost:GetConstructionCost(element, resource)
			if 0 < amount then
				local refund_amount = self:CalcRefundAmount(amount)
				self:AddRefundResource(refund, resource, refund_amount)
			end
		end
	end
	return refund
end

function TrackBase:UpdateWarningSigns()
	local trains = GetTrainsOnRoute(self)
	self:AttachSign(trains == 0, "SignNotWorking") -- todo: replace with a dedicated sign when available	
end

function OnMsg.TransportLinkChanged(track, vehicle)
	track:UpdateWarningSigns()
end

function GetNextConnectedStation(station)
	if not IsValid(station) then return end
	while IsKindOf(station, "TrackTunnelBase") do
		assert(IsValid(station.linked_obj))
		local links = station.linked_obj.linked_stations
		station = false
		for tr, st in pairs(links) do
			station = station or st
		end
	end
	return station
end

function TrackBase:GetDestStation(start_station)
	local track_start = self:GetStartStation()
	if start_station == track_start then
		return self:GetEndStation()
	end
	assert(not track_start or start_station == self:GetEndStation())
	return track_start
end

function TrackBase:IsConnectingStations()
	return GetNextConnectedStation(self:GetStartStation()) and GetNextConnectedStation(self:GetEndStation())
end

function TrackBase:CanTrainsRun()
	return #self.elements_under_construction == 0 and #self.repair_cgs == 0
end

function TrackBase:GetUIWarning()
	if self.demolishing then
		if #self.assigned_vehicles > 0 and self.demolishing_countdown <= 0 then
			return T(14550, "Track being removed. Waiting for Trains to stop at Stations.")
		end
		return Building.GetUIWarning(self)
	end
	local damages = self.repair_cgs and #self.repair_cgs or 0	
	if 0 < damages then
		return T(14551, "This Track is damaged. Trains can't run until repairs are completed")
	else
		if #self.elements_under_construction == 0 then
			if not self:IsConnectingStations() then
				return T(537695769520, "This Track is not connected to at least two stations")
			elseif not (self:GetStartStation().working and self:GetEndStation().working) then
				return T(14552, "The connected Stations are not working. Trains will finish their trips but won't start new ones")
			elseif GetTrainsOnRoute(self) == 0 then
				return T(719650629511, "No Trains on this Track")
			end
		end
	end
	
	return Building.GetUIWarning(self)
end

function TrackBase:GetWorkNotPermittedReason()
end

function TrackBase:BuildingUpdate()
	if #self.elements == 0 and #self.elements_under_construction == 0 then
		DoneObject(self)
	else
		self:UpdateWarningSigns()
	end
end

function GoesThroughForest(track)
	if not UIColony:IsTechResearched("GreenView") then
		return false
	end
	local map = track:GetMap()
	for _, element in ipairs(track.elements) do
		local trees = map:MapGet(element:GetPos(), "hex", 1, "VegetationTree")
		if trees and #trees > 1 then
			return true
		end
	end
	return false
end

function TrackBase:CanAddVehicle()
	local trains, cap = GetTrainsOnRoute(self)
	return trains < cap
end

function TrackBase:AssignTrain(station)
	CreateGameTimeThread(function()
		if not IsValid(self) or station.city:GetPrefabs("Train") <= 0 then
			return
		end
		if not self:CanAddVehicle() or station:GetOccupyingTrain(self) then
			return
		end
		station.city:AddPrefabs("Train", -1)
		local train = PlaceObjectIn("Train", station)
		local cargo_tank = train:GetAttach("TrainCargoTankCCP3")
		if cargo_tank then
			cargo_tank:SetVisible(false)
		end
		local spot = self:GetSpawnPoint(station)
		local pos, angle = station:GetSpotLoc(spot)
		train:SetPos(pos)
		train:SetAngle(angle)
		train.current_station = station
		train.at_spawn_track = true
		if not self:AddTransportLink(train) then
			train:DestroySilent()
			return
		end
		train:AssignToTrack(self)
		station:AddOccupyingTrain(train)
		RebuildInfopanel(self)
		train:Start()
	end)
end

function TrackBase:GetConstructionGroupLeader()
	if self.elements_under_construction and #self.elements_under_construction > 0 then
		return self.elements_under_construction[1].construction_group[1]
	end
	return nil
end

function TrackBase:RebuildIndexes()
	local first
	for i = 1, #self.elements do
		local el = self.elements[i]
		if #el.connections == 1 then
			first = el
			break
		end
	end
	if not first then
		return
	end
	local object_hex_grid = GetObjectHexGrid(self)
	local new_elements = {first}
	local current = first
	local last
	local counter = 1
	first.node_idx = counter
	while true do
		local t = current.connections[1]
		local idx = HexGetTrackGridElement(object_hex_grid, t.q, t.r) == last and 2 or 1
		last = current
		current = current.connections[idx]
		current = HexGetTrackGridElement(object_hex_grid, current.q, current.r)
		table.insert(new_elements, current)
		counter = counter + 1
		current.node_idx = counter
		if 1 >= #current.connections then
			break
		end
	end
	self.elements = new_elements
	return true
end

function TrackBase:TryConnectStations()
	if #self.elements_under_construction > 0 or #self.elements == 0 then --and not already connected?
		return
	end
	if not self.elements[1].node_idx then
		self:RebuildIndexes()
	end
	table.sortby_field(self.elements, "node_idx")
	self:UpdateWorking()
	if IsGameRuleActive("FreeConstruction") then
		local lead_element = self.elements[1]
		lead_element.construction_cost_at_completion = {}
		lead_element.construction_cost_at_completion.Concrete = #self.elements * UIColony.construction_cost:GetConstructionCost(lead_element, "Concrete")
	end
	StationsLink.ConnectStations(self)
end

function TrackBase:CanDelete()
	return #self.elements <= 0 and 0 >= #self.elements_under_construction and not self.demolishing
end

function TrackBase:GetEndElement()
	if self.end_el then
		return self.end_el
	elseif #self.elements_under_construction > 0 then
		return self.elements_under_construction[#self.elements_under_construction]
	else
		return self.elements[#self.elements]
	end
end

function TrackBase:GetStartElement()
	if self.start_el then
		return self.start_el
	elseif #self.elements_under_construction > 0 then
		return self.elements_under_construction[1]
	else
		return self.elements[1]
	end
end

function TrackBase:UpdateEndElements()
	local elements = self.elements
	self.start_el = elements[1]
	self.end_el = elements[#elements]
	if #elements > 1 then
		self.start_el.connections = {{q = elements[2].q, r = elements[2].r}}
		self.end_el.connections = {{q = elements[#elements-1].q, r = elements[#elements-1].r}}
	end
end

function TrackBase:GetDisplayName()
	return T(14399, "Track")
end

function TrackBase:GetIPDescription()
	if self:IsKindOf("Building") and #self.elements_under_construction > 0 then
		return ConstructionSite:GetIPDescription()
	else
		return BuildingTemplates.Track.description
	end
end

function TrackBase:GetOverviewInfo()
	local rows = {self.description}
	rows[#rows + 1] = T(14392, "<center><em>Trains</em>")
	rows[#rows + 1] = T{14573, "Trains on Track<right><trains>/<max> <icon_Train>", trains = #self.assigned_vehicles, max = self:GetMaxVehicles()}
	rows[#rows + 1] = T(14420, "Trip duration: <TripTimeInHours> hours")
	rows[#rows + 1] = T(14395, "<center><em>Passengers</em>")
	rows[#rows + 1] = T(529, "Today<right><colonist(visitors_per_day)>")
	rows[#rows + 1] = T(530, "Lifetime<right><colonist(visitors_lifetime)>")
	rows[#rows + 1] = T(14421, "Travel time (rolling average)<right><SpentTimeAverageInHours> hours")
	rows[#rows + 1] = T(14397, "Waiting another Train (today/y-day)<right><full_today>/<colonist(full_yesterday)>")
	return rows
end

function TrackBase:GetTrainsSectionTitle()
	local trains, cap = GetTrainsOnRoute(self)
	return T{315420565410, "<trains>/<max_trains> <icon_Train_large>", trains = trains, max_trains = cap}
end

function TrackBase:CheatBreakTrack()
	BreakTracks({self.elements[5], self.elements[6], self.elements[7]})
end

function TrackBase:CheatDelete()
	return self:CheatDestroy()
end

function TrackBase:CanGetDamagedBy(object)
	--we handle it by other means
	return not IsKindOf(object, "CaveInRubble")
end

function TrackBase:BreakTrackElement(element, broken_cg)
	if element.broken then
		return
	end

	local map = self.city:GetMap()
	local is_buildable = map.buildable:IsBuildable(element.q, element.r)
	local cg = broken_cg or CreateConstructionGroup("TrackGridElement", point(HexToWorld(element.q, element.r)), map, 3, false)
	local params = {}
	params.construction_group = cg
	cg[#cg + 1] = params
	params.direction = element.direction
	params.q = element.q
	params.r = element.r
	params.station = element.station
	params.pillared = element.pillared
	params.connections = element.connections
	params.track_obj = self
	local cs = PlaceConstructionSite(self.city, "TrackGridElement", element:GetPos(), element:GetAngle(), params, nil, not is_buildable)
	cs.broken = element
	element.broken = cs
	element:SetVisible(false)
	cs:ChangeEntity(element:GetEntity())
	local cgl = cg[1]
	cgl.construction_cost_multiplier = (#cg - 1) * 100
	if UIColony:IsTechResearched("SafeTransport") then
		cgl.construction_cost_multiplier = DivRound(cgl.construction_cost_multiplier, 2)
		local reduced_costs = {}
		if cgl.construction_costs_at_start then
			for res, cost in pairs(cgl.construction_costs_at_start) do
				reduced_costs[res] = DivRound(cost, res)
			end
		end
		cgl.construction_costs_at_start = reduced_costs
	end
	RebuildInfopanel(self)
	if SelectedObj == self then
		SelectObj(false)
		SelectObj(self)
	end
	return cg
end

TrackBase.Getdescription = TrackBase.GetIPDescription

TrackBase.ApplyToGrids = empty_func
TrackBase.RemoveFromGrids = empty_func
TrackBase.ShouldShowNotConnectedToPowerGridSign = ret_false
TrackBase.ShouldShowNotConnectedToLifeSupportGridSign = ret_false

function OnMsg.SelectionAdded(obj)
	if IsKindOf(obj, "TrackBase") then
		local el = obj:GetEndElement()
		AddSelectionParticlesToObj(el)
	end
end

function OnMsg.SelectionRemoved(obj)
	if IsKindOf(obj, "TrackBase") then
		local el = obj:GetEndElement()
		Msg("SelectionRemoved", el)
	end
end