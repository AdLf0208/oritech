# Working on Oritech (native Horizon mod, SDK format)

> **Build/test is hosted only:** use `ports/tools/gh-slice.sh` (`test/github-actions-<mod>`);
> the workflow runs fmt/clippy/test, package x2 + check/fits + e2e and uploads `hmod-package-<runid>`;
> `mirror` deploys the `.hmod`. Do not run local cargo/build/test/e2e; see `../_shared/github-actions-pipeline.md`.

This repository is the port, not Horizon and not horizon-mixins. Never modify the original
checkout or player resources; do not commit `target/`, `.horizon/`, exported sources or Minecraft
assets.

**There is no staging step and no mixin plan.** One flat `.hmod` holds `horizon-mod.toml` (the only
identity, `api = "0.2"`, `[native]` pins), `Cargo.toml` (whose **only** dependency is
`horizon-mod-api` from the fetched `.horizon/sdk/`; the registry refuses a registry crate, R9),
`src/lib.rs` (the one `#[mod_api::horizon_mod] impl Hooks` and the block-entity Parts),
`src/support.rs` (the glue: declarations, saved state, ticks, the right-click, the energy move and
the commands), `src/runtime.rs` (the pure logic, unit-tested) and `src/json.rs` (a small,
dependency-free JSON reader: the recipe parsers read their files through it). `assets/` and `data/`
are the carried content and travel in the same file. The retired `.hnmod` layout is history:
`../_shared/evidence/oritech/retired-hnmod-0.1.0/`.

Keep every gameplay rule and number in `src/runtime.rs` with its test; the glue only reads the game,
calls `runtime`, and writes the result back. `src/runtime.rs`'s **slice-1 rules** are unchanged from
the retired port up to and including `after_consuming` — do not "tidy" them; the only edits since are
the recipe-JSON type (`crate::json::Value` instead of `serde_json::Value`, 0.2.14) and slice 2's
appended Powered Furnace rules (`FURNACE_*`, `Furnace`, `SmeltingRecipe`, `CORES`, `core_quality`,
`furnace_ticks`, `furnace_energy_usage`, and the shared `advance` step the two machines use), slice
3 the Industrial Chiller's (`COOLER_*`, `FluidInput`, `tank_matches`, `cooler_output_fits`,
`after_draining`, `CoolerRecipe`, `Cooler`, on the same `advance`) and slice 4 the Lava Generator's
(`LAVA_*`, `EnergyTarget`, `lava_output_targets`, `lavagen_ticks`, `LavaGenerator`, `LavaGenRecipe`,
`parse_fluid_input`), slice 5 the addon system's (`*_ADDON`, `ADDON_BLOCKS`, `AddonSettings`,
`Addons`, `Burst`, `energy_usage`, `processing_ticks`, …), slice 6 the Control Unit Addon's
(`REDSTONE_ADDON`, its neutral settings, `redstone_disables`) and slice 8 the Assembler's
(`ASSEMBLER_*`, `craft_plan`, `insert_slot`, `AssemblerRecipe`, `Assembler`), slice 9 the
Centrifuge's (`CENTRIFUGE_*`, `centrifuge_energy_usage`, `centrifuge_ticks`, `centrifuge_can_run`,
`centrifuge_output_fits`, `CentrifugeRecipe`, `Centrifuge`, `FLUID_ADDON`) and slice 10 the
Foundry's (`FOUNDRY_*`, `foundry_energy_usage`, `foundry_ticks`, `FoundryRecipe`, `Foundry`). A declaration or
readout test belongs next to its code in `src/support.rs`.
