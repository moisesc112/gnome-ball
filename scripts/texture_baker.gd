@tool
extends Node

@export var texture: NoiseTexture2D
@export var output_path: String = "res://textures/dirt.png"

@export_tool_button("Bake Texture")
var bake_button = bake_texture


func bake_texture() -> void:
	if texture == null:
		push_warning("No texture assigned.")
		return

	var image := texture.get_image()

	if image == null or image.is_empty():
		await texture.changed
		image = texture.get_image()

	if image == null or image.is_empty():
		push_error("Could not generate texture.")
		return

	var error := image.save_png(output_path)

	if error == OK:
		print("Texture saved to: ", output_path)
	else:
		push_error("Failed to save texture: " + str(error))
