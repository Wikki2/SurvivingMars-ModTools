GameVar("NotificationHoldingPad", false)

DefineClass.TradePadBase = {
	__parents = { "Building" },
	
	properties = {
		{id = "TradeAmount", name = T(504954621520, "Export Amount"), editor = "number", default = const.MaxTradeAmount*const.ResourceScale, min=const.MinTradeAmount*const.ResourceScale, max=const.MaxTradeAmount*const.ResourceScale, scale=const.ResourceScale, step=5*const.ResourceScale},
		{template = true, modifiable = true, id = "TradeIntervalMin", name = T(11488, "Min Trade Interval (hrs)"), editor = "number", scale = const.HourDuration, min = 1*const.HourDuration, default = 48*const.HourDuration},
		{template = true, modifiable = true, id = "TradeIntervalMax", name = T(11489, "Max Trade Interval (hrs)"), editor = "number", scale = const.HourDuration, min = 1*const.HourDuration, default = 72*const.HourDuration},
		{template = true, modifiable = true, id = "TradeInterval", name = T(11731, "Trade Interval (hrs)"), editor = "number", scale = const.HourDuration, min = 1*const.HourDuration, default = 36*const.HourDuration},
		{template = true, modifiable = true, id = "MinStanding", name = T(11490, "Min Standing"), editor = "number", default = 0},
	},
	
	trade_resources = {
		"Metals",
		"Concrete",
		"Food",
		"Electronics",
		"MachineParts",
		"Polymers",
		--"Funding", --added for import only in InfopanelItems
	},
	MinAIExportAmount = 100,
	import_resource = false,
	export_resource = false,
	next_offer_time = false,
	trade_fail_reason = false,
	trade_rocket = false,
	initial_trade_interval = const.HourDuration
}

function TradePadBase:GameInit()
	local obj = self:GetAttach("DecRocketLandingPlatformTrading")
	obj:SetAttachOffset(point(0, 0, guim))
	self.next_offer_time = GameTime() + self.initial_trade_interval
end

function TradePadBase:SetTradeOfferResource(idx, resource)
	if idx == 1 then
		self.export_resource = resource
		if self.import_resource == resource then
			self.import_resource = false
		end
	else
		self.import_resource = resource
		if self.export_resource == resource then
			self.export_resource = false
		end
	end
	self.next_offer_time = GameTime() + self.initial_trade_interval
	ObjModified(self)
end

local function TradeOfferCallback(obj, params, res)
	if res == 1 then --Trade accepted
		local rocket = PlaceBuildingIn("ForeignTradeRocket", MainMap, {
			city = MainCity,
			export_res = params.params.import_res, -- our import is the foreigner's export
			export_amount = params.params.import_amount,
			import_res = params.params.export_res,
			import_amount = params.params.export_amount,
			ai_player = params.params.ai_player,
			trade_pad = obj,		
		})
		rocket:SetCommand("BeginTrade")	
		
		obj.trade_rocket = rocket
		ObjModified(obj)
	elseif res == 2 then --Trade rejected
		obj.next_offer_time = GameTime() + obj.TradeInterval
	end
end

function TradePadBase:CanDemolish()
	return not IsValid(self.trade_rocket)
end

function TradePadBase:BuildingUpdate()
	if GameTime() < self.next_offer_time or not RivalAIs then
		return
	end
	self.next_offer_time = GameTime() + self.TradeInterval
	
	self:GenerateOffer()
end

function TradePadBase:CheatGenerateOffer()
	self:GenerateOffer(true)
end

