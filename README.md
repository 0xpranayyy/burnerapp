# Ember

A native iOS app for approving wallet requests with a [Burner](https://docs.burner.pro) card.
It opens an EIP-712 request, explains it in plain words, asks for your PIN and a tap, then verifies the signature.

"Ember" is a working name. It isn't affiliated with Burner or Arx.

![Layout study for the main screens](design/preview.png)

_This is a layout study made in HTML from the app's measurements, not a screenshot of the app._

`design/onboarding.html` is a touchable study of the onboarding: open it in a browser and strike the match. It uses the app's art, positions and timings, but browsers can't play the haptics.

## Status

Not yet run on an iPhone or with a real Burner. Do both, with a card that holds no funds, before trusting it.

| Checked | How |
| --- | --- |
| Request review, signing, PIN and wrong-card handling | 22 tests of the shipped JavaScript against a **simulated** card written from libHaLo's encoder |
| Server: one-time requests, wrong signer, altered data | 4 tests |
| Swift code | Type-checked on Linux against hand-written stand-ins for Apple's frameworks, **not** built with Xcode |

## Run it

You need Xcode 26, and for real taps an iPhone on iOS 26 and a paid Apple Developer membership (for the NFC entitlement).

1. Open `ios/Ember.xcodeproj`.
2. In the Ember target's Signing & Capabilities, choose your team. Change the bundle identifier if it's taken.
3. Run. In the Simulator, a pretend card answers instead of NFC. Its PIN is `123456`.
4. Press ⌘U to run the Swift tests.

First test with a real card: connect it, then approve the practice "sign-in message". A wrong PIN counts against the
card, and 20 in a row lock it permanently.

### Send a request from your own server

```bash
cd server && npm install
```

```bash
REQUEST_TOKEN=change-me-to-something-long PUBLIC_URL=http://your-mac.local:8787 npm start
```

In a second terminal, print a QR code for the app to scan:

```bash
REQUEST_TOKEN=change-me-to-something-long PUBLIC_URL=http://your-mac.local:8787 npm run request -- 0xYourBurnerAddress
```

Release builds accept `https` only. The server keeps requests in memory, so add a database before using it for real.

## How it fits together

| Folder | What it does |
| --- | --- |
| `ios/` | The SwiftUI app. Core NFC carries the card's commands. |
| `signer/` | libBurner, libHaLo and viem, bundled to run in JavaScriptCore. Also the request parser and risk checks. |
| `server/` | Issues requests and accepts one valid signature for each. |
| `design/` | Source of the illustrations and the layout study. |

After changing `signer/`, run `npm test` there. It rebuilds the bundles that the app ships, so commit those too.

### Safety rules in the code

- One parser produces both what you see and what gets signed. Fields that would be shown but not signed are refused.
- The card is only ever asked to sign the digest you reviewed.
- Before the PIN is used, the app checks that it's the connected card, that it isn't locked, and that it has fewer than
  5 recorded failures. A failed PIN is never retried.
- The PIN is turned into the chip's PIN digest in Swift. It is never stored and never enters JavaScript.
- Token names come from a short built-in list, matched by network and address. A request's own claims are labelled as claims.
- Anything the app can't explain says so, and needs an extra confirmation.
- Signatures go back only to the URL the request came from, and redirects are refused.

### Limits

It signs typed data only, not transactions. It explains ERC-2612 permits, DAI permits, Permit2, USDC-style transfer
authorisations and contract-free messages. Everything else, including marketplace orders, is shown field by field with a
warning. Connecting to dapps through WalletConnect isn't built.

## Licences

Allo by Josh Puckett is under the SIL Open Font License (`ios/Ember/Resources/Allo-OFL.txt`).
libBurner, libHaLo and viem are MIT.
