import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/core/platform/platform_api.g.dart',
    dartPackageName: 'keykey',
    kotlinOut:
        'android/app/src/main/kotlin/io/github/aaudraa/keykey/PlatformApi.g.kt',
    kotlinOptions: KotlinOptions(package: 'io.github.aaudraa.keykey'),
    cppHeaderOut: 'windows/runner/platform_api.g.h',
    cppSourceOut: 'windows/runner/platform_api.g.cpp',
    cppOptions: CppOptions(namespace: 'keykey'),
  ),
)
/// Cihazın güçlü biyometri durumu.
enum BiometricAvailability { available, noHardware, notEnrolled, unavailable }

/// Parmak izi işleminin sonucu.
enum BiometricStatus { success, cancelled, lockedOut, invalidated, failed }

class BiometricPromptTexts {
  BiometricPromptTexts({required this.title, required this.negativeButton});

  String title;
  String negativeButton;
}

class BiometricWrapResult {
  BiometricWrapResult({required this.status, this.iv, this.cipherText});

  BiometricStatus status;
  Uint8List? iv;
  Uint8List? cipherText;
}

class BiometricUnwrapResult {
  BiometricUnwrapResult({required this.status, this.plainText});

  BiometricStatus status;
  Uint8List? plainText;
}

/// Kasa anahtarını Keystore'daki biyometriye bağlı anahtarla sarar ve açar.
///
/// Kurallar güvenlik tasarımı belgesinin Biyometri bölümündedir.
@HostApi()
abstract class BiometricApi {
  BiometricAvailability availability();

  /// Yeni Keystore anahtarı üretir ve parmak izi doğrulamasıyla sarar.
  @async
  BiometricWrapResult wrap(
    Uint8List plainText,
    Uint8List associatedData,
    BiometricPromptTexts texts,
  );

  @async
  BiometricUnwrapResult unwrap(
    Uint8List iv,
    Uint8List cipherText,
    Uint8List associatedData,
    BiometricPromptTexts texts,
  );

  void deleteKey();
}

/// Hassas metni panoya kopyalar ve süre dolunca temizler.
///
/// Kurallar ve sınırlar güvenlik tasarımı belgesinin Pano bölümündedir.
@HostApi()
abstract class ClipboardApi {
  void copySensitive(String text, int clearAfterMillis);

  /// Panodaki görsel, PNG olarak; görsel yoksa `null`. Yalnızca Windows'ta
  /// (panodan QR); Android her zaman `null` döner.
  Uint8List? readImagePng();

  /// Son [readImagePng]'nin okuduğu görsel panoda hâlâ duruyorsa panoyu
  /// temizler: QR'daki 2FA anahtarı panoda ve pano geçmişinde kalmasın.
  /// Kullanıcı bu arada başka bir şey kopyaladıysa dokunmaz. Android'de
  /// bir şey yapmaz.
  void clearReadImage();
}

/// Başka uygulamaların şifreli dışa aktarma dosyalarını açmak için AES-GCM.
///
/// Kasanın şifrelemesinde kullanılmaz. Kurallar güvenlik tasarımı belgesinin
/// İçe aktarma bölümündedir.
@HostApi()
abstract class ImportCryptoApi {
  /// AES-256-GCM, 128 bitlik etiket şifreli metnin sonundadır. Etiket
  /// doğrulanmazsa `null` döner.
  Uint8List? aesGcmDecrypt(
    Uint8List key,
    Uint8List nonce,
    Uint8List cipherTextWithTag,
  );

  /// KeePass AES-KDF: [key] (32 bayt), [seed] anahtarıyla AES-256-ECB'den
  /// [rounds] kez geçer; dönen değer sonucun SHA-256'sı. Donanım hızlandırmalı
  /// AES; arka plan iş parçacığında.
  @TaskQueue(type: TaskQueueType.serialBackgroundThread)
  Uint8List kdbxAesKdf(Uint8List key, Uint8List seed, int rounds);

