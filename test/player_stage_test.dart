import 'package:flutter_test/flutter_test.dart';
import 'package:foryou_music/providers/player_controller.dart';
import 'package:foryou_music/services/media_controls/media_controls.dart';
import 'package:foryou_music/services/media_controls/media_controls_binding.dart';

import 'fakes/fake_engine.dart';
import 'fakes/fake_stage.dart';

class _Screen implements MediaControlsAdapter {
  MediaCommands? commands;
  final updates = <MediaSnapshot>[];

  @override
  Future<void> start(MediaCommands c) async => commands = c;

  @override
  void update(MediaSnapshot s) => updates.add(s);

  @override
  Future<void> dispose() async {}
}

void main() {
  late FakeEngine engine;
  late PlayerController player;
  final own = [song('a'), song('b'), song('c')];
  final there = [lent('Harbour'), lent('Paper Moon')];

  Future<void> flush() => Future<void>.delayed(Duration.zero);

  setUp(() async {
    engine = FakeEngine();
    player = PlayerController(engine, recordPlay: (_) async {});
    await player.playQueue(own, startIndex: 1);
    await flush();
  });

  tearDown(() => player.dispose());

  test('the room takes over and gives the own queue back untouched', () async {
    player
      ..toggleShuffle()
      ..cycleRepeat();
    final before = player.queue;
    final at = player.revision;
    expect(player.isPlaying, isTrue);
    final stage = FakeStage(there);
    addTearDown(stage.dispose);
    player.enter(stage);
    await flush();
    expect(player.sharing, isTrue);
    expect(player.onStage, isTrue);
    expect(player.revision, greaterThan(at));
    expect(player.current?.title, 'Harbour');
    expect(player.queue, there);
    expect(player.hasNext, isTrue);
    expect(player.nextSong?.title, 'Paper Moon');
    expect(player.previousSong, isNull);
    expect(player.shuffle, isFalse);
    expect(player.repeat, RepeatMode.off);
    player
      ..toggleShuffle()
      ..cycleRepeat()
      ..moveItem(0, 1);
    expect(player.queue, there);

    final heard = <Duration>[];
    final sub = player.positionStream.listen(heard.add);
    addTearDown(sub.cancel);
    stage.tell(at: const Duration(seconds: 9));
    engine.emitPosition(const Duration(seconds: 77));
    await flush();
    expect(heard, [const Duration(seconds: 9)]);
    expect(player.position, const Duration(seconds: 9));

    player.leave();
    await flush();
    expect(player.sharing, isFalse);
    expect(player.current?.id, 'b');
    expect(player.queue, before);
    expect(player.shuffle, isTrue);
    expect(player.repeat, isNot(RepeatMode.off));
    expect(player.isPlaying, isFalse);
  });

  test('an empty room leaves the own song alone until a song plays', () async {
    final stage = FakeStage(const []);
    addTearDown(stage.dispose);
    player.enter(stage);
    await flush();
    expect(player.sharing, isTrue);
    expect(player.onStage, isFalse);
    expect(player.current?.id, 'b');
    expect(player.isPlaying, isTrue);
    await player.pause();
    await flush();
    expect(player.isPlaying, isFalse);
    expect(stage.calls, isEmpty);
    await player.play();
    await flush();
    stage.show(there);
    await flush();
    expect(player.onStage, isTrue);
    expect(player.current?.title, 'Harbour');
    stage.show(const []);
    await flush();
    expect(player.current?.id, 'b');
    expect(player.isPlaying, isFalse);
  });

  test('playing from the library offers songs instead', () async {
    final stage = FakeStage(there);
    addTearDown(stage.dispose);
    player.enter(stage);
    final loaded = engine.loaded.length;
    List<String> last() => [for (final s in stage.offered.last) s.id];
    await player.playQueue(own, startIndex: 2);
    expect(last(), ['c']);
    await player.playNext([own[0]]);
    expect(last(), ['a']);
    await player.addToQueue([own[0], own[1], own[0]]);
    expect(last(), ['a', 'b']);
    await player.playCollection(own);
    expect(last(), ['a', 'b', 'c']);
    await player.playShuffled(own);
    expect(last(), unorderedEquals(['a', 'b', 'c']));
    expect(engine.loaded, hasLength(loaded));
    player.leave();
    expect([for (final s in player.queue) s.id], ['a', 'b', 'c']);
  });

  test('only a leader moves the room', () async {
    final stage = FakeStage(there, remote: true, mayLead: false)
      ..mayJump = false;
    addTearDown(stage.dispose);
    player.enter(stage);
    expect(player.remote, isTrue);
    expect(player.mayLead, isFalse);
    expect(player.hasNext, isFalse);
    await player.next();
    await player.previous();
    await player.seek(const Duration(seconds: 5));
    await player.jumpTo(1);
    expect(stage.calls, isEmpty);
    await player.pause();
    expect(stage.calls, ['pause']);

    stage.tell(lead: true);
    stage.mayJump = true;
    await player.next();
    await player.previous();
    await player.seek(const Duration(seconds: 5));
    await player.jumpTo(1);
    player.removeAt(1);
    expect(stage.calls, [
      'pause',
      'next',
      'seek 0',
      'seek 5',
      'jump 1',
      'remove 1',
    ]);
  });

  test('media controls lose what the listener may not do', () async {
    final screen = _Screen();
    final binding = MediaControlsBinding(player, screen);
    addTearDown(binding.dispose);
    await binding.start();
    expect(screen.updates.last.canSeek, isTrue);
    final stage = FakeStage(there, remote: true, mayLead: false);
    addTearDown(stage.dispose);
    player.enter(stage);
    await flush();
    var now = screen.updates.last;
    expect(now.title, 'Harbour');
    expect(now.playing, isTrue);
    expect((now.canPrevious, now.canNext, now.canSeek), (false, false, false));
    stage.tell(lead: true, playing: false);
    await flush();
    now = screen.updates.last;
    expect((now.canPrevious, now.canNext, now.canSeek), (true, true, true));
    expect(now.playing, isFalse);
    await screen.commands!.next();
    expect(stage.calls, ['next']);
  });

  test('a song that ends the room keeps nothing behind', () async {
    final stage = FakeStage(there);
    player
      ..enter(stage)
      ..enter(FakeStage([lent('Other room')]));
    expect(player.current?.title, 'Other room');
    stage.show([lent('Ghost')]);
    await flush();
    expect(player.current?.title, 'Other room');
    stage.dispose();
    player.leave();
    expect(player.current?.id, 'b');
  });
}
