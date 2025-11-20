DefineClass.Shroudable = {
	__parents = {
		"Object",
	},
	shrouding_rubble = false,
}

function Shroudable:Done(done_map)
	if done_map then return end
	for _,rubble in ipairs(self.shrouding_rubble) do
		table.remove_entry(rubble.shrouded_objects, self)
	end
end

function Shroudable:IsShroudedInRubble()
	local rubble = self.shrouding_rubble or empty_table
	return #rubble > 0
end

function Shroudable:ClearOwnRubble()
	local rubble_table = table.copy(self.shrouding_rubble or empty_table)
	for _, rubble in ipairs(rubble_table) do
		rubble:OnClear()
	end
	self.shrouding_rubble = {}
end