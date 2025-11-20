-- ========== THIS IS AN AUTOMATICALLY GENERATED FILE! ==========

PrgAmbientLife["Visitbasketball"] = function(unit, bld, obj, spot, slot_data, slot, slotname)
	local __placed, _x, _y, _z

	unit:PushDestructor(function(unit)
		if IsValid(__placed) then
			DoneObject(__placed)
		end
	end)

	__placed = PlaceObject("Basketball", nil, Maps[1], const.cofComponentAnim + const.cofComponentAttach)
	NetTempObject(__placed)
	__placed:SetState("playBasketball", 0, 0)
	unit:Attach(__placed, unit:GetRandomSpot("Origin"))
	unit:PlayState("playBasketball", 1, 0, 0)
	_x, _y, _z = bld:GetSpotLocPosXYZ(bld:GetRandomSpot("Visitbasketballout"))
	unit:SetPos(_x, _y, _z, 0)
	unit:SetAngle(bld:GetSpotAngle2D(bld:GetRandomSpot("Visitbasketballout")), 0)

	unit:PopAndCallDestructor()
end
