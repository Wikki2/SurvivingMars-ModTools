if FirstLoad then
	g_ParadoxAccountThread = false
	g_ParadoxBrowserThread = false
	g_ParadoxMenuContextObj = false
	BrowserAsyncOpTimeout = 3000
end

local function ParadoxGetEmail(obj)
	if g_Pdx and g_Pdx.account_details then
		return g_Pdx.account_details.Email
	end
	return (obj and type(obj.Email) == "string" and obj.Email) or _InternalTranslate(T(220461810260, "Email address"))
end

function OpenParadoxTermsURL()
	g_ParadoxBrowserThread = IsValidThread(g_ParadoxBrowserThread) and g_ParadoxBrowserThread
	or CreateRealTimeThread(function()
		g_Pdx:WaitOpenLegalUrl("terms-of-use", "https://legal.paradoxplaza.com/terms-of-use")
	end)
end

function OpenParadoxPrivacyPolicyURL()
	g_ParadoxBrowserThread = IsValidThread(g_ParadoxBrowserThread) and g_ParadoxBrowserThread
	or CreateRealTimeThread(function()
		g_Pdx:WaitOpenLegalUrl("privacy", "https://legal.paradoxplaza.com/privacy")
	end)
end

DefineClass.PDXAccountObject = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "Email", name = T(195953554263, "Email"), category = "", editor = "textinput", default = false, max_len = 128, disabled = function() return g_ParadoxAccountLoggedIn end },
		{ id = "Password", name = T(452021970248, "Password"), category = "", editor = "textinput", default = "********", password = true, max_len = 128, disabled = function() return g_ParadoxAccountLoggedIn end, filter = function() return not g_ParadoxAccountLoggedIn end },
		{ id = "Country", name = T(580797689650, "Country"), category = "Create", editor = "choice", default = "", items = ParadoxCountriesCombo },
		{ id = "Year", name = T(979500363648, "Year of Birth"), category = "Create", editor = "textinput", default = "", format = T(620201808577, "YYYY"), max_len = 4, pattern = "^%d%d%d%d$", check_format = true },
		{ id = "Month", name = T(839250907921, "Month"), category = "Create", editor = "textinput", default = "", format = T(892572153192, "MM"), max_len = 2, pattern = "^%d%d$", check_format = true },
		{ id = "Date", name = T(451907545292, "Day"), category = "Create", editor = "textinput", default = "", format = T(444320709270, "DD"), max_len = 2, pattern = "^%d%d$", check_format = true },
		
		{ id = "TOULink", name = T(906498333250, "Read Terms of Use"), category = "Legal", editor = "url", default = "", open_func = OpenParadoxTermsURL},
		{ id = "PPLink", name = T(932566523226, "Read Privacy Policy"), category = "Legal", editor = "url", default = "", open_func = OpenParadoxPrivacyPolicyURL},
		{ id = "Terms", name = T(832101777461, "I have read and accept the Terms of Use"), category = "Create", editor = "checkbox", default = false, filter = function() return not g_ParadoxAccountLoggedIn end },
		{ id = "Policy", name = T(944502239683, "I have read and understood the Privacy Policy"), category = "Create", editor = "checkbox", default = false, filter = function() return not g_ParadoxAccountLoggedIn end },
		
		{ id = "Newsletter", name = T(628324106249, "I want to receive news and offers from Surviving Mars and Paradox Interactive"), category = "Create", editor = "checkbox", default = false, },
	},
	dialog = false,
	policy_thread = false,
	loading = false,
	creating_account = false,
}

function PDXAccountObject:SetProperty(prop, value)
	PropertyObject.SetProperty(self, prop, value)
	local dlg = self.dialog
	local host = GetActionsHost(dlg, true)
	host:UpdateActionViews(host)
	local button = dlg:ResolveId("idCreateAccount")
	if dlg.Mode == "signup" and button then
		button:SetEnabled(not self.creating_account and self:CanCreateAccount())
	end
end

function PDXAccountObject:ClearSavedParams()
	self.Email = nil
	self.Password = nil
	self.Country = nil
	self.Year = nil
	self.Month = nil
	self.Date = nil
	self.Terms = nil
	self.Policy = nil
	self.Newsletter = nil
