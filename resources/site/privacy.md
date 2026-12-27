---
title: Privacy policy
lang: en
permalink: /privacy/
other: /gizlilik/
---

# Privacy policy

**Last updated:** 2026-12-27 · Türkçe: [Gizlilik bildirimi](gizlilik.md)

KeyKey collects no data. There is no account and KeyKey has no server; your vault stays on your phone or computer, encrypted. KeyKey goes online only for these: the [breach check](#breach-check) in the password report, [sync](#sync) if you turn it on, [verifying an app's website](#verifying-an-apps-website) during autofill if you turn it on, and, on Windows when installed with the installer, the [update check](#on-windows). Your passwords and your vault do not leave the device during the breach check or website verification; with sync, only a copy of your vault encrypted with your master password goes to the place you choose (Google Drive or your own server). All network code lives in six files, and a test on every build checks that there is no network code anywhere else; anyone can verify this from the source code.

## What is not collected

- No account, registration or identity. You do not sign up to use KeyKey.
- No analytics, usage statistics, advertising ID or ads.
- No crash reporting. If you want to report a bug, you can email audrqq@gmail.com and decide what to share.
- No third-party tracking libraries.

## What stays on your device

- Your passwords, passkeys, cards, secure notes, 2FA accounts and settings live only on your device, in a database encrypted with a key derived from your master password (Argon2id and XChaCha20-Poly1305).
- Android cloud backup is disabled; the vault is not backed up to your Google account.
- If you turn on sync, the folder address, username and app password (WebDAV) or the email of the Google account you chose (Google Drive) are stored encrypted inside the vault, in the settings record. They are also part of the vault's backup (the backup is encrypted). On Android the access permission Google grants is never written anywhere; how it is kept on Windows is described [below](#on-windows).
- There are two exceptions, each a small, separate, unencrypted file in the app's own folder that holds nothing else:
  - Your theme choice (system, light or dark), so the lock screen can open in your chosen theme.
  - That you accepted the [terms of use](terms.md): only the version number of the accepted terms. The terms are shown before the vault is opened, so this can't be kept inside the vault.
- Uninstalling the app deletes all of its data. Without a backup it cannot be recovered. On Windows, if you installed with the installer from this site, the uninstaller keeps the vault; see [below](#on-windows).

## Permissions

| Permission | Why |
|---|---|
| Camera | Requested only while scanning a 2FA QR code. Images are not stored and never leave the device. |
| Biometrics (fingerprint) | To unlock the vault with a fingerprint. The fingerprint itself never reaches KeyKey; Android only reports "verified". |
| Hide overlay windows | So other apps cannot draw over KeyKey and trick your taps while it is on screen. |
| Internet | For the breach check in the password report, when you tap it; if you turn it on, for sync, only with Google Drive or the server you entered; if you turn it on, to verify an app's website during autofill. What is sent is below: [breach check](#breach-check), [sync](#sync), [website verification](#verifying-an-apps-website). |

KeyKey does not request location, contacts or storage permissions.

## Autofill

If you select KeyKey as your autofill service, Android gives KeyKey the structure of a login form when you tap it (field types, the app's package name, the site's domain in a browser). KeyKey uses this only to suggest the right entry and does not store it. If you accept a save prompt, only the username and password you confirm are added to the vault. To link entries to apps, KeyKey can see the apps on the phone that have a launcher icon; it does not ask to see all apps.

When you fill in an app, KeyKey also reads the websites Android has verified for that app (Android 12 and later). This stays on the phone; nothing goes online.

## Passkeys

On Android 14 and later, if you choose KeyKey as your passkey provider (Settings → Autofill → **Passkey provider**), Android hands a site's or app's passkey request to KeyKey: the site name, the account name, the site's challenge, and the requesting app's package name and signature digest. KeyKey uses these only to create the passkey or to sign with it.

- **What is stored:** The passkeys you create or import (including their private keys) stay inside the vault, encrypted with the entry, and go into your backups and sync. Requests are not stored.
- **What is sent:** The response (the public key when creating, the signature and account ID when signing in) goes through Android only to the site or app that asked for the passkey; the private key goes nowhere. If an app asked for the passkey and [verifying an app's website](#verifying-an-apps-website) is on, KeyKey may read that site's `assetlinks.json` file under the same rules.
- **While the vault is locked** KeyKey does not tell the request which sites you have passkeys for; it only offers "Unlock KeyKey".
- Passkeys are not written to the plain-text export file.

## Clipboard

Copied passwords, card details, notes and 2FA codes are marked as sensitive on the clipboard (Android 13 and later, hidden from keyboard previews) and cleared after 30 seconds. On Windows, copied text stays out of the clipboard history (Win+V) and the cloud clipboard; after 30 seconds, or when KeyKey closes, it is cleared if the clipboard still holds KeyKey's copy.

## Breach check

If you tap **Check online** in the password report, KeyKey asks [Have I Been Pwned](https://haveibeenpwned.com/Passwords)'s Pwned Passwords service whether your passwords have appeared in known data breaches. Nothing is sent until you tap; there is no automatic or background check.

- **What is sent:** only the first 5 characters of each password's SHA-1 hash (for example `5BAA6`). The password itself, the rest of the hash, the entry name, username and website are not sent. The comparison happens on the phone (k-anonymity).
- **Where it goes:** `api.pwnedpasswords.com` (Have I Been Pwned; the service runs behind Cloudflare), over HTTPS only.
- **What the other side sees:** your IP address, the prefixes asked for, and the time. Apart from `User-Agent: KeyKey` the request carries no identifier, cookie or account. The set of prefixes from one IP address could act as a fingerprint of a vault; on its own it does not reveal a password.
- **What is kept:** nothing. The result stays in memory only and is gone when you leave the screen or the vault locks.

The data belongs to Have I Been Pwned and is used under CC BY 4.0.

## Sync

If you turn on Settings → **Sync**, KeyKey writes an encrypted copy of your vault to the WebDAV folder you entered (Nextcloud, ownCloud or another WebDAV server) and reads the files of your devices that use the same folder. Nothing is sent while sync is off.

- **What is sent:** A copy of your vault, encrypted with your master password in the same format as a backup: records, the IDs and times of deleted records, and the device's name: on a phone its model (for example SM-G780G), on Windows the computer's name (the name in Settings → System → About). The name shows in the Devices list on the sync screen of your other devices. The file name holds this installation's random 6-character ID (`keykey-sync-a1b2c3.keykey`). The username and app password are sent inside HTTPS with every request to sign in to the server; they are not written to the file.
- **Who receives it:** Only the server you entered, only over HTTPS (redirects are not followed). KeyKey and its developers have no server; the developers have no access to the files.
- **What the other side sees:** Your IP address and the file names, sizes and modification times. It cannot read or change the content without your master password; it can try to guess your master password offline, so a strong master password matters.
- **What is stored:** One file per phone on the server. When you turn sync off you can delete this phone's file as well; the server's file history and trash are out of KeyKey's reach.

### With Google Drive

If you choose Google Drive, KeyKey asks Google for a single permission for the Google account you pick in Android's account chooser: to read and write the hidden app folder set aside for KeyKey in Drive (`drive.appdata`). KeyKey cannot see your other Drive files, your emails (Gmail), your contacts or any other Google data.

- **What is sent:** The encrypted sync file above, to Google Drive, over HTTPS. To check that the permission belongs to the account you chose, the account's email is read from Drive.
- **What Google sees:** Your Google account, your IP address, and the file names, sizes and modification times. It cannot read the content without your master password. You use Drive under Google's own privacy policy.
- **What is stored:** One file per device in Drive's hidden app folder; KeyKey deletes a file's older revisions after every write. On the phone only the account's email, encrypted inside the vault. The short-lived access permission from Google stays in memory only.
- **On Windows:** You sign in to Google in your browser; Google returns the permission only to this computer (`127.0.0.1`). So that you are not asked to sign in at every start, KeyKey keeps the refresh token Google issues on this computer, inside the vault, encrypted with a separate key. The token is not part of backups or the sync file, and it is deleted when you turn sync off.
- **Deleting:** When you turn sync off you can delete this phone's file. To delete everything, on the Google Drive website go to Settings → Manage apps → KeyKey → Options → Delete hidden app data. You can remove KeyKey's permission under Google Account → Security → Third-party connections.
- **Limited Use:** KeyKey's use and transfer to any other app of information received from Google APIs will adhere to the [Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy), including the Limited Use requirements. Google data is used only to keep your vault in step between your own devices; it never goes to a server of KeyKey or its developers, is not transferred to anyone, is not sold, is not used for advertising or to train AI models, and is not read by any human.

## Verifying an app's website

If you turn on Settings → Autofill → **Verify the app's website online** (off by default) and nothing matches in an app, KeyKey reads the `assetlinks.json` file of the site the app claims as its own. If the file approves the app, the login matches and the app is linked to it; that login is not checked online again.

- **What is sent:** Only a request for a fixed address: `https://<site>/.well-known/assetlinks.json`. Nothing from your vault, no entry name, username or password.
- **Where it goes:** Only to a site that the app claims as its own and that you have a login for, only over HTTPS (redirects are not followed). At most 4 sites per fill.
- **What the other side sees:** Your IP address and the time; from this it can infer that you are about to fill in an app related to that site and that your vault has a login for it. The request carries no identifier, cookie or account other than `User-Agent: KeyKey`.
- **What is stored:** If approved, the app is linked to the login (inside the vault, encrypted). Otherwise nothing.

## Files

Backup, export and import files are written to or read from only the location you pick in Android's or Windows' file picker. If you pick a location such as Drive, Android itself moves the file there; KeyKey never sends the file anywhere. Plain-text export asks for confirmation twice and states clearly that the file is unencrypted.

## On Windows

The Windows version of KeyKey collects no data either; everything above applies. The differences:

- **Where it is kept:** the vault and settings are in your Windows user folder, `%APPDATA%\aaudraa\KeyKey\`. The Microsoft Store version uses the folder Windows sets aside for the app if the installer version from this site was never used under this Windows user, and the same folder if it was. Next to the theme and terms files, the window size and position are kept in a separate small file, as numbers only.
- **Permissions:** Windows asks for none; KeyKey runs with the standard rights of desktop apps. The camera and Android's autofill are not part of the Windows version (filling with a shortcut takes its place); a QR code on screen is read from an image on the clipboard. Once the QR code is read, KeyKey clears the clipboard (unless you copied something else in the meantime). If Windows clipboard history (Win+V) is on, the snipped image stays there until you delete it. The Snipping Tool may also save the snip in your Pictures folder.
- **Fill with a shortcut:** when you press the shortcut, KeyKey reads the program file name (such as `steam.exe`) and the title of the window in front, and uses them for its suggestion. They are not sent anywhere. The item you last picked for that program or guessed site is remembered on this computer, in the device-only encrypted part of the vault (at most 200); it is forgotten when the item is deleted. The username and password are typed as keystrokes and never go to the clipboard.
- **Browser extension (Zen and Firefox):** the extension works with KeyKey installed with the installer from this site, not with the Microsoft Store version. If you install the extension, the browser and KeyKey talk over a connection inside your computer that only your Windows user can open; nothing goes over the network. When you click a sign-in field, the extension tells KeyKey only the page's address (such as `https://github.com`, without path or query) and the kind of field. KeyKey sends the extension only the names and usernames of items that match that address; a password goes only for the item you click in the list, and only to that page. When a sign-in, registration or password-change form is submitted (on HTTPS pages and localhost; `http` pages are skipped), the extension sends the page's address, the username and the password (and the old password on a change) to KeyKey on the same computer for the save prompt; this data goes only to KeyKey on the same computer and never to a server. If the password in your vault is the same, the site is on your "Sites never asked" list, or "Offer to save new passwords" is off in Settings, no prompt is created. If you do not choose Save, Update or Edit (Not now, Never for this site, no reply, two minutes passing, or KeyKey not running), nothing is saved and the password is forgotten; choosing Save or Update writes the username and password to the vault, and choosing Edit opens KeyKey's save window, where the item is written only if you save there. KeyKey keeps the password in memory for two minutes or until the bar closes, and deletes it automatically when the two minutes are up even if you do not respond or close the browser. If Edit is chosen while the vault is locked, the pending edit is held for at most five minutes and deleted automatically when the five minutes are up if the vault stays locked. The extension holds the password only until KeyKey replies, then forgets it; for two-step sign-in it keeps the username from the username step in memory for that tab for up to five minutes. From 1.26.0 the extension takes its updates through the browser from Mozilla's add-ons site (addons.mozilla.org); 1.25.2 and earlier read GitHub's `updates.json`. The extension writes nothing to disk and connects to no server; what Mozilla receives for signing is the extension's own code, not your data. To set up the connection KeyKey writes an entry under `HKCU\Software\Mozilla\NativeMessagingHosts` and a small file in its own folder; uninstalling removes both. So that your items also show in the list while KeyKey is locked (Settings → Autofill → "Show sites while locked", on by default), the names, usernames and addresses of your items are kept in `kilitli_oneriler.bin` in the vault folder, encrypted by Windows for your account; there are no passwords in it. A program running under your Windows account can open this file. It is deleted when you turn the setting off and when you uninstall KeyKey. The list of sites where you chose "Never for this site" is also kept in `sorulmayacak_siteler.bin` in the vault folder, encrypted by Windows for your account; it holds domain names only. A program running under your Windows account can open this file. You can remove individual sites under Settings → Autofill → "Sites never asked", and the file is deleted when you uninstall KeyKey.
- **Update check:** if you installed with the installer from this site, KeyKey asks KeyKey's website (`audrqq.com/keykey`) for its latest version a minute after it opens and once a day. The only thing sent is KeyKey's version number; as with any request, Cloudflare, which hosts the site, sees your IP address. If you choose to install a new version, the installer is downloaded from the same site. Versions 1.26.0 and earlier ask GitHub instead. Turn it off under Settings → About → **Check for updates**. The Microsoft Store version has no update check.
- **Notification area and startup:** if you turn on "Start with Windows", KeyKey's path is written to Windows' startup list (`HKCU\...\Run`); it is removed when you turn it off or uninstall.
- **Uninstalling:** Uninstalling the Microsoft Store version deletes its data too when it uses the folder Windows set aside for it. If you installed with the installer from this site, the uninstaller removes only the program; the vault folder stays so it is not deleted by accident, and you can delete it yourself.

## Links

When you tap **Open website** on an entry, or a link under About in settings, KeyKey hands that one address to your browser and the browser loads the page. Nothing else is passed along; your browser loads the page, not KeyKey.

## This site

This site uses no cookies and runs no visitor tracking scripts. To remember your language choice (`TR` / `EN`), it stores only a `dil` entry in your browser's local storage (`localStorage`); it never leaves your device. Cloudflare, which hosts the site, sees your IP address and the requested page address as with any web request.

## Changes

If this policy changes, the new version is published on this page and noted in the app's release notes. Any new feature that goes online will be stated plainly here, and the terms of use will be asked again.

## Contact

For questions and security reports: [audrqq@gmail.com](mailto:audrqq@gmail.com).
