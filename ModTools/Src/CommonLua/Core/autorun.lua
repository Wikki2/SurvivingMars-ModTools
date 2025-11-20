Loading = true

os.setlocale("C") -- Standardize the upper/lower functions

-- no garbage collection during load for better performance
collectgarbage("stop")

if not Platform.asserts then
	set_loadfile_params(false, false)
end

if FirstLoad == nil then
	FirstLoad = true
	ReloadForDlc = false
	LuaRevision = 0
	OrgLuaRevision = 0
	AssetsRevision = 0
	BuildVersion = false
	BuildBranch = false
	EngineStarted = false

	-- Set a metatable to the global table that doesn't allow access of undefined globals
	local meta_G = {
		__toluacode = function (value, indent, pstr)
			if pstr then
				pstr:append(indent, "_G")
				return pstr
			else
				return indent and (indent .. "_G") or "_G"
			end
		end,
	}
	
	if Platform.asserts then
		meta_G.__index = function (table, key)
			if key == "class" then return "" end
			if key == "__ancestors" then return end -- allow testing IsKindOf(_G, "something")
			if key == "__name" then return "_G" end
			assert(false, "Attempt to use an undefined global '" .. tostring(key) .. "'", 1)
		end
		meta_G.__newindex = function (table, key, value)
			if not Loading and PersistableGlobals[key] == nil then
				assert(false, "Attempt to create a new global '" .. tostring(key) .. "'", 1)
			end
			rawset(table, key, value)
		end
	end
	
	setmetatable(_G, meta_G)

	-- _ALERT should not be nil. It's accessed internally from Lua and triggers the '__index' function above
	_ALERT = 0

	-- Package loading
	package.path = "" -- we're not going to search for packages
	-- the first searcher looks for a function in package.preload - this is the only legitimate way to load packages
	package.searchers = { package.searchers[1] }
	-- any used packages must provide a loader function
	-- package.preload["sample"] = function() return dofile("sample.lua", _G) end
	editor = rawget(_G, "editor") or {}
end

PersistableGlobals = {}
pathfind = {}
config = {}
AdditionalSources = false

LibsList = {}
Libs = setmetatable({}, { 	
	__index = LibsList,
	__newindex = function(_, lib, load)
		assert(type(lib) == "string")
		if load then
			LibsList[lib] = load
			table.insert_unique(LibsList, lib)
		else
			LibsList[lib] = nil
			table.remove_entry(LibsList, lib)
		end
	end,
})

function ForEachLib(path, func, ...)
	for _, lib in ipairs(LibsList) do
		local lib_path = path and string.format("CommonLua/Libs/%s/%s", lib, path)
		if not lib_path or io.exists(lib_path) then
			func(lib, lib_path, ...)
		end
	end
end

LoadingBlacklist = {}
if FirstLoad then
	GamepadUIStyle = {
		[1] = "keyboard", 
	}
end

if not Platform.cmdline then
	Platform.developer = not Platform.goldmaster and io.exists("developer.lua") or nil
end

dofile("CommonLua/Core/cthreads.lua")
dofile("CommonLua/Core/lib.lua")             -- Shared library (must be first - contains protected 'dofile')
dofile("CommonLua/Core/types.lua")           -- range, set, table, string
dofile("CommonLua/Core/ToLuaCode.lua")
dofile("CommonLua/Core/config.lua")
if not Platform.cmdline then
	if Platform.ged then
		dofile("CommonLua/Ged/__config.lua")
		dofile("CommonLua/Core/ProceduralMeshShaders.lua")
	else
		dofile("CommonLua/Core/Terrain.lua")
		dofile("CommonLua/Core/Postprocessing.lua")
		dofile("CommonLua/Core/ProceduralMeshShaders.lua")
		dofolder_files("Lua/Config")
	end
	SetBuildRevision(LuaRevision)
	local cmd = GetAppCmdLine() or ""
	if not Platform.goldmaster then
		if Platform.developer then
			dofile("developer.lua")
		end
		local cmdline_map = string.match(cmd, "-map%s+(%S+)")
		if cmdline_map then 
			config.Map = cmdline_map
		else
			if Platform.developer and io.exists("user.lua") then dofile("user.lua") end
			local cmdline_config = string.match(cmd, "-cfg%s+(%S+)")
			if cmdline_config then dofile(cmdline_config) end
		end
		config.RunCmd = string.match(cmd, "-run%s+(%S+)")
		local pattern = "-save%s+\"(.+%" .. config.SaveGameExt .. ")\""
		local cmdline_save = string.match(cmd, pattern)
		if cmdline_save then
			config.Savegame = cmdline_save
		end
	end
	config.ArtTest = string.match(cmd, "-arttest")
	SetEngineVar("", "Platform.developer", Platform.developer or false)
