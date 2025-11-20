const.TagLookupTable["GridOpName"]   = "<color 75 105 198>"
const.TagLookupTable["/GridOpName"]  = "</color>"
const.TagLookupTable["GridOpStr"]   = "<color 180 86 36>"
const.TagLookupTable["/GridOpStr"]  = "</color>"
const.TagLookupTable["GridOpParam"]   = "<color 16 160 160>"
const.TagLookupTable["/GridOpParam"]  = "</color>"
const.TagLookupTable["GridOpValue"]   = "<color 160 160 16>"
const.TagLookupTable["/GridOpValue"]  = "</color>"
const.TagLookupTable["GridOpGlobal"]   = "<color 160 86 160>"
const.TagLookupTable["/GridOpGlobal"]  = "</color>"

local max_uint16 = 65535

local eval = prop_eval
local developer = Platform.developer

function DivToStr(v, s)
	return string.format("%.3f", (v + 0.0) / (s or 1))
end

-- Return 'grid' in the same format and size as 'ref'
function GridMakeSame(grid, ref)
	grid = GridResample(grid, ref:size())
	grid = GridRepack(grid, IsComputeGrid(ref))
	return grid
end

function GridToCompute(grid)
	if IsComputeGrid(grid) then
		return grid
	end
	local bits = grid:bits()
	if bits <= 8 then
		return GridRepack(grid, "U", 8)
	elseif bits <= 16 then
		return GridRepack(grid, "U", 16)
	else
		return GridRepack(grid, "F")
	end
end

-- Return true if 'grid' is the same format and size as 'ref'
function GridCheckSame(grid, ref)
	local fmt1, bits1 = IsComputeGrid(ref)
	local fmt2, bits2 = IsComputeGrid(grid)
	if fmt1 ~= fmt2 or bits1 ~= bits2 then
		return
	end
	local w1, h1 = ref:size()
	local w2, h2 = grid:size()
	if w1 ~= w2 or h1 ~= h2 then
		return
	end
	return true
end

function GridMapGet(grid, mx, my, coord_scale, value_scale)
	coord_scale = coord_scale or 1
	value_scale = value_scale or 1
	local mw, mh = terrain.GetMapSize(CurrentMap)
	local gw, gh = grid:size()
	local gx, gy = MulDivTrunc(coord_scale * gw, mx, mw), MulDivTrunc(coord_scale * gh, my, mh)
	local gv = GridGet(grid, gx, gy, value_scale, coord_scale)
	return gv, gx, gy
end

----

if FirstLoad then
	LastGridProcName = ""
	LastGridProcDump = ""
end

function OnMsg.ChangeMap()
	LastGridProcName = ""
	LastGridProcDump = ""
end

local function OnChangeCombo()
	return {
		{value = "",            name = "Do nothing"},
		{value = "recalc_op",   name = "Run cursor only"},
		{value = "recalc_to",   name = "Run to cursor"},
		{value = "recalc_from", name = "Run from cursor"},
		{value = "recalc_all",  name = "Run All"},
	}
end

local run_mode_items = {"Debug", "Release", "GM", "Profile"}
local all_run_modes = set(table.unpack(run_mode_items))

DefineClass.GridProc = {
	__parents = { "PropertyObject" },
	properties = {
		{ category = "Operations", id = "OnChange",    name = "On Change",       editor = "choice",    default = "recalc_op", items = OnChangeCombo },
		{ category = "Operations", id = "RunMode",     name = "Run Mode",        editor = "choice",    default = "Release", items = run_mode_items, max_items_in_set = 1 },
		{ category = "Operations", id = "RunOnce",     name = "Run Once",        editor = "bool",      default = false, },
		{ category = "Operations", id = "Randomize",   name = "Randomize",       editor = "bool",      default = false, no_edit = PropGetter("LoadSeed") },
		{ category = "Operations", id = "Seed",        name = "Fixed Seed",      editor = "number",    default = 0, no_edit = function(self) return self.Randomize or self.LoadSeed end, buttons = {{ name = "Rand", func = "ActionRand" }} },
		{ category = "Operations", id = "SaveSeed",    name = "Save Seed",       editor = "bool",      default = false, help = "Save the generation seed", no_edit = function(self) return self.LoadSeed or not self:GetSeedSaveDest() end },
		{ category = "Operations", id = "LoadSeed",    name = "Load Seed",       editor = "bool",      default = false, help = "Load the generation seed", no_edit = function(self) return not self:GetSeedSaveDest() end },
		{ category = "Operations", id = "Dump",        name = "Dump",            editor = "bool",      default = false, help = "Will create a generation dump log in Release and Debug runs. May affect performance." },
		{ category = "Operations", id = "Clean",       name = "Clean",           editor = "bool",      default = false, help = "Enforce clean execution not depending on previous ones." },
		{ category = "Stats",      id = "Count",       name = "Own Ops Count",   editor = "number",    default = 0,  read_only = true, dont_save = true },
		{ category = "Stats",      id = "ExecCount",   name = "Executed Ops",    editor = "number",    default = 0,  read_only = true, dont_save = true },
		{ category = "Stats",      id = "Time",        name = "Total Time (ms)", editor = "number",    default = -1, read_only = true, dont_save = true },
		{ category = "Stats",      id = "PrintEnd",    name = "Print end time",  editor = "bool",    default = false },
		{ category = "Stats",      id = "Log",         name = "Log",             editor = "text",      default = "", lines = 2, max_lines = 20, read_only = true, dont_save = true },
	},
	start_time = 0,
	log = false,
	err_msg = false,
	err_op = false,
	run_thread = false,
	run_start = 0,
	run_state = false,
	run_from = false,
	run_to = false,
}

function GridProc:GetSeedSaveDest()
end

function GridProc:ActionRand()
	self.Seed = AsyncRand()
	ObjModified(self)
end

function GridProc:GetLog()
	return self.log and table.concat(self.log, "\n") or ""
end

function GridProc:GetCount()
	return #self
end

function GridProc:Invalidate(state)
end

function GridProc:RunOps(state, from, to)
	self.run_state = state
	local debug = state.debug
	local old_indent = state.indent
	local new_indent = (old_indent or "") .. "  .  "
	for i, op in ipairs(self) do
		op.run_err = nil
	end
	for i, op in ipairs(self) do
		if not from or op == from then
			SuspendObjModified("RunOp")
			from = false
			state.indent = new_indent
			local err = op:RunOp(state)
			state.indent = old_indent
			local ignored_err
			if err and op.Optional then
				ignored_err = err
				err = nil
				local log_str = string.format("%s %s: %s", new_indent, op:GetFullName(), ignored_err)
				state.proc:AddLog(log_str)
			end
			op.ignored_err = ignored_err
			op.proc = state.proc
			if state.ui then
				op.run_err = err
				ObjModified(op)
			end
			ResumeObjModified("RunOp")
			if err then
				return err, op
			elseif ignored_err and op.Optional == "break" then
				return
			end
		end
		if debug then
			if state.ui and CanYield() then
				Sleep(1)
			end
			if state.run_stop then 
				local log_str = string.format("%s%s interrupted after %s at index %d", state.indent or "", self:GetFullName(), op:GetFullName(), i)
				state.proc:AddLog(log_str)
				if state.ui then
					op.run_err = "Interrupted"
					ObjModified(op)
				end
				return "Interrupted", op
			end
		end
		if op == to then
			break
		end
	end
end

function GridProc:Run(state, from, to)
	state = state or { map = CurrentMap }
	PauseInfiniteLoopDetection("GridProc.Run")
	GridStatsReset()
	DbgStopInspect()
	local run_mode = state.run_mode or developer and self.RunMode or "GM"
	if run_mode == "Profile" then
		run_mode = "GM"
		FunctionProfilerStart()
	end
	if run_mode == "GM" then
		SuspendObjModified("GridProc.Run")
	end
	state.run_mode = run_mode
	local seed = state.rand
	if not seed then
		local seed_key, seed_tbl = self:GetSeedSaveDest()
		assert(not seed_key or seed_tbl)
		if self.LoadSeed then
			seed = seed_key and seed_tbl and seed_tbl[seed_key] or 0
		else
			seed = self.Randomize and AsyncRand() or self.Seed
			if self.SaveSeed and seed_key and seed_tbl then
				seed_tbl[seed_key] = seed
			end
		end
		state.rand = seed
	end
	state.seed = state.seed or seed
	local grids = state.grids or {}
	local params = state.params or {}
	state.env = state.env or setmetatable({}, {__index = function(tbl, key)
		local grid = rawget(grids, key)
		if grid ~= nil then
			return grid
		end
		local param = rawget(params, key)
		if param ~= nil then
			return param
		end
		local var = rawget(state, key)
		if var ~= nil then
			return var
		end
		assert(rawget(tbl, key) == nil)
		return rawget(_G, key)
	end})
	state.grids = grids
	state.params = params
	state.tags = state.tags or {}
	state.refs = state.refs or {}
	state.proc = state.proc or self
	state.debug = state.debug or state.run_mode ~= "GM"
	
	local dump_str
	if self.Dump and state.debug and state.proc == self then
		dump_str = pstr("", 1024*1024)
		local unpack = table.unpack
		local appendf = dump_str.appendf
		local append = dump_str.append
		state.dump = function(fmt, ...)
			appendf(dump_str, fmt, ...)
			append(dump_str, "\n")
		end
		append(dump_str, "Proc: ", self.id, "\n")
		append(dump_str, "Mode: ", run_mode, "\n")
		append(dump_str, "Seed: ", seed, "\n")
		append(dump_str, "Map:  ", GetMapName(), "\n")
		append(dump_str, "---------------------------------\n")
	end
	
	local start_exec_count = state.exec_count or 0
	state.exec_count = start_exec_count
	
	self.err_msg = nil
	self.err_op = nil
	self.start_time = GetPreciseTicks()
	self.Time = 0
	self.log = {}
	
	self:AddLog("Running")
	ObjModified(self)
	
	state.test = true
	local run_err, err_op = self:RunOps(state, from, to)
	if not run_err then
		state.test = nil
		self:RunInit(state)
		run_err, err_op = self:RunOps(state, from, to)
	end
	
	if state.ui then
		self.err_op = err_op
		self.err_msg = run_err
	end

	self.ExecCount = state.exec_count - start_exec_count
	
	local finalize_idx = self:AddLog("Finalize generation...")
	local start_finalize = GetPreciseTicks()
	self:RunDone(state)
	
	if dump_str then
		LastGridProcName = self:GetFullName()
		LastGridProcDump = dump_str
		CreateRealTimeThread(function()
			local filename = LastGridProcName .. ".txt"
			local err = AsyncStringToFile(filename, dump_str)
			if err then
				print("failed to write log:", err)
			elseif config.DebugMapGen then
				---[[
				local path = ConvertToOSPath(filename)
				print("log file saved to:", path)
				OpenTextFileWithEditorOfChoice(path)
				--]]
			end
		end)
	end
	
	local stat_alive = GridStatsAlive() or ""
	if #stat_alive > 0 then
		DebugPrint("Grids:\n")
		DebugPrint(print_format(stat_alive))
		DebugPrint("\n")
	end
	local stat_usage = GridStatsUsage() or ""
	if #stat_usage > 0 then
		DebugPrint("Grid ops:\n")
		DebugPrint(print_format(stat_usage))
		DebugPrint("\n")
	end
	ResumeObjModified("GridProc.Run")
	ResumeInfiniteLoopDetection("GridProc.Run")
	FunctionProfilerStop()
	
	local time_finalize = GetPreciseTicks() - start_finalize
	if finalize_idx and time_finalize > 0 then
		self.log[finalize_idx] = "Finalize generation: " .. time_finalize .. " ms"
	end
	local end_text = self:GetError() or self:GetWarning() or "Finished with success"
	self:AddLog(end_text)
	if self.PrintEnd then
		print("\nExecution time:", GetPreciseTicks() - self.start_time, "ms\nResult:", end_text)
	end

	return run_err
end

function GridProc:GetFullName()
	return self.class
end

function GridProc:AddLog(text, state, indent)
	if not text or state and not state.ui then
		return
	end
	indent = indent or state and state.indent or ""
	if indent ~= "" then
		text = indent .. text
	end
	local log = self.log
	local idx = #log + 1
	log[idx] = text
	self.Time = GetPreciseTicks() - self.start_time
	ObjModified(self)
	return idx
end

function GridProc:RunInit(state)
end

function GridProc:RunDone(state)
end

local warnings = {
	Interrupted = true
}

function GridProc:GetError()
	local err = self.err_msg
	if err and not warnings[err] then
		if not self.err_op then
			return err
		end
		return string.format("Error at '%s': '%s'", self.err_op.GridOpType, err)
	end
end

function GridProc:GetWarning()
	local err = self.err_msg
	if err and warnings[err] then
		if not self.err_op then
			return err
		end
		return string.format("Warning at '%s': '%s'", self.err_op.GridOpType, err)
	end
end

----

DefineClass.GridProcPreset = {
	__parents = { "Preset", "GridProc" },
	EditorCustomActions = {
		{ Menubar = "Action", Toolbar = "main", Name = "Run All",            FuncName = "ActionRunAll",        Icon = "CommonAssets/UI/Ged/play.tga", Shortcut = "R", },
		{ Menubar = "Action", Toolbar = "main", Name = "Run From Cursor",    FuncName = "ActionRunFromCursor", Icon = "CommonAssets/UI/Ged/right.tga", },
		{ Menubar = "Action", Toolbar = "main", Name = "Run To Cursor",      FuncName = "ActionRunToCursor",   Icon = "CommonAssets/UI/Ged/log-focused.tga", },
		{ Menubar = "Action", Toolbar = "main", Name = "Run Cursor Only",    FuncName = "ActionRunCursorOnly", Icon = "CommonAssets/UI/Ged/filter.tga"},
		{ Menubar = "Action", Toolbar = "main", Name = "Stop",               FuncName = "ActionStopRun",       Icon = "CommonAssets/UI/Ged/stop.tga", Split = true},
	},
	ContainerClass = "GridOp",
	StoreAsTable = false,
	EnableReloading = false,
	NoInstances = true,
	GenerateLocalizationContext = empty_func,
}

local function RecalcProc(proc, op, recalc)
	recalc = recalc or proc.OnChange
	local from, to
	if recalc == "recalc_op" then
		from = op
		to = op
	elseif recalc == "recalc_to" then
		to = op
	elseif recalc == "recalc_from" then
		from = op
	elseif recalc ~= "recalc_all" then
		return
	end
	local state = {
		map = CurrentMap,
		ui = true,
	}
	if proc.Clean then
		state.clean = true
	else
		local prev_state = proc.run_state or empty_table
		state.grids = prev_state.grids
		state.params = prev_state.params
	end
	proc:ScheduleRun(state, from, to)
end

function GridProcPreset:ActionRunToCursor(ged)
	if IsKindOf(ged.selected_object, "GridOp") then 
		RecalcProc(self, ged.selected_object, "recalc_to")
	end
end

function GridProcPreset:ActionRunFromCursor(ged)
	if IsKindOf(ged.selected_object, "GridOp") then 
		RecalcProc(self, ged.selected_object, "recalc_from")
	end
end

function GridProcPreset:ActionRunCursorOnly(ged)
	if IsKindOf(ged.selected_object, "GridOp") then 
		RecalcProc(self, ged.selected_object, "recalc_op")
	end
end

function GridProcPreset:ActionRunAll(ged)
	RecalcProc(self, nil, "recalc_all")
end

function GridProcPreset:ActionStopRun(ged)
	if not self.run_state then return end
	self.run_state.run_stop = true
end

function ActionOpenMapgenFolder(ged)
	local path = ConvertToOSPath("svnAssets/Source/MapGen/" .. GetMapName())
	CreateRealTimeThread(function()
		AsyncExec(string.format('cmd /c start /D "%s" .', path))
	end)
end

