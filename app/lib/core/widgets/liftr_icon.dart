import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

enum LiftrIconName {
  back,
  chevron,
  chevronDown,
  chevronUp,
  settings,
  plus,
  minus,
  check,
  close,
  play,
  pause,
  timer,
  reorder,
  share,
  message,
  copy,
  skip,
  more,
  search,
  trash,
  edit,
  swap,
  refresh,
  eye,
  eyeOff,
  calendar,
  camera,
  image,
  logout,
  wifiOff,
  info,
  download,
  today,
  todayFilled,
  training,
  trainingFilled,
  progress,
  progressFilled,
}

/// Uses the exact line drawings from `liftr-identidade-v3.html`.
class LiftrIcon extends StatelessWidget {
  const LiftrIcon(
    this.name, {
    super.key,
    this.size = 24,
    this.color,
    this.strokeWidth = 1.5,
  });

  final LiftrIconName name;
  final double size;
  final Color? color;
  final double strokeWidth;

  static const _paths = <LiftrIconName, String>{
    LiftrIconName.back: '<path d="M15 5l-7 7 7 7"/>',
    LiftrIconName.chevron: '<path d="M9 6l6 6-6 6"/>',
    LiftrIconName.chevronDown: '<path d="M6 9l6 6 6-6"/>',
    LiftrIconName.chevronUp: '<path d="M6 15l6-6 6 6"/>',
    LiftrIconName.settings:
        '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.7 1.7 0 00.3 1.8l.1.1a2 2 0 11-2.8 2.8l-.1-.1a1.7 1.7 0 00-1.8-.3 1.7 1.7 0 00-1 1.5V21a2 2 0 11-4 0v-.1a1.7 1.7 0 00-1.1-1.5 1.7 1.7 0 00-1.8.3l-.1.1a2 2 0 11-2.8-2.8l.1-.1a1.7 1.7 0 00.3-1.8 1.7 1.7 0 00-1.5-1H3a2 2 0 110-4h.1a1.7 1.7 0 001.5-1.1 1.7 1.7 0 00-.3-1.8l-.1-.1a2 2 0 112.8-2.8l.1.1a1.7 1.7 0 001.8.3H9a1.7 1.7 0 001-1.5V3a2 2 0 114 0v.1a1.7 1.7 0 001 1.5 1.7 1.7 0 001.8-.3l.1-.1a2 2 0 112.8 2.8l-.1.1a1.7 1.7 0 00-.3 1.8V9a1.7 1.7 0 001.5 1H21a2 2 0 110 4h-.1a1.7 1.7 0 00-1.5 1z"/>',
    LiftrIconName.plus: '<path d="M12 5v14M5 12h14"/>',
    LiftrIconName.minus: '<path d="M5 12h14"/>',
    LiftrIconName.check: '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
    LiftrIconName.close: '<path d="M6 6l12 12M18 6L6 18"/>',
    LiftrIconName.play:
        '<path d="M7.5 5.2v13.6a.6.6 0 00.9.5l10.6-6.8a.6.6 0 000-1L8.4 4.7a.6.6 0 00-.9.5z" fill="currentColor" stroke="none"/>',
    LiftrIconName.pause: '<path d="M9 6v12M15 6v12"/>',
    LiftrIconName.timer:
        '<circle cx="12" cy="13" r="7.5"/><path d="M12 13V9.5M9.5 3.5h5"/>',
    LiftrIconName.reorder: '<path d="M5 9h14M5 15h14"/>',
    LiftrIconName.share:
        '<circle cx="18" cy="5.5" r="2.5"/><circle cx="6" cy="12" r="2.5"/><circle cx="18" cy="18.5" r="2.5"/><path d="M8.2 10.8l7.6-4.1M8.2 13.2l7.6 4.1"/>',
    LiftrIconName.message:
        '<path d="M4 19.5l1.3-3.9A8 8 0 1112 20a8 8 0 01-3.9-1z"/>',
    LiftrIconName.copy:
        '<rect x="8.5" y="8.5" width="11" height="11" rx="2.5"/><path d="M15.5 8.5V6a2 2 0 00-2-2H6a2 2 0 00-2 2v7.5a2 2 0 002 2h2.5"/>',
    LiftrIconName.skip: '<path d="M6 6l8 6-8 6zM18 6v12"/>',
    LiftrIconName.more:
        '<circle cx="12" cy="5.5" r="1.2" fill="currentColor"/><circle cx="12" cy="12" r="1.2" fill="currentColor"/><circle cx="12" cy="18.5" r="1.2" fill="currentColor"/>',
    LiftrIconName.search:
        '<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4.5 4.5"/>',
    LiftrIconName.trash:
        '<path d="M4 7h16M9 7V5a1 1 0 011-1h4a1 1 0 011 1v2M6 7l1 12a2 2 0 002 2h6a2 2 0 002-2l1-12"/>',
    LiftrIconName.edit:
        '<path d="M4 20h4l10.5-10.5a2 2 0 00-2.8-2.8L5.2 17.2 4 20z"/>',
    LiftrIconName.swap:
        '<path d="M7 7h12m0 0l-3-3m3 3l-3 3M17 17H5m0 0l3-3m-3 3l3 3"/>',
    LiftrIconName.refresh: '<path d="M20 11a8 8 0 10-2.3 5.7M20 4v7h-7"/>',
    LiftrIconName.eye:
        '<path d="M2.5 12s3.5-6 9.5-6 9.5 6 9.5 6-3.5 6-9.5 6-9.5-6-9.5-6z"/><circle cx="12" cy="12" r="2.5"/>',
    LiftrIconName.eyeOff:
        '<path d="M3 3l18 18M10.5 6.3A9.7 9.7 0 0112 6c6 0 9.5 6 9.5 6a16.8 16.8 0 01-3.3 3.9M6.6 6.6A16.5 16.5 0 002.5 12s3.5 6 9.5 6a9.6 9.6 0 004.3-1"/>',
    LiftrIconName.calendar:
        '<rect x="3.5" y="5" width="17" height="15.5" rx="2"/><path d="M8 3v4M16 3v4M3.5 9.5h17"/>',
    LiftrIconName.camera:
        '<path d="M4 8.5a2 2 0 012-2h2.2l1.3-2h5l1.3 2H18a2 2 0 012 2v9a2 2 0 01-2 2H6a2 2 0 01-2-2z"/><circle cx="12" cy="13" r="3"/>',
    LiftrIconName.image:
        '<rect x="3.5" y="4.5" width="17" height="15" rx="2"/><circle cx="8.5" cy="9.5" r="1.5"/><path d="M20.5 16l-4.5-4.5-6 6-2.5-2.5-4 4"/>',
    LiftrIconName.logout:
        '<path d="M10 17l5-5-5-5M15 12H3M13 4h5a2 2 0 012 2v12a2 2 0 01-2 2h-5"/>',
    LiftrIconName.wifiOff:
        '<path d="M3 3l18 18M8.5 16.5a5 5 0 017 0M5 12.6a10 10 0 014.4-2.3M15.4 10.6A10 10 0 0119 12.6M12 19.5h.01"/>',
    LiftrIconName.info:
        '<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/>',
    LiftrIconName.download:
        '<path d="M12 4v11m0 0l-4-4m4 4l4-4M5 19h14"/>',
    LiftrIconName.today:
        '<rect x="4.5" y="3.5" width="15" height="17" rx="1.5"/><path d="M8 8.5h8M8 12h8M8 15.5h5"/>',
    LiftrIconName.todayFilled:
        '<path fill="currentColor" stroke="none" fill-rule="evenodd" d="M5.5 3h13A1.5 1.5 0 0120 4.5v15a1.5 1.5 0 01-1.5 1.5h-13A1.5 1.5 0 014 19.5v-15A1.5 1.5 0 015.5 3zM8 7.75a.75.75 0 000 1.5h8a.75.75 0 000-1.5zm0 3.5a.75.75 0 000 1.5h8a.75.75 0 000-1.5zm0 3.5a.75.75 0 000 1.5h5a.75.75 0 000-1.5z"/>',
    LiftrIconName.training:
        '<rect x="3.5" y="7.5" width="17" height="13" rx="1.5"/><path d="M5.5 5h13M7.5 2.75h9"/>',
    LiftrIconName.trainingFilled:
        '<rect x="3" y="7" width="18" height="14" rx="1.6" fill="currentColor" stroke="none"/><path d="M5.5 4.75h13M7.5 2.5h9" stroke="currentColor" stroke-width="1.8" fill="none"/>',
    LiftrIconName.progress: '<path d="M3.5 19.5l5-2.3v-4l5-2.3v-4l7-3.2"/>',
    LiftrIconName.progressFilled:
        '<path d="M3.5 19.5l5-2.3v-4l5-2.3v-4l7-3.2" stroke-width="2.6"/>',
  };

  @override
  Widget build(BuildContext context) {
    final iconColor = color ?? IconTheme.of(context).color ?? Colors.black;
    final svg =
        '<svg xmlns="http://www.w3.org/2000/svg" '
        'width="$size" height="$size" viewBox="0 0 24 24" '
        'fill="none" stroke="currentColor" stroke-width="$strokeWidth" '
        'stroke-linecap="round" stroke-linejoin="round">'
        '${_paths[name]}</svg>';
    return SvgPicture.string(
      svg,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
      semanticsLabel: null,
    );
  }
}
