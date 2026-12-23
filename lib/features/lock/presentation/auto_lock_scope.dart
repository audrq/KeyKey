import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/desktop_settings.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/core/platform/window_events.dart';
import 'package:keykey/features/autofill/application/quick_fill_controller.dart';
import 'package:keykey/features/lock/application/external_activity_gate.dart';
import 'package:keykey/features/lock/application/lock_clock.dart';
import 'package:keykey/features/lock/application/quick_fill_grace.dart';
import 'package:keykey/features/lock/application/unlock_prompt.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/settings/application/settings_controller.dart';
import 'package:keykey/features/sync/application/sync_controller.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';

/// Kasayı arka plana geçince ve kullanılmadığında kilitler.
///
/// Kurallar güvenlik tasarımı belgesinin Otomatik kilit bölümündedir.
/// `inactive` kilitlemez, çünkü parmak izi penceresi ve sistem diyalogları da
/// onu tetikler. Ayarlarda bir bekleme süresi seçiliyse arka plan kilidi o
/// kadar bekler; süre iki saatle ([LockClock]) ölçülür.
class AutoLockScope extends ConsumerStatefulWidget {
  const new({
    required this.child,
    this.idleTimeout = const Duration(minutes: 5),
    super.key,
  });

  final Widget child;
  final Duration idleTimeout;

  /// Dokunma dışındaki kullanımı bildirir, örneğin klavyeyle yazmayı.
  ///
  /// Klavyeden gelen tuşlar uygulamaya dokunma olarak ulaşmaz, bu yüzden
  /// metin kutuları bunu çağırır.
  static void reportActivity(BuildContext context) {
    context.findAncestorStateOfType<_AutoLockScopeState>()?._restart();
  }

  @override
  ConsumerState<AutoLockScope> createState() => _AutoLockScopeState();
}