function GridProcPreset:ScheduleRun(state, from, to, delay)
	self.run_start = RealTime() + (delay or 0)
	self.run_state = state or {}
	self.run_from = from
	self.run_to = to
	if IsValidThread(self.run_thread) then
		return
	end
	self.run_thread = CreateRealTimeThread(function(self)
		while self.run_start > RealTime() do
			Sleep(self.run_start - RealTime())
		end
		self:Run(self.run_state, self.run_from, self.run_to)
	end, self)
end

function GridProcPreset:Run(state, ...)
	local err = GridProc.Run(self, state, ...)
	local proc = state and state.proc or self
	if proc == self and state and state.ui then
		ObjModified(Presets[self.class])
	end
	return err
end

function GridProcPreset:GetFullName()
	return self.id
end

----

local preview_size = 512
local preview_recision = 1000
local float_recision = 1000000
local function no_outputs(op)
	for id in pairs(op.output_props) do
		if (op[id] or "") ~= "" then
			return
		end
	end
	return true
end
local function output_names(op)
	local items = {}
	local outputs = op.outputs or empty_table
	local default = op.output_default
	for id in pairs(op.output_props) do
		items[#items + 1] = { value = id ~= default and id, name = op[id] }
	end
	table.sortby_field(items, "name")
	return items
end
local function allowed_run_mode_items(op)
	local def_modes = getmetatable(op).RunModes or all_run_modes
	if def_modes == all_run_modes then
		return run_mode_items
	end
	local items = {}
	for _, mode in ipairs(run_mode_items) do
		if def_modes[mode] then
			items[#items + 1] = mode
		end
	end
	return items
end

DefineClass.GridOp = {
	__parents = { "PropertyObject" },
	properties = {
		{ category = "General", id = "Enabled",       name = "Enabled",        editor = "bool",   default = true },
		{ category = "General", id = "Optional",      name = "Optional",       editor = "choice", default = false, items = { false, true, "break" } },
		{ category = "General", id = "GridOpType",    name = "Type",           editor = "text",   read_only = true, dont_save = true  },
		{ category = "General", id = "RunModes",      name = "Run Modes",      editor = "set",    default = all_run_modes, items = allowed_run_mode_items },
		{ category = "General", id = "UseParams",     name = "Use Params",     editor = "bool",   default = false, no_edit = function(self) return not self.param_props end },
		{ category = "General", id = "Operations",    name = "Operation",      editor = "set",    default = empty_table, items = function(self) return self.operations or empty_table end, max_items_in_set = 1, dont_save = true, no_edit = function(self) return #self.operations <= 1 end },
		{ category = "General", id = "Operation",                              editor = "text",   default = "", no_edit = true },
		{ category = "General", id = "Seed",          name = "Fixed Seed",     editor = "number", default = false, buttons = {{name = "Rand", func = "RandSeed"}}, help = "Fixed seed to be used instead of the rand generation seed." },
		{ category = "General", id = "Comment",       name = "Comment",        editor = "text",   default = "", dont_recalc = true },
		
		{ category = "Stats",   id = "RunTime",       name = "Total Time",     editor = "number", default = -1, read_only = true, dont_save = true },
		{ category = "Stats",   id = "RawTime",       name = "Raw Time",       editor = "number", default = -1, read_only = true, dont_save = true, help = "Time required to compute the underlying grid operation only. Not always available." },
		{ category = "Stats",   id = "RunError",      name = "Error",          editor = "text",   default = false, read_only = true, dont_save = true },
		{ category = "Stats",   id = "ParamValues",   name = "Params",         editor = "text",   default = false, lines = 1, max_lines = 3, read_only = true, dont_save = true },
		
		{ category = "Preview", id = "OutputSelect",  name = "Output Select",  editor = "choice", default = false, items = output_names, max_items_in_set = 1, no_edit = no_outputs },
		{ category = "Preview", id = "OutputSize",    name = "Output Size",    editor = "point2d",  default = false, read_only = true, dont_save = true, no_edit = no_outputs },
		{ category = "Preview", id = "OutputLims",    name = "Output Lims",    editor = "range",  default = false, scale = preview_recision, read_only = true, dont_save = true, no_edit = no_outputs },
		{ category = "Preview", id = "OutputType",    name = "Output Type",    editor = "text",   default = false, read_only = true, dont_save = true, no_edit = no_outputs },
		{ category = "Preview", id = "OutputPreview", name = "Output Grid",    editor = "grid",   default = false, min = preview_size, max = preview_size, read_only = true, dont_save = true, no_edit = no_outputs, color = PropGetter("OutputColor"), invalid_value = PropGetter("OutputInvalid") },
		{ category = "Preview", id = "OutputColor",   name = "Output Color",   editor = "bool",   default = false, no_edit = no_outputs },
		{ category = "Preview", id = "OutputInvalid", name = "Output Invalid", editor = "number", default = false, no_edit = no_outputs, read_only = PropIsFalse("OutputColor"), dont_save = false },
		{ category = "Preview", id = "AllowInspect", },
		{ category = "Preview", id = "OverlayAlpha",},
		{ category = "Preview", id = "OutputCurtain", },
		{ category = "Preview", id = "OutputHistogram", name = "Output Histogram", editor = "histogram", default = false, no_edit = no_outputs, read_only = true, dont_save = true, require_prop = "OutputPreview", img_back = black, color = RGB(192, 192, 192) },
		
		{ category = "Debug", id = "Breakpoint",    name = "Breakpoint",    editor = "bool",   default = false, dont_recalc = true, dont_save = true },
		{ category = "Debug", id = "Profile",       name = "Profile",       editor = "bool",   default = false, dont_recalc = true, dont_save = true },
		{ category = "Debug", id = "PrintComment",  name = "Print Comment",  editor = "bool",   default = false, dont_recalc = true, require_prop = "Comment" },
		
	},
	
	GridOpType = "",
	EditorName = false,
	
	start_time = 0,
	recalc_on_change = true,
	proc = false,
	
	reset_props = false,
	
	inputs = false,
	input_props = false,
	input_fmt = false,
	input_bits = 0,
	
	outputs = false,
	output_props = false,
	output_default = false,
	
	prop_to_param = false,
	params = false,
	param_props = false,
	
	operations = false,
	operation_text_only = false,
	props_processed = false,
	grid_op_silent = false,
	
	run_err = false,
	ignored_err = false,
	exec_log = false,
	
	GatherParams = empty_func,
}

local function is_optional(obj, prop)
	return eval(prop.optional, obj, prop)
end

local function is_ignored(obj, prop)
	return eval(prop.ignore_errors, obj, prop)
end

local function is_disabled(obj, prop)
	return eval(prop.no_edit, obj, prop)
end

function OnMsg.ClassesPostprocess()
	ClassDescendants("GridOp", function(class, def)
		if not def.props_processed then
			print("GridOp class", class, "requires GridOpType value")
		end
		local prop_to_param, param_props
		local input_props, output_props, reset_props
		for _, prop in ipairs(def.properties) do
			if prop.grid_param then
				if not param_props then
					param_props = {}
					def.param_props = param_props
				end
				param_props[prop.id] = prop
			elseif prop.use_param then
				if not prop_to_param then
					prop_to_param = {}
					def.prop_to_param = prop_to_param
				end
				prop_to_param[prop.id] = prop.use_param
			end
			if prop.grid_input then
				if not input_props then
					input_props = {}
					def.input_props = input_props
				end
				input_props[prop.id] = prop
			end
			if prop.grid_output then
				if not output_props then
					output_props = {}
					def.output_props = output_props
					def.output_default = prop.id
				end
				output_props[prop.id] = prop
			end
			if prop.to_reset then
				if not reset_props then
					reset_props = {}
					def.reset_props = reset_props
				end
				reset_props[prop.id] = prop
			end
		end
	end)
end

function OnMsg.ClassesGenerate(classdefs)
	for class, def in pairs(classdefs) do
		local op_type = def.GridOpType
		if op_type then
			def.props_processed = true
			local operations = def.operations
			if op_type ~= "" then
				if operations then
					def.Operation = operations[1]
					if #operations > 1 then
						op_type = op_type .. ": " .. table.concat(operations, '-')
					end
				end
				def.EditorName = op_type
			end
			local prop_to_param, param_props
			local props = def.properties or empty_table
			local prop_idx = 1
			while prop_idx <= #props do
				local prop = props[prop_idx]
				local category = prop.category
				if prop.grid_param then
					local no_edit = prop.no_edit
					prop.no_edit = function(self, prop)
						return not self.UseParams or eval(no_edit, self, prop)
					end
				elseif prop.use_param then
					local no_edit = prop.no_edit
					local param_id = prop.id .. "Param"
					prop.use_param = param_id
					table.insert(props, prop_idx + 1, {
						id = param_id, name = prop.name .. " Param", editor = "choice",
						default = "", items = GridOpParams, grid_param = true, optional = true,
						category = category, operation = prop.operation,
						enabled_by = prop.enabled_by, no_edit = no_edit,
					})
					prop.no_edit = function(self, prop)
						return self.UseParams and self[param_id] ~= "" or eval(no_edit, self, prop)
					end
				end
				if prop.operation then
					local no_edit = prop.no_edit
					local dont_save = prop.dont_save
					local list = prop.operation
					if type(list) ~= "table" then
						list = { list }
					end
					local disable_by, enable_by
					for _, name in ipairs(list) do
						if string.starts_with(name, "!") then
							name = string.sub(name, 2)
							disable_by = table.create_set(disable_by, name, true)
						else
							enable_by = table.create_set(enable_by, name, true)
						end
					end
					prop.no_edit = function(self, prop)
						if disable_by and disable_by[self.Operation] or enable_by and not enable_by[self.Operation] then
							return true
						end
						return eval(no_edit, self, prop)
					end
					prop.dont_save = function(self, prop)
						if disable_by and disable_by[self.Operation] or enable_by and not enable_by[self.Operation] then
							return true
						end
						return eval(dont_save, self, prop)
					end
				end
				if prop.enabled_by then
					local no_edit = prop.no_edit
					local list = prop.enabled_by
					if type(list) ~= "table" then
						list = { list }
					end
					local disable_by, enable_by
					for _, name in ipairs(list) do
						if string.starts_with(name, "!") then
							name = string.sub(name, 2)
							disable_by = table.create_set(disable_by, name, true)
						else
							enable_by = table.create_set(enable_by, name, true)
						end
					end
					prop.no_edit = function(self, prop)
						for prop_id in pairs(disable_by) do
							if (self[prop_id] or "") ~= "" then
								return true
							end
						end
						if enable_by then
							local found
							for prop_id in pairs(enable_by) do
								if (self[prop_id] or "") ~= "" then
									found = true
									break
								end
							end
							if not found then
								return true
							end
						end
						return eval(no_edit, self, prop)
					end
				end
				if prop.optional and prop.help then
					prop.help = prop.help .. " (optional)"
				end
				if category == "Preview" or category == "Stats" or category == "Debug" then
					if prop.read_only and prop.dont_save == nil then
						prop.dont_save = true
						prop.to_reset = true
					end
					prop.no_validate = true
					prop.dont_recalc = true
				end
				prop_idx = prop_idx + 1
			end
		end
	end
end

function GridOp:RandSeed()
	self.Seed = AsyncRand()
	ObjModified(self)
end

function GridOp:SetOutputSelect(name)
	self.OutputSelect = name
	self.OutputSize = nil
	self.OutputLims = nil
	self.OutputType = nil
	self:ClearPreview()
end

function GridOp:ClearPreview()
	self.OutputPreview = nil
	self.OutputHistogram = nil
end

function GridOp:SetGridOutput(name, grid)
	local outputs = (name or "") ~= "" and self.outputs
	if outputs then
		assert(grid)
		outputs[name] = grid
		self:SetOutputSelect()
	end
end

function GridOp:GetGridInput(name)
	local inputs = (name or "") and self.inputs
	return inputs and inputs[name] or nil
end

function GridOp:GetOutputSelectGrid()
	local output = self.OutputSelect or self.output_default
	local name = output and self[output]
	return name and (self.outputs or empty_table)[name]
end

function GridOp:GetOutputSize()
	local size = self.OutputSize
	if not size then
		local grid = self:GetOutputSelectGrid()
		size = grid and point(grid:size()) or point20
		self.OutputSize = size
	end
	return size
end

function GridOp:GetOutputLims()
	local lims = self.OutputLims
	if not lims then
		local grid = self:GetOutputSelectGrid()
		lims = IsComputeGrid(grid) and range(GridMinMax(grid, preview_recision)) or range00
		self.OutputLims = lims
	end
	return lims
end

function GridOp:GetOutputType()
	local gtype = self.OutputType
	if not gtype then
		local grid = self:GetOutputSelectGrid()
		gtype = grid and GridGetPID(grid) or ""
		self.OutputType = gtype
	end
	return gtype
end

function GridOp:GetOutputPreview()
	local preview = self.OutputPreview
	if not preview then
		preview = self:GetOutputSelectGrid()
		if preview then
			preview = GridRepack(preview, "F")
			self.OutputPreview = preview
		end
	end
	return preview
end

function GridOp:GetOutputHistogram()
	local histogram = self.OutputHistogram
	if not histogram then
		local grid = self:GetOutputSelectGrid()
		if grid then
			grid = GridToCompute(grid)
			histogram = GridHistogram(grid, 256, nil, nil, 1000)
			self.OutputHistogram = histogram
		end
	end
	return histogram
end

function GridOp:SetOperations(opset)
	local op
	for key, value in pairs(opset) do
		if value then
			op = key
			break
		end
	end
	self.Operation = op
end

function GridOp:GetOperations()
	return self.Operation ~= "" and set(self.Operation) or set()
end

function GridOp:GetValue(prop_id)
	local prop_to_param = self.UseParams and self.prop_to_param
	local param_id = prop_to_param and prop_to_param[prop_id]
	local param = param_id and self[param_id] or ""
	if param ~= "" then
		return self.params and self.params[param]
	end
	return self[prop_id]
end

function GridOp:GetValueText(prop_id, default)
	local prop_to_param = self.UseParams and self.prop_to_param
	local param_id = prop_to_param and prop_to_param[prop_id]
	local param = param_id and self[param_id] or ""
	if param ~= "" then
		return "<GridOpParam><" .. param_id .. "></GridOpParam>", param
	end
	local value = self[prop_id]
	if value ~= default then
		return "<GridOpValue><" .. prop_id .. "></GridOpValue>", value
	end
	return ""
end

function GridOp:CollectTags(tags)
end

function GridOp:RunTest(state)
end

function GridOp:RunOp(state)
	local run_mode = state.run_mode
	if not self.Enabled or not self.RunModes[run_mode] then
		return
	end
	
	local test = state.test
	local grids = state.grids
	local refs = state.refs
	
	local params
	local param_props = self.param_props
	if param_props then
		params = not state.clean and self.params or {}
		self.params = params
		local state_params = state.params
		for id, prop in pairs(param_props) do
			if not is_disabled(self, prop) then
				local name = self[id] or ""
				if name ~= "" then
					if not test then
						-- TODO: remove non-existent params from the previous run
						local param = state_params[name]
						if not param then
							-- possible in partial runs
							param = params[name]
							state_params[name] = param
						end
						if param ~= nil then
							params[name] = param
						else
							return "Param Not Found: " .. name
						end
					end
				elseif not is_optional(self, prop) then
					return "Param Name Expected: " .. prop.name
				end
			end
		end
	end
	
	local outputs
	local output_props = self.output_props
	if output_props then
		outputs = {}
		self.outputs = outputs
		for id, prop in pairs(output_props) do
			if not is_disabled(self, prop) and not is_optional(self, prop) then
				local name = self[id] or ""
				if name == "" then
					return "Output Name Expected: " .. prop.name
				end
			end
		end
	end

	local inputs
	local input_props = self.input_props
	if input_props then
		local input_fmt, input_bits = self.input_fmt, self.input_bits
		inputs = not state.clean and self.inputs or {}
		self.inputs = inputs
		for id, prop in pairs(input_props) do
			if not is_disabled(self, prop) then
				local name = self[id] or ""
				if name ~= "" then
					if not test then
						local grid = grids[name]
						if not grid then
							-- possible in partial runs
							grid = inputs[name]
							grids[name] = grid
						end
						if grid then
							if input_fmt then
								grid = GridRepack(grid, input_fmt, input_bits)
							end
							inputs[name] = grid
						elseif not (output_props or empty_table)[id] then
							if not is_ignored(self, prop) then
								return "Input Not Found: " .. name
							end
						end
					else
						refs[name] = (refs[name] or 0) + 1
					end
				elseif not is_optional(self, prop) then
					return "Input Name Expected: " .. prop.name
				end
			end
		end
	end
	
	local operations = self.operations
	if operations and not table.find(operations, self.Operation) then
		return "Grid Operation Expected"
	end
	
	if test then
		self.RunTime = nil
		self:CollectTags(state.tags)
		return self:RunTest(state)
	end
	
	for id, prop in pairs(self.reset_props) do
		self[id] = nil
	end
	local exec_count = state.exec_count + 1
	state.exec_count = exec_count
	
	local name = self:GetFullName()
	local prev_rand = state.rand
	local rand = self.Seed or xxhash(state.rand, name)
	state.rand = rand
	
	local dump = state.dump
	if dump then
		dump("\nGridOp 0x%016X: %s", rand, name)
	end
	dbg(bp(self.Breakpoint))
	
	if self.Profile then
		FunctionProfilerStart()
	end
	
	self:ClearPreview()
	
	if run_mode ~= "GM" and self.PrintComment then
		print(self.Comment)
	end
	
	local prev_grid_op_silent = config.GridOpSilent
	config.GridOpSilent = self.grid_op_silent
	self.start_time = GetPreciseTicks()
	
	local err = self:Run(state)

	self.RunTime = GetPreciseTicks() - self.start_time
	config.GridOpSilent = prev_grid_op_silent
	state.rand = prev_rand -- restore the original seed, thus avoiding the order/count of operations affecting the randomness
	
	if self.Profile then
		FunctionProfilerStop("AppData/FunctionProfiler_" .. self.class .. ".txt")
	end
	
	if err then
		return err
	end
	
	if output_props then
		for id, prop in pairs(output_props) do
			local name = self[id] or ""
			if name ~= "" then
				local grid = outputs[name]
				if not grid and not is_optional(self, prop) then
					return "Output Missing: " .. name
				end
				if dump and grid then
					local w, h = grid:size()
					local t, b = IsComputeGrid(grid)
					dump("* grid '%s' %d x %d '%s%s' 0x%016X", name, w, h, t and tostring(t) or "", b and tostring(b) or "", xxhash(grid))
				end
				if run_mode == "GM" then
					local prev_grid = grids[name]
					if prev_grid then
						prev_grid:free()
					end
				end
				grids[name] = grid
			end
		end
	end
	
	state.proc:AddLog(self:GetLogMessage(), state)
	for _, msg in ipairs(self.exec_log) do
		state.proc:AddLog(msg, state, state.indent .. "    ")
	end
	self.exec_log = nil
	
	if run_mode == "GM" then
		self.inputs = nil
		self.outputs = nil
		self.params = nil
		--[[ There is no tracking for grid refs in GridOpRun "Code" !!!
		for name, grid in pairs(inputs) do
			refs[name] = refs[name] - 1
			if grid ~= grids[name] then
				grid:free()
			end
		end
		for name, grid in pairs(grids) do
			if (refs[name] or 0) <= 0 then
				grid:free()
				grids[name] = nil
			end
		end
		--]]
	end
end

function GridOp:AddExecLog(msg)
	self.exec_log = table.create_add(self.exec_log, msg)
end

function GridOp:GetFullName()
	return string.strip_tags(TTranslate(Untranslated(self:GetLogText()), self, false))
end

function GridOp:GetLogMessage()
	if self.RunTime <= 1 then return end
	return string.format("%s: %d ms", self:GetFullName(), self.RunTime)
end

function GridOp:GetParamValues()
	local prop_to_param = self.UseParams and self.prop_to_param
	local params = self.params
	if not next(params) or not next(prop_to_param) then
		return ""
	end
	local list, passed = {}, {}
	for prop_id, param_id in pairs(prop_to_param) do
		local param = param_id and self[param_id] or ""
		if not passed[param] then
			passed[param] = true
			local value = param ~= "" and params[param]
			if value then
				list[#list + 1] = string.format("%s = %s", param, tostring(value))
			end
		end
	end
	table.sort(list)
	return table.concat(list, ", ")
end

function GridOp:Run()
end

function GridOp:GetError()
	local err = self.run_err
	if err and not warnings[err] then
		return err
	end
end
function GridOp:GetWarning()
	local err = self.run_err
	if err and warnings[err] then
		return err
	end
end

function GridOp:GetRunError()
	return self.run_err or self.ignored_err
end

function GridOp:GetEditorText()
	if self.Operation == "" then
		return "<GridOpType>"
	elseif self.operation_text_only then
		return "<Operation>"
	else
		return "<GridOpType> <Operation>"
	end
end

function GridOp:GetLogText()
	return self:GetEditorText()
end

function GridOp:GetEditorView()
	local text = self:GetEditorText() or ""
	if text == "" then
		text = "<GridOpType>"
	end
	local my_run_modes = self.RunModes
	local run_mode = (self:GetPreset() or empty_table).RunMode
	if run_mode and not my_run_modes[run_mode] then
		text = "<style GedComment>--</style>"
	elseif not self.Enabled then
		text = "[<style GedHighlight>Disabled</style>] " .. text
	elseif self.run_err then
		local style = warnings[self.run_err] and "GedWarning" or "GedError"
		text = text .. ": <style " .. style .. ">" .. self.run_err .. "</style>"
	elseif self.ignored_err then
		text = "[<style GedHighlight>Ignored</style>] " .. text
	--[[
	elseif my_run_modes ~= all_run_modes then
		text = " <style GedConsole>[" .. table.concat(SetToList(my_run_modes), ",") .. "]</style> " .. text
	--]]
	elseif self.RunTime > 0 then
		text = text .. " <color 128 128 128><RunTime></color>"
	end
	if (self.Comment or "") ~= "" then
		text = "<style GedComment><Comment></style>\n" .. text
	end
	return Untranslated(text)
end

function GridOp:GetPreset()
	return GetParentTable(self)
end

function GridOp:Recalc()
	local proc = self.proc
	if proc then
		RecalcProc(proc, self)
	end
end

function GridOp:OnEditorSetProperty(prop_id, old_value, ged)
	local proc = self.recalc_on_change and self.proc
	if not proc then return end
	local meta = self:GetPropertyMetadata(prop_id) or empty_table
	if meta.dont_recalc then return end
	RecalcProc(proc, self)
end

----

DefineClass.GridOpComment = {
	__parents = { "GridOp" },
	GridOpType = "Comment",
	recalc_on_change = false,
}

function GridOpComment:GetEditorView()
	if (self.Comment or "") ~= "" then
		return Untranslated("<style GedComment><Comment></style>")
	end
	return ""
end

----

local function GridOpItems(grid_op, def, callback)
	local items = {}
	local parent = grid_op and grid_op:GetPreset()
	if not parent then
		return {}
	end
	ForEachPresetExtended(parent.class, function(preset)
		local is_local = preset == parent
		for _, op in ipairs(preset) do
			callback(op, items, is_local)
		end
	end)
	local names = table.keys(items, true)
	if def then
		table.insert(names, 1, def)
	end
	return names
end

function GridOpOutputNames(grid_op)
	return GridOpItems(grid_op, nil, function(op, items)
		for _, prop in ipairs(op:GetProperties() or empty_table) do
			if prop.grid_output then
				items[op[prop.id]] = true
			end
		end
	end)
end

function GridOpParams(grid_op)
	return GridOpItems(grid_op, "", function(op, params, is_local)
		op:GatherParams(params, is_local)
	end)
end

local function ScaleItems()
	return table.keys2(const.Scale, true, "", -1)
end

local mapdata_items
local function MapdataItems()
	if not mapdata_items then
		mapdata_items = {}
		for i, prop in ipairs(MapDataPreset:GetProperties()) do
			mapdata_items[i] = { value = prop.id, text = prop.id or prop.name }
			mapdata_items[prop.id] = prop.id or prop.name
		end
		table.sortby_field(mapdata_items, "text")
	end
	return mapdata_items
end

DefineClass.GridOpParam = {
	__parents = { "GridOp" },
	properties = {
		{ category = "General", id = "ParamName",  name = "Name",  editor = "combo", default = "", items = GridOpParams },
		{ category = "General", id = "ParamLocal", name = "Local", editor = "bool",  default = false },

		{ category = "General", id = "ParamType",  name = "Type",       editor = "choice", default = "",    items = GetTerrainNamesCombo(), operation = "Type" },
		{ category = "General", id = "StoreName",   name = "Store Name", editor = "bool",   default = false, operation = "Type" },
		{ category = "General", id = "TypePreview", name = "Preview",    editor = "image",  default = false, img_size = 128, img_box = 1, base_color_map = true, dont_save = true, operation = "Type" },
		--Color
		{ category = "General", id = "ParamColor",  name = "Color", editor = "color",  default = white, operation = "Color" },
		{ category = "General", id = "R",           name = "R",     editor = "number", default = 255, min = 0, max = 255, slider = true, dont_save = true, buttons_step = 1, operation = "Color" },
		{ category = "General", id = "G",           name = "G",     editor = "number", default = 255, min = 0, max = 255, slider = true, dont_save = true, buttons_step = 1, operation = "Color" },
		{ category = "General", id = "B",           name = "B",     editor = "number", default = 255, min = 0, max = 255, slider = true, dont_save = true, buttons_step = 1, operation = "Color" },
		--Param eval
		{ category = "General", id = "ParamValue", name = "Value", editor = "text", default = "", operation = "Expression" },
		{ category = "General", id = "ParamFunc",  name = "Value", editor = "func", default = false, lines = 1, max_lines = 100, params = "state", operation = "Func" },
		{ category = "General", id = "ParamConstGroup",  name = "Const Group", editor = "choice", default = "Default", items = PresetGroupsCombo("ConstDef"), operation = "Const" },
		{ category = "General", id = "ParamConstId",  name = "Const Name", editor = "preset_id", default = false, preset_class = "ConstDef", preset_group = PropGetter("ParamConstGroup"), operation = "Const" },
		{ category = "General", id = "ParamProp",  name = "Prop", editor = "choice", default = false, items = MapdataItems, operation = "Mapdata" },
		{ category = "General", id = "ParamScale",  name = "Scale", editor = "choice", default = "", items = ScaleItems, operation = {"Const", "Mapdata"} },
		{ category = "Preview", id = "ParamPreview", name = "Evaluated", editor = "text", default = "", lines = 1, max_lines = 10, read_only = true, dont_save = true },
	},
	GridOpType = "Param",
	param_value = Undefined(),
	operations = {"Expression", "Func", "Const", "Mapdata", "Color", "Type"},
}

function GridOpParam:GatherParams(params, is_local)
	if not self.ParamLocal or is_local then 
		params[self.ParamName] = true
	end
end

function GridOpParam:GetParamStr()
	local op = self.Operation
	if op == "Expression" then
		return self.ParamValue
	elseif op == "Const" or op == "Mapdata" then
		local str
		if op == "Const" then
			local preset = table.get(Presets, "ConstDef", self.ParamConstGroup, self.ParamConstId or self.ParamName)
			str = preset and preset:GetLuaCode()
		elseif self.ParamProp ~= "" then
			str = "mapdata." .. (self.ParamProp or self.ParamName)
		end
		if str and self.ParamScale ~= "" then
			if self.ParamScale == -1 then
				str = "-" .. str
			else
				str = str .. " / " .. self.ParamScale
			end
		end
		return str or "?"
	elseif op == "Color" then
		return string.format("%d %d %d", GetRGB(self.ParamColor))
	elseif op == "Type" then 
		return tostring(self.ParamType)
	else
		return "..."
	end
end

function GridOpParam:GetParam(state)
	self.param_value = nil
	local success, value = true
	local op = self.Operation
	if op == "Expression" then
		local func, err = load("return " .. self.ParamValue, nil, nil, state.env)
		if not func then
			return nil, err
		end
		success, value = pcall(func, state)
	elseif op == "Func" then
		success, value = pcall(self.ParamFunc, state)
	elseif op == "Const" or op == "Mapdata" then
		if op == "Const" then
			local group
			local global_name = GlobalConstGroups[self.ParamConstGroup]
			if global_name then
				group = _G[global_name]
			else
				group = const[self.ParamConstGroup]
			end
			value = group and group[self.ParamConstId or self.ParamName]
		else
			value = table.get(Maps, state.map_slot, "mapdata", self.ParamProp or self.ParamName)
		end
		if type(value) == "number" and self.ParamScale ~= "" then
			if self.ParamScale == -1 then
				value = -value
			else
				local scale = const.Scale[self.ParamScale] or 1
				value = value/ scale
			end
		end
	elseif op == "Color" then
		return self.ParamColor
	elseif op == "Type" then
		if self.StoreName then
			return self.ParamType
		end
		return GetTerrainTextureIndex(self.ParamType)
	end
	if not success then
		return nil, value
	end
	if value == nil then
		return nil, "Failed to evaluate"
	end
	self.param_value = value
	return value
end

function GridOpParam:Run(state)
	if self.ParamName == "" then
		return "Missing Param Name"
	end
	local value, err = self:GetParam(state)
	if err then
		return err
	end
	local dump = state.dump
	if value == nil then
		if dump then
			dump("* Missing param")
		end
		return
	end
	state.params[self.ParamName] = value
	if dump then
		dump("* %s '%s' = %s", type(value), self.ParamName, ValueToLuaCode(value))
	end
end

function GridOpParam:GetEditorText()
	local str = "<GridOpParam><ParamName></GridOpParam> = <GridOpValue><ParamStr></GridOpValue>"
	if self.ParamLocal then
		str = "local " .. str
	end
	return str
end



function GridOpParam:GetParamPreview()
	if not self.proc or self.param_value == Undefined() then
		return ""
	end
	return ValueToLuaCode(self.param_value)
end

function GridOpParam:GetTypePreview()
	return GetTerrainTexturePreview(self.ParamType)
end

function GridOpParam:SetParamColor(value)
	self.ParamColor = value
	self.R, self.G, self.B = GetRGB(value or self:GetDefaultPropertyValue("ParamColor"))
	ObjModified(self)
end

function GridOpParam:SetB(c) self:SetParamColor(SetB(self.ParamColor, c or self:GetDefaultPropertyValue("R"))) end
function GridOpParam:SetR(c) self:SetParamColor(SetR(self.ParamColor, c or self:GetDefaultPropertyValue("G"))) end
function GridOpParam:SetG(c) self:SetParamColor(SetG(self.ParamColor, c or self:GetDefaultPropertyValue("G"))) end

----

DefineClass.GridOpRun = {
	__parents = { "GridOp" },
	properties = {
		{ category = "General", id = "Sequence",   name = "Sequence",     editor = "preset_id", default = "", preset_class = function(self) return (self:GetPreset() or empty_table).class end, operation = "Proc" },
		{ category = "General", id = "Iterations", name = "Iterations",   editor = "number",    default = 1, min = 1, operation = "Proc" },
		{ category = "General", id = "MultiInput", name = "Multi Input",  editor = "bool",      default = false, operation = "Func" },
		{ category = "General", id = "InputName",  name = "Input Name",   editor = "combo",     default = "", items = GridOpOutputNames, grid_input = true, optional = true, operation = {"Code", "Func"} },
		{ category = "General", id = "InputName2", name = "Input Name 2", editor = "combo",     default = "", items = GridOpOutputNames, grid_input = true, optional = true, operation = "Func", require_prop = "MultiInput" },
		{ category = "General", id = "InputName3", name = "Input Name 3", editor = "combo",     default = "", items = GridOpOutputNames, grid_input = true, optional = true, operation = "Func", require_prop = "MultiInput" },
		{ category = "General", id = "OutputName", name = "Output Name",  editor = "combo",     default = "", items = GridOpOutputNames, grid_output = true, optional = true, operation = {"Code", "Func"} },
		{ category = "General", id = "Tags",       name = "Tags",         editor = "set",       items = {"Terrain", "Objects"}, default = false },
		{ category = "General", id = "Code",       name = "Code",         editor = "func",      default = false, lines = 1, max_lines = 100, params = "state, grid", operation = "Code" },
		{ category = "General", id = "Func",       name = "Func",         editor = "text",      default = "", operation = "Func" },
		{ category = "General", id = "Param1",     name = "Param 1",      editor = "choice",    default = "", operation = "Func", items = GridOpParams, optional = true, grid_param = true },
		{ category = "General", id = "Param2",     name = "Param 2",      editor = "choice",    default = "", operation = "Func", items = GridOpParams, optional = true, grid_param = true },
		{ category = "General", id = "Param3",     name = "Param 3",      editor = "choice",    default = "", operation = "Func", items = GridOpParams, optional = true, grid_param = true },
	},
	GridOpType = "Run",
	operations = {"Proc", "Code", "Func"},
}


function GridOpRun:CollectTags(tags)
	table.append(tags, self.tags)
end

function GridOpRun:GetEditorText()
	local op = self.Operation
	if op == "Proc" then
		local iters = self.Iterations > 1 and " x <GridOpValue><Iterations></GridOpValue>" or ""
		return "<GridOpType> <GridOpStr><Sequence></GridOpStr>" .. iters
	elseif op == "Func" then
		if self.Func == "" then
			return "<GridOpType>"
		end
		local params = {}
		if self.InputName ~= "" then
			params[1] = "<GridOpName><InputName></GridOpName>"
		end
		if self.MultiInput then
			if self.InputName2 ~= "" then
				params[#params + 1] = "<GridOpName><InputName2></GridOpName>"
			end
			if self.InputName3 ~= "" then
				params[#params + 1] = "<GridOpName><InputName3></GridOpName>"
			end
		end
		if self.UseParams then
			if self.Param1 ~= "" then
				params[#params + 1] = "<GridOpParam><Param1></GridOpParam>"
			elseif self.Param2 ~= "" or self.Param3 ~= "" then
				params[#params + 1] = "nil"
			end
			if self.Param2 ~= "" then
				params[#params + 1] = "<GridOpParam><Param2></GridOpParam>"
			elseif self.Param3 ~= "" then
				params[#params + 1] = "nil"
			end
			if self.Param3 ~= "" then
				params[#params + 1] = "<GridOpParam><Param3></GridOpParam>"
			end
		end
		local params_str = #params > 0 and table.concat(params, ", ") or ""
		local func_str = "<GridOpGlobal><Func></GridOpGlobal>(" .. params_str .. ")"
		if self.OutputName ~= "" then
			return "<GridOpName><OutputName></GridOpName> = " .. func_str
		end
		return "<GridOpType> " .. func_str
	elseif op == "Code" then
		local source = FuncSource[self.Code]
		local source_str = ""
		if source and source[3] then
			source_str = "\n<style GedConsole>" .. table.concat(source[3], "\n") .. "</style>"
		end
		if self.OutputName ~= "" then
			if self.InputName ~= "" then
				return "<GridOpName><OutputName></GridOpName> = <GridOpType>(<GridOpName><InputName></GridOpName>)" .. source_str
			end
			return "<GridOpName><OutputName></GridOpName> = <GridOpType>()" .. source_str
		end
		if self.InputName ~= "" then
			return "<GridOpType> <Operation>(<GridOpName><InputName></GridOpName>)" .. source_str
		end
		return "<GridOpType>" .. source_str
	end
	return GridOp.GetEditorText(self)
end

function GridOpRun:GetLogText()
	if self.Operation == "Code" then
		return "Run Code"
	end
	return GridOp.GetLogText(self)
end

function GridOpRun:GetTarget(state)
	local sequences = {}
	local parent = state.proc
	ForEachPreset(parent.class, function(preset, group, sequence, sequences)
		if preset.id == sequence then
			sequences[#sequences + 1] = preset
		end
	end, self.Sequence, sequences)
	if #sequences == 0 then
		return nil, "Cannot Find Sequence: " .. self.Sequence
	elseif #sequences > 1 then
		return nil, "Multiple Sequences Named: " .. self.Sequence
	elseif sequences[1] == parent then
		return nil, "Cannot Run Itself: " .. self.Sequence
	end
	return sequences[1]
end

function GridOpRun:RunTest(state)
	local op = self.Operation
	if op == "Proc" then
		local target, err = self:GetTarget(state)
		if err then
			return err
		end
		self.target = target
		for it = 1,self.Iterations do
			local err = target:RunOps(state)
			if err then
				return err
			end
		end
	elseif op == "Code" then
		local source = FuncSource[self.Code]
		if source and source[4] then
			return source[4]
		end
	elseif op == "Func" then
		local name = self.Func or ""
		if name == "" then
			return "Function name expected"
		end
		if not _G[name] then
			return "No such global function"
		end
	end
end

function GridOpRun:Run(state)
	local op = self.Operation
	if op == "Proc" then
		local target = self.target
		if not target then
			return "Gather Run Error"
		end
		state.running = state.running or {}
		if state.running[target] then
			return "Infinite Recursion"
		end
		state.completed = state.completed or {}
		if state.completed[target] and target.RunOnce then
			return
		end
		state.running[target] = true
		local iters_str = self.Iterations > 1 and " x " .. self.Iterations or ""
		state.proc:AddLog("Running " .. self.Sequence .. iters_str, state)
		for it = 1,self.Iterations do
			local err = target:RunOps(state)
			if err then
				return err
			end
		end
		state.running[target] = nil
		state.completed[target] = true
	else
		local input_grid = self:GetGridInput(self.InputName)
		if self.InputName ~= "" and not input_grid then
			return "Input grid " .. self.InputName .. "not found"
		end
		local success, err, output_grid
		if op == "Code" then
			success, err, output_grid = sprocall(self.Code, state, input_grid)
		elseif op == "Func" then
			local params = self.UseParams and self.params
			local param1 = params and params[self.Param1] or nil
			local param2 = params and params[self.Param2] or nil
			local param3 = params and params[self.Param3] or nil
			local input_grid2, input_grid3
			if self.MultiInput then
				input_grid2 = self:GetGridInput(self.InputName2)
				input_grid3 = self:GetGridInput(self.InputName3)
				if self.InputName2 ~= "" and not input_grid2 then
					return "Input grid " .. self.InputName2 .. " not found"
				end
				if self.InputName3 ~= "" and not input_grid3 then
					return "Input grid " .. self.InputName3 .. " not found"
				end
			end
			local func = _G[self.Func]
			if not input_grid2 and not input_grid3 then
				success, output_grid = sprocall(func, input_grid, param1, param2, param3)
			elseif not input_grid3 then
				success, output_grid = sprocall(func, input_grid, input_grid2, param1, param2, param3)
			else
				success, output_grid = sprocall(func, input_grid, input_grid2, input_grid3, param1, param2, param3)
			end
			if not success then
				err = output_grid
			end
		end
		if err then
			return err
		end
		if self.OutputName ~= "" then
			if not output_grid then
				return "Grid result expected"
			end
			self:SetGridOutput(self.OutputName, output_grid)
		end
	end
end

----

DefineClass.GridOpDir = {
	__parents = { "GridOp" },
	properties = {
		{ category = "General", id = "BaseDir", name = "Base Dir", editor = "browse", default = "", folder = "svnAssets" },
	},
	GridOpType = "Directory Change",
}

function GridOpDir:GetEditorText()
	return "Set Directory <GridOpStr><BaseDir></GridOpStr>"
end

function GridOpDir:SetBaseDir(path)
	local path, fname, ext = SplitPath(path)
	self.BaseDir = SlashTerminate(path)
end

function GridOpDir:Run(state)
	if self.BaseDir == "" then
		return "Base Dir Expected"
	end
	if not io.exists(self.BaseDir) then
		return "Base Dir Do Not Exists"
	end
	state.base_dir = self.BaseDir
end

local function GridOpBaseDirs(grid_op)
	local base_dirs = GridOpItems(grid_op, "svnAssets/Source/MapGen", function(op, items)
		if IsKindOf(op, "GridOpDir") then
			items[op.BaseDir] = true
		end
	end)
	return base_dirs
end

----

DefineClass.GridOpOutput = {
	__parents = { "GridOp", "GridInspect" },
	properties = {
		{ category = "General", id = "OutputName",    name = "Output Name", editor = "combo",  default = "", items = GridOpOutputNames, grid_output = true },
	},
	GridOpType = "",
}

function GridOpOutput:GetEditorText()
	local op_str = GridOp.GetEditorText(self)
	return op_str .. " to <GridOpName><OutputName></GridOpName>"
end

function GridOpOutput:Run(state)
	local err, grid = self:GetGridOutput(state)
	if grid then
		self:SetGridOutput(self.OutputName, grid)
		self:AutoStartInspect(state)
	end
	return err
end

function GridOpOutput:GetGridOutput(state)
end

function GridOpOutput:OnEditorSetProperty(prop_id, old_value, ged)
	if prop_id == "OutputColor" or prop_id == "OutputInvalid" then
		self:RestartInspect()
	end
end

function GridOpOutput:GetInspectInfo()
	if not self.outputs or not self.OutputName or not self.outputs[self.OutputName] then return end

	local grid = self.outputs[self.OutputName]
	local palette = self.palette or {}
	local dbg_grid = GridDest(grid)

	if self.OutputColor then
		local invalid = self.OutputInvalid
		if invalid and GridFind(grid, invalid) then
			local min, max = GridMinMax(grid)
			local invalid_mask = GridDest(grid)
			local src_grid = grid
			GridMask(grid, invalid_mask, invalid)
			if invalid <= min then
				src_grid = GridReplace(src_grid, dbg_grid, invalid, max)
			elseif invalid >= max then
				src_grid = GridReplace(src_grid, dbg_grid, invalid, min)
			end
			GridNormalize(src_grid, dbg_grid, 1, 255)
			GridPaint(dbg_grid, invalid_mask, 0)
			FillColorTableHSB(palette, 1, 255)
			palette[0] = black
		else
			GridNormalize(grid, dbg_grid, 0, 255)
			FillColorTableHSB(palette)
		end
	else
		GridNormalize(grid, dbg_grid, 0, 255)
		local cfrom, cto = black, white
		local InterpolateRGB = InterpolateRGB
		for i=1,254 do
			palette[i] = InterpolateRGB(cfrom, cto, i, 255)
		end
		palette[0], palette[255] = cfrom, cto
	end
	
	local function print_concat(tbl)
		return table.concat(tbl, " ")
	end
	
	local on_move = function(pos)
		if not self.AllowInspect then
			return
		end
		local mx, my = pos:xy()
		local gvalue, gx, gy = GridMapGet(grid, mx, my)
		local tmp = { "",
			print_concat{"grid_name:", self.OutputName},
			print_concat{"map:", DivToStr(mx, guim), ":", DivToStr(my, guim), "(m)"},
			print_concat{"grid:", gx, ":", gy},
			print_concat{"grid value:", gvalue},
		}
		return table.concat(tmp, "\n")
	end
	
	return dbg_grid, palette, on_move
end

----

DefineClass.GridOpInput = {
	__parents = { "GridOp" },
	properties = {
		{ category = "General", id = "InputName", name = "Input Name", editor = "combo", default = "", items = GridOpOutputNames, grid_input = true },
	},
	GridOpType = "",
}

function GridOpInput:GetEditorText()
	local op_str = GridOp.GetEditorText(self)
	return op_str .. " <GridOpName><InputName></GridOpName>"
end

function GridOpInput:Run(state)
	return self:SetGridInput(state, self:GetGridInput(self.InputName))
end

function GridOpInput:SetGridInput(state, grid)
end

----

DefineClass.GridOpInputOutput = {
	__parents = { "GridOpInput", "GridOpOutput" },
	properties = {
		{ category = "Preview", id = "OutputCurtain", name = "Output Curtain (%)", editor = "number", default = 100, min = 0, max = 100, slider = true, dont_save = true },
	},
	input_preview = false,
	output_preview = false,
	curtain_preview = false,
	GridOpType = "",
}

function GridOpInputOutput:GetGridOutputFromInput(state, grid)
end

function GridOpInputOutput:SetGridInput(state, input)
	return self:GetGridOutputFromInput(state, input)
end

function GridOpInputOutput:GetGridOutput(state)
	return GridOpInput.Run(self, state)
end

function GridOpInputOutput:Run(state)
	return GridOpOutput.Run(self, state)
end

function GridOpInputOutput:ClearPreview()
	self.input_preview = nil
	self.output_preview = nil
	self.OutputPreview = nil
	self.OutputHistogram = nil
end

function GridOpInputOutput:GetEditorText()
	local ops_str = GridOp.GetEditorText(self)
	if self.InputName == self.OutputName then
		return ops_str .. " <GridOpName><OutputName></GridOpName>"
	end
	return ops_str .. " <GridOpName><InputName></GridOpName> to <GridOpName><OutputName></GridOpName>"
end

function GridOpInputOutput:SetOutputCurtain(curtain)
	self.OutputCurtain = curtain
	self.OutputPreview = nil
end

function GridOpInputOutput:GetOutputPreview()
	local preview = self.OutputPreview
	if not preview then
		local output = self.output_preview
		if not output then
			output = self:GetOutputSelectGrid()
			if output then
				output = GridRepack(output, "F")
				self.output_preview = output
			end
		end
		preview = output
		local input = self.input_preview or (self.inputs or empty_table)[self.InputName]
		if output and input then
			local curtain_pct = self.OutputCurtain
			if curtain_pct < 100 then
				input = GridRepack(input, "F")
				local w, h = output:size()
				local w1, h1 = input:size()
				if w1 ~= w or h1 ~= h then
					input = GridResample(input, w, h)
				end
				self.input_preview = input
				preview = input
				if curtain_pct > 0 then
					local curtain = MulDivRound(w, curtain_pct, 100)
					preview = self.curtain_preview or GridDest(output)
					self.curtain_preview = preview
					GridCurtain(output, preview, input, curtain)
				end
			end
			self.OutputPreview = preview
		end
	end
	return preview
end

----

local ref_available = function(self) return self.RefName ~= "" end
local grid_fmts = {"", "float", "uint16", "uint8"}
local function GridTypeToFmt(gt)
	if gt == "float" then
		return "f", 32
	elseif gt == "uint16" then
		return "u", 16
	elseif gt == "uint8" then
		return "u", 8
	end
end

DefineClass.GridOpDest = {
	__parents = { "GridOpOutput" },
	properties = {
		{ category = "General", id = "RefName",     name = "Grid Reference", editor = "combo", default = "", items = GridOpOutputNames, grid_input = true, optional = true, help = "Needed to match the same grid size and type" },
		{ category = "General", id = "Width",       name = "Grid Width",     editor = "number", default = 0, min = 0, use_param = true, no_edit = ref_available },
		{ category = "General", id = "Height",      name = "Grid Height",    editor = "number", default = 0, min = 0, use_param = true, no_edit = ref_available },
		{ category = "General", id = "GridType",    name = "Grid Type",      editor = "choice", default = "", items = grid_fmts, no_edit = ref_available },
	},
	GridDefault = false,
	GridOpType = "",
}

function GridOpDest:GetGridOutput(state)
	local grid
	local ref = self:GetGridInput(self.RefName)
	local value = self.GridDefault
	if ref then
		grid = GridDest(ref, value == 0)
	else
		local w = self:GetValue("Width")
		local h = self:GetValue("Height")
		local t, b = GridTypeToFmt(self.GridType)
		if not t then
			return "Grid Type Not Specified"
		end
		grid = NewComputeGrid(w, h, t, b)
	end
	if (value or 0) ~= 0 then
		GridFill(grid, value)
	end
	return nil, grid
end

----

DefineClass.GridOpCreate = {
	__parents = { "GridOpDest" },
	properties = {
		{ category = "General", id = "GridDefault", name = "Grid Default", editor = "number" },
	},
	GridDefault = 0,
	GridOpType = "Create",
}

function GridOpCreate:GetEditorText()
	return "Create <GridOpName><OutputName></GridOpName>"
end

----

DefineClass.GridOpFile = {
	__parents = { "PropertyObject" },
	properties = {
		{ category = "General", id = "FileRelative",   name = "File Relative", editor = "bool",   default = true },
		{ category = "General", id = "FileName",       name = "File Name",     editor = "browse", default = "", folder = GridOpBaseDirs, no_validate = true, allow_missing = function(self) return self.AllowMissing end },
		{ category = "General", id = "FileFormat",     name = "File Format",   editor = "choice", default = "", items = {"", "image", "grid", "raw8", "raw16"} },
		{ category = "Preview", id = "FilePath",       name = "File Path Game",editor = "text",   default = "", read_only = true, dont_save = true, buttons = {{name = "Locate", func = "DbgOpenFolder"}} },
		{ category = "Preview", id = "FilePathOs",     name = "File Path OS",  editor = "text",   default = "", read_only = true, dont_save = true },
	},
	AllowMissing = false,
	DefaultFormat = "image",
}

function GridOpFile:DbgOpenFolder(root, prop, ged)
	ged:LocateFile(self.FilePath)
end

function GridOpFile:SetFileName(path)
	if self.FileRelative then
		local dir, fname, ext = SplitPath(path)
		path = fname .. ext
	end
	self.FileName = path
end

function GridOpFile:ResolveFilePath(state)
	if self.FileRelative and not state.base_dir then
		return "Base Dir Not Set"
	end
	if self.FileName == "" then
		return "File Name Expected"
	end
	local path = self.FileName
	if self.FileRelative then
		path = state.base_dir .. path
	end
	if not self.AllowMissing and not io.exists(path) then
		return "File Does Not Exist"
	end
	self.FilePath = path
	return nil, path
end

function GridOpFile:GetFilePathOs()
	return ConvertToOSPath(self.FilePath)
end

function GridOpFile:ResolveFileFormat()
	local fmt = self.FileFormat
	if fmt == "" then
		local ext = string.lower(GetPathExt(self.FileName))
		if ext == "grid" then
			fmt = "grid"
		elseif ext == "r16" then
			fmt = "raw16"
		elseif ext == "raw" or ext == "r8" then
			fmt = "raw8"
		elseif ext == "tga" or ext == "png" or ext == "jpg" then
			fmt = "image"
		else
			fmt = self.DefaultFormat
		end
	end
	return fmt
end

----

local function not_img(op)
	return op:ResolveFileFormat() ~= "image"
end
	
DefineClass.GridOpRead = {
	__parents = { "GridOpOutput", "GridOpFile" },
	properties = {
		{ category = "General", id = "OutputName2",    name = "Output Name 2", editor = "combo",  default = "",    items = GridOpOutputNames, grid_output = true, optional = true, no_edit = not_img},
		{ category = "General", id = "OutputName3",    name = "Output Name 3", editor = "combo",  default = "",    items = GridOpOutputNames, grid_output = true, optional = true, no_edit = not_img },
		{ category = "General", id = "OutputName4",    name = "Output Name 4", editor = "combo",  default = "",    items = GridOpOutputNames, grid_output = true, optional = true, no_edit = not_img },
	},
	GridOpType = "Read",
}

function GridOpRead:GetEditorText()
	local outputs = { "<GridOpName><OutputName></GridOpName>" }
	if self.OutputName2 ~= "" then
		outputs[#outputs + 1] = "<GridOpName><OutputName2></GridOpName>"
	end
	if self.OutputName3 ~= "" then
		outputs[#outputs + 1] = "<GridOpName><OutputName3></GridOpName>"
	end
	if self.OutputName4 ~= "" then
		outputs[#outputs + 1] = "<GridOpName><OutputName4></GridOpName>"
	end
	local str = table.concat(outputs, ", ")
	str = "<GridOpType> " .. str .. " from <GridOpStr><FileName></GridOpStr>"
	if self.FileFormat ~= "" then
		str = str .. " as <GridOpValue><FileFormat></GridOpValue>"
	end
	return str
end

function GridOpRead:GetGridOutput(state)
	local err, path = self:ResolveFilePath(state)
	if err then
		return err
	end
	local grid
	local fmt = self:ResolveFileFormat()
	if fmt == "grid" then
		grid, err = GridReadFile(path)
	elseif fmt == "image" then
		local r, g, b, a = ImageToGrids(path)
		if not r then
			err = g
		else
			grid = r
			if self.OutputName2 ~= "" then
				self:SetGridOutput(self.OutputName2, g)
			end
			if self.OutputName3 ~= "" then
				self:SetGridOutput(self.OutputName3, b)
			end
			if self.OutputName4 ~= "" then
				self:SetGridOutput(self.OutputName4, a)
			end
		end
	elseif fmt == "raw16" then
		grid = NewComputeGrid(0, 0, "U", 16)
		err = GridLoadRaw(path, grid)
	elseif fmt == "raw8" then
		grid = NewComputeGrid(0, 0, "U", 8)
		err = GridLoadRaw(path, grid)
	else
		err = "Unknown File Format"
	end
	return err, grid
end

----

DefineClass.GridOpWrite = {
	__parents = { "GridOpInput", "GridOpFile" },
	properties = {
		{ category = "General", id = "Normalize", name = "Normalize", editor = "bool", default = true, no_edit = not_img },
	},
	GridOpType = "Write",
	FileRelative = false,
	AllowMissing = true,
	DefaultFormat = "",
}

function GridOpWrite:GetEditorText()
	local str = "<GridOpType> <GridOpName><InputName></GridOpName> to <GridOpStr><FileName></GridOpStr>"
	if self.FileFormat ~= "" then
		str = str .. " as <GridOpValue><FileFormat></GridOpValue>"
	end
	return str
end

function GridOpWrite:SetGridInput(state, grid)
	local err, path = self:ResolveFilePath(state)
	if err then
		return err
	end
	local dir = SplitPath(path)
	err = AsyncCreatePath(dir)
	if err then
		return err
	end
	local fmt = self:ResolveFileFormat()
	if fmt == "grid" then
		local success
		success, err = GridWriteFile(grid, path)
	elseif fmt == "image" then
		if self.Normalize then
			grid = GridNormalize(grid, GridDest(grid), 0, 255)
		end
		err = GridToImage(path, grid)
	elseif fmt == "raw8" then
		local grid_fmt, grid_bits = IsComputeGrid(grid)
		if grid_fmt ~= "U" or grid_bits ~= 8 then
			return "Incompatible grid format"
		end
		err = GridSaveRaw(path, grid)
	elseif fmt == "raw16" then
		local grid_fmt, grid_bits = IsComputeGrid(grid)
		if grid_fmt ~= "U" or grid_bits ~= 16 then
			return "Incompatible grid format"
		end
		err = GridSaveRaw(path, grid)
	else
		return "Unsupported File Format"
	end
	return err
end

----

local empty_kernel = {
	0, 0, 0,
	0, 1, 0,
	0, 0, 0
}

GridFilterKernels = {
	none = {
		name = "None",
		kernel = empty_kernel,
	},
	gaussian = {
		name = "Blur (Gaussian)",
		kernel = {
			1, 2, 1,
			2, 4, 2,
			1, 2, 1
		},
		scale = 16,
	},
	box = {
		name = "Blur (Box)",
		kernel = {
			1, 1, 1,
			1, 1, 1,
			1, 1, 1
		},
		scale = 9,
	},
	laplacian = {
		name = "Edges (Laplacian)",
		kernel = {
			-8, -11, -8,
			-11, 76, -11,
			-8, -11, -8,
		},
		scale = 76,
	},
	sobel = {
		name = "Slope (Sobel)",
		kernel = {
			-2, -2,  0,
			-2,  0,  2,
			 0,  2,  2,
		},
		scale = 6,
	},
	sharpen = {
		name = "Sharpen",
		kernel = {
			 0, -1,  0,
			-1,  5, -1,
			 0, -1,  0
		},
		scale = 1,
	},
}

local function GridFilterKernelsCombo()
	local items = {}
	for id, kernel in pairs(GridFilterKernels) do
		kernel.id = id
		items[#items + 1] = { value = id, text = kernel.name }
	end
	table.sortby_field(items, "text")
	table.insert(items, 1, { value = "", text = "Custom" } )
	return items
end
	

DefineClass.GridOpFilter = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "Intensity",   name = "Filter Degree",  editor = "number",     default = 1, min = 1, max = 10, step = 1, buttons_step = 1, slider = true, help = "Defines the filter strength" },
		{ category = "General", id = "Strength",    name = "Filter Strength",editor = "number",     default = 100, min = 0, max = 100, scale = "%", slider = true },
		{ category = "General", id = "Filter",      name = "Filter Preset",  editor = "choice",     default = "none", items = GridFilterKernelsCombo, dont_save = true, operation = "Convolution" },
		{ category = "General", id = "Kernel",      name = "Filter Kernel",  editor = "prop_table", default = empty_kernel, operation = "Convolution" },
		{ category = "General", id = "Scale",       name = "Filter Scale",   editor = "number",     default = 0, operation = "Convolution" },
		{ category = "General", id = "Fast",        name = "Fast Mode",      editor = "bool",       default = true, operation = "Smooth" },
		{ category = "General", id = "RestoreLims", name = "Restore Limits", editor = "bool",       default = false },
	},
	GridOpType = "Filter",
	operations = {"Smooth", "Convolution"},
}

function GridOpFilter:SetFilter(value)
	local filter = GridFilterKernels[value]
	if not filter or not filter.kernel then
		return
	end
	self.Kernel = table.icopy(filter.kernel)
	self.Scale = filter.scale
end

function GridOpFilter:GetFilter()
	local kernel = self.Kernel
	local scale = self.Scale
	for id, filter in pairs(GridFilterKernels) do
		if scale == (filter.scale or 0) and table.iequal(kernel, filter.kernel) then
			return id
		end
	end
	return ""
end

function GridOpFilter:GetGridOutputFromInput(state, grid)
	local strength = self.Strength
	if strength == 0 or GridIsFlat(grid) then
		self:AddExecLog("Filter not affecting the output!")
		return nil, grid:clone()
	end
	local filtered
	local orig_fmt, orig_bytes
	local count = self.Intensity
	local op = self.Operation
	local restore = self.RestoreLims
	local compute_time = 0
	if op == "Convolution" then
		local kernel = self.Kernel
		if not kernel then
			return "Missing kernel"
		end
		local scale = self.Scale
		orig_fmt, orig_bytes = IsComputeGrid(grid)
		if orig_fmt ~= "F" then
			grid = GridRepack(grid, "F")
		else
			grid = grid:clone()
		end
		filtered = grid
		local tmp = GridDest(filtered)
		local st = GetPreciseTicks()
		for i=1,count do
			GridFilter(filtered, tmp, kernel, scale, restore)
			filtered, tmp = tmp, filtered
		end
		compute_time = GetPreciseTicks() - st
	elseif op == "Smooth" then
		filtered = GridDest(grid)
		local w, h = grid:size()
		local fast = self.Fast
		if fast and (not IsPowerOf2(w) or not IsPowerOf2(h)) then
			fast = false
			self:AddExecLog("Ignoring Fast smooth - the grid size is not a power of 2")
		end
		local st = GetPreciseTicks()
		GridSmooth(grid, filtered, count, fast, restore)
		compute_time = GetPreciseTicks() - st
	end
	self.RawTime = compute_time
	if strength < 100 then
		GridLerp(grid, filtered, filtered, strength, 0, 100)
	end
	if orig_fmt then
		local fmt, bytes = IsComputeGrid(filtered)
		if orig_fmt ~= fmt or orig_bytes ~= bytes then
			GridRound(filtered)
			filtered = GridRepack(filtered, orig_fmt, orig_bytes, false, "clamp")
		end
	end
	return nil, filtered
end

function GridOpFilter:GetEditorText()
	local op = self.Operation
	local str_intensity = self.Intensity > 1 and " (<GridOpValue>x" .. self.Intensity .. "</GridOpValue>)" or ""
	if op == "Smooth" then
		local str = "Smooth <GridOpName><InputName></GridOpName>" .. str_intensity
		if self.InputName ~= self.OutputName then
			str = str .. " to <GridOpName><OutputName></GridOpName>"
		end
		return str
	elseif op == "Convolution" then
		local str = "Apply <GridOpValue><Filter></GridOpValue> filter" .. str_intensity .. " in <GridOpName><InputName></GridOpName>"
		if self.InputName ~= self.OutputName then
			str = str .. " to <GridOpName><OutputName></GridOpName>"
		end
		return str
	end
	return GridOpInputOutput.GetEditorText(self)
end

----

DefineClass.GridOpLerp = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "TargetName", name = "Target Grid Name",  editor = "combo",  default = "", items = GridOpOutputNames, grid_input = true },
		{ category = "General", id = "MaskName",   name = "Mask Grid Name",    editor = "combo",  default = "", items = GridOpOutputNames, grid_input = true },
		{ category = "General", id = "Normalize",  name = "Mask Normalize",    editor = "bool",   default = true },
		{ category = "General", id = "MaskMin",    name = "Mask Min",          editor = "number", default = 0, enabled_by = "!Normalize" },
		{ category = "General", id = "MaskMax",    name = "Mask Max",          editor = "number", default = 100, enabled_by = "!Normalize" },
		{ category = "General", id = "Convert",    name = "Convert Grids",     editor = "bool",   default = true, help = "Allow converting the grid params to match" },
	},
	GridOpType = "Lerp",
}

function GridOpLerp:GetGridOutputFromInput(state, grid)
	local target = self:GetGridInput(self.TargetName)
	local mask = self:GetGridInput(self.MaskName)
	if self.Convert then
		target = GridMakeSame(target, grid)
		mask = GridMakeSame(mask, grid)
	end
	if GridIsFlat(mask) then
		return "Mask grid is flat!", grid:clone()
	end
	local res = GridDest(grid)
	if self.Normalize then
		GridLerp(grid, res, target, mask)
	else
		GridLerp(grid, res, target, mask, self.MaskMin, self.MaskMax)
	end
	return nil, res
end

function GridOpLerp:GetEditorText()
	return "Lerp <GridOpName><InputName></GridOpName> - <GridOpName><TargetName></GridOpName> in <GridOpName><OutputName></GridOpName>"
end

----

----

DefineClass.GridOpMorph = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "Binary",      name = "Binary", editor = "bool", default = true, operation = "!Fence" },
		{ category = "General", id = "Depth",       name = "Depth", editor = "number", default = 1, min = 1, use_param = true, },
		{ category = "General", id = "Tile",        name = "Tile",  editor = "number", default = 1, min = 1, use_param = true, },
		{ category = "General", id = "TargetValue", name = "Value", editor = "number", default = 0, use_param = true, operation = "Fence" },
	},
	GridOpType = "Morphology",
	operations = {"Erode", "Dilate", "Open", "Close", "OpenClose", "CloseOpen", "Fence" },
}

function GridOpMorph:GetGridOutputFromInput(state, grid)
	local depth, tile = self:GetValue("Depth"), self:GetValue("Tile")
	local dst, src = grid, grid
	local function SwitchGrids()
		if src == grid then
			src = GridDest(src)
		end
		dst, src = src, dst
	end
	local st = GetPreciseTicks()
	local binary = self.Binary
	local Dilate, Erode
	if binary then
		local w, h = grid:size()
		depth = Min(depth / tile, w/2, h/2)
		Dilate = function()
			for i = 1,depth do
				SwitchGrids()
				GridDilate(src, dst)
			end
		end
		Erode = function()
			for i = 1,depth do
				SwitchGrids()
				GridErode(src, dst)
			end
		end
	else
		Dilate = function()
			SwitchGrids()
			GridInvert(src, dst)
			SwitchGrids()
			GridDistance(src, dst, tile, depth)
			SwitchGrids()
			GridMask(src, dst, 0, depth - 1)
		end
		Erode = function()
			SwitchGrids()
			GridDistance(src, dst, tile, depth)
			SwitchGrids()
			GridMask(src, dst, depth)
		end
	end
	local op = self.Operation
	if op == "Erode" then
		Erode()
	elseif op == "Dilate" then
		Dilate()
	elseif op == "Open" then
		Erode()
		Dilate()
	elseif op == "Close" then
		Dilate()
		Erode()
	elseif op == "OpenClose" then
		Erode()
		Dilate()
		Dilate()
		Erode()
	elseif op == "CloseOpen" then
		Dilate()
		Erode()
		Erode()
		Dilate()
	elseif op == "Fence" then
		local value = self:GetValue("TargetValue")
		for i = 1,depth do
			SwitchGrids()
			GridFence(src, dst, value)
		end
	end
	self.RawTime = GetPreciseTicks() - st
	return nil, dst
end

function GridOpMorph:GetEditorText()
	local str = "Morph <Operation> <GridOpName><InputName></GridOpName>"
	if self.InputName ~= self.OutputName then
		str = str .. " to <GridOpName><OutputName></GridOpName>"
	end
	return str
end

----

DefineClass.GridOpConvert = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "GridType",    name = "Grid Type",      editor = "choice", default = "", items = {"", "float", "uint16", "uint8"}, operation = "Repack", no_edit = ref_available },
		{ category = "General", id = "RefName",     name = "Grid Reference", editor = "combo",  default = "", items = GridOpOutputNames, grid_input = true, optional = true, operation = "Repack", help = "Needed to match the same grid type" },
		{ category = "General", id = "GridRound",   name = "Round",          editor = "bool",   default = false, operation = "Repack" },
		{ category = "General", id = "GridClamp",   name = "Clamp",          editor = "bool",   default = false, operation = "Repack" },
		{ category = "General", id = "Granularity", name = "Granularity",    editor = "number", default = 1, operation = "Round" },
	},
	GridOpType = "Convert",
	operations = {"Invert", "Abs", "Not", "Round", "Copy", "Repack"},
}

function GridOpConvert:GetGridOutputFromInput(state, grid)
	local op = self.Operation
	if op == "Repack" then
		local t, b = GridTypeToFmt(self.GridType)
		if not t then
			local ref = self:GetGridInput(self.RefName)
			t, b = IsComputeGrid(ref)
			if not t then
				return "Grid Type Not Specified"
			end
		end
		local src = grid
		if self.GridRound then
			src = GridDest(src)
			GridRound(grid, src)
		end
		local w, h = grid:size()
		local output = NewComputeGrid(w, h, t, b)
		local st = GetPreciseTicks()
		local _, err = GridRepack(src, output, self.GridClamp)
		self.RawTime = GetPreciseTicks() - st 
		if err then
			return err
		end
		return nil, output
	end
	local res = GridDest(grid)
	local st = GetPreciseTicks()
	if op == "Abs" then
		GridAbs(grid, res)
	elseif op == "Not" then
		GridNot(grid, res)
	elseif op == "Invert" then
		GridInvert(grid, res)
	elseif op == "Round" then
		GridRound(grid, res, self.Granularity)
	elseif op == "Copy" then
		res:copy(grid)
	end
	self.RawTime = GetPreciseTicks() - st 
	return nil, res
end

function GridOpConvert:GetEditorText()
	local text = "<Operation>"
	if self.InputName ~= "" then
		text = text .. " <GridOpName><InputName></GridOpName>"
		if self.OutputName ~= "" and self.InputName ~= self.OutputName then
			text = text .. " to <GridOpName><OutputName></GridOpName>"
		end
	end
	if self.Operation == "Repack" then
		text = text .. " as <GridOpStr><GridType></GridOpStr>"
	end
	return text
end

----

local function ExtendModeItems()
	return {
		{ value = 0, text = "" },
		{ value = 1, text = "Filled" },
		{ value = 2, text = "Centered" },
	}
end

DefineClass.GridOpResample = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "RefName",       name = "Ref Name",       editor = "combo",  default = "", items = GridOpOutputNames, grid_input = true, optional = true, help = "Needed to match the same grid size and type" },
		{ category = "General", id = "Width",         name = "Width",          editor = "number", default = 256, min = 0, use_param = true, enabled_by = "!RefName" },
		{ category = "General", id = "Height",        name = "Height",         editor = "number", default = 256, min = 0, use_param = true, enabled_by = "!RefName" },
		{ category = "General", id = "InPercents",    name = "In Percents",    editor = "bool",   default = false, enabled_by = "!RefName" },
		{ category = "General", id = "Interpolate",   name = "Interpolate",    editor = "bool",   default = true, operation = "Resample" },
		{ category = "General", id = "RestoreLims",   name = "Restore Limits", editor = "bool",   default = false, operation = "Resample" },
		{ category = "General", id = "ExtendMode",    name = "Mode",           editor = "choice", default = 0, items = ExtendModeItems, operation = "Extend" },
	},
	GridOpType = "Change Dimensions",
	operations = {"Resample", "Extend"},
	operation_text_only = true,
}

local function CanFastResample(dim2, dim1)
	if dim2 == dim1 then
		return
	end
	local dir = 1
	if dim1 > dim2 then
		dim2, dim1 = dim1, dim2
		dir = -1
	end
	if dim2 % dim1 ~= 0 then
		return
	end
	local k = dim2 / dim1
	if not IsPowerOf2(k) then
		return
	end
	return k * dir
end

function GridOpResample:GetGridOutputFromInput(state, grid)
	local w, h
	local gw, gh = grid:size()
	local ref = self:GetGridInput(self.RefName)
	if ref then
		w, h = ref:size()
	else
		w = self:GetValue("Width")
		h = self:GetValue("Height")
		if self.InPercents then
			w = MulDivRound(gw, w, 100)
			h = MulDivRound(gh, h, 100)
		end
	end
	if w == 0 or h == 0 then
		return "Invalid Size"
	end
	if w == gw and h == gh then
		return nil, grid:clone()
	end
	local op = self.Operation
	if op == "Resample" then
		local interpolate, restore = self.Interpolate, self.RestoreLims
		if interpolate then
			local kw, kh = CanFastResample(gw, w), CanFastResample(gh, h)
			if kw and kw == kh then
				while gw < w do
					gw, gh = 2 * gw, 2 * gh
					grid = GridResample(grid, gw, gh, true, restore)
				end
				while gw > w do
					gw, gh = gw / 2, gh / 2
					grid = GridResample(grid, gw, gh, true, restore)
				end
				return nil, grid
			end
		end
		return nil, GridResample(grid, w, h, interpolate, restore, true)
	elseif op == "Extend" then
		return nil, GridExtend(grid, w, h, self.ExtendMode)
	end
end

function GridOpResample:GetEditorText()
	if self.InputName == "" or self.OutputName == "" then
		return "<GridOpType>"
	end
	local str = "<Operation> <GridOpName><InputName></GridOpName>"
	if self.InputName ~= self.OutputName then
		str = str .. " in <GridOpName><OutputName></GridOpName>"
	end
	if self.RefName ~= "" then
		str = str .. " as <GridOpName><RefName></GridOpName>"
	else
		local wstr, w = self:GetValueText("Width")
		local hstr, h = self:GetValueText("Height")
		if not self.InPercents then
			str = str .. " to (" .. wstr .. ", " .. hstr .. ")"
		elseif w ~= h then
			str = str .. " to (" .. wstr .. "%, " .. hstr .. "%)"
		else
			str = str .. " to " .. wstr .. "%"
		end
	end
	return str
end

----

DefineClass.GridOpChangeLim = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "Min",       name = "Min",       editor = "number", default = 0, use_param = true },
		{ category = "General", id = "Max",       name = "Max",       editor = "number", default = 1, use_param = true },
		{ category = "General", id = "Scale",     name = "Scale",     editor = "number", default = 1, use_param = true },
		{ category = "General", id = "Smooth",    name = "Smooth",    editor = "bool",   default = false },
		{ category = "General", id = "Negative",  name = "Negative",  editor = "bool",   default = false, operation = "Mask" },
		{ category = "General", id = "Remap",     name = "Remap",     editor = "bool",   default = false, no_edit = PropChecker("Operation", "Remap") },
		{ category = "General", id = "RemapMin",  name = "Remap Min", editor = "number", default = 0, use_param = true, no_edit = function(self) return not self.Remap and self.Operation ~= "Remap" end },
		{ category = "General", id = "RemapMax",  name = "Remap Max", editor = "number", default = 1, use_param = true, no_edit = function(self) return not self.Remap and self.Operation ~= "Remap" end },
	},
	operations = {"Normalize", "Mask", "Clamp", "Band", "Remap"},
	GridOpType = "Change Limits",
}

