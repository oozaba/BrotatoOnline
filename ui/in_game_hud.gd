extends Control
# InGameHUD.gd - 游戏内网络信息 HUD
# 显示队友血条、Ping 值、波次信息、网络状态

var ping_timer = 0.0
var ping_interval = 1.0  # 每秒测量一次 ping
var ping_values = {}     # {peer_id: ping_ms}
var ping_start_times = {}

onready var teammate_hp_bars = $TeammateHPBars
onready var ping_display = $PingDisplay
onready var wave_info = $WaveInfo
onready var network_status = $NetworkStatus
onready var chat_mini = $ChatMini

func _ready():
	visible = false
	if NetworkManager:
		NetworkManager.connect("game_started", self, "_on_game_started")
		NetworkManager.connect("game_ended", self, "_on_game_ended")
		NetworkManager.connect("player_list_updated", self, "_on_players_changed")

	if WaveSyncManager:
		WaveSyncManager.connect("wave_starting", self, "_on_wave_starting")
		WaveSyncManager.connect("wave_ended", self, "_on_wave_ended")

func _process(delta: float):
	if not visible:
		return

	_update_teammate_display()
	_update_network_status()

	ping_timer += delta
	if ping_timer >= ping_interval:
		ping_timer = 0.0
		_measure_ping()

func _on_game_started():
	visible = true
	_setup_teammate_bars()

func _on_game_ended():
	visible = false

func _on_players_changed(players: Dictionary):
	_setup_teammate_bars()

func _on_wave_starting(wave: int):
	if wave_info:
		wave_info.text = "波次 %d" % wave

func _on_wave_ended(wave: int):
	if wave_info:
		wave_info.text = "波次 %d - 商店" % wave

# ---- 队友血量显示 ----
func _setup_teammate_bars():
	if not teammate_hp_bars:
		return

	# 清除旧的血条
	for child in teammate_hp_bars.get_children():
		child.queue_free()

	if not NetworkManager:
		return

	for peer_id in NetworkManager.players.keys():
		if peer_id == NetworkManager.local_player_id:
			continue  # 不显示自己的血条

		var bar_container = HBoxContainer.new()
		var name_label = Label.new()
		name_label.text = NetworkManager.players[peer_id].get("name", "P%d" % peer_id)
		name_label.rect_min_size = Vector2(80, 0)

		var hp_bar = ProgressBar.new()
		hp_bar.rect_min_size = Vector2(120, 16)
		hp_bar.max_value = 100
		hp_bar.value = 100
		hp_bar.name = "hp_%d" % peer_id

		bar_container.add_child(name_label)
		bar_container.add_child(hp_bar)
		teammate_hp_bars.add_child(bar_container)

func _update_teammate_display():
	if not teammate_hp_bars:
		return

	for child in teammate_hp_bars.get_children():
		var hp_bar = child.get_node_or_null("hp_%d" % _extract_peer_id(child))
		if hp_bar and NetworkManager:
			var peer_id = _extract_peer_id(child)
			var player_sync = _get_player_sync(peer_id)
			if player_sync:
				hp_bar.value = player_sync.hp
				hp_bar.max_value = player_sync.max_hp

func _extract_peer_id(node: Node) -> int:
	var name = node.get_child(1).name if node.get_child_count() > 1 else ""
	if name.begins_with("hp_"):
		return int(name.trim_prefix("hp_"))
	return 0

func _get_player_sync(peer_id: int):
	for node in get_tree().get_nodes_in_group("player_sync"):
		if node.peer_id == peer_id:
			return node
	return null

# ---- Ping 测量 ----
func _measure_ping():
	if not NetworkManager or not NetworkManager.is_network_game():
		return

	for peer_id in NetworkManager.players.keys():
		if peer_id == NetworkManager.local_player_id:
			continue
		_send_ping(peer_id)

func _send_ping(target_id: int):
	var time_sent = OS.get_ticks_msec()
	ping_start_times[target_id] = time_sent
	rpc_id(target_id, "_rpc_ping_request", time_sent)

remote func _rpc_ping_request(time_sent: int):
	# 收到 ping 请求，立即回复
	var sender_id = get_tree().get_rpc_sender_id()
	rpc_id(sender_id, "_rpc_pong_response", time_sent)

remote func _rpc_pong_response(time_sent: int):
	var now = OS.get_ticks_msec()
	var rtt = now - time_sent
	var sender_id = get_tree().get_rpc_sender_id()
	ping_values[sender_id] = rtt

func _update_network_status():
	if not ping_display:
		return

	var text = "Ping: "
	var local_ping = ping_values.get(0, 0)
	text += "%dms" % local_ping

	for peer_id in ping_values.keys():
		if peer_id != NetworkManager.local_player_id:
			text += " | P%d: %dms" % [peer_id, ping_values[peer_id]]

	ping_display.text = text

	# 网络质量指示
	if network_status:
		var max_ping = 0
		for v in ping_values.values():
			max_ping = max(max_ping, v)

		if max_ping < 50:
			network_status.text = "[良好]"
			network_status.modulate = Color.green
		elif max_ping < 100:
			network_status.text = "[一般]"
			network_status.modulate = Color.yellow
		else:
			network_status.text = "[较差]"
			network_status.modulate = Color.red
