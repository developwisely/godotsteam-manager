extends Node

signal logged_message

var logs: Array[String] = []

func send_log(message: String, time: float = 0.0) -> void:
	if time > 0.0:
		var timestamp = "%d:02d" % [floor(time / 60), int(time) % 60]
		message = str(timestamp, ': ', message)
	
	logs.append(message)
	logged_message.emit(message)
