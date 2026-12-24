import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/layout.dart';
import '../app/motion.dart';
import '../app/theme.dart';
import '../providers/library_controller.dart';
import '../providers/settings_controller.dart';
import '../providers/yoru_controller.dart';
import '../providers/yoru_messages_controller.dart';
import '../services/yoru_messages/yoru_messenger.dart';
import '../widgets/add_folder_flow.dart';
import '../widgets/promise.dart';
import '../widgets/rounded_ink.dart';
import '../widgets/yoru_avatar.dart';
import 'legal_information.dart';
import 'main_wrapper.dart';
import '../l10n/l10n.dart';

enum OnboardingStep { intro, promise, music, yoru }

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({
    super.key,
    this.withYoru,
    this.addFolder = addMusicFolder,
    this.home,
  });

  static const logo = 'assets/images/foryou_logo_mark.png';

  final bool? withYoru;
  final Future<void> Function(BuildContext context) addFolder;
  final WidgetBuilder? home;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  int _index = 0;
  bool _finishing = false;

  List<OnboardingStep> get _steps => [
    OnboardingStep.intro,
    OnboardingStep.promise,
    OnboardingStep.music,
    if (widget.withYoru ?? YoruMessenger.supported) OnboardingStep.yoru,
  ];

  bool get _last => _index == _steps.length - 1;

  void _next() {
    if (_last) {
      unawaited(_finish());
    } else {
      setState(() => _index++);
    }
  }

  void _back() {
    if (_index > 0) setState(() => _index--);
  }

  Future<void> _finish() async {
    if (_finishing) return;
    _finishing = true;
    final settings = context.read<SettingsController>();
    final yoru = context.read<YoruController>();
    final messages = context.read<YoruMessagesController?>();
    if (_steps.contains(OnboardingStep.yoru) &&
        yoru.enabled &&
        settings.yoruMessages &&
        messages != null) {
      try {
        await messages.askPermission();
      } catch (e) {
        debugPrint('Could not ask for notifications: $e');
      }
    }
    await settings.setOnboarded();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MotionRoute(
        motion: ScreenMotion.fadeThrough,
        builder: widget.home ?? (_) => const MainWrapper(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    final step = steps[_index];
    final dots = steps.length - 1;
    final Widget body = switch (step) {
      OnboardingStep.intro => IntroLogo(onStart: _next),
      OnboardingStep.promise => _StepFrame(
        position: _index - 1,
        count: dots,
        primary: context.l.continueLabel,
        onPrimary: _next,
        children: const [_Promise()],
      ),
      OnboardingStep.music => _MusicStep(
        position: _index - 1,
        count: dots,
        last: _last,
        onNext: _next,
        addFolder: () => widget.addFolder(context),
      ),
      OnboardingStep.yoru => _StepFrame(
        position: _index - 1,
        count: dots,
        primary: context.l.startListening,
        onPrimary: _next,
        children: const [_YoruStep()],
      ),
    };
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 450),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0.06, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: KeyedSubtree(key: ValueKey(step), child: body),
          ),
        ),
      ),
    );
  }
}

class IntroLogo extends StatefulWidget {
  const IntroLogo({super.key, required this.onStart});

  static const duration = Duration(milliseconds: 2800);

  final VoidCallback onStart;

  @override
  State<IntroLogo> createState() => _IntroLogoState();
}

