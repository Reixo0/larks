//! Word suggestions for the software keyboard.
//!
//! A helper thread owns the predictor, so loading the word lists and walking
//! the trie never delay a frame. The keyboard asks again on every key; only
//! the newest question waits, older ones are dropped unanswered.
//!
//! Each question names the keyboard languages that are on, the one typed
//! first. English is built in; another language comes from its pack,
//! `larks/keyboard/languages/<id>.dkl` in a data directory (the Settings
//! app downloads them into the user's), or from an older bare word list,
//! `larks/dictionaries/<id>.words.gz`. The first language gives the
//! layout touches are measured on, its tuning and its fallback next words;
//! every one adds its words and next-word seed. A question naming no
//! language gets English and every installed one, as before packs.
//!
//! Finished words teach the next-word suggestions and the user's own
//! words; they are kept in `$XDG_DATA_HOME/larks/keyboard/learned.tsv`.

use std::path::{Path, PathBuf};
use std::sync::{Arc, Condvar, Mutex};
use std::thread::{self, JoinHandle};
use std::time::{Duration, Instant};

use larks_text_prediction::history::{self, SENTENCE_START};
use larks_text_prediction::lexicon::{decode, key_char, with_chat_words_for};
use larks_text_prediction::pack::{self, Pack};
use larks_text_prediction::{History, KeyboardLayout, Lexicon, Point, Predictor, Tuning, Typed};
use smithay::reexports::calloop::channel::{Channel, Sender, channel};
use tracing::{info, warn};

use crate::wire::{TextPrediction, TextPredictionRequest};

const DICTIONARY_DIRECTORY: &str = "larks/dictionaries";
const DICTIONARY_SUFFIX: &str = ".words.gz";
const PACK_DIRECTORY: &str = "larks/keyboard/languages";
const ENGLISH: &str = "en";
/// Word lists past the predictor's limit are ignored.
const MAX_LANGUAGES: usize = 8;
/// The layout touches are measured on; offsets come in key pitches, so only
/// its proportions matter. These are the ones the tuning was fitted on.
const LAYOUT_WIDTH: f32 = 632.0;
const LAYOUT_ROW_HEIGHT: f32 = 70.0;

#[derive(Default)]
struct Inbox {
    request: Option<TextPredictionRequest>,
    closed: bool,
}

type Shared = Arc<(Mutex<Inbox>, Condvar)>;

pub(super) struct TextPredictionService {
    inbox: Shared,
    worker: Option<JoinHandle<()>>,
}

impl TextPredictionService {
    pub(super) fn start() -> Result<(Self, Channel<TextPrediction>), std::io::Error> {
        let (answers, source) = channel();
        let inbox = Shared::default();
        let worker_inbox = inbox.clone();
        let worker = thread::Builder::new()
            .name("larks-predict".to_owned())
            .spawn(move || {
                crate::cpu_scheduling::normalize_current_worker("text-prediction");
                serve(&worker_inbox, &answers);
            })?;
        Ok((
            Self {
                inbox,
                worker: Some(worker),
            },
            source,
        ))
    }

    /// Replaces any question still waiting.
    pub(super) fn ask(&self, request: TextPredictionRequest) {
        let (inbox, wake) = &*self.inbox;
        inbox
            .lock()
            .unwrap_or_else(|error| error.into_inner())
            .request = Some(request);
        wake.notify_one();
    }
}

impl Drop for TextPredictionService {
    fn drop(&mut self) {
        let (inbox, wake) = &*self.inbox;
        inbox
            .lock()
            .unwrap_or_else(|error| error.into_inner())
            .closed = true;
        wake.notify_one();
        if let Some(worker) = self.worker.take() {
            let _ = worker.join();
        }
    }
}

/// Where learned words live, under the user's data directory.
const LEARNED_FILE: &str = "larks/keyboard/learned.tsv";
/// Learned words are written at most this often while typing.
const SAVE_INTERVAL: Duration = Duration::from_secs(10);
/// English next words when nothing is known after the previous one.
const ENGLISH_FALLBACK: &[&str] = &["the", "and", "to"];

/// What one keyboard language brings.
struct Language {
    id: String,
    words: String,
    next: String,
    /// The letter rows; empty for QWERTY.
    rows: Vec<String>,
    tuning: Vec<(String, f32)>,
    fallback: Vec<String>,
}

impl Language {
    fn english(words: String) -> Self {
        Self {
            id: ENGLISH.to_owned(),
            words: with_chat_words_for(ENGLISH, words),
            next: english_next(),
            rows: Vec::new(),
            tuning: Vec::new(),
            fallback: ENGLISH_FALLBACK.iter().map(|word| (*word).to_owned()).collect(),
        }
    }

