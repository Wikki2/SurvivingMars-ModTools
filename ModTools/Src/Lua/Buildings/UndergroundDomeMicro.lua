DefineClass.UndergroundDomeMicroBase = {
	__parents = { "Dome" },
	configurable_attaches = {
		{"UndergroundMicroDome_Glass", "Origin"},
		{"DomePack_Entrance", "Entrance"},
		{"DomePack_EntranceTube", "Entrancetube"},
		{"UndergroundMicroDome_Reinforcement", "Origin"},
	},
	fx_actor_class = false,
}

function UndergroundDomeMicroBase:GameInit()
	self.fx_actor_class = "DomeMicro"
end