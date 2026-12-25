// The built-in palettes, read by viz/params/Params (SceneParams::palettes()). Define GEODE_CLASSIC, include, undef.
//
// GEODE_CLASSIC(id, name, base, range): the cosine hue ramps in the `palette` index order looks were saved by.
// Rows 12..20 (Royal .. Yellow) are retired (SceneParams::kListedPalettes): kept, never moved, so a saved index
// still draws, but no roll deals them.
GEODE_CLASSIC("spectrum", "Spectrum", 0.0f, 1.0f)
GEODE_CLASSIC("neon", "Neon", 0.5f, 0.45f)
GEODE_CLASSIC("fire", "Fire", 0.0f, 0.14f)
GEODE_CLASSIC("ocean", "Ocean", 0.5f, 0.2f)
GEODE_CLASSIC("mono", "Mono", 0.6f, 0.02f)
GEODE_CLASSIC("candy", "Candy", 0.85f, 0.5f)
GEODE_CLASSIC("forest", "Forest", 0.33f, 0.18f)
GEODE_CLASSIC("aurora", "Aurora", 0.45f, 0.7f)
GEODE_CLASSIC("sunset", "Sunset", 0.05f, 0.3f)
GEODE_CLASSIC("ice", "Ice", 0.55f, 0.15f)
GEODE_CLASSIC("vapor", "Vapor", 0.78f, 0.35f)
GEODE_CLASSIC("toxic", "Toxic", 0.25f, 0.25f)
// Retired from here to row 20.
GEODE_CLASSIC("royal", "Royal", 0.7f, 0.25f)
GEODE_CLASSIC("blush", "Blush", 0.93f, 0.12f)
GEODE_CLASSIC("copper", "Copper", 0.07f, 0.1f)
GEODE_CLASSIC("mint", "Mint", 0.4f, 0.12f)
GEODE_CLASSIC("galaxy", "Galaxy", 0.65f, 0.5f)
GEODE_CLASSIC("cherry", "Cherry", 0.97f, 0.08f)
GEODE_CLASSIC("cyan", "Cyan", 0.5f, 0.08f)
GEODE_CLASSIC("magenta", "Magenta", 0.833f, 0.08f)
GEODE_CLASSIC("yellow", "Yellow", 0.167f, 0.08f)
