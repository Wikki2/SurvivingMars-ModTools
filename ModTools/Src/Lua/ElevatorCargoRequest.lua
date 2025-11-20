DefineClass.ElevatorCargoRequest = {
	__parents = { "CargoRequest" },
}

function ElevatorCargoRequest:IsTwoWayRequest()
	return true
end

function ElevatorCargoRequest:HasAutoMode()
	return false
	--return true
end

function ElevatorCargoRequest:IsAutoModeEnabled()
	return self.transporter:IsAutoModeEnabled()
end

function ElevatorCargoRequest:RetrieveRequests(is_automode)
	local transporter = self.transporter
	local origin_object = transporter.other

	if is_automode then
		local destination_requests = transporter.cargo_minimum or empty_table
		for id, amount in pairs(destination_requests) do
			self:SetDestinationRequest(id, amount, true)
		end

		local origin_requests = origin_object.cargo_minimum or empty_table
		for id, amount in pairs(origin_requests) do
			self:SetOriginRequest(id, amount, true)
		end
	else
		local destination_requests = origin_object.cargo or empty_table
		for id, request in pairs(destination_requests) do
			self:SetDestinationRequest(id, Max(0, request.requested - request.amount), true)
		end

		local origin_requests = transporter.cargo or empty_table
		for id, request in pairs(origin_requests) do
			self:SetOriginRequest(id, Max(0, request.requested - request.amount), true)
		end
	end
end

function ElevatorCargoRequest:GetDestinationTransferable(item)
	return self:GetAutoMode() and (item.destination_available - item.destination_requested) or item.destination_available
end

function ElevatorCargoRequest:GetOriginTransferable(item)
	return self:GetAutoMode() and (item.origin_available - item.origin_requested) or item.origin_available
end
