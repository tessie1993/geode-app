// glslcheck - compiles and renders the app's shader assets headlessly.
//
// It answers two questions per shader, "does the GLSL the native core would
// assemble compile under an ES 3.00 grammar" and "does one frame of it come
// out non-black", and it writes the frame to a PNG so the answer can be
// looked at rather than trusted.
//
// The fragment style ids are the SHADER-kind `style|` lines of
// core/tests/catalogue.txt, the catalogue's text table (catalogue::text()).
// catalogue_test checks that file against core/viz/styles/catalogue/Catalogue.cpp, so the list
// here is the list the app ships.
//
// Includes are resolved the way core/viz/glsl/ShaderSource.cpp resolves them: the
// registered names are read from core/viz/glsl/ShaderIncludes.inc, the allow-list
// ShaderSource.cpp compiles in (kIncludes), the line pattern
// is the same anchored `//#include <name>`, and an unknown name is a hard
// error - so a library added to the app without registering it fails here
// the same way it fails on the phone.
//
// Uniform values mirror ShaderScene::uploadParams / uploadMotion / uploadTouch
// and SoundUniforms::upload with SceneParams defaults and a mid-loudness sound
// frame. Every uniform the
// resolved GLSL declares must have a value in the table or the run refuses:
// a uniform the harness forgot defaults to zero in GL, and a zeroed feature
// is indistinguishable from a broken one.
//
// What it cannot tell you: rendering is ANGLE over SwiftShader, which ignores
// precision qualifiers, tolerates uniform counts real ES 3.0 drivers reject,
// and is not a Mali or an Adreno. This is a lower bound on portability, not a
// device check.
//
//   node check.mjs --list
//   node check.mjs --shader kifs --out out/kifs.png
//   node check.mjs --all --size 200
//   node check.mjs --fluid-display               # every SHADING/BLOOM/SUNRAYS x LOOK variant
//   node check.mjs --shader black_hole --sound SND_KICK_ENV=1,SND_DROP=1 --set uMorph=0.8
//   node check.mjs --stills out/stills.tsv [--shard 1/4] [--out out/stills]
//                                                 # the visual quality gate's input: every style through
//                                                 # the sound engine's golden song, judged by
//                                                 # core/tests/visual_gate.cpp (README, "Stills gate")
//   node check.mjs --clips out/clips --shader plasma [--size 216 --height 384] [--fps 30] [--from 9.5] [--seconds 7]
//                                                 # a video per style through the same song (runClips), which
//                                                 # tools/flash_check measures for flashing; needs ffmpeg
//   node check.mjs --composite plasma --composite kifs --out out/comp [--fx edgeGlow=0.5,halftone=1]
//                  [--transition slide --outgoing kifs] [--layer julia] [--composite-frag other/composite_frag.glsl]
//                                                 # the style, then composite_frag.glsl over its picture as
//                                                 # CompositePass draws a shader style at rest (see compositeJobs)
//   node check.mjs --composite plasma,kifs --flash # the screen effects against the flash depth (flashCheck)
//
// --sound sets single slots of the sound frame by their lib_sound name (the
// rest keep the table's mid-loudness groove below), so a
// style can be looked at on a kick, in a drop or in silence. --set overrides
// any other uniform by name (a comma list for a vector).

import { spawn } from 'node:child_process';
import { once } from 'node:events';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { launch } from './cdp.mjs';

const HERE = path.dirname(fileURLToPath(import.meta.url));
const ROOT = path.resolve(HERE, '..', '..');
const SHADERS = path.join(ROOT, 'app', 'src', 'main', 'assets', 'shaders');
const SHADER_INCLUDES_INC = path.join(ROOT, 'core', 'viz', 'glsl', 'ShaderIncludes.inc');
const CATALOGUE_TXT = path.join(ROOT, 'core', 'tests', 'catalogue.txt');
const FLUID_LOOK_HPP = path.join(ROOT, 'core', 'viz', 'styles', 'fluid', 'FluidLook.hpp');
// Written on demand by core/tests/sound_rate_test --write; nothing is committed.
const GOLDEN_SONG = process.env.GEODE_SOUND_FRAMES || path.join(HERE, 'out', 'sound_frames.tsv');
const VISUAL_GATE_CPP = path.join(ROOT, 'core', 'tests', 'visual_gate.cpp');

// ---- includes, as ShaderSource.cpp does them ------------------------------

function parseIncludeRegistry() {
  // Every double-quoted name outside a `//` comment, as the .inc's header says.
  const src = fs.readFileSync(SHADER_INCLUDES_INC, 'utf8').replace(/\/\/[^\n]*/g, '');
  const names = [...src.matchAll(/"([A-Za-z0-9_]+)"/g)].map((x) => x[1]);
  if (!names.length) throw new Error(`no include names in ${SHADER_INCLUDES_INC}`);
  return names;
}

const INCLUDE_LINE = /^[ \t]*\/\/#include[ \t]+(\w+)[ \t]*$/;

// Recursive, as ShaderSource::resolveIncludes is: a nested include (lib_sound
// inside lib_scene_uniforms) is pasted too, and an include already on the
// current chain is a circular-include error. One repeated outside its own
// chain is pasted again, so a double include fails as a redefinition here
// the way it does on the device.
function resolveIncludes(source, registry, chain = []) {
  const out = [];
  for (const rawLine of source.split('\n')) {
    const line = rawLine.replace(/\r$/, '');
    const m = line.match(INCLUDE_LINE);
    if (!m) {
      out.push(rawLine);
      continue;
    }
    if (!registry.includes(m[1])) throw new Error(`unknown shader include '${m[1]}'`);
    if (chain.includes(m[1])) throw new Error(`circular shader include '${m[1]}'`);
    const file = path.join(SHADERS, `${m[1]}.glsl`);
    if (!fs.existsSync(file)) throw new Error(`missing shader include '${m[1]}'`);
    out.push(resolveIncludes(fs.readFileSync(file, 'utf8'), registry, [...chain, m[1]]));
  }
  return out.join('\n');
}

// The vertex stage a style draws with (SceneRegistry::create): its own <id>_vert.glsl when it has one, else quad_vert.glsl.
function vertexFor(id, registry) {
  const own = path.join(SHADERS, `${id}_vert.glsl`);
  const file = fs.existsSync(own) ? own : path.join(SHADERS, 'quad_vert.glsl');
  return resolveIncludes(fs.readFileSync(file, 'utf8'), registry);
}

// `style|<id>|<KIND>|<LOOK>[|MARCH_DETAIL]`, in catalogue order; SHADER is the kind
// ShaderScene draws from shaders/<id>_frag.glsl (the loose styles and every
// style family).
function shaderIds() {
  const lines = fs.readFileSync(CATALOGUE_TXT, 'utf8').split('\n');
  if (!lines[0].startsWith('catalogue|')) throw new Error(`${CATALOGUE_TXT} is not a catalogue table`);
  const ids = lines.map((l) => l.split('|')).filter((f) => f[0] === 'style' && f[2] === 'SHADER').map((f) => f[1]);
  if (!ids.length) throw new Error(`no SHADER styles in ${CATALOGUE_TXT}`);
  return ids;
}

function fluidLookCount() {
  const src = fs.readFileSync(FLUID_LOOK_HPP, 'utf8');
  const m = src.match(/kLookCount\s*=\s*(\d+)/);
  return m ? Number(m[1]) : 1;
}

// ---- uniform declarations --------------------------------------------------

