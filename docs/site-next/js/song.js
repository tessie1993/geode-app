// An original piece of music, written as notes and played by a small synthesiser.
// The same notes drive the pictures, so sound and image can never drift apart, and the pictures
// can move before anyone has pressed play.

const BPM = 100, STEP = 60 / BPM / 4, BARS = 16, STEPS = BARS * 16;
export const STEMS = ['drums', 'cymbals', 'bass', 'melody'];

// Four chords, two bars each: [bass note, chord notes] as MIDI numbers.
const CHORDS = [
  [38, [62, 65, 69, 72, 76]], // Dm9
  [34, [58, 62, 65, 69, 74]], // Bbmaj7
  [41, [57, 60, 65, 67, 72]], // Fadd9
  [36, [55, 60, 64, 67, 74]], // Cadd9
];
const BASS = [1, 0, 0, 0.6, 0, 0, 0.9, 0, 0, 0.7, 0, 0, 0.9, 0, 0.5, 0];
const BASS_UP = [0, 0, 0, 0, 0, 0, 12, 0, 0, 0, 0, 0, 7, 0, 12, 0];
const ARP = [0, 2, 4, 1, 3, 2, 4, 3];
// The tune, for the second half: step within eight bars, note, length in steps.
const TUNE = [
  [0, 81, 6], [6, 79, 2], [8, 77, 6], [14, 76, 2], [16, 77, 8], [26, 74, 2], [28, 76, 2], [30, 77, 2],
  [32, 77, 6], [38, 74, 2], [40, 81, 8], [50, 79, 2], [52, 77, 4], [56, 74, 8],
  [64, 84, 6], [70, 81, 2], [72, 79, 6], [78, 77, 2], [80, 79, 10], [92, 77, 2], [94, 79, 2],
  [96, 76, 6], [102, 79, 2], [104, 84, 8], [114, 83, 2], [116, 79, 4], [120, 76, 8],
];

// Everything that starts on one sixteenth note.
export function notesAt(n) {
  const s = ((n % STEPS) + STEPS) % STEPS, bar = s >> 4, i = s & 15, [root, chord] = CHORDS[(bar >> 1) & 3], full = bar >= 8;
  const out = [];
  if (i === 0 || i === 8 || (i === 6 && bar % 2) || (i === 11 && full && bar % 4 === 3)) out.push({ stem: 'drums', kind: 'kick', vel: i % 8 ? 0.75 : 1 });
  if (i === 4 || i === 12) out.push({ stem: 'drums', kind: 'snare', vel: 0.9 });
  if (bar % 8 === 7 && i > 12) out.push({ stem: 'drums', kind: 'snare', vel: 0.35 + (i - 12) * 0.12 });
  if (i % 2 === 0) out.push({ stem: 'cymbals', kind: 'hat', vel: i % 4 === 2 ? 0.95 : 0.5, open: i === 14 });
  else if (full && i % 4 === 3) out.push({ stem: 'cymbals', kind: 'hat', vel: 0.3 });
  if (s === 0 || s === 128) out.push({ stem: 'cymbals', kind: 'crash', vel: 1 });
  if (BASS[i]) out.push({ stem: 'bass', kind: 'bass', midi: root + BASS_UP[i], vel: BASS[i], len: 2.6 });
  if (i === 0 && bar % 2 === 0) out.push({ stem: 'melody', kind: 'pad', chord, vel: 0.8, len: 32 });
  if (i % 2 === 0 || full) out.push({ stem: 'melody', kind: 'pluck', midi: chord[ARP[(s >> (full ? 0 : 1)) % 8] % chord.length] + 12, vel: full ? 0.45 : 0.6, len: 2 });
  if (full) for (const [at, midi, len] of TUNE) if (at === s - 128) out.push({ stem: 'melody', kind: 'lead', midi, vel: 0.9, len });
  return out;
}

const hz = (m) => 440 * 2 ** ((m - 69) / 12);
// Where a frequency sits on the app's spectrum: 0 is 20 Hz, 1 is 20 kHz.
const bin = (f) => Math.log10(f / 20) / 3;

