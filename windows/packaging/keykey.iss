; KeyKey'in GitHub'daki Windows kurucusu (Inno Setup 6).
; resources/scripts/windows-paketle.ps1 çalıştırır:
;   ISCC /DAppVersion=1.15.0 /DSourceDir=<Release klasörü> /DOutputDir=<çıktı> keykey.iss
; Yönetici izni istemez; kullanıcının kendi klasörüne kurar. Kaldırıcı
; yalnızca kurulum klasörünü siler: kasa ve ayarlar (%APPDATA%\aaudraa\KeyKey)
; kalır, kullanıcı isterse kendisi siler.

#ifndef AppVersion
  #error AppVersion verilmedi
#endif
#ifndef SourceDir
  #error SourceDir verilmedi
#endif
#ifndef OutputDir
  #define OutputDir "."
#endif
; Kurulu KeyKey'in kaydı (PrivilegesRequired=lowest: HKCU). AppId ile aynı.
#define UninstallKey "Software\Microsoft\Windows\CurrentVersion\Uninstall\{6F0B8E4C-3C1A-4E5B-9D2A-7B1C4A8E2F31}_is1"

[Setup]
; Kimlik sabit kalmalı: güncelleme kurulumu aynı kaydın üstüne yazar.
AppId={{6F0B8E4C-3C1A-4E5B-9D2A-7B1C4A8E2F31}
AppName=KeyKey
AppVersion={#AppVersion}
AppVerName=KeyKey {#AppVersion}
AppPublisher=aaudraa
AppPublisherURL=https://github.com/audrq/KeyKey
AppSupportURL=https://github.com/audrq/KeyKey/issues
AppUpdatesURL=https://github.com/audrq/KeyKey/releases
VersionInfoVersion={#AppVersion}
PrivilegesRequired=lowest
DefaultDirName={localappdata}\Programs\KeyKey
DisableProgramGroupPage=yes
DisableDirPage=auto
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0.22000
; Açık KeyKey'i (main.cpp'deki tek örnek kilidi) kurucu kendisi kapatır
; ([Code] CloseRunningKeyKey); AppMutex'in "kapatın" uyarısı kullanılmaz.
CloseApplications=yes
UninstallDisplayIcon={app}\keykey.exe
UninstallDisplayName=KeyKey
SetupIconFile=..\runner\resources\app_icon.ico
WizardStyle=modern
; Dil Windows'un diline göre seçilir; uymazsa sorulur.
ShowLanguageDialog=auto
Compression=lzma2/max
SolidCompression=yes
OutputDir={#OutputDir}
OutputBaseFilename=KeyKey-{#AppVersion}-windows-x64-kurulum

[Languages]
Name: "tr"; MessagesFile: "compiler:Languages\Turkish.isl"
Name: "en"; MessagesFile: "compiler:Default.isl"

[CustomMessages]
; Güncellemede sihirbaz sıfırdan kuruyormuş gibi görünmesin (proje sahibi,
; 2026-12-08): görev sayfası atlanır, tek sayfada hangi sürümden hangisine
; geçildiği ve verinin yerinde kaldığı yazar.
tr.UpdateTitle=KeyKey güncellemesi
en.UpdateTitle=KeyKey update
tr.UpdateHeading=Güncellemeye hazır
en.UpdateHeading=Ready to update
tr.UpdateSubheading=KeyKey %1 → %2
en.UpdateSubheading=KeyKey %1 → %2
tr.UpdateReady=Bilgisayarındaki KeyKey %1 sürümünden %2 sürümüne güncellenecek.%n%nKasan, kayıtların ve ayarların olduğu gibi kalır; ana parolan ve Windows Hello değişmez. Yalnızca program dosyaları yenilenir.
en.UpdateReady=KeyKey on this computer will be updated from version %1 to %2.%n%nYour vault, items and settings stay as they are; your master password and Windows Hello don't change. Only the program files are replaced.
tr.ReinstallReady=KeyKey %1 bu bilgisayarda zaten kurulu; program dosyaları yeniden yazılacak.%n%nKasan, kayıtların ve ayarların olduğu gibi kalır.
en.ReinstallReady=KeyKey %1 is already installed on this computer; the program files will be written again.%n%nYour vault, items and settings stay as they are.
tr.RunningNote=KeyKey şu an açık: güncellerken kapanır, bitince yeniden açılır.
en.RunningNote=KeyKey is open now: it closes while updating and opens again when done.
tr.CloseFailed=KeyKey kapatılamadı. Bildirim alanındaki KeyKey simgesine sağ tıklayıp Çık'ı seç, sonra yeniden dene.
en.CloseFailed=KeyKey could not be closed. Right-click the KeyKey icon in the notification area, choose Quit, then try again.
tr.UpdateButton=&Güncelle
en.UpdateButton=&Update
tr.ReinstallButton=&Yeniden kur
en.ReinstallButton=&Reinstall
tr.Updating=Güncelleniyor
en.Updating=Updating
tr.UpdatingLabel=KeyKey %1 sürümüne güncellenirken bekle. Kasana dokunulmuyor.
en.UpdatingLabel=Please wait while KeyKey is updated to %1. Your vault is not touched.
tr.UpdatedHeading=KeyKey güncellendi
en.UpdatedHeading=KeyKey is updated
tr.UpdatedLabel=KeyKey artık %1 sürümünde. Kasan ve ayarların yerinde; KeyKey'i açınca her zamanki gibi kilidini açman yeter.
en.UpdatedLabel=KeyKey is now on version %1. Your vault and settings are in place; open KeyKey and unlock it as usual.
tr.Downgrade=Bu bilgisayarda daha yeni bir KeyKey (%1) kurulu. Bu kurulum eski sürümü (%2) kurar; yeni sürümde açılmış bir kasayı eski sürüm açamayabilir.%n%nYine de eski sürümü kurmak istiyor musun?
en.Downgrade=A newer KeyKey (%1) is installed on this computer. This setup installs an older version (%2); the older version may not open a vault the newer one has used.%n%nInstall the older version anyway?

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; Derleme artıkları (.exp, .lib) kurulmaz; yayın denetimi aynı listeye bakar.
Source: "{#SourceDir}\*"; DestDir: "{app}"; Excludes: "*.exp,*.lib,*.pdb"; Flags: ignoreversion recursesubdirs createallsubdirs

[Registry]
; "Windows açılınca başlat" bu değeri uygulamanın içinden yazar
; (desktop_api.cpp); kurucu yazmaz, kaldırırken siler.
Root: HKCU; Subkey: "Software\Microsoft\Windows\CurrentVersion\Run"; ValueType: none; ValueName: "KeyKey"; Flags: uninsdeletevalue dontcreatekey
; Zen eklentisinin köprü kaydı: KeyKey her açılışta yazar (browser_pipe.cpp),
; kaldırırken silinir.
Root: HKCU; Subkey: "Software\Mozilla\NativeMessagingHosts\io.github.aaudraa.keykey"; ValueType: none; Flags: uninsdeletekey dontcreatekey

[UninstallDelete]
; Köprü kaydının gösterdiği JSON; kasa ve ayarlar aynı klasörün dışında
; kalır, silinmez.
Type: filesandordirs; Name: "{localappdata}\aaudraa\KeyKey\tarayici"
; Kilitliyken site listesi (DPAPI ile şifreli site, ad, kullanıcı adı):
; kasa kalır ama bu liste programla birlikte gider.
Type: files; Name: "{userappdata}\aaudraa\KeyKey\kilitli_oneriler.bin"
Type: files; Name: "{userappdata}\aaudraa\KeyKey\kilitli_oneriler.bin.tmp"
; "Bu sitede sorma" listesi (DPAPI ile şifreli alan adları).
Type: files; Name: "{userappdata}\aaudraa\KeyKey\sorulmayacak_siteler.bin"
Type: files; Name: "{userappdata}\aaudraa\KeyKey\sorulmayacak_siteler.bin.tmp"

[Icons]
Name: "{autoprograms}\KeyKey"; Filename: "{app}\keykey.exe"
Name: "{autodesktop}\KeyKey"; Filename: "{app}\keykey.exe"; Tasks: desktopicon

[Run]
Filename: "{app}\keykey.exe"; Description: "{cm:LaunchProgram,KeyKey}"; Flags: nowait postinstall skipifsilent
; Uygulamanın içinden güncelleme (/relaunch): sessiz kurulum bitince KeyKey
; yeniden açılır.
Filename: "{app}\keykey.exe"; Flags: nowait; Check: IsRelaunch

[Code]
const
  InstanceMutex = 'Local\KeyKey-io.github.aaudraa.keykey';
  NewVersion = '{#AppVersion}';

  WM_QUERYENDSESSION = $0011;
  WM_ENDSESSION = $0016;
  ENDSESSION_CLOSEAPP = 1;

var
  // Kurulu sürüm; ilk kurulumda boş.
  PreviousVersion: String;

function FindWindow(ClassName, WindowName: String): HWND;
  external 'FindWindowW@user32.dll stdcall';

// Açık KeyKey'i Windows'un oturum kapanışındaki gibi kapatır (desktop_api.cpp
// WM_ENDSESSION'da pencereyi yıkar, kasa kilitlenir) ve 10 saniye bekler.
function CloseRunningKeyKey: Boolean;
var
  Wnd: HWND;
  Waited: Integer;
begin
  Result := True;
  if not CheckForMutexes(InstanceMutex) then
    Exit;
  Wnd := FindWindow('FLUTTER_RUNNER_WIN32_WINDOW', 'KeyKey');
  if Wnd <> 0 then
  begin
    SendMessage(Wnd, WM_QUERYENDSESSION, 0, ENDSESSION_CLOSEAPP);
    SendMessage(Wnd, WM_ENDSESSION, 1, ENDSESSION_CLOSEAPP);
  end;
  Waited := 0;
  while CheckForMutexes(InstanceMutex) and (Waited < 10000) do
  begin
    Sleep(250);
    Waited := Waited + 250;
  end;
  Result := not CheckForMutexes(InstanceMutex);
end;

// "1.21.2" gibi sürümleri sayı sayı karşılaştırır: <0 eski, 0 aynı, >0 yeni.
function CompareVersions(A, B: String): Integer;
var
  PartA, PartB, DotA, DotB: Integer;
begin
  Result := 0;
  while (Result = 0) and ((A <> '') or (B <> '')) do
  begin
    DotA := Pos('.', A);
    DotB := Pos('.', B);
    if DotA = 0 then DotA := Length(A) + 1;
    if DotB = 0 then DotB := Length(B) + 1;
    PartA := StrToIntDef(Copy(A, 1, DotA - 1), 0);
    PartB := StrToIntDef(Copy(B, 1, DotB - 1), 0);
    Delete(A, 1, DotA);
    Delete(B, 1, DotB);
    if PartA < PartB then Result := -1
    else if PartA > PartB then Result := 1;
  end;
end;

function IsUpdate: Boolean;
begin
  Result := PreviousVersion <> '';
end;

// Güncellemede masaüstü simgesi sorulmaz: önceki seçim kalır
// (UsePreviousTasks).
function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := IsUpdate and (PageID = wpSelectTasks);
end;

procedure InitializeWizard;
begin
  if IsUpdate then
    WizardForm.Caption := CustomMessage('UpdateTitle');
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if not IsUpdate then
    Exit;
  case CurPageID of
    wpReady:
      begin
        WizardForm.PageNameLabel.Caption := CustomMessage('UpdateHeading');
        WizardForm.PageDescriptionLabel.Caption :=
          FmtMessage(CustomMessage('UpdateSubheading'), [PreviousVersion, NewVersion]);
        // Özet kutusu yerine birkaç paragraflık açıklama: etiket onun
        // yerini kaplar.
        WizardForm.ReadyMemo.Visible := False;
        WizardForm.ReadyLabel.AutoSize := False;
        WizardForm.ReadyLabel.WordWrap := True;
        WizardForm.ReadyLabel.Height :=
          WizardForm.ReadyMemo.Top + WizardForm.ReadyMemo.Height - WizardForm.ReadyLabel.Top;
        if CompareVersions(PreviousVersion, NewVersion) = 0 then
        begin
          WizardForm.ReadyLabel.Caption :=
            FmtMessage(CustomMessage('ReinstallReady'), [NewVersion]);
          WizardForm.NextButton.Caption := CustomMessage('ReinstallButton');
        end
        else
        begin
          WizardForm.ReadyLabel.Caption :=
            FmtMessage(CustomMessage('UpdateReady'), [PreviousVersion, NewVersion]);
          WizardForm.NextButton.Caption := CustomMessage('UpdateButton');
        end;
        if CheckForMutexes(InstanceMutex) then
          WizardForm.ReadyLabel.Caption :=
            WizardForm.ReadyLabel.Caption + #13#10#13#10 + CustomMessage('RunningNote');
      end;
    wpInstalling:
      begin
        WizardForm.PageNameLabel.Caption := CustomMessage('Updating');
        WizardForm.PageDescriptionLabel.Caption :=
          FmtMessage(CustomMessage('UpdatingLabel'), [NewVersion]);
      end;
    wpFinished:
      begin
        WizardForm.FinishedHeadingLabel.Caption := CustomMessage('UpdatedHeading');
        WizardForm.FinishedLabel.Caption :=
          FmtMessage(CustomMessage('UpdatedLabel'), [NewVersion]);
      end;
  end;
end;

function IsRelaunch: Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 1 to ParamCount do
    if CompareText(ParamStr(I), '/relaunch') = 0 then
      Result := True;
end;

// Uygulamanın içinden güncellemede KeyKey kurucuyu başlatıp hemen çıkar;
// çıkması birkaç saniye sürebilir. Sessiz kurulum 10 saniye bekler, KeyKey
// hâlâ açıksa kurmadan çıkar (sessizde soru sorulamaz).
function InitializeSetup: Boolean;
var
  Waited: Integer;
begin
  Result := True;
  if not RegQueryStringValue(HKCU, '{#UninstallKey}', 'DisplayVersion', PreviousVersion) then
    PreviousVersion := '';
  if not WizardSilent then
  begin
    // Daha yeni bir sürümün üstüne eski kurulum: sorulur.
    if IsUpdate and (CompareVersions(PreviousVersion, NewVersion) > 0) then
      Result := MsgBox(FmtMessage(CustomMessage('Downgrade'), [PreviousVersion, NewVersion]),
        mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES;
    Exit;
  end;
  Waited := 0;
  while CheckForMutexes(InstanceMutex) and (Waited < 10000) do
  begin
    Sleep(250);
    Waited := Waited + 250;
  end;
  if CheckForMutexes(InstanceMutex) then
  begin
    Log('KeyKey is still running; silent setup skipped.');
    Result := False;
  end;
end;

// "Güncelle"ye basınca: açık KeyKey kapatılır, kapanmazsa kurulum durur.
function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if not CloseRunningKeyKey then
    Result := CustomMessage('CloseFailed');
end;

// Kaldırırken de: onaydan sonra açık KeyKey kapatılır.
procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
    CloseRunningKeyKey;
end;
