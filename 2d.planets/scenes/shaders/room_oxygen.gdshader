// Desaturates the screen pixels underneath this canvas item.
// oxygen_level 1.0 = full colour, 0.0 = pure greyscale (no oxygen).
shader_type canvas_item;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;
uniform float oxygen_level : hint_range(0.0, 1.0) = 1.0;

void fragment() {
	vec4 screen = texture(SCREEN_TEXTURE, SCREEN_UV);
	float gray  = dot(screen.rgb, vec3(0.299, 0.587, 0.114));
	vec3  desat = mix(vec3(gray), screen.rgb, oxygen_level);
	// Slightly darken vacuum rooms so they feel cold and dead.
	desat *= (0.55 + 0.45 * oxygen_level);
	COLOR = vec4(desat, screen.a);
}
