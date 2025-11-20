DefineClass.ResourceTracking = {
	--tracked resource usage
	gathered_resources_today = false,
	gathered_resources_yesterday = false, --from surf deps, also it's more like current sol.
	gathered_resources_total = false,
	consumption_resources_consumed_yesterday = false,
	consumption_resources_consumed_today = false,
	maintenance_resources_consumed_yesterday = false,
	maintenance_resources_consumed_today = false,
	last_export = false, --last precious metals export info
	total_export = 0,    --total exported precious metals, in resource units
	fuel_for_rocket_refuel_today = 0,
	fuel_for_rocket_refuel_yesterday = 0,

	-- time series logs for bar graphs in CCC
	ts_colonists = false,
	ts_colonists_unemployed = false,
	ts_colonists_homeless = false,
	ts_drones = false,
	ts_shuttles = false,
	ts_buildings = false,
	ts_constructions_completed = false,
	ts_resources_stockpile = false,
	ts_resources_grid = false,
	constructions_completed_today = false,	
}


-------------- gathered resources
function ResourceTracking:InitGatheredResourcesTables()
	--conditional init so it can be used on save game load.
	self.gathered_resources_total = self.gathered_resources_total or {}
	self.gathered_resources_yesterday = self.gathered_resources_yesterday or {}
	self.gathered_resources_today = self.gathered_resources_today or {}
	self.consumption_resources_consumed_today = self.consumption_resources_consumed_today or {}
	self.consumption_resources_consumed_yesterday = self.consumption_resources_consumed_yesterday or {}
	self.maintenance_resources_consumed_today = self.maintenance_resources_consumed_today or {}
	self.maintenance_resources_consumed_yesterday = self.maintenance_resources_consumed_yesterday or {}
	
	for i = 1, #AllResourcesList do
		local r_n = AllResourcesList[i]
		self.gathered_resources_total[r_n] = self.gathered_resources_total[r_n] or 0
		self.gathered_resources_today[r_n] = self.gathered_resources_today[r_n] or 0
		self.gathered_resources_yesterday[r_n] = self.gathered_resources_yesterday[r_n] or 0
		self.consumption_resources_consumed_today[r_n] = self.consumption_resources_consumed_today[r_n] or 0
		self.consumption_resources_consumed_yesterday[r_n] = self.consumption_resources_consumed_yesterday[r_n] or 0
		self.maintenance_resources_consumed_today[r_n] = self.maintenance_resources_consumed_today[r_n] or 0
		self.maintenance_resources_consumed_yesterday[r_n] = self.maintenance_resources_consumed_yesterday[r_n] or 0
	end
	
	if not IsGameRuleActive("NoTerraforming") then
		self.produced_terraforming_yesterday = self.produced_terraforming_yesterday or {}
		self.produced_terraforming_today = self.produced_terraforming_today or {}
		self.atmosphere_loss_today = self.atmosphere_loss_today or 0
		self.atmosphere_loss_yesterday = self.atmosphere_loss_yesterday or 0
		for _, preset in ipairs(Presets.TerraformingParam.Default) do
			self.produced_terraforming_yesterday[preset.id] = self.produced_terraforming_yesterday[preset.id] or 0
			self.produced_terraforming_today[preset.id] = self.produced_terraforming_today[preset.id] or 0
		end
	end
end

function ResourceTracking:GatheredResourcesOnDailyUpdate()
	for i = 1, #AllResourcesList do
		local r_n = AllResourcesList[i]
		self.gathered_resources_yesterday[r_n] = self.gathered_resources_today[r_n]
		self.gathered_resources_today[r_n] = 0
		
		self.consumption_resources_consumed_yesterday[r_n] = self.consumption_resources_consumed_today[r_n]
		self.consumption_resources_consumed_today[r_n] = 0
		
		self.maintenance_resources_consumed_yesterday[r_n] = self.maintenance_resources_consumed_today[r_n]
		self.maintenance_resources_consumed_today[r_n] = 0
	end
	
	self.fuel_for_rocket_refuel_yesterday = self.fuel_for_rocket_refuel_today
	self.fuel_for_rocket_refuel_today = 0
