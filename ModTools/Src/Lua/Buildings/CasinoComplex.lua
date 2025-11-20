DefineClass.CasinoComplexBase = {
	__parents = { "ElectricityConsumer", "ServiceWorkplace" },
}
function CasinoComplexBase:Service(unit, duration)
	if unit.traits.Gambler then
		if self:Random(100) < 50 then
			local trait = TraitPresets.Gambler
			unit:ChangeSanity(-trait.param * const.Scale.Stat, trait.id)
		end
	end
	ServiceWorkplace.Service(self, unit, duration)
end