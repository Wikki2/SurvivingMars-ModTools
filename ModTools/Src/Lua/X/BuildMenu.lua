-- This is the RCRover when the menu is opened from the infopanel
GameVar("BuildingWithRCRover", false)
GameVar("g_LastBuildCat", false)
GameVar("g_LastBuildItem", false)
GameVar("g_BuildMenuDefaultItem", false)

GameVar("g_BuildMenuRightClickPopupShown", false)
GameVar("g_BuildMenuHUDClicksCount", 0)
GameVar("g_BuildMenuRightClicksCount", 0)

DefineClass.XBuildMenu = {
	__parents = {"ItemMenu"},
	hide_single_category = false,
	ZOrder = 2,
	FocusOnOpen = "self",
	Dock = "top", -- parent is HUD.idBottom
	lines_stretch_time_init = 220,
	refresh_thread = false,
	bLockLeftThumb = false,
	Margins = box(0,0,0,-87),
	popup = false,
} 

function XBuildMenu:Init()
	BMMiddle:new({Id = "idUtilityList"},self)

	self.idCategoryList:SetScaleModifier(point(800,800))
	self.idContainer:SetScaleModifier(point(750,750))
	self.idContainer:SetRolloverOffset(box(0,0,0,-20))
	self.idCategoryList:SetVAlign("bottom")
	UICity:Gossip("BuildMenu", "open")
	local sel_dome = self.context.selected_dome
	if sel_dome and not not sel_dome:IsOpen() then
		sel_dome:Open()
	end
	BuildingWithRCRover = false
	CloseInfopanelItems()
	SelectObj(false)
	if GetInGameInterfaceMode() == "overview" then
		GetInGameInterface():SetMode("selection")
	end	
end

function XBuildMenu:Done()
	ObjModified("hint panel")
end

function XBuildMenu:OnMouseLeft(pt)	
	ResumeRollover("build menu")
	if self.popup and not self.popup:PointInWindow(pt) then
		self.popup:Close()
	end
end

function XBuildMenu:Open(...)
	ItemMenu.Open(self, ...)
	
	local hud = GetHUD()
	if hud then
		local buildmenu_btn = hud.idBuild
		if buildmenu_btn then
			buildmenu_btn:SetToggled(true)
		end
	end
	HideGamepadCursor("BuildMenu")
	ObjModified("hint panel")

	self.idContainer.CreateRolloverWindow = function (this,gamepad, context, pos)
		context = SubContext(this:GetContext(), context)
		context.control = this
		context.anchor = this:ResolveRolloverAnchor(context, pos)
		context.gamepad = gamepad
		
		local win = XTemplateSpawn(this:GetRolloverTemplate(), GetInGameInterface(), context)
		win.UpdateLayout = function(this)	
			local margins_x1, margins_y1, margins_x2, margins_y2 = ScaleXY(this.scale, this.Margins:xyxy())
			local anchor = this:GetAnchor()
			local safe_area_x1, safe_area_y1, safe_area_x2, safe_area_y2 = this:GetSafeArea()
			local x, y = this.box:minxyz()
			local width, height = this.measure_width - margins_x1 - margins_x2, this.measure_height - margins_y1 - margins_y2
			x = anchor:minx() + ((anchor:maxx() - anchor:minx())  -  width)/2
			y = anchor:miny() - height - margins_y2
			-- fit to popup
			if self.popup and #self.popup.idButtonsList>0 then
				local offsetx = ScaleXY(this.scale, 10,0)
				local pminx, pmaxx, pwidth = self.popup.box:minx(), self.popup.box:maxx(), self.popup.box:sizex()
				if pminx > x + width or pmaxx < x then 
					
				else
					if pminx < x + width/2 then
						x = pminx +	pwidth + offsetx
					else
						x = pminx -	width - offsetx
					end	
				end	
			end
			-- fit window to safe area
			if x + width + margins_x2 > safe_area_x2 then
				x = safe_area_x2 - width - margins_x2
			elseif x < safe_area_x1 then
				x = safe_area_x1
			end
			if y + height + margins_y2 > safe_area_y2 then
				y = safe_area_y2 - height - margins_y2
			elseif y < safe_area_y1 then
				y = safe_area_y1
			end
			
			-- layout
			this:SetBox(x, y, width, height)
			return XControl.UpdateLayout(this)
		end
		if not win then return false end
		win:Open()
		return win	
	end
end

function XBuildMenu:SetVisible(visible, ...)
	ItemMenu.SetVisible(self, visible, ...)
	-- blur rects
	if self.popup then
		self.popup:SetVisible(visible, ...)
		SetVisibleBlurRectChildren(self.popup, visible, ...)
	end
	SetVisibleBlurRectChildren(self, visible, ...)
	if visible then
		HideGamepadCursor("BuildMenu")
	else
		ShowGamepadCursor("BuildMenu")
	end
end

function XBuildMenu:GetCategories()
	return Presets.BuildCategory.Default
end

function XBuildMenu:DefaultCategory()
	return table.find_value(self.cat_items,"Id","Infrastructure")
end

