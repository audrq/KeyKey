import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/secret_field.dart';
import 'package:keykey/app/ui/keykey_logo.dart';
import 'package:keykey/app/ui/kk_backdrop.dart';
import 'package:keykey/app/ui/kk_bars.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/app/ui/kk_motion.dart';
import 'package:keykey/app/ui/kk_shake.dart';
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/core/vault/biometric_bridge.dart';
import 'package:keykey/core/vault/vault_service.dart';
import 'package:keykey/features/autofill/application/browser_bridge.dart';
import 'package:keykey/features/autofill/application/quick_fill_controller.dart';
import 'package:keykey/features/lock/application/lock_notice.dart';
import 'package:keykey/features/lock/application/unlock_prompt.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/lock/presentation/biometric_words.dart';
import 'package:keykey/features/lock/presentation/lock_dial.dart';
import 'package:keykey/features/lock/presentation/wait_countdown.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Kasa kilitliyken açılan ekran.
class LockScreen extends ConsumerStatefulWidget {
  const new({
    this.allowRecovery = true,
    this.subtitle,
    this.compact = false,
    super.key,
  });

  /// `false` ise "Parolamı unuttum" gösterilmez. Doldurma ekranında
  /// kurtarma yapılmaz, kullanıcı ana uygulamaya yönlendirilir.
  final bool allowRecovery;

  /// `true` ise ekran değil, doldurmanın yarım penceresine giren içerik
  /// çizilir: küçük logo, kendi sayfası yok.
  final bool compact;

  /// Başlığın altında gösterilen açıklama, örneğin neyin doldurulacağı.
  final String? subtitle;

  /// Nefes alan parmak izi simgesi (testler için).
  static const Key breathKey = ValueKey('kk-lock-breath');

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final _password = TextEditingController();

  /// Yanlış parolada kutunun yana titremesi.
  final _shake = KkShakeController();
  Duration _wait = Duration.zero;
  late final _countdown = WaitCountdown((left) => setState(() => _wait = left));

  /// Masaüstünde "Aç"a fareyle tıklamak odağı kutudan alır; yanlış
  /// paroladan sonra geri verilir ki kullanıcı hemen yeniden yazabilsin.
  final _passwordFocus = FocusNode();
  bool _busy = false;

  /// Parmak izi ya da Hello isteği sürüyor. Windows Hello penceresi kipli
  /// değil ve KeyKey'in arkasında kalabiliyor; ikinci basış ikinci bir istek
  /// açmaz. Parola kutusu açık kalır ki pencere kaybolursa yine girilebilsin.
  bool _biometricPending = false;
  bool _biometricReady = false;

  /// Parmak izi kabul edildi; kasa açılmadan önce kadran bir tur döner.
  bool _biometricOpening = false;

  /// Windows: pencere açılınca ya da kısayolla doldurma başlayınca Hello
  /// istenir; isteğin pencere öne geldikten sonra açılması için kısa bekleme.
  Timer? _arrivalPrompt;

  /// Kaydetme şeridinin işaretini tüketen gelişin süresi: simge durumundaki
  /// pencere öne gelirken C++ olayı iki kez yollar; ikincisi de sormaz.
  Timer? _sameArrival;
  StreamSubscription<void>? _showRequested;

  /// Parola kutusu odaklansın mı (klavye açılır). Telefonda parmak izi
  /// hazırsa önce onun penceresi gelir; klavye açılıp hemen kapanınca
  /// pencerenin yarısı bir an kararıyordu (proje sahibi, 2026-12-04).
  /// Kutu ancak parmak izi kullanılamıyorsa, iptal edilirse ya da başarısız
  /// olursa odaklanır. Masaüstünde ekran klavyesi yok; hemen odaklanır.
  late bool _focusField = !_softKeyboard;

