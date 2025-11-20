-- ========== THIS IS AN AUTOMATICALLY GENERATED FILE! ==========

local _slots = {
	{
		adjust_z = false,
		attach = "DecorInt_04",
		flags_missing = 1,
		goto_spot = "Pathfind",
		groups = {
			A = true,
		},
		spots = {
			"Visitbench",
		},
		usable_night = false,
	},
	{
		adjust_z = false,
		flags_missing = 1,
		goto_spot = "Pathfind",
		groups = {
			A = true,
		},
		spots = {
			"Visitchair1",
		},
	},
	{
		adjust_z = false,
		flags_missing = 1,
		goto_spot = "Pathfind",
		groups = {
			A = true,
		},
		spots = {
			"Visitchair2",
		},
	},
	{
		adjust_z = false,
		flags_missing = 1,
		goto_spot = "Pathfind",
		groups = {
			A = true,
		},
		spots = {
			"Workshop",
		},
		usable_by_child = false,
	},
}
PrgAmbientLife["VisitAmphitheater"] = function(unit, bld)
	local _spot, _obj, _slot_desc, _slot, _slotname
	_spot, _obj, _slot_desc, _slot, _slotname = PrgGetObjRandomSpotFromGroup(bld, nil, "A", _slots, unit)
	if _spot then
		PrgVisitSlot(unit, bld, _obj, _spot, _slot_desc, _slot, _slotname, nil, nil)
		if unit.visit_restart then return end
	else
		PrgVisitHolder(unit, bld)
		if unit.visit_restart then return end
	end
end
