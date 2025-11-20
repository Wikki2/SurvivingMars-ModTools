DefineClass.ForeignAidRocketBase = {
	__parents = { "SupplyRocketBase" },

	pin_rollover = T(10, "<Description>"),
	fx_actor_base_class = "FXRocket",
	fx_actor_class = "SupplyRocket",
	show_service_area = false,
	allow_export = false,
	owned = false,
	rocket_palette = { "rocket_base", "rocket_accent", "outside_dark", "outside_dark" },
	
	launch_fuel = 0,

	rename_allowed = false,
	can_fly_colonists = false,
	sponsor_id = false,
	logo_id = false,
}

function ForeignAidRocketBase:GameInit()
	self.fx_actor_class = "SupplyRocket"
	local rocket_class = GetMissionSponsor(self.sponsor_id).rocket_class or "SupplyRocket"
	local rocket_color_scheme = ColonyColorSchemes[GetMissionSponsor(self.sponsor_id).colony_color_scheme or "default"]
	local template = BuildingTemplates[rocket_class]
	self:ChangeEntity(template.entity)
	self:DestroyAttaches()
	AutoAttachObjects(self)
	self:SetPalette(DecodePalette(self:GetRocketPalette(rocket_color_scheme), rocket_color_scheme))
	self.display_icon = template.display_icon
	self:SetLogo(self.logo_id)
end

function ForeignAidRocketBase:CanHaveMoreDrones()
	return false --foreign aid rockets cant have drones
end

function ForeignAidRocketBase:GetSelectionRadiusScale()
	return 0 --foreign aid rockets cant have radius gizmo
end

function ForeignAidRocketBase:CanDemolish()
	return false
end

function ForeignAidRocketBase:GetRocketType()
	return RocketTypeNames.ForeignAid
end

function ForeignAidRocketBase:FlyToEarth()
	DoneObject(self)
end

function ForeignAidRocketBase:UpdateStatus(status)
	if status ~= "on earth" then
		RocketBase.UpdateStatus(self, status)
	end
end

function ForeignAidRocketBase:ToggleAllowExport()
	return -- nope
end

function ForeignAidRocketBase:GetStoredExportResourceAmount()
	return 0
end

function ForeignAidRocketBase:IsLaunchAutomated()
	return true
end

function ForeignAidRocketBase:GetUIExportStatus()
	return
end

function ForeignAidRocketBase:LeaveForever()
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

function ForeignAidRocketBase:GetSponsorName()
	return GetMissionSponsor(self.sponsor_id).display_name
end

function ForeignAidRocketBase:GetColorScheme()
	return ColonyColorSchemes[GetMissionSponsor(self.sponsor_id).colony_color_scheme or "default"]
end