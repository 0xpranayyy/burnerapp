# Security

Matchhead is early software and hasn't had an independent audit. Use a card that holds little. The rules it follows are in
[how it works](docs/how-it-works.md#safety-rules).

## Reporting a problem

**Please don't describe a security problem in a public issue.** If the repository's **Security** tab offers **Report a vulnerability**, use
that: only the maintainer sees it. Otherwise open an issue that says only that you've found one, and the maintainer will arrange a private
way to talk.

Never send anyone your PIN, your card's backup or a private key. No one working on Matchhead will ask for them.

## Most useful to hear about

- A request that gets signed but isn't what the review screen showed
- A way for a web page or app to get a signature, or an address, without approval
- The PIN being stored, logged or sent anywhere
- Anything that makes the app use up PIN attempts by itself
