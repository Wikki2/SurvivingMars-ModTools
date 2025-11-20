DefineClass.Recharger = { --common stuff for rover and recharge station.
	__parents = { "Object" },
	
	drones_in_queue_to_charge = false,
	drone_charged = false,
	drone_enter_pos = false,
	charging_progress = 0,
	charging_time_left = false,
	
	pulse_thread = false,
	can_pulse_recharge = true,
	city = false,
}

function Recharger:Init()
	self.drones_in_queue_to_charge = {}
end

function Recharger:GameInit()
	self.city = self.city or UICity
	if self.city.colony:IsTechResearched("WirelessPower") then
		self:StartAoePulse()
	end
end

-- set to true when the tech "WirelessPower" is researched
GameVar("g_WirelessPower", false)

function Recharger:Done()
	DeleteThread(self.pulse_thread)
	self.pulse_thread = false
end

function Recharger:StartAoePulse()
	if not g_WirelessPower or self.pulse_thread or not self.can_pulse_recharge then
		return
	end
	
	self.pulse_thread = CreateGameTimeThread(RechargerAoePulse, self)
end

function Recharger:QueueDrone(drone)
	self.drones_in_queue_to_charge[#self.drones_in_queue_to_charge + 1] = drone
	drone.queued_at_recharger = self
end

function Recharger:DroneExitQueue(drone)
	table.remove_entry(self.drones_in_queue_to_charge, drone)
	drone.queued_at_recharger = false
end

function Recharger:IsRechargerWorking()
	return self.working
end

local recharger_pulse_tick = 1000
local recharger_started = false
local function recharger_proc(drone, recharger)
	local battery_max = drone.battery_max
	if drone.battery >= battery_max*3/4 then
		return
	end
	recharger_started = true
	--fx
	PlayFX("DroneRechargeCoilArc", "start", recharger, drone)
	--actual recharge
	drone.battery = battery_max
	local command = drone.command
	if command == "EmergencyPower" or command == "Charge" or command == "NoBattery" then
		drone:SetCommand("Idle")
	end
end

--can be in bldupdate, but then the update timer needs to be real low even when tech is not researched :/
function RechargerAoePulse(self)
	Sleep(AsyncRand(recharger_pulse_tick))
	while IsValid(self) and self.working do
		recharger_started = false
		self:MapForEach(self, "hex", TechDef.WirelessPower.param1, "Drone", recharger_proc, self)
		if recharger_started then
			PlayFX("DroneRechargePulse", "start", self)
		end
		Sleep(recharger_pulse_tick)
	end
	self.pulse_thread = false
end

local drone_notification_range = 60*guim
local notifying_recharger = false

function Recharger:NotifyDronesOnRechargeStationFree()
	if IsValid(self) and #self.drones_in_queue_to_charge <= 0 then 
		--only notify if there are not drones currently in queue, and if we didnt just die.
		notifying_recharger = self
		local filter = function(drone)
				return drone.command == "EmergencyPower" and 
					(IsValid(drone.queued_at_recharger) and notifying_recharger ~= drone.queued_at_recharger or 
					(IsValid(drone.going_to_recharger) and 
					drone.going_to_recharger:GetDist2D(drone) > 2 * notifying_recharger:GetDist2D(drone)))
		end
		local drone = self:MapFindNearest(self, self, drone_notification_range, "Drone", filter)
		notifying_recharger = false
		if drone then
			drone:ResetEmergencyPowerCommand(self)
		end
	end
end

DefineClass.RechargeStationBase = {
	__parents = { "Recharger", "ElectricityConsumer", "OutsideBuildingWithShifts" },
	platform = false,
	hub = false, -- points to member if charging station is part of DroneHub complex
}

function RechargeStationBase:GameInit()
	self.platform = self:GetAttach("RechargeStationPlatform")
	self.force_fx_work_target = self.platform
end

function RechargeStationBase:DroneCanApproach(drone, resource)
	return drone:CanReachBuildingSpot(self, resource == "charge" and "Drone" or "Workdrone")
end

function RechargeStationBase:DroneApproach(drone, resource)
	return drone:GotoBuildingSpot(self, resource == "charge" and "Drone" or "Workdrone")
end

function RechargeStationBase:SetPlatformState(state)
	self.platform:SetState(state)
	if state == "chargingEnd" then
		self.platform:NightLightDisable()
	else
		self.platform:NightLightEnable()
	end
end

function RechargeStationBase:LeadIn(drone)
	self.drone_charged = drone
	self.drone_enter_pos = drone:GetPos()
	RebuildInfopanel(self)
	
	PlayFX("RechargeStation", "start", self, drone)
	self:SetPlatformState( "chargingStart" )
	local angle = CalcOrientation( self:GetPos(), drone:GetPos() )
	self.platform:SetAngle( angle - self:GetAngle(), 600 )
	drone:Face(self.platform, 200)
	
	drone:StartFX("EmergencyRecharge")
	
	local enter_time = GetAnimDuration(drone:GetEntity(), "chargingStationEnter")
	drone:SetPos(self.platform:GetPos(), enter_time)
	drone:PlayState( "chargingStationEnter")
	drone:PlayState( "chargingStationAttach")
	
	if IsValid(self) and IsValid(drone) then
		PlayFX("RechargeStationPlatform", "start", self.platform, drone)
	end
end

function RechargeStationBase:LeadOut(drone)
	drone:StopFX()
	PlayFX("RechargeStation", "end", self, drone)
	PlayFX("RechargeStationPlatform", "end", self.platform, drone)
	if IsValid(self) then --station can be salvaged -> 0118540
		self:SetPlatformState("chargingEnd")
	end
	local exit_time = GetAnimDuration(drone:GetEntity(), "chargingStationExit")
	drone:PlayState("chargingStationDetach")
	drone:SetPos(self.drone_enter_pos, exit_time)
	drone:PlayState("chargingStationExit")
	
	self.drone_charged = false
	RebuildInfopanel(self)
	return true
end

function RechargeStationBase:AttachSign(...)
	if self.hub then return end
	BaseBuilding.AttachSign(self, ...)
end
---------------------UI data---------------
function RechargeStationBase:GetWorkMode()		
	return self.drone_charged and T{684, "Charging<right><percent(charging_progress)>", self} or T(685, "Waiting for Drones")
end

function RechargeStationBase:OnSetWorking(working)
	if working then
		self:StartAoePulse()
		self:NotifyDronesOnRechargeStationFree()
	end
	ElectricityConsumer.OnSetWorking(self, working)
	OutsideBuildingWithShifts.OnSetWorking(self, working)
end

--Recharge station but not building, used by drone hub
DefineClass.NotBuildingRechargeStation = {
	__parents = { "Shapeshifter", "Recharger", },
	platform = false,
	hub = false, -- points to member if charging station is part of DroneHub complex
	working = true, -- totally not building though.
	
	DroneApproach = RechargeStationBase.DroneApproach,
	DroneCanApproach = RechargeStationBase.DroneCanApproach,
	LeadIn = RechargeStationBase.LeadIn,
	LeadOut = RechargeStationBase.LeadOut,
	AttachSign = RechargeStationBase.AttachSign,
	SetPlatformState = RechargeStationBase.SetPlatformState,
	
	fx_actor_class = "RechargeStation",
}

function NotBuildingRechargeStation:IsRechargerWorking()
	return self.hub.working
end

function NotBuildingRechargeStation:Done(done_map)
	if done_map then return end
	PlayFX("Working", "end", self, self.platform)
end