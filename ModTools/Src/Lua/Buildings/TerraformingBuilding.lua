local forbid_growth = 64
local grown_mask = 16

ResourceNoRoundingDecimalPart["TemperatureTP"] = true
ResourceNoRoundingDecimalPart["WaterTP"] = true
ResourceNoRoundingDecimalPart["AtmosphereTP"] = true
ResourceNoRoundingDecimalPart["VegetationTP"] = true
ResourceNoRoundingDecimalPart["OverallTP"] = true

DefineClass.TerraformingBuildingBase = {
	__parents = { "Building" },
	properties = {
		{ template = true, category = "Terraforming", name = T(11720, "Terraforming Param"), id = "terraforming_param", editor = "choice", default = "", items = PresetsCombo("TerraformingParam")},
		{ template = true, category = "Terraforming", name = T(11721, "Terraforming Boost (%/sol)"), id = "terraforming_boost_sol", editor = "number", default = 0, scale = "Terraforming", modifiable = true },
		{ template = true, category = "Terraforming", name = T(12054, "Terraforming Disabled"), id = "terraforming_disabled", editor = "number", default = 0, modifiable = true },
		{ template = true, category = "Terraforming", name = T(12196, "Post-terraforming consumption(%)"), id = "post_consumption", editor = "number", default = 100, scale = "%" },
	},
	building_update_time = const.HourDuration,
	use_shape_selection = false,
}

function TerraformingBuildingBase:SetPostConsumption()
	if self.post_consumption == 100 then
		return
	end
	if self.post_consumption == 0 then
		self.disable_el_modifier = ObjectModifier:new{target = self, prop = "disable_electricity_consumption", amount = 1}
		return 
	end
	self.el_modifier = ObjectModifier:new{target = self, prop = "electricity_consumption", percent = self.post_consumption - 100}
end

function TerraformingBuildingBase:ResetPostConsumption()
	if self.post_consumption == 100 then
		return
	end
	if self.disable_el_modifier then
		self.disable_el_modifier:Remove()
		self.disable_el_modifier = false
	elseif self.el_modifier then
		self.el_modifier:Remove()
		self.el_modifier = false
	end
end

function TerraformingBuildingBase:GameInit()
	self.city:AddToLabel("TerraformingBuilding", self)
	if Terraforming[self.terraforming_param] == MaxTerraformingValue then
		self:SetPostConsumption()
		self:UpdateConsumption()
	end
end

function TerraformingBuildingBase:Done(done_map)
	if done_map then return end
	self.city:RemoveFromLabel("TerraformingBuilding", self)
end

function TerraformingBuildingBase:GetParameterInfoPanelIconName()
	return self.terraforming_param ..const.TerraformingParamSuffix
end

function TerraformingBuildingBase:GetTerraformingBoostSum()
	return GetTerraformingBoostSum(self.terraforming_param)
end

function TerraformingBuildingBase:GetTerraformingProgress()
	return Clamp(Terraforming[self.terraforming_param], 0, MaxTerraformingValue)
end

function TerraformingBuildingBase:GetTerraformingBoostSol()
	return self.terraforming_boost_sol
end

function TerraformingBuildingBase:IsTerraformingActive()
	return self.working and self.terraforming_disabled == 0
end

function TerraformingBuildingBase:BuildingUpdate(delta)
	local boost = self:GetTerraformingBoost(delta)
	if boost == 0 then
		return
	end
	local value, change = ChangeTerraformParam(self.terraforming_param, boost)
	Msg("TerraformingProduced", self.terraforming_param, change)
	if self.consumption_resource_type and self.consumption_resource_type ~= "no_consumption" then
		self:Consume_Production(change, const.TerraformingScale)
	end
end

function TerraformingBuildingBase:GetTerraformingBoost(delta)
	if not self:IsTerraformingActive() then
		return 0
	end
	delta = delta or const.DayDuration
	return MulDivRound(self:GetTerraformingBoostSol(), delta, const.DayDuration)
end

----