    fn from_pack(pack: Pack) -> Self {
        let mut language = Self {
            id: pack.header.id.clone(),
            words: pack.words,
            next: pack.next,
            rows: pack.header.rows,
            tuning: pack.header.tuning,
            fallback: pack.header.fallback,
        };
        language.words = with_chat_words_for(&language.id, language.words);
        if language.id == ENGLISH && language.next.is_empty() {
            language.next = english_next();
        }
        language
    }

    /// A bare word list: the shell's built-in layout for it.
    fn from_words(id: &str, words: String) -> Self {
        if id == ENGLISH {
            return Self::english(words);
        }
        let (rows, fallback): (&[&str], &[&str]) = match id {
            "es" => (&["qwertyuiop", "asdfghjklñ", "zxcvbnm"], &["que", "de", "y"]),
            _ => (&[], &[]),
        };
        Self {
            id: id.to_owned(),
            words: with_chat_words_for(id, words),
            next: String::new(),
            rows: rows.iter().map(|row| (*row).to_owned()).collect(),
            tuning: Vec::new(),
            fallback: fallback.iter().map(|word| (*word).to_owned()).collect(),
        }
    }

    fn rows(&self) -> Vec<&str> {
        if self.rows.len() == 3 {
            self.rows.iter().map(String::as_str).collect()
        } else {
            pack::QWERTY.to_vec()
        }
    }
}

/// English's hand-picked next words, then those counted from its corpus.
fn english_next() -> String {
    let mut next = history::ENGLISH_SEED.to_owned();
    match decode(larks_text_prediction::ENGLISH_CORPUS_NEXT) {
        Ok(corpus) => {
            next.push('\n');
            next.push_str(&corpus);
        }
        Err(error) => warn!(%error, "English corpus next words left out"),
    }
    next
}

/// The predictor, what it was built from, and what the user taught it.
struct Engine {
    predictor: Predictor,
    /// The languages on, the one typed first.
    languages: Vec<String>,
    /// The languages the keyboard last asked for, as it named them.
    requested: Vec<String>,
    fallback: Vec<String>,
    texts: Vec<String>,
    history: History,
    learned_path: Option<PathBuf>,
    saved: Instant,
    unsaved: bool,
    /// The context last learned from, so one finished word counts once.
    last_learned: String,
}

impl Engine {
    /// Switches to the languages the keyboard asks for, when they changed.
    fn select(&mut self, requested: &[String]) {
        if requested == self.requested.as_slice() {
            return;
        }
        self.requested = requested.to_vec();
        let started = Instant::now();
        let languages = resolve(requested);
        let ids: Vec<String> = languages.iter().map(|language| language.id.clone()).collect();
        if ids == self.languages {
            return;
        }
        let texts: Vec<String> = languages.iter().map(|language| language.words.clone()).collect();
        self.history.clear_seed();
        for language in &languages {
            self.history.add_seed(&language.next);
        }
        let lexicon = match build_lexicon(&texts, &self.history) {
            Ok(lexicon) => lexicon,
            Err(error) => {
                warn!(%error, languages = ?ids, "keyboard languages not loaded");
                return;
            }
        };
        let first = &languages[0];
        let mut tuning = Tuning::default();
        for (name, value) in &first.tuning {
            if let Err(error) = tuning.set(name, *value) {
                warn!(%error, language = %first.id, "keyboard tuning skipped");
            }
        }
        self.fallback = languages
            .iter()
            .map(|language| &language.fallback)
            .find(|fallback| !fallback.is_empty())
            .cloned()
            .unwrap_or_default();
        let layout = KeyboardLayout::phone_rows(LAYOUT_WIDTH, LAYOUT_ROW_HEIGHT, &first.rows());
        self.predictor = Predictor::new(lexicon, layout, tuning);
        self.texts = texts;
        info!(
            languages = ?ids,
            words = self.predictor.lexicon.len(),
            elapsed_ms = started.elapsed().as_millis() as u64,
            "keyboard languages switched"
        );
        self.languages = ids;
    }

    fn rebuild(&mut self) {
        match build_lexicon(&self.texts, &self.history) {
            Ok(lexicon) => self.predictor.lexicon = lexicon,
            Err(error) => warn!(%error, "keyboard user words left out"),
        }
    }

