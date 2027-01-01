part of 'notification_banner.dart';

class _PresentedNotification {
  _PresentedNotification.visible(this.notification) : visible = true;

  DesktopNotification notification;
  bool visible;
  int? exitSequence;
}

class _NotificationTransition extends StatefulWidget {
  const _NotificationTransition({
    required this.duration,
    required this.notification,
    required this.visible,
    required this.onReplying,
    required this.previewMode,
    required this.interactive,
    required this.onDismiss,
    required this.onDefaultAction,
    required this.onAction,
    super.key,
  });

  final Duration duration;
  final DesktopNotification notification;
  final bool visible;
  final ValueChanged<bool> onReplying;
  final NotificationPreviewMode previewMode;
  final bool interactive;
  final bool Function(int notificationId)? onDismiss;
  final bool Function(int notificationId)? onDefaultAction;
  final bool Function(int notificationId, String actionKey)? onAction;

  @override
  State<_NotificationTransition> createState() =>
      _NotificationTransitionState();
}

class _NotificationTransitionState extends State<_NotificationTransition>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _replying = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
      reverseDuration: widget.duration,
    );
    if (widget.visible) {
      _controller.forward();
    }
  }

  @override
  void didUpdateWidget(covariant _NotificationTransition oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.duration != widget.duration) {
      _controller
        ..duration = widget.duration
        ..reverseDuration = widget.duration;
    }
    if (oldWidget.visible == widget.visible) {
      return;
    }
    if (widget.visible) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  /// CapivaOS's pop-up: it fades in while it comes 60 px from the right.
  @override
  Widget build(BuildContext context) {
    final interactive = widget.interactive && widget.visible;
    final notification = widget.notification;
    final radius = BorderRadius.circular(PixelNotificationMetrics.radius);
    final card = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: ColoredBox(
          color: phoneSchemeOf(context).surfaceContainer,
          child: PixelNotificationCard(
            notification: notification,
            headsUp: true,
            interactive: interactive,
            previewMode: widget.previewMode,
            onOpen: interactive && widget.onDefaultAction != null
                ? () => widget.onDefaultAction!(notification.id)
                : null,
            onAction: interactive && widget.onAction != null
                ? (key) => widget.onAction!(notification.id, key)
                : null,
            onReplyingChanged: (replying) {
              if (_replying == replying) return;
              setState(() => _replying = replying);
              widget.onReplying(replying);
            },
          ),
        ),
      ),
    );
    final moving = AnimatedBuilder(
      animation: _controller,
      builder: (context, child) => Opacity(
        opacity: _controller.value,
        child: Transform.translate(
          offset: Offset(
            60 * (1 - Curves.easeOutCubic.transform(_controller.value)),
            0,
          ),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: RepaintBoundary(
          child: widget.onDismiss == null
              ? card
              : DesktopNotificationSwipeDismiss(
                  enabled: interactive,
                  onDismiss: () => widget.onDismiss!(notification.id),
                  child: card,
                ),
        ),
      ),
    );
    return interactive
        ? ShellInputRegion(
            debugLabel: 'Notification ${notification.id}',
            keyboardPolicy: _replying
                ? ShellKeyboardPolicy.capture
                : ShellKeyboardPolicy.none,
            child: moving,
          )
        : IgnorePointer(child: moving);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
}
