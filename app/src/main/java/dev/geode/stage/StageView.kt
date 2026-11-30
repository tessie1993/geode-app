package dev.geode.stage

/**
 * Compatibility name for existing Compose call sites. The surface itself is GameActivity's real `SurfaceView`;
 * [StageSurfaceController] is the non-View owner that lays it out and moves it to a Presentation.
 */
typealias StageView = StageSurfaceController