DefineClass.TerraformingBuilding = {
	__parents = { "TerraformingBuildingBase", "OutsideBuildingWithShifts", "ElectricityConsumer"},
	properties = {
			{ template = true, category = "Terraforming", name = T(12196, "Post-terraforming consumption(%)"), id = "post_consumption", editor = "number", default = 0, scale = "%" },
	},
	disable_el_modifier = false,
	el_modifier = false,
}

function OnMsg.TerraformParamChanged(name, value, old_value)
	if value == MaxTerraformingValue then
		local terraforming_buildings = MainCity.labels.TerraformingBuilding or empty_table
		for _, building in ipairs(terraforming_buildings) do
			if building.terraforming_param == name then
				building:SetPostConsumption()
				building:UpdateConsumption()
			end
		end
	elseif old_value == MaxTerraformingValue then
		local terraforming_buildings = MainCity.labels.TerraformingBuilding or empty_table
		for _, building in ipairs(terraforming_buildings) do
			if building.terraforming_param == name then
				building:ResetPostConsumption()
				building:UpdateConsumption()
			end
		end
	end
end

----

DefineClass.GHGFactoryBase = {
	__parents = { "TerraformingBuilding",  },
	use_shape_selection = true,
	initial_temp_boost_coef = 5,
}

function GHGFactoryBase:GetTerraformingBoostSol()
	if GetTerraformParamPct(self.terraforming_param) < 25 then
		return self.terraforming_boost_sol * self.initial_temp_boost_coef
	end
	return self.terraforming_boost_sol
end

----

DefineClass.CarbonateProcessorBase = {
	__parents = { "TerraformingBuilding" },
}

----

DefineClass.MagneticFieldGeneratorBase = {
	properties = {
		{ template = true, category = "Terraforming", name = T(11722, "Daily research at max avg terraforming(RP/sol)"), id = "ResearchPointsPerDay", editor = "number", default = 1000, scale = 1000, modifiable = true },
		{ template = true, category = "Terraforming", name = T(844866723138, "Magnetic Field Generator Decay Reduct (%)"), id = "decay_atmosphere_reduct", editor = "number", default = 200, scale = "Terraforming", modifiable = true },
	},
	__parents = { "OutsideBuildingWithShifts", "ElectricityConsumer" },
	research_points_lifetime = 0
}

function MagneticFieldGeneratorBase:BuildingUpdate(delta)
	if not self.working then
		return
	end
	local terraforming_sum, count = self:GetTerraformingSum()
	local research_pts = MulDivRound(self.ResearchPointsPerDay, terraforming_sum * delta, count * MaxTerraformingValue * const.DayDuration)
	self.research_points_lifetime = self.research_points_lifetime + research_pts
	self.city.colony:AddResearchPoints(research_pts)
end

function MagneticFieldGeneratorBase:GetEstimatedDailyProduction()
	if not self.working and (self.city.colony:GetResearchInfo() or ElectricityConsumer.GetWorkNotPossibleReason(self)) then
		return 0
	end
	local working_shifts = 0
	for idx = 1, self.max_shifts do
		if not self.closed_shifts[idx] then
			working_shifts = working_shifts + 1
		end
	end
	local terraforming_sum, count = self:GetTerraformingSum()
	return MulDivRound(self.ResearchPointsPerDay, terraforming_sum * working_shifts, count * MaxTerraformingValue * self.max_shifts)
end

function MagneticFieldGeneratorBase:GetTerraformingSum()
	local sum, count = 0, 0
	for key in pairs(TerraformingParamDefs) do
		sum = sum + (Terraforming[key] or 0)
		count = count + 1
	end
	return sum, count
end

function MagneticFieldGeneratorBase:GetUIResearchProject()
	return self.city.colony:GetUIResearchProject()
end

function MagneticFieldGeneratorBase:GetResearchProgress()
	return self.city.colony:GetResearchProgress()
end

function MagneticFieldGeneratorBase:UIResearchTech()
	OpenResearchDialog()
end

function MagneticFieldGeneratorBase:GetSolAtmosphereDecay()
	return GetSolAtmosphereDecay()