  /// Argon2 başvuru uygulaması (C), 32 baytlık çıktı. [type] 0 Argon2d,
  /// 2 Argon2id. Bellek ayrılamazsa `out-of-memory`, başka hata `failed`
  /// koduyla hata. Arka plan iş parçacığında.
  @TaskQueue(type: TaskQueueType.serialBackgroundThread)
  Uint8List kdbxArgon2(
    int type,
    Uint8List password,
    Uint8List salt,
    int iterations,
    int memoryKiB,
    int parallelism,
    int version,
    Uint8List? secret,
    Uint8List? associatedData,
  );
}

/// Uygulamanın manifestinde `autoVerify` ile bildirdiği bir `https` alan
/// adı. [verified] yalnızca sistem alan adını doğruladıysa
/// (`DOMAIN_STATE_VERIFIED`) doğrudur. Joker `*.` ile başlar.
class AppDomain {
  AppDomain({required this.host, required this.verified});

  String host;
  bool verified;
}

/// Kullanıcının forma yazıp kaydetmeyi onayladığı değerler.
class AutofillSaveValues {
  AutofillSaveValues({required this.username, required this.password});

  String username;
  String password;
}

/// Doldurma ekranını açan isteğin, kasaya bakmadan bilinen özeti.
///
/// Kurallar güvenlik tasarımı belgesinin Otomatik doldurma bölümündedir.
class AutofillRequestInfo {
  AutofillRequestInfo({
    required this.packageName,
    required this.appLabel,
    required this.certsSha256,
    required this.webDomain,
    required this.webScheme,
    required this.untrustedWebDomain,
    required this.inWebView,
    required this.hasUsernameField,
    required this.hasPasswordField,
    required this.forCard,
    required this.cardFieldCount,
    this.tappedCardField,
    this.save,
  });

  /// Formu gösteren uygulama. Tarayıcıysa tarayıcının kendisi.
  String packageName;
  String? appLabel;

  /// Uygulamanın imza sertifikalarının SHA-256 özetleri, küçük harf
  /// onaltılık. Okunamadıysa boştur.
  List<String> certsSha256;

  /// Sayfanın alan adı; yalnızca güvenilen bir tarayıcıdan geldiyse dolu.
  String? webDomain;
  String? webScheme;

  /// Tarayıcı olmayan bir uygulamanın formu web alan adı bildiriyor
  /// (WebView). Eşleştirmede kullanılmaz, yalnızca uyarıda gösterilir.
  String? untrustedWebDomain;

  /// Tarayıcı olmayan bir uygulamanın formu bir web sayfasında (WebView).
  /// Bazı WebView sürümleri alan adını bildirmediği için ayrıca tutulur.
  bool inWebView;

  bool hasUsernameField;
  bool hasPasswordField;

  /// Ekran "KeyKey ile kart doldur" önerisinden açıldı: kart listesi
  /// gösterilir, değerler [AutofillApi.fillCard] ile verilir.
  bool forCard;

  /// Adsız kart formundaki geniş kutu sayısı; adsız kart hedefi yoksa 0.
  int cardFieldCount;

  /// Adsız kart formunda kullanıcının dokunduğu geniş kutunun yukarıdan
  /// 0'dan başlayan sırası; hedefsiz istekte `null`.
  int? tappedCardField;

  /// Ekran kaydetmek için açıldıysa formdaki değerler; doldurmada `null`.
  AutofillSaveValues? save;
}

/// Adsız kart formunda kullanıcının dokunduğu kutu için seçimi.
enum CardFieldChoice { number, holder }

/// Forma doldurulacak kart değerleri. PIN burada yok: hiçbir alana
/// doldurulmaz. [expYear] dört hanelidir.
class CardFillValues {
  CardFillValues({
    required this.number,
    required this.cardholder,
    required this.expMonth,
    required this.expYear,
    required this.securityCode,
  });

  String number;
  String cardholder;
  int? expMonth;
  int? expYear;
  String securityCode;
}

/// Otomatik doldurma ekranının Kotlin tarafı.
@HostApi()
abstract class AutofillApi {
  /// Ekranı açan istek. Ekran bir istekle açılmadıysa `null`.
  AutofillRequestInfo? currentRequest();

  /// Kayıtların uygulamaya bağlanabilmesi için verilen paketin imzası
  /// kayıttaki özetlerin hepsiyle tutuyor mu. İmza geçmişi de kabul edilir.
  bool hasSigningCertificates(String packageName, List<String> certsSha256);

