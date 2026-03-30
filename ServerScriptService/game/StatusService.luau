local Workspace = game:GetService("Workspace")

local StatusService = {}

local started = false
local statusStateByUnit = {}

local TRANSIENT_STATUS_WHITELIST = {
	dot = true,
	root = true,
	slow = true,
	channeling = true,
	buff = true,
	debuff = true,
	hot = true,
	shield = true,
}

local function now()
	return Workspace:GetServerTimeNow()
end

local function getUnitBucket(unit)
	if not unit then
		return nil
	end

	local bucket = statusStateByUnit[unit]
	if not bucket then
		bucket = {
			statuses = {},
		}
		statusStateByUnit[unit] = bucket
	end

	return bucket
end

local function normalizeStatusConfig(Constants, statusConfig)
	if type(statusConfig) ~= "table" then
		return nil
	end

	local statusType = statusConfig.StatusType or statusConfig.Type or statusConfig.Key
	if type(statusType) ~= "string" then
		return nil
	end

	local duration = tonumber(statusConfig.Duration or statusConfig.TimeLeft or 0) or 0
	local maxStacks = tonumber(statusConfig.MaxStacks or 1) or 1
	if maxStacks < 1 then
		maxStacks = 1
	end

	return {
		Key = statusConfig.Key or statusType,
		StatusType = statusType,
		Duration = math.max(duration, 0),
		MaxStacks = maxStacks,
		TickInterval = tonumber(statusConfig.TickInterval),
		NumericValue = tonumber(statusConfig.NumericValue or statusConfig.Value),
		InterruptOnMove = statusConfig.InterruptOnMove == true,
		InterruptOnStun = statusConfig.InterruptOnStun ~= false,
		InterruptOnOutOfRange = statusConfig.InterruptOnOutOfRange == true,
		InterruptOnTargetLost = statusConfig.InterruptOnTargetLost == true,
		SourceId = statusConfig.SourceId,
		DisplayPriority = tonumber(statusConfig.DisplayPriority or 0) or 0,
		Raw = statusConfig,
	}
end

local function makeStatusRecord(normalized, sourceUnit)
	local startTime = now()
	local sourceId = normalized.SourceId
	if sourceId == nil then
		sourceId = sourceUnit and tostring(sourceUnit) or "unknown"
	end
	return {
		Key = normalized.Key,
		StatusType = normalized.StatusType,
		SourceId = sourceId,
		SourceUnit = sourceUnit,
		StartedAt = startTime,
		ExpiresAt = startTime + normalized.Duration,
		Duration = normalized.Duration,
		MaxStacks = normalized.MaxStacks,
		StackCount = 1,
		NumericValue = normalized.NumericValue,
		TickInterval = normalized.TickInterval,
		NextTickAt = normalized.TickInterval and (startTime + normalized.TickInterval) or nil,
		DisplayPriority = normalized.DisplayPriority,
		InterruptOnMove = normalized.InterruptOnMove,
		InterruptOnStun = normalized.InterruptOnStun,
		InterruptOnOutOfRange = normalized.InterruptOnOutOfRange,
		InterruptOnTargetLost = normalized.InterruptOnTargetLost,
	}
end

local function shouldRefreshInsteadOfStack(record, normalized)
	if not record then
		return false
	end

	if record.Key ~= normalized.Key then
		return false
	end

	return record.SourceId == (normalized.SourceId or record.SourceId)
end

local function removeExpiredStatuses(unit, bucket)
	if not bucket then
		return
	end

	local t = now()
	for index = #bucket.statuses, 1, -1 do
		local record = bucket.statuses[index]
		if (record.ExpiresAt or 0) <= t then
			table.remove(bucket.statuses, index)
		end
	end

	if #bucket.statuses == 0 then
		statusStateByUnit[unit] = nil
	end
end

