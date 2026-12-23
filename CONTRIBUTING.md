# Contributing

Thanks for helping. Small, focused pull requests are easiest to review. For anything big, open an issue first.

1. Set up with the [development guide](docs/development.md).
2. Make your change, and add a test if it affects what gets shown or signed.
3. Run `npm run typecheck && npm test` in `signer/`, `npm test` in `server/`, and ⌘U in Xcode, for the parts you touched.
4. If you changed `signer/`, commit the rebuilt files in `ios/Matchhead/Resources/` too.

A few things to keep:

- Changes to signing must follow the [safety rules](docs/how-it-works.md#safety-rules).
- Text in the app is short and plain, and never claims more than the app knows.
- Animations respect Reduce Motion, and everything works with VoiceOver and larger text.
- Code you send in is shared under the [MIT licence](LICENSE). The name, logo and art are [reserved](BRAND.md).
- Never commit keys. Never test with a card you can't afford to lose.