end

function ResourceTracking:OnResourceGathered(r_type, r_amount)
	self.gathered_resources_today[r_type] = self.gathered_resources_today[r_type] + r_amount
	self.gathered_resources_total[r_type] = self.gathered_resources_total[r_type] + r_amount
	Msg("ResourceGathered", r_type, r_amount)
end

function ResourceTracking:OnConsumptionResourceConsumed(r_type, r_amount)
	self.consumption_resources_consumed_today[r_type] = self.consumption_resources_consumed_today[r_type] + r_amount
end

function ResourceTracking:OnMaintenanceResourceConsumed(r_type, r_amount)
	self.maintenance_resources_consumed_today[r_type] = self.maintenance_resources_consumed_today[r_type] + r_amount
end

function ResourceTracking:MarkPreciousMetalsExport(amount)
	if amount <= 0 then return end
	self.last_export = {amount = amount, day = UIColony.day, hour = UIColony.hour, minute = UIColony.minute}
	self.total_export = self.total_export + amount
	Msg("MarkPreciousMetalsExport", self, amount, self.total_export)
end

function ResourceTracking:FuelForRocketRefuelingDelivered(amount)
	self.fuel_for_rocket_refuel_today = self.fuel_for_rocket_refuel_today + amount
end

function ResourceTracking:InitTimeSeries()
	self.ts_colonists = TimeSeries:new()
	self.ts_colonists_unemployed = TimeSeries:new()
	self.ts_colonists_homeless = TimeSeries:new()
	self.ts_drones = TimeSeries:new()
	self.ts_shuttles = TimeSeries:new()
	self.ts_buildings = TimeSeries:new()
	self.ts_constructions_completed = TimeSeries:new()
	self.ts_resources = {}
	for _, resource in ipairs(GetStockpileResourceList()) do
		self.ts_resources[resource] = {
			stockpile = TimeSeries:new(),
			produced = TimeSeries:new(),
			consumed = TimeSeries:new()
		}
	end
	self.ts_resources_grid = {}
	for _, resource in ipairs{"water", "air", "electricity"} do
		self.ts_resources_grid[resource] = {
			stored = TimeSeries:new(),
			production = TimeSeries:new(),
			consumption = TimeSeries:new(),
		}
	end
	if not IsGameRuleActive("NoTerraforming") then
		self.ts_terraforming = {}
		for _, preset in ipairs(Presets.TerraformingParam.Default) do
			self.ts_terraforming[preset.id] = {
				value = TimeSeries:new(),
				production = TimeSeries:new(),
				loss = preset.id == "Atmosphere" and TimeSeries:new(),
			}
		end
	end
	self.ts_trains = TimeSeries:new()
end

