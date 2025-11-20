DefineClass.XHistogram = {
	__parents = {"XWindow"},

	HandleMouse = true,
	RolloverAnchor = "live-mouse",
	RolloverTemplate = "GedPropRollover",
	
	type = "L",
	color = RGB(128, 128, 128),
	Background = RGB(255, 255, 255),
	value = false,
}

function XHistogram:SetValue(v)
	if table.hash(self.value) == table.hash(v) then
		return
	end
	self.value = v
	UIL.Invalidate()
end

function XHistogram:OnMousePos()
	XRecreateRolloverWindow(self)
end

function XHistogram:DrawContent()
	if self.value then
		DrawHistogram(self.value, self.content_box, self.color)
	end
end

function XHistogram:GetRolloverText()
	local histogram = self.value or ""
	local size = #histogram
	if size < 2 or not histogram.from or not histogram.to then
		return ""
	end
	local pt = terminal.GetMousePos()
	local box = self.content_box
	if not pt:InBox(box) then
		return ""
	end
	local bw = box:sizex()
	if bw < 2 then
		return ""
	end
	local idx = 1 + size * (pt:x() - box:min():x()) / bw
	local val = histogram.from + (histogram.to - histogram.from) * (idx - 1) / (size - 1)
	if (histogram.scale or 0) > 1 then
		return string.format("%.3f", val * 1.0 / histogram.scale)
	end
	return string.format("%d", val)
end

DefineClass.HistogramPropertyObj = {
	__parents = {"PropertyObject"},

	properties = {
		{id = "lum", editor = "histogram", default = false,},
		{id = "lum_mean", editor = "number", default = 0, read_only = true, scale = 255, },
		{id = "pixels", editor = "number", default = 0, read_only = true, },
		{id = "r", editor = "histogram", default = false,},
		{id = "g", editor = "histogram", default = false,},
		{id = "b", editor = "histogram", default = false,},
	},
	update_thread = false,
	update_interval = 1000,
}

function HistogramPropertyObj:Getlum_mean()
	return self.lum and self.lum.mean or 0
end

function HistogramPropertyObj:Getpixels()
	return self.lum and self.lum.sum or 0
end

if FirstLoad then
	g_HistogramEnabled = false
end

function GedToggleHistogram()
	ToggleHistogram()
end
function ToggleHistogram()
	if not g_HistogramEnabled then
		g_HistogramEnabled = HistogramPropertyObj:new({})
		g_HistogramEnabled.update_thread = CreateRealTimeThread(function()
			local self = g_HistogramEnabled
			while true do
				if GedObjects[self] then
					self.r, self.g, self.b, self.lum = AsyncBuildHistogram()
					ObjModified(self)
					Sleep(self.update_interval)
				else
					Sleep(2000)
				end
			end
		end)
	end
	GedProperties(g_HistogramEnabled)
end
