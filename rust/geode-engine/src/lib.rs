//! The Rust side of Geode's engine port.
//!
//! One module per C++ unit, each a faithful port of the original (the C++ stays until the port is
//! proven: docs/rust-port.md). `ffi` is the C ABI the C++ engine links.

pub mod ffi;
pub mod playlist;
