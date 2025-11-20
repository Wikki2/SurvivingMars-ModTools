DefineClass.TVStudioWorkshopDoorA = { __parents = {"Door"}, entity = "RealTVStudioCCP1DoorA", }
DefineClass.TVStudioWorkshopDoorB = { __parents = {"Door"}, entity = "RealTVStudioCCP1DoorB", }
DefineClass.TVStudioWorkshopDoorC = { __parents = {"Door"}, entity = "RealTVStudioCCP1DoorC", }

DefineClass.TVStudioWorkshop = {
    __parents = { "Workshop"},
    properties = {
        { template = true, modifiable = true, id = "ProgressPerDay", name = T(12828, "Progress/Day"), editor = "number", category = "TV Show Development", default = 100000, help = "TV Show Progress Generated Per Day", scale = 1000 },
        { template = true, modifiable = true, id = "BoostMaxGain", name = T(12829, "Multiplier Max Gain"), editor = "number", category = "TV Show Development", default = 15, help = ""},
        { template = true, modifiable = true, id = "BoostMinGain", name = T(12830, "Multiplier Min Gain"), editor = "number", category = "TV Show Development", default = 1, help = ""},
        { template = true, modifiable = true, id = "ChanceToEarnMaxGain", name = T(12831, "% Chance To Earn Max Gain"), editor = "number", category = "TV Show Development", default = 5, help = ""},
        { template = true, modifiable = true, id = "AmountMultiplier", name = T(12832, "Multiplier to increase the amount of points to finish a TV Show."), editor = "number", category = "TV Show Development", default = 2, help = ""},
    },
    flags = { efWalkable = false },
    lifetime_tvshow_progress = 0,
    lifetime_production = 0,
}

GameVar("g_TVShowProgress", 0)
GameVar("g_CurrentTVShowTitle", false)

local ShowTitles = {
	{ title = "Big Sisters", ep = 1},
    { title = "A Martian Family", ep = 1},
    { title = "The Gossip Dome", ep = 1},
    { title = "Escape Mars", ep = 1},
    { title = "Pimp My Drone", ep = 1},
    { title = "Transmartian Love Story", ep = 1},
    { title = "The Bachelor Mars", ep = 1},
    { title = "Martian Princess", ep = 1},
    { title = "Mars Game Night", ep = 1},
    { title = "Rare Metals Hunters", ep = 1}
}

local function GetShowTitle()
    local index = SessionRandom:Random(10) + 1
    local show  = ShowTitles[index]
    local title = T{show.title .. " Ep. " .. show.ep}
    show.ep = show.ep + 1

    return title
end

function TVStudioWorkshop:GameInit()
    if not g_CurrentTVShowTitle then
        g_CurrentTVShowTitle = GetShowTitle()
    end
end

function TVStudioWorkshop:GetCurrentShow()
    return g_CurrentTVShowTitle or ""
end

function TVStudioWorkshop:BuildingUpdate(dt, ...)
    if self.working then
        self:AddShowDevelopmentProgress(dt)
    end
end

function TVStudioWorkshop:GetEstimatedDailyProduction()
    local total = 0
    local durations = const.DefaultWorkshiftDurations
    for i=1, #durations do
        total = total + self:ModifyValue(self:GetWorkshiftPerformance(i), "performance") * durations[i] * self.ProgressPerDay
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

function TVStudioWorkshop:GetProgressPoints()
    return g_Consts.ProgressPointsPerTVShow * self.AmountMultiplier
end

function TVStudioWorkshop:GetEstimatedDailyLoss()
    local pts, loss, total = self:GetEstimatedDailyProduction()
    return loss
end

function TVStudioWorkshop:GetEstimatedDailyTotal()
    local pts, loss, total = self:GetEstimatedDailyProduction()
    return total
end

function TVStudioWorkshop:GetShowProgress()
    return MulDivRound(100, g_TVShowProgress, self:GetProgressPoints())
end

function TVStudioWorkshop:AddShowDevelopmentProgress(dt)
    if not self.working then return 0 end

    local points_to_add = MulDivRound(self.performance * self.ProgressPerDay, dt, const.DayDuration * 100)
    points_to_add = MulDivRound(points_to_add, 100 - self:GetCollaborationLoss(), 100)

    g_TVShowProgress = g_TVShowProgress + points_to_add
    self.lifetime_tvshow_progress = self.lifetime_tvshow_progress + points_to_add

    if g_TVShowProgress >= self:GetProgressPoints() then
        self:Broadcast()
    end
end

function TVStudioWorkshop:Broadcast()
    g_TVShowProgress = 0
    local funding

    if self.city:Random(100) < self.ChanceToEarnMaxGain then
        -- Max Gain
        funding = (self.city:Random(11) + self.BoostMaxGain) * 100 * 1000000
    else
        -- Min Gain
        funding = (self.city:Random(3) + self.BoostMinGain) * 100 * 1000000
    end

    self.lifetime_production = self.lifetime_production + funding 

    AddCustomOnScreenNotification("BroadcastOnEarth", 
        Untranslated(g_CurrentTVShowTitle), 
        T{566075080047, "New Broadcast! Funding received: <funding(points)>", { points = funding } }, 
        "UI/IconsRemaster/Notifications/funding.tga", nil, { close_on_read = true } , self:GetMap()
    )

    g_CurrentTVShowTitle = GetShowTitle()
    UIColony.funds:ChangeFunding(funding, "building")
end

function TVStudioWorkshop:GetCollaborationLoss()
    local blds = self.city.labels[self.class]
    local count = 1

    for i=1, #blds do
        local bld = blds[i]
        if bld ~= self and bld.working then
            count = count + 1
        end
    end

    return Min(g_Consts.MaxTVShowDevelopmentCollaborationLoss, (count - 1) * 10)
end

function TVStudioWorkshop:GetLifetimeProduction()
    return self.lifetime_production
end

-- Cheats
function TVStudioWorkshop:CheatAddProgressPoints()
    g_TVShowProgress =  g_TVShowProgress + 5000
end

function TVStudioWorkshop:CheatResetShowProgress()
    g_TVShowProgress =  0
end