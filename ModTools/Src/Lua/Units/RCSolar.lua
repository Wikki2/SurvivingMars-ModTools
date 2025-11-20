UndefineClass('RCSolar')

DefineClass.RCSolar = {
	__parents = {  "RCRover", "SolarPanelBase", "ComponentAttach" },
	
	properties = {
		{ template = true, id = "electricity_production", name = T(11016, "Power production"), category = "Power Production", editor = "number", default = 30000, help = Untranslated("This is the amount produced per hour."), modifiable = true },
	},
	
	entity = "RoverChinaSolarRC",
	SelectionClass = "RCSolar",
	--ui
	display_name = T(10217, "RC Generator"),
	display_name_pl = T(12077, "RC Generators"),
	description = T(10219, "Remote-controlled vehicle that transports, controls and repairs Drones. During the day, it can gather Power via its solar panel to act as a Power producer if connected to a network. The solar panel closes during Dust Storms."),
	display_icon = "UI/IconsRemaster/Buildings/rover_solar.tga",
	
	pin_rollover = T(10417, "<description><newline><newline>Current status: <ui_command><newline><DronesStatusText><newline><left>Drones<right><drone(DronesCount)>"),
	pin_summary2 = T(4479, "<DronesCount><icon_Drone_small>"),
	encyclopedia_id = "RCSolar",

	palette = { "rover_base", "rover_accent", "rover_dark", "none" },
	
	panel_x = false,
	panel_y = false,
	panel_obj = false,
	panel_thread = false,
	charging_cable = false,
	production_lifetime = 0,
	suspended = false,
	electricity = false,
	priority = 3, --we are an important electricity consumer
	
	environment_entity = {
		base = "RoverChinaSolarRC",
		Asteroid = "RoverFlyingChinaSolarRC",
	},
}

function RCSolar:Init()
	self.panel_obj = PlaceObjectIn("RoverChinaSolarPanel", self)
	self:Attach(self.panel_obj, self:GetSpotBeginIndex("Panel"))
	self.panel_thread = CreateGameTimeThread(function(self)
		while true do
			self:SolarProc()
			Sleep(333)
		end
	end, self)
end


function RCSolar:Done(done_map)
	DeleteThread(self.panel_thread)
	if done_map then return end
	self:Finalize()
end

function RCSolar:CanBeOpened()
	if HasDustStorm(self:GetMap()) and not IsObjInDome(self) then
		return false
	end
	if ObjectIsInEnvironment(self, "Underground") then
		return false
	end
	return SolarPanelBase.CanBeOpened(self)
end

function RCSolar:SetSuspended(suspended, reason)
end

function RCSolar:Finalize()
	DeleteThread(self.panel_thread)
	self:SetCharging(false)
	if IsValid(self.panel_obj) then
		self.panel_obj:SetState("malfunctionIdle")
	end
	RCRover.Finalize(self)
end

function RCSolar:Dead(reason)
	self:Finalize()
	return RCRover.Dead(self, reason)
end

function RCSolar:IsOpened()
	local panel = self.panel_obj
	local state = IsValid(panel) and panel:GetStateText()
	return state == "chargeIdle" or state == "chargeStart"
end

function RCSolar:SolarProc()
	local panel = self.panel_obj
	WaitWakeup(panel:TimeToAnimEnd())
	while true do
		local state = panel:GetStateText()
		local x, y = self:GetVisualPosXYZ()
		local end_state, trans_state, trans_fx
		local control = self:CanBeControlled()
		local charging
		if x == self.panel_x and y == self.panel_y and control then
			self:UpdateProduction()
			charging = self.electricity_production > 0
		else
			self.panel_x = x
			self.panel_y = y
		end
		if charging then
			end_state, trans_state, trans_fx = "chargeIdle", "chargeStart", "Open"
		elseif self:IsMalfunctioned() then
			end_state = "malfunctionIdle"
			trans_state = state == "chargeIdle" and "malfunctionStart"
		else
			end_state, trans_state, trans_fx = "idle", "chargeEnd", "Close"
		end
		if state == end_state then
			return
		end
		if not charging then
			self:SetCharging(false)
		end
		if trans_state and state ~= trans_state then
			panel:SetState(trans_state)
			if trans_fx then
				PlayFX(trans_fx, "start", panel)
			end
			WaitWakeup(panel:TimeToAnimEnd())
		end
		if control == self:CanBeControlled() then
			panel:SetState(end_state)
			if charging then
				self:SetCharging(true)
			end
			return
		end
	end
end

function RCSolar:Malfunction()
	Wakeup(self.panel_thread)
	RCRover.Malfunction(self)
end

function RCSolar:ShowUISectionElectricityGrid()
	return self.electricity
end

function RCSolar:ShowUISectionElectricityProduction()
	return true
end

function RCSolar:SetCharging(charging)
	local cable
	if charging then
		cable = self.charging_cable
		if not IsValid(cable) then
			cable = self:GetCableNearby()
		end
	end
	local old_grid = self.electricity and self.electricity.grid or false
	local new_grid = cable and cable.electricity.grid or false
	if old_grid == new_grid then
		return
	end
	if not self.charging_cable and cable then
		PlayFX("Working", "start", self.panel_obj)
	elseif self.charging_cable and not cable then
		PlayFX("Working", "end", self.panel_obj)
	end
	self.charging_cable = cable
	if old_grid then
		old_grid:RemoveElement(self.electricity)
	end
	if not new_grid then
		self.production_lifetime = self.production_lifetime + self.electricity.production_lifetime
		self.electricity = false
	else
		if not self.electricity then
			self.electricity = NewSupplyGridProducer(self)
			self.electricity:SetProduction(self.electricity_production)
		end
		new_grid:AddElement(self.electricity)
	end
	if SelectedObj == self then
		ReopenSelectionXInfopanel()
	end
