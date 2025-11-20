UndefineClass('RCDriller')

DefineClass.RCDriller = {
	__parents = {  "BaseRover", "WasteRockMovableProducer" },

	entity = "RoverRussiaDriller",
	SelectionClass = "RCDriller",
	--ui
	display_name = T(10211, "RC Driller"),
	display_name_pl = T(12074, "RC Drillers"),
	description = T(10336, "Remote-controlled vehicle that extracts Metals and Rare Metals from underground deposits. Drilling wastes 50% of the production."),
	display_icon = "UI/IconsRemaster/Buildings/rover_driller.tga",
	
	pin_rollover = T(10336, "Remote-controlled vehicle that extracts Metals and Rare Metals from underground deposits. Drilling wastes 50% of the production."),
	encyclopedia_id = "RCDriller",

	palette = { "mining_accent_1", "rover_base", "rover_dark", "none" },
	
	malfunction_start_state = "malfunction",
	malfunction_idle_state = "malfunctionIdle",
	malfunction_end_state = "malfunctionEnd",
	
	exploitation_resource = "",
	exploitation_radius = 4,
	
	production_per_day = 20000,
	deposit_lost_pct = 50,
	stock_pile = false,
	stock_pile_err = T(10337, "<red>No available space to unload resources</red>"),
	clear_request_flags = false,
	deposit_found = false,
	drill_time = false,
	no_place_for_unload = false,
	anim_moments_thread = false,
	
	environment_entity = {
		base = "RoverRussiaDriller",
		Asteroid = "RoverFlyingRussiaDriller",
	},
}

function RCDriller:Done(done_map)
	DeleteThread(self.anim_moments_thread)
	if done_map then return end
	self:Finalize()
end

function RCDriller:Finalize()
end

function RCDriller:Dead(reason)
	self:Finalize()
	return RCTransport.Dead(self, reason)
end

function RCDriller:Idle()
	self:Gossip("Idle")
	self:SetState("idle")
	Halt()
end

function RCDriller:IsDrilling()
	local state = self:GetStateText()
	return state == "workStart" or state == "workIdle"
end

function RCDriller:DrillDstr()
	self.deposit_found = false
	if IsValid(self) and self:CanBeControlled() and self:IsDrilling() then
		Sleep(self:TimeToAnimEnd())
	end
	PlayFX("Drill", "end", self)
	if IsValid(self) and self:CanBeControlled() and self:IsDrilling() then
		PlayFX("Close", "start", self)
		self:PlayState("workEnd")
		if IsValid(self) and self:CanBeControlled() and self:IsDrilling() then
			self:SetState("idle")
		end
	end
	self:PlaceWasteRock()
	self.drill_time = false
	self:ReleaseStockpile()
	DeleteThread(self.anim_moments_thread)
end

function RCDriller:DrillProc()
	local deposit = self.deposit_found
	if not IsValid(deposit) or not self:CanExploit(deposit) then
		return
	end
	local stock_pile = self:GetStockile(deposit.resource)
	if not stock_pile then
		self:SetCommandKeepQueue("OperationInterrupted", self.stock_pile_err)
		return
	end
	if self.waste_rock >= self.waste_rock_storage and not self:PlaceWasteRock() then
		self:SetCommandKeepQueue("OperationInterrupted", self.waste_pile_err)
		return
	end
	if not self.drill_time then
		PlayFX("Open", "start", self)
		self:PlayState("workStart")
		self:SetState("workIdle")
		PlayFX("Drill", "start", self)
		if not IsValidThread(self.anim_moments_thread) then
			self.anim_moments_thread = TrackAllMoments(self, "Drill")
		end
	else
		local deposit_multipler = deposit:GetQualityMultiplier()
		local production = MulDivRound(self.production_per_day, GameTime() - self.drill_time, const.DayDuration)
		production = MulDivRound(production, deposit_multipler, 100)
		production = deposit:TakeAmount(production)
		if production > 0 then
			production = Max(1, MulDivRound(production, self.deposit_lost_pct, 100))
			Msg("ResourceExtracted", deposit.resource, production)
			stock_pile:AddResourceAmount(production)
			local new_waste_rock = CalcWasteRockAmount(production, deposit.resource, deposit.grade)
			self.waste_rock = self.waste_rock + new_waste_rock
		end
	end
	self.drill_time = GameTime()
	return true
end

RoverCommands.Drill = T(10491, "Extracting Resources")

function RCDriller:Drill(deposit, pos)
	if not pos then
		if HexAxialDistance(deposit, self) <= self.exploitation_radius then
			pos = self:GetPos()
		else
			pos = self:GetMap():GetRandomPassablePoint(deposit, 3 * const.HexHeight, 0, self:Random(), self.pfclass)
			if not pos then
				return
			end
		end
	end
	while true do
		self:Goto(pos)
		if HexAxialDistance(deposit, self) > self.exploitation_radius then
			return
		end
		self.deposit_found = deposit
		self:PushDestructor(self.DrillDstr)
		while true do
			if not self:DrillProc() then
				self:PopAndCallDestructor()
				return
			end
			Sleep(1000)
		end
	end
end

function RCDriller:ReleaseStockpile()
	local stock = self.stock_pile
	if not IsValid(stock) then
		return
	elseif stock:GetStoredAmount() <= 0 or not stock.supply_request then
		DoneObject(stock)
	else
		stock.destroy_when_empty = true
		if self.clear_request_flags then
			stock.supply_request:ClearFlags(const.rfWaitToFill)
		end
	end
	self.clear_request_flags = false
	self.stock_pile = false
end