function GridOpChangeLim:GetGridOutputFromInput(state, grid)
	local min = self:GetValue("Min")
	local max = self:GetValue("Max")
	local scale = self:GetValue("Scale")
	local remap = self.Remap
	local new_min, new_max
	local op = self.Operation
	local res = GridDest(grid)
	if op == "Normalize" then
		if min >= max then
			return "Invalid Range"
		end
		res = GridNormalize(grid, res, min, max, scale)
	elseif op == "Mask" then
		GridMask(grid, res, min, max, scale)
		min, max = 0, 1
		if self.Negative then
			GridNot(res)
		end
	elseif op == "Clamp" then
		if min >= max then
			return "Invalid Range"
		end
		GridClamp(grid, res, min, max, scale)
	elseif op == "Band" then
		if min >= max then
			return "Invalid Range"
		end
		GridBand(grid, res, min, max, scale)
	elseif op == "Remap" then
		res:copy(grid)
		remap = true
	elseif op == "Max" then
		GridMax(grid, res, min, scale)
	elseif op == "Min" then
		GridMin(grid, res, max, scale)
	end
	if self.Smooth and not GridIsFlat(res) then
		GridSin(res, min, max)
		new_min, new_max = min, max
		min, max = -1, 1
	end
	if remap then
		new_min = self:GetValue("RemapMin")
		new_max = self:GetValue("RemapMax")
	end
	if min ~= (new_min or min) or max ~= (new_max or max) then
		GridRemap(res, min, max, new_min, new_max)
	end
	return nil, res
