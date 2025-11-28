extends Node

signal public_search_completed
signal friend_search_completed
signal lobby_created_success
signal lobby_created_fail
signal lobby_joined_success
signal lobby_joined_fail
signal lobby_members_updated


const STEAM_APP_ID: int = 480
const MAX_LOBBY_SIZE: int = 6

var your_steam_id: int
var your_steam_name: String
var steam_peer: SteamMultiplayerPeer
var steam_lobby_data: Dictionary = {}
var steam_lobby_id: int = 0
var steam_lobby_owner: int = 0
var steam_lobby_members: Dictionary

var steam_lobby_search_results: Dictionary = {}
var friend_lobby_search_results: Dictionary = {}


func _ready() -> void:
	if !Steam:
		push_warning('Steam not found. Offline mode only.')
		GameLogger.send_log('Error: Steam not found. Offline mode only.')
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		return

	Steam.steamInitEx(STEAM_APP_ID, true)
	Steam.initRelayNetworkAccess()
	
	your_steam_id = Steam.getSteamID()
	your_steam_name = Steam.getPersonaName()
	
	setup_steam_event_connections()
	check_command_line_arguments()


func _process(_delta : float) -> void:
	Steam.run_callbacks()



#region Steam Callbacks
# Callback for Steam lobby_created
func _on_steam_lobby_created(status: int, lobby_id: int) -> void:
	if status == Steam.Result.RESULT_OK:
		var lobbyOwner: int = Steam.getLobbyOwner(lobby_id)
		steam_lobby_id = lobby_id
		steam_lobby_owner = lobbyOwner
		Steam.setLobbyData(steam_lobby_id, 'name', str(your_steam_name, "'s Lobby"))
		Steam.setLobbyJoinable(steam_lobby_id, true)
		GameLogger.send_log(str('Success: Steam lobby created: ', steam_lobby_id))
		get_lobby_members()
		lobby_created_success.emit()
		
		# Allow P2P connections to fallback to being relayed through Steam if needed
		var setRelay: bool = Steam.allowP2PPacketRelay(true)
		GameLogger.send_log("Allowing Steam to be relay backup: %s" % setRelay)
		
		# set the peer
		steam_peer = SteamMultiplayerPeer.new()
		steam_peer.create_host(0)
		multiplayer.set_multiplayer_peer(steam_peer)
	else:
		# handle error
		GameLogger.send_log('Error: failed to create Steam lobby')
		lobby_created_fail.emit()


# Callback for Steam lobby_joined
func _on_steam_lobby_joined(lobby_id: int, _permissions: int, _locked: bool, status: int) -> void:
	if status == Steam.CHAT_ROOM_ENTER_RESPONSE_SUCCESS:
		var lobbyOwner: int = Steam.getLobbyOwner(lobby_id)
		if lobbyOwner == your_steam_id:
			# we are the host, so ignore lobby join
			GameLogger.send_log('Info: join lobby skipped because you are the host')
			return
		
		steam_lobby_id = lobby_id
		steam_lobby_owner = lobbyOwner
		get_lobby_members()
		lobby_joined_success.emit()
		
		# set the peer
		steam_peer = SteamMultiplayerPeer.new()
		steam_peer.create_client(steam_lobby_owner, 0)
		multiplayer.set_multiplayer_peer(steam_peer)
	else:
		# Handle error
		var fail_reason: String
		match status:
			Steam.CHAT_ROOM_ENTER_RESPONSE_DOESNT_EXIST: fail_reason = "This lobby no longer exists."
			Steam.CHAT_ROOM_ENTER_RESPONSE_NOT_ALLOWED: fail_reason = "You don't have permission to join this lobby."
			Steam.CHAT_ROOM_ENTER_RESPONSE_FULL: fail_reason = "The lobby is now full."
			Steam.CHAT_ROOM_ENTER_RESPONSE_ERROR: fail_reason = "Uh... something unexpected happened!"
			Steam.CHAT_ROOM_ENTER_RESPONSE_BANNED: fail_reason = "You are banned from this lobby."
			Steam.CHAT_ROOM_ENTER_RESPONSE_LIMITED: fail_reason = "You cannot join due to having a limited account."
			Steam.CHAT_ROOM_ENTER_RESPONSE_CLAN_DISABLED: fail_reason = "This lobby is locked or disabled."
			Steam.CHAT_ROOM_ENTER_RESPONSE_COMMUNITY_BAN: fail_reason = "This lobby is community locked."
			Steam.CHAT_ROOM_ENTER_RESPONSE_MEMBER_BLOCKED_YOU: fail_reason = "A user in the lobby has blocked you from joining."
			Steam.CHAT_ROOM_ENTER_RESPONSE_YOU_BLOCKED_MEMBER: fail_reason = "A user you have blocked is in the lobby."
		
		GameLogger.send_log("Error when joining lobby: %s" % fail_reason)
		lobby_joined_fail.emit()



