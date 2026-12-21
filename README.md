# Wiska

Private, on-device dictation for macOS. Hold **fn**, speak, release — your words appear wherever the cursor is, cleaned up and formatted for the app you're in. Nothing you say leaves your Mac.

<p align="center">
  <img src="docs/images/settings-models.png" width="420" alt="Settings → Models: Parakeet, KB-Whisper and Gemma, downloaded and updated on request">
</p>

**Version: 1.4.6** · also shown in Settings → Help → About

## What's new in 1.4.6

- **Dictation works next to a password field.** A password field left open in another app (secure input is system-wide) no longer stops dictation everywhere. Wiska refuses only when the text would go into a password field, and then the text isn't lost: it is copied for a minute (hidden from clipboard managers, not sent to your other devices) and the message names the app. This also covers switching apps before the paste, fn+⌃ commands and "Copy to clipboard only". A password manager's copied password that Wiska puts back after a dictation is cleared a minute later.
- **Safer cleanup.** The model can no longer turn a question into a statement ("can you tell me if the store is open" → "The store is open.") or drop a "not", in any language — while repeated or corrected negations, false starts and sentences joined with a comma still get cleaned up.
- **Voice commands.** "3 Komma 5" writes 3,5 (and English "1 comma 2" a list); "version 2 punkt 1" stays as said; "delete last sentence" handles Spanish "Así es.", French "M. Dupont" and Italian "ad es.".
- **Models.** A failed model update finished with Try again, a cancelled update and a choice changed during an update all keep your choice of model.
- **Smaller fixes.** Transcribe Audio File opens on the right tab; Paste Last survives deleting an older entry with the same text; a dictation copied because you switched apps counts as delivered; two copies of Wiska no longer delete each other's meeting recordings.
- From 1.4.5: meetings are kept until transcribed, safer cleanup, and voice command and model fixes.

Older versions: see [CHANGELOG.md](CHANGELOG.md).

## Download