    fn save(&mut self, force: bool) {
        if !self.unsaved || (!force && self.saved.elapsed() < SAVE_INTERVAL) {
            return;
        }
        let Some(path) = self.learned_path.as_ref() else {
            return;
        };
        self.saved = Instant::now();
        self.unsaved = false;
        if let Err(error) = write_private(path, &self.history.serialize()) {
            warn!(%error, "keyboard history not saved");
        }
    }
}

fn serve(inbox: &Shared, answers: &Sender<TextPrediction>) {
    let started = Instant::now();
    let mut engine = match load() {
        Ok(engine) => engine,
        Err(error) => {
            warn!(%error, "the keyboard has no word suggestions");
            return;
        }
    };
    info!(
        languages = ?engine.languages,
        words = engine.predictor.lexicon.len(),
        elapsed_ms = started.elapsed().as_millis() as u64,
        "keyboard word suggestions ready"
    );
    let (inbox, wake) = &**inbox;
    loop {
        let request = {
            let mut guard = inbox.lock().unwrap_or_else(|error| error.into_inner());
            loop {
                if guard.closed {
                    drop(guard);
                    engine.save(true);
                    return;
                }
                if let Some(request) = guard.request.take() {
                    break request;
                }
                if engine.unsaved {
                    let (next, _) = wake
                        .wait_timeout(guard, SAVE_INTERVAL)
                        .unwrap_or_else(|error| error.into_inner());
                    guard = next;
                    if guard.request.is_none() && !guard.closed {
                        engine.save(true);
                    }
                } else {
                    guard = wake.wait(guard).unwrap_or_else(|error| error.into_inner());
                }
            }
        };
        let prediction = answer(&mut engine, request);
        engine.save(false);
        if answers.send(prediction).is_err() {
            engine.save(true);
            return;
        }
    }
}

/// The words before the cursor, as the keyboard sends them: the last one,
/// and the one before it ("." for a sentence start, "" when unknown).
fn last_two(previous: &str) -> (&str, &str) {
    let mut words = previous.split_whitespace().rev();
    let last = words.next().unwrap_or("");
    let before = words.next().unwrap_or("");
    (before, last)
}

fn answer(engine: &mut Engine, request: TextPredictionRequest) -> TextPrediction {
    engine.select(&request.languages);
    let (before, last) = last_two(&request.previous);
    if request.word.is_empty() {
        // A word was finished: learn it once, then say what may follow.
        if !last.is_empty() && last != SENTENCE_START && request.previous != engine.last_learned {
            engine.last_learned = request.previous.clone();
            let known = engine.predictor.knows(last);
            if engine.history.learn(before, last, known) {
                engine.rebuild();
            }
            if engine.history.take_changed() {
                engine.unsaved = true;
            }
        }
        let suggestions = if last.is_empty() {
            Vec::new()
        } else {
            let fallback: Vec<&str> = engine.fallback.iter().map(String::as_str).collect();
            engine.history.next(last, 3, &fallback)
        };
        return TextPrediction {
            serial: request.serial,
            word: request.word,
            correction: None,
            suggestions,
            languages: engine.languages.clone(),
        };
    }
    let predictor = &engine.predictor;
    let touches: Vec<Option<Point>> = request
        .word
        .chars()
        .zip(
            request
                .touches
                .iter()
                .copied()
                .chain(std::iter::repeat(None)),
        )
        .map(|(character, offset)| {
            let (dx, dy) = offset?;
            predictor.layout.touch_at(key_char(character)?, dx, dy)
        })
        .collect();
    let preferred_languages = predictor.sentence_languages(&request.previous);
    let mut prediction = predictor.predict_in_languages(
        Typed {
            text: &request.word,
            touches: &touches,
            manual_capital: request.manual_capital,
        },
        preferred_languages,
    );
    // What the user wrote after this word before comes first, then what
    // the language's seed says follows it.
    if !last.is_empty() {
        let learned = engine.history.learned_after(last, &request.word);
        let seeded = engine.history.seeded_after(last, &request.word);
        let typed = request.word.chars().count();
        let mut front: Vec<String> = Vec::new();
        let candidates = learned
            .into_iter()
            .take(2)
            .map(|(word, _)| word)
            .chain(seeded.into_iter().take(1).map(str::to_owned));
        for word in candidates {
            if front.len() < 2
                && word != request.word
                && word.chars().count() > typed
                && prediction.correction.as_deref() != Some(word.as_str())
                && !front.iter().any(|known| known.eq_ignore_ascii_case(&word))
            {
                front.push(word);
            }
        }
        if !front.is_empty() {
            prediction.suggestions.retain(|word| !front.contains(word));
            front.append(&mut prediction.suggestions);
            prediction.suggestions = front;
        }
    }
    TextPrediction {
        serial: request.serial,
        word: request.word,
        correction: prediction.correction,
        suggestions: prediction.suggestions,
        languages: engine.languages.clone(),
    }
}

