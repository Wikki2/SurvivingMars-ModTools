if not Platform.paradox then return end
if Platform.ged then return end

if FirstLoad then
	g_ParadoxFeedItems = false
	g_BrazeSession = false
end

local braze_print = CreatePrint{
	"Braze",
	format = "printf",
	output = DebugPrint,
}

local verbose_print = CreatePrint{
	"Braze",
	format = "printf",
	output = DebugPrint,
}
verbose_print = empty_func

config.BrazeEndpoint = config.BrazeEndpoint or "https://sdk.iad-06.braze.com/api/v3"
config.BrazeAnonEndpoint = config.BrazeAnonEndpoint or "https://sdk.iad-06.braze.com/api/v3"
config.BrazeSandboxApiKey = config.BrazeSandboxApiKey or ""
config.BrazeApiKey = config.BrazeApiKey or ""
config.BrazeSDKVersion = config.BrazeSDKVersion or "5.6.1"
config.BrazePdxGameId = config.BrazePdxGameId or ""

local function ParadoxBrazeUserIdHash(accountId) -- This is the hash function paradox uses internally for braze
	return string.lower(Encode16(SHA256(accountId)))
end

local function GetTopLevelBrazeHeaders(session)
	assert(session)
	return {
		["X-Braze-Api-Key"] = session:IsSandbox() and config.BrazeSandboxApiKey or config.BrazeApiKey,
		["X-Braze-SDK-API"] = 1,
		["Content-Type"] = "application/json",
	}
end

local function GetTopLevelBrazeBody(session)
	assert(session)
	return {
		api_key = session:IsSandbox() and config.BrazeSandboxApiKey or config.BrazeApiKey,
		device_id = "sample_device",
		user_id = session.user_id or "anonymous_user",
		sdk_version = config.BrazeSDKVersion,
		time = tostring(os.time()),
		sdk_metadata = { "api" },
		app_version = "cw-pm-dev",
		app_version_code = "0.0.0.1",
		device = { 
			model = "PC" 
		},
		attributes = {
			{
				user_id = session.user_id or "anonymous_user"
			}
		},
	}
end

local SessionEventNames = {
	click = "ccc",
	view = "cci",
	custom = "ce",
}

local function AsyncJsonWebRequest(args)
	assert(not args.body)
	assert(args.json_object)

	local err, stringified_body = LuaToJSON(args.json_object, { pretty = true, sort_keys = true, })
	if err then
		return err
	end

	args.body = stringified_body
	local req_headers = args.headers or {}
	args.headers = req_headers

	if not req_headers["Content-Type"] then
		req_headers["Content-Type"] = "application/json"
	elseif req_headers["Content-Type"] ~= "application/json" then
		assert(false, "Invalid content-type header")
		return "Invalid content-type request header"
	end

	local err, web_response, res_headers = AsyncWebRequest(args)
	if err then
		return err
	end

	local res_content_type = res_headers["Content-Type"]
	if res_content_type then
		local is_json = string.match(res_content_type, "application/json")
		local charset = string.match(res_content_type, "charset=(%S+)")
		if not is_json then
			return "Invalid content-type response header"
		end
	end

	local err, lua_response = JSONToLua(web_response)
	if err then
		return err
	end

	return err, lua_response, res_headers
end

DefineClass.BrazeSession = {
	__parents = {"InitDone", "ProtectedPropertyObject"},

	session_id = false,
	user_id = "anonymous_user",
	session_start_time = false,
	sandbox = true,

	queued_events = false,
	shutdown_timestamp = 0,

	last_card_updated_at = 0,
	last_full_sync_at = 0,
	unique_events_sent = false,
}

BrazeSession.__index = function (table, key) -- Since __index is overriden by the class system
	return ProtectedPropertyObject.__index(table, key)
end

function BrazeSession:RestEndpoint()
	return self:IsAnonymous() and config.BrazeAnonEndpoint or config.BrazeEndpoint
end

function BrazeSession:IsAnonymous()
	return self.user_id == "" or self.user_id == "anonymous_user"
end

function BrazeSession:IsSandbox()
	return self.sandbox
end