end

function GridOpChangeLim:GetEditorText()
	local min_str = self:GetValueText("Min")
	local max_str = self:GetValueText("Max")
	local range_str, grids_str, remap_str = " between ", "", ""
	if self.InputName ~= "" then
		grids_str = " <GridOpName><InputName></GridOpName>"
		if self.OutputName ~= "" and self.InputName ~= self.OutputName then
			grids_str = grids_str .. " to <GridOpName><OutputName></GridOpName>"
		end
	end
	if self.Remap then
		local from_str = self:GetValueText("RemapMin")
		local to_str = self:GetValueText("RemapMax")
		remap_str = " to " .. from_str .. " - " .. to_str
		range_str = " from "
	end
	return "<Operation>" .. grids_str .. range_str .. min_str .. " - " .. max_str .. remap_str
end

----

DefineClass.GridOpTrig = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "SecondInput", editor = "combo", default = "", items = GridOpOutputNames, grid_input = true, operation = "Atan2" },
	},
	operations = {"Sin", "Cos", "ASin", "Acos", "Atan", "Atan2"},
	GridOpType = "Trig",
	input_fmt = "F",
}

function GridOpTrig:GetGridOutputFromInput(state, grid)
	local op = self.Operation
	local res = GridDest(grid)
	if op == "Sin" then
		res = GridSin(grid, res)
	elseif op == "Cos" then
		res = GridCos(grid, res)
	elseif op == "ASin" then
		res = GridASin(grid, res)
	elseif op == "Acos" then
		res = GridACos(grid, res)
	elseif op == "Atan" then
		res = GridATan(grid, res)
	elseif op == "Atan2" then
		local second_input = self:GetGridInput(self.SecondInput)
		if not second_input then
			return "Input grid " .. self.SecondInput .. "not found"
		end
		res = GridATan2(grid, second_input, res)
	end
	return nil, res
