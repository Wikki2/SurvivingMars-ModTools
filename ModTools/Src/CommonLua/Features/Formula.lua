-- A Formula is a function returning a numeric value that can be described/displayed to the players

GetValueScaleText = {}

DefineClass.Formula = {
	__parents = { "PropertyObject" },
	Description = "",

	EditorView = Untranslated("<Description>"),
	StoreAsTable = true,
	ValueScale = false,
}

function Formula:GetDescription()
	return T{self.Description, self}
end

function Formula:GetEffectText()
	return self:GetDescription()
end

function Formula:eval(...)
	return 0
end

function Formula:Evaluate(...)
	local ok, res = procall(self.eval, self, ...)
	return ok and res or 0
end

function Formula:GetValueScale()
	return self.ValueScale
end

function Formula:GetValueText(value)
	local f = GetValueScaleText[self.ValueScale]
	if f then return f(self, value) end
	return value
end


----- GetValueScaleText functions

function GetValueScaleText.sec(self, value)
	return Untranslated(string.format("%ds", value))
end

function GetValueScaleText.h(self, value)
	return Untranslated(string.format("%dh", value))
end


----- PercentFormula

DefineClass.PercentFormula = { -- this formula returns a percent (0 - 100) value
	__parents = { "Formula" },
}


----- CountFormula

DefineClass.CountFormula = { -- this formula returns a count: from 0 to GetMax()
	__parents = { "Formula" },
}

function CountFormula:GetMaxValue(parent, ...)
	return 1
end


----- ResourceFormula

if const.ResourceScale then

DefineClass.ResourceFormula = {
	__parents = { "Formula" },
	properties = {
		{ id = "Resource", editor = "preset_id", default = "", base_class = "Resource" },
	},
	ValueScale = "res",
}

function GetValueScaleText.res(self, value)
	local res = self.Resource
	if res then
		return FormatResource(self.Resource, value)
	end
	return value / const.ResourceScale
end

end


----- ScriptFormula

DefineClass.ScriptFormula = {
	__parents = { "Formula" },
	properties = {
		{ id = "Formula", editor = "script", default = return_0, params = function (self) return self.FormulaParams end },
		{ id = "Description", editor = "text", translate = true, default = "", },
	},
	FormulaParams = "obj, context",
}

function ScriptFormula:eval(...)
	return self.Formula.eval(...) or 0
end


----- RangeFormula

DefineClass.RangeFormula = {
	__parents = { "Formula" },
	properties = {
		{ id = "Min", editor = "number", default = 0, scale = Formula.GetValueScale },
		{ id = "Max", editor = "number", default = 0, scale = Formula.GetValueScale },
		{ id = "BasedOn", name = "Based on", editor = "nested_list", base_class = "PercentFormula", default = false, },
	},
}

function RangeFormula:GetDescription(...)
	local min, max = self.Min, self.Max
	local BasedOn = self.BasedOn
	if #BasedOn == 0 or min >= max then return min end
	min = self:GetValueText(min)
	max = self:GetValueText(max)
	if #BasedOn == 1 then
		return T{123414291023, "<Min>-<Max> based on <descr>", min = min, max = max, descr = BasedOn[1]:GetDescription(...)}
	end
	local descr = {}
	for _, factor in ipairs(BasedOn) do
		descr[#descr + 1] = factor:GetDescription(...)
	end
	return T{578104965955, "<Min>-<Max> based on <list(descr)>", min = min, max = max, descr = descr}
end

function RangeFormula:eval(...)
	local min, max = self.Min, self.Max
	if #self.BasedOn == 0 or min == max then return min end
	local percent = 0
	for _, formula in ipairs(self.BasedOn) do
		percent = percent + formula:eval(...)
	end
	percent = percent / #self.BasedOn
	return min + (max - min) * percent / 100
end


----- BonusFormula

DefineClass.BonusFormulaItem = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "Amount", editor = "number", default = 0,
			scale = function(self) local parent = GetParentTableOfKind(self, "Formula") return parent and parent:GetValueScale() end },
		{ id = "AmountIsForMax", name = "Amount is for maximum", editor = "bool", default = false },
		{ id = "Count", editor = "nested_obj", base_class = "CountFormula", default = false, },
	},
}

function BonusFormulaItem:GetEditorView()
	local parent = GetParentTableOfKind(self, "Formula")
	return self:GetDescription(parent)
end

function BonusFormulaItem:GetDescription(parent, ...)
	local amount = self.Amount
	if amount == 0 then return "" end
	local Count = self.Count
	if not Count then return parent:GetValueText(amount) end
	if self.AmountIsForMax then
		return T{661864486724, "<sign><amount> at max <descr>", sign = amount > 0 and T(967528409537, "+") or "", amount = parent:GetValueText(amount), descr = Count:GetDescription(...)}
	else
		return T{405999116595, "<sign><amount> per <descr>", sign = amount > 0 and T(967528409537, "+") or "", amount = parent:GetValueText(amount), descr = Count:GetDescription(...)}
	end
end

function BonusFormulaItem:GetEffectText(parent, ...)
	return self:GetDescription(parent, ...)
end

function BonusFormulaItem:eval(parent, ...)
	local count = self.Count and self.Count:eval(...) or 0
	local amount = self.Amount * count
	if self.AmountIsForMax then
		return amount / self.Count:GetMaxValue(parent, ...)
	end
	return amount
end


----- BonusFormula

DefineClass.BonusFormula = {
	__parents = { "Formula" },
	properties = {
		{ id = "Base", editor = "number", default = 0, scale = Formula.GetValueScale },
		{ id = "Bonuses", editor = "nested_list", base_class = "BonusFormulaItem", default = false, },
	},
	BonusPrefix = T(802661693352, "  "),
}

function BonusFormula:GetDescription(...)
	if #self.Bonuses == 0 then return self:GetValueText(self.Base) end
	local descr = {}
	if self.Base ~= 0 then
		descr[#descr + 1] = T{884433880706, "<Base>", Base = self:GetValueText(self.Base) }
	end
	local prefix = self.BonusPrefix or ""
	for i, bonus in ipairs(self.Bonuses) do
		descr[#descr + 1] = prefix .. bonus:GetDescription(self, ...)
	end
	return table.concat(descr, "\n")
end

function BonusFormula:GetBonusItemEffectText(bonus, ...)
	return bonus:GetEffectText(self, ...)
end

function BonusFormula:GetEffectText(...)
	local texts = {}
	local prefix = self.BonusPrefix or ""
	for i, bonus in ipairs(self.Bonuses) do
		local effect_text = self:GetBonusItemEffectText(bonus, ...)
		if effect_text then
			texts[#texts + 1] = prefix .. effect_text
		end
	end
	return TList(texts, "\n")
end

function BonusFormula:eval(...)
	local amount = self.Base
	for _, bonus in ipairs(self.Bonuses) do
		amount = amount + bonus:eval(self, ...)
	end
	return amount
end



----- BonusPercentFormula

DefineClass.BonusPercentFormula = {
	__parents = { "PercentFormula", "BonusFormula" },
	properties = {
		{ id = "Base", editor = false },
	},
}

function BonusPercentFormula:GetValueText(amount)
	return FormatPercent(nil, amount)
end

function BonusPercentFormula:GetBonusItemEffectText(bonus, ...)
	local amount = bonus:eval(self, ...)
	if amount == 0 then
		return
	end
	local name = bonus.Count and bonus.Count:GetEffectText(...)
	return T{128935544976, "<name><right><percentMultiplierWithSign(amount)>", name = name, amount = amount}
end