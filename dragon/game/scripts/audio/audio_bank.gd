class_name AudioBank
## Placeholder sounds synthesised at start-up (a few variants per family), so every material is recognisable by ear
## before the final sound design exists: coins tink, gold rings, ingots clonk, gems tick, wood knocks, ceramic
## clinks and shatters, stone thuds, and the dragon snores, snorts, grumbles, growls and roars.
## Modal synthesis (decaying inharmonic partials) for struck objects, filtered noise for the rest.

const RATE := 22050


static func build() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261211
	var b := {}
	b[&"coin"] = _variants(4, func(): return _modal(rng, rng.randf_range(2500, 3400), [1.0, 2.32, 3.84, 5.3], [1.0, 0.6, 0.4, 0.25], 0.22, 0.4, 0.25))
	b[&"metal"] = _variants(4, func(): return _modal(rng, rng.randf_range(850, 1400), [1.0, 2.76, 5.4, 8.93], [1.0, 0.5, 0.3, 0.15], 0.7, 1.0, 0.2))
	b[&"metal_heavy"] = _variants(3, func(): return _mix(_modal(rng, rng.randf_range(300, 420), [1.0, 2.45, 4.1], [1.0, 0.45, 0.2], 0.22, 0.5, 0.1), _thud(rng, 110.0, 0.09, 0.5), 1.0))
	b[&"gem"] = _variants(3, func(): return _modal(rng, rng.randf_range(4200, 5600), [1.0, 1.52, 2.71], [1.0, 0.5, 0.3], 0.07, 0.16, 0.35))
	b[&"wood"] = _variants(3, func(): return _mix(_modal(rng, rng.randf_range(170, 240), [1.0, 2.3, 3.9], [1.0, 0.4, 0.2], 0.09, 0.32, 0.6), _thud(rng, 90.0, 0.07, 0.6), 1.0))
	b[&"ceramic"] = _variants(3, func(): return _modal(rng, rng.randf_range(700, 980), [1.0, 2.12, 3.31, 4.7], [1.0, 0.5, 0.35, 0.2], 0.12, 0.3, 0.4))
	b[&"stone"] = _variants(3, func(): return _thud(rng, rng.randf_range(80, 120), 0.06, 1.0))
	b[&"thud"] = _variants(2, func(): return _thud(rng, rng.randf_range(55, 75), 0.12, 0.7))
	b[&"coins_heap"] = _variants(3, func(): return _jingle(rng, 5, 0.09, 0.45))
	b[&"shatter"] = _variants(2, func(): return _shatter(rng))
	b[&"scrape_metal"] = _variants(2, func(): return _scrape(rng, 2400.0, 0.3))
	b[&"scrape_wood"] = _variants(2, func(): return _scrape(rng, 420.0, 0.3))
	b[&"scrape_stone"] = _variants(2, func(): return _scrape(rng, 900.0, 0.3))
	b[&"step_stone"] = _variants(4, func(): return _thud(rng, rng.randf_range(90, 140), 0.035, 0.9))
	b[&"step_coins"] = _variants(3, func(): return _mix(_jingle(rng, 4, 0.06, 0.35), _thud(rng, 120.0, 0.03, 0.5), 0.8))
	b[&"step_wood"] = _variants(3, func(): return _thud(rng, rng.randf_range(140, 180), 0.05, 0.8))
	b[&"grab"] = _variants(2, func(): return _squeeze(rng, 0.07))
	b[&"release"] = _variants(2, func(): return _squeeze(rng, 0.05))
	b[&"sell"] = [_wav(_sell(rng))]
	# The padlock springing open (two clacks) and the gate swinging on its old hinges.
	b[&"unlock"] = [_wav(_mix(_modal(rng, 2100.0, [1.0, 2.6, 4.1], [1.0, 0.5, 0.3], 0.05, 0.6, 0.7), _modal(rng, 760.0, [1.0, 2.4, 3.9], [1.0, 0.5, 0.25], 0.3, 0.6, 0.4), 0.8))]
	b[&"gate"] = [_wav(_mix(_scrape(rng, 260.0, 1.6), _modal(rng, 170.0, [1.0, 2.1, 3.3], [1.0, 0.5, 0.3], 0.7, 1.6, 0.1), 0.6))]
	b[&"snore"] = [_wav(_snore(rng), true)]
	b[&"breath"] = [_wav(_breath(rng), true)]
	b[&"snort"] = [_wav(_snort(rng))]
	b[&"grumble"] = _variants(2, func(): return _growl(rng, 0.7, 62.0, 0.5))
	b[&"growl"] = [_wav(_growl(rng, 1.4, 58.0, 0.85))]
	b[&"roar"] = [_wav(_roar(rng))]
	return b


