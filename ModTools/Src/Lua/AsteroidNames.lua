
-- [Random Name][A][B][#] 
-- A increases every 5 sols. B and # increase with each call, but get reset once A increases.

local AsteroidReusableNames = {
	T(12907, "Eldath"),
	T(12908, "Leira"),
	T(12909, "Uenuku"),
	T(12910, "Tangaloa"),
	T(12911, "SpaceTuna"),
	T(12912, "Thassa"),
	T(12913, "Erebos"),
	T(12914, "Thaddeus"),
	T(12915, "Lucidonius"),
	T(12916, "Bertha"),
	T(12917, "Pontus"),
	T(12918, "McAsteroidface"),
	T(12919, "Purphoros"),
	T(12920, "Akira"),
	T(12921, "Sprouts"),
	T(12922, "Dust2"),
	T(12923, "Dansimmons"),
	T(12924, "Seldon"),
	T(12925, "Crichton"),
	T(12926, "Sargon"),
	T(12927, "Chimera"),
	T(12928, "Hedoran"),
	T(12929, "Palua"),
	T(12930, "Dottie"),
	T(12931, "Chicxulub"),
	T(12932, "Gargantua"),
	T(12933, "Bousier"),
	T(12934, "Basaguel"),
	T(12935, "Maulija"),
	T(12936, "Woantoma"),
	T(12937, "Sylmacaink"),
	T(12938, "Slanasco"),
	T(12939, "Makei"),
	T(12940, "Ello"),
	T(12941, "Cixin"),
	T(12942, "Olnus"),
	T(12943, "Skerrit"),
	T(12944, "Anguirus"),
	T(12945, "Gobul"),
	T(12946, "Aurelion"),
	T(12947, "Behemoth"),
	T(12948, "Astorius"),
	T(12949, "Archeon"),
	T(12950, "Nork"),
	T(12951, "Steen"),
	T(12952, "Strid"),
	T(12953, "Douglasjay"),
	T(12954, "Macgyver"),
	T(12955, "Bacigalupi"),
	T(12956, "Okorafor"),
	T(12957, "Nebuchadnezzar"),
	T(12958, "Narkath"),
	T(12959, "Lxyn"),
	T(12960, "Bequin"),
	T(12961, "Tsovinar"),
	T(12518, "Kayra"),
	T(12962, "Tuisto"),
	T(12963, "Trebaruna"),
	T(12964, "Dzahui"),
	T(12965, "Pombero"),
	T(12966, "Kuu"),
	T(12967, "Barastyr"),
	T(12968, "Marduk"),
	T(12969, "Tejaji"),
	T(12970, "Msoura"),
	T(12971, "Amadioha"),
	T(12972, "Hyang"),
	T(12973, "Gadao"),
	T(12974, "Ebisu"),
	T(12975, "Ehecatl"),
	T(12976, "Geshtinanna"),
	T(12977, "Ohrmazd"),
	T(12978, "Stribog"),
	T(12979, "Achuhucanac"),
	T(12980, "Perendi"),
	T(12981, "Nuada"),
	T(12982, "Eostre"),
	T(12983, "Saranyu"),
	T(12984, "Paimbar"),
	T(12985, "Horagalles"),
	T(12986, "Ziweidadi"),
	T(12987, "Hwanung"),
	T(12988, "Torngarsuk"),
	T(12989, "Meztli"),
	T(12990, "Shango"),
}

local AsteroidUniqueChance = 30 -- percent
local AsteroidUniqueNames = {
	T(12991, "Eureka"),
	T(12992, "Lick"),
	T(12993, "Ninkasi"),
	T(12994, "Lucianotesi"),
	T(12995, "Huitzilopochtli"),
	T(12996, "Geographos"),
	T(12997, "Cerberus"),
	T(12998, "Bacchus"),
	T(12999, "Orpheus"),
	T(13000, "Khufu"),
	T(13001, "Cruithne"),
	T(13002, "Asclepius"),
	T(13003, "Castalia"),
	T(13004, "Minos"),
	T(13005, "Tomaiyowit"),
	T(13006, "Icarus"),
	T(13007, "Toro"),
	T(13008, "Beowulf"),
	T(13009, "Epona"),
	T(13010, "Orthos"),
	T(13011, "Camillo"),
	T(13012, "Syrinx"),
	T(13013, "Eger"),
	T(13014, "Ubasti"),
	T(1540, "Talos"),
	T(13015, "Jason"),
	T(13016, "Cadmus"),
	T(13017, "Itokawa"),
	T(13018, "Heracles"),
	T(13019, "Poseidon"),
	T(13020, "Pan"),
	T(13021, "Nereus"),
	T(13022, "Morpheus"),
	T(13023, "Hanoi"),
	T(13024, "Trajanus"),
	T(13025, "Baghdad"),
	T(13026, "Vitormeen"),
	T(13027, "Migliorini"),
	T(13028, "Schwob"),
	T(13029, "Renzia"),
	T(13030, "Schorria"),
	T(13031, "Zomba"),
	T(13032, "Ahau"),
	T(13033, "Golevka"),
	T(13034, "Ingeborg"),
	T(13035, "Trogrlic"),
	T(13036, "Nemo"),
	T(13037, "MacCready"),
	T(13038, "Carlwirtz"),
	T(13039, "Berkhey"),
	T(1525, "Nyx"),
	T(13040, "Eros"),
	T(13041, "Ul"),
	T(13042, "Krok"),
	T(13043, "Yuliya"),
	T(13044, "Mjolnir"),
	T(2310, "Eric"),
}


local AsteroidNameSolGenerationBoundary = 5

GameVar("g_AsteroidUniqueNames", AsteroidUniqueNames)
GameVar("g_AsteroidPartA", 0)
GameVar("g_AsteroidPartB", 0)
GameVar("g_AsteroidPartC", 0)


local function IncreaseAsteroidLetter(index, increment)
	local start = string.byte('A')
	local ijOffset = string.byte('I') - start
	local max = string.byte('Z') - start

	index = increment
	if index == ijOffset or index == ijOffset + 1 then
		index = index + 2
	elseif index > max then
		index = index - max
	end
	return index
end

local function GetAsteroidLetter(index)
	local start = string.byte('A')
	return string.char(start + index)
end

function OnMsg.NewDay(day)
	local new_generation = (day % AsteroidNameSolGenerationBoundary) == 0
	if new_generation then
		g_AsteroidPartA = IncreaseAsteroidLetter(g_AsteroidPartA, 1)
		g_AsteroidPartB = 0
		g_AsteroidPartC = 0
	end
end

function GenerateAsteroidName()
	local unique = Random(0, 100)
	local use_unique = #g_AsteroidUniqueNames > 0 and unique < AsteroidUniqueChance

	g_AsteroidPartB = IncreaseAsteroidLetter(g_AsteroidPartB, Random(1, 15))
	g_AsteroidPartC = g_AsteroidPartC + Random(1, 15)

	if use_unique then
		local asteroidName, index = table.rand(g_AsteroidUniqueNames)
		table.remove(g_AsteroidUniqueNames, index)
		return asteroidName
	else
		local asteroidName = table.rand(AsteroidReusableNames)
		local a = GetAsteroidLetter(g_AsteroidPartA)
		local b = GetAsteroidLetter(g_AsteroidPartB)
		local c = g_AsteroidPartC

		local asteroidFullname = T{13045, "<name> <a><b><c>",
			name = asteroidName,
			a = Untranslated(a),
			b = Untranslated(b),
			c = c
		}
		return asteroidFullname
	end
end
