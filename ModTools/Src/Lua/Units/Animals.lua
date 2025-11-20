DefineClass.BaseAnimal = {
	__parents = { "Unit", "InfopanelObj", "CityObject" },
	city = false,
	dome = false,
	traits = false,
	animal_group = false,
	animal_type = false,
}

AnimalGroupClasses = {
	Pet = "Pet",
	Roaming = "RoamingPet",
	Static = "StaticPet",
	Pasture = "PastureAnimal",
}

function GetGardenBuildings(dome)
	return table.ifilter(dome.labels.Service or {}, function(_, service)
		return table.find(const.GardensBuildingClasses, service.class)
	end)
end

function BaseAnimal:Init()
	if not self.animal_type or not self.animal_group then
		return
	end
	local entity = table.rand(self:GetPreset().entities)
	self:ChangeEntity(entity)
	self:InitEntity()
end

function BaseAnimal:GetPreset()
	return Presets.Animal[self.animal_group][self.animal_type]
end

function BaseAnimal:Random(...)
	return CityObject.Random(self, ...)
end

function BaseAnimal:Die()
	DoneObject(self)
end

DefineClass.BasePet = {
	__parents = { "BaseAnimal" },
	handling_death = false,
	ip_template = "ipPet",
	description = T(12377, "Someone's best friend."),
	name = false,
	ambient_life_suffix = false,
	prg_class = "Pet",
	direction_arrow_scale = 50,
	display_name = false,
	display_icon = "UI/IconsRemaster/Buildings/Pets",
}

function BasePet:GameInit()
	assert(self.animal_group and self.animal_type)
	assert(self.dome)
	self.dome:AddToLabel("Pet", self)
	self.display_name = self:GetPreset().display_name
end

function BasePet:GetDisplayName()
	return self.name and Untranslated(self.name) or self.display_name or self:GetPreset().display_name
end

function BasePet:GoToRandomSpotInGarden(garden)
	self:Goto_NoDestlock(garden:GetSpotPos(garden:GetRandomSpot("Workdrone")))
end

function BasePet:HandleDeath()
	self.handling_death = true
	local wait_hours = 6 + SessionRandom:Random(19) --wait 6-24 hours
	Sleep(wait_hours * const.HourDuration)
	if IsValid(self) and #self.dome.labels.Colonist == 0 then
		self:SetCommand("Die")
	end
end

function BasePet:VisitGarden(garden)
	if not garden then
		local gardens = GetGardenBuildings(self.dome)
		if not gardens or #gardens == 0 then
			return
		end
		garden = table.rand(gardens)
	end
	self:VisitGardenSlot(garden)
end

function BasePet:Visit(bld)
	self:EnterBuilding(bld)
	if not IsValid(bld) then return end
	local prg
	if IsKindOf(bld, "Service") then
		prg = GetPetVisitPrg(self, bld)
	else
		prg = GetVisitPrg(bld)
	end
	self:PlayPrg(prg, 3 * const.HourDuration, bld)
end

function BasePet:Done(done_map)
	if done_map then return end
	self.dome:RemoveFromLabel("Pet", self)
end

DefineClass.StaticPet = {
	__parents = { "BasePet" },
	garden = false,
}

function StaticPet:Roam(duration)
	local tEnd = GameTime() + duration
	while tEnd - GameTime() > 0 do
		if not IsValid(self.garden) then
			self:SetCommand("Die")
		end
		self:GoToRandomSpotInGarden(self.garden)
		self:PlayState("idle", -1000)
	end
end

function StaticPet:Idle()
	assert(IsValid(self.dome))
	self:Roam(4 * const.HourDuration)
end


