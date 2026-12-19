# AdrenaLinn III — SysEx implementation as used by AdrenaLinn III Editor

This note records how the editor talks to the pedal. It follows the *AdrenaLinn III MIDI Implementation* document by Roger Linn Design (8/1/07). Points marked **verified** were checked on a pedal running firmware 3.0.3.

## Message format

```
F0 00 01 37 03 01 <id> <data…> F7
```

| Bytes | Meaning |
| --- | --- |
| `00 01 37` | Roger Linn Design manufacturer ID |
| `03` | Product: AdrenaLinn III |
| `01` | File version |
| `<id>` | Message ID (table below) |

There is no checksum.

## 7-bit packing

Preset, drumbeat and system data are sent in groups of up to 7 bytes. Each group is preceded by one byte that holds the high bit of each byte that follows: bit 0 for the first byte of the group, bit 1 for the second, and so on. The data bytes themselves are sent with their high bit cleared.

| Data | Unpacked | Packed |
| --- | --- | --- |
| Preset | 64 bytes | 74 bytes |
| Drumbeat | 44 bytes | 51 bytes |
| System (firmware 3.0.3) | 46 bytes | 53 bytes |

## Message IDs

| ID | Direction | Content |
| --- | --- | --- |
| 1 | to pedal | Single parameter: target (0 preset, 1 drumbeat, 2 system), address, value as low nibble then high nibble |
| 2 | both | Preset of a memory slot. Sent to the pedal, it is written to the slot **currently selected** |
| 3 | both | Drumbeat of a memory slot. Same rule as ID 2 |
| 5 | to pedal | Request a preset slot; number as low nibble then high nibble (199 → `07 0C`) |
| 6 | to pedal | Request a drumbeat slot; same encoding |
| 8 | to pedal | Select a drumbeat; number as low nibble then high nibble |
| 9 | to pedal | Select a preset; same encoding |
| 10 | to pedal | Request the preset edit buffer |
| 11 | both | Preset edit buffer (64 bytes); sent to the pedal, it replaces what you hear |
| 12 | to pedal | Request the drumbeat edit buffer |
| 13 | both | Drumbeat edit buffer (44 bytes) |
| 14 | to pedal | Request the system settings |
| 15 | from pedal | System settings (the editor changes system settings with ID 1) |
| 17 | from pedal | Save complete (no data) — **verified**: sent after ID 2 or 3 is stored |

The standard identity request `F0 7E 00 06 01 F7` returns the firmware version.

## Verified behaviour (firmware 3.0.3)

- The pedal answers a request in about 30 ms. A 20 ms gap between messages is enough; no extra turnaround delay is needed. Reading all 400 slots takes about 20 seconds.
- The system dump is 46 bytes; bytes 17–31 read `FF`.
- Writing a slot with ID 2 or 3 stores the tempo the pedal is running at (drumbeat tempo or received MIDI clock) instead of the tempo in the data: preset byte 30, drumbeat byte 8.
- Drum sound bytes are decimal: tens = sound (1–9; percussion bank 1–5), units = volume (0–9).
- The orders of the amp (40 entries), modulation effect (18), Effect Switch (55) and pedal destination (22) lists were checked against the factory presets.
- A `.syx` file of ID 2 / ID 3 messages cannot restore a whole pedal in one go: every message is written to the slot currently selected. Select each slot (ID 8 / 9) before sending its data.

## Byte maps

The meaning of every preset, drumbeat and system byte used by the editor is in the source code:

- `Sources/AdrenaLinnCore/Structures.swift` — byte offsets, nibbles and bits of the preset, drumbeat and system structures
- `Sources/AdrenaLinnCore/Tables.swift` — value lists (amps, effects, variations, sounds, pedal destinations…)
- `Sources/AdrenaLinnCore/Protocol.swift` — message building, 7-bit packing and parsing
