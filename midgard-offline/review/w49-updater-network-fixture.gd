extends "res://addons/svv_offline/client_updates.gd"
## Only this disposable fixture replaces the platform directory and world gate.
var qa_folder := ""

func _safe() -> bool:
	return true

func _directory() -> String:
	return qa_folder

func open_menu() -> void:
	pass
