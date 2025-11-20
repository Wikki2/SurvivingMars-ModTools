UndefineClass('RCTerraformer')

DefineClass.RCTerraformer = {
	__parents = {  "RCConstructorBase", "RubbleClearer", },

	entity = "RoverTerraformer",
	SelectionClass = "RCTerraformer",
	--ui
	display_name = T(12574, "RC Dozer"),
	display_name_pl = T(12056, "RC Dozers"),
	description = T(499666352066, "Works on landscaping projects significantly faster than Drones. Can transport Waste Rock that is used for landscaping tasks."),
	display_icon = "UI/IconsRemaster/Buildings/rover_terraformer.tga",
	
	pin_rollover = T(11904, "<Description><newline><newline><left>Waste Rock<right><wasterock(Stored_WasteRock)>"),
	encyclopedia_id = "RCTerraformer",

	palette = {"rover_accent","rover_base","rover_dark","rover_base"},
	fx_actor_class = "RCTerraformer",
	
	max_x = 5,
	max_y = 3,
	max_z = 2,
	max_shared_storage = 85 * const.ResourceScale,
	
	construct_amount_step = 50,
	construction_work = false,
	
	track_anim_moments = { "constructIdle" },
	supplying_this_demand_request = false,
	construction_clearing = false,
	
	construction_site_class_to_search_for_after_construction = "LandscapeConstructionSiteBase",
	can_perform_maintenance = false,
	storable_resources = {"WasteRock"},
	resource_search_radius = Drone_AutoFindResourceRadius * 3,
	
	track_anim_moments = { "workIdle" },
	environment_entity = {
		base = "RoverTerraformer",
		Asteroid = "RoverFlyingTerraformer",
	},
}

function RCTerraformer:GameInit()
	self.city:AddToLabel("RCTerraformer", self)
end

function RCTerraformer:Finalize()
	self.city:RemoveFromLabel("RCTerraformer", self)
end

function RCTerraformer:ResolveObjAt(pos, interaction_mode)
	if (interaction_mode or "build") == "build" then
		return GetLandscapeConstructionAt(pos)
	end
end

function RCTerraformer:ToggleBuildMode()
	local unit_ctrl_dlg = GetInGameInterfaceModeDlg() or empty_table
	if unit_ctrl_dlg.unit ~= self
	or not self:CanBeControlled()
	or terminal.IsKeyPressed(const.vkC) then --ignore the button while c is down
		return
	end
	local mode = unit_ctrl_dlg.interaction_mode ~= "build" and "build" or false
	SetUnitControlInteractionMode(self, mode)
	if mode then
		unit_ctrl_dlg:SetFocus(true)
	end
	RebuildInfopanel(self)
end

function RCTerraformer:ToggleBuildMode_Update(button)
	local to_mode = self.interaction_mode ~= "build"
	button:SetEnabled(self:CanBeControlled())
	button:SetIcon(to_mode and "UI/IconsRemaster/IPButtons/build.tga" or "UI/IconsRemaster/IPButtons/cancel.tga")
	button:SetRolloverImageColor(to_mode and "blue" or "green")
	button:SetRolloverTitle(T(9800, "Build"))
	button:SetRolloverText(T(10332, "Give command to build a construction."))
	button:SetRolloverHint(to_mode and T(10333, "<left_click> Select build mode") or T(10334, "<left_click> on construction to build it  <right_click> Cancel"))
	button:SetRolloverHintGamepad(to_mode and T(10335, "<ButtonA> Select build mode") or T(7512, "<ButtonA> Cancel"))
end

function RCTerraformer:ToggleAutoMode_Update(button)
	AutoMode.ToggleAutoMode_Update(self, button)
	button:SetRolloverText(T{12320, "If Automated Mode is activated the RC Dozer will automatically service the nearest landscape project. It'll extract Waste Rock from the site and then dispose of it, or it'll deliver Waste Rock from dumping sites.<newline><newline>Current Status: <on_off(auto_mode_on)>", self})
end

function RCTerraformer:ShouldShowRouteButton()
end

function RCTerraformer:ToggleCreateRouteMode_Update(button)
end

function RCTerraformer:CanInteractWithConstructionSite(obj)
	return IsKindOfClasses(obj, "LandscapeConstructionSiteBase")
end

function RCTerraformer:ContinuousTask(request, amount, anim_start, anim_idle, anim_end, fx, ...)
	return RCConstructorBase.ContinuousTask(self, request, amount, "workStart", "workIdle", "workEnd", fx, ...)
end

function RCTerraformer:Getui_command()
	if self.command == "Construct" and self.construction_work then
		return RoverCommands[self.override_ui_status or "Landscaping"]
	end
	
	return RCConstructorBase.Getui_command(self)
end