  static bool get _softKeyboard => switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    _ => false,
  };

  void _showKeyboard() {
    if (mounted && !_focusField) setState(() => _focusField = true);
  }

  String? _error;

  /// Son deneme yanlış paroladı; kadran başa sarıp sallandı. Yeniden
  /// yazılınca kalkar.
  bool _rejected = false;

  /// Kadranın çevirdiği çentik: kutudaki karakter sayısı.
  int _turns = 0;

  @override
  void initState() {
    super.initState();
    _password.addListener(_onTyped);
    unawaited(_loadWait());
    unawaited(_loadBiometric());
    if (_desktop) {
      // Bildirim alanından "Aç", ikinci açılış ya da simge durumundan geri
      // açma (C++).
      _showRequested = ref
          .read(desktopBridgeProvider)
          ?.showRequested
          .listen((_) => _promptOnArrival());
      ref.listenManual(quickFillControllerProvider, (previous, next) {
        if (previous is! QuickFillActive && next is QuickFillActive) {
          _promptOnArrival();
        }
      });
    }
  }

  bool get _desktop => ref.read(platformCapabilitiesProvider).desktopLockRules;

  /// Windows: kullanıcı KeyKey'i kullanmak istiyor; Hello açıksa sorulur.
  void _promptOnArrival() {
    if (!_biometricReady || (_sameArrival?.isActive ?? false)) return;
    // Kaydetme şeridi Hello'yu az önce sordu ve geçilmedi: ana parola.
    if (ref.read(browserBridgeProvider.notifier).takeHelloJustTried()) {
      _sameArrival = Timer(arrivalPromptDelay, () {});
      _showKeyboard();
      _passwordFocus.requestFocus();
      return;
    }
    // Zen eklentisi Hello'yu az önce sordu ve geçilmedi: ana parola.
    if (_biometricJustTried) {
      _showKeyboard();
      return;
    }
    _arrivalPrompt?.cancel();
    _arrivalPrompt = Timer(arrivalPromptDelay, () {
      if (mounted) unawaited(_unlockWithBiometric());
    });
  }

  void _onTyped() {
    final turns = _password.text.characters.length;
    final rejected = _rejected && turns == 0;
    if (turns == _turns && rejected == _rejected) return;
    setState(() {
      _turns = turns;
      _rejected = rejected;
    });
  }

  LockDialState get _dialState => _busy || _biometricOpening
      ? LockDialState.opening
      : _rejected
      ? LockDialState.rejected
      : LockDialState.idle;

  /// Parmak izi açıksa pencereyi bir kez kendiliğinden gösterir.
  Future<void> _loadBiometric() async {
    final ready = await ref
        .read(vaultControllerProvider.notifier)
        .isBiometricUsable();
    if (!mounted) return;
    if (!ready) {
      _showKeyboard();
      return;
    }
    setState(() => _biometricReady = true);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    var inFront = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    if (_desktop) {
      // Windows: kasa kendiliğinden kilitlendiğinde (boşta, gizleyince,
      // Win+L) Hello ekrana çıkmaz; kullanıcı KeyKey'i kullanmak isteyince
      // sorulur: açılışta, pencere açılınca, kısayolla doldururken
      // (proje sahibi, 2026-12-08).
      final startup = ref.read(startupUnlockPromptProvider.notifier).take();
      inFront =
          (ref.read(quickFillControllerProvider) is QuickFillActive &&
              !_biometricJustTried) ||
          (inFront && startup);
    }
    if (inFront) {
      await _unlockWithBiometric();
    } else {
      _showKeyboard();
    }
  }

  bool get _biometricJustTried =>
      ref.read(quickFillControllerProvider.notifier).biometricJustTried;

  BiometricWords _words(AppLocalizations l10n) => BiometricWords(
    l10n,
    hello: ref.read(platformCapabilitiesProvider).windowsHello,
  );

  Future<void> _unlockWithBiometric() async {
    if (_busy || _biometricPending) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _error = null;
      _biometricPending = true;
    });
    final BiometricOutcome<void> outcome;
    try {
      outcome = await ref
          .read(vaultControllerProvider.notifier)
          .unlockWithBiometric(
            BiometricTexts(
              title: l10n.biometricUnlockTitle,
              negativeButton: l10n.biometricUseMasterPassword,
            ),
            onVerified: _spinOpen,
          );
    } on Exception {
      if (mounted) {
        setState(() {
          _biometricPending = false;
          _biometricOpening = false;
          _error = _words(l10n).failed;
        });
        _showKeyboard();
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _biometricPending = false;
      _biometricOpening = false;
    });
    if (outcome is! BiometricSuccess) _showKeyboard();
    switch (outcome) {
      case BiometricSuccess() || BiometricCancelled():
        break;
      case BiometricLockedOut():
        setState(() => _error = l10n.biometricLockedOut);
      case BiometricInvalidated():
        setState(() {
          _biometricReady = false;
          _error = _words(l10n).invalidated;
        });
      case BiometricFailed():
        setState(() => _error = _words(l10n).failed);
    }
  }

  /// Parmak izi kabul edildi: kadran parolayla açılıştaki gibi bir tur atar,
  /// kasa tur bitince açılır. Doldurma penceresinde kadran yok, beklenmez.
  Future<void> _spinOpen() async {
    if (!mounted || widget.compact) return;
    final spin = KkMotion.of(context, KkMotion.dialSpin);
    setState(() => _biometricOpening = true);
    if (spin > Duration.zero) await Future<void>.delayed(spin);
  }

  @override
  void dispose() {
    _arrivalPrompt?.cancel();
    _sameArrival?.cancel();
    unawaited(_showRequested?.cancel());
    _countdown.dispose();
    _shake.dispose();
    _password
      ..removeListener(_onTyped)
      ..dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _loadWait() async {
    final wait = await ref
        .read(vaultControllerProvider.notifier)
        .remainingWait();
    if (mounted) _startWait(wait);
  }

  void _startWait(Duration wait) => _countdown.start(wait);

  bool get _canSubmit => !_busy && _wait == Duration.zero;

  Future<void> _submit() async {
    if (!_canSubmit || _password.text.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _rejected = false;
      _error = null;
    });
    try {
      final attempt = await ref
          .read(vaultControllerProvider.notifier)
          .unlockWithPassword(_password.text);
      if (!mounted) return;
      switch (attempt) {
        case PasswordAccepted() || PasswordInterrupted():
          _password.clear();
        case PasswordRejected(:final wait):
          _password.clear();
          setState(() {
            _error = l10n.lockWrongPassword;
            _rejected = true;
          });
          _shake.shake();
          _startWait(wait);
          _passwordFocus.requestFocus();
        case PasswordMustWait(:final wait):
          _startWait(wait);
      }
    } on KeyDerivationFailedException {
      // Parola denenmedi ve sayılmadı; kutu temizlenmez.
      if (mounted) setState(() => _error = l10n.keyDerivationFailed);
    } on Exception {
      if (mounted) setState(() => _error = l10n.lockFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ambient =
        !widget.compact &&
        ref.watch(ambientMotionProvider) &&
        !MediaQuery.disableAnimationsOf(context);
    return widget.compact
        ? _buildCompact(context, ambient: ambient)
        : _buildScreen(context, ambient: ambient);
  }

  Widget _biometricButton(AppLocalizations l10n, {required bool ambient}) =>
      _Breathing(
        enabled: ambient,
        child: KkCircleButton(
          icon: ref.read(platformCapabilitiesProvider).windowsHello
              ? Icons.face_rounded
              : Icons.fingerprint_rounded,
          tooltip: _words(l10n).useButton,
          size: 56,
          onPressed: _busy || _biometricPending ? null : _unlockWithBiometric,
        ),
      );

  Widget _forgot(AppLocalizations l10n) => TextButton(
    onPressed: _busy ? null : () => context.push(AppRoutes.recovery),
    child: Text(l10n.lockForgot),
  );

  /// Tam ekran (tasarım belgesi, "Kilit ekranı"): üstte kasa kadranı ve
  /// karşılama; altta, başparmağın yetiştiği yerde parola kutusu, parmak
  /// izi ve "Kasayı aç". Klavye açılınca kadran küçülür, açıklama gizlenir;
  /// yer yetmezse alt kısım görünür kalır, üst kısım kayar.
  Widget _buildScreen(BuildContext context, {required bool ambient}) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
    final waiting = _wait > Duration.zero;
    // Bekleme süresi açıklamanın yerinde yazar; klavye açıkken de görünür.
    final showLine = waiting || !keyboard;
    final notice = ref.watch(lockNoticeProvider);
    final line = Text(
      waiting
          ? l10n.lockWait(formatWait(_wait))
          : notice
          ? l10n.lockSyncFailed
          : widget.subtitle ?? l10n.lockWelcomeBody,
      textAlign: TextAlign.center,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: waiting ? null : theme.colorScheme.onSurfaceVariant,
      ),
    );
    Widget top(double dial) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        LockDial(turns: _turns, state: _dialState, size: dial),
        const SizedBox(height: 20),
        // Ekran okuyucuda başlık: Windows'ta H ile bulunur.
        Semantics(
          header: true,
          child: Text(
            l10n.lockWelcome,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontSize: 30,
              height: 38 / 30,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
        if (showLine) ...[const SizedBox(height: 8), line],
      ],
    );
    final open = FilledButton(
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
      onPressed: _canSubmit ? _submit : null,
      child: Text(_busy ? l10n.lockOpening : l10n.lockOpenVault),
    );
    final bottom = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KkShake(
          controller: _shake,
          child: SecretField(
            controller: _password,
            focusNode: _passwordFocus,
            label: l10n.lockPasswordLabel,
            autofocus: _focusField,
            enabled: !_busy,
            errorText: _error,
            onSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            if (_biometricReady) ...[
              _biometricButton(l10n, ambient: ambient),
              const SizedBox(width: 12),
            ],
            Expanded(child: open),
          ],
        ),
        if (widget.allowRecovery) ...[const SizedBox(height: 4), _forgot(l10n)],
      ],
    );
    return KkScaffold(
      glow: KkGlass.of(context).glow,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            // Geniş pencerede ortada tek sütun.
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (constraints.maxHeight < _scrollBelow) {
                    // Yer yok: en küçük kadran; liste alttan başlar ki
                    // parola kutusu klavyenin üstünde kalsın.
                    return SingleChildScrollView(
                      reverse: true,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(child: top(LockDial.minSize)),
                          const SizedBox(height: 16),
                          bottom,
                        ],
                      ),
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: LayoutBuilder(
                          builder: (context, area) {
                            final text = showLine ? 96.0 : 60.0;
                            final dial = (area.maxHeight - text - 32).clamp(
                              LockDial.minSize,
                              LockDial.defaultSize,
                            );
                            return Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: top(dial),
                              ),
                            );
                          },
                        ),
                      ),
                      bottom,
                      const SizedBox(height: 12),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Bu yükseklikten kısa alanda ekran kayar.
  static const double _scrollBelow = 400;

  /// Doldurmanın yarım penceresi: küçük logo, kendi sayfası yok.
  Widget _buildCompact(BuildContext context, {required bool ambient}) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    const logo = KeyKeyLogo(size: 56);
    final field = KkShake(
      controller: _shake,
      child: SecretField(
        controller: _password,
        focusNode: _passwordFocus,
        label: l10n.lockPasswordLabel,
        autofocus: _focusField,
        enabled: !_busy,
        errorText: _error,
        onSubmitted: (_) => _submit(),
      ),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(child: _LogoIntro(child: logo)),
          const SizedBox(height: 16),
          Semantics(
            header: true,
            child: Text(
              l10n.lockTitle,
              textAlign: TextAlign.center,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (widget.subtitle != null) ...[
            const SizedBox(height: 8),
            Text(widget.subtitle!, textAlign: TextAlign.center),
          ],
          const SizedBox(height: 24),
          field,
          if (_wait > Duration.zero) ...[
            const SizedBox(height: 12),
            Text(l10n.lockWait(formatWait(_wait)), textAlign: TextAlign.center),
          ],
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _canSubmit ? _submit : null,
            child: Text(_busy ? l10n.lockOpening : l10n.lockOpen),
          ),
          if (_biometricReady) ...[
            const SizedBox(height: 16),
            Center(child: _biometricButton(l10n, ambient: ambient)),
          ],
          if (widget.allowRecovery) ...[
            const SizedBox(height: 8),
            _forgot(l10n),
          ],
        ],
      ),
    );
  }
}

