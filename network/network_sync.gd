extends Node
# NetworkSync.gd - 通用网络同步工具
# 提供插值、输入缓冲、确定性随机种子等工具函数

# ---- 插值工具 ----
class Interpolator:
	var target_value
	var current_value
	var last_value
	var interpolation_time = 0.0
	var interpolation_duration = 0.05  # 50ms 插值窗口

	func set_target(new_value):
		last_value = current_value if current_value != null else new_value
		target_value = new_value
		interpolation_time = 0.0

	func update(delta: float):
		interpolation_time += delta
		var t = clamp(interpolation_time / interpolation_duration, 0.0, 1.0)
		if typeof(current_value) == TYPE_VECTOR2:
			current_value = last_value.linear_interpolate(target_value, t)
		elif typeof(current_value) == TYPE_REAL:
			current_value = lerp(last_value, target_value, t)
		else:
			current_value = target_value
		return current_value

	func get_value():
		return current_value if current_value != null else target_value

# ---- 网络时钟 ----
var network_time = 0.0
var tick_count = 0
var tick_delta = 1.0 / 60.0  # 60Hz tick

func _process(delta: float):
	network_time += delta
	while network_time >= tick_delta:
		tick_count += 1
		network_time -= tick_delta

func get_tick() -> int:
	return tick_count

# ---- 确定性随机种子 ----
func seeded_random(seed_value: int) -> RandomNumberGenerator:
	var rng = RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng

# ---- 网络对象注册表 ----
# 管理所有需要在网络上同步的对象
var network_objects = {}  # {net_id: Node}

var next_net_id = 1000

func register_object(node: Node) -> int:
	var net_id = next_net_id
	next_net_id += 1
	network_objects[net_id] = node
	return net_id

func unregister_object(net_id: int):
	network_objects.erase(net_id)

func get_object(net_id: int) -> Node:
	return network_objects.get(net_id, null)

# ---- 带宽统计 ----
var bytes_sent = 0
var bytes_received = 0
var packets_sent = 0
var packets_received = 0

func track_sent(size: int):
	bytes_sent += size
	packets_sent += 1

func track_received(size: int):
	bytes_received += size
	packets_received += 1

func get_bandwidth_stats() -> Dictionary:
	return {
		"bytes_sent": bytes_sent,
		"bytes_received": bytes_received,
		"packets_sent": packets_sent,
		"packets_received": packets_received
	}

# ---- 安全校验 ----
func is_valid_network_id(id: int) -> bool:
	return id > 0 and id <= 1000
