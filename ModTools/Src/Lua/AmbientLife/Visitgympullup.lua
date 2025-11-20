-- ========== THIS IS AN AUTOMATICALLY GENERATED FILE! ==========

PrgAmbientLife["Visitgympullup"] = function(unit, bld, obj, spot, slot_data, slot, slotname)
	unit:PlayState("standPullUpStart", 1, 0, 200)
	unit:PlayState("standPullUpIdle", 3 + bld:Random(3), 0, 0)
	unit:PlayState("standPullUpEnd", 1, 0, 0)
end
