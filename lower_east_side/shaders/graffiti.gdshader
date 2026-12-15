shader_type spatial;
render_mode cull_back;
// A shop's roll-down gate with the crew's tag on it (scripts/graffiti.gd). The letters
// are capsule strokes in metres from the gate's bottom middle, sent in by the script,
// so the art is all here: no textures. progress sprays them on from left to right;
// before that, a faint chalk outline shows where the piece will go.

uniform vec4 segs[32];      // stroke ends: a.xy, b.xy in metres
uniform float radii[32];    // stroke half-thickness in metres
uniform int seg_count = 0;
uniform vec2 size = vec2(5.46, 2.05);  // the gate, in metres
uniform float progress = 0.0;  // 0 a bare gate, 1 the finished tag
uniform float chalk = 1.0;     // the chalk outline marking a spot that isn't tagged yet
uniform vec3 fill_top : source_color = vec3(1.0, 0.35, 0.7);
uniform vec3 fill_bottom : source_color = vec3(1.0, 0.6, 0.1);
uniform vec3 line_col : source_color = vec3(0.05, 0.03, 0.08);
uniform vec3 shadow_col : source_color = vec3(0.2, 0.05, 0.3);
uniform float line_w = 0.05;
uniform vec2 shadow_off = vec2(0.07, -0.06);

varying vec3 wpos;

float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float seg_d(vec2 p, vec4 s) {
	vec2 pa = p - s.xy;
	vec2 ba = s.zw - s.xy;
	float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
	return length(pa - ba * h);
}

// Signed distance to the letters: below 0 inside the paint.
float field(vec2 p) {
	float d = 1e5;
	for (int i = 0; i < 32; i++) {
		if (i >= seg_count) {
			break;
		}
		d = min(d, seg_d(p, segs[i]) - radii[i]);
	}
	return d;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * size.x, (1.0 - UV.y) * size.y);
	// The gate: ribbed metal, like the facade shader's shutters, a little grimy at the foot.
	vec3 col = vec3(0.32, 0.33, 0.33) * (0.85 + 0.15 * step(0.5, fract(wpos.y * 6.0)));
	col *= mix(0.8, 1.0, smoothstep(0.0, 0.5, p.y));
	float rough = 0.6;
	float metal = 0.5;
	float d = field(p);
	// Sprayed so far: up to a soft front that sweeps left to right.
	float front = -0.5 * size.x - 0.3 + progress * (size.x + 0.6);
	float sprayed = smoothstep(0.06, -0.06, p.x - front) * step(0.001, progress);
	if (sprayed > 0.0 && d < line_w + 0.14) {
		float ds = field(p - shadow_off);
		vec3 paint = col;
		float a = 0.0;
		// Overspray haze round the piece.
		float haze = (1.0 - smoothstep(line_w, line_w + 0.14, d)) * 0.35;
		paint = mix(paint, fill_top, haze);
		a = haze;
		if (ds < line_w) {
			paint = shadow_col;
			a = 1.0;
		}
		if (d < line_w) {
			paint = line_col;
			a = 1.0;
		}
		if (d < 0.0) {
			float g = smoothstep(0.35, 1.75, p.y);
			paint = mix(fill_bottom, fill_top, g);
			// A light line just inside the edge, and a few sparkles: the paint looks rounded.
			paint = mix(paint, vec3(1.0), 0.45 * (1.0 - smoothstep(0.0, 0.012, abs(d + 0.035))));
			paint = mix(paint, vec3(1.0), step(0.985, hash(floor(p * 40.0))) * 0.6);
			a = 1.0;
		}
		col = mix(col, paint, a * sprayed);
		rough = mix(rough, 0.85, a * sprayed);
		metal = mix(metal, 0.0, a * sprayed);
	}
	if (chalk > 0.0) {
		// Chalk: the letters' outline, and a dashed box round the piece.
		float line = 1.0 - smoothstep(0.006, 0.016, abs(d - line_w));
		vec2 q = abs(p - vec2(0.0, size.y * 0.5)) - (size * 0.5 - vec2(0.12));
		float box = (1.0 - smoothstep(0.006, 0.016, abs(max(q.x, q.y)))) * step(0.5, fract((p.x + p.y) * 4.0));
		float grain = 0.6 + 0.4 * hash(floor(p * 90.0));
		col = mix(col, vec3(0.92, 0.92, 0.88), max(line, box) * 0.55 * chalk * grain * (1.0 - sprayed));
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
}
