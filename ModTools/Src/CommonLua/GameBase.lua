-- base game functions needed for loading a map, moved from EditorGame.lua in order to detach the editor from the game

function WaitNextFrame(count, call_while_waiting, ...)
	local persistError = collectgarbage -- we reference a C function so trying to persist WaitNextFrame will result in an error
	local frame = GetRenderFrame() + (count or 1)
	if call_while_waiting then call_while_waiting(...) end
	while GetRenderFrame() - frame < 0 do
		WaitMsg("OnRender", 30)
	end
end