function ResourceTracking:UpdateTimeSeries()
	if UIColony.day == 1 then return end

	self.ts_colonists:AddValue(#self.labels.Colonist)
	self.ts_colonists_unemployed:AddValue(#self.labels.Unemployed)
	self.ts_colonists_homeless:AddValue(#self.labels.Homeless)
	self.ts_drones:AddValue(#self.labels.Drone)

	self.ts_shuttles:AddValue(self:CountShuttles())
	self.ts_buildings:AddValue(self:CountBuildings())
	self.ts_constructions_completed:AddValue(self.constructions_completed_today)
	self.constructions_completed_today = 0

	local resource_overview_obj = GetCityResourceOverview(self)
	for resource, ts_resource in pairs(self.ts_resources) do
		ts_resource.stockpile:AddValue(resource_overview_obj:GetAvailable(resource))
		ts_resource.produced:AddValue(resource_overview_obj:GetProducedYesterday(resource))
		ts_resource.consumed:AddValue(resource_overview_obj:GetConsumedByConsumptionYesterday(resource) + resource_overview_obj:GetConsumedByMaintenanceYesterday(resource))
	end
	local water, air, electricity = self.ts_resources_grid.water, self.ts_resources_grid.air, self.ts_resources_grid.electricity
	water.stored:AddValue(resource_overview_obj:GetTotalStoredWater())
	air.stored:AddValue(resource_overview_obj:GetTotalStoredAir())
	electricity.stored:AddValue(resource_overview_obj:GetTotalStoredPower())
	
	local data = resource_overview_obj.data
	if (data.total_grid_samples or 0) > 0 then
		air.consumption:AddValue(data.total_air_consumption_sum / data.total_grid_samples)
		air.production:AddValue(data.total_air_production_sum / data.total_grid_samples)
		electricity.consumption:AddValue(data.total_power_consumption_sum / data.total_grid_samples)
		electricity.production:AddValue(data.total_power_production_sum / data.total_grid_samples)
		water.consumption:AddValue(data.total_water_consumption_sum / data.total_grid_samples)
		water.production:AddValue(data.total_water_production_sum / data.total_grid_samples)
		data.total_air_consumption_sum = 0
		data.total_air_production_sum = 0
		data.total_power_consumption_sum = 0
		data.total_power_production_sum = 0
		data.total_water_consumption_sum = 0
		data.total_water_production_sum = 0
		data.total_grid_samples = 0
	end
	
	if not IsGameRuleActive("NoTerraforming") then
		for _, preset in ipairs(Presets.TerraformingParam.Default) do
			local ts = self.ts_terraforming[preset.id]
			ts.value:AddValue(GetTerraformParam(preset.id))
			ts.production:AddValue(resource_overview_obj:GetProducedTerraformingYesterday(preset.id))
			if preset.id == "Atmosphere" then
				ts.loss:AddValue(resource_overview_obj:GetAtmosphereLossYesterday())
			end
		end
	end

	local trains_on_tracks = 0
	for _, track in ipairs(self.labels.Track) do
		trains_on_tracks = trains_on_tracks + #track.assigned_vehicles
	end
	self.ts_trains:AddValue(trains_on_tracks)
end

function ResourceTracking:GatheredResourcesOnHourlyUpdate(map)
	local maintenance_resources = self.maintenance_resources_consumed_yesterday
	local transportable_resources = {}
	local resource_overview = GetCityResourceOverview(self)	
	GatherTransportableResources(transportable_resources, self)
	for k,v in pairs(maintenance_resources) do
		if v > 0 and (transportable_resources[k]*const.HoursPerDay / v*const.HoursPerDay) < const.MinDaysMaintenanceSupplyBeforeNotification then
			RequestDataNotif(g_InsufficientMaintenanceResources,"InsufficientResources",{obj = k, obj_name = k, update = true, num_hours = (transportable_resources[k]*const.HoursPerDay / v*const.HoursPerDay)}, map)
		else
			DiscardNewObjsNotif(g_InsufficientMaintenanceResources,{obj = k,obj_name = k}, map)
		end
	end

	-- food
	local food_consumed = resource_overview:GetFoodConsumedByConsumptionYesterday()
	local food_total = resource_overview:GetAvailableFood()
	if food_total>0 and food_consumed>0 and (food_total*const.HoursPerDay /food_consumed*const.HoursPerDay ) < const.MinDaysFoodSupplyBeforeNotification  then
		RequestDataNotif(g_InsufficientMaintenanceResources,"InsufficientResources",{obj = "Food", obj_name = "Food", update = true, num_hours = (food_total*const.HoursPerDay /food_consumed*const.HoursPerDay )} , map)
	else
		DiscardDataNotif(g_InsufficientMaintenanceResources,{obj = "Food",obj_name = "Food"}, map)
	end
	
	local electricity_grids = GetCommandCenterPowerGrids()
	local lifesupport_grids = GetCommandCenterLifeSupportGrids()
	for i, egrid in ipairs(electricity_grids) do
		local el_consumption    = egrid.consumption
		local el_production     = egrid.production
		local el_stored        = 0
		for _, storage in ipairs(egrid.storages) do
			el_stored = el_stored + storage.current_storage
		end	
	   -- power
		if el_stored>0 and const.MinHoursPowerResourceSupplyBeforeNotification*(el_consumption - el_production) > el_stored then
			RequestDataNotif(g_InsufficientMaintenanceResources,"InsufficientResources",{obj = egrid, obj_name = "Power", update = true, num_hours = el_stored/(el_consumption - el_production)} , map)
		end
		if el_consumption <= el_production then
			DiscardDataNotif(g_InsufficientMaintenanceResources,{obj = egrid, obj_name = "Power"}, map)
		end	
	end
	
	for i, lgrid in ipairs(lifesupport_grids) do
		local lair, lwater = lgrid.air, lgrid.water
		local air_consumption   = lair.consumption
		local air_production    = lair.production
		local water_consumption = lwater.consumption
		local water_production  = lwater.production
		local air_stored        = 0
		for _, storage in ipairs(lair.storages) do
			air_stored = air_stored + storage.current_storage
		end	
		local water_stored = 0
		for _, storage in ipairs(lwater.storages) do
			water_stored = water_stored + storage.current_storage
		end	
		--water
		if water_stored>0 and const.MinHoursWaterResourceSupplyBeforeNotification*(water_consumption - water_production) > water_stored then
			RequestDataNotif(g_InsufficientMaintenanceResources,"InsufficientResources",{obj = lwater,obj_name = "Water", update = true, num_hours = water_stored/(water_consumption - water_production)}, map)
		end
		if water_consumption <= water_production then
			DiscardDataNotif(g_InsufficientMaintenanceResources,{obj = lwater, obj_name = "Water"}, map)
		end
	   -- air
		if air_stored>0 and const.MinHoursAirResourceSupplyBeforeNotification*(air_consumption - air_production) > air_stored then
			RequestDataNotif(g_InsufficientMaintenanceResources, "InsufficientResources",{obj = lair,obj_name = "Air", update = true,  num_hours = air_stored/(air_consumption - air_production)}, map)
		end
		if air_consumption <= air_production then
			DiscardDataNotif(g_InsufficientMaintenanceResources,{obj = lair, obj_name = "Air"}, map)
		end	
	end
end

function OnMsg.ConstructionComplete(bld)
	bld.city.constructions_completed_today = (bld.city.constructions_completed_today or 0) + 1
end

function CalcInsufficientResourcesNotifParams(displayed_in_notif)
	local params = {}
	local resource_names = {}
	local list_items = {}
	for _, data in ipairs(displayed_in_notif) do
		local name = data.obj_name or data.obj or data
		resource_names[#resource_names + 1] = TLookupTag("<icon_" .. name .. ">")
		local icon 
		if Resources[name] then
			icon = Resources[name].display_icon_1
		else
			assert("%s not in Resources table")
			local icon = GetResourceTextIcon(name)
	 	end
	 	list_items [#list_items + 1] = {reason = T{718654075836, "Less than <num_hours> of storage remain for <resource>"  } ,resource = "", reason_icon = icon,
												num_hours = FormatDuration(data.num_hours), obj = data.obj, 
												callback  =  function(item)	
													if item.obj and IsKindOf(item.obj, "SupplyGridFragment") then
														local root = CommandCenterChooseGridBuilding(item.obj)
														ViewAndSelectObject(root)
													end	
												 end}
	end
--	params.low_on_resource_text = #resource_names == 1 and T(839, "Resource:") or T(840, "Resources:")
	params.resources = table.concat(resource_names, " ")
	params.rollover_title = T(5640, "Low Storage")
	--params.rollover_text = T(10371, "Stored resources expected to last less than 3 Sols.")	
	params.items = list_items
	return params
end

GameVar("g_InsufficientMaintenanceResources", {})
GlobalGameTimeThread("InsufficientMaintenanceResourcesNotif", function()
	HandleNewObjsNotif(g_InsufficientMaintenanceResources, "InsufficientResources", nil, CalcInsufficientResourcesNotifParams, false, nil, false)
end)