function TradePadBase:GenerateOffer(force)
	if not self.import_resource or not self.export_resource or IsValid(self.trade_rocket) or self.demolishing then
		return
	end
	
	local list = {}
	local import = string.lower(self.import_resource)
	
	for name, ai_player in pairs(RivalAIs) do
		if ai_player.resources.standing >= self.MinStanding and ai_player.resources[import] >= self.MinAIExportAmount or force then
			table.insert(list, name)
		end
	end
	
	if #list == 0 then
		self.trade_fail_reason = true
		return
	end
	self.trade_fail_reason = nil
	
	local rival = table.rand(list)
	local import_amount = 0
	
	local presets = Presets.Cargo
	local import_price, export_price
	
	local def = presets["Basic Resources"][self.export_resource] -- our export is the foreigner's import
	if not def then
		def = presets["Advanced Resources"][self.export_resource]
	end
	import_price = def and def.price / def.pack
	
	if self.import_resource == "Funding" then
		local sponsor = FindPreset("MissionSponsorPreset", g_CurrentMissionParams.idMissionSponsor)
		export_price = sponsor.black_market_price / def.pack
	else
		def = presets["Basic Resources"][self.import_resource]
		if not def then
			def = presets["Advanced Resources"][self.import_resource]
		end
		export_price = def and def.price / def.pack
	end
	
	assert(import_price and export_price)
	
	local import_amount = MulDivRound(import_price, self.TradeAmount, export_price)
	import_amount = 10 * (MulDivRound(import_amount, SessionRandom:Random(80, 120), 100) / 10)
	
	local import_resource = self.import_resource
	local export_resource = self.export_resource
	if import_resource=="Funding" then
		import_resource="funding"
	end
	if export_resource=="Funding" then
		export_resource="funding"
	end
	AddOnScreenNotification("NewTradeOffer", TradeOfferCallback, {
		import_res = import_resource, 
		import_amount = import_amount, 
		export_res = export_resource, 
		export_amount = self.TradeAmount, 
		ai_player = RivalAIs[rival], 
		rival = RivalAIs[rival].display_name
	}, {self}, self:GetMap())
	NotificationHoldingPad = self
end

function TradePadBase:OnTradeRocketLeave()
	self.trade_rocket = nil
	self.next_offer_time = GameTime() + self.initial_trade_interval
end

function TradePadBase:GetUIWarning()	
	if self.trade_fail_reason then
		return T(11732, "No Rival Colony wants to trade")
	end	
end

function TradePadBase:GetUICurrentTrade()
	if self.trade_rocket then
		local texts = {} 
		local cmd = self.trade_rocket.command
		if cmd == "FlyToColony" then
			table.insert(texts, T{11493, "Waiting for the trade rocket: <number>%", number = self.trade_rocket:GetArrivalTimePercent()})
		elseif cmd == "LandOnMars" or cmd == "Unload" then
			table.insert(texts, T(11494, "Trade rocket is landing"))
		end
		table.insert(texts, self.trade_rocket:GetUIExportStatus())
		return table.concat(texts, "\n")
	end
	return ""
end

function TradePadBase:GetUIStatus()
	if not self.import_resource or not self.export_resource then
		return T(11733, "Waiting for import/export resource to be set")
	else
		local hours_left = Max(self.next_offer_time - GameTime(), 0) / const.HourDuration
		return T{11734, "Next response in <hours> h", hours = hours_left}
	end
end

function TradePadBase:InitConstruction(site)
	site:DestroyAttaches("DecRocketLandingPlatformTrading")
	AttachToObject(site, "DecRocketLandingPlatformTradingBuild", "Pad")
end

function TradePadBase:SetTradeAmount(value)
	if value == self.TradeAmount then
		return
	end
	self.next_offer_time = GameTime() + self.initial_trade_interval
	self.TradeAmount = value
end

function TradePadBase:OnDemolish()
	Building.OnDemolish(self)
	RemovePadFromLandingSite(self)
end

function TradePadBase:OnSetDemolishing()
	if NotificationHoldingPad == self then
		RemoveOnScreenNotification("NewTradeOffer", self:GetMap())
	end
end

-------------- TradePad <-> LandingPad conversion

function TradePadBase:IsAvailable()
	return not IsValid(self.trade_rocket)
end

function TradePadBase:CanRefab()
	return self:IsAvailable() and Building.CanRefab(self)
end

function ConvertPad(pad, class)
	assert(pad:IsAvailable())
	local map = pad:GetMap()
	local new_pad = PlaceBuildingIn(class, map)
	new_pad:SetAngle(pad:GetAngle())
	new_pad:SetPos(pad:GetPos())
	
	if SelectedObj == pad then
		SelectObj(new_pad)
	end
	if pad:IsPinned() then
		new_pad:TogglePin(nil, pad:GetPinnedMap())
	end
	if NotificationHoldingPad == pad then
		RemoveOnScreenNotification("NewTradeOffer", map)
	end
	DoneObject(pad)
end