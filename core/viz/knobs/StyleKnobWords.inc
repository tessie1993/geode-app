// What the knobs of the graphs in app/src/main/assets/sound_nodes/knobs mean. Their own names are the labels in the graphs,
// or the style's in StyleKnobNames.inc.
//
// X(graph, knob id, Sound or Look, plain meaning, one-line caption). A row with no graph is for every graph that has no row
// of its own for that knob. A caption left empty is the style's own (StyleKnobNames.inc).
#define GEODE_KNOB_WORDS(X) \
    X("", "music", Sound, "Music", "How strongly the whole picture follows the song.") \
    X("", "speed", Look, "Speed", "How fast everything moves.") \
    X("", "colour", Look, "Colour", "Turns every colour to another one.") \
    X("", "distance", Look, "Distance", "From far off to close up.") \
    X("", "spread", Look, "Colour spread", "From one colour to the whole palette.") \
    X("", "hits", Sound, "Hits", "How hard each kick strikes the picture.") \
    X("six_knobs", "detail", Look, "Detail", "") \
    X("six_knobs", "movement", Look, "Movement", "") \
    X("six_knobs", "amount", Look, "Amount", "") \
    X("six_knobs_light", "detail", Look, "Detail", "") \
    X("six_knobs_light", "movement", Look, "Movement", "") \
    X("six_knobs_light", "amount", Look, "Amount", "") \
    X("life", "outline", Look, "Line thickness", "From fine lines round the living shapes to thick ones.") \
    X("life", "flow", Look, "Movement", "How far the surface bends and flows.") \
    X("life", "colour", Look, "Colour", "Turns the colours of the living shapes.") \
    X("life", "glow", Look, "Glow", "How far light spreads from the living shapes.") \
    X("silk", "trails", Look, "Trails", "How long each thread stays on the screen.") \
    X("silk", "ripple", Look, "Movement", "Bends the threads like silk in water.") \
    X("acid", "melt", Look, "Melting", "How far the picture runs like wet paint.") \
    X("acid", "twist", Look, "Twist", "Winds the picture round its middle, either way.") \
    X("mycelium", "wander", Look, "Movement", "From straight paths to paths that wander.") \
    X("mycelium", "glow", Look, "Glow", "Light spills out of the bright parts.") \
    X("cymatics", "ring", Sound, "Ringing", "How long the plate rings after each sound.") \
    X("cymatics", "size", Look, "Size", "From a few large shapes to many small ones.") \
    X("cymatics", "lines", Look, "Lines", "How strong and bright the lines are.") \
    X("cymatics", "shimmer", Look, "Shimmer", "How much the surface shines like a soap film.") \
    X("cymatics", "fill", Look, "Fill", "From bare lines to a filled surface.") \
    X("fluid", "splash", Sound, "Hits", "How hard each hit throws the ink.") \
    X("fluid", "swirl", Look, "Movement", "From calm drifts to tight whirls.") \
    X("fluid", "ink", Look, "Fading", "How long the ink stays before it fades.") \
    X("fluid", "glow", Look, "Glow", "How much light spreads from the ink.") \
    X("fluid", "drop", Look, "Size", "From fine jets to broad clouds.") \
    X("curl_flow", "size", Look, "Size", "From fine dust to big sparks.") \
    X("curl_flow", "trails", Look, "Trails", "How long the path behind each speck stays.") \
    X("curl_flow", "glow", Look, "Glow", "Light spills out of the crowd of specks.") \
    X("curl_flow", "wildness", Look, "Roughness", "From smooth streams to a wild swarm.") \
    X("pool", "hits", Sound, "Hits", "How hard each kick strikes the water.") \
    X("pool", "chop", Look, "Waves", "From still water to a rough surface.") \
    X("pool", "depth", Look, "Depth", "From shallow water to deep.") \
    X("pool", "colour", Look, "Colour", "Turns the colours of the water and tiles.") \
    X("pool", "tilt", Look, "Viewing angle", "From a slanting view of the water to one straight down.") \
    X("morph_world", "hits", Sound, "Hits", "How far each kick changes the shapes.") \
    X("morph_world", "shape", Look, "Shape", "Melts the shapes from one form into the next.") \
    X("morph_world", "bend", Look, "Movement", "How far the space around you bends.") \
    X("morph_world", "restless", Look, "Roughness", "From smooth surfaces to rough, restless ones.") \
    X("morph_world", "view", Look, "Width", "From a narrow view to a very wide one.")