/// The word lists, then the user's own words as part of the first.
fn build_lexicon(texts: &[String], history: &History) -> Result<Lexicon, String> {
    let mut texts = texts.to_vec();
    if let Some(first) = texts.first_mut() {
        if !first.ends_with('\n') {
            first.push('\n');
        }
        for (word, uses) in history.user_words() {
            // Common enough to win against a near miss, never above the
            // everyday words.
            let frequency = (110 + 6 * uses.min(8)).min(158);
            first.push_str(&format!("{word}\t{frequency}\n"));
        }
    }
    Lexicon::parse_all(&texts).map_err(|error| error.to_string())
}

/// The languages `requested` names that are installed, in its order; with
/// none named, English then every installed one. English when nothing is
/// left.
fn resolve(requested: &[String]) -> Vec<Language> {
    let mut ids: Vec<String> = Vec::new();
    if requested.is_empty() {
        ids.push(ENGLISH.to_owned());
        ids.extend(installed_languages());
    } else {
        ids.extend(requested.iter().cloned());
    }
    let mut languages: Vec<Language> = Vec::new();
    for id in ids {
        if languages.len() >= MAX_LANGUAGES
            || !pack::valid_id(&id)
            || languages.iter().any(|known| known.id == id)
        {
            continue;
        }
        match find_language(&id) {
            Some(Ok(language)) => languages.push(language),
            Some(Err(error)) => warn!(%error, language = %id, "keyboard language skipped"),
            None => warn!(language = %id, "keyboard language not installed"),
        }
    }
    if languages.is_empty() {
        languages.push(builtin_english());
    }
    languages
}

fn builtin_english() -> Language {
    Language::english(
        decode(larks_text_prediction::ENGLISH_WORDS).expect("the built-in English list decodes"),
    )
}

/// A language's pack, else its bare word list, from the first data
/// directory holding either; English is built in when neither is there.
fn find_language(id: &str) -> Option<Result<Language, String>> {
    for directory in data_directories() {
        let path = directory.join(PACK_DIRECTORY).join(format!("{id}{}", pack::SUFFIX));
        if path.is_file() {
            return Some(
                std::fs::read(&path)
                    .map_err(|error| error.to_string())
                    .and_then(|bytes| Pack::parse_bytes(&bytes).map_err(|error| error.to_string()))
                    .and_then(|pack| {
                        if pack.header.id == id {
                            Ok(Language::from_pack(pack))
                        } else {
                            Err(format!("holds {:?}", pack.header.id))
                        }
                    })
                    .map_err(|error| format!("{}: {error}", path.display())),
            );
        }
        let path = directory
            .join(DICTIONARY_DIRECTORY)
            .join(format!("{id}{DICTIONARY_SUFFIX}"));
        if path.is_file() {
            return Some(read(&path).map(|words| Language::from_words(id, words)));
        }
    }
    (id == ENGLISH).then(|| Ok(builtin_english()))
}

/// Every installed language but English, packs and bare lists, by id.
fn installed_languages() -> Vec<String> {
    let mut found: Vec<String> = Vec::new();
    for directory in data_directories() {
        for (subdirectory, suffix) in [
            (PACK_DIRECTORY, pack::SUFFIX),
            (DICTIONARY_DIRECTORY, DICTIONARY_SUFFIX),
        ] {
            let Ok(entries) = std::fs::read_dir(directory.join(subdirectory)) else {
                continue;
            };
            for entry in entries.filter_map(Result::ok) {
                let Ok(name) = entry.file_name().into_string() else {
                    continue;
                };
                if let Some(id) = name.strip_suffix(suffix)
                    && pack::valid_id(id)
                    && id != ENGLISH
                    && !found.iter().any(|known| known == id)
                {
                    found.push(id.to_owned());
                }
            }
        }
    }
    found.sort();
    found
}

