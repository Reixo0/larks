/// Semantic state-change requests understood by Larks's window action bridge.
///
/// This is a shared vocabulary, not a command transport. A shell runtime must
/// route actions to the authoritative controller. No action runs on import.
enum LarksWindowAction {
  minimize,
  maximize,
  fullscreen,
  restore,
  toggleMaximize,
  toggleFullscreen,

  /// Where the window being dragged would go if it were let go now.
  snapPreviewLeft,
  snapPreviewRight,
  snapPreviewMaximize,
  snapPreviewEnd,
}
