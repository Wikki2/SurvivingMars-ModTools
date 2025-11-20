DefineClass.TrackTunnelBase = {
	__parents = { "TunnelBase", "TrackConnectedObjBase" },
}

TrackTunnelBase.AddPFTunnel = empty_func -- these do not provide pathfinding connectivity, they only give p2p track connections 
TrackTunnelBase.MergeGrids = TrackConnectedObjBase.MergeGrids

function TrackTunnelBase:GetConnectedTrack(track)
	local el = self.linked_obj and self.linked_obj:GetConnectorElement(0)
	return el and el.track_obj
end

function TrackTunnelBase:GetInnerTrackElement()
	local elements = self:GetAttaches("TrackCCP3")
	for _, element in ipairs(elements) do	
		local spot = element:GetAttachSpot()
		local annotation = self:GetSpotAnnotation(spot)
		if string.find(annotation, "last") then
			return element
		end
	end
end

function TrackTunnelBase:TrainTraverse(train, arrival_track, departure_track)
	if not self.linked_obj then return end
	
	-- move inside the reached tunnel
	local last_el = self:GetInnerTrackElement()
	if not last_el then return end
	
	local step = (train:GetDepartedStation() == arrival_track:GetStartStation()) and 1 or -1
	local enter_spot = "Enter" .. ((step == 1) and "1" or "2")
	local move_speed = train.move_speed

	train:SetState("moveWalk", 0, 0)
	train:SetMoveSpeed(move_speed)

	local spot_pos = last_el:GetSpotPos(last_el:GetSpotBeginIndex(enter_spot))
	local dist = train:GetDist(spot_pos)
	local move_time = pf.GetMoveTime(train, dist)
	train:SetPos(spot_pos, move_time)
	Sleep(move_time)
	if not IsValid(train) then return end
	
	-- teleport to the inside of the linked tunnel & move to its connector element
	last_el = self.linked_obj:GetInnerTrackElement()
	local first_el = self.linked_obj:GetConnectorElement(0)
	if not last_el or not first_el then return end
	
	step = (self.linked_obj == departure_track:GetStartStation()) and 1 or -1
	enter_spot = "Enter" .. ((step == 1) and "1" or "2")
	
	spot_pos = last_el:GetSpotPos(last_el:GetSpotBeginIndex(enter_spot))
	train:SetPos(spot_pos)
	local connector_pos = first_el:GetSpotPos(first_el:GetSpotBeginIndex(enter_spot))
	train:Face(connector_pos)
	dist = train:GetDist(connector_pos)
	move_time = pf.GetMoveTime(train, dist)
	train:SetPos(connector_pos, move_time)
	Sleep(move_time)
end