//! Keyboard language packs: everything one language brings to the keyboard,
//! in one gzipped text file (`<id>.dkl`, "Larks keyboard language").
//!
//! ```text
//! larks-keyboard-language	1
//! id	de
//! name	Deutsch
//! english	German
//! version	20261212
//! rows	qwertzuiopü	asdfghjklöä	yxcvbnm
//! accents	a	àáâ
//! accents	s	ß
//! tuning	auto_min_score	50
//! fallback	und	die	ich
//! license	Apache-2.0 AND CC-BY-4.0
//! [words]
//! der	241
//! >dass	daß
//! [next]
//! ich	bin	habe	weiß
//! [credits]
//! Free text: sources, licences, attribution.
//! ```
//!
//! The header is one `key<TAB>value...` per line. `rows` are the three
//! letter rows, one character per key; the bottom one sits between Shift
//! and Backspace. `accents` lists what a long press on a key offers, one
//! character each. `tuning` overrides a [crate::Tuning] weight while this
//! language is the one typed. `fallback` are the next words offered when
//! nothing is known after the previous word. `[words]` is a word list as
//! tools/build-dictionary writes it, `[next]` the next-word seed as
//! [crate::History::with_seed] reads it, `[credits]` the text the Settings
//! app shows and must ship with the pack.
//!
//! The header comes first so the shell and Settings can read it without
//! unpacking the lists.

use crate::lexicon::{LoadError, decode};

/// The first line of every pack, then its format version.
pub const MAGIC: &str = "larks-keyboard-language";
/// The first line of packs made before the rename to Larks (2026-12-14),
/// still the published ones and those already downloaded: same format.
pub const OLD_MAGIC: &str = "denial-keyboard-language";
pub const FORMAT: u32 = 1;
/// A pack's file name ends in this.
pub const SUFFIX: &str = ".dkl";

/// The QWERTY rows English uses.
pub const QWERTY: [&str; 3] = ["qwertyuiop", "asdfghjkl", "zxcvbnm"];

#[derive(Clone, Debug, Default, PartialEq)]
pub struct Header {
    pub id: String,
    /// The language's own name for itself ("Deutsch").
    pub name: String,
    /// Its name in English ("German").
    pub english: String,
    pub version: String,
    /// The three letter rows; empty for QWERTY.
    pub rows: Vec<String>,
    /// What a long press on a key offers.
    pub accents: Vec<(char, String)>,
    pub tuning: Vec<(String, f32)>,
    pub fallback: Vec<String>,
    pub license: String,
}

#[derive(Clone, Debug, Default)]
pub struct Pack {
    pub header: Header,
    pub words: String,
    pub next: String,
    pub credits: String,
}

/// A language id: lowercase letters, digits, `_` and `-`, 2 to 16 long.
pub fn valid_id(id: &str) -> bool {
    (2..=16).contains(&id.len())
        && id.bytes().all(|byte| {
            byte.is_ascii_lowercase() || byte.is_ascii_digit() || byte == b'_' || byte == b'-'
        })
}

fn bad(line: usize, reason: &'static str) -> LoadError {
    LoadError::Format { line, reason }
}

impl Header {
    /// The letter rows, QWERTY when the pack names none.
    pub fn letter_rows(&self) -> Vec<&str> {
        if self.rows.len() == 3 {
            self.rows.iter().map(String::as_str).collect()
        } else {
            QWERTY.to_vec()
        }
    }

    fn read_line(&mut self, number: usize, line: &str) -> Result<(), LoadError> {
        let mut fields = line.split('\t');
        let key = fields.next().unwrap_or_default();
        let rest: Vec<&str> = fields.collect();
        let one = || {
            rest.first()
                .map(|value| (*value).to_owned())
                .ok_or(bad(number, "missing value"))
        };
        match key {
            "id" => self.id = one()?,
            "name" => self.name = one()?,
            "english" => self.english = one()?,
            "version" => self.version = one()?,
            "license" => self.license = one()?,
            "rows" => {
                if rest.len() != 3 || rest.iter().any(|row| row.chars().count() < 3) {
                    return Err(bad(number, "rows wants three rows of letters"));
                }
                self.rows = rest.iter().map(|row| (*row).to_owned()).collect();
            }
            "accents" => {
                let [key, choices] = rest.as_slice() else {
                    return Err(bad(number, "accents wants a key and its choices"));
                };
                let mut chars = key.chars();
                let (Some(key), None) = (chars.next(), chars.next()) else {
                    return Err(bad(number, "an accent key is one character"));
                };
                self.accents.push((key, (*choices).to_owned()));
            }
            "tuning" => {
                let [name, value] = rest.as_slice() else {
                    return Err(bad(number, "tuning wants a name and a value"));
                };
                let value = value
                    .parse::<f32>()
                    .map_err(|_| bad(number, "tuning value is not a number"))?;
                self.tuning.push(((*name).to_owned(), value));
            }
            "fallback" => {
                self.fallback = rest
                    .iter()
                    .filter(|word| !word.is_empty())
                    .map(|word| (*word).to_owned())
                    .collect();
            }
            // Keys a newer pack adds are skipped.
            _ => {}
        }
        Ok(())
    }
}

