# HiddenChannelProject

Hidden Roblox communication channels for chat, images and data between clients in the same experience.

Made with AI. Credits of Idea: Farhat.
Discord: agent6660 (ID 1156654667095363595).

## Quick start

Single-file bundle (no Python, no local server):

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Poopsick-2025/HiddenChannelProject/main/dist/hiddenchat_bundle.luau"))()
```

Development loader (requires the local file server):

```lua
loadstring(game:HttpGet("http://127.0.0.1:8767/HiddenChannelProject/fastscript.luau"))()
```

Local file server:

```
python server/ws_server.py
```

Optional configuration before loading:

```lua
getgenv().HiddenChannel_Config = { Scope = "job", Namespace = nil, Secret = nil }
getgenv().HiddenChannel_Priority = { "webhook", "ws", "anim" }
getgenv().HiddenChannel_Webhook = "https://webhook.site/<token>"
```

## Structure

```
CORE/            ENV, WebSocket channel, ZIP, chunker, P2P, chat bridge, netless protect, TTS adapter
HIDDEN-CHAT/     HiddenChat UI, file explorer, legacy native UI (archive)
AnimDATA/        AnimationSpeed channel
PHYSDATA/        CFrame superposition (SP), V, SPV
CHATDATA/        Chat metadata channel
TOOLDATA/        Tool handle channel
WEBHOOK/         Webhook relay channel
MICUP-TTS/       MIC-UP TextToSpeech transport (only loaded in MIC-UP games)
server/          local HTTP+WS server (Python)
docs/            RU-RU and EN-US documentation
dist/            compiled bundles
archive/         old versions
```

## Protocols

| Tag | Carrier | Direction | Status |
| --- | --- | --- | --- |
| `WS` | Open Rooms WebSocket relay | both | works locally (executor WS is isolated from the relay for other peers) |
| `WEBHOOK` | webhook.site POST + polling GET | both | verified roundtrip, cross-internet capable |
| `Anim` | Humanoid AnimationSpeed | both | verified between two players |
| `MTTS` | MIC-UP TextToSpeech audio | both | loaded in MIC-UP only |
| `SP` | HumanoidRootPart CFrame | both | verified self-smoke |
| `V` | HumanoidRootPart linear velocity | both | verified self-smoke |
| `SPV` | CFrame + velocity | both | verified self-smoke |
| `CHAT` | TextChat metadata edits | both | send verified, receive unconfirmed |
| `TOOL` | Tool.Handle CFrame | both | verified self-smoke |
| `MDI` | MoveDirectionInternal | - | rejected: property not exposed by this client |

## FAQ

### Why does each channel use a different method?

Because each carrier has a different trade-off:

- WebSocket relays have the best bandwidth but the executor connection may be isolated from other peers.
- AnimationSpeed replicates through the normal character replication and reaches other players, but is slow (bits per second).
- CFrame, velocity and tool handles replicate positions at high rate, but the server is authoritative and can correct them.
- Chat metadata has the lowest bandwidth and is subject to server filtering.
- Webhooks cross the internet without a server, at the cost of polling latency.

### Why do the encodings look strange?

All binary channels share the same framing:

1. `magic` sequence to find the start of a message;
2. length nibble(s);
3. payload nibbles, each sent as a pair `(s, 15 - s)` so two consecutive levels always differ (the receiver can detect a new level even when the data repeats);
4. CRC16 to reject corrupted messages.

For CFrame/velocity/tool carriers a nibble is written into the fractional part of a coordinate: 16 levels of 1 mm inside a 16 mm window. To a human the offset is invisible (max 16 mm).

### Why base64 / why darklua?

The old bundle embedded all modules as one base64 blob. Now `compile.py` writes readable long strings (`[===[ ... ]===]`) and optionally runs `darklua minify` to produce `dist/hiddenchat_bundle.min.luau`. Base64 was only packaging, never encryption.

### Why do images work only on some protocols?

Image transfer needs bandwidth. `WEBHOOK` and `WS` carry chunked ZIP data, `TOOL`/`SP` are slow bit carriers, `Anim` is the slowest. A `URL` image is cheap everywhere: the receiver downloads the URL itself.

### Why is the `WS` indicator green but my friend sees nothing?

Green means the socket is running, not that delivery works. In this executor the WebSocket connection receives `welcome` but not broadcasts from other peers, so `WS` is effectively local-only. Use `WEBHOOK` or `Anim` for cross-client chat.

### Why do messages sometimes have no username?

Some native messages have an empty prefix. HiddenChat falls back to `TextSource.DisplayName`, then `PrefixText`, then `System`.

## Commands

- `/w <player> <message>` or `/whisper ...` - whisper (Hidden uses the WS `W` frame, public tabs use `Players:WhisperChat`).
- `/image <url-or-spec-path>` - send an image.
- `/who` - list players.
- `/clear` - clear the current tab and its stored log.
- `/help` - list commands.
- `/show` - force-show the HiddenChat window.

Typing `/` opens the command autocomplete.

## Settings

Gear icon (Hidden tab): `Compact`, `Show Images`, transport mode and connection indicator.
Settings persist in `getgenv()["HiddenChannel_Settings"]`.

## Security notes

- Open Rooms namespaces are public: anyone who knows the namespace can join. The `Secret` option adds an HMAC `AUTH` frame, but peers do not verify it yet.
- The default webhook token is public in this repository: anyone can read or post to it. Change it for private use.
- `CHAT` and physical channels can be spoofed by other clients; they are experimental.

## Third-party

- Icons: [Infinity Gen Icons](https://github.com/leoerdman/Infinity-Gen-Icons) by leoerdman - MIT License.
- WebSocket relay: [Open Rooms](https://open-rooms.dev) (relay.open-rooms.dev).

## License

MIT.
## WEBHOOK protocol - READ THIS BEFORE USING

The `WEBHOOK` transport posts data to a public webhook relay (webhook.site by default).
The token shipped here is PUBLIC: anyone who finds it can read, post or delete those messages.

**CHANGE THE WEBHOOK URL TO YOUR OWN TOKEN BEFORE ANY REAL USE.**

- Do not send anything private, personal, illegal or harmful through it.
- Do not use it for commercial purposes, harassment, spam or anything that violates
  the platform's or Roblox's terms.
- The author (Farhat / agent6660) and the contributors take NO responsibility for
  what anyone does with this code or for any data leaks, bans or damage caused by it.
- This project is a research/experiment toy: use it at your own risk, on your own accounts.

If you do not agree with this, do not use the webhook transport.