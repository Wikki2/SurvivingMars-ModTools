DefineClass.VRWorkshopBase = {
	__parents = { "Workshop" },
}

function VRWorkshopBase:OnDestroyed()
	Workplace.OnDestroyed(self)
	self:DestroyAttaches("VRWorkshopHologram")
end