  /// [packageName]'in bildirdiği alan adları ve sistemin doğrulama durumu
  /// (Android 12+). Daha eski sürümde ya da okunamazsa boş.
  List<AppDomain> appDomains(String packageName);

  /// Değerleri forma verir, [notice] bildirimini gösterir ve ekranı kapatır.
  void fill(String username, String password, String notice);

  /// Kart değerlerini her alanın türüne göre biçimleyip forma verir,
  /// [notice] bildirimini gösterir ve ekranı kapatır. Ekran kart isteğiyle
  /// açılmadıysa ya da doldurulacak alan kalmadıysa hiçbir şey doldurmadan
  /// kapanır. Hedefli adsız kart isteğinde [field] seçimi zorunludur;
  /// [otherField] verilirse öteki değer (numara seçildiyse kart sahibi, isim
  /// seçildiyse numara) o 0'dan başlayan geniş kutu sırasına da yazılır,
  /// `null` ise yalnızca dokunulan kutu dolar.
  void fillCard(
    CardFillValues values,
    String notice,
    CardFieldChoice? field,
    int? otherField,
  );

  /// Hiçbir şey doldurmadan ekranı kapatır. Kaydetme bitince de kullanılır.
  void cancel();

  /// İsteğin uygulamasını "önerilmeyen uygulamalar" listesine ekler, [notice]
  /// bildirimini gösterir ve hiçbir şey doldurmadan ekranı kapatır. Ekran
  /// bir istekle açılmadıysa yalnızca kapatır.
  void blockCurrentApp(String notice);
}

/// Telefondaki uygulamalar hakkında görünüşe yönelik bilgiler.
@HostApi()
abstract class AppPackagesApi {
  /// Uygulamanın simgesi, [sizePx] boyutunda PNG. Uygulama yoksa ya da
  /// KeyKey onu göremiyorsa (ana ekranda simgesi yok) `null`.
  Uint8List? appIcon(String packageName, int sizePx);

  /// Kayda konacak simge: [sizePx] boyutunda, küçük olsun diye kayıplı
  /// WebP. Uygulama yoksa `null`. Windows'ta her zaman `null`.
  Uint8List? appIconWebp(String packageName, int sizePx);

  /// KeyKey'in sürüm adı.
  String versionName();

  /// Telefonun modeli (`Build.MODEL`); senkron cihaz listesinde gösterilir.
  String deviceModel();
}

/// Web sayfasını sistemin tarayıcısında açar. Sayfayı KeyKey indirmez;
/// adres yalnızca kullanıcı dokununca tarayıcıya devredilir.
@HostApi()
abstract class WebLinkApi {
  /// Yalnızca http ve https adresleri açılır. Açacak uygulama yoksa ya da
  /// adres web sayfası değilse `false`.
  bool openWebPage(String url);
}

/// Ana uygulamanın otomatik doldurma kurulumu durumu.
class AutofillSetupStatus {
  AutofillSetupStatus({
    required this.supported,
    required this.enabled,
    required this.passkeysSupported,
    this.chromeMajorVersion,
  });

  /// Cihaz otomatik doldurmayı destekliyor.
  bool supported;

  /// Seçili otomatik doldurma servisi KeyKey.
  bool enabled;

  /// Kurulu Chrome'un ana sürümü; Chrome yoksa `null`.
  int? chromeMajorVersion;

  /// KeyKey bu cihazda passkey sağlayıcısı olabilir (Android 14+).
  bool passkeysSupported;
}

/// Kullanıcının "Bu uygulamada önerme" dediği uygulama. [label] okunamadıysa
/// `null`.
class BlockedApp {
  BlockedApp({required this.packageName, this.label});

  String packageName;
  String? label;
}

/// Kurulum ekranının Kotlin tarafı: durum ve ayarlara doğrudan geçiş.
@HostApi()
abstract class AutofillSetupApi {
  AutofillSetupStatus status();

  /// Sistemin otomatik doldurma servisi seçimini açar. Açılamazsa `false`.
  bool openAutofillSettings();

  /// Chrome'un otomatik doldurma ayarını açar. Açılamazsa `false`.
  bool openChromeAutofillSettings();

  /// Sistemin passkey sağlayıcısı seçimini açar. Açılamazsa `false`.
  bool openCredentialProviderSettings();

