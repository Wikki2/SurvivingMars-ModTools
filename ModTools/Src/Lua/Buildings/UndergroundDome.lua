DefineClass.UndergroundDomeBase = {
	__parents = { "Dome" },
	configurable_attaches = {
		{"UndergroundDome_Glass", "Origin"},
		{"DomePack_Entrance", "Entrance"},
		{"DomePack_EntranceTube", "Entrancetube"},
		{"UndergroundDome_Reinforcement", "Origin"},
	},
	fx_actor_class = false,
}

function UndergroundDomeBase:GameInit()
	self.fx_actor_class = "DomeBasic"
end
