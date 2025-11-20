DefineClass.GameDeveloperBase = {
	__parents = { "ElectricityConsumer", "Workplace"},
	properties = {
		{ template = true, modifiable = true, id = "GameProgressPerDay", name = T(10330, "GP/Day"), editor = "number", category = "Other", default = 100000, help = "Game Progress Generated Per Day", scale = 1000 },
	},
	lifetime_game_progress = 0
}

GameVar("g_GameProgress", 0)
GameVar("g_CurrentGameTitle", false)

local GameTitles = {
	{ title = "Crusader Kings", version = 4 },
	{ title = "Europa Universalis", version = 6 },
	{ title = "Hearts of Iron", version = 5 },
	{ title = "Victoria", version = 4 },
	{ title = "Magicka", version = 3 },
}

local function GetGameTitle()
	local index = SessionRandom:Random(5) + 1
	local game = GameTitles[index]
	local title = T{game.title .. " " .. RomanNumeral(game.version)}
	game.version = game.version + 1
	return title
end

function GameDeveloperBase:GameInit()
	if not g_CurrentGameTitle then
		g_CurrentGameTitle = GetGameTitle()
	end
end

function GameDeveloperBase:GetCurrentGame()
	return g_CurrentGameTitle
end

function GameDeveloperBase:BuildingUpdate(dt, ...)
	if self.working then
		self:AddGameDevelopmentProgress(dt)
	end
end

function GameDeveloperBase:GetEstimatedDailyProduction()
	local total = 0
	local durations = const.DefaultWorkshiftDurations
	for i=1,#durations do
		total = total + self:ModifyValue(self:GetWorkshiftPerformance(i), "performance") * durations[i] * self.GameProgressPerDay
	end
	local pts = total / (100 * const.HoursPerDay)
	local res = 0
	local collaboration_loss = 0
	if self.working then 
		res = MulDivRound(pts, 100 - self:GetCollaborationLoss(), 100)
		collaboration_loss = pts - res
	end
	return res, collaboration_loss, pts
end

function GameDeveloperBase:GetEstimatedDailyLoss()
	local pts, loss, total = self:GetEstimatedDailyProduction()
	return loss
end

function GameDeveloperBase:GetEstimatedDailyTotal()
	local pts, loss, total = self:GetEstimatedDailyProduction()
	return total
end

function GameDeveloperBase:GetGameProgress()
	return MulDivRound(100, g_GameProgress, g_Consts.ProgressPointsPerGame)
end

function GameDeveloperBase:AddGameDevelopmentProgress(dt)
	if not self.working then return 0 end
	
	local points_to_add = MulDivRound(self.performance * self.GameProgressPerDay, dt, const.DayDuration * 100)
	
	points_to_add = MulDivRound(points_to_add, 100 - self:GetCollaborationLoss(), 100)
	
	g_GameProgress = g_GameProgress + points_to_add
	self.lifetime_game_progress = self.lifetime_game_progress + points_to_add
	
	if g_GameProgress >= g_Consts.ProgressPointsPerGame then
		self:PublishGame()
	end
end

function GameDeveloperBase:PublishGame()
	g_GameProgress = 0
	local funding
	if self.city:Random(100) < 5 then
		funding = (self.city:Random(11) + 15) * 100 * 1000000
	else
		funding = (self.city:Random(3) + 1) * 100 * 1000000		
	end
	RequestDataNotif(g_FundingReceived, "FundingOnGameReleaseGained", {reason = T{694916247451, "Game release funding: <funding(number)>", number = funding}, reason_icon = Resources.Funding.display_icon_1 }, self:GetMap(), "allow duplicate")	
	--AddOnScreenNotification("FundingOnGameReleaseGained", nil, {title = g_CurrentGameTitle, points = funding}, nil, self:GetMap())
	g_CurrentGameTitle = GetGameTitle()
	UIColony.funds:ChangeFunding(funding, "Building")
end

function GameDeveloperBase:GetCollaborationLoss()
	local blds = self.city.labels[self.class]
	local count = 1
	for i=1,#blds do
		local bld = blds[i]
		if bld ~= self and bld.working then
			count = count + 1
		end
	end
	return Min(g_Consts.MaxGameDevelopmentCollaborationLoss, (count - 1) * 10)
end