end

----

DefineClass.GridOpMinMax = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "RefName",  name = "Grid Name", editor = "combo",  default = "", items = GridOpOutputNames, grid_input = true, optional = true },
		{ category = "General", id = "RefValue", name = "Value",     editor = "number", default = 0, use_param = true, enabled_by = "!GridName" },
		{ category = "General", id = "Scale",    name = "Scale",     editor = "number", default = 1, use_param = true },
	},
	operations = {"Min", "Max"},
	GridOpType = "MinMax",
}

function GridOpMinMax:GetGridOutputFromInput(state, grid)
	local ref_value, scale = self:GetValue("RefValue"), self:GetValue("Scale")
	local ref_grid = self:GetGridInput(self.RefName)
	local op = self.Operation
	local res = GridDest(grid)
	if op == "Max" then
		if ref_grid then
			GridMax(grid, res, ref_grid)
		else
			GridMax(grid, res, ref_value, scale)
		end
	elseif op == "Min" then
		if ref_grid then
			GridMin(grid, res, ref_grid)
		else
			GridMin(grid, res, ref_value, scale)
		end
	end
	return nil, res
end

function GridOpMinMax:GetEditorText()
	if self.InputName == "" or self.OutputName == "" then
		return "<GridOpType>"
	end
	local str = "<GridOpName><OutputName></GridOpName> = <Operation>(<GridOpName><InputName></GridOpName>, "
	if self.RefName ~= "" then
		str = str .. "<GridOpName><RefName></GridOpName>"
	else
		str = str .. self:GetValueText("RefValue")
	end
	return str .. ")"
