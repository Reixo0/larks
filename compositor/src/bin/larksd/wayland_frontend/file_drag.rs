//! Files an application drags. The shell hears which they are while they are
//! carried, and where they were let go over it: its desktop takes them.

use std::io::Read;
use std::os::fd::OwnedFd;
use std::os::unix::ffi::OsStringExt;
use std::path::PathBuf;
use std::sync::mpsc::{Receiver, TryRecvError, channel};
use std::thread;
use std::time::Duration;

use smithay::input::dnd::Source;
use tracing::{debug, warn};

use crate::wire::ShellAction;

const URI_LIST: &str = "text/uri-list";
const MOST_BYTES: u64 = 256 * 1024;
const MOST_FILES: usize = 100;
/// How long letting go waits for a list that is still being read.
const PATIENCE: Duration = Duration::from_millis(150);

/// What the shell is told.
pub(crate) struct FilesAction {
    pub(crate) action: ShellAction,
    pub(crate) paths: Vec<String>,
    pub(crate) at: (f64, f64),
}

pub(super) struct FileDrag {
    reading: Option<Receiver<Vec<String>>>,
    paths: Vec<String>,
}

impl FileDrag {
    /// Asks `source` for its files, when it has some. Any window it enters
    /// asks the same.
    pub(super) fn begin(source: &impl Source) -> Option<Self> {
        source
            .metadata()?
            .mime_types
            .iter()
            .any(|kind| kind == URI_LIST)
            .then_some(())?;
        let (reader, writer) = match std::io::pipe() {
            Ok(pipe) => pipe,
            Err(error) => {
                warn!(%error, "could not read the dragged files");
                return None;
            }
        };
        source.send(URI_LIST, OwnedFd::from(writer));
        let (sender, reading) = channel();
        thread::Builder::new()
            .name("larks-file-drag".to_owned())
            .spawn(move || {
                let mut list = Vec::new();
                if let Err(error) = reader.take(MOST_BYTES).read_to_end(&mut list) {
                    debug!(%error, "the dragged files were not named");
                }
                let _ = sender.send(paths_of(&list));
            })
            .ok()?;
        Some(Self {
            reading: Some(reading),
            paths: Vec::new(),
        })
    }

    /// The files, once, as soon as they are known.
    pub(super) fn named(&mut self) -> Option<Vec<String>> {
        let read = self.reading.as_ref()?.try_recv();
        self.take(match read {
            Ok(paths) => paths,
            Err(TryRecvError::Empty) => return None,
            Err(TryRecvError::Disconnected) => Vec::new(),
        })
    }

    fn take(&mut self, paths: Vec<String>) -> Option<Vec<String>> {
        self.reading = None;
        self.paths = paths;
        (!self.paths.is_empty()).then(|| self.paths.clone())
    }

    /// They were let go; over the shell when `over_shell`.
    pub(super) fn end(mut self, over_shell: bool, at: (f64, f64)) -> Option<FilesAction> {
        if over_shell && let Some(reading) = self.reading.take() {
            self.paths = reading.recv_timeout(PATIENCE).unwrap_or_default();
        }
        (!self.paths.is_empty()).then(|| FilesAction {
            action: if over_shell {
                ShellAction::FilesDropped
            } else {
                ShellAction::FilesDragEnded
            },
            paths: if over_shell { self.paths } else { Vec::new() },
            at,
        })
    }
}

/// The files of a text/uri-list (RFC 2483) that are on this device.
fn paths_of(list: &[u8]) -> Vec<String> {
    list.split(|byte| matches!(byte, b'\r' | b'\n'))
        .filter_map(|line| {
            let rest = line.strip_prefix(b"file://")?;
            // file:///path, or file://host/path for this host.
            let path = &rest[rest.iter().position(|byte| *byte == b'/')?..];
            let path = PathBuf::from(std::ffi::OsString::from_vec(unescaped(path)));
            path.is_absolute()
                .then(|| path.into_os_string().into_string().ok())?
        })
        .filter(|path| !path.contains('\0'))
        .take(MOST_FILES)
        .collect()
}

fn unescaped(text: &[u8]) -> Vec<u8> {
    let digit = |at: usize| text.get(at).and_then(|byte| char::from(*byte).to_digit(16));
    let mut plain = Vec::with_capacity(text.len());
    let mut at = 0;
    while at < text.len() {
        if text[at] == b'%'
            && let (Some(high), Some(low)) = (digit(at + 1), digit(at + 2))
        {
            plain.push((high * 16 + low) as u8);
            at += 3;
        } else {
            plain.push(text[at]);
            at += 1;
        }
    }
    plain
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_uri_list_names_the_files_on_this_device() {
        assert_eq!(
            paths_of(
                b"# a comment\r\nfile:///home/me/a%20b.png\r\nhttps://example.org/c.png\r\n\
                  file://localhost/tmp/%C3%A9.txt\r\nfile:///100%.txt\r\n"
            ),
            ["/home/me/a b.png", "/tmp/\u{e9}.txt", "/100%.txt"]
        );
        assert!(paths_of(b"").is_empty());
        assert!(paths_of(b"file://nothing").is_empty());
    }

    fn drag(paths: &[&str]) -> (std::sync::mpsc::Sender<Vec<String>>, FileDrag, Vec<String>) {
        let (sender, reading) = channel();
        let drag = FileDrag {
            reading: Some(reading),
            paths: Vec::new(),
        };
        (
            sender,
            drag,
            paths.iter().map(|path| (*path).to_owned()).collect(),
        )
    }

    #[test]
    fn the_shell_hears_of_files_once_and_where_they_land() {
        let (sender, mut drag, paths) = drag(&["/a", "/b"]);
        assert!(drag.named().is_none());
        sender.send(paths.clone()).unwrap();
        assert_eq!(drag.named(), Some(paths.clone()));
        assert!(drag.named().is_none());
        let end = drag.end(true, (3.0, 4.0)).unwrap();
        assert_eq!(end.action, ShellAction::FilesDropped);
        assert_eq!((end.paths, end.at), (paths, (3.0, 4.0)));
    }

    #[test]
    fn files_let_go_over_a_window_are_not_the_shell_s() {
        let (sender, mut drag, paths) = drag(&["/a"]);
        sender.send(paths).unwrap();
        drag.named();
        let end = drag.end(false, (0.0, 0.0)).unwrap();
        assert_eq!(end.action, ShellAction::FilesDragEnded);
        assert!(end.paths.is_empty());
    }

    #[test]
    fn a_drag_the_shell_never_heard_of_ends_quietly() {
        let (sender, drag, _) = drag(&[]);
        drop(sender);
        assert!(drag.end(true, (0.0, 0.0)).is_none());
    }
}
