# Oritech for Horizon

The **Basic Generator**, the **Pulverizer**, the **Powered Furnace** multiblock, the **Industrial
Chiller**, the **Lava Generator**, the **Bio Generator**, the **machine addon system**, the **Control
Unit Addon**, the **material and component chain**, the **Assembler** and the **Centrifuge** of
[Oritech 1.2.13](https://github.com/Rearth/Oritech) (CC0-1.0), rewritten in Rust for Horizon at the
campaign pin `ee172b7b26ebc080a62d0914363e5e3c4de68c84` (mod API 0.2, 26.4.1). The delivered package
is `oritech.hmod` **0.2.67** (see `RECEIPT.md` for its bytes and digest).

One flat `.hmod` carries both halves — `src/lib.rs` (the one `impl Hooks`), the ten block-entity
Parts and the rules in `src/runtime.rs`, beside the carried `assets/` and `data/` (blocks, items,
models, textures, recipes, loot, lang, tags).

## What it does

- **Basic Generator** (`oritech:basic_generator_block`) — burns any fuel the
  game's fuel table knows, making **32 FE a tick** while it burns, into a
  **50,000 FE** buffer that accepts no inserts and gives up to **256 FE** a
  call. The buffer pauses the burn when it has no room for a full tick, as
  upstream's `canFitEnergy` does. One coal is 1,600 burning ticks.
- **Pulverizer** (`oritech:pulverizer_block`) — a **25,000 FE** machine that
  spends **32 FE a tick** while it works and turns one input into a recipe's
  results in the recipe's `time` ticks. The recipes are the jar's own
  `oritech:pulverizer` files: bone → 6 bone meal, blaze rod → 3 blaze powder,
  dripstone block → 4 pointed dripstone, glowstone → 3 glowstone dust,
  `#minecraft:coal_ores` → 2 coal, `#minecraft:diamond_ores` → 1 diamond,
  `#minecraft:lapis_ores` → 6 lapis lazuli (all 100 ticks).
- **The energy link** — a fuelled generator pushes its FE to the machines
  beside it (`move_energy`, 256 FE a call), so a machine next to a burner runs
  and one with no source idles with its input untouched.
- **Powered Furnace** (`oritech:powered_furnace_block`) — the mod's first
  multiblock: a controller plus one of the seven machine cores **one block
  above** it. Assembled, it smelts any vanilla smelting recipe at twice a
  vanilla furnace's speed (**100 ticks** for a 200-tick recipe) for **32 FE a
  tick** into a **10,000 FE** buffer. Breaking the core disassembles it and
  keeps the operation's progress; an unassembled machine does nothing.
- **Industrial Chiller** (`oritech:cooler_block`) — the mod's first fluid
  machine: a controller plus a core **one block to the north**, and one
  **four-bucket tank** a pipe (or `/oritech fluid`) fills. A bucket of
  `minecraft:water` becomes **3 ice**, a bucket of `minecraft:lava` **2
  obsidian**, in **200 ticks** for exactly **6,400 FE** (32 FE a tick) into a
  **50,000 FE** buffer. The tank is a real `horizon:fluids` handler, so another
  mod's pipe can fill it.
- **Lava Generator** (`oritech:lava_generator_block`) — the first generator
  that burns a fluid: a controller plus a core **one block above**, a
  **four-bucket tank** a bucket (or `/oritech fluid`) fills, and **100 mB of
  `minecraft:lava`** burnt over **120 ticks** for exactly **7,680 FE** (64 FE a
  tick) into a **100,000 FE** buffer that accepts no inserts. It pushes that FE
  to upstream's ten targets — the four sides, each repeated one block up, the
  block below and two above — so a machine beside it runs.
- **Bio Generator** (`oritech:bio_generator_block`) — the generator that burns
  the jar's own `oritech:bio_generator` table: a controller plus a core **one
  block above**, a **100,000 FE** buffer that accepts no inserts and gives 512
  FE a call, and **64 FE a burning tick**. One oak sapling (through the carried
  `#oritech:biomatter` tag, which holds vanilla saplings, seeds, crops and plant
  matter) burns **300 ticks for exactly 19,200 FE**; the recipe's `time` is the
  burn and its one ingredient leaves the slot when the burn loads. An unfed one
  makes nothing.
- **The six default addons** (`oritech:machine_{speed,efficiency,ultimate,processing,capacitor,burst}_addon`)
  — each machine scans its own `getAddonSlots` positions every tick: the speed addon makes a craft
  1.5× faster for 20% more FE, the efficiency addon makes it cheaper, the Synergy Matrix both, the
  Auxiliary Processing Chamber runs one extra craft a completion, the capacitor adds 2,000,000 FE of
  buffer and 2,000 insert, and a charged burst addon runs a machine eight times as fast for a while.
  Additive stacking, the jar's shipped default.
- **The Control Unit Addon** (`oritech:machine_redstone_addon`) — the seventh addon and the only one
  that is not a number: with a redstone signal at the addon, its machine's whole tick is gated — no
  recipe resolved, no progress, no FE spent, no energy pushed — and the readout says `redstone
  disabled`; remove the signal and the same operation carries on. Upstream's `disabledViaRedstone`,
  saved under its own `oritech.redstone` key. The addon is read through the machine's whole addon
  scan, not just its slots: a **Control Unit offered through a Machine Addon Extender** gates the
  machine exactly like one clicked into the slot (the same rule covers every machine, the laser
  arm's own arm-signal path included). Since 0.2.60 its **four comparator modes** work too: a
  comparator beside the addon reads the machine's buffer ratio (`power`), a monitored slot's
  fullness (`slot`), the recipe progress (`progress`) or the active state (`active`) - the jar's
  `getComparatorEnergyAmount`/`SlotAmount`/`Progress`/`ActiveState` - and only the `input` mode
  gates. The mode is selected with the op `/oritech mode <x> <y> <z> <mode> [slot]` command: the
  addon's own screen is upstream's control and this port has no GUI, so the command is the
  control, as `/oritech slot` and `/oritech energy` already are.
- **The material chain** — **steel**, **electrum** and **raw silicon/silicon** from vanilla items;
  the **magnetic coil** (3 nickel + 3 steel → 4) and the **motor** (1 nickel + 4 steel + 2 coils);
  the three **plating blocks** (4 steel + 4 stone + 1 copper/iron/nickel → 2). With them, **every one
  of the five machines, three machine cores and the Control Unit Addon is craftable at a crafting
  table** — the generator from 5 nickel + 2 coils + 1 copper + 1 furnace, the pulverizer from 5 iron +
  2 motors + 1 nickel + 1 copper block, and so on — and **raw silicon smelts into silicon** in any
  furnace. The seven items and the three blocks are declared items with the jar's own models and
  textures, in the **Oritech Components** and **Oritech Machines** creative tabs, with the
  conventional `c:` item tags their recipes name.
- **The ore-processing dust chain** (0.2.50) — the five metals' **dusts, small dusts and
  nuggets** (iron, copper, gold, nickel, platinum) with the jar's own models, textures and
  names. The **pulverizer** turns an ore into raw ores (`#minecraft:*_ores` → 2 raw iron + 1
  raw nickel for iron), a raw ore into one dust plus three small dust, an ingot into its dust
  and a nugget into small dust; the **smelting table** turns a dust back into its ingot and a
  small dust into its nugget; and **nine small dusts craft one dust** in a table. Every
  `c:raw_materials/*` and `c:nuggets/*` tag the recipes name is declared, since the
  engine ships no `c:` namespace.
- **The clump → gem branch** (0.2.51) — the five metals' **clumps, small clumps and gems**
  (plus `fluxite`) with the jar's own models, textures and names, and the `c:clumps/*` tags
  the jar's centrifuge files take. The recipes that then resolve: a clump in the
  **centrifuge** becomes its gem and a byproduct (`iron_clump` → `iron_gem` + three small
  nickel dust in 100 ticks for exactly 6,400 FE; copper, gold and nickel the same, platinum
  in 150 ticks for exactly 9,600), a gem **smelts** back into its ingot in the powered
  furnace (100 ticks, exactly 3,200 FE), and nine small clumps craft one clump in a table.
- **Assembler** (`oritech:assembler_block`) — the mod's four-input machine: a controller plus **three
  cores** (east, above, and both) that matches an `oritech:assembler` recipe's ingredients **in any
  slot order**, spends **128 FE a tick** from a **50,000 FE** buffer, and grants the recipe's result
  into its one output slot. The jar's own files: **one nickel + one steel + two coils → two motors in
  48 ticks for exactly 6,144 FE**, steel + two nickel + copper → six coils, and three vanilla
  assemblies (four blaze powder → a blaze rod, gunpowder + blaze powder + two coal → four fire
  charges, a log + three glowstone → a shroomlight). A slot holding a spare pays one item per
  ingredient and keeps the rest. The machine itself is craftable at a table from copper, crafters,
  **adamant** (2 nickel + 2 diamond), two motors and any plating.
- **Centrifuge** (`oritech:centrifuge_block`) — the mod's separator: a controller plus a core **one
  block above**, **one input and two outputs**, and a **10,000 FE** buffer taking **512** an insert and
  spending **64 FE a tick**. The jar's `centrifuge/carbon.json` turns one **coal dust** (which the
  pulverizer now makes from any `#minecraft:coals`) into one **carbon fibre strand** in **50 ticks for
  exactly 3,200 FE**, and eight strands + redstone craft the third **machine core**. In its two addon
  slots, the eighth addon, the **Fluid Addon**, switches the machine to the jar's
  `oritech:centrifuge_fluid` table: **250 mB of water + dirt → one clay in 100 ticks for exactly 6,400
  FE**, from its own **eight-bucket tank** (a real `horizon:fluids` handler). Since 0.2.53 the fluid
  table's clump branch runs too: **1,000 mB of water + one clump → two of its gem** (iron, copper,
  gold and nickel in **150 ticks for exactly 9,600 FE**, platinum in **225 ticks for exactly 14,400
  FE**). Without the addon the water and dirt make nothing. A craft whose result cannot be installed
  — the output slot already holding a full stack of it — **takes nothing**: no coal dust, no dirt,
  no millibuckets of water and no FE, the rule every machine in this mod follows
  (`canOutputRecipe` before `craftItem`).
