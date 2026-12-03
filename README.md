# HiddenChannelProject

Hidden Roblox communication channels: TTS / WebSocket / Open Rooms / AnimationSpeed.

Made with AI. Credits of Idea: Farhat.
Discord: agent6660 (ID 1156654667095363595).

## Single-file bundle (no Python, no local server)

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/Poopsick-2025/HiddenChannelProject/main/dist/hiddenchat_bundle.luau"))()
```

The bundle embeds all modules and connects to the public Open Rooms WSS relay.

Optional config before loading:

```lua
getgenv().HiddenChannel_Config = {
  Scope = "job", -- "job" | "global" | "custom"
  Namespace = nil,
  Slug = nil,
  Relay = "wss://relay.open-rooms.dev/rooms/",
  Secret = nil,
  TTL = 86400,
}
```

## Rebuild

`python compile.py` → `dist/hiddenchat_bundle.luau`.

## License

MIT — public, modifiable, forkable.
