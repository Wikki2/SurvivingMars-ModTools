DefineClass.ForeignTradeRocketBase = {
	__parents = { "SupplyRocketBase" },
	
	properties = {
		-- disabled props from base rocket
		{ no_edit = true, template = true, category = "Rocket", name = T(758, "Max Export Storage"), id = "max_export_storage", editor = "number", scale = const.ResourceScale, default = 100*const.ResourceScale, min = 0, modifiable = true },
		{ no_edit = true, template = true, category = "Rocket", name = T(8457, "Passenger Orbit Lifetime"), id = "passenger_orbit_life",      	editor = "number", default = 120*const.HourDuration, min = 1*const.HourDuration, scale = const.HourDuration, modifiable = true, help = "Passengers on board will die if the rocket doesn't land this many hours after arriving in orbit.",},
		{ no_edit = true, template = true, category = "Rocket", name = T(9830, "Sponsor Selectable"), id = "sponsor_selectable", editor = "bool", default = true },
		{ no_edit = true, template = true, category = "Rocket", name = T(9831, "Travel Time (to Mars)"), id = "custom_travel_time_mars", editor = "number", default = 0, scale = const.HourDuration },
		{ no_edit = true, template = true, category = "Rocket", name = T(9832, "Travel Time (to Earth)"), id = "custom_travel_time_earth", editor = "number", default = 0, scale = const.HourDuration },
		
		{ template = true, category = "Rocket", id = "FlightTime", name = T(11480, "Flight Time (hrs)"), editor = "number", default = 6 * const.HourDuration, min = 0, scale = const.HourDuration },
	},

	pin_rollover = T(10, "<Description>"),
	pin_rollover_arriving = T(11481, "<RocketType><newline>Travelling to our Colony.<newline>Flight progress: <em><ArrivalTimePercent></em>%.<newline>Trading <resource(import_amount, import_res)> for <resource(export_amount, export_res)>"),

	fx_actor_base_class = "FXRocket",
	fx_actor_class = "SupplyRocket",
	show_service_area = false,
	rocket_palette = { "rocket_base", "rocket_accent", "rocket_accent", "outside_dark" },
	
	rename_allowed = false,
	can_fly_colonists = false,
	
	import_res = false, 
	import_amount = false, 
	export_res = false, 
	export_amount = false,	
	ai_player = false,
	trade_pad = false,
	owned = false,
}

function ForeignTradeRocketBase:Init()
	self.ui_status_func = table.copy(self.ui_status_func)
	self.ui_status_func["fly to colony"] = "UIStatusFlyToColony"
	self.ui_status_func["suspended in orbit"] = "UIStatusWaitInOrbit"
end

function ForeignTradeRocketBase:GameInit()
	self.fx_actor_class = "SupplyRocket"
end

function ForeignTradeRocketBase:GetDisplayName()
	return T{11522, "Rocket of <rival>", rival = self.ai_player.display_name}
end

function ForeignTradeRocketBase:BeginTrade()
	local sponsordef = GetMissionSponsor(self.ai_player.sponsor)
	local rocket_class = sponsordef.rocket_class or "SupplyRocket"
	local rocket_color_scheme = ColonyColorSchemes[sponsordef.colony_color_scheme or "default"]
	local template = BuildingTemplates[rocket_class]
	self:ChangeEntity(template.entity)
	self:DestroyAttaches()
	AutoAttachObjects(self)
	self:SetPalette(DecodePalette(self:GetRocketPalette(rocket_color_scheme), rocket_color_scheme))
	self.display_icon = template.display_icon
	self:SetLogo(MarsScreenLandingSpots[self.ai_player.sponsor].logo_id)
	
	self:SetCommand("FlyToColony")
end

function ForeignTradeRocketBase:FlyToColony()
	-- for UI purposes:
	self.launch_time = GameTime()
	self.flight_time = self.FlightTime
	self:UpdateStatus("fly to colony")
	
	Sleep(self.FlightTime)
	
	self.landing_site = PlaceBuildingIn("RocketLandingSite", self.trade_pad)
	self.landing_site:SetAngle(self.trade_pad:GetAngle())
	self.landing_site:SetPos(self.trade_pad:GetPos())
	if self:IsFlightPermitted() then
		self:SetCommand("LandOnMars", self.landing_site)
	else
		self:SetCommand("WaitInOrbit")
	end
end

function ForeignTradeRocketBase:Unload()
	self:OpenDoor()
	
	assert(not table.find(g_LandedRocketsInNeedOfFuel, self))
	table.insert(g_LandedRocketsInNeedOfFuel, self)
	self:StartDroneControl()
	
	self:SetCommand("ExchangeResources")
end

function ForeignTradeRocketBase:PlaceEngineDecal() -- trade rockets always land/launch on trade pads
end

function ForeignTradeRocketBase:ExchangeResources()
	-- status update
	while self:HasCargoSpaceLeft() do
		self:WaitForResources()
	end
		
	if self.demand[self.export_res] then -- could be a non-storable resource, e.g. Funding
		self:AddResource(self.export_amount, self.export_res)
	end

	while self:GetStoredAmount() > 0 do
		self:WaitForResources()
	end
	
	self:InterruptIncomingDronesAndDisconnect()
	self:CloseDoor()
	if not self:IsFlightPermitted() then
		WaitWakeup()
	end
	self:SetCommand("Takeoff")