function BrazeSession:Init()
	self.queued_events = {}
	self.unique_events_sent = {}

	self.session_id = random_uuid()
	self.session_start_time = os.time()
	local err = self:AsyncChangeSessionState(true)
	if err then
		self.session_id = ""
		braze_print("SessionStart error %s", err)
	end

	self:SendPdxLauncherStartedEvent()
end

function BrazeSession:Done()
	self.shutdown_timestamp = os.time()
	local err = self:FlushQueuedEvents()
	if err then
		braze_print("Done. Failed to flush events %s", err)
	end
	local err = self:AsyncChangeSessionState(false)
	if err then
		braze_print("Failed to deinit session %s", err)
	end
	g_ParadoxFeedItems = {}
	Msg("ParadoxFeedLoaded")
end

function BrazeSession:AsyncChangeSessionState(on)
	if not self:RestEndpoint() then return "no endpoint" end
	local url = self:RestEndpoint() .. "/data"

	local headers = GetTopLevelBrazeHeaders(self)
	
	local body = GetTopLevelBrazeBody(self)
	local session_duration_seconds = os.time() - self.session_start_time
	body.events =  { {
		name = on and "ss" or "se",
		time = tostring(os.time()),
		session_id = self.session_id,
		user_id = self.user_id,
		data = {
            d = session_duration_seconds
		}
	} }
	
	local err, response = AsyncJsonWebRequest{
		method = "POST",
		url = url,
		headers = headers,
		json_object = body
	}

	if err then return err end
	if response.error then return response.error end

	verbose_print("Session state %s, %s, duration %i", self.session_id, self.user_id, session_duration_seconds)
end

local function GetBrazeDistributionPlatform()
	if Platform.steam then
		return "steam"
	end
	if Platform.gog then
		return "gog"
	end
	if Platform.windows_store then
		return "microsoft"
	end
	if Platform.epic then
		return "epic"
	end
	if Platform.xbox then
		return "xbox"
	end
	if Platform.playstation then
		return "playstation"
	end
	return ""
end

local function BrazeCardFilter(card)
	local extra = card.e

	if card.r then -- Removed - Card has been removed from the user's feed
		return false
	end

	if extra.game ~= config.BrazePdxGameId then
		return false
	end

	local current_platform = GetBrazeDistributionPlatform()
	if extra.distributionPlatforms and extra.distributionPlatforms ~= "" and current_platform ~= "" then
		local platforms = string.split(extra.distributionPlatforms, ",")
		if not table.find(platforms, current_platform) then
			return false
		end
	end

	local current_section = "main"
	if extra.sections and extra.sections ~= "" and current_section ~= "" then
		local sections = string.split(extra.sections, ",")
		if not table.find(sections, current_section) then
			return false
		end
	end

	local launcherStarts = AccountStorage.BrazeNumberOfLauncherStarts or 1
	if extra.minNumberOfLauncherStarts and tonumber(extra.minNumberOfLauncherStarts) > launcherStarts then
		return false
	end

	if extra.maxNumberOfLauncherStarts and tonumber(extra.maxNumberOfLauncherStarts) < launcherStarts then
		return false
	end


	return true
end

function BrazeSession:DbgRefetchCards()
	CreateRealTimeThread(function()
		self:AsyncBrazeGetCards()
	end)
end

