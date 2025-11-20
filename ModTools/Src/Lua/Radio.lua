AppendClass.RadioStationPreset = {
	properties = {
		{ id = "Mode", editor = false, },
		{ id = "play", name = "Play", editor = "func", default = empty_func, params = "self", }
	}
}

function RadioStationPreset:Play()
	if CurrentMap and CurrentMap.mapdata.GameLogic and not GeneratingMap then
		SetMusicPlaylist("")
		Music.Playlist = "Radio"
		MusicPlayTrack(false, true)
		ObjModified(Music)
		local play_func = self.play ~= empty_func and self.play or RadioStationDefaultPlay
		play_func(self)
	end
end

function PlayTrack(track_list, index, silence)
	local track = track_list[index]
	index = 1 + index % Max(#track_list, 1)
	if track then
		if type(track) == "table" then
			track = track[1 + AsyncRand(#table)]
		end
		Music:PlayTrack({ path = track })
		WaitMsg("MusicTrackEnded", 30*60*1000)
		Sleep(silence)
	end
	return index
end

function PlayTracks(count, track_list, index, silence)
	for i = 1, count do
		index = PlayTrack(track_list, index, silence)
	end
	return index
end

function GetSortedSoundFiles(folder)
	local blurbs = {}
	local talks = {}
	local commercials = {}
	local music = {}
	-- list
	local err, files = AsyncListFiles(folder, "*")
	table.sort(files)
	local max_blurb, max_talk = 0, 0
	for _, file in ipairs(files) do
		file = file:match("^(.+)%.[^%.]*$") or ""
		local index, variant = file:match("_(%d+)_(%d+)")
		if variant then
			variant = tonumber(variant)
			index = tonumber(index)
			if file:find("_Blurb_", 1, true) then
				max_blurb = Max(max_blurb, index)
				blurbs[index] = blurbs[index] or {}
				blurbs[index][variant] = file
			elseif file:find("_Talks_", 1, true) then
				max_talk = Max(max_talk, index)
				talks[index] = talks[index] or {}
				talks[index][variant] = file
			end
			file = ""
		else
			if file:find("_Commercials_", 1, true) then
				commercials[#commercials + 1] = file
			else
				music[#music + 1] = file
			end
		end
	end
	-- compact
	for i = 1, max_blurb do
		if not blurbs[i] then table.remove(blurbs, i) end
	end
	for i = 1, max_talk do
		if not talks[i] then table.remove(talks, i) end
	end
	-- shuffle
	table.shuffle(music)
	table.shuffle(commercials)
	table.shuffle(talks)
	
	return blurbs, talks, commercials, music
end

function GetRadioStations()
	local radio_stations = RadioStationPresets or empty_table
	local stations_list = {}
	for _, radio in pairs(radio_stations) do
		if radio.id ~= "SurvivingMars" and radio.id ~= "NoRadio" then
			stations_list[#stations_list + 1] = radio
		end
	end
	TSort(stations_list, "display_name")
	return table.iappend({
		radio_stations.NoRadio,
		radio_stations.SurvivingMars,
	}, stations_list)
end

DefaultEngineOptions.default_options.RadioStation = "SurvivingMars"

function OnMsg.ClassesBuilt()
	CreateRealTimeThread( function()
		Playlists.MainTheme = {{ path = "Music/MainTheme", frequency = 100 }, SilenceDuration = 5000 }
	end)
end

function OnMsg.ClassesGenerate(classdefs)
	table.find_value(classdefs.OptionsObject.properties, "id", "RadioStation").no_edit = true
end

---- Marsvision

function RadioStationMarsvisionPlay(station)
	local blurbs = {}
	local talks = {}
	local commercials = {}
	local music = {}
	-- list
	local err, files = AsyncListFiles(station.Folder, "*")
	table.sort(files)
	local max_blurb, max_talk = 0, 0
	for _, file in ipairs(files) do
		file = file:match("^(.+)%.[^%.]*$") or ""
		local index, variant = file:match("_(%d+)_(%d+)")
		if variant then
			variant = tonumber(variant)
			index = tonumber(index)
			if file:find("_Blurb_", 1, true) then
				max_blurb = Max(max_blurb, index)
				blurbs[index] = blurbs[index] or {}
				blurbs[index][variant] = file
			end
			file = ""
		else
			if file:find("_Talks_", 1, true) then
				talks[#talks + 1] = file
			else
				music[#music + 1] = file
			end
		end
	end
	-- compact
	for i = 1, max_blurb do
		if not blurbs[i] then table.remove(blurbs, i) end
	end
	for i = 1, max_talk do
		if not talks[i] then table.remove(talks, i) end
	end
	-- shuffle
	local seed = AsyncRand()
	table.shuffle(music, seed)
	table.shuffle(talks, seed)

	PlayFX("RadioStationStarting")

	local blurb_index = 1
	local music_index = 1
	while true do
		blurb_index = PlayTrack(blurbs, blurb_index, 1000)
		music_index = PlayTracks(1 + AsyncRand(3), music, music_index, station.SilenceDuration * 1000)
		
		PlayTrack(talks, music_index, 1000)
		music_index = PlayTrack(music, music_index, station.SilenceDuration * 1000)
		
		music_index = PlayTracks(1 + AsyncRand(3), music, music_index, station.SilenceDuration * 1000)
		
		PlayTrack(talks, music_index, 1000)
		music_index = PlayTrack(music, music_index, station.SilenceDuration * 1000)
		
		music_index = PlayTracks(2 + AsyncRand(3), music, music_index, station.SilenceDuration * 1000)
		
		PlayTrack(talks, music_index, 1000)
		music_index = PlayTrack(music, music_index, station.SilenceDuration * 1000)
		
		music_index = PlayTracks(1 + AsyncRand(2), music, music_index, station.SilenceDuration * 1000)
		Sleep(1000)
	end
end


------ Picard

GameVar("FirstPlayedTrack", {})
ForcePlaySpecificTrack = false

local function GetMapSpecificTrack(tracks)
	local environment = CurrentMap.mapdata.Environment
	for index, track in ipairs(tracks) do
		if track:find(environment) then
			return index
		end
	end
	return 1
end

local function PlayMusicTracks(count, track_list, index, silence, map_tracks)
	for i = 1, count do
		local should_play_specific_track = ActiveRadioStation ~= "NoRadio" and CurrentMap ~= MainMap
		if should_play_specific_track and (ForcePlaySpecificTrack or AsyncRand(2) == 1) then
			ForcePlaySpecificTrack = false
			PlayTrack(map_tracks, GetMapSpecificTrack(map_tracks), silence)
		else
			index = PlayTrack(track_list, index, silence)
		end
	end
	return index
end

function RadioStationDefaultPlay(station)
	PlayFX("RadioStationStarting")
	local blurbs, talks, commercials, music = GetSortedSoundFiles(station.Folder)
	-- Get the picard tracks
	local _, _, _, music_picard = GetSortedSoundFiles("Music/Picard")
	
	local blurb_index = 1
	local commercial_index = 1
	local talk_index = 1
	local music_index = 1
	
	while true do
		music_index = PlayMusicTracks(1 + AsyncRand(3), music, music_index, station.SilenceDuration * 1000, music_picard)
		blurb_index = PlayTrack(blurbs, blurb_index, 500)
		commercial_index = PlayTracks(AsyncRand(3), commercials, commercial_index, 500)
		music_index = PlayMusicTracks(1 + AsyncRand(2), music, music_index, station.SilenceDuration * 1000, music_picard)
		talk_index = PlayTrack(talks, talk_index, 500)
		music_index = PlayMusicTracks(2 + AsyncRand(1), music, music_index, station.SilenceDuration * 1000, music_picard)
		blurb_index = PlayTrack(blurbs, blurb_index, 500)
		commercial_index = PlayTracks(AsyncRand(3), commercials, commercial_index, 500)
		Sleep(1000)
	end
end

function OnMsg.CurrentMapChangeDone(map_slot, map)
	-- Don't trigger during generation or if no radio is active
	if RandomMapGenSchedule or not HasGameLogic(map) then return end
	if ActiveRadioStation == RadioStationPresets.NoRadio then return end
	-- Don't trigger if we've already triggered for this environment
	local environment = map.mapdata.Environment
	if FirstPlayedTrack[environment] then return end
	
	-- Force play track
	ForcePlaySpecificTrack = true
	StartRadioStation(ActiveRadioStation, nil, "force")
	FirstPlayedTrack[environment] = true
end

function OnMsg.MapGenerated(map)
	if not GenerateNextMap then
		-- NOTE: start the Radio after the last map is random generated
		StartRadioStation(GetAccountStorageOptionValue("RadioStation"), nil, "force")
	end
end
