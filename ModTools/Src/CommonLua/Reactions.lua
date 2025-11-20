ReactionTargets = {}

DefineClass.MsgDef = {
	__parents = { "Preset" },
	properties = {
		{ id = "Params", editor = "text", default = "", buttons = {{ name = "Copy", func = "CopyHandler" }}, },
		{ id = "Target", editor = "choice", default = "", items = function() return ReactionTargets end },
		{ id = "Description", editor = "text", default = "" },
	},
	GlobalMap = "MsgDefs",
	EditorMenubarName = "Msg defs",
	EditorMenubar = "Editors.Engine",
	EditorIcon = "CommonAssets/UI/Icons/message typing.png",
}

function MsgDef:CopyHandler()
	local handler = string.format("function OnMsg.%s(%s)\n\t\nend\n\n", self.id, self.Params)
	CopyToClipboard(handler)
end

function OnMsg.ClassesGenerate()
	DefineModItemPreset("MsgDef", { EditorName = "Message definition", EditorSubmenu = "Other", Documentation = "Refer to Messages and Reactions documentation for more info." })
end

function DefineMsgDefFromCode(id, group, params, target, comment)
	assert(Loading)
	local preset = table.get(Presets, "MsgDef", group, id)
	preset = preset or CreatePreset("MsgDef", id, group, true, true)
	if preset.from_code then
		preset.Params = params
		preset.Target = target
		preset.Comment = comment
	end
	return preset
end

----

DefineClass.Reaction = {
	__parents = { "PropertyObject" },
	properties = {
		{ id = "Event", editor = "preset_id", default = "", preset_class = "MsgDef", 
			preset_filter = function(preset, obj) return preset.Target == obj.ReactionTarget end },
		{ id = "Description", name = "Description", editor = "help", default = false, dont_save = true, read_only = true, 
			help = function (self) return self:GetHelp() end, },
		{ id = "Handler", editor = "func", default = false, lines = 3, max_lines = 60,
			name = function(self) return self.Event end,
			params = function (self) return self:GetParams() end, },
		{ id = "Validation", editor = "nested_list", default = false, base_class = "PresetRef", help = "Used to validate data refs used in the code" },
	},
	ReactionTarget = "",
	ReactionParamPrefix = "self",
	StoreAsTable = true,
	EditorView = Untranslated("<Event>(<Params>)"),
}

function Reaction:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "Event" and type(self.Handler) == "function" then
		-- force reevaluation of the Handler's params when the event changes
		GedSetProperty(ged, self, "Handler", GameToGedValue(self.Handler, self:GetPropertyMetadata("Handler"), self))
	end
end

function Reaction:GetParams()
	local def = MsgDefs[self.Event]
	if not def then return "" end
	local params = def.Params or ""
	return params == "" and self.ReactionParamPrefix or string.format("%s, %s", self.ReactionParamPrefix, params)
end

function Reaction:GetHelp()
	local def = MsgDefs[self.Event]
	return def and def.Description or ""
end

function Reaction:GetError()
	if self.Event == "" then
		return "no event selected"
	end
end

----- ReactionScript

DefineClass.ReactionScript = {
	__parents = { "Reaction" },
	properties = {
		{ id = "Handler", editor = "script", default = false, lines = 6, max_lines = 60,  
			name = function(self) return self.Event end,
			params = function (self) return self:GetParams() end, },
		{ id = "Validation", editor = false },
	},
}