class _AutoLockScopeState extends ConsumerState<AutoLockScope>
    with WidgetsBindingObserver {
  Timer? _idleTimer;
  Timer? _backgroundTimer;
  StreamSubscription<WindowEvent>? _windowEvents;
  StreamSubscription<void>? _windowHidden;
  StreamSubscription<void>? _showRequested;

  /// Son dokunma ya da yazma; dönüşte dokunmama süresi buna göre denetlenir.
  LockInstant? _lastActivity;

  /// Arka plana geçiş anı ve o anki bekleme süresi. Kasa arka planda
  /// kilitlenmeden bekliyorsa dolu. `own`, beklemeyi kısayolun 2 dakikası
  /// uzattıysa ayarın kendi süresidir: pencere kısayol kipi dışında bu süre
  /// geçtikten sonra açılırsa kasa kilitlenir.
  ({LockInstant at, Duration delay, Duration? own})? _background;

  /// Gizleme bildirimlerinin sayısı: dönüş denetimi beklerken pencerenin
  /// yeniden gizlendiği bununla anlaşılır.
  int _hides = 0;

  LockClock get _clock => ref.read(lockClockProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_onKey);
    // Windows: oturum kilidi, ekranın kapanması ve uyku her ayarda hemen
    // kilitler (resources/docs/windows.md, "Kilit").
    _windowEvents = ref
        .read(windowEventsProvider)
        .events
        .listen((_) => _lock());
    // Windows: X pencereyi bildirim alanına gizler; Flutter'ın motoru bunu
    // `hidden` olarak bildirmez, C++ ayrıca haber verir.
    _windowHidden = ref
        .read(desktopBridgeProvider)
        ?.windowHidden
        .listen((_) => _onHidden());
    // Windows: "Aç". Simge menüsü odağı gizli pencerede bıraktıysa açılış
    // yeni bir `resumed` üretmez.
    _showRequested = ref.read(desktopBridgeProvider)?.showRequested.listen((_) {
      if (_background != null) unawaited(_onReturn());
    });
    _syncTimer(ref.read(vaultControllerProvider));
    // Hello'nun açılış isteği kasanın ilk açılışını görmeli (Windows).
    ref.read(startupUnlockPromptProvider);
  }

  @override
  void dispose() {
    _pointerCooldown?.cancel();
    _idleTimer?.cancel();
    _backgroundTimer?.cancel();
    unawaited(_windowEvents?.cancel());
    unawaited(_windowHidden?.cancel());
    unawaited(_showRequested?.cancel());
    HardwareKeyboard.instance.removeHandler(_onKey);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden || AppLifecycleState.paused:
        _onHidden();
      case AppLifecycleState.detached:
        _lock();
      case AppLifecycleState.resumed:
        unawaited(_onReturn());
      case AppLifecycleState.inactive:
        break;
    }
  }

  /// `resumed` ya da "Aç". Windows'ta gizli pencere de odak alır (simge
  /// menüsü) ve `resumed` gelir: pencere ekranda değilse dönüş sayılmaz,
  /// gizleme kilidi sürer.
  Future<void> _onReturn() async {
    final background = _background;
    final api = _desktop ? ref.read(desktopBridgeProvider)?.api : null;
    if (background != null && api != null) {
      // Süresi dolmuşsa pencereye bakmayı beklemeden kilitlenir.
      if (ref.read(quickFillControllerProvider.notifier).typingDone == null &&
          _clock.hasPassed(background.at, background.delay)) {
        _lock();
      } else {
        final hides = _hides;
        final bool shown;
        try {
          shown = await api.isWindowShown();
        } on Exception {
          return;
        }
        // Yanıt beklenirken yine gizlendiyse geç gelen "evet" eskidir.
        if (!mounted || !shown || hides != _hides) return;
      }
    }
    _returnFromBackground();
    // Kasa açık kaldıysa ve son eşitlemeden bir dakika geçtiyse eşitler.
    ref.read(syncControllerProvider.notifier).onResumed();
  }

  /// Uygulama arka plana geçti ya da pencere gizlendi. Aynı gizleme hem
  /// yaşam döngüsünden hem C++'tan gelebilir; ikincisi bir şey yapmaz.
  void _onHidden() {
    _hides++;
    // Dönerken de paused'dan hidden'a geçilir; bekleme zaten kurulu.
    if (_background != null) return;
    // KeyKey'in açtığı bir dosya seçicisi sürüyorsa kilit, seçicinin
    // kendi süre sınırına bırakılır. O sınırın zamanlayıcısı telefon
    // uyurken durur; an kaydedilir ki dönüşte iki saatle denetlensin.
    if (ref.read(externalActivityGateProvider)) {
      _background = (
        at: _clock.read(),
        delay: ExternalActivityGate.maxDuration,
        own: null,
      );
      return;
    }
    // Windows'ta süre seçiliyse (5-60 dakika) kasa gizlendikten o kadar
    // sonra kilitlenir, bilgisayar kullanılsa da (proje sahibi,
    // 2026-12-08); "KeyKey gizlenince"de "Arka planda kilitlenme" ayarı.
    // "Bilgisayar kilitlenince": gizlemek kilitlemez.
    if (_untilSystemLock) return;
    final own =
        _desktopLock?.idleLimit ??
        ref.read(settingsControllerProvider)?.backgroundLock.delay ??
        Duration.zero;
    var delay = own;
    // Kısayolla doldurmanın 2 dakikası (Windows): kalan süre ayardan
    // uzunsa kasa o kadar açık kalır.
    final grace = ref.read(quickFillGraceProvider.notifier);
    final extended = _desktop && grace.active && grace.remaining > delay;
    if (extended) delay = grace.remaining;
    if (ref.read(vaultControllerProvider) is! VaultOpen) {
      _lock();
      return;
    }
    _background = (at: _clock.read(), delay: delay, own: extended ? own : null);
    if (delay <= Duration.zero) {
      _lockHidden();
    } else {
      _backgroundTimer = Timer(delay, _lockHidden);
    }
  }

  /// Gizleme kilidinin vakti geldi. Kısayolun yazması sürüyorsa (Windows)
  /// yazma yarıda kesilmesin diye bitince uygulanır; bitiş hiç gelmezse
  /// [_maxTypingDelay] sonunda yine kilitlenir.
  void _lockHidden() {
    final typing = ref.read(quickFillControllerProvider.notifier).typingDone;
    final pending = _background;
    if (typing == null || pending == null) {
      _lock();
      return;
    }
    _backgroundTimer?.cancel();
    _backgroundTimer = Timer(_maxTypingDelay, _lock);
    unawaited(
      typing.then((_) {
        // Bu arada pencereye dönüldüyse ya da kilitlendiyse bekleme kalmaz.
        if (mounted && _background == pending) _lock();
      }),
    );
  }

  /// En uzun yazma bundan kısadır (karakter başına en çok 200 ms).
  static const _maxTypingDelay = Duration(minutes: 1);

  void _lock() {
    _backgroundTimer?.cancel();
    _backgroundTimer = null;
    _background = null;
    ref.read(vaultControllerProvider.notifier).lock();
  }

  /// Uygulama donmuşsa ya da telefon uyuduysa zamanlayıcılar geç kalır;
  /// süreler burada iki saatle yeniden denetlenir.
  void _returnFromBackground() {
    final background = _background;
    _background = null;
    _backgroundTimer?.cancel();
    _backgroundTimer = null;
    if (background == null) return;
    final clock = _clock;
    final lastActivity = _lastActivity;
    final own = background.own;
    if (clock.hasPassed(background.at, background.delay) ||
        // Bilgisayarın boşta süresi ölçülüyorsa (Windows) o yoklama karar
        // verir; KeyKey'e dokunulmaması bilgisayarın boşta olması değildir.
        (_systemIdleLimit == null &&
            !_untilSystemLock &&
            lastActivity != null &&
            clock.hasPassed(lastActivity, widget.idleTimeout)) ||
        // Süreyi kısayol uzattıysa yalnızca kısayol kipi pencereyi
        // açabilir; kullanıcı ana pencereyi açtıysa ayar geçerlidir.
        (own != null &&
            ref.read(quickFillControllerProvider) is QuickFillIdle &&
            (own <= Duration.zero || clock.hasPassed(background.at, own)))) {
      _lock();
      return;
    }
    // Bu arada doldurma ekranı bir parola eklemiş ya da değiştirmiş olabilir.
    if (ref.read(loginsControllerProvider.exists)) {
      unawaited(ref.read(loginsControllerProvider.notifier).reload());
    }
  }

  /// Kasa pencere gizliyken açıldıysa (Zen eklentisinden Windows Hello)
  /// gizlemenin kilit süresi şimdi kurulur; yoksa kasa bir sonraki
  /// gizlemeye kadar açık kalırdı.
  Future<void> _scheduleIfHidden() async {
    if (!_desktop || _background != null) return;
    final api = ref.read(desktopBridgeProvider)?.api;
    if (api == null) return;
    final bool shown;
    try {
      shown = await api.isWindowShown();
    } on Exception {
      return;
    }
    if (!mounted || shown || _background != null) return;
    if (ref.read(vaultControllerProvider) is! VaultOpen) return;
    _onHidden();
  }

  void _restart() => _syncTimer(ref.read(vaultControllerProvider));

  /// Sürekli gelen fare olayları için: zamanlayıcıyı hemen kurar, sonraki
  /// bir saniyedeki olayları biriktirip süre bitince bir kez daha kurar.
  /// Son hareket kaybolmaz; kilit hiçbir zaman erken gelmez.
  void _restartThrottled() {
    if (_pointerCooldown != null) {
      _pointerPending = true;
      return;
    }
    _restart();
    _pointerCooldown = Timer(_pointerThrottle, () {
      _pointerCooldown = null;
      if (_pointerPending && mounted) {
        _pointerPending = false;
        _restartThrottled();
      }
    });
  }

  Timer? _pointerCooldown;
  bool _pointerPending = false;
  static const _pointerThrottle = Duration(seconds: 1);

  /// Bilgisayarda donanım klavyesinden her tuş kullanım sayılır; tuş
  /// başkasına da gider. Android'de yalnızca dokunma ve yazma sayılır.
  bool _onKey(KeyEvent event) {
    if (_desktop) _restart();
    return false;
  }

  bool get _desktop => ref.read(platformCapabilitiesProvider).desktopLockRules;

  /// Windows'un otomatik kilit ayarı; telefonda, köprü yoksa (testler) ya
  /// da ayarlar henüz yüklenmediyse `null`.
  DesktopLock? get _desktopLock {
    if (!_desktop || ref.read(desktopBridgeProvider) == null) return null;
    return ref.read(desktopSettingsProvider).value?.lock;
  }

  /// Windows'ta pencere açıkken bilgisayar (yalnızca KeyKey değil) bu kadar
  /// boşta kalınca kilitlenir: süre kipinde ayarın süresi, "KeyKey
  /// gizlenince" kipinde [AutoLockScope.idleTimeout].
  /// `null` ise KeyKey'e dokunulmayan süre sayılır (telefon; ayarlar
  /// yüklenmeden sıkı olan kural).
  Duration? get _systemIdleLimit {
    final lock = _desktopLock;
    if (lock == null || lock == DesktopLock.untilSystemLock) return null;
    return lock.idleLimit ?? widget.idleTimeout;
  }

  /// Windows: yalnızca Win+L, ekran ve uyku kilitler.
  bool get _untilSystemLock => _desktopLock == DesktopLock.untilSystemLock;

  /// Boşta kilidinin yoklama aralığı: kilit en geç süre + bu kadar gecikir.
  static const _idlePoll = Duration(seconds: 30);

  Future<void> _checkSystemIdle() async {
    final limit = _systemIdleLimit;
    final bridge = ref.read(desktopBridgeProvider);
    if (limit == null || bridge == null) return;
    final idle = Duration(milliseconds: await bridge.api.idleMilliseconds());
    if (!mounted || idle < limit) return;
    ref.read(vaultControllerProvider.notifier).lock();
  }

  void _syncTimer(VaultStatus status) {
    _idleTimer?.cancel();
    _lastActivity = _clock.read();
    final systemIdle = _systemIdleLimit != null;
    _idleTimer = switch (status) {
      _ when _untilSystemLock => null,
      VaultOpen() || VaultRecovering() when systemIdle => Timer.periodic(
        _idlePoll,
        (_) => unawaited(_checkSystemIdle()),
      ),
      VaultOpen() || VaultRecovering() => Timer(
        widget.idleTimeout,
        () => ref.read(vaultControllerProvider.notifier).lock(),
      ),
      VaultNotSetUp() || VaultLocked() || VaultUnavailable() => null,
    };
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(vaultControllerProvider, (previous, status) {
      _syncTimer(status);
      if (previous is! VaultOpen && status is VaultOpen) {
        unawaited(_scheduleIfHidden());
      }
    });
    // Bekleme süresi arka plana geçerken hazır olsun: ayarlar kasa açılır
    // açılmaz yüklenir.
    ref.listen(settingsControllerProvider, (_, _) {});
    // Kilit ayarı değişince ya da yüklenince zamanlayıcı yeniden kurulur.
    ref.listen(
      desktopSettingsProvider.select((s) => s.value?.lock),
      (_, _) => _restart(),
    );
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _restart(),
      // Bilgisayarda fare hareketi ve tekerlek de kullanımdır. Fare saniyede
      // yüzlerce olay gönderir; zamanlayıcı en çok saniyede bir yeniden
      // kurulur (denetim, 2026-12-13). Kilit en çok bir saniye geç kalır.
      onPointerHover: (_) {
        if (_desktop) _restartThrottled();
      },
      onPointerSignal: (_) {
        if (_desktop) _restartThrottled();
      },
      child: widget.child,
    );
  }
}
