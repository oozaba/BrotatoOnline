extends Node
# WaveSync.gd - 波次/事件/道具同步
# 主机控制波次节奏，等待所有客户端准备好再开始

class_name WaveSyncManager

# 波次状态
var current_wave = 0
var wave_active = false
var ready_players = {}  # {peer_id: true/false}

# 信号
signal wave_starting(wave_number)
signal wave_ended(wave_number)
signal all_players_ready()
signal item_dropped(item_type, position, net_id)
signal item_picked_up(net_id, peer_id)

func _ready():
	if NetworkManager:
		NetworkManager.connect("player_list_updated", self, "_on_players_changed")

func _on_players_changed(players: Dictionary):
	# 同步 ready 状态
	for id in players.keys():
		if not id in ready_players:
			ready_players[id] = false

# ---- 波次控制 ----
func start_next_wave():
	"""主机调用：开始下一波"""
	if not NetworkManager.is_host:
		return
	current_wave += 1
	wave_active = true

	# 生成确定性种子
	var seed_value = OS.get_unix_time() + current_wave * 1000

	# 获取本波敌人配置
	var enemy_types = _get_wave_enemy_types(current_wave)

	# 广播波次开始
	rpc("_rpc_wave_start", current_wave, seed_value, enemy_types)

remotesync func _rpc_wave_start(wave_number: int, seed_value: int, enemy_types: Array):
	current_wave = wave_number
	wave_active = true
	emit_signal("wave_starting", wave_number)

	# 设置确定性种子
	var rng = NetworkSync.seeded_random(seed_value)

	# 触发游戏波次开始逻辑
	_trigger_game_wave_start(wave_number, enemy_types, seed_value)

func end_wave():
	"""主机调用：结束当前波次"""
	if not NetworkManager.is_host:
		return
	wave_active = false
	ready_players.clear()
	rpc("_rpc_wave_end", current_wave)

remotesync func _rpc_wave_end(wave_number: int):
	wave_active = false
	emit_signal("wave_ended", wave_number)
	_trigger_game_wave_end(wave_number)

# ---- 玩家就绪检查 ----
func set_player_ready():
	"""客户端调用：我已准备好进入下一波"""
	if NetworkManager.is_host:
		ready_players[NetworkManager.local_player_id] = true
		_check_all_ready()
	else:
		rpc_id(1, "_rpc_player_ready")

master func _rpc_player_ready():
	var sender_id = get_tree().get_rpc_sender_id()
	ready_players[sender_id] = true
	_check_all_ready()

func _check_all_ready():
	if not NetworkManager.is_host:
		return

	var all_ready = true
	for id in NetworkManager.players.keys():
		if not ready_players.get(id, false):
			all_ready = false
			break

	if all_ready and NetworkManager.players.size() > 0:
		emit_signal("all_players_ready")

# ---- 道具掉落同步 ----
func spawn_item(item_type: String, position: Vector2):
	"""主机调用：掉落道具"""
	if not NetworkManager.is_host:
		return
	var net_id = NetworkSync.register_object(null)  # 先预留 ID
	rpc("_rpc_spawn_item", item_type, position.x, position.y, net_id)

remotesync func _rpc_spawn_item(item_type: String, pos_x: float, pos_y: float, net_id: int):
	var pos = Vector2(pos_x, pos_y)
	emit_signal("item_dropped", item_type, pos, net_id)
	_spawn_item_in_world(item_type, pos, net_id)

# ---- 道具拾取同步 ----
func pickup_item(net_id: int):
	"""客户端调用：拾取道具请求"""
	rpc_id(1, "_rpc_request_pickup", net_id, NetworkManager.local_player_id)

master func _rpc_request_pickup(net_id: int, peer_id: int):
	# 主机验证拾取合法性
	if _validate_pickup(net_id, peer_id):
		rpc("_rpc_confirm_pickup", net_id, peer_id)

remotesync func _rpc_confirm_pickup(net_id: int, peer_id: int):
	emit_signal("item_picked_up", net_id, peer_id)
	_remove_item_from_world(net_id)

func _validate_pickup(net_id: int, peer_id: int) -> bool:
	var item = NetworkSync.get_object(net_id)
	if not item or not is_instance_valid(item):
		return false
	# 可以在这里检查距离、拾取范围等
	return true

# ---- 游戏钩子 ----
func _get_wave_enemy_types(wave: int) -> Array:
	# 从游戏数据获取敌人类型列表
	# 实际需要 hook 游戏原有的波次生成逻辑
	var game_data = _get_game_data()
	if game_data and game_data.has_method("get_wave_enemies"):
		return game_data.get_wave_enemies(wave)
	return []

func _trigger_game_wave_start(wave: int, enemy_types: Array, seed: int):
	var game = _get_game_manager()
	if game and game.has_method("start_wave"):
		game.start_wave(wave, enemy_types)

func _trigger_game_wave_end(wave: int):
	var game = _get_game_manager()
	if game and game.has_method("end_wave"):
		game.end_wave()

func _spawn_item_in_world(item_type: String, pos: Vector2, net_id: int):
	var game = _get_game_manager()
	if game and game.has_method("spawn_item"):
		var item = game.spawn_item(item_type, pos)
		if item:
			item.set_meta("net_id", net_id)
			NetworkSync.register_object(item)

func _remove_item_from_world(net_id: int):
	var item = NetworkSync.get_object(net_id)
	if item and is_instance_valid(item):
		item.queue_free()
	NetworkSync.unregister_object(net_id)

func _get_game_data():
	for node in get_tree().get_nodes_in_group("game_data"):
		return node
	return null

func _get_game_manager():
	for node in get_tree().get_nodes_in_group("game_manager"):
		return node
	return null
