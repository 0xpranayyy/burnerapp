# How it works

```mermaid
flowchart LR
  A[Send screen, web page,<br>WalletConnect or QR code] --> B[signer: parse and explain]
  B --> C[You review it]
  C --> D[PIN, then tap]
  D --> E[Burner card signs]
  E --> F[signer: check the signature]
  F --> G[Network or app]
```

- **The app** (`ios/`) is SwiftUI. `Engine/CardReader.swift` carries commands to the card over Core NFC.
- **The signer** (`signer/`) bundles libBurner, libHaLo and viem into one file that runs in JavaScriptCore. It has no network access of
  its own: the app makes its requests for it.
- **The browser** (`ios/Matchhead/Engine/Browser.swift`) gives web pages the standard wallet interface (EIP-1193 and EIP-6963).

## Safety rules

**What you see is what gets signed**

- One parser produces both. Fields that would be shown but not signed are refused.
- The card is only ever asked to sign the digest you reviewed.
- Token names come from a list matched by network and address. A request's own claims are labelled as claims.
- Anything the app can't explain says so, and needs an extra confirmation.
- "What should change" is a dry run on the network, and is labelled as an estimate. Tokens we don't recognise are marked.

**Your PIN**

- It's turned into the chip's PIN digest in Swift. It's never stored and never enters JavaScript.
- Before using it, the app checks that this is the connected card and that the card isn't locked. It stops if the card has recorded 10
  wrong PINs, or reports that it's on its last try.
- A failed PIN is never retried.

**Web pages and apps**

- Pages are https only. They see an address after you allow it, and can read the network but not send.
- Anything they want signed goes through the same review, PIN and tap. Only the page itself can ask, never a frame inside it.
- WalletConnect's warnings about scams and mismatched sites are shown before you decide.
- For requests from a server, signatures go back only to the URL the request came from, and redirects are refused.

## Limits

- History and collectibles on Base need a paid Blockscout plan.
- Swapping and buying aren't built in. Use an app in Explore.
- Setting up a new card, changing its PIN and backing it up are done in BurnerOS.
- Gas-free USDC goes through Burner's relay. Your approval covers the amount but not the recipient, and the app says so before you use it.
