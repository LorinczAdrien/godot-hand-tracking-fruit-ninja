extends Node3D

class_name HandTracking

const PORT: int = 4242

var server: UDPServer
var peer: PacketPeerUDP

var left_hand: Hand
var right_hand: Hand

@export var hand_fire_interval: float = 0.4
@export var hand_max_ammo: int = 10
@export var hand_ammo_per_second: float = 1.0
@export var hand_show_gesture_label: bool = true

func _ready() -> void:
	server = UDPServer.new()
	server.listen(PORT)
	
	left_hand = _create_new_hand()
	right_hand = _create_new_hand()
	left_hand.name = "LeftHand"
	right_hand.name = "RightHand"

func _create_new_hand() -> Hand:
	var hand_instance := Hand.new()
	hand_instance.fire_interval = hand_fire_interval
	hand_instance.max_ammo = hand_max_ammo
	hand_instance.ammo_per_second = hand_ammo_per_second
	hand_instance.show_gesture_label = hand_show_gesture_label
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

	if hands_data["left"] != null:
		left_hand.parse_hand_landmarks_from_data(hands_data["left"])

	if hands_data["right"] != null:
		right_hand.parse_hand_landmarks_from_data(hands_data["right"])
