GameVar("Terraforming", function()
	local tbl = {}
	for key in pairs(TerraformingParamDefs) do
		tbl[key] = 0
	end
	return tbl
end)

const.TerraformingParamSuffix = "TP"

const.TerraformingScale = const.Scale.Terraforming
MaxTerraformingValue = 100 * const.TerraformingScale
ExcessTerraformingValue = 2 * const.TerraformingScale -- used to avoid flickering at max value

function TFormat.tfparam(context_obj,value)
	return T{4341, "<value>", value = value/const.TerraformingScale}
end

function GetTerraformParamName(name)
	for key, def in pairs(TerraformingParamDefs) do
		if def.alias == name then
			return key
		end
	end
	return name
end
	
function ChangeTerraformParam(name, change)
	name = GetTerraformParamName(name)
	local value = Terraforming[name]
	if not value then
		assert(false, "No such terraforming param: " .. tostring(name))
		return 0
	end
	return SetTerraformParam(name, value + change)
end

GameVar("TerraformingThresholds", {})

local function UpdateTerraformingThreshold(id)
	local reached = TerraformingThresholds[id] == 0
	local remaining = 0
	for _, preset in ipairs(Presets.TerraformingParam.Default) do
		local value = GetTerraformParam(preset.id)
		local value_pct = MulDivTrunc(value, 100, MaxTerraformingValue)
		for _, item in ipairs(preset.Threshold) do
			if item.Id == id then
				local threshold = item.Threshold
				local hysteresis = reached and item.Hysteresis or 0
				if value_pct + hysteresis < threshold then
					remaining = remaining + 1
				end
			end
		end
	end
	TerraformingThresholds[id] = remaining
	if reached and remaining ~= 0 then
		Msg("TerraformThresholdPassed", id, false)
	elseif not reached and remaining == 0 then
		Msg("TerraformThresholdPassed", id, true)
	end
	return remaining
end

function GetTerraformingThresholdProgress(id, max)
	max = max or 100
	local reached = TerraformingThresholds[id] == 0
	local sum, count = 0, 0
	for _, preset in ipairs(Presets.TerraformingParam.Default) do
		local value = GetTerraformParam(preset.id)
		local value_pct = MulDivTrunc(value, 100, MaxTerraformingValue)
		for _, item in ipairs(preset.Threshold) do
			if item.Id == id then
				local threshold = item.Threshold
				local hysteresis = reached and item.Hysteresis or 0
				local progress = MulDivTrunc(max, value_pct + hysteresis, threshold)
				sum = sum + Min(max, progress)
				count = count + 1
			end
		end
	end
	return sum / count
end

