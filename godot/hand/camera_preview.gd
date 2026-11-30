extends TextureRect

class_name CameraPreview

# Shows the hand tracking preview sent by the Python script (JPEG frames over UDP).
# Space toggles it.

# One above the hand data port (see HandTracking.PORT and hand_detection.py)
const PORT: int = 4243
# Width / height used until the first frame arrives (the frames are 4:3)
const DEFAULT_ASPECT: float = 4.0 / 3.0

# Preview height as a share of the game window's height; the width follows the frame's aspect ratio
@export var screen_height_ratio: float = 0.3
# Distance from the window's left and bottom edges, in pixels
@export var margin: float = 32.0

var _peer := PacketPeerUDP.new()
var _texture: ImageTexture

func _ready() -> void:
	var error := _peer.bind(PORT)
	if error != OK:
		push_warning("Camera preview: could not listen on port %d (error %d)" % [PORT, error])
	get_viewport().size_changed.connect(_update_size)
	_update_size()

# Bottom-left corner, height = screen_height_ratio of the window
func _update_size() -> void:
	var aspect := DEFAULT_ASPECT
	if _texture != null:
		aspect = _texture.get_size().aspect()
	var preview_height := get_viewport().get_visible_rect().size.y * screen_height_ratio
	var preview_width := preview_height * aspect
	offset_left = margin
	offset_right = margin + preview_width
	offset_top = -margin - preview_height
	offset_bottom = -margin

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE:
		visible = not visible

func _process(_delta: float) -> void:
	# Always drain the queue, keeping only the newest frame, so the preview is current when shown
	var jpg := PackedByteArray()
	while _peer.get_available_packet_count() > 0:
		jpg = _peer.get_packet()
	if jpg.is_empty() or not visible:
		return

	var image := Image.new()
	if image.load_jpg_from_buffer(jpg) != OK:
		return
	if _texture == null or _texture.get_size() != Vector2(image.get_size()):
		_texture = ImageTexture.create_from_image(image)
		texture = _texture
		_update_size()
	else:
		_texture.update(image)
