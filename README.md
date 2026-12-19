# AdrenaLinn III Editor

A native macOS editor and librarian for the Roger Linn Design **AdrenaLinn III** guitar effects pedal and drum machine. It shows every setting of the pedal on one screen, sends each change to the pedal as you make it, and follows the pedal when you turn its knobs.

The interface is available in English and French (it follows the language of the Mac, or can be chosen in the settings).

![The main window](docs/screenshot-main.png)

## Features

- **Main window laid out like the pedal**: the MAIN band (preset, drumbeat, tempo, volume) and the five rows of the preset grid (MOD FX, AMP, PEDALS, DELAY, CMP REV). Each cell also gives direct access to the setting the pedal reaches through its Details menu.
- **Drumbeat window**: the whole two-bar pattern on one step grid (kick, snare, hi-hat, percussion; three rows each), with sounds, volumes, FX send, treble/distortion, timebase and tempo.
- **Sequencer window**: the 32-step user sequence of the tremolo, filter and arpeggiator effects, with levels, envelopes, editing tools and a library of sequences.
- **Playing position**: a bar follows the drumbeat and the sequence as they play (with the pedal's SYNC set to I-O).
- **System settings**: MIDI channel, MIDI clock, noise gate, outputs, MIDI drums, expression pedal sources, footswitch and MIDI CC functions.
- **Library**: an unlimited collection of your presets (each saved with its drumbeat), drumbeats and sequences on the Mac, with names, descriptions, tags and search.
- **Backups**: a complete copy of the pedal's 200 presets and 200 drumbeats in about half a minute.
- **START** and **EFFECT** buttons that act like the pedal's footswitches.
- Help tooltips on every setting (can be switched off).

### Your pedal is safe

- Every edit goes to the pedal's edit buffer, exactly like turning its knobs. The 200 preset and 200 drumbeat memories change only when you choose **Write…** and confirm.
- Items from the Library or a Backup are loaded into the edit buffer of slot 199, never into the slot they came from.
- After writing, the editor reads the slot back and compares it byte by byte.
- Backups are never modified by the editor.

## Requirements

- A Mac with macOS 12 (Monterey) or later, Apple silicon or Intel.
- An AdrenaLinn III (developed and tested with firmware 3.0.3).
- A MIDI interface with 5-pin DIN ports and two MIDI cables: pedal MIDI OUT → interface MIDI IN, and interface MIDI OUT → pedal MIDI IN.
- No setting needs to change on the pedal. You can keep your DAW running and sending MIDI clock to the pedal while you edit.

## Installation

1. Download the `AdrenaLinn-III-Editor-…-macOS.zip` file from the [latest release](https://github.com/Kitusai/adrenalinn-editor/releases/latest) and double-click it to unzip.
2. Move **AdrenaLinn III Editor.app** to your Applications folder.
3. The application is not notarized by Apple, so macOS blocks it the first time:
   1. A message says that AdrenaLinn III Editor was not opened: click **Done** (not *Move to Trash*).
   2. Open **System Settings → Privacy & Security**, scroll down to Security and click **Open Anyway** next to the message about AdrenaLinn III Editor.
   3. Click **Open Anyway** again in the dialog that appears.
   4. Confirm with Touch ID or your administrator password.

   After that, it opens normally.

To copy the application to another Mac, zip it first: copying the bare application through some cloud drives removes its permission to run.

## User manual

The [user manual](docs/AdrenaLinn-Editor-User-Manual.pdf) describes every window, the Library and Backups, writing to the pedal, and troubleshooting.

## Build from source

You need Xcode or only the Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/Kitusai/adrenalinn-editor.git
cd adrenalinn-editor
swift run AdrenaLinnChecks    # checks without the pedal: everything should be OK
swift run AdrenaLinn          # runs the editor
./make-app.sh                 # builds "AdrenaLinn III Editor.app" (universal, ad hoc signed)
```

## Diagnostics tool

`AdrenaLinnDiag` is a read-only console tool that talks to the pedal and writes a log in `Journaux/`. Its messages are in French.

```sh
swift run AdrenaLinnDiag ports                   # MIDI ports seen by the Mac
swift run AdrenaLinnDiag                         # full check sequence (about 30 s)
swift run AdrenaLinnDiag cadence                 # pedal response times
swift run AdrenaLinnDiag sauvegarde              # all 400 memories to a .syx file
swift run AdrenaLinnDiag --port "name" -v        # choose a port by partial name, show every message
```

## Technical notes

The editor uses the pedal's System Exclusive implementation (manufacturer ID `00 01 37`, product `03`). Points verified on firmware 3.0.3:

- Requests are answered in about 30 ms; no extra delay is needed between messages.
- The system dump is 46 bytes long.
- A slot written by SysEx keeps the tempo the pedal is running at, not the tempo in the data.
- Drum sound bytes are decimal (tens = sound, units = volume).

Details: [docs/AdrenaLinn-SysEx.md](docs/AdrenaLinn-SysEx.md).

## Project layout

| Target | Contents |
| --- | --- |
| `AdrenaLinn` | The SwiftUI application |
| `AdrenaLinnCore` | SysEx messages, 7-bit packing, preset/drumbeat/system structures, MIDI client, factory names, translations |
| `AdrenaLinnDiag` | Read-only diagnostics console tool |
| `AdrenaLinnChecks` | Checks that run without the pedal (no XCTest needed) |

## License

MIT, see [LICENSE](LICENSE). AdrenaLinn is a trademark of Roger Linn Design; this project is not affiliated with Roger Linn Design. Preset, drumbeat, sound and effect names come from the AdrenaLinn III documentation.

Dedicated to Roger Linn, with thanks.
