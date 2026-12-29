// The two knobs a style has beside its family's six: X(style id, sound part, name, one-line caption, look part, name, one-line
// caption). A part is a graph of one knob, app/src/main/assets/sound_nodes/knobs/parts/<part>.json, and says what the knob
// moves; the name and caption say what that does to this style. Chosen by hand, for what the style shows and what its six
// leave still. The rules for names are at the top of StyleKnobNames.inc.
#define GEODE_KNOB_PARTS(X) \
    X("bass_swell") \
    X("bass_bend") \
    X("bass_wobble") \
    X("bass_wide") \
    X("bass_smoke") \
    X("kick_bulge") \
    X("kick_push") \
    X("kick_copies") \
    X("kick_layer") \
    X("snare_rings") \
    X("snare_fringes") \
    X("snare_dots") \
    X("snare_sparks") \
    X("hat_glitter") \
    X("melody_colours") \
    X("melody_shapes") \
    X("chord_colours") \
    X("voice_glow") \
    X("loud_colours") \
    X("soft_glow") \
    X("repeat_grid") \
    X("far_layer") \
    X("shape_morph") \
    X("space_bend") \
    X("side_twist") \
    X("colour_range") \
    X("warm_cold") \
    X("pale_vivid") \
    X("print_dots") \
    X("flat_steps") \
    X("colour_fringes") \
    X("lens_bulge") \
    X("view_width") \
    X("flight_speed") \
    X("moving_speed") \
    X("endless_dive") \
    X("old_film") \
    X("other_shape")

