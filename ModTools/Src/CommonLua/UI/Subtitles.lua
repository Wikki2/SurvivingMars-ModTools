if FirstLoad then
	g_SubtitlesThread = false
end

function ShowSubtitles(text, duration, delay)
	if g_SubtitlesThread then HideSubtitles() end
	if not CurrentMap then print("CurrentMap doesn't exist, ignoring subtitles...") return end
	
	local dlg = OpenDialog("XSubtitles")
	g_SubtitlesThread = CurrentMap:CreateRealTimeThread(function()
		if delay then 
			Sleep(delay)
		end
		dlg:SetSubtitles(text)
		Sleep(duration)
		CloseDialog("XSubtitles")
		g_SubtitlesThread = false
	end)
end

function HideSubtitles()
	DeleteThread(g_SubtitlesThread)
	g_SubtitlesThread = false
	CloseDialog("XSubtitles")
end

function OnMsg.DoneMap()
	g_SubtitlesThread = false
end