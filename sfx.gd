extends Node

const RATE := 22050

var sounds := {}
var players: Array[AudioStreamPlayer] = []
var power_player := AudioStreamPlayer.new()
var power_on := false
var power_music_tween: Tween
var music_base_db := -10.0


func _ready() -> void:
	for player_index in 12:
		var audio_player := AudioStreamPlayer.new()
		add_child(audio_player)
		players.append(audio_player)
	music_base_db = Global.music.volume_db
	build_sounds()
	power_player.stream = sounds["power_loop"]
	power_player.volume_db = -80.0
	add_child(power_player)


func play(sound_name: String, pitch := 1.0, volume_db := 0.0) -> void:
	if not sounds.has(sound_name):
		return
	var chosen_player: AudioStreamPlayer = players[0]
	for candidate_player in players:
		if not candidate_player.playing:
			chosen_player = candidate_player
			break
	chosen_player.stream = sounds[sound_name]
	chosen_player.pitch_scale = pitch
	chosen_player.volume_db = volume_db
	chosen_player.play()


func set_power_music(turn_on: bool) -> void:
	if turn_on == power_on:
		return
	power_on = turn_on
	if power_music_tween:
		power_music_tween.kill()
	power_music_tween = create_tween().set_parallel(true)
	if turn_on:
		power_player.volume_db = -80.0
		power_player.play()
		power_music_tween.tween_property(power_player, "volume_db", -12.0, 0.3)
		power_music_tween.tween_property(Global.music, "volume_db", -24.0, 0.3)
	else:
		power_music_tween.tween_property(power_player, "volume_db", -80.0, 0.6)
		power_music_tween.tween_property(Global.music, "volume_db", music_base_db, 0.6)
		power_music_tween.chain().tween_callback(power_player.stop)


func reset_power() -> void:
	power_on = false
	if power_music_tween:
		power_music_tween.kill()
	power_player.stop()
	power_player.volume_db = -80.0
	Global.music.volume_db = music_base_db