end

OnMsg.Autorun = config.Autorun         -- Allow hook in developer/user.lua

if not FirstLoad then
	if Platform.developer and config.SVNConlictsPreventRun then
		if GetSVNConflictFiles({"svnProject", "svnAssets"}) then
			SystemMessageBox(_InternalTranslate(Untranslated("Error")), _InternalTranslate(Untranslated("This game has files in conflicts. Please resolve!")))
			quit(-1)
			--return
		end
	end
end

SetupVarTable(config, "config.")

if config.Backtrace == nil then
	config.Backtrace = Platform.pc and not Platform.cmdline and not Platform.ged and Platform.developer or false
end

config.DebugLuaLoad = config.DebugLuaLoad or Platform.cmdline and Platform.developer or false

if config.EnableHaerald then
	dofile("CommonLua/Core/luasocket.lua")
	dofile("CommonLua/Core/luadebugger.lua")
	dofile("CommonLua/Core/luaDebuggerOutput.lua")
	if config.DebugLuaLoad then
		StartDebugger()
	end
else
	function bp() end
end

UpdateThreadDebugHook()

dofile("CommonLua/Core/notify.lua")			-- Notify system global function

dofile("CommonLua/Core/math.lua")
dofile("CommonLua/Core/classes.lua")
dofile("CommonLua/Core/grids.lua")
if not Platform.cmdline then
	dofile("CommonLua/Core/map.lua")
	dofile("CommonLua/Core/persist.lua")         -- Lua persist helper functions
	dofile("CommonLua/Core/terminal.lua")        -- Lua callbacks for keyboard/mouse events
	dofile("CommonLua/Core/cameralock.lua")
	dofile("CommonLua/Core/mouse.lua")
end

if Platform.cmdline then
	LuaPackfile = false
	DataPackfile = false
else
	dofile("CommonLua/Core/mount.lua")
end

dofile("CommonLua/Core/localization.lua")
dofile("CommonLua/Core/usertexts.lua")
dofile("CommonLua/Core/ParseCSV.lua")
dofile("CommonLua/Core/asyncop.lua")

LoadConfig("svnProject/config.lua")

local debugMode = config.DebuggerAutoConnect or string.find(GetAppCmdLine() or "", "-debug", 1, true)
config.DebuggerAutoConnect = (not config.EnableHaerald) and debugMode and true

if Platform.cmdline then
	LoadConfig("config.lua")
else
	if Platform.playstation and not Platform.goldmaster then
		local ps_errors = {}
		if Platform.ps4 then
			LoadCSV("/host/%SCE_ORBIS_SDK_DIR%/host_tools/debugging/error_code/error_table.csv", ps_errors)
		elseif Platform.ps5 then
			LoadCSV("/host/%SCE_PROSPERO_SDK_DIR%/host_tools/debugging/error_code/error_table.csv", ps_errors)
		else
			assert(not "Unsupported PlayStation platform!")
		end
		SetPlayStationErrorTable(ps_errors)
	end
	if FirstLoad then
		if not Platform.ged or not Platform.developer then
			LoadTranslationTables()
		end
		if not Platform.ged then
			LoadSoundMetadata("BinAssets/sndmeta.dat")
		end
	end
	InitWindowsImeState()
end
dofile("CommonLua/Core/const.lua")           -- Constants in the 'const' table
if not Platform.cmdline then
dofile("CommonLua/Core/ConstDef.lua")        -- load project/dlc/mod constants in the 'const' table
end
dofile("CommonLua/Core/error.lua")
dofile("CommonLua/Core/locutils.lua")