function BrazeSession:AsyncBrazeGetCards(retry_attempt)
	retry_attempt = retry_attempt or 0
	if not self:RestEndpoint() then return "no endpoint" end

	local url = self:RestEndpoint() .. "/content_cards/sync"
	
	local request_headers = GetTopLevelBrazeHeaders(self)
	request_headers["Braze-Sync-Retry-Count"] = 0
	
	local body = GetTopLevelBrazeBody(self)
	body.last_card_updated_at = self.last_card_updated_at
	body.last_full_sync_at = self.last_full_sync_at
	
	local err, response, headers = AsyncJsonWebRequest{
		method = "POST",
		url = url,
		headers = request_headers,
		json_object = body
	}
	if err then return err end
	if response.error then return response.error end
	if not response.cards then return "no cards" end

	local full_sync = response.full_sync
	if full_sync == nil then
		full_sync = true
	end

	if true then
		braze_print("ContentCards %i/%i. FullSync %s. Headers %s. Retry %i",
			#table.ifilter(response.cards, function(i, card) return BrazeCardFilter(card) end), 
			#response.cards,
			full_sync,
			headers["Retry-After"] or headers["retry-after"],
			retry_attempt)
		verbose_print("User %s", body.user_id)
	end

	AsyncCreatePath("AppData/Braze/")
		
	if full_sync then
		g_ParadoxFeedItems = {}
	end
	for _, card in ipairs(response.cards) do
		if not card.id then goto continue end

		local new_card_index = table.find(g_ParadoxFeedItems, "id", card.id)
		if not BrazeCardFilter(card) then
			if new_card_index then
				table.remove(g_ParadoxFeedItems, new_card_index)
			end
			goto continue
		end

		if not new_card_index then
			new_card_index = #g_ParadoxFeedItems + 1
		end

		local new_card = {}
		g_ParadoxFeedItems[new_card_index] = new_card
		
		new_card.original_braze_data = card -- Keep around for debugging reasons

		new_card.id = card.id
		new_card.url = card.u
		new_card.title = card.tt

		local extra_key_value_pairs = card.e or empty_table
		new_card.delay = tonumber(extra_key_value_pairs.delay) or 5000
		new_card.cc_click_tracked = extra_key_value_pairs.cc_click_tracked or ""

		new_card.expires_at = card.ea
		new_card.pinned = card.p
		new_card.viewed = card.v
		new_card.card_type = card.tp
		new_card.created_at = card.ca
		new_card.clicked = card.cl

		if card.i then
			local err, image = AsyncWebRequest{ method = "GET", url = card.i }
			if err then goto continue end
			
			local image_name = "AppData/Braze/" .. abs(xxhash(card.id)) .. ".jpg"
			local err = AsyncStringToFile(image_name, image)
			if err then goto continue end
			
			new_card.img = image_name
		end
		
		::continue::
	end
	
	self.last_card_updated_at = response.last_card_updated_at
	self.last_full_sync_at = response.last_full_sync_at

	if self.last_card_updated_at == 0 and #response.cards == 0 and retry_attempt < 5 then
		-- we likely got an empty response. Retry later
		CreateRealTimeThread(function()
			Sleep(5000 + retry_attempt * 5000)
			if self == g_BrazeSession then
				self:AsyncBrazeGetCards(retry_attempt + 1)
			end
		end)
	else
		Msg("ParadoxFeedLoaded")
	end
end

function BrazeSession:AsyncBrazeUploadEvents(queued_events)
	if self:IsAnonymous() then
		return "anonymous_user"
	end
	if not queued_events or #queued_events == 0 then
		return "no_events"
	end
	if not self:RestEndpoint() then return "no endpoint" end

	local url = self:RestEndpoint() .. "/data"

	local headers = GetTopLevelBrazeHeaders(self)
	
	local body = GetTopLevelBrazeBody(self)
	body.events =  {}
	
	for _, card_event in ipairs(queued_events) do
		assert(SessionEventNames[card_event.ev_name])
		table.insert(body.events, {
			name = SessionEventNames[card_event.ev_name],
			time = tostring(card_event.time or os.time()),
			session_id = self.session_id,
			user_id = self.user_id,
			data = {
				ids = card_event.card_id and {card_event.card_id} or nil,
				n = card_event.custom_ev_name,
				p = card_event.custom_ev_data,
			},
		})
	end

	local err, response = AsyncJsonWebRequest{
		method = "POST",
		url = url,
		headers = headers,
		json_object = body,
	}

	if err then
		return err
	end
	if response.error then
		return response.error
	end
end

function BrazeSession:QueueCardEvent(card_id, ev_name, unique_per_session)
	assert(SessionEventNames[ev_name])
	if unique_per_session then
		local key = xxhash(card_id .. ev_name)
		if self.unique_events_sent[key] then
			return "unique_sent_already"
		end
		self.unique_events_sent[key] = true
	end
	table.insert(self.queued_events, {
		card_id = card_id,
		ev_name = ev_name,
		time = os.time(),
	})
end

function BrazeSession:QueueCustomEvent(id, data)
	local ev_name = "custom"
	assert(SessionEventNames[ev_name])
	assert(type(id) == "string")
	table.insert(self.queued_events, { custom_ev_name = id, custom_ev_data = data, ev_name = ev_name, time = os.time(), }) 
end

