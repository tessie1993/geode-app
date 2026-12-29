#!/usr/bin/env python3
"""Writes the sources of the particle effects in app/src/main/assets/effects: <name>.efkproj for each <name>.efk.

A style picks them by name in its links file (docs/sound-nodes.md, "Particles"). Each is one puff, as core/viz/sparks throws
it: a few sparks born together. How many puffs come, where, how fast, how large and how long is the style's, so a puff is
small and plain. The place it comes off is the origin and the way it sets out is +Y. One unit is the usual distance of the
scene before the eye, one frame 1/60 s.

  tools/effects/export.sh <the folder of Effekseer 1.80.8 for Linux>

writes and exports them all. spark.png is no file: core/viz/sparks draws the sparks itself. The way a sprite turns says how
(SparkBursts.hpp, Shape): STREAK, SPLINTER, MOTE or BUBBLE below.

The .efkproj files also open in the free Effekseer editor (https://effekseer.github.io, tag 1808) to try other values. Numbers
changed there are lost when this script runs again.
"""
import pathlib

MOTE, SPLINTER, BUBBLE, STREAK = 0, 2, 3, 4


def tag(name, inner):
    return f"<{name}>{inner}</{name}>"


def ranged(centre, spread=0):
    return tag("Center", centre) + tag("Max", centre + spread) + tag("Min", centre - spread)


def xyz(x, y, z):
    return "".join(tag(n, ranged(*v)) for n, v in zip("XYZ", (x, y, z)))


def rgba(*v):
    return "".join(tag(n, ranged(c)) for n, c in zip("RGBA", v))


def node(name, count, life, start, speed, size, corners, colours, billboard, gravity=0, swirl=0, drag=0.035, eddies=6, turn=""):
    """`corners`: half width and half length. `colours`: born and dying, the scene's tint multiplies both.
    `swirl`: how strongly eddies carry it off its way, `eddies` of them to a unit."""
    w, h = corners
    corner = lambda n, x, y: tag(f"Position_Fixed_{n}", tag("X", x) + tag("Y", y))
    return tag("Node", tag("Name", name)
        + tag("CommonValues", tag("MaxGeneration", tag("Value", count) + tag("Infinite", "False"))
              + tag("LocationEffectType", 1) + tag("RotationEffectType", 1) + tag("ScaleEffectType", 1)
              + tag("Life", ranged(*life)) + tag("Generation", tag("GenerationTime", ranged(0.01))))
        + tag("LocationValues", tag("Type", 1) + tag("PVA", tag("Location", xyz(*start)) + tag("Velocity", xyz(*speed))))
        + turn
        + tag("ScalingValues", tag("Type", 4) + tag("SingleEasing", tag("Start", ranged(*size[0])) + tag("End", ranged(*size[1]))))
        + tag("LocationAbsValues", tag("LocalForceField1", tag("Type", 8) + tag("Gravity", tag("Gravity", tag("X", 0) + tag("Y", gravity) + tag("Z", 0))))
              + tag("LocalForceField2", tag("Type", 7) + tag("Power", drag))
              + tag("LocalForceField3", tag("Type", 1) + tag("Power", swirl) + tag("Turbulence", tag("FieldScale", eddies) + tag("Seed", 3))))
        + tag("RendererCommonValues", tag("ColorTexture", "spark.png") + tag("AlphaBlend", 2) + tag("ZTest", "True") + tag("ZWrite", "False"))
        + tag("DrawingValues", tag("Type", 2)
              + tag("ColorAll", tag("Type", 2) + tag("Easing", tag("Start", rgba(*colours[0])) + tag("End", rgba(*colours[1]))))
              + tag("Sprite", tag("Billboard", billboard) + tag("Position", 1) + corner("LL", -w, -h) + corner("LR", w, -h) + corner("UL", -w, h) + corner("UR", w, h)))
        + tag("Children", ""))


WARM = ((255, 250, 238, 255), (255, 130, 50, 0))
COOL = ((235, 245, 255, 255), (150, 190, 255, 0))
OWN = ((255, 255, 255, 255), (255, 255, 255, 255))   # the picture's own colour; core/viz/sparks fades motes and bubbles in and out
tumble = tag("RotationValues", tag("Type", 1) + tag("PVA", tag("Rotation", xyz((0, 180), (0, 180), (0, 180)))
             + tag("Velocity", xyz((0, 11), (0, 14), (0, 6)))))

EFFECTS = {
    # Thin and hot, along the way they fly, soon gone.
    "streaks": node("Streaks", 3, (36, 16), ((0, 0.012), (0, 0.004), (0, 0.012)), ((0, 0.0150), (0.0165, 0.0105), (0, 0.0150)),
                    ((1.0, 0.45), (0.15,)), (0.0048, 0.040), WARM, STREAK, gravity=-0.00036, swirl=0.0006),
    # Pieces of the surface itself: slower, longer lived, each turning so that it glints and goes out and glints.
    "splinters": node("Splinters", 2, (70, 24), ((0, 0.016), (0, 0.006), (0, 0.016)), ((0, 0.0090), (0.0105, 0.0060), (0, 0.0090)),
                      ((1.0, 0.5), (0.15,)), (0.0115, 0.0270), COOL, SPLINTER, gravity=-0.00026, swirl=0.0009, turn=tumble),
    # Dust in light: it hardly weighs anything, so the air has it at once.
    "motes": node("Motes", 1, (150, 70), ((0, 0.010), (0, 0.004), (0, 0.010)), ((0, 0.0030), (0.0042, 0.0026), (0, 0.0030)),
                  ((1.0, 0.55), (0.5, 0.2)), (0.036, 0.036), OWN, MOTE, swirl=0.00022, drag=0.02, eddies=3),
    # They grow as they rise.
    "bubbles": node("Bubbles", 1, (170, 60), ((0, 0.014), (0, 0.004), (0, 0.014)), ((0, 0.0022), (0.0030, 0.0018), (0, 0.0022)),
                    ((0.35, 0.15), (1.2, 0.45)), (0.030, 0.030), OWN, BUBBLE, gravity=0.00002, swirl=0.00012, drag=0.02, eddies=2),
    # Grains thrown off something that shakes: they jump and fall back.
    "grains": node("Grains", 3, (60, 20), ((0, 0.010), (0, 0.002), (0, 0.010)), ((0, 0.0060), (0.0190, 0.0080), (0, 0.0060)),
                   ((1.0, 0.5), (0.6,)), (0.017, 0.017), OWN, MOTE, gravity=-0.00050, swirl=0.0001, drag=0.01),
}

for name, nodes in EFFECTS.items():
    out = pathlib.Path(__file__).with_name(name + ".efkproj")
    out.write_text('<?xml version="1.0" encoding="utf-8"?>\n' + tag("EffekseerProject",
        tag("Root", tag("Name", "Root") + tag("Children", nodes))
        + tag("ToolVersion", "1.80") + tag("Version", 3) + tag("StartFrame", 0) + tag("EndFrame", 90) + tag("IsLoop", "True"))
        .replace("><", ">\n<") + "\n", encoding="utf-8")
    print(out)
