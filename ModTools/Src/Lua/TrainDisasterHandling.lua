function HandleTrainOnBrokenTrack(track, element, train)
	while #track.elements_under_construction > 0 do
		train.exclude_from_stats = true
		if element.broken then --element may become broken while in the loop
			for _, colonist in pairs(train.units) do
				if train:Random(100) < (UIColony:IsTechResearched("SafeTransport") and 20 or 80) then
					colonist.dying = true
					colonist.dying_reason = "train_crash"
					colonist:SetCommand("Die", "train_crash")
				else
					colonist:SetCommand("Idle")
				end
			end
			train:DestroySilent()
			table.remove_entry(track.assigned_vehicles, train)
			return true
		end
		ColonistsSuffocateOnTrain(train, true)
		WaitMsg("TrackBroken", const.HourDuration)
	end
	ColonistsSuffocateOnTrain(train, false)
	return false
end

function ColonistsSuffocateOnTrain(train, affect)
	if not affect and not train.suffocate then
		return
	end
	if affect and (GetAtmosphereBreathable(train:GetMap()) or train.suffocate) then
		return
	end
	train.suffocate = affect
	for _, colonist in pairs(train.units) do
		colonist.outside_start = affect and (colonist.outside_start or GameTime())
	end
end

function RemoveDeadFromTransport(colonist)
	local tt = colonist.transport_ticket
	if tt then
		if tt.src_station then
			table.remove_entry(colonist.transport_ticket.src_station.units, colonist)
			table.remove_entry(colonist.transport_ticket.src_station.colonists_inbound, colonist)
			table.remove_entry(colonist.transport_ticket.src_station.waiting_for_train, colonist)
		end
		if tt.vehicle then
			table.remove_entry(colonist.transport_ticket.vehicle.units, colonist)
			colonist:SetVisible(false) --better no body left behind or it floats at track level
		end
	end
end

local vanilla_ViewAndSelectObject = ViewAndSelectObject
function ViewAndSelectObject(obj)
	if IsKindOf(obj, "TrackBase") and obj.repair_cgs and #obj.repair_cgs > 0 then
		for _, cg in ipairs(obj.repair_cgs) do
			if IsValid(cg[1]) then
				SelectObj(obj)
				ViewObjectMars(cg[1])
				break
			end
		end
	else
		vanilla_ViewAndSelectObject(obj)
	end
end

function OnMsg.TrackBroken(track, isBroken)
	local map = track:GetMap()
	if isBroken then
		PlayLogisticProblemVO(track.elements_under_construction[1], map,"BrokenTracks",T(361051553203, --[[voice:aide]] "Broken train tracks"))
		for _, elem in ipairs(track.elements_under_construction) do
			RequestNewObjsNotif(g_LogisticProblems, elem, map)
		end
	else
		ResetLogisticProblemVO(track.elements[1], map, "BrokenTracks")
		for _, elem in ipairs(track.elements) do
			DiscardNewObjsNotif(g_LogisticProblems, elem, map)
		end
	end
end

OnMsg.ColonistDied = function(colonist, reason)
	RemoveDeadFromTransport(colonist, reason)
end

function ShowRepairStatus(self, cg)
	local cgl = cg[1]
	local text = T{14562, "Broken segments: <elements><right>", elements = #cg - 1}
	local has_drones
	for _, cc in pairs(cgl.command_centers) do
		if cc.drones and #cc.drones > 0 then
			has_drones = true
			break
		end
	end
	if not has_drones then
		text = text .. T(14375, "<icon_Drone_red> ")
	end
	local needs_resources = false
	local resources = cgl.construction_resources
	for _, res in ipairs(ConstructionResourceList) do
		local req = resources[res]
		if req then
			local total = cgl.construction_costs_at_start[res] or 0
			local collected = total - req:GetActualAmount()
			if collected < total then
				text = text .. T{14563, "<resource(collected,total,res)>", collected = collected, total = total, res = res }
				needs_resources = true
			end
		end
	end
	if not needs_resources then
		local constructed = 100 - MulDivRound(cgl.construct_request:GetActualAmount(), 100, cgl:GetConstructionCost("build_points"))
		text = text .. T{14564, "<progress> %", progress = constructed }
	end
	self:SetText(Untranslated("<h SelectDamage InfopanelSelect>"..text.."</h>"))
	--@devs any better suggestion? can I somehow use in hyperlink a function with parameter (cgl)?
	self.OnHyperLink = function()
		if IsValid(cgl) then
			ViewObjectMars(cgl)
		end
	end
end
