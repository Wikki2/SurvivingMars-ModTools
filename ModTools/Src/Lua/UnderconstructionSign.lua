DefineClass.UnderconstructionSign = {
	__parents = { "BuildingEntityClass", "ComponentCustomData"},
	entity = "UnderconstructionSignCCP3",
	is_broken = false,
	broken = RGB(255, 0, 0),
	constructing = RGB(0, 255, 0),
	blocked = RGB(0, 0, 255),
	default = RGBA(100, 100, 100, 0)
}

function UnderconstructionSign:SetConstructing(grid)
	if not self.is_broken then
		local q, r = WorldToHex(self:GetPos())
		local object_hex_grid = grid or CurrentMap.object_hex_grid
		if object_hex_grid:GetObject(q, r, "TrackGridElement") then
			self:SetColorModifier(self.default)
		else
			self:SetColorModifier(self.constructing)
		end
	end
end

function UnderconstructionSign:SetDefault()
	if not self.is_broken then
		self:SetColorModifier(self.default)
	end
end

function UnderconstructionSign:SetBlocked()
	if not self.is_broken then
		self:SetColorModifier(self.blocked)
	end
end

function UnderconstructionSign:SetBroken(is_broken)
	self.is_broken = is_broken
	self:SetColorModifier(is_broken and self.broken or self.default)
	self:SetVisible(is_broken)
end

function PlaceUnderconstructionSigns(station)	
	for i = 0, 4 do
		local spot = -1
		if station:HasSpot("Sign"..i) then
			spot = station:GetSpotBeginIndex("Sign" .. i)
		end
		if spot > 0 then
			local sign = PlaceObjectIn("UnderconstructionSign", station)
			station:Attach(sign, spot)
			local el = station:GetConnectorElement(i)
			if el and not el.track_obj and #el.track_obj.elements > 1 then
				sign:SetVisibile(false)
			end
		end
	end
end

local function GetSign(station, track)
	if IsValid(station) and track then
		local idx = station:GetConnectionSpot(track)
		local spot = station:GetSpotBeginIndex("Sign" .. idx)
		local signs = station:GetAttaches("UnderconstructionSign")
		for _, sign in pairs(signs) do
			if sign:GetAttachSpot() == spot then
				return sign
			end
		end
	end
end

local last_station = false

function OnMsg.TrackConstruction(active)
	last_station = false
	for _, station in ipairs(UICity.labels.Station) do 
		local signs = station:GetAttaches("UnderconstructionSign")
		for _, sign in ipairs(signs) do
			if active then
				sign:SetConstructing()
			else
				sign:SetDefault()
			end
		end
	end
end

function OnMsg.StationsConnected(station1, station2, track)
	local sign1 = GetSign(station1, track)
	if sign1 then
		sign1:SetVisible(false)
	end
	local sign2 = GetSign(station2, track)
	if sign2 then
		sign2:SetVisible(false)
	end
end

function OnMsg.StationsDisconnected(station1, station2, track)
	local sign1 = GetSign(station1, track)
	if sign1 then
		sign1:SetVisible(true)
		sign1.is_broken = false
	end
	local sign2 = GetSign(station2, track)
	if sign2 then
		sign2:SetVisible(true)
		sign2.is_broken = false
	end
end

function OnMsg.TrackBroken(track, is_broken)
	local sign1 = GetSign(track:GetStartStation(), track)
	if sign1 then
		sign1:SetBroken(is_broken)
	end
	local sign2 = GetSign(track:GetEndStation(), track)
	if sign2 then
		sign2:SetBroken(is_broken)
	end
end

function OnMsg.ConstructionSitePlaced(site)
	if IsKindOf(site, "TrackConstructionSite") and site.station then
		local station = site.station
		if IsKindOf(station, "Station") and IsValid(station) then
			local idx = station:GetTrackConnectionSpot(site.q, site.r, "Sign")
			local spot = station:GetSpotBeginIndex("Sign" .. idx)
			local signs = station:GetAttaches("UnderconstructionSign")
			for _, sign in pairs(signs) do
				if sign:GetAttachSpot() == spot then
					return sign:SetDefault()
				end
			end
		end
	end
end

function RefreshStationSigns(point, grid)
	CreateRealTimeThread(function()
		local station
		if point and not last_station then
			local q, r = WorldToHex(point)
			station = grid:GetObject(q, r, "Station")
		end
		if point and not station then
			return
		end
		last_station = station or last_station
		if last_station then
			local signs = last_station:GetAttaches("UnderconstructionSign")
			for _, sign in pairs(signs) do
				if station then
					sign:SetBlocked()
				else
					sign:SetConstructing(grid)
				end
			end
			last_station = station
		end
	end)
end