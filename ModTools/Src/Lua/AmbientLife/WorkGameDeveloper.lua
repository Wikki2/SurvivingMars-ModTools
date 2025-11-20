-- ========== THIS IS AN AUTOMATICALLY GENERATED FILE! ==========

local _slots = {
	{
		adjust_z = false,
		flags_missing = 1,
		goto_spot = "LeadToSpot",
		groups = {
			A = true,
		},
		spots = {
			"Workdesk",
		},
		usable_by_child = false,
	},
	{
		adjust_z = false,
		attach = "SoftChair_01",
		flags_missing = 1,
		goto_spot = "LeadToSpot",
		groups = {
			A = true,
		},
		spots = {
			"Visitsoftchair",
		},
		usable_by_child = false,
	},
	{
		adjust_z = false,
		attach = "SoftChair_02",
		flags_missing = 1,
		goto_spot = "LeadToSpot",
		groups = {
			A = true,
		},
		spots = {
			"Visitsoftchair",
		},
		usable_by_child = false,
	},
	{
		adjust_z = false,
		attach = "SoftChair_03",
		flags_missing = 1,
		goto_spot = "LeadToSpot",
		groups = {
			A = true,
		},
		spots = {
			"Visitsoftchair",
		},
		usable_by_child = false,
	},
	{
		adjust_z = false,
		attach = "SoftChair_04",
		flags_missing = 1,
		goto_spot = "LeadToSpot",
		groups = {
			A = true,
		},
		spots = {
			"Visitsoftchair",
		},
		usable_by_child = false,
	},
	{
		adjust_z = false,
		attach = "SoftChair_05",
		flags_missing = 1,
		goto_spot = "LeadToSpot",
		groups = {
			A = true,
		},
		spots = {
			"Visitsoftchair",
		},
		usable_by_child = false,
	},
}
PrgAmbientLife["WorkGameDeveloper"] = function(unit, bld)
	local _spot, _obj, _slot_desc, _slot, _slotname
	_spot, _obj, _slot_desc, _slot, _slotname = PrgGetObjRandomSpotFromGroup(bld, nil, "A", _slots, unit)
	if _spot then
		PrgVisitSlot(unit, bld, _obj, _spot, _slot_desc, _slot, _slotname, nil, nil)
		if unit.visit_restart then return end
	else
		PrgVisitHolder(unit, bld)
		if unit.visit_restart then return end
	end
	PrgLeadToExit(unit, bld)
	if unit.visit_restart then return end
end
