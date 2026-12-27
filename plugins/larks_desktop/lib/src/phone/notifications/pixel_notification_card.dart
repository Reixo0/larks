part of 'notification_banner.dart';

/// Android 17's notification template sizes, in dp (the shade lays itself
/// out in Android's units; see `PixelShadeViewport`). From AOSP's
/// `notification_2025_template_collapsed_base.xml` and its dimens.
abstract final class PixelNotificationMetrics {
  static const double minHeight = 72;
  static const double margin = 16;

  /// notification_compact_header_height, _icon_circle_size and
  /// _content_margin_start: a compact heads-up's one line.
  static const double compactHeight = 56;
  static const double compactIcon = 24;
  static const double compactContentStart = 52;
  static const double reducedMargin = 12;
  static const double iconCircle = 40;
  static const double contentStart = 72;

  /// Room the top line leaves for the expand pill.
  static const double contentEnd = 60;
  static const double rightIcon = 48;

  /// The right icon's end margin, clear of the expand pill (measured on
  /// EvolutionX: it ends 53 dp from the card's edge), and its corners.
  static const double rightIconEnd = 53;
  static const double rightIconRadius = 8;
  static const double pillWidth = 26;
  static const double pillHeight = 18;
  static const double actionsStart = 56;

  /// The action buttons' height and the space under them (AOSP's list is
  /// 48 dp at least; its buttons measure 40 dp on EvolutionX, 6 dp above
  /// the card's edge).
  static const double actionsHeight = 40;
  static const double actionsBottom = 6;

  /// A call's buttons, measured on Google Phone's pop-up.
  static const double callButtonHeight = 40;
  static const double callButtonsBottom = 13.5;

  /// The expanded template's list: 48 dp, its labels 30 dp above the card's
  /// end (EvolutionX's recording of 2026-11-22).
  static const double expandedActionsHeight = 48;
  static const double expandedActionInset = 14.5;

  /// The expanded template, on the same recording: from the app's line to
  /// the title, on to the text (notification_2025_text_margin_top), and
  /// above a sender's messages.
  static const double titleGap = 6.5;
  static const double textGap = 8;
  static const double messageGap = 16;

  /// A text action's inset: its label starts at 65 dp, as on EvolutionX.
  static const double actionInset = 9;

  /// Corners at the ends of the stack, and between neighbouring cards.
  static const double radius = 28;
  static const double innerRadius = 4;

  /// Between neighbouring cards of the stack.
  static const double divider = 2;

  static const double titleSize = 14;
  static const double textSize = 14;
  static const double infoSize = 12;

  /// Google Sans Flex's axes in Android's notification styles
  /// (TextAppearance.Material.Notification*: variable-body-medium and
  /// -small at 400, variable-title-small-emphasized SemiBold). Android
  /// sets the optical size from the text size, which draws small text
  /// wider and looser than the font's default.
  static List<FontVariation> axes(double size, {double weight = 400}) => [
    FontVariation('wght', weight),
    FontVariation('opsz', size),
  ];
}

/// Content opacity driven by a horizontal swipe (Android's
/// `ExpandableNotificationRow.setContentAlpha`): fades the card's content
/// while keeping its rounded background visible.
class SwipeContentAlpha extends InheritedWidget {
  const SwipeContentAlpha({
    super.key,
    required this.alpha,
    required super.child,
  });

  final double alpha;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SwipeContentAlpha>()?.alpha ??
      1.0;

  @override
  bool updateShouldNotify(SwipeContentAlpha oldWidget) =>
      alpha != oldWidget.alpha;
}

/// Whether the shade's cards below let its blur through
/// (`notifications.translucent`); without one they do.
class NotificationTranslucency extends InheritedWidget {
  const NotificationTranslucency({
    super.key,
    required this.on,
    required super.child,
  });

  final bool on;

  @override
  bool updateShouldNotify(NotificationTranslucency oldWidget) =>
      on != oldWidget.on;
}

/// A shade card's background: surfaceEffect1 over the blur, or, with row
/// transparency off, ActivatableNotificationView's opaque colour.
Color _shadeCardColor(BuildContext context, ColorScheme scheme) =>
    context
            .dependOnInheritedWidgetOfExactType<NotificationTranslucency>()
            ?.on ??
        true
    ? scheme.surfaceEffect1
    : scheme.surfaceContainer;

/// Sets a notification in Android's own face: Google Sans Flex
/// (config_bodyFontFamily on the owner's EvolutionX) at Android's sp sizes,
/// even when another font is chosen for the rest of the phone. Applied once
/// per card tree.
class _AndroidNotificationType extends StatelessWidget {
  const _AndroidNotificationType({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (context.dependOnInheritedWidgetOfExactType<_AndroidTypeScope>() !=
        null) {
      return child;
    }
    return _AndroidTypeScope(
      child: DefaultTextStyle.merge(
        style: const TextStyle(fontFamily: ShellText.clockFontFamily),
        child: child,
      ),
    );
  }
}

class _AndroidTypeScope extends InheritedWidget {
  const _AndroidTypeScope({required super.child});

  @override
  bool updateShouldNotify(_AndroidTypeScope oldWidget) => false;
}

/// One notification, or a folded group, as Android 17 draws it in the
/// shade: the app's icon in a circle, a top line with title, app and age,
/// the text, an expand pill, and when expanded its actions.
class PixelNotificationCard extends StatefulWidget {
  const PixelNotificationCard({
    required this.notification,
    super.key,
    this.previewMode = NotificationPreviewMode.full,
    this.interactive = true,
    this.roundTop = true,
    this.roundBottom = true,
    this.headsUp = false,
    this.compact = false,
    this.opaque = false,
    this.blurred = false,
    this.groupLines = 3,
    this.group,
    this.onExpandGroup,
    this.onOpen,
    this.onAction,
    this.onDismiss,
    this.onControl,
    this.onSnooze,
    this.onReplyingChanged,
    this.embedded = false,
    this.island = false,
    this.systemExpanded = false,
  });

  final DesktopNotification notification;

  /// A row inside an open group's card: no background or corners of its own.
  final bool embedded;

  /// The Dynamic Bar's card (SbnContentView): the expanded template as the
  /// app's RemoteViews give it, with the expand button hidden.
  final bool island;
  final NotificationPreviewMode previewMode;
  final bool interactive;

  /// Full corners at the top or bottom: the card ends the stack there.
  final bool roundTop;
  final bool roundBottom;

  /// Shown over the apps as it arrives (AOSP's
  /// notification_2025_template_heads_up_base.xml): the collapsed template
  /// with its actions always under it, the alerted bell in the top line,
  /// on the opaque surfaceContainer (ActivatableNotificationView's
  /// mOpaqueColor; #151b20 on EvolutionX).
  final bool headsUp;

  /// A heads-up of one line (notification_2025_template_compact_heads_up_
  /// base.xml): the title and header, without the text or actions, until it
  /// is expanded. Calls and critical ones keep their full form.
  final bool compact;

  /// On the opaque surfaceContainer without being a heads-up: the lock
  /// screen's rows (on the emulator #17191f over a bright wallpaper).
  final bool opaque;

  /// Frosted translucent backdrop blur behind the card (lock screen rows
  /// over the wallpaper, matching Android 16 / EvolutionX).
  final bool blurred;

  /// How many of a folded group's notifications show as lines; the lock
  /// screen shows NotificationChildrenContainer's
  /// NUMBER_OF_CHILDREN_WHEN_COLLAPSED (2).
  final int groupLines;

  /// A folded group this card stands for; a tap runs [onExpandGroup].
  final DesktopNotificationGroup? group;
  final VoidCallback? onExpandGroup;

  final VoidCallback? onOpen;
  final ValueChanged<String>? onAction;

  /// With [onControl], a long press opens the notification's settings (its
  /// "guts"): Dismiss runs this.
  final VoidCallback? onDismiss;

  /// Changes one of the sender's settings (see
  /// [DesktopNotification.controls]).
  final ValueChanged<String>? onControl;

  /// Puts the notification off for some minutes; without it the settings
  /// don't offer it.
  final ValueChanged<int>? onSnooze;

  /// Fires when the inline RemoteInput reply box opens or closes.
  final ValueChanged<bool>? onReplyingChanged;

  /// Shown expanded until the user expands or collapses it themselves:
  /// RowAppearanceCoordinator expands the shade's first notification
  /// (config_autoExpandFirstNotification), not in the silent section.
  final bool systemExpanded;

