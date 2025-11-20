local limit_values = {60, 95, 140, 256}
function CalcValueInQuarters(value)
	for i = 1, 4 do
		if value <= limit_values[i] then
			return i
		end
	end
end

local border_texture = "Prefab_Violet"
local max_prefab_styles = 2

local altitude_dark_threshold = 120
local altitude_slate_threshold = 40
local altitude_decor_threshold = 150

local decor_above_threshold = 10
local decor_bellow_threshold = 25
local preset_suffix = {"_VeryLow", "_Low", "_High", "_VeryHigh"}

local function IsInRange(value, range)
	return value >= range.from and value <= range.to
end

function GetDefaultGameRules(creative_rules)
	local default_gamerules = {}

	if creative_rules then
		default_gamerules = {
			EasyResearch = true,
			FastRockets = true,
			FastScan = true,
			FreeConstruction = true,
			EasyMaintenance = true,
			IronColonists = true,
			MoreApplicants = true,
			RichCoffers = true,
		}
	end

	return default_gamerules
end

function GetRandomMapName(location, latitude, longitude, altitude, seed)
	local maps = {}
	local exclusive_mode = false
	for map, data in pairs(MapData) do
		if data.IsRandomMap and not data.map_location_exclude then
			local locations = data.map_location or empty_table
			local location_match = table.find(locations, location)
			if (#locations == 0 or location_match) and (not exclusive_mode or data.map_location_exclusive) then
				if IsInRange(altitude, data.map_altitude) and IsInRange(latitude, data.map_latitude) and IsInRange(longitude, data.map_longitude) then
					if data.map_location_exclusive and not exclusive_mode then
						maps = {}
						exclusive_mode = true
					end	
					maps[#maps + 1] = map
				end
			end
		end
	end
	if #maps == 0 then
		print("No matching blank map found for altitude", altitude, "and location", location)
		for map, data in pairs(MapData) do
			if data.IsRandomMap then
				maps[#maps + 1] = map
			end
		end
	end
	table.sort(maps)

	local idx, value = seed
	local function trand(tbl, weight)
		if weight then
			value, idx, seed = table.weighted_rand(tbl, weight, seed)
		else
			value, idx, seed = table.rand(tbl, seed)
		end
		return value
	end

	return trand(maps, function(map) return MapData[map].weight end)
end

function SavegameFixups.CurrentMapParamsSeed()
	g_CurrentMapParams.Seed = g_CurrentMapParams.Seed or g_CurrentMapParams.seed
	g_CurrentMapParams.seed = nil
end

function GetCurrentRandomMapName()
	local location = g_CurrentMapParams.Locales
	local latitude = g_CurrentMapParams.latitude
	local longitude = g_CurrentMapParams.longitude
	local altitude = OverlayAltitudeValue(g_CurrentMapParams.Altitude) -- [0, 255]
	local seed = g_CurrentMapParams.Seed
	return g_CurrentMapParams.map ~= "" and g_CurrentMapParams.map or GetRandomMapName(location, latitude, longitude, altitude, seed)
end

function GetRandomMapGenMarsTextureSetup(gen, map, altitude, seed)
	local texture_setup = {MapPrefabEntry:new({Texture = border_texture, Border = true})}

	local mars_surface_styles = { "Dark", "Light", "Red", "Slate" }
	local prefab_styles = table.icopy(mars_surface_styles)
	local map_type_info = table.copy(MapData[map].type_info)
	map_type_info[border_texture] = nil

	local choosen_styles = {}
	local function add_style(texture, style)
		texture_setup[#texture_setup + 1] = MapPrefabEntry:new({Texture = texture, Type = style})
		if choosen_styles[style] then
			return
		end
		choosen_styles[style] = true
		choosen_styles[#choosen_styles + 1] = style
		if prefab_styles == mars_surface_styles then
			return
		end
		table.remove_value(prefab_styles, style)
		if #prefab_styles == 0 then
			prefab_styles = mars_surface_styles
		end
	end
	
	local max_perc_style
	if altitude > altitude_dark_threshold then
		max_perc_style = "Dark"
	elseif altitude < altitude_slate_threshold then
		max_perc_style = "Slate"
	end
	
	if max_perc_style then
		local max_perc_texture
		for texture, perc in sorted_pairs(map_type_info) do
			max_perc_texture = max_perc_texture or texture
			if map_type_info[max_perc_texture] < perc then
				max_perc_texture = texture
			end
		end
		if max_perc_texture then
			map_type_info[max_perc_texture] = nil
			add_style(max_perc_texture, max_perc_style)
		end
	end
	
	for texture, perc in sorted_pairs(map_type_info) do
		if perc == 0 then
			print("once", "Texture", texture, "hole detected on", map)
		else
			local styles = #choosen_styles < max_prefab_styles and prefab_styles or choosen_styles
			add_style(texture, table.rand(styles, seed))
		end
	end

	return texture_setup
end

function FillRandomMapGen(gen, map, params)
	params = params or g_CurrentMapParams
	local location = params.Locales
	-- NOTE: Asteroid/Undergound seems to not use it
	local altitude = OverlayAltitudeValue(params.Altitude or 0) -- [0, 255]
	local seed = params.Seed
	
	local map_data = MapData[map]
	if map_data.map_randomizeseed == true then
		seed = AsyncRand()
	end

	gen.Seed = seed
	gen.BlankMap = map
	-- NOTE: this seems hardcoded via the tresholds(and the RMG preset ignored)
	gen.DecorationRatio = altitude > altitude_decor_threshold and decor_above_threshold or decor_bellow_threshold
	
	if const.PrefabVersionOverride then
		gen.PrefabVersion = const.PrefabVersionOverride
	end
	
	if gen.TAltitudeStyle then
		gen.texture_setup = GetRandomMapGenMarsTextureSetup(gen, map, altitude, seed)
	end
	
	local anomaly_bonus = GetMissionAnomalyBonus()
	for anom_type, bonus in pairs(anomaly_bonus) do
		gen["BonusCount" .. anom_type] = bonus
	end
	
	local ResourceThreatOverlays = LandingSiteObject:GetProperties()
	for k, t in ipairs(ResourceThreatOverlays) do
		if t.resource and params[t.id] then
			local resPreset = gen["ResPreset_" .. t.id] or ""
			if string.len(resPreset) == 0 then
				gen["ResPreset_" .. t.id] = t.id .. preset_suffix[CalcValueInQuarters(params[t.id])]
			end
		end
		if t.threat then
			local strength = CalcValueInQuarters(params[t.id] or 0)
			local name = "MapSettings_" .. t.id
			if NoThreats(t.id) then 
				gen[name] = "disabled" 
			else	
				local data
				local t_id = t.id
				if MaxThreat(t_id) then 
					data = Presets.MapSettings[t_id][t_id.."_GameRule"]
				else
					local items = table.ifilter(Presets.MapSettings[t_id], function(_, data)
						return data.strength == strength and data.use_in_gen
					end)
					data = table.rand(items, seed)
				end
				gen[name] = data and data.id
			end
		end
	end
	
	local cold_degree = CalcValueInQuarters(params.ColdWave or 0)
	local cold_area_chances = {10, 40, 70, 100}
	local cold_area_sizes = {range(256*guim, 512*guim), range(256*guim, 512*guim), range(512*guim, 768*guim), range(768*guim, 1024*guim)}
	gen.ColdAreaChance = cold_area_chances[cold_degree]
	gen.ColdAreaSize = cold_area_sizes[cold_degree]
	return map
end

function FillRandomMapProps(gen, params)
	params = params or g_CurrentMapParams
	local location = params.Locales
	local latitude = params.latitude
	local longitude = params.longitude
	local altitude = OverlayAltitudeValue(params.Altitude) -- [0, 255]
	local seed = params.Seed
	local map = params.map ~= "" and params.map or GetRandomMapName(location, latitude, longitude, altitude, seed)
	if gen then
		FillRandomMapGen(gen, map, params)
	end
	return map
end

function MaxThreat(id)
	return (IsGameRuleActive("WinterIsComing") and id == "ColdWave")
			or (IsGameRuleActive("Armageddon") and id == "Meteor")
			or (IsGameRuleActive("DustInTheWind") and id == "DustStorm")
			or (IsGameRuleActive("Twister") and id == "DustDevils")
end

function NoThreats(id)
	return IsGameRuleActive("NoDisasters") and (id == "ColdWave" or id == "Meteor" or id == "DustStorm" or id == "DustDevils")
end

local function GenRndMap(map_name, preset_name, params)
	local preset = RandomMapPresets[preset_name]
	assert(preset, print_format("Cannot find preset", preset_name))
	local props = GetModifiedProperties(preset)

	local gen = RandomMapGenerator:new()
	gen:SetProperties(props)
	FillRandomMapGen(gen, map_name)
	if params then
		gen.Seed = params.Seed or gen.Seed
	end
	gen:Generate(params)
end

function GenerateRandomMap(map_name, preset_name, params)
	GenRndMap(map_name, preset_name, params)
	if GenerateNextMap then
		local gen_next = GenerateNextMap
		GenerateNextMap = false
		GenRndMap(gen_next.map_name, gen_next.map_preset, gen_next)
	end
	Msg("GenerateRandomMapsFinishing", params)
	Msg("GenerateRandomMapsFinished", params)
end

function GenerateCurrentRandomMap()
	-- in order to avoid creating another RandomMapPreset data instance
	local map = GetCurrentRandomMapName()
	local randomMapPresetName = MapData[map].RandomMapPreset or "MAIN"
	if IsGameRuleActive("RoughTerrain") and MapData[map].Environment == "Surface" then
		randomMapPresetName = "RoughTerrain"
	end
	GenerateRandomMap(map, randomMapPresetName)
end

function QuitGame(parent)
	CreateRealTimeThread(function(parent)
		if WaitMarsQuestion(parent, T(4167, "Return to Earth?"), T(8718, "Please don't go. The drones need you. They look up to you.<newline><newline>Are you sure you want to exit the game?"), T(1138, "Yes"), T(1139, "No"), "UI/Messages/space.tga") == "ok" then
			quit()
		end
	end, parent)
end

function RestartMap(host)
	LoadingScreenOpen("idLoadingScreen", "restart map")
	if host then
		host:Close()
	end
	TelemetryRestartSession()
	g_SessionSeed = g_InitialSessionSeed
	local test_map_idx = table.findfirst(Maps, function(_, map) return map.mapdata.InternalTesting end)
	if g_Tutorial then
		CreateRealTimeThread(StartTutorial, g_Tutorial.Map)
	elseif test_map_idx then
		local map_name = Maps[test_map_idx].mapdata.id
		DoneGame()
		CheatChangeMap(map_name)
	else
		if g_InitialRocketCargo then
			g_RocketCargo = g_InitialRocketCargo
			g_CargoCost = g_InitialCargoCost
			g_CargoWeight = g_InitialCargoWeight
		end
		DoneGame()
		GenerateCurrentRandomMap()
	end
	LoadingScreenClose("idLoadingScreen", "restart map")
end

function PGMenuCenterButtonsOnShortcut(self, shortcut, source, ...)
	if shortcut == "DPadLeft" or shortcut == "LeftThumbLeft" then
	local focus = self.desktop:GetKeyboardFocus()
	if focus:IsWithin(self) and focus:GetFocusOrder():x() == 1 then
		self:GetRelativeFocus(point(#self,0), "exact"):SetFocus(true)
		return "break"
	end
	elseif shortcut == "DPadRight" or shortcut == "LeftThumbRight" then
		local focus = self.desktop:GetKeyboardFocus()
		if focus:IsWithin(self) and focus:GetFocusOrder():x() == #self then
			self:GetRelativeFocus(point(1,0), "exact"):SetFocus(true)
			return "break"
		end
	end
	return XWindow.OnShortcut(self, shortcut, source)
end

function PGMenuCenterButtonsOpen(self, ...)
	XWindow.Open(self, ...)
	self:PlayAnim("open")
end

function PGMenuCenterButtonsPlayAnim(self, open)
	local open = open == "open"
	local ease_in_duration = 100
	local delay = 70
	local start_time = GetPreciseTicks() + delay
	for _, btn in ipairs(self) do
		btn:AddInterpolation{
			id = "move_up",
			type = const.intRect,
			originalRect = Offset(box1000, 10, -35),
			targetRect = box1000,
			start = start_time,
			duration = ease_in_duration,
			flags = open and const.intfInverse or nil,
			easing = "Cubic in",
			autoremove = true,
		}
		btn:AddInterpolation{
			id = "appear",
			type = const.intAlpha,
			startValue = 0,
			endValue = 255,
			start = start_time,
			duration = ease_in_duration,
			autoremove = not not open,
			flags = not open and const.intfInverse or nil,
		}
		start_time = start_time + delay
	end
	local total_time = #self * delay
	local suppress_input = XSuppressInputLayer:new({ SuppressTime = total_time }, self)
	suppress_input:Open()
	return total_time
end

function OnMsg.SavegameDeleted()
	local pre_game_menu_ctx = GetDialogContext(GetPreGameMainMenu())
	if pre_game_menu_ctx then
		pre_game_menu_ctx.savegame_count = Max(0, pre_game_menu_ctx.savegame_count - 1)
	end
end

function GetGameSpecificMarkdownProps()
	return { 
		TextColor = const.GameColorA, 
		BoldColor = const.GameColorC, 
		ItalicColor = const.GameColorC, 
		HyperlinkColor = RGB(73, 179, 255), 
		HeadingFont1 = "InfopanelWarningR", 
		HeadingFont2 = "InfopanelWarningR", 
		HeadingFont3 = "InfopanelWarningR",  
		HeadingFont4 = "InfopanelWarningR" 
	}
end