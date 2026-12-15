shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Rain streaks (weather.gd): thin quads that stay upright and turn to face the camera,
// added on top of the scene, so they read as light catching the drops.

uniform float opacity = 0.3;
uniform float light = 1.0;  // dimmer at night
uniform vec3 tint : source_color = vec3(0.78, 0.82, 0.9);
const float NEAR_CLEAR = 1.5;  // metres from the camera with no streaks at all
const float NEAR_FULL = 4.0;  // and where they are fully back

varying float near_fade;
varying float bright;

void vertex() {
	// Upright billboard about the particle's own position.
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
	vec3 fwd = normalize(cross(right, vec3(0.0, 1.0, 0.0)));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(right, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(fwd, 0.0), MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	// Drops right in front of the lens would draw as long bright bars: fade them out.
	near_fade = smoothstep(NEAR_CLEAR, NEAR_FULL, length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz));
	// Each drop catches a little more or less light, and fades in at the top of its fall
	// and out at the bottom, so none pops into or out of the box it falls in.
	float life = INSTANCE_CUSTOM.y;
	bright = (0.55 + 0.45 * fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453))
		* smoothstep(0.0, 0.15, life) * smoothstep(1.0, 0.85, life);
}

void fragment() {
	float across = 1.0 - abs(UV.x - 0.5) * 2.0;
	float along = smoothstep(0.0, 0.7, UV.y) * smoothstep(0.0, 0.08, 1.0 - UV.y);  // bright head below, fading tail above
	ALBEDO = tint * light;
	ALPHA = clamp(opacity * across * along * near_fade * bright, 0.0, 1.0);
}