function RCDriller:GetStockile(resource)
	local pile = self.stock_pile
	if IsValid(pile) and pile.resource == resource and pile:GetEmptyStorage() > 0 then
		return pile
	end
	self:ReleaseStockpile()
	local map = self:GetMap()
	pile = self:MapFindNearest(self, self, "hex", 4, "ResourceStockpile", function(pile)	return pile:GetEmptyStorage() > 0 and pile.resource == resource and not pile:GetParent() end)
	if not pile then
		local result
		local forward = RotateRadius(const.HexSize, self:GetAngle(), self:GetPos())
		local q, r = WorldToHex(forward)
		result, q, r = TryFindStockpileDumpSpotIn(map, q, r, self:GetAngle(), HexSurroundingsCheckShapeLarge)
		if not result then
			return false
		end
		pile = PlaceResourceStockpile_InstantIn(map, point(HexToWorld(q, r)), resource, 0, self:GetAngle() - 90 * 60, false)
	end
	CreateGameTimeThread(function(self)
		local pile = self.stock_pile
		if IsValid(pile) and pile.supply_request and not pile.supply_request:IsAnyFlagSet(const.rfWaitToFill) then
			self.clear_request_flags = true
			pile.supply_request:AddFlags(const.rfWaitToFill)
		end
	end, self)
	self.stock_pile = pile
	return pile
end

function RCDriller:GetNearbyDeposit(center, hexradius)
	local depo_area = center or self
	local depo_hexrad = hexradius or self.exploitation_radius
	local depo_filter = function(obj, self)
		return self:CanExploit(obj)
	end
	return self:MapFindNearest(self, depo_area, "hex", depo_hexrad, "SubsurfaceDeposit", depo_filter, self)
end

function RCDriller:CanExploit(despoit)
	if despoit:GetDepth() >= 2 then
		return
	end
	local res = despoit.resource
	if res ~= "Metals" and res ~= "PreciousMetals" and res ~= "PreciousMinerals" then
		return
	end
	--[[
	if despoit.amount <= despoit.max_amount / 2 then
		return
	end
	--]]
	return true
end

function RCDriller:ResolveObjAt(pos, interaction_mode)
	local hexradius = interaction_mode == "drill" and self.exploitation_radius or 1
	return self:GetNearbyDeposit(pos, hexradius)
end

function RCDriller:CanInteractWithObject(obj, interaction_mode)
	if (interaction_mode or "drill") == "drill" then
		if IsKindOf(obj, "SubsurfaceDeposit") and self:CanExploit(obj) then
			return true,  T{10492, "<UnitMoveControl('actionMoveInteract', interaction_mode)> Extract <resource(res)> <res_icon>", self,res = obj.resource, res_icon = TLookupTag("<icon_" .. obj.resource .. ">")}
		end
	end
	return BaseRover.CanInteractWithObject(self, obj, interaction_mode)
end

function RCDriller:InteractWithObject(obj, interaction_mode, pos)
	if (interaction_mode or "drill") == "drill" then
		if IsKindOf(obj, "SubsurfaceDeposit") and self:CanExploit(obj) then
			SetUnitControlInteractionMode(self, false)
			GetCommandFunc(self)(self, "Drill", obj, interaction_mode == "drill" and pos)
			return true
		end
	end
	return BaseRover.InteractWithObject(self, obj, interaction_mode)
end

function RCDriller:ToggleDrillMode()
	local unit_ctrl_dlg = GetInGameInterfaceModeDlg() or empty_table
	if unit_ctrl_dlg.unit ~= self
	or not self:CanBeControlled()
	or terminal.IsKeyPressed(const.vkC) then --ignore the button while c is down
		return
	end
	local mode = unit_ctrl_dlg.interaction_mode ~= "drill" and "drill" or false
	SetUnitControlInteractionMode(self, mode)
	if mode then
		unit_ctrl_dlg:SetFocus(true)
	end
	RebuildInfopanel(self)
end

function RCDriller:ToggleDrillMode_Update(button)
	local to_mode = self.interaction_mode ~= "drill"
	button:SetEnabled(self:CanBeControlled())
	button:SetIcon(to_mode and "UI/IconsRemaster/IPButtons/drill.tga" or "UI/IconsRemaster/IPButtons/cancel.tga")
	button:SetRolloverImageColor(to_mode and "blue" or "green")
	button:SetRolloverTitle(T(10338, "Drill"))
	button:SetRolloverText(T(10339, "Give command to Drill an underground deposit for Metals or Rare Metals."))
	button:SetRolloverHint(to_mode and T(10340, "<left_click> Select drill mode") or T(10341, "<left_click> on a depsoit to drill it  <right_click> Cancel"))
	button:SetRolloverHintGamepad(to_mode and T(10342, "<ButtonA> Select drill mode") or T(7512, "<ButtonA> Cancel"))
end

----

DefineClass.RCDrillerBuildingBase = {
	__parents = { "BaseRoverBuilding" },
	rover_class = "RCDriller",
	unlock_tech = "RoverPrinting",
	check_supply = "RCDriller",
}

----

DefineClass.WasteRockMovableProducer = {
	__parents = {  "Object" },
	waste_rock_storage = 1000,
	waste_rock = 0,
	waste_pile = false,
	waste_pile_err = T(10343, "<red>No available space found to unload Waste Rock</red>"),
}

function WasteRockMovableProducer:PlaceWasteRock()
	local amount = Min(self.waste_rock_storage, self.waste_rock)
	if amount > 0 then
		amount, self.waste_pile = PlaceWasteRockAround(self, amount, self.waste_pile)
		if amount == 0 then
			return
		end
		self.waste_rock = self.waste_rock - amount
	end
	return true
end

----

if Platform.editor then

function OnMsg.GatherFXActions(list)
	list[#list + 1] = "Drill"
end

function OnMsg.GatherFXActors(list)
	list[#list + 1] = "RCDriller"
end

end