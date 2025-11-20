DefineClass.InfopanelItems = {
 __parents = {"ItemMenuBase"},
 ScaleModifier = point(750,750),
 Margins = box(0,135,80,0),
 
 hide_single_category = true,
 rollover_anchor = "center-bottom",
 lines_stretch_time_init = 350,
 ZOrder  = 0,
 FocusOnOpen = "child",
}

function InfopanelItems:Init()
	self:SetModal()
	PlayFX("InfopanelItemSelectorIn", "start")
	UICity:Gossip("InfopanelItemSelector", "open")
	self.idBackground:SetMargins(box(-40,0,-120, -20))
end

function InfopanelItems:Open(...)
	self.idButtonsList.Margins = box(0, 0,0,0)
	ItemMenuBase.Open(self, ...)
end

function InfopanelItems:Close()
	ItemMenuBase.Close(self)
	UICity:Gossip("InfopanelItemSelector", "close")
	PlayFX("InfopanelItemSelectorOut", "start")
end

function InfopanelItems:GetItems()
	local buttons = {}
	local items = GetInfopanelSelectorItems(self.context, self.idButtonsList)
	if #items<=0 then self:delete() end	
	
	return items
end

function InfopanelItems:UpdateLayout()
	local margins_x1, margins_y1, margins_x2, margins_y2 = ScaleXY(self.scale, self.Margins:xyxy())
	local anchor = self.context.align_ctrl.box
	local x, y = self.box:minxyz()
	local width, height = self.measure_width - margins_x1 - margins_x2, self.measure_height - margins_y1 - margins_y2

	x = anchor:minx() - width - margins_x2
	y = anchor:miny() - margins_y1
	-- layout
	self:SetBox(x, y, width, height)
	return XControl.UpdateLayout(self)
end

function InfopanelItems:OpenItemsInterpolation(bFirst, set_focus)
	ItemMenuBase.OpenItemsInterpolation(self, bFirst, set_focus)
	self:CreateThread(function()		
		local items = self.items
		local item_pop_time = next(items) and self.lines_stretch_time_init/#items or 0
		local duration = item_pop_time 
		local sleep = item_pop_time 
		for i = #items, 1, -1 do
			local ctrl = items[i]
			ctrl:SetVisible(false, "instant")
		end
		for i = #items, 1, -1 do
			local ctrl = items[i]
			ctrl:SetVisible(true, "instant")
			local bx = ctrl.box
			if bx == box(0,0,0,0) then 
				bx= box1000
			end

			ctrl:AddInterpolation{
				id = "pop_size",
				type = const.intRect,
				originalRect = bx,
				targetRect = sizebox((bx:min()+bx:size()/2),point(0,0)),
				duration = duration,
				flags = const.intfInverse,
				autoremove = true,
			}
			ctrl:AddInterpolation{
				id = "pop",
				type = const.intAlpha,
				startValue = 255 - self.transparency,
				endValue = 0,
				duration = duration,
				flags = const.intfInverse,
				autoremove = true,
			}
			Sleep(sleep)
		end
		self:SetInitFocus(set_focus)
	end)
end

function InfopanelItems:OnMouseButtonDown(pt, button)
	if button=="L" then
		self:Close()
		return "break"
	end
	return ItemMenuBase.OnMouseButtonDown(self, pt, button)
end

function InfopanelItems:OnXButtonDown(button, source)
	if button == "ButtonA" or  button == "ButtonX" then
		local focus = self.desktop and self.desktop.keyboard_focus
		if focus then
			if focus:GetEnabled() then
				focus.idButton:Press( button == "ButtonX", "gamepad")
			end
		end
		return "break"
	end
	
	return ItemMenuBase.OnXButtonDown(self, button, source)
end

function OpenInfopanelItems(object, align_ctrl, idx)
	idx = idx or 1
	local dlg = GetDialog("InfopanelItems")
	if dlg then
		if (dlg.context.idx~=idx or dlg.context.object~=object)then
			CloseDialog("InfopanelItems")
		else
			return
		end
	end
	OpenDialog("InfopanelItems", GetInGameInterface(), {object = object, idx = idx or 1, align_ctrl = align_ctrl})
end

function CloseInfopanelItems()
	CloseDialog("InfopanelItems")
end

function OnMsg.UIModeChange(mode)
	CloseInfopanelItems()
