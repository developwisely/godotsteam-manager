extends Node3D


@onready var public_container: VBoxContainer = %PublicContainer
@onready var friends_container: VBoxContainer = %FriendsContainer
@onready var lobby_info_container: MarginContainer = %LobbyInfoContainer
@onready var lobby_info: Label = %LobbyInfo
@onready var member_list: Label = %MemberList

var public_lobby_buttons: Dictionary = {}
var friend_lobby_buttons: Dictionary = {}



func _ready() -> void:
	NetworkManager.public_search_completed.connect(_on_public_search_completed)
	NetworkManager.friend_search_completed.connect(_on_friend_search_completed)
	#NetworkManager.lobby_created_success.connect(_on_lobby_create_success)
	#NetworkManager.lobby_created_fail.connect(_on_lobby_create_fail)
	#NetworkManager.lobby_joined_success.connect(_on_lobby_joined_success)
	#NetworkManager.lobby_joined_fail.connect(_on_lobby_joined_fail)
	NetworkManager.lobby_members_updated.connect(_on_lobby_members_updated)


func _process(_delta: float) -> void:
	update_lobby_information()


func update_lobby_information() -> void:
	if multiplayer.multiplayer_peer is SteamMultiplayerPeer:
		if multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.ConnectionStatus.CONNECTION_CONNECTED:
			lobby_info_container.visible = true
			lobby_info.text = str('id: ', NetworkManager.steam_lobby_id, '\nname: ', Steam.getLobbyData(NetworkManager.steam_lobby_id, 'name'), '\nplayers: ', Steam.getNumLobbyMembers(NetworkManager.steam_lobby_id), '/', Steam.getLobbyMemberLimit(NetworkManager.steam_lobby_id))
	else:
		lobby_info_container.visible = false


func _on_lobby_members_updated() -> void:
	var memberString: String = ''
	var members = NetworkManager.steam_lobby_members
	for i in members:
		memberString += str('\n', members[i].steam_name, '(', members[i].steam_id, ')')
	member_list.text = str('Member List:', memberString)


func _on_refresh_friends_pressed() -> void:
	%FriendStatus.text = 'Refreshing lobbies...'
	for child in friends_container.get_children():
		child.queue_free()
	
	for lobbyId in friend_lobby_buttons.keys():
		friend_lobby_buttons[lobbyId].queue_free()
		friend_lobby_buttons.erase(lobbyId)
	NetworkManager.get_steam_friend_lobbies()


func _on_friend_search_completed() -> void:
	var friendLobbies = NetworkManager.friend_lobby_search_results
	
	for friendSteamId in friendLobbies.keys():
		var friendLobbyId: int = friendLobbies[friendSteamId]
		var lobbyName: String = Steam.getLobbyData(friendLobbyId, 'name')
		var memberCount: int = Steam.getNumLobbyMembers(friendLobbyId)
		var maxMemberCount: int = Steam.getLobbyMemberLimit(friendLobbyId)
		var button: Button = Button.new()
		button.text = str(lobbyName, ': ', memberCount, '/', maxMemberCount)
		button.pressed.connect(_on_lobby_button_pressed.bind(friendLobbyId))
		friend_lobby_buttons[friendLobbyId] = button
	
	var lobbyCount = friend_lobby_buttons.size()
	if lobbyCount > 0:
		%FriendStatus.text = str(lobbyCount, ' found')
	else:
		%FriendStatus.text = 'No lobbies available.'


func _on_public_search_completed() -> void:
	var publicLobbies = NetworkManager.steam_lobby_search_results
	
	for lobbyId in publicLobbies:
		var lobbyName: String = Steam.getLobbyData(lobbyId, 'name')
		var memberCount: int = Steam.getNumLobbyMembers(lobbyId)
		var maxMemberCount: int = Steam.getLobbyMemberLimit(lobbyId)
		var button: Button = Button.new()
		button.text = str(lobbyName, ': ', memberCount, '/', maxMemberCount)
		button.pressed.connect(_on_lobby_button_pressed.bind(lobbyId))
		public_lobby_buttons[lobbyId] = button
		public_container.add_child(button)
	
	var lobbyCount = public_lobby_buttons.size()
	if lobbyCount > 0:
		%PublicStatus.text = str(lobbyCount, ' found')
	else:
		%PublicStatus.text = 'No lobbies available.'


func _on_refresh_public_pressed() -> void:
	%PublicStatus.text = 'Refreshing lobbies...'
	for child in public_container.get_children():
		child.queue_free()
	
	for lobbyId in public_lobby_buttons.keys():
		public_lobby_buttons[lobbyId].queue_free()
		public_lobby_buttons.erase(lobbyId)
	NetworkManager.get_steam_lobbies()


func _on_lobby_button_pressed(lobby_id: int) -> void:
	GameLogger.send_log(str('Clicked lobby: ', lobby_id))
	NetworkManager.join_steam_lobby(lobby_id)


func _on_host_lobby_pressed() -> void:
	GameLogger.send_log(str('Clicked host lobby'))
	NetworkManager.host_steam_lobby()
