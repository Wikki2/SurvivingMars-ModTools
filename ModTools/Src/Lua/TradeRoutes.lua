GameVar("MarsTradeRoutes", {})
GameVar("MarsTradeRouteNextId", 1)

DefineClass.MarsTradeRoute = {
	__parents = {"InitDone"},
	id = false,
	
	import = false,
	export = false,
	export_quantity = false,
	sponsor = false,
	standing_bonus = 2,
	
	basic_import = { "Metals", "Concrete", "Food" },
	advanced_import = { "Polymers", "Electronics", "MachineParts" },
	export_resource = { "Metals", "Concrete", "Food", "Polymers", "Electronics", "MachineParts" },
}

function MarsTradeRoute:Init()
	self.id = MarsTradeRouteNextId
	MarsTradeRouteNextId = MarsTradeRouteNextId + 1
	assert(not MarsTradeRoutes[self.id])
	MarsTradeRoutes[self.id] = self
end

function MarsTradeRoute:Done()
	MarsTradeRoutes[self.id] = nil
end

function MarsTradeRoute:Initialize(sponsor_id, existing_routes, allow_advanced_export)
	if sponsor_id == "BlueSun" then
		self.import = table.copy(self.basic_import)
		self.export = { "funding" }
	elseif sponsor_id == "Roscosmos" then
		self.import = table.copy(self.advanced_import)
		self.export = table.copy(self.basic_import)		
	elseif sponsor_id == "CNSA" then
		self.import = { "Food" }
		self.export = table.copy(self.export_resource)
	elseif sponsor_id == "ESA" then
		self.import = table.copy(self.advanced_import)
		self.export = { "Research" }
	else
		if SessionRandom:Random(100) < 50 then
			-- import basic resource
			self.import = table.copy(self.basic_import)
			self.export = table.copy(self.export_resource)
		else
			-- import advanced resource
			self.import = table.copy(self.advanced_import)
			self.export = table.copy(self.export_resource)
		end
	end
	
	if not allow_advanced_export then
		for _, res in ipairs(self.advanced_import) do
			table.remove_value(self.export, res)
		end
	end
	
	-- filter by routes
	for _, route in ipairs(existing_routes) do
		table.remove_value(self.import, route.export)
		table.remove_value(self.export, route.import)
	end
	
	-- pick import
	self.import = table.rand(self.import)
	
	-- remove import form available exports
	table.remove_value(self.export, self.import)
	
	-- pick export & exchange rate
	self.export = table.rand(self.export)
	self:CalcExchange()
	self.sponsor = sponsor_id
	
	return not not self.export_quantity
end

function MarsTradeRoute:SetExchange(import, export, export_quantity)
	self.import = import
	self.export = export
	self.export_quantity = export_quantity
end

function MarsTradeRoute:CalcExchange()
	if not self.import or not self.export then
		return
	end
	
	local presets = Presets.Cargo
	
	local def = presets["Basic Resources"][self.import]
	if not def then
		def = presets["Advanced Resources"][self.import]
	end
	
	local import_price = def and def.price / def.pack
	local export_price
	
	if self.export == "funding" then
		export_price = const.ResourceScale
	else	
		def = presets["Basic Resources"][self.export]
		if not def then
			def = presets["Advanced Resources"][self.export]
		end
		export_price = def and def.price / def.pack
	end
	
	if import_price and export_price then
		self.export_quantity = MulDivRound(import_price, const.ResourceScale, export_price)
		self.export_quantity = 10 * (MulDivRound(self.export_quantity, SessionRandom:Random(100, 150), 100) / 10)
	else	
		if table.find(self.basic_import, self.import) then
			if self.export == "funding" then
				self.export_quantity = SessionRandom:Random(1, 5) * const.Scale.mil
			elseif self.export == "Research" then
				self.export_quantity = SessionRandom:Random(1, 5)
			elseif table.find(self.advanced_import, self.export) then
				self.export_quantity = SessionRandom:Random(10, 50) * 10
			else
				self.export_quantity = SessionRandom:Random(10, 30) * 100
			end
		elseif table.find(self.advanced_import, self.import) then
			if self.export == "funding" then
				self.export_quantity = SessionRandom:Random(10, 20) * const.Scale.mil
			elseif self.export == "Research" then
				self.export_quantity = SessionRandom:Random(10, 50)
			elseif table.find(self.advanced_import, self.export) then
				self.export_quantity = SessionRandom:Random(10, 30) * 100
			else
				self.export_quantity = SessionRandom:Random(20, 50) * 100
			end
		else
			assert(false, "unexpected import")
		end
	end