end 

function OnMsg.SelectionChange()
	CloseInfopanelItems()
end
-------------------------get data---------------
function FillTraitSelectorItems(object, items, traits, align, list)
	local start = #items
	for i = 1, #traits do
		local trait = TraitPresets[traits[i].value]
		if IsTraitAvailable(trait) then
			local idx = start + i
			local icon = (idx < 10) and "UI/IconsRemaster/Buildings/numbers_0"..idx..".tga" or "UI/IconsRemaster/Buildings/numbers_"..idx..".tga"
			local enabled = trait.id~= object.trait1 and trait.id~= object.trait2 and trait.id~= object.trait3	
			table.insert(items, HexButtonInfopanel:new({
				ButtonAlign = align,
				name = trait.id, 
				icon = icon,
				display_name = trait.display_name,
				description  = trait.description,
				hint = enabled and  T{988789013053, --[[XTemplate sectionTraits RolloverHint]] "<left_click> Change<newline><em>Ctrl + <left_click> on trait</em> Select in all <display_name_pl>", object} or false,
				gamepad_hint = enabled and T{958322390788, --[[XTemplate sectionTraits RolloverHintGamepad]] "<ButtonA> Change<newline><em><ButtonX> on trait</em> Select in all <display_name_pl>", object} or false,
				enabled = enabled,						
				action = function(dataset, delta, controller)
					if not IsValid(dataset.object) then return end
					local broadcast = (controller and delta < 0) or (not controller and IsMassUIModifierPressed())
					dataset.object:SetTrait(dataset.idx, trait.id, broadcast)					
				end
			},list))
			align = align == "top" and "bottom" or "top"
		end
	end	
	return align
end