func build_sounds() -> void:
	sounds["swish"] = make_wav_stream(normalize_peak(make_noise(0.45, 1.5, 0.35, 0.15), 0.6))
	sounds["rim"] = make_wav_stream(layer_sounds([
		[make_tone(780.0, 740.0, 0.5, 0, 3.0), 0.0],
		[make_tone(1250.0, 1200.0, 0.35, 0, 4.0), 0.0],
		[normalize_peak(make_noise(0.03, 1.0, 0.8), 0.5), 0.0]]))
	sounds["bounce"] = make_wav_stream(make_tone(160.0, 70.0, 0.18, 0, 2.5, 0.9))
	sounds["dribble"] = make_wav_stream(layer_sounds([
		[make_tone(120.0, 60.0, 0.1, 0, 2.0, 0.8), 0.0],
		[normalize_peak(make_noise(0.03, 2.0, 0.5), 0.2), 0.0]]))
	sounds["step"] = make_wav_stream(normalize_peak(make_noise(0.05, 2.0, 0.2), 0.25))
	sounds["jump"] = make_wav_stream(make_tone(220.0, 520.0, 0.14, 3, 1.5, 0.5))
	sounds["land"] = make_wav_stream(layer_sounds([
		[make_tone(110.0, 50.0, 0.14, 0, 2.0, 0.7), 0.0],
		[normalize_peak(make_noise(0.06, 2.0, 0.3), 0.3), 0.0]]))
	sounds["shoot"] = make_wav_stream(normalize_peak(make_noise(0.25, 1.2, 0.12, 0.3), 0.4))
	sounds["spin"] = make_wav_stream(normalize_peak(make_noise(0.35, 1.0, 0.1, 0.5), 0.45))
	sounds["steal"] = make_wav_stream(make_tone(900.0, 300.0, 0.12, 1, 1.5, 0.3))
	sounds["whiff"] = make_wav_stream(normalize_peak(make_noise(0.18, 1.5, 0.1, 0.4), 0.3))
	sounds["block"] = make_wav_stream(layer_sounds([
		[normalize_peak(make_noise(0.1, 3.0, 0.7), 0.9), 0.0],
		[make_tone(300.0, 100.0, 0.15, 0, 3.0, 0.8), 0.0]]))
	sounds["punch"] = make_wav_stream(layer_sounds([
		[make_tone(90.0, 35.0, 0.35, 0, 2.0, 1.0), 0.0],
		[normalize_peak(make_noise(0.2, 3.0, 0.5), 0.8), 0.0]]))
	sounds["ankle"] = make_wav_stream(make_tone(1400.0, 200.0, 0.5, 0, 1.0, 0.5))
	sounds["snap"] = make_wav_stream(layer_sounds([
		[make_tone(1500.0, 400.0, 0.07, 1, 2.0, 0.35), 0.0],
		[make_tone(300.0, 700.0, 0.12, 0, 3.0, 0.4), 0.03]]))
	sounds["click"] = make_wav_stream(make_tone(700.0, 500.0, 0.05, 1, 2.0, 0.3))
	sounds["ding"] = make_wav_stream(layer_sounds([
		[make_tone(660.0, 660.0, 0.3, 0, 2.0, 0.4), 0.0],
		[make_tone(990.0, 990.0, 0.3, 0, 2.0, 0.4), 0.08]]))
	sounds["cheer"] = make_wav_stream(normalize_peak(make_noise(1.4, 1.0, 0.08, 0.25), 0.5))
	sounds["cheer_big"] = make_wav_stream(normalize_peak(make_noise(2.0, 0.8, 0.08, 0.2), 0.6))
	sounds["powerup"] = make_wav_stream(layer_sounds(make_arpeggio([392.0, 494.0, 587.0, 784.0, 988.0, 1175.0], 0.07, 1, 0.35)))
	sounds["win"] = make_wav_stream(layer_sounds(make_arpeggio([523.0, 659.0, 784.0, 1047.0, 784.0, 1047.0], 0.13, 1, 0.35)))
	sounds["power_loop"] = make_wav_stream(layer_sounds(power_loop_parts()), true)

	sounds["ready"] = make_wav_stream(layer_sounds(make_arpeggio([784.0, 1175.0], 0.07, 0, 0.3)))
	sounds["honk"] = make_wav_stream(layer_sounds([
		[make_tone(310.0, 270.0, 0.12, 1, 1.0, 0.35), 0.0],
		[make_tone(310.0, 220.0, 0.22, 1, 1.0, 0.35), 0.15]]))
	sounds["whistle"] = make_wav_stream(make_tone(1700.0, 420.0, 0.7, 0, 1.0, 0.3))
	sounds["thud"] = make_wav_stream(layer_sounds([
		[make_tone(85.0, 30.0, 0.45, 0, 1.5, 1.0), 0.0],
		[normalize_peak(make_noise(0.18, 3.0, 0.35), 0.7), 0.0]]))
	sounds["warp"] = make_wav_stream(layer_sounds([
		[make_tone(250.0, 1100.0, 0.2, 1, 1.0, 0.3), 0.0],
		[make_tone(1100.0, 450.0, 0.16, 1, 1.5, 0.25), 0.2]]))
	sounds["grow"] = make_wav_stream(layer_sounds([
		[make_tone(70.0, 190.0, 0.5, 2, 1.0, 0.6), 0.0],
		[normalize_peak(make_noise(0.45, 1.5, 0.1, 0.4), 0.35), 0.0]]))
	sounds["splash"] = make_wav_stream(normalize_peak(make_noise(0.8, 1.2, 0.18, 0.2), 0.55))
	sounds["bloop"] = make_wav_stream(make_tone(300.0, 700.0, 0.09, 0, 2.0, 0.35))
	sounds["laser"] = make_wav_stream(layer_sounds([
	[make_tone(1500.0, 140.0, 0.55, 1, 1.0, 0.45), 0.0],
	[make_tone(90.0, 40.0, 0.5, 0, 1.5, 0.9), 0.0],
	[normalize_peak(make_noise(0.45, 1.5, 0.2), 0.5), 0.0]]))
	sounds["charge_up"] = make_wav_stream(make_tone(90.0, 900.0, 1.0, 2, 0.5, 0.3))
	sounds["stretch"] = make_wav_stream(layer_sounds([
		[make_tone(200.0, 1200.0, 0.14, 1, 1.0, 0.35), 0.0],
		[normalize_peak(make_noise(0.14, 2.0, 0.2), 0.4), 0.0]]))
	sounds["timestop"] = make_wav_stream(layer_sounds([
		[make_tone(80.0, 40.0, 1.0, 0, 1.5, 1.0), 0.0],
		[make_tone(1600.0, 120.0, 0.55, 2, 1.0, 0.3), 0.0],
		[normalize_peak(make_noise(0.35, 2.0, 0.4), 0.5), 0.0],
		[make_tone(60.0, 60.0, 0.5, 1, 1.0, 0.2), 0.15]]))
	sounds["timeresume"] = make_wav_stream(layer_sounds([
		[make_tone(120.0, 1500.0, 0.4, 2, 0.8, 0.35), 0.0],
		[normalize_peak(make_noise(0.3, 1.5, 0.2, 0.5), 0.4), 0.0],
		[make_tone(660.0, 660.0, 0.25, 0, 2.0, 0.4), 0.35]]))
	sounds["tick"] = make_wav_stream(make_tone(1900.0, 1300.0, 0.04, 1, 2.0, 0.4))
	sounds["barrier"] = make_wav_stream(layer_sounds([
		[make_tone(180.0, 520.0, 0.5, 0, 0.8, 0.5), 0.0],
		[make_tone(520.0, 1040.0, 0.4, 3, 1.5, 0.3), 0.1],
		[normalize_peak(make_noise(0.25, 2.0, 0.2, 0.3), 0.3), 0.0]]))
	sounds["barrier_hit"] = make_wav_stream(layer_sounds([
		[make_tone(420.0, 160.0, 0.14, 0, 2.5, 0.6), 0.0],
		[normalize_peak(make_noise(0.06, 3.0, 0.5), 0.35), 0.0]]))
	sounds["nope"] = make_wav_stream(make_tone(260.0, 110.0, 0.16, 1, 1.5, 0.35))


