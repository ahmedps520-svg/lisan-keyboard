# Lisan – Translate Keyboard

An iPhone keyboard that translates while you type. Pick the language you type in and the language they read, pick a tone, and type normally in WhatsApp, iMessage, Instagram, Safari or any other app: the translation goes straight into your message.

## What's in here

| Folder | What it is |
|---|---|
| `ios/Lisan/` | The app you open: setup, languages, tones, themes, a "Try it" screen, privacy page |
| `ios/LisanKeyboard/` | The keyboard itself (a keyboard extension) |
| `ios/Shared/` | Code both use: languages, tones, themes, settings, the translator |
| `ios/project.yml` | The Xcode project, described for XcodeGen (no hand-edited `.pbxproj`) |
| `worker/` | The translation server, a Cloudflare Worker that holds the AI key |
| `.github/workflows/ios.yml` | Builds the app on a GitHub Mac and, when switched on, uploads it to TestFlight |
| `docs/privacy.html` | Privacy policy for the App Store listing |

## How translation works

1. You type with Lisan's own keys. What you type collects in the bar above the keys.
2. After a short pause in typing (or at each space), the keyboard sends the text, the two languages and the tone to the Lisan server.
3. The server asks Claude for a natural translation (slang, emojis, punctuation and tone kept) and sends back only the translation.
4. **Live mode** (default): the translation is written into the message and replaced as it improves. **Tap to insert**: it waits in the bar until you tap it.
5. Return, or the round button, keeps the translation and starts a new message. When the app clears the text box after you send, Lisan starts fresh on its own.

**Backup engine:** Apple's on-device translation (iOS 26+) is used when there's no connection, when Full Access is off, or when "On-device only" is picked. It's free and private, but has no tones.

**Both directions:** swap the languages with the arrows, and use the reader button (top right of the keyboard) to translate a message someone sent you after copying it.

## Why Full Access

iOS keeps keyboards offline unless the user allows Full Access. Lisan needs it to reach the translation server (and for copy/paste and haptics). Without it, Lisan still works as a normal keyboard and can use Apple's offline translation, which App Store rule 4.4.1 requires.

## The translation server (`worker/`)

The easy way, from GitHub:

1. Add repository secrets (Settings → Secrets and variables → Actions → New repository secret):
   - `ANTHROPIC_API_KEY`: an API key from console.anthropic.com (paid by usage)
   - `CLOUDFLARE_API_TOKEN`: a Cloudflare API token made from the "Edit Cloudflare Workers" template
   - `CLOUDFLARE_ACCOUNT_ID`: shown on the right of the Cloudflare dashboard's Workers page
   - `LISAN_CLIENT_KEY` (optional): any long random string; the app is built with the same one
2. The server goes online on the next change to `worker/`, or run **Actions → Translation server → Run workflow** and pick the model.
3. Put the address the run prints into `LISAN_PROXY_URL` in `ios/project.yml` (or the repository variable of the same name).

Or by hand: `cd worker && npm install && npx wrangler login && npx wrangler secret put ANTHROPIC_API_KEY && npx wrangler deploy`.

Model: `claude-haiku-5-5` (the default) is fast and cheap. `claude-opus-5-5` gives the most natural translations at about 40 times the price (about half a US cent per translation request).

## Building and TestFlight

A push to `main` compiles the app on a GitHub Mac, and also signs and uploads it to TestFlight once the Apple secrets below are set. To set that up:

1. Create the app record in App Store Connect: Apps → + → New App · iOS · name "Lisan – Translate Keyboard" · English (U.S.) · bundle ID `site.mamar.lisan` · SKU `lisan-keyboard`. (The workflow registers the bundle IDs itself on its first run, so the bundle ID appears in the list after one `full` run.)
2. Add repository secrets: `ASC_KEY_ID`, `ASC_ISSUER_ID`, `ASC_KEY_P8` (an App Store Connect API key with the Admin role), `APPLE_TEAM_ID`, and `LISAN_CLIENT_KEY` (the same random string as the server's `CLIENT_KEY`).
3. Push to `main` (or run **Actions → iOS app → Run workflow → mode = full**).

Each build goes to the internal TestFlight group "My Devices", which holds every App Store Connect user of the team, with no Apple review. For a public link that any Apple ID can open, also add `REVIEW_FIRST_NAME`, `REVIEW_LAST_NAME`, `REVIEW_PHONE` and `REVIEW_EMAIL` (the contact for Apple's beta review, which takes about a day).

The run summary says where the build went.

Bundle IDs: app `site.mamar.lisan`, keyboard `site.mamar.lisan.keyboard`, app group `group.site.mamar.lisan`.
