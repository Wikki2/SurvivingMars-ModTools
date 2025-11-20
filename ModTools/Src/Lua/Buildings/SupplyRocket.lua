DefineClass.SupplyRocketBase = {
	__parents = { "RocketBase" },
}

function SupplyRocketBase:PrepareTakeoff()
	for _, colonist in ipairs(self.boarded) do
		Msg("ColonistLeavingMars", colonist, self)
		DoneObject(colonist)
	end
end

function SupplyRocketBase:ReturnLoaded()
	RocketBase.ReturnLoaded(self)
	for _, colonist in ipairs(self.boarded) do
		colonist:SetPos(self)
		colonist:SetCommand("Idle")
	end
end

function SupplyRocketBase:UnloadCargoObjects(cargo, out)
	RocketBase.UnloadCargoObjects(self, cargo, out)
	self.cargo = nil
end

function SupplyRocketBase:CheatGenerateDepartures()
	self:GenerateDepartures(true, true)
end

function LeavingRocketParamFunc(displayed_in_notif)
	return {rollover_title = T(734973374309, "Leaving Rocket "), rocket_name = displayed_in_notif[1] and displayed_in_notif[1].rocket_name or T(1685, "Rocket"),items = displayed_in_notif or empty_table}
end

GameVar("g_LeavingRocketNotif", {})