  @override
  State<PixelNotificationCard> createState() => _PixelNotificationCardState();
}

class _PixelNotificationCardState extends State<PixelNotificationCard>
    with SingleTickerProviderStateMixin {
  /// The user's own choice, which wins over [PixelNotificationCard.island]
  /// and [PixelNotificationCard.systemExpanded] once made.
  bool? _userExpanded;
  bool get _expanded =>
      _userExpanded ??
      (widget.island ||
          (widget.systemExpanded && !(widget.group?.stacked ?? false)));
  set _expanded(bool value) => _userExpanded = value;
  bool _pressed = false;

  /// The settings are coming or going: the card's height follows.
  bool _sizing = false;

  /// Showing the settings in place of the notification.
  bool _guts = false;
  DesktopNotificationReply? _replying;
  Offset? _gutsOrigin;
  Size? _gutsRevealSize;
  late final AnimationController _gutsController = AnimationController(
    vsync: this,
    duration: androidDuration(360),
  )..addStatusListener(_onGutsStatus);
  late final Animation<double> _gutsReveal = CurvedAnimation(
    parent: _gutsController,
    curve: const Cubic(0, 0, 0.2, 1),
    reverseCurve: const Cubic(0.4, 0, 1, 1).flipped,
  );

  void _onGutsStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed ||
        status == AnimationStatus.completed) {
      if (mounted) setState(() {});
    }
  }

  void _openGuts(Offset origin) {
    // ExpandableNotificationRowController: the LONG_PRESS token.
    Haptic.click.play();
    _press(false);
    setState(() {
      _sizing = true;
      _guts = true;
      _gutsOrigin = origin;
      _gutsRevealSize = null;
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _gutsController.value = 1;
    } else {
      _gutsController.forward(from: 0);
    }
  }

  void _closeGuts() {
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) {
      _gutsRevealSize = box.size;
    }
    setState(() {
      _sizing = true;
      _guts = false;
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _gutsController.value = 0;
    } else {
      _gutsController.reverse();
    }
  }

  @override
  void dispose() {
    _gutsController
      ..removeStatusListener(_onGutsStatus)
      ..dispose();
    super.dispose();
  }

  void _toggle() => setState(() {
    _sizing = false;
    _expanded = !_expanded;
  });

  void _press(bool pressed) {
    if (pressed != _pressed) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final l10n = context.l10n;
    final notification = widget.notification;
    final group = widget.group?.stacked ?? false ? widget.group : null;
    final full = widget.previewMode == NotificationPreviewMode.full;
    final appName = notificationAppName(notification, l10n);
    final title = !full
        ? appName
        : group != null
        ? appName
        : notification.summary.isEmpty
        ? l10n.notificationGeneric
        : notification.summary;
    // Skip empty-text messages (such as image-only messages until the bridge
    // forwards per-message media), which would otherwise render as blank lines.
    final messages = <DesktopNotificationMessage>[
      for (final message in notification.messages)
        if (message.text.trim().isNotEmpty) message,
    ];
    // A conversation shows its last message under the sender or its name,
    // and expanded all of them (named only when another person wrote them).
    final conversation = full && group == null && messages.isNotEmpty;
    final collapsedText = !full
        ? l10n.notificationNew
        : conversation
        ? [
            for (final message in messages)
              message.sender.isEmpty || message.sender == title
                  ? message.text
                  : l10n.notificationMessage(message.sender, message.text),
          ].join('\n')
        : plainNotificationBody(
            notification.text.isNotEmpty
                ? notification.text
                : notification.body,
          );
    final expandedText = !full
        ? l10n.notificationNew
        : conversation
        ? collapsedText
        : plainNotificationBody(
            notification.bigText.isNotEmpty
                ? notification.bigText
                : notification.body,
          );
    final inboxLines = full && !conversation && group == null
        ? notification.lines
        : const <String>[];
    final expandedTitle =
        full && group == null && notification.titleBig.isNotEmpty
        ? notification.titleBig
        : title;
    final headerSub = notification.summaryText.isNotEmpty
        ? notification.summaryText
        : notification.subText;
    final actions = <DesktopNotificationAction>[
      if (full && group == null)
        for (final action in notification.actions)
          if (action.key != 'default') action,
    ];
    final replies = full && group == null
        ? notification.replies
        : const <DesktopNotificationReply>[];
    final opens =
        widget.interactive &&
        full &&
        group == null &&
        widget.onOpen != null &&
        notification.opensApp;
    final image =
        full &&
        group == null &&
        (notification.largeIcon != null ||
            (notification.picturePath.isNotEmpty &&
                notification.pictureCollapsed) ||
            (notification.appPackage.isEmpty &&
                (notification.imageData != null ||
                    notification.imagePath.isNotEmpty)));

    // Android's icons (NotificationGroupingUtil, the 2025 templates): a
    // standalone notification keeps the app icon on the left and shows its
    // large icon on the right; a row in an open group drops the app icon and
    // shows the large icon on the left. Conversations keep their avatar.
    // A call shows who it is with there too (CallLayout, which shares the
    // conversation's icon).
    final groupChild = widget.embedded && !widget.island;
    final callFace = notification.call && full && group == null;
    final rightPicture =
        image && !conversation && !callFace && !groupChild && !widget.island;
    final leftPicture = image && !rightPicture;

    final colorizedFill =
        !widget.embedded &&
            full &&
            group == null &&
            notification.colorized &&
            notification.color != 0
        ? Color(notification.color | 0xFF000000)
        : null;
    final fgColor = colorizedFill != null
        ? (colorizedFill.computeLuminance() < 0.45
              ? const Color(0xFFFFFFFF)
              : const Color(0xFF000000))
        : scheme.onSurface;
    final progressTint = notification.color != 0
        ? Color(notification.color | 0xFF000000)
        : null;

    final age = pixelNotificationAge(context, notification);
    // The Dynamic Bar applies the app's RemoteViews outside a notification
    // row: the template's own sizes, every line in the primary text colour
    // (measured on the owner's EvolutionX: 14/16/16 sp, #e0e6ee).
    final island = widget.island;
    final info = TextStyle(
      // Android's notification text is all Colors.mTextColor (onSurface)
      // unless colourised.
      color: fgColor,
      fontSize: island ? 14 : PixelNotificationMetrics.infoSize,
      fontVariations: PixelNotificationMetrics.axes(
        island ? 14 : PixelNotificationMetrics.infoSize,
      ),
      height: 1.35,
    );
    final strong = TextStyle(
      color: fgColor,
      fontSize: island ? 16 : PixelNotificationMetrics.titleSize,
      fontWeight: FontWeight.w600,
      fontVariations: PixelNotificationMetrics.axes(
        island ? 16 : PixelNotificationMetrics.titleSize,
        weight: 600,
      ),
      height: 1.3,
    );
    final plain = TextStyle(
      color: fgColor,
      fontSize: island ? 16 : PixelNotificationMetrics.textSize,
      fontVariations: PixelNotificationMetrics.axes(
        island ? 16 : PixelNotificationMetrics.textSize,
      ),
      height: 1.43,
    );

    // One of the two layouts. Everything it draws is a MorphPart: pulled or
    // tapped, what both show moves from one to the other.
    Widget layout({required bool expanded}) {
      // Every notification expands on Android: the expanded template
      // (notification_2025_template_expanded_base.xml) adds a header with
      // the app and age above the title and the full text. Collapsed, the
      // title is in the top line.
      final headed = expanded && full && group == null;
      final oneLine =
          widget.compact &&
          widget.headsUp &&
          !expanded &&
          group == null &&
          _replying == null &&
          !notification.call &&
          notification.urgency != DesktopNotificationUrgency.critical;
      final showActions =
          widget.interactive &&
          (widget.onAction != null || replies.isNotEmpty) &&
          (actions.isNotEmpty || replies.isNotEmpty) &&
          (expanded ||
              (widget.headsUp && !oneLine) ||
              notification.incomingCall);
      final shownTitle = expanded ? expandedTitle : title;
      final shownText = expanded ? expandedText : collapsedText;
      final showBigPicture =
          expanded &&
          full &&
          group == null &&
          notification.picturePath.isNotEmpty;
      // Text beside the right icon stops 16 dp before it.
      final beside = rightPicture && !showBigPicture && !oneLine
          ? PixelNotificationMetrics.rightIconEnd +
                PixelNotificationMetrics.rightIcon
          : 0.0;
      final titlePart = MorphPart(
        id: 'title',
        same: shownTitle,
        child: Text(
          shownTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: strong,
        ),
      );
      final topLine = Row(
        children: <Widget>[
          Flexible(
            child: headed
                ? MorphPart(
                    id: 'app',
                    // header_text, then the summary/sub text when the app gives one.
                    child: Text(
                      headerSub.isEmpty ? appName : '$appName • $headerSub',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: info,
                    ),
                  )
                : titlePart,
          ),
          // Collapsed, the header text (the account, a download's time
          // left) follows the title, both shortened to share the line.
          if (!headed && headerSub.isNotEmpty)
            Flexible(
              child: MorphPart(
                id: 'subText',
                child: Text(
                  ' • $headerSub',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: info,
                ),
              ),
            ),
          if (notification.showWhen)
            MorphPart(
              id: 'age',
              same: age,
              child: Text(' • $age', style: info),
            ),
          // alerted_icon: notification_2025_badge_size 14, margin 4.
          if (widget.headsUp && !headed && !callFace)
            MorphPart(
              id: 'alerted',
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: 4),
                child: Icon(
                  Icons.notifications_active,
                  size: 14,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      );
      final expandedConversation = conversation && expanded;
      final body = <Widget>[
        if (headed) ...[
          const SizedBox(height: PixelNotificationMetrics.titleGap),
          Padding(
            padding: EdgeInsetsDirectional.only(end: beside),
            child: titlePart,
          ),
        ],
        if (group != null)
          for (final record in group.members.take(widget.groupLines))
            _PixelGroupLine(
              notification: record.notification,
              full: full,
              // The card's content column is already indented.
              indented: false,
            )
        else if (expandedConversation || oneLine)
          const SizedBox.shrink()
        else if (conversation)
          _lastMessage(messages.last, title, strong, plain)
        else if (expanded && inboxLines.isNotEmpty) ...[
          if (headed) const SizedBox(height: PixelNotificationMetrics.textGap),
          for (final line in inboxLines.take(7))
            Padding(
              padding: EdgeInsetsDirectional.only(end: beside, bottom: 2),
              child: Text(
                plainNotificationBody(line),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: plain,
              ),
            ),
        ] else if (shownText.isNotEmpty) ...[
          if (headed) const SizedBox(height: PixelNotificationMetrics.textGap),
          MorphPart(
            id: 'text',
            same: shownText,
            // Expanded, the big text flows around the right icon
            // (ImageFloatingTextView): its first line beside it (two
            // without a title), the rest the full width.
            child: expanded && beside > 0
                ? _FloatingText(
                    text: shownText,
                    style: plain,
                    maxLines: 9,
                    indent: beside,
                    indentLines: shownTitle.isEmpty ? 2 : 1,
                  )
                : Padding(
                    padding: EdgeInsetsDirectional.only(end: beside),
                    child: Text(
                      shownText,
                      maxLines: expanded ? 9 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: plain,
                    ),
                  ),
          ),
        ],
        if (expanded && full && notification.replyHistory.isNotEmpty) ...[
          const SizedBox(height: 6),
          for (final sent in notification.replyHistory.take(3))
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                sent,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: plain.copyWith(color: fgColor.withValues(alpha: 0.78)),
              ),
            ),
        ],
        if (showBigPicture && !expandedConversation) ...[
          const SizedBox(height: 10),
          NotificationBigPicture(picturePath: notification.picturePath),
        ],
        if (full &&
            !oneLine &&
            (notification.hasProgress || notification.progressIndeterminate))
          MorphPart(
            id: 'progress',
            kind: MorphKind.similar,
            child: Padding(
              padding: island
                  ? const EdgeInsets.only(top: 14, bottom: 5)
                  : const EdgeInsets.only(top: 8),
              child: _PixelProgress(
                value: notification.progress,
                indeterminate: notification.progressIndeterminate,
                tintColor: colorizedFill != null ? fgColor : progressTint,
                trackColor: colorizedFill != null
                    ? fgColor.withValues(alpha: 0.3)
                    : null,
                island: island,
              ),
            ),
          ),
      ];
      const contentEndMargin = PixelNotificationMetrics.margin;
      final content = Padding(
        // The action list follows the text directly (AOSP
        // notification_2025_template_expanded_base.xml).
        padding: EdgeInsetsDirectional.only(
          start: oneLine
              ? PixelNotificationMetrics.compactContentStart
              : PixelNotificationMetrics.contentStart,
          top: oneLine ? 0 : PixelNotificationMetrics.reducedMargin + 4,
          bottom: (oneLine || showActions || expandedConversation)
              ? 0
              : PixelNotificationMetrics.reducedMargin + 4,
          end: contentEndMargin,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: EdgeInsetsDirectional.only(
                end: math.max(
                  beside,
                  PixelNotificationMetrics.contentEnd - contentEndMargin,
                ),
              ),
              child: oneLine
                  ? SizedBox(
                      height: PixelNotificationMetrics.compactHeight,
                      child: topLine,
                    )
                  : topLine,
            ),
            ...body,
          ],
        ),
      );
      return ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: oneLine
              ? PixelNotificationMetrics.compactHeight
              : PixelNotificationMetrics.minHeight,
        ),
        child: Stack(
          children: <Widget>[
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (callFace && showActions && !expanded)
                  // Its buttons start under the icon's row.
                  ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: PixelNotificationMetrics.minHeight,
                    ),
                    child: content,
                  )
                else
                  content,
                if (expandedConversation)
                  Padding(
                    // AOSP MessagingLinearLayout.maybeRemoveTopPadding: keep
                    // the 16 dp top padding only when the first group shows
                    // its sender name; when hidden because it matches the
                    // header title, bring the messages directly under it.
                    padding: EdgeInsetsDirectional.only(
                      top:
                          _named(
                            messages.length > 7
                                ? messages[messages.length - 7]
                                : messages.first,
                            title,
                          )
                          ? PixelNotificationMetrics.messageGap
                          : 0,
                      bottom: showActions
                          ? 0
                          : PixelNotificationMetrics.reducedMargin + 4,
                      end: PixelNotificationMetrics.margin,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _expandedMessages(
                        messages,
                        title,
                        notification.groupConversation,
                        strong,
                        plain,
                        scheme,
                      ),
                    ),
                  ),
                if (showBigPicture && expandedConversation)
                  Padding(
                    padding: EdgeInsetsDirectional.only(
                      start: PixelNotificationMetrics.contentStart,
                      end: PixelNotificationMetrics.margin,
                      top: 6,
                      bottom: showActions ? 4 : 12,
                    ),
                    child: NotificationBigPicture(
                      picturePath: notification.picturePath,
                    ),
                  ),
                if (showActions && _replying != null)
                  _InlineReplyBox(
                    notificationId: notification.id,
                    reply: _replying!,
                    onClose: () {
                      setState(() => _replying = null);
                      widget.onReplyingChanged?.call(false);
                    },
                  )
                else if (showActions)
                  MorphPart(
                    id: 'actions',
                    kind: MorphKind.still,
                    child: _PixelActions(
                      actions: actions,
                      replies: replies,
                      onAction: widget.onAction ?? (_) {},
                      onReply: (reply) {
                        setState(() => _replying = reply);
                        widget.onReplyingChanged?.call(true);
                      },
                      textColor: colorizedFill != null ? fgColor : null,
                      expanded: expanded,
                    ),
                  ),
              ],
            ),
            PositionedDirectional(
              start: PixelNotificationMetrics.margin,
              top: PixelNotificationMetrics.margin,
              // A picture (a sender's avatar, say) takes the app
              // icon's place: Android shows one icon, never two.
              child: MorphPart(
                id: 'icon',
                same: 'icon',
                kind: MorphKind.picture,
                child: SizedBox.square(
                  dimension: oneLine
                      ? PixelNotificationMetrics.compactIcon
                      : PixelNotificationMetrics.iconCircle,
                  child: FittedBox(
                    child: _PixelAppIcon(
                      notification: notification,
                      picture: leftPicture,
                      conversation: conversation,
                      caller: callFace,
                      badge: conversation || callFace,
                      smallOnAccent: island,
                    ),
                  ),
                ),
              ),
            ),
            if (rightPicture && !showBigPicture && !oneLine)
              PositionedDirectional(
                end: PixelNotificationMetrics.rightIconEnd,
                top: PixelNotificationMetrics.reducedMargin,
                child: MorphPart(
                  id: 'rightIcon',
                  same: 'rightIcon',
                  kind: MorphKind.picture,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(
                      PixelNotificationMetrics.rightIconRadius,
                    ),
                    child: NotificationArtwork(
                      notification: notification,
                      size: PixelNotificationMetrics.rightIcon,
                    ),
                  ),
                ),
              ),
            if (!widget.island)
              PositionedDirectional(
                end: 0,
                // The pill and its touch padding, centred on the one line.
                top: oneLine
                    ? (PixelNotificationMetrics.compactHeight -
                                  PixelNotificationMetrics.pillHeight) /
                              2 -
                          PixelNotificationMetrics.margin
                    : 0,
                child: MorphPart(
                  id: 'expander',
                  kind: conversation ? MorphKind.similar : MorphKind.normal,
                  child: _PixelExpandPill(
                    expanded: expanded,
                    count: group?.members.length,
                    conversation: conversation,
                    onTap: !widget.interactive
                        ? null
                        : group != null
                        ? widget.onExpandGroup
                        : _toggle,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    final shellTheme = ShellTheme.of(context);
    final blurEnabled =
        !widget.embedded &&
        widget.blurred &&
        shellTheme.backdropBlurEnabled &&
        shellTheme.backdropBlurSigma > 0;
    // Android 17 with row transparency paints surfaceEffect1 over the
    // shade's blur: on EvolutionX #8a111417, the surfaceContainerLow tone at
    // 54 % (`cmd overlay lookup android android:color/
    // system_surface_effect_1_dark`).
    var background =
        colorizedFill ??
        (widget.embedded
            ? const Color(0x00000000)
            : widget.headsUp ||
                  widget.opaque ||
                  (widget.blurred && !blurEnabled)
            ? scheme.surfaceContainer
            : blurEnabled
            ? scheme.surfaceContainerHigh.withValues(alpha: 0.42)
            : _shadeCardColor(context, scheme));
    if (_pressed) {
      background = Color.alphaBlend(
        scheme.onSurface.withValues(alpha: 0.08),
        background,
      );
    }
    const big = Radius.circular(PixelNotificationMetrics.radius);
    const small = Radius.circular(PixelNotificationMetrics.innerRadius);
    final radius = widget.embedded
        ? BorderRadius.zero
        : BorderRadius.vertical(
            top: widget.roundTop ? big : small,
            bottom: widget.roundBottom ? big : small,
          );
    final canGuts =
        widget.interactive &&
        full &&
        (widget.onControl != null || widget.onDismiss != null);
    final VoidCallback? onTap = !widget.interactive || _guts
        ? null
        : group != null
        ? widget.onExpandGroup
        : opens
        ? widget.onOpen
        : widget.island
        ? null
        : _toggle;

    // Android's ExpandHelper: pulling a collapsed notification down grows
    // it with the finger into its expanded layout (actions and all). Only a
    // downward pull is taken; the list still scrolls up from the card. A
    // heads-up's pull goes to the shade instead (NotificationPanelView-
    // Controller lets HeadsUpTouchHelper intercept before the list).
    final pullable =
        widget.interactive &&
        !widget.headsUp &&
        group == null &&
        full &&
        !_expanded &&
        !_guts;
    final contentAlpha = SwipeContentAlpha.of(context);
    Widget inner = AnimatedSize(
      // Opening and closing move the height themselves.
      duration: _sizing ? androidDuration(360) : Duration.zero,
      curve: Curves.fastOutSlowIn,
      alignment: Alignment.topCenter,
      child: _buildGutsTransition(
        notification: notification,
        appName: appName,
        pullable: pullable,
        layout: layout,
      ),
    );
    // Always there, so that the content keeps its state as a swipe starts.
    inner = Opacity(opacity: contentAlpha.clamp(0.0, 1.0), child: inner);
    Widget card = AnimatedContainer(
      duration: androidDuration(120),
      decoration: BoxDecoration(color: background, borderRadius: radius),
      child: inner,
    );
    if (blurEnabled) {
      final sigma = shellTheme.backdropBlurSigma;
      card = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: TileMode.clamp,
          ),
          child: card,
        ),
      );
    }
    return _AndroidNotificationType(
      child: Semantics(
        container: true,
        expanded: _expanded,
        label: collapsedText.isEmpty
            ? l10n.notificationSemantics(appName, title)
            : l10n.notificationSemanticsWithBody(appName, title, collapsedText),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: onTap == null ? null : (_) => _press(true),
          onTapUp: (_) => _press(false),
          onTapCancel: () => _press(false),
          onTap: onTap,
          onLongPressStart: canGuts && !_guts
              ? (details) => _openGuts(details.localPosition)
              : null,
          child: LaunchSource(
            color: background,
            radius: radius,
            // The row grows around its content (ExpandableNotificationRow's
            // launch): it keeps its size.
            scales: false,
            child: card,
          ),
        ),
      ),
    );
  }

  Widget _buildGutsTransition({
    required DesktopNotification notification,
    required String appName,
    required bool pullable,
    required Widget Function({required bool expanded}) layout,
  }) {
    final showGuts = _guts || !_gutsController.isDismissed;
    final gutsFull = _guts && _gutsController.isCompleted;
    Widget buildContent() => NotificationPullExpand(
      enabled: pullable,
      open: _expanded,
      // A lone notification in the shade (the lock screen's cards are not
      // interactive).
      pullKey: widget.interactive && !widget.embedded && widget.group == null
          ? lockPullKey(notification)
          : null,
      onStart: () {
        _press(false);
        setState(() => _sizing = false);
      },
      onOpen: (open) => setState(() => _expanded = open),
      builder: (context, motion) => NotificationMorph(
        motion: motion,
        collapsed: motion.showsCollapsed ? layout(expanded: false) : null,
        expanded: motion.showsExpanded ? layout(expanded: true) : null,
      ),
    );
    if (!showGuts) return buildContent();

    final guts = _PixelGuts(
      notification: notification,
      appName: appName,
      onDismiss: widget.onDismiss,
      onControl: widget.onControl,
      onSnooze: widget.onSnooze,
      onClose: _closeGuts,
    );
    if (gutsFull) return guts;

    Widget clippedContent(Widget child) => ClipPath(
      clipper: _GutsRevealClipper(
        progress: _gutsReveal,
        origin: _gutsOrigin,
        revealSize: _gutsRevealSize,
        invert: true,
      ),
      child: child,
    );
    final gutsLayer = ClipPath(
      clipper: _GutsRevealClipper(
        progress: _gutsReveal,
        origin: _gutsOrigin,
        revealSize: _gutsRevealSize,
        invert: false,
      ),
      child: guts,
    );
    if (_guts) {
      return Stack(
        alignment: Alignment.topCenter,
        children: <Widget>[
          Positioned.fill(
            child: IgnorePointer(
              child: clippedContent(
                Align(alignment: Alignment.topCenter, child: buildContent()),
              ),
            ),
          ),
          gutsLayer,
        ],
      );
    }
    return Stack(
      alignment: Alignment.topCenter,
      clipBehavior: Clip.hardEdge,
      children: <Widget>[
        clippedContent(buildContent()),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: IgnorePointer(child: gutsLayer),
        ),
      ],
    );
  }

  /// Collapsed, a conversation's last message, after its sender.
  Widget _lastMessage(
    DesktopNotificationMessage message,
    String title,
    TextStyle strong,
    TextStyle plain,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: <Widget>[
        if (_named(message, title))
          MorphPart(
            id: 'sender0',
            kind: MorphKind.similar,
            linear: true,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 4),
              child: Text(
                '${message.sender}:',
                maxLines: 1,
                style: strong.copyWith(height: plain.height),
              ),
            ),
          ),
        Flexible(
          child: MorphPart(
            id: 'message0',
            same: message.text,
            linear: true,
            child: Text(
              message.text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: plain,
            ),
          ),
        ),
      ],
    );
  }

  static bool _named(DesktopNotificationMessage message, String title) =>
      message.sender.isNotEmpty && message.sender != title;

  /// Expanded, a conversation's messages grouped by consecutive sender,
  /// matching Android 17's `notification_2025_messaging_group.xml`: each
  /// sender group has a 72 dp start column holding their 40 dp circular
  /// avatar (in group conversations or when another person speaks) and a
  /// vertical stack of sender name + messages spaced by 2 dp.
  List<Widget> _expandedMessages(
    List<DesktopNotificationMessage> messages,
    String title,
    bool groupConversation,
    TextStyle strong,
    TextStyle plain,
    ColorScheme scheme,
  ) {
    final shown = messages.length > 7
        ? messages.sublist(messages.length - 7)
        : messages;
    // Partition into consecutive runs by sender.
    final groups = <List<int>>[];
    for (var i = 0; i < shown.length; i++) {
      if (groups.isEmpty || shown[groups.last.last].sender != shown[i].sender) {
        groups.add(<int>[i]);
      } else {
        groups.last.add(i);
      }
    }
    final rows = <Widget>[];
    for (var g = 0; g < groups.length; g++) {
      if (g > 0) {
        // notification_2025_messaging_spacing = 14 dp.
        rows.add(const SizedBox(height: 14));
      }
      final indices = groups[g];
      final firstIdx = indices.first;
      final firstMessage = shown[firstIdx];
      final firstFromLast = shown.length - 1 - firstIdx;
      final isLastGroup = g == groups.length - 1;
      final named = _named(firstMessage, title);
      final showAvatar = groupConversation || named;
      final groupItems = <Widget>[];
      if (named) {
        groupItems.add(
          MorphPart(
            id: isLastGroup ? 'sender0' : 'sender$firstFromLast',
            kind: isLastGroup ? MorphKind.similar : MorphKind.normal,
            linear: true,
            group: isLastGroup ? null : firstIdx + 1,
            child: Text(
              firstMessage.sender,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: strong.copyWith(height: plain.height),
            ),
          ),
        );
      }
      for (var k = 0; k < indices.length; k++) {
        final idx = indices[k];
        final message = shown[idx];
        final fromLast = shown.length - 1 - idx;
        if (k > 0 || named) {
          groupItems.add(const SizedBox(height: 2));
        }
        groupItems.add(
          MorphPart(
            id: 'message$fromLast',
            same: message.text,
            linear: true,
            group: fromLast == 0 ? null : idx + 1,
            child: Text(
              message.text,
              maxLines: 8,
              overflow: TextOverflow.ellipsis,
              style: plain,
            ),
          ),
        );
      }
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: PixelNotificationMetrics.contentStart,
              child: showAvatar
                  ? Align(
                      alignment: Alignment.topCenter,
                      child: MorphPart(
                        id: 'avatar$g',
                        group: isLastGroup ? null : firstIdx + 1,
                        child: _SenderAvatarCircle(
                          image: firstMessage.senderIcon,
                          size: PixelNotificationMetrics.iconCircle,
                          scheme: scheme,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: groupItems,
              ),
            ),
          ],
        ),
      );
    }
    return rows;
  }
}