end

----

DefineClass.GridOpMulDivAdd = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "MulName",   name = "Mul Grid Name", editor = "combo",  default = "", items = GridOpOutputNames, grid_input = true, optional = true },
		{ category = "General", id = "AddName",   name = "Add Grid Name", editor = "combo",  default = "", items = GridOpOutputNames, grid_input = true, optional = true },
		{ category = "General", id = "SubName",   name = "Sub Grid Name", editor = "combo",  default = "", items = GridOpOutputNames, grid_input = true, optional = true },
		{ category = "General", id = "Mul",       name = "Mul",           editor = "number", default = 1, use_param = true },
		{ category = "General", id = "Div",       name = "Div",           editor = "number", default = 1, use_param = true },
		{ category = "General", id = "Add",       name = "Add",           editor = "number", default = 0, use_param = true },
		{ category = "General", id = "Sub",       name = "Sub",           editor = "number", default = 0, use_param = true },
		{ category = "General", id = "Convert",   name = "Convert Grids", editor = "bool",   default = true, help = "Allow converting the grid params to match" },
	},
	GridOpType = "Mul Div Add",
}

function GridOpMulDivAdd:GetGridOutputFromInput(state, grid)
	local grid_mul = self:GetGridInput(self.MulName)
	local grid_add = self:GetGridInput(self.AddName)
	local grid_sub = self:GetGridInput(self.SubName)
	local mul = self:GetValue("Mul")
	local div = self:GetValue("Div")
	local add = self:GetValue("Add")
	local sub = self:GetValue("Sub")
	if div == 0 then
		return "Division By Zero"
	end
	local res = grid:clone()
	if grid_mul then
		if self.Convert then
			grid_mul = GridMakeSame(grid_mul, res)
		end
		GridMulDivAdd(res, grid_mul, 1)
	end
	GridMulDivAdd(res, mul, div, add - sub)
	if grid_add then
		if self.Convert then
			grid_add = GridMakeSame(grid_add, res)
		end
		GridAdd(res, grid_add)
	end
	if grid_sub then
		if self.Convert then
			grid_sub = GridMakeSame(grid_sub, res)
		end
		GridAddMulDiv(res, grid_sub, -1)
	end
	return nil, res