end

function PDXAccountObject:GetEmail()
	return ParadoxGetEmail(self)
end

function PDXAccountObject:SetDialog(dialog)
	self.dialog = dialog
end

function PDXAccountObject:IsDateValid()
	return string.match(self.Year, "^%d%d%d%d$") and string.match(self.Month, "^%d[%d]?$") and string.match(self.Date, "^%d[%d]?$")
end

function PDXAccountObject:CanCreateAccount()
	if not self.Terms or not self.Policy or self.Email == "" or self.Password == ""
		or self.Country == "" or not self:IsDateValid() then
		return false
	end
	return true
end

local function GetAccountType()
	local account_type = T(292878497715, "current account")
	if Platform.steam then
		account_type = T(476079301459, "Steam account")
	elseif Platform.xbox or Platform.windows_store then
		account_type = T(649126519273, "Microsoft account")
	elseif Platform.playstation then
		account_type = T(505720394434, "account for PlayStation™Network")
	end
	return account_type
end

local function GetConnectPlatformSpecificText()
	if Platform.steam then
		return T{503635877266, "Paradox Interactive will link your <account_type> to allow you to stay logged in to your Paradox Account when playing our games and to grant you benefits based on games that you own. Should you no longer wish to use this feature, go to the Paradox Account screen and unlink or log in to your Paradox Account on https://www.paradoxplaza.com and disconnect.", account_type = GetAccountType()}
	elseif g_Pdx:CanLinkThirdParty() then
		return T{566576918902, "Paradox Interactive will link your <account_type> to allow you to stay logged in to your Paradox Account when playing our games. Should you no longer wish to use this feature, go to the Paradox Account screen and unlink.", account_type = GetAccountType()}
	end
	return ""
end

function PDXAccountObject:GetLoggedInAs()
	if g_Pdx.account then
		return T{561939031658, "Logged in as: <email>", email = Untranslated(self:GetEmail())}
	end
	return ""
end

function PDXAccountObject:ThirdPartyAccountType() -- Used as string in the menu
	return GetAccountType()
end

function PDXAccountObject:GetLinkedTo()
	if g_Pdx.account and g_Pdx:CanLinkThirdParty() then
		if g_Pdx:IsThirdPartyLinked() then
			return T{718554150420, "Linked to <account_type>", account_type = GetAccountType()}
		else
			return T{887012432968, "Not linked to <account_type>", account_type = GetAccountType()}
		end
	end
	return ""
end

function PDXAccountObject:Login()
	g_ParadoxAccountThread = IsValidThread(g_ParadoxAccountThread) and g_ParadoxAccountThread
	or CreateRealTimeThread(function(self)
		if not self:ShowErrors() then
			self.loading = true
			ObjModified(self)
			local err = g_Pdx:LogIn(self.Email, self.Password) --WaitPopsLogin(self.Email, self.Password)
			self.Password = nil
			if not err then
				if (not Platform.playstation or g_PSNStateSignedIn) and g_Pdx:CanLinkThirdParty() then
					self:_WaitConnect()
				end
			end
			self.loading = false
			ObjModified(self)
		end
	end, self)
end

function PDXAccountObject:LoginUsingThirdParty()
	g_ParadoxAccountThread = IsValidThread(g_ParadoxAccountThread) and g_ParadoxAccountThread
	or CreateRealTimeThread(function(self)
		self.loading = true
		ObjModified(self)
		local err = g_Pdx:LoginWithThirdParty("skip_prompt")
		self.Password = nil
		self.loading = false
		ObjModified(self)
	end, self)
end