**[Download Wiska for macOS (Wiska.zip, about 21 MB)](https://github.com/jozeta/Wiska/releases/latest/download/Wiska.zip)** — or see all [releases](https://github.com/jozeta/Wiska/releases).

Requires macOS 26 or later on Apple Silicon. Unzip and move **Wiska.app** to your Applications folder, then open it.

Wiska is signed with a Developer ID and **notarized by Apple**, so it opens like any other app (from version 1.3.1; older releases showed an "Apple could not verify…" warning). The SHA-256 checksum of each `Wiska.zip` is on its [release page](https://github.com/jozeta/Wiska/releases) if you want to check your download: `shasum -a 256 ~/Downloads/Wiska.zip`.

Wiska updates itself: it checks GitHub once a day and offers new versions (or use **Check for Updates…** in its menu). Updates are verified with Wiska's signing key before they're installed.

Wiska then asks for the permissions it needs — **Microphone** (to hear you), **Accessibility** and **Input Monitoring** (to notice the fn key and paste the text). Everything is processed on your Mac; see [Privacy](#privacy).

**Updating to 1.3.1 from an older version:** because Wiska is now signed differently, macOS asks for these permissions once more. If Wiska says *Setup needed* although a switch in System Settings looks on, turn that switch off and on again.

## Features

- **Push-to-talk anywhere** — hold fn to dictate into any app; release and the text is pasted at the cursor.
- **Hands-free** — double-tap fn and keep talking; tap fn to finish (or let it stop after a configurable silence). Esc cancels.
- **Four looks for dictation** — a capsule dropping from the notch, a bar growing out of both sides of it, a Magical Orb of voice-driven fire, or Clippy, a paperclip assistant. See [Dictation themes](#dictation-themes).
- **Live preview** — your words appear as you speak (with Apple's speech engine): scrolling under the waveform in the notch capsule, or in Clippy's speech bubble.
- **Nine languages** — English, Svenska, Deutsch, Français, Español, Italiano, Português, Dansk and Nederlands, with auto-detect, a toggle, or a hotkey per language (fn+⇧).
- **Two speech engines** — Apple's on-device speech recognition or NVIDIA Parakeet (runs locally on the Neural Engine), chosen per language.
- **Smart cleanup** — filler words and false starts removed by Apple Intelligence on-device, with a safety check that never lets the model answer or invent text.
- **Styles per app** — Casual in Messages and Slack, Formal in Mail, exactly-what-you-said in terminals and code editors. Spoken lists become numbered lists, emails get their greeting and sign-off on their own lines, and numbers become digits ("three thirty" → 3:30).
- **Voice commands** — "new line", "new paragraph", "scratch that" (removes everything before it), "delete last sentence" or "undo that", and punctuation said aloud ("comma", "question mark", "full stop"…), in every language.
- **Edit by voice** — select text, hold **fn+⌃**, say "make this more formal" or "translate to Swedish", and the selection is rewritten in place (⌘Z undoes it).
- **Write with nothing selected** — hold fn+⌃ with the cursor in a text field and say what to write ("reply that I'll be there at three"). Wiska uses the text around the cursor (read on your Mac, never stored) as context.
- **Saved commands** — name instructions you use often ("formal", "fix", "shorter", "bullets" ship by default) and start a command with the name. Settings → Commands.
- **Local model (optional)** — download Gemma 4 E4B (5.2 GB) in Settings → Models, then choose it in Settings → Cleanup, for better grammar and Swedish, also on Macs without Apple Intelligence. *Fix grammar* corrects mistakes like "I has a apple". *Compare models…* shows how it does against Apple Intelligence on your Mac. Gemma and KB-Whisper are let go from memory after 10 minutes unused (change it in Settings → Models → Memory).
- **KB-Whisper for Swedish (optional)** — download the National Library of Sweden's Whisper (1.1 GB) in Settings → Models and switch it on in Settings → Speech; Swedish dictations are re-transcribed by it for fewer mishearings. *Compare on my voice…* measures each engine on your own reading.
- **Personal dictionary** — names and terms spelled your way, plus custom replacements. When you fix a misheard name right after dictating, Wiska suggests adding it (Settings → Dictionary; only the word pair is kept).
- **History** — search and filter past dictations, see exactly what cleanup changed, and track words per day, time saved, top apps and languages. Kept for as long as you choose (or not at all).
- **Insert or copy** — paste into the active app, or only copy to the clipboard.
- **Paste the last dictation again** — ⌃⌥V (or another shortcut, Settings → General) or the menu, when the text landed in the wrong place.
- **Transcribe audio files** — voice memos, meetings, interviews (up to three hours; m4a, mp3, wav…) to text with your speech engine settings, optionally cleaned up like a dictation (fillers out, punctuation fixed; words like "new line" stay words): Wiska's menu → Transcribe Audio File….
- **Record meetings** — Wiska's menu → Record Meeting… records a call (Zoom, Teams, FaceTime…) and your microphone, then writes a transcript with times. With *Identify speakers* (a 21 MB model, downloaded in Settings → Models) the people on the call are told apart by voice — Speaker 1, Speaker 2… — and you name them afterwards (setting *People on the call* helps most when voices sound alike); someone talking over another is marked, and without headphones the call leaking into your microphone is left out of your lines; with *Write notes* Apple Intelligence or Gemma adds a summary, decisions and action items with who owns them. Needs the Screen & System Audio Recording permission — optional, and only for this: allow it in setup or when you first record; the audio is deleted once it's transcribed. Use headphones for a clean split, and tell the others you're recording.
- **Speed stats** — History → Stats shows how long each speech engine typically takes from releasing fn to the text, split into transcription, cleanup and paste.
- **Automatic updates** — Wiska checks GitHub for new releases and installs them itself (Settings → General → Updates).

## Dictation themes

Pick how dictation looks in **Settings → Appearance**; the change applies at once, even mid-dictation. Every theme shows the same dictation — only the look differs.

<p align="center">
  <img src="docs/images/settings-appearance.png" width="420" alt="Settings → Appearance: the four themes with live previews, and the Magical Orb's settings">
</p>

- **Notch Dropdown** (the default) — a capsule drops down from the notch with a live waveform and, optionally, your words scrolling beneath it.
- **Expanded Notch** — a bar exactly as tall as the notch grows out of both its sides: what Wiska is doing on the left, the waveform on the right. No text, just state and sound.
- **Magical Orb** — a floating ball of fire (drawn on the GPU) that breathes slowly while idle, flares up with your voice — each pitch band pushes its own part of the flames — and roars while Wiska transcribes, with wavy rings floating round it. Drag it anywhere; choose its size (120–480 pt) and whether it floats above your windows or sits on the desktop. It uses your highlight colour.

<p align="center">
  <img src="docs/images/theme-orb.png" width="200" alt="The Magical Orb at rest">
</p>

- **Clippy** — a paperclip assistant who listens along, shows your words in a speech bubble, and keeps busy while idle: he blinks, glances around, pulls faces (angry, happy, questioning, pondering, surprised, smug) and about once a minute does a trick — a spin, a nap, a cartwheel, a dance, a trampoline, peekaboo, a jelly wobble, a moonwalk, a dizzy spell or the hiccups. Drag him anywhere, resize him, and if you like, let his eyes follow your mouse pointer.

<p align="center">
  <img src="docs/images/theme-clippy.png" width="520" alt="Clippy idling: looking out, a smug squint, curious, and mid-cartwheel">
</p>

The orb and Clippy never take focus from the app you're dictating into, and clicking them never starts a dictation. They stay where you leave them, and are moved back on screen if a display goes away. With *Reduce motion* turned on (System Settings → Accessibility), they hold still.

Clippy here is an original drawing in the spirit of the Office assistant; Wiska isn't affiliated with Microsoft.

## Requirements

- macOS 26 or later on Apple Silicon.
- For cleanup and editing by voice: Apple Intelligence turned on, **or** the optional Gemma model (Settings → Models). Dictation itself works without either.
- Optional downloads (Settings → Models): Parakeet (470 MB), KB-Whisper for Swedish (1.1 GB), Gemma 4 E4B (5.2 GB). They aren't part of the app and are fetched only when you ask.

## Screenshots

<table>
<tr>
<td align="center"><img src="docs/images/settings-general.png" width="380" alt="General settings"><br>General — push-to-talk, hands-free, edit by voice</td>
<td align="center"><img src="docs/images/settings-cleanup.png" width="380" alt="Cleanup settings: language model, Fix grammar, styles per kind of app"><br>Cleanup — language model, Fix grammar, a style per kind of app</td>
</tr>
<tr>
<td align="center"><img src="docs/images/settings-models.png" width="380" alt="Models: download, remove and update every model"><br>Models — every optional model in one place, with update checks</td>
<td align="center"><img src="docs/images/settings-commands.png" width="380" alt="Saved commands"><br>Commands — name the instructions you use often</td>
</tr>
<tr>
<td align="center"><img src="docs/images/settings-appearance.png" width="380" alt="Appearance: the four dictation themes and the orb's settings"><br>Appearance — four dictation themes, the orb's size and placement</td>
<td align="center"><img src="docs/images/settings-appearance-clippy.png" width="380" alt="Appearance with Clippy chosen: his size, following the pointer, window behavior"><br>Appearance → Clippy — size, eyes that follow the pointer, on top or on the desktop</td>
</tr>
</table>

## Using Wiska

| Do this | To |
|---|---|
| Hold fn, speak, release | Dictate |
| Hold fn+⇧ | Dictate in your second language |
| Double-tap fn · tap fn | Start / finish hands-free |
| Esc, or any other key while holding fn | Cancel |
| Select text, hold fn+⌃, say an instruction | Edit the selection |
| Nothing selected, hold fn+⌃, say what to write | Write at the cursor |
| Hold fn+⌃, start with a saved command ("formal") | Use its instruction |
| ⌃⌥V | Paste the last dictation again |

With the Magical Orb or Clippy, drag them with the mouse to move them.

Tip: set **System Settings → Keyboard → "Press 🌐 key to" → Do Nothing**, so fn doesn't also open the emoji picker.

Settings has a **Help** tab with examples, voice commands for each of your languages, and troubleshooting.

## Privacy

Speech recognition, cleanup and editing all run on your Mac. Wiska makes no network requests except downloading models when you ask for them (Apple's language assets, or Parakeet, KB-Whisper, Gemma and the speaker identification model from Hugging Face in Settings → Models) and, for downloaded models, a small check whether a newer version exists (weekly by default) — turn it off with Settings → Models → Check for model updates → Never. Once a day Wiska also asks GitHub whether a newer Wiska exists (it sends nothing about you) — turn it off in Settings → General → Updates. History is stored locally in `~/Library/Application Support/Wiska` and can be turned off.

## When something goes wrong

Wiska writes what it does to the macOS log. Each dictation gets a line for each step: which engine and language, how many words, how long each step took, and why a step failed. To see the last hour, run this in Terminal:

```sh
/usr/bin/log show --last 1h --predicate 'subsystem == "Wiska"' --style compact
```

You can also open Console.app and search for `subsystem:Wiska`. The log never contains what you said, your selection or the text around your cursor: only word counts, timings and error types. That makes it safe to paste into a bug report.

## Building from source

1. Install Xcode 26, and its Metal Toolchain (needed by the MLX and whisper.cpp engines and the Magical Orb's shader): `xcodebuild -downloadComponent MetalToolchain`.
2. Copy `Local.xcconfig.example` to `Local.xcconfig` and set your `DEVELOPMENT_TEAM`.
3. Build and run the `Wiska` scheme in `Wiska.xcodeproj`, or from the terminal:

   ```sh
   xcodebuild -project Wiska.xcodeproj -scheme Wiska -allowProvisioningUpdates -derivedDataPath build build
   open build/Build/Products/Debug/Wiska.app
   ```

The app's logic lives in the Swift package `WiskaKit` (modules Core, Hotkey, Audio, SpeechToText, Parakeet, KBWhisper, LocalModel, Cleanup, Injection, Dictation, HUD, Preferences, History, Updates). Run its tests with:

```sh
cd WiskaKit && swift test
```

Design notes and implementation plans for each milestone are in `docs/superpowers/`.

To make a release, `scripts/release.sh NOTES.md` builds the app, signs it with the Developer ID, has Apple notarize it, zips it and writes the Sparkle `appcast.xml` that existing copies update from, with the release notes shown in their update window (see the comments at its top). A build of your own checks the same GitHub feed, but it only installs updates signed with this project's key.

## License

[MIT](LICENSE) © 2026 Johan Zetterström
