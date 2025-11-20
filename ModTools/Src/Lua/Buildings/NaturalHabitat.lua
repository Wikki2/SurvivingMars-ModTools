DefineClass.NaturalHabitatBase = {
	__parents = {"MicroGHabitatBase", "ShuttleLanding" },

	properties = {
		{category = "Service", id = "service_comfort", template = true, modifiable = true,
			default = 40 * const.Scale.Stat, max = 50 * const.Scale.Stat, editor = "number", scale = "Stat",
			name = T(730, "Service Comfort"),
		},
	},
}

function NaturalHabitatBase:KickResident(colonist, idx)
	colonist:SetDome(false)
	colonist:SetResidence(false)
end

function NaturalHabitatBase:ClosePositions(idx)
	MicroGHabitatBase.ClosePositions(self, idx)
	self:RefreshFreeLivingSpaces()
end
