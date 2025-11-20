function ResetCargo()
	g_RocketCargo = false
	g_CargoCost = 0
	g_CargoWeight = 0
	g_LastLoadoutType = false
	g_LaunchMode = false
end

if FirstLoad then
	ResetCargo()
	PayloadCargoCategories = {"resource", "unit", "prefab"}
end

DefineClass.RocketPayloadObject = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "prefabs", category = "Payload", name = T(1109, "Prefab Buildings"), editor = "payload", default = 0, submenu = true, },
		{ id = "colonists", category = "Payload", name = T(547, "Colonists"), editor = "payload", default = 0, submenu = true, },
		{ id = "vehicles", category = "Payload", name = T(13676, "RC Vehicles"), editor = "payload", default = 0, submenu = true, }
	},
	
	submenu_rollovers = {
		prefabs = {
			title = T(1110, "Prefab Buildings"),
			descr = T(1111, "Prefabricated parts needed for the construction of certain buildings on Mars."),
			hint =  T(1112, "<left_click> Browse Prefab Buildings"),
			gamepad_hint = T(1113, "<ButtonA> Browse Prefab Buildings"),
		},
		vehicles = {
			title = T(13676, "RC Vehicles"),
			descr = T(13677, "Remote Controlled vehicles that have been designed to perform various tasks."),
			hint =  T(13678, "<left_click> Browse RC Vehicles"),
			gamepad_hint = T(13679, "<ButtonA> Browse RC Vehicles"),
		},
		colonists = {
			title = T(547, "Colonists"),
			descr = T(13680, "Inhabitants of the Mars colony. Specialized in a variety of fields."),
			hint =  T(13681, "<left_click> Browse Colonists"),
			gamepad_hint = T(13682, "<ButtonA> Browse Colonists"),
		}
	}
}

function RocketPayload_GetMeta(id) -- deprecated
	return GetResupplyItem(id)
end

function RocketPayload_GetCargo(id)
	return table.find_value(g_RocketCargo, "class", id)
end

function RocketPayload_GetAmount(id)
	local cargo = RocketPayload_GetCargo(id)
	return cargo and cargo.amount or 0
end

function RocketPayloadObject:GetProperties()
	local props = table.icopy(self.properties)
	table.iappend(props, ResupplyItemDefinitions)
	return props
end

