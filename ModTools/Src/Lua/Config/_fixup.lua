PropEditorObjChanged = ObjModified
PropEditor_IsObjectEdited = ObjModifiedIsScheduled

GlobalGameTimeThreads = {}
GlobalGameTimeThreadFuncs = {}
GlobalRealTimeThreads = {}
GlobalRealTimeThreadFuncs = {}

function GlobalGameTimeThread(name, func)
	if FirstLoad or rawget(_G, name) == nil then
		rawset(_G, name, false)
	end
	GlobalGameTimeThreads[#GlobalGameTimeThreads + 1] = name
	GlobalGameTimeThreadFuncs[name] = func
	PersistableGlobals[name] = true
end

function RestartGlobalGameTimeThread(name)
	DeleteThread(_G[name])
	_G[name] = CreateGameTimeThread(GlobalGameTimeThreadFuncs[name]) or false
end

function GlobalRealTimeThread(name, func)
	if FirstLoad or rawget(_G, name) == nil then
		rawset(_G, name, false)
	end
	GlobalRealTimeThreads[#GlobalRealTimeThreads + 1] = name
	GlobalRealTimeThreadFuncs[name] = func
	PersistableGlobals[name] = true
end

function RestartGlobalRealTimeThread(name)
	DeleteThread(_G[name])
	_G[name] = CreateRealTimeThread(GlobalRealTimeThreadFuncs[name]) or false
	MakeThreadPersistable(_G[name])
end

function OnMsg.PostNewGame()
	for i = 1, #GlobalGameTimeThreads do
		local name = GlobalGameTimeThreads[i]
		RestartGlobalGameTimeThread(name)
	end
	for i = 1, #GlobalRealTimeThreads do
		local name = GlobalRealTimeThreads[i]
		RestartGlobalRealTimeThread(name)
	end
end

function OnMsg.PersistPostLoad(data)
	if Game then
		for i = 1, #GlobalGameTimeThreads do
			local name = GlobalGameTimeThreads[i]
			if data[name] == nil then
				_G[name] = CreateGameTimeThread(GlobalGameTimeThreadFuncs[name]) or false
			end
		end
		for i = 1, #GlobalRealTimeThreads do
			local name = GlobalRealTimeThreads[i]
			if data[name] == nil then
				_G[name] = CreateRealTimeThread(GlobalRealTimeThreadFuncs[name]) or false
				MakeThreadPersistable(_G[name])
			end
		end
	end
end

function OnMsg.Autorun() -- hook the handler below after everything else
function OnMsg.DoneGame()
	for i = 1, #GlobalGameTimeThreads do
		local name = GlobalGameTimeThreads[i]
		DeleteThread(_G[name])
		_G[name] = false
	end
	for i = 1, #GlobalRealTimeThreads do
		local name = GlobalRealTimeThreads[i]
		DeleteThread(_G[name])
		_G[name] = false
	end
end
end

function terrain.PassTileSize() return const.PassTileSize end
function terrain.TypeTileSize() return const.TypeTileSize end
function terrain.HeightTileSize() return const.HeightTileSize end
function terrain.GetMaxHeight() return const.MaxTerrainHeight end

RecursiveCallIgnoreChecks = {}

function ListToCombo(list, def_value, def_text)
	local items = {}
	for i=1,#list do
		items[#items + 1] = {value = list[i], text = Untranslated(list[i])}
	end
	table.sortby_field(items, "value")
	if def_value then
		table.insert(items, 1, {value = def_value, text = def_text or def_value})
	end
	return items
end

function GenerateGetSetFuncs() end

function FilterNonConsoleOption()
	return not Platform.console
end

function FilterConsoleOption()
	return Platform.console
end

function FilterKeyboardOption()
	return IsUIStyleUsingKeyboard()
end

function SectionContext(obj, prop_meta)
	if obj[prop_meta.id] then 
		return string.format("section:%s", TDevModeGetEnglishText(obj[prop_meta.id]))
	end
end

function OnMsg.Autorun()
	if Platform.test then
		table.insert(OptionsData.Options.AutosaveCount, { value = 50,  text = T{10074, "<number> Autosaves", number = 50} })
	end
end