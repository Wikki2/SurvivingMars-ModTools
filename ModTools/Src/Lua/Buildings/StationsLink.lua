--intended as an abstraction independent of the building/model itself
DefineClass.StationsLink = {
	__parents = {
		"InitDone",
		"TransportStatistics",
	},
	assigned_vehicles = false,
	max_vehicles = 2,
	transport_mode = "all"
}

function StationsLink:Init()
	self.assigned_vehicles = {}
end

function StationsLink:GameInit()
	self:Notify("TryConnectStations")
end

function StationsLink:GetStartStation()
	return false
end

function StationsLink:GetEndStation()
	return false
end

function StationsLink:GetStations()
	return {GetNextConnectedStation(self:GetStartStation()), GetNextConnectedStation(self:GetEndStation())}
end

function StationsLink:GetMaxVehicles()
	return self.max_vehicles
end

function StationsLink:CanAddVehicle()
	return #self.assigned_vehicles < self:GetMaxVehicles()
end

function StationsLink:AddTransportLink(vehicle)
	if not self:CanAddVehicle() then
		return false
	end
	table.insert_unique(self.assigned_vehicles, vehicle)
	if SelectedObj == self then
		SelectObj(false)
		SelectObj(self)
	end
	Msg("TransportLinkChanged", self, vehicle, "add")
	return true
end

function StationsLink:RemoveTransportLink(vehicle)
	table.remove_entry(self.assigned_vehicles, vehicle)
	local s1 = GetNextConnectedStation(self:GetStartStation())
	if s1 then
		s1:RemoveNoDestPassengers()
	end
	local s2 = GetNextConnectedStation(self:GetEndStation())
	if s2 then
		s2:RemoveNoDestPassengers()
	end
	if SelectedObj == self then
		SelectObj(false)
		SelectObj(self)
	end
	Msg("TransportLinkChanged", self, vehicle, "remove")
	if self.demolishing and #self.assigned_vehicles == 0 then
		self:WakupDemolishThread()
	end
end

function StationsLink:ConnectStations()
	local s1 = self:GetStartStation()
	local s2 = self:GetEndStation()
	if s1 and s2 and (s1 ~= s2) then
		s1.linked_stations[self] = s2
		s2.linked_stations[self] = s1
		Msg("StationsConnected", s1, s2, self)
	end
end

function StationsLink:DisconnectStations()
	local s1 = self:GetStartStation()
	local s2 = self:GetEndStation()
	if s1 and s2 then
		s1.linked_stations[self] = nil
		s2.linked_stations[self] = nil
	end
	Msg("StationsDisconnected", s1, s2, self)
end

function StationsLink:GetSpawnPoint(station)
	return station:GetSpotBeginIndex("Origin")
end

local all_transport_modes = {
	"all",
	"cargo",
	"people"
}

function StationsLink:ToggleTransportMode()
	local i = table.find(all_transport_modes, self.transport_mode)
	i = i % 3 + 1
	self.transport_mode = all_transport_modes[i]
	RebuildInfopanel(self)
end

function StationsLink:ToggleTransportMode_Update(button)
	local img = string.gsub("UI/IconsRemaster/IPButtons/shuttle_transport_%s.tga", "%%s", self.transport_mode)
	if button:GetIcon() ~= img then
		button:SetIcon(img)
	end
end

function StationsLink:GetUITransportModeCurrentStatus()
	return self.transport_mode == "all" and T(11507, "Transport everything")
			or self.transport_mode == "people" and T(11508, "Transport Colonists")
			or T(11509, "Transport resources")
end