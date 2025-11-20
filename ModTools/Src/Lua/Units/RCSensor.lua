UndefineClass('RCSensor')

DefineClass.RCSensor = {
	__parents = { "RCRover", "ComponentAttach" },

	entity = "RoverEuropeCuriosityRC",
	SelectionClass = "RCSensor",
	--ui
	display_name = T(10220, "RC Seeker"),
	display_name_pl = T(12076, "RC Seekers"),
	description = T(10222, "Remote-controlled vehicle that transports, controls and repairs Drones. Acts as a Sensor Tower while idle."),
	display_icon = "UI/IconsRemaster/Buildings/rover_sensor.tga",
	
	pin_rollover = T(10222, "Remote-controlled vehicle that transports, controls and repairs Drones. Acts as a Sensor Tower while idle."),
	encyclopedia_id = "RCSensor",

	palette = { "rover_base", "rover_accent", "rover_dark", "none" },

	sensor_x = false,
	sensor_y = false,
	sensor_obj = false,
	sensor_thread = false,
	
	rover_enter_state = "roverEnter2",
	rover_exit_state = "roverExit2",
	
	environment_entity = {
		base = "RoverEuropeCuriosityRC",
		Asteroid = "RoverFlyingEuropeCuriosityRC",
	},
}

function RCSensor:Init()
	self.sensor_obj = PlaceObjectIn("RoverEuropeAntena", self)
	self:Attach(self.sensor_obj, self:GetSpotBeginIndex("Antena"))
	self.sensor_thread = CreateGameTimeThread(function(self)
		while true do
			self:SensorProc()
			WaitWakeup(333)
		end
	end, self)
end

function RCSensor:Done(done_map)
	DeleteThread(self.sensor_thread)
	if done_map then return end
	self:Finalize()
end

function RCSensor:Finalize()
	DeleteThread(self.sensor_thread)
	self:SetScanning(false)
	if IsValid(self.sensor_obj) then
		self.sensor_obj:SetState("malfunctionIdle")
	end
end

function RCSensor:Dead(reason)
	self:Finalize()
	return RCRover.Dead(self, reason)
end

function RCSensor:AddToLabels()
	RCRover.AddToLabels(self)
	self.city:AddToLabel("SensorTower", self.sensor_obj)
end

function RCSensor:RemoveFromLabels()
	RCRover.RemoveFromLabels(self)
	self.city:RemoveFromLabel("SensorTower", self.sensor_obj)
end

function RCSensor:SensorProc()
	local antenna = self.sensor_obj
	WaitWakeup(antenna:TimeToAnimEnd())
	while true do
		local state = antenna:GetStateText()
		local x, y = self:GetVisualPosXYZ()
		local end_state, trans_state, trans_fx
		local control = self:CanBeControlled()
		local scanning
		if self:IsMalfunctioned() then
			end_state = "malfunctionIdle"
			trans_state = state == "scanIdle" and "malfunctionStart"
		elseif x == self.sensor_x and y == self.sensor_y and control then
			end_state, trans_state, trans_fx = "scanIdle", "scanStart", "Open"
			scanning = true
		else
			end_state, trans_state, trans_fx = "idle", "scanEnd", "Close"
			self.sensor_x = x
			self.sensor_y = y
		end
		if state == end_state then
			return
		end
		if not scanning then
			self:SetScanning(false)
		end
		if trans_state and state ~= trans_state then
			antenna:SetState(trans_state)
			if trans_fx then
				PlayFX(trans_fx, "start", antenna)
			end
			WaitWakeup(antenna:TimeToAnimEnd())
		end
		if control == self:CanBeControlled() then
			antenna:SetState(end_state)
			if scanning then
				self:SetScanning(true)
			end
			return
		end
	end
end


function RCSensor:SetScanning(scanning)
	scanning = scanning or false
	local antenna = self.sensor_obj
	if antenna.working == scanning then
		return
	end
	antenna.working = scanning
	antenna:OnSetWorking(scanning)
	PlayFX("Working", scanning and "start" or "end", antenna)
end

function RCSensor:Malfunction()
	Wakeup(self.sensor_thread)
	RCRover.Malfunction(self)
end

function RCSensor:GetSensorTowerWorking()
	return self.sensor_obj:GetSensorTowerWorking()
end

function RCSensor:GetWorkingSensorTowersCount()
	return self.sensor_obj:GetWorkingSensorTowersCount()
end

function RCSensor:GetCurrentPredictionTime()
	return self.sensor_obj:GetCurrentPredictionTime()
end

----

DefineClass.RoverEuropeAntena = {
	__parents = { "ComponentAttach", "SensorTowerWorking" },
	working = false,
}

function RoverEuropeAntena:UpdateModifier()
end

function RoverEuropeAntena:GetBlackCubeProtectionRange()
	if IsKindOf(UIColony.mystery, "BlackCubeMystery") and UIColony:IsTechResearched("BlackCubesNegation") then
		local rover = self:GetParent()
		return rover.work_radius * const.GridSpacing
	end
	return 0
end

----

DefineClass.RCSensorBuildingBase = {
	__parents = { "BaseRoverBuilding" },
	rover_class = "RCSensor",
	unlock_tech = "RoverPrinting",
	check_supply = "RCSensor",
}

----

if Platform.editor then

function OnMsg.GatherFXActors(list)
	list[#list + 1] = "RCSensor"
	list[#list + 1] = "RoverEuropeAntena"
end

function OnMsg.GatherFXActions(list)
	list[#list + 1] = "Open"
	list[#list + 1] = "Close"
end

end