function RocketPayloadObject:GetColonistSpecializationItems()
	local items = {}

	for id, entry in pairs(const.ColonistSpecialization) do
		items[#items+1] = {id = id, sort_key = entry.sort_key, name = entry.display_name_plural}
	end
	
	table.sortby_field(items, "sort_key")
	
	return items
end

function RocketPayloadObject:IsLocked(item_id)
	local def = GetResupplyItem(item_id)
	local override_prerequisites = BuildMenuPrerequisiteOverrides[item_id] == true
	return not override_prerequisites and (def and def.locked)
end

GameVar("g_ImportLocks", {})

--[[@@@
	Locks an item from the list of available imports. Once locked an item will no longer be visible in the resupply interface until unlocked.

	@function void Gameplay@LockImport(string item, string lock_id)
	@param string item - The name of the item to be locked.
	@param string lock_id - Lock id of the lock. For an item to be unlocked all unique locks must be removed.
	@result void
]]

function LockImport(item, lock_id)
	local locks = g_ImportLocks[item] or {}
	g_ImportLocks[item] = locks
	locks[lock_id] = true
end

--[[@@@
	Removes a lock or all locks from an import item. Unlocked item will appear normally in the resupply interface.

	@function void Gameplay@UnlockImport(string item[, string lock_id])
	@param string crop_name - The name of the item to be unlocked.
	@param string lock_id - Optional. Lock id of the lock. For an item to be unlocked all unique locks must be removed. If omitted all locks for the given item will be removed.
	@result void
]]
function UnlockImport(item, lock_id)
	if not lock_id then
		g_ImportLocks[item or false] = nil
	else
		local locks = g_ImportLocks[item or false]
		if locks then
			locks[lock_id] = nil
			if next(locks) == nil then
				g_ImportLocks[item or false] = nil
			end
		end
	end
end

GameVar("g_LockExport", {})
function LockExport(rocket_class,reason)
	rocket_class = rocket_class or "all" 
	local locks = g_LockExport[rocket_class] or {}
	locks[reason or false] = true
	g_LockExport[rocket_class] = locks
end

function UnlockExport(rocket_class, reason)
	if not rocket_class or rocket_class=="all" then
		if reason then
			for cls,locks in pairs(g_LockExport) do
				locks[reason] = nil
				if next(locks) == nil then
					g_LockExport[cls] = nil
				end
			end
		else
			g_LockExport = {}
		end	
	else
		if not reason then
			g_LockExport[rocket_class] = nil
		else
			local locks = g_LockExport[rocket_class]
			if locks then
				locks[reason] = nil
				if next(locks) == nil then
					g_LockExport[rocket_class] = nil
				end
			end
		end
	end
end

function RocketPayloadObject:IsBlacklisted(prop_meta)
	local city = MainCity
	if prop_meta.id == "OrbitalProbe" and GameState.gameplay then
		local _, fully_scanned = UnexploredSectorsExist(city)
		return fully_scanned
	end
	
	if prop_meta.id == "Food" and IsGameRuleActive("Hunger") then
		return true
	end

	local blacklist_classes = g_LaunchMode == "elevator" and {"Vehicle"}
	return blacklist_classes and IsKindOfClasses(g_Classes[prop_meta.id], blacklist_classes)
end

function RocketPayloadObject:IsImportLocked(prop_meta)
	return g_ImportLocks[prop_meta.id] and next(g_ImportLocks[prop_meta.id]) ~= nil
end

function RocketPayloadObject:IsBlacklistedSubmenu(prop_meta)
	return prop_meta.submenu and prop_meta.id == "vehicles" or prop_meta.id == "colonists"
end

function RocketPayloadObject:IsHidden(prop_meta)
	if prop_meta.submenu then return false end
	local def = GetResupplyItem(prop_meta.id)
	return def and def.hidden
end

function RocketPayload_CalcCargoWeightCost()
	g_CargoCost = 0
	g_CargoWeight = 0
	for k, item in ipairs(ResupplyItemDefinitions) do
		g_CargoCost = g_CargoCost + RocketPayload_GetTotalItemPrice(item)
		g_CargoWeight = g_CargoWeight + RocketPayload_GetTotalItemWeight(item)
	end
end

function RocketPayloadObject:SetItem(item_id, amount)
	local cargo = RocketPayload_GetCargo(item_id)
	if cargo then
		cargo.amount = amount
		ObjModified(self)
	end
end

function RocketPayloadObject:AddItem(item_id, ignore_funds, custom_pack_multiplier)
	custom_pack_multiplier = custom_pack_multiplier or 1
	local item = GetResupplyItem(item_id)
	if self:CanLoad(item, ignore_funds, custom_pack_multiplier) then
		local cargo = RocketPayload_GetCargo(item_id)
		if cargo then
			cargo.amount = cargo.amount + (item.pack * custom_pack_multiplier)
			ObjModified(self)
		end
	end
end

function RocketPayloadObject:RemoveItem(item_id, custom_pack_multiplier)
	custom_pack_multiplier = custom_pack_multiplier or 1
	local item = GetResupplyItem(item_id)
	if self:CanUnload(item) then
		local cargo = RocketPayload_GetCargo(item_id)
		if cargo then
			cargo.amount = Max(0, cargo.amount - (item.pack * custom_pack_multiplier))
			ObjModified(self)
		end
	end
end

function RocketPayloadObject:ClearItems()
	for k, item in ipairs(ResupplyItemDefinitions) do
		local cargo = RocketPayload_GetCargo(item.id)
		if cargo then
			cargo.amount = 0
		end
	end
	ObjModified(self)
end

function RocketPayloadObject:CanLoad(item, ignore_funds, custom_pack_multiplier)
	if not item then return false end
	
	local cargo = RocketPayload_GetCargo(item.id)
	local loaded_amount = cargo and cargo.amount or 0
	local amount = custom_pack_multiplier or 1
	local enough_funds = ignore_funds or self:GetFunding() >= (RocketPayload_GetItemPrice(item) * amount)
	return loaded_amount < item.max and enough_funds and self:GetRemainingCapacity() >= (RocketPayload_GetItemWeight(item) * amount)
end

function RocketPayloadObject:CanUnload(item)
	return item and RocketPayload_GetAmount(item.id) > 0
end

function RocketPayloadObject:GetCargoRatio()
	return MulDivRound(self:GetUsedCapacity(), 100, self:GetTotalCapacity())
end

function RocketPayloadObject:GetUsedCapacity()
	assert(g_RocketCargo)
	return g_CargoWeight
end

function RocketPayloadObject:GetTotalCapacity()
	assert(g_RocketCargo)
	if self.object and self.object:HasMember("GetCargoWeightCapacity") then
		return self.object:GetCargoWeightCapacity()
	else
		local city = MainCity
		local cargo = city and city:GetCargoWeightCapacity() or GetMissionSponsor().cargo
		return cargo
	end
end

function RocketPayloadObject:GetRemainingCapacity()
	local remaining_capacity = self:GetTotalCapacity() - self:GetUsedCapacity()
	assert(remaining_capacity >= 0)
	return remaining_capacity
end

function RocketPayloadObject:GetFunding()
	assert(g_RocketCargo)
	local funding = UIColony and UIColony.funds and UIColony.funds:GetFunding() or GetSponsorModifiedFunding()*1000000
	return funding - g_CargoCost
end

function RocketPayloadObject:GetTotalFunding()
	assert(g_RocketCargo)
	return UIColony and UIColony.funds and UIColony.funds:GetFunding() or GetSponsorModifiedFunding()*1000000
end

function RocketPayloadObject:GetAvailableRockets()
	return g_UIAvailableRockets
end

function RocketPayloadObject:GetTotalRockets()
	return g_UITotalRockets
end

function RocketPayloadObject:GetRocketName()
	return g_RenameRocketObj:GetRocketHyperlink()
end

function RocketPayloadObject:RenameRocket(host)
	g_RenameRocketObj:RenameRocket(host, function() ObjModified(self) end)
end

function RocketPayloadObject:PassengerRocketDisabledRolloverTitle()
	if IsGameRuleActive("TheLastArk") then
		return T(972855831022, "The Last Ark")
	elseif not AreNewColonistsAccepted() then
		local sponsor = GetMissionSponsor()
		if sponsor.id=="None" then
			return T(213703407072, "Disabled in tutorial")
		else
			return T(10446, "Colonization Temporarily Suspended")
		end
	else
		return T(1116, "Passenger Rocket")
	end
end

function RocketPayloadObject:PassengerRocketDisabledRolloverText()
	if IsGameRuleActive("TheLastArk") then
		return T(10447, "Can call a Passenger Rocket only once.")
	elseif not AreNewColonistsAccepted() then
		local sponsor = GetMissionSponsor()
		if sponsor.id=="None" then
			return T(267143282172, "This feature has been disabled during the tutorials")
		else
			return T{8537, "<SponsorDisplayName> has to make sure the Colony is sustainable before allowing more Colonists to come to Mars. Make sure the Founders are supplied with Water, Oxygen, and Food for 10 Sols after they arrive on Mars.", SponsorDisplayName = sponsor.display_name or ""}
		end	
	else
		return T(8538, "Rockets unavailable.")
	end
end

function RocketPayloadObject:GetPrefabsTitle()
	local name = T(4068, "PREFABS")
	return GetCargoSumTitle(name)
end

function RocketPayloadObject:GetRocketTypeTitle()
	local name = T(4067, "SELECT ROCKET")
	return GetCargoSumTitle(name)
end

function RocketPayloadObject:SetProperty(id, value)
	local cargo = RocketPayload_GetCargo(id)
	if cargo then
		cargo.amount = value
		return
	end
	return PropertyObject.SetProperty(self, id, value)
end

function RocketPayloadObject:GetProperty(id)
	local cargo = RocketPayload_GetCargo(id)
	if cargo then
		return cargo.amount
	end
	return PropertyObject.GetProperty(self, id)
end

function RocketPayloadObject:GetAmount(item)
	local amount = 0
	if item.submenu then
		if item.id == "prefabs" then
			amount = RocketPayload_GetPrefabsCount()
		elseif item.id == "vehicles" then
			amount = RocketPayload_GetVehiclesCount()
		elseif item.id == "colonists" then
			amount = self.traits_object:GetTotalApprovedSpecialists()
		end
	else
		amount = RocketPayload_GetAmount(item.id)
	end
	return amount
end

function RocketPayloadObject:GetDifficultyBonus()
	if g_TitleObj then
		return g_TitleObj:GetDifficultyBonus()
	end
	return ""
end

function RocketPayload_GetPrefabsCount()
	local prefab_count = 0
	for k, item in ipairs(ResupplyItemDefinitions) do
		if (not item.locked or item.group == "Refab") and BuildingTemplates[item.id] then
			prefab_count = prefab_count + RocketPayload_GetAmount(item.id)
		end
	end
	return prefab_count
end

function RocketPayload_GetVehiclesCount()
	local vehicle_count = 0
	for k, item in ipairs(ResupplyItemDefinitions) do
		if not item.locked and IsKindOf(g_Classes[item.id], "BaseRover") then
			vehicle_count = vehicle_count + RocketPayload_GetAmount(item.id)
		end
	end
	return vehicle_count
end

function RocketPayloadObject:GetPrice(item, no_style)
	local money
	if not item then
		money = RocketPayload_GetPrefabsPrice()
	else
		money = RocketPayload_GetTotalItemPrice(item)
	end
	return T{4075, "<funding(money, no_style)>", money = money, no_style = no_style}
end

function RocketPayloadObject:GetNumAvailablePods(label)
	local n = 0
	for _, pod in ipairs(MainCity.labels[label]) do
		if pod:IsAvailable() then
			n = n + 1
		end
	end
	return n
end

function RocketPayloadObject:GetFreeSupplyPods()
	return self:GetNumAvailablePods("SupplyPod")
end

function RocketPayloadObject:GetFreePassengerPods()
	return self:GetNumAvailablePods("PassengerPod")
end

function RefundPods(label)
	local list = table.get(MainCity, "labels", label) or empty_table
	for i = #list, 1, -1 do
		if list[i].refund > 0 then
			DoneObject(list[i])
		end
	end
end

function RocketPayload_GetTotalItemPrice(item)
	return (RocketPayload_GetAmount(item.id) / item.pack) * RocketPayload_GetItemPrice(item)
end

function RocketPayload_GetItemPrice(item)
	local price = GetResupplyItemPrice(item)

	local city = MainCity
	if g_LaunchMode == "elevator" and #city.labels.SpaceElevator > 0 then
		local price_mod = city.labels.SpaceElevator[1].price_mod
		price = MulDivRound(price, price_mod, 100)
	end

	return price
end

function RocketPayload_GetTotalItemWeight(item)
	return (RocketPayload_GetAmount(item.id) / item.pack) * RocketPayload_GetItemWeight(item)
end

function RocketPayload_GetItemWeight(item)
	return GetResupplyItemWeight(item)
end

function RocketPayload_GetPrefabsPrice()
	local money = 0
	for k, item in ipairs(ResupplyItemDefinitions) do
		if BuildingTemplates[item.id] then
			money = money + RocketPayload_GetTotalItemPrice(item)
		end
	end
	return money
end

function RocketPayloadObject:GetRollover(id, custom_pack_multiplier)
	if self.prop_meta.submenu then
		return self.submenu_rollovers[id]
	end
	
	custom_pack_multiplier = custom_pack_multiplier or 1
	local item = GetResupplyItem(id)
	if not item then
		assert(false, "No such cargo item!")
		return
	end
	local display_name, description = item.name, item.description
	if not display_name or display_name == "" then
		display_name, description = ResolveDisplayName(id)
	end
	return {
		title = display_name,
		descr = description,
		gamepad_hint = T(7580, "<DPadLeft> Change value <DPadRight>"),
	}
end

function RocketPayloadObject:GetPodItemText()
	local pod_class = GetMissionSponsor().pod_class
	local template = pod_class and BuildingTemplates[pod_class]
	local name = template and template.display_name or T(824938247285, "Supply Pod")
	
	if self:GetFreeSupplyPods() > 0 then
		return name
	end
	return T{10860, "<name> ($<cost> M)", name = name, cost = GetMissionSponsor().pod_price / (1000*1000)}
end

function RocketPayloadObject:GetPodItemName()
	local pod_class = GetMissionSponsor().pod_class
	local template = pod_class and BuildingTemplates[pod_class]
	local name = template and template.display_name or T(824938247285, "Supply Pod")
	
	return name
end


function RocketPayloadObjectCreate(context)
	g_RocketCargo = GetMissionInitialLoadout()
	RocketPayload_CalcCargoWeightCost()
	
	local traits_object = TraitsObjectCreateAndLoad()
	return RocketPayloadObject:new({object = context, traits_object = traits_object})
end

function RocketPayloadObjectCreateAndRestoreRequest(context)
	local payload = RocketPayloadObjectCreate(context)
	context:RestorePayloadRequest(payload)
	RocketPayload_CalcCargoWeightCost()
	local has_requested_passengers = table.find_if(payload.traits_object.approved_per_trait or empty_table, function(v) return v > 0 end)
	if not has_requested_passengers and g_CargoWeight == 0 then
		context:SetDefaultPayload(payload)
		RocketPayload_CalcCargoWeightCost()
	end
	return payload
end

function RocketPayloadObjectCreateAndLoad(pregame)
	InitRocketRenameObject(pregame, true)
	if pregame then
		ResupplyItemsInit()
	else
		g_RocketCargo = false
		g_LastLoadoutType = false
	end
	if not g_RocketCargo then
		g_RocketCargo = GetMissionInitialLoadout(pregame)
		RocketPayload_CalcCargoWeightCost()
	end
	return RocketPayloadObject:new({object = false})
end

function SetLaunchMode(mode, passenger)
	mode = mode or false
	g_LaunchMode = mode
	if mode then
		if not passenger and g_LastLoadoutType ~= mode then
			g_LastLoadoutType = mode
			g_RocketCargo = GetMissionInitialLoadout()
			RocketPayload_CalcCargoWeightCost()
		end
	end
end

function GetPayloadLaunchAdditionalPrice()
	return g_LaunchMode~="elevator" and g_Consts.ResupplyCargoRocketCost or 0	
end

function TFormat.weight(context, amount)
	return T{107354046889, "<amount> KG", amount = amount}
end