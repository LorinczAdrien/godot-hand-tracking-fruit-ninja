extends Node3D

class_name HandTracking

const PORT: int = 4242

var server: UDPServer
var peer: PacketPeerUDP

var left_hand: Hand
var right_hand: Hand

@export var show_left_hand: bool = true
@export var show_right_hand: bool = true

@export var hand_fire_interval: float = 0.4

func _ready() -> void:
	server = UDPServer.new()
	server.listen(PORT)
	
	if show_left_hand:
		left_hand = _create_new_hand()
		
	if show_right_hand:
		right_hand = _create_new_hand()

func _create_new_hand() -> Hand:
	var hand_instance := Hand.new()
	hand_instance.fire_interval = hand_fire_interval
	add_child(hand_instance)
	return hand_instance

func _parse_hands_from_packet(data: PackedByteArray) -> Dictionary:
	var json_string = data.get_string_from_utf8()
	var json = JSON.new()
	
	var error = json.parse(json_string)
	assert(error == OK)
	
	var data_received = json.data
	assert(typeof(data_received) == TYPE_DICTIONARY)
	
	return data_received

func _process(_delta: float) -> void:
	server.poll()
	# A new sender replaces the old one
	if server.is_connection_available():
		peer = server.take_connection()
	if peer == null:
		return

	# Drain the queue and keep only the newest packet
	var data := PackedByteArray()
	while peer.get_available_packet_count() > 0:
		data = peer.get_packet()
	if data.is_empty():
		return

	var hands_data = _parse_hands_from_packet(data)

	if hands_data["left"] != null and show_left_hand:
		left_hand.parse_hand_landmarks_from_data(hands_data["left"])

	if hands_data["right"] != null and show_right_hand:
		right_hand.parse_hand_landmarks_from_data(hands_data["right"])
