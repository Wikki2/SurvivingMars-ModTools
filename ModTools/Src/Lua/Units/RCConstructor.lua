UndefineClass('RCConstructor')

DefineClass.RCConstructor = {
	__parents = {  "RCConstructorBase", },

	entity = "RoverIndiaConstructor",
	SelectionClass = "RCConstructor",
	--ui
	display_name = T(10241, "RC Constructor"),
	display_name_pl = T(12073, "RC Constructors"),
	description = T(505071167505, "Remote-controlled vehicle that can transport resources, gather resources from surface deposits and construct buildings."),
	display_icon = "UI/IconsRemaster/Buildings/rover_constructor.tga",
	
	pin_rollover = T(4462, "<Description><newline><newline><left>Concrete<right><concrete(Stored_Concrete)><newline><left>Metals<right><metals(Stored_Metals)><newline><left>Polymers<right><polymers(Stored_Polymers)><newline><left>Food<right><food(Stored_Food)><newline><left>Electronics<right><electronics(Stored_Electronics)><newline><left>Machine Parts<right><machineparts(Stored_MachineParts)><newline><left>Rare Metals<right><preciousmetals(Stored_PreciousMetals)><newline><left>Fuel<right><fuel(Stored_Fuel)>"),
	encyclopedia_id = "RCConstructor",

	palette = {"rover_accent","rover_base","rover_dark","rover_base"},
	fx_actor_class = "RCConstructor",
	
	max_x = 7,
	max_y = 3,
	max_z = 2,
	max_shared_storage = 42 * const.ResourceScale,
	
	construct_amount_step = 50,
	
	track_anim_moments = { "constructIdle" },
	supplying_this_demand_request = false,
	construction_clearing = false,
	
	construction_site_class_to_search_for_after_construction = "ConstructionSite",
	can_perform_maintenance = true,
	
	resource_search_radius = Drone_AutoFindResourceRadius,
	
	environment_entity = {
		base = "RoverIndiaConstructor",
		Asteroid = "RoverFlyingIndiaConstructor",
	},
}

function RCConstructor:Finalize()
end

function RCConstructor:RepairBuilding(bld)
	if not IsKindOf(bld, "Building") or
		not (bld.maintenance_phase or bld.accumulated_maintenance_points > 0) then 
		Sleep(1000)
		return 
	end
	
	if not bld.maintenance_phase then
		bld:RequestMaintenance()
	end
	
	local assigned = 0
	local is_assigned = false
	local d_req = bld.maintenance_resource_request
	self:PushDestructor(function(self)
		if is_assigned then
			RequestUnassignUnit(d_req, self, assigned, false)
		end
	end)
	if bld.maintenance_phase ~= "work" then
		--gather resources
		if d_req:CanAssignUnit() and d_req:GetTargetAmount() > 0 then
			local resource = d_req:GetResource()
			local stored = self:GetStoredAmount(resource)			
			if stored > 0 then
				assigned = Min(stored, d_req:GetTargetAmount())
				RequestAssignUnit(d_req, self, assigned)
				is_assigned = true
			end
			local empty_space = self:GetEmptyStorage()
			local amount_to_pickup = Min(d_req:GetTargetAmount(), empty_space)
			while amount_to_pickup > 0 do
				local qamount = Min(Min(d_req:GetTargetAmount(), 1000), empty_space)
				local source = self:MapFindNearest(self, self, Drone_AutoFindResourceRadius, "ResourceStockpile", "ResourcePile", "SurfaceDeposit", "StorageDepot", ResourceSources_func, resource, qamount)
				if source then
					local s_req = GetSupplyReq(source, resource)
					local amount_for_source = Min(Min(s_req:GetActualAmount(), amount_to_pickup), empty_space)
					
					self:PushDestructor(function(self)
						local transfered = self.amount_transfered_last_ct
						if amount_for_source > transfered then
							local refund = amount_for_source - transfered
							d_req:SetTargetAmount(d_req:GetTargetAmount() + refund)
							assigned = assigned - refund
						end
					end)
					
					if is_assigned then
						d_req:SetTargetAmount(d_req:GetTargetAmount() - amount_for_source)
						assigned = assigned + amount_for_source
						assert(d_req:GetTargetAmount() >= 0)
					else
						RequestAssignUnit(d_req, self, amount_for_source)
						assigned = amount_for_source
						is_assigned = true
					end
					
					self.can_pickup_from_resources = resource
					self:ProcessRouteObj(source, amount_for_source)
					self:PopAndCallDestructor()
					
					empty_space = self:GetEmptyStorage()
					amount_to_pickup = Min(Max(d_req:GetTargetAmount() - self:GetStoredAmount(resource), 0), empty_space)
				else
					break
				end
			end
		end
	end
	--get there
	if not bld:DroneApproach(self, "repair") or not IsValid(bld) or not IsValid(self) then
		Sleep(1000)
		return
	end
	
	self:SetState("idle")
	
	--transfer resources
	if assigned > 0 then
		self.supplying_this_demand_request = d_req
		self:PushDestructor(function(self)
			self.supplying_this_demand_request = nil
		end)
		self:ContinuousTask(d_req, Min(const.ResourceScale, d_req:GetActualAmount()), "gatherStart", 
								"gatherIdle", "gatherEnd", "Unload", "step", g_Consts.RCRoverTransferResourceWorkTime, true, nil, assigned, 
								function(a)
									assigned = assigned - a
									d_req:AddAmount(-a)
									bld:DroneUnloadResource(self, d_req, d_req:GetResource(), a)
								end, max_int)
		self:PopAndCallDestructor()
	end
	self:PopAndCallDestructor()
	
	while IsValid(bld) and IsValid(self) and bld.maintenance_phase ~= "work" do
		if not bld.maintenance_phase then
			--reapired
			return
		end
		--waiting on someone to bring resourcse
		Sleep(1000)
	end
	
	if not IsValid(bld) or not IsValid(self) then
		Sleep(1000)
		return
	end
	
	--work
	self:SetCommandKeepQueue("Work", bld.maintenance_work_request, "repair", Min(DroneResourceUnits.repair, bld.maintenance_work_request:GetTargetAmount()))
end

----

DefineClass.RCConstructorBuildingBase = {
	__parents = { "BaseRoverBuilding" },
	rover_class = "RCConstructor",
	unlock_tech = "RoverPrinting",
	check_supply = "RCConstructor",
}

----

if Platform.editor then

function OnMsg.GatherFXActors(list)
	list[#list + 1] = "RCConstructor"
end

end