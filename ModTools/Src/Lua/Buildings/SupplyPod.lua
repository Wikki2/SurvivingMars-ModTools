-- basic supply pod
DefineClass.SupplyPodBase = {
	__parents = { "SupplyRocketBase" },
	
	properties = {
		{ template = true, id = "initial_cost", name = T(10357, "Initial Cost (M)"), category = "Supply Pod", editor = "number", default = 100, min = 0, modifiable = true },
		{ id = "allow_export",	editor = "bool", default = false, no_edit = true },
	},
	rocket_palette = { "rocket_base", "outside_dark", "rocket_accent", "rocket_base" },
	launch_after_unload = false,
	landing_site_class = "PodLandingSite",
	
	pin_rollover = T(10274, "The remains of a Supply Pod. Can be salvaged for resources."),

	-- landing/takeoff parameters
	orbital_altitude = 2500*guim,
	orbital_velocity = 200*guim,
	rocket_palette = { "rocket_base", "rocket_accent", "outside_dark", "outside_dark" },
	
	affected_by_dust_storm = false,
	accept_requester_connects = false,

	refund = 0,
	storable_resources = {},
	count_in_resource_overview = false,
	can_control_drones = false,
}

function SupplyPodBase:GameInit()
	self.fx_actor_class = "SupplyPod"
end

function SupplyPodBase:GetMaxDrones()
	return 0
end

function SupplyPodBase:CreateResourceRequests()
	UniversalStorageDepotBase.CreateResourceRequests(self)
end

function SupplyPodBase:IsAvailable()
	return self.command == "OnEarth"
end

function SupplyPodBase:Done(done_map)
	if self.refund > 0 then
		UIColony.funds:ChangeFunding(self.refund, "refund")
	end
	if done_map then return end
	if self:IsValidPos() then
		Building.RemoveFromGrids(self)
	end
end

function SupplyPodBase:GetRocketType()
	return T(824938247285, "Supply Pod")
end

function SupplyPodBase:Unload()
	if not IsValid(self.landing_site) then
		assert(false, "Missing landing site for Unload")
		self:SetCommand(false)
		return
	end
	self.cargo = self.cargo or {}
		
	local vehicles = {}	
	-- place cargo on spots
	local refreshBM = false
	local map = self:GetMap()
	for _, item in ipairs(self.cargo) do
		local classdef = g_Classes[item.class]
		if item.amount > 0 then
			if GetResourceInfo(item.class) then
				if item.amount > 0 then
					local pos, angle = self:GetSpotLoc(self:GetSpotBeginIndex("Resource"))
					PlaceResourceStockpile_Delayed(pos, map, item.class, item.amount * const.ResourceScale, angle, true)
				end
			elseif IsKindOf(classdef, "BaseRover") then
				local pos, angle = self:GetSpotLoc(self:GetSpotBeginIndex("Rover"))
				local obj = PlaceObjectIn(item.class, map, {city = self.city})
				obj:SetPos(pos)
				obj:SetAngle(angle)
			elseif IsKindOf(classdef, "Drone") then
				local first, last = self:GetSpotRange("Drone")
				for j = 1, item.amount do
					local idx = first + j - 1
					if idx > last then
						idx = first
					end
					local pos, angle = self:GetSpotLoc(idx)
					local obj = PlaceObjectIn(item.class, map, {city = self.city, is_orphan = true})
					obj:SetPos(pos)
					obj:SetAngle(angle)
				end
			elseif BuildingTemplates[item.class] then
				refreshBM = true
				self.city:AddPrefabs(item.class, item.amount, false)
			else
				printf("unexpected cargo type %s for %s, ignored", item.class, self.class)
			end
		end
	end
	if refreshBM then
		RefreshXBuildMenu()
	end
	
	local pos = self:GetSpotLoc(self:GetSpotBeginIndex("Action"))
	
	-- play anim
	self:SetAnim(1, "destroy")
	PlayFX("PodFlip", "start", self)
	self:SetPos(pos, self:TimeToAnimEnd())
	Sleep(self:TimeToAnimEnd())
	PlayFX("PodFlip", "end", self)
	
	self:SetAnim(1, "destroy2")
	Sleep(self:TimeToAnimEnd())
	
	self:SetAnim(1, "idle2")
	
	-- set commands to drones/rovers
	for _, obj in ipairs(vehicles) do
		obj:SetCommand("Idle")
	end
	self:Shutdown()
end

function SupplyPodBase:Shutdown()
	local class = BuildingTemplates[self.class]
	self.pin_rollover = class.pin_rollover

	-- stop the logic, this is only salvageable now
	self.is_demolishable_state = true
	if IsValid(self.landing_site) then
		DoneObject(self.landing_site)
		self.landing_site = nil
	end
	Building.ApplyToGrids(self) -- apply own hex surface to block construction when the landing site is no more
	ObjModified(self)
	if self == SelectedObj then
		ReopenSelectionXInfopanel()
	end
	self:SetPinned(false)
	self:SetCommand(false)
end

----

function DisablePodRefund(label)
	for _, pod in ipairs(MainCity.labels[label]) do
		if pod:IsAvailable() then
			pod.refund = 0
			break
		end
	end
end

function OnMsg.ResupplyRocketLaunched(label)
	if label == "SupplyPod" then
		DisablePodRefund("SupplyPod")
	end
end

function OnMsg.PassengerRocketLaunched(label)
	if label == "PassengerPod" then
		DisablePodRefund("PassengerPod")
	end
end

function CreatePod(class, label, refundable, pod_price)
	local price = pod_price or GetMissionSponsor().pod_price
	UIColony.funds:ChangeFunding(-price)
	local pod = PlaceBuildingIn(class, MainMap, { refund = refundable and price or 0 })
	MainCity:AddToLabel(label, pod) -- add manually to avoid reliance on running game time
	pod:SetCommand("OnEarth")
end

g_CargoWeightCapacityLabels.pod = "SupplyPod"