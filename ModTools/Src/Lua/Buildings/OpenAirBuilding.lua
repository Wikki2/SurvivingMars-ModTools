GameVar("OpenAirBuildings", false)
GameVar("OpenAirLightmodelThread", false)
GameVar("OpenAirChangeThread", false)

local dissolve_time = 3000
local deconstruct_time = 4000
local construct_time = 2000
local delta_time = 50

function OpenAirBuilding:ChangeOpenAirState(open)
	if not open and not self.open_air or open and self.open_air then
		return
	end
	local skin, palette = self:GetCurrentSkin()
	local new_skin = skin and self:CalcOpenAirSkin(skin, not open and "revert")
	if not new_skin then
		return
	end
	self.open_air = open
	self:InitOpenAirState(new_skin, palette)
end

function OpenAirBuilding:InitOpenAirState(skin, palette)
	self:ChangeSkin(skin, palette)
	PlayFX("OpenAirState", self.open_air and "start" or "revert", self)
end

function OpenAirBuilding:IsOpenAirStateChanging()
end

function OpenAirBuilding:GameInit()
	self.city:AddToLabel("OpenAirBuilding", self)
	local entity = self:GetEntity()
	local open_entity = self:CalcOpenAirEntity(entity)
	self.open_air = entity == open_entity
	self:ChangeOpenAirState(GetOpenAirBuildings(self:GetMap()))
end

function OpenAirBuilding:OnPlace(params)
	Building.OnPlace(self, params)
	if GetOpenAirBuildings(self:GetMap()) then
		local skin, palette = self:GetCurrentSkin()
		local new_skin = skin and self:CalcOpenAirSkin(skin)
		if new_skin then
			self:ChangeSkin(new_skin, palette)
		end
	end
end

function OpenAirBuilding:Done(done_map)
	DeleteThread(self.opening_thread)
	DeleteThread(self.deconstruct_thread)
	if done_map then return end
	self.city:RemoveFromLabel("OpenAirBuilding", self)
end

function OpenAirBuilding:GetSkins(...)
	local skins, palettes = Building.GetSkins(self, ...)
	if self.open_air and skins then
		for i=#skins,1,-1 do
			local skin = self:CalcOpenAirSkin(skins[i])
			if not skin then
				table.remove(skins, i)
			else
				skins[i] = skin
			end
		end
	end
	return skins, palettes
end

function OpenAirBuilding:CalcOpenAirEntity(entity)
	entity = entity or self:GetEntity()
	local close_entity = entity:match("^(.*)_Open$")
	if IsValidEntity(close_entity) then
		return entity, close_entity
	else
		return entity .. "_Open", entity
	end
end

function OpenAirBuilding:CalcOpenAirSkin(skin, revert)
	local open_entity, close_entity = self:CalcOpenAirEntity(skin)
	if revert then
		return close_entity
	else
		return open_entity
	end
end

----

function OnMsg.ModifyConstructionCost(building_name, resource, mod)
	if OpenAirBuildings then
		local class_name = (BuildingTemplates[building_name] or empty_table).object_class or building_name
		if IsKindOf(g_Classes[class_name], "OpenAirBuilding") then
			mod.percent = mod.percent - const.Terraforming.OpenDome_CostReduction
		end
	end
end

