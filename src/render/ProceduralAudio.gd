class_name ProceduralAudio
extends Node

const MIX_RATE: float = 22050.0

var _player: AudioStreamPlayer
var _playback: AudioStreamGeneratorPlayback
var _voices: Array[Dictionary] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 9001
	var gen: AudioStreamGenerator = AudioStreamGenerator.new()
	gen.mix_rate = MIX_RATE
	gen.buffer_length = 0.25

	_player = AudioStreamPlayer.new()
	_player.stream = gen
	_player.volume_db = -8.0
	add_child(_player)
	if AudioServer.get_driver_name() != "Dummy":
		_player.play()
		var pb: AudioStreamPlayback = _player.get_stream_playback()
		if pb is AudioStreamGeneratorPlayback:
			_playback = pb


func _exit_tree() -> void:
	_playback = null
	if _player != null:
		_player.stop()
		_player.stream = null


func _process(_delta: float) -> void:
	if _playback == null:
		return
	var frames: int = _playback.get_frames_available()
	if frames <= 0:
		return
	for _i: int in range(frames):
		var sample: float = 0.0
		var idx: int = _voices.size() - 1
		while idx >= 0:
			var v: Dictionary = _voices[idx]
			var elapsed: float = float(v["elapsed"])
			var dur: float = float(v["dur"])
			if elapsed >= dur:
				_voices.remove_at(idx)
				idx -= 1
				continue
			var t: float = elapsed / dur
			var env: float = (1.0 - t) * (1.0 - t)
			var freq: float = lerpf(float(v["f0"]), float(v["f1"]), t)
			var phase: float = float(v["phase"]) + freq / MIX_RATE
			v["phase"] = phase - floorf(phase)
			var wave: float = sin(phase * TAU)
			if String(v["kind"]) == "square":
				wave = 1.0 if wave >= 0.0 else -1.0
			elif String(v["kind"]) == "noise":
				wave = _rng.randf_range(-1.0, 1.0)
			elif String(v["kind"]) == "mix_noise":
				wave = 0.45 * wave + 0.55 * _rng.randf_range(-1.0, 1.0)
			sample += wave * env * float(v["amp"])
			v["elapsed"] = elapsed + (1.0 / MIX_RATE)
			idx -= 1

		sample = clampf(sample, -0.75, 0.75)
		_playback.push_frame(Vector2(sample, sample))


func _add_voice(kind: String, f0: float, f1: float, dur: float, amp: float) -> void:
	if _voices.size() > 16:
		return
	_voices.append({
		"kind": kind,
		"f0": f0,
		"f1": f1,
		"dur": dur,
		"amp": amp,
		"elapsed": 0.0,
		"phase": 0.0,
	})


func play_build_click(is_remove: bool) -> void:
	if is_remove:
		_add_voice("square", 280.0, 140.0, 0.08, 0.22)
		_add_voice("noise", 400.0, 150.0, 0.05, 0.14)
	else:
		_add_voice("square", 220.0, 460.0, 0.06, 0.20)
		_add_voice("sine", 520.0, 620.0, 0.07, 0.18)


func play_steam_hit() -> void:
	_add_voice("sine", 130.0, 42.0, 0.30, 0.50)
	_add_voice("mix_noise", 180.0, 70.0, 0.38, 0.35)


func play_discharge_warning() -> void:
	_add_voice("square", 640.0, 520.0, 0.11, 0.16)


func play_sector_online() -> void:
	_add_voice("sine", 196.0, 196.0, 0.45, 0.28)
	_add_voice("sine", 293.66, 293.66, 0.55, 0.24)
	_add_voice("sine", 392.0, 440.0, 0.65, 0.22)
