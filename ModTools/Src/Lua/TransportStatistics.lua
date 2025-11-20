DefineClass.TransportStatistics= {
	__parents = { "PropertyObject" },
	spent_time_sum = 0.0,
	spent_time_values = false,
	visitors_per_day = 0,
	visitors_lifetime = 0,
	full_today = 0,
	full_yesterday = 0,
	trip_time = 0,
	last_reset = 0,
}

function TransportStatistics:InitStats()
	self.spent_time_values = {}
end

function TransportStatistics:DailyStatsReset(day)
	if not day or day ~= self.last_reset then
		self.last_reset = day or self.last_reset
		self.full_yesterday = self.full_today
		self.visitors_per_day = 0
		self.full_today = 0
	end
end

function TransportStatistics:IncreasePassengersCount()
	self.visitors_per_day = self.visitors_per_day + 1
	self.visitors_lifetime = self.visitors_lifetime + 1
end

function TransportStatistics:AddSpentTime(value)
	if #self.spent_time_values >= 20 then
		self.spent_time_sum = self.spent_time_sum - table.remove(self.spent_time_values, 1)
	end
	table.insert(self.spent_time_values, value)
	self.spent_time_sum = self.spent_time_sum + value
end

function TransportStatistics:GetSpentTimeAverage()
	return #self.spent_time_values == 0 and 0 or self.spent_time_sum / #self.spent_time_values
end

function TransportStatistics:GetSpentTimeAverageInHours()
	local spent_time = self:GetSpentTimeAverage()
	return spent_time > 0 and Untranslated(string.format("%.2f", spent_time / const.HourDuration)) or T(130, "N/A")
end

function TransportStatistics:GetTripTime()
	if not self.trip_time then
		return 0
	end
	return self.trip_time
end

function TransportStatistics:GetTripTimeInHours()
	local trip_time = self.trip_time + 0.0
	return trip_time > 0 and Untranslated(string.format("%.2f", trip_time / const.HourDuration)) or T(130, "N/A")
end