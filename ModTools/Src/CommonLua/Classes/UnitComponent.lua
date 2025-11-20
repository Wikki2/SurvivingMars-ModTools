DefineClass.UnitComponent =
{
	__parents = { "MapObject", "BaseUnit", "Modifiable", "InitDone" },
	flags = { efMovable = true },
}

-- used to add default methods in the ObjectBaseClass, that would  be overriden from components eventually
AutoResolveMethods.IsIncapacitated = "or"
AutoResolveMethods.OnIncapacitatedChanged = true

-- a class to be inherited both by the unit components and the unit class itself
DefineClass.BaseUnit =
{
	__parents = { "PropertyObject" },
	properties = {
		{ category = "Status", id = "incapacitated", name = "Active", editor = "bool", read_only = true },
	},
	IsIncapacitated = empty_func,
	OnIncapacitatedChanged = empty_func,
	GetDef = empty_func,
	
	HasStatusUI = empty_func,
	
	incapacitated = false,
}

function BaseUnit:UpdateIncapacitated()
	local incapacitated = self:IsIncapacitated() or false
	if incapacitated == self.incapacitated then
		return
	end
	self.incapacitated = incapacitated
	self:OnIncapacitatedChanged(incapacitated)
end

const.MovePace = {
	Auto = -1,
	Walk = 0,
	Trot = 1,
	Run = 2,
}

function GetPaceItems()
	local items = {}
	for text, value in pairs(const.MovePace) do
		items[#items + 1] = { value = value, text = text }
	end
	table.sortby_field(items, "value")
	return items
end

AutoResolveMethods.GetMovePace = "max"
BaseUnit.GetMovePace = empty_func

function BaseUnit:ResolveMovePace(dest, ...)
	return self:GetMovePace()
end

function BaseUnit:OnObjUpdate()
	self:ClearAnims(true)
end