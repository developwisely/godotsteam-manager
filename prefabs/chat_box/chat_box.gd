extends MarginContainer
class_name ChatBox


enum Status {
	CONNECTED,
	CONNECTING,
	DISCONNECTED,
	OFFLINE,
}

const STATUS_COLORS: Dictionary[Status, String] = {
	Status.CONNECTED: "lime_green",
	Status.CONNECTING: "gold",
	Status.DISCONNECTED: "tomato",
	Status.OFFLINE: "crimson",
}

@export var message: PackedScene

@onready var status_value: Label = %StatusValue
@onready var in_lobby_value: Label = %InLobbyValue
@onready var message_container: VBoxContainer = %MessageContainer



func _ready() -> void:
	if !message:
		push_warning('Message is not attached to ChatBox')
		return
	
	GameLogger.logged_message.connect(_on_logged_message)
	update_existing_logs()


func _process(_delta: float) -> void:
	update_status()


func update_status() -> void:
	if multiplayer.multiplayer_peer is SteamMultiplayerPeer:
		match multiplayer.multiplayer_peer.get_connection_status():
			MultiplayerPeer.ConnectionStatus.CONNECTION_DISCONNECTED:
				status_value.label_settings.font_color = STATUS_COLORS[Status.DISCONNECTED]
				status_value.text = "Disconnected"
				in_lobby_value.label_settings.font_color = STATUS_COLORS[Status.OFFLINE]
				in_lobby_value.text = "false"
			MultiplayerPeer.ConnectionStatus.CONNECTION_CONNECTING:
				status_value.label_settings.font_color = STATUS_COLORS[Status.CONNECTING]
				status_value.text = "Connecting..."
				in_lobby_value.label_settings.font_color = STATUS_COLORS[Status.OFFLINE]
				in_lobby_value.text = "false"
			MultiplayerPeer.ConnectionStatus.CONNECTION_CONNECTED:
				status_value.label_settings.font_color = STATUS_COLORS[Status.CONNECTED]
				status_value.text = "Connected"
				in_lobby_value.label_settings.font_color = STATUS_COLORS[Status.CONNECTED]
				in_lobby_value.text = "Hosting" if multiplayer.is_server() else "Joined"
	else:
		status_value.label_settings.font_color = STATUS_COLORS[Status.OFFLINE]
		status_value.text = "Offline"
		in_lobby_value.label_settings.font_color = STATUS_COLORS[Status.OFFLINE]
		in_lobby_value.text = "false"


func update_existing_logs() -> void:
	for child in message_container.get_children():
		child.queue_free()
		
	for log_text in GameLogger.logs:
		add_new_message(log_text)


func add_new_message(text: String) -> void:
	var label: Label = message.instantiate()
	label.text = text
	message_container.add_child(label)


func _on_logged_message(log_text: String) -> void:
	add_new_message(log_text)


func _on_leave_lobby_pressed() -> void:
	# this shold be handled in networking manager
	multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	GameLogger.send_log('Info: disconnecting from Steam lobby')
