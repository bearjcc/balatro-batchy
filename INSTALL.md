# Install (Windows, personal use)

Requires:

- Balatro (Steam), owned by you
- [Lovely injector](https://github.com/ethangreen-dev/lovely-injector) in the Balatro install folder
- [Steamodded](https://github.com/Steamodded/smods) in `%APPDATA%\Balatro\Mods`
- Cryptid + Amulet if you run Cryptid bench scenarios (recommended for batching stress tests)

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