func power_loop_parts() -> Array:
	var note_frequencies := [220.0, 220.0, 330.0, 220.0, 262.0, 220.0, 330.0, 392.0, 330.0, 262.0]
	var note_length := 0.2
	var sound_parts := []
	for note_index in note_frequencies.size():
		var start_time: float = note_index * note_length
		sound_parts.append([make_tone(note_frequencies[note_index], note_frequencies[note_index], note_length, 1, 1.2, 0.3), start_time])
		sound_parts.append([make_tone(note_frequencies[note_index] * 2.01, note_frequencies[note_index] * 2.01, note_length, 2, 1.6, 0.15), start_time])
		if note_index % 2 == 0:
			sound_parts.append([make_tone(120.0, 45.0, 0.15, 0, 2.0, 0.9), start_time])
		else:
			sound_parts.append([normalize_peak(make_noise(0.05, 3.0, 0.6), 0.4), start_time])
	return sound_parts


func make_arpeggio(frequencies: Array, note_length: float, wave_kind: int, volume: float) -> Array:
	var sound_parts := []
	for note_index in frequencies.size():
		sound_parts.append([make_tone(frequencies[note_index], frequencies[note_index], note_length * 1.6, wave_kind, 1.2, volume), note_index * note_length])
	return sound_parts


func make_wav_stream(samples: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var wav_stream := AudioStreamWAV.new()
	wav_stream.format = AudioStreamWAV.FORMAT_16_BITS
	wav_stream.mix_rate = RATE
	wav_stream.stereo = false
	var byte_data := PackedByteArray()
	byte_data.resize(samples.size() * 2)
	for sample_index in samples.size():
		byte_data.encode_s16(sample_index * 2, int(clampf(samples[sample_index], -1.0, 1.0) * 32767.0))
	wav_stream.data = byte_data
	if loop:
		wav_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav_stream.loop_begin = 0
		wav_stream.loop_end = samples.size()
	return wav_stream


func oscillator_sample(wave_kind: int, phase: float) -> float:
	var wave_position := fposmod(phase, 1.0)
	match wave_kind:
		0:
			return sin(wave_position * TAU)
		1:
			return 1.0 if wave_position < 0.5 else -1.0
		2:
			return wave_position * 2.0 - 1.0
		_:
			return 4.0 * absf(wave_position - 0.5) - 1.0


func make_tone(start_frequency: float, end_frequency: float, duration: float, wave_kind := 0, fade_curve := 2.0, volume := 0.8) -> PackedFloat32Array:
	var sample_count := int(duration * RATE)
	var samples_out := PackedFloat32Array()
	samples_out.resize(sample_count)
	var phase := 0.0
	for sample_index in sample_count:
		var progress := float(sample_index) / float(sample_count)
		phase += lerpf(start_frequency, end_frequency, progress) / RATE
		samples_out[sample_index] = oscillator_sample(wave_kind, phase) * pow(1.0 - progress, fade_curve) * volume
	return samples_out


func make_noise(duration: float, fade_curve := 2.0, smoothing := 0.3, attack_fraction := 0.0) -> PackedFloat32Array:
	var sample_count := int(duration * RATE)
	var samples_out := PackedFloat32Array()
	samples_out.resize(sample_count)
	var last_value := 0.0
	for sample_index in sample_count:
		var progress := float(sample_index) / float(sample_count)
		last_value = lerpf(last_value, randf_range(-1.0, 1.0), smoothing)
		var envelope := pow(1.0 - progress, fade_curve)
		if attack_fraction > 0.0:
			envelope *= minf(progress / attack_fraction, 1.0)
		samples_out[sample_index] = last_value * envelope
	return samples_out


func normalize_peak(samples: PackedFloat32Array, target_peak: float) -> PackedFloat32Array:
	var loudest_sample := 0.0001
	for sample_value in samples:
		loudest_sample = maxf(loudest_sample, absf(sample_value))
	var samples_out := PackedFloat32Array()
	samples_out.resize(samples.size())
	for sample_index in samples.size():
		samples_out[sample_index] = samples[sample_index] / loudest_sample * target_peak
	return samples_out


func layer_sounds(parts: Array) -> PackedFloat32Array:
	var total_samples := 0
	for sound_part in parts:
		total_samples = maxi(total_samples, int(sound_part[1] * RATE) + sound_part[0].size())
	var mixed_samples := PackedFloat32Array()
	mixed_samples.resize(total_samples)
	for sound_part in parts:
		var start_offset := int(sound_part[1] * RATE)
		var source_samples: PackedFloat32Array = sound_part[0]
		for sample_index in source_samples.size():
			mixed_samples[start_offset + sample_index] += source_samples[sample_index]
	return mixed_samples
