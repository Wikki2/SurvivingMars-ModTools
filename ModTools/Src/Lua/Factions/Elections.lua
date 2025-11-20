function OpenElections(context, mode, alt)
	if g_FactionsHolder then
		g_FactionsHolder:RecalcFactionsApproval()
	end
	local ui = GetInGameInterface()
	if not ui:IsInMode("selection") and not ui:IsInMode("overview") then
		ui:SetMode("selection") -- make sure there is no other dialog mode open
	end
	local dlg
	if alt and Platform.developer then
		dlg = OpenDialog("Elections", nil, context or {})
		if mode and mode ~= "" then
			dlg:SetMode(mode)
		end
		
		local mode_dlg = GetInGameInterfaceModeDlg()
		mode_dlg:SetParent(dlg)
	else
		dlg = OpenDialog("PoliticsDlg", nil, context or {})
		if mode and mode ~= "" then
			dlg:SetMode(mode)
		end
	end
	
	return dlg
end

function CloseElections()
	CloseDialog("Elections")
	CloseDialog("PoliticsDlg")
end

DefineClass.FactionListTarget = {
	__parents = { "TerminalTarget" },
	terminal_target_priority = 10000000,
	parent = false,
}

function FactionListTarget:MouseEvent(event, pt, button, ...)
	if event == "OnMouseButtonUp" or event == "OnMouseButtonDown" then
		if self.parent:MouseInWindow(pt) then
			self.parent[event](self.parent, pt, button)
		elseif next(self.parent:GetSelection()) then
			self.parent:SetSelection(false)
		end
	end
	
	return "continue"
end

local UIL = UIL
local rad_to_min = 3437.75
local floor = math.floor
local ceil = math.ceil

DefineClass.XSeatsCtrl = {
	__parents = { "XControl" },

	seats = false,
	seats_per_party = false,
	
	-- radius
	radius = 115,
	init_radius = 115,
	radius_increment = 16,
	readjust_tries_radius = 60,
	radius_increment_on_retry = 1,
	
	-- seats dist
	dist_between_seats = 16,
	init_dist_between_seats = 16,
	readjust_tries_dist = 4,
	dist_increment_on_retry = 1,
	
	-- circumference reduction
	c_half_reduction_init = 0,
	c_half_reduction = 0,
	readjust_c_half_tries = 6,
}

function XSeatsCtrl:Init(parent, context)
	if not context then return end
	
	self.seats = context.seats
	self.seats_per_party = context.seats_per_party
	self.test_scale = context.test_scale --todo: remove
end

-- todo: on resize window reset the retries?

