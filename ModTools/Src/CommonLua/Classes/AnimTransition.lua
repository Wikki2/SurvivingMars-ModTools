DefineClass.AnimTransition = {
	__parents = { "Preset", "Container" },

	properties = {
		{ id = "entity",  name = "Entity",  editor = "choice", default = "", input = true, items = function() return GetAllAnimatedEntities() end },
		{ id = "Anims",  name = "Anims",  editor = "string_list", default = false, read_only = true, dont_save = true },
	},
	GroupByProperty = "entity",
	ContainerClass = "AnimNode",
	EditorMenubarName = "Anim Transitions",
	EditorMenubar = "Editors.Art",
}

function AnimTransition:GetError()
	local anims = {}
	local names = {}
	for _, node in ipairs(self) do
		if names[node.name] then
			return "Node already exists: " .. node.name
		end
		names[node.name] = true
		for _, anim in ipairs(node.anims) do
			if anims[anim] then
				return "Animation already exists: " .. anim
			end
			anims[anim] = true
		end
	end
end

function AnimTransition:GetAnims()
	local anims = {}
	for _, node in ipairs(self) do
		for _, anim in ipairs(node.anims) do
			anims[anim] = true
		end
	end
	return table.keys(anims, true)
end

----

function AnimNodesCombo(seq_prop)
	return function(obj, meta)
		local parent = ParentTableCache[obj]
		if not parent then return end
		local seq = seq_prop and obj[seq_prop]
		local items = {}
		local nodes = seq and Presets.AnimTransition[parent.group][seq] or parent
		for _, node in ipairs(nodes) do	
			if node.name ~= "" and node.node_type ~= "transition" then
				items[#items + 1] = node.name
			end
		end
		table.sort(items)
		return items
	end
end

local function IsNotTransition(node)
	return node.node_type ~= "transition"
end

DefineClass.AnimNode = {
	__parents = { "PropertyObject", },
	properties = {
		{ id = "name",       name = "Name",          editor = "text", default = "" },
		{ id = "comment",    name = "Comment",       editor = "text", default = "" },
		{ id = "node_type",  name = "Type",          editor = "choice", default = "idle", items = { "idle", "loop", "transition" }, },
		{ id = "anims",      name = "Anims",         editor = "string_list", default = false, item_default = "", items = GetEntityStateItems },
		{ id = "from",       name = "From Node",     editor = "choice", default = "", input = true, items = AnimNodesCombo("from_seq"), no_edit = IsNotTransition },
		{ id = "from_seq",   name = "From Sequence", editor = "preset_id", default = "", preset_class = "AnimTransition", preset_group = PropGetter("group"), no_edit = IsNotTransition },
		{ id = "to",         name = "To Node",       editor = "choice", default = "", output = true, items = AnimNodesCombo("to_seq"), no_edit = IsNotTransition },
		{ id = "to_seq",     name = "To Sequence",   editor = "preset_id", default = "", preset_class = "AnimTransition", preset_group = PropGetter("group"), no_edit = IsNotTransition },
		{ id = "FromNodes",  name = "From Nodes",    editor = "string_list", default = false, read_only = true, dont_save = true },
		{ id = "ToNodes",    name = "To Nodes",      editor = "string_list", default = false, read_only = true, dont_save = true },
	},
}

local function GetNodes(self, list)
	local parent = ParentTableCache[self]
	if not parent then return end
	local from_nodes = table.get(EntityAnimNodeAddress, parent.entity, parent.id, self.name, list)
	local items = {}
	for i, node in ipairs(from_nodes) do
		local item = node.name
		if node.sequence ~= parent.id then
			item = node.sequence .. "." .. item
		end
		items[i] = item
	end
	return items
end

function AnimNode:GetFromNodes()
	return GetNodes(self, "from_nodes")
end
function AnimNode:GetToNodes()
	return GetNodes(self, "to_nodes")
end

function AnimNode:GetError()
	if self.node_type == "transition" then
		if #self.anims ~= 1 or (self.anims[1] or "") == "" then
			return "A transition node require a single animation"
		end
		local parent = ParentTableCache[self]
		if parent and parent.entity and IsEntityAnimLooping(parent.entity, self.anims[1]) then
			return "A transition animation should not be looped"
		end
	end
end

function AnimNode:GetEditorView()
	local str = "<node_type> <color 192 192 0><name></color>"
	local from, to = self.from or "", self.to or ""
	if from ~= "" or to ~= "" then
		str = str .. ": "
		if from ~= "" then
			if (self.from_seq or "") ~= "" then
				str = str .. "<from_seq>."
			end
			str = str .. "<color 0 192 192><from></color>"
		end
		str = str .. " --> "
		if to ~= "" then
			if (self.to_seq or "") ~= "" then
				str = str .. "<to_seq>."
			end
			str = str .. "<color 0 192 192><to></color>"
		end
	end
	if self.comment ~= "" then
		str = str .. " <style GedComment><comment></style>"
	end
	if #self.anims > 0 then
		str = str .. "<style GedConsole>\n\t" .. table.concat(self.anims, "\n\t") .. "</style>"
	end
	return Untranslated(str)
end

if FirstLoad then
	EntityAnimToNodes = {}
	EntityAnimNodeAddress = {}
end

local function RegNode(nodes, node)
	if not nodes then
		return { node, [node] = true }
	elseif not nodes[node] then
		nodes[node] = true
		nodes[#nodes + 1] = node
	end
	return nodes
end

function ReloadAnimTransitions()
	local anim_transitions = {}
	local entity_anim_nodes = {}
	local node_address = {}
	local nodes = {}
	ForEachPreset("AnimTransition", function(preset)
		local id = preset.id
		local entity = preset.entity
		local name_to_node = {}
		for _, node in ipairs(preset) do
			local anim_to_node = entity_anim_nodes[entity] or {}
			local instance = node:CreateInstance{
				sequence = id,
				entity = entity,
			}
			for _, anim in ipairs(node.anims) do
				local prev_node = anim_to_node[anim]
				if prev_node then
					GameTestsErrorf("Anim '%s' node collision between %s.%s and %s.%s", anim, prev_node.sequence, prev_node.name, id, node.name)
				end
				anim_to_node[anim] = instance
			end
			entity_anim_nodes[entity] = anim_to_node
			name_to_node[node.name] = instance
			nodes[#nodes + 1] = instance
		end
		table.set(node_address, entity, id, name_to_node)
	end)
	local anim_moment_break = const.AnimMomentBreak or ""
	if anim_moment_break ~= "" then
		for _, node in ipairs(nodes) do
			local anim = node.node_type == "transition" and node.anims[1]
			if anim then
				node.anim = anim
				local moments = GetEntityAnimMoments(node.entity, anim, anim_moment_break)
				local break_moment = moments[1]
				local break_time = break_moment and break_moment.Time or 0
				if break_time > 0 then
					local duration = GetAnimDuration(node.entity, anim)
					if break_time < duration then
						node.break_ratio = 1000 * break_time / duration
					end
				end
			end
		end
	end
	for _, node in ipairs(nodes) do
		local from_seq = string.first_non_empty(node.from_seq, node.sequence)
		local from_node = table.get(node_address, node.entity, from_seq, node.from)
		if from_node then
			node.from_nodes = RegNode(node.from_nodes, from_node)
			from_node.to_nodes = RegNode(from_node.to_nodes, node)
		end
		local to_seq = string.first_non_empty(node.to_seq, node.sequence)
		local to_node = table.get(node_address, node.entity, to_seq, node.to)
		if to_node then
			to_node.from_nodes = RegNode(to_node.from_nodes, node)
			node.to_nodes = RegNode(node.to_nodes, to_node)
		end
	end
	EntityAnimToNodes = entity_anim_nodes
	EntityAnimNodeAddress = node_address
end

function CObject:GetAnimTransition(anim, anim_start)
	local entity = GetAnimEntity(self, anim_start)
	local anim_to_node = EntityAnimToNodes[entity]
	if not anim_to_node then return end
	
	local anim_to = GetStateName(anim)
	local node_to = anim_to_node[anim_to]
	if not node_to or not node_to.from_nodes then return end
	
	local anim_from = GetStateName(anim_start or self)
	if anim_to == anim_from then return end
	local node_from = anim_to_node[anim_from]
	if not node_from or not node_from.to_nodes or node_from == node_to then return end
	
	local break_ratio = not anim_start and node_from.break_ratio
	local remaining_ratio = break_ratio and break_ratio - self:GetAnimPhase(1, 0, 1000) or 0
	if remaining_ratio > 0 then
		local remaining_time = remaining_ratio * GetAnimDuration(entity, anim_from) / 1000
		if remaining_time > 10 then
			return node_from.anim, true
		end
	end
	
	if node_to.from_nodes[node_from] then return end
	
	local transitions = node_to.from_transitions or {}
	local transition = transitions[node_from]
	if transition == nil then
		-- anim graph search:
		local found
		local read_count, write_count = 1, 0
		local read, write, path = {node_to}, {}, {[node_to] = false}
		while true do
			for i=1,read_count do
				local node = read[i]
				for _, from in ipairs(node.from_nodes) do
					if from == node_from then
						found = node
						break
					end
					if from.node_type ~= "loop" and path[from] == nil then
						path[from] = node
						write_count = write_count + 1
						write[write_count] = from
					end
				end
				if found then
					break
				end
			end
			if found or write_count == 0 then
				break
			end
			read, write = write, read
			read_count = write_count
			write_count = 0
		end
		while found do
			if found.node_type == "transition" and found.anim and found.anim ~= anim_to then
				transition = found
				break
			end
			found = path[found]
		end
		transition = transition ~= node_to and transition or false
		transitions[node_from] = transition
		node_to.from_transitions = transitions
	end
	return transition and transition.anim
end

function CObject:PlayAnimTransition(state, flags)
	local transition, unfinished = self:GetAnimTransition(state)
	if not transition then
		return
	end
	flags = (flags or 0) | (unfinished and const.eChangeOnly or 0)
	self:WaitMomentTrackedAnim(transition, true, nil, nil, nil, flags)
	return true
end
	
function OnMsg.DataChanged(classes)
	if not classes or classes.AnimTransition or classes.AnimMetadata then
		ReloadAnimTransitions()
	end
end