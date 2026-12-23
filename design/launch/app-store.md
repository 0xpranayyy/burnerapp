# App Store listing

What goes into App Store Connect. Text in code blocks is ready to paste. Pictures come from `design/launch/build.mjs`.

## App information

| Field | Value |
|---|---|
| Category | Finance. Second: Utilities |
| Privacy policy | `https://matchhead.vercel.app/privacy` |
| Support | `https://github.com/0xpranayyy/burnerapp/issues` |
| Marketing | `https://matchhead.vercel.app` |
| Price | Free, with no in-app purchases |

Name (30 characters at most)

```name
Matchhead: NFC Card Wallet
```

Subtitle (30 at most)

```subtitle
For Burner hardware cards
```

Promotional text (170 at most, can change any time)

```promo
Your wallet is a card. Read what you're signing in plain words, type your PIN, and tap your Burner to approve. The key never leaves the card.
```

Keywords (100 at most)

```keywords
crypto,ethereum,hardware,cold,tap,sign,usdc,base,polygon,web3,defi,nft,token,send,eth,secure,key
```

Description (4,000 at most)

```description
Matchhead turns your iPhone into the screen for your Burner card. The card holds the key. Your phone shows you what you're about to sign, and nothing happens until you type your PIN and tap.

You need a Burner card for Ethereum to send or sign. Without one, you can still follow any Ethereum address and look around.

READ IT BEFORE YOU SIGN IT
• See what leaves, what arrives, who asked and what it costs, in plain words
• Get a warning for unlimited approvals, look-alike addresses and unusually high fees
• Open the full details whenever you want them

EVERYTHING A WALLET SHOULD DO
• Send and receive on Ethereum, Base, Optimism, Arbitrum, Polygon, BNB Chain, Avalanche, Gnosis, Unichain and Linea
• Enter an amount in dollars or tokens, and send to an address, a name or a contact
• See balances, prices, activity and collectibles
• Take back old permissions with Revoke, one tap away in the browser

YOUR APPS, INSIDE
• Browse to an app, connect, and approve with a tap
• Swipe up to see your open pages as a deck, and drag one down to put it away
• Or connect with WalletConnect from another device
• A site sees your address only if you allow it

ALL YOUR CARDS
• Add as many Burners as you like and swipe between them
• Check a card's health and change its PIN
• Give each card its own look, from eight hand-inked themes that move

PRIVATE BY DEFAULT
• No account, no ads and no analytics
• Lock the app with Face ID or a passcode
• Your PIN is used for one tap and never stored

GOOD TO KNOW
The card's key can't be copied by this app or recovered by us. Too many wrong PINs in a row lock a card for good, so keep your PIN safe. Transactions can't be undone. Some networks don't show full history or collectibles yet.

Matchhead is open source and made independently. It isn't made or endorsed by Burner. It doesn't sell, exchange or hold crypto, and nothing in it is financial advice.
```

## Pictures

6.9-inch, 1320 × 2868, in this order: wallet, review, cards, send, explore, themes. App Store Connect scales them for smaller iPhones.
Take the final set from a wallet you own: set `TOUR_ADDRESS` in the `ios-test` workflow to its address, then run the script again.

## App privacy

- **Does the app collect data?** Yes. We keep none ourselves, but network servers and indexers see your address and may keep it.
- **Type:** Financial Info, then Other Financial Info (wallet addresses and transactions).
- **Used for:** App Functionality only.
- **Linked to the person?** Yes, to be safe, because an address identifies a wallet.
- **Used for tracking?** No.

`PrivacyInfo.xcprivacy` says the same. WalletConnect's own usage events are switched off in `WalletConnectLink.swift`. If that ever changes,
add Usage Data here and to the privacy page. Pages in the browser are the open web, so they aren't declared.

## Age rating

Answer yes to **Unrestricted Web Access**, because the browser opens any address. Answer no to gambling, and to everything else.
Apple works out the rating from that.

## Encryption

The app uses HTTPS, WalletConnect's encrypted messages, and standard signing and hashing (secp256k1, Keccak, SHA-2, PBKDF2) from its own libraries.
None of it is secret or home-made. So it uses encryption, with **standard algorithms in addition to Apple's own**. App Store Connect then says
whether a document is needed, for example to sell in France. The person submitting is responsible for this answer.

## Notes for App Review

Fill in the square brackets first.

```review
Matchhead is a self-custody wallet for Burner, a physical NFC card that holds an Ethereum private key (burner.pro). The app never holds keys or customer funds, and it doesn't sell, exchange or broker crypto. Third-party sites open in a general web browser inside the app.

SEE IT WORKING WITH A CARD
Video of a real card, from connecting to a confirmed payment: [link to video]
We can send a test card on request: [contact email]

TRY IT WITHOUT A CARD
1. Open the app and tap Skip, then Connect later. Skip the lock and notification steps.
2. On the Wallet tab, tap Follow a wallet without its card.
3. Enter vitalik.eth, a well-known public address, and follow it.
4. Balances, activity, collectibles, themes, settings and the browser now work. Sending and signing need a card.

PERMISSIONS
NFC: talks to the card (ISO 7816, applications 481199130E9F01 and A0000009490148614C6F). Camera: scans payment and WalletConnect codes. Face ID: locks the app. Notifications: says how a transaction ended, made on the device. Local network: only if someone opens a link to a server on it.

No account or sign-in is needed.
```