/// Açılışta K logosu %80 ölçekten ve solarak belirir (madde 4.1).
class _LogoIntro extends StatefulWidget {
  const new({required this.child});

  static const double startScale = 0.8;

  final Widget child;

  @override
  State<_LogoIntro> createState() => _LogoIntroState();
}

class _LogoIntroState extends State<_LogoIntro>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: KkMotion.enter,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = 1;
    } else {
      _motion.forward();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _motion,
    builder: (context, child) {
      final t = KkMotion.standard.transform(_motion.value);
      return Opacity(
        opacity: t,
        child: Transform.scale(
          scale: _LogoIntro.startScale + (1 - _LogoIntro.startScale) * t,
          child: child,
        ),
      );
    },
    child: widget.child,
  );
}

/// Parmak izi simgesinin yavaş nefesi (madde 4.2): ölçek 1 ↔ 1,06,
/// [KkMotion.breath]'te bir tur. Süren hareket kapalıyken çocuğu olduğu
/// gibi çizer.
class _Breathing extends StatefulWidget {
  const new({required this.enabled, required this.child});

  static const double depth = 0.06;

  final bool enabled;
  final Widget child;

  @override
  State<_Breathing> createState() => _BreathingState();
}

class _BreathingState extends State<_Breathing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
    vsync: this,
    duration: KkMotion.breath,
  );

  @override
  void initState() {
    super.initState();
    if (widget.enabled) _motion.repeat();
  }

  @override
  void didUpdateWidget(_Breathing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled && !_motion.isAnimating) {
      _motion.repeat();
    } else if (!widget.enabled) {
      _motion.stop();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled) return widget.child;
    return KeyedSubtree(
      key: LockScreen.breathKey,
      child: AnimatedBuilder(
        animation: _motion,
        builder: (context, child) => Transform.scale(
          scale:
              1 +
              _Breathing.depth *
                  (0.5 - 0.5 * math.cos(_motion.value * 2 * math.pi)),
          child: child,
        ),
        child: widget.child,
      ),
    );
  }
}
