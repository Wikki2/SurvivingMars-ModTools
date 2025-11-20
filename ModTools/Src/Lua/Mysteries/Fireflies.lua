DefineClass.LightsMystery = {
	__parents = {"MysteryBase"},
	scenario_name = "Mystery 11",
	
	display_name = T(8938, "St. Elmo's Fire"),
	author = T(824924136009, "Ursula K. Le Guin"),
	rollover_text = T(8939, '"To light a candle is to cast a shadow."'),
	icon = "UI/Messages/elmos_fire_mystery_01.png",	
	challenge_mod = 40,
	order_pos = 8,
	
	spawn_fireflies = false, --when true spawn fireflies at night
	fireflies_caught = 0, --add 1 for each new firefly caught by a LightTrap
	fireflies_destroyed = 0,
	lighttrap_mode = "none", --if "free" the LightTrap generates Power while there're Fireflies inside (all fireflies are freed in the morning); if "destroy" each trapped firefly is destroyed and grants RPs
}

DefineClass.SinkholeBase = {
	__parents = { "Building", "Deposition" },
	
	flags = { efSelectable = true, },
	
	starting_fireflies = 2,
	first_night = true,
	fireflies = false,
	max_firefly_number = 10,
	water_seeking_radius = 400 * guim,
	building_update_time = 5000,
	spawned = false,
	display_icon = "UI/IconsRemaster/Buildings/sinkhole.png",
	-- !!!
	CustomDataType = "Sinkhole"
}

local firefly_building_spots = {
	"Firefly",
	"Firefly1",
	"Firefly2",
	"Firefly3",
	"Firefly4",
	"Firefly5",
	"Firefly6",
	"Firefly7"
}

local particle_spots = {
	"Particle",
	"Particle1",
	"Particle2"
}

local light_spots = {
	"Light",
	"Light1",
	"Light2"
}