/// A notification's age as Android writes it: now, 5m, 2h, 3d.
String pixelNotificationAge(
  BuildContext context,
  DesktopNotification notification,
) {
  final l10n = context.l10n;
  final time = DateTime.fromMillisecondsSinceEpoch(notification.timeMs);
  final age = DateTime.now().difference(time);
  if (notification.timeMs <= 0 || age.inMinutes < 1) {
    return l10n.notificationTimeNow;
  }
  if (age.inHours < 1) return l10n.notificationTimeMinutes(age.inMinutes);
  if (age.inDays < 1) return l10n.notificationTimeHours(age.inHours);
  return l10n.notificationTimeDays(age.inDays);
}

/// The app's icon in Android's 40 dp circle.
class _PixelAppIcon extends StatelessWidget {
  const _PixelAppIcon({
    required this.notification,
    this.picture = false,
    this.conversation = false,
    this.caller = false,
    this.badge = false,
    this.smallOnAccent = false,
  });

  final DesktopNotification notification;

  /// The template's own icon: the small icon on the accent circle.
  final bool smallOnAccent;

  /// Show the notification's own picture, filling the circle.
  final bool picture;

  /// MessagingStyle conversation (may render face pile or sender avatar when
  /// [picture] is false).
  final bool conversation;

  /// A call: without a [picture], the caller's first letter on the colour
  /// the notification gives, or a silhouette for a bare number.
  final bool caller;