function SupplyRocketBase:GenerateDepartures(count_emigration, count_tourists)
	if not self.can_fly_colonists then -- for compatibility
		return
	end
	assert(self:IsValidPos())
	
	if not self.departures then self.departures = {} end
	if not self.boarding then self.boarding = {} end
	if not self.boarded then self.boarded = {} end
	
	local earthsick = {}
	local tourists = {}
	local banished = {}
	
	local banish_seniors = ActiveLaws.Policy_Seniors_Banish
	local banish_renegades = ActiveLaws.Policy_Renegades_Banish
	local banish_opponents = ActiveLaws.Policy_PoliticalOpponents_Banish
	local force_to_stay = ActiveLaws.Policy_Earthsick_ForceToStay
	
	local colonists = UIColony.city_labels.labels.Colonist or {}
	for _, colonist in ipairs(colonists) do
		if colonist:GetMap() == self:GetMap() and colonist:CanChangeCommand() then
			local group
			if colonist:IsTouristReadyToGoHome() then
				group = tourists
			elseif colonist.status_effects.StatusEffect_Earthsick and not force_to_stay then
				group = earthsick
			elseif banish_seniors and colonist.traits.Senior then
				group = banished
			elseif banish_renegades and colonist.traits.Renegade then
				group = banished
			elseif banish_opponents and colonist.traits.Banished then
				group = banished
			end
			
			if group and IsInWalkingDist(self, colonist, const.ColonistMaxDepartureRocketDist) then
				group[#group+1] = colonist
				colonist:SetCommand("LeavingMars", self)
			end
		end
	end
	
	local map = self:GetMap()
	if count_emigration and #earthsick > 0 then
		local data = {reason =  T{509799702879, "Earthsick Leaving: <colonists_count>",colonists_count = #earthsick}, rocket_name =  Untranslated(self.name)}
		RequestStaticDataNotif(g_LeavingRocketNotif, "LeavingRocket", "LeavingMars", LeavingRocketParamFunc, data, map, true)
		--AddOnScreenNotification("LeavingMars", false, {colonists_count = #earthsick}, earthsick, self:GetMap())
	end
	if count_tourists and #tourists > 0 then
		local data = {reason =  T{440301290314, "Tourists Leaving: <tourists_count>",tourists_count = #tourists}, rocket_name =  Untranslated(self.name)}
		RequestStaticDataNotif(g_LeavingRocketNotif, "LeavingRocket", "LeavingMarsTourists", LeavingRocketParamFunc, data, map, true)
		--AddOnScreenNotification("LeavingMarsTourists", false, {tourists_count = #tourists}, tourists, self:GetMap())
	end
	if count_emigration and #banished > 0 then
		local data = {reason =  T{125012223886, "Banished Colonists: <banished_count>",banished_count = #banished}, rocket_name =  Untranslated(self.name)}
		RequestStaticDataNotif(g_LeavingRocketNotif, "LeavingRocket", "LeavingMarsBanished", LeavingRocketParamFunc, data, map, true)
		--AddOnScreenNotification("LeavingMarsBanished", false, {banished_count = #banished}, banished, self:GetMap())
	end
end

function SupplyRocketBase:UIOpenTouristOverview()
	local reward_info = self:GetTourismRewardInfo()
	HolidayRating:OpenTouristOverview(reward_info)
end

function SupplyRocketBase:ToggleAutoExport(broadcast)
	local auto_export = not self.auto_export
	
	if broadcast then
		local list = self.city.labels.SupplyRocket or empty_table
		for _, rocket in ipairs(list) do
			if rocket.auto_export ~= auto_export then
				rocket:ToggleAutoExport()
			end
		end
		return
	end
	
	self.auto_export = not self.auto_export
	self:AttachSign(self.auto_export, "SignTradeRocket")
	if not self.auto_export then -- can be disabled at any time
		if self.reserved_site then
			assert(IsValid(self.landing_site))
			DoneObject(self.landing_site)
			self.landing_site = nil
		end
		self.reserved_site = nil
	else -- can only be enabled when rocket is landed and has valid landing site
		assert(IsValid(self.landing_site))
		self.landing_site.disable_selection = false
		if self.waiting_resources then
			Wakeup(self.command_thread)
		end
	end
	if not self.auto_export and IsValid(self.site_particle) and self.status ~= "landing" then
		StopParticles(self.site_particle)
		if SelectedObj == self then
			SelectObj(false)
		end
	end
	ObjModified(self)
end

function SupplyRocketBase:ToggleAllowExport(broadcast)
	if g_LockExport and (g_LockExport[self.class] or g_LockExport["all"]) then
		return
	end	
	local allow = not self.allow_export
	
	if broadcast then
		local list = self.city.labels.SupplyRocket or empty_table
		for _, rocket in ipairs(list) do
			if rocket.allow_export ~= allow then
				rocket:ToggleAllowExport()
			end
		end
		return
	end
	
	self.allow_export = not self.allow_export
	
	if not self.allow_export and self.auto_export then
		self:ToggleAutoExport()
	end
	
	if self.command == "Refuel" or self.command == "WaitLaunchOrder" then
		if self.allow_export then
			-- cancel any remaining supply requests, interrupt drones, carry remaining supply to the new demand request
			self:InterruptDrones(nil, function(drone)
												if (drone.target == self) or 
													(drone.d_request and drone.d_request:GetSource() == self) or
													(drone.s_request and drone.s_request:GetSource() == self) then
													return drone
												end
											end)
			self:DisconnectFromCommandCenters()		
			
			-- create export request, transfer the remaining unload amount, close the unload request
			local stored = self.unload_request and self.unload_request:GetActualAmount() or 0
			
			local unit_count = 1 + (self.max_export_storage / (const.ResourceScale * 10)) --1 per 10
			self.export_requests = { self:AddDemandRequest("PreciousMetals", self.max_export_storage - stored, 0, unit_count) }
			if self.unload_request then
				table.remove_entry(self.task_requests, self.unload_request)
				self.unload_request = nil
			end
			
			self:ConnectToCommandCenters()
		else
			-- cancel demand request, interrupt drones, create supply request for the already stocked amount
			if self.export_requests and #self.export_requests > 0 then
				assert(#self.export_requests == 1)
				self:InterruptDrones(nil, function(drone)
													if (drone.target == self) or 
														(drone.d_request and drone.d_request:GetSource() == self) or
														(drone.s_request and drone.s_request:GetSource() == self) then
														return drone
													end
												end)
				
				self:DisconnectFromCommandCenters()
				-- create unload request, transfer the amount delivered, close the export request
				local amount = self:GetStoredExportResourceAmount()
				local unit_count = 1 + (self.max_export_storage / (const.ResourceScale * 10)) --1 per 10
				self.unload_request = self:AddSupplyRequest("PreciousMetals", amount, const.rfPostInQueue, unit_count)
				table.remove_entry(self.task_requests, self.export_requests[1])
				self.export_requests = nil
							
				self:ConnectToCommandCenters()
			end
		end
	end
	
	ObjModified(self)
end

function SupplyRocketBase:GetStoredExportResourceAmount()
	local amount = 0
	if self.unload_request then
		amount = amount + self.unload_request:GetActualAmount()
	end
	if not self.export_requests then
		return amount
	end
	return amount + self.max_export_storage - self.export_requests[1]:GetActualAmount()
end

function SupplyRocketBase:GetUIExportStatus()
	if self.allow_export then
		return T(286, "Gathering exports<right><preciousmetals(StoredExportResourceAmount, max_export_storage)>")
	elseif self:GetStoredExportResourceAmount() > 0 then
		return T(11470, "Unloading <right><preciousmetals(StoredExportResourceAmount, max_export_storage)>")
	end
end

function SupplyRocketBase:GetNumBoardedTourists()
	return table.icount(self.boarded, function(_, colonist) return colonist.traits.Tourist end)
end

function SupplyRocketBase:GetNumBoardedDeportations()
	return table.icount(self.boarded, function(_, colonist)
		local traits = colonist.traits
		return not traits.Tourist and (traits.Banished or traits.Renegade or traits.Senior)
	end)
end

function SupplyRocketBase:GetNumBoardedEarthsick()
	return table.icount(self.boarded, function(_, colonist) return not colonist.traits.Tourist and colonist.status_effects.StatusEffect_Earthsick end)
end

function SupplyRocketBase:WaitingRefurbish()
	WaitWakeup()
end

function SupplyRocketBase:GetPreciousMetalsAmount()
	local amount = 0
	local req
	if self.allow_export then
		req = self.export_request
	elseif self.unload_request then
		req = self.unload_request
	end
	if req then
		amount = req:GetActualAmount()
	end
	return amount
end					