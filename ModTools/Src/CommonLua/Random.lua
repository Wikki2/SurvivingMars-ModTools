GameVar("GameSeed", function() return InitGameSeed() end)
GameVar("InteractionSeeds", {})
GameVar("InteractionSeed", function() return GameSeed end)

GameVar("LastMapLoadRandom", function() return GameSeed end)  -- used to generate MapLoadRandom
MapVar("MapLoadRandom", function(map) return InitMapLoadRandom(map) end)

function InitMapLoadRandom(map)
	if config.FixedMapLoadRandom then
		return config.FixedMapLoadRandom
	elseif Game then
		LastMapLoadRandom = xxhash(LastMapLoadRandom, mapdata and mapdata.NetHash or 0, map.name)
		return LastMapLoadRandom
	else
		return AsyncRand()
	end
end

function InitGameSeed()
	if config.FixedGameSeed then
		return config.FixedGameSeed
	elseif Game and (Game.seed_text or "") ~= "" then
		return xxhash(Game.seed_text)
	elseif netInGame and Libs.Network == "sync" then
		return netGameSeed
	else
		return AsyncRand()
	end
end

function OnMsg.NewGame()
	DebugPrint("Game Seed: ", Game.seed_text, GameSeed, "\n")
end

local BraidRandom = BraidRandom
local xxhash = xxhash

function ResetInteractionRand(seed)
	NetUpdateHash("ResetInteractionRand", seed)
	InteractionSeeds = {}
	InteractionSeed = xxhash(seed, GameSeed)
end

function InteractionRand(max, int_type, obj, target)
	assert(type(max) ~= "string")
	int_type = int_type or "none"
	assert(type(int_type) == "string")
	assert(not IsValid(obj) or obj:IsSyncObject() or IsHandleSync(obj.handle) or obj:GetGameFlags(const.gofPermanent) ~= 0)
	if type(max) == "number" and max <= 1 then
		return 0
	end

	local interaction_seeds = InteractionSeeds
	if not interaction_seeds then
		interaction_seeds = {}
		InteractionSeeds = interaction_seeds
		return 0
	end
	
	local interaction_seed = interaction_seeds[int_type] or xxhash(InteractionSeed, int_type)
	local rand
	rand, interaction_seed = BraidRandom(interaction_seed, max)
	interaction_seeds[int_type] = interaction_seed

	NetUpdateHash("InteractionRand", rand, max, int_type, obj)

	return rand, interaction_seed
end

function InteractionRandRange(min, max, int_type, ...)
	return min + InteractionRand(max - min + 1, int_type, ...)
end

function InteractionRandTable(t, int_type, ...)
	if #t == 0 then return end
	return t[1 + InteractionRand(#t, int_type, ...)]
end

function InteractionRandRange2(range, int_type, ...)
	return range.from + InteractionRand(range.to - range.from + 1, int_type, ...)
end

function OnMsg.NewMapLoaded(map)
	DebugPrint("MapLoadRandom: ", map.MapLoadRandom, "\n")
end

function InteractionRandCreate(int_type, obj, target)
	return BraidRandomCreate(InteractionRand(nil, int_type, obj, target))
end


----- ScriptCheckRandom

DefineClass.ScriptCheckRandom = {
	__parents = { "ScriptCondition", },
	properties = {
		{ id = "Chance", 
			editor = "number", default = 10, scale = "%", min = 0, max = 100, },
	},
	EditorView = Untranslated("Chance <percent(Chance)>"),
	EditorName = "Check random",
	EditorSubmenu = "Conditions",
	Documentation = "Checks a random chance.",
	CodeTemplate = 'InteractionRand(100, "CheckRandom") < self.Chance',
}