  /// Önerilmeyen uygulamalar, adlarına göre sıralı.
  List<BlockedApp> blockedApps();

  /// Uygulamayı listeden çıkarır; KeyKey orada yine önerir.
  void unblockApp(String packageName);
}

/// Belge kaydetmenin veya açmanın sonucu.
enum DocumentStatus {
  /// İşlem tamamlandı.
  done,

  /// Kullanıcı seçiciden vazgeçti.
  cancelled,

  /// Seçilen dosya izin verilen boyuttan büyük.
  tooLarge,

  /// Yazma, okuma veya doğrulama başarısız oldu.
  failed,
}

/// Belge seçicinin sonucu. Açmada [bytes] yalnızca [status] `done` ise
/// doludur.
class DocumentResult {
  DocumentResult({required this.status, this.bytes});

  DocumentStatus status;
  Uint8List? bytes;
}

/// Android'in belge oluşturma ve açma ekranları (Storage Access Framework).
///
/// Depolama izni gerekmez; dosya uygulamanın klasörüne hiç yazılmaz.
@HostApi()
abstract class DocumentApi {
  /// Belge oluşturma ekranını açar, [bytes]'ı seçilen yere yazar, geri okuyup
  /// karşılaştırır. Tutmazsa yarım dosyayı silmeyi dener ve `failed` döner.
  @async
  DocumentResult save(String suggestedName, String mimeType, Uint8List bytes);

  /// Belge açma ekranını açar ve seçilen dosyayı okur. [maxBytes]'tan büyükse
  /// okumadan `tooLarge` döner.
  @async
  DocumentResult open(List<String> mimeTypes, int maxBytes);
}

/// Klasör seçmenin sonucu.
enum FolderPickStatus {
  /// Klasör seçildi ve kalıcı izin alındı.
  done,

  /// Kullanıcı seçiciden vazgeçti.
  cancelled,

  /// Seçici açılamadı veya kalıcı izin alınamadı.
  failed,
}

/// Klasör seçicinin sonucu. [uri] ve [name] yalnızca [status] `done` ise
/// doludur.
class FolderPickResult {
  FolderPickResult({required this.status, this.uri, this.name});

  FolderPickStatus status;
  String? uri;
  String? name;
}

/// Otomatik yedeğin klasörü (Storage Access Framework, klasör ağacı).
///
/// Depolama izni gerekmez. Klasöre yalnızca kullanıcının seçtiği ağaç için
/// alınan kalıcı izinle yazılır.
@HostApi()
abstract class BackupFolderApi {
  /// Klasör seçiciyi açar ve seçilen klasör için kalıcı okuma ve yazma izni
  /// alır.
  @async
  FolderPickResult pick();

  /// Bu cihazda [folderUri] için kalıcı okuma ve yazma izni var mı.
  bool hasAccess(String folderUri);

  /// Klasördeki dosyaların adları; klasöre erişilemiyorsa `null`.
  @async
  List<String>? list(String folderUri);

  /// Klasörde [name] adıyla yeni bir dosya açar, [bytes]'ı yazar, geri okuyup
  /// karşılaştırır. Tutmazsa yeni dosyayı silmeyi dener ve `false` döner.
  @async
  bool write(String folderUri, String name, String mimeType, Uint8List bytes);

  /// Klasörde adı [names] içinde olan dosyaları siler; silineni sayar.
  @async
  int delete(String folderUri, List<String> names);

  /// [folderUri] için alınan kalıcı izni bırakır.
  void release(String folderUri);
}

/// Passkey'in P-256 anahtar çifti: PKCS#8 DER özel anahtar ve açık noktanın
/// 32'şer baytlık koordinatları.
class PasskeyKeyPair {
  PasskeyKeyPair({required this.privateKey, required this.x, required this.y});

  Uint8List privateKey;
  Uint8List x;
  Uint8List y;
}

/// Passkey kriptosu, Android'in kendi sağlayıcısıyla. Anahtar Android
/// Keystore'da değil kasada durur; Kotlin'e gelen özel anahtar baytları
/// kullanıldıktan sonra sıfırlanır.
@HostApi()
abstract class PasskeyCryptoApi {
  /// Yeni bir P-256 anahtar çifti.
  PasskeyKeyPair generate();

