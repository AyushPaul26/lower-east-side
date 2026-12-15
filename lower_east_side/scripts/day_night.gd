extends Node
## An 8-minute day over the run: morning light, dusk, night with lit windows and
## fewer eyes on the street, then dawn. Driven by GameState.elapsed, which is
## saved, so a continued run picks up at the same hour.

const CYCLE := 480.0  # seconds of play per day
const DUSK := 0.5  # fractions of the cycle where each phase starts
const NIGHT := 0.625
const DAWN := 0.875
const NIGHT_HEAT := 0.75  # crimes at night add this share of their heat
# Night looks: dim and blue, but still readable.
const NIGHT_SUN := 0.15
const MOON := Color(0.6, 0.7, 1.0)
const NIGHT_AMBIENT := 0.6
const NIGHT_SKY := 0.3
const NIGHT_FOG := Color(0.12, 0.14, 0.22)
const NIGHT_SKY_MAT := 0.12  # the sky material's own brightness, which also lights the street
const NIGHT_EXPOSURE := 0.75
const NIGHT_GLOW := 0.8  # bloom on lamp heads and headlights after dark

const StreetLights := preload("res://scripts/street_lights.gd")
const TrafficCar := preload("res://scripts/traffic_car.gd")
const Signs := preload("res://scripts/signs.gd")

var sun: DirectionalLight3D
var env: Environment
var facade: ShaderMaterial  # the buildings' material, for lit windows
var _sky_mat: Material  # the sky's material, if it has a brightness to turn down
var _sky_prop := ""
var _base := {}
var _dark = null  # null until the first update, then whether it was night

## "day", "dusk", "night" or "dawn" at a moment of play.
static func phase(elapsed: float) -> String:
	var f := fposmod(elapsed, CYCLE) / CYCLE
	if f < DUSK:
		return "day"
	if f < NIGHT:
		return "dusk"
	if f < DAWN:
		return "night"
	return "dawn"

## 0 by day, 1 at night, easing smoothly through dusk and dawn.
static func darkness(elapsed: float) -> float:
	var f := fposmod(elapsed, CYCLE) / CYCLE
	if f < DUSK:
		return 0.0
	if f < NIGHT:
		return smoothstep(0.0, 1.0, (f - DUSK) / (NIGHT - DUSK))
	if f < DAWN:
		return 1.0
	return 1.0 - smoothstep(0.0, 1.0, (f - DAWN) / (1.0 - DAWN))

## Keeps the day look of the lights it will change, to ease back to it.
func setup(sun_light: DirectionalLight3D, environment: Environment, facade_material: ShaderMaterial) -> void:
	sun = sun_light
	env = environment
	facade = facade_material
	_base = {"sun": sun.light_energy, "sun_color": sun.light_color, "ambient": env.ambient_light_energy,
		"sky": env.background_energy_multiplier, "fog": env.fog_light_color, "exposure": env.tonemap_exposure}
	if env.sky and env.sky.sky_material:
		_sky_mat = env.sky.sky_material
		for prop in ["energy_multiplier", "sky_energy_multiplier"]:  # panorama, procedural
			if prop in _sky_mat:
				_sky_prop = prop
				_base["sky_mat"] = _sky_mat.get(prop)
				break

func _process(_delta: float) -> void:
	var d := darkness(GameState.elapsed)
	apply(d)
	var dark := d >= 0.5
	if _dark != null and dark != _dark:
		GameState.toast.emit("Night falls. Fewer eyes on the street: crimes draw less heat." if dark
			else "Morning. The block is waking up.")
	_dark = dark

## Sets the lights, windows and heat for a darkness from 0 (day) to 1 (night).
func apply(d: float) -> void:
	if sun:
		sun.light_energy = lerpf(_base.sun, _base.sun * NIGHT_SUN, d)
		sun.light_color = _base.sun_color.lerp(MOON, d)
	if env:
		env.ambient_light_energy = lerpf(_base.ambient, _base.ambient * NIGHT_AMBIENT, d)
		env.background_energy_multiplier = lerpf(_base.sky, _base.sky * NIGHT_SKY, d)
		env.fog_light_color = _base.fog.lerp(NIGHT_FOG, d)
		env.tonemap_exposure = lerpf(_base.exposure, _base.exposure * NIGHT_EXPOSURE, d)
		# Bloom only after dark, so daytime costs and looks the same as before. A high
		# threshold keeps it to the brightest things: lamp heads and headlights.
		env.glow_enabled = d > 0.01
		env.glow_intensity = NIGHT_GLOW * d
		env.glow_hdr_threshold = 1.4
	if _sky_prop != "":
		_sky_mat.set(_sky_prop, lerpf(_base.sky_mat, _base.sky_mat * NIGHT_SKY_MAT, d))
	if facade:
		facade.set_shader_parameter("night", d)
	StreetLights.glow(d)
	TrafficCar.lights_on(d)
	if is_inside_tree():
		Signs.night(get_tree(), d)
	GameState.heat_scale = lerpf(1.0, NIGHT_HEAT, d)