local base_resources = {Concrete = true, Food = true, Metals = true, PreciousMetals = true}
local advance_resources = {Polymers = true, MachineParts = true, Electronics = true, Fuel = true, BlackCube = true, MysteryResource = true, PreciousMinerals = true}
function GetInfopanelSelectorItems(dataset, list)
	local object = dataset.object
	local items = {}	
	local align  = "top"
	
	if object:IsKindOf("Pasture") then
		local items = {}
		local align = "bottom"
		for _, animal in ipairs(object:GetAnimalsInfo()) do
			local desctiption_texts = { animal.description }
			desctiption_texts[#desctiption_texts+1] = T(316, "<newline>")
			desctiption_texts[#desctiption_texts+1] = T{248, "Water consumption<right><water(number)>", number = animal.water_consumption}
			desctiption_texts[#desctiption_texts+1] = T{12586, "Oxygen consumption<right><air(number)>", number = animal.air_consumption}
			desctiption_texts[#desctiption_texts+1] = T{12587, "Optimal food output<right><food(number)>", number = animal.food *animal.herd_size}
			desctiption_texts[#desctiption_texts+1] = T{12588, "Growth time<right><time(lifetime)>", lifetime = animal.lifetime}
			table.insert(items, HexButtonInfopanel:new({
				ButtonAlign = align,
				name = animal.display_name, 
				icon = animal.display_icon,
				display_name = animal.display_name,
				description  = table.concat(desctiption_texts, "\n<left>"),
				hint =  object:UIGetHint(),
				enabled = true,
				lock_image = "UI/Icons/bmc_lock.tga",
				gamepad_hint = object:UIGetHintGamepad(),
				action = function(dataset, delta, controller)
					local pasture = dataset.object
					if not IsValid(pasture) then return end
					local broadcast = (controller and delta < 0) or (not controller and IsMassUIModifierPressed())
					pasture:SetHarvestType(animal.id, dataset.idx, broadcast)
				end
			}, list))
			align = align == "top" and "bottom" or "top"
		end
		table.insert(items, HexButtonInfopanel:new({
			ButtonAlign =  align,
			name = "", 
			display_name = T(6864, "None"),
			description  = T(6865, "None"),
			icon =  "UI/IconsRemaster/Buildings/crops_empty.tga",
			action = function(dataset, delta, controller)
				local pasture = dataset.object
				if not IsValid(pasture) then return end
				local broadcast = (controller and delta < 0) or (not controller and IsMassUIModifierPressed())
				pasture:SetHarvestType("None", dataset.idx, broadcast)		
			end
		}, list))
		return items
	elseif object:IsKindOf("VegetationPlant") then
		local items = {}
		local align = "bottom"
		for _, preset in ipairs(object:GetCropPresets()) do
			local texts = {
					T{3978, "<em><description></em><newline>", description = preset.description},
					T{12003, "Min Soil Quality<right><number>%", number = preset.min_soil_quality},
					T{12004, "Seeds required<right><resource(number, res)>", number = preset.placement_consumption_amount, res = "Seeds"},
					T{12005, "Growth time<right><time(growth_time)>", preset},
			}
			if preset.output_amount > 0 then
				texts[#texts+1] = T{12006, "Harvest<right><resource(number, res)>", number = preset.output_amount, res = preset.output_resource }
			end
			local soil_quality_change = preset.add_local_soil_quality_on_grown
			if soil_quality_change > 0 then
				texts[#texts+1] = T{12097, "Soil Quality increase<right><green><number>%</green>", number = soil_quality_change / const.SoilGridScale}
			elseif soil_quality_change < 0 then
				texts[#texts+1] = T{12098, "Soil Quality decrease<right><red><number>%</red>", number = soil_quality_change / const.SoilGridScale * -1}
			end
			local enabled = true
			local min_param1 = preset.min_terraforming_param1
			local min_param2 = preset.min_terraforming_param2
			if min_param1 or min_param2 then
				local min_amount1 = preset.min_terraforming_amount1 * g_ResilientVegetationMod / 100
				local min_amount2 = preset.min_terraforming_amount2 * g_ResilientVegetationMod / 100
				if not min_param1 then
					enabled = Terraforming[min_param2] >= min_amount2
					texts[#texts+1] = T{12099, "Required terraforming progress<right><resource(num,res)>", 
										num = min_amount2, res = min_param2 .. const.TerraformingParamSuffix}
				elseif not min_param2 then
					enabled = Terraforming[min_param1] >= min_amount1
					texts[#texts+1] = T{12099, "Required terraforming progress<right><resource(num,res)>", 
										num = min_amount1, res = min_param1 .. const.TerraformingParamSuffix}
				else
					enabled = Terraforming[min_param1] >= min_amount1 and Terraforming[min_param2] >= min_amount2
					texts[#texts+1] = T{12100, "Required terraforming progress<right><resource(num1,res1)> <resource(num2,res2)>", 
										num1 = min_amount1, res1 = min_param1 .. const.TerraformingParamSuffix,
										num2 = min_amount2, res2 = min_param2 .. const.TerraformingParamSuffix}
				end
			end
			if not enabled then
				texts[#texts+1] = T(12101, "<red>Mars is not sufficiently terraformed!</red>")
			end
			local description = table.concat(texts, "<newline><left>")
			table.insert(items, HexButtonInfopanel:new({
				ButtonAlign = align,
				name = preset, 
				icon = preset.display_icon,
				display_name = preset.display_name,
				description  = description,
				hint =  object:UIGetHint(),
				enabled = enabled,
				lock_image = "UI/Icons/bmc_lock.tga",
				gamepad_hint = object:UIGetHintGamepad(),
				action = function(dataset, delta, controller)
					local plant = dataset.object
					if not IsValid(plant) then return end
					local broadcast = (controller and delta < 0) or (not controller and IsMassUIModifierPressed())
					plant:SetHarvestType(preset.id, dataset.idx, broadcast)
				end
			}, list))
			align = align == "top" and "bottom" or "top"
		end
		table.insert(items, HexButtonInfopanel:new({
			ButtonAlign =  align,
			name = "", 
			display_name = T(6864, "None"),
			description  = T(6865, "None"),
			icon =  "UI/IconsRemaster/Buildings/crops_empty.tga",
			action = function(dataset, delta, controller)
				local plant = dataset.object
				if not IsValid(plant) then return end
				local broadcast = (controller and delta < 0) or (not controller and IsMassUIModifierPressed())
				plant:SetHarvestType("None", dataset.idx, broadcast)		
			end
		}, list))
		return items
	elseif object:IsKindOf("FarmBase") then
		local crops = object.crops_available or empty_table
		for i = 1, #crops do
			local crop = CropPresets[crops[i]]
			if crop and IsCropAvailable(crop) then
				local max = crop and crop.FoodOutput or 0
				local growth_time = object:GetGrowthDuration(dataset.idx,crop.id)
				local texts = {
						T{3978, "<em><description></em><newline>", description = crop.Desc},
						T{248, "Water consumption<right><water(number)>", number = object:GetCropWaterDemand(-1, object.crops_available[i])},
						T{3979, "Growth time<right><growth_time> Sols", growth_time = growth_time},
						T{249, "Optimal harvest<right><resource(number, res)>", res = crop.ResourceType, number = max},
				}
				if crop.OxygenProduction > 0 then
					table.insert(texts, T{250, "Reduces Oxygen consumption<right><air(number)>", number = crop.OxygenProduction})
				end
				if crop.SoilEffect > 0 then
					texts[#texts+1] = T{251, "Soil quality increase<right><green><number>%</green>", number = crop.SoilEffect}
				elseif crop.SoilEffect < 0 then
					texts[#texts+1] = T{252, "Soil quality decrease<right><red><number>%</red>", number = crop.SoilEffect * -1}
				end
				local description = table.concat(texts, "<newline><left>")
				table.insert(items, HexButtonInfopanel:new({
					ButtonAlign =  align,
					name = crop.id, 
					icon = crop.icon,
					display_name = crop.DisplayName,
					description  = description,
					hint =  T{369967558050, "<left_click> Select new crop<newline><em>Ctrl + <left_click> on crop</em> Select in all <display_name_pl>", object},
					gamepad_hint = T{764818637741, "<ButtonA> Select new crop<newline><em><ButtonX> on crop</em> Select in all <display_name_pl>", object},
					action = function(dataset, delta, controller)
						local farm = dataset.object
						if not IsValid(farm) then return end
						local broadcast = (controller and delta < 0) or (not controller and IsMassUIModifierPressed())
						farm:SetCrop(dataset.idx, crop.id, broadcast)
					end
				}, list))
				align = align == "top" and "bottom" or "top"
			end
		end
		table.insert(items, HexButtonInfopanel:new({
			ButtonAlign =  align,
			name = "", 
			display_name = T(6864, "None"),
			description  = T(6865, "None"),
			icon =  "UI/IconsRemaster/Buildings/crops_empty.tga",
			action = function(dataset, delta, controller)
				local farm = dataset.object
				if not IsValid(farm) then return end
				local broadcast = (controller and delta < 0) or (not controller and IsMassUIModifierPressed())
				farm:SetCrop(dataset.idx, false, broadcast)
			end
		}, list))
	elseif object:IsKindOf("SchoolBase") then
		align = FillTraitSelectorItems(object, items, SchoolTraitsCombo(object), align, list)
		if object.city.colony:IsTechResearched("InterplanetaryLearning") then
			align = FillTraitSelectorItems(object, items, BuildingTraitsCombo(object, const.SchoolExtraTraits),align, list)
		end
		if object.city.colony:IsTechResearched("DreamSimulation") then
			align = FillTraitSelectorItems(object,items,{{value = "Dreamer", text = TraitPresets["Dreamer"].display_name}},align, list)
		end
	elseif object:IsKindOf("SanatoriumBase") then
		if object.city.colony:IsTechResearched("DreamSimulation") then
			align = FillTraitSelectorItems(object,items,{{value = "Dreamer", text = TraitPresets["Dreamer"].display_name}},align, list)
		end
		local idx = #items+1
		local enabled = "auto" ~= object.trait1 and "auto"~= object.trait2 and "auto"~= object.trait3	
		table.insert(items, HexButtonInfopanel:new({
			ButtonAlign = align,
			name = "auto", 
			icon = (idx < 10) and "UI/IconsRemaster/Buildings/numbers_0"..idx..".tga" or "UI/IconsRemaster/Buildings/numbers_"..idx..".tga",
			display_name = T(669, "Auto"),
			description  = T(12401, "Automatically remove one negative trait"),
			hint = enabled and  T{988789013053, --[[XTemplate sectionTraits RolloverHint]] "<left_click> Change<newline><em>Ctrl + <left_click> on trait</em> Select in all <display_name_pl>", object} or false,
			gamepad_hint = enabled and T{958322390788, --[[XTemplate sectionTraits RolloverHintGamepad]] "<ButtonA> Change<newline><em><ButtonX> on trait</em> Select in all <display_name_pl>", object} or false,			enabled = enabled,	
			action = function(dataset, delta, controller)
				local sanatorium = dataset.object
				if not IsValid(sanatorium) then return end
				local broadcast = (controller and delta < 0) or (not controller and IsMassUIModifierPressed())
				sanatorium:SetTrait(dataset.idx, "auto", broadcast)							
			end
		}, list))
		align = align=="bottom" and "top" or "bottom"
		align = FillTraitSelectorItems(object, items, SanatoriumTraitsCombo(object), align, list)
	elseif object:IsKindOf("MartianUniversity") then
		table.insert(items, HexButtonInfopanel:new({
			ButtonAlign = align,
			name = "auto", 
			icon = "UI/IconsRemaster/Colonists/Malenone.tga",
			display_name = T(669, "Auto"),
			description  = T(670, "Automatically graduates to the Specialization that is most needed in your colony"),
			hint =  T(7604, "<left_click> Select"),
			gamepad_hint = T(3545, "<ButtonA> Select"),
			action = function(dataset, delta, controller)
				local university = dataset.object
				if not IsValid(university) then return end
				local broadcast = (controller and delta < 0) or (not controller and IsMassUIModifierPressed())
				university:SetTrainedSpecialization("auto", broadcast)					
			end
		}, list))
		align = "bottom"
		for k, val in ipairs(ColonistSpecializationList) do
			local specialization = const.ColonistSpecialization[val]
			table.insert(items, HexButtonInfopanel:new({
				ButtonAlign = align,
				name = val, 
				icon = specialization.display_icon,
				display_name = specialization.display_name,
				description  = specialization.description,
				hint =  T(703125928773, --[[XTemplate customMartianUniversity RolloverHint]] "<left_click> Select specialization<newline><em>Ctrl + <left_click> on specialization</em> Select in all Universities"),
				gamepad_hint =  T(896744390747, --[[XTemplate customMartianUniversity RolloverHintGamepad]] "<ButtonA> Select specialization<newline><em><ButtonX> on specialization</em> Select in all Universities"),
				action = function(dataset, delta, controller)
					local university = dataset.object
					if not IsValid(university) then return end
					local broadcast = (controller and delta < 0) or (not controller and IsMassUIModifierPressed())
					university:SetTrainedSpecialization(val, broadcast)					
				end
			}, list))
			align = align == "top" and "bottom" or "top"
		end
	elseif IsKindOf(object, "TradePadBase") then
		local items = {}
		local idx = dataset.idx
		local tresources = object.trade_resources
		if idx == 2 then
			tresources = table.copy(tresources)
			if ActiveLaws["Policy_BlackMarketTrading"] then
				local sponsor = FindPreset("MissionSponsorPreset", g_CurrentMissionParams.idMissionSponsor)
				if sponsor.black_market_resource == object.export_resource then
					table.insert(tresources, "Funding")
				end
			end
		end	
		for _, resource in ipairs(tresources) do
			local resourcedef = GetResourceInfo(resource)
			table.insert(items, HexButtonInfopanel:new({
				ButtonAlign =  align,
				name = resourcedef.id,
				icon = resourcedef.display_icon,
				display_name = resourcedef.display_name,
				description  = resourcedef.description,
				--hint =  T{369967558050, "<left_click> Select new crop<newline><em>Ctrl + <left_click> on crop</em> Select in all <display_name_pl>", object},
				--gamepad_hint = T{764818637741, "<ButtonA> Select new crop<newline><em><ButtonX> on crop</em> Select in all <display_name_pl>", object},
				action = function(dataset, delta, controller)
					local pad = dataset.object
					if not IsValid(pad) then return end
					pad:SetTradeOfferResource(dataset.idx, resource)					
				end
			}, list))
			align = align == "top" and "bottom" or "top"			
		end
		table.insert(items, 1, HexButtonInfopanel:new({
			ButtonAlign =  align,
			name = "", 
			display_name = T(6864, "None"),
			description  = T(6865, "None"),
			icon =  "UI/IconsRemaster/Buildings/crops_empty.tga",
			action = function(dataset, delta, controller)
				local pad = dataset.object
				if not IsValid(pad) then return end
				pad:SetTradeOfferResource(dataset.idx, false)					
			end
		}, list))
		return items
	end
	return items
end