class_name Volume
extends RefCounted
## 语音、音效两条音频总线和 5 档音量。0 档静音，1–4 档对应 25%–100%。档位存在 SaveStore。

const VOICE_BUS := &"Voice"
const SFX_BUS := &"Sfx"
const VOICE_KEY := "voice_volume"
const SFX_KEY := "sfx_volume"
const STEPS := 5
const DEFAULT_STEP := STEPS - 1
const KEYS: Dictionary[StringName, String] = {VOICE_BUS: VOICE_KEY, SFX_BUS: SFX_KEY}


## 没有的总线就加上，挂在 Master 下。可以重复调用。
static func ensure_buses() -> void:
	for bus: StringName in KEYS:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			var index := AudioServer.bus_count - 1
			AudioServer.set_bus_name(index, bus)
			AudioServer.set_bus_send(index, &"Master")


static func step(bus: StringName) -> int:
	return clampi(int(SaveStore.get_setting(KEYS[bus], DEFAULT_STEP)), 0, STEPS - 1)


static func set_step(bus: StringName, value: int) -> void:
	SaveStore.set_setting(KEYS[bus], clampi(value, 0, STEPS - 1))
	apply(bus)


static func apply(bus: StringName) -> void:
	ensure_buses()
	var index := AudioServer.get_bus_index(bus)
	var level := step(bus)
	AudioServer.set_bus_mute(index, level == 0)
	AudioServer.set_bus_volume_db(index, linear_to_db(float(maxi(level, 1)) / float(STEPS - 1)))


static func apply_saved() -> void:
	for bus: StringName in KEYS:
		apply(bus)