#define GEODE_STYLE_KNOB_PARTS(X) \
    X("julia", "bass_swell", "Bass swell", "Deep bass makes the whole column swell towards you.", "warm_cold", "Cold to warm", "From icy blue light to warm firelight.") \
    X("tunnel", "kick_copies", "Kick more pipes", "Each kick makes more pipes appear round you.", "flight_speed", "Flight speed", "From standing still in the tube to racing down it.") \
    X("mandel", "melody_shapes", "Melody shapes", "High notes bend the wheels into other shapes.", "pale_vivid", "Pale to vivid", "From nearly grey metal to strong colour.") \
    X("kaleido", "snare_fringes", "Snare rainbow", "The snare splits every edge into rainbow colours.", "moving_speed", "Tumble speed", "How fast the glass tumbles in the tube.") \
    X("plasma", "melody_colours", "Melody colours", "The plasma changes hue as the tune goes up and down.", "print_dots", "Print dots", "Turns the plasma into the dots of a printed poster.") \
    X("bars", "loud_colours", "Loud colours", "Louder music brings more colours into the towers.", "lens_bulge", "Lens bulge", "Bends the skyline inward or outward like a round lens.") \
    X("ring", "loud_colours", "Loud colours", "Louder music brings more colours into the blades.", "warm_cold", "Cold to warm", "From cold blue air to a warm glow.") \
    X("scope", "snare_fringes", "Snare fringes", "Each snare tears the traces into coloured edges.", "old_film", "Old film look", "Adds scan lines, grain and dark corners like an old tube set.") \
    X("liss", "chord_colours", "Chord colours", "Each new chord gives the line another colour.", "repeat_grid", "Repeats", "From one knot to a wall of knots.") \
    X("warp", "kick_push", "Kick rush", "Each kick throws you forward through the streaks.", "moving_speed", "Warp speed", "From a slow drift to a race through the stars.") \
    X("grid", "kick_bulge", "Kick bulge", "Each kick makes the floor and roof bulge out at you.", "colour_fringes", "Colour fringes", "Splits the lines into red and blue edges.") \
    X("voronoi", "voice_glow", "Voice glow", "Voices and lead sounds make the chambers glow.", "view_width", "View width", "From a close look at a few chambers to a wide view.") \
    X("metaballs", "bass_swell", "Bass swell", "Deep bass makes the drops and threads swell.", "repeat_grid", "Repeats", "From one net of drops to a grid of copies.") \
    X("ripples", "melody_colours", "Melody colours", "The water changes hue as the tune goes up and down.", "lens_bulge", "Fish-eye lens", "Bends the sea inward or outward like a round lens.") \
    X("starfield", "snare_sparks", "Snare sparks", "Each snare lights a cloud of drifting sparks.", "view_width", "View width", "From a narrow look into space to a very wide one.") \
    X("waves", "snare_dots", "Snare dots", "Each snare breaks the bands into printed dots.", "lens_bulge", "Lens bulge", "Bends the lanes inward or outward like a round lens.") \
    X("hexgrid", "snare_rings", "Snare rings", "Each snare sends a ring of bent light over the tiles.", "colour_range", "More colours", "From tiles of one colour to the whole palette.") \
    X("spiral", "bass_wobble", "Bass wobble", "Deep bass makes the cords shiver out of line.", "colour_fringes", "Colour fringes", "Splits the edges of the cords into red and blue.") \
    X("aurora", "chord_colours", "Chord colours", "Each new chord gives the sky another colour.", "soft_glow", "Glow", "How far light spills out of the curtains.") \
    X("solar", "voice_glow", "Voice glow", "Voices and lead sounds make the sun shine brighter.", "warm_cold", "Cold to warm", "From a cold blue star to a warm golden one.") \
    X("winter", "hat_glitter", "Hi-hat sparkle", "Each hi-hat makes the snow and frost glitter.", "warm_cold", "Cold to warm", "From deep winter blue to a warm evening.") \
    X("lava", "bass_smoke", "Bass smoke", "Deep bass sends glowing smoke off the lava.", "soft_glow", "Heat glow", "How far light spills out of the cracks.") \
    X("vanishing", "kick_push", "Kick rush", "Each kick pushes you towards the far point.", "warm_cold", "Cold to warm", "From cold blue light to warm golden light.") \
    X("morphogen", "bass_bend", "Bass bend", "Deep bass bends the whole stair out of shape.", "endless_dive", "Endless dive", "From staying put to diving in without end.") \
    X("nebula", "melody_colours", "Melody colours", "The gas changes hue with the tune.", "space_bend", "Gas bend", "Bends the gas like smoke in the wind.") \
    X("noneuclid", "chord_colours", "Chord colours", "Each new chord gives the crystal space another hue.", "colour_fringes", "Colour fringes", "Splits every wire into coloured edges.") \
    X("kifs", "kick_bulge", "Kick bulge", "Each kick makes the figure bulge out at you.", "colour_fringes", "Colour fringes", "Splits the edges into red and blue.") \
    X("orb_lattice", "melody_shapes", "Melody shapes", "High notes turn the balls into other shapes.", "lens_bulge", "Lens bulge", "Bends the rows of balls inward or outward like a lens.") \
    X("rod_tunnel", "snare_fringes", "Snare rainbow", "The snare splits the rods into rainbow edges.", "print_dots", "Print dots", "Turns the picture into printed dots.") \
    X("neon_tiles", "voice_glow", "Voice glow", "Voices and lead sounds make the neon flare.", "old_film", "Old film look", "Adds scan lines, grain and dark corners like an old screen.") \
    X("chroma_orb", "snare_dots", "Snare dots", "Each snare breaks the ball into printed dots.", "shape_morph", "Shape change", "Melts the ball into other shapes.") \
    X("mandala_dome", "chord_colours", "Chord colours", "Each new chord gives the dome another colour.", "flat_steps", "Flat colours", "From soft shading to a few flat colours, like paper cuts.") \
    X("bead_vortex", "bass_bend", "Bass bend", "Deep bass bends the strings of beads.", "pale_vivid", "Pale to vivid", "From pale pearls to strong colours.") \
    X("merkaba_grid", "bass_bend", "Bass bend", "Deep bass bends the whole grid of stars.", "shape_morph", "Shape change", "Melts the stars into other shapes.") \
    X("spiral_eye", "snare_dots", "Snare dots", "Each snare breaks the bands into printed dots.", "lens_bulge", "Lens bulge", "Bulges the eye out at you or sucks it in.") \
    X("blacklight_bloom", "melody_colours", "Melody colours", "The flowers change hue with the tune.", "colour_fringes", "Colour fringes", "Splits the petals into glowing red and blue edges.") \
    X("fractal_temple", "chord_colours", "Chord colours", "Each new chord lights the temple in another colour.", "view_width", "View width", "From a narrow look at one tower to the whole city.") \
    X("curl_bloom", "kick_layer", "Kick front bloom", "Each kick pushes a second flower in front of you.", "endless_dive", "Endless dive", "From resting to diving into the flower without end.") \
    X("nectar_flow", "bass_swell", "Bass swell", "Deep bass makes the flower and thread swell.", "colour_range", "More colours", "From honey of one colour to the whole palette.") \
    X("crystal_canyon", "bass_wide", "Bass wide view", "Deep bass opens your view of the canyon wide.", "flight_speed", "Flight speed", "From hanging still to racing through the canyon.") \
    X("neon_city", "snare_sparks", "Snare sparks", "Each snare lights sparks that drift over the city.", "colour_fringes", "Colour fringes", "Splits the neon into red and blue edges.") \
    X("particle_tunnel", "kick_push", "Kick rush", "Each kick throws you forward through the dots.", "moving_speed", "Tunnel speed", "From a slow drift to a race down the tunnel.") \
    X("chrome_nebula", "snare_rings", "Snare rings", "Each snare sends a ring of bent light over the chrome.", "far_layer", "Tubes behind", "Hangs a second tangle of tubes behind the first.") \
    X("fractal_dive", "voice_glow", "Voice glow", "Voices and lead sounds make the mountains glow.", "shape_morph", "Land shape", "Melts the mountains into other shapes.") \
    X("aurora_ocean", "melody_colours", "Melody colours", "Sky and sea change hue with the tune.", "pale_vivid", "Pale to vivid", "From a pale night to a blazing sky.") \
    X("spectrum_terrain", "loud_colours", "Loud colours", "Louder music makes the hills more colourful.", "old_film", "Old film look", "Adds scan lines, grain and dark corners like an old screen.") \
    X("outrun_drive", "bass_wide", "Bass wide view", "Deep bass opens your view of the road wide.", "flight_speed", "Driving speed", "From parked by the road to racing down it.") \
    X("menger_core", "snare_dots", "Snare dots", "Each snare breaks the stars into printed dots.", "colour_range", "More colours", "From one colour of lacquer to the whole palette.") \
    X("gyroid_cavern", "bass_smoke", "Bass smoke", "Deep bass fills the dark of the cave with coloured smoke.", "shape_morph", "Shape change", "Melts the walls of the maze into other shapes.") \
    X("ringed_planet", "snare_sparks", "Snare sparks", "Each snare lights a cloud of drifting sparks.", "view_width", "View width", "From a narrow look at the planet to a very wide one.") \
    X("jelly_abyss", "bass_smoke", "Bass smoke", "Deep bass stirs glowing clouds in the dark water.", "soft_glow", "Glow", "How far light spills out of the lanterns.") \
    X("ribbon_storm", "kick_bulge", "Kick bulge", "Each kick makes the storm bulge out at you.", "moving_speed", "Storm speed", "How fast the ribbons fly past.") \
    X("prism_rain", "snare_rings", "Snare rings", "Each snare sends a ring through the rain.", "pale_vivid", "Pale to vivid", "From grey rain to blazing colour.") \
    X("supershape", "kick_layer", "Kick front body", "Each kick pushes a second body in front of you.", "repeat_grid", "Repeats", "From one great body to a grid of them.") \
    X("fractal_tunnel", "chord_colours", "Chord colours", "Each new chord lights the tunnel in another colour.", "flight_speed", "Flight speed", "From hanging still to racing down the tunnel.") \
    X("glow_vortex", "bass_swell", "Bass swell", "Deep bass makes the rings swell towards you.", "shape_morph", "Shape change", "Melts the rings into other shapes.") \
    X("neon_chrome_sea", "snare_sparks", "Snare spray", "Each snare lights a spray of sparks over the sea.", "warm_cold", "Cold to warm", "From a cold steel sea to a warm golden one.") \
    X("black_hole", "bass_bend", "Bass space bend", "Deep bass bends the space round the hole.", "view_width", "View width", "From a narrow look at the hole to a very wide sky.") \
    X("hex_hive", "voice_glow", "Voice glow", "Voices and lead sounds make the cells glow.", "colour_range", "More colours", "From a hive of one colour to the whole palette.") \
    X("mandelbox_cathedral", "bass_wide", "Bass wide view", "Deep bass opens your view of the church wide.", "soft_glow", "Window glow", "How far light spills out of the windows.") \
    X("morph_world", "bass_swell", "Bass swell", "Deep bass makes the shapes swell towards you.", "colour_fringes", "Colour fringes", "Splits the edges of the shapes into red and blue.") \
    X("pool", "chord_colours", "Chord colours", "Each new chord gives the water another colour.", "warm_cold", "Cold to warm", "From a cold blue pool to a warm evening one.") \
    X("arbor_grove", "snare_sparks", "Snare fireflies", "Each snare lights a swarm of fireflies in the air.", "moving_speed", "Growing speed", "How fast the branches grow and roll.") \
    X("arbor_willow", "bass_bend", "Bass wind", "Deep bass blows the whole tree out of line.", "soft_glow", "Glow", "How far light spills out of the threads.") \
    X("arbor_coral", "bass_smoke", "Bass clouds", "Deep bass stirs coloured clouds in the water.", "pale_vivid", "Pale to vivid", "From bleached coral to strong colour.") \
    X("arbor_frost", "hat_glitter", "Hi-hat sparkle", "Each hi-hat makes the ice glitter.", "colour_range", "More colours", "From ice of one colour to the whole palette.") \
    X("arbor_bolt", "snare_fringes", "Snare shock", "Each snare splits the bolts into red and blue.", "colour_range", "More colours", "From lightning of one colour to the whole palette.") \
    X("arbor_roots", "voice_glow", "Voice glow", "Voices and lead sounds make the roots glow.", "warm_cold", "Cold to warm", "From cold moonlight to warm lamplight.") \
    X("arbor_bonsai", "melody_colours", "Melody colours", "The leaves change hue with the tune.", "flat_steps", "Flat colours", "From soft shading to a few flat colours, like a woodcut.") \
    X("arbor_canopy", "kick_layer", "Kick leaf layer", "Each kick pushes extra leaves in front of you.", "colour_range", "More colours", "From leaves of one colour to the whole palette.") \
    X("arbor_rosette", "snare_dots", "Snare dots", "Each snare breaks the enamel into printed dots.", "far_layer", "Flower behind", "Hangs a second great flower behind the first.") \
    X("arbor_spire", "snare_rings", "Snare rings", "Each snare sends a ring of bent light up the spires.", "lens_bulge", "Lens bulge", "Bends the spires inward or outward like a lens.") \
    X("arbor_synapse", "snare_sparks", "Snare sparks", "Each snare fires a cloud of sparks between the globes.", "moving_speed", "Signal speed", "How fast the signals run through the net.") \
    X("arbor_sakura", "bass_swell", "Bass swell", "Deep bass makes the blossom swell towards you.", "space_bend", "Dream bend", "Bends tree and sky like a dream.") \
    X("bulb_classic", "kick_layer", "Kick front layer", "Each kick pushes a second body in front of you.", "far_layer", "Layer behind", "Hangs a second great body behind the first.") \
    X("bulb_julia", "bass_smoke", "Bass smoke", "Deep bass fills the dark round the flowers with smoke.", "far_layer", "Flowers behind", "Hangs a second ball of flowers behind the first.") \
    X("bulb_slice", "snare_dots", "Snare dots", "Each snare breaks the bands into printed dots.", "warm_cold", "Cold to warm", "From cold blue stone to warm golden stone.") \
    X("bulb_lotus", "snare_sparks", "Snare pollen", "Each snare lights a cloud of floating pollen.", "pale_vivid", "Pale to vivid", "From pale petals to blazing ones.") \
    X("bulb_ink", "bass_wobble", "Bass ink wobble", "Deep bass makes the lines shiver like a shaky hand.", "print_dots", "Print dots", "Turns the drawing into printed dots.") \
    X("bulb_glow", "melody_colours", "Melody colours", "The threads change hue with the tune.", "shape_morph", "Shape change", "Melts the rings into other shapes.") \
    X("bulb_cavern", "chord_colours", "Chord colours", "Each new chord lights land and sea in another colour.", "space_bend", "Dream bend", "Bends the land and the sea like a dream.") \
    X("bulb_shell", "voice_glow", "Voice light", "Voices and lead sounds light the lanterns up.", "warm_cold", "Cold to warm", "From cold moonlight to warm lamplight.") \
    X("bulb_prism", "snare_fringes", "Snare rainbow", "The snare splits the jewel into rainbow edges.", "repeat_grid", "Repeats", "From one jewel to a grid of them.") \
    X("bulb_contour", "kick_bulge", "Kick bulge", "Each kick makes the body bulge out at you.", "colour_range", "More colours", "From tiles of one colour to the whole palette.") \
    X("bulb_chrome", "snare_rings", "Snare rings", "Each snare sends a ring of bent light over the metal.", "space_bend", "Liquid bend", "Bends the metal and the room like a liquid.") \
    X("bulb_hybrid", "melody_colours", "Melody colours", "The storeys change hue with the tune.", "pale_vivid", "Pale to vivid", "From bare stone to strong colour.") \
    X("chrys_bloom", "voice_glow", "Voice glow", "Voices and lead sounds make the petals glow.", "lens_bulge", "Lens bulge", "Bulges the bloom out at you or sucks it in.") \
    X("chrys_phyllo", "kick_layer", "Kick front beads", "Each kick pushes a second layer of beads in front.", "moving_speed", "Growing speed", "How fast new beads grow out of the middle.") \
    X("chrys_dahlia", "bass_bend", "Bass bend", "Deep bass bends the whole flower out of shape.", "colour_range", "More colours", "From a flower of one colour to the whole palette.") \
    X("chrys_lotus", "melody_colours", "Melody colours", "Water and petals change hue with the tune.", "soft_glow", "Glow", "How far light spills out of the flower.") \
    X("chrys_meadow", "snare_sparks", "Snare fireflies", "Each snare lights a swarm of fireflies over the field.", "warm_cold", "Cold to warm", "From a cold morning to a warm evening.") \
    X("chrys_corolla", "chord_colours", "Chord colours", "Each new chord gives the trumpets another colour.", "repeat_grid", "Repeats", "From one ball of flowers to a grid of them.") \
    X("chrys_glass", "snare_fringes", "Snare rainbow", "The snare splits the panes into rainbow edges.", "space_bend", "Melted glass", "Bends the window like glass in a fire.") \
    X("chrys_ink", "bass_wobble", "Bass ink wobble", "Deep bass makes the brush strokes shiver.", "old_film", "Old film look", "Adds grain, lines and dark corners like an old film.") \
    X("chrys_neon", "snare_dots", "Snare dots", "Each snare breaks the neon into printed dots.", "colour_fringes", "Colour fringes", "Splits the petals into red and blue edges.") \
    X("chrys_fall", "bass_swell", "Bass swell", "Deep bass makes the folds swell towards you.", "flat_steps", "Flat colours", "From soft shading to a few flat colours, like folded paper.") \
    X("chrys_kaleido", "snare_rings", "Snare rings", "Each snare sends a ring of bent light over the bloom.", "space_bend", "Silk bend", "Bends the petals like silk in water.") \
    X("chrys_tunnel", "chord_colours", "Chord colours", "Each new chord lights the petals in another colour.", "moving_speed", "Tunnel speed", "From a slow drift to a race down the tunnel.") \
    X("lucid_weave", "snare_fringes", "Snare fringes", "Each snare tears the threads into coloured edges.", "lens_bulge", "Lens bulge", "Bends the cloth inward or outward like a lens.") \
    X("lucid_mandala", "kick_bulge", "Kick bulge", "Each kick makes the mandala bulge out at you.", "pale_vivid", "Pale to vivid", "From pale paper to blazing colour.") \
    X("lucid_spiral", "voice_glow", "Voice glow", "Voices and lead sounds make the courts glow.", "colour_fringes", "Colour fringes", "Splits the edges of the hill into red and blue.") \
    X("lucid_tunnel", "melody_colours", "Melody colours", "The walls change hue with the tune.", "lens_bulge", "Lens bulge", "Bends the tunnel inward or outward like a lens.") \
    X("lucid_disc", "snare_dots", "Snare dots", "Each snare breaks the discs into printed dots.", "colour_range", "More colours", "From tiles of one colour to the whole palette.") \
    X("lucid_hive", "kick_copies", "Kick extra walls", "Each kick makes more cells appear round you.", "space_bend", "Melted space", "Bends the walls of the hive like wax.") \
    X("lucid_ink", "snare_rings", "Snare drops", "Each snare drops a ring into the ink bath.", "moving_speed", "Ink speed", "How fast the ink drifts and curls.") \
    X("lucid_mirror", "bass_wobble", "Bass shiver", "Deep bass makes the mirrors shiver.", "repeat_grid", "Repeats", "From one bloom to a wall of them.") \
    X("lucid_bulge", "kick_layer", "Kick front skin", "Each kick pushes a second skin of cells in front.", "far_layer", "Layer behind", "Hangs a second skin of cells behind the first.") \
    X("lucid_petal", "snare_sparks", "Snare pollen", "Each snare lights a cloud of floating pollen.", "warm_cold", "Cold to warm", "From cold blue glass to warm amber.") \
    X("lucid_lattice", "bass_bend", "Bass bend", "Deep bass bends the rows of stars.", "shape_morph", "Shape change", "Melts the crystals into other shapes.") \
    X("lucid_vortex", "bass_smoke", "Bass mist", "Deep bass raises glowing mist off the water.", "colour_range", "More colours", "From dye of one colour to the whole palette.") \
    X("dive_lattice", "kick_push", "Kick drop", "Each kick drops you further down the shaft.", "flight_speed", "Falling speed", "From hanging in the air to racing down.") \
    X("dive_jewel", "snare_fringes", "Snare rainbow", "The snare splits the gems into rainbow edges.", "flight_speed", "Flight speed", "From standing in a hall to racing through them all.") \
    X("dive_mushroom", "snare_sparks", "Snare spores", "Each snare lights a cloud of floating spores.", "warm_cold", "Cold to warm", "From a cold blue wood to a warm lit one.") \
    X("dive_gyro", "kick_bulge", "Kick bulge", "Each kick makes the rings bulge out at you.", "moving_speed", "Spin speed", "How fast the rings turn in each other.") \
    X("dive_mandala", "voice_glow", "Voice glow", "Voices and lead sounds make the petals glow.", "flight_speed", "Flight speed", "From resting at one flower to racing through them all.") \
    X("dive_serpent", "bass_wide", "Bass wide view", "Deep bass opens your view of the road wide.", "flight_speed", "Driving speed", "From standing on the road to racing down it.") \
    X("dive_helix", "snare_rings", "Snare rings", "Each snare sends a ring of bent light down the cables.", "shape_morph", "Shape change", "Melts the cables into other shapes.") \
    X("dive_accordion", "snare_dots", "Snare dots", "Each snare breaks the paper into printed dots.", "flight_speed", "Flight speed", "From hanging still to racing through the folds.") \
    X("dive_orbit", "snare_sparks", "Snare stars", "Each snare lights a cloud of small stars.", "colour_range", "More colours", "From a system of one colour to the whole palette.") \
    X("dive_neon", "bass_swell", "Bass swell", "Deep bass pushes the glowing walls towards you.", "flight_speed", "Flight speed", "From hanging still to racing down the shaft.") \
    X("dive_cycle", "kick_copies", "Kick new worlds", "Each kick makes more small worlds appear.", "flight_speed", "Diving speed", "From resting at one world to racing into the next.") \
    X("dive_show", "bass_wide", "Bass wide view", "Deep bass opens your view of the show wide.", "moving_speed", "Show speed", "How fast the show runs past you.") \
    X("glass_orb", "snare_fringes", "Snare rainbow", "The snare splits the pearls into rainbow edges.", "space_bend", "Melted glass", "Bends the ball like glass in a fire.") \
    X("glass_pool", "melody_colours", "Melody colours", "The water changes hue with the tune.", "moving_speed", "Wave speed", "How fast the waves run over the mosaic.") \
    X("glass_prism", "hat_glitter", "Hi-hat sparkle", "Each hi-hat makes the glass glitter.", "repeat_grid", "Repeats", "From one crystal to a grid of them.") \
    X("glass_lens", "kick_bulge", "Kick bulge", "Each kick makes the lenses bulge out at you.", "repeat_grid", "Repeats", "Shows the lenses once, or many times side by side.") \
    X("glass_drops", "voice_glow", "Voice light", "Voices and lead sounds make the drops light up.", "colour_range", "More colours", "From water of one colour to the whole palette.") \
    X("glass_bubbles", "bass_swell", "Bass swell", "Deep bass makes the bubbles swell towards you.", "moving_speed", "Floating speed", "How fast the bubbles float and turn.") \
    X("glass_marble", "chord_colours", "Chord colours", "Each new chord gives the glass another colour.", "print_dots", "Print dots", "Turns the marble into printed dots.") \
    X("glass_caustic", "bass_smoke", "Bass smoke", "Deep bass sends coloured smoke round the tower.", "soft_glow", "Light glow", "How far the bright light spills out.") \
    X("glass_cubes", "snare_fringes", "Snare fringes", "Each snare tears the edges into red and blue.", "far_layer", "City behind", "Hangs a second glass city behind the first.") \
    X("glass_gem", "voice_glow", "Voice glow", "Voices and lead sounds make the stone glow.", "colour_fringes", "Colour fringes", "Splits the light at the edges of the stone into red and blue.") \
    X("glass_ice", "hat_glitter", "Hi-hat sparkle", "Each hi-hat makes the ice glitter.", "warm_cold", "Cold to warm", "From deep blue ice to warm sunrise light.") \
    X("glass_knot", "bass_bend", "Bass bend", "Deep bass bends the whole knot out of shape.", "colour_fringes", "Colour fringes", "Splits the glass into red and blue edges.") \
    X("nebula_dust", "bass_smoke", "Bass dust cloud", "Deep bass raises glowing clouds of dust.", "warm_cold", "Cold to warm", "From cold moonlight to warm desert light.") \
    X("nebula_spiral", "snare_dots", "Snare dots", "Each snare breaks the wheel into printed dots.", "soft_glow", "Glow", "How far light spills out of the wheel.") \
    X("nebula_ring", "snare_sparks", "Snare stars", "Each snare lights a cloud of small stars.", "colour_range", "More colours", "From a gate of one colour to the whole palette.") \
    X("nebula_veil", "chord_colours", "Chord colours", "Each new chord dyes the silk another colour.", "space_bend", "Dream bend", "Bends the silk and the night like a dream.") \
    X("nebula_pulsar", "kick_bulge", "Kick bulge", "Each kick makes the star bulge out at you.", "view_width", "View width", "From a narrow look at the star to a very wide sky.") \
    X("nebula_cluster", "bass_smoke", "Bass smoke", "Deep bass fills the dark of the hall with smoke.", "colour_range", "More colours", "From worlds of one colour to the whole palette.") \
    X("nebula_nova", "snare_sparks", "Snare stars", "Each snare throws out a cloud of small stars.", "lens_bulge", "Lens bulge", "Bulges the star out at you or sucks it in.") \
    X("nebula_horizon", "melody_colours", "Melody colours", "The rings change hue with the tune.", "moving_speed", "Record speed", "How fast the record turns.") \
    X("nebula_pillars", "voice_glow", "Voice glow", "Voices and lead sounds make the pillars glow.", "colour_fringes", "Colour fringes", "Splits the strands into red and blue edges.") \
    X("nebula_flight", "kick_push", "Kick rush", "Each kick throws you forward through the canyon.", "flight_speed", "Flight speed", "From hanging still to racing through the canyon.") \
    X("nebula_storm", "melody_colours", "Melody colours", "The ink changes hue with the tune.", "repeat_grid", "Repeats", "From one storm to a grid of them.") \
    X("nebula_web", "kick_copies", "Kick extra lace", "Each kick makes more lace appear.", "space_bend", "Silk bend", "Bends the silk like a dream.") \
    X("terra_ridge", "snare_rings", "Snare rings", "Each snare sends a ring of bent light over the land.", "print_dots", "Print dots", "Turns the land into printed dots.") \
    X("terra_dunes", "bass_swell", "Bass swell", "Deep bass makes the dunes swell towards you.", "flight_speed", "Flight speed", "From standing in the sand to racing over it.") \
    X("terra_canyon", "bass_wide", "Bass wide view", "Deep bass opens your view of the city wide.", "far_layer", "Canyon behind", "Hangs a second canyon behind the first.") \
    X("terra_glacier", "hat_glitter", "Hi-hat sparkle", "Each hi-hat makes the ice glitter.", "warm_cold", "Cold to warm", "From deep blue ice to ice in warm evening light.") \
    X("terra_isles", "bass_wide", "Bass wide view", "Deep bass opens your view of the sea wide.", "flight_speed", "Flight speed", "From resting on the sea to racing over it.") \
    X("terra_mesa", "snare_dots", "Snare dots", "Each snare breaks the paper into printed dots.", "colour_range", "More colours", "From paper of one colour to the whole palette.") \
    X("terra_volcano", "bass_smoke", "Bass smoke", "Deep bass sends glowing smoke off the rock.", "soft_glow", "Fire glow", "How far light spills out of the fire.") \
    X("terra_terraces", "chord_colours", "Chord colours", "Each new chord lights the stones in another colour.", "old_film", "Old film look", "Adds grain, lines and dark corners like an old film.") \
    X("terra_moon", "snare_sparks", "Snare stars", "Each snare lights a cloud of small stars.", "pale_vivid", "Pale to vivid", "From bare grey metal to strong colour.") \
    X("terra_night", "voice_glow", "Voice moonlight", "Voices and lead sounds make the night glow.", "flight_speed", "Flight speed", "From resting over the land to racing across it.") \
    X("terra_topo", "melody_colours", "Melody colours", "The map changes hue with the tune.", "flat_steps", "Flat colours", "From soft shading to flat map colours.") \
    X("terra_wire", "snare_dots", "Snare dots", "Each snare breaks the shapes into printed dots.", "space_bend", "Dream bend", "Bends the ribbon and the land like a dream.") \
    X("truchet_arcs", "snare_fringes", "Snare fringes", "Each snare tears the lace into coloured edges.", "soft_glow", "Glow", "How far light spills out of the lace.") \
    X("truchet_hex", "bass_swell", "Bass swell", "Deep bass makes the net swell towards you.", "colour_range", "More colours", "From ropes of one colour to the whole palette.") \
    X("truchet_weave", "bass_bend", "Bass bend", "Deep bass bends the basket out of shape.", "old_film", "Old film look", "Adds grain, lines and dark corners like an old film.") \
    X("truchet_maze", "kick_layer", "Kick front walls", "Each kick pushes more walls up in front of you.", "lens_bulge", "Lens bulge", "Bends the maze inward or outward like a lens.") \
    X("truchet_tri", "snare_dots", "Snare dots", "Each snare breaks the city into printed dots.", "colour_range", "More colours", "From roofs of one colour to the whole palette.") \
    X("truchet_quad", "melody_colours", "Melody colours", "The columns change hue with the tune.", "print_dots", "Print dots", "Turns the columns into printed dots.") \
    X("truchet_tubes", "kick_layer", "Kick front ropes", "Each kick pushes extra ropes in front of you.", "moving_speed", "Rope speed", "How fast the ropes wind and trade places.") \
    X("truchet_neon", "voice_glow", "Voice glow", "Voices and lead sounds make the neon flare.", "old_film", "Old film look", "Adds scan lines, grain and dark corners like an old screen.") \
    X("truchet_flow", "bass_smoke", "Bass mist", "Deep bass raises glowing mist between the roofs.", "warm_cold", "Cold to warm", "From a cold night city to a warm evening one.") \
    X("truchet_knot", "melody_colours", "Melody colours", "The film changes hue with the tune.", "space_bend", "Dream bend", "Bends the whole knot like a dream.") \
    X("truchet_tunnel", "kick_push", "Kick rush", "Each kick throws you forward down the pipe.", "flight_speed", "Flight speed", "From resting in the pipe to racing through it.") \
    X("truchet_relief", "snare_rings", "Snare rings", "Each snare sends a ring of bent light over the stone.", "colour_fringes", "Colour fringes", "Splits the steps into red and blue edges.") \
    X("foam_fall", "kick_copies", "Kick extra webs", "Each kick makes more webs appear round you.", "colour_fringes", "Colour fringes", "Splits the webs into red and blue edges.") \
    X("foam_neon", "snare_dots", "Snare dots", "Each snare breaks the foam into printed dots.", "moving_speed", "Foam speed", "How fast the cells turn and swap.") \
    X("foam_soap", "melody_shapes", "Melody shapes", "High notes bend the films into other shapes.", "lens_bulge", "Lens bulge", "Bulges the bubbles out at you or sucks them in.") \
    X("foam_chrome", "kick_bulge", "Kick bulge", "Each kick makes the metal bulge out at you.", "far_layer", "Metal behind", "Hangs a second metal flower behind the first.") \
    X("foam_ember", "bass_smoke", "Bass smoke", "Deep bass sends glowing smoke off the coals.", "soft_glow", "Heat glow", "How far light spills out of the fire.") \
    X("foam_ice", "snare_fringes", "Snare rainbow", "The snare splits the ice into rainbow edges.", "warm_cold", "Cold to warm", "From deep blue ice to warm light.") \
    X("foam_orb", "bass_swell", "Bass swell", "Deep bass makes the balls swell towards you.", "pale_vivid", "Pale to vivid", "From nearly grey balls to strong colour.") \
    X("foam_kaleido", "bass_bend", "Bass bend", "Deep bass bends the pillars and arches.", "moving_speed", "Turning speed", "How fast the rooms turn and drift.") \
    X("foam_ink", "kick_copies", "Kick extra ink", "Each kick makes more ink flowers appear.", "flat_steps", "Flat colours", "From soft shading to a few flat inks.") \
    X("foam_coral", "snare_sparks", "Snare plankton", "Each snare lights a cloud of drifting plankton.", "pale_vivid", "Pale to vivid", "From bleached coral to strong colour.") \
    X("foam_ghost", "kick_layer", "Kick ghost layer", "Each kick pushes another ghost in front.", "shape_morph", "Shape change", "Melts the slices into other shapes.") \
    X("foam_show", "melody_colours", "Melody colours", "The cells change hue with the tune.", "lens_bulge", "Lens bulge", "Bends the cells inward or outward like a round lens.") \
    X("flame_veil", "bass_swell", "Bass swell", "Deep bass makes the cloth swell towards you.", "pale_vivid", "Pale to vivid", "From pale silk to blazing colour.") \
    X("flame_spiral", "voice_glow", "Voice glow", "Voices and lead sounds make the balls glow.", "shape_morph", "Shape change", "Melts the spiral into other shapes.") \
    X("flame_orb", "chord_colours", "Chord colours", "Each new chord gives the ball another colour.", "soft_glow", "Glow", "Light spills out of the bright parts of the ball.") \
    X("flame_star", "snare_fringes", "Snare fringes", "Each snare tears the star into red and blue edges.", "shape_morph", "Shape change", "Melts the star into other shapes.") \
    X("flame_lotus", "snare_sparks", "Snare pollen", "Each snare lights a cloud of floating pollen.", "soft_glow", "Glow", "How far light spills out of the petals.") \
    X("flame_helix", "melody_colours", "Melody colours", "The floors change hue with the tune.", "repeat_grid", "Repeats", "From one tower to a grid of them.") \
    X("flame_knot", "bass_bend", "Bass bend", "Deep bass bends the knot and the wall.", "warm_cold", "Cold to warm", "From cold blue metal to warm copper.") \
    X("flame_web", "voice_glow", "Voice glow", "Voices and lead sounds make the threads glow.", "view_width", "View width", "From a narrow look down the hall to a very wide one.") \
    X("flame_aurora", "bass_swell", "Bass swell", "Deep bass makes the curtains swell towards you.", "pale_vivid", "Pale to vivid", "From pale silk to a blazing sky.") \
    X("flame_nova", "snare_sparks", "Snare stars", "Each snare throws out a cloud of small stars.", "moving_speed", "Star speed", "How fast the arms turn and burn.") \
    X("opal_bubbles", "melody_colours", "Melody colours", "The bubbles change hue with the tune.", "moving_speed", "Floating speed", "How fast the bubbles float and turn.") \
    X("opal_nautilus", "chord_colours", "Chord colours", "Each new chord gives the shell another colour.", "repeat_grid", "Repeats", "From one shell to a grid of them.") \
    X("opal_melt", "melody_shapes", "Melody melt", "High notes melt the shapes into other ones.", "lens_bulge", "Lens bulge", "Bulges the shapes out at you or sucks them in.") \
    X("opal_domes", "snare_dots", "Snare dots", "Each snare breaks the domes into printed dots.", "space_bend", "Liquid bend", "Bends the domes like a liquid.") \
    X("opal_pearls", "hat_glitter", "Hi-hat sparkle", "Each hi-hat makes the pearls glitter.", "soft_glow", "Pearl glow", "How far light spills out of the chain.") \
    X("opal_lava", "bass_smoke", "Bass smoke", "Deep bass sends glowing smoke off the waves.", "flat_steps", "Flat colours", "From smooth shades to a few flat steps of colour.") \
    X("opal_ribbon", "melody_colours", "Melody colours", "The ribbons change hue with the tune.", "space_bend", "Ribbon bend", "Bends the ribbons like glass in a fire.") \
    X("opal_cells", "kick_bulge", "Kick bulge", "Each kick makes the cells bulge out at you.", "shape_morph", "Shape change", "Melts the cells into other shapes.") \
    X("opal_rings", "snare_rings", "Snare rings", "Each snare sends a ring of bent light over the cages.", "warm_cold", "Cold to warm", "From cold blue rings to warm golden ones.") \
    X("opal_drop", "voice_glow", "Voice glow", "Voices and lead sounds make the drops glow.", "colour_fringes", "Colour fringes", "Splits the edges of the splash into red and blue.") \
    X("hollow_sinew", "bass_bend", "Bass bend", "Deep bass bends the whole knot out of shape.", "old_film", "Old film look", "Adds grain, lines and dark corners like an old film.") \
    X("hollow_cave", "bass_wide", "Bass wide view", "Deep bass opens your view of the palace wide.", "shape_morph", "Shape change", "Melts the halls into other shapes.") \
    X("hollow_ribs", "snare_sparks", "Snare sparks", "Each snare lights a cloud of sparks in the rings.", "flight_speed", "Flight speed", "From hanging still to racing through the rings.") \
    X("hollow_coral", "bass_smoke", "Bass clouds", "Deep bass stirs coloured clouds in the water.", "view_width", "View width", "From a narrow look into the reef to a very wide one.") \
    X("hollow_roots", "melody_colours", "Melody colours", "The stained glass changes hue with the tune.", "warm_cold", "Cold to warm", "From cold moonlight to warm sunlight.") \
    X("hollow_hive", "snare_dots", "Snare dots", "Each snare breaks the enamel into printed dots.", "lens_bulge", "Lens bulge", "Bends the comb inward or outward like a lens.") \
    X("hollow_throat", "voice_glow", "Voice glow", "Voices and lead sounds make the wax glow.", "flight_speed", "Flight speed", "From hanging still to racing down the tunnel.") \
    X("hollow_neuron", "chord_colours", "Chord colours", "Each new chord gives the nerves another colour.", "moving_speed", "Signal speed", "How fast the signals run down the cables.") \
    X("hollow_bone", "snare_rings", "Snare rings", "Each snare sends a ring of bent light over the stone.", "flight_speed", "Flight speed", "From resting by the stone to flying through it.") \
    X("hollow_shell", "bass_swell", "Bass swell", "Deep bass makes the shell swell towards you.", "old_film", "Old film look", "Adds grain, lines and dark corners like an old film.") \
    X("prism_portal", "kick_push", "Kick rush", "Each kick pushes you on through the doors.", "flight_speed", "Flight speed", "From standing at a door to racing through them all.") \
    X("prism_rosette", "chord_colours", "Chord colours", "Each new chord gives the window another colour.", "other_shape", "Second pattern", "Melts the panes into the style's other pattern.") \
    X("prism_arcade", "hat_glitter", "Hi-hat sparkle", "Each hi-hat makes the crystal glitter.", "view_width", "View width", "From a narrow look down the hall to a very wide one.") \
    X("prism_fan", "melody_colours", "Melody colours", "The fans change hue with the tune.", "lens_bulge", "Lens bulge", "Bends the fans inward or outward like a lens.") \
    X("prism_crown", "snare_fringes", "Snare rainbow", "The snare splits the crown into rainbow edges.", "other_shape", "Second shape", "Melts the stars into the style's other body.") \
    X("prism_jewel", "snare_sparks", "Snare sparks", "Each snare lights a cloud of sparks round the jewel.", "colour_fringes", "Colour fringes", "Splits the glass into red and blue edges.") \
    X("prism_nest", "kick_bulge", "Kick bulge", "Each kick makes the jewel bulge out at you.", "other_shape", "Second jewel", "Melts the jewel into the style's other form.") \
    X("prism_braid", "kick_copies", "Kick more braids", "Each kick makes more braids appear beside you.", "other_shape", "Second shape", "Melts the strands into the style's other form.") \
    X("prism_facet", "hat_glitter", "Hi-hat sparkle", "Each hi-hat makes the facets glitter.", "other_shape", "Second cut", "Melts the stone into the style's other cut.") \
    X("prism_mercury", "snare_rings", "Snare rings", "Each snare sends a ring over the metal.", "repeat_grid", "Repeats", "From one crown to a grid of them.") \
    X("fluor_whorl", "snare_dots", "Snare dots", "Each snare breaks the ridges into printed dots.", "other_shape", "Second pattern", "Melts the ridges into the style's other pattern.") \
    X("fluor_lattice", "bass_bend", "Bass bend", "Deep bass bends the threads out of line.", "colour_fringes", "Colour fringes", "Splits the threads into red and blue edges.") \
    X("fluor_coffer", "kick_push", "Kick push", "Each kick pushes you up towards the ceiling.", "soft_glow", "Lamp glow", "How far light spills out of the lamps.") \
    X("fluor_column", "chord_colours", "Chord colours", "Each new chord gives the columns another colour.", "other_shape", "Second shape", "Melts the columns into the style's other form.") \
    X("fluor_orb", "melody_shapes", "Melody shapes", "High notes bend the ball into other shapes.", "soft_glow", "Neon glow", "How far light spills out of the tubes.") \
    X("fluor_coil", "bass_smoke", "Bass smoke", "Deep bass fills the dark with glowing smoke.", "pale_vivid", "Pale to vivid", "From pale neon to blazing neon.") \
    X("fluor_weave", "melody_shapes", "Melody shapes", "High notes bend the ropes into other shapes.", "old_film", "Old film look", "Adds scan lines, grain and dark corners like an old screen.") \
    X("fluor_scales", "kick_layer", "Kick scale layer", "Each kick pushes a second skin of scales in front.", "other_shape", "Second pattern", "Melts the scales into the style's other pattern.") \
    X("fluor_filigree", "melody_colours", "Melody colours", "The lace changes hue with the tune.", "repeat_grid", "Repeats", "Shows the lace once, or many times side by side.") \
    X("fluor_honeycomb", "melody_shapes", "Melody shapes", "High notes bend the rooms into other shapes.", "soft_glow", "Light spill", "How far light spills out of the lamps.") \
    X("loom_braid", "snare_dots", "Snare dots", "Each snare breaks the ribbons into printed dots.", "space_bend", "Cloth bend", "Bends the braid like a loose cloth.") \
    X("loom_net", "melody_colours", "Melody colours", "The yarn changes hue with the tune.", "repeat_grid", "Repeats", "From one net to a wall of them.") \
    X("loom_cloth", "snare_rings", "Snare rings", "Each snare sends a ring of bent light over the cloth.", "other_shape", "Second weave", "Melts the cloth into the style's other weave.") \
    X("loom_cocoon", "voice_glow", "Voice glow", "Voices and lead sounds make the silk glow.", "other_shape", "Second shape", "Melts the cocoons into the style's other form.") \
    X("loom_spokes", "kick_bulge", "Kick bulge", "Each kick makes the web bulge out at you.", "moving_speed", "Wheel speed", "How fast the wheels turn.") \
    X("loom_rope", "melody_shapes", "Melody shapes", "High notes bend the ropes into other shapes.", "lens_bulge", "Lens bulge", "Bends the ropes inward or outward like a lens.") \
    X("loom_curtain", "bass_swell", "Bass swell", "Deep bass makes the cloth swell towards you.", "shape_morph", "Shape change", "Melts the hexagons into other shapes.") \
    X("loom_basket", "loud_colours", "Loud colours", "Louder music makes the straps more colourful.", "flat_steps", "Flat colours", "From smooth shades to a few flat steps of colour.") \
    X("loom_sail", "snare_sparks", "Snare spray", "Each snare lights a spray of drops in the air.", "view_width", "View width", "From a narrow look up the mast to a very wide sky.") \
    X("loom_spool", "snare_fringes", "Snare fringes", "Each snare tears the threads into coloured edges.", "flat_steps", "Flat colours", "From soft shading to a few flat colours.") \
    X("shard_splinter", "voice_glow", "Voice glow", "Voices and lead sounds make the pieces glow.", "other_shape", "Second shape", "Melts the block into the style's other form.") \
    X("shard_burst", "kick_bulge", "Kick bulge", "Each kick makes the crystal bulge out at you.", "print_dots", "Print dots", "Turns the crystal into printed dots.") \
    X("shard_panes", "chord_colours", "Chord colours", "Each new chord gives the panes another colour.", "colour_fringes", "Colour fringes", "Splits the panes into red and blue edges.") \
    X("shard_spires", "hat_glitter", "Hi-hat sparkle", "Each hi-hat makes the mountains glitter.", "other_shape", "Second shape", "Melts the mountains into the style's other form.") \
    X("shard_wall", "snare_dots", "Snare dots", "Each snare breaks the wall into printed dots.", "lens_bulge", "Lens bulge", "Bends the wall inward or outward like a lens.") \
    X("shard_stair", "melody_colours", "Melody colours", "The steps change hue with the tune.", "other_shape", "Second shape", "Melts the steps into the style's other form.") \
    X("shard_needles", "snare_fringes", "Snare rainbow", "The snare splits the needles into rainbow edges.", "other_shape", "Second shape", "Melts the needles into the style's other form.") \
    X("shard_tunnel", "snare_rings", "Snare rings", "Each snare sends a ring of bent light down the shaft.", "far_layer", "Tunnel behind", "Hangs a second mast behind the first.") \
    X("shard_rods", "voice_glow", "Voice glow", "Voices and lead sounds make the bars glow.", "other_shape", "Second shape", "Melts the bars into the style's other form.") \
    X("shard_ring", "snare_sparks", "Snare sparks", "Each snare lights a cloud of sparks round the ring.", "other_shape", "Second shape", "Melts the stones into the style's other form.") \
    X("petal_rose", "bass_swell", "Bass swell", "Deep bass makes the rose swell towards you.", "other_shape", "Second flower", "Melts the rose into the style's other flower.") \
    X("petal_gates", "kick_copies", "Kick extra gates", "Each kick makes more gates open round you.", "far_layer", "Gates behind", "Hangs a second set of gates behind the first.") \
    X("petal_bells", "melody_shapes", "Melody shapes", "High notes bend the bells into other shapes.", "view_width", "View width", "From a narrow look at one bell to a very wide one.") \
    X("petal_drift", "snare_sparks", "Snare petals", "Each snare lights a cloud of drifting specks.", "shape_morph", "Shape change", "Melts the petals into other shapes.") \
    X("petal_buds", "melody_shapes", "Melody shapes", "High notes bend the flowers into other shapes.", "other_shape", "Second flower", "Melts the buds into the style's other flower.") \
    X("petal_garland", "kick_layer", "Kick front chain", "Each kick pushes a second garland in front.", "warm_cold", "Cold to warm", "From a cold morning to a warm evening.") \
    X("petal_scales", "snare_rings", "Snare rings", "Each snare sends a ring of bent light over the fans.", "other_shape", "Second fan", "Melts the fans into the style's other shape.") \
    X("petal_fern", "bass_smoke", "Bass mist", "Deep bass raises glowing mist between the leaves.", "pale_vivid", "Pale to vivid", "From dry leaves to blazing colour.") \
    X("petal_seed", "kick_layer", "Kick front seeds", "Each kick pushes a second row of heads in front.", "moving_speed", "Growing speed", "How fast the seeds grow and turn.") \
    X("petal_stair", "voice_glow", "Voice glow", "Voices and lead sounds make the petals glow.", "shape_morph", "Shape change", "Melts the flowers into other shapes.") \
    X("fold_lace", "hat_glitter", "Hi-hat sparkle", "Each hi-hat makes the pearls glitter.", "soft_glow", "Pearl glow", "How far light spills out of the lace.") \
    X("fold_nerve", "snare_sparks", "Snare sparks", "Each snare fires a cloud of sparks between the strands.", "shape_morph", "Shape change", "Melts the strands into other shapes.") \
    X("fold_spire", "bass_wide", "Bass wide view", "Deep bass opens your view of the towers wide.", "shape_morph", "Shape change", "Melts the towers into other shapes.") \
    X("fold_vault", "bass_smoke", "Bass smoke", "Deep bass fills the hall with glowing smoke.", "far_layer", "Vault behind", "Hangs a second vault behind the first.") \
    X("fold_onion", "kick_layer", "Kick front rings", "Each kick pushes more rings in front of you.", "other_shape", "Second shape", "Melts the shells into the style's other form.") \
    X("fold_strata", "bass_wobble", "Bass tremor", "Deep bass makes the rock shiver.", "warm_cold", "Cold to warm", "From cold grey light to warm desert light.") \
    X("fold_twin", "snare_fringes", "Snare fringes", "Each snare tears the paper edges into red and blue.", "other_shape", "Second pattern", "Folds the paper into the style's other pattern.") \
    X("fold_scaffold", "bass_swell", "Bass swell", "Deep bass makes the temple swell towards you.", "other_shape", "Second shape", "Melts the blocks into the style's other form.") \
    X("fold_thorn", "melody_colours", "Melody colours", "The thorns change hue with the tune.", "other_shape", "Second shape", "Melts the thorns into the style's other form.") \
    X("fold_quartz", "hat_glitter", "Hi-hat sparkle", "Each hi-hat makes the crystals glitter.", "space_bend", "Melted glass", "Bends the crystals like glass in a fire.") \
    X("silk_web", "melody_colours", "Melody colours", "The threads change hue with the tune.", "repeat_grid", "Repeats", "Shows the web once, or many times side by side.") \
    X("silk_bloom", "chord_colours", "Chord colours", "Each new chord gives the flower another colour.", "soft_glow", "Glow", "How far light spills out of the threads.") \
    X("silk_weave", "snare_fringes", "Snare fringes", "Each snare splits the threads into coloured edges.", "repeat_grid", "Repeats", "From one weave to a wall of them.") \
    X("silk_shell", "voice_glow", "Voice glow", "Voices and lead sounds make the shells glow.", "side_twist", "Twist", "Winds the shells round, one way or the other.") \
    X("silk_spiral", "kick_bulge", "Kick bulge", "Each kick makes the spiral bulge out at you.", "endless_dive", "Endless dive", "From staying put to falling into the spiral without end.") \
    X("silk_fold", "bass_smoke", "Bass smoke", "Deep bass stirs coloured smoke behind the threads.", "side_twist", "Twist", "Winds the folds round, one way or the other.") \
    X("silk_hyper", "snare_sparks", "Snare sparks", "Each snare lights a cloud of drifting sparks.", "lens_bulge", "Lens bulge", "Bulges the bloom out at you or sucks it in.") \
    X("silk_resonance", "snare_dots", "Snare dots", "Each snare breaks the threads into printed dots.", "moving_speed", "Drawing speed", "How fast the threads are drawn.") \
    X("silk_curl", "melody_colours", "Melody colours", "The curls change hue with the tune.", "side_twist", "Twist", "Winds the curls round, one way or the other.") \
    X("silk_pendulum", "chord_colours", "Chord colours", "Each new chord gives the lines another colour.", "moving_speed", "Swing speed", "How fast the pendulums swing.") \
    X("acid_tv", "snare_fringes", "Snare fringes", "Each snare tears the picture into red and blue.", "old_film", "Old film look", "Adds scan lines, grain and dark corners like an old set.") \
    X("acid_well", "kick_bulge", "Kick bulge", "Each kick makes the well bulge out at you.", "endless_dive", "Endless dive", "From staying put to falling down the well without end.") \
    X("acid_kaleid", "chord_colours", "Chord colours", "Each new chord gives the pattern another colour.", "repeat_grid", "Repeats", "Shows the pattern once, or many times side by side.") \
    X("acid_droste", "voice_glow", "Voice glow", "Voices and lead sounds make the picture glow.", "lens_bulge", "Lens bulge", "Bulges the picture out at you or sucks it in.") \
    X("acid_prism", "snare_rings", "Snare ripples", "Each snare sends a ring through the colours.", "colour_fringes", "Colour fringes", "Splits every edge into more colours.") \
    X("acid_mosh", "snare_dots", "Snare dots", "Each snare breaks the picture into printed dots.", "flat_steps", "Flat colours", "From smooth colour to a few hard steps.") \
    X("acid_scan", "hat_glitter", "Hi-hat static", "Each hi-hat fills the picture with static.", "moving_speed", "Scan speed", "How fast the picture runs.") \
    X("acid_solar", "melody_colours", "Melody colours", "The picture changes hue with the tune.", "soft_glow", "Glow", "How far light spills out of the bright parts.") \
    X("acid_mirror", "snare_sparks", "Snare sparks", "Each snare lights a cloud of drifting sparks.", "repeat_grid", "Repeats", "From one picture to a wall of them.") \
    X("acid_smear", "bass_smoke", "Bass smoke", "Deep bass stirs coloured smoke through the paint.", "print_dots", "Print dots", "Turns the paint into printed dots.") \
    X("myco_polycephalum", "snare_rings", "Snare ripples", "Each snare sends a ring through the web.", "moving_speed", "Growing speed", "How fast the web creeps and grows.") \
    X("myco_rivals", "chord_colours", "Chord colours", "Each new chord gives the colonies another colour.", "lens_bulge", "Lens bulge", "Bends the colonies inward or outward like a round lens.") \
    X("myco_symbiosis", "melody_colours", "Melody colours", "The web changes hue with the tune.", "side_twist", "Twist", "Winds the web round, one way or the other.") \
    X("myco_predator", "snare_fringes", "Snare fringes", "Each snare tears the web into red and blue.", "moving_speed", "Hunting speed", "How fast the hunters move.") \
    X("myco_ghosts", "bass_smoke", "Bass mist", "Deep bass stirs pale mist behind the web.", "old_film", "Old film look", "Adds grain, lines and dark corners like an old film.") \
    X("myco_circuit", "hat_glitter", "Hi-hat static", "Each hi-hat crackles over the lines.", "repeat_grid", "Repeats", "From one circuit to a wall of them.") \
    X("myco_silkroad", "kick_bulge", "Kick bulge", "Each kick makes the roads bulge out at you.", "endless_dive", "Endless dive", "From staying put to diving into the roads without end.") \
    X("myco_sporestorm", "snare_sparks", "Snare spores", "Each snare lights a cloud of floating spores.", "lens_bulge", "Lens bulge", "Bulges the storm out at you or sucks it in.") \
    X("myco_capillary", "snare_dots", "Snare dots", "Each snare breaks the veins into printed dots.", "lens_bulge", "Lens bulge", "Bends the veins inward or outward like a round lens.") \
    X("myco_frostvein", "hat_glitter", "Hi-hat sparkle", "Each hi-hat makes the frost glitter.", "warm_cold", "Cold to warm", "From deep blue ice to warm light.") \
    X("cymatics", "kick_bulge", "Kick bulge", "Each kick makes the plate bulge out at you.", "flat_steps", "Flat colours", "From smooth shades to a few flat steps of colour.") \
    X("chladni_sand", "hat_glitter", "Hi-hat sand", "Each hi-hat shakes loose grains over the plate.", "warm_cold", "Cold to warm", "From cold steel to warm sand.") \
    X("bessel_drum", "bass_swell", "Bass swell", "Deep bass makes the drum swell towards you.", "soft_glow", "Glow", "How far light spills out of the lines.") \
    X("harmonograph", "melody_colours", "Melody colours", "The lines change hue with the tune.", "side_twist", "Twist", "Winds the drawing round, one way or the other.") \
    X("faraday", "snare_rings", "Snare ripples", "Each snare sends a ring over the water.", "repeat_grid", "Repeats", "From one dish to a wall of them.") \
    X("harmonic_shell", "chord_colours", "Chord colours", "Each new chord gives the shell another colour.", "lens_bulge", "Lens bulge", "Bulges the shell out at you or sucks it in.") \
    X("caustic_sheet", "voice_glow", "Voice light", "Voices and lead sounds make the light flare.", "space_bend", "Water bend", "Bends the light like deep water.") \
    X("levitator", "snare_sparks", "Snare sparks", "Each snare lights a cloud of floating sparks.", "old_film", "Old film look", "Adds grain, lines and dark corners like an old film.") \
    X("standing_chamber", "snare_fringes", "Snare fringes", "Each snare splits the waves into red and blue.", "endless_dive", "Endless dive", "From staying put to diving in without end.") \
    X("rosensweig", "kick_bulge", "Kick bulge", "Each kick makes the metal bulge out at you.", "colour_fringes", "Colour fringes", "Splits the spikes into red and blue edges.") \
    X("kundt_tube", "snare_dots", "Snare dots", "Each snare breaks the tube into printed dots.", "moving_speed", "Wave speed", "How fast the waves run in the tube.") \
    X("fluid", "melody_colours", "Melody colours", "The ink changes hue with the tune.", "space_bend", "Bend", "How far the ink bends.") \
    X("fluid_ink", "snare_rings", "Snare drops", "Each snare drops a ring into the water.", "flat_steps", "Flat colours", "From soft clouds to flat patches of ink.") \
    X("fluid_oilslick", "chord_colours", "Chord colours", "Each new chord gives the oil another colour.", "side_twist", "Twist", "Winds the oil round, one way or the other.") \
    X("fluid_neon", "snare_fringes", "Snare fringes", "Each snare tears the neon into red and blue.", "old_film", "Old film look", "Adds scan lines, grain and dark corners like an old screen.") \
    X("fluid_chrome", "kick_bulge", "Kick bulge", "Each kick makes the metal bulge out at you.", "repeat_grid", "Repeats", "From one pool of metal to a wall of them.") \
    X("fluid_smoke", "bass_bend", "Bass wind", "Deep bass blows the smoke out of line.", "pale_vivid", "Pale to vivid", "From grey smoke to strong colour.") \
    X("fluid_lava", "voice_glow", "Voice heat", "Voices and lead sounds make the lava flare.", "moving_speed", "Lava speed", "How fast the lava runs.") \
    X("fluid_marble", "snare_dots", "Snare dots", "Each snare breaks the marble into printed dots.", "space_bend", "Marble bend", "Bends the marble into waves.") \
    X("fluid_aurora", "bass_swell", "Bass swell", "Deep bass makes the sky swell towards you.", "lens_bulge", "Lens bulge", "Bends the sky inward or outward like a lens.") \
    X("curlflow", "melody_colours", "Melody colours", "The dots change hue with the tune.", "warm_cold", "Cold to warm", "From cold blue dots to warm golden dots.") \
    X("marble_burst", "melody_colours", "Melody colours", "The bust and its dots change hue with the tune.", "soft_glow", "Glow", "Light spills out of the dots.") \
    X("crystal_tumble", "chord_colours", "Chord colours", "Each new chord gives the crystals another colour.", "lens_bulge", "Lens bulge", "Bends the dish inward or outward like a lens.") \
    X("life_orbium", "kick_bulge", "Kick bulge", "Each kick makes the living shapes bulge out at you.", "moving_speed", "Life speed", "How fast the shapes live and move.") \
    X("life_gyre", "chord_colours", "Chord colours", "Each new chord gives the garden another colour.", "repeat_grid", "Repeats", "Shows the garden once, or many times side by side.") \
    X("life_helix", "bass_smoke", "Bass clouds", "Deep bass stirs coloured clouds in the dark.", "pale_vivid", "Pale to vivid", "From pale shapes to strong colour.") \
    X("life_pulsar", "snare_sparks", "Snare sparks", "Each snare lights a cloud of drifting sparks.", "moving_speed", "Life speed", "How fast the colony lives and beats.") \
    X("life_hydro", "snare_rings", "Snare ripples", "Each snare sends a ring through the water.", "lens_bulge", "Lens bulge", "Bulges the shapes out at you or sucks them in.") \
    X("life_bug", "snare_dots", "Snare dots", "Each snare breaks the bugs into printed dots.", "moving_speed", "Crawling speed", "How fast the bugs crawl.") \
    X("life_mitosis", "melody_colours", "Melody colours", "The cells change hue with the tune.", "repeat_grid", "Repeats", "From one dish of cells to a wall of them.") \
    X("life_coral", "voice_glow", "Voice light", "Voices and lead sounds make the coral light up.", "warm_cold", "Cold to warm", "From cold deep water to warm shallows.") \
    X("life_labyrinth", "bass_wobble", "Bass ink wobble", "Deep bass makes the ink lines shiver.", "print_dots", "Print dots", "Turns the ink into printed dots.") \
    X("life_worms", "snare_fringes", "Snare fringes", "Each snare tears the worms into red and blue.", "warm_cold", "Cold to warm", "From cold blue worms to warm embers.")
