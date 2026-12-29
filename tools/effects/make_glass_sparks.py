#!/usr/bin/env python3
"""Writes glass_sparks.efkproj, the source of app/src/main/assets/effects/glass_sparks.efk.

One burst, as core/viz/sparks/SparkLayer plays it: the place it comes off is the origin and the way off
the surface is +Y. One unit is the usual distance of the scene in front of the eye, one frame 1/60 s.

  python3 tools/effects/make_glass_sparks.py
  cp tools/effects/glass_sparks.efkproj /tmp/ && cd /tmp && Effekseer -cui -in /tmp/glass_sparks.efkproj -e /tmp/glass_sparks.efk

and copy the .efk over the app's. Both files stand in one directory then: the export writes the way from one to the other
into it. spark.png is no file: SparkLayer draws the sparks itself and only the shape of the corners counts.

The .efkproj also opens in the free Effekseer editor (https://effekseer.github.io, tag 1808) to try other values;
export it from there with File > Export. Numbers changed there are lost when this script runs again.
"""
import pathlib


def tag(name, inner):
    return f"<{name}>{inner}</{name}>"


def ranged(centre, spread=0):
    return tag("Center", centre) + tag("Max", centre + spread) + tag("Min", centre - spread)


def xyz(x, y, z):
    return "".join(tag(n, ranged(*v)) for n, v in zip("XYZ", (x, y, z)))


def rgba(*v):
    return "".join(tag(n, ranged(c)) for n, c in zip("RGBA", v))


def node(name, count, every, life, start, speed, size, corners, colours, billboard, gravity, swirl, turn=""):
    """`corners`: half width and half length. `colours`: born and dying, the scene's tint multiplies both.
    `swirl`: how strongly eddies about a sixth of a unit across carry it off its way."""
    w, h = corners
    corner = lambda n, x, y: tag(f"Position_Fixed_{n}", tag("X", x) + tag("Y", y))
    return tag("Node", tag("Name", name)
        + tag("CommonValues", tag("MaxGeneration", tag("Value", count) + tag("Infinite", "False"))
              + tag("LocationEffectType", 1) + tag("RotationEffectType", 1) + tag("ScaleEffectType", 1)
              + tag("Life", ranged(*life)) + tag("Generation", tag("GenerationTime", ranged(every))))
        + tag("LocationValues", tag("Type", 1) + tag("PVA", tag("Location", xyz(*start)) + tag("Velocity", xyz(*speed))))
        + turn
        + tag("ScalingValues", tag("Type", 4) + tag("SingleEasing", tag("Start", ranged(*size)) + tag("End", ranged(0.15))))
        + tag("LocationAbsValues", tag("LocalForceField1", tag("Type", 8) + tag("Gravity", tag("Gravity", tag("X", 0) + tag("Y", gravity) + tag("Z", 0))))
              + tag("LocalForceField2", tag("Type", 7) + tag("Power", 0.035))
              + tag("LocalForceField3", tag("Type", 1) + tag("Power", swirl) + tag("Turbulence", tag("FieldScale", 6) + tag("Seed", 3))))
        + tag("RendererCommonValues", tag("ColorTexture", "spark.png") + tag("AlphaBlend", 2) + tag("ZTest", "True") + tag("ZWrite", "False"))
        + tag("DrawingValues", tag("Type", 2)
              + tag("ColorAll", tag("Type", 2) + tag("Easing", tag("Start", rgba(*colours[0])) + tag("End", rgba(*colours[1]))))
              + tag("Sprite", tag("Billboard", billboard) + tag("Position", 1) + corner("LL", -w, -h) + corner("LR", w, -h) + corner("UL", -w, h) + corner("UR", w, h)))
        + tag("Children", ""))


# Thin streaks along the way they fly: most of the burst.
streaks = node("Streaks", 26, 0.30, (36, 16), ((0, 0.012), (0, 0.004), (0, 0.012)), ((0, 0.0150), (0.0165, 0.0105), (0, 0.0150)),
               (1.0, 0.45), (0.0048, 0.040), ((255, 250, 238, 255), (255, 130, 50, 0)), 4, -0.00036, 0.0006)
# Splinters of the glass itself: slower, longer lived, each turning so that it glints and goes out and glints.
tumble = tag("RotationValues", tag("Type", 1) + tag("PVA", tag("Rotation", xyz((0, 180), (0, 180), (0, 180)))
             + tag("Velocity", xyz((0, 11), (0, 14), (0, 6)))))
splinters = node("Splinters", 11, 0.5, (70, 24), ((0, 0.016), (0, 0.006), (0, 0.016)), ((0, 0.0090), (0.0105, 0.0060), (0, 0.0090)),
                 (1.0, 0.5), (0.0115, 0.0270), ((235, 245, 255, 255), (150, 190, 255, 0)), 2, -0.00026, 0.0009, tumble)

out = pathlib.Path(__file__).with_name("glass_sparks.efkproj")
out.write_text('<?xml version="1.0" encoding="utf-8"?>\n' + tag("EffekseerProject",
    tag("Root", tag("Name", "Root") + tag("Children", streaks + splinters))
    + tag("ToolVersion", "1.80") + tag("Version", 3) + tag("StartFrame", 0) + tag("EndFrame", 90) + tag("IsLoop", "True"))
    .replace("><", ">\n<") + "\n", encoding="utf-8")
print(out)
