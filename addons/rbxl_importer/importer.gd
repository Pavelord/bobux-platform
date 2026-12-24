class_name RbxlServerImporter
extends Node

# Use the same authenticated data-only converter as mobile Studio. The server
# never chooses a client path or supplies a PackedScene to be instantiated.
func import_rbxl(path: String) -> Dictionary:
	return await CloudAPI.convert_roblox_place(path)