# Fires when attempting to join a friends lobby from friends list or invite
func _on_steam_lobby_join_requested(lobby_id: int, owner_steam_id: int) -> void:
	var lobbyOwnerName: String = Steam.getFriendPersonaName(owner_steam_id)
	GameLogger.send_log("Joining %s's lobby..." % lobbyOwnerName)
	join_steam_lobby(lobby_id)


# A user in the lobby has changed their information
func _on_steam_persona_change(player_steam_id: int, _flag: int) -> void:
	if steam_lobby_id > 0:
		GameLogger.send_log("A user (%s) had information change, update the lobby list" % player_steam_id)
		get_lobby_members()


# Callback from Steam lobby_match_list
func _on_steam_lobby_list_refresh(lobbies: Array) -> void:
	steam_lobby_search_results.clear()
	
	for lobby_id in lobbies:
		var lobbyName: String = Steam.getLobbyData(lobby_id, 'name')
		var lobbyNumPlayers: int = Steam.getNumLobbyMembers(lobby_id)
		steam_lobby_search_results[lobby_id] = { 'name': lobbyName, 'players': lobbyNumPlayers }
	
	public_search_completed.emit()


# Fired when a steam lobby action has happened, sent to all members
func _on_steam_lobby_chat_update(_lobby_id: int, user_steam_id: int, _making_change_id: int, chat_state: int) -> void:
	var userChangedName: String = Steam.getFriendPersonaName(user_steam_id)
	
	if chat_state == Steam.CHAT_MEMBER_STATE_CHANGE_ENTERED:
		GameLogger.send_log("%s has joined the lobby." % userChangedName)
	elif chat_state == Steam.CHAT_MEMBER_STATE_CHANGE_LEFT:
		GameLogger.send_log("%s has left the lobby." % userChangedName)
	elif chat_state == Steam.CHAT_MEMBER_STATE_CHANGE_KICKED:
		GameLogger.send_log("%s has been kicked from the lobby." % userChangedName)
	elif chat_state == Steam.CHAT_MEMBER_STATE_CHANGE_BANNED:
		GameLogger.send_log("%s has been banned from the lobby." % userChangedName)
	else:
		GameLogger.send_log("%s did... something." % userChangedName)
	
	get_lobby_members()
#endregion Steam Callbacks


#region Callables
# Call to get a fresh list of public lobbies
func get_steam_lobbies() -> void:
	GameLogger.send_log("Attempting to get a list of public Steam lobbies.")
	Steam.addRequestLobbyListDistanceFilter(Steam.LOBBY_DISTANCE_FILTER_FAR)
	Steam.requestLobbyList()


# Call to get a fresh list of lobbies with friends in them
func get_steam_friend_lobbies() -> void:
	GameLogger.send_log("Attempting to get a list of Steam lobbies that contain friends.")
	friend_lobby_search_results.clear()
	for i in range(0, Steam.getFriendCount()):
		var friendSteamId: int = Steam.getFriendByIndex(i, Steam.FRIEND_FLAG_IMMEDIATE)
		var friendGameInfo: Dictionary = Steam.getFriendGamePlayed(friendSteamId)
		
		if friendGameInfo.is_empty():
			# not playing a game, skip
			continue
		else:
			# friend playing a game
			var gameId: int = friendGameInfo['id']
			var gameLobby = friendGameInfo['lobby']
			
			if gameId != STEAM_APP_ID or gameLobby is String:
				# either not same game, or not in a lobby, skip
				continue
			
			friend_lobby_search_results[friendSteamId] = str(gameLobby).to_int()
	
	friend_search_completed.emit()