// Where a knob of one style does something else than its place says: X(style id, k, plain meaning), k as in
// StyleKnobNames.inc.
#define GEODE_KNOB_PLAIN_MEANINGS(X) \
    X("tunnel", 2, "Light") \
    X("tunnel", 3, "Shape") \
    X("tunnel", 4, "Far light") \
    X("plasma", 3, "Shape") \
    X("plasma", 4, "Light") \
    X("bars", 3, "Shape") \
    X("bars", 5, "Clear air") \
    X("ring", 1, "Thickness") \
    X("ring", 3, "Tilt") \
    X("scope", 2, "Shape") \
    X("scope", 3, "Height") \
    X("scope", 4, "Light") \
    X("liss", 3, "Width") \
    X("liss", 4, "Shape") \
    X("warp", 1, "Thickness") \
    X("warp", 2, "Length") \
    X("warp", 3, "Up or down") \
    X("grid", 1, "Thickness") \
    X("grid", 3, "Up or down") \
    X("grid", 5, "Clear air") \
    X("voronoi", 5, "Depth") \
    X("metaballs", 1, "Shine") \
    X("ripples", 3, "Size") \
    X("ripples", 4, "Light") \
    X("ripples", 5, "Clear air") \
    X("starfield", 3, "Up or down") \
    X("starfield", 4, "Light") \
    X("starfield", 5, "Clear air") \
    X("waves", 2, "Light") \
    X("waves", 3, "Shape") \
    X("aurora", 3, "Height") \
    X("aurora", 4, "Length") \
    X("winter", 3, "Height") \
    X("winter", 5, "Clear air") \
    X("rod_tunnel", 4, "Shape") \
    X("neon_tiles", 4, "Openness") \
    X("chroma_orb", 4, "Openness") \
    X("merkaba_grid", 5, "Size") \
    X("blacklight_bloom", 4, "Shape") \
    X("blacklight_bloom", 5, "Depth") \
    X("fractal_temple", 5, "Shape") \
    X("neon_city", 5, "Height") \
    X("fractal_dive", 5, "Shape") \
    X("aurora_ocean", 3, "Height") \
    X("aurora_ocean", 4, "Light") \
    X("spectrum_terrain", 3, "Number") \
    X("spectrum_terrain", 4, "Hill height") \
    X("outrun_drive", 3, "Material") \
    X("outrun_drive", 5, "Shape") \
    X("menger_core", 4, "Openness") \
    X("gyroid_cavern", 4, "Shape") \
    X("ringed_planet", 4, "Light") \
    X("ribbon_storm", 4, "Shape") \
    X("prism_rain", 5, "Shape") \
    X("supershape", 4, "Shape") \
    X("black_hole", 4, "Spin") \
    X("hex_hive", 4, "Openness") \
    X("hex_hive", 5, "Shape") \
    X("mandelbox_cathedral", 4, "Openness") \
    X("arbor_coral", 4, "Shape") \
    X("arbor_frost", 4, "Shape") \
    X("arbor_canopy", 4, "Shape") \
    X("bulb_julia", 4, "Shape") \
    X("bulb_lotus", 4, "Openness") \
    X("bulb_ink", 4, "Openness") \
    X("bulb_cavern", 5, "Shape") \
    X("bulb_prism", 4, "Shape") \
    X("bulb_contour", 4, "Openness") \
    X("bulb_chrome", 4, "Shape") \
    X("bulb_hybrid", 4, "Shape") \
    X("chrys_phyllo", 5, "Shape") \
    X("chrys_dahlia", 4, "Shape") \
    X("chrys_lotus", 5, "Height") \
    X("chrys_meadow", 5, "Depth") \
    X("chrys_ink", 5, "Depth") \
    X("chrys_neon", 3, "Material") \
    X("chrys_neon", 5, "Shape") \
    X("lucid_spiral", 5, "Shape") \
    X("lucid_disc", 4, "Shape") \
    X("lucid_disc", 5, "Viewing angle") \
    X("lucid_hive", 4, "Openness") \
    X("lucid_ink", 4, "Shape") \
    X("lucid_mirror", 4, "Shape") \
    X("lucid_petal", 4, "Openness") \
    X("lucid_lattice", 4, "Shape") \
    X("dive_jewel", 4, "Shape") \
    X("dive_helix", 4, "Openness") \
    X("dive_neon", 4, "Openness") \
    X("dive_cycle", 5, "Size") \
    X("glass_prism", 4, "Openness") \
    X("glass_bubbles", 4, "Openness") \
    X("glass_marble", 4, "Openness") \
    X("glass_marble", 5, "Viewing angle") \
    X("glass_caustic", 4, "Shape") \
    X("glass_cubes", 4, "Shape") \
    X("glass_gem", 4, "Shape") \
    X("glass_ice", 4, "Shape") \
    X("glass_knot", 4, "Shape") \
    X("nebula_dust", 3, "Material") \
    X("nebula_dust", 4, "Shape") \
    X("nebula_spiral", 4, "Shape") \
    X("nebula_veil", 4, "Shape") \
    X("nebula_pulsar", 4, "Shape") \
    X("nebula_cluster", 4, "Openness") \
    X("nebula_nova", 4, "Shape") \
    X("nebula_nova", 5, "Size") \
    X("nebula_horizon", 4, "Tilt") \
    X("nebula_pillars", 1, "Openness") \
    X("nebula_pillars", 4, "Shape") \
    X("nebula_flight", 4, "Shape") \
    X("nebula_storm", 5, "Shape") \
    X("nebula_web", 5, "Size") \
    X("terra_ridge", 4, "Openness") \
    X("terra_ridge", 5, "Shape") \
    X("terra_canyon", 4, "Height") \
    X("terra_canyon", 5, "Size") \
    X("terra_isles", 5, "Shape") \
    X("terra_mesa", 3, "Light") \
    X("terra_mesa", 4, "Openness") \
    X("terra_mesa", 5, "Depth") \
    X("terra_volcano", 4, "Openness") \
    X("terra_moon", 4, "Openness") \
    X("terra_moon", 5, "Depth") \
    X("terra_night", 2, "Shape") \
    X("terra_night", 3, "Light") \
    X("terra_night", 4, "Height") \
    X("terra_topo", 3, "Material") \
    X("terra_topo", 4, "Shape") \
    X("terra_topo", 5, "Depth") \
    X("truchet_arcs", 4, "Openness") \
    X("truchet_hex", 4, "Shape") \
    X("truchet_tri", 4, "Shape") \
    X("truchet_quad", 5, "Shape") \
    X("truchet_neon", 4, "Openness") \
    X("truchet_neon", 5, "Height") \
    X("truchet_flow", 4, "Height") \
    X("truchet_knot", 5, "Shape") \
    X("foam_neon", 5, "Size") \
    X("foam_chrome", 5, "Depth") \
    X("foam_ember", 4, "Openness") \
    X("foam_orb", 4, "Shape") \
    X("foam_kaleido", 5, "Height") \
    X("foam_show", 4, "Shape") \
    X("flame_spiral", 5, "Shape") \
    X("flame_orb", 4, "Shape") \
    X("flame_star", 4, "Shape") \
    X("flame_lotus", 4, "Openness") \
    X("flame_helix", 4, "Shape") \
    X("flame_helix", 5, "Size") \
    X("flame_knot", 1, "Thickness") \
    X("flame_knot", 2, "Detail") \
    X("flame_web", 4, "Shape") \
    X("flame_aurora", 1, "Movement") \
    X("flame_aurora", 2, "Detail") \
    X("opal_bubbles", 4, "Shape") \
    X("opal_nautilus", 5, "Height") \
    X("opal_melt", 4, "Shape") \
    X("opal_melt", 5, "Number") \
    X("opal_domes", 5, "Shape") \
    X("opal_cells", 4, "Openness") \
    X("hollow_sinew", 4, "Shape") \
    X("hollow_cave", 4, "Shape") \
    X("hollow_cave", 5, "Height") \
    X("hollow_ribs", 4, "Shape") \
    X("hollow_coral", 4, "Openness") \
    X("hollow_coral", 5, "Depth") \
    X("hollow_roots", 4, "Openness") \
    X("hollow_hive", 4, "Openness") \
    X("hollow_hive", 5, "Size") \
    X("hollow_throat", 4, "Openness") \
    X("hollow_throat", 5, "Shape") \
    X("hollow_neuron", 4, "Openness") \
    X("hollow_neuron", 5, "Shape") \
    X("hollow_bone", 4, "Openness") \
    X("hollow_bone", 5, "Width") \
    X("hollow_shell", 5, "Height") \
    X("prism_portal", 4, "Shape") \
    X("prism_arcade", 5, "Shape") \
    X("prism_jewel", 4, "Shape") \
    X("prism_nest", 4, "Shape") \
    X("prism_facet", 4, "Shape") \
    X("fluor_orb", 1, "Light") \
    X("fluor_filigree", 4, "Openness") \
    X("loom_cloth", 5, "Folds") \
    X("loom_cocoon", 2, "Openness") \
    X("loom_cocoon", 5, "Shape") \
    X("loom_curtain", 5, "Folds") \
    X("shard_splinter", 4, "Openness") \
    X("shard_needles", 4, "Shape") \
    X("petal_gates", 5, "Size") \
    X("petal_fern", 4, "Shape") \
    X("petal_seed", 5, "Shape") \
    X("fold_vault", 5, "Shape") \
    X("fold_scaffold", 4, "Openness") \
    X("fold_thorn", 4, "Openness")

// Knobs whose lower half changes nothing, because the shader holds the bend at 0 there: X(style id, k). They begin at rest
// and only open upward. A look that bends already loses nothing it had.
#define GEODE_ONE_WAY_KNOBS(X) \
    X("plasma", 2) \
    X("truchet_quad", 2) \
    X("ringed_planet", 2)
