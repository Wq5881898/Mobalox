local BattleRoomEventBindings = {}

function BattleRoomEventBindings.Bind(config)
	local roomSystemAvailable = config.roomSystemAvailable
	local battleRoomEvent = config.battleRoomEvent
	local getCurrentBattleRoomState = config.getCurrentBattleRoomState
	local setCurrentBattleRoomState = config.setCurrentBattleRoomState
	local refreshBattleRoomLists = config.refreshBattleRoomLists
	local refreshBattlePanel = config.refreshBattlePanel
	local refreshCurrentBattleState = config.refreshCurrentBattleState

	if not roomSystemAvailable or not battleRoomEvent or not battleRoomEvent:IsA("RemoteEvent") then
		return
	end

	battleRoomEvent.OnClientEvent:Connect(function(eventType, payload)
		if eventType == "room_created" or eventType == "room_updated" or eventType == "room_started" then
			if payload and payload.Summary then
				local currentState = getCurrentBattleRoomState()
				if currentState and currentState.Summary and currentState.Summary.RoomId == payload.Summary.RoomId then
					local currentStatus = currentState.Summary.Status
					local nextStatus = payload.Summary.Status
					if not (currentStatus == "playing" and nextStatus == "finished") then
						setCurrentBattleRoomState(payload)
					end
				end
			end
			refreshBattleRoomLists()
			refreshBattlePanel()
		elseif eventType == "room_removed" then
			local currentState = getCurrentBattleRoomState()
			if currentState and currentState.Summary and currentState.Summary.RoomId == payload.RoomId then
				setCurrentBattleRoomState(nil)
			end
			refreshBattleRoomLists()
			refreshBattlePanel()
		elseif eventType == "room_service_ready" then
			refreshBattleRoomLists()
			refreshCurrentBattleState()
			refreshBattlePanel()
		end
	end)
end

return BattleRoomEventBindings