end

function ForeignTradeRocketBase:FlyToEarth()
	self.trade_pad:OnTradeRocketLeave()
	ObjModified(self.trade_pad)
	DoneObject(self)
end
function ForeignTradeRocketBase:CreateExportRequests()
	local unit_count = self:GetRequestUnitCount(self.import_amount)
	self.export_requests = { self:AddDemandRequest(self.import_res, self.import_amount, 0, unit_count) }
end

function ForeignTradeRocketBase:CanHaveMoreDrones()
	return false --trade rockets cant have drones
end

function ForeignTradeRocketBase:GetSelectionRadiusScale()
	return 0 --trade rockets cant have radius gizmo
end

function ForeignTradeRocketBase:CanDemolish()
	return false
end

function ForeignTradeRocketBase:GetRocketType()
	return RocketTypeNames.Trade
end

function ForeignTradeRocketBase:UpdateStatus(status)
	if status ~= "on earth" then
		RocketBase.UpdateStatus(self, status)
	end
end

function ForeignTradeRocketBase:GetLaunchFuel()
	return 0
end

function ForeignTradeRocketBase:OnModifiableValueChanged(prop, ...)
	if prop ~= "max_export_storage" and prop ~= "launch_fuel" then -- filter out changes to irrelevant properties
		RocketBase.OnModifiableValueChanged(self, prop, ...)
	end
end

function ForeignTradeRocketBase:ResetDemandRequests()
	self.refuel_request:ResetAmount(self:GetLaunchFuel())
end

function ForeignTradeRocketBase:ToggleAllowExport()
	return -- nope
end

function ForeignTradeRocketBase:GetStoredExportResourceAmount()
	return 0
end

function ForeignTradeRocketBase:IsLaunchAutomated()
	return true
end

function ForeignTradeRocketBase:GetUIExportStatus()
	return T{11482, "Trading <resource(import_amount, import_res)> for <resource(export_amount, export_res)>", self}
end

function ForeignTradeRocketBase:GetUIRocketStatus()
	if self.command == "FlyToColony" then
		return T{11483, "Flying to our colony: <ArrivalTimePercent>%", self}
	elseif self.command == "LandOnMars" or self.command == "Unload" then
		return T(11484, "Landing in progress")
	elseif self.command == "ExchangeResources" then
		if self:HasCargoSpaceLeft() then
			return T{11485, "Loading trade resources: <resource(StoredImportAmount,import_amount,import_res)>", self}
		else
			local amount = self.export_res == "funding" and self.export_amount or self["GetStored_" .. self.export_res](self)
			if amount == 0 and HasDustStorm(self:GetMap()) then
				return T(12041, "<red>Rockets can't take off during dust storms.</red>")
			else
				return T{11486, "Unloading trade resources: <resource(amount, res)>", amount = amount, res = self.export_res}
			end
		end
		return result
	elseif self.command == "Takeoff" then
		return T(11487, "Departing")
	end
	return ""
end

function ForeignTradeRocketBase:GetColorScheme()
	return ColonyColorSchemes[GetMissionSponsor(self.ai_player.sponsor).colony_color_scheme or "default"]
end

function ForeignTradeRocketBase:GetStoredImportAmount()
	if self.export_requests then
		assert(#self.export_requests == 1)
		return self.import_amount - self.export_requests[1]:GetActualAmount()
	end
	return 0
end

function ForeignTradeRocketBase:GetSponsorName()
	return self.ai_player.display_name
end

function ForeignTradeRocketBase:UIStatusFlyToColony(template)
	self.pin_blink = false	
	self.pin_rollover = T{11523, "Sent by the Colony of <rival><newline>Will exchange <resource(exp_amount, exp_res)> for <resource(imp_amount, imp_res)>",
		rival = self.ai_player.display_name,
		exp_amount = self.export_amount,
		exp_res = self.export_res,
		imp_amount = self.import_amount,
		imp_res = self.import_res,
	}
	self.pin_summary1 = T(708, "<ArrivalTimePercent>%")
	self.pin_rollover_hint = ""
	self.pin_rollover_hint_xbox = ""
	self.pin_status_img = "UI/Icons/pin_rocket_incoming.tga"
	self.is_demolishable_state = false
	self.can_change_skin = false
end

function ForeignTradeRocketBase:UIStatusWaitInOrbit(template)
	self.pin_blink = false	
	self.pin_rollover = T{11846, "Sent by the Colony of <rival><newline>Will exchange <resource(exp_amount, exp_res)> for <resource(imp_amount, imp_res)><newline><newline><red>Rockets can't land during dust storms.</red>",
		rival = self.ai_player.display_name,
		exp_amount = self.export_amount,
		exp_res = self.export_res,
		imp_amount = self.import_amount,
		imp_res = self.import_res,
	}
	self.pin_rollover_hint = ""
	self.pin_rollover_hint_xbox = ""
	self.pin_status_img = "UI/Icons/pin_rocket_incoming.tga"
	self.is_demolishable_state = false
	self.can_change_skin = false
end

OnMsg.DustStormEnded = function()
	if MainCity.labels.ForeignTradeRocket then
		for _, rocket in ipairs(MainCity.labels.ForeignTradeRocket) do
			Wakeup(rocket.command_thread)
		end
	end
end