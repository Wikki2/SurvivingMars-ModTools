UndefineClass('RCHarvester')

DefineClass.RCHarvester = {
	__parents = {  "RCTransport", "TerrainDepositExtractor", "WasteRockMovableProducer" },

	entity = "RoverBlueSunHarvester",
	SelectionClass = "RCHarvester",
	--ui
	display_name = T(10214, "RC Harvester"),
	display_name_pl = T(12075, "RC Harvesters"),
	description = T(10216, "Remote-controlled vehicle that harvests Concrete from deposits, gathers resources from surface deposits and transports resources."),
	display_icon = "UI/IconsRemaster/Buildings/rover_harvester.tga",
	
	pin_rollover = T(10216, "Remote-controlled vehicle that harvests Concrete from deposits, gathers resources from surface deposits and transports resources."),
	encyclopedia_id = "RCHarvester",

	palette = { "rover_dark", "mining_accent_1", "rover_base", "rover_accent" },
	fx_actor_class = "RCHarvester",
	
	--storable_resources = {"Concrete"},
	
	exploitation_resource = "Concrete",
	production_per_day = 20000,

	harvest_terrain_type_idx = -1,
	harvest_terrain_type = "DomeDemolish",
	harvest_thread = false,
	harvest_radius = 0,
	harvest_time = false,
	harvest_enable = false,
	harvest_anim = "workIdle",
	harvest_speed = 700,
	
	
	max_x = 3,
	max_y = 4,
	max_z = 3,
	max_shared_storage = 36 * const.ResourceScale,
	storage_err = T(10344, "Maximum storage reached"),
	
	load_classes = { "ResourceStockpile", "ResourcePile", "SurfaceDeposit", "TerrainDeposit", "StorageDepot", },
	
	environment_entity = {
		base = "RoverBlueSunHarvester",
		Asteroid = "RoverFlyingBlueSunHarvester",
	},
}

function RCHarvester:GameInit()
	self:RecalcHarvestRadius()
	if IsValidThread(RegolithExtractorHintPopupThread) then
		DeleteThread(RegolithExtractorHintPopupThread)
	end
end

function RCHarvester:RecalcHarvestRadius()
	self.harvest_radius = HexBoundingCircle(self:GetExtractionShape() or "", self)
end

function RCHarvester:Finalize()
end

function RCHarvester:Dead(reason)
	self:Finalize()
	return RCTransport.Dead(self, reason)
end

function RCHarvester:GetStoredAmountIn(o, resource)
	if IsKindOf(o, "TerrainDeposit") then
		return o:GetAmount()
	end
	return RCTransport.GetStoredAmountIn(self, o, resource)
end

function RCHarvester:HarvestStop()
	if not self.harvest_time then
		return
	end
	self.harvest_time = nil
	PlayFX("Harvest", "end", self)
	self:SetMoveAnim("moveWalk")
	self:SetMoveSpeed(self.move_speed)
end

function RCHarvester:HarvestDstr()
	if self.found_deposit then
		self.found_deposit.auto_rovers = self.found_deposit.auto_rovers - 1
	end
	self.harvest_enable = nil
	self.found_deposit = nil
	self:HarvestStop()
	DeleteThread(self.harvest_thread)
end

function RCHarvester:OnDepositDepleted()
end

function RCHarvester:Done(done_map)
	DeleteThread(self.harvest_thread)
	if done_map then return end
	self:Finalize()
	self:HarvestDstr()
end

function RCHarvester:GetExtractionShape()
	return FallbackOutline
end

function RCHarvester:GetDeposit()
	return self.found_deposit
end

function RCHarvester:ResolveObjAt(pos)
	return self:FindClosestDeposit(pos)
end

function RCHarvester:CanInteractWithObject(obj, interaction_mode)
	local mode = interaction_mode or "move" 
	if mode == "move" or mode == "route" or mode == "load" then
		if IsKindOf(obj, "TerrainDepositConcrete") and self:CanHarvest(obj) then
			if interaction_mode == "move" then
				return true, T{10493, "<UnitMoveControl('actionMoveInteract', interaction_mode)> Harvest <resource(res)> <res_icon>", self,res = obj.resource, res_icon = TLookupTag("<icon_" .. obj.resource .. ">")}
			else
				return true, T{10493, "<UnitMoveControl('actionMoveInteract', interaction_mode)> Harvest <resource(res)> <res_icon>", self,res = obj.resource, res_icon = TLookupTag("<icon_" .. obj.resource .. ">")}
			end
		end
	end
	return RCTransport.CanInteractWithObject(self, obj, interaction_mode)
end

function RCHarvester:InteractWithObject(obj, interaction_mode)
	local mode = interaction_mode or "move" 
	if mode == "move" then
		if IsKindOf(obj, "TerrainDepositConcrete") and self:CanHarvest(obj) then
			SetUnitControlInteractionMode(self, false)
			GetCommandFunc(self)(self, "Harvest", obj)
			return true
		end
	end
	return RCTransport.InteractWithObject(self, obj, interaction_mode)
end

function RCHarvester:GetStorageError()
	if self:GetStoredAmount() >= self.max_shared_storage then
		return true
	end
	if self.waste_rock >= self.waste_rock_storage and not self:PlaceWasteRock() then
		return self.waste_pile_err
	end
	return false
end

