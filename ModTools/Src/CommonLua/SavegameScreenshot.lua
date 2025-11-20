if FirstLoad then
	g_TempScreenshotFilePath = false
	g_SaveScreenShotThread = false
end

function GetSavegameScreenshotParams()
	local screen_sz = UIL.GetScreenSize()
	local screen_w, screen_h = screen_sz:x(), screen_sz:y()
	local src = box(point20, screen_sz)
	return MulDivRound(Savegame.ScreenshotHeight, src:sizex(), src:sizey()), Savegame.ScreenshotHeight, src
end

function WaitFreeCurrentScreenshot()
	if IsValidThread(g_SaveScreenShotThread) then
		WaitMsg("SaveScreenShotEnd")
	end
	WaitNextFrame(2) -- the screenshot might be queued for loading as a resource
	if g_TempScreenshotFilePath then
		os.remove(g_TempScreenshotFilePath)
	end
	g_TempScreenshotFilePath = false
end

function WaitCaptureCurrentScreenshot()
	if IsValidThread(g_SaveScreenShotThread) then
		WaitMsg("SaveScreenShotEnd")
	end
	g_SaveScreenShotThread = CreateRealTimeThread(function()
		local _, file_path = WaitCaptureSavegameScreenshot(config.MemoryScreenshotSize and "memoryscreenshot/" or "AppData/")
		g_TempScreenshotFilePath = file_path
		if g_TempScreenshotFilePath then
			ResourceManager.OnFileChanged(g_TempScreenshotFilePath)
		end
	end)
	WaitMsg("SaveScreenShotEnd")
end

function GetSaveGameScreenShotPath(path)
	local width, height, src = GetSavegameScreenshotParams()
	local _, filename, ext = SplitPath(Savegame.ScreenshotName)
	local file_path = string.format("%s%s%dx%d%s", path, filename, width, height, ext)
	return file_path
end

function WaitCaptureSavegameScreenshot(path)
	local width, height, src = GetSavegameScreenshotParams()
	local file_path = GetSaveGameScreenShotPath(path)
	table.change(hr, "Savegame_BackgroundBlur", {
		EnablePostProcScreenBlur = 0
	})
	
	Msg("SaveScreenShotStart")
	local err = WaitCaptureScreenshot(file_path, {
		width = width, height = height,
		src = src
	})
	
	if table.changed(hr, "Savegame_BackgroundBlur") then
		table.restore(hr, "Savegame_BackgroundBlur")
	end
	Msg("SaveScreenShotEnd")
	return err, file_path
end