  /// With [picture] or conversation avatar, the app's icon in a small badge
  /// at its corner, as on Android's conversations.
  final bool badge;

  Widget _withAppBadge(Widget base, ColorScheme scheme) {
    if (!badge) return base;
    return SizedBox.square(
      dimension: PixelNotificationMetrics.iconCircle,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          base,
          PositionedDirectional(
            start: 22,
            top: 22,
            child: Container(
              width: 20,
              height: 20,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                shape: BoxShape.circle,
              ),
              child: ClipOval(
                child: NotificationAppIcon(notification: notification),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    if (picture) {
      final avatar = ClipOval(
        child: NotificationArtwork(
          notification: notification,
          size: PixelNotificationMetrics.iconCircle,
        ),
      );
      return _withAppBadge(avatar, scheme);
    }
    if (conversation) {
      // Find the two most recent distinct senders (Android ConversationLayout
      // bindFacePile walks groups from last to first).
      DesktopNotificationMessage? bottomSender;
      DesktopNotificationMessage? topSender;
      for (var i = notification.messages.length - 1; i >= 0; i--) {
        final msg = notification.messages[i];
        if (bottomSender == null) {
          bottomSender = msg;
        } else if (msg.sender != bottomSender.sender) {
          topSender = msg;
          break;
        }
      }
      if (notification.groupConversation) {
        return _withAppBadge(
          _ConversationFacePile(
            bottomIcon: bottomSender?.senderIcon,
            topIcon: topSender?.senderIcon,
            scheme: scheme,
          ),
          scheme,
        );
      }
      if (bottomSender?.senderIcon != null) {
        final avatar = _SenderAvatarCircle(
          image: bottomSender!.senderIcon,
          size: PixelNotificationMetrics.iconCircle,
          scheme: scheme,
        );
        return _withAppBadge(avatar, scheme);
      }
    }
    if (caller) {
      final letter = callerLetter(notification.summary);
      if (letter == null || notification.color == 0) {
        return _withAppBadge(
          _SenderAvatarCircle(
            image: null,
            size: PixelNotificationMetrics.iconCircle,
            scheme: scheme,
          ),
          scheme,
        );
      }
      final fill = Color(notification.color | 0xFF000000);
      return _withAppBadge(
        Container(
          width: PixelNotificationMetrics.iconCircle,
          height: PixelNotificationMetrics.iconCircle,
          decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Text(
            letter,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: fill.computeLuminance() < 0.3
                  ? const Color(0xFFF5F8F9)
                  : Color.lerp(fill, const Color(0xFF000000), 0.75),
              fontSize: 22,
              height: 1,
            ),
          ),
        ),
        scheme,
      );
    }
    if (smallOnAccent && notification.smallIcon != null) {
      return Container(
        width: PixelNotificationMetrics.iconCircle,
        height: PixelNotificationMetrics.iconCircle,
        decoration: BoxDecoration(
          color: scheme.primary,
          shape: BoxShape.circle,
        ),
        padding: const EdgeInsets.all(8),
        child: NotificationSmallIcon(
          image: notification.smallIcon!,
          color: scheme.onPrimary,
        ),
      );
    }
    if (notification.desktopEntry.startsWith('larksdroid-')) {
      // An Android app: its launcher icon fills the circle, cropped round
      // (NotificationRowIconView's circular crop of the app icon).
      return SizedBox.square(
        dimension: PixelNotificationMetrics.iconCircle,
        child: ClipOval(child: NotificationAppIcon(notification: notification)),
      );
    }
    return Container(
      width: PixelNotificationMetrics.iconCircle,
      height: PixelNotificationMetrics.iconCircle,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        shape: BoxShape.circle,
      ),
      padding: const EdgeInsets.all(7),
      child: NotificationAppIcon(notification: notification),
    );
  }
}

/// The letter of a caller's avatar; none for a number.
String? callerLetter(String name) {
  final first = name.trim().characters.firstOrNull;
  if (first == null || first.toLowerCase() == first.toUpperCase()) return null;
  return first.toUpperCase();
}

/// Circular sender avatar, falling back to Android's `messaging_user`
/// silhouette when the sender has no icon.
class _SenderAvatarCircle extends StatelessWidget {
  const _SenderAvatarCircle({
    required this.image,
    required this.size,
    required this.scheme,
  });

  final DesktopNotificationImageData? image;
  final double size;
  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Icon(
        Icons.person,
        size: size * 0.64,
        color: scheme.onSurfaceVariant,
      ),
    );
    if (image == null) return fallback;
    return SizedBox.square(
      dimension: size,
      child: ClipOval(
        child: NotificationRawImage(image: image!, placeholder: fallback),
      ),
    );
  }
}

/// Android 17's `notification_2025_conversation_face_pile_layout.xml`:
/// 40×40 dp box with two 24 dp circular participant avatars (previous sender
/// or `messaging_user` at top-end, latest sender at bottom-start with a
/// subtle protection halo separating the two circles).
class _ConversationFacePile extends StatelessWidget {
  const _ConversationFacePile({
    required this.bottomIcon,
    required this.topIcon,
    required this.scheme,
  });

  final DesktopNotificationImageData? bottomIcon;
  final DesktopNotificationImageData? topIcon;
  final ColorScheme scheme;

