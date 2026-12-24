import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/format.dart';
import '../l10n/l10n.dart';
import '../models/song.dart';
import '../providers/room_controller.dart';

class SongCredit extends StatelessWidget {
  const SongCredit(this.song, {super.key, this.style});

  final Song song;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final credit = context.select<RoomController?, RoomCredit?>(
      (room) => room?.creditOf(song),
    );
    final l = context.l;
    final artist = artistOrUnknown(song.artist, l);
    return Text(
      credit == null
          ? artist
          : '$artist · ${credit.mine ? l.roomFromYou : l.roomFrom(credit.name)}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}
