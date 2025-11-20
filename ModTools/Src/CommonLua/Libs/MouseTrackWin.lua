-- tracks the mouse while pressed in a window - track_width, track_height defines the track size of the window
DefineClass.MouseTrackWin = {
	__parents = { "XDialog" },
	HandleMouse = true,
	
	track_absolute = false,
	track_width = 1000,
	track_height = 1000,

	track_mouse_pos = false,
	last_track_x = 0,
	last_track_y = 0,
}

function MouseTrackWin:TrackPos(x, y, dx, dy, pt)
end

function MouseTrackWin:OnMouseButtonDown(pt, button)
	if button == "L" or button == "R" then
		self.track_mouse_pos = self.track_absolute and self:GetPos() or pt
		self.last_track_x = 0
		self.last_track_y = 0
		self.desktop:SetMouseCapture(self)
		return "break"
	end
end

function MouseTrackWin:OnMousePos(pt)
	if self.track_mouse_pos then
		local x = pt:x() - self.track_mouse_pos:x()
		local y = pt:y() - self.track_mouse_pos:y()
		x = x * self.track_width / self.content_box:sizex()
		y = y * self.track_height / self.content_box:sizey()
		self:TrackPos(x, y, x - self.last_track_x, y - self.last_track_y, pt)
		self.last_track_x = x
		self.last_track_y = y
	end	
	return "break"
end

function MouseTrackWin:OnCaptureLost()
	self.track_mouse_pos = nil
	self.last_track_x = nil
	self.last_track_y = nil
end

function MouseTrackWin:OnMouseButtonUp(pt, button)
	if button == "L" or button == "R" then
		self:OnMousePos(pt)
		self.desktop:SetMouseCapture()
		return "break"
	end
end