static func _variants(n: int, maker: Callable) -> Array:
	var out := []
	for i in n:
		out.append(_wav(maker.call()))
	return out


static func _wav(s: PackedFloat32Array, loop := false) -> AudioStreamWAV:
	var peak := 0.0001
	for v in s:
		peak = maxf(peak, absf(v))
	var gain := 0.9 / peak
	var bytes := PackedByteArray()
	bytes.resize(s.size() * 2)
	for i in s.size():
		bytes.encode_s16(i * 2, int(clampf(s[i] * gain, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w


static func _buf(seconds: float) -> PackedFloat32Array:
	var s := PackedFloat32Array()
	s.resize(int(seconds * RATE))
	return s


static func _mix(a: PackedFloat32Array, b: PackedFloat32Array, gb: float) -> PackedFloat32Array:
	var n := maxi(a.size(), b.size())
	var o := PackedFloat32Array()
	o.resize(n)
	for i in n:
		o[i] = (a[i] if i < a.size() else 0.0) + (b[i] * gb if i < b.size() else 0.0)
	return o


## Struck object: decaying partials + a short noise click.
static func _modal(rng: RandomNumberGenerator, f0: float, ratios: Array, amps: Array, decay: float, length: float, click: float) -> PackedFloat32Array:
	var s := _buf(length)
	var n := s.size()
	for k in ratios.size():
		var f: float = f0 * ratios[k] * rng.randf_range(0.985, 1.015)
		if f > RATE * 0.45:
			continue
		var d: float = decay / (1.0 + k * 0.7)
		var w := TAU * f / RATE
		var ph := rng.randf() * TAU
		var env: float = amps[k]
		var dec := exp(-1.0 / (d * RATE))
		for i in n:
			s[i] += sin(ph + w * i) * env
			env *= dec
			if env < 0.0005:
				break
	var lp := 0.0
	var cn := int(0.004 * RATE)
	for i in mini(cn, n):
		var x := rng.randf_range(-1.0, 1.0)
		lp += 0.5 * (x - lp)
		s[i] += (x - lp) * click * (1.0 - float(i) / cn)
	# Soft 1 ms attack: no digital click.
	for i in mini(22, n):
		s[i] *= i / 22.0
	return s


## Low thump: lowpassed noise + a falling sine.
static func _thud(rng: RandomNumberGenerator, f: float, decay: float, body: float) -> PackedFloat32Array:
	var s := _buf(decay * 6.0 + 0.02)
	var lp := 0.0
	var lp2 := 0.0
	var a := 1.0 - exp(-TAU * 700.0 / RATE)
	var ph := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var env := exp(-t / decay)
		var x := rng.randf_range(-1.0, 1.0)
		lp += a * (x - lp)
		lp2 += a * (lp - lp2)
		ph += TAU * f * (1.0 + 0.6 * env) / RATE
		s[i] = (lp2 * 1.6 + sin(ph) * body) * env * minf(1.0, i / 30.0)
	return s


## Several coin tinks scattered in time.
static func _jingle(rng: RandomNumberGenerator, count: int, spread: float, length: float) -> PackedFloat32Array:
	var s := _buf(length)
	for c in count:
		var tink := _modal(rng, rng.randf_range(2600, 4200), [1.0, 2.32, 3.84], [1.0, 0.5, 0.3], 0.08, 0.15, 0.2)
		var off := int(rng.randf_range(0.0, spread) * RATE)
		var g := rng.randf_range(0.4, 1.0)
		for i in tink.size():
			if off + i < s.size():
				s[off + i] += tink[i] * g
	return s


static func _shatter(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var s := _buf(0.75)
	var hp := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		hp += 0.25 * (x - hp)
		s[i] = (x - hp) * exp(-t / 0.07) * 1.4
	for c in 9:
		var tink := _modal(rng, rng.randf_range(1500, 4200), [1.0, 2.1, 3.3], [1.0, 0.5, 0.3], 0.05, 0.12, 0.5)
		var off := int(rng.randf_range(0.0, 0.5) * RATE)
		var g := rng.randf_range(0.2, 0.7) * (1.0 - off / float(s.size()))
		for i in tink.size():
			if off + i < s.size():
				s[off + i] += tink[i] * g
	return s


## Grainy friction noise around a centre frequency.
static func _scrape(rng: RandomNumberGenerator, fc: float, length: float) -> PackedFloat32Array:
	var s := _buf(length)
	var f := _Biquad.bandpass(fc, 1.2)
	var grain := 0.0
	for i in s.size():
		var t := float(i) / RATE
		if i % 220 == 0:
			grain = rng.randf_range(0.3, 1.0)
		var env := sin(PI * t / length)
		s[i] = f.process(rng.randf_range(-1.0, 1.0)) * env * grain
	return s


## Leather glove squeeze (grab / release).
static func _squeeze(rng: RandomNumberGenerator, length: float) -> PackedFloat32Array:
	var s := _buf(length)
	var f := _Biquad.bandpass(1300.0, 0.8)
	for i in s.size():
		var t := float(i) / RATE
		s[i] = f.process(rng.randf_range(-1.0, 1.0)) * sin(PI * t / length)
	return s


static func _sell(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var a := _jingle(rng, 6, 0.12, 0.5)
	var chime := _modal(rng, 1760.0, [1.0, 2.0, 3.0], [0.6, 0.25, 0.1], 0.35, 0.5, 0.0)
	var b := _buf(0.5)
	var off := int(0.08 * RATE)
	for i in chime.size():
		if off + i < b.size():
			b[off + i] = chime[i]
	return _mix(a, b, 0.8)


## Deep-sleep snore, one 4.2 s breath, loops seamlessly: a fluttering inhale, a rumbling exhale.
static func _snore(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var s := _buf(4.2)
	var n := s.size()
	var lp_in := 0.0
	var lp_out := 0.0
	var a_in := 1.0 - exp(-TAU * 520.0 / RATE)
	var a_out := 1.0 - exp(-TAU * 200.0 / RATE)
	for i in n:
		var t := float(i) / RATE
		var p := t / 4.2
		var env_in := pow(sin(PI * (p - 0.03) / 0.4), 1.5) if p > 0.03 and p < 0.43 else 0.0
		var env_out := pow(sin(PI * (p - 0.5) / 0.44), 1.2) if p > 0.5 and p < 0.94 else 0.0
		var x := rng.randf_range(-1.0, 1.0)
		lp_in += a_in * (x - lp_in)
		lp_out += a_out * (x - lp_out)
		var flutter := 0.55 + 0.45 * sin(TAU * 31.0 * t)
		s[i] = lp_in * env_in * flutter * 1.3 + lp_out * env_out * 1.6 + sin(TAU * 66.0 * t) * env_out * 0.12
	return s


## Awake-ish breathing (no snore), loops.
static func _breath(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var s := _buf(3.0)
	var lp := 0.0
	var a := 1.0 - exp(-TAU * 380.0 / RATE)
	for i in s.size():
		var t := float(i) / RATE
		var p := t / 3.0
		var env := pow(sin(PI * (p - 0.02) / 0.42), 1.4) if p > 0.02 and p < 0.44 else (pow(sin(PI * (p - 0.5) / 0.46), 1.4) * 0.8 if p > 0.5 and p < 0.96 else 0.0)
		var x := rng.randf_range(-1.0, 1.0)
		lp += a * (x - lp)
		s[i] = lp * env
	return s


static func _snort(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var s := _buf(0.5)
	var lp := 0.0
	var a := 1.0 - exp(-TAU * 650.0 / RATE)
	for i in s.size():
		var t := float(i) / RATE
		var env := exp(-pow((t - 0.07) / 0.04, 2.0)) + 0.7 * exp(-pow((t - 0.2) / 0.06, 2.0))
		var x := rng.randf_range(-1.0, 1.0)
		lp += a * (x - lp)
		s[i] = lp * env * (0.6 + 0.4 * sin(TAU * 45.0 * t))
	return s


## Low rumbling growl: a buzzy low tone with vibrato over filtered noise.
static func _growl(rng: RandomNumberGenerator, length: float, f0: float, noise: float) -> PackedFloat32Array:
	var s := _buf(length)
	var f := _Biquad.lowpass(420.0, 0.9)
	var ph := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var env := minf(1.0, t / 0.15) * minf(1.0, (length - t) / 0.3)
		var fr := f0 * (1.0 + 0.06 * sin(TAU * 7.0 * t) + 0.03 * sin(TAU * 2.3 * t))
		ph += TAU * fr / RATE
		var saw := fposmod(ph / TAU, 1.0) * 2.0 - 1.0
		var x := saw * (0.6 + 0.4 * sin(TAU * 23.0 * t)) + rng.randf_range(-1.0, 1.0) * noise
		s[i] = f.process(x) * env
	return s


static func _roar(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var length := 2.2
	var s := _buf(length)
	var f := _Biquad.lowpass(900.0, 0.8)
	var bp := _Biquad.bandpass(520.0, 0.7)
	var ph := 0.0
	for i in s.size():
		var t := float(i) / RATE
		var env := minf(1.0, t / 0.08) * pow(maxf(0.0, 1.0 - t / length), 0.7)
		var fr := lerpf(115.0, 70.0, t / length) * (1.0 + 0.08 * sin(TAU * 9.0 * t))
		ph += TAU * fr / RATE
		var saw := fposmod(ph / TAU, 1.0) * 2.0 - 1.0
		var x := saw + rng.randf_range(-1.0, 1.0) * 0.8
		s[i] = (f.process(x) + bp.process(rng.randf_range(-1.0, 1.0)) * 0.6) * env
	return s


## RBJ biquad (lowpass / bandpass), enough for the placeholder sounds.
class _Biquad:
	var b0 := 1.0
	var b1 := 0.0
	var b2 := 0.0
	var a1 := 0.0
	var a2 := 0.0
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0

	static func lowpass(fc: float, q: float) -> _Biquad:
		var f := _Biquad.new()
		var w := TAU * fc / RATE
		var al := sin(w) / (2.0 * q)
		var c := cos(w)
		var a0 := 1.0 + al
		f.b0 = (1.0 - c) * 0.5 / a0
		f.b1 = (1.0 - c) / a0
		f.b2 = (1.0 - c) * 0.5 / a0
		f.a1 = -2.0 * c / a0
		f.a2 = (1.0 - al) / a0
		return f

	static func bandpass(fc: float, q: float) -> _Biquad:
		var f := _Biquad.new()
		var w := TAU * fc / RATE
		var al := sin(w) / (2.0 * q)
		var c := cos(w)
		var a0 := 1.0 + al
		f.b0 = al / a0
		f.b1 = 0.0
		f.b2 = -al / a0
		f.a1 = -2.0 * c / a0
		f.a2 = (1.0 - al) / a0
		return f

	func process(x: float) -> float:
		var y := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		return y
