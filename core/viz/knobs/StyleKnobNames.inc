// The names a style's own world gives its knobs: X(style id, k, own name, one-line caption). k is the knob of
// lib_scene_uniforms' uKnob[0..5] (Pulse, Texture, Flow, Tone, Build, Space), and k + 1 its place among the style's eight
// (StyleKnobs.hpp). Every style of the graphs six_knobs and six_knobs_light is here; a style of another graph has its
// graph's names. A style of six_knobs_light has no k 0: its shader spends that one on light, so its graph moves it with k 4.
// The first 254 styles are word for word as people read them in December 2026.
#define GEODE_STYLE_KNOB_NAMES(X) \
    X("arbor_bolt", 0, "Charge", "How hard the kick, the bass and the snare strike") \
    X("arbor_bolt", 1, "Feathers", "From bare channels to channels feathered with sparks") \
    X("arbor_bolt", 2, "Wander", "From straight channels to crooked ones that wander") \
    X("arbor_bolt", 3, "Heat", "Turns the colours of the lightning, the glass and the hall") \
    X("arbor_bolt", 4, "Branches", "From a few short arms to a great thicket of branches") \
    X("arbor_bolt", 5, "Block", "From a small block in a wide hall to one that fills the view") \
    X("arbor_bonsai", 0, "Knock", "How hard kick, snare and bass push the hanging tree.") \
    X("arbor_bonsai", 1, "Branches", "From few arms with smooth pads to many arms with torn, lacy pads.") \
    X("arbor_bonsai", 2, "Sway", "From hanging still to arms that swing far round.") \
    X("arbor_bonsai", 3, "Enamel", "Turns pads, arms and walls through their colours.") \
    X("arbor_bonsai", 4, "Pad size", "From bare wires and coins to great overlapping plates.") \
    X("arbor_bonsai", 5, "Room size", "From a close room and short threads to a hall and long ones.") \
    X("arbor_canopy", 0, "Leaf swell", "How far bass, kick and snare move the leaves.") \
    X("arbor_canopy", 1, "Lacework", "From plain great leaves to leaves inlaid with leaves.") \
    X("arbor_canopy", 2, "Wind", "From still roofs in line to roofs wound round and leaves blown about.") \
    X("arbor_canopy", 3, "Season", "Turns the forest through its colours.") \
    X("arbor_canopy", 4, "Leaf shape", "From thin needles to broad round leaves.") \
    X("arbor_canopy", 5, "Height", "From a close view of few leaves to a wide view of many roofs.") \
    X("arbor_coral", 0, "Swell", "How far the beat swells the buds as it runs down the reef") \
    X("arbor_coral", 1, "Bud count", "From a few great cones to a crowd of tiny ones") \
    X("arbor_coral", 2, "Spiral shear", "Winds the spirals of buds over each other and leans the buds") \
    X("arbor_coral", 3, "Colours", "Turns the colours of reef, sea bed and water together") \
    X("arbor_coral", 4, "Spike to bowl", "From a sharp spike through a dome to a wide open chalice") \
    X("arbor_coral", 5, "Distance", "From nose against the buds to the whole reef under its net of light") \
    X("arbor_frost", 0, "Shock wave", "How high the beat lifts the terraces as it runs down the mountain") \
    X("arbor_frost", 1, "Folds", "From a single fold in every edge to a coast of tiny crystals") \
    X("arbor_frost", 2, "Wind-up", "Sweeps every edge round the peak into arms, one way or the other") \
    X("arbor_frost", 3, "Colours", "Turns the colours of ice, sky and frost together") \
    X("arbor_frost", 4, "Star to flake", "From corners cut inward like a star to crystals grown outward") \
    X("arbor_frost", 5, "Distance", "From low over the terraces to the whole mountain under its sky") \
    X("arbor_grove", 0, "Pulse", "How hard the beat runs up the tree and the bands swell its cubes") \
    X("arbor_grove", 1, "Lantern cubes", "From solid blocks to thin frames with a small core hung inside") \
    X("arbor_grove", 2, "Curl", "From branches that lean back to branches that roll themselves up") \
    X("arbor_grove", 3, "Colours", "Turns the colours of tree, pavement and sky together") \
    X("arbor_grove", 4, "Growth", "From a few big cubes to a full crown that also grows roots") \
    X("arbor_grove", 5, "Distance", "From in among the branches to far off under a wide spiral sky") \
    X("arbor_roots", 0, "Sap", "How strongly bass, kick and snare run through the roots") \
    X("arbor_roots", 1, "Bark", "From smooth glassy roots to ringed and inlaid bark") \
    X("arbor_roots", 2, "Winding", "From straight roots to roots wound about the trunk") \
    X("arbor_roots", 3, "Root colours", "Turns the colours of the roots and the streams between them") \
    X("arbor_roots", 4, "Girth", "From thin roots far apart to swollen roots run together") \
    X("arbor_roots", 5, "Hall", "From a slim trunk in a vast hall to a stout one close by") \
    X("arbor_rosette", 0, "Strike", "How hard the bass rolls the ball and the kick runs outward") \
    X("arbor_rosette", 1, "Jewels", "From plain smooth rings to rings crowded with cut stones") \
    X("arbor_rosette", 2, "Winding", "From still, true circles to swimming rings wound into spirals") \
    X("arbor_rosette", 3, "Glass colours", "Turns the colours of the stones, the shore and the trees") \
    X("arbor_rosette", 4, "Carving", "From flat enamel to bowls and stones carved deep") \
    X("arbor_rosette", 5, "Ball", "From the whole flower on a wide floor to one closed round you") \
    X("arbor_sakura", 0, "Bloom beat", "How far bass, kick and snare move the tree.") \
    X("arbor_sakura", 1, "Twigs", "From a few great blossoms to every twig in flower, finely veined.") \
    X("arbor_sakura", 2, "Gusts", "From still air to gusts that wring the boughs, with larger petals.") \
    X("arbor_sakura", 3, "Blossom hue", "Turns the blossoms, sky and water through their colours.") \
    X("arbor_sakura", 4, "Fullness", "From bare boughs in bud to one heavy cloud of flowers.") \
    X("arbor_sakura", 5, "Tree height", "From a low bush seen close to a tall tree seen from afar.") \
    X("arbor_spire", 0, "Upthrust", "How strongly the bass and the kick push the spires up") \
    X("arbor_spire", 1, "Inlay", "From bare polished sides to triangles cut in triangles") \
    X("arbor_spire", 2, "Twist", "From straight crystal to spires wound round on their spires") \
    X("arbor_spire", 3, "Enamel", "Turns the colours of the star, the country and the sky") \
    X("arbor_spire", 4, "Spires", "From flat facets to long needles") \
    X("arbor_spire", 5, "Walls", "From open country under a wide sky to a narrow shaft") \
    X("arbor_synapse", 0, "Charge", "How far the music moves the globes, the veins and the lamp.") \
    X("arbor_synapse", 1, "Finer veins", "From bare great veins to nets inside nets inside nets.") \
    X("arbor_synapse", 2, "Rerouting", "From a regular honeycomb to a net that wanders and re-routes.") \
    X("arbor_synapse", 3, "Glow hue", "Turns the veins and the glass through their colours.") \
    X("arbor_synapse", 4, "Vein weight", "From hairlines to heavy limbs with thick glass between.") \
    X("arbor_synapse", 5, "Distance", "From right up against a globe to far enough to see all of it.") \
    X("arbor_willow", 0, "Kick light", "How bright the beat runs down every thread and rings on the water") \
    X("arbor_willow", 1, "Thread", "From hair-fine threads to thick ropes that touch") \
    X("arbor_willow", 2, "Braid", "Winds the veils round the trunk, one way or the other") \
    X("arbor_willow", 3, "Colours", "Turns the colours of tree, wall and water together") \
    X("arbor_willow", 4, "Winding", "From loose threads that fray to tight windings that fill the veil") \
    X("arbor_willow", 5, "Distance", "From in among the threads to the whole tree before its wall") \
    X("bead_vortex", 0, "Swell", "How far bass fills the beads and each kick runs outward through them") \
    X("bead_vortex", 1, "Winding", "From plain pearls to balls wound of ever finer strings of beads") \
    X("bead_vortex", 2, "Angle", "Turns the winding angle: the strings part and thread themselves anew") \
    X("bead_vortex", 3, "Bead colour", "Turns the colours of beads, strings and the light in the throat") \
    X("bead_vortex", 4, "Bead size", "From small beads on bare strings to fat ones pressed together") \
    X("bead_vortex", 5, "Opening", "From a wide trumpet seen close to a closing well seen whole") \
    X("black_hole", 0, "Kick wave", "How hard kick, bass and notes strike the disc and light it.") \
    X("black_hole", 1, "Eddies", "From broad calm streams to eddies inside eddies and fine threads.") \
    X("black_hole", 2, "Heave and curl", "From a flat disc of level streams to one that heaves and rolls up.") \
    X("black_hole", 3, "Star hues", "Turns the hues of disc, field lines and sky.") \
    X("black_hole", 4, "Hole spin", "From a slow round hole to one spun so fast that it opens into a ring.") \
    X("black_hole", 5, "Closeness", "From far off over the whole disc to close above the hole.") \
    X("blacklight_bloom", 0, "Lamp flash", "How hard kick, bass and snare light, open and flutter the flowers.") \
    X("blacklight_bloom", 1, "Ink rings", "From a few broad stripes to hair lines between hair lines.") \
    X("blacklight_bloom", 2, "Growing", "How fast blossom after blossom grows out of the heart.") \
    X("blacklight_bloom", 3, "Fluorescence", "Turns the glowing inks through all the hues.") \
    X("blacklight_bloom", 4, "Which flower", "Moves the constant: from stars to feathered wings, fans and wheels.") \
    X("blacklight_bloom", 5, "Cup", "From a flat print to deep cups standing in one another.") \
    X("bulb_cavern", 0, "Tide", "From still water to a sea that sinks and floods with the bass.") \
    X("bulb_cavern", 1, "Coastline", "From smooth islands to land broken into fine florets and dense shores.") \
    X("bulb_cavern", 2, "Swirl", "From lobes at rest to land wrung into whirls.") \
    X("bulb_cavern", 3, "Water", "From dark ink with lines of light to a bright painted sea; turns the hues.") \
    X("bulb_cavern", 4, "Land", "From drowned islets to towering land.") \
    X("bulb_cavern", 5, "Closing", "From a round planet through a plain to a cave that closes overhead.") \
    X("bulb_chrome", 0, "Pour", "From metal that barely stirs to metal that swells and rings on every hit.") \
    X("bulb_chrome", 1, "Chasing", "From thick smooth quicksilver to thin metal with drops upon drops.") \
    X("bulb_chrome", 2, "Swirl", "Winds the metal one way or the other and makes the sky sway.") \
    X("bulb_chrome", 3, "Alloy", "From bare silver to deeply coloured metal, turning every hue.") \
    X("bulb_chrome", 4, "Form", "Turns the round of forms: clustered drops, square crystal, open frame.") \
    X("bulb_chrome", 5, "Closeness", "From a sculpture in a wide pool to right against the metal.") \
    X("bulb_classic", 0, "Bass swell", "How hard the bass crowds the lobes and the kick rings the sea.") \
    X("bulb_classic", 1, "Engraving", "From a smooth polished body to a deep engraved crust.") \
    X("bulb_classic", 2, "Wring", "From straight and still to wrung, stirred and flowing.") \
    X("bulb_classic", 3, "Enamel", "Turns the enamels round and lifts the light from dusk to blaze.") \
    X("bulb_classic", 4, "Lobes", "From a few great lobes to a crowd of small ones.") \
    X("bulb_classic", 5, "Distance", "From close against the skin to far out over the sea.") \
    X("bulb_contour", 0, "Current", "From a field at rest to shells that breathe and light up on every hit.") \
    X("bulb_contour", 1, "Fineness", "From a few shells of bold tiles to shell upon shell of small engraved ones.") \
    X("bulb_contour", 2, "Tide", "From a pattern that stands still to one that wheels about the body.") \
    X("bulb_contour", 3, "Colour", "Turns every hue of the tiles, the field lines and the sky together.") \
    X("bulb_contour", 4, "Gaps", "From open lace with scattered tiles to armour with a few small windows.") \
    X("bulb_contour", 5, "Closeness", "From the body far off in its field to right up against its shells.") \
    X("bulb_glow", 0, "Fire", "From faint steady threads to blazing ones that swell with the bass.") \
    X("bulb_glow", 1, "Generations", "From a few great rings to the whole family of finest threads.") \
    X("bulb_glow", 2, "Fourth way", "How far the cage is tilted out of our space: its rings slip and relink.") \
    X("bulb_glow", 3, "Hue", "Turns the colours of the threads and of the gas.") \
    X("bulb_glow", 4, "Ring size", "From a small tight knot of rings to a wide open cage.") \
    X("bulb_glow", 5, "Closeness", "From the whole cage seen from outside to a view between its threads.") \
    X("bulb_hybrid", 0, "Swing", "From stone that barely stirs to storeys that swing and flash on every hit.") \
    X("bulb_hybrid", 1, "Masonry", "From bare great masses to storey within storey of fine windows and veins.") \
    X("bulb_hybrid", 2, "Twist", "Winds the storeys one way or the other and sets the sky swimming.") \
    X("bulb_hybrid", 3, "Colour", "Turns every hue of stone, light and sky together.") \
    X("bulb_hybrid", 4, "Dome to block", "From all domes and ribs to all square halls and windows.") \
    X("bulb_hybrid", 5, "Closeness", "From far off among the hoops to right against the wall.") \
    X("bulb_ink", 0, "Ink load", "How heavy the lines are, and how much bass and kick swell them") \
    X("bulb_ink", 1, "Engraving", "From a few broad cuts to a dense web of fine lines") \
    X("bulb_ink", 2, "Twist", "Turns the petals one way, straight, or the other") \
    X("bulb_ink", 3, "Ink colours", "Moves the inks and the paper round the whole colour wheel") \
    X("bulb_ink", 4, "Bloom", "From a shut bud to a flower with its petals wide open") \
    X("bulb_ink", 5, "Distance", "The whole flower far off, or right in among the petals") \
    X("bulb_julia", 0, "Charge", "How hard the bass opens the florets and the kick runs through them.") \
    X("bulb_julia", 1, "Beadwork", "From thick smooth florets to the finest beadwork.") \
    X("bulb_julia", 2, "Billow", "From still and taut to billowing and turning.") \
    X("bulb_julia", 3, "Enamel hue", "Turns the colours of the enamel and lifts the light.") \
    X("bulb_julia", 4, "Edge walk", "From a whole ball of florets to filigree and islands.") \
    X("bulb_julia", 5, "Reach", "From in among the pieces to far out in the sky.") \
    X("bulb_lotus", 0, "Opening", "How hard the bass opens the calyxes and the kick jolts them.") \
    X("bulb_lotus", 1, "Fronds", "From plain scalloped lips to deep fronds and veins.") \
    X("bulb_lotus", 2, "Swirl", "From straight still petals to swirling, billowing ones.") \
    X("bulb_lotus", 3, "Blush", "Turns the hues of the petals and lifts the light.") \
    X("bulb_lotus", 4, "Bloom", "From three shut cups to wide open stars of lace.") \
    X("bulb_lotus", 5, "Height", "From down in the heart to far above the pool.") \
    X("bulb_prism", 0, "Fire", "From a quiet jewel to buds and rings of light thrown out by every hit.") \
    X("bulb_prism", 1, "Facets", "From a few great faces to deep-cut facets within facets.") \
    X("bulb_prism", 2, "Tumble", "From a jewel hanging almost still to one that tumbles, its heart whirling.") \
    X("bulb_prism", 3, "Colour", "Turns every hue of the glass, the beams and the sky together.") \
    X("bulb_prism", 4, "Cut", "From stars with fine lace between them to a ball of great hexagons.") \
    X("bulb_prism", 5, "Closeness", "From a small jewel in a wide sky to a view right against the glass.") \
    X("bulb_shell", 0, "Heartbeat", "From still lanterns to shells that swell and part with the drums.") \
    X("bulb_shell", 1, "Windows", "From one great window to a lobe to lace of smaller and smaller ones.") \
    X("bulb_shell", 2, "Opening", "From shut lanterns to open cages.") \
    X("bulb_shell", 3, "Glaze", "Turns the colours of the glaze and of the light.") \
    X("bulb_shell", 4, "Shells", "From a few far apart to many close together.") \
    X("bulb_shell", 5, "Way in", "From the whole nest in its room to a place inside it, near the lamp.") \
    X("bulb_slice", 0, "Strike", "How hard the kick runs through the bands and the bass parts the slabs.") \
    X("bulb_slice", 1, "Banding", "From a few broad bands to many fine ones.") \
    X("bulb_slice", 2, "Roll", "From a still wall and stone to stirred agate and a rolling body.") \
    X("bulb_slice", 3, "Stain", "Turns the stains of the agate and lifts the light.") \
    X("bulb_slice", 4, "Saw cuts", "From one great half to a stack of thin slabs.") \
    X("bulb_slice", 5, "Closeness", "From down among the crystals to the whole stone on its wall.") \
    X("chroma_orb", 0, "Ripple", "How hard bass and kick ruffle the belts and send a ring over the ball") \
    X("chroma_orb", 1, "Corrugation", "From plain smooth belts to waves on waves with a hair line in every fold") \
    X("chroma_orb", 2, "Wind", "Twists the belts one way, straight, or the other way round the ball") \
    X("chroma_orb", 3, "Two colours", "Turns the film colours of both sides and of the far wall together") \
    X("chroma_orb", 4, "Belts open", "From a closed ball with calm belts to belts cut far apart in deep waves") \
    X("chroma_orb", 5, "Nearness", "From the whole ball seen from far off to a wide look from close by") \
    X("chrome_nebula", 0, "Swell", "How hard bass, mids and highs swell the tubes and the kick runs along") \
    X("chrome_nebula", 1, "Coils", "From smooth bare chrome to wide coils that carry coils of their own") \
    X("chrome_nebula", 2, "Winding", "From long slack strands to tightly wrung ropes") \
    X("chrome_nebula", 3, "Gas", "Turns the colours of the gas and of all that the chrome mirrors") \
    X("chrome_nebula", 4, "Thickness", "From thin wires with room between to fat, pouring metal") \
    X("chrome_nebula", 5, "Distance", "From the whole tangle seen afar to right among the tubes") \
    X("chrys_bloom", 0, "Burst", "From a still flower to rings thrown open in waves by every beat") \
    X("chrys_bloom", 1, "Filigree", "From plain porcelain petals to petals drawn within petals to the edge") \
    X("chrys_bloom", 2, "Whirl", "From rings swept one way, past straight, to a spiral swept the other") \
    X("chrys_bloom", 3, "Lantern", "From dark enamel to petals with light in them, through other colours") \
    X("chrys_bloom", 4, "Cup flowers", "From bare petals to a great flower open in the cup of every one") \
    X("chrys_bloom", 5, "Opening", "From a tall shut bud to a flower bent back over itself") \
    X("chrys_corolla", 0, "Breath", "How far bass and kick fill the trumpets and light them.") \
    X("chrys_corolla", 1, "Inlay", "From two plain enamels to triangles within triangles.") \
    X("chrys_corolla", 2, "Ruffles", "From smooth still rims to waving, frilled ones.") \
    X("chrys_corolla", 3, "Enamel", "The colours of the flower and of the net behind it.") \
    X("chrys_corolla", 4, "Rolled leaves", "From closed trumpets to leaves rolled loosely round and round.") \
    X("chrys_corolla", 5, "Bloom", "From a tight bud to a wide open ball of trumpets.") \
    X("chrys_dahlia", 0, "Swelling", "From resting cloth to a ball that bass and kick push out and fold") \
    X("chrys_dahlia", 1, "Pleats", "From smooth scallops to pleats of pleats of pleats") \
    X("chrys_dahlia", 2, "Curl", "From hems curled inward, past straight, to hems rolled back") \
    X("chrys_dahlia", 3, "Core light", "From heavy silk to silk with a lamp inside, through other colours") \
    X("chrys_dahlia", 4, "Outline", "From a round ball, past a star, to long torn points") \
    X("chrys_dahlia", 5, "Turns", "From many close turns of the ribbon to a few wide ones") \
    X("chrys_fall", 0, "Pulse", "How hard bass folds the corners, kicks ring out and notes light up") \
    X("chrys_fall", 1, "Inlay", "Plain facets, or triangles turning inside triangles in every one") \
    X("chrys_fall", 2, "Winding", "Calm six-pointed folds at one end, tightly wound spirals at the other") \
    X("chrys_fall", 3, "Paper to metal", "Matt coloured paper through satin to polished metal, turning the hue") \
    X("chrys_fall", 4, "Folding", "From a flat inlaid floor to deep folds and tall twisted towers") \
    X("chrys_fall", 5, "Closeness", "Close up on one spiral, or high and wide over the whole wall") \
    X("chrys_glass", 0, "Sunbursts", "How hard kicks swell the lead and notes light the panes.") \
    X("chrys_glass", 1, "Small roses", "From plain coloured panes to a rose inside every pane.") \
    X("chrys_glass", 2, "Clockwork", "From rings that barely drift to rings that swing on the beat.") \
    X("chrys_glass", 3, "Glass", "The colours in the window and its light.") \
    X("chrys_glass", 4, "Second rose", "From one calm rose to two, wound into spirals.") \
    X("chrys_glass", 5, "Hall", "From close under the window to the far end of a long hall.") \
    X("chrys_ink", 0, "Pressure", "How hard bass and kick press the brush and swell the strokes.") \
    X("chrys_ink", 1, "Bristles", "From smooth plain paint to plaited strokes within the stroke.") \
    X("chrys_ink", 2, "Swirl", "From straight petals on calm paper to a whirl.") \
    X("chrys_ink", 3, "Ink and paper", "From pale paper through dark to every colour of ink.") \
    X("chrys_ink", 4, "Loops", "From simple petals to a curl on the end of every one.") \
    X("chrys_ink", 5, "Pages", "From one flower filling the page to flowers behind flowers.") \
    X("chrys_kaleido", 0, "Beat ring", "How far the bass opens the petals and how hard the kick runs through the silk.") \
    X("chrys_kaleido", 1, "Lace", "From plain glowing satin to silk that is more hole than thread.") \
    X("chrys_kaleido", 2, "Wringing", "From petals that hang still to a bloom wrung round its own axis.") \
    X("chrys_kaleido", 3, "Dye", "Turns all the colours the silk is dyed in, bloom and pavilion together.") \
    X("chrys_kaleido", 4, "Petals", "From a few great trumpets to a crowd of small ones.") \
    X("chrys_kaleido", 5, "Bloom size", "From a small bloom in a wide pavilion to one that fills the frame.") \
    X("chrys_lotus", 0, "Ripples", "From still black water to rings and cups thrown up by every kick") \
    X("chrys_lotus", 1, "Buds", "From cups in cups to cups in cups in cups, down to buds") \
    X("chrys_lotus", 2, "Off centre", "From rings that turn evenly to rings that squeeze through a gap") \
    X("chrys_lotus", 3, "Lamp light", "From dark lacquer to petals lit from within, through other colours") \
    X("chrys_lotus", 4, "Petals", "From bare round bowls to long pointed petals") \
    X("chrys_lotus", 5, "Tower", "From a sunken dish, past a flower, to a tower of cups") \
    X("chrys_meadow", 0, "Ground swell", "How high bass and kick raise the ridges and close the petals.") \
    X("chrys_meadow", 1, "Petals", "From smooth scales to feathers and petals within petals.") \
    X("chrys_meadow", 2, "Winding", "Which way the arms coil, and how tightly.") \
    X("chrys_meadow", 3, "Season", "The colours of the fields and the sky.") \
    X("chrys_meadow", 4, "Arms", "From two arms and still lakes to a spiral of many arms.") \
    X("chrys_meadow", 5, "Valley", "From an open plain under a big sky to a steep bowl of flowers.") \
    X("chrys_neon", 0, "Pulse", "Bass lifts the petals, kicks send rings out, snares pull the webs tight") \
    X("chrys_neon", 1, "Lace", "From bare threads to silk full of fine rungs and hairlines") \
    X("chrys_neon", 2, "Stride", "How far round each thread reaches: open nets, then petals, then stars") \
    X("chrys_neon", 3, "Thread to silk", "Bare glowing wire at one end, solid jewelled silk at the other") \
    X("chrys_neon", 4, "Petals", "From a few round lobes to a crown of many narrow points") \
    X("chrys_neon", 5, "Stack to well", "A tall stack of webs, a flat flower, or a well you look down into") \
    X("chrys_phyllo", 0, "Ridge", "From a calm hill to a high ridge that rolls outward on every kick") \
    X("chrys_phyllo", 1, "Seeds", "From plain beads to crowns set with seeds that are set with seeds") \
    X("chrys_phyllo", 2, "Winding", "From arms wound one way, past the golden spiral, to the other way") \
    X("chrys_phyllo", 3, "Glow", "From matt clay to florets lit from inside, through other colours") \
    X("chrys_phyllo", 4, "Quills", "From flat buttons, past round beads, to tall thin quills") \
    X("chrys_phyllo", 5, "Relief", "From a deep well, through an open plain, to a steep hill") \
    X("chrys_tunnel", 0, "Breath", "How far the bass lifts the petals and how bright the kick runs down the wall.") \
    X("chrys_tunnel", 1, "Hairs", "From broad smooth petals to petals of petals as fine as hair.") \
    X("chrys_tunnel", 2, "Winding", "From arms unwound the other way to a stair wound tight.") \
    X("chrys_tunnel", 3, "Pollen", "Turns all the colours of petals, lips and ground.") \
    X("chrys_tunnel", 4, "Petals", "From thin slivers with ground between them to a wall grown full.") \
    X("chrys_tunnel", 5, "Funnel", "From a long narrow tunnel to a wide open flower.") \
    X("crystal_canyon", 0, "Growth Pulse", "How far the bass drives the crystals out and how bright notes fill them.") \
    X("crystal_canyon", 1, "Twin Growth", "From a few great bare prisms to a crowd of small ones on every wall.") \
    X("crystal_canyon", 2, "Swing", "How widely the flight leans and looks about in the gorge.") \
    X("crystal_canyon", 3, "Stone Hue", "Turns stone and river of light through the whole circle of hues.") \
    X("crystal_canyon", 4, "Crystal Length", "From short stubs along the walls to long spears that nearly meet.") \
    X("crystal_canyon", 5, "Gorge Width", "From a narrow cleft we squeeze through to a wide open valley.") \
    X("curl_bloom", 0, "Bloom Pulse", "How far bass and mids swell loops and petals, and how notes light them.") \
    X("curl_bloom", 1, "Petal Veins", "From smooth silk to veined petals with small blooms along every rim.") \
    X("curl_bloom", 2, "Unfolding", "How far the whole flower turns through its own middle.") \
    X("curl_bloom", 3, "Petal Hues", "Turns loops, petals and backdrop through the whole circle of hues.") \
    X("curl_bloom", 4, "Fullness", "From slender ribbons and wires to full petals and thick loops.") \
    X("curl_bloom", 5, "Nearness", "From the whole flower far away to deep among its loops.") \
    X("dive_accordion", 0, "Bellows", "How far bass pulls the canyon out and how high the kick lifts its folds.") \
    X("dive_accordion", 1, "Folds in folds", "From plain broad pleats to folds within folds within folds.") \
    X("dive_accordion", 2, "Wringing", "From a straight canyon wrung one way to a winding one wrung the other.") \
    X("dive_accordion", 3, "Paper colour", "Turns the colours of paper, creases, sky and water.") \
    X("dive_accordion", 4, "Crease depth", "From a nearly flat sheet with calm water to deep, steep zigzags.") \
    X("dive_accordion", 5, "Canyon width", "From a narrow gorge open to the sky to a broad hall that closes over.") \
    X("dive_cycle", 0, "Swell", "How far bass and kick swell every world and snares turn them.") \
    X("dive_cycle", 1, "Inlay", "From plain enamel to squares in turned squares on every skin.") \
    X("dive_cycle", 2, "Swoop", "From a straight steady dive to wide leaning arcs.") \
    X("dive_cycle", 3, "Enamel", "Turns the colours of all five worlds, and how much they mirror.") \
    X("dive_cycle", 4, "Girth", "From thin wiry worlds to thick, swollen ones.") \
    X("dive_cycle", 5, "World step", "From tiny worlds on huge ones to worlds nearly the size of the last.") \
    X("dive_gyro", 0, "Shock", "How far kick, bass and snare swell and knock the rings.") \
    X("dive_gyro", 1, "Engraving", "From plain smooth hoops to teeth, enamel and big links on the rims.") \
    X("dive_gyro", 2, "Precession", "From rings that nearly lie in one plane to a wild tumble.") \
    X("dive_gyro", 3, "Enamel", "Turns the colours of metal and sky, and how brightly it mirrors.") \
    X("dive_gyro", 4, "Hoops", "From a few thin rings far apart to broad ones nested close.") \
    X("dive_gyro", 5, "Distance", "From right in the hub to a wide view of the whole machine.") \
    X("dive_helix", 0, "Spring", "How far bass, kick and snare stretch the coils") \
    X("dive_helix", 1, "Cords", "From smooth cables to coils of coils wound with the finest thread") \
    X("dive_helix", 2, "Writhe", "From a true, straight winding to cables that snake through each other") \
    X("dive_helix", 3, "Enamel", "From matt to oily shine, and through all the colours") \
    X("dive_helix", 4, "Openness", "From tightly wound rope to wide open springs") \
    X("dive_helix", 5, "Way out", "From the heart of one cable to the open air between all three") \
    X("dive_jewel", 0, "Fire", "How bright the notes, the running wave and the lamps burn") \
    X("dive_jewel", 1, "Stones", "From a few great slabs to stones set between stones between stones") \
    X("dive_jewel", 2, "Winding", "From a straight row of halls to a passage that bends and rolls") \
    X("dive_jewel", 3, "Clear to deep", "From pale crystal to deep coloured gems, and through the hues") \
    X("dive_jewel", 4, "Halls", "From globes on stems through round halls to slanting passages") \
    X("dive_jewel", 5, "Room", "From near, tight vaults to vast halls seen all at once") \
    X("dive_lattice", 0, "Shock", "How hard the kick shakes the city and how bright its traffic runs") \
    X("dive_lattice", 1, "Filigree", "From bare metal spires to stars on stars on stars") \
    X("dive_lattice", 2, "Slalom", "From straight down one shaft to wild swings from shaft to shaft") \
    X("dive_lattice", 3, "Light", "From steel by day to neon by night, and through the hues") \
    X("dive_lattice", 4, "Branches", "From tight stars to stars that spread out into sprays") \
    X("dive_lattice", 5, "Blocks", "From a cramped yard to a vast and airy city") \
    X("dive_mandala", 0, "Bloom", "How far bass, kick and snare open the flowers") \
    X("dive_mandala", 1, "Lace", "From clear petals to nets, scales in scales and filigree") \
    X("dive_mandala", 2, "Winding", "Petals wound one way, straight in the middle, wound the other way") \
    X("dive_mandala", 3, "Glass", "From thin glowing film to solid enamel, and through the hues") \
    X("dive_mandala", 4, "Petals", "From one ring of slim petals to three full rings") \
    X("dive_mandala", 5, "Depth", "From flat wide flowers close by to deep bells in a wide well") \
    X("dive_mushroom", 0, "Breath", "How far the bass opens and shuts the caps and how hard the kick runs") \
    X("dive_mushroom", 1, "Gills", "From smooth bare skin to deep forked gills and roses in roses") \
    X("dive_mushroom", 2, "Sway", "From a still forest to stems that lean and writhe round the flight") \
    X("dive_mushroom", 3, "Spore colour", "Turns all the colours of the forest") \
    X("dive_mushroom", 4, "Growth", "From thin buds far apart to great caps with caps on their backs") \
    X("dive_mushroom", 5, "Hollow", "From close under the gills to the whole nave at once") \
    X("dive_neon", 0, "Charge", "How hard the bass bends the shaft and how bright the kick runs down it") \
    X("dive_neon", 1, "Engraving", "From bare glowing glass to walls and charts engraved line within line") \
    X("dive_neon", 2, "Wringing", "From a straight shaft to one that wrings itself round as you fall") \
    X("dive_neon", 3, "Gas", "Turns the colour of the light in every ring") \
    X("dive_neon", 4, "Portals", "From small shut portals to wide open ones hung with charts") \
    X("dive_neon", 5, "Curvature", "From plain square rooms to space bent into circles all round you") \
    X("dive_orbit", 0, "Tide", "How far the bass swells the star and the bands, and the kick lights them") \
    X("dive_orbit", 1, "Engraving", "From smooth bands of light to braids in braids and lanes in lanes") \
    X("dive_orbit", 2, "Winding", "Orbits lean and surge through each other, canyon waves twist like a screw") \
    X("dive_orbit", 3, "Light", "Turns all the colours of the system") \
    X("dive_orbit", 4, "Bodies", "From small moons to great ones that carve high waves in the canyon") \
    X("dive_orbit", 5, "Nearness", "From the whole system seen from afar to skimming close over the bands") \
    X("dive_serpent", 0, "Swell", "How much the bass broadens the road and rolls a wave along it") \
    X("dive_serpent", 1, "Scales", "From plain painted lanes to lozenges cut within lozenges") \
    X("dive_serpent", 2, "Writhing", "From a clean road to one that coils and buckles as you ride") \
    X("dive_serpent", 3, "Paint", "Turns the colours of the road and the sky") \
    X("dive_serpent", 4, "Lanes", "From one broad road to a road split into lanes, and those again") \
    X("dive_serpent", 5, "Height", "From wheels on the ground to high above the whole bend") \
    X("dive_show", 0, "Kick", "How far kicks swell the walls, bass opens the forms and snares turn them.") \
    X("dive_show", 1, "Carving", "From smooth plain walls to figures within figures on every surface.") \
    X("dive_show", 2, "Flight path", "From flying straight past to wide serpents, helices and orbits.") \
    X("dive_show", 3, "Palette", "Turns the colours of all five worlds, and how much they mirror.") \
    X("dive_show", 4, "Forms", "From small slender forms to great stout ones with many children.") \
    X("dive_show", 5, "Halls", "From a snug even tunnel to vast halls joined by narrow passages.") \
    X("flame_aurora", 0, "Surge", "How strongly the kick, bass and notes run through the curtains") \
    X("flame_aurora", 1, "Curl", "From straight hanging veils to tightly wound spirals") \
    X("flame_aurora", 2, "Rays", "From smooth silk to curtains combed into fine upright rays") \
    X("flame_aurora", 3, "Sky colours", "Turns the colours of the curtains, their hems and the water") \
    X("flame_aurora", 4, "Curtains", "From a few wide curtains to many narrow ones") \
    X("flame_aurora", 5, "Closeness", "From curtains far up in the sky to curtains right overhead") \
    X("flame_helix", 0, "Stretch", "How far the bass draws the floors apart and how hard the kick strikes") \
    X("flame_helix", 1, "Wire", "From bare shining film to filaments within filaments") \
    X("flame_helix", 2, "Sway", "From a straight tower in still air to one that writhes among whirlpools") \
    X("flame_helix", 3, "Oil", "Turns all the colours of the tower and the sky") \
    X("flame_helix", 4, "Horns", "From hanging bells through spiral stairs to open trumpets") \
    X("flame_helix", 5, "Storeys", "From many crowded floors to a few great ones") \
    X("flame_knot", 0, "Strike", "How hard the kick, bass and notes strike the cable and light it") \
    X("flame_knot", 1, "Unwinding", "From a thin tight cord to a fat cable whose strands stand apart") \
    X("flame_knot", 2, "Harp", "From no threads to a dense bright film of them across the knot") \
    X("flame_knot", 3, "Line colours", "Turns the colours of the strands, the threads and the walls") \
    X("flame_knot", 4, "Wall patterns", "From a few large woven knots on the walls to a crowd of small ones") \
    X("flame_knot", 5, "Nearness", "From far off, the whole knot in view, to in among its loops") \
    X("flame_lotus", 0, "Petal beat", "How far the bass opens the petals and how strong the ring of light runs") \
    X("flame_lotus", 1, "Lace", "From plain porcelain petals to inlaid ones to lace cut right through") \
    X("flame_lotus", 2, "Current", "From a still pond to a wild one, with petals that sway and wring") \
    X("flame_lotus", 3, "Dye", "Turns all the colours of flower, pond and sky") \
    X("flame_lotus", 4, "Bloom", "From a shut cup to a flower thrown wide open") \
    X("flame_lotus", 5, "Distance", "From a petal's length away to a small flower on a wide pond") \
    X("flame_nova", 0, "Blast", "How hard the kick rings through the star and how much the bass swells it") \
    X("flame_nova", 1, "Budding", "From smooth bare arms to buds upon buds with engraved lines") \
    X("flame_nova", 2, "Whirl", "From arms wound one way, to straight, to wound the other way") \
    X("flame_nova", 3, "Fire to ice", "Turns the colours and cools the fire in the core") \
    X("flame_nova", 4, "Arms", "From a small knobbly core to many long arms") \
    X("flame_nova", 5, "Inside the blast", "From a far star, to near, to hanging inside its front") \
    X("flame_orb", 0, "Resonance", "How far each band of the sound pushes the ringing shape about") \
    X("flame_orb", 1, "Overtones", "From one pure broad wave to a dense net of fine ones") \
    X("flame_orb", 2, "Spin", "How fast the core, its cage and the sky turn against each other") \
    X("flame_orb", 3, "Afterglow", "From dark metal to a body of light, through other colours") \
    X("flame_orb", 4, "Lobes", "From a smooth round ball to a deep lobed flower") \
    X("flame_orb", 5, "Cage", "From a tight cage about the core to one so wide you stand inside it") \
    X("flame_spiral", 0, "Ripple", "How far the beat swells the balls as it runs out along the arms") \
    X("flame_spiral", 1, "Inlay", "From plain enamel balls to discs within discs within discs") \
    X("flame_spiral", 2, "Unwinding", "From a tight still weave to arms that shear apart in a stirred sea") \
    X("flame_spiral", 3, "Lamp light", "From dark lacquer to balls full of light, through other colours") \
    X("flame_spiral", 4, "Crowding", "From a few great balls to swarms of tiny ones in many more arms") \
    X("flame_spiral", 5, "Closing", "From an open wheel to a globe and on to a long closed pod") \
    X("flame_star", 0, "Strike", "How far the bass raises the star and how hard kick and snare strike") \
    X("flame_star", 1, "Inlay", "From plain polished gems to stars cut inside stars") \
    X("flame_star", 2, "Turning", "From a straight still star to one whose rings run and whirl") \
    X("flame_star", 3, "Glaze", "Turns all the colours of straps, gems, water and sky") \
    X("flame_star", 4, "Spire", "From a star sunk like a well to one drawn up into a spire") \
    X("flame_star", 5, "Hall", "From close enough to touch to far off over the water") \
    X("flame_veil", 0, "Billow", "How hard the bass and the kick fill the cloth like wind") \
    X("flame_veil", 1, "Embroidery", "From bare silk to cloth streaked and sewn thick with gold thread") \
    X("flame_veil", 2, "Pleats", "From smooth wide scrolls to deep crumpled waves") \
    X("flame_veil", 3, "Sheen", "From dark matt velvet to wet shining silk, through other colours") \
    X("flame_veil", 4, "Layers", "From a few wide veils to a great many, one inside another") \
    X("flame_veil", 5, "Distance", "From in among the folds to the whole cloth hanging far away") \
    X("flame_web", 0, "Pluck", "How hard the kick rings the hall and jolts the petals of the great web") \
    X("flame_web", 1, "Thread count", "From a few wide loops to a net of the finest lace") \
    X("flame_web", 2, "Wind", "Winds the webs up one way, lets them hang, winds them the other") \
    X("flame_web", 3, "Silk to glass", "From bare open threads to full stained glass, and turns the colours") \
    X("flame_web", 4, "Petals", "From round webs to deeply cut flowers") \
    X("flame_web", 5, "Hall height", "From a low narrow crawl to a high wide hall") \
    X("fluor_coffer", 0, "Lamps", "How brightly notes light the niches and how hard a kick climbs the tiers") \
    X("fluor_coffer", 1, "Inlay", "From plain vaults to arches within arches, and smaller vaults on each step") \
    X("fluor_coffer", 2, "Budding", "From tiers still folded into a bare dome to tiers sprung out of one another") \
    X("fluor_coffer", 3, "Glaze", "Turns the colours of the tiles, the ribs and the lamps") \
    X("fluor_coffer", 4, "Height", "From a shallow ceiling to deep crowns and long pendants") \
    X("fluor_coffer", 5, "Niches", "From a few wide tiers to many narrow ones") \
    X("fluor_coil", 0, "Shaking", "How far the bass swells the islands and how bright the kick runs.") \
    X("fluor_coil", 1, "Skins", "From a few broad lines on every slice to many fine ones.") \
    X("fluor_coil", 2, "Winding", "How fast the chains of islands wind round.") \
    X("fluor_coil", 3, "Lamp", "Turns the colours of the lines, the islands and the dark behind.") \
    X("fluor_coil", 4, "Islands", "From thin islands in calm rings to swollen ones with islands inside.") \
    X("fluor_coil", 5, "Distance", "From right in among the slices to a view of the ring.") \
    X("fluor_column", 0, "Surge", "How hard a kick runs up the column and how brightly notes light the rolls") \
    X("fluor_column", 1, "Eddies", "From smooth rings to rings made of smaller rolls, and those of smaller still") \
    X("fluor_column", 2, "Waves", "From level rings to deep waves with forks climbing through them") \
    X("fluor_column", 3, "Dye", "Turns the colours of the fluid, the creases and the haze") \
    X("fluor_column", 4, "Rolls", "From slim columns to fat, swelling rolls") \
    X("fluor_column", 5, "Nearness", "From right up against the near column to a wide view of the hall") \
    X("fluor_filigree", 0, "Swell", "How far kick, bass and snare move the domes and the wires") \
    X("fluor_filigree", 1, "Mesh", "From a few bold rings to lace within lace within lace") \
    X("fluor_filigree", 2, "Twist", "Winds the rings into spirals, one way or the other") \
    X("fluor_filigree", 3, "Glow", "Runs through the hues, from fine cold wire to broad neon tube") \
    X("fluor_filigree", 4, "Holes", "From small round holes to lace that breaks open") \
    X("fluor_filigree", 5, "Bells", "From flat sheets close together to tall bells far apart") \
    X("fluor_honeycomb", 0, "Shell", "How bright a shell of light a kick sends out, and how the doors burn on notes") \
    X("fluor_honeycomb", 1, "Tracery", "From bare doors to rings, roundels and scallops filling every door") \
    X("fluor_honeycomb", 2, "Lamps", "How large the caged lamps are, and how freely they swing on their axes") \
    X("fluor_honeycomb", 3, "Glow", "Turns the colours of the frames, the tracery and the lamps") \
    X("fluor_honeycomb", 4, "Frames", "From thin wires of light to broad inlaid beams") \
    X("fluor_honeycomb", 5, "Rooms", "From snug rooms to vast ones whose corners run off toward infinity") \
    X("fluor_lattice", 0, "Wave", "How hard a kick runs from the middle to the rim, and how brightly notes burn") \
    X("fluor_lattice", 1, "Threads", "From hair-fine threads to thick ones, with the next nearest roots joined too") \
    X("fluor_lattice", 2, "Exchange", "From rings that keep their places to rings always passing through each other") \
    X("fluor_lattice", 3, "Gas", "Turns the colours of the beads, the threads and the films") \
    X("fluor_lattice", 4, "Films", "From bare threads to triangles filled with coloured glass") \
    X("fluor_lattice", 5, "Depth", "From close figures, one upon another, to far ones with room between them") \
    X("fluor_orb", 0, "Spring", "How far bass opens the ball and kicks spring its orbs.") \
    X("fluor_orb", 1, "Tube light", "From soft even tubes to bright wound cores with a glow.") \
    X("fluor_orb", 2, "Breath", "From a ball that holds its shape to one that opens and shuts.") \
    X("fluor_orb", 3, "Phosphor", "Turns the colours of the glowing tubes and the sky.") \
    X("fluor_orb", 4, "Orbs", "From a bare cage to orbs on every hub, and orbs on those.") \
    X("fluor_orb", 5, "Burst", "From close up to far off, and how wide the cage bursts open.") \
    X("fluor_scales", 0, "Bristle", "How hard the beat raises the scales and swells the bodies under them.") \
    X("fluor_scales", 1, "Scale in scale", "From smooth scales to scales on scales on scales, edged with light.") \
    X("fluor_scales", 2, "Twist", "From bodies lying side by side to bodies wound round one another.") \
    X("fluor_scales", 3, "Season", "Turns bodies, edges and the far wall through all the hues.") \
    X("fluor_scales", 4, "Girth", "From slender ribs you see between to stout bodies pressed together.") \
    X("fluor_scales", 5, "Nearness", "From a whole ring seen from afar to in among the scales.") \
    X("fluor_weave", 0, "Current", "How strongly light runs up the tubes and the ropes swell with the kick") \
    X("fluor_weave", 1, "Threads", "From smooth glass tubes to tubes that are wound from finer threads") \
    X("fluor_weave", 2, "Sway", "From straight ropes to ropes that bend and roll like weed in water") \
    X("fluor_weave", 3, "Gas", "Round all the neon colours, and from a clean edge to a glowing haze") \
    X("fluor_weave", 4, "Coil", "From tight thin ropes to wide open coils you can see through") \
    X("fluor_weave", 5, "Nearness", "From close among a few great coils to far back from a dense weave") \
    X("fluor_whorl", 0, "Swell", "How far the bass lifts the hills and each kick rolls out from the hearts") \
    X("fluor_whorl", 1, "Fineness", "From a few broad ridges to ridges that part again and again") \
    X("fluor_whorl", 2, "Marbling", "From lines drawn true to lines stirred like marbled paper") \
    X("fluor_whorl", 3, "Ink", "Turns the hues of ridges, arches and sky") \
    X("fluor_whorl", 4, "Relief", "From a nearly flat print to steep hills and deep pits") \
    X("fluor_whorl", 5, "Curl", "From a close look at the lines to a wide, rolled up land") \
    X("foam_chrome", 0, "Swell", "How much bass and kick swell the metal and throw the drops.") \
    X("foam_chrome", 1, "Engraving", "From bare mirror to metal chased with nets inside nets.") \
    X("foam_chrome", 2, "Whirl", "From a still wheel wound backwards to a whirlpool in a wild melt.") \
    X("foam_chrome", 3, "Metal", "From dark oil to bright candy metal, in other colours.") \
    X("foam_chrome", 4, "Mass", "From loose drops and slivers to one great flower of metal.") \
    X("foam_chrome", 5, "Depth", "From a dome of a few long lobes to a deep bowl of many turns.") \
    X("foam_coral", 0, "Surge", "How hard the kick runs up the horns and out over every rim.") \
    X("foam_coral", 1, "Skin pattern", "From smooth bands to patterns living in the gaps of patterns.") \
    X("foam_coral", 2, "Current", "From a still pattern to skin and water swirled by a strong current.") \
    X("foam_coral", 3, "Flesh and glow", "Turns the colours, from dim velvet flesh to sheets full of light.") \
    X("foam_coral", 4, "Frill", "From plain smooth cups to an edge that ruffles over and over.") \
    X("foam_coral", 5, "Winding", "From a tight rose of layers to a tall tower with room between turns.") \
    X("foam_ember", 0, "Fanning", "How hard the beat feeds the fire and sends rings across the pages.") \
    X("foam_ember", 1, "Shoreline", "From clean burning snowflakes to coasts ragged at every size.") \
    X("foam_ember", 2, "Wind", "How far the coal is stirred and how fast you dive through the pages.") \
    X("foam_ember", 3, "Fire colour", "Turns all the colours of the fire round the wheel.") \
    X("foam_ember", 4, "Burnt away", "From small holes in whole dark coal to pages burnt to thin lace.") \
    X("foam_ember", 5, "Closeness", "From the whole well far away to deep in among its burning edges.") \
    X("foam_fall", 0, "Pull", "How hard the bass draws you down and the kick swells the struts.") \
    X("foam_fall", 1, "Filigree", "From wide open webs to fine lace between the struts.") \
    X("foam_fall", 2, "Screw", "How fast you fall and how tightly the well is twisted.") \
    X("foam_fall", 3, "Hue", "Turns the colours of the cells round the wheel.") \
    X("foam_fall", 4, "Coils", "From thin wire cages to full, crowded coils.") \
    X("foam_fall", 5, "Cell depth", "From cells packed close to wide cells with room between.") \
    X("foam_ghost", 0, "Shock", "How far the bass drives the slices apart and the snare knocks them sideways.") \
    X("foam_ghost", 1, "Etching", "From broad smooth rooms to sections etched with rooms in rooms and strata.") \
    X("foam_ghost", 2, "Haunting", "From still straight cuts to slices that wave, turn and drift in the smoke.") \
    X("foam_ghost", 3, "Mist to neon", "From thin pale mist to dense slices in neon ink, through all the hues.") \
    X("foam_ghost", 4, "Rooms", "From a rounded, whole body to one broken into many sharp chambers.") \
    X("foam_ghost", 5, "Slices", "From many thin slices close together to a few thick blocks far apart.") \
    X("foam_ice", 0, "Strike", "How hard the beat strikes the ice and swells the crystal.") \
    X("foam_ice", 1, "Cracks", "From a few great cracks to ice crazed all through.") \
    X("foam_ice", 2, "Drift", "How fast you drift and how far the vault and its cracks twist.") \
    X("foam_ice", 3, "Hue", "Turns the colours of ice, crystal and cracks round the wheel.") \
    X("foam_ice", 4, "Growth", "From a smooth crystal in open air to a spiked one in a full vault.") \
    X("foam_ice", 5, "Nearness", "From a small crystal among small cells to a great one close by.") \
    X("foam_ink", 0, "Pressure", "How hard the kick swells the fingers and springs their tips apart.") \
    X("foam_ink", 1, "Veins", "From plain wet ink to marbled bands veined in fine threads.") \
    X("foam_ink", 2, "Combs", "From still round flowers to ink combed and swirled into feathers.") \
    X("foam_ink", 3, "Paper to night", "From bright inks on pale paper to neon inks in black water.") \
    X("foam_ink", 4, "Splitting", "From a few thick fingers to tips that split again and again.") \
    X("foam_ink", 5, "Depth", "From a flat view close by to a deep tilted bath seen from afar.") \
    X("foam_kaleido", 0, "Room lights", "How strongly rooms light up on their notes and the kick rings outward.") \
    X("foam_kaleido", 1, "Tracery", "From plain polished enamel to tilings engraved inside tilings.") \
    X("foam_kaleido", 2, "Wringing", "From straight pillars to columns that wring and ripple with the tune.") \
    X("foam_kaleido", 3, "Mirror glass", "Turns the colours, from matte stone to deep reflecting glass.") \
    X("foam_kaleido", 4, "Arches", "From thin posts under open lace to great folded fans of stone.") \
    X("foam_kaleido", 5, "Hall height", "From a low crypt you could touch to a soaring cathedral.") \
    X("foam_neon", 0, "Heartbeat", "How far bass and kick swell the cells, their light and their discs.") \
    X("foam_neon", 1, "Worlds within", "From bare cells to discs in discs, with skins inside every membrane.") \
    X("foam_neon", 2, "Vortex", "From foam combed one way to a whirlpool wound up at the rim.") \
    X("foam_neon", 3, "Liquid light", "From threads on black to cells full of liquid light, in other hues.") \
    X("foam_neon", 4, "Star growth", "From fine threads and a round rim to thick skins and thrown off islands.") \
    X("foam_neon", 5, "Curvature", "From a few great cells to a throng of tiny ones.") \
    X("foam_orb", 0, "Breath", "How deep the bowls breathe, the ring runs and the snare cuts the ball.") \
    X("foam_orb", 1, "Oil film", "From smooth pearl and glass to walls crowded with inlaid flowers and rings.") \
    X("foam_orb", 2, "Drift", "From still, clear colours to oil that swirls and folds over every wall.") \
    X("foam_orb", 3, "Pearl to neon", "From pale pearl skins to dark enamel with glowing edges, through all hues.") \
    X("foam_orb", 4, "Facets", "From plain round balls to flat-faced crystals to stars with twenty points.") \
    X("foam_orb", 5, "Cell size", "From narrow cells in thick walls to wide bowls that break into each other.") \
    X("foam_show", 0, "Ripple", "How far each kick swells the cells as it runs outward, wall after wall.") \
    X("foam_show", 1, "Inlay", "From plain enamel to surfaces veined and pooled like marbled paper.") \
    X("foam_show", 2, "Flight", "From a slow drift among still patterns to a flight through flowing ones.") \
    X("foam_show", 3, "Dusk to neon", "Turns the colours through all hues, from soft dusk light to hard neon.") \
    X("foam_show", 4, "Cage to crystal", "From a heavy cage of beams to thin threads and large crystals.") \
    X("foam_show", 5, "Lens", "From a narrow look down one row of cells to a wide view of the whole space.") \
    X("foam_soap", 0, "Swell", "How hard the films swell with the bass and ripple with the kick.") \
    X("foam_soap", 1, "Film thickness", "Thin film with broad bands, or thick film rippled with fine ones.") \
    X("foam_soap", 2, "Wringing", "How far the films are twisted and how wildly their colours stir.") \
    X("foam_soap", 3, "Dye", "Moves the hues, from clear rainbow film to deeply dyed film.") \
    X("foam_soap", 4, "Folds", "How many sheets and folds each film spreads.") \
    X("foam_soap", 5, "Closeness", "From a small floating jewel to being in among the films.") \
    X("fold_lace", 0, "Kick and tug", "How hard kick, snare and bass pull at the curtains and the wall.") \
    X("fold_lace", 1, "Thread", "From thick cut lace to hair-fine thread with lace inside every pearl.") \
    X("fold_lace", 2, "Wind", "From curtains hanging still to curtains wound into a spiral.") \
    X("fold_lace", 3, "Dye", "Turns every colour round the wheel.") \
    X("fold_lace", 4, "Curtains", "From narrow ribbons of pearls to a closed wall of lace.") \
    X("fold_lace", 5, "Distance", "From one pearl close by to the whole hall and its pool.") \
    X("fold_nerve", 0, "Signals", "How hard the nodes, strands and rings answer the music.") \
    X("fold_nerve", 1, "Fibre", "From thick wound roots to threads as fine as hair.") \
    X("fold_nerve", 2, "Writhe", "From straight branches to a tree wound up like a storm.") \
    X("fold_nerve", 3, "Charge", "Turns every colour round the wheel.") \
    X("fold_nerve", 4, "Branching", "From a few far nodes to a crowded tree of many.") \
    X("fold_nerve", 5, "Closeness", "From right up against the branches to the ball far off.") \
    X("fold_onion", 0, "Heartbeat", "How hard beads, shells and rings answer the music.") \
    X("fold_onion", 1, "Strands", "From rings of seven thick strands to ropes of ropes of hair.") \
    X("fold_onion", 2, "Lay", "From smooth true rings to snaking ones with writhing strands.") \
    X("fold_onion", 3, "Skin colour", "Turns every colour round the wheel.") \
    X("fold_onion", 4, "Weave", "From a few open rings to shells woven shut.") \
    X("fold_onion", 5, "Peel", "From in between the shells to the whole onion far off.") \
    X("fold_quartz", 0, "Sprout", "How far kick, snare and hats drive the crystal points out.") \
    X("fold_quartz", 1, "Cut", "From great plain sides to a stone cut into small ones.") \
    X("fold_quartz", 2, "Regrowth", "From straight points in still stone to wound ones in shifting stone.") \
    X("fold_quartz", 3, "Mineral", "Turns every colour round the wheel.") \
    X("fold_quartz", 4, "Girth", "From thin needles in an open hollow to fat gems in thick stone.") \
    X("fold_quartz", 5, "Hollow", "From in among the points to the whole cluster in its geode.") \
    X("fold_scaffold", 0, "Shockwave", "How far the kick swells the masonry and how wide bass opens the windows.") \
    X("fold_scaffold", 1, "Blocks", "From a few great blocks to blocks on blocks on blocks, all inlaid.") \
    X("fold_scaffold", 2, "Shuffle", "From dead square to a swaying temple that shuffles its blocks.") \
    X("fold_scaffold", 3, "Glass fire", "From dark glass to burning glass, in other colours.") \
    X("fold_scaffold", 4, "Inside out", "From solid stone to a temple of nothing but light.") \
    X("fold_scaffold", 5, "Vastness", "From a great temple filling its hall to a small one deep in a vast hall.") \
    X("fold_spire", 0, "Kick hoop", "How far the kick throws the points apart and how hard bass swells the towers.") \
    X("fold_spire", 1, "Masonry", "From great plain blocks to towers on towers on towers, cut and leaded.") \
    X("fold_spire", 2, "Unscrew", "From straight masonry to towers that sway and screw in a wild liquid.") \
    X("fold_spire", 3, "Window fire", "From cold stone to stained glass full of fire, in other colours.") \
    X("fold_spire", 4, "Thorns", "From bare masts to a dense wood of leaning thorn towers.") \
    X("fold_spire", 5, "Clearing", "From long thin towers racing into the deep to a wide clearing round the star.") \
    X("fold_strata", 0, "Fault slip", "How hard the kick bites into the rock and the snare slips the slabs.") \
    X("fold_strata", 1, "Leaves", "From a few great folds to leaves within leaves, finely banded.") \
    X("fold_strata", 2, "Kneading", "From calm straight beds to beds that sway and folds that wander.") \
    X("fold_strata", 3, "Minerals", "Turns the agate and the cave to other minerals.") \
    X("fold_strata", 4, "Split", "From solid rock to paper-thin leaves with light between them.") \
    X("fold_strata", 5, "Cave", "From a crack in close rock to a wide cave through slabs far apart.") \
    X("fold_thorn", 0, "Sap", "How hard each hit runs through thorns, briars and ground.") \
    X("fold_thorn", 1, "Teeth", "From smooth blades and pebbles to teeth upon teeth and deep-cut agate.") \
    X("fold_thorn", 2, "Wring", "From straight thorns on still ground to a bud wrung round and round.") \
    X("fold_thorn", 3, "Venom", "From black thorns with burning edges to full, poisonous colour.") \
    X("fold_thorn", 4, "Bloom", "From a shut, spined pod to a star lying wide open.") \
    X("fold_thorn", 5, "Briar patch", "From right up against the seed to far off in a huge briar.") \
    X("fold_twin", 0, "Dragon pulse", "How hard the kick rings out, the notes light and the walls jump.") \
    X("fold_twin", 1, "Fold depth", "From smooth round walls to nets of small dragons and teeth on teeth.") \
    X("fold_twin", 2, "Sway", "From straight folded paper to a sheet that bends like weed in a tide.") \
    X("fold_twin", 3, "Enamel or neon", "From black walls with burning lines to full bright enamel.") \
    X("fold_twin", 4, "Relief height", "From a flat inlay to towers over a deep bed of fire.") \
    X("fold_twin", 5, "Distance", "From low down among the walls to high over the whole pattern.") \
    X("fold_vault", 0, "Heartbeat", "From a hushed hall to one whose ribs swell and burn on every kick.") \
    X("fold_vault", 1, "Cells", "From broad painted windows to niches in niches, down to the finest bead.") \
    X("fold_vault", 2, "Marbling", "How wildly the liquid stone swirls and how far the pillars are wrung.") \
    X("fold_vault", 3, "Enamel", "From black glass with burning edges to bright enamel and gold.") \
    X("fold_vault", 4, "Tiers", "How deep and how stout the ceiling hangs down into the hall.") \
    X("fold_vault", 5, "Curve", "Bends the ceiling, from a globe that hangs in the sky to a close dome.") \
    X("fractal_dive", 0, "Swell", "How strongly the kick, the bass and the snare lift the land") \
    X("fractal_dive", 1, "Fine lines", "Smooth land, or bands on the mountains and hairs in the valleys") \
    X("fractal_dive", 2, "Winding", "Arms wound one way, straight, or wound the other way") \
    X("fractal_dive", 3, "Colours", "Turns the colours round") \
    X("fractal_dive", 4, "Mountains", "A flat inlay, or towering tables and deep canyons") \
    X("fractal_dive", 5, "Well", "The land as a hill, a plain, or a steep well that you fall down") \
    X("fractal_temple", 0, "Belly and kick", "How the bass fills the towers and the kick runs over the pavement.") \
    X("fractal_temple", 1, "Carving", "From smooth bare spires to deep mouldings and all the small towers.") \
    X("fractal_temple", 2, "Winding", "From upright towers to towers wound like shells.") \
    X("fractal_temple", 3, "Enamel hues", "Turns the hues of stone, pavement and sky; the gold stays.") \
    X("fractal_temple", 4, "Tower on tower", "From one slender spire to a mountain of towers on towers.") \
    X("fractal_temple", 5, "Closing globe", "From a flat endless court to a globe of spires round you.") \
    X("fractal_tunnel", 0, "Swell", "How far the kick, bass and snare move the walls and light them") \
    X("fractal_tunnel", 1, "Canyons", "Shallow cuts in the walls, or deep canyons with high cliffs") \
    X("fractal_tunnel", 2, "Screw", "The walls wound one way, straight, or wound the other way") \
    X("fractal_tunnel", 3, "Colours", "Turns the colours of rings, shores and canyons") \
    X("fractal_tunnel", 4, "Ring width", "Shores that all but touch, or broad turning rings") \
    X("fractal_tunnel", 5, "View width", "Close to the walls, or a wide view down the tunnel") \
    X("glass_bubbles", 0, "Breath", "How hard the kick rings the skins and the bass swells the ball") \
    X("glass_bubbles", 1, "Pearls", "A few great bubbles, or bubbles in every gap down to dust") \
    X("glass_bubbles", 2, "Stream", "Bubbles drift by slowly, or pour through from pole to pole") \
    X("glass_bubbles", 3, "Film", "Thin pale skins, or thick oily rainbows") \
    X("glass_bubbles", 4, "Open out", "A closed ball, or one that opens towards an endless plain") \
    X("glass_bubbles", 5, "Closeness", "The whole ball from across the room, or in among the bubbles") \
    X("glass_caustic", 0, "Struck light", "How hard the kick, snare and bass strike the sheets of light") \
    X("glass_caustic", 1, "Folds", "Two bare sheets, or folds within the folds of the folds") \
    X("glass_caustic", 2, "Wringing", "The tower hangs straight, or is wrung round like a cloth") \
    X("glass_caustic", 3, "Dispersion", "One colour of light, or split through the whole rainbow") \
    X("glass_caustic", 4, "Lens bend", "A pure three-cusped star, or bent until it breaks into curls") \
    X("glass_caustic", 5, "Depth", "The whole tower from far off, or in between its sheets") \
    X("glass_cubes", 0, "Shockwave", "How hard each beat swells the tesseract and sends light through the blocks.") \
    X("glass_cubes", 1, "Windows", "From bare sheets of glass to windows cut within windows within windows.") \
    X("glass_cubes", 2, "Swim", "From still, straight streets to a city that melts while the tesseract turns.") \
    X("glass_cubes", 3, "Night to day", "From black glass with bright edges to glowing blocks, turning all the hues.") \
    X("glass_cubes", 4, "Lean", "Leans the slice through 4D: a city of cubes, then prisms, then octahedra.") \
    X("glass_cubes", 5, "City", "From wide halls of great blocks to small blocks pressing close on every side.") \
    X("glass_drops", 0, "Splash", "How hard the kick, bass and snare strike the liquid") \
    X("glass_drops", 1, "Droplets", "A few fat drops, or a whole splash of them down to spray") \
    X("glass_drops", 2, "Wander", "Drops that keep still, or never stop running together") \
    X("glass_drops", 3, "Dye", "Clear water, or deep dyed glass") \
    X("glass_drops", 4, "Belly", "Flat lenses set apart, or round drops that press together") \
    X("glass_drops", 5, "Nearness", "The whole splash in the air, or right up against its drops") \
    X("glass_gem", 0, "Fire ring", "From a steady glow to a beat that swells the heart and throws rings of fire.") \
    X("glass_gem", 1, "Facets", "From a plain solid with great sides to steps within steps of tiny facets.") \
    X("glass_gem", 2, "Tide", "From a still sky and flat mirrors to a boiling tide and walls that melt.") \
    X("glass_gem", 3, "Tint", "From crystal clear glass to deep coloured glass, turning all the hues.") \
    X("glass_gem", 4, "Cut", "Runs on through the solids, from a tall drop to a flat table cut.") \
    X("glass_gem", 5, "Closeness", "From a small stone over a wide land to a view pressed against the glass.") \
    X("glass_ice", 0, "Growth beat", "How far the beat broadens the blades and lights the ring that runs out.") \
    X("glass_ice", 1, "Branching", "From bare arms to branches on branches on branches.") \
    X("glass_ice", 2, "Curl", "From straight arms to arms and ferns that curl like springs.") \
    X("glass_ice", 3, "Polar light", "From dark clear ice to rainbow ice in polarised light; turns the hues.") \
    X("glass_ice", 4, "Crystal kind", "Runs through the kinds: dendrite, sector, fir, plate, star, fern.") \
    X("glass_ice", 5, "Column", "From one flat cluster to crystals far apart on a long column.") \
    X("glass_knot", 0, "Heartbeat", "How far the beat swells the glass, sends a bulge along it and rocks the eye.") \
    X("glass_knot", 1, "Strands", "From one smooth tube of glass to thick cables filled with twisted canes.") \
    X("glass_knot", 2, "Sway", "From still strands and even films to swaying strands and stirred soap.") \
    X("glass_knot", 3, "Film", "From clear dark air between the strands to thick bright soap; turns the hues.") \
    X("glass_knot", 4, "Knot", "Runs through the knots, simple to hard; in the drop it winds them up.") \
    X("glass_knot", 5, "Turn-over", "From a knot far off and whole to one close by, turned inside out round you.") \
    X("glass_lens", 0, "Swell", "How hard the bass presses the balls together and the kick lights them.") \
    X("glass_lens", 1, "Bounces", "From one plain reflection to windows within windows and finer skies.") \
    X("glass_lens", 2, "Twist", "From true mirrors to mirrors that wind every window into a whirl.") \
    X("glass_lens", 3, "Silver", "From clear silver to mirrors dyed deep in their own colours.") \
    X("glass_lens", 4, "Gaps", "From balls standing far apart to balls pressed into each other.") \
    X("glass_lens", 5, "Nearness", "From the whole cluster far away to right up at the gap; wider in the drop.") \
    X("glass_marble", 0, "Swell", "How hard bass and beat push the slices and the light inside.") \
    X("glass_marble", 1, "Lace depth", "From plain wheels to holes ringed by holes ringed by holes.") \
    X("glass_marble", 2, "Twist", "Straight canes, or everything wrung to a screw and pulled out of flat.") \
    X("glass_marble", 3, "Fire", "From dark smoked glass to glass burning from inside, through other hues.") \
    X("glass_marble", 4, "Unstack", "One solid rod, or slices flung wide and tumbling round each other.") \
    X("glass_marble", 5, "Lean", "From the side of the rod to straight down the middle of it.") \
    X("glass_orb", 0, "Swell", "How far the music swells the pearls and how strong the climbing ring is.") \
    X("glass_orb", 1, "Pearls in pearls", "From a few smooth balls to pearls set with pearls set with pearls.") \
    X("glass_orb", 2, "Spiral", "From images at rest to images that wind into spirals in a wilder sky.") \
    X("glass_orb", 3, "Milk to ink", "From pale milk glass to black glass with lit edges, in other colours.") \
    X("glass_orb", 4, "Kiss", "From small beads far apart to great caps that press against each other.") \
    X("glass_orb", 5, "Inside out", "From a ball far off over its ground to the inside of a greater ball.") \
    X("glass_pool", 0, "Shaking", "How hard the music drives the water: from a quiet pool to leaping towers.") \
    X("glass_pool", 1, "Fine waves", "From one smooth set of waves to towers on towers with threads laid in.") \
    X("glass_pool", 2, "Slide", "From a strict star of waves to waves that slide apart, and wind in the drop.") \
    X("glass_pool", 3, "Deep dye", "From clear water over a bright mosaic to dark dyed water, in other colours.") \
    X("glass_pool", 4, "Towers", "From round swells to thin, steep, stepped spires.") \
    X("glass_pool", 5, "Depth", "From a shallow dish close by to a deep pool in a high hall.") \
    X("glass_prism", 0, "Snap", "How far the hits throw the hinges open and make the stones and the wall swell.") \
    X("glass_prism", 1, "Splinters", "From one great stone, through prisms on prisms, down to fine splinters.") \
    X("glass_prism", 2, "Pinwheel", "From strict straight arms to arms, and a shaft, that wind like a pinwheel.") \
    X("glass_prism", 3, "Dispersion", "From clear pale glass to glass that burns in every colour of the fan.") \
    X("glass_prism", 4, "Fold", "From a flat open window to a crystal folded shut on both sides.") \
    X("glass_prism", 5, "Way In", "From a stone far away to close against it; in the drop, a wider shaft.") \
    X("glow_vortex", 0, "Beat", "From a calm drift to light that runs down the tunnel on every beat.") \
    X("glow_vortex", 1, "Windings", "From plain ropes of light to strands wound of strands, three deep.") \
    X("glow_vortex", 2, "Drag", "From smoke lying still on the wall to smoke wound round every ring.") \
    X("glow_vortex", 3, "Smoke", "Turns every hue and thickens the smoke from a veil to solid colour.") \
    X("glow_vortex", 4, "Ring body", "From thin threads of light to ropes as fat as an arm.") \
    X("glow_vortex", 5, "Spacing", "From rings crowding one another to rings far apart down the tunnel.") \
    X("gyroid_cavern", 0, "Bend and tear", "How far bass, kick and snare bend space and tear the walls open.") \
    X("gyroid_cavern", 1, "Lace", "From smooth closed walls to lace within lace within lace.") \
    X("gyroid_cavern", 2, "Current", "How fast the rivers run and how fast you swim along with them.") \
    X("gyroid_cavern", 3, "Two rivers", "Turns the hues of the warm river and the cold one, and their walls.") \
    X("gyroid_cavern", 4, "Labyrinth", "Which of the endless labyrinths it is, and how thick its walls.") \
    X("gyroid_cavern", 5, "Hall size", "From narrow passages close by to wide halls seen from afar.") \
    X("hex_hive", 0, "Kick start", "How far a kick makes the cells gape as its ring runs through the hive.") \
    X("hex_hive", 1, "Small combs", "From bare plates to plates that each carry a whole small comb.") \
    X("hex_hive", 2, "Folding", "How fast the cells fold in and open on their hidden side.") \
    X("hex_hive", 3, "Enamel", "The colours of the plates and of the light inside the cells.") \
    X("hex_hive", 4, "Standing open", "From a closed wall to cells that all stand half folded.") \
    X("hex_hive", 5, "Vault", "From a low open floor of cells to a tube closed all round you.") \
    X("hexgrid", 0, "Rising keys", "How far bass, kick and spectrum lift the tiles, ring by ring.") \
    X("hexgrid", 1, "Fine lattice", "From plain polished tops to a lattice within the lattice, engraved.") \
    X("hexgrid", 2, "Splitting", "How fast the tiles come apart into seven, and how fast we circle.") \
    X("hexgrid", 3, "Light colours", "Turns the hues of the tiles and of the light in the joints.") \
    X("hexgrid", 4, "Tall tiles", "From a floor polished flat to high terraces and pillars.") \
    X("hexgrid", 5, "Low or high", "From close over a few great tiles to high above the whole grid.") \
    X("hollow_bone", 0, "Ring of light", "How hard the music moves the rings of light, the windows and the petals.") \
    X("hollow_bone", 1, "Marbling", "From bare ivory to marble running over the whole vault.") \
    X("hollow_bone", 2, "Eclipse", "Moves sun and moon from far apart to a full black eclipse.") \
    X("hollow_bone", 3, "Sky light", "Turns the colours, from a pale morning to a burning dusk.") \
    X("hollow_bone", 4, "Lace", "From solid stone to a sponge eaten away to a net.") \
    X("hollow_bone", 5, "Windows", "From narrow star windows to one vast opening.") \
    X("hollow_cave", 0, "Footfall", "How hard the beat strikes the hall and swells its arches.") \
    X("hollow_cave", 1, "Tracery", "From plain openings to arches within arches within arches.") \
    X("hollow_cave", 2, "Unwind", "Winds the hall up like a screw, to the left or to the right.") \
    X("hollow_cave", 3, "Stone", "Plain pale stone, flowing marble, then gold.") \
    X("hollow_cave", 4, "Architect", "Which palace it is: cathedral, mosque, cave, pavilion or temple.") \
    X("hollow_cave", 5, "Vault", "From a low crypt to a towering cathedral.") \
    X("hollow_coral", 0, "Swim stroke", "How strongly each kick runs out through the sheets and the star's needles.") \
    X("hollow_coral", 1, "Veins and hems", "From plain silk to deep veins, agate rings and lace at the hems.") \
    X("hollow_coral", 2, "Current", "How far the current swings the folds, bends the fans and swirls the marbled sea.") \
    X("hollow_coral", 3, "Reef light", "Turns the colours of the ruffle, the reef and the sea together.") \
    X("hollow_coral", 4, "Skirt opening", "Closes the ruffle to a bud or throws its skirts wide open.") \
    X("hollow_coral", 5, "Dive depth", "From sunlit shallows close by, down to a dark deep that only the star lights.") \
    X("hollow_hive", 0, "Cell pulse", "How hard the music moves the irises, the petals and the waves of gold.") \
    X("hollow_hive", 1, "Filigree", "From bare enamel to deep gold engraving on every bar and pane.") \
    X("hollow_hive", 2, "Honey melt", "From crisp bars to a comb drowned in liquid honey.") \
    X("hollow_hive", 3, "Enamel", "Turns the colours, and takes the comb from soft lacquer to polished metal.") \
    X("hollow_hive", 4, "Petals", "From a sealed solid to one with every side flung wide open.") \
    X("hollow_hive", 5, "Comb fold", "Folds the fractal comb down tight or spreads it past the frame.") \
    X("hollow_neuron", 0, "Firing", "How hard the music drives the charge, the arcs and the cage of threads.") \
    X("hollow_neuron", 1, "Fine threads", "From smooth cables to threads scored and beaded all over.") \
    X("hollow_neuron", 2, "Winding", "From straight loose strands to tightly wound braids.") \
    X("hollow_neuron", 3, "Inner light", "Turns the colours, and takes the threads from matt to lit from inside.") \
    X("hollow_neuron", 4, "Unravel", "From two closed cables to cages within cages of thread.") \
    X("hollow_neuron", 5, "Lantern", "From a thin spindle to a globe of threads that fills the frame.") \
    X("hollow_ribs", 0, "Core kick", "How hard the beat swells the rings and stretches their blades.") \
    X("hollow_ribs", 1, "Lace blades", "From bare hoops to long blades and fine lace.") \
    X("hollow_ribs", 2, "Writhe", "From flat rings to ribbons turning over and over.") \
    X("hollow_ribs", 3, "Sky", "From deep night through dusk to a blazing sky.") \
    X("hollow_ribs", 4, "Which form", "Atom, well, globe, flower, rosette, orrery and back.") \
    X("hollow_ribs", 5, "Distance", "From in among its rings to far away over the triangle floor.") \
    X("hollow_roots", 0, "Sap", "How big a bulge of glowing sap each kick sends down the trunks.") \
    X("hollow_roots", 1, "Bark", "From smooth wood and plain glass to deeply cut bark and finely banded glass.") \
    X("hollow_roots", 2, "Plait", "How tightly the trunks wind about each other and how far they swirl.") \
    X("hollow_roots", 3, "Glass and gold", "Turns the colours of the stained glass and gilds the leading between the panes.") \
    X("hollow_roots", 4, "Cage", "Shuts the roots tight round the seed or opens them into a wide thin cage.") \
    X("hollow_roots", 5, "Cave depth", "Moves the tree close up or far off in a wider cave.") \
    X("hollow_shell", 0, "Growth beat", "How hard the lip, the thorns, the lamp and the waves of growth answer the drums.") \
    X("hollow_shell", 1, "Script", "From blank ivory to a dense dark script of tents within tents.") \
    X("hollow_shell", 2, "Species drift", "Moves the shell on to other species and stirs the rings of the hall.") \
    X("hollow_shell", 3, "Pigment", "Turns the colours, from natural brown ink to bright coloured ink.") \
    X("hollow_shell", 4, "Thorns", "From a smooth shell to a thorned and ribbed murex.") \
    X("hollow_shell", 5, "Spire", "From a low flat coil to a tall narrow tower.") \
    X("hollow_sinew", 0, "Pluck", "How hard the notes pluck the cords and the beat swells and swings the knot.") \
    X("hollow_sinew", 1, "Sinew weave", "From smooth bare strands to deep rope split into fine fibres.") \
    X("hollow_sinew", 2, "Unravel", "From wound tight to pulled apart round a burning core.") \
    X("hollow_sinew", 3, "Skin", "Raw flesh, coloured enamel, then gold.") \
    X("hollow_sinew", 4, "Knot", "Which knot it is tied in: trefoil, flower, star or spiral.") \
    X("hollow_sinew", 5, "Stage", "From right up against the strands to a small knot in a great chamber.") \
    X("hollow_throat", 0, "Kick swell", "How hard the music swells, turns and ripples everything.") \
    X("hollow_throat", 1, "Wax to lace", "From smooth wax to fractal lace engraved at every size.") \
    X("hollow_throat", 2, "Melt", "From crisp crystal to shapes and bands running together.") \
    X("hollow_throat", 3, "Skin light", "Turns the colours, and takes the surface from matt to a wet mirror.") \
    X("hollow_throat", 4, "Bloom", "From a small shut jewel to a wide star made of stars.") \
    X("hollow_throat", 5, "Inside out", "From a closed tunnel to a ring world hanging in the sky.") \
    X("jelly_abyss", 0, "Breathing", "How deep the shells breathe with the bass and flash with the drums.") \
    X("jelly_abyss", 1, "Nets in nets", "From open hexagons to a finer net in each pore, and one in that.") \
    X("jelly_abyss", 2, "Drift", "How fast the lanterns turn, drift and tumble in the water.") \
    X("jelly_abyss", 3, "Glow colour", "The hues of glass, water and heart, all turning together.") \
    X("jelly_abyss", 4, "Glass weight", "From hair-fine threads to heavy, rounded tracery.") \
    X("jelly_abyss", 5, "Depth", "From a lantern far out in the dark to one we stand inside.") \
    X("julia", 0, "Heave", "From a calm column to drums that heave, twist and flash on every beat.") \
    X("julia", 1, "Lace", "From smooth polished lobes to the finest lace and inlay within inlay.") \
    X("julia", 2, "Shape walk", "From sets that hold their shape to sets that keep turning into others.") \
    X("julia", 3, "Enamel", "Turns every hue and goes from dark stone to lit enamel.") \
    X("julia", 4, "Sawing", "From a few tall plain blocks to thin stepped plates, far apart.") \
    X("julia", 5, "Standing back", "From right up against the wall to the whole court of columns.") \
    X("kaleido", 0, "Tumble", "How far the glass is thrown on the beat and how bright the kick runs") \
    X("kaleido", 1, "Cane work", "From clear plain glass to chips and rods full of flowers and threads") \
    X("kaleido", 2, "Turning", "How far the window swings round and how deep it wanders in the images") \
    X("kaleido", 3, "Polariser", "Turns all the colours of the glass, the light and the rim") \
    X("kaleido", 4, "Mirrors", "From two or three wide images to a ring of many narrow ones") \
    X("kaleido", 5, "Window", "From the whole fractal rim seen at once to close among the glass") \
    X("kifs", 0, "Kick wave", "How hard the music opens the figure and sends light outward.") \
    X("kifs", 1, "Engraving", "From heavy beams and plain plates to fine wire and dense engraving.") \
    X("kifs", 2, "Winding", "How far the triangles in the triangles wind, and space with them.") \
    X("kifs", 3, "Enamel", "Turns the enamel, rims and rooms to other colours.") \
    X("kifs", 4, "Young ones", "From one bare figure to a cluster of clusters at its corners.") \
    X("kifs", 5, "Distance", "From close among the corners to far off in its great rooms.") \
    X("lava", 0, "Heave", "How far bass lifts the crust and each kick runs hot along the seams") \
    X("lava", 1, "Crust grain", "From smooth bare plates to ropes, wrinkles and glowing hairline cracks") \
    X("lava", 2, "Tilt", "From a calm level crust to plates that tip, ride up and dive under") \
    X("lava", 3, "Fire colour", "Turns the colours of fire, crust and sky together") \
    X("lava", 4, "Open sea", "From a closed crust with thin seams to narrow rafts on an open sea") \
    X("lava", 5, "Roundness", "From a flat plain seen close by to a small round world seen whole") \
    X("loom_basket", 0, "Squeeze", "How far bass, kick and snare squeeze, light and loosen the baskets.") \
    X("loom_basket", 1, "Canes", "From smooth broad canes laid close to ropes of three plies with gaps.") \
    X("loom_basket", 2, "Turning", "How far the baskets turn against each other.") \
    X("loom_basket", 3, "Dye", "Turns the colours of the canes and of the air behind them.") \
    X("loom_basket", 4, "Whirls", "From thin straps with one whirl to broad ones with whirls all over.") \
    X("loom_basket", 5, "Distance", "From close against the weave to a view of the whole basket.") \
    X("loom_braid", 0, "Lift", "How far the music throws the ribbons: billow, slip and the kick's wave.") \
    X("loom_braid", 1, "Plaiting", "From plain satin to ribbons plaited of bands of threads.") \
    X("loom_braid", 2, "Wringing", "Winds the whole braid into a whorl, one way or the other.") \
    X("loom_braid", 3, "Dye", "Turns the hues of ribbons, edges and sky.") \
    X("loom_braid", 4, "Ribbons", "From thin strands with air between to broad close ribbons.") \
    X("loom_braid", 5, "Canopy", "From steep spires seen near to wide flat canopies.") \
    X("loom_cloth", 0, "Gusts", "How far the music blows and folds the cloth and shoots the shuttle.") \
    X("loom_cloth", 1, "Figure", "From plain satin to the woven figure in all its sizes, finely creased.") \
    X("loom_cloth", 2, "Drift", "Draws the folds aslant, one way or the other.") \
    X("loom_cloth", 3, "Dye", "Turns the hues of warp, weft and metal thread.") \
    X("loom_cloth", 4, "Weave", "From coarse open net to fine close satin.") \
    X("loom_cloth", 5, "Folds", "From an almost smooth sheet to loop laid on loop.") \
    X("loom_cocoon", 0, "Breath", "How far the music swells, turns and lights the silk.") \
    X("loom_cocoon", 1, "Strands", "From one smooth sheen to bundles of bundles, hair by hair.") \
    X("loom_cocoon", 2, "Slits", "From skins wound shut to wide spiral slits that show the next one.") \
    X("loom_cocoon", 3, "Dye", "Turns the hues of silk, light and dusk.") \
    X("loom_cocoon", 4, "Silk", "From gossamer you see through to thick bright silk.") \
    X("loom_cocoon", 5, "Shape", "From round cocoons to long spindles.") \
    X("loom_curtain", 0, "Ripple", "How far bass turns the gauzes and each kick ripples the cloth.") \
    X("loom_curtain", 1, "Lace", "From plain sheer cloth to threads that are nets themselves.") \
    X("loom_curtain", 2, "Billow", "From cloth that hangs still to cloth that swings and swells.") \
    X("loom_curtain", 3, "Dye", "Turns the colours of thread, cloth and the light behind.") \
    X("loom_curtain", 4, "Magic angle", "From huge hexagons to many small ones, by a hair's turn.") \
    X("loom_curtain", 5, "Folds", "From flat cloth to deep folds, and from low to tall lanterns.") \
    X("loom_net", 0, "Swelling", "How far the music blows up the yarn and sends bulges along it.") \
    X("loom_net", 1, "Wool", "From smooth thread to thread knitted of finer thread.") \
    X("loom_net", 2, "Stretch", "Pulls the cloth askew, one way or the other.") \
    X("loom_net", 3, "Dye", "Turns the hues of yarn, inlaid columns and air.") \
    X("loom_net", 4, "Stitches", "From loose thin lace to tight and full stitches.") \
    X("loom_net", 5, "Distance", "From close among the loops to the wide cloth.") \
    X("loom_rope", 0, "Jolt", "How far bass winds the rope and each kick throws its loops out.") \
    X("loom_rope", 1, "Lay", "From smooth cords to deep yarns with finer yarns spun in them.") \
    X("loom_rope", 2, "Swing", "From loops that stand still to loops that whip about.") \
    X("loom_rope", 3, "Dye", "Turns the colours of the rope, its loops and the wall.") \
    X("loom_rope", 4, "Loops", "From a bare rope to long loops with loops of their own.") \
    X("loom_rope", 5, "Lantern", "From close up to far off, and how wide the rope flies open.") \
    X("loom_sail", 0, "Wind", "How hard the bass fills the sails and the kick sends gusts through.") \
    X("loom_sail", 1, "Openings", "From whole cloth to sails that hang open with smaller ones within.") \
    X("loom_sail", 2, "Swing", "How far the rigs turn about their masts.") \
    X("loom_sail", 3, "Dye", "Turns the colours of cloth, sky and water.") \
    X("loom_sail", 4, "Sails", "How many sails the great mast carries, and how broad they are.") \
    X("loom_sail", 5, "Distance", "From right under the sails to a wide view of the fleet.") \
    X("loom_spokes", 0, "Pluck", "How far the notes blur the strings and the kick's ring of light shows.") \
    X("loom_spokes", 1, "Fine thread", "From a few thick cords to thin thread with finer thread between.") \
    X("loom_spokes", 2, "Glide", "From webs that keep their shape to webs that tie themselves anew.") \
    X("loom_spokes", 3, "Dye", "Turns the colours of thread, glass and sky.") \
    X("loom_spokes", 4, "Multiplier", "From plain open cones to roses and stars with many points.") \
    X("loom_spokes", 5, "Funnel", "From a flat wheel close by to a deep funnel seen from afar.") \
    X("loom_spool", 0, "Plump", "How far bass plumps the rings and kicks run a swelling round the thread.") \
    X("loom_spool", 1, "Thread", "From a few bold threads to fine gauze wound close.") \
    X("loom_spool", 2, "Roll", "How fast the windings roll inside each other, and how far the rings sway.") \
    X("loom_spool", 3, "Dye", "Turns the colours of the threads, the silk cores and the air behind.") \
    X("loom_spool", 4, "Windings", "From one plain ring to rings wound inside rings, four deep.") \
    X("loom_spool", 5, "Distance", "From close among the threads to a view of the linked rings.") \
    X("lucid_bulge", 0, "Breath", "How far bass and kick swell the domes and light the cells") \
    X("lucid_bulge", 1, "Cells in cells", "From plain honeycomb to cells holding wheels, spirals and cells again") \
    X("lucid_bulge", 2, "Winding", "From straight rows to spirals wound tight and bent") \
    X("lucid_bulge", 3, "Skin colour", "Turns all the colours of the skin and its cells") \
    X("lucid_bulge", 4, "Swelling", "From a flat skin with low buttons to great spined domes") \
    X("lucid_bulge", 5, "Room", "From a small close hollow to a wide one with the domes far apart") \
    X("lucid_disc", 0, "Doming", "How far bass and kick swell the discs and send waves over them") \
    X("lucid_disc", 1, "Medallions", "From solid tiles with small rosettes to tiles filled with fine lace") \
    X("lucid_disc", 2, "Ruffle", "From an even disc to one that waves at the edge like a leaf") \
    X("lucid_disc", 3, "Enamel", "Turns all the colours of ribs, enamel and glass") \
    X("lucid_disc", 4, "Tile cut", "Moves the ribs across their triangle: other tiles, no break") \
    X("lucid_disc", 5, "Tilt", "From straight in front of the discs to seeing the stack from the side") \
    X("lucid_hive", 0, "Pressure", "How far bass and kick swell the walls and light the cells") \
    X("lucid_hive", 1, "Inlay", "From plain glazed faces to faces cut into fine foam") \
    X("lucid_hive", 2, "Swapping", "From even cells to cells that shrink, slip and change places") \
    X("lucid_hive", 3, "Glaze", "Turns all the colours of walls, bars and films") \
    X("lucid_hive", 4, "Openness", "From a hive shut on every side to one of bare bars") \
    X("lucid_hive", 5, "Depth", "From a long view of the hive to standing wide-eyed inside it") \
    X("lucid_ink", 0, "Billow", "How far the paper heaves with bass and kick, and how bright notes glow") \
    X("lucid_ink", 1, "Fine combs", "From a few broad inks to a crowd of threads as thin as hair") \
    X("lucid_ink", 2, "Swirl", "Stirs the bath: straight feathers turn to curls, and the edges lift") \
    X("lucid_ink", 3, "Inks", "Turns the whole set of inks round, from one end of the shelf to the other") \
    X("lucid_ink", 4, "Combing", "Plain stripes, feathers, chevrons, shells: how often a comb goes through") \
    X("lucid_ink", 5, "Winding", "From a wide loose roll with room inside to one wound tight, turn on turn") \
    X("lucid_lattice", 0, "Swell", "How far bass, kick and snare swell the stars and slide the crystal") \
    X("lucid_lattice", 1, "Inlay", "From plain polished faces to faces cut with the whole pattern again") \
    X("lucid_lattice", 2, "Slip", "From perfect symmetry to a crystal slid out of true and wound up") \
    X("lucid_lattice", 3, "Minerals", "Turns all the colours of the crystal and the light behind it") \
    X("lucid_lattice", 4, "Stars", "From round gems standing apart to long needles joined by fine wires") \
    X("lucid_lattice", 5, "Distance", "From close among the stars to far off with the whole cluster in view") \
    X("lucid_mandala", 0, "Bloom", "How far the music lifts the petals and turns the rings") \
    X("lucid_mandala", 1, "Coastline", "From broad calm islands to islands within islands, every tile inlaid") \
    X("lucid_mandala", 2, "Whirl", "Winds every ring of petals against the next, one way or the other") \
    X("lucid_mandala", 3, "Enamel", "Turns all the colours of the flower and the sea") \
    X("lucid_mandala", 4, "Petals", "From a flat snowflake to a deep cup of upright petals") \
    X("lucid_mandala", 5, "Height", "From close over the petals to high above the whole flower") \
    X("lucid_mirror", 0, "Swing", "How far bass, kick and snare push the bloom and knock the mirrors") \
    X("lucid_mirror", 1, "Ornament", "From bare glass to mirrors set with rings of rings and veined petals") \
    X("lucid_mirror", 2, "Winding", "Winds the petals into a spiral, one way or the other") \
    X("lucid_mirror", 3, "Tint", "Turns all the colours of bloom, glass and light") \
    X("lucid_mirror", 4, "Bloom", "From a round smooth bud to a burst of long petals") \
    X("lucid_mirror", 5, "Bulge", "From close in among the petals to mirrors swollen into balls") \
    X("lucid_petal", 0, "Swell", "How far the music swells the petals, throws them round and sends rings") \
    X("lucid_petal", 1, "Rulings", "From clear glass to lines within lines within lines") \
    X("lucid_petal", 2, "Spiral", "Winds the rulings into spirals, one way or the other") \
    X("lucid_petal", 3, "Nectar", "Turns all the colours of the flower") \
    X("lucid_petal", 4, "Opening", "From a tight knot to petals flung open past the edge of the frame") \
    X("lucid_petal", 5, "Depth", "From inside the heart to far outside the flower") \
    X("lucid_spiral", 0, "Swell", "How far the kick lifts the courts and the bass raises the towers") \
    X("lucid_spiral", 1, "Carving", "From plain lacquer to floors, steps and vaults inlaid with fine lines") \
    X("lucid_spiral", 2, "Bow", "From straight ways to ways that bend, bow and swim") \
    X("lucid_spiral", 3, "Lacquer", "Turns the colours of steps, floors, glass and sky") \
    X("lucid_spiral", 4, "Towers", "From low roofs and thin galleries to tall towers and fat vaults") \
    X("lucid_spiral", 5, "Pit", "From a hill of steps through a flat court to a deep pit") \
    X("lucid_tunnel", 0, "Gulp", "How far kick and bass move the wall of the tunnel") \
    X("lucid_tunnel", 1, "Fronts", "From a few broad smooth waves to many fine ones with lines between") \
    X("lucid_tunnel", 2, "Coil", "From a straight tunnel to one that screws round and swings") \
    X("lucid_tunnel", 3, "Reagent", "Turns the colours of the waves and of the light at the end") \
    X("lucid_tunnel", 4, "Brood", "From single spirals to spirals full of spirals") \
    X("lucid_tunnel", 5, "Funnel", "From a tube without end to a wide open bowl") \
    X("lucid_vortex", 0, "Surge", "How high the kick stands in the water and how the seas swell") \
    X("lucid_vortex", 1, "Dye", "Broad quiet bands, or dye folded finer and finer inside every whirl") \
    X("lucid_vortex", 2, "Winding", "Whirls in rings, or wound into tight spirals") \
    X("lucid_vortex", 3, "Tide", "The colours of the water") \
    X("lucid_vortex", 4, "Whirls", "Thin smooth spouts, or thick ones where whirls stand out as knots") \
    X("lucid_vortex", 5, "Gap", "Two seas that nearly touch, or a high open hall of spouts") \
    X("lucid_weave", 0, "Billow", "How deep the veils ripple and how far the kick folds them") \
    X("lucid_weave", 1, "Plies", "Plain bands, or plaits made of plaits") \
    X("lucid_weave", 2, "Knots", "A straight plain weave, or winding strands all turns and loops") \
    X("lucid_weave", 3, "Dye", "The colours of the strands") \
    X("lucid_weave", 4, "Lace", "Tight cord, or open lace") \
    X("lucid_weave", 5, "Mesh", "Thick close netting, or fine strands with wide air between") \
    X("mandala_dome", 0, "Note Lift", "How high each of the nine triangles rises, and how bright, on its note.") \
    X("mandala_dome", 1, "Domes in Domes", "From bare terraces to a small dome in every triangle, finely cut.") \
    X("mandala_dome", 2, "Winding", "How the plan is wound round its middle, left or right, and we circle.") \
    X("mandala_dome", 3, "Enamel Hues", "Turns enamel, rims and sky together through the circle of hues.") \
    X("mandala_dome", 4, "Dome Height", "From a nearly flat drawing to a steep tower of terraces.") \
    X("mandala_dome", 5, "Distance", "From close above the middle to far enough to see the petals whole.") \
    X("mandel", 0, "Tick", "How hard the beat drives the wheels and the kick lights the works") \
    X("mandel", 1, "Inner wheels", "From bare wheels to jewelled wheels within wheels within wheels") \
    X("mandel", 2, "Travel", "From staying above the whole set to diving in and out of its edge") \
    X("mandel", 3, "Metal", "Turns the colours of the metals, the jewels and the light below") \
    X("mandel", 4, "Openwork", "From stout solid works to thin openwork on a perfectly round set") \
    X("mandel", 5, "Closeness", "From the whole clock seen at once to deep inside its wheels") \
    X("mandelbox_cathedral", 0, "Swell", "How far bass, kick and snare move the walls and light the windows") \
    X("mandelbox_cathedral", 1, "Tracery", "From bare smooth masonry to gilded nets and the finest beading") \
    X("mandelbox_cathedral", 2, "Lean", "Turns every fold from one side to the other, with a straight church between") \
    X("mandelbox_cathedral", 3, "Glass and stone", "Turns the colours of stone, gilding and windows together") \
    X("mandelbox_cathedral", 4, "Openness", "From closed round walls to walls parted into ribs with light between") \
    X("mandelbox_cathedral", 5, "Width", "From a narrow nave seen close to a wide one seen all at once") \
    X("menger_core", 0, "Travel", "How far the cut swings through its shapes, and how hard the kick swells it") \
    X("menger_core", 1, "Stars in stars", "From great plain stars to five sizes of star with fine inlay") \
    X("menger_core", 2, "Twist", "Turns the sizes of star against each other, one way or the other") \
    X("menger_core", 3, "Colour", "Turns all the hues of lacquer, rims and marble") \
    X("menger_core", 4, "Openness", "From solid lacquer with small stars to a thin scaffold of rims") \
    X("menger_core", 5, "Depth", "From sheets close together and near to sheets far apart and wide") \
    X("merkaba_grid", 0, "Swell", "How far the kick, the bass and the snare move the stars") \
    X("merkaba_grid", 1, "Inlay", "Plain faces, triangles in triangles, or those ringed with fine lines") \
    X("merkaba_grid", 2, "Wring", "Space wrung one way, straight, or wrung the other way") \
    X("merkaba_grid", 3, "Colours", "Turns the colours of faces, edges and rods") \
    X("merkaba_grid", 4, "Small stars", "Bare tetrahedra, or great stars on every point") \
    X("merkaba_grid", 5, "Grid size", "A tight grid, or a wide open one") \
    X("metaballs", 0, "Struck drop", "How strongly a kick makes the threads swell and ring") \
    X("metaballs", 1, "Oil film", "From clear glass to a thick film of oil that swirls in colours") \
    X("metaballs", 2, "Sway and roll", "How far the threads sway, the drops turn and the net bends") \
    X("metaballs", 3, "Colours", "The colours of the liquid and of the light in it") \
    X("metaballs", 4, "Budding", "From bare threads to drops on drops on drops") \
    X("metaballs", 5, "Net", "From close beside one thread to a net of beads that fills all of space") \
    X("morphogen", 0, "Swell", "From an even stair to flowers that cup, open and leap with the kick") \
    X("morphogen", 1, "Generations", "From one calm wave to five generations of frill upon frill") \
    X("morphogen", 2, "Lean", "The waves curl one way, run straight out, or curl the other way") \
    X("morphogen", 3, "Colour", "Turns all the hues of sheet, veins and rims") \
    X("morphogen", 4, "Growth", "From a nearly flat stair to a rim far too long for its place") \
    X("morphogen", 5, "Storeys", "From turns packed close together to turns far apart") \
    X("nebula", 0, "Shock front", "How far the beat swells the bubbles and drives its light into the gas.") \
    X("nebula", 1, "Filaments", "From broad soft folds of gas to fine torn threads.") \
    X("nebula", 2, "Eddies", "From gas at rest to gas wound up round its star.") \
    X("nebula", 3, "Element", "Which gas is burning: turns the colours of front, hollow and dust.") \
    X("nebula", 4, "Pillars", "From a smooth wall to long pillars that reach in for the star.") \
    X("nebula", 5, "Hollow", "From a narrow cave to a hollow wide as a sky.") \
    X("nebula_cluster", 0, "Core beat", "How hard the burning core beats and lights the palace") \
    X("nebula_cluster", 1, "Filigree", "From smooth plain vaults to masonry folded ever finer") \
    X("nebula_cluster", 2, "Melting walls", "From still stone to a palace that keeps flowing into new shapes") \
    X("nebula_cluster", 3, "Jewel colour", "Turns the hues, and bright enamel into dark polished metal") \
    X("nebula_cluster", 4, "Lace", "From whole painted worlds to open lace round a fire") \
    X("nebula_cluster", 5, "Hall size", "From a tight shrine to a great wide hall") \
    X("nebula_dust", 0, "Powder burst", "How hard each kick shakes the body and throws rings over the sand.") \
    X("nebula_dust", 1, "Wax to coral", "From smooth melted wax to the finest carved coral.") \
    X("nebula_dust", 2, "Whirl", "Winds the body and the tower one way or the other and feeds the whirlwind.") \
    X("nebula_dust", 3, "Chalk to opal", "From pale dry chalk to dark glassy opal.") \
    X("nebula_dust", 4, "Solid to dust", "From one whole body to a cloud of drifting grains.") \
    X("nebula_dust", 5, "Fill the sky", "From a small body over the heap to a huge one that fills the sky.") \
    X("nebula_flight", 0, "Star pulse", "How far the star leaps out with each kick.") \
    X("nebula_flight", 1, "Cliff carving", "From broad slabs to finely carved ledges.") \
    X("nebula_flight", 2, "Canyon roll", "Rolls the canyon round you and bends the road.") \
    X("nebula_flight", 3, "Dawn to neon", "Shifts the canyon from dawn stone to neon seams.") \
    X("nebula_flight", 4, "Needle to petal", "Thins the star to needles or spreads it into broad petals.") \
    X("nebula_flight", 5, "Canyon width", "Squeezes the cliffs in or lets them fall far back.") \
    X("nebula_horizon", 0, "Record ripple", "How high each kick's wave runs out through the disc.") \
    X("nebula_horizon", 1, "Groove depth", "Flattens the record or cuts its patterns deep.") \
    X("nebula_horizon", 2, "Gear twist", "Winds the rings against one another.") \
    X("nebula_horizon", 3, "Ink colours", "Walks the inks round the palette.") \
    X("nebula_horizon", 4, "Warp the disc", "Tips the rings out of flat, one way or the other.") \
    X("nebula_horizon", 5, "Lean over it", "Stands you far off, or leans you in over the hole until it fills the view.") \
    X("nebula_nova", 0, "Star burst", "How far the star spikes and the seed swells on each kick.") \
    X("nebula_nova", 1, "Filigree", "From big smooth buds to fine crowded coral.") \
    X("nebula_nova", 2, "Inner twist", "Winds every generation of arms against the last.") \
    X("nebula_nova", 3, "Enamel to glow", "Turns the seed from painted enamel to light.") \
    X("nebula_nova", 4, "Crown or lotus", "Slides the arms between a five-pointed crown and a lotus.") \
    X("nebula_nova", 5, "Open the seed", "Grows the seed and hollows it round its star.") \
    X("nebula_pillars", 0, "Climbing swell", "How strongly each kick sends a swelling up the plaits.") \
    X("nebula_pillars", 1, "Strand gaps", "Packs the strands into one trunk or thins them until light shows between.") \
    X("nebula_pillars", 2, "Plait twist", "How tightly every strand winds round its neighbours.") \
    X("nebula_pillars", 3, "Bark to neon", "Moves the plaits from dark bark to glowing film colours.") \
    X("nebula_pillars", 4, "Round to square", "Melts the strands between round roots and square cut towers.") \
    X("nebula_pillars", 5, "Branch spread", "Closes the crown into a column or throws the branches wide.") \
    X("nebula_pulsar", 0, "Star beat", "How hard the star swells and throws rings over sky and sea") \
    X("nebula_pulsar", 1, "Fold detail", "From a smooth solid to a finely carved and jewelled fractal") \
    X("nebula_pulsar", 2, "Field storm", "From calm stripes and tight ropes to a swirling sea and wild cages") \
    X("nebula_pulsar", 3, "Inks", "Turns the colours, and the star from enamel into black mirror") \
    X("nebula_pulsar", 4, "Star shape", "Grows the star from bud to horned solid to blossom to coral") \
    X("nebula_pulsar", 5, "Star size", "From a small far star over a wide sea to a giant overhead") \
    X("nebula_ring", 0, "Gate pulse", "How strongly the beat swells round the gate and out over the water") \
    X("nebula_ring", 1, "Carving", "From a smooth plain ring to deep fractal carving") \
    X("nebula_ring", 2, "Blossom flow", "From a still flower in the gate to one that swirls and breathes") \
    X("nebula_ring", 3, "Dusk to night", "Turns the colours, and the glowing dusk into a lit midnight") \
    X("nebula_ring", 4, "Inner rings", "From one closed gate to a gyroscope of turning rings") \
    X("nebula_ring", 5, "Gate size", "From a small far gate to one that towers over you") \
    X("nebula_spiral", 0, "Spiral swell", "How far the beat bulges the turns as it runs down the spiral") \
    X("nebula_spiral", 1, "Lace", "From smooth solid lobes to the finest cut fractal lace") \
    X("nebula_spiral", 2, "Twist", "From a flat ribbon to a wild corkscrew") \
    X("nebula_spiral", 3, "Pearl to ink", "Turns the colours, and pale pearl into dark rainbow chrome") \
    X("nebula_spiral", 4, "Funnel", "Bends the wheel from a spire to a flat disc to a deep funnel") \
    X("nebula_spiral", 5, "Pitch", "From many tight turns to a few wide ones") \
    X("nebula_storm", 0, "Ink drops", "How big the drops of ink that land on the beat are.") \
    X("nebula_storm", 1, "Paint relief", "Flat ink or thick raised paint.") \
    X("nebula_storm", 2, "Storm winding", "How tightly the storms wind up the ink.") \
    X("nebula_storm", 3, "Ink colours", "Walks the inks round the palette.") \
    X("nebula_storm", 4, "Comb feathers", "From loose blots to finely combed feathers.") \
    X("nebula_storm", 5, "World curl", "Curls an endless flat sea of ink into a small round planet.") \
    X("nebula_veil", 0, "Billow", "How hard the kick sends a swell down the silk and beats the light inside.") \
    X("nebula_veil", 1, "Lace", "From plain silk to open lace with the nebula blazing through it.") \
    X("nebula_veil", 2, "Wind in the silk", "From still, straight folds to cloth blown aside and writhing.") \
    X("nebula_veil", 3, "Pearl to night", "From pale pearl silk through jewel dyes to black silk with glowing threads.") \
    X("nebula_veil", 4, "Sphere to star", "Folds the hidden shape from a smooth ball into a star with stars on every point.") \
    X("nebula_veil", 5, "Come closer", "From a small shape far off in the night to one that fills the view.") \
    X("nebula_web", 0, "Lace pulse", "How strongly the mirror lace beats.") \
    X("nebula_web", 1, "Lace holes", "Closes the lace or eats it away to threads.") \
    X("nebula_web", 2, "Silk sway", "How far the silk swings with the bass.") \
    X("nebula_web", 3, "Pearl to oil", "Changes the mirror from pearl to rainbow oil.") \
    X("nebula_web", 4, "Inner shells", "How many curtains of lace are folded inside one another.") \
    X("nebula_web", 5, "Lace size", "Shrinks the lace to a jewel or swells it to fill the cave.") \
    X("nectar_flow", 0, "Pour", "How far bass fattens the thread and the kick pours down the streams.") \
    X("nectar_flow", 1, "Curl", "From loops melted into one another to a thread that is itself a coil.") \
    X("nectar_flow", 2, "Loops", "How wide the landing wanders: from small tight loops to broad petals.") \
    X("nectar_flow", 3, "Nectar", "Turns the honeys, the pool and the light behind through every hue.") \
    X("nectar_flow", 4, "Rosette", "From a small slender rosette to a broad one with more rings laid.") \
    X("nectar_flow", 5, "Crowd", "From close up on one flower to far back among a crowd of them.") \
    X("neon_chrome_sea", 0, "Spikes", "How hard each kick tears spines up out of the mirror sea.") \
    X("neon_chrome_sea", 1, "Lace", "From a smooth drop and a sleek cord to buds growing on buds and engraved gold.") \
    X("neon_chrome_sea", 2, "Swell", "From still glass to a heaving sea, a wringing pearl and a knot that writhes.") \
    X("neon_chrome_sea", 3, "Oil film", "From bare silver to a rainbow of oil on the metal.") \
    X("neon_chrome_sea", 4, "Splash", "From a small drop on a flat sea to a towering crown and a great gold knot.") \
    X("neon_chrome_sea", 5, "Lens", "From nose to nose with the pearl to a wide sea with ring behind ring.") \
    X("neon_city", 0, "Bounce", "From a calm drift to leaps on every beat that ring through sky and streets.") \
    X("neon_city", 1, "Facets", "From one bare block of glass to shards growing on shards with glowing bands.") \
    X("neon_city", 2, "Melt", "From hard straight glass to a crystal that wrings and sways in a wilder tide.") \
    X("neon_city", 3, "Inner fire", "From black glass with neon edges to glass filled with the sun, in other colours.") \
    X("neon_city", 4, "Growth", "From a low stub to a tower with great arms.") \
    X("neon_city", 5, "Altitude", "From a crystal rooted in the streets to one that floats high over them.") \
    X("neon_tiles", 0, "Beat light", "From steady neon to rings of light that race out over every floor.") \
    X("neon_tiles", 1, "Panes", "From bare glass to panes filled with frame inside frame of fine lines.") \
    X("neon_tiles", 2, "Tile swapping", "How far the pattern slides sideways, so tiles keep changing places.") \
    X("neon_tiles", 3, "Neon", "Turns every hue and swells the tubes from hairlines to fat light.") \
    X("neon_tiles", 4, "Closing up", "From open lattices you look through to floors closed with glass.") \
    X("neon_tiles", 5, "Height", "From down among a few giant tiles to high above a sea of small ones.") \
    X("noneuclid", 0, "Wavefront", "How hard notes light the gems and the kick sends its odd-shaped wave.") \
    X("noneuclid", 1, "Finer Lace", "From plain wires and bare gems to curled lace and gems on gems.") \
    X("noneuclid", 2, "Swing", "How widely we lean and look about on the way through the rings.") \
    X("noneuclid", 3, "Room Hues", "Turns the hues of wires, gems and haze through the whole circle.") \
    X("noneuclid", 4, "Wire Weight", "From hair-thin wires and small gems to heavy ropes and big ones.") \
    X("noneuclid", 5, "Bent Light", "From nearly flat space to one where light winds and rooms shear.") \
    X("opal_bubbles", 0, "Breath", "How far the bass blows the bubbles up and how hard the kick runs through") \
    X("opal_bubbles", 1, "Oil bands", "From clear skins and plain cords to crowded bands and wound rope") \
    X("opal_bubbles", 2, "Swirl", "From oil lying still to whirlpools on every skin") \
    X("opal_bubbles", 3, "Oil colour", "Turns all the colours of skins and cords, and deepens the tint of the film") \
    X("opal_bubbles", 4, "Cut", "On through the four-dimensional solids, from thin wire to thick cord") \
    X("opal_bubbles", 5, "Closeness", "From the whole ball of foam to right among the bubbles") \
    X("opal_cells", 0, "Breath", "How far bass, kick and snare move the skins and twist the cells.") \
    X("opal_cells", 1, "Lace", "From bare clear film to dense lace on every skin.") \
    X("opal_cells", 2, "Sway", "From straight and still to cells that sway and fold about.") \
    X("opal_cells", 3, "Film", "From clear thin skins to thick and pearly ones, in other hues.") \
    X("opal_cells", 4, "Apart", "From one body grown together to cells far apart, small as pearls.") \
    X("opal_cells", 5, "Nearness", "From the whole seen from outside to right in among the cells.") \
    X("opal_domes", 0, "Rise", "How far bass and kick swell the domes and flare the star") \
    X("opal_domes", 1, "Tracery", "From closed domes with a drawn net to open cages of fine bars") \
    X("opal_domes", 2, "Twist", "Turns the mirrors and the whirl they gather in from one side to the other") \
    X("opal_domes", 3, "Glass colour", "Turns all the colours of domes, pearls and sky") \
    X("opal_domes", 4, "Fullness", "From small beads standing apart to great domes pressed together") \
    X("opal_domes", 5, "Horizon", "From the back of a little planet to the inside of a ball") \
    X("opal_drop", 0, "Ripples", "How far kick, bass and snare shake the pool and the drop.") \
    X("opal_drop", 1, "Fire Grain", "From a few broad stars of fire to a lace of fine ones.") \
    X("opal_drop", 2, "Marbling", "From strict clean stars to stars stirred like marbled paper.") \
    X("opal_drop", 3, "Cloud", "From clear and dark to milky, in other hues.") \
    X("opal_drop", 4, "Weight", "From thin beads and clear shells to heavy drops full of fire.") \
    X("opal_drop", 5, "Nearness", "From far off over a wide pool to close beside the drop.") \
    X("opal_lava", 0, "Heave", "How far bass, kick and snare throw the plumes and roll them.") \
    X("opal_lava", 1, "Banding", "From a few broad bands to fine agate with plumes on plumes.") \
    X("opal_lava", 2, "Overturn", "From plain swells to caps wound into scrolls in slumping shells.") \
    X("opal_lava", 3, "Mineral", "From dark stone to pale stone, in other hues.") \
    X("opal_lava", 4, "Plumes", "From nearly level layers to plumes that reach across the hollow.") \
    X("opal_lava", 5, "Saw Depth", "From far off and barely cut to close by, sawn past the heart.") \
    X("opal_melt", 0, "Necks", "How far the bass opens the cone points and how hard the kick bulges") \
    X("opal_melt", 1, "Engraving", "From bare molten skin to skins crowded with contour lines") \
    X("opal_melt", 2, "Wring", "From a slight turn between the balls to a form wrung like a cloth") \
    X("opal_melt", 3, "Opal fire", "Turns the hues, from thin clear skins to deep solid opal") \
    X("opal_melt", 4, "Surface", "On through the famous surfaces, from few great sheets to many beads") \
    X("opal_melt", 5, "Nesting", "From one vast form to forms within forms close together") \
    X("opal_nautilus", 0, "Swell", "How much the bass fattens the shell and how hard the kick runs along it") \
    X("opal_nautilus", 1, "Sutures", "From smooth plain walls to walls folded within folds within folds") \
    X("opal_nautilus", 2, "Wring", "From a true smooth coil to one twisted and waved by the tide") \
    X("opal_nautilus", 3, "Mother of pearl", "Turns all the hues, from dark horn to bright nacre") \
    X("opal_nautilus", 4, "Coil", "From a loose thin horn to a fat shell with its turns closed") \
    X("opal_nautilus", 5, "Turret", "From flat as a plate to a tall tower, seen from nearer") \
    X("opal_pearls", 0, "Swell", "How much bass, kick and snare stretch, fatten and twist the chain") \
    X("opal_pearls", 1, "Fineness", "From solid opal rings to chains of chains strung with pearls") \
    X("opal_pearls", 2, "Screw", "From links wound one way through straight to links wound the other") \
    X("opal_pearls", 3, "Lustre", "Turns the hues, from black pearl to white pearl") \
    X("opal_pearls", 4, "Links", "From long slack thin links to short fat ones packed tight") \
    X("opal_pearls", 5, "Nearness", "From the whole chain seen from outside to right in among the pearls") \
    X("opal_ribbon", 0, "Beat Width", "How far bass and kick spread the ribbons and snares roll them over.") \
    X("opal_ribbon", 1, "Frills", "From smooth plain ribbons to frills on frills, laid with nested plaits.") \
    X("opal_ribbon", 2, "Sway", "From taut, exact windings to ribbons adrift on the melody.") \
    X("opal_ribbon", 3, "Black to White", "From black opal with deep fire to milky white opal in other hues.") \
    X("opal_ribbon", 4, "Ribbon Width", "From fine threads to broad sails that nearly close up.") \
    X("opal_ribbon", 5, "Turn Over", "From far and whole to close by and turned through infinity.") \
    X("opal_rings", 0, "Ring Swell", "How far bass and kick swell the rings and snares knock them round.") \
    X("opal_rings", 1, "Lace", "From a bare gyroscope to rings in rings in rings, all inlaid.") \
    X("opal_rings", 2, "Inside Out", "Turns the cages over through themselves, one way or the other.") \
    X("opal_rings", 3, "Stone", "From dark opal to pale milky opal, in other hues.") \
    X("opal_rings", 4, "Thickness", "From fine wires to fat rings that fill their own holes.") \
    X("opal_rings", 5, "Nearness", "From a small far ornament to right in among the bars.") \
    X("orb_lattice", 0, "Breath", "How far kick, bass and snare move the balls and light them") \
    X("orb_lattice", 1, "Skin", "Plain pearls and plain walls, or circles in circles in circles") \
    X("orb_lattice", 2, "Wring", "Space wrung one way, straight, or wrung the other way") \
    X("orb_lattice", 3, "Colours", "Turns the colours of balls, pattern and lace") \
    X("orb_lattice", 4, "Ball size", "Small balls far apart, or full ones that nearly touch") \
    X("orb_lattice", 5, "View width", "Close to the balls, or a wide view of the lattice") \
    X("outrun_drive", 0, "Page slap", "How hard the beat runs through the paper, from still sheets to leaping folds.") \
    X("outrun_drive", 1, "Fold in fold", "From big plain sheets to pleats in pleats and fine print.") \
    X("outrun_drive", 2, "Winding road", "From dead straight to a road that swings from side to side.") \
    X("outrun_drive", 3, "Paper stock", "From pale tissue in daylight to deep foil that shimmers.") \
    X("outrun_drive", 4, "Pop up", "From a flat map to towering mountains, scenes and folded strip.") \
    X("outrun_drive", 5, "World curl", "From a little round world that drops away to a road that curls overhead.") \
    X("particle_tunnel", 0, "Drive", "From calm points to points that swell with the bass and hard light waves") \
    X("particle_tunnel", 1, "Dust", "From few great points on few curves to fine dust on many") \
    X("particle_tunnel", 2, "Swirl", "Winds the planes one way, leaves them plain, or winds them the other way") \
    X("particle_tunnel", 3, "Colour", "Turns all the hues of points, filaments and light") \
    X("particle_tunnel", 4, "Islands", "From unbroken rings to fat islands within islands") \
    X("particle_tunnel", 5, "Distance", "From planes close behind each other to planes far apart") \
    X("petal_bells", 0, "Ringing", "How far bass, kick and snare flare the great bells and swing the small.") \
    X("petal_bells", 1, "Net", "From plain silk to petals with veins, freckles and nets within nets.") \
    X("petal_bells", 2, "Wring", "Twists the great bells about their stem, to the left or to the right.") \
    X("petal_bells", 3, "Dusk", "Turns the hues of the bells, the lamp in them and the ground.") \
    X("petal_bells", 4, "Petals", "From a few broad petals to many narrow ones with a bell on every tip.") \
    X("petal_bells", 5, "Nearness", "From the whole stem of bells to a place in among the petals.") \
    X("petal_buds", 0, "Bloom ring", "How far the beat opens the flowers and how hard bass lifts the garden.") \
    X("petal_buds", 1, "Petal veins", "From plain petals on bare silk to full whorls, veins and threads.") \
    X("petal_buds", 2, "Silk drift", "From still ground to silk that sways and carries the flowers along.") \
    X("petal_buds", 3, "Season", "Turns the flowers through all the hues, the silk following slowly.") \
    X("petal_buds", 4, "Gate", "How slowly things pass the gate: few great spirals or many fine ones.") \
    X("petal_buds", 5, "Well", "From a wide garden with a small well to close above a great shaft.") \
    X("petal_drift", 0, "Gust", "How far bass, kick, snare and mids bend and flutter the petals.") \
    X("petal_drift", 1, "Skin", "From plain silk petals to veins with smaller petals between them.") \
    X("petal_drift", 2, "Whirl", "Winds the rows of petals to the left or to the right.") \
    X("petal_drift", 3, "Season", "Turns the hues of petals and sky.") \
    X("petal_drift", 4, "Rows", "From one loose set of rows of petals to two that are closely set.") \
    X("petal_drift", 5, "Nearness", "From the whole whirl of petals to a place in among them.") \
    X("petal_fern", 0, "Spring", "How far kick, bass and snare bend, light and fold the fronds.") \
    X("petal_fern", 1, "Leaflets", "From whole smooth leaves to fronds of fronds of fronds.") \
    X("petal_fern", 2, "Unroll", "From tight coils to long open fronds.") \
    X("petal_fern", 3, "Season", "Turns the hues, and from shade to light shining through the leaves.") \
    X("petal_fern", 4, "Kind", "Slides every plant from fern to feather to leaf.") \
    X("petal_fern", 5, "Nearness", "From in among the leaflets to a view of the whole plant.") \
    X("petal_garland", 0, "Swell", "How hard the beat swells the flowers, weighs on the chains and plucks them.") \
    X("petal_garland", 1, "Petal rows", "From smooth buds on plain cord to deep rows of petals and embroidery.") \
    X("petal_garland", 2, "Swing", "From chains hanging nearly still to all of them swinging wide.") \
    X("petal_garland", 3, "Season", "Turns flowers, chains and the curtain behind them through all the hues.") \
    X("petal_garland", 4, "Garlands", "From a few taut chains to deep ones with every smaller chain grown.") \
    X("petal_garland", 5, "Nearness", "From the whole bowl seen at once to in among the flowers.") \
    X("petal_gates", 0, "Gate swing", "How far the bass opens the gates and how high the ring of the kick runs") \
    X("petal_gates", 1, "Veins", "From silk petals to deeply veined ones") \
    X("petal_gates", 2, "Winding", "Winds the rows of petals to the left or to the right") \
    X("petal_gates", 3, "Season", "Turns all the colours of the garden") \
    X("petal_gates", 4, "Rows", "From wide gates in thin wreaths to narrow ones deep in petals") \
    X("petal_gates", 5, "Meadow", "From a few great flowers to a meadow of small ones") \
    X("petal_rose", 0, "Unrolling", "How far bass, kick and snare unroll, lift and swing the petals") \
    X("petal_rose", 1, "Lace", "From plain silk to petals of cut lace") \
    X("petal_rose", 2, "Bonnet turn", "Bends every petal over into its neighbour, one way or the other") \
    X("petal_rose", 3, "Dye", "Turns all the colours of petals and ground") \
    X("petal_rose", 4, "Petals", "From short stiff petals to long ones that wind through each other") \
    X("petal_rose", 5, "Nearness", "From the whole rose in view to right in between its petals") \
    X("petal_scales", 0, "Swell", "How hard the beat lifts the fans and the bass heaves the waves.") \
    X("petal_scales", 1, "Fans in fans", "From plain fans to fans within fans within fans, in deep relief.") \
    X("petal_scales", 2, "Sway", "From straight rows to rows that wind and sway like weed in water.") \
    X("petal_scales", 3, "Season", "Turns the sea and the sky of fans behind it through all the hues.") \
    X("petal_scales", 4, "Curl", "From low swells to tall waves that curl right over.") \
    X("petal_scales", 5, "Offing", "From far out over the sea to close in under the wave.") \
    X("petal_seed", 0, "Spring", "How far kick, bass and snare throw the heads and the seeds") \
    X("petal_seed", 1, "Counting", "From whole buds to seeds made of seeds made of seeds") \
    X("petal_seed", 2, "Winding", "Wheels standing in line, or wound one way or the other") \
    X("petal_seed", 3, "Lacquer", "Runs through the hues, from matt seeds to seeds lit from within") \
    X("petal_seed", 4, "Dishes", "From bare seeds to large heads in deep dishes with beaded rims") \
    X("petal_seed", 5, "Slope", "From a flat field to a steep hill, and to a deep well in the drop") \
    X("petal_stair", 0, "Bloom beat", "How far the bass opens the cups and the kick runs light along the petals.") \
    X("petal_stair", 1, "Petals", "From a few broad smooth petals to many, frilled and finely veined.") \
    X("petal_stair", 2, "Turning", "How far the sheets sway as they climb, and how the light behind them swims.") \
    X("petal_stair", 3, "Petal hue", "From dark pearl to deep lit colour, turning all the hues.") \
    X("petal_stair", 4, "Cup height", "From flat water lilies to tall cups, and a steeper stair.") \
    X("petal_stair", 5, "Distance", "From close over one rose to high above the whole pond of them.") \
    X("prism_arcade", 0, "Light Runs", "From calm crystal to shafts that swell as each kick runs up them in light.") \
    X("prism_arcade", 1, "Splitting", "From plain bundled shafts to shafts split thrice, laced with fine tracery.") \
    X("prism_arcade", 2, "Winding", "From straight still columns to shafts that wind as we stride between them.") \
    X("prism_arcade", 3, "Stone", "Turns every hue of the hall, from dark crystal to clear bright glass.") \
    X("prism_arcade", 4, "Girth", "From slender stems under a wide vault to stout columns shoulder to shoulder.") \
    X("prism_arcade", 5, "Bend", "From a level hall to one bent right over, like the outside of a great wheel.") \
    X("prism_braid", 0, "Heartbeat", "From an even dance to rings of light that run down the braid with the kick.") \
    X("prism_braid", 1, "Cords", "From three smooth strands to strands that are plaited and corded themselves.") \
    X("prism_braid", 2, "Pace", "From a slow straight way to a quick one that winds in great curves.") \
    X("prism_braid", 3, "Inner Light", "Turns every hue, from dark satin strands to strands full of light.") \
    X("prism_braid", 4, "Company", "From one braid alone to three that plait themselves together.") \
    X("prism_braid", 5, "Nearness", "From a braid seen far off before its sheet to one that fills the view.") \
    X("prism_crown", 0, "Radiance", "From a quiet crystal to spheres of light the beat throws through every shell.") \
    X("prism_crown", 1, "Marbling", "From clear plain panes to panes full of marbling and nested fine lines.") \
    X("prism_crown", 2, "Turning", "From a figure that hardly turns to one that spins while its glass is stirred.") \
    X("prism_crown", 3, "Tint", "Turns every hue, from thin clear glass to deep stained glass.") \
    X("prism_crown", 4, "Shells", "From the bare solid in the middle to all its stars let out at once.") \
    X("prism_crown", 5, "Distance", "From a far small crown inside a wide net to one that fills the view.") \
    X("prism_facet", 0, "Slide", "From planes that hardly stir to planes the music drives in and out.") \
    X("prism_facet", 1, "Small Cuts", "From clear plain facets to facets cut again and again into tiny stones.") \
    X("prism_facet", 2, "Turning", "From a stone almost at rest to one that turns quickly in the light.") \
    X("prism_facet", 3, "Hue and Body", "Turns every hue, from deep stained stone to pale clear stone.") \
    X("prism_facet", 4, "The Cut", "From a rough crystal of few planes to the full brilliant with a small table.") \
    X("prism_facet", 5, "Nearness", "From a small stone on its cloth to one that fills the view.") \
    X("prism_fan", 0, "Kick wave", "How far and bright the kick runs out along the ribs, and how the fans breathe.") \
    X("prism_fan", 1, "Threads", "From a few broad bare ribs to fans of the finest lace.") \
    X("prism_fan", 2, "Whirl", "From straight, still fans to fans swept back and turning, the sky stirred up.") \
    X("prism_fan", 3, "Silk", "From bare threads on dark to solid coloured silk; turns every hue with it.") \
    X("prism_fan", 4, "Chaos", "From ribs that split once or twice to fans that are nearly all lace.") \
    X("prism_fan", 5, "Bell", "From flat wheels far off to deep bells close to the eye; a tighter shaft.") \
    X("prism_jewel", 0, "Burst", "How far the kick throws the five solids apart, and its shell of light.") \
    X("prism_jewel", 1, "Stellation", "From plain panes to glass and sky cut into stars within stars.") \
    X("prism_jewel", 2, "Slide", "From solids at rest in the perfect compound to solids always sliding.") \
    X("prism_jewel", 3, "Glass", "From clear glass, only edges, to deep coloured glass; turns the hues.") \
    X("prism_jewel", 4, "Cut", "On through the solids: cubes, tetrahedra, octahedra, cuboctahedra.") \
    X("prism_jewel", 5, "Closeness", "From a jewel in a wide sky to one you are almost inside.") \
    X("prism_mercury", 0, "Swell", "How hard the bass and the kick move the metal.") \
    X("prism_mercury", 1, "Flutes", "From a smooth mirror to fine flutes, ring on ring.") \
    X("prism_mercury", 2, "Drift", "From still water to waves that pour through one another.") \
    X("prism_mercury", 3, "Metal", "From dark oil to bright silver; turns the hues.") \
    X("prism_mercury", 4, "Crown", "From long low waves to a tall crown of ridges.") \
    X("prism_mercury", 5, "Wavelength", "From a few great waves to a wide field of small ones.") \
    X("prism_nest", 0, "Pulse", "How far the bars fill and the shells of light shine.") \
    X("prism_nest", 1, "Films", "From open bars to a rainbow film across every wall.") \
    X("prism_nest", 2, "Turning", "From a jewel that stands to one that keeps turning inside out.") \
    X("prism_nest", 3, "Glass", "From clear glass to deep coloured glass; turns the hues.") \
    X("prism_nest", 4, "Cut", "Opens the walls apart, then the plain solid, then cuts its corners off.") \
    X("prism_nest", 5, "Nearness", "From the whole jewel seen from outside to inside its chambers.") \
    X("prism_portal", 0, "Strike", "How far bass, kick and snare open the key and slide the cuts") \
    X("prism_portal", 1, "Cuts", "From bare plates to cuts inside cuts inside cuts") \
    X("prism_portal", 2, "Winding", "From a straight still way to a winding one with wavy cuts") \
    X("prism_portal", 3, "Glass", "From dark clear glass of one colour to bright enamel of many") \
    X("prism_portal", 4, "Turn", "From narrow blades in wide doors to half turned doors and gaskets") \
    X("prism_portal", 5, "Depth", "From shallow reliefs close by to long shafts in wide halls") \
    X("prism_rain", 0, "Swell", "How far bass swells drops and bows, and kick and snare strike") \
    X("prism_rain", 1, "Fringes", "From one plain rainbow and bare water to bows in bows and rings in rings") \
    X("prism_rain", 2, "Winding", "From straight threads and round bows to threads and light that wind") \
    X("prism_rain", 3, "Light", "From silver rain in a night sky to drops each in its own bright colour") \
    X("prism_rain", 4, "Drops", "From fine drops on thin threads to many fat drops and strong caustics") \
    X("prism_rain", 5, "Curvature", "From flat water and bows round one middle to a bowl and bows that cross") \
    X("prism_rosette", 0, "Strike", "How far bass opens the rounds and how hard kick and snare strike") \
    X("prism_rosette", 1, "Tracery", "From one round of plain panes to roses inside roses inside roses") \
    X("prism_rosette", 2, "Wheels", "From straight still wheels to wheels that turn and wind into spirals") \
    X("prism_rosette", 3, "Glass", "From pale glass in daylight to deep burning colour") \
    X("prism_rosette", 4, "Stone", "From thin wire round wide panes to heavy stone cut into stars") \
    X("prism_rosette", 5, "Depth", "From a flat window close by to roses far behind each other") \
    X("ribbon_storm", 0, "Gusts", "How hard the bass pushes the storm and how bright the kick runs inward") \
    X("ribbon_storm", 1, "Threads", "From broad plain ribbons to ribbons slit into the finest threads") \
    X("ribbon_storm", 2, "Drift", "From a slow look at one side to a wide flight round the storm") \
    X("ribbon_storm", 3, "Film", "Turns the colours of the ribbons, the threads and the clouds") \
    X("ribbon_storm", 4, "Unrolling", "From a loose open stair to a tight roll of scroll within scroll") \
    X("ribbon_storm", 5, "Nearness", "From the whole storm seen afar to right among the ribbons") \
    X("rod_tunnel", 0, "Waist squeeze", "How hard the bass wrings the towers, and how bright the kick runs.") \
    X("rod_tunnel", 1, "Threads", "From bare glass tubes to tubes with twisted threads of light in them.") \
    X("rod_tunnel", 2, "Flight speed", "How fast we fly, roll and turn, from a drift to a rush.") \
    X("rod_tunnel", 3, "Enamel", "The two colours of the two sets of rods, and the light between them.") \
    X("rod_tunnel", 4, "Winding", "From a straight barrel to an hourglass wound almost shut.") \
    X("rod_tunnel", 5, "Shaft width", "From a tight shaft of near rods to a wide and airy hall.") \
    X("shard_burst", 0, "Blast", "How hard the kick drives the blocks apart and the bass stretches them.") \
    X("shard_burst", 1, "Facets", "From plain blocks to gems with every corner cut and steps cut into the faces.") \
    X("shard_burst", 2, "Repacking", "How fast the crystal turns and its blocks change places.") \
    X("shard_burst", 3, "Hue and Clarity", "Turns the hues and takes the blocks from dark stone to clear glass.") \
    X("shard_burst", 4, "Directions", "From one plain block to the full crystal, then blown wide apart.") \
    X("shard_burst", 5, "Closeness", "Far off in the great hall, or in among the blocks.") \
    X("shard_needles", 0, "Kick bend", "How far the bass bends the star and the kick runs light through it.") \
    X("shard_needles", 1, "Needle count", "From a few broad blades to a hundred fine ones, before finer cut fans.") \
    X("shard_needles", 2, "Swing", "How far the needles swing as they turn, and how the light behind them stirs.") \
    X("shard_needles", 3, "Metal hue", "From dark steel with bright edges to deep coloured glass, turning the hues.") \
    X("shard_needles", 4, "Star corners", "From a plain turning star to long hooked corners and fans slid far apart.") \
    X("shard_needles", 5, "Depth", "From close and nearly flat to far off, with the blades lifted in depth.") \
    X("shard_panes", 0, "Sliding", "From panes that stand still to panes pushed far aside by their own notes.") \
    X("shard_panes", 1, "Lace", "From bold cuts as large as the pane to etched lace, finer and finer.") \
    X("shard_panes", 2, "Pace", "How fast the walk through the gallery goes and the drums turn.") \
    X("shard_panes", 3, "Hues", "Turns every hue of the film between the panes, through the whole circle.") \
    X("shard_panes", 4, "Panes", "From two panes standing far apart to a gallery crowded eleven deep.") \
    X("shard_panes", 5, "Lens", "Wide, with the whole gallery in view, or close up to the cut glass.") \
    X("shard_ring", 0, "Turning", "How hard the bass pushes the rings round and the snare parts them") \
    X("shard_ring", 1, "Inlay", "From plain polished faces to fine patterns and rings upon stones") \
    X("shard_ring", 2, "Gimbal", "From rings that lie flat in each other to rings that tilt freely") \
    X("shard_ring", 3, "Enamel", "Round all the colours, and from matt enamel to mirror") \
    X("shard_ring", 4, "Stones", "From slender needles to full blocks that almost close the middle") \
    X("shard_ring", 5, "Nearness", "From the whole ring seen from afar to right in among the stones") \
    X("shard_rods", 0, "Blow", "How hard a hit strikes and how far bars and panes give way") \
    X("shard_rods", 1, "Masts", "From solid cut bars to bars that are masts of smaller bars") \
    X("shard_rods", 2, "Lean", "From frames that stand still to frames that lean and turn freely") \
    X("shard_rods", 3, "Glass", "Round all the colours, and from smoky glass to clear") \
    X("shard_rods", 4, "Panes", "From bare bars and threads to a pane in every face") \
    X("shard_rods", 5, "Distance", "From close under the bars to the whole frame with room around it") \
    X("shard_spires", 0, "Lift", "How far each note lifts its mountain, and how hard the kick lights the range.") \
    X("shard_spires", 1, "Roughness", "From smooth round domes, over crystal peaks, to a forest of needles.") \
    X("shard_spires", 2, "Flight", "How fast we fly through the range and round the star.") \
    X("shard_spires", 3, "Sky Hues", "Turns the hues of peaks, stalactites and sky through the whole circle.") \
    X("shard_spires", 4, "Height", "From low hills to spires that tower far above and hang far below.") \
    X("shard_spires", 5, "Closeness", "The whole range from far away, or close under the peaks.") \
    X("shard_splinter", 0, "Opening", "From a block the music barely stirs to one it throws open crack by crack.") \
    X("shard_splinter", 1, "Shards", "From a few large pieces to a crowd of splinters, in block and mirror alike.") \
    X("shard_splinter", 2, "Drift", "From slow, heavy turning to a quick stream of pattern through the glass.") \
    X("shard_splinter", 3, "Hue and Glass", "Turns every hue, and goes from deep stained glass to clear.") \
    X("shard_splinter", 4, "Breaking", "From a block still whole to pieces hanging far apart round their light.") \
    X("shard_splinter", 5, "Nearness", "From a jewel far off in the hall to standing in among the shards.") \
    X("shard_stair", 0, "Lamp beat", "How strongly the bass swells the lamp and the kick sends its light outward.") \
    X("shard_stair", 1, "Terraces", "From a few great terraces to terraces between terraces, cut very fine.") \
    X("shard_stair", 2, "Turning", "How far the terraces swing as they turn, and how the air behind them swims.") \
    X("shard_stair", 3, "Shell hue", "From dark mirror lacquer to deep lit shell, turning all the hues.") \
    X("shard_stair", 4, "Terrace width", "From narrow rims on a smooth slope to broad overhanging terraces.") \
    X("shard_stair", 5, "Distance", "From right at the brink to far off, with both lanterns in sight.") \
    X("shard_tunnel", 0, "Wringing", "How hard bass, kick and snare wring, ring and split the columns") \
    X("shard_tunnel", 1, "Filigree", "From plain cut stones to chains within chains and engraved glass") \
    X("shard_tunnel", 2, "Winding", "From a straight steady mast to one that bends and turns round you") \
    X("shard_tunnel", 3, "Stones", "Round all the colours, and from matt stone to clear mirror") \
    X("shard_tunnel", 4, "Girders", "From three lone columns to a mast braced in every direction") \
    X("shard_tunnel", 5, "Room", "From close among the columns to the whole mast wide around you") \
    X("shard_wall", 0, "Charge", "How strongly the beat sinks and lifts the frames and runs out over them.") \
    X("shard_wall", 1, "Nested squares", "From a few great squares to squares within squares within squares.") \
    X("shard_wall", 2, "Drift", "How far the glide along the wall swings and how the light swims in the glass.") \
    X("shard_wall", 3, "Glass hue", "From clear dark mirrors to deep coloured glass, turning all the hues.") \
    X("shard_wall", 4, "Tower height", "From shallow engraved frames to deep pits and tall stepped towers.") \
    X("shard_wall", 5, "Distance", "From close against the glass to high above it, and a taller canyon.") \
    X("solar", 0, "Loop heave", "How hard the bass lifts the loops and the notes light their ropes.") \
    X("solar", 1, "Grain in grain", "From a smooth sun with plain ropes to cells in cells and frayed threads.") \
    X("solar", 2, "Solar weather", "How fast it boils, turns and runs along the field lines.") \
    X("solar", 3, "Fire colour", "The hues of sun and corona, from ember red to violet plasma.") \
    X("solar", 4, "Loop height", "From loops that hug the surface to arches that tower over it.") \
    X("solar", 5, "Closeness", "From a small sun in a wide corona to one that fills the view.") \
    X("spiral", 0, "Swell", "How far bass swells the cords and the kick runs down the rings.") \
    X("spiral", 1, "Strands", "From smooth cords to cords laid of ever finer fibres.") \
    X("spiral", 2, "Lean", "How far the strands lean over: the pull of the spiral that is not there.") \
    X("spiral", 3, "Dye", "Turns the dyes of the thick and the thin cords through every hue.") \
    X("spiral", 4, "Cord", "From slender cords with gaps between them to fat ones pressed together.") \
    X("spiral", 5, "Hill", "From low and close over the rings to high above a steep hill.") \
    X("spiral_eye", 0, "Push", "From steady bands to bands that swell with the bass and poles that swing") \
    X("spiral_eye", 1, "Bands", "From two broad bands to seven narrow ones side by side") \
    X("spiral_eye", 2, "Bearing", "Winds the spirals far to the left or far to the right") \
    X("spiral_eye", 3, "Colour", "Turns all the hues of lacquer, rails and panes") \
    X("spiral_eye", 4, "Lacquer", "From thin rails with open depth between to closed enamelled spheres") \
    X("spiral_eye", 5, "Poles", "From poles close together to poles far apart") \
    X("supershape", 0, "Beat in body", "How strongly bass, kick and snare swell, light and sharpen the bodies.") \
    X("supershape", 1, "Shell pattern", "From smooth enamel to a deep net of cells within cells.") \
    X("supershape", 2, "Change speed", "How fast star, shell, urchin and cube pass into one another.") \
    X("supershape", 3, "Glaze", "Turns the colours of the bodies and of the hall.") \
    X("supershape", 4, "Star to cube", "Picks the body: star, shell, urchin or cube, and all between.") \
    X("supershape", 5, "Near or far", "From close before one great body to the whole of it in its hall.") \
    X("terra_canyon", 0, "Stair keys", "How far the stairs and rooftops jump to the music.") \
    X("terra_canyon", 1, "Carving", "From plain blocks to fractal turrets and deep gold inlay.") \
    X("terra_canyon", 2, "Melt", "From ruled stone to a city that runs like taffy.") \
    X("terra_canyon", 3, "Chalk to jewel", "Turns the colours, from matt chalk to rainbow glass.") \
    X("terra_canyon", 4, "Gorge or tower", "Holds the world down as a gorge or raises it into a tower.") \
    X("terra_canyon", 5, "Stair coils", "From many tight coils to a few vast terraces.") \
    X("terra_dunes", 0, "Drumming", "How hard the music shakes the sand, the flower and the streams.") \
    X("terra_dunes", 1, "Filigree", "From bare stripes to sand engraved with lace inside lace.") \
    X("terra_dunes", 2, "Drift", "From ruler-straight stripes to stripes that wander like smoke.") \
    X("terra_dunes", 3, "Dye", "From one natural sand colour to every dye at once.") \
    X("terra_dunes", 4, "Dune height", "From a flat floor of sand to towering dunes and a taller body.") \
    X("terra_dunes", 5, "Horizon", "From down in the haze to high over a small round planet.") \
    X("terra_glacier", 0, "Heartbeat", "How hard the music moves the ice, the lake and the crystal.") \
    X("terra_glacier", 1, "Lace", "From big plain ribs and gems to ornament inside ornament.") \
    X("terra_glacier", 2, "Melt", "From crisp cut ice to a temple that sags and runs together.") \
    X("terra_glacier", 3, "Aurora", "From bare blue ice to every colour of the northern lights.") \
    X("terra_glacier", 4, "Temple", "From a few open arches to a dense, grown-over shrine.") \
    X("terra_glacier", 5, "Nave", "From a low crypt to a vast hall with the crystal far off.") \
    X("terra_isles", 0, "Surge", "How hard the music moves the land, the strata and the light.") \
    X("terra_isles", 1, "Coastline", "From smooth round shores to thorns growing on thorns.") \
    X("terra_isles", 2, "Tide lines", "From clear glass to marbled bands over sea, land and sky.") \
    X("terra_isles", 3, "Reef colour", "From misty and pale to neon.") \
    X("terra_isles", 4, "Spires", "From flat atolls to towers that fill the sky.") \
    X("terra_isles", 5, "Corkscrew", "From a level sea to a sea wound round itself.") \
    X("terra_mesa", 0, "Drum Kick", "How hard each kick throws the paper sheets at you, one after another.") \
    X("terra_mesa", 1, "Lace Detail", "From plain solid paper to the finest fractal lace cut into every sheet.") \
    X("terra_mesa", 2, "Paper Wind", "From still sheets to sheets that wave, wring and swirl like cloth.") \
    X("terra_mesa", 3, "Lantern Glow", "From pale paper lit from the front to neon paper glowing in the dark.") \
    X("terra_mesa", 4, "Paper Bloom", "From a plain table mountain to the fractal flower wide open.") \
    X("terra_mesa", 5, "Box Depth", "From a flat print to a deep tunnel of paper you look down into.") \
    X("terra_moon", 0, "Ticking", "How hard the kick, the beat and the notes drive the clockwork.") \
    X("terra_moon", 1, "Engraving", "From smooth enamel petals to folds within folds, all engraved.") \
    X("terra_moon", 2, "Softness", "From a stiff round watch to one that melts and hangs in tongues.") \
    X("terra_moon", 3, "Silver to oil", "Bare silver, then gold and enamel, then rainbow oil on every part.") \
    X("terra_moon", 4, "Moon phase", "From a whole, shut lantern moon to the clockwork flower wide open.") \
    X("terra_moon", 5, "Case depth", "From a flat pocket watch to a deep globe you look into.") \
    X("terra_night", 0, "Seed pulse", "How hard the beat swells the seed and shakes the land.") \
    X("terra_night", 1, "Reef growth", "From a bare dark land to a tall reef folded into fine detail.") \
    X("terra_night", 2, "Ball to star", "The shape of the seed, from a round ball to a needled star.") \
    X("terra_night", 3, "Inner glow", "Dark shapes by moonlight, or everything alight from inside.") \
    X("terra_night", 4, "Rising", "Asleep under the hills, or floating before the moon.") \
    X("terra_night", 5, "Moon size", "From a small far moon to one that fills the sky.") \
    X("terra_ridge", 0, "Heartbeat", "How hard kick, snare and bass shake the land, from a ripple to a pounding.") \
    X("terra_ridge", 1, "Carved Lace", "From bare smooth ink to fractal lace cut into the land and the sky.") \
    X("terra_ridge", 2, "Melting", "From a still, solid world to land and growths that melt into one another.") \
    X("terra_ridge", 3, "Opal Glow", "From matt ink to glowing opal whose colours slide as you move.") \
    X("terra_ridge", 4, "Split The World", "From a flat land with tiny buds to a planet torn open on its fractal heart.") \
    X("terra_ridge", 5, "World Curl", "From a hollow world closed overhead, through open plain, to a small round world.") \
    X("terra_terraces", 0, "Leap height", "From small hops to great leaps, the jewel bursting into a long-pointed star.") \
    X("terra_terraces", 1, "Block carving", "From smooth pebbles to gilded stone lace.") \
    X("terra_terraces", 2, "Meltdown", "From crisp cut stone to blocks that run like wax.") \
    X("terra_terraces", 3, "World colours", "Walks sea, stone and jewel round the inks, from matt to polished.") \
    X("terra_terraces", 4, "Light tree", "From a few small buds to a branching crown of light across the sky.") \
    X("terra_terraces", 5, "World bend", "From inside a bowl close to the jewel to a small planet seen from afar.") \
    X("terra_topo", 0, "Contour surge", "How hard the kick swells the map and swings its contours.") \
    X("terra_topo", 1, "Fractal lace", "How deep the fractal coast is cut, from smooth hills to fine lace.") \
    X("terra_topo", 2, "Shape drift", "Moves the fractal along to other islands and other arms.") \
    X("terra_topo", 3, "Paper to foil", "Matt paper at one end, every sheet shimmering foil at the other.") \
    X("terra_topo", 4, "Folding", "Keeps the open coast, or keeps the mirrored rosette out all the time.") \
    X("terra_topo", 5, "Box depth", "From a flat print to a deep shadow box.") \
    X("terra_volcano", 0, "Heartbeat", "How hard each kick swells the crystal and sends a ring of heat over the lava.") \
    X("terra_volcano", 1, "Carving", "From smooth melted rock to temple walls covered in the finest carving.") \
    X("terra_volcano", 2, "Tumbling", "From a crystal that holds its form to one that twists into new ones.") \
    X("terra_volcano", 3, "Fire Colour", "From blue sulphur fire through orange lava to violet plasma.") \
    X("terra_volcano", 4, "Crystal Bloom", "From a closed smooth crystal to the fractal inside it broken wide open.") \
    X("terra_volcano", 5, "Hall Size", "From a tight chapel round the crystal to a vast hall with it far away.") \
    X("terra_wire", 0, "Heartbeat", "How hard the beat runs through the ribbon, the jewel and the ground.") \
    X("terra_wire", 1, "Filigree", "How many times space is folded, from a few bold rings to fine lace.") \
    X("terra_wire", 2, "Unwinding", "The ribbon, from a closed skin to loose flying coils.") \
    X("terra_wire", 3, "Clay to chrome", "Pale clay, through pearl, to rainbow chrome.") \
    X("terra_wire", 4, "Twin shape", "One solid, or two that grow through each other.") \
    X("terra_wire", 5, "Closeness", "A small solid in a wide land, or one that fills the screen.") \
    X("truchet_arcs", 0, "Card wave", "How hard each kick tips the cards as it runs along the ribbon") \
    X("truchet_arcs", 1, "Tile sizes", "From a few great arcs to lace split down to its smallest tiles") \
    X("truchet_arcs", 2, "Rolling", "A straight still roll, or a ribbon that writhes and winds itself in and out") \
    X("truchet_arcs", 3, "Enamel", "Turns the colours of both faces, the cut edges and the bowl") \
    X("truchet_arcs", 4, "Unrolling", "From a tight scroll to one pulled wide open along its axis") \
    X("truchet_arcs", 5, "Distance", "Up against the lace, or far enough to see the whole scroll") \
    X("truchet_flow", 0, "Flood", "How high the kick's flood of light stands as it runs down the rivers") \
    X("truchet_flow", 1, "Tile sizes", "From a few broad roofs to a whole city of small ones") \
    X("truchet_flow", 2, "Winding", "Winds the land about its summit, one way or the other") \
    X("truchet_flow", 3, "Minerals", "Turns the colours of the stone, the water and the sky") \
    X("truchet_flow", 4, "Well to spire", "From a sunken well, through a plain, to a needle of a mountain") \
    X("truchet_flow", 5, "Distance", "Down among the roofs, or high enough to see the whole land") \
    X("truchet_hex", 0, "Wave", "How high the kick lifts the net as the wave runs outward") \
    X("truchet_hex", 1, "Mesh", "From a few thick ropes, loosely laid, to a fine net of many knots") \
    X("truchet_hex", 2, "Billowing", "A taut quiet net, or cloth in the wind whose tiles keep turning") \
    X("truchet_hex", 3, "Dyes", "Turns the colours of the ropes, the nets behind and the light") \
    X("truchet_hex", 4, "Disc to ball", "From a wide open dish to a ball drawn shut about its light") \
    X("truchet_hex", 5, "Distance", "Near enough to count the yarns, or the whole medallion in its cave") \
    X("truchet_knot", 0, "Swelling", "How much each kick fattens the cord as it runs along") \
    X("truchet_knot", 1, "Film bands", "From a few broad bands in the soap films to fine contour lines") \
    X("truchet_knot", 2, "Page turning", "Swings the films further round the knot, like pages") \
    X("truchet_knot", 3, "Soap colours", "Turns the colours of films, cord and walls") \
    X("truchet_knot", 4, "Crossings", "From a single loose loop to a dense plait of a knot") \
    X("truchet_knot", 5, "Inside out", "Turns space over: the knot outside us, or all round us") \
    X("truchet_maze", 0, "Tremor", "How hard kick and bass shake the ground and widen the streets.") \
    X("truchet_maze", 1, "Inlay", "From bare stone to floors and cliffs chased with fine lines.") \
    X("truchet_maze", 2, "Coil", "From a land wound one way, through straight streets, to the other.") \
    X("truchet_maze", 3, "Rock dye", "Turns the colours of stone, light and sky.") \
    X("truchet_maze", 4, "Cliffs", "From a plan drawn on the ground to deep canyons and towers.") \
    X("truchet_maze", 5, "Altitude", "From down between the cliffs to high over the plan.") \
    X("truchet_neon", 0, "Beat", "How high the pieces leap as they trade, and how hard bass and kick push.") \
    X("truchet_neon", 1, "Wiring", "From the great shores alone to neon on every lozenge.") \
    X("truchet_neon", 2, "Twist", "From islands and gates turned one way to turned the other.") \
    X("truchet_neon", 3, "Gas", "Turns the neon, the land and the light round the colour wheel.") \
    X("truchet_neon", 4, "Doors", "From pieces shut tight to pieces far apart.") \
    X("truchet_neon", 5, "Shaft", "From low islands on a near sea to tall cliffs over a deep one.") \
    X("truchet_quad", 0, "Leap", "How far prisms and whole wedges jump on kick, bass and band.") \
    X("truchet_quad", 1, "Splits", "From a few great triangles to triangles split down to splinters.") \
    X("truchet_quad", 2, "Spin", "From wedges at rest to wedges each turned about itself.") \
    X("truchet_quad", 3, "Mirror", "Turns the colours of the glass, the lines and the light.") \
    X("truchet_quad", 4, "Height", "From a flat inlaid floor to a forest of columns.") \
    X("truchet_quad", 5, "Ground", "From a level plain to hills and hollows.") \
    X("truchet_relief", 0, "Lift", "How far bass and kick push the stone up and down.") \
    X("truchet_relief", 1, "Chisel", "From plain great blocks to steps upon steps upon steps.") \
    X("truchet_relief", 2, "Winding", "From a drum wound one way to a drum wound the other way.") \
    X("truchet_relief", 3, "Mineral", "Turns the colours of the stone, the rims and the light.") \
    X("truchet_relief", 4, "Relief", "From shallow carving to deep wells and tall towers.") \
    X("truchet_relief", 5, "Lens", "From close to one wall to the whole drum at once.") \
    X("truchet_tri", 0, "Jump", "How far bass and kick make towers jump and caps come loose") \
    X("truchet_tri", 1, "Inlay", "From plain caps to the whole city laid in again, tiny, on every cap") \
    X("truchet_tri", 2, "Flight", "From high and wide over the roofs to low between the towers") \
    X("truchet_tri", 3, "Colours", "Turns all the hues of the city") \
    X("truchet_tri", 4, "Tile shape", "Slides the one tile from chevron through hat and turtle to comet") \
    X("truchet_tri", 5, "Roll", "From a wide open plain to a city curled up tight overhead") \
    X("truchet_tubes", 0, "Spring", "How far the music throws the strands of the nearest cables apart") \
    X("truchet_tubes", 1, "Strands", "From smooth hoses to ropes, to ropes made of ropes") \
    X("truchet_tubes", 2, "Wringing", "From straight strands to cables wrung tight, and a way that winds") \
    X("truchet_tubes", 3, "Colours", "Turns the hues of cables, stones and jewel") \
    X("truchet_tubes", 4, "Thickness", "From thin wires in open air to fat cables that touch") \
    X("truchet_tubes", 5, "Clearing", "From a narrow way to a wide hall with the cables swept round it") \
    X("truchet_tunnel", 0, "Swell", "How far the music swells the pipe and lights its veins") \
    X("truchet_tunnel", 1, "Numbers", "From bare veins to tiles upon tiles with their numbers written in") \
    X("truchet_tunnel", 2, "Twist", "Winds the tiles round the pipe, one way or the other") \
    X("truchet_tunnel", 3, "Colours", "Turns the hues of pipe, veins and far wall") \
    X("truchet_tunnel", 4, "Forks", "From slim side roads and limbs to wide ones that spread") \
    X("truchet_tunnel", 5, "Way", "From a narrow burrow to a great hall") \
    X("truchet_weave", 0, "Pop", "How far the music throws the baskets and their five-sided holes") \
    X("truchet_weave", 1, "Threads", "From smooth bands to bands that are woven of bands") \
    X("truchet_weave", 2, "Wringing", "Wrings the body round its axis, one way or the other") \
    X("truchet_weave", 3, "Dye", "Turns the hues of baskets, wall and light") \
    X("truchet_weave", 4, "Bands", "From a fine open net to broad bands that almost close") \
    X("truchet_weave", 5, "Distance", "From close to the basket to far off in its hall") \
    X("vanishing", 0, "Beat", "From calm light to rings that run out of the vanishing point on each beat.") \
    X("vanishing", 1, "Inlay", "From plain vaults and beams to lenses and inlay within inlay.") \
    X("vanishing", 2, "Straying", "How far we drift from the one place from which the triangle joins.") \
    X("vanishing", 3, "Edge light", "Turns every hue and lights the edges from dim lines to neon.") \
    X("vanishing", 4, "Beams", "From slender rods to heavy beams that nearly close the way through.") \
    X("vanishing", 5, "Lens", "From a long lens to a view so wide that the rooms bend right round us.") \
    X("voronoi", 0, "Crowding", "How hard loud notes make chambers swell and push at their neighbours.") \
    X("voronoi", 1, "Generations", "From floors of plain cut stones to cells within cells within cells.") \
    X("voronoi", 2, "Wandering", "From a slow drift round the ball to one that turns, roams and reshapes.") \
    X("voronoi", 3, "Glass colour", "From clear violet glass in gold to milky glass in cooler hues.") \
    X("voronoi", 4, "Frames", "From hair wires round every chamber to heavy metal bars.") \
    X("voronoi", 5, "Shell depth", "From thin shells with shallow cells to deep chambers you look down.") \
    X("tunnel", 0, "Kick ripple", "How far down the tube each kick runs.") \
    X("tunnel", 1, "Grooves", "From a thin smooth pipe to a thick one with many waves.") \
    X("tunnel", 2, "Rib light", "How brightly the ribs are lit.") \
    X("tunnel", 3, "Ribs", "From a plain pipe to deep fins, with a slight change of hue.") \
    X("tunnel", 4, "Far light", "How bright the end of the tunnel glows.") \
    X("tunnel", 5, "Width", "From a tight bore to a wide one.") \
    X("plasma", 0, "Kick swell", "How far each kick swells the blobs.") \
    X("plasma", 1, "Colour bands", "From a few broad bands of colour to many fine ones.") \
    X("plasma", 2, "Warp", "How far the plasma bends.") \
    X("plasma", 3, "Grain", "From long flat layers to tall columns, with a change of hue.") \
    X("plasma", 4, "Glow", "From thin blobs in clear air to fat ones that glow.") \
    X("plasma", 5, "Width", "From a narrow channel to a wide one.") \
    X("bars", 0, "Cap throw", "How high the beat throws the caps.") \
    X("bars", 1, "Windows", "How many bands of windows each tower has.") \
    X("bars", 2, "Snare wave", "How far a wave runs through the towers.") \
    X("bars", 3, "Skyline", "Leans the skyline to the bass side or the treble side.") \
    X("bars", 4, "Tower height", "From low blocks to tall towers.") \
    X("bars", 5, "Clear air", "From fog close by to a clear view down the avenue.") \
    X("ring", 0, "Kick swell", "How far each kick swells the core.") \
    X("ring", 1, "Blade width", "From thin blades to thick ones.") \
    X("ring", 2, "Wave swing", "How far the sound wave swings round the ring.") \
    X("ring", 3, "Lean", "Leans the blades one way or the other, with a change of hue.") \
    X("ring", 4, "Blade reach", "How far the blades reach, and the halo round them.") \
    X("ring", 5, "Distance", "From close to the ring to far from it.") \
    X("scope", 0, "Kick pinch", "How hard each kick pinches the tube.") \
    X("scope", 1, "Screen grid", "How bright the measuring grid glows.") \
    X("scope", 2, "Wall bulge", "How far the walls bulge.") \
    X("scope", 3, "Beam height", "Puts the beam at the floor or near the ceiling.") \
    X("scope", 4, "Halo", "How far light spreads from the traces, and how tall they grow.") \
    X("scope", 5, "Tube width", "From a narrow tube to a wide one.") \
    X("liss", 0, "Kick swell", "How far each kick thickens the line.") \
    X("liss", 1, "Grid lines", "From an open grid to a dense one.") \
    X("liss", 2, "Tumble", "How fast the knot tumbles.") \
    X("liss", 3, "Tall or wide", "From flat and wide to tall and slim.") \
    X("liss", 4, "Raw wave", "From a clean knot to the shape of the sound itself.") \
    X("liss", 5, "Distance", "From close to the knot to far from it.") \
    X("warp", 0, "Kick stretch", "How far each kick stretches the near streaks.") \
    X("warp", 1, "Streak width", "From thin streaks to thick ones.") \
    X("warp", 2, "Streak length", "From short dashes to long lines.") \
    X("warp", 3, "Climb or dive", "Stretches the streaks above you or below you.") \
    X("warp", 4, "Crowd", "From a few streaks to a full field.") \
    X("warp", 5, "Corridor", "From a narrow way through to a wide one.") \
    X("grid", 0, "Beat pulses", "How strong the pulses are that roll over the grid.") \
    X("grid", 1, "Fine lines", "How thick the lines and bars are drawn.") \
    X("grid", 2, "Pulse trails", "From short pulses to long ones.") \
    X("grid", 3, "Floor or roof", "Raises the bars on the floor or lets the ones above hang down.") \
    X("grid", 4, "Bar height", "From low bars to tall ones.") \
    X("grid", 5, "Clear air", "From fog close by to a clear view.") \
    X("ripples", 0, "Kick rings", "How high the ring from each kick rises.") \
    X("ripples", 1, "Chop", "From smooth water to a rough surface.") \
    X("ripples", 2, "Wandering", "How much the other rings wander.") \
    X("ripples", 3, "Wavelength", "From long slow rollers to fine close rings.") \
    X("ripples", 4, "Glow", "How much light the water gives.") \
    X("ripples", 5, "Clear air", "From fog close by to a clear view.") \
    X("starfield", 0, "Kick swell", "How far each kick thickens the clouds of gas.") \
    X("starfield", 1, "Filaments", "From soft gas to fine threads and more stars.") \
    X("starfield", 2, "Star streaks", "How far new sounds stretch the stars.") \
    X("starfield", 3, "Cloud bank", "Gathers the gas above you or below you.") \
    X("starfield", 4, "Gas glow", "How brightly the gas and stars shine.") \
    X("starfield", 5, "Clear space", "From thick gas to thin gas.") \
    X("waves", 0, "Kick swell", "How far each kick lifts the bands.") \
    X("waves", 1, "Fast ripple", "How much fine ripple runs over the bands.") \
    X("waves", 2, "Halo", "How far light spreads round the bands.") \
    X("waves", 3, "Hall bend", "From flat lanes to a deep valley around you.") \
    X("waves", 4, "Wave height", "From low waves to high ones.") \
    X("waves", 5, "Lane spacing", "From lanes packed close to lanes far apart.") \
    X("aurora", 1, "Rays", "From soft sheets to sharp rays.") \
    X("aurora", 2, "Folds", "From straight curtains to deeply folded ones.") \
    X("aurora", 3, "Curtain height", "From low over the snow to high in the sky.") \
    X("aurora", 4, "Tails", "How long the tails of light reach.") \
    X("aurora", 5, "Spacing", "From curtains packed close to curtains far apart.") \
    X("winter", 0, "Ripple height", "How high the rings rise on the pond.") \
    X("winter", 1, "Frost", "More bumps, frost and pines.") \
    X("winter", 2, "Wind", "How hard the wind blows.") \
    X("winter", 3, "Moon height", "From a moon on the horizon to one high in the sky.") \
    X("winter", 4, "Snowfall", "More snow, and higher banks.") \
    X("winter", 5, "Clear air", "From fog close by to a clear view, with a wider pond.") \
    X("aurora_ocean", 1, "Ribbons", "From thin ribbons to wide ones, with more chop on the sea.") \
    X("aurora_ocean", 2, "Bend", "How far the curtains bend.") \
    X("aurora_ocean", 3, "Curtain depth", "From one low band to layers that tower up the sky.") \
    X("aurora_ocean", 4, "Glow", "How far the curtains glow, and how high the sea swells.") \
    X("aurora_ocean", 5, "Reach", "How far you can see over the water.") \
    X("spectrum_terrain", 1, "Contour lines", "From smooth hills with few lines to rough hills with many.") \
    X("spectrum_terrain", 2, "Winding", "Winds the valley one way or the other, with a straight valley between.") \
    X("spectrum_terrain", 3, "Ridges", "From a few broad ridges to many narrow ones.") \
    X("spectrum_terrain", 4, "Hills and glow", "From low, dim hills to high ones with bright lines.") \
    X("spectrum_terrain", 5, "Reach", "How far you can see down the valley.") \
    X("ringed_planet", 1, "Ringlets", "From thin rings to thick ones.") \
    X("ringed_planet", 2, "Belt waves", "From smooth belts to belts that bend in long waves round the planet.") \
    X("ringed_planet", 3, "Colour", "Turns the colours of the planet and its rings.") \
    X("ringed_planet", 4, "Sky glow", "How far the air and its aurora glow.") \
    X("ringed_planet", 5, "Distance", "From close to the planet to far out.")