function RCTerraformer:Construct(construction, auto)
	assert(IsKindOf(construction, "LandscapeConstructionSiteBase"))
	if auto then
		construction.auto_rovers = (construction.auto_rovers or 0) + 1
	end
	self.construction_work = construction
	self:PushDestructor(function()
		self.construction_work = false
		if auto then
			construction.auto_rovers = construction.auto_rovers - 1
		end
	end)
	if construction.state == "clean" then
		--go clean
		if not construction:DroneApproach(self, "clean") or not IsValid(construction) then
			self:PopAndCallDestructor()
			return
		end
		self:PushDestructor(function(self)
				self.override_ui_status = false
			end)
			
		local dump_fails = 0
		while IsValid(construction) and construction.state == "clean" do
			self.override_ui_status = "CleaningObstructors"
			local creq = construction.clear_obstructors_request
			if creq:GetActualAmount() > 0 then
				construction:RoverWork(self, creq, "construct", DroneResourceUnits.repair, 
											Min(construction.min_obstructor_cost, creq:GetActualAmount()))
			end
			
			if IsValid(construction) and construction.obstructors_supply_request:GetActualAmount() > 0
				and self:GetEmptyStorage() > 0 then
				local req = construction.obstructors_supply_request
				self:PickupResource(req)
			end
			
			if self:GetEmptyStorage() <= 0 then
				if not self:DumpCargo(self:GetPos(), "WasteRock", "ignore_z_delta") then
					dump_fails = dump_fails + 1
					if dump_fails > 3 then
						self:PopAndCallDestructor()
						self:PopAndCallDestructor()
						Sleep(1000)
						return
					end
				else
					dump_fails = 0
				end
			end
			
			if IsValid(construction) then
				construction:ProcObstructors() --for good measure
			end
		end
		
		self:PopAndCallDestructor()
	end
	RCConstructorBase.Construct(self, construction)
	self:PopAndCallDestructor()
end

function RCTerraformer:GatheringResourcesHook()
	self:PushDestructor(function(self)
				self.override_ui_status = false
			end)
	self.override_ui_status = "GatheringWasteRock"
end

function RCTerraformer:DoneGatheringResourcesHook()
	if self.override_ui_status == "GatheringWasteRock" then
		self:PopAndCallDestructor()
	end
	if self:GetStoredAmount() > 0 then
		self:PushDestructor(function(self)
					self.override_ui_status = false
				end)
		self.override_ui_status = "DeliveringWasteRock"
	end
end

function RCTerraformer:DoneApproachHook()
	if self.override_ui_status == "DeliveringWasteRock" then
		self:PopAndCallDestructor()
	end
end

function RCTerraformer:FindResourceSource(res, qamount)
	return self:MapFindNearest(self, self, self.resource_search_radius, "WasteRockStockpileBase", "WasteRockDumpSite", ResourceSources_func, res, qamount, self:GetUnreachableObjectsTable())
end

function RCTerraformer:OnWaitingResourcesTick(construction, should_do_another_resource_pass)
	if should_do_another_resource_pass and construction:IsWaitingResources() then
		self:SetCommandKeepQueue("Construct", construction) --reset cmd, will go look for more resources
	end
end

function RCTerraformer:CanInteractWithObject(obj, interaction_mode)
	local can_interact, action = RubbleClearer.CanInteractWithObject(self, obj, interaction_mode)
	if can_interact then
		return can_interact, action
	end
	
	if IsKindOfClasses(obj, "UniversalStorageDepotBase", "MechanizedDepot", "ResourceStockpile", "SurfaceDeposit") then
		return false
	end
	return RCConstructorBase.CanInteractWithObject(self, obj, interaction_mode)
end

function RCTerraformer:InteractWithObject(obj, interaction_mode)
	RubbleClearer.InteractWithObject(self, obj, interaction_mode)
	RCConstructorBase.InteractWithObject(self, obj, interaction_mode)
end

local max_auto_rovers_per_site = 4

function RCTerraformer:ProcAutomation()
	local unreachable_objects = self:GetUnreachableObjectsTable()
	local nearest_reachable = false
	local construction = self:MapFindNearest(self, "map", "LandscapeConstructionSiteBase",
											function(d)
												if not unreachable_objects[d] then
													if (d.auto_rovers or 0) >= max_auto_rovers_per_site then
														nearest_reachable = nearest_reachable or d
														return false
													end
													return true
												end
												return false
											end)
	
	if not construction and nearest_reachable then
		construction = nearest_reachable --ignore max rover limit if no other sites
	end
	
	if construction then
		if self:HasPath(construction.drone_dests_cache) then
			--reserve 'till command starts
			construction.auto_rovers = (construction.auto_rovers or 0) + 1
			self:PushDestructor(function(self)
				construction.auto_rovers = construction.auto_rovers - 1
			end)
			self:SetCommand("Construct", construction, true)
		else
			unreachable_objects[construction] = true
		end
	end
	
	Sleep(2500)
end

function RCTerraformer:Idle()
	self:SetState("idle")
	if g_RoverAIResearched and self:IsAutoModeEnabled() then
		self:ProcAutomation()
	else
		Halt()
	end
end
----

DefineClass.RCTerraformerBuildingBase = {
	__parents = { "BaseRoverBuilding" },
	rover_class = "RCTerraformer",
	unlock_tech = "TerraformingRover",
	check_supply = "RCTerraformer",
}

----

if Platform.editor then

function OnMsg.GatherFXActors(list)
	list[#list + 1] = "RCTerraformer"
end

end