  static const double _avatarSize = 24;
  static const double _protection = 2;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: PixelNotificationMetrics.iconCircle,
      child: Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          PositionedDirectional(
            end: 0,
            top: 0,
            child: _SenderAvatarCircle(
              image: topIcon,
              size: _avatarSize,
              scheme: scheme,
            ),
          ),
          PositionedDirectional(
            start: -_protection,
            bottom: -_protection,
            child: Container(
              width: _avatarSize + _protection * 2,
              height: _avatarSize + _protection * 2,
              decoration: BoxDecoration(
                color: scheme.surfaceContainer,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: _SenderAvatarCircle(
                image: bottomIcon,
                size: _avatarSize,
                scheme: scheme,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Android's expand pill at the card's top end: a chevron, with the count
/// on a folded group.
class _PixelExpandPill extends StatelessWidget {
  const _PixelExpandPill({
    required this.expanded,
    required this.onTap,
    this.count,
    this.conversation = false,
  });

  final bool expanded;
  final int? count;
  final VoidCallback? onTap;

  /// A conversation's pill with a count is tertiary (NotificationExpandButton
  /// highlighted colours).
  final bool conversation;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final count = this.count;
    // NotificationExpandButton: surface_effect_3 over the card's
    // surfaceContainerHigh, flattened opaque; its content onSurface over that.
    final highlighted = conversation && count != null;
    final fill = highlighted
        ? scheme.tertiaryFixedDim
        : Color.alphaBlend(scheme.surfaceEffect3, scheme.surfaceContainerHigh);
    final content = highlighted
        ? scheme.onTertiaryFixed
        : Color.alphaBlend(scheme.onSurface, fill);
    return Semantics(
      button: onTap != null,
      expanded: expanded,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          // The pill's touch target is its padding, as Android's.
          padding: const EdgeInsets.all(PixelNotificationMetrics.margin),
          child: Container(
            constraints: const BoxConstraints(
              minWidth: PixelNotificationMetrics.pillWidth,
              minHeight: PixelNotificationMetrics.pillHeight,
            ),
            padding: EdgeInsetsDirectional.only(
              start: 5,
              end: count != null ? 3 : 5,
              top: 1,
              bottom: 1,
            ),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(
                PixelNotificationMetrics.pillHeight / 2,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                if (count != null) ...[
                  Text(
                    count > 99 ? '99+' : '$count',
                    style: TextStyle(
                      color: content,
                      fontSize: 11,
                      height: 16 / 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 2),
                ],
                CustomPaint(
                  size: const Size.square(16),
                  painter: _ExpandChevronPainter(color: content, up: expanded),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Android's ic_expand_more (sharp, viewport 960), flipped for collapse.
class _ExpandChevronPainter extends CustomPainter {
  const _ExpandChevronPainter({required this.color, required this.up});

  final Color color;
  final bool up;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 960;
    canvas.save();
    if (up) {
      canvas.translate(0, size.height);
      canvas.scale(1, -1);
    }
    canvas.scale(k, k);
    final path = Path()
      ..moveTo(480, 616)
      ..lineTo(240, 376)
      ..lineTo(296, 320)
      ..lineTo(480, 504)
      ..lineTo(664, 320)
      ..lineTo(720, 376)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ExpandChevronPainter old) =>
      old.color != color || old.up != up;
}

/// A member of a folded group: its title and text on one line
/// (notification_2025_hybrid.xml).
class _PixelGroupLine extends StatelessWidget {
  const _PixelGroupLine({
    required this.notification,
    required this.full,
    this.indented = true,
  });

  final DesktopNotification notification;
  final bool full;

  /// Starts at the content's start (72 dp) on its own.
  final bool indented;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final l10n = context.l10n;
    final title = !full
        ? l10n.notificationNew
        : notification.summary.isEmpty
        ? l10n.notificationGeneric
        : notification.summary;
    // Skip empty-text messages (such as image-only messages until the bridge
    // forwards per-message media), which would otherwise render as blank lines.
    final messages = <DesktopNotificationMessage>[
      for (final message in notification.messages)
        if (message.text.trim().isNotEmpty) message,
    ];
    final text = !full
        ? ''
        : messages.isNotEmpty
        ? messages.last.text
        : plainNotificationBody(notification.body);
    return Padding(
      padding: indented
          ? const EdgeInsetsDirectional.only(
              start: PixelNotificationMetrics.contentStart,
              end: PixelNotificationMetrics.margin,
            )
          : EdgeInsets.zero,
      child: Row(
        children: <Widget>[
          Flexible(
            // The title keeps its width as far as it goes.
            flex: text.isEmpty ? 1 : 0,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 220),
              child: MorphPart(
                id: 'title',
                same: title,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: PixelNotificationMetrics.titleSize,
                    fontWeight: FontWeight.w600,
                    fontVariations: PixelNotificationMetrics.axes(
                      PixelNotificationMetrics.titleSize,
                      weight: 600,
                    ),
                    height: 1.3,
                  ),
                ),
              ),
            ),
          ),
          if (text.isNotEmpty) ...[
            // notification_2025_hybrid.xml: the title's paddingEnd.
            const SizedBox(width: 4),
            Expanded(
              child: MorphPart(
                id: 'text',
                child: Text(
                  text.split('\n').first,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: PixelNotificationMetrics.textSize,
                    fontVariations: PixelNotificationMetrics.axes(
                      PixelNotificationMetrics.textSize,
                    ),
                    height: 1.3,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The expanded notification's actions: Android's row of text buttons,
/// CallStyle answer/decline pills, and RemoteInput reply triggers.
class _PixelActions extends StatelessWidget {
  const _PixelActions({
    required this.actions,
    this.replies = const <DesktopNotificationReply>[],
    required this.onAction,
    this.onReply,
    this.textColor,
    this.expanded = false,
  });

  final List<DesktopNotificationAction> actions;
  final List<DesktopNotificationReply> replies;
  final ValueChanged<String> onAction;
  final ValueChanged<DesktopNotificationReply>? onReply;
  final Color? textColor;

  /// In the expanded template, whose labels start with the text.
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final height = expanded
        ? PixelNotificationMetrics.expandedActionsHeight
        : PixelNotificationMetrics.actionsHeight;
    final inset = expanded
        ? PixelNotificationMetrics.expandedActionInset
        : PixelNotificationMetrics.actionInset;
    final total = replies.length + actions.length;
    if (actions.any(_CallButton.styles)) {
      // CallStyle: its buttons share the card's width.
      return Padding(
        padding: const EdgeInsetsDirectional.only(
          start: PixelNotificationMetrics.margin,
          end: PixelNotificationMetrics.margin,
          bottom: PixelNotificationMetrics.callButtonsBottom,
        ),
        child: Row(
          children: <Widget>[
            for (final (index, action) in actions.indexed) ...[
              if (index > 0) const SizedBox(width: 8),
              Expanded(
                child: _CallButton(
                  action: action,
                  onTap: () => onAction(action.key),
                ),
              ),
            ],
          ],
        ),
      );
    }
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: expanded
            ? PixelNotificationMetrics.contentStart - inset
            : PixelNotificationMetrics.actionsStart,
        end: PixelNotificationMetrics.margin,
        bottom: PixelNotificationMetrics.actionsBottom,
      ),
      child: SizedBox(
        height: height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: total,
          // Labels about 26 dp apart (29 expanded), as on EvolutionX.
          separatorBuilder: (_, _) => SizedBox(width: expanded ? 6 : 8),
          itemBuilder: (context, index) {
            if (index < replies.length) {
              final reply = replies[index];
              return Center(
                child: Semantics(
                  button: true,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onReply == null ? null : () => onReply!(reply),
                    child: Container(
                      height: height,
                      padding: EdgeInsets.symmetric(horizontal: inset),
                      alignment: Alignment.center,
                      child: Text(
                        reply.label.isEmpty ? 'Reply' : reply.label,
                        maxLines: 1,
                        style: TextStyle(
                          color: textColor ?? scheme.primary,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          fontVariations: PixelNotificationMetrics.axes(
                            14,
                            weight: 600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }
            final action = actions[index - replies.length];
            return Center(
              child: Semantics(
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => onAction(action.key),
                  // Android's actions are coloured text, without a fill.
                  child: Container(
                    height: height,
                    padding: EdgeInsets.symmetric(horizontal: inset),
                    alignment: Alignment.center,
                    child: Text(
                      action.label,
                      maxLines: 1,
                      // Android sets actions in the title's face
                      // (title-small-emphasized: SemiBold).
                      style: TextStyle(
                        color: textColor ?? scheme.primary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        fontVariations: PixelNotificationMetrics.axes(
                          14,
                          weight: 600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// One of a call's buttons: Decline, Answer or Hang up on their colours, any
/// other on the card's own.
class _CallButton extends StatelessWidget {
  const _CallButton({required this.action, required this.onTap});

  final DesktopNotificationAction action;
  final VoidCallback onTap;

  static bool styles(DesktopNotificationAction action) =>
      _answers(action) || _ends(action);

  static bool _answers(DesktopNotificationAction action) =>
      action.role == 'answer';

  static bool _ends(DesktopNotificationAction action) =>
      action.role == 'decline' || action.role == 'hang_up';

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final dark = scheme.brightness == Brightness.dark;
    final answers = _answers(action);
    final ends = _ends(action);
    final fill = answers
        ? (dark ? const Color(0xFF5DBA80) : const Color(0xFF1D873B))
        : ends
        ? (dark ? const Color(0xFFE66A5E) : const Color(0xFFD93025))
        : scheme.secondaryContainer;
    final ink = answers || ends
        ? (dark ? const Color(0xFF2E3036) : const Color(0xFFFFFFFF))
        : scheme.onSecondaryContainer;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: PixelNotificationMetrics.callButtonHeight,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(
              PixelNotificationMetrics.callButtonHeight / 2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (answers || ends) ...[
                Icon(
                  answers ? Icons.call_outlined : Icons.call_end_outlined,
                  size: 20,
                  color: ink,
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  action.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: ink,
                    fontSize: 14,
                    fontVariations: PixelNotificationMetrics.axes(14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Inline RemoteInput reply field (Android's RemoteInputView): optional quick
/// choice chips, text field, and send button.
class _InlineReplyBox extends ConsumerStatefulWidget {
  const _InlineReplyBox({
    required this.notificationId,
    required this.reply,
    required this.onClose,
  });

  final int notificationId;
  final DesktopNotificationReply reply;
  final VoidCallback onClose;

  @override
  ConsumerState<_InlineReplyBox> createState() => _InlineReplyBoxState();
}

class _InlineReplyBoxState extends ConsumerState<_InlineReplyBox> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  late final ReferenceShellController _shell;

  @override
  void initState() {
    super.initState();
    _shell = ref.read(referenceShellProvider.notifier);
    if (widget.reply.freeForm) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _shell.holdKeyboardForShellEditor(true);
        _focusNode.requestFocus();
        // Wait a frame for the shade's bottom keyboard inset to lay out,
        // then scroll the reply field above the keyboard.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          Scrollable.ensureVisible(
            context,
            alignment: 0.85,
            duration: androidDuration(200),
            curve: Curves.fastOutSlowIn,
          );
        });
      });
    }
  }

  @override
  void dispose() {
    if (widget.reply.freeForm) {
      Future<void>.microtask(() {
        _shell.holdKeyboardForShellEditor(false);
        _shell.closeEdgePanel();
      });
    }
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _send(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    ref
        .read(larksBridgeProvider)
        .replyToNotification(widget.notificationId, trimmed);
    widget.onClose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return ShellInputRegion(
      debugLabel: 'notification-inline-reply-${widget.notificationId}',
      keyboardPolicy: ShellKeyboardPolicy.capture,
      child: TextFieldTapRegion(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (widget.reply.choices.isNotEmpty) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: <Widget>[
                      for (final choice in widget.reply.choices)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 8),
                          child: GestureDetector(
                            onTap: () => _send(choice),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Text(
                                choice,
                                style: TextStyle(
                                  color: scheme.onSecondaryContainer,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (widget.reply.freeForm)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Stack(
                          alignment: AlignmentDirectional.centerStart,
                          children: <Widget>[
                            ValueListenableBuilder<TextEditingValue>(
                              valueListenable: _controller,
                              builder: (_, value, _) => value.text.isEmpty
                                  ? Text(
                                      widget.reply.placeholder.isEmpty
                                          ? 'Reply'
                                          : widget.reply.placeholder,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: scheme.onSurfaceVariant,
                                        fontSize: 14,
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                            EditableText(
                              controller: _controller,
                              focusNode: _focusNode,
                              onTapOutside: (_) {},
                              textInputAction: TextInputAction.send,
                              style: TextStyle(
                                color: scheme.onSurface,
                                fontSize: 14,
                              ),
                              cursorColor: scheme.primary,
                              backgroundCursorColor: scheme.surfaceContainer,
                              selectionColor: scheme.primary.withValues(
                                alpha: 0.35,
                              ),
                              onSubmitted: _send,
                            ),
                          ],
                        ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _send(_controller.text),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          child: Icon(
                            Icons.send,
                            size: 18,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onClose,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          child: Icon(
                            Icons.close,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PixelProgress extends StatefulWidget {
  const _PixelProgress({
    required this.value,
    this.indeterminate = false,
    this.tintColor,
    this.trackColor,
    this.island = false,
  });

  final int value;
  final bool indeterminate;
  final Color? tintColor;
  final Color? trackColor;

  /// In the Dynamic Bar (the template outside a notification row).
  final bool island;

  @override
  State<_PixelProgress> createState() => _PixelProgressState();
}

class _PixelProgressState extends State<_PixelProgress>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void initState() {
    super.initState();
    _syncController();
  }

  @override
  void didUpdateWidget(covariant _PixelProgress oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.indeterminate != widget.indeterminate) {
      _syncController();
    }
  }

  void _syncController() {
    if (widget.indeterminate) {
      _controller ??= AnimationController(
        vsync: this,
        duration: androidDuration(1400),
      )..repeat();
    } else {
      _controller?.dispose();
      _controller = null;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final fill = widget.tintColor ?? scheme.primary;
    final track = widget.trackColor ?? scheme.onSurface.withValues(alpha: 0.3);
    // notification_material_progress: a 4 dp bar centred in a 15 dp row,
    // square ends (progress_bar_corner_material 0), the track the text
    // colour at 30 %, the bar primary (or notification.color).
    final Widget bar;
    if (widget.indeterminate && _controller != null) {
      bar = SizedBox(
        height: 4,
        child: ClipRect(
          child: AnimatedBuilder(
            animation: _controller!,
            builder: (context, _) {
              final t = _controller!.value;
              return LayoutBuilder(
                builder: (context, constraints) {
                  final w = constraints.maxWidth;
                  final seg = w * 0.35;
                  final left = (w + seg) * t - seg;
                  return Stack(
                    fit: StackFit.expand,
                    children: <Widget>[
                      ColoredBox(color: track),
                      Positioned(
                        left: left,
                        top: 0,
                        bottom: 0,
                        width: seg,
                        child: ColoredBox(color: fill),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      );
    } else {
      bar = SizedBox(
        height: 4,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            ColoredBox(color: track),
            FractionallySizedBox(
              alignment: AlignmentDirectional.centerStart,
              widthFactor: (widget.value / 100).clamp(0.0, 1.0),
              child: ColoredBox(color: fill),
            ),
          ],
        ),
      );
    }
    return widget.island
        ? bar
        : SizedBox(height: 15, child: Center(child: bar));
  }
}

/// A notification's settings on a long press, in its card (AOSP's
/// notification_2025_info.xml): the app and channel with the settings gear,
/// Default or Silent, then Dismiss, Turn off and Done. The choice applies
/// on Done, as Android's does.
class _PixelGuts extends StatefulWidget {
  const _PixelGuts({
    required this.notification,
    required this.appName,
    required this.onClose,
    this.onDismiss,
    this.onControl,
    this.onSnooze,
  });

  final DesktopNotification notification;
  final String appName;
  final VoidCallback onClose;
  final VoidCallback? onDismiss;
  final ValueChanged<String>? onControl;
  final ValueChanged<int>? onSnooze;

  @override
  State<_PixelGuts> createState() => _PixelGutsState();
}

class _PixelGutsState extends State<_PixelGuts> {
  static const _alerting = 'x-larks-alerting';
  static const _silent = 'x-larks-silent';
  static const _turnOff = 'x-larks-turn-off';
  static const _settings = 'x-larks-settings';

  late bool _quiet = _wasQuiet;

  /// Listing how long to put the notification off, in place of the choice.
  bool _snoozing = false;

  /// config_notification_snooze_times.
  static const _snoozeMinutes = <int>[15, 30, 60, 120];

  bool get _wasQuiet =>
      widget.notification.urgency == DesktopNotificationUrgency.low;

  bool _takes(String control) =>
      widget.onControl != null &&
      widget.notification.controls.contains(control);

  void _control(String control) => widget.onControl?.call(control);

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final l10n = context.l10n;
    final notification = widget.notification;
    final configurable = _takes(_alerting) && _takes(_silent);
    final channel = notification.channel;
    const margin = PixelNotificationMetrics.margin;
    final strong = TextStyle(
      color: scheme.onSurface,
      fontSize: 14,
      fontWeight: FontWeight.w600,
      height: 20 / 14,
    );
    final plain = TextStyle(
      color: scheme.onSurface,
      fontSize: 14,
      height: 20 / 14,
    );
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: margin),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // header: pkg_icon, names, app_settings.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  top: margin,
                  end: margin,
                ),
                child: _PixelAppIcon(notification: notification),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: margin),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: PixelNotificationMetrics.iconCircle,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          channel.isEmpty ? widget.appName : channel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: strong,
                        ),
                        if (channel.isNotEmpty)
                          Text(
                            widget.appName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: plain,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (widget.onSnooze != null && notification.clearable)
                Semantics(
                  button: true,
                  label: l10n.notificationSnooze,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _snoozing = !_snoozing),
                    child: Padding(
                      padding: const EdgeInsets.all(margin),
                      child: Icon(
                        Icons.snooze,
                        size: 24,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                ),
              if (_takes(_settings))
                Semantics(
                  button: true,
                  label: l10n.notificationGutsSettings,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () {
                      _control(_settings);
                      widget.onClose();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(margin),
                      child: Icon(
                        Icons.settings_outlined,
                        size: 24,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                )
              else
                const SizedBox(width: margin),
            ],
          ),
          const SizedBox(height: margin),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: margin),
            child: _snoozing
                ? _snoozeTimes(context, strong)
                : configurable
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      _GutsChoice(
                        icon: Icons.notifications_active_outlined,
                        label: l10n.notificationGutsDefault,
                        summary: l10n.notificationGutsDefaultSummary,
                        selected: !_quiet,
                        onTap: () => setState(() => _quiet = false),
                      ),
                      // notification_importance_button_separation.
                      const SizedBox(height: 8),
                      _GutsChoice(
                        icon: Icons.notifications_off_outlined,
                        label: l10n.notificationGutsSilent,
                        summary: l10n.notificationGutsSilentSummary,
                        selected: _quiet,
                        onTap: () => setState(() => _quiet = true),
                      ),
                    ],
                  )
                : Text(l10n.notificationGutsNotConfigurable, style: plain),
          ),
          // bottom_buttons: notification_2025_guts_button_size high.
          Padding(
            padding: const EdgeInsetsDirectional.only(
              top: 12,
              end: margin,
              bottom: 6,
            ),
            child: SizedBox(
              height: 56,
              child: Row(
                children: <Widget>[
                  if (widget.onDismiss != null && notification.clearable) ...[
                    _GutsButton(
                      label: l10n.notificationGutsDismiss,
                      onTap: () {
                        widget.onClose();
                        widget.onDismiss!();
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (_takes(_turnOff))
                    _GutsButton(
                      label: l10n.notificationGutsTurnOff,
                      onTap: () {
                        _control(_turnOff);
                        widget.onClose();
                      },
                    ),
                  const Spacer(),
                  _GutsButton(
                    label: l10n.notificationGutsDone,
                    filled: true,
                    onTap: () {
                      if (configurable && _quiet != _wasQuiet) {
                        _control(_quiet ? _silent : _alerting);
                      }
                      widget.onClose();
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The times to choose from (NotificationSnooze's options), two a row; a
  /// tap puts the notification off.
  Widget _snoozeTimes(BuildContext context, TextStyle strong) {
    final l10n = context.l10n;
    Widget time(int minutes) => Expanded(
      child: _GutsButton(
        label: minutes < 60
            ? l10n.notificationSnoozeMinutes(minutes)
            : l10n.notificationSnoozeHours(minutes ~/ 60),
        onTap: () => widget.onSnooze?.call(minutes),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(l10n.notificationSnoozeFor, style: strong),
        for (var i = 0; i < _snoozeMinutes.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: <Widget>[
                time(_snoozeMinutes[i]),
                const SizedBox(width: 8),
                time(_snoozeMinutes[i + 1]),
              ],
            ),
          ),
      ],
    );
  }
}

/// Default or Silent (notification_2025_guts_priority_button_bg): chosen,
/// secondaryContainer with a 1 dp outline at 28 dp corners and its summary
/// under the label; otherwise clear with a 1 dp outlineVariant at 16 dp.
class _GutsChoice extends StatelessWidget {
  const _GutsChoice({
    required this.icon,
    required this.label,
    required this.summary,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String summary;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: androidDuration(200),
          curve: Curves.fastOutSlowIn,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? scheme.secondaryContainer
                : scheme.secondaryContainer.withValues(alpha: 0),
            border: Border.all(
              color: selected ? scheme.outline : scheme.outlineVariant,
            ),
            borderRadius: BorderRadius.circular(selected ? 28 : 16),
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, size: 24, color: scheme.onSurface),
              const SizedBox(width: PixelNotificationMetrics.margin),
              Expanded(
                child: AnimatedSize(
                  duration: androidDuration(200),
                  curve: Curves.fastOutSlowIn,
                  alignment: Alignment.topCenter,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        label,
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 20 / 14,
                        ),
                      ),
                      if (selected)
                        Text(
                          summary,
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontSize: 14,
                            height: 20 / 14,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Widget.Dialog.Button: a pill, filled with primary, or outlined
/// (BorderButton).
class _GutsButton extends StatelessWidget {
  const _GutsButton({
    required this.label,
    required this.onTap,
    this.filled = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: filled ? scheme.primary : null,
            border: filled ? null : Border.all(color: scheme.outline),
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: filled ? scheme.onPrimary : scheme.onSurface,
              fontSize: 14,
              fontWeight: FontWeight.w500,
              height: 20 / 14,
            ),
          ),
        ),
      ),
    );
  }
}

/// A group as Android 17 draws it (NotificationChildrenContainer): one card,
/// the app's header row (its icon, the app line and the count pill) over its
/// notifications. Folded, the first two are one line each; open, every one is
/// a row of its own ([row], a [PixelNotificationCard] with `embedded`).
///
/// A pull grows it with the finger and a tap on the header plays the same
/// change: the lines turn into their rows, the header's line goes to the
/// middle of its row and the other notifications follow. Sizes measured on
/// EvolutionX.
class PixelNotificationGroupCard extends StatefulWidget {
  const PixelNotificationGroupCard({
    required this.group,
    required this.row,
    required this.open,
    required this.onOpen,
    this.onDismissMember,
    this.interactive = true,
    this.roundTop = true,
    this.roundBottom = true,
    super.key,
  });

  final DesktopNotificationGroup group;
  final Widget Function(DesktopNotificationRecord record) row;
  final bool open;

  /// It was opened or folded: by a pull, the header or a tap when folded.
  final ValueChanged<bool> onOpen;
  final bool Function(DesktopNotificationRecord record)? onDismissMember;
  final bool interactive;
  final bool roundTop;
  final bool roundBottom;

  /// AOSP's NUMBER_OF_CHILDREN_WHEN_COLLAPSED and _WHEN_CHILDREN_EXPANDED.
  static const int folded = 2;
  static const int most = 8;

  @override
  State<PixelNotificationGroupCard> createState() =>
      _PixelNotificationGroupCardState();
}

class _PixelNotificationGroupCardState extends State<PixelNotificationGroupCard>
    with TickerProviderStateMixin {
  late final MagneticNotificationSwipeManager _childMagnetic =
      MagneticNotificationSwipeManager(this);

  /// Its open rows, with those that still close their place.
  final _members = LeavingRows<DesktopNotificationRecord>(
    keyOf: (record) => record.notification.id,
    idsOf: (record) => [record.notification.id],
  );
  bool _settling = false;

  void _settleArrivals() {
    if (_settling) return;
    _settling = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _settling = false;
      _members.settleArrivals();
    });
  }

  @override
  void dispose() {
    _childMagnetic.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = phoneSchemeOf(context);
    final l10n = context.l10n;
    final notification = widget.group.newest.notification;
    final appName = notificationAppName(notification, l10n);
    final age = pixelNotificationAge(context, notification);
    final subText = widget.group.summary?.notification.subText ?? '';
    const big = Radius.circular(PixelNotificationMetrics.radius);
    const small = Radius.circular(PixelNotificationMetrics.innerRadius);
    final outerAlpha = SwipeContentAlpha.of(context);
    final info = TextStyle(
      color: scheme.onSurface,
      fontSize: PixelNotificationMetrics.infoSize,
      fontVariations: PixelNotificationMetrics.axes(
        PixelNotificationMetrics.infoSize,
      ),
      height: 1.35,
    );
    return _AndroidNotificationType(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.interactive && !widget.open
            ? () => widget.onOpen(true)
            : null,
        child: NotificationPullExpand(
          enabled: widget.interactive,
          open: widget.open,
          pullKey: widget.interactive ? widget.group.key : null,
          onOpen: (value) {
            if (value != widget.open) widget.onOpen(value);
          },
          builder: (context, motion) {
            final toggle = widget.interactive
                ? () => widget.onOpen(!motion.open)
                : null;
            final live = widget.group.members
                .take(
                  motion.showsExpanded
                      ? PixelNotificationGroupCard.most
                      : PixelNotificationGroupCard.folded,
                )
                .toList();
            final openAtRest = motion.open && !motion.active;
            final members = _members.update(
              live,
              animate: openAtRest && !MediaQuery.disableAnimationsOf(context),
            );
            _settleArrivals();
            _childMagnetic.syncRows(<(Object, int)>[
              ('header', 0),
              for (final record in members) (record.notification.id, 0),
            ]);
            _childMagnetic.registerRow(0, 0, clearable: false);
            for (var i = 0; i < members.length; i++) {
              _childMagnetic.registerRow(
                i + 1,
                0,
                clearable:
                    widget.interactive && members[i].notification.clearable,
              );
            }

            Widget headerItem(Widget child) {
              final faded = Opacity(
                opacity: outerAlpha.clamp(0.0, 1.0),
                child: child,
              );
              if (!openAtRest) return faded;
              return AnimatedBuilder(
                animation: _childMagnetic,
                child: faded,
                builder: (context, child) => Transform.translate(
                  offset: Offset(_childMagnetic.translationOf(0), 0),
                  child: child,
                ),
              );
            }

            Widget body = _PixelGroupBody(
              motion: motion,
              children: <Widget>[
                AnimatedBuilder(
                  animation: _childMagnetic,
                  child: Semantics(
                    button: toggle != null,
                    expanded: motion.open,
                    label: l10n.notificationGroupHeader(
                      appName,
                      widget.group.members.length,
                    ),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: toggle,
                      child: const SizedBox.expand(),
                    ),
                  ),
                  builder: (context, child) {
                    if (!openAtRest) return child!;
                    final topR = widget.roundTop
                        ? PixelNotificationMetrics.radius
                        : PixelNotificationMetrics.innerRadius;
                    final bottomR = _childMagnetic.bottomRadiusFor(0, 0);
                    return Transform.translate(
                      offset: Offset(_childMagnetic.translationOf(0), 0),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: _shadeCardColor(context, scheme),
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(topR),
                            bottom: Radius.circular(bottomR),
                          ),
                        ),
                        child: child,
                      ),
                    );
                  },
                ),
                headerItem(
                  IgnorePointer(
                    child: _PixelAppIcon(notification: notification),
                  ),
                ),
                headerItem(
                  IgnorePointer(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            // The summary's header: app name, then its sub
                            // text (Gmail's account), as Android shows it.
                            subText.isEmpty ? appName : '$appName • $subText',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: info,
                          ),
                        ),
                        Text(' • $age', style: info),
                      ],
                    ),
                  ),
                ),
                headerItem(
                  _PixelExpandPill(
                    expanded: motion.open,
                    count: widget.group.members.length,
                    onTap: toggle,
                  ),
                ),
                for (final (index, record) in members.indexed)
                  NotificationMorph(
                    key: ValueKey<Object>(record.notification.id),
                    fromLine: true,
                    collapsed:
                        index < PixelNotificationGroupCard.folded &&
                            motion.showsCollapsed
                        ? _PixelGroupLine(
                            notification: record.notification,
                            full: true,
                          )
                        : null,
                    expanded: motion.showsExpanded
                        ? MagneticSwipeRow(
                            manager: _childMagnetic,
                            index: index + 1,
                            section: 0,
                            clearable:
                                widget.interactive &&
                                record.notification.clearable,
                            onDismiss: () =>
                                widget.onDismissMember?.call(record) ?? false,
                            leaving: _members.isLeaving(record),
                            arriving: _members.isArriving(record),
                            onGone: () {
                              if (mounted &&
                                  _members.drop(record.notification.id)) {
                                setState(() {});
                              }
                            },
                            child: AnimatedBuilder(
                              animation: _childMagnetic,
                              child: widget.row(record),
                              builder: (context, child) {
                                if (!openAtRest) return child!;
                                final baseBottom = index == members.length - 1
                                    ? (widget.roundBottom
                                          ? PixelNotificationMetrics.radius
                                          : PixelNotificationMetrics
                                                .innerRadius)
                                    : 0.0;
                                final topR = _childMagnetic.topRadiusFor(
                                  index + 1,
                                  0,
                                );
                                final bottomR = _childMagnetic.bottomRadiusFor(
                                  index + 1,
                                  baseBottom,
                                );
                                final br = BorderRadius.vertical(
                                  top: Radius.circular(topR),
                                  bottom: Radius.circular(bottomR),
                                );
                                return DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: _shadeCardColor(context, scheme),
                                    borderRadius: br,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: br,
                                    child: child,
                                  ),
                                );
                              },
                            ),
                          )
                        : null,
                  ),
              ],
            );
            // Open, the header and the rows fade by themselves.
            body = Opacity(
              opacity: openAtRest ? 1 : outerAlpha.clamp(0.0, 1.0),
              child: body,
            );
            return DecoratedBox(
              decoration: BoxDecoration(
                color: openAtRest
                    ? const Color(0x00000000)
                    : _shadeCardColor(context, scheme),
                borderRadius: BorderRadius.vertical(
                  top: widget.roundTop ? big : small,
                  bottom: widget.roundBottom ? big : small,
                ),
              ),
              child: body,
            );
          },
        ),
      ),
    );
  }
}

/// Lays out a [PixelNotificationGroupCard]: its header's touch area, icon,
/// line and pill, then its notifications.
class _PixelGroupBody extends MultiChildRenderObjectWidget {
  const _PixelGroupBody({required this.motion, required super.children});

  final NotificationExpandMotion motion;

  @override
  _RenderPixelGroup createRenderObject(BuildContext context) =>
      _RenderPixelGroup(motion, Directionality.of(context));

  @override
  void updateRenderObject(BuildContext context, _RenderPixelGroup group) {
    group
      ..motion = motion
      ..direction = Directionality.of(context);
  }
}

class _PixelGroupParentData extends ContainerBoxParentData<RenderBox> {
  double shown = 0;
  double alpha = 1;
  final clip = LayerHandle<ClipRectLayer>();
  final opacity = LayerHandle<OpacityLayer>();
}

class _RenderPixelGroup extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _PixelGroupParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _PixelGroupParentData> {
  _RenderPixelGroup(this._motion, this._direction);

  NotificationExpandMotion _motion;
  set motion(NotificationExpandMotion value) {
    if (identical(value, _motion)) return;
    if (attached) _motion.removeListener(markNeedsLayout);
    _motion = value;
    if (attached) _motion.addListener(markNeedsLayout);
    markNeedsLayout();
  }

  TextDirection _direction;
  set direction(TextDirection value) {
    if (value == _direction) return;
    _direction = value;
    markNeedsLayout();
  }

  /// Folded, the first line's top (getContentMarginTop: 16 + 10 + 12), the
  /// space between lines (notification_children_padding) and under the last
  /// (notification_children_collapsed_bottom_padding).
  static const double _linesTop = 38;
  static const double _linesGap = 8;
  static const double _linesBottom = 16;

  /// Open: the header's height and the hairline over each row.
  static const double _header = 72;
  static const double _divider = 0.5;

  /// The header's line and pill: their centres folded and open.
  static const double _lineFolded = 24.3;
  static const double _pillFolded = 25;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PixelGroupParentData) {
      child.parentData = _PixelGroupParentData();
    }
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _motion.addListener(markNeedsLayout);
  }

  @override
  void detach() {
    _motion.removeListener(markNeedsLayout);
    super.detach();
  }

  @override
  void dispose() {
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = child.parentData! as _PixelGroupParentData;
      data.clip.layer = null;
      data.opacity.layer = null;
    }
    super.dispose();
  }

  void _put(RenderBox child, Offset offset) =>
      (child.parentData! as _PixelGroupParentData).offset =
          _direction == TextDirection.rtl
          ? Offset(size.width - offset.dx - child.size.width, offset.dy)
          : offset;

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final touch = firstChild!;
    final icon = childAfter(touch)!;
    final line = childAfter(icon)!;
    final pill = childAfter(line)!;
    touch.layout(
      BoxConstraints.tightFor(width: width, height: _header),
      parentUsesSize: true,
    );
    icon.layout(const BoxConstraints(), parentUsesSize: true);
    pill.layout(const BoxConstraints(), parentUsesSize: true);
    line.layout(
      BoxConstraints(
        maxWidth: math.max(
          0,
          width -
              PixelNotificationMetrics.contentStart -
              PixelNotificationMetrics.contentEnd,
        ),
      ),
      parentUsesSize: true,
    );
    final rows = <RenderNotificationMorph>[];
    for (
      var child = childAfter(pill);
      child != null;
      child = childAfter(child)
    ) {
      child.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
      rows.add(child as RenderNotificationMorph);
    }

    const folded = PixelNotificationGroupCard.folded;
    final lines = math.min(folded, rows.length);
    var foldedHeight = _linesTop;
    var openHeight = _header;
    var rowsOfLines = 0.0;
    for (var i = 0; i < rows.length; i++) {
      if (i < lines) {
        foldedHeight += rows[i].collapsedHeight + (i > 0 ? _linesGap : 0);
        rowsOfLines += rows[i].expandedHeight;
      }
      openHeight += rows[i].expandedHeight + _divider;
    }
    foldedHeight = math.max(_header, foldedHeight + _linesBottom);

    final moving = _motion.active;
    final byHand = _motion.byHand;
    var progress = _motion.open ? 1.0 : 0.0;
    var height = _motion.open ? openHeight : foldedHeight;
    if (moving) {
      _motion
        ..range = math.max(0, openHeight - foldedHeight)
        ..collapsedExtent = foldedHeight;
      height = foldedHeight + _motion.grown;
      if (byHand) {
        // getGroupExpandFraction: 1 once the lines are full rows.
        final lined = _header + _divider + rowsOfLines;
        progress = lined <= foldedHeight
            ? 1
            : ((height - foldedHeight) / (lined - foldedHeight)).clamp(
                0.0,
                1.0,
              );
      } else {
        progress = _motion.progress;
      }
    }
    size = constraints.constrain(Size(width, height));

    _put(touch, Offset.zero);
    _put(
      icon,
      const Offset(
        PixelNotificationMetrics.margin,
        PixelNotificationMetrics.margin,
      ),
    );
    _put(
      line,
      Offset(
        PixelNotificationMetrics.contentStart,
        lerpDouble(_lineFolded, _header / 2, progress)! - line.size.height / 2,
      ),
    );
    _put(
      pill,
      Offset(
        width - pill.size.width,
        lerpDouble(_pillFolded, _header / 2, progress)! - pill.size.height / 2,
      ),
    );

    // Where each row is while folded, open, and on the way.
    var foldedY = _linesTop;
    var openY = _header + _divider;
    var pulledY = _linesTop;
    for (var i = 0; i < rows.length; i++) {
      final row = rows[i];
      final data = row.parentData! as _PixelGroupParentData;
      final isLine = i < lines;
      final full = row.expandedHeight;
      double y;
      double shown;
      var alpha = 1.0;
      if (!moving) {
        y = _motion.open ? openY : foldedY;
        shown = row.size.height;
      } else if (byHand) {
        pulledY += i == 0
            ? (_header - _linesTop + _divider) * progress
            : lerpDouble(_linesGap, _divider, progress)!;
        shown = isLine
            ? lerpDouble(row.collapsedHeight, full, progress)!
            : full;
        y = pulledY;
        // The rest show by how much of them the card has reached.
        if (!isLine) {
          alpha = progress < 1 || full <= 0
              ? 0
              : ((height - y) / full).clamp(0.0, 1.0);
        }
        pulledY += shown;
      } else {
        y = lerpDouble(foldedY, openY, progress)!;
        shown = isLine
            ? lerpDouble(row.collapsedHeight, full, progress)!
            : full;
        if (!isLine) alpha = progress;
      }
      if (row.morphing) {
        row.drive(
          amount: byHand ? progress : _motion.amount,
          toExpanded: _motion.toExpanded,
          byHand: byHand,
          extent: shown,
        );
      }
      data
        ..shown = shown
        ..alpha = alpha;
      _put(row, Offset(0, y));
      final lineHeight = isLine || rows.isEmpty
          ? row.collapsedHeight
          : rows.first.collapsedHeight;
      foldedY += lineHeight + _linesGap;
      openY += full + _divider;
    }
    if (moving) markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_motion.active) {
      defaultPaint(context, offset);
      return;
    }
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = child.parentData! as _PixelGroupParentData;
      if (child is! RenderNotificationMorph) {
        context.paintChild(child, offset + data.offset);
        continue;
      }
      final alpha = (data.alpha * 255).round();
      final left = math.min(data.shown, size.height - data.offset.dy);
      if (alpha <= 0 || left <= 0) {
        data.clip.layer = null;
        data.opacity.layer = null;
        continue;
      }
      data.clip.layer = context.pushClipRect(
        child.needsCompositing || alpha < 255,
        offset + data.offset,
        Offset.zero & Size(size.width, left),
        (context, offset) {
          if (alpha >= 255) {
            data.opacity.layer = null;
            context.paintChild(child!, offset);
            return;
          }
          data.opacity.layer = context.pushOpacity(
            offset,
            alpha,
            (context, offset) => context.paintChild(child!, offset),
            oldLayer: data.opacity.layer,
          );
        },
        oldLayer: data.clip.layer,
      );
    }
  }

  @override
  bool get alwaysNeedsCompositing => true;

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (!_motion.active) {
      return defaultHitTestChildren(result, position: position);
    }
    // On the way, only the header (tap area, icon, text, pill: the first
    // four children) takes touches, as Android keeps the expand button live:
    // a quick second tap turns the group back. The moving rows stay out.
    final header = <RenderBox>[];
    for (var child = firstChild; child != null && header.length < 4;) {
      header.add(child);
      child = childAfter(child);
    }
    for (final child in header.reversed) {
      final data = child.parentData! as _PixelGroupParentData;
      final hit = result.addWithPaintOffset(
        offset: data.offset,
        position: position,
        hitTest: (result, transformed) =>
            child.hitTest(result, position: transformed),
      );
      if (hit) return true;
    }
    return false;
  }
}

/// Circular reveal clip matching AOSP `NotificationGuts.animateOpen/Close`.
class _GutsRevealClipper extends CustomClipper<Path> {
  _GutsRevealClipper({
    required this.progress,
    required this.origin,
    required this.revealSize,
    required this.invert,
  }) : super(reclip: progress);

  final Animation<double> progress;
  final Offset? origin;
  final Size? revealSize;
  final bool invert;

  @override
  Path getClip(Size size) {
    final target = revealSize ?? size;
    final center = origin ?? target.center(Offset.zero);
    final horz = math.max(target.width - center.dx, center.dx);
    final vert = math.max(target.height - center.dy, center.dy);
    final radius =
        math.sqrt(horz * horz + vert * vert) * progress.value.clamp(0.0, 1.0);
    final circle = Path()
      ..addOval(Rect.fromCircle(center: center, radius: radius));
    if (!invert) return circle;
    return Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addPath(circle, Offset.zero);
  }

  @override
  bool shouldReclip(_GutsRevealClipper oldClipper) =>
      !identical(oldClipper.progress, progress) ||
      oldClipper.origin != origin ||
      oldClipper.revealSize != revealSize ||
      oldClipper.invert != invert;
}

/// What a pull from the lock screen names a lone notification by
/// ([RemoteNotificationPull.key]); a stacked group goes by its key.
Object lockPullKey(DesktopNotification notification) =>
    ('notification', notification.id);

/// Text whose first [indentLines] lines stop [indent] short of the end, for
/// the right icon beside them, and whose rest takes the full width, as
/// Android's ImageFloatingTextView.
class _FloatingText extends StatelessWidget {
  const _FloatingText({
    required this.text,
    required this.style,
    required this.maxLines,
    required this.indent,
    required this.indentLines,
  });

  final String text;
  final TextStyle style;
  final int maxLines;
  final double indent;
  final int indentLines;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final narrow = math.max(0.0, constraints.maxWidth - indent);
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: narrow);
      final lines = painter.computeLineMetrics();
      if (lines.length <= indentLines) {
        painter.dispose();
        return Padding(
          padding: EdgeInsetsDirectional.only(end: indent),
          child: Text(text, style: style),
        );
      }
      final last = lines[indentLines - 1];
      final end = painter
          .getLineBoundary(
            painter.getPositionForOffset(
              Offset(0, last.baseline - last.ascent / 2),
            ),
          )
          .end;
      painter.dispose();
      var rest = text.substring(end);
      if (rest.startsWith('\n')) {
        rest = rest.substring(1);
      } else {
        rest = rest.trimLeft();
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: EdgeInsetsDirectional.only(end: indent),
            child: Text(
              text.substring(0, end).trimRight(),
              maxLines: indentLines,
              style: style,
            ),
          ),
          if (rest.isNotEmpty)
            Text(
              rest,
              maxLines: math.max(1, maxLines - indentLines),
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
        ],
      );
    },
  );
}
