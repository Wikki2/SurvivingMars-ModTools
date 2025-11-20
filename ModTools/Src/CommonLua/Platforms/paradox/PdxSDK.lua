
function PdxShowErrorBox(err)
	return WaitErrorMessage(err, "pdxsdk")
end

DefineClass.PdxSDK = {
	__parents = {"InitDone"},

	initialized = false,
	startedup = false,

	unviewed_legal_documents = false,
	account = false,
	account_details = false,
	profile = false,
	third_party_link_state = false,

	telemetry_event_whitelist = false,
	telemetry_queue = false,

	savegame_sync_queue = false,
	savegame_sync_inprogress = false,
	savegame_filestorage_thread = false,
}

if FirstLoad then
	g_Pdx = false
	--Compatiblity
	g_PopsAttemptingLogin = false
	g_ParadoxAccountLoggedIn = false
	g_ParadoxAccountLinked = false
	g_ParadoxUserId = false
end

g_PdxPlatformsLogos = {
	pdx = "<image 'UI/CommonRemaster/paradox_logo_small.png'> ",
	[Pdx.ModsProviderPSN] = "<image UI/Mods/psn_logo.png 180> ",
	[Pdx.ModsProviderXboxLive] = "<image UI/Mods/xbox_live_logo.png 180> ",
}

if Platform.xbox then
	local pre_xbox_get_mod_details = AsyncPdxGetModDetails
	function AsyncPdxGetModDetails(...)
		local err, mod_details = pre_xbox_get_mod_details(...)
		if not err then
			local author_details = mod_details.AuthorPlatformAccountDetails
			if author_details and author_details.DisplayName == "" and author_details.ID ~= "" then
				assert(author_details.Provider == Pdx.ModsProviderXboxLive)
				local err, gamertag = AsyncXboxGetGamertagFromId(tonumber(author_details.ID))
				author_details.DisplayName = gamertag
			end
		end
		return err, mod_details
	end
end

local pre_blocked_get_mod_details = AsyncPdxGetModDetails
function AsyncPdxGetModDetails(...)
	local err, mod_details = pre_blocked_get_mod_details(...)
	if not err then
		local author_details = mod_details.AuthorPlatformAccountDetails
		if author_details then
			-- Do not use platform details for blocked users.
			local err, platform_provider, blocked_authors = PlatformGetBlocked()
			for blocked_id, blocked_name in pairs(not err and blocked_authors) do
				assert(type(blocked_id) == "string")
				if blocked_id == author_details.ID or blocked_name == author_details.DisplayName then
					mod_details.AuthorPlatformAccountDetails = nil
					break
				end
			end
		end
	end
	return err, mod_details
end