-- Platform.asserts is set in all debug builds (see C macros DBG_ASSERT_ENABLED).
-- All debug builds have the Dev lib packed (see env.variant_set.debug).
if not Platform.cmdline then
	if Platform.developer then
		Libs.DevToolsPublic = true
	elseif Platform.asserts then
		Libs.DevToolsPublic = io.exists("CommonLua/Libs/DevToolsPublic") 
	end
	if Platform.pc and Platform.debug then
		Libs.DebugAdapter = true
	end
end

if Platform.cmdline then
	if Platform.debug and config.EnableHaerald then
		Libs.DebugAdapter = true
	end
	if GetEngineVar("", "config.RunUnpacked") then
		LuaRevision = GetUnpackedLuaRevision(nil, nil, config.FallbackLuaRevision)
	else
		pdofile("_LuaRevision.lua") -- will read BuildVersion as well
	end
	dofolder("CommonLua/HGL")
	dofile("CommonLua/Classes/Socket.lua")
	dofile("CommonLua/PropertyObject.lua")
	dofile("CommonLua/PropertyObjectContainers.lua")
	dofile("CommonLua/Classes/CommandObject.lua")
	dofile("CommonLua/EventLog.lua")
	dofile("CommonLua/console.lua")
	dofile("CommonLua/Classes/TupleStorage.lua")
	dofile("CommonLua/GedEditedObject.lua")
	dofile("CommonLua/Preset.lua")
	dofile("CommonLua/Reactions.lua")
	dofile("CommonLua/KeyValuePair.lua")
	dofile("CommonLua/Classes/ModItem.lua")
	dofile("CommonLua/TableParentCache.lua")
	dofile("CommonLua/Classes/ClassDefs/ClassDef-Config.generated.lua")
	DefineClass("GedFilter") -- stub a class used as parent in HGTestFilter
	dofile("CommonLua/Classes/ClassDefs/ClassDef-Internal.generated.lua")
else
	dofile("CommonLua/Core/GlobalStorageTables.lua")
	if GetEngineVar("", "config.RunUnpacked") then
		LuaRevision = GetUnpackedLuaRevision(nil, nil, config.FallbackLuaRevision)
	else
		pdofile("_LuaRevision.lua") -- will read BuildVersion as well
	end
	
	if Platform.developer and Platform.pc then
		InitSourceController()
	end
	SetupVarTable(hr, "hr.")
	SetVarTableLock(hr, true)
	dofile("CommonLua/Core/options.lua")
	
	
	dofile("CommonLua/Ged/stubs.lua")
	
	
	if FirstLoad then
--[[	
		local major, minor, build = GetOSVersion()
		if major < config.OSVersionMajorReq or
			(major == config.OSVersionMajorReq and minor < config.OSVersionMinorReq) then
			SystemMessageBox( _InternalTranslate(T{1000484, "Error"}), 
				_InternalTranslate( T{1000485, "This game requires a newer OS version (<major>.<minor>).", major = config.OSVersionMajorReq, minor = config.OSVersionMinorReq} ) )
			quit(-1)
		end
]]	
		Options.Startup()
		Options.FixupEngineOptions()
		
		-- text messages used by the C side
		config.CriticalErrorTitle = _InternalTranslate(T(768699500779, "Critical Error"))
		config.CriticalErrorText  = _InternalTranslate(T(676315741793, "Unspecified error occurred (code %s1). The game will now close."))
		config.VideoDriverError   = _InternalTranslate(T(622236701127, "You need a supported DX11-compatible video card with updated drivers to play this game."))
		config.VideoModeError     = _InternalTranslate(T(838205552015, "Failed to initialize video mode."))

		local err = InitRenderEngine()
		if err then
			local caption = _InternalTranslate(T(634182240966, "Error"))
			if config.GraphicsApi == "d3d11" or config.GraphicsApi == "d3d12" then
				SystemMessageBox( caption, _InternalTranslate( T(224174170996, "You need DirectX 11/12 and a DirectX 11/12-compatible graphics card to run this game.") ) )
			elseif config.GraphicsApi == "opengl" or Platform.linux then
				SystemMessageBox( caption, _InternalTranslate( T(564352332891, "You need an OpenGL 4.5-capable graphics card to run this game.") ) )
			else
				SystemMessageBox( caption, _InternalTranslate( T(595831467700, "Failed to initialize graphics subsystem.") ) )
			end
			quit(-1)
		end
		Options.Startup()
	end

	dofolder_files("CommonLua")
	dofolder("CommonLua/Classes")
	dofolder("CommonLua/Features")
	dofolder("CommonLua/UI")
	dofolder("CommonLua/X")

	if FirstLoad and not Platform.ged then
		CreateRealTimeThread(function()
			LoadingScreenOpen("idLoadingScreen", "autorun")
		end)
	end

	
	dofolder("CommonLua/Ged")
	
	if not Platform.ged then
		dofolder("CommonLua/Editor")
	end
