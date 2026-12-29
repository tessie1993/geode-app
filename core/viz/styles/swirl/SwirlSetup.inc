// The settings of a chord swirl, by the step of the setup they belong to: name, least, most, and what it is when the file
// leaves it out. World units, seconds and noise bumps a unit. What each one does stands beside it; the file is
// app/src/main/assets/particles/chord_swirl.json.
#pragma once

// 2. Where the pieces come from: a ball whose skin is dense in some places and empty in others.
#define GEODE_SWIRL_SOURCE(X)                                                     \
    X(radius, 0.05f, 1.0f, 0.24f)      /* of the ball */                          \
    X(wander, 0.0f, 1.0f, 0.30f)       /* how far each seed may move its middle */ \
    X(patches, 0.2f, 8.0f, 1.7f)       /* how fine the dense places are */        \
    X(emptyBelow, -1.0f, 1.0f, -0.05f) /* noise under this bears nothing */       \
    X(fullAbove, -1.0f, 1.0f, 0.45f)   /* and over this as much as can be */      \
    X(seeds, 2.0f, 1024.0f, 64.0f)     /* the count's wrap in the links file */   \
    X(share, 0.0f, 4.0f, 0.70f)        /* of all pieces, born a second while the gate is open */ \
    X(speed, 0.0f, 6.0f, 1.1f)         /* off the ball, where it is densest */    \
    X(speedVaries, 0.0f, 1.0f, 0.5f)                                              \
    X(bend, 0.0f, 3.0f, 0.8f)          /* how far noise turns it from the normal */ \
    X(bendDetail, 0.1f, 12.0f, 3.0f)

// 3. The swirl round a slowly changing ball, on a coarse grid.
#define GEODE_SWIRL_FIELD(X)                                                     \
    X(cells, 8.0f, 40.0f, 24.0f)       /* along each side of the grid */          \
    X(radius, 0.1f, 1.5f, 0.55f)       /* of the ball it goes round */            \
    X(bumps, 0.0f, 0.8f, 0.34f)        /* how far noise pushes its skin, by its radius */ \
    X(bumpDetail, 0.2f, 6.0f, 1.5f)                                               \
    X(change, 0.0f, 1.0f, 0.10f)       /* how fast the bumps change, bumps a second */ \
    X(padding, 0.1f, 2.0f, 0.65f)      /* room from the ball to the grid's sides, over which the swirl fades */ \
    X(nearby, 0.0f, 1.5f, 0.45f)       /* how far round the skin points count for a cell */ \
    X(speed, 0.0f, 6.0f, 0.55f)        /* of the full swirl, before the sound's scale */ \
    X(even, 0.01f, 2.0f, 0.18f)        /* higher keeps weak places weak */

// 4. The pieces on their way.
#define GEODE_SWIRL_MOTION(X)                                                    \
    X(life, 0.3f, 20.0f, 6.0f)                                                    \
    X(lifeVaries, 0.0f, 0.95f, 0.5f)                                              \
    X(drag, 0.0f, 8.0f, 1.1f)          /* a second, from birth on */              \
    X(pull, 0.0f, 20.0f, 3.5f)         /* how hard the swirl takes hold, a second */ \
    X(pullAfter, 0.0f, 5.0f, 0.15f)    /* the age at which it starts to */        \
    X(pullFull, 0.05f, 10.0f, 1.6f)    /* and at which it has all of it */        \
    X(growTime, 0.0f, 3.0f, 0.35f)                                                \
    X(shrinkFrom, 0.0f, 0.99f, 0.55f)  /* the part of its life after which it gets smaller */

// 5. What is drawn.
#define GEODE_SWIRL_LOOK(X)                                                      \
    X(pieces, 32.0f, 256.0f, 128.0f)   /* along each side of the state: 128 is 16,384 of them, at Medium */ \
    X(size, 0.001f, 0.1f, 0.0135f)     /* half a side */                          \
    X(sizeVaries, 0.0f, 0.95f, 0.65f)                                             \
    X(slab, 0.1f, 1.0f, 0.42f)         /* how thick the second form is */         \
    X(bar, 1.0f, 5.0f, 2.0f)           /* how long the third is */                \
    X(bevel, 0.0f, 0.9f, 0.30f)                                                   \
    X(smear, 0.0f, 2.0f, 0.55f)        /* how much longer its speed makes it: the motion blur's stand-in */ \
    X(colourSpeed, 0.05f, 6.0f, 1.0f)  /* the speed that has the last colour */   \
    X(slowColour, 0.0f, 1.0f, 0.10f)   /* places on the look's own palette */     \
    X(fastColour, 0.0f, 1.0f, 0.72f)                                              \
    X(slowLight, 0.0f, 2.0f, 0.30f)                                               \
    X(fastLight, 0.0f, 3.0f, 1.25f)                                               \
    X(fastGlow, 0.0f, 3.0f, 0.55f)     /* light of its own at the last colour */  \
    X(inside, 0.0f, 1.0f, 0.35f)       /* how light it is in the middle of the cloud */ \
    X(holdWidth, 0.2f, 3.0f, 0.86f)    /* what the frame shows to either side of the middle */ \
    X(holdHeight, 0.2f, 3.0f, 1.12f)   /* and over and under it */
