DefineClass.Door =
{
	flags = { efShadow = false, efSunShadow = false },
	__parents = { "Object", "ComponentAttach", "ComponentAnim", },

	openingState = "opening",
	closedState = "idle",
	open_counter = 0,

	trace_setcmd = false,
}

function Door:Init()
	self:SetState( self.closedState, 0, 0 )
end

function Door:Open()
	self.open_counter = self.open_counter + 1
	if self.open_counter == 1 then
		if self:GetStateText() ~= self.openingState then
			self:SetStateText(self.openingState, 0, 0)
		elseif IsFlagSet(self:GetAnimFlags(), const.eReverse) then
			self:SetStateText(self.openingState, const.eKeepPhase, 0)
		end
	end
end

function Door:Close()
	self.open_counter = Max(0, self.open_counter - 1)
	if self.open_counter == 0 then
		local anim = self:GetStateText()
		if anim == self.openingState then
			if not IsFlagSet(self:GetAnimFlags(), const.eReverse) then
				self:SetStateText(self.openingState, const.eReverse + const.eKeepPhase, 0)
			end
		end
	end
end

function Door:TimeToOpen()
	if self.open_counter > 0 then
		local t = self:TimeToAnimEnd()
		if t > 1 then
			return t - 1
		end
	end
	return 0
end

-- older saved game fix
function Door:SetCommand()
end

-----------------------------

DefineClass.DoorWithFX = {
	flags = { efShadow = false, efSunShadow = false },
	__parents = { "Object", "CommandObject", "ComponentAttach", "ComponentAnim", },

	openingState = "opening",
	closedState = "idle",
	open_counter = 0,
}

function DoorWithFX:Init()
	self:SetState(self.closedState, 0, 0)
end

function DoorWithFX:Open()
	self.open_counter = self.open_counter + 1
	if self.open_counter == 1 then
		self:SetCommand("DoOpen")
	end
end

function DoorWithFX:Close()
	self.open_counter = self.open_counter - 1
	assert(self.open_counter >= 0)
	if self.open_counter == 0 then
		self:SetCommand("DoClose")
	end
end

function DoorWithFX:DoOpen()
	self:PushDestructor(function(self)
		if not IsValid(self) then return end
		PlayFX({
			actionFXClass = "DoorOpen",
			actionFXMoment = "end",
			actor = self,
			map = self:GetMap(),
		})
	end)
	
	PlayFX("DoorOpen", "start", self)
	if self:GetStateText() ~= self.openingState then
		self:SetStateText(self.openingState, 0, 0)
	elseif IsFlagSet(self:GetAnimFlags(), const.eReverse) then
		self:SetStateText(self.openingState, const.eKeepPhase, 0)
	end
	
	Sleep(self:TimeToAnimEnd())
	self:PopAndCallDestructor()
end

function DoorWithFX:DoClose()
	self:PushDestructor(function(self)
		if not IsValid(self) then return end
		PlayFX({
			actionFXClass = "DoorClose",
			actionFXMoment = "end",
			actor = self,
			map = self:GetMap(),
		})
	end)
	
	PlayFX("DoorClose", "start", self)
	local anim = self:GetStateText()
	if anim == self.openingState then
		if not IsFlagSet(self:GetAnimFlags(), const.eReverse) then
			self:SetStateText(self.openingState, const.eReverse + const.eKeepPhase, 0)
		end
	end
	
	Sleep(self:TimeToAnimEnd())
	self:PopAndCallDestructor()
end

function DoorWithFX:TimeToOpen()
	if self.open_counter > 0 then
		local t = self:TimeToAnimEnd()
		if t > 1 then
			return t - 1
		end
	end
	return 0
end

function OnMsg.GatherFXActors(list)
	list[#list + 1] = "DoorWithFX"
end

function OnMsg.GatherFXActions(list)
	list[#list + 1] = "DoorOpen"
	list[#list + 1] = "DoorClose"
end
