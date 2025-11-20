DefineClass.SchoolSpireDoorA = { __parents = {"Door"}, entity = "SchoolSpireCCP1DoorA", }
DefineClass.SchoolSpireDoorB = { __parents = {"Door"}, entity = "SchoolSpireCCP1DoorB", }
DefineClass.SchoolSpire = {
    __parents = { "ElectricityConsumer", "SchoolBase"},
    properties = {
        { template = true, modifiable = true, id = "GeniusChance", name = T(12827, "% Chance Genius"), editor = "number", category = "School", default = 5, help = "% chance to generate Genius trait."},
    },
    genius_upgrade = "SchoolSpireCCP1_SuperiorEducation",
}

function SchoolSpire:OnTrainingCompleted(unit)	
	local chance = unit.training_points and unit.training_points[self.training_type] or 0
    local rand = self:Random(150)
    
	if rand<=chance then
		local traits = {}
		for i=1, self.max_traits do
			traits[#traits+1] = self["trait"..i]
        end	
        
        -- Add Genius trait
        if self.upgrades_built[self.genius_upgrade] and self.upgrade_on_off_state[self.genius_upgrade] then
            local compatible = FilterCompatibleTraitsWith({"Genius"}, unit.traits)

            if compatible and self:Random(100) <= self.GeniusChance then
                -- print(T(unit.name) .. "get Genius trait.")
                unit:AddTrait("Genius")
            end
        end

		local compatible = FilterCompatibleTraitsWith(traits, unit.traits)
		if #compatible>0 then
			unit:AddTrait(table.rand(compatible))
		end
	end
	if unit.training_points then
		unit.training_points[self.training_type] = nil	
		if not next(unit.training_points) then
			unit.training_points = false
		end
	end
end