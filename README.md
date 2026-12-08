# Paladin Auras (Raid) — ForeverAuras

A [ForeverAuras](https://www.curseforge.com/wow/addons/foreverauras) aura for **WoW: Forever** that shows which paladins in your raid or party are running which aura. In Forever a paladin aura only reaches the paladin's own party, so in a raid the list is grouped by party:

```
G1 [Devotion] Crinqe
G2 [Devotion] Athicuz, Snedur  [Concentration] Kalindra
G4 [Retribution] Gejladin
```

In a 5-man party there is one line per aura:

```
[Devotion]      Athicuz, Snedur
[Concentration] Kalindra
```

Each aura is shown with its icon and the names sorted alphabetically; in a raid your own party's label is gold and the others grey. Only paladins whose aura was detected are listed; a paladin whose aura can't be determined is left out until it can be. It is hidden when no paladin aura is detected in your group. While the ForeverAuras options are open, a placeholder line is shown so you can position it.

## Install

Copy the string in [`out/import.txt`](out/import.txt), open ForeverAuras (`/fa`), click **Import** and paste. Or get it from Wago: https://wago.io/eBfTzykY6

## How it works

- **Party-only auras:** in Forever a paladin aura reaches the paladin's own party, not the whole raid. Devotion, Retribution, Concentration and Sanctity are party area auras in the client data (build 1.60.1), and a combat log of a 10-player raid showed each paladin's Devotion Aura landing only on their own party. In a raid the display therefore lists the paladins per party (`G1`, `G2`, …), read from `GetRaidRosterInfo`; a paladin whose party can't be read is listed under `G?`. The client data marks the Shadow, Frost and Fire Resistance auras as raid-wide. That is not verified in play, and they are listed under the caster's party like the others.
- **Own aura:** for each paladin it looks for a paladin-aura buff on them that they cast themselves (`sourceUnit`).
- **Shared aura type:** two paladins in the same party on the same aura type don't stack, so one of them only carries the other's buff. In that case the aura uses the last aura it saw that paladin cast (`UNIT_SPELLCAST_SUCCEEDED`); if no cast was seen, it falls back to the single other-paladin aura they carry (shown under that aura type).
- **Combat and encounters:** while the client hides aura data from addons (`C_Secrets.ShouldAurasBeSecret()`), the aura stops scanning and keeps showing the last known state. It rescans as soon as the restriction lifts or combat ends. Aura swaps made mid-fight therefore show up after combat.
- **Out of range or offline:** paladins out of visibility range or offline keep their last known aura. Paladins still unresolved are left off the list and rechecked every 2 s.
- **Auras covered:** Devotion, Retribution, Concentration, Shadow/Frost/Fire Resistance, Sanctity and Crusader. Names are resolved from spell IDs, so it works on non-English clients.

## Build from source

The aura's code lives in `src/`:

| File | Purpose |
| --- | --- |
| `init.lua` | On Init action: aura list, scanning, cache, text building |
| `trigger.lua` | Custom status trigger |
| `text.lua` | `%c` custom text function |

`build.lua` assembles the aura table and encodes it into a `!WA:2!` import string. It uses the LibSerialize and LibDeflate copies bundled with ForeverAuras.

```sh
luajit build.lua                                   # default Windows install path
luajit build.lua "/path/to/Interface/AddOns/ForeverAuras/"
```

The build writes two files and round-trip-checks the encoding:

- `out/import.txt` — the import string
- `out/decoded.lua` — the decoded table, for review

### ForeverAuras sandbox notes

- `pcall` and `xpcall` are blocked in custom code. They silently return a no-op, so don't use them for error handling.
- In combat, unit booleans (`UnitIsConnected`, `UnitIsVisible`, …) and aura fields can be secret values. Guard them with `issecretvalue` before testing them.
- Unit events in custom triggers need a unit suffix (`UNIT_AURA:group`). A bare `UNIT_AURA` registers for no units.
- Even `v == nil` or `if v then` can error on a secret value. Check `issecretvalue` (and `issecrettable`) first, before anything else touches the value.
- Instances can apply a per-unit **identity** restriction, independent of `ShouldAurasBeSecret()`. Under it, `UnitClass`, `UnitGUID` and `UnitName` can be secret, and `UnitIsUnit` returns a secret value or nothing. Check `C_Secrets.ShouldUnitIdentityBeSecret(unit)` and `C_Secrets.CanCompareUnitTokens(a, b)` before relying on them.

`test/mocktest.lua` runs the aura code against a mock client in which secret values throw on any use:

```sh
luajit test/mocktest.lua ./
```

## Releasing a new version

1. Edit `src/*.lua`, then run `luajit test/mocktest.lua ./` and `luajit build.lua`.
2. Commit and push.
3. Tag the release, attaching the import string: `gh release create vX.Y.Z out/import.txt`.
4. On https://wago.io/eBfTzykY6, use **Import new string**, set the same version and add a changelog.
5. Verify the live copy:

   ```sh
   curl -sL "https://data.wago.io/api/raw/encoded?id=eBfTzykY6&version=X.Y.Z" -o live.txt
   luajit tools/compare.lua out/import.txt live.txt
   ```

The aura `uid` is fixed in `build.lua`, so imports update an existing install instead of adding a copy.

## License

MIT
