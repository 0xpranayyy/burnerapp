<div align="center">

# Matchhead

**A native iPhone wallet for [Burner](https://docs.burner.pro) cards.**<br>
Read it in plain words, enter your PIN, tap your card. The key never leaves the card.

[Website](https://matchhead.vercel.app) · [Features](#features) · [Run it](#run-it) · [How it works](docs/how-it-works.md) · [Security](SECURITY.md) · [Support](#support)

<a href="https://buymeacoffee.com/iampranay"><img height="44" alt="Buy me a coffee" src="https://img.buymeacoffee.com/button-api/?text=Buy%20me%20a%20coffee&amp;emoji=&amp;slug=iampranay&amp;button_colour=40DCA5&amp;font_colour=ffffff&amp;font_family=Cookie&amp;outline_colour=000000&amp;coffee_colour=FFDD00"></a>

<img src="docs/screens.webp" width="860" alt="Four Matchhead screens: the wallet in the Blossom and Moonflower themes, the approval screen for sending 0.001 ETH, and Explore.">

</div>

> [!WARNING]
> Matchhead is early software, and nobody has audited it. Sending and app connections haven't been confirmed with a real card and
> real money yet. Use a card that holds little. Matchhead isn't affiliated with Burner or Arx.

## Features

- **Tap to sign.** libBurner runs inside the app, and Core NFC carries its commands to the card.
- **Plain-language review.** See what a request does, who asked and what should change, before your PIN.
- **Balances, activity and collectibles** on Ethereum, Base, Optimism, Arbitrum, Polygon, BNB Chain,
  Avalanche, Gnosis, Unichain and Linea, with likely spam hidden.
- **Send** in dollars or tokens, to an address, an ENS name, a contact or another of your wallets.
- **Use apps** through WalletConnect or the built-in browser.
- **Several wallets.** Keep all your cards and swipe between them, or follow an address without having its card.
- **Eight ink-drawn themes** that move: blossom, meadow, koi, grove, foxglove, tulip, moonflower and wisteria.

## Run it

You need Xcode 26. For real taps you also need an iPhone on iOS 26 and a paid Apple Developer membership, because Apple requires one for NFC.

1. Open `ios/Matchhead.xcodeproj`.
2. In the Matchhead target's **Signing & Capabilities**, choose your team, and change the bundle identifier to one of your own.
3. Run. In the Simulator a pretend card answers instead of NFC. Its PIN is `123456`.

App connections and full history need [two free keys](docs/development.md#keys). Everything else works without them.

> [!CAUTION]
> 20 wrong PINs in a row lock a Burner card for good. Matchhead never retries a PIN by itself.

## What's where

| Folder | What it holds |
| --- | --- |
| [`ios/`](ios) | The SwiftUI app and its tests |
| [`signer/`](signer) | TypeScript that runs inside the app: libBurner, request parsing, risk checks and network reads |
| [`server/`](server) | An optional example server that asks for signatures and checks them |
| [`design/`](design) | The source of the illustrations and themes, with previews you can open in a browser |
| [`docs/`](docs) | [How it works](docs/how-it-works.md) and [development](docs/development.md) |

## Support

Matchhead is free. If it's useful to you, you can help keep it going:

<a href="https://buymeacoffee.com/iampranay"><img height="50" alt="Buy me a coffee" src="https://img.buymeacoffee.com/button-api/?text=Buy%20me%20a%20coffee&amp;emoji=&amp;slug=iampranay&amp;button_colour=40DCA5&amp;font_colour=ffffff&amp;font_family=Cookie&amp;outline_colour=000000&amp;coffee_colour=FFDD00"></a>

Bug reports and pull requests help too. Start with [CONTRIBUTING.md](CONTRIBUTING.md).

## Thanks

- [Allo](https://github.com/joshpuckett/allo) by Josh Puckett, under the [SIL Open Font License](ios/Matchhead/Resources/Allo-OFL.txt)
- [libBurner](https://docs.burner.pro) and libHaLo by Arx, and [viem](https://viem.sh), all MIT
- [Reown Swift](https://github.com/reown-com/reown-swift), for WalletConnect, under the [WalletConnect Community License](signer/licences/reown.txt). Portions © 2025 Reown, Inc. All Rights Reserved

## Licence

The code is [MIT](LICENSE). **The Matchhead name, logo and artwork are not**: all rights reserved, see [BRAND.md](BRAND.md).

Everything the app includes keeps its own licence, listed in the app under **Settings → Licences**. The Allo font keeps its own licence, linked above. The Burner card photos in `docs/img` belong to Arx Research and aren't covered by it. "Burner" belongs to its owners.
