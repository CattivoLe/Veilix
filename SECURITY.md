# Security

## Reporting a vulnerability

Please don't open a public issue. Use GitHub's
[private vulnerability reporting](../../security/advisories/new) for this
repository instead.

Useful reports include:

- a way to recover a payload, its length, or the fact that one is present
  without the password, faster than guessing passwords, or without the
  contact's key;
- a way to get between two people exchanging keys so that both phones still show
  the same numbers, or to read contacts without the phone's own unlock;
- a sign that tells whether a wipe password is set, or that it was just used;
- an image that Veilix encodes but can't decode, or that decodes to the wrong
  data;
- a crafted image or ZIP that crashes either app, uses unbounded memory, or writes
  a file outside the place you chose.

## Scope

[README → What it does not protect against](README.md#what-it-does-not-protect-against)
lists the known limits. Statistical detection of LSB embedding is expected, so
it isn't a vulnerability on its own, but a detector that works at small payload
sizes is interesting and welcome as an issue.

The cryptography comes from the platform: `javax.crypto` on Android, CryptoKit
and CommonCrypto on iOS, with AES-GCM, ChaCha20-Poly1305 and ECDH on P-256. Keys
of contacts are kept by the iOS Keychain and Android Keystore. Veilix's own code
covers key derivation, position selection, the key exchange messages, the
container format and its parsers. That is where review is most
useful.
