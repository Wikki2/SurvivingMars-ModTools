-- ========== THIS IS AN AUTOMATICALLY GENERATED FILE! ==========

local _slots = {
	{
		adjust_z = false,
		flags_missing = 1,
		goto_spot = "Pathfind",
		groups = {
			A = true,
		},
		spots = {
			"Workcrop",
		},
		usable_by_child = false,
	},
	{
		adjust_z = false,
		attach = "DecorInt_10",
		flags_missing = 1,
		goto_spot = "Pathfind",
		groups = {
			A = true,
		},
		spots = {
			"Visitterminal",
		},
		usable_by_child = false,
	},
	{
		adjust_z = false,
		flags_missing = 1,
		goto_spot = "Pathfind",
		groups = {
			A = true,
		},
		spots = {
			"Worktablet",
		},
		usable_by_child = false,
	},
}
PrgAmbientLife["WorkFarm"] = function(unit, bld)
	local spot, obj, desc, slot, slotname, pos, __placed

	unit:PushDestructor(function(unit)
		if IsValid(__placed) then
			DoneObject(__placed)
		end
	end)

	spot, obj, desc, slot, slotname = PrgGetObjRandomSpotFromGroup(bld, nil, "A", _slots, unit)
	pos = spot and obj:GetSpotLocPos(spot)
	if spot then
		if slotname == "Worktablet" then
			__placed = PlaceObject("Tablet", nil, Maps[1], const.cofComponentAttach)
			NetTempObject(__placed)
			unit:Attach(__placed, unit:GetRandomSpot("Tablet"))
		end
		PrgVisitSlot(unit, bld, obj, spot, desc, slot, slotname, nil, nil)
		if unit.visit_restart then unit:PopAndCallDestructor() return end
	else
		PrgVisitHolder(unit, bld)
		if unit.visit_restart then unit:PopAndCallDestructor() return end
	end

	unit:PopAndCallDestructor()
end
