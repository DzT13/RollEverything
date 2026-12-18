# RollEverything

A Balatro / Steamodded mod that makes the existing shop reroll refresh the full shop.

## Features

When you use the normal **Reroll** button, RollEverything refreshes:

- **Jokers** — handled by Balatro's original reroll function.
- **Vouchers** — the ante Voucher stock is regenerated, including slots emptied by purchases.
- **Booster Packs** — both shop positions are regenerated, including positions emptied by opening a pack.

Purchased ante Voucher slots are also restocked in the next shop after a non-boss blind. Any Voucher that was not purchased is kept, rather than replaced or duplicated. At a boss transition, Steamodded's normal next-ante Voucher progression is left alone.

## Cost and vanilla behavior

RollEverything reuses the game's existing reroll button and wraps `G.FUNCS.reroll_shop`. The original handler still controls the reroll cost, free rerolls, reroll statistics, sounds, and Joker `reroll_shop` callbacks. The mod refreshes the other shop areas without charging a second time.

## Voucher state and compatibility

Steamodded stores the current ante Voucher stock as an array with a `.spawn` lookup table. RollEverything preserves that structure at all times.

Voucher generation uses Steamodded's `SMODS.get_next_vouchers()` helper one slot at a time, following the approach used by the reference Voucher-restock mod. This prevents the restock operation from requesting more cards than there are available pool entries, avoids repeating the old visible Voucher stock, and keeps purchased slots distinct from unpurchased ones.

When a shop Voucher is redeemed, RollEverything records the consumed slot. At the next non-boss shop transition it keeps unpurchased Vouchers and generates replacements only for purchased slots. If the player uses the normal reroll first, the full Voucher area is refreshed and the pending restock is cleared to prevent a duplicate replacement.

The mod also repairs an invalid Voucher state written by RollEverything v0.1.1 when an affected save next enters the shop.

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

The implementation follows the official [SMODS Making Your First Mod guide](https://docs.smods.dev/Guides/Your-First-Mod/) and the current [SMODS metadata format](https://docs.smods.dev/API%20Documentation/Mod-Metadata/).

Booster selection uses `get_pack('shop_pack')`, and the existing shop CardAreas are reused. Voucher Tag cards are handled separately from the ante Voucher state because they add physical shop slots without belonging to Steamodded's `current_round.voucher` array.

## Compatibility

Because the mod wraps `G.FUNCS.reroll_shop`, another mod that replaces that same callback after RollEverything loads may override this hook. Test alongside other mods that customize shop rerolls.

## Status

Version **0.1.3** integrates the reference Voucher-restock approach and retains the full-shop reroll feature. It is ready for in-game testing; the current version has not yet been tested in Balatro.
