shader_type spatial;
render_mode cull_disabled;
// Tenement facades: optional brick texture plus procedural windows, storefronts and lintels.
// The extruded OSM buildings have no UVs, so everything is in world space. Each building's
// vertex colour is unique, so it also seeds per-building variation (bay width, window shape).

uniform sampler2D brick_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick_nrm : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool has_brick = false;
uniform bool has_brick_nrm = false;
uniform float brick_tile = 1.6;      // metres per texture repeat
uniform float floor_h = 3.3;
uniform float night = 0.0;  // 0 by day, 1 at night (day_night.gd): lights some upper windows

varying vec3 wpos;
varying vec3 wnrm;
varying vec3 vcol;

// Hash without sin(): the sin() version loses precision on GPUs and turns tiny
// interpolation wobble into per-pixel noise (the "TV static" on facades).
float hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
vec3 to_lin(vec3 c) { return pow(c, vec3(2.2)); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vcol = COLOR.rgb;
}

void fragment() {
	vec3 base = to_lin(vcol);
	if (abs(wnrm.y) > 0.6) {
		// Flat tar roofs.
		ALBEDO = base * 0.3 + vec3(0.03);
		ROUGHNESS = 0.95;
	} else {
		// Quantise the per-building colour so interpolation noise can't change the seed.
		vec3 q = floor(vcol * 255.0 + 0.5);
		float seed = hash(vec2(q.r + q.b * 3.7, q.g + q.b * 1.3));
		float seed2 = hash(vec2(seed, 4.2));
		float bay_w = mix(2.2, 3.2, seed);
		float win_w = mix(0.38, 0.5, seed2);      // window width as a fraction of the bay
		float win_top = mix(0.78, 0.86, seed);
		vec3 trim = mix(vec3(0.62, 0.59, 0.54), vec3(0.32, 0.3, 0.28), step(0.6, seed2));

		vec2 n2 = normalize(wnrm.xz);
		vec2 t = vec2(-n2.y, n2.x);
		float u = dot(wpos.xz, t);
		float v = wpos.y;
		vec2 buv = vec2(u, -v) / brick_tile;

		vec3 wall = base;
		if (has_brick) {
			vec3 b = texture(brick_tex, buv).rgb;
			float lum = dot(b, vec3(0.299, 0.587, 0.114));
			// Mostly the real brick colour, tinted toward this building's paint.
			vec3 tint = mix(vec3(1.0), base / max(max(base.r, max(base.g, base.b)), 0.01), 0.25);
			// Keep the texture's own contrast: deepen mortar/shadow, lift the brick faces.
			vec3 bc = pow(b, vec3(1.15)) * 1.15;
			wall = mix(bc * tint, base * (0.5 + 1.2 * lum), 0.12);
		}
		float fl = floor(v / floor_h);
		float fy = fract(v / floor_h);
		float bay = floor(u / bay_w);
		float fx = fract(u / bay_w);
		vec3 col = wall;
		float rough = 0.85;
		float metal = 0.0;
		bool brick = true;
		bool glass = false;
		vec3 glow = vec3(0.0);
		float r = hash(vec2(bay, fl) + seed * 17.0);
		float x0 = 0.5 - win_w * 0.5;
		float x1 = 0.5 + win_w * 0.5;
		if (fl < 0.5 && v > 0.0) {
			// Ground floor storefront: glass, a dark sign band, a kick plate.
			float sx = fract(u / 6.0);
			bool pier = sx < 0.06;
			if (!pier && fy > 0.1 && fy < 0.72) {
				float shutter = step(0.72, hash(vec2(floor(u / 6.0), seed)));
				if (shutter > 0.5) {
					col = vec3(0.32, 0.33, 0.33) * (0.85 + 0.15 * step(0.5, fract(v * 6.0)));
					rough = 0.6;
					metal = 0.5;
				} else if (fy < 0.125 || fy > 0.695 || fract(u / 6.0) < 0.075 || fract(u / 6.0) > 0.985) {
					// Dark recess / frame between the glass and the masonry.
					col = vec3(0.012);
					rough = 0.6;
				} else {
					// Plain dark shop glass; a few lit interiors.
					col = vec3(0.02, 0.022, 0.026);
					rough = 0.18;
					metal = 0.0;
					glass = true;
					// Lit or dark per whole shopfront, so each room reads as one space.
					if (hash(vec2(floor(u / 6.0), seed + 9.0)) > 0.4) {
						// Open, lit shop seen through the glass: dark room, a bright ceiling
						// light strip, shelves stocked with coloured goods, a counter in front.
						vec3 room = vec3(0.07, 0.055, 0.04);
						float lamp = smoothstep(0.6, 0.64, fy) * (1.0 - smoothstep(0.66, 0.69, fy));
						float shelfy = fract((fy - 0.18) / 0.14);
						float shelf = step(shelfy, 0.12) * step(0.18, fy) * step(fy, 0.6);
						// Goods: narrow packages of varied height standing on each shelf,
						// muted colours with gaps between them, not a flat colour grid.
						// Each shop gets its own stock: item width, height range and palette.
						float shop = hash(vec2(floor(u / 6.0), seed + 21.0));
						float cols = mix(7.0, 20.0, shop);
						vec2 cell = vec2(floor(u * cols), floor((fy - 0.18) / 0.14));
						float gh = hash(cell + seed * 5.0);
						float gw = fract(u * cols);
						float top = mix(0.35, 0.55, fract(shop * 7.0)) + 0.35 * hash(cell + seed * 11.0);
						vec3 goods = 0.5 + 0.5 * cos(6.2831 * (shop + 0.35 * gh + vec3(0.0, 0.33, 0.67)));
						goods *= 0.75 + 0.25 * step(0.5, fract(shelfy * 3.0 + gh));
						float item = step(0.22, gh) * step(0.12, gw) * step(gw, 0.88)
							* step(0.14, shelfy) * step(shelfy, top) * step(fy, 0.6) * step(0.18, fy);
						float counter = step(fy, 0.22) * step(0.125, fy);
						col = room;
						col = mix(col, mix(vec3(0.3), goods, 0.45) * 0.3, item);
						col = mix(col, vec3(0.25, 0.18, 0.1), shelf);
						col = mix(col, vec3(0.16, 0.11, 0.07), counter);
						vec3 light = vec3(1.0, 0.88, 0.65);
						col = mix(col, light, lamp);
						// Depth: the side walls of the room fall off into shadow at the
						// edges of the pane, and the light pools in the middle.
						float lx = clamp((fract(u / 6.0) - 0.075) / 0.91, 0.0, 1.0);
						float ly = clamp((fy - 0.125) / 0.57, 0.0, 1.0);
						float inner = smoothstep(0.0, 0.16, lx) * smoothstep(0.0, 0.16, 1.0 - lx);
						float pool = 1.0 - 0.55 * pow(abs(lx - 0.5) * 2.0, 2.0);
						vec3 side = room * (0.35 + 0.65 * ly);
						col = mix(side, col, inner) * pool;
						col *= mix(0.55, 1.0, smoothstep(0.0, 0.25, ly));  // floor in shade
						glow = col * (0.7 + 1.5 * lamp) * (0.35 + 0.65 * inner);
					}
				}
				brick = false;
			} else if (!pier && fy >= 0.75 && fy < 0.95) {
				// Painted sign band, one colour per shopfront, weathered by the brick texture.
				float sh = hash(vec2(floor(u / 6.0), seed + 3.0));
				vec3 paint = sh < 0.2 ? vec3(0.02, 0.22, 0.08) : sh < 0.4 ? vec3(0.45, 0.03, 0.02)
					: sh < 0.6 ? vec3(0.02, 0.06, 0.3) : sh < 0.8 ? vec3(0.55, 0.32, 0.02) : vec3(0.02, 0.02, 0.02);
				float grime = has_brick ? dot(texture(brick_tex, buv * 0.5).rgb, vec3(0.333)) : 0.5;
				col = paint * (0.75 + 0.5 * grime);
				// Cream trim lines top and bottom, and a darker drip under the cornice.
				float edge = step(fy, 0.765) + step(0.935, fy);
				col = mix(col, vec3(0.62, 0.58, 0.48), clamp(edge, 0.0, 1.0));
				// Shop names are real Label3D text placed by main.gd on street-facing fronts.
				rough = 0.45;
				brick = false;
			} else if (fy <= 0.1) {
				// Kick plate: dark stone with the brick's texture as grain.
				float grain = has_brick ? dot(texture(brick_tex, buv * 2.3).rgb, vec3(0.333)) : 0.5;
				col = vec3(0.07, 0.068, 0.065) * (0.6 + 0.8 * grain);
				rough = 0.7;
				brick = false;
			}
		} else {
			bool win = fx > x0 && fx < x1 && fy > 0.28 && fy < win_top;
			bool lintel = fx > x0 - 0.04 && fx < x1 + 0.04 && fy >= win_top && fy < win_top + 0.06;
			bool sill = fx > x0 - 0.02 && fx < x1 + 0.02 && fy > 0.24 && fy <= 0.28;
			if (win) {
				float fw = 0.02;
				float frame = step(fx, x0 + fw) + step(x1 - fw, fx) + step(fy, 0.30) + step(win_top - 0.02, fy)
					+ (1.0 - step(0.012, abs(fy - (0.28 + win_top) * 0.5)));
				if (frame > 0.0) {
					col = vec3(0.6, 0.58, 0.55);
					rough = 0.5;
				} else if (r > 0.78) {
					// Blinds or curtains drawn: varied, darker, with folds.
					float c = hash(vec2(bay * 3.1, fl + seed));
					vec3 cur = c < 0.3 ? vec3(0.3, 0.26, 0.2) : c < 0.55 ? vec3(0.28, 0.08, 0.07)
						: c < 0.8 ? vec3(0.12, 0.16, 0.2) : vec3(0.36, 0.33, 0.28);
					float fold = 0.8 + 0.2 * sin(fx * 90.0);
					col = cur * fold;
					rough = 0.8;
				} else {
					// Dark glass that picks up the sky.
					col = vec3(0.02, 0.025, 0.03) + vec3(0.02, 0.025, 0.035) * r;
					rough = 0.18;
					metal = 0.0;
					glass = true;
					// After dark about a third of the flats have their lights on.
					if (night > 0.0 && hash(vec2(bay * 5.7, fl + seed + 11.0)) < 0.35) {
						float warm = hash(vec2(bay * 1.3, fl * 2.1 + seed));
						glow = mix(vec3(1.0, 0.7, 0.38), vec3(0.95, 0.86, 0.66), warm) * 0.85 * night;
						col = mix(col, vec3(0.3, 0.22, 0.12), night);
					}
				}
				brick = false;
			} else if (lintel || sill) {
				col = trim;
				brick = false;
			}
		}
		// Fire escapes on about half the walk-ups: a two-bay strip of black iron
		// platforms, railings and a ladder on every upper floor.
		if (fl > 0.5 && seed2 > 0.45) {
			float strip_w = bay_w * 2.0;
			float sidx = floor(u / strip_w);
			float sx = fract(u / strip_w);
			if (mod(sidx, 4.0) == 1.0 && sx > 0.04 && sx < 0.96) {
				float plat = step(0.16, fy) * step(fy, 0.2);
				float rail_top = step(0.47, fy) * step(fy, 0.49);
				float bars = step(0.16, fy) * step(fy, 0.49) * step(fract(sx * strip_w / 0.14), 0.16);
				float posts = step(0.16, fy) * step(fy, 0.49) * (step(sx, 0.06) + step(0.94, sx));
				float lad_x = 0.8 + 0.12 * fy;
				float ladder = step(abs(sx - lad_x), 0.012) + step(abs(sx - lad_x - 0.06), 0.012);
				ladder += step(abs(sx - lad_x - 0.03), 0.04) * step(fract(fy * 14.0), 0.18);
				float iron = clamp(plat + rail_top + bars + posts + ladder * step(0.2, fy), 0.0, 1.0);
				if (iron > 0.0) {
					col = vec3(0.025, 0.025, 0.028);
					rough = 0.55;
					metal = 0.3;
					glass = false;
					brick = false;
				}
			}
		}
		// Bump the brick in world space ourselves: these meshes have no UVs or tangents,
		// so the built-in NORMAL_MAP path produces garbage (the white static on glass).
		vec3 n_ws = wnrm;
		if (brick && has_brick_nrm) {
			vec2 nm = texture(brick_nrm, buv).rg * 2.0 - 1.0;
			vec3 t3 = vec3(t.x, 0.0, t.y);
			n_ws = normalize(wnrm + (t3 * nm.x - vec3(0.0, 1.0, 0.0) * nm.y) * 0.6);
		}
		NORMAL = normalize((VIEW_MATRIX * vec4(n_ws, 0.0)).xyz);
		if (glass) {
			// Cheap sky tint at grazing angles instead of mirror reflections.
			float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
			col += vec3(0.05, 0.065, 0.085) * fres;
			SPECULAR = 0.35;
		}
		ALBEDO = col;
		EMISSION = glow;
		ROUGHNESS = rough;
		METALLIC = metal;
	}
}
