DefineClass.DreamMystery = {
	__parents = {"MysteryBase"},
	
	scenario_name = "Mystery 4",
	
	display_name = T(1180, "Inner Light"),
	author = T(325736564625, "Jean-Luc Picard"),
	rollover_text = T(1181, '"Seize the time... Live now! Make now always the most precious time. Now will never come again."'),
	icon = "UI/Messages/inner_light_mystery_01.png",
	challenge_mod = 20,
	order_pos = 2,
	
	dream_index = 0,
	state = "not started",  -- not started, running, ended
	mirage_thread = false,
}

GameVar("g_MysteryDream", false)

function Dream_StartMirages(city)
	assert(UIColony.mystery.state ~= "running")
	UIColony.mystery.state = "running"
	UIColony.mystery.mirage_thread = CreateGameTimeThread( function()
		Sleep(1000) -- give the scenario execution time to progress and reach WaitMsg("MysteryDream")
		while UIColony.mystery.state == "running" do
			if IsDisasterPredicted() or IsDisasterActive() then
				Sleep(5000)
			else
				Dream(city)
				Sleep(AsyncRand(const.DayDuration*3) + const.DayDuration*4)
			end
		end
	end )
end

function Dream_StopMirages(city)
	assert(UIColony.mystery.state == "running")
	UIColony.mystery.state = "ended"
	Msg("MysteryDreamEnded")
	
	for _, dome in ipairs(UIColony.city_labels.labels.Dome) do
		for _, colonist in ripairs(dome.labels.Dreamer) do
			colonist:RemoveTrait("Dreamer")
			colonist:AddTrait("DreamerPostMystery")
		end
	end
	
	g_HiddenTraits.Dreamer = true
end

function ShowMirage(map, enable)
	enable = enable or false
	if g_MysteryDream == enable then
		return
	end
	g_MysteryDream = enable
	SetDisasterLightmodelList(GetDisasterLightmodelList(), 1000, map)
	hr.RenderMirage = enable and 1 or 0
end

function OnMsg.DoneGame()
	hr.RenderMirage = 0
end

function OnMsg.LoadGame()
	if g_MysteryDream then
		hr.RenderMirage = 1
	end
end

function Dream(city)
	city.colony.mystery.dream_index = city.colony.mystery.dream_index + 1
	
	ShowMirage(city:GetMap(), true)
	Msg("MysteryDream")
	
	local mystery_ended = WaitMsg("MysteryDreamEnded", city:Random(const.DayDuration) + const.DayDuration)
	
	ShowMirage(city:GetMap(), false)
	if mystery_ended then
		assert(UIColony.mystery.state == "ended")
		return
	end
	Msg("MysteryDreamEnded")
	
	if city.colony.mystery.dream_index >= 2 then
		local current_dreamers = 0	
		for _, dome in ipairs(city.labels.Dome) do
			current_dreamers = current_dreamers + #dome.labels.Dreamer
		end
		if current_dreamers < 20 then
			Dream_CreateDreamers(city, 5, current_dreamers)
		end
	end
end

function Dream_CreateDreamers(city, n, current_dreamers)
	if not current_dreamers then
		current_dreamers = 0
		for _, dome in ipairs(city.labels.Dome) do
			current_dreamers = current_dreamers + #dome.labels.Dreamer
		end
	end
	local total_colonists = #city.labels.Colonist
	for i=1,Min(n, total_colonists - current_dreamers) do
		local start_index = AsyncRand(total_colonists)
		for j=1,total_colonists do
			local index = (start_index + j) % total_colonists + 1
			local colonist = city.labels.Colonist[index]
			if not colonist.traits.Dreamer then
				colonist:AddTrait("Dreamer")
				break
			end
		end
	end
end

function IsDreamMystery()
	return UIColony.mystery and UIColony.mystery:IsKindOf("DreamMystery")
end
