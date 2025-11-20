if FirstLoad or ReloadForDlc then
	g_TerraformingParamsBarContextObj = false
end

function CreateTerraformingBarContextObject()
	--create context object & begin update thread
	if not g_TerraformingParamsBarContextObj then
		g_TerraformingParamsBarContextObj = TerraformingParamsBarObj:new()
	end
	return g_TerraformingParamsBarContextObj
end

OnMsg.ClosePlanetaryView = function()
	CloseDialog("TerraformingOverall") 
end

DefineClass.TerraformingParamsBar = {
	__parents = { "Infobar" },
	properties = {
		{ category = "General", id = "InInfobar", editor = "bool", default = false, }
	},
	navigation_button = "RT",
}

function TerraformingParamsBar:Open(...)
	XDialog.Open(self, ...)	
--	self.idGamepadHint:SetImage(GetPlatformSpecificImagePath(self.navigation_button or "DPadUp"))	
	self:UpdateGamepadHint()
end

function TerraformingParamsBar:UpdateGamepadHint()
	if not IsUIStyleUsingGamepad() or self.InInfobar then
		--self.idGamepadHint:SetVisible(false)
		return
	end
	
	local focus = GetDialog(self.desktop:GetKeyboardFocus())
	local dlg = GetDialog("PlanetaryView")
	if IsKindOf(focus, "PopupNotification") then
	--	self.idGamepadHint:SetVisible(focus.idList:IsFocused(true) and focus.idList:GetSelection()[1] == 1)
	else
	--	self.idGamepadHint:SetVisible(true)
	end
end

function TerraformingParamsBar:OnKillFocus()
	if self.window_state ~= "destroying" then
		self:UpdateGamepadHint()
		UnlockHRXboxLeftThumb("infobar")
		XDialog.OnKillFocus(self)
		ShowGamepadCursor("HUDParts")
	end
end

function TerraformingParamsBar:OnSetFocus()
	XDialog.OnSetFocus(self)
	HideGamepadCursor("HUDParts")
end

function TerraformingParamsBar:OnShortcut(shortcut, ...)
	if shortcut == "RightTrigger" then
		if self:IsFocused(true) then
			self:SetFocus(false,true)
		else	
			self.idAtmosphere:SetFocus(true)
		end
		return "break"
	elseif not self.InInfobar and string.find(shortcut,"LeftThumb") then
		return 
	elseif shortcut == "DPadDown" then
		self:SetFocus(false,true)
		return "break"
	elseif XShortcutToRelation[shortcut] then -- fix changing the gamespeed using DPad while navigating the infobar
		XDialog.OnShortcut(self, shortcut, ...)
		return "break"
	else
		return XDialog.OnShortcut(self, shortcut, ...)
	end
end
--[[
function OnMsg.GamepadUIStyleChanged()
	local TerraformingParamsBar = GetDialog("TerraformingParamsBarDlg")
	if TerraformingParamsBar then TerraformingParamsBar:UpdateGamepadHint() end
end
--]]
--UI text getters
DefineClass.TerraformingParamsBarObj = {
	__parents = { "PropertyObject" },
}

function FormatTerraformingValue(value)
	local v = value * 100
	local mul = MaxTerraformingValue
	local d1 = MulDivTrunc(v, 10, mul) % 10
	local d2 = MulDivTrunc(v, 100, mul) % 10
	if d1 == 0 and d2 == 0 then
		return T{11723, "<n>%", n = v / mul}
	elseif d2 == 0 then
		return T{12199, "<n>.<d1>%", n = v / mul, d1 = d1}
	else
		return T{11724, "<n>.<d1><d2>%", n = v / mul, d1 = d1, d2 = d2}
	end	
end

function FormatTerraformingParam(name)
	return FormatTerraformingValue(GetTerraformParam(name))
end

function TerraformingParamsBarObj:GetParamText(name)
	return FormatTerraformingParam(name)
end

function TerraformingParamsBarObj:GetTerraformingText() 
	local value = GetTerraformParam("Atmosphere") + 
						GetTerraformParam("Temperature") + 
						GetTerraformParam("Water") + 
						GetTerraformParam("Vegetation")
	return FormatTerraformingValue(value / 4)
end

function TerraformingParamsBarObj:GetTerraformingProgress()
	local value = GetTerraformParam("Atmosphere") + 
						GetTerraformParam("Temperature") + 
						GetTerraformParam("Water") + 
						GetTerraformParam("Vegetation")
	return MulDivRound(value, 1, 4 * const.TerraformingScale)
end
function TerraformingParamsBarObj:GetAtmosphereText()  return self:GetParamText("Atmosphere")  end
function TerraformingParamsBarObj:GetTemperatureText() return self:GetParamText("Temperature") end
function TerraformingParamsBarObj:GetWaterText()       return self:GetParamText("Water")       end
function TerraformingParamsBarObj:GetVegetationText()  return self:GetParamText("Vegetation")  end

