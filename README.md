<p align="center">
  <img src="docs/images/banner.png" alt="Veilix: hide an encrypted message, photo or voice note inside an ordinary picture">
</p>

<p align="center">
  Hide an encrypted message, photo, voice note or file inside an ordinary picture.<br>
  Offline, with public source code and a documented format.
</p>

<p align="center">
  <a href="https://veilixlab.com/en/veilix/"><b>Website</b></a> ·
  <a href="https://apps.apple.com/app/id6770262714"><b>iPhone app in the App Store</b></a>
</p>

<p align="center">
  <a href="../../releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/CattivoLe/Veilix?label=APK&color=4c1"></a>
  <a href="../../actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/CattivoLe/Veilix/ci.yml?branch=main&label=tests"></a>
  <img alt="iOS 16.7+" src="https://img.shields.io/badge/iOS-16.7%2B-0a84ff">
  <img alt="Android 10+" src="https://img.shields.io/badge/Android-10%2B-3ddc84">
  <a href="LICENSE"><img alt="Source-available" src="https://img.shields.io/badge/license-source--available-blue"></a>
</p>

<p align="center">
  <img src="docs/images/screen-hide.png" width="200" alt="Hiding a message with a password">
  &nbsp;
  <img src="docs/images/screen-contact.png" width="200" alt="Hiding a message for a contact, without a password">
  &nbsp;
  <img src="docs/images/screen-exchange.png" width="200" alt="The QR code for exchanging keys">
  &nbsp;
  <img src="docs/images/screen-read.png" width="200" alt="A message from a contact, opened">
</p>

<p align="center">
  <img src="docs/images/screen-clean.png" width="200" alt="The location, date and camera found in a photo">
  &nbsp;
  <img src="docs/images/screen-photo.png" width="200" alt="Choosing the size and quality of a hidden photo">
  &nbsp;
  <img src="docs/images/screen-voice.png" width="200" alt="A voice note found in a picture">
  &nbsp;
  <img src="docs/images/screen-light.png" width="200" alt="The light theme">
</p>

Veilix writes data into the lowest bit of the pixels of a photo. The picture
looks the same and opens anywhere, and with the password Veilix gets the data
back out. A password-protected image carries no magic bytes, header or length
field, so a program that doesn't have the password has nothing to recognise.

This repository holds both apps: [`ios/`](ios) in SwiftUI and
[`android/`](android) in Jetpack Compose.

The Android app has no `INTERNET` permission, and the iOS app makes no network
requests of its own. Nothing leaves the phone unless you share it.

## Download

