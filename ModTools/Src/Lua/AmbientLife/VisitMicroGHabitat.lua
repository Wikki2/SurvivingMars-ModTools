-- ========== THIS IS AN AUTOMATICALLY GENERATED FILE! ==========

local _slots = {
	{
		adjust_z = false,
		attach = "MicroGHabitatInterior",
		flags_missing = 1,
		goto_spot = "LeadToSpot",
		groups = {
			A = true,
		},
		spot_state = "idle",
		spots = {
			"Visitbed",
		},
	},
	{
		adjust_z = false,
		attach = "MicroGHabitatInterior",
		flags_missing = 1,
		goto_spot = "LeadToSpot",
		groups = {
			A = true,
		},
		spot_state = "idle",
		spots = {
			"Visitbench",
		},
	},
	{
		adjust_z = false,
		attach = "MicroGHabitatInterior",
		flags_missing = 1,
		goto_spot = "LeadToSpot",
		groups = {
			A = true,
		},
		spot_state = "idle",
		spots = {
			"Visitdesk",
		},
	},
	{
		adjust_z = false,
		attach = "MicroGHabitatInterior",
		flags_missing = 1,
		goto_spot = "LeadToSpot",
		groups = {
			A = true,
		},
		spot_state = "idle",
		spots = {
			"Visittable",
		},
	},
	{
		adjust_z = false,
		attach = "MicroGHabitatInterior",
		flags_missing = 1,
		goto_spot = "LeadToSpot",
		groups = {
			A = true,
		},
		spot_state = "idle",
		spots = {
			"Standidle",
		},
		usable_night = false,
	},
	{
		adjust_z = false,
		attach = "MicroGHabitatInterior",
		flags_missing = 1,
		goto_spot = "LeadToSpot",
		groups = {
			A = true,
		},
		spot_state = "idle",
		spots = {
			"Visitshop",
		},
	},
}
PrgAmbientLife["VisitMicroGHabitat"] = function(unit, bld)
	local spot, obj, slot_desc, slot, slotname, room
	spot, obj, slot_desc, slot, slotname = PrgGetObjRandomSpotFromGroup(bld, nil, "A", _slots, unit)
	if not spot then
		PrgVisitHolder(unit, bld)
		if unit.visit_restart then return end
	elseif IsKindOf(obj, "MicroGHabitatInterior") then
		room = obj
		PrgVisitSlot(unit, bld, room, spot, slot_desc, slot, slotname, nil, nil)
		if unit.visit_restart then return end
		PrgLeadToExit(unit, room)
		if unit.visit_restart then return end
	else
		PrgVisitSlot(unit, bld, obj, spot, slot_desc, slot, slotname, nil, nil)
		if unit.visit_restart then return end
		PrgLeadToExit(unit, bld)
		if unit.visit_restart then return end
	end
end