function SetOpenAirBuildings(open)
	if OpenAirBuildings == not not open then
		return
	end
	OpenAirBuildings = open
	Msg("OpenAirBuildings", open, MainMap)
	
	local mod_maintenance
	if open then
		mod_maintenance = Modifier:new{
			prop = "maintenance_resource_amount", 
			amount = 0,
			percent = const.Terraforming.OpenDome_InsideBuildingsMaintenanceIncrease,
			id = "OpenDome",
		}
	end
	MainCity:SetLabelModifier("InsideBuildings", "OpenDome_Maintenance", mod_maintenance)
	
	if not IsValidThread(OpenAirLightmodelThread) then
		OpenAirLightmodelThread = CreateGameTimeThread(function()
			local max = 1000
			while true do
				local time = GameTime()
				WaitNextFrame()
				local delta = MulDivRound(max, GameTime() - time, dissolve_time)
				local target = OpenAirBuildings and max or 0
				local value = hr.InteriorExteriorInterpolationCoef
				value = Clamp(value + ((target > value) and delta or -delta), 0, max)
				hr.InteriorExteriorInterpolationCoef = value
				if value == target then
					break
				end
			end
		end)
	end
	
	if not IsValidThread(OpenAirChangeThread) then
		OpenAirChangeThread = CreateGameTimeThread(function()
			local ready
			while not ready do
				Sleep(50)
				ready = true
				for _, bld in ipairs(MainCity.labels.OpenAirBuilding) do
					if IsValid(bld) and not bld.destroyed and bld:IsOpenAirStateChanging() then
						ready = false
						break
					end
				end
			end
			for _, bld in ipairs(MainCity.labels.OpenAirBuilding) do
				if IsValid(bld) and not bld.destroyed then
					bld:ChangeOpenAirState(OpenAirBuildings)
				end
			end
			Msg("OpenAirBuildingsChanged", open, MainMap)
			if not IsGameRuleActive("NoPolitics") then
				RemoveOnScreenNotification("AtmosphereBreathableOpenDomes")
			end
		end)
	end
end

function GetOpenAirBuildings(map)
	return map == MainMap and OpenAirBuildings
end

----

DefineClass.DomeDummy = {
	__parents = { "Shapeshifter", "AutoAttachObject", "NightLightObject" },
	flags = { cfConstructible = true, efSelectable = false, cfNoHeightSurfs = true, efVisible = false, efCollision = false, efApplyToGrids = false, efWalkable = false, efBakedTerrainDecal = false },
}

Dome.opening_thread = false
Dome.deconstruct_thread = false
Dome.open_air_dummy = false
Dome.open_air_bbox = false

function Dome:InitOpenAirState(new_skin, palette)
	DeleteThread(self.opening_thread)
	DeleteThread(self.deconstruct_thread)
	self.opening_thread = CreateGameTimeThread(self.WaitOpenState, self, new_skin, palette)
end

function Dome:IsOpenAirStateChanging()
	return IsValidThread(self.opening_thread)
end

function ForEachAttach(obj, callback, ...)
	callback(obj, ...)
	obj:ForEachAttach(ForEachAttach, callback, ...)
end

local function GetAttachHashes(obj, hashes, log)
	local hash = obj:GetVisualStateHash()
	hashes[hash] = obj
end

local function GetEqualAttaches(obj1, obj2, equal_attaches)
	local hashes1, hashes2 = {}, {}
	ForEachAttach(obj1, GetAttachHashes, hashes1)
	ForEachAttach(obj2, GetAttachHashes, hashes2)
	for hash, obj1 in pairs(hashes1) do
		local obj2 = hashes2[hash]
		if obj2 then
			equal_attaches[obj1] = obj2
			equal_attaches[obj2] = obj1
		end
	end
end

function Dome:CalcOpenAirSkin(skin, revert)
	local entity = skin[1]
	local open_entity, close_entity = self:CalcOpenAirEntity(entity)
	if not open_entity then
		return
	end
	if revert then
		local restore = skin.restore or empty_table
		skin.construction_entity = restore.construction_entity
		skin[1] = close_entity
		skin[2] = restore.configurable_attaches
	else
		skin.restore = {
			configurable_attaches = skin[2],
			construction_entity = skin.construction_entity,
		}
		skin.construction_entity = self:CalcOpenAirEntity(skin.construction_entity) or open_entity
		skin[1] = open_entity
		skin[2] = empty_table -- configurable attaches (dome glass and other)
	end
	return skin
end

function Dome:InterruptOpenAirState()
	if not IsValid(self) then
		return
	end
	if IsValid(self.open_air_dummy) then
		DoneObject(self.open_air_dummy)
		self.open_air_dummy = false
	end
	if self.open_air_bbox then
		self:SetConstruction(100, 0, self.open_air_bbox)
		self.open_air_bbox = false
	end
	DeleteThread(self.deconstruct_thread)
	DeleteThread(self.opening_thread)
	self:ClearGameFlags(const.gofUnderConstruction)
