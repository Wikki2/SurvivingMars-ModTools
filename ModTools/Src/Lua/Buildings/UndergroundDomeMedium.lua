DefineClass.UndergroundDomeMediumBase = {
	__parents = { "Dome" },
	configurable_attaches = {
		{"UndergroundMediumDome_Glass", "Origin"},
		{"DomePack_Entrance", "Entrance"},
		{"DomePack_EntranceTube", "Entrancetube"},
		{"UndergroundMediumDome_Reinforcement", "Origin"},
	},
	fx_actor_class = false,
}

function UndergroundDomeMediumBase:GameInit()
	self.fx_actor_class = "DomeMedium"
end