function stripComments(s) {
  return s.replace(/\/\*[\s\S]*?\*\//g, '').replace(/\/\/[^\n]*/g, '');
}

function parseUniforms(glsl) {
  const clean = stripComments(glsl);
  const defines = new Map();
  for (const m of clean.matchAll(/#define\s+(\w+)\s+(\d+)/g)) defines.set(m[1], Number(m[2]));
  const out = [];
  for (const m of clean.matchAll(/uniform\s+(?:(?:highp|mediump|lowp)\s+)?(\w+)\s+(\w+)(?:\s*\[\s*(\w+)\s*\])?\s*;/g)) {
    let count = 1;
    if (m[3] !== undefined) count = /^\d+$/.test(m[3]) ? Number(m[3]) : defines.get(m[3]);
    if (!count) throw new Error(`cannot resolve array length of uniform ${m[2]}`);
    out.push({ type: m[1], name: m[2], count });
  }
  return out;
}

// ---- the values the app uploads --------------------------------------------
//
// ShaderScene::uploadParams with SceneParams defaults (palette 0 = Spectrum,
// base 0, range 1), a mid-loudness frame from the motion layer and the sound
// engine, no fingers. Anything not here is a fatal audit failure, by design.

// uSound: every GeodeSoundFrame scalar in lib_sound.glsl's order, four to a
// vec4 (SND_* names in the comments). Relative levels sit near 1, shaped
// values near 0.5, clocks somewhere past the start, one-frame triggers at 0.
const SOUND_SCALARS = [
  1.1, 0.9, 0.8, 1.0, //        BASS MID TREBLE VOL
  1.0, 0.9, 0.8, 1.0, //        *_ATT
  1.0, 1.0, 0.85, 0.85, //      SUB SUB_ATT MID_HIGH MID_HIGH_ATT
  0.55, 0.45, 0.35, 0.5, //     LOW MIDDLE HIGH LEVEL
  0.6, 0.5, 0.4, 0.5, //        *_PRESENCE INTENSITY
  37, 35, 33, 36, //            BASS_TIME MID_TIME TREBLE_TIME CURVED_TIME
  41, 22, 0.6, 0.25, //         HIT_TIME NOTE_TIME PRESENCE RMS
  0.5, 0.3, 0.5, 0.2, //        LOUDNESS CENTROID ROLLOFF FLATNESS
  0.4, 0.5, 0.3, 0.0, //        DENSITY_SLOW DENSITY_FAST FLUX ENERGY_TREND
  0.2, 0.5, 0.4, 0.0, //        PEAK_FREQ PEAK_MAG STEREO_WIDTH STEREO_PAN
  0.3, 0.2, 0.25, 0.3, //       KICK_ENV SNARE_ENV HAT_ENV ONSET_ENV
  1, 0, 0.37, 0.62, //          KICK_TOGGLE SNARE_TOGGLE KICK_RANDOM NOTE_RANDOM
  0, 0, 0, 0, //                KICK SNARE HAT KICK2
  0, 0, 0, 0, //                KICK4 KICK8 KICK16 SNARE2
  0, 0, 0, 0, //                SNARE4 HARD_CUT ONSET SILENCE
  0, 0, 0, 0.5, //              RETURNED SURGE NOTE_CHANGE LEGATO
  0, 0.4, 0.25, 0.5, //         REATTACK PITCH PITCH_CLASS PITCH_HEIGHT
  0.6, 0, 0, 0.1, //            PITCH_CONFIDENCE INTERVAL GLIDE VIBRATO
  0.5, 0.4, 93, 0.3, //         EVENNESS RUN_DENSITY BPM BEAT_PHASE
  0.7, 0, 57, 0, //             BEAT_CONF BEAT BEAT_COUNT DOWNBEAT
  0.3, 14, 0, 3, //             BAR_PHASE BAR_COUNT PHRASE PHRASE_INDEX
  0.5, 0.3, 0.3, 0.2, //        PHRASE_PHASE FLUX_LOW FLUX_MID FLUX_HIGH
  0.3, 0.3, 4, 1, //            HFC KEY_HUE KEY_ROOT KEY_MAJOR
  0.6, 0.4, 0.3, 0, //          KEY_CLARITY CHORD_HUE TENSION HARMONIC_CHANGE
  1, 4, 0.6, 0.3, //            SCALE SCALE_ROOT SCALE_BRIGHTNESS SCALE_TENSION
  0.7, 0.2, 0, 1, //            SCALE_FIT NOVELTY SECTION_CHANGE SECTION_ID
  1, 8, 0.2, 0, //              SECTION_STATE SECTION_BARS BUILD_UP DROP
  1, 0.7, 0.65, 0.5, //        FADE_GAIN LOUDNESS_M LOUDNESS_S BUSY
  0.5, 0, 0.2, 0.6, //         DRIVE TRANSIENT TRANSIENT_ENV TRANSIENT_SHARPNESS
];

const SHADER_VALUES = {
  uTime: 37.0, uResolution: [0, 0],
  uZoom: 1, uRotation: 0, uColorShift: 0, uHueRange: 1, uSat: 1, uBright: 1,
  uInvert: 0, uIntensity: 1, uMirrorX: 0, uTurbulence: 0, uPalBase: 0, uPalRange: 1,
  uContrast: 1, uGamma: 1, uDuotone: 0, uBloom: 0, uWarp: 0,
  uRipple: 0, uSymmetry: 6, uKaleido: 0, uMorph: 0, uPosterize: 0, uSway: 0,
  uDriftX: 0, uDriftY: 0, uTile: 1, uTwist: 0, uTwistCentre: [0, 0], uTwistBend: 0, uTemperature: 0, uSolarize: 0,
  // Grow and layers (lib_scene_uniforms) at their defaults, where every family library draws as before.
  uSpawn: 0, uFractal: 0, uFrontLayer: 0, uBackLayer: 0, uFormula: 0,
  // Shapes (lib_scene_uniforms) at its default: off, every style its own form, and the graph as a renderer
  // that never ticked it uploads it (ShaderScene::uploadShapes: nothing present).
  uShapeMix: 0, uShapes: [0, 0, 0, 0], uShapeCount: 0, uShapeFold: [0, 0, 0, 0], uShapeMelt: 0,
  // The shading pass (lib_shade) at its defaults: Soft shadows 0.6, Escape colour 0.5.
  uShadow: 0.6, uEscapeColor: 0.5,
  // Life (lib_scene_uniforms, lib_grow's births) at its default: off, nothing born.
  uLife: 0, uBirths: [0, 0, 0, 0],
  uTouchAnchor: [0, 0, 0, 0], uTouchPoints: [0, 0, 0, 0], uTouchCount: 0, uTouchGesture: 0, uTouchAxis: [0, 0],
  uTouchSpin: 0,
  // The style knobs (lib_scene_uniforms): every knob at rest, 0.5 (array fill).
  uKnob: [0.5],
  uSteps: 96,
  uPalLutMix: 0, uPalLutRow: 0.5,
  // Your colours (lib_palette): none picked, so the cosine ramp draws.
  uPalStops: new Array(15).fill(0), uPalStopCount: 0,
  // The flow clocks (lib_scene_motion; they run at 0.08 a second, below). The rest of that file and the
  // style knobs are GLSL constants, not uniforms.
  uFlowPhase: 1, uFlowTime: 1,
  // The Speed-integrated sound clocks (core/viz/modulation/SpeedClock.hpp) at Speed 1, where they equal the
  // unscaled ones: the BASS_TIME MID_TIME TREBLE_TIME scalars below.
  uSoundTimeSped: [37, 35, 33],
  // SoundUniforms::upload: the frame, the Audio drive slider at its default, held events, counts.
  uSound: SOUND_SCALARS, uSoundDrive: 1, uSoundEvents: [0.2, 0, 0, 0], uSoundCounts: [41, 3], uSoundForm: [1, 0, 0, 0],
  // CameraRig at rest: eye on the path at the base height, looking down +z, base focal.
  uCamPos: [0, 0, 37], uCamBasis: [1, 0, 0, 0, 1, 0, 0, 0, 1], uCamFocal: 1.6, uCamTravel: 37,
  uCamDolly: 0,
  // Morph World's genome (lib_world): seed 0, Bubble Nave, as `world_genome_test --dump 0` prints it.
  // Every seed: `--set uWorld=$(world_genome_test --dump <i>)`.
  uWorld: [1, 6, 5, 1, 0.5, 0.6, 0, 3, 1.6, 0.3, 0.3, 0.8, 0.8, 0.8, 0.6, 1.1, 0, 0.6, 0, 0, 6, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1.6, 0.05, 0, 1.4, 8, 1.6, 2, 0.8, 0.2, 0, 0.12, 0.2, 0, 0, 0.8, 0.55, 0.4, 0.9, 0.04, 1.6, 0, 0, 1, 0, 0, 1, 0.0, -3.0, 0.5, 0.0, 0.5, 0.0, 0.0, 1.5, 0.15, 0.0, 0.0, 0.0, 0.0, -0.2, 0.6, 0, 0, 1, 2, 0, 1.47569, 5, 0, 0, 0, 1.9, 1, 0, 1, 0, 0],
  // Pool's surface (core/viz/styles/shader/PoolMath): 7 s into a song with a finger down for the last 0.4 s, as
  // `pool_test --dump` prints it.
  uPoolWaves: [0.503715, 2.24416, 0.0864489, 0.0105, -2.06546, 2.31169, 1.11166, 0.00735, 3.75111, 2.29982, 2.52679, 0.00525, -4.283, -4.05782, 3.91859, 0.00315, 6.83771, 8.6166, 1.36347, 0.0011475, -14.1333, 5.02482, 3.70015, 0.000945, -4.92838, -18.3497, 5.74104, 0.0007425, 22.6801, -7.84932, 1.72615, 0.00054],
  uPoolRings: [-0.306354, 1.757, 5.63365, 0.0036, 0.645344, 1.786, 7.73365, 0.00315, -0.309969, 2.70161, 9.93365, 0.00225],
  uPoolWakes: [0.133614, 1.16337, 0.204333, 0.0124342, 0, 0, 0.12, 0, 0, 0, 0.12, 0, 0, 0, 0.12, 0, 0, 0, 0.12, 0, 0, 0, 0.12, 0],
  uPoolLook: [0.5, 3, 0.16, 0.25],
  uPoolView: [0.75128, 0.659983, 1.6, 0.75],
};

// CPU-resolved SceneViewTerms / SceneGradeTerms, mirroring SceneTerms.hpp. Derive these from the
// legacy control values after --set overrides so the harness keeps exercising the same knobs.
const mix = (x, y, a) => x * (1 - a) + y * a;
const fract = (x) => x - Math.floor(x);
const driftOffset = (drift, time) => {
  const phase = fract(drift * time * 0.025 + 0.25);
  return 1 - 2 * Math.abs(2 * phase - 1);
};
function sceneFrameTerms(values, width, height) {
  const v = (name, fallback = 0) => values[name] ?? fallback;
  const time = v('uTime');
  const angle = v('uRotation') + v('uSway') * 0.35 * Math.sin(time * 0.7);
  const c = Math.cos(angle), s = Math.sin(angle);
  const symmetry = v('uSymmetry', 6);
  const kaleido = v('uKaleido') > 0.5 && symmetry >= 2;
  return {
    uSceneView: [
      width / height,
      v('uPixelate') > 0.001 ? mix(1, 12, v('uPixelate')) * 24 : 0,
      kaleido ? 6.2831853 / symmetry : 0,
      v('uMorph') > 0.001 ? v('uMorph') * (0.6 + 0.15 * Math.sin(time * 0.31)) : 0,
    ],
    uSceneRotation: [c, -s, s, c],
    uSceneViewMotion: [driftOffset(v('uDriftX'), time), driftOffset(v('uDriftY'), time), 1 + v('uTwistBend'), v('uWarp') * 0.5],
    uSceneGrade: [mix(24, 3, v('uPosterize')), 1 / Math.max(v('uGamma', 1), 0.05), v('uTemperature') * 0.12,
      v('uBright', 1) * v('uIntensity', 1)],
  };
}

const SHADER_TEXTURES = { uSoundTex: 'sound', uPalLut: 'palette', uWorldShapes: 'world_shapes', uWorldTex: 'world_tex' };

// Morph World's baked assets (core/viz/styles/shader/WorldAssets), handed to the page as the app uploads them:
// the shape volumes repacked as ShaderScene does (WorldAssets::packAtlas: the file's 32^3 slabs, stacked
// in z, laid out as a 6 x 4 tile atlas, one 192 x 128 x 32 R8 TEXTURE_3D), the detail maps as an
// 8-layer R8 TEXTURE_2D_ARRAY.
const SHAPE_COUNT = 24, SHAPE_RES = 32, ATLAS_COLS = 6, ATLAS_ROWS = 4;
function packAtlas(slabs) {
  const W = ATLAS_COLS * SHAPE_RES, H = ATLAS_ROWS * SHAPE_RES, D = SHAPE_RES;
  if (slabs.length !== SHAPE_COUNT * SHAPE_RES ** 3) throw new Error(`world_shapes.bin is ${slabs.length} bytes`);
  const atlas = Buffer.alloc(W * H * D);
  for (let s = 0; s < SHAPE_COUNT; s++) {
    const ox = (s % ATLAS_COLS) * SHAPE_RES, oy = Math.floor(s / ATLAS_COLS) * SHAPE_RES;
    for (let z = 0; z < SHAPE_RES; z++) {
      for (let y = 0; y < SHAPE_RES; y++) {
        const from = ((s * SHAPE_RES + z) * SHAPE_RES + y) * SHAPE_RES;
        slabs.copy(atlas, (z * H + oy + y) * W + ox, from, from + SHAPE_RES);
      }
    }
  }
  return { w: W, h: H, d: D, bytes: atlas };
}
function worldAssets() {
  const raw = (f) => fs.readFileSync(path.join(SHADERS, f));
  const read = (f) => raw(f).toString('base64');
  const atlas = packAtlas(raw('world_shapes.bin'));
  return {
    world_shapes: { target: '3d', w: atlas.w, h: atlas.h, d: atlas.d, b64: atlas.bytes.toString('base64') },
    world_tex: { target: 'array', w: 128, h: 128, d: 8, b64: read('world_textures.bin') },
  };
}

// FluidLook::drawDisplay with mid-loudness audio.
const FLUID_VALUES = {
  uInvRes: [0, 0], uAspect: 1, uDitherScale: [1, 1], uTexelSize: [0, 0],
  uTime: 37.0, uAudio: [0.55, 0.45, 0.35, 0.5], uLookHue: 0.2,
};
const FLUID_TEXTURES = { uDye: 'dye', uBloom: 'dye', uSunrays: 'white', uDither: 'noise', uTemperature: 'dye' };

function plan(uniforms, values, textures, width, height) {
  const missing = [];
  const out = [];
  const frameValues = { ...values, ...sceneFrameTerms(values, width, height) };
  for (const u of uniforms) {
    if (u.type.startsWith('sampler')) {
      if (!(u.name in textures)) missing.push(u.name);
      else out.push({ ...u, texture: textures[u.name] });
      continue;
    }
    if (!(u.name in frameValues)) {
      missing.push(u.name);
      continue;
    }
    let value = frameValues[u.name];
    if (Array.isArray(value) && u.type === 'vec4' && value.length !== 4 && value.length !== u.count * 4) {
      throw new Error(`uniform ${u.name}: ${value.length} floats for vec4[${u.count}]`);
    }
    if (u.name === 'uResolution') value = [width, height];
    if (u.name === 'uInvRes' || u.name === 'uTexelSize') value = [1 / width, 1 / height];
    out.push({ ...u, value });
  }
  if (missing.length) throw new Error(`no value for uniform(s): ${missing.join(', ')} - add them to the table`);
  return out;
}


// ---- Liquid mode (--liquid <style>) -----------------------------------------
//
// Runs the style and liquid_frag.glsl together for --frames frames at 30 fps and writes four
// snapshots of what the screen shows. The per-frame numbers mirror core/viz/liquid/LiquidMath
// (injectWeight, bornRadius, Dive, BornClock) and LiquidPass::run; when those change, change these.
function mulberry(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
function injectWeight(l, dt) {
  const per60 = Math.exp(Math.log(0.5) + (Math.log(0.012) - Math.log(0.5)) * l);
  return 1 - Math.pow(1 - per60, dt * 60);
}
const bornRadius = (l) => 0.12 + 0.08 * l;
// liquid::motion::fromDive, then motion::derive: the dive about the vanishing point as lib_feedback's
// per-frame terms (no warp, zoomExp 1, so only the moves flag can be set).
function fromDive(scale, twist, vpX, vpY, aspect) {
  const k = 0.5 * (aspect > 1 ? 1 / aspect : 1);
  const cx = 0.5 + vpX * k, cy = 0.5 - vpY * k;
  const pull = 1 - 1 / scale, ox = (0.5 - cx) * pull, oy = (0.5 - cy) * pull;
  const c = Math.cos(twist), s = Math.sin(twist);
  const dx = ox * c - oy * s, dy = ox * s + oy * c;
  const moves = scale !== 1 || twist !== 0 || dx !== 0 || dy !== 0;
  return {
    uMotionFlags: moves ? 1 : 0, uZoom: scale, uZoomExp: 1, uCx: cx, uCy: cy, uDx: dx, uDy: dy,
    uSx: 1, uSy: 1, uRotCS: [c, s], uWarp: 0, uWarpInvScale: 1, uWarpFreq: [0, 0, 0, 0], uWarpPhase: [0, 0, 0, 0],
  };
}
const ease = (v, t, tau, dt) => v + (t - v) * (1 - Math.exp(-dt / tau));

function liquidJobs(args, registry) {
  const W = args.size, H = args.height ?? args.size;
  const aspect = W / H;
  const quadVert = vertexFor('quad', registry);
  const styleFile = (id) => {
    const f = path.join(SHADERS, `${id}_frag.glsl`);
    if (!fs.existsSync(f)) throw new Error(`no such fragment style: ${id}`);
    return resolveIncludes(fs.readFileSync(f, 'utf8'), registry);
  };
  const styleFrag = styleFile(args.liquid);
  const bornId = args.born === 2 ? (args.bornStyle ?? 'kifs') : args.liquid;
  const bornFrag = styleFile(bornId);
  const liquidFrag = resolveIncludes(fs.readFileSync(path.join(SHADERS, 'liquid_frag.glsl'), 'utf8'), registry);
  const styleU = parseUniforms(styleFrag);
  const bornU = parseUniforms(bornFrag);
  const liquidU = parseUniforms(liquidFrag);
  const rng = mulberry(args.seed);
  const uni = (lo, hi) => lo + (hi - lo) * rng();
  let course = 0, tx = 0, ty = 0, tTwist = 0, tSurge = 1, vx = 0, vy = 0, twist = 0, surge = 1;
  let roll = { uColorShift: 0.0, uZoom: 1.0, uTwist: 0.0, uSymmetry: 6 };
  let dip = -1, gain = 1, nextSwap = 4.0;
  const dt = 1 / 30;
  const frames = [];
  const snaps = new Set([Math.floor(args.frames * 0.25), Math.floor(args.frames * 0.5), Math.floor(args.frames * 0.75), args.frames - 1]);
  const t0 = args.time ?? 37;
  for (let i = 0; i < args.frames; i++) {
    const t = t0 + i * dt;
    course -= dt;
    if (course <= 0) {
      course = uni(2.5, 7);
      const r = 0.22 * Math.sqrt(uni(0, 1)), a = uni(0, 6.2831853);
      tx = r * Math.cos(a); ty = r * Math.sin(a);
      tTwist = uni(0, 1) < 0.35 ? uni(-0.5, 0.5) : 0;
      tSurge = uni(0.6, 1.5);
    }
    vx = ease(vx, tx, 1.8, dt); vy = ease(vy, ty, 1.8, dt);
    twist = ease(twist, tTwist, 1.5, dt); surge = ease(surge, tSurge, 1.2, dt);
    const rate = 0.25 * surge;
    // BornClock with a phrase every 8 s.
    if (dip < 0 && t - t0 >= nextSwap) { dip = 0; nextSwap += 8; }
    if (dip >= 0) {
      const halfFade = 0.225, before = dip;
      dip += dt;
      if (before < halfFade && dip >= halfFade) {
        roll = { uColorShift: uni(0, 1), uZoom: uni(0.7, 1.8), uTwist: uni(-0.6, 0.6), uSymmetry: Math.round(uni(3, 10)) };
      }
      gain = Math.min(1, Math.abs(dip - halfFade) / halfFade);
      if (dip >= 0.45) { dip = -1; gain = 1; }
    }
    const styleValues = { ...SHADER_VALUES, uTime: t };
    const bornValues = { ...SHADER_VALUES, uTime: t + 11, ...(args.born === 1 ? roll : {}) };
    const threeD = args.threeD;
    const liquidValues = {
      uVelScale: [64 / 32, 64 / 32], uTexel: [1 / W, 1 / H], uStyleTexel: [1 / W, 1 / H], uDt: dt, uAspect: aspect,
      uVp: threeD ? [0, 0] : [vx, vy],
      ...(threeD ? fromDive(1, 0, 0, 0, aspect) : fromDive(Math.pow(2, rate * dt), twist * dt, vx, vy, aspect)),
      uInject: injectWeight(args.liquidity, dt), uEdge: 0.6 * (1 - args.liquidity * 0.5), uSharpen: 0.35,
      uBornR: bornRadius(args.liquidity), uBornGain: threeD ? 0 : gain, uBornMode: args.born === 3 ? 3 : 0,
      uAge: args.age, uSurface: args.surface, uFeedback: 1, uShimmer: 0.35, uLight: 0.5, uTime: t,
      // liquid::passFlags: the flow always, the born disc while its gain is not 0.
      uPassFlags: 1 | ((threeD ? 0 : gain) !== 0 ? 2 : 0),
    };
    frames.push({
      time: t,
      snap: snaps.has(i),
      style: plan(styleU, styleValues, SHADER_TEXTURES, W, H),
      born: args.born === 1 || args.born === 2 ? plan(bornU, bornValues, SHADER_TEXTURES, W, H) : [],
      liquid: plan(liquidU, liquidValues, { uPrev: 'prev', uStyle: 'style', uBorn: 'born', uVel: 'vel' }, W, H),
    });
  }
  return { styleVert: vertexFor(args.liquid, registry), bornVert: vertexFor(bornId, registry), styleFrag, bornFrag, liquidVert: quadVert, liquidFrag, frames, bornSeparate: args.born === 1 || args.born === 2, width: W, height: H };
}

// ---- The composite (--composite <style>) -------------------------------------
//
// The style draws into its own target, then composite_frag.glsl reads it as uTexA and writes the screen, with the terms
// core/viz/passes/CompositeDescriptor.hpp describes for a shader style at rest: its gate leaves every texture stage to
// the style but the camera's fold (kCameraFold), and nothing runs per frame.
//   --transition fade|melt|slide|zoom|gl:<name>  a style change half way (--progress, default 0.5) from --outgoing
//                                                (default: the style itself) drawn as uTexB; gl:<name> splices that
//                                                gl-transition from assets/gl_transitions.json as TransitionPrograms does
//   --layer <style> [--layer-mix 0.5] [--blend 1] Customize › Layers: that style drawn as uTexL over the base
//   --fx edgeGlow=..,edgeHue=..,halftone=..,halftoneSize=..  the screen effects, through screenTerms below
//   --composite-frag <file>                       another composite source (an older one, to compare pixels with); a
//                                                 uniform it does not declare is not uploaded
//   --flash                                       the screen effects' flash check (flashCheck below)
// --set overrides any other uniform of either program by name. The blue-noise dither is a fixed pattern here, so two
// runs draw the same pixels.
const COMPOSITE_VALUES = {
  uHasLayer: 0, uDither: 1 / 255, uRatio: 1, uProgress: 1, uStyle: 0, uLayerMix: 0.5, uBlendMode: 0, uTime: 37,
  uCamFlat: [0, 0, 1, 0], uPostTile: 1, uPostTwistCentre: [0, 0], uPostBloom: 0, uPostSat: 1, uPostBright: 1,
  uPostContrast: 1, uUnderlayBlend: 0, uUnderlayAmount: 0,
  // composite::kCameraFold for every texture; no frame stage.
  uFxA: 2, uFxB: 2, uFxL: 2, uRotAB: [1, 0, 1, 0], uRotL: [1, 0], uFxFrame: 0,
  uCamTiltCS: [1, 0, 1, 0], uCamRoll: [1, 0, 1, 0], uPostGeo: [0, 0, 0, 0], uPostGeo2: [0, 0, 0, 1],
  uPostShade: [24, 1, 0, 1], uPostHueCS: [1, 0], uPostLens: [0, 0, 0, 0], uPostLens2: [0, 0, 37 * 1.2, 37 * 3],
  uPostBirths: [0, 0, 0, 0], uPostScreen: [0, 0, 0, 0],
};
const COMPOSITE_TEXTURES = { uTexA: 'scene', uTexB: 'outgoing', uTexL: 'layer', uNoise: 'dither', uFlow: 'zero', uUnderlay: 'zero', uBloomTex: 'zero' };
// TransitionStyle's ordinals (VisualSafety.hpp) and TransitionCatalog::kStyleLibrary.
const TRANSITION_STYLES = { fade: 1, melt: 2, slide: 3, zoom: 4 };
const STYLE_LIBRARY = 5;

// The screen effects' flags and constants, read from core/viz/passes/CompositeTerms.hpp rather than copied.
function screenConstants() {
  const src = fs.readFileSync(path.join(ROOT, 'core', 'viz', 'passes', 'CompositeTerms.hpp'), 'utf8');
  const int = (name) => {
    const m = src.match(new RegExp(`inline constexpr int ${name} = (?:1 << (\\d+)|(\\d+));`));
    if (!m) throw new Error(`CompositeTerms.hpp: no ${name}`);
    return m[1] !== undefined ? 1 << Number(m[1]) : Number(m[2]);
  };
  const float = (name) => {
    const m = src.match(new RegExp(`inline constexpr float ${name} = ([0-9.eE+-]+)f;`));
    if (!m) throw new Error(`CompositeTerms.hpp: no ${name}`);
    return Number(m[1]);
  };
  return {
    edgeGlow: int('kEdgeGlow'), halftone: int('kHalftone'), rows: int('kScreenRows'),
    sharpen: int('kSharpen'), tone: int('kTone'), sharpReach: float('kSharpenReach'),
    reach: float('kEdgeReach'), fine: float('kDotsFine'), coarse: float('kDotsCoarse'), angle: float('kDotAngle'),
  };
}

// CompositeTerms.hpp screenTerms and the two frame flags, for an output `height` pixels tall and `ratio` wide.
function screenTerms(fx, height, ratio) {
  const K = screenConstants();
  const clamp01 = (v) => Math.min(Math.max(v, 0), 1);
  const look = { edgeGlow: 0, edgeHue: 0, halftone: 0, halftoneSize: 0.5, exposure: 0, filmic: 0, sharpen: 0, ...fx };
  for (const k of Object.keys(fx)) if (!['edgeGlow', 'edgeHue', 'halftone', 'halftoneSize', 'exposure', 'filmic', 'sharpen'].includes(k)) throw new Error(`--fx: no such screen effect param ${k}`);
  const f32 = Math.fround;
  const hue = f32(look.edgeHue * 6.2831855);
  const r = ratio > 0 ? ratio : 1;
  const cells = f32(K.fine * (1 - clamp01(look.halftoneSize)) + K.coarse * clamp01(look.halftoneSize));
  const pixel = f32(cells / (height > 0 ? height : 1000));
  const c = f32(Math.cos(K.angle) * pixel), s = f32(Math.sin(K.angle) * pixel);
  const rows = [
    K.reach / r, K.reach, clamp01(look.edgeGlow), 0,
    Math.cos(hue), Math.sin(hue), 0, 0,
    c, s, -s, c,
    1 / pixel, clamp01(look.halftone), 0, 0,
    2 ** look.exposure, clamp01(look.filmic), clamp01(look.sharpen), 0,
    K.sharpReach / r, K.sharpReach, 0, 0,
  ];
  if (rows.length !== K.rows * 4) throw new Error(`screenTerms: ${rows.length / 4} rows, CompositeTerms.hpp has ${K.rows}`);
  const flags = (look.edgeGlow > 0.001 ? K.edgeGlow : 0) | (look.halftone > 0.001 ? K.halftone : 0)
    | (look.sharpen > 0.001 ? K.sharpen : 0) | (look.exposure !== 0 || look.filmic > 0.001 ? K.tone : 0);
  return { rows, flags };
}

// This copy of screenTerms against core/tests/screen_terms.txt, which composite_terms_test holds to the C++.
function checkScreenTerms() {
  const lines = fs.readFileSync(path.join(ROOT, 'core', 'tests', 'screen_terms.txt'), 'utf8').trim().split('\n');
  if (lines[0] !== 'screen|2') throw new Error('core/tests/screen_terms.txt: unknown version');
  const rowCount = screenConstants().rows;
  for (let i = 1; i < lines.length; i += 1 + rowCount) {
    const f = lines[i].split('|');
    const [edgeGlow, edgeHue, halftone, halftoneSize, height, ratio, exposure, filmic, sharpen] = f.slice(1, 10).map(Number);
    const t = screenTerms({ edgeGlow, edgeHue, halftone, halftoneSize, exposure, filmic, sharpen }, height, ratio);
    if (t.flags !== Number(f[11])) throw new Error(`screenTerms flags differ from core/tests/screen_terms.txt (${lines[i]})`);
    for (let row = 0; row < rowCount; row++) {
      const want = lines[i + 1 + row].split('|').slice(1).map(Number);
      for (let k = 0; k < 4; k++) {
        const got = t.rows[row * 4 + k];
        if (Math.abs(got - want[k]) > 1e-5 * Math.max(1, Math.abs(want[k]))) {
          throw new Error(`screenTerms row ${row} differs from core/tests/screen_terms.txt (${lines[i]}): ${got} vs ${want[k]}`);
        }
      }
    }
  }
}

function glTransition(name) {
  const list = JSON.parse(fs.readFileSync(path.join(ROOT, 'app', 'src', 'main', 'assets', 'gl_transitions.json'), 'utf8'));
  const t = list.find((x) => x.name === name);
  if (!t) throw new Error(`no gl-transition ${name}`);
  return t;
}

// TransitionCatalog::spliceInto.
function spliceInto(base, glsl) {
  const versionEnd = base.indexOf('\n') + 1;
  const withDefine = `${base.slice(0, versionEnd)}#define MV_TRANSITION 1\n${base.slice(versionEnd)}`;
  return withDefine.replace('// __GL_TRANSITION_SOURCE__', glsl);
}

function styleJob(id, args, registry, styleSets, W, H) {
  const file = path.join(SHADERS, `${id}_frag.glsl`);
  if (!fs.existsSync(file)) throw new Error(`no such fragment style: ${id}`);
  const frag = resolveIncludes(fs.readFileSync(file, 'utf8'), registry);
  const values = { ...SHADER_VALUES };
  if (args.time !== null) values.uTime = args.time;
  applyOverrides(values, { ...args, set: styleSets });
  const uniforms = plan(parseUniforms(frag), values, SHADER_TEXTURES, W, H);
  const assets = uniforms.some((u) => u.texture && u.texture.startsWith('world_')) ? worldAssets() : undefined;
  return { vert: vertexFor(id, registry), frag, uniforms, assets };
}

function compositeJobs(args, registry, fx = null) {
  checkScreenTerms();
  const W = args.size, H = args.height ?? args.size;
  const compFile = args.compositeFrag ?? path.join(SHADERS, 'composite_frag.glsl');
  let compFrag = resolveIncludes(fs.readFileSync(compFile, 'utf8'), registry);
  const compVert = resolveIncludes(fs.readFileSync(path.join(SHADERS, 'fade_vert.glsl'), 'utf8'), registry);
  const effects = fx ?? Object.fromEntries(args.fx.map((kv) => { const [k, v] = kv.split('='); return [k, Number(v)]; }));
  const screen = screenTerms(effects, H, W / H);
  const compValues = { ...COMPOSITE_VALUES, uRatio: W / H, uPostScreen: screen.rows };
  if (args.transition) {
    compValues.uProgress = args.progress;
    if (args.transition.startsWith('gl:')) {
      const t = glTransition(args.transition.slice(3));
      compFrag = spliceInto(compFrag, t.glsl);
      Object.assign(compValues, t.defaultParams ?? {});
      for (const [k, type] of Object.entries(t.paramsTypes ?? {})) if (!(k in compValues)) compValues[k] = type.startsWith('vec') ? [0, 0, 0, 0].slice(0, Number(type[3])) : 0;
      compValues.uStyle = STYLE_LIBRARY;
    } else {
      if (!(args.transition in TRANSITION_STYLES)) throw new Error(`--transition: fade, melt, slide, zoom or gl:<name>`);
      compValues.uStyle = TRANSITION_STYLES[args.transition];
    }
  }
  if (args.layer) {
    compValues.uHasLayer = 1;
    compValues.uLayerMix = args.layerMix;
    compValues.uBlendMode = args.blend;
  }
  const styleSets = [];
  for (const kv of args.set) {
    const [name, val] = kv.split('=');
    const nums = val.split(',').map(Number);
    if (name in compValues) compValues[name] = nums.length === 1 ? nums[0] : nums;
    else styleSets.push(kv);
  }
  // A --set uFxFrame (a lens stage) keeps the screen effects --fx turned on.
  compValues.uFxFrame |= screen.flags;
  const compUniforms = plan(parseUniforms(compFrag), compValues, COMPOSITE_TEXTURES, W, H);
  const outgoing = args.transition && args.outgoing ? styleJob(args.outgoing, args, registry, styleSets, W, H) : null;
  const layer = args.layer ? styleJob(args.layer, args, registry, styleSets, W, H) : null;
  return args.composite.map((id) => ({
    name: id, ...styleJob(id, args, registry, styleSets, W, H), outgoing, layer, compVert, compFrag, compUniforms, width: W, height: H,
  }));
}

// The screen effects against the flash depth (VisualSafety.hpp): each style at the user's 0 and at 1, then moved by the
// largest depth any modulation may add (kMaxEdgeGlowSwing, kMaxHalftoneSwing), measured as the frame's mean linear
// relative luminance (sRGB decoded, Rec. 709 weights: the WCAG measure). Fails when a change passes kMaxFlashDepth.
// Also prints the change of each effect at full (1.0) from 0, which the user's own slider may set: not a flash.
async function flashCheck(args, registry) {
  const safety = fs.readFileSync(path.join(ROOT, 'core', 'viz', 'modulation', 'VisualSafety.hpp'), 'utf8');
  const constant = (name) => {
    const m = safety.match(new RegExp(`constexpr float ${name} = ([0-9.]+)f;`));
    if (!m) throw new Error(`VisualSafety.hpp: no ${name}`);
    return Number(m[1]);
  };
  const depth = constant('kMaxFlashDepth');
  const swing = { edgeGlow: constant('kMaxEdgeGlowSwing'), halftone: constant('kMaxHalftoneSwing'),
    exposure: constant('kMaxExposureSwing'), filmic: constant('kMaxFilmicSwing'), sharpen: constant('kMaxSharpenSwing') };
  const cases = [
    ['edgeGlow', 0, swing.edgeGlow, true], ['edgeGlow', 1, 1 - swing.edgeGlow, true], ['edgeGlow', 0, 0.7, false], ['edgeGlow', 0, 1, false],
    ['halftone', 0, swing.halftone, true], ['halftone', 1, 1 - swing.halftone, true], ['halftone', 0, 0.5, true],
    ['halftone', 0.5, 1, true], ['halftone', 0, 1, false],
    ['exposure', 0, swing.exposure, true], ['exposure', 0, -swing.exposure, true], ['filmic', 0, swing.filmic, true],
    ['filmic', 1 - swing.filmic, 1, true], ['filmic', 0, 1, false], ['sharpen', 0, swing.sharpen, true], ['sharpen', 1 - swing.sharpen, 1, true],
  ];
  // --fx holds the details for every case (halftoneSize=0, the finest screen; edgeHue=0.5).
  const extra = Object.fromEntries(args.fx.map((kv) => { const [k, v] = kv.split('='); return [k, Number(v)]; }));
  const browser = await launch();
  let ok = true;
  const rows = [];
  try {
    const page = await browser.openPage(pathToFileURL(path.join(HERE, 'page.html')).href);
    const lum = async (fx) => {
      const out = {};
      for (const job of compositeJobs(args, registry, fx)) {
        const r = await page.call('__composite', job);
        if (r.error) throw new Error(`${job.name}: ${r.error}`);
        out[job.name] = r.meanLinear;
      }
      return out;
    };
    const cache = new Map();
    const at = async (fx) => {
      const key = JSON.stringify(fx);
      if (!cache.has(key)) cache.set(key, await lum(fx));
      return cache.get(key);
    };
    for (const [name, from, to, capped] of cases) {
      const a = await at({ ...extra, [name]: from }), b = await at({ ...extra, [name]: to });
      for (const id of Object.keys(a)) {
        const change = b[id] / Math.max(a[id], 1e-6) - 1;
        const over = capped && Math.abs(change) > depth;
        ok = ok && !over;
        rows.push(`${over ? 'OVER' : 'ok  '} ${id.padEnd(16)} ${name.padEnd(9)} ${from.toFixed(2)} -> ${to.toFixed(2)} ${capped ? 'swing' : 'user '} ` +
          `${a[id].toFixed(4)} -> ${b[id].toFixed(4)}  ${(change >= 0 ? '+' : '') + (100 * change).toFixed(1)}%`);
      }
    }
  } finally {
    await browser.close();
  }
  console.log(`flash depth ${(100 * depth).toFixed(0)}% of linear luminance; swings: ${Object.entries(swing).map(([k, v]) => `${k} ${v}`).join(", ")}` +
    (args.fx.length ? `; with ${args.fx.join(',')}` : '') + (args.set.length ? `; ${args.set.join(' ')}` : ''));
  for (const r of rows) console.log(r);
  process.exit(ok ? 0 : 1);
}

// ---- Endless zoom (--dive <style>) ------------------------------------------
//
// The style, then dive_frag.glsl over its picture (core/viz/passes/DivePass): --frames snapshots spread over
// one step of travel at --speed octaves a second (negative rises out), so the first and the one
// after the last are the same picture. --look <name>=<value> sets a Dive control (spacing, twist, aimX,
// aimY, shape, blend, fog, lens). Look at them in order: every copy only grows, none pops, no ridges.
function diveJob(args, registry) {
  const W = args.size, H = args.height ?? args.size;
  const quadVert = vertexFor('quad', registry);
  const file = path.join(SHADERS, `${args.dive}_frag.glsl`);
  if (!fs.existsSync(file)) throw new Error(`no such fragment style: ${args.dive}`);
  const styleFrag = resolveIncludes(fs.readFileSync(file, 'utf8'), registry);
  const diveFrag = fs.readFileSync(path.join(SHADERS, 'dive_frag.glsl'), 'utf8');
  const styleU = parseUniforms(styleFrag);
  const diveU = parseUniforms(diveFrag);
  const n = args.frames === 240 ? 8 : args.frames;
  const speed = args.speed ?? 0.3;
  const t0 = args.time ?? 37;
  // endless::tunnel::lookFor: the Dive category's params as dive_frag's uniforms.
  const d = { spacing: 1, twist: 0, aimX: 0, aimY: 0, shape: 0.5, blend: 0.75, fog: 0, lens: 0 };
  for (const kv of args.diveLook) {
    const [k, v] = kv.split('=');
    if (!(k in d)) throw new Error(`unknown --look ${k}; one of ${Object.keys(d).join(', ')}`);
    d[k] = Number(v);
  }
  const step = Math.min(Math.max(d.spacing, 0.5), 2);
  const shape = Math.pow(2, 1 + 2 * d.shape);
  const ax = Math.abs(d.aimX), ay = Math.abs(d.aimY), aspect = W / H;
  let reach = Math.pow(2, 1 / shape);
  if (d.twist !== 0) reach = Math.max(reach, Math.hypot((1 + ax) * aspect, 1 + ay) / Math.min((1 - ax) * aspect, 1 - ay));
  const fade = Math.max(d.blend * (1 - Math.pow(2, -step)), 0.004);
  const look = {
    uAspect: aspect, uInner: Math.ceil(5 / step), uBase: Math.max(1, Math.ceil(Math.log2(reach * 1.02 / (1 - fade)) / step)),
    uStep: step, uTwist: d.twist * Math.PI / 2, uCentre: [d.aimX, d.aimY], uShape: shape, uBlend: d.blend, uFog: 1.5 * d.fog,
    uLens: d.lens,
  };
  const frames = [];
  for (let i = 0; i < n; i++) {
    const travelled = i / n;
    const phase = speed >= 0 ? travelled : (1 - travelled) % 1;
    frames.push({
      style: plan(styleU, { ...SHADER_VALUES, uTime: t0 + travelled / Math.max(Math.abs(speed), 0.01) }, SHADER_TEXTURES, W, H),
      dive: plan(diveU, { uTexel: [1 / W, 1 / H], uPhase: phase, uMix: 1, ...look }, { uScene: 'style' }, W, H),
    });
  }
  return { vert: quadVert, styleVert: vertexFor(args.dive, registry), styleFrag, diveFrag, frames, width: W, height: H };
}

// ---- driving the page ------------------------------------------------------

function withKeywords(src, defines) {
  if (!defines.length) return src;
  const nl = src.indexOf('\n', src.indexOf('#version'));
  return `${src.slice(0, nl + 1)}${defines.map((d) => `#define ${d}\n`).join('')}${src.slice(nl + 1)}`;
}

// The lib_sound names, parsed out of the library: SND_X -> (uniform, flat slot).
function soundSlots() {
  const src = fs.readFileSync(path.join(SHADERS, 'lib_sound.glsl'), 'utf8');
  const lanes = { x: 0, y: 1, z: 2, w: 3 };
  const out = {};
  for (const m of src.matchAll(/^#define\s+(SND_\w+)\s+(uSound\w*)(?:\[(\d+)\])?\.([xyzw])\s*$/gm)) {
    out[m[1]] = { uniform: m[2], slot: (m[3] ? Number(m[3]) * 4 : 0) + lanes[m[4]] };
  }
  return out;
}

/** The sound frame `dt` seconds on: only its accumulated clocks (SND_*_TIME) move. */
function soundLater(sound, dt) {
  const out = [...sound];
  for (const [name, s] of Object.entries(soundSlots())) if (s.uniform === 'uSound' && name.endsWith('_TIME')) out[s.slot] += dt;
  return out;
}

function applyOverrides(values, args) {
  if (args.sound.length) {
    const slots = soundSlots();
    const arrays = { uSound: [...values.uSound], uSoundEvents: [...values.uSoundEvents], uSoundCounts: [...values.uSoundCounts] };
    for (const kv of args.sound) {
      const [name, val] = kv.split('=');
      const s = slots[name];
      if (!s) throw new Error(`no such sound slot: ${name}`);
      arrays[s.uniform][s.slot] = Number(val);
    }
    Object.assign(values, arrays);
  }
  for (const kv of args.set) {
    const [name, val] = kv.split('=');
    if (!(name in values)) throw new Error(`no such uniform: ${name}`);
    const nums = val.split(',').map(Number);
    values[name] = nums.length === 1 ? nums[0] : nums;
  }
}

// ---- The stills gate (--stills <tsv>) ----------------------------------------
//
// Every style through the sound engine's own output, not a hand-made groove: out/sound_frames.tsv
// (sound_rate_test --write) is every GeodeSoundFrame scalar at 60 fps over that test's 20 s synthetic song
// (verse, a build with a snare roll, a drop in a new key with four on the floor and sixteenth hats, a
// second of silence, the verse again). Its columns are matched to lib_sound's SND_* names by name, so a
// field added to one and not the other stops the run instead of shifting every slot after it.
//
// Two reads per style, written to one TSV for core/tests/visual_gate.cpp to judge:
//   stills  STILL_TIMES at --still-size: black and blown fractions (frameStats in page.html).
//   run     every golden frame from RUN_START to RUN_END (the end of the build into the drop, the most
//           strobe-prone stretch of the song), at --run-size, each boxed to visual_gate's kProbeGrid grid.
// Song seconds, not uTime: uTime runs at TIME_OFFSET + song time, so the clocks are past their start the
// way the default table's 37 is.
const STILL_TIMES = [4.0, 9.5, 12.0, 18.5]; // verse, build, drop, verse again after the silence
const RUN_START = 9.5;
const RUN_END = 12.0;
const TIME_OFFSET = 30.0;
// The held events' fall times (lib_sound: hard cut 2.5 s, surge 2 s, returned 2.5 s, note change 0.5 s).
const HELD = [['hardCut', 2.5], ['surge', 2.0], ['returned', 2.5], ['noteChange', 0.5]];

function probeGridSide() {
  const m = fs.readFileSync(VISUAL_GATE_CPP, 'utf8').match(/kProbeGrid\s*=\s*(\d+)/);
  if (!m) throw new Error(`no kProbeGrid in ${VISUAL_GATE_CPP}`);
  return Number(m[1]);
}

// The golden song as one sound frame per row, in lib_sound's uSound order, plus the CPU-held events and
// counts SoundUniforms uploads beside it (stepped here from the triggers, as ReactionState steps them).
function goldenSong() {
  const lines = fs.readFileSync(GOLDEN_SONG, 'utf8').split('\n').filter((l) => l.trim());
  const header = lines[0].split('\t');
  if (header[0] !== 't') throw new Error(`${GOLDEN_SONG} has no t column`);
  const slots = soundSlots();
  const order = header.slice(1).map((name) => {
    const snd = `SND_${name.replace(/([a-z0-9])([A-Z])/g, '$1_$2').toUpperCase()}`;
    const s = slots[snd];
    if (!s || s.uniform !== 'uSound') throw new Error(`golden column ${name} has no lib_sound slot ${snd}`);
    return s.slot;
  });
  if (order.length !== SOUND_SCALARS.length) {
    throw new Error(`golden song has ${order.length} scalars, lib_sound ${SOUND_SCALARS.length}: regenerate one of them`);
  }
  const col = (name) => header.indexOf(name) - 1;
  const held = HELD.map(([name, fall]) => ({ i: col(name), fall, v: 0, shown: [0, 0] }));
  const onsetI = col('onset'), cutI = col('hardCut');
  let onsets = 0, cuts = 0, last = 0;
  const sectionI = col('sectionId');
  const [stateI, barsI, phaseI] = ['sectionState', 'sectionBars', 'barPhase'].map(col);
  // core/viz/modulation/SoundBody's section, build, drop and climb: critically damped springs [x, v].
  const springs = [[0, 0], [0, 0], [0, 0], [0, 0]];
  const settle = (s, target, w, dt) => {
    const gap = s[0] - target, pull = s[1] + w * gap, ease = Math.exp(-w * dt);
    s[0] = target + (gap + pull * dt) * ease;
    s[1] = (s[1] - w * pull * dt) * ease;
    return s[0];
  };
  const ramp = (x) => { const c = Math.min(1, Math.max(0, x)); return c * c * (3 - 2 * c); };
  return lines.slice(1).map((line) => {
    const f = line.split('\t').map(Number);
    const t = f[0];
    const vals = f.slice(1);
    const dt = t - last;
    last = t;
    const sound = new Array(SOUND_SCALARS.length);
    order.forEach((slot, i) => { sound[slot] = vals[i]; });
    for (const h of held) h.v = Math.max(h.v - dt / h.fall, vals[h.i] > 0 ? 1 : 0, 0);
    if (vals[onsetI] > 0) onsets = (onsets + 1) % 4096;
    if (vals[cutI] > 0) cuts = (cuts + 1) % 4096;
    const builds = Math.round(vals[stateI]) === 2, drops = Math.round(vals[stateI]) === 3;
    const form = [
      settle(springs[0], vals[sectionI], 4, dt),
      settle(springs[1], builds ? 1 : 0, 7, dt),
      settle(springs[2], drops ? 1 - ramp((vals[barsI] + vals[phaseI] - 14) / 4) : 0, 7, dt),
      settle(springs[3], builds ? vals[barsI] + ramp(vals[phaseI] / 0.42) : 0, builds ? 30 : 5.5, dt),
    ];
    return { t, form, sound, events: held.map((h) => settle(h.shown, h.v, 22, dt)), counts: [onsets, cuts], snd: (name) => vals[col(name)] };
  });
}

// One frame's uniform values: the table, with everything the song moves taken from the song.
function songValues(row) {
  const t = TIME_OFFSET + row.t;
  return {
    ...SHADER_VALUES,
    uFlowPhase: 0.08 * t, uFlowTime: 0.08 * t,
    uTime: t, uSound: row.sound, uSoundEvents: row.events, uSoundCounts: row.counts,
    uSoundForm: row.form,
    uSoundTimeSped: [row.snd('bassTime'), row.snd('midTime'), row.snd('trebleTime')],
    uCamPos: [0, 0, t], uCamTravel: t,
  };
}

async function runStills(args, registry) {
  const song = goldenSong();
  const side = probeGridSide();
  const at = (t) => song[Math.min(song.length - 1, Math.max(0, Math.round(t * 60) - 1))];
  const textures = { ...SHADER_TEXTURES, uSoundTex: 'soundLive' };
  let ids = args.shaders.length ? args.shaders : shaderIds();
  if (args.shard) {
    const [k, n] = args.shard.split('/').map(Number);
    if (!(n >= 1 && k >= 1 && k <= n)) throw new Error(`bad --shard ${args.shard}: want k/n`);
    ids = ids.filter((_, i) => i % n === k - 1);
  }
  const runRows = song.filter((r) => r.t >= RUN_START - 1e-6 && r.t <= RUN_END + 1e-6);
  const lines = [`stills\t1\t${args.stillSize}\t${args.runSize}\t60\t${side}`];
  const browser = await launch();
  try {
    const page = await browser.openPage(pathToFileURL(path.join(HERE, 'page.html')).href);
    for (const id of ids) {
      const file = path.join(SHADERS, `${id}_frag.glsl`);
      if (!fs.existsSync(file)) throw new Error(`no such fragment style: ${id}`);
      const frag = resolveIncludes(fs.readFileSync(file, 'utf8'), registry);
      const uniforms = parseUniforms(frag);
      const frame = (row, size) => ({
        time: row.t,
        soundGain: Math.min(1.5, Math.max(0, row.snd('vol'))),
        roll: row.t * 7.0,
        uniforms: plan(uniforms, songValues(row), textures, size, size),
      });
      const started = Date.now();
      let r;
      try {
        // A uniform missing from the table is this style's failure (render), not the whole shard's.
        r = await page.call('__stills', {
          vert: vertexFor(id, registry), frag, side, png: !!args.out, stillSize: args.stillSize, runSize: args.runSize,
          stills: STILL_TIMES.map((t) => frame(at(t), args.stillSize)),
          frames: runRows.map((row) => frame(row, args.runSize)),
        });
      } catch (e) {
        r = { error: e.message };
      }
      const ms = Date.now() - started;
      if (r.error) {
        lines.push(`style\t${id}\terror\t${String(r.error).replace(/[\t\n]/g, ' ')}`);
        console.log(`FAIL ${id.padEnd(28)} ${r.error}`);
        continue;
      }
      lines.push(`style\t${id}\tok\t${ms}`);
      for (const s of r.stills) {
        lines.push(`still\t${s.time.toFixed(4)}\t${s.meanLuma.toFixed(4)}\t${s.maxLuma.toFixed(4)}\t${s.fracBlack.toFixed(4)}\t${s.fracBlown.toFixed(4)}`);
        if (args.out && s.png) {
          fs.mkdirSync(args.out, { recursive: true });
          fs.writeFileSync(path.join(args.out, `${id}_t${s.time.toFixed(1)}.png`), Buffer.from(s.png, 'base64'));
        }
      }
      for (const f of r.frames) lines.push(`frame\t${f.time.toFixed(4)}\t${f.grid}`);
      const worst = r.stills.reduce((w, s) => ({ black: Math.max(w.black, s.fracBlack), blown: Math.max(w.blown, s.fracBlown) }), { black: 0, blown: 0 });
      console.log(`ok   ${id.padEnd(28)} black<=${worst.black.toFixed(3)} blown<=${worst.blown.toFixed(3)} ${r.frames.length} frames ${ms} ms` +
        (r.glError ? ` glError ${r.glError}` : ''));
    }
    for (const line of page.drainConsole()) console.log(`  [page] ${line}`);
  } finally {
    await browser.close();
  }
  fs.mkdirSync(path.dirname(path.resolve(args.stills)), { recursive: true });
  fs.writeFileSync(args.stills, `${lines.join('\n')}\n`);
  console.log(`wrote ${ids.length} styles to ${args.stills}`);
}

// ---- Clips (--clips <dir>) ----------------------------------------------------
//
// One <style>.mp4 per --shader: the style drawn at --fps through the golden song from --from for --seconds. The default
// stretch is the end of the build, the whole drop (four on the floor at 141 BPM) and the start of the silence.
// The song's rows are 60 fps, so --fps is 60 or a whole division of it. A coarser clip skips rows, which loses a
// one-frame trigger; no style reads those (they read envelopes, clocks and the held events, stepped on every row).
//
// It is the style's own picture with every setting at its default. Not in it: the app's composite, modulation, feedback,
// transitions and camera moves, and a spectrum texture made from the song (uploadSoundLive is a stand-in).
async function runClips(args, registry) {
  const W = args.size, H = args.height ?? args.size, fps = args.fps;
  if (!args.shaders.length) throw new Error('--clips needs --shader <id>');
  if (!(fps >= 1 && Number.isInteger(60 / fps))) throw new Error(`--fps ${fps}: want 60 or a whole division of it`);
  if (W % 2 || H % 2) throw new Error(`--clips: ${W} x ${H} is not even, which the video format needs`);
  const song = goldenSong();
  const first = Math.max(0, Math.round(args.from * 60) - 1);
  const rows = song.slice(first, first + Math.round(args.seconds * 60)).filter((_, i) => i % (60 / fps) === 0);
  if (!rows.length) throw new Error(`--from ${args.from}: the song is ${song.at(-1).t} s long`);
  const textures = { ...SHADER_TEXTURES, uSoundTex: 'soundLive' };
  fs.mkdirSync(args.clips, { recursive: true });
  const browser = await launch();
  let allOk = true;
  try {
    const page = await browser.openPage(pathToFileURL(path.join(HERE, 'page.html')).href);
    for (const id of args.shaders) {
      const started = Date.now();
      const file = path.join(SHADERS, `${id}_frag.glsl`);
      const dest = path.join(args.clips, `${id}.mp4`);
      fs.rmSync(dest, { force: true });
      let enc = null;
      try {
        if (!fs.existsSync(file)) throw new Error('no such fragment style (only the SHADER kind draws here)');
        const frag = resolveIncludes(fs.readFileSync(file, 'utf8'), registry);
        const uniforms = parseUniforms(frag);
        const assets = uniforms.some((u) => SHADER_TEXTURES[u.name]?.startsWith('world_')) ? worldAssets() : undefined;
        const opened = await page.call('__clipOpen', { vert: vertexFor(id, registry), frag, assets, width: W, height: H });
        if (opened.error) throw new Error(opened.error);
        enc = spawn('ffmpeg', [
          '-v', 'error', '-y', '-f', 'rawvideo', '-pix_fmt', 'rgb0', '-s', `${W}x${H}`, '-r', String(fps), '-i', '-',
          '-vf', 'vflip', '-c:v', 'libx264', '-threads', '2', '-crf', '8', '-pix_fmt', 'yuv420p', dest,
        ], { stdio: ['pipe', 'inherit', 'inherit'] });
        const ended = once(enc, 'close');
        ended.catch(() => {});
        // A dead encoder is reported by its exit code below, not by the broken pipe.
        enc.stdin.on('error', () => {});
        for (const row of rows) {
          const r = await page.call('__clipFrame', {
            soundGain: Math.min(1.5, Math.max(0, row.snd('vol'))),
            roll: row.t * 7.0,
            uniforms: plan(uniforms, songValues(row), textures, W, H),
          });
          if (r.glError) throw new Error(`glError ${r.glError}`);
          if (enc.exitCode !== null) break;
          if (!enc.stdin.write(Buffer.from(r.rgba, 'base64'))) await Promise.race([once(enc.stdin, 'drain'), ended]);
        }
        enc.stdin.end();
        const [code] = await ended;
        if (code !== 0) throw new Error(`ffmpeg ended with ${code}`);
        console.log(`ok   ${id.padEnd(28)} ${rows.length} frames ${Date.now() - started} ms ${dest}`);
      } catch (e) {
        allOk = false;
        enc?.kill();
        fs.rmSync(dest, { force: true });
        console.log(`FAIL ${id.padEnd(28)} ${e.message}`);
      }
      await page.call('__clipClose');
    }
    for (const line of page.drainConsole()) console.log(`  [page] ${line}`);
  } finally {
    await browser.close();
  }
  process.exit(allOk ? 0 : 1);
}

function parseArgs(argv) {
  const a = {
    size: 240, height: null, shaders: [], all: false, list: false, fluidDisplay: false, out: null, time: null,
    liquid: null, dive: null, diveLook: [], speed: null, frames: 240, born: 1, bornStyle: null, age: 0, surface: 0, liquidity: 0.35, seed: 1, threeD: false,
    sound: [], set: [], stills: null, shard: null, stillSize: 96, runSize: 32, composite: [], compositeFrag: null, fx: [], transition: null, progress: 0.5, outgoing: null, layer: null,
    layerMix: 0.5, blend: 1, flash: false, clips: null, fps: 30, from: 9.5, seconds: 7,
  };
  for (let i = 0; i < argv.length; i++) {
    const v = argv[i];
    if (v === '--list') a.list = true;
    else if (v === '--all') a.all = true;
    else if (v === '--fluid-display') a.fluidDisplay = true;
    else if (v === '--shader') a.shaders.push(argv[++i]);
    else if (v === '--height') a.height = Number(argv[++i]);
    else if (v === '--size') a.size = Number(argv[++i]);
    else if (v === '--out') a.out = argv[++i];
    else if (v === '--time') a.time = Number(argv[++i]);
    else if (v === '--liquid') a.liquid = argv[++i];
    else if (v === '--dive') a.dive = argv[++i];
    else if (v === '--look') a.diveLook.push(argv[++i]);
    else if (v === '--speed') a.speed = Number(argv[++i]);
    else if (v === '--frames') a.frames = Number(argv[++i]);
    else if (v === '--born') a.born = Number(argv[++i]);
    else if (v === '--born-style') a.bornStyle = argv[++i];
    else if (v === '--age') a.age = Number(argv[++i]);
    else if (v === '--surface') a.surface = Number(argv[++i]);
    else if (v === '--liquidity') a.liquidity = Number(argv[++i]);
    else if (v === '--seed') a.seed = Number(argv[++i]);
    else if (v === '--3d') a.threeD = true;
    else if (v === '--sound') a.sound.push(...argv[++i].split(','));
    else if (v === '--set') a.set.push(argv[++i]);
    else if (v === '--stills') a.stills = argv[++i];
    else if (v === '--shard') a.shard = argv[++i];
    else if (v === '--still-size') a.stillSize = Number(argv[++i]);
    else if (v === '--run-size') a.runSize = Number(argv[++i]);
    else if (v === '--composite') a.composite.push(...argv[++i].split(','));
    else if (v === '--composite-frag') a.compositeFrag = argv[++i];
    else if (v === '--fx') a.fx.push(...argv[++i].split(','));
    else if (v === '--transition') a.transition = argv[++i];
    else if (v === '--progress') a.progress = Number(argv[++i]);
    else if (v === '--outgoing') a.outgoing = argv[++i];
    else if (v === '--layer') a.layer = argv[++i];
    else if (v === '--layer-mix') a.layerMix = Number(argv[++i]);
    else if (v === '--blend') a.blend = Number(argv[++i]);
    else if (v === '--flash') a.flash = true;
    else if (v === '--clips') a.clips = argv[++i];
    else if (v === '--fps') a.fps = Number(argv[++i]);
    else if (v === '--from') a.from = Number(argv[++i]);
    else if (v === '--seconds') a.seconds = Number(argv[++i]);
    else throw new Error(`unknown flag ${v}`);
  }
  return a;
}

function report(name, r) {
  const status = r.error ? 'FAIL' : 'ok  ';
  const stats = r.error
    ? r.error
    : `mean ${r.meanLuma.toFixed(3)} max ${r.maxLuma.toFixed(3)} black ${r.fracBlack.toFixed(3)} blown ${r.fracBlown.toFixed(3)}` +
      (r.glError ? ` glError ${r.glError}` : '') + (r.dropped.length ? ` dropped[${r.dropped.join(',')}]` : '') +
      ` link ${r.linkMs.toFixed(0)} ms first ${r.firstDrawMs.toFixed(0)} ms draw ${r.drawMs.toFixed(1)} ms` +
      (r.moved === undefined ? '' : ` moved ${r.moved.toFixed(4)}`);
  console.log(`${status} ${name.padEnd(28)} ${stats}`);
  return !r.error;
}

// --all: what each style costs here, dearest first, then each family's medians. A report, never a verdict.
function costTable(rows) {
  const median = (xs) => { const s = [...xs].sort((a, b) => a - b); return s[Math.floor(s.length / 2)]; };
  const line = (name, n, r) =>
    `${name.padEnd(28)} ${String(n).padStart(4)} ${r.link.toFixed(0).padStart(8)} ${r.first.toFixed(0).padStart(9)} ${r.draw.toFixed(1).padStart(8)} ${String(r.bytes).padStart(8)} ${r.moved.toFixed(4).padStart(8)}`;
  const head = `${'style'.padEnd(28)} ${'n'.padStart(4)} ${'link ms'.padStart(8)} ${'first ms'.padStart(9)} ${'draw ms'.padStart(8)} ${'bytes'.padStart(8)} ${'moved/s'.padStart(8)}`;
  console.log(`\ncost per style, by link + first draw\n${head}`);
  for (const r of [...rows].sort((a, b) => b.link + b.first - a.link - a.first)) console.log(line(r.name, 1, r));
  const groups = new Map();
  for (const r of rows) {
    const key = r.name.split('_')[0];
    groups.set(key, [...(groups.get(key) ?? []), r]);
  }
  const families = [...groups].filter(([, g]) => g.length >= 5).map(([key, g]) => ({
    name: key, n: g.length, link: median(g.map((r) => r.link)), first: median(g.map((r) => r.first)),
    draw: median(g.map((r) => r.draw)), bytes: median(g.map((r) => r.bytes)), moved: median(g.map((r) => r.moved)),
  }));
  console.log(`\nfamily medians, by draw\n${head}`);
  for (const f of families.sort((a, b) => b.draw - a.draw)) console.log(line(f.name, f.n, f));
}

async function main() {
  const args = parseArgs(process.argv.slice(2));
  const registry = parseIncludeRegistry();
  const ids = shaderIds();
  if (args.list) {
    console.log(ids.join('\n'));
    return;
  }
  if (args.stills) {
    await runStills(args, registry);
    return;
  }
  if (args.clips) {
    await runClips(args, registry);
    return;
  }
  if (args.dive) {
    const job = diveJob(args, registry);
    const browser = await launch();
    try {
      const page = await browser.openPage(pathToFileURL(path.join(HERE, 'page.html')).href);
      const r = await page.call('__dive', job);
      for (const line of page.drainConsole()) console.log(`  [page] ${line}`);
      if (r.error) {
        console.log(`FAIL dive ${args.dive}: ${r.error}`);
        process.exit(1);
      }
      const dir = args.out ?? path.join(HERE, 'out', `dive_${args.dive}`);
      fs.mkdirSync(dir, { recursive: true });
      r.frames.forEach((png, i) => fs.writeFileSync(path.join(dir, `f${String(i).padStart(2, '0')}.png`), Buffer.from(png, 'base64')));
      console.log(`ok   dive ${args.dive}: wrote ${r.frames.length} frames of one octave to ${dir} (glError ${r.glError})`);
    } finally {
      await browser.close();
    }
    return;
  }
  if (args.composite.length && args.flash) {
    await flashCheck(args, registry);
    return;
  }
  if (args.composite.length) {
    const jobs = compositeJobs(args, registry);
    const browser = await launch();
    let allOk = true;
    try {
      const page = await browser.openPage(pathToFileURL(path.join(HERE, 'page.html')).href);
      for (const job of jobs) {
        const r = await page.call('__composite', job);
        allOk = report(`composite ${job.name}`, r) && allOk;
        if (args.out && r.png) {
          fs.mkdirSync(args.out, { recursive: true });
          fs.writeFileSync(path.join(args.out, `${job.name}.png`), Buffer.from(r.png, 'base64'));
        }
      }
      for (const line of page.drainConsole()) console.log(`  [page] ${line}`);
    } finally {
      await browser.close();
    }
    process.exit(allOk ? 0 : 1);
  }
  if (args.liquid) {
    const job = liquidJobs(args, registry);
    const browser = await launch();
    try {
      const page = await browser.openPage(pathToFileURL(path.join(HERE, 'page.html')).href);
      const r = await page.call('__liquid', job);
      for (const line of page.drainConsole()) console.log(`  [page] ${line}`);
      if (r.error) {
        console.log(`FAIL liquid ${args.liquid}: ${r.error}`);
        process.exit(1);
      }
      console.log(`ok   liquid ${args.liquid} (${job.frames.length} frames, half-float liquid ${r.half}, glError ${r.glError})`);
      const dir = args.out ?? path.join(HERE, 'out', `liquid_${args.liquid}`);
      fs.mkdirSync(dir, { recursive: true });
      for (const f of r.frames) fs.writeFileSync(path.join(dir, `f${String(f.index).padStart(4, '0')}.png`), Buffer.from(f.png, 'base64'));
      console.log(`     wrote ${r.frames.length} snapshots to ${dir}`);
    } finally {
      await browser.close();
    }
    return;
  }
  const jobs = [];
  const targets = args.all ? ids : args.shaders;
  for (const id of targets) {
    const file = path.join(SHADERS, `${id}_frag.glsl`);
    if (!fs.existsSync(file)) throw new Error(`no such fragment style: ${id}`);
    const frag = resolveIncludes(fs.readFileSync(file, 'utf8'), registry);
    const values = { ...SHADER_VALUES };
    if (args.time !== null) values.uTime = args.time;
    applyOverrides(values, args);
    const uniforms = plan(parseUniforms(frag), values, SHADER_TEXTURES, args.size, args.height ?? args.size);
    const assets = uniforms.some((u) => u.texture && u.texture.startsWith('world_')) ? worldAssets() : undefined;
    // One second of music later at the default Speed (1) and Fly speed (0.5 x CameraRig's 1.6 units a second).
    const dt = 1, fly = 0.8;
    const later = args.all
      ? plan(parseUniforms(frag), {
          ...values, uTime: values.uTime + dt, uFlowPhase: values.uFlowPhase + 0.08 * dt, uFlowTime: values.uFlowTime + 0.08 * dt,
          uSoundTimeSped: values.uSoundTimeSped.map((v) => v + dt), uSound: soundLater(values.uSound, dt),
          uCamPos: [values.uCamPos[0], values.uCamPos[1], values.uCamPos[2] + fly], uCamTravel: values.uCamTravel + fly,
        }, SHADER_TEXTURES, args.size, args.height ?? args.size).filter((u) => !u.texture)
      : undefined;
    jobs.push({ name: id, vert: vertexFor(id, registry), frag, uniforms, assets, later });
  }
  if (args.fluidDisplay) {
    const vert = fs.readFileSync(path.join(SHADERS, 'fluid_base_vert.glsl'), 'utf8');
    const src = fs.readFileSync(path.join(SHADERS, 'fluid_display_frag.glsl'), 'utf8');
    const looks = fluidLookCount();
    for (let look = 0; look < looks; look++) {
      for (let flags = 0; flags < 8; flags++) {
        const defines = [`LOOK ${look}`];
        if (flags & 1) defines.push('SHADING');
        if (flags & 2) defines.push('BLOOM');
        if (flags & 4) defines.push('SUNRAYS');
        const frag = withKeywords(src, defines);
        const vertUniforms = parseUniforms(vert);
        jobs.push({
          name: `fluid_display L${look} f${flags}`,
          vert,
          frag,
          uniforms: plan([...vertUniforms, ...parseUniforms(frag)], FLUID_VALUES, FLUID_TEXTURES, args.size, args.size),
        });
      }
    }
  }
  if (!jobs.length) throw new Error('nothing to do: --shader <id>, --all or --fluid-display');

  const browser = await launch();
  let allOk = true;
  const costs = [];
  try {
    const page = await browser.openPage(pathToFileURL(path.join(HERE, 'page.html')).href);
    for (const job of jobs) {
      const r = await page.call('__render', { ...job, width: args.size, height: args.height ?? args.size });
      allOk = report(job.name, r) && allOk;
      if (!r.error) costs.push({ name: job.name, link: r.linkMs, first: r.firstDrawMs, draw: r.drawMs, bytes: job.frag.length, moved: r.moved ?? 0 });
      if (args.out && r.png) {
        const dest = jobs.length === 1 ? args.out : path.join(args.out, `${job.name.replace(/[^\w]+/g, '_')}.png`);
        fs.mkdirSync(path.dirname(dest), { recursive: true });
        fs.writeFileSync(dest, Buffer.from(r.png, 'base64'));
      }
    }
    for (const line of page.drainConsole()) console.log(`  [page] ${line}`);
  } finally {
    await browser.close();
  }
  if (args.all) costTable(costs);
  process.exit(allOk ? 0 : 1);
}

main().catch((e) => {
  console.error(e.message);
  process.exit(2);
});
