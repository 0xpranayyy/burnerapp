# Matchhead

A native iOS wallet for [Burner](https://docs.burner.pro) cards. See balances, activity and collectibles, send and receive,
connect to apps through WalletConnect or the built-in browser, and follow wallets you don't have the card for. The key never leaves the card: every approval is explained in plain words, then needs
your PIN and a tap.

Matchhead isn't affiliated with Burner or Arx.

`design/themes/preview.html` shows the animated themes in a browser, and `design/onboarding.html` is a touchable study of the onboarding.

## Status

Sending, app connections and gas-free USDC haven't been tried with real money or a real card. Start with a card that holds little.

| Checked | How |
| --- | --- |
| Reviewing, signing, wrong PINs and cards, sending, history, spam | Tests of the shipped JavaScript against a **simulated** card and made-up network replies (`npm test` in `signer/`) |
| Balances, prices, names, history | `npm run live` in `signer/`, read-only, against the real networks |
| Server: one-time requests, wrong signer, altered data | `npm test` in `server/` |
| The app | Built, tested and photographed in the Simulator by the `ios-test` workflow in `codemagic.yaml` |

### Keys

Set these as build settings, or in Codemagic's `appstore_credentials` group. Neither goes in the repository.

| Name | What it turns on | Without it |
| --- | --- | --- |
| `WALLETCONNECT_PROJECT_ID` | Connecting to apps | The app says connections aren't available |
| `BLOCKSCOUT_API_KEY` | History and collectibles on Ethereum and Arbitrum, and on Base with a paid plan | Only Optimism and the test networks have them |

## Run it

You need Xcode 26, and for real taps an iPhone on iOS 26 and a paid Apple Developer membership (for the NFC entitlement).

1. Open `ios/Matchhead.xcodeproj`.
2. In the Matchhead target's Signing & Capabilities, choose your team. Change the bundle identifier if it's taken.
3. Run. In the Simulator, a pretend card answers instead of NFC. Its PIN is `123456`.
4. Press ⌘U to run the Swift tests.

First test with a real card: connect it, then check it in Settings, then send a small amount on a test network. A wrong PIN counts against the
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
- Web pages are https only, see an address only after you allow it, and can read the network but not send. Anything they want signed goes
  through the same review, PIN and tap. Only the page itself can ask, never a frame inside it.
- "What should change" is a dry run on the network, and is labelled as an estimate. Tokens we don't recognise are marked.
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

Allo by Josh Puckett is under the SIL Open Font License (`ios/Matchhead/Resources/Allo-OFL.txt`).
libBurner, libHaLo and viem are MIT.