  /// `SHA256withECDSA`, DER imza.
  Uint8List sign(Uint8List privateKey, Uint8List data);
}

/// Passkey penceresini açan istek; kasaya bakmadan bilinenler.
class PasskeyRequestInfo {
  PasskeyRequestInfo({
    required this.kind,
    required this.requestJson,
    required this.packageName,
    required this.certsSha256,
    required this.appLabel,
    required this.browserOrigin,
    required this.clientDataHash,
  });

  /// `create` ya da `get`.
  String kind;

  /// Credential Manager'ın verdiği WebAuthn seçenekleri.
  String requestJson;
  String packageName;

  /// Küçük harfli onaltılık SHA-256 özetleri; okunamadıysa boş.
  List<String> certsSha256;
  String? appLabel;

  /// Güvenilen tarayıcının bildirdiği origin; uygulamada `null`.
  String? browserOrigin;

  /// Tarayıcının verdiği clientDataJSON özeti.
  Uint8List? clientDataHash;
}

/// Kasa açılınca hesaplanan, kullanıcının seçmesini bekleyen bir giriş
/// yanıtı.
class PasskeyAssertion {
  PasskeyAssertion({
    required this.credentialId,
    required this.userName,
    required this.displayName,
    required this.responseJson,
  });

  /// base64url, dolgusuz.
  String credentialId;
  String userName;
  String displayName;
  String responseJson;
}

/// Passkey penceresi ile `PasskeyActivity` arasındaki köprü.
@HostApi()
abstract class PasskeyApi {
  PasskeyRequestInfo? request();

  /// Otomatik doldurmadaki gibi: paketin imzası özetlerin hepsiyle tutuyor mu.
  bool hasSigningCertificates(String packageName, List<String> certsSha256);

  /// Otomatik doldurmadaki gibi: paketin bildirdiği alan adları (Android 12+).
  List<AppDomain> appDomains(String packageName);

  /// Oluşturma bitti; yanıt `RegistrationResponseJSON`.
  void finishCreate(String responseJson);

  /// Kilit açıldı; sistem bu hesapları gösterir. Boşsa "passkey yok".
  void finishGet(List<PasskeyAssertion> assertions);

  /// İstek reddedildi: `invalidRequest`, `unsupportedAlgorithm`,
  /// `alreadyExists`, `rpIdMismatch`.
  void fail(String error);

  void cancel();
}

/// Google Drive yetkilendirmesinin sonucu.
enum DriveAuthStatus {
  /// Erişim izni alındı; [DriveAuthResult.token] dolu.
  ok,

  /// Google'ın izin ekranı gerekiyor ama istek etkileşimsizdi.
  consentRequired,

  /// Kullanıcı hesap seçiciden ya da izin ekranından vazgeçti.
  cancelled,

  /// Google Play hizmetleri yok ya da kullanılamıyor.
  unavailable,

  /// Başka bir hata; ayrıntısı Dart'a taşınmaz.
  failed,
}

/// [token] yalnızca [status] `ok` ise doludur.
class DriveAuthResult {
  DriveAuthResult({required this.status, this.token});

  DriveAuthStatus status;
  String? token;
}

/// Google Drive senkronu için Google yetkilendirmesi (`AuthorizationClient`,
/// tek kapsam `drive.appdata`). Tasarım: `resources/docs/google-drive.md`.
///
/// Hesap seçici ve izin ekranı ayrı etkinlik açar; çağıran, kasanın arka
/// planda kilitlenmemesi için onları `ExternalActivityGate` içinde yürütür.
/// Erişim izni hiçbir yere yazılmaz.
@HostApi()
abstract class DriveAuthApi {
  /// Google Play hizmetleri var ve kullanılabilir mi.
  bool isAvailable();

  /// Android'in hesap seçicisini (yalnızca Google hesapları) açar. Seçilen
  /// hesabın e-postası; vazgeçilirse ya da açılamazsa `null`.
  @async
  String? chooseAccount();

  /// [account] için erişim izni ister. İzin ekranı gerekiyorsa yalnızca
  /// [interactive] iken açılır, değilse `consentRequired` döner.
  @async
  DriveAuthResult authorize(String account, bool interactive);

