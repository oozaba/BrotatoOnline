extends Node

# BrotatoOnline - 土豆兄弟在线联机 Mod 入口
# 通过 Godot Mod Loader 加载，作为首个网络初始化点

const MOD_NAME = "BrotatoOnline"
const MOD_VERSION = "0.1.0"

var network_manager = null
var lobby_ui = null

func _init():
	var mod_loader = _get_mod_loader()
	if mod_loader:
		mod_loader.call_deferred("add_child", self)
		print("[%s] v%s loaded" % [MOD_NAME, MOD_VERSION])

func _ready():
	_initialize_network_manager()
	_register_autoloads()
	_hook_game_scenes()

func _get_mod_loader():
	var root = get_tree().get_root()
	for child in root.get_children():
		if child.get_script() and "ModLoader" in child.get_script().resource_path:
			return child
	return null

func _initialize_network_manager():
	var NetworkManager = load("res://mods-unpacked/YourName-BrotatoOnline/network/network_manager.gd")
	if not NetworkManager:
		print("[%s] ERROR: Failed to load NetworkManager" % MOD_NAME)
		return
	network_manager = NetworkManager.new()
	network_manager.name = "BrotatoNetworkManager"
	get_tree().get_root().add_child(network_manager)
	print("[%s] NetworkManager initialized" % MOD_NAME)

func _register_autoloads():
	# 确保 NetworkManager 在所有场景中可用
	# Godot Mod Loader 环境下，直接挂到 root 即可
	pass

func _hook_game_scenes():
	# 劫持游戏主菜单，加入联机入口按钮
	# 实际 hook 逻辑在 lobby.gd 中通过 Mod Loader 脚本扩展实现
	pass
