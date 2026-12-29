// What the knobs of the graphs in app/src/main/assets/sound_nodes/knobs do. Their names are the labels in the graphs, or the
// style's in StyleKnobNames.inc. The two knobs of the parts are not here: StyleKnobParts.inc has them.
//
// X(graph, knob id, Sound or Look, one-line caption). A row with no graph is for every graph that has no row
// of its own for that knob. A caption left empty is the style's own (StyleKnobNames.inc).
#define GEODE_KNOB_WORDS(X) \
    X("", "colour", Look, "Turns every colour to another one.") \
    X("", "distance", Look, "From far off to close up.") \
    X("", "spread", Look, "From one colour to the whole palette.") \
    X("", "hits", Sound, "How far the picture swells on each kick.") \
    X("six_knobs", "detail", Look, "") \
    X("six_knobs", "movement", Look, "") \
    X("six_knobs", "amount", Look, "") \
    X("six_knobs_light", "detail", Look, "") \
    X("six_knobs_light", "movement", Look, "") \
    X("six_knobs_light", "amount", Look, "") \
    X("life", "outline", Look, "From fine lines round the living shapes to thick ones.") \
    X("life", "flow", Look, "How far the surface bends and flows.") \
    X("life", "colour", Look, "Turns the colours of the living shapes.") \
    X("life", "glow", Look, "How far light spreads from the living shapes.") \
    X("silk", "trails", Look, "How long each thread stays on the screen.") \
    X("silk", "ripple", Look, "Bends the threads in waves, like silk in water.") \
    X("acid", "melt", Look, "How far the picture runs like wet paint.") \
    X("acid", "twist", Look, "Winds the picture round its middle, either way.") \
    X("mycelium", "wander", Look, "From straight paths to paths that wander.") \
    X("mycelium", "glow", Look, "Light spills out of the bright parts.") \
    X("cymatics", "ring", Sound, "How long the plate rings after each sound.") \
    X("cymatics", "size", Look, "From a few large shapes to many small ones.") \
    X("cymatics", "lines", Look, "How strong and bright the lines are.") \
    X("cymatics", "shimmer", Look, "How much the surface shines like a soap film.") \
    X("cymatics", "fill", Look, "From bare lines to a filled surface.") \
    X("fluid", "splash", Sound, "How hard each hit throws the ink.") \
    X("fluid", "swirl", Look, "From calm drifts to tight whirls.") \
    X("fluid", "ink", Look, "How long the ink stays before it fades.") \
    X("fluid", "glow", Look, "How much light spreads from the ink.") \
    X("fluid", "drop", Look, "From fine jets to broad clouds.") \
    X("curl_flow", "hits", Sound, "How far each kick swells and stirs the dots.") \
    X("curl_flow", "size", Look, "From fine dots to big sparks.") \
    X("curl_flow", "trails", Look, "How long the path behind each dot stays.") \
    X("curl_flow", "glow", Look, "Light spills out of the crowd of dots.") \
    X("curl_flow", "wildness", Look, "From smooth streams to a wild swarm.") \
    X("marble_burst", "stir", Sound, "How far deep bass stirs and swells the dots.") \
    X("marble_burst", "size", Look, "From fine dust to big sparks.") \
    X("marble_burst", "stay", Look, "From short puffs to long clouds that hang in the air.") \
    X("marble_burst", "air", Look, "From dots that fly far to dots that stop close by.") \
    X("marble_burst", "wildness", Look, "From straight jets to whirling clouds.") \
    X("crystal_tumble", "stir", Sound, "How far deep bass blows the crystals round and swells them.") \
    X("crystal_tumble", "size", Look, "From fine splinters to big blocks.") \
    X("crystal_tumble", "stay", Look, "How long a crystal plays before a new one falls in.") \
    X("crystal_tumble", "air", Look, "From crystals that fall hard to crystals that float.") \
    X("crystal_tumble", "wildness", Look, "From still air to a whirling wind.") \
    X("pool", "hits", Sound, "How hard each kick strikes the water.") \
    X("pool", "chop", Look, "From still water to a rough surface.") \
    X("pool", "depth", Look, "From shallow water to deep.") \
    X("pool", "colour", Look, "Turns the colours of the water and tiles.") \
    X("pool", "tilt", Look, "From a slanting view of the water to one straight down.") \
    X("morph_world", "hits", Sound, "How far each kick changes the shapes.") \
    X("morph_world", "shape", Look, "Melts the shapes from one form into the next.") \
    X("morph_world", "bend", Look, "How far the space around you bends.") \
    X("morph_world", "restless", Look, "From smooth surfaces to rough, restless ones.") \
    X("morph_world", "view", Look, "From a narrow view to a very wide one.")

// Knobs whose lower half changes nothing, because the shader holds the bend at 0 there: X(style id, k). They begin at rest
// and only open upward. A look that bends already loses nothing it had.
#define GEODE_ONE_WAY_KNOBS(X) \
    X("plasma", 2) \
    X("truchet_quad", 2) \
    X("ringed_planet", 2)