end

function RCSolar:GetUIPowerProduction()
	return self.electricity and self.electricity.production or 0
end

function RCSolar:GetUIPowerProductionToday()
	return self.electricity and self.electricity.production_today or 0
end

function RCSolar:GetUIPowerProductionLifetime()
	return self.production_lifetime + (self.electricity and self.electricity.production_lifetime or 0)
end

function RCSolar:GetUIWarning()
	local reason = BaseRover.GetUIWarning(self)
	if reason then 
		return reason 
	end
	if HasDustStorm() then
		return NotWorkingWarning.SuspendedDustStorm.Text
	elseif not self:CanBeOpened() then
		return T(443, "Not producing Power during the night")
	end
end

RoverCommands.ChargeGrid = T(10350, "<green>Charging Power grid</green>")
local dest_tolerance = 4
function RCSolar:ChargeGrid(target_cable)
	assert(IsKindOf(target_cable, "ElectricityGridElement"))
	if not IsValid(target_cable) then return end
	self:Goto(target_cable:GetPos())
	if IsValid(target_cable) and IsValid(self) and HexAxialDistance(target_cable, self) <= dest_tolerance then
		self.charging_cable = target_cable
	end
end

function RCSolar:OnModifiableValueChanged(prop)
	if prop == "electricity_production" and self.electricity then
		self.electricity:SetProduction(self.electricity_production)
	end
end

function RCSolar:ToggleChargeMode()
	local unit_ctrl_dlg = GetInGameInterfaceModeDlg() or empty_table
	if unit_ctrl_dlg.unit ~= self
	or not self:CanBeControlled()
	or terminal.IsKeyPressed(const.vkC) then --ignore the button while c is down
		return
	end
	local mode = unit_ctrl_dlg.interaction_mode ~= "charge" and "charge" or false
	SetUnitControlInteractionMode(self, mode)
	if mode then
		unit_ctrl_dlg:SetFocus(true)
	end
	RebuildInfopanel(self)
end

function RCSolar:ToggleChargeMode_Update(button)
	local to_mode = self.interaction_mode ~= "charge"
	button:SetEnabled(self:CanBeControlled())
	button:SetIcon(to_mode and "UI/IconsRemaster/IPButtons/charge.tga" or "UI/IconsRemaster/IPButtons/cancel.tga")
	button:SetRolloverImageColor(to_mode and "blue" or "green")
	button:SetRolloverTitle(T(10351, "Connect"))
	button:SetRolloverText(T(10352, "Connect the vehicle to a Power Grid and charge it with Power during daytime."))
	button:SetRolloverHint(to_mode and T(10353, "<left_click> Select connect mode") or T(10354, "<left_click> on a cable to connect to the Power grid<right_click> Cancel"))
	button:SetRolloverHintGamepad(to_mode and T(10355, "<ButtonA> Select connect mode") or T(7512, "<ButtonA> Cancel"))
end

function RCSolar:CanInteractWithObject(obj, interaction_mode)
	if not IsValid(obj) or not self:CanBeControlled() then return false end
	if interaction_mode == false or interaction_mode == "charge" then
		if IsKindOf(obj, "ElectricityGridElement") and not IsKindOf(obj, "ConstructionSite") then
			return true, T{10356, "<UnitMoveControl('actionMoveInteract',interaction_mode)> Connect", self}  --ChargeGrid
		end
	end
	return RCRover.CanInteractWithObject(self, obj, interaction_mode)
end

function RCSolar:InteractWithObject(obj, interaction_mode)
	if not IsValid(obj) or not self:CanBeControlled() then return false end
	
	if interaction_mode == false or interaction_mode == "charge" then
		if IsKindOf(obj, "ElectricityGridElement") and not IsKindOf(obj, "ConstructionSite") then
			self:SetCommand("ChargeGrid", obj, false, true)
			SetUnitControlInteractionMode(self, false) --toggle button
			return
		end
	end
	
	return RCRover.InteractWithObject(self, obj, interaction_mode)
end

function RCSolar:AddToLabels()
	RCRover.AddToLabels(self)
	self.city:AddToLabel("SolarPanelBase", self)
end

function RCSolar:RemoveFromLabels()
	RCRover.RemoveFromLabels(self)
	self.city:RemoveFromLabel("SolarPanelBase", self)
end

--define SupplyGrid object callbacks, so we don't assert.
function RCSolar:SetStorageState(supply_resource, state)
end

function RCSolar:ProduceSupply(resource, amount)
end

function RCSolar:ConsumeSupply(resource, amount)
end

function RCSolar:UpdateVisuals(resource)
end

function RCSolar:UpdateAttachedSigns()
end

----

DefineClass.RoverChinaSolarPanel = {
	__parents = { "ComponentAttach" },
}

----

DefineClass.RCSolarBuildingBase = {
	__parents = { "BaseRoverBuilding" },
	rover_class = "RCSolar",
	unlock_tech = "RoverPrinting",
	check_supply = "RCSolar",
}

----

if Platform.editor then

function OnMsg.GatherFXActors(list)
	list[#list + 1] = "RCSolar"
	list[#list + 1] = "RoverChinaSolarPanel"
end

end