end

function MagneticFieldGeneratorBase:GetAtmosphereLossReductionSum()	
	return GetAtmosphereDecayReduct()
end
----

DefineClass.CoreHeatConvectorBase  =
{
	__parents = { "TerraformingBuilding", "BaseHeater", "LifeSupportConsumer", "UIRangeBuilding" },
	UIRange = 30,
	heat = 4*const.MaxHeat,
	disable_water_modifier = false,
	water_modifier = false,
}

function CoreHeatConvectorBase:SetPostConsumption()
	if self.post_consumption == 100 then
		return
	end
	TerraformingBuilding.SetPostConsumption(self)
	if self.post_consumption == 0 then
		self.disable_water_modifier = ObjectModifier:new{target = self, prop = "disable_water_consumption", amount = 1}
		return
	end
	self.water_modifier = ObjectModifier:new{target = self, prop = "water_consumption", percent = self.post_consumption - 100}
end

function CoreHeatConvectorBase:ResetPostConsumption()
	if self.post_consumption == 100 then
		return
	end
	TerraformingBuilding.ResetPostConsumption(self)
	if self.disable_water_modifier then
		self.disable_water_modifier:Remove()
		self.disable_water_modifier = false
	elseif self.water_modifier then
		self.water_modifier:Remove()
		self.water_modifier = false
	end
end

function CoreHeatConvectorBase:GetHeatRange()
	return 10 * self.UIRange * guim
end

function CoreHeatConvectorBase:GetHeatBorder()
	return const.SubsurfaceHeaterFrameRange
end

---- Vegetation plant locking

local function LockDefaultLockedVegetationPlant()
	ForEachPreset(Vegetation, function(plant)
		if plant.Locked then
			LockVegetationPlant(plant.id, "default")
		end
	end)
end

OnMsg.CityStart = LockDefaultLockedVegetationPlant

GameVar("VegetationPlantTechLocks", {})

--[[@@@
	Locks a vegetation plant from the plant selector. Once locked a plant will no longer be selectable for current and future farms until unlocked. Already selected vegetation plants are unaffected.

	@function void Gameplay@LockVegetationPlant(string plant, string lock_id)
	@param string plant - The template name of the plant to be locked.
	@param string lock_id - Lock id of the lock. For a plant to be unlocked all unique locks must be removed.
	@result void
]]
function LockVegetationPlant(plant, lock_id)
	local locks = VegetationPlantTechLocks[plant] or {}
	VegetationPlantTechLocks[plant] = locks
	locks[lock_id] = true
end

--[[@@@
	Removes a lock or all locks from a vegetation plant. Unlocked plants will appear in the vegetation plant selector of all current and future farms.

	@function void Gameplay@UnlockVegetationPlant(string plant[, string lock_id])
	@param string plant - The template name of the crop to be unlocked.
	@param string lock_id - Optional. Lock id of the lock. For a plant to be unlocked all unique locks must be removed. If omitted all locks for the relevant plant will be removed.
	@result void
]]
function UnlockVegetationPlant(plant, lock_id)
	if not lock_id then
		VegetationPlantTechLocks[plant or false] = nil
	else
		local locks = VegetationPlantTechLocks[plant or false]
		if locks then
			locks[lock_id] = nil
			if next(locks) == nil then
				VegetationPlantTechLocks[plant or false] = nil
			end
		end
	end
end

--[[@@@
	Tests vegetation plant lock state controlled by LockVegetationPlant and UnlockVegetationPlant functions.

	@function bool ret Gameplay@IsVegetationPlantAvailable(string plant)
	@param string plant - The template name of the vegetation.
	@result bool ret - Whether the vegetation plant is unlocked.
]]
function IsVegetationPlantAvailable(plant)
	if type(plant) == "table" then
		plant = plant.id
	end
	
	return not VegetationPlantTechLocks[plant]
end

local show_soil_quality_overlay_title = T(12197, "Show Soil Quality overlay")
local hide_soil_quality_overlay_title = T(12198, "Hide Soil Quality overlay")