function PDXAccountObject:_WaitConnect(force)
	if g_Pdx:IsThirdPartyLinked() then
		return
	end

	if not force and AccountStorage.pdx_skip_auto_connect then -- TODO: Not sure if this is PDX compliant
		return 
	end

	local dlg = self.dialog
	dlg = dlg and dlg.window_state ~= "destroying" and dlg or nil
	local link_prompt_variants = {
		["NeitherAccountHasLink"] = T{431440113654, "Do you want to link your Paradox account to your <account_type>?\n\n<platform_specific_text>", account_type = GetAccountType(), platform_specific_text = GetConnectPlatformSpecificText()},
		["ParadoxAccountHasLink"] = T{141128143058, "This Paradox account is already linked to a different <account_type>. Would you like to overwrite the link?\n\n<platform_specific_text>", account_type = GetAccountType(), platform_specific_text = GetConnectPlatformSpecificText()},
		["ThirdPartyAccountHasLink"] = T{338302164372, "This <account_type> is already linked to a different Paradox account. Would you like to overwrite the link?\n\n<platform_specific_text>", account_type = GetAccountType(), platform_specific_text = GetConnectPlatformSpecificText()},
		["BothAccountsHaveLinks"] = T{695814226752, "The currently logged in Paradox account and <account_type> are linked to other accounts. Would you like to overwrite the links?\n\n<platform_specific_text>", account_type = GetAccountType(), platform_specific_text = GetConnectPlatformSpecificText()},
	}
	local prompt_text = link_prompt_variants[g_Pdx.account.LinkState or "NeitherAccountHasLink"]
	assert(prompt_text)
	if (force or not AccountStorage.pdx_skip_auto_connect) and WaitQuestion(dlg, T(468039465946, "Link Paradox Account"), prompt_text, T(689884995409, "Yes"), T(782927325160, "No")) == "ok" then
		self.loading = true
		ObjModified(self)
		local err = g_Pdx:LinkThirdPartyAccount() --WaitPopsConnectAccount()
		if not err and not AccountStorage.pdx_auto_login_prompt_shown then
			AccountStorage.pdx_auto_login_prompt_shown = true
			SaveAccountStorage(5000)
		end
		self.loading = false
		ObjModified(self)
		if AccountStorage.pdx_skip_auto_connect then
			AccountStorage.pdx_skip_auto_connect = nil
			SaveAccountStorage(5000)
		end
	elseif not AccountStorage.pdx_skip_auto_connect then
		AccountStorage.pdx_skip_auto_connect = true
		SaveAccountStorage(5000)
	end
end

function PDXAccountObject:Connect()
	g_ParadoxAccountThread = IsValidThread(g_ParadoxAccountThread) and g_ParadoxAccountThread
	or CreateRealTimeThread(function(self)
		self:_WaitConnect("force")
	end, self)
end

function PDXAccountObject:_WaitDisconnect()
	self.loading = true
	ObjModified(self)
	local err = g_Pdx:UnlinkThirdPartyAccount() --WaitPopsDisconnectAccount()
	self.loading = false
	ObjModified(self)
end

function PDXAccountObject:Disconnect()
	g_ParadoxAccountThread = IsValidThread(g_ParadoxAccountThread) and g_ParadoxAccountThread
	or CreateRealTimeThread(function(self)
		self:_WaitDisconnect()
	end, self)
end

function PDXAccountObject:_WaitLogOut()
	self.loading = true
	ObjModified(self)
	g_Pdx:LogOut() --WaitPopsLogout()
	self.Email = false
	self.loading = false
	ObjModified(self)
end

function PDXAccountObject:LogOut()
	g_ParadoxAccountThread = IsValidThread(g_ParadoxAccountThread) and g_ParadoxAccountThread
	or CreateRealTimeThread(function(self)
		-- if g_ParadoxAccountLinked then
		-- 	self:_WaitDisconnect()
		-- end
		self:_WaitLogOut()
	end, self)
end