- **Foundry** (`oritech:foundry_block`) — the mod's alloying multiblock: a controller plus **three
  cores** at (0,0,1), (0,1,0) and (0,1,1), **two input slots and one output**, a **50,000 FE** buffer
  taking **1,024** an insert and spending **128 FE a tick**. Its `oritech:foundry` recipes match their
  two ingredients **in any slot order**: one iron + one coal dust → one **steel** in **26 ticks for
  exactly 3,328 FE**, a gold + a redstone → one **electrum**, a diamond + a nickel → one **adamant**,
  and a gold + a netherite scrap → one **netherite ingot**, the last three in **80 ticks for exactly
  10,240 FE** each. Since 0.2.52 the gem alloys run too: two iron gems → **three iron ingots**
  (copper, gold and nickel the same, nickel → nickel ingots), in **80 ticks for exactly 10,240 FE**;
  since 0.2.54 platinum as well, two platinum gems → **three platinum ingots**. Two iron ingots make
  no alloy at
  all, and the foundry itself crafts at a table
  from a cauldron, a motor, three copper and two electrum.
- **Fragment Forge** (`oritech:fragment_forge_block`) — the last item-only processing machine and
  the jar's "grinder": a controller plus **seven cores** around it, **one input and three outputs**, a
  **50,000 FE** buffer taking **2,048** an insert and spending **256 FE a tick**. An `oritech:grinder`
  recipe matches its one input and puts each result in its own output slot: one `minecraft:iron_ore`
  becomes **2 raw iron + 1 raw nickel in 40 ticks for exactly 10,240 FE**. The raw nickel then smelts
  in the powered furnace into **one nickel ingot in 100 ticks for 3,200 FE** — a survival route to
  nickel with no worldgen. Since 0.2.55 the five `grinder/dust/*` files grind an ingot into its
  dust: one `c:ingots/<metal>` ingot (iron, copper, gold, nickel or platinum) becomes **one dust in
  40 ticks for exactly 10,240 FE**; since 0.2.56 the five `grinder/smalldust/*` files do the same
  from a nugget: one `c:nuggets/<metal>` nugget becomes **one small dust in 40 ticks for exactly
  10,240 FE**; since 0.2.57 the four `grinder/raw/*` files take one `c:raw_materials/<metal>` raw
  ore (iron, copper, gold, nickel) and fill **all three output slots** - the metal's clump x1,
  its small clump x3 and the next metal's small clump (x3; nickel's platinum byproduct x2) - in
  **40 ticks for exactly 10,240 FE**; since 0.2.58 the sweep's remaining families are carried with
  the jar's own item tags: ten dye files (flower/plant tag → one vanilla dye in 120 ticks), the
  nickel-ore file (`c:ores/nickel` over the two nickel ore blocks → 2 raw nickel + 1 raw platinum
  in 40 ticks) and three recycle files (tool tags → diamond, iron dust or netherite scrap in 120
  ticks); since 0.2.59 the alloy dusts are carried: one adamant (`oritech:adamant_ingot`),
  electrum or steel ingot (through its `c:ingots` tag) becomes its dust in **40 ticks for exactly
  10,240 FE**. A result without a free slot takes nothing and spends nothing,
  as on every machine here.
