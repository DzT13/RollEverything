# RollEverything

A Balatro / Steamodded mod that makes the existing shop reroll refresh the full shop.

## Features

When you use the normal **Reroll** button, RollEverything refreshes:

- **Jokers** — handled by Balatro's original reroll function.
- **Vouchers** — every Voucher card currently displayed in the shop is replaced.
- **Booster Packs** — every Booster Pack still displayed in the shop is replaced.

Rerolling also refills shop slots that were emptied by purchases. If you have already opened a Booster Pack or redeemed the shop Voucher, pressing Reroll generates fresh stock for those slots instead of leaving them empty or restoring the exact item you bought.

## Cost and vanilla behavior

RollEverything reuses the game's existing reroll button and wraps `G.FUNCS.reroll_shop`. The original handler still controls the reroll cost, free rerolls, reroll statistics, sounds, and Joker `reroll_shop` callbacks. The mod adds replacement generation for the other shop areas without charging a second time. It restocks both Booster Pack positions and the ante Voucher slot, including slots emptied by a previous purchase.

## Requirements

- Balatro
- [Lovely](https://github.com/ethangreen-dev/lovely-injector)
- [Steamodded](https://github.com/Steamodded/smods)

## Installation

1. Install Lovely and Steamodded.
2. Download or clone this repository.
3. Place the `RollEverything` folder in your Balatro `Mods` directory.
4. Start Balatro and confirm **Roll Everything** appears in the Steamodded mod list.

The folder should contain:

```
Mods/
└── RollEverything/
    ├── RollEverything.json
    ├── main.lua
    └── README.md
```

## Development notes

The mod follows the official [SMODS Making Your First Mod guide](https://docs.smods.dev/Guides/Your-First-Mod/) and the current [SMODS metadata format](https://docs.smods.dev/API%20Documentation/Mod-Metadata/).

The implementation intentionally uses the existing reroll button rather than creating a second UI button. On current Steamodded versions it uses `SMODS.get_next_vouchers()` and `SMODS.add_voucher_to_shop()` so `G.GAME.current_round.voucher` keeps its required array-plus-`spawn` table structure. It also repairs the invalid Voucher state written by v0.1.1 when an affected save next enters the shop. A vanilla fallback remains for environments without those helpers. Booster selection uses `get_pack('shop_pack')`, and the existing shop CardAreas are reused.

## Compatibility

Because the mod wraps `G.FUNCS.reroll_shop`, another mod that replaces that same callback after RollEverything loads may override this hook. Test alongside other mods that customize shop rerolls.

## Status

Version **0.1.2** fixes Steamodded Voucher-state compatibility. Version **0.1.1** introduced the purchased-slot restock behavior. It has been added to the repository, but still needs an in-game test with the current Balatro and Steamodded versions. The current development update also changes rerolling to restock purchased Voucher and Booster slots.