end

function GridOpMulDivAdd:GetEditorText()
	local txt = "<GridOpType>"
	local negate = self:GetValue("Mul") == -1
	if self.OutputName ~= "" and self.InputName ~= "" then
		txt = "<GridOpName><OutputName></GridOpName> = "
		if negate then
			txt = txt .. "-"
		end
		txt = txt .. "<GridOpName><InputName></GridOpName>"
	end
	if self.MulName ~= "" then
		txt = txt .. " x <GridOpName><MulName></GridOpName>"
	end
	local mul_str = not negate and self:GetValueText("Mul", 1) or ""
	local div_str = self:GetValueText("Div", 1)
	local add_str = self:GetValueText("Add", 0)
	local sub_str = self:GetValueText("Sub", 0)
	if mul_str ~= "" then
		txt = txt .. " x " .. mul_str
	end
	if div_str ~= "" then
		txt = txt .. " / " .. div_str
	end
	if add_str ~= "" then
		txt = txt .. " + " .. add_str
	end
	if sub_str ~= "" then
		txt = txt .. " - " .. sub_str
	end
	if self.AddName ~= "" then
		txt = txt .. " + <GridOpName><AddName></GridOpName>"
	end
	if self.SubName ~= "" then
		txt = txt .. " - <GridOpName><SubName></GridOpName>"
	end
	
	return txt
end

----

DefineClass.GridOpReplace = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "Old", name = "Old", editor = "number", default = 0, use_param = true },
		{ category = "General", id = "New", name = "New", editor = "number", default = 1, use_param = true },
	},
	GridOpType = "Replace",
}

function GridOpReplace:GetGridOutputFromInput(state, grid)
	local old = self:GetValue("Old")
	local new = self:GetValue("New")
	local res = GridDest(grid)
	res = GridReplace(grid, res, old, new)
	return nil, res
end

function GridOpReplace:GetEditorText()
	local old_str = self:GetValueText("Old")
	local new_str = self:GetValueText("New")
	return "<GridOpType> " .. old_str .. " by " .. new_str .. " in <GridOpName><InputName></GridOpName> to <GridOpName><OutputName></GridOpName>"
end

----

DefineClass.GridOpRandPos = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "Tile",       name = "Tile",       editor = "number", default = 1, use_param = true },
		{ category = "General", id = "Count",      name = "Count",      editor = "number", default = -1, use_param = true },
		{ category = "General", id = "ForEachPos", name = "ForEachPos", editor = "func",   default = false, lines = 1, max_lines = 100, params = "x, y, v, area, tile, state", },
	},
	GridOpType = "Rand Pos",
}

function GridOpRandPos:GetGridOutputFromInput(state, grid)
	local tile = self:GetValue("Tile")
	local min, max = GridMinMax(grid)
	local output, remap
	local limit = 0xffff
	local mark_tile = tile
	if min < 0 or max > limit then
		remap = true
		mark_tile = tile * limit / max
		output = GridDest(grid)
		GridMax(grid, output, 0)
		GridMulDivAdd(output, limit, max)
		output = GridRepack(output, "u", 16)
	else
		output = GridRepack(grid, "u", 16, "forced")
	end
	local err
	local count = 0
	local max_count = self:GetValue("Count")
	GridRandomEnumMarkDist(output, state.rand, mark_tile, function(x, y, v, area)
		if count == max_count then
			return
		end
		count = count + 1
		if remap then
			v = v * max / limit 
		end
		local success, radius
		success, radius, err = pcall(self.ForEachPos, x, y, v, area, tile, state) -- todo: debug missing error propagation
		if not success then
			err = radius
			return
		elseif not radius then
			return
		end
		if remap then
			radius = radius * limit / max 
		end
		return radius
	end)
	return err, output
end

----

DefineClass.GridOpFloodfill = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "FloodValue", name = "Value", editor = "number", default = 0, use_param = true },
		{ category = "General", id = "FloodPts",   name = "Points", editor = "point_list", default = false, item_default = point20, use_param = true },
		{ category = "General", id = "FloodMask",  name = "Mask", editor = "bool", default = false },
	},
	GridOpType = "Floodfill",
	grid_op_silent = true,
}

function GridOpFloodfill:GetGridOutputFromInput(state, grid)
	local res = grid:clone()
	local value, pts = self:GetValue("FloodValue"), self:GetValue("FloodPts")
	local st = GetPreciseTicks()
	for _, pt in ipairs(pts) do
		local x, y = pt:xy()
		res:floodfill(x, y, value)
	end
	self.RawTime = GetPreciseTicks() - st
	if self.FloodMask then
		GridMask(res, value)
	end
	return nil, res
end

----

DefineClass.GridOpDistance = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "Min",   name = "Min",  editor = "number", default = 0, use_param = true },
		{ category = "General", id = "Max",   name = "Max",  editor = "number", default = -1, use_param = true },
		{ category = "General", id = "Tile",  name = "Tile", editor = "number", default = 1, use_param = true },
		{ category = "General", id = "HasCost", name = "Has Cost", editor = "bool", default = false, operation = "Wave" },
		{ category = "General", id = "UseStart", name = "Use Start", editor = "bool", default = false, operation = "Wave" },
		{ category = "General", id = "ZeroBased", name = "Zero based", editor = "bool", default = false, operation = "Wave" },
		{ category = "General", id = "StartPts", name = "Start Points", editor = "point_list", default = false, use_param = true, item_default = point20, operation = "Wave", require_prop ="UseStart" },
	},
	GridOpType = "Distance",
	operations = {"Transform", "Wave"},
	grid_op_silent = true,
}

function GridOpDistance:GetGridOutputFromInput(state, grid)
	local op = self.Operation
	local res = GridDest(grid)
	local tile, max_dist, min_dist = self:GetValue("Tile"), self:GetValue("Max"), self:GetValue("Min")
	if max_dist < 0 then
		max_dist = max_int
	end
	local st = GetPreciseTicks()
	local _, err
	if op == "Transform" then
		_, err = GridDistance(grid, res, tile, max_dist)
	elseif op == "Wave" then
		if self.UseStart then
			local start = self:GetValue("StartPts")
			if #start == 0 then
				return "Missing start points!"
			end
			_, err = GridWave(grid, res, start, tile, max_dist, self.HasCost)
		else
			_, err = GridWave(grid, res, tile, max_dist, self.HasCost)
		end
		if not err and self.ZeroBased then
			GridAdd(res, 1)
		end
	end
	self.RawTime = GetPreciseTicks() - st
	if not err and min_dist > 0 then
		_, err = GridBand(res, min_dist, max_dist)
	end
	return err, res
end

----

DefineClass.GridOpEnumAreas = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "MinArea",    name = "Min Tiles Count", editor = "number", default = 0, use_param = true, min = 0, help = "Will be computed based on the min border distance if not specified" },
		{ category = "General", id = "MinBorder",  name = "Min Border Dist", editor = "number", default = 0, min = 0, use_param = true },
		{ category = "General", id = "Tile",       name = "Tile Size",       editor = "number", default = 1, min = 1, use_param = true },
		{ category = "Stats",   id = "AreasCount", name = "Areas Found",     editor = "number", default = 0, read_only = true, dont_save = true },
	},
	GridOpType = "Enum Areas",
}

function GridOpEnumAreas:GetGridOutputFromInput(state, grid)
	local tile, min_border, min_area = self:GetValue("Tile"), self:GetValue("MinBorder"), self:GetValue("MinArea")
	min_area = Max(min_area, (min_border * min_border * 22) / (tile * tile * 7))
	if min_area == 0 then
		return "Zero area size"
	end
	local work_grid = min_border > max_uint16 and GridRepack(grid, "f") or grid
	local zones = GridEnumZones(work_grid, min_area)
	local level_dist
	local gw, gh = work_grid:size()
	local found = 0
	local res = GridDest(work_grid)
	res:clear()
	for i=1,#zones do
		local zone = zones[i]
		level_dist = level_dist or GridDest(work_grid)
		GridMask(work_grid, level_dist, zone.level)
		local accepted = true
		if min_border > 0 then
			GridDistance(level_dist, tile, min_border)
			local minv, maxv = GridMinMax(level_dist)
			accepted = maxv >= min_border
		end
		if accepted then
			found = found + 1
			GridPaint(res, level_dist, found)
		end
	end
	self.AreasCount = found
	if found == 0 then
		return "No areas found"
	end
	res = GridRepack(res, IsComputeGrid(grid))
	return nil, res
end

----

DefineClass.GridOpMean = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "OperandName", name = "Second Operand", editor = "combo",  default = "", items = GridOpOutputNames, grid_input = true },
	},
	GridOpType = "Mean",
	input_fmt = "F",
	operations = {"Arithmetic", "Geometric", "Root Square"},
}

function GridOpMean:GetGridOutputFromInput(state, grid)
	local operand = self:GetGridInput(self.OperandName)
	local op = self.Operation
	local res = GridDest(grid)
	if op == "Arithmetic" then
		GridAdd(grid, res, operand)
		GridMulDivAdd(res, 1, 2)
	elseif op == "Geometric" then
		GridMulDivAdd(grid, res, operand)
		GridPow(res, 1, 2)
	else
		local res2 = GridDest(grid)
		GridPow(grid, res, 2)
		GridPow(operand, res2, 2)
		GridAdd(res, res2)
		GridPow(res, 1, 2)
		res2:free()
	end
	return nil, res
end

function GridOpMean:GetEditorText()
	return "<Operation> <GridOpType> <GridOpName><InputName></GridOpName> and <GridOpName><OperandName></GridOpName> into <GridOpName><OutputName></GridOpName>"
end

----

DefineClass.GridOpPow = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "PowMul", name = "Pow Mul", editor = "number", default = 1, min = 1, },
		{ category = "General", id = "PowDiv", name = "Pow Div", editor = "number", default = 1, min = 1, },
	},
	GridOpType = "Pow",
	input_fmt = "F",
}

function GridOpPow:GetGridOutputFromInput(state, grid)
	local res = GridDest(grid)
	GridPow(grid, res, self.PowMul, self.PowDiv)
	return nil, res
end

function GridOpPow:GetEditorText()
	return "<GridOpName><OutputName></GridOpName> = <GridOpName><InputName></GridOpName> ^ (<GridOpValue><PowMul></GridOpValue>/<GridOpValue><PowDiv></GridOpValue>)"
end

----

DefineClass.GridOpNoise = {
	__parents = { "GridOpDest", "PerlinNoiseBase" },
	GridOpType = "Noise",
	UseNoisePreset = true,
}

function GridOpNoise:GetGridOutput(state)
	local err, noise = GridOpDest.GetGridOutput(self, state)
	if err then
		return err
	end
	if self.NoisePreset ~= "" then
		local preset = NoisePresets[self.NoisePreset]
		if not preset then
			return "No such noise preset " .. self.NoisePreset
		end
		preset:GetNoise(state.rand, noise)
	elseif not GridPerlin(state.rand, self:ExportOctaves(), self.NoiseFlags, noise) then
		return "Perlin Noise Failed"
	end
	return nil, noise
end

function GridOpNoise:GetEditorText()
	return "Generate Noise in <GridOpName><OutputName></GridOpName>"
end

----

DefineClass.GridOpDistort = {
	__parents = { "GridOpInputOutput", "PerlinNoiseBase" },
	properties = {
		{ category = "General", id = "Strength",    name = "Strength",     editor = "number", default = 50,  min = 0, max = 100, scale = 100, slider = true, use_param = true, help = "Distortion Strength" },
		{ category = "General", id = "Scale",       name = "Scale",        editor = "number", default = 100, min = 1, max = 1000, scale = 100, slider = true, help = "Distortion Strength" },
		{ category = "General", id = "Iterations",  name = "Iterations",   editor = "number", default = 1,  min = 1, max = 10, slider = true, help = "Distortion Iterations" },
		{ category = "General", id = "EdgeMode",    name = "Edge Mode",    editor = "choice", default = "smooth", items = { "smooth", "clamp", "mirror", "tunnel" } },
		{ category = "General", id = "NoiseX",      name = "Noise X",      editor = "combo",  default = "", items = GridOpOutputNames, grid_input = true, grid_output = true, optional = true, no_edit = PropChecker("NoisePreset", "", true) },
		{ category = "General", id = "NoiseY",      name = "Noise Y",      editor = "combo",  default = "", items = GridOpOutputNames, grid_input = true, grid_output = true, optional = true, no_edit = PropChecker("NoisePreset", "", true) },
		{ category = "General", id = "NoiseAmp",    name = "Noise Amp",    editor = "number", default = 4096, min = 1, no_edit = PropChecker("NoisePreset", "", true) },
	},
	GridOpType = "Distort",
	UseNoisePreset = true,
}

function GridOpDistort:GetGridOutputFromInput(state, grid)
	local unity = self.NoiseAmp
	local noise_x = self:GetGridInput(self.NoiseX)
	local noise_y = self:GetGridInput(self.NoiseY)
	if not noise_x then
		noise_x, noise_y = GridDest(grid), GridDest(grid)
		if (self.NoisePreset or "") ~= "" then
			local preset = NoisePresets[self.NoisePreset]
			if not preset then
				return "No such noise preset " .. self.NoisePreset
			end
			preset = preset:CreateInstance{
				Min = 0, Max = unity
			}
			preset:GetNoise(state.rand, noise_x, noise_y)
		else
			if not GridPerlin(state.rand, self:ExportOctaves(), self.NoiseFlags, noise_x, noise_y) then
				return "Perlin Noise Failed"
			end
			GridNormalize(noise_x, 0, unity)
			GridNormalize(noise_y, 0, unity)
		end
	end
	--print("rand", state.rand, "noise_x", xxhash(noise_x), "noise_y", xxhash(noise_y))
	local edge_mode = self.EdgeMode
	local strength = self:GetValue("Strength")
	local stength = MulDivRound(self.Scale * unity, strength, 1000 * 100)
	local src, res = grid, grid
	local st = GetPreciseTicks()
	for i=1,self.Iterations do
		src, res = res, src
		res = res == grid and GridDest(grid) or res
		if not GridPerturb(src, res, noise_x, noise_y, stength, unity, edge_mode) then
			return "Grid Perturb Failed"
		end
	end
	self.RawTime = GetPreciseTicks() - st
	self:SetGridOutput(self.NoiseX, noise_x)
	self:SetGridOutput(self.NoiseY, noise_y)
	return nil, res
end

----

DefineClass.GridOpDraw = {
	__parents = { "GridOpInputOutput" },
	properties = {
		{ category = "General", id = "DrawValue",   name = "Value",   editor = "number", default = 1, operation = "!Blank" },
		{ category = "General", id = "DrawBorder",  name = "Border",  editor = "number", default = 1, min = 1, use_param = true, operation = "Frame" },
		{ category = "General", id = "DrawBox",     name = "Box",     editor = "box",    default = false, operation = "Box" },
		{ category = "General", id = "DrawCenter",  name = "Center",  editor = "point2d",default = false, operation = "Circle" },
		{ category = "General", id = "DrawRadius",  name = "Radius",  editor = "number", default = false, min = 1, operation = "Circle" },
		{ category = "General", id = "DrawFallout", name = "Fallout", editor = "number", default = 0, min = 0, operation = "Circle" },
		{ category = "General", id = "DrawMode",    name = "Mode",    editor = "choice", default = '=', items = {'=', '+', '*', '<', '>'}, operation = "Circle", require_prop = "has_modes" },
	},
	GridOpType = "Draw",
	operations = {"Frame", "Box", "Circle"},
}