function IsParadoxPlatform()
	return Platform.paradox --(We'll likely ship with PdxSDK on all platforms) and Platform.desktop and not Platform.steam and not Platform.gog and not Platform.windows_store and not Platform.epic
end

function OnMsg.AccountStorageLoaded()
	PdxSDK:GlobalStart()
end

local pdx_print = CreatePrint{
	"PdxSDK",
	format = "printf",
	output = DebugPrint,
}
function PdxSDK:GlobalStart()
	if g_Pdx then
		return
	end
	g_Pdx = PdxSDK:new()
	CreateRealTimeThread(function()
		g_Pdx:InitAsync()
	end)
end

function PdxSDK:DbgUpdateLinkedObjs()
	g_ParadoxAccountLoggedIn = g_Pdx.account and true
	g_ParadoxAccountLinked = g_Pdx.account and g_Pdx.account.LinkState == "BothAccountsAreLinked"
	g_ParadoxUserId =  g_Pdx.account and g_Pdx.account.AccountId or false
end

local LanguageToPDXLang = {
	English = "en",
	Bulgarian = "bg",
	Czech = "cs",
	German = "de",
	Hungarian = "hu",
	Japanese = "ja",
	French = "fr",
	Latam = "es",
	Spanish = "es",
	Turkish = "tr",
	Italian = "it",
	Koreana = "ko",
	Portuguese = "pt",
	Brazilian = "pt",
	Polish = "pl",
	Russian = "ru",
	Schinese = "zh",
	Tchinese = "zh-Hant",
}
if Platform.developer then 
	for _, strcode in pairs(LanguageToPDXLang) do
		assert(pdxLanguage[strcode], "Pdx str code could not be converted to int")
	end
end

function PdxSDK:SetupStartupConfig()
	local hmac_key = GetAccountModPackKey()

	local force_sandbox = Platform.test
	if Platform.playstation then
		local err, auth_code, issuerId = AsyncPlayStationGetAuthCode()
		pdx_print("Failed to get authcode from PlayStation.")
		if not err and issuerId then
			force_sandbox = issuerId ~= 0x100
		end
	end
		

	local gameName
	if force_sandbox then
		gameName = config.PdxSandboxProjectName
		assert(gameName and gameName ~= "", "PdxSandboxProjectName is not configured!")
	else
		gameName = config.PdxProjectName
		assert(gameName and gameName ~= "", "PdxProjectName is not configured!")
	end

	local pdxmods_path = ConvertToOSPath("AppData/")
	pdxmods_path = pdxmods_path .. "PdxMods/"
	
	local languagePdxStrCode = LanguageToPDXLang[GetLanguage()]
	assert(languagePdxStrCode, "Current language not in Pdx lang list")
	local languagePdxIntCode = pdxLanguage[languagePdxStrCode]
	local cfg = {
		NetworkName = false,
		NetworkPlayerId = false,
		GameName = gameName,
		GameVersion = tostring(BuildVersion or LuaRevision),

		SessionToken = false,

		SteamAppId = false,
		Language = languagePdxIntCode or pdxLanguage.en,

		Environment = force_sandbox and "Sandbox" or "Production",

		ModsRootDirectory = pdxmods_path,
		ModsHMACKey = hmac_key,
	}
	if not cfg.GameName or cfg.GameName == "" then
		print("[ERROR] Invalid config.PdxProjectName.")
		cfg.GameName = "pdxonline"
	end
	local sessionToken = string.match(GetAppCmdLine() or "", "--pdx%-launcher%-session%-token%s(%S+)")
	if sessionToken then
		cfg.SessionToken = sessionToken
	end

	if Platform.steam then
		local appId, ticket
		if IsSteamAvailable() then
			cfg.NetworkName = "steam"
			cfg.NetworkPlayerId = tostring(SteamGetUserId64() or 0)
			appId = tostring(SteamGetAppId())
			cfg.SteamAppId = appId
			ticket = SteamGetAuthSessionTicket()
			if ticket then
				ticket = Encode16(ticket):upper()
				cfg.ThirdPartyToken = ticket
			end
		end
	end

	local err = Pdx.Init(cfg)
	if err then
		pdx_print("Failed to init. Error %s", err)
	else
		if Platform.developer or Platform.test then
			pdx_print("Initialized env %s, name %s", cfg.Environment, cfg.GameName)
		end
	end

	-- Debugging related reset functions
	--Pdx.Cache_ClearViewedLegalDocuments()
	--Pdx.SetThirdPartyAutoLoginPromptState("Rejected")
	
	self.initialized = true
	self.telemetry_event_whitelist = {}
	Msg("GatherTelemetryEvents", self.telemetry_event_whitelist)
end

function PdxSDK:__LoggedIn()
	local cached_data = Pdx.Cache_GetData()
	if Platform.developer then
		local err, state = AsyncPdxGetThirdPartyLinkState()
		assert(self.account.LinkState == state)

		assert(Pdx.IsAccountLoggedIn())

		if self.account.AccountId then
			assert(self.account.AccountId == cached_data.AccountId)
		end
	end

	if not self.account.AccountId then
		self.account.AccountId = cached_data.AccountId
	end

	local salt = "GVF235LWMID64DC4DC6508FSQE4823179D7034D99DEE"
	self.account.HashedId = tostring(Encode16(SHA256(self.account.AccountId .. salt))) or false
	
	local err, data = AsyncPdxGetAccountInfo()
	if not err then
		self.account_details = data
	end

	local err, data = AsyncPdxGetProfile(true)
	if not err then
		self.profile = data
	end
end

function PdxSDK:LoginWithThirdParty(skip_prompt)
	local function func0()
		local err, state = AsyncPdxGetThirdPartyLinkState()
		self.third_party_link_state = state
		if state ~= "ThirdPartyAccountHasLink" then
			return
		end
		if not skip_prompt then
			local prompt = Pdx.GetThirdPartyAutoLoginPromptState()
			if prompt == "Rejected" then
				return
			elseif prompt == "NotShown" then
				local res = WaitPDXPromptUserAccountLinkFound()
				if res == "link" then
					Pdx.SetThirdPartyAutoLoginPromptState("Accepted")
				elseif res =="do_not_link" then
					Pdx.SetThirdPartyAutoLoginPromptState("Rejected")
					return
				else
					assert(false, "Unknown switch value")
				end
			elseif prompt == "Accepted" then
			else
				assert(false, "Unknown switch value")
			end
		end
		
		local err = AsyncPdxLoginThirdPartyAccount()
		if err then
			local obj = PDXAccountObjectCreateAndLoad()
			ObjModified(obj)
			PdxShowErrorBox(err)
			return err
		end
		
		self.account = {
			LinkState = "BothAccountsAreLinked",
		}
		self.third_party_link_state = "BothAccountsAreLinked"
		self:__LoggedIn()

		self:DbgUpdateLinkedObjs()
		self:AccountLinkFlow()
		Msg("PdxLogin")
	end
	g_PopsAttemptingLogin = true
	local err, data = func0()
	g_PopsAttemptingLogin = false
	local obj = PDXAccountObjectCreateAndLoad()
	ObjModified(obj)
	return err, data
end

function PdxSDK:InitAsync()
	self:SetupStartupConfig()
	if not IsParadoxPlatform() then
		return
	end
	local startTime = GetPreciseTicks()
	local reason = "PDXSDK_Startup"
	LoadingScreenOpen("idLoadingScreen", reason)
	local err, data = AsyncPdxStartup()
	LoadingScreenClose("idLoadingScreen", reason)
	if data then
		self.unviewed_legal_documents = data.UnviewedLegalDocuments
	end
	if err then
		if err ~= "Unauthorized" then
			pdx_print("Startup autologin failed %s. Took %i", err, GetPreciseTicks() - startTime)
		end
	else
		pdx_print("Started up. Took %i", GetPreciseTicks() - startTime)
	end
	WaitLoadingScreenClose()
	self:ShowUnviewedLegalDocuments()
	self.startedup = true
	Msg("PdxStartedUp", self)
	if err then
		local _, state = AsyncPdxGetThirdPartyLinkState()
		self.third_party_link_state = state
		if err == "Unauthorized" or err == "NoSessionTokenFound" then
			self:LoginWithThirdParty()
		end
		return err
	else
		self.third_party_link_state = data.LinkState
	end
	self.account = data
	self:__LoggedIn()

	self:DbgUpdateLinkedObjs()
	
	if self.account then
		self:AccountLinkFlow()
		Msg("PdxLogin")
	else
		Msg("PdxAutoLoginFailed")
	end
end

function PdxSDK:CanLinkThirdParty()
	if Platform.steam and IsSteamAvailable() then
		return true
	end
	return Platform.xbox or Platform.playstation
end

function PdxSDK:IsThirdPartyLinked()
	if self.account then 
		return self.account.LinkState == "BothAccountsAreLinked"
	end
	if self.third_party_link_state then
		return self.third_party_link_state == "BothAccountsAreLinked" or self.third_party_link_state == "ThirdPartyAccountHasLink"
	end
	return false
end

function PdxSDK:AccountLinkFlow()
	assert(self.account)
	if self:IsThirdPartyLinked() then
		return
	end
	if not self:CanLinkThirdParty() then
		return
	end
	local prompt = Pdx.GetThirdPartyAutoLoginPromptState()
	local skip_auto_connect = AccountStorage.pdx_skip_auto_connect
	if prompt == "Rejected" or skip_auto_connect then
		return
	end
	WaitPDXPromptUserLinkAccounts()
end

function PdxSDK:LogOut()
	local err = AsyncPdxLogoutAccount()
	if err then
		pdx_print("Logout failed %s", err)
		return
	end
	Pdx.SetThirdPartyAutoLoginPromptState("NotShown")
	self.account = false
	self.account_details = false
	self.profile = false

	self:DbgUpdateLinkedObjs()
	Msg("PdxLogout")
end

function PdxSDK:LogIn(user, pass)
	local err, data = AsyncPdxLoginAccount(user, pass)
	if err then
		PdxShowErrorBox(err)
		return err
	end
	self.account = data
	self.unviewed_legal_documents = data.UnviewedLegalDocuments

	self:__LoggedIn()
	self:DbgUpdateLinkedObjs()

	self:ShowUnviewedLegalDocuments()
	Msg("PdxLogin")

	return err
end

function PdxSDK:CreateAccount(data)
	--local err = AsyncPdxCreateAccount("pdx-test-0151@example.com", "123456", "1990-01-01", pdxCountry.BG, false
	local err = AsyncPdxCreateAccount(data.Email, data.Password, data.DateOfBirth, pdxCountry[data.Country], data.MarketingPermission)
	if err then
		PdxShowErrorBox(err)
		return err
	end
end

function PdxSDK:LinkThirdPartyAccount()
	local err = AsyncPdxLinkThirdPartyAccount()
	if not err then
		self.account.LinkState = "BothAccountsAreLinked"
		self.third_party_link_state = "BothAccountsAreLinked"
		self:DbgUpdateLinkedObjs()
	else
		PdxShowErrorBox(err)
	end
	return err
end

function PdxSDK:UnlinkThirdPartyAccount()
	local err = AsyncPdxUnlinkThirdPartyAccount()
	if not err then
		self.account.LinkState = false
		self.third_party_link_state = false
		self:DbgUpdateLinkedObjs()
	else
		PdxShowErrorBox(err)
	end
	return err
end

GetGameSpecificMarkdownProps = empty_func

local function WaitLegalDecisionPopup(document, ok_text, cancel_text)
	local params
	local title
	if document.Type == "privacy" then
		title = T(371532798309, "Legal Agreements")
	elseif document.Type == "notice" then
		title = T(435214178973, "Important Notice")
	elseif document.Type == "eula" then
		title = T(435214178973, "Important Notice")
	elseif document.Type == "playstation" then
		title = T(435214178973, "Important Notice")
	end

	if title then
		local markdown_props = GetGameSpecificMarkdownProps()
		local markdown = ParseMarkdown(document.Text, markdown_props)
		local fixed_markdown = ReplaceNonStandardCharacters(markdown)
		local res = WaitDialog("EULADialog", terminal.dekstop, {Title = title, Text = Untranslated(fixed_markdown), ok_text = ok_text, cancel_text = cancel_text})
		if res ~= "accept" then
			WaitLegalDecisionPopup(document, ok_text, cancel_text)
		end
	end
end

local PDX_Documents = {
	--["notice"] = 1, --leave the commented ones for completeness
	["privacy"] = 2,
	--["terms-of-use"] = 3,
	["eula"] = 4,
	["playstation"] = 5,
}

function PdxSDK:ShowUnviewedLegalDocuments()
	if Platform.developer then
		return
	end
	local documents = {}
	if Platform.playstation and not AccountStorage.ViewedPSNUsageConsentPDXLegalDocument then
		local err, info = AsyncPdxGetCustomLegalDocument("PSN-usage-consent", "playstation", false)
		if not err then
			table.insert(documents, info)
		end
	end
	for _, doc in ipairs(self.unviewed_legal_documents) do
		local err, info = AsyncPdxGetLegalDocument(doc, false)
		if not err then
			table.insert(documents, info)
		end
	end

	table.sort(documents, function(a,b)
		if a.Type ~= b.Type then
			return (PDX_Documents[a.Type] or 1000) < (PDX_Documents[b.Type] or 1000)
		else
			return a.Title < b.Title
		end
	end)

	for _, doc_info in ipairs(documents) do
		if doc_info.Title == "PSN-usage-consent" then
			WaitLegalDecisionPopup(doc_info, T(874183600704, "I consent"))
			AccountStorage.ViewedPSNUsageConsentPDXLegalDocument = true
			SaveAccountStorage()
		else
			WaitLegalDecisionPopup(doc_info)
			local err = AsyncPdxSetLegalDocumentAsViewed(doc_info.Title)
			if err then
				pdx_print("Failed to set legal document as viewed %s", err)
			else
				table.remove_value(self.unviewed_legal_documents, doc_info.Title)
			end
		end
	end
end

function PdxSDK:WaitOpenLegalUrl(doc_type, fallback_url)
	OpenUrl(fallback_url)
end

------------------- Telemetry --------------------

function PdxSDK:SendQueuedTelemetry()
	if not self.telemetry_queue then
		return
	end
	while #self.telemetry_queue > 0 do
		local event = self.telemetry_queue[1]
		local data = self.telemetry_queue[2]
		table.remove(self.telemetry_queue, 1)
		table.remove(self.telemetry_queue, 1)
		self:SendTelemetry(event, data, "send_now")
	end
	self.telemetry_queue = false
end

function OnMsg.PdxStartedUp(self)
	--Telemetry thread
	CreateRealTimeThread(function()
		while g_Pdx do
			if g_Pdx.startedup then
				g_Pdx:SendQueuedTelemetry()
			end
			Sleep(500)
		end
	end)
end

function PdxSDK:SendTelemetry(event, data, enqueue_mode)
	if enqueue_mode ~= "send_now" then
		self.telemetry_queue = self.telemetry_queue or {}
		table.insert(self.telemetry_queue, event)
		table.insert(self.telemetry_queue, data)
		return
	end
	assert(self.startedup, "PdxSDK has not finished the startup flow. Event is likely to be dropped.")
	
	if not Platform.developer and next(self.unviewed_legal_documents or empty_table) then
		assert(false, "PdxSDK has not shown all legal documents. Event is likely to be dropped.")
	end

	if not (self.telemetry_event_whitelist or empty_table)[event] then
		assert(false, "Telemetry event not whitelisted. Event is likely to be dropped.\nEvent: " .. tostring(event))
	end

	local err, json = LuaToJSON(data or empty_table)
	if err then
		return err
	end

	if Platform.developer and false then
		pdx_print("Sent telemetry event %s: %s", event, tostring(json))
	end

	local use_pdx_queue = true
	if use_pdx_queue then 
		Pdx.QueueAndSendTelemetry({
			[event] = json
		})
	else
		local err = AsyncPdxSendTelemetry({
			[event] = json
		})
		if err then
			pdx_print("once", "Failed to send telemetry event %s: %s", event, err)
		end
	end
end

function PdxSDK:SendTelemetryLegacy(event, data, enqueue)
	local converted_data = false
	if data and next(data) then
		converted_data = {}
		for i = 1, #data, 2 do
			converted_data[data[i]] = data[i + 1]
		end
		converted_data.__json_keys = data.__json_keys or nil
	end
	return self:SendTelemetry(event, converted_data, enqueue)
end

function OnMsg.DlcsLoaded()
	local dlcs_loaded = GetAvailableDlcList()
	if #dlcs_loaded == 0 then
		return
	end
	
	local dlcs_data = {__json_keys = {"dlcs", "variant"}}
	dlcs_data.variant = "A"
	dlcs_data.dlcs = {}
	for _, dlc_name in ipairs(dlcs_loaded) do
		local dlc_def = table.find_value(DlcDefinitions, "name", dlc_name)
		table.insert(dlcs_data.dlcs, {
			__json_keys = {"dlc_name", "active","dlc_platform_id"},
			dlc_name = dlc_name,
			active = 1,
			dlc_platform_id = dlc_def.pos_dlc_id,
		})
	end
	g_Pdx:SendTelemetry("dlc", dlcs_data, "enqueue")
end

function ProcessHardwareTelemetry(hardware)
	g_Pdx:SendTelemetryLegacy("hardware", {
		__json_keys = {"os_version", "ram", "cpu_model", "cpu_count", "gpu_model"},
		"os_version", hardware.os_name .. " " .. hardware.os_version,
		"ram", hardware.ram,
		"cpu_model", hardware.cpu_name,
		"cpu_count", hardware.logical_cpu_count,
		"gpu_model", hardware.gpu_name,
	})
end

local function SendHardwareTelemetry()
	local display = GetMainWindowDisplayIndex()
	local hardware_info = GetHardwareInfo(EngineOptions.GraphicsApi, EngineOptions.GraphicsAdapterIndex)
	--post telemetry with hw info
	if not Platform.console then
		local major, minor, build = GetOSVersion()
		local memory = GetMemoryInfo().total / 1024.0
		memory = memory + 0.5 - (memory + 0.5) % 1 --round
		memory = string.format("%d", memory)
		local videomem = hardware_info.videomem / 1024.0
		videomem = videomem + 0.5 - (videomem + 0.5) % 1 --round
		videomem = string.format("%d", videomem)
		
		-- try convert back to actual numbers
		memory = tonumber(memory) or memory
		videomem = tonumber(videomem) or videomem

		ProcessHardwareTelemetry({
			os_name = GetOSName(),
			os_version = string.format("%s.%s.%s", tostring(major), tostring(minor), tostring(build)),
			ram = memory,
			cpu_name = hardware_info.cpuName,
			logical_cpu_count = hardware_info.cpuThreads,
			physical_cpu_count = hardware_info.cpuCores,
			gpu_name = hardware_info.gpu,
			gpu_memory = videomem,
			gpu_driver = hardware_info.videoDriverVersion,
		})
	else
		local model = "unknown"
		if Platform.ps5_pro then 
			model = "ps5_pro"
		elseif Platform.ps5 then 
			model = "ps5"
		elseif Platform.ps4_pro then 
			model = "ps4_pro"
		elseif Platform.ps4 then 
			model = "ps4"
		elseif Platform.xbox_series_x then
			model = "xbox_series_x"
		elseif Platform.xbox_series_s then
			model = "xbox_series_s" 
		elseif Platform.xbox_one_x then
			model = "xbox_one_x"
		elseif Platform.xbox_one then
			model = "xbox_one"
		end
		local display = GetMainWindowDisplayIndex()
		local adapter_mode = GetDisplayMode(display)
		g_Pdx:SendTelemetry("console_hardware", {
			model = model,
			display_resolution = string.format("%dx%d", adapter_mode.displayWidth, adapter_mode.displayHeight),
		})
	end
end

OnMsg.PdxStartedUp = SendHardwareTelemetry

function OnMsg.ModsReloaded()
	if #ModsLoaded == 0 then
		return
	end

	local mods_data = {__json_keys = {"mods", "variant"}}
	mods_data.variant = "A"
	mods_data.mods = {}
	for _, mod in ipairs(ModsLoaded) do
		table.insert(mods_data.mods, {
			__json_keys = {"mod_name", "mod_id", "mod_tags"},
			mod_name = mod.title,
			mod_id = mod.pdx_id,
			mod_tags = mod:GetTags(),
		})
	end
	g_Pdx:SendTelemetry("mod", mods_data) 
end

OnMsg.GatherTelemetryEvents = function(events)
	events["hardware"] = true
	events["console_hardware"] = true
	events["dlc"] = true
	events["mod"] = true
end

function OnMsg.OptionsApply()
	if not g_Pdx or not g_Pdx.initialized then
		return false
	end

	local old_enabled = Pdx.GetTelemetryConsentChoice()
	local enabled = GetAccountStorageOptionValue("OptionalTelemetryEnabled")
	if old_enabled ~= enabled and enabled ~= nil then
		CreateRealTimeThread(function()
			local err = AsyncPdxSetTelemetryConsentChoice(enabled)
			if err then
				pdx_print("Failed SetTelemetryConsentChoice %s", err)
			end
		end)
	end
end

local function UpdateOptions()
	if not g_Pdx or not g_Pdx.initialized then
		return false
	end
	local consent_choice = Pdx.GetTelemetryConsentChoice()
	SetAccountStorageOptionValue("OptionalTelemetryEnabled", consent_choice)
end
OnMsg.PdxLogin = UpdateOptions
OnMsg.PdxStartedUp = UpdateOptions
OnMsg.AccountStorageChanged = UpdateOptions








------------------- Savegame sync --------------------


local function SaveSyncStateFile()
	return SaveLuaTableToDisk(SaveStateData, GetPCSaveFolder() .. SyncStateFileName)
end

local function LoadSyncStateFile()
	local path = GetPCSaveFolder() .. SyncStateFileName
	if not io.exists(path) then 
		return {}
	end
	local data, err = LoadLuaTableFromDisk(path)
	return data or {}
end

local function WaitLoadSyncStateFile()
	while not SaveStateDataLoaded do
		Sleep(1000)
	end
end

function PdxSDK:CloudSavesAllowed() -- check for GetAccountStorageOptionValue("AutosaveToCloud")
	-- disable pdx cloud saves on all platforms; will rely on platform specific automatic cloud saves
	return false
end

local function PdxDownloadSaveFile(data)
	local file = data.remote_file
	local local_save = table.find_value(SaveStateData, "remote_path", file.path)
	if local_save and local_save.paradox_user_hash == g_Pdx.account.HashedId 
		and local_save.last_synced_etag == file.etag then return end --this is a duplicate job entry
	local local_name = not data.new_local_path and file.path or "(conflict) " .. file.path
	g_PopsDownloadingSave = local_name
	local local_path = ConvertToOSPath(GetPCSaveFolder() .. local_name)
	local pops_user = g_Pdx.account.HashedId or nil -- get user here, might change during download
	local err, eTagData = AsyncPdxDownloadCloudSave(local_path, file.path, local_save and local_save.last_synced_etag or "") -- download savegame file
	if not err then
		local eTag = eTagData.ETag
		eTag = eTag:trim_spaces()
		local entry = {
			remote_path = file.path,
			last_synced_etag = eTag,
			is_synchronized = true,
			local_name = local_name,
			paradox_user_hash = pops_user,
			conflicted = data.new_local_path,
		}
		table.insert(SaveStateData, entry)
		SaveSyncStateFile()
	else
		pdx_print("Failed to download cloud savegame %s", err)
	end
	g_PopsDownloadingSave = false
	if not err then return true end
end

local function PdxUploadSaveFile(data)
	local entry = data.local_entry or table.find_value(SaveStateData, "local_name", data.savename)
	local remote_path = not data.new_remote_path and data.savename or "(conflict) " .. data.savename
	if not entry or entry.paradox_user_hash ~= g_Pdx.account.HashedId or data.new_remote_path then
		if entry then
			--no need to keep an entry for the save of a different user
			table.remove_entry(SaveStateData, entry)
		end
		entry = {
			remote_path = remote_path,
			is_synchronized = false,
			local_name = data.savename,
			paradox_user_hash = g_Pdx.account.HashedId,
			conflicted = data.new_remote_path,
		}
		table.insert(SaveStateData, entry)
		SaveSyncStateFile()
	elseif entry.is_synchronized then
		return --duplicate, no need to reupload
	end
	g_PopsUploadingSave = remote_path
	local local_path = ConvertToOSPath(GetPCSaveFolder() .. entry.local_name)
	if io.exists(local_path) then
		local err, eTagData = AsyncPdxUploadCloudSave(local_path, remote_path, false)
		if not err then
			local eTag = eTagData.ETag
			eTag = eTag:trim_spaces()
			entry.remote_path = remote_path
			entry.is_synchronized = true
			entry.last_synced_etag = eTag
			entry.conflicted = data.new_remote_path
			entry.paradox_user_hash = g_Pdx.account.HashedId
			SaveSyncStateFile()
		else
			pdx_print("Failed to upload cloud savegame %s", err)
		end
	else
		--file is not stored in the cloud and does not exist on disk anymore
		table.remove_entry(SaveStateData, entry)
		SaveSyncStateFile()
	end
	g_PopsUploadingSave = false
end

local function PdxDeleteSaveFile(data)
	local local_save, idx = table.find_value(SaveStateData, "local_name", data.savename)
	if local_save and local_save.paradox_user_hash == g_Pdx.account.HashedId then
		local_save.is_synchronized = false
		SaveSyncStateFile()
		local err, eTag = AsyncPdxDeleteCloudSave(local_save.remote_path)
		if not err then
			table.remove_entry(SaveStateData, local_save)
			SaveSyncStateFile()
		else
			pdx_print("Failed to delete cloud savegame %s", err)
		end
	end
end

DefineClass.PdxTaskQueue = {
	__parents = { "PropertyObject" },
	push_message = "",

	waiting_threads = false,
	tasks = false,
}

function PdxTaskQueue:GetTask(id)
	if not id then return end
	if not self.tasks then return end
	return self.tasks[id]
end

function PdxTaskQueue:__Notify(count)
	if not self.waiting_threads then
		return
	end
	for i = 1, count do
		local thread = self.waiting_threads[1]
		table.remove(self.waiting_threads, 1)
		if not thread then
			assert(#self.waiting_threads == 0)
			self.waiting_threads = false
			break
		end
		Wakeup(thread)
	end
end

function PdxTaskQueue:__Pop()
	local task = self[1]
	table.remove(self, 1)
	return task
end

function PdxTaskQueue:__WaitPop()
	assert(CanYield())
	if #self >= 1 then
		return self:__Pop()
	end
	if not self.waiting_threads then
		self.waiting_threads = {}
	end
	table.insert(self.waiting_threads, CurrentThread())
	WaitWakeup()
	return self:__Pop()
end

function PdxTaskQueue:WaitDoTask()
	local task = self:__WaitPop()
	local callback = task[1]
	sprocall(callback, select(2, table.unpack(task)))
	if task.id then
		self.tasks[task.id] = nil
	end
end

function PdxTaskQueue:Clear()
	table.iclear(self)
	self.tasks = {}
end

function PdxTaskQueue:WorkerThread()
	while true do
		self:WaitDoTask()
	end
end

function PdxTaskQueue:PushTask(metadata, callback, ...)
	metadata = metadata or {}
	assert(type(callback) == "function")
	metadata[1] = callback
	local args = select("#", ...)
	for i = 1, args do
		metadata[i + 1] = select(i, ...)
	end

	if metadata.id then
		self.tasks = self.tasks or {}
		self.tasks[metadata.id] = metadata
	end

	local index_to_insert_at = #self + 1
	if metadata.priority then
		for i = 1, #self do
			if (self[i].priority or 0) < metadata.priority then
				index_to_insert_at = i
				break
			end
		end
	end
	table.insert(self, index_to_insert_at, metadata)

	Msg(self.push_message)
	self:__Notify(1)
	return metadata
end


DefineClass.PdxSyncQueue = {
	__parents = {"PdxTaskQueue"},
	push_message = "PdxSyncPush",
}

function PdxSyncQueue:push(entry, bSilent)
	self:PushTask(false, function()
		self.savegame_sync_inprogress = true
		local action = entry.action
		local reload_savegames = false
		if action == "delete" then
			PdxDeleteSaveFile(entry)
		elseif action == "download" then
			reload_savegames = PdxDownloadSaveFile(entry)
		elseif action == "upload" then
			PdxUploadSaveFile(entry)
		end
		Msg("PdxSyncPop", reload_savegames)
		self.savegame_sync_inprogress = false
	end)
end

function PdxSDK:CloudSavegameSyncThread()
	g_Pdx.savegame_sync_queue:WorkerThread()
end

function OnMsg.PdxStartedUp()
	-- Savegame sync thread
	g_Pdx.savegame_sync_queue = PdxSyncQueue:new()
	CreateRealTimeThread(g_Pdx.CloudSavegameSyncThread, g_Pdx)
end

if FirstLoad then
	SaveStateData = {}
	SaveStateDataLoaded = false
	SyncStateFileName = "syncstate.dat"
	g_PopsDownloadingSave = false
	g_PopsUploadingSave = false
end

function EnqueuePdxCloudAction(data, bSilent)
	if g_Pdx:CloudSavesAllowed() then
		g_Pdx.savegame_sync_queue:push(data, bSilent)
	end
end

function PdxSDK:SyncSaveGames(items)
	if not (self:CloudSavesAllowed() and #self.savegame_sync_queue == 0 and (not self.savegame_sync_inprogress or items)) then
		return
	end
	self.savegame_filestorage_thread = not IsValidThread(self.savegame_filestorage_thread) and CreateRealTimeThread(function()
		WaitLoadSyncStateFile() --make sure the state file has been loaded
		local err, files = AsyncPdxListCloudSaves()
		if err then
			pdx_print("Failed to fetch cloud savegames %s", err)
			return
		end
		--savegames that are present in the sync file but not in the cloud storage
		for _, local_save in ipairs(SaveStateData) do
			if local_save.paradox_user_hash == self.account.HashedId
				and local_save.local_name ~= g_PopsUploadingSave and not local_save.is_synchronized then
				--only upload savegames, which belong to the current user
				local idx = table.find(files, "path", local_save.remote_path)
				if not idx or local_save.conflicted then
					EnqueuePdxCloudAction({
						action = "upload",
						local_entry = local_save,
						new_remote_path = local_save.conflicted,
						savename = local_save.local_name,
					}, true)
				end
			end
		end
		--savegames that are present on disk but not in the cloud storage
		if items then
			for _, item in ipairs(items) do
				local metadata = item.metadata
				if metadata and not metadata.corrupt and not metadata.incompatible 
					and metadata.paradox_user_hash == self.account.HashedId and item.savename ~= g_PopsUploadingSave then
					--only upload savegames, which belong to the current user
					local idx = table.find(SaveStateData, "local_name", item.savename)
					if not idx then
						EnqueuePdxCloudAction({
							action = "upload",
							savename = item.savename,
						}, true)
					end
				end
			end
		end
		for _, remote_file in ipairs(files) do
			local local_save, idx = table.find_value(SaveStateData, "remote_path", remote_file.path)
			local overwrite
			if local_save and (not io.exists(GetPCSaveFolder() .. local_save.local_name)
				or local_save.paradox_user_hash ~= self.account.HashedId) then
				table.remove(SaveStateData, idx)
				if local_save.paradox_user_hash ~= self.account.HashedId then
					overwrite = true
				end
				SaveSyncStateFile()
				local_save = nil
			end
			if not local_save and (not io.exists(GetPCSaveFolder() .. remote_file.path) or overwrite) then
				if tonumber(remote_file.size) > 0 and remote_file.path ~= g_PopsDownloadingSave then
					EnqueuePdxCloudAction({
						action = "download",
						remote_file = remote_file,
					}, true)
				end
			elseif remote_file.path ~= g_PopsDownloadingSave then
				if local_save and remote_file.etag == local_save.last_synced_etag then
					if not local_save.is_synchronized and local_save.local_name ~= g_PopsUploadingSave then
						EnqueuePdxCloudAction({
							action = "upload",
							local_entry = local_save,
							savename = local_save.local_name,
						}, true)
					end
				else
					--conflict between cloud and local file
					--keep both files
					if remote_file.path ~= g_PopsDownloadingSave then
						EnqueuePdxCloudAction({
							action = "download",
							remote_file = remote_file,
							new_local_path = true,
						}, true)
					end
					if remote_file.path ~= g_PopsUploadingSave then
						EnqueuePdxCloudAction({
							action = "upload",
							local_entry = local_save,
							savename = remote_file.path,
							new_remote_path = true,
						}, true)
					end
				end
			end
		end
		self.savegame_filestorage_thread = false
		if #self.savegame_sync_queue > 0 then
			Msg("PdxSyncPush") --send the message after all savegames have been added to the queue
			--trigger an update in pregame menu so that Load button can become active
			--in case there are no local savegames but there are some in remote storage
			local main_menu = GetPreGameMainMenu()
			local context = main_menu and main_menu.context
			if main_menu and main_menu.Mode == "" 
				and context and context.savegame_count == 0
				and self.savegame_sync_queue and (#self.savegame_sync_queue > 0 or self.savegame_sync_inprogress) then
				ObjModified(context)
			end
			ObjModified(g_SaveGameObj)
		end
	end)
end

function OnMsg.PdxLogin()
	SaveStateData = LoadSyncStateFile()
	SaveStateDataLoaded = true
	-- clear sync queue when account changes
	table.iclear(g_Pdx.savegame_sync_queue)
	g_Pdx.savegame_sync_inprogress = false
	g_Pdx:SyncSaveGames()
end

function OnMsg.PdxLogout()
	--remove all files pending for synchronization
	table.iclear(g_Pdx.savegame_sync_queue)
end