class _IntroLogoState extends State<IntroLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: IntroLogo.duration,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1;
      return;
    }
    final ready = precacheImage(const AssetImage(OnboardingPage.logo), context);
    unawaited(
      Future.any([
        ready,
        Future<void>.delayed(const Duration(milliseconds: 400)),
      ]).then((_) {
        if (mounted && !_c.isAnimating && _c.value == 0) _c.forward();
      }),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _part(double begin, double end, Curve curve) =>
      curve.transform(((_c.value - begin) / (end - begin)).clamp(0.0, 1.0));

  void _skip() {
    if (_c.value < 1) {
      _c.animateTo(1, duration: const Duration(milliseconds: 350));
    }
  }

  @override
  Widget build(BuildContext context) {
    final mini = AppLayout.on(context) == AppLayout.mini;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _skip,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final appear = _part(0, 0.42, Curves.easeOutCubic);
          final sweep = _part(0.30, 0.70, Curves.easeInOutSine);
          final rise = _part(0.62, 0.86, Curves.easeInOutCubic);
          final words = _part(0.72, 0.92, Curves.easeOutCubic);
          final button = _part(0.84, 1, Curves.easeOutCubic);
          final size = 200 * (0.92 + 0.08 * appear) * (1 - 0.18 * rise);
          return Stack(
            fit: StackFit.expand,
            children: [
              Align(
                alignment: mini
                    ? Alignment(-0.66 * rise, 0)
                    : Alignment(0, -0.08 - 0.30 * rise),
                child: _logo(size, appear, sweep),
              ),
              if (mini)
                Align(
                  alignment: Alignment.centerRight,
                  child: FractionallySizedBox(
                    widthFactor: 0.58,
                    child: Center(
                      child: SizedBox(
                        width: 320,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _words(words, side: 0),
                            const SizedBox(height: 28),
                            _start(button),
                          ],
                        ),
                      ),
                    ),
                  ),
                )
              else ...[
                Align(
                  alignment: const Alignment(0, 0.30),
                  child: _words(words),
                ),
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 76,
                  child: _start(button),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _words(double seen, {double side = 32}) => Opacity(
    opacity: seen,
    child: Transform.translate(
      offset: Offset(0, 16 * (1 - seen)),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: side),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.l.tagline,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontFamily: 'Inter',
                fontSize: 20,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              context.l.motto,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white54,
                fontFamily: 'Inter',
                fontSize: 14,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _start(double seen) => IgnorePointer(
    ignoring: seen < 0.5,
    child: Opacity(
      opacity: seen,
      child: Transform.translate(
        offset: Offset(0, 12 * (1 - seen)),
        child: _PrimaryButton(
          label: context.l.getStarted,
          onPressed: widget.onStart,
        ),
      ),
    ),
  );

  Widget _logo(double size, double appear, double sweep) {
    final edge = -0.25 + 1.5 * sweep;
    Widget logo = ShaderMask(
      blendMode: BlendMode.srcIn,
      shaderCallback: (rect) => LinearGradient(
        begin: const Alignment(-1, -0.5),
        end: const Alignment(1, 0.5),
        colors: const [
          Colors.white,
          Colors.white,
          Color(0x80FFFFFF),
          Color(0x80FFFFFF),
        ],
        stops: [
          0,
          (edge - 0.2).clamp(0.0, 1.0),
          (edge + 0.2).clamp(0.0, 1.0),
          1,
        ],
      ).createShader(rect),
      child: Image.asset(
        OnboardingPage.logo,
        width: size,
        height: size,
        cacheWidth: (200 * MediaQuery.devicePixelRatioOf(context)).round(),
        filterQuality: FilterQuality.medium,
      ),
    );
    final blur = 14 * (1 - appear);
    if (blur > 0.05) {
      logo = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: logo,
      );
    }
    return Opacity(opacity: appear, child: logo);
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        onPressed: onPressed,
        child: Text(label),
      ),
    );
  }
}

class _StepFrame extends StatelessWidget {
  const _StepFrame({
    required this.position,
    required this.count,
    required this.primary,
    required this.onPrimary,
    required this.children,
    this.secondary,
    this.onSecondary,
  });

  final int position;
  final int count;
  final String primary;
  final VoidCallback onPrimary;
  final String? secondary;
  final VoidCallback? onSecondary;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final mini = AppLayout.on(context) == AppLayout.mini;
    final dots = _Dots(position: position, count: count);
    final next = _PrimaryButton(label: primary, onPressed: onPrimary);
    final other = secondary == null
        ? null
        : TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Colors.white70,
              shape: const StadiumBorder(),
              textStyle: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            onPressed: onSecondary,
            child: Text(secondary!),
          );
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.fromLTRB(24, mini ? 20 : 48, 24, 24),
            children: children,
          ),
        ),
        if (mini)
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
            child: Row(
              children: [
                dots,
                const Spacer(),
                ?other,
                const SizedBox(width: 8),
                SizedBox(width: 240, child: next),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                dots,
                const SizedBox(height: 20),
                next,
                const SizedBox(height: 8),
                SizedBox(height: 44, child: other),
              ],
            ),
          ),
      ],
    );
  }
}

class _Dots extends StatelessWidget {
  const _Dots({required this.position, required this.count});

  final int position;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            margin: const EdgeInsets.symmetric(horizontal: 3),
            width: i == position ? 22 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == position ? Colors.white : Colors.white24,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}

const _title = TextStyle(
  color: Colors.white,
  fontFamily: 'Inter',
  fontSize: 28,
  fontWeight: FontWeight.w800,
  height: 1.2,
);

