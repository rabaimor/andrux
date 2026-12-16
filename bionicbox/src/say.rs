//! Lines of its own, to the error output, so a command's output stays the
//! command's; --verbose and --guide show each step.
use std::sync::atomic::{AtomicBool, Ordering};
pub static VERBOSE: AtomicBool = AtomicBool::new(false);
pub fn say(s: &str) { eprintln!("{s}"); }
pub fn note(s: &str) { if VERBOSE.load(Ordering::Relaxed) { eprintln!("{s}"); } }
pub fn verbose() -> bool { VERBOSE.load(Ordering::Relaxed) }
