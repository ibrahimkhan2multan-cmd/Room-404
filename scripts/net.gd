# Local Wi-Fi co-op. ENet carries the game; small UDP broadcasts help phones find the host.
class_name Net
extends Node

const PORT := 42403
const BEACON_PORT := 42404   # phones looking for a game listen here
const PROBE_PORT := 42405    # the host listens here and answers
const MAX_PLAYERS := 4

signal found(ip: String, label: String)

var main: Node
var _beacon: PacketPeerUDP
var _answer: PacketPeerUDP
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
	_answer = PacketPeerUDP.new()
	if _answer.bind(PROBE_PORT) != OK:
		_answer = null
	_timer = 0.0
	return OK

func join(ip: String) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(ip, PORT)
	if err == OK:
		multiplayer.multiplayer_peer = peer
	return err

func search() -> bool:
	stop_search()
	_listener = PacketPeerUDP.new()
	if _listener.bind(BEACON_PORT) != OK:
		_listener = null
		return false
	_listener.set_broadcast_enabled(true)
	_timer = 0.0
	return true

func stop_search() -> void:
	if _listener:
		_listener.close()
		_listener = null

func close() -> void:
	stop_search()
	for socket in [_beacon, _answer]:
		if socket:
			socket.close()
	_beacon = null
	_answer = null
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

static func local_ips() -> PackedStringArray:
	var out := PackedStringArray()
	for ip in IP.get_local_addresses():
		var p := ip.split(".")
		if p.size() != 4:
			continue
		var second := p[1].to_int()
		if ip.begins_with("192.168.") or ip.begins_with("10.") or (p[0] == "172" and second >= 16 and second <= 31):
			out.append(ip)
	return out

# some hotspots drop 255.255.255.255 but pass the subnet's own broadcast address
static func broadcast_addresses() -> PackedStringArray:
	var out := PackedStringArray(["255.255.255.255"])
	for ip in local_ips():
		var p := ip.split(".")
		var address := "%s.%s.%s.255" % [p[0], p[1], p[2]]
		if not out.has(address):
			out.append(address)
	return out

func _shout(socket: PacketPeerUDP, text: String, port: int) -> void:
	for address in broadcast_addresses():
		socket.set_dest_address(address, port)
		socket.put_packet(text.to_utf8_buffer())

func _process(delta: float) -> void:
	_timer -= delta
	var tick := _timer <= 0.0
	if tick:
		_timer = 1.0
	if _beacon and tick:
		_shout(_beacon, "ROOM404", BEACON_PORT)
	if _answer:
		while _answer.get_available_packet_count() > 0:
			if _answer.get_packet().get_string_from_utf8() == "ROOM404?":
				_answer.set_dest_address(_answer.get_packet_ip(), _answer.get_packet_port())
				_answer.put_packet("ROOM404".to_utf8_buffer())
	if _listener:
		if tick:
			_shout(_listener, "ROOM404?", PROBE_PORT)
		while _listener and _listener.get_available_packet_count() > 0:
			if _listener.get_packet().get_string_from_utf8() == "ROOM404":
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
		main.on_noise_request(multiplayer.get_remote_sender_id(), pos, radius)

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
