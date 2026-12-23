import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/desktop_settings.dart';
import 'package:keykey/core/platform/platform_api.g.dart';
import 'package:keykey/features/autofill/application/browser_bridge.dart';
import 'package:keykey/features/autofill/data/quick_fill_choices.dart';
import 'package:keykey/features/autofill/domain/browser_frame.dart';
import 'package:keykey/features/autofill/domain/quick_fill_target.dart';
import 'package:keykey/features/lock/application/quick_fill_grace.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';

/// Seçim penceresindeki eylemler: Enter, Alt+U, Alt+P, Alt+K.
enum QuickFillAction { both, username, password, otp }

sealed class QuickFillState {
  const new();
}

final class QuickFillIdle extends QuickFillState {
  const new();
}

/// Seçim penceresi açık.
final class QuickFillActive extends QuickFillState {
  const new(this.target);

  final QuickFillTarget target;
}

/// Yazılamadı; pencere nedenini gösterir, Esc kapatır. Yeniden denemek
/// için kısayola yeniden basılır (hedef yeniden yakalanır).
final class QuickFillFailed extends QuickFillState {
  const new(this.target, this.reason);

  final QuickFillTarget target;
  final TypeResult reason;
}

/// Hedefte odaklı kutu görünmüyordu: seçim yazılmadı, kullanıcının kutuya
/// tıklayıp kısayola yeniden basması bekleniyor ([armedTimeout] boyunca).
/// Tasarım: `resources/docs/masaustu-doldurma.md`, "Kutuyu göremeyince:
/// ikinci basış".
final class QuickFillArmed extends QuickFillState {
  const new(this.target, this.item, this.action, this.otpCode);

  final QuickFillTarget target;
  final LoginItem item;
  final QuickFillAction action;
  final String otpCode;
}

/// Bekleyen seçimin en uzun ömrü.
const armedTimeout = Duration(minutes: 1);

/// Yazılacak parçalar. Boş alan atlanır, araya Tab da girmez; KeyKey
/// hiçbir zaman Enter'a basmaz. Enter ([QuickFillAction.both]) odaklı
/// kutuya göre seçer: parola kutusunda yalnızca parola, yakınında parola
/// kutusu olmayan düz kutuda (kademeli girişin ilk sayfası) yalnızca
/// kullanıcı adı; parola böylece bir e-posta sayfasına düşmez.
List<QuickFillStep> stepsFor(
  LoginContent content,
  QuickFillAction action, {
  QuickFillField field = QuickFillField.unknown,
}) {
  final user = content.username.isNotEmpty;
  final pass = content.password.isNotEmpty;
  return switch (action) {
    QuickFillAction.both when field == QuickFillField.password => [
      if (pass) QuickFillStep.password,
    ],
    QuickFillAction.both when field == QuickFillField.usernameOnly => [
      if (user) QuickFillStep.username,
    ],
    QuickFillAction.both => [
      if (user) QuickFillStep.username,
      if (user && pass) QuickFillStep.tab,
      if (pass) QuickFillStep.password,
    ],
    QuickFillAction.username => [if (user) QuickFillStep.username],
    QuickFillAction.password => [if (pass) QuickFillStep.password],
    QuickFillAction.otp => [QuickFillStep.text],
  };
}

final quickFillControllerProvider =
    NotifierProvider<QuickFillController, QuickFillState>(
      QuickFillController.new,
    );

/// Tuş vuruşu olarak yazılacak metin: denetim karakterleri (U+0000-U+001F,
/// U+007F) atılır. İçe aktarılmış bir kayıttaki satır sonu Enter olur,
/// formu erken gönderirdi; KeyKey Enter'a basmaz.
String typeable(String text) =>
    text.replaceAll(RegExp('[\u0000-\u001F\u007F]'), '');

/// Kısayolla doldurmanın akışı. Tasarım: `resources/docs/
/// masaustu-doldurma.md`, "Seçim penceresi" ve "Yazma".
final class QuickFillController extends Notifier<QuickFillState> {
  @override
  QuickFillState build() {
    final bridge = ref.watch(desktopBridgeProvider);
    if (bridge == null) return const QuickFillIdle();
    final subscriptions = [
      bridge.hotkeys.listen(_onHotkey),
      bridge.focusLost.listen((_) => unawaited(_onFocusLost())),
    ];
    ref
      ..onDispose(() {
        _armedTimer?.cancel();
        for (final s in subscriptions) {
          unawaited(s.cancel());
        }
      })
      ..listen(vaultControllerProvider, (previous, next) {
        if (previous is VaultOpen && next is! VaultOpen) unawaited(cancel());
        // Kilit kısayolun penceresinde açıldı: 2 dakika başlar.
        if (previous is! VaultOpen &&
            next is VaultOpen &&
            state is QuickFillActive) {
          ref.read(quickFillGraceProvider.notifier).start();
        }
      });
    return const QuickFillIdle();
  }

