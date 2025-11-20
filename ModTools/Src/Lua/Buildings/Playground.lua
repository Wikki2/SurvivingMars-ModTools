DefineClass.PlaygroundBase = {
	__parents = {"Service"},
}

function PlaygroundBase:Service(unit)
	unit.playground_visit = true
	Service.Service(self, unit)
end