/// English and every installed language, until the keyboard names its own.
fn load() -> Result<Engine, String> {
    let learned_path = data_home().map(|home| home.join(LEARNED_FILE));
    let mut history = History::default();
    if let Some(text) = learned_path
        .as_ref()
        .and_then(|path| std::fs::read_to_string(path).ok())
    {
        history.load_learned(&text);
    }
    history.take_changed();
    // A placeholder until select builds the real lexicon.
    let lexicon = Lexicon::parse("a\t1\n").map_err(|error| error.to_string())?;
    let layout = KeyboardLayout::phone(LAYOUT_WIDTH, LAYOUT_ROW_HEIGHT);
    let mut engine = Engine {
        predictor: Predictor::new(lexicon, layout, Tuning::default()),
        languages: Vec::new(),
        requested: vec!["-".to_owned()],
        fallback: Vec::new(),
        texts: Vec::new(),
        history,
        learned_path,
        saved: Instant::now(),
        unsaved: false,
        last_learned: String::new(),
    };
    engine.select(&[]);
    Ok(engine)
}

/// Written whole or not at all, readable by the user only.
fn write_private(path: &Path, text: &str) -> std::io::Result<()> {
    use std::io::Write;
    use std::os::unix::fs::OpenOptionsExt;
    if let Some(parent) = path.parent() {
        std::fs::create_dir_all(parent)?;
    }
    let partial = path.with_extension("tsv.partial");
    let mut file = std::fs::OpenOptions::new()
        .write(true)
        .create(true)
        .truncate(true)
        .mode(0o600)
        .open(&partial)?;
    file.write_all(text.as_bytes())?;
    file.sync_all()?;
    std::fs::rename(&partial, path)
}

fn data_home() -> Option<PathBuf> {
    std::env::var_os("XDG_DATA_HOME")
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|home| PathBuf::from(home).join(".local/share")))
        .filter(|path| path.is_absolute())
}

fn read(path: &Path) -> Result<String, String> {
    std::fs::read(path)
        .map_err(|error| error.to_string())
        .and_then(|bytes| decode(&bytes).map_err(|error| error.to_string()))
        .map_err(|error| format!("{}: {error}", path.display()))
}

fn data_directories() -> Vec<PathBuf> {
    let home = std::env::var_os("XDG_DATA_HOME")
        .filter(|value| !value.is_empty())
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|home| PathBuf::from(home).join(".local/share")));
    let system = std::env::var("XDG_DATA_DIRS")
        .ok()
        .filter(|value| !value.is_empty())
        .unwrap_or_else(|| "/usr/local/share:/usr/share".to_owned());
    let beside = std::env::current_exe()
        .ok()
        .and_then(|exe| Some(exe.parent()?.parent()?.join("share")));
    home.into_iter()
        .chain(
            system
                .split(':')
                .filter(|path| !path.is_empty())
                .map(PathBuf::from),
        )
        .chain(beside)
        .filter(|path| path.is_absolute())
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn answers_with_the_built_in_english_list() {
        let english = builtin_english();
        let texts = vec![english.words.clone()];
        let history = History::with_seed(&english.next);
        let mut engine = Engine {
            predictor: Predictor::new(
                build_lexicon(&texts, &history).unwrap(),
                KeyboardLayout::phone(LAYOUT_WIDTH, LAYOUT_ROW_HEIGHT),
                Tuning::default(),
            ),
            languages: vec![ENGLISH.to_owned()],
            requested: vec![ENGLISH.to_owned()],
            fallback: english.fallback,
            texts,
            history,
            learned_path: None,
            saved: Instant::now(),
            unsaved: false,
            last_learned: String::new(),
        };
        let request = TextPredictionRequest {
            serial: 3,
            word: "becuase".into(),
            touches: vec![
                Some((0.0, 0.0)),
                None,
                Some((0.1, -0.1)),
                Some((0.0, 0.0)),
                None,
                None,
                None,
            ],
            manual_capital: false,
            previous: String::new(),
            languages: vec![ENGLISH.to_owned()],
        };
        let prediction = answer(&mut engine, request);
        assert_eq!(prediction.serial, 3);
        assert_eq!(prediction.correction.as_deref(), Some("because"));
        assert_eq!(prediction.languages, ["en"]);

        let next = |engine: &mut Engine, previous: &str| {
            answer(
                engine,
                TextPredictionRequest {
                    serial: 4,
                    word: String::new(),
                    touches: Vec::new(),
                    manual_capital: false,
                    previous: previous.into(),
                    languages: vec![ENGLISH.to_owned()],
                },
            )
            .suggestions
        };
        assert_eq!(next(&mut engine, "thank")[0], "you");
        assert_eq!(next(&mut engine, ". Thank")[0], "you");
        // A name typed twice becomes a word, and follows what preceded it.
        next(&mut engine, "hi Zorblax");
        next(&mut engine, "hey Zorblax");
        assert!(engine.predictor.knows("Zorblax"));
        assert_eq!(next(&mut engine, "hey")[0], "Zorblax");
    }
}