impl Pack {
    /// Reads a pack, gzipped or plain.
    pub fn parse_bytes(bytes: &[u8]) -> Result<Self, LoadError> {
        Self::parse(&decode(bytes)?)
    }

    pub fn parse(text: &str) -> Result<Self, LoadError> {
        let mut pack = Pack::default();
        let mut section = "";
        let mut words: Vec<&str> = Vec::new();
        let mut next: Vec<&str> = Vec::new();
        let mut credits: Vec<&str> = Vec::new();
        for (index, line) in text.lines().enumerate() {
            let number = index + 1;
            if number == 1 {
                let mut fields = line.split('\t');
                if !matches!(fields.next(), Some(MAGIC | OLD_MAGIC)) {
                    return Err(bad(number, "not a keyboard language pack"));
                }
                let format: u32 = fields
                    .next()
                    .and_then(|value| value.parse().ok())
                    .ok_or(bad(number, "no format version"))?;
                if format > FORMAT {
                    return Err(bad(number, "pack is newer than this keyboard"));
                }
                continue;
            }
            if let Some(name) = line
                .strip_prefix('[')
                .and_then(|rest| rest.strip_suffix(']'))
            {
                section = match name {
                    "words" => "words",
                    "next" => "next",
                    "credits" => "credits",
                    _ => "skip",
                };
                continue;
            }
            match section {
                "" => {
                    if !line.is_empty() && !line.starts_with('#') {
                        pack.header.read_line(number, line)?;
                    }
                }
                "words" => words.push(line),
                "next" => next.push(line),
                "credits" => credits.push(line),
                _ => {}
            }
        }
        if !valid_id(&pack.header.id) {
            return Err(bad(1, "pack has no valid id"));
        }
        if words.is_empty() {
            return Err(bad(1, "pack has no words"));
        }
        pack.words = words.join("\n");
        pack.words.push('\n');
        pack.next = next.join("\n");
        pack.credits = credits.join("\n");
        Ok(pack)
    }
}

/// Reads only a pack's header from its (gzipped) start: what the shell and
/// Settings need, without unpacking the lists.
pub fn read_header(path: &std::path::Path) -> Result<Header, LoadError> {
    use std::io::{BufRead, BufReader, Read};
    let file = std::fs::File::open(path).map_err(LoadError::Io)?;
    let mut start = BufReader::new(file);
    let gzipped = start
        .fill_buf()
        .map_err(LoadError::Io)?
        .starts_with(&[0x1f, 0x8b]);
    let reader: Box<dyn Read> = if gzipped {
        Box::new(flate2::read::GzDecoder::new(start))
    } else {
        Box::new(start)
    };
    let mut text = String::new();
    for line in BufReader::new(reader).lines() {
        let line = line.map_err(LoadError::Io)?;
        if line.starts_with('[') {
            break;
        }
        text.push_str(&line);
        text.push('\n');
    }
    text.push_str("[words]\n-\t0\n");
    Pack::parse(&text).map(|pack| pack.header)
}

#[cfg(test)]
mod tests {
    use super::*;

    const SAMPLE: &str = "larks-keyboard-language\t1\nid\tde\nname\tDeutsch\n\
        english\tGerman\nversion\t1\nrows\tqwertzuiopü\tasdfghjklöä\tyxcvbnm\n\
        accents\ts\tß\ntuning\tauto_min_score\t55\nfallback\tund\tich\n\
        future\tkey\n[words]\nder\t240\nstraße\t150\n[next]\nich\tbin\thabe\n\
        [credits]\nWords: AOSP\n";

    #[test]
    fn a_pack_reads_its_header_and_sections() {
        let pack = Pack::parse(SAMPLE).unwrap();
        assert_eq!(pack.header.id, "de");
        assert_eq!(
            pack.header.letter_rows(),
            ["qwertzuiopü", "asdfghjklöä", "yxcvbnm"]
        );
        assert_eq!(pack.header.accents, [('s', "ß".to_owned())]);
        assert_eq!(pack.header.tuning, [("auto_min_score".to_owned(), 55.0)]);
        assert_eq!(pack.header.fallback, ["und", "ich"]);
        assert_eq!(pack.words, "der\t240\nstraße\t150\n");
        assert_eq!(pack.next, "ich\tbin\thabe");
        assert_eq!(pack.credits, "Words: AOSP");
        let lexicon = crate::Lexicon::parse(&pack.words).unwrap();
        assert_eq!(lexicon.len(), 2);
    }

    #[test]
    fn a_pack_without_rows_is_qwerty_and_bad_packs_are_refused() {
        let plain = SAMPLE.replace("rows\tqwertzuiopü\tasdfghjklöä\tyxcvbnm\n", "");
        assert_eq!(Pack::parse(&plain).unwrap().header.letter_rows(), QWERTY);
        assert!(Pack::parse("hello\n").is_err());
        assert!(Pack::parse(&SAMPLE.replace("\t1\n", "\t9\n")).is_err());
        assert!(Pack::parse(&SAMPLE.replace("id\tde", "id\t../x")).is_err());
    }
}
