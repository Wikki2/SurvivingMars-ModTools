DefineClass.MegaMallBase = {
	__parents = { "ElectricityConsumer", "ServiceWorkplace" },
}

function MegaMallBase:ConsumeOnVisit(unit, interest)
	if interest == "needFood" or interest == "interestDining" then
		self:Consume_Visit(unit)
	end
end

function MegaMallBase:CanConsume() --Mega mall should work even if it has no food supplied
	return true
end