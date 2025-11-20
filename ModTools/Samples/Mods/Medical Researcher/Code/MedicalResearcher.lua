-- Medical buildings will generate 0.1 research points per day (value of 1000 = 1 research pt due to scale)
local points_per_day = 100
-- Note: remember to always check if you're overriding an already existing method!
function MedicalBuilding:BuildingUpdate(delta, day, hour)
	-- This effect should happen only with our commander profile
	local commander = GetCommanderProfile()
	if commander.name == "MedicalResearcher" then
		-- We should account for the interval of the BuildingUpdate() calls (usually 1 hour)
		-- Note: keep in mind that the calculations might fail for lower values of 'points_per_day' or 'delta' here
		local pts = MulDivRound(points_per_day, delta, const.DayDuration)
		-- We should also account for the building performance (in percent: 0-100%)
		pts = MulDivRound(pts, self.performance, 100)
		GrantResearchPoints(pts)
	end
end

--Add the generated research points to the research estimation (for UI purposes).
local old_CityGetEstimatedRP = City.GetEstimatedRP
function City:GetEstimatedRP(...)
	local total = old_CityGetEstimatedRP(self, ...)
	for _,med in ipairs(self.labels.MedicalBuilding or empty_table) do
		total = total + MulDivRound(points_per_day, med.performance, 100)
	end
	return total
end
