DefineClass.Funding = {
	__parents = { "InitDone" },
	funding = false,
	funding_gain = false,
	funding_gain_total = false,
	funding_gain_last = false,
	funding_gain_sol = false,
	funding_gain_last_hours = false,
}

function Funding:Init()
	self.funding = 0
end

function Funding.ForwardCalls(source, target)
	for _, call in pairs({"GetTotalFundingGain", "GetFunding", "ChangeFunding", "CalcModifiedFunding", "CalcBaseExportFunding"}) do
		source[call] = function(old_target, ...)
			return target[call](target, ...)
		end
	end
end

function Funding:UpdateFunding()
	self.funding_gain_sol = self.funding_gain
	self.funding_gain = false
end

function Funding:CalcBaseExportFunding(amount)
	return MulDivRound(amount or 0, g_Consts.ExportPricePreciousMetals*1000000, const.ResourceScale)
end

function Funding:CalcModifiedFunding(amount, source)
	amount = amount or 0
	if amount > 0 and source~="refund" then
		amount = MulDivRound(amount, g_Consts.FundingGainsModifier, 100)
	end
	return amount
end

function Funding:ChangeFunding(amount, source)
	amount = self:CalcModifiedFunding(amount, source)
	if amount == 0 then
		return
	end
	if (source or "") == "" then
		source = "Other"
	end
	if amount > 0 then
		self.funding_gain_total = self.funding_gain_total or {}
		self.funding_gain_last = self.funding_gain_last or {}
		self.funding_gain = self.funding_gain or {}
		self.funding_gain_last_hours = self.funding_gain_last_hours or {}
		
		self.funding_gain_total[source] = (self.funding_gain_total[source] or 0) + amount
		self.funding_gain[source] = (self.funding_gain[source] or 0) + amount
		self.funding_gain_last[source] = amount
		
		local current_hour = UIColony.hour
		self.funding_gain_last_hours[current_hour] = self.funding_gain_last_hours[current_hour] or {}
		self.funding_gain_last_hours[current_hour][source] = (self.funding_gain_last_hours[current_hour][source] or 0) + amount
	end
	self.funding = self.funding + amount
	Msg("FundingChanged", self, amount, source)
	return amount
end

function Funding:GetTotalFundingGain()
	local sum = 0
	for _, category in pairs(self.funding_gain_total) do
		sum = sum + category
	end
	return sum
end

function Funding:GetFunding()
	return self.funding
end

function OnMsg.NewHour(hour)
	UIColony.funds.funding_gain_last_hours = UIColony.funds.funding_gain_last_hours or {}
	UIColony.funds.funding_gain_last_hours[hour - 12 * const.HoursPerDay] = nil
end

function SavegameFixups.funding_gain_last_hours()
	UIColony.funds.funding_gain_last_hours = UIColony.funds.funding_gain_last_hours or {}
end

local funding_source_to_exports_type = {
	["Exports"] = { Export = true },
	["Tourist Profits"] = { Tourist = true, Celebrity = true },
	["Exports + Tourist Profits"] = { Tourist = true, Celebrity = true, Export = true },
}

function Funding:GetLastSolsFundingByType(sols, exports_type)
	local total = 0
	local remap = funding_source_to_exports_type[exports_type]
	if not next(remap) then return end
	for hour = UIColony.hour - sols * const.HoursPerDay + 1, UIColony.hour do
		for source, funding in pairs(UIColony.funds.funding_gain_last_hours and UIColony.funds.funding_gain_last_hours[hour]) do
			if remap[source] then
				total = total + funding
			end
		end
	end
	return total
end

DefineClass.ScriptCheckExports = {
	__parents = { "ScriptCondition", },
	properties = {
		{ id = "Sols", editor = "number", default = 10, min = 1, max = 10 },
		{ id = "Type", editor = "choice", default = "Exports + Tourist Profits", items = function() return table.keys2(funding_source_to_exports_type) end, },
		{ id = "Condition", editor = "choice", default = ">=", items = function (self, prop_meta) return { ">=", "<=", ">", "<", "==", "~=" } end, },
		{ id = "Value", name = "Value", editor = "number", scale = "mil", default = 0, },
	},
	EditorView = Untranslated("Check income from <Type> in the last <Sols> sols <Condition> <funding(Value,true)>"),
	EditorName = "Check exports/tourism in last sols",
	EditorSubmenu = "Conditions",
	CodeTemplate = "UIColony.funds:GetLastSolsFundingByType(self.Sols, self.Type) $self.Condition $self.Value",
	Param1Name = "obj",
	HasNegate = true,
}