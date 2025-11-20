DefineClass.DepositRevealer = {
	__parents = { "Object" },
	
	properties = {
		{ id = "scan_range", name = "Scan Range", editor = "number", default = 10000,  help = "Range at which deposits are revealed" },
		{ id = "active_environment", name = "Active Environment", editor = "text", default = "Underground",  help = "Environment to reveal deposits in" },
	},
}

function DepositRevealer:RemoveFromLabels()
	self.city:RemoveFromLabel("DepositRevealer", self)
end

function DepositRevealer:AddToLabels()
	self.city:AddToLabel("DepositRevealer", self)
end

function RevealerUpdate(self, map, environment)
	if self.active_environment == "" or environment == self.active_environment then
		local scan_pos = self:GetPos()
		RevealDepositsInRange(map, scan_pos, self.scan_range)
		local deposits = map:MapForEach(scan_pos, self.scan_range, "ExplorableObject", function(obj)
			if not obj.revealed then
				obj:SetRevealed(true)
			end
		end)
		
		local function ShowHint(hint_name, object_type)
			if HintsEnabled and not g_ActiveHints[hint_name] then
				local found_objects = map:MapCount(scan_pos, self.scan_range, object_type)
				if found_objects > 0 then
					HintTrigger(hint_name)
				end
			end
		end
		
		ShowHint("HintCaveIns", "CaveInRubble")
		ShowHint("HintCollapsedTunnel", "TunnelBlockerRubble")
	end
end

MapGameTimeRepeat("DepositRevealer", 5000, function(dt, map)
	local total_delay = 5000
	local city = map.City
	local environment = map.mapdata.Environment
	if city then
		local deposit_revealers = table.copy(city.labels.DepositRevealer)
		local num_deposits = #deposit_revealers
		for i, revealer in ipairs(deposit_revealers) do
			if IsValid(revealer) then
				RevealerUpdate(revealer, map, environment)
			end
			Sleep( (i+1)*total_delay/num_deposits - i*total_delay/num_deposits )
		end
	end
end, HasGameLogic)