export function createSong() {
  let ctx = null, bus = {}, noise = null, started = 0, booked = 0, timer = 0;
  let mode = 'silent'; // silent: only the pictures play. sound: both. hushed: neither.
  let pos = 0, seen = -1, gate = 1;
  const on = { drums: 1, cymbals: 1, bass: 1, melody: 1 }, live = { ...on };
  const env = { kick: 0, snare: 0, hat: 0, bass: 0, pluck: 0, lead: 0, pad: 0 };
  const pitch = { bass: 0.1, pluck: 0.5, lead: 0.6, hue: 0.4 }, count = { kick: 0, snare: 0, onset: 0 };
  const clock = { bass: 20, mid: 20, treble: 20, curved: 20 };
  let dice = [0.4, 0.6];

  /* ---------- the sound ---------- */

  function build() {
    const AC = window.AudioContext || window.webkitAudioContext;
    ctx = new AC({ latencyHint: 'interactive' });
    const out = ctx.createDynamicsCompressor();
    out.threshold.value = -14; out.ratio.value = 3.2; out.attack.value = 0.006; out.release.value = 0.18;
    const master = ctx.createGain(); master.gain.value = 0;
    out.connect(master).connect(ctx.destination);
    // a hall, made of fading noise
    const secs = 2.4, ir = ctx.createBuffer(2, ctx.sampleRate * secs, ctx.sampleRate);
    for (let c = 0; c < 2; c++) { const d = ir.getChannelData(c); let lp = 0; for (let i = 0; i < d.length; i++) { const t = i / d.length; lp += (Math.random() * 2 - 1 - lp) * (0.75 - 0.6 * t); d[i] = lp * (1 - t) ** 3.2; } }
    const hall = ctx.createConvolver(); hall.buffer = ir;
    const wet = ctx.createGain(); wet.gain.value = 0.5; hall.connect(wet).connect(out);
    const echo = ctx.createDelay(1), back = ctx.createGain(), tone = ctx.createBiquadFilter();
    echo.delayTime.value = STEP * 3; back.gain.value = 0.42; tone.type = 'lowpass'; tone.frequency.value = 2600;
    echo.connect(tone).connect(back).connect(echo); tone.connect(out); tone.connect(hall);
    noise = ctx.createBuffer(1, ctx.sampleRate, ctx.sampleRate);
    const d = noise.getChannelData(0); for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
    const stem = (name, sendHall, sendEcho = 0) => {
      const g = ctx.createGain(); g.gain.value = on[name]; g.connect(out);
      const h = ctx.createGain(); h.gain.value = sendHall; g.connect(h).connect(hall);
      if (sendEcho) { const e = ctx.createGain(); e.gain.value = sendEcho; g.connect(e).connect(echo); }
      return g;
    };
    // The chords duck under the kick, so the two never fight.
    const duck = ctx.createGain();
    bus = { master, drums: stem('drums', 0.08), cymbals: stem('cymbals', 0.12), bass: stem('bass', 0.02), melody: stem('melody', 0.5, 0.28), duck };
    duck.connect(bus.melody);
  }

  function voice(dest, t, len, peak, attack, release) {
    const g = ctx.createGain();
    g.gain.setValueAtTime(0.0001, t); g.gain.linearRampToValueAtTime(peak, t + attack);
    g.gain.setValueAtTime(peak, t + Math.max(attack, len)); g.gain.exponentialRampToValueAtTime(0.0001, t + Math.max(attack, len) + release);
    g.connect(dest);
    return g;
  }
  function osc(type, f, t, end, dest, detune = 0) {
    const o = ctx.createOscillator(); o.type = type; o.frequency.setValueAtTime(f, t); o.detune.value = detune;
    o.connect(dest); o.start(t); o.stop(end);
    return o;
  }
  function hiss(t, end, dest, type, f, q = 0.8) {
    const s = ctx.createBufferSource(), b = ctx.createBiquadFilter(); s.buffer = noise; s.loop = true; b.type = type; b.frequency.value = f; b.Q.value = q;
    s.connect(b).connect(dest); s.start(t, Math.random() * 0.9); s.stop(end);
  }
  const PLAY = {
    kick({ vel }, t) {
      const g = voice(bus.drums, t, 0.03, 0.95 * vel, 0.002, 0.34), o = osc('sine', 150, t, t + 0.5, g);
      o.frequency.exponentialRampToValueAtTime(46, t + 0.09);
      hiss(t, t + 0.02, voice(bus.drums, t, 0.002, 0.25 * vel, 0.001, 0.012), 'lowpass', 3200);
      const d = bus.duck.gain; d.cancelScheduledValues(t); d.setValueAtTime(1, t); d.linearRampToValueAtTime(0.35, t + 0.02); d.linearRampToValueAtTime(1, t + 0.34);
    },
    snare({ vel }, t) {
      hiss(t, t + 0.3, voice(bus.drums, t, 0.01, 0.5 * vel, 0.001, 0.17), 'bandpass', 1900, 0.6);
      osc('triangle', 190, t, t + 0.2, voice(bus.drums, t, 0.01, 0.3 * vel, 0.001, 0.09)).frequency.exponentialRampToValueAtTime(130, t + 0.08);
    },
    hat({ vel, open }, t) { hiss(t, t + 0.4, voice(bus.cymbals, t, 0.004, 0.2 * vel, 0.001, open ? 0.26 : 0.05), 'highpass', 8200); },
    crash(_, t) { hiss(t, t + 2.4, voice(bus.cymbals, t, 0.02, 0.16, 0.002, 2.1), 'highpass', 5200); },
    bass({ midi, vel, len }, t) {
      const L = len * STEP, f = ctx.createBiquadFilter(); f.type = 'lowpass'; f.Q.value = 5;
      f.frequency.setValueAtTime(900 * vel + 160, t); f.frequency.exponentialRampToValueAtTime(170, t + 0.24);
      f.connect(voice(bus.bass, t, L * 0.7, 0.36 * vel, 0.004, 0.08));
      osc('sawtooth', hz(midi), t, t + L + 0.2, f); osc('square', hz(midi), t, t + L + 0.2, f, -8);
      osc('sine', hz(midi), t, t + L + 0.2, voice(bus.bass, t, L * 0.7, 0.36 * vel, 0.004, 0.08));
    },
    pad({ chord, len }, t) {
      const L = len * STEP, f = ctx.createBiquadFilter(); f.type = 'lowpass'; f.Q.value = 0.7;
      f.frequency.setValueAtTime(500, t); f.frequency.linearRampToValueAtTime(1700, t + L * 0.6); f.frequency.linearRampToValueAtTime(700, t + L);
      f.connect(voice(bus.duck, t, L * 0.94, 0.042, 0.5, 0.7));
      for (const m of chord) for (const c of [-9, 7]) osc('sawtooth', hz(m), t, t + L + 0.8, f, c);
    },
    pluck({ midi, vel }, t) {
      const g = voice(bus.duck, t, 0.01, 0.13 * vel, 0.002, 0.28); osc('triangle', hz(midi), t, t + 0.4, g);
      osc('sine', hz(midi) * 2, t, t + 0.3, voice(bus.duck, t, 0.005, 0.05 * vel, 0.001, 0.12));
    },
    lead({ midi, len }, t) {
      const L = len * STEP, f = ctx.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 2600; f.Q.value = 1;
      f.connect(voice(bus.duck, t, L * 0.85, 0.1, 0.02, 0.22));
      const wob = ctx.createOscillator(), deep = ctx.createGain(); wob.frequency.value = 5.2; deep.gain.setValueAtTime(0, t); deep.gain.linearRampToValueAtTime(9, t + 0.35); wob.connect(deep); wob.start(t); wob.stop(t + L + 0.3);
      for (const [type, c] of [['sawtooth', -5], ['square', 6]]) deep.connect(osc(type, hz(midi), t, t + L + 0.3, f, c).detune);
    },
  };

  function book() {
    if (mode !== 'sound') return;
    const now = ctx.currentTime;
    while (started + booked * STEP < now + 0.25) {
      const t = started + booked * STEP;
      if (t > now - 0.02) for (const n of notesAt(booked)) PLAY[n.kind](n, Math.max(t, now));
      booked++;
    }
  }
  function begin() {
    // pick up exactly where the pictures are
    const lag = ctx.outputLatency || ctx.baseLatency || 0;
    started = ctx.currentTime + 0.06 - pos; booked = Math.ceil((pos + 0.02) / STEP);
    seen = Math.min(seen, booked - 1); bus.lag = lag;
    clearInterval(timer); timer = setInterval(book, 60); book();
  }
  async function setMode(next) {
    if (next === mode) return;
    if (next === 'sound') {
      if (!ctx) build();
      await ctx.resume(); // must follow a click
      mode = 'sound';
      const g = bus.master.gain; g.cancelScheduledValues(ctx.currentTime); g.setTargetAtTime(0.42, ctx.currentTime, 0.05);
      begin();
    } else {
      mode = next;
      clearInterval(timer);
      if (ctx) { const g = bus.master.gain; g.cancelScheduledValues(ctx.currentTime); g.setTargetAtTime(0, ctx.currentTime, 0.12); setTimeout(() => { if (mode !== 'sound') ctx.suspend(); }, 900); }
    }
  }
  function setStem(name, value) {
    on[name] = value ? 1 : 0;
    if (ctx) bus[name].gain.setTargetAtTime(on[name], ctx.currentTime, 0.03);
  }

  /* ---------- what the pictures hear ---------- */

  const S = new Float32Array(116), tex = new Float32Array(512);
  const events = [0, 0, 0, 0], counts = [0, 0];
  const put = (slot, ...v) => S.set(v, slot * 4);
  const bump = (x, c, w) => Math.exp(-(((x - c) / w) ** 2));

  function hear(n) {
    for (const e of notesAt(n)) {
      if (live[e.stem] < 0.5) continue;
      count.onset++;
      if (e.kind === 'kick') { env.kick = Math.max(env.kick, e.vel); count.kick++; dice[0] = Math.random(); }
      else if (e.kind === 'snare') { env.snare = Math.max(env.snare, e.vel); count.snare++; }
      else if (e.kind === 'hat') env.hat = Math.max(env.hat, e.vel);
      else if (e.kind === 'crash') { env.hat = 1; events[1] = 1; }
      else if (e.kind === 'pad') { env.pad = 1; pitch.hue = (e.chord[0] % 12) / 12; }
      else { env[e.kind] = Math.max(env[e.kind], e.vel); pitch[e.kind] = bin(hz(e.midi)); if (e.kind !== 'bass') { dice[1] = Math.random(); events[3] = 1; } }
    }
  }

  // Moves the song on by dt seconds and returns everything a style can hear.
  function update(dt) {
    const want = mode === 'hushed' ? 0 : 1;
    gate += (want - gate) * (1 - Math.exp(-dt * (want ? 6 : 2.6)));
    if (gate < 0.002 && !want) gate = 0;
    if (mode === 'sound' && ctx.state === 'running') pos = Math.max(0, ctx.currentTime - started - bus.lag);
    else if (want) pos += dt;
    const at = Math.floor(pos / STEP);
    if (at - seen > 8) seen = at - 1; // woke up after a break
    while (seen < at) hear(++seen);
    const fall = (k, r) => { env[k] *= Math.exp(-dt * r); };
    fall('kick', 7.5); fall('snare', 9); fall('hat', 13); fall('bass', 4.2); fall('pluck', 6); fall('lead', 2.4); fall('pad', 0.1);
    for (const k of STEMS) live[k] += (on[k] - live[k]) * (1 - Math.exp(-dt * 9));
    for (let i = 0; i < 4; i++) events[i] *= Math.exp(-dt * [1.6, 2, 1.6, 7][i]);

    const k = env.kick, s = env.snare, h = env.hat, b = env.bass * live.bass, m = env.pad * 0.35 * live.melody + env.pluck * 0.45 + env.lead * 0.6;
    const bass = Math.min(1, k * 0.75 + b * 0.5), mid = Math.min(1, m * 0.85 + s * 0.35), high = Math.min(1, h * 0.75 + s * 0.35 + env.pluck * 0.15);
    const level = Math.min(1, (bass + mid + high) * 0.42), g = gate, beat = pos / (STEP * 4), bar = beat / 4, phrase = bar / 8;
    clock.bass += dt * g * (0.4 + bass * 1.6); clock.mid += dt * g * (0.4 + mid * 1.6); clock.treble += dt * g * (0.4 + high * 1.6); clock.curved += dt * g * (0.35 + level * 1.4);

    const R = (v) => (0.35 + v * 1.6) * g; // the app's relative scale: about 1 is typical, 2 is a strong hit
    put(0, R(bass), R(mid), R(high), R(level)); put(1, R(bass * 0.8), R(mid * 0.85), R(high * 0.7), R(level * 0.85));
    put(2, R(k), R(k * 0.8), R(high * 0.8), R(high * 0.6)); put(3, bass * g, mid * g, high * g, level * g);
    put(4, bass * g, mid * g, high * g, (0.45 + level * 0.4) * g); put(5, clock.bass, clock.mid, clock.treble, clock.curved);
    put(6, count.kick + count.snare, count.onset * 0.5, (0.5 + level * 0.4) * g, level * 0.6 * g);
    put(7, (0.55 + level * 0.3) * g, 0.3 + high * 0.3, 0.45 + high * 0.3, 0.3); put(8, 0.5 * g, (0.4 + h * 0.4) * g, (k + s) * 0.5 * g, 0);
    put(9, pitch.bass, 0.6 * g, 0.5, 0); put(10, k * g, s * g, h * g, Math.max(k, s, h * 0.6, env.pluck * 0.7) * g);
    put(11, count.kick % 2, count.snare % 2, dice[0], dice[1]); put(12, k > 0.95 ? 1 : 0, s > 0.86 ? 1 : 0, h > 0.92 ? 1 : 0, 0);
    put(14, 0, 0, 0, g < 0.05 ? 1 : 0); put(16, 0, pitch.lead, 0.4, pitch.lead); put(17, env.lead > 0.2 ? 0.9 : 0.3, 0, 0, 0);
    put(18, 0.8, 0.4, BPM, beat % 1); put(19, 0.95 * g, beat % 1 < 0.05 ? g : 0, Math.floor(beat), bar % 1 < 0.012 ? g : 0);
    put(20, bar % 1, Math.floor(bar), 0, Math.floor(phrase)); put(21, phrase % 1, k * 0.5, m * 0.4, h * 0.5);
    put(22, h * 0.4, 0.17, 2, 0); put(23, 0.8, pitch.hue, 0.3, 0); put(24, 0.5, 2, 0.4, 0.3);
    put(25, 0.8, 0.2, 0, Math.floor(phrase) % 4); put(26, 0, bar % 8, 0, 0); put(27, g, 0.6 * g, 0.6 * g, (0.4 + 0.3 * level) * g);
    put(28, (0.55 + level * 0.45) * g, 0, Math.max(k, s) * g, 0.6);

    for (let i = 0; i < 128; i++) {
      const x = i / 127;
      const v = k * 0.95 * bump(x, 0.13, 0.07) + b * 0.75 * bump(x, pitch.bass, 0.05) + b * 0.3 * bump(x, pitch.bass + 0.1, 0.06)
        + s * (0.5 * bump(x, 0.36, 0.08) + 0.45 * bump(x, 0.66, 0.16)) + h * 0.75 * bump(x, 0.91, 0.1)
        + env.pad * live.melody * 0.3 * bump(x, 0.45, 0.13) + env.pluck * 0.7 * bump(x, pitch.pluck, 0.035) + env.lead * 0.75 * bump(x, pitch.lead, 0.03) + env.lead * 0.35 * bump(x, pitch.lead + 0.1, 0.03);
      tex[i] = Math.min(1, v) * g;
      tex[128 + i] = (Math.sin(x * 19 + pos * 7) * bass * 0.7 + Math.sin(x * 47 + pos * 13) * mid * 0.35 + Math.sin(x * 131 + pos * 31) * high * 0.18) * g;
      tex[256 + i] = Math.min(2, v * 2) * g;
      const pc = Math.floor(x * 12) / 12; tex[384 + i] = (0.15 + 0.85 * bump(pc, pitch.hue, 0.12)) * g;
    }
    counts[0] = count.onset % 4096;
    return { S, tex, events, counts, gate: g, level: level * g, kick: k * g, snare: s * g, hat: h * g, bass: b * g, melody: Math.min(1, m) * g, pos };
  }

  document.addEventListener('visibilitychange', () => {
    if (!ctx || mode !== 'sound') return;
    if (document.hidden) { clearInterval(timer); ctx.suspend(); } else ctx.resume().then(begin);
  });

  return { setMode, setStem, update, get mode() { return mode; }, get context() { return ctx; } };
}