function GridOpDraw:GetGridOutputFromInput(state, grid)
	local res = grid:clone()
	local op = self.Operation
	if op == "Frame" then
		GridFrame(res, self:GetValue("DrawBorder"), self.DrawValue)
	elseif op == "Box" then
		GridDrawBox(res, self.DrawBox, self.DrawValue)
	elseif op == "Circle" then
		local center = self.DrawCenter or point(res:size()) / 2
		local radius = self.DrawRadius or Min(res:size()) / 2
		local mode = self.DrawMode
		local draw = GridCircleSet
		if mode ~= '=' then
			if op == "+" then
				draw = GridCircleAdd
			elseif op == "*" then
				draw = GridCircleMul
			elseif op == "<" then
				draw = GridCircleMin
			elseif op == ">" then
				draw = GridCircleMax
			end
		end
		draw(res, self.DrawValue, center, radius + self.DrawFallout, self.DrawFallout)
	end
	return nil, res
end

----

local function ToggleInspectDelayed(self, map)
	if map == CurrentMap then
		self:StartInspect()
	end
end

DefineClass.GridInspect = {
	__parents = { "DebugOverlayControl" },
	properties = {
		{ category = "Preview", id = "AllowInspect", name = "Allow Inspect",     editor = "bool",   default = false, buttons = {{ name = "Toggle", func = "ToggleInspect" }} },
		{ category = "Preview", id = "OverlayAlpha", name = "Overlay Alpha (%)", editor = "number", default = 60,    slider = true, min = 0, max = 100, dont_save = true },
	},
	inspect_thread = false,
}

function GridInspect:GetInspectInfo()
end

function GridInspect:StartInspect()
	local grid, palette, on_move, on_click = self:GetInspectInfo()
	if not grid then
		print("Inspect grid not found!")
		return
	end
	print("Inspecting:", self:GetFullName())
	DbgShowTerrainGrid(grid, palette)
	local callback = {
		on_move = on_move,
		on_click = on_click,
		on_cancel = function()
			DbgShowTerrainGrid(false)
			return true
		end
	}
	self.inspect_thread = DbgStartInspectPos(callback, grid)
end

function GridInspect:ToggleInspect()
	if IsValidThread(self.inspect_thread) then
		DbgStopInspect()
		DbgShowTerrainGrid(false)
		return
	end
	self:StartInspect()
end

function GridInspect:RestartInspect()
	if IsValidThread(self.inspect_thread) then
		DbgStopInspect()
		self:StartInspect()
	end
end

function GridInspect:AutoStartInspect(state)
	if developer and state.run_mode == "Debug" and self.AllowInspect then
		local map = Maps[state.map_slot]
		DelayedCall(map, 0, ToggleInspectDelayed, self, map)
	end
end

----

local function show_not_grid(op)
	return op.Show ~= "grid"
end

local function no_edit_colors(op)
	return op.Show ~= "grid" or op.ColorMode ~= "Lerp"
end

local function no_invalid_value(op)
	return op.Show ~= "grid" or op.ColorMode == "Lerp"
end

DefineClass.GridOpDbg = {
	__parents = { "GridOp", "DebugOverlayControl" },
	properties = {
		{ category = "General", id = "Show",         name = "Show",          editor = "choice", default = "grid",items = {"clear", "grid", "biome", "passability", "grass", "type", "overlay" } },
		{ category = "General", id = "Grid",         name = "Grid",          editor = "choice", default = "",    items = GridOpOutputNames, grid_input = true, optional = true, no_edit = function(self) return self.Show ~= "grid" end },
		{ category = "General", id = "Overlay",      name = "Overlay",       editor = "choice", default = false, items = function() return table.keys(OverlayFuncs, true) end, no_edit = function(self) return self.Show ~= "overlay" end },
		{ category = "General", id = "AllowInspect", name = "Allow Inspect", editor = "bool",   default = true, no_edit = function(self) return self.Show == "overlay" end },
		{ category = "General", id = "ColorMode",    name = "Color Mode",    editor = "choice", default = "Lerp", items = {"Lerp", "Random", "Hue"}, no_edit = show_not_grid },
		{ category = "General", id = "InvalidValue", name = "Invalid Value", editor = "number", default = -1,    no_edit = no_invalid_value },
		{ category = "General", id = "Granularity",  name = "Granularity",   editor = "number", default = 1,     no_edit = PropChecker("Show", "grid", true) },
		{ category = "General", id = "ColorFrom",    name = "Color From",    editor = "color",  default = red,   no_edit = no_edit_colors },
		{ category = "General", id = "ColorTo",      name = "Color To",      editor = "color",  default = green, no_edit = no_edit_colors },
		{ category = "General", id = "ColorLimits",  name = "Color Limits",  editor = "bool",   default = false, no_edit = no_edit_colors },
		{ category = "General", id = "ColorMin",     name = "Color Min",     editor = "color",  default = 0,     no_edit = no_edit_colors, enabled_by = "ColorLimits" },
		{ category = "General", id = "ColorMax",     name = "Color Max",     editor = "color",  default = blue,  no_edit = no_edit_colors, enabled_by = "ColorLimits" },
		{ category = "General", id = "Normalize",    name = "Normalize",     editor = "bool",   default = true,  no_edit = no_edit_colors },
		{ category = "General", id = "ValueMin",     name = "Value Min",     editor = "number", default = 0,     no_edit = no_edit_colors, enabled_by = "!Normalize" },
		{ category = "General", id = "ValueMax",     name = "Value Max",     editor = "number", default = 1,     no_edit = no_edit_colors, enabled_by = "!Normalize" },
		{ category = "General", id = "OverlayAlpha", name = "Overlay Alpha (%)", editor = "number", default = 60, slider = true, buttons_step = 1, min = 0, max = 100, dont_save = true, dont_recalc = true },
		{ category = "General", id = "WaitFrames",   name = "Wait Frames",   editor = "number", default = 0 },
		{ category = "General", id = "Invalidate",   name = "Invalidate",    editor = "bool",   default = false },
	},
	GridOpType = "Debug",
	RunModes = set("Debug", "Release"),
	palette = false,
}

function GridOpDbg:AutoStartInspect(state)
	local map = Maps[state.map_slot]
	DelayedCall(map, 0, ToggleInspectDelayed, self, map)
end

function GridOpDbg:StartInspect()
	local map = CurrentMap
	if not map then
		return
	end
	local show = self.Show
	if show == "clear" then
		hr.TerrainDebugDraw = 0
		DbgStopInspect()
		DbgShowOverlay(false, map)
	elseif show == "overlay" then
		DbgShowOverlay(self.Overlay, map)
	elseif show == "grid" then
		local grid = self:GetGridInput(self.Grid)
		if not grid then
			return
		end
		local src_grid = GridRepack(grid, "F")
		local buff_grid = GridDest(src_grid)
		local invalid = self.InvalidValue
		local invalid_mask
		if invalid then
			invalid_mask = GridDest(src_grid)
			GridMask(src_grid, invalid_mask, invalid)
			if GridEquals(invalid_mask, 0) then
				invalid_mask = false
			end
		end
		local palette = self.palette or {}
		local rounded = self.Granularity ~= 1
		if rounded then
			src_grid = GridRound(src_grid, buff_grid, self.Granularity)
		end
		if self.ColorMode == "Random" then
			if invalid_mask then
				src_grid = GridNormalize(src_grid, buff_grid, 1, 255)
				for i=1,255 do
					palette[i] = RandColor(i, i + 1)
				end
				palette[0] = black
				GridPaint(src_grid, invalid_mask, 0)
			else
				src_grid = GridNormalize(src_grid, buff_grid, 0, 255)
				for i=0,255 do
					palette[i] = i == invalid and 0 or RandColor(i)
				end
			end
		elseif self.ColorMode == "Hue" then
			if invalid_mask then
				FillColorTableHSB(palette, 1, 255)
				src_grid = GridNormalize(src_grid, buff_grid, 1, 255)
				GridPaint(src_grid, invalid_mask, 0)
				palette[0] = black
			else
				FillColorTableHSB(palette)
				src_grid = GridNormalize(src_grid, buff_grid, 0, 255)
			end
		else
			if self.Normalize then
				src_grid = GridNormalize(src_grid, buff_grid, 0, 255)
			else
				src_grid = GridRemap(src_grid, buff_grid, self.ValueMin, self.ValueMax, 0, 255)
			end
			local cfrom, cto = self.ColorFrom, self.ColorTo
			local InterpolateRGB = InterpolateRGB
			for i=1,254 do
				palette[i] = InterpolateRGB(cfrom, cto, i, 255)
			end
			if self.ColorLimits then
				palette[0], palette[255] = self.ColorMin, self.ColorMax
			else
				palette[0], palette[255] = cfrom, cto
			end
		end
		self.palette = palette
		DbgShowTerrainGrid(src_grid, palette)
		--print("Overlay:", "grid", self.Grid)
		if self.AllowInspect then
			if not IsComputeGrid(grid) then
				grid = GridRepack(grid, "f")
			end
			DbgStartInspectPos{
				on_move = function(pos)
					if not self.AllowInspect then
						return
					end
					local mx, my = pos:xy()
					local gv, gx, gy = GridMapGet(grid, mx, my, 1, 100)
					return string.format("%s(%d : %d) = %s", self.Grid, gx, gy, DivToStr(gv, 100))
				end,
				on_cancel = function()
					DbgShowTerrainGrid(false)
					return true
				end
			}
		end
	elseif show == "biome" then
		local grid = map.BiomeGrid
		if not grid then
			return "Biome grid not found"
		end
		--print("Overlay:", "biome")
		local biome_groups = map.mapdata:GetBiomeGroups()
		if not biome_groups then
			return "Biome groups not found in mapdata"
		end
		local color_remap_grid, palette = RemapBiome(grid, biome_groups)
		DbgShowTerrainGrid(color_remap_grid, palette)
		if self.AllowInspect then
			local value_to_preset = BiomeValueToPreset()
			DbgStartInspectPos{
				on_move = function(pos)
					if not self.AllowInspect then
						return
					end
					local mx, my = pos:xy()
					local gx, gy = mx / tile, my / tile
					local gv = grid:get(gx, gy)
					local preset = value_to_preset[gv]
					local name = preset and (preset.group .. "." .. preset.id) or "?"
					local tmp = {
						print_format("map", DivToStr(mx, guim), ":", DivToStr(my, guim), "(m)"),
						print_format("grid", gx, ":", gy),
						print_format("biome", gv, name),
					}
					return table.concat(tmp, "\n")
				end,
				on_cancel = function()
					DbgShowTerrainGrid(false)
					color_remap_grid:free()
					return true
				end
			}
		end
	else
		--print("Overlay:", show)
		hr.TerrainDebugDraw = 1
		DbgSetTerrainOverlay(show)
		if self.AllowInspect then
			local type_tile = const.TypeTileSize 
			DbgStartInspectPos{
				on_move = function(pos)
					if not self.AllowInspect then
						return
					end
					local mx, my = pos:xy()
					local tmp = {
						print_format("map", DivToStr(mx, guim), ":", DivToStr(my, guim), "(m)"),
					}
					if show == "type" then
						local gx, gy = mx / type_tile, my / type_tile
						local idx = terrain.GetTerrainType(CurrentMap, pos)
						local preset = TerrainTextures[idx]
						tmp[#tmp + 1] = print_format("grid", gx, ":", gy)
						tmp[#tmp + 1] = print_format("type", idx, preset.id)
					end
					return table.concat(tmp, "\n")
				end,
				on_cancel = function()
					hr.TerrainDebugDraw = 0
					DbgSetTerrainOverlay("")
					return true
				end
			}
		end
	end
end

function GridOpDbg:Run(state)
	if not CurrentMap then
		return "No Map Loaded"
	end
	self:AutoStartInspect(state)
	if self.Invalidate then
		state.proc:InvalidateProc(state)
	end
	if self.WaitFrames ~= 0 then
		WaitNextFrame(self.WaitFrames)
	end
end

--[[ Example
function DebugGrid3D()
	local grid_width = 64
	local grid_height = 64
	local grid_depth = 64
	local grid = NewComputeGrid(grid_width, grid_height * grid_depth, "U", 8)
	GridAdd(grid, 255)
	DbgSetTerrainOverlay3D("grid", 0, grid, 179178, 170817, 6949, grid_width, grid_height, grid_depth, 1200, 1200, 700)
	
	hr.TerrainDebug3DDraw = 1
end]]



function GridOpDbg:GetEditorText()
	local txt = {}
	if self.WaitFrames ~= 0 then
		txt[#txt + 1] = "Wait <WaitFrames> frames"
	end
	if self.Invalidate then
		txt[#txt + 1] = "Invalidate terrain"
	end
	if self.Show == "grid" then
		if self.Grid ~= "" then
			txt[#txt + 1] = "Show <GridOpName><Grid></GridOpName>"
		end
	elseif self.Show ~= "" then
		if self.Show == "clear" then
			txt[#txt + 1] = "Clear overlay"
		else
			if self.Show == "overlay" then
				txt[#txt + 1] = "Show overlay <GridOpValue><Overlay></GridOpValue>"
			else
				txt[#txt + 1] = "Show <GridOpValue><Show></GridOpValue>"
			end
		end
	end
	return table.concat(txt, ", ")
end


DefineClass.GridOpHistogram = {
	__parents = { "GridOpInput" },
	properties = {
		{ category = "General", id = "Levels",        name = "Histo Levels", editor = "number", default = 100, min = 10, max = 1000 },
		{ category = "General", id = "Normalize",     name = "Normalize",    editor = "bool",   default = true },
		{ category = "General", id = "MinValue",      name = "From",         editor = "number", default = 0, enabled_by = "!Normalize" },
		{ category = "General", id = "MaxValue",      name = "To",           editor = "number", default = 100, enabled_by = "!Normalize" }, 
		{ category = "Preview", id = "Histogram",     name = "Histogram",    editor = "grid",   default = false, dont_save = true, min = 128, read_only = true, dont_normalize = true, frame = 1 }, 
		{ category = "Preview", id = "Average",       name = "Average",      editor = "number", default = 0, scale = preview_recision, read_only = true }, 
		{ category = "Preview", id = "Deviation",     name = "Deviation",    editor = "number", default = 0, scale = preview_recision, read_only = true }, 
		{ category = "Preview", id = "Volume",        name = "Volume",       editor = "number", default = 0, scale = preview_recision, read_only = true },
	},
	GridOpType = "Histogram",
	RunModes = set("Debug", "Release"),
}

function GridOpHistogram:SetGridInput(state, grid)
	local hsize = self.Levels
	local from, to
	if not self.Normalize then
		from, to = self.MinValue, self.MaxValue
	end
	local histogram, maxh = GridHistogram(grid, hsize, from, to)
	if not histogram then
		return "Histogram Failed"
	end
	local hgrid = self.Histogram
	local w, h = hsize, 64
	if not hgrid or hgrid:size() ~= hsize then
		hgrid = NewComputeGrid(w, h, "U", 8)
		self.Histogram = hgrid
	else
		hgrid:clear()
	end
	if maxh == 0 then
		return
	end
	for gx = 0, w-1 do
		local gy = MulDivRound(h - 1, maxh - histogram[gx + 1], maxh)
		GridDrawColumn(hgrid, gx, gy, 0, 255)
	end
	local avg, dev, vol = GridCalcStats(grid, preview_recision)
	if not avg then
		return "Statistics Failed"
	end
	self.Average = avg
	self.Deviation = dev
	self.Volume = vol
end