DefineClass.SecurityStationBase =
{
	__parents = { "ElectricityConsumer", "Workplace" },
	properties = {
		{ id = "negated_renegades", default = 5, name = T(726, "Neutralized Renegades"), modifiable = true, editor = "number"},
	},
}

function SecurityStationBase:GetNegatedRenegades()
	if not self.working then
		return 0
	end	
	return MulDivRound(self.performance, self.negated_renegades, 100)
end

function SecurityStationBase:GetAdjustedRenegades()
	return self.parent_dome and self.parent_dome:GetAdjustedRenegades() or self:GetNegatedRenegades()
end

function SecurityStationBase:GetRenegadesCount()
	return #self.parent_dome.labels.Renegade
end

function SecurityStationBase:GetNotAdjustedRenegades()
	return T{727, "Renegades in the Dome <right><number>",number = #self.parent_dome.labels.Renegade}
end

function SecurityStationBase:GetDamageDecrease()
	return self.working and self.performance or 0 
end