DefineClass.SoilOverlayInfopanelButtonBuilding =
{
}

function SoilOverlayInfopanelButtonBuilding:IsSoilOverlayAvailable()
	return true
end

function SoilOverlayInfopanelButtonBuilding:UIUpdateOverlayButton(button)
	if show_overlay == "soil_transparent" then
		button:SetIcon("UI/IconsRemaster/IPButtons/cancel.tga")
		button:SetRolloverImageColor("green")	
		button.RolloverTitle = hide_soil_quality_overlay_title
	else
		button:SetIcon("UI/IconsRemaster/IPButtons/soil_grid.tga")
		button.RolloverTitle = show_soil_quality_overlay_title
		button:SetRolloverImageColor("blue")	
	end
end

----

DefineClass.VegetationPlant = 
{
	__parents = { "ThreeHarvestTypesBuilding" , "SoilOverlayInfopanelButtonBuilding", "Modifiable" },
	properties =
	{
		{ template = true, category = "Terraforming", name = T(11845, "Plant vegetation interval(hours)"), id = "vegetation_interval", scale = 10 , editor = "number", default = 20},
		{ category = "Terraforming", id = "consumption_multiplier", modifiable = true, default = 100, editor = "number" },
	},
	plant_hexes = false,
	use_shape_selection = false,
}

function VegetationPlant:Init()
	local meta = self:GetPropertyMetadata("vegetation_interval")
	self.building_update_time = MulDivRound(self.vegetation_interval, const.HourDuration, meta.scale)
end

function VegetationPlant:GetHarvestTypesTable()
	return veg_preset_lookup
end

function VegetationPlant:GameInit()
	assert(self:GetMap() == MainMap)
	self:UpdateConsumptionAmount()
end

local HexToStorage = HexToStorage
local StorageToHex = StorageToHex

function VegetationPlant:GetResourceInRange(resource)
	local hexes = self:GetPlantHexes()
	local sum = 0
	for _, hex in ipairs(hexes) do
		local x, y = HexToStorage(hex:x(), hex:y())
		local data = VegetationGrid:get(x, y)
		if band(data, grown_mask) == grown_mask then
			local preset = veg_preset_lookup[band(data, id_mask)]
			if preset.output_resource == resource then
				sum = sum + preset.output_amount
			end
		end
	end
	return sum
end

function VegetationPlant:GetGrownPlantsWithNoRequestorInRange()
	local hexes = self:GetPlantHexes()
	local sum = 0
	for _, hex in ipairs(hexes) do
		local x, y = HexToStorage(hex:x(), hex:y())
		local pt_world_pos = point(HexToWorld(hex:x(), hex:y()))
		local data = VegetationGrid:get(x, y)
		local is_grown = (data & grown_mask) == grown_mask
		local is_in_cd = (data & is_in_seed_cooldown) == is_in_seed_cooldown
		local is_withering = (data & wither_mask) == wither_mask
		if is_grown and not is_withering and not is_in_cd then
			if self:MapCount(pt_world_pos, const.HexSize, "VegetationTaskRequester") <= 0 then
				sum = sum + 1
			end
		end
	end
	return sum
end

function VegetationPlant:CheckHarvestRequirements(harvest_type)
	return CheckMinTerraformingRequirements(harvest_type)
end

function VegetationPlant:GetSeedsInRange()
	return self:GetResourceInRange("Seeds")
end

function VegetationPlant:BuildingUpdate()
	if not self.working then
		return
	end
	self:TryPlantVegetation()
end

function VegetationPlant:PlaceVegetation(q, r, existing_preset)
	local veg = self:GetCurrentHarvestType()
	if not veg then
		self:UpdateWorking()
		return
	end
	if veg == existing_preset then
		return
	end
	PlaceVegetation(self:GetMap(), q, r, veg, existing_preset)
	self:Consume_Internal(self.consumption_amount)
	self:UpdateConsumptionAmount()
end

