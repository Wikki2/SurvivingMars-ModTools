DefineClass.RefugeeRocketBase = {
	__parents = { "SupplyRocketBase" },

	pin_rollover = T(10, "<Description>"),
	fx_actor_base_class = "FXRocket",
	fx_actor_class = "SupplyRocket",
	show_service_area = false,
	allow_export = false,
	owned = false,
	
	launch_fuel = 0,
	launch_after_unload = true,

	rocket_palette = { "rocket_base", "rocket_refugee", "rocket_refugee", "outside_dark" }, --"RocketTrade",
	show_logo = false,
	rename_allowed = false,
	can_fly_colonists = false,
	category = "refugee",
}

MapVar("g_RefugeeOutcome", {})

function RefugeeRocketBase:GameInit()
	self.fx_actor_class = "SupplyRocket"
	local map = self:GetMap()
	map.g_RefugeeOutcome[self.custom_id] = nil
end

function RefugeeRocketBase:SetCategory()
	-- don't change for mystery-related rockets
end

function RefugeeRocketBase:CanHaveMoreDrones()
	return false --refugee rockets cant have drones
end

function RefugeeRocketBase:GetSelectionRadiusScale()
	return 0 --refugee rockets cant have radius gizmo
end

function RefugeeRocketBase:CanDemolish()
	return false
end

function RefugeeRocketBase:GetRocketType()
	return RocketTypeNames.Refugee
end

function RefugeeRocketBase:FlyToEarth()
	DoneObject(self)
end

function RefugeeRocketBase:UpdateStatus(status)
	if status ~= "on earth" then
		RocketBase.UpdateStatus(self, status)
	end
end

function RefugeeRocketBase:ToggleAllowExport()
	return -- nope
end

function RefugeeRocketBase:GetStoredExportResourceAmount()
	return 0
end

function RefugeeRocketBase:IsLaunchAutomated()
	return true
end

function RefugeeRocketBase:GetUIExportStatus()
	return
end

function RefugeeRocketBase:GetPinIcon()
	return "UI/IconsRemaster/Buildings/rocket_trade.tga"
end

function RefugeeRocketBase:Unload(...)
	local map = self:GetMap()
	map.g_RefugeeOutcome[self.custom_id] = "success"	
	RocketBase.Unload(self, ...)
end

function RefugeeRocketBase:OnPassengersLost()
	local map = self:GetMap()
	map.g_RefugeeOutcome[self.custom_id] = "timeout"
	Msg("RefugeeRocketTimeout", self)
	self:Notify("delete")
end

function RefugeeRocketBase:LeaveForever()
	if self.command == "OnEarth" or self.command == "FlyToMars" or self.command == "WaitInOrbit" then
		self:Notify("delete")
		return
	end
	self.launch_after_unload = true
	if self.command == "Refuel" or self.command == "WaitLaunchOrder" then
		self:SetCommand("Countdown")
		RebuildInfopanel(self)
	end
end

function RefugeeRocketBase:GetRocketPalette()
	return self.rocket_palette
end

function RefugeeRocketBase:GetColorScheme()
	return ColonyColorSchemes["default"]
end