function PDXAccountObject:CreateAccount()
	if not self:CanCreateAccount() then return end
	local create_params = {
		Email = self.Email,
		Password = self.Password,
		Country = self.Country,
		DateOfBirth = self.Year .. "-" .. string.format("%02d", self.Month) .. "-" .. string.format("%02d", self.Date),
		MarketingPermission = not not self.Newsletter,
	}
	g_ParadoxAccountThread = IsValidThread(g_ParadoxAccountThread) and g_ParadoxAccountThread 
	or CreateRealTimeThread(function(self, create_params, dlg)
		if not self:ShowErrors("create") then
			self.creating_account = true
			ObjModified(self)
			local err = g_Pdx:CreateAccount(create_params) --WaitPopsAccountCreate(create_params)
			if not err then
				err = g_Pdx:LogIn(create_params.Email, create_params.Password) --  WaitPopsLogin(create_params.Email, create_params.Password)
			end
			if not err then
				if g_Pdx:CanLinkThirdParty() then
					err = self:_WaitConnect("force")
				end
				dlg = dlg.window_state ~= "destroying" and dlg or nil
				if dlg then
					dlg:SetMode("login")
				end
			end
			self.creating_account = false
			ObjModified(self)
		end
	end, self, create_params, self.dialog)
end

function PDXAccountObject:ShowErrors(create_account)
	if create_account and (not self.Terms or not self.Policy) then
		CreateErrorMessageBox("check-terms", "pdxsdk")
		return true
	end
	if not IsValidEmail(self.Email) then
		CreateErrorMessageBox("invalid-email", "pdxsdk")
		return true
	end
	local valid, reason = IsValidPassword(self.Password)
	if not valid then
		CreateErrorMessageBox(reason, "pdxsdk")
		return true
	end
	return false
end

function PDXAccountObjectCreateAndLoad()
	g_ParadoxMenuContextObj = g_ParadoxMenuContextObj or PDXAccountObject:new()
	g_ParadoxMenuContextObj.Email = ParadoxGetEmail(g_ParadoxMenuContextObj)
	return g_ParadoxMenuContextObj
end

function WaitPDXPromptUserAutologin()
	local params = {
		title = T(776165188566, "Automatic Login"),
		text = T{714773730357, "You just logged in to your Paradox account, because it is linked to your <account_type>.", account_type = GetAccountType()}, 
		choice1 = T(325411474155, "OK"),
		choice2 = T{131377297958, "Unlink the Paradox account from the <account_type>", account_type = GetAccountType()},
		choice3 = T(213998957975, "Link another Paradox account"),
		start_minimized = false,
	}
	local res = WaitPopupNotification(false, params, false, terminal.desktop)
	if res == 1 then return "linked" end
	local obj = PDXAccountObjectCreateAndLoad()
	if res == 2 then
		OpenPreGameMainMenu("Paradox")
		obj:_WaitDisconnect()
		ObjModified(obj)
		return "logged_in"
	elseif res == 3 then
		OpenPreGameMainMenu("Paradox")
		obj:_WaitDisconnect()
		obj:_WaitLogOut()
		ObjModified(obj)
	end
	return false
end

function WaitPDXPromptUserLinkAccounts()
	local obj = PDXAccountObjectCreateAndLoad()
	OpenPreGameMainMenu("Paradox")
	obj:_WaitConnect()
	ObjModified(obj)
	return "logged_in"
end

function WaitPDXPromptUserAccountLinkFound()
	local params = {
		title = T(409269023519, "Account Link Found"),
		text = T{720278058694, "Your <account_type> is linked to a Paradox account. Do you wish to automatically log in to your Paradox account?", account_type = GetAccountType()}, 
		choice1 = T(1138, "Yes"),
		choice2 = T(1139, "No"),
		start_minimized = false,
	}
	local res = WaitPopupNotification(false, params, false, terminal.desktop)
	if res == 1 then return "link" end
	if res == 2 then return "do_not_link" end
	return false
end

function ShowParadoxLoginButton()
	return not g_Pdx.account
end

function ShowParadoxConnectButton()
	return g_Pdx:CanLinkThirdParty() and g_Pdx.account and not g_Pdx:IsThirdPartyLinked()
end

function ShowParadoxLogOutButton()
	return g_Pdx.account
end

function ShowParadoxDisconnectButton()
	return g_Pdx.account and g_Pdx:CanLinkThirdParty() and g_Pdx:IsThirdPartyLinked()
end

function ShowParadoxLoginThirdPartyButton()
	return not g_Pdx.account and g_Pdx:IsThirdPartyLinked()
end

local function UpdateParadoxMenuObj()
	if g_ParadoxMenuContextObj then
		ObjModified(g_ParadoxMenuContextObj)
	end
