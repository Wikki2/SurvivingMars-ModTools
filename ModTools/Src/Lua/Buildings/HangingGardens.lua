DefineClass.HangingGardensBase = {
	__parents = { "LifeSupportConsumerService" },
}

function HangingGardensBase:OnDestroyed()
	self:DestroyAttaches("HangingGardensWater")
	LifeSupportConsumerService.OnDestroyed(self)
end