  DesktopApi? get _api => ref.read(desktopBridgeProvider)?.api;

  // Her kısayol ve iptal yeni bir oturum açar; beklerken oturumu değişen
  // doldurma yarıda kalır (Esc, kilit). Aynı anda tek doldurma.
  int _session = 0;
  bool _typing = false;
  Timer? _armedTimer;

  Completer<void>? _keystrokes;

  /// Tuş vuruşları yazılıyorsa bitişi, yoksa `null`. Gizleme kilidi bunu
  /// bekler: C++ yazmadan önce pencereyi gizler, o an gelen kilit yazmayı
  /// keserdi.
  Future<void>? get typingDone => _keystrokes?.future;

  void _onHotkey(QuickFillTarget target) {
    final current = state;
    if (current is QuickFillArmed) {
      _armedTimer?.cancel();
      // Aynı hedef: seçim penceresi açılmadan yazılır. Başka bir program:
      // bekleyen seçim atılır, parola oraya asla yazılmaz.
      if (current.target.choiceKey == target.choiceKey) {
        unawaited(_fillArmed(current, target));
        return;
      }
      state = const QuickFillIdle();
    }
    if (state is! QuickFillIdle) return;
    final session = ++_session;
    // Zen eklentisi bağlıysa site ve kutu ondan öğrenilir.
    if (_extensionBrowsers.contains(target.exeName) &&
        ref.read(browserBridgeProvider).connected) {
      unawaited(_openWithBrowserFocus(target, session));
      return;
    }
    _open(target);
  }

  /// Eklentinin çalıştığı tarayıcılar (Zen, Firefox tabanı).
  static const _extensionBrowsers = {'zen.exe', 'firefox.exe'};

  Future<void> _openWithBrowserFocus(
    QuickFillTarget target,
    int session,
  ) async {
    final focus = await ref.read(browserBridgeProvider.notifier).focusedFrame();
    if (session != _session || state is! QuickFillIdle) return;
    _open(focus == null ? target : target.withFrame(focus.frame, focus.field));
  }

  void _open(QuickFillTarget target, {bool biometricTried = false}) {
    _biometricJustTried = biometricTried;
    state = QuickFillActive(target);
    unawaited(_api?.enterQuickFill());
  }

  /// Eklentinin listesinden "Başka bir kayıt seç", "KeyKey ile doldur" ya
  /// da "açmak için tıkla": seçim penceresi bu çerçeve için açılır.
  /// [biometricTried]: Hello pencere açılmadan hemen önce soruldu ve
  /// geçilmedi; kilit ekranı onu yeniden sormaz, ana parolayı bekler.
  void openForFrame(
    BrowserFrame frame,
    QuickFillField field, {
    bool biometricTried = false,
  }) {
    if (state is QuickFillActive || state is QuickFillArmed) return;
    _armedTimer?.cancel();
    _session++;
    _open(
      QuickFillTarget.forFrame(frame, field),
      biometricTried: biometricTried,
    );
  }

  /// Bu pencere açılmadan hemen önce Hello soruldu (bkz. [openForFrame]).
  /// Pencere kapanınca (Esc, doldurma) geçerliliği biter: sonraki "Aç"
  /// Hello'yu yeniden sorar.
  bool get biometricJustTried =>
      _biometricJustTried && state is QuickFillActive;
  bool _biometricJustTried = false;

  /// Eklentinin listesinden doldurulan kayıt, o sitenin son seçimi olur.
  Future<void> rememberWebChoice(WebOrigin origin, Uint8List itemId) async {
    final vault = ref.read(vaultControllerProvider);
    final choices = ref.read(quickFillChoicesProvider);
    if (vault is! VaultOpen || choices == null) return;
    await choices.remember(vault.session, webChoiceKey(origin), itemId);
  }

  /// Esc, pencerenin dışına tıklama ya da kilit: hiçbir şey yazılmaz.
  /// Süren yazmayı da durdurur: C++ tarafı `exitQuickFill`'de bir sonraki
  /// karakterden önce keser.
  Future<void> cancel() async {
    if (state is QuickFillIdle) return;
    _armedTimer?.cancel();
    _session++;
    state = const QuickFillIdle();
    await _api?.exitQuickFill();
  }

  /// Kip açıkken odak başka programa geçti. Bekleyen seçim varken bu,
  /// kullanıcının kutuya tıklamasıdır: pencere kapanır, seçim bekler.
  Future<void> _onFocusLost() async {
    if (state is QuickFillArmed) {
      await _api?.exitQuickFill();
      return;
    }
    await cancel();
  }