end

OnMsg.PopsAutoLoginFailed = UpdateParadoxMenuObj
OnMsg.PopsLogin = UpdateParadoxMenuObj

function UIShowParadoxFeeds(container, bShow)
	if not container then
		local dlg = GetPreGameMainMenu()
		container = dlg and rawget(dlg.idContent, "idParadoxNews")
	end
	if container then
		if container:IsThreadRunning("FeedThread") then
			container:DeleteThread("FeedThread")
		end
		local gamepad_hint = container:ResolveId("idGamepadFeedHint")
		gamepad_hint:SetVisible(false)
		if bShow then
			container:CreateThread("FeedThread", function()
				local text_ctrl = container:ResolveId("idNews")
				local image_ctrl = container:ResolveId("idImage")
				local gamepad_hint = container:ResolveId("idGamepadFeedHint")
				local button = container:ResolveId("idLinkButton") or container
				gamepad_hint:SetImage(GetPlatformSpecificImagePath("RB"))
				if not g_ParadoxFeedItems then
					WaitMsg("ParadoxFeedLoaded", 60000)
				end
				local i = -1
				while true do
					local count = g_ParadoxFeedItems and #g_ParadoxFeedItems or 0
					container:SetVisible(count > 0)
					if count > 0 then
						i = i + 1
						local idx = i % count + 1
						local entry = g_ParadoxFeedItems[idx]

						local is_link = entry.url or false
						gamepad_hint:SetVisible(is_link and IsUIStyleUsingGamepad())
						button.OnPress = function()
							if is_link then
								if entry.url then
									if g_BrazeSession then
										g_BrazeSession:QueueCardEvent(entry.id, "click")
										g_BrazeSession:QueueCustomEvent("clicked_cc_launcher", {
											cc_click_tracked = entry.cc_click_tracked
										})
									end
									OpenUrl(entry.url)
								end
							end
						end
						button:SetHandleMouse(is_link)
						container:SetHandleMouse(is_link)
						text_ctrl:SetText(entry.title)
						image_ctrl:SetImage(entry.img or "UI/CommonNew/mm_space_race.tga")
						if g_BrazeSession then
							g_BrazeSession:QueueCardEvent(entry.id, "view", "unique_per_session")
						end
						WaitMsg("ParadoxFeedLoaded", Max(1000, entry.delay))
					else
						WaitMsg("ParadoxFeedLoaded", 5000)
					end
				end
			end)
		end
	end
end

function TogglePGMainMenuButtons(bShow)
	local dlg = GetPreGameMainMenu()
	local content = dlg and dlg.idContent
	if content then
		content.idBottomButtons:SetVisible(bShow)
		content.idMenuBar:SetVisible(bShow)
	end
end

---- SignUp ----
local months = {T(578371207412, "January"),T(921498210614, "February"),T(362936061088, "March"),T(312243200031, "April"),T(162430436539, "May"),T(270426856786, "June"),T(950078250313, "July"),T(803642038438, "August"),T(200494111580, "September"),T(291382346011, "October"),T(459892018917, "November"),T(859856052278, "December")}
function PDXAccountFillBirthDataCombos(self)
	--day:1-31, month:January_December (translated), Year:1900-Current
	local items = {}
	items[1] = {name = _InternalTranslate(T(451907545292, "Day")), id = ""}
	for i=1, 31 do
		items[#items + 1] = {name = tostring(i), id = i}
	end
	self:ResolveId("idDay").idCombo:SetItems(items)
	items = {}
	items[1] = {name = _InternalTranslate(T(839250907921, "Month")), id = ""}
	for i=1, #months do
		items[#items+1] = {name = _InternalTranslate(months[i]), id = i}
	end
	self:ResolveId("idMonth").idCombo:SetItems(items)
	items = {}
	local start = tonumber(os.date("%Y"))
	items[1] = {name = _InternalTranslate(T(500198692449, "Year")), id = ""}
	for i = start, 1900, -1 do
		items[#items + 1] = {name = tostring(i), id = i}
	end
	self:ResolveId("idYear").idCombo:SetItems(items)
end