const _lead = TextStyle(
  color: Colors.white70,
  fontFamily: 'Inter',
  fontSize: 15,
  height: 1.45,
);

const _rowTitle = PromiseText.title;

const _rowBody = PromiseText.body;

class _Promise extends StatelessWidget {
  const _Promise();

  void _openLegal(BuildContext context) {
    pushMotion(
      context,
      ScreenMotion.settings,
      (_) => Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          title: Text(
            context.l.navLegal,
            style: const TextStyle(
              color: Colors.white,
              fontFamily: 'Inter',
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        body: const LegalPage(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(context.l.ourPromise, style: _title),
        const SizedBox(height: 12),
        Text(context.l.promiseIntro, style: _lead),
        const SizedBox(height: 32),
        const PromiseList(),
        const SizedBox(height: 4),
        TileBleed(
          child: SwitchListTile(
            contentPadding: TileBleed.padding,
            title: Text(context.l.checkUpdatesTitle, style: _rowTitle),
            subtitle: Text(context.l.onboardUpdatesBody, style: _rowBody),
            value: settings.autoUpdate,
            onChanged: settings.setAutoUpdate,
          ),
        ),
        TileBleed(
          child: Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: () => _openLegal(context),
              child: Text(
                context.l.readFullStatement,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                  decoration: TextDecoration.underline,
                  decorationColor: Colors.white54,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MusicStep extends StatefulWidget {
  const _MusicStep({
    required this.position,
    required this.count,
    required this.last,
    required this.onNext,
    required this.addFolder,
  });

  final int position;
  final int count;
  final bool last;
  final VoidCallback onNext;
  final Future<void> Function() addFolder;

  @override
  State<_MusicStep> createState() => _MusicStepState();
}

class _MusicStepState extends State<_MusicStep> {
  bool _adding = false;

  Future<void> _add() async {
    if (_adding) return;
    setState(() => _adding = true);
    try {
      await widget.addFolder();
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final library = context.watch<LibraryController>();
    final sources = library.sources;
    final has = sources.isNotEmpty;
    final busy = _adding || library.isScanning;
    final l = context.l;
    return _StepFrame(
      position: widget.position,
      count: widget.count,
      primary: has
          ? (widget.last ? l.startListening : l.continueLabel)
          : l.addMusicFolder,
      onPrimary: has ? widget.onNext : _add,
      secondary: has ? l.addAnotherFolder : l.later,
      onSecondary: has ? _add : widget.onNext,
      children: [
        Text(l.bringYourMusic, style: _title),
        const SizedBox(height: 12),
        Text(l.bringMusicBody, style: _lead),
        const SizedBox(height: 12),
        Text(l.bringMusicCloud, style: _rowBody),
        const SizedBox(height: 28),
        for (final s in sources)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                const Icon(Icons.folder_rounded, color: Colors.white),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.label,
                        style: _rowTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l.songCount(library.songCountOf(s.id)),
                        style: _rowBody,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (busy)
          Row(
            children: [
              const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 14),
              Text(l.lookingForSongs, style: _rowBody),
            ],
          ),
        if (!has && !busy) Text(l.onboardNoFolder, style: _rowBody),
      ],
    );
  }
}

class _YoruStep extends StatelessWidget {
  const _YoruStep();

  @override
  Widget build(BuildContext context) {
    final yoru = context.watch<YoruController>();
    final settings = context.watch<SettingsController>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const YoruAvatar(size: 72),
        const SizedBox(height: 24),
        Text(context.l.meetYoru, style: _title),
        const SizedBox(height: 12),
        Text(context.l.meetYoruBody, style: _lead),
        const SizedBox(height: 24),
        TileBleed(
          child: SwitchListTile(
            contentPadding: TileBleed.padding,
            title: Text(context.l.yoru, style: _rowTitle),
            subtitle: Text(context.l.yoruGreets, style: _rowBody),
            value: yoru.enabled,
            onChanged: yoru.setEnabled,
          ),
        ),
        TileBleed(
          child: SwitchListTile(
            contentPadding: TileBleed.padding,
            title: Text(context.l.yoruMessagesTitle, style: _rowTitle),
            subtitle: Text(
              yoru.enabled
                  ? context.l.onboardMessagesBody
                  : context.l.yoruMessagesOff,
              style: _rowBody,
            ),
            value: yoru.enabled && settings.yoruMessages,
            onChanged: yoru.enabled ? settings.setYoruMessages : null,
          ),
        ),
      ],
    );
  }
}
