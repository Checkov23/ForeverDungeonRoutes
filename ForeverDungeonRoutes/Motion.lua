local _, DR = ...

local Motion = {}
DR.Motion = Motion

function Motion:New(instance)
	return DR.PositionFilter:New(instance)
end

function Motion.Trace()
	return DR.PositionFilter.Trace()
end

function Motion.ClearTrace()
	DR.PositionFilter.ClearTrace()
end
