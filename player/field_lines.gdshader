shader_type canvas_item;

// The two half-height textures contain consecutive source instants.
uniform sampler2D previous_field : filter_nearest, repeat_disable;
uniform int current_parity = 0;

void fragment() {
    int line = int(floor(UV.y * 2.0 / TEXTURE_PIXEL_SIZE.y));
    COLOR = (line % 2 == current_parity) ? texture(TEXTURE, UV) : texture(previous_field, UV);
}
