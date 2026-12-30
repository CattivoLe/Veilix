# Changelog

## 2.2 (in development)

- **Contacts instead of passwords.** Two people scan each other's code once,
  compare 12 digits, and then exchange pictures without a password. Opening one
  takes a face, a finger or the phone's passcode. Works between iPhone and
  Android in both directions. A picture doesn't show that it was made for a
  contact.
- Keys of contacts stay on the phone, behind its screen lock and out of backups.
- **Protection from coercion**, if you want it: a contacts password, and a wipe
  password that erases contacts and everything open while the app answers as
  usual.
- iPhone and iPad: pictures from contacts also open from the share sheet.
- **Invite to Veilix.** A code to scan or a link to send to someone who doesn't
  have the app yet. The page it opens offers the right download for their phone.
  The link is the same for everyone and never goes out with a picture.
- Versions before 2.2 can't open pictures made for a contact and say the
  password is wrong or there is nothing in them.

## Unreleased

- **New license.** The code stays public: you can read it, check it and build it
  for yourself. Copying it into other products, publishing changed versions and
  selling it now need permission.
- **Clean photo before sending.** A card on the main screen and a "Clean photo"
  entry in the share sheet show what a photo gives away (location, date,
  camera, author and the rest) and make a copy without it. Several photos can
  be cleaned at once.
- JPEG, PNG, WebP, GIF, HEIC and AVIF are cleaned without recompressing; size,
  colours and orientation stay. Other formats are saved anew in high quality,
  and the app says so.
- Every copy is read back before it's offered, gets a neutral name, and can be
  shared or saved. The original is never changed.
- Sharing to Veilix itself works as before. No new permissions: Android may
  hide the location from the app, and the screen says when that's possible.
- **Portrait photos open upright.** A JPEG, HEIC or WebP that the camera stored
  on its side is now turned as in the gallery, both on the screen and in the
  exported PNG. PNG and other lossless pictures open pixel for pixel, as before.
- iPhone and iPad: nothing shows in the app switcher any more, also when a
  sheet or a full-screen photo is open.
- iPhone and iPad: the wrong-password counter, which names the picture it is
  about, stays on the device and out of backups.
- iPhone and iPad: two columns in wide windows, such as the opened iPhone Duo
  or an iPad in landscape.
- iPhone and iPad: after a few successful uses the app may ask for a rating.

## 2.0.1

- After you decrypt a picture, the screen switches to reading mode: the
  "Hidden data" badge, the encryption details and the hidden message card,
  just like a picture with a visible marker.
- Password fields are marked as passwords for the keyboard, so it no longer
  learns or suggests what you type there.
- The keyboard closes after decrypting and when the app goes to the
  background; tapping outside a field also closes it.
- A visible password fits its field, and the remaining-characters counter
  groups digits.
- Japanese: the "used of" capacity line reads in the right order.

## 2.0

- **New look.** Frosted cards, the main action pinned to the bottom, the
  hidden message front and centre, and the settings folded into one summary
  line. Light and dark themes follow the system.
- **Photos.** The "Photo" chip hides a picture inside another one. Choose the
  size and quality, or tap "Fit" to pick the best that fits. Location and
  other metadata are removed, and an extracted picture opens as a preview.
- **Voice notes.** The "Voice" chip, next to "File" and "Photo", records a
  short note (AAC, mono, 32 kbit/s) and attaches it as
  `voice.m4a`. Before recording you see how long a note fits the chosen
  picture and how long stays undetectable with a password; recording stops
  by itself when the picture is full, and when the app goes to the
  background. The recording is packed before it's attached: encoder padding
  and recording dates are removed.
- An extracted file that is a sound-only MP4 (a voice note from Veilix on
  either platform, or any `.m4a`) gets a player. It plays from memory; the
  decrypted sound is never written to disk.
- New permission: microphone (`RECORD_AUDIO`), asked the first time you
  record. Devices without a microphone can still install the app.
- The format is unchanged: older versions show a voice note as an ordinary
  file.
- Japanese and Simplified Chinese translations.

## 1.1

First open-source release.

- **Format v4.** Password-protected images carry no readable marker. The salt
  is the only thing at public positions; the header is sealed and everything
  else sits at positions derived from the password.
- Key derivation raised to PBKDF2-HMAC-SHA256 with 600,000 rounds, followed by
  separate HKDF keys for the header, the body and the positions.
- LSB matching (±1) instead of overwriting the low bit.
- Share as ZIP, so messengers deliver the PNG without recompressing it. ZIP
  files open directly.
- Every export is read back and checked before it's offered.
- Images with transparency are flattened first, so they no longer lose data.
- Password generator and a stricter strength meter. A new password must be
  typed twice.
- Exports get camera-style names (`IMG_1234.png`).
- The screen is hidden in recent apps, and copied secrets clear from the
  clipboard after a minute.
- Saving to Downloads/Veilix.
- No cloud backup or device-to-device transfer of app data.

Images from 1.0 (formats v1–v3) still open. Images protected with 1.1 need
Veilix 1.1 or later on the other side.

## 1.0

- Hide text or files in images with AES-256-GCM or ChaCha20-Poly1305.
- Compatible with the iOS app.