  /// Drive'ın reddettiği izni Android'in önbelleğinden atar.
  @async
  void clearToken(String token);
}

/// Windows penceresinin koruması. Tasarım: `resources/docs/windows.md`,
/// "Ekran koruması".
@HostApi()
abstract class WindowApi {
  /// Pencere ekran görüntüsünde, kayıtta ve paylaşımda görünmez
  /// (`WDA_EXCLUDEFROMCAPTURE`). Varsayılan açık.
  void setCaptureProtection(bool enabled);

  /// Başlık çubuğunun rengi (Windows 11, `DWMWA_CAPTION_COLOR` ve
  /// `DWMWA_TEXT_COLOR`) ve koyu çerçeve. Renkler 0xAARRGGBB. Tasarım:
  /// `resources/docs/windows-gorunumu.md`, "Pencere".
  void setFrameColors(int caption, int text, bool dark);
}

/// Windows'un kasayı hemen kilitlemesi gereken olayları. Tasarım:
/// `resources/docs/windows.md`, "Kilit".
@FlutterApi()
abstract class WindowEventsApi {
  /// Windows oturumu kilitlendi (Win+L).
  void onSessionLocked();

  /// Ekran kapandı.
  void onDisplayOff();

  /// Bilgisayar uykuya geçiyor.
  void onSuspend();
}

/// Kısayola basıldığında öndeki pencere. Tasarım:
/// `resources/docs/masaustu-doldurma.md`, "Kısayol ve hedef".
class QuickFillTargetInfo {
  QuickFillTargetInfo({
    required this.exeName,
    required this.title,
    required this.focusKnown,
    required this.field,
  });

  /// Küçük harfli dosya adı (`steam.exe`).
  String exeName;
  String title;

  /// Kısayol anında odaklı kutu biliniyor mu (UI Automation). Bilinmiyorsa
  /// KeyKey körlemesine yazmaz, ikinci basışı bekler.
  bool focusKnown;

  /// Odaklı kutunun türü; Enter neyi yazacağını buna göre seçer.
  QuickFillField field;
}

/// Kısayol anında odaklı kutu (UI Automation, içeriği okunmadan).
enum QuickFillField {
  /// Bilinmiyor: kullanıcı adı, Tab ve parola.
  unknown,

  /// Parola kutusu (kademeli girişin ikinci sayfası): yalnızca parola.
  password,

  /// Düz kutu, yakınında görünür parola kutusu yok (kademeli girişin ilk
  /// sayfası): yalnızca kullanıcı adı.
  usernameOnly,

  /// Düz kutu ve yakınında parola kutusu: kullanıcı adı, Tab ve parola.
  usernameAndPassword,
}

/// Yazmanın sonucu.
enum TypeResult {
  ok,

  /// Ön pencere kısayoldan sonra değişti; hiçbir şey ya da yarısı yazıldı.
  windowChanged,

  /// Hedef yönetici olarak çalışıyor; Windows yazdırmaz (UIPI).
  elevated,

  /// Ctrl, Shift, Alt ya da Win 2 saniye içinde bırakılmadı.
  keysHeld,

  /// `SendInput` olayların hepsini göndermedi.
  blocked,
}

/// Yazılacak parçalar, sırayla.
enum QuickFillStep { username, tab, password, text }

class TypeRequest {
  TypeRequest({
    required this.steps,
    required this.username,
    required this.password,
    required this.text,
    required this.charDelayMillis,
  });

  List<QuickFillStep> steps;
  String username;
  String password;

  /// 2FA kodu gibi tek parça metin.
  String text;
  int charDelayMillis;
}

/// Windows masaüstü: kısayolla doldurma, bildirim alanı, başlangıç ve
/// güncelleme. Tasarım: `resources/docs/masaustu-doldurma.md`.
@HostApi()
abstract class DesktopApi {
  /// Genel kısayolu kaydeder (varsa eskisinin yerine). Windows kaydetmezse
  /// (başka program aynı kısayolu kaydetmiş) `false`.
  bool registerHotkey(int modifiers, int virtualKey);

  void unregisterHotkey();

  /// Pencere küçük, ortada ve en üstte açılır; önceki durumu saklanır.
  void enterQuickFill();