- **Atomic Forge** (`oritech:atomic_forge_block`) — the charge-gated machine: a controller plus
  **eight cores** in a ring at its own level, **three inputs and one output**. Upstream sizes its
  storage to `energyPerTick × time` (**1,024 × 5 = 5,120 FE** for the jar's `wafer.json`) and runs a
  craft only when that buffer is **completely full**. Carbon fibre and two silicon therefore become
  one silicon wafer when 5,120 FE are primed, spending every FE; at **5,119 FE** nothing is made and
  every input stays in its slot. The other 18 `atomicforge` files are inert in this package (gems,
  fluxite, duratium, Mekanism compat and the plastic-gated computing chain), so they are recorded as
  not ported rather than shipped as dead data.
- **Addon Splicer** (`oritech:shrinker_block`) — the machine that makes the Combi Addon: a controller
  plus **four cores** and a **50,000,000 FE** buffer. Put a **Machine Addon Extender** in its one
  addon slot and the addons beside the extender link to it; on a **redstone rising edge** with the
  buffer full it spends the whole charge, consumes every connected addon block and leaves one combi
  stack carrying the spliced tally as its `oritech:addon_data` component. A Silk Touch Addon and a
  Yield Addon shrunk together come out as one combi (silk true, yield_count 1) that mines a lone
  stone back as `minecraft:stone` for exactly 1,280 FE in a laser arm.
- **The Enderic Laser's hunter mode** (0.2.61) — a **Hunter Addon** in the arm's slot makes it hunt
  the nearest living target instead of firing at its aim. A designator click on the arm cycles the
  saved filter `hostile-only` → `hostile-and-neutral` → `all living targets` (and back), so a
  neutral animal falls only after the first click and a villager only after the second; the filter
  is saved under upstream's `hunterTargetMode`.
- **Hunter looting** (0.2.62) — a **Yield Addon** beside a hunter arm's Hunter Addon makes the
  hunted mobs' death loot roll with looting `min(yield, 3)`, as upstream's fake laser player
  carries an enchanted sword. The pin gives a hurt no weapon parameter, so the level is lent to
  the loot table through `enchanted_entity_loot` for exactly the arm's own kill.
- **Creeper charging** (0.2.63) — a hunter arm that fires at a **creeper** merges upstream's
  `powered` byte into it on every firing (the pin's `merge_nbt`, `/data merge entity`
  semantics), so the creeper's charged blast drops its victims' heads; `/data get entity …
  powered` reads the flag back in game.
- **Player chestplate charging** (0.2.64) — a player is always a hunter target, and an arm
  that fires at one inserts the 128 FE firing into the **exo chestplate** they wear (the
  carried chest-slot energy item, 5,000,000 FE buffer, 10,000 in/out) instead of hurting
  them, through the pin's `ITEM_ENERGY` item capability; the arm pays the firing only when
  the chestplate took energy. `ctl inventory` prints the worn chestplate's stored FE in its
  components.
- **Crop filter validity** (0.2.65) — the **Crop Filter Addon** now holds age-less
  bonemealables and modded crops, not only the nine age-bearing vanilla crops: the pin's
  `BlockStates::is_bonemealable` (`instanceof BonemealableBlock`) stands in for upstream's
  position-aware `isValidBonemealTarget`, so a grass block, sapling or sugar cane is left
  standing while a mature wheat is still mined and a non-bonemealable stone is still broken.
- **Chestplate power sharing** (0.2.66) — the exo chestplate's own inventory tick: a worn
  chestplate holding at least 10 FE hands energy to the other energy items in the player's
  inventory every tenth tick, up to each one's capacity (upstream's
  `BackstorageExoArmorItem.inventoryTick` / `distributePower`, through the same
  `ITEM_ENERGY` capability the hunter arm charges).