# Call this to check if a friend is in a lobby
func is_friend_still_in_lobby(steam_id: int, lobby_id: int) -> bool:
	GameLogger.send_log("Checking if friend is still in a Steam lobby.")
	var gameInfo: Dictionary = Steam.getFriendGamePlayed(steam_id)
	if gameInfo.is_empty():
		return false
	
	# Friend is in game
	var gameId: int = gameInfo['id']
	var gameLobby = gameInfo['lobby']
	
	# Return true if they are in the same game and have the same lobby_id
	return gameId == STEAM_APP_ID and gameLobby is int and gameLobby == lobby_id


# Call this to update the lobby members
func get_lobby_members() -> void:
	GameLogger.send_log("Refreshing Steam lobby members.")
	steam_lobby_members.clear()
	var numOfMembers: int = Steam.getNumLobbyMembers(steam_lobby_id)
	
	for memberIndex in range(0, numOfMembers):
		var memberSteamId: int = Steam.getLobbyMemberByIndex(steam_lobby_id, memberIndex)
		var memberSteamName: String = Steam.getFriendPersonaName(memberSteamId)
		steam_lobby_members[memberIndex] = { 'steam_name': memberSteamName, 'steam_id': memberSteamId }
	
	lobby_members_updated.emit()


# Call this for YOU to host a Steam lobby
func host_steam_lobby(lobby_type: Steam.LobbyType = Steam.LobbyType.LOBBY_TYPE_FRIENDS_ONLY) -> void:
	if steam_lobby_id != 0:
		GameLogger.send_log("Already in a Steam lobby.")
		return
	
	GameLogger.send_log("Attempting to create Steam lobby.")
	steam_lobby_members.clear()
	# Steam.LobbyType.LOBBY_TYPE_FRIENDS_ONLY
	# Steam.LobbyType.LOBBY_TYPE_PUBLIC
	# Steam.LobbyType.LOBBY_TYPE_INVISIBLE
	Steam.createLobby(lobby_type, MAX_LOBBY_SIZE)


# Call this for YOU to join a Steam lobby
func join_steam_lobby(lobby_id: int) -> void:
	GameLogger.send_log("Attempting to join Steam lobby: %s" % lobby_id)
	steam_lobby_members.clear()
	Steam.joinLobby(lobby_id)


# Call this for YOU to leave a Steam lobby
func leave_steam_lobby() -> void:
	if steam_lobby_id != 0:
		GameLogger.send_log("Leaving Steam lobby: %s" % steam_lobby_id)
		Steam.leaveLobby(steam_lobby_id)
		steam_lobby_id = 0
		
		# Close session with all peers
		for memberIndex in steam_lobby_members.keys():
			if steam_lobby_members[memberIndex].steam_id != your_steam_id:
				Steam.closeP2PSessionWithUser(steam_lobby_members[memberIndex].steam_id)
		
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		steam_lobby_members.clear()
#endregion Callables


#region Behind The Scenes
# Call this to test connections
func send_p2p_handshake() -> void:
	#GameLogger.send_log("Sending P2P handshake to the lobby")
	#send_p2p_packet(0, { "message": "handshake", "from": str(your_steam_id, ' / ', your_steam_name) })
	pass



# Connections to all the steam events
func setup_steam_event_connections() -> void:
	#Steam.lobby_data_update.connect(_on_lobby_data_update)
	#Steam.lobby_invite.connect(_on_lobby_invite)
	#Steam.lobby_message.connect(_on_lobby_message)
	Steam.lobby_created.connect(_on_steam_lobby_created)
	Steam.lobby_joined.connect(_on_steam_lobby_joined)
	Steam.join_requested.connect(_on_steam_lobby_join_requested)
	Steam.lobby_match_list.connect(_on_steam_lobby_list_refresh)
	Steam.lobby_chat_update.connect(_on_steam_lobby_chat_update)
	Steam.persona_state_change.connect(_on_steam_persona_change)



# Used when joining from steam friends list or invite
func check_command_line_arguments() -> void:
	var arguments: Array = OS.get_cmdline_args()
	if arguments.size() > 0:
		# check for steam connection argument
		if arguments[0] == "+connect_lobby":
			# check if invite exists
			if int(arguments[1]) > 0:
				# At this point, you'll probably want to change scenes
				# Something like a loading into lobby screen
				GameLogger.send_log("Command line lobby ID: %s" % arguments[1])
				join_steam_lobby(int(arguments[1]))
#endregion Behind The Scenes