end

if Platform.developer and Platform.cmdline then
	dofile("CommonLua/Libs/DevToolsPrivate/FileSystemChanged.lua")
	dofile("CommonLua/Libs/DevToolsPrivate/dump.lua")
	dofile("CommonLua/Libs/DevToolsPrivate/GenerateDocs.lua")
end

-- load Lib stubs
local files = io.listfiles("CommonLua/Libs/", "__*.lua", "non recursive")
table.sort(files, CmpLower)
for _, file in ipairs(files) do
	local lib = file:sub(18, -5)
	if lib and not Libs[lib] then
		dofile(file)
	end
end

if FirstLoad then
	DebugPrint("\nLibs:", table.concat(LibsList, ", "), "\n\n")
end

-- load Libs
for _, lib in ipairs(LibsList) do
	local lib_path = "CommonLua/Libs/" .. lib
	local lib_file = lib_path .. ".lua"
	local exists
	if io.exists(lib_file) then
		dofile(lib_file)
		exists = true
	end
	if io.exists(lib_path) then
		dofolder(lib_path)
		exists = true
	end
	if not exists then
		assert(exists, string.format("Library %s has no corresponding file or folder", lib))
	end
end

getmetatable(Libs).__newindex = function(_, lib, load)
	assert(not load or Libs[lib], "Cannot load libs after lib load step.")
end

for _, src_folder in ipairs(AdditionalSources) do
	dofolder(src_folder)
end

-- load platform code
local err, platform_folders = AsyncListFiles("CommonLua/Platforms/", "*", "relative,folders")
table.sort(platform_folders)
for _, platform in ipairs(platform_folders) do
	if Platform[platform] then
		dofolder("CommonLua/Platforms/" .. platform)
	end
end