end
GameVar("g_NewTradeRouteNotif", {})
GameVar("g_CloseTradeRouteNotif", {})
function OpenTradeRoute(ai_player, import, export, export_quantity)
	local route = PlaceObjectIn("MarsTradeRoute", MainMap)
	if import or export or export_quantity then
		assert(import and export and export_quantity, "Set all three trade route properties or leave them empty")
		route:SetExchange(import, export, export_quantity)
	else
		if not route:Initialize(ai_player.sponsor, ai_player.trade_routes, ai_player.resources.colonists >= 100) then
			-- couldn't find suitable trade to offer
			DoneObject(route)
			return
		end
	end
	table.insert(ai_player.trade_routes, route)
	
	local function CenterOnRivalColony()
		local spot = MarsScreenLandingSpots[ai_player.sponsor]
		MarsScreenMapParams.latitude = spot.latitude
		MarsScreenMapParams.longitude = spot.longitude
		local dlg = OpenPlanetaryView()
		StartNegotiation("Trade (Available)", ai_player, dlg)
	end
	local data = {
		rival_colony = ai_player.display_name, 
		res1 = route.import,
		number1 = 1000 * const.MaxTradeAmount,
		res2 = route.export, 
		number2 = route.export_quantity * const.MaxTradeAmount,
		reason = T(525774244873, "<rival_colony> offering <resource(number2, res2)> for <resource(number1, res1)>"),
		callback = CenterOnRivalColony,
	}
	RequestStaticDataNotif(g_NewTradeRouteNotif,"NewTradeRoute",false, GenerateDefaultNotifiParamFunc( T(535673069719, "New Trade Routes"), "no_count"),data,  MainMap)
--[[	AddOnScreenNotification("NewTradeRoute", CenterOnRivalColony, {
		rival_colony = ai_player.display_name, 
		res1 = route.import,
		number1 = 1000 * const.MaxTradeAmount,
		res2 = route.export, 
		number2 = route.export_quantity * const.MaxTradeAmount,
	}, nil, MainMap)
--]]	
	return route.id
end

function CloseTradeRoute(ai_player, route_id)	
	local route 
	if route_id then
		local idx 
		idx, route = table.remove_value(ai_player.trade_routes, "id", route_id)
	else
		route = table.remove(ai_player.trade_routes)
	end	
	local data = {
		rival_colony = ai_player.display_name, 
		res1 = route.import,
		number1 = 1000 * const.MaxTradeAmount,
		res2 = route.export, 
		number2 = route.export_quantity * const.MaxTradeAmount,
		rollover_text = T(11204, "Any Rockets that are currently assigned will finish their trade course."),
		reason = T(364189394751, "<rival_colony> is no longer offering <resource(number2, res2)> for <resource(number1, res1)>"),
	}
	RequestStaticDataNotif(g_CloseTradeRouteNotif,"ClosedTradeRoute",false, GenerateDefaultNotifiParamFunc( T(350075441534, "Closed Trade Routes"), "no_count"),data,  MainMap)
	--[[AddOnScreenNotification("ClosedTradeRoute", nil, {
		rival_colony = ai_player.display_name, 
		res1 = route.import,
		number1 = 1000 * const.MaxTradeAmount,
		res2 = route.export, 
		number2 = route.export_quantity * const.MaxTradeAmount,
		rollover_text = T(11204, "Any Rockets that are currently assigned will finish their trade course."),
	}, nil, MainMap)
	--]]
	DoneObject(route)
end

function GetLastTradeRouteImport()
	local route = MarsTradeRoutes[MarsTradeRouteNextId-1]
	return route and route.import
end

function GetLastTradeRouteExport()
	local route = MarsTradeRoutes[MarsTradeRouteNextId-1]
	return route and route.export
end

function TradeRouteImportCombo()
	local list = {}
	table.iappend(list, MarsTradeRoute.basic_import)
	table.iappend(list, MarsTradeRoute.advanced_import)
	return list
end

function TradeRouteExportCombo()
	local list = {}
	table.iappend(list, MarsTradeRoute.export_resource)
	list[#list + 1] = "Research"
	list[#list + 1] = "funding"
	return list
end