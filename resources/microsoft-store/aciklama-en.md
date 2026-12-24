# Store sayfası: İngilizce (en-US)

Partner Center → KeyKey → Gönderim → **Mağaza listelemeleri** → İngilizce. Alanlar [Türkçe sayfadakilerle](aciklama-tr.md) aynı.

## Product name

KeyKey

## Description (up to 10,000 characters)

```text
KeyKey keeps your passwords and two-factor codes on your computer and your phone, encrypted. No account, no KeyKey server, no ads or analytics. It only goes online for features you turn on yourself.

THE SAME VAULT AS YOUR PHONE
• The same vault as KeyKey on Android: end-to-end encrypted sync through Google Drive or your own WebDAV server (Nextcloud, ownCloud)
• Set up a new computer from sync and open it with your master password
• Your vault leaves encrypted with your master password; neither Google nor the server can read it

PASSWORDS
• Add, edit and search entries; folders, favorites, trash, custom fields
• Password generator and strength meter; report of weak and reused passwords
• Optional breach check (Have I Been Pwned): only the first 5 characters of the password's hash are sent, never the password
• Bank cards and secure notes

FILL IN ANY APP
• Click a sign-in field in your browser or in an app like Steam or Discord and press Ctrl+Shift+L: KeyKey suggests your entries for that site or app
• Enter types the username and password; Alt+K types the entry's 2FA code. The password never goes through the clipboard
• For sign-ins that ask for the email first and the password next, it types the right thing in the right field
• Closing the window sends KeyKey to the icons next to the clock, and the shortcut keeps working

2FA CODES
• TOTP, HOTP and Steam Guard codes
• Select a QR code on screen with Win+Shift+S and add it from the clipboard, or from an image file
• Import from Google Authenticator, Aegis and 2FAS

SECURITY ON WINDOWS
• Unlock with Windows Hello
• Copied passwords stay out of the clipboard history and the cloud clipboard, and are cleared after 30 seconds
• The KeyKey window does not show up in screenshots or screen sharing
• The vault locks by itself when KeyKey is hidden or after the time you choose (5-60 minutes); Windows Hello is asked only when you want to use KeyKey
• The vault locks at once when Windows locks, the screen turns off or the computer sleeps

USING IT
• List and details side by side in a wide window
• Keyboard shortcuts: Ctrl+F search, Ctrl+N new entry, Ctrl+L lock, Ctrl+C password, Ctrl+B username
• Encrypted backups and automatic backups to a folder you choose
• Import from Bitwarden, KeePass (.kdbx), KeePassXC, Chrome and Firefox; export if you want to leave
• English and Turkish, light and dark theme

Vault data is encrypted with XChaCha20-Poly1305 and the master password is strengthened with Argon2id (libsodium). Open source (GPL-3.0). Passkeys are available in the Android version only.

KeyKey has had its own security review, but no independent audit. Take encrypted backups of your vault regularly.
```

## Product features (up to 200 characters each, up to 20)

- Password manager and 2FA with no account and no server
- End-to-end encrypted sync with KeyKey on Android (Google Drive or WebDAV)
- Fill usernames, passwords and 2FA codes in any app or browser with Ctrl+Shift+L
- Unlock with Windows Hello; locks by itself when hidden or after the time you choose
- Copies stay out of the clipboard history and are cleared after 30 seconds
- Window hidden from screenshots and screen sharing
- Add 2FA accounts from a QR code on screen
- Password generator, strength meter and password report
- Import from Bitwarden, KeePass, Chrome and Firefox
- Open source (GPL-3.0)

## Search terms (up to 7)

password manager, 2FA, two-factor, authenticator, TOTP, Windows Hello, open source

## Short description (up to 1000 characters)

Password manager and 2FA with no account. Optional end-to-end encrypted sync with KeyKey on your phone.

## What's new in this version (up to 1500 characters)

Partner Center → Store listings → English → "What's new in this version". Updated with every submission; for 1.26.0 (last submitted to the Store: 1.24.1):

```text
• Blank window: fixed a case where drawing could get stuck and leave the KeyKey window white or frozen when it opened.
• Sturdier restore: if one record in a backup can't be read, everything else still comes back.
• Safer Google Drive sign-in: while connecting to Google Drive, no other program or page can interrupt the browser sign-in step.
• Copied passwords don't linger: if another program is using the clipboard when the 30 seconds are up, KeyKey now keeps trying until your password is cleared.
• Your changes stay: edit a record on two devices at once and the new password, card, note or 2FA key from the other one is kept.
• Nothing left half done: restoring, joining sync and importing finish even if the screen closes.
• Big vaults don't stutter: scrolling, search and the password report stay smooth with hundreds of entries, and the window doesn't freeze while a backup is prepared.
• Sync and backup keep going: big vaults now sync on slow connections, and an automatic backup that couldn't be written is retried.
• No surprises coming from Bitwarden: the preview lists password history and linked custom fields that won't be imported.
• Touching a 2FA account during an import no longer freezes the app.
• If settings can't be read, the screen no longer stays empty: a "Try again" button appears.
```

## Copyright

© 2026 aaudraa. Distributed under GPL-3.0.
