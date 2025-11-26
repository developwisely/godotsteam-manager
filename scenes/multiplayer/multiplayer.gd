extends Node3D


@onready var public_container: VBoxContainer = %PublicContainer
@onready var friends_container: VBoxContainer = %FriendsContainer
@onready var lobby_info_container: MarginContainer = %LobbyInfoContainer
@onready var lobby_info: Label = %LobbyInfo

var public_lobby_buttons: Dictionary = {}
var friend_lobby_buttons: Dictionary = {}



func _ready() -> void:
	Steam.lobby_match_list.connect(_on_steam_lobby_list_refresh)


func _process(_delta: float) -> void:
	update_lobby_information()


func update_lobby_information() -> void:
	if multiplayer.multiplayer_peer is SteamMultiplayerPeer:
		if multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.ConnectionStatus.CONNECTION_CONNECTED:
			lobby_info_container.visible = true
			lobby_info.text = str('id: ', NetworkManager.steam_lobby_id, '\nname: ', Steam.getLobbyData(NetworkManager.steam_lobby_id, 'name'), '\nplayers: ', Steam.getNumLobbyMembers(NetworkManager.steam_lobby_id), '/', Steam.getLobbyMemberLimit(NetworkManager.steam_lobby_id))
	else:
		lobby_info_container.visible = false


func _on_refresh_friends_pressed() -> void:
	%FriendStatus.text = 'Refreshing lobbies...'
	
	for child in friends_container.get_children():
		child.queue_free()
	
	var friendLobbies: Array[int] = []
	print('loop through friends')
	for friend in Steam.getUserSteamFriends():
		if friend.status == Steam.PersonaState.PERSONA_STATE_ONLINE or friend.status == Steam.PersonaState.PERSONA_STATE_INVISIBLE:
			print('friend is online or invisible')
			var playing: Dictionary = Steam.getFriendGamePlayed(friend.id)
			if playing:
				print('friend is playing game')
				if playing.id == NetworkManager.STEAM_APP_ID:
					print('friend is playing THIS game')
					if str(playing.lobby).is_valid_int():
						print(str('friend has valid lobby: ', playing.lobby))
						var lobbyId: int = str(playing.lobby).to_int()
						friendLobbies.append(lobbyId)
						if lobbyId > 0 and not friend_lobby_buttons.has(lobbyId):
							var lobbyName: String = Steam.getLobbyData(lobbyId, 'name')
							var button: Button = Button.new()
							button.text = str(lobbyName, ': ', Steam.getNumLobbyMembers(lobbyId), '/', Steam.getLobbyMemberLimit(lobbyId))
							button.pressed.connect(_on_lobby_button_pressed.bind(lobbyId))
							friend_lobby_buttons[lobbyId] = button
							friends_container.add_child(button)
	# Clean up friend lobby buttons
	for lobbyId in friend_lobby_buttons.keys():
		if not friendLobbies.has(lobbyId):
			friend_lobby_buttons[lobbyId].queue_free()
			friend_lobby_buttons.erase(lobbyId)
	
	var lobbyCount = friend_lobby_buttons.size()
	if lobbyCount > 0:
		%FriendStatus.text = str(lobbyCount, ' found')
	else:
		%FriendStatus.text = 'No lobbies available.'


func _on_steam_lobby_list_refresh(public_lobbies: Array) -> void:
	for lobbyId in public_lobbies:
		
		var lobbyName: String = Steam.getLobbyData(lobbyId, 'name')
		var memberCount: int = Steam.getNumLobbyMembers(lobbyId)
		var maxMemberCount: int = Steam.getLobbyMemberLimit(lobbyId)
		var button: Button = Button.new()
		button.text = str(lobbyName, ': ', memberCount, '/', maxMemberCount)
		button.pressed.connect(_on_lobby_button_pressed.bind(lobbyId))
		public_lobby_buttons[lobbyId] = button
		public_container.add_child(button)
	# Clean up public lobby buttons
	for lobbyId in public_lobby_buttons.keys():
		if not public_lobbies.has(lobbyId):
			public_lobby_buttons[lobbyId].queue_free()
			public_lobby_buttons.erase(lobbyId)
	
	var lobbyCount = public_lobby_buttons.size()
	if lobbyCount > 0:
		%PublicStatus.text = str(lobbyCount, ' found')
	else:
		%PublicStatus.text = 'No lobbies available.'


func _on_refresh_public_pressed() -> void:
	%PublicStatus.text = 'Refreshing lobbies...'
	for child in public_container.get_children():
		child.queue_free()
	Steam.addRequestLobbyListDistanceFilter(Steam.LOBBY_DISTANCE_FILTER_FAR)
	Steam.requestLobbyList()


func _on_lobby_button_pressed(lobby_id: int) -> void:
	GameLogger.send_log(str('Clicked lobby: ', lobby_id))
	NetworkManager.join_steam_lobby(lobby_id)


func _on_host_lobby_pressed() -> void:
	GameLogger.send_log(str('Clicked host lobby'))
	NetworkManager.host_steam_lobby()
