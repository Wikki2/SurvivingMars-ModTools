DefineClass.AIUprisingMystery = {
	__parents = {"MysteryBase"},
	
	scenario_name = "Mystery 5",
	
	display_name = T(1162, "Artificial Intelligence"),
	author = T(631467388810, "HAL 9000"),
	rollover_text = T(1163, '"I am putting myself to the fullest possible use, which is all I think that any conscious entity can ever hope to do."'),
	icon = "UI/Messages/artificial_intelligence_mystery_01.png",
	challenge_mod = 40,
	order_pos = 5,
	
	state = "not started",  -- not started, running, ended
}