function StaticPet:Spawn()
	assert(self.dome)
	local static_pet_buildings = GetGardenBuildings(self.dome)
	assert(#static_pet_buildings > 0)
	self.garden = table.rand(static_pet_buildings)
	self:SetPos(self.garden:GetSpotPosXYZ(self.garden:GetRandomSpot("Workdrone")))
end

DefineClass.RoamingPet = {
	__parents = { "BasePet" },
	has_run_state = false,
}

function RoamingPet:GameInit()
	if self:HasState("run") then
		self.has_run_state = true
	end
end

function RoamingPet:Idle()
	assert(IsValid(self.dome))
	self:Roam(4 * const.HourDuration)
	self:SetCommand("VisitGarden")
end

function RoamingPet:Spawn(garden)
	if garden then
		self:SetPos(garden:GetSpotPosXYZ(garden:GetRandomSpot("Workdrone")))
	else
		local pts = self.dome.walkable_points
		local idx = SessionRandom:Random(1, #pts)
		self:SetPos(pts[idx])
	end
end

function RoamingPet:Roam(duration)
	local tEnd = GameTime() + duration
	self:PushDestructor(function(self)
		if self.has_run_state then
			self:SetMoveAnim("walk")
		end
	end)
	while tEnd - GameTime() > 0 do
		if self.has_run_state then
			if SessionRandom:Random(5) == 0 then
				self:SetMoveAnim("run")
			else
				self:SetMoveAnim("walk")
			end
		end
		self:GoToRandomPosInDome(self.dome, "roam")
		self:SetState("idle")
		if self.city:Random(2) == 0 then
			Sleep(const.HourDuration)
		else
			Sleep(const.HourDuration / 4)
		end
	end
	self:PopAndCallDestructor()
end

function RoamingPet:VisitGardenSlot(garden)
	if garden.taken_roaming_pet_slots < garden.max_visitors then --has free animal slots
		self:PushDestructor(function(self)
			garden.taken_roaming_pet_slots = garden.taken_roaming_pet_slots - 1
		end)
		garden.taken_roaming_pet_slots = garden.taken_roaming_pet_slots + 1
		self:Visit(garden)
		self:PopAndCallDestructor()
	end
end

DefineClass.Pet = {
	__parents = { "BasePet" },
}

function Pet:Spawn(residence)
	local spawn_pos
	if residence then
		spawn_pos = residence:GetEntrancePos(residence)
	end
	if not spawn_pos then
		local pts = self.dome.walkable_points
		local idx = SessionRandom:Random(1, #pts)
		spawn_pos = pts[idx]
	end
	self:SetPos(spawn_pos)
end

function Pet:Roam(duration)
	local tEnd = GameTime() + duration
	self:PushDestructor(function(self)
		self:SetMoveAnim("walk")
	end)
	while tEnd - GameTime() > 0 do
		if SessionRandom:Random(5) == 0 then
			self:SetMoveAnim("run")
		else
			self:SetMoveAnim("walk")
		end
		self:GoToRandomPosInDome(self.dome, "roam")
		if SessionRandom:Random(2) == 0 then
			self:PlayState("jump")
		else
			self:SetState("idle")
			if self.city:Random(2) == 0 then
				Sleep(const.HourDuration)
			else
				Sleep(const.HourDuration / 4)
			end
		end
	end
	self:PopAndCallDestructor()
end

function Pet:Idle()
	assert(IsValid(self.dome))
	self:Roam(4 * const.HourDuration)
	if SessionRandom:Random(2) == 0 then	
		self:SetCommand("VisitResidence")
	else
		self:SetCommand("VisitGarden")
	end
end

function Pet:VisitResidence(residence)
	if not residence then
		local residences = self.dome.labels.Residence
		if not residences or #residences == 0 then
			return
		end
		residence = table.rand(residences)
	end
	self:Visit(residence)
end

function Pet:VisitGardenSlot(garden)
	if garden.taken_pet_slots < garden.max_visitors then --has free animal slots
		self:PushDestructor(function(self)
			garden.taken_pet_slots = garden.taken_pet_slots - 1
		end)
		garden.taken_pet_slots = garden.taken_pet_slots + 1
		self:Visit(garden)
		self:PopAndCallDestructor()
	end
end

function CheckHandleDeathPet(pet)
	if #pet.dome.labels.Colonist == 0 and not pet.handling_death then
		CreateGameTimeThread(pet.HandleDeath, pet)
	end
end

function HandleDeathPets()
	while true do
		Sleep(const.HourDuration * 4)
		for _, dome in ipairs(MainCity.labels.Dome) do
			for _, pet in ipairs(dome.labels.Pet) do
				CheckHandleDeathPet(pet)
			end
		end
	end
end

function SpawnPets()
	for _, dome in ipairs(MainCity.labels.Dome) do
		local colonist_count = dome.labels.Colonist and #dome.labels.Colonist or 0
		local pet_count = dome.labels.Pet and #dome.labels.Pet or 0
		if dome:GetAverageComfort() / const.Scale.Stat > 50 and colonist_count > 25 and colonist_count / 5 > pet_count then
			SpawnAnimal(dome)
		end
	end
	return (24 + SessionRandom:Random(25)) * const.HourDuration -- 24-48 hours
end

function HandleBirthPets()
	while true do
		local sleep = SpawnPets()
		Sleep(sleep)
	end
end

GameVar("AnimalThreadsStarted", false)

function OnMsg.ColonyApprovalPassed()
	if not AnimalThreadsStarted then
		AnimalThreadsStarted = true
		CreateGameTimeThread(HandleDeathPets)
		CreateGameTimeThread(HandleBirthPets)
	end
end

const.GardensBuildingClasses = { "GardenNatural_Small", "GardenNatural_Medium", "GardenNatural_Large",
											"GardenAlleys_Small", "GardenAlleys_Medium", "GardenNatural_Medium",
											"GardenStone", "GardenNatural", "FountainLarge", "FountainSmall", "Lake" }

local function ChoosePet(dome)
	local static_pet_buildings = GetGardenBuildings(dome)
	local rand_number = 7
	if #static_pet_buildings > 0 then
		rand_number = 10
	end
	local r = SessionRandom:Random(rand_number)
	if r < 5 then
		return table.rand(Presets.Animal.Pet).id, "Pet", "Pet"
	elseif r < 7 then
		return table.rand(Presets.Animal.Roaming).id, AnimalGroupClasses["Roaming"], "Roaming"
	else
		local static_pets = Presets.Animal.Static
		if GetMissionSponsor().id ~= "paradox" then
			static_pets = table.ifilter(static_pets, function(_, o) return o.id ~= "Platypus" end)
		end
		return table.rand(static_pets).id, AnimalGroupClasses["Static"], "Static"
	end
end

function OnMsg.DomeDestroyed(dome)
	if not dome.labels.Pet then return end
	for _, animal in ipairs(dome.labels.Pet) do
		animal:SetCommand("Die")
	end
end

function SpawnAnimal(dome)
	local animal_type, animal_class, group = ChoosePet(dome)
	if not dome.labels.Pet then
		dome:InitEmptyLabel("Pet")
	end
	local map = dome:GetMap()
	local pet = g_Classes[animal_class]:new({
		dome = dome,
		animal_type = animal_type,
		animal_group = group
	}, map)
	pet:Spawn()
end

function Residence:SpawnAnimal(class, animal_type)
	CreateGameTimeThread(function()
		local map = self:GetMap()
		local animal = g_Classes[class]:new({ 
			dome = self.parent_dome,
			animal_type = animal_type,
			animal_group = "Pet"
		}, map)
		animal:Spawn(self)
		Sleep(1000)
		animal:SetCommand("VisitResidence", self)
	end)
end

function Residence:CheatSpawnCat()
	self:SpawnAnimal("Pet", "Cat")
end

function Residence:CheatSpawnDog()
	self:SpawnAnimal("Pet", "Dog")
end

function Service:SpawnAnimal(class, animal_type, animal_group)
	CreateGameTimeThread(function()
		local map = self:GetMap()
		local animal = g_Classes[class]:new({
			dome = self.parent_dome,
			animal_type = animal_type,
			animal_group = animal_group
		}, map)
		animal:Spawn(self)
		Sleep(1000)
		animal:SetCommand("VisitGarden", self)
	end)
end

Service.taken_pet_slots = 0
Service.taken_roaming_pet_slots = 0

function Service:CheatSpawnCat()
	self:SpawnAnimal(AnimalGroupClasses["Pet"], "Cat", "Pet")
end

function Service:CheatSpawnDog()
	self:SpawnAnimal(AnimalGroupClasses["Pet"], "Dog", "Pet")
end

function Service:CheatSpawnPony()
	self:SpawnAnimal(AnimalGroupClasses["Roaming"], "Pony", "Roaming")
end

function Service:CheatSpawnRabbit()
	self:SpawnAnimal(AnimalGroupClasses["Roaming"], "Rabbit", "Roaming")
end

function Service:CheatSpawnPenguin()
	self:SpawnAnimal(AnimalGroupClasses["Roaming"], "Penguin", "Roaming")
end

function Service:CheatSpawnLlama()
	self:SpawnAnimal(AnimalGroupClasses["Roaming"], "Llama", "Roaming")
end

function Service:CheatSpawnDeer()
	self:SpawnAnimal(AnimalGroupClasses["Roaming"], "Deer", "Roaming")
end

function Service:CheatSpawnGoat()
	self:SpawnAnimal(AnimalGroupClasses["Roaming"], "GoatPet", "Roaming")
end

ChainTypes["Animaldoor"] = "animal_entrance"

DefineClass.PastureAnimal = {
	__parents = { "BaseAnimal" },
	flags = { efSelectable = false },
	pasture = false,
	grazing_spot = false,
	inside = true,
}

function PastureAnimal:Spawn(pasture)
	assert(pasture or self.pasture)
	self.pasture = pasture or self.pasture
	local spawn_pos = self.pasture:GetSpotPos(self.pasture:GetRandomSpot("Spawn"))
	self:SetPos(spawn_pos)
	self:SetScale(85) --animal scales from 50% to 100% during its lifetime
end

function PastureAnimal:ExitPasture()
	assert(IsValid(self.pasture))
	if self.inside then
		self:Spawn()
		self:ExitBuilding(self.pasture, nil, "animal_entrance")
		self.inside = false
	end
end

function PastureAnimal:EnterPasture()
	assert(IsValid(self.pasture))
	if not self.inside then
		self:EnterBuilding(self.pasture, "animal_entrance")
		self:DetachFromMap()
		self.inside = true
	end
end

function PastureAnimal:Idle()
	Sleep(1000) --prevent infinite loop if not inside or cannot set command
	if not self.inside then
		if self.city:Random(2) == 0 then
			self:SetCommand("Roam", const.HourDuration)
		else
			self:SetCommand("Graze", 2 * const.HourDuration)
		end
	end
end

function PastureAnimal:Roam(duration)
	local spot = self.pasture:GetRandomFreeSpot("Roam")
	if not spot then return end
	self:PushDestructor(function(self)
		table.remove_entry(self.pasture.taken_pasture_spots, spot)
	end)
	self:GoToSpot(spot)
	if self.city:Random(3) == 0 then
		self:SetState("idle")
		Sleep(duration)
	else
		self:SetGrazingState(duration)
	end
	self:PopAndCallDestructor()
end

function PastureAnimal:GoToSpot(spot)
	self.pasture.taken_pasture_spots[#self.pasture.taken_pasture_spots + 1] = spot
	self:Goto_NoDestlock(self.pasture:GetSpotPos(spot))
end

function PastureAnimal:GoToGrazingSpot(spot)
	self:GoToSpot(spot)
	self:SetAngle(self.pasture:GetSpotAngle2D(spot))
end

function PastureAnimal:SetGrazingState(duration)
	local tEnd = GameTime() + duration
	while tEnd - GameTime() > 0 do
		self:PlayState("graze")
		self:SetState("idle")
		Sleep(1000)
	end
end

function PastureAnimal:Graze(duration)
	local spot = self.pasture:GetRandomFreeSpot(Presets.Animal.Pasture[self.animal_type].grazing_spot)
	if not spot then
		return
	end
	self:PushDestructor(function(self)
		table.remove_entry(self.pasture.taken_pasture_spots, spot)
	end)
	self:GoToGrazingSpot(spot)
	if not spot then return end
	local tEnd = GameTime() + duration
	self:SetGrazingState(duration)
	self:PopAndCallDestructor()
end

function PastureAnimal:Despawn(produce)
	if not self.inside then
		self:EnterPasture()
	end
	if produce then
		self.pasture:ProduceFood(self)
	end
	self:SetCommand("Die")
end

DefineClass.Pasture = {
	__parents = { "ResourceProducer", "ThreeHarvestTypesBuilding", "Workplace", "LifeSupportConsumer" },
	properties = {
		{ template = true, id = "water_consumption", name = T(656, "Water consumption"),  category = "Consumption", editor = "number", default = 0, scale = const.ResourceScale, read_only = true, modifiable = true, min = 0, },
		{ template = true, id = "air_consumption",   name = T(657, "Oxygen Consumption"), category = "Consumption", editor = "number", default = 0, scale = const.ResourceScale, read_only = true, modifiable = true, min = 0, },
	},
	no_animal_type = "None",
	taken_pasture_spots = false,
	resource_produced1 = "Food",
	current_herd_lifetime = false,
	current_herd_last_calculated_lifetime = false,
	building_update_time = const.HourDuration,
	current_herd = false,
	herd_performance_sum = false,
	killing_herd = false,
	herd_performance_calculations = 0,
	performance_avg = false,
	current_herd_health = false,
	amount_stored = 0,
}

function Pasture:Init()
	self.taken_pasture_spots = {}
	self:UpdateHerdSpecificConsumption()
end

function Pasture:GameInit()
	self.city:AddToLabel("Pasture", self)
end
function FarmBase:Done(done_map)
	if done_map then return end
	self.city:RemoveFromLabel("Pasture", self)
end

function Pasture:GetRandomFreeSpot(spot)
	if not spot then 
		return false 
	end
	local first, last = self:GetSpotRange(spot)
	if first == -1 or last == -1 then
		return false
	end
	local free_spots = {}
	for i = first, last do
		if not table.find(self.taken_pasture_spots, i) then
			free_spots[#free_spots + 1] = i
		end
	end
	if #free_spots == 0 then
		return false
	end
	return table.rand(free_spots)
end

function Pasture:GetHarvestTypesTable()
	return Presets.Animal.Pasture
end

function Pasture:ScaleAnimals()
	local scale = 85 + MulDivRound(self.current_herd_max_lifetime - self.current_herd_lifetime, 30, self.current_herd_max_lifetime)
	for i = 1, #self.current_herd do
		self.current_herd[i]:SetScale(scale)
	end
end

function Pasture:IsValidHerd()
	local herd = self.current_herd
	if not herd then
		return false
	end
	for i = 1, #herd do
		if not IsValid(herd[i]) then
			return false
		end
	end
	return true
end

function Pasture:BuildingUpdate()
	if not self:IsValidHerd() then return end
	if self.working then
		local gt = GameTime()
		self.herd_performance_sum = self.herd_performance_sum + self.performance
		self.herd_performance_calculations = self.herd_performance_calculations + 1
		self.current_herd_lifetime = self.current_herd_lifetime - (gt - self.current_herd_last_calculated_lifetime)
		self.current_herd_last_calculated_lifetime = gt
		self:ScaleAnimals()
		if self.current_herd_health < self.current_herd_max_health then
			self.current_herd_health = self.current_herd_health + 1
		end
		if self.current_herd_lifetime <= 0 then
			self:KillCurrentHerd(true)
		end
	else
		self.current_herd_health = self.current_herd_health - 1
		if self.current_herd_health == 0 then
			self:KillCurrentHerd()
		end
	end
end

function Pasture:WaitSpawnNewHerd()
	assert(self.current_herd)
	local despawned
	while true do
		despawned = true
		for i = 1, #self.current_herd do
			if IsValid(self.current_herd[i]) then
				despawned = false
			end
		end
		if despawned then
			self.current_herd = false
			self.current_herd_lifetime = false
			self.killing_herd = false
			if self.working then
				self:ReleaseNextHerd()
			end
			return
		end
		Sleep(3000)
	end
end

function Pasture:KillCurrentHerd(produce)
	if self.killing_herd then return end
	assert(#self.current_herd > 0)
	self.killing_herd = true
	if produce then
		self.performance_avg = MulDivRound(1, self.herd_performance_sum, self.herd_performance_calculations)
	end
	for i = 1, #self.current_herd do
		self.current_herd[i]:SetCommand("Despawn", produce)
	end
	CreateGameTimeThread(self.WaitSpawnNewHerd, self)
end

function Pasture:ProduceFood(animal)
	local amount = MulDivRound(self.performance_avg, Presets.Animal.Pasture[animal.animal_type].food, 100)
	amount = MulDivRound(amount, g_NativeFoodProduction, 100)
	self:GetProducerObj():Produce(amount)
	Msg("FoodProduced", self, amount)
end

function Pasture:ReleaseCurrentHerd()
	self:UpdateHerdSpecificConsumption()
	self.herd_performance_sum = 0
	self.herd_performance_calculations = 0
	CreateGameTimeThread(function(self)
		for i = 1, #self.current_herd do
			Sleep(3000)
			if self.current_herd and IsValid(self.current_herd[i]) then
				self.current_herd[i]:SetCommand("ExitPasture")
			else
				return
			end
		end
	end, self)
end

function Pasture:OnSetWorking(working)
	if working then
		self.current_herd_last_calculated_lifetime = GameTime()
		if not self.current_herd then
			self:ReleaseNextHerd()
		end
	end
end

NotWorkingWarning["NoAnimal"] = {sort_key = 620, text = T(12378, "No animals set"), short_text = T(12378, "No animals set")}

function Pasture:GetWorkNotPossibleReason()
	if not self:HasHarvestTypeSelected() and not self.current_herd then
		return "NoAnimal"
	end
	return ElectricityConsumer.GetWorkNotPossibleReason(self)
			or LifeSupportConsumer.GetWorkNotPossibleReason(self) 
			or Workplace.GetWorkNotPossibleReason(self) 
			or ResourceProducer.GetWorkNotPossibleReason(self)
end

function Pasture:GetBuildMenuProductionText(production_props)
	return T(12471, "Base production: <icon_Food> based on breed")
end

function Pasture:IsSupplyGridDemandStoppedByGame()
	return BaseBuilding.IsSupplyGridDemandStoppedByGame(self) or (not self:HasHarvestTypeSelected() and not self.current_herd)
end

function Pasture:ReleaseNextHerd()
	local current_animal_info = self:GetCurrentHarvestType()
	if not current_animal_info then
		self:UpdateHerdSpecificConsumption()
		return
	end
	self.current_herd_max_lifetime = current_animal_info.lifetime
	self.current_herd_lifetime = current_animal_info.lifetime
	self.current_herd_max_health = current_animal_info.health
	self.current_herd_health = current_animal_info.health
	self.current_herd = {}
	for i = 1, current_animal_info.herd_size do
		self.current_herd[#self.current_herd + 1] = self:SpawnAnimal(current_animal_info)
	end
	self:ReleaseCurrentHerd()
end

function Pasture:UpdateHerdSpecificConsumption()
	if self.killing_herd then return end
	local idx = self.current_herd and self.current_harvest_idx or self:GetNextHarvestIndex()
	if not idx then
		if self.water_consumption ~= 0 then
			self:SetBase("water_consumption", 0)
			self:SetBase("air_consumption", 0)
		end
	else
		local herd = self:GetHarvestTypeInfo(idx)
		if self.disable_water_consumption == 0 then
			self:SetBase("water_consumption", herd.water_consumption)
		end
		if self.disable_air_consumption == 0 and not GetAtmosphereBreathable(self:GetMap()) then
			self:SetBase("air_consumption", herd.air_consumption)
		end
	end
	self:UpdateWorking()
end

function Pasture:SetHarvestType(id, idx, broadcast)
	ThreeHarvestTypesBuilding.SetHarvestType(self, id, idx, broadcast)
	if idx == self.current_harvest_idx and self.current_herd and id ~= self.current_herd.animal_type then
		self:KillCurrentHerd()
	end
	self:UpdateHerdSpecificConsumption()
end

function Pasture:SpawnAnimal(info)
	local map = self:GetMap()
	local animal = PastureAnimal:new({
		pasture = self, 
		animal_type = info.id,
		animal_group = "Pasture"
	}, map)
	return animal
end

function Pasture:OnDestroyed()
	if self.current_herd then
		for _, animal in ipairs(self.current_herd) do
			if IsValid(animal) then
				animal:SetCommand("Die")
			end
		end
	end
	ElectricityGridObject.OnDestroyed(self)
	LifeSupportGridObject.OnDestroyed(self)
	Workplace.OnDestroyed(self)
	ResourceProducer.OnDestroyed(self)
end

function Pasture:GetGrowthProgress()
	if not self.current_herd then
		return 0
	end
	return MulDivRound(self.current_herd_max_lifetime - self.current_herd_lifetime, 100, self.current_herd_max_lifetime)
end

function Pasture:CalcExpectedProduction(index, info)
	if not self.working and self:GetNextHarvestIndex() == index then return 0 end
	local food = info.herd_size * info.food
	if index ~= self.current_harvest_idx or self.herd_performance_calculations == 0 then
		return food
	end
	return MulDivRound(food, self.herd_performance_sum , self.herd_performance_calculations * 100)
end

function Pasture:GetStoredAmount()
	if not self.producers or not self.producers[1] then
		return 0
	end
	return self.producers[1]:GetStoredAmount()
end

function Pasture:CreateLifeSupportElements()
	self.water = NewSupplyGridConsumer(self)
	self.air = NewSupplyGridConsumer(self)
end

DefineClass.OpenPastureBase = {
	__parents = { "Pasture", "OpenAirBuilding" },
	default_harvest_type_id = "Goat",
	stockpile_spots1 = { "Resourcepile1", "Resourcepile2", "Resourcepile3", "Resourcepile4", "Resourcepile5", "Resourcepile6" },
}

function OpenPastureBase:UIGetHint()
	return T(12381, "<left_click> Select breed<newline><em>Ctrl + <left_click> on breed</em> Select in all Outside Ranches")
end

function OpenPastureBase:UIGetHintGamepad()
	return T(12382, "<ButtonA> Select breed<newline><em><ButtonX> on breed</em> Select in all Outside Ranches")
end

function OpenPastureBase:GetAnimalsInfo()
	return table.sortby(table.ifilter(Presets.Animal.Pasture, 
		function(_, animal) 
			local pclass = animal.PastureClass
			return pclass and (pclass=="OpenPastureBase" or table.find(ClassDescendantsList("OpenPastureBase"), pclass))			
		end),
	"infopanel_pos")
end

function OpenPastureBase:ProduceFood(animal)
	local amount = MulDivRound(self.performance_avg, Presets.Animal.Pasture[animal.animal_type].food, 100)
	amount = MulDivRound(amount, g_NativeFoodProduction, 100)
	self:GetProducerObj():Produce(amount)
	Msg("FoodProduced", self, amount)
end

function OpenPastureBase:CalcExpectedProduction(index, info)
	if not self.working and self:GetNextHarvestIndex() == index then return 0 end
	local food = info.herd_size * info.food
	if index ~= self.current_harvest_idx or self.herd_performance_calculations == 0 then
		return food
	end
	return MulDivRound(self.herd_performance_sum, food, self.herd_performance_calculations * 100)
end

DefineClass.InsidePastureBase = {
	__parents = { "Pasture" },
	default_harvest_type_id = "Goose",
	stockpile_spots1 = { "Resourcepile1", "Resourcepile2" },
}

function InsidePastureBase:UIGetHint()
	return T(12383, "<left_click> Select breed<newline><em>Ctrl + <left_click> on breed</em> Select in all Ranches")
end

function InsidePastureBase:UIGetHintGamepad()
	return T(12384, "<ButtonA> Select breed<newline><em><ButtonX> on breed</em> Select in all Ranches")
end

function InsidePastureBase:GetAnimalsInfo()
	return table.sortby(table.ifilter(Presets.Animal.Pasture, 
		function(_, animal) 
			local pclass = animal.PastureClass
			return pclass and (pclass=="InsidePastureBase" or table.find(ClassDescendantsList("InsidePastureBase"), pclass))			
		end),
	"infopanel_pos")
end

function InsidePastureBase:HasAir()
	if IsKindOf(self.parent_dome, "OpenCityBase") and self.air_consumption ~= 0 then
		return self.parent_dome:HasAir()
	end
	return LifeSupportConsumer.HasAir(self)
end

function OnMsg.BreathableAtmosphereChanged(breathable, map)
	map:MapForEach("map", "Pasture", function(p) p:UpdateHerdSpecificConsumption() end)
end

ColonistStatReasons["pastures around"] = T(12385, "<red>Animal cruelty (Vegan) <amount></red>")
ColonistStatReasons["no pastures around"] = T(12386, "<green>Vegan society (Vegan) <amount></green>") 

const.PastureVeganMoraleImpact = 2

local function CheckForPasture(dome)
	for _, wp in ipairs(dome.labels.Workplace) do
		if IsKindOf(wp, "Pasture") and not wp.destroyed then
			return true
		end
	end
end

local function CheckForPastureNearby(dome)
	if CheckForPasture(dome) then
		return true
	end
	for d in pairs(dome:GetConnectedDomes()) do
		if CheckForPasture(d) then
			return true
		end 
	end
end


function UpdatePastureImpactOnVegans(dome)
	local pasture_nearby = CheckForPastureNearby(dome)
	for _, colonist in ipairs(dome.labels.Colonist) do
		if colonist.traits["Vegan"] then
			if pasture_nearby then
				colonist:ChangeComfort(-const.PastureVeganMoraleImpact * const.Scale.Stat, "pastures around")
			else
				colonist:ChangeComfort(const.PastureVeganMoraleImpact * const.Scale.Stat, "no pastures around")
			end
		end
	end
end

function HandlePastureImpactOnVegans()
	while true do
		Sleep(const.DayDuration)
		for _, dome in ipairs(MainCity.labels.Dome) do
			UpdatePastureImpactOnVegans(dome)
		end
	end
end

function OnMsg.CityStart(city)
	city:CreateGameTimeThread(HandlePastureImpactOnVegans)
end

function GetPetVisitPrg(pet, bld)
	local prg = "Visit"..bld.class
	local preset = Presets.Animal[pet.animal_group][pet.animal_type]
	if preset.ambient_life_suffix then
		prg = prg .. "_" .. preset.ambient_life_suffix
	end
	return PrgAmbientLife[prg] or PrgAmbientLife.VisitDefault
end

function UIBreedUpdate(self, pasture, index)
	local herd = pasture:GetHarvestTypeInfo(index)
	local active
	if pasture.current_herd then
		active = herd and pasture.current_harvest_idx == index and not pasture.killing_herd
	else
		active = herd and pasture:GetNextHarvestIndex() == index
	end
	self.idActive:SetVisible(active)
	self.idProgress:SetVisible(active)
	local name = herd and herd.display_name
	self:SetTitle(active and "" or name or T(12423, "Select new breed"))
	self.idCropProduction:SetVisible(herd)
	if herd then
		local context = self.idCropProduction.context
		local production = pasture:CalcExpectedProduction(index, herd)
		context.prod = production / 1000
		context.frac = production / 100 % 10
		context.warn = active and (production == 0 and TLookupTag("<red>") or TLookupTag("<em>")) or ""
		context.icon = const.TagLookupTable["icon_Food"]
		ObjModified(context)
	end
	self.OnActivate = function (self, context)
		OpenInfopanelItems(pasture, self, context.crop_index)
	end
	self:SetIcon(herd and herd.display_icon or "UI/IconsRemaster/Buildings/crops_empty.tga")
	self.idIcon:SetColumns(2)
	self:SetRolloverTitle(active and T{7603, "<name>  <percent(p)>", name = name, p = pasture:GetGrowthProgress()} or "")
	self.GetRolloverText = function(self)
		local texts = {}
		if herd then
			texts[#texts+1] = T{248, "Water consumption<right><water(number)>", number = herd.water_consumption}
			texts[#texts+1] = T{12586, "Oxygen consumption<right><air(number)>", number = herd.air_consumption}
			texts[#texts+1] = T{12587, "Optimal food output<right><food(number)>", number = herd.food * herd.herd_size}
			texts[#texts+1] = T{12588, "Growth time<right><time(lifetime)>", lifetime = herd.lifetime}
		else
			texts[#texts+1] = T(12589, "Animals vary in growth time, Water and Oxygen consumption, and produce different amounts of Food.")
		end
		texts[#texts+1] = T(316, "<newline>")
		if not pasture.working then
			if pasture.current_herd then
				texts[#texts+1] = T(12590, "<em>The ranch is not working. The animals are dying</em>") 
			else
				texts[#texts+1] = T(12591, "<em>The ranch is not working. New animals won't be bred</em>")
			end
		end
		return table.concat(texts, "\n<left>")
	end
end

PastureClasses = {"OpenPastureBase", "InsidePastureBase"}

AnimalClasses = {"RoamingPet", "Pet", "StaticPet", "PastureAnimal" }

PastureGrazingSpots = {"Cow", "Goat", "Goose", "Ostrich", "Pig", "Rabbit", "Turkey", "Chicken"}

AnimalEntities = {"Cow", "Goat_01", "Goat_02", "Goat_03", "Goose", "Ostrich", "Pig",
					"Turkey", "Cat_Large_01", "Cat_Large_02", "Cat_Small_01", "Cat_Small_02", "Cat_Small_03", "Lama_Ambient", "Tortoise",
					"Platypus", "Pony_01", "Pony_02", "Pony_03", "Penguin_01", "Penguin_02", "Penguin_03",
					"Rabbit_01", "Rabbit_02", "Deer", "Chicken", "Dog_Small_01", "Dog_Small_02", "Dog_Medium_01",
					"Dog_Medium_02", "Dog_Large_01"}

function GetAnimalEntities(first_element)
	local all_animal_entities =  table.copy(AnimalEntities)
	for _, entity in ipairs(GetModEntities()) do
		if table.get(EntityData, entity, "editor_category") == "Animals" then
			table.insert_unique(all_animal_entities, entity)
		end
	end
	return all_animal_entities
end

AnimalAmbientLifeSuffixes = {"Pet", "Deer", "Lama", "Penguin", "Pony", "Tortoise", "Platypus"}

--animal stubs

DefineClass.Cow = {
	__parents = { "PastureAnimal" }
}

DefineClass.Goose = {
	__parents = { "PastureAnimal" }
}

DefineClass.Goat = {
	__parents = { "PastureAnimal" }
}

DefineClass.Ostrich = {
	__parents = { "PastureAnimal" }
}

DefineClass.Pig = {
	__parents = { "PastureAnimal" }
}

DefineClass.Turkey = {
	__parents = { "PastureAnimal" }
}

DefineClass.Chicken = {
	__parents = { "PastureAnimal" }
}

DefineClass.Rabbit = {
	__parents = { "PastureAnimal" }
}

DefineClass.Llama = {
	__parents = { "RoamingPet" }
}

DefineClass.Pony = {
	__parents = { "RoamingPet" }
}

DefineClass.RoamingRabbit = {
	__parents = { "RoamingPet" }
}

DefineClass.Penguin = {
	__parents = { "RoamingPet" }
}

DefineClass.Deer = {
	__parents = { "RoamingPet" }
}

DefineClass.Tortoise = {
	__parents = { "StaticPet" }
}

DefineClass.Platypus = {
	__parents = { "StaticPet" }
}

DefineClass.Cat = {
	__parents = { "Pet" }
}

DefineClass.Dog = {
	__parents = { "Pet" }
}