local function FormatThresholdValue(value, res_name)
	return T{461580670271, "<space><percent(value)>", value = value, space = value<10 and "  " or ""} .. TLookupTag("<icon_" .. res_name .. 'Icon' .. ">")
end

local function GetParamDescription(name)
	local param = TerraformingParamDefs[name]
	assert(param)
	if not param then
		return ""
	end
	local res = name .. const.TerraformingParamSuffix
	local tmp = {}
	for class_name, class in sorted_pairs(BuildingTemplates) do
		local classdef = g_Classes[class.object_class]
		if IsKindOf(classdef, "TerraformingBuildingBase") and class.terraforming_param == name then
			local sum = 0
			for _, building in ipairs(MainCity.labels.TerraformingBuilding) do
				if building.terraforming_param == name and building.class == class_name then
					sum = sum + building:GetTerraformingBoost()
				end
			end
			local display_name = class.display_name_pl
			tmp[#tmp + 1] = {
				text = display_name,
				value = T{12553, "From <building> <right><resource(sum, res)> / Sol<left>", building = display_name, sum = sum, res = res},
			}
			
		end
	end
	TSort(tmp, "text")
	local description = {}
	for i=1,#tmp do
		description[#description + 1] = tmp[i].value
	end
	for _, factor in ipairs(param.Factors) do
		local name = factor.display_name
		local value = factor:GetFactorValue()
		local units = factor.units
		local str
		if units == "PerSol" then
			str = T{12554, "<name><right><resource(value,res)> / Sol<left>", name = name, value = value, res = res}
		else
			str = T{12555, "<name><right><value><left>", name = name, value = value}
		end
		description[#description + 1] = str
	end
			
	table.sortby(param.Threshold, "Threshold")		
	description[#description + 1] = T(229998262071, "<newline><center><em>Thresholds</em><newline><left>")
	for _, threshold in ipairs(param.Threshold) do
		if threshold.Description then
		--<tp_threshold('ColdWaveStop', true, true)>", color_tag = TLookupTag(TerraformingThresholds["ColdWaveStop"] == 0 and "<green>" or "<em>")}
		
			local texts = {FormatThresholdValue(threshold.Threshold, param.id)}
			for param_name, param_val in pairs(TerraformingParamDefs) do
				if param_name~=name then
					local item = table.find_value(param_val.Threshold, "Id", threshold.Id)
					if item then
						texts[#texts+1]  = FormatThresholdValue(item.Threshold, param_name)
					end
				end
			end
			
			local add_text = table.concat(texts, " ")
			description[#description + 1] = T{196774767323, "<left><description> <right><add_text>", 
				description = threshold.Description, 
				add_text = add_text~="" and add_text or "",
				color_tag = TLookupTag("<em>"),
				close_color_tag = TLookupTag("</em>")}
		end
	end
	
	if next(param.Boost) then
		local idx = #description + 1
		local bEfects = false
		for _, boost in ipairs(param.Boost) do
			local effect = ""
			local value = GetTerraformParam(param.id)

			local amount = MulDivRound(boost.Amount, value, MaxTerraformingValue)
			local percent = MulDivRound(boost.Percent, value, MaxTerraformingValue)
			
			if percent~=0 then
				effect = T{694171734243, "<percentWithSign(value)>", value  = percent}
			end
			if amount~=0 then
				effect = T{236078947258, "<FormatSignInt()>", value = amount}
			end
			if effect~="" then
				bEfects = true
				description[#description + 1] = T{543274205478, "<left><building> <right><effect> Production",
				effect = effect,
				building = BuildingTemplates[boost.Label].display_name_pl,
				color_tag = TLookupTag("<em>"),
				close_color_tag = TLookupTag("</em>")			}
			end
		end
		if bEfects then
			table.insert(description,idx, T(676683541489, "<newline><center><em>Effects</em><newline><left>"))
		end
	end
	--if param.description then
	--	description[#description + 1] = T("<newline><center><em>Effects</em><newline><left>")
	--	description[#description + 1] = param.description or nil
	--end
	return table.concat(description, "\n")
end

function TerraformingParamsBarObj:GetTerraformingRollover()
	local items = {}
	items[#items + 1] = T(12617, "Represents the average value of the four terraforming parameters. Gradual changes will accrue over time. Drastic changes will occur upon reaching specific thresholds:\n")
	items[#items + 1] = T{12618, "<color_tag>Liquid water</color><right><tp_threshold('LiquidWater', 'true', 'true')>", color_tag = TLookupTag(TerraformingThresholds["LiquidWater"] == 0 and "<green>" or "<em>")}
	items[#items + 1] = T{12625, "<color_tag>Cold waves end</color><right><tp_threshold('ColdWaveStop', true, true)>", color_tag = TLookupTag(TerraformingThresholds["ColdWaveStop"] == 0 and "<green>" or "<em>")}
	items[#items + 1] = T{12623, "<color_tag>Dust storms end</color><right><tp_threshold('DustStormStop', true, true)>", color_tag = TLookupTag(TerraformingThresholds["DustStormStop"] == 0 and "<green>" or "<em>")}
	items[#items + 1] = TLookupTag(TerraformingThresholds["AtmosphereCleared"] == 0 and "<green>" or "<em>") .. T(403941280652, "Blue Skies") .. Untranslated("</color><right><tp_threshold('AtmosphereCleared', 'true', 'true')>")
	items[#items + 1] = T{12624, "<color_tag>Meteor storms end</color><right><tp_threshold('MeteorStormStop', true, true)>", color_tag = TLookupTag(TerraformingThresholds["MeteorStormStop"] == 0 and "<green>" or "<em>")}
	items[#items + 1] = T{12620, "<color_tag>Toxic rains start</color><right><tp_threshold('ToxicRainStart', true, true)>", color_tag = TLookupTag(TerraformingThresholds["ToxicRainStart"] == 0 and "<green>" or "<em>")}
	items[#items + 1] = T{12619, "<color_tag>Breathable atmosphere</color><right><tp_threshold('AtmosphereBreathable', true, true)>", color_tag = TLookupTag(TerraformingThresholds["AtmosphereBreathable"] == 0 and "<green>" or "<em>")}
	items[#items + 1] = T{12626, "<color_tag>Sustainable grass</color><right><tp_threshold('CanPlantGrass', true, true)>", color_tag = TLookupTag(TerraformingThresholds["CanPlantGrass"] == 0 and "<green>" or "<em>")}
	items[#items + 1] = T{12627, "<color_tag>Sustainable bushes</color><right><tp_threshold('CanPlantBushes', true, true)>", color_tag = TLookupTag(TerraformingThresholds["CanPlantBushes"] == 0 and "<green>" or "<em>")}
	items[#items + 1] = T{12628, "<color_tag>Sustainable pine trees</color><right><tp_threshold('CanPlantTrees', true, true)>", color_tag = TLookupTag(TerraformingThresholds["CanPlantTrees"] == 0 and "<green>" or "<em>")}
	items[#items + 1] = T{12629, "<color_tag>Sustainable mixed trees</color><right><tp_threshold('CanPlantMixedTrees', true, true)>", color_tag = TLookupTag(TerraformingThresholds["CanPlantMixedTrees"] == 0 and "<green>" or "<em>")}
	items[#items + 1] = T{12621, "<color_tag>Clear-water rains start</color><right><tp_threshold('RainStart', true, true)>", color_tag = TLookupTag(TerraformingThresholds["RainStart"] == 0 and "<green>" or "<em>")}
	items[#items + 1] = T{12622, "<color_tag>Toxic rains end</color><right><tp_threshold('ToxicRainStop', true, true)>", color_tag = TLookupTag(TerraformingThresholds["ToxicRainStop"] == 0 and "<green>" or "<em>")}
	items[#items + 1] = T{12630, "<color_tag>Wild vegetation boom</color><right><tp_threshold('VegetationBoom1', true, true)>", color_tag = TLookupTag(TerraformingThresholds["VegetationBoom1"] == 0 and "<green>" or "<em>")}
	items[#items + 1] = T{12631, "<color_tag>Wild vegetation boom</color><right><tp_threshold('VegetationBoom2', true, true)>", color_tag = TLookupTag(TerraformingThresholds["VegetationBoom2"] == 0 and "<green>" or "<em>")}
	items[#items + 1] = T{12632, "<color_tag>Wild vegetation boom</color><right><tp_threshold('VegetationBoom3', true, true)>", color_tag = TLookupTag(TerraformingThresholds["VegetationBoom3"] == 0 and "<green>" or "<em>")}
	return table.concat(items, "\n<left>")
end
function TerraformingParamsBarObj:GetAtmosphereRollover()  return GetParamDescription("Atmosphere") end
function TerraformingParamsBarObj:GetTemperatureRollover() return GetParamDescription("Temperature") end
function TerraformingParamsBarObj:GetWaterRollover()       return GetParamDescription("Water")end
function TerraformingParamsBarObj:GetVegetationRollover()  return GetParamDescription("Vegetation") end

function TerraformingParamsBarObj:GetAtmosphereBoostSum()  return GetTerraformingBoostSum("Atmosphere") end
function TerraformingParamsBarObj:GetTemperatureBoostSum() return GetTerraformingBoostSum("Temperature") end
function TerraformingParamsBarObj:GetWaterBoostSum()       return GetTerraformingBoostSum("Water") end

function TerraformingParamsBarObj:GetMagneticShieldsCount() return GetMagneticShieldsCount() end
function TerraformingParamsBarObj:GetSolAtmosphereDecay()   return GetSolAtmosphereDecay() end