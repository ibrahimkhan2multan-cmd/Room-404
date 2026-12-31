# Local Wi-Fi co-op. ENet for the game, a UDP broadcast so phones can find the host.
class_name Net
extends Node

const PORT := 42403
const BEACON_PORT := 42404
const MAX_PLAYERS := 4

signal found(ip: String, label: String)

var main: Node
var _beacon: PacketPeerUDP
var _listener: PacketPeerUDP
var _timer := 0.0

func host() -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(PORT, MAX_PLAYERS - 1)
	if err != OK:
		return err
	multiplayer.multiplayer_peer = peer
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_beacon.set_dest_address("255.255.255.255", BEACON_PORT)
	return OK

func join(ip: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err == OK:
		multiplayer.multiplayer_peer = peer
	return err

func search() -> bool:
	_listener = PacketPeerUDP.new()
	return _listener.bind(BEACON_PORT) == OK

func stop_search() -> void:
	if _listener:
		_listener.close()
		_listener = null

func close() -> void:
	stop_search()
	if _beacon:
		_beacon.close()
		_beacon = null
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

static func local_ips() -> PackedStringArray:
	var out := PackedStringArray()
	for ip in IP.get_local_addresses():
		if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172."):
			out.append(ip)
	return out

func _process(delta: float) -> void:
	if _beacon:
		_timer -= delta
		if _timer <= 0.0:
			_timer = 1.0
			_beacon.put_packet("ROOM404".to_utf8_buffer())
	if _listener:
		while _listener.get_available_packet_count() > 0:
			var msg := _listener.get_packet().get_string_from_utf8()
			if msg == "ROOM404":
				found.emit(_listener.get_packet_ip(), "ROOM 404 host")

# client -> host
@rpc("any_peer", "call_remote", "reliable")
func hello() -> void:
	if multiplayer.is_server():
		main.on_hello(multiplayer.get_remote_sender_id())

@rpc("any_peer", "call_remote", "unreliable_ordered")
func player_info(info: Dictionary) -> void:
	if multiplayer.is_server():
		main.on_player_info(multiplayer.get_remote_sender_id(), info)

@rpc("any_peer", "call_remote", "reliable")
func request(action: String, arg: String) -> void:
	if multiplayer.is_server():
		main.on_request(multiplayer.get_remote_sender_id(), action, arg)

@rpc("any_peer", "call_remote", "reliable")
func request_noise(pos: Vector3, radius: float) -> void:
	if multiplayer.is_server():
		main.creature.hear(pos, clampf(radius, 0.0, 10.0))

# host -> clients
@rpc("authority", "call_remote", "reliable")
func world(state: Dictionary) -> void:
	main.apply_world(state)

@rpc("authority", "call_remote", "unreliable_ordered")
func snapshot(creature: Array, players: Dictionary) -> void:
	main.apply_snapshot(creature, players)

@rpc("authority", "call_remote", "reliable")
func event(kind: String, data: Dictionary) -> void:
	main.on_event(kind, data)
