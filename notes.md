# Oritech — port notes (slice 1: the Basic Generator and the Pulverizer; slice 2: the Powered Furnace; slice 3: the Industrial Chiller; slice 4: the Lava Generator; slice 5: the machine addon system; slice 6: the Control Unit Addon and the redstone gate; slice 7: the material chain and the machines' crafting recipes; slice 8: the Assembler; slice 9: the Centrifuge; slice 10: the Foundry; 0.2.13: the centrifuge review fix; 0.2.14: the registry's R9 — an in-tree JSON reader, no registry dependency, no `Cargo.lock`)

Ported from **Oritech 1.2.13** (`oritech-neoforge-1.21.1-1.2.13.jar`, SHA-256
`32600bf5b08fcf6d4a49e557f90ee45b238098170777872c8919d9fdb0a1b828`,
5,184 entries) for Minecraft Java 1.21.1 / NeoForge. The jar's own
`META-INF/neoforge.mods.toml` declares **`license = "CC0-1.0"`** — a
public-domain dedication, **licence rank 0**, no obligations. (The source map's
CC-BY-4.0 is stale; the jar wins, ARCHITECTURE.md §8.) Local-only until the
maintainer approves publishing.

Pin **`0a875da91dbb0fdcb7ba8c42c11341aa229af51a`**, mixins
**`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`** (schema 6, `package_format` 6) — the
campaign pin from 2026-11-21; slice 1 and the 0.2.1 review ran at `0b14f8a`, and the
0.2.2 package declares the new pin and reports `0b14f8a  fits` (see *Slice 2*).

Status: **ported-partial** — slice 1 (the fuel generator, the pulverizer, their
energy link, the recipe reader and the content carry), slice 2 (the Powered
Furnace multiblock and the seven machine cores), slice 3 (the Industrial
Chiller, the mod's first fluid machine), slice 4 (the Lava Generator, a
fluid-burning generator), slice 5 (the machine addon system: the six default
addon blocks and the scan that applies them), slice 6 (the Control Unit
Addon and the per-machine redstone gate), slice 7 (the material and
component chain and the machines' own crafting recipes) and slice 8 (the
Assembler, the mod's four-input machine with three cores) are implemented and
verified in game. The gap list below is the rest of the mod.

**Why this mod now:** it is the rank-0 `content`/`deep` core mod
`precheck-mod.py oritech` offers (`DISPATCHABLE`, jar licence CC0-1.0, no
unported content dependency, no worldgen). Brief:
`ports/_shared/queue/brief-oritech.md`.

## Class + tier and the approach

- **Class:** `content`; **tier:** `deep` (`ports/ledger.csv`,
  `ports/_shared/source-map/atm10-sources.csv`).
- **Approach** (`horizon/docs/modpacks.md`, "What packs need and what runs
  today"): a `deep` mod whose smallest honest slice is the **machines** shape —
  a block entity per machine, a server tick, a declared energy capability, a
  container, a custom recipe type — plus the carried block assets/data. The
  `deep` parts (GeckoLib models, the accelerator ring, the reactor) are gaps.
- **Carry-over vs agent port:** the two machine textures, seven pulverizer
  recipes, the lang names and the loot entries are carried from the jar; the
  behaviour, the block entities, the recipe reader and the commands are the
  agent port ([`CONTENT.md`](CONTENT.md) lists every file).

## What the slice does (the jar's own numbers)

| Behaviour | Upstream file | This port |
|---|---|---|
| generator buffer | `OritechConfig.BasicMachineConfig(50_000, 0, 32*8, 32)` | API 142 buffer: capacity 50,000 FE, insert 0, extract 256 FE/call |
| generator production | `UpgradableGeneratorBlockEntity.produceEnergy` | **32 FE** a burning tick |
| generator fuel | `FuelRegistry.get(item)` | the engine's `minecraft:cooking_fuel` (`Providers::burn_time`), so modded fuels work |
| generator burn | `progress = burnTime`, one per tick | same; a coal is 1,600 burning ticks |
| buffer-full rule | `canFitEnergy` (room for a whole tick) | same: at 49,984 FE the burn pauses and keeps its remaining progress |
| generator output | `outputEnergy` to the six neighbours | queued, then `native_move_energy` at `level_tick_post` (256 FE/call) |
| pulverizer buffer | `BasicMachineConfig(25_000, 32*8, 0, 32)` | capacity 25,000 FE, insert 256 FE/call, extract 0 |
| pulverizer cost | `MachineBlockEntity.calculateEnergyUsage` (32 x 1 / 1) | **32 FE** a working tick |
| pulverizer recipe | `oritech:pulverizer` (`ingredients`, `results`, `time`) | the pin's custom-recipe table, read by `runtime.rs`, ingredients resolved by `native_recipe_ingredient` |
| pulverizer duration | `progress >= time * speed` (speed 1) | `time` ticks, from the file (100 for every carried recipe) |
| pulverizer outputs | `canOutputRecipe` + `craftItem` | two output slots, each result must fit its own slot; one input is consumed on completion |
| slots | `InventorySlotAssignment(0,1,1,0)` / `(0,1,1,2)` | generator: fuel 0 (insert-only); pulverizer: input 0, outputs 1-2 |
| block | `Properties.ofFullCopy(Blocks.IRON_BLOCK).noOcclusion()` | content block on the `minecraft:iron_block` template, `occludes: false` |

## Hooks (all stamped; no pending hook is named)

| Hook (API) | Helper | What it does |
|---|---|---|
| `block_entity` (15/129) | `block_entity.rs` | both machines get a block entity |
| `block_entity_ticks` (15) | `block_entity_ticks.rs` | both tick on the server |
| `block_entity_container` (16) | `block_entity_container.rs` | the fuel slot / input + two outputs, all faces |
| `block_entity_energy` (142) | `block_entity_energy.rs` | the two FE buffers (`Capabilities.Energy.BLOCK`) |
| `block_entity_tick` (17) | `block_entity_tick.rs` | the generator's burn and the pulverizer's recipe/energy tick |
| `level_tick_post` (23) | `level_tick_post.rs` | the queued generator → adjacent pulverizer energy move |
| `right_click_block` (21) | `right_click_block.rs` | insert fuel/input, or read the status (no GUI) |
| `register_commands` (8) | `register_commands.rs` | `/oritech info`, `/oritech energy` |
| `perform_command` (8) | `perform_command.rs` | their bodies |
| `world_lifecycle` (44) | `world_lifecycle.rs` | drop the recipe cache and the push queue per world |
| `content_root` (raw target) | `embedded_content.rs` | write the bundle's own content out and load it |

11 injections (10 named hook points + the raw `content_root` target), 2 modules,
**0 unstamped**.

## Pin facts that shaped this slice

1. **FE is a real capability at this pin.** API 142 declares
   `Capabilities.Energy.BLOCK` with the amount in the block entity's int
   `energy`, and ships `native_energy`, `_insert`, `_extract` and
   `native_move_energy` (`game/machines/native_energy.rs`). Cross-block exchange
   therefore needs no invention.
2. **A block entity is out of the world during its own tick**
   (`native_energy_at` refuses it), so the generator's `outputEnergy` is queued
   and moved at `level_tick_post`, where both blocks are in the world — the same
   pattern `actuallyadditions`, `powah` and `enderio` use.
3. **Custom recipe types load from a content mod**, which is what makes the
   embedded `.hmod` the natural home for the seven `oritech:pulverizer` files
   (`native_recipes_of_type`, API 36).
4. **`c:…` tags do not exist in 26.3's data**: `#c:cobblestones` (the jar's
   gravel recipe) resolves to nothing, so that recipe is not carried. The
   vanilla `#minecraft:*_ores` tags do exist and are carried.
5. **26.3 loot needs the singular `condition`**; the jar's 1.21.1 `conditions`
   array would evaluate false and the machines would drop nothing.

### API mapping (upstream → this port)

| Upstream | Here |
|---|---|
| `BasicGeneratorEntity.tryConsumeInput` | `support::tick_generator` (fuel pick) + `runtime::Generator::load_fuel` |
| `UpgradableGeneratorBlockEntity.serverTick` / `produceEnergy` | `runtime::Generator::tick` |
| `UpgradableGeneratorBlockEntity.canFitEnergy` | `runtime::Generator::can_fit` |
| `UpgradableGeneratorBlockEntity.outputEnergy` + `getOutputTargets` | `support::queue_push` + `support::on_level_tick_post` (`native_move_energy`) |
| `MachineBlockEntity.serverTick` / `calculateEnergyUsage` | `runtime::Pulverizer::tick` |
| `MachineBlockEntity.canOutputRecipe` + `canAddToSlot` | `runtime::can_output` / `runtime::output_fits` |
| `MachineBlockEntity.craftItem` | `support::finish_operation` / `support::grow_output` |
| `PulverizerBlockEntity.getOwnRecipeType` (`oritech:pulverizer`) | `support::find_recipe` + `native_recipes_of_type` |
| `OritechRecipe` (`ingredients`, `results`, `time`) | `runtime::PulverizerRecipe::parse` |
| `OritechConfig.BasicMachineConfig` | the `const`s at the top of `runtime.rs` |
| `DynamicEnergyStorage` (long `oritech.machine_energy`) | API 142 buffer (int `energy`) |
| `InventorySlotAssignment` | `support::on_container` (inputs/outputs per block) |
| `ItemGroups.MACHINE_GROUP` | `content/data/oritech/horizon/creative_tab/machines.json` |
| `saveAdditional` / `loadAdditional` | `support::{generator,pulverizer}_state` / `store_*` (upstream's key names) |

### Preserved quirks

- The generator stops one tick short of a full buffer and keeps the rest of the
  fuel (`canFitEnergy`), so one coal alone fills only to 49,984 FE.
- The pulverizer keeps its progress while it has no FE and resets it when the
  recipe changes or the output is blocked.
- An operation consumes its input only when it completes.

## Command (harness addition)

`/oritech info <x> <y> <z>` (no permission level) and `/oritech energy <x> <y>
<z> <amount>` (op level 2) print/prime a machine:

```
Basic Generator at [0, 100, 0]: 1440/50000 FE, burning 1555/1600 ticks, fuel minecraft:coal x4, t=406
Pulverizer at [4, 100, 0]: 6800/25000 FE, progress 0 recipe none, input empty, out0 minecraft:bone_meal x6, out1 empty, t=563
```

Upstream has no commands of its own (its GUI and config are the only controls);
these exist so a player without the GUI, and the harness, can read the buffers.
`t=` is the world game time, added so a stale chat reply cannot be mistaken for
a fresh one. Precedent: `/powah info|set`, `/charginggadgets info|energy`.

## Content (`.hmod`)

`content/` is generated from the jar by [`tools/carry_content.py`](tools/carry_content.py)
(deterministic, `--check`); [`CONTENT.md`](CONTENT.md) lists every carried and
every written file and why. 26 entries: both blockstates, block and item models,
26.3 item definitions, two machine textures, `en_us.json`, two loot tables, seven
pulverizer recipes, two block declarations, the machines creative tab and the
pickaxe / stone-tool tags.

## Embedded content (AE2 pattern)

The registry stores **one file per project**, so a port with both halves could
not be listed faithfully: an `.hnmod` is code-only and an `.hmod` is content.
This bundle carries its content, as the merged AE2 entry does:

- **`mixins/oritech/data/oritech-content.hmod`** is the built
  `content/oritech.hmod`, byte for byte (19,622 B, `7a189137…deabf`).
  `tools/package.py` packs `data/**` as `mixins/<id>/data/…` with fixed zip
  timestamps and refuses a copy that is not byte-identical to
  `content/oritech.hmod`.
- **`mixins/oritech/embedded_content.rs`** (`embedded-content` injection,
  `target = "horizon_client::game::mods::content_root"`, HEAD, cancellable)
  compiles the file in with `native_data!`, writes it to
  `.horizon-cache/oritech-embedded-content.hmod` when it differs, appends it to
  the dev list and returns the merged `content_root`. The recursion stops at its
  own `dev.contains(&file)` guard, so the vanilla body runs once. An unwritable
  cache logs a warning and continues with no content instead of failing.

Verified in game with **only the bundle** (`EMBEDDED=1`, no `--dev-mod`): the
whole scenario passes, the written file is byte-identical to
`content/oritech.hmod`, and the control leg (same binary, `.horizon-cache`
replaced by a plain file) leaves the block id unknown and gives no item.

## Verification

Every staged build/test/e2e ran through `ports/tools/build-slot.sh` (the package
step's compile forwarded to the second machine); `CARGO_INCREMENTAL=0`, no bare
cargo, no `--target-dir`. Evidence: `ports/_shared/evidence/oritech/`.

| Step | Evidence | Result |
|---|---|---|
| runtime TDD (red) | `test-red.log` | **0 passed, 17 failed** — every body `todo!()` |
| runtime tests (green) | `test-green.log` | **17 passed**, 0 failed |
| fmt | `fmt.log` | `cargo fmt --all -- --check` and `rustfmt --check mixins/oritech/*.rs`, both exit 0 |
| clippy | `clippy.log` | `--all-targets --locked --offline -- -D warnings`, exit 0, `Finished` |
| stage | `ladder/stage.log` | `stage_changed: true`, 2 modules, 11 injections |
| staged check | `ladder/check.log`, `horizon-check.log` | `cargo_exit: 0`, **0 warnings** |
| embedded tests | `ladder/test.log`, `horizon-test.log` | `test result: ok. **17 passed**; 0 failed; 1240 filtered out` |
| fast build | `ladder/build.log`, `horizon-build.log` | `cargo_exit: 0`, **0 warnings** |
| e2e | `e2e.log` | **PASS**, `EXIT:0` |
| fail-capability | `e2e-selftest.log` | `SELFTEST=1` → **EXIT:1** (`89 ticks spent 2848 FE, expected 2880`) |
| e2e, one file only (`EMBEDDED=1`, no `--dev-mod`) | `e2e-embedded.log` | **PASS**, `EXIT:0`; the control leg shows the ids unknown without the embedded file |
| embed fail-capability | `e2e-embedded-selftest.log` | `EMBEDDED=1 SELFTEST=1` → **EXIT:1** |
| log checker | `check-e2e-logs.py oritech --strict` | 4 logs, 4 ok, 0 bad |
| `.hmod` build/check | `package.log` | 19,622 B, `7a189137…deabf`, 26 entries, “no code: content only” |
| `.hnmod` (content embedded) | `package.log` | 35,047 B, `60c38261…fa93c`, 16 entries incl. `mixins/oritech/data/oritech-content.hmod` |
| `cargo horizon-mod check --kind native-mod` | `package.log` | exit 0, `native-mod … for 26.3` |
| reproducibility | `package.log` | two consecutive `tools/package.sh` runs: identical SHA-256 for both artifacts |

### In-game transcript (quoted from `e2e.log`)

```
  info(0,100,0): Basic Generator at [0, 100, 0]: 0/50000 FE, burning 0/0 ticks, fuel empty, t=142
  info(4,100,0): Pulverizer at [4, 100, 0]: 0/25000 FE, progress 0 recipe oritech:pulverizer/bone, input minecraft:bone x1, out0 empty, out1 empty, t=337
  the unpowered machine kept its bone and made nothing
  click: {"ok":true,"block":"oritech:basic_generator_block","inventory_change":{}}
  generator alone: 1440 FE, burning 1555/1600 ticks, minecraft:coal x4
  info(4,100,0): Pulverizer at [4, 100, 0]: 9648/25000 FE, progress 11 recipe oritech:pulverizer/bone, input minecraft:bone x1, out0 empty, out1 empty, t=424
  info(4,100,0): Pulverizer at [4, 100, 0]: 6800/25000 FE, progress 0 recipe none, input empty, out0 minecraft:bone_meal x6, out1 empty, t=563
  89 ticks spent exactly 2848 FE (9648 -> 6800), output minecraft:bone_meal x6
  the generator moved 3584 FE into the adjacent pulverizer
  the powered machine finished: minecraft:bone_meal x6
  after relaunch: 0/50000 FE, burning 1049/1600 ticks (was 1160), minecraft:coal x4
  (the buffer reads 0 because the adjacent pulverizer drains it every tick)
  has(4,100,0) minecraft:bone_meal x6: ok
PASS: an unfuelled generator made no FE, a pulverizer with no power kept its bone, one coal click started the burn at 32 FE a tick, bone became exactly 6 bone meal in exactly 100 ticks for exactly 3,200 FE, the adjacent pulverizer ran on the generator's FE, stone was refused by both machines, and the machines survived a relaunch
EXIT:0
```

The run is fail-capable four ways: `SELFTEST=1` flips the energy-spent
expectation and exits 1 (both legs); A, B and F are controls that must not move
a number (no fuel, no power, a non-fuel/non-recipe item); D and E assert exact
energy arithmetic (32 FE x ticks) rather than "some FE appeared"; and the
embedded run's control leg shows the same ids unknown without the bundled
content.

The 100-tick leg: the first read lands 11 ticks into the operation
(`9648 = 10000 - 11 x 32`), the rest costs `89 x 32 = 2,848`, so the whole
operation is `100 x 32 = 3,200 FE` — the jar's `time: 100` and its 32 FE/t.

## Deviations and gaps (slice 1)

1. **The energy buffer's key is the API's `energy` (int), not upstream's
   `oritech.machine_energy` (long).** API 142 reads and writes the int `energy`;
   every value here fits, and the buffer is a real `Capabilities.Energy.BLOCK`
   to other mods.
2. **Progress is saved with the recipe id** (`oritech.machine_recipe`).
   Upstream does not save `currentRecipe`, so its first tick after a reload
   resets `progress`; here a reload continues the operation. The visible rule
   (a different input restarts the count) is upstream's.
3. **No GUI/screen.** Upstream opens a machine screen with an energy bar, a
   progress arrow and addon slots; this slice inserts by right-click or
   automation and reads state with `/oritech info`. The menu, the screen, its
   textures and shift-click routing are deferred.
4. **No GeckoLib rendering.** The machines are drawn as a full cube of their own
   texture (the jar's blockstate is a GeckoLib placeholder). No animations, no
   `lit` state, no particles (`PulverizerBlock`'s `stepOn` damage included).
5. **The machines have no crafting recipes.** They need Oritech components
   (`motor`, `magnetic_coil`, nickel/copper tags) that are not in this slice;
   carrying the recipes would ship uncraftable ones. Gained with `/give` here.
6. **117 of the 124 pulverizer recipes are not carried**: they name Oritech
   dusts/clumps/gems (the ore-processing chain) that this slice does not add.
   The seven carried ones are the vanilla-in/vanilla-out recipes.
7. **No dust auto-combine** (`PulverizerBlockEntity.combineSmallDusts`: 9 small
   dusts + a crafting lookup → 1 dust) and no second-output recipes in this
   slice (none of the carried recipes has one; the slot and the rule exist).
8. **The energy link is adjacency.** Upstream pushes to its six neighbours
   through `getOutputTargets`; here the same six neighbours are walked at
   `level_tick_post`. No energy pipe, cable or power pole (the mod's network is
   a gap; ARCHITECTURE.md §3 records that the pin has no network/graph API).
9. **Redstone control and addons do nothing.** The basic generator has no addon
   slots upstream; the pulverizer's one addon slot, the addon items, the speed
   and efficiency multipliers and the burst ticks are all fixed at 1 here
   (`BaseAddonData.DEFAULT_ADDON_DATA`).
10. **No comparator output** for the buffers; the block has no `has_analog_output`
    hook declared, so a comparator reads the container, not the FE.
11. **Breaking a machine loses its FE and its slots' contents are the vanilla
    container drop** — the loot tables are the jar's plain self-drop (upstream
    keeps energy in the block entity too).
12. **Bucket fuels are accepted here.** Upstream's `tryConsumeInput` refuses a
    `BucketItem`; this port burns any item the engine's fuel table knows, and
    honours the crafting remainder (a lava bucket leaves a bucket). A
    deliberate, recorded difference.
13. **Not carried:** the powered furnace (a multiblock machine that needs its
    core assembled), the assembler, atomic forge, foundry, refinery, centrifuge,
    cooler, the accelerator ring, the reactor, the augment stations, the jetpack
    and equipment, the resource-node worldgen and the ores. All later slices.

## Campaign gates at this touch

- `python3 ports/tools/precheck-mod.py oritech` → exit 0, `DISPATCHABLE`, jar
  licence `CC0-1.0` (rank 0).
- `python3 ports/tools/check-e2e-logs.py oritech --strict` → 4/4 logs OK.
- `python3 ports/tools/check-skills.py --notes ports/oritech` → the `Skills:`
  line below.
- `python3 ports/tools/upstream_ready.py oritech` → every gate green except the
  ledger status, which the orchestrator records (`--include-blocked` shows the
  rest). This port does not write `ports/ledger.csv`.
- Pin watch at this touch: `check-pin-updates.py` reported the pin **5,056
  commits** behind main with `+2` hooks (`world_hold`, `world_warp`) and `+3`
  helpers (`force_chunk`, …), none of which this slice needs. Stayed on the pin.

## Skills

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-port

`cargo fmt`, `cargo clippy --all-targets -- -D warnings` and `cargo test` were
run before hand-back. `#[allow(private_interfaces, reason = "the injected bundle
is this crate's own module")]` marks the injected module's own private
`ModBlockEntity`/`Container`/`Screen` parameters (the same exception
`charginggadgets`, `botanypots` and `powah` record), and
`#[allow(dead_code, reason = "pure API: the glue builds the state from NBT, the
tests use the empty one")]` marks the two `new()` constructors.

## Provenance (upstream analysis)

Repository `https://github.com/Rearth/Oritech`, tag **`v1.2.13`**, commit
**`4069b6dd14b05dfe0c80126618739b64054630ea`** (2026-10-05, "Add 1.2.13
changelog"); shallow clone deleted after the findings were written. Files read
and behaviour extracted: [`FINDINGS.md`](FINDINGS.md). The jar stays as licence
evidence at `ports/_shared/licence-cache/oritech-neoforge-1.21.1-1.2.13.jar`.
Clean-room rewrite: no Java was copied or translated and no jar was decompiled.

## Packaged artifacts

| File | Size | SHA-256 | Entries |
|---|---:|---|---:|
| `content/oritech.hmod` | 19,622 B | `7a189137fcef9bf92c6771c28edd0c3964a29a1eb1fc7b3d5c01971e41cdeabf` | 26 |
| `oritech.hnmod` | 35,047 B | `60c382616c8c0c91476303148a341f0814517087f8cdf37a9c82fb4b5bffa93c` | 16 |

The `.hnmod` carries the content mod as
`mixins/oritech/data/oritech-content.hmod` (19,622 B, the same SHA-256), so it
is the single artifact a registry entry needs.

### Port version (reviewer rule, playbook §1.7)

The registry version is the **port's** version, not the original mod's: the
manifest, `horizon-mixin.toml` `[mod]` and the artifact name all say **0.1.0**,
not the jar's 1.2.13.

## Review repairs (PR #671)

- **[P2] `runtime.rs::output_fits(None, …)` returned true for any result.** The
  parser accepts result counts 1..=99 while `grow_output` clamps to the item's
  stack limit, so a 99-item result into an empty 64-stack slot lost 35 items and
  still consumed the input. `output_fits` now rejects an empty-slot result larger
  than one stack (`result.count <= max_stack`), and
  `an_empty_output_slot_rejects_a_result_larger_than_one_stack` is the
  regression test. `cargo test` and the staged ladder are re-run below.
- *"The entry original link `[oritech](Rearth/Oritech)` is relative"* — the
  entry links `https://github.com/Rearth/Oritech` and credits Rearth.
- Staging (`oritech.hnmod` not in the registry release/staging) is the
  orchestrator's (horizon-mods#686).

### Verification after the repairs

- Artifact: `oritech.hnmod`, 42,476 B, SHA-256 `1b21ad66b549cb217ec654b47edf4faaa90380b521aeab26ede30f768f3ae614` (rebuilt twice, identical bytes; `tools/package.py`; the embedded content equals `content/oritech.hmod`).
- `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings` and `cargo test --locked --offline`: clean, 18 passed; the embedded run (`python3 tools/horizon.py test --horizon ports/_shared/pins/horizon-1d63e0a`) is 18 passed, 0 failed (`target/horizon-test.log`).
- `build-slot.sh e2e --job … --port ports/oritech -- tools/e2e.sh`: PASS, log `ports/_shared/evidence/oritech/e2e-repair.log` ends `EXIT:0` (`check-e2e-logs.py oritech --strict` exit 0).
- `python3 ports/tools/upstream_ready.py oritech` and `check-skills.py --notes ports/oritech`: exit 0.

## Migration to the SDK format (0.2.0, 2026-11-18)

Horizon's mod-API merge (#16941, launcher ≥ 0.2.70, PR #17992) retired the `.hnmod`
container; the registry closed every `.hnmod` submission on 2026-11-18 with one reason
(*"republish this as a native `.hmod` with the SDK from the next Nightly"*). This port's
former submission, **PR #883** (`oritech` 0.1.0), was closed by that purge. **0.2.0** is
the same slice republished as one flat SDK `.hmod`; **`src/runtime.rs` and its 18 tests are
unchanged, byte for byte**. The changelog text is at the end of this section.

- **Pin:** SDK nightly **`0b14f8acfd97fa2c750e42795249dcc981178ca4`** (2026-11-18,
  `package_format` 6, `content_api` "0.2", rust 1.99.1), mixins
  **`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`**, launcher 0.2.78, `cargo-horizon-mod`
  from `horizon-rust/horizon@main` (0.2.x). The SDK is cached in-tree at
  `ports/_shared/sdk/0b14f8a/` and was copied into `.horizon/sdk/` (gitignored, never
  packed), so every step below ran offline.
- **Version:** the port's own **0.2.0** (the retired bundle was 0.1.0; a resubmission is
  always a new version). The mod's identity is `horizon-mod.toml`, not Cargo.
- **Class + tier** unchanged: class **content**, tier **deep** (`ports/ledger.csv`), still
  delivered as the **machines** shape this slice needs (two block entities, a declared
  container and a declared FE buffer, one recipe type, one energy link). No re-tiering, no
  new feature.
- **Licence** unchanged: **CC0-1.0**, rank 0, read from the jar's own
  `META-INF/neoforge.mods.toml` (`audit_licences.py --mod oritech --fetch` → `matches True`).
  Local-only until the maintainer approves publishing.

**Done in this order** (the retired tree was gone before the first SDK build): the old
layout moved to `ports/_shared/evidence/oritech/retired-hnmod-0.1.0/`, `assets/` + `data/`
copied to the package root from `content/`, `src/runtime.rs` copied with `cp` and proved
with `cmp` + `sha256sum`, `cargo test` run on the new crate **before any glue existed**
(18 passed, `evidence/oritech/sdk-runtime-first.log`), the glue's tests written first and
run **red** against `todo!()` bodies (7 failed, `sdk-glue-red.log`), and only then the glue
implemented.

### File map (old → new)

| 0.1.0 path | Now | Evidence |
|---|---|---|
| `mixins/oritech/runtime.rs` | `src/runtime.rs`, **byte-identical** (SHA-256 `0451000b2c153b1be1bb6750096a8cbf71b9c49de956ad7bc7195333c770661e`, `cp` then `cmp`, and the same hash for `unzip -p oritech.hmod src/runtime.rs`) | `retired-hnmod-0.1.0/mixins/oritech/runtime.rs` |
| `mixins/oritech/support.rs` (glue, `oritech_state` module) | `src/support.rs` (same glue, typed): declarations, saved state, both ticks, the recipe cache, the energy move, the right click, the command bodies | `retired-hnmod-0.1.0/mixins/oritech/support.rs` |
| `mixins/oritech/horizon-mixin.toml` (2 `[[module]]`, 11 `[[injection]]`) | no plan: `Registrar` declarations + typed `Hooks`/Part methods | `retired-hnmod-0.1.0/mixins/` |
| 11 helper `.rs` files (`block_entity`, `block_entity_ticks`, `block_entity_container`, `block_entity_energy`, `block_entity_tick`, `level_tick_post`, `right_click_block`, `register_commands`, `perform_command`, `world_lifecycle`, `embedded_content`) | methods of `impl Hooks`, of the two Parts, or `Registrar` calls; no per-hook files | `retired-hnmod-0.1.0/mixins/oritech/` |
| `mixins/oritech/data/oritech-content.hmod` + `embedded_content.rs` (the AE2 write-out) | **gone**: code and content are one package, so there is nothing to embed | `retired-hnmod-0.1.0/mixins/` |
| `content/horizon-mod.toml` + `content/assets/` + `content/data/` | the package root: `horizon-mod.toml`, `assets/`, `data/` — all 25 carried files byte-identical (`sha256sum` diff empty; `tools/carry_content.py --check` → `25 files, 0 differ`) | `retired-hnmod-0.1.0/content/` |
| `content/oritech.hmod` (19,622 B) | not needed: the content is inside the one package | `retired-hnmod-0.1.0/content/oritech.hmod` |
| `oritech.hnmod` (42,476 B, embeds the content) | `oritech.hmod` (**56,147 B**, native + content) | `retired-hnmod-0.1.0/oritech.hnmod` |
| `compatibility.json`, `rust-toolchain.toml` | `[native]` in `horizon-mod.toml`; the pinned SDK decides the toolchain | `retired-hnmod-0.1.0/` |
| `tools/horizon.py`, `tools/package.py`, `tools/package.sh`, `tools/add-notices.py` | **gone** (staging and `.hnmod` packaging belong to the retired format) | `retired-hnmod-0.1.0/tools/` |
| `Cargo.lock` (the old crate's) | deleted; the new crate resolves **its own** lock, which **ships** (trap 1 below) | — |

**Kept and updated:** `tools/carry_content.py` (now writes `assets/` + `data/` at the package
root and no longer writes a manifest — the root `horizon-mod.toml` is the only one),
`tools/parse_info.py`, `tools/e2e.sh` (launcher-built game; see the gap list), `FINDINGS.md`,
`CONTENT.md`, `PLAN.md`, `notes.md`, `LICENSE`, `LICENSE-NOTICE.md`, `README.md` and
`AGENTS.md` (both rewritten for the flat layout — trap 6).

### Manifest mapping

- identity: `id = "oritech"` (also the resource namespace), `name`, `version = "0.2.0"`
  (the port's version, not the jar's 1.2.13), `authors = ["Rearth", "AdLf0208"]`,
  `license = "CC0-1.0"` in `Cargo.toml`.
- `api = "0.2"` (exact), `side = "both"` (single player's integrated server belongs to the
  client installation, so a LAN host and single player need it),
  `capabilities = ["registries"]` (the one shared value; this package really does declare two
  blocks and their block entity types).
- `[native] game = "26.3"`, `horizon = "0b14f8a…"`, `mixins = "e59da90…"` replace
  `[compatibility] horizon_revision` and the bundle's mixins revision (`5a64af93…` →
  `e59da909…`).
- `[mod] priority = 100` is gone; nothing in this slice needs ordering
  (`#[listener(priority = …)]` is the new lever).

### Helper → hook table (every injection and every module, each with a home)

| 0.1.0 `[[injection]]` / module | 0.2.0 | Mapping |
|---|---|---|
| `[[module]] runtime` (`runtime.rs`, injected as `crate::game::oritech`) | `pub mod runtime;` in `src/lib.rs` | an ordinary Rust module now; the file is byte-identical |
| `[[module]] state` (`support.rs`, `crate::game::oritech_state`) | `mod support;` | the glue is an ordinary private module; no `//!`/`#![…]` in it, so no `E_MODULE` |
| `block_entity` (15) | `BlockEntityPart::block_entity` on `GeneratorPart` / `PulverizerPart`, attached to the types declared by `Registrar::block_entity_type(…).blocks(…)` | the type owns the id now, so the method answers an empty compound only |
| `block_entity_ticks` (15) | `BlockEntityPart::block_entity_ticks` → `event.ticks = true` | unchanged |
| `block_entity_container` (16) | **no hook**: `Registrar::block_container(&block, support::container(block))` in `Hooks::register` | a declaration keyed by the block; the retired hook's shared `&mut Option<ModContainer>` is gone, so a foreign block cannot be touched |
| `block_entity_energy` (142) | **no hook**: `Registrar::block_energy(&block, support::battery(block))` | same numbers: generator 50,000 / 0 in / 256 out; pulverizer 25,000 / 256 in / 0 out |
| `block_entity_tick` (17) | `BlockEntityPart::block_entity_tick` | `event.pos`, `event.entity.nbt`/`.items`; the Part answers `Unchanged` when nothing moved (trap 4) |
| `level_tick_post` (23) | `Hooks::level_tick_post` → `support::on_level_tick_post(host, event.level)` | `native_move_energy` → `move_energy` over the level's `ENERGY` handles, in one transaction per side |
| `right_click_block` (21) | `Hooks::right_click_block` → `support::right_click` | the pre-block, cancellable route; `canceled = true` is `Flow::Cancel` + `InteractionResult::Success` |
| `register_commands` (8) | `Hooks::register_commands` (`event.commands`) | the same two usages, typed (`<pos:block_pos>`, `<amount:integer>`) |
| `perform_command` (8, a raw line) | `Hooks::run_mod_command` (`event.command.literals` + typed `argument(…)`) | `Flow::Cancel` = handled; the readout text is byte-identical (tested) |
| `world_lifecycle` (44) | `Hooks::world_lifecycle` → `support::reset_world_state()` | drops the recipe cache and the push queue |
| `embedded-content` (`content_root` HEAD, cancellable) | **none — an explicit gap closed by the format** | one `.hmod` carries `assets/` + `data/`; the cache write, the `native_data!` blob and its control leg have no purpose |

`uses.json` in the package is the audit of that table: **394 surface entries**, 8 hooks
(`block_entity`, `block_entity_ticks`, `block_entity_tick`, `level_tick_post`,
`right_click_block`, `register_commands`, `run_mod_command`, `world_lifecycle`), 3 Part
methods, the two `DefaultCapabilitiesRegistrar` declarations, `fn:move_energy`,
`EnergyHandler::{amount,capacity,insert,extract}`, the host handles
(`block_entity`, `item_slot`/`set_item_slot`/`merge_data`/`set_changed`, `recipes_of_type`,
`recipe_ingredient`, `item_burn_time`, `max_stack_size`, `item_crafting_remainder`), both
macros and the `horizon:energy` + `registries` capabilities
(`evidence/oritech/sdk-uses-summary.log`).

`runtime.rs` is untouched: `Generator`, `Pulverizer`, `PulverizerRecipe`, `can_output`,
`output_fits`, `ingredient_json`, `clamp_energy`, `is_fuel`, `Work`, `Step`, `RecipeResult`,
`RecipeError` and the two capacities are called exactly as before; the glue only converts
between the SDK's types and theirs.

### The ladder (measured 2026-11-18, every step in a `build-slot.sh` lease)

`build-slot.sh` still speaks the retired tool, so it is used as the **slot guard only**
(`BUILD_LOCAL=1`, steps `test|lint|fmt|build|check`); there is no staging step and no staged
tree — the crate is compiled in place against `.horizon/sdk/`. `CARGO_INCREMENTAL=0`, no
`--target-dir`. Logs in [`../_shared/evidence/oritech/`](../../_shared/evidence/oritech/).

| Step | Command | Result |
|---|---|---|
| runtime carried, before glue | `cargo test --offline` with only `pub mod runtime;` | **18 passed**, 0 failed (`sdk-runtime-first.log`) |
| glue red | same, glue bodies `todo!()` | **7 failed**, 18 passed (`sdk-glue-red.log`) |
| tests | `cargo test --offline` | **25 passed** (18 `runtime::`, 7 `support::`), 0 failed (`sdk-test.log`) |
| lints | `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`sdk-clippy.log`) |
| format | `cargo fmt --check` (**not** `--all`) | clean, empty diff (`sdk-fmt.log`) |
| package | `cargo horizon-mod build` | `Built ./target/horizon-mod/oritech.hmod` (`sdk-build.log`) |
| same package twice | build again after deleting the artifact | **56,147 B**, SHA-256 `0d4e2d05b07b16746a04f15d5a64135829bfba115e37303896ffa5eaddb3f1bc` **both times** (`sdk-build-second.log`, `sdk-sha256.txt`) |
| registry check | `cargo horizon-mod check oritech.hmod` | `oritech 0.2.0 (native-mod, format native-1/0b14f8acfd97fa2c750e42795249dcc981178ca4/e59da9094f0c2fdda6c627fe9eff22dec6a906f0, for 26.3)` / `56147 bytes … unsigned`, **exit 0** (`sdk-check.log`) |
| fits the pinned build | `cargo horizon-mod fits oritech.hmod --build nightly` | `Oritech:` / `0b14f8a  made for`, **exit 0** (`sdk-check.log`) |
| `runtime.rs` untouched | `unzip -p oritech.hmod src/runtime.rs \| sha256sum` | `0451000b…661e` = `src/runtime.rs` = the retired file (`sdk-runtime-sha256.txt`) |
| content carry unchanged | `python3 tools/carry_content.py --check` | `25 files, 0 differ` (`sdk-content-carry.log`) |

The archive is **35 entries**: `horizon-mod.toml`, `Cargo.toml`, `Cargo.lock`, `LICENSE`,
`LICENSE-NOTICE.md`, `README.md`, `src/{lib,runtime,support}.rs`, `uses.json`, `assets/…`
(11) and `data/…` (14). `notes.md`, `FINDINGS.md`, `CONTENT.md`, `PLAN.md`, `AGENTS.md` and
`tools/` are **not** packed (the tool packs a root-document whitelist), so the package ships
no working notes; `LICENSE` and `LICENSE-NOTICE.md` are inside it.

### Traps this migration hit (new to this port; the next one must know)

1. **A registry dependency makes the lock a package file, not a leak.** The carried
   `runtime.rs` parses the recipe JSON with `serde_json`, so the crate needs
   `serde_json = "1"` and `cargo horizon-mod build` **packs `Cargo.lock`** — the opposite of
   `imfast`'s trap 5. Here the lock *is* this package's record of its pins (resolved
   `serde_json` 1.0.154 from this box's cache) and belongs inside it, exactly as
   `securitycraft` recorded for `sha2`. A future builder additionally needs
   `horizon-launcher native-lock .` on the machine that builds the game (gap 2).
   **Superseded on 2026-11-23 (0.2.14):** the registry now refuses a registry dependency outright
   (R9), so `serde_json` is gone, the reader is `src/json.rs`, and no `Cargo.lock` is packed. This
   bullet stays as the record of the retired rule; see *0.2.14 — the registry's R9*.
2. **A block-entity tick's payload edits are discarded by `Unchanged`.** `event.reply`
   defaults to `Changed` and `*event.reply = Unchanged` throws away **this Part's** `nbt` and
   `items` writes. A machine that answers `Unchanged` while its energy moved would silently
   lose the tick. Both Parts compare the state before/after (plus a resize and a fuel
   change) and answer `Unchanged` only when nothing moved, so an idle machine stops dirtying
   its chunk without ever dropping a write.
3. **`host.levels()` is not on `Host` alone** (`E0599: no method named 'levels'`): it needs
   the `ServicesHost` trait in scope. In a tick the simpler and correct read is
   `host.level(host.dimension())` — a block-entity tick always runs in the level in place —
   which is what `support::in_place_level` does.
4. **`host.transaction(…)` needs `HostTransaction` imported** (`E0599` with the misleading
   hint `transaction_open`). One `use mod_api::HostTransaction;` fixes it.
5. **`max_stack_size` takes an `ItemKey`, not an id.** The pure `can_output` asks for a max
   stack *by item id* (recipe results name ids), so the glue resolves it:
   `Identifier::parse(id)` → `host.item_key(&id)` → `host.max_stack_size(key)`, 64 when
   unknown. `ItemResource::of(&stack)` is the same shape for the click's extract.
6. **A root document that still describes `mixins/` ships inside the package.** `build`
   packs `README.md`; the migrated one is part of the change, not a nicety. `AGENTS.md` is
   not packed but was rewritten too, because it told the next reader to run `tools/horizon.py`.
7. **The recipe table is a published-resources read.** `host.recipes_of_type("oritech:pulverizer")`
   returns `Arc<[Recipe]>` whose `json` is the file as written; the pure parser still reads
   that text, and the ingredient is resolved from its JSON via
   `host.recipe_ingredient(&json.to_string())`. The 40-tick cache from 0.1.0 is kept (a
   `/reload` lands within two seconds) and cleared at `world_lifecycle`.
8. **`Ingredient` is cacheable but only testable with a host.** It is plain data
   (`HashSet`, shapes, a rule), so it lives in the `static Mutex<Option<Vec<Resolved>>>`; its
   `test(host, stack)` needs the host at match time and must not be called per candidate
   without one.
9. **A Part is per block-entity type, not per block id.** The retired tick read `entity.id`
   (the block id) to pick a machine; now each type has its own Part, so the tick never
   branches on an id. Only the readout needs the block id, and it reads
   `level.block(host, pos).id(host)`.
10. **The dropped click needs `InteractionResult::Success`, not just `Flow::Cancel`.** A bare
    cancel answers the default `Pass`, which would let the held block's own use run; the
    retired `canceled = true` ended the click. `Success` is the same end the 0.1.0 hook had.
11. **A creative hand gives for free through `ItemPlace`.** `PlayerHand.extract` already
    gives without losing any for a creative player, so the retired `if !game.creative` check
    is gone; the insert and the take share one transaction, so a refused extract leaves the
    slot unchanged.
12. **The retired `setChanged` fake disappears.** `merge_data` (in `/oritech energy`) marks
    the chunk changed, and a `Changed` tick payload is the write-back; `set_changed` is still
    called after a click write.
13. **`cargo horizon-mod check` with no file compiles wasm** (`can't find crate for 'core'`).
    The package check is `check <file.hmod>`; `cargo test`/`cargo clippy` are the native
    gate.
14. **`cargo fmt --all` reports the fetched SDK.** `cargo fmt --check` only. `src/runtime.rs`
    was never formatted by `cargo fmt`: `rustfmt --edition 2024 src/lib.rs src/support.rs`
    was run explicitly and the runtime hash re-checked afterwards.
15. **No `rust-toolchain.toml`.** The package deliberately has none; the pinned SDK (rust
    1.99.1 declared) and the launcher decide, and this crate compiled here with rustc 1.97.0,
    edition 2024.
16. **The retired e2e cannot run here.** It needs a game built by the launcher with this
    package (`horizon-launcher native-build … --trust-native-code`) and no launcher is
    installed, so **no 0.2.0 in-game leg is claimed** (gap 1).

### Behaviour that changed with the format (deliberate, and why)

- **The embedded-content control leg is gone** (no gap: the format carries the content). The
  retired `EMBEDDED=1` leg proved the bundle wrote its own `.hmod` out; there is no such file
  any more, and the same ids load from `data/` inside this package.
- **Usage messages for a malformed command now come from the dispatcher.** The retired
  `perform_command` printed `usage: /oritech info <x> <y> <z>` itself; `run_mod_command`
  receives typed arguments, and vanilla answers a wrong arity. The readout lines themselves
  are byte-identical and tested (`the_info_lines_are_the_ones_the_e2e_asserts`,
  `a_working_pulverizer_prints_its_recipe_and_input`).
- **`tools/e2e.sh` now launches a launcher-built game.** `GAME=` is required and there is no
  `--dev-mod`; `CONTROL_GAME=` (with `CONTROL=1`) is the differential leg — a build without
  this package, where both ids must be unknown. `SELFTEST=1` still flips the exact-FE
  assertion, so the scenario is still fail-capable.

### Gaps after the migration

1. **No in-game re-run in this environment.** No launcher and therefore no `0b14f8a` client:
   `tools/e2e.sh` needs `GAME=<launcher-built horizon-client>`. The four 0.1.0 runs
   (`evidence/oritech/e2e.log`, `e2e-selftest.log`, `e2e-embedded.log`,
   `e2e-embedded-selftest.log`) are the **historical** evidence for a `runtime.rs` that did
   not change; what changed is the transport of the same calls, not the rules.
2. **A registry dependency needed the launcher's lock step — closed by 0.2.14.** The machine that
   builds the game used to need `horizon-launcher native-lock .` for `serde_json` (the shipped
   `Cargo.lock` recorded the resolution; the launcher re-resolves against its own crates). With the
   registry's R9 the dependency is gone and the reader is in-tree, so no lock step for it remains;
   the launcher build still writes a probe lock of its own, removed before the package is built.
3. **The block entity's type id and the block id differ** (`oritech:basic_generator` vs
   `oritech:basic_generator_block`). Any later code that looks a machine up by type must not
   assume the block id; the readout uses the block.
4. Everything in *Deviations and gaps (slice 1)* still stands: no GUI/screen, no GeckoLib
   rendering, no crafting recipes for the machines, 117 of 124 pulverizer recipes, no
   addons/redstone/comparator, and the multiblock machines, the accelerator and the ores are
   later slices.

`## Upstream defects fixed`: none found in this migration. The 0.1.0 repair (a recipe
result larger than one stack into an empty slot) was a port defect, already fixed and
covered by `an_empty_output_slot_rejects_a_result_larger_than_one_stack`.

### Changelog for the resubmission (supersedes #883)

> Supersedes **#883**, closed on 2026-11-18 because Horizon retired the `.hnmod` container
> (#16941; PR #17992 cleans up the old files). 0.2.0 is the flat SDK package: `api = "0.2"`,
> `[native]` pinned to nightly `0b14f8acfd97fa2c750e42795249dcc981178ca4` and mixins
> `e59da9094f0c2fdda6c627fe9eff22dec6a906f0`, launcher 0.2.78, for 26.3. The eleven old
> injections became eight typed hooks (`block_entity`, `block_entity_ticks`,
> `block_entity_tick`, `level_tick_post`, `right_click_block`, `register_commands`,
> `run_mod_command`, `world_lifecycle`) plus `Registrar::block_container` and
> `Registrar::block_energy` declarations and two block-entity Parts; the content half now
> travels in the same package instead of an embedded `.hmod`; `src/runtime.rs` and its 18
> tests are unchanged, byte for byte. Package: 35 entries, **56,147 B**, sha256
> `0d4e2d05b07b16746a04f15d5a64135829bfba115e37303896ffa5eaddb3f1bc`; `check` and `fits`
> exit 0; two builds give the same bytes. No 0.2.0 in-game run: the launcher is not
> installed here (gap 1).

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices

## Review fixes (2026-11-18) — registry source review #1218

Skills: superpowers/using-superpowers,systematic-debugging,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices

File: `var/review-all/1218-oritech.md`. Package **0.2.1**, `oritech.hmod` 54,808 B, sha256
`de762c4efd93b034561223d5ddb18b9c8fa44765ccb332069fe7fa12b5fc6d73`.

1. **`src/support.rs:297` the pulverizer ignored the SDK's refusal to set a count to zero, so the
   last input returned to its slot after the output was granted and a powered machine produced
   from the same item for ever.** `finish_operation` now consumes the input **before** granting
   the output: `runtime::after_consuming(count)` is `None` for the last item (the slot stays
   empty, which is how the SDK represents an empty slot), `Some(left)` otherwise; a count the
   stack refuses aborts before any output. Pinned by
   `consuming_the_last_input_empties_the_slot_instead_of_keeping_it`.
2. **`src/support.rs:460` the right-click hook ran for spectators.** The acting player's game mode
   is now checked before the click is claimed or written: a spectator's click returns
   `Flow::Continue` and changes nothing. Pinned in game by phase **F2** (a spectator's coal click
   leaves the generator's fuel stack unchanged). `cargo test`: **26 passed**.

**Found by the in-game leg (fixed here, not in the reviewer's list).** The carried
`data/oritech/recipe/pulverizer/*.json` declare `oritech:pulverizer`, but the port never registered
a serializer for it, so the game refused every file at load (*"unregistered recipe serializer
oritech:pulverizer"*) — a hard startup crash, so the 0.2.0 package could not run. `register` now
declares the type and an object-preserving raw serializer; the port keeps reading the JSON with its
own matcher. The e2e feeds the machines by the player's right click (a mod block entity's slots are
not in the engine's vanilla container map, so `ctl container` cannot reach them) and reads the
`/oritech info` line, which already reports `input`/`out0`/`out1`. In-game: `PASS` + `E2E EXIT:0`
(`evidence/oritech-e2e/`), control `EXIT:1`; phase **F2** is the spectator.

## Slice 2 — the Powered Furnace multiblock and the machine cores (0.2.2, 2026-11-21)

**Why this family:** `notes.md`'s gap list names it first among the unported machines — gap **13**:
"Not carried: the powered furnace (a multiblock machine that needs its core assembled), the assembler,
atomic forge, foundry, refinery, centrifuge, cooler, the accelerator ring, the reactor, the augment
stations, the jetpack and equipment, the resource-node worldgen and the ores." `FINDINGS.md` lists the
same machine among the `MultiblockMachineEntity` family. It is the **system**, not one machine: the
core block, the assembled gate, the core-position lookup and "a broken core disassembles" are what the
foundry, refinery, atomic forge, deep drill and reactor all reuse. It also closes the hole slice 1
left: a generator can now drive a machine that turns ore into ingots.

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (a block entity, a declared container and FE buffer, a multiblock
assembly step, one recipe family read from the vanilla `minecraft:smelting` table). No renderer, no
GUI, no energy network — nothing beyond the tier.

### The jar's numbers (upstream `rearth/oritech` v1.2.13, commit `4069b6d`)

| Value | Upstream | This port |
|---|---|---|
| capacity 10,000 FE | `OritechConfig.FurnaceConfig.energyCapacity` (`init/OritechConfig.java:497`) | `FURNACE_CAPACITY` |
| insert 256 FE/t (`32 * 8`) | same, `:498` | `FURNACE_MAX_INSERT` |
| 32 FE a working tick | same, `energyPerTick` `:499`, and `calculateEnergyUsage` = `energyPerTick * efficiency(1) * (1/0.5) / 2` | `furnace_energy_usage()` |
| ×0.5 speed (half a vanilla furnace's time) | same, `speedMultiplier` `:500`; `PoweredFurnaceBlockEntity.getSpeedMultiplier` | `FURNACE_SPEED` |
| duration = `cookingTime * speed` (200 → **100** ticks) | `PoweredFurnaceBlockEntity.furnaceCraftingFinished` | `furnace_ticks()` |
| one core at offset **(0, 1, 0)** | `PoweredFurnaceBlockEntity.getCorePositions` | `CORE_OFFSET` |
| slots `(0, 1, 1, 1)`, inventory 2 | `getSlotAssignments` / `getInventorySize` | container: input 0, output 1 |
| seven cores, quality = the tier | `BlockContent.MACHINE_CORE_1..7` (`MachineCoreBlock(…, n)`) | `CORES` / `core_quality()` |
| a broken core disassembles, progress kept | `MultiblockMachineController.onCoreBroken` | the tick's core re-check |
| an unassembled machine does nothing | `PoweredFurnaceBlockEntity.serverTick` → `isActive(state)` | the tick's assembled gate |
| the recipe is vanilla smelting's first match | `getRecipeFor(RecipeType.SMELTING, …)` | `SmeltingRecipe::parse` + the engine's ingredient test |

### What was added

- `src/runtime.rs`: `FURNACE_*`, `CORE_OFFSET`, `CORES`, `core_quality`, `furnace_ticks`,
  `furnace_energy_usage`, `Furnace`, `SmeltingRecipe`/`SmeltError`. `Pulverizer::tick` and
  `Furnace::tick` now share one private `advance` step, so the two machines cannot drift apart; the
  pulverizer's own tests and behaviour are unchanged.
- `src/support.rs`: the furnace's container and buffer declarations, `FurnaceSaved`
  (`connectedCores` + `coreQuality` + the assembled flag), `tick_furnace` (assembly re-check, the
  smelting lookup, the exact consume-then-grant), `place_core`/`try_assemble` on the right click, the
  readout line, the third buffer in `/oritech energy`, and one cached recipe lookup for both tables.
- `src/lib.rs`: `FurnacePart` and the third block-entity type.
- Content: `oritech:powered_furnace_block` and `oritech:machine_core_1..7` — blockstates, models,
  item models, textures, 26.3 item definitions, block declarations, loot, lang, the machines tab and
  the pickaxe/stone-tool tags. `assets/` + `data/` are now **81 files** (`tools/carry_content.py
  --check` → `81 files, 0 differ`).
- `tools/{parse_info.py,e2e.sh}` extended; `PLAN-slice2.md` is the slice's plan; `VALIDATION.md` is
  the ladder.

### Deviations (slice 2)

1. **Assembly state is the block entity's saved compound, not a blockstate.** Upstream keeps
   `machine_assembled` on the block and `core_used` on the core (which also renders the core
   invisible). The pin can declare both as `state_properties`, but this slice keeps them in
   `oritech.multiblock.assembled` on the controller and re-checks the core block each tick instead:
   the core is visible either way here (no GeckoLib renderer), and one source of truth cannot
   disagree with itself. The core keeps upstream's `connectedCores`/`coreQuality` keys, so the
   saved shape is upstream's.
2. **The `lit` state is not declared.** `PoweredFurnaceBlock` has `LIT` and light level 15; with a
   `cube_all` model and no light support in the carried declaration the state has no renderer to
   drive — the same recorded gap as slice 1's `facing`.
3. **Container and buffer exist while unassembled.** The declaration API is per block; upstream
   registers the capabilities only after `initMultiblock`. The machine does nothing until assembled
   (the tick's gate, proven in phase H2), but its declared buffer can be filled by
   `/oritech energy` or a cable.
4. **The core block is not clickable.** Upstream forwards a click on a used core to its controller
   (through `MachineCoreEntity`); here the core is a plain block and the controller is the click
   target. Nothing depends on it.
5. **Extra chambers/addons are not ported** (gap 9 stands): one item is smelted per completion
   (`getBaseAddonData().extraChambers()` is 0 without a processing addon).
6. **`coreQuality` is stored and shown, not used**: upstream uses it to widen the addon scan, and
   addons are not ported.

### Verification (0.2.2)

Every Rust and package step ran in a `build-slot.sh` lease (`BUILD_LOCAL=1`); the launcher build is
outside the slot (it has its own global lock and its own cache). Logs in
[`../_shared/evidence/oritech/`](../../_shared/evidence/oritech/) and
[`../_shared/evidence/oritech-e2e/`](../../_shared/evidence/oritech-e2e/).

| Step | Command | Result |
|---|---|---|
| runtime + glue tests (red) | `cargo test --offline`, new bodies `todo!()` | **26 passed, 7 failed** (`slice2-test-red.log`, every failure `panicked at src/runtime.rs:…: not yet implemented`) |
| glue tests (red) | same, glue stubs | **35 passed, 3 failed** (`slice2-glue-red.log`) |
| tests (green) | `cargo test --offline` | **38 passed**, 0 failed (`sdk-test.log`) |
| lints | `cargo fmt --check` + `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`sdk-clippy.log`) |
| package | `cargo horizon-mod build` (no `Cargo.lock` in the tree) | **80,939 B**, sha256 `9af384e8…b037eefc`, **90 entries**, no `Cargo.lock` (`slice2-build.log`) |
| same package twice | delete the artifact, rebuild | `cmp` **identical**, same sha256 both times |
| registry check | `cargo horizon-mod check oritech.hmod` | `oritech 0.2.2 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)` / `80939 bytes … unsigned`, exit 0 |
| fits the pin | `cargo horizon-mod fits oritech.hmod --build 0a875da` | `0a875da  made for`, exit 0 |
| fits **another** build | `cargo horizon-mod fits oritech.hmod --build 0b14f8a` | `0b14f8a  fits`, exit 0 (the previous pin, so the check is not a tautology) |
| package gate | `python3 ports/tools/verify-sdk-package.py oritech` | **1/1** |
| e2e | `launcher-game.sh build oritech`, then `build-slot.sh run --step e2e` | **PASS** + `EXIT:0` (`e2e-slice2.log`) |
| e2e control (whole scenario on the package-less build) | `GAME=$CONTROL_GAME …` | **EXIT:1** — `the generator did not place` (`e2e-slice2-control.log`) |
| e2e in-run differential | `CONTROL=1` | the control game has no generator item and the generator, **furnace and core** ids stay `minecraft:air` (`e2e-slice2-differential.log`) |
| fail-capability, slice 1 | `SELFTEST=1` | **EXIT:1** (`89 ticks spent 2848 FE, expected 2880`) |
| fail-capability, furnace | `SELFTEST_FURNACE=1` | **EXIT:1** (`90 ticks needed exactly 2880 FE, so the buffer should hold 32, not 0`) |
| log checker | `check-e2e-logs.py oritech-e2e --strict` | 7 logs, 7 ok, 0 bad |

The furnace leg is fail-capable four ways: the no-core phase (a machine with ore and 5,000 FE does
nothing), the ten-tick arithmetic (320 FE must advance exactly ten ticks), the exact-FE completion
(a faster machine leaves FE behind; a slower one starves with 32 FE left and makes nothing), and
`SELFTEST_FURNACE=1`, which flips the last one and exits 1.

### In-game transcript (quoted from `e2e-slice2.log`)

```
  without a core: 5000/10000 FE after 60 ticks, progress 0, core empty
  unassembled, with ore and 5,000 FE: still progress 0, 5000 FE, no ingot
  core click: {"ok":true,"block":"oritech:powered_furnace_block"}
  block(8,101,0) = oritech:machine_core_2
  info(8,100,0): Powered Furnace at [8, 100, 0]: 3880/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 35 recipe minecraft:iron_ingot_from_smelting_iron_ore, input minecraft:iron_ore x1, out empty, t=1577
  assembled: core oritech:machine_core_2 quality 2, progress 35
  info(8,100,0): Powered Furnace at [8, 100, 0]: 1800/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe none, input empty, out minecraft:iron_ingot x1, t=1728
  5000 -> 1800 FE, exactly 3200 for one ingot, out0 minecraft:iron_ingot x1
  320 FE advanced the smelt exactly 10 ticks (0 -> 10 of 100)
  from progress 10: 90 ticks spent exactly 2880 FE, buffer 0, out0 minecraft:iron_ingot x2
  info(8,100,0): Powered Furnace at [8, 100, 0]: 9008/10000 FE, assembled no core empty quality 0, progress 31 recipe minecraft:iron_ingot_from_smelting_iron_ore, input minecraft:iron_ore x1, out minecraft:iron_ingot x2, t=2189
  core broken: assembled no, progress held at 31 for 60 ticks, 9008 FE unspent
  info(8,100,0): Powered Furnace at [8, 100, 0]: 6800/10000 FE, assembled yes core oritech:machine_core_4 quality 4, progress 0 recipe none, input empty, out minecraft:iron_ingot x3, t=2403
  reassembled with core 4 and finished the smelt it had started: out0 minecraft:iron_ingot x3
  7 cores placed and read back, machine_core_8 refused, the furnace item given
  oritech:pulverizer/bone: minecraft:bone -> minecraft:bone_meal x6
  oritech:pulverizer/blaze: minecraft:blaze_rod -> minecraft:blaze_powder x3
  oritech:pulverizer/dripstone: minecraft:dripstone_block -> minecraft:pointed_dripstone x4
  oritech:pulverizer/glowstoneore: minecraft:glowstone -> minecraft:glowstone_dust x3
  oritech:pulverizer/coalore: minecraft:coal_ore -> minecraft:coal x2
  oritech:pulverizer/diamondore: minecraft:diamond_ore -> minecraft:diamond x1
  oritech:pulverizer/lapisore: minecraft:lapis_ore -> minecraft:lapis_lazuli x6
PASS: … a powered furnace with no core smelted nothing even with ore and 5,000 FE in it, its core
arrived by a right click and assembly gated it, 320 FE advanced a smelt exactly ten ticks, iron ore
became an iron ingot for exactly 3,200 FE, breaking the core disassembled the machine mid-smelt and
kept its progress and reassembly resumed it, every new block placed and read back, every one of the
seven carried pulverizer recipes crafted with its input consumed
EXIT:0
```

### What slice 2 covered, and by which phase

(The machine-checked table for all three slices is under *Slice 3* → *Parity coverage*.)

| Family | Where |
|---|---|
| `oritech:powered_furnace_block` block + item | phase M (given + read back), H (placed), I (clicked) |
| `oritech:machine_core_1..7` blocks + items | phase M places all seven and reads each back; `machine_core_8` is refused |
| multiblock assembly (controller + core) | phase I: a core in the hand is placed above by a right click, the empty-hand click assembles, the readout is `assembled yes core … quality 2` |
| disassembly on a broken core | phase L: progress frozen for 60 ticks with FE unspent, then core 4 re-assembles and the smelt finishes |
| vanilla smelting recipe family | phase J: `minecraft:iron_ingot_from_smelting_iron_ore` (200-tick recipe) → 1 ingot in exactly 100 ticks for exactly 3,200 FE; the table is the game's own, so any smelting recipe runs |
| the furnace's FE buffer (10,000 / 256 / 0) | `H`/`J` readouts and `/oritech energy` writes; declaration pinned by a unit test |
| `oritech:pulverizer/bone` | phase D (100 ticks, 3,200 FE) and O |
| the other six carried pulverizer recipes | phase O: each crafted with its declared input, output id and count asserted, input consumed |
| the remaining 117 pulverizer recipes | not carried: they need the ore-processing items (dusts/clumps/gems) the port does not carry (gap 6) |
| GUI/screen, GeckoLib render, addons, energy pipes, the other multiblocks | not ported; recorded gaps |

### Carry defect fixed: the object-form ingredient

- **What it was.** The seven carried `data/oritech/recipe/pulverizer/*.json` were copied byte for byte
  from the jar, and a 1.21.1 recipe writes its ingredient as an object: `{"item": "minecraft:bone"}`,
  `{"tag": "minecraft:coal_ores"}`.
- **Why 26.3 rejects it.** The recipe loader reads ingredients in the bare form — an item id or
  `#tag`, or a list of them — and an object is refused at load (*"invalid ingredient (unresolved tag
  or malformed input)"*), so the file is dropped and the recipe can never match. The port's own cache
  reads the table, so the recipe was silently absent: the machine showed `recipe none`.
- **What changed.** `tools/carry_content.py` now rewrites the ingredient list only
  (`{"item": …}` → `"minecraft:…"`, `{"tag": …}` → `"#minecraft:…"`); results, time and type stay the
  jar's bytes-as-JSON, and the change is deterministic (`--check` → `81 files, 0 differ`).
- **What a user notices.** The seven recipes exist again: phase O crafts every one — bone → 6 bone
  meal, blaze rod → 3 blaze powder, dripstone → 4 pointed dripstone, glowstone → 3 glowstone dust,
  `#coal_ores` → 2 coal, `#diamond_ores` → 1 diamond, `#lapis_ores` → 6 lapis — and the input slot is
  empty afterwards. Phase N is the tag form end to end.
- Upstream report: not worth one (the jar targets 1.21.1, where the object form is valid; this is a
  data-pack format difference, not a mod defect).

### The in-game leg's own prerequisite

`cargo horizon-mod build` packs whatever `Cargo.lock` exists, and the gate requires none, so the tree
carries no lock; but `horizon-launcher native-build` needs one. The measured sequence is:

```sh
cd ports/oritech
CARGO_HOME=$HOME/.cache/horizon-e2e/root/data/horizon-launcher/cargo \
    cargo generate-lockfile --offline          # the game's own pins (syn 3.0.6, unicode-ident 1.0.26)
ports/tools/launcher-game.sh build oritech     # native-build + export the game and the control game
rm -f Cargo.lock                               # keep it out of the package
ports/tools/launcher-game.sh build oritech     # (not needed again; the game is cached)
eval "$(ports/tools/launcher-game.sh env oritech)"
ports/tools/build-slot.sh run --job W1-oritech --port ports/oritech --step e2e -- bash tools/e2e.sh
```

`horizon-launcher native-lock .` also writes a lock, but at this pin it resolved `unicode-ident
1.0.27` while the prebuilt game pins `1.0.26`, and `native-build` refuses the mismatch; generating the
lock from the launcher's own cargo home is what worked. The launcher has a **global** build lock
(`A native build or cache cleanup is running`), so a build can wait behind another port's.

`## Upstream defects fixed`: none found in this slice. The ingredient form was a carry mistake in this
port (a 1.21.1 file into a 26.3 pack), fixed here and covered in game.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Slice 3 — the Industrial Chiller (`oritech:cooler_block`), the mod's fluid machine (0.2.5, 2026-11-21)

**Why this family**, from `notes.md`'s own gap list — *Deviations and gaps (slice 1)*, gap **13**,
verbatim: "Not carried: the powered furnace (a multiblock machine that needs its core assembled), the
assembler, atomic forge, foundry, refinery, centrifuge, cooler, the accelerator ring, the reactor, the
augment stations, the jetpack and equipment, the resource-node worldgen and the ores. All later
slices."

Every other machine named there (`assembler`, `centrifuge`, `atomic forge`, `foundry`, `refinery`,
`grinder`, the generators) consumes Oritech dusts, clumps, gems, components or mod fluids that this
port does not carry, so its recipes could never match — dead data, which the campaign forbids shipping.
The **cooler** is the one machine family whose whole process runs on vanilla content: `minecraft:water`
→ 3 `minecraft:ice` and `minecraft:lava` → 2 `minecraft:obsidian`, both of them fluids the engine's
fluid handler knows. It is also the first **fluid** machine, and its core sits at a *different* offset
from the furnace's, so it generalises the multiblock assembly slice 2 built instead of duplicating it.
Class + tier unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the machines
shape (a block entity, a declared container, a declared FE buffer, a declared **fluid tank**, a recipe
family, a multiblock assembly). No renderer, no GUI, no dimension, no accelerator.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13, commit `4069b6d`)

| Value | Upstream | This port |
|---|---|---|
| capacity 50,000 FE | `OritechConfig.processingMachines.coolerData` (`init/OritechConfig.java:360`) | `COOLER_CAPACITY` |
| insert 256 FE/t (`32 * 8`) | same | `COOLER_MAX_INSERT` |
| 32 FE a working tick | same `energyPerTick`; `calculateEnergyUsage` = 32 × efficiency(1) × (1/speed(1)) | `cooler_energy_usage()` |
| 200 ticks a craft | the jar's `data/oritech/recipe/cooler/*.json` `time: 200`; `checkCraftingFinished` = `time * speed` | `cooler_ticks(time)` |
| tank 4 buckets | `CoolerBlockEntity.fluidStorage = SimpleFluidStorage(4 * bucketAmount())` | `COOLER_TANK = 4000` |
| one bucket a craft | `FluidIngredient`'s `amount` defaults to `FluidStack.bucketAmount()` | `FluidInput::amount` |
| core at **(0, 0, -1)** | `CoolerBlockEntity.getCorePositions` | `COOLER_CORE_OFFSET` |
| slots `(0, 0, 0, 1)`, inventory 1 | `getSlotAssignments` / `getInventorySize` | container: one output, no item input |
| output rule `count + result <= 64` | `CoolerBlockEntity.processCraftInstance` | `cooler_output_fits` |
| cold biome: speed ×0.5 **and** efficiency ×0.5 | `getSpeedMultiplier` / `getEfficiencyMultiplier` | `blocked(no-biome-tag-read)` — see deviations |

### What was added

- `src/runtime.rs`: `COOLER_*`, `cooler_energy_usage`, `cooler_ticks`, `FluidInput` + `tank_matches`
  (`recipeInputMatchesTank`), `cooler_output_fits`, `after_draining`, `CoolerRecipe::parse` /
  `CoolerError`, and `Cooler` — which advances through the **same** private `advance` step as the
  pulverizer and the furnace, so three machines cannot drift apart. Ten new unit tests.
- `src/support.rs`: the cooler's container/buffer/**fluid-tank** arms, `Assembly` (the multiblock
  facts both machines now share), `CoolerSaved` with its tank in the game's own `fluids` shape,
  `tick_cooler` (assembly re-check, the tank's recipe, the 64-item rule, the drain-then-grant), the
  cooler recipe cache (no `Ingredient`: a cooler recipe has no item input), `core_offset_for`,
  `/oritech fluid`, `set_energy`'s cooler arm and the readout line. Its own eight tests pin the
  declarations, the saved shape and the exact lines.
- `src/lib.rs`: `CoolerPart`, the fourth block-entity type, `Registrar::block_fluids` for the tank,
  the `oritech:cooler` recipe type + raw serializer, and `/oritech fluid <pos> <amount> <fluid>`.
- Content: `oritech:cooler_block` (blockstate, block and item models, its own texture, 26.3 item
  definition, block declaration, loot, lang `Industrial Chiller`, the machines tab, the pickaxe and
  stone-tool tags) and the jar's two cooler recipes whose fluid and result both exist here.
  `assets/` + `data/` are now **90 files** (`tools/carry_content.py --check` → `90 files, 0 differ`).
- `tools/parse_info.py` learned the chiller's and the fluid reply's shapes; `tools/e2e.sh` gained
  phases P–W; `PLAN-slice3.md` is the slice's plan; `VALIDATION.md` is the ladder.

### Deviations (slice 3)

1. **The cold-biome bonus is not ported** — `blocked(no-biome-tag-read)`. Upstream halves the speed
   *and* the efficiency in a biome of `TagContent.CONVENTIONAL_COLD`, which leaves the usage at 32
   FE/tick and halves the duration (a 200-tick craft becomes 100 ticks for 3,200 FE). The pin's mod
   API has no biome read at all (no `biome` surface item in `sdk.json`'s 749 hooks), so this port
   always runs the warm figures. The semantic difference is stated in `runtime::cooler_energy_usage`.
2. **The tank is saved in the game's `fluids` shape, not upstream's `fluid` tag.** Upstream writes
   `fluidStorage.writeNbt(nbt, "")` (a `FluidStack` codec compound under the key `fluid`); API 54's
   fluid handler reads and writes a **list** under `fluids`, with `Fluid` + `Amount` per entry. The
   port uses the engine's shape, exactly as slice 1 used the API's `energy` int instead of
   `oritech.machine_energy` — otherwise the declared tank would be invisible to the engine and to
   every other mod's pipe.
3. **A fluid tag input can never match** — `blocked(no-fluid-tag-lookup)`. `tank_matches` refuses a
   `#tag` input rather than treating it as "any fluid", because the pin's mod API has no fluid-tag
   query. Only the jar's `snow.json` uses one (`#c:steam`).
4. **`snow.json` is not carried**: its input is `oritech:still_steam`, a fluid this package does not
   declare, so the recipe could never match. Recorded as `blocked(fluid-whitelist: oritech:still_steam)`
   and *measured* in game (phase U: the engine refuses the id, `accepted 0`).
5. **`/oritech fluid` is a harness control, not an upstream command.** Upstream fills the tank from its
   GUI or a pipe; there is no bucket route into a mod block entity at this pin, so the harness needs a
   way in. It goes through the engine's own `horizon:fluids` handler for the block, which means the
   reply is evidence of the *declaration*: a block that declared no tank accepts nothing.
6. **No GUI, no `lit` state, no GeckoLib render, no addons** — the same recorded gaps as slices 1–2.
   The chiller's addon slot at (0, 0, -2) and its `extraChambers` repeat are not ported (0 extra
   chambers without an addon).

### Verification (0.2.5)

Every Rust, package and in-game step ran in a `build-slot.sh` lease (`BUILD_LOCAL=1`,
`CARGO_INCREMENTAL=0`, no `--target-dir`); the launcher build is outside a slot (its own global lock).

| Step | Command | Result |
|---|---|---|
| runtime + glue red | `cargo test --offline`, the ten new bodies `todo!()` | **38 passed, 10 failed** — every failure `panicked at src/runtime.rs:…: not yet implemented` (`slice3-test-red.log`) |
| glue fail-capability (counterfactual) | nine targeted mutations of the declarations/readout, then the tests | **48 passed, 8 failed**, one per new glue test; the file restored byte-identically afterwards (`slice3-glue-red-counterfactual.log`, `tools/slice3-glue-counterfactual.py`) |
| tests (green) | `cargo test --offline` | **56 passed**, 0 failed (`sdk-test.log`) |
| lints + format | `cargo fmt --check` + `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`sdk-clippy.log`) |
| package | `cargo horizon-mod build` twice, the artifact deleted between | **94,227 B**, sha256 `89d0ae6f…2045ef3b`, `cmp` identical, **99 entries**, no packed `Cargo.lock` (`sdk-build.log`) |
| registry check | `cargo horizon-mod check oritech.hmod` | `oritech 0.2.5 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)`, exit 0 (`sdk-check.log`) |
| fits the pin | `cargo horizon-mod fits oritech.hmod --build 0a875da` | `0a875da  made for`, exit 0 (`sdk-fits.log`) |
| fits **another** build | `… --build 0b14f8a` | `0b14f8a  fits`, exit 0 (the previous pin, so the check is not a tautology) |
| package gate | `python3 ports/tools/verify-sdk-package.py oritech` | **1/1** |
| content carry | `python3 tools/carry_content.py --check` | `90 files, 0 differ` (`slice3-carry-check.log`) |
| e2e | `launcher-game.sh build oritech` (manifest 0.2.5 ⇒ a real recompile), then `build-slot.sh run --step e2e` | **PASS** + `EXIT:0` (`e2e-slice3.log`) |
| e2e differential | `CONTROL=1` (the package-less build first) | **PASS** + `EXIT:0`; without this package the generator item is absent and the generator, furnace, core and **chiller** ids stay `minecraft:air` (`e2e-slice3-differential.log`) |
| e2e whole scenario on the package-less build | `GAME=$CONTROL_GAME` | **EXIT:1** — `the generator did not place` (`e2e-slice3-control.log`) |
| fail-capability, slice 1 | `SELFTEST=1` | **EXIT:1** — `89 ticks spent 2848 FE, expected 2880` (`e2e-slice3-selftest.log`) |
| fail-capability, chiller | `SELFTEST_COOLER=1` | **EXIT:1** — `148 ticks needed exactly 4736 FE, so the buffer should hold 32, not 0` (`e2e-slice3-selftest-cooler.log`) |
| log checker | `check-e2e-logs.py oritech-e2e --strict` | 12 logs, 12 ok, 0 bad |

The chiller leg is fail-capable four ways: the no-core phase (water and 5,000 FE, nothing happens), the
ten-tick arithmetic (320 FE must advance exactly ten ticks), the exact-FE completion (144 ticks must
cost exactly 4,608 FE and leave 0; a slower machine starves and makes nothing, a faster one leaves FE
behind), and `SELFTEST_COOLER=1`, which flips the last one and exits 1. Phase U adds two more: the
furnace has no tank (per-block declaration) and a fluid the pack does not have is refused.

### In-game transcript (quoted from `e2e-slice3.log`)

```
  info(12,100,0): Industrial Chiller at [12, 100, 0]: 0/50000 FE, assembled no core empty quality 0, progress 0 recipe none, tank empty 0/4000 mB, out empty, t=3359
  fluid(12,100,0): oritech:cooler_block at [12, 100, 0]: tank minecraft:water 1000/4000 mB (asked 1000, accepted 1000)
  info(12,100,0): Industrial Chiller at [12, 100, 0]: 5000/50000 FE, assembled no core empty quality 0, progress 0 recipe none, tank minecraft:water 1000/4000 mB, out empty, t=3458
  unassembled, with water and 5,000 FE: still progress 0, 5000 FE, tank minecraft:water 1000, no ice
  core click: {"ok":true,"block":"oritech:cooler_block"}
  block(12,100,-1) = oritech:machine_core_3 (the chiller's core is north, not above)
  info(12,100,0): Industrial Chiller at [12, 100, 0]: 3848/50000 FE, assembled yes core oritech:machine_core_3 quality 3, progress 36 recipe oritech:cooler/ice, tank minecraft:water 1000/4000 mB, out empty, t=3570
  info(12,100,0): Industrial Chiller at [12, 100, 0]: 0/50000 FE, assembled yes core oritech:machine_core_3 quality 3, progress 46 recipe oritech:cooler/ice, tank minecraft:water 1000/4000 mB, out empty, t=3591
  320 FE advanced the craft exactly 10 ticks (46 -> 56 of 200), tank still 1000 mB
  info(12,100,0): Industrial Chiller at [12, 100, 0]: 0/50000 FE, assembled yes core oritech:machine_core_3 quality 3, progress 0 recipe none, tank empty 0/4000 mB, out minecraft:ice x3, t=3869
  from progress 56: 144 ticks spent exactly 4608 FE, buffer 0, out minecraft:ice x3, tank empty
  fluid(16,100,0): oritech:cooler_block at [16, 100, 0]: tank minecraft:lava 1000/4000 mB (asked 1000, accepted 1000)
  info(16,100,0): Industrial Chiller at [16, 100, 0]: 5952/50000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 14 recipe oritech:cooler/obsidian, tank minecraft:lava 1000/4000 mB, out empty, t=3991
  info(16,100,0): Industrial Chiller at [16, 100, 0]: 0/50000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe none, tank empty 0/4000 mB, out minecraft:obsidian x2, t=4246
  lava -> minecraft:obsidian x2 for exactly 6400 FE, tank empty
  the furnace has no tank: /oritech fluid answered '[8, 100, 0] has no Oritech fluid tank.'
  fluid(12,100,0): oritech:cooler_block at [12, 100, 0]: tank empty 0/4000 mB (asked 1000, accepted 0)
  oritech:still_steam: accepted 0 of 1000 mB, tank empty (the jar's snow recipe is recorded as a gap)
  every carried loot table rolled its block into the inventory
  an unknown loot table gave nothing (inventory entries 36 -> 36)
PASS: … an industrial chiller with no core froze nothing even with a bucket of water and 5,000 FE, its core assembled it one block to the north, a bucket of water entered the tank through the block's own declared fluid handler, 320 FE advanced the freeze exactly ten ticks, water became exactly 3 ice for exactly 6,400 FE with the tank emptied, lava became exactly 2 obsidian, a mod fluid was refused, only the chiller had a tank, and every carried loot table rolled its own block
EXIT:0
```

The craft's arithmetic: the first read lands 56 ticks into the operation, so the rest is
`200 - 56 = 144` ticks and `144 × 32 = 4,608` FE — the whole craft is `200 × 32 = 6,400` FE, the jar's
`time: 200` at its own 32 FE a tick. The lava craft starts from progress 0 and runs the full 200 ticks
for exactly 6,400 FE.

### The fluid path that worked, and the one that does not exist

- **`Host::fluid_insert` is not in the mod API at this pin.** The game has `native_fluid_insert`
  (`game/machines/native_fluids.rs`), but the SDK's `Host` has no such method; what a mod can reach is
  the **capability**: `level.capability(&mut *host, &FLUIDS, pos, Some(face))` →
  `ResourceHandler<FluidResource>` → `insert_any`, which is exactly what `rangedpumps` drains through
  and what this port fills through. The engine builds that handler from
  `Registrar::block_fluids` — so the `accepted 1000` in phase P is the declaration working end to end.
- **`fluid_insert` refuses every fluid but `minecraft:water`/`minecraft:lava`** (HANDOVER §9f), and
  this port needs neither more nor less: its two recipes take exactly those two.
- **A `word` command argument stops at `:`** (`horizon-command`'s `is_allowed_in_unquoted` allows only
  alphanumerics and `_ - . +`), so `/oritech fluid` takes its fluid as a greedy `text` **last**:
  `<pos:block_pos> <amount:integer> <fluid:text>`. A `word` variant fails the parse with
  *"Expected whitespace to end one argument"* — measured, and the first e2e run died on it.

### Parity coverage (the mod's families, slices 1–3)

The machine-checked form (`python3 ports/tools/check-coverage.py oritech`): one row per selector, the
specific ones above the wildcard, so a carried-and-tested entry outranks the family it belongs to.

| Family | Status | Evidence / reason |
|---|---|---|
| `oritech:basic_generator_block` | tested | A (no fuel, no FE), C (coal click, 32 FE a tick), F (stone refused), F2 (spectator), G (relaunch) |
| `oritech:pulverizer_block` | tested | B (no power, keeps its bone), D (100 ticks, 3,200 FE), E (the adjacent generator drives it), N (tag recipe) |
| `oritech:powered_furnace_block` | tested | H (no core), H2 (unassembled), I (core + assembly), J (100 ticks, 3,200 FE), L (core broken, progress kept) |
| `oritech:cooler_block` | tested | P (no core), Q (core north), R (10 ticks), S (3 ice, exactly 6,400 FE, tank emptied), T (lava), V (item given) |
| `oritech:lava_generator_block` | tested | X (place, 100 mB through the declared tank, core above, assembled), Y (120 ticks, exactly 7,680 FE at 64 a tick, tank emptied at load), Y2 (the ten-target push hands it all to a pulverizer), Y3 (that pulverizer spends it), Y4 (unassembled, 5,000 FE stay; re-assembled, they move), Z (empty tank, 0 FE for 200 ticks), Z2 (a tank of water, 0 FE), V (item given) |
| `oritech:machine_core_1` | tested | M places and reads it back; Q assembles the chiller with core 3 |
| `oritech:machine_core_2` | tested | M; I assembles the furnace with core 2; T assembles the second chiller |
| `oritech:machine_core_3` | tested | M; Q assembles the chiller with core 3 |
| `oritech:machine_core_4` | tested | M; L reassembles the furnace with core 4 |
| `oritech:machine_core_5` | tested | M |
| `oritech:machine_core_6` | tested | M |
| `oritech:machine_core_7` | tested | M |
| `oritech:blocks/basic_generator_block` | tested | W: the carried loot table rolls the generator into the inventory |
| `oritech:blocks/pulverizer_block` | tested | W |
| `oritech:blocks/powered_furnace_block` | tested | W |
| `oritech:blocks/cooler_block` | tested | W |
| `oritech:blocks/lava_generator_block` | tested | X places it; W rolls its carried loot table into the inventory |
| `oritech:blocks/machine_core_1` | tested | W |
| `oritech:blocks/machine_core_2` | tested | W |
| `oritech:blocks/machine_core_3` | tested | W |
| `oritech:blocks/machine_core_4` | tested | W |
| `oritech:blocks/machine_core_5` | tested | W |
| `oritech:blocks/machine_core_6` | tested | W |
| `oritech:blocks/machine_core_7` | tested | W |
| `multiblock` | tested | furnace I/L (core above), chiller Q (core north) |
| `block_entity` | tested | every machine read through `/oritech info` after a relaunch (G) and across a core break (L); the chiller's and the lava generator's saved shapes are unit-tested (`the_*_s_state_reads_back_from_the_compound_it_wrote`) rather than relaunched in the leg |
| `oritech:pulverizer/bone` | tested | D (100 ticks, 3,200 FE) and O |
| `oritech:pulverizer/blaze` | tested | O: crafted, output id and count asserted, input consumed |
| `oritech:pulverizer/dripstone` | tested | O |
| `oritech:pulverizer/glowstoneore` | tested | O |
| `oritech:pulverizer/coalore` | tested | N (tag form) and O |
| `oritech:pulverizer/diamondore` | tested | O |
| `oritech:pulverizer/lapisore` | tested | O |
| `oritech:cooler/ice` | tested | R (10 ticks) and S (3 ice, exactly 6,400 FE, tank emptied) |
| `oritech:cooler/obsidian` | tested | T (2 obsidian, exactly 6,400 FE) |
| `oritech:cooler/snow` | tested | U2 (0.2.20): 1000 mB `oritech:still_steam` declared and accepted, 3 snow blocks in 200 ticks for exactly 6,400 FE; water against the snow recipe stays progress 0 |
| `oritech:lavagen/lava` | tested | X (100 mB through the tank), Y (a 120-tick burn: exactly 7,680 FE at 64 a tick, the tank emptied at load) |
| `oritech:lavagen/sheolfire` | tested | Y1 (0.2.20): 100 mB `oritech:still_sheol_fire` declared and accepted, 800-tick burn for exactly 51,200 FE, tank drained at load |
| `oritech:assembler_block` | tested | AO (no core, full grid, nothing), AP (three cores, 48 ticks, 6,144 FE, `oritech:motor x2`), AQ (exactly 6,144 spent), AR (one coil short: nothing, no FE), AS (a stack of two steel pays one), AT; W its loot table; AM its own craft |
| `oritech:adamant_ingot` | tested | AM: 2 nickel + 2 diamonds → 1, ingredients consumed |
| `oritech:assembler/motor` | tested | AP (48 ticks, exactly 6,144 FE, two motors, four slots emptied); AM its crafting recipe |
| `oritech:assembler/magnet` | tested | AT (48 ticks, exactly 6,144 FE, six coils) |
| `oritech:assembler/blazerod` | tested | AT (96 ticks, exactly 12,288 FE, one blaze rod) |
| `oritech:assembler/fireball` | tested | AT (96 ticks, exactly 12,288 FE, four fire charges) |
| `oritech:assembler/shroomlight` | tested | AT (96 ticks, exactly 12,288 FE, one shroomlight) |
| `oritech:crafting/assembleralt` | tested | AM: the assembler block crafts in a real table |
| `oritech:crafting/alloy/adamant` | tested | AM |
| `oritech:foundry_block` | tested | FA (no core: iron + coal dust + 5,000 FE, nothing), FB (a core in the hand fills each of the three positions; the empty-hand click assembles with their average quality 2 — and the FA pair then completed for exactly 3,328 FE, 5,000 → 1,672), FC (two iron ingots: no alloy, no FE spent), FD (coal dust + iron, in the slots opposite the file's order: 26 ticks, exactly 3,328 FE, `oritech:steel_ingot x1`, both inputs emptied), FE (three more alloys); W its loot table; AM its own craft |
| `oritech:blocks/foundry_block` | tested | W: the carried loot table rolls the block into the inventory |
| `oritech:foundry/alloy/steel` | tested | FD: recipe id asserted mid-craft, exactly one steel ingot in exactly 26 ticks for exactly 3,328 FE |
| `oritech:foundry/alloy/adamant` | tested | FE: diamond + nickel → one adamant ingot in exactly 80 ticks for exactly 10,240 FE |
| `oritech:foundry/alloy/electrum` | tested | FE: gold + redstone → one electrum ingot in exactly 80 ticks for exactly 10,240 FE |
| `oritech:foundry/alloy/netherite` | tested | FE: gold + netherite scrap → one netherite ingot in exactly 80 ticks for exactly 10,240 FE |
| `recipe:oritech:foundry` | not ported | the other 25 of the jar's 29: 17 `compat/*` name another mod, 5 `alloy/gem/*` need the mod's ore gems, and `biosteel`/`duratium`/`energite` need `raw_biopolymer`/`platinum`/`fluxite` — one reason per family in *Slice 10* → *The recipe sweep*; the four that resolve are the rows above |
| `recipe:oritech:refinery` | blocked(fluid-whitelist: #c:naphtha) | all 22 files measured, none resolves: 4 are tag inputs the pin cannot match (`#c:naphtha`, `#c:oil`, `#c:biofuel` — no fluid-tag query, and no mod here declares them) and 18 take or make the mod's own `oritech:still_*` fluids, which this package cannot declare. *Slice 10* → *What decided it* has the per-family table |
| `recipe:oritech:assembler` | not ported | the other 52 of the jar's 57: plastic plates (13), `compat/geore` (29), an unported result family (7), `#c:fuels/bio` (2) and `#c:leathers` (1) — one reason each in *Slice 8* → *The recipe set*; the five that resolve are the rows above |
| `recipe:oritech:pulverizer` | not ported | the other 117 need Oritech dusts/clumps/gems this port does not carry (gap 6) |
| `recipe:oritech:cooler` | not ported | `compat/pneumaticcraft/plastic` needs PneumaticCraft (gap 4); `snow` is carried and tested above (0.2.20) |
| `recipe:oritech:lava_generator` | not ported | `sheolfire` and `lava` are both carried and tested (0.2.20); no other lavagen files exist in the jar |
| `recipe:*` | not ported | grinder, atomic forge's other 18 files, bio/fuel generators, reactor, particle, laser, deep drill, `minecraft:` smelting/blasting and every `compat/` family: each needs item, fluid or block chains this port does not carry. `oritech:atomicforge/wafer` is `tested` in *Slice 12* |
| `tag:block` | not ported | 14 block tags (`frame_support`, `laser_accelerated`, …) belong to families outside this slice |
| `tag:item` | not ported | 21 item tags (`biomatter`, `feeder_blacklist`, …) — same |
| `tag:entity_type` | not ported | `spawner_blacklist` — the spawner family is not ported |
| `worldgen:*` | not ported | oil springs, the four ores and their placed features: worldgen is the campaign's last tier and the pin's mod worldgen is inert (HANDOVER §9d item 19) |
| `data:*` | not ported | the NeoForge biome modifiers belong to the worldgen families above |
| `command` | tested | `/oritech info` (every phase, the foundry's FA–FE included), `/oritech energy` (D, H, R, S, T, FA–FE), `/oritech fluid` (P, T, U) and `/oritech slot` (CF–CI; its `slot N = <item> x<count>` reply is parsed and asserted) |
| `*` | not ported | everything else in the jar — the GUI, the screens, GeckoLib models, the special addon kinds (the control unit's four comparator modes, fluid, inventory proxy, acceptor, extender, combi, quarry, hunter, yield, silk touch, steam boiler, crop filter), the pipes and energy network, the remaining multiblocks (refinery, the accelerator ring, the reactor), the augment stations, the jetpack/equipment, the resource-node worldgen and the ores. Named one by one in the gap lists above. The six default addon blocks are `tested` below (slice 5), the Control Unit Addon's input gate in slice 6, and `oritech:atomic_forge_block` and `oritech:silicon_wafer` in *Slice 12* |

`## Upstream defects fixed` (slice 3): none found. The `word`-argument limit is a pin property, not a
mod defect, and the snow recipe is a coverable gap rather than a broken behaviour.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Slice 4 — the Lava Generator (`oritech:lava_generator_block`), the fluid-burning generator (0.2.6, 2026-11-21)

**Why this family**, from `notes.md`'s own gap list — *Deviations and gaps (slice 1)*, gap **13**,
verbatim: "Not carried: the powered furnace (a multiblock machine that needs its core assembled), the
assembler, atomic forge, foundry, refinery, centrifuge, cooler, the accelerator ring, the reactor, the
augment stations, the jetpack and equipment, the resource-node worldgen and the ores. All later
slices." The slice-3 report's `## Next slice` named the lava generator, and it is the next machine whose
whole process runs on vanilla content: the jar's `data/oritech/recipe/lavagen/lava.json` burns **100 mB
of `minecraft:lava`** for **120 ticks**, and its only other recipe (`sheolfire.json`) takes
`oritech:still_sheol_fire`, which this package does not declare — the same measured gap as the chiller's
`snow.json`, recorded rather than shipped as dead data.

It is also the first machine that **makes** FE from a fluid rather than spending it, so it reuses
slice 1's generator tick (`progress` = burning ticks left, `canFitEnergy` gate) and slice 3's declared
tank, `tank_matches` and `/oritech fluid`, and it generalises the multiblock assembly slice 2 built with
the furnace's `(0, 1, 0)` core offset. Class + tier unchanged: class `content`, tier `deep`
(`ports/ledger.csv`), delivered in the machines shape (a block entity, a declared FE buffer, a declared
fluid tank, one recipe family, a multiblock assembly, the ten-target energy push). No renderer, no GUI,
no dimension, no accelerator.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13, commit `4069b6d`)

| Value | Upstream | This port |
|---|---|---|
| capacity 100,000 FE | `OritechConfig.generators.lavaGeneratorData` (`init/OritechConfig.java:385`) | `LAVA_CAPACITY` |
| insert 0 / extract 512 FE (`64 * 8`) | same `BasicMachineConfig(…, 100_000, 0, 64 * 8, 64)` | `battery(LAVA)` |
| 64 FE a burning tick | same `energyPerTick`; `calculateEnergyUsage` = `energyPerTick / speed(1)` | `lava_energy_usage()` |
| 120 ticks a burn | `data/oritech/recipe/lavagen/lava.json` `time: 120`; `progress = recipeTime` | `lavagen_ticks(time)` |
| 100 mB a burn | the same file's `fluidInput.amount` | `FluidInput::amount` |
| tank 4 buckets | `FluidMultiblockGeneratorBlockEntity.fluidStorage = new SimpleFluidStorage(4 * bucketAmount())` | `LAVA_TANK = 4000` |
| core at **(0, 1, 0)** | `LavaGeneratorEntity.getCorePositions` | `LAVA_CORE_OFFSET` (the furnace's, not the chiller's) |
| 10 output targets | `LavaGeneratorEntity.getOutputTargets` | `LAVA_OUTPUT_TARGETS` / `lava_output_targets()` |
| slots `(0, 1, 1, 1)`, inventory 2 (bucket in, empty out) | `getSlotAssignments` / `getInventorySize` | **not declared** — the bucket path is the engine's `fluid_util` interaction (deviation 1) |
| the tank refuses water at insert | the `fluidStorage.insert` override | `blocked(no-tank-filter)` — the declaration has no fluid filter (deviation 2) |
| the burn loads its recipe only with room | `UpgradableGeneratorBlockEntity.serverTick`'s `progress == 0 && canFitEnergy()` | `LavaGenerator::wants_recipe` |

### What was added

- `src/runtime.rs`: `LAVA_*`, `EnergyTarget`, `lava_energy_usage`, `lavagen_ticks`, `LavaGenerator`
  (energy / progress / max_burn / recipe, `room`, `can_fit`, `wants_recipe`, `load_recipe`, `tick`),
  `LavaGenRecipe::parse` / `LavaGenError`, `LAVA_OUTPUT_TARGETS` / `lava_output_targets`, and one
  shared `parse_fluid_input` (the cooler's parser now calls it too, so the two files cannot drift).
  Ten new tests.
- `src/support.rs`: `LAVA`/`LAVA_TYPE`/`LAVA_RECIPE`, the `battery` and tank arms, `tank_capacity`,
  `LavaSaved` + `lava_state`/`store_lava`, `tick_lava_generator` (assembly gate, the tank's recipe,
  drain-then-burn, and `outputEnergy` behind the gate), the `oritech:lava_generator` cache, `push_plan` (the basic generator's 6 faces and
  the lava generator's 10 targets, **the capability is now the filter** instead of a pulverizer-only
  block check), `direction`, the bucket right click through `fluid_util::interact_with_fluid_handler`,
  the `set_energy`/`set_fluid`/`info_line` arms, and the `lava_line` readout. `tank_state`,
  `store_tank` and `tank_text` take the block's capacity now, so the chiller and the lava generator
  share one shape. Seven new tests.
- `src/lib.rs`: `LavaPart`, the fifth block-entity type, the `oritech:lava_generator` recipe type and
  its raw serializer.
- Content: `oritech:lava_generator_block` (blockstate, block and item models, its own texture, 26.3
  item definition, block declaration, loot, lang `Lava Generator`, the machines tab, the pickaxe and
  stone-tool tags) and the jar's `lavagen/lava.json`. `assets/` + `data/` are now **98 files**
  (`tools/carry_content.py --check` → `98 files, 0 differ`).
- `tools/parse_info.py` learned the lava generator's line; `tools/e2e.sh` gained phases X, Y, Y1, Y2,
  Y3, Y4, Z, Z2; `tools/slice4-glue-counterfactual.py` is the glue's fail-capability; `PLAN-slice4.md` is
  the slice's plan; `VALIDATION.md` is the ladder.

### The command surface

`/oritech info` now answers the lava generator, and `/oritech energy`/`/oritech fluid` reach its
100,000 FE buffer and its 4,000 mB tank (the tank's capacity is read from the block, so the chiller's
line still says `…/4000 mB`):

```
Lava Generator at [0, 100, 6]: 2816/100000 FE, assembled yes core oritech:machine_core_2 quality 2, burning 76/120 ticks recipe oritech:lavagen/lava, tank empty 0/4000 mB, t=4355
oritech:lava_generator_block at [0, 100, 6]: tank minecraft:lava 100/4000 mB (asked 100, accepted 100)
```

### Deviations (slice 4)

1. **The two bucket slots are not declared.** Upstream drains slot 0 into the tank on the server tick
   and moves the empty container to slot 1. This port has no GUI and no item automation, so an inert
   input slot would be dead data; the player's path is the engine's own
   `fluid_util::interact_with_fluid_handler` on the right click (a held lava bucket fills the tank and
   is replaced by the bucket), which is the same action for the player. Nothing depends on the slots.
2. **The tank's water refusal cannot be expressed** — `blocked(no-tank-filter)`. `ModFluidTanks`
   declares capacity, faces and which tanks fill/drain, with no fluid filter, so water can enter the
   tank; it then matches no lava recipe and the machine makes 0 FE, which is exactly what phase Z2
   asserts. Upstream returns 0 from `insert` for water instead.
3. **`sheolfire.json` is not carried** — `blocked(fluid-whitelist: oritech:still_sheol_fire)`. The
   fluid is the mod's own and this package does not declare it, so the recipe could never match; phase
   Y1 measures the engine refusing the id (`accepted 0`), as slice 3 did for `snow.json`.
4. **The energy push is capability-driven.** Slice 1 pushed the basic generator's FE only into a block
   whose id is `oritech:pulverizer_block`; upstream's `outputEnergy` builds a cache on each target and
   moves into whatever `ENERGY` handler answers. `push_plan` now names only the targets and the
   generator's own extraction rate, and the capability lookup is the filter, so the basic generator
   also charges a furnace or a chiller beside it. The lava generator walks its own ten upstream
   targets (including the `(0, 2, 0)` and the four `+1` positions), which is why its FE reaches a
   consumer the basic generator would not.
5. **No GUI, no `lit` state, no GeckoLib render, no addons, no redstone** — the same recorded gaps as
   slices 1–3. The lava generator's two addon slots at (1, 0, 0) and (1, 1, 0) are not ported (no
   addon system).

### Verification (0.2.6)

Every Rust, package and in-game step ran in a `build-slot.sh` lease (`BUILD_LOCAL=1`,
`CARGO_INCREMENTAL=0`, no `--target-dir`); the launcher build is outside a slot (its own global lock).

| Step | Command | Result |
|---|---|---|
| runtime red | `cargo test --offline`, the new bodies `todo!()` | **57 passed, 9 failed** — every failure `panicked at src/runtime.rs:…: not yet implemented` (`slice4-test-red.log`; the tenth new test, `the_tank_must_hold_a_lava_recipes_own_fluid_and_amount`, pins the shared `tank_matches` and passed at once — reported as such) |
| glue red | same, the new declarations/readout/saved-state bodies `todo!()` | **68 passed, 5 failed** (`slice4-glue-red.log`) |
| glue fail-capability (counterfactual) | six targeted mutations of the declarations/saved state/push/readout, then the tests | **68 passed, 5 failed**, one per new glue test; the file restored byte-identically afterwards (`slice4-glue-red-counterfactual.log`, `tools/slice4-glue-counterfactual.py`) |
| tests (green) | `cargo test --offline` | **73 passed**, 0 failed (`sdk-test.log`) |
| lints + format | `cargo fmt --check` + `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`sdk-clippy.log`) |
| package | `cargo horizon-mod build` twice, `Cargo.lock` removed before each and the artifact deleted between | **105,595 B**, sha256 `a42999768aba2e3083422a006c28da3154b93256bc98d6fd691cf1c607f06cac`, `cmp` identical, **107 entries**, no packed `Cargo.lock` (`sdk-build.log`, `sdk-build-second.log`, `sdk-sha256.txt`) |
| registry check | `cargo horizon-mod check oritech.hmod` | `oritech 0.2.6 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)` / `105595 bytes … unsigned`, exit 0 (`sdk-check.log`) |
| fits the pin | `cargo horizon-mod fits oritech.hmod --build 0a875da` | `0a875da  made for`, exit 0 (`sdk-fits.log`, on the delivered file, sha `a4299976…`) |
| fits **another** build | `… --build 0b14f8a` | `0b14f8a  fits`, exit 0 (the previous pin, so the check is not a tautology) |
| package gate | `python3 ports/tools/verify-sdk-package.py oritech` | **1/1** |
| content carry | `python3 tools/carry_content.py --check` | `98 files, 0 differ` |
| launcher build | `ports/tools/launcher-game.sh build oritech` (manifest 0.2.6 ⇒ a real recompile) | `Compiling the mods against the prebuilt game`; `strings liboritech.so` shows `Lava Generator at `, `oritech:lava_generator` and the bucket refusal |
| e2e | `build-slot.sh run --step e2e -- bash ports/oritech/tools/e2e.sh` | **PASS** + `EXIT:0` (`e2e-slice4.log`) |
| e2e differential | `CONTROL=1` (the package-less build first) | **PASS** + `EXIT:0`; without this package the generator item is absent and the generator, furnace, core, chiller and **lava generator** ids all stay `minecraft:air` (`e2e-slice4-differential.log`) |
| e2e whole scenario on the package-less build | `GAME=$CONTROL_GAME` | **EXIT:1** — `the generator did not place` (`e2e-slice4-control.log`) |
| fail-capability, slice 1 | `SELFTEST=1` | **EXIT:1** — `89 ticks spent 2848 FE, expected 2880` (`e2e-slice4-selftest.log`) |
| fail-capability, lava generator | `SELFTEST_LAVA=1` | **EXIT:1** — `a 120-tick lava burn makes exactly 7680 FE, so the buffer should hold 7744, not 7680` (`e2e-slice4-selftest-lava.log`) |
| log checker | `check-e2e-logs.py oritech-e2e --strict` | 17 logs, 17 ok, 0 bad |
| coverage | `check-coverage.py oritech` | exit 0, `missing_families=0 missing=0` |
| skills | `check-skills.py --notes ports/oritech` | PASS |

The lava leg is fail-capable six ways: the **no-core** phase (100 mB of lava and no assembly does
nothing), the **per-tick rate** (the buffer must be exactly 64 × the ticks burned), the **exact burn**
(120 ticks must leave exactly 7,680 FE; a slower machine leaves less, a faster one more), the
**empty-tank** control (0 FE for 200 ticks) and the **wrong-fluid** control (a tank of water makes 0 FE),
plus `SELFTEST_LAVA=1`, which flips the exact-FE figure and exits 1, and **Y4** is a
within-scenario differential for the output gate. Y2/Y3 add a conservation
assertion the machine cannot fake: the generator ends at 0 FE and the adjacent pulverizer holds exactly
7,680, then spends exactly 3,200 of it on a bone.

### In-game transcript (quoted from `e2e-slice4.log`)

```
  info(0,100,6): Lava Generator at [0, 100, 6]: 0/100000 FE, assembled no core empty quality 0, burning 0/0 ticks recipe none, tank empty 0/4000 mB, t=4301
  fluid(0,100,6): oritech:lava_generator_block at [0, 100, 6]: tank minecraft:lava 100/4000 mB (asked 100, accepted 100)
  unassembled, with 100 mB of lava: still 0 FE, burn 0, tank minecraft:lava 100
  core click: {"ok":true,"block":"oritech:lava_generator_block"}
  block(0,101,6) = oritech:machine_core_2
  info(0,100,6): Lava Generator at [0, 100, 6]: 2240/100000 FE, assembled yes core oritech:machine_core_2 quality 2, burning 85/120 ticks recipe oritech:lavagen/lava, tank empty 0/4000 mB, t=4470
  info(0,100,6): Lava Generator at [0, 100, 6]: 2816/100000 FE, assembled yes core oritech:machine_core_2 quality 2, burning 76/120 ticks recipe oritech:lavagen/lava, tank empty 0/4000 mB, t=4479
  burning 76/120: 44 ticks made exactly 2816 FE, tank emptied at load
  info(0,100,6): Lava Generator at [0, 100, 6]: 7680/100000 FE, assembled yes core oritech:machine_core_2 quality 2, burning 0/120 ticks recipe none, tank empty 0/4000 mB, t=4639
  one lava burn: exactly 7680 FE in the buffer, tank empty, no recipe left
  fluid(0,100,6): oritech:lava_generator_block at [0, 100, 6]: tank empty 0/4000 mB (asked 1000, accepted 0)
  oritech:still_sheol_fire: accepted 0 of 1000 mB, tank empty (the jar's sheolfire recipe is recorded as a gap)
  info(0,100,7): Pulverizer at [0, 100, 7]: 7680/25000 FE, progress 0 recipe none, input empty, out0 empty, out1 empty, t=4727
  the lava generator pushed its 7680 FE one block south into the pulverizer
  info(0,100,7): Pulverizer at [0, 100, 7]: 4480/25000 FE, progress 0 recipe none, input empty, out0 minecraft:bone_meal x6, out1 empty, t=4948
  the consumer turned the lava generator's FE into minecraft:bone_meal x6: 7680 -> 4480 FE
  info(0,100,6): Lava Generator at [0, 100, 6]: 5000/100000 FE, assembled no core empty quality 0, burning 0/120 ticks recipe none, tank empty 0/4000 mB, t=5013
  info(0,100,7): Pulverizer at [0, 100, 7]: 4480/25000 FE, progress 0 recipe none, input empty, out0 minecraft:bone_meal x6, out1 empty, t=5021
  unassembled with 5,000 FE: the buffer kept all of it and the pulverizer stayed at 4480
  info(0,100,6): Lava Generator at [0, 100, 6]: 0/100000 FE, assembled yes core oritech:machine_core_2 quality 2, burning 0/120 ticks recipe none, tank empty 0/4000 mB, t=5127
  info(0,100,7): Pulverizer at [0, 100, 7]: 9480/25000 FE, progress 0 recipe none, input empty, out0 minecraft:bone_meal x6, out1 empty, t=5140
  reassembled: the 5,000 FE left the generator, the pulverizer rose 4480 -> 9480
  info(4,100,6): Lava Generator at [4, 100, 6]: 0/100000 FE, assembled yes core oritech:machine_core_2 quality 2, burning 0/0 ticks recipe none, tank empty 0/4000 mB, t=5209
  assembled with an empty tank: 0 FE after 200 ticks, burn 0, tank empty
  fluid(4,100,6): oritech:lava_generator_block at [4, 100, 6]: tank minecraft:water 1000/4000 mB (asked 1000, accepted 1000)
  info(4,100,6): Lava Generator at [4, 100, 6]: 0/100000 FE, assembled yes core oritech:machine_core_2 quality 2, burning 0/0 ticks recipe none, tank minecraft:water 1000/4000 mB, t=5432
  a tank of water: 0 FE after 200 ticks, still minecraft:water 1000, no recipe
```

The burn's arithmetic: 120 ticks × 64 FE = **7,680 FE**, the jar's `time: 120` at its own
`energyPerTick: 64`; the mid-read lands 44 ticks in and sees exactly `44 × 64 = 2,816`. The tank's
100 mB leaves at load time (`consumeFluidRecipeInput`), so the tank reads empty from the first tick
while the burn still has ticks left — upstream's own order.

`## Upstream defects fixed` (slice 4): none found. The water-refusal and the bucket slots are
recorded deviations (the pin cannot express the filter, and the port has no GUI), not defects; the
`sheolfire` recipe is a coverable gap, not a broken behaviour.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices



## Slice 5 — the machine addon system, the six default addon blocks (0.2.7, 2026-11-21)

**Why this family**, from `notes.md`'s own gap list — *Deviations and gaps (slice 1)*, gap **9**,
verbatim: "Redstone control and addons do nothing. The basic generator has no addon slots upstream; the
pulverizer's one addon slot, the addon items, the speed and efficiency multipliers and the burst ticks
are all fixed at 1 here (`BaseAddonData.DEFAULT_ADDON_DATA`)." The slice-4 report's `## Next slice`
named it. It is the **shared system** every delivered machine binds to, not one more machine: the six
default addon blocks, the machine's own `getAddonSlots` scan, and the speed/efficiency/burst/chamber
effects that change the tick every machine already has.

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (a real machine tick, a per-machine saved counter, six blocks with
their models and textures). No renderer, no GUI, no dimension, no energy network.

### The TDD question the brief asked: additive or multiplicative?

`OritechConfig.additiveAddons` is a **server config whose shipped default is `true`**
(`init/OritechConfig.java:24-27`, `.define("additiveAddons", true)`). In additive mode
`MachineAddonController.gatherAddonStats` (lines 215-265) accumulates `speed += 1 - settings.speed`
and `efficiency += 1 - settings.efficiency`, then converts back: `speed = 1/acc`, `efficiency = 1/acc`,
or `1 + |acc - 1|` when the efficiency accumulator was below 1. So the jar's shipped numbers for one
addon of each kind are **not** its raw settings:

| Addon block (`BlockContent`) | Settings (`OritechStartupConfig` default) | Additive speed | Additive efficiency |
|---|---|---|---|
| `machine_speed_addon` | speed 0.5, efficiency 1.2 | 1 / 1.5 = **2/3** | **1.2** |
| `machine_efficiency_addon` | efficiency 0.8 | 1 | 1 / 1.2 = **0.8333** |
| `machine_ultimate_addon` | speed 0.25, efficiency 1.1 | 1 / 1.75 = **0.5714** | **1.1** |
| `machine_processing_addon` | efficiency 1.5 | 1 | **1.5**, +1 chamber |
| `machine_capacitor_addon` | — | 1 | 1, +2,000,000 FE, +2,000 insert |
| `machine_burst_addon` | — | ×8 / ×1.2 | (cancels) |

The brief's proposed assertion (a bone in 50 ticks for 3,850 FE) is the **multiplicative-mode** figure
(speed 0.5, `32 × 1.2 / 0.5 = 76.8`). The jar's default is additive, so this slice implements additive
and asserts its figures: a bone in **67 ticks** (100 × 2/3) at `ceil(32 × 1.2 × 3/2) = 58` FE a tick =
**3,886 FE**. The multiplicative branch is implemented too (`AddonMode::Multiplicative`, selected by the
same config upstream) and unit-tested (`two_speed_addons_stack_additively_and_the_other_mode_multiplies`),
so a future config read can switch without rewriting a rule.

### The jar's numbers carried into this port

| Value | Upstream | This port |
|---|---|---|
| speed addon | `withSpeedMultiplier(speedAddonSpeed = 0.5).withEfficiencyMultiplier(speedAddonEfficiency = 1.2)` | `addon_settings(SPEED_ADDON)` |
| efficiency addon | `withEfficiencyMultiplier(efficiencyAddonEfficiency = 0.8)` | `EFFICIENCY_ADDON` |
| Synergy Matrix | `withSpeedMultiplier(ultimateAddonSpeed = 0.25).withEfficiencyMultiplier(ultimateAddonEfficiency = 1.1)` | `ULTIMATE_ADDON` |
| Auxiliary Processing Chamber | `withEfficiencyMultiplier(chamberAddonEfficiency = 1.5).withChambers(1)` | `PROCESSING_ADDON` |
| capacitor | `withAddedCapacity(2_000_000).withAddedInsert(2_000)` | `CAPACITOR_ADDON` |
| burst | `withBurstTicks(burstAddonTicks = 240)` | `BURST_ADDON`, `Burst` |
| usage | `energyPerTick * efficiency * (1/speed)`; the furnace adds `(1/0.5)/2`; the effective cost a whole-FE buffer loses is `ceil` of it | `energy_usage` |
| processing duration | `progress >= time * speed` | `processing_ticks` |
| generator burn/output | `(int)(time * speed / efficiency)`, `energyPerTick * efficiency / speed` truncated by the long buffer | `generator_burn_ticks`, `generator_output` |
| burst cycle | +1 a server tick to 240, −2 a working tick, floored at −240; ×8 while positive, ×1.2 while negative | `Burst::{recharge,spend,bonus}` |
| addon slots | `getAddonSlots`: pulverizer `(1,0,0)`, furnace `(0,-1,0)`, chiller `(0,0,-2)`, lava generator `(1,0,0)` and `(1,1,0)`, basic generator none | `addon_slots` |
| chambers | `UpgradableMachineBlockEntity.craftItem` repeats the craft while another input and its output room remain | the chamber loop in each tick |

### What was added

- **`src/runtime.rs`** (pure, unit-tested): `SPEED_ADDON` … `ULTIMATE_ADDON`, `ADDON_BLOCKS`,
  `AddonSettings` + `addon_settings`, `AddonMode` + `ADDON_MODE`, `Addons` (+ `gather`, `capacity`,
  `insert`), `addon_slots`, `addon_names`, `energy_usage`, `speed_multiplier`,
  `efficiency_multiplier`, `processing_ticks`, `generator_burn_ticks`, `generator_output`, `Burst`, and
  `tick_with` on `Pulverizer`/`Furnace`/`Cooler` plus `LavaGenerator::{tick_with, can_fit_amount,
  wants_recipe_for, load_recipe_for}`. The no-addon arms are the same numbers as before
  (`no_addon_keeps_every_machines_own_numbers`).
- **`src/support.rs`**: `connected_addons` (the live scan of the machine's own slots), `gathered`,
  `AddonView` (the readout's `addons`/`burst` fields), `burst_state`/`store_burst`
  (`oritech.addon_burst`), `MachineProfile` (base energy, base speed, divisor per machine),
  `addon_tick`, the chamber loops (pulverizer, furnace, chiller), the addon-aware lava burn, the
  addon-aware capacity in every state reader and in `/oritech energy`, and `place_addon` (a held addon
  block goes into the first open slot on a right click). Every own readout gained `addons <names>` and,
  with a burst addon, `burst <n>/<max>`.
- **Content**: the six blocks — the jar's block model, item model and `_off` texture carried byte for
  byte (`machine_particle_texture.png` too), an authored blockstate (one variant: the jar's own has 24
  `face`/`facing` states this port does not declare), the 26.3 item definition, the block declaration,
  the loot table, the six lang names, the machines tab and both tool tags. `assets/` + `data/` are now
  **141 files** (`tools/carry_content.py --check` → `141 files, 0 differ`).
- **`tools/parse_info.py`**: `ADDONS`, `BURST`, `BURST_MAX` on all four upgradable-machine lines.
  **`tools/e2e.sh`**: `count_in`, `drain`, and phases AA–AJ; `SELFTEST_ADDONS=1`; the control leg now
  checks the addon ids too. **`PLAN-slice5.md`** is the slice's plan.

### Deviations (slice 5)

1. **The slot is not rotated by the machine's facing.** Upstream offsets a slot with
   `Geometry.offsetToWorldPosition(getFacingForAddon(), …)`; this port has no `facing` state (recorded
   since slice 1), so the offsets are the unrotated `getAddonSlots` values.
2. **No `ADDON_USED` blockstate and no addon block entity.** Upstream marks a connected addon used and
   gives it to one controller; here each machine scans its own slot positions every tick, so two
   machines whose slots name the same position would both read one addon. The addon block shows its
   `_off` model (the look upstream has until an addon is claimed).
3. **The declared FE capability keeps its base capacity.** `Registrar::block_energy` is a
   declaration-time constant at this pin, so a capacitor raises the port's own buffer, its clamp and its
   readout (which is what phase AE asserts) but a foreign cable still sees the base figure.
4. **The burst counter is saved** (`oritech.addon_burst`); upstream keeps it as a sync field.
5. **A generator's burst never drains.** `UpgradableGeneratorBlockEntity` never calls `useEnergy`, so
   upstream's `consumeBurstTicks` never runs on a generator: a charged burst addon keeps a lava generator
   at 8× speed. Preserved, and the tick's comment says so.
6. **`addon_settings` refuses the other addon kinds** (`machine_acceptor_addon`, `machine_fluid_addon`,
   the redstone/proxy/extender/combi families): they belong to machine families this port does not
   carry, and a block whose effect is inert would be dead data.

### Verification (0.2.7)

Every Rust, package and in-game step ran in a `build-slot.sh` lease (`BUILD_LOCAL=1`,
`CARGO_INCREMENTAL=0`, no `--target-dir`); the launcher build is outside a slot (its own global lock).

| Step | Command | Result |
|---|---|---|
| runtime red | `cargo test --offline`, the new bodies `todo!()` | **73 passed, 15 failed**, every failure `panicked at src/runtime.rs:…: not yet implemented` (`slice5-test-red.log`) |
| tests (green) | `cargo test --offline` | **91 passed**, 0 failed (`sdk-test.log`) |
| lints + format | `cargo fmt --check` + `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`sdk-clippy.log`) |
| `runtime.rs` slice-1 part | `head -333 src/runtime.rs \| sha256sum` before/after `cargo fmt` | `74ee2dbc…f3b4` both times |
| package | `cargo horizon-mod build` twice, the artifact and `Cargo.lock` removed between | **149,358 B**, sha256 `f1232e32e10c0d139d0e2681c06a970190f9ef6314b4bf736e73d4c5077c3753`, `cmp` identical, **150 entries**, no packed `Cargo.lock` (`slice5-build.log`) |
| registry check | `cargo horizon-mod check oritech.hmod` | `oritech 0.2.7 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)` / `149358 bytes … unsigned`, exit 0 (`sdk-check.log`) |
| fits the pin | `cargo horizon-mod fits oritech.hmod --build 0a875da` | `0a875da  made for`, exit 0 (`sdk-fits.log`, on the delivered file, sha `f1232e32…`) |
| fits **another** build | `… --build 0b14f8a` | `0b14f8a  fits`, exit 0 (the previous pin, so the check is not a tautology) |
| package gate | `python3 ports/tools/verify-sdk-package.py oritech` | **1/1** |
| content carry | `python3 tools/carry_content.py --check` | `141 files, 0 differ` |
| launcher build | `ports/tools/launcher-game.sh build oritech` (manifest 0.2.7 ⇒ a real recompile) | `Compiling the mods against the prebuilt game`; `strings liboritech.so` shows `' has no open addon slot on this machine` and `oritech:machine_speed_addon` |
| e2e | `build-slot.sh run --step e2e -- bash ports/oritech/tools/e2e.sh` | **PASS** + `EXIT:0` (`e2e-slice5.log`) |
| e2e differential | `CONTROL=1` (the package-less build first) | **PASS** + `EXIT:0`; without this package the generator item is absent and the generator, furnace, core, chiller, lava generator and **both addon** ids stay `minecraft:air` (`e2e-slice5-differential.log`) |
| e2e whole scenario on the package-less build | `GAME=$CONTROL_GAME …` | **EXIT:1** — `the generator did not place` (`e2e-slice5-control.log`) |
| fail-capability, slice 1 | `SELFTEST=1` | **EXIT:1** — `89 ticks spent 2848 FE, expected 2880` (`e2e-slice5-selftest.log`) |
| fail-capability, addons | `SELFTEST_ADDONS=1` (one tick too much primed) | **EXIT:1** — `ENERGY is '58', expected '0'` (`e2e-slice5-selftest-addons.log`) |
| log checker | `check-e2e-logs.py oritech-e2e --strict` | 22 logs, 22 ok, 0 bad |

The addon legs are fail-capable by construction: each primes **exactly** the operation's whole cost, so a
cheaper tick leaves FE behind, a dearer one starves mid-progress, and a duration that is too long never
finishes inside the wait. The in-run differentials are phase AC (the same machine, same bone, addon
removed: 100 ticks and 3,200 FE while AB took 67 and 3,886) and phase AE (the capacitor removed clamps
the readout back to `/25000`).

### In-game transcript (quoted from `e2e-slice5.log`)

```
  all six addon blocks placed and read back; an undeclared addon id was refused
  info(4,100,0): Pulverizer at [4, 100, 0]: 0/25000 FE, progress 0 recipe none, input empty, out0 minecraft:bone_meal x6, out1 empty, addons speed, t=5698
  info(4,100,0): Pulverizer at [4, 100, 0]: 0/25000 FE, progress 0 recipe oritech:pulverizer/bone, input minecraft:bone x1, out0 minecraft:bone_meal x6, out1 empty, addons speed, t=5757
  info(4,100,0): Pulverizer at [4, 100, 0]: 0/25000 FE, progress 0 recipe none, input empty, out0 minecraft:bone_meal x12, out1 empty, addons speed, t=5858
  67 ticks at 58 FE (2/3 speed, 1.2 efficiency) finished for exactly 3886 FE, minecraft:bone_meal x12
  without the addon: exactly 3200 FE, minecraft:bone_meal x18 (the speed-addon leg is not a constant)
  100 ticks at 27 FE (1 / 1.2 efficiency) cost exactly 2700 FE
  capacitor: 25,000/2,025,000 and 1,000,000/2,025,000 held; without it 25,000 again
  burst 240/240: 13 ticks at 32 FE (the bonus cancels) finished for 416 FE
  without the burst addon the counter is neither printed nor kept
  two bones -> 12 bone meal in one completion for exactly 4800 FE (1.5 efficiency)
  furnace: 200 x 2/3 x 0.5 = 67 ticks, 58 FE a tick = exactly 3886 FE, minecraft:iron_ingot x4
  chiller: 200 x 2/3 = 134 ticks at 58 FE = exactly 7772 FE, minecraft:ice x6
  lava: (int)(120 x 2/3 / 1.2) = 66 ticks at (int)(64 x 1.2 x 3/2) = 115 FE = 7590 FE
```

The capacitor's two writes are the brief's assertion: `/oritech energy 4 100 0 1000000` reads back
`1000000/2025000 FE`, and the 25,000 write reads `25000/2025000` too; with the addon broken the same read
is `25000/25000`, so the capacity really moved.

### What slice 5 covered, and by which phase

| Family | Status | Evidence |
|---|---|---|
| `oritech:machine_speed_addon` | tested | AA places and reads it back; AB the 67-tick/3,886 FE craft; AH the furnace; AI the chiller; AJ the lava generator |
| `oritech:machine_efficiency_addon` | tested | AA; AD the 2,700 FE craft |
| `oritech:machine_processing_addon` | tested | AA; AG two bones → 12 bone meal in one completion for 4,800 FE |
| `oritech:machine_capacitor_addon` | tested | AA; AE 2,025,000 FE of capacity, a 25,000 and a 1,000,000 write held, clamped back when removed |
| `oritech:machine_burst_addon` | tested | AA; AF charges to `burst 240/240` and crafts in 13 ticks for 416 FE |
| `oritech:machine_ultimate_addon` | tested | AA places and reads it back (its speed/efficiency figures are unit-tested, `additive_addons_convert_the_jars_settings_back_to_multipliers`) |
| `block_entity` | tested | the addon scan itself: the `addons` field of every readout in AA–AJ, and AC proves the field follows the block |
| `loot_table` | tested | W rolls all six addon tables into the inventory; an unknown table gives nothing |
| `*` | not ported | the special addon kinds — acceptor, fluid, inventory proxy, extender, combi, quarry, hunter, yield, silk touch, steam boiler, crop filter — belong to machine families this port does not carry; the Control Unit Addon is `tested` in slice 6 |

The burst counter's own drain is unit-tested
(`a_burst_counter_charges_one_a_tick_drains_two_a_work_tick_and_throttles`) rather than asserted in
game: a chat read lands after the craft and the idle recharge has already clamped the counter back, so
the in-game leg asserts the effect (13 ticks) and the maximum (`burst 240/240`), not the drain.

`## Upstream defects fixed` (slice 5): none found. The generator's non-draining burst counter and the
unrotated addon slots are recorded deviations, not defects; the config's additive mode is a design
choice, and the port follows the shipped default.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Slice 6 — the Control Unit Addon (`oritech:machine_redstone_addon`) and the per-machine gate (0.2.8, 2026-11-22)

**Why this family**, from `notes.md`'s own gap list — *Deviations and gaps (slice 1)*, gap **9**,
verbatim: "Redstone control and addons do nothing. The basic generator has no addon slots upstream; the
pulverizer's one addon slot, the addon items, the speed and efficiency multipliers and the burst ticks
are all fixed at 1 here (`BaseAddonData.DEFAULT_ADDON_DATA`)." Slice 5 shipped the six multiplier
addons; the 0.2.7 report's `## Next slice` named the one that is left of the family, and it is the only
addon whose effect is not a number: the **Control Unit Addon** and the machine-wide redstone gate
behind it. Its `RedstoneMode` defaults to `INPUT_CONTROL` (`RedstoneAddonBlockEntity.activeMode`), so
the shipped behaviour is implementable without a GUI — the four comparator modes are not.

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (a block, a saved per-machine flag, one early return in a tick the
port already has). No renderer, no GUI, no dimension, no energy network.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13, commit `4069b6d`)

| Value | Upstream | This port |
|---|---|---|
| the addon block | `BlockContent.MACHINE_REDSTONE_ADDON = new RedstoneAddonBlock(…, AddonSettings.getDefaultSettings()…)` (`init/BlockContent.java:261`) | `REDSTONE_ADDON`, `addon_settings` → the neutral entry |
| the mode a fresh addon has | `RedstoneAddonBlockEntity.activeMode = RedstoneMode.INPUT_CONTROL` (`:46`) | the only mode, fixed (no control to pick another) |
| the signal read | `RedstoneAddonBlock.neighborChanged` → `world.hasNeighborSignal(pos)` (`:63-72`) | `LevelRef::has_neighbor_signal` at the addon's own slot position, once a tick |
| the push to the controller | `setRedstonePowered(isPowered)` → `controller.onRedstoneEvent(isPowered)` (`RedstoneAddonBlockEntity.java:134-142`) | `redstone_disables(connected, powered)` |
| the flag | `MachineBlockEntity.onRedstoneEvent` → `disabledViaRedstone = isPowered` (`:508-510`) | the saved `oritech.redstone` boolean |
| its saved key | `nbt.putBoolean("oritech.redstone", …)` / `getBoolean` (`:269,280`) | the same key, `Tag::Byte` (vanilla's boolean) |
| the gate | `if (!isActive(state) \|\| disabledViaRedstone) return;` (`MachineBlockEntity.java:93`, `UpgradableGeneratorBlockEntity.java:67`) | the tick returns before the recipe/burn: no recipe resolved, no progress, no FE, no output push |
| the burst still recharges | `UpgradableMachineBlockEntity.serverTick` calls `addBurstTicks()` *after* `super.serverTick` | `burst.recharge` still runs while gated |
| the four comparator modes | `RedstoneAddonBlockEntity.tick` (`OUTPUT_POWER`/`SLOT`/`PROGRESS`/`ACTIVE`) | `blocked(no-addon-mode-control)` |

The addon slot positions are the ones slice 5 already carries; the **basic generator has none**, which
is why it cannot be gated (upstream's own guide page says the same), and the lava generator, furnace and
chiller are gated by the same rule as the pulverizer.

### What was added

- `src/runtime.rs`: `REDSTONE_ADDON`, the seventh entry in `ADDON_BLOCKS`, its neutral
  `addon_settings` arm, its `redstone` short name, and `redstone_disables(connected, powered)` — the
  truth table the tick obeys. Two tests.
- `src/support.rs`: `KEY_REDSTONE` (`oritech.redstone`), `read_bool`/`write_bool`, `redstone_state` /
  `store_redstone`, `redstone_gate` (the scan's live signal plus the saved flag, and whether the flag
  moved), the gate in `tick_pulverizer`, `tick_furnace`, `tick_cooler` and `tick_lava_generator`,
  `AddonView.redstone` and its `redstone enabled|disabled` field, and the readout's use of the saved
  flag. Two tests.
- Content: `oritech:machine_redstone_addon` — the jar's block model, item model and
  `machine_redstone_addon_off` texture carried byte for byte, an authored single-variant blockstate
  (the jar's has 24 `face`/`facing`/`addon_used`/`powered` variants), the 26.3 item definition, the
  block declaration, the loot table, the lang name `Control Unit Addon`, the machines tab and both tool
  tags. `assets/` + `data/` are now **148 files** (`tools/carry_content.py --check` → `148 files, 0
  differ`), 19 blocks.
- `tools/parse_info.py`: the optional `REDSTONE` field on all four upgradable-machine lines.
  `tools/e2e.sh`: the seventh addon in phase AA and in the loot phase W, phases **AK** and **AL**, the
  control leg's id list and `SELFTEST_REDSTONE=1`. `tools/slice6-glue-counterfactual.py` is the glue's
  fail-capability. `PLAN-slice6.md` is the slice's plan.

### The gate's exact semantics (what upstream's `return` skips)

Upstream's first line is `if (!isActive(state) || disabledViaRedstone) return;`, *before* `getRecipe()`
and before `useEnergy()`. So a gated machine:

- resolves no recipe (`currentRecipe` keeps whatever it had; the readout shows `recipe none` on a fresh
  machine and the last recipe on a working one),
- keeps its `progress` (it is not reset — the port does not call the pure `tick_with` at all while
  gated),
- spends no FE and produces nothing (a generator also queues no push, because `outputEnergy()` is
  inside the same body),
- still recharges its burst counter (`addBurstTicks` is the caller's line, after `super`).

The port re-derives the flag from the live signal every tick instead of waiting for a `neighborChanged`
push. That is the same scan design slice 5 recorded (deviation 2 there): a broken addon or a removed
signal releases the machine on the next tick, where upstream would hold the last pushed value until the
addon's next neighbour change.

### Deviations (slice 6)

1. **Only `INPUT_CONTROL` is implemented** — `blocked(no-addon-mode-control)`. The mode is a saved int
   upstream, changed from the addon's screen; this port has no GUI, so `OUTPUT_POWER`, `OUTPUT_SLOT`,
   `OUTPUT_PROGRESS` and `OUTPUT_ACTIVE` (and the comparator read the addon offers through
   `has_analog_output`/`analog_output`) have no control to select them and would be inert data. The
   addon block is not a signal source here.
2. **The flag is re-derived every tick, not only on a neighbour change.** See above; the saved
   `oritech.redstone` key makes a non-ticking machine's state readable, and the readout prints it.
3. **The blockstate is one variant** (as the six addons in slice 5): the jar's `powered` state and the
   `_on`/`_powered` models are not carried, because the port has no per-state model selection for it.
4. **`ADDON_USED` is still not modelled**, so the addon block cannot show whether a machine claimed it —
   the same recorded deviation as slice 5, now including the control unit.

### Verification (0.2.8)

Every Rust, package and in-game step ran in a `build-slot.sh` lease (`BUILD_LOCAL=1`,
`CARGO_INCREMENTAL=0`, no `--target-dir`); the launcher build is outside a slot (its own global lock).

| Step | Command | Result |
|---|---|---|
| runtime red | `cargo test --offline`, `redstone_disables`' body `todo!()` | **92 passed, 1 failed** — `a_machine_is_disabled_only_by_a_connected_powered_redstone_addon` panicked `not yet implemented` (`slice6-test-red.log`); the neutral-settings test passed at once because its const/settings arm landed in the same edit |
| glue fail-capability (counterfactual) | four targeted mutations of the flag/readout, then `cargo test --offline redstone` | **2 passed, 2 failed**, one per new glue test; the file restored byte-identically afterwards (`slice6-glue-red-counterfactual.log`, `tools/slice6-glue-counterfactual.py`) |
| tests (green) | `cargo test --offline` | **95 passed**, 0 failed (`sdk-test.log`) |
| lints + format | `cargo fmt --check` + `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`sdk-clippy.log`) |
| `runtime.rs` slice-1 part | `head -333 src/runtime.rs \| sha256sum` before/after `cargo fmt` | `74ee2dbc…f3b4` both times |
| package | `cargo horizon-mod build` twice, the artifact deleted between, the tree's `Cargo.lock` present | **162,377 B**, sha256 `2d5c36276718c5868c69d218ff5e0a5e9973462b36e9efe59ea108f31189f491`, `cmp` identical, **158 entries incl. `Cargo.lock`** (`slice6-build.log`, `slice6-build-second.log`, `slice6-sha256.txt`) |
| registry check | `cargo horizon-mod check oritech.hmod` | `oritech 0.2.8 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)` / `162377 bytes … unsigned`, exit 0 (`sdk-check.log`) |
| fits the pin | `cargo horizon-mod fits oritech.hmod --build 0a875da` | `0a875da  made for`, exit 0 (delivered file, sha `2d5c3627…`) |
| fits **another** build | `… --build 0b14f8a` | `0b14f8a  fits`, exit 0 (`sdk-fits.log`) |
| package gate | `python3 ports/tools/verify-sdk-package.py oritech` | **1/1** |
| content carry | `python3 tools/carry_content.py --check` | `148 files, 0 differ` |
| launcher build | `ports/tools/launcher-game.sh build oritech` (manifest 0.2.8 ⇒ a real recompile) | `Compiling the mods against the prebuilt game`; `strings liboritech.so` shows `redstone enabled redstone disabled` and `oritech:machine_redstone_addon` |
| e2e | `build-slot.sh run --step e2e -- bash ports/oritech/tools/e2e.sh` | **PASS** + `EXIT:0` (`e2e-slice6.log`) |
| e2e differential | `CONTROL=1` (the package-less build first) | **PASS** + `EXIT:0`; without this package the generator item is absent and the generator, furnace, core, chiller, lava generator, addon and **control unit** ids all stay `minecraft:air` (`e2e-slice6-differential.log`) |
| e2e whole scenario on the package-less build | `GAME=$CONTROL_GAME …` | **EXIT:1** — `the generator did not place` (`e2e-slice6-control.log`) |
| fail-capability, slice 1 | `SELFTEST=1` | **EXIT:1** — `89 ticks spent 2848 FE, expected 2880` (`e2e-slice6-selftest.log`) |
| fail-capability, the gate | `SELFTEST_REDSTONE=1` (the powered buffer figure flipped) | **EXIT:1** — `ENERGY is '10000', expected '9968'` (`e2e-slice6-selftest-redstone.log`) |
| log checker | `check-e2e-logs.py oritech-e2e --strict` | 27 logs, 27 ok, 0 bad |
| coverage | `check-coverage.py oritech` | exit 0, `missing_families=0 missing=0` |
| skills | `check-skills.py --notes ports/oritech` | PASS |

The delivered archive was rebuilt after `README.md` gained this slice's section: the archive the e2e ran
against (`6b3d628f…`, 162,175 B) and the delivered one (`2d5c3627…`, 162,377 B) hold the **same 158
entries** and differ only in the packed `README.md` — the game compiles `src/`, `assets/`, `data/` and
`horizon-mod.toml` from the tree and never reads the archive, so the in-game evidence is the delivered
code and content. Everything else below is the same run.

The gate leg is fail-capable five ways: the **powered pause** (40 ticks with more than the whole craft
primed must leave `progress 0`, `recipe none`, the bone in the slot and exactly 10,000 FE), the
**release** (the same machine, addon and bone finish for exactly 3,200 FE once the signal goes, so a
machine that was never gated would have finished during AK), the **`redstone enabled|disabled` field**
(the saved flag, both ways), `SELFTEST_REDSTONE=1` (flips the powered figure and exits 1), and the
`CONTROL=1` differential (the id is unknown without the package).

### The `Cargo.lock` correction

0.2.7 recorded "no packed `Cargo.lock`". `verify-sdk-package.py` now refuses that for a package that
declares a **registry** dependency: this crate's `serde_json` needs the lock, the launcher's clean build
reads it, and the gate says so ("the launcher's clean build needs it", reviewed on #1536/#1544). The
port's own `AGENTS.md` already said "keep `Cargo.lock`". So the delivered package now packs the lock —
generated from the launcher's own cargo home (`cargo generate-lockfile --offline` there, resolving
`serde_json` 1.0.151, `syn` 3.0.6, `unicode-ident` 1.0.26, the versions the prebuilt game pins) — and
the two builds are still `cmp`-identical.

**Reversed on 2026-11-23 (0.2.14).** That rule held only while the registry accepted a declaring
package. Its automated check now enforces **R9**: the sole dependency must be the SDK path dependency
and the archive must carry no `Cargo.lock`. The dependency was removed and its reader replaced
in-tree; see *0.2.14 — the registry's R9* below. This paragraph is history, not current advice.

### In-game transcript (quoted from `e2e-slice6.log`)

```
  block(24,100,0) = oritech:pulverizer_block, block(25,100,0) = oritech:machine_redstone_addon, block(26,100,0) = minecraft:redstone_block
  info(24,100,0): Pulverizer at [24, 100, 0]: 0/25000 FE, progress 0 recipe none, input empty, out0 empty, out1 empty, addons redstone redstone disabled, t=7649
  info(24,100,0): Pulverizer at [24, 100, 0]: 0/25000 FE, progress 0 recipe none, input minecraft:bone x1, out0 empty, out1 empty, addons redstone redstone disabled, t=7709
  info(24,100,0): Pulverizer at [24, 100, 0]: 10000/25000 FE, progress 0 recipe none, input minecraft:bone x1, out0 empty, out1 empty, addons redstone redstone disabled, t=7761
  powered: progress 0 recipe none after 40 ticks, buffer still 10000 FE, input minecraft:bone x1, addons redstone, redstone disabled
  info(24,100,0): Pulverizer at [24, 100, 0]: 6800/25000 FE, progress 0 recipe none, input empty, out0 minecraft:bone_meal x6, out1 empty, addons redstone redstone enabled, t=7891
  signal removed: the same addon let the bone finish in 100 ticks for exactly 3200 FE, buffer 6800, out0 minecraft:bone_meal x6
```

The arithmetic: 40 ticks with a signal on the addon spend **0 FE** and advance **0** ticks; the same
operation then costs the jar's `time: 100` × 32 FE = **3,200 FE** and 10,000 − 3,200 = **6,800** is
what the readout holds.

### What slice 6 covered, and by which phase

| Family | Status | Evidence |
|---|---|---|
| `oritech:machine_redstone_addon` | tested | AA places and reads it back; AK the powered pause (progress 0, recipe none, buffer exactly 10,000, bone kept); AL the release (3,200 FE, 6 bone meal); the readout's `redstone disabled`/`enabled` |
| `oritech:blocks/machine_redstone_addon` | tested | W rolls its carried loot table into the inventory |
| `block_entity` | tested | the saved `oritech.redstone` flag: `the_redstone_flag_reads_back_from_the_compound_it_wrote`, and the in-game field both ways |
| `*` | not ported | the control unit's four comparator modes (`blocked(no-addon-mode-control)`); the other special addon kinds belong to machine families this port does not carry |

### Traps this slice hit (new to this port; the next one must know)

1. **`setblock` of the *same* block keeps the block entity.** The first AK used (20,100,0), which phase
   N had already used for its `#coal_ores` craft: `setblock 20 100 0 oritech:pulverizer_block` left the
   old entity's `out0 minecraft:coal x2` in place, and the bone meal could not enter that slot, so the
   "released" leg never crafted and the run failed on `INPUT is 'minecraft:bone x1', expected 'empty'`.
   The phase now uses a position no other phase uses, clears the three positions to air first, and
   asserts `OUT0 empty` right after placing.
2. **A gate leg needs a position nobody else has touched**, and its buffer must be primed with more
   than the whole operation: that is what makes "the buffer did not move" meaningful.

`## Upstream defects fixed` (slice 6): none found. The four comparator modes are a coverable gap (no
control to select them), not a broken behaviour; the re-derived flag is a recorded deviation.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Slice 7 — the material and component chain, and the machines' crafting recipes (0.2.9, 2026-11-22)

**Why this family**, from `notes.md`'s own gap list — *Deviations and gaps (slice 1)*, gap **5**,
verbatim: "**The machines have no crafting recipes.** They need Oritech components (`motor`,
`magnetic_coil`, nickel/copper tags) that are not in this slice; carrying the recipes would ship
uncraftable ones. Gained with `/give` here." `CONTENT.md` → *Deviations* item 6 recorded the same, and
the 0.2.8 report's `## Next slice` named it. It is the **prerequisite** for the assembler (whose 57
recipes take those components) and the last thing that stood between the five machines and a player
who does not use `/give`.

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the shape
this slice needs — **data only**: seven item components, three plating blocks, the conventional tags
their recipes name, and the jar's own crafting and smelting files. No hook, no tick, no new machine,
no renderer, no GUI.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13, commit `4069b6d`)

| Value | Upstream | This port |
|---|---|---|
| steel | `crafting/alloy/steel`: 2 iron + 2 coal → 1 steel ingot | carried |
| electrum | `crafting/alloy/electrum`: 2 gold + 2 redstone → 1 electrum ingot | carried |
| raw silicon | `crafting/alloy/rawsilicon`: 2 quartz + 2 sand → 3 raw silicon | carried |
| silicon | `silicon_from_smelting_raw_silicon`: `cookingtime: 60`, 0.5 xp | carried (30 ticks in the powered furnace at its 0.5 speed) |
| magnetic coil | `crafting/magnet`: 3 nickel over 3 steel over 3 nickel → **4** coils | carried |
| motor | `motor/motorcraft`: 1 nickel, 4 steel, 2 coils → 1 motor | carried |
| plating blocks | `crafting/{plating,iron,nickel}`: 4 steel + 4 stone + 4 copper/iron/nickel → **2** | carried |
| the five machines | `crafting/{basicgen,pulverizer,electricfurnace,cooler,lavagen}` | carried |
| machine cores | `crafting/{core1,core2,core3alt}` | carried (`core3` needs `c:carbon_fibre`, the centrifuge's product, so its alt — nickel + redstone — is the one carried) |
| the Control Unit Addon | `crafting/addon/redstone`: 5 redstone + 2 repeaters + a comparator + any plating | carried |
| the `c:` tags | the jar ships `c:ingots/{steel,nickel,electrum,…}`, `c:silicon`, `oritech:plating` | carried as declarations (see the tag note below) |

### The recipe table — what was taken, what was left

The rule, stated once and applied below: a recipe is carried only when **its result and every
ingredient resolve** — a `minecraft:` id the engine has, an item this package declares above, or a tag
this package ships with resolvable values — its type is one the engine loads
(`minecraft:crafting_shaped`, `crafting_shapeless`, `smelting`), and none of its ingredients is an
alternative list (26.3's loader drops such a file). Every carried recipe is crafted in game (phase AM
/ AN); `src/support.rs`'s three tests walk the files and would fail on a broken one.
`tools/slice7-inventory.py` enumerates every recipe in the jar with its result and ingredients. Running
the closure rule over the jar's **965 recipe files** leaves **exactly 20**: the 17 shaped files below,
`silicon_from_smelting_raw_silicon`, and `core2alt` + `pulverizeralt`, which are kept out as duplicates
of a carried recipe. **No other recipe in the jar has both its result and every ingredient
resolvable** — that is the measurement behind the "left" rows.

| Recipe file | Verdict | Why |
|---|---|---|
| `crafting/alloy/{steel,electrum,rawsilicon}` | **taken** | vanilla items + `c:` tags this package declares |
| `crafting/magnet` | **taken** | nickel + steel |
| `motor/motorcraft` | **taken** | nickel + steel + the coil (it is a shaped recipe in the `motor/` folder) |
| `crafting/{plating,iron,nickel}` | **taken** | steel + stone + copper/iron/nickel |
| `crafting/basicgen` | **taken** | nickel, copper, the coil, `#c:player_workstations/furnaces` |
| `crafting/pulverizer` | **taken** | iron, nickel, the motor, `#c:storage_blocks/copper` |
| `crafting/electricfurnace` | **taken** | copper, silicon, electrum, the coil, the furnace tag |
| `crafting/cooler` | **taken** | iron, the motor, ice, a cauldron |
| `crafting/lavagen` | **taken** | electrum, the coil, `#oritech:plating`, a basic generator |
| `crafting/{core1,core2}` | **taken** | planks + a crafting table; copper + lapis |
| `crafting/core3alt` | **taken** | nickel + redstone (`core3` itself needs `c:carbon_fibre`, which only the centrifuge makes) |
| `crafting/addon/redstone` | **taken** | plating + redstone + a comparator + repeaters |
| `silicon_from_smelting_raw_silicon` | **taken** | raw silicon → silicon; crafted in the powered furnace, phase AN |
| `crafting/core2alt` | left | same result as `core2`, whose ingredients also resolve; the canonical file is carried (no second recipe for one item) |
| `crafting/pulverizeralt` | left | same reason (`pulverizer` is carried; the alt is for packs whose copper block tag differs) |
| `crafting/carbon`, `crafting/metalgirder` | left | need `oritech:reinforced_carbon_sheet` / `#c:carbon_fibre` — the **centrifuge** family, not carried |
| `crafting/addon/{speed,eff,capacitor,ultimate,processing,burst}` | left | need `c:plates/plastic` (polymer resin → the refinery/oil chain), `oritech:energite_ingot` (mixing), `flux_gate`, `overcharged_crystal`, `super_ai_chip` or carbon fibre |
| `crafting/{core4,core5,core6,core7}` | left | need `enderic_compound` (centrifuge/particle), `advanced_computing_engine`, `adamant_ingot`, `dubios_container`, `superconductor`, `prometheum_ingot` |
| `crafting/alloy/adamant` | left | its recipe resolves (nickel + diamond) but **no carried consumer** exists: adamant's only users are the chainsaw, the dubios container and the heisenberg compensator, none of which this port ships — an inert item |
| the other 170 `crafting/*` files | left | each names at least one item no carried recipe declares — the reactor, the accelerator, the augment stations, the pipes/ducts, the jetpack and the exo armour, the paints, the drills, the wrench and the building/door/light blocks. The closure pass above is the check: none of them has both its result and every ingredient resolvable |
| `assembler/*` (60), `centrifuge/*` (93), `foundry/*` (39), `refinery/*` (32), `atomicforge/*` (23), `grinder/*` (143), `particle/*` (12), `deepdrill/*` (12), `laser/*`, `mixing/*`, `crushing/*`, `splashing/*`, `reactorgen/*`, `steamgen/*`, `fuelgen/*`, `biogen/*` | left | they are *machine* recipes of machines this port has not ported; `oritech:*_block` machine recipes are the assembler slice's business |
| every `compat/*` | left | names another mod's items (`create:`, `mekanism:`, `ae2:`, `immersiveengineering:`, `pneumaticcraft:`, `powah:`, `productivemetalworks:`, …) |
| `blasting/*`, `nickel_ingot_from_*`, `platinum_ingot_from_*`, `plastic_sheet_from_*`, the blocks' storage recipes | left | their raw material (raw nickel/platinum, polymer resin) comes from an **ore or a machine** this package cannot produce — see *The ore gap* |
| `worldgen/configured_feature/ore_{nickel,platinum}` | **not carried** | the pin does not register a content package's configured features — see *The ore gap* |

### The ore gap (measured, not skipped)

`oritech:nickel_ingot` has exactly one survival source in the jar: `oritech:nickel_ore` (or its
deepslate variant) → `oritech:raw_nickel` → smelting. Every other producer of nickel in the jar is
circular (dust/gem from nickel), belongs to a machine this port does not carry (the grinder's
`ore/iron` byproduct, the deep drill's nodes), or is another mod's (`compat/`). The ore is **worldgen**:
`data/oritech/worldgen/configured_feature/ore_nickel.json` is a vanilla `minecraft:ore` feature and its
placed feature/biome modifier are data, but at this pin a **content package's configured features never
reach the feature registry**, so they generate nothing:

```
> place feature silentgems:overworld/ruby_ore 40 20 0
Can't find element 'silentgems:overworld/ruby_ore' in registry 'minecraft:worldgen/feature'
[World initialization/WARN]: Horizon: 11 placed features cannot run and will be skipped
```

That is `blocked(configured-feature-not-registered)`, measured by `silentgems`
([`../_shared/evidence/silentgems-e2e/worldgen-gap.md`](../_shared/evidence/silentgems-e2e/worldgen-gap.md)),
not a property of this port. Shipping the ore files now would ship data that cannot run, which the
campaign forbids; the slice therefore stops at the ingot and records the ore as the next slice's
subject. **What a player gets today:** everything from the components down — steel, electrum, silicon,
the coil, the motor, the plating and every one of the five machines — craftable at a table, with the
nickel and platinum ingots the one `/give` left (and the creative components tab).

### What was added

- **Items (seven)**: `oritech:{steel_ingot,nickel_ingot,electrum_ingot,raw_silicon,silicon,magnetic_coil,motor}`
  — the jar's item model and texture carried byte for byte, 26.3's item definition, a
  `horizon/item` declaration copying `minecraft:iron_ingot`, and the jar's lang name.
- **Blocks (three)**: `oritech:{machine_plating_block,iron_plating_block,nickel_plating_block}` — the
  jar's model and its `particle` texture carried, an authored one-variant blockstate (the jar's also
  carries `athena:ctm` keys this pin has no loader for), the item definition, the block declaration
  (the same `minecraft:iron_block` copy the machines use, but **opaque**: only the machines copy
  `noOcclusion`), the self-drop loot table, the pickaxe/stone-tool tags and the machines creative tab.
- **Tags (14)**: `c:ingots/{steel,nickel,electrum,iron,copper,gold}`, `c:dusts/{redstone,quartz}`,
  `c:gems/{diamond,lapis}`, `c:silicon`, `c:storage_blocks/copper`,
  `c:player_workstations/furnaces` and `oritech:plating`. 26.3 ships **no `c:` namespace** (measured in
  slice 1 for `#c:cobblestones`), so every conventional name a carried recipe uses is declared here —
  the file for each is the conventional tag's own content (`c:player_workstations/furnaces` is the
  furnace/blast furnace/smoker set, `c:gems/diamond` is `minecraft:diamond`).
- **Recipes (18)**: the seventeen shaped/shapeless files and the one smelting file in the table above,
  each the jar's file with **only** the ingredient rewrite (`{"item": …}` / `{"tag": …}` →
  `"minecraft:…"` / `"#minecraft:…"`, the slice-2 repair applied to the shaped `key`, the shapeless
  `ingredients` and the smelting `ingredient`); a **list** ingredient is refused by the tool instead of
  shipped.
- **Tests (three, in `src/support.rs`)**: `the_carried_recipes_are_the_bare_form_the_engine_loads`,
  `every_carried_recipe_resolves_in_this_package` (every id declared, every tag shipped and non-empty),
  `the_generator_recipe_costs_the_components_this_slice_ships`. They walk `data/` at test time, so a
  renamed tag or an object-form ingredient fails `cargo test` before any game run.
- **`tools/craft_check.py`**: the seventeen crafts, the generator differential and `SELFTEST_CRAFT`.
  **`tools/e2e.sh`**: phases AM/AN, the new ids in the `CONTROL=1` list, `--offscreen` (see the traps).
  `PLAN-slice7.md` is the slice's plan.

### Deviations (slice 7)

1. **The `c:` tags are authored, not copied.** The jar's own `c:ingots/steel.json` lists
   `oritech:steel_ingot` **twice** and adds `oritech:biosteel_ingot`, which this package does not carry;
   the port declares the one item it ships, and the vanilla-only names are the conventional sets
   NeoForge generates for vanilla items. `oritech:plating` likewise carries three of the jar's four
   members (carbon plating needs the centrifuge's carbon fibre).
2. **`core3alt` stands in for `core3`.** `core3` is `8 x #c:carbon_fibre + redstone`; carbon fibre is
   the centrifuge's product, so its alt (nickel + redstone) is the recipe carried. Both exist upstream.
3. **The plating blocks copy `Blocks.IRON_BLOCK` opaquely.** The machines copy it with `noOcclusion`
   (upstream's `Properties.ofFullCopy(Blocks.IRON_BLOCK).noOcclusion()`); the plating blocks are solid
   cubes, so their declaration keeps the copy's occlusion and drops nothing else.
4. **The plating blockstate is authored.** The jar's has an `athena:ctm` loader and five CTM textures;
   the pin renders the single `particle` texture on a `cube_all`, which is the same look the machines
   already use without GeckoLib.
5. **Nickel and platinum have no survival source at this pin** — `blocked(configured-feature-not-registered)`,
   with the ore worldgen as the next slice (above).
6. **No `c:plates/plastic`, so six of the seven addon recipes stay uncrafted** (the refinery/oil chain
   is a later family); the Control Unit Addon's is carried because all four of its ingredients resolve.
7. **No `minecraft:smelting` twin for the dust/gem ingots** — their ingredients are the ore chain
   (above). The one cooking recipe carried is raw silicon → silicon.

### Verification (0.2.9)

Every Rust, package and in-game step ran in a `build-slot.sh` lease (`BUILD_LOCAL=1`,
`CARGO_INCREMENTAL=0`, no `--target-dir`); the launcher build is outside a slot (its own global lock).

| Step | Command | Result |
|---|---|---|
| red | `cargo test --offline carried_recipe`, the slice's recipes absent | **0 passed, 2 failed** — `the slice carries seventeen crafting recipes and one smelting recipe: 0 found ([])` and `no carried recipe to resolve` (`slice7-test-red.log`) |
| tests (green) | `cargo test --offline` | **98 passed**, 0 failed (`slice7-test-green.log` = `sdk-test.log`) |
| lints + format | `cargo fmt --check` + `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`slice7-clippy.log` = `sdk-clippy.log`) |
| package | `cargo horizon-mod build` twice, the artifact deleted between | **195,181 B**, sha256 `8935cae7bb3f34c4564bbe83fc81869fcb33ca97a3205b6aff8a014eb4133276`, `cmp` identical, **240 entries incl. `Cargo.lock`** (`slice7-build.log`, `slice7-build-second.log`) |
| registry check | `cargo horizon-mod check oritech.hmod` | `oritech 0.2.9 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)` / `195181 bytes … unsigned`, exit 0 (`sdk-check.log`) |
| fits the pin | `cargo horizon-mod fits oritech.hmod --build 0a875da` | `0a875da  made for`, exit 0 |
| fits **another** build | `… --build 0b14f8a` | `0b14f8a  fits`, exit 0 (the previous pin, so the check is not a tautology) |
| package gate | `python3 ports/tools/verify-sdk-package.py oritech` | **1/1** |
| content carry | `python3 tools/carry_content.py --check` | `230 files, 0 differ` |
| launcher build | `ports/tools/launcher-game.sh build oritech` (manifest 0.2.9 ⇒ a real recompile) | `Compiling the mods against the prebuilt game`; `native-0a875da-e42664391ac2`; the exported `horizon-native-mods/oritech/horizon-mod.toml` reads `version = "0.2.9"` and carries `data/oritech/recipe/crafting/` |
| e2e | `build-slot.sh run --step e2e -- bash ports/oritech/tools/e2e.sh` | **PASS** + `EXIT:0` (`e2e-slice7.log`) |
| e2e differential | `CONTROL=1` (the package-less build first) | **PASS** + `EXIT:0`; without this package the generator item is absent, no motor is given, and the generator, furnace, core, chiller, lava generator, addon, control unit **and plating** ids all stay `minecraft:air` (`e2e-slice7-differential.log`) |
| e2e whole scenario on the package-less build | `GAME=$CONTROL_GAME …` | **EXIT:1** — `the generator did not place` (`e2e-slice7-control.log`) |
| fail-capability, slice 1 | `SELFTEST=1` | **EXIT:1** — `91 ticks spent 2912 FE, expected 2944` (`e2e-slice7-selftest.log`) |
| fail-capability, the crafts | `SELFTEST_CRAFT=1` (the coil's expected count flipped) | **EXIT:1** — `magnetic coil: 6 nickel + 3 steel: expected 5 oritech:magnetic_coil, got oritech:magnetic_coil x4` (`e2e-slice7-selftest-craft.log`) |
| log checker | `check-e2e-logs.py oritech-e2e --strict` | 32 logs, 32 ok, 0 bad |
| coverage | `check-coverage.py oritech` | exit 0, `missing_families=0 missing=0` |
| skills | `check-skills.py --notes ports/oritech` | PASS |

The craft leg is fail-capable five ways: every case asserts the **result id and count** and then that
**each ingredient's inventory count fell by exactly what the recipe used** (a recipe that consumed
nothing fails the second half); the **generator differential** fills the same grid with four nickel and
a stick and requires an empty result; `SELFTEST_CRAFT=1` inverts the coil's count; the `CONTROL=1`
differential proves the ids and the items are this package's; and the whole-scenario control leg fails
at the first package id.

### In-game transcript (quoted from `e2e-slice7.log`)

```
steel ingot: 2 iron + 2 coal -> {"count": 1, "item": "oritech:steel_ingot", "slot": 200}
electrum ingot: 2 gold + 2 redstone -> {"count": 1, "item": "oritech:electrum_ingot", "slot": 200}
raw silicon: 2 quartz + 2 sand -> {"count": 3, "item": "oritech:raw_silicon", "slot": 200}
magnetic coil: 6 nickel + 3 steel -> {"count": 4, "item": "oritech:magnetic_coil", "slot": 200}
motor: 1 nickel + 4 steel + 2 coils -> {"count": 1, "item": "oritech:motor", "slot": 200}
copper plating: 4 steel + 4 stone + 1 copper -> {"count": 2, "item": "oritech:machine_plating_block", "slot": 200}
iron plating: 4 steel + 4 stone + 1 iron -> {"count": 2, "item": "oritech:iron_plating_block", "slot": 200}
nickel plating: 4 steel + 4 stone + 1 nickel -> {"count": 2, "item": "oritech:nickel_plating_block", "slot": 200}
the Basic Generator: 5 nickel + 2 coils + 1 copper + 1 furnace -> {"count": 1, "item": "oritech:basic_generator_block", "slot": 200}
the Pulverizer: 5 iron + 2 motors + 1 nickel + 1 copper block -> {"count": 1, "item": "oritech:pulverizer_block", "slot": 200}
the Powered Furnace: 3 copper + 2 silicon + 2 coils + 1 electrum -> {"count": 1, "item": "oritech:powered_furnace_block", "slot": 200}
the Industrial Chiller: 5 iron + 1 motor + 2 ice + 1 cauldron -> {"count": 1, "item": "oritech:cooler_block", "slot": 200}
the Lava Generator: 5 electrum + 1 coil + 2 plating + 1 generator -> {"count": 1, "item": "oritech:lava_generator_block", "slot": 200}
machine core 1: 8 planks + 1 crafting table -> {"count": 1, "item": "oritech:machine_core_1", "slot": 200}
machine core 2: 8 copper + 1 lapis -> {"count": 1, "item": "oritech:machine_core_2", "slot": 200}
machine core 3: 8 nickel + 1 redstone (the alt recipe) -> {"count": 1, "item": "oritech:machine_core_3", "slot": 200}
the Control Unit Addon: 5 redstone + 2 repeaters + 1 comparator + 1 plating -> {"count": 1, "item": "oritech:machine_redstone_addon", "slot": 200}
the generator's grid one nickel short -> {"item": null, "slot": 200}
recipe PASS: all 17 carried recipes crafted in a real table with their declared output id and count, every ingredient consumed, and the generator's grid one nickel short crafting nothing
  core click: {"ok":true,"block":"oritech:powered_furnace_block"}
  info(28,100,0): Powered Furnace at [28, 100, 0]: 0/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe oritech:silicon_from_smelting_raw_silicon, input oritech:raw_silicon x1, out empty, addons none, t=9251
  info(28,100,0): Powered Furnace at [28, 100, 0]: 0/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe none, input empty, out oritech:silicon x1, addons none, t=9304
  raw silicon smelted in exactly 30 ticks for exactly 960 FE: out0 oritech:silicon x1
```

The silicon arithmetic: the jar's `cookingtime: 60` at the powered furnace's 0.5 speed is **30 ticks**,
and 30 × 32 FE = **960 FE**, the figure the phase primes; a recipe the table did not load would starve
with the input still in the slot.

### Traps this slice hit (new to this port; the next one must know)

1. **A menu cannot be driven `--headless`.** `ctl screen` on an open crafting table timed out
   ("timed out waiting for the game's reply") and `ctl menu` answered `screen: "other"` with no slots:
   the widget layout needs the renderer. The e2e now launches `--offscreen` — the same note `powah`
   records — and every phase of the port runs under it unchanged.
2. **`interact` refuses a face the eye cannot see.** Standing beside the table puts the eye above it, so
   the menu never opens and every later `click-slot` lands in the inventory. `craft_check` stands 2.5
   blocks away, faces the table, retries four times and requires slot 200 to appear before it places
   anything.
3. **The smelt's result id is `oritech:silicon`**, not `minecraft:silicon` — the first run of phase AN
   failed on exactly that (`OUT0 is 'oritech:silicon x1', expected 'minecraft:silicon x1'`), which is
   the assertion doing its job.
4. **Two `--offscreen` games at once are not reliable on this box's integrated GPU.** One of two
   parallel legs lost its socket mid-run (`cannot connect to … is the game running`); run the in-game
   legs one at a time (the differential/control pair did run in parallel once, and failed once).

### What slice 7 covered, and by which phase

| Family | Status | Evidence / reason |
|---|---|---|
| `oritech:steel_ingot` | tested | AM: 2 iron + 2 coal craft 1, both ingredients consumed; every machine recipe takes it |
| `oritech:electrum_ingot` | tested | AM; phase AN's furnace recipe takes it |
| `oritech:nickel_ingot` | tested | AM (coil, motor, plating, cores); the ore is `blocked(configured-feature-not-registered)` |
| `oritech:raw_silicon` | tested | AM: 2 quartz + 2 sand → 3; AN smelts one into silicon |
| `oritech:silicon` | tested | AN: raw silicon → silicon in exactly 30 ticks for exactly 960 FE |
| `oritech:magnetic_coil` | tested | AM: 6 nickel + 3 steel → 4 (`SELFTEST_CRAFT` flips this count) |
| `oritech:motor` | tested | AM: 1 nickel + 4 steel + 2 coils → 1 |
| `oritech:machine_plating_block` | tested | AM: 2 per craft; W rolls its loot table; the lava generator and the Control Unit Addon take it |
| `oritech:iron_plating_block` | tested | AM; W |
| `oritech:nickel_plating_block` | tested | AM; W |
| `oritech:basic_generator_block` | tested | A/C/E/G (the machine); **AM** its craft: 5 nickel + 2 coils + 1 copper + 1 furnace → 1, and the one-nickel-short grid crafts nothing |
| `oritech:pulverizer_block` | tested | B/D/E/N/O (the machine); **AM** its craft |
| `oritech:powered_furnace_block` | tested | H/I/J/L (the multiblock); **AM** its craft; **AN** the raw-silicon smelt |
| `oritech:cooler_block` | tested | P/Q/R/S/T (the chiller); **AM** its craft |
| `oritech:lava_generator_block` | tested | X/Y (the lava generator); **AM** its craft |
| `oritech:machine_core_1` | tested | M; **AM** its craft |
| `oritech:machine_core_2` | tested | I, M; **AM** its craft |
| `oritech:machine_core_3` | tested | Q, M; **AM** its craft by the alt recipe (nickel + redstone) |
| `oritech:machine_redstone_addon` | tested | AK/AL (the gate); **AM** its craft: 5 redstone + 2 repeaters + a comparator + plating |
| `recipe:minecraft:crafting_shaped` | not ported | the jar's other ~170 shaped files name items of families this port does not carry (the recipe table above); the 19 carried ones are the rows below |
| `recipe:minecraft:smelting` | not ported | `nickel_ingot_from_smelting_*`, `platinum_ingot_from_smelting_*`, `steel_ingot_from_smelting_steel_dust` … all take the ore chain's products |
| `oritech:crafting/alloy/steel` | tested | AM |
| `oritech:crafting/alloy/electrum` | tested | AM |
| `oritech:crafting/alloy/rawsilicon` | tested | AM |
| `oritech:crafting/magnet` | tested | AM |
| `oritech:motor/motorcraft` | tested | AM |
| `oritech:crafting/plating` | tested | AM |
| `oritech:crafting/iron` | tested | AM |
| `oritech:crafting/nickel` | tested | AM |
| `oritech:crafting/basicgen` | tested | AM (and the differential) |
| `oritech:crafting/pulverizer` | tested | AM |
| `oritech:crafting/electricfurnace` | tested | AM |
| `oritech:crafting/cooler` | tested | AM |
| `oritech:crafting/lavagen` | tested | AM |
| `oritech:crafting/core1` | tested | AM |
| `oritech:crafting/core2` | tested | AM |
| `oritech:crafting/core3alt` | tested | AM |
| `oritech:crafting/addon/redstone` | tested | AM |
| `oritech:silicon_from_smelting_raw_silicon` | tested | AN: 30 ticks, exactly 960 FE |
| `worldgen:configured_feature` | not ported | the ore files are not carried: the pin cannot register a package's configured features (`blocked(configured-feature-not-registered)`, above) |
| `worldgen:placed_feature` | not ported | same |

The package also ships **fifteen tag files** — `c:ingots/{steel,nickel,electrum,iron,copper,gold}`,
`c:dusts/{redstone,quartz}`, `c:gems/{diamond,lapis}`, `c:silicon`, `c:storage_blocks/copper`,
`c:player_workstations/furnaces` and `oritech:plating` — and every one is the ingredient path of a
phase-AM case: a missing tag resolves to nothing, 26.3 drops the whole recipe, and that case fails.
They are recorded here rather than as table rows because `check-coverage.py`'s inventory skips a
namespace that is not the port's own (`_inventory_data`: `if ns != namespace: return`), so a `c:`
selector can never match an inventoried family; the `tag:item` family row above is their declared
default.

`## Upstream defects fixed` (slice 7): none found. The jar's `c:ingots/steel` tag lists
`oritech:steel_ingot` twice and `oritech:biosteel_ingot`, which this package does not carry — a datagen
duplication, not a behaviour the game gets wrong; the tag is authored with the one item shipped and that
is recorded under *Deviations* instead.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices


## Slice 8 — the Assembler (`oritech:assembler_block`), the mod's four-input machine (0.2.10, 2026-11-22)

**Why this family**, from `notes.md`'s own gap list — *Deviations and gaps (slice 1)*, gap **13**,
verbatim: "Not carried: the powered furnace (a multiblock machine that needs its core assembled), the
assembler, atomic forge, foundry, refinery, centrifuge, cooler, the accelerator ring, the reactor, the
augment stations, the jetpack and equipment, the resource-node worldgen and the ores. All later
slices." The 0.2.9 report's `## Next slice` named it as the family slice 7's component chain made
workable, and it is the last delivered-shape machine whose recipe type takes **four** order-independent
ingredients.

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape (a block entity, a declared container and FE buffer, one custom recipe type, a tick,
a three-core multiblock). No renderer, no GUI, no network, no dimension.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13, commit `4069b6d`)

| Value | Upstream | This port |
|---|---|---|
| capacity 50,000 FE | `OritechConfig.processingMachines.assemblerData` (`init/OritechConfig.java:356`) | `ASSEMBLER_CAPACITY` |
| insert 1,024 FE/t (`128 * 8`) | same | `ASSEMBLER_MAX_INSERT` |
| 128 FE a working tick | same `energyPerTick`; `calculateEnergyUsage` = 128 × 1 × (1/1) | `assembler_energy_usage()` |
| four inputs, one output, inventory 5 | `AssemblerBlockEntity.getSlotAssignments` → `InventorySlotAssignment(0, 4, 4, 1)`; `getInventorySize` | container: slots 0–3 in, 4 out |
| three cores at (0,0,1), (0,1,0), (0,1,1) | `AssemblerBlockEntity.getCorePositions` | `ASSEMBLER_CORE_OFFSETS` |
| three addon slots (0,0,-1), (0,0,2), (1,0,0) | `getAddonSlots` | `addon_slots` → the first machine with three |
| order-independent four-item match | `OritechRecipe.complexMatch` | `runtime::craft_plan` over the engine's `Ingredient::test` matrix |
| one item per ingredient, rotating start | `MachineBlockEntity.craftItem` | the same `craft_plan`, consumed one per named slot |
| the result must fit the one output slot | `canOutputRecipe` / `canAddToSlot` | `output_fits` |
| `time` ticks a craft | `checkCraftingFinished` = `progress >= time * speed` | `processing_ticks` |
| quality = the cores' average tier | `MultiblockMachineController.initMultiblock` | `Assembly::quality`, printed as a whole number |

### The recipe set — measured, not assumed

The brief named `assembler/motor`, `assembler/magnet`, `assembler/plating`, `platingiron` and
`platingnickel` as the five that resolve. **Three of those five do not**: the three `plating*` files
each take `#c:plates/plastic`, and this package has no plastic sheet and no plastic-plate tag — plastic
is the refinery → oil chain (`Slice 7` → *Deviations* 6). A recipe naming a tag with no values is
dropped at load, i.e. dead data. The artefact wins, so the carried set is the five files that really
resolve, and the brief's other three are recorded below among the 52:

| Recipe (carried) | Ingredients | Result | `time` |
|---|---|---|---|
| `assembler/motor` | `#c:ingots/nickel`, `#c:ingots/steel`, 2 × `oritech:magnetic_coil` | `oritech:motor` ×2 | 48 |
| `assembler/magnet` | `#c:ingots/steel`, 2 × `#c:ingots/nickel`, `#c:ingots/copper` | `oritech:magnetic_coil` ×6 | 48 |
| `assembler/blazerod` | 4 × `minecraft:blaze_powder` | `minecraft:blaze_rod` ×1 | 96 |
| `assembler/fireball` | `minecraft:gunpowder`, `minecraft:blaze_powder`, 2 × `#minecraft:coals` | `minecraft:fire_charge` ×4 | 96 |
| `assembler/shroomlight` | `#minecraft:logs`, 3 × `minecraft:glowstone` | `minecraft:shroomlight` ×1 | 96 |

The rule is slice 7's: a recipe is carried only when **its result and every ingredient resolve** — a
`minecraft:` id the engine has, an item this package declares, or a tag this package ships with
resolvable values — and none of its ingredients is an alternative list. Applied to all **57**
`data/oritech/recipe/assembler/*.json` it leaves these five; the other **52** are refused here, one
reason per family:

| Left, and why | Count | Files |
|---|---:|---|
| `#c:plates/plastic` — the refinery/oil chain is not carried (this includes the brief's `plating`, `platingiron`, `platingnickel`) | 13 | `plating{,,iron,nickel,carbon}`, `battery`, `batterybetter`, `processingunit`, `plutoniumpellet{basic,better,ult}`, `uranpellet{basic,better,ult}` |
| another mod's items and results (`geore:` shards, plus `oritech:enderic_compound` / `overcharged_crystal`) | 29 | `compat/geore/budding*.json` |
| the result belongs to a family this port does not carry | 7 | `amethystbud` (`budding_amethyst` is vanilla, but its two ingredients are the crystal chain), `claybeads`, `enderlens`, `fluxgate`, `ionthruster`, `reactorplatingalt`, `superconductor` |
| `#c:fuels/bio` — the biofuel chain (bio generator, composter) is not carried | 2 | `slime`, `solidbiofuel` |
| `#c:leathers` — a conventional tag this package does not ship and nothing else here uses | 1 | `book` |

Also carried, so the machine is obtainable without `/give` and its one non-plating-only ingredient has
a consumer: **`oritech:adamant_ingot`** (item model, texture, 26.3 definition and declaration) with the
jar's `crafting/alloy/adamant` (2 nickel + 2 diamond), and the assembler's own
`crafting/assembleralt` (3 copper + 2 crafters + 1 adamant + 2 motors + any `#oritech:plating`). Slice
7 left adamant out because nothing consumed it; the assembler does.

### What was added

- **`src/runtime.rs`** (pure, unit-tested): `ASSEMBLER_*` (capacity, insert, 128 FE a tick, four
  inputs, one output, three core offsets), `assembler_energy_usage`, `assembler_ticks`, `craft_plan`
  (the `complexMatch` + `craftItem` walk, with the rotating start so two stacks of one item drain
  evenly), `insert_slot` (`findLowestMatchingSlot`: the first empty slot, else the lowest matching
  stack), `AssemblerRecipe::parse` / `AssemblerError`, `Assembler` (on the shared `advance` step, so it
  cannot drift from the four machines already there) and the assembler's entry in `addon_slots`. Six
  new tests.
- **`src/support.rs`**: `ASSEMBLER`/`ASSEMBLER_TYPE`/`ASSEMBLER_RECIPE`, the container arm (five slots,
  four inputs, one output), the buffer arm (50,000 / 1,024 / 0), `ASSEMBLER_PROFILE`, `AssemblerSaved` +
  `assembler_state`/`store_assembler`, `tick_assembler` (assembly gate, recipe plan, output room,
  consume-then-grant, the chamber loop), the assembler recipe cache (`with_assembler_recipes`, all four
  ingredients resolved per file), `assembler_plan`, `assembler_accepts`, `assembler_input_slot`,
  `finish_assembler`, the readout `assembler_line`, and the assembler's arms in `info_line`,
  `set_energy` and `right_click`. **The multiblock facts became a list**: `Assembly.core` is now
  `Assembly.cores: Vec<[i32;3]>` (upstream's `connectedCores` is a list), `recheck_cores` disassembles
  when any core is gone, `try_assemble` requires every position, `place_core` fills the next missing
  one, and `core_view` prints one core as before and several joined with `+`. Three new tests.
- **`src/lib.rs`**: `AssemblerPart`, the sixth block-entity type, the `oritech:assembler` recipe type
  and its raw serializer.
- **Content**: `oritech:assembler_block` (authored single-variant blockstate and cube model, the jar's
  `models/assembler_block.png`, 26.3 item definition, block declaration copying `IRON_BLOCK` with
  `noOcclusion`, loot table, lang `Assembler`, machines tab, pickaxe/stone-tool tags),
  `oritech:adamant_ingot` and the seven recipes above. `assets/` + `data/` are now **248 files**
  (`tools/carry_content.py --check` → `248 files, 0 differ`).
- **`tools/parse_info.py`**: the assembler's line and its `in0`–`in3` fields (`INPUT` aliases `in0`, so
  `machine_holds` works on it). **`tools/e2e.sh`**: phases AO–AT, the two new ids in the `CONTROL=1`
  list and the loot phase, `SELFTEST_ASSEMBLER=1`. **`tools/craft_check.py`**: the adamant ingot and the
  assembler's own craft. **`tools/slice8-glue-counterfactual.py`** is the glue's fail-capability.
  `PLAN-slice8.md` is the slice's plan.

### Deviations (slice 8)

1. **The assembler's three cores are a list here, and the earlier machines keep their one.** Upstream's
   `connectedCores` is a `List<BlockPos>`; the port stored one offset because every machine before the
   assembler had one. `Assembly.cores` is the general shape now, the furnace/chiller/lava generator save
   and read a one-entry list, and their readout lines are byte-identical (`core oritech:machine_core_2
   quality 2`).
2. **The readout's quality for several cores is the whole-number average.** Upstream keeps a float
   `coreQuality`; the port prints an integer (one core: its own tier, exactly as before; three: the
   average rounded down). The field's semantics are upstream's.
3. **`book.json` is not carried** — `#c:leathers` is a conventional tag this package does not ship and
   nothing else here names, so shipping the tag for one recipe would be a declaration without a
   consumer. Recorded, not silently dropped.
4. **No GUI, no `lit` state, no GeckoLib render, no `ADDON_USED`** — the same recorded gaps as slices
   1–7. The assembler's three addon slots are scanned like every other machine's, and an addon there
   applies (unit-tested: 231 FE a tick and 33 ticks with a speed addon), but the game leg runs the base
   path only.
5. **The click is the harness's route into the four slots.** Upstream opens the machine's screen; here a
   right click with an ingredient puts it in `findLowestMatchingSlot`'s slot and refuses an item no
   loaded recipe names. `ctl` cannot reach a mod block entity's container (the 0.2.1 note), so the
   readout is the assertion.

### Verification (0.2.10)

Every Rust, package and in-game step ran in a `build-slot.sh` lease (`BUILD_LOCAL=1`,
`CARGO_INCREMENTAL=0`, no `--target-dir`); the launcher build is outside a slot (its own global lock).

| Step | Command | Result |
|---|---|---|
| runtime red | `cargo test --offline`, the new bodies `todo!()` | **98 passed, 6 failed** — every failure `panicked at src/runtime.rs:…: not yet implemented` (`slice8-test-red.log`) |
| runtime green | same | **104 passed**, 0 failed |
| glue counterfactual | five targeted mutations of the declarations/state/line/core table, then `cargo test --offline` | **104 passed, 4 failed**, one per pinned fact (the third glue test fails under two mutations); the file restored byte-identically (`slice8-glue-red-counterfactual.log`, `tools/slice8-glue-counterfactual.py`) |
| tests (green) | `cargo test --offline` | **108 passed**, 0 failed (`slice8-test-green.log` = `sdk-test.log`) |
| lints + format | `cargo fmt --check` + `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`slice8-clippy.log` = `sdk-clippy.log`) |
| `runtime.rs` slice-1 part | `head -333 src/runtime.rs \| sha256sum` before/after `rustfmt` | `74ee2dbc…f3b4` both times |
| package | `cargo horizon-mod build` twice, the artifact deleted between | **212,959 B**, sha256 `8c39bc526b3dbb0457d4c4f3ea71126214c3267acc51e2f328990a82b107bb6e`, `cmp` identical, **258 entries incl. `Cargo.lock`** (`slice8-build.log`, `slice8-build-second.log`) |
| registry check | `cargo horizon-mod check oritech.hmod` | `oritech 0.2.10 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)` / `212959 bytes … unsigned`, exit 0 (`sdk-check.log`) |
| fits the pin | `cargo horizon-mod fits oritech.hmod --build 0a875da` | `0a875da  made for`, exit 0 |
| fits **another** build | `… --build 0b14f8a` | `0b14f8a  fits`, exit 0 (the previous pin, so the check is not a tautology) |
| package gate | `python3 ports/tools/verify-sdk-package.py oritech` | **1/1** |
| content carry | `python3 tools/carry_content.py --check` | `248 files, 0 differ` |
| launcher build | `ports/tools/launcher-game.sh build oritech` (manifest 0.2.10 ⇒ a real recompile) | `Compiling the mods against the prebuilt game`; `native-0a875da-d3f24692b8d1`; `strings liboritech.so` shows `Assembler at `, `oritech:assembler` and `is not an ingredient of an assembling recipe`; the export carries all five `data/oritech/recipe/assembler/` files |
| e2e | `build-slot.sh run --step e2e -- bash ports/oritech/tools/e2e.sh` | **PASS** + `EXIT:0` (`e2e-slice8.log`) |
| e2e differential | `CONTROL=1` (the package-less build first) | **PASS** + `EXIT:0`; without this package there is no generator item, no motor, no **adamant ingot**, and the generator, furnace, core, chiller, lava generator, addon, control unit, plating and **assembler** ids all stay `minecraft:air` (`e2e-slice8-differential.log`) |
| e2e whole scenario on the package-less build | `GAME=$CONTROL_GAME …` | **EXIT:1** — `the generator did not place` (`e2e-slice8-control.log`) |
| fail-capability, slice 1 | `SELFTEST=1` | **EXIT:1** — `89 ticks spent 2848 FE, expected 2880` (`e2e-slice8-selftest.log`) |
| fail-capability, the assembler | `SELFTEST_ASSEMBLER=1` (the output count flipped to 3) | **EXIT:1** — `OUT0 is 'oritech:motor x2', expected 'oritech:motor x3'` (`e2e-slice8-selftest-assembler.log`) |
| log checker | `check-e2e-logs.py oritech-e2e --strict` | 37 logs, 37 ok, 0 bad |
| coverage | `check-coverage.py oritech` | exit 0, `missing_families=0 missing=0` |
| skills | `check-skills.py --notes ports/oritech` | PASS |

The delivered archive was rebuilt after `README.md` gained this slice's section: the archive the e2e ran
against (`19c28d50…`, 212,651 B) and the delivered one (`8c39bc52…`, 212,959 B) hold the **same 258
entries** and differ only in the packed `README.md` (`AGENTS.md`, `notes.md` and `tools/` are not packed
at all). The game compiles `src/`, `assets/`, `data/` and `horizon-mod.toml` from the tree and never
reads the archive, so the in-game evidence is the delivered code and content — the same note slice 6
recorded.

The assembler legs are fail-capable six ways: the **assembly gate** (a full grid and 1,280 FE with no
core do nothing), the **ten-tick arithmetic** (1,280 FE must be exactly ten of its ticks), the
**exact completion** (48 ticks must leave exactly 0 of 6,144), the **leftover** figure (a second craft
primed with 1,280 more spends exactly 6,144 and keeps 1,280), the **incomplete grid** (one coil short:
0 progress, `recipe none`, 10,000 FE untouched — the differential), and `SELFTEST_ASSEMBLER=1`. AS is a
within-scenario differential for the consumption rule (a slot of two steel pays one and keeps one), and
`CONTROL=1` proves the ids and the items are this package's.

### In-game transcript (quoted from `e2e-slice8.log`)

```
  info(0,100,12): Assembler at [0, 100, 12]: 0/50000 FE, assembled no core empty quality 0, progress 0 recipe none, in0 empty, in1 empty, in2 empty, in3 empty, out0 empty, addons none, t=9561
  four feeds, four slots: oritech:nickel_ingot x1, oritech:steel_ingot x1, oritech:magnetic_coil x1, oritech:magnetic_coil x1
  unassembled, with a full grid and 1280 FE: progress 0, recipe none, nothing made
  assemble click: {"ok":true,"block":"oritech:assembler_block"}
  info(0,100,12): Assembler at [0, 100, 12]: 0/50000 FE, assembled yes core oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3 quality 2, progress 10 recipe oritech:assembler/motor, in0 oritech:nickel_ingot x1, in1 oritech:steel_ingot x1, in2 oritech:magnetic_coil x1, in3 oritech:magnetic_coil x1, out0 empty, addons none, t=10084
  assembled with cores oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3 (average quality 2): 1,280 FE advanced the craft exactly 10 of 48 ticks
  info(0,100,12): Assembler at [0, 100, 12]: 0/50000 FE, assembled yes core oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3 quality 2, progress 0 recipe none, in0 empty, in1 empty, in2 empty, in3 empty, out0 oritech:motor x2, addons none, t=10214
  one motor craft: oritech:motor x2 from four items in 48 ticks for exactly 6144 FE, every input slot emptied
  a second craft added two motors and spent exactly 6144 FE: buffer 1280, out0 oritech:motor x4
  three of four ingredients: progress 0, recipe none, buffer still 10000 FE, out0 oritech:motor x4
  five items in four slots: oritech:motor x2, the steel slot kept its spare (oritech:steel_ingot x1), and the craft cost exactly 6144 FE
  oritech:magnetic_coil x6 in exactly 48 ticks for exactly 6144 FE
  minecraft:blaze_rod x1 in exactly 96 ticks for exactly 12288 FE
  minecraft:fire_charge x4 in exactly 96 ticks for exactly 12288 FE
  minecraft:shroomlight x1 in exactly 96 ticks for exactly 12288 FE
```

The motor arithmetic: the jar's `time: 48` at its own `energyPerTick: 128` is `48 × 128 = 6,144 FE`;
the mid-read lands ten ticks in with 0 FE left of the 1,280 primed, and the remaining 38 ticks cost
`38 × 128 = 4,864`, so the whole craft is 6,144. The other four recipes are 48 or 96 ticks at the same
rate: 6,144 / 12,288 FE, each asserted exactly, with every input slot emptied.

### Traps this slice hit (new to this port; the next one must know)

1. **An empty input slot wins over a matching stack.** `findLowestMatchingSlot` returns the first empty
   slot *before* it considers a partial stack of the same item, so four feeds of four items fill four
   slots and a second steel only merges when no slot is empty. The counterfactual leg (AS) was written
   from that rule after the first version asserted the merge into an empty grid and failed with
   `IN1 is 'oritech:steel_ingot x1'` — the assertion doing its job on the scenario, not the port.
2. **A crafting recipe's pattern is the authority, not its ingredient list.** The assembler's own craft
   was first written with three plating blocks because the `key` names `#oritech:plating`; the pattern
   `sbs` puts **two motors** in the corners and one plating in the middle, and the in-game craft
   refused the grid (`{"item": null}`) while every other case passed.
3. **`processing_ticks` rounds the f32's 2/3 up.** With a speed addon a 48-tick recipe becomes **33**
   ticks, not 32 (the 100-tick recipes round to 67, which hides it). The unit test pins 33.

### Changelog for 0.2.10 (append to the retained update PR, do not rewrite 0.2.9)

> **0.2.10 — the Assembler.** The mod's four-input machine: `oritech:assembler_block`, a controller
> plus **three** cores (east, above, both), a **50,000 FE** buffer taking **1,024** an insert and
> spending **128 FE a tick**, and the `oritech:assembler` recipe type — **five** of the jar's 57 files
> carried, the 52 that name plastic plates, `geore` shards, an unported result family, `#c:fuels/bio`
> or `#c:leathers` recorded with one reason each. One nickel + one steel + two coils become **two
> motors in 48 ticks for exactly 6,144 FE**; a slot holding a spare pays one item per ingredient and
> keeps the rest; a missing ingredient makes nothing and spends nothing. The block is craftable at a
> table (3 copper + 2 crafters + adamant + 2 motors + any plating), with **adamant** (2 nickel + 2
> diamond) carried as its one new item. The multiblock facts became a list (`Assembly.cores`), so the
> furnace/chiller/lava generator save and read a one-entry list and print the same lines as before.
> 19 crafting recipes now craft in a real table (the 17 from 0.2.9, adamant and the assembler).
> Package: 258 entries incl. `Cargo.lock`, **212,959 B**, sha256
> `8c39bc526b3dbb0457d4c4f3ea71126214c3267acc51e2f328990a82b107bb6e`; `check` and both `fits` exit 0;
> 108 tests; in game `PASS` + `EXIT:0`, control `EXIT:1`, `SELFTEST_ASSEMBLER=1` `EXIT:1`.

### What slice 8 covered, and by which phase

| Family | Status | Evidence |
|---|---|---|
| `oritech:assembler_block` | tested | AO (no core, full grid, nothing), AP (three cores, 48 ticks, 6,144 FE, `oritech:motor x2`), AQ (exactly 6,144 spent, 1,280 kept), AR (one coil short: nothing, no FE), AS (a stack of two steel pays one), AT (the four other recipes); W its loot table |
| `oritech:adamant_ingot` | tested | AM: 2 nickel + 2 diamonds → 1, ingredients consumed; the assembler's own craft takes one |
| `oritech:motor` | tested | AM (its crafting recipe), AP/AQ/AS (the assembler's `motor` recipe makes two), AT |
| `oritech:magnetic_coil` | tested | AM (craft), AT (`assembler/magnet` makes six) |
| `oritech:assembler/motor` | tested | AP (48 ticks, exactly 6,144 FE, two motors, four slots emptied) |
| `oritech:assembler/magnet` | tested | AT (48 ticks, exactly 6,144 FE, six coils) |
| `oritech:assembler/blazerod` | tested | AT (96 ticks, exactly 12,288 FE, one blaze rod) |
| `oritech:assembler/fireball` | tested | AT (96 ticks, exactly 12,288 FE, four fire charges) |
| `oritech:assembler/shroomlight` | tested | AT (96 ticks, exactly 12,288 FE, one shroomlight) |
| `oritech:crafting/assembleralt` | tested | AM: the assembler block crafts in a real table |
| `oritech:crafting/alloy/adamant` | tested | AM |
| `multiblock` | tested | AP: three cores at (0,0,1), (0,1,0), (0,1,1), one empty-hand click, `assembled yes core a+b+c quality 2` |
| `block_entity` | tested | the saved compound round-trip (unit) and the readout after every feed |
| `recipe:oritech:assembler` | not ported | the other 52 of the jar's 57 (see *The recipe set* above); the five that resolve are tested above |
| `*` | not ported | the remaining multiblocks (atomic forge, foundry, refinery, centrifuge, the accelerator ring, the reactor), the ore-processing chain and its dusts, the special addons, the augment stations, the jetpack, the pipes/network and the ores. Named one by one in the gap lists above |

`## Upstream defects fixed` (slice 8): none found. The three `plating*` recipes' plastic plate is a
content dependency of a family this port does not carry, not a defect; the absent `c:leathers` tag is
recorded as a gap.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Slice 9 — the Centrifuge (`oritech:centrifuge_block`) and the Fluid Addon (0.2.11, 2026-11-23)

**Why this family**, from `notes.md`'s own gap list — *Deviations and gaps (slice 1)*, gap **13**,
verbatim: "Not carried: the powered furnace (a multiblock machine that needs its core assembled), the
assembler, atomic forge, foundry, refinery, centrifuge, cooler, the accelerator ring, the reactor, the
augment stations, the jetpack and equipment, the resource-node worldgen and the ores. All later
slices." The 0.2.10 report's `## Next slice` named it: **13 of the 52 refused assembler recipes** wait on
`#c:plates/plastic`, and the plastic chain starts at the centrifuge's carbon fibre. It is also the last
delivered-shape machine with **two recipe tables** — an item one and, behind the mod's own Fluid Addon,
a fluid one — so it exercises both the declared container and the declared tank on one block.

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape (a block entity, a declared container and FE buffer, a declared one-tank fluid store,
two custom recipe types, a tick, a one-core multiblock). No renderer, no GUI, no network, no dimension.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13, commit `4069b6d`)

| Value | Upstream | This port |
|---|---|---|
| capacity 10,000 FE | `OritechConfig.CentrifugeConfig.energyCapacity` (`init/OritechConfig.java:481`) | `CENTRIFUGE_CAPACITY` |
| insert 512 FE (`64 * 8`) | same `.maxEnergyInsertion` | `CENTRIFUGE_MAX_INSERT` |
| 64 FE a working tick | same `.energyPerTick`; `calculateEnergyUsage` = 64 × efficiency(1) × (1/speed(1)) | `centrifuge_energy_usage()` |
| tank 8 buckets | same `.tankSizeInBuckets` → `fluidContainer` | `CENTRIFUGE_TANK = 8_000` |
| one input, two outputs, inventory 3 | `getSlotAssignments` → `InventorySlotAssignment(0, 1, 1, 2)` | container: slot 0 in, 1–2 out |
| core at **(0, 1, 0)** | `getCorePositions` | `CENTRIFUGE_CORE_OFFSET` |
| addon slots (0,0,-1), (0,0,1) | `getAddonSlots` | `addon_slots` |
| the fluid table needs the Fluid Addon | `hasFluidAddon` → `getOwnRecipeType()` / `getFluidStorage` | `FLUID_ADDON` in a slot |
| 50 ticks, coal dust → carbon fibre | `data/oritech/recipe/centrifuge/carbon.json` | **50 × 64 = 3,200 FE** |
| 100 ticks, 250 mB water + dirt → clay | `centrifuge/fluid/clay.json` | **100 × 64 = 6,400 FE** |
| fluid recipes test the tank | `CentrifugeBlockEntity.recipeInputMatchesTank` | `centrifuge_can_run` + `tank_matches` |

### The carried chain — why `carbon` is not dead data

The jar's `c:dusts/coal` is a *dust*, not coal; without a producer `carbon.json` would be dead data.
The jar's own pulverizer file supplies it, and the core it feeds closes the loop:

| Step | File | In game |
|---|---|---|
| 1 | `pulverizer/coal.json`: `#minecraft:coals` → `oritech:coal_dust` (100 ticks, 32 FE/t) | phase O (the eighth case) |
| 2 | `centrifuge/carbon.json`: `c:dusts/coal` → `oritech:carbon_fibre_strands` (50 ticks, 64 FE/t) | phase CB |
| 3 | `crafting/core3.json`: 8 × `c:carbon_fibre` + redstone → `oritech:machine_core_3` | `craft_check.py` (AM) |
| 4 | `centrifuge/fluid/clay.json`: 250 mB water + `#minecraft:dirt` → `minecraft:clay` (100 ticks) | phases CC/CD |

New content: `oritech:centrifuge_block`, `oritech:machine_fluid_addon` (the eighth addon block),
`oritech:coal_dust`, `oritech:carbon_fibre_strands`, the `c:dusts/coal` and `c:carbon_fibre` tags, and
the four recipes above. `assets/` + `data/` are now **276 files** (`tools/carry_content.py --check` →
`276 files, 0 differ`), 25 blocks and 11 items.

### The recipe sweep — carried and refused, one reason per family

Slice 7's closure rule (`result and every ingredient resolve`), applied to every `centrifuge*/` file
(93 item + 49 fluid = 142; the jar's directories are `centrifuge/` and `centrifuge/fluid/`):

| Family | Files | Verdict | Why |
|---|---:|---|---|
| `centrifuge/carbon.json` | 1 | **carried** | `c:dusts/coal` is the pulverizer's own output; the result is the `c:carbon_fibre` `core3` takes |
| `centrifuge/fluid/clay.json` | 1 | **carried** | the only fluid file whose fluid (`minecraft:water`) and result both exist in the pack |
| other `centrifuge/*` | 43 | refused | 3 top-level + 5 clump need the mod's own items (gems, small dusts, `enderic_compound`, uranium, fluxite) with no consumer here; 15 `compat/*` name another mod; the rest are `c:clumps/*` with no clump item |
| other `centrifuge/fluid/*` | 48 | refused | 40 need the mod's own fluids (`oritech:still_*`) or another mod's; 8 need the mod's items (`polymer_resin`, `dubios_container`, clumps) or emit a fluid this package cannot declare |

That is **2 of 142** carried, and each of the two is crafted in game on both paths it declares.

### What was added

- **`src/runtime.rs`**: `CENTRIFUGE_*` (capacity, insert, 64 FE/tick, 8,000 mB tank, one input, two
  outputs, the core offset), `centrifuge_energy_usage`, `centrifuge_ticks`, `centrifuge_can_run` (the
  addon + tank rule), `centrifuge_output_fits` (two slots), `CentrifugeRecipe::parse` (optional
  `fluidInput`, a refused `fluidOutputs`) and `Centrifuge` on the shared `advance` step; `FLUID_ADDON`
  as the eighth `ADDON_BLOCKS` entry with neutral settings, `fluid` in the readout vocabulary and its
  slot pair. Eight new tests.
- **`src/support.rs`**: `CENTRIFUGE`/`CENTRIFUGE_TYPE`/`CENTRIFUGE_RECIPE`/`CENTRIFUGE_FLUID_RECIPE`,
  the container (1→2), buffer (10,000 / 512 / 0) and tank (8,000) arms, `CentrifugeSaved` with the tank
  in the game's `fluids` shape, `tick_centrifuge` (assembly gate, the Fluid Addon switch, the two
  tables, the chamber loop), the two parsed+resolved recipe tables, `find_centrifuge` /
  `find_centrifuge_fluid` / `centrifuge_accepts`, `finish_centrifuge` (input out, tank drained, each
  result into its own slot), `centrifuge_line`, and the `info_line`/`set_energy`/`right_click`/core/
  addon arms. Five new tests.
- **`src/lib.rs`**: `CentrifugePart`, the seventh block-entity type, both recipe types and their raw
  serializers.
- **Content**: the centrifuge block (texture, authored cube model/blockstate, item definition, block
  declaration, loot, lang, tab, tags), the Fluid Addon (the jar's block and item models with its `_off`
  texture, an authored one-variant blockstate, item definition, declaration, loot, lang), the two
  items, the two tags and the four recipes.
- **Tools**: `parse_info.py` learned the centrifuge line; `e2e.sh` gained phases CA–CE, the coal recipe
  in O, the Fluid Addon in AA/W/the control leg and `SELFTEST_CENTRIFUGE`; `craft_check.py` gained the
  carbon `core3`; `slice9-glue-counterfactual.py` is the glue's fail-capability; `PLAN-slice9.md`.

### Deviations (slice 9)

1. **The tank is declared even without the Fluid Addon.** `Registrar::block_fluids` is a
   registration-time declaration, so the block always has its 8,000 mB tank; upstream returns no
   storage until `hasFluidAddon`. The *behaviour* is upstream's: a fluid recipe runs only with the addon
   (phase CE), and a tank filled without one is ignored.
2. **The Fluid Addon is the eighth addon block, with neutral settings.** Upstream's
   `MachineAddonBlock(…, AddonSettings.getDefaultSettings()…)` is a switch, not a multiplier; the port
   reads it from the machine's own slot scan (`connected_addons`), the same design slice 5/6 use for the
   other addons (no `ADDON_USED` blockstate, no addon block entity).
3. **`fluidOutputs` are refused.** Most `centrifuge_fluid` files write a fluid (e.g. 100 mB
   `oritech:still_biofuel`). This package declares no fluid of its own and the port's tank has no output
   side, so such a recipe would consume its input and produce nothing; `CentrifugeRecipe::parse` refuses
   the file instead of loading it. The two carried files have no fluid output.
4. **Fluid-input tags never match** — `blocked(no-fluid-tag-lookup)`, the same gap slice 3 recorded:
   `tank_matches` refuses a `#tag` input because the pin has no fluid-tag query. None of the two carried
   files uses one.
5. **The fluid addon's own recipe is not carried** (it needs `oritech:fluid_pipe`, an unported item), so
   the addon is obtained with `/give` like six of the seven older addons.
6. **The coal recipe joins the pulverizer's carried set.** It is the `c:dusts/coal` producer the chain
   needs; the other 117 pulverizer files still need the ore-processing items (gap 6).
7. **`core3` and `core3alt` are both carried now.** Slice 7 carried the alt because carbon fibre did not
   exist; the carbon chain makes the canonical file real, and both are upstream's own recipes for the
   same core. No recipe was rewritten; only the ingredient form.
8. **No GUI, no `lit` state, no GeckoLib render** — the same recorded gaps as slices 1–8. The
   centrifuge's model is its own texture on a full cube.

### Verification (0.2.11)

Every Rust, package and in-game step ran in a `build-slot.sh` lease (`BUILD_LOCAL=1`,
`CARGO_INCREMENTAL=0`, no `--target-dir`); the launcher build is outside a slot (its own global lock).

| Step | Command | Result |
|---|---|---|
| runtime red | `cargo test --offline`, the new bodies `todo!()` | **109 passed, 8 failed** — every failure `panicked at src/runtime.rs:…: not yet implemented` (`slice9-test-red.log`); the numbers test passed at once (its constants are values) |
| glue counterfactual | six targeted mutations of the declarations/tank/state/line/core table, then `cargo test --offline centrifuge` | **10 passed, 3 failed**, one per mutated fact (the declarations test catches three of the six); the file restored byte-identically (`slice9-glue-red-counterfactual.log`) |
| tests (green) | `cargo test --offline` | **122 passed**, 0 failed (`slice9-test-green.log` = `sdk-test.log`, regenerated at 0.2.11) |
| lints + format | `cargo fmt --check` + `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`slice9-fmt.log`, `slice9-clippy.log`) |
| package | `cargo horizon-mod build` twice, the artifact deleted between | **233,718 B**, sha256 `0fedc97c45d0e388edef0d251f91f14543a9fe22ea70a74fec375d94d693c1eb`, `cmp` identical, **286 entries incl. `Cargo.lock`** (`slice9-build.log`) |
| registry check | `cargo horizon-mod check oritech.hmod` | `oritech 0.2.11 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)` / `233718 bytes … unsigned`, exit 0 |
| fits the pin | `cargo horizon-mod fits oritech.hmod --build 0a875da` | `0a875da  made for`, exit 0 |
| fits **another** build | `… --build 0b14f8a` | `0b14f8a  fits`, exit 0 (the previous pin, so the check is not a tautology) |
| package gate | `python3 ports/tools/verify-sdk-package.py oritech` | **1/1** |
| content carry | `python3 tools/carry_content.py --check` | `276 files, 0 differ` |
| launcher build | `ports/tools/launcher-game.sh build oritech` (manifest 0.2.11 ⇒ a real recompile) | `Compiling the mods against the prebuilt game`; `native-0a875da-0ad952ad006f`; `strings liboritech.so` shows `Centrifuge at `, `oritech:centrifuge_fluid`, `is not an ingredient of a centrifuging recipe`; the export reads `version = "0.2.11"` |
| e2e | `build-slot.sh run --step e2e -- bash ports/oritech/tools/e2e.sh` | **PASS** + `EXIT:0` (`e2e-slice9.log`) |
| e2e differential | `CONTROL=1` (the package-less build first) | **PASS** + `EXIT:0`; without this package there is no coal dust and no carbon fibre, and the centrifuge and Fluid Addon ids stay `minecraft:air` (`e2e-slice9-differential.log`) |
| e2e whole scenario on the package-less build | `GAME=$CONTROL_GAME …` | **EXIT:1** — `the generator did not place` (`e2e-slice9-control.log`) |
| fail-capability, slice 1 | `SELFTEST=1` | **EXIT:1** — `91 ticks spent 2912 FE, expected 2944` (`e2e-slice9-selftest.log`) |
| fail-capability, centrifuge | `SELFTEST_CENTRIFUGE=1` (the output count flipped to 2) | **EXIT:1** — `OUT0 is 'oritech:carbon_fibre_strands x1', expected 'oritech:carbon_fibre_strands x2'` (`e2e-slice9-selftest-centrifuge.log`) |
| log checker | `check-e2e-logs.py oritech-e2e --strict` | 42 logs, 42 ok, 0 bad |
| coverage | `check-coverage.py oritech` | exit 0, `missing_families=0 missing=0` |
| skills | `check-skills.py --notes ports/oritech` | PASS |

The centrifuge legs are fail-capable six ways: the **assembly gate** (coal dust and 5,000 FE with no
core do nothing), the **starved read** (assembled at 0 FE it spends nothing and says the recipe), the
**exact completion** (50 ticks must leave exactly 0 of 3,200), the **wrong ratio** (100 mB where the
recipe needs 250: no recipe, no FE), the **addon differential** (the same 250 mB and dirt without the
Fluid Addon make nothing), and `SELFTEST_CENTRIFUGE=1`, which flips the output count and exits 1.

The archive the e2e ran against (`0ee7fc4d…`, 233,443 B) and the delivered one (`0fedc97c…`,
233,718 B) hold the **same 286 entries** and differ only in the packed `README.md` and one doc comment
in `src/support.rs` (`notes.md`, `VALIDATION.md`, `CONTENT.md` and `tools/` are not packed). The game
compiles `src/`, `assets/`, `data/` and `horizon-mod.toml` from the tree and never reads the archive, so
the in-game evidence is the delivered code and content — the same note slices 6 and 8 recorded.

### In-game transcript (quoted from `e2e-slice9.log`)

```
  info(8,100,10): Centrifuge at [8, 100, 10]: 0/10000 FE, assembled no core empty quality 0, progress 0 recipe none, tank empty 0/8000 mB, input empty, out0 empty, out1 empty, addons none, t=12895
  info(8,100,10): Centrifuge at [8, 100, 10]: 5000/10000 FE, assembled no core empty quality 0, progress 0 recipe none, tank empty 0/8000 mB, input oritech:coal_dust x1, out0 empty, out1 empty, addons none, t=13030
  unassembled, with coal dust and 5,000 FE: progress 0, recipe none, 5000 FE kept, no carbon fibre
  info(8,100,10): Centrifuge at [8, 100, 10]: 0/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe oritech:centrifuge/carbon, tank empty 0/8000 mB, input oritech:coal_dust x1, out0 empty, out1 empty, addons none, t=13182
  assembled with core oritech:machine_core_2 quality 2: the starved machine spent nothing and holds oritech:centrifuge/carbon
  info(8,100,10): Centrifuge at [8, 100, 10]: 0/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe none, tank empty 0/8000 mB, input empty, out0 oritech:carbon_fibre_strands x1, out1 empty, addons none, t=13354
  one carbon craft: oritech:carbon_fibre_strands x1 from one coal dust in exactly 50 ticks for exactly 3200 FE, input emptied
  fluid(12,100,10): oritech:centrifuge_block at [12, 100, 10]: tank minecraft:water 100/8000 mB (asked 100, accepted 100)
  info(12,100,10): Centrifuge at [12, 100, 10]: 10000/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe none, tank minecraft:water 100/8000 mB, input minecraft:dirt x1, out0 empty, out1 empty, addons fluid, t=13618
  a tank of 100 mB (the recipe needs 250): progress 0, recipe none, buffer untouched at 10000 FE, dirt kept
  fluid(12,100,10): oritech:centrifuge_block at [12, 100, 10]: tank minecraft:water 250/8000 mB (asked 150, accepted 150)
  info(12,100,10): Centrifuge at [12, 100, 10]: 0/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 12 recipe oritech:centrifuge/fluid/clay, tank minecraft:water 250/8000 mB, input minecraft:dirt x1, out0 empty, out1 empty, addons fluid, t=13656
  320 FE advanced the fluid craft exactly 10 ticks (12 -> 22 of 100), tank still 250 mB
  info(12,100,10): Centrifuge at [12, 100, 10]: 0/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe none, tank empty 0/8000 mB, input empty, out0 minecraft:clay x1, out1 empty, addons fluid, t=13868
  from progress 22: 78 ticks spent exactly 4992 FE, minecraft:clay x1, tank emptied
  no Fluid Addon: progress 0, recipe none, buffer still 10000 FE, dirt and water kept, no clay
PASS: … an unassembled centrifuge with coal dust and 5,000 FE made no carbon fibre and spent nothing,
its core above assembled it and 50 ticks turned one coal dust into exactly one carbon fibre strand for
exactly 3,200 FE with the input emptied, a Fluid Addon and a tank of only 100 mB of water made no clay
and spent no FE (the recipe needs 250), the same machine with 250 mB made exactly one clay in 100 ticks
for exactly 6,400 FE and emptied its tank, and the same water and dirt without the Fluid Addon made
nothing
EXIT:0
```

The arithmetic: `carbon.json` is `time: 50` at 64 FE a tick = **3,200 FE**; `clay.json` is
`time: 100` = **6,400 FE**. The clay read sequence is `12 ticks` before the measurement + the `10`
measured + `78` to the end = 100 ticks, and `12 + 10 + 78 = 100`, `100 × 64 = 6,400`.

### What slice 9 covered, and by which phase

| Family | Status | Evidence / reason |
|---|---|---|
| `oritech:centrifuge_block` | tested | CA (no core), CB (core above, 50 ticks, 3,200 FE, one strand), CC (100 mB: wrong ratio), CD (250 mB: one clay, 6,400 FE), CE (no addon), **CF** (a full `out0`: 60 ticks with the input, `out0` and 5,000 FE unchanged), **CG** (the same machine with room: one strand for exactly 3,200 FE), **CH** (a full 8,000 mB tank and a full clay slot: dirt, tank and 10,000 FE unchanged), **CI** (with room: one clay, exactly 6,400 FE, the tank 8,000 → 7,750); W its loot table |
| `oritech:blocks/centrifuge_block` | tested | W rolls the carried loot table into the inventory |
| `oritech:machine_fluid_addon` | tested | AA places and reads it back; CC/CD/CE prove the switch; W its loot table |
| `oritech:blocks/machine_fluid_addon` | tested | W |
| `oritech:coal_dust` | tested | O: the pulverizer's `coal` recipe makes it (input consumed); CB feeds it to the centrifuge |
| `oritech:carbon_fibre_strands` | tested | CB's output; `craft_check.py`'s carbon `core3` takes eight of them |
| `oritech:centrifuge/carbon` | tested | CB: one coal dust → one strand in exactly 50 ticks for exactly 3,200 FE, input emptied; CF/CG: the same recipe takes nothing while the output slot is full and completes once it is emptied |
| `oritech:centrifuge/fluid/clay` | tested | CC (wrong ratio: no result, no FE), CD (exactly one clay in 100 ticks for exactly 6,400 FE, tank emptied), CH/CI (a full tank and a full clay slot take nothing; with room: one clay and exactly 250 mB drained) |
| `oritech:pulverizer/coal` | tested | O: `#minecraft:coals` → `oritech:coal_dust x1`, input consumed |
| `oritech:crafting/core3` | tested | `craft_check.py` AM: 8 carbon fibre + 1 redstone → 1 core 3, ingredients consumed |
| `multiblock` | tested | CB/CC/CE: one core above, the empty-hand click assembles; CE assembled without the addon |
| `block_entity` | tested | the saved buffer/core/tank round-trip (unit) and every readout above |
| `recipe:oritech:centrifuge` | not ported | the other 43 of the jar's 44: mod items with no consumer here (3 top-level + 5 clump), another mod (15 `compat/*`), or `c:clumps/*` with no clump item |
| `recipe:oritech:centrifuge_fluid` | not ported | the other 48 of the jar's 49: the mod's own fluids or another mod's (40), or the mod's items / a fluid output this package cannot store (8) |

### Traps this slice hit (new to this port; the next one must know)

1. **A recipe's file path is not its type.** `centrifuge/fluid/clay.json` is recipe id
   `oritech:centrifuge/fluid/clay` (the folder is `centrifuge/fluid/`), while its **type** is
   `oritech:centrifuge_fluid`. The first CD run asserted the type-shaped path and failed on the port's
   own correctly-resolved id; the scenario was fixed, not the port.
2. **The Fluid Addon sits in the (0,0,-1) slot, which blocks the north approach.** `place_addon` fills
   the first air slot (north), and `feed` stands two blocks north looking at the north face — the addon
   is in the line. The fluid phases click from the **south** (`feed_south`), whose slot is empty.
3. **A fluid craft starts the tick the tank reaches the recipe's amount.** The top-up therefore lands
   mid-operation; the phase drains the buffer, records `progress`, and primes `64 × (100 − progress)`,
   the chiller's phase-R pattern. Priming the whole 6,400 would leave FE behind.
4. **`setblock` of the same block keeps the block entity** (slice 6's trap): every phase clears its
   three positions to air before placing, so a stale assembly/tank cannot leak in.

`## Upstream defects fixed` (slice 9): none found. The `fluidOutputs` refusal and the always-declared
tank are recorded deviations (the pin cannot declare the mod's own fluids, and a declaration is
registration-time), not broken behaviour.

### Provenance (slice 9)

Repository `https://github.com/Rearth/Oritech`, tag **`v1.2.13`**, commit
**`4069b6dd14b05dfe0c80126618739b64054630ea`** (shallow clone, deleted after these findings). Files read
for behaviour only: `block/entity/processing/CentrifugeBlockEntity.java` (the two `getRecipe` paths,
`recipeInputMatchesTank`, `craftFluids`, `getSlotAssignments`, `getCorePositions`, `getAddonSlots`,
`hasFluidAddon`), `block/blocks/processing/CentrifugeBlock.java`, `init/OritechConfig.java`
(`CentrifugeConfig`: 10,000 / 512 / 64 / 8 buckets), `init/BlockContent.java`
(`MACHINE_FLUID_ADDON = new MachineAddonBlock(…, AddonSettings.getDefaultSettings()…)`),
`block/base/entity/MachineBlockEntity.java` (`craftItem`, `canOutputRecipe`, `checkCraftingFinished`,
`calculateEnergyUsage`) and the jar's `data/oritech/recipe/centrifuge/**` + `lang/en_us.json`. The jar
stays as licence evidence at `ports/_shared/licence-cache/oritech-neoforge-1.21.1-1.2.13.jar`.
Clean-room rewrite: no Java was copied or translated and no jar was decompiled.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Slice 10 — the Foundry (`oritech:foundry_block`), the two-input alloying multiblock (0.2.12, 2026-11-23)

**What decided it — measured before the slice.** Slice 9's next-slice proposed the **refinery** and
flagged the risk. The brief's rule was to read all 22 `data/oritech/recipe/refinery/**` files first and
take the refinery only if at least one file's **inputs and outputs** fully resolve in this package; if
none does, take the **foundry** instead and record the refinery blocked. Read all 22. **Zero resolve:**

| Family | Files | Why it cannot run here |
|---|---:|---|
| `carbonsheet.json` | 1 | input fluid `#c:naphtha` — a conventional tag **no mod in this pack declares**, and the pin has no fluid-tag query at all (`tank_matches` refuses a `#tag`, slices 3/9), so the tank can never match it |
| `oilbase`, `oilalt`, `biodiesel` | 3 | `#c:oil` / `#c:biofuel`, the same tag gap; `biodiesel` also needs `oritech:clay_catalyst_beads` |
| `heavyoil`, `lava`, `lavaalt`, `quartz`, `siliconwashing`, `rawsheol/*` (5), `compat/*` (7) | 18 | they take or make the mod's own `oritech:still_*` fluids — this package declares no fluid of its own and the tank has no output side, so a `fluidOutputs` recipe would consume its items and produce nothing; `rawsheol/*` also emit `oritech:*_clump` items that exist nowhere in the pack |

`lava.json` is the near miss: its **input** (`minecraft:lava`) resolves here, but its three
**outputs** are `oritech:still_steam`, `oritech:still_sulfuric_acid` and `oritech:still_sheol_fire`.
So the refinery is `blocked(fluid-whitelist: #c:naphtha)` and the slice is the **foundry** (29
item-only files) — the brief's own fallback, decided by the measurement, not by preference.

**Why this family, from the port's gap list** — *Deviations and gaps (slice 1)*, gap **13**, verbatim:
"Not carried: the powered furnace …, the assembler, atomic forge, foundry, refinery, centrifuge,
cooler, … All later slices." The foundry is the last delivered-shape machine whose tables are
item-only, and it gives the materials chain a second, machine-made route to steel/electrum/adamant
(which slice 7 could only get from a crafting table) plus the mod's cheap netherite alloy.

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape — a block entity, a declared container (2 in, 1 out), a declared FE buffer, one
custom recipe type, a tick, a three-core multiblock. No renderer, no GUI, no tank.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13, commit `4069b6d`)

| Value | Upstream | This port |
|---|---|---|
| capacity 50,000 FE | `OritechConfig.processingMachines.foundryData.energyCapacity` (`init/OritechConfig.java:359`) | `FOUNDRY_CAPACITY` |
| insert 1,024 FE (`128 * 8`) | same `.maxEnergyInsertion` | `FOUNDRY_MAX_INSERT` |
| 128 FE a working tick | same `.energyPerTick`; `calculateEnergyUsage` = 128 × eff(1) / speed(1) | `foundry_energy_usage()` |
| 2 inputs, 1 output, inventory 3 | `FoundryBlockEntity.getSlotAssignments` → `InventorySlotAssignment(0, 2, 2, 1)` | container: 0–1 in, 2 out |
| cores at (0,0,1), (0,1,0), (0,1,1) | `getCorePositions` | `FOUNDRY_CORE_OFFSETS` |
| addon slots (0,0,-1), (0,0,2) | `getAddonSlots` | `addon_slots` |
| order-free, count-based matching | `OritechRecipe.matches` → `complexMatch` | `craft_plan` over the two slots |
| 26 ticks, iron + coal dust → steel | `foundry/alloy/steel.json` | **26 × 128 = 3,328 FE** |
| 80 ticks, gold + redstone → electrum | `foundry/alloy/electrum.json` | **10,240 FE** |
| 80 ticks, diamond + nickel → adamant | `foundry/alloy/adamant.json` | **10,240 FE** |
| 80 ticks, gold + netherite scrap → netherite | `foundry/alloy/netherite.json` | **10,240 FE** |

### The recipe sweep — carried and refused, one reason per family

Slice 7's closure rule (*the result and every ingredient resolve*), applied to every
`data/oritech/recipe/foundry/**` file plus the block's own recipe:

| Family | Files | Verdict | Why |
|---|---:|---|---|
| `alloy/steel.json` | 1 | **carried** | `c:ingots/iron` + `c:dusts/coal` are tags this package ships with real values; steel is the motor's and the plating's input |
| `alloy/electrum.json` | 1 | **carried** | `c:ingots/gold` + `c:dusts/redstone`, both shipped; electrum is the chiller's and the lava generator's input |
| `alloy/adamant.json` | 1 | **carried** | `c:gems/diamond` + `c:ingots/nickel`, both shipped; adamant is the assembler's own ingredient |
| `alloy/netherite.json` | 1 | **carried** | one gold ingot + one vanilla `minecraft:netherite_scrap`; both sides vanilla |
| `crafting/foundry.json` | 1 | **carried** | the block's own recipe (cauldron + motor + 3 copper + 2 electrum): everything resolves here now — slice 7 left it because the machine did not exist |
| `alloy/{biosteel,duratium,energite}.json` | 3 | refused | inputs this package has no producer for (`oritech:raw_biopolymer`, `oritech:fluxite`, `c:ingots/platinum`) |
| `alloy/gem/*.json` | 5 | refused | `oritech:{copper,gold,iron,nickel,platinum}_gem` — ore-processing items no carried recipe makes |
| `alloy/compat/**` | 17 | refused | another mod's items (`create:`, `enderio:`, `enderio_endergy:`, `immersiveengineering:`, `irons_spellbooks:`, `mekanism:`) |

**5 of 30** carried, and each one is crafted or fed in game.

### What was added

- **`src/runtime.rs`**: `FOUNDRY_*` (capacity, insert, 128 FE/tick, two inputs, one output, three
  slots, the three core offsets), `foundry_energy_usage`, `foundry_ticks`, `FoundryError` +
  `FoundryRecipe::parse` (up to two ingredients, exactly one result, a positive `time`, and a refusal
  for a `fluidInput`/`fluidOutputs`), `Foundry` on the shared `advance` step, and the foundry's two
  addon slots. Nine new tests.
- **`src/support.rs`**: `FOUNDRY`/`FOUNDRY_TYPE`/`FOUNDRY_RECIPE`, `FOUNDRY_PROFILE`, the container
  (2→1) and buffer (50,000 / 1,024 / 0) arms, `FoundrySaved`/`foundry_state`/`store_foundry`,
  `tick_foundry`, the parsed+resolved table (`MultiResolved<T>` + `multi_table`, now shared with the
  assembler), `foundry_plan`/`foundry_accepts`/`foundry_input_slot`/`foundry_output_fits`/
  `finish_foundry`, `foundry_line`, and the `info_line`/`set_energy`/`right_click`/`core_offsets_for`
  arms. Seven new tests (the click-path pin and the recipe-type pin included).
- **`src/lib.rs`**: the `oritech:foundry` recipe type and its raw serializer, the block-entity type,
  `FoundryPart`.
- **Content**: the foundry block (the jar's texture on an authored `cube_all`, an authored blockstate
  — the jar's names the `machine_speed_addon` placeholder — item definition, declaration, loot table),
  the four alloys and the block's own recipe. `assets/` + `data/` are now **288 files**
  (`tools/carry_content.py --check` → `288 files, 0 differ`), 26 blocks and 10 items.
- **Tools**: `parse_info.py` learned the foundry line; `e2e.sh` gained phases FA–FE, the foundry's
  loot table in W and `SELFTEST_FOUNDRY`; `craft_check.py` gained the block's own recipe;
  `slice10-glue-counterfactual.py` is the glue's fail-capability; `PLAN-slice10.md`.

### Deviations (slice 10)

1. **A `fluidInput` / `fluidOutputs` in a foundry file is refused at parse time.** The machine declares
   no tank, so such a file would consume its items and produce nothing. None of the 29 jar files has
   one; the refusal keeps a future carry honest.
2. **No GUI, no `lit` state, no GeckoLib render** — the same recorded gaps as slices 1–9. The block is
   its own texture on a full cube.
3. **The three cores are matched but the quality does not change the craft.** Upstream's
   `coreQuality` multiplies the machine's stats through `AddonSettings`; this port stores the average
   (the readout prints it, and all three cores must be present to assemble) but the recipes' `time`
   and the 128 FE a tick are upstream's defaults, as on every other machine here.
4. **The foundry block's own recipe is carried now, not `/give`.** It was left in slice 7 only
   because the machine did not exist.
5. **The foundry is not in a creative tab by name** — it rides the existing machines tab (the block
   is a `BLOCKS` entry, so it joins `data/oritech/horizon/creative_tab/machines.json`).

### Verification (0.2.12)

Every Rust, package and in-game step ran in a `build-slot.sh` lease (`BUILD_LOCAL=1`,
`CARGO_INCREMENTAL=0`, no `--target-dir`); the launcher build is outside a slot (its own global lock).

| Step | Command | Result |
|---|---|---|
| runtime red | `cargo test --offline`, the new bodies `todo!()` | **126 passed, 5 failed** — every failure `panicked at src/runtime.rs:…: not yet implemented` or the addon-slot table, red first (`slice10-test-red.log`); the constants test and the three `craft_plan` tests passed at once (the constants are values and the matcher is slice 8's) |
| glue counterfactual | six targeted mutations of the declarations/buffer/tank/state/line/core table, then `cargo test --offline foundry` | **9 passed, 3 failed**, one per mutated fact (the declarations test catches three of the six); the file restored byte-identically (`sha256 6a79f38c…`, `slice10-glue-red-counterfactual.log`) |
| tests (green) | `cargo test --offline` | **138 passed**, 0 failed (`sdk-test.log`, regenerated at 0.2.12) |
| lints + format | `cargo fmt --check` + `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`slice10-fmt-clippy.log`) |
| package | `cargo horizon-mod build` twice, the artifact deleted between | **246,112 B**, sha256 `f2da80ce2a2e7487c473c7c561cd47aa2900d383c00b1bfe3059695585d1ec81`, `cmp` identical, **298 entries incl. `Cargo.lock`** (8,841 B, the launcher-resolved pin record — kept, not deleted) (`slice10-build.log`) |
| registry check | `cargo horizon-mod check oritech.hmod` | `oritech 0.2.12 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)` / `246112 bytes … unsigned`, exit 0 |
| fits the pin | `cargo horizon-mod fits oritech.hmod --build 0a875da` | `0a875da  made for`, exit 0 |
| fits **another** build | `… --build 0b14f8a` | `0b14f8a  fits`, exit 0 (the previous pin, so the check is not a tautology) |
| package gate | `python3 ports/tools/verify-sdk-package.py oritech` | **1/1** |
| content carry | `python3 tools/carry_content.py --check` | `288 files, 0 differ` |
| **recipe-type pin** | `cargo test --offline every_carried_recipe_type` with `register_recipe_type(support::FOUNDRY_RECIPE)` removed | **1 failed** — `src/lib.rs does not run register_recipe_type(support::FOUNDRY_RECIPE): its carried files stop the game at load` (`slice10-registration-counterfactual.log`); the test was added after the in-game run found the defect below |
| launcher build | `ports/tools/launcher-game.sh build oritech` (manifest 0.2.12 ⇒ a real recompile; the stale `native-0a875da-40c13c1713ad` version folder and its export were removed first) | `native-0a875da-9cd80bb5d51a`; `strings liboritech.so` shows `Foundry at `, `oritech:foundry`, `is not an ingredient of an alloying recipe` |
| e2e | `build-slot.sh run --step e2e -- bash ports/oritech/tools/e2e.sh` | **PASS** + `EXIT:0` (`e2e-slice10.log`) |
| e2e differential | `CONTROL=1` (the package-less build first) | **PASS** + `EXIT:0`; without this package there is no steel ingot and the foundry id stays `minecraft:air` (`e2e-slice10-differential.log`) |
| e2e whole scenario on the package-less build | `GAME=$CONTROL_GAME …` | **EXIT:1** — `the generator did not place` (`e2e-slice10-control.log`) |
| fail-capability, slice 1 | `SELFTEST=1` | **EXIT:1** — `91 ticks spent 2912 FE, expected 2944` (`e2e-slice10-selftest.log`) |
| fail-capability, foundry | `SELFTEST_FOUNDRY=1` (the output count flipped to 2) | **EXIT:1** — `OUT0 is 'oritech:steel_ingot x1', expected 'oritech:steel_ingot x2'` (`e2e-slice10-selftest-foundry.log`) |
| log checker | `check-e2e-logs.py oritech-e2e --strict` | 47 logs, 47 ok, 0 bad |
| coverage | `check-coverage.py oritech` | exit 0, `missing_families=0 missing=0` |
| skills | `check-skills.py --notes ports/oritech` | PASS |

**The defect the in-game leg found, and the test that now prevents it.** The first run of 0.2.12
crashed at load: `Horizon crashed: recipe data/oritech/recipe/foundry/alloy/adamant.json,
unregistered recipe serializer oritech:foundry` — the carried alloys name a recipe type the mod had
declared no serializer for. `cargo horizon-mod check`, both `fits` runs, the 137 unit tests and
`carry_content.py --check` were all green while the package could not open a world. The fix is two
lines in `src/lib.rs`; the pin is `every_carried_recipe_type_is_registered_by_the_mod`, which walks
every carried `oritech:` recipe type against the hand-written list **and** greps `src/lib.rs` for the
matching `register_recipe_type` + `register_raw_recipe_serializer` pair (whitespace-insensitive, since
rustfmt wraps the calls). It was watched failing with the registration removed
(`slice10-registration-counterfactual.log`). This is the third slice in a row where only the game was
the oracle for a load-time defect.

The archive the e2e ran against and the delivered one hold the **same 298 entries**; between the
launcher build and the final artifact only `README.md` changed, which the game never reads (it compiles
`src/`, `assets/`, `data/` and `horizon-mod.toml` from the tree, and `verify-sdk-package.py` confirms
every packed file is the tree's bytes) — the same note slices 6, 8 and 9 recorded.

The foundry legs are fail-capable five ways: the **assembly gate** (FA: a valid pair and 5,000 FE with
no core do nothing), the **wrong pair** (FC: two iron ingots make no alloy and spend nothing), the
**exact completion** (FD: 26 ticks must leave exactly 0 of 3,328), the **slot-order** rule (FD feeds
the pair in the opposite order to the file), and `SELFTEST_FOUNDRY=1`, which flips the count and exits 1.

### In-game transcript (quoted from `e2e-slice10.log`)

```
  info(4,100,14): Foundry at [4, 100, 14]: 0/50000 FE, assembled no core empty quality 0, progress 0 recipe none, in0 empty, in1 empty, out0 empty, addons none, t=14637
  info(4,100,14): Foundry at [4, 100, 14]: 0/50000 FE, assembled no core empty quality 0, progress 0 recipe none, in0 minecraft:iron_ingot x1, in1 oritech:coal_dust x1, out0 empty, addons none, t=14785
  info(4,100,14): Foundry at [4, 100, 14]: 5000/50000 FE, assembled no core empty quality 0, progress 0 recipe none, in0 minecraft:iron_ingot x1, in1 oritech:coal_dust x1, out0 empty, addons none, t=14865
  unassembled, with iron and coal dust and 5,000 FE: progress 0, recipe none, 5000 FE kept, no steel
  info(4,100,14): Foundry at [4, 100, 14]: 1672/50000 FE, assembled yes core oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3 quality 2, progress 0 recipe none, in0 empty, in1 empty, out0 oritech:steel_ingot x1, addons none, t=15139
  assembled with oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3 (quality 2)
  info(4,100,14): Foundry at [4, 100, 14]: 5000/50000 FE, assembled yes core oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3 quality 2, progress 0 recipe none, in0 minecraft:iron_ingot x1, in1 minecraft:iron_ingot x1, out0 empty, addons none, t=15479
  two iron ingots: progress 0, recipe none, buffer untouched at 5000 FE, no steel
  info(4,100,14): Foundry at [4, 100, 14]: 0/50000 FE, assembled yes core oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3 quality 2, progress 0 recipe oritech:foundry/alloy/steel, in0 oritech:coal_dust x1, in1 minecraft:iron_ingot x1, out0 empty, addons none, t=15107
  info(4,100,14): Foundry at [4, 100, 14]: 1536/50000 FE, assembled yes core oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3 quality 2, progress 14 recipe oritech:foundry/alloy/steel, in0 oritech:coal_dust x1, in1 minecraft:iron_ingot x1, out0 empty, addons none, t=15133
  primed: recipe oritech:foundry/alloy/steel, progress 14 of 26
  info(4,100,14): Foundry at [4, 100, 14]: 0/50000 FE, assembled yes core oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3 quality 2, progress 0 recipe none, in0 empty, in1 empty, out0 oritech:steel_ingot x1, addons none, t=15217
  one steel in exactly 26 ticks for exactly 3328 FE, both inputs emptied
  info(4,100,14): Foundry at [4, 100, 14]: 8448/50000 FE, assembled yes core oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3 quality 2, progress 14 recipe oritech:foundry/alloy/adamant, in0 minecraft:diamond x1, in1 oritech:nickel_ingot x1, out0 empty, addons none, t=15479
  info(4,100,14): Foundry at [4, 100, 14]: 0/50000 FE, assembled yes core oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3 quality 2, progress 0 recipe none, in0 empty, in1 empty, out0 oritech:adamant_ingot x1, addons none, t=15613
  oritech:adamant_ingot x1 in exactly 80 ticks for exactly 10240 FE
PASS: … a foundry with a valid pair and 5,000 FE but no core made nothing, its three cores assembled it
with their average quality, two iron ingots made no alloy and spent no FE, one coal dust and one iron
in the slots opposite the file's order became exactly one steel ingot in exactly 26 ticks for exactly
3,328 FE with both inputs emptied, and its adamant, electrum and netherite alloys each crafted their
declared output for exactly 10,240 FE, and every carried loot table rolled its own block
EXIT:0
```

The arithmetic: `steel.json` is `time: 26` at 128 FE a tick = **3,328 FE**, and the mid-craft read
shows `3,328 − 1,536 = 1,792 = 14 × 128`. `adamant.json` is `time: 80` = **10,240 FE**, and
`10,240 − 8,448 = 1,792 = 14 × 128` again. In FB the FA pair completed on assembly:
`5,000 − 1,672 = 3,328`, exactly one steel craft.

### What slice 10 covered, and by which phase

| Family | Status | Evidence / reason |
|---|---|---|
| `oritech:foundry_block` | tested | FA (no core, nothing), FB (three cores, quality 2), FC (wrong pair, no FE), FD (steel, 26 ticks, 3,328 FE), FE (three more alloys); W its loot table; AM its own craft |
| `oritech:blocks/foundry_block` | tested | W rolls the carried loot table into the inventory |
| `oritech:foundry/alloy/steel` | tested | FD: `oritech:steel_ingot x1`, 26 ticks, exactly 3,328 FE, both inputs emptied, recipe id asserted mid-craft |
| `oritech:foundry/alloy/adamant` | tested | FE: diamond + nickel → one adamant ingot, 80 ticks, exactly 10,240 FE |
| `oritech:foundry/alloy/electrum` | tested | FE: gold + redstone → one electrum ingot, 80 ticks, exactly 10,240 FE |
| `oritech:foundry/alloy/netherite` | tested | FE: gold + netherite scrap → one netherite ingot, 80 ticks, exactly 10,240 FE |
| `oritech:crafting/foundry` | tested | `craft_check.py` AM: cauldron + motor + 3 copper + 2 electrum → 1 foundry, ingredients consumed |
| `multiblock` | tested | FB: a core in the hand fills each of (0,0,1), (0,1,0), (0,1,1) and the empty-hand click assembles; FC/FD/FE re-assemble from the same cores |
| `block_entity` | tested | the saved buffer/progress/recipe/cores round-trip (unit `the_foundry_s_state_reads_back_from_the_compound_it_wrote`) and every readout above |
| `recipe:oritech:foundry` | not ported | the other 25 of the jar's 29: 17 `compat/*` (another mod), 5 `alloy/gem/*` (the mod's ore gems), `biosteel`/`duratium`/`energite` (raw biopolymer, platinum, fluxite) |
| `recipe:oritech:refinery` | blocked(fluid-whitelist: #c:naphtha) | all 22 measured, none resolves — the table above |

`## Upstream defects fixed` (slice 10): none found. The `fluidInput`/`fluidOutputs` refusal,
the always-declared three-core assembly and the unmodulated quality are recorded **deviations**
(the pin cannot store a fluid this package does not declare, and a declaration is
registration-time), not broken behaviour.

### Traps this slice hit (new to this port; the next one must know)

1. **A carried recipe type without a serializer is a hard startup crash, and nothing but the game
   sees it.** `check`, `fits`, `verify-sdk-package`, 137 unit tests and the carry check were green
   while the package could not open a world. Register the type *and* its raw serializer the moment a
   new `oritech:*` recipe folder is carried, and let
   `every_carried_recipe_type_is_registered_by_the_mod` be the pin.
2. **The click path is a table too.** `right_click` used to name its multiblocks in a chain of
   `name == FURNACE || …` comparisons, so a machine added to `core_offsets_for` and forgotten there
   would take no clicks at all (the foundry's first cut was exactly that). It now asks
   `core_offsets_for(&name).is_some()`, and
   `every_controller_the_click_path_claims_has_core_offsets_and_declarations` pins both tables.
   The lava generator has **no** `container` (its input is its tank), so that test asserts a
   container *or* a buffer, not both.
3. **The launcher reuses a build from `horizon-mod.toml` alone.** A source-only edit after a build
   with the same manifest is invisible: remove the `versions/native-*` folder and the
   `~/.cache/horizon-e2e/<pin>/<mod>` export, or the run tests the previous `.so` (slice 9's trap,
   hit again here — `--rebuild` is parsed but not honoured).
4. **A fresh controller is the cheap way to clear a machine.** `setblock <pos> air` then the block
   again gives an empty entity, and the cores stay in the world, so an empty-hand click re-assembles
   it: every foundry case starts that way and cannot inherit a stale slot, buffer or progress.
5. **The FA pair completes on assembly.** A machine assembled while holding a valid pair and FE
   starts crafting in the same tick — handy as evidence (it proved the rate a second way) but it
   means an "assembled" readout may already carry output; assert the *slots* you care about, not
   "empty after assembly".

### Provenance (slice 10)

Repository `https://github.com/Rearth/Oritech`, tag **`v1.2.13`**, commit
**`4069b6dd14b05dfe0c80126618739b64054630ea`** (shallow clone, deleted after these findings). Files
read for behaviour only: `block/entity/processing/FoundryBlockEntity.java` (slots, cores, addon
slots), `block/blocks/processing/FoundryBlock.java`, `init/OritechConfig.java`
(`foundryData`: 50,000 / 1,024 / 128), `block/base/entity/MachineBlockEntity.java`
(`craftItem`'s startOffset drain, `canOutputRecipe`, `checkCraftingFinished`, `calculateEnergyUsage`),
`init/recipes/OritechRecipe.java` (`matches` → `complexMatch`),
`util/MultiblockMachineController.java` (`initMultiblock`, `getNextMissingCore`, the average
quality), and the jar's `data/oritech/recipe/foundry/**` (all 29), `data/oritech/recipe/refinery/**`
(all 22, for the measurement) and `lang/en_us.json`. The jar stays as licence evidence at
`ports/_shared/licence-cache/oritech-neoforge-1.21.1-1.2.13.jar`. Clean-room rewrite: no Java was
copied or translated and no jar was decompiled.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Review fix — the centrifuge decides the whole completion before taking anything (0.2.13, 2026-11-23)

**The review** (`NikitaMGrimm`, on the centrifuge): *"The centrifuge can consume items and fluid
before confirming it can install the result. If 0.2.12 carries that path forward, validate the output
before consuming inputs and cover a recipe whose output cannot be installed."*

**What 0.2.12 actually did — measured, not assumed.** The consumption defect the review describes
**was not present**. `tick_centrifuge` gates the whole tick on the output before the machine advances
(`src/support.rs:1572`):

```rust
let work = recipe.as_ref().and_then(|recipe| {
    let outputs = centrifuge_outputs(&*host, items);
    centrifuge_output_fits(&recipe.results, centrifuge_output_refs(&outputs), |item| {
        max_stack(&*host, item)
    })
    .then_some(Work { id: &recipe.id, time: processing_ticks(recipe.time, speed) })
});
step = saved.machine.tick_with(work, cost);
```

`work == None` ⇒ `runtime::advance` resets the progress and clears the recipe, `Step::Finished` — the
only path to `finish_centrifuge` — is never reached, and the input slot and the tank are untouched. So
this section **does not claim a fix for a defect that was not there**; it adds the proof the review
asked for, and makes the guarantee structural.

**What this slice changes, and why.** The validation and the consumption lived in different functions,
and the consuming one (`finish_centrifuge`) checked only the *tank* (`centrifuge_can_run`) — the item
half was somebody else's job one call up, so a future caller could consume without validating. The
whole completion decision is now one pure function, `runtime::centrifuge_install`
(`src/runtime.rs:1752`): it answers `None` — take nothing — unless the input exists,
`centrifuge_can_run` holds (the Fluid Addon and the tank's measure) **and**
`centrifuge_output_fits` holds for every result in its own slot; otherwise it returns the plan
(`input_left: Option<u32>`, `tank: TankAfter::{Untouched, Left(Option<i32>)}`).
`finish_centrifuge` (`src/support.rs:1654`) now only *applies* that plan, so "consume before
validating" is no longer expressible.

### TDD (red first)

| Step | Result | Log |
|---|---|---|
| `centrifuge_install` added with a `todo!()` body and the two tests, `cargo test --offline centrifuge` | **13 passed, 2 failed** — both `panicked at src/runtime.rs:1760: not yet implemented` | `review0213-test-red.log` |
| the same, implemented | **141 passed**, 0 failed (sdk-test.log regenerated at 0.2.13) | `sdk-test.log` |
| counterfactual: the `centrifuge_output_fits` arm removed, `cargo test --offline centrifuge`, then the file restored | **13 passed, 2 failed** — exactly the two new tests, then `restored: True (ac9506c9…)` | `review0213-glue-red-counterfactual.log` |

The two tests are `a_centrifuge_with_a_full_output_slot_takes_neither_its_item_nor_its_fluid` (item
recipe, `out0` full of the result: `centrifuge_install` is `None`, and `Centrifuge::tick_with(None,
64)` leaves 3,200 FE unspent and the progress at 0) and
`a_fluid_centrifuge_recipe_keeps_its_full_tank_when_the_result_has_no_room` (fluid recipe, a **full**
8,000 mB tank, `out0` full: `None` — the dirt and the tank stay; with room the plan is
`TankAfter::Left(7,750)` and the input's last item leaves its slot).

### The harness control the leg needed: `/oritech slot`

An output slot had **no** route into it: the right click only fills an *input* slot
(`machine_input_slot`), and this pin's `ctl container` reads the engine's vanilla container map, which
a mod block entity is not in. `/oritech slot <pos> <slot> <count> <item>` (op 2) writes one slot
through the block entity's own `set_item_slot` — the same API the click uses — and answers what the
slot holds afterwards (`count` 0 empties it). It is the same harness-control family as
`/oritech energy` and `/oritech fluid`, and its line is pinned by
`the_slot_command_line_is_the_one_the_e2e_asserts`. The item is a greedy `text` for the `:`
reason slice 3 recorded for the fluid.

### In-game transcript (quoted from `e2e-review0213.log`)

```
  == CF: a full output slot blocks the craft: no coal dust and no FE are spent
  slot(30,100,10): oritech:centrifuge_block at [30, 100, 10]: slot 1 = oritech:carbon_fibre_strands x64 (asked 64).
  info(30,100,10): Centrifuge at [30, 100, 10]: 0/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe none, tank empty 0/8000 mB, input oritech:coal_dust x1, out0 oritech:carbon_fibre_strands x64, out1 empty, addons none, t=14551
  info(30,100,10): Centrifuge at [30, 100, 10]: 5000/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe none, tank empty 0/8000 mB, input oritech:coal_dust x1, out0 oritech:carbon_fibre_strands x64, out1 empty, addons none, t=14633
  a full out0: after 60 ticks (the craft is 50) the input is still oritech:coal_dust x1, out0 still oritech:carbon_fibre_strands x64, the buffer still 5000 FE, progress 0
  == CG: with room again the same recipe completes for exactly 3,200 FE
  slot(30,100,10): oritech:centrifuge_block at [30, 100, 10]: slot 1 = empty (asked 0).
  info(30,100,10): Centrifuge at [30, 100, 10]: 1800/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe none, tank empty 0/8000 mB, input empty, out0 oritech:carbon_fibre_strands x1, out1 empty, addons none, t=14741
  emptied out0: the coal dust became oritech:carbon_fibre_strands x1 in exactly 50 ticks, buffer 5000 -> 1800 FE (exactly 3200)
  == CH: a full tank and a full output slot: the fluid craft takes neither the dirt nor a millibucket
  slot(33,100,10): oritech:centrifuge_block at [33, 100, 10]: slot 1 = minecraft:clay x64 (asked 64).
  info(33,100,10): Centrifuge at [33, 100, 10]: 0/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe none, tank minecraft:water 8000/8000 mB, input minecraft:dirt x1, out0 minecraft:clay x64, out1 empty, addons fluid, t=14957
  info(33,100,10): Centrifuge at [33, 100, 10]: 10000/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe none, tank minecraft:water 8000/8000 mB, input minecraft:dirt x1, out0 minecraft:clay x64, out1 empty, addons fluid, t=15095
  a full 8000 mB tank and a full out0: after 120 ticks (the craft is 100) the dirt is still minecraft:dirt x1, the tank still 8000 mB, the buffer still 10000 FE
  == CI: with room again the clay completes for exactly 6,400 FE and the tank drains 250 mB
  slot(33,100,10): oritech:centrifuge_block at [33, 100, 10]: slot 1 = empty (asked 0).
  info(33,100,10): Centrifuge at [33, 100, 10]: 3600/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe none, tank minecraft:water 7750/8000 mB, input empty, out0 minecraft:clay x1, out1 empty, addons fluid, t=15281
  emptied out0: minecraft:clay x1 for exactly 6400 FE, the tank 8000 -> 7750 mB (250 drained)
EXIT:0
```

The phase is fail-capable three ways: the **buffer** (60 ticks at 64 FE a tick would have spent 3,840
and left 1,160), the **input** (a consumed coal dust would read `input empty`), and
`SELFTEST_CENTRIFUGE_ROOM=1`, which inverts the blocked assertion and exits 1
(`FAIL: OUT0 is 'oritech:carbon_fibre_strands x64', expected 'oritech:carbon_fibre_strands x1'`).
Its **differential is the same machine**: `CG`/`CI` empty `out0` and nothing else — same recipe, same
input, same FE, same tank — and the craft completes for exactly 3,200 / 6,400 FE.

### Verification (0.2.13)

Every Rust, package and in-game step ran in a `build-slot.sh` lease (`BUILD_LOCAL=1`,
`CARGO_INCREMENTAL=0`, no `--target-dir`); the launcher build is outside a slot (its own global lock).

| Step | Command | Result |
|---|---|---|
| runtime red | `cargo test --offline centrifuge`, `centrifuge_install` a `todo!()` | **13 passed, 2 failed** — `not yet implemented` (`review0213-test-red.log`) |
| counterfactual | the fit arm removed, `cargo test --offline centrifuge` | **13 passed, 2 failed**, the two new tests; restored `ac9506c9…` (`review0213-glue-red-counterfactual.log`, `tools/review0213-counterfactual.py`) |
| tests (green) | `cargo test --offline` | **141 passed**, 0 failed (`sdk-test.log`, regenerated at 0.2.13) |
| lints + format | `cargo fmt --check` + `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`review0213-fmt.log`, `review0213-clippy.log`) |
| package | `cargo horizon-mod build` twice, the artifact deleted between | **249,228 B**, sha256 `ffd3ee465c7af7b3665c82dccd3354aa05abc13f227a9e12c8ba0204cd6fc367`, `cmp` identical, **298 entries incl. `Cargo.lock`** (kept: it is the package's pin record) (`review0213-build.log`, `review0213-build-second.log`) |
| registry check | `cargo horizon-mod check oritech.hmod` | `oritech 0.2.13 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)` / `249228 bytes … unsigned`, exit 0 (`review0213-check-fits.log`) |
| fits the pin | `… fits --build 0a875da` | `0a875da  made for`, exit 0 |
| fits **another** build | `… fits --build 0b14f8a` | `0b14f8a  fits`, exit 0 (the previous pin, so the check is not a tautology) |
| package gate | `python3 ports/tools/verify-sdk-package.py oritech` | **1/1**, `package matches the tree` |
| recipe types | `python3 ports/tools/check-recipe-types.py oritech` | `oritech: ok` |
| launcher build | `ports/tools/launcher-game.sh build oritech` (manifest 0.2.13; the export was removed first, and no `native-*` tag carried this mod) | `native-0a875da-984c828c530c`; `strings liboritech.so` shows `centrifuge_install`, `Centrifuge at ` and `has no Oritech container.`; `native-mods.json` reads version `0.2.13` |
| e2e | `build-slot.sh run --step e2e -- bash ports/oritech/tools/e2e.sh` | **PASS** + `EXIT:0`, phases CF–CI included (`e2e-review0213.log`) |
| e2e differential | `CONTROL=1` (the package-less build first) | **PASS** + `EXIT:0`; without this package no generator item, motor, adamant ingot, coal dust, carbon fibre or steel ingot, and every block id stays `minecraft:air` (`e2e-review0213-differential.log`) |
| e2e whole scenario on the package-less build | `GAME=$CONTROL_GAME …` | **EXIT:1** — `the generator did not place` (`e2e-review0213-control.log`) |
| fail-capability, the new phase | `SELFTEST_CENTRIFUGE_ROOM=1` | **EXIT:1** — `OUT0 is 'oritech:carbon_fibre_strands x64', expected 'oritech:carbon_fibre_strands x1'` (`e2e-review0213-selftest-room.log`) |
| log checker | `python3 ports/tools/check-e2e-logs.py oritech-e2e --strict` | **51 logs, 51 ok, 0 bad** |
| coverage | `python3 ports/tools/check-coverage.py oritech` | exit 0, `missing_families=0 missing=0` |
| skills | `python3 ports/tools/check-skills.py --notes ports/oritech` | PASS |

The families this slice covers are the rows already listed in *What slice 9 covered, and by which
phase* — enlarged in place with **CF–CI** on `oritech:centrifuge_block`, both carried centrifuge
recipes and the `command` row — so a family is never declared twice.

`## Upstream defects fixed` (0.2.13): none found, and none claimed — the review's consumption defect
was not in 0.2.12, which this section reports instead of "fixing" it. Upstream's own order
(`canOutputRecipe` before `craftItem`) is what the port already kept; `centrifuge_install` only makes
it impossible to call the other way round.

Skills: superpowers/using-superpowers,systematic-debugging,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices

## 0.2.14 — the registry's R9: no registry dependency, no `Cargo.lock`, an in-tree JSON reader (2026-11-23)

**The rule reversal, stated once.** The registry's automated check now enforces **R9**: a package's
`Cargo.toml` may declare **only** the SDK path dependency
(`horizon-mod-api = { path = ".horizon/sdk/api/crates/horizon-mod-api" }`), may carry no build
script, no proc-macro and no `lib.path` other than `src/lib.rs`, may use only the tables
`[package]`, `[dependencies]`, `[lib]` and `[lints]`, and the archive must carry **no `Cargo.lock`**.
The campaign's earlier rule — "declare the dependency and pack its resolved lock" (*Migration* trap 1,
*The `Cargo.lock` correction* in 0.2.8, gap 2) — is **dead for publishing** and is superseded here:
a registry crate is refused outright, so there is no lock for it to describe. `serde_json = "1"` and
the packed `Cargo.lock` are gone; this list is the 0.2.14 package.

**What replaced `serde_json`: a flat, dependency-free reader in `src/json.rs`.** I chose the in-tree
reader over "move the parse into a content-generation tool" because the seven parsers read **engine
tables at run time**: `host.recipes_of_type(...)` hands back each loaded file's own JSON (the six
`oritech:*` types and, for the furnace, the game's `minecraft:smelting` table), and a generated table
would be stale after any datapack change or `/reload`. Nothing about the pin's recipe surface is
build-time known except the seven carried `oritech:pulverizer` files, and those share the same parser.

- `Value` is `Null | Bool | Number(i64) | Float(f64) | String | Array | Object(BTreeMap)` with the
  accessors the parsers use (`get`, `as_str`, `as_array`, `as_object`, `as_i64`, `as_u64`, `as_bool`,
  `is_string`, `is_null`, `is_array`), an `Index` that answers `null` for a missing member or index
  (never panics), `Display` (compact JSON, so the tests' failure messages still print the document),
  and the `PartialEq` impls the tests compare with.
- `Value::parse` **never fails loudly**: a truncated file, trailing bytes, a bad escape, a wrong
  literal or nesting past 64 answers `None`, which each parser maps to its own `Unreadable` error —
  the same refusal as before, now impossible to turn into a panic. Accessors default to `None`.
- `Eq` is implemented by hand for `Value` because `f64` has no `Eq`; the reader refuses a non-finite
  float, so the invariant holds (`-0.0 == 0.0`, which is what `f64`'s `PartialEq` says).
- The reader's type is named `JsonReader`, not `Reader`: `fits --build 0b14f8a` false-failed the first
  build (*"the type `wire::Reader` can no longer be built with a literal, and `src/json.rs:48` builds
  it"*) — the SDK's own `wire::Reader` changed between the two builds and the check matches a local
  type by name. The rename is the whole fix; both `fits` runs are green below.

**What changed, exactly.** The seven parse sites in `src/runtime.rs` now call
`Value::parse(json).ok_or(XError::Unreadable)?` instead of `serde_json::from_str`; `ingredient_json`,
every rule, number, error variant and message are unchanged. `src/support.rs`'s two data readers
(`carried_recipes`, `tag_values`) and its test literals go through the same type. `src/lib.rs` declares
`mod json;`. The only Cargo change is the dependency removal; `Cargo.toml` is `[package]` +
`[dependencies]` (the SDK path dep) and the version is **0.2.14**. `README.md` and `AGENTS.md` were
edited **before** the final build, because `README.md` ships inside the archive.

### TDD and the fail-capability of the reader

The replacement is infrastructure for seven parsers that already have sweeping tests, so the new
reader's own seven tests pin the rules the library gave us: a pulverizer file's members, a float
member not making the document unreadable, escapes and surrogate pairs, an absent member/index being
`null`, six kinds of malformed text being refused, nesting past the limit, and `Display` round-tripping.
They cannot fail vacuously: `tools/json-reader-counterfactual.py` plants two defects (accept trailing
text, leave `\uXXXX` undecoded) and the run goes red on exactly the two tests that should catch them.

| Step | Command | Result | Log |
|---|---|---|---|
| reader tests (green) | `cargo test --offline` | **148 passed**, 0 failed (141 before + 7 reader) | `sdk-test.log` |
| counterfactual | `python3 tools/json-reader-counterfactual.py` (two mutations, then restore) | **5 passed, 2 failed** — `a_malformed_document_is_refused_rather_than_trusted` (`"{\"a\": 1} trailing" is not JSON`) and `escapes_and_unicode_are_decoded` (`left: String("??") right: "é世"`); `restored: True (516d06ef…)` | `json-reader-counterfactual.log` |
| recipe sweep | the same run's `support::tests` | all five carried-data sweeps green: 22 engine recipes bare-form/resolvable, 5 assembler, 2 centrifuge, 4 foundry, every carried recipe type registered | `sdk-test.log` |

### Verification (0.2.14)

Every Rust, package and in-game step ran in a `build-slot.sh` lease (`BUILD_LOCAL=1`,
`CARGO_INCREMENTAL=0`, no `--target-dir`); the launcher build is outside a slot (its own global lock).

| Step | Command | Result |
|---|---|---|
| tests | `rm -f Cargo.lock && cargo test --offline` | **148 passed**, 0 failed (`sdk-test.log`, regenerated at 0.2.14) |
| format | `cargo fmt --check` | exit 0, empty diff (`json-reader-fmt.log`) |
| lints | `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`sdk-clippy.log`) |
| package | `rm -f Cargo.lock && cargo horizon-mod build` twice, the artifact deleted between | **251,902 B**, sha256 `50b53500b9827b6454b59861817157e78732c7e2a825dc19c080673c2017e335`, `cmp` identical, **298 entries, no `Cargo.lock`**, `src/json.rs` packed (`json-reader-build.log`, `json-reader-build-second.log`) |
| registry check | `cargo horizon-mod check oritech.hmod` | `oritech 0.2.14 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)` / `251902 bytes … unsigned`, exit 0 |
| fits the pin | `cargo horizon-mod fits oritech.hmod --build 0a875da` | `0a875da  made for`, exit 0 |
| fits **another** build | `cargo horizon-mod fits oritech.hmod --build 0b14f8a` | `0b14f8a  fits`, exit 0 (the previous pin, so the check is not a tautology) |
| package gate | `python3 ports/tools/verify-sdk-package.py oritech` | **1/1** — `package matches the tree`, `Cargo.toml tables R9 allows`, `SDK-only dependencies (R9)`, `no build script (R9)`, `[lib] is src/lib.rs and no proc-macro (R9)`, `no packed Cargo.lock`, 148 tests, 0 clippy warnings, `runtime byte-identical f8c7e629d53d` (`json-reader-verify-package.log`) |
| recipe types | `python3 ports/tools/check-recipe-types.py oritech` | `oritech: ok` (`json-reader-recipe-types.log`) |
| content carry | `python3 tools/carry_content.py --check` | `288 files, 0 differ` |
| launcher build | `ports/tools/launcher-game.sh build oritech` (manifest 0.2.14 ⇒ a real recompile; no `native-*` tag carried this mod) | **`Compiling oritech (1 of 1)`**, `native-0a875da-e5226e6e5cef`, export `horizon-mod.toml` reads `version = "0.2.14"` |
| e2e | `build-slot.sh run --step e2e -- bash ports/oritech/tools/e2e.sh` | **PASS** + `EXIT:0` (`e2e-json-reader.log`) |
| e2e differential | `CONTROL=1` (the package-less build first) | **PASS** + `EXIT:0`; without this package no generator item, motor, adamant ingot, coal dust, carbon fibre or steel ingot, and every block id stays `minecraft:air` (`e2e-json-reader-differential.log`) |
| e2e whole scenario on the package-less build | `GAME=$CONTROL_GAME …` | **EXIT:1** — `Unknown block type 'oritech:basic_generator_block'` (`e2e-json-reader-control.log`) |
| fail-capability | `SELFTEST=1` | **EXIT:1** — `FAIL: 90 ticks spent 2880 FE, expected 2912` (`e2e-json-reader-selftest.log`) |
| log checker | `check-e2e-logs.py oritech-e2e --strict` | **55 logs, 55 ok, 0 bad** (the 51 earlier legs untouched and still green) |
| coverage | `check-coverage.py oritech` | exit 0, `families=53 … missing_families=0 missing=0` |
| skills | `check-skills.py --notes ports/oritech` | PASS |

### In-game transcript (quoted from `e2e-json-reader.log`)

The reader is on the path of **every** carried recipe, so the standing leg is its regression test:
seven `oritech:pulverizer` recipes, two `oritech:cooler`, one `oritech:lava_generator`, five
`oritech:assembler`, two `oritech:centrifuge` (one fluid), four `oritech:foundry`, nineteen
`oritech:crafting/*` and one `minecraft:smelting` recipe all craft with their declared output, count
and consumed input.

```
  oritech:pulverizer/bone: minecraft:bone -> minecraft:bone_meal x6
  minecraft:netherite_ingot x1 in exactly 80 ticks for exactly 10240 FE
PASS: … bone became exactly 6 bone meal in exactly 100 ticks for exactly 3,200 FE, … every one of
the seven carried pulverizer recipes crafted with its input consumed, … all nineteen carried crafting
recipes crafted in a real table with their ingredients consumed, … one coal dust and one iron in the
slots opposite the file's order became exactly one steel ingot in exactly 26 ticks for exactly 3,328
FE with both inputs emptied …
EXIT:0
```

**What this slice does not do:** it adds no family and changes no number — the coverage table is the
same (0 missing). It removes a dependency, the lock, and the launcher lock step the dependency forced,
and it makes the parse panic-free. `src/runtime.rs`'s slice-1 **rules** are unchanged (the reader type
and seven call sites differ); this is the only edit to that file since the migration besides the slices
themselves.

`## Upstream defects fixed` (0.2.14): none — this is a packaging rule, not a mod behaviour.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Slice 11 — the Fragment Forge (`oritech:fragment_forge_block`), the "grinder" (0.2.15, 2026-11-24)

**Why this family**, from `notes.md`'s own gap list — *Deviations and gaps (slice 1)*, gap **13**,
verbatim: "Not carried: the powered furnace (a multiblock machine that needs its core assembled), the
assembler, atomic forge, foundry, refinery, centrifuge, cooler, the accelerator ring, the reactor, the
augment stations, the jetpack and equipment, the resource-node worldgen and the ores. All later
slices." The 0.2.14 report's `## Next slice` named it: it is the last item-only processing machine
and it closes the gap slice 7 left — the nickel ingot's only survival source was `/give`, because
the ore is worldgen the pin cannot register (`blocked(configured-feature-not-registered)`).

**Brief/artefact discrepancy, decided by the artefact.** The brief (and the 0.2.14 next-slice) calls
the block `oritech:grinder_block`. **There is no such block in the jar.** `oritech:grinder` is the
*recipe type*; `BlockContent.java:135` declares `FRAGMENT_FORGE_BLOCK`, the jar ships
`assets/oritech/blockstates/fragment_forge_block.json` and lang
`block.oritech.fragment_forge_block` = "Fragment Forge". Per the campaign rule "when a brief and the
artefact disagree, the artefact wins", the delivered block id is **`oritech:fragment_forge_block`**;
the recipe type is `oritech:grinder` and the machine is the Fragment Forge. This is a naming
correction, not a different feature.

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), machines shape — a
block entity, a declared 1-in/3-out container, a declared FE buffer, one custom recipe type, a tick,
a **seven-core** multiblock. No renderer, no GUI, no tank, no network.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13, commit `4069b6d`)

The brief names `UsageConfig`/`StorageConfig`; those classes do **not** exist in v1.2.13. The four
numbers live in the reusable `OritechConfig.BasicMachineConfig` (`:529-542`), instantiated at
`ProcessingMachines.fragmentForgeData` (`:348,361`):

| Value | Upstream file | This port |
|---|---|---|
| capacity **50,000 FE** | `fragmentForgeData.energyCapacity` (`OritechConfig.java:361`) | `GRINDER_CAPACITY` |
| insert **2,048 FE** (`256 * 8`) | same, `.maxEnergyInsertion` | `GRINDER_MAX_INSERT` |
| extract **0** | same, `.maxEnergyExtraction` | `battery(GRINDER)` |
| **256 FE a working tick** | same, `.energyPerTick`; `calculateEnergyUsage` = 256 × eff(1) × 1/speed(1) (`MachineBlockEntity.java:144-146`) | `grinder_energy_usage()` |
| 1 input, **3 outputs**, inventory 4 | `FragmentForgeBlockEntity.getSlotAssignments` → `InventorySlotAssignment(0, 1, 1, 3)` (`:130-151`) | container slots 0 in, 1–3 out |
| **seven cores** at (0,1,0),(0,0,1),(0,1,1),(1,0,1),(1,1,1),(1,0,0),(1,1,0) | `getCorePositions` (`:168-179`) | `GRINDER_CORE_OFFSETS` |
| five addon slots; yield addon doubles results after index 0 | `getAddonSlots`, `getCraftingResults` (`:109-127,182-191`) | not ported (no yield addon) |
| `combineSmallDusts` on completion | `craftItem` (`:102-106`) | not ported (no small-dust family) |
| 40 ticks, `#minecraft:iron_ores` → 2 raw iron + 1 raw nickel | `data/oritech/recipe/grinder/ore/iron.json` | carried; **40 × 256 = 10,240 FE** |
| nickel smelting `cookingtime: 200` → 100 ticks, 3,200 FE | `nickel_ingot_from_smelting_raw_nickel.json` (`minecraft:smelting`) | carried; powered furnace at 0.5 speed |

### The recipe sweep — 17 of 114 carried, one reason per family

Slice 7's closure rule (result and every ingredient resolve) applied to every `grinder/**` file:

| Recipe group | Files | Verdict | Why |
|---|---:|---|---|
| `blaze`, `bone`, `coal`, `coalore`, `diamondore`, `dripstone`, `glowstoneore`, `lapisore`, `netheritescrap`, `prismarine`, `quartzore`, `redstoneore`, `sand`, `string` | 14 | **carried** | vanilla in/vanilla out, or `oritech:coal_dust` (the pulverizer's own output) |
| `ore/{copper,gold,iron}` | 3 | **carried** | vanilla ore tags; the two byproducts are vanilla raw metals, iron's is `oritech:raw_nickel` (carried) |
| `ore/nickel` | 1 | `blocked(no-block-tag-lookup)` | needs `#c:ores/nickel` and this package ships no ore block; the ore is worldgen the pin cannot register |
| `ore/platinum`, `raw/*` (5), `smalldust/*` (5), `dust/*` (5), `recycle/*` (3), `adamant`, `biobasic`, `biosteel`, `duratium`, `electrum`, `energite`, `hay_block`, `packagedwheatbio`, `pearl_enderic`, `quartz`, `steel`, `stone_enderic`, `uranium*` (3) | 30 | not ported | their result or ingredient is an Oritech dust/clump/gem/item this package does not declare, or a `c:` tag with no values here |
| `dyes/*` (11), `gravel`, `red_sand`, `sand_from_sandstone` | 14 | not ported | conventional `c:` tags with no values here (`c:raw_materials/dyes/*`, `c:cobblestones`, `c:sandstone/*`) |
| `compat/*` | 53 | not ported | another mod's items (`ae2:`, `create:`, `mekanism:`, …) |

### What was added

- `src/runtime.rs`: `GRINDER_*` (50,000 / 2,048 / 256, 1 in, 3 out, seven cores),
  `grinder_energy_usage`, `grinder_ticks`, `grinder_output_fits`, `grinder_install` (the whole
  completion decided before anything is taken — the rule 0.2.13 made structural),
  `GrinderRecipe`/`GrinderError` (one ingredient, 1–3 results, fluid files refused) and `Grinder` on
  the shared `advance` step. Five new tests.
- `src/support.rs`: `GRINDER`/`GRINDER_TYPE`/`GRINDER_RECIPE`, the container (4/1/3), buffer
  (50,000 / 2,048 / 0) and core table arms, `GrinderSaved`/`grinder_state`/`store_grinder`/`GrinderView`,
  the parsed+resolved recipe cache, `find_grinder`/`grinder_accepts`, `finish_grinder`, `tick_grinder`
  (assembly gate, redstone gate, addon tick, chamber loop), the click/readout/energy arms, the
  `grinder_line` readout and the three-output blocking differential. Five new tests.
- `src/lib.rs`: `GrinderPart`, the ninth block-entity type, the `oritech:grinder` recipe type and
  raw serializer. `tools/parse_info.py` learned the `Fragment Forge` line and `OUT2`; `tools/e2e.sh`
  gained phases GA–GG; `PLAN-slice11.md`, `tools/slice11-glue-counterfactual.py`.
- Content: the Fragment Forge block (carried GeckoLib base texture, authored cube model/blockstate,
  item definition, block declaration copying `IRON_BLOCK` with `occludes: false`, loot, lang
  "Fragment Forge", tab, tool tags), the `oritech:raw_nickel` item (carried model/texture, authored
  definition/declaration/lang), 17 rewritten grinder recipes and the raw-nickel smelting recipe.
  `assets/` + `data/` are now **317 files** (`carry_content.py --check` → 317 files, 0 differ).

### Deviations (slice 11)

1. **The yield addon and its doubled byproducts are not ported.** Upstream's `MACHINE_YIELD_ADDON`
   doubles every result after index 0 (`getCraftingResults`); this package has no yield addon, so
   `ore/iron.json` makes 1 raw nickel, not 2. The byproduct count is the recipe file's own.
2. **Five addon slots are reduced to none.** Upstream's `getAddonSlots` lists five positions; this
   port's addon scan tops out at three (`MAX_ADDON_SLOTS`) and the grinder is not in that table, so
   no addon can be clicked into it. The base 256 FE/t figures are upstream's.
3. **`combineSmallDusts` is not ported** — there is no small-dust item family here.
4. **The block has no crafting recipe** — `crafting/crusher.json` needs `#c:plates/plastic` and
   `oritech:flux_gate`, neither of which exists here; obtained with `/give`, as with the other
   machines the chain cannot yet pay for.
5. **No GUI, no `lit` state, no GeckoLib render** — the same recorded gaps as slices 1–10.
6. **`ore/nickel` is `blocked(no-block-tag-lookup)`**; platinum still has no survival source.

### Verification (0.2.15)

Every Rust, package and in-game step ran in a `build-slot.sh` lease (`G10-oritech`, relative
`--port ports/oritech`; compile steps printed `build-slot: forwarding … to the remote runner` and
ran on `AdLf-PC`), `CARGO_INCREMENTAL=0`, no `BUILD_LOCAL=1`, no `--target-dir`.

| Step | Command | Result |
|---|---|---|
| runtime red | `cargo test --offline grinder` with the new bodies `todo!()` | **0 passed, 4 failed** — `panicked at src/runtime.rs:2222:9: not yet implemented: slice 11: parse an oritech:grinder recipe` (`slice11-test-red.log`) |
| glue fail-capability | four mutations of the declarations/buffer/core table/saved state, `cargo test --offline grinder`, file restored byte-identically (`sha256 450f9418…`) | **7 passed, 2 failed** (`slice11-glue-red-counterfactual.log`) |
| tests (green) | `rm -f Cargo.lock && cargo test --offline` | **158 passed**, 0 failed (`sdk-test.log`, regenerated at 0.2.15) |
| lints + format | `cargo fmt --check` + `cargo clippy --all-targets --offline -- -D warnings` | exit 0, **0 warnings** (`slice11-fmt-clippy.log`) |
| package | two `rm -f Cargo.lock && cargo horizon-mod build` runs, the artifact deleted between | **268,993 B**, sha256 `9357dc1224c55f646d4fd075fdc993eb84632f5cc5aa19c21ad8f1beb7c2091c`, `cmp` identical, **327 entries, no `Cargo.lock`** (`slice11-build.log`, `slice11-build-second.log`) |
| registry check | `cargo horizon-mod check oritech.hmod` | `oritech 0.2.15 (native-mod, format native-1/0a875da…/e59da90…, for 26.3)` / `268993 bytes … unsigned`, exit 0 (`slice11-check-fits.log`) |
| fits the pin | `… fits --build 0a875da` | `0a875da  made for`, exit 0 |
| fits **another** build | `… fits --build 0b14f8a` | `0b14f8a  fits`, exit 0 (the previous pin, so the check is not a tautology) |
| package gate | `python3 ports/tools/verify-sdk-package.py oritech` | **1/1** — `package matches the tree`, `no packed Cargo.lock`, 158 tests, 0 warnings (`slice11-verify-package.log`) |
| recipe types | `python3 ports/tools/check-recipe-types.py oritech` | `oritech: ok` (`slice11-recipe-types.log`) |
| content carry | `python3 tools/carry_content.py --check` | `317 files, 0 differ` |
| launcher build | `ports/tools/launcher-game.sh build oritech` (manifest 0.2.15 ⇒ a real recompile; no `native-*` tag carried this mod) | **`Compiling oritech (1 of 1)`**, `native-0a875da-803964e0898b`; `strings liboritech.so` shows `Fragment Forge at ` and `oritech:grinder`; export reads `version = "0.2.15"` (`slice11-launcher-build.log`) |
| e2e | `build-slot.sh run --step e2e -- bash ports/oritech/tools/e2e.sh` | **PASS** + `EXIT:0` (`e2e-slice11.log`) — `--offscreen`, so this leg stayed local |
| e2e differential | `CONTROL=1` (package-less build first) | **PASS** + `EXIT:0`; without this package there is no generator item, motor, adamant ingot, coal dust, carbon fibre, steel ingot or **raw nickel**, and every block id including the **Fragment Forge** stays `minecraft:air` (`e2e-slice11-differential.log`) |
| e2e whole scenario on the package-less build | `GAME=$CONTROL_GAME …` | **EXIT:1** — `the generator did not place` (`e2e-slice11-control.log`) |
| fail-capability, grinder | `SELFTEST_GRINDER=1` (byproduct count flipped to 2) | **EXIT:1** — `FAIL: OUT1 is 'oritech:raw_nickel x1', expected 'oritech:raw_nickel x2'` (`e2e-slice11-selftest-grinder.log`) |
| log checker | `check-e2e-logs.py oritech-e2e --strict` | **60 logs, 60 ok, 0 bad** (the 55 earlier legs untouched) |
| coverage | `check-coverage.py oritech` | exit 0, `missing_families=0 missing=0` |
| skills | `check-skills.py --notes ports/oritech` | PASS |

The first e2e run failed on GG's exact-FE assertion (`ENERGY is '2560', expected '0'`) because the
5,000 FE left from the blocked leg let the freed craft tick during the two chat round-trips; the
scenario now drains before emptying the slot (`e2e-slice11-first.log` keeps the red run).

### In-game transcript (quoted from `e2e-slice11.log`)

```
  unassembled, with iron ore and 5,000 FE: progress 0, recipe none, 5000 FE kept, no raw iron or nickel
  assembled with all seven cores (oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3+oritech:machine_core_4+oritech:machine_core_5+oritech:machine_core_6+oritech:machine_core_7), average quality 4
  info(20,100,18): Fragment Forge at [20, 100, 18]: 0/50000 FE, assembled yes core oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3+oritech:machine_core_4+oritech:machine_core_5+oritech:machine_core_6+oritech:machine_core_7 quality 4, progress 0 recipe none, input empty, out0 minecraft:raw_iron x2, out1 oritech:raw_nickel x1, out2 empty, addons none, t=18720
  one ore: 2 raw iron + 1 raw nickel in exactly 40 ticks for exactly 10240 FE, buffer 0
  cobblestone (no carried recipe): nothing made, no FE spent, buffer still 5000
  info(24,100,18): Powered Furnace at [24, 100, 18]: 0/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe none, input empty, out oritech:nickel_ingot x1, addons none, t=19392
  raw nickel -> one nickel ingot in exactly 100 ticks for exactly 3200 FE
  a full out1: after 60 ticks the ore, the full slot and all 5,000 FE are untouched
  with room again the same ore made 2 raw iron + 1 nickel for exactly 10240 FE
EXIT:0
```

The arithmetic: `grinder/ore/iron.json` is `time: 40` at 256 FE a tick = **10,240 FE**, all spent;
the nickel smelt is a 200-tick vanilla recipe at the powered furnace's 0.5 speed = 100 ticks × 32
FE = **3,200 FE**. The flywheel is fail-capable five ways: the no-core gate, the exact 10,240 with a
0 buffer, the cobblestone differential, the full-byproduct differential and `SELFTEST_GRINDER=1`.

### Coverage added by slice 11

| Family | Status | Evidence |
|---|---|---|
| `oritech:fragment_forge_block` | tested | GA (no core), GB (seven cores), GC (iron ore), GD (cobblestone), GF (16 recipes), GG (full out1) |
| `oritech:blocks/fragment_forge_block` | tested | W: the carried loot table rolls the block into the inventory |
| `oritech:raw_nickel` | tested | GC's byproduct, GE's furnace input, control leg's absent item |
| `oritech:nickel_ingot_from_smelting_raw_nickel` | tested | GE: 100 ticks, 3,200 FE, one ingot |
| `oritech:grinder/ore/iron` | tested | GC (2 raw iron + 1 raw nickel, 40 ticks, 10,240 FE), GG (blocked then free) |
| `oritech:grinder/blaze` | tested | GF: four blaze powder, 40 ticks, 1,024 FE |
| `oritech:grinder/bone` | tested | GF: eight bone meal, 40 ticks |
| `oritech:grinder/coal` | tested | GF: one coal dust, 40 ticks |
| `oritech:grinder/coalore` | tested | GF: three coal, 40 ticks |
| `oritech:grinder/diamondore` | tested | GF: two diamonds, 40 ticks |
| `oritech:grinder/dripstone` | tested | GF: four pointed dripstone, 120 ticks, 3,072 FE |
| `oritech:grinder/glowstoneore` | tested | GF: four glowstone dust, 40 ticks |
| `oritech:grinder/lapisore` | tested | GF: eight lapis lazuli, 40 ticks |
| `oritech:grinder/netheritescrap` | tested | GF: two netherite scrap, 40 ticks |
| `oritech:grinder/prismarine` | tested | GF: two prismarine crystals, 120 ticks |
| `oritech:grinder/quartzore` | tested | GF: three quartz, 40 ticks |
| `oritech:grinder/redstoneore` | tested | GF: twelve redstone, 40 ticks |
| `oritech:grinder/sand` | tested | GF: one sand, 120 ticks |
| `oritech:grinder/string` | tested | GF: four string, 40 ticks |
| `oritech:grinder/ore/copper` | tested | GF: 2 raw copper + 1 raw gold, 40 ticks, 10,240 FE |
| `oritech:grinder/ore/gold` | tested | GF: 2 raw gold + 1 raw copper, 40 ticks, 10,240 FE |
| `recipe:oritech:grinder` | not ported | the other 97 of 114; one reason per group in *The recipe sweep* above |
| `block_entity` | tested | the seven-core `Assembly` round-trip (unit) and GB's readout; every grinder case re-assembles from the same cores |
| `multiblock` | tested | GB: a core in the hand fills each of the seven positions, the empty-hand click assembles with quality 4 |

`## Upstream defects fixed` (slice 11): none found. The yield addon, `combineSmallDusts` and the
missing block recipe are recorded deviations (families this package does not carry), not defects.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Slice 12 — the Atomic Forge (`oritech:atomic_forge_block`), the charge-gated machine (0.2.16, 2026-11-24)

**Why this family**, from `notes.md`'s own gap list — *Deviations and gaps (slice 1)*, gap **13**,
verbatim: "Not carried: the powered furnace (a multiblock machine that needs its core assembled), the
assembler, atomic forge, foundry, refinery, centrifuge, cooler, the accelerator ring, the reactor, the
augment stations, the jetpack and equipment, the resource-node worldgen and the ores. All later
slices." The 0.2.15 report's `## Next slice` named it: it is the last machines-shaped entry that
exercises a mechanic none of the other machines use — a **buffer-full charge gate** rather than the
shared per-tick `advance`. Class + tier unchanged: class `content`, tier `deep` (`ports/ledger.csv`),
machines shape — a block entity, a declared 3-in/1-out container, a declared FE buffer, one custom
recipe type, an eight-core assembly, a tick. No renderer, no GUI, no tank, no network.

### The artefact decision — all 19 files read first

The brief's closure rule: carry only a recipe family whose result has a consumer in this package;
otherwise record `not ported(inert family)` and take the next resolvable one — never invent a use.
All 19 `data/oritech/recipe/atomicforge/**` files were read from the jar (not guessed from names):

| File(s) | Files | Verdict | Why |
|---|---:|---|---|
| `wafer.json` | 1 | **carried** | `c:carbon_fibre` + 2 × `c:silicon` → 1 `oritech:silicon_wafer`, `time: 5`; both tags have real values here and the wafer is a new declared item |
| `advcomputer.json` | 1 | `not ported(inert family)` | needs `oritech:processing_unit` (from `c:plates/plastic`, the blocked refinery/oil chain) — the wafer's only downstream consumer |
| `aicomputer.json`, `compensator.json`, `compensatoralt.json`, `duratium.json`, `prometheum.json` | 5 | `not ported(inert family)` | inputs are unported components: `duratium_ingot`, `advanced_computing_engine`, `super_ai_chip`, `unholy_intelligence`, `reinforced_carbon_sheet`, `overcharged_crystal`, `#c:ingots/platinum` |
| `reinfdeepslate.json` | 1 | `not ported(inert family)` | needs two `oritech:duratium_ingot`; its `minecraft:reinforced_deepslate` result has no consumer here |
| `urandust.json`, `urandustgem.json` | 2 | `not ported(inert family)` | `c:dusts/copper`, `c:raw_materials/uranium`, `c:dusts/uranium` have no values in this package |
| `dust/{copper,gold,iron,nickel,platinum}.json` | 5 | `not ported(inert family)` | each needs `oritech:<metal>_gem` + two `oritech:fluxite` — unported ore-chain items |
| `compat/mekanism/{advanced,basic,elite,ultimate}_control_circuit.json` | 4 | `not ported(inert family)` | another mod's results and `c:circuits/*` tags with no values here |

**The wafer's downstream is `blocked(plastic chain)`**, not an invented use: `advcomputer.json`
needs `processing_unit`, whose `assembler/processingunit.json` needs `c:plates/plastic`, behind the
refinery's `blocked(fluid-whitelist: #c:naphtha)`. The wafer is carried as the machine's proof of
behaviour and the end of this port's chain, exactly as the foundry's netherite ingot is an end item.
The block's own `crafting/atomicforge.json` needs plastic, `enderic_compound`, `flux_gate` and
`duratium_ingot`, none carried, so the block is obtained with `/give` like the other machines.

### The jar's numbers (v1.2.13 — the two files the brief named as authority)

The brief's earlier `UsageConfig`/`StorageConfig` names are **not** classes in v1.2.13 (the same
naming trap slice 11 recorded). Every number is read from `OritechConfig.java` and
`AtomicForgeBlockEntity.java` at tag `v1.2.13` / commit `4069b6dd`:

| Value | Upstream file | This port |
|---|---|---|
| default capacity **1,024 FE**, insert **0**, extract **0**, rate **1,024** | `OritechConfig.java`, `atomicForgeData = new BasicMachineConfig(b, "atomicForgeData", 1024, 0, 0, 1024)` | `ATOMIC_DEFAULT_CAPACITY`, `ATOMIC_MAX_INSERT`, `ATOMIC_RATE` |
| active capacity = `rate × time` = **5,120 FE** for the wafer | `AtomicForgeBlockEntity.getRecipe()`: `energyStorage.setCapacity(energyPerTick * recipe.getTime())` | `atomic_forge_charge(5)`, declared as the buffer's static capacity |
| gate: `capacity > 10 && amount >= capacity` | `AtomicForgeBlockEntity.hasEnoughEnergy()` | `atomic_forge_charged` |
| one tick at full charge spends **every** FE | `useEnergy()` (`amount = 0`), `checkCraftingFinished()` (`progress > 0`) | `AtomicForge::tick` → `Finished` |
| 3 inputs, 1 output, inventory 4 | `getSlotAssignments()` → `InventorySlotAssignment(0, 3, 3, 1)` | container 3/1, 4 slots |
| **8 cores** in a ring at y = 0 | `getCorePositions()` | `ATOMIC_CORE_OFFSETS` |
| no addon slots | `getAddonSlots()` → empty | addon view is always `none` |
| recipe type `oritech:atomic_forge` | `getOwnRecipeType()` | registered type + raw serializer |

### What was added

- `src/runtime.rs`: `ATOMIC_*` (1,024 default / 0 insert / 1,024 rate, 3 in / 1 out, eight offsets),
  `atomic_forge_charge`, `atomic_forge_charged`, `AtomicForgeRecipe`/`AtomicError` (three ingredients,
  one result, positive time, fluids refused) and `AtomicForge` with its **own** `tick` — the gate
  cannot be expressed by the shared `advance`, so no other machine's behaviour was touched. Seven
  new tests.
- `src/support.rs`: `ATOMIC`/`ATOMIC_RECIPE`/`ATOMIC_TYPE`, the 3/1 container, the 5,120 buffer,
  `AtomicSaved`/`atomic_state`/`store_atomic`/`AtomicView`, the cached three-ingredient table with
  `atomic_plan`/`atomic_accepts`, `atomic_output_fits`/`finish_atomic`, `tick_atomic` (eight-core
  assembly gate then the full-buffer gate), the click route, the `/oritech energy`/`info_line` arms,
  cache reset and `atomic_line`. Four new tests plus `tools/slice12-glue-counterfactual.py`.
- `src/lib.rs`: `AtomicPart`, the tenth block-entity type, the `oritech:atomic_forge` recipe type and
  raw serializer.
- Content: the Atomic Forge block (carried GeckoLib base texture, authored cube model/blockstate,
  item definition, block declaration, loot, lang "Atomic Forge", tab, tool tags), the `silicon_wafer`
  item (carried model/texture, authored definition/declaration/lang) and the bare-ingredient
  `atomicforge/wafer.json`. `assets/` + `data/` are now **329 files** (`carry_content.py --check` →
  329 files, 0 differ).
- Harness: `tools/parse_info.py` parses the `Atomic Forge` line; `tools/e2e.sh` gained phases AA–AE
  and the control/loot legs; `PLAN-slice12.md` is the plan.

### Deviations (slice 12)

1. **The active 5,120 FE capacity is static in the package.** Upstream resizes its storage for each
   recipe (`getRecipe()`); the SDK's `block_energy` declaration is per block, so the package declares
   the active value for its one carried recipe. The 1,024 config default is kept and tested, and the
   5,119 prime is the fail-capable assertion — a machine that charged only one tick's worth cannot
   fake the craft.
2. **Eight positions, only seven core types.** `getCorePositions()` lists eight offsets but
   `BlockContent` ships `machine_core_1..7`; the harness places a tier-2 core in the eighth slot, so
   the readout's average quality is 3 (integer division), not 4.
3. **The wafer has no downstream consumer here** — `blocked(plastic chain)`, recorded above. No
   advanced computing engine, super AI chip or compensator is invented.
4. **18 of 19 jar files are not ported** — the per-family table above is the closure record, not a
   silent omission. The 97 unresolveable grinder files and the refinery's 22 remain their own gaps.
5. **No GUI, no `lit` state, no GeckoLib render** — the same recorded gaps as slices 1–11. The
   Atomic Forge's addon list is empty upstream, so there is no addon deviation to declare here.
6. **The block has no crafting recipe** — `crafting/atomicforge.json` needs plastic, enderic
   compound, a flux gate and duratium; obtained with `/give`, as with the other machines.

`## Upstream defects fixed` (slice 12): none found. The gate is deliberate upstream behaviour.

### Verification (0.2.16)

Every Rust/package step ran in a `build-slot.sh` lease forwarded to `AdLf-PC`; the compile-forwarding
lines and every exit are in `VALIDATION.md`. The complete ladder is green: 168 tests, 0 warnings,
two `cmp`-identical 281,408 B builds, `check` + both `fits`, `verify-sdk-package` **1/1**,
`check-recipe-types` `oritech: ok`, `carry_content.py --check` 329/0.

### In-game transcript (quoted from `e2e-slice12-atomic.log`)

```
== AA: an unassembled Atomic Forge keeps a full charge and makes no wafer ==
  info(28,100,20): Atomic Forge at [28, 100, 20]: 5120/5120 FE, assembled no core empty quality 0, progress 0 recipe none, in0 oritech:carbon_fibre_strands x1, in1 oritech:silicon x2, in2 empty, out empty, addons none, t=24569
  unassembled with all three inputs and a full 5120 FE: no craft, buffer kept
== AB: eight cores in their own ring assemble it; quality is their average ==
  assembled with all eight core positions (oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3+oritech:machine_core_4+oritech:machine_core_5+oritech:machine_core_6+oritech:machine_core_7+oritech:machine_core_2), average quality 3
== AC: a full 5120 FE makes exactly one wafer and empties the buffer ==
  full buffer: 1 carbon fibre + 2 silicon -> 1 wafer, all 5120 FE spent
  (the completed line: 0/5120 FE, in0 empty, in1 empty, in2 empty, out oritech:silicon_wafer x1)
== AD: one FE less never fires the gate and takes nothing ==
  one FE short: after 60 ticks the inputs and all 5119 FE are untouched
== AE: a jar recipe whose result has no consumer here makes nothing ==
  deepslate (no carried recipe, its result has no consumer): no wafer, no input taken
PASS: an unassembled Atomic Forge kept a full charge and made nothing, eight core positions assembled it, a full 5120 FE made exactly one silicon wafer and spent every FE, one FE less left the inputs and all 5119 FE untouched, and a recipe whose result has no consumer here made nothing
EXIT:0
```

The leg is fail-capable four ways: the no-core gate (AA), the exact full charge (AC — a machine
that spent one FE less would leave the wafer unmade), the one-FE-short gate (AD), and the
no-consumer differential (AE). `SELFTEST=atomic` inverts AD and ends `EXIT:1` with
`FAIL: OUT0 is 'empty', expected 'oritech:silicon_wafer x1'`; the package-less differential ends
`PASS` + `EXIT:0` with every new id unknown. `check-e2e-logs.py oritech-e2e --strict` →
**65 logs, 65 ok, 0 bad**. The 60 earlier logs (including the grinder family) are untouched.

**One measured behaviour worth stating:** `checkCraftingFinished()` is `progress > 0`, so with a
full buffer the craft completes on the **first** tick — `time: 5` only sizes the 5,120 FE storage,
it is not a five-tick countdown. A harness that expected a mid-craft `recipe` field after the prime
was wrong; the port correctly shows the completed wafer and a zero buffer.

### Coverage added by slice 12

| Family | Status | Evidence |
|---|---|---|
| `oritech:atomic_forge_block` | tested | AA (no core), AB (eight positions, quality 3), AC (exact charge), AD (one FE short), AE (differential); given/looted in the full leg |
| `oritech:blocks/atomic_forge_block` | tested | W: the carried loot table rolls the block into the inventory |
| `oritech:silicon_wafer` | tested | AC's output, the item give/read in AE, and the control leg's absent id |
| `oritech:atomicforge/wafer` | tested | AC: 1 carbon fibre + 2 silicon → 1 wafer for exactly 5,120 FE, inputs emptied |
| `recipe:oritech:atomic_forge` | not ported | the other 18 of 19 jar files; one reason per family in *The artefact decision* above |
| `multiblock` | tested | AB: eight core positions in a ring, the empty-hand click assembles and the readout lists all eight |
| `block_entity` | tested | the eight-core `Assembly` round-trip (unit) and the 5,119 prime surviving a reload (unit) |

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Next slice

**Re-check the fluid gap first, then the augment stations.** The atomic forge closes the last
item-only processing machine whose tables resolve here, so the queue's blocking item is now the
**plastic/oil chain**: `#c:plates/plastic` has no values (`assembler/processingunit.json`), and the
refinery is `blocked(fluid-whitelist: #c:naphtha)` — two families (refinery, plastic) plus the
chiller's `snow` and the lava generator's `sheolfire` all wait on the same missing fluid-tag query.
At the next pin, first grep the SDK's `surface.json` for a **fluid-tag lookup** (`recipes_of_type`
with a tag ingredient, or a `native_fluid_tag`-shaped helper). If one exists, that is a re-verification
slice: replace the `tank_matches` `#tag` refusal, carry `refinery/carbonsheet.json` and the
`polymer_resin` chain, then assert in game that a `#c:naphtha` fluid input resolves into a real
carbon sheet (and that `snow`/`sheolfire` now run). If the gap persists, take the **augment stations**
(`oritech:simple_augment_station` / `advanced_augment_station`) — gap 13's next item-only machines,
`deep` tier and the **machines** shape, each a block entity with a container and an augment-insert
rule — and assert in game that inserting one augments a neighbouring machine's readout by the jar's
declared amount while the same machine unaugmented does not.

**Also still open, in order**: the **deep drill/resource nodes** and the **ores** themselves
(`blocked(configured-feature-not-registered)` — re-check at every pin before scheduling any ore-fed
family), the **jetpack and equipment**, and the **special addons** (the control unit's four
comparator modes, proxy, extender, combi, quarry, hunter, yield, silk touch, steam boiler, crop
filter). The Atomic Forge's 18 inert files and the wafer's plastic-gated downstream are recorded in
*Slice 12* above; they need the same fluid decision before they become live data.

## Augment stations — surface check, 0.2.17 attempt STOPPED: `blocked(no-augment-insertion-surface)`

Full measurement: `../_shared/evidence/oritech/augment-surface-check.md`. No code, no version bump
and no new package: the delivered artifact is still 0.2.16 (281,408 B,
`b9ff66e06ed671667cfe71b15c9ae8756527da74f13040ae034926e5f47c4b86`), `check` 0,
`0a875da  made for`, `0b14f8a  fits`. The fluid gap was checked first and is unchanged
(no `#c:plates/plastic` values, no fluid declaring `#c:naphtha`), so the plastic chain was not
attempted.

The brief's two named classes do not exist at v1.2.13 (`4069b6dd`): the three station blocks share
one `AugmentResearchStationBlockEntity`, a bare `MultiblockMachineController` with three cores at
`(0,0,1)/(0,1,1)/(0,1,0)` and **no inventory and no energy** (`getInventoryForMultiblock()` and
`getEnergyStorageForMultiblock()` both return `null`). The artefact's 29 augments are
`oritech:augment_data` recipes, not items; their `effect` declares a **player** attribute id and
amount (`minecraft:generic.armor` +4.0, `generic.movement_speed` +0.25, `player.block_break_speed`
+1.0, …), and install happens in a different multiblock (`oritech:augment_application_block`)
through `PlayerModifierScreenHandler`/`AugmentSelectionScreen`, a player `AttachmentApi`
attachment and `ModifierAugment.activate()`'s permanent `AttributeModifier`. The port has zero
`augment` hits in `src/`, no GUI/screen, and its 8-entry `ADDON_BLOCKS` addon system is a disjoint
system; the pin's `surface.json` has zero `augment` hits and no player-attribute-modifier helper.
So "inserting an augment into the station changes a neighbouring machine's parsed `/oritech info`
by the jar's declared amount" has no artefact referent — no insertion point, no augment item, and
no machine-readout amount — and implementing it would mean inventing an augment. Stopped as a
complete result; the next slice must re-check the augmentation surface at a new pin before any
equipment-family work.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Slice — fluid-tag resolution (2026-12-09, SDK 11cd443)

**The family:** the fluid gap the port recorded as `blocked(fluid-whitelist: #c:naphtha)` is
re-checked against the new pin, and the tag half of it is implemented: `tank_matches` no longer
refuses a `#tag` fluid input, it resolves it through the pin's own merged-tag query.

### The verdict: the pin answers the query, so the blocker is lifted

`grep -n fluid_tags ports/_shared/sdk/11cd443/surface.json` →

```
60179: "id": "method:DataLoadContext::fluid_tags"
75716: "id": "method:Tags::fluid_tags",
75719: "signature": "fn fluid_tags(&self, _: FluidKey) -> Option<Vec<TagKey>>",
```

and the same area carries the direct name-based form the glue actually calls:

```
72564: "signature": "fn fluid_in_tag(&self, _: &str, _: &str) -> Option<bool>",
81355: "id": "method:prelude::TagsHost::fluid_in_tag"
```

`TagsHost` is composed into `Host` (`horizon-mod-vocab/generated/mod_api_generated_host.rs:8`), so
every `host` the port already receives can ask. The trait's own doc: *"Whether `fluid` is in the
fluid tag `tag` (`FluidState.is(TagKey)`), over the merged fluid tags … An unknown tag is false."*

**So `tank_matches`'s old doc comment ("the pin's mod API has no fluid-tag lookup") was stale at
this pin, and the `blocked(fluid-whitelist)` reason no longer describes a missing API.**

### Manifest diff

| field | before | after |
|---|---|---|
| `version` (horizon-mod.toml) | 0.2.17 | **0.2.18** |
| `version` (Cargo.toml) | 0.2.16 | **0.2.18** |
| `[native] horizon` | 11cd4438f… (already re-cut) | unchanged |
| `.horizon/sdk/build` | — | `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` |

### What changed in the code

- `runtime.rs`: `FluidInput::tag()` (`#c:steam` → `c:steam`) and `tank_matches_where(tank, input,
  membership)` — a tag input asks `membership(fluid, tag)`, an id input still compares ids, amount
  is still required either way. `tank_matches` is now the no-service shorthand (`|_,_| false`), so
  a tag still cannot silently mean "any fluid" when no service is available.
- `support.rs`: the four re-checks that run with a host (`finish_cooler`'s chamber loop,
  `drain_tank`, and the two `find_cooler`/lavagen recipe picks keep the shorthand) now pass
  `|fluid, tag| host.fluid_in_tag(fluid, tag) == Some(true)`. `drain_tank` therefore gained a
  `host` parameter.
- Unit test `a_tag_fluid_input_resolves_through_the_pins_fluid_tag_query` pins the new rule, and the
  existing tank test was corrected (it asserted the old, now-lifted refusal).

### Gate lines

```
cargo test --offline          → test result: ok. 169 passed; 0 failed
cargo clippy --all-targets -- -D warnings → Finished (no warnings)
cargo fmt -- --check          → clean
cargo horizon-mod build       → Built ./target/horizon-mod/oritech.hmod
cargo horizon-mod check       → oritech 0.2.18 (native-mod, format native-1/11cd4438f…)
                                285329 bytes, SHA-256 31340a88079e03d19306c559e42b8ebe53e332a2cfa157874706b07b35fde3e1
cargo horizon-mod fits … --build 11cd443 → "11cd443  made for"
```

Delivered package: `ports/oritech/oritech.hmod`, **285,329 B**,
sha256 `31340a88079e03d19306c559e42b8ebe53e332a2cfa157874706b07b35fde3e1` (newer than the manifest).
The previous 281,408 B build (`b9ff66e0…`) was the stale `0a875da` package.

### In-game verdicts: NOT achieved

The default leg does **not** pass at this pin:

```
ports/tools/launcher-game.sh run oritech
→ FAIL: line 318: '"$CTL" --socket "$SOCK" "$@"' exited 1
→ EXIT:1                                  (evidence/oritech/repin-11cd443/e2e-default.log,
                                            e2e-default-r2.log — deterministic over two runs)
```

The failure is in phase **O** ("every carried pulverizer recipe…"), inside `feed()`'s
`ctl select 1` for the fifth machine (`minecraft:coal_ore` at `[36,100,0]`): phases A–N pass, four
feeds and their `/oritech energy` replies land, the fifth `setblock`/`tp`/`item replace` land, and
then the ctl wrapper exits 1. The game logs **no exception** (`grep -icE "exception|panic"` = 0),
and phase O touches only pulverizers — it never enters the tank path this slice changed — so this
is a harness-side failure at the new pin, not a regression of the tank rule. It is recorded, not
explained away; **the slice is therefore unverified in game and its status does not move.**

There is also no `SELFTEST=1` counterfactual for it, because the default leg never reaches the
phases the selftest inverts.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:cooler/*` (tag half) | **rule implemented, not in-game tested** | `a_tag_fluid_input_resolves_through_the_pins_fluid_tag_query` (unit) |
| `recipe:oritech:refinery` | **still `blocked`**, new reason: the tag now *resolves*, but no fluid in this pack declares `#c:naphtha`/`#c:oil`/`#c:biofuel`, so the query answers an empty member list (a **data** gap, not an API gap) and the 18 `oritech:still_*` files remain a fluid-*declaration* gap |
| `oritech:lavagen/lava` | `tested` (unchanged, slice 4 phases X/Y) — this slice adds no behaviour to it |
| `oritech:lavagen/sheolfire` | `blocked(fluid-declaration: oritech:still_sheol_fire)` — a bare fluid id, no tag query can help it |

**Nothing in this slice is `tested` in game.** The package above must not be published or recorded as
a ported version until the phase-O harness failure is fixed and both legs are green.

Skills: superpowers/using-superpowers,brainstorming,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Next slice

**Fix the phase-O harness failure, then re-run this slice's legs before anything else.** The gap line
is the new `e2e-default.log` / `e2e-default-r2.log` (`FAIL: line 318`), and the next slice is a
re-verification, not a new family: instrument `feed()` (or the `ctl` wrapper) so the failing
sub-command's own stderr reaches the log instead of being swallowed by `>/dev/null` and masked by
`on_error`'s `ctl logs` on an already-exited game, then re-run the default leg to `PASS`/`EXIT:0` and
its `SELFTEST=1` counterfactual to `FAIL`/`EXIT:1`.

The in-game assertion that proves this slice once the harness runs: place a chiller at a known
position, `ctl command "setblock … $COOLER"`, fill its tank with `minecraft:lava` through
`/oritech fluid`, then have it load the **tag form** of a carried recipe and assert with
`/oritech info` that `progress` advances and the tank drains — with a counterfactual that a tank of
`minecraft:water` against the same tag input stays at `progress 0` and drains nothing.

**After that, in order:** the `oritech:still_*` **fluid declaration** family
(`FluidsRegistrar::declare_fluid` / `declare_world_fluid` exist at this pin — the chiller's `snow`,
the lavagen's `sheolfire` and 18 refinery files all wait on it), then the augment/research-station
question (still `blocked(no-augment-insertion-surface)` — re-check at the next pin), then the deep
drill / resource nodes and the ores.

## Slice — phase-O harness fix and the fluid-tag proof in game (0.2.19, SDK 11cd443)

**The family:** the fluid-tag slice above's own `## Next slice` — fix the
phase-O harness failure, then prove the tag resolution in game. This section
supersedes that slice's "not in-game tested" verdict: both legs below ran on
the 0.2.19 bytes at pin `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be`.

### Root cause of the phase-O failure (measured)

The 0.2.18 default leg died deterministically at the fifth `feed()` of phase
O — `minecraft:coal_ore` at x=36, `FAIL: line 318`. With the instrumented
wrapper the failing call names itself in the red log
(`evidence/oritech/fluid-tag-e2e-red.log`):

```
ctl failed (1): /tmp/opencode/e2e-guard-oritech/horizon-ctl --socket /home/adlf/.cache/horizon-e2e/scratch/oritech-e2e.sock look-at-block 36 100 0 north
FAIL: line 534: 'return "$rc"' exited 1
```

`feed()` teleports the player to (36.5, 100, −2.5) and looks north at the
machine — but the arena floor was filled only for x −8..34
(`fill -8 99 -8 34 99 24 minecraft:stone`), so at x=36 there is no floor,
the player falls, and `look-at-block` exits 1. Feeds 1–4 (x=28..34) all
stand on the fill, which is why the failure was deterministic at the fifth
machine and at that call. horizon-ctl's error reply travels on stdout,
which the call sites discarded with `>/dev/null`; the ERR trap could
therefore only report the wrapper's own line 318, and `on_error`'s
`ctl logs` on the dying game masked it further.

Fix (harness only, `tools/e2e.sh`):

- `ctl()` captures stdout and stderr to scratch files, replays stdout to its
  stdout (callers parse it) and stderr to its stderr, and on failure dumps
  the captured stdout to stderr and names the invocation
  (`ctl failed (<rc>): … $*`).
- `on_error` records the exit status first and says when `ctl logs` is
  unavailable instead of masking the original failure.
- `feed()`/`feed_south()` no longer merge `interact`'s stderr into
  `/dev/null`.
- The arena floor/air fills now span x −8..48, covering phase O's machines
  at x = 28..42.

### The fluid-tag proof

`find_cooler` and `find_lavagen` still picked recipes with the no-service
shorthand `tank_matches` (a `#tag` input can never match it), even though
every re-check around them already used `tank_matches_where` with the host's
`fluid_in_tag`. Both picks now resolve tags through the host, like the
re-checks (`src/support.rs`, `find_cooler`/`find_lavagen`). The one carried
recipe put in tag form is the lava generator's:
`data/oritech/recipe/lavagen/lava.json` now reads `"fluid":
"#minecraft:lava"` (100 mB, 120 ticks, unchanged otherwise), produced by a
`tools/carry_content.py --check`-clean rewrite rule. Vanilla's
`minecraft:lava` fluid tag holds `minecraft:lava` and
`minecraft:flowing_lava`, so the tag form also accepts flowing lava in the
tank — the one recorded semantic widening versus the jar's bare id.

### In-game verdicts (0.2.19 bytes)

```
== O: every carried pulverizer recipe crafts and consumes its input ==
  oritech:pulverizer/coalore: minecraft:coal_ore -> minecraft:coal x2
== Y: a 100 mB lava burn is 120 ticks of exactly 64 FE each ==
  burning 79/120: 41 ticks made exactly 2624 FE, tank emptied at load (the carried recipe matched in tag form, #minecraft:lava)
  one lava burn: exactly 7680 FE in the buffer, tank empty, no recipe left
== Z2: a tank of water makes no FE (the wrong-fluid control) ==
  a tank of water: 0 FE after 200 ticks, still minecraft:water 1000, no recipe
PASS: …                                      (evidence/oritech/repin-11cd443/e2e-fluid-tag-default.log)
EXIT:0
SELFTEST=1 → FAIL: 91 ticks spent 2912 FE, expected 2944 → EXIT:1
                                             (evidence/oritech/repin-11cd443/e2e-fluid-tag-selftest.log)
```

The red leg (tag-form recipe on the pre-fix picks, instrumented harness) is
`evidence/oritech/repin-11cd443/e2e-fluid-tag-red.log` (`FAIL`/`EXIT:1` at
phase O's `look-at-block`, which is what exposed the floor gap before the
tag pick was ever reached).

### Ladder (pin 11cd443, all via `build-slot.sh`)

| Step | Result |
|---|---|
| `cargo test --offline` | 169 passed, 0 failed (`fluid-tag-test.log`) |
| `cargo fmt --check` + clippy `-D warnings` | exit 0 (`fluid-tag-clippy.log`) |
| `cargo horizon-mod build` | `Built ./target/horizon-mod/oritech.hmod` (`fluid-tag-package.log`) |
| `cargo horizon-mod check` / `fits --build 11cd443` | `oritech 0.2.19 (native-mod, format native-1/11cd4438f…)`; `11cd443  made for` (`fluid-tag-check.log`) |
| default e2e | PASS + `EXIT:0` (`e2e-fluid-tag-default.log`) |
| `SELFTEST=1` e2e | FAIL + `EXIT:1` (`e2e-fluid-tag-selftest.log`) |
| `python3 tools/carry_content.py --check` | `329 files, 0 differ` |

Package: `ports/oritech/oritech.hmod`, **283,036 B**, SHA-256
`b0d4291d9153f7e1c5ae49a62fd01b1fd12c5401a922ee9058b053aa4062523e`
(version 0.2.18 → 0.2.19 in `horizon-mod.toml` and `Cargo.toml`, because the
package bytes changed: the two recipe picks and the lavagen recipe's tag
form). Manifest pin unchanged at `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be`.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:lavagen/lava` (tag form `#minecraft:lava`) | **tested** | Y: burn advances to 120 ticks, tank drains its 100 mB at load, exactly 7,680 FE; Z2: water tank against the same tag input stays burn 0, tank unchanged |
| `oritech:cooler/*` tag pick | pick fixed; carried recipes stay id-form | unit `a_tag_fluid_input_resolves_through_the_pins_fluid_tag_query`; phase T still crafts obsidian from the id form |
| phase-O harness | fixed | O crafts all eight carried pulverizer recipes, x=36 included |
| `recipe:oritech:refinery` | still `blocked` (data gap, unchanged) | no fluid in this pack declares `#c:naphtha`/`#c:oil`/`#c:biofuel` |

Recorded remainder: `centrifuge_can_run`/`centrifuge_install` still use the
no-service `tank_matches` shorthand in the pure runtime, so a tag-form
centrifuge fluid recipe would not match there yet (the one carried fluid
recipe, `centrifuge/fluid/clay`, is id-form `minecraft:water`).

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.19)

> Fluid-tag resolution proven in game at pin `11cd443`: `find_cooler` and
> `find_lavagen` now pick recipes through the host's merged fluid-tag query
> (`fluid_in_tag`) instead of the no-tag shorthand, and the lava generator's
> carried recipe ships in tag form (`#minecraft:lava`, 100 mB / 120 ticks).
> In game: a lava tank advances the burn and drains at load (7,680 FE in
> 120 ticks), a water tank against the same tag input stays at burn 0 with
> the tank untouched. Also fixes the phase-O harness failure (arena floor
> ended at x=34 under phase O's x=36 machine; the ctl wrapper swallowed the
> failing call's stdout). Package 283,036 B, sha256
> `b0d4291d9153f7e1c5ae49a62fd01b1fd12c5401a922ee9058b053aa4062523e`.

## Next slice

**The `oritech:still_*` fluid-declaration family.** The gap line is the
coverage row above (`recipe:oritech:refinery` still `blocked`) and the
recorded fluids the jar's recipes name but this package cannot declare:
`oritech:still_steam` (cooler `snow`), `oritech:still_sheol_fire` (lavagen
`sheolfire`) and the refinery's 18 `oritech:still_*` files. At this pin
`FluidsRegistrar::declare_fluid` / `declare_world_fluid` exist (notes §next
above); declare the three fluids the carried recipes need, carry `snow` and
`sheolfire`, and assert in game that a chiller tank filled with
`oritech:still_steam` freezes its declared result while `minecraft:water`
against the same recipe stays at progress 0 — same shape as the lavagen
tag/water pair proven here. Small consistency item to fold in first if
wanted: thread `tank_matches_where` through `centrifuge_can_run`/
`centrifuge_install` so a tag-form centrifuge fluid recipe matches too.
After that, in order: the augment/research-station re-check at the next
pin, then the deep drill / resource nodes and the ores.

## Slice — the `still_*` fluid declarations (0.2.20, SDK 11cd443)

**The family:** the 0.2.19 slice's `## Next slice` — declare
`oritech:still_steam` (cooler `snow`) and `oritech:still_sheol_fire`
(lavagen `sheolfire`) at pin `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be`,
carry both recipes, and prove them in game. Plus the fold-in that slice
named: `tank_matches_where` threaded through the centrifuge's fluid rules.

### The jar's inventory (measured from the jar, not the name)

`ports/_shared/licence-cache/oritech-neoforge-1.21.1-1.2.13.jar` (5,184
entries) declares 17 `oritech:still_*` fluids (`fluid.oritech.still_*` lang
keys): biofuel, diesel, fuel, heavy_oil, mineral_slurry, molten_adamant,
molten_biosteel, molten_duratium, molten_energite, molten_fluxite, naphtha,
oil, sheol_fire, silicon_wash, steam, strange_matter, sulfuric_acid — each
with a `still_*_block` liquid block (blockstate model `minecraft:block/water`
for both carried here) and a `still_*_bucket` item, registered upstream by
`rearth/oritech/init/FluidContent.class` (jar entry list). The two this
slice carries:

| Recipe file | fluidInput | results | time | This port |
|---|---|---|---|---|
| `data/oritech/recipe/cooler/snow.json` | `oritech:still_steam`, **no amount** (the 1000 mB bucket default) | 3 × `minecraft:snow_block` | 200 | carried; 200 × 32 FE = **6,400 FE** |
| `data/oritech/recipe/lavagen/sheolfire.json` | `oritech:still_sheol_fire`, **100 mB** | — | 800 | carried; 800 × 64 FE = **51,200 FE** |

The other 15 still_* fluids stay undeclared: their consumers are the
refinery (18 files take or make them), the centrifuge fluid table's
`fluidOutputs`, and compat recipes of other mods — none carried here.
Upstream tags (jar `data/c/tags/fluid/`): `steam` and `gaseous` hold
`oritech:flowing_steam` + `oritech:still_steam`; `naphtha`/`oil`/`diesel`/
`biofuel` likewise hold their still_* fluid. No `c:steam` tag file is
carried: no carried recipe uses the tag form, and its `flowing_steam`
member does not exist in this package (see Deviations).

### Pin surfaces (grepped at `11cd443`, `ports/_shared/sdk/11cd443/crates/`)

- `FluidsRegistrar::declare_fluid(path)` — `horizon-mod-api/src/parts/fluids.rs:600`:
  declares a tank-only fluid key in the mod's own namespace (a foreign
  namespace or a duplicate is refused and recorded).
- `FluidsRegistrar::declare_world_fluid(path, WorldFluid)` — ibid. `:611`:
  additionally registers the source + `flowing_<path>` pair, flow rules and
  the bucket (`horizon-mod-vocab/src/world/world_fluid.rs`); the pin's own
  game test (`crates/horizon-client/src/game/interface/world_fluid_tests.rs`)
  proves placed/flowed/collected/saved world fluids.
- Tank insert/read for mod fluids: the declared `block_fluids` handler
  (`horizon:fluids`) answers `insert_any` for any fluid with a key — the
  route `/oritech fluid` and every pipe use; before this slice
  `host.fluid_key("oritech:still_steam")` resolved to nothing and the tank
  answered `accepted 0` (phases U/Y1 of 0.2.19).

**Choice:** `declare_fluid` (tank-only) for both — the shape the carried
recipes consume (tank input, drained on completion) and the pattern
`extended_industrialization` (its tank steam) and `industrialforegoing`
use at this pin. **Deviation:** the jar's world forms are not carried —
no `still_*_block` liquid blocks, no `still_*_bucket` items, no
`flowing_steam`. A player cannot place or bucket these fluids in this
package yet; the refinery that *makes* them is the slice that needs the
world forms (and a fluid-output side no tank here has).

### What changed

- `src/lib.rs` — `Hooks::register` declares both fluids from
  `support::declared_fluids()` (`still_sheol_fire`, `still_steam`).
- `src/support.rs` — `STILL_STEAM`/`STILL_SHEOL_FIRE`/`declared_fluids`
  (the declaration list the register loop and the tests share);
  `find_centrifuge_fluid` and `finish_centrifuge` now pass the host's
  `fluid_in_tag` through the new `*_where` rules (the fold-in).
- `src/runtime.rs` — `centrifuge_can_run_where`/`centrifuge_install_where`
  take the tag membership; the id-only names delegate with `|_,_| false`,
  so every existing centrifuge test is unchanged.
- Content (via `tools/carry_content.py`, `--check` 331 files 0 differ):
  `data/oritech/recipe/cooler/snow.json` and
  `data/oritech/recipe/lavagen/sheolfire.json`, the jar's files rewritten
  only in the empty ingredient list's bare form.
- `tools/e2e.sh` — phase **U2** (still_steam → 3 snow_block, exactly
  6,400 FE, tank drained; then water against the snow recipe on the same
  machine: progress 0, recipe none, 6,400 FE and 1000 mB kept), phase
  **Y1** rewritten (100 mB still_sheol_fire: burn 800 ticks, tank drained
  at load, exactly 51,200 FE on top of the lava burn's 7,680 — the harness
  then primes the generator back to 7,680 so Y2's arithmetic is unchanged),
  `SELFTEST_STILL=1` flips the snow craft's exact-FE assertion.
- Version 0.2.19 → **0.2.20** (`horizon-mod.toml`, `Cargo.toml`); the
  manifest description's stale refinery clause corrected.

### The water differential, stated honestly

Water does **not** stay at progress 0 on an empty chiller — phase S proves
it crafts ice. U2's water leg runs on the machine whose output slot holds
the snow the steam craft just made: water satisfies no snow input (pinned
in unit tests by `tank_matches_where` against the snow recipe's fluid) and
the ice result cannot install into a snow slot, so the machine stays at
progress 0 with its FE and tank untouched. That is the same-recipe
differential the brief asks for, in the only configuration where it is
meaningful; the unit rule is the part that isolates the fluid match.

### TDD

| Step | Result | Log |
|---|---|---|
| red: the two `*_where` bodies `todo!()`, `declared_fluids()` empty, snow/sheolfire files absent | **164 passed, 8 failed** — the 3 new tests plus the 5 centrifuge tests that delegate through them | `still-test-red.log` |
| green | **172 passed**, 0 failed | `still-test.log` |

### Ladder (pin 11cd443, via `ports/tools/build-slot.sh`)

| Step | Result |
|---|---|
| `cargo test --offline` | 172 passed (`still-test.log`) |
| `cargo fmt --check` + clippy `-D warnings` | exit 0 (`still-clippy.log`) |
| `cargo horizon-mod build` ×2 | identical bytes (`still-package.log`, `still-package-second.log`) |
| `cargo horizon-mod check` / `fits --build 11cd443` | exit 0: `oritech 0.2.20 (native-mod, format native-1/11cd4438f…)`; `11cd443  made for` (`still-check.log`; scoped local step, no slot — the previous slice's check lane) |
| `tools/carry_content.py --check` | 331 files, 0 differ |

Package: `ports/oritech/oritech.hmod`, **285,458 B**, SHA-256
`9fb7753e17944187e63e4d139b367f3b2c9b54a416b86d4a4572b79b41fe987d`
(two builds `cmp`-identical; the first build differed only by the
manifest-description correction above). No `Cargo.lock` packed; packed
`uses.json` records the `declare_fluid` surface.

### In-game verdicts (0.2.20 bytes)

```
== U2: 1000 mB of declared oritech:still_steam freezes 3 snow blocks; water against the snow recipe stays 0 ==
  still_steam -> minecraft:snow_block x3 in 200 ticks for exactly 6400 FE, tank empty
  water against the snow recipe: progress 0, 6400 FE kept, tank still minecraft:water 1000, out minecraft:snow_block x3
== Y1: 100 mB of declared oritech:still_sheol_fire burns 800 ticks ==
  burning sheol 784/800: 16 ticks made exactly 8704 FE in all, tank emptied at load
  one sheol burn: exactly 58880 FE in the buffer (7680 lava + 51200 sheol), tank empty
PASS: …                                      (evidence/oritech/still-e2e-default.log)
EXIT:0
SELFTEST_STILL=1 → FAIL: 200 ticks of still_steam needed exactly 6400 FE, so the
  buffer should hold 32, not 0 → EXIT:1       (evidence/oritech/still-e2e-selftest.log)
SELFTEST=1 → FAIL: 89 ticks spent 2848 FE, expected 2880 → EXIT:1
                                             (evidence/oritech/still-e2e-selftest1.log)
```

The fluid-tag legs of 0.2.19 stay green in the same run: phase Y's lava
burn makes exactly 7,680 FE in tag form `#minecraft:lava` (tank emptied
at load) and Z2's water tank makes 0 FE for 200 ticks. Two harness
hardening fixes from this slice's first runs (no behaviour change): the
arena now sets `do_mob_spawning false`, `time set day` and
`keep_inventory true` (a zombie killed the player mid-AM on the first
run), and FB's core clicks retry up to three times (a click raced the
player's fall from the tp under box load). The final PASS summary's two
stale refusal phrases were corrected in the script after the default
run; the behaviour lines above are quoted from that run's log, which is
the evidence on disk.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:cooler/snow` | tested (U2) | `still_steam -> minecraft:snow_block x3 in 200 ticks for exactly 6400 FE, tank empty`; water leg progress 0/6400 FE kept |
| `oritech:lavagen/sheolfire` | tested (Y1) | `one sheol burn: exactly 58880 FE in the buffer (7680 lava + 51200 sheol), tank empty` |
| `oritech:cooler/ice`, `oritech:cooler/obsidian`, `oritech:lavagen/lava` (tag form) | tested (unchanged) | S, T, Y/Z2 in the same run |
| centrifuge tag-form fluid input | rule threaded, no shipped tag-form file | unit `a_tag_fluid_centrifuge_recipe_resolves_through_the_tag_service`; the carried clay file is id-form |
| `recipe:oritech:refinery` | still `blocked(no-fluid-output-side)`: the other 15 still_* fluids undeclared and no tank here accepts a fluid output | jar inventory above |
| the other 15 `oritech:still_*` fluids (world blocks/buckets) | not ported | no carried consumer; the refinery slice's subject |

`## Upstream defects fixed` (0.2.20): none found. (Slice 3's notes said
the jar's `snow.json` input was `#c:steam`; the jar file itself names the
bare id `oritech:still_steam` — this slice follows the jar.)

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.20)

> The `still_*` fluid declarations: `oritech:still_steam` and
> `oritech:still_sheol_fire` are declared tank-only fluids, and the jar's
> two recipes that consume them are carried — a bucket of steam freezes
> into three snow blocks in the chiller (200 ticks, exactly 6,400 FE)
> while water against the snow recipe stays at progress 0, and 100 mB of
> sheol fire burns 800 ticks in the lava generator for exactly 51,200 FE.
> Also threads the fluid-tag service through the centrifuge's fluid rules.
> Package 285,458 B, sha256 `9fb7753e17944187e63e4d139b367f3b2c9b54a416b86d4a4572b79b41fe987d`.

## Next slice

**The refinery's fluid-output side, or the augment re-check — decide by
surface, in that order.** The gap line is the coverage row above
(`recipe:oritech:refinery blocked(no-fluid-output-side)`): 15 still_*
fluids remain undeclared and every refinery file *makes* fluid, which no
tank in this package can accept as output. First grep the pin for a
fluid-output declaration (a tank `outputs` side already exists in
`ModFluidTanks` — check whether a mod tick can *insert* a fluid into its
own tank through a host surface, and whether `declare_fluid` for the
remaining 15 plus `oritech:refinery` recipe type is enough for the
`refinery/lava.json` file: 1000 mB lava in, 4000 still_steam + 100
still_sulfuric_acid + 200 still_sheol_fire out). If the output side
exists, that slice is: declare the 15, carry `lava.json`, and assert in
game that a refinery tank fed `minecraft:lava` drains it and its output
tank holds exactly 4000/100/200 mB of the three fluids while an empty
tank makes nothing. If it does not, record `blocked(no-fluid-output-insert)`
per missing symbol and take the **augment/research-station surface
re-check** (still `blocked(no-augment-insertion-surface)` at the last
check) before the deep drill / ores.

## Slice — the Refinery's fluid-output side (0.2.21, SDK 11cd443)

**The family:** the 0.2.20 slice's `## Next slice` above, taken in its
stated order — surface first. Pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`, class
`content`, tier `deep`, machines shape (a block entity, a declared
container and FE buffer, four tanks, one custom recipe type, a tick, a
nine-core multiblock with two chamber modules). Full surface measurement:
`../_shared/evidence/oritech/refinery-surface-check.md` (re-measured in
this respawn: `surface.json` counts `fluid_in_tag` 6, `ModFluidTanks`
12, `block_fluids` 3, `declare_fluid` 2, `augment` 0).

### The surface verdict: present (no `blocked(no-fluid-output-insert)`)

- Tank direction exists: `ModFluidTanks` (`horizon-mod-vocab/src/item/
  containers.rs:224-232`) — `inputs` ("the tanks a fill may reach"),
  `outputs` ("the tanks a drain may take from"); declared through
  `Registrar::block_fluids`.
- The game's backend honours it: `fluid_tank_insert`
  (`horizon-client/src/game/blocks/machines/native_fluids.rs:350`, refuses
  unless the tank is in `inputs`) and `fluid_tank_extract` (`:412`,
  refuses unless in `outputs`).
- During a block entity's **own tick** the capability refuses its own
  position (`native_fluid_at`, `native_fluids.rs:184-196`: "The block
  entity is out of the world while it ticks"). The own-tick write surface
  is therefore the tick payload: the tank list lives in the saved
  compound under `fluids`, and this port already drains tank 0 that way
  (chiller/lava-generator/centrifuge, proven in game). Writing output
  entries into tanks 1–3 is the same write with the amount added; pipes
  and `/oritech fluid` then read them through the capability.
- Augment fallback, measured anyway: `grep -ri augment` over the pin SDK
  crates → **0 matches**; `surface.json` "augment" count 0. So
  `blocked(no-augment-insertion-surface)` stands unchanged (not needed:
  the refinery path was taken).

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13, commit `4069b6d`)

| Value | Upstream file | This port |
|---|---|---|
| capacity 50,000 FE, insert 512 (`64*8`), extract 0 | `OritechConfig.refineryData` (`init/OritechConfig.java:364`) | `REFINERY_CAPACITY` / `REFINERY_MAX_INSERT` |
| 64 FE a working tick | same config `.energyPerTick`; `calculateEnergyUsage` | `refinery_energy_usage()` |
| 1 input / 1 output item slot | `RefineryBlockEntity.getSlotAssignments` → `(0,1,1,1)` (`:259`) | `REFINERY_SLOTS` = 2 |
| input tank 8 buckets; output tank 8; module nodes 4 each | `ownStorage` (`:53`), `nodeA`/`nodeB` (`:55-57`) | `REFINERY_TANK_CAPACITIES` `[8000,8000,4000,4000]` |
| nine cores at (0,1,0),(0,0,-1),(0,1,-1),(1,0,-1),(1,1,-1),(1,0,0),(1,1,0),(2,0,-1),(2,1,-1) | `getCorePositions` (`:289-300`) | `REFINERY_CORE_OFFSETS` |
| module cores (five per chamber module) | `RefineryModuleBlockEntity.getCorePositions` | `REFINERY_MODULE_CORE_OFFSETS` |
| module scaling: 0 modules → first output doubled only; 1 → second doubled; 2 → all as written; item result ×2 only in the 0-module multi-output case | `calculateOutputFluids` (`:164-182`), `getItemOutputMultiplier` (`:184-187`) | `refinery_outputs` / `refinery_item_multiplier`, unit-pinned |
| lava: 1000 mB `minecraft:lava` (no amount → bucket default) → 4000 `still_steam` + 100 `still_sulfuric_acid` + 200 `still_sheol_fire`, `time` 80 | jar `data/oritech/recipe/refinery/lava.json` (read from the jar) | carried; 80 × 64 = **5,120 FE** |

### What was added

- `src/runtime.rs`: `REFINERY_*`, `refinery_energy_usage`, `refinery_ticks`,
  `refinery_outputs`/`refinery_item_multiplier` (the module scaling),
  `refinery_can_output`/`refinery_add_outputs` (whole-fluid fit, tank
  `i+1` per output), `RefineryRecipe`/`RefineryError` (one fluid input,
  up to three fluid outputs, ≤1 item ingredient, item results, positive
  time) and `Refinery` on the shared `advance` step. Five new tests.
- `src/support.rs`: the remaining **15 `still_*` fluids** declared
  tank-only (`declared_fluids()` now lists all 17), `REFINERY`/
  `REFINERY_MODULE`/`REFINERY_RECIPE`/`REFINERY_TYPE`, the four-tank
  declaration (`inputs=[0]`, `outputs=[1,2,3]` — the readout and pipes
  drain the outputs, nothing external fills them), `tanks_state`/
  `store_tanks` over the saved `fluids` list, `RefinerySaved`,
  `tick_refinery` (nine-core assembly gate, module count from assembled
  chamber modules, whole-output fit before any drain, drain-then-fill),
  the recipe cache/plan/click arms and `refinery_line`. Five new tests.
- `src/lib.rs`: `RefineryPart`, the `oritech:refinery` recipe type + raw
  serializer, the block (`oritech:refinery_block`) and chamber module
  block (`oritech:refinery_module_block`) with their declarations.
- Content (via `tools/carry_content.py`, `--check` → **346 files, 0
  differ**): both blocks (blockstates, models, textures, item
  definitions, block declarations, loot, lang, machines tab, tool tags)
  and `data/oritech/recipe/refinery/lava.json` — the jar's file with only
  the empty-ingredient bare form rewritten.
- `tools/e2e.sh`: phases RA–RD and `SELFTEST_REFINERY=1`;
  `tools/parse_info.py` parses the `Refinery` line (`tank-in`/`tank-out`/
  `tank-a`/`tank-b`, `modules`). Version 0.2.20 → **0.2.21**.

### Deviations (slice 13)

1. **The fluid-output write is the tick-payload route, not a capability
   insert.** Measured above: during its own tick a block entity's tanks
   are unreachable through the capability (`native_fluids.rs:191`), so
   the craft drains tank 0 and fills tanks 1–3 by rewriting the saved
   `fluids` list — the same write the chiller already uses to drain.
   Externally the tanks behave as declared (tank 0 fillable, tanks 1–3
   drainable) because the game reads that same list.
2. **Tank-only fluids, as in 0.2.20:** the 15 newly declared `still_*`
   fluids have no world block, flowing form or bucket here. The jar's
   world forms are not carried (no consumer in this package).
3. **Chamber modules are plain blocks whose assembly the refinery reads
   each tick** (a module block at +2, then +3, with its five cores
   present), scaled exactly as upstream's `calculateOutputFluids`. The
   module block entity's own state and the tainted refinery are not
   carried.
4. **Only `refinery/lava.json` is carried.** The jar's other 21 refinery
   files name still_*-input or `#c:`-tag inputs this package cannot
   supply (`#c:naphtha`, `#c:oil`, `#c:biofuel`, still-oil chains) or
   another mod's items (compat) — recorded as not ported, not shipped
   inert.

### TDD

| Step | Result | Log |
|---|---|---|
| red: new bodies stubbed / files absent | **171 passed, 8 failed** (`refinery-test-red.log`) | evidence |
| green | **182 passed**, 0 failed (`refinery-test.log`; re-run fresh in this respawn, `refinery-test-fresh.log`) | evidence |

### Ladder (pin 11cd443, via `ports/tools/build-slot.sh`)

| Step | Result |
|---|---|
| `cargo test --offline` | 182 passed (`refinery-test.log`, `refinery-test-fresh.log` EXIT:0) |
| `cargo fmt --check` + clippy `-D warnings` | exit 0 (`refinery-clippy.log`, `refinery-lint-fresh.log` EXIT:0) |
| `cargo horizon-mod build` ×2 (fresh build identical) | `302346 B`, sha256 `9d12f26f09c71d4bcff9cb82a7ca13e13d8e196ea1f7e0b447887171107b9f24` (`refinery-package.log`, `refinery-package-fresh.log`) |
| `cargo horizon-mod check` / `fits --build 11cd443` (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`; every slot-routed step left `BUILD_LOCAL` unset) | exit 0: `oritech 0.2.21 … 11cd443 made for` (`refinery-check.log`, `refinery-check-fresh.log`) |
| `tools/carry_content.py --check` | 346 files, 0 differ, EXIT:0 |

Package: `ports/oritech/oritech.hmod`, **302,346 B**, SHA-256
`9d12f26f09c71d4bcff9cb82a7ca13e13d8e196ea1f7e0b447887171107b9f24`
(no `Cargo.lock` packed). Respawn note: the in-game legs below ran on
the first 0.2.21 build (`6eb0f975…`, same size); this respawn corrected
one factual word in the manifest description (the refinery's other files
in the jar are 21, not 31 — 22 jar files measured) and rebuilt, which is
the only difference between that build and this one — `src/`, `assets/`
and `data/` are byte-identical, so the game evidence stands for the code
and content; `check`/`fits` above ran on these delivered bytes.

### In-game verdicts (0.2.21 code and content bytes)

```
== RA: an unassembled refinery with 10,000 FE and no cores makes nothing ==
  unassembled, with 10,000 FE: progress 0, recipe none, 10000 FE kept, every tank empty
== RB: nine cores and two chamber modules assemble it; an empty tank makes nothing ==
  assembled with an empty input tank: 100 ticks made nothing and spent nothing
== RC: 1000 mB of lava -> exactly 4000/100/200 mB in the three output tanks ==
  one lava craft: input tank drained, still_steam 4000 + still_sulfuric_acid 100 + still_sheol_fire 200 mB, exactly 5120 FE spent
== RD: a second craft fills the tanks; a third is refused whole ==
  second craft: tanks at 8000/200/400 mB, exactly 5120 FE spent again
  third craft refused whole (the steam tank is full): lava kept, no FE spent, tanks unchanged
PASS: …                                      (evidence/oritech/refinery-e2e-default.log,
                                            copy: repin-11cd443/e2e-refinery-default.log)
EXIT:0
SELFTEST_REFINERY=1 → FAIL: ENERGY is '4880', expected '4881' → EXIT:1
                                            (evidence/oritech/refinery-e2e-selftest.log,
                                            copy: repin-11cd443/e2e-refinery-selftest.log)
```

The craft leg is fail-capable four ways: the unassembled gate (RA), the
empty-tank differential (RB — same cores, same FE, no fluid, nothing
made), the exact parsed amounts 4000/100/200 with exactly 5,120 FE (RC),
the whole-craft refusal when the steam tank cannot take a second 4,000
(RD), and `SELFTEST_REFINERY=1`. The still/fluid-tag legs of 0.2.19/0.2.20
stay green in the same default run (U2 still_steam snow, Y1 still_sheol_fire
burn, Y tag-form lava, Z2 water control).

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:refinery/lava` | tested | `input tank drained, still_steam 4000 + still_sulfuric_acid 100 + still_sheol_fire 200 mB, exactly 5120 FE spent`; second craft 8000/200/400; third refused whole |
| `oritech:refinery_block` | tested | unassembled gate, nine-core assembly, empty-tank differential, loot phase W |
| `oritech:refinery_module_block` | tested | `modules 2` in the readout; assembly requires its five cores |
| the 15 remaining `oritech:still_*` fluids | declared tank-only; made by RC (`still_steam`, `still_sulfuric_acid`, `still_sheol_fire`) | `declared_fluids()` unit test; the other 12 have no carried consumer yet |
| `recipe:oritech:refinery` | not ported | the other 21 files: still_*-input / `#c:`-tag / compat reasons above |
| augment/research stations | `blocked(no-augment-insertion-surface)` (re-measured, unchanged) | 0 `augment` hits in the pin SDK `surface.json` and crates |

`## Upstream defects fixed` (0.2.21): none found.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review

## Changelog (0.2.21)

> The Refinery, the mod's fluid-output machine: a controller plus nine
> cores and two chamber modules, one input tank and three output tanks,
> that turns 1000 mB of lava into 4000 mB of still_steam, 100 mB of
> still_sulfuric_acid and 200 mB of still_sheol_fire in 80 ticks for
> exactly 5,120 FE — with all seventeen of the jar's `still_*` fluids now
> declared tank-only. An empty tank makes nothing, and a craft whose
> outputs cannot fit whole is refused with the lava kept. Package
> 302,346 B, sha256
> `9d12f26f09c71d4bcff9cb82a7ca13e13d8e196ea1f7e0b447887171107b9f24`.

## Next slice

**The augment/research-station re-check, then the deep drill / ores —
decide by surface, in that order.** Gap lines:
`augment stations blocked(no-augment-insertion-surface)` (re-measured at
this pin: 0 `augment` hits in `surface.json` and the SDK crates) and the
ore worldgen `blocked(configured-feature-not-registered)`. First grep
the pin for an augment/player-attribute-modifier insertion surface; if
present, implement the station's assertion from notes (an insert that
changes a parsed readout by the jar's declared amount, with the
unaugmented machine as control). If still absent, take the deep
drill/resource-node or ore surface re-check at this pin and assert in
game that a placed node/ore yields its jar-declared output — the
configured-feature registration question is the load-bearing symbol to
name either way.

## Slice — the nickel and platinum ores (0.2.22, SDK 11cd443)

**The family:** the 0.2.21 slice's `## Next slice` above, taken in its
stated order — surface first, both surfaces measured and logged
(`../_shared/evidence/oritech/augment-drill-surface-check.md` + the
`augment-drill-*.log` greps). Pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`, class
`content`, tier `deep`, delivered as carried content (no Rust change):
four ore blocks, two configured features, three placed features, three
biome modifiers, four ore loot tables and `oritech:raw_platinum`.
Version 0.2.21 → **0.2.22**.

### The surface verdicts (fresh, this pin)

**(a) Augment: `blocked(no-augment-insertion-surface)` (fresh).**
`augment` occurs **0** times in `surface.json` and in every SDK crate
(`sdk/11cd443/crates`, channel tree). One primitive *has* landed since
the 0.2.17 stop: a living-entity attribute-modifier surface —
`AttributeModifier` (`horizon-mod-vocab/src/entity/types.rs:233`),
`ModifierLifetime::Permanent` (`:259-264`),
`living_add_attribute_modifier` (`host/living.rs:501`). It does not
unblock the station: the jar's station block entity has a `null`
inventory and energy storage (no insert exists), the 29 augments are
`oritech:augment_data` data recipes declaring *player* attribute
effects (no augment item, no machine readout field), and
research/install live in `oritech:augment_application_block` behind
`PlayerModifierScreenHandler`/`AugmentSelectionScreen` — a screen this
port does not carry. The brief's "insert changes a parsed machine
readout by the jar's declared amount" still has no artefact referent,
so nothing was invented. The next re-check starts from the
application-block/research/screen surface, not the attribute primitive.

**(b) Ores: present. Resource nodes:
`blocked(custom-feature-type-not-registered)`.** At this pin a package's
26.3 `data/<ns>/worldgen/feature/*.json` files feed the configured-feature
bundle (the old `configured_feature` folder is not loaded — pin test
`configured_features_load_from_the_26_3_path`,
`mod_content_biome_modifier_tests.rs:228`), `worldgen/placed_feature`
files feed the placed bundle, and `neoforge:add_features` biome
modifiers in `data/<ns>/neoforge/biome_modifier/` place mod features
into vanilla biomes (`mod_content_biomes.rs:5,24`; test `:130`).
`minecraft:ore` decodes in the fixed feature set
(`feature_graph.rs:562`, `ore_feature.rs:120`). The jar's ore features
are exactly that type; its resource-node, uranium-patch and oil-spring
features are custom Java types (`oritech:resource_node` etc.) absent
from the fixed decode set — `unsupported_features()` would skip them
silently, and the SDK exposes no `FeatureType` registration surface
(0 hits in the SDK crates). The deep-drill machine is not ported here:
its `oritech:deep_drill` recipes consume `resource_node_*` blocks
whose worldgen is the blocked part (see `## Next slice`).

### The jar's numbers (from the jar's own files)

| Value | Jar file | This port |
|---|---|---|
| nickel: `minecraft:ore`, size 16, discard 0.0, stone→`nickel_ore` / deepslate→`deepslate_nickel_ore` | `worldgen/configured_feature/ore_nickel.json` | `worldgen/feature/ore_nickel.json` (26.3 shape, below) |
| nickel placed: count 4, trapezoid −65..40 | `placed_feature/ore_nickel.json` | carried values, authored file |
| platinum: size 5, discard 0.3, deepslate→`deepslate_platinum_ore` / end stone→`endstone_platinum_ore` | `configured_feature/ore_platinum.json` | as above |
| platinum placed: count 5, trapezoid −60..−20; End: count 40, uniform above-bottom 10..below-top 10 | `placed_feature/ore_platinum{,_end}.json` | as above |
| biome steps: `#minecraft:is_overworld` / `#minecraft:is_end`, `underground_ores` | `neoforge/biome_modifier/ore_*.json` | the jar's three files byte for byte |
| loot: silk touch → the ore block, else fortune `ore_drops` → `raw_nickel` / `raw_platinum` | `loot_table/blocks/{nickel,deepslate_nickel,deepslate_platinum,endstone_platinum}_ore.json` | 26.3 vanilla ore form (below) |

### What was added

- `tools/carry_content.py`: `ORES` (the four blocks: jar lang names,
  the vanilla template each replaces — `minecraft:stone` /
  `minecraft:deepslate` / `minecraft:end_stone` — and its raw drop),
  their assets carried byte for byte (blockstates, cube models, item
  models, textures), the three ore biome modifiers carried byte for
  byte, `oritech:raw_platinum` added to `ITEMS`, and the authored
  files below. `--check` → **386 files, 0 differ** (346 + 40 new).
- Authored: the four `horizon/block` declarations, 26.3 item
  definitions, the lang names, pickaxe/stone-tool tag membership, the
  four ore loot tables in 26.3's vanilla form (`condition:
  "minecraft:tool/can_silk_touch"`, `modifier` apply-bonus +
  explosion-decay — the jar's `conditions`/`functions` form drops in
  26.3), and the worldgen files upgraded to the shapes the pin decodes
  (folder `worldgen/feature`, no `config` wrapper, plain-string
  `state` — the prepared bundle's `minecraft:ore_iron` form; every
  size/discard/target/placement value is the jar's).
- `horizon-mod.toml`/`Cargo.toml`: 0.2.21 → **0.2.22**; the manifest
  description's stale clause ("a content package's configured features
  cannot generate") corrected — false at this pin for `minecraft:ore`.
- `tools/e2e.sh`: phases OA–OE + `SELFTEST_ORE=1` (below). No `src/`
  change: 182 unit tests still pass untouched.

### Deviations (slice 14)

1. **Folder/format upgrade is forced by the decoder**, recorded above;
   values are the jar's. A file carried in the jar's 1.21.1 shape
   (`worldgen/configured_feature/…` with `config`/`state{Name}`) would
   be skipped silently — the red run's registry error is the proof
   shape to look for.
2. **No creative-tab membership for the ores.** The jar's visible tabs
   are machines/components/decorative/equipment and no ore block's tab
   is readable from the artefact; membership was not invented. The
   ores are gotten by worldgen (and `/give` in the harness), like
   vanilla's.
3. **Natural generation is not directly observed.** The in-game proof
   is `/place feature` over the same catalog the generator decodes
   (the pin admits mod features to that registry — its own test), plus
   the jar's biome modifiers carried in the folder/format the pin's
   loader applies to vanilla biomes. A fresh-world ore sighting is
   not claimed.
4. **Harness quirk (pin, not port): live ore writes are not in the
   client view until relaunch.** `/place feature` writes through
   `set_raw` without client chunk sync, so `ctl block` reads the old
   stone while the server level already holds the vein (probe2:
   server-side `execute if block` found it at once, relaunch showed
   the same cells). The phases therefore count server-side with
   `fill … replace <ore>`, which reports the server count directly.

### TDD

| Step | Result | Log |
|---|---|---|
| red: new phases vs the unchanged 0.2.21 package | `Can't find element 'oritech:ore_nickel' in registry 'minecraft:worldgen/feature'` → **FAIL, EXIT:1** | `ore-e2e-red.log` |
| first green attempt | feature placed, but `ctl block` counts 0 (deviation 4) → FAIL; diagnosed by probe2/probe3, harness switched to server-side counts | `ore-e2e-default-r1.log`, `ore-probe*.log` |
| green (final harness) | **PASS, EXIT:0** | `ore-e2e-default.log` |
| selftest r1 | single-placement vein missed the cube → inverted leg wrongly passed; hardened to three placements + floor-inclusive count box, re-run | `ore-e2e-selftest-r1.log` |
| selftest (final) | `FAIL: SELFTEST_ORE: place feature wrote 34 nickel ore into stone, expected none`, **EXIT:1** | `ore-e2e-selftest.log` |

### Ladder (pin 11cd443, via `ports/tools/build-slot.sh`)

| Step | Result |
|---|---|
| `cargo test --offline` | **182 passed** (`ore-test.log`) |
| `cargo fmt --check` + clippy `-D warnings` | exit 0 (`ore-clippy.log`) |
| `cargo horizon-mod build` ×2 | byte-identical, `cmp` clean (`ore-package.log`, `ore-package-second.log`) |
| `cargo horizon-mod check` / `fits --build 11cd443` (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`; every slot-routed step left `BUILD_LOCAL` unset) | exit 0: `oritech 0.2.22 … 11cd443 made for` (`ore-check.log`) |
| `tools/carry_content.py --check` | 386 files, 0 differ, EXIT:0 |

Package: `ports/oritech/oritech.hmod`, **329,871 B**, SHA-256
`a52aa57adf5c9a92508e68262ed3c0ab3c977dc7c61e5096ff6f827cf0c8aeeb`
(no `Cargo.lock` packed; the new worldgen/loot/ore files verified in
the archive listing).

### In-game verdicts (0.2.22 bytes)

```
== OA: ore_nickel placed in solid stone writes nickel ore; placed in air writes nothing ==
  stone vein: 33 nickel ore, 0 deepslate forms; air control: 0 ore
== OB: the same feature in deepslate writes deepslate nickel ore only ==
  deepslate vein: 17 deepslate nickel ore, 0 stone forms
== OC/OD: ore_platinum writes deepslate platinum ore in deepslate, endstone platinum ore in end stone ==
  deepslate platinum vein: 2 deepslate platinum ore
  end stone platinum vein: 7 endstone platinum ore
== OE: … loot tables give the raw items ==
  nickel ore loot: raw nickel, no ore block
  platinum ore loot: raw platinum, no ore block
PASS: …                                      (ore-e2e-default.log)
EXIT:0
SELFTEST_ORE=1 → FAIL: SELFTEST_ORE: place feature wrote 34 nickel ore
into stone, expected none → EXIT:1          (ore-e2e-selftest.log)
```

Fail-capable four ways: unknown feature writes nothing (the red run),
air writes nothing, the wrong-host-rock form writes nothing (stone
vein has 0 deepslate forms and vice versa), and `SELFTEST_ORE=1`.
Counts are server-side `fill … replace` totals over the placement
cube (deviation 4).

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:ore_nickel` (configured + placed) | tested | OA stone vein 33, OB deepslate vein 17, air control 0 |
| `oritech:ore_platinum` (configured + placed + End placed) | tested | OC deepslate vein 2 (three placements, size 5), OD end stone vein 7 |
| `oritech:nickel_ore` / `deepslate_nickel_ore` blocks + loot | tested | feature veins above; OE loot → `raw_nickel`, no ore without silk touch |
| `oritech:deepslate_platinum_ore` / `endstone_platinum_ore` blocks + loot | tested | OC/OD veins; OE loot → `raw_platinum` |
| `oritech:raw_platinum` | tested | OE loot roll gives it |
| biome modifiers `ore_nickel` / `ore_platinum` / `ore_platinum_end` | carried (pin loader path, deviation 3) | jar files byte for byte in `neoforge/biome_modifier/` |
| resource nodes (`oritech:resource_node*` features) | `blocked(custom-feature-type-not-registered)` | custom Java feature type absent from the fixed decode set; no SDK registration surface |
| deep drill machine + `oritech:deep_drill` recipes | not ported | consumes the blocked node blocks; next slice below |
| augment/research stations | `blocked(no-augment-insertion-surface)` (fresh) | 0 `augment` hits; station has no container/insert and augments are player-attribute data recipes (attribute primitive exists, station surface does not) |

`## Upstream defects fixed` (0.2.22): none found in the mod. The
live-placement client-sync gap is the pin's, recorded as deviation 4.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.22)

> The nickel and platinum ores, as worldgen: four ore blocks (nickel,
> deepslate nickel, deepslate platinum, endstone platinum) with the
> jar's textures and silk-touch-or-raw loot tables, the jar's two
> `minecraft:ore` configured features and three placed features in
> 26.3 shape, and its three biome modifiers byte for byte — so a
> content package's features generate at this pin after all. Placed
> in stone the nickel feature writes nickel ore, in deepslate the
> deepslate forms, in end stone the end stone form, and in air
> nothing; the ore loot tables give raw nickel and raw platinum. The
> resource-node features behind the deep drill are custom Java
> feature types this nightly cannot decode
> (`blocked(custom-feature-type-not-registered)`), and the augment
> stations remain `blocked(no-augment-insertion-surface)` on a fresh
> measurement. Package 329,871 B, sha256
> `a52aa57adf5c9a92508e68262ed3c0ab3c977dc7c61e5096ff6f827cf0c8aeeb`.

## Next slice

**The deep drill over placed resource-node blocks — decide by
surface, in that order.** Gap lines:
`resource nodes blocked(custom-feature-type-not-registered)` (the
worldgen half stays blocked at this pin) and the unported
`oritech:deep_drill` recipe family (eleven files, resource-node block
→ its raw drop, time 1 in the jar's files). The drill machine itself
is the machines shape this port already speaks (a multiblock
controller reusing the core-assembly pattern, a container, an FE
buffer, one custom recipe type read from data); the eleven
`resource_node_*` blocks are plain content (cube models/textures in
the jar, the `oritech:resource_nodes` tag is in the jar's data), so
the slice carries the blocks and builds the drill over a
player-placed node — the worldgen feature staying
`blocked(custom-feature-type-not-registered)` per node. First read
`DeepDrillConfig`/`DeepDrillEntity` (energy, tick time, what block it
reads and where) from the jar/upstream in that slice, then TDD: red
against 0.2.22, then the in-game assertion that an assembled,
powered drill over a placed `resource_node_nickel` produces exactly
the jar recipe's `oritech:raw_nickel` count in its output slot for
exactly the jar's FE, with the same drill over air (or an unpowered
drill over the node) producing nothing, and `SELFTEST_…` inverting
the count to FAIL/EXIT:1.

## Slice 15 — the Deep Drill over placed resource-node blocks (0.2.23, SDK 11cd443)

**The family:** the 0.2.22 slice's `## Next slice` above, taken as
written. Pin `11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins
`e59da909…`, class `content`, tier `deep`, delivered in the
**machines** shape (a 26-core multiblock controller, one output slot,
a declared FE buffer, one custom recipe type read from data).
Version 0.2.22 → **0.2.23**. Augment stays
`blocked(no-augment-insertion-surface)` — not re-litigated here.

### The jar's numbers (verified against the jar and the upstream tree)

| Value | Upstream file | This port |
|---|---|---|
| capacity 20,000 FE | `OritechConfig.DeepDrillConfig.energyCapacity` (`OritechConfig.java:420`) | `DEEP_DRILL_CAPACITY` |
| 20 steps per ore | `stepsPerOre` (`OritechConfig.java:421`) | `DEEP_DRILL_STEPS_PER_ORE` |
| 1,024 FE per step (20,480 FE per ore) | `energyPerStep` (`OritechConfig.java:422`) | `DEEP_DRILL_ENERGY_PER_STEP`, `deep_drill_energy_per_ore()` |
| insert 0 (`getMaxRfInput()`), fed by laser arms | `DeepDrillEntity.java:291-293`; buffer at `:58` | `DEEP_DRILL_MAX_INSERT = 0`, declared insert faces all false |
| one slot, the output, no input | `createInventoryStorage` (`DeepDrillEntity.java:62-64`) | `DEEP_DRILL_SLOTS = 1`, container outputs `[0]` |
| 26 cores, the 3×3×3 ring minus the controller cell | `getCorePositions` (`DeepDrillEntity.java:204-233`) | `DEEP_DRILL_CORE_OFFSETS` (same 26 offsets, same order) |
| scan centre one block front, one below (`getCenter(-1)`); nine columns, top-down three cells, first non-air block ends the column | `loadOreBlocks` (`DeepDrillEntity.java:143-160`), `getCenter` (`:137-141`) | `targeted_node` (centre `[1,-1,0]`, facing not modelled — deviation 3) + `first_node_in_column` |
| the node block is sampled, never consumed; first result granted | `craftResult` (`DeepDrillEntity.java:162-173`) | `find_deep_drill` + `grow_output` on `Finished`; the node block stays in the world |
| 11 recipes in `data/oritech/recipe/deepdrill/*.json`: one node block → one raw drop ×1, `time: 1` (the entity never reads the file time) | the jar's eleven files (ids/results/counts read from the jar; nickel → `oritech:raw_nickel`) | carried in the port's string-ingredient shape (deviation 5), `DeepDrillRecipe::parse` |
| 11 `resource_node_*` blocks, `oritech:resource_nodes` tag, no loot tables | jar tag file (byte-equal to the port's), jar assets; 0 node loot tables in the jar | `RESOURCE_NODES`, tag carried byte for byte, textures/models byte-equal for nickel (checked) |
| `deep_drill_block` self-drop loot | jar `loot_table/blocks/deep_drill_block.json` | carried in 26.3 shape |

### What was added

- `src/runtime.rs`: `DEEP_DRILL_*`, `DEEP_DRILL_CORE_OFFSETS`,
  `RESOURCE_NODES`, `is_resource_node`, `first_node_in_column`,
  `DeepDrillRecipe`/`DeepDrillError`, `DeepDrill` on the shared
  `advance` step.
- `src/support.rs`: the drill's container/buffer declarations
  (`the_deep_drill_declares_one_output_its_jar_buffer_and_twenty_six_cores`),
  `DeepDrillSaved` state round-trip, `tick_deep_drill` (core re-check,
  column scan, recipe lookup, one step a tick), the `Deep Drill at …`
  readout line, and the `deep_drill` recipe-type serializer
  registration.
- Content: `oritech:deep_drill_block` + the eleven
  `oritech:resource_node_*` blocks (blockstates, models, item models,
  textures, 26.3 item definitions, block declarations, lang, the
  drill's loot table), the eleven `deepdrill` recipes and the
  `resource_nodes` tag. `tools/carry_content.py --check` → **475
  files, 0 differ**.
- `tools/e2e.sh`: phases DA–DE + `SELFTEST_DRILL=1`. The whole
  slice-1…14 scenario runs in the same run (ore and refinery legs
  included), green.

### Deviations (slice 15)

1. **One step per tick.** Upstream's burst loop
   (`DeepDrillEntity.java:119-127`) can take several steps in one
   tick from a full buffer; this port advances one step a tick, as
   every other machine's shared `advance` step does. The FE/step and
   FE/ore invariants are upstream's; the wall-clock duration is
   exactly 20 steps.
2. **First node column, not a random one.** Upstream collects every
   column's node and picks at random (`craftResult`); the port takes
   the first in scan order — identical when one column holds a node
   (the tested shape).
3. **No facing rotation.** Upstream rotates the scan centre and core
   offsets by the block's facing (`getCenter`, `getFacingForMultiblock`);
   the port fixes the centre at `[1,-1,0]` and the core offsets as
   written — the port-wide multiblock deviation.
4. **The laser feed is not ported.** `getMaxRfInput()` is 0 upstream,
   so no cable inserts FE either; upstream feeds the drill through
   enderic laser arms (`LaserArmBlockBehavior` registers
   `DEEP_DRILL_BLOCK` at `LaserArmBlockBehavior.java:108`, inserting
   ignoring the limit). The harness primes with `/oritech energy`;
   the laser arm is the next slice (below).
5. **Recipe ingredient shape.** The jar's files write
   `{"item": "…"}` objects; the port carries the string shorthand
   every other recipe family here uses, with identical ids, results,
   counts and `time`. The pin's ingredient test accepts the string
   form — the nickel craft in game is the proof.
6. **No node loot tables.** The jar ships none (the node blocks copy
   bedrock); the port declares none, and DA rolls the nickel table
   to prove it gives nothing.

### TDD

| Step | Result | Log |
|---|---|---|
| red: 8 new runtime tests against the 0.2.22 rules | **182 passed; 8 failed** (`EXIT:101`) | `drill-test-red.log` |
| green: runtime + glue | **193 passed**, 0 failed | `drill-test-green1.log` |
| fmt + clippy (`-D warnings`) | `FMT_OK`, `CLIPPY_EXIT:0` | `drill-clippy.log` |
| package ×2 | byte-identical **421,836 B**, sha256 `755a4a61…` both runs | `drill-package.log`, `drill-package-second.log` |
| e2e r1 | `FAIL: the deep drill never assembled` — the east face is the only visible one (probe) | `drill-e2e-default-r1.log`, `drill-probe.log` |
| e2e r2 | `FAIL: PROGRESS is '4', expected '0'` — DA's 5,000 FE legitimately advanced the drill after assembly; harness now drains before assembling | `drill-e2e-default-r2.log` |
| e2e 06:29 | correct output (`raw_nickel x1`, 0 FE, progress 0) but `FAIL: RECIPE is 'oritech:deepdrill/nickel', expected 'none'` — `advance` keeps the recipe after `Finished` (the node is unconsumed, so the next tick is starved, not idle); harness expectation fixed, no code change | `drill-e2e-default.log` |
| e2e final | **PASS, EXIT:0** | `e2e-drill-default.log` |
| selftest | `FAIL: OUT0 is 'oritech:raw_nickel x1', expected 'oritech:raw_nickel x2'`, **EXIT:1** | `e2e-drill-selftest.log` |

### Ladder (pin 11cd443, via `ports/tools/build-slot.sh`, `BUILD_LOCAL` unset)

| Step | Result |
|---|---|
| `cargo test --offline` | **193 passed** (`drill-test-green1.log`) |
| `cargo fmt --check` + clippy `-D warnings` | exit 0 (`drill-clippy.log`) |
| `cargo horizon-mod build` ×2 | byte-identical, 421,836 B (`drill-package.log`) |
| `cargo horizon-mod check` / `fits --build 11cd443` (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`; every slot-routed step left `BUILD_LOCAL` unset) | exit 0: `oritech 0.2.23 … 11cd443 made for` (`drill-check.log`, `drill-check-fresh.log`) |
| `verify-sdk-package.py oritech` | exit 0, 485 entries, no `Cargo.lock` |
| `tools/carry_content.py --check` | 475 files, 0 differ |

Package: `ports/oritech/oritech.hmod`, **421,836 B**, SHA-256
`755a4a617094ef64be26c9c2eae9347d629f4fab3a60b9a1ca924cf9a36fa6a5`
(0.2.23; the e2e-harness fix after the 06:29 run touches no packed
file — `tools/` is not in the package — so the bytes are unchanged).

### In-game verdicts (0.2.23 bytes)

```
== DA: all eleven resource-node blocks give; an unassembled drill makes nothing ==
  all eleven resource-node blocks were given and read back
  the nickel node's loot roll gave nothing (no jar loot table, the bedrock copy)
  unassembled, over a nickel node with 5,000 FE: progress 0, recipe none, 5000 FE kept, no raw nickel
== DB: twenty-six cores assemble it; unpowered it targets the node and spends nothing ==
  assembled with all 26 core positions (machine_core_2 ×26), quality 2, targeting oritech:resource_node_nickel
  assembled and targeting … but unpowered: progress 0, recipe …, 0 FE spent, no raw nickel
== DC: air below targets nothing and keeps its FE ==
  air below: node none, progress 0, recipe none, 5000 FE kept, no raw nickel
== DD: a stone-covered node targets nothing (the column stops at the stone) ==
  stone over the node: node none, progress 0, 5000 FE kept, no raw nickel
== DE: a powered drill over the nickel node makes exactly one raw nickel for exactly 20,480 FE ==
  first prime: 20000 FE, progress 19 of 20, 544 FE left (starved at one step short)
  one nickel node: 19456 FE for nineteen steps plus 1024 FE for the last = exactly 20480 FE in exactly 20 steps, buffer 0, out oritech:raw_nickel x1
  the node block is unconsumed at (37,99,18)
PASS: … EXIT:0                                    (e2e-drill-default.log)
SELFTEST_DRILL=1 → FAIL: OUT0 is 'oritech:raw_nickel x1', expected
'oritech:raw_nickel x2' → EXIT:1                 (e2e-drill-selftest.log)
```

Fail-capable five ways: unassembled with FE makes nothing, assembled
unpowered spends nothing, air below targets nothing, a stone-covered
node targets nothing (the column stops), and `SELFTEST_DRILL=1`.
The 20,000 FE prime starving at progress 19 with exactly 544 FE left
(20,000 − 19×1,024) pins the per-step cost exactly.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:deep_drill_block` machine | tested | DA–DE above; 26 cores, 20 steps, 20,480 FE, node unconsumed |
| `oritech:resource_node_*` blocks (11) | tested (give) + tested (placed, nickel) | DA gives all eleven and reads them back; DE places the nickel node under the drill; the other ten are placed only by `/give` in the harness |
| `oritech:deepdrill/*` recipes (11) | tested (nickel) / carried (10) | DE crafts nickel in game; the other ten are carried with the jar's ids/results and parsed by `DeepDrillRecipe::parse` (unit-tested on the nickel file's shape) |
| `oritech:resource_nodes` tag | tested | unit (`the_eleven_resource_nodes_are_the_jars_tag`) + byte-equal carry |
| resource-node worldgen (`oritech:resource_node` features) | `blocked(custom-feature-type-not-registered)` | unchanged from 0.2.22: custom Java feature type absent from the fixed decode set; nodes here are player-placed |
| laser-arm FE feed (the drill's only upstream input) | not ported | `getMaxRfInput() = 0`; next slice below |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged, not re-litigated |

`## Upstream defects fixed` (0.2.23): none found in the mod. The
three red e2e runs were harness defects (face occlusion, a
stale-charge drain ordering, and a recipe-retention expectation), recorded in the
TDD table.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.23)

> The Deep Drill, over placed resource-node blocks: the eleven
> `resource_node_*` blocks carried as content (jar tag, textures and
> models byte for byte, no loot tables as in the jar), and the drill
> as a 26-core multiblock machine — 20,000 FE buffer with a 0 insert
> limit (upstream feeds it by laser arm, not cable), 1,024 FE a step
> for twenty steps, scanning the nine columns under its front-right
> cell top-down for the first resource node. A powered assembled
> drill over a placed nickel node makes exactly one raw nickel for
> exactly 20,480 FE with the node block unconsumed; unassembled,
> unpowered, over air, and over a stone-covered node it makes
> nothing. The eleven `deepdrill` recipes are carried with the jar's
> results. Node *worldgen* stays
> `blocked(custom-feature-type-not-registered)` (custom Java feature
> types this nightly cannot decode), and the augment stations remain
> `blocked(no-augment-insertion-surface)`. Package 421,836 B, sha256
> `755a4a617094ef64be26c9c2eae9347d629f4fab3a60b9a1ca924cf9a36fa6a5`.

## Next slice

**The laser-arm FE feed — decide by surface first.** Gap line: the
Deep Drill's slice-15 deviation 4 (`getMaxRfInput() = 0`; upstream
feeds it only through enderic laser arms,
`LaserArmBlockBehavior.java:108` registering `DEEP_DRILL_BLOCK` for
power transfer, inserting ignoring the limit — the Atomic Forge is
the other registered consumer). First read `LaserArmConfig` /
`LaserArmBlockEntity` (energy rate, target modes, what it fires at)
from the jar/upstream in that slice and gate on the pin surface for
a block-to-block FE transfer that bypasses the declared insert
limit; absent part → `blocked(<symbol>)` per part. The in-game
assertion that would prove it: a laser arm aimed at the assembled,
nickel-targeted drill, fed by a generator, raises the drill's
parsed buffer past 0 FE without any `/oritech energy` prime and the
drill completes one raw nickel for exactly 20,480 FE drawn through
the arm, with the arm aimed at air (or the drill unassembled)
moving nothing, and `SELFTEST_…` inverting the count to
FAIL/EXIT:1. If the surface stops it, the fallback family is the
bio/fuel generators (the `fuelgen/` recipes, FINDINGS.md), same
assertion shape.

## Slice 16 — the Enderic Laser arm FE feed (0.2.24, SDK 11cd443)

**The family:** slice 15's `## Next slice` above, taken as written —
surface first, then the arm. Pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape (a one-core
multiblock controller, a declared FE buffer reached from its generator
neighbour, a tick that queues one firing a tick). Version 0.2.23 →
**0.2.24**. The drill's 0.2.23 legs (DA–DE) stay green in the same run;
no `/oritech energy` prime touches the drill in the laser leg.

### The jar's numbers (verified against the jar and the upstream tree)

| Value | Upstream file | This port |
|---|---|---|
| capacity 20,000 FE, insert 1,024 (`128 * 8`), extract 0 | `OritechConfig.LaserArmConfig` (`OritechConfig.java:405-406`), storage at `LaserArmBlockEntity.java:90` | `LASER_ARM_CAPACITY`, `LASER_ARM_MAX_INSERT`, `battery()` |
| 128 FE a firing (`energyPerTick`, speed 1) | `:407`; `energyRequiredToFire()` (`LaserArmBlockEntity.java:506-508`) | `LASER_ARM_ENERGY_PER_TICK`, `laser_transfer` |
| range 128 (Manhattan) | `:410`; `trySetNewTarget` (`:535-539`, also refuses air and unbreakable blocks) | `LASER_ARM_RANGE`, `laser_in_range`, `set_target` |
| fires only assembled, only with a firing stored | `serverTick` (`:157-171`); behavior returns true only when something inserted, and the arm then pays the whole firing cost (`fireAtBlocks`, `:181-183`) | `tick_laser_arm` gate + `laser_transfer` (a partial room still costs 128 — the unit test pins it) |
| transfer = room left, capped at one firing; registered targets ignore their limit | `LaserArmBlockBehavior.java:78-85` (`insertIgnoringLimit`); registrations `:107-109` (Atomic Forge, Deep Drill, Enchantment Catalyst) | `LaserFeed::IgnoringLimit` for drill/atomic, `Limited` (per-insert cap) for any other declared buffer |
| drill storage reached directly, not by capability | `:35-38` fallback to `EnergyApi.BlockProvider.getEnergyStorage(null)`; the drill type carries no `@AssignSidedEnergy` (`BlockEntitiesContent.java:113-114` vs laser `:110-111`) | the saved-`energy` write below |
| one core at (1, 0, 0); three inventory slots | `getCorePositions` (`:656-660`); `SimpleInventoryStorage(3)` (`:92`) | `LASER_ARM_CORE_OFFSET`, `LASER_ARM_SLOTS` |
| aim saved as `target_position`/`target_direction` longs | `saveAdditional` (`:574-577`) | `KEY_TARGET`, a three-int list (deviation 4) |

### The surface verdicts (per part, this pin)

1. **Arm block declaration — present.** The content block, its block-entity
   type, container and buffer declarations are the shape every machine in
   this port already uses (`Registrar::block_container` /
   `block_energy`); the jar texture is carried byte for byte.
2. **Neighbour FE from a generator — present.** The basic generator's push
   walks its six neighbours at `level_tick_post` through the `ENERGY`
   capability (`support::on_level_tick_post`); with the arm's buffer
   declared insertable from every face at 1,024 a call, the generator
   fills it exactly as it fills a pulverizer (phase LB reads 3,648 FE
   held in the arm).
3. **Drill buffer writes from a non-command source — present, but not
   through the capability.** The pin's capability insert stops at the
   declared limit (`native_energy.rs:24-29`) and the drill declares 0 with
   no insert faces, so no `move_energy` can feed it — measured, not
   assumed. The saved compound is writable from outside a block entity's
   own tick (`block_entity_merge_data`, `native_block_entity_refs.rs:482-488`;
   this port's `/oritech energy` already primes through it), so the arm's
   transfer writes the drill's `energy` int there at `level_tick_post`,
   upstream's `insertIgnoringLimit` on the same buffer. No part was
   `blocked(...)`; the bio/fuel fallback was not needed.
4. **Aim state — present as saved state; the designator item is not
   ported.** Upstream stores the clicked position on the held designator
   (`oritech:target_position` component) and applies it on the arm click
   (`LaserTargetDesignator.useOn`). This slice stores the aim in the arm's
   compound and sets it with the harness command `/oritech target`
   (deviation 2); the item is the next slice's surface question.

### What was added

- `src/runtime.rs`: `LASER_ARM_*`, `LaserFeed`, `laser_transfer`,
  `laser_in_range` — eight new unit tests (config, the 128 FE firing past
  the drill's 0 limit, the limited path, the partial-room full cost, the
  full/degenerate/unfed refusals, ten repeated firings, the 128 range).
- `src/support.rs`: the arm's container/buffer declarations, `LaserArmSaved`
  state round-trip, `tick_laser_arm` (assembly gate, queue the firing),
  `fire_lasers` at `level_tick_post` after the generator pushes (the
  target-assembly-free provider path, deviation 5), `set_target`, the
  `Enderic Laser at …` readout, and the arm in `/oritech energy`.
- `src/lib.rs`: `LaserArmPart`, the thirteenth block-entity type, and
  `/oritech target <pos:block_pos> <target:block_pos>` (op 2).
- Content: `oritech:laser_arm_block` (blockstate, cube and item models,
  the jar texture byte for byte, 26.3 item definition, block declaration,
  loot table, lang `Enderic Laser`, the machines tab, pickaxe/stone-tool
  tags). `tools/carry_content.py --check` → **482 files, 0 differ**.
- `tools/parse_info.py` parses the laser line (`TARGET` field);
  `tools/e2e.sh` phases LA–LE + `SELFTEST_LASER=1`.

### Deviations (slice 16)

1. **No facing.** Upstream rotates the core offset and the laser head by
   the block's `FACING` (`getFacingForMultiblock`, `getLaserHeadPosition`);
   the port fixes the core at world `[1,0,0]` — the port-wide multiblock
   deviation (slice 15, deviation 3).
2. **Aim by command, not by designator.** `/oritech target` is a harness
   addition in the `/oritech energy|fluid|slot` shape; upstream has no
   commands. The designator item (`oritech:laser_target_designator`, a
   `BlockPos` data component) is not ported — see *Next slice*.
3. **Explicit aim only.** Upstream raycasts from its target direction and
   retargets (`findNextBlockBreakTarget`); the port fires only at the
   saved aim. The arm's other behaviours — mining blocks into its three
   slots, energizing budding blocks, the hunter mode — are not ported, so
   a target with no declared FE buffer (stone) is inert here where
   upstream would mine it.
4. **Aim saved as a three-int list** under upstream's `target_position`
   key, where upstream saves a packed long (the port's saved-shape
   deviation, as with the `energy` int).
5. **The target need not be assembled.** Upstream's provider fallback
   (`LaserArmBlockBehavior.java:72-73`) returns the drill's storage with
   no assembly check, so an unassembled drill's buffer rises through the
   arm while the drill itself makes nothing — phase LC measures exactly
   that (buffer 6,272 FE, progress 0, no output). The brief's first
   paraphrase expected the unassembled control to move nothing; the
   artefact's semantics were followed and are recorded here instead.
   The arm's own assembly gate is upstream's (`serverTick` returns until
   assembled) and is enforced.
6. **Transfer at `level_tick_post`, after the generator pushes.** Upstream
   fires inside the arm's tick; here the tick queues and the post-tick
   pass moves the FE (the generator push's shape), which is also where the
   drill's saved buffer is writable. Same-tick generator FE can fire the
   same tick.
7. **No arm addons.** The arm's addon slot (`getAddonSlots`, `(-1,0,0)`),
   its speed multiplier on the firing cost, and its redstone control are
   not ported; a held addon is refused with the missing-slot line.
8. **Pre-existing test defect fixed (not the mod's).** Slice 15's
   `every_carried_recipe_type_is_registered_by_the_mod` omitted
   `DEEP_DRILL_RECIPE` from both of its lists, so the unit leg was red on
   the delivered 0.2.23 tree (193 passed, that one failed) even though
   `lib.rs` registers the type. Both lists now carry it.

### TDD

| Step | Result | Log |
|---|---|---|
| red: 7 new runtime tests against `todo!()` rules | **193 passed; 7 failed** (6 laser `todo!()`s + the pre-existing recipe-type test above) | `laser-test-red.log` |
| red: 3 new glue tests against `todo!()` bodies | **200 passed; 3 failed** | `laser-glue-red.log` |
| green: runtime + glue | **203 passed**, 0 failed | `laser-test-green.log` |
| fmt + clippy (`-D warnings`) | `FMT_OK`, `CLIPPY_EXIT:0` | `laser-clippy.log`, `laser-clippy2.log`, `laser-fmt.log` |
| package ×2 (+ comment-only rebuild ×2 after the in-game legs: one stale
doc sentence in `runtime.rs`, no code change — the delivered bytes differ
from the e2e build only in that comment) | byte-identical **431,722 B**,
sha256 `39ff99f4…` both runs, 492 entries | `laser-package-rebuild.log`,
`laser-package-rebuild2.log` (first builds: `laser-package.log`,
`laser-package-second.log`) |
| check + fits (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`; every slot-routed step left `BUILD_LOCAL` unset) | exit 0: `oritech 0.2.24 … 11cd443 made for` | `laser-check.log` |
| verify-sdk-package / carry --check | exit 0, 492 entries / 482 files, 0 differ | (this run) |

### In-game verdicts (0.2.24 bytes)

```
== LA: an unfuelled generator beside an aimed, assembled arm moves nothing ==
  unfuelled: generator 0 FE, arm 0 FE aimed at the drill, drill 0 FE progress 0, nothing moved
== LB: aimed at air (the drill block removed) the arm fires nothing and keeps the generator's FE ==
  aimed at air: generator FE kept in the arm (3648 FE), nothing fired, the target cell is air
== LC: aimed at an unassembled drill the buffer rises through the arm but the machine makes nothing ==
  unassembled drill: buffer rose to 6272 FE through the arm (no prime), progress 0, no raw nickel
== LD: assembled, the generator-fed arm drills one raw nickel with no prime ==
  the arm-fed drill completed one raw nickel (buffer 896 FE, progress 0 into the next)
== LE: frozen, one coal accounts for every FE: 20,480 FE per nickel through the arm ==
  accounting: 51200 FE = generator 9440 + arm 20000 + drill buffer 256 + drill spent 21504 FE (20480 for one raw nickel + 1 steps of the next), every FE through the arm, no prime
  the node block is unconsumed at (37,99,18) after the arm-fed leg
PASS: … EXIT:0                                    (e2e-laser-default.log)
SELFTEST_LASER=1 → FAIL: OUT0 is 'oritech:raw_nickel x1', expected
'oritech:raw_nickel x2' → EXIT:1                 (e2e-laser-selftest.log)
```

Fail-capable five ways: unfuelled nothing moves (LA), aimed at air the
arm spends nothing (LB), unassembled the machine makes nothing (LC),
the frozen one-coal conservation is exact to the FE (LE: a firing at
any other rate, or a prime anywhere, breaks the sum), and
`SELFTEST_LASER=1`. The drill/ore/refinery/machine legs stay green in
the same run. No screenshot: the run is `--offscreen` headless parsed
assertions, as every slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:laser_arm_block` machine | tested | LA–LE above; buffer, one core, aim, readout |
| drill FE feed route | tested | generator → arm (1,024 insert) → drill buffer past its 0 limit at 128 FE a firing; one nickel for exactly 20,480 FE, node unconsumed |
| `oritech:atomic_forge_block` as a laser target | implemented, not exercised | registered `IgnoringLimit` consumer (unit-tested rule; no drill-shaped rig in this leg) |
| laser mining / hunter / budding behaviours, arm addons + redstone gate | not ported | deviation 3/7; the arm's three slots stay inert |
| `oritech:laser_target_designator` item | not ported | deviation 2; next slice |
| deep drill (0.2.23) / ores / refinery legs | tested (unchanged) | DA–DE and the slice-1…14 scenario green in the same run |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged, not re-litigated |

`## Upstream defects fixed` (0.2.24): none found in the mod. The
partial-room full firing cost (deviation in the table above) is
upstream behaviour, kept and unit-pinned.

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.24)

> The Enderic Laser arm feeds the Deep Drill: a controller plus one
> core, a 20,000 FE buffer a generator beside it fills at 1,024 a call,
> aimed at one machine it hands 128 FE a tick — past the drill's 0
> insert limit, upstream's `insertIgnoringLimit` on the drill's saved
> buffer. A generator-fed arm aimed at the assembled nickel-targeted
> drill raises its buffer with no prime and drills exactly one raw
> nickel for exactly 20,480 FE through the arm (one coal accounts for
> every FE at the frozen snapshot); unfuelled, aimed at air, and
> unassembled-drill controls make nothing. The arm's mining, hunter
> mode, addons and the designator item are not ported. Package
> 431,722 B, sha256
> `39ff99f43811520a59e0ca9c30bfc813d996ed4a5d6cb37866eccc9956332874`.

## Next slice

**The target designator item — decide by surface first.** Gap line:
slice 16 deviation 2 (aim is set by the harness command `/oritech
target`; upstream's player path is `LaserTargetDesignator` storing
`oritech:target_position` — a `BlockPos` data component,
`ComponentContent.java:23-24` — on the held stack and applying it to
the clicked arm). First gate on the pin's component surface: whether a
package can register a new persistent `BlockPos` component type
(`hook:component_types` in `surface.json`, `ItemResource::with_component`
in the SDK crates) and read it back in `right_click_block` with its
click-position semantics intact. The in-game assertion that would
prove it: click the assembled drill with the designator in hand, click
the arm with it, and the arm's readout names the drill and a
generator-fed arm raises the drill's parsed buffer with no
`/oritech target` command anywhere in the leg; clicking air stores
nothing, and `SELFTEST_…` inverting the stored position's readout
fails EXIT:1. Absent the component-registration part →
`blocked(<symbol>)` per part; the fallback family is then the bio/fuel
generators (the `fuelgen/` recipes, FINDINGS.md), same assertion shape
as slice 16's.

## Slice 17 — the target designator item (0.2.25, SDK 11cd443)

**The family:** slice 16's `## Next slice` above, taken as written —
surface first, then the item. Pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape plus one item
Part. Version 0.2.24 → **0.2.25**. The laser leg (LA–LE) now aims the arm
by designator clicks alone — no `/oritech target` anywhere in it — and
LB–LE's frozen accounting is unchanged.

First, two corrections to slice 16's record, proved from the artefact:
the item's id is **`oritech:target_designator`** (jar lang
`item.oritech.target_designator`, jar model/texture
`assets/oritech/{models/item,textures/item}/target_designator.*`), not
`oritech:laser_target_designator` as slice 16's deviation 2 wrote; and a
designator click on the arm *without* a stored position does not store
nothing — it stores the arm's own position (below).

### Upstream designator semantics (re-derived from the tree + jar)

Source: `Rearth/Oritech` v1.2.13 (`4069b6d`), read beside the licence-cache
jar (lang, model, texture byte-compared by `tools/carry_content.py`).

| Fact | Upstream file | This port |
|---|---|---|
| item stacks to 1 | `ItemContent.java:41` (`stacksTo(1)`), class `LaserTargetDesignator` | declaration `max_stack_size: 1` over the iron-ingot template |
| component: persistent BlockPos, `oritech:target_position` | `ComponentContent.java:23-24` (`BlockPos.CODEC`/`STREAM_CODEC`) | registered id; value a three-int list tag (deviation 5) |
| click the laser arm with a stored position → arm aims there; component stays | `LaserTargetDesignator.java:50-56` → `setTargetFromDesignator` (`LaserArmBlockEntity.java:514-518`) | `runtime::designator_click` `AimAt` → `aim_arm` |
| click any other non-air block → store the clicked position (overwrite) | `:78-85`, stores `getClickedPos()` at `:81` | `Store(clicked)` |
| click the arm with nothing stored → falls through to the store, storing the arm's own position | `:43-57` has no return on that path; `:78-85` runs | `Store(clicked)` (deviation 1) |
| click air → nothing (`super.useOn`, no `use` override) | `:78-87` | `use_on` never fires; `Nothing` |
| hunter-mode arm click cycles the mode instead of applying | `:46-49` | not ported (deviation 2) |
| drone-port click applies; power-pole click applies **and clears** the component | `:58-76` (clear at `:74`) | not ported (deviation 2) |
| apply refuses range >128, air and unbreakable targets; keeps the old aim | `trySetNewTarget` (`LaserArmBlockEntity.java:525-556`) | `aim_arm` (slice 16's `set_target`, refactored) |
| used core clicks remap to their controller (arm/power-pole only) | `:34-40`, `:527-533` | not ported (deviation 3) |
| tooltip shows `Set to: [pos]` / `No target set` | `:91-100` | not ported (deviation 6) |
| crafting recipe: processing unit + `#c:plates/plastic` + electrum/steel ingot tags | `recipe/crafting/designator.json` (generated) | not carried (deviation 7) |

### The surface verdicts (per part, this pin)

1. **Component registration — present.** `Hooks::component_types`
   (`crates/horizon-mod-vocab/src/hooks/component_types.rs:4-14`, contract
   `collect`, out `types`); the event is a `Vec<String>` of namespaced ids
   appended once before content loads — duplicates, invalid ids and the
   `minecraft` namespace stop startup
   (`crates/horizon-mod-vocab/src/hooks/notes.rs:1726`). In-tree precedent:
   `ports/ironjetpacks/src/lib.rs:639-644`.
2. **Component value + persistence — present.** `Component` trait
   (`crates/horizon-mod-vocab/src/item/item_stack.rs:7-18`) with
   `ItemStack::get`/`set` (`:263`,`:277`) over the stack's own NBT patch;
   `ItemResource::with_component` /
   `component` (`crates/horizon-mod-vocab/src/content/resource.rs:352-369`,
   `:173`) are the same patch through the resource handle. Custom values
   are raw NBT compared type-for-type (`:397-401`); they must fit the
   network reader limits (`notes.rs:1726`). The patch is part of the stack,
   so it saves with the inventory.
3. **Hand write-back — present.** `ItemPlace::PlayerHand::edit`
   (`crates/horizon-mod-vocab/src/block/item_place.rs:598-628`) edits the
   held stack's components in place inside a transaction; the
   `with_component` + `place.exchange` route is the documented alternative
   (`resource.rs:346-351`). Precedent at this pin:
   `ports/ironjetpacks/src/lib.rs:279-313`.
4. **Use-on click — present, item-scoped.** `ItemPart::use_on`
   (`crates/horizon-mod-vocab/src/hooks/use_item.rs:33-42`, scope `item`,
   key `stack`; `UseOnEvent` carries stack/pos/face/hand/player) runs where
   `ItemStack.useOn` starts, after the clicked block let the click through
   (`notes.rs:2814-2817`). Attached with `Registrar::item_part`
   (precedent `ports/measurements/src/lib.rs:89-96`, same pin). The port's
   pre-block `right_click_block` hook passes designator clicks through
   unclaimed so this position is reached (deviation 4).

No part was `blocked(<symbol>)`; the gate was open on all four pieces, so
the package changed. The bio/fuel fallback does not exist to fall back to:
this port carries no bio or fuel generator block today (only the basic and
lava generators; the jar's `fuelgen/`/`biogen/` recipe families are
unported — the one `FuelGeneratorRecipe` mention in `runtime.rs` is the
lava generator's own upstream base class).

### What was added

- `src/runtime.rs`: `DesignatorAction` + `designator_click` — five new unit
  tests (store on the drill, aim on the arm, air stores nothing with or
  without a stored position, the arm-without-stored fallthrough store, and
  the overwrite store).
- `src/support.rs`: `TARGET_DESIGNATOR` / `TARGET_POSITION` ids, the
  `TargetPosition` component descriptor (three-int list; malformed reads
  as none), `designator_use_on` (server-only store via hand edit, apply via
  `aim_arm`), the `set_target` → `aim_arm` refactor (command behaviour
  byte-identical), the `right_click_block` designator passthrough, and the
  arm refusal now naming the designator. Two glue tests (ids, round-trip).
- `src/lib.rs`: `component_types` registering `oritech:target_position`,
  `DesignatorPart` (`ItemPart::use_on`) attached to the designator item.
- Content: `oritech:target_designator` (jar item model + texture carried
  byte for byte, authored 26.3 item definition and declaration with
  `max_stack_size: 1`, lang `Target Designator`, components tab).
  `tools/carry_content.py --check` → **486 files, 0 differ**.
- `tools/e2e.sh`: designator helpers + the LA aim by clicks (air, drill,
  arm) + `SELFTEST_DESIGNATOR=1`; the control leg refuses the arm and
  designator ids too.

### Deviations (slice 17)

1. **The brief's paraphrase vs the artefact (arm click, nothing stored).**
   The brief's TDD list said such a click "stores nothing/aims nowhere as
   upstream". Upstream stores the arm's own position there
   (`:43-85` fallthrough, table above). The artefact was followed and
   unit-pinned; a user who clicks the arm first finds the designator set
   to the arm, exactly as in the jar.
2. **Hunter, drone-port and power-pole branches not ported.** The port has
   no hunter addons, no drone port block and no power poles, so those
   `useOn` branches (`:46-49`, `:58-76`) have no counterpart; the pole's
   component-clearing (`:74`) is therefore also unported — an apply here
   keeps the stored position, upstream's arm behaviour.
3. **No used-core remap.** Upstream retargets a click on a used machine
   core to its controller (`:34-40`); the port's cores carry no `USED`
   state or controller link (assembly is a live positional scan), so a
   core click stores the core's own position — upstream's fallthrough
   store for that click when nothing is stored.
4. **Interception position.** Server-side the item Part runs at `useOn`,
   after the block — upstream's order. The one mechanical difference from
   the jar is the passthrough in `right_click_block`: every other machine
   click in this port is claimed there, and a designator click is
   explicitly not, so the block-then-item order survives. The client half
   answers `Success` unconditionally (upstream's `:27-29`): without it the
   client prediction falls through to the empty off hand, and that server
   click assembles a multiblock the player only meant to designate —
   measured in run 2 above and fixed before the green run, probe-verified
   (`assembled no` kept after a ringed-drill store click).
5. **Component shape.** Upstream persists a packed-long BlockPos codec;
   the pin keeps custom component values as the NBT tag given, so the
   position is a three-int list (the arm's saved-aim shape, slice 16
   deviation 4). It round-trips through save/network within the reader
   limits; a foreign stack carrying the packed-long form would read as no
   position here.
6. **No hover tooltip.** Upstream's `Set to: [pos]`/`No target set`
   (`:91-100`) needs a tooltip hook this port does not wire; the stored
   position is readable in the inventory components instead.
7. **No crafting recipe.** `designator.json` needs `oritech:processing_unit`
   and `#c:plates/plastic`, neither of which this package carries (the
   plastic chain is the recorded refinery gap), so the item is
   give/admin-obtained here, like the machines before slice 7. When the
   computing chain lands, the recipe joins it.
8. **Self-target refusal kept.** `aim_arm` still refuses the arm aiming at
   itself (slice 16's `set_target` choice); upstream's `trySetNewTarget`
   accepts distance 0. Both routes share the refusal, and the stored-arm
   click of deviation 1 therefore aims nowhere when applied — recorded
   here so the next reader does not "fix" one route only.

`## Upstream defects fixed` (0.2.25): none found in the mod. Deviation 1 is
a brief paraphrase corrected against the artefact, not a mod defect.

### TDD

| Step | Result | Log |
|---|---|---|
| red: 5 new runtime tests against the `todo!()` rule | **203 passed; 5 failed** (`not yet implemented: slice 17`) | `designator-test-red.log` |
| green: runtime | **208 passed** | `designator-test-green.log` |
| green: + glue (descriptor ids/round-trip) | **210 passed** | `designator-glue-test.log` |
| fmt + clippy (`-D warnings`) | `FMT_OK`, `CLIPPY_OK` (four format diffs fixed by hand from the check output; the remote format does not sync src back) | `designator-clippy3.log`, `designator-fmt.log` |
| package ×2 (final pair, after the off-hand fix below; the first pair at
441,726 B / `59639f78…` was superseded by it) | byte-identical **441,912 B**,
sha256 `cc892fe4…`, 496 entries, no `Cargo.lock` | `designator-package3.log`, `designator-package4.log` |
| check + fits (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`; every slot-routed step left `BUILD_LOCAL` unset) | exit 0 ×2, `11cd443 made for` | `designator-check-fresh2.log` |
| verify-sdk-package / carry --check | exit 0, 496 entries / 486 files, 0 differ | (this run) |
| launcher build | `oritech 0.2.25` compiled (`native-11cd443-c7034f…`); `strings liboritech.so` shows `Position stored` | `designator-launcher-build2.log` |
| designator probe (east-face store + arm aim on a ringed drill) | store `{"oritech:target_position":[36,100,18]}`, arm `target [36, 100, 18]`, drill stays `assembled no` after the click | `designator-probe2.log` (scratch, moved out of the evidence dir) |
| e2e default | **PASS + EXIT:0** (whole scenario, LA–LE included) | `e2e-designator-default4.log` |
| e2e `SELFTEST_DESIGNATOR=1` | **FAIL + EXIT:1** — stored `{"oritech:target_position":[36,100,18]}`, expected `[36,100,19]` | `e2e-designator-selftest.log` |
| e2e `SELFTEST_LASER=1` | **FAIL + EXIT:1** — `OUT0 is 'oritech:raw_nickel x1', expected 'x2'` | `e2e-designator-selftest-laser.log` |

Failed attempts kept as evidence (each root-caused, none a port defect
except the off-hand assembly, which was one): run 1 FAIL at the drill
click (`look-at-block`: the south face is occluded by the ring core at
(36,101,17) — the leg now clicks the ring-free east face);
run 2 FAIL `ASSEMBLED is 'yes', expected 'no'` at LA (the client
prediction fell through to the empty off hand and assembled the drill —
fixed by the client-side SUCCESS above, deviation 4's mechanism);
run 3 FAIL at AB (single-shot `atomic_assemble` click raced; the helper
now retries like its siblings, assertion unchanged);
one selftest attempt FAIL at OC/OD (ore_platinum feature placement
randomness; passed on rerun and in every other run).

### In-game verdicts (0.2.25 bytes, `e2e-designator-default4.log`)

```
  designator after air click: none
  designator interact(36,100,18): {"ok":true,"block":"oritech:deep_drill_block"}
  designator after drill click: {"oritech:target_position":[36,100,18]}
  designator interact(30,100,18): {"ok":true,"block":"oritech:laser_arm_block"}
  designator: air stored nothing, the drill click stored [36,100,18] on the stack, the arm click aimed the arm at the drill
  info(30,100,18): Enderic Laser at [30, 100, 18]: 0/20000 FE, assembled yes core oritech:machine_core_2 quality 2, target [36, 100, 18], addons none, t=31525
  info(36,100,18): Deep Drill at [36, 100, 18]: 0/20000 FE, assembled no core empty quality 0, progress 0 recipe none, node oritech:resource_node_nickel, out empty, addons none, t=31629
  unfuelled: generator 0 FE, arm 0 FE aimed at the drill, drill 0 FE progress 0, nothing moved
  aimed at air: generator FE kept in the arm (3648 FE), nothing fired, the target cell is air
  unassembled drill: buffer rose to 6400 FE through the arm (no prime), progress 0, no raw nickel
PASS: … EXIT:0                                    (e2e-designator-default4.log)
SELFTEST_DESIGNATOR=1 → FAIL: the designator stored
'{"oritech:target_position":[36,100,18]}', expected [36,100,19] → EXIT:1
SELFTEST_LASER=1 → FAIL: OUT0 is 'oritech:raw_nickel x1', expected
'oritech:raw_nickel x2' → EXIT:1
```

Fail-capable five ways: air stores nothing (parsed stack), the stored
position is parsed verbatim off the stack, the arm's parsed TARGET is the
drill, the drill stays unassembled through the store click (the off-hand
counterfactual of run 2), and both selftests. The generator-fed transfer
(LD: one raw nickel for exactly 20,480 FE through the designator-aimed
arm, no `/oritech target` and no prime in the leg; LE's frozen one-coal
accounting) is slice 16's, unchanged. No screenshot: the run is
`--offscreen` headless parsed assertions, as every slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:target_designator` item | tested | LA0 below: air stores nothing, drill click stores `[36, 100, 18]` parsed from the held stack, arm click aims (parsed TARGET) |
| `/oritech target` harness aim | superseded in the leg | slice 16 deviation 2 closed for the player path: LA–LE run with no `/oritech target` anywhere; the command remains as a harness control beside `energy|fluid|slot` |
| laser mining / hunter / budding behaviours, arm addons + redstone gate | not ported | slice 16 deviations 3/7, unchanged |
| deep drill (0.2.23) / ores / refinery legs | tested (unchanged) | DA–DE and the slice-1…14 scenario green in the same run |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged, not re-litigated |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.25)

> The Target Designator aims the Enderic Laser arm: clicking any block
> stores its position on the designator stack as `oritech:target_position`,
> clicking the arm then aims it there, and clicking air stores nothing.
> The laser leg now runs on clicks alone — a generator-fed arm aimed by
> two designator clicks drills one raw nickel for exactly 20,480 FE with
> no `/oritech target` command anywhere in it. The hunter, drone-port and
> power-pole designator branches are not ported (no such blocks or addons
> here), and the item has no crafting recipe until the computing chain
> lands. Package 441,912 B, sha256
> `cc892fe4157b5ef0659493593cc8fed41270577229c5719d74d3c3561c7fc3f3`.

## Next slice

**The laser arm's mining behaviour — decide by surface first.** Gap line:
slice 16 deviation 3 (explicit aim only; the arm's other behaviours —
mining blocks into its three slots, energizing budding blocks, the hunter
mode — are not ported, so a target with no FE buffer is inert here where
upstream would mine it). It fits the tier because it is the same machines
shape on the same rig: the arm already ticks assembled-only, its three
slots are declared (inert), and upstream's mining cost/target advance are
pure rules in `LaserArmBlockEntity` (`findNextBlockBreakTarget`,
`fireAtBlocks`, `blockBreakEnergyBase`/`blockBreakHardnessExponentialFactor`
in `OritechConfig`) that the next agent reads from the tree before coding.
The in-game assertion that would prove it: a generator-fed assembled arm
aimed (by designator clicks) at a lone placed stone block mines it —
parsed `/oritech info` shows `minecraft:stone x1` in the arm's first slot
and the target cell reads `minecraft:air`, with the arm's buffer falling
by exactly the jar's mining cost for that block's hardness; a target with
no buffer stays inert for the FE path (LC's control, re-read), and
`SELFTEST_…` inverting the mined count fails EXIT:1.

## Slice 18 — the laser arm's mining behaviour (0.2.26, SDK 11cd443)

**The family:** slice 17's `## Next slice` above, taken as written —
surface first, then the mining behaviour. Pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape on the same
rig (the assembled arm, its buffer, its three declared slots). Version
0.2.25 → **0.2.26**. Slice 16 deviation 3 is closed for mining.

### Upstream mining semantics (re-derived from tree v1.2.13 `4069b6d` + jar)

| Fact | Upstream file | This port |
|---|---|---|
| target refused when Manhattan > range (128), hardness (`defaultDestroyTime`) < 0, or the block is air | `LaserArmBlockEntity.trySetNewTarget` (`:535-539`) | `laser_in_range` + `aim_arm` + `laser_minable` |
| needed progress = `(int)(blockBreakEnergyBase * hardness^blockBreakHardnessExponentialFactor * efficiency)` | `:541`; base 1024 (`OritechConfig.java:406`), exponent 0.5 (`:33-35`), efficiency 1 here (no arm addons ported) | `laser_block_break_energy` (truncating cast, saturation-guarded) |
| each firing adds `energyRequiredToFire()` = 128 progress (speed 1); the arm pays the whole firing when the behaviour fired | `LaserArmBlockBehavior.fireAtBlock:50-53`; `energyRequiredToFire` (`:506-508`); `fireAtBlocks:181-183` | `laser_mining_step` + `mine_block` |
| finish: drops from `Block.getDrops(..., ItemStack.EMPTY)` into the 3-slot inventory (overflow discarded), then destroy with no drops; only the needed progress is subtracted, the overshoot carries | `finishBlockBreaking:225-264` (`:226` subtract, `:249-252` insert) | `destroy_block(..., None, collect)` + `insert_drops` + progress carry |
| stone (hardness 1.5) needs `(int)(1024*sqrt(1.5)) = 1254` → ten firings, 1,280 FE paid, 26 progress carried | above | unit-pinned; measured in game (LF/LG) |
| exclusions: FE-storage targets transfer instead; `minecraft:target` + bedrock registered noop; `laser_passthrough` tag; `laser_accelerated` budding energize; `laser_fast_break` tag cost /8; crop filter addon | `LaserArmBlockBehavior.java:35-65`, `:543-544` | transfer stays slice 16's; target/bedrock noop in `laser_minable`; the three tag families and the crop filter are not ported (deviation 2) |

**Brief-vs-artefact correction:** the brief's assertion said the mined
stone lands as `minecraft:stone x1`. Upstream rolls the block's loot
with an empty tool (`ItemStack.EMPTY`, `:238`): in 26.3's stone table
the stone itself is the silk-touch child, so the empty-tool drop is one
`minecraft:cobblestone` — the same result the jar gives. The artefact
was followed; the drop asserted in game is `minecraft:cobblestone x1`.

### The surface verdicts (per part, this pin)

1. **Hardness read — present.** `BlockStates::destroy_speed`
   (`crates/horizon-mod-vocab/src/block/block_states.rs:123-126`:
   "stone 1.5, obsidian 50, -1 for [unbreakable]"), reached via
   `host.block_states()` on `level.block_state(host, pos)`.
2. **Block removal + drop capture — present, one call.**
   `LevelRef::destroy_block(host, pos, drop=true, tool=None,
   collect=true)` (pin `crates/horizon-mod-vocab/src/host/levels.rs:1073`):
   runs the loot once and returns the collected stacks without spawning
   item entities; `None` = nothing broke. Upstream's
   getDrops+destroy(false) with an empty tool maps to this single path.
3. **Drop insertion into the arm's slots — present.**
   `entity.item_slot` / `set_item_slot` inside `host.transaction` from
   `level_tick_post` (the arm BE is out of the world during its own
   tick), the `insert_slot` rule into slots 0..3, overflow discarded.
4. **Parsed readback — present.** The laser readout now prints
   `progress N, slot0 …, slot1 …, slot2 …` (`laser_line` +
   `tools/parse_info.py`).

No part was `blocked(<symbol>)`; the gate was open on all four pieces,
so the package changed.

### What was added

- `src/runtime.rs`: `LASER_ARM_BLOCK_BREAK_ENERGY_BASE` (1024),
  `LASER_ARM_HARDNESS_EXPONENT` (0.5), `laser_block_break_energy`,
  `laser_minable`, `LaserMiningStep`, `laser_mining_step` — four new
  unit tests (stone 1254 / dirt 724 / hardness 100, ten firings paying
  1280 with 26 carried, an arm under one firing inert, air/bedrock/
  target/unknown-hardness refusals).
- `src/support.rs`: `KEY_MINING_PROGRESS` + `LaserArmSaved::mining_progress`
  (round-trip), `mine_block` (hardness read, minable gate, one firing;
  on a finish destroy+collect with an empty tool, insert into the three
  slots discarding overflow, pay 128 FE, keep the overshoot), the
  no-buffer branch of `fire_lasers` routed to it, `aim_arm` refusing
  hardness < 0, and the readout's new fields. The FE-transfer path
  (slice 16) is untouched.
- `tools/parse_info.py` + `tools/e2e.sh`: phases LF (aimed+unfuelled
  inert), LG (fuelled+unaimed only fills; frozen at 2,112 FE, aimed by
  designator clicks, mines for exactly 1,280 FE), LH (bedrock refused
  and inert) + `SELFTEST_MINING=1`.

### Deviations (slice 18)

1. **Progress is saved.** Upstream's break progress is a transient
   field (not in `saveAdditional:558-577`); the port persists
   `mining_progress` in the arm's compound, so a reload mid-block
   continues instead of restarting. The visible in-game rule is
   upstream's.
2. **Tag families not ported.** `laser_passthrough` (the jar tag is
   `#c:glass_blocks`/`#c:glass_panes`/`#c:buds` — `c:` tags do not
   exist in 26.3), `laser_accelerated` budding energizing, and
   `laser_fast_break` (/8 cost; no such tag file in the jar) have no
   counterpart here, and there is no crop-filter addon. A glass block
   aimed at would be mined where upstream passes through.
3. **No `oritech:laser` recipe transform, no silk/yield addons.**
   Upstream rewrites drops through the `oritech:laser` recipe type
   (`:241-247`) and the arm's addons; neither exists in this port, so
   drops are the block's plain empty-tool loot.
4. **Fluid targets are not special-cased.** Target-setting upstream
   excludes only the air block; a fluid block would be a minable target
   with empty drops. Recorded, not exercised.
5. **A refused destroy keeps the reached progress.** If
   `destroy_block` refuses the write on the finishing firing, the arm
   keeps the progress past the threshold and pays nothing for that
   firing (the block still stands); upstream has no such refusal path.

`## Upstream defects fixed` (0.2.26): none in the mod. The
cobblestone drop is the brief's paraphrase corrected against the
artefact (above), not a mod defect.

### TDD

| Step | Result | Log |
|---|---|---|
| red: 4 new runtime tests against `todo!()` rules | **210 passed; 4 failed** | `lasermining-test-red.log` |
| red: 2 new glue tests | **212 passed; 2 failed** | `lasermining-glue-red.log` |
| green: runtime + glue | **214 passed**, 0 failed | `lasermining-test-green.log`, `lasermining-glue-green.log`, re-verified `lasermining-respawn-test2.log` |
| fmt + clippy (`-D warnings`) | `FMT_CLIPPY_EXIT:0` (respawn re-run) | `lasermining-lint3.log`, `lasermining-respawn-lint.log` |
| package ×2 (respawn re-run, byte-identical) | **445,764 B**, sha256 `452940e9…`, 496 entries, no `Cargo.lock` | `lasermining-package1.log`, `lasermining-package2.log`, `lasermining-respawn-package.log` |
| check + fits (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`; slot steps test/lint/build left `BUILD_LOCAL` unset and forwarded) | exit 0 ×2, `11cd443 made for` | `lasermining-check.log`, `lasermining-respawn-check.log` |
| verify-sdk-package / carry --check | exit 0, 496 entries / 486 files, 0 differ | `lasermining-respawn-verify2.log`, `lasermining-respawn-carry.log` |
| launcher build | `oritech 0.2.26` compiled; `strings liboritech.so` shows `laser_mining_step`/`slot0` | `lasermining-launcher-build.log` |
| e2e default (local slot via `build-slot.sh run --step e2e`; the remote e2e leg exits `missing horizon-ctl`) | **PASS + EXIT:0** (whole scenario, LF/LG/LH included) | `e2e-lasermining-default2.log` |
| e2e `SELFTEST_MINING=1` | **FAIL + EXIT:1** — `SLOT0 is 'minecraft:cobblestone x1', expected 'x2'` | `e2e-lasermining-selftest.log` |

Failed attempt kept as evidence: the first default run
(`e2e-lasermining-default.log`, EXIT:1) died in LF setup — the OC/OD
end-stone fill occluded the mining arm's click face
(`no face of block [43, 100, 20] is visible from here`). Harness fix
only (clear that volume, click the south face): the LF/LG/LH
assertions are unchanged, and no port code moved.

### In-game verdicts (0.2.26 bytes, `e2e-lasermining-default2.log`)

```
== LF: … mines a lone stone for exactly the jar's cost ==
  aimed and unfuelled: arm 0 FE, progress 0, stone intact, slot0 empty
== LG: fuelled and unaimed the arm only fills; frozen, aimed … ==
  unaimed and fuelled: the generator filled the arm to 1728 FE, the stone is intact
  frozen at 2112 FE with the generator gone; the designator aimed the arm at the stone
  mined: target cell reads minecraft:air, slot0 minecraft:cobblestone x1, progress 26 carried, buffer 2112 -> 832 FE (exactly 1280 spent)
== LH: bedrock in the mined cell is refused and inert ==
  bedrock: aim refused (target unchanged), buffer held at 832 FE, the block intact
PASS: … EXIT:0
SELFTEST_MINING=1 → FAIL: SLOT0 is 'minecraft:cobblestone x1', expected 'x2' → EXIT:1
```

Fail-capable four ways: aimed+unfuelled moves nothing (LF),
fuelled+unaimed only fills (LG), the frozen buffer falls by exactly
1,280 FE for exactly one cobblestone with the target cell air and 26
progress carried (LG), bedrock is refused at aim and inert (LH), plus
`SELFTEST_MINING=1`. The drill/laser/designator legs (LA–LE) stay
green in the same run, with the generator-fed designator-aimed arm
still drilling one raw nickel for exactly 20,480 FE. No screenshot:
the run is `--offscreen` headless parsed assertions, as every slice
here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:laser_arm_block` mining behaviour | tested | LF/LG/LH above: cost 1254 needed / 1280 paid, cobblestone x1 in slot 0, target cell air, 26 progress carried, unfuelled/unaimed/bedrock controls inert |
| laser FE feed (slice 16) + designator aim (slice 17) | tested (unchanged) | LA–LE green in the same run |
| hunter mode, budding energize | not ported | slice 16 deviation 3 remainder; next slice |
| laser arm addons (speed multiplier) + redstone gate | tested | slice 19, phases LI/LJ/LK: 1536 FE with the speed addon vs 1280 without, direct-signal and Control Unit gates inert then resuming |
| `oritech:laser` drop-transform recipes, silk/yield/crop addons | not ported | deviation 3 |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review

## Changelog (0.2.26)

> The Enderic Laser arm mines: aimed at a block with no FE buffer it
> fires 128 FE of break progress a tick — a lone stone (hardness 1.5,
> `(int)(1024*sqrt(1.5)) = 1254` needed) breaks after ten firings for
> exactly 1,280 FE, its empty-tool drop (one cobblestone) lands in the
> arm's first slot, the target cell reads air and 26 progress carries
> to the next block. Aimed-and-unfuelled, fuelled-and-unaimed and
> bedrock controls all stay inert. Package 445,764 B, sha256
> `452940e9b0158880e9cc15b2738cb8bfff30bcaf2aca4d2b6ec0424628a52db8`.

## Next slice

**The laser arm's remaining behaviours — decide by surface first.**
Gap line: slice 16 deviation 7 / slice 18 coverage (hunter mode,
budding energizing, arm addons + redstone gate still not ported; the
arm's addon slot at `(-1,0,0)` with its speed multiplier on
`energyRequiredToFire` and redstone control are the unported rest).
It fits the tier because it is the same machines shape on the same
rig: the arm already ticks assembled-only with a saved addon slot
scan to mirror from the other machines, and upstream's addon maths
(`BaseAddonData` speed/efficiency, `energyRequiredToFire` at
`:506-508`) is a pure rule. The in-game assertion that would prove it:
a generator-fed assembled arm with a speed addon in its slot mines the
same lone stone for the addon's exact changed cost (parsed buffer fall
before/after, slot 0 cobblestone x1, target cell air), the same rig
without the addon paying 1,280 FE, and `SELFTEST_…` inverting the
spent FE fails EXIT:1. Absent a part → `blocked(<symbol>)` per part;
the fallback family is then the bio/fuel generators (the `fuelgen/`
recipes, FINDINGS.md), same assertion shape as slice 16's.

## Slice 19 — the laser arm's addons and redstone gate (0.2.27, SDK 11cd443)

**The family:** slice 18's `## Next slice` above, taken as written —
surface first, then the arm's addon slot and redstone control. Pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape on the same
rig (the assembled arm, its buffer, its three declared slots, slices
5–6's addon scan and gate). Version 0.2.26 → **0.2.27**. No content
change: both addon blocks this slice needs already ship (slice 5's speed
addon, slice 6's Control Unit Addon); `carry_content.py --check` stays
486 files, 0 differ. Slice 16 deviation 7 is closed for the speed
multiplier and the redstone gate; hunter mode and budding energizing
remain (deviation 3's remainder).

### Upstream addon + redstone semantics (re-derived from tree v1.2.13 `4069b6d` + jar)

| Fact | Upstream file | This port |
|---|---|---|
| one addon slot at `(-1,0,0)`, rotated by facing-opposite | `getAddonSlots` (`LaserArmBlockEntity.java:701-706`), `getFacingForAddon` (`:680-684`); the arm implements `MachineAddonController` (`:82-84`) | `LASER_ARM_ADDON_OFFSET` + `addon_slots()` (unrotated, deviation 1) |
| addon stats are the shared gather; the arm's extras are quarry/hunter/yield/crop/silk/combi counters | `gatherAddonStats` (`:468-480` → `MachineAddonController.java:215-265`) | slices 5–6's `Addons::gather` over the slot scan; the special kinds' blocks are not carried (deviation 5) |
| one firing costs `(int)(energyPerTick * (1/speed))` | `energyRequiredToFire` (`:506-508`); base 128 (`OritechConfig.java:407`) | `laser_firing_energy` (f32 ops in the jar's order) |
| speed addon: settings speed 0.5 / efficiency 1.2 → gathered 2/3 and 1.2 (additive default) → firing **192**, needed ×1.2 | `BlockContent.java:246`; `OritechConfig.additiveAddons` default true (slice 5) | unit-pinned: stone needs 1504, eight firings pay 1536, carry 32 |
| needed break progress × gathered efficiency | `:541` | `laser_block_break_energy(hardness, efficiency)` |
| each firing adds `energyRequiredToFire()` progress; transfer caps at it; the arm pays it whole; the tick needs it stored | `LaserArmBlockBehavior.java:50-53`, `:82`; `fireAtBlocks:181-183`; `serverTick:161` | `laser_mining_step`/`laser_transfer` take the firing energy; the tick gate and `fire_lasers` derive it from the slot |
| redstone: `serverTick` fires only `if (!redstonePowered && …)`; the field is saved as `redstone` | `:161`, `:209-211`, `:994-997`, `:566` | `LaserArmSaved.redstone_disabled`, saved under the shared `oritech.redstone` key (deviation 4) |
| push 1 (no addon): the arm block's own neighbour signal | `LaserArmBlock.neighborChanged` (`LaserArmBlock.java:92-102`); `hasRedstoneControlAvailable()` always true (`LaserArmBlockEntity.java:970-973`) | `has_neighbor_signal` at the arm's position, each tick |
| push 2: a Control Unit Addon in the slot pushes its own neighbour signal, mode `INPUT_CONTROL` by default | `RedstoneAddonBlock.java:54-64`; `RedstoneAddonBlockEntity.java:96-104`, `:28` | slice 6's gate shape at the arm's slot cell |

**Brief-vs-artefact corrections (two, both measured):** the Synergy
Matrix (ultimate addon) firing is **223**, not the decimal 224: its
gathered speed is the f32 `0.57142860…`, whose reciprocal rounds one ulp
below 1.75, and the jar's `(int)` cast truncates `223.99998…`. The speed
addon's reciprocal lands on 1.5 exactly, hence its clean 192. And the
second mined cobblestone lands in **slot 1**, not merged into slot 0:
the port's `insert_slot` (upstream `SimpleInventoryStorage.insert`)
answers the first empty slot before any partial stack (`runtime.rs:1543-1545`).

### The surface verdicts (per part, this pin)

1. **Addon registration + slot read — present.** `machine_speed_addon`
   and `machine_redstone_addon` are carried blocks with settings
   (slices 5/6); `connected_addons`/`gathered` scan any machine in
   `addon_slots()` — the arm needed only its entry. Held-addon clicks
   place through the generic `place_addon` (no new click code).
2. **Neighbour signal read — present.** `LevelRef::has_neighbor_signal`
   at the addon slot is slice 6's gate (`support.rs:696`); the same call
   at the arm's own position is push 1.
3. **Multiplier application points — present.** The tick gate
   (`energy >= firing`), the transfer cap and whole-firing cost
   (`laser_transfer`), and the mining step (progress and cost) all take
   the gathered firing energy; needed progress takes the gathered
   efficiency.
4. **Saved state + parsed readout — present.** The disabled flag saves
   every tick (`oritech.redstone`, slice 6's key) and `laser_line`'s
   `AddonView` now gets the real scan (`AddonView::of_laser`: the
   `redstone` field shows when disabled by either path or a control
   unit is connected).

No part was `blocked(<symbol>)`; the gate was open on all four pieces,
so the package changed. The bio/fuel fallback still does not exist to
fall back to (slice 17's note stands: no bio or fuel generator block is
carried).

### What was added

- `src/runtime.rs`: `LASER_ARM_ADDON_OFFSET`, `laser_firing_energy`,
  `laser_redstone_disables`; `laser_block_break_energy` gains the
  efficiency factor, `laser_mining_step` and `laser_transfer` take the
  firing energy — six new unit tests (speed addon 192/1504/eight
  firings/1536/carry 32, efficiency addon 1045 at the same 128, ultimate
  223, the 192 transfer cap and its 191 refusal, the redstone truth
  table, the slot offset). Slice 18's tests re-signed to the new
  parameters, values unchanged.
- `src/support.rs`: `LaserArmSaved.redstone_disabled` round-trip,
  `laser_arm_disabled` (direct signal OR powered connected control
  unit), the tick and `fire_lasers` deriving and gating on the gathered
  firing energy, `mine_block` taking the gathered `Addons`, the laser
  readout's real scan, and two glue tests (flag round-trip, gate text).
- `tools/e2e.sh`: phases LI (speed addon mines for exactly 1536), LJ
  (direct redstone block holds buffer and progress exact, removal
  resumes at the addon cost), LK (Control Unit Addon swapped in beside a
  redstone block holds exact; removal mines at the baseline 1280) +
  `SELFTEST_ARMADDON=1`. Harness hardening only: `designator_click`
  retries its teleport-then-look three times (below).

### Deviations (slice 19)

1. **The slot is unrotated.** Upstream rotates `(-1,0,0)` by
   facing-opposite; this port models no facing (slice 5 deviation 1,
   the arm core's own deviation).
2. **The gate is OR-combined and re-derived each tick.** Upstream's two
   pushes write one field last-writer-wins: a control-unit push of
   `false` would enable the arm even with a direct signal present.
   Here either source powered disables, and a removed signal releases
   at the next tick (slice 6 deviation 2's pattern).
3. **A capacitor addon in the arm's slot is inert here.** Upstream's
   `updateEnergyContainer` would raise the arm's capacity and insert
   rate; the declared 20,000/1,024 buffer stands (breadth beyond this
   slice's speed+redstone scope; burst and chambers are inert upstream
   for the arm too — nothing consumes them there).
4. **Saved key.** The flag saves under the port-wide `oritech.redstone`
   byte; upstream's arm saves its own plain `redstone` key.
5. **Hunter / yield / silk-touch / quarry / crop-filter / combi addons
   are not carried** — their blocks are outside `ADDON_BLOCKS` (slice 5
   deviation 6), so the scan ignores them. Hunter mode and budding
   energizing are the next slice's surface question.

`## Upstream defects fixed` (0.2.27): none in the mod. The ultimate
addon's 223 is the jar's own float arithmetic (above), not a defect;
the slot-1 drop is upstream's insert order, not a defect.

### TDD

| Step | Result | Log |
|---|---|---|
| red: 6 new runtime tests (`todo!()` bodies; slice 18 tests re-signed) | **215 passed; 5 failed** (the slot-offset test passed at once — its const and table entry landed in the same edit) | `armaddons-test-red.log` |
| green: runtime | **220 passed** (the ultimate-addon expectation corrected 224 → 223 on the measured float result, above) | `armaddons-test-green.log`, `armaddons-test-green2.log` |
| red: 2 new glue tests | **220 passed; 2 failed** | `armaddons-glue-red.log` |
| green: glue | **222 passed**, 0 failed | `armaddons-glue-green.log` |
| fmt + clippy (`-D warnings`) | exit 0 after removing the now-unused `LASER_ARM_ENERGY_PER_TICK` support import and passing `&Addons` to `mine_block` (clippy's 7-argument limit) | `armaddons-lint.log`, `armaddons-lint2.log`, `armaddons-lint3.log` |
| package ×2 | byte-identical **448,747 B**, sha256 `162c3538…`, 496 entries, no `Cargo.lock` | `armaddons-package1.log`, `armaddons-package2.log` |
| check + fits (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`; slot steps test/lint/build left `BUILD_LOCAL` unset and forwarded) | exit 0 ×2, `11cd443 made for` | `armaddons-check.log` |
| verify-sdk-package / carry --check | exit 0, 496 entries / 486 files, 0 differ | `armaddons-verify.log`, `armaddons-carry.log` |
| launcher build | `oritech 0.2.27` compiled (`native-11cd443-ead1cef…`); `strings liboritech.so` shows `laser_redstone_disables`/`laser_firing_energy`. (The prescribed `generate-lockfile --offline` failed on an uncached `bytemuck`; the launcher build succeeded regardless and is the evidence.) | `armaddons-launcher-build.log` |
| e2e default (local slot via `build-slot.sh run --step e2e`; the remote e2e leg exits `missing horizon-ctl`) | **PASS + EXIT:0** (whole scenario, LI/LJ/LK included) | `e2e-armaddons-default3.log` |
| e2e `SELFTEST_ARMADDON=1` | **FAIL + EXIT:1** — `the speed-addon arm spent 1536 FE (5376 -> 3840), expected exactly 1280` | `e2e-armaddons-selftest.log` |

Failed attempts kept as evidence (each root-caused; none a port defect):
the first default run (`e2e-armaddons-default.log`, EXIT:1) reached LJ
and failed my wrong expectation that the second cobblestone merges into
slot 0 — `insert_slot` fills the first empty slot (above); the
expectations were corrected, assertions on cost unchanged. The
post-restart rerun (`e2e-armaddons-default2.log`, EXIT:1) died in LF:
`look-at-block 43 100 23 north` answered "no face … minecraft:stone at
[43, 99, 22] is in the way" under full machine load (5/5 slots, 14
waiting) — the teleport-then-look race `mine_assemble` already retries;
`designator_click` now retries the same way, assertions unchanged. One
post-restart attempt was aborted by the server restart itself (0-byte
log, overwritten by the rerun above).

### In-game verdicts (0.2.27 bytes, `e2e-armaddons-default3.log`)

```
== LI: a speed addon in the arm's slot makes it mine a lone stone for exactly 1536 FE ==
  unaimed and fuelled (speed addon): the generator filled the arm to 5184 FE, the stone is intact
  frozen at 5696 FE with the generator gone; the designator aimed the arm at the stone
  mined with the speed addon: target cell reads minecraft:air, slot0 minecraft:cobblestone x1, progress 32 carried, buffer 5696 -> 4160 FE (exactly 1536 spent)
== LJ: a redstone block beside the arm itself disables it until the signal is removed ==
  direct signal: progress 32 and buffer 4160 FE held for 60 ticks, stone intact
  signal removed: the arm mined the second stone for exactly 1536 FE more, slot0 minecraft:cobblestone x1, progress 64 carried
== LK: a powered Control Unit Addon disables the arm; without the signal it mines at the baseline cost ==
  addon signal: progress 64 and buffer 4736 FE held for 60 ticks, stone intact
  signal removed: the arm mined at the baseline cost, exactly 1280 FE, slot0 minecraft:cobblestone x1, progress 90 carried
PASS: … EXIT:0                                    (e2e-armaddons-default3.log)
SELFTEST_ARMADDON=1 → FAIL: the speed-addon arm spent 1536 FE
(5376 -> 3840), expected exactly 1280 → EXIT:1    (e2e-armaddons-selftest.log)
```

Fail-capable six ways: the unfitted rig in the same run pays exactly
1280 (LG) where the speed addon pays exactly 1536 (LI); the firing gate
itself moves (191 FE cannot fire at 192 — unit-pinned); each redstone
path holds buffer AND progress AND the target exact for 60 ticks, then
resumes for exactly the expected cost (LJ 1536, LK 1280); the parsed
`redstone disabled` field tracks both paths; and `SELFTEST_ARMADDON=1`.
The mining/drill/designator legs (LA–LH) stay green in the same run.
No screenshot: the run is `--offscreen` headless parsed assertions, as
every slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:laser_arm_block` speed addon | tested | LI: addon placed by click at `(45,100,20)`, parsed `addons speed`, frozen buffer falls exactly 1536 for one cobblestone (target air, progress 32); LG's unfitted 1280 in the same run is the differential |
| laser arm redstone gate, direct signal | tested | LJ: redstone block beside the arm holds 4160 FE and progress 32 exact for 60 ticks (`redstone disabled` parsed), removal mines the second stone for exactly 1536 more |
| laser arm redstone gate, Control Unit Addon | tested | LK: control unit beside a redstone block holds 4736 FE and progress 64 exact; removal mines at the baseline 1280 |
| `oritech:machine_speed_addon` / `machine_redstone_addon` in the arm slot | tested | LI/LK placements and readouts; both blocks were already `tested` in slices 5/6 on other machines |
| laser FE feed (slice 16), designator (17), mining (18) | tested (unchanged) | LA–LH green in the same run |
| hunter mode, budding energize, yield/silk/quarry/crop/combi addons | not ported | deviation 3 remainder / deviation 5; next slice |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review

## Changelog (0.2.27)

> The Enderic Laser arm takes its addon: a speed addon in its slot
> (`(-1,0,0)`) makes one firing cost and deliver 192 FE instead of 128
> — a lone stone then needs 1504 progress and pays exactly 1,536 FE
> over eight firings (32 carried), against the unfitted arm's 1,280 —
> and its efficiency side raises or lowers the needed progress the same
> way (`energyRequiredToFire` and `targetBlockEnergyNeeded[:541]`).
> The arm is also redstone-gated both ways upstream drives it: a signal
> beside the arm itself, or a powered Control Unit Addon in its slot,
> holds it inert with buffer and progress untouched until the signal
> goes. Hunter mode and budding energizing are not ported. Package
> 448,747 B, sha256
> `162c35389346de251594d643a11fad992471fef0a6dadea99cb93d29c770b426`.

## Next slice

**The laser arm's hunter mode and budding energizing — decide by
surface first.** Gap line: slice 16 deviation 3's remainder / slice 19
coverage (hunter mode, budding energize still not ported; the hunter
addon makes the arm scan for living targets around its head instead of
mining its aim — `fireAtLivingEntities`, `validTarget`,
`hunterRange()` = `4^min(hunterAddons,3)+0.5` at `LaserArmBlockEntity.java:189-207,323-346`
— and the `laser_accelerated` budding behaviour random-ticks the aimed
block, `LaserArmBlockBehavior.java:111-125`). It fits the tier because
it is the same machines shape on the same rig, but both parts first
gate on pin surfaces the port has not used: the hunter/special addon
blocks' content carry (jar models/textures for
`machine_hunter_addon` and kin, outside `ADDON_BLOCKS` today), an
entity scan with type/line-of-sight reads around a position, a damage
path with the jar's `damageTickBase * (1/speed)` (`:510-512`), and a
random-tick application to an arbitrary aimed block state. The
in-game assertion that would prove the hunter part: a generator-fed
assembled arm with a hunter addon beside a lone summoned hostile takes
parsed health off it by the exact per-firing damage for exactly
128 FE a firing (buffer fall exact, health read from `ctl entities`
before/after), an out-of-range hostile untouched, and
`SELFTEST_…` inverting the health fall fails EXIT:1; the budding part,
if its surface opens, aims the arm at a budding amethyst cluster and
asserts parsed growth (block state advancing only while energized).
Absent a part → `blocked(<symbol>)` per part; the bio/fuel generator
fallback still does not exist in this port (only the basic and lava
generators ship), so a fully gated slice ends with the blocked
evidence and the 0.2.27 legs green.


## Slice 20 — hunter mode and budding energizing (0.2.28, SDK 11cd443)

**The family:** slice 19's `## Next slice` above, taken as written —
surface first, then the hunter addon and the `laser_accelerated` budding
behaviour on the same arm rig. Pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape (the assembled
arm, its buffer, its one addon slot, slice 19's scan and gate). Version
0.2.27 → **0.2.28**. One new content block (`machine_hunter_addon`) and one
tag file; `carry_content.py --check` → 494 files, 0 differ. Slice 16
deviation 3's remainder (hunter + budding) is closed; the arm's other
special addons (quarry, yield, silk touch, crop filter, combi) remain.

### Upstream hunter + budding semantics (re-derived from tree v1.2.13 `4069b6d` + jar)

| Fact | Upstream file | This port |
|---|---|---|
| hunter addon block, neutral settings, counted per connected block | `BlockContent.java:254`; `getAdditionalStatFromAddon` (`LaserArmBlockEntity.java:488-489`) | `HUNTER_ADDON`, the ninth `ADDON_BLOCKS` entry, `hunter_addons(found)` |
| hunter precedence: `serverTick` hunts instead of firing at blocks while `hunterAddons > 0` | `:162-169` | the tick queues unaimed too; `fire_lasers` hunts before the block branches |
| range `4^min(hunterAddons,3) + 0.5` from the head centre | `:323-327` | `laser_hunter_range` (unit-pinned 4.5/16.5/64.5) |
| target: alive, visible, hunted, closer than range; nearest first from a 10-tick rescanned list | `validTarget` `:344-346`, `canSee` `:329-342`, `updateEntityTargets` `:383-391` | scan every firing tick: alive, `MobCategory::Monster`, not invisible, `distance_to_sqr < range²`, LOS — the per-tick scan replaces the cached 10-tick list (deviation 5) |
| default mode `HOSTILE_ONLY` = `Enemy` | `huntedTarget` `:348-361`, mode `:135` | Monster category only (deviation 3) |
| LOS skips 1.5 blocks from the head and passes non-conductors while hunting | `canSee` `:339`, `canPassThrough` `:465` | the 1.5 skip kept (a clip from inside the arm cell stops on the arm — measured, below); the pass-through is the pin's collider clip (deviation 2) |
| damage: lightning, `damageTickBase (2.0) * (1/speed)`, only when `gameTime % 10 == 0`; the firing is paid every tick a behaviour returns true | `getDamageTick` `:510-512`; `LaserArmEntityBehavior.java:34-45`; `fireAtLivingEntities:194-197` | `laser_hunter_damage_tick` + `laser_hunter_damage_due`; `EntityRef::hurt(.., "minecraft:lightning_bolt", ..)` |
| budding: a `laser_accelerated` aimed block is random-ticked, except `gameTime % 40 == 0` resets the target unpaid | `LaserArmBlockBehavior.java:42-44,111-125` | `laser_accelerated` + `laser_energize_due` + `LevelRef::block_random_tick`, before mining |
| the jar's `laser_accelerated` tag names `#c:budding_blocks`; the behaviour is registered for `minecraft:budding_amethyst` | tag file; `:127` | tag carried with that one member (deviation 6) |

### The surface verdicts (per part, this pin)

All present — no part `blocked(<symbol>)` (`hunter-gate.log`):
entity scan in range (`LevelRef::entities_in`), target type/visibility
(`classification`, `LivingRef::alive`, `is_invisible`, `eye_position`),
LOS (`LevelRef::line_of_sight`), damage (`EntityRef::hurt`),
random-tick application (`LevelRef::block_random_tick`), game time
(`LevelRef::game_time`), addon block registration (the existing
`ADDON_BLOCKS` scan + content carry).

### What was added

- `src/runtime.rs`: `HUNTER_ADDON` (ninth block, neutral settings),
  `LASER_HUNTER_DAMAGE_BASE`, `LASER_HUNTER_MAX_ADDONS`,
  `laser_hunter_range`, `laser_hunter_damage_tick` (f32, jar order),
  `laser_hunter_damage_due`, `laser_accelerated`, `laser_energize_due` —
  six new unit tests (range table, damage 2.0/3.0 at the gathered speed
  addon's 192-FE firing, cadences, the block predicate, the neutral
  settings). The support addon-count assert moved 8 → 9.
- `src/support.rs`: `hunter_addons(found)`, the unaimed queue condition in
  `tick_laser_arm`, `fire_hunter` (scan/filter/damage/pay) ahead of the
  block branches in `fire_lasers`, `energize_budding` ahead of
  `mine_block`, and one glue test (the count and the readout name).
- Content: `oritech:machine_hunter_addon` (the jar's block model, item
  model and `_off` texture, an authored single-variant blockstate, the
  26.3 item definition, block declaration, loot, lang `Hunter Addon`, the
  machines tab, both tool tags) and `data/oritech/tags/block/laser_accelerated.json`.
  494 files carried.
- `tools/e2e.sh`: `HUNTER_ADDON` in phase AA (now nine blocks), phases
  **LL** (hunter) and **LM** (budding) + `SELFTEST_HUNTER=1`; harness
  hardening in `designator_click` (deviation 7, below).

### Deviations (slice 20)

1. **The slot is unrotated, and the head is the block centre.** Slice 19
   deviation 1 stands; upstream's `laserHead` offset from the block centre
   is not modelled (this port never modelled a facing or a head position).
2. **LOS is the pin's collider clip.** Upstream's `basicRaycast` passes
   air, fluids, the `laser_passthrough` tag and — while hunting — every
   non-redstone-conductor (`canPassThrough:465`). `LevelRef::line_of_sight`
   is a collider clip (fluids ignored): a solid non-conductor blocks where
   upstream's ray would pass. The 1.5-block skip from the head is kept:
   measured in the probe (`hunter-probe3.log`, energy stuck at 12,800)
   that a clip starting inside the arm's own cell stops on the arm block
   itself, the same 1.5 `canSee` starts from (`:339`).
3. **Only `HOSTILE_ONLY` is ported** — `blocked(no-hunter-mode-cycle)`.
   The other modes (`HOSTILE_NEUTRAL`, `ALL`, `:1014-1020`) and the
   designator click that cycles them (`LaserTargetDesignator.java:46-49`)
   would replace this port's aim-apply click for a hunter-fitted arm
   (slice 17's behaviour); the brief's scope is the shipped default mode.
   Players are likewise never hunted: upstream targets them always to
   charge a chestplate (`huntedTarget:350`, the player entity behaviour's
   transfer) — not ported.
4. **No fake-player attacker, no creeper charging, no hunter looting.**
   Upstream hurts from `getLaserPlayerEntity()` (a fake player, `:273-291`,
   carrying a looting sword when yield addons are present) as
   `LIGHTNING_BOLT`; this port hurts with no causing/direct entity, sets
   no creeper's charged flag (`LaserArmEntityBehavior.java:53-63`), and
   carries no yield addon for the looting branch to read. A hunted mob's
   drops therefore have no killer.
5. **The scan runs every firing tick.** Upstream rescans its entity list
   every 10 ticks and walks a cached queue (`loadNextLivingTarget:365-381`);
   the port filters the live box each tick and takes the nearest valid.
   The observable difference is only which hostile is nearest when several
   move between rescans.
6. **Budding is `minecraft:budding_amethyst` only.** The jar's tag names
   `#c:budding_blocks` (the jar's own file lists only an optional
   `clutter:budding_onyx`) and the behaviour is registered for vanilla
   budding amethyst (`:127`); the carried tag holds that one member, and
   `laser_accelerated` is its predicate. Modded budding blocks this pack
   does not declare are not energized. The fortieth-tick reset also does
   not rescan for a new block (upstream `findNextBlockBreakTarget`); the
   port simply does not fire that tick — its single-target queue has no
   pending area to rescan.
7. **Harness hardening, not behaviour:** `designator_click` (and, after
   the first selftest attempt died at LI's core click, `feed`/`feed_south`
   via `wait_stance`) now polls `ctl state` until the reported player
   position actually is the stance before looking. Root-caused in-game: two default runs died at LF with
   `look-at-block 43 100 23 (north) never found a visible face` under full
   box load (16 on 12 cores, five e2e games), while the identical stance
   in isolation looks fine (`hunter-probe2.log`) — the agent's tracked
   position lagged the teleport, so the ray started from the previous
   stance. Assertions unchanged.
8. **Not carried:** the `_hunter` crafting recipe (its `c:plates/plastic`
   ingredient belongs to the plastic chain this port does not carry, so
   the file could never resolve), the `_on` addon model and `ADDON_USED`
   state (slice 5 deviation 2 stands), and the arm's other special addons
   (quarry, yield, silk touch, crop filter, combi — deviation 9 of
   slice 19 stands for them).

`## Upstream defects fixed` (0.2.28): none in the mod. The stuck-at-12,800
probe above was this port's own LOS start point, fixed in the glue.

### TDD

| Step | Result | Log |
|---|---|---|
| red: 6 new runtime tests (`todo!()` bodies) | **222 passed; 6 failed** (the five `todo!()` rules plus the addon-count assert 8→9; the neutral-settings test passed at once — its const landed in the same edit) | `hunter-test-red.log` |
| green: runtime | **228 passed** | `hunter-test-green.log` |
| red: 1 new glue test | **228 passed; 1 failed** | `hunter-glue-red.log` |
| green: glue | **229 passed**, 0 failed | `hunter-glue-green.log` |
| fmt + clippy (`-D warnings`) | exit 0 (three rustfmt hunks applied by hand — the forwarded `cargo fmt` does not sync sources back — and one `neg_cmp_op_on_partial_ord` rewrite) | `hunter-lint.log` … `hunter-lint5.log` |
| carry `--check` | 494 files, 0 differ | `hunter-carry-check.log` |
| package ×2 | byte-identical **456,195 B**, sha256 `2a493121…`, 504 entries, no `Cargo.lock` | `hunter-package-final1.log`, `hunter-package-final2.log` |
| check + fits (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`; slot steps test/lint/build left `BUILD_LOCAL` unset and forwarded) | exit 0 ×2, `11cd443 made for` | `hunter-check-final.log` |
| verify-sdk-package | exit 0, 504 entries, no packed Cargo.lock, tree matches | `hunter-verify-final.log` |
| launcher build | `oritech 0.2.28` compiled (`native-11cd443-9608ba589f10`, `--rebuild` after the LOS fix); `strings liboritech.so` shows `laser_hunter_damage_due` and `minecraft:lightning_bolt`. (The prescribed `generate-lockfile --offline` failed on an uncached `bytemuck`, as in slice 19; the launcher build succeeded regardless.) | `hunter-launcher-build2.log` |
| e2e default (local slot via `build-slot.sh run --step e2e`; the remote e2e leg exits `missing horizon-ctl`) | **PASS + EXIT:0** (whole scenario, LL/LM included) | `e2e-hunter-default4.log` |
| e2e `SELFTEST_HUNTER=1` | **FAIL + EXIT:1** — `the hunter arm took 20 health off the in-range ravager (100 -> 80.0 …), expected a fall of exactly 22` | `e2e-hunter-selftest2.log` |

Failed attempts kept as evidence: `e2e-hunter-default.log` and
`e2e-hunter-default2.log` (EXIT:1 at LF, the look-at-block lag of
deviation 7 — the probes `hunter-probe.log`/`hunter-probe2.log` show the
same stance succeeding in isolation); `e2e-hunter-default3.log` (EXIT:1
at LL: buffer held at exactly 12,800 FE — the LOS-from-inside-the-arm-cell
defect of deviation 2, reproduced minimally in `hunter-probe3.log` and
fixed; `hunter-probe3b.log` then reads health 100 → 80.0 for
12,800 → 0 FE). The first `SELFTEST_HUNTER=1` attempt
(`e2e-hunter-selftest.log`) died before LL at LI's core click — the same
stance lag inside `feed()`, since hardened with the same position poll
(`wait_stance`); the rerun above is the inversion evidence.

### In-game verdicts (0.2.28 bytes, `e2e-hunter-default4.log`)

```
== LL: a hunter addon makes the arm fire lightning at the nearest hostile in range, 128 FE a firing ==
  hunter arm frozen at exactly 12800 FE (100 firings); ravagers read in-range 100.0, out-of-range 100.0 health
  hunted: in-range ravager 100 -> 80.0 health (fall exactly 20 = ten 2.0 damage ticks) for exactly 12800 FE (100 firings at 128 FE, buffer 12800 -> 0); out-of-range ravager untouched at 100.0
== LM: an aimed budding amethyst is energized (random-ticked) instead of mined ==
  control: unaimed-by-energy (buffer 0) with random_tick_speed 0, no bud grew in 100 ticks
  energized: 4 bud-family neighbour(s) beside the aimed budding amethyst, the block itself intact, buffer 11008 -> 6784 FE paid for the energize firings
PASS: … EXIT:0                                    (e2e-hunter-default4.log)
SELFTEST_HUNTER=1 → FAIL: the hunter arm took 20 health off the in-range
ravager (100 -> 80.0 over exactly 12800 FE), expected a fall of exactly
22 → EXIT:1                                        (e2e-hunter-selftest2.log)
```

The 100-firing window is phase-proof by construction: the buffer is
trimmed to exactly 12,800 FE after a generator fill and the generator
removed, so the arm fires 100 consecutive ticks and strands at 0 — any
100 consecutive game ticks hold exactly ten `gameTime % 10 == 0` ticks,
hence exactly ten 2.0 hits (20.0) for exactly 12,800 FE, whatever tick
the summon landed on. Fail-capable four ways: the out-of-range ravager
in the same run keeps 100.0; the unfuelled `random_tick_speed 0` control
in LM grows nothing; the budding block itself standing proves energize
rather than mine (slice 18's path would have mined it); and
`SELFTEST_HUNTER=1`. The damage cooldown is upstream's own cadence:
hits spaced exactly ten ticks land in full (the probe's mid-window read:
7 hits and 67 firings at the same instant). Arm addons/redstone
(LI–LK), mining/drill/designator (LA–LH) green in the same run. No
screenshot: the run is `--offscreen` headless parsed assertions, as
every slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:machine_hunter_addon` | tested | AA places and reads it back; LL places it by click at `(45,100,20)`, parsed `addons hunter` |
| laser hunter mode (`HOSTILE_ONLY`) | tested | LL: generator-filled arm trimmed to 12,800 FE hunts the in-range NoAI ravager 100 → 80.0 (ten 2.0 damage ticks, 100 firings at 128 FE, buffer → 0); out-of-range ravager untouched at 100.0; speed-addon damage 3.0 at 192 FE unit-pinned |
| budding energize (`laser_accelerated`) | tested | LM: with `random_tick_speed 0` and an empty buffer nothing grows in 100 ticks; primed and designator-aimed, 4 bud-family neighbours grow beside the budding amethyst, the block itself intact, FE paid |
| laser arm addons/redstone (slice 19), mining/drill/designator (16–18) | tested (unchanged) | LA–LK green in the same run |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | deviation 3 |
| player chestplate charging, creeper charging, hunter looting | not ported | deviation 4 |
| quarry/yield/silk-touch/crop-filter/combi addons | not ported | deviation 8; next slice |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.28)

> The Enderic Laser arm hunts. A Hunter Addon in its slot (`(-1,0,0)`)
> switches it from its aim to living targets: it scans 4.5 blocks around
> its head for the nearest living hostile it can see and fires lightning
> at it — 2.0 damage (`damageTickBase * (1/speed)`) on every tenth tick
> at 128 FE a firing, 3.0 at 192 FE under a speed addon — so a
> generator-fed arm trimmed to 100 firings takes exactly 20.0 health off
> a summoned ravager in range and leaves an out-of-range one untouched.
> An aimed budding amethyst is energized instead of mined: random-ticked
> every firing but the fortieth until buds grow beside it, the block
> itself standing. The other hunter modes, player charging and the
> quarry/yield/silk/crop/combi addons are not ported. Package 456,195 B,
> sha256 `2a4931213838eb4dc779d695d0e9b25dde218415569f2922d2501b61e84fe514`.

## Next slice

**The laser arm's remaining special addons — quarry area, yield fortune,
silk touch and the crop filter — decide by surface first.** Gap line:
slice 20 deviation 8 / slice 5 deviation 6 updated (the hunter addon is
carried now; quarry, yield, silk touch, crop filter and combi blocks are
still outside `ADDON_BLOCKS`, and the arm's `areaSize`/`yieldAddons`/
`hasSilkTouchAddon`/`hasCropFilterAddon` counters (`LaserArmBlockEntity.java:486-502`)
have no port counterpart — its mining still fires at the one aimed block
with the empty tool). It fits the tier because it is the same machines
shape on the same rig, but it first gates on surfaces the mining path has
not used: a drops-manipulation path (the arm's fake player carries a
fortune/looting sword whose level is the yield count, `:282-288`, and
silk touch changes the drop to the block itself — the pin's
`destroy_block` takes a tool stack, so the gate is compound/stack
construction with those enchantments), the area queue upstream scans
around the aim (`findNextAreaBlockTarget`, `:394-…`, `areaSize` from
quarry addons), and the immature-crop predicate the crop filter refuses.
The in-game assertion that would prove the silk part: a generator-fed
assembled arm with a silk-touch addon aimed at a lone stone spends the
jar's exact mining FE (buffer fall parsed) and leaves `minecraft:stone
x1` — not cobblestone — in slot 0 with the target cell air, against the
same run's unfitted cobblestone (LG), with a counterfactual inverting
the slot-0 id failing EXIT:1; the quarry part aims at the centre of a
2×2 stone patch and asserts all four cells mined for the exact summed
FE. Absent a part → `blocked(<symbol>)` per part; the bio/fuel generator
fallback still does not exist in this port (only the basic and lava
generators ship).

## Slice 21 — the laser arm's special addons: quarry, yield, silk touch, crop filter (0.2.29, SDK 11cd443)

**The family:** slice 20's `## Next slice` above, taken as written —
surface first per addon, then the four carried. Pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape on the same
arm rig (slices 16–20). Version 0.2.28 → **0.2.29**. Four new content
blocks (`quarry_addon`, `machine_yield_addon`, `machine_silk_touch_addon`,
`crop_filter_addon`); `carry_content.py --check` → 522 files, 0 differ.
Gate evidence: `ports/_shared/evidence/oritech/specialaddons-gate.log`.

### Upstream special-addon semantics (re-derived from tree v1.2.13 `4069b6d` + jar)

| Fact | Upstream file | This port |
|---|---|---|
| the four blocks, neutral settings, counted per connected block | `BlockContent.java:249,252,253,262`; `getAdditionalStatFromAddon` (`LaserArmBlockEntity.java:486-495`) | `QUARRY_ADDON`/`YIELD_ADDON`/`SILK_ADDON`/`CROP_FILTER_ADDON`, entries 10–13 of `ADDON_BLOCKS`, `addon_count(found, …)` |
| `areaSize` starts 1, +1 per quarry addon; `yieldAddons` capped at 3 in the gather | `:468-480`, `:486-491` | `laser_area_size`, `laser_yield_level` (unit-pinned) |
| silk branch first: silk-touch tool drops; else fortune tool at `min(yield,3)`; else the empty tool | `finishBlockBreaking` `:233-239`; `DestroyerBlockEntity.getSilkTouchDrops` `:266-278`, `getLootDrops` `:251-264` | `laser_drop_enchant` (silk priority unit-pinned) + `laser_tool` (netherite pickaxe with the `minecraft:enchantments` component) into `destroy_block` |
| quarry queue: scanDist `min(areaSize, (int)(dist−1.5)−1)`, half-open cube minus centre, nearest-the-arm first, popped after each finish, saved as `pendingPositions` | `:293-321`, `:394-410`, `:579-610` | `laser_scan_distance`, `laser_area_offsets`, saved `pending_area`/`area_built`, pop in `mine_block` |
| crop filter: behaviour returns false (nothing paid) for an immature crop before every other branch | `LaserArmBlockBehavior.java:31-32`; `DestroyerBlockEntity.isImmatureCrop` `:163-168` | `laser_immature_crop`/`laser_crop_skips` + `block_age` read, checked first in `fire_lasers` |

### The surface verdicts (per addon, this pin)

1. **Silk/yield drops manipulation — present.** `LevelRef::destroy_block`
   takes `Option<&ItemStack>` as its tool; the pin sets it as the loot
   roll's held tool and reads its enchantment levels (the silk XP rule
   reads `minecraft:silk_touch` off the same stack). A mod builds the
   enchanted stack through `ItemResource::with_component` on the
   `minecraft:enchantments` component (`{id: level}`) — the
   `actuallyadditions` disenchanting lens's construction, and
   `quarryplus`'s pickaxe-tool precedent for `destroy_block` itself.
2. **Quarry area queue — present in glue terms.** Cell reads
   (`block_at`/`block_state`/`destroy_speed`), a saved pending list in
   the arm's compound, and the pop on each finish. There is no raycast
   rescan in this port (slice 18's aim model), so the queue is built
   from the designator aim (deviation 3).
3. **Crop predicate — partial.** `age` reads through
   `LevelRef::block_property` / `BlockState::property`, so every
   age-bearing vanilla crop is expressible as a table. The general
   `BonemealableBlock.isValidBonemealTarget` query upstream's predicate
   starts from has **no host query** at this pin (the pin's
   `is_valid_bonemeal_target` is a hook mods implement for their own
   blocks, not a read): age-less bonemealables (saplings, grass block,
   sugar cane, kelp, stems, mushrooms) and modded crops are
   `blocked(no-bonemeal-validity-query)` (deviation 6).
4. **Addon registration — present.** The slice-20 `ADDON_BLOCKS` scan
   and the generic `place_addon` click take the four blocks unchanged.

### What was added

- `src/runtime.rs`: the four block consts (entries 10–13, neutral
  settings, readout names `quarry`/`yield`/`silk`/`crop`),
  `LASER_MAX_YIELD_ADDONS`, `laser_area_size`, `laser_yield_level`,
  `laser_drop_enchant`, `laser_scan_distance`, `laser_area_offsets`,
  `laser_immature_crop`, `laser_crop_skips` — seven new unit tests
  (neutral blocks and names, area 1/2/4, yield cap 3, silk-over-fortune
  priority, the scan-distance room formula at the LP geometry, the
  half-open 63-cell cube, the crop age table).
- `src/support.rs`: `addon_count` (the hunter count now delegates),
  `LaserArmSaved.pending_area`/`area_built` with the `pendingPositions`
  flat-list saved shape, the aim clearing the queue, `laser_tool`,
  `block_age`, `laser_cell_ok`, the queue build and pop in
  `fire_lasers`/`mine_block`, the crop refusal ahead of every branch,
  and two glue tests (the four counts and readout names, the queue
  round-trip). The support addon-count assert moved 9 → 13.
- Content: the four addon blocks (jar block/item models and `_off`
  textures, authored blockstates, item definitions, declarations, loot,
  lang `Quarry Addon`/`Yield Addon`/`Silk Touch Addon`/`Crop Filter
  Addon`, the machines tab, both tool tags). 522 files carried.
- `tools/e2e.sh`: the four blocks in phase AA (now thirteen), phases
  **LN** (silk), **LO** (yield), **LP** (quarry), **LQ** (crop) +
  `SELFTEST_SILK=1` / `SELFTEST_YIELD=1`; harness hardening in
  `special_reset` (LM's leftover buds occluded the LN designator face)
  and LP's centre store (x = 46.2 stance inside the centre column, the
  stored position verified before aiming).

### Deviations (slice 21)

1. **The slot is unrotated** (slice 19 deviation 1 stands), and counts
   are reachable only at 0/1 per kind: the arm has one slot in this port
   and no extender is carried, so fortune 2–3 and `areaSize` 3+ are
   unit-pinned rules with no in-game configuration yet — the same shape
   as slice 20's hunter count under `laser_hunter_range`'s cap.
2. **The drop tool is fortune/silk on a netherite pickaxe, with no fake
   player.** Upstream rolls loot with its fake player as `THIS_ENTITY`
   (`:238`); the pin's `destroy_block` tool carries only the stack, so
   loot naming the breaker entity sees none. The enchantment levels —
   the observable fortune/silk difference — are upstream's.
3. **The queue grows from the aim, not from a raycast.** Upstream finds
   its first block by raycasting its aim direction and rescans when the
   queue empties or a target is refused (`findNextBlockBreakTarget`,
   `:293-321`); this port's aim is the designator's exact cell (slice
   18), so the queue is built around that cell, and when it empties the
   arm stops on the last mined cell instead of rescanning. A
   crop-refused centre likewise holds the aim unpaid where upstream
   would advance to its next target; queue cells are skipped at pop
   instead, which is the same observable outcome inside a quarry cube.
4. **The scan distance measures from the block centre.** Upstream's
   room is `(int)laserHead.distanceTo(centre) − 1` with `laserHead`
   1.5 out along the ray (`:302-311`); the port's head is the arm
   block's centre (no facing modelled), so the same formula is applied
   to the centre distance minus 1.5.
5. **The `laser_passthrough` tag is not read.** Upstream's queue skips
   air, fluids and that tag's blocks (`canPassThrough`, `:463-466`);
   the jar's tag names `#c:glass_blocks`/`#c:glass_panes`/`#c:buds`,
   conventional tags with no `c:` namespace at 26.3, so glass cells in
   a quarry cube queue as minable candidates here instead of passing
   through. No tested geometry contains one.
6. **The crop predicate covers age-bearing crops only** —
   `blocked(no-bonemeal-validity-query)` for the rest (surface verdict
   3): age-less bonemealables are mined even when immature, where
   upstream's `isValidBonemealTarget` would refuse them.
7. **The laser recipe override is not ported.** `finishBlockBreaking`
   replaces the drops with an `oritech:laser` recipe's result ×
   (1 + yield) when one matches the broken block's item (`:241-247`);
   no such recipe block is in the tested geometries, and every drop
   here is the loot-table drop with the silk/fortune tool.
8. **Saved shape.** The queue saves as a flat int list under upstream's
   own `pendingPositions` key (upstream writes a long array), and the
   `areaBuilt` marker is port-only: upstream reads its queue's
   existence from `pendingArea != null`, which a saved empty list
   cannot distinguish from "not built" (surface verdict 2's build is
   lazy, on the first mining firing).
9. **Not carried:** the four addons' crafting recipes (quarry, yield
   and silk touch take `c:plates/plastic`; crop filter takes
   `oritech:processing_unit` — the plastic chain this package does not
   carry, slice 20 deviation 8's pattern), the `_on` models and
   `ADDON_USED` state (slice 5 deviation 2 stands), and the Combi
   Addon, whose entity would set all four counters at once
   (`:497-502`) — combi remains not ported.

`## Upstream defects fixed` (0.2.29): none in the mod.

### TDD

| Step | Result | Log |
|---|---|---|
| red: 7 new runtime tests (`todo!()` bodies; the neutral-blocks test passed at once — its consts landed in the same edit) | **229 passed; 7 failed** (six `todo!()` rules plus the addon-count assert 9→13) | `special-test-red.log` |
| green: runtime | **236 passed** | `special-test-green.log` |
| red: 2 new glue tests (queue fields unbuilt, `addon_count` a stub) | compile error (missing saved fields) | `special-glue-red.log` |
| green: glue | **238 passed**, 0 failed | `special-glue-green2.log` |
| fmt + clippy (`-D warnings`) | exit 0 after hand-applied rustfmt hunks (the forwarded fmt does not sync sources back) and one `field_reassign_with_default` rewrite | `special-lint.log` … `special-lint3.log` |
| carry `--check` | 522 files, 0 differ (was 494; +28 for the four blocks) | `special-carry.log` |
| package ×2 | byte-identical **476,388 B**, sha256 `86d4d19f…`, 532 entries, no `Cargo.lock` | `special-package1.log`, `special-package2.log` |
| check + fits (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`; slot compiles left `BUILD_LOCAL` unset and forwarded) | exit 0 ×2, `11cd443 made for` | `special-check.log` |
| verify-sdk-package | exit 0 | (rerun on the final tree) |
| launcher build | `oritech 0.2.29` compiled (`native-11cd443-c4ac831bd43e`); `strings liboritech.so` shows `laser_drop_enchant`, `pendingPositions`, `minecraft:silk_touch` | `special-launcher-build.log` |
| e2e default (local slot via `build-slot.sh run --step e2e` with `BUILD_LOCAL=1`; the remote e2e leg exits `missing horizon-ctl`) | **PASS + EXIT:0** (whole scenario, LN–LQ included) | `e2e-special-default11.log` |
| e2e `SELFTEST_SILK=1` | **FAIL + EXIT:1** — `SLOT0 is 'minecraft:stone x1', expected 'minecraft:cobblestone x1'` at LN | `e2e-special-selftest-silk2.log` |
| e2e `SELFTEST_YIELD=1` | **FAIL + EXIT:1** — `the yield arm mined 12 diamonds from nine ore, expected at least 9999 (unfitted total 9)` at LO | `e2e-special-selftest-yield.log` |

Failed attempts kept as evidence: `e2e-special-default.log` (EXIT:1 at
LN — LM's leftover amethyst bud at (46,100,16) occluded the stone's
north face; `special_reset` now clears the bud cells);
`e2e-special-default2.log` / `e2e-special-default3.log` (EXIT:1 at LP's
target read — by the time the readout answered, the arm had mined all
four stones and advanced its queue to the last cell [47,102,14] with
progress 104, so the exact-centre expect raced the queue; the read now
accepts any patch cell, and default4's LP spent exactly 5120 FE);
`e2e-special-default4.log` reached LQ and failed its first designator
click: a wheat crop's cross shape has no cardinal face for
`look-at-block` (every faced form reports no visible face; the no-face
form finds the up face — `probe-crop-click.log`), so LQ stores the
wheat with the no-face form and verifies the stored position before
aiming. That is a harness geometry fact, not behaviour: the designator
aim path itself is slice 17's, proven on cube blocks in LG/LI/LN/LO.
`e2e-special-default5.log` then passed LN–LQ's immature hold and failed
placing the mature wheat — it had placed and been mined within a tick,
before the readback (the aimed arm races any verification read), so the
mature place accepts age-7-or-already-air; and `default10.log` showed
the mirror race in the unfitted leg, fixed by draining the arm during
placement and priming exactly one firing after the aim.
`e2e-special-default6.log` / `default7.log` / `default9.log` died at
LF's designator click under full box load (the stance-lag class of
slice 20 deviation 7; the identical stance probes clean —
`probe-lf-click.log`), hardened with a post-poll settle and bounded
inner look retries in `designator_click`. The delivered run is
`default11.log`: PASS + EXIT:0, LN–LQ quoted above.

### In-game verdicts (0.2.29 bytes, `e2e-special-default11.log`)

```
== LN: a silk touch addon makes the arm mine a lone stone back as stone for exactly 1280 FE ==
  silk: target cell air, slot0 minecraft:stone x1 (not cobblestone), progress 26 carried, buffer 5000 -> 3720 FE (exactly 1280 spent)
== LO: a yield addon breaks diamond ore with fortune; unfitted it gives exactly one a block ==
  yield: fitted arm mined 12 diamonds from nine diamond ore against the unfitted arm's exactly 9
== LP: a quarry addon mines the cube around the aim, four stones for exactly 5120 FE ==
  quarry: all four patch cells air, slots minecraft:cobblestone x2 / minecraft:cobblestone x1 / minecraft:cobblestone x1, progress 104 carried, buffer 5120 -> 0 FE (exactly 5120 spent)
== LQ: a crop filter addon holds immature wheat unpaid; mature wheat mines, and unfitted immature mines too ==
  immature: buffer and progress held exact for 60 ticks, wheat standing, slot0 empty
  mature: mined in one firing for exactly 128 FE (1280 -> 1152), slot0 minecraft:wheat x1, progress 128 carried
  unfitted: the same immature wheat mined for exactly the primed 128 FE with the addon gone (0 -> 128 -> 0)
PASS: … EXIT:0                                    (e2e-special-default11.log)
```

The silk leg is fail-capable against LG in the same run (unfitted
cobblestone for the same 1280 FE) and by `SELFTEST_SILK=1` inverting
the slot-0 id; the yield leg's unfitted total is exact (9) where the
fitted total must pass it (12 measured); the quarry leg's four cells,
exact 5120 FE, progress 104 and slot distribution (2/1/1 by the
first-empty-slot insert rule) leave no partial-credit reading; the
crop leg holds buffer AND progress exact against the same immature
wheat the unfitted arm then mines for the primed 128 FE. Hunter LL/LM and the
LA–LK legs stay green in the same run. No screenshot: the run is
`--offscreen` headless parsed assertions, as every slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:quarry_addon` | tested | AA places and reads it back; LP places it by click at `(45,100,20)`, parsed `addons quarry`, mines the 2×2 patch |
| `oritech:machine_yield_addon` | tested | AA; LO: parsed `addons yield`, nine diamond ore give 12 diamonds in slots against the unfitted arm's exactly 9 (fortune 1 in the single slot) |
| `oritech:machine_silk_touch_addon` | tested | AA; LN: parsed `addons silk`, lone stone back as `minecraft:stone x1` in slot 0 for exactly 1280 FE |
| `oritech:crop_filter_addon` | tested | AA; LQ: parsed `addons crop`, immature wheat held unpaid and standing, mature wheat mined for 128 FE, unfitted immature mined |
| laser quarry queue (areaSize 2) | tested | LP: queue built around the aim, cells popped nearest-first, all four mined for exactly 5120 FE with 104 progress carried |
| crop filter, age-bearing crops | tested | LQ (wheat age 0 refused, age 7 mined); the age table is unit-pinned for the other seven crops |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | deviation 6 |
| laser recipe override (`oritech:laser` results × (1+yield)) | not ported | deviation 7 |
| laser arm addons/redstone (19), hunter/budding (20), mining/drill/designator (16–18) | tested (unchanged) | LA–LM green in the same run |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| Combi Addon | not ported | deviation 9 |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.29)

> The Enderic Laser arm's four special addons now work in its slot. A
> Silk Touch Addon breaks the aimed block with a silk-touch tool, so a
> stone comes back as minecraft:stone, not cobblestone — for the same
> 1280 FE the unfitted arm pays — and it wins over yield when both are
> fitted. A Yield Addon breaks with a fortune tool (the count capped
> at fortune 3): one fitted addon mined twelve diamonds from nine
> diamond ore against the unfitted arm's exact nine. A Quarry Addon
> grows the working cube around the aim and mines it queue-first: all
> four stones of a floating 2x2 patch for exactly 5120 FE. A Crop
> Filter Addon refuses immature age-bearing crops outright — no FE,
> no progress, the crop standing — and mines them once mature. The
> other hunter modes, player charging and the Combi Addon are not
> ported. Package 476,388 B, sha256
> `86d4d19fc3db92c002da7b17465f2167f2f943647a776065fba00adc724fbbb3`.

## Next slice

**The Combi Addon and the arm's remaining surroundings — decide by
surface first.** Gap line: slice 21 deviation 9 (the Combi Addon's
entity sets `areaSize`/`yieldAddons`/`hasCropFilter`/`hasSilk` together
at `LaserArmBlockEntity.java:497-502`, and the arm's gather also reads
it for hunter counts upstream) plus slice 20 deviation 8's remainder.
It fits the tier because it is the same rig and the same four counters
this slice built, but it first gates on the combi block's own content
carry and its per-kind count storage (upstream's `CombiAddonEntity`
counts), and on whether the designator's hunter-mode cycle
(`blocked(no-hunter-mode-cycle)`, slice 20 deviation 3) can ride the
aim-apply click this port already implements for mining aims. The
in-game assertion that would prove the combi part: fitted in the arm's
slot, it mines a lone stone queue-first with the silk drop and the
yield count together (slot 0 `minecraft:stone x1` at the unfitted FE,
the silk branch winning) against the same run's plain silk leg, with
`SELFTEST_COMBI=1` inverting the slot-0 id failing EXIT:1. Absent a
part → `blocked(<symbol>)` per part; the bio/fuel generator fallback
still does not exist in this port (only the basic and lava generators
ship), and the resource-node worldgen and augment blocks stand
unchanged.

## Slice 22 — the Combi Addon (0.2.30, SDK 11cd443)

**The family:** slice 21's `## Next slice` above, taken as written —
surface first, then the combi block on the same arm rig. Pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape (slices 16–21).
Version 0.2.29 → **0.2.30**. One new content block
(`machine_combi_addon`); `carry_content.py --check` → 529 files, 0 differ.
Gate evidence: `ports/_shared/evidence/oritech/combiaddon-gate.log`.

### Upstream combi semantics (re-derived from tree v1.2.13 `4069b6d` + jar)

| Fact | Upstream file | This port |
|---|---|---|
| the block: neutral settings, `Heart of the Machine (Addon)` | `BlockContent.java:268` (`AddonSettings.getDefaultSettings()`) | `COMBI_ADDON`, 14th `ADDON_BLOCKS` entry, plain settings |
| the stored tally: `ShrunkAddonData(data, fluid, quarryCount, yieldCount, cropFilter, silk)` | `ShrinkerBlockEntity.java:446-456` (codec); splicer collects it `:148-173` | `runtime::ShrunkAddonData` + `CombiBase`, component `oritech:addon_data` |
| placement stores the stack's component; none → zero tally | `CombiAddonBlock.java:36-42`; `CombiAddonEntity.java:67-90` | `place_addon` merges the held stack's component into the combi BE (`data` key, `:24-32`) |
| laser branch assigns all four counters from the entity | `LaserArmBlockEntity.java:497-502` | `laser_counters(..., combi)` — assignment, area through `laser_area_size` (defect fix below) |
| combi applies only as first/only addon | `MachineAddonController.java:197-201,217-222`; lang `combi_addon_desc` | by construction: the arm has one slot (deviation 2) |
| hunter can never be compacted into a combi | `machine_combi_addon.mdx`; shrinker collects only fluid/quarry/yield/crop/silk | no hunter part: a fitted combi leaves `hunterAddons` at 0 |

### The surface verdicts (per part, this pin)

All present — no part `blocked(<symbol>)` (`combiaddon-gate.log`):
content carry (the `_on`-only texture wrinkle is carry-tool local);
addon registration (the slice-20/21 `ADDON_BLOCKS` scan); the stored-data
component (`Hooks::component_types` + `Component`, the slice-17
designator precedent) and vanilla give/`item replace` syntax to put it on
a stack; entity storage (`Registrar::block_entity_type` on the iron
template, neighbour BE read/write through `host.block_entity` +
`merge_data`); the laser counters (slice 21's four, substituted by the
combi tally). The Addon Splicer machine that *produces* a data-carrying
combi is not ported (deviation 1) — it is a multiblock+GUI machine of its
own, and every addon item in this port already enters by give with its
recipe uncarried.

### What was added

- `src/runtime.rs`: `COMBI_ADDON` (14th block, neutral settings, readout
  name `combi`), `CombiBase`, `ShrunkAddonData`, `LaserCounters`,
  `laser_counters` — five new unit tests (neutral block and name, plain
  counters unchanged, combi replaces all four incl. clearing, the area
  base-one fix, the default zero tally).
- `src/support.rs`: the `AddonData` component (codec field names, strict
  decode), `combi_patch`/`shrunk_from_saved`/`combi_data_at`, the
  placement store in `place_addon`, the counters wiring in `fire_lasers`
  (crop bool, area size and drop tool all read the resolved counters),
  the combi BE type const, and three glue tests (component round-trip +
  refusal, saved round-trip, readout name; the addon-count assert 13→14).
- `src/lib.rs`: the combi block-entity type + non-ticking `CombiPart`,
  and the `oritech:addon_data` component registration.
- Content: `oritech:machine_combi_addon` (jar block/item models and the
  `_on` texture, authored blockstate, item definition, declaration, loot,
  lang `Heart of the Machine (Addon)`, machines tab, both tool tags).
  529 files carried.
- `tools/e2e.sh`: `COMBI_ADDON` in phase AA (now fourteen), phase **LR**
  (combi silk leg mirroring LN, combi quarry leg mirroring LP with silk
  drops, combi crop leg mirroring LQ) + `SELFTEST_COMBI=1`.

### Deviations (slice 22)

1. **The Addon Splicer is not ported.** Upstream produces the combi item
   (with its `ADDON_DATA` component) only by shrinking connected addons in
   the `shrinker_block` multiblock on a redstone rising edge
   (`ShrinkerBlockEntity.java:114-131`); that machine (multiblock, GUI,
   energy-gated) is a slice of its own. A data-carrying combi therefore
   enters this port by give/`item replace` with the component — the same
   harness entry every addon item here already uses, recipes uncarried —
   and no in-game production path is claimed.
2. **First-and-only holds by construction on the laser arm.** Its one
   slot can hold only the combi (`MachineAddonController.java:197-201`
   stops the scan at a combi upstream); on multi-slot machines this port
   gathers a fitted combi as a neutral block (deviation 3).
3. **Generic-machine combi base data is stored but unused.** Upstream's
   sole-combi gather takes `CombiAddonEntity.getBaseData()` as the whole
   machine tally (`:217-222`): speed/efficiency/capacity/insert/chambers/
   burst from the spliced data, and the centrifuge's fluid switch from
   `hasFluid()`. This slice decodes and persists those fields (the shape
   is faithful) but only the laser's four counters consume them; a combi
   on any other machine gathers as neutral here.
4. **Breaking a combi loses its tally.** The jar's loot runs
   `oritech:nbt_block_loot_function`, copying the entity's data onto the
   dropped stack; this port's loot is the plain self-drop every addon
   here ships, so a broken data-carrying combi drops a plain combi.
5. **The `_on` model and `ADDON_USED` state are not carried** (slice 5
   deviation 2 stands; the jar's blockstate has 24 variants this port
   does not declare). The carried off model names the `_on` texture
   upstream itself uses for both states.

## Upstream defects fixed (0.2.30)

**The combi area assignment loses the reset base one.** Evidence:
`gatherAddonStats` resets `areaSize = 1` (`LaserArmBlockEntity.java:471`),
a plain Quarry Addon increments it (`:486-487`), the splicer counts
shrunk quarry addons (`ShrinkerBlockEntity.java:166`), and the combi
branch then assigns `areaSize = combi.getQuarryCount()` (`:498`). One
spliced Quarry Addon therefore yields `areaSize` 1 — scan distance 1, no
queue (`:313`) — where the plain addon it was shrunk from yields 2, and a
combi with `quarryCount` 0 yields 0. The tally's purpose is to preserve
the shrunk addons' effects in one block, so the loss contradicts the
splicer's own counting. Fix (minimal): a combi's quarry count goes
through the same `1 + count` rule as the plain addon
(`laser_area_size`, unit-pinned in
`the_combi_area_keeps_the_base_one_the_jars_assignment_loses`, and proven
in game by LR's patch leg: `quarry_count` 1 mines the 2×2 patch for
exactly 5120 FE where the jar's assignment would mine only the centre).
The yield/crop/silk assignments are consistent (their resets are
0/false) and are reproduced as assignments. A user would notice: a
combi spliced from one Quarry Addon here behaves like that Quarry Addon
(area 2); upstream's behaves like none. Not reported upstream (no
orchestrator request).

### TDD

| Step | Result | Log |
|---|---|---|
| red: 5 new runtime tests (`todo!()` body; the scan-entry assert failed against the 13-block list) | **238 passed; 5 failed** | `combi-test-red.log` |
| green: runtime (the support addon-count assert 13→14 the one failure) | **242 passed; 1 failed** | `combi-test-green1.log` |
| red: 2 new glue tests + readout name (component/saved fns unbuilt) | compile error (missing items) | `combi-glue-red.log` |
| green: glue | **245 passed**, 0 failed | `combi-test-green.log` |
| fmt + clippy (`-D warnings`) | exit 0 after rustfmt applied to the three sources (the forwarded fmt does not sync sources back) and dropping the now-unused `laser_area_size` import | `combi-lint.log`, `combi-lint3.log` |
| carry `--check` | 529 files, 0 differ (was 522; +7 for the combi block) | `combi-carry-check.log` |
| package ×2 | byte-identical **484,508 B**, sha256 `c1504274…`, 539 entries, no `Cargo.lock` | `combi-package1.log`, `combi-package2.log` |
| check + fits (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`; slot compiles left `BUILD_LOCAL` unset and forwarded) | exit 0 ×2, `11cd443 made for`, `PAIR_EXIT:0` | `combi-check.log` |
| verify-sdk-package | exit 0, 539 entries, no packed Cargo.lock, tree matches | `combi-verify.log` |
| launcher build | `oritech 0.2.30` compiled (`native-11cd443-998b260747a3`); `strings liboritech.so` shows `laser_counters`, `oritech:addon_data`, `oritech:machine_combi_addon`, `combi_addon` | `combi-launcher-build.log` |
| e2e default (local slot via `build-slot.sh run --step e2e` with `BUILD_LOCAL=1`; the remote e2e leg exits `missing horizon-ctl`) | **PASS + EXIT:0** (whole scenario, LR included) | `e2e-combi-default4.log` |
| e2e `SELFTEST_COMBI=1` | **FAIL + EXIT:1** — `SLOT0 is 'minecraft:stone x1', expected 'minecraft:cobblestone x1'` at LR, `addons combi` parsed | `e2e-combi-selftest2.log` |

Failed attempts kept as evidence (all harness flakes under full-box load,
no port defect): `e2e-combi-default1.log` EXIT:1 at LO's third ore
(designator store landed on a stale neighbour — LO now verifies each store
like `wheat_click`); `e2e-combi-default2.log` and `e2e-combi-selftest.log`
EXIT:1 at LF's `look-at-block 43 100 23 (north)` (the stance-lag class of
slices 19–21; the identical stance passes in `e2e-combi-default4.log`);
`e2e-combi-default3.log` EXIT:1 at AM (a spawned zombie slew the player) —
root-caused to a harness defect this slice fixed: the 0.2.20 hardening
named `do_mob_spawning`, which does not exist at pin 11cd443 (the ids are
`spawn_monsters` and `advance_time`, `horizon-client-core/src/gamerules.rs`),
so the command was refused silently; the harness now sets those two.

### In-game verdicts (0.2.30 bytes, `e2e-combi-default4.log`)

```
== LR: the Combi Addon sets all four counters from its stored tally ==
  combi silk: target cell air, slot0 minecraft:stone x1 (not cobblestone), progress 26 carried, buffer 5000 -> 3720 FE (exactly 1280 spent); plain silk LN in this run spent the same 1280 FE
  combi quarry: all four patch cells air, slots minecraft:stone x2 / minecraft:stone x1 / minecraft:stone x1 (silk drops, not LP's cobblestone), progress 104 carried, buffer 5120 -> 0 FE (exactly 5120 spent)
  combi crop: buffer and progress held exact for 60 ticks, wheat standing, slot0 empty
  combi crop mature: mined in one firing for exactly 128 FE (1280 -> 1152), slot0 minecraft:wheat x1, progress 128 carried
PASS: … EXIT:0                                    (e2e-combi-default4.log)
```

One placed combi (tally: quarry 1, yield 1, crop filter, silk) drove all
three sub-legs: the silk bool won over its own yield count on the lone
stone (the brief's assertion, against LN's plain silk leg in the same run
at the same 1280 FE), the quarry count grew the LP queue (four cells,
exactly 5120 FE, progress 104 — the defect-fixed area mapping of the
section above), and the crop bool held immature wheat unpaid (buffer and
progress exact for 60 ticks) until mature. Fail-capable against LN/LP/LQ
in the same run and by `SELFTEST_COMBI=1` inverting the slot-0 id.
LN–LQ, LL/LM and LA–LK stay green in the same run. No screenshot: the run
is `--offscreen` headless parsed assertions, as every slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:machine_combi_addon` | tested | AA places and reads it back; LR places it by click at `(45,100,20)` from a data-carrying stack, parsed `addons combi` |
| combi stored tally → laser counters (area/yield/crop/silk together) | tested | LR: silk mined the lone stone back as `minecraft:stone x1` at exactly 1280 FE (silk over yield), quarry mined the 2×2 patch for exactly 5120 FE with silk drops, crop held immature wheat unpaid and mined mature |
| combi placement component → entity storage | tested | LR's placement is the only tally source; a plain combi (no component) reads the zero tally (unit-pinned `the_default_shrunk_data_is_the_neutral_zero_value`) |
| combi area assignment (upstream defect) | fixed + tested | LR quarry leg: spliced `quarry_count` 1 → areaSize 2 mines all four patch cells (the jar's assignment stops at the centre) |
| Addon Splicer (`shrinker_block`) production | not ported | deviation 1; next slice |
| generic-machine sole-combi base data, centrifuge fluid-combi | not ported | deviation 3 (fields stored, laser counters only consume) |
| combi loot data preservation (`nbt_block_loot_function`) | not ported | deviation 4 |
| laser arm addons/redstone (19), hunter/budding (20), special addons (21), mining/drill/designator (16–18) | tested (unchanged) | LA–LQ green in the same run |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.30)

> The Enderic Laser arm's Combi Addon (Heart of the Machine) now works in
> its slot. A combi placed from a stack carrying the spliced addon-data
> component stores that tally in its entity, and the arm applies it as all
> four special counters at once: one combi tally (quarry 1, yield 1, crop
> filter, silk) mined a lone stone back as minecraft:stone for exactly
> 1280 FE with the silk branch winning over its own yield count — the
> plain Silk Touch Addon's cost in the same run — mined all four stones
> of a floating 2x2 patch for exactly 5120 FE with silk drops, and held
> immature wheat unpaid while mature wheat mined. One upstream defect is
> fixed rather than reproduced: the jar's combi branch assigns areaSize
> from the spliced quarry count, losing the reset base one, so a combi
> spliced from a single Quarry Addon would gain no area; here the count
> goes through the same 1 + count rule as the plain addon. The Addon
> Splicer that produces such a combi, the generic-machine base-data
> tally, and loot data preservation are not ported. Package 484,508 B,
> sha256 `c1504274c6aea95cf104293e5ffe366b1e5a1c56cb6834fd29b551667e727f1d`.

## Next slice

**The Addon Splicer (`shrinker_block`) — produce the combi in game,
surface first.** Gap line: slice 22 deviation 1 (the splicer is the only
upstream producer of a data-carrying combi: `ShrinkerBlockEntity.doShrink`
`:114-131` consumes its connected addons on a redstone rising edge at full
energy and outputs one `machine_combi_addon` stack carrying
`ADDON_DATA`; its `gatherAddonStats` `:148-173` collects the tally). It
fits the tier because it is the same machines shape this port already
ships repeatedly (multiblock assembly by core click, a declared container
and FE buffer, a server tick reading the neighbour signal — no GUI, as
every machine here), but it first gates on surfaces the port has not used
for this machine: the splicer's own core layout and energy numbers from
the jar config, its connected-addon scan reusing this port's
`connected_addons`, and writing a component onto an output stack
(`stack.set` with the `AddonData` component this slice registered — the
designator's write path). The in-game assertion that would prove it: a
generator-fed assembled splicer with one Silk Touch Addon (and one Yield
Addon) connected, signalled by a redstone rising edge, consumes both
addons and leaves exactly one `oritech:machine_combi_addon` in its output
slot whose parsed `oritech:addon_data` component carries silk true and
yield_count 1 (read from `ctl inventory`); then that very stack, clicked
into a fresh laser arm's slot, mines a lone stone back as
`minecraft:stone x1` for exactly 1280 FE (LR's assertion through the
legitimate production path), with `SELFTEST_SHRINKER=1` inverting the
output component's silk bool failing EXIT:1. Absent a part →
`blocked(<symbol>)` per part; the hunter-mode cycle
(`blocked(no-hunter-mode-cycle)`), the age-less crop query
(`blocked(no-bonemeal-validity-query)`), the generic-machine combi base
tally (slice 22 deviation 3) and the bio/fuel generator fallback stand
unchanged.

## Slice 23 — the Addon Splicer (0.2.31, SDK 11cd443)

**The family:** slice 22's `## Next slice` above, taken as written — gate
first, then the splicer producing the combi in game. Pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape (multiblock
assembly by core click, a declared container and FE buffer, a server tick
— no GUI, as every machine here). Version 0.2.30 → **0.2.31**. Two new
content blocks (`shrinker_block`, `machine_extender`);
`carry_content.py --check` → 543 files, 0 differ. Gate evidence:
`ports/_shared/evidence/oritech/splicer-gate.log`.

### Upstream splicer semantics (re-derived from tree v1.2.13 `4069b6d` + jar)

| Fact | Upstream file | This port |
|---|---|---|
| rising edge only: `serverTick` fires `doShrink` when the neighbour signal rises, storing the level every tick | `ShrinkerBlockEntity.java:101-112` | `redstone_rising_edge` + the saved `redstone` bool (upstream's own key, `:182,193`) |
| full buffer or nothing: `amount < getDefaultCapacity()` returns; a shrink spends the whole capacity | `:116,122`; capacity = `addonShrinkerRF` default **50,000,000** (`OritechConfig.java:436`), insert = capacity/60 = **833,333** (`:327-330`) | `SHRINKER_CAPACITY` / `SHRINKER_MAX_INSERT`, `splicer_can_shrink` |
| gates: candidate present, connected addons non-empty, inventory empty | `:120` | `splicer_can_shrink(energy, connected, output_empty)` |
| output: one `machine_combi_addon` stack with `ADDON_DATA` = the candidate, in the one slot | `:72,125-128` | `ItemStack::set(&AddonData, splicer_tally(...))` into slot 0 |
| consumed: every connected addon position set to air | `:130-139` | `level.set_block` to air for each scanned position |
| tally: base from the shared gather, counts for fluid/quarry/yield/crop/silk | `:148-173` | `splicer_tally` over `Addons::gather` |
| cores (1,0,-1),(0,0,-1),(1,0,1),(0,0,1); one base addon slot (1,0,0) | `:306-310,333-340` | `SHRINKER_CORE_OFFSETS`, `SHRINKER_ADDON_OFFSET` (unrotated, as every machine here) |
| reach: an extender in a base slot queues its six neighbours; non-layered extenders are capped by core quality | `MachineAddonController.java:128,170-195,344-351`; `layeredExtenders` default false | `splicer_connected` (one extender level, quality ≥ 1) |
| the block: `ShrinkerBlock`, iron copy, signal source | `BlockContent.java:175`; `ShrinkerBlock.java:21-23` | `shrinker_block`, iron template, `occludes: false` |
| the GUI button: `onPlayerUse` packet calls `doShrink` directly | `:422-428` | not ported (deviation 1) |

### The surface verdicts (per part, this pin)

All present — no part `blocked(<symbol>)` (`splicer-gate.log`): the block
entity type and tick (every machine's Part); the neighbour signal
(`LevelRef::has_neighbor_signal`, slice 6 precedent) with the saved bool
for the edge; the neighbour link (the fixed-slot scan plus the extender
rule, implemented pure in `splicer_connected` over world block reads); the
50,000,000 FE buffer as the declared int (fits: 50M < i32::MAX) with the
`/oritech energy` prime clamping to it; the component write onto the output
stack (`ItemStack::set`, the designator's path, slice 17; the `AddonData`
component registered in slice 22); consuming the addons (`set_block` to
air, click precedent — proven in game by LS); taking the output into the
hand (`ItemPlace::PlayerHand` insert + `set_item_slot`, the `insert_held`
pattern); content carry for both blocks through `carry_content.py`. The
GUI shrink button is the one absent part, and it is absent by scope (no
GUI anywhere in this port), recorded as deviation 1 — the brief's path is
the rising edge.

### What was added

- `src/runtime.rs`: `EXTENDER_ADDON` (15th `ADDON_BLOCKS` entry, plain
  settings, readout name `extender`), `SHRINKER_CAPACITY`,
  `SHRINKER_MAX_INSERT`, `SHRINKER_CORE_OFFSETS`, `SHRINKER_ADDON_OFFSET`,
  `redstone_rising_edge`, `splicer_connected`, `splicer_tally`,
  `splicer_can_shrink` — six new unit tests (the jar numbers, a lone base
  addon is the whole link, the extender links its neighbours and quality 0
  refuses it whole, the tally counts and gathers the base, the three gates,
  the edge truth table). The splicer's entry in `addon_slots` (its one base
  slot, for the extender click).
- `src/support.rs`: `SHRINKER`/`SHRINKER_TYPE`, the `redstone` saved key,
  `ShrinkerSaved` (energy, assembly, last signal), the container (one
  output slot) and battery (50,000,000 / 833,333 / 0) declarations,
  `splicer_scan`, `tick_shrinker` (rising edge → full-buffer gate → spend,
  stack with component, consume to air), `shrinker_line` (output stack and
  its parsed tally), the `info`/`set_energy` arms, the empty-hand take in
  `right_click`, the held-item refusal, `core_offsets_for` — three new glue
  tests (declarations, saved round-trip, the readout line; the addon-count
  assert 14→15).
- `src/lib.rs`: the splicer block-entity type + ticking `ShrinkerPart`, and
  the block in the container/battery registration list.
- Content: `oritech:shrinker_block` (jar base texture, authored cube
  model/blockstate/item definition, declaration, loot, lang `Addon
  Splicer`, machines tab, tool tags) and `oritech:machine_extender` (jar
  block/item models byte for byte, `machine_extender.png` texture — no
  `_off` suffix upstream — authored blockstate, declaration, loot, lang
  `Machine Addon Extender`, tab, tags). 543 files carried.
- `tools/parse_info.py`: the splicer's line (`SILK`, `YIELD_COUNT`,
  `QUARRY_COUNT`, `CROP_TALLY`, `FLUID_TALLY` parsed from the tally text).
- `tools/e2e.sh`: `EXTENDER_ADDON` and `SHRINKER` in phase AA (now fifteen
  addons), phase **LS** (prime full beside a burning generator, no-edge
  hold, rising-edge shrink, take by hand, the produced stack clicked into a
  fresh assembled arm, lone stone mined for exactly 1280 FE) +
  `SELFTEST_SHRINKER=1`. LS click hardening: `ls_look` look-retries and a
  verified-empty-hand selector (below).

### Deviations (slice 23)

1. **The GUI shrink button is not ported.** Upstream also fires `doShrink`
   from its screen (`onPlayerUse`, `:422-428`); this port has no GUI, so
   the rising edge is the only trigger, as the brief's assertion uses.
2. **One extender level.** `getAllAddons` chains extenders (bounded by
   core quality when `layeredExtenders` is false); this port's scan offers
   one extender's neighbours and treats a chained extender as a plain
   connected block. The Capacitor Addon Extender (`+2,500,000` capacity,
   `BlockContent.java:259`) is not carried.
3. **Traversal is splicer-local.** On any other machine an extender in a
   slot gathers as a neutral block here; upstream's scan would extend
   there too. Only the splicer's tick reads its neighbours' reach.
4. **No capacity bonus on the buffer.** A capacitor in the link would grow
   upstream's capacity (`updateEnergyContainer`); the declaration here is
   static at 50,000,000. The gate and the spend use the default capacity
   upstream too (`:116,122` read `getDefaultCapacity()`, not the grown
   capacity), so the shrink arithmetic is upstream's either way.
5. **`doShrink` has no assembled gate upstream, and neither does this
   tick.** The cores matter through the quality that admits an extender
   (`(int) quality` iterations, so quality 0 refuses the extender whole —
   unit-pinned). The scenario assembles the splicer (four tier-2 cores)
   before signalling, as the brief's assertion describes.
6. **Taking the output is an empty-hand click.** Upstream takes the stack
   from its screen slot; every machine interaction the GUI would have had
   is a click here (deviation recorded in slice 1 for inserts). The take
   and the slot clear are one transaction, so a refused insert leaves the
   stack in the splicer.
7. **The full prime is a harness fill.** 50,000,000 FE at the generator's
   256 FE a tick is 195,313 ticks; the leg primes the buffer full through
   `/oritech energy` beside a burning generator (the fill every primed leg
   here uses) and asserts the no-edge hold at exactly 50,000,000 before
   signalling. The spend-all arithmetic is unit-pinned
   (`splicer_can_shrink`) and read back in game as the buffer far below
   capacity after the edge.
8. **Slice 22 deviations 2–5 stand** (first-and-only by construction on
   the arm, generic-machine base data stored-but-unused, combi loot data
   loss, the `_on`/`ADDON_USED` model gap). The splicer's own crafting
   recipe is not carried (strange-matter bucket, dubios container and
   superconductor are unported items), as for the other machines here.

## Upstream defects fixed (0.2.31)

None found in the splicer. Its `currentCandidate == null` gate (`:120`) is
dead upstream (the field is initialised `:92` and the empty-scan branch
sets the zero tally `:151-154`), so the port's gates are the other three;
the dead check changes nothing a player can observe.

### TDD

| Step | Result | Log |
|---|---|---|
| red: 6 new runtime tests (`todo!()` bodies; the support addon-count assert the sixth failure) | **245 passed; 6 failed** | `splicer-test-red.log` |
| green: runtime (the extender-at-quality-0 case failed first — upstream skips the refused extender whole, and the fn now does) | **250 passed; 1 failed** → **251 passed** | `splicer-test-green1.log`, `splicer-test-green2.log` |
| green: glue (declarations, saved round-trip, readout line) | **254 passed**, 0 failed | `splicer-test-green.log` |
| fmt + clippy (`-D warnings`) | exit 0 after rustfmt on the three sources and three fixes (an unused import, a redundant closure, a bool assert) | `splicer-clippy1.log`, `splicer-clippy2.log` |
| carry `--check` | 543 files, 0 differ (was 529; +14) | `splicer-carry-check.log` |
| package ×2 (e2e bytes) | byte-identical **500,810 B**, sha256 `8b2fdfb4…`, 553 entries, no `Cargo.lock` | `splicer-package1.log`, `splicer-package2.log` |
| package ×2 (delivered, after the README bullet) | byte-identical **501,083 B**, sha256 `4bd1772a…`, 553 entries | `splicer-package3.log`, `splicer-package4.log` |
| check + fits (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`; slot compiles left `BUILD_LOCAL` unset and forwarded) | exit 0 ×2, `11cd443 made for`, `PAIR_EXIT:0` | `splicer-check.log` |
| verify-sdk-package | exit 0, 553 entries, no packed `Cargo.lock`, tree matches | `splicer-verify.log` |
| launcher build | `oritech 0.2.31` compiled; `strings` on the built `liboritech.so` shows the splicer symbols | `splicer-launcher-build.log` |
| e2e default (local slot via `build-slot.sh run --step e2e` with `BUILD_LOCAL=1`; slot compiles forwarded) | **PASS + EXIT:0** (whole scenario, LR + LS included) | `splicer-e2e-default12.log` |
| e2e `SELFTEST_SHRINKER=1` | **FAIL + EXIT:1** — `SILK is 'true', expected 'false'` at LS, EXIT:1 | `splicer-e2e-selftest.log` |

Failed attempts kept as evidence (all harness defects under full-box load,
no port defect): `splicer-e2e-default.log` EXIT:1 at LS's arm click
(`arm2_assemble`'s inventory clear deleted the carried produced stack —
the scenario now assembles the arm before the take, at offset cells);
`splicer-e2e-default3.log` EXIT:1 at the same assembly (the rig put the
arm's core above it; `LASER_ARM_CORE_OFFSET` is east `[1,0,0]` — the rig
now places it east); `splicer-e2e-default7.log` EXIT:1 likewise (a
select-an-empty-slot variant that never fired the assembly, measured with
interact replies ok:true and the combi visible in slot 0 with its
component intact — production and take were already proven there);
`splicer-e2e-default2.log`, `default4.log`, `default5.log`, `default9.log`
EXIT:1 at LF's look-at-block (the stance-lag class of slices 19–22);
`splicer-e2e-default6.log` EXIT:1 at the splicer assembly click (a single
look under load; LS clicks now use `ls_look` look-retries);
`splicer-e2e-default10.log` / `default11.log` EXIT:1 at the arm assembly
(the empty-slot helper searched a sparse hotbar JSON wrongly, and the rig
core then sat in the wrong cell — both fixed, the helper now derives
emptiness from absent slot indices and verifies the selection).

### In-game verdicts (0.2.31 code, `splicer-e2e-default12.log`)

```
== LS: the Addon Splicer shrinks connected addons into a combi ==
  Addon Splicer at [46, 100, 20]: 50000000/50000000 FE, assembled yes core oritech:machine_core_2+oritech:machine_core_2+oritech:machine_core_2+oritech:machine_core_2 quality 2, out0 empty, addons yield+silk+extender, t=…
  primed full beside the burning generator, no signal yet: buffer exact, output empty, every addon standing
  Addon Splicer at [46, 100, 20]: 2496/50000000 FE, …, out0 oritech:machine_combi_addon x1 silk true yield 1 quarry 0 crop false fluid false, addons none, …
  shrunk on the rising edge: out0 oritech:machine_combi_addon x1 silk true yield 1 (parsed from its component), extender+silk+yield consumed to air, buffer 2496 FE after spending the full 50000000
  took the produced combi stack by hand (splicer slot empty again)
  produced combi in a fresh arm: lone stone mined back as minecraft:stone x1 for exactly 1280 FE, progress 26 carried -- the shrunk tally travelled on the stack
PASS: … EXIT:0                                    (splicer-e2e-default12.log)
```

The produced stack's component was also read back from the player
inventory in the failed attempt logs (`oritech:addon_data` with `silk:1b`,
`yield_count:1` on the carried stack, `splicer-e2e-default7.log`), and the
laser leg is the behavioural proof: the fresh arm's only tally source is
that stack, and it mined the stone back as stone for exactly 1280 FE.
Fail-capable by the no-edge hold (full buffer, addons standing, output
empty), by `SELFTEST_SHRINKER=1` inverting the parsed silk bool, and
against LR's give-entered combi in the same run. No screenshot: the run
is `--offscreen` headless parsed assertions, as every slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:shrinker_block` (Addon Splicer) | tested | LS: four cores by setblock + assembly click, prime held exact at 50,000,000 FE with no edge, rising-edge shrink consumed all three connected blocks, output parsed (silk true, yield 1) |
| `oritech:machine_extender` | tested | AA places and reads it back; LS places it by click in the splicer's base slot and it links silk+yield |
| splicer production → combi component → laser counters | tested | LS: the produced stack (not a give) clicked into a fresh arm mines the lone stone as `minecraft:stone x1` for exactly 1280 FE, progress 26 |
| splicer tally counts (fluid/quarry/crop) | tested (unit) | `the_tally_counts_the_special_addons_and_gathers_the_base` (fluid and crop true, quarry counts, speed folds into the base); in game the zero counts parse exact in LS |
| extender quality gate | tested (unit) | `an_extender_in_the_base_slot_links_its_neighbours` (quality 0 refuses the extender whole) |
| Addon Splicer GUI button (`onPlayerUse`) | not ported | deviation 1 |
| chained extenders, Capacitor Addon Extender | not ported | deviation 2 |
| extender traversal on non-splicer machines | not ported | deviation 3 |
| splicer crafting recipe | not ported | deviation 8 (unported ingredients) |
| generic-machine sole-combi base data, centrifuge fluid-combi | not ported | slice 22 deviation 3 (stands) |
| combi loot data preservation (`nbt_block_loot_function`) | not ported | slice 22 deviation 4 (stands) |
| laser arm addons/redstone (19), hunter/budding (20), special addons (21), combi (22) | tested (unchanged) | LA–LQ + LR green in the same run |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.31)

> The Addon Splicer now produces the Combi Addon instead of it arriving by
> give. A controller plus four cores and a 50,000,000 FE buffer, fed beside
> a burning generator: put a Machine Addon Extender in its one addon slot
> and the addons beside the extender link to it. On a redstone rising edge
> with the buffer full, the splicer spends the whole charge, consumes
> every connected addon block to air and leaves one combi stack in its
> output slot carrying the spliced tally as its addon_data component. A
> Silk Touch Addon and a Yield Addon shrunk together come out as one combi
> (silk true, yield_count 1) which, taken by hand into a fresh laser arm,
> mines a lone stone back as minecraft:stone for exactly 1280 FE. The
> extender's reach is one level here, and on machines other than the
> splicer it gathers as a neutral block. Package 501,083 B, sha256
> `4bd1772a7f2d945aca93b49203bcdb835a4758ab99b4d6d6cc4427c6f3c2036a`.

## Next slice

**The generic-machine sole-combi base data — apply the stored tally on
machines, surface first.** Gap line: slice 22 deviation 3 (the combi's
`CombiBase` — speed, efficiency, added capacity/insert, chambers, burst
ticks — is decoded and persisted but only the laser arm's four counters
consume it; upstream's sole-combi gather takes `CombiAddonEntity.
getBaseData()` as the whole machine tally, `MachineAddonController.java:
197-222`, and the centrifuge's fluid switch from the tally's fluid bool).
It fits the tier because it is the same addon scan every machine already
runs each tick (`gathered`/`connected_addons`), with the sole-combi rule
added at that one seam. The in-game assertion that would prove it: a
pulverizer with one spliced combi alone in its slot — the stack produced
by the splicer from a Speed Addon, carrying base speed 2/3 — finishes a
bone in exactly 67 ticks for exactly 3,216 FE (48 FE a tick at speed
2/3) against the plain machine's 100 ticks and 3,200 FE in the same run,
with `SELFTEST_COMBIBASE=1` expecting the plain 100-tick figure failing
EXIT:1; and a centrifuge with a fluid-carrying combi alone in its slot
runs the 250 mB water clay recipe without a Fluid Addon block fitted.
Absent a part → `blocked(<symbol>)` per part; the hunter-mode cycle
(`blocked(no-hunter-mode-cycle)`), the age-less crop query
(`blocked(no-bonemeal-validity-query)`), the combi loot data preservation
(slice 22 deviation 4), the splicer GUI button (slice 23 deviation 1) and
the bio/fuel generator fallback stand unchanged.

## Slice 24 — the generic-machine sole-combi base data (0.2.32, SDK 11cd443)

**The family:** slice 23's `## Next slice` above, taken as written — apply
the combi's stored `CombiBase` on generic machines, surface first. Pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`, class
`content`, tier `deep`, machines shape (slice 22 deviation 3, now closed
for the sole fit). Version 0.2.31 → **0.2.32**. No new content blocks;
`carry_content.py --check` → 543 files, 0 differ. Gate evidence:
`ports/_shared/evidence/oritech/combibase-gate.log`.

### The gate's re-derivation (one figure in the brief does not survive it)

The brief and slice 23's next-slice note put the spliced-Speed-combi
pulverizer at 67 ticks for **3,216 FE (48 a tick)**. Re-derived from the
jar that figure drops the efficiency multiplier: the Speed Addon's
settings are speed 0.5 / efficiency **1.2** (`BlockContent.java:246`,
`OritechStartupConfig.java:15-21`), the splicer's gather is the additive
one (`ShrinkerBlockEntity.java:148-172` over `MachineAddonController.java:
233-261`), so the stored tally is speed **2/3**, efficiency **1.2**, and
`calculateEnergyUsage` (`MachineBlockEntity.java:144-146`) is
32 × 1.2 × 3/2 = 57.6 → **58 FE a tick**, 3,886 FE over 67 ticks — the
plain Speed Addon's own figures, already proven by phase AB in this same
scenario. The sole-combi leg therefore asserts combi == plain speed
addon (67 / 3,886) against the plain machine's 100 / 3,200 (AC), and
`SELFTEST_COMBIBASE=1` primes the plain 3,200 FE figure, which starves
the craft unfinished (progress 55) and FAILs EXIT:1. Hand-writing a
tally with efficiency 1.0 to hit 3,216 would have proven a component the
splicer never writes.

### Upstream semantics (re-derived from tree v1.2.13 `4069b6d` + jar)

| Fact | Upstream file | This port |
|---|---|---|
| sole-combi gather: one combi alone → `setBaseAddonData(combi.getBaseData())` whole | `MachineAddonController.java:217-221` | `sole_combi_tally` + `Addons::from_combi` at the `gathered_at` seam |
| stored base or the neutral default | `CombiAddonEntity.java:47-50` | `shrunk_from_saved` (zero tally when unstated) |
| the scan stops at a combi | `MachineAddonController.java:197-201` | not modelled on multi-slot machines (deviation 1 below); the gather rule is "exactly one connected addon, and it is the combi" |
| centrifuge fluid switch from a combi's fluid bool | `CentrifugeBlockEntity.java:160-164`, `CombiAddonEntity.java:77-80` | `centrifuge_fluid_switch` in `tick_centrifuge` |
| laser runs the same default gather under its counters | `LaserArmBlockEntity.java:477,506-508` | `gathered_at` at both laser sites too (its LR/LS tallies are speed/efficiency neutral, so those legs are unchanged) |

### What was added

- `src/runtime.rs`: `sole_combi_tally`, `centrifuge_fluid_switch`,
  `Addons::from_combi` (longs narrowed, clamped; negative chambers read
  as none) — four new unit tests (the sole tally reproduces the plain
  speed addon's 67 ticks / 58 FE / 3,886 FE through the pure tick; a
  combi beside another addon is not sole; the long clamps; the fluid
  switch reads a sole fluid combi and not a beside-one).
- `src/support.rs`: `sole_combi_data` (the fitted combi's block-entity
  tally, slice 22's `combi_data_at` read generalized to any machine's
  slot) and `gathered_at`, substituted at the one seam every tick and
  readout already shared: `addon_tick`, the lava generator's hand-rolled
  tick, both laser sites, the eight `info` arms and `/oritech energy`.
  `tick_centrifuge`'s fluid bool now reads `centrifuge_fluid_switch`.
- `tools/e2e.sh`: phases **LT** (splicer shrinks a lone Speed Addon,
  the produced stack clicked into the pulverizer: parsed `addons combi`,
  bone in exactly 67 ticks for exactly 3,886 FE, input consumed) and
  **LU** (splicer shrinks a lone Fluid Addon, the produced stack clicked
  into a fresh centrifuge: parsed `fluid true`, 250 mB water + dirt →
  exactly one clay in exactly 100 ticks for exactly 6,400 FE, tank
  emptied) + `SELFTEST_COMBIBASE=1`.

### Deviations (slice 24)

1. **The scan-stop is not modelled on multi-slot machines.** Upstream's
   `getAllAddons` clears its queue at a combi (`:197-201`), so a combi
   found beside an earlier-scanned addon can still end sole in the
   result list depending on scan order; this port admits the tally only
   when exactly one addon is connected and it is the combi. On every
   one-slot machine (the pulverizer included) the two coincide.
2. **The declared insert rate stays the machine's own.** A combi tally's
   `insert_bonus` feeds the tick-side capacity clamp (the slice-5
   capacitor precedent) but the SDK's `block_energy` declaration is per
   block; upstream resizes the live storage. Unchanged from slice 5.
3. **Slice 22 deviation 3 is closed for the sole fit** (this slice);
   deviations 1 (splicer production — closed slice 23), 2 (arm
   first-and-only by construction), 4 (combi loot data loss) and 5
   (the `_on` model) stand as recorded there. Slice 23's deviations
   1–7 stand.

### TDD

| Step | Result | Log |
|---|---|---|
| red: 4 new runtime tests (`todo!()` bodies) | **254 passed; 4 failed** | `combibase-test-red.log` |
| green 1 (fluid switch) | 257 passed; 1 failed — the predicate now re-checks sole itself | `combibase-test-green.log` |
| green 2 | **258 passed**, 0 failed | `combibase-test-green2.log` |
| fmt + clippy (`-D warnings`) | exit 0 after rustfmt on the two sources; fixes: the now-unused `FLUID_ADDON` import (moved to the test module) | `combibase-lint.log`, `combibase-lint3.log` |
| carry `--check` | 543 files, 0 differ | `combibase-carry-check.log` |
| package ×2 | byte-identical **503,324 B**, sha256 `a6f98be2…`, 553 entries, no `Cargo.lock` | `combibase-package1.log`, `combibase-package2.log` |
| check + fits (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`, from the port dir) | exit 0 ×2, `11cd443 made for`, `PAIR_EXIT:0` | `combibase-check.log` |
| verify-sdk-package | exit 0, 553 entries, no packed Cargo.lock, tree matches | `combibase-verify.log` |
| launcher build | `oritech 0.2.32` compiled (`native-11cd443-13867981520c`); `strings liboritech.so` shows `sole_combi_tally`, `sole_combi_data` | `combibase-launcher-build.log` |
| e2e default (local slot via `build-slot.sh run --step e2e` with `BUILD_LOCAL=1`; slot compiles forwarded) | **PASS + EXIT:0** (whole scenario incl. LT + LU, LS and LR green in the same run) | `e2e-combibase-default.log` |
| e2e `SELFTEST_COMBIBASE=1` | **FAIL + EXIT:1** — `PROGRESS is '55', expected '0'` at LT (primed the plain 3,200 FE, the craft starved at 55 of 67 ticks) | `e2e-combibase-selftest.log` |

The offline `cargo generate-lockfile` before the launcher build exited
101 (no matching `bytemuck` in the offline index); the launcher build
itself compiled and selected the package regardless (0.2.32,
`native-11cd443-13867981520c`), and no tree `Cargo.lock` was left.

### In-game verdicts (0.2.32 code, `e2e-combibase-default.log`)

```
== LT: a sole spliced Speed combi runs a pulverizer at the plain speed addon's figures ==
  spliced a lone Speed combi: out0 oritech:machine_combi_addon x1 silk false yield 0 fluid false (parsed), the speed addon consumed to air
  info(4,100,0): Pulverizer … progress 0 recipe oritech:pulverizer/bone, input minecraft:bone x1, out0 minecraft:bone_meal x42, …, addons combi
  sole spliced combi: bone finished in exactly 67 ticks at 58 FE (stored speed 2/3, efficiency 1.2) for exactly 3886 FE, minecraft:bone_meal x48; AB's plain speed addon and AC's plain machine in this run are the differentials
== LU: a sole fluid-carrying combi switches a centrifuge to its fluid table ==
  spliced a lone fluid combi: out0 oritech:machine_combi_addon x1 fluid true (parsed), the fluid addon consumed to air
  info(16,100,10): Centrifuge … progress 0 recipe oritech:centrifuge/fluid/clay, tank minecraft:water 250/8000 mB, input minecraft:dirt x1, …, addons combi
  fluid combi alone: 250 mB of water and one dirt became exactly one clay in exactly 100 ticks for exactly 6400 FE, tank emptied, no Fluid Addon block fitted
PASS: … EXIT:0
```

Both combis are splicer-produced stacks clicked in by hand (LS's take
and select-by-item path), never give-entered: LT's tally source is the
splicer's own gather of one Speed Addon, LU's is its fluid bool. AB, AC,
CE, LR and LS stay green in the same run as the differentials. No
screenshot: the run is `--offscreen` headless parsed assertions, as
every slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| generic-machine sole-combi base data (speed/efficiency) | tested | LT: spliced Speed combi alone in the pulverizer, parsed `addons combi`, bone in exactly 67 ticks / 3,886 FE, input consumed; AB/AC differentials in the same run |
| centrifuge fluid-combi switch | tested | LU: fluid-carrying combi alone (no Fluid Addon block), recipe oritech:centrifuge/fluid/clay, clay x1 for exactly 6,400 FE, tank emptied; CE no-addon differential in the same run |
| combi base capacity/insert/chambers/burst on generic machines | tested (unit) | `the_combi_base_clamps_its_long_bonuses_to_the_port_figures`; the fields feed the same tick paths the plain addons proved (slice 5) |
| combi beside another addon (scan-stop ordering) | not ported | deviation 1 |
| combi loot data preservation (`nbt_block_loot_function`) | not ported | slice 22 deviation 4 (stands); next slice |
| extender traversal on non-splicer machines | not ported | slice 23 deviation 3 (stands) |
| splicer GUI shrink button | not ported | slice 23 deviation 1 (stands) |
| laser arm addons/redstone (19), hunter/budding (20), special addons (21), combi (22), splicer (23) | tested (unchanged) | LA–LQ + LR + LS green in the same run |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.32)

> A combi fitted alone in a machine slot now applies its whole stored
> tally, as upstream's sole-combi gather does. A Speed Addon shrunk by
> the Addon Splicer comes out carrying speed 2/3 and efficiency 1.2;
> clicked alone into a pulverizer it finishes a bone in exactly 67
> ticks for exactly 3,886 FE, the plain speed addon's own figures,
> against the plain machine's 100 ticks and 3,200 FE. A fluid-carrying
> combi alone in a centrifuge switches it to the fluid recipe table:
> 250 mB of water and one dirt make one clay in exactly 100 ticks for
> exactly 6,400 FE with no Fluid Addon block fitted. The brief's 3,216
> FE figure dropped the speed addon's 1.2 efficiency; the spliced tally
> carries it, and the leg asserts the faithful 3,886. Package 503,324 B,
> sha256 `a6f98be24e9b9e81041e2f32363e0d48f009214f84bec393073bffb9671349f6`.

## Next slice

**Combi loot data preservation — a broken combi keeps its tally, surface
first.** Gap line: slice 22 deviation 4 (the jar's loot runs
`oritech:nbt_block_loot_function`, copying the combi entity's stored
data onto the dropped stack; this port's combi loot is the plain
self-drop every addon here ships, so a broken data-carrying combi drops
a plain combi and its spliced tally is lost). It fits the tier because
it is the same component write the splicer already performs
(`ItemStack::set` with `AddonData`, slice 23) moved to the break path,
plus the pin's block-drops surface other ports use to carry a block
entity's saved compound onto the dropped stack (the
`minecraft:block_entity_data` route recorded in ARCHITECTURE §3) —
gate each part first: the drops hook at this pin, whether the combi
entity's saved `data` compound is readable at break time the way
`combi_data_at` reads it in tick, and whether the dropped stack's
component survives pickup into the inventory the way LS's taken stack
did. The in-game assertion that would prove it: a splicer-produced
Speed combi clicked into a pulverizer (LT's rig), the combi broken by
hand, the dropped item picked up with its `oritech:addon_data`
component parsed from the inventory (speed 2/3, efficiency 1.2), then
that recovered stack clicked into a fresh pulverizer finishing a bone
in exactly 67 ticks for exactly 3,886 FE again — with a plain combi
broken the same way dropping a component-free stack as the
differential, and `SELFTEST_LOOT=1` expecting the plain drop failing
EXIT:1. Absent a part → `blocked(<symbol>)` per part; the hunter-mode
cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop query
(`blocked(no-bonemeal-validity-query)`), extender traversal on
non-splicer machines (slice 23 deviation 3), the splicer GUI button
(slice 23 deviation 1) and the bio/fuel generator fallback stand
unchanged.

## Slice 25 — combi loot data preservation (0.2.33, SDK 11cd443)

**The family:** slice 22 deviation 4, taken as written — a broken combi
keeps its tally, surface first. Pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape (one drops
hook on the existing combi block entity). Version 0.2.32 → **0.2.33**.
No new content blocks; `carry_content.py --check` → 543 files, 0 differ.
Gate evidence: `ports/_shared/evidence/oritech/combiloot-gate.log`.

### The surface verdicts (per part, this pin)

All present — no part `blocked(<symbol>)` (`combiloot-gate.log`):

- **Drops route — present, two spellings.** `Hooks::block_drops(level,
  event)` (vocab `hooks/block_drops.rs:17`) with `event.block_entity` and
  mutable `event.drops: Vec<ItemDrop>`; and the vanilla
  `minecraft:block_entity_data` component route ARCHITECTURE §3 records
  (the rftoolsutility `carry_machine` precedent: `apply_components` patch
  on the drop stack). The port writes the `oritech:addon_data` component
  directly instead — the jar's combi loot entry runs
  `oritech:nbt_block_loot_function`, copying the tally onto the stack as
  that component, and the brief's assertion parses `addon_data` from the
  picked-up inventory, which the `block_entity_data` spelling would not
  show. The write is the splicer's proven `stack.set(&AddonData, tally)`.
- **Break-time read — present.** `LevelHost::block_entity_data(entity)`
  reads the saved compound held through the event after a player's break
  removed the entity (the hook's own doc); `shrunk_from_saved`'s decode of
  the `data` key is the same read `combi_data_at` does in tick.
- **Pickup survival — present by type identity, proven in game (LW).**
  `ItemDrop.stack` is the `ItemStack` the splicer writes; item-entity
  spawn takes it as-is and pickup merges it unchanged (LW's parsed
  inventory component is the proof).

One substrate wrinkle the gate measured: `block_drops` runs on a
read-only `LevelHost`, which cannot name an item by id (`ItemKey::id`
needs a `Host`), so the combi item the tally may be written on is
resolved once in `register` and cached (`COMBI_ITEM`, the rftoolsutility
tank pattern).

### What was added

- `src/support.rs`: `combi_tally_from_saved` (the decodable-`data`-tag
  distinction `shrunk_from_saved` cannot make: a plain combi stores no
  tag and must drop component-free), `carry_combi_loot` (combi state →
  saved data → tally → `stack.set(&AddonData, …)` on the combi drop),
  `COMBI_ITEM`/`note_combi_item`, and one glue test
  (`only_a_saved_combi_with_a_data_tag_carries_a_tally_to_its_drop`: the
  spliced tally round-trips, absent and malformed tags answer `None`).
- `src/lib.rs`: the `block_drops` hook and the registrar-side item key.
- `tools/e2e.sh`: phase **LW** (splicer-shrunk lone Speed combi clicked
  into the LT pulverizer, broken by hand in survival with an iron
  pickaxe — the `iron_block` template's correct tool — picked up with
  its `oritech:addon_data` parsed from the inventory (speed 0.6666667,
  efficiency 1.2), the recovered stack clicked into a fresh pulverizer
  finishing a bone in exactly 67 ticks for exactly 3,886 FE, and a plain
  combi broken the same way dropping component-free) +
  `SELFTEST_LOOT=1`.

### Deviations (slice 25)

1. **Slice 22 deviation 4 is closed.** The whole stored tally travels
   (the component is one value), so a broken silk/yield/fluid combi
   keeps its counters too, not only the Speed base this slice proves.
2. **The tally is written as `addon_data`, not `block_entity_data`.**
   Upstream's loot function copies the entity data onto the stack as the
   addon-data component; the vanilla BE-data spelling would only
   reappear after placement. Placement therefore reuses the proven
   `place_addon` path unchanged.
3. **Breaks that never build drops write nothing.** A creative break
   fires no `block_drops` (the hook's documented player-break path is
   the survival one the leg uses); explosions/mob breaks that do fire
   it get the same write.

### TDD

| Step | Result | Log |
|---|---|---|
| red: 1 new glue test (`todo!()` body) | **258 passed; 1 failed** | `combiloot-test-red.log` |
| green | **259 passed**, 0 failed | `combiloot-test-green.log` |
| fmt + clippy (`-D warnings`) | exit 0 after rustfmt on the two sources | `combiloot-lint.log`, `combiloot-lint2.log` |
| carry `--check` | 543 files, 0 differ | `combiloot-carry-check.log` |
| package ×2 | byte-identical **505,636 B**, sha256 `335d9143…`, 553 entries, no `Cargo.lock` | `combiloot-package1.log`, `combiloot-package2.log` |
| check + fits (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`, from the port dir) | exit 0 ×2, `11cd443 made for`, `PAIR_EXIT:0` | `combiloot-check.log` |
| verify-sdk-package | exit 0, 553 entries, no packed Cargo.lock, tree matches | `combiloot-verify.log` |
| launcher build | `oritech 0.2.33` compiled (`native-11cd443-1c2df9041229`); `strings liboritech.so` shows `carry_combi_loot`, `combi_tally_from_saved`, `note_combi_item`. (Offline `generate-lockfile` exited 101 again; the launcher build succeeded regardless, no tree lock left.) | `combiloot-launcher-build.log`, `combiloot-lock.log` |
| e2e default (local slot via `build-slot.sh run --step e2e` with `BUILD_LOCAL=1`; slot compiles forwarded) | **PASS + EXIT:0** (whole scenario incl. LW; LT/LU, LS and LR green in the same run) | `e2e-combiloot-default.log` |
| e2e `SELFTEST_LOOT=1` | **FAIL + EXIT:1** — `the recovered combi's speed is '0.6666667', expected '1.0'` at LW | `e2e-combiloot-selftest.log` |

Failed attempts kept as evidence: `e2e-combiloot-default1.log` EXIT:1 —
the fist break dropped nothing (the combi copies the `iron_block`
template, whose correct tool is a pickaxe; the leg now breaks with an
iron pickaxe, the rftoolsutility pattern);
`e2e-combiloot-default2.log` / `default3.log` EXIT:1 at LS's splicer
assembly and `default4.log` EXIT:1 at LF's look-at-block (the
stance-lag class of slices 19–24 under a five-e2e box);
`e2e-combiloot-default5.log` … `default8.log` EXIT:1 at LW's reuse
click — a leftover `machine_core_2` at (36,101,18) occluded the
north-face raycast (`no face of block [36, 100, 20] is visible from
here: oritech:machine_core_2 at [36, 101, 18] is in the way`, named by
the interact error in default8); the reuse rig now clears its volume
first. Default5–7 also carry two harness defects since fixed (select by
item left the pickaxe in hand — now select by slot index; a diagnostic
`head -c` under `pipefail`).

### In-game verdicts (0.2.33 code, `e2e-combiloot-default.log`)

```
== LW: a broken spliced Speed combi drops its tally and re-runs at 67/3886 ==
  recovered combi components: {"oritech:addon_data":{crop_filter:0b,data:{efficiency:1.2f,energy_bonus_capacity:0L,energy_bonus_transfer:0L,extra_chambers:0,max_burst_ticks:0,speed:0.6666667f},fluid:0b,quarry_count:0,silk:0b,yield_count:0}}
  broken by hand, the spliced combi's drop picked up carrying its tally: speed 0.6666667 efficiency 1.2 (parsed from the inventory component)
  recovered combi in a fresh pulverizer: bone finished in exactly 67 ticks for exactly 3886 FE, minecraft:bone_meal x6 -- the tally survived break, drop and pickup
  plain combi broken the same way: exactly one component-free combi picked up (the differential)
PASS: … EXIT:0
```

The recovered stack's tally source is only the drop: it was clicked in
from the hand after a survival break and a pickup, never give-entered
with a component. LT, LU, LS and LR stay green in the same run as the
differentials. No screenshot: the run is `--offscreen` headless parsed
assertions, as every slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| combi loot data preservation (`nbt_block_loot_function`) | tested | LW: spliced Speed combi broken by hand, dropped stack parsed from inventory (speed 0.6666667, efficiency 1.2), recovered stack in a fresh pulverizer at exactly 67 ticks / 3,886 FE; plain combi differential component-free in the same run |
| combi tally carry rule (absent vs stored tag) | tested (unit) | `only_a_saved_combi_with_a_data_tag_carries_a_tally_to_its_drop` |
| combi beside another addon (scan-stop ordering) | not ported | slice 24 deviation 1 (stands); next slice |
| extender traversal on non-splicer machines | not ported | slice 23 deviation 3 (stands) |
| splicer GUI shrink button | not ported | slice 23 deviation 1 (stands) |
| laser arm addons/redstone (19), hunter/budding (20), special addons (21), combi (22), splicer (23), sole-combi base (24) | tested (unchanged) | LA–LQ + LR + LS + LT + LU green in the same run |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.33)

> A broken Combi Addon now keeps the tally it stored. Its loot runs the
> equivalent of upstream's nbt block loot function: the entity's saved
> data is written back onto the dropped stack as the addon_data
> component, so a Speed combi shrunk by the Addon Splicer, fitted in a
> pulverizer and broken by hand, comes back as a stack carrying speed
> 2/3 and efficiency 1.2 (parsed from the inventory) — and clicked into
> a fresh pulverizer it finishes a bone in exactly 67 ticks for exactly
> 3,886 FE again. A plain combi, which stored nothing, drops
> component-free. Package 505,636 B, sha256
> `335d9143fa83aa386a755dc28b5bec50e896900b67bf6d03821af789272cf3b8`.

## Next slice

**The combi scan-stop on multi-slot machines — a combi fitted beside
another addon, surface first.** Gap line: slice 24 deviation 1
(upstream's `getAllAddons` clears its queue at a combi,
`MachineAddonController.java:197-201`, so a combi beside an
earlier-scanned addon can still end sole in the result; this port
admits the tally only when exactly one addon is connected and it is the
combi). It fits the tier because it is the same addon gather seam
(`sole_combi_data`/`gathered_at`) slice 24 added, with the scan-stop
rule and its slot-order dependence as the only new logic. The in-game
assertion that would prove it: an assembler (three addon slots) fitted
with a splicer-produced Speed combi in one slot and a plain Speed Addon
in another, the combi's slot scanned first — the machine runs at the
combi's 67-tick-class figures for its recipe (the plain Speed Addon
ignored), and with the combi in a later slot beside the plain addon the
gather that upstream's queue-clearing produces — each against the
sole-combi (LT) and plain-addon (AB) differentials in the same run,
with a `SELFTEST_SCANSTOP=1` expecting the gathered (both-addons)
figures failing EXIT:1. Absent a part → `blocked(<symbol>)` per part;
the hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less
crop query (`blocked(no-bonemeal-validity-query)`), extender traversal
on non-splicer machines (slice 23 deviation 3), the splicer GUI button
(slice 23 deviation 1) and the bio/fuel generator fallback stand
unchanged.

## Slice 26 — the combi scan-stop on multi-slot machines (0.2.34, SDK 11cd443)

**The family:** slice 24 deviation 1, taken as written — a combi fitted
beside another addon, surface first. Pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape (the addon
gather seam every machine tick shares). Version 0.2.33 → **0.2.34**. No
new content blocks; `carry_content.py --check` → 543 files, 0 differ.
Gate evidence: `ports/_shared/evidence/oritech/scanstop-gate.log`.

### The gate's two re-derivations (the brief's literal figures do not survive either)

1. **A lone-Speed combi is degenerate.** The brief's rig — a combi spliced
   from one Speed Addon beside a plain Speed Addon — stores exactly the
   plain addon's tally (2/3, 1.2; LT/LW), so combi-first (stop → combi
   whole), combi-later (gather speed + the combi's neutral block settings,
   `BlockContent.java:268`) and both-gathered all run the assembler at
   32 ticks / 7,392 FE, and no ticks/FE assertion can fail. The leg
   therefore splices **two** Speed Addons through the splicer's extender
   (the LS rig), storing speed 0.5 / efficiency 1.4 — still a spliced Speed
   combi beside a plain Speed Addon, with both slot orders observable.
2. **`processing_ticks` widened the speed to f64 (a port defect, fixed).**
   LX case B stalled at progress 32 (`e2e-scanstop-default1.log`): upstream
   compares `progress >= time * speed` in f32 (`MachineBlockEntity.java:
   189`), and 48 × 0.6666667f rounds to exactly 32.0f (32 ticks); widening
   the f32 speed to f64 first gives 32.00000095 and ceils to 33 — the
   figure slice 8's unit test had pinned. `processing_ticks` now takes the
   product in f32; the pinned test reads 32 with the reason, and every
   other duration test stands (261 passed).

### Upstream semantics (clone v1.2.13 `4069b6d`, cited in the gate log)

| Fact | Upstream file | This port |
|---|---|---|
| scan queues base slots in order, adds each result entry, stops AT a combi (`toAdd.clear`, `maxIterationCount = 0`, `break`) | `MachineAddonController.java:134-136,187-201` | `scan_stop` over the slot-ordered fitted blocks |
| result size 1 and combi → its stored base whole; otherwise gather the result (a combi gathers as its neutral block settings) | `MachineAddonController.java:217-265`; `BlockContent.java:268`; `CombiAddonEntity.getAsSettings` is never called | `sole_combi_tally` on the stopped result + `gathered` over `scan_stop` |
| assembler slot order (0,0,-1), (0,0,2), (1,0,0) | `AssemblerBlockEntity.java:92-98` | `addon_slots(assembler_block)`, same order |
| centrifuge fluid switch called on every result entry | `CentrifugeBlockEntity.java:160-164` over `:217-218,246` | `centrifuge_fluid_switch` over the stopped result |

### What was added

- `src/runtime.rs`: `scan_stop`; `sole_combi_tally` re-read on the stopped
  result (a combi scanned first ends sole however many addons follow);
  `centrifuge_fluid_switch` over the stopped result; `processing_ticks`
  takes its product in f32. Tests: the stop prefix in slot order, the
  two-Speed combi's assembler figures whole (359 FE/t, 24 ticks, 8,616 FE)
  vs gathered (231, 32, 7,392), the later-combi non-sole cases, the fluid
  switch beside a combi and after one.
- `src/support.rs`: `gathered` gathers the stopped result; the combi tally
  read split into `fitted_combi_tally` (any fitted combi, for the
  centrifuge switch) and `sole_combi_data` (sole after the stop, for
  `gathered_at`); the readout names the stopped result, as upstream's
  connected list holds it.
- `tools/e2e.sh`: phase **LX** (fresh assembler at (36,100,20); two-Speed
  combi spliced, taken and click-placed in slot0 beside a plain Speed
  Addon setblock in slot1: readout `addons combi`, two motors in exactly
  24 ticks for exactly 8,616 FE; then plain Speed in slot0, combi clicked
  into slot1: readout `addons speed+combi`, two motors in exactly 32 ticks
  for exactly 7,392 FE; inputs consumed and output cleared between) +
  `SELFTEST_SCANSTOP=1`.

### Deviations (slice 26)

1. **Slice 24 deviation 1 is closed for the base gather.** A combi scanned
   first is the whole tally beside any later addons, and addons queued
   after a combi are unscanned in the gather and the readout. On
   one-slot machines the two rules coincided already.
2. **The redstone gate still reads the fitted slots, not the stopped
   result.** A Control Unit Addon queued after a combi would gate here
   and stand disconnected upstream. No leg fits that pair; it is the
   remaining scan-stop-adjacent gap, at the `redstone_gate` seam.
3. **The laser arm is unchanged.** Its one slot makes the combi first and
   only by construction (`combi_data_at` path), so the stop changes
   nothing there; LR/LW/LT/LU stay green in the same run.
4. **`generator_burn_ticks` keeps its f64 product.** The same widening
   exists on the generator burn path (`(int)(time * speed / eff)`); no
   carried duration lands on the boundary there, and LX measured only
   the processing path. Recorded, not touched.

### TDD

| Step | Result | Log |
|---|---|---|
| red: 2 new tests + 2 updated expectations (`todo!()` stub) | **258 passed; 3 failed** | `scanstop-test-red.log` |
| green 1 | **261 passed**, 0 failed | `scanstop-test-green.log` |
| red 2: the f32 duration (33 pinned → 32 expected) | **259 passed; 2 failed** | `scanstop-test-red2.log` |
| green 2: f32 product in `processing_ticks` | **261 passed**, 0 failed | `scanstop-test-green2.log` |
| fmt + clippy (`-D warnings`) | exit 0 after two format fixes | `scanstop-lint.log`, `scanstop-lint2.log`, `scanstop-lint3.log` |
| carry `--check` | 543 files, 0 differ | `scanstop-carry-check.log` |
| package ×2 (final bytes, after the f32 fix) | byte-identical **507,212 B**, sha256 `efb58f89…`, 553 entries, no `Cargo.lock` | `scanstop-package3.log`, `scanstop-package4.log` |
| check + fits (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`, from the port dir) | exit 0 ×2, `11cd443 made for`, `PAIR_EXIT:0` | `scanstop-check2.log` |
| verify-sdk-package | exit 0, 553 entries, no packed Cargo.lock, tree matches | `scanstop-verify2.log` |
| launcher build | `oritech 0.2.34` compiled (`native-11cd443-e8c6598e18d4`); `strings liboritech.so` shows `scan_stop`. (Offline `generate-lockfile` exited 101 again; the launcher build succeeded regardless, no tree lock left.) | `scanstop-launcher-build2.log`, `scanstop-lock2.log` |
| e2e default (local slot via `build-slot.sh run --step e2e` with `BUILD_LOCAL=1`; slot compiles forwarded) | **PASS + EXIT:0** (whole scenario incl. LX both orders; LW loot, LT/LU sole-combi, LS splicer and LR green in the same run) | `e2e-scanstop-default.log` |
| e2e `SELFTEST_SCANSTOP=1` | **FAIL + EXIT:1** — `PROGRESS is '20', expected '0'` at LX case A (primed the gathered 7,392 FE; the combi tally needs 8,616, so it stalled at 20 of 24 ticks) | `e2e-scanstop-selftest.log` |

Failed attempts kept as evidence: `e2e-scanstop-default1.log` EXIT:1 at
LX case B (`PROGRESS is '32'` — the f64-widened duration the f32 fix
above closes; case A had already passed at 24/8,616 in that run);
`e2e-scanstop-default2.log` EXIT:1 at LS's splicer assembly (the
stance-lag class of slices 19–25 under a loaded box; the rerun passed).
The first package pair (`scanstop-package1/2.log`, `scanstop-check.log`,
506,995 B `3575631d…`) predates the f32 fix and was superseded by the
package3/4 bytes the e2e ran.

### In-game verdicts (0.2.34 code, `e2e-scanstop-default.log`)

```
== LX: a combi scanned first stops the assembler's addon scan ==
  two-speed combi components: {"oritech:addon_data":{…,data:{efficiency:1.4000001f,…,speed:0.5f},…}}
  combi scanned first: the plain Speed Addon in the later slot was never scanned (readout addons combi), two motors in exactly 24 ticks at 359 FE for exactly 8616 FE, every input consumed
  combi scanned later: the scan gathered the plain speed addon and the combi's neutral settings (readout addons speed+combi), two motors in exactly 32 ticks at 231 FE for exactly 7392 FE -- against case A's 24/8616 and AP's plain 48/6144 in this run
PASS: … EXIT:0
```

Both combis are splicer-produced stacks clicked in by hand (never
give-entered), and the plain addons are setblock-placed blocks (AB's
precedent); the motor inputs enter by the `/oritech slot` harness writes
(the Atomic Forge precedent, the addon cells occluding the click faces).
LT, LU, LW, LS and LR stay green in the same run as the differentials.
No screenshot: the run is `--offscreen` headless parsed assertions, as
every slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| combi scan-stop, combi scanned first (multi-slot) | tested | LX case A: two-Speed combi in assembler slot0 beside plain Speed in slot1, readout `addons combi`, two motors in exactly 24 ticks / 8,616 FE, inputs consumed; `SELFTEST_SCANSTOP=1` stalls at progress 20 EXIT:1 |
| combi scan-stop, combi scanned later (multi-slot) | tested | LX case B: plain Speed in slot0, combi in slot1, readout `addons speed+combi`, two motors in exactly 32 ticks / 7,392 FE (the plain speed addon's figures); AP plain 48/6,144 differential in the same run |
| scan-stop prefix / sole-after-stop / fluid-beside-combi rules | tested (unit) | `the_scan_stops_at_the_first_combi_in_slot_order`, `a_combi_scanned_first_runs_whole_beside_a_plain_speed_addon`, `a_combi_beside_another_addon_is_not_the_sole_tally`, `centrifuge_fluid_switch_reads_a_sole_fluid_combi` |
| processing duration float product (f32) | tested (unit + in game) | `processing_ticks(48, 2/3f) = 32` (slice 8 test re-pinned); LX case B finishes in 32 ticks in game |
| redstone gate on a Control Unit queued after a combi | not ported | deviation 2 |
| extender traversal on non-splicer machines | not ported | slice 23 deviation 3 (stands) |
| splicer GUI shrink button | not ported | slice 23 deviation 1 (stands) |
| laser arm addons/redstone (19), hunter/budding (20), special addons (21), combi (22), splicer (23), sole-combi base (24), combi loot (25) | tested (unchanged) | LA–LQ + LR + LS + LT + LU + LW green in the same run |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices,rust-review,rust-port

## Changelog (0.2.34)

> A combi fitted ahead of another addon now stops the machine's addon
> scan, as upstream's queue-clearing does. In an assembler with a combi
> spliced from two Speed Addons in its first slot and a plain Speed
> Addon in a later one, the plain addon is never scanned: the machine
> runs at the combi's whole stored tally (speed 0.5, efficiency 1.4) and
> makes two motors in exactly 24 ticks for exactly 8,616 FE, the
> readout naming only the combi. With the plain addon in the earlier
> slot the scan gathers speed and the combi's neutral settings — exactly
> 32 ticks for exactly 7,392 FE, the plain speed addon's figures. The
> processing duration now takes its product in f32 as the jar's float
> comparison does, so that 32 is exact. Package 507,212 B, sha256
> `efb58f89c2aa259a10d16b82991adc609144b7343983eb835c7df4ce7c2536d5`.

## Next slice

**Extender traversal on non-splicer machines — an extender in a base
slot offers its neighbours, surface first.** Gap line: slice 23
deviation 3 (lines 6073-6075: "On any other machine an extender in a
slot gathers as a neutral block here; upstream's scan would extend
there too. Only the splicer's tick reads its neighbours' reach."). It
fits the tier because it is the same slot scan this slice stopped at a
combi (`getAllAddons` queues an extender's six neighbours for the next
iteration, `:187-195`, bounded by the extender budget `:170-177` and the
core-quality iteration cap `:112`), with the neighbour read already in
the port (`block_at` over the six offsets, as the splicer's link uses).
The in-game assertion that would prove it: a pulverizer with an
extender clicked into its one addon slot (5,100,0) and a plain Speed
Addon setblock beside the extender at (5,101,0) — the bone finishes in
exactly 67 ticks for exactly 3,886 FE (AB's figures) with the readout
naming speed through the extender, against the extender-alone
differential (100 ticks / 3,200 FE, AC) and a speed addon two cells from
the extender staying unscanned, with `SELFTEST_EXTENDER=1` priming the
plain 3,200 FE and failing EXIT:1. Gate first: the pulverizer's
core-quality source (the `getCoreQuality` default 1 at `:53-55` against
any override), whether the scan-stop still truncates the extended queue
at a combi neighbour, and the pin's neighbour block reads. Absent a
part → `blocked(<symbol>)` per part; the hunter-mode cycle
(`blocked(no-hunter-mode-cycle)`), the age-less crop query
(`blocked(no-bonemeal-validity-query)`), the splicer GUI button
(slice 23 deviation 1), the redstone-after-combi gate (slice 26
deviation 2) and the bio/fuel generator fallback stand unchanged.

## Slice 27 — extender traversal on the pulverizer (0.2.35, SDK 11cd443)

**The family:** slice 23 deviation 3, taken at its minimum — an extender
in a non-splicer machine's base slot offering its neighbours, surface
first on the one-slot pulverizer. Pin
`11cd4438f756aa5ed1fb90802dfde0cf7a9e38be` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape (the addon
scan the pulverizer tick shares). Version 0.2.34 → **0.2.35**. No new
content blocks; `carry_content.py --check` → 543 files, 0 differ.
Gate evidence: `ports/_shared/evidence/oritech/extender-gate.log`
(verdict LANDABLE on the pulverizer minimum, no `blocked(<symbol>)`).
This slice was adopted mid-flight after a provider outage and its gate,
implementation, unit tests and package were re-verified from the
artefacts before the in-game legs were finished; the harness fixes in
the TDD table are the adoption's own.

### Upstream semantics (clone v1.2.13 `4069b6d`, cited in the gate log)

| Fact | Upstream file | This port |
|---|---|---|
| one scan queues base slots, then an admitted extender's six neighbours for the next iteration, no face or facing limit | `MachineAddonController.java:108-212,344-351` | `extended_scan` over the pulverizer's one base slot, neighbours through `block_at` |
| extender budget `(int) quality`, iterations `(int) quality + 1`; a refused extender is skipped whole | `MachineAddonController.java:112,170-185` | the same budget in `extended_scan` at `PULVERIZER_CORE_QUALITY = 2.0` |
| pulverizer core quality is its own override 2, not the default 1 | `PulverizerBlockEntity.java:135-137` (:128-132 one slot) | `PULVERIZER_CORE_QUALITY` |
| a combi in the scan clears the queued extended positions and stops | `MachineAddonController.java:197-201` | `extended_scan` stops internally; `scan_stop` over its result is the identity (unit-pinned) |
| extender settings are the neutral default | `BlockContent.java:258` | extender-alone gathers neutral (LY case 2) |

### What was added

- `src/runtime.rs`: `PULVERIZER_CORE_QUALITY`,
  `EXTENDER_NEIGHBOUR_OFFSETS`, `extended_scan` (slot-ordered BFS:
  budget, dedup, combi queue-clear). Tests: the slot extender offering
  its upper neighbour, extender-alone/far-speed gathering plain, chained
  extenders spending the quality budget (a third refused whole), two
  extenders sharing a neighbour scanning it once, and a combi beside the
  extender discarding the extended queue.
- `src/support.rs`: `pulverizer_scan` (base slot through
  `extended_scan` at quality 2 over `block_at` neighbour reads) and
  `pulverizer_gathered` (a sole combi in the extended result whole,
  otherwise the stopped scan gathered), wired into the pulverizer tick,
  readout, buffer capacity and the `/oritech energy` seam.
  `splicer_scan` now names the same `EXTENDER_NEIGHBOUR_OFFSETS` table
  (behaviour unchanged).
- `tools/e2e.sh`: phase **LY** (extender setblock in the pulverizer's
  slot (5,100,0): a plain Speed Addon on its upper neighbour (5,101,0)
  finishes the bone in exactly 67 ticks for exactly 3,886 FE with the
  readout naming `speed+extender`; the extender alone takes the plain
  100 ticks / 3,200 FE; a Speed Addon two cells above the extender at
  (5,102,0) stays unscanned at the plain figures) +
  `SELFTEST_EXTENDER=1`. Harness fixes from the adoption, assertions
  unchanged: the LS splicer assembly loop takes the arm loop's
  `ls_empty_hand` hardening (a lagging `clear` left a held item selected
  and diverted the click from assembly — the slice-19-to-26 stance-lag
  class), LY primes from `ADDON_TICKS * ADDON_RATE` because LI
  reassigns `ADDON_SPENT` to its measured 1,536, LY empties out0 first
  (48 bone meal accumulated by earlier legs; +18 would pass the 64
  stack the output-fit gate refuses whole on), and the mid-craft read
  holds at 30 ticks (60 plus overhead elapsed 81 game ticks, past the
  67-tick craft).

### Deviations (slice 27)

1. **Slice 23 deviation 3 is narrowed to the pulverizer, not closed.**
   Traversal on other machines (assembler, furnace, laser arm, …)
   stays base-slot-only; their quality sources differ (multiblock core
   averages, the default 1) and are not this slice's minimum.
2. **The redstone gate does not read through an extender.**
   `redstone_gate` reads base slots only (slice 26 deviation 2 stands
   beside it): a Control Unit Addon offered through an extender gathers
   neutral here and does not gate. Not attempted — LY asserts
   speed/FE only.
3. **`ADDON_USED`-by-another-controller skip not modelled** (standing:
   no `addon_used` surface anywhere in the port).
4. **`layeredExtenders=true` config not modelled** (shipped default
   false, as the splicer's rule already assumes).
5. **The splicer keeps its one-level `splicer_connected`** (slice 23
   deviation 2 stands, chained extenders and the Capacitor Addon
   Extender included); the full budget rule lives only on the
   pulverizer path.

### TDD

| Step | Result | Log |
|---|---|---|
| gate (verdict LANDABLE, pulverizer quality source 2.0) | adopted, re-read with citations | `extender-gate.log` |
| red: 5 new `extended_scan` tests (`todo!()` stub) | **261 passed; 5 failed** | `extender-test-red.log` |
| green | **266 passed**, 0 failed | `extender-test-green.log`; re-run fresh in the adoption: **266 passed** (`extender-adopt-test.log`) |
| fmt + clippy (`-D warnings`) | exit 0 (one format fix) | `extender-lint.log`, `extender-lint2.log`; fresh: `extender-adopt-lint.log` exit 0 |
| carry `--check` | 543 files, 0 differ | `extender-carry-check.log`, `extender-adopt-carry-check.log` |
| package ×2 | byte-identical **509,881 B**, sha256 `50f476b2…`, 553 entries, no `Cargo.lock` | `extender-package1.log`, `extender-package2.log`; fresh: `extender-adopt-package1.log`, `extender-adopt-package2.log` (same sha) |
| check + fits (scoped local pair, `HORIZON_SDK_BASE=…/sdk/11cd443/channel`, from the port dir) | exit 0 ×2, `11cd443 made for`, `PAIR_EXIT:0` | `extender-check.log`; fresh: `extender-adopt-check.log` |
| verify-sdk-package | exit 0, 553 entries, tree matches | `extender-verify.log`, `extender-adopt-verify.log` |
| launcher build | `oritech 0.2.35` compiled (`native-11cd443-032d6f818e6a`, `strings liboritech.so` shows `extended_scan`/`pulverizer_scan`). Adopted: a fresh build in the adoption exited 5 — the launcher's Nightly moved to pin `7ec3f5b` (owner ruling 2026-12-14) and refuses the 11cd443 pin; this in-flight slice finishes at 11cd443 as briefed (`extender-adopt-launcher-build.log`) | `extender-launcher-build.log` |
| e2e default (local slot via `build-slot.sh run --step e2e` with `BUILD_LOCAL=1`; slot compiles forwarded) | **PASS + EXIT:0** (whole scenario incl. LY all three cases; LX 24/8,616 + 32/7,392, LW, LT, LU, LS and LR green in the same run) | `e2e-extender-default.log` |
| e2e `SELFTEST_EXTENDER=1` | **FAIL + EXIT:1** — `PROGRESS is '55', expected '0'` at LY case 1 (primed the plain 3,200 FE; the through-extender tally needs 3,886 at 58 FE a tick, so it stalled at 55 of 67 ticks) | `e2e-extender-selftest.log` |

Failed attempts kept as evidence: `e2e-extender-default1.log` EXIT:1 at
LF's designator look (the stance-lag class; later runs pass it);
`e2e-extender-default2.log` EXIT:1 at LS's splicer assembly (held-item
clear lag, closed by the `ls_empty_hand` hardening above);
`e2e-extender-default3.log` EXIT:1 at LY case 1 (primed LI's reassigned
1,536 FE, stalled at progress 26 — the arithmetic 1536 − 28 = 26 × 58
in the log proves it);
`e2e-extender-default4.log` EXIT:1 at LY case 3 (out0 at 60 bone meal,
+6 past the 64 stack, craft refused whole at progress 0 with the prime
unspent); `e2e-extender-default5.log` EXIT:1 at LY case 1's mid-craft
read (81 game ticks elapsed past the 67-tick craft). Cases 1 and 2
passed in default4 before its case-3 refusal, which is how the prime
and traversal were first proven in game.

### In-game verdicts (0.2.35 code, `e2e-extender-default.log`)

```
== LY: an extender in the pulverizer slot offers its neighbours ==
  through the extender: a plain Speed Addon on the extender's neighbour finished the bone in exactly 67 ticks at 58 FE for exactly 3886 FE (readout addons speed+extender)
  extender alone: exactly 100 ticks for exactly 3200 FE (the extender's own settings are neutral)
  two cells away: the far Speed Addon stayed unscanned (readout addons extender), exactly 3200 FE for the bone
PASS: … EXIT:0
```

The extender and the plain addons are setblock-placed blocks (AB/LX
precedent); the bone enters by click (`feed`) and the FE by the
`/oritech energy` harness prime, with ticks and buffer parsed at both
ends. LX's two scan-stop cases and the LW/LT/LU/LS/LR legs stay green
in the same run as the differentials. No screenshot: the run is
`--offscreen` headless parsed assertions, as every slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| extender traversal, pulverizer (neighbour offers, quality-2 budget) | tested | LY: extender in slot (5,100,0) + plain Speed neighbour (5,101,0) → 67 ticks / 3,886 FE, readout `speed+extender`; `SELFTEST_EXTENDER=1` stalls at progress 55 EXIT:1 |
| extender alone gathers neutral | tested | LY case 2: exactly 100 ticks / 3,200 FE (AC's differential) |
| scan-stop over the extended queue | tested (unit); combi cases in game via LX | `a_combi_beside_the_extender_discards_the_extended_queue`; LX A/B 24/8,616 + 32/7,392 green in the same run |
| chained extenders / shared-neighbour dedup | tested (unit) | `chained_extenders_spend_the_quality_budget`, `two_extenders_sharing_a_neighbour_scan_it_once` |
| extender traversal on other machines | not ported | deviation 1 (slice 23 deviation 3 narrowed, not closed) |
| redstone gate through an extender | not ported | deviation 2 |
| splicer GUI button | not ported | slice 23 deviation 1 (stands) |
| laser arm addons/redstone (19), hunter/budding (20), special addons (21), combi (22), splicer (23), sole-combi base (24), combi loot (25), scan-stop (26) | tested (unchanged) | LA–LQ + LR + LS + LT + LU + LW + LX green in the same run |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.35)

> An Extender in the pulverizer's addon slot now offers its six
> neighbours to the addon scan, as upstream's queue does. A plain Speed
> Addon beside the extender finishes the bone in exactly 67 ticks for
> exactly 3,886 FE through the extender (the readout naming speed),
> while the extender alone — and a speed addon two cells away — takes
> the plain 100 ticks and 3,200 FE. The scan runs at the pulverizer's
> own core quality 2 (its extender budget), stops at a combi in the
> extended queue, and dedups shared neighbours. Package 509,881 B,
> sha256 `50f476b20a28f8bdbbdc6558d140cd374ad184f8a4695cf5c1b0c4b9ce04aa4b`.

## Next slice

**The redstone gate over the scanned result — a Control Unit Addon
offered through an extender (and queued after a combi) gates as
upstream's connected list does, surface first on the pulverizer.**
Gap lines: slice 27 deviation 2 (`redstone_gate` reads base slots only,
so a Control Unit on an extender's neighbour gathers neutral here) and
slice 26 deviation 2 (a Control Unit queued after a combi would gate
here and stand disconnected upstream), the same `redstone_gate` seam.
It fits the tier because it is the same stopped/extended scan result
this slice and slice 26 already compute for the gather; only the gate's
input list changes. The in-game assertion that would prove it: a
pulverizer with an extender in its one slot and a powered Control Unit
Addon on the extender's neighbour, a bone fed and 10,000 FE primed —
progress 0, recipe none and exactly 10,000 FE held for 60 ticks (AK's
gate figures through the extender) — then the signal removed and the
same bone finishing in exactly 100 ticks for exactly 3,200 FE, with
`SELFTEST_REDSTONE_EXTENDER=1` (signal left on) failing EXIT:1. Gate
first: whether upstream's disabled check runs over the stopped result
(`getAllAddons` list) or the fitted slots, and the pin's redstone-power
read at a neighbour position. Absent a part → `blocked(<symbol>)` per
part; extender traversal on the remaining machines (deviation 1), the
hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop
query (`blocked(no-bonemeal-validity-query)`), the splicer GUI button
(slice 23 deviation 1) and the bio/fuel generator fallback stand
unchanged.

## Slice 28 — recut at 7ec3f5b, then the redstone gate over the scanned result (0.2.36)

**The family:** slice 27 deviation 2 + slice 26 deviation 2 (the same
`redstone_gate` seam), surface first on the pulverizer — after an
express recut of 0.2.35 to the new pin. Pin
`7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape. Version
0.2.35 → **0.2.36** (the recut itself kept 0.2.35). No new content
blocks; `carry_content.py --check` → 543 files, 0 differ. Gate
evidence: `ports/_shared/evidence/oritech/redstoneextender-gate.log`;
recut evidence: `redstoneextender-recut.log`.

### Recut record (step 1, before any behaviour edit)

- Main entry verified first (GitLab `horizon-rust/horizon-mods`
  `mods/oritech.toml` @ main): versions 0.2.13 (head), 0.2.12, 0.2.10,
  0.2.2, 0.2.1 — 0.2.35 and 0.2.36 both unused on main, so the recut
  keeps 0.2.35 with new bytes and the slice bumps 0.2.36. The published
  0.2.35 @11cd443 package re-measured before the recut: 509,881 B,
  sha256 `50f476b2…`.
- `repin-port.sh oritech --apply --bump none`: one manifest line
  (`[native] horizon` → `7ec3f5b…`) and the `.horizon/sdk` restage
  (adds `horizon-simd`). Zero code adaptation: the port's `src/` uses
  none of the §3 breaking-subset names (`entity_inside`,
  `living_breathe`, `server_list_ping`, `scaffolding_collision`,
  `GeneralEntityCategory`, `SceneBlock.light`,
  `SpecialModelPart.item_transform` — grep 0 hits), and the 266-test
  baseline ran green forwarded at the new pin (remote compiled
  `horizon-simd` from the restaged SDK).
- Recut package: **509,937 B**, sha256 `11a7b9aa…` (forwarded build).
  Launcher: forwarded attempt logged EXIT:7 (remote has no 7ec3f5b
  nightly/MC install), then the pinbuilt override scoped-local build
  (`HORIZON_LAUNCHER_OVERRIDE=…/launcher-pinbuilt-7ec3f5b/…`):
  `native-7ec3f5b-cd214d77dc0b`, oritech 0.2.35 compiled in 16 s.
- Recut e2e attempts (`redstoneextender-recut-e2e-attempt1.log`,
  `redstoneextender-recut-e2e2.log`, `redstoneextender-recut-e2e3.log`):
  attempt 1 invalid — the adoption edited `tools/e2e.sh` (the LZ leg)
  while the queued run was executing it, and bash offset corruption
  killed it at AM (EXIT:127; AK/AL had passed on recut bytes).
  Attempt 2 died at LF's designator look (the stance-lag class,
  exhausted under a saturated box; no `tools/` edits during it).
  Attempt 3 is the recut proof: LF passed, and LY's three cases, LX
  A/B and LW/LT/LU/LS/LR all green on recut bytes, ending EXIT:1 at
  LZ's pre-prime readout (`REDSTONE '' expected 'disabled'`) —
  expected there, since the slice-28 behaviour does not exist on
  recut bytes (the old readout's redstone field follows base slots).

### Upstream semantics (clone v1.2.13 `4069b6d`, gate log cited)

| Fact | Upstream file | This port |
|---|---|---|
| `neighborChanged` reads `hasNeighborSignal` at the addon's own position and pushes to its controller | `RedstoneAddonBlock.java:54-62` | pull read of the same signal at scanned positions |
| `setRedstonePowered` (INPUT_CONTROL default) calls `cachedController.onRedstoneEvent` | `RedstoneAddonBlockEntity.java:96-103` | `redstone_disables(connected, powered)` |
| the machine sets `disabledViaRedstone`; its tick returns before work | `MachineBlockEntity.java:508-509,93` | the saved `oritech.redstone` flag, same key |
| `writeAddons` sets controllerPos for exactly the `getAllAddons` result; entries no longer scanned lose ADDON_USED | `MachineAddonController.java:273-288,58-73` | gate membership = `extended_scan_entries` (pulverizer) |

### What was added

- `src/runtime.rs`: `extended_scan_entries` (the slice-27 BFS with
  positions; `extended_scan` is its id projection, behaviour
  unchanged). Tests: entries naming the neighbour positions in scan
  order with the gate rule over them, and a combi in the slot keeping
  the queued Control Unit out of the entries.
- `src/support.rs`: `pulverizer_entries`; `redstone_gate_at` over an
  explicit position list (`redstone_gate` delegates with the base
  slots, unchanged for other machines); the pulverizer tick gates over
  its extended entries and its readout's redstone field follows the
  same scanned set.
- `tools/e2e.sh`: phase **LZ** (extender in the slot, powered Control
  Unit on its upper neighbour, bone fed, 10,000 FE primed — progress
  0, recipe none, exactly 10,000 FE held 60 ticks, readout naming
  `redstone+extender` / `redstone disabled`; signal removed → the
  same bone finishes in exactly 100 ticks for exactly 3,200 FE) and
  **LZ2** (a spliced Speed combi in the slot stops the scan: the
  powered Control Unit on its neighbour stays unscanned, readout
  `addons combi`, bone finishes at LT's 67 ticks / 3,886 FE) +
  `SELFTEST_REDSTONE_EXTENDER=1`, plus LF harness hardening from the
  recut/final attempts: a look-failure diagnostic echo (state
  position/target on the final attempt — it read `[43.5, 96.0, 21.5]`
  twice while x/z already matched), Y added to `designator_click`'s
  stance poll, and `designator_click` re-lays its stance cell's floor
  with a checked setblock before teleporting — `arena()`'s single
  fill can silently miss a cell, dropping the player onto the natural
  terrain at y=96 under the stance (assertions unchanged).

### Deviations (slice 28)

1. **Slice 26 deviation 2 is closed for the pulverizer, stands for
   multi-slot machines.** Their gate still reads the fitted base
   slots, so a Control Unit queued after a combi there would gate
   here and stand disconnected upstream.
2. **Slice 27 deviation 2 is closed for the pulverizer** (extended
   neighbours gate, combi-queued neighbours do not). Traversal and
   the gate on other machines stay base-slot-only (slice 27
   deviation 1 stands).
3. **Pull vs push membership.** Upstream's `setRedstonePowered` does
   not check `ADDON_USED`, so a still-placed Control Unit with a stale
   controllerPos can still push after disconnection; this port reads
   current scanned membership each tick. Only the
   removed-extender/control-stays case differs; recorded, not
   attempted.
4. **`ADDON_USED`-by-another-controller skip still unmodelled**
   (slice 27 deviation 3 stands); comparator modes stay
   `blocked(no-addon-mode-control)` as before.

### TDD

| Step | Result | Log |
|---|---|---|
| recut: unit forwarded at 7ec3f5b | **266 passed**, zero code adaptation | `redstoneextender-recut-test.log` |
| recut package forwarded | 509,937 B `11a7b9aa…` | `redstoneextender-recut-package.log` |
| recut launcher forwarded attempt | EXIT:7 logged (remote has no 7ec3f5b install) | `redstoneextender-recut-launcher-forwarded.log` |
| recut launcher override build | `native-7ec3f5b-cd214d77dc0b`, oritech 0.2.35 | `redstoneextender-recut-launcher-build.log` |
| recut e2e attempts 1–3 | attempt1 invalid (script mutated mid-run, EXIT:127 at AM); attempt2 EXIT:1 at LF look; attempt3 LY/LX/LW/LT/LU/LS/LR green on recut bytes, EXIT:1 at LZ readout (expected — new behaviour absent) | `redstoneextender-recut-e2e-attempt1.log`, `redstoneextender-recut-e2e2.log`, `redstoneextender-recut-e2e3.log` |
| gate (LANDABLE, pulverizer scope incl. combi-queued) | adopted into this section | `redstoneextender-gate.log` |
| red: 2 new entry tests (`todo!()` stub) | **266 passed; 2 failed** | `redstoneextender-test-red.log` |
| green | **268 passed**, 0 failed | `redstoneextender-test-green.log`, `redstoneextender-test-green2.log` (after fmt) |
| fmt + clippy (`-D warnings`) | exit 0 (forwarded fmt does not sync back; the three rewraps applied locally from the diff) | `redstoneextender-lint.log`, `redstoneextender-lint2.log`, `redstoneextender-lint3.log` |
| carry `--check` | 543 files, 0 differ | `redstoneextender-carry-check.log` |
| package ×2 (0.2.36) | byte-identical **511,023 B**, sha256 `0359aa2b…`, 553 entries | `redstoneextender-package1.log`, `redstoneextender-package2.log` |
| check + fits | **forwarded** pair exit 0, `7ec3f5b made for`, `PAIR_EXIT:0` (the slice-27 scoped-local caveat re-measured: not needed at this pin) | `redstoneextender-check-forwarded.log` |
| verify-sdk-package | exit 0, 553 entries, tree matches | `redstoneextender-verify.log` |
| launcher build (0.2.36, override) | `native-7ec3f5b-2600036f64de`, oritech 0.2.36 compiled (`strings` shows `extended_scan_entries`) | `redstoneextender-launcher-build.log` |
| e2e default (local slot via `build-slot.sh run --step e2e` with `BUILD_LOCAL=1` on the override-built game; slot compiles forwarded) | **PASS + EXIT:0** on attempt 3 (attempts 1–2 EXIT:1 at LF's designator look — the stance-floor hole above, closed by the checked floor re-lay; logs `e2e-redstoneextender-default1/2.log`) | `e2e-redstoneextender-default.log` |
| e2e `SELFTEST_REDSTONE_EXTENDER=1` | **FAIL + EXIT:1** — `ENERGY is '10000', expected '9968'` at LZ (the gated machine held the prime; the selftest expects a tick spent) | `e2e-redstoneextender-selftest.log` |

### In-game verdicts (0.2.36 code, `e2e-redstoneextender-default.log`)

```
== LZ: a powered Control Unit on the extender's neighbour gates the pulverizer ==
  through the extender, powered: progress 0 recipe none after 60 ticks, buffer still 10000 FE, input minecraft:bone x1, addons redstone+extender, redstone disabled
  signal removed: the same bone finished in exactly 100 ticks for exactly 3200 FE after the extender gate released it, buffer 6800, out0 minecraft:bone_meal x24
== LZ2: a combi in the slot leaves the queued Control Unit unscanned ==
  combi queued control: the powered Control Unit stayed unscanned (readout addons combi), the bone finished in exactly 67 ticks for exactly 3886 FE -- the gate read the stopped scan, not the fitted slots
PASS: … EXIT:0
```

The Control Unit and redstone block are setblock-placed (AK
precedent), the combi in LZ2 is splicer-produced and click-placed
(LT pattern), the bone enters by click and the FE by the
`/oritech energy` prime, with progress/recipe/buffer parsed at both
ends. LY, LX and LW/LT/LU/LS/LR stay green in the same run as the
differentials. No screenshot: the run is `--offscreen` headless
parsed assertions, as every slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| redstone gate through an extender (pulverizer) | tested | LZ: powered Control Unit on the extender's neighbour holds progress 0 / recipe none / exactly 10,000 FE for 60 ticks; signal removed → 100 ticks / 3,200 FE; `SELFTEST_REDSTONE_EXTENDER=1` FAIL EXIT:1 |
| redstone gate, combi-queued control (pulverizer) | tested | LZ2: combi in slot, powered Control Unit unscanned, bone finishes 67 ticks / 3,886 FE, readout `addons combi` |
| scanned-entry positions / combi exclusion (pure rule) | tested (unit) | `the_extended_scan_entries_name_the_scanned_positions`, `a_combi_in_the_slot_keeps_the_queued_control_unit_out_of_the_gate` |
| recut at 7ec3f5b (266 baseline, zero adaptation) | tested | recut test/package/launcher logs in `redstoneextender-recut.log`; LY/LX/LW legs on recut bytes (attempts above) |
| redstone gate on multi-slot machines (combi-queued) | not ported | deviation 1 (slice 26 deviation 2 stands there) |
| extender traversal on other machines | not ported | slice 27 deviation 1 (stands) |
| splicer GUI button | not ported | slice 23 deviation 1 (stands) |
| laser arm addons/redstone (19), hunter/budding (20), special addons (21), combi (22), splicer (23), sole-combi base (24), combi loot (25), scan-stop (26), extender traversal (27) | tested (unchanged) | LA–LQ + LR + LS + LT + LU + LW + LX + LY green in the same run |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.36)

> Recut at the 7ec3f5b pin (zero code adaptation; 266 tests green
> unchanged), and the redstone gate now reads the scanned result on
> the pulverizer: a Control Unit Addon offered through an Extender in
> its slot gates the machine like one in the slot itself — a powered
> one on the extender's neighbour holds the craft at recipe none and
> exactly 10,000 FE until the signal goes — while a Control Unit
> queued after a combi is never scanned and does not gate. Package
> 511,023 B, sha256
> `0359aa2b1d43d02c00b5ad1068b5b032f74a6ef726c529a2262d05bcbf307926`.

## Next slice

**The redstone gate over the stopped scan on multi-slot machines —
a Control Unit queued after a combi does not gate, surface first on
the assembler.** Gap line: slice 28 deviation 1 (slice 26 deviation 2
stands for every machine but the pulverizer: their gate reads the
fitted slots, so a Control Unit in a later slot behind a combi would
gate here and stand disconnected upstream). It fits the tier because
it is the same membership rule this slice landed, over the slot-ordered
scan slice 26 already stops at a combi (`scan_stop` + sole-combi
tally), with the neighbour-signal read proven at any position. The
in-game assertion that would prove it: the LX assembler rig with the
two-Speed combi clicked into slot0 and a powered Control Unit Addon
setblock in slot1 beside a redstone block — two motors in exactly 24
ticks for exactly 8,616 FE (LX case A's figures, the control unit
unscanned), against the control-in-slot0 ordering holding the craft
at recipe none with its prime untouched — with
`SELFTEST_REDSTONE_SCANSTOP=1` failing EXIT:1 on the combi-first
ordering. Gate first: whether upstream's multi-slot machines write
controllers for the stopped result exactly as the pulverizer's scan
does (`writeAddons` over `getAllAddons`, cited in slice 28's gate),
and the assembler's slot order against the redstone read. Absent a
part → `blocked(<symbol>)` per part; extender traversal on the
remaining machines (slice 27 deviation 1), the hunter-mode cycle
(`blocked(no-hunter-mode-cycle)`), the age-less crop query
(`blocked(no-bonemeal-validity-query)`), the splicer GUI button
(slice 23 deviation 1) and the bio/fuel generator fallback stand
unchanged.

## Slice 29 — the redstone gate over the stopped scan on the assembler (0.2.37, SDK 7ec3f5b)

**The family:** slice 28 deviation 1 (slice 26 deviation 2), surface
first on the assembler — the same membership rule slice 28 landed for
the pulverizer, over slice 26's slot-ordered stopped scan. Pin
`7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape. Version
0.2.36 → **0.2.37**. No new content blocks; `carry_content.py --check`
→ 543 files, 0 differ. Gate evidence:
`ports/_shared/evidence/oritech/redstoneassembler-gate.log` (verdict
LANDABLE on the assembler, no `blocked(<symbol>)`).

### Upstream semantics (clone v1.2.13 `4069b6d`, gate log cited)

| Fact | Upstream file | This port |
|---|---|---|
| push path: neighbour signal at the addon → `onRedstoneEvent` → `disabledViaRedstone`, tick returns before work | `RedstoneAddonBlock.java:54-62`; `RedstoneAddonBlockEntity.java:96-103`; `MachineBlockEntity.java:508-509,93` | pull read of the same signal, scanned membership below |
| `writeAddons` sets the controller for exactly the `getAllAddons` result; the combi clears the queue and stops it | `MachineAddonController.java:273-288,108-212,197-201` | `gate_connected` = redstone inside `scan_stop` prefix |
| assembler slots scan (0,0,-1), (0,0,2), (1,0,0) | `AssemblerBlockEntity.java:92-98` | `addon_slots(assembler)`, same order |

### What was added

- `src/runtime.rs`: `gate_connected` (the stopped-prefix membership
  rule). Tests: combi-first excludes a queued Control Unit however
  powered; control-first (or no combi) connects.
- `src/support.rs`: `redstone_gate_scanned` (membership via
  `gate_connected`, signal read only at redstone addons inside the
  stopped prefix); the assembler tick gates through it and its
  readout's redstone field follows the scanned membership. Other
  machines keep the fitted-slot gate.
- `tools/e2e.sh`: phases **LZ3** (LX rig: two-Speed combi clicked into
  slot0, powered Control Unit setblock in slot1 with a redstone block
  above it — the craft proceeds unscanned at LX case A's exactly
  24 ticks / 8,616 FE, readout `addons combi`) and **LZ4** (the
  differential: powered Control Unit setblock in slot0, combi clicked
  into slot1 — held at recipe none / progress 0 / exactly 10,000 FE
  for 60 ticks, readout `redstone+combi` / `redstone disabled`;
  signal removed → exactly 48 ticks / 6,144 FE, AP's plain figures)
  + `SELFTEST_REDSTONE_ASSEMBLER=1`.

### Deviations (slice 29)

1. **Slice 26 deviation 2 is closed for the assembler, stands for the
   remaining multi-slot machines** (centrifuge, foundry, lava
   generator): their gate still reads the fitted slots.
2. **Extender traversal on multi-slot machines stays base-slot**
   (slice 27 deviation 1 stands): the assembler's gate reads base
   slots only, stopped — a Control Unit offered through an extender
   beside the assembler still does not gate there.
3. **Pull-vs-push stale-controller quirk** (slice 28 deviation 3
   stands); **`ADDON_USED`-by-another skip still unmodelled**
   (slice 27 deviation 3 stands); comparator modes still
   `blocked(no-addon-mode-control)`.

### TDD

| Step | Result | Log |
|---|---|---|
| gate (LANDABLE, assembler scope) | cited in gate log | `redstoneassembler-gate.log` |
| red: 2 new `gate_connected` tests (`todo!()` stub) | **268 passed; 2 failed** | `redstoneassembler-test-red.log` |
| green | **270 passed**, 0 failed | `redstoneassembler-test-green.log`, `redstoneassembler-test-green2.log` (after fmt) |
| fmt + clippy (`-D warnings`) | exit 0 (two rewraps applied locally from the diff, forwarded fmt does not sync back) | `redstoneassembler-lint.log`, `redstoneassembler-lint2.log` |
| carry `--check` | 543 files, 0 differ | `redstoneassembler-carry-check.log` |
| package ×2 (0.2.36 → 0.2.37) | byte-identical **511,850 B**, sha256 `232d5da9…`, 553 entries | `redstoneassembler-package1.log`, `redstoneassembler-package2.log` |
| check + fits | **forwarded** pair exit 0, `7ec3f5b made for` (full pin), `PAIR_EXIT:0` | `redstoneassembler-check-forwarded.log` |
| verify-sdk-package | exit 0, 553 entries, tree matches | `redstoneassembler-verify.log` |
| launcher forwarded attempt | EXIT:7 logged (remote has no 7ec3f5b install) | `redstoneassembler-launcher-forwarded.log` |
| launcher build (0.2.37, override) | `native-7ec3f5b-ec27fbb91b94`, oritech 0.2.37 | `redstoneassembler-launcher-build.log` |
| e2e default (local slot via `build-slot.sh run --step e2e` with `BUILD_LOCAL=1` on the override-built game; slot compiles forwarded) | **PASS + EXIT:0** (whole scenario incl. LZ3/LZ4; LY, LX and LW/LT/LU/LS/LR green in the same run) | `e2e-redstoneassembler-default.log` |
| e2e `SELFTEST_REDSTONE_ASSEMBLER=1` | **FAIL + EXIT:1** — `ENERGY is '10000', expected '9872'` at LZ4 (the gated assembler held its prime; the selftest expects one 128 FE tick spent). Resumed 2026-12-15: the forwarded attempt was kept local by the runner's guards (offscreen + absolute game path) and completed this leg there — canonical log copied, no duplicate rerun | `e2e-redstoneassembler-selftest.log` (attempt record `redstoneassembler-selftest-forwarded.log`) |

### In-game verdicts (0.2.37 code, `e2e-redstoneassembler-default.log`)

```
== LZ3: a powered Control Unit queued after the assembler's combi does not gate ==
  queued control unscanned: the powered Control Unit behind the slot0 combi never gated (readout addons combi), two motors in exactly 24 ticks at 359 FE for exactly 8616 FE -- LX case A's figures with a control unit fitted
== LZ4: a Control Unit in the scanned slot gates the assembler until released ==
  scanned control powered: progress 0 recipe none after 60 ticks, buffer still 10000 FE, in0 oritech:nickel_ingot x1, addons redstone+combi, redstone disabled
  signal removed: the same grid finished in exactly 48 ticks for exactly 6144 FE, buffer 3856 (AP's plain figures, control and combi neutral as fitted)
PASS: … EXIT:0
```

The combis are splicer-produced and click-placed (LX rig), the
Control Units and redstone blocks are setblock-placed (AK/LX
precedent), the motor grid enters by harness slot writes and the FE
by the `/oritech energy` prime, with progress/recipe/buffer parsed
at both ends. No screenshot: the run is `--offscreen` headless
parsed assertions, as every slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| redstone gate, combi-queued control (assembler) | tested | LZ3: combi slot0 + powered Control Unit slot1 → proceeds unscanned, two motors in exactly 24 ticks / 8,616 FE, readout `addons combi` |
| redstone gate, scanned-position control (assembler) | tested | LZ4: powered control slot0 → progress 0 / recipe none / exactly 10,000 FE held 60 ticks; signal removed → 48 ticks / 6,144 FE; `SELFTEST_REDSTONE_ASSEMBLER=1` FAIL EXIT:1 |
| stopped-prefix gate membership (pure rule) | tested (unit) | `a_control_unit_queued_after_a_combi_is_not_connected`, `a_control_unit_scanned_before_a_combi_is_connected` |
| redstone gate through an extender (pulverizer) | tested (slice 28, unchanged) | LZ/LZ2 green in the same run |
| redstone gate on remaining multi-slot machines | not ported | deviation 1 |
| extender traversal on other machines | not ported | slice 27 deviation 1 (stands) |
| splicer GUI button | not ported | slice 23 deviation 1 (stands) |
| laser arm addons/redstone (19), hunter/budding (20), special addons (21), combi (22), splicer (23), sole-combi base (24), combi loot (25), scan-stop (26), extender traversal (27), redstone-over-scanned (28) | tested (unchanged) | LA–LQ + LR + LS + LT + LU + LW + LX + LY + LZ + LZ2 green in the same run |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.37)

> The redstone gate now reads the stopped scan on the assembler too:
> a powered Control Unit Addon queued after the assembler's combi
> does not gate — the craft proceeds unscanned at the combi's whole
> tally (two motors in exactly 24 ticks for exactly 8,616 FE) — while
> the same Control Unit in the scanned first slot holds the whole
> craft at recipe none and exactly 10,000 FE until its signal goes,
> then releases it at the plain 48 ticks and 6,144 FE. Package
> 511,850 B, sha256
> `232d5da9cabe4df2fdfd4779c93808dccd260e5ae0697443e48e7055373d3f2f`.

## Next slice

**Extender traversal on the assembler — an extender in a base slot
offers its neighbours to the stopped scan, surface first.** Gap
line: slice 27 deviation 1 as narrowed for the assembler by slices
28–29 (every other machine's scan is still base-slot-only, and the
assembler is the one multi-slot machine whose gate and tally now
both read the scan). It fits the tier because it is slice 27's
`extended_scan` over three base slots at the assembler's core
quality (core average, already read for assembly), with the
neighbour read proven on the pulverizer and the combi stop proven
on this machine; the composition question — whether the scan-stop
still truncates the extended queue at a combi neighbour, and how
the extender budget spends across three slots at quality 2 — is
the gate's first item. The in-game assertion that would prove it:
an assembler with an extender in slot0 and a plain Speed Addon
setblock on the extender's upper neighbour (a cell no base slot
names) — the scan gathers speed through the extender at LX case
B's 32 ticks / 7,392 FE against the extender-alone plain 48 / 6,144,
with `SELFTEST_EXTENDER_ASSEMBLER=1` failing EXIT:1. Gate first:
the assembler's quality source for the budget (multiblock core
average vs the pulverizer override), the extended-queue gather
surfaces on this machine, and whether a combi reached through an
extender still stops the whole scan. Absent a part →
`blocked(<symbol>)` per part; the redstone gate on the remaining
multi-slot machines (deviation 1), the hunter-mode cycle
(`blocked(no-hunter-mode-cycle)`), the age-less crop query
(`blocked(no-bonemeal-validity-query)`), the splicer GUI button
(slice 23 deviation 1) and the bio/fuel generator fallback stand
unchanged.

## Slice 30 — extender traversal on the assembler (0.2.38, SDK 7ec3f5b)

**The family:** slice 27 deviation 1 as narrowed for the assembler by
slices 28–29 — an extender in a base slot offering its neighbours to
the stopped scan, surface first on the machine whose gate and tally
already read that scan. Pin
`7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape. Version
0.2.37 → **0.2.38**. No new content blocks; `carry_content.py --check`
→ 543 files, 0 differ. Gate evidence:
`ports/_shared/evidence/oritech/assemblerextender-gate.log` (verdict
LANDABLE on the assembler, no `blocked(<symbol>)`).

### Constants derivation (re-derived at the gate, not copied)

Rig: the LX assembler (36,100,20) assembled with 3 × machine_core_2,
quality 2 by the multiblock average (`MultiblockMachineController`
`:175-176,232`), so budget (int)2 = 2, iterations 3.
- MA1 through-extender: extender slot0, Speed Addon setblock on its
  upper neighbour (36,101,19) → scan [extender, speed], the same
  additive tally LX case B gathered from a fitted slot (speed 2/3,
  efficiency 1.2): `processing_ticks(48, 2/3f)` = 32,
  `ceil(128 × 1.2 / (2/3))` = 231 FE/tick → **7,392 FE**.
- MA2 extender-alone: [extender] neutral → **48 ticks / 6,144 FE**
  (AP's plain figures).
- MA3 redstone over the extended scan: powered Control Unit on the
  extender's upper neighbour is in the result (`writeAddons`), so it
  gates (10,000 FE held); released → plain 48 / 6,144.

### Upstream semantics (clone v1.2.13 `4069b6d`, gate log cited)

| Fact | Upstream file | This port |
|---|---|---|
| assembler extends MultiblockMachineEntity; slots (0,0,-1), (0,0,2), (1,0,0) | `AssemblerBlockEntity.java:22,92-98` | `addon_slots(assembler_block)` |
| core quality = average core tier; budget `(int) quality` | `MultiblockMachineController.java:175-176,232`; `MachineAddonController.java:112,170-185` | saved `assembly.quality` over `extended_scan_entries` |
| extender queues six neighbours next iteration; combi clears queue and stops, over the extended queue too | `MachineAddonController.java:190-195,197-201,344-351` | shared `extended_scan` BFS (`assembler_scan` at the three bases) |
| `writeAddons` sets the controller for the whole result | `MachineAddonController.java:273-288` | gate membership = extended entries (slice 29 rule, extended source) |

### What was added

- `src/runtime.rs`: `assembler_scan` (the shared scan at the
  assembler's bases) + derivation tests (through-extender 32/7,392
  vs extender-alone 48/6,144 figures; combi reached through an
  extender stops the scan and excludes the queued control).
- `src/support.rs`: `assembler_entries` + `assembler_gathered`
  (sole combi in the extended result whole, otherwise the stopped
  extended scan gathers — the pulverizer's rule over three bases at
  the assembly quality), wired into `addon_tick`'s ASSEMBLER branch;
  `redstone_gate_scanned` now reads the extended entries (with no
  extender fitted they are slice 29's base-slot stopped scan, so
  LZ3/LZ4 behaviour is preserved by construction); the assembler
  readout follows the extended entries.
- `tools/e2e.sh`: phases **MA1** (extender slot0 + Speed upper
  neighbour → exactly 32 ticks / 7,392 FE, readout
  `speed+extender`), **MA2** (extender alone → exactly 48 / 6,144)
  and **MA3** (powered Control Unit on the extender's neighbour →
  held at recipe none / exactly 10,000 FE for 60 ticks, readout
  `redstone+extender`; released → 48 / 6,144).

### Deviations (slice 30)

1. **Slice 27 deviation 1 stands for every other machine.**
   Traversal is now on the pulverizer (slice 27) and the assembler
   (this slice); centrifuge, foundry, furnace, chiller, lava
   generator and the laser arm keep base-slot scans, and the
   remaining multi-slot gates keep the fitted-slot read (slice 29
   deviation 1 stands there).
2. **Unassembled assembler scans at quality 0** (budget 0, extender
   refused whole — upstream's `(int) quality` rule over its zero
   field); only the readout could differ from the previous
   base-slot scan while unassembled, and only with an extender
   fitted. No leg fits that shape; recorded, not attempted.
3. Standing: `ADDON_USED`-by-another skip unmodelled (slice 27
   deviation 3), pull-vs-push stale controller (slice 28 deviation
   3), `layeredExtenders=true` unmodelled, comparator modes
   `blocked(no-addon-mode-control)`.

### TDD

| Step | Result | Log |
|---|---|---|
| gate (LANDABLE, assembler; constants re-derived) | cited in gate log | `assemblerextender-gate.log` |
| red: 2 new `assembler_scan` derivation tests (`todo!()` stub) | **270 passed; 2 failed** | `assemblerextender-test-red.log` |
| green | **272 passed**, 0 failed | `assemblerextender-test-green.log`, `assemblerextender-test-green2.log` (after fmt) |
| fmt + clippy (`-D warnings`) | exit 0 (one import rewrap applied locally from the diff) | `assemblerextender-lint.log`, `assemblerextender-lint2.log` |
| carry `--check` | 543 files, 0 differ | `assemblerextender-carry-check.log` |
| package ×2 (0.2.37 → 0.2.38) | byte-identical **512,779 B**, sha256 `73b000d2…`, 553 entries | `assemblerextender-package1.log`, `assemblerextender-package2.log` |
| check + fits | **forwarded** pair exit 0, `7ec3f5b made for` (full pin), `PAIR_EXIT:0` | `assemblerextender-check-forwarded.log` |
| verify-sdk-package | exit 0, 553 entries, tree matches | `assemblerextender-verify.log` |
| launcher forwarded attempt | EXIT:7 logged (remote has no 7ec3f5b install) | `assemblerextender-launcher-forwarded.log` |
| launcher build (0.2.38, override) | `native-7ec3f5b-f4eab0e68bbf`, oritech 0.2.38 | `assemblerextender-launcher-build.log` |
| e2e default (forwarded attempt kept local by runner guards, exported 7ec3f5b game; no duplicate scoped-local rerun) | **PASS + EXIT:0** (whole scenario incl. MA1/MA2/MA3; LZ3/LZ4, LY, LX and LW/LT/LU/LS/LR green in the same run) | `e2e-assemblerextender-default.log` (attempt record `assemblerextender-e2e-forwarded.log`) |
| e2e `SELFTEST_REDSTONE_ASSEMBLER=1` | **FAIL + EXIT:1** — `ENERGY is '10000', expected '9872'` at LZ4 (the gated assembler held its prime; the selftest expects one 128 FE tick spent). The forwarded attempt was kept local by runner guards and completed the leg there; canonical log copied, no duplicate rerun | `e2e-assemblerextender-selftest.log` (attempt record `assemblerextender-selftest-forwarded.log`) |

### In-game verdicts (0.2.38 code, `e2e-assemblerextender-default.log`)

```
== MA1: an extender in the assembler slot offers its upper neighbour ==
  through the extender: the Speed Addon on the slot0 extender's upper neighbour was scanned (readout addons speed+extender), two motors in exactly 32 ticks at 231 FE for exactly 7392 FE, every input consumed
== MA2: the extender alone gathers neutral on the assembler ==
  extender alone: exactly 48 ticks at 128 FE for exactly 6144 FE (AP's plain figures -- the extender's own settings are neutral)
== MA3: a powered Control Unit on the extender's neighbour gates the assembler ==
  through the extender, powered: progress 0 recipe none after 60 ticks, buffer still 10000 FE, in0 oritech:nickel_ingot x1, addons redstone+extender, redstone disabled
  signal removed: the same grid finished in exactly 48 ticks for exactly 6144 FE, buffer 3856 (extender and control neutral as fitted)
PASS: … EXIT:0
```

The extender, Speed/Control addons and redstone blocks are
setblock-placed (AB/LX/AK precedent), the motor grid enters by
harness slot writes and the FE by the `/oritech energy` prime,
with progress/recipe/buffer parsed at both ends. No screenshot:
the run is `--offscreen` headless parsed assertions, as every
slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| extender traversal, assembler (through-extender gather) | tested | MA1: extender slot0 + Speed upper neighbour → exactly 32 ticks / 7,392 FE, readout `speed+extender` |
| extender-alone control (assembler) | tested | MA2: exactly 48 ticks / 6,144 FE (AP figures) |
| redstone gate over the extended scan (assembler) | tested | MA3: powered Control Unit on the extender's neighbour held recipe none / exactly 10,000 FE 60 ticks; released → 48 / 6,144 |
| combi stop over the extended queue (pure rule) | tested (unit) | `a_combi_reached_through_an_extender_stops_the_assembler_scan` + `an_extender_in_the_assembler_slot_offers_its_upper_neighbour` (figures derivation) |
| extender traversal on remaining machines | not ported | deviation 1 (slice 27 dev 1 stands there) |
| redstone gate on remaining multi-slot machines | not ported | slice 29 deviation 1 (stands) |
| splicer GUI button | not ported | slice 23 deviation 1 (stands) |
| laser arm addons/redstone (19), hunter/budding (20), special addons (21), combi (22), splicer (23), sole-combi base (24), combi loot (25), scan-stop (26), extender traversal pulverizer (27), redstone-over-scanned pulverizer (28), redstone-over-stopped assembler (29) | tested (unchanged) | LA–LQ + LR + LS + LT + LU + LW + LX + LY + LZ + LZ2 + LZ3 + LZ4 green in the same run |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.38)

> An Extender in the assembler base slot now offers its neighbours
> to the scan at the assembly core quality: a Speed Addon on the
> extender upper neighbour gathers through it — two motors in
> exactly 32 ticks for exactly 7,392 FE — against the
> extender-alone plain 48 ticks and 6,144 FE, and a powered Control
> Unit offered through the extender gates the assembler until its
> signal goes. Package 512,779 B, sha256
> `73b000d2ec9dfe51abba23bae6c838144aca026058e22d1b82a29e26f9e2e098`.

## Next slice

**Extender traversal on the centrifuge and foundry — the remaining
two-slot machines, surface first on the centrifuge.** Gap line:
slice 30 deviation 1 (traversal now on pulverizer + assembler only;
the centrifuge's two base slots and fluid switch read the same
scan, so traversal there composes with slice 29's stopped-scan
fluid rule). It fits the tier because it is slice 27's
`extended_scan` over two bases at each machine's assembly quality
(core average for the foundry, single core above for the centrifuge),
with queue composition proven on two machine shapes already. The
in-game assertion that would prove it: a centrifuge with an extender
in slot0 and a Fluid Addon... or Speed Addon on its upper neighbour
— figures re-derived at that gate (plain clay/carbon costs against
through-extender costs), with `SELFTEST_EXTENDER_CENTRIFUGE=1`
failing EXIT:1. Gate first: each machine's quality-for-budget
source, the fluid-switch composition over the extended queue, and
the neighbour cells no base slot names. Absent a part →
`blocked(<symbol>)` per part; traversal/gate on the remaining
machines (deviation 1), the hunter-mode cycle
(`blocked(no-hunter-mode-cycle)`), the age-less crop query
(`blocked(no-bonemeal-validity-query)`), the splicer GUI button
(slice 23 deviation 1) and the bio/fuel generator fallback stand
unchanged.

## Slice 31 — extender traversal on the centrifuge and foundry (0.2.39, SDK 7ec3f5b)

**The family:** slice 30 deviation 1 — the remaining two-slot
machines, surface first on the centrifuge, foundry in the same
slice because the gate proves the identical composition. Pin
`7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape. Version
0.2.38 → **0.2.39**. No new content blocks; `carry_content.py --check`
→ 543 files, 0 differ. Gate evidence:
`ports/_shared/evidence/oritech/centrifugeextender-gate.log`
(verdict LANDABLE on both machines, no `blocked(<symbol>)`).

### Constants derivation (re-derived per machine at the gate)

- Centrifuge carbon (50 ticks, 64 FE/tick): through-extender Speed
  (slot0 extender, upper neighbour) gathers speed 2/3, eff 1.2 →
  `processing_ticks(50, 2/3f)` = 34, `ceil(64 × 1.2 / (2/3))` = 116
  FE/tick → **3,944 FE**; extender-alone neutral → **50 / 3,200**.
  Fluid through the extender switches the clay table
  (`getAdditionalStatFromAddon` per result entry,
  `CentrifugeBlockEntity.java:160-164`): 100 ticks × 64 = **6,400 FE**,
  tank 250 mB → 0, clay ×1; extender-alone control makes no clay (CE).
- Foundry steel (26 ticks, 128 FE/tick): through-extender →
  `processing_ticks(26, 2/3f)` = 18 × 231 = **4,158 FE**;
  extender-alone → **26 / 3,328** (FD).

### Upstream semantics (clone v1.2.13 `4069b6d`, gate log cited)

| Fact | Upstream file | This port |
|---|---|---|
| centrifuge extends MultiblockMachineEntity; slots (0,0,-1), (0,0,1); quality = core average (one core) | `CentrifugeBlockEntity.java:40,254-259`; `MultiblockMachineController.java:175-176` | `centrifuge_scan` at saved assembly quality |
| fluid switch per result entry (Fluid Addon block or fluid combi) | `CentrifugeBlockEntity.java:160-164`; `MachineAddonController.java:217-265` | `centrifuge_fluid_switch` over the extended ids |
| foundry extends MultiblockMachineEntity; slots (0,0,-1), (0,0,2); no addon-stat override — generic composition | `FoundryBlockEntity.java:18,72-77` | `foundry_scan` at saved assembly quality |
| shared scan: budget, neighbour queue, combi stop | `MachineAddonController.java:108-212,344-351` | shared `extended_scan` BFS |

### What was added

- `src/runtime.rs`: `centrifuge_scan`, `foundry_scan` (the shared BFS
  at each machine's bases) + derivation tests (centrifuge 34/3,944
  vs 50/3,200; fluid-through-extender switch + combi-queued
  exclusion; foundry 18/4,158 vs 26/3,328).
- `src/support.rs`: `centrifuge_entries`/`centrifuge_gathered` and
  `foundry_entries`/`foundry_gathered` (assembler pattern, saved
  assembly quality); `addon_tick` CENTRIFUGE/FOUNDRY branches; the
  centrifuge fluid switch reads the extended entry ids; both
  readouts name the extended entries (redstone fields keep following
  the fitted-slot gates these machines still use).
- `tools/e2e.sh`: phases **NB1** (centrifuge Speed through extender
  → 34/3,944), **NB2** (centrifuge extender-alone → 50/3,200),
  **NB3** (Fluid Addon through extender → clay, 100/6,400, tank
  emptied), **NB4** (extender-alone fluid control → no clay, prime
  held), **NB5** (foundry Speed through extender → 18/4,158),
  **NB6** (foundry extender-alone → 26/3,328). Harness fix from the
  first default attempt (`centrifugeextender-e2e-forwarded.log`): the
  LS assembly loop re-lays its stance floor with a checked setblock
  before teleporting — six null interacts there traced to the same
  silent arena-fill miss as slice 30's designator fix (assertions
  unchanged). Further attempt fixes: NB2/NB3/NB6 slot cleanups clear
  a different slot first (slot_put polls for a reply line different
  from the last; consecutive identical empty-slot replies hang it),
  NB4 primes its tank in two steps (100 + 150 mB; same flaw in
  fluid_put), and NB1/NB5 rebuild+assemble their machines in-leg
  (LU/FE cleared theirs at cleanup).

### Deviations (slice 31)

1. **Slice 27 deviation 1 stands for the remaining machines**
   (furnace, chiller, lava generator, laser arm: base-slot scans).
   Traversal is now on pulverizer, assembler, centrifuge, foundry.
2. **A fluid combi reached through an extender is not read** by
   `fitted_combi_tally` (base slots only), so its fluid tally does
   not switch the centrifuge here; upstream reads the entry entity.
   The Fluid Addon block through an extender (NB3) is exact.
3. **Redstone gates on centrifuge/foundry stay fitted-slot**
   (slice 29 deviation 1 stands there): an extender-offered Control
   Unit does not gate either machine in this slice.
4. Standing: `ADDON_USED` skip (slice 27 dev 3), pull-vs-push stale
   controller (slice 28 dev 3), `layeredExtenders` unmodelled,
   comparator modes `blocked(no-addon-mode-control)`.

### TDD

| Step | Result | Log |
|---|---|---|
| gate (LANDABLE both machines; constants re-derived) | cited in gate log | `centrifugeextender-gate.log` |
| red: 3 new derivation tests (`todo!()` stubs) | **272 passed; 3 failed** | `centrifugeextender-test-red.log` |
| green | **275 passed**, 0 failed | `centrifugeextender-test-green.log`, `centrifugeextender-test-green2.log` (after fmt) |
| fmt + clippy (`-D warnings`) | exit 0 (one import rewrap applied locally from the diff) | `centrifugeextender-lint.log`, `centrifugeextender-lint2.log` |
| carry `--check` | 543 files, 0 differ | `centrifugeextender-carry-check.log` |
| package ×2 (0.2.38 → 0.2.39) | byte-identical **513,973 B**, sha256 `1e5420ca…`, 553 entries | `centrifugeextender-package1.log`, `centrifugeextender-package2.log` |
| check + fits | **forwarded** pair exit 0, `7ec3f5b made for` (full pin), `PAIR_EXIT:0` | `centrifugeextender-check-forwarded.log` |
| verify-sdk-package | exit 0, 553 entries, tree matches | `centrifugeextender-verify.log` |
| launcher forwarded attempt | EXIT:7 logged (remote has no 7ec3f5b install) | `centrifugeextender-launcher-forwarded.log` |
| launcher build (0.2.39, **released 0.2.110 primary** — no override needed) | `native-7ec3f5b-16dc27a2c217`, oritech 0.2.39 | `centrifugeextender-launcher-build.log` |
| e2e default (forwarded attempt kept local by runner guards, released-launcher-built 7ec3f5b game) | **PASS + EXIT:0** on attempt 6 (attempts 1 LS stance-floor, 3 slot_put identical-reply, 4 fluid_put identical-reply, 5 missing foundry rebuild — harness fixes in the tools bullet; NB1/NB2 already exact in attempt 3, NB3/NB4 in attempt 5) | `e2e-centrifugeextender-default.log` (attempt records `centrifugeextender-e2e-forwarded{,3,4,5,6}.log`) |
| e2e `SELFTEST_REDSTONE_ASSEMBLER=1` | **FAIL + EXIT:1** — `ENERGY is '10000', expected '9872'` at LZ4 (the gated assembler held its prime; the selftest expects one 128 FE tick spent). Forwarded attempt kept local by runner guards and completed the leg there; canonical log copied, no duplicate rerun | `e2e-centrifugeextender-selftest.log` (attempt record `centrifugeextender-selftest-forwarded.log`) |

### In-game verdicts (0.2.39 code, `e2e-centrifugeextender-default.log`)

```
== NB1: an extender in the centrifuge slot offers its upper neighbour ==
  through the extender: coal dust became one carbon fibre strand in exactly 34 ticks at 116 FE for exactly 3944 FE (readout addons speed+extender), input emptied
== NB2: the extender alone gathers neutral on the centrifuge ==
  extender alone: exactly 50 ticks at 64 FE for exactly 3200 FE (CB's plain figures)
== NB3: a Fluid Addon through the extender switches the centrifuge to clay ==
  fluid through the extender: 250 mB of water and one dirt became exactly one clay in exactly 100 ticks for exactly 6400 FE, tank emptied (readout addons fluid+extender)
== NB4: the extender alone cannot switch the centrifuge to clay ==
  extender alone, fluid offered nowhere: the same tank and dirt made no clay and spent nothing (CE's differential through the extender)
== NB5: an extender in the foundry slot offers its upper neighbour ==
  through the extender: one coal dust and one iron became exactly one steel ingot in exactly 18 ticks at 231 FE for exactly 4158 FE (readout addons speed+extender), every input consumed
== NB6: the extender alone gathers neutral on the foundry ==
  extender alone: exactly 26 ticks at 128 FE for exactly 3328 FE (FD's plain figures)
PASS: … EXIT:0
```

The centrifuge is rebuilt+assembled in-leg (LU cleared its own);
extenders/addons are setblock-placed, inputs by click (centrifuge,
south stance) or harness slot writes (foundry, whose slot0 extender
occludes the feed stance), FE by the `/oritech energy` prime and
tank by `/oritech fluid` — all parsed at both ends. No screenshot:
the run is `--offscreen` headless parsed assertions, as every
slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| extender traversal, centrifuge (Speed through extender) | tested | NB1: exactly 34 ticks / 3,944 FE, readout `speed+extender` |
| extender-alone control (centrifuge) | tested | NB2: exactly 50 ticks / 3,200 FE (CB figures) |
| fluid switch through an extender (centrifuge) | tested | NB3: clay ×1, tank 250 → 0 mB, exactly 100 ticks / 6,400 FE; NB4 control: no clay, prime held |
| extender traversal, foundry (Speed through extender) | tested | NB5: exactly 18 ticks / 4,158 FE, readout `speed+extender` |
| extender-alone control (foundry) | tested | NB6: exactly 26 ticks / 3,328 FE (FD figures) |
| traversal derivation rules (pure) | tested (unit) | `an_extender_in_the_centrifuge_slot_offers_its_upper_neighbour`, `a_fluid_addon_offered_through_an_extender_switches_the_centrifuge`, `an_extender_in_the_foundry_slot_offers_its_upper_neighbour` |
| fluid combi tally through an extender | not ported | deviation 2 |
| extender traversal on remaining machines | not ported | deviation 1 |
| redstone gate on centrifuge/foundry (extended) | not ported | deviation 3 (fitted gate stands) |
| splicer GUI button | not ported | slice 23 deviation 1 (stands) |
| laser arm addons/redstone (19), hunter/budding (20), special addons (21), combi (22), splicer (23), sole-combi base (24), combi loot (25), scan-stop (26), extender pulverizer (27), redstone-over-scanned pulverizer (28), redstone-over-stopped assembler (29), extender assembler (30) | tested (unchanged) | LA–LQ + LR + LS + LT + LU + LW + LX + LY + LZ + LZ2 + LZ3 + LZ4 + MA1 + MA2 + MA3 green in the same run |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.39)

> An Extender in the centrifuge or foundry base slot now offers its
> neighbours to the scan: on the centrifuge a Speed Addon on the
> extender upper neighbour gathers through it (one carbon fibre in
> exactly 34 ticks for exactly 3,944 FE against the extender-alone
> 50 ticks and 3,200 FE), a Fluid Addon offered through the extender
> switches the clay recipe (exactly 100 ticks for exactly 6,400 FE,
> the tank drained) while the extender alone makes no clay, and on
> the foundry steel runs through its extender in exactly 18 ticks
> for exactly 4,158 FE against the plain 26 ticks and 3,328 FE.
> Package 513,973 B, sha256
> `1e5420ca4ad53685aa70a1a4d09c024bb29cfcb249baf5656bb1745c52729587`.

## Next slice

**Extender traversal on the furnace and chiller — the remaining
one-slot machines, surface first on the furnace.** Gap line:
slice 31 deviation 1 (traversal now on pulverizer, assembler,
centrifuge, foundry; furnace/chiller/lava/laser arm keep base-slot
scans). It fits the tier because it is slice 27's `extended_scan`
at each machine's own quality (the furnace's single core above,
the chiller's single core north), with the fluid-switch
composition for the chiller's tank recipes proven on the
centrifuge this slice. The in-game assertion that would prove
it: a powered furnace with an extender in its slot and a Speed
Addon on the extender upper neighbour — figures re-derived at
that gate (plain 100 ticks / 3,200 FE against through-extender
ticks/FE) — with `SELFTEST_EXTENDER_FURNACE=1` failing EXIT:1.
Gate first: each machine's quality-for-budget source (single-core
average vs any override), the neighbour cells no base slot names,
and whether the chiller's fluid recipes compose over the extended
queue. Absent a part → `blocked(<symbol>)` per part; traversal/
gate on the remaining machines (deviations 1/3), the hunter-mode
cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop query
(`blocked(no-bonemeal-validity-query)`), the splicer GUI button
(slice 23 deviation 1) and the bio/fuel generator fallback stand
unchanged.

## Slice 32 — extender traversal on the furnace and chiller (0.2.40, SDK 7ec3f5b)

**The family:** slice 31 deviation 1's remainder — the two
remaining one-slot machines, surface first on the furnace, chiller
in the same slice because the gate proves the identical generic
composition. Pin `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins
`e59da909…`, class `content`, tier `deep`, delivered in the
**machines** shape. Version 0.2.39 → **0.2.40**. No new content
blocks; `carry_content.py --check` → 543 files, 0 differ. Gate
evidence: `ports/_shared/evidence/oritech/furnaceextender-gate.log`
(verdict LANDABLE on both machines, no `blocked(<symbol>)`).

### Constants derivation (re-derived per machine at the gate)

- Furnace (iron ore, 200 ticks at furnace speed 0.5, 32 FE/tick,
  divisor 2): through-extender Speed on the east floor neighbour
  (9,99,0) of the below-slot extender (8,99,0) gathers AH's tally →
  `processing_ticks(200, 1/3)` = 67, cost 58 → **3,886 FE**;
  extender-alone → **100 ticks / 3,200 FE** (J).
- Chiller (ice, 200 ticks, 32 FE/tick): through-extender Speed on
  the slot's upper neighbour (12,101,-2) → `processing_ticks(200,
  2/3)` = 134 × 58 = **7,772 FE** (AI's tally by traversal);
  extender-alone → **200 / 6,400** (S), tank 1000 mB → 0 either way.

### Upstream semantics (clone v1.2.13 `4069b6d`, gate log cited)

| Fact | Upstream file | This port |
|---|---|---|
| furnace extends MultiblockMachineEntity; core (0,1,0), slot (0,-1,0) below | `PoweredFurnaceBlockEntity.java:26,190-198` | `furnace_scan` at saved quality over [[8,99,0]] |
| chiller extends MultiblockMachineEntity + FluidApi.BlockProvider; core (0,0,-1), slot (0,0,-2); no addon-stat override (no fluid switch exists) | `CoolerBlockEntity.java:37,203-214` | `chiller_scan` at saved quality; tank plumbing unchanged |
| quality = single-core average (tier), budget `(int) quality` | `MultiblockMachineController.java:175-176,232`; `MachineAddonController.java:112,170-185` | `assembly.quality` from saved state |
| neighbour queue + combi stop over the extended queue | `MachineAddonController.java:190-201,344-351` | shared `extended_scan` BFS |

### What was added

- `src/runtime.rs`: `furnace_scan`, `chiller_scan` (the shared BFS
  at each machine's one base) + derivation tests (furnace 67/3,886
  vs 100/3,200; chiller 134/7,772 vs 200/6,400).
- `src/support.rs`: `furnace_entries`/`furnace_gathered` and
  `chiller_entries`/`chiller_gathered` (assembler pattern at saved
  single-core quality); `addon_tick` FURNACE/COOLER branches; both
  readouts name the extended entries (redstone fields keep following
  the fitted-slot gates these machines still use).
- `tools/e2e.sh`: phases **OC1** (furnace Speed on the extender's
  east floor neighbour → exactly 67 ticks / 3,886 FE), **OC2**
  (furnace extender-alone → exactly 100 / 3,200), **OC3** (chiller
  Speed on the extender's upper neighbour → exactly 134 / 7,772,
  tank emptied), **OC4** (chiller extender-alone → exactly
  200 / 6,400; tank primed in two steps, 400 + 600 mB, against the
  identical-reply poll flaw from slices 30–31).

### Deviations (slice 32)

1. **Slice 27 deviation 1 stands for the lava generator and the
   laser arm only** (traversal now on pulverizer, assembler,
   centrifuge, foundry, furnace, chiller).
2. **Redstone gates on furnace/chiller stay fitted-slot**
   (slice 29 deviation 1 stands there): an extender-offered Control
   Unit does not gate either machine in this slice.
3. Standing: `ADDON_USED` skip (slice 27 dev 3), pull-vs-push stale
   controller (slice 28 dev 3), `layeredExtenders` unmodelled,
   comparator modes `blocked(no-addon-mode-control)`, fluid combi
   tally through an extender unread (slice 31 deviation 2).

### TDD

| Step | Result | Log |
|---|---|---|
| gate (LANDABLE both machines; constants re-derived) | cited in gate log | `furnaceextender-gate.log` |
| red: 2 new derivation tests (`todo!()` stubs) | **275 passed; 2 failed** | `furnaceextender-test-red.log` |
| green | **277 passed**, 0 failed | `furnaceextender-test-green.log`, `furnaceextender-test-green2.log` (after fmt) |
| fmt + clippy (`-D warnings`) | exit 0 (one import rewrap applied locally from the diff) | `furnaceextender-lint.log`, `furnaceextender-lint2.log` |
| carry `--check` | 543 files, 0 differ | `furnaceextender-carry-check.log` |
| package ×2 (0.2.39 → 0.2.40) | byte-identical **514,929 B**, sha256 `8e4cdf85…`, 553 entries | `furnaceextender-package1.log`, `furnaceextender-package2.log` |
| check + fits | **forwarded** pair exit 0, `7ec3f5b made for` (full pin), `PAIR_EXIT:0` | `furnaceextender-check-forwarded.log` |
| verify-sdk-package | exit 0, 553 entries, tree matches | `furnaceextender-verify.log` |
| launcher forwarded attempt | EXIT:7 logged (remote has no 7ec3f5b install) | `furnaceextender-launcher-forwarded.log` |
| launcher build (0.2.40, **released 0.2.110 primary**) | `native-7ec3f5b-868f4a2da5c6`, oritech 0.2.40 | `furnaceextender-launcher-build.log` |
| e2e default (forwarded attempt kept local by runner guards, released-launcher-built 7ec3f5b game) | **PASS + EXIT:0** first attempt (whole scenario incl. OC1–OC4; NB1–NB6, MA, LZ and LY/LX/LW/LT/LU/LS/LR green in the same run) | `e2e-furnaceextender-default.log` (attempt record `furnaceextender-e2e-forwarded.log`) |
| e2e `SELFTEST_REDSTONE_ASSEMBLER=1` | **FAIL + EXIT:1** — `ENERGY is '10000', expected '9872'` at LZ4 (the gated assembler held its prime; the selftest expects one 128 FE tick spent). Forwarded attempt kept local by runner guards and completed the leg there; canonical log copied, no duplicate rerun | `e2e-furnaceextender-selftest.log` (attempt record `furnaceextender-selftest-forwarded.log`) |

### In-game verdicts (0.2.40 code, `e2e-furnaceextender-default.log`)

```
== OC1: an extender below the furnace offers its east neighbour ==
  through the extender: iron ore became an iron ingot in exactly 67 ticks at 58 FE for exactly 3886 FE (readout addons speed+extender), AH's figures reached by traversal
== OC2: the extender alone gathers neutral on the furnace ==
  extender alone: exactly 100 ticks at 32 FE for exactly 3200 FE (J's plain figures)
== OC3: an extender in the chiller slot offers its upper neighbour ==
  through the extender: 1000 mB of water became exactly 3 ice in exactly 134 ticks at 58 FE for exactly 7772 FE, tank emptied (readout addons speed+extender), AI's figures reached by traversal
== OC4: the extender alone gathers neutral on the chiller ==
  extender alone: exactly 200 ticks at 32 FE for exactly 6400 FE, tank emptied (S's plain figures)
PASS: … EXIT:0
```

Extenders/addons are setblock-placed (AH/AI precedents — the
furnace slot is the floor cell below the controller), inputs by
click (furnace) or tank prime (chiller), FE by the
`/oritech energy` prime — all parsed at both ends. No screenshot:
the run is `--offscreen` headless parsed assertions, as every
slice here.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| extender traversal, furnace (Speed through extender) | tested | OC1: exactly 67 ticks / 3,886 FE, readout `speed+extender` |
| extender-alone control (furnace) | tested | OC2: exactly 100 ticks / 3,200 FE (J figures) |
| extender traversal, chiller (Speed through extender) | tested | OC3: exactly 134 ticks / 7,772 FE, tank 1000 → 0 mB, readout `speed+extender` |
| extender-alone control (chiller) | tested | OC4: exactly 200 ticks / 6,400 FE, tank emptied (S figures) |
| traversal derivation rules (pure) | tested (unit) | `an_extender_in_the_furnace_slot_offers_its_east_neighbour`, `an_extender_in_the_chiller_slot_offers_its_upper_neighbour` |
| extender traversal on lava generator / laser arm | not ported | deviation 1 |
| redstone gate over extended scans (furnace/chiller/centrifuge/foundry) | not ported | deviation 2 (fitted gates stand) |
| splicer GUI button | not ported | slice 23 deviation 1 (stands) |
| laser arm addons/redstone (19), hunter/budding (20), special addons (21), combi (22), splicer (23), sole-combi base (24), combi loot (25), scan-stop (26), extender pulverizer (27), redstone-over-scanned pulverizer (28), redstone-over-stopped assembler (29), extender assembler (30), extender centrifuge+foundry (31) | tested (unchanged) | LA–LQ + LR + LS + LT + LU + LW + LX + LY + LZ + LZ2 + LZ3 + LZ4 + MA1-3 + NB1-6 green in the same run |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.40)

> An Extender below the furnace offers its east neighbour to the
> scan: a Speed Addon there smelts through it — one iron ingot in
> exactly 67 ticks for exactly 3,886 FE against the extender-alone
> plain 100 ticks and 3,200 FE — and the chiller freezes through
> its slot extender for exactly 134 ticks and 7,772 FE against the
> plain 200 ticks and 6,400 FE, tank emptied either way. Package
> 514,929 B, sha256
> `8e4cdf852dc69a138832f5679e48d57449a9c8d844732e6f24b86876b6d04c35`.

## Next slice

**Extender traversal on the lava generator and the laser arm —
the last two base-slot scans, laser arm last.** Gap line: slice
32 deviation 1 (traversal now on every machine but these two; the
lava generator's two slots and ten-target push read the same
scan, the laser arm's one slot feeds its counters). It fits the
tier because it is slice 27's `extended_scan` at each machine's
assembly quality (lava: three-core average over its slots;
laser arm: single core, counters then read the extended result).
The in-game assertion that would prove it: a lava generator with
an extender in slot0 and a Speed Addon on its upper neighbour —
figures re-derived at that gate (plain 120-tick burn against
through-extender ticks/FE) — with `SELFTEST_EXTENDER_LAVA=1`
failing EXIT:1; the laser arm's hunter/silk/yield counters over
the extended scan are the second gate item, and may close as
`blocked(<symbol>)` if its counter gather has no extended surface.
Absent a part → `blocked(<symbol>)` per part; the redstone gates
on the remaining machines (deviation 2), the hunter-mode cycle
(`blocked(no-hunter-mode-cycle)`), the age-less crop query
(`blocked(no-bonemeal-validity-query)`), the splicer GUI button
(slice 23 deviation 1) and the bio/fuel generator fallback stand
unchanged.

## Slice 33 — extender traversal on the lava generator and laser arm (0.2.41, SDK 7ec3f5b)

**The family:** slice 32 deviation 1's remainder — the last two
base-slot scans, laser arm last. Both machines land in this slice:
the gate finds the laser counters reachable over the extended scan
(no `blocked(<symbol>)` for either machine). Pin
`7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da909…`, class
`content`, tier `deep`, delivered in the **machines** shape. Version
0.2.40 → **0.2.41**. No new content blocks; `carry_content.py --check`
→ 543 files, 0 differ. Gate evidence:
`ports/_shared/evidence/oritech/lavalaser-gate.log` (per-machine
verdicts LANDABLE both, constants re-derived).

### Constants derivation (re-derived per machine at the gate)

- Lava generator (100 mB lava, recipe time 120): through-extender
  Speed on the slot0 extender's east neighbour (22,100,8) gathers
  AJ's tally → `generator_burn_ticks(120, 2/3, 1.2)` = 66,
  `generator_output(64, 2/3, 1.2)` = 115 → **7,590 FE**; alone
  neutral → **120 × 64 = 7,680 FE** (Y). Tank 100 → 0 mB at load.
- Laser arm (stone, hardness 1.5): through-extender Speed on the
  slot extender's north neighbour (45,100,19) gathers LI's tally →
  firing `laser_firing_energy` = 192 FE, stone needs
  `laser_block_break_energy(1.5, 1.2)` = 1504 progress; prime is
  computed from the parsed carried progress
  (`ceil((1504-p)/192) × 192` — 8 firings / 1,536 FE for every carry
  the rig can hold). Alone: 128 FE a firing, need 1254, prime
  likewise computed (LF figures at p=0: 10 firings / 1,280 FE).
  Spend-to-zero + stone mined + slot0 +1 is the exact assertion.

### Upstream semantics (clone v1.2.13 `4069b6d`, gate log cited)

| Fact | Upstream file | This port |
|---|---|---|
| lava extends FluidMultiblockGeneratorBlockEntity; slots (1,0,0), (1,1,0); core (0,1,0); no quality/addon-stat override | `LavaGeneratorEntity.java:22,67-80` | `lava_scan` at saved quality |
| laser implements MachineAddonController; counters per result entry, combi replaces all four | `LaserArmBlockEntity.java:82-83,470-502` | `laser_gathered` + entry counts in `fire_lasers` |
| laser slot (-1,0,0); quality = assembly field (core average) | `LaserArmBlockEntity.java:636-638,702-706` | `laser_scan` at saved quality |
| shared scan: budget, neighbour queue, combi stop | `MachineAddonController.java:108-212,344-351` | shared `extended_scan` BFS |

### What was added

- `src/runtime.rs`: `lava_scan`, `laser_scan` (the shared BFS at
  each machine's bases) + derivation tests (lava 66/7,590 vs
  120/7,680; laser LI figures 192/1504 through the extender +
  silk counter over entries).
- `src/support.rs`: `lava_entries`/`lava_gathered` in
  `tick_lava_generator` and the lava readout;
  `laser_entries`/`laser_gathered` in `tick_laser_arm`,
  `fire_lasers` (tally, hunter count, counters, combi tally read at
  the combi ENTRY position via `combi_data_at_pos`) and the laser
  readout (names from entries; redstone field keeps the
  disabled-or-fitted-control rule over the fitted slot, the gate
  itself unchanged). `addon_count`/`hunter_addons` now read entry-id
  slices; `AddonView::of_laser` retired into `of_connected` (same
  field semantics, tests migrated).
- `tools/e2e.sh`: phases **PD1** (lava Speed east of slot0 extender
  → exactly 66 ticks / 7,590 FE, tank emptied), **PD2** (lava
  extender-alone → exactly 120 / 7,680; tank primed 40 + 60 mB
  against the identical-reply poll), **PD3** (laser Speed north of
  slot extender → mined at 192 FE/firing, prime computed from
  parsed carried progress, spent exactly), **PD4** (laser
  extender-alone → mined at plain 128 FE/firing, prime likewise
  computed).

### Deviations (slice 33)

1. **Slice 27 deviation 1 is closed.** Traversal now covers every
   machine with a base-slot scan (pulverizer, assembler, centrifuge,
   foundry, furnace, chiller, lava generator, laser arm); the
   splicer's one-level link (slice 23 deviation 2) still stands on
   its own tick.
2. **Redstone gates stay fitted-slot everywhere they were**
   (slices 28–29 deviations stand for assembler-extended,
   centrifuge, foundry, furnace, chiller, lava and laser): an
   extender-offered Control Unit gates only on the pulverizer
   (slice 28) and assembler base slots (slice 29) — on the laser
   arm the readout field still follows the fitted slot + direct
   signal, never the extended entries.
3. Standing: `ADDON_USED` skip (slice 27 dev 3), pull-vs-push stale
   controller (slice 28 dev 3), `layeredExtenders` unmodelled,
   fluid combi tally through an extender unread (slice 31 dev 2 —
   the laser combi entry tally IS read at its entry position here,
   by the `combi_data_at_pos` route), comparator modes
   `blocked(no-addon-mode-control)`.

### TDD

| Step | Result | Log |
|---|---|---|
| gate (LANDABLE both; laser counters reachable — no blocked part) | cited in gate log | `lavalaser-gate.log` |
| red: 2 new derivation tests (`todo!()` stubs) | **277 passed; 2 failed** | `lavalaser-test-red.log` |
| green | **279 passed**, 0 failed | `lavalaser-test-green.log`, `lavalaser-test-green2.log`, `lavalaser-test-green3.log` (after fmt/lint fixes) |
| fmt + clippy (`-D warnings`) | exit 0 (rewraps applied locally from the diffs; one borrow-deref lint fixed) | `lavalaser-lint.log`, `lavalaser-lint2.log`, `lavalaser-lint3.log` |
| carry `--check` | 543 files, 0 differ | `lavalaser-carry-check.log` |
| package ×2 (0.2.40 → 0.2.41) | byte-identical **515,997 B**, sha256 `ab0c2365…`, 553 entries | `lavalaser-package1.log`, `lavalaser-package2.log` |
| check + fits | **forwarded** pair exit 0, `7ec3f5b made for` (full pin), `PAIR_EXIT:0` | `lavalaser-check-forwarded.log` |
| verify-sdk-package | exit 0, 553 entries, tree matches | `lavalaser-verify.log` |
| launcher forwarded attempt | EXIT:0 (remote nightly now ensured far-side) | `lavalaser-launcher-forwarded.log` |
| launcher build (0.2.41, **released 0.2.110 primary**) | `native-7ec3f5b-92e3cab5f588`, oritech 0.2.41 | `lavalaser-launcher-build.log` |
| e2e default (**hosted**, run 49619231073 on `test/github-actions-oritech`, released launcher 0.2.110; attempts: run1 timeout at LS, run2 PD3 aim look, run3 PD3 aim look, run4 PD4 SLOT0 assert — PD4 aim since removed in favour of the persisted PD3 target, run5–6 PD4 stone look, all kept) | **PASS + EXIT:0** (whole scenario incl. PD1–PD4; NB/MA/LZ/LY/LX/LW/LT/LU/LS/LR green in the same run) | `e2e-lavalaser-default.log` (hosted attempt records `lavalaser-e2e-forwarded{,2,3,4,5,6}.log` are the LOCAL attempts 1–3 + timeouts; hosted logs mirrored from run 49619231073 artifacts) |
| e2e `SELFTEST_REDSTONE_ASSEMBLER=1` | **FAIL + EXIT:1** — `ENERGY is '10000', expected '9872'` at LZ4 in the same hosted run (inverted leg in-workflow) | `e2e-lavalaser-selftest.log` |

### In-game verdicts (0.2.41 code, hosted run 49619231073, `e2e-lavalaser-default.log`)

```
== PD1: an extender in the lava slot offers its east neighbour ==
  through the extender: 100 mB of lava burned in exactly 66 ticks at 115 FE for exactly 7590 FE, tank emptied at load (readout addons speed+extender), AJ's figures reached by traversal
== PD2: the extender alone gathers neutral on the lava generator ==
  extender alone: exactly 120 ticks at 64 FE for exactly 7680 FE (Y's plain figures)
== PD3: an extender in the laser slot offers its north neighbour ==
  through the extender: the north-neighbour Speed Addon fired at 192 FE (8 firings from carried progress 0, prime 1536 FE spent exactly, progress 32 carried), stone mined to cobblestone
== PD4: the extender alone gathers neutral on the laser arm ==
  extender alone: fired at the plain 128 FE (10 firings from carried progress 32, prime 1280 FE spent exactly, progress 58 carried), stone mined to cobblestone
PASS: … EXIT:0
```

Hosted on the released launcher (native-7ec3f5b-92e3cab5f588's
bytes — the same hash the local released build produced — logs
mirrored from the run artifacts). No screenshots: the harness
takes none (parsed assertions only under `--offscreen`), and no
visual claim is made. Build artefacts deleted after recording
(owner ruling): local export cache `~/.cache/horizon-e2e/7ec3f5b/
oritech` (279M), native build `native-7ec3f5b-92e3cab5f588`
(736M), GH scratch clone (6.2M) and downloaded log intermediates
(~2.9M); the remote box was unreachable for its forwarded-attempt
export (recorded in the slice report).

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| extender traversal, lava generator (Speed through extender) | tested | PD1: exactly 66 ticks / 7,590 FE, tank 100 → 0 mB, readout `speed+extender` |
| extender-alone control (lava generator) | tested | PD2: exactly 120 ticks / 7,680 FE (Y figures) |
| extender traversal, laser arm (Speed through extender) | tested | PD3: mined at 192 FE/firing, prime computed from parsed progress and spent exactly, stone → cobblestone, readout `speed+extender` |
| extender-alone control (laser arm) | tested | PD4: mined at plain 128 FE/firing, prime likewise computed and spent exactly |
| laser counters over extended entries (pure rule) | tested (unit) | `an_extender_in_the_laser_slot_offers_its_north_neighbour` (silk counts through the extender) |
| traversal derivation rules (pure) | tested (unit) | above + `an_extender_in_the_lava_slot_offers_its_east_neighbour` |
| extender traversal on remaining machines | — | complete: deviation 1 closed (all base-slot scans extended) |
| redstone gate over extended scans (lava/laser/centrifuge/foundry/furnace/chiller) | not ported | deviation 2 |
| splicer GUI button | not ported | slice 23 deviation 1 (stands) |
| laser arm addons/redstone (19) … extender centrifuge+foundry (31), extender furnace+chiller (32) | tested (unchanged) | LA–LQ + LR + LS + LT + LU + LW + LX + LY + LZ + LZ2 + LZ3 + LZ4 + MA1-3 + NB1-6 + OC1-4 green in the same run |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.41)

> The last two base-slot scans now extend: on the lava generator a
> Speed Addon east of the slot extender burns through it — 100 mB
> of lava in exactly 66 ticks for exactly 7,590 FE against the
> extender-alone plain 120 ticks and 7,680 FE — and on the laser
> arm a Speed Addon north of the slot extender gathers through it,
> firing at 192 FE against the plain 128 FE with the extender
> alone, counters included. Package 515,997 B, sha256
> `ab0c2365018ca2cd71911012fd35533b9748e41760955f1ae8ddac6bc1e5a335`.

## Next slice

**The redstone gate over the extended scan on the remaining
machines — assembler extender-offered and multi-slot fitted gates
first.** Gap lines: slice 33 deviation 2 and slice 29 deviation 1
(the gate reads fitted slots on centrifuge, foundry, furnace,
chiller, lava and laser, and base slots only on the assembler
even with an extender fitted — an extender-offered Control Unit
gates today only on the pulverizer, slice 28). It fits the tier
because it is the same membership rule over the extended entries
these slices now compute everywhere (`gate_connected` over scan
entries, signal read at entry positions), surface first on the
assembler (extender slot0 + powered Control Unit on its upper
neighbour gates; combi-queued behind it does not — LZ3/LZ4's
rig with the control moved one cell). The in-game assertion
that would prove it: assembler extender slot0, powered Control
Unit setblock on the extender's upper neighbour, motor grid
primed 10,000 FE — held at recipe none / progress 0 for 60 ticks
(readout `redstone+extender`), released to the plain gathered
48 / 6,144 — with `SELFTEST_REDSTONE_EXTENDER_ASSEMBLER=1`
failing EXIT:1. Gate first: whether upstream's `writeAddons`
membership (cited slices 28–29) covers extender-offered controls
on every machine shape the same way, and the laser arm's
direct-signal gate composition over entries. Absent a part →
`blocked(<symbol>)` per part; the splicer GUI button (slice 23
deviation 1), the hunter-mode cycle
(`blocked(no-hunter-mode-cycle)`), the age-less crop query
(`blocked(no-bonemeal-validity-query)`) and the bio/fuel generator
fallback stand unchanged.

## Slice 34 — assembler extender-offered redstone gate, pinned (0.2.42, SDK 7ec3f5b)

**Gate verdict (re-derived first, `assembler10-gate.log`):** the
runtime behaviour this brief names already landed in slice 30 —
MA3 proved it in game at 0.2.38 (extender slot0 + powered Control
Unit on its upper neighbour held recipe none / exactly 10,000 FE;
released plain 48 ticks / 6,144 FE) over the landed sites
`assembler_entries` (`src/support.rs:760`), `redstone_gate_scanned`
(`src/support.rs:1258`, `gate_connected` over extended entries +
`has_neighbor_signal` at the CU entry position) and the
`assembled && !disabled` tick gate (`src/support.rs:2585`). What
did not exist: a pure derivation test pinning MA3's figures over
`assembler_scan`, and a SELFTEST inversion reaching MA3 (the
existing `SELFTEST_REDSTONE_ASSEMBLER` exits at LZ4). This slice
adds exactly those two, minimal subset, assembler only. Pin
`7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da909…`,
class `content`, tier `deep`, delivered in the **machines** shape.
Version 0.2.41 → **0.2.42** (verified unused on registry main at
gate and bump: main head 0.2.40, PR #2391 0.2.41 still OPEN). No
new content blocks; `carry_content.py --check` → 543 files, 0
differ (unchanged tree).

### Constants derivation (re-derived at the gate, by execution)

Motor recipe `time: 48` (`data/oritech/recipe/assembler/motor.json:14`),
assembler `energyPerTick` 128 (`OritechConfig.java:356,405`). Rig:
assembler (36,100,20), 3 × machine_core_2 → quality 2 (core average,
`MultiblockMachineController.java:175-176,232`; budget `(int)quality`+1,
`MachineAddonController.java:112`). Extender in slot0 (36,100,19) queues
its six neighbours (`:190-195`, `getNeighbors :344-352`); the powered
Control Unit on the upper neighbour (36,101,19) is in the scan result
(`writeAddons :273-288` writes the controller for every result entry),
and its power is read at its own cell (`RedstoneAddonBlock.java:54-62`
`hasNeighborSignal(pos)` → `RedstoneAddonBlockEntity.java:96-103`).
Held: a disabled tick does no work, so the harness prime
`REDSTONE_PRIMED=10000` (`tools/e2e.sh:261`, a rig choice) stays exactly
10,000 FE, progress 0, recipe none. Released (signal removed, CU and
extender neutral as fitted): `processing_ticks(48, 1.0)` = 48,
`energy_usage(128, 1, 1.0, 1.0)` = 128 → **6,144 FE**, buffer
10,000 − 6,144 = 3,856. Inversion expectation (one tick spent):
10,000 − 128 = 9,872.

### What was added

- `src/runtime.rs`: `an_extender_offered_control_unit_gates_the_assembler`
  — scan `[extender, redstone]` over the assembler's three bases at
  quality 2, `gate_connected` true, powered disables, unpowered does
  not (released edge), neutral gather → 48 ticks / 128 FE / 6,144 FE.
  The behaviour pre-existed (slice 30), so the test passed on first
  run; no runtime rule changed. 279-test baseline intact, PD legs
  unchanged: **280 passed**.
- `tools/e2e.sh`: `SELFTEST_REDSTONE_EXTENDER_ASSEMBLER=1` inversion at
  MA3 (expects 9,872 FE spent) + header entry. Default leg unchanged.
- Test-branch-only adaptations (recorded, never on main): hosted
  `CLONE=${CLONE:-$PWD}` (run 49647724217 died on the script-path
  `../../..` overshoot in repo-root layout: `parse_info.py` not found);
  MA3 inversion env in the selftest step; e2e step `timeout 2400` →
  `6000` (run 49651667414 was killed at exactly 40m01s mid-LT by the
  inner timeout; job limit 120m stands).

### Deviations (slice 34)

1. **No behaviour change.** The gate over the extended assembler scan
   landed in slice 30 (MA3, 0.2.38); this slice's product change is
   the pure pin + the MA3-reaching inversion. Whether that warrants
   the 0.2.42 publication is the orchestrator's call under the
   evidence-only ruling; the package bytes are recorded below either
   way.
2. **Redstone gates on centrifuge, foundry, furnace, chiller, lava
   and laser stay fitted-slot** (slice 33 deviation 2 stands there):
   an extender-offered Control Unit gates only on the pulverizer
   (slice 28), and on the assembler through its extended scan
   (slice 30, pinned here).
3. Standing: `ADDON_USED` skip (slice 27 dev 3), pull-vs-push stale
   controller (slice 28 dev 3), `layeredExtenders` unmodelled,
   fluid combi tally through an extender unread (slice 31 dev 2),
   comparator modes `blocked(no-addon-mode-control)`.

### TDD

| Step | Result | Log |
|---|---|---|
| gate (LANDABLE as pin+inversion; constants re-derived; landed sites cited) | cited in gate log | `assembler10-gate.log` |
| hosted attempt 1 (run 49647724217) | ladder green (280 passed); e2e **FAIL EXIT:1** — hosted CLONE overshoot, `parse_info.py` not found at first generator read (harness adaptation, not port code) | `assembler10-e2e-attempt1.log` |
| hosted attempt 2 (run 49651667414) | ladder green; default e2e killed mid-LT at exactly 40m01s by inner `timeout 2400` (hosted timing; through-LT phases incl. MA3-time LZ legs green up to the kill) | `assembler10-e2e-attempt2.txt` |
| hosted attempt 3 (run 49661266192, **released 0.2.110 primary**, ROUTE_DECISION backend=github kind=full) | ladder green; default **PASS + EXIT:0** (whole scenario incl. MA3, PD, NB, LZ–LR green same run); inverted `SELFTEST_REDSTONE_EXTENDER_ASSEMBLER=1` **FAIL + EXIT:1** in-workflow | `e2e-assembler10-default.log`, `e2e-assembler10-selftest.log` |
| unit | **280 passed**, 0 failed (279 baseline + 1 new pin) | `assembler10-unit.log` |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `assembler10-fmt.log`, `assembler10-clippy.log` |
| package ×2 (0.2.41 → 0.2.42) | byte-identical **516,311 B**, sha256 `eba2f75f…`, 553 entries, no `Cargo.lock` packed | local build logs in slice report |
| check + fits | exit 0, `7ec3f5b made for` | slice report |

### In-game verdicts (0.2.42 code, hosted run 49661266192)

```
== MA3: a powered Control Unit on the extender's neighbour gates the assembler ==
  through the extender, powered: progress 0 recipe none after 60 ticks, buffer still 10000 FE, in0 oritech:nickel_ingot x1, addons redstone+extender, redstone disabled
  signal removed: the same grid finished in exactly 48 ticks for exactly 6144 FE, buffer 3856 (extender and control neutral as fitted)
PASS: … EXIT:0
```
```
SELFTEST_REDSTONE_EXTENDER_ASSEMBLER: expecting the extender-offered gated assembler to have spent one tick (this must fail)
FAIL: ENERGY is '10000', expected '9872'
EXIT:1
```

Hosted on the released launcher (identical-hash precedent, slice
33). No screenshots: the harness captures no frames hosted (mirror:
`no e2e-shots artifact … harness captured no frames`) and the run is
`--offscreen` parsed assertions, as every slice here; no visual
claim is made. Build artefacts deleted after recording (owner
ruling): test-branch clone `/tmp/opencode/oritech-testbranch` and
`/tmp/opencode/oritech-pkg1.hmod`; no local export cache
(`~/.cache/horizon-e2e/7ec3f5b/oritech` absent) and no native build
dir existed locally; the gh-slice prepare clone was removed on exit
by the tool.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| redstone gate over extended scan, assembler (extender-offered CU) | tested + pinned | MA3 green in run 49661266192 (held recipe none / 10,000 FE; released 48 / 6,144 → 3,856); pure pin `an_extender_offered_control_unit_gates_the_assembler`; inversion `SELFTEST_REDSTONE_EXTENDER_ASSEMBLER=1` FAIL `ENERGY is '10000', expected '9872'` EXIT:1 |
| extender traversal lava/laser (33), furnace/chiller (32), centrifuge/foundry (31), assembler (30), pulverizer (27) | tested (unchanged) | PD1–PD4, OC1–OC4, NB1–NB6, MA1–MA2, LY green in the same run |
| redstone gate over extended scans (centrifuge/foundry/furnace/chiller/lava/laser) | not ported | deviation 2 |
| splicer GUI button | not ported | slice 23 deviation 1 (stands) |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.42)

> The assembler's extender-offered redstone gate is pinned end to
> end: an Extender in slot 0 with a powered Control Unit on its
> upper neighbour holds the craft at recipe none with exactly
> 10,000 FE untouched (released: two motors in exactly 48 ticks
> for exactly 6,144 FE), now covered by a pure derivation test and
> a dedicated fail-capable inversion (`ENERGY is '10000', expected
> '9872'`). No behaviour change from 0.2.41 — the gate itself
> landed with the assembler traversal in 0.2.38. Package 516,311 B,
> sha256 `eba2f75f6116c5e717e76a18eb79d7e05385299fa9299153d241e161096d77f9`.

## Next slice

**The redstone gate over the extended scan on the centrifuge —
first of the remaining fitted-slot gates.** Gap line: slice 34
deviation 2 (extended-scan gates remain fitted-only on centrifuge,
foundry, furnace, chiller, lava and laser; the centrifuge already
reads its extended entries for tally and fluid switch since slice
31, so only its gate membership is fitted). It fits the tier
because it is the assembler's slice-30/34 composition over two
bases at saved assembly quality: extender in slot0, powered
Control Unit on its upper neighbour, signal read at the CU cell.
The in-game assertion that would prove it: centrifuge carbon rig
primed exactly 10,000 FE — held at recipe none / progress 0 for 60
ticks (readout `redstone+extender`), released to the plain 50
ticks / 3,200 FE — with `SELFTEST_REDSTONE_EXTENDER_CENTRIFUGE=1`
failing EXIT:1 naming the observed FE. Gate first: whether the
centrifuge's gate today reads fitted slots only, the fluid-switch
composition over the extended queue with a CU present, and the
neighbour cell of slot0 no base slot names. Absent a part →
`blocked(<symbol>)` per part; the remaining fitted gates (foundry,
furnace, chiller, lava, laser), the splicer GUI button (slice 23
deviation 1), the hunter-mode cycle
(`blocked(no-hunter-mode-cycle)`), the age-less crop query
(`blocked(no-bonemeal-validity-query)`) and the bio/fuel generator
fallback stand unchanged.

## Slice 35 — the redstone gate over the extended scan on the centrifuge (0.2.43, SDK 7ec3f5b)

**Gate verdict (re-derived first, `centrifuge10-gate.log`):** the
centrifuge's gate read fitted slots only — `tick_centrifuge`
(`src/support.rs:2676` before) called `redstone_gate` over
`addon_slots` (`src/support.rs:1223`), while its tally and fluid
switch already read the extended entries (slice 31). Landable as the
assembler's composition (slices 30/34): gate over the same entries
the tick already computes, signal read at each redstone entry's own
cell, membership `gate_connected` over the entry ids. Pin
`7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da909…`,
class `content`, tier `deep`, delivered in the **machines** shape — no recut (manifest already at pin). Version 0.2.42 → **0.2.43**
(verified unused on registry main at gate and bump: main head
0.2.42 published 2026-12-16, owners `["AdLf0208"]`, PR #2430 MERGED).
Licence CC0-1.0 rank 0 (`licence-gate` exit 0; `dispatch-gate` OURS/Update).
No new content blocks; `carry_content.py` tree unchanged.

### What was added

- `src/support.rs`: `redstone_gate_entries` — the scanned gate over an
  explicit entries list (`gate_connected` over the ids, signal at each
  redstone entry's cell); `redstone_gate_scanned` (assembler) now
  delegates to it. `tick_centrifuge` computes its extended entries
  before the gate and gates over them; the fluid switch reads the
  same entries and its work stays inside `assembled && !disabled`, so
  a powered control unit holds both tables and spends no fluid.
- `src/support.rs` (readout, found by the first hosted NB7 attempt):
  the centrifuge line passed fitted-slot membership
  (`found.contains REDSTONE_ADDON`) as `redstone_connected`, so an
  extender-offered control unit was named in `addons` but the
  `redstone disabled` field was suppressed. It now passes
  `gate_connected(&entry_ids)`, the assembler's rule.
- `src/runtime.rs`: `an_extender_offered_control_unit_gates_the_centrifuge`
  — scan `[extender, redstone]` over the centrifuge's two bases at
  quality 2, `gate_connected` true, powered disables, unpowered does
  not, the control unit does not switch the fluid table, neutral
  gather → 50 ticks / 64 FE / 3,200 FE. The pure composition
  pre-existed; the glue membership is new. **281 passed** (280 baseline + 1).
- `tools/e2e.sh`: phase **NB7** (after NB2, on the NB1 rig) + header entry.
- Test-branch-only adaptations (recorded, never on main; the slice-34 set):
  hosted `CLONE=${CLONE:-$PWD}`; e2e step `timeout 2400` → `6000`;
  selftest step env `SELFTEST_REDSTONE_EXTENDER_CENTRIFUGE=1`.

### Constants derivation (re-derived at the gate)

Carbon recipe `time: 50`, centrifuge `energyPerTick` 64
(`CENTRIFUGE_ENERGY_PER_TICK`), rig: centrifuge (16,100,10), tier-2
core above → quality 2, extender slot0 (16,100,9) `[0,0,-1]`, Control
Unit on its upper neighbour (16,101,9), signal at (16,102,9). Held:
the `REDSTONE_PRIMED=10000` prime stays exactly 10,000 FE, progress 0,
recipe none. Released: plain 50 ticks × 64 = **3,200 FE**, buffer
6,800. Inversion expectation: 10,000 − 64 = 9,936.

### Deviations (slice 35)

1. **Slice 34 deviation 2 is closed for the centrifuge.** Extended-scan
   gates now cover pulverizer (28), assembler (30/34) and centrifuge
   (35). Foundry, furnace, chiller, lava and laser remain fitted-slot.
2. **The foundry readout carries the same fitted-membership shape**
   the centrifuge readout had (`src/support.rs` FOUNDRY arm) — left
   for the foundry slice, whose gate and readout move together.
3. Route: `gh-slice.sh route` printed `ROUTE_DECISION backend=circle
   kind=full` (spend-Circle-first); Circle dispatch failed HTTP 403
   (project unregistered), recorded, and the same prepared branch ran
   on `--backend github`.
4. Standing: `ADDON_USED` skip (slice 27 dev 3), pull-vs-push stale
   controller (slice 28 dev 3), `layeredExtenders` unmodelled,
   fluid combi tally through an extender unread (slice 31 dev 2),
   comparator modes `blocked(no-addon-mode-control)`.

### TDD

| Step | Result | Log |
|---|---|---|
| gate (LANDABLE; fitted gate, fluid composition, neighbour cell cited) | cited in gate log | `centrifuge10-gate.log` |
| hosted attempt 1 (run 49688215689, ROUTE circle→403, GH override) | ladder green (281 passed); e2e **FAIL EXIT:1** at phase A — hosted CLONE overshoot (slice-34 adaptation not in template) | `run-49688215689/e2e-human.log` (probe mirror) |
| hosted attempt 2 (run 49689034042, adapted head 560cfd7) | e2e reached NB7, **FAIL** `REDSTONE is '', expected 'disabled'` — readout fitted-membership defect above, fixed here | `run-49689034042/e2e-human.log` (probe mirror) |
| hosted attempt 3 (run 49697239491, head 83bd231, **released 0.2.110 primary**) | ladder green; default **PASS + EXIT:0** (whole scenario incl. NB7, NB1–NB6, MA3, LZ–LR green same run); inverted `SELFTEST_REDSTONE_EXTENDER_CENTRIFUGE=1` **FAIL + EXIT:1** in-workflow | `e2e-centrifuge10-default.log`, `e2e-centrifuge10-selftest.log` |
| unit | **281 passed**, 0 failed (280 baseline + 1 new pin) | `centrifuge10-unit.log` |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `centrifuge10-fmt.log`, `centrifuge10-clippy.log` |
| package ×2 (0.2.43) | byte-identical **516,777 B**, sha256 `710ccbb9…`, 553 entries, no `Cargo.lock` packed | `package1.log`, `package2.log` (evidence/oritech) |
| check + fits | exit 0, `7ec3f5b made for` | `check-fits.log` (evidence/oritech) |

### In-game verdicts (0.2.43 code, hosted run 49697239491)

```
== NB7: a powered Control Unit on the extender's neighbour gates the centrifuge ==
  through the extender, powered: progress 0 recipe none after 60 ticks, buffer still 10000 FE, input oritech:coal_dust x1, addons redstone+extender, redstone disabled
  signal removed: the same coal dust finished in exactly 50 ticks for exactly 3200 FE, buffer 6800 (extender and control neutral as fitted)
PASS: … EXIT:0
```
```
SELFTEST_REDSTONE_EXTENDER_CENTRIFUGE: expecting the extender-offered gated centrifuge to have spent one tick (this must fail)
FAIL: ENERGY is '10000', expected '9936'
EXIT:1
```

Hosted on the released launcher. No screenshots: the harness captured
no frames hosted (mirror: `no e2e-shots artifact … harness captured
no frames`) and the run is `--offscreen` parsed assertions, as every
slice here; no visual claim is made. Build artefacts deleted after
recording (owner ruling): test-branch clone
`/tmp/opencode/oritech-testbranch` and `/tmp/opencode/oritech-pkg1.hmod`;
no local export cache (`~/.cache/horizon-e2e/7ec3f5b/oritech` absent)
and no native build dir existed locally.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| redstone gate over extended scan, centrifuge (extender-offered CU) | tested + pinned | NB7 green in run 49697239491 (held recipe none / 10,000 FE; released 50 / 3,200 → 6,800); pure pin `an_extender_offered_control_unit_gates_the_centrifuge`; inversion `SELFTEST_REDSTONE_EXTENDER_CENTRIFUGE=1` FAIL `ENERGY is '10000', expected '9936'` EXIT:1 |
| centrifuge readout redstone field over extended membership | tested | NB7 `redstone disabled`/`enabled` parsed in the same run |
| extender traversal centrifuge/foundry (31), furnace/chiller (32), lava/laser (33), assembler (30), pulverizer (27) | tested (unchanged) | NB1–NB6, OC, PD, MA green in the same run |
| redstone gate over extended scans (foundry, furnace, chiller, lava, laser) | not ported | deviation 1 |
| splicer GUI button | not ported | slice 23 deviation 1 (stands) |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.43)

> The centrifuge's redstone gate now reads its extended scan: an
> Extender in slot 0 with a powered Control Unit on its upper
> neighbour holds a carbon craft at recipe none with exactly
> 10,000 FE untouched (released: one coal dust in exactly 50 ticks
> for exactly 3,200 FE), and the readout's redstone field follows the
> same membership. Covered by a pure derivation test and a dedicated
> fail-capable inversion (`ENERGY is '10000', expected '9936'`).
> Package 516,777 B, sha256 `710ccbb95b24459258c50f90e31c2bb63fb98b571f36abc9a98c3b58802e1f6c`.

## Next slice

**The redstone gate over the extended scan on the foundry — next of
the remaining fitted-slot gates.** Gap line: slice 35 deviation 1
(extended-scan gates remain fitted-only on foundry, furnace, chiller,
lava and laser; the foundry already reads its extended entries for
tally since slice 31, so only its gate membership — and its readout's
`redstone_connected`, deviation 2 — is fitted). It fits the tier
because it is the centrifuge/assembler composition over two bases at
saved assembly quality: extender in slot0, powered Control Unit on
its upper neighbour, signal read at the CU cell. The in-game assertion
that would prove it: foundry steel rig primed exactly 10,000 FE —
held at recipe none / progress 0 for 60 ticks (readout
`redstone+extender`, `redstone disabled`), released to the plain
26 ticks / 3,328 FE — with `SELFTEST_REDSTONE_EXTENDER_FOUNDRY=1`
failing EXIT:1 naming the observed FE. Gate first: whether the
foundry's gate today reads fitted slots only, its readout's
`redstone_connected` source, and the neighbour cell of slot0
(4,101,13) no base slot names. Absent a part →
`blocked(<symbol>)` per part; the remaining fitted gates (furnace,
chiller, lava, laser), the splicer GUI button (slice 23 deviation 1),
the hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less
crop query (`blocked(no-bonemeal-validity-query)`) and the bio/fuel
generator fallback stand unchanged.

## Slice 36 — the redstone gate over the extended scan on the foundry (0.2.44, SDK 7ec3f5b)

**Gate verdict (re-derived first, `foundry10-gate.log`):** the
foundry's gate read fitted slots only — `tick_foundry`
(`src/support.rs:3691` before) called `redstone_gate` over
`addon_slots` (`[[0,0,-1],[0,0,2]]`, `src/runtime.rs:1342`), while its
tally already read the extended entries (slice 31). Its readout
carried the centrifuge's slice-35 defect: `redstone_connected` was
fitted-slot membership (`found.contains`, `src/support.rs:5889`
before) while names used the extended entries. Both move to the
scanned membership here, the centrifuge's slice-35 composition over
the foundry's two bases. Pin
`7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da909…`,
class `content`, tier `deep`, **machines** shape — no recut (manifest
already at pin). Version 0.2.43 → **0.2.44** (verified unused: registry
main head 0.2.42, PR #2485 for 0.2.43 still OPEN at gate and bump).
Licence CC0-1.0 rank 0 (`licence-gate`/`dispatch-gate` exit 0, OURS/Update).
No new content blocks.

### Constants derivation (re-derived at the gate)

Steel recipe `time: 26` (`data/oritech/recipe/foundry/alloy/steel.json`),
foundry `energyPerTick` 128 (`FOUNDRY_ENERGY_PER_TICK`,
`src/runtime.rs:2099`). Rig: foundry (4,100,14) assembled by three
tier-2 cores → quality 2 (NB5 rig), extender slot0 (4,100,13),
powered Control Unit on its upper neighbour (4,101,13) — a cell no
base slot names — signal at (4,102,13), read at the CU cell
(`RedstoneAddonBlock.java:54-62`). Held: the `REDSTONE_PRIMED=10000`
prime stays exactly 10,000 FE, progress 0, recipe none, both inputs
kept. Released: plain `processing_ticks(26, 1.0)` = 26 × 128 =
**3,328 FE**, buffer 6,672. Inversion expectation: 10,000 − 128 = 9,872.

### What was added

- `src/support.rs`: `tick_foundry` computes `foundry_entries` at the
  saved assembly quality before the gate and gates over them via
  `redstone_gate_entries` (slice 35's helper); work stays inside
  `assembled && !disabled`. The FOUNDRY readout now passes
  `gate_connected(&entry_ids)` as `redstone_connected`.
- `src/runtime.rs`: `an_extender_offered_control_unit_gates_the_foundry`
  — scan `[extender, redstone]` over the foundry's two bases at
  quality 2, `gate_connected` true, powered disables, unpowered does
  not, neutral gather → 26 ticks / 128 FE / 3,328 FE. The pure
  composition pre-existed (slice 31 scan + `gate_connected`); the glue
  membership is new, so the test passed on first run and NB8 is the
  fail-capable leg against the old glue. **282 passed** (281 baseline + 1).
- `tools/e2e.sh`: phase **NB8** (after NB6, on the NB5 rig) + header entry.
- Test-branch-only adaptations (recorded, never on main; slices 34/35 set):
  hosted `CLONE=${CLONE:-$PWD}`; e2e step `timeout 2400` → `6000`;
  selftest step env `SELFTEST_REDSTONE_EXTENDER_FOUNDRY=1`.

### Deviations (slice 36)

1. **Slice 35 deviation 1 is closed for the foundry** (its deviation 2
   with it). Extended-scan gates now cover pulverizer (28), assembler
   (30/34), centrifuge (35) and foundry (36). Furnace, chiller, lava
   and laser remain fitted-slot.
2. Route: `gh-slice.sh route` printed `ROUTE_DECISION backend=github
   kind=full` (Circle token invalid/suspended → GH; ledger remaining
   28,315/30,000).
3. Standing: `ADDON_USED` skip (slice 27 dev 3), pull-vs-push stale
   controller (slice 28 dev 3), `layeredExtenders` unmodelled,
   fluid combi tally through an extender unread (slice 31 dev 2),
   comparator modes `blocked(no-addon-mode-control)`.

### TDD

| Step | Result | Log |
|---|---|---|
| gate (LANDABLE; fitted gate, readout source, neighbour cell, figures cited) | cited in gate log | `foundry10-gate.log` |
| hosted (run 49714018137, head ec945bc, **released 0.2.110 primary**, ROUTE_DECISION backend=github kind=full) | ladder green; default **PASS + EXIT:0** (whole scenario incl. NB8, NB7, MA3 green same run); inverted `SELFTEST_REDSTONE_EXTENDER_FOUNDRY=1` **FAIL + EXIT:1** in-workflow, first adapted attempt | `e2e-foundry10-default.log`, `e2e-foundry10-selftest.log` |
| unit | **282 passed**, 0 failed (281 baseline + 1 new pin) | `foundry10-unit.log` |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `foundry10-fmt.log`, `foundry10-clippy.log` |
| package ×2 (0.2.44) | byte-identical **517,036 B**, sha256 `bc0c7a88…`, 553 entries, no `Cargo.lock` packed | `package1.log`, `package2.log` (evidence/oritech) |
| check + fits | exit 0, `7ec3f5b made for` | `check-fits.log` (evidence/oritech) |

### In-game verdicts (0.2.44 code, hosted run 49714018137)

```
== NB8: a powered Control Unit on the extender's neighbour gates the foundry ==
  through the extender, powered: progress 0 recipe none after 60 ticks, buffer still 10000 FE, in0 oritech:coal_dust x1, in1 minecraft:iron_ingot x1, addons redstone+extender, redstone disabled
  signal removed: the same pair finished in exactly 26 ticks for exactly 3328 FE, buffer 6672 (extender and control neutral as fitted)
PASS: … EXIT:0
```
```
SELFTEST_REDSTONE_EXTENDER_FOUNDRY: expecting the extender-offered gated foundry to have spent one tick (this must fail)
FAIL: ENERGY is '10000', expected '9872'
EXIT:1
```

Hosted on the released launcher. No screenshots: the harness captured
no frames hosted (mirror: `no e2e-shots artifact …`) and the run is
`--offscreen` parsed assertions, as every slice here; no visual claim
is made. Build artefacts deleted after recording (owner ruling):
test-branch clone `/tmp/opencode/oritech-testbranch` and
`/tmp/opencode/oritech-pkg1.hmod`; no local export cache
(`~/.cache/horizon-e2e/7ec3f5b/oritech` absent) and no native build
dir existed locally.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| redstone gate over extended scan, foundry (extender-offered CU) | tested + pinned | NB8 green in run 49714018137 (held recipe none / 10,000 FE, both inputs kept; released 26 / 3,328 → 6,672); pure pin `an_extender_offered_control_unit_gates_the_foundry`; inversion `SELFTEST_REDSTONE_EXTENDER_FOUNDRY=1` FAIL `ENERGY is '10000', expected '9872'` EXIT:1 |
| foundry readout redstone field over extended membership | tested | NB8 `redstone disabled`/`enabled` parsed in the same run |
| redstone gate over extended scan, centrifuge (35) / assembler (30, 34) + extender traversal NB1–NB6, OC, PD, MA | tested (unchanged) | NB7 and MA3 green in the same run |
| redstone gate over extended scans (furnace, chiller, lava, laser) | not ported | deviation 1 |
| splicer GUI button | not ported | slice 23 deviation 1 (stands) |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.44)

> The foundry's redstone gate now reads its extended scan: an
> Extender in slot 0 with a powered Control Unit on its upper
> neighbour holds a steel alloy at recipe none with exactly
> 10,000 FE untouched and both inputs kept (released: one coal dust
> and one iron ingot in exactly 26 ticks for exactly 3,328 FE), and
> the readout's redstone field follows the same membership. Covered
> by a pure derivation test and a dedicated fail-capable inversion
> (`ENERGY is '10000', expected '9872'`). Package 517,036 B,
> sha256 `bc0c7a88a4a7ca0761bbe4e4f81a28837ef5ad3af85fae119aafde6267e1f647`.

## Next slice

**The redstone gate over the extended scan on the furnace — next of
the remaining fitted-slot gates.** Gap line: slice 36 deviation 1
(extended-scan gates remain fitted-only on furnace, chiller, lava and
laser; the furnace already reads its extended entries for tally since
slice 32, so only its gate membership — and its readout's
`redstone_connected` — is fitted). It fits the tier because it is the
centrifuge/foundry composition over the furnace's one below-controller
base at saved assembly quality: extender in that slot, powered Control
Unit on its east neighbour cell, signal read at the CU cell. The
in-game assertion that would prove it: furnace smelting rig primed
exactly 10,000 FE with an iron ore in — held at progress 0 with the
buffer untouched for 60 ticks (readout `redstone+extender`,
`redstone disabled`), released to the plain 100 ticks / 3,200 FE —
with `SELFTEST_REDSTONE_EXTENDER_FURNACE=1` failing EXIT:1 naming the
observed FE. Gate first: whether the furnace's gate today reads fitted
slots only, its readout's `redstone_connected` source, and the east
neighbour cell (9,99,0) of its slot (8,99,0). Absent a part →
`blocked(<symbol>)` per part; the remaining fitted gates (chiller,
lava, laser), the splicer GUI button (slice 23 deviation 1), the
hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop
query (`blocked(no-bonemeal-validity-query)`) and the bio/fuel
generator fallback stand unchanged.

## Slice 37 — the redstone gate over the extended scan on the furnace (0.2.45, SDK 7ec3f5b)

**Gate verdict (re-derived first, `ports/_shared/evidence/oritech-furnacegate/gate.log`):**
the furnace's gate read fitted slots only — `tick_furnace`
(`src/support.rs:2291` before) called `redstone_gate` over
`addon_slots` (`[[0,-1,0]]`, `src/runtime.rs:1337`), while its tally
already read the extended entries (slice 32). Its readout carried the same
defect: `redstone_connected` was fitted-slot membership (`found.contains`,
FURNACE arm `src/support.rs:5730` before) while names used the extended
entries. Both move to the scanned membership here, the centrifuge (35) /
foundry (36) composition over the furnace's one below-controller base. Pin
`7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da909…`,
class `content`, tier `deep`, **machines** shape — no recut (manifest
already at pin). Version 0.2.44 → **0.2.45** (verified unused: registry
main head 0.2.43 after PR #2485 merged, PR #2507 for 0.2.44 still OPEN at
gate and bump). Licence CC0-1.0 rank 0 (`licence-gate`/`dispatch-gate`
exit 0, OURS/Update). No new content blocks.

### Constants derivation (re-derived at the gate)

Vanilla `minecraft:iron_ingot_from_smelting_iron_ore` cooking time 200,
`FURNACE_SPEED` 0.5 → `furnace_ticks(200)` = 100; `furnace_energy_usage`
32 FE a tick (`src/runtime.rs:340-384`), so a plain ore smelt is exactly
3,200 FE. Rig: furnace (8,100,0) assembled by one tier-4 core → quality 4
(OC1 rig, `src/runtime.rs:8245`), extender at its slot (8,99,0) below the
controller, powered Control Unit on its east neighbour (9,99,0) — a cell
no base slot names — signal at (10,99,0), read at the CU cell
(`RedstoneAddonBlock.java:54-62`). Held: the `REDSTONE_PRIMED=10000`
prime stays exactly 10,000 FE, progress 0, recipe none, the ore kept.
Released: plain 100 ticks = **3,200 FE**, buffer 6,800. Inversion
expectation: 10,000 − 32 = 9,968.

### What was added

- `src/support.rs`: `tick_furnace` computes `furnace_entries` at the saved
  assembly quality before the gate and gates over them via
  `redstone_gate_entries` (slice 35's helper, slice 36 on the foundry);
  work stays inside `assembled && !disabled`. The FURNACE readout now
  passes `gate_connected(&entry_ids)` as `redstone_connected`.
- `src/runtime.rs`: `an_extender_offered_control_unit_gates_the_furnace`
  (`:8289`) — scan `[extender, redstone]` over the furnace's one base at
  quality 4, `gate_connected` true, powered disables, unpowered does not,
  neutral gather → 100 ticks / 32 FE / 3,200 FE. The pure composition
  pre-existed (slice 32 scan + `gate_connected`); the glue membership is
  new, so the test passed on first run and OC2b is the fail-capable leg
  against the old glue. **283 passed** (282 baseline + 1).
- `tools/e2e.sh`: phase **OC2b** (after OC2, on the OC1 rig) + header entry
  and the `SELFTEST_REDSTONE_EXTENDER_FURNACE=1` inversion branch.
- Test-branch-only adaptations (recorded, never on main; slices 34/35/36
  set): hosted `CLONE=${CLONE:-$PWD}`; e2e step `timeout 2400` → `6000`;
  selftest step env `SELFTEST_REDSTONE_EXTENDER_FURNACE=1`.

### Deviations (slice 37)

1. **Slice 36 deviation 1 is closed for the furnace.** Extended-scan gates
   now cover pulverizer (28), assembler (30/34), centrifuge (35), foundry
   (36) and furnace (37). Chiller, lava and laser remain fitted-slot.
2. Route: `gh-slice.sh route` printed `ROUTE_DECISION backend=github
   kind=full` (Circle token invalid/suspended → GH; ledger remaining
   28,315/30,000).
3. Standing: `ADDON_USED` skip (slice 27 dev 3), pull-vs-push stale
   controller (slice 28 dev 3), `layeredExtenders` unmodelled, fluid combi
   tally through an extender unread (slice 31 dev 2), comparator modes
   `blocked(no-addon-mode-control)`.

### TDD

| Step | Result | Log |
|---|---|---|
| gate (LANDABLE; fitted gate, readout source, neighbour cell, figures cited) | cited in gate log | `oritech-furnacegate/gate.log` |
| hosted (run 49730468258, head 8df806c, **released 0.2.110 primary**, ROUTE_DECISION backend=github kind=full) | ladder green; default **PASS + EXIT:0** (whole scenario incl. NB8, NB7, MA3 green same run); inverted `SELFTEST_REDSTONE_EXTENDER_FURNACE=1` **FAIL + EXIT:1** in-workflow | mirror `github-actions-probes/oritech/run-49730468258/` (`e2e-human.log`, `e2e-selftest.log`) |
| unit | **283 passed**, 0 failed (282 baseline + 1 new pin) | `unit.log` |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 (0 warnings) | `fmt.log`, `clippy.log` |
| package ×2 (0.2.45) | byte-identical **517,307 B**, sha256 `33d11e74…`, 553 entries, no `Cargo.lock` packed | `furnace10-package1.log`, `furnace10-package2.log` (evidence/oritech) |
| check + fits | exit 0, `7ec3f5b made for` | `furnace10-check-fits.log` (evidence/oritech) |

### In-game verdicts (0.2.45 code, hosted run 49730468258)

```
== NB8: a powered Control Unit on the extender's neighbour gates the foundry ==
  through the extender, powered: progress 0 recipe none after 60 ticks, buffer still 10000 FE, in0 oritech:coal_dust x1, in1 minecraft:iron_ingot x1, addons redstone+extender, redstone disabled
  signal removed: the same pair finished in exactly 26 ticks for exactly 3328 FE, buffer 6672 (extender and control neutral as fitted)
== OC2b: a powered Control Unit on the extender's east neighbour gates the furnace ==
  through the extender, powered: progress 0 recipe none after 60 ticks, buffer still 10000 FE, input minecraft:iron_ore x1, addons redstone+extender, redstone disabled
  signal removed: the same ore smelted in exactly 100 ticks for exactly 3200 FE, buffer 6800 (extender and control neutral as fitted)
PASS: … EXIT:0
```
```
SELFTEST_REDSTONE_EXTENDER_FURNACE: expecting the extender-offered gated furnace to have spent one tick (this must fail)
FAIL: ENERGY is '10000', expected '9968'
EXIT:1
```

Hosted on the released launcher. No screenshots: no `e2e-shots` artifact in
the mirror and the run is `--offscreen` parsed assertions, as every slice
here; no visual claim is made. Build artefacts deleted after recording
(owner ruling): `target/horizon-mod` (packed 0.2.45 copy) and
`/tmp/opencode/oritech-pkg1.hmod`; the delivered `oritech.hmod` stays.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| redstone gate over extended scan, furnace (extender-offered CU) | tested + pinned | OC2b green in run 49730468258 (held recipe none / 10,000 FE, ore kept; released 100 / 3,200 → 6,800); pure pin `an_extender_offered_control_unit_gates_the_furnace`; inversion `SELFTEST_REDSTONE_EXTENDER_FURNACE=1` FAIL `ENERGY is '10000', expected '9968'` EXIT:1 |
| furnace readout redstone field over extended membership | tested | OC2b `redstone disabled`/`enabled` parsed in the same run |
| redstone gate over extended scan, foundry (36) / centrifuge (35) / assembler (30, 34) + extender traversal NB1–NB6, OC, PD, MA | tested (unchanged) | NB8, NB7 and MA3 green in the same run |
| redstone gate over extended scans (chiller, lava, laser) | not ported | deviation 1 |
| splicer GUI button | not ported | slice 23 deviation 1 (stands) |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.45)

> The furnace's redstone gate now reads its extended scan: an Extender in
> the slot below the controller with a powered Control Unit on its east
> neighbour holds an ore smelt at recipe none with exactly 10,000 FE
> untouched and the ore kept (released: the same ore in exactly 100 ticks
> for exactly 3,200 FE), and the readout's redstone field follows the same
> membership. Covered by a pure derivation test and a dedicated
> fail-capable inversion (`ENERGY is '10000', expected '9968'`). Package
> 517,307 B, sha256 `33d11e747dc6ea69023cbf4177e6cd25a50115b047bc51fdbf283306aa0be4a1`.

## Next slice

**The redstone gate over the extended scan on the chiller.** Gap line:
slice 37 deviation 1 (extended-scan gates remain fitted-only on chiller,
lava and laser; the chiller already reads its extended entries for its
addon tally since slice 31, so only its gate membership and readout
`redstone_connected` are fitted). It fits the tier because it is the same
composition over the chiller's slot above the controller: extender in that
slot, powered Control Unit on the neighbour cell the extender offers,
signal read at the CU cell. The in-game assertion that would prove it:
chiller rig primed exactly 10,000 FE with 1000 mB of water in the tank,
held at progress 0 with the buffer and tank untouched for 60 ticks
(readout `redstone+extender`, `redstone disabled`), released to the plain
200 ticks / 6,400 FE (three ice, tank emptied) — with
`SELFTEST_REDSTONE_EXTENDER_CHILLER=1` failing EXIT:1 naming the observed
FE. Gate first: whether the chiller's gate today reads fitted slots only,
its readout's `redstone_connected` source, and the neighbour cell of its
slot. Absent a part → `blocked(<symbol>)` per part; the remaining fitted
gates (lava, laser), the splicer GUI button (slice 23 deviation 1), the
hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop
query (`blocked(no-bonemeal-validity-query)`) and the bio/fuel generator
fallback stand unchanged.

## Slice 38 — the redstone gate over the extended scan on the chiller (0.2.46, SDK 7ec3f5b)

**Gate verdict (re-derived first, `ports/_shared/evidence/oritech-chillergate/gate.log`):**
the chiller's gate read fitted slots only — `tick_cooler`
(`src/support.rs:2409` before) called `redstone_gate` over
`addon_slots` (the chiller's one base slot `[[0,0,-2]]`), while its tally
already read the extended entries (slice 31). Its readout carried the same
defect: `redstone_connected` was fitted-slot membership
(`found.contains(&Some(REDSTONE_ADDON))`, COOLER arm `src/support.rs:5765`
before) while names used the extended entries. Both move to the scanned
membership here, the furnace (37) / foundry (36) / centrifuge (35)
composition over the chiller's one north-of-controller base. Pin
`7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da909…`,
class `content`, tier `deep`, **machines** shape — no recut (manifest
already at pin). Version 0.2.45 → **0.2.46** (verified unused: registry
main head 0.2.45, no open oritech PR; re-checked at the final gates on main
`f1113a54`). Licence CC0-1.0 rank 0 (`licence-gate`/`dispatch-gate` exit 0,
OURS/Update). No new content blocks.

### Constants derivation (re-derived at the gate)

The chiller's ice recipe `oritech:cooler/ice` is 200 ticks at
`COOLER_ENERGY_PER_TICK` 32 FE, so a plain freeze is exactly 6,400 FE.
Rig: the OC3/OC4 chiller at (12,100,0) assembled at core quality 3,
extender at its slot (12,100,-2) above the controller's north side,
powered Control Unit on its east neighbour (13,100,-2) — a cell no base
slot names — signal at (14,100,-2), read at the CU cell
(`RedstoneAddonBlock.java:54-62`). Held: the `REDSTONE_PRIMED=10000`
prime stays exactly 10,000 FE, progress 0, recipe none, 1,000 mB water
kept. Released: plain 200 ticks = **6,400 FE**, buffer 3,600, three ice.
Inversion expectation: 10,000 − 32 = 9,968.

### What was added

- `src/support.rs`: `tick_cooler` computes `chiller_entries` at the saved
  assembly quality before the gate and gates over them via
  `redstone_gate_entries`; work stays inside `assembled && !disabled`. The
  COOLER readout now passes `gate_connected(&entry_ids)` as
  `redstone_connected`.
- `src/runtime.rs`: `an_extender_offered_control_unit_gates_the_chiller`
  (`:8371`) — scan `[extender, redstone]` over the chiller's one base at
  quality 3, `gate_connected` true, powered disables, unpowered does not,
  neutral gather → 200 ticks / 32 FE / 6,400 FE. The pure composition
  pre-existed (slice 32 scan + `gate_connected`); the glue membership is
  new, so the test passed on first run and OC4b is the fail-capable leg
  against the old glue. **284 passed** (283 baseline + 1).
- `tools/e2e.sh`: phase **OC4b** (after OC4, re-fitting the extender) +
  header entry and the `SELFTEST_REDSTONE_EXTENDER_CHILLER=1` inversion
  branch.
- Test-branch-only adaptations (recorded, never on main): hosted
  `CLONE=${CLONE:-$PWD}`; inverted leg env
  `SELFTEST_REDSTONE_EXTENDER_CHILLER=1`; inverted leg `timeout 2400` →
  `9000`.

### Deviations (slice 38)

1. **Slice 37 deviation 1 is closed for the chiller.** Extended-scan gates
   now cover pulverizer (28), assembler (30/34), centrifuge (35), foundry
   (36), furnace (37) and chiller (38). Lava and laser remain fitted-slot.
2. Route (measured at final gates): `gh-slice.sh route` printed
   `ROUTE_DECISION backend=github kind=full` (pipeline order: GitHub
   Actions primary; GH core 89%; ledger 372,611/400,000). Every run of this
   slice is a GitHub Actions run; no Circle pipeline was tried.
3. The first inverted attempt (branch head b672d81, run 49857884496) stopped
   at phase LR with the 2400 s timeout and never reached OC4b, so it is not
   inversion evidence; the branch timeout was raised to 9000 (e883147) and
   the leg re-ran. The vacuous log is kept as the reason for the rerun, not
   as proof.
4. Standing: `ADDON_USED` skip (slice 27 dev 3), pull-vs-push stale
   controller (slice 28 dev 3), `layeredExtenders` unmodelled, fluid combi
   tally through an extender unread (slice 31 dev 2), comparator modes
   `blocked(no-addon-mode-control)`.

### TDD

| Step | Result | Log |
|---|---|---|
| gate (LANDABLE; fitted gate, readout source, neighbour cell, figures cited) | cited in gate log | `oritech-chillergate/gate.log` |
| hosted red (run 49844001587, head d7c75fe, old glue) | ladder green 284 passed; default e2e **FAIL + EXIT:1** at OC4b (`FAIL: REDSTONE is '', expected 'disabled'`) | mirror `github-actions-probes/oritech/run-49844001587/` (`e2e-human.log`) |
| hosted green (run 49857884496, head b672d81) | ladder green 284 passed; default **PASS + EXIT:0** with OC4b held/released; inverted leg stopped at LR (not valid) | mirror `github-actions-probes/oritech/run-49857884496/` |
| hosted final (run 49880318524, head e883147, **released 0.2.110 primary**) | ladder green; default **PASS + EXIT:0**; inverted `SELFTEST_REDSTONE_EXTENDER_CHILLER=1` **FAIL + EXIT:1** | mirror `github-actions-probes/oritech/run-49880318524/` |
| unit | **284 passed**, 0 failed (283 baseline + 1 new pin) | `chiller10-unit.log` |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 (0 warnings) | `chiller10-fmt.log`, `chiller10-clippy.log` |
| package ×2 (0.2.46) | byte-identical **517,586 B**, sha256 `7820350f…`, 553 entries, no `Cargo.lock` packed | `chiller10-package1.log`, `chiller10-package2.log` (evidence/oritech) |
| check + fits | exit 0, `7ec3f5b made for` | `chiller10-check-fits.log` (evidence/oritech) |

### In-game verdicts (0.2.46 code, hosted run 49880318524)

```
== OC4b: a powered Control Unit on the extender's east neighbour gates the chiller ==
  through the extender, powered: progress 0 recipe none after 60 ticks, buffer still 10000 FE, tank 1000 mB, addons redstone+extender, redstone disabled
  signal removed: the same water froze in exactly 200 ticks for exactly 6400 FE, buffer 3600 (extender and control neutral as fitted)
PASS: … EXIT:0
```
```
SELFTEST_REDSTONE_EXTENDER_CHILLER: expecting the extender-offered gated chiller to have spent one tick (this must fail)
FAIL: ENERGY is '10000', expected '9968'
EXIT:1
```

Upstream-defect check: none in this family. The jar feeds `writeAddons` the
extended scan result (`MachineAddonController.java:273-288`), so gating on
fitted slots was a port gap, not a jar defect; the chiller's tally already
used the scan since slice 31. No upstream report is warranted.

Visual: headless (offscreen run captures no frames: tools/e2e.sh has no ctl screenshot call, so a visual check is unavailable for this slice; the run had no e2e-shots artifact), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| redstone gate over extended scan, chiller (extender-offered CU) | tested + pinned | OC4b green in run 49880318524 (held recipe none / 10,000 FE / 1,000 mB; released 200 / 6,400 → 3,600, three ice); pure pin `an_extender_offered_control_unit_gates_the_chiller`; inversion `SELFTEST_REDSTONE_EXTENDER_CHILLER=1` `ENERGY is '10000', expected '9968'` EXIT:1 |
| chiller readout redstone field over extended membership | tested | OC4b `redstone disabled`/`enabled` parsed in the same run |
| redstone gate over extended scan, furnace (37) / foundry (36) / centrifuge (35) / assembler (30, 34) + extender traversal NB1–NB6, OC, PD, MA | tested (unchanged) | NB8, NB7 and MA3 green in the same run |
| redstone gate over extended scans (lava, laser) | not ported | deviation 1 |
| splicer GUI button | not ported | slice 23 deviation 1 (stands) |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.46)

> The industrial chiller's redstone gate now reads its extended scan: an
> Extender in the chiller's slot with a powered Control Unit on its east
> neighbour holds a freeze at progress 0 with exactly 10,000 FE and 1,000 mB
> of water untouched (released: the same water freezes to three ice in
> exactly 200 ticks for exactly 6,400 FE), and the readout's redstone field
> follows the same membership. Covered by a pure derivation test and a
> dedicated fail-capable inversion (`ENERGY is '10000', expected '9968'`).
> Package 517,586 B, sha256
> `7820350fcb0e482d18b4e62d2015c532746cc611c4dac0e58234ad8554479446`.


## Slice 39 — the redstone gate over the extended scan on the lava generator (0.2.47, SDK 7ec3f5b)

**Gate verdict (re-derived first, `ports/_shared/evidence/oritech-lavagate/gate.log`):**
the lava generator's gate read fitted slots only — `tick_lava_generator`
(`src/support.rs:2523` before) called `redstone_gate` over `addon_slots`
(the lava generator's two base slots `[[1,0,0],[1,1,0]]`,
`src/runtime.rs:1340`), while its tally already read the extended entries
(slice 33). Its readout carried the same defect: `redstone_connected` was
fitted-slot membership (`found.contains(&Some(REDSTONE_ADDON))`, LAVA arm
`src/support.rs:5799` before) while names used the extended entries. Both
move to the scanned membership here, the chiller (38) / furnace (37) /
foundry (36) composition over the lava generator's two base slots east of
the controller. Pin `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins
`e59da909…`, class `content`, tier `deep`, **machines** shape — no recut
(manifest already at pin). Version 0.2.46 → **0.2.47** (verified unused:
registry main head 0.2.45, 0.2.46 on open PR #2681, no 0.2.47 PR or release
tag). Licence CC0-1.0 rank 0 (`licence-gate`/`dispatch-gate` exit 0,
OURS/Update). No new content blocks.

### Constants derivation (re-derived at the gate)

The lava recipe `oritech:lavagen/lava` is 100 mB for 120 ticks at
`LAVA_ENERGY_PER_TICK` 64 FE, so a plain lava burn is exactly 7,680 FE.
Rig: the PD lava generator at (20,100,8) assembled at core quality 2
(`machine_core_2` above the controller from AJ), extender at slot0
(21,100,8), powered Control Unit on its east neighbour (22,100,8) — a
cell no base slot names — signal at (23,100,8), read at the CU cell
(`RedstoneAddonBlock.java:54-62`). Held: 0 FE (never primed), burning
0/120 (progress 0), recipe none, 100 mB lava kept. Released: plain
120 ticks = **7,680 FE**, tank empty. Inversion expectation: 0 + 64 = 64.

### What was added

- `src/support.rs`: `tick_lava_generator` computes `lava_entries` at the
  saved assembly quality before the gate and gates over them via
  `redstone_gate_entries` (`:2528`); work stays inside
  `assembled && !disabled`. The LAVA readout now passes
  `gate_connected(&entry_ids)` as `redstone_connected` (`:5804`).
- `src/runtime.rs`: `an_extender_offered_control_unit_gates_the_lava_generator`
  (`:8451`) — scan `[extender, redstone]` over the lava generator's two
  bases at quality 2, `gate_connected` true, powered disables, unpowered
  does not, neutral gather → 120 ticks / 64 FE / 7,680 FE. The pure
  composition pre-existed (slice 33 scan + `gate_connected`); the glue
  membership is new, so the test passed on first run and PD2b is the
  fail-capable leg against the old glue. **285 passed** (284 baseline + 1).
- `tools/e2e.sh`: phase **PD2b** (after PD2, re-fitting the extender) +
  header entry and the `SELFTEST_REDSTONE_EXTENDER_LAVA=1` inversion
  branch.
- Test-branch-only adaptations (recorded, never on main): hosted
  `CLONE=${CLONE:-$PWD}`; inverted leg env
  `SELFTEST_REDSTONE_EXTENDER_LAVA=1`; inverted leg `timeout 2400` →
  `9000`.
- Package 0.2.47: **517,784 B**, sha256
  `6629807b18214ce3237605186963b357bd61dc968fd9685072cfa68fa23b4f2c`,
  built twice byte-identical and deployed to the port root.

### Deviations (slice 39)

1. **Slice 38 deviation 1 is closed for the lava generator.**
   Extended-scan gates now cover pulverizer (28), assembler (30/34),
   centrifuge (35), foundry (36), furnace (37), chiller (38) and lava
   (39). **Laser remains fitted-slot.**
2. Route (measured at final gates): `gh-slice.sh route oritech --kind
   full` printed `ROUTE_BACKEND=github` (pipeline order: GitHub Actions
   primary; GH core 89%; ledger 372,611/400,000). Every run of this
   slice is a GitHub Actions run; no Circle pipeline was tried.
3. The first hosted attempt (run 49922701233) failed before any port
   evidence: the ladder stopped at fmt (rustfmt wanted the multiline
   assert) and the e2e aborted at phase A with
   `python3: can't open file '/home/runner/work/tools/parse_info.py'`
   (hosted `CLONE` adaptation missing). Fixed: the assert reformatted in
   the port; the branch adaptation `CLONE=${CLONE:-$PWD}`. The second
   attempt (run 49923742536) was the intended red. The third (run
   49934912300) failed at PD2b on `PROGRESS is '', expected '0'` — the
   lava line parses its burning counter as `BURN`, not `PROGRESS` (a
   test-script field error, not a port defect; the same run's info lines
   already showed the gate holding: 0 FE, tank 100, `redstone disabled`).
   Fixed to `expect BURN 0`. The green run is 49944816503.
4. Standing: `ADDON_USED` skip (slice 27 dev 3), pull-vs-push stale
   controller (slice 28 dev 3), `layeredExtenders` unmodelled, fluid combi
   tally through an extender unread (slice 31 dev 2), comparator modes
   `blocked(no-addon-mode-control)`.

### TDD

| Step | Result | Log |
|---|---|---|
| gate (LANDABLE; fitted gate, readout source, neighbour cell, figures cited) | cited in gate log | `oritech-lavagate/gate.log` |
| hosted red (run 49923742536, head fb38d37, old glue) | ladder green **285 passed**; default e2e **FAIL + EXIT:1** at PD2b (`FAIL: REDSTONE is '', expected 'disabled'`) | mirror `github-actions-probes/oritech/run-49923742536/` (`e2e-human.log`) |
| hosted green (run 49944816503, head 5a52b75, **released 0.2.110 primary**) | ladder green **285 passed**; default **PASS + EXIT:0** with PD2b held/released; inverted `SELFTEST_REDSTONE_EXTENDER_LAVA=1` **FAIL + EXIT:1** | mirror `github-actions-probes/oritech/run-49944816503/` |
| unit | **285 passed**, 0 failed (284 baseline + 1 new pin) | `unit.log` (run 49944816503) |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `fmt.log`, `clippy.log` (run 49944816503) |
| package ×2 (0.2.47) | byte-identical **517,784 B**, sha256 `6629807b…`, version 0.2.47 inside (the pair before the README refresh was 517,782 B `a9d8f045…`, kept) | `lava11-package3.log`, `lava11-package4.log` (evidence/oritech) |
| check + fits | exit 0, `7ec3f5b made for` | `lava11-check-fits.log` (evidence/oritech) |

### In-game verdicts (0.2.47 code, hosted run 49944816503)

```
== PD2b: a powered Control Unit on the extender's east neighbour gates the lava generator ==
  through the extender, powered: burning 0/120 recipe none after 60 ticks, buffer still 0 FE, tank 100 mB, addons redstone+extender, redstone disabled
  signal removed: the same lava burned in exactly 120 ticks for exactly 7680 FE, buffer 7680 (extender and control neutral as fitted)
PASS: … EXIT:0
```
```
SELFTEST_REDSTONE_EXTENDER_LAVA: expecting the extender-offered gated lava generator to have made one tick (this must fail)
FAIL: ENERGY is '0', expected '64'
EXIT:1
```

Upstream-defect check: none in this family. The jar feeds `writeAddons` the
extended scan result (`MachineAddonController.java:273-288`), so gating on
fitted slots was a port gap, not a jar defect; the lava generator's tally
already used the scan since slice 33. No upstream report is warranted.

Visual: headless (offscreen run captures no frames: tools/e2e.sh has no ctl screenshot call, so a visual check is unavailable for this slice; the run had no e2e-shots artifact), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| redstone gate over extended scan, lava generator (extender-offered CU) | tested + pinned | PD2b green in run 49944816503 (held 0 FE / 100 mB / burning 0 / `redstone disabled`; released 120 ticks / 7,680 FE / tank empty / `redstone enabled`); pure pin `an_extender_offered_control_unit_gates_the_lava_generator`; inversion `SELFTEST_REDSTONE_EXTENDER_LAVA=1` `ENERGY is '0', expected '64'` EXIT:1 |
| lava generator readout redstone field over extended membership | tested | PD2b `redstone disabled`/`enabled` parsed in the same run |
| redstone gate over extended scans (laser) | not ported | deviation 1 |
| redstone gate over extended scan, chiller (38) / furnace (37) / foundry (36) / centrifuge (35) / assembler (30, 34) + extender traversal NB1–NB6, OC, PD, MA | tested (unchanged) | NB8, NB7, OC4b, PD1–PD4 and MA3 green in the same run |
| splicer GUI button | not ported | slice 23 deviation 1 (stands) |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.47)

> The lava generator's redstone gate now reads its extended scan: an
> Extender in slot0 with a powered Control Unit on its east neighbour holds
> a 100 mB lava burn at 0 FE, progress 0 and the tank kept (released: the
> same lava burns in exactly 120 ticks for exactly 7,680 FE), and the
> readout's redstone field follows the same membership. Covered by a pure
> derivation test and a dedicated fail-capable inversion (`ENERGY is '0',
> expected '64'`). Package 517,784 B, sha256
> `6629807b18214ce3237605186963b357bd61dc968fd9685072cfa68fa23b4f2c`.

## Next slice

**The redstone gate over the extended scan on the laser arm.** Gap line:
slice 39 deviation 1 (extended-scan gates remain fitted-only on the laser
arm). It fits the tier because it is the same composition over the laser
arm's one slot: extender in that slot (45,100,20), powered Control Unit on
the neighbour cell the extender offers, signal read at the CU cell. The
in-game assertion that would prove it: the arm aimed at a lone stone with
FE primed, held 60 ticks at the same progress and buffer (readout
`redstone+extender`, its redstone field disabled), released to mine the
stone for exactly 1,280 FE (the unfitted baseline) with `SELFTEST_
REDSTONE_EXTENDER_LASER=1` failing EXIT:1 naming the observed FE. Gate
first: whether the laser's gate today reads fitted slots only, its
readout's `redstone_connected` source, and the neighbour cell of its slot.
Absent a part → `blocked(<symbol>)` per part; the splicer GUI button
(slice 23 deviation 1), the hunter-mode cycle
(`blocked(no-hunter-mode-cycle)`), the age-less crop query
(`blocked(no-bonemeal-validity-query)`) and the bio/fuel generator
fallback stand unchanged.

## Slice 40 — the redstone gate over the extended scan on the laser arm (0.2.48, SDK 7ec3f5b)

**Why this family:** the notes tail named it: *"The redstone gate over the extended scan on the
laser arm."* Gap line: slice 39 deviation 1 (*"Laser remains fitted-slot."*) and the 0.2.47 coverage
row `redstone gate over extended scans (laser) | not ported | deviation 1`. It fits the tier because
it is the same machines-shape composition over the arm's one slot, with the arm's own extra
direct-signal path already modelled. Manifest already at the pin (`7ec3f5b`), so no recut. Version
0.2.47 → **0.2.48** (verified unused at the gate: registry `main` head 0.2.45; 0.2.46 and 0.2.47 are
both on open PR #2681, which is unmerged; no 0.2.48 PR, branch or release).

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (a block entity, a tick, a declared container and FE buffer, one
extended addon scan). No renderer, no GUI, no new content.

### The gate (artefact `../_shared/evidence/oritech-lasergate/gate.log`; all three parts expressible, none blocked)

| Part | Verdict | Citation |
|---|---|---|
| (A) today's gate membership | **fitted slots only** | `src/support.rs:3951` `laser_arm_disabled` loops `addon_slots(LASER_ARM).take(MAX_ADDON_SLOTS)`; `addon_slots("oritech:laser_arm_block")` = `[[-1,0,0]]` (`runtime.rs:1343,3406`, asserted `:7449`). The tally already scans extended (slice 33): `laser_gathered` → `laser_entries` (`support.rs:1041,1063`). |
| (B) readout `redstone_connected` source | **fitted-only** | `support.rs` (LASER_ARM arm): `saved.redstone_disabled \|\| connected_addons(...).contains(&Some(REDSTONE_ADDON))` — not the scanned set the furnace/chiller/lava arms pass as `gate_connected(&entry_ids)`. |
| (C) slot and neighbour cell | **expressible** | arm 46,100,20 (PD3 rig, core `machine_core_2` = quality 2) → slot 45,100,20; an extender queues its six neighbours (`runtime.rs:3861`); north 45,100,19 is offered (PD3 in game; pin test `an_extender_in_the_laser_slot_offers_its_north_neighbour`, `runtime.rs:8489`). Control Unit at 45,100,19, signal source 45,100,18 (not adjacent to the arm, so the arm's direct check stays false). |

### What was added

- `src/runtime.rs`: the pure pin `an_extender_offered_control_unit_gates_the_laser_arm` (the PD4b
  rig at quality 2: `laser_scan` names extender+control, `gate_connected` true, powered disables,
  unpowered runs, neutral gather, 128 FE a firing). **It passes first** because the composition
  pre-exists; the honest red is the hosted e2e (below).
- `src/support.rs`: `laser_arm_disabled` now takes the arm's extended-scan entries and reads the
  signal at each redstone entry's own position, feeding `laser_redstone_disables(direct,
  gate_connected(ids), powered)`; both callers (the tick and `fire_lasers`, which re-derives the
  gate) pass their entries. The readout's redstone field is `saved.redstone_disabled ||
  gate_connected(&entry_ids)` — the scanned membership, with the arm's own neighbour signal kept
  because `LaserArmBlock.neighborChanged` disables it with no addon (phase LJ asserts exactly that).
- `tools/e2e.sh`: phase **PD4b** (after PD4: extender at 45,100,20, Control Unit at 45,100,19,
  redstone block at 45,100,18, stone at 46,100,17; held 60 ticks at the same progress and 1,280 FE
  primed, readout `redstone+extender` / `redstone disabled`; released: ten firings mine the stone
  for exactly 1,280 FE), its header entry and the `SELFTEST_REDSTONE_EXTENDER_LASER=1` inversion
  branch, and the PASS line's claim.

### Deviations (slice 40)

1. **Slice 39 deviation 1 is closed.** The laser arm was the last fitted-only redstone gate;
   extended-scan gates now cover pulverizer (28), assembler (30/34), centrifuge (35), foundry (36),
   furnace (37), chiller (38), lava (39) and laser (40).
2. **Branch-only adaptations (recorded, never on main):** `CLONE=${CLONE:-$PWD}` in `tools/e2e.sh`
   (the hosted workspace root IS the port root; the script's `../../..` default pointed outside it),
   and the inverted leg exports exactly `SELFTEST_REDSTONE_EXTENDER_LASER=1` (no generic
   `SELFTEST`, which would fail earlier at the slice-1 phase) with the marker `(this must fail)` and
   a 9000 s timeout.
3. **Two hosted attempts were discarded:** 49965964024 aborted at phase A
   (`python3: can't open file '/home/runner/work/tools/parse_info.py'` — the CLONE default, fixed by
   adaptation 2), and 49986130518 caught a regression of the readout change (dropping
   `saved.redstone_disabled` made phase LJ's direct-signal arm print no redstone field: `REDSTONE
   is '', expected 'disabled'`), fixed by keeping that term OR'd with the scanned membership.
4. **Standing:** `ADDON_USED` skip (slice 27 dev 3), pull-vs-push stale controller (slice 28 dev 3),
   `layeredExtenders` unmodelled, fluid combi tally through an extender unread (slice 31 dev 2),
   comparator modes `blocked(no-addon-mode-control)`.

### TDD

| Step | Result | Log |
|---|---|---|
| gate (A/B/C cited, none blocked) | cited above | `oritech-lasergate/gate.log` |
| hosted red (run 49970022688, head 03c8952, old glue) | ladder green **286 passed** (the pure pin passes first); default e2e **FAIL + EXIT:1** at PD4b (`FAIL: REDSTONE is '', expected 'disabled'`; readout `addons redstone+extender`, no redstone field) | mirror `github-actions-probes/oritech/run-49970022688/` |
| discarded (run 49965964024) | e2e aborted at phase A, `python3: can't open file '/home/runner/work/tools/parse_info.py'` (branch CLONE default) | mirror `run-49965964024/` |
| discarded (run 49986130518) | default e2e FAIL at LJ `REDSTONE is '', expected 'disabled'` (readout lost the direct-signal term) | mirror `run-49986130518/` |
| hosted green (run 49994335201, head 4776dff, released 0.2.110 primary) | ladder green **286 passed**; default **PASS + EXIT:0** with PD4b held/released; inverted `SELFTEST_REDSTONE_EXTENDER_LASER=1` **FAIL + EXIT:1** | mirror `github-actions-probes/oritech/run-49994335201/` |
| unit | **286 passed**, 0 failed (285 baseline + 1 new pin) | `unit.log` (run 49994335201) |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `fmt.log`, `clippy.log` (run 49994335201) |
| package ×2 (0.2.48) | byte-identical **518,200 B**, sha256 `dd5c41eb…`, version 0.2.48 inside | `laser12-package1.log`, `laser12-package2.log` (evidence/oritech) |
| check + fits | exit 0, `7ec3f5b made for` | `laser12-check-fits.log` (evidence/oritech) |

The workflow's package step is the `BUILD_PACKAGE_IF_MISSING` one (false: this harness has no root
`.hmod` precondition), so the delivered package was built by the documented `cargo horizon-mod
build` packaging step (no compile, no slot, the port's own `target/`), twice, as the 0.2.47 slice did.

### In-game verdicts (0.2.48 code, hosted run 49994335201)

```
== PD4b: a powered Control Unit on the extender's north neighbour gates the laser arm ==
  through the extender, powered: progress 58 after 60 ticks, buffer still 1280 FE, addons redstone+extender, redstone disabled
  signal removed: the same stone mined in exactly ten firings for exactly 1280 FE, buffer 0, progress 84 carried (extender and control neutral as fitted)
PASS: … EXIT:0
```
```
SELFTEST_REDSTONE_EXTENDER_LASER: expecting the extender-offered gated laser arm to have spent one firing (this must fail)
FAIL: ENERGY is '1280', expected '1152'
EXIT:1
```

Upstream-defect check: none in this family. The jar feeds `writeAddons` the extended scan result
(`MachineAddonController.java:273-288`), so gating on fitted slots was a port gap, not a jar defect;
the arm's tally already used the scan since slice 33. No upstream report is warranted.

Visual: headless (tools/e2e.sh makes no ctl screenshot call, so the offscreen run cannot capture a frame), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| redstone gate over extended scan, laser arm (extender-offered CU) | tested + pinned | PD4b green in run 49994335201 (held progress 58 / 1,280 FE / `redstone disabled`; released ten firings / exactly 1,280 FE / progress 84 / `redstone enabled`); pure pin `an_extender_offered_control_unit_gates_the_laser_arm`; inversion `SELFTEST_REDSTONE_EXTENDER_LASER=1` `ENERGY is '1280', expected '1152'` EXIT:1 |
| redstone gate over extended scans (all machines) | tested | the laser was the last fitted-only arm (deviation 1 closed); NB8/OC4b/PD2b in run 49944816503 and PD4b here |
| splicer GUI button | not ported | slice 23 deviation 1 (stands) |
| hunter modes `HOSTILE_NEUTRAL`/`ALL`, designator cycle | `blocked(no-hunter-mode-cycle)` | slice 20 deviation 3 stands |
| crop filter, age-less bonemealables and modded crops | `blocked(no-bonemeal-validity-query)` | slice 21 deviation 6 stands |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 stands |
| resource-node worldgen | `blocked(custom-feature-type-not-registered)` | unchanged |
| augment/research stations | `blocked(no-augment-insertion-surface)` | unchanged |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.48)

> The laser arm's redstone gate now reads its extended scan: an Extender in
> its slot with a powered Control Unit on its north neighbour holds the arm
> at the same progress and 1,280 FE for 60 ticks (released: ten firings mine
> the stone for exactly 1,280 FE), and the readout's redstone field follows
> the same membership while keeping the arm's own direct-signal term.
> Covered by a pure derivation test and a dedicated fail-capable inversion
> (`ENERGY is '1280', expected '1152'`). Package 518,200 B, sha256
> `dd5c41ebeb956826c744d4a1b9ace70d4ce0f70afe348fa19ac8613c7b6fa058`.

## Next slice

**The bio/fuel generator family.** Gap line: the slice-1 gap list (*"Not carried: the powered
furnace …, the assembler, atomic forge, foundry, refinery, centrifuge, cooler, the accelerator ring,
the reactor, the augment stations, the jetpack and equipment, the resource-node worldgen and the
ores"*) and the coverage row `recipe:* | not ported | … bio/fuel generators …`. It fits the tier
because it is the generator shape this port already runs (a block entity, a fuel table, a server
tick, a declared FE buffer) over the family's own carried content, item-only or with the tank side
that already exists. Gate first: inventory the jar's bio/fuel generator blocks, their fuels and
recipes (never assume the family's contents from its name), and re-derive the exact numbers. The
in-game assertion that would prove it: place the family's generator, feed the jar's fuel item, and
assert the parsed `/oritech info` line reads the jar's exact `ENERGY` after N ticks (rate × N) and
the exact `BURN`/`MAXBURN` for that fuel, with an unfed control generator at 0, and a
`SELFTEST_BIO=1` inversion expecting one more tick so it exits 1 naming the observed FE. The
splicer GUI button (slice 23 deviation 1), the hunter-mode cycle
(`blocked(no-hunter-mode-cycle)`), the age-less crop query
(`blocked(no-bonemeal-validity-query)`), the comparator modes
(`blocked(no-addon-mode-control)`) and the augment stations
(`blocked(no-augment-insertion-surface)`) stand unchanged.

## Slice 41 — the Bio Generator (0.2.49, SDK 7ec3f5b)

**Why this family:** the notes tail named it: *"The bio/fuel generator family."* Gap line: the
slice-1 gap list (*"Not carried: … bio/fuel generators …"*, FINDINGS.md line 259) and the coverage
row `recipe:* | not ported | … bio/fuel generators …`. It fits the tier because it is the generator
shape this port already runs (a block entity, a fuel table, a server tick, a declared FE buffer)
over the family's own carried content. Manifest already at the pin (`7ec3f5b`), so no recut.
Version 0.2.48 → **0.2.49** (verified unused at the gate: registry `main` head 0.2.45; 0.2.46,
0.2.47 and 0.2.48 are all on open PR #2681, which is unmerged; no 0.2.49 PR, branch or release).

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (a block entity, a tick, a declared container and FE buffer,
one custom recipe type). No renderer, no GUI, no new fluid.

### The gate (artefact `../_shared/evidence/oritech-biogen/gate.log`)

The jar's generator family was inventoried from the artefact, not the name: `BasicGeneratorBlock`
(ported), `LavaGeneratorBlock` (ported, slice 4), `BioGeneratorBlock` + `BioGeneratorEntity`,
`FuelGeneratorBlock` + `FuelGeneratorEntity`, `BigSolarPanelBlock`/`SteamEngineBlock`/
`PassiveGeneratorBlock` (other families), and the reactor fuel port (the reactor's). The two the
tail names are the bio and the fuel generator:

| Part | Verdict | Citation |
|---|---|---|
| (A) generator block + recipe type | **expressible** | `BioGeneratorEntity extends MultiblockGeneratorBlockEntity`; recipe type `oritech:bio_generator`; the port registers the type with a raw serializer and reads the files with its own parser (the pulverizer's route). |
| (B) fuel | **expressible for `rawbio` only** | the jar's `biogen/rawbio.json` takes `#oritech:biomatter`, whose entries are vanilla tags and items (`#minecraft:saplings`, `#minecraft:villager_plantable_seeds`, wheat, kelp, mushrooms…). The other six files name Oritech items this package does not carry (`biomass`, `biomass_block`, `packed_wheat`, `raw_biopolymer`, `solid_biofuel`, `unholy_intelligence`) → recorded, not carried as dead data. |
| (C) buffer + output | **expressible** | API 142 block energy (`bioGeneratorData`: 100,000 / 0 insert / 512 extract) and the ten-target push queue at `level_tick_post` (the lava generator's own pattern). |
| (D) multiblock assembly | **expressible** | one core above the controller (`getCorePositions` (0,1,0)), the furnace/chiller/lava pattern. |
| fuel generator | **not landed** | its 17-core multiblock and its `fuelgen` fuels (`#c:oil`, `#c:diesel`, `#c:turbofuel`, `#c:naphtha`, `oritech:still_heavy_oil`) are uncarried fluids with no in-game source in this package (the refinery/oil chain is a recorded gap) — an inert machine would be a fake. Stays in the gap list. |

### What was added

- `src/runtime.rs`: `BIO_CAPACITY/MAX_EXTRACT/ENERGY_PER_TICK/CORE_OFFSET`, `BIO_OUTPUT_TARGETS`
  (the lava generator's ten), `bio_output_targets`, `bio_energy_usage`, `biogen_ticks`, the
  `BioGenerator` burn state (`room`/`can_fit`/`wants_recipe`/`load_recipe`/`tick`, the lava
  generator's shape), `BioGenRecipe::parse` (one ingredient, empty results allowed, positive
  `time`) and the `addon_slots` entry `[[1,0,0],[1,1,0]]`. Six unit tests, including the jar's
  `rawbio` file verbatim (300 ticks) and the full burn (300 × 64 = 19,200 FE).
- `src/support.rs`: `BIO`/`BIO_TYPE`/`BIO_RECIPE`, the container (one input slot), the 100,000 FE
  buffer, `bio_entries`/`bio_gathered` (extended scan at the saved quality, as every machine has
  since slice 40), `BIO_PROFILE`, `bio_state`/`store_bio`, `find_biogen` (the cached recipe table
  matched by the engine's own ingredient test), `tick_bio_generator` (assembly gate → load one
  recipe and consume one item → one 64 FE burning tick → queue the push), the right-click insert,
  the readout arm and `bio_line`, and the push plan.
- `src/lib.rs`: `BioPart` (block entity, ticks, tick), the block in the declaration loop, the
  block entity type, and the recipe type + raw serializer.
- `tools/carry_content.py` + content: the Bio Generator's texture and block (blockstate, cube
  model, item model, 26.3 item definition, block declaration, self-drop loot, lang, machines tab),
  the carried `oritech:biomatter` tag (the jar's order, only the entries 26.3 resolves) and the
  `biogen/rawbio.json` recipe in 26.3's bare-ingredient form.
- `tools/parse_info.py`: the BIO line pattern (`KIND bio`, `BURN`/`MAXBURN`/`RECIPE`/`INPUT`).
- `tools/e2e.sh`: phases **BG1** (unassembled: sapling kept, 0 FE; stone refused), **BG2** (core
  above assembles; `rawbio` loads, MAXBURN 300, ENERGY = 64 × burned ticks; completion 19,200 FE)
  and **BG3** (assembled, unfed control at 0), the `SELFTEST_BIO=1`/`SELFTEST=bio` inversion, and
  the PASS claim.

### Deviations (slice 41)

1. **The fuel generator is not ported** (see the gate): its fuels are uncarried fluids. Recorded in
   the coverage table, not silently dropped.
2. **Six of the seven biogen recipes are not carried**: they name Oritech items this package does
   not have. The tag and the machine accept anything `#oritech:biomatter` resolves, so a pack with
   those items gives them through the same tag file if it is extended.
3. **The generator's per-tick output follows the generator override exactly**
   (`UpgradableGeneratorBlockEntity.calculateEnergyUsage` = `energyPerTick * (1/speed)`, no
   efficiency), while the burn time keeps it (`time * speed / efficiency`). Observed while doing
   this: the older lava/basic generator addon legs compute the output with the *machine* formula
   (`generator_output(base, speed, efficiency)`, e.g. the lava speed-addon leg's 115 FE a tick).
   Left as delivered (no redo of a verified slice); named in `## Next slice` as an audit candidate.
4. **Harness improvement, not a branch-only patch**: `tools/e2e.sh` now derives `PORT` from the
   script's own location (`dirname $0/..`) instead of a campaign-root assumption, so the same file
   runs locally and in the hosted workspace (where the repo root IS the port root). Earlier slices
   patched this on the branch only (`CLONE=${CLONE:-$PWD}`); this removes the patch.
5. **Branch-only adaptation (recorded, never on main):** the inverted SELFTEST leg's timeout was
   raised 2400 → 9000 s on the test branch, because the full scenario does not reach the last
   phases inside 2400 s (the 0.2.46 and 0.2.48 slices recorded the same).
6. **Standing:** `ADDON_USED` skip (slice 27 dev 3), pull-vs-push stale controller (slice 28 dev
   3), `layeredExtenders` unmodelled, fluid combi tally through an extender unread (slice 31 dev
   2), comparator modes `blocked(no-addon-mode-control)`, the splicer GUI button, the hunter-mode
   cycle, the age-less crop query and the augment stations (see the coverage table).

### TDD

| Step | Result | Log |
|---|---|---|
| gate (A/B/C/D cited, fuel generator recorded not landed) | cited above | `oritech-biogen/gate.log` |
| hosted red (run 50022507659, head 5070bb8, old glue) | ladder green **292 passed** (286 baseline + 6 new pins); default e2e **FAIL + EXIT:1** at BG1 (`FAIL: no fresh /oritech info reply for 8,100,6: {"chat":["[8, 100, 6] is not a mod block entity.", ...]}`) | mirror `github-actions-probes/oritech/run-50022507659/` |
| hosted attempt 2 (run 50036703993, head defcc46, selftest_name=bio) | ladder red on a **test-side guard**: `every_carried_recipe_type_is_registered_by_the_mod` did not list `BIO_RECIPE` (`oritech:bio_generator is carried but this port neither parses nor registers it`), fixed by adding it to the test's two lists; default e2e **PASS + EXIT:0** with BG1–BG3; inverted leg never reached BG2 in 3 × 2400 s attempts (the full scenario is longer), so the branch's inverted timeout was raised to 9000 s | mirror `github-actions-probes/oritech/run-50036703993/` |
| hosted green (run 50075906437, head 582c2bd, selftest_name=bio, released 0.2.110 primary) | ladder green **292 passed**, fmt EXIT:0, clippy EXIT:0; default **PASS + EXIT:0** with BG1–BG3; inverted `SELFTEST=bio` **FAIL + EXIT:1** (`... buffer should hold 19264, not 19200`) | mirror `github-actions-probes/oritech/run-50075906437/` |
| unit | **292 passed**, 0 failed (286 baseline + 6 new pins) | `biogen-unit.log` (run 50075906437) |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `biogen-fmt.log`, `biogen-clippy.log` (run 50075906437) |
| package ×2 (0.2.49) | hosted, byte-identical **525,194 B**, sha256 `e8536e38…`, version 0.2.49 inside, no `Cargo.lock`, 562 entries; deployed by the mirror | `package-{build,2}.log`, `package-deployed.txt` (run 50075906437) |
| check + fits | EXIT:0, `7ec3f5b made for` | `biogen-package-check.log`, `biogen-package-fits.log` |

### In-game verdicts (0.2.49 code, hosted run 50075906437)

```
== BG1: an unassembled bio generator holds its sapling and makes no FE ==
  unassembled, sapling in: still 0 FE, burn 0, input minecraft:oak_sapling x1
== BG2: the core above assembles it; the sapling burns 300 ticks at exactly 64 FE each ==
  assembled: core oritech:machine_core_2 quality 2, burning 252/300: 48 ticks made exactly 3072 FE
  one sapling burn: exactly 19200 FE in the buffer, no recipe left
== BG3: an assembled, unfed bio generator makes no FE (the control) ==
  assembled with no fuel: 0 FE after 200 ticks, burn 0, input empty
PASS: … EXIT:0
```
```
SELFTEST_BIO: expecting one more tick's FE than the burn makes (selftest: must fail)
FAIL: a 300-tick sapling burn makes exactly 19200 FE, so the buffer should hold 19264, not 19200
EXIT:1
```

Upstream-defect check: none in this family. The jar reads the burn from its recipe table
(`UpgradableGeneratorBlockEntity.tryConsumeInput` → `getRecipe()`), so the port matches it; no
upstream report is warranted.

Visual: headless (tools/e2e.sh makes no ctl screenshot call, so the offscreen run cannot capture a frame), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| bio generator (block, entity, 100,000 FE buffer, ten-target push, one core above) | tested | BG1/BG2/BG3 in run 50075906437; unit pins in `runtime.rs` |
| `oritech:biogen/rawbio` fuel (`#oritech:biomatter`, 300 ticks) | tested | BG2: MAXBURN 300, ENERGY = 64 × burned ticks (48 ticks → exactly 3,072 FE), completion 19,200 FE |
| the other six biogen recipes | not ported | their items are not carried (deviation 2) |
| fuel generator (17-core multiblock, fluid fuels) | not ported | uncarried fluids, no in-game source (gate) |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.49)

> The Bio Generator now burns the jar's own `oritech:bio_generator` table: a
> controller with a machine core above it takes one oak sapling (through the
> carried `#oritech:biomatter` tag) and burns it for exactly 300 ticks at
> exactly 64 FE a tick into a 100,000 FE buffer that pushes to the ten targets
> the lava generator uses, while an unfed one makes nothing. Covered by six unit
> pins and a fail-capable in-game phase with its inversion. Package 525,194 B,
> sha256 `e8536e3884bd86290aa845423d1ebdcfe6f439b3c3d5c02100923fc78bea25b1`.

## Next slice

**The ore-processing dust chain.** Gap line: slice-1 deviation 6 (*"117 of the 124 pulverizer
recipes are not carried: they name Oritech dusts/clumps/gems (the ore-processing chain) that this
slice does not add"*) and the coverage row `recipe:* | not ported`. It fits the tier because the
machines are already running (pulverizer, centrifuge, foundry, forge) and the work is the jar's
own dust/clump/gem items plus the recipes that then resolve — no new machine shape. Gate first:
inventory the jar's dust/clump/gem items and textures, which pulverizer/centrifuge/grinder files
resolve once they are carried, and whether `PulverizerBlockEntity.combineSmallDusts`'s crafting
lookup has a surface here (else that part is `blocked(<symbol>)`). The in-game assertion that
would prove it: carry one complete branch, feed one carried ore to the pulverizer and assert the
parsed `/oritech info` line reads the dust in `out0` after exactly the file's `time` at 32 FE a
tick, then smelt that dust back into its ingot in the powered furnace for the exact FE, and
combine nine small dusts into one dust in a real crafting table. The fuel generator (uncarried
fluids), the splicer GUI button, the hunter-mode cycle, the age-less crop query, the comparator
modes and the augment stations stand unchanged.

## Slice 42 - the ore-processing dust chain (0.2.50, SDK 7ec3f5b)

**Why this family:** the notes tail named it: *"The ore-processing dust chain."* Gap line: slice-1
deviation 6 (*"117 of the 124 pulverizer recipes are not carried: they name Oritech dusts/clumps/gems
(the ore-processing chain) that this slice does not add"*) and the coverage row
`recipe:* | not ported`. It fits the tier because the machines already run (the pulverizer and the
powered furnace) and the work is the jar's own dust items plus the recipes that resolve once they are
carried - no new machine shape. Manifest already at the pin (`7ec3f5b`), so no recut. Version
0.2.49 -> **0.2.50** (verified unused at the gate: registry `main` head 0.2.45; PR #2681 is OPEN,
`Update oritech 0.2.49`, head `submit/oritech-0.2.46`, `mergedAt` null, carrying 0.2.46-0.2.49; no
0.2.50 release, tag, branch or PR).

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (the pulverizer's two output slots get their first carried
two-result recipes; the smelting table and the crafting table carry the rest). No renderer, no GUI,
no new block.

### The gate (artefact `../_shared/evidence/oritech-dustchain/gate.log`)

| Part | Verdict | Citation |
|---|---|---|
| jar re-derived | **matches** | `oritech-neoforge-1.21.1-1.2.13.jar`, sha256 `32600bf5b08fcf6d4a49e557f90ee45b238098170777872c8919d9fdb0a1b828` (5,184 entries) |
| dust/clump/gem inventory | **measured** | 15 dusts, 7 small dusts, 5 clumps + 5 small clumps, 6 gems, 3 nuggets, each with its own model and texture |
| pulverizer resolution | **17 new** | with the dust items carried and `c:raw_materials/*` / `c:nuggets/*` declared: `ore/{iron,copper,gold}`, `raw/{iron,copper,gold,nickel,platinum}`, `dust/{iron,copper,gold,nickel}`, `smalldust/{iron,copper,gold,nickel,platinum}` (25 of 124 in total with the 8 already carried) |
| smelting / crafting | **9 + 5** | dust -> ingot, small dust -> nugget; shapeless 9 small -> 1 dust |
| clump -> gem branch | **not this slice** | needs `c:clumps/*`, the gems and the centrifuge table; recorded |

### What was added

- Content (`tools/carry_content.py`): 13 items in `ITEMS` (five dusts, five small dusts, three
  nuggets), 31 files in `REWRITTEN_RECIPES` (17 pulverizer, 9 smelting, 5 shapeless crafting) and 10
  tags in `CONVENTION_TAGS` (`c:raw_materials/*`, `c:nuggets/*`). `--check` -> `645 files, 0 differ`.
- `src/runtime.rs`: `the_pulverizer_parser_reads_the_jars_raw_iron_file_as_two_results` (`:9312`) and
  `the_dust_smelting_file_is_one_ingot_at_the_fast_furnaces_rate` (`:9361`). **Both passed on first
  run** - the parser already accepts 1-2 results and the smelting shape; the change this slice makes
  is data, so the honest red is the hosted e2e (below), not a faked unit red.
- `src/support.rs`: the carried-vanilla-recipe count pin 23 -> **37** (26 crafting + 11 smelting,
  `:8548`).
- `tools/craft_check.py`: the five 9-small -> 1-dust cases (`SMALL_DUSTS`, `:149`) and the 8-small
  differential (`:367`).
- `tools/e2e.sh`: phases **OD1-OD5** (the iron chain, the fifteen other pulverizer dust recipes, the
  eight other smelting recipes), the `SELFTEST=dust` branch, `clear_out` (the slot-clear read-back),
  the arena's z extent to z=34 (the rig sits at z=30) and the control leg's `oritech:iron_dust`.

### Deviations (slice 42)

1. **The clump -> gem centrifuge branch is not carried.** Its recipes take `#c:clumps/*` and make
   the gems, which smelt into ingots; the gems and clumps are jar items with no carried consumer
   yet. Also not carried: `dust/steel`, `dust/electrum`, `dust/platinum` (no platinum ingot is
   carried), the uranium/plutonium dusts and the `c:dusts/*` tags nothing here reads. The coverage
   table has the summary.
2. **`PulverizerBlockEntity.combineSmallDusts` is not ported**: the pulverizer's automatic 9-to-1
   combine needs a crafting-grid match the pin does not offer a mod. The same combine is the jar's
   crafting recipe, carried and proven in a real table (AM's five cases).
3. Standing: the fuel generator (uncarried fluids), the splicer GUI button (slice 23), the
   hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop query
   (`blocked(no-bonemeal-validity-query)`), the comparator modes (`blocked(no-addon-mode-control)`)
   and the augment stations (`blocked(no-augment-insertion-surface)`).

### TDD

| Step | Result | Log |
|---|---|---|
| gate (inventory, 17/9/5 resolution, per-part verdicts) | cited above | `oritech-dustchain/gate.log` |
| hosted red (run 50118420794, head dd1f863, old content) | ladder **294 passed**; default e2e **FAIL + EXIT:1** at OD1 (`FAIL: INPUT is 'empty', expected 'minecraft:iron_ore x1'`) | mirror `github-actions-probes/oritech/run-50118420794/` |
| hosted attempt (run 50135374743, head d792e2f) | ladder **294 passed**; default e2e **FAIL + EXIT:1** at OD1 (`FAIL: OUT1 is 'empty', expected 'oritech:raw_nickel x1'`) - a test-script error: the pulverizer's `ore/iron` has one result (the grinder's is the two-result file); fixed | mirror `github-actions-probes/oritech/run-50135374743/` |
| hosted green (run 50161757328, head c83e328, released 0.2.110 primary) | ladder **294 passed**, fmt EXIT:0, clippy EXIT:0; default **PASS + EXIT:0**; inverted `SELFTEST=dust` **FAIL + EXIT:1** | mirror `github-actions-probes/oritech/run-50161757328/` |
| unit | **294 passed**, 0 failed (292 baseline + 2 new pins) | `unit.log` (run 50161757328) |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `fmt.log`, `clippy.log` (run 50161757328) |
| package x2 (0.2.50) | hosted, byte-identical **569,378 B**, sha256 `3e4306db…cc04`, `BUILD_CMP=identical`, 655 entries, version 0.2.50 inside, no `Cargo.lock` | `package-manifest.txt` (run 50161757328) |
| package x2 (0.2.50, final tree) | hosted after the README sync, byte-identical **569,973 B**, sha256 `7ca45d40…5610c`, `BUILD_CMP=identical`, 655 entries, version 0.2.50 inside, no `Cargo.lock`; `verify-sdk-package.py` `1/1 package(s) verified` (`package matches the tree` green) | `package-manifest.txt` (run 50193981001) |
| hosted re-run after the README sync (run 50193981001, head eead867) | ladder **294 passed**, fmt EXIT:0, clippy EXIT:0; default **PASS + EXIT:0**; inverted `SELFTEST=dust` **FAIL + EXIT:1** (`FAIL: ENERGY is '0', expected '32'`) | mirror `github-actions-probes/oritech/run-50193981001/` |
| check + fits | EXIT:0, `7ec3f5b made for` | `package-check.log`, `package-fits.log` |

### In-game verdicts (0.2.50 code, hosted run 50161757328)

```
  oritech:pulverizer/ore/iron: iron ore -> minecraft:raw_iron x2 for exactly 3200 FE
  oritech:pulverizer/raw/iron: raw iron -> oritech:iron_dust x1 + oritech:small_iron_dust x3 for exactly 3200 FE
  the 200-tick smelting recipe at the 0.5 speed: 100 ticks, minecraft:iron_ingot x1 for exactly 3200 FE
  minecraft:copper_ore -> minecraft:raw_copper x2 (out1 empty) for exactly 3200 FE
  minecraft:gold_ore -> minecraft:raw_gold x2 (out1 empty) for exactly 3200 FE
  minecraft:raw_copper -> oritech:copper_dust x1 (out1 oritech:small_copper_dust x3) for exactly 3200 FE
  minecraft:raw_gold -> oritech:gold_dust x1 (out1 oritech:small_gold_dust x3) for exactly 3200 FE
  oritech:raw_nickel -> oritech:nickel_dust x1 (out1 oritech:small_nickel_dust x3) for exactly 3200 FE
  oritech:raw_platinum -> oritech:platinum_dust x1 (out1 oritech:small_platinum_dust x3) for exactly 4800 FE
  minecraft:iron_ingot -> oritech:iron_dust x1 (out1 empty) for exactly 3200 FE
  minecraft:copper_ingot -> oritech:copper_dust x1 (out1 empty) for exactly 3200 FE
  minecraft:gold_ingot -> oritech:gold_dust x1 (out1 empty) for exactly 3200 FE
  oritech:nickel_ingot -> oritech:nickel_dust x1 (out1 empty) for exactly 3200 FE
  minecraft:iron_nugget -> oritech:small_iron_dust x1 (out1 empty) for exactly 3200 FE
  oritech:copper_nugget -> oritech:small_copper_dust x1 (out1 empty) for exactly 3200 FE
  minecraft:gold_nugget -> oritech:small_gold_dust x1 (out1 empty) for exactly 3200 FE
  oritech:nickel_nugget -> oritech:small_nickel_dust x1 (out1 empty) for exactly 3200 FE
  oritech:platinum_nugget -> oritech:small_platinum_dust x1 (out1 empty) for exactly 3200 FE
  oritech:copper_dust -> minecraft:copper_ingot x1 for exactly 3200 FE
  oritech:gold_dust -> minecraft:gold_ingot x1 for exactly 3200 FE
  oritech:nickel_dust -> oritech:nickel_ingot x1 for exactly 3200 FE
  oritech:small_iron_dust -> minecraft:iron_nugget x1 for exactly 800 FE
  oritech:small_copper_dust -> oritech:copper_nugget x1 for exactly 800 FE
  oritech:small_gold_dust -> minecraft:gold_nugget x1 for exactly 800 FE
  oritech:small_nickel_dust -> oritech:nickel_nugget x1 for exactly 800 FE
  oritech:small_platinum_dust -> oritech:platinum_nugget x1 for exactly 800 FE
  recipe PASS: all 26 carried recipes crafted in a real table with their declared output id and count, every ingredient consumed, and the generator's grid one nickel short crafting nothing
PASS: … and nine small iron dusts crafting one iron dust in a real table while eight craft nothing
EXIT:0
```
```
  SELFTEST_DUST: expecting one more tick's FE than the craft spends (selftest: must fail)
FAIL: ENERGY is '0', expected '32'
EXIT:1
```

The dust claims are fail-capable four ways: each machine is primed with exactly
`time x 32 FE` (a slower one starves unfinished, a faster one leaves FE), the two-result
recipes assert BOTH output slots, the 9-to-1 combine has the 8-small differential, and
`SELFTEST=dust` inverts OD2's spend and exits 1.

Upstream-defect check: none found. The one mismatch (OD1 expecting a second result the pulverizer's
`ore/iron` does not declare - the grinder's file is the two-result one) was this port's harness
error, fixed in `tools/e2e.sh`; no upstream report is warranted.

Visual: headless (tools/e2e.sh makes no ctl screenshot call, so the offscreen run cannot capture a frame; the run had no e2e-shots artifact), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04); single backend: no other backend tried

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:iron_dust`, `oritech:small_iron_dust` | tested | OD2 (3,200 FE), OD4 (dust/iron from an ingot; smalldust from a nugget), OD5 (smelting both), AM (9 -> 1, 8 -> nothing) |
| `oritech:{copper,gold,nickel,platinum}_dust` and their small forms | tested | OD4 (from raw, ingot or nugget), OD5 (smelting), AM (9 -> 1) |
| `oritech:{copper,nickel,platinum}_nugget` | tested | OD5: each is its small dust's smelt result |
| `recipe:oritech:pulverizer` dust branch | tested | OD1/OD2/OD4: 17 carried recipes, each with its declared out0/out1 and input consumed |
| `oritech:{clump,small_clump,gem}` family | not ported | the clump -> gem centrifuge branch needs `c:clumps/*` and the gems (deviation 1) |
| `combineSmallDusts` (the pulverizer's automatic combine) | not ported | no crafting-grid match surface for a mod; the crafting recipe is tested instead (deviation 2) |
| the remaining 99 pulverizer files | not ported | they need clumps/gems, another mod's items or `c:` tags this pack has no item for |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.50)

> The ore-processing dust chain: the five metals' dusts, small dusts and nuggets
> are carried with the jar's own models and textures, and so are the recipes that
> then resolve - an ore pulverizes into raw ores, a raw ore into one dust plus
> three small dust, an ingot or a nugget into its dust; a dust smelts back into
> its ingot and a small dust into its nugget; and nine small dusts craft one
> dust in a table (eight craft nothing). Every `c:raw_materials/*` and
> `c:nuggets/*` tag the recipes name is declared. Covered by two parser pins and
> fail-capable in-game phases with an inversion (`ENERGY is '0', expected '32'`).
> Package 569,973 B, sha256 `7ca45d408dd60925c1c70a1aba69411b988f2a7cbd2d1d7720561f8d6bc5610c` (the final
> README-synced rebuild, run 50193981001; the first 0.2.50 package was 569,378 B, `3e4306db…cc04`,
> run 50161757328).

## Next slice

**The clump -> gem centrifuge branch.** Gap line: slice 42's coverage row
`oritech:{clump,small_clump,gem} family | not ported | the clump -> gem centrifuge branch needs
c:clumps/* and the gems (deviation 1)`. It fits the tier because the centrifuge already runs (slice
9) and the work is the jar's clump/small-clump/gem items plus the `oritech:centrifuge` files that
then resolve (`clump/iron` is `#c:clumps/iron` -> `iron_gem x1` + `small_nickel_dust x3` in 100
ticks at 64 FE). Gate first: which centrifuge files resolve once the clump items are carried and
`c:clumps/*` is declared, and whether the gems' smelting files resolve. The in-game assertion that
would prove it: assemble a centrifuge with a core above it, feed one carried clump, prime exactly
6,400 FE, and assert the parsed `/oritech info` line reads the gem in `out0` after exactly 100
ticks with the buffer at 0, then smelt that gem into its ingot in the powered furnace for exactly
3,200 FE, with an 8-small-clump grid crafting nothing and `SELFTEST=gem` failing EXIT:1 naming the
observed FE. The fuel generator (uncarried fluids), the splicer GUI button, the hunter-mode cycle,
the age-less crop query, the comparator modes and the augment stations stand unchanged.

## Slice 43 - the clump -> gem centrifuge branch (0.2.51, SDK 7ec3f5b)

**Why this family:** the notes tail named it: *"The clump -> gem centrifuge branch."* Gap line: slice
42's coverage row `oritech:{clump,small_clump,gem} family | not ported | the clump -> gem centrifuge
branch needs c:clumps/* and the gems (deviation 1)`. It fits the tier because the centrifuge and the
powered furnace already run (slices 9 and 2) and the work is the jar's clump/small-clump/gem items,
the `c:clumps/*` tags and the recipes that then resolve - no new machine, no new hook. Manifest
already at the pin (`7ec3f5b`), so no recut. Version 0.2.50 -> **0.2.51** (verified unused at the gate:
registry `main` head was 0.2.50 - the entry carries our published package - and no open
`submit/oritech-*` PR; no 0.2.51 release, tag, branch or PR).

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (the centrifuge's item table gets five more files, the smelting
table four; the crafting table five). No renderer, no GUI, no new block.

### The gate (artefact `../_shared/evidence/oritech-clumpgem/gate.log`)

Jar re-derived: `oritech-neoforge-1.21.1-1.2.13.jar`, sha256 `32600bf5…1b828` (5,184 entries).
Every branch item has its jar model and texture (16: five clumps, five small clumps, five gems and
fluxite).

| Part | Verdict | Citation |
|---|---|---|
| centrifuge item clump files | **5 resolve** | `centrifuge/clump/{iron,copper,gold,nickel,platinum}`: all results are carried (gems, small dusts, fluxite) once `c:clumps/*` is declared |
| `c:clumps/*` tags | **5 carried** | the jar's files name `oritech:<metal>_clump` plus `create:crushed_raw_*` (`required: false`, create absent); only the Oritech member is written |
| gem smelting files | **4 resolve** | iron/copper/gold -> vanilla ingots, nickel -> `oritech:nickel_ingot`; platinum's result `oritech:platinum_ingot` is absent -> **not carried** |
| clump crafting files | **5 resolve** | shapeless 9 small clump -> 1 clump |
| fluxite | **carried** | the platinum clump's second result |
| fluid clump files | **not this slice** | `centrifuge/fluid/clump/*` (5): the fluid table's clump branch; the Fluid Addon family is proven by `fluid/clay` |
| foundry gem files | **not this slice** | `foundry/alloy/gem/{iron,copper,gold,nickel}` (4) resolve with the foundry ported - a foundry family |
| atomic forge gem files | **not this slice** | `atomicforge/dust/*` (5) need two fluxite each |
| `uranium_gem` | **not carried** | the jar's `c:clumps/uranium` is create-only: nothing here makes it |

### What was added

- Content (`tools/carry_content.py`): 16 items in `ITEMS` (5 clumps, 5 small clumps, 5 gems,
  fluxite), 14 files in `REWRITTEN_RECIPES` (5 centrifuge, 5 clump crafting, 4 gem smelting) and
  5 tags in `CONVENTION_TAGS` (`c:clumps/*`). `--check` -> `728 files, 0 differ` (was 645).
- `src/runtime.rs`: `the_centrifuge_parses_the_jars_iron_clump_recipe` (the tag ingredient, two
  results, 100 ticks), `a_clump_centrifuge_run_spends_exactly_6400_fe` and
  `the_platinum_clump_file_is_150_ticks_for_exactly_9600_fe`. **All three passed first** - the
  parser already accepts tags and two results; the change this slice makes is data, so the honest
  red is the hosted ladder's count pins (below), not a faked unit red.
- `src/support.rs`: the carried-recipe count pin 37 -> **46** (31 crafting + 15 smelting) and the
  centrifuge pin 2 -> **7**, with the iron clump file's tag ingredient and results asserted.
- `tools/craft_check.py`: the five 9-small -> 1-clump cases (`SMALL_CLUMPS`) and the 8-small
  differential.
- `tools/e2e.sh`: `clump_case` (an assembled centrifuge per carried clump file) and the phases
  **GA** (the five clumps: 6,400 FE each, platinum 9,600), **GB** (iron gem -> iron ingot in the
  powered furnace, 3,200 FE) and **GC** (the other three gem smelting files), the
  `SELFTEST=gem`/`SELFTEST_GEM=1` inversion, and the PASS line's claim.

### Deviations (slice 43)

1. **The platinum gem's smelting file is not carried**: its result `oritech:platinum_ingot` is not
   in this package. The platinum gem itself is carried (the platinum clump's result).
2. **The phase labels GA/GB/GC repeat the Fragment Forge's**: the log therefore has two `== GA:`
   lines (mine says `one carried clump per centrifuge file...`, the forge's
   `an unassembled Fragment Forge...`). Kept as run, not renamed after the evidence.
3. **`Cargo.toml`'s package version stays 0.2.32**: the mod's version is `horizon-mod.toml`'s (the
   file's own comment), as every earlier slice left it.
4. Standing: the fuel generator (uncarried fluids), the splicer GUI button (slice 23), the
   hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop query
   (`blocked(no-bonemeal-validity-query)`), the comparator modes (`blocked(no-addon-mode-control)`)
   and the augment stations (`blocked(no-augment-insertion-surface)`).

### TDD

| Step | Result | Log |
|---|---|---|
| gate (inventory, per-part verdicts) | cited above | `oritech-clumpgem/gate.log` |
| dispatch 1 (run 50273357888, sengi runner) | **discarded: queued four hours with no runner**; cancelled, re-dispatched on GitHub-hosted | - |
| hosted red (run 50312702377, head 67760c9, old content) | fmt EXIT:0; **297 tests: 295 passed, 2 failed** - exactly the two count pins (`every_carried_centrifuge_recipe...`: 2 found, expected 7; `the_carried_recipes...`: 37 found, expected 46); e2e **skipped** by the `needs: ladder` gate | mirror `github-actions-probes/oritech/run-50312702377/` |
| hosted attempt (run 50313471130, head 2f1653a) | **fmt EXIT:1** only: rustfmt wants `clump["ingredients"][0], "#c:clumps/iron",` on one line | mirror `run-50313471130/` |
| hosted green (run 50314210111, head 769c2f3, ubuntu-24.04, selftest_name=gem) | ladder success; fmt EXIT:0, clippy EXIT:0, **297 passed**; default e2e **PASS + EXIT:0**; inverted `SELFTEST=gem` **FAIL + EXIT:1** (`FAIL: ENERGY is '0', expected '64'`) | mirror `github-actions-probes/oritech/run-50314210111/` |
| unit | **297 passed**, 0 failed (294 baseline + 3 new pins) | `unit.log` (run 50314210111) |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `fmt.log`, `clippy.log` (run 50314210111) |
| package x2 (0.2.51) | hosted, byte-identical **613,116 B**, sha256 `f38c867b…9d3595`, `BUILD_CMP=identical`, version 0.2.51 inside, no `Cargo.lock`; deployed by the mirror | `package-manifest.txt`, `package-deployed.txt` (run 50314210111) |
| check + fits | EXIT:0, `7ec3f5b made for` | `package-check.log`, `package-fits.log` |

### In-game verdicts (0.2.51 code, hosted run 50314210111)

```
== GA: one carried clump per centrifuge file makes its gem and byproduct, exact FE ==
  oritech:iron_clump -> oritech:iron_gem x1 + oritech:small_nickel_dust x3 in exactly 100 ticks for exactly 6400 FE
  oritech:copper_clump -> oritech:copper_gem x1 + oritech:small_gold_dust x3 in exactly 100 ticks for exactly 6400 FE
  oritech:gold_clump -> oritech:gold_gem x1 + oritech:small_copper_dust x3 in exactly 100 ticks for exactly 6400 FE
  oritech:nickel_clump -> oritech:nickel_gem x1 + oritech:small_platinum_dust x2 in exactly 100 ticks for exactly 6400 FE
  oritech:platinum_clump -> oritech:platinum_gem x1 + oritech:fluxite x1 in exactly 150 ticks for exactly 9600 FE
== GB: the iron gem smelts into an iron ingot in the powered furnace for exactly 3,200 FE ==
  oritech:iron_gem -> minecraft:iron_ingot x1 in exactly 100 ticks for exactly 3200 FE
== GC: every other carried gem smelting file runs in the same furnace ==
  oritech:copper_gem -> minecraft:copper_ingot x1 for exactly 3200 FE
  oritech:gold_gem -> minecraft:gold_ingot x1 for exactly 3200 FE
  oritech:nickel_gem -> oritech:nickel_ingot x1 for exactly 3200 FE
iron clump: 9 small iron clumps -> {"count": 1, "item": "oritech:iron_clump", "slot": 200}
eight small iron clumps -> {"item": null, "slot": 200}
recipe PASS: all 31 carried recipes crafted in a real table with their declared output id and count, every ingredient consumed, and the generator's grid one nickel short crafting nothing
PASS: … EXIT:0
```
```
SELFTEST_GEM: expecting one more tick's FE than the craft spends (selftest: must fail)
FAIL: ENERGY is '0', expected '64'
EXIT:1
```

The clump claims are fail-capable three ways: each centrifuge is primed with exactly
`ticks x 64 FE` (a slower machine starves unfinished, a faster one leaves FE), both output slots
are asserted against the jar's file, and `SELFTEST=gem` inverts GA's buffer expectation and
exits 1.

Upstream-defect check: none found. The jar's files are internally consistent (every centrifuge
result is a real item; the tags name the clumps their recipes expect), so no upstream report is
warranted.

Visual: headless (tools/e2e.sh makes no ctl screenshot call, so the offscreen run cannot capture a frame; the run had no e2e-shots artifact), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full override=--backend; route said sengi); first tried sengi -> failed: queued 4h with no runner (run 50273357888 cancelled); fallback github

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:iron_clump`, `small_iron_clump`, `iron_gem` | tested | GA (6,400 FE), GB (gem -> ingot, 3,200 FE), AM (9 -> 1; 8 -> nothing) |
| `oritech:{copper,gold,nickel,platinum}_{clump,gem}` and their small clumps | tested | GA (6,400; 6,400; 6,400; 9,600), GC (copper/gold/nickel gem smelting), AM (9 -> 1 each) |
| `oritech:fluxite` | tested | GA platinum case: out1 `oritech:fluxite x1` |
| `c:clumps/*` tags | tested | the five GA centrifuge legs resolve through them |
| `recipe:oritech:centrifuge` clump branch | tested | GA: five item files, each with its declared out0/out1 and input consumed |
| platinum gem smelting | not ported | result `oritech:platinum_ingot` absent (deviation 1) |
| `centrifuge/fluid/clump/*` (5) | not ported | the fluid table's clump branch (gate) |
| `foundry/alloy/gem/*` (4 resolve) | not ported | a foundry family (gate); named in `## Next slice` |
| `atomicforge/dust/*` (5) | not ported | two fluxite each (gate) |
| `uranium_gem` | not ported | no oritech member of `c:clumps/uranium` (gate) |
| the remaining 99 pulverizer files | not ported | unchanged (slice 42) |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.51)

> The clump -> gem centrifuge branch: the five metals' clumps, small clumps and
> gems (plus fluxite) are carried with the jar's own models and textures, and
> so are the `c:clumps/*` tags and the recipes that then resolve - a clump in
> the centrifuge becomes its gem and a byproduct (iron -> iron gem + three
> small nickel dust in exactly 100 ticks for exactly 6,400 FE, platinum in 150
> ticks for 9,600), a gem smelts back into its ingot in the powered furnace for
> exactly 3,200 FE, and nine small clumps craft one clump in a table (eight
> craft nothing). Covered by three parser/math pins and fail-capable in-game
> phases with an inversion (`ENERGY is '0', expected '64'`). Package 613,116 B,
> sha256 `f38c867ba18add711b8989b0776c5c344a52457d55b8fa19eb37b69f3a9d3595`.

## Next slice

**The foundry's gem alloys.** Gap line: the slice-43 gate (*"foundry gem files |
not this slice | `foundry/alloy/gem/{iron,copper,gold,nickel}` (4) resolve with
the foundry ported - a foundry family"*) and the coverage row
`foundry/alloy/gem/* (4 resolve) | not ported`. It fits the tier because the
foundry already runs (slice 10) and the gems are now carried: the work is four
jar files that turn two gems into three ingots in 80 ticks at 128 FE. The
in-game assertion that would prove it: assemble a foundry with three cores,
feed two iron gems, prime exactly 10,240 FE, and assert the parsed
`/oritech info` line reads `minecraft:iron_ingot x3` in `out0` after exactly
80 ticks with the buffer at 0 and both inputs emptied, then the copper, gold
and nickel files the same way, with a one-gem control making nothing and
`SELFTEST=gemalloy` failing EXIT:1 naming the observed FE. The platinum gem
file waits on `oritech:platinum_ingot` (slice 43 deviation 1), and the
fuel generator, the splicer GUI button, the hunter-mode cycle, the age-less
crop query, the comparator modes and the augment stations stand unchanged.

## Slice 44 - the foundry's gem alloys (0.2.52, SDK 7ec3f5b)

**Why this family:** the notes tail named it: *"The foundry's gem alloys."* Gap line: slice 43's
coverage row `foundry/alloy/gem/* (4 resolve) | not ported | a foundry family (gate)` and its gate
line `foundry gem files | not this slice | foundry/alloy/gem/{iron,copper,gold,nickel} (4) resolve
with the foundry ported - a foundry family`. It fits the tier because the foundry already runs
(slice 10) and the gems are carried (slice 43): four data files, no new machine, no new hook.
Manifest already at the pin (`7ec3f5b`), so no recut. Version 0.2.51 -> **0.2.52** (verified unused
at the gate: registry `main` head was 0.2.50, no open `submit/oritech-*` PR; 0.2.51 is delivered but
unpublished, and no 0.2.52 release, tag, branch or PR exists).

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (the foundry's `oritech:foundry` table gets four more files).
No renderer, no GUI, no new block.

### The gate (artefact `../_shared/evidence/oritech-gemalloy/gate.log`)

Jar re-derived: `oritech-neoforge-1.21.1-1.2.13.jar`, sha256 `32600bf5…1b828` (5,184 entries).

| Part | Verdict | Citation |
|---|---|---|
| `foundry/alloy/gem/iron.json` | **resolves** | 2 x `oritech:iron_gem` -> `minecraft:iron_ingot x3`, 80 ticks |
| `foundry/alloy/gem/copper.json` | **resolves** | 2 x `oritech:copper_gem` -> `minecraft:copper_ingot x3`, 80 ticks |
| `foundry/alloy/gem/gold.json` | **resolves** | 2 x `oritech:gold_gem` -> `minecraft:gold_ingot x3`, 80 ticks |
| `foundry/alloy/gem/nickel.json` | **resolves** | 2 x `oritech:nickel_gem` -> `oritech:nickel_ingot x3`, 80 ticks |
| `foundry/alloy/gem/platinum.json` | **not carried** | result `oritech:platinum_ingot` is absent from this package (slice 43 deviation 1) |
| the gems | **carried** | slice 43's items, each with its 26.3 definition and declaration |
| `oritech:nickel_ingot` | **carried** | slice 7's item chain |

Energy: 80 ticks x 128 FE a tick (`foundryData`) = exactly **10,240 FE**, no addon.

### What was added

- Content (`tools/carry_content.py`): four files in `REWRITTEN_RECIPES`
  (`foundry/alloy/gem/{iron,copper,gold,nickel}.json`) in the bare-ingredient form 26.3 loads.
  `--check` -> `732 files, 0 differ` (was 728).
- `src/support.rs`: the carried foundry count pin 4 -> **8** and, for
  `foundry/alloy/gem/iron.json`, its two `oritech:iron_gem` ingredients, its
  `minecraft:iron_ingot x3` result and its 80-tick time.
- `src/runtime.rs`: `IRON_GEM_ALLOY` (the jar's file verbatim) and
  `a_gem_alloy_is_two_gems_for_three_ingots_in_eighty_ticks` (the pair, the result, `foundry_ticks`
  80 = 80 ticks, 80 x 128 = 10,240 FE, and the craft plan: two slots of one gem each pay, one gem
  does not, two in one slot pay both).
- `tools/e2e.sh`: `gem_alloy_case` (one assembled foundry per carried gem file, primed exactly
  `80 x 128` FE), `gem_control` (one iron gem; a platinum pair), the phase **FF**, the
  `SELFTEST=gemalloy`/`SELFTEST_GEMALLOY=1` inversion, and the PASS line's claim.

### Deviations (slice 44)

1. **The runtime derivation pin passed first**: the foundry parser was already generic (two
   ingredients, one result with a count), so the product change is data. The honest red is the
   hosted ladder's count pin (run 50419096522: 4 found, expected 8), not a faked unit red.
2. **The platinum gem file is not carried**: its result `oritech:platinum_ingot` is absent
   (slice 43 deviation 1). Its differential is in game: a platinum pair's clicks are refused and
   nothing is made.
3. **`Cargo.toml`'s package version stays 0.2.32**: the mod's version is `horizon-mod.toml`'s (the
   file's own comment), as every earlier slice left it.
4. Standing: the fuel generator (uncarried fluids), the splicer GUI button (slice 23), the
   hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop query
   (`blocked(no-bonemeal-validity-query)`), the comparator modes (`blocked(no-addon-mode-control)`)
   and the augment stations (`blocked(no-augment-insertion-surface)`).

### TDD

| Step | Result | Log |
|---|---|---|
| gate (inventory, per-part verdicts) | cited above | `oritech-gemalloy/gate.log` |
| hosted red (run 50419096522, head 0f920dd, push twin) | fmt EXIT:0; **298 tests: 297 passed, 1 failed** - exactly the foundry count pin (`every_carried_foundry_recipe...`: 4 found, expected 8); clippy not reached; e2e **skipped** by the `needs: ladder` gate | mirror `run-50419096522/` |
| hosted attempt (run 50421248544, head 9515744, selftest_name=gemalloy) | ladder success; e2e job **cancelled externally mid-run** (no harness verdict) - re-dispatched on the same bytes with warm Actions caches | `run-50421248544/watch-status.txt` |
| hosted green (run 50428761821, head 9515744, ubuntu-24.04, selftest_name=gemalloy) | ladder success; fmt EXIT:0, clippy EXIT:0, **298 passed**; default e2e **PASS + EXIT:0**; inverted `SELFTEST=gemalloy` **FAIL + EXIT:1** (`ENERGY is '0', expected '128'`) | mirror `run-50428761821/` |
| hosted README rebuild (run 50439296222, head 0b4a33e) | ladder success; package x2 byte-identical from the final tree (the README synced to the branch — `prepare` does not copy it); its e2e job was **cancelled while queued** (GitHub-hosted queue saturated, 26 queued runs) because the only delta from 50428761821 is `README.md`, which no e2e phase reads | mirror `run-50439296222/` |
| unit | **298 passed**, 0 failed (297 baseline + 1 new derivation pin) | `unit.log` (run 50428761821) |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `fmt.log`, `clippy.log` (run 50428761821) |
| package x2 (0.2.52) | hosted, byte-identical **615,757 B**, sha256 `6cce2b0f…764789`, `BUILD_CMP=identical`, version 0.2.52 inside, no `Cargo.lock`; deployed by the mirror | `package-manifest.txt`, `package-deployed.txt` (run 50439296222) |
| check + fits | EXIT:0, `7ec3f5b made for` | `package-check.log`, `package-fits.log` |

### In-game verdicts (0.2.52 code, hosted run 50428761821)

```
== FF: the gem alloys - two gems into three ingots, 80 ticks, exactly 10,240 FE ==
  two oritech:iron_gem -> minecraft:iron_ingot x3 in exactly 80 ticks for exactly 10240 FE
  two oritech:copper_gem -> minecraft:copper_ingot x3 in exactly 80 ticks for exactly 10240 FE
  two oritech:gold_gem -> minecraft:gold_ingot x3 in exactly 80 ticks for exactly 10240 FE
  two oritech:nickel_gem -> oritech:nickel_ingot x3 in exactly 80 ticks for exactly 10240 FE
  one iron gem: progress 0, recipe none, 5000 FE kept, nothing made
  two platinum gems (no carried file): progress 0, recipe none, 5000 FE kept, nothing made
PASS: … EXIT:0
```
```
  SELFTEST_GEMALLOY: expecting one more tick's FE than the alloy spends (selftest: must fail)
FAIL: ENERGY is '0', expected '128'
EXIT:1
```

The gem claims are fail-capable four ways: each foundry is primed with exactly `80 x 128` FE (a
slower machine starves unfinished, a faster one leaves FE), the one output slot is asserted against
the jar's file (`x3`), the one-gem and platinum controls prove the pair is required and the
un-carried file matches nothing, and `SELFTEST=gemalloy` inverts the buffer expectation and exits 1.

Upstream-defect check: none found. The four files are internally consistent (both ingredients and
the result exist here, 80 ticks is positive), so no upstream report is warranted.

Visual: headless (tools/e2e.sh makes no ctl screenshot call, so the offscreen run cannot capture a frame; the run had no e2e-shots artifact), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full); single backend: no other backend tried

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `foundry/alloy/gem/{iron,copper,gold,nickel}` | tested | FF: 80 ticks, exactly 10,240 FE, `out0` x3, both inputs emptied, buffer 0 |
| `foundry/alloy/gem/platinum` | not ported | result `oritech:platinum_ingot` absent (deviation 2); in game a platinum pair is refused and makes nothing |
| `oritech:{iron,copper,gold,nickel}_gem` | tested | FF: two gems -> three ingots each |
| the remaining 25 foundry alloys | not ported | unchanged (slice 10): their results or ingredients name items/tags this package lacks |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.52)

> The foundry's gem alloys: the four `foundry/alloy/gem/*` files whose result
> and every ingredient exist here are carried, so two iron gems alloy into
> three iron ingots in exactly 80 ticks for exactly 10,240 FE (copper, gold and
> nickel the same, nickel into nickel ingots). The platinum file waits on
> `oritech:platinum_ingot`. Covered by a derivation pin and a carried-data pin,
> fail-capable in game with a one-gem control, a platinum differential and the
> `SELFTEST=gemalloy` inversion (`ENERGY is '0', expected '128'`). Package
> 615,757 B, sha256
> `6cce2b0f5bccba303f657982d5bd0e00f176cb9e25417417baf25efd68764789`.

## Next slice

**The fluid clump branch.** Gap line: slice 44's coverage row
`centrifuge/fluid/clump/* (5) | not ported | the fluid table's clump branch (gate)`
(slice 43's gate). It fits the tier because the centrifuge's fluid table and
the Fluid Addon family already run (the `fluid/clay` leg), and the clumps,
gems and `c:clumps/*` tags are carried (slice 43): five data files, water in,
two gems out. The in-game assertion that would prove it: assemble a centrifuge
with a Fluid Addon in one of its two slots, fill exactly 1,000 mB of water,
feed one iron clump, prime exactly 9,600 FE (150 ticks x 64 FE), and assert the
parsed `/oritech info` line reads `oritech:iron_gem x2` in `out0` after exactly
150 ticks with the tank 1,000 mB lighter, the input emptied and the buffer at 0;
then the platinum file (225 ticks, exactly 14,400 FE,
`oritech:platinum_gem x2`), with a water-less control making nothing and
`SELFTEST=fluidclump` failing EXIT:1 naming the observed FE.

## Slice 45 - the fluid table's clump branch (0.2.53, SDK 7ec3f5b)

**Why this family:** the notes tail named it: *"The fluid clump branch."* Gap line: slice 44's
coverage row `centrifuge/fluid/clump/* (5) | not ported | the fluid table's clump branch (gate)`
(slice 43's gate line `fluid clump files | not this slice`). It fits the tier because the
centrifuge's fluid table and the Fluid Addon family already run (the `fluid/clay` leg, slice 9) and
the clumps, gems and `c:clumps/*` tags are carried (slice 43): five data files, water in, two gems
out. Manifest already at the pin (`7ec3f5b`), so no recut. Version 0.2.52 -> **0.2.53** (verified
unused at the gate: registry `main` head was 0.2.52 - our own published package - and no open
`submit/oritech-*` PR).

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (the centrifuge's fluid table gets five more files). No
renderer, no GUI, no new block.

### The gate (artefact `../_shared/evidence/oritech-fluidclump/gate.log`)

Jar re-derived: `oritech-neoforge-1.21.1-1.2.13.jar`, sha256 `32600bf5…1b828` (5,184 entries).

| Part | Verdict | Citation |
|---|---|---|
| `centrifuge/fluid/clump/iron.json` | **resolves** | water (no amount: the 1,000 mB bucket default) + `c:clumps/iron` -> `oritech:iron_gem x2`, 150 ticks |
| `centrifuge/fluid/clump/copper.json` | **resolves** | water + `c:clumps/copper` -> `oritech:copper_gem x2`, 150 ticks |
| `centrifuge/fluid/clump/gold.json` | **resolves** | water + `c:clumps/gold` -> `oritech:gold_gem x2`, 150 ticks |
| `centrifuge/fluid/clump/nickel.json` | **resolves** | water + `c:clumps/nickel` -> `oritech:nickel_gem x2`, 150 ticks |
| `centrifuge/fluid/clump/platinum.json` | **resolves** | water + `c:clumps/platinum` -> `oritech:platinum_gem x2`, 225 ticks |
| `minecraft:water` | **carried** | the engine's own fluid (the clay leg's) |
| `c:clumps/*` tags | **carried** | slice 43's `CONVENTION_TAGS` |
| the clumps and gems | **carried** | slice 43's `ITEMS` |

Energy: 150 ticks x 64 FE a tick (`centrifuge_energy_usage`) = exactly **9,600 FE**;
platinum 225 x 64 = exactly **14,400 FE**.

### What was added

- Content (`tools/carry_content.py`): five files in `REWRITTEN_RECIPES`
  (`centrifuge/fluid/clump/{iron,copper,gold,nickel,platinum}.json`, the bare `#c:clumps/<metal>`
  ingredient form). `--check` -> `737 files, 0 differ` (was 732).
- `src/runtime.rs`: `the_centrifuge_parses_the_jars_iron_fluid_clump_recipe` (the file verbatim:
  water defaulted to 1,000 mB, the tag, one result x2, 150 ticks; the tank rule 1,000 runs, 999 not,
  no addon not) and
  `a_fluid_clump_run_is_150_ticks_for_exactly_9600_fe_and_platinum_225_for_14400`.
- `src/support.rs`: the centrifuge carried-recipe count pin 7 -> **12** and, for
  `centrifuge/fluid/clump/iron.json`, its water-with-no-amount `fluidInput`, its `c:clumps/iron` tag
  and its `oritech:iron_gem x2`.
- `tools/e2e.sh`: `fluid_clump_rig` (CC/CD's shape: core above, Fluid Addon in the north slot,
  clicks from the south) and `fluid_clump_case`, the phases **CJ** (the five fluid clump files,
  exact FE, tank drained), **CK** (platinum, primed whole through a Capacitor Addon) and **CL**
  (the water-less controls), the `SELFTEST=fluidclump`/`SELFTEST_FLUIDCLUMP=1` inversion, and the
  PASS line's claim.
- `horizon-mod.toml` **0.2.53** and its description; `README.md` (version and the centrifuge
  bullet); `CONTENT.md` (737 files and the slice 45 section); `PLAN-slice45.md`.

### Deviations (slice 45)

1. **The brief's water-less control "making nothing" is not what upstream does.**
   `CentrifugeBlockEntity.getRecipe` (v1.2.13, re-read from the public repo for this control)
   falls back to `getNormalRecipe()` - the item table - when no fluid recipe matches, even with
   the Fluid Addon fitted; `tick_centrifuge` has the same order. So the iron-clump control runs
   the item file: `oritech:iron_gem x1` + `oritech:small_nickel_dust x3` in exactly 100 ticks for
   exactly 6,400 FE - the differential proving the x2/150/9,600 figures are the fluid file's. A
   dirt control is the one that makes nothing (neither table names it) and keeps 10,000 FE. Both
   are phase CL.
2. **The platinum case primes through a Capacitor Addon.** Its 14,400 FE is more than the
   centrifuge's 10,000 FE buffer (and `/oritech energy` clamps to capacity), so the case places a
   Capacitor Addon in the south slot *after* every click (it would block `feed_south`) and primes
   the whole cost in one command.
3. **The runtime derivation pins passed first** - the parser already reads a defaultless
   `fluidInput`, a tag and one result with a count, so the product change is data. The honest red
   is the hosted ladder's carried-recipe count pin (run 50445211065: 12 found, expected 7), not a
   faked unit red.
4. **`Cargo.toml`'s package version stays 0.2.32**: the mod's version is `horizon-mod.toml`'s
   (the file's own comment), as every earlier slice left it.
5. Standing: the fuel generator (uncarried fluids), the splicer GUI button (slice 23), the
   hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop query
   (`blocked(no-bonemeal-validity-query)`), the comparator modes (`blocked(no-addon-mode-control)`)
   and the augment stations (`blocked(no-augment-insertion-surface)`).

### TDD

| Step | Result | Log |
|---|---|---|
| gate (inventory, per-part verdicts) | cited above | `oritech-fluidclump/gate.log` |
| hosted red (run 50445211065, groundbox runner per `ROUTE_DECISION backend=groundbox`, head 6ff3922, push twin 50445025972) | fmt EXIT:0; **300 tests: 299 passed, 1 failed** - exactly the centrifuge count pin (12 found, expected 7); clippy not reached; e2e **skipped** by the `needs: ladder` gate | mirror `run-50445211065/` |
| hosted green (run 50445769052, ubuntu-24.04, head 47fa8c3, `selftest_name=fluidclump`, push twins 50445703000/50445729678 cancelled by the concurrency group) | ladder success; fmt EXIT:0, clippy EXIT:0 (**0 warnings**), **300 passed**; default e2e **PASS + EXIT:0**; inverted `SELFTEST=fluidclump` **FAIL + EXIT:1** (`ENERGY is '0', expected '64'`) | mirror `run-50445769052/` |
| unit | **300 passed**, 0 failed (298 baseline + 2 new pins) | `unit.log` (run 50445769052) |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `fmt.log`, `clippy.log` (run 50445769052) |
| package x2 (0.2.53) | hosted, byte-identical **618,249 B**, sha256 `0c519566…6ac882`, `BUILD_CMP=identical`, version 0.2.53 inside, SDK_PIN `7ec3f5b`; deployed by the mirror | `package-manifest.txt`, `package-deployed.txt` (run 50445769052) |
| check + fits | EXIT:0, `7ec3f5b  made for` | `package-check.log`, `package-fits.log` |

### In-game verdicts (0.2.53 code, hosted run 50445769052)

```
== CJ: the fluid table's clump branch - water and one clump make two gems, exact FE ==
  fluid(46,100,10): oritech:centrifuge_block at [46, 100, 10]: tank minecraft:water 1000/8000 mB (asked 1000, accepted 1000)
  info(46,100,10): Centrifuge at [46, 100, 10]: 0/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe oritech:centrifuge/fluid/clump/iron, tank minecraft:water 1000/8000 mB, input oritech:iron_clump x1, out0 empty, out1 empty, addons fluid, t=19815
  oritech:iron_clump + 1000 mB water -> oritech:iron_gem x2 in exactly 150 ticks for exactly 9600 FE, tank emptied
  oritech:copper_clump + 1000 mB water -> oritech:copper_gem x2 in exactly 150 ticks for exactly 9600 FE, tank emptied
  oritech:gold_clump + 1000 mB water -> oritech:gold_gem x2 in exactly 150 ticks for exactly 9600 FE, tank emptied
  oritech:nickel_clump + 1000 mB water -> oritech:nickel_gem x2 in exactly 150 ticks for exactly 9600 FE, tank emptied
== CK: the platinum fluid file - 225 ticks, exactly 14,400 FE, primed whole through a Capacitor Addon ==
  oritech:platinum_clump + 1000 mB water -> oritech:platinum_gem x2 in exactly 225 ticks for exactly 14400 FE, tank emptied
== CL: without water the fluid file makes nothing: the item table answers, and dirt makes nothing ==
  no water: oritech:iron_gem x1 + oritech:small_nickel_dust x3 in exactly 100 ticks for exactly 6400 FE (the item file, not the fluid one)
  no water, dirt: progress 0, recipe none, 10000 FE kept, nothing made
PASS: … EXIT:0
```
```
  SELFTEST_FLUIDCLUMP: expecting one more tick's FE than the craft spends (selftest: must fail)
FAIL: ENERGY is '0', expected '64'
EXIT:1
```

The fluid clump claims are fail-capable four ways: each case is primed with exactly `ticks x 64 FE`
(a slower machine starves unfinished, a faster one leaves FE), the one result is asserted against the
jar's file (`x2`), the tank asserts all 1,000 mB accepted and then drained, and `SELFTEST=fluidclump`
inverts the buffer expectation and exits 1. The water-less control proves the same clump takes the
item file instead, and the dirt control proves neither table answers without water.

Upstream-defect check: none found. The five files are internally consistent (the tag names the
carried clump, the result is a carried item, the fluid is water), so no upstream report is
warranted.

Visual: headless (tools/e2e.sh makes no ctl screenshot call, so the offscreen run cannot capture a frame; the run had no e2e-shots artifact), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full; the green run 50445769052 was dispatched with the manual template form `gh workflow run test-pipeline.yml -f selftest_name=fluidclump -f runner_label=ubuntu-24.04` on ubuntu-24.04); single backend for the delivering run: no other backend tried (the red run 50445211065's route chose groundbox: ROUTE_DECISION backend=groundbox kind=full runner_label=groundbox-2vcpu-ubuntu-2404)

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `centrifuge/fluid/clump/{iron,copper,gold,nickel}` | tested | CJ: exactly 150 ticks, exactly 9,600 FE, `out0` x2, input emptied, tank 1,000 -> 0 |
| `centrifuge/fluid/clump/platinum` | tested | CK: exactly 225 ticks, exactly 14,400 FE, `out0` `oritech:platinum_gem x2` |
| `oritech:{iron,copper,gold,nickel,platinum}_gem` | tested | CJ/CK: two gems out of one clump |
| `c:clumps/*` tags | tested | CJ/CK resolve the tag ingredients |
| `recipe:oritech:centrifuge_fluid` clump branch | tested | CJ/CK |
| the water-less fallback | tested | CL: the item file answers; dirt makes nothing |
| `recipe:oritech:centrifuge_fluid` (the other 48) | not ported | unchanged (slice 9): the mod's own fluids, other mods' items, or a fluid output this package cannot store |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.53)

> The fluid table's clump branch: the five `centrifuge/fluid/clump/*` files are
> carried, so with the Fluid Addon and the file's 1,000 mB of water in the tank
> one clump becomes two of its gem - iron, copper, gold and nickel in exactly
> 150 ticks for exactly 9,600 FE, platinum in exactly 225 ticks for exactly
> 14,400 FE - with the tank drained and the buffer at 0. Without the water the
> same clump falls back to the item file (x1 gem + small dust, 100 ticks,
> 6,400 FE) and dirt makes nothing. Covered by two derivation pins and a
> carried-data pin, fail-capable in game with the water-less and dirt controls
> and the `SELFTEST=fluidclump` inversion (`ENERGY is '0', expected '64'`).
> Package 618,249 B, sha256
> `0c51956694a0c0de4bcef0f7a889750f5e89198d5bd99b0c94b351b4f26ac882`.

## Next slice

**The platinum ingot.** Gap line: slice 43's coverage row
`platinum gem smelting | not ported | result oritech:platinum_ingot absent` (deviation 1) and slice
44's `foundry/alloy/gem/platinum | not ported | result oritech:platinum_ingot absent`.
`oritech:platinum_ingot` is the one missing item that three families name: the platinum gem's
smelting file, the platinum dust's smelting file and the foundry's platinum gem alloy
(`2 x oritech:platinum_gem -> 3 x oritech:platinum_ingot`, 80 ticks). The jar has the item's model,
texture, lang and the smelting/blasting files. It fits the tier because the powered furnace and the
foundry already run and the gems and dusts are carried: no new machine, no new hook. The in-game
assertion that would prove it: in the powered furnace one `oritech:platinum_gem` becomes
`oritech:platinum_ingot x1` in exactly 100 ticks for exactly 3,200 FE (and one
`oritech:platinum_dust` the same), and an assembled foundry takes two platinum gems for
`oritech:platinum_ingot x3` in exactly 80 ticks for exactly 10,240 FE with both inputs emptied and
the buffer at 0; a one-gem foundry control makes nothing and `SELFTEST=platinum` fails EXIT:1
naming the observed FE. Re-derive the jar inventory and check which other carried files change
meaning before carrying the item.

## Slice 46 - the platinum ingot (0.2.54, SDK 7ec3f5b)

**Why this family:** the notes tail named it: *"The platinum ingot."* Gap lines: slice 43's coverage
row `platinum gem smelting | not ported | result oritech:platinum_ingot absent` (deviation 1),
slice 44's `foundry/alloy/gem/platinum | not ported | result oritech:platinum_ingot absent` and the
dust chain's platinum smelting. `oritech:platinum_ingot` is the one missing item those three
families name. It fits the tier because the powered furnace, the pulverizer and the foundry already
run and the gems, dusts and raw platinum are carried: no new machine, no new hook. Manifest already
at the pin (`7ec3f5b`), so no recut. Version 0.2.53 -> **0.2.54** (verified unused at the gate:
registry `main` head was 0.2.52 - our own published package - and PR **#3000** is OPEN,
`Update oritech 0.2.53`, head `submit/oritech-0.2.53`, `mergedAt` null).

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (the furnace's smelting table, the pulverizer's dust file and
the foundry's fifth gem alloy). No renderer, no GUI, no new block.

### The gate (artefact `../_shared/evidence/oritech-platinum/gate.log`)

Jar re-derived: `oritech-neoforge-1.21.1-1.2.13.jar`, sha256
`32600bf5b08fcf6d4a49e557f90ee45b238098170777872c8919d9fdb0a1b828` (5,184 entries).

| Part | Verdict | Citation |
|---|---|---|
| `platinum_ingot_from_smelting_platinum_gem.json` | **resolves** | `minecraft:smelting`, cookingtime 200, result `oritech:platinum_ingot x1` -> 100 powered-furnace ticks at 32 FE = 3,200 FE |
| `platinum_ingot_from_smelting_platinum_dust.json` | **resolves** | the same smelting shape |
| `platinum_ingot_from_smelting_raw_platinum.json` | **resolves** | `oritech:raw_platinum` is carried (slice 14) |
| `pulverizer/dust/platinum.json` | **resolves** | `#c:ingots/platinum` -> `oritech:platinum_dust x1`, 100 ticks |
| `foundry/alloy/gem/platinum.json` | **resolves** | 2 x `oritech:platinum_gem` -> `oritech:platinum_ingot x3`, 80 ticks x 128 FE = 10,240 FE |
| item assets and lang | **present** | `models/item/platinum_ingot.json`, `textures/item/platinum_ingot.png`, `item.oritech.platinum_ingot` = "Platinum Ingot" |
| `data/c/tags/item/ingots/platinum.json` | **authored once** | the jar lists `oritech:platinum_ingot` twice |

Energy: 80 ticks x 128 FE a tick (`foundryData`) = exactly **10,240 FE**, no addon; the furnace
spends 32 FE a tick.

### What was added

- Content (`tools/carry_content.py`): `platinum_ingot` in `ITEMS` (the jar's own item model and
  texture carried, the 26.3 item definition, the declaration and the lang authored), the
  `c:ingots/platinum` tag in `CONVENTION_TAGS`, and five files in `REWRITTEN_RECIPES`
  (`platinum_ingot_from_smelting_{platinum_gem,platinum_dust,raw_platinum}.json`,
  `pulverizer/dust/platinum.json`, `foundry/alloy/gem/platinum.json`). `--check` -> `747 files,
  0 differ` (was 737).
- `src/runtime.rs`: `PLATINUM_GEM_ALLOY` (the carried bare form) and
  `the_platinum_gem_alloy_is_two_gems_for_three_platinum_ingots`,
  `the_platinum_ingot_pulverizes_into_platinum_dust` and
  `the_platinum_smelting_files_are_one_ingot_at_the_fast_furnaces_rate` (the three smelting files:
  200 cookingtime -> 100 ticks -> exactly 3,200 FE).
- `src/support.rs`: the engine carried-recipe count pin 46 -> **49** and the foundry carried-recipe
  count pin 8 -> **9**.
- `tools/e2e.sh`: the platinum gem in GC, the platinum ingot in OD4, the platinum dust and raw
  platinum in OD5, the platinum foundry alloy in FF plus the `SELFTEST=platinum`
  (`SELFTEST_PLATINUM=1`) inversion, the one-platinum-gem control, and the PASS line's claim.
- `horizon-mod.toml` **0.2.54** and its description; `README.md` (version, the foundry bullet, the
  test count, the SELFTEST list); `CONTENT.md` (747 files and the slice 46 section);
  `PLAN-slice46.md`.

### Deviations (slice 46)

1. **The runtime derivation pins passed first**: the parsers already read the smelting shape, a
   tag ingredient, one result with a count and a two-ingredient foundry pair, so the product change
   is data. The honest red is the hosted ladder's two carried-data count pins (run 50456954986:
   8 found vs 9 expected foundry alloys, 46 vs 49 engine recipes), not a faked unit red.
2. **The slice-44 "pair of platinum gems" differential became a real craft**, so the control is now one platinum gem (like the iron one). Carrying the file without touching that control would have made the old differential assert the opposite of what happens.
3. **Not carried, one reason each**: the blasting variants (no blasting file is carried for any
   metal - the powered furnace reads `minecraft:smelting` only); `platinum_ingot.json` and
   `platinum_nugget.json` (storage round-trip - nickel's pair is not carried either);
   `platinum_blockblock{inv}.json` (no `oritech:platinum_block`); `grinder/dust/platinum.json` and
   `atomicforge/dust/platinum.json` (their families are not carried for any metal);
   `crafting/addon/processing.json` (names `flux_gate` and `super_ai_chip`, absent);
   `crafting/electricfurnacealt.json` (an alternative for the already-carried powered furnace -
   `core2alt`/`pulverizeralt` precedent); `foundry/alloy/{duratium,energite}.json` and
   `atomicforge/duratium.json` (their results are not declared); `assembler/fluxgate.json`
   (`flux_gate`/`processing_unit` absent); the `compat/*` and `blasting/compat/create/*` files
   (another mod). The `c:` tags: only the ones a carried recipe names (`c:ingots/platinum` now;
   `c:raw_materials/platinum` and `c:nuggets/platinum` were slice 42's).
4. **`Cargo.toml`'s package version stays 0.2.32**: the mod's version is `horizon-mod.toml`'s (the
   file's own comment), as every earlier slice left it.
5. Standing: the fuel generator (uncarried fluids), the splicer GUI button (slice 23), the
   hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop query
   (`blocked(no-bonemeal-validity-query)`), the comparator modes (`blocked(no-addon-mode-control)`)
   and the augment stations (`blocked(no-augment-insertion-surface)`).

### TDD

| Step | Result | Log |
|---|---|---|
| gate (inventory, per-part verdicts) | cited above | `oritech-platinum/gate.log` |
| hosted attempt (run 50456214110, head 2d8d949) | **discarded**: fmt failed - a `"#` inside an `r#` raw string ended it early | mirror `run-50456214110/` |
| hosted attempt (run 50456843927, head 853fd58) | **discarded**: fmt --check diff only (three hand-formatting spots) | mirror `run-50456843927/` |
| hosted red (run 50456954986, push twin at head 0b1f8e0) | fmt EXIT:0; **303 tests: 301 passed, 2 failed** - exactly the foundry count pin (8 found, expected 9) and the engine recipe count pin (46 found, expected 49); clippy not reached; e2e **skipped** by the `needs: ladder` gate | mirror `run-50456954986/` |
| hosted green (run 50457524041, ubuntu-24.04, head 591136f, `selftest_name=platinum`, dispatched with the manual template form after `gh-slice.sh dispatch` refused admission on the GitHub backlog) | ladder success; fmt EXIT:0, clippy EXIT:0 (**0 warnings**), **303 passed**; default e2e **PASS + EXIT:0**; inverted `SELFTEST=platinum` **FAIL + EXIT:1** (`ENERGY is '0', expected '128'`) | mirror `run-50457524041/` |
| unit | **303 passed**, 0 failed (300 baseline + 3 new pins) | `unit.log` (run 50457524041) |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `fmt.log`, `clippy.log` (run 50457524041) |
| package x2 (0.2.54) | hosted, byte-identical **624,107 B**, sha256 `a535f26d…abadbc`, `BUILD_CMP=identical`, version 0.2.54 inside, SDK_PIN `7ec3f5b`; deployed by the mirror | `package-manifest.txt`, `package-deployed.txt` (run 50457524041) |
| hosted README rebuild (run 50467576694, head c143358) | the README synced to the branch (`prepare` does not copy it) and the package rebuilt: byte-identical **625,061 B**, sha256 `ae67f5fd…b8867`, `BUILD_CMP=identical`, `package matches the tree` green; its e2e job was **cancelled** after the package was mirrored because the only delta from 50457524041 is `README.md`, which no e2e phase reads | mirror `run-50467576694/` |
| check + fits | EXIT:0, `7ec3f5b  made for` | `package-check.log`, `package-fits.log` |

### In-game verdicts (0.2.54 code, hosted run 50457524041)

```
  oritech:platinum_gem -> oritech:platinum_ingot x1 for exactly 3200 FE
  oritech:platinum_dust -> oritech:platinum_ingot x1 for exactly 3200 FE
  oritech:raw_platinum -> oritech:platinum_ingot x1 for exactly 3200 FE
  oritech:platinum_ingot -> oritech:platinum_dust x1 (out1 empty) for exactly 3200 FE
  two oritech:platinum_gem -> oritech:platinum_ingot x3 in exactly 80 ticks for exactly 10240 FE
  one platinum gem: progress 0, recipe none, 5000 FE kept, nothing made
PASS: ... EXIT:0
```
```
  SELFTEST_PLATINUM: expecting one more tick's FE than the alloy spends (selftest: must fail)
FAIL: ENERGY is '0', expected '128'
EXIT:1
```

The claims are fail-capable: each machine is primed with exactly `ticks x rate` (a slower
machine starves unfinished, a faster one leaves FE), the results are asserted against the jar's
files (`x1` and `x3`), the one-gem control proves the pair is required, and `SELFTEST=platinum`
inverts the foundry buffer expectation and exits 1.

Upstream-defect check: none found. The files are internally consistent (the tag names the carried
ingot, every ingredient and result exists, 80 and 200 ticks are positive), so no upstream report is
warranted.

Visual: headless (tools/e2e.sh makes no ctl screenshot call, so the offscreen run cannot capture a frame; the run had no e2e-shots artifact), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04, printed by `gh-slice.sh dispatch` before its admission refusal; the delivering run 50457524041 was dispatched with the manual template form `gh workflow run test-pipeline.yml -f selftest_name=platinum -f runner_label=ubuntu-24.04`); single backend: no other backend tried

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `oritech:platinum_ingot` | tested | GC/OD5 smelt x3, OD4 pulverize, FF alloy x3 |
| `platinum gem smelting` (slice 43 deviation 1) | tested | GC: 100 ticks, exactly 3,200 FE |
| `platinum dust smelting` | tested | OD5: 100 ticks, exactly 3,200 FE |
| `raw platinum smelting` | tested | OD5: 100 ticks, exactly 3,200 FE |
| `pulverizer/dust/platinum` | tested | OD4: 100 ticks, exactly 3,200 FE |
| `foundry/alloy/gem/platinum` (slice 44 deviation 2) | tested | FF: 80 ticks, exactly 10,240 FE, both inputs emptied, buffer 0; one-gem control nothing |
| `c:ingots/platinum` | tested | OD4 resolves the tag ingredient |
| `platinum_ingot_from_blasting_*`, `platinum_ingot.json`, `platinum_nugget.json`, `platinum_blockblock*` | not ported | deviation 3: no blasting file for any metal; storage round-trip; no platinum block |
| `grinder/dust/platinum`, `atomicforge/dust/platinum` | not ported | deviation 3: their families are not carried for any metal |
| `crafting/addon/processing`, `crafting/electricfurnacealt`, `assembler/fluxgate`, `foundry/alloy/{duratium,energite}`, `atomicforge/duratium` | not ported | deviation 3: a named ingredient or the result is absent |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.54)

> The platinum ingot: `oritech:platinum_ingot` is carried with the jar's own
> model and texture, the `c:ingots/platinum` tag and five recipes that name it -
> the platinum gem, the platinum dust and the raw platinum each smelt into one
> platinum ingot in the powered furnace in exactly 100 ticks for exactly 3,200
> FE, a platinum ingot pulverizes back into platinum dust, and the foundry's
> platinum gem alloy turns two platinum gems into three platinum ingots in
> exactly 80 ticks for exactly 10,240 FE. Covered by three derivation pins and
> two carried-data pins, fail-capable in game with a one-gem control and the
> `SELFTEST=platinum` inversion (`ENERGY is '0', expected '128'`). Package
> 625,061 B, sha256
> `ae67f5fd04686ec8a44a58a79d6b2930ff1b3237557960d37c635bed405b8867`.

## Next slice

**The Fragment Forge's dust files.** Gap line: the `grinder/dust/*` family is
not carried for any metal (slice 46's coverage row and the slice-10 grinder
table: *"the other 97 name mod dusts/clumps/gems/plastics"* was about the
whole family; `grinder/dust/{iron,copper,gold,nickel,platinum}.json` each take
`#c:ingots/<metal>` and make one dust in 40 ticks). It fits the tier because the
Fragment Forge runs (slice 11) and the five `c:ingots/*` tags are declared, and
it is the first family the new `c:ingots/platinum` tag unlocks besides the
pulverizer's. The in-game assertion that would prove it: an assembled Fragment
Forge fed one `oritech:platinum_ingot` with exactly 10,240 FE primed (40 ticks
x 256 FE) leaves `oritech:platinum_dust x1` in slot 0 in exactly 40 ticks with
the input emptied, the buffer at 0 and the two byproduct slots empty; a
`minecraft:cobblestone` fed the same way is refused by every grinder file and
keeps its FE, and `SELFTEST=grinderdust` fails EXIT:1 naming the observed FE.


## Slice 47 - the Fragment Forge's dust files (0.2.55, SDK 7ec3f5b)

**Why this family:** the notes tail named it: *"The Fragment Forge's dust files."* Gap line: the
`grinder/dust/*` family was not carried for any metal (slice 46's coverage row and the slice-10
grinder table: *"the other 97 name mod dusts/clumps/gems/plastics"* was about the whole family).
It fits the tier because the Fragment Forge runs (slice 11) and the five `c:ingots/*` tags are
declared, and it is the first family the new `c:ingots/platinum` tag unlocks besides the
pulverizer's. Manifest already at the pin (`7ec3f5b`), so no recut. Version 0.2.54 -> **0.2.55**
(verified unused at the gate: registry `main` head was 0.2.52 - our own published package - and
PR **#3000** is OPEN, `Update oritech 0.2.54`, head `submit/oritech-0.2.53`, `mergedAt` null).

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (five more `oritech:grinder` files). No renderer, no GUI, no
new block, no new item, no new tag.

### The gate (artefact `../_shared/evidence/oritech-grinderdust/gate.log`)

Jar re-derived: `oritech-neoforge-1.21.1-1.2.13.jar`, sha256
`32600bf5b08fcf6d4a49e557f90ee45b238098170777872c8919d9fdb0a1b828` (5,184 entries).

| Part | Verdict | Citation |
|---|---|---|
| `grinder/dust/iron.json` | **resolves** | `#c:ingots/iron` (the tag is `minecraft:iron_ingot`) -> `oritech:iron_dust x1`, 40 ticks |
| `grinder/dust/copper.json` | **resolves** | `#c:ingots/copper` -> `oritech:copper_dust x1`, 40 ticks |
| `grinder/dust/gold.json` | **resolves** | `#c:ingots/gold` -> `oritech:gold_dust x1`, 40 ticks |
| `grinder/dust/nickel.json` | **resolves** | `#c:ingots/nickel` -> `oritech:nickel_dust x1`, 40 ticks |
| `grinder/dust/platinum.json` | **resolves** | `#c:ingots/platinum` (slice 46) -> `oritech:platinum_dust x1`, 40 ticks |
| the five `c:ingots/*` tags | **carried** | `CONVENTION_TAGS` (the dust chain's four, slice 46's platinum) |
| the five `*_dust` items | **carried** | slice 42's dust chain |

Energy: 40 ticks x 256 FE a tick (`fragmentForgeData.energyPerTick`) = exactly **10,240 FE**.

### What was added

- Content (`tools/carry_content.py`): five files in `REWRITTEN_RECIPES`
  (`grinder/dust/{iron,copper,gold,nickel,platinum}.json`, the bare `#c:ingots/<metal>` ingredient
  form). `--check` -> `752 files, 0 differ` (was 747).
- `src/runtime.rs`: `a_dust_grinder_file_turns_one_ingot_into_one_dust_in_40_ticks_for_10240_fe`
  (the jar's platinum file verbatim in bare form: the tag, one result x1, 40 ticks, exactly 10,240
  FE all spent into the buffer at 0).
- `src/support.rs`: the carried grinder count pin 17 -> **22** and, for all five dust files, their
  `c:ingots/<metal>` tag, their one `<metal>_dust` result and their 40-tick time.
- `tools/e2e.sh`: `grinder_dust_case` and the phases **GH** (the five dust crafts: exact FE, one
  result in out0, the input emptied, the buffer at 0, out1/out2 empty) and **GI** (a cobblestone
  with 10,240 FE primed is refused and keeps every FE), the `SELFTEST=grinderdust` /
  `SELFTEST_GRINDERDUST=1` inversion, and the header's SELFTEST line.
- `horizon-mod.toml` **0.2.55** and its description; `README.md` (version, the Fragment Forge
  bullet, the test count); `CONTENT.md` (752 files and the slice 47 section); `PLAN-slice47.md`.

### Deviations (slice 47)

1. **The runtime derivation pin passed first** - the grinder parser already reads one tag
   ingredient, one result with a count and a time - so the honest red is the hosted ladder's
   carried grinder count pin (run 50471020697: 17 found, expected 22), not a faked unit red.
2. **Only the five `dust/*` files are carried.** The rest of the grinder family keeps slice 11's
   one-reason-per-group verdicts; the `smalldust/*` family (its `c:nuggets/*` tags and small dusts
   all resolve) is named in `## Next slice`.
3. **`Cargo.toml`'s package version stays 0.2.32**: the mod's version is `horizon-mod.toml`'s
   (the file's own comment), as every earlier slice left it.
4. Standing: the fuel generator (uncarried fluids), the splicer GUI button (slice 23), the
   hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop query
   (`blocked(no-bonemeal-validity-query)`), the comparator modes (`blocked(no-addon-mode-control)`)
   and the augment stations (`blocked(no-augment-insertion-surface)`).

### TDD

| Step | Result | Log |
|---|---|---|
| gate (inventory, per-part verdicts) | cited above | `oritech-grinderdust/gate.log` |
| hosted attempt (run 50470652282, head 43412c0) | **discarded**: fmt failed - rustfmt wanted the single-line if-else multi-line | mirror `run-50470652282/` |
| hosted red (run 50471020697, push at head 8bb2120) | fmt EXIT:0; **304 tests: 303 passed, 1 failed** - exactly the carried grinder count pin (17 found, expected 22); clippy not reached; e2e **skipped** by the `needs: ladder` gate | mirror `run-50471020697/` |
| hosted green (run 50472251369, ubuntu-24.04, head 87eeb0f, `selftest_name=grinderdust`, dispatched with the manual template form `gh workflow run test-pipeline.yml -f selftest_name=grinderdust -f runner_label=ubuntu-24.04` after `gh-slice.sh dispatch` refused admission on the queue backlog) | ladder success; fmt EXIT:0, clippy EXIT:0 (**0 warnings**), **304 passed**; default e2e **PASS + EXIT:0**; inverted `SELFTEST=grinderdust` **FAIL + EXIT:1** (`ENERGY is '0', expected '256'`) | mirror `run-50472251369/` |
| unit | **304 passed**, 0 failed (303 baseline + 1 new derivation pin) | `unit.log` (run 50472251369) |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `fmt.log`, `clippy.log` (run 50472251369) |
| package x2 (0.2.55) | hosted, byte-identical **627,048 B**, sha256 `f885be89…88cd97`, `BUILD_CMP=identical`, version 0.2.55 inside, SDK_PIN `7ec3f5b`; deployed by the mirror | `package-manifest.txt`, `package-deployed.txt` (run 50472251369) |
| check + fits | EXIT:0, `7ec3f5b  made for` | `package-check.log`, `package-fits.log` |

### In-game verdicts (0.2.55 code, hosted run 50472251369)

```
== GH: the dust files - one ingot becomes its dust in 40 ticks for exactly 10,240 FE ==
  info(20,100,18): Fragment Forge at [20, 100, 18]: 0/50000 FE, assembled yes core ..., progress 14 recipe oritech:grinder/dust/iron, input minecraft:iron_ingot x1, out0 empty, out1 empty, out2 empty, addons none, t=40232
  minecraft:iron_ingot -> oritech:iron_dust x1 in exactly 40 ticks for exactly 10240 FE, buffer 0, byproduct slots empty
  minecraft:copper_ingot -> oritech:copper_dust x1 in exactly 40 ticks for exactly 10240 FE, buffer 0, byproduct slots empty
  minecraft:gold_ingot -> oritech:gold_dust x1 in exactly 40 ticks for exactly 10240 FE, buffer 0, byproduct slots empty
  oritech:nickel_ingot -> oritech:nickel_dust x1 in exactly 40 ticks for exactly 10240 FE, buffer 0, byproduct slots empty
  oritech:platinum_ingot -> oritech:platinum_dust x1 in exactly 40 ticks for exactly 10240 FE, buffer 0, byproduct slots empty
== GI: cobblestone is refused by every grinder file and keeps its FE ==
  cobblestone: progress 0, recipe none, all 10240 FE kept, nothing made
PASS: ... EXIT:0
```
```
  SELFTEST_GRINDERDUST: expecting one more tick's FE than the craft spends (selftest: must fail)
FAIL: ENERGY is '0', expected '256'
EXIT:1
```

The dust claims are fail-capable four ways: each case is primed with exactly `40 x 256 FE` (a
slower machine starves unfinished, a faster one leaves FE), the one result is asserted against the
jar's file (`x1`), out1/out2 are asserted empty, and `SELFTEST=grinderdust` inverts the buffer
expectation and exits 1. The cobblestone control proves no grinder file names it and that a refusal
spends nothing.

Upstream-defect check: none found. The five files are internally consistent (the tag names the
carried ingot, the result is a carried item, 40 ticks is positive), so no upstream report is
warranted.

Visual: headless (tools/e2e.sh makes no ctl screenshot call, so the offscreen run cannot capture a frame; the run had no e2e-shots artifact), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full override=--backend printed by `gh-slice.sh dispatch` before its admission refusal; the delivering run 50472251369 was dispatched with the manual template form `gh workflow run test-pipeline.yml -f selftest_name=grinderdust -f runner_label=ubuntu-24.04`); single backend: no other backend tried

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `grinder/dust/{iron,copper,gold,nickel,platinum}` | tested | GH: exactly 40 ticks, exactly 10,240 FE, `out0` x1, input emptied, buffer 0, out1/out2 empty |
| `c:ingots/{iron,copper,gold,nickel,platinum}` | tested | GH: each tag ingredient resolves to its ingot |
| `oritech:{iron,copper,gold,nickel,platinum}_dust` | tested | GH: the five outputs |
| the cobblestone refusal | tested | GI: progress 0, recipe none, all 10,240 FE kept |
| `recipe:oritech:grinder` (the other 92) | not ported | unchanged (slice 11): another mod's items, absent items, or `c:` tags with no values here |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.55)

> The Fragment Forge's dust files: the five `grinder/dust/*` files are carried,
> so one ingot of iron, copper, gold, nickel or platinum - through its
> `c:ingots` tag - becomes one dust in exactly 40 ticks for exactly 10,240 FE
> with the input emptied, the buffer at 0 and the byproduct slots empty.
> Covered by one derivation pin and a carried-data pin, fail-capable in game
> with a cobblestone refusal that keeps its FE and the `SELFTEST=grinderdust`
> inversion (`ENERGY is '0', expected '256'`). Package 627,048 B, sha256
> `f885be89f70adb2d7b9ef789d6cf2c441e74f355f05dfd968d17a8767788cd97`.

## Next slice

**The Fragment Forge's small-dust files.** Gap line: slice 47's coverage row
`recipe:oritech:grinder (the other 92) | not ported | unchanged (slice 11)` and
the slice-11 sweep's `smalldust/*` row: five files that take `c:nuggets/<metal>`
and make one small dust in 40 ticks. It fits the tier because every ingredient
and result already resolves here (the five `c:nuggets/*` tags are declared by
the dust chain's recipes and the five small dusts are carried since slice 42)
and the Fragment Forge runs. The in-game assertion that would prove it: an
assembled Fragment Forge fed one `minecraft:iron_nugget` with exactly 10,240 FE
primed leaves `oritech:small_iron_dust x1` in slot 0 in exactly 40 ticks with
the input emptied, the buffer at 0 and the two byproduct slots empty (the
nickel and platinum nuggets too, through their own tags), a
`minecraft:cobblestone` fed the same way is refused by every grinder file and
keeps its FE, and `SELFTEST=grindersmalldust` fails EXIT:1 naming the observed
FE.

## Slice 48 - the Fragment Forge's small-dust files (0.2.56, SDK 7ec3f5b)

**Why this family:** the notes tail named it: *"The Fragment Forge's small-dust files."* Gap line:
slice 47's coverage row `recipe:oritech:grinder (the other 92) | not ported | unchanged (slice 11)`
and the slice-11 sweep's `smalldust/*` row. It fits the tier because the Fragment Forge runs
(slice 11) and every ingredient and result already resolves - the five `c:nuggets/*` tags and the
five small dusts are the dust chain's (slice 42). Manifest already at the pin (`7ec3f5b`), so no
recut. Version 0.2.55 -> **0.2.56** (verified unused at the gate: registry `main` head was 0.2.52 -
our own published package - and PR **#3000** is OPEN, `Update oritech 0.2.55`, head
`submit/oritech-0.2.53`, `mergedAt` null).

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (five more `oritech:grinder` files). No renderer, no GUI, no
new block, no new item, no new tag.

### The gate (artefact `../_shared/evidence/oritech-smalldust/gate.log`)

Jar re-derived: `oritech-neoforge-1.21.1-1.2.13.jar`, sha256
`32600bf5b08fcf6d4a49e557f90ee45b238098170777872c8919d9fdb0a1b828` (5,184 entries).

| Part | Verdict | Citation |
|---|---|---|
| `grinder/smalldust/iron.json` | **resolves** | `#c:nuggets/iron` (`minecraft:iron_nugget`) -> `oritech:small_iron_dust x1`, 40 ticks |
| `grinder/smalldust/copper.json` | **resolves** | `#c:nuggets/copper` (`oritech:copper_nugget`) -> `oritech:small_copper_dust x1`, 40 ticks |
| `grinder/smalldust/gold.json` | **resolves** | `#c:nuggets/gold` (`minecraft:gold_nugget`) -> `oritech:small_gold_dust x1`, 40 ticks |
| `grinder/smalldust/nickel.json` | **resolves** | `#c:nuggets/nickel` (`oritech:nickel_nugget`) -> `oritech:small_nickel_dust x1`, 40 ticks |
| `grinder/smalldust/platinum.json` | **resolves** | `#c:nuggets/platinum` (`oritech:platinum_nugget`) -> `oritech:small_platinum_dust x1`, 40 ticks |
| the five `c:nuggets/*` tags | **carried** | `CONVENTION_TAGS` (slice 42) |
| the five `small_*_dust` items | **carried** | slice 42's dust chain |

Energy: 40 ticks x 256 FE a tick (`fragmentForgeData.energyPerTick`) = exactly **10,240 FE**.

### What was added

- Content (`tools/carry_content.py`): five files in `REWRITTEN_RECIPES`
  (`grinder/smalldust/{iron,copper,gold,nickel,platinum}.json`, the bare `#c:nuggets/<metal>`
  ingredient form). `--check` -> `757 files, 0 differ` (was 752).
- `src/runtime.rs`: `a_smalldust_grinder_file_turns_one_nugget_into_one_small_dust_in_40_ticks_for_10240_fe`
  (the jar's iron file verbatim in bare form: the tag, one result x1, 40 ticks, exactly 10,240
  FE all spent into the buffer at 0).
- `src/support.rs`: the carried grinder count pin 22 -> **27** and, for all five small-dust files,
  their `c:nuggets/<metal>` tag, their one `small_<metal>_dust` result and their 40-tick time.
- `tools/e2e.sh`: `grinder_smalldust_case` and the phase **GJ** (the five small-dust crafts: exact
  FE, one result in out0, the input emptied, the buffer at 0, out1/out2 empty), the
  `SELFTEST=grindersmalldust` / `SELFTEST_GRINDERSMALLDUST=1` inversion, and the header's
  SELFTEST line. The cobblestone refusal is GI's (same run, every grinder file loaded).
- `horizon-mod.toml` **0.2.56** and its description; `README.md` (version, the Fragment Forge
  bullet, the test count); `CONTENT.md` (757 files and the slice 48 section); `PLAN-slice48.md`.

### Deviations (slice 48)

1. **The runtime derivation pin passed first** - the grinder parser already reads one tag
   ingredient, one result with a count and a time - so the honest red is the hosted ladder's
   carried grinder count pin (run 50483757389: 22 found, expected 27), not a faked unit red.
   The first green run (50484921004) was superseded: the branch head it built carried a stale
   README (the shared `gh-slice.sh` was mid-edit when the branch was prepared, so `README.md` was
   not copied); the final run 50497863840 on head c0509e5 carries the current README, so the
   delivered package matches the tree.
2. **Only the five `smalldust/*` files are carried.** The rest of the grinder family keeps slice
   11's one-reason-per-group verdicts; the `raw/*` family (its clumps are all carried since slice
   43) is named in `## Next slice`.
3. **`Cargo.toml`'s package version stays 0.2.32**: the mod's version is `horizon-mod.toml`'s
   (the file's own comment), as every earlier slice left it.
4. Standing: the fuel generator (uncarried fluids), the splicer GUI button (slice 23), the
   hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop query
   (`blocked(no-bonemeal-validity-query)`), the comparator modes (`blocked(no-addon-mode-control)`)
   and the augment stations (`blocked(no-augment-insertion-surface)`).

### TDD

| Step | Result | Log |
|---|---|---|
| gate (inventory, per-part verdicts) | cited above | `oritech-smalldust/gate.log` |
| hosted red (run 50483757389, push at head 7cef8f6) | fmt EXIT:0; **305 tests: 304 passed, 1 failed** - exactly the carried grinder count pin (22 found, expected 27); clippy not reached; e2e **skipped** by the `needs: ladder` gate | mirror `run-50483757389/` |
| hosted green (run 50497863840, ubuntu-24.04, head c0509e5, `selftest_name=grindersmalldust`, dispatched with the manual template form `gh workflow run test-pipeline.yml -f selftest_name=grindersmalldust -f runner_label=ubuntu-24.04`) | ladder success; fmt EXIT:0, clippy EXIT:0 (**0 warnings**), **305 passed**; default e2e **PASS + EXIT:0**; inverted `SELFTEST=grindersmalldust` **FAIL + EXIT:1** (`ENERGY is '0', expected '256'`) | mirror `run-50497863840/` |
| unit | **305 passed**, 0 failed (304 baseline + 1 new derivation pin) | `unit.log` (run 50497863840) |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `fmt.log`, `clippy.log` (run 50497863840) |
| package x2 (0.2.56) | hosted, byte-identical **628,842 B**, sha256 `60e8f38d…23abb7c0`, `BUILD_CMP=identical`, version 0.2.56 inside, SDK_PIN `7ec3f5b`; deployed by the mirror | `package-manifest.txt`, `package-deployed.txt` (run 50497863840) |
| check + fits | EXIT:0, `7ec3f5b  made for` | `package-check.log`, `package-fits.log` |

### In-game verdicts (0.2.56 code, hosted run 50497863840)

```
== GJ: the small-dust files - one nugget becomes its small dust in 40 ticks for exactly 10,240 FE ==
  info(20,100,18): Fragment Forge at [20, 100, 18]: 0/50000 FE, assembled yes core ..., progress 0 recipe oritech:grinder/smalldust/iron, input minecraft:iron_nugget x1, out0 empty, out1 empty, out2 empty, addons none, t=39033
  minecraft:iron_nugget -> oritech:small_iron_dust x1 in exactly 40 ticks for exactly 10240 FE, buffer 0, byproduct slots empty
  minecraft:gold_nugget -> oritech:small_gold_dust x1 in exactly 40 ticks for exactly 10240 FE, buffer 0, byproduct slots empty
  oritech:copper_nugget -> oritech:small_copper_dust x1 in exactly 40 ticks for exactly 10240 FE, buffer 0, byproduct slots empty
  oritech:nickel_nugget -> oritech:small_nickel_dust x1 in exactly 40 ticks for exactly 10240 FE, buffer 0, byproduct slots empty
  oritech:platinum_nugget -> oritech:small_platinum_dust x1 in exactly 40 ticks for exactly 10240 FE, buffer 0, byproduct slots empty
PASS: ... EXIT:0
```
```
  SELFTEST_GRINDERSMALLDUST: expecting one more tick's FE than the craft spends (selftest: must fail)
FAIL: ENERGY is '0', expected '256'
EXIT:1
```

The small-dust claims are fail-capable four ways: each case is primed with exactly `40 x 256 FE`
(a slower machine starves unfinished, a faster one leaves FE), the one result is asserted against
the jar's file (`x1`), out1/out2 are asserted empty, and `SELFTEST=grindersmalldust` inverts the
buffer expectation and exits 1. The cobblestone control is GI's in the same run: no grinder file
names it and a refusal spends nothing.

Upstream-defect check: none found. The five files are internally consistent (the tag names a
carried nugget, the result is a carried item, 40 ticks is positive), so no upstream report is
warranted.

Visual: headless (tools/e2e.sh makes no ctl screenshot call, so the offscreen run cannot capture a frame; the run had no e2e-shots artifact), no frames, no visual claim

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 printed by `gh-slice.sh dispatch` before its admission refusal on the backlog; the red run 50483757389 was the push-triggered twin of `gh-slice.sh prepare` and the green run 50484921004 was dispatched with the manual template form `gh workflow run test-pipeline.yml -f selftest_name=grindersmalldust -f runner_label=ubuntu-24.04`); single backend: no other backend tried

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `grinder/smalldust/{iron,copper,gold,nickel,platinum}` | tested | GJ: exactly 40 ticks, exactly 10,240 FE, `out0` x1, input emptied, buffer 0, out1/out2 empty |
| `c:nuggets/{iron,copper,gold,nickel,platinum}` | tested | GJ: each tag ingredient resolves to its nugget |
| `oritech:small_{iron,copper,gold,nickel,platinum}_dust` | tested | GJ: the five outputs |
| the cobblestone refusal | tested | GI: progress 0, recipe none, all 10,240 FE kept |
| `recipe:oritech:grinder` (the other 87) | not ported | unchanged (slice 11): another mod's items, absent items, or `c:` tags with no values here |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.56)

> The Fragment Forge's small-dust files: the five `grinder/smalldust/*` files
> are carried, so one nugget of iron, copper, gold, nickel or platinum -
> through its `c:nuggets` tag - becomes one small dust in exactly 40 ticks for
> exactly 10,240 FE with the input emptied, the buffer at 0 and the byproduct
> slots empty. Covered by one derivation pin and a carried-data pin,
> fail-capable in game with a cobblestone refusal that keeps its FE and the
> `SELFTEST=grindersmalldust` inversion (`ENERGY is '0', expected '256'`).
> Package 628,842 B, sha256
> `60e8f38d4d80ef1527e01dd338df587fc6efb99c7d2d5aa7cd6ef81b23abb7c0`.

## Next slice

**The Fragment Forge's raw-ore files.** Gap line: slice 48's coverage row
`recipe:oritech:grinder (the other 87) | not ported | unchanged (slice 11)` and
the slice-11 sweep's `raw/*` row. Four files -
`grinder/raw/{iron,copper,gold,nickel}.json` - each take a
`c:raw_materials/<metal>` tag and make one clump + three small clumps +
three small clumps of another metal in 40 ticks; every result is carried since
slice 43 (the clump chain) and every raw tag since slice 42, and the recipe
fills all three output slots (the first grinder family to do so). It fits the
tier because the Fragment Forge runs and the clump -> gem centrifuge branch
already consumes the clumps. (The fifth, `raw/platinum.json`, has no `time`
field and names `oritech:fluxite`; check it at the gate.) The in-game
assertion that would prove it: an assembled Fragment Forge fed one
`minecraft:raw_iron` with exactly 10,240 FE primed leaves
`oritech:iron_clump x1` in slot 0, `oritech:small_iron_clump x3` in slot 1 and
`oritech:small_nickel_clump x3` in slot 2 in exactly 40 ticks with the input
emptied and the buffer at 0, the other raw files through their own tags, a
`minecraft:cobblestone` fed the same way is refused and keeps its FE, and
`SELFTEST=grinderraw` fails EXIT:1 naming the observed FE.

## Slice 49 - the Fragment Forge's raw-ore files (0.2.57, SDK 7ec3f5b)

**Why this family:** the notes tail named it: *"The Fragment Forge's raw-ore files."* Gap line:
slice 48's coverage row `recipe:oritech:grinder (the other 87) | not ported | unchanged (slice 11)`
and the slice-11 sweep's `raw/*` row. It fits the tier because the Fragment Forge runs (slice 11),
every clump is carried (slice 43) and every raw tag is carried (slice 42) - and this is the first
grinder family that fills all three output slots in one craft. Manifest already at the pin
(`7ec3f5b`), so no recut. Version 0.2.56 -> **0.2.57** (verified unused at the gate: registry
`main` head was 0.2.56 - our own published package - and no open `submit/oritech-*` PR exists; the
only remote ref is the old merged `submit/oritech-0.1.0`).

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (four more `oritech:grinder` files). No renderer, no GUI, no
new block, no new item, no new tag.

### The gate (jar re-derived)

Jar: `oritech-neoforge-1.21.1-1.2.13.jar`, sha256
`32600bf5b08fcf6d4a49e557f90ee45b238098170777872c8919d9fdb0a1b828` (5,184 entries),
`ports/_shared/licence-cache/`.

| Part | Verdict | Citation |
|---|---|---|
| `grinder/raw/iron.json` | **resolves** | `#c:raw_materials/iron` (`minecraft:raw_iron`) -> `iron_clump` x1, `small_iron_clump` x3, `small_nickel_clump` x3, 40 ticks |
| `grinder/raw/copper.json` | **resolves** | `#c:raw_materials/copper` -> `copper_clump` x1, `small_copper_clump` x3, `small_gold_clump` x3, 40 ticks |
| `grinder/raw/gold.json` | **resolves** | `#c:raw_materials/gold` -> `gold_clump` x1, `small_gold_clump` x3, `small_copper_clump` x3, 40 ticks |
| `grinder/raw/nickel.json` | **resolves** | `#c:raw_materials/nickel` (`oritech:raw_nickel`) -> `nickel_clump` x1, `small_nickel_clump` x3, `small_platinum_clump` **x2**, 40 ticks |
| `grinder/raw/platinum.json` | **refused** | no `time` field -> `GrinderError::BadTime` (its `oritech:fluxite` result is a carried item, but the recipe cannot run without a time) |
| the five `c:raw_materials/*` tags | **carried** | `CONVENTION_TAGS` (slice 42); each holds its raw item |
| the clump and small-clump items | **carried** | slice 43's clump chain |

Energy: 40 ticks x 256 FE a tick (`fragmentForgeData.energyPerTick`) = exactly **10,240 FE**.

### What was added

- Content (`tools/carry_content.py`): four files in `REWRITTEN_RECIPES`
  (`grinder/raw/{iron,copper,gold,nickel}.json`, the bare `#c:raw_materials/<metal>` ingredient
  form). `--check` -> `761 files, 0 differ` (was 757).
- `src/runtime.rs`: `a_raw_grinder_file_makes_its_clump_and_two_small_clumps_in_40_ticks_for_10240_fe`
  (the jar's iron file verbatim in bare form: the tag, three results with their counts, 40 ticks,
  exactly 10,240 FE all spent into the buffer at 0, and `grinder_install` takes the whole input
  into three empty slots).
- `src/support.rs`: the carried grinder count pin 27 -> **31** and, for all four raw files, their
  `c:raw_materials/<metal>` tag, their clump + two small clumps and their 40-tick time.
- `tools/e2e.sh`: `grinder_raw_case` and the phase **GK** (the four raw crafts: exact FE, three
  exact output slots, the input emptied, the buffer at 0), the `SELFTEST=grinderraw` /
  `SELFTEST_GRINDERRAW=1` inversion, the header's SELFTEST line, `SHOT_DIR=${SHOT_DIR:-$SCRATCH/shots}`
  and one `ctl screenshot "$SHOT_DIR/fragment-forge-raw-iron.png"` after the iron case (owner
  ruling 2026-12-19: the frame is captured in the same default e2e leg). The cobblestone refusal
  is GI's (same run, every grinder file loaded).
- `horizon-mod.toml` **0.2.57** and its description; `README.md` (version, the Fragment Forge
  bullet, the test count); `CONTENT.md` (761 files and the slice 49 section); `PLAN-slice49.md`.

### Deviations (slice 49)

1. **The runtime derivation pin passed first** - the grinder parser already reads one tag
   ingredient, three results with counts and a time - so the honest red is the hosted ladder's
   carried grinder count pin (run 50540137004: 27 found, expected 31), not a faked unit red.
2. **Only the four raw files are carried.** The rest of the grinder family keeps slice 11's
   one-reason-per-group verdicts; `raw/platinum.json` is refused at the gate (above).
3. **The green run 50540734492 was superseded.** Its tree carried a support comment that said
   `oritech:fluxite` is not carried; it is (`data/oritech/horizon/item/fluxite.json`). The comment
   was corrected and run **50559984001** rebuilt the final bytes, so the delivered package matches
   the tree. Same discipline as slice 48's stale-README run.
4. **`Cargo.toml`'s package version stays 0.2.32**: the mod's version is `horizon-mod.toml`'s
   (the file's own comment), as every earlier slice left it.
5. Standing: the fuel generator (uncarried fluids), the splicer GUI button (slice 23), the
   hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop query
   (`blocked(no-bonemeal-validity-query)`), the comparator modes (`blocked(no-addon-mode-control)`)
   and the augment stations (`blocked(no-augment-insertion-surface)`).

### TDD

| Step | Result | Log |
|---|---|---|
| gate (inventory, per-part verdicts) | cited above | this section |
| hosted red (run 50540137004, push at head f9111ca) | fmt EXIT:0; **306 tests: 305 passed, 1 failed** - exactly the carried grinder count pin (27 found, expected 31); clippy not reached; e2e **skipped** by the `needs: ladder` gate | `run-50540137004/` |
| hosted green 1 (run 50540734492, head 69e4da0, `selftest_name=grinderraw`, superseded) | ladder success; 306 passed; default e2e PASS + EXIT:0; inverted SELFTEST FAIL + EXIT:1; package 630,755 B `ce46afc6…` | `run-50540734492/` |
| hosted green final (run 50559984001, ubuntu-24.04, head c7dccb3, `selftest_name=grinderraw`, dispatched with the manual template form `gh workflow run test-pipeline.yml -f selftest_name=grinderraw -f runner_label=ubuntu-24.04`) | ladder success; fmt EXIT:0, clippy EXIT:0 (**0 warnings**), **306 passed**; default e2e **PASS + EXIT:0**; inverted `SELFTEST=grinderraw` **FAIL + EXIT:1** (`ENERGY is '0', expected '256'`) | `run-50559984001/` |
| unit | **306 passed**, 0 failed (305 baseline + 1 new derivation pin) | `unit.log` (run 50559984001) |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `fmt.log`, `clippy.log` (run 50559984001) |
| package x2 (0.2.57) | hosted, byte-identical **630,791 B**, sha256 `242acf3e…f41484c6`, `BUILD_CMP=identical`, version 0.2.57 inside, SDK_PIN `7ec3f5b`; deployed by the mirror | `package-manifest.txt`, `package-deployed.txt` (run 50559984001) |
| check + fits | EXIT:0, `7ec3f5b  made for` | `package-check.log`, `package-fits.log` |

### In-game verdicts (0.2.57 code, hosted run 50559984001)

```
== GK: the raw-ore files - one raw ore becomes a clump and two small clumps in 40 ticks for exactly 10,240 FE ==
  minecraft:raw_iron -> oritech:iron_clump x1, oritech:small_iron_clump x3, oritech:small_nickel_clump x3 in exactly 40 ticks for exactly 10240 FE, buffer 0
  minecraft:raw_copper -> oritech:copper_clump x1, oritech:small_copper_clump x3, oritech:small_gold_clump x3 in exactly 40 ticks for exactly 10240 FE, buffer 0
  minecraft:raw_gold -> oritech:gold_clump x1, oritech:small_gold_clump x3, oritech:small_copper_clump x3 in exactly 40 ticks for exactly 10240 FE, buffer 0
  oritech:raw_nickel -> oritech:nickel_clump x1, oritech:small_nickel_clump x3, oritech:small_platinum_clump x2 in exactly 40 ticks for exactly 10240 FE, buffer 0
PASS: ... EXIT:0
```
```
  SELFTEST_GRINDERRAW: expecting one more tick's FE than the craft spends (selftest: must fail)
FAIL: ENERGY is '0', expected '256'
EXIT:1
```

The raw claims are fail-capable four ways: each case is primed with exactly `40 x 256 FE` (a slower
machine starves unfinished, a faster one leaves FE), all three output slots are asserted against
the jar's file (counts included - nickel's third is x2), the input must be emptied, and
`SELFTEST=grinderraw` inverts the buffer expectation and exits 1. The cobblestone control is GI's
in the same run: no grinder file names it and a refusal spends nothing.

Upstream-defect check: none found. The four files are internally consistent (the tag names a
carried raw item, every result is a carried item, 40 ticks is positive), so no upstream report is
warranted.

Visual: screenshots read-open 1 frame, sha256 f8d744f503507f1d1e3425f2caadda0cc0efecf3aaf2d1faa2e44a51d57aebdb, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 from `gh-slice.sh route`: GH queued because active 25 >= limit 20, Cloudflare platform-ineligible for slices, Sengi credits-exhausted, Groundbox quota-exhausted, CircleCI token invalid/suspended); single backend: no other backend tried

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `grinder/raw/{iron,copper,gold,nickel}` | tested | GK: exactly 40 ticks, exactly 10,240 FE, three exact output slots, input emptied, buffer 0 |
| `c:raw_materials/{iron,copper,gold,nickel}` | tested | GK: each tag ingredient resolves through `feed` of its raw item |
| `oritech:{iron,copper,gold,nickel}_clump`, `oritech:small_{iron,copper,gold,nickel,platinum}_clump` | tested | GK: the outputs read back from all three slots |
| `grinder/raw/platinum` | not ported | no `time` field (the parser refuses it); recorded above |
| the cobblestone refusal | tested | GI: progress 0, recipe none, all 10,240 FE kept |
| `recipe:oritech:grinder` (the other 87) | not ported | unchanged (slice 11): another mod's items, absent items, or `c:` tags with no values here |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.57)

> The Fragment Forge's raw-ore files: the four `grinder/raw/*` files are
> carried, so one raw ore of iron, copper, gold or nickel - through its
> `c:raw_materials` tag - fills all three output slots with its clump and two
> small clumps in exactly 40 ticks for exactly 10,240 FE with the input
> emptied and the buffer at 0. Covered by one derivation pin and a
> carried-data pin, fail-capable in game with a cobblestone refusal that keeps
> its FE and the `SELFTEST=grinderraw` inversion (`ENERGY is '0', expected
> '256'`). Package 630,791 B, sha256
> `242acf3ef773d50403074f6c322e7869cda428df2eb6181900a54283f41484c6`.

## Next slice

**The Fragment Forge's remaining family sweep at the current pin.** Gap line:
this slice's coverage row `recipe:oritech:grinder (the other 87) | not
ported | unchanged (slice 11)`. Re-derive the jar's 114 `grinder/**` files
against `ports/_shared/licence-cache/oritech-neoforge-1.21.1-1.2.13.jar` and
the carried ids: the families left are the gem/plastic/another-mod inputs,
each with one recorded reason. If the sweep leaves nothing workable, the
next family is the surviving standing gaps: the fuel generator's uncarried
fluids, the hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less
crop query (`blocked(no-bonemeal-validity-query)`) and the comparator modes
(`blocked(no-addon-mode-control)`), each re-checked at the pin before
dispatch. The in-game assertion that would prove a swept file: an assembled
Fragment Forge fed its ingredient with exactly its declared cost primed
leaves each declared result in its own output slot in exactly its declared
time with the input emptied and the buffer at 0, and a `SELFTEST` inversion
fails EXIT:1 naming the observed FE.

## Slice 50 - the Fragment Forge's remaining family sweep (0.2.58, SDK 7ec3f5b)

**Why this family:** the notes tail named it: *"The Fragment Forge's remaining family sweep."* Gap
line: slice 49's coverage row `recipe:oritech:grinder (the other 87) | not ported | unchanged
(slice 11)`. Every one of the jar's 114 `grinder/**` files was re-derived against the carried ids:
**45 resolve** (the 31 carried before plus 14 new) and 69 keep a reason. Version 0.2.57 ->
**0.2.58** (verified unused at the gate: registry `main` head was 0.2.56 - our own published
package - and PR #3165 carries 0.2.57; no other open `submit/oritech-*` PR).

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (14 more `oritech:grinder` files and 14 jar tags). No renderer,
no GUI, no new block, no new item, no new machine rule.

### The gate (jar re-derived)

Jar: `oritech-neoforge-1.21.1-1.2.13.jar`, sha256
`32600bf5b08fcf6d4a49e557f90ee45b238098170777872c8919d9fdb0a1b828` (5,184 entries),
`ports/_shared/licence-cache/`.

Method: each `data/oritech/recipe/grinder/**/*.json` parsed for its one ingredient, its 1-3
results and its time, then resolved against this package's items (`assets/<ns>/items/<name>.json`)
and item tags (`data/<ns>/tags/item/**`, nested tags followed) plus the engine's 26.3 vanilla
registry (`registries.json` of the prepared 26.3 root). For a tag the jar itself ships, its own
file was read too - a tag is carryable when at least one of its values exists here.

| Family | Files | Verdict | Why |
|---|---:|---|---|
| `grinder/dyes/*` | 10 | **carried** | the jar's own `c:raw_materials/dyes/<colour>` tags; every value is a 26.3 item (poppy, ink_sac, lapis_lazuli, ...) -> one vanilla dye, 120 ticks |
| `grinder/ore/nickel` | 1 | **carried** | the jar's `c:ores/nickel` names the port's two nickel ore blocks (`nickel_ore`, `deepslate_nickel_ore`) -> 2 raw nickel + 1 raw platinum, 40 ticks |
| `grinder/recycle/{diamond,iron_dust,netherite_scrap}` | 3 | **carried** | the jar's own `oritech:recyclable/*` tool tags; every value is a 26.3 item -> diamond / iron dust / netherite scrap, 120 ticks |
| already carried (slices 11, 47, 48, 49) | 31 | carried | unchanged |
| `grinder/compat/*` | 49 | not ported | another mod's items (`ae2:`, `create:`, `mekanism:`, `immersiveengineering:`, ...) |
| `adamant`, `biobasic`, `biosteel`, `duratium`, `electrum`, `energite`, `hay_block`, `packagedwheatbio`, `pearl_enderic`, `quartz`, `steel`, `stone_enderic`, `uranium`, `uraniumcrystal`, `uraniumore` | 15 | not ported | their result (or ingredient) is an Oritech item this package does not declare: `*_dust` of adamant/biosteel/duratium/electrum/energite/steel/uranium/quartz/plutonium, `oritech:biomass`, `oritech:enderic_compound`, `packed_wheat`, `uranium_crystal`, `deepslate_uranium_ore` |
| `grinder/ore/platinum`, `grinder/raw/platinum` | 2 | not ported | no `time` field -> `GrinderError::BadTime` (the parser refuses) |
| `grinder/{gravel,red_sand,sand_from_sandstone}` | 3 | not ported | NeoForge convention tags the jar does not ship (`c:cobblestones`, `c:sandstone/*`): no membership to carry |
| **total** | **114** | **45 carried / 69 refused** | |

Energy: 120 ticks x 256 FE a tick (`fragmentForgeData.energyPerTick`) = exactly **30,720 FE** for
the dye and recycle files; the nickel-ore file is 40 ticks = exactly **10,240 FE**.

### What was added

- `tools/carry_content.py`: the 14 recipe paths in `REWRITTEN_RECIPES` and 14 jar tag files in
  `JAR_TAG_FILES`, carried from the jar's own bytes with each value kept only when it is a
  `minecraft:` id or an id this package declares (`carried_tag`). `--check` -> `789 files, 0 differ`
  (was 761).
- `src/support.rs`: the carried grinder count pin 31 -> **45** and, for the three families, the
  shape of each file (tag, time, results; the nickel ore's two results).
- `src/runtime.rs`: `an_ore_nickel_grinder_file_makes_two_raw_nickel_and_one_raw_platinum_for_10240_fe`,
  `a_dye_grinder_file_makes_its_one_dye_in_120_ticks_for_30720_fe`,
  `a_recycle_grinder_file_makes_its_result_in_120_ticks_for_30720_fe`.
- `tools/e2e.sh`: `grinder_tag_case` and the phase **GL** (after GD, so the inverted leg reaches its
  marker inside the template's per-attempt cap), the `SELFTEST=grindertag` / `SELFTEST_GRINDERTAG=1`
  inversion after the first case, `ctl screenshot "$SHOT_DIR/fragment-forge-ore-nickel.png"`, the
  header's SELFTEST line and the PASS summary clause.
- `horizon-mod.toml` **0.2.58** and its description; `README.md` (version, the Fragment Forge
  bullet, the test count); `CONTENT.md` (789 files and the slice 50 section); `PLAN-slice50.md`.

### Deviations (slice 50)

1. **The runtime derivation pin passed first** - the grinder parser already reads one tag
   ingredient, up to three results with counts and a time - so the honest red is the hosted
   ladder's carried grinder count pin (run 50571940841: 31 found, expected 45), not a faked unit
   red.
2. **`ore/platinum` and `raw/platinum` stay refused**: no `time` field (the parser refuses; their
   results are carried items).
3. **The other 69 keep their reasons** (above); the 15-file family would need the missing Oritech
   dusts/items carried first.
4. **Run 50572652828 was a scheduling stop, not a port verdict.** Its default leg was green with
   all 14 GL cases and captured both frames, but its inverted leg hit the template's 2400 s
   per-attempt cap three times before reaching the GL marker (GL then sat at tick ~43.8k of ~90k).
   GL was moved before GE and its inversion to the first case; run 50590839715 is the record.
5. **`Cargo.toml`'s package version stays 0.2.32**: the mod's version is `horizon-mod.toml`'s
   (the file's own comment), as every earlier slice left it.
6. Standing: the fuel generator (uncarried fluids), the splicer GUI button (slice 23), the
   hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop query
   (`blocked(no-bonemeal-validity-query)`), the comparator modes (`blocked(no-addon-mode-control)`)
   and the augment stations (`blocked(no-augment-insertion-surface)`).

### TDD

| Step | Result | Log |
|---|---|---|
| gate (sweep, per-part verdicts) | cited above | this section |
| hosted red (run 50571940841, push at head a89df52) | fmt EXIT:0; **309 tests: 308 passed, 1 failed** - exactly the carried grinder count pin (31 found, expected 45); clippy not reached; e2e **skipped** by the `needs: ladder` gate | `run-50571940841/` |
| hosted green 1 (run 50572652828, head cccd184, `selftest_name=grindertag`, superseded) | ladder success; 309 passed; default e2e **PASS + EXIT:0** (all 14 GL cases); inverted leg timed out 3x at 2400 s before the marker; package 639,713 B `26a0161d...` deployed | `run-50572652828/` |
| hosted green final (run 50590839715, ubuntu-24.04, head 106e1fb, `selftest_name=grindertag`, dispatched with the manual template form `gh workflow run test-pipeline.yml -f selftest_name=grindertag -f runner_label=ubuntu-24.04`) | ladder success; fmt EXIT:0, clippy EXIT:0 (**0 warnings**), **309 passed**; default e2e **PASS + EXIT:0**; inverted `SELFTEST=grindertag` **FAIL + EXIT:1** (`ENERGY is '0', expected '256'`) | `run-50590839715/` |
| unit | **309 passed**, 0 failed (306 baseline + 3 new derivation tests) | `unit.log` (run 50590839715) |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `fmt.log`, `clippy.log` (run 50590839715) |
| package x2 (0.2.58) | hosted, byte-identical **639,713 B**, sha256 `26a0161d...4cfbc353`, `BUILD_CMP=identical`, SDK_PIN `7ec3f5b`; deployed by the mirror | `package-manifest.txt`, `package-deployed.txt` (run 50590839715) |
| check + fits | EXIT:0, `7ec3f5b  made for` | `package-check.log`, `package-fits.log` |

### In-game verdicts (0.2.58 code, hosted run 50590839715)

```
== GL: the swept families - each jar tag file crafts its declared result ==
  oritech:nickel_ore -> oritech:raw_nickel x2, oritech:raw_platinum x1 in exactly 40 ticks for exactly 10240 FE, buffer 0
  ... ten dye files, each -> minecraft:<colour>_dye x1 in exactly 120 ticks for exactly 30720 FE, buffer 0
  minecraft:iron_axe -> oritech:iron_dust x1 in exactly 120 ticks for exactly 30720 FE, buffer 0
  minecraft:diamond_axe -> minecraft:diamond x1 ...
  minecraft:netherite_axe -> minecraft:netherite_scrap x1 ...
PASS: ... EXIT:0
```
```
  SELFTEST_GRINDERTAG: expecting one more tick's FE than the craft spends (selftest: must fail)
FAIL: ENERGY is '0', expected '256'
EXIT:1
```

The swept claims are fail-capable four ways: each case is primed with exactly its declared cost (a
slower machine starves unfinished, a faster one leaves FE), every output slot is asserted against
the jar's file, the input must be emptied and the buffer must be 0, and `SELFTEST=grindertag`
inverts the first case's buffer expectation and exits 1. The cobblestone control is GI's in the
same run: no grinder file names it and a refusal spends nothing.

Upstream-defect check: none found. Every value of the carried tags exists at 26.3, every result is
a carried or vanilla item, and every time is positive, so no upstream report is warranted.

Visual: screenshots read-open 2 frame(s), sha256 4c40d4b97a21e48587930163317935a6b14dc1c55e87f557d0968138fb27d651 28cae1e24060bf668378a2170a5adf182b10af0c9ce98477f6c83d2af03174e1, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 from the red dispatch 50571940841; the green run 50590839715 was dispatched with the manual template form gh workflow run test-pipeline.yml -f selftest_name=grindertag -f runner_label=ubuntu-24.04); single backend: no other backend tried

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `grinder/dyes/*` (10) | tested | GL: exact dye, 120 ticks, 30,720 FE, input emptied, buffer 0 |
| `c:raw_materials/dyes/*` (10) | tested | GL: each tag's fed member resolves through the grinder |
| `grinder/ore/nickel` | tested | GL: 2 raw nickel + 1 raw platinum, 40 ticks, 10,240 FE |
| `c:ores/nickel` | tested | GL: `oritech:nickel_ore` resolves through the tag |
| `grinder/recycle/*` (3) | tested | GL: diamond / iron dust / netherite scrap, 120 ticks, 30,720 FE |
| `oritech:recyclable/*` (3) | tested | GL: one fed member each resolves |
| `grinder/ore/platinum`, `grinder/raw/platinum` | not ported | no `time` field |
| `grinder/compat/*` (49) | not ported | another mod's items |
| the 15 result/ingredient files | not ported | their Oritech result/ingredient is not carried |
| `grinder/{gravel,red_sand,sand_from_sandstone}` | not ported | convention tags the jar does not ship |
| `recipe:oritech:grinder` (the other 69) | not ported | one reason per family above |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.58)

> The Fragment Forge's remaining family sweep: ten dye files (the jar's plant
> tags into one vanilla dye), the nickel-ore file (the jar's `c:ores/nickel`
> over the port's two nickel ores into two raw nickel and one raw platinum) and
> three recycle files (the jar's tool tags into diamond, iron dust or
> netherite scrap) are carried with the jar's own item tags - 45 of the jar's
> 114 grinder files now resolve. Covered by the carried-grinder pin and three
> derivation tests, fail-capable in game with the exact-FE prime and the
> `SELFTEST=grindertag` inversion (`ENERGY is '0', expected '256'`). Package
> 639,713 B, sha256
> `26a0161dc4f7482f126504989070de9c5126015352a29c29a5f79a0a4cfbc353`.

## Next slice

**The Fragment Forge's alloy dusts.** Gap line: this slice's coverage row
`the 15 result/ingredient files | not ported | their Oritech result/ingredient
is not carried`. Three of them - `grinder/adamant.json`, `grinder/electrum.json`
and `grinder/steel.json` - need only their result dust carried (their
ingredients are the carried `c:ingots/{adamant,electrum,steel}` tags), and the
jar has each dust's item model and texture. The in-game assertion that would
prove it: an assembled Fragment Forge fed one `oritech:steel_ingot`, primed
with exactly 10,240 FE, leaves exactly one `oritech:steel_dust` in out0 in
exactly 40 ticks with the input emptied and the buffer at 0, and a `SELFTEST`
inversion fails EXIT:1 naming the observed FE. If the gate refuses the family
(no definition route, or the items are unreachable), the next family is the
standing gaps: the hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the
age-less crop query (`blocked(no-bonemeal-validity-query)`) and the comparator
modes (`blocked(no-addon-mode-control)`), each re-checked at the pin before
dispatch.

## Slice 51 - the Fragment Forge's alloy dusts (0.2.59, SDK 7ec3f5b)

**Why this family:** the notes tail named it: *"The Fragment Forge's alloy dusts."* Gap line: slice
50's coverage row `the 15 result/ingredient files | not ported | their Oritech result/ingredient is
not carried`. Re-derived at the gate against
`oritech-neoforge-1.21.1-1.2.13.jar`: three of the fifteen need only their result dust declared -
`grinder/adamant.json`, `grinder/electrum.json`, `grinder/steel.json` (each one result, time 40).
`adamant.json`'s ingredient is the **item** `oritech:adamant_ingot` (the brief's summary said
`c:ingots/adamant`; the artefact wins and no such tag is needed); electrum and steel take the
already carried `c:ingots/{electrum,steel}` tags. The jar ships each dust's item model and texture;
none of the three was declared here, which is why the files were refused. Version 0.2.58 ->
**0.2.59** (verified unused at the gate: registry `main` head was 0.2.58 - our own published
package, sha `26a0161d…` - with no open GitHub PR for oritech; the two open GitLab MRs !1937 and
!1806 carry 0.2.16 branches, not this version).

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
**machines** shape this slice needs (three more `oritech:grinder` files and three dust items).

### The gate (jar re-derived)

Jar: `oritech-neoforge-1.21.1-1.2.13.jar`, sha256
`32600bf5b08fcf6d4a49e557f90ee45b238098170777872c8919d9fdb0a1b828` (5,184 entries),
`ports/_shared/licence-cache/`.

| Family | Files | Verdict | Why |
|---|---|---:|---|
| `grinder/adamant.json` | 1 | **carried** | ingredient `oritech:adamant_ingot` (carried item) -> 1 adamant dust, 40 ticks |
| `grinder/electrum.json` | 1 | **carried** | `c:ingots/electrum` (carried tag: `oritech:electrum_ingot`) -> 1 electrum dust, 40 ticks |
| `grinder/steel.json` | 1 | **carried** | `c:ingots/steel` (carried tag: `oritech:steel_ingot`) -> 1 steel dust, 40 ticks |
| already carried (slices 11, 47, 48, 49, 50) | 45 | carried | unchanged |
| the other 12 of the 15-file family (`biobasic`, `biosteel`, `duratium`, `energite`, `hay_block`, `packagedwheatbio`, `pearl_enderic`, `quartz`, `stone_enderic`, `uranium`, `uraniumcrystal`, `uraniumore`) | 12 | not ported | their result or ingredient is an Oritech item this package does not declare (`*_dust` of biosteel/duratium/energite/uranium/quartz/plutonium, `oritech:biomass`, `oritech:enderic_compound`, `packed_wheat`, `uranium_crystal`, `deepslate_uranium_ore`) |
| `compat/*` | 49 | not ported | another mod's items |
| `ore/platinum`, `raw/platinum` | 2 | not ported | no `time` field -> `GrinderError::BadTime` |
| `gravel`, `red_sand`, `sand_from_sandstone` | 3 | not ported | NeoForge convention tags the jar does not ship |
| **total** | **114** | **48 carried / 66 refused** | |

Energy: 40 ticks x 256 FE a tick (`fragmentForgeData.energyPerTick`) = exactly **10,240 FE**,
the same as the dust and raw families.

### What was added

- `tools/carry_content.py`: three item entries in `ITEMS` (`adamant_dust`, `electrum_dust`,
  `steel_dust` - each carries the jar's own item model and texture, its 26.3 item definition, its
  `horizon/item` declaration on the `minecraft:iron_ingot` template and its lang name) and three
  recipe paths in `REWRITTEN_RECIPES` (bare-ingredient form). `--check` -> `804 files, 0 differ`
  (was 789).
- `src/support.rs`: the carried grinder count pin 45 -> **48**, plus per-file shape assertions for
  the three alloy files (time 40, the ingot item or its `c:ingots` tag, one dust).
- `src/runtime.rs`: `an_alloy_dust_grinder_file_turns_its_ingot_into_one_dust_in_40_ticks_for_10240_fe`
  (all three files parse: ingredient, one dust result, 40 ticks, exactly 10,240 FE; the steel file
  through the real tick loop, finished on the fortieth tick with the buffer at 0).
- `tools/e2e.sh`: phase **GM** after GL (three `grinder_tag_case` runs), the
  `SELFTEST=grinderalloy` / `SELFTEST_GRINDERALLOY=1` inversion after the first (steel) case,
  `ctl screenshot "$SHOT_DIR/fragment-forge-steel-dust.png"`, the header's SELFTEST line and the
  PASS summary clause.
- `horizon-mod.toml` **0.2.59** and its description; `README.md` (version, the Fragment Forge
  bullet, the test count); `CONTENT.md` (804 files and the slice 51 section); `RECEIPT.md`;
  `PLAN-slice51.md`.

### Deviations (slice 51)

1. **The runtime derivation test passed first** - the grinder parser already reads an item
   ingredient, one result and a time - so the honest red is the hosted ladder's carried grinder
   count pin (run 50603742629: 45 found, expected 48), not a faked unit red.
2. **Run 50603276474 was a formatting red, not a TDD red.** `cargo fmt --check` failed on the new
   runtime test's line wrapping (two diffs, no test ran); the file was reformatted per the log and
   re-pushed.
3. **`c:ingots/adamant` is not carried and not needed**: `grinder/adamant.json` names the ingot
   item directly. The jar's `c:dusts/*` tags are not carried either: no carried recipe names them.
4. **`Cargo.toml`'s package version stays 0.2.32**: the mod's version is `horizon-mod.toml`'s
   (the file's own comment), as every earlier slice left it.
5. Standing: the fuel generator (uncarried fluids), the splicer GUI button (slice 23), the
   hunter-mode cycle (`blocked(no-hunter-mode-cycle)`), the age-less crop query
   (`blocked(no-bonemeal-validity-query)`), the comparator modes (`blocked(no-addon-mode-control)`)
   and the augment stations (`blocked(no-augment-insertion-surface)`).

### TDD

| Step | Result | Log |
|---|---|---|
| gate (jar re-derived, per-file verdicts) | cited above | this section |
| fmt red (run 50603276474, push at head f55e5f3) | `cargo fmt --check` EXIT:1 on the new runtime test's wrapping; no test ran | `run-50603276474/` |
| hosted red (run 50603742629, push at head 95998ff) | fmt EXIT:0; **309 tests: 309 passed, 1 failed** - exactly the carried grinder count pin (45 found, expected 48); e2e **skipped** by the `needs: ladder` gate | `run-50603742629/` |
| hosted green final (run 50604539148, ubuntu-24.04, head 126216f, `selftest_name=grinderalloy`, dispatched with the manual template form `gh workflow run test-pipeline.yml -f selftest_name=grinderalloy -f runner_label=ubuntu-24.04`) | ladder success; fmt EXIT:0, clippy EXIT:0 (**0 warnings**), **310 passed**; default e2e **PASS + EXIT:0**; inverted `SELFTEST=grinderalloy` **FAIL + EXIT:1** (`ENERGY is '0', expected '256'`) | `run-50604539148/` |
| unit | **310 passed**, 0 failed (309 baseline + 1 new derivation test) | `unit.log` (run 50604539148) |
| fmt + clippy (`-D warnings`) | EXIT:0 / EXIT:0 | `fmt.log`, `clippy.log` (run 50604539148) |
| package x2 (0.2.59) | hosted, byte-identical **647,866 B**, sha256 `81d98e69…151f50cc`, `BUILD_CMP=identical`, SDK_PIN `7ec3f5b`; deployed by the mirror | `package-manifest.txt`, `package-deployed.txt` (run 50604539148) |
| check + fits | EXIT:0, `7ec3f5b  made for` | `package-check.log`, `package-fits.log` |

### In-game verdicts (0.2.59 code, hosted run 50604539148)

```
== GM: the alloy dusts - one alloy ingot becomes its dust in 40 ticks for exactly 10,240 FE ==
  oritech:steel_ingot -> oritech:steel_dust x1 in exactly 40 ticks for exactly 10240 FE, buffer 0
  oritech:adamant_ingot -> oritech:adamant_dust x1 in exactly 40 ticks for exactly 10240 FE, buffer 0
  oritech:electrum_ingot -> oritech:electrum_dust x1 in exactly 40 ticks for exactly 10240 FE, buffer 0
PASS: ... EXIT:0
```
```
  SELFTEST_GRINDERALLOY: expecting one more tick's FE than the craft spends (selftest: must fail)
FAIL: ENERGY is '0', expected '256'
EXIT:1
```

The alloy claims are fail-capable four ways: each case is primed with exactly `40 x 256 FE` (a
slower machine starves unfinished, a faster one leaves FE - the mid-craft readout showed
6,656 FE at progress 14), the output slot is asserted against the jar's file, the input must be
emptied and the buffer must be 0, and `SELFTEST=grinderalloy` inverts the steel case's buffer
expectation and exits 1 naming the observed FE.

Upstream-defect check: none found. Each file is internally consistent (the ingredient is a carried
item or tag, the result dust is declared, 40 ticks is positive), so no upstream report is warranted.

Visual: screenshots read-open 3 frame(s), sha256 8500644c360503ac9f26885ee06445b9710e96fe2eef7d3e8320afd46c4e6efa 476ea3103a58e675d730b8b727947bd7aab33b917ef8535441f9417c8084809d cacf8e83458e8c960bd16e87b8635987d5cb1d8ace9ccbfdaa6095f4aa126eb8, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04 from the red dispatch 50603742629; the green run 50604539148 was dispatched with the manual template form gh workflow run test-pipeline.yml -f selftest_name=grinderalloy -f runner_label=ubuntu-24.04); single backend: no other backend tried

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| `grinder/adamant.json` | tested | GM: adamant ingot (item ingredient) -> one adamant dust, 40 ticks, 10,240 FE, input emptied, buffer 0 |
| `grinder/electrum.json` | tested | GM: c:ingots/electrum member -> one electrum dust |
| `grinder/steel.json` | tested | GM: c:ingots/steel member -> one steel dust |
| `oritech:{adamant,electrum,steel}_dust` | tested | GM: each output read back from out0; each item given and fed as its ingot's result |
| the other 12 of the 15-file family | not ported | their Oritech result/ingredient is not carried (recorded above) |
| `recipe:oritech:grinder` (the other 66) | not ported | one reason per family above |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.59)

> The Fragment Forge's alloy dusts: the adamant, electrum and steel dust
> items are carried from the jar (their own models and textures), and the
> three grinder files that make them, so one alloy ingot - the adamant item
> or the electrum/steel `c:ingots` tag - becomes its dust in exactly 40
> ticks for exactly 10,240 FE. Covered by the carried-grinder pin (48) and
> one derivation test, fail-capable in game with the exact-FE prime and the
> `SELFTEST=grinderalloy` inversion (`ENERGY is '0', expected '256'`).
> Package 647,866 B, sha256
> `81d98e69d6ce56845ffad6ea90399750a4d37fbf16fed32979b5ed0e151f50cc`.

## Next slice

**The Fragment Forge's last resolvable files, or a standing gap at the pin.** Gap line:
this slice's coverage row `the other 12 of the 15-file family | not ported | their Oritech
result/ingredient is not carried`. The twelve wait on items this package does not declare -
`*_dust` of biosteel, duratium, energite, uranium, quartz and plutonium, `oritech:biomass`,
`oritech:enderic_compound`, `packed_wheat`, `uranium_crystal`, `deepslate_uranium_ore` - so
the workable family would be one whose item has a carried ingredient chain (e.g. a
`biosteel_dust` if its ingot ever becomes reachable). If the sweep leaves nothing workable,
the next family is a standing gap re-checked at the pin: the **comparator modes**
(`blocked(no-addon-mode-control)`), the **hunter-mode cycle** (`blocked(no-hunter-mode-cycle)`)
or the **age-less crop query** (`blocked(no-bonemeal-validity-query)`). The in-game assertion
that would prove a comparator-mode slice: a machine with a Control Unit Addon in its slot and
a redstone block beside it reads `redstone disabled` from `ctl info`, and after
`/oritech` sets a mode the same readout names it while the gate still holds - and the
`SELFTEST` inversion fails EXIT:1 naming the observed FE.

## Slice 52 - the Control Unit Addon's comparator modes (0.2.60, 2026-12-20)

**Why this family**, from this file's standing gaps: *"the Control Unit Addon's four comparator
modes as blocked because the pin has no addon-mode control"*. Slice 6 shipped the input gate
(`INPUT_CONTROL`) and recorded the other four modes `blocked(no-addon-mode-control)`; the gap was
re-checked at pin `7ec3f5b`.

**Class + tier** unchanged: class `content`, tier `deep` (`ports/ledger.csv`), delivered in the
machines shape (block parts, saved ints, one comparator mirror). No renderer, no dimension, no
energy network; the addon's screen stays unported (deviation 1).

### The pin's surface (gate evidence, `7ec3f5b`)

- `surface.json`: `part:block` carries `hook:has_analog_output`, `hook:analog_output`,
  `hook:block_signal` and `hook:is_signal_source`; `part:block_entity` carries `hook:screen`,
  `hook:screen_draw`, `hook:screen_click` and `hook:menu_button`; `part:menu` carries
  `hook:menu_screen` and `hook:menu_slot_rules`, and the `menus` host area has `open_menu`
  (a native chest-like menu whose clicks come back through `menu_clicked`). Both halves are
  expressible at this pin.
- `horizon-world/src/level/redstone.rs:432-446` reads a mod block through
  `adjust_has_analog_output`/`adjust_analog_output`; the `face` a hook sees is the comparator's
  side (`diode_input_signal` passes `facing.opposite()`).
- The one pin limit that shapes the port: a `BlockPart` gets a `&dyn LevelHost`, which can read a
  `BlockEntityRef` but cannot resolve one from a position (only a `Host` can, through
  `block_entity(level, pos)`). The machine's tick therefore mirrors the strength into a cache the
  Part reads, the shape actuallyadditions uses at this pin too.
- Verdict: `blocked(no-addon-mode-control)` is retired as a pin gap. What remained is the port's
  no-GUI (the selector is the addon's screen upstream) and the machine-side values; both are
  recorded below.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13)

| Value | Upstream | This port |
|---|---|---|
| the modes | `RedstoneAddonBlockEntity.RedstoneMode`: `OUTPUT_POWER`, `OUTPUT_SLOT`, `OUTPUT_PROGRESS`, `OUTPUT_ACTIVE`, `INPUT_CONTROL` (ordinal order) | `RedstoneMode`, the same order, `InputControl` the default |
| the saved mode | `nbt.putInt("mode", activeMode.ordinal())` on the addon block entity | `oritech.redstone_mode` on the controller machine (this addon has no block entity) |
| the monitored slot | `nbt.putInt("slot", monitoredSlot)` | `oritech.redstone_slot` |
| power | `(int)((energy / (float) capacity) * 15)` | `comparator_energy` |
| slot | `(int)((stack.getCount() / (float) maxStackSize) * 15)`, 0 for an empty or absent slot | `comparator_slot` |
| progress | `(int)((progress / (float) recipe.getTime() * speedMultiplier) * 15)` | `comparator_progress` |
| active | `isActivelyWorking() ? 15 : 0`, `isActivelyWorking = level.getGameTime() - lastWorkedAt < 15` | `comparator_active(progress > 0)` |
| the gate | `setRedstonePowered` returns early unless `INPUT_CONTROL` | only `input` gates |
| the source | `hasAnalogOutputSignal` true, `getAnalogOutputSignal` = `currentOutput`, `isSignalSource` true | the `has_analog_output` / `analog_output` / `is_signal_source` BlockParts on the addon |

### What was added

- **`src/runtime.rs`**: `RedstoneMode` (`from_ordinal`, `ordinal`, `name`, `parse`),
  `ComparatorValues`, `comparator_energy`, `comparator_slot`, `comparator_progress`,
  `comparator_active` and `comparator_value`. Three tests pin the ordinals and the default, the
  four ratios with exact values (6 at 10,000/25,000; 7 at 32/64; 3 at 50/100 with speed 0.5) and
  the mode dispatch.
- **`src/support.rs`**: `KEY_REDSTONE_MODE`/`KEY_REDSTONE_SLOT`, `redstone_mode`,
  `store_redstone_mode`, `redstone_monitored_slot`; the gate functions read the mode and gate
  only in `input` mode; the analog mirror (`ANALOG`, `analog_at`, `publish_analog`,
  `publish_comparator`, `comparator_values`) with the `OutputSignal` neighbour wake and a
  world-lifecycle clear; `publish_comparator` at the nine `addon_tick` machines, the lava
  generator and the laser arm; `set_addon_mode` for the command. Two tests (the saved round
  trip and an unpublished addon reading 0).
- **`src/lib.rs`**: `oritech mode <pos:block_pos> <mode:word> [slot:integer]` (op) and the
  `RedstoneAddonPart` BlockPart on `oritech:machine_redstone_addon`.
- **`tools/e2e.sh`**: `dust_power`/`expect_power`, phases MX1/MX2, `SELFTEST=comparator` (the
  comparator-modes screenshot in the same default leg).
- `horizon-mod.toml` **0.2.60** and its description; `README.md`; `RECEIPT.md`; `PLAN-slice52.md`.

### Deviations (slice 52)

1. **The mode is selected by the op command, not the addon's screen.** Upstream cycles it in
   `RedstoneAddonScreen`; this port has no GUI, so `/oritech mode` is the control, the same
   harness stand-in `/oritech slot` and `/oritech energy` already are (lib.rs's own note).
2. **One mode per machine.** Upstream saves mode and monitored slot on each addon block entity;
   here the controller machine saves one pair, because the addon has no block entity.
3. **The mirror is one tick old.** The values come from the state the tick loaded, before it
   advances; upstream's addon block entity also ticks in an arbitrary order against its machine.
4. **`active` is progress remains.** Upstream's `isActivelyWorking` is a 15-tick window since the
   last work tick, so a starved machine reads 15 here and drops to 0 upstream after 15 ticks.
5. **The progress target is re-derived from the loaded input** (a generator reads its remaining
   burn over `max_burn`); a machine whose input no longer matches reads 0, as an empty
   `currentRecipe` does upstream.
6. **The mirror follows the fitted addon slots, not the extended scan.** An addon offered
   through an extender gates (slice 28+) but does not mirror.
7. **The flag is re-derived every tick** (slice 6 deviation 2 stands): upstream can hold a stale
   `disabledViaRedstone` across a mode change until the next neighbour change; this port
   releases or gates at once.
8. **The Splicer's addon slot has no redstone gate at all** (pre-existing; not this family).

### TDD

| Step | Result | Log |
|---|---|---|
| red (hosted, run 50622557335, head `bbf39fc`) | 311 passed, **4 failed** - exactly the four new tests, each at `todo!()`; e2e skipped by the `needs: ladder` gate | `run-50622557335/unit.log` |
| green (hosted, run 50652594312, `selftest_name=comparator`) | ladder success; fmt EXIT:0, clippy EXIT:0 (**0 warnings**), **315 passed**; default e2e **PASS + EXIT:0**; inverted `SELFTEST=comparator` **FAIL + EXIT:1** (`POWER is '6', expected '7'`) | `run-50652594312/` |
| package x2 (0.2.60) | hosted, byte-identical **655,382 B**, sha256 `3a50c141…17df97`, `BUILD_CMP=identical`, SDK_PIN `7ec3f5b`; deployed by the mirror | `package-manifest.txt`, `package-deployed.txt` |
| check + fits | EXIT:0 x2, `7ec3f5b  made for` | `package-check.log`, `package-fits.log` |
| shot gate | `SHOT_GATE=PASS run=50652594312 frames=4` | `shot-gate.txt` |

Earlier reds that are not TDD reds: 50620351116 and 50626539126 failed `fmt` (line wrapping
fixed by hand - rustfmt is not run on this host); 50621466573 failed to compile (one missed
`laser_arm_disabled` caller in `fire_lasers`, fixed); 50627612588 passed the ladder and the
default e2e and deployed these package bytes, but its inverted leg was rejected because the
harness printed `(this must fail)` where the workflow greps `(selftest: must fail)` - the
marker was corrected.
A first green, run 50640903897, built the same source except the embedded README's test
count (310, stale after this slice's five new tests) and deployed package sha256
`3a50c141…17df97`; `verify-sdk-package.py` then reported `README.md differs`, so the
corrected README was pushed and the pipeline re-ran as 50652594312 (the README is
packed in the .hmod).

### In-game verdicts (0.2.60 code, hosted run 50652594312)

```
  power mode: 10,000/25,000 FE reads 6, a full buffer 15
  slot mode: 64 bone reads 15, 32 reads 7, an empty slot 0
  info(24,100,0): Pulverizer at [24, 100, 0]: 0/25000 FE, progress 21 recipe oritech:pulverizer/bone, input minecraft:bone x1, out0 empty, out1 empty, addons redstone redstone enabled, t=9577
  progress mode: progress 21 of 100 ticks reads 3
  active mode: 15 while the bone crafts, 0 when it is done
  info(24,100,0): Pulverizer at [24, 100, 0]: 3464/25000 FE, progress 49 recipe oritech:pulverizer/bone, input minecraft:bone x1, out0 minecraft:bone_meal x6, out1 empty, addons redstone redstone disabled, t=10635
  a powered addon gates only in input mode: 53 progress and 3336 FE held for 40 ticks after the switch
PASS: ... and the Control Unit Addon's comparator modes read on a comparator beside it: power 6 at 10,000/25,000 FE and 15 full, slot 15/7/0 for 64/32/0 items, the frozen progress ratio and active 15 mid-craft then 0, and a powered addon gates only in input mode
```
```
  SELFTEST_COMPARATOR: expecting one more than the buffer's ratio (selftest: must fail)
FAIL: POWER is '6', expected '7'
EXIT:1
```

The claims are fail-capable three ways: the comparator is a real vanilla comparator reading the addon's `analog_output` Part into redstone dust whose `power` state is read back (a wrong formula, a wrong source or a missing neighbour wake changes it); the `SELFTEST=comparator` inversion expects 7 where the buffer ratio is 6 and exits 1; and the mode split is a differential - the same powered addon lets the machine run in `power` mode (progress 42 -> 49 with the block present) and holds it in `input` mode (49 and 3,464 FE for 40 ticks).

Upstream-defect check: the stale `disabledViaRedstone` flag after a mode change is arguably a defect; this port's live re-derivation already avoids it (deviation 7), so no upstream report is warranted for a behaviour the port does not reproduce.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| the four comparator modes (`OUTPUT_POWER`/`SLOT`/`PROGRESS`/`ACTIVE`) | tested | MX1/MX2: a comparator beside the addon reads power 6/15, slot 15/7/0, the frozen progress ratio and active 15/0 |
| `has_analog_output` / `analog_output` / `is_signal_source` on the addon | tested | the dust's `power` state in MX1/MX2 is the comparator's read of the Part |
| the mode selector (the addon's screen) | not ported | deviation 1: the op command is the control |
| the other machines' comparator hosting | tested by one | the same `publish_comparator`/Part code path; MX proves the pulverizer |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 4 frame(s), sha256 e7159029b92df7dff91bb2c10fdeba57b30716ffc0fed06d7caf687fab1e78a3 9e74f34358d80db54e318bb07a3954c24ea02f06cf72d9039ba2e695380d4892 7bda7d4e5f6c53a052f65638a86a21781b742873eb1cff68f1f57e378bb42a76 ad080ceb990fc755ee3040299e6a35a807c347857048bc8a09754d6923c50cde, verdict recorded, PNGs deleted

CI: backend=github (every run on test/github-actions-oritech went straight to GitHub Actions: the push-triggered red/ladder runs and the manual template dispatch `gh workflow run test-pipeline.yml -f selftest_name=comparator -f runner_label=ubuntu-24.04` for run 50652594312; no gh-slice route decision was recorded because no backend routing was asked for); single backend: no other backend tried

## Changelog (0.2.60)

> The Control Unit Addon's four comparator modes: a comparator beside the
> addon reads the machine's buffer ratio (`power`), a monitored slot's
> fullness (`slot`), the recipe progress (`progress`) or the active state
> (`active`), selected with the op `/oritech mode` command (the addon's
> screen upstream; this port has no GUI); only `input` gates its machine.
> Covered by three runtime tests and two glue tests, proven in game with a
> real comparator and dust, and inverted with `SELFTEST=comparator`
> (`POWER is '6', expected '7'`). Package 655,382 B, sha256
> `9a10faa454d0724b9cc9545d354f719a466494f3c9ecadc186dea225aea0e195`.

## Next slice

**The hunter-mode cycle (`blocked(no-hunter-mode-cycle)`).** Gap line: slice 20
deviation 3 - only `HOSTILE_ONLY` is ported; upstream's `HOSTILE_NEUTRAL` and `ALL`
(`LaserArmBlockEntity` `:1014-1020`) and the designator click that cycles them
(`LaserTargetDesignator.java:46-49`) are not. This slice proved the same family's
control pattern (a mode saved by the machine or the arm, a real in-game
observation), and the designator click is a real player control, not a GUI one.
The in-game assertion that would prove it: with a hostile and a neutral mob
summoned in range of an assembled hunter arm, a designator click on the arm
cycles `HOSTILE_ONLY -> HOSTILE_NEUTRAL` (the neutral mob's health falls only
then), a second click `-> ALL`, and `SELFTEST_HUNTERMODE=1` inverts the neutral
mob's expected health so the leg fails EXIT:1 naming the observed value.

## Slice 53 - the hunter-mode cycle (0.2.61, 2026-12-21)

**The family:** slice 20's coverage row `hunter modes HOSTILE_NEUTRAL/ALL, designator
cycle | blocked(no-hunter-mode-cycle) | deviation 3` and the slice-52 report's
`## Next slice`, taken as written. Pin `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` +
mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0`, class `content`, tier `deep`,
delivered in the **machines** shape on the existing arm rig (the assembled arm, its
saved mode, the designator click). Version 0.2.60 -> **0.2.61**. No new content file:
the whole family is behaviour (`tools/carry_content.py --check` -> 804 files, 0 differ).

### Upstream hunter-mode semantics (re-derived from tree v1.2.13 `4069b6d` + jar)

| Fact | Upstream file | This port |
|---|---|---|
| the mode is a saved field, default `HOSTILE_ONLY` | `LaserArmBlockEntity.java:135` | `HunterMode`, default `HostileOnly` |
| saved as its ordinal 1..3 under `hunterTargetMode`; `fromValue` defaults to hostile | `:572`, `:604`, `:1031-1032` | `KEY_HUNTER_MODE`, `HunterMode::from_value` |
| `next()` is `(ordinal + 1) % 3` | `:1034-1035` | `HunterMode::next` |
| a designator click on a hunter-fitted arm cycles the mode **first** and returns SUCCESS | `LaserTargetDesignator.java:46-49` | `DesignatorAction::CycleHunter`, before the stored-position branches |
| `HOSTILE_ONLY` = `Enemy` | `:353-354` | `HunterClass::Monster` |
| `HOSTILE_NEUTRAL` = `Animal` without a love cause, `WaterAnimal`, `Enemy` | `:355-358` | Monster + Animal + WaterAnimal classes |
| `ALL` = every living entity | `:359` | every class |
| players are always targetable (chestplate charging) | `:350` | not ported (slice 20 deviation 3 stands) |

### What was added

- `src/runtime.rs`: `HunterMode` (`value`/`from_value`/`next`/`name`/`message`),
  `HunterClass` and `hunter_accepts` (`huntedTarget`), `DesignatorAction::CycleHunter`,
  and `designator_click`'s new `arm_hunter_mode` parameter (the branch order).
- `src/support.rs`: `KEY_HUNTER_MODE` (upstream's own key), `LaserArmSaved.hunter_mode`
  read/written through `laser_arm_state`/`store_laser_arm`, `hunter_takes` (the pin's
  `MobCategory` -> `HunterClass`), `fire_hunter`'s mode filter, the `hunter <mode>` field
  in the arm's readout, and `designator_use_on`'s cycle (the extended-scan hunter count,
  the mode write through `merge_data` and the jar's message).
- `tools/parse_info.py` learned the `HUNTER` field; `tools/e2e.sh` gained phase **LL2**
  and `SELFTEST=huntermode` (`SELFTEST_HUNTERMODE=1`), plus one screenshot in the same
  default leg. LL2 is one function, `hunter_mode_phase`, called at its spot in the main
  flow and - for the selftest only - early after the arena: the full scenario passes the
  hosted template's 2400 s per-attempt cap long before phase LL (measured three capped
  attempts in run 50675166515), so the inversion would never be reached there.

### Deviations (slice 53)

1. **The filter is the pin's `MobCategory`, not upstream's `Animal`/`WaterAnimal`/`Enemy`
   interfaces.** The pin reports a spawning category, so `HOSTILE_NEUTRAL` takes
   `Creature`/`Axolotls` (animals) and `WaterCreature`/`UndergroundWaterCreature`/
   `WaterAmbient` (water animals) beside `Monster`. A tame pet is a `Creature` and is
   taken (upstream's message says pets excluded, its code only excludes animals with a
   love cause, which the pin cannot read); villagers, allays and golems are `Misc` and
   only `ALL` takes them, as upstream.
2. **Players are never hunted** - slice 20 deviation 3 stands (no chestplate-charging
   branch in this port).
3. **The used-core click redirect is not modelled** - slice 2 deviation 4: the core is a
   plain block here, so the designator clicks the controller directly.
4. **The confirmation text is the jar's English, not a translatable component** - the
   port's `say` strings are plain text (`Position stored` already was).
5. **The selftest leg runs LL2 on a fresh rig, not after phase LL.** Same function and
   assertion, only the phases before it are skipped, because of the hosted cap above.

`## Upstream defects fixed` (0.2.61): none in the mod.

### TDD

| Step | Result | Log |
|---|---|---|
| hosted red (run 50670190267, head `a48be06`) | **315 passed; 4 failed** - exactly `the_hunter_modes_keep_the_jars_ordinals_and_cycle_in_order`, `each_hunter_mode_accepts_its_own_classes`, `a_hunter_fitted_arm_cycles_its_mode_before_storing_or_aiming` (each `todo!()`) and `the_hunter_mode_saves_its_ordinal_and_defaults_to_hostile_only` (left `None`, right `Some(Int(3))`); fmt `EXIT:0`; e2e skipped by `needs: ladder`; `EXIT:101` | `run-50670190267/` |
| hosted green (run 50716960991, head `58e31f9`) | fmt `EXIT:0`; unit **319 passed** `EXIT:0`; clippy `EXIT:0` (0 warnings); package x2 `BUILD_CMP=identical`; check `EXIT:0`; fits `EXIT:0` (`7ec3f5b  made for`); default e2e **PASS + `EXIT:0`**; inverted `SELFTEST=huntermode` **FAIL + `EXIT:1`** | `run-50716960991/` |

Intermediate reds, not TDD reds: 50667315588 and 50672224914 (`fmt`, hand-fixed
wrapping); 50674467754 (`clippy`: one `let...else` rewritten as `?`); 50673020571
(cancelled after the LL2 step order was found wrong before it started); 50709785466
(the default leg died at LA: `designator_give: command not found` - the moved helpers
had landed inside `wait_stance`'s body, where its early `return 0` skipped their
definition; moved out to top level). Run 50675166515 is the first full green default
leg: ladder success, e2e job failure only because all three inverted attempts hit the
template's 2400 s cap before LL - the cap finding above.

### Package (0.2.61)

Hosted x2, byte-identical: **658,664 B**, sha256
`8e91d3dc09bfc7d410c72e9df5de8eb72ca5fea4dc1b9cfc929dafd820c51953`, `BUILD_CMP=identical`,
SDK_PIN `7ec3f5b46c2cd06bff377e8080bffef3e7edff19`; `cargo horizon-mod check` `EXIT:0` and
`fits --build 7ec3f5b` `EXIT:0`; deployed by `gh-slice.sh mirror` (`PACKAGE_DEPLOYED`),
`verify-sdk-package.py oritech` 1/1.

### In-game verdicts (hosted run 50716960991, default leg)

```
== LL2: the designator cycles the hunter mode; the neutral mob falls only after the first click ==
  three mobs in range (villager nearest, then cow, then ravager): villager 20.0, cow 10.0, ravager 100.0 health
  HOSTILE_ONLY: ravager 100.0 -> 98.0 (fall 2); cow and villager untouched
  HOSTILE_NEUTRAL: cow 10.0 -> 8.0 (fall 2); ravager untouched at 98.0
  ALL: villager 20.0 -> 18.0 (fall 2); cow untouched at 8.0
  the third click wrapped the cycle back to hostile
```
```
  SELFTEST_HUNTERMODE: expecting a 4-point fall on the neutral cow where one damage tick gives 2 (selftest: must fail)
FAIL: the neutral cow took 2 health in HOSTILE_NEUTRAL (observed 2), expected exactly 4 (one damage tick at 2.0)
EXIT:1
```
The leg is fail-capable four ways: the hostile step leaves the cow and villager untouched; the
neutral step leaves the ravager at its already-damaged 98 and hits only the nearer cow; the all
step hits only the nearer villager; and `SELFTEST=huntermode` inverts the neutral expectation and
exits 1 naming the observed value. The cow reads 10.0 at the summon because an earlier phase in the
same run already hurt one - the assertions are relative falls, so that start value does not matter.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| laser hunter modes (`HOSTILE_ONLY`, `HOSTILE_NEUTRAL`, `ALL`) + designator cycle | tested (was `blocked(no-hunter-mode-cycle)`) | LL2: the designator click cycles `hostile -> neutral -> all -> hostile` on the arm (the aim unchanged), the ravager falls only in hostile, the cow only in neutral, the villager only in all, each for exactly 1280 FE |
| `oritech:target_designator` item | tested (unchanged) | LA0/LG: the arm click in hunter mode cycles instead of aiming; the stone click still stores |
| player chestplate charging, creeper charging, hunter looting | not ported | slice 20 deviation 4 |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

## Changelog (0.2.61)

> The hunter mode cycles. A designator click on a hunter-fitted Enderic Laser arm
> steps its saved filter `hostile-only -> hostile-and-neutral -> all living
> targets` (and back) instead of storing or applying an aim, and the arm hunts the
> nearest target each mode accepts: a ravager, a cow and a villager beside one
> assembled arm are taken in that order as the mode widens, each for exactly
> 1,280 FE (ten firings, one 2.0 damage tick). The mode is upstream's
> `hunterTargetMode`, saved on the arm. Package 658,664 B, sha256
> `8e91d3dc09bfc7d410c72e9df5de8eb72ca5fea4dc1b9cfc929dafd820c51953`.

## Next slice

**Hunter looting: the Yield Addon's looting sword on the hunted mob's drops (`blocked(no-hunter-looting)`).**
Gap line: slice 20 deviation 4 - "carries no yield addon for the looting branch to read. A hunted
mob's drops therefore have no killer". Upstream gives its fake laser player a looting sword at the
yield level (`LaserArmBlockEntity.java:282-288`), so a killed mob's loot rolls with looting; this
port hurts with no causing entity and no weapon. Surfaces to gate first: `EntityRef::hurt` takes no
weapon in this port's call, and the pin's loot_roll/living_death helpers decide whether a killer
weapon can be supplied at all - the same gate shape as slice 21's `destroy_block` tool. In-game
assertion that would prove it: a hunter-fitted arm with one Yield Addon kills a herd of cows for the
same 1280-FE window as LL2 and the leather total in the slots exceeds the unfitted arm's exact
count for the identical kills, with `SELFTEST_HUNTERLOOT=1` inverting the looting expectation so the
leg fails `EXIT:1` naming both totals. If `hurt` has no weapon surface at this pin, record
`blocked(<symbol>)` with the grep evidence instead.

## Slice 54 - the Yield Addon's looting on the hunter arm's kills (0.2.62, 2026-12-21)

**The family:** slice 53's `## Next slice`, and the standing coverage row
`player chestplate charging, creeper charging, hunter looting | not ported | slice 20
deviation 4`. Upstream gives its fake laser player a netherite sword enchanted
`min(yieldAddons, 3)` looting while a hunter and a yield addon are fitted
(`LaserArmBlockEntity.java:282-287`), so a hunted mob's death loot rolls with looting.
Pin `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0`,
class `content`, tier `deep`, delivered in the **machines** shape on the existing arm rig
(the assembled arm, its extended addon scan, its saved state). Version 0.2.61 -> **0.2.62**.
No new content file (`tools/carry_content.py --check` unchanged).

### The surface (gate evidence, `7ec3f5b`)

- `EntityRef::hurt(host, damage_type, amount, direct: Option<EntityRef>,
  causing: Option<EntityRef>)` (`sdk/7ec3f5b/api-source/.../mod_api_generated_host.rs:1300`)
  takes **no weapon**. The death loot's weapon is `Attack::weapon_of(direct)`
  (`pins/horizon-7ec3f5b/crates/horizon-client/src/health/attack.rs:13-24`): the direct
  living entity's main hand or a projectile's saved weapon - this port has no fake player,
  so no weapon can be supplied.
- The death is processed at the next creature pass, not inside the hurt
  (`game/mobs/creatures/mod.rs:1354-1365` "LivingEntity.die runs when the killing blow
  lands: mobs killed since the last tick ... die first"), so a value set around `hurt`
  is already gone when the table rolls.
- `enchanted_entity_loot` (`hooks/enchanted_entity_loot.rs`) is asked in the middle of an
  entity's loot roll each time `enchanted_count_increase` or
  `random_chance_with_enchanted_bonus` reads a level, and "a level raised from 0 counts
  even with no attacker". `ports/artifacts` raises looting through the same hook for its
  Superstitious Hat.
- Verdict: no weapon surface, but the looting level is expressible. The event names no
  victim, only the blow's `HurtSource`, so the arm is named by its own blow shape (its
  lightning damage type with no causing or direct entity) and the level is left pending
  for exactly one death pass.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13, `4069b6d`)

| Value | Upstream | This port |
|---|---|---|
| the sword | netherite, unbreakable, looting `Math.min(yieldAddons, 3)` (`:283-286`) | no weapon; `laser_hunter_looting` is the same cap |
| when | `hunterAddons > 0 && yieldAddons > 0` (`:282`) | a hunter kill whose gathered yield count is above 0 |
| what changes | the death loot's looting level, read by `enchanted_count_increase` | `enchanted_entity_loot`'s `level` for `minecraft:looting` |

### What was added

- `src/runtime.rs`: `laser_hunter_looting` (the yield count through
  `laser_yield_level`), `LOOTING_ENCHANTMENT` and `hunter_loot_level` (only looting is
  raised, to `max(level, pending)`, never lowered). Two tests: the cap table
  (0/1/3/9/-2), and the hook's dispatch (raised from 0, untouched above, never lowered,
  other enchantments untouched).
- `src/support.rs`: `HUNTER_LOOT` (`AtomicU32`), `hunter_loot_pending`/`set_hunter_loot`,
  `hunter_loot` (the event listener: the arm's blow shape only, then the level), the
  pending level set in `fire_hunter` at the damage tick, cleared at the top of
  `on_level_tick_post` (one death pass) and in `reset_world_state`; the yield counters
  are now gathered before the hunter branch in `fire_lasers` and passed to
  `fire_hunter`. One glue test (the pending round trip).
- `src/lib.rs`: the `enchanted_entity_loot` hook.
- `tools/e2e.sh`: phase **LL3** (`hunter_loot_phase`) and `SELFTEST=hunterloot`
  (`SELFTEST_HUNTERLOOT=1`), the early selftest run, one screenshot in the same
  default leg.
- `horizon-mod.toml` **0.2.62** and its description; `README.md`; `RECEIPT.md`;
  `PLAN-slice54.md`.

### Deviations (slice 54)

1. **No weapon and no attacker entity: the level is lent at the loot-read hook.**
   Upstream's fake player carries the looting sword; this port has no entity to carry
   one, so `enchanted_entity_loot` supplies the level the table reads. The observable
   drops are the same function's output.
2. **Attribution is the blow's shape plus a one-death-pass window.** The event names no
   victim, only the `HurtSource`, so the level applies to a no-attacker lightning death
   in the pass after the arm's hurt. A natural lightning death in the same pass could
   read it first, and two arms with different yield counts killing in one pass share the
   last level set. Neither is reachable in the proof; both are the cost of the missing
   victim identity.

`## Upstream defects fixed` (0.2.62): none in the mod.

### TDD

| Step | Result | Log |
|---|---|---|
| hosted red (run 50736560708, head `7a2c71e`) | **319 passed; 3 failed** - exactly the three new tests, each at `todo!()` (`runtime.rs:3996`, `:4007`, `support.rs:4987`); fmt `EXIT:0`; e2e skipped by `needs: ladder`; `EXIT:101` | `run-50736560708/unit.log` |
| hosted green (run 50797191091, `selftest_name=hunterloot`) | fmt `EXIT:0`; unit **322 passed** `EXIT:0`; clippy `EXIT:0` (0 warnings); package x2 `BUILD_CMP=identical`; check `EXIT:0`; fits `EXIT:0` (`7ec3f5b made for`); default e2e **PASS + `EXIT:0`**; inverted `SELFTEST=hunterloot` **FAIL + `EXIT:1`** | `run-50797191091/` |

Intermediate reds, not TDD reds: 50740853832 (`fmt`, the import list reflowed by
hand); 50742650531 and 50762134378 (ladder green, the new LL3 harness itself:
first a captured `ctl wait` reply in the leather arithmetic, then the unpaid-firing
tail of the 12,800-FE window); **50781401422** is the measured in-game red of the
behaviour: the first attribution cleared the level when the hurt returned, and the
deferred death roll read 0 (yield 57 vs unfitted 55 leather, the base 0..2 mean with no
looting). The fix leaves the level pending for the death pass, which the green run
proves.

### Package (0.2.62)

Hosted x2, byte-identical: **661,209 B**, sha256
`49cefab2f0008a22a39b1ea4619bb849515704acda00cf3843dd0b82d86a715b`, `BUILD_CMP=identical`,
SDK_PIN `7ec3f5b46c2cd06bff377e8080bffef3e7edff19`; `cargo horizon-mod check` `EXIT:0` and
`fits --build 7ec3f5b` `EXIT:0`; deployed by `gh-slice.sh mirror` (`PACKAGE_DEPLOYED`),
`verify-sdk-package.py oritech` 1/1. Shot gate `SHOT_GATE=PASS run=50797191091 frames=6`.

### In-game verdicts (hosted run 50797191091)

Default leg:

```
  yield 1: fifty cows in five 12,800-FE windows -> leather 77
  unfitted: fifty cows in five 12,800-FE windows -> leather 42
  leather dropped: yield arm 77 vs unfitted arm 42 (fifty one-health cows each)
PASS: ... and the Control Unit Addon's comparator modes read on a comparator beside it: ...
```

Per-batch leather, yield arm 17/13/19/12/16, unfitted arm 7/9/9/8/9. Each batch is ten
one-health cows killed by the arm inside one 12,800-FE window (100 firings at 128 FE,
one 2.0 damage tick every tenth), the same window as LL2; the buffer's last 0..1152 FE
is the unpaid gap to the next hit tick after the herd dies.

Inverted leg:

```
  SELFTEST_HUNTERLOOT: expecting the yield arm NOT to pass the unfitted arm's leather (selftest: must fail)
FAIL: SELFTEST_HUNTERLOOT: the yield arm's leather (83) exceeds the unfitted arm's (44) (selftest: must fail)
EXIT:1
```

The leg is fail-capable three ways: the yield arm is the same herd and window as the
unfilled arm with only the Yield Addon block removed (the differential), the per-batch
counts are dropped items read from the world, and `SELFTEST=hunterloot` inverts the
comparison and exits 1 naming both totals. The frames were read-open against the parsed
assertions (the arm in `hunter neutral`, `addons hunter+extender` in the unfitted run,
cows summoned, the primed 12,800 FE readout).

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| hunter looting (the Yield Addon's looting on hunted drops) | tested (was `not ported`, slice 20 deviation 4) | LL3: 77 leather with the yield addon vs 42 without over fifty one-health cows each, in the same 12,800-FE windows; `SELFTEST=hunterloot` inverts it and exits 1 |
| `enchanted_entity_loot` level supply | tested | the same LL3 differential; `ports/artifacts` uses the hook for its hat |
| player chestplate charging, creeper charging | not ported | slice 20 deviation 4 stands |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 6 frame(s), sha256 05d6508768789bed32faa5496dad6a5815280af7972d99cddf33dfddbf11245a 5bc3a545f94899d326baff9cd89f736fab041f479ab88a6a82a391b6cff038c3 488b6ffa9a17587daccb35a3d5b493bddf631aff430752f233b0b57fa00e415b 3b1ec50cb093b96e71593741bcdce3b4b2b2eb5169e1288da0b062b491e14966 d6e58541377e6e9a6eaf170acfb4c3531b41f7519b9f67fdf1fab91f8b5aa2f1 23951608815d98afe2750857e2e3245744682a1dd33fc58155e645fc68e1ff08, verdict recorded, PNGs deleted

CI: backend=github (the red 50736560708 was the push-triggered test-pipeline and the green 50797191091 a `gh workflow run test-pipeline.yml -f selftest_name=hunterloot` on test/github-actions-oritech; no gh-slice route decision was recorded because no backend routing was asked for); single backend: no other backend tried

## Changelog (0.2.62)

> The hunter's kills loot. A Yield Addon beside a hunter arm's Hunter Addon
> makes the hunted mobs' death drops roll with looting `min(yield, 3)`, as
> upstream's fake laser player carries an enchanted sword: the pin has no weapon
> parameter on a hurt, so the level is lent to the loot table through
> `enchanted_entity_loot` for the arm's own blow. Proven in game with fifty
> one-health cows per arm in LL2's exact 12,800-FE windows: 77 leather with the
> addon against 42 without, and inverted with `SELFTEST=hunterloot`
> (`... leather (83) exceeds ... (44) (selftest: must fail)`). Package 661,209 B,
> sha256 `49cefab2f0008a22a39b1ea4619bb849515704acda00cf3843dd0b82d86a715b`.

## Next slice

**The hunter arm's creeper charging (`blocked(no-creeper-charging)`).** Gap line: slice 20
deviation 4 - "sets no creeper's charged flag (`LaserArmEntityBehavior.java:53-63`)". Upstream
charges a creeper the laser hits so its explosion drops the head; the pin has
`entity` reads and `mob_*` helpers, so gate first whether a creeper's `charged` flag is writable
at all (a `merge_data`-style write or a mob helper). In-game assertion: a hunter arm in
HOSTILE_ONLY kills a summoned creeper, and the charged flag read back from `ctl entities` is
true, with `SELFTEST_HUNTERCHARGE=1` inverting the read so the leg fails `EXIT:1`; if no write
surface exists, record `blocked(<symbol>)` with the grep evidence instead.

## Slice 55 - the hunter arm charges the creeper it fires at (0.2.63, 2026-12-22)

**The family:** slice 54's `## Next slice`, and the standing coverage row
`player chestplate charging, creeper charging | not ported | slice 20 deviation 4`.
Upstream registers a creeper entity behaviour on the laser arm that sets
`Creeper.DATA_IS_POWERED` on every firing at a creeper, before the damage rule
(`LaserArmEntityBehavior.java:53-63`), so the charged blast drops its victims' heads.
Pin `7ec3f5b46c2cd06bff377e8080bffef3e7edff19` + mixins
`e59da9094f0c2fdda6c627fe9eff22dec6a906f0`, class `content`, tier `deep`, delivered in the
**deep** shape on the existing arm rig (the assembled arm, its addon scan, its saved state).
Version 0.2.62 -> **0.2.63**. No new content file (`tools/carry_content.py --check`:
804 files, 0 differ).

### The surface (gate evidence, `7ec3f5b`)

- `EntityRef::merge_nbt(host, nbt) -> bool` (API 386,
  `sdk/7ec3f5b/api-source/.../mod_api_generated_host.rs:1177`): "Merges `nbt` into the
  entity's data and loads the entity from it, as `/data merge entity` does" - false for a
  player or a kind it cannot reload, and it reloads **mobs**
  (`pins/horizon-7ec3f5b/crates/horizon-client/src/game/modding/native_entity_data.rs:38-54`).
  A creeper is a mob.
- `EntityRef::kind(host) -> Option<EntityTypeKey>` (`:605`) and
  `EntityTypeKey::id(host) -> String` (`:1647`) name the target exactly.
- `Creeper` reads the saved `powered` byte into `extra.charged`
  (`crates/horizon-client/src/entity_nbt.rs:2244`) and saves it back (`:1097`); a charged
  explosion doubles its radius (`mobs/hostile.rs:386`) and its victims drop heads
  (`mobs/drops.rs:540-553`).
- Verdict: the write surface exists - not blocked.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13)

| Value | Upstream | This port |
|---|---|---|
| what | `entity.getEntityData().set(Creeper.DATA_IS_POWERED, true)` (`chargeEntityBehavior`, `:53-63`) | `merge_nbt` of `{powered:1b}` |
| when | every firing at a creeper, before the `% 10` damage gate | every paid firing at a creeper, before the damage tick |
| which kind | `LaserArmBlock.registerEntityBehavior(EntityType.CREEPER, ...)` | `hunter_charge(kind)`, exact id `minecraft:creeper` |

### What was added

- `src/runtime.rs`: `CREEPER_POWERED_NBT` (the `powered` byte, 1) and `hunter_charge`
  (a creeper's id -> that patch, any other kind -> none). One test: the exact patch for
  `minecraft:creeper`, none for a zombie, a cow, `minecraft:creeper_ignited`, a bare
  `creeper` and the empty id.
- `src/support.rs`: `hunter_charge` in the import list; in `fire_hunter`, after the target
  is chosen and before the damage gate, the target's type id through the rule, and the
  patch merged into it (`EntityRef::merge_nbt`; a refused write leaves the firing).
- `tools/e2e.sh`: phase **LL4** (`hunter_charge_phase`) and `SELFTEST=huntercharge`
  (`SELFTEST_HUNTERCHARGE=1`), the early selftest run, the header line, one screenshot in
  the same default leg.
- `horizon-mod.toml` **0.2.63** and its description; `README.md`; `RECEIPT.md`;
  `PLAN-slice55.md`.

### Deviations (slice 55)

1. **The saved NBT merge, not the synched data set.** Upstream sets the synched
   `DATA_IS_POWERED` flag; the pin exposes no per-entity synched-data write, but
   `merge_nbt` reloads the mob from its compound, which sets the same `extra.charged` and
   saves it. The observable (the doubled blast and the head drops) is the same.
2. **The read-back is `/data get entity ... powered`, not `ctl entities`.** The ctl
   entities reply carries an id, kind, health, baby flag, hurt time and position only
   (`game/runtime/agent/mod.rs` `entities_value`), no creeper flag; the data command
   reads the same saved byte the merge writes.

`## Upstream defects fixed` (0.2.63): none in the mod.

### TDD

| Step | Result | Log |
|---|---|---|
| hosted red (run 50940486706, head `54016a0`) | **322 passed; 1 failed** - exactly `a_hunter_firing_charges_only_a_creeper` at `todo!()` (`runtime.rs:4026`); fmt `EXIT:0`; e2e skipped by `needs: ladder`; `EXIT:101` | `run-50940486706/unit.log` |
| hosted green (run 50976105942, `selftest_name=huntercharge`) | fmt `EXIT:0`; unit **323 passed** `EXIT:0`; clippy `EXIT:0` (0 warnings); package x2 `BUILD_CMP=identical`; check `EXIT:0`; fits `EXIT:0`; default e2e **PASS + `EXIT:0`**; inverted `SELFTEST=huntercharge` **FAIL + `EXIT:1`** | `run-50976105942/` |

Intermediate reds, not TDD reds: 50943218555 (ladder green; LL4 failed in game with
`the summoned creeper already reads powered=1` - the arm kept 256 FE from LL3 and fired
at the probe before the base read; the phase drains before the summon); 50956273522
(ladder and the whole default e2e leg green, but the generic `SELFTEST=1` inverted leg
exits 1 without the template's `(selftest, must fail)` marker - a pre-existing
harness/template mismatch, superseded by the family dispatch).

### Package (0.2.63)

Hosted x2, byte-identical: **662,199 B**, sha256
`73665248904cd02be0d1f31a8811c7ab50feeded53149be6ece727afad4c41b0`, `BUILD_CMP=identical`,
SDK_PIN `7ec3f5b46c2cd06bff377e8080bffef3e7edff19`; `cargo horizon-mod check` `EXIT:0` and
`fits --build 7ec3f5b` `EXIT:0`; deployed by `gh-slice.sh mirror` (`PACKAGE_DEPLOYED`),
`verify-sdk-package.py oritech` 1/1. Shot gate `SHOT_GATE=PASS run=50976105942 frames=7`.

### In-game verdicts (hosted run 50976105942)

Default leg:

```
  creeper before the firing: powered=0
  creeper after the firing: powered=1
```

Inverted leg:

```
  SELFTEST_HUNTERCHARGE: expecting the creeper NOT to be charged where a hunter firing charges it (selftest: must fail)
FAIL: SELFTEST_HUNTERCHARGE: the creeper's powered flag is 1, expected 0 (selftest: must fail)
EXIT:1
```

The leg is fail-capable three ways: the base read is 0 on the same creeper before the
firing (the differential), the value is the server's own `/data get` reply parsed out of
the chat, and `SELFTEST=huntercharge` inverts the expected byte and exits 1 naming the
observed one. The seven frames were read-open against the parsed assertions
(`hunter-charge.png` shows the creeper with the charged energy swirl and the
`Creeper has the following entity data: 1b` line); verdict and sha256 hashes recorded in
`ports/_shared/evidence/oritech/shots-50976105942/visual-verdict.txt`, PNGs deleted.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| hunter creeper charging (the arm's `chargeEntityBehavior`) | tested (was `not ported`, slice 20 deviation 4) | LL4: a summoned creeper reads `powered=0` before the hunter firing and `powered=1` after it; `SELFTEST=huntercharge` inverts the read and exits 1 |
| player chestplate charging | not ported | slice 20 deviation 4 stands for the player branch |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 7 frame(s), sha256 b3678a200d678fe1398e72baf1d8ed4200e63795a485d7423f2492198bf511f7 16a04598f30a878be3922c389bbc3baa8b34b95dd86a3e5aeb31ded7507b3060 e7b1166ea76293da707a24b341a43460af1c4d22186186a47a41750313c8aca2 b0ae93aba2dbe6a4f959f09d75757943742e86aa1e0462eb842cf2e3cd4aeef9 581aa3254499feb50628d099d0018213a5129c0c093e69365bd0a35df4a5308b 42670ff1f89fad5a048a028e1519aa6a858733f477db7a58552539757e9f7c63 4b29a4abf0bfcdf6c6f5fd39a660efc3b631526cc0d5c213361664d3d5ce7d2a, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04; admission allowed=yes reason=github-ok (running 14/20 queued 17/20)); single backend: no other backend tried

## Changelog (0.2.63)

> The hunter's creeper is charged. A hunter-fitted Enderic Laser arm that fires
> at a creeper merges upstream's `powered` byte into it on every firing (the
> pin's `merge_nbt`, `/data merge entity` semantics), as upstream's creeper
> entity behaviour sets `DATA_IS_POWERED`, so the charged blast drops its
> victims' heads. Proven in game: a summoned probe read `powered=0` before the
> firing and `powered=1` after it, and inverted with `SELFTEST=huntercharge`
> (`the creeper's powered flag is 1, expected 0 (selftest: must fail)`).
> Package 662,199 B, sha256
> `73665248904cd02be0d1f31a8811c7ab50feeded53149be6ece727afad4c41b0`.

## Next slice

**Player chestplate charging (`transferPowerBehavior`).** Gap line: slice 20
deviation 4 and the coverage row's remaining half - "player chestplate charging |
not ported". Upstream registers a player entity behaviour that inserts the arm's
firing cost into the worn chestplate's energy buffer
(`LaserArmEntityBehavior.transferPowerBehavior`, `:68-82`) and the arm targets
players to charge them (`huntedTarget:350`), which this port does not hunt yet. The
pin has the item energy capability (`item_energy_buffer`, `Capabilities.Energy.ITEM`),
so gate first which carried chestplate is a real energy item here. In-game assertion:
a player wearing that chestplate in the arm's aim, one firing window primed, and the
chestplate's stored FE read from `ctl inventory` (its energy component) before and
after; `SELFTEST_CHESTPLATE=1` inverts the read so the leg fails `EXIT:1` naming the
observed FE.

## Slice 56 - player chestplate charging (0.2.64, 2026-12-22)

**The family:** slice 55's notes tail `## Next slice`, and the standing coverage
row `player chestplate charging | not ported | slice 20 deviation 4`. Upstream
registers a player entity behaviour that inserts the arm's firing cost into the
worn chestplate's item energy buffer (`LaserArmEntityBehavior.transferPowerBehavior`,
`:43-59`), and `huntedTarget` (`LaserArmBlockEntity.java:350`) always targets
players so that behaviour can run. Pin `7ec3f5b46c2cd06bff377e8080bffef3e7edff19`
+ mixins `e59da9094f0c2fdda6c627fe9eff22dec6a906f0`, class `content`, tier `deep`,
delivered in the **machines** shape on the existing arm rig (the assembled arm,
its hunter scan, its saved buffer). Version 0.2.63 -> **0.2.64**.

### The surface (gate evidence, `7ec3f5b`)

- `ITEM_ENERGY` (`horizon:item_energy`, `ItemCapabilityKey<dyn EnergyHandler>`):
  "Energy held by an item, as NeoForge 26.3's `Capabilities.Energy.ITEM` ... Vanilla
  has no energy items, so only mods answer it"
  (`sdk/7ec3f5b/api-source/crates/horizon-mod-vocab/src/item/energy_capability.rs:37-43`).
  A mod registers a provider with `Registrar::item_capability`
  (`horizon-mod-vocab/src/parts/items.rs:112`) and a component with
  `Hooks::component_types`.
- `ItemPlace::PlayerSlot { player, slot }` reads a player's own inventory:
  "0..36 ..., the armour 100..=103 (feet to head), the off hand -106"
  (`block/item_place.rs:23-31`); the pin's `native_carried_slot` maps
  `100..=103` to `armor.get_mut(103 - slot)`, so the chest is **102**
  (`game/native_hooks/shared.rs:3009-3016`).
- `ItemPlace::Equipment` resolves a **mob's or an armor stand's** equipment only
  (`native_item_places.rs:436-445`): a player's chest is not an `Equipment`
  place, which the first in-game attempt measured.
- `ctl inventory` prints each armour stack's `components` as SNBT
  (`agent/mod.rs:844-860`), so the stored FE is readable in game.
- The jar's chest-slot energy item is the exo chestplate
  (`ToolsContent.EXO_CHESTPLATE` = `BackstorageExoArmorItem` with
  `OritechStartupConfig.exoChestplate`: 5,000,000 FE capacity, 10,000 charge
  speed, 10,000 usage); the port carried none of the exo suit, so this slice
  carries the chestplate.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13)

| Value | Upstream | This port |
|---|---|---|
| what | `EnergyApi.ITEM.find(stackRef)`, then `candidate.insert(energyRequiredToFire(), false)` and `candidate.update()` (`:49-54`) | `ITEM_ENERGY` at `PlayerSlot 102`, then insert the firing |
| who | `huntedTarget` returns true for `Player` before the mode switch (`:350`) | `HunterClass::Player`, accepted by every mode |
| when | every firing at a player, before any damage | every firing at a player |
| the arm pays | `energyStorage.amount -= energyRequiredToFire()` when the behaviour returns true | the same firing pay after a successful charge |
| the item | any chest item with an item energy handler | the carried exo chestplate: 5,000,000 FE, 10,000 in/out |

### What was added

- `src/runtime.rs`: `HunterClass::Player`; `hunter_accepts` accepts it in every
  mode; `EXO_CHESTPLATE_CAPACITY/MAX_INSERT/MAX_EXTRACT`; `chestplate_charge` and
  `chestplate_discharge`. Two tests: the player is accepted by every mode, and
  the chestplate clamps to room and both limits.
- `src/support.rs`: `EXO_CHESTPLATE`, `EXO_CHESTPLATE_ENERGY`, `PLAYER_KIND`,
  `CHEST_ARMOR_SLOT` (102); `ExoChestplateEnergy` (`EnergyHandler` over the pin's
  `ItemComponentHandler`), `exo_chestplate_energy` (the provider), and
  `charge_chestplate` (the transaction over the chest slot). `fire_hunter` adds
  `level.online_players` to its candidates (the local player body is not in the
  entity lists `entities_in` walks) and walks the sorted candidates, charging a
  player and skipping one whose charge moved nothing; the creeper charge and the
  damage path are unchanged for every other target.
- `src/lib.rs`: the `ITEM_ENERGY` provider for the chestplate in `register`, and
  the `oritech:energy` component in `component_types`.
- `tools/carry_content.py`: the exo chestplate item - the jar's item model and
  texture, the 26.3 item definition, the `horizon/item` declaration (iron
  chestplate template), the `equipment` creative tab and its lang name; 809
  files, 0 differ.
- `tools/e2e.sh`: phase **LL5** (`hunter_chest_phase`) and `SELFTEST=chestplate`
  (`SELFTEST_CHESTPLATE=1`), the early selftest run, the header line, one
  screenshot in the same default leg.
- `horizon-mod.toml` **0.2.64** and its description; `README.md`; `RECEIPT.md`;
  `CONTENT.md`; `PLAN-slice56.md`.

### Deviations (slice 56)

1. **The exo chestplate's look and durability are the template's.** It is declared
   from `minecraft:iron_chestplate`, so it wears as iron armour and keeps a
   durability; the jar's exo renderer and its unbreakable flag are not ported. Its
   FE buffer and limits are the jar's config defaults.
2. **The chestplate's own inventory-tick power distribution is not ported**
   (`BackstorageExoArmorItem.inventoryTick` hands its FE to other carried energy
   items); only the buffer the arm charges exists.
3. **A player without a chargeable chestplate is skipped in the same scan.**
   Upstream drops it as a target for one tick and retries; the observable hunt
   outcome is the same, one tick earlier.
4. **The charge is written through `PlayerSlot 102`**, not a fake player's
   `StackContext`; the observable (the worn chestplate's FE rises by the firing)
   is the same.

`## Upstream defects fixed` (0.2.64): none in the mod.

### TDD

| Step | Result | Log |
|---|---|---|
| hosted red (run 50994573429, head d5e2cc0) | **323 passed; 2 failed** - exactly `a_player_is_hunted_in_every_mode_to_charge_its_chestplate` and `a_chestplate_takes_a_firing_up_to_its_room_and_limits`, each at `todo!()` (`runtime.rs:3945`, `:4055`); fmt `EXIT:0`; e2e skipped by `needs: ladder`; `EXIT:101` | `run-50994573429/unit.log` |
| hosted green (run 51019614519, `selftest_name=chestplate`) | fmt `EXIT:0`; unit **325 passed** `EXIT:0`; clippy `EXIT:0` (0 warnings); package x2 `BUILD_CMP=identical`; check `EXIT:0`; fits `EXIT:0`; default e2e **PASS + `EXIT:0`**; inverted `SELFTEST=chestplate` **FAIL + `EXIT:1`** | `run-51019614519/` |
| hosted final (run 51040441231, head 774b1db, after the README update) | the same ladder green (325 passed, fmt/clippy `EXIT:0`, package x2 `BUILD_CMP=identical`, check/fits `EXIT:0`); default e2e **PASS + `EXIT:0`**; inverted `SELFTEST=chestplate` **FAIL + `EXIT:1`**; the delivered package 667,263 B | `run-51040441231/` |

Intermediate reds, not TDD reds: 50993315080 (`fmt`: one `assert_eq!` line);
50996542785 (ladder green; LL5 failed - the arm never spent its window);
51007459261 (ladder green; LL5 still failed). The two in-game attempts measured
the two missing facts: `entities_in` does not list the local player body, and
`ItemPlace::Equipment` refuses a player's chest. The fix adds
`online_players` and reads `PlayerSlot 102`.

### Package (0.2.64)

Hosted x2, byte-identical: **667,263 B**, sha256
`2473e3e4aec4d311a441df845794c4a08f603f00afcc70702a43c3603491103f`, `BUILD_CMP=identical`,
SDK_PIN `7ec3f5b46c2cd06bff377e8080bffef3e7edff19`; `cargo horizon-mod check` `EXIT:0` and
`fits --build 7ec3f5b` `EXIT:0`; deployed by `gh-slice.sh mirror` (`PACKAGE_DEPLOYED`),
shot gate `SHOT_GATE=PASS run=51040441231 frames=8`. The earlier green run 51019614519 built
the same sources before the README's 0.2.64 section was added (667,079 B, sha256
`8e3c7207…`); the final run 51040441231 carries the final README and is the delivered package.

### In-game verdicts (hosted run 51040441231)

Default leg:

```
  chest slot: {"item":"oritech:exo_chestplate","components":null}
  chestplate before the firing window: 0 FE
  chestplate after the firing window: 1280 FE
```

Inverted leg:

```
  SELFTEST_CHESTPLATE: expecting the chestplate NOT to be charged where a hunter firing charges it (selftest: must fail)
FAIL: SELFTEST_CHESTPLATE: the chestplate holds 1280 FE, expected 0 (selftest: must fail)
EXIT:1
```

The leg is fail-capable three ways: the same worn stack reads 0 before the
window and 1280 after it (the differential), the value is the chest armour
slot's own component SNBT rather than a lookalike item, and
`SELFTEST=chestplate` inverts the expected FE and exits 1 naming the observed
one. The eight frames were read-open against the parsed assertions
(`hunter-chestplate.png` shows the Exo Chestplate equipped on Player36898 and
the arm at 1280/20000 FE); verdict and sha256 hashes are in
`ports/_shared/evidence/oritech/shots-51040441231/visual-verdict.txt`, PNGs
deleted.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| player chestplate charging (the arm's `transferPowerBehavior`) | tested (was `not ported`, slice 20 deviation 4) | LL5: the worn chestplate's `oritech:energy` component is 0 before the 1280-FE window and exactly 1280 after; `SELFTEST=chestplate` inverts it and exits 1 |
| exo chestplate item energy buffer (`ITEM_ENERGY`) | tested | the same LL5 through `PlayerSlot 102` |
| exo chestplate worn renderer / inventory-tick redistribution | not ported | the iron template's look; no distribution (deviation 1-2) |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 8 frame(s), sha256 6bb6d06093fc9a1fab13cf7918ecf170bad4bc48abaab3b926aa272c1f4db939 2f1ac5dbd7b2fa8b743b2a9aa2611706a6156cd93daf0e9eebfdb7b8c3b10947 04020be5216d0516ce8df5448e82bfb4c43c1104540cfdb408a681d9874e04b6 3944a4843db936814b2c0f73a9a85a78c1ffb23fb56a6299e3eb8cb627852b14 379ebbbaeb38a600be25036629109548273231d6f057287dd8ee07d1d07b0ac8 14f776b97869200162f06652d1c91e31eb9d47c31966a8abbed3c7a951f971ec 0be7f03f0b5ac24aa8024e8a3924ecc6d781b2221d6dc888c03c933894645bc9 5963fd30f69338b4de2e972624aca5f194295e65396963f4b38a314df8b1cdfb, verdict recorded, PNGs deleted

CI: backend=github (manual workflow_dispatch of test-pipeline.yml on test/github-actions-oritech, final run 51040441231, GitHub-hosted ubuntu-24.04; no gh-slice route decision was recorded for the manual dispatch); single backend: no other backend tried

## Changelog (0.2.64)

> The hunter charges what you wear. A player is always a hunter target, and a
> hunter-fitted Enderic Laser arm that fires at one inserts the 128 FE firing
> into the exo chestplate they wear instead of hurting them, as upstream's
> `transferPowerBehavior` does - the arm pays the firing only when the
> chestplate took energy. The exo chestplate is carried with the jar's
> 5,000,000 FE buffer (10,000 in and out). Proven in game: the worn chestplate's
> stored FE read 0 before a 1,280-FE window and exactly 1,280 after it, and
> inverted with `SELFTEST=chestplate` (`the chestplate holds 1280 FE, expected 0
> (selftest: must fail)`). Package 667,263 B, sha256
> `2473e3e4aec4d311a441df845794c4a08f603f00afcc70702a43c3603491103f`.

## Next slice

**The exo chestplate's inventory-tick power distribution (`not-ported`, slice 56
deviation 2).** Gap line: `BackstorageExoArmorItem.inventoryTick` - a worn
chestplate holding at least 10 FE hands energy to the other `ITEM_ENERGY` items
in the player's inventory every tenth tick, up to each one's capacity. The
surfaces now exist in this port (the `ITEM_ENERGY` provider and the
`PlayerSlot`/inventory places), so the family is one glue tick plus one rule.
In-game assertion that would prove it: a worn exo chestplate primed with 1,280
FE and a second exo chestplate in the hotbar - after ten ticks the worn one's
`oritech:energy` component falls by the moved amount and the hotbar one rises by
exactly it (both read from `ctl inventory`), while the same pair unworn moves
nothing; `SELFTEST_EXODIST=1` inverts the expected hotbar FE so the leg fails
`EXIT:1` naming the observed value.

## Slice 57 - the crop filter's bonemealable validity query (0.2.65, c666da0)

**The family:** the standing coverage row `crop filter, age-less bonemealables and
modded crops | blocked(no-bonemeal-validity-query)` (slice 21 deviation 6), named
clear by the c666da0 re-pin: the pin adds `BlockStates::is_bonemealable`
(`block/block_states.rs:534`, `instanceof BonemealableBlock`). Pin
`c666da0ce8ba97d5542e9d321d40f9df10455e29` + mixins
`4b21053b491513f3991272cca1898e39889de06c`, launcher 0.2.114, class `content`,
tier `deep`, delivered in the **machines** shape on the existing laser arm rig.
Version 0.2.64 -> **0.2.65**.

### The surface (gate evidence, `c666da0`)

- `BlockStates::is_bonemealable(state) -> Option<bool>`
  (`horizon-mod-vocab/src/block/block_states.rs:534-536`): "`instanceof
  BonemealableBlock`: whether `state`'s block implements vanilla's
  `BonemealableBlock` interface (wheat, oak saplings and grass blocks yes, stone
  no)".
- Its host answers from the block tables
  (`horizon-client/src/game/modding/native_block_state_reads.rs:70-71`); the
  pin's own test reads wheat/oak sapling/grass block/rooted dirt true,
  stone/oak planks false.
- Upstream `DestroyerBlockEntity.isImmatureCrop` (`:163-168`, split tag
  `v1.2.13` / `4069b6d`) is `(block instanceof BonemealableBlock &&
  isValidBonemealTarget(reader, pos, state)) || (nether wart age < max) ||
  (torchflower age < max)`. The pin exposes the `instanceof` half, **not** the
  position-aware validity.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13 `4069b6d`)

| Fact | Upstream | This port |
|---|---|---|
| age-bearing vanilla crops | `isValidBonemealTarget` (age < max) | the existing nine-crop age table, unchanged |
| nether wart, torchflower | explicit age branches | the same table |
| age-less bonemealables (sapling, grass block, sugar cane, kelp, mushrooms) | `isValidBonemealTarget` at the position | held whenever `is_bonemealable` is true (no position query) |
| modded crops | their own `isValidBonemealTarget` | held whenever `is_bonemealable` is true |

### What was added

- `src/runtime.rs`: `laser_immature_crop` and `laser_crop_skips` take the
  `bonemealable` fact; outside the age table the rule is `bonemealable` (hold),
  inside it the exact age rule. One new test
  (`the_crop_filter_holds_bonemealable_blocks_outside_the_age_table`) and the
  existing crop test moved to the new signature.
- `src/support.rs`: `block_age` became `crop_reads`, returning the `age` and
  `BlockStates::is_bonemealable(state)` together; both call sites (the aimed
  centre in `fire_lasers` and the quarry queue's `laser_cell_ok`) pass it.
- `src/support.rs` re-cut: `ModContainer` and `ModEnergyBuffer` gained a
  `facing` field at c666da0; both declarations pass `facing: None` (no
  direction-valued block-state property, faces world-fixed).
- `tools/carry_content.py`: the Combi Addon's model samples the jar's animated
  `fluid_strange_pale_2` texture (16x480, 30 frames, frametime 1); the c666da0
  package validator checks every model texture reference, so the texture and
  its `.png.mcmeta` travel too. 811 files, 0 differ.
- `tools/e2e.sh`: phase **LQ2** (`crop_bonemeal_phase`) and `SELFTEST=bonemeal`
  (`SELFTEST_BONEMEAL=1`), the early selftest run, the header line and one
  screenshot in the same default leg.
- `horizon-mod.toml` **0.2.65** and its description; `Cargo.toml`; `README.md`;
  `RECEIPT.md`; `CONTENT.md`; `PLAN-slice57.md`.

### Deviations (slice 57)

1. **A bonemealable block outside the age table is held at every age, even
   when mature** (a fully grown stem or modded crop): the pin answers
   `instanceof`, not `isValidBonemealTarget` at the position, so maturity is
   unknowable. The nine-crop table keeps the exact rule for the vanilla crops
   this port tests; not destroying an unknown block is the safe side.
2. When the query is unavailable (`None`) the block is not held, the old
   behaviour.

`## Upstream defects fixed` (0.2.65): none in the mod.

### TDD

| Step | Result | Log |
|---|---|---|
| re-cut compile red (run 51345774499) | `E0063`: `ModContainer` / `ModEnergyBuffer` missing `facing` at `support.rs:541`, `:590`, `EXIT:101` | `run-51345774499/unit.log` |
| hosted red (run 51346702836, head 63ed695) | **325 passed; 1 failed** - exactly `the_crop_filter_holds_bonemealable_blocks_outside_the_age_table` at `todo!("the is_bonemealable crop rule")` (`runtime.rs:4122`); fmt `EXIT:0`; e2e skipped by `needs: ladder`; `EXIT:101` | `run-51346702836/unit.log` |
| hosted green (run 51351354765, `selftest_name=bonemeal`, package 0.2.65) | fmt `EXIT:0`; unit **326 passed** `EXIT:0`; clippy `EXIT:0` (0 warnings); package x2 `BUILD_CMP=identical`; check `EXIT:0`; fits `EXIT:0`; default e2e **PASS + `EXIT:0`**; inverted `SELFTEST=bonemeal` **FAIL + `EXIT:1`** | `run-51351354765/` |

Intermediate reds, not TDD reds: 51344296868 (fmt, the wrapped crop asserts);
51345774499 (the re-cut's `facing` compile error); 51347998080 (ladder green at
326 tests, package build refused the Combi model's missing texture);
51350784355 (the push-triggered twin, cancelled in favour of the manual
`workflow_dispatch` with `selftest_name=bonemeal`).

### Package (0.2.65)

Hosted x2, byte-identical: **674,343 B**, sha256
`7ac9ef50a2f4b5bc8f672355c266a89150125ec495759aa3acf1f468e98900eb`, `BUILD_CMP=identical`,
SDK_PIN `c666da0ce8ba97d5542e9d321d40f9df10455e29`; `cargo horizon-mod check` `EXIT:0`
and `fits --build c666da0` `EXIT:0`; deployed by `gh-slice.sh mirror`
(`PACKAGE_DEPLOYED`), shot gate `SHOT_GATE=PASS run=51351354765 frames=9`.

### In-game verdicts (hosted run 51351354765)

Default leg:

```
  bonemealable age-less: buffer and progress held exact for 60 ticks, grass block standing, slot0 empty
  stone control: the arm fired at stone (0 FE left of 1280), so a non-bonemealable is not held
```

Inverted leg:

```
  SELFTEST_BONEMEAL: expecting the bonemealable grass block NOT to stand where the crop filter holds it (selftest: must fail)
FAIL: SELFTEST_BONEMEAL: the grass block still stands at (46,100,17) with the arm holding 1280 FE (selftest: must fail)
EXIT:1
```

The leg is fail-capable three ways: the arm holds exactly 1280 FE and progress 0
against the same grass block that the stone control is mined through, the hold is
the arm's own parsed `/oritech info` line (not a lookalike), and
`SELFTEST=bonemeal` inverts the hold read and exits 1 naming the observed FE.
The nine frames were read-open against the parsed assertions
(`crop-bonemeal.png` shows the arm at 1280/20000 with `addons crop`, target
`[46,100,17]`, progress 0, slot0 empty, then 0/20000 with slot0
`minecraft:cobblestone x1` after the stone control); verdict and sha256 hashes
are in `ports/_shared/evidence/oritech/shots-51351354765/visual-verdict.txt`,
PNGs deleted.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| crop filter, age-less bonemealables and modded crops | tested (was `blocked(no-bonemeal-validity-query)`, slice 21 deviation 6) | LQ2: a grass block (`is_bonemealable` true, no age) held with 1280 FE and progress 0 for 60 ticks; stone control mined; `SELFTEST=bonemeal` inverts it and exits 1 |
| `BlockStates::is_bonemealable` read | tested | the same LQ2 through `crop_reads` |
| hunter modes `HOSTILE_NEUTRAL`/`ALL` | tested since 0.2.61 | LL2 (cycle) |
| player chestplate charging, creeper charging, hunter looting | tested since 0.2.62-0.2.64 | LL3-LL5 |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 9 frame(s), sha256 7640696ebb21918c9bb449ad50fb8d256d81b8cb629d562dd6a6ef2f0237298b 2026a65e51aff6ad33e4630b40c4abbed0da7118d61e6135eae704a8440c1291 b4d578ebb5c696ac0ae1954fb3a61a9b9c49e3404be53d05b1102aa788d7dd7e 407722344a5639cc61f6221ca71e53e97867951b7f1ad39e70c2469144c73280 9284cb7ad74370fc92800f976af37fa8a82b9090b961b61df180eed02aaf8815 f3924b1cf4a4fb126a2dff2de5f90378df4e2e21122862ca8e58c12cc0505a5c 59b5057200337451315e144b7459a3e54390d29923332f4744b2a3d3b33f18a6 2821811b226ba1b2aad13c43fc820cb18ce2d189b047735f4dc4c9bd9f4876d6 19d97006f7eabf2139e2117965a5dbb81d5b02daad01dc35f70d177a0638c2f2, verdict recorded, PNGs deleted

CI: backend=github (manual workflow_dispatch of test-pipeline.yml on test/github-actions-oritech with selftest_name=bonemeal, final run 51351354765, GitHub-hosted ubuntu-24.04; the push-triggered twin was cancelled and no gh-slice route decision was recorded for the manual dispatch); single backend: no other backend tried

## Changelog (0.2.65)

> The crop filter knows what can still grow. It now holds any bonemealable
> block the age table does not cover - a grass block, a sapling, sugar cane,
> a modded crop - through the pin's `BlockStates::is_bonemealable`, upstream's
> `isValidBonemealTarget` stand-in, while the nine age-bearing vanilla crops
> keep their exact age rule and non-bonemealable blocks are still mined.
> Proven in game: a grass block stood for 60 ticks with the arm's 1,280 FE and
> progress untouched, the stone control was mined, and `SELFTEST=bonemeal`
> inverted the hold (`the grass block still stands ... (selftest: must fail)`).
> Package 674,343 B, sha256
> `7ac9ef50a2f4b5bc8f672355c266a89150125ec495759aa3acf1f468e98900eb`.

## Next slice

**The exo chestplate's inventory-tick power distribution (`not-ported`, slice 56
deviation 2).** Gap line: `BackstorageExoArmorItem.inventoryTick` - a worn
chestplate holding at least 10 FE hands energy to the other `ITEM_ENERGY` items
in the player's inventory every tenth tick, up to each one's capacity. The
surfaces now exist in this port (the `ITEM_ENERGY` provider and the
`PlayerSlot`/inventory places), so the family is one glue tick plus one rule.
In-game assertion that would prove it: a worn exo chestplate primed with 1,280
FE and a second exo chestplate in the hotbar - after ten ticks the worn one's
`oritech:energy` component falls by the moved amount and the hotbar one rises by
exactly it (both read from `ctl inventory`), while the same pair unworn moves
nothing; `SELFTEST_EXODIST=1` inverts the expected hotbar FE so the leg fails
`EXIT:1` naming the observed value.

## Slice 58 - the exo chestplate's inventory-tick power distribution (0.2.66, c666da0)

**The family:** slice 56's deviation 2 and the standing coverage row
`exo chestplate worn renderer / inventory-tick redistribution | not ported`. Upstream
`BackstorageExoArmorItem.inventoryTick` runs `distributePower` on the worn chest slot every
tenth game tick: a pack holding at least 10 FE hands energy to every other inventory stack
answering `ITEM_ENERGY` that is not full, up to its capacity. Pin
`c666da0ce8ba97d5542e9d321d40f9df10455e29` + mixins
`4b21053b491513f3991272cca1898e39889de06c`, launcher 0.2.114, class `content`, tier `deep`,
delivered in the **machines** shape on the existing chestplate item. Version 0.2.65 ->
**0.2.66**.

### The surface (gate evidence, c666da0)

- `ItemPart::inventory_tick` (`hooks/inventory_tick.rs:8-22`): "A server tick of `stack`, the
  stack a player carries in `slot`: where `Inventory.tick` calls `Item.inventoryTick`, for
  every stack, each tick ... `slot` is as `Inventory` saves it (0 to 35; the armour 100 feet
  to 103 head; -106 the off hand) ... `ItemPlace::PlayerSlot { player, slot }` reads and
  changes the stack ... Only the `ItemPart`s attached to `stack`'s item hear it."
- `ITEM_ENERGY` (`item/energy_capability.rs:42-43`, `horizon:item_energy`), `EnergyHandler`
  (`amount`/`capacity`/`insert`/`extract`, all writes in a transaction) and the pin's own
  `move_energy` (`:129`).
- `ItemPlace::PlayerSlot` numbering (`block/item_place.rs:22-31`); the pin's
  `native_carried_slot` maps `100..=103` to `armor.get_mut(103 - slot)` and the inventory loop
  is `0..inventory.len()` (36), so the walk covers 41 carried slots
  (`game/native_hooks/shared.rs:3571-3604`).
- `host.players().acting_player()` names the ticking player (`host/players.rs:26`), and
  `LevelRef::game_time` gives the level clock the `% 10` beat reads.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13 `4069b6d`)

| Fact | Upstream | This port |
|---|---|---|
| period | `tickPeriod = 10`, `world.getGameTime() % tickPeriod != 0` returns | `EXO_DISTRIBUTE_PERIOD`, `exo_distribute_due` |
| floor | `packStorage.getAmount() < 10` returns | `EXO_DISTRIBUTE_MINIMUM`, the same guard |
| worn only | `entity instanceof Player && getItemBySlot(CHEST).equals(stack)` | `event.slot == 102` (the pin's chest slot) |
| slots | `player.getInventory().getContainerSize()` (41), skipping empty, the pack and its slot | `exo_distribute_slots`: 0..36, 100..=103, -106, the pack's 102 skipped |
| per target | `EnergyApi.transfer(packStorage, stackStorage, Long.MAX_VALUE, false)`; the pack's max output is `energyUsage` (10,000) | `exo_distribute`: the pack's FE, up to `EXO_CHESTPLATE_MAX_EXTRACT` and the target's room; `move_energy` makes the move |
| target | any `EnergyApi.ITEM.find` handler with `amount < capacity` | any stack whose `ItemPlace` answers `ITEM_ENERGY` with room |

### What was added

- `src/runtime.rs`: `EXO_DISTRIBUTE_PERIOD`, `EXO_DISTRIBUTE_MINIMUM`, `exo_distribute_due`
  and `exo_distribute`. Two tests: the tenth-tick beat, and the hand-out clamps (the 10 FE
  floor, the pack's output limit, the target's room, a full target).
- `src/support.rs`: `exo_distribute_slots` (41 carried slots, the pack's skipped),
  `exo_distribute_tick` (the worn-slot check, the acting player, the level clock, then one
  `move_energy` transaction per target, handles re-read inside it) and one test pinning the
  slot walk.
- `src/lib.rs`: `ExoChestplatePart`, its `ItemPart::inventory_tick`, and the `item_part`
  registration for `oritech:exo_chestplate` in `register`.
- `tools/e2e.sh`: phase **EX1** (`exo_distribute_phase`) and `SELFTEST=exodist`
  (`SELFTEST_EXODIST=1`), the early selftest block, the header line and one screenshot in the
  same default leg.
- `horizon-mod.toml` **0.2.66** and its description; `Cargo.toml`; `README.md`;
  `RECEIPT.md`; `PLAN-slice58.md`.

### Deviations (slice 58)

1. **The transfer is `move_energy` per target in one transaction**, where upstream calls
   `EnergyApi.transfer` per stack. Both read the pack live between targets, so the observable
   (targets fill in slot order until the pack is under 10 FE) is the same.
2. **The worn check is the slot number**, not an identity comparison of the stack: in the
   pin a stack lives in exactly one slot, so `event.slot == 102` is upstream's `isEquipped`.
3. The pack's own 10,000 output limit is the exo chestplate's `energyUsage` constant the item
   handler already enforces; a foreign `ITEM_ENERGY` item would answer its own limits.

`## Upstream defects fixed` (0.2.66): none in the mod.

### TDD

| Step | Result | Log |
|---|---|---|
| hosted red (run 51385004937, head 65ee9d9) | **326 passed; 2 failed** - exactly `the_chestplate_distributes_every_tenth_tick` and `a_chestplate_hands_out_its_charge_up_to_its_limits_and_the_targets_room`, each at `todo!()` (`runtime.rs:4081`, `:4090`); fmt `EXIT:0`; e2e skipped by `needs: ladder`; `EXIT:101` | `run-51385004937/unit.log` |
| hosted green (run 51424858225, `selftest_name=exodist`, package 0.2.66) | fmt `EXIT:0`; unit **329 passed** `EXIT:0`; clippy `EXIT:0` (0 warnings); package x2 `BUILD_CMP=identical`; check `EXIT:0`; fits `EXIT:0`; default e2e **PASS + `EXIT:0`**; inverted `SELFTEST=exodist` **FAIL + `EXIT:1`** | `run-51424858225/` |

Intermediate reds, not TDD reds: **51383946226** (fmt, two wrapped `assert_eq!` lines);
**51388668118** (ladder green; the default e2e failed in EX1 because the phase primed the worn
pack and the hotbar target together, so the first ten-tick beat emptied the worn one into the
hotbar one before the "before" read - measured worn 0 / hotbar 1280; the phase now primes the
pack alone and reads it before introducing a target, and the unworn control is read the same
way); **51404222729** (ladder green, default e2e PASS, but the inverted leg ran the
push-triggered twin's generic `SELFTEST=1` and failed an unrelated pulverizer FE assertion;
`gh-slice.sh dispatch` prefers an existing push-triggered twin for the head, so the final leg
was a fresh `gh workflow run ... -f selftest_name=exodist`).

### Package (0.2.66)

Hosted x2, byte-identical: **676,752 B**, sha256
`f0f5b3e152b68c712399b7ceb63dcc70506cb266a78a334855d814fc5fb6239e`, `BUILD_CMP=identical`,
SDK_PIN `c666da0ce8ba97d5542e9d321d40f9df10455e29`; `cargo horizon-mod check` `EXIT:0` and
`fits --build c666da0` `EXIT:0`; deployed by `gh-slice.sh mirror` (`PACKAGE_DEPLOYED`), shot
gate `SHOT_GATE=PASS run=51424858225 frames=10`.

### In-game verdicts (hosted run 51424858225)

Default leg:

```
  worn chestplate primed: 1280 FE (no other energy item carried yet)
  after a ten-tick window: worn 0 FE, hotbar 1280 FE (the worn one gave up 1280)
  the same pair unworn over a ten-tick window: 1280/0 -> 1280/0 FE
```

Inverted leg:

```
  SELFTEST_EXODIST: expecting the hotbar chestplate NOT to take the worn one's charge (selftest: must fail)
FAIL: SELFTEST_EXODIST: the hotbar chestplate holds 1280 FE, expected 0 (selftest: must fail)
EXIT:1
```

The leg is fail-capable three ways: the worn stack's component falls by exactly what the
hotbar stack's rises (conservation, not "some FE appeared"), the same primed pair with no
chest worn moves nothing (the differential), and `SELFTEST=exodist` inverts the hotbar read
and exits 1 naming the observed value. The ten frames were read-open against the parsed
assertions (the new `exo-distribute.png` shows the two Exo Chestplate stacks in the hotbar
after the unworn control); verdict and sha256 hashes are in
`ports/_shared/evidence/oritech/shots-51424858225/visual-verdict.txt`, PNGs deleted.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| exo chestplate inventory-tick redistribution (`BackstorageExoArmorItem.inventoryTick`) | tested (was `not ported`, slice 56 deviation 2) | EX1: worn 1280 -> 0 while the hotbar stack 0 -> 1280 in one ten-tick window; unworn pair 1280/0 -> 1280/0; `SELFTEST=exodist` inverts it and exits 1 |
| exo chestplate worn renderer | not ported | the iron template's look (slice 56 deviation 1) |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 10 frame(s), sha256 c5896b50d1a8d9f728e84b0783ab77eb1c4115cc7217d38c1671c5b132deabca 7a780262337ee5d71de9ca8f5d0770a692f44dedc7c898ea974725b07d8b41da 7a918f182849e883a59c680e86a4aa2da386fd00a7d9035ec249fcd177d8fdb0 3d00ec602d9d872bce77f6e4e76b27621892114c6439baf895ec32b1af7f0f49 2a16e0bfd82e521e76c29c1d040b839c9a6a40c29a550dbaf26c33c98f2a0b48 03569db5019ae8100616ce1a55ba045707a2d6731b5aa6ac7a1ec4bac5df6701 c0cee6f1f02014f31ce0a01723d8d72e075cad4ef6b88c2f9340c699dd8b2524 9bc6ad0752bbfae93ed08c7c9fb0059c617ceb8ba4e8c20301cdda6f3416c1aa 8bba20e5b5ebab51d634fbe9893e4774eb2a9b81207d3fec9929572c274b14d0 4e204e31b912a104d38bd49295839d98c20e2c0ee9077f00aaf50cdc90e05dde, verdict recorded, PNGs deleted

CI: backend=github (manual workflow_dispatch of test-pipeline.yml on test/github-actions-oritech with selftest_name=exodist, final run 51424858225, GitHub-hosted ubuntu-24.04; no gh-slice route decision was recorded for the manual dispatch); single backend: no other backend tried

## Changelog (0.2.66)

> The exo chestplate shares its charge. Every tenth tick a worn chestplate
> holding at least 10 FE hands energy to the other energy items in the
> player's inventory, up to each one's capacity - upstream's
> `BackstorageExoArmorItem.inventoryTick` and `distributePower`. Proven in
> game: a worn chestplate primed with 1,280 FE read 0 after one ten-tick
> window while a second chestplate in the hotbar read exactly 1,280, the same
> pair with no chest worn stayed 1,280/0, and `SELFTEST=exodist` inverted the
> hotbar read (`the hotbar chestplate holds 1280 FE, expected 0 (selftest:
> must fail)`). Package 676,752 B, sha256
> `f0f5b3e152b68c712399b7ceb63dcc70506cb266a78a334855d814fc5fb6239e`.

## Next slice

**The exo chestplate's worn renderer and its unbreakable flag (`not-ported`, slice 56
deviation 1).** Gap line: the exo chestplate is declared from `minecraft:iron_chestplate`,
so it wears as iron armour and draws the iron look; the jar's exo renderer (a GeckoLib
armor model) and its unbreakable flag are not ported. That is a client-render family, so
the honest next in-game assertion is on the server-visible half: an exo chestplate that
takes damage reads its durability unchanged after a hit where the iron template's would
fall (the `unbreakable` component), asserted from `ctl inventory`'s `durability_left`
before and after. The renderer itself needs a read-open frame against the iron look, which
this pin's armour render path may not express.

## Slice 59 - the exo chestplate's unbreakable flag (0.2.67, ee172b7)

**The family:** slice 56's deviation 1 and the standing coverage row
`exo chestplate worn renderer | not ported` (the server-visible half). Upstream
`ToolsContent.UNBREAKING_SETTINGS` gives the exo items
`stacksTo(1).durability(0).component(DataComponents.UNBREAKABLE, new Unbreakable(true))`
(`:34-35`) and `EXO_CHESTPLATE` is built with `ELECTRIC_SETTINGS`, the same
properties (`:48`). The port re-cuts the port to the campaign pin
`ee172b7b26ebc080a62d0914363e5e3c4de68c84` + mixins
`4b21053b491513f3991272cca1898e39889de06c` (game 26.4.1, launcher 0.2.123,
class `content`, tier `deep`, machines shape on the carried chestplate item)
and marks the chestplate unbreakable in its carried declaration. Version
0.2.66 -> **0.2.67** (product change, after re-checking main and open MRs:
`main` head 0.2.66 ours, open MRs !1937/!1806 are the older 0.2.16).

### The surface (gate evidence, ee172b7)

- A content item declaration takes a `components` patch
  (`horizon-mod-package/src/content.rs` `ItemFile.components`, `:1153-1163`),
  validated by `check_components` (`:2513-2536`).
- `unbreakable` is a unit component: "requires an object, ignores its fields
  and normalizes to `{}`; scalars and lists are rejected. Matching requires
  effective presence, including item defaults, while an explicit removal
  suppresses that default"
  (`docs/modding/src/how-to/native-mods/062-builtin-item-ingredients.md:169`).
- The armour wear path projects it from the item's **default** components:
  `damage_stack_worn` (`horizon-client/src/game/items/durability.rs:96-140`)
  sets `unbreakable` from the stack patch or `item.components`, and
  `hurt_equipment` (`item_durability.rs:181-215`) skips any piece whose
  `unbreakable` is present before Unbreaking or hooks.
- `ctl inventory` prints `max_damage`/`durability_left` only when
  `stations::is_damageable` (`stations.rs:236-241`) says so; an unbreakable
  stack carries no `durability_left` and shows no durability bar.

### The jar's numbers (upstream `Rearth/Oritech` v1.2.13 `4069b6d`)

| Fact | Upstream | This port |
|---|---|---|
| unbreakable | `DataComponents.UNBREAKABLE` `Unbreakable(true)` on the exo items | `"components": {"minecraft:unbreakable": {}}` in `data/oritech/horizon/item/exo_chestplate.json` |
| durability | `durability(0)` | inherited from the iron template's `max_damage` 240, but never worn (unbreakable) |
| bar | `ExoArmorItem.isBarVisible` false | no `durability_left` in `ctl inventory` and no bar drawn |
| control | iron chestplate takes the hit | the same `damage @s 4 minecraft:mob_attack` wears it `0 -> 1` (`240 -> 239`) |

### What was added

- `tools/carry_content.py`: the exo chestplate's `horizon/item` declaration now
  carries the `components` patch `{"minecraft:unbreakable": {}}` (same style as
  `target_designator`); `data/oritech/horizon/item/exo_chestplate.json`
  regenerated (`carry_content.py --check`: 811 files, 0 differ).
- `src/support.rs`: re-cut to ee172b7 drops the c666da0-only `facing` fields
  from `ModContainer`/`ModEnergyBuffer` (`E0560` at the first red run); the
  slice-59 declaration test `the_exo_chestplate_declaration_carries_upstreams_unbreakable_flag`
  was written first (red against the template-only declaration).
- `tools/e2e.sh`: phase **EX2** (`exo_unbreakable_phase`) and its early
  `SELFTEST=unbreakable` (`SELFTEST_EXOFLAG=1`) block. The hit is
  `damage @s 4 minecraft:mob_attack`: `minecraft:generic` is in
  `#minecraft:bypasses_armor` (`DamageKind::Generic` answers true in the pin's
  `mobs.rs:1017`), so it never wears armour and made the iron control read
  `0 -> 0` (run 51613689268). One screenshot in the same default leg.
- `horizon-mod.toml` **0.2.67** (description, game 26.4.1, horizon ee172b7),
  `Cargo.toml`; `README.md`; `RECEIPT.md`; `CONTENT.md`; `PLAN-slice59.md`.

### Deviations (slice 59)

1. **The exo chestplate's worn renderer is still the iron template's look.**
   Upstream's GeckoLib armour model is a client-render family the pin's armour
   render path has no surface for; only the server-visible unbreakable flag is
   ported and proved.
2. **`durability(0)` is not patched onto `max_damage`.** The iron template's
   `max_damage` 240 stays; the `unbreakable` component makes the stack
   non-damageable (`is_damageable` returns false, `ctl inventory` prints no
   `durability_left`), which is the observable upstream declares.
3. **The re-cut removed the c666da0 `facing` fields** from
   `ModContainer`/`ModEnergyBuffer`: the ee172b7 `ModContainer` and
   `ModEnergyBuffer` have no `facing` field (`horizon-mod-vocab/src/item/containers.rs:215-221,276-286`).
   The machines declare no direction-valued property, so nothing is lost.

`## Upstream defects fixed` (0.2.67): none in the mod.

### TDD

| Step | Result | Log |
|---|---|---|
| hosted red (run 51611385147, head bbcee6e, after the re-cut's `facing` fix) | **329 passed; 1 failed** - exactly `the_exo_chestplate_declaration_carries_upstreams_unbreakable_flag` at `the exo chestplate declaration carries a component patch` (`support.rs:11450`); fmt `EXIT:0`; e2e skipped by `needs: ladder`; `EXIT:101` | `run-51611385147/unit.log` |
| hosted green (run 51624787671, head 54b6741, `selftest_name=unbreakable`, package 0.2.67) | fmt `EXIT:0`; unit **330 passed** `EXIT:0`; clippy `EXIT:0` (0 warnings); package x2 `BUILD_CMP=identical`; check `EXIT:0`; fits `EXIT:0`; default e2e **PASS + `EXIT:0`**; inverted `SELFTEST=unbreakable` **FAIL + `EXIT:1`**; `SHOT_GATE=PASS frames=11` | `run-51624787671/` |

Intermediate reds, not TDD reds: **51610073623** (re-cut compile red: `E0560`
`ModContainer`/`ModEnergyBuffer` have no field `facing` at `support.rs:549`,
`:600`; `EXIT:101`); **51613689268** (ladder green, default e2e failed in EX2:
the iron chestplate control read `damage 0 -> 0, durability_left 240 -> 240`
because `minecraft:generic` bypasses armour; the phase now hits with
`minecraft:mob_attack`). The earlier pre-re-cut reds at c666da0 (51451909242
fmt, 51454039905 unit) were on the old pin and are superseded.

### Package (0.2.67)

Hosted x2, byte-identical: **677,974 B**, sha256
`aab1d3f190096842e54fe97934632a4673c7139bae73127d3a8ac8d9a081ba06`, `BUILD_CMP=identical`,
SDK_PIN `ee172b7b26ebc080a62d0914363e5e3c4de68c84`; `cargo horizon-mod check` `EXIT:0`
(`oritech 0.2.67 (native-mod, format native-1/ee172b7b26ebc080a62d0914363e5e3c4de68c84/4b21053b491513f3991272cca1898e39889de06c, for 26.4.1)`)
and `fits --build ee172b7` `EXIT:0`; deployed by `gh-slice.sh mirror`
(`PACKAGE_DEPLOYED`), shot gate `SHOT_GATE=PASS run=51624787671 frames=11`.

### In-game verdicts (hosted run 51624787671)

Default leg:

```
  exo chestplate worn: {"item":"oritech:exo_chestplate","damage":0,"durability_left":"none"}
  after a 4-damage hit: {"item":"oritech:exo_chestplate","damage":0,"durability_left":"none"}
  iron chestplate under the same hit: damage 0 -> 1, durability_left 240 -> 239
```

Inverted leg:

```
  SELFTEST_EXOFLAG: expecting the exo chestplate to lose durability where the pin refuses it (selftest: must fail)
FAIL: SELFTEST_EXOFLAG: the exo chestplate kept its damage at 0 after the hit, expected a fall (selftest: must fail)
EXIT:1
```

The leg is fail-capable three ways: the exo chestplate reads `damage 0` and no
`durability_left` before and after the same `mob_attack` hit that wears the
iron chestplate control `0 -> 1` (`durability_left 240 -> 239`), the value is
the chest armour slot's own JSON from `ctl inventory`, and
`SELFTEST=unbreakable` inverts the exo read and exits 1 naming the observed
damage. The eleven frames were read-open against the parsed assertions
(`exo-unbreakable.png` shows the survival inventory with the Exo Chestplate on
the chest slot and no durability bar, chat `Applied 4.0 damage to Pl...`);
verdict and sha256 hashes are in
`ports/_shared/evidence/oritech/shots-51624787671/visual-verdict.txt`, PNGs
deleted.

### Coverage moved

| Family | Status | Evidence |
|---|---|---|
| exo chestplate unbreakable flag (`DataComponents.UNBREAKABLE`) | tested (was `not ported`, slice 56 deviation 1 server half) | EX2: worn exo chestplate `damage 0`, no `durability_left` after `damage @s 4 minecraft:mob_attack`; iron control `0 -> 1`; `SELFTEST=unbreakable` inverts it and exits 1 |
| exo chestplate worn renderer | not ported | the iron template's look (deviation 1) |

Skills: superpowers/using-superpowers,writing-plans,test-driven-development,systematic-debugging,verification-before-completion; BeautifulRust/rust-best-practices

Visual: screenshots read-open 11 frame(s), sha256 f55d8d8b5785733286fa231cbbc11d2350fe4c3be2cf6e4a16814b35b28a5b18 c3e2399b56b5a32e58aee1ac1534fe068a03a7259991c8d29627fbb832564be8 ac62cbe8ebdb9cbe5582521a4006bf766c2581dc650377be24521069ef7a122c de30712303f784479e8f13eccbad726ef469e47d886e5d5da87c8bb42beb6e92 40120ad82af77b626e0ba357ed21ab54cff00e1211fa66e1b725bc870ef00d3b ff10db32d1dd85020faa406c7db382d90abf68a7b1c57930a1297c8e19f30a9f 9a0e0ef3f296c4d986c4c745b214bcfa0f45b5924d2fd5fd090c61168fab759f f6955c4797b940d124d72ad0c8fe8fc10800daf42fe335396bba93cfa6562101 802e1001fe5fc78ddd24d759b8a88278f252a8cb0dc115d050bd29dcfb4e0361 9ebe6900a5bbc6d4a336ef7481d7190afe48ab23c50a7829ccf19556f3ba7b7b c6252c23c13a2ff95efea1aae1def61d1a857e2929061ea490318d0a3f1ec828, verdict recorded, PNGs deleted

CI: backend=github (ROUTE_DECISION backend=github kind=full runner_label=ubuntu-24.04; hosted run 51624787671 on test/github-actions-oritech, selftest_name=unbreakable, GitHub-hosted ubuntu-24.04); single backend: no other backend tried

## Changelog (0.2.67)

> The exo chestplate is unbreakable. Its carried declaration patches
> `minecraft:unbreakable` over the iron template, upstream's
> `DataComponents.UNBREAKABLE` (`ToolsContent.UNBREAKING_SETTINGS` /
> `ELECTRIC_SETTINGS`), so a hit leaves its damage unchanged and it shows no
> durability bar while the plain iron chestplate loses one point under the
> same hit. Proven in game: the worn Exo Chestplate read `damage 0` and no
> `durability_left` after a 4-damage `mob_attack` hit where the iron control
> read `damage 0 -> 1` (`durability_left 240 -> 239`), and
> `SELFTEST=unbreakable` inverted the read (`the exo chestplate kept its
> damage at 0 after the hit, expected a fall (selftest: must fail)`). Re-cut
> to the campaign pin ee172b7 (game 26.4.1, launcher 0.2.123). Package
> 677,974 B, sha256
> `aab1d3f190096842e54fe97934632a4673c7139bae73127d3a8ac8d9a081ba06`.

## Next slice

**The exo chestplate's worn renderer (`not-ported`, slice 56 deviation 1).**
Gap line: the exo chestplate is declared from `minecraft:iron_chestplate`, so
it draws the iron template's look; upstream's GeckoLib exo armour model is not
ported. The pin's armour render path exposes no GeckoLib model surface; the
honest next step is a surface check of the ee172b7 client render hooks
(`player_model`/armour layer hooks in `docs/modding` and `sdk/ee172b7`) to
decide whether a worn exo texture or model can be attached, recording
`blocked(no-armor-model-render-surface)` with grep cites if not. If a surface
exists, the in-game assertion is a read-open `--offscreen` frame of a player
wearing `oritech:exo_chestplate` (`ctl screenshot`, after `item replace entity
@s armor.chest with oritech:exo_chestplate 1`) showing the exo texture on the
chest where the iron-template control frame shows the iron look, plus
`SELFTEST=exorender` inverting a parsed pixel/component read.