function BrazeSession:FlushQueuedEvents()
	local queued_events = self.queued_events
	if #queued_events == 0 then return end

	self.queued_events = {}
	local err = self:AsyncBrazeUploadEvents(queued_events)
	if err and err ~= "anonymous_user" then
		braze_print("Failed to send events: %s", err)
		return err
	end
end

if FirstLoad then
	g_BrazeLaunchCounterIncremented = false
	g_BrazeLaunchEventSent = false
end

function BrazeSession:SendPdxLauncherStartedEvent()
	if not g_BrazeLaunchCounterIncremented then
		g_BrazeLaunchCounterIncremented = true
		AccountStorage.BrazeNumberOfLauncherStarts = (AccountStorage.BrazeNumberOfLauncherStarts or 0) + 1
		SaveAccountStorage(1000)
	end

	if not g_BrazeLaunchEventSent and not self:IsAnonymous() then
		local err = self:AsyncBrazeUploadEvents(
		{
			{
				custom_ev_name = "launcher_started",
				custom_ev_data = {
					gameId = config.BrazePdxGameId,
					numberOfLauncherStarts = AccountStorage.BrazeNumberOfLauncherStarts,
				},
				ev_name = "custom",
				time = os.time(),
			},
		})
		if err then
			braze_print("Failed sending launcher ev %s", err)
		else
			g_BrazeLaunchEventSent = true
		end
	end
end

function BrazeSession:DbgRecreateSession(dbg_rng_user)
	CreateRealTimeThread(function()
		CreateBrazeSession(dbg_rng_user and "dbg_user" or false)
	end)
end

function CreateBrazeSession(dbg_rng_user)
	local is_sandbox_session = Platform.test
	if Platform.playstation then
		local err, auth_code, issuerId = AsyncPlayStationGetAuthCode()
		braze_print("Failed to get authcode from PlayStation.")
		if not err and issuerId then
			is_sandbox_session = issuerId ~= 0x100
		end
	end

	local pdx_user_id = g_Pdx and g_Pdx.account and g_Pdx.account.AccountId
	if dbg_rng_user == "dbg_user" then
		pdx_user_id = random_uuid()
	end
	local braze_user_id = pdx_user_id and ParadoxBrazeUserIdHash(pdx_user_id) or "anonymous_user"
	if g_BrazeSession and g_BrazeSession.user_id == braze_user_id and g_BrazeSession:IsSandbox() == is_sandbox_session then
		return -- Already initialized and the proper user
	end
	if g_BrazeSession then
		braze_print("Deinit due to new user.")
		g_BrazeSession:Done()
		g_BrazeSession = false
	end
	g_BrazeSession = BrazeSession:new({
		user_id = braze_user_id,
		sandbox = is_sandbox_session,
	})
	if g_BrazeSession.session_id and g_BrazeSession.session_id ~= "" then
		braze_print("Initialized. SE: %s, SB %s", not g_BrazeSession:IsAnonymous(), g_BrazeSession:IsSandbox())
		verbose_print("User %s, Session %s", g_BrazeSession.user_id, g_BrazeSession.session_id)
	else
		braze_print("Failed to init")
		g_BrazeSession = false
		return
	end

	local err = g_BrazeSession:AsyncBrazeGetCards()
	if err then
		braze_print("Failed to get cards %s", err)
	end
end

RealTimeRepeat("BrazeUploadEvents", 10000, function()
	if g_BrazeSession then
		g_BrazeSession:FlushQueuedEvents()
	end
end, return_true)

function OnMsg.PdxLogin()
	CreateRealTimeThread(CreateBrazeSession)
end

function OnMsg.PdxStartedUp()
	if not g_BrazeSession then
		CreateRealTimeThread(function()
			Sleep(100)
			if not g_BrazeSession then
				CreateBrazeSession()
			end
		end)
	end
end

local function BrazeSessionDone()
	local session = g_BrazeSession
	if session then
		session:Done()
		g_BrazeSession = false
	end
end

function OnMsg.PdxLogout()
	CreateRealTimeThread(CreateBrazeSession)
end

OnMsg.QuitGame = BrazeSessionDone
OnMsg.ApplicationQuit = BrazeSessionDone

function OnMsg.CanApplicationQuit(result)
	local current_time = os.time()
	if g_BrazeSession and current_time - g_BrazeSession.shutdown_timestamp < 1000 then 
		result.can_quit = false
	end
end