- **Unbreakable exo chestplate** (0.2.67) — the exo chestplate's carried declaration patches
  `minecraft:unbreakable` over the iron template, upstream's `DataComponents.UNBREAKABLE`
  (`ToolsContent.UNBREAKING_SETTINGS` / `ELECTRIC_SETTINGS`): a hit leaves its damage
  unchanged and it shows no durability bar, where the plain iron chestplate loses one point
  under the same hit. The pin reads the item's default components in the armour wear path.
- **Using it** — right-click a generator with fuel, or a pulverizer or furnace
  with a matching item, to insert it; right-click a multiblock with a machine
  core in the hand to place the core, and with an empty hand to assemble it and
  read it; right-click a machine with an addon block in the hand to put it in
  the machine's first open slot.
  `/oritech info <x> <y> <z>`, `/oritech energy <x> <y> <z> <amount>`,
  `/oritech fluid <x> <y> <z> <amount> <fluid>` and `/oritech slot <x> <y> <z>
  <slot> <count> <item>` (op) read, prime, fill and write one slot of a
  machine — the last one is the only route into an *output* slot, since the
  right click fills an input slot only.

## What it does not do (yet)

No GUI, no GeckoLib models (the machines are drawn as a full cube of their own
texture; the exo chestplate draws the iron template's look, though its
unbreakable flag is carried), no **ore worldgen** (the pin cannot register a content package's configured features;
the grinder makes raw nickel from iron ore and the powered furnace smelts it, while platinum still
has no source), no special addons (the Control Unit
Addon's inventory proxy, acceptor, combi, quarry), no energy or item pipes, no comparator output
from a machine's own buffer (only the Control Unit Addon is a comparator source, as upstream), no cold-biome speed bonus
on the chiller
(the pin has no biome read), no bucket input *slots* on the lava generator (a
bucket in the hand fills it), no other multiblock (atomic forge,
refinery), no fuel generator (its 17-core multiblock and its `#c:oil`/`#c:diesel`-style
fuels do not exist in this package), no augment stations, no accelerator ring or
reactor, no rest of the ore-processing chain beyond the dust and clump branches and no other ores — and the **refinery is blocked** outright: its 22
recipes all take or make a fluid this package cannot declare, `#c:naphtha` among them. `notes.md` lists every gate and
deviation; `FINDINGS.md` has the upstream behaviour and the jar numbers.

## Building

```sh
python3 tools/carry_content.py              # assets/ + data/ from the ATM10 jar (deterministic)
cargo test --offline                       # the rules and the carried data: 330 tests
cargo clippy --all-targets --offline -- -D warnings
cargo fmt --check                          # NOT --all: that checks the fetched SDK
cargo horizon-mod build                    # target/horizon-mod/oritech.hmod
cargo horizon-mod check oritech.hmod
cargo horizon-mod fits oritech.hmod --build ee172b7
```

`cargo horizon-mod` fetches the pinned SDK into `.horizon/sdk/` (gitignored,
never packed); the tree here already carries a copy of the campaign cache. The
SDK's path dependency is the package's **only** dependency: the registry refuses
a registry crate (R9), so the recipe JSON is read by the package's own small
reader in `src/json.rs` and no `Cargo.lock` travels inside the archive.

The in-game leg needs a game the launcher built with this package, because a
native `.hmod` cannot load on an unmodded build. `tools/e2e.sh` is the scenario
and its assertions, driven with `GAME=` (see the file's header). `SELFTEST=1`,
`SELFTEST_COOLER=1`, `SELFTEST_LAVA=1`, `SELFTEST_ADDONS=1`, `SELFTEST_REDSTONE=1`,
`SELFTEST_CRAFT=1`, `SELFTEST_BIO=1` (or `SELFTEST=bio`), `SELFTEST=dust`,
`SELFTEST=gem`, `SELFTEST=gemalloy`, `SELFTEST=fluidclump`, `SELFTEST=platinum`,
`SELFTEST=bonemeal` and `SELFTEST=unbreakable` must fail.

The slice pipeline is GitHub-hosted: `ports/tools/gh-slice.sh` runs the ladder and
the full e2e (default + inverted SELFTEST) on `test/github-actions-oritech` in this
repository (`ports/_shared/github-actions-pipeline.md`). Pin
`ee172b7b26ebc080a62d0914363e5e3c4de68c84`, mixins
`4b21053b491513f3991272cca1898e39889de06c` (game 26.4.1, launcher 0.2.123).

Licence: CC0-1.0 (`LICENSE`, `LICENSE-NOTICE.md`).