function XBuildMenu:CreateCategoryItems(all_categories)
	local list = self.idCategoryList
	self.cat_items = {}
	for _, cat_data in ipairs(all_categories) do
		local id = cat_data.id
		if id ~= "Hidden" then
			local items_count = UICountItemMenu(id)
			if items_count and items_count > 0 then			
				local new_item = MenuCategoryButton:new(cat_data, list.idCategoriesList)
				self.cat_items[#self.cat_items + 1] = new_item
				
				new_item:SetEnabled(true)				
				new_item.OnMouseEnter = function(this, ...)				
					this.idCategoryButton:OnMouseEnter(...)
					this.idCategorySelection:SetVisible(true)
					if self.category ~= id then
						this.idCategoryRollover:SetVisible(true)
					end
					list.idSelectedCat:SetText(cat_data.name)
					self:DeleteThread("show_sel_cat_name")
				end
				new_item.OnMouseLeft = function(this, ...)
					if self.category ~= id then
						this.idCategoryButton:OnMouseLeft(...)
						this.idCategoryRollover:SetVisible(false)
						this.idCategorySelection:SetVisible(false)
					else
						this.idCategorySelection:SetVisible(false)
						this.idCategoryButton:OnMouseEnter()
					end
					self:DeleteThread("show_sel_cat_name")
					self:CreateThread("show_sel_cat_name", function()
						Sleep(self.show_sel_cat_name_lag)				
						list.idSelectedCat:SetText(self.selected_category_name)
					end)			
				end
			
				new_item.idCategoryButton.OnMouseButtonDown = function(this, pos, button)
					XTextButton.OnMouseButtonDown(this, pos, button)
					if button == "L" then
						self:SelectCategory(cat_data)
						return "break"
					end
					return "continue"
				end
				
			end	
		end	
	end
end

function XBuildMenu:Close()
	if IsValidThread(self.refresh_thread) then
		DeleteThread(self.refresh_thread)
	end

	g_LastBuildCat = self.category

	local sel_dome = self.context.selected_dome
	if IsValid(sel_dome) and not UICity.selected_dome[sel_dome] then
		sel_dome:Close()
	end

	if rawget(_G, "ItemMenu") and ItemMenu then
		ItemMenu.Close(self)
	end
	UICity:Gossip("BuildMenu", "close")

	UpdateInfobarVisibility()
	
	local hud = GetHUD()
	if hud then
		local buildmenu_btn = hud.idBuild
		if buildmenu_btn then
			buildmenu_btn:SetToggled(false)
		end
		local ctrl = hud.idMiddle
		hud.idMiddle:SetVisible(true)
		hud.idBlurRectMiddle:SetVisible(true)
		EdgeAnimation(true, ctrl, 0, ctrl.box:sizey(), 2*const.InterfaceAnimDuration)
	end
	ShowGamepadCursor("BuildMenu")
end

function XBuildMenu:ChangeDefaultSubItem()
	local focus = self.desktop and self.desktop.keyboard_focus		
	local ctrl_button = focus and focus.idButton
	g_BuildMenuDefaultItem = g_BuildMenuDefaultItem or {}
	if focus and focus.sub_category and g_BuildMenuDefaultItem[focus.sub_category]~=focus.Id then
		g_BuildMenuDefaultItem[focus.sub_category] = focus.Id
		g_LastBuildItem = focus.Id
		ReopenXBuildMenu()
		return true
	end		
end

function XBuildMenu:OnShortcut(button, source)
	if  blocked_xbox_shortcuts[button] then
		return
	end	
	return ItemMenu.OnShortcut(button, source)
end	

function XBuildMenu:OnXButtonDown(button, source)
	if  blocked_xbox_shortcuts[button] then
		return
	elseif button == "RightTrigger" and IsColonyOverviewOpened() then
		return
	elseif button == "ButtonB" or button =="ButtonY" then
		if not self:IsThreadRunning("CloseThread") then
			self:Close()
			return "break"
		end
	end
	local focus = self.desktop and self.desktop.keyboard_focus		
	if self.popup and focus.class~="BMButtonFrame" then
		if button == "DPadUp" then
			return self.popup:OnXButtonDown(button, source)
		end
	end	
	if button == "DPadDown" or button == "DPadUp" then
		local order = focus and focus:GetFocusOrder()
		local new_focus = self:GetRelativeFocus(order, XShortcutToRelation[button])
		if new_focus then
			if focus then
				focus:DeselectButton(source, button)
			end
			new_focus:SetVisible(true)
			new_focus:SetFocus(true)
			new_focus:FillRollover()
			XCreateRolloverWindow(self.idContainer, true, self.context)
			new_focus:SelectButton()
		end
		return "break"
	end	
	local ctrl_button = focus and focus.idButton
	if button == "ButtonA" then
		if ctrl_button then
			if focus.open_research_ui then
				ctrl_button:OnMouseButtonDoubleClick(nil, "L")
			elseif focus:GetEnabled() then
				ctrl_button:Press()
			end
		else
			focus:Press()
		end
	elseif button == "ButtonX" then
		if self:ChangeDefaultSubItem() then
			return "break"
		end	
		return "break"
	elseif button == "ButtonX" then
		return "break"
	end
	return ItemMenu.OnXButtonDown(self, button, source)
end

function GetBuildingTechsStatus(building, category)
	-- handle overrides of building/category availability from sequences first
	local prerequisite_override = BuildMenuPrerequisiteOverrides[category] or BuildMenuPrerequisiteOverrides[building]
	if prerequisite_override == true then
		return "show", "enable", ""
	elseif type(prerequisite_override) == "string" and prerequisite_override == "hide" then
		return not "show", not "enable", ""
	elseif prerequisite_override then
		return "show", not "enable", prerequisite_override
	end

	local rollover_t = false
	local shown, enabled = true, true
	local tech_t = BuildingTechRequirements[building] or ""
	for i = 1, #tech_t do
		local rinfo = tech_t[i]
		if rinfo.check_supply and not IsResupplyItemAvailable(rinfo.check_supply) then
			shown = false
			enabled = false
			rollover_t = false
			break
		elseif UIColony:IsTechResearched(rinfo.tech) then
			-- continue
		elseif rinfo.hide or not UIColony:IsTechDiscovered(rinfo.tech) then
			shown = false
			enabled = false
			rollover_t = false
			break
		else
			enabled = false
			local tech_name = TechDef[rinfo.tech].display_name
			rollover_t = rollover_t or {}
			rollover_t[#rollover_t + 1] = T{3956, "Research <em><tech_name></em> to unlock this building.", tech_name = tech_name}
		end
	end
	return shown, enabled, rollover_t and table.concat(rollover_t, "\n") or ""
end

function GetAdditionalBuildingLock(template)
	local locks = {}
	Msg("GetAdditionalBuildingLocks", template, locks)
	for reason, lock in pairs(locks) do
		if lock then
			return reason
		end
	end
end

function GetGridElementConstructionCost(class_name, is_passage, multiplier)
	if IsGameRuleActive("FreeConstruction") then
		return false
	end
	
	if class_name == "ElectricityGridElement" and g_Consts.InstantCables ~= 0 or
		class_name == "LifeSupportGridElement" and g_Consts.InstantPipes ~= 0 or 
		is_passage and GetMissionSponsor().name == "Brazil" then
		return false
	end
	
	local cost = {}
	local class = is_passage and BuildingTemplates[class_name] or g_Classes[class_name]
	multiplier = multiplier or 100
	for _,resource in ipairs(ConstructionResourceList) do
		local number = UIColony.construction_cost:GetConstructionCost(class, resource)
		if number > 0 then
			cost[resource] = MulDivRound(number, multiplier, 100)
		end
	end
	
	return cost
end

function GetGridElementConstructionCostDescription(class, is_passage)
	-- stage 1
	if IsGameRuleActive("FreeConstruction") then
		return T(10540, "Cost: Nothing (Free Construction rule)")
	end
	local text = ""
	local cost1= {}
	for _,resource in ipairs(ConstructionResourceList) do
		local number = UIColony.construction_cost:GetConstructionCost(class, resource)
		if number and number>0 then
			cost1[#cost1+1] = FormatResource(empty_table,number, resource)
		end		
	end
	if next(cost1)then
		local sep = " "..(is_passage and T(8902, "per segment") or T(3957, "for each 5 hexes-long section"))
		text =  T(263, "Cost: ")..table.concat(cost1,"")..sep
	end
	return text
end

local production_props = {}
function OnMsg.ClassesBuilt()
	production_props = {
		{"electricity_production", "Power"},
		{"air_production", "Air"},
		{"water_production", "Water"},
	}
	for i=1,ResourceProducer.max_resources_produced do
		table.insert(production_props, { "production_per_day"..i, false, "resource_produced"..i })
	end
end

local maintenance_props = {
	{"electricity_consumption", "Power"},
	{"air_consumption", "Air"},
	{"water_consumption", "Water"},
}

function GetConstructionDescription(template_class, cost1, dont_modify) 
	local modifier_obj = GetModifierObject(template_class)
	-- stage 1
	local texts = {}
	
	if template_class.class == "SelfSufficientDome" then
		return GetLayoutConstructionControllerBMDescription(template_class, texts, dont_modify)
	end
	
	if IsGameRuleActive("FreeConstruction") then
		texts = {T(10540, "Cost: Nothing (Free Construction rule)")}
	else
		texts = {}
		if cost1 then
			texts[1] = cost1
		else
			local cost1= {}
			for _,resource in ipairs(ConstructionResourceList) do
				local number = UIColony.construction_cost:GetConstructionCost(template_class, resource, not dont_modify and modifier_obj or nil)
				if number and number>0 then
					cost1[#cost1+1] =  FormatResource(empty_table, number, resource)
				end		
			end
			if next(cost1)then
				texts[#texts+1] =  T(263, "Cost: ")..table.concat(cost1," ") .. "\n"
			end
		end
	end
	-- stage 2

	-- electricity, air, water
	local properties = template_class.properties
	local consumption = {}
	for i = 1, #maintenance_props do
		local prop = table.find_value(properties, "id", maintenance_props[i][1])
		if prop then
			local val 
			if not dont_modify then
				local disable_prop = table.find_value(properties, "id", "disable_" .. maintenance_props[i][1])
				val = disable_prop and modifier_obj:ModifyValue(template_class[disable_prop.id], disable_prop.id) >= 1
								and 0 or modifier_obj:ModifyValue(template_class[prop.id], prop.id)
			else
				val = template_class[prop.id]
			end
			if val ~= 0 then
				consumption[#consumption + 1] = FormatResource(empty_table, val, maintenance_props[i][2])
			end
		end
	end
	if template_class:DoesHaveConsumption() then
		consumption[#consumption + 1] = FormatResource(empty_table, 1000, template_class.consumption_resource_type)
	end
	if next(consumption) then
		texts[#texts+1] = T(3959, "Consumption: ") .. table.concat(consumption, " ")
	end
	
	-- secondary consumption
	if IsKindOf(template_class, "LandscapeLake") then
		texts[#texts+1] = T{12094, "Refill: <water(irrigation)>", template_class} .. "\n"
	end
	
	--- maintenance
	if template_class:DoesRequireMaintenance() and template_class:DoesMaintenanceRequireResources()
		and (dont_modify or modifier_obj:ModifyValue(template_class.disable_maintenance, "disable_maintenance") <= 0) then
		texts[#texts+1] = T{3960, "Maintenance: <resource(maintenance_resource_amount,maintenance_resource_type)>", template_class} .. "\n"
	end
	
	-- living space
	if IsKindOf(template_class, "Residence") and template_class:HasMember("capacity") then
		texts[#texts+1] = T{3961, "Residential space: <home(capacity)>", capacity = template_class["capacity"], empty_table}
	end

	if template_class.dome_comfort>0 then
		texts[#texts+1] = T{3962, "Comfort (all Residences): +<Stat(dome_comfort)>", dome_comfort = template_class["dome_comfort"]}
	end

	if IsKindOf(template_class, "Service") then
		texts[#texts+1] = T{3963, "Service Comfort: <Stat(comfort)>", comfort = template_class["service_comfort"]}
		local satisfaction_change = template_class["satisfaction_change"]
		if satisfaction_change > 0 then
			texts[#texts+1] = T{628530636694, "Tourist Satisfaction: <Stat(satisfaction_change)>", satisfaction_change = satisfaction_change}
		end
	end
	--	visitors
	if IsKindOf(template_class, "Service") and template_class["max_visitors"]>0 then
		local visitors = template_class["max_visitors"]
		if IsKindOf(template_class, "ShiftsBuilding")  then
			if  template_class["active_shift"] > 0 then
				texts[#texts+1] = T{612769782728, "<em>Visitors:</em> <colonist(visitors)> (single work shift)", visitors = visitors, empty_table}
			else
				texts[#texts+1] = T{822209565378, "<em>Visitors:</em> <colonist(total)> (<colonist(visitors)> per work shift)",
					visitors = visitors, total = visitors * template_class["max_shifts"], empty_table}
			end
		else
			texts[#texts+1] = T{536916138249, "<em>Visitors:</em> <colonist(visitors)>", visitors = visitors, empty_table}			
		end	
	end
	
	-- workforce
	if IsKindOf(template_class, "Workplace") and template_class["max_workers"]>0 then
		local workers = template_class["max_workers"]
		if template_class["active_shift"] > 0 then
			texts[#texts+1] = T{3964, "<em>Workers:</em> <colonist(workers)> (single work shift)", workers = workers, empty_table}
		else
			texts[#texts+1] = T{3965, "<em>Workers:</em> <colonist(total)> (<colonist(workers)> per work shift)",
				workers = workers, total = workers * template_class["max_shifts"], empty_table}
		end
	end
	
	-- terraforming
	if IsKindOf(template_class, "TerraformingBuildingBase") then
		texts[#texts+1] = T{12001, "<em>Terraforming effect: +<resource(number, res)> per Sol.</em>",
			number = template_class:GetTerraformingBoostSol(),
			res = template_class["terraforming_param"]..const.TerraformingParamSuffix,
		}
	end
	
	-- electricity, air, water production
	texts[#texts+1] = template_class:GetBuildMenuProductionText(production_props)
	
	return table.concat(texts, "\n")
end

function FormatBuildingCostInfo(class, dont_modify)
	-- grid elements
	local is_grid_element = class == "LifeSupportGridElement" or class == "ElectricityGridElement"
	local is_passage = class == "Passage"
	local class = is_grid_element and g_Classes[class] or BuildingTemplates[class]
	if is_grid_element or is_passage then
		return GetGridElementConstructionCostDescription(class, is_passage)
	else
		return GetConstructionDescription(class, nil, dont_modify) -- class is a building template and not a class
	end	
end

function BuildingInfoLine(class, dont_modify)
	-- grid elements
	local is_grid_element = class == "LifeSupportGridElement" or class == "ElectricityGridElement"
	local class = is_grid_element and g_Classes[class] or BuildingTemplates[class]
	if not class then
		-- asserts olny if all dlcs are available and cannot find the building template 
		-- otherwise the template may be in disabled dlc and return is enough 
		assert(DbgAreDlcsMissing(), "No such class / template: " .. tostring(class))
		return ""
	end
	if is_grid_element then
		local text = ""
		local cost1= {}
		for _,resource in ipairs(ConstructionResourceList) do
			local number = UIColony.construction_cost:GetConstructionCost(class, resource)
			if number and number>0 then
				cost1[#cost1+1] = FormatResource(empty_table, number, resource)
			end		
		end
		if next(cost1)then
			local sep = " "..T(3957, "for each 5 hexes-long section")
			return table.concat(cost1,"")..sep
		end
		return text
	else
		local texts = {}
		for _,resource in ipairs(ConstructionResourceList) do
			local number = UIColony.construction_cost:GetConstructionCost(class, resource, GetModifierObject(class) )
			if number and number>0 then
				texts[#texts+1] =  FormatResource(empty_table, number, resource)
			end		
		end
		-- workforce
		if IsKindOf(class, "Workplace") and class["max_workers"]>0 then
			texts[#texts+1] = T{8099, "<colonist(workers)> ", workers = class["max_workers"], empty_table}
		end
		
		return table.concat(texts, " ")
	end	
end

TFormat.formatedbuildinginfo = function(context_obj, ...) return FormatBuildingCostInfo(...) end
TFormat.buildinginfo = function(context_obj, ...) return BuildingInfoLine(...) end

function TFormat.optionaldomeinfo(context_obj, class_name, dont_modify)
	local class = BuildingTemplates[class_name]
	return T{8955, "\nNew Dome: <em><template_display_name></em> ", template_display_name = class.display_name} .. TFormat.buildinginfo(context_obj, class_name, dont_modify)
end

function TFormat.optionalbuildinginfo(context_obj, class_name, dont_modify)
	local class = BuildingTemplates[class_name]
	return T{8956, "\nNew Building: <em><template_display_name></em> ", template_display_name = class.display_name} .. TFormat.buildinginfo(context_obj, class_name, dont_modify)
end

function TFormat.optionalspireinfo(context_obj, class_name, dont_modify)
	local class = BuildingTemplates[class_name]
	return T{8957, "\nNew Spire Building: <em><template_display_name></em> ", template_display_name = class.display_name} .. TFormat.buildinginfo(context_obj, class_name, dont_modify)
end

function UICountItemMenu(category_id)
	local count = 0
	for _, building_template in pairs(BuildingTemplates) do
		local show, prefabs, can_build, action, description = UIGetBuildingPrerequisites(category_id, building_template)
 		if not show and category_id == "Storages" then
			show, prefabs, can_build, action, description = UIGetBuildingPrerequisites("Depots", building_template)
			if not show then
				show, prefabs, can_build, action, description = UIGetBuildingPrerequisites("MechanizedDepots", building_template)
			end
		end
		if not show and category_id == "LandscapeTextureBuildings" then
			show, prefabs, can_build, action, description = UIGetBuildingPrerequisites("LandscapeTextureBuildings", building_template)
		end
		if show then count = count + 1 end
	end
	
	for id, preset in pairs(BuildMenuSubcategories) do
		if preset.category == category_id then
			count = count + UICountItemMenu(preset.id)
		end
	end
	
	if category_id == "Power" then
		count = count + 1--cables
		count = count + 1
	end
	if category_id == "LifeSupport" then
		count = count + 1 --pipes
		count = count + 1
	end
	if category_id == "Infrastructure" then
		count = count + 1 --  salvage
	end
	return count
end

function UIGetBuildingPrerequisites(cat_id, template, bCreateItems, ignore_checks)
	local preset = BuildingTemplatesPresets[template.class]
	if not preset then
		return false
	end
	if not preset:condition() then
		return false
	end
	
	if not ignore_checks and (template.build_category ~= cat_id or template.hide_from_build_menu) then
		return false
	end

	local tech_shown, tech_enabled, tech_rollover = GetBuildingTechsStatus(template.class, template.build_category)
	local available_prefabs = UICity:GetPrefabs(template.class)
	local prefab_item = template.require_prefab and GetResupplyItem(template.class)
	local require_prefab = not tech_enabled and prefab_item and not prefab_item.locked

	if not tech_shown and not require_prefab and available_prefabs == 0 then
		return false
	end
	
	if GetAdditionalBuildingLock(template) then
		return false
	end
	
	local already_built
	if template.build_once then
		if #UICity.labels[template.class] > 0 then -- check buildings
			already_built = true
		else -- check construction sites
			local sites = UICity.labels.ConstructionSite or empty_table
			for i = 1, #sites do 
				local site = sites[i]
				if site.building_class_proto.class == template.class then
					already_built = true
					break
				end
			end
			--not found in regular construction sites - look in those with height surfaces
			if not already_built then
				local sites = UICity.labels.ConstructionSiteWithHeightSurfaces or empty_table
				for i = 1, #sites do 
					local site = sites[i]
					if site.building_class_proto.class == template.class then
						already_built = true
						break
					end
				end
			end
		end
	end
	
	local can_build, description, cost_text
	if already_built then
		description = T(3968, "You can build this building only once.")
		can_build = false
	elseif available_prefabs > 0 then
		-- allowed, display number of prefabs instead of cost
		cost_text = T{3969, "Available prefabs: <number>", number = available_prefabs}
		can_build = true
	elseif require_prefab then
		-- not allowed, display warning about shipping prefabs
		local techs = BuildingTechRequirements[template.class]
		local tech_def
		local field_def
		if #techs == 1 then
			tech_def = TechDef[techs[1].tech]
			field_def = TechFields[tech_def.group]
			description = T{11416, "You need prefab parts for this building. Use a resupply Rocket to bring more <em>prefabs</em> from Earth, or research the technology <em><tech_name> (<tech_field_name>)</em>.", tech_name = tech_def.display_name, tech_field_name = field_def.display_name}
		elseif #techs > 1 then
			description = T(11417, "You need prefab parts for this building. Use a resupply Rocket to bring more <em>prefabs</em> from Earth, or research the technologies")
			local separator
			for i = 1, #techs do
				tech_def = TechDef[techs[i].tech]
				field_def = TechFields[tech_def.group]
				local separator = T(1000539, ",")
				if i == #techs - 1 then
					separator = T(11418, "and")
				elseif i == #techs then
					separator = T{""}
				end
				description = T{11419, "<descr> <em><tech_name> (<tech_field_name>)<separator></em>", descr = description, tech_name = tech_def.display_name, tech_field_name = field_def.display_name, separator = separator}
			end
		else
			description = T(3970, "You need prefab parts for this building. Use a resupply Rocket to bring more <em>prefabs</em> from Earth, or research the corresponding <em>Technology</em>.")
		end
		can_build = false
	elseif not tech_enabled then
		description = tech_rollover
		can_build = false
	elseif cat_id == "Domes" and AreDomesCapped() then
		description = T(7907, "Maximum number of Domes has been reached")
		can_build = false
	else
		can_build = true
	end
	
	if can_build then
		local reasons = { }
		--@@@msg GatherUIBuildingPrerequisites,template, reasons - Insert strings into the `reasons` table to indicate why a specific building is not buildable at the moment (if any).
		Msg("GatherUIBuildingPrerequisites", template, reasons)
		if next(reasons) and not (BuildMenuPrerequisiteOverrides[cat_id] or BuildMenuPrerequisiteOverrides[template.class]) then
			description = table.concat(reasons, "\n")
			can_build = false
		end
	end
	
	local prefab_disabled
	g_UnlockedMenuAfterLanding = g_UnlockedMenuAfterLanding or (UICity and UICity:HasLandedRocket())
	if (g_Tutorial and g_Tutorial.BuildMenuWhitelist and not g_Tutorial.BuildMenuWhitelist[template.class]) or
		(not g_Tutorial and not g_UnlockedMenuAfterLanding)
	then
		description = g_Tutorial and T(8958, "Not yet available.") or T(932621788674, "You need drones to construct this building.")
		can_build = false
		prefab_disabled = true
	end
	
	
	if not description then
		local construction_cost = GetConstructionDescription(template, cost_text)
		local class = g_Classes[template.object_class]
		description = class and class.GetIPDescription(template) or T{template.description,template}
		if construction_cost~="" then
			description = description..Untranslated("\n\n")..construction_cost
		end
	end
	
	local action
	if bCreateItems then
		action = function(obj, data)
			local params, variants
			if require_prefab or UICity:GetPrefabs(template.class) > 0 then
				g_LastBuildItem = template.class
				if UICity:GetPrefabs(template.class) > 0 then
					params = { supplied = true, prefab = true }
				elseif not data.enabled then
					return
				end
			else
				g_LastBuildItem = data.name
				if not data.enabled then return end
			end
			
			if IsKindOf(data, "XWindow") then
				local parent = GetDialog("XBuildMenu")
				variants = parent:GetSubCategoryTemplates(cat_id)
			else
				variants = data.template_variants
			end
			
			GetInGameInterface():SetMode(data.construction_mode, { template = data.name, selected_dome = obj and obj.selected_dome, template_variants = variants, params = params})
		end
	end
	
	return true, (require_prefab or available_prefabs>0) and not prefab_disabled, can_build, action, description
end

local button_ease_total_duration = 150
function XBuildMenu:EaseInButtons(buttons, start_time, open)
	local num_buttons = #buttons
	assert(num_buttons > 0)
	if num_buttons == 0 then return end

	for i=1,num_buttons do
		buttons[i]:SetVisible(not open, "instant")
	end
	
	local step_duration = button_ease_total_duration / num_buttons
	
	local first = open and 1 or num_buttons
	local last = open and num_buttons or 1
	local step = open and 1 or -1
	start_time = (start_time or GetPreciseTicks()) + 80
	for i=first,last,step do
		self:EaseInButton(buttons[i], start_time, open)
		start_time = start_time + step_duration
	end
end

local button_ease_duration = 175
function XBuildMenu:EaseInButton(button, start_time, open)
	button:SetVisible(true, "instant")
	button:AddInterpolation{
		id = "move_up",
		type = const.intRect,
		originalRect = Offset(box1000, 0, -35),
		targetRect = box1000,
		start = start_time,
		duration = button_ease_duration,
		flags = open and const.intfInverse or nil,
		easing = "Cubic in",
		autoremove = true,
	}
	button:AddInterpolation{
		id = "appear",
		type = const.intAlpha,
		startValue = 0,
		endValue = 255,
		start = start_time,
		duration = button_ease_duration,
		autoremove = not not open,
		flags = not open and const.intfInverse or nil,
	}
end

function XBuildMenu:StopOpenCloseInterpolation()
	if self:IsThreadRunning("OpenAnimation") then
		self:DeleteThread("OpenAnimation")
	end
end

function XBuildMenu:OpenItemsInterpolation(bFirst, set_focus, update_hightlight)
	local instant = self.context.instant
	self:StopOpenCloseInterpolation()
	if instant then
		if set_focus then
			self.idButtonsList.RecalcVisibility = empty_func
			self:SetInitFocus(set_focus)
			self.idButtonsList.RecalcVisibility = nil
		end
		if update_hightlight then
			self:UpdateHintHighlight()
		end
		return
	end
	self:CreateThread("OpenAnimation", function(self)
		self.idBackground.FadeInTime = 140
		self:StretchCloseAnimation(self.idBackground, false, self.lines_stretch_time_init, "invert")
		local ctrl = self.idDecorations
		ctrl:SetVisible(false, "instant")
		ctrl:SetVisible(true)
		if self.popup then
			self.popup:SetVisible(false)
		end	
		if #self.items > 0 then
			self:EaseInButtons(self.items, nil, "open")
		end
		if set_focus then
			self.idButtonsList.RecalcVisibility = empty_func
			self:SetInitFocus(set_focus)
			self.idButtonsList.RecalcVisibility = nil
		end
		
		if bFirst then
			local hud = GetHUD()
			local sizey
			if hud then		
				local ctrl = hud.idMiddle
				sizey = ctrl.box:sizey()
				hud.idMiddle:SetVisible(false)
				hud.idBlurRectMiddle:SetVisible(false)
				EdgeAnimation(false, ctrl, 0, ctrl.box:sizey(), 2*const.InterfaceAnimDuration )
			end

			local ctrl = self.idUtilityList
			ctrl:SetVisible(true)
			ctrl.idBlurRectMiddle:SetVisible(true)
			local offset = ctrl.box:sizey()
			offset = offset>0 and offset or sizey
			EdgeAnimation(true, ctrl, 0, offset, 2*const.InterfaceAnimDuration)

			self.idButtonsListScroll.FadeInTime = 140
			self:StretchCloseAnimation(self.idCategoryList.idCategoriesPad, false, self.lines_stretch_time_init, "invert")
			local interpolation_start = GetPreciseTicks()
			self:EaseInButton(self.idCategoryList.idCatBkg, interpolation_start, "open")
			self:EaseInButtons(self.cat_items, interpolation_start, "open")
		end
		if update_hightlight then
			Sleep(300)
			self:UpdateHintHighlight()
		end
		if self.popup then
			self.popup:SetVisible(true)
		end
	end, self)
end

function XBuildMenu:CloseItemsInterpolation()
	if self:IsThreadRunning("CloseThread") then
		return
	end

	self:StopOpenCloseInterpolation()

	local interpolation_start = GetPreciseTicks()
	self:EaseInButton(self.idCategoryList.idCatBkg, interpolation_start, not "open")
	self:EaseInButtons(self.cat_items, interpolation_start, not "open")
	self:EaseInButtons(self.items, interpolation_start, not "open")
	
	interpolation_start = interpolation_start + button_ease_total_duration
	self.idBackground.FadeOutTime = self.lines_stretch_time_init
	self.idButtonsListScroll.FadeOutTime = self.lines_stretch_time_init
	self.idCategoryList.idCategoriesPad.FadeOutTime = self.lines_stretch_time_init
	self:StretchCloseAnimation(self.idBackground, interpolation_start, self.lines_stretch_time_init, not "invert")
	self:StretchCloseAnimation(self.idCategoryList.idCategoriesPad, interpolation_start, self.lines_stretch_time_init, not "invert")
	self.idDecorations:SetVisible(false, true)
	self.idBackground:SetVisible(false)
	self.idButtonsListScroll:SetVisible(false)
	self.idCategoryList.idCategoriesPad:SetVisible(false)

	local ctrl = self.idUtilityList		
	EdgeAnimation(false, ctrl, 0, ctrl.box:sizey(),2*const.InterfaceAnimDuration )
	ctrl:SetVisible(false)
	ctrl.idBlurRectMiddle:SetVisible(false)

	self:CreateThread("CloseThread", function()
		Sleep(button_ease_total_duration + button_ease_duration)
		XDialog.Close(self)
	end)
end

function XBuildMenu:GetItems(category_id)
	local buttons = {}
	local items = UIItemMenu(category_id, "create")
	for i=1, #items do
		local item = items[i]
		local create_item = item
		item.ButtonAlign ="bottom"
		local count,sub_items = 0
		if item.open_as_popup then
			sub_items, count = UIItemMenu(item.name, "create")
			local default = g_BuildMenuDefaultItem and g_BuildMenuDefaultItem[item.name] 
			local first = default and table.find_value(sub_items, "Id", default)
			if not first then
				first = table.find_value(sub_items, "enabled", true)	
			end
			if first then
				g_BuildMenuDefaultItem = g_BuildMenuDefaultItem or {}
				g_BuildMenuDefaultItem[item.name] = first.Id
			end
			create_item = next(sub_items) and (first or sub_items[1])
			create_item.sub_category = item.name
		end

		create_item.UpdateSubCategoryIcon = function(this)
			this.idSubCategoryIcon:SetVisible(this.open_as_popup and count > 1)
		end
		
		create_item.SelectButton = function(this)
			HexButtonItem.SelectButton(this)
			if this.open_as_popup then
				--if not(self.popup and self.popup.anchor_target==this.idButton) then
					local first = i==1
					self:FillSubCategoryItems(this.sub_category, this, first )
				--end
				if RolloverWin then
					RolloverWin:InvalidateLayout()
				end
			elseif self.popup then
				self.popup:Close()
			end
		end	
		
		create_item.DeselectButton = function(this, pt, ...)
			HexButtonItem.DeselectButton(this)
			if this.popup then
				if not IsPoint(pt) or not this.popup:MouseInWindow(pt) and this.popup.window_state~="destroying" then
					this.popup:Close()
				end	
			end
		end	
		
		create_item.Open = function(this)
			HexButtonItem.Open(this)
			this.idSubCategoryIcon:SetVisible(this.open_as_popup and count > 1)
			this.idButtonContainer.SetRollover = function(bc,rollover)
				XWindow.SetRollover(bc, not not(rollover or this.popup))
			end
		end
		
		local button = HexButtonItem:new(create_item, self.idButtonsList)	
		button:SetMargins(box(0,15,0,0))
		buttons[#buttons + 1] =  button
	end
	return buttons
end


function XBuildMenu:CreateSubCategoryPopup(category_id, ctrl)
	if self.popup then
		self.popup:Close()
	end
	local popup = XPopup:new(
		{Id = "BuidlMenuPopup",
		 AnchorType = "custom", 
		 Background = RGBA(255,255,255,0),
		 FocusedBackground = RGBA(255,255,255,0),
		 BorderWidth = 0,
		 MaxHeight = 700,
		 ZOrder = self.ZOrder-2,
		 IdNode = true,
		LayoutMethod = "VList",
		LayoutVSpacing = -50,
	}, GetHUD())
	XSeparatedBlurRect:new({
		Id = "idBlurBackground",
		Mask = "UI/CommonRemaster/bm_advance_pad",
		BlurRadius = 10, 
		TintColor = RGBA(255, 255, 255, 255),
		Dock = "box",
	}, popup)
	XFrame:new({
		Id = "idBackground",
		Image = "UI/CommonRemaster/bm_advance_pad",
		Transparency = 128,
		Margins = box(17,-15,17,-40),
		Dock = "box",
	}, popup)
	local buttons = XWindow:new({
		Id = "idButtonsList",
		LayoutMethod = "VList",
		LayoutVSpacing = -50,
		Margins = box(0,0,0,10),
	},popup)
		

	popup.GetCustomAnchor =  function(this, x, y, width, height, anchor)
		local margins_x1, margins_y1, margins_x2, margins_y2 = ScaleXY(this.scale, this.Margins:xyxy())
		x = anchor:minx() + ((anchor:maxx() - anchor:minx())  -  width)/2
		y = anchor:miny() - height - margins_y2
		local yoffset = ScaleXY(this.scale, 0, 0)
		y = y + yoffset
		return x, y, width, height
	end

	popup.OnMouseEnter = function(this, pt, ...)
		if not this.into then
			XDestroyRolloverWindow(true)
		end
		SuspendRollover("build menu")
		XPopup.OnMouseEnter(this, pt)
	end
	
	popup.OnMouseLeft = function(this, pt, ...)
		local ctrl = popup.anchor_target
		if this:PointInWindow(pt) and not ctrl:PointInWindow(pt) then
			if RolloverWin then
				RolloverWin:InvalidateLayout()
			end	
			return "break"
		end	
		XCreateRolloverWindow(self.idContainer, IsUIStyleUsingGamepad(),true)
		ResumeRollover("build menu")
		if not ctrl:PointInWindow(pt) then
			ctrl:OnMouseLeft(pt)
		end
		this:Close()
		XPopup.OnMouseLeft(this, pt)
	end
	
	popup.OnDelete = function(this)
		self.sub_items = {}
		self.sub_items_parent = false
		self.popup = false
		local ctrl = this.anchor_target:ResolveId("node")
		ctrl.popup = false
		ctrl.idButtonContainer:SetRollover(false)
		ctrl:UpdateSubCategoryIcon()
		ResumeRollover("build menu")
	end
	
	popup.OnKillFocus = function(this, new_focus)
		if not this:GetVisible() then
			return
		end	
		return XPopup.OnKillFocus(this, new_focus)	
	end

	popup.OnLayoutComplete = function(this)
		if RolloverWin then RolloverWin:InvalidateLayout() end	
	end
		
	popup.OnXButtonDown =  function(this, button, source,...)	
		if blocked_xbox_shortcuts[button] then
			return
		end	
		if button == "DPadUp" or button == "DPadDown" then
			local focus = self.desktop and self.desktop.keyboard_focus
			local order = focus and focus:GetFocusOrder()
			local new_focus = this:GetRelativeFocus(order, XShortcutToRelation[button])
			if not new_focus and order then
				local y = order:y()
				if y == -2 and button == "DPadDown" then
					ctrl:SetFocus()
					ctrl:SelectButton()
				end
			end
			if new_focus then
				if focus then
					HexButtonItem.DeselectButton(focus,source, button)
				end
				new_focus:SetVisible(true)
				new_focus:SetFocus(true)
				new_focus:FillRollover()
				XCreateRolloverWindow(self.idContainer, true, self.context)
				new_focus:SelectButton()
			end
			return "break"
		end
		return self:OnXButtonDown(button, source, ...)
	end
	
	ctrl.popup = popup	
	self.popup = popup
	popup:SetAnchorTarget(ctrl.idButton)
	ctrl.SetVisible = function(this, visible, instant)
		HexButtonItem.SetVisible(this, visible,instant)
		if this.popup then
			this.popup:SetVisible(visible,instant)
		end	
	end
	ctrl.delete = function(this)
		if this.popup and this.popup.window_state~="destroying" then
			this.popup:delete()
		end
		HexButtonItem.delete(this)
	end

	return popup
end

function XBuildMenu:FillSubCategoryItems(category_id, ctrl, first)
	if self.hide_single_category then
		return 
	end	
	
	local buttons = {}
	local items = UIItemMenu(category_id, "create")
	if not next(items) then return end
	
	local popup = self:CreateSubCategoryPopup(category_id, ctrl)
	local default = g_BuildMenuDefaultItem and g_BuildMenuDefaultItem[category_id] 
	local plusone = 0
	local min = default and 1 or 2
	for i = #items, min, -1 do -- first is in the main  line as category item
		local item = items[i]
		if item.Id==default then
			plusone = -1
		end
		if item.Id~=default then
			item.ButtonAlign ="bottom"
			item.sub_category = category_id
			item.UpdateSubCategoryIcon = function(this)
				this.idSubCategoryIcon:SetVisible(false)
			end
			item.GetRolloverControl = function(this) 
				return self.idContainer 
			end
			item.GetMenuControl = function(this) 
				return self 
			end 
			item.SelectButton= function(this)
				popup.into = true
				HexButtonItem.SelectButton(this) 	
			end
			item.DeselectButton= function(this)
				popup.into = false
				HexButtonItem.DeselectButton(this) 	
			end
			item.FillRollover = function(this)
				XCreateRolloverWindow(self.idContainer, IsUIStyleUsingGamepad(),true)
				HexButtonItem.FillRollover(this) 
			end
			item.Open = function(this)
				HexButtonItem.Open(this)
				this.idSubCategoryIcon:SetVisible(false)
				this:SetScaleModifier(point(800,800))
				this.idText:SetVisible(false)
			end
			item.FocusOrder = point(ctrl:GetFocusOrder():x(), -i+plusone)
			local button = HexButtonItem:new(item, popup.idButtonsList)	

			buttons[#buttons + 1] = button
		end
	end
	self.sub_items = buttons
	self.sub_items_parent = ctrl
	if self:IsThreadRunning("OpenAnimation") then
		popup:SetVisible(false)
		-- set visible after opening animation
	end
	popup:Open()	
	--ctrl.idSubCategoryIcon:SetVisible(false)
	ctrl.idButtonContainer:SetRollover(true)	
end

function XBuildMenu:GetSubCategoryTemplates(cat_id)
	if not self.parent_category and not next(self.sub_items)then 
		return 
	end
	local subcategory = BuildMenuSubcategories[self.category_id] or BuildMenuSubcategories[cat_id]
	if subcategory and not subcategory.allow_template_variants then
		return
	end
	local variants = {}
	local items = next(self.sub_items) and self.sub_items or self.items
	for _, item in ipairs(items) do
		if item.enabled then
			variants[#variants + 1] = item.name
		end
	end
	local parent = self.sub_items_parent
	if parent and parent.enabled then
		table.insert_unique(variants, parent.name)
	end
	return variants
end

local function AddPassage(items)
	local building_template = BuildingTemplates.Passage
	local construction_cost = T(8720, "<formatedbuildinginfo('Passage')>")
	local description = building_template.description
	if g_Consts.InstantPassages == 0 then
		description = description .. Untranslated("\n\n") .. construction_cost
	end
	local hint = ""
	local binding = "actionBuild" .. building_template.class
	local shortcuts = GetShortcuts(binding)
	if shortcuts and (shortcuts[1] or shortcuts[2]) and IsUIStyleUsingKeyboard() then
		hint = T{10930, "Shortcut - <em><ShortcutName(shortcut, 'keyboard')></em>", shortcut = binding}
	end
	items[#items + 1] = {
		name = "Passage",
		display_name = building_template.display_name,
		display_name_twolines = building_template.display_name_twolines,
		icon = building_template.display_icon,
		description = description,
		hint = hint,
		enabled =  not g_Tutorial or (g_Tutorial.BuildMenuWhitelist and g_Tutorial.BuildMenuWhitelist[building_template.class]) or false,
		action = function()
			g_LastBuildItem = "Passage"
			GetInGameInterface():SetMode("passage_grid", {grid_elements_require_construction = g_Consts.InstantPassages == 0})
		end,
		build_pos = 20,
		close_parent = true,
	}
end

local function AddPassageRamp(items)
	local building_template = BuildingTemplates.PassageRamp
	local hint = ""
	local binding = "actionBuild" .. building_template.class
	local shortcuts = GetShortcuts(binding)
	if shortcuts and (shortcuts[1] or shortcuts[2]) and IsUIStyleUsingKeyboard() then
		hint = T{10930, "Shortcut - <em><ShortcutName(shortcut, 'keyboard')></em>", shortcut = binding}
	end
	items[#items + 1] = {
		name = "PassageRamp",
		display_name = building_template.display_name,
		display_name_twolines = building_template.display_name_twolines,
		icon = building_template.display_icon,
		description = T{8721, "<description>\n\n<formatedbuildinginfo('PassageRamp')>",description = building_template.description},
		hint = hint,
		enabled =  not g_Tutorial or (g_Tutorial.BuildMenuWhitelist and g_Tutorial.BuildMenuWhitelist[building_template.class]) or false,
		action = function()
			g_LastBuildItem = "PassageRamp"
			GetInGameInterface():SetMode("passage_ramp")
		end,
		build_pos = 21,
		close_parent = true,
	}
end

function UIItemMenu(category_id, bCreateItems)
	local items = {}
	local count = 0
	local subcategories = {}
	for _, building_template in pairs(BuildingTemplates) do	
		local show, prefabs, can_build, action, description = UIGetBuildingPrerequisites(category_id, building_template, bCreateItems)
		local template_category = building_template.build_category
		if category_id ~= template_category and BuildMenuSubcategories[template_category] and UIGetBuildingPrerequisites(template_category, building_template) then
			subcategories[template_category]  = true
		end
 		if show then
			count = count + 1
			if bCreateItems then
				local class = building_template.object_class
				class = class and g_Classes[class]
				local hint = ""
				local binding = "actionBuild" .. building_template.class
				local shortcuts = GetShortcuts(binding)
				if shortcuts and (shortcuts[1] or shortcuts[2]) and IsUIStyleUsingKeyboard() then
					hint = T{10930, "Shortcut - <em><ShortcutName(shortcut, 'keyboard')></em>", shortcut = binding}
				end
				
				local _, tech_enabled = GetBuildingTechsStatus(building_template.class, building_template.build_category)
				local available_prefabs = UICity:GetPrefabs(building_template.class)
				
				local gamepad_hint, open_research_ui
				if not g_Tutorial and not tech_enabled and available_prefabs == 0 then
					local hint_research = T(12604, "<left_click><left_click> Open Research Screen")
					if (hint or "") == "" then
						hint = hint_research
					else
						hint = table.concat({hint, hint_research}, "\n")
					end
					gamepad_hint = T(12605, "<ButtonA> Open Research Screen")
					open_research_ui = true
				end
				
				table.insert(items, {
					name = building_template.class,
					construction_mode = building_template.construction_mode,
					display_name = class and class.GetDisplayName(building_template) or building_template.display_name,
					display_name_twolines = class and class.GetDisplayNameTwoLines(building_template) or building_template.display_name_twolines,
					icon = building_template.display_icon,
					description = description,
					hint = hint,
					gamepad_hint = gamepad_hint,
					open_research_ui = open_research_ui,
					build_pos = building_template.build_pos or 1,
					enabled = can_build or false,
					prefabs = prefabs or false,
					action = action,
					Id = building_template.class,
					close_parent = true,
					open_as_popup = BuildMenuSubcategories[template_category] and BuildMenuSubcategories[template_category].open_as_popup or false,
				})
			end
		end
	end
	
	for id, preset in pairs(BuildMenuSubcategories) do
		if preset.category == category_id and subcategories[preset.id] then
			items[#items + 1] = {
				Id = preset.id,
				name = preset.category_name,
				display_name = preset.display_name,
				icon = preset.icon,
				description = preset.description,
				build_pos = preset.build_pos,
				category = preset.category,
				close_parent = preset.close_parent,
				action = function(context, button)
					preset.action(preset, context, button)
				end,
				open_as_popup = preset.open_as_popup,
			}
			count = count + 1
		end
	end
	
	if category_id == "Power" or category_id == "Cables" then
		--count = count + 1
		count = count + 1 --cables  
		if bCreateItems then
			local construction_cost =  T(8100, "<formatedbuildinginfo('ElectricityGridElement')>")
			local description = T(3971, "Connect Power producers and consumers by establishing Power grids.")
			local require_construction = not(g_Consts and g_Consts.InstantCables ~= 0)
			if require_construction and construction_cost~="" then
				description = description..Untranslated("\n\n")..construction_cost
			end
			local hint = ""
			local binding = "actionPlaceCable"
			local shortcuts = GetShortcuts(binding)
			if shortcuts and (shortcuts[1] or shortcuts[2]) and IsUIStyleUsingKeyboard() then
				hint = T{10930, "Shortcut - <em><ShortcutName(shortcut, 'keyboard')></em>", shortcut = binding}
			end
			items[#items + 1] = {
				name = "Cables",
				Id = "Cables",
				display_name = T(881, "Power Cables"),
				icon = "UI/IconsRemaster/Buildings/power_cables.tga",
				description = description,
				hint = hint,
				enabled = not g_Tutorial or not g_Tutorial.BuildMenuWhitelist or g_Tutorial.BuildMenuWhitelist.PowerCables or false,
				action = function()
					g_LastBuildItem =  "Cables"
					GetInGameInterface():SetMode("electricity_grid", {grid_elements_require_construction = require_construction})
				end,
				build_pos = 11,
				category = "Cables",
				close_parent = true,
				open_as_popup = true,
			}
		end
	end
	if category_id == "Cables" then
		count = count + 1
		if bCreateItems then
			local building_template = BuildingTemplates.ElectricitySwitch
			local hint = ""
			local binding = "actionBuild" .. building_template.class
			local shortcuts = GetShortcuts(binding)
			if shortcuts and (shortcuts[1] or shortcuts[2]) and IsUIStyleUsingKeyboard() then
				hint = T{10930, "Shortcut - <em><ShortcutName(shortcut, 'keyboard')></em>", shortcut = binding}
			end
			local description = T{8101, "<description>\n\n<formatedbuildinginfo('ElectricitySwitch')>",description = building_template.description}
			items[#items + 1] = {
				name = building_template.class,
				Id = building_template.class,
				display_name = building_template.display_name,
				display_name_twolines = building_template.display_name_twolines,
				icon = building_template.display_icon,
				description = description,
				hint = hint,
				enabled = not g_Tutorial or not g_Tutorial.BuildMenuWhitelist or g_Tutorial.BuildMenuWhitelist.ElectricitySwitch or false,
				action = function()
					g_LastBuildItem = building_template.class
					GetInGameInterface():SetMode("electricity_switch")
				end,
				build_pos = 21,
				category = "Cables",
				close_parent = true,
				open_as_popup = true,
			}
		end
	end
	if category_id == "LifeSupport" or category_id == "Pipes" then
		count = count + 1--pipes
		--count = count + 1
		if bCreateItems then
			local construction_cost = T(8102, "<formatedbuildinginfo('LifeSupportGridElement')>")
			local description = T(3972, "Transport Water and Oxygen.")
			local require_construction = not(g_Consts and g_Consts.InstantPipes ~= 0)
			if require_construction and construction_cost~="" then
				description = description..Untranslated("\n\n")..construction_cost
			end
			local hint = ""
			local binding = "actionPlacePipes"
			local shortcuts = GetShortcuts(binding)
			if shortcuts and (shortcuts[1] or shortcuts[2]) and IsUIStyleUsingKeyboard() then
				hint = T{10930, "Shortcut - <em><ShortcutName(shortcut, 'keyboard')></em>", shortcut = binding}
			end
			items[#items + 1] = {
				name = "Pipes",
				Id = "Pipes",
				display_name = T(882, "Pipes"),
				icon = "UI/IconsRemaster/Buildings/pipes.tga",
				description = description,
				hint = hint,
				enabled = not g_Tutorial or not g_Tutorial.BuildMenuWhitelist or g_Tutorial.BuildMenuWhitelist.Pipes or false,
				action = function()
					g_LastBuildItem = "Pipes"
					GetInGameInterface():SetMode("life_support_grid", {grid_elements_require_construction = require_construction})
				end,
				build_pos = 8,
				category = "Pipes",
				close_parent = true,
				open_as_popup = true,
			}
		end
	end
	if category_id == "Pipes" then
		count = count + 1
		if bCreateItems then
			local building_template = BuildingTemplates.LifesupportSwitch
			local hint = ""
			local binding = "actionBuild" .. building_template.class
			local shortcuts = GetShortcuts(binding)
			if shortcuts and (shortcuts[1] or shortcuts[2])and IsUIStyleUsingKeyboard() then
				hint = T{10930, "Shortcut - <em><ShortcutName(shortcut, 'keyboard')></em>", shortcut = binding}
			end
			local description = T{8103, "<description>\n\n<formatedbuildinginfo('LifesupportSwitch')>",description = building_template.description}
			items[#items + 1] = {
				name = building_template.class,
				Id = building_template.class,
				display_name = building_template.display_name,
				display_name_twolines = building_template.display_name_twolines,
				icon = building_template.display_icon,
				description = description,
				hint = hint,
				enabled = not g_Tutorial or not g_Tutorial.BuildMenuWhitelist or g_Tutorial.BuildMenuWhitelist.LifesupportSwitch or false,
				action = function()
					g_LastBuildItem = building_template.class
					GetInGameInterface():SetMode("lifesupport_switch")
				end,
				build_pos = 9,
				category = "Pipes",
				close_parent = true,
				open_as_popup = true,
			}
		end
	end
	if category_id == "Infrastructure" then
		count = count + 1
		local next_bld_pos = 23
		if bCreateItems then
			if not g_Tutorial or not g_Tutorial.BuildMenuWhitelist or g_Tutorial.BuildMenuWhitelist.Salvage then
				local binding = "Demolish"
				local shortcuts = GetShortcuts(binding)
				local hint = ""
				if shortcuts and (shortcuts[1] or shortcuts[2]) and IsUIStyleUsingKeyboard() then
					hint = T{10930, "Shortcut - <em><ShortcutName(shortcut, 'keyboard')></em>", shortcut = binding}
				end
				items[#items + 1] = {
					name = "Salvage",
					Id = "Salvage",
					display_name = T(3973, "Salvage"),
					icon = "UI/IconsRemaster/Buildings/salvage.tga",
					description = T(3974, "Marks buildings, cables and pipes to be demolished. Half of the construction resource cost of any salvaged buildings will be refunded."),
					hint = hint,
					action = function()
						g_LastBuildItem = "Salvage"
						GetInGameInterface():SetMode("demolish")
						PlayFX("DemolishButton", "start")
					end,
					build_pos = next_bld_pos,
					close_parent = true,
				}
			end
		end
	end

	if category_id == "Domes" then
		if IsBuildingAllowedIn("Passage", {CurrentMap.mapdata.Environment}) then
			AddPassage(items)
			count = count + 1
		end
		if IsBuildingAllowedIn("PassageRamp", {CurrentMap.mapdata.Environment}) then
			AddPassageRamp(items)
			count = count + 1
		end
	end
	
	table.sortby(items, "build_pos")
	if bCreateItems then
		return items, count
	else	
		return count
	end	
end

function XBuildMenu:FindCategoryOfItem(item_name)
	if item_name =="Power" or item_name == "LifeSupport" then 
		return item_name
	else
		local content_data = BuildingTemplates[item_name]
		if content_data and not content_data.hide_from_build_menu then
			local category = content_data.build_category
			local tech_shown, tech_enabled = GetBuildingTechsStatus(item_name, category)
			if tech_shown and tech_enabled then
				return category
			end
			if category==item_name then
				return category
			end	
		end
	end
end		

function OpenXBuildMenu(selected_dome, instant)
	if g_RightClickOpensBuildMenu and IsUIStyleUsingKeyboard() and
		not g_BuildMenuRightClickPopupShown and
		g_BuildMenuRightClicksCount < 10 and
		g_BuildMenuHUDClicksCount >= 10
	then
		g_BuildMenuRightClickPopupShown = true
		if (IsUIStyleUsingKeyboard()) and HintsEnabled then
			HintTrigger("HintSuggestShortcutBuildMenu")
		end
	end

	CloseDialog("GamepadIGMenu")
	OpenDialog("XBuildMenu", GetHUD().idBottom, { selected_dome = selected_dome, first_category = g_LastBuildCat, first_selected_item = g_LastBuildItem , instant = instant})
	CloseXInfopanel()
	UpdateInfobarVisibility("force")
end

function CloseXBuildMenu()
	CloseDialog("XBuildMenu")
end

function ReopenXBuildMenu()
	local bm = GetDialog("XBuildMenu")
	local dome = bm and bm.context and bm.context.selected_dome
	
	if IsValidThread(bm.refresh_thread) then
		DeleteThread(bm.refresh_thread)
	end

	g_LastBuildCat = bm.category

	XDialog.Close(bm)
	OpenXBuildMenu(dome, "no interpolation")
end

function OnMsg.CurrentMapChange(map_slot, map)
	CloseXBuildMenu()
end

OnMsg.MessageBoxOpened = CloseXBuildMenu

function ToggleXBuildMenu(count_right_click, close_action, ...)
	local build_menu = GetDialog("XBuildMenu")
	if build_menu then
		if build_menu:IsThreadRunning("CloseThread") then
			if count_right_click then
				g_BuildMenuRightClicksCount = g_BuildMenuRightClicksCount + 1
			end
			build_menu:delete()
			OpenXBuildMenu(...)
		else
			if close_action == "back" then
				build_menu:SelectParentCategory()
			else
				build_menu:Close()
			end
		end
	else
		if count_right_click then
			g_BuildMenuRightClicksCount = g_BuildMenuRightClicksCount + 1
		end
		OpenXBuildMenu(...)
	end
end

function RefreshBuilldMenuItem(item, building_template, category)
	if not building_template then
		return 
	end	
	local show, prefabs, can_build, action, description = UIGetBuildingPrerequisites(category, building_template, false, "ignore_check")
	item.enabled = can_build or false
	item.prefabs = prefabs or false
	item.description = description or item.description or false
	item:UpdateContent()
end				

function RefreshXBuildMenu()
	local build_menu = GetDialog("XBuildMenu")
	if not build_menu or build_menu.window_state == "destroying" then return end
	
	--a thread is needed here, because buildings add themselves to labels in their GameInit()
	--this way `wonder` buildings are taken into account when refreshing
	build_menu.refresh_thread = CreateGameTimeThread(function()
		ObjModifiedDelayed("BMUtilityButtons")
		local category = build_menu.category_id
		for i,item in ipairs(build_menu.items) do
			local building_template = BuildingTemplates[item.name]
			RefreshBuilldMenuItem(item, building_template,category)
		end
		for i,item in ipairs(build_menu.sub_items) do
			local building_template = BuildingTemplates[item.name]
			RefreshBuilldMenuItem(item, building_template, item.sub_category)
		end
	end)
end

function RefreshButtonFocus(new_focus, bm)
	local bm = bm or GetDialog("XBuildMenu")
	new_focus:SetVisible(true)
	new_focus:SetFocus(true)
	new_focus:FillRollover()
	if IsUIStyleUsingGamepad() then
		XCreateRolloverWindow(bm.idContainer, true, bm.context)
		new_focus:SelectButton()
	end
end

function RefreshXBuildMenuFocus()
	local build_menu = GetDialog("XBuildMenu")
	if build_menu then
		if g_LastBuildItem then
			local bSet =  false
			for i,item in ipairs(build_menu.items) do
				if g_LastBuildItem == item.name then
					item:SetFocus(true)
					RefreshButtonFocus(item,build_menu)
					bSet = true
					break
				end
			end
			if not bSet then					
				for i,item in ipairs(build_menu.sub_items) do
					if g_LastBuildItem == item.name then
						item:SetFocus(true)
						RefreshButtonFocus(item,build_menu)
						bSet = true
						break
					end
				end
			end
			if not bSet and next(build_menu.items) then
				local item = build_menu.items[1]
				item:SetFocus()
				RefreshButtonFocus(item,build_menu)
			end
		else
			build_menu:SetFocus(true)
		end
	end
end

local previous_was_construction
function OnMsg.UIModeChange(mode)
	local mode_dlg = GetInGameInterfaceModeDlg()
	local is_construction = mode_dlg and mode_dlg.is_construction

	local build_menu = GetDialog("XBuildMenu")
	if not previous_was_construction and not is_construction then
		CloseXBuildMenu()
	elseif not previous_was_construction and is_construction then	
		if build_menu then
			build_menu:SetVisible(false)
		end	
	elseif previous_was_construction and not is_construction then
		local build_menu = GetDialog("XBuildMenu")
		if build_menu then
			RefreshXBuildMenu()
			build_menu:SetVisible(true)
			RefreshXBuildMenuFocus()
		end
	end

	previous_was_construction = is_construction
end

function OnMsg.PreUIModeChange(mode)
	local is_construction = mode=="construction"
	if is_construction then
		local build_menu = GetDialog("XBuildMenu")
		if build_menu then
			build_menu:SetVisible(false)
		end	
	end
end

function OnMsg.SelectionChange()
	if SelectedObj then
		CloseXBuildMenu()
	end
end

function OnMsg.TechResearched()
	RefreshXBuildMenu()
end

GameVar("g_CheatUnlockAllSponsorBuildings", false)

function OnMsg.GetAdditionalBuildingLocks(template, locks)
	local classdef = g_Classes[template.object_class]
	if IsKindOf(classdef, "TradePadBase") and (not RivalAIs or next(RivalAIs) == nil) then
		locks.no_rivals = true
		return
	end
	
	if g_CheatUnlockAllSponsorBuildings then
		return
	end
	local sponsor = GetMissionSponsor()
	if BuildMenuPrerequisiteOverrides[template.template_name] then
		return
	end
	local sponsor_id = sponsor.id
	for i=1,3 do
		local sponsor_i = template["sponsor_name" .. i] or ""
		if sponsor_i ~= "" then
			local status_i = template["sponsor_status" .. i]
			if status_i == "disabled" and sponsor_id == sponsor_i then
				locks.sponsor_disabled = true
				return
			elseif status_i == "required" and sponsor_id ~= sponsor_i then
				locks.sponsor_required = true
				return
			end
		end
	end
end

function OnMsg.GetAdditionalBuildingLocks(template, locks)
	local environment = CurrentMap.mapdata.Environment
	locks.disabled_on_map_type = not IsBuildingAllowedIn(template.class, {environment})
	
	local classdef = g_Classes[template.object_class]
	if IsKindOf(classdef, "ShuttleHubBase") and environment == "Underground" then
		if not IsTechResearched("UndergroundFlightSchool") then
			locks.needs_underground_flight_school = true
		end
	end
end

GameVar("g_UnlockedMenuAfterLanding", false)
function OnMsg.RocketLanded(rocket)
	if g_UnlockedMenuAfterLanding then return end
	
	g_UnlockedMenuAfterLanding = true
	RefreshXBuildMenu()
end

local function fix_initial_rocket_landed(rev)
	if not rev or rev < 367212 then
		g_UnlockedMenuAfterLanding = (g_RocketsLandedCount or 0) > 0 or (UICity and UICity:HasLandedRocket())
	end
end

function SavegameFixups.FixInitialRocketLanded(metadata, rev)
	fix_initial_rocket_landed(rev)
end

if Platform.developer then
	OnMsg.OnDevMapStart = fix_initial_rocket_landed
end

function GetUtilityButtonState(id)
	local enabled, description = false, ""
	if not id then return enabled, description end
	
	local construction_cost, require_construction = "", false
	
	local function enabled_in_tutorial(building)
		return not g_Tutorial or not g_Tutorial.BuildMenuWhitelist or g_Tutorial.BuildMenuWhitelist[building] or false
	end
	
	if id == "pipes" then
		construction_cost = T(8102, "<formatedbuildinginfo('LifeSupportGridElement')>")
		description = T(3972, "Transport Water and Oxygen.")
		require_construction = not (g_Consts and g_Consts.InstantPipes ~= 0)
		enabled = enabled_in_tutorial("Pipes")
	elseif id == "power_cables" then
		construction_cost =  T(8100, "<formatedbuildinginfo('ElectricityGridElement')>")
		description = T(3971, "Connect Power producers and consumers by establishing Power grids.")
		require_construction = not (g_Consts and g_Consts.InstantCables ~= 0)
		enabled = enabled_in_tutorial("PowerCables")
	elseif id == "tracks" then
		construction_cost = T(488840369890, "<formatedbuildinginfo('Track')>")
		description = T(14400, "Used by Trains to travel between Stations.")
		require_construction = true
		enabled = IsBuildingAllowedIn("Track", {CurrentMap.mapdata.Environment}) and enabled_in_tutorial("Track")
	elseif id == "salvage" then
		description = T(900103677660, "Marks buildings, cables and pipes to be demolished. Half of the construction resource cost of any salvaged buildings will be refunded.")
		enabled = enabled_in_tutorial("Salvage")
	end
	
	if require_construction and construction_cost ~= "" then
		description = description .. Untranslated("\n\n") .. construction_cost
	end
	
	if not g_Tutorial and not g_UnlockedMenuAfterLanding and id ~= "salvage" then
		enabled = false
		description = T(932621788674, "You need drones to construct this building.")
	elseif not enabled and g_Tutorial then
		description = T(8958, "Not yet available.")
	end
	
	return enabled, description
end