function FormatTerraformingThresholdRequirements(id, skip_names, skip_sep)
	local texts = {}
	for _, preset in ipairs(Presets.TerraformingParam.Default) do
		local value = GetTerraformParam(preset.id)
		for _, item in ipairs(preset.Threshold) do
			if item.Id == id then
				local threshold = MulDivRound(MaxTerraformingValue, item.Threshold, 100)
				if skip_names then
					texts[#texts + 1] = T{12559, "<resource(threshold,param)>", threshold = threshold, param = preset.alias or preset.id}
				else
					texts[#texts + 1] = T{12560, "<resource(threshold,param)> <name>", threshold = threshold, param = preset.alias or preset.id, name = preset.display_name}
				end
			end
		end
	end
	if #texts == 0 then
		return ""
	elseif #texts == 1 then
		return texts[1]
	elseif #texts == 2 and not skip_sep then
		return table.concat(texts, T(12561, " and "))
	end
	if skip_sep then
		return table.concat(texts, " ")
	end
	return table.concat(texts, T(1000736, ", "))
end

TFormat.tp_threshold = function(context_obj, id, skip_names, skip_sep)
	return FormatTerraformingThresholdRequirements(id, skip_names, skip_sep)
end

TFormat.tp_progress = function(context_obj, id)
	return T{12562, "<percent(progress)>", progress = GetTerraformingThresholdProgress(id)}
end

function IsTerraformingThresholdReached(id)
	return TerraformingThresholds[id] == 0
end

function GetModifiedTerraformingThreshold(threshold, id)
	return threshold
end

function GetTerraformingThreshold(param_name, id, default)
	param_name = GetTerraformParamName(param_name)
	local preset = Presets.TerraformingParam.Default[param_name]
	for _, item in ipairs(preset.Threshold) do
		if item.Id == id then
			return item.Threshold
		end
	end
	if not default then
		assert(false, print_format("No such terraforming threshold:", param_name, "-", id))
		return
	end
	return default
end

local function UpdateTerraformEffects(param)
	local value = GetTerraformParam(param)
	local preset = Presets.TerraformingParam.Default[param]
	for _, boost in ipairs(preset.Boost) do
		local id = "TP Boost " .. param
		local amount = MulDivRound(boost.Amount, value, MaxTerraformingValue)
		local percent = MulDivRound(boost.Percent, value, MaxTerraformingValue)
		local mod
		if amount ~= 0 or percent ~= 0 then
			mod = Modifier:new{
				prop = boost.Prop, 
				amount = amount,
				percent = percent,
				id = boost.Id or id,
			}
		end
		MainCity:SetLabelModifier(boost.Label, id, mod)
	end
	for _, item in ipairs(preset.Threshold) do
		UpdateTerraformingThreshold(item.Id)
	end
end

function UpdateTerraformingThresholds()
	for _, preset in ipairs(Presets.TerraformingParam.Default) do
		for _, item in ipairs(preset.Threshold) do
			UpdateTerraformingThreshold(item.Id)
		end
	end
end

function OnMsg.CityStart()
	for _, preset in ipairs(Presets.TerraformingParam.Default) do
		UpdateTerraformEffects(preset.id)
	end
end

function SetTerraformParam(name, value)
	name = GetTerraformParamName(name)
	if not Terraforming[name] then
		assert(false, "No such terraforming param: " .. tostring(name))
		return 0, 0
	end
	if IsGameRuleActive("NoTerraforming") then
		assert(false, "Terraforming progress while NoTerraforming rule is active!")
		return 0, 0
	end
	
	local old_excessive = Terraforming[name] or 0
	local new_excessive = Clamp(value, 0, MaxTerraformingValue + ExcessTerraformingValue)
	
	local old_value = Clamp(old_excessive, 0, MaxTerraformingValue)
	local new_value = Clamp(new_excessive, 0, MaxTerraformingValue)
	
	if old_excessive ~= new_excessive then
		Terraforming[name] = new_excessive
		if old_value ~= new_value then
			UpdateTerraformEffects(name)
			Msg("TerraformParamChanged", name, new_value, old_value)
		end
	end
	
	return new_value, new_value - old_value
end

function SetTerraformParamPct(name, pct)
	return SetTerraformParam(name, pct * MaxTerraformingValue / 100)
end

function GetTerraformParam(name)
	name = GetTerraformParamName(name)
	return Clamp(Terraforming[name] or 0, 0, MaxTerraformingValue)
end

function GetTerraformParamPct(name)
	return GetTerraformParam(name) * 100 / MaxTerraformingValue
end

function GetOverallTerraforming()
	local sum = 0
	local count = 0
	for name, value in pairs(Terraforming) do
		sum = sum + Clamp(value, 0, MaxTerraformingValue)
		count = count + 1
	end
	return count > 0 and sum / count or 0
end

function GetOverallTerraformingPct()
	return MulDivTrunc(GetOverallTerraforming(), 100, MaxTerraformingValue)
end

function GetVegetationEntities(first_element)
	return GetEntitiesFromClass("VegetationEntityClass", first_element)
end



-- editors nested_list class
DefineClass.TerraformingParamAmount = {
	__parents = { "PropertyObject", },
	properties = {
		{ id = "param", name = "Terraforming Param", editor = "choice", default = false, items = PresetsCombo("TerraformingParam"),},
		{ id = "amount", name = "Amount", editor = "number", default = false, scale = const.TerraformingScale},
	},
}

local function FrmtTValue(name, value)
	local param  = Presets.TerraformingParam.Default[name]
	local mul = const.TerraformingScale
	local d1 = MulDivTrunc(value, 10, mul) % 10
	local d2 = MulDivTrunc(value, 100, mul) % 10
	if d1==0 and d2==0 then
		return T{11723, "<n>%", n = value / mul}..(param.display_name)
	else
		return T{11724, "<n>.<d1><d2>%", n = value / mul, d1 = d1, d2 = d2}..(param.display_name)
	end		
end

function TerraformingParamAmount:GetEditorView() 
	if not self.param then
		return self.EditorView
	end
	return self.amount and FrmtTValue(self.param, self.amount) or Untranslated("<param>")
end

----

local function ApplyAmbientTemperature(grid, t_new, t_old)
	local t_max = MaxTerraformingValue
	local thres_pct = GetTerraformingThreshold("Temperature", "ColdAreaStop")
	local thres = MulDivRound(t_max, thres_pct, 100)
	if thres == 0 then
		return
	end
	local max_heat = const.MaxHeat
	local old_boost = Clamp(MulDivRound(max_heat, t_old - thres, t_max - thres), 0, max_heat)
	local new_boost = Clamp(MulDivRound(max_heat, t_new - thres, t_max - thres), 0, max_heat)
	if old_boost == new_boost then
		return
	end
	Heat_AddAmbient(grid, new_boost - old_boost)
end

function OnMsg.TerraformParamChanged(name, value, old_value)
	if name ~= "Temperature" then return end
	local heat_grid = MainMap.heat_grid
	ApplyAmbientTemperature(heat_grid.grid_target, value, old_value)
	heat_grid:OnHeatGridChanged()
end

function OnMsg.ApplyHeaters(grid)
	ApplyAmbientTemperature(grid.grid_target, GetTerraformParam("Temperature"), 0)
end

----

GameVar("BreathableAtmosphere", false)

function SetAtmosphereBreathable(breathable)
	if BreathableAtmosphere == (breathable or false) then
		return
	end
	BreathableAtmosphere = breathable
	local mod_air, mod_electricity
	if breathable then
		mod_air = Modifier:new{
			prop = "disable_air_consumption", 
			amount = 1,
			percent = 0,
			id = "BreathableAtmosphere",
		}
		mod_electricity = Modifier:new{
			prop = "electricity_consumption", 
			amount = 0,
			percent = -const.Terraforming.OpenDome_ElectricityReduction,
			id = "BreathableAtmosphere",
		}
	end

	local city = MainCity
	local map = MainMap

	city:SetLabelModifier("Building", "BreathableAtmosphere_AirConsumption", mod_air)
	city:SetLabelModifier("Dome", "BreathableAtmosphere_ElectricityConsumption", mod_electricity)
	
	for _, dome in ipairs(city.labels.Dome) do
		dome:UpdateSupplyInterruptionStatuses()
	end
	local rule_nopolitics = IsGameRuleActive("NoPolitics")
	if breathable then
		local notif_id = not rule_nopolitics and "AtmosphereBreathable" or "AtmosphereBreathableNoPoliticsRule" -- popup preset has the same id as notification
		AddOnScreenNotification(notif_id,
			function(cur_obj, params, res)
				if rule_nopolitics then
					if res == 1 then 
						SetOpenAirBuildings(true)
						RemoveOnScreenNotification(notif_id, map)
					end	
				else
					RemoveOnScreenNotification(notif_id, map)
				end
			end, nil, nil, map)
		local Affect = Colonist.Affect
		for _, colonist in ipairs(city.labels.Colonist) do
			if colonist.outside_start then
				Affect(colonist, "StatusEffect_Suffocating_Outside", false)
			else
				Affect(colonist, "StatusEffect_Suffocating", false)
				Affect(colonist, "StatusEffect_Freezing", false)
			end
		end
	else
		SetOpenAirBuildings(false)
		if not rule_nopolitics then
			local law = ActiveLaws.Policy_OpenDomes
			if law then
				law:Deactivate()
			end
		end
		RemoveOnScreenNotification("AtmosphereBreathable", map)
		RemoveOnScreenNotification("AtmosphereBreathableImminentFailure", map)
		local time_now = GameTime()
		for _, colonist in ipairs(city.labels.Colonist) do
			if colonist.outside_start then
				colonist.outside_start = time_now
			end
		end
	end
	
	Msg("BreathableAtmosphereChanged", breathable, map)
end

function GetAtmosphereBreathable(map)
	return map == MainMap and BreathableAtmosphere
end

function OnMsg.TerraformThresholdPassed(id, reached)
	if id == "AtmosphereBreathable" then
		SetAtmosphereBreathable(reached)
	elseif id == "AtmosphereBreathableWarning" then
		if reached then
			RemoveOnScreenNotification("AtmosphereBreathableImminentFailure", MainMap)
		elseif GetAtmosphereBreathable(MainMap) then
			AddOnScreenNotification("AtmosphereBreathableImminentFailure", nil, nil, nil, MainMap)
		end
	elseif id == "AtmosphereDecay" then
		SetAtmosphereDecay(reached)
	elseif id == "AtmosphereCleared" then
		RemoveOnScreenNotification("AtmosphereCleared", MainMap)
		RemoveOnScreenNotification("AtmosphereCleared2", MainMap)
		if reached then
			AddOnScreenNotification("AtmosphereCleared", nil, nil, nil, MainMap)
			SetNormalLightmodelList("Terraformed", MainMap)
			Msg("AtmosphereChanged", true)
		else
			AddOnScreenNotification("AtmosphereCleared2", nil, nil, nil, MainMap)
			SetNormalLightmodelList("TheMartian", MainMap)
			Msg("AtmosphereChanged", false)
		end
	end
end

function GetNextThresholdPercent(tparam_id)
	local value = GetTerraformParam(tparam_id)		
	local value_pct = MulDivTrunc(value, 100, MaxTerraformingValue)
	local preset = TerraformingParamDefs[tparam_id]
	local min, itm = false, false
	for _, item in ipairs(preset.Threshold) do
		local threshold = item.Threshold
		if threshold>value_pct and (not min or threshold<min) then--and threshold.Description
			min =  threshold
			itm = item
		end
	end
	return min, itm
end

function OnMsg.TerraformThresholdPassed(id, reached)
	ObjModified(g_TerraformingParamsBarContextObj)
end

----

GameVar("AtmosphereDecayThread", false)
function GetMagneticShieldsCount()
	return g_SpecialProjectCompleted and g_SpecialProjectCompleted["LaunchSpaceSunshade"] or 0
end

function GetAtmosphereDecayReduct()
	local reduct = 0
	for _, generator in ipairs(MainCity.labels.MagneticFieldGenerator) do
		if generator.working then
			reduct = reduct + generator.decay_atmosphere_reduct
		end
	end
	return reduct
end

function GetSolAtmosphereDecay()
	local thres_pct = GetTerraformingThreshold("Atmosphere", "AtmosphereDecay")
	local thres = MulDivRound(thres_pct, MaxTerraformingValue, 100)
	local div = MaxTerraformingValue - thres
	local min = const.Terraforming.Decay_AtmosphereTP_Min
	local max = const.Terraforming.Decay_AtmosphereTP_Max
	local reduct = GetAtmosphereDecayReduct()
	local magnetic_shield = const.Terraforming.Decay_AtmosphereSP_MagneticShield
	local param = GetTerraformParam("Atmosphere")
	local magnetic_shield_projects =  magnetic_shield*(g_SpecialProjectCompleted and GetMagneticShieldsCount() or 0)
	return Max(0, min + MulDivRound(max - min, param - thres, div) - reduct - magnetic_shield_projects)
end

function SetAtmosphereDecay(enabled)
	if not enabled then
		DeleteThread(AtmosphereDecayThread)
	elseif not IsValidThread(AtmosphereDecayThread) then
		AtmosphereDecayThread = CreateGameTimeThread(function()
			local sleep = const.HourDuration / 5			
			local sol = const.DayDuration
			while true do
				Sleep(sleep)
				local decay = MulDivRound( GetSolAtmosphereDecay(), sleep, sol)
				if decay > 0 then
					ChangeTerraformParam("Atmosphere", -decay)
					Msg("AtmosphereDecay", -decay)
				end
			end
		end)
	end
end

function GetTerraformingBoostSum(terraforming_param)
	local buildings = MainCity.labels.TerraformingBuilding or empty_table
	local sum = 0
	for _, building in ipairs(buildings) do
		if building.terraforming_param == terraforming_param then
			sum = sum + building:GetTerraformingBoost()
		end
	end
	return sum
end


function OnMsg.GatherUIBuildingPrerequisites(building, reasons)
	if building.class ~= "StorageSeeds" then return end
	local def = GetResupplyItem("Seeds")
	if def and def.locked then
		table.insert(reasons, T(8958, "Not yet available."))
	end
end