function DefineReactionsPreset(target_name, target_param_name, reactions_member, parent, reapply_support)
	assert(target_name and target_param_name and reactions_member)
	local ReactionTarget = target_param_name == "" and "" or target_name
	ReactionTargets[#ReactionTargets + 1] = ReactionTarget
	local ReactionClassName = target_name .. "Reaction"
	DefineClass[ReactionClassName] = {
		__parents = { "Reaction" },
		ReactionTarget = ReactionTarget,
		ReactionParamPrefix = target_param_name ~= "" and "self, " .. target_param_name or nil,
	}
	DefineClass(target_name .. "ReactionScript", ReactionClassName, "ReactionScript")
	DefineClass[target_name .. "ReactionsObj"] = {
		__parents = { "ReactionInstance" },
		properties = {
			{ category = "Reactions", id = reactions_member, name = target_name .. " reactions", default = false,
				editor = "nested_list", base_class = ReactionClassName, auto_expand = true, inclusive = true },	
		},
		ReactionTarget = ReactionTarget,
		ReactionsMember = reactions_member,
	}
	DefineClass[target_name .. "ReactionsPreset"] = {
		__parents = { parent or "Preset", target_name .. "ReactionsObj" },
		NoInstances = true,
		ReactionTarget = ReactionTarget,
		ReactionsMember = reactions_member,
		RegisterMsgReactions = function(self)
			for _, reaction in ipairs(self.msg_reactions) do
				RegisterMsgReaction(self, reaction.Event, reaction.Handler)
			end
		end,
	}
	
	if reapply_support then
		AppendClass[target_name .. "ReactionsPreset"] = {
			properties = {
				{ category = "Reactions", id = "buttons", editor = "buttons", buttons = {{"Reapply", "ReapplyReactions"}}, no_edit = function(self) return #self.unit_reactions == 0 end },
			},
			ReapplyToTarget = function(instance, target)
				local reactions = table.get(Presets, instance.PresetClass or instance.class, instance.group, instance.id, reactions_member)
				target:ReloadReactions(instance, reactions)
			end,
			ReapplyReactions = function(self)
				for obj in pairs(ReactionObjects) do
					local instance = obj:GetRegisteredInstance(self)
					if instance then
						obj:ReloadReactions(instance, self[reactions_member])
					end
				end
			end
		}
	end
end


----- ReactionObject

DefineClass.ReactionObject = {
	__parents = { "PropertyObject" },
	reaction_handlers = false,
	reaction_handlers_in_use = 0,
}

local move = table.move
local icopy = table.icopy
function ReactionObject:AddReactions(instance, list, insert_locations)
	if #list == 0 then return end
	local reaction_handlers_in_use = self.reaction_handlers_in_use
	instance = instance or false
	local reaction_handlers = self.reaction_handlers
	if not reaction_handlers then
		reaction_handlers = {}
		self.reaction_handlers = reaction_handlers
	end
	local ModMsgBlacklist = config.Mods and ModMsgBlacklist or empty_table
	for _, reaction in ipairs(list) do
		local event_id = reaction.Event
		local handler = reaction.Handler
		if not ModMsgBlacklist[event_id] and handler then
			local handlers = reaction_handlers[event_id]
			if handlers then
				if reaction_handlers_in_use > 0 then
					handlers = icopy(handlers)
					reaction_handlers[event_id] = handlers
				end
				local index = insert_locations and insert_locations[event_id] or #handlers + 1
				move(handlers, index, #handlers, index + 2)
				handlers[index] = instance
				handlers[index + 1] = handler
				if insert_locations and insert_locations[event_id] then
					insert_locations[event_id] = index + 2
				end
			else
				reaction_handlers[event_id] = { instance, handler }
			end
		end
	end
	if instance.ReapplyToTarget then
		ReactionObjects[self] = true
	end
end

function ReactionObject:RemoveReactions(instance)
	-- remove all handlers for this instance
	instance = instance or false
	local reaction_handlers = self.reaction_handlers
	for event_id, handlers in pairs(reaction_handlers) do
		local reaction_handlers_in_use = self.reaction_handlers_in_use
		for i = #handlers - 1, 1, -2 do
			if instance == handlers[i] then
				if #handlers == 2 then
					reaction_handlers[event_id] = nil
				else
					if reaction_handlers_in_use > 0 then
						handlers = icopy(handlers)
						reaction_handlers[event_id] = handlers
						reaction_handlers_in_use = 0
					end
					move(handlers, i + 2, #handlers + 2, i)
				end
			end
		end
	end
	if not next(reaction_handlers) then
		ReactionObjects[self] = nil
	end
	assert(not self:GetRegisteredInstance(instance))
end

-- to be used when the reactions list or handlers have changed
function ReactionObject:ReloadReactions(instance, list)
	assert(self.reaction_handlers_in_use == 0)
	local insert_locations
	local reaction_handlers = self.reaction_handlers
	for event_id, handlers in pairs(reaction_handlers) do
		-- remove all handlers for this instance
		for i = #handlers - 1, 1, -2 do
			if instance == handlers[i] then
				if #handlers == 2 then
					reaction_handlers[event_id] = nil
				else
					if i ~= #handlers - 1 then
						insert_locations = insert_locations or {}
						insert_locations[event_id] = i
					end
					move(handlers, i + 2, #handlers + 2, i)
				end
			end
		end
	end
	-- insert the new handlers at the appropriate places
	self:AddReactions(instance, list, insert_locations)
end

function ReactionObject:AddEventReaction(event_id, instance, handler)
	local ModMsgBlacklist = config.Mods and ModMsgBlacklist or empty_table
	if not handler or ModMsgBlacklist[event_id] then return end
	local reaction_handlers = self.reaction_handlers
	if not reaction_handlers then
		reaction_handlers = {}
		self.reaction_handlers = reaction_handlers
	end
	local handlers = reaction_handlers[event_id]
	if handlers then
		if self.reaction_handlers_in_use > 0 then
			handlers = icopy(handlers)
			reaction_handlers[event_id] = handlers
		end
		handlers[#handlers + 1] = instance
		handlers[#handlers + 1] = handler
	else
		reaction_handlers[event_id] = { instance, handler }
	end
end

function ReactionObject:RemoveEventReactions(event_id, instance)
	local reaction_handlers = self.reaction_handlers
	local handlers = reaction_handlers and reaction_handlers[event_id]
	local reaction_handlers_in_use = self.reaction_handlers_in_use
	for i = #handlers - 1, 1, -2 do
		if instance == handlers[i] then
			if #handlers == 2 then
				reaction_handlers[event_id] = nil
			else
				if reaction_handlers_in_use > 0 then
					handlers = icopy(handlers)
					reaction_handlers[event_id] = handlers
					reaction_handlers_in_use = 0
				end
				move(handlers, i + 2, #handlers + 2, i)
			end
		end
	end
end

function ReactionObject:GetRegisteredInstance(instance)
	for _, handlers in pairs(self.reaction_handlers) do
		for i = #handlers - 1, 1, -2 do
			local instance_i = handlers[i]
			if instance == instance_i or instance_i.__index == instance then
				return instance_i
			end
		end
	end
end

local procall = procall
function ReactionObject:CallReactions(event_id, ...)
	local reaction_handlers = self.reaction_handlers
	local handlers = reaction_handlers and reaction_handlers[event_id]
	if #handlers == 0 then return end
	if #handlers > 2 then
		self.reaction_handlers_in_use = self.reaction_handlers_in_use + 1
		for i = 1, #handlers - 2, 2 do
			procall(handlers[i + 1], handlers[i], self, ...)
		end
		self.reaction_handlers_in_use = self.reaction_handlers_in_use - 1
	end
	procall(handlers[#handlers], handlers[#handlers - 1], self, ...)
end

function ReactionObject:CallReactions_And(event_id, ...)
	local reaction_handlers = self.reaction_handlers
	local handlers = reaction_handlers and reaction_handlers[event_id]
	if #handlers == 0 then return true end
	local result = true
	if #handlers > 2 then
		self.reaction_handlers_in_use = self.reaction_handlers_in_use + 1
		for i = 1, #handlers - 2, 2 do
			local success, res = procall(handlers[i + 1], handlers[i], self, ...)
			if success then
				result = result and res
			end
		end
		self.reaction_handlers_in_use = self.reaction_handlers_in_use - 1
	end
	local success, res = procall(handlers[#handlers], handlers[#handlers - 1], self, ...)
	if success then
		result = result and res
	end
	return result
end

function ReactionObject:CallReactions_Or(event_id, ...)
	local reaction_handlers = self.reaction_handlers
	local handlers = reaction_handlers and reaction_handlers[event_id]
	if #handlers == 0 then return false end
	local result = false
	if #handlers > 2 then
		self.reaction_handlers_in_use = self.reaction_handlers_in_use + 1
		for i = 1, #handlers - 2, 2 do
			local success, res = procall(handlers[i + 1], handlers[i], self, ...)
			if success then
				result = result or res
			end
		end
		self.reaction_handlers_in_use = self.reaction_handlers_in_use - 1
	end
	local success, res = procall(handlers[#handlers], handlers[#handlers - 1], self, ...)
	if success then
		result = result or res
	end
	return result
end

function ReactionObject:CallReactions_Modify(event_id, value, ...)
	local reaction_handlers = self.reaction_handlers
	local handlers = reaction_handlers and reaction_handlers[event_id]
	if #handlers == 0 then return value end
	if #handlers > 2 then
		self.reaction_handlers_in_use = self.reaction_handlers_in_use + 1
		for i = 1, #handlers - 2, 2 do
			local success, res = procall(handlers[i + 1], handlers[i], self, value, ...)
			if success and res ~= nil then
				value = res
			end
		end
		self.reaction_handlers_in_use = self.reaction_handlers_in_use - 1
	end
	local success, res = procall(handlers[#handlers], handlers[#handlers - 1], self, value, ...)
	if success and res ~= nil then
		value = res
	end
	return value
end


function ListCallReactions(list, event_id, ...)
	for _, obj in ipairs(list) do
		obj:CallReactions(event_id, ...)
	end
end

function ReactionObject:ReapplyInstances(reapplied)
	for _, handlers in pairs(self.reaction_handlers) do
		for i = #handlers - 1, 1, -2 do
			local instance = handlers[i]
			local reapply = instance.ReapplyToTarget
			if reapply then
				reapplied = reapplied or {}
				if not reapplied[instance] then
					reapplied[instance] = true
					reapply(instance, self)
				end
			end
		end
	end
end

----

DefineClass.ReactionInstance = {
	__parents = { "PropertyObject" },
	ReactionTarget = false,
	ReactionsMember = false,
	ReapplyToTarget = false,
}

GameVar("ReactionObjects", {}, weak_keys_meta)

function ReapplyObjectReactions()
	local clear = table.clear
	local instances = {}
	for obj in pairs(ReactionObjects) do
		clear(instances, true)
		obj:ReapplyInstances(instances)
	end
end

OnMsg.LoadGame = ReapplyObjectReactions
OnMsg.DataChanged = ReapplyObjectReactions

----- MsgReactions

DefineReactionsPreset("Msg", "", "msg_reactions") -- DefineClass.MsgReactionsPreset

-- MsgReactions is defined in cthreads.lua
local MsgReactions = MsgReactions
function RegisterMsgReaction(instance, event_id, handler)
	if (type(handler) == "function" or IsKindOf(handler, "ScriptProgram")) and (event_id or "") ~= "" and (not config.Mods or not ModMsgBlacklist[event_id]) then
		local handlers = MsgReactions[event_id]
		if handlers then
			handlers[#handlers + 1] = instance
			handlers[#handlers + 1] = handler
		else
			MsgReactions[event_id] = { instance, handler }
		end
	end
end

function ReloadMsgReactions()
	table.clear(MsgReactions)
	local list = {}
	ClassDescendants("MsgReactionsPreset", function(classname, classdef, list)
		list[#list + 1] = classdef.PresetClass or classname
	end, list)
	table.sort(list)
	local ModMsgBlacklist = config.Mods and ModMsgBlacklist or empty_table
	local last_preset
	for i, preset_type in ipairs(list) do
		if preset_type ~= last_preset then
			last_preset = preset_type
			ForEachPreset(preset_type, function(preset_instance)
				preset_instance:RegisterMsgReactions()
			end)
		end
	end
end

OnMsg.DataChanged = ReloadMsgReactions
