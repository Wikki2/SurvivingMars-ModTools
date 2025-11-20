-- sponsor-specific rockets
DefineClass.ZeusRocketBase = {
	__parents = { "SupplyRocketBase" },
	rocket_palette = { "rocket_base", "outside_dark", "outside_dark", "rocket_accent" }, --"ZeusRocket",
	default_label = "SupplyRocket",
	fx_actor_base_class = "FXRocket",
	fx_actor_class = "SupplyRocket",
}

function ZeusRocketBase:GameInit()
	self.fx_actor_class = "SupplyRocket"
end

function ZeusRocketBase:GetSkins()
	return empty_table, empty_table
end

DefineClass.DragonRocketBase = {
	__parents = { "SupplyRocketBase" },
	rocket_palette = { "rocket_base", "rover_accent", "rocket_accent", "rocket_base" }, --"DragonRocket",
	default_label = "SupplyRocket",
	fx_actor_base_class = "FXRocket",
	fx_actor_class = "SupplyRocket",
}

function DragonRocketBase:GameInit()
	self.fx_actor_class = "SupplyRocket"
end

function DragonRocketBase:GetSkins()
	return empty_table, empty_table
end

-- sponsor specific pods
DefineClass.DropPodBase = {
	__parents = { "SupplyPodBase" },
	default_label = "SupplyPod",
	rocket_palette = { "rocket_base", "rocket_accent", "rocket_accent", "rocket_base" },
}

function DropPodBase:GetRocketType()
	return T(10268, "Large Supply Pod")
end

DefineClass.ArkPodBase = {
	__parents = { "SupplyPodBase" },
	default_label = "PassengerPod",
	rocket_palette = { "rocket_base", "rocket_accent", "outside_accent_1", "rocket_base" },
	disembark_anim = "disembarkArcPod",
	disembark_anim_walk = "disembarkArcPod2",
}

function ArkPodBase:GetRocketType()
	return T(536837546713, "Ark Pod")
end

function ArkPodBase:Unload()
	if not IsValid(self.landing_site) then
		assert(false, "Missing landing site for Unload")
		self:SetCommand(false)
		return
	end
	self.cargo = self.cargo or {}
	g_ArrivingRocketdNotif[self] = {}	
	self:SetAnim(1, "doorStart")
	PlayFX("PodDoorOpen", "start", self)
	Sleep(self:TimeToAnimEnd())
	PlayFX("PodDoorOpen", "end", self)
	self:SetAnim(1, "doorIdle")	
	for _, item in ipairs(self.cargo) do
		local classdef = g_Classes[item.class]
		if item.amount > 0 then
			if GetResourceInfo(item.class) then
				if item.amount > 0 then
					local pos, angle = self:GetSpotLoc(self:GetSpotBeginIndex("Resourcepile"))
					PlaceResourceStockpile_Delayed(pos, self:GetMap(), item.class, item.amount * const.ResourceScale, angle, true)
					local data = {reason = Untranslated(item.amount), reason_icon = GetResourceTextIcon(item.class),obj = self, rocket_name = Untranslated(self.name)}
					RequestStaticDataNotif(g_ArrivingRocketdNotif[self], "ArrivingRocket", false, ArrivingRocketParamFunc,data, self:GetMap(), true)				
				end
			elseif item.class == "Passengers" then
				for _, data in ipairs(item.applicants_data) do
					data.stat_comfort = Colonist.stat_comfort - 10 * const.Scale.Stat
				end
				self:GenerateArrivals(item.amount, item.applicants_data)
			else
				printf("unexpected cargo type %s, ignored", item.class)
			end
		end
	end
	
	local pos = self:GetSpotLoc(self:GetSpotBeginIndex("Action"))
	
	-- play anim
	self:SetAnim(1, "doorEnd")
	PlayFX("PodDoorClose", "start", self)
	Sleep(self:TimeToAnimEnd())
	PlayFX("PodDoorClose", "end", self)
	
	self:Shutdown()
end

-- story bits related

function RocketTypeComboItems()
	return {
		{ value = "Any", text = "Any" },
		{ value = "Cargo", text = "Cargo" },
		{ value = "Passenger", text = "Passenger" },
		{ value = "Trade", text = "Trade" },
		{ value = "Refugee", text = "Refugee" },
		{ value = "Lander", text = "Lander" },
	}
end

function RocketStatusComboItems()
	return {
		{ value = "on earth",	text = "On Earth" },
		{ value = "arriving", 	text = "Arriving" },
		{ value = "in orbit", 	text = "In Orbit" },
		{ value = "landed", 	text = "Landed" },
		{ value = "takeoff",	text = "Taking Off" },
		{ value = "departing",	text = "Departing" },
	}
end

-- events
DefineStoryBitTrigger("Rocket launched from Earth", "RocketLaunchFromEarth")
DefineStoryBitTrigger("Rocket landed", "RocketLanded")
DefineStoryBitTrigger("Refugee rocket timed out", "RefugeeRocketTimeout")
DefineStoryBitTrigger("RocketUnloaded", "RocketUnloaded")