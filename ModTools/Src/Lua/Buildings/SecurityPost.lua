DefineClass.SecurityPostDoorA = { __parents = {"Door"}, entity = "SecurityPostCCP1DoorA", }
DefineClass.SecurityPostDoorB = { __parents = {"Door"}, entity = "SecurityPostCCP1DoorB", }
DefineClass.SecurityPost = {
    __parents = {"SecurityStationBase"},

    negated_renegades = 2,
}

function SecurityPost:GetDamageDecrease()
	return self.working and DivRound(self.performance, 3)  or 0 
end