function StatusService.ApplyStatus(Constants, targetUnit, statusConfig, sourceUnit)
	local normalized = normalizeStatusConfig(Constants, statusConfig)
	if not normalized or not targetUnit then
		return false, "invalid_status"
	end

	local bucket = getUnitBucket(targetUnit)
	if not bucket then
		return false, "invalid_target"
	end

	for _, record in bucket.statuses do
		if shouldRefreshInsteadOfStack(record, normalized) then
			record.ExpiresAt = now() + normalized.Duration
			record.Duration = normalized.Duration
			record.StackCount = math.min((record.StackCount or 1) + 1, normalized.MaxStacks)
			return true, "refreshed"
		end
	end

	table.insert(bucket.statuses, makeStatusRecord(normalized, sourceUnit))
	return true, "applied"
end

function StatusService.RefreshStatus(_Constants, targetUnit, statusKey, _sourceUnit)
	local bucket = statusStateByUnit[targetUnit]
	if not bucket then
		return false
	end

	for _, record in bucket.statuses do
		if record.Key == statusKey then
			record.ExpiresAt = now() + (record.Duration or 0)
			return true
		end
	end

	return false
end

function StatusService.RemoveStatus(_Constants, targetUnit, statusKey, reason)
	local bucket = statusStateByUnit[targetUnit]
	if not bucket then
		return false, "missing_target"
	end

	for index = #bucket.statuses, 1, -1 do
		local record = bucket.statuses[index]
		if record.Key == statusKey then
			record.RemoveReason = reason
			table.remove(bucket.statuses, index)
			if #bucket.statuses == 0 then
				statusStateByUnit[targetUnit] = nil
			end
			return true, "removed"
		end
	end

	return false, "missing_status"
end

function StatusService.HasStatus(_Constants, targetUnit, statusKey)
	local bucket = statusStateByUnit[targetUnit]
	if not bucket then
		return false
	end

	for _, record in bucket.statuses do
		if record.Key == statusKey then
			return true
		end
	end

	return false
end

function StatusService.GetStatuses(_Constants, targetUnit)
	local bucket = statusStateByUnit[targetUnit]
	if not bucket then
		return {}
	end

	local copy = {}
	for _, record in bucket.statuses do
		table.insert(copy, {
			Key = record.Key,
			StatusType = record.StatusType,
			StackCount = record.StackCount,
			TimeLeft = math.max((record.ExpiresAt or 0) - now(), 0),
			DisplayPriority = record.DisplayPriority,
		})
	end

	table.sort(copy, function(a, b)
		return (a.DisplayPriority or 0) > (b.DisplayPriority or 0)
	end)

	return copy
end

function StatusService.InterruptChanneling(_Constants, targetUnit, interruptReason)
	local bucket = statusStateByUnit[targetUnit]
	if not bucket then
		return false
	end

	for index = #bucket.statuses, 1, -1 do
		local record = bucket.statuses[index]
		if record.StatusType == "channeling" or record.Key == "Channeling" then
			record.RemoveReason = interruptReason or "interrupt"
			table.remove(bucket.statuses, index)
			if #bucket.statuses == 0 then
				statusStateByUnit[targetUnit] = nil
			end
			return true
		end
	end

	return false
end

function StatusService.ClearTransientStatuses(_Constants, targetUnit, reason)
	local bucket = statusStateByUnit[targetUnit]
	if not bucket then
		return 0
	end

	local removed = 0
	for index = #bucket.statuses, 1, -1 do
		local record = bucket.statuses[index]
		local statusType = tostring(record.StatusType or ""):lower()
		if TRANSIENT_STATUS_WHITELIST[statusType] then
			record.RemoveReason = reason or "clear_transient"
			table.remove(bucket.statuses, index)
			removed += 1
		end
	end

	if #bucket.statuses == 0 then
		statusStateByUnit[targetUnit] = nil
	end

	return removed
end

function StatusService.Tick(Constants)
	for unit, bucket in statusStateByUnit do
		if not unit or not unit.Parent then
			statusStateByUnit[unit] = nil
		else
			removeExpiredStatuses(unit, bucket)
		end
	end
end

function StatusService.Start(Constants)
	if started then
		return
	end
	started = true

	task.spawn(function()
		while started do
			StatusService.Tick(Constants)
			task.wait(0.1)
		end
	end)
end

return StatusService
