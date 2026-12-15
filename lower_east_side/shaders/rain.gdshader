shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Rain streaks (weather.gd): thin quads that stay upright and turn to face the camera,
// added on top of the scene, so they read as light catching the drops.

uniform float opacity = 0.3;
uniform float light = 1.0;  // dimmer at night
uniform vec3 tint : source_color = vec3(0.78, 0.82, 0.9);

void vertex() {
	// Upright billboard about the particle's own position.
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 fwd = normalize(cross(right, vec3(0.0, 1.0, 0.0)));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(fwd, 0.0), MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float across = 1.0 - abs(UV.x - 0.5) * 2.0;
	float along = smoothstep(0.0, 0.7, UV.y) * smoothstep(0.0, 0.08, 1.0 - UV.y);  // bright head below, fading tail above
	ALBEDO = tint * light;
	ALPHA = clamp(opacity * across * along, 0.0, 1.0);
}
