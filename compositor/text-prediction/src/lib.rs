//! Word suggestions and autocorrection for Larks's software keyboard.
//!
//! The library is the engine larksd hosts next to its text-input broker;
//! `larks-predict` runs it on its own, and its `bench` command
//! measures accuracy against a simulated typist, so tuning needs neither a
//! compositor nor a device.

pub mod bench;
pub mod history;
pub mod layout;
pub mod lexicon;
pub mod pack;
pub mod predict;
pub mod tuning;

pub use layout::{KeyboardLayout, Point};
pub use history::History;
pub use lexicon::Lexicon;
pub use pack::Pack;
pub use predict::{Prediction, Predictor, Typed};
pub use tuning::Tuning;

/// A word list in this crate's `data/`, built by tools/build-dictionary:
/// `en`, `it`.
pub fn bundled_dictionary(language: &str) -> std::path::PathBuf {
    std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join(format!("data/{language}.words.gz"))
}

/// The English word list.
pub fn default_dictionary() -> std::path::PathBuf {
    bundled_dictionary("en")
}

/// The English word list, built in: the keyboard always has it.
pub const ENGLISH_WORDS: &[u8] = include_bytes!("../data/en.words.gz");

/// English next words counted from the Leipzig corpus (gzipped seed
/// lines); they follow [crate::history::ENGLISH_SEED]'s hand-picked ones.
pub const ENGLISH_CORPUS_NEXT: &[u8] = include_bytes!("../data/en-corpus.next.gz");

/// Chat words the English list lacks ("lol", "gonna"); add it to English.
pub const ENGLISH_CHAT_WORDS: &str = include_str!("../data/en-chat.words");

/// Chat words the Spanish list lacks ("porfa", "jaja", "xq"); add it to Spanish.
pub const SPANISH_CHAT_WORDS: &str = include_str!("../data/es-chat.words");