  /// [otpCode] yalnızca [QuickFillAction.otp] için.
  Future<void> fill(
    LoginItem item,
    QuickFillAction action, {
    String otpCode = '',
  }) async {
    final current = state;
    final api = _api;
    if (current is! QuickFillActive || api == null || _typing) return;
    final steps = stepsFor(item.content, action, field: current.target.field);
    if (steps.isEmpty) return;
    final session = _session;
    bool stillCurrent() =>
        session == _session &&
        ref.read(vaultControllerProvider) is VaultOpen &&
        identical(state, current);
    _typing = true;
    try {
      final vault = ref.read(vaultControllerProvider);
      final choices = ref.read(quickFillChoicesProvider);
      if (vault is VaultOpen && choices != null) {
        await choices.remember(
          vault.session,
          current.target.choiceKey,
          item.id,
        );
      }
      if (!stillCurrent()) return;
      // Kasa zaten açıksa süre ilk kısayol doldurmasından başlar.
      ref.read(quickFillGraceProvider.notifier).start();
      if (!current.target.focusKnown && current.target.frame == null) {
        _arm(QuickFillArmed(current.target, item, action, otpCode));
        return;
      }
      await _type(api, current, item.content, steps, otpCode, stillCurrent);
    } finally {
      _typing = false;
    }
  }

  void _arm(QuickFillArmed armed) {
    state = armed;
    _armedTimer?.cancel();
    _armedTimer = Timer(armedTimeout, () {
      if (!identical(state, armed)) return;
      state = const QuickFillIdle();
      unawaited(_api?.exitQuickFill());
    });
  }

  /// İkinci basış: bekleyen seçim, seçim penceresi açılmadan yazılır.
  Future<void> _fillArmed(QuickFillArmed armed, QuickFillTarget target) async {
    final api = _api;
    // İkinci basışta kutu artık görünüyor olabilir: o anki kutuya göre.
    final steps = stepsFor(
      armed.item.content,
      armed.action,
      field: target.field,
    );
    if (api == null || _typing || steps.isEmpty) {
      state = const QuickFillIdle();
      return;
    }
    final session = ++_session;
    final active = QuickFillActive(target);
    state = active;
    bool stillCurrent() =>
        session == _session &&
        ref.read(vaultControllerProvider) is VaultOpen &&
        identical(state, active);
    _typing = true;
    try {
      await _type(
        api,
        active,
        armed.item.content,
        steps,
        armed.otpCode,
        stillCurrent,
      );
    } finally {
      _typing = false;
    }
  }

  Future<void> _type(
    DesktopApi api,
    QuickFillActive current,
    LoginContent content,
    List<QuickFillStep> steps,
    String otpCode,
    bool Function() stillCurrent,
  ) async {
    if (current.target.frame case final frame?) {
      // Eklentiyle: pencere kapanır, kutular sayfada doldurulur.
      await api.exitQuickFill();
      final result = await ref
          .read(browserBridgeProvider.notifier)
          .fill(frame, content, steps, text: otpCode);
      if (!stillCurrent()) return;
      if (result == TypeResult.ok) {
        state = const QuickFillIdle();
        return;
      }
      state = QuickFillFailed(current.target, result);
      await api.enterQuickFill();
      return;
    }
    final speed =
        ref.read(desktopSettingsProvider).value?.typingSpeed ??
        TypingSpeed.fast;
    final keystrokes = _keystrokes = Completer<void>();
    final TypeResult result;
    try {
      result = await api.type(
        TypeRequest(
          steps: steps,
          username: typeable(content.username),
          password: typeable(content.password),
          text: typeable(otpCode),
          charDelayMillis: speed.charDelay.inMilliseconds,
        ),
      );
    } finally {
      _keystrokes = null;
      keystrokes.complete();
    }
    // Yazarken Esc ya da kilit: geç gelen sonuç pencereyi açmaz.
    if (!stillCurrent()) return;
    if (result == TypeResult.ok) {
      state = const QuickFillIdle();
      return;
    }
    state = QuickFillFailed(current.target, result);
    await api.enterQuickFill();
  }

  /// Bu hedefte son seçilen kayıt. Kasada artık olmayan kimlik depodan
  /// düşer.
  Future<Uint8List?> lastChoice(
    QuickFillTarget target,
    Iterable<LoginItem> items,
  ) async {
    final vault = ref.read(vaultControllerProvider);
    final choices = ref.read(quickFillChoicesProvider);
    if (vault is! VaultOpen || choices == null) return null;
    final id = await choices.lastFor(vault.session, target.choiceKey);
    if (id == null) return null;
    if (items.any((item) => listEquals(item.id, id))) return id;
    await choices.forgetLogin(vault.session, id);
    return null;
  }
}