function XSeatsCtrl:DrawContent()
	local readjust_tries_radius = self.readjust_tries_radius
	local readjust_tries_dist = self.readjust_tries_dist
	local readjust_c_half_tries = self.readjust_c_half_tries
	
	::retry::
	local scale = self.test_scale or Clamp(floor((GetUIScale() + 50) / 100) * 100, 500, 1800)
	if readjust_tries_radius == 0 and readjust_tries_dist == 0 then
		if readjust_c_half_tries == 0 then
			self.c_half_reduction = self.c_half_reduction_init
			assert(false, string.format("Failed at seats: %d", self.seats))
		end
		self.radius = self.init_radius
		self.dist_between_seats = self.init_dist_between_seats
	end

	local radius = MulDivRound(self.radius, scale, 1000)
	local dist_between_seats = MulDivRound(self.dist_between_seats, scale, 1000)
	local center = point(self.box:maxx() - self.last_max_width / 2, self.box:maxy() - MulDivRound(15, scale, 1000))
	
	local seats = self.seats
	local rows = {}
	local row = 0
	
	while seats > 0 do
		local c_half = radius * const.pi - self.c_half_reduction
		local full_seats = floor(c_half / dist_between_seats)
		local row_seats = Min(full_seats, seats)
		local leftover_dist = (c_half - (row_seats - 1) * dist_between_seats)
		local dist_between_seats_offset = leftover_dist / row_seats
		if full_seats ~= row_seats and (seats - row_seats) == 0 and (dist_between_seats_offset + dist_between_seats) <= MulDivRound(21, scale, 1000) then
			dist_between_seats = dist_between_seats + dist_between_seats_offset
		elseif full_seats ~= row_seats and (seats - row_seats) == 0 then
			if readjust_tries_radius > 0 then
				self.radius = self.radius + self.radius_increment_on_retry
				readjust_tries_radius = readjust_tries_radius - 1
				goto retry
			elseif readjust_tries_dist > 0 then
				self.radius = self.init_radius
				self.dist_between_seats = self.dist_between_seats + self.dist_increment_on_retry
				readjust_tries_dist = readjust_tries_dist - 1
				goto retry
			elseif readjust_c_half_tries > 0 then
				self.c_half_reduction = readjust_c_half_tries * dist_between_seats * 2
				readjust_c_half_tries = readjust_c_half_tries - 1
				readjust_tries_radius = self.readjust_tries_radius
				readjust_tries_dist = self.readjust_tries_dist
				self.radius = self.init_radius
				self.dist_between_seats = self.init_dist_between_seats
				goto retry
			end
		end
			
		row = row + 1	
		local leftover_dist = (c_half - (row_seats - 1) * dist_between_seats)
		local dist_between_seats_offset = leftover_dist > 0 and (leftover_dist / full_seats) or 0
		local starting_angle = ((self.c_half_reduction / 2.0) / radius) * rad_to_min
		for seat_i = 0, row_seats -1 do
			local seat_angle = -10800 + ceil(starting_angle + (seat_i * ((dist_between_seats + dist_between_seats_offset) * 1.0 / radius)) * rad_to_min)
			local x = center:x() + MulDivRound(radius, cos(seat_angle), 4096)
			local y = center:y() + MulDivRound(radius, sin(seat_angle), 4096)
			rows[row] = table.create_add(rows[row], {pos = point(x, y), angle = seat_angle})
		end
		seats = seats - row_seats
		radius = radius + MulDivRound(self.radius_increment, scale, 1000)
	end
	
	for _, row_seats in ipairs(rows) do
		for _, seat in ipairs(row_seats) do
			local img_size = MulDivRound(24, scale, 1000)
			UIL.DrawImage("UI/HUDRemaster/ma_circle_1.png", box(seat.pos - img_size / 2, seat.pos + img_size / 2), box(0, 0, 32, 32), RGB(255, 255, 255))
		end
	end
	
	local sorted_parties = table.copy(self.seats_per_party)
	table.sort(sorted_parties, function(a, b) return a.seats < b.seats end)
	
	local remaining_seats = self.seats
	local rows_first_free_seat = {}
	local parties_center_angle = {}
	for party_i, party_data in ipairs(sorted_parties) do
		local party_name = party_data.name
		local color = party_data.color1
		local party_size = party_data.seats
		local party_perc = party_size * 1.0 / remaining_seats
		local unallocated_party_members = party_size
		local tries = 0
		while unallocated_party_members > 0 do
			assert(tries < 100, "infinite loop", self.seats, self.seats_per_party)
			tries = tries + 1
			if tries == 0 then print("failed") end
			for row_i, row_seats in (unallocated_party_members ~= party_size and ipairs or ipairs)(rows) do
				local row_size = #row_seats
				local row_first_free_seat = rows_first_free_seat[row_i] or 1
				if row_first_free_seat <= row_size and unallocated_party_members > 0 and (row_i ~= 1 or unallocated_party_members == party_size) then
					local remaining_free_seats =  row_size - row_first_free_seat + 1
					local party_seats_on_row = Clamp(tries > 1 and 1 or floor(party_perc * remaining_free_seats), 1, Min(unallocated_party_members, remaining_free_seats))
					unallocated_party_members = unallocated_party_members - party_seats_on_row
					remaining_seats = remaining_seats - party_seats_on_row
					assert(unallocated_party_members >= 0)
					
					local last_seat_of_party = row_first_free_seat + party_seats_on_row - 1
					rows_first_free_seat[row_i] = row_first_free_seat + party_seats_on_row
					local middle_seat_first_row = row_i == 1 and (row_first_free_seat + (last_seat_of_party - row_first_free_seat) / 2)
					
					for seat_i = row_first_free_seat, last_seat_of_party do
						local seat_pos = row_seats[seat_i].pos
						local img_size = MulDivRound(16, scale, 1000)
						UIL.DrawImage("UI/HUDRemaster/ma_circle_2.png", box(seat_pos - img_size / 2, seat_pos + img_size / 2), box(0, 0, 32, 32), color)
						if middle_seat_first_row == seat_i then
							parties_center_angle[party_i] = row_seats[seat_i].angle
						end
					end
				end
			end
		end
	end
	
	if self.seats < 50 and #parties_center_angle > 1 then
		for i = 1, #parties_center_angle do
			local angles_offset = self.seats < 20 and (15 * 60) or 0
			local start_angle = rows[1][1].angle - angles_offset
			local end_angle = rows[1][#rows[1]].angle + angles_offset 
			parties_center_angle[i] = ((i - 1) * ((end_angle - start_angle) / (#parties_center_angle - 1)) + start_angle)
		end
	end
	
	local last_hex_pos
	local min_y = MulDivRound(38, scale, 1000)
	local party_sizes_list = {}
	for party_i = 1, #sorted_parties do
		local angle = parties_center_angle[party_i] 
		if not angle then
			goto next_party
		end
		local name = sorted_parties[party_i].name
		local color = sorted_parties[party_i].color2 or sorted_parties[party_i].color1
		local rad_for_hex = radius + MulDivRound(20, scale, 1000) + (self.seats < 50 and MulDivRound(50, scale, 1000) or 0)
		::readjust_y_pos::
		local hex_pos = point(center:x() + MulDivRound(rad_for_hex, cos(angle), 4096), center:y() + MulDivRound(rad_for_hex, sin(angle), 4096))
		if self.seats < 50 and #parties_center_angle == 5 then
			if party_i == 2 then
				hex_pos = hex_pos + MulDivRound(point(-5, 15), scale, 1000)
			end
			if party_i == 4 then
				hex_pos = hex_pos + MulDivRound(point(-5, 15), scale, 1000)
			end
			if party_i == 3 then
				hex_pos = hex_pos + MulDivRound(point(0, -15), scale, 1000)
			end
		end
		if self.seats >= 50 and angle < (-10800 / 2) and parties_center_angle[party_i - 1] then
			if hex_pos:y() + min_y > last_hex_pos:y() then
				angle = angle + 5 * 60
				goto readjust_y_pos
			end
		elseif self.seats >= 50 and parties_center_angle[party_i - 1] and parties_center_angle[party_i - 1] >= (-10800 / 2) then
			if hex_pos:y() - min_y < last_hex_pos:y() then
				angle = angle + 5 * 60
				goto readjust_y_pos
			end
		end
		
		parties_center_angle[party_i] = angle
		last_hex_pos = hex_pos
		local background_hex_box_half = MulDivRound(point(32, 37), scale, 1000)
		local foreground_hex_box_half = MulDivRound(point(29, 34), scale, 1000)
		local seat_number = tostring(sorted_parties[party_i].seats)
		local id_seat_font, height = TextStyles.PGTitle3:GetFontIdHeightBaseline()
		height = MulDivRound(height, scale, 1000)
		local width = UIL.MeasureText(seat_number, id_seat_font)
		height = height / 2
		width = width / 2
		local text_width, text_height = width, height
		local party_name = name
		local id_faction_font
		id_faction_font, height = TextStyles.FactionName:GetFontIdHeightBaseline()
		height = MulDivRound(height, scale, 1000)
		width = UIL.MeasureText(party_name, id_faction_font)
		height = height / 2
		local box_padding = MulDivRound(8, scale, 1000)
		width = width / 2 
		local minb, maxb, mint, maxt
		local offset_x, offset_y = MulDivRound(32, scale, 1000), MulDivRound(15, scale, 1000)
		local box_add_x = MulDivRound(10, scale, 1000)
		local margin_of_error = 100
		if  angle < (-10800 / 2) - margin_of_error then
			minb = hex_pos - point(offset_x + width * 2, offset_y) - point(box_padding * 2, box_padding)
			maxb = hex_pos - point(offset_x, -offset_y) + point(box_add_x, box_padding)
			mint = hex_pos - point(offset_x + width * 2, height) - point(box_padding, 0)
			maxt = hex_pos - point(offset_x, -height) - point(box_padding, 0)
		else
			minb = hex_pos + point(offset_x, -offset_y) - point(box_add_x, box_padding)
			maxb = hex_pos + point(offset_x + width * 2, offset_y) + point(box_padding * 2, box_padding)
			mint = hex_pos + point(offset_x, -height) + point(box_padding, 0)
			maxt = hex_pos + point(offset_x+ width * 2, height) - point(box_padding, 0)
		end
		local party_id = sorted_parties[party_i].id
		table.insert(party_sizes_list, {
			id = party_id,
			draw_func = function()
				local selected = party_id == FocusedFactionId or party_id == RolloveredFactionId
				UIL.DrawSolidRect(box(minb, maxb), RGBA(21, 34, 56, 179))
				UIL.DrawImage("UI/CommonRemaster/f_number_hex.png", box(hex_pos - background_hex_box_half, hex_pos + background_hex_box_half), box(0, 0, 64, 74), selected and const.GameColorA or RGB(64,54,52))
				UIL.DrawImage("UI/CommonRemaster/f_number_hex.png", box(hex_pos - foreground_hex_box_half, hex_pos + foreground_hex_box_half), box(0, 0, 64, 74), color)
				UIL.StretchTextSDF(seat_number, box(hex_pos - point(text_width, height), hex_pos + point(text_width, height)), id_seat_font , "base_color", const.GameColorA, "glow_color", RGBA(0,0,0, 38), "glow_size", 3)
				UIL.StretchTextSDF(party_name, box(mint, maxt), id_faction_font , "base_color", selected and const.GameColorA or const.GameColorJ, "glow_color", RGBA(0,0,0, 38), "glow_size", 3)
			end
		})

		::next_party::
	end
	
	-- draw focused/rollovered faction first
	for _, id in ipairs({ FocusedFactionId, RolloveredFactionId }) do
		local idx = table.find(party_sizes_list, "id", id)
		if idx then
			local party_size_entry = table.remove(party_sizes_list, idx)
			table.insert(party_sizes_list, party_size_entry)
		end
	end

	for _, party_size_entry in ipairs(party_sizes_list) do
		party_size_entry.draw_func()
	end
end

if Libs.DevToolsPublic then

MapVar("XSeatsCtrlTest", false)

function TestXSeatsCtrl(seats, test_scale)
	local ctrl = CurrentMap.XSeatsCtrlTest
	if ctrl then
		ctrl:Close()
		ctrl = false
	end
	ctrl = XTemplateSpawn("XWindow")
	ctrl:SetMinWidth(584)
	ctrl:SetMinHeight(292)
	ctrl:SetMaxWidth(584)
	ctrl:SetMaxHeight(292)
	ctrl:SetHAlign("center")
	ctrl:SetVAlign("center")
	ctrl:SetId("idTest")
	XTemplateSpawn("XSeatsCtrl", ctrl, nil, { seats = seats, seats_per_party = split_number(seats), test_scale = test_scale })
	ctrl:Open()
	CurrentMap.XSeatsCtrlTest = ctrl
end

function split_number(N)
    local breakpoints = {}
    
    -- Generate 4 unique random breakpoints
    for i = 1, 4 do
        local rand
        repeat
            rand = AsyncRand(1, N - 1)
        until not breakpoints[rand]  -- Ensure uniqueness
        table.insert(breakpoints, rand)
    end
    
    table.sort(breakpoints)  -- Sort the breakpoints

    -- Compute segment sizes
    local parts = { { seats = breakpoints[1], color = RandColor(1), name = "Faction" } }
    for i = 2, 4 do
		local size = breakpoints[i] - breakpoints[i-1]
		table.insert(parts, { seats = size, name = "Faction", color = RandColor(size) })
    end
	local size = N - breakpoints[4]
	table.insert(parts, {seats = size, name = "Faction", color = RandColor(size) })  -- Last segment

	return parts
end

function TestSeatsArrangement(min, max)
	local test_scale = 500
	local seats = Max(min or 52, 5)
	CreateRealTimeThread(function()
		print("start test")
		while test_scale <= 1800 do
			while seats <= (max or 500) do
				TestXSeatsCtrl(seats, test_scale)
				Sleep(100)
				seats = seats + 1
			end
			test_scale = test_scale + 100
			seats = Max(min or 52, 5)
			print("scale set to: ", test_scale)
		end
		print("test completed")
	end)
end

end

if FirstLoad then
	RolloveredFactionId = false
	FocusedFactionId = false
end

function UpdateVotePredictionUI(ctrl, votes, show_breakdown)
	local dlg = GetDialog(ctrl)
	local contentCtrl = dlg and dlg:ResolveId("idContent")
	if not contentCtrl then return end
	
	local voteBar = contentCtrl:ResolveId("idVoteBar")
	if not voteBar then return end
	local voteBarDec = contentCtrl:ResolveId("idVoteBarDecoration")
	local forCtrl = contentCtrl:ResolveId("idFor")
	local hesitantCtrl = contentCtrl:ResolveId("idHesitant")
	local againstCtrl = contentCtrl:ResolveId("idAgainst")
	local votes = votes
	
	voteBar.idSectionFrame1.value = votes.support_perc
	voteBar.idSectionFrame2.value = votes.abstain_perc
	voteBar.idSectionFrame3.value = votes.against_perc
	voteBarDec.idSectionFrame1.value = votes.support_perc
	voteBarDec.idSectionFrame2.value = votes.abstain_perc
	voteBarDec.idSectionFrame3.value = votes.against_perc
	voteBar:InvalidateLayout()
	voteBarDec:InvalidateLayout()
	voteBar:InvalidateMeasure()
	voteBarDec:InvalidateMeasure()
	
	forCtrl:SetText(T{818508340195, "<u(num)><color 168 183 201>FOR</color>", num = show_breakdown and votes.support .. " " or "" })
	hesitantCtrl:SetText(T{965391153004, "<u(num)><color 168 183 201>MAYBE</color>", num = show_breakdown and votes.abstain .. " " or ""})
	againstCtrl:SetText(T{825001971060, "<u(num)><color 168 183 201>AGAINST</color>", num = show_breakdown and votes.against .. " " or ""})
end

if FirstLoad then
	FactionCardInfoPopup = false
end

function OpenFactionCardInfo(faction_card_ctrl)
	if FactionCardInfoPopup then
		CloseFactionCardInfo()
	end
	
	local dlg = GetDialog(faction_card_ctrl)
	dlg = dlg and dlg.idRightWindow and dlg.idRightWindow.idRightSideDlg
	if dlg then
		dlg:SetTransparency(153)
	end
	FactionCardInfoPopup = FactionCardInfo:new({}, faction_card_ctrl.desktop:GetModalWindow() or faction_card_ctrl.desktop, faction_card_ctrl.context)
	FactionCardInfoPopup.context = faction_card_ctrl.context
	FactionCardInfoPopup:SetAnchor(faction_card_ctrl.box)
	FactionCardInfoPopup:Open()
end

function CloseFactionCardInfo()
	if FactionCardInfoPopup then
		FactionCardInfoPopup:Close()
		FactionCardInfoPopup = false
		local dlg = GetDialog("PoliticsDlg")
		dlg = dlg and dlg.idRightWindow and dlg.idRightWindow.idRightSideDlg
		if dlg then
			dlg:SetTransparency(0)
		end
	end
end

function DimLawPoliciesUI(dim)
	local dlg = GetDialog("PoliticsDlg")
	if dlg then
		dlg:ResolveId("idModeContent"):SetTransparency(dim and 153 or 0)
		dlg:ResolveId("idRightWindow"):SetTransparency(dim and 153 or 0)
	end
end

function OnMsg.PopupNotificationBegin(popup)
	if popup and popup.context and popup.context.id == "Negotiations" then
		DimLawPoliciesUI(true)
	end
end

function GetFactionsOpinions(law_id)
	local law_def = LawDefs[law_id]
	if not law_def or not g_FactionsHolder then return end
	
	local res = {}
	for _, like in ipairs(law_def.FactionLikes) do
		local faction_id = like.Faction
		if g_FactionsHolder.active_factions[faction_id] then
			local explanation = like.Explanation
			if explanation and explanation ~= "" and like.Value > 0 then
				res.likes = table.create_add(res.likes, { faction = faction_id, explanation = explanation })
			elseif explanation and explanation ~= "" and like.Value < 0 then
				res.dislikes = table.create_add(res.dislikes, { faction = faction_id, explanation = explanation })
			end
		end
	end
	
	return res
end

function GetVoteRolloverText(law_def)
	if not law_def or not g_Legislature then return end
	
	local votes = g_Legislature:CountVotesTotal(law_def.id, false, "maybe")
	local text
	
	if ActiveLaws[law_def.id] then
		return T(263943867206, "Law is already active.")
	end
	
	local abstain = MulDivRound(votes.abstain or 0, 75, 100)
	if ActiveLaws and next(ActiveLaws) and ActiveLaws["Policy_AssemblyType_Consulting"] then
		text = T(704842299952, "The Assembly has only consulting power and the law will be enacted without a vote.")
	else
		if votes.support > votes.against + abstain then
			text = T(933662413142, "Most factions support this law. <newline>It’s expected to pass without much resistance.")
		elseif votes.against > votes.support + abstain then
			text = T(693005379268, "This law faces broad opposition.<newline>You should use Negotiate for a chance of passing it.")
		else
			text = T(454655751521, "Faction support is mixed. <newline>You could use Negotiate to win over more support.")
		end
	end
	return text
end

if Libs.DevToolsPublic then

function GetActualVoteBreakdown(law_id)
	if not g_Legislature or not law_id then return end
	
	local votes = g_Legislature and g_Legislature:CountVotes(law_id)
	local text = { Untranslated("<style DevVoteBreakdown>Actual vote breakdown(dev):</style>") }
	for faction_id, faction_votes in pairs(not ActiveLaws[law_id] and votes) do
		if g_FactionsHolder.active_factions[faction_id] and not ActiveLaws.Policy_AssemblyType_Consulting then
			local faction_name = FactionDefs[faction_id].short_name
			local for_num = (faction_votes.support or 0) + (faction_votes.maybe_support or 0)
			local abstain_num = (faction_votes.abstain or 0) + (faction_votes.maybe_abstain or 0)
			local against_num = (faction_votes.against or 0) + (faction_votes.maybe_against or 0)
			table.insert(text, Untranslated{"<style DevVoteBreakdown><left><em><faction_name></em><right><u(for_num)> <em>for</em> <u(abstain)> <em>abstain</em> <u(against)> <em>against</em><left></style>",
				faction_name = faction_name,
				for_num = string.format("%3d", for_num),
				abstain = string.format("%3d", abstain_num),
				against = string.format("%3d", against_num),
			})
		end
	end
	return text
end

end