if not Platform.cmdline and not Platform.ged then
	dofolder("Lua")
	DlcsLoadCode()
	ModsLoadCode()

	if FirstLoad then
		CreateRealTimeThread(function()
			if config.DebuggerAutoConnect and config.WaitForDebugger then
				local success = WaitMsg("DebugAdapterInitialized", 2000)
				Sleep(100)
			end
			if Platform.desktop or Platform.ps4 or Platform.xbox then 
				SetAppMouseCursor(const.DefaultMouseCursor)
			end
			local function StartupSequence()
				WaitLoadAccountStorage()
				LoadDlcs()
				ModsLoadLocTables()
				WaitDataChanged()
				XShortcutsSetMode("Game")
			end
			local pgo_train = Platform.pgo_train and GetAppCmdLine():match("-PGOTrain")
			-- Quick start
			if (Platform.developer and (config.Map or (config.Savegame or "") ~= "") and not Platform.xbox) or pgo_train then
				LoadingScreenOpen("idLoadingScreen", "quickstart")
				
				StartupSequence()
				
				local save_as_last = true
				local savegame = config.Savegame or ""
				if savegame == "last" then
					savegame = LocalStorage.last_save or ""
					save_as_last = false
				end
				if savegame ~= "" then
					DebugPrint("Loading last save:", savegame, "\n")
					local err = LoadGame(savegame, { save_as_last = save_as_last })
					if err then
						print("Failed to load", savegame, err)
						OpenPreGameMainMenu()
					end
				else
					local map = config.Map
					local map_variation
					if map == "last" then
						map = LocalStorage.last_map or config.LastMapDefault or ""
						map_variation = LocalStorage.last_map_variation
						if not MapData[map] then
							print("Last map " .. map .. " doesn't exist")
							map = "none"
						end
					end
					if map ~= "" and map ~= "none" then
						ChangeMap(map, { variation = map_variation })
					end
				end
				LoadingScreenClose("idLoadingScreen", "quickstart")
				if config.RunCmd then
					DebugPrint("Executing cmd run:", config.RunCmd)
					dostring(config.RunCmd)
				end
				if pgo_train then
					RunPGOTrain()
				end
			else -- "Official" start on Main menu
				if rawget(_G, "PlayInitialMovies") and not Platform.developer and not Platform.publisher and not const.PlayStationSkipNoticeScreen and not string.match(GetAppCmdLine() or "", "-nointro") then
					PlayInitialMovies()
				end
				if Platform.epic then
					LoadingScreenOpen("idSignInLoadingScreen", "main menu")
					WaitStartEpic()
				end
				
				LoadingScreenOpen("idAutorunLoadingScreen", "main menu")

				if Platform.xbox or Platform.windows_store then
					InitializeXboxState()
					ResetGameSession()
					EstablishActiveXboxUser()
					
					XPlayerInitialized = true
					Msg("XboxUserSignedIn")
					Xbox.InitializeSaves()
					if Platform.xbox then
						EstablishActiveXboxController()
					end
				end
				
				StartupSequence()
				
				if GetModdingConfigValue("StartGameInModEditor") or GetModdingConfigValue("StartGameInModEditorOnce") then
					SetModdingConfigValue("StartGameInModEditorOnce", false)
					if Libs.DevToolsPublic then
						WaitModEditorOpen()
					else
						ModsRestartApp("debug_mode")
					end
				elseif config.Mods and Libs.DevToolsPublic and Platform.steamdeck then
					-- the user has selected the "debug mode for mod creators" launch option on Steam Deck, which we can't turn off
					-- however, the Mod Editor can't be used on SteamDeck, so restart switching to the normal executable
					ModsRestartApp(not "debug mode")
				else
					OpenPreGameMainMenu()
				end
				if config.AllowInvites then
					Msg("StartAcceptingInvites")
				end
				LoadingScreenClose("idAutorunLoadingScreen", "main menu")
			
				if Platform.epic then
					-- close here so that we don't reopen the loading screen
					LoadingScreenClose("idSignInLoadingScreen", "main menu")
				end
				
				if Platform.switch then
					CreateRealTimeThread(function()
						GetActiveSwitchController()
					end)
				end
			end
			
			EngineStarted = true
			Msg("EngineStarted")
			MsgClear("EngineStarted")
		end)
	end
end

function WaitEngineStarted()
	if not EngineStarted then
		WaitMsg("EngineStarted")
	end
end

if not Platform.cmdline and Platform.ged then
	dofolder("Lua/Ged")
end

function OnMsg.Autorun()
	MsgClear("Autorun")
	collectgarbage("restart")
	collectgarbage("setpause", 100)
	Loading = false

	if FirstLoad and config.EnableHaerald then
		if Platform.cmdline or string.find(GetAppCmdLine() or "", "-debug", 1, true) then
			StartDebugger()
		end
	end
	UpdateThreadDebugHook()

	if FirstLoad then
		FirstLoad = false
		Msg("Start")
	end
	MsgClear("Start")
end

if FirstLoad then
if Platform.cmdline then
	if Platform.ios then return true end
	if io.exists("autorun.lua") then dofile("autorun.lua") end
	
	-- Handle command
	local func = CmdLineCommands[arg[1]] or function(arg)
		if arg[1] and io.exists(arg[1]) then
			SetExitCode(tonumber(dofile(arg[1]) or 0))
		else
			CmdLineCommands["help"]{}
		end
	end
	local err = func(arg)
	if err then
		print("Error:", err)
		SetExitCode(1)
	end
else
	DebugPrint("\nPlatform: " .. table.concat(table.keys(Platform, true), ", ") .. "\n\n")

	if not Platform.ged then
		CreateRealTimeThread(function()
			LoadingScreenClose("idLoadingScreen", "autorun")
		end)
	end
end
end