# Development

## Keys

Set these as build settings, or as secrets in Codemagic's `appstore_credentials` group. Never commit them.

| Name | What it turns on | Without it |
| --- | --- | --- |
| `WALLETCONNECT_PROJECT_ID` | Connecting to apps with WalletConnect | The app says connections aren't available |
| `BLOCKSCOUT_API_KEY` | History and collectibles on Ethereum, Arbitrum and Gnosis, and on Base and Polygon with a paid plan. Blockscout doesn't cover BNB Chain, Avalanche or Linea | Only Optimism, Unichain and the test networks have them |

## Tests

| What | How |
| --- | --- |
| Reviewing, signing, wrong PINs, sending, history, previews | `npm test` in `signer/`, with a **simulated** card and made-up network replies |
| Balances, prices, names and history on the real networks | `npm run live` in `signer/`. It only reads |
| Every kind of send on all ten networks, start to finish | `npm run rehearse` in `signer/`, on throwaway copies of the real networks. Needs [Foundry](https://getfoundry.sh)'s `anvil`. Name networks to run fewer: `npm run rehearse -- 1,8453` |
| The example server | `npm test` in `server/` |
| The app | ⌘U in Xcode, or the `ios-test` workflow in `codemagic.yaml`, which also takes pictures of the screens |

Run `npm ci` in `signer/` and `server/` first. `npm test` in `signer/` also rebuilds the bundles the app ships, so commit those too.

## Testing with a real card

1. Use a card that holds nothing you'd miss.
2. Connect it, then check it in **Settings → your card → Check card**. This doesn't use your PIN.
3. Turn on test networks in Settings and send a small amount there first.

A wrong PIN counts against the card, and 20 in a row lock it for good.

## Artwork

| Command | What it makes |
| --- | --- |
| `node design/artwork.mjs` | The illustrations in the asset catalog |
| `node design/themes/build.mjs` | The themes, and `design/themes/preview.html` |
| `node design/site/build.mjs` | The public website, `docs/index.html`. Build the themes first |
| `node design/onboarding.mjs` | `design/onboarding.html`, a touchable study of the onboarding |

Each theme is one ink still life and one colour. `design/themes/scenes.mjs` draws them, and the build cuts out the parts that move and
saves them as pictures. `motion.js` and `ThemeScene.swift` do the same sums, so change both together. `colors.mjs` works out each theme's
page, box, button and small-print colours, and the build stops if any words would be hard to read.

## Ask for a signature from your own server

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

Release builds of the app accept `https` only. The server keeps requests in memory, so add a database before using it for real.

## Releasing

The `testflight` workflow in `codemagic.yaml` runs the tests, signs a release build and uploads it. The comments at the top of the file list
what it needs. Put `[skip ci]` in a commit message to push without a build.

## App Store and launch pictures

`design/launch/app-store.md` holds the listing, the privacy answers and the notes for App Review. `node design/launch/build.mjs <screenshots> <output>`
makes the pictures and the film, from the `shots.zip` of an `ios-test` build.

## The website

`node design/site/build.mjs` writes it into `docs/`, from the same art and colours as the app. Run `design/site/art.py`
first if the themes changed. Preview the folder through a local server, not by opening the file.
[matchhead.vercel.app](https://matchhead.vercel.app)
serves that folder, with the settings in `vercel.json`.