  /// Pencere kip öncesi durumuna döner.
  void exitQuickFill();

  /// Kipten çıkar, hedefi öne getirir ve yazar.
  @async
  TypeResult type(TypeRequest request);

  /// Bildirim alanı menüsünün metinleri.
  void setTrayTexts(String open, String lock, String quit);

  /// X pencereyi kapatmak yerine gizler.
  void setCloseToTray(bool enabled);

  void setRunAtStartup(bool enabled);

  bool isRunAtStartup();

  /// Microsoft Store (MSIX) paketinden mi çalışıyor.
  bool isPackaged();

  /// Ana pencereyi gösterir ve öne getirir (bildirim alanındaki "Aç" gibi).
  /// Zen'in kaydetme şeridinden "Düzenle" (Faz 9).
  void showMainWindow();

  /// KeyKey'in penceresi ekranda mı (gizli ya da simge durumunda değil).
  /// Kasa pencere gizliyken açılırsa (Zen eklentisinden Hello) kilit süresi
  /// buna göre kurulur.
  bool isWindowShown();

  /// Windows'un kullanıcıya bağlı şifrelemesi (DPAPI): kilitliyken Zen'e
  /// önerilecek site listesi. Yalnızca bu Windows kullanıcısı açabilir;
  /// bu kullanıcının programları sormadan açabilir. Hata: `null`.
  Uint8List? protectForUser(Uint8List data);

  /// [protectForUser]'ın tersi; başka kullanıcının ya da bozuk veri: `null`.
  Uint8List? unprotectForUser(Uint8List data);

  /// Kurucuyu sessiz başlatır ve uygulamayı kapatır.
  void launchInstallerAndExit(String path);

  /// Uygulamayı gerçekten kapatır (bildirim alanında kalmaz).
  void quit();

  /// Bilgisayarda son klavye ya da fare girdisinden beri geçen süre
  /// (`GetLastInputInfo`), milisaniye. Boşta kilidi bunu sorar.
  int idleMilliseconds();
}

@FlutterApi()
abstract class DesktopEventsApi {
  void onHotkey(QuickFillTargetInfo target);

  /// Kip açıkken odak başka bir programa geçti.
  void onQuickFillFocusLost();

  /// Kullanıcı pencereyi açtı: bildirim alanından "Aç", ikinci açılış ya
  /// da simge durumundan geri açma. Kasa kilitliyse Hello burada sorulur;
  /// kendiliğinden kilitlenince sorulmaz.
  void onShowRequested();

  /// Bildirim alanından "Kilitle".
  void onLockRequested();

  /// KeyKey penceresi gizlendi: X ile bildirim alanına, küçültülerek ya da
  /// kısayol kipi bitip pencere eski gizli hâline dönerek. Flutter'ın
  /// motoru `SW_HIDE`'ı `hidden` olarak bildirmez (yalnızca `inactive`);
  /// arka plan kilidi bu olaya da bağlıdır. Aynı gizleme için yaşam
  /// döngüsü de `hidden` diyebilir; Dart ikisini tek sayar.
  void onWindowHidden();
}

/// Zen eklentisi: yerel köprünün borusu. C++ yalnızca aktarır ve bağlananı
/// denetler; mesajları Dart yorumlar. Tasarım: `resources/docs/
/// tarayici-eklentisi.md`.
@HostApi()
abstract class BrowserApi {
  /// Boru sunucusunu başlatır; Zen'in köprüyü bulması için kayıt
  /// defterine yazar (yalnızca kurulum dosyası sürümünde ve köprü exe'si
  /// varsa). Başlatılamazsa `false`.
  bool start();

  /// [connection] bağlantısına bir JSON mesajı gönderir; bağlantı yoksa
  /// mesaj atılır.
  void send(int connection, String message);

  /// Öndeki pencere [connection]'ın köprüsünü başlatan tarayıcının mı.
  /// Listeden gelen doldurma isteği ancak öyleyse parolayı alır.
  bool isForeground(int connection);
}

@FlutterApi()
abstract class BrowserEventsApi {
  /// Köprü bağlandı ya da koptu.
  void onConnection(int connection, bool open);

  /// Köprüden gelen JSON mesajı (en çok 64 KB).
  void onMessage(int connection, String message);
}