function VegetationPlant:UpdateConsumptionAmount()
	local veg = self:GetCurrentHarvestType()
	if not veg then
		self.consumption_amount = 0
	else
		self.consumption_amount = MulDivRound(self.consumption_multiplier, veg.placement_consumption_amount, 100)
	end
	self:UpdateConsumption()
	self:UpdateConsumptionSign()
end

function VegetationPlant:IsSupplyGridDemandStoppedByGame()
	return BaseBuilding.IsSupplyGridDemandStoppedByGame(self) or not self:HasHarvestTypeSelected() or g_RainDisaster == "toxic"
end

function VegetationPlant:SetHarvestType(id, idx, broadcast)
	ThreeHarvestTypesBuilding.SetHarvestType(self, id, idx, broadcast)
	self:UpdateConsumptionAmount()
	self:UpdateWorking()
end

function VegetationPlant:UpdateConsumptionSign()
	if self:CanConsume() then
		self:AttachSign(false, "SignNoConsumptionResource")
	else
		self:AttachSign(true, "SignNoConsumptionResource")
	end
end

function VegetationPlant:CanConsume()
	return HasConsumption.CanConsume(self) and self.consumption_amount <= self.consumption_stored_resources
end

function VegetationPlant:GetWorkNotPossibleReason()
	if not self:HasHarvestTypeSelected() then
		return "NoCrop"
	end
	if g_RainDisaster == "toxic" then
		return "ToxicRain"
	end
	return ElectricityConsumer.GetWorkNotPossibleReason(self) or ShiftsBuilding.GetWorkNotPossibleReason(self)
end