local function AttachFireflyParticlesAndLights(obj, scale)
	local particles = {}
	local lights = {}
	for i = 1, obj.firefly_attach_count do
		local rand5 = SessionRandom:Random(5)
		if rand5 == 0 then
			obj.color = RGB(132, 128, 255)
		elseif rand5 == 1 then
			obj.color = RGB(128, 234, 255)
		elseif rand5 == 2 then
			obj.color = RGB(255, 82, 60)
			if obj.class == "Firefly" then
				obj.is_red = true
			end
		elseif rand5 == 3 then
			obj.color = RGB(255, 128, 185)
		elseif rand5 == 4 then
			obj.color = RGB(77, 136, 255)
		end
		
		local particle = AttachPartToObject(obj, "FireflyGlow_0" .. rand5 + 1, particle_spots[i])
		particle:SetScale(scale)
		
		local autolight_idx = obj:GetSpotBeginIndex(light_spots[i])
		local ann = GetSpotAnnotation(obj, autolight_idx)
		
		local light_type = obj.class == "FlowerLampSmall" and "SpotLight" or "PointLight"
		local light = AttachToObject(obj, light_type, light_spots[i])
		
		if obj:IsKindOf("FlowerLamp") then
			particle:SetVisible(false)
			light:SetVisible(false)
		end
		
		if obj.class == "Firefly" then
			light:SetAttenuationRadius(1000)
			if obj.is_red then
				light:SetIntensity(3)
			else
				light:SetIntensity(5)
			end
		elseif obj.class == "FlowerLampSmall" then
			light:SetAttenuationRadius(1000)
			light:SetIntensity(180)
			light:SetConeInnerAngle(10)
			light:SetConeOuterAngle(120)
		elseif obj.class == "FlowerLampMedium" then
			light:SetAttenuationRadius(2200)
			light:SetIntensity(30)
		end
		
		light:SetColor(obj.color)
		particles[#particles + 1] = particle
		lights[#lights + 1] = light
	end
	return particles, lights
end

function SinkholeBase:GameInit()
	local pts, dt, dtpts = TerrainDeposit_CountTiles(self:GetFlattenShape(), self)
	self:SetDepositionType(DepositionTypes[dt])
	self:SetDepositionScale(7)
	self:SetDepositionAxis(point(-4, -13, 126))
	self:SetDepositionFadeStart(72)
	self:SetDepositionFadeEnd(90)
	self:SetDepositionFadeCurve(46)
	self:SetDepositionAlphaStart(95)
	self:SetDepositionAlphaEnd(96)
	
	self.fireflies = {}
	self.fireflies_update_thread = false
	PlayFX("Spawn", "start", self)
end

function SinkholeBase:SpawnFirefly()
	if #self.fireflies >= self.max_firefly_number then
		return false
	end
	local firefly = Firefly:new({ sinkhole = self }, self:GetMap())

	local idx = GetRandomFireflySpot(self)
	firefly:SetPos(self:GetSpotPosXYZ(idx))
	firefly:SetAngle(self:GetSpotAngle2D(idx))

	table.insert(self.fireflies, firefly)
	firefly:SetCommand(false)
	return firefly
end

function SinkholeBase:TestSpawnFireflyAndGo()
	local ff = self:SpawnFirefly()
	if ff then
		ff:SetCommand("Start")
	end
end

function SinkholeBase:FindWaterSource()
	local query_filter = function(obj)
		if IsKindOf(obj, "LifeSupportGridElement") and obj.is_switch then
			return false
		end
		if IsKindOf(obj, "LightTrapBase") then
			return obj.working
		end
		if not IsValid(obj) or not obj.working or IsKindOf(obj, "ConstructionSite") then
			return false
		end
		if obj.water and obj.water.grid then
			local grid = obj.water.grid
			local production = grid.production and grid.production > 0
			local discharge = grid.discharge and grid.discharge > 0
			return (production or discharge)
		end
		return false
	end
	local arearadius = self.water_seeking_radius
	local objs
	if UIColony.mystery.lighttrap_mode == "free" then
		objs = self:MapGet(self, arearadius, "LightTrapBase", query_filter )
		if #objs == 0 then
			objs = self:MapGet(self, arearadius, "WaterStorage" , query_filter)
		end
	else
		objs = self:MapGet(self, arearadius, "LightTrapBase", "WaterStorage" , query_filter)
	end
	if #objs == 0 then
		objs = self:MapGet(self, arearadius, "MoistureVaporatorBase", query_filter)
	end
	
	if #objs == 0 then
		objs = self:MapGet(self, arearadius, "LifeSupportGridElement" , query_filter)
	end
	if #objs == 0 then
		return false
	end
	local water_source, idx = self.city:TableRand(objs)
	assert(water_source ~= nil)
	return water_source
end

function SinkholeBase:FirefliesStart()
	for _, firefly in ipairs(self.fireflies) do
		Sleep(2000)
		if IsValid(firefly) then
			-- NOTE: it is removed from self.fireflies on Firefly:Done()
			firefly:SetCommand("Start")
		end
	end
end

function SinkholeBase:FirefliesGoHome()
	for _, firefly in ipairs(self.fireflies) do
		Sleep(2000)
		if IsValid(firefly) then
			-- NOTE: it is removed from self.fireflies on Firefly:Done()
			firefly:SetCommand("GoHome")
		end
	end
end

function SinkholeBase:FirefliesChangeWaterSource()
	for _, firefly in ipairs(self.fireflies) do
		if firefly:IsWaterSourceValid() then
			if not IsKindOf(firefly.water_source, "LightTrapBase") then
				local production = firefly.water_source.water.grid.production and firefly.water_source.water.grid.production > 0
				local discharge = firefly.water_source.water.grid.discharge and firefly.water_source.water.grid.discharge > 0
				if not production and not discharge then
					firefly:SetCommand("Drain")
				end
			end
		else
			firefly:SetCommand("Drain")
		end
	end
end

function SinkholeBase:BuildingUpdate(delta, day, hour)
	if UIColony.mystery.spawn_fireflies then
		if hour == 22 or (self.first_night and (hour > 22 or hour < 4)) then
			if not self.spawned then
				self.spawned = true
				if UIColony.mystery.lighttrap_mode == "destroy" and #self.fireflies > 0 and UIColony.day % 3 == 0 then
					DoneObject(self.fireflies[1])
				end
				if self.first_night then
					self.first_night = false
					for i = 1, self.starting_fireflies do
						self:SpawnFirefly()
					end
				else
					local rand3 = self.city:Random(3)
					if rand3 == 1 and not UIColony.mystery.lighttrap_mode == "destroy" then
						self:SpawnFirefly()
					end
				end
				if not IsValidThread(self.fireflies_update_thread) then
					self.fireflies_update_thread = CreateGameTimeThread(self.FirefliesStart, self)
				end	
			end
		elseif hour == 4 then
			if self.spawned then
				if not IsValidThread(self.fireflies_update_thread) then
					self.fireflies_update_thread = CreateGameTimeThread(self.FirefliesGoHome, self)
					self.spawned = false
				end	
			end
		elseif self.spawned then
			if not IsValidThread(self.fireflies_update_thread) then
				self.fireflies_update_thread = CreateGameTimeThread(self.FirefliesChangeWaterSource, self)
			end
		end
	end
end

function GetRandomFireflySpot(building)
	if not IsValid(building) then 
		return false 
	end
	local rand8 = SessionRandom:Random(8)
	return building:GetSpotBeginIndex(firefly_building_spots[rand8 + 1])
end

DefineClass.Firefly = {
	__parents = { "Unit" },
	flags = { gofPriorityAnim = true, },

	entity = "Firefly",
	move_speed = 4000,
	name = false,
	display_name = T(8940, "Wisp"),
	display_name_pl = T(9684, "Wisps"),
	description = T(8941, "An anomalous object emitting a mysterious light."),
	sinkhole = false,
	water_source = false,
	water_dmg = 300,
	draining = false,
	init_with_command = false,
	firefly_attach_count = 1,
	is_red = false,
	prev_command = false,
}

function Firefly:Init()
	assert(self.sinkhole)
	assert(self.sinkhole:GetMap() == self:GetMap())
	self:SetVisible(false)
	self.particles, self.lights = AttachFireflyParticlesAndLights(self, 50)
	self:SetState("idle")
	self:SetMoveSpeed(self.move_speed)
end

function Firefly:GetDisplayName()
	return self.name and Untranslated(self.name) or self.display_name
end

function Firefly:Done(done_map)
	if done_map then return end
	if IsValid(self.sinkhole) then
		table.remove_entry(self.sinkhole.fireflies, self)
	end
	if IsValid(self.water_source) and IsKindOf(self.water_source, "LightTrap") then
		table.remove_entry(self.water_source.fireflies, self)
	end
end

function Firefly:DetachFromWaterSource()
	if self.draining then
		local light = self.lights[1]
		if self.is_red then
			light:SetIntensity(3)
		else
			light:SetIntensity(5)
		end
		if IsKindOf(self.water_source, "LightTrap") then
			table.remove_entry(self.water_source.fireflies, self)
			if #self.water_source.fireflies == 0 and self.water_source.working then
				self.water_source:SetWorkState("work_empty")
			end
			PlayFX("Release", "start", self)
			PlayFX("Release", "start", self.water_source)
			self:PlayState("lightTrapEnd")
			PlayFX("Release", "end", self.water_source)
			PlayFX("Release", "end", self)
			if UIColony.mystery.lighttrap_mode == "free" then
				if self.water_source.electricity_production == 0 then
					PlayFX("MakeElectricity", "end", self)
					PlayFX("MakeElectricity", "end", self.water_source)
				end
				self.water_source.el_prod_modifier:Change(#self.water_source.fireflies * 1000)
			end
		else
			PlayFX("DrainWater", "end", self)
			if IsKindOf(self.water_source, "WaterTankBase") then
				self:PlayState("waterTankEnd")
			elseif IsKindOf(self.water_source, "WaterTankLarge") then
				self:PlayState("waterTankLargeEnd")
			elseif IsKindOf(self.water_source, "MoistureVaporatorBase") then
				self:PlayState("moistureVaporatorEnd")		
			elseif IsKindOf(self.water_source, "LifeSupportGridElement") then
				if self.water_source.entity == "Tube" then
					self:PlayState("waterPipeEnd")
				else
					self:PlayState("waterPillarEnd")
				end
			end
			local water_element = self.water_source.water
			if water_element and water_element.consumption then
				local water_element = self.water_source.water
				if water_element.consumption > self.water_dmg then
					water_element:SetConsumption(water_element.consumption - self.water_dmg)
				else 
					local grid = water_element.grid
					grid:RemoveElement(water_element)
					water_element.variable_consumption = false
					water_element.consumption = false
					grid:AddElement(water_element)
				end
			end
		end
	end
end

function Firefly:IsWaterSourceValid()
	return self.water_source and IsValid(self.water_source) and self.water_source.working
end

-- Firefly commands

function Firefly:Start()
	self.prev_command = self.command
	self:PushDestructor(function (self)
		self:SetVisible(true)
		self:SetHierarchyEnumFlags(const.efSelectable)
		PlayFX("Emerge", "start", self, self.sinkhole)
		self:PlayState("spawn")
		self:SetCommand("Drain")
	end)	
	self:PopAndCallDestructor()
end

function Firefly:ExitImpassable(...)
	if self.draining then
		return
	end
	Unit.ExitImpassable(self, ...)
	if self.prev_command then
		self:SetCommand(self.prev_command)
	end
end

function Firefly:GoHome()
	self.prev_command = self.command
	self:PushDestructor(function(self)
		self:DetachFromWaterSource()
		self.draining = false
		local idx = GetRandomFireflySpot(self.sinkhole)
		if self:Goto_NoDestlock(self.sinkhole:GetSpotPos(idx)) then
			self:SetAngle(self.sinkhole:GetSpotAngle2D(idx))
			PlayFX("Dive", "start", self)
			self:PlayState("spawn", 1, const.eReverse)
			PlayFX("Emerge", "end", self, self.sinkhole)
			self:ClearHierarchyEnumFlags(const.efSelectable)
			self:SetVisible(false)
		end
	end)
	self:PopAndCallDestructor()
end

function Firefly:Drain(change_source)
	self.prev_command = self.command
	self:DetachFromWaterSource()
	
	assert(IsValid(self.sinkhole))
	if not IsValid(self.sinkhole) then
		DoneObject(self)
		return
	end
	
	self.water_source = self.sinkhole:FindWaterSource()

	self:SetVisible(true)
	self.draining = false
	local idx = GetRandomFireflySpot(self.water_source)
	if idx and self:IsWaterSourceValid() and self:Goto_NoDestlock(self.water_source:GetSpotPos(idx)) and self:IsWaterSourceValid() then
		local pos, angle, axis = self.water_source:GetSpotLoc(idx)
		self:SetAxis(axis)
		self:SetAngle(angle)
		self.draining = true
		local light = self.lights[1]
		if IsKindOf(self.water_source, "LightTrap") then
			PlayFX("Trap", "start", self.water_source)
			PlayFX("Trap", "start", self)
			self:PlayState("lightTrapStart")
			PlayFX("Trap", "end", self.water_source)
			PlayFX("Trap", "end", self)
			self:SetState("lightTrapIdle")
			if self.is_red then
				light:SetIntensity(20)
			else
				light:SetIntensity(40)
			end
			UIColony.mystery.fireflies_caught = UIColony.mystery.fireflies_caught + 1
			if UIColony.mystery.fireflies_caught % 10 == 0 then
				self.water_source.city:AddPrefabs("LightDecorationSmall", 1)
			end
			if UIColony.mystery.fireflies_caught % 30 == 0 then
				self.water_source.city:AddPrefabs("LightDecorationMedium", 1)
			end
			table.insert(self.water_source.fireflies, self)
			if UIColony.mystery.lighttrap_mode == "destroy" then
				self:SetCommand("Die")
				AddOnScreenNotification("Mystery11WispsKilled", nil, {points = 100})
			else
				if #self.water_source.fireflies == 1 then
					self.water_source:SetWorkState("contain_fireflies")
				end
				if UIColony.mystery.lighttrap_mode == "free" then
					if self.water_source.electricity_production == 0 then
						PlayFX("MakeElectricity", "start", self)
						PlayFX("MakeElectricity", "start", self.water_source)
					end
					self.water_source.el_prod_modifier:Change(#self.water_source.fireflies * 1000)
				end
			end
		else
			local water_element = self.water_source.water
			if water_element.consumption then
				water_element:SetConsumption(water_element.consumption + self.water_dmg)
			else
				local grid = water_element.grid
				grid:RemoveElement(water_element)
				water_element.variable_consumption = true
				water_element.consumption = self.water_dmg
				grid:AddElement(water_element)
			end
			PlayFX("Approach", "start", self)
			if IsKindOf(self.water_source, "WaterTankBase") then
				self:PlayState("waterTankStart")
				self:SetState("waterTankIdle")
			elseif IsKindOf(self.water_source, "WaterTankLarge") then
				self:PlayState("waterTankLargeStart")
				self:SetState("waterTankLargeIdle")
			elseif IsKindOf(self.water_source, "MoistureVaporatorBase") then
				self:PlayState("moistureVaporatorStart")
				self:SetState("moistureVaporatorIdle")
			elseif IsKindOf(self.water_source, "LifeSupportGridElement") then
				if self.water_source.entity == "Tube" then
					self:PlayState("waterPipeStart")
					self:SetState("waterPipeIdle")
				else
					self:PlayState("waterPillarStart")
					self:SetState("waterPillarIdle")
				end
			end
			if self.is_red then
				light:SetIntensity(10)
			else
				light:SetIntensity(20)
			end
			PlayFX("Approach", "end", self)
			PlayFX("DrainWater", "start", self)
		end
	else
		self.water_source = false
		while true do
			assert(IsValid(self.sinkhole))
			if not IsValid(self.sinkhole) then
				DoneObject(self)
				return
			end
			self:Goto_NoDestlock(GetRandomPassableAroundOnMap(self:GetMap(), self.sinkhole, 600*guim))
		end
	end
end

function Firefly:Die()
	self:PushDestructor(function(self)
		PlayFX("Kill", "start", self)
		PlayFX("Kill", "start", self.water_source)
		Sleep(100000)
		PlayFX("Kill", "end", self)
		PlayFX("Kill", "end", self.water_source)
		DoneObject(self)
		UIColony.mystery.fireflies_destroyed = UIColony.mystery.fireflies_destroyed + 1
		UIColony:AddResearchPoints(100)
	end)
	self:PopAndCallDestructor()
end
-- Firefly commands end

DefineClass.LightTrapBase = {
	__parents = { "LifeSupportConsumer", "ElectricityProducer" },
	firefly_seeking_radius = 400 * guim,
	water_consumption = 2000,
	electricity_production = 0,
	air_consumption = 0,
	building_update_time = const.HourDuration,
	work_state = "",
}

function LightTrapBase:Init()
	self.fireflies = {}
	self.consuming = true
	self.mode_selected = false
	self.el_prod_modifier = ObjectModifier:new{target = self, prop = "electricity_production"}
	self.water_cons = 0
	self.water_cons_modifier = ObjectModifier:new{target = self, prop = "water_consumption"}
end

function LightTrapBase:GameInit()
	self:SetConsumption(UIColony.hour < 5 or  UIColony.hour >= 21)
end

function LightTrapBase:BuildingUpdate(delta, day, hour)
	if hour == 21 then
		self:SetConsumption(true)
	elseif hour == 5 then
		self:SetConsumption(false)
	end
end

function LightTrapBase:OnSetWorking(working)
	Building.OnSetWorking(self, working)
	
	if working then		
		self:SetWorkState("work_empty")		
	else		
		self:SetWorkState("not_working")
	end
end

function LightTrapBase:SetWorkState(state)
	if self.work_state == state then
		return
	end
	
	if state == "work_empty" then
		if self.work_state == "contain_fireflies" then
			PlayFX("ContainFireflies", "end", self)
		end
		PlayFX("WorkEmpty", "start", self)
	elseif state == "contain_fireflies" then
		PlayFX("WorkEmpty", "end", self)
		PlayFX("ContainFireflies", "start", self)
	elseif state == "not_working" then
		if self.work_state == "contain_fireflies" then
			PlayFX("ContainFireflies", "end", self)
		end
		if self.work_state == "work_empty" then
			PlayFX("WorkEmpty", "end", self)
		end
	end

	self.work_state = state
end

function LightTrapBase:GetFireflies()
	return #self.fireflies
end

function LightTrapBase:SetConsumption(working)
	if working and not self.consuming then
		self.consuming = true
		self.water_cons_modifier:Change(0)
	end
	if not working and self.consuming then
		self.consuming = false
		self.water_cons_modifier:Change(-2000)
	end
	self:UpdateWorking()
end

function LightTrapBase:ShowUISectionElectricityProduction()
	return UIColony.mystery.lighttrap_mode == "free"
end

function LightTrapBase:ShowUISectionElectricityGrid()
	return UIColony.mystery.lighttrap_mode == "free"
end

function LightTrapBase:ShouldShowNotConnectedToPowerGridSign()
	if UIColony.mystery.lighttrap_mode == "free" then
		return ElectricityProducer.ShouldShowNotConnectedToPowerGridSign(self)
	else
		return false
	end
end

DefineClass.FlowerLamp = {
	__parents = { "Service" },
}

function FlowerLamp:GameInit()
	self.particles, self.lights = AttachFireflyParticlesAndLights(self, 20)
	if self:GetMap().NightLightsState then
		self:CreateGameTimeThread(function(self)
			for i = 1, self.firefly_attach_count do 
				self.particles[i]:SetVisible(true)
				self.lights[i]:SetVisible(true)
			end
			self:PlayState("opening")
			self:SetState("idleOpened")
		end, self)
	end
end

DefineClass.FlowerLampSmall = {
	__parents = { "FlowerLamp" },
	firefly_attach_count = 1,
}

DefineClass.FlowerLampMedium = {
	__parents = { "FlowerLamp" },
	firefly_attach_count = 3,
}

function SetLightTrapMode(mode)
	UIColony.mystery.lighttrap_mode = mode
	if UIColony.mystery.lighttrap_mode == "destroy" then
		local reward = 0
		for _, trap in ipairs(MainCity.labels.LightTrap) do
			reward = reward + #trap.fireflies * 100
			for i = #trap.fireflies, 1, -1 do
				trap.fireflies[i]:SetCommand("Die")
			end
			trap:SetWorkState("work_empty")
		end
		if reward > 0 then
			AddOnScreenNotification("Mystery11WispsKilled", nil, {points = reward})
		end
	elseif UIColony.mystery.lighttrap_mode == "free" then
		for _, trap in ipairs(MainCity.labels.LightTrap) do
			trap:UpdateAttachedSigns()
			trap.el_prod_modifier:Change(#trap.fireflies)
			if #trap.fireflies > 0 then
				PlayFX("MakeElectricity", "start", trap)
			end
			for _, firefly in ipairs(trap.fireflies) do
				PlayFX("MakeElectricity", "start", firefly)
			end
		end
	end
end

function OnMsg.LightmodelChange(map, view, lm, time, prev_lm)
	-- TODO: Day/night handling needed per map.
	if CurrentMap == MainMap and MainCity then
		local was_night = prev_lm and prev_lm.night or false
		local is_night = lm.night
		for _, fl in ipairs(MainCity.labels.FlowerLamp) do
			CreateGameTimeThread(function(is_night, was_night)
				if not was_night and is_night then
					for i = 1, fl.firefly_attach_count do 
						fl.lights[i]:SetVisible(true)
						fl.particles[i]:SetVisible(true)
					end
					fl:PlayState("opening")
					fl:SetState("idleOpened")
				elseif was_night and not is_night then
					for i = 1, fl.firefly_attach_count do 
						fl.lights[i]:SetVisible(false)
						fl.particles[i]:SetVisible(false)
					end
					fl:PlayState("closing")
					fl:SetState("idle")
				end
			end, is_night, was_night)
		end
	end
end

function MassFireflySpawn(sinkhole)
	sinkhole.max_firefly_number = 30
	for i = #sinkhole.fireflies, sinkhole.max_firefly_number do
		sinkhole:SpawnFirefly()
	end
end

if Platform.editor then
	function OnMsg.GatherFXActors(list)
		list[#list + 1] = "Firefly"
		list[#list + 1] = "LightTrap"
		list[#list + 1] = "Sinkhole"
	end
end