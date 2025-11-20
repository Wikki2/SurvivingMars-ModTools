-- Bug Report project specific properties
if Platform.steam and SteamGetAppId and SteamGetAppId() == 3215060 then
	Platform.beta = true
end

config.MantisProjectID = "47"
config.MantisProjectIDExternal = "50"

const.DefaultReporter = 81

const.DefaultBugPriority = "normal"
const.BugPriorityNames = {"none", "low", "normal", "high", "urgent", "immediate" }
const.BugPriorityValues = {
	none = 10,
	low = 20,
	normal = 30,
	high = 40,
	urgent = 50,
	immediate = 60,
}


-- ATTN: although these have ids in mantis, they are referenced by name, make sure these are the same as in mantis
const.TargetVersions = { 
	"MS06 - 15 Sep 2025 - Day1 Patch",
}