function RCHarvester:HarvestProc()
	local deposit = self.found_deposit
	if not IsValid(deposit) or not self:IsCloser2D(deposit, deposit.radius_max)
	or not self:CanHarvest(deposit) or not self.harvest_enable
	or self:GetStorageError() then
		self:HarvestStop()
		return
	end
	local time = GameTime()
	if not self.harvest_time then
		PlayFX("Harvest", "start", self)
		self:SetMoveAnim(self.harvest_anim)
		self:SetMoveSpeed(self.harvest_speed)
	else
		local deposit_multipler = self:GetCurrentDepositQualityMultiplier()
		local production = MulDivRound(self.production_per_day, time - self.harvest_time, const.DayDuration)
		local remaining_storage = self.max_shared_storage - self:GetStoredAmount()
		production = Min(MulDivRound(production, deposit_multipler, 100), remaining_storage)
		production = self:ExtractResource(production)
		if production > 0 then
			self:AddResource(production, self.exploitation_resource)
			local pos = self:GetPos()
			local map = self:GetMap()
			local terrain_type = TerrainTextures[terrain.GetTerrainType(map, pos)].id
			if terrain_type == TerrainDepositsInfo.Concrete.terrain or terrain_type == TerrainDepositsInfo.Concrete.terrain2 then
				terrain.SetTypeCircle(map, pos, self.harvest_radius, self.harvest_terrain_type_idx)
			end
			local new_waste_rock = CalcWasteRockAmount(production, self.exploitation_resource, self.found_deposit.grade)
			self.waste_rock = self.waste_rock + new_waste_rock
		end
	end
	self.harvest_time = time
end

function RCHarvester:Idle()
	local storage_err = self:GetStorageError()
	local is_auto_on = g_RoverAIResearched and self:IsAutoModeEnabled()
	--auto rovers stop only if no place for waste rock piles
	if is_auto_on and storage_err == self.waste_pile_err then
		self:SetCommandKeepQueue("OperationInterrupted", storage_err)
		return
	end
	RCTransport.Idle(self)
end

function RCHarvester:GetAutoGatherDeposits()
	return {"TerrainDepositConcrete", "SurfaceDepositMetals", "SurfaceDepositConcrete", "SurfaceDepositPolymers", "SurfaceDepositPreciousMinerals"}
end

function RCHarvester:Automation_Gather()
	local unreachable_objects = self:GetUnreachableObjectsTable()
	local deposit = self:MapFindNearest(self, "map", self:GetAutoGatherDeposits(),
											function(d)
												local grp = IsKindOf(d, "TerrainDepositConcrete") and d or d:GetDepositGroup()
												if grp and (grp.auto_rovers or 0) >= max_auto_rovers_per_pickup then
													return false
												end
												return grp and not unreachable_objects[grp] or not grp and not unreachable_objects[d]
											end)
	if deposit then
		if self:HasPath(deposit, self.work_spot_deposit) then
			if IsKindOf(deposit, "TerrainDepositConcrete") then
				deposit.auto_rovers = (deposit.auto_rovers or 0) + 1
				self:PushDestructor(function(self)
					deposit.auto_rovers = deposit.auto_rovers - 1
				end)
				self:SetCommand("Harvest", deposit)
			else
				local grp = deposit:GetDepositGroup()
				if grp then
					grp.auto_rovers = (grp.auto_rovers or 0) + 1
					self:PushDestructor(function(self)
						grp.auto_rovers = grp.auto_rovers - 1
					end)
				end
				
				self:SetCommand("PickupResource", deposit.transport_request, nil, "goto_loading_complete")
			end
		else
			unreachable_objects[deposit:HasMember("GetDepositGroup") and deposit:GetDepositGroup() or deposit] = true
		end
	end
end

function RCHarvester:CanHarvest(deposit)
	deposit = deposit or self.found_deposit
	return IsValid(deposit) and deposit:GetAmount() > 0 and deposit.resource == self.exploitation_resource and not self:GetStorageError()
end

function RCHarvester:MoveProc()
	local deposit = self.found_deposit
	if not self:CanHarvest(deposit) then
		return
	end
	local blocked_counter = 0
	while true do
		if not IsValid(deposit) then
			return 
		end
		local pos = deposit:GetRandDepositPos()
		if not pos then
			return
		end
		self.harvest_enable = true
		local success = self:Goto(pos)
		self.harvest_enable = false
		if success then
			break
		end
		blocked_counter = blocked_counter + 1
		if blocked_counter == 3 then
			print("Harvester stuck!")
			return
		end
	end
	Wakeup(self.harvest_thread)
	return true
end

RoverCommands.Harvest = T(10345, "Harvesting")

function RCHarvester:Harvest(deposit)
	self:PushDestructor(self.HarvestDstr)
	deposit.auto_rovers = (deposit.auto_rovers or 0) + 1
	self.found_deposit = deposit
	self.harvest_terrain_type_idx = GetTerrainTextureIndex(self.harvest_terrain_type)
	self.harvest_thread = CreateGameTimeThread(function(self)
		while true do
			self:HarvestProc()
			WaitWakeup(self:Random(333, 999))
		end
	end, self)
	while self:MoveProc() do
	end
	self:PopAndCallDestructor()
end

function RCHarvester:FindNextRouteSource()
	return self:MapFindNearest(self, self, "hex", RCTransport_AutoRouteRadius, "TerrainDeposit", "SurfaceDeposit", "ResourceStockpile", "ResourcePile", "StorageDepot", ResourceSourcesRoute_func, self)
end

function RCHarvester:ProcessRouteObj(obj, amount)
	if IsKindOf(obj, "TerrainDeposit") then
		self:Harvest(obj)
	else
		return RCTransport.ProcessRouteObj(self, obj, amount)
	end
end


----

DefineClass.RCHarvesterBuildingBase = {
	__parents = { "BaseRoverBuilding" },
	rover_class = "RCHarvester",
	unlock_tech = "RoverPrinting",
	check_supply = "RCHarvester",
}

----

if Platform.editor then
	
function OnMsg.GatherFXActions(list)
	list[#list + 1] = "Harvest"
end

function OnMsg.GatherFXActors(list)
	list[#list + 1] = "RCHarvester"
end
	
end