end

function Dome:WaitDeconstruct()
	local time = 0
	while time < deconstruct_time do
		if not IsValid(self) then
			return
		end
		time = Min(time + delta_time, deconstruct_time)
		self:SetConstruction(100 - 100 * time / deconstruct_time, 0, self.open_air_bbox)
		Sleep(delta_time)
	end
end

function Dome:WaitOpenState(new_skin, palette)
	if not self.open_air then
		Sleep(AsyncRand(3000))
		PlayFX("OpenAirState", "revert", self)
	else
		self:RemoveAllFixingFractures("forced")
		self:Close()
		
		local glass = self:GetCollisionGlassObj()
		if IsValid(glass) then
			PlayFX("OpenAirState", "dissolve", self)
			local dissolve_time_i = dissolve_time + AsyncRand(3000)
			local time = 0
			while time < dissolve_time_i do
				if not IsValid(glass) then
					break
				end
				time = Min(time + delta_time, dissolve_time_i)
				glass:SetOpacity(100 * time / dissolve_time_i)
				Sleep(delta_time)
			end
		end
		if not IsValid(self) or self.destroyed then
			return
		end
		local dummy = PlaceObjectIn("DomeDummy", self)
		dummy:ChangeEntity(new_skin[1])
		ForEachAttach(dummy, AutoAttachObjectsToPlacementCursor)
		ForEachAttach(dummy, CObject.ClearEnumFlags, const.efCollision + const.efApplyToGrids + const.efWalkable + const.efBakedTerrainDecal)
		dummy:SetAngle(self:GetAngle())
		dummy:SetPos(self:GetPos())
		if palette then
			SetObjectPaletteRecursive(dummy, DecodePalette(palette))
		end
		self.open_air_dummy = dummy
		
		local exclude = {}
		GetEqualAttaches(self, dummy, exclude)
		if IsValid(glass) then
			exclude[glass] = true
		end
		local pipe_lookup = self:GetPipeConnLookup()
		local cable_classes = GetAllCableConnectionClassesTable()
		ForEachAttach(self, function(obj)
			if pipe_lookup[obj] or IsKindOfClasses(obj, cable_classes) then
				exclude[obj] = true
			end
		end)
		PlayFX("OpenAirState", "deconstruct", self)
		local surfaces = band(-1, bnot(1)) --no collision
		PrepareForConstruction(self, exclude)
		self.open_air_bbox = GetConstructionBBox(self, surfaces)
		self.deconstruct_thread = CreateGameTimeThread(self.WaitDeconstruct, self)
		Sleep(deconstruct_time - 500)
		if not IsValid(self) and self.destroyed then
			return
		end
		PlayFX("OpenAirState", "construct", self)
		dummy:SetVisible(true)
		PrepareForConstruction(dummy, exclude)
		local dummy_bbox = GetConstructionBBox(dummy, surfaces)
		local time = 0
		while time < construct_time do
			if not IsValid(dummy) then
				break
			end
			time = Min(time + delta_time, construct_time)
			dummy:SetConstruction(100 * time / construct_time, 0, dummy_bbox)
			Sleep(delta_time)
		end
	end
	if not IsValid(self) then
		return
	end
	self:ChangeSkin(new_skin, palette)
	self:InitLandingSpots()
	self:WakeupWaitingShuttles()
	Sleep(100)
	if not IsValid(self) then
		return
	end
	UpdateDistToDomes(self)
	Sleep(50)
	if not IsValid(self) then
		return
	end
	self:UpdateSupplyInterruptionStatuses()
	self:CheckConditionsAll()
end

function Dome:UseDemolishedState()
	if self.open_air then
		return false
	end
	return Building.UseDemolishedState(self)
end

function OnMsg.GatherFXMoments(list)
	list[#list + 1] = "dissolve"
	list[#list + 1] = "construct"
	list[#list + 1] = "deconstruct"
end
function OnMsg.GatherFXActions(list)
	list[#list + 1] = "OpenAirState"
end