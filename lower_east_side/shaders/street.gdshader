shader_type spatial;
render_mode cull_disabled;
// Streets and sidewalks. COLOR.r below 0.45 marks asphalt; everything else is concrete sidewalk.
// The ground plane has no vertex colour (white), so it reads as sidewalk.

uniform sampler2D asphalt_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D concrete_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_asphalt = false;
uniform bool has_concrete = false;
uniform bool use_vertex_color = true;
uniform float asphalt_tile = 4.0;
uniform float concrete_tile = 3.0;
uniform float slab = 1.5;   // sidewalk slab size in metres

varying vec3 wpos;
varying float vcol;
varying vec2 ruv;
varying float hw;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vcol = COLOR.r;
	ruv = UV;
	hw = UV2.x;
}

void fragment() {
	bool asphalt = use_vertex_color && vcol < 0.45;
	vec2 p = wpos.xz;
	if (asphalt) {
		vec3 c = vec3(0.13, 0.13, 0.135);
		if (has_asphalt) {
			c = texture(asphalt_tex, p / asphalt_tile).rgb * 0.8;
		}
		if (hw > 4.0) {
			float along = ruv.x;
			float across = ruv.y;
			// Dashed white lane line down the middle, solid lines marking the parking lanes.
			float dash = step(fract(along / 6.0), 0.5);
			float centre = (1.0 - step(0.06, abs(across))) * dash;
			float park = 1.0 - step(0.06, abs(abs(across) - (hw - 2.5)));
			float m = max(centre, park);
			c = mix(c, vec3(0.75, 0.74, 0.7), m * 0.85);
		}
		ALBEDO = c;
		ROUGHNESS = 0.9;
	} else {
		vec3 c = vec3(0.32, 0.31, 0.29);
		if (has_concrete) {
			c = texture(concrete_tex, p / concrete_tile).rgb * 0.6;
		}
		// Slab joints.
		vec2 g = abs(fract(p / slab) - 0.5);
		float joint = 1.0 - step(0.015, 0.5 - max(g.x, g.y));
		c *= 1.0 - 0.35 * joint;
		ALBEDO = c;
		ROUGHNESS = 0.85;
	}
}
