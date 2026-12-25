extends RefCounted

# T-032: code-generated audio streams (no external audio files).

# Short looping tune: eight sine notes that fade out, generated in code.
static func make_music() -> AudioStreamWAV:
	var sample_rate := 22050
	var notes := [220.0, 277.18, 329.63, 277.18, 246.94, 293.66, 349.23, 293.66]
	var note_dur := 0.4
	var note_len := int(sample_rate * note_dur)
	var samples := note_len * notes.size()
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var n: int = i / note_len
		var f: float = float(notes[n % notes.size()])
		var t: float = float(i - n * note_len) / float(sample_rate)
		var env: float = 1.0 - min(t / note_dur, 1.0)
		var v := int(sin(t * f * TAU) * 6000.0 * env)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.data = data
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_begin = 0
	stream.loop_end = samples
	return stream

static func make_beep(freq: float = 440.0, duration: float = 0.08) -> AudioStreamWAV:
	var sample_rate := 22050
	var samples := int(sample_rate * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in range(samples):
		var t := float(i) / float(sample_rate)
		var v := int(sin(t * freq * TAU) * 12000.0)
		data[i * 2] = v & 0xFF
		data[i * 2 + 1] = (v >> 8) & 0xFF
	var stream := AudioStreamWAV.new()
	stream.mix_rate = sample_rate
	stream.stereo = false
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.data = data
	return stream