function GetAvgSoilQualityInShape(shape)
	local sum = 0
	for _, hex in ipairs(shape) do
		sum = sum + GetSoilQuality(hex:xy())
	end
	assert(#shape > 0)
	return sum/#shape
end

function GetHighestSoilQualityInShape(shape)
	local max = 0
	for _, hex in ipairs(shape) do
		max = Max(max, GetSoilQuality(hex:xy()))
	end
	return max
end

function VegetationPlant:GetAvgSoilQualityInRange()
	local hexes = self:GetPlantHexes()
	return GetAvgSoilQualityInShape(hexes)
end

function VegetationPlant:GetHighestSoilQualityInRange()
	local hexes = self:GetPlantHexes()
	return GetHighestSoilQualityInShape(hexes)
end 

function UIVegCropUpdate(ui_section, plant, index)
	if plant.harvest_type[index] == plant.no_harvest_type_id then
		ui_section:SetIcon("UI/IconsRemaster/Sections/select_plant.tga")
		ui_section.idIcon:SetColumns(1)
	else
		local vegetation = plant:GetHarvestTypesTable()[plant.harvest_type[index]]
		ui_section:SetIcon(vegetation.display_icon)
		ui_section.idIcon:SetColumns(2)
	end
	ui_section:SetTitle(T{458439080499, "<GetHarvestType(idx)>", idx = index})
	local preset = plant:GetHarvestTypeInfo(index)
	ui_section:SetRolloverTitle(preset and T{12616, "<name> ", name = preset.display_name} or T(12643, "Select new vegetation type"))
	ui_section.GetRolloverText = function(self)
		local texts = {}
		if preset then
			texts = {
				T{3978, "<em><description></em><newline>", description = preset.description},
				T{12003, "Min Soil Quality<right><number>%", number = preset.min_soil_quality},
				T{12004, "Seeds required<right><resource(number, res)>", number = preset.placement_consumption_amount, res = "Seeds"},
				T{12005, "Growth time<right><time(growth_time)>", preset},
			}
			local soil_quality_change = preset.add_local_soil_quality_on_grown
			if preset.output_amount > 0 then
				texts[#texts+1] = T{12006, "Harvest<right><resource(number, res)>", number = preset.output_amount, res = preset.output_resource }
			end
			if soil_quality_change > 0 then
				texts[#texts+1] = T{12097, "Soil Quality increase<right><green><number>%</green>", number = soil_quality_change / const.SoilGridScale}
			elseif soil_quality_change < 0 then
				texts[#texts+1] = T{12098, "Soil Quality decrease<right><red><number>%</red>", number = soil_quality_change / const.SoilGridScale * -1}
			end
		else
			texts[#texts+1] = T(12644, "Vegetation types have different requirements and effects on the local Soil Quality.")
		end
		texts[#texts+1] = T(316, "<newline>")
		if not plant.working then
			texts[#texts+1] = T(12645, "<em>The vegetation plant is not working. No more vegetation will be planted.</em>") 
		end
		return table.concat(texts, "\n<left>")
	end
end

local function UpdateAllVegPlants(map)
	local plants = map:MapGet("map", "VegetationPlant")
	for _, plant in ipairs(plants) do
		plant:UpdateConsumption()
		plant:UpdateWorking()
	end
end

function OnMsg.RainDisasterStart(map)
	if map == MainMap and g_RainDisaster == "toxic" then
		UpdateAllVegPlants(map)
	end
end

function OnMsg.RainDisasterEnd(map, rain_type)
	if map == MainMap and rain_type == "toxic" then
		UpdateAllVegPlants(map)
	end
end

DefineClass.ForestationPlantBase =
{
	__parents = { "VegetationPlant", "UIRangeBuilding", "TerraformingBuildingBase" },
	properties =
	{
		{id = "UIRange", name = T(643, "Range"), editor = "number", default = 25, min = 10, max = 25, no_edit = true, dont_save = true},
	},
	UIRange = 25,
	range_prev = false,
	default_harvest_type_id = "Lichen",
	use_shape_selection = true,
	vegetation_terraforming_threshold = 40 * const.ResourceScale,
}

function ForestationPlantBase:Init()
	self.range_prev = self.UIRange
end

function ForestationPlantBase:UIGetHint()
	return T(12007, "<left_click> Select plant type<newline><em>Ctrl + <left_click> on plant type</em> Select in all Forestation Plants")
end

function ForestationPlantBase:UIGetHintGamepad()
	return T(12008, "<ButtonA> Select plant type<newline><em><ButtonX> on plant type</em> Select in all Forestation Plants")
end


function ForestationPlantBase:GetCropPresets()
	local presets = {}
	for _, preset in ipairs(veg_preset_lookup) do
		if preset.group ~= "Vegetable" and IsVegetationPlantAvailable(preset) then
			presets[#presets + 1] = preset
		end
	end
	return presets
end

function ForestationPlantBase:UpdateAttachedSigns()
	if g_RainDisaster == "toxic" then
		self:AttachSign(g_RainDisaster == "toxic", "SignNotWorking")
	end
	ElectricityConsumer.UpdateAttachedSigns(self)
end

function ForestationPlantBase:GetDefaultPlantShape(pos)
	return GetHexesInCircle(pos, self:GetForestationRange())
end

function ForestationPlantBase:GetPlantHexes()
	if self.range_prev ~= self.UIRange then
		self.plant_hexes = false
		self.range_prev = self.UIRange
	end
	if self.plant_hexes then
		return self.plant_hexes
	end
	self.plant_hexes = GetHexesInCircle(self, self:GetForestationRange())
	return self.plant_hexes
end

local soil_grid_zero = const.SoilZeroTarget

function ForestationPlantBase:TryPlantVegetation()
	local hexes = self:GetPlantHexes()
	local chosen_hexes = {}
	local chosen_hex_s_q
	local current_plant_preset = self:GetCurrentHarvestType()
	local is_lichen = current_plant_preset.id == "Lichen"
	local max_soil_quality_veg = 0
	local max_soil_quality_hexes_containing_other_veg = {}
	local rand3_4 = SessionRandom:Random(4) ~= 0
	local map = self:GetMap()
	for _, hex in ipairs(hexes) do
		local q, r = hex:xy()
		local x, y = HexToStorage(q, r)
		local data = VegetationGrid:get(x, y)
		if CanVegetationGrowAt(map, data, q, r) then
			local preset_id = band(data, id_mask)
			local preset = preset_id ~= 0 and veg_preset_lookup[preset_id]
			local s_q = SoilGrid:get(x, y)
			if not preset then
				if is_lichen and rand3_4 then
					if #chosen_hexes == 0 or s_q > chosen_hex_s_q then
						chosen_hexes = {hex}
						chosen_hex_s_q = s_q
					elseif s_q == chosen_hex_s_q then
						chosen_hexes[#chosen_hexes + 1] = hex
					end
				else
					if s_q - soil_grid_zero >= current_plant_preset.min_soil_quality * const.SoilGridScale then
						chosen_hexes[#chosen_hexes + 1] = hex
					end
				end
			elseif #chosen_hexes == 0 and not table.find(self.harvest_type, preset_id) then
				if s_q > max_soil_quality_veg then
					max_soil_quality_veg = s_q
					max_soil_quality_hexes_containing_other_veg = {hex}
				elseif s_q == max_soil_quality_veg then
					max_soil_quality_hexes_containing_other_veg[#max_soil_quality_hexes_containing_other_veg + 1] = hex
				end
			end
		end
	end
	if #chosen_hexes > 0 then
		local chosen_hex, idx = table.rand(chosen_hexes)
		self:PlaceVegetation(chosen_hex:xy())
		if ActiveLaws.Policy_ForestationEffort and #chosen_hexes > 1 then
			local idx2 = idx
			repeat
				idx2 = 1 + (idx2 + AsyncRand()) % #chosen_hexes
			until idx2 ~= idx
			self:PlaceVegetation(chosen_hexes[idx2]:xy())
		end
	elseif #max_soil_quality_hexes_containing_other_veg > 0 then
		local max_soil_quality_hex, idx = table.rand(max_soil_quality_hexes_containing_other_veg)
		local q, r =  max_soil_quality_hex:xy()
		local preset = veg_preset_lookup[band(VegetationGrid:get(HexToStorage(q, r)), id_mask)]
		assert(preset)
		self:PlaceVegetation(q, r, preset)
		if ActiveLaws.Policy_ForestationEffort and #max_soil_quality_hexes_containing_other_veg > 1 then
			local idx2 = idx
			repeat
				idx2 = 1 + (idx2 + AsyncRand()) % #max_soil_quality_hexes_containing_other_veg
			until idx2 ~= idx
			local q, r =  max_soil_quality_hexes_containing_other_veg[idx2]:xy()
			local preset = veg_preset_lookup[band(VegetationGrid:get(HexToStorage(q, r)), id_mask)]
			assert(preset)
			self:PlaceVegetation(q, r, preset)
		end
	end
end

function ForestationPlantBase:GetForestationRange()
	return 10 * self.UIRange * guim
end

function ForestationPlantBase:GetTerraformingBoostSol()
	if GetTerraformParam(self.terraforming_param) < self.vegetation_terraforming_threshold then
		return self.terraforming_boost_sol * (ActiveLaws.Policy_ForestationEffort and 2 or 1)
	end
	return 0
end

function OnMsg.SelectionRemoved(obj)
	if obj:IsKindOf("SoilOverlayInfopanelButtonBuilding") and show_overlay == "soil_transparent" then
		HideOverlay()
	end
end

DefineClass.OpenFarmBase =
{
	__parents = { "VegetationPlant" , "LifeSupportConsumer"},
	default_harvest_type_id = "Herbs",
	
	GetBuildMenuProductionText = GetFarmProductionText,
}

function OpenFarmBase:GameInit()
	assert(self:GetMap() == MainMap)
	for _, hex in ipairs(self:GetPlantHexes()) do
		local q, r = hex:x(), hex:y()
		local x, y = HexToStorage(q, r)
		local data = VegetationGrid:get(x, y)
		if band(data, forbid_growth) == forbid_growth then
			data = band(data, bnot(forbid_growth))
			VegetationGrid:set(x, y, data)
		end
	end
end

function OpenFarmBase:UIGetHint()
	return T(12009, "<left_click> Select plant type<newline><em>Ctrl + <left_click> on plant type</em> Select in all Open Farms")
end

function OpenFarmBase:UIGetHintGamepad()
	return T(12010, "<ButtonA> Select plant type<newline><em><ButtonX> on plant type</em> Select in all Open Farms")
end

function OpenFarmBase:GetCropPresets()
	local presets = {}
	for _, preset in ipairs(Presets["Vegetation"]["Vegetable"]) do
		if IsVegetationPlantAvailable(preset) then
			presets[#presets + 1] = preset
		end
	end
	return presets
end

function OpenFarmBase:UpdateAttachedSigns()
	if g_RainDisaster == "toxic" then
		self:AttachSign(g_RainDisaster == "toxic", "SignNotWorking")
	end
	ElectricityConsumer.UpdateAttachedSigns(self)
	LifeSupportConsumer.UpdateAttachedSigns(self)
end

function OpenFarmBase:GetFoodInRange()
	return self:GetResourceInRange("Food")
end

function OpenFarmBase:GetDefaultPlantShape(pos)
	local shape = GetEntityOutlineShape(self.entity)
	local plant_hexes = {}
	local q, r = WorldToHex(pos)
	local hex_pos = point(q, r)
	for _, hex in ipairs(shape) do
		local cur_pos = hex_pos + hex
		plant_hexes[#plant_hexes + 1] = cur_pos
	end
	return plant_hexes
end

function OpenFarmBase:GetPlantHexes()
	if self.plant_hexes then
		return self.plant_hexes
	end
	local shape = GetEntityOutlineShape(self.entity)
	self.plant_hexes = {}
	local q, r = WorldToHex(self:GetPos())
	local hex_pos = point(q, r)
	local map = self:GetMap()
	for _, hex in ipairs(shape) do
		local cur_pos = hex_pos + hex
		if map:IsPassable(HexToWorld(cur_pos:x(), cur_pos:y())) then
			self.plant_hexes[#self.plant_hexes + 1] = cur_pos
		end
	end
	return self.plant_hexes
end

function OpenFarmBase:BuildingDailyUpdate(day)
	local count = self:GetGrownPlantsWithNoRequestorInRange()
	if count > 0 then
		local map = self:GetMap()
		local twidth, theight = map.Width, map.Height
		for i = 1, #self.command_centers do
			local cc = self.command_centers[i]
			count = PromoteTrees(cc, twidth, theight, count, "Vegetable")
			
			if count <= 0 then
				break
			end
		end		
	end
end

function OpenFarmBase:TryPlantVegetation()
	local hexes = self:GetPlantHexes()
	local iterations = 3 + SessionRandom:Random(3)
	for i = 1, iterations do
		local chosen_hexes = {}
		local chosen_hex_s_q = 0
		for _, hex in ipairs(hexes) do
			local x, y = HexToStorage(hex:xy())
			local data = VegetationGrid:get(x, y)
			if not DoesContainVegetation(data) and band(data, forbid_growth) ~= forbid_growth then
				local s_q = SoilGrid:get(x, y)
				if #chosen_hexes == 0 or s_q > chosen_hex_s_q then
					chosen_hexes = {hex}
					chosen_hex_s_q = s_q
				elseif s_q == chosen_hex_s_q then
					chosen_hexes[#chosen_hexes + 1] = hex
				end
			end
		end
		if #chosen_hexes > 0 then
			local chosen_hex = table.rand(chosen_hexes)
			self:PlaceVegetation(chosen_hex:xy())
		end
	end
end

local open_farm_electricity_grid_connection_shape = false
function OpenFarmBase:GetSupplyGridConnectionShapePoints(supply_resource)
	if supply_resource == "electricity" then
		if not open_farm_electricity_grid_connection_shape then
			local world_vector = Rotate(self:GetSpotPos(self:GetSpotBeginIndex("Tube")) - self:GetPos(), -self:GetAngle())
			open_farm_electricity_grid_connection_shape = {point(WorldToHex(world_vector))}
		end
		return open_farm_electricity_grid_connection_shape
	end
	return self:GetShapePoints(supply_resource)
end