**iPhone and iPad:** [App Store](https://apps.apple.com/app/id6770262714), iOS
16.7 or newer. The app is free; recording voice notes in it is a one-time
purchase, listening to them is not.

**Android:** get the APK from [**Releases**](../../releases/latest). It needs Android 10 or
newer.

Each release lists the SHA-256 of the APK. Every release is signed with the
same certificate:

```
SHA-256: 05:7F:A8:AD:9B:96:99:DE:4C:03:23:73:83:7D:9B:B5:80:12:FC:BF:FA:8C:EE:3F:40:E9:98:6E:8A:62:E2:64
```

To check a downloaded APK, run
`apksigner verify --print-certs Veilix-<version>.apk` and compare the
`SHA-256 digest` line. It's the same value, written in lowercase without colons.

To get updates automatically, add this repository to
[Obtainium](https://github.com/ImranR98/Obtainium).

## What it does

- Hides **text or any file** in a photo from the gallery, the camera or the file
  picker, and exports it as a PNG.
- Hides **a photo inside a photo**. You choose the size and quality, or let
  Veilix pick the best that fits. Location and other metadata are removed first.
- Records **voice notes** (AAC, mono, 32 kbit/s) and hides them the same way.
  Before recording you see how long a note fits. Extracted notes play from
  memory and never touch the disk.
- Encrypts with **AES-256-GCM** or **ChaCha20-Poly1305**. The key comes from
  PBKDF2-HMAC-SHA256 with 600,000 rounds and a random salt for every image.
- Spreads the bits over **pseudo-random pixel positions** chosen by the
  password, and changes pixels with **LSB matching** (±1) rather than
  overwriting the bit, which defeats the classic histogram attacks.
- Leaves **no readable marker**. Without the password, Veilix itself reports
  "nothing found" the same way for a clean photo and for one with hidden data.
- **Survives messengers.** They recompress photos and wipe hidden data, so
  Veilix can wrap the PNG in a ZIP, which messengers deliver untouched. Veilix
  opens the ZIP directly.
- **Cleans photos before you send them.** See [below](#cleaning-photos).
- **Can do without passwords.** See [Contacts](#contacts).
- **Checks every export.** After writing the PNG, Veilix reads it back and
  compares every carrier bit before offering it to you.
- **Has an open mode too.** Without a password Veilix writes a format with a
  visible marker that anyone with Veilix can read. Use it for things that aren't
  secret.
- **Works across iPhone and Android.** Both apps implement the same format, and
  images go both ways.
- Smaller things: images are named like camera shots (`IMG_1234.png`), the
  screen is hidden in recent apps, copied secrets clear from the clipboard after
  a minute, repeated wrong passwords trigger a growing lockout, and the
  interface is in English, Russian, Serbian, Japanese and Simplified
  Chinese, with light and dark themes.

### Contacts

Both phones need Veilix 2.2 or newer.

Meet once, let each phone scan the code on the other, compare the 12 digits both
show, and save the contact. From then on you pick a contact instead of typing a
password, and the other person opens the picture with their face, finger or
phone passcode. The key is long and random, so it can't be guessed the way a
weak password can. A picture doesn't show that it was made for a contact, nor
that there is anything in it.

- The codes hold only public keys, so a photo of one gives nothing away.
  Comparing the digits is what protects you from someone swapping the codes:
  don't skip it.
- Keys stay on the phone, behind its screen lock, and out of backups. A new
  phone means a new exchange, and turning the screen lock off erases them.
  Pictures from before can't be opened then.
- If the other person doesn't have Veilix yet, **Invite to Veilix** shows a code
  and a link to [veilixlab.com/get](https://veilixlab.com/get). Send it ahead of
  time or in another chat: next to a picture it gives away that something is in
  it.
- **Protection from coercion** is optional. A contacts password is asked for
  after the phone's own unlock. A separate wipe password, typed in its place or
  in the password field when decrypting, erases all contacts and whatever is
  open, and gets the ordinary answer. The app never shows whether one is set.

### Cleaning photos

This part describes the Android app. The iOS app cleans photos the same way in
outline, and the details may differ.

"Clean photo before sending" on the main screen, or "Clean photo" in the share
sheet of any app, takes one or more photos and:

1. shows what their files give away: location, date and time, camera and phone,
   and the rest (author, description, app, embedded video, technical data);
2. makes copies without it: no GPS, EXIF, IPTC, XMP, maker notes, thumbnail or
   motion photo video, under a neutral name like `IMG_1234.jpg`;
3. reads each copy back, with its own reader and with Android's, and says it's
   done only if nothing is left and the picture looks the same.

Then you share the copies or save them to Downloads/Veilix. The originals are
never changed. The copies wait in the app's private cache and are deleted when
you close the screen.

JPEG, PNG, WebP, GIF, HEIC and AVIF are repacked without recompressing, so the
picture is the same down to the pixel. Size, colour profile and orientation
stay; in JPEG, PNG and WebP that takes an EXIF block with the orientation tag
alone. Other formats are saved anew, as JPEG at 95 % quality or as PNG, and the
app says so.

What to know:

- Android blanks the location in photos it hands to apps without a special
  permission. Veilix doesn't ask for that permission, so it may not see a
  location that is there. The copy has none either way.
- Only hidden data of the file goes. What you can see in the photo stays: faces,
  street signs, reflections.
- The extra brightness layer for HDR screens is removed, and the app says so.
- Don't clean a picture that has a Veilix message in it. Saving a picture anew
  can destroy the message, and Veilix can't recognise a protected one to warn you.

## How it works

```
password ──PBKDF2 (600k)──► master ──HKDF──┬─► meta key       (sealed 7-byte header)
   salt (16 random bytes) ─┘               ├─► body key       (your data)
                                           └─► positions key  (AES-CTR stream → which pixels)
```

1. The salt sits at positions anyone can find, because the decoder needs it
   before it has a key.
2. Every other position comes from an AES-CTR keystream under the positions
   key. Without the password you don't know which pixels to read.
3. A 7-byte header (version, cipher, compression, length) is sealed with
   AES-GCM. If its tag doesn't verify, the password is wrong.
4. The body is compressed, encrypted with authentication, and bound to the salt
   and header as associated data.

For a contact, `master` comes from the key you both hold instead of a password,
and the rest is the same.

The full byte-level description is in **[docs/FORMAT.md](docs/FORMAT.md)**, with
[test vectors](test-vectors) you can check another implementation against.

## What it does not protect against

Please read this before you rely on Veilix.

- **Statistical steganalysis.** LSB matching beats simple detectors, but modern
  detectors (rich models, CNNs) can tell that an image was modified, especially
  when the payload fills much of its capacity. Veilix hides what the data says
  and where it is. It does not guarantee that nobody can tell something is
  hidden. Small messages in large photos are the hardest to spot.
- **A weak password.** Anyone can extract the salt and run an offline guessing
  attack. PBKDF2 slows that down but can't make a short password safe. The
  in-app lockout only applies inside Veilix.
- **Whoever can unlock your phone can open your contacts**, unless you set a
  contacts password. Keep what matters most under a password.
- **The wipe password can't reach everything.** Pictures in the gallery and in
  chats, saved files, the other person's phone and earlier copies of the phone's
  memory stay as they are. This page describes the feature, so an empty contact
  list may raise questions.
- **Keys that leak later.** Whoever gets a contact's key out of a phone can read
  the older pictures too. A future quantum computer could derive the key from
  photos of both codes; pictures under a password are not affected.
- **Recompression, resizing or editing.** Any lossy step destroys the payload.
  Send the PNG as a file or as a ZIP.
- **A compromised phone.** Malware or anyone with access to your unlocked device
  can see what you type.
- **Recognising the camera.** Cleaning a photo removes what is written in the
  file. Sensor noise and the way the camera compresses pictures stay, and an
  expert can sometimes match them to a device.
- **Comparison with the original.** If someone has both the original photo and
  the Veilix image, the difference shows. Use a photo you haven't published.

Veilix has not had an independent security audit.

## Building

### Android

You need JDK 17 to 21 and the Android SDK (Android Studio installs both).

```bash
cd android
./gradlew testDebugUnitTest   # unit tests, including the iOS test vectors
./gradlew assembleDebug       # app/build/outputs/apk/debug/app-debug.apk
./gradlew connectedDebugAndroidTest   # photo opening and cleaning, on a device or emulator
```

A release build is signed when it finds `keystore.properties` in `android/`:

```properties
storeFile=veilix-release.jks
storePassword=…
keyAlias=veilix
keyPassword=…
```

Without the file the release APK is built unsigned. CI reads the same values
from environment variables (see [RELEASING.md](RELEASING.md)).

### iOS

You need Xcode 26 or newer. The app has no dependencies and runs on iOS 16.7 or
newer. Open `ios/Veilix.xcodeproj` and run the `Veilix` scheme in a simulator. To
run it on a device, copy `ios/Config/Signing.local.xcconfig.example` to
`Signing.local.xcconfig`, put your team there and change the bundle identifiers.

## Project layout

```
android/app/src/main/java/cattivole/veilix/
├── core/          format, crypto, steganography (no Android UI dependencies)
│   ├── stego/         position streams, v4 writer and reader, capacity
│   ├── crypto/        PBKDF2, HKDF, AEAD, key exchange
│   ├── format/        envelope, v1–v3 header, ZIP transport
│   ├── photo/         reading and removing photo metadata, one file per format
│   └── compression/
├── ui/            Jetpack Compose screens and view model
└── data/          settings, lockout state, contacts and the wipe password
ios/
├── Veilix/        SwiftUI app; Service/ holds the format and crypto
├── VeilixShare/   share extension that decrypts a picture
├── VeilixClean/   share extension that cleans photos
└── VeilixTests/
docs/FORMAT.md     format specification, shared by both apps
test-vectors/      images written by the iOS app, used by the unit tests
```

## Known limitations

- Android can't decompress **LZFSE** or **LZMA** yet. The iOS app offers both,
  so a message compressed with them on iOS shows "unsupported algorithm" here.
  DEFLATE and no compression work in both directions.
- PNG output only. JPEG can't carry LSB data.
- A payload can use at most about 0.9 bits per colour channel, which is about
  4 MB in a 12-megapixel photo kept at its original size. The app shows how much space is
  left.

## Contributing

Bug reports and ideas are welcome, see [CONTRIBUTING.md](CONTRIBUTING.md). If you
find a security problem, follow [SECURITY.md](SECURITY.md) instead of opening a
public issue.

## License

[Veilix License](LICENSE): you can read the code, check it and build it for
yourself. Copying it into other products, publishing changed versions and
selling it need written permission. This is not an open-source license.

The libraries keep their own licenses, see
[THIRD_PARTY_LICENSES.md](THIRD_PARTY_LICENSES.md).
