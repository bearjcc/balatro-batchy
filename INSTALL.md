# Install (Windows, personal use)

Requires:

- Balatro (Steam) 1.0.1o-FULL or compatible
- [Lovely injector](https://github.com/ethangreen-dev/lovely-injector) (e.g. winmm.dll 0.10.x) in the game folder
- [Steamodded](https://github.com/Steamodded/smods) in `%APPDATA%\Balatro\Mods` (**required**; BalatroFast does not load without it)
- [Amulet](https://github.com/frostice482/amulet) then [Cryptid](https://github.com/SpectralPack/Cryptid) if you want Cryptid bench scenarios and the retrigger stacks the mod targets

Lovely alone (e.g. only BMM-Compat in Mods) is not enough. Suggested install order: Steamodded -> Amulet -> Cryptid -> BalatroFast -> optional DebugPlus.

## Mod folder

Copy this repo folder to:

`%APPDATA%\Balatro\Mods\BalatroFast\`

Expected layout:

```
Mods/BalatroFast/
  balatro_fast.json
  balatro_fast.lua
  lovely.toml
  lib/
  bench/
```

Restart the game. In **Mods**, enable **Balatro Fast**. Open **Config** on the mod to toggle batching and presentation.

Optional: install **DebugPlus** for console bench commands (`bfast_bench`).

## Headless tests (dev)

From the repo root on a machine with LuaJIT:

```bash
.tools/LuaJIT-2.1/src/luajit tests/run.lua
```

Or use system `luajit` if installed.

## Bench log file

In-game bench runs append to:

`%APPDATA%\Balatro\balatro_fast_bench.log`

(Lovely `love.filesystem` save directory for your profile.)