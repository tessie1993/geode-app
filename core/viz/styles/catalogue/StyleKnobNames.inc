// What the six style knobs (lib_scene_uniforms' uKnob[0..5]: Pulse, Texture, Flow, Tone, Build, Space) do in one style,
// where its world gives them a meaning of its own: X(style id, knob, label, one-line description). Knob k is
// bit k of StyleKnobReads.inc. A style not listed here keeps the knobs' general names. 0.5 is the style as authored.
#define GEODE_STYLE_KNOB_NAMES(X) \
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
    X("outrun_drive", 0, "Page slap", "How hard the beat runs through the paper, from still sheets to leaping folds.") \
    X("outrun_drive", 1, "Fold in fold", "From big plain sheets to pleats in pleats and fine print.") \
    X("outrun_drive", 2, "Winding road", "From dead straight to a road that swings from side to side.") \
    X("outrun_drive", 3, "Paper stock", "From pale tissue in daylight to deep foil that shimmers.") \
    X("outrun_drive", 4, "Pop up", "From a flat map to towering mountains, scenes and folded strip.") \
    X("outrun_drive", 5, "World curl", "From a little round world that drops away to a road that curls overhead.") \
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
    X("terra_wire", 5, "Closeness", "A small solid in a wide land, or one that fills the screen.")
