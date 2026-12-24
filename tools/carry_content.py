#!/usr/bin/env python3
"""Carry Oritech's content out of the ATM10 jar into the package root.

Slices 1 to 6 carried the machines, the cores and the seven addons; slice 7 adds
the material and component chain (seven items, three plating blocks, the tags
their recipes name and the eighteen recipes themselves).

Every carried file is copied byte for byte from
`../_shared/licence-cache/oritech-neoforge-1.21.1-1.2.13.jar`; every authored
file is written here from values read out of that jar or the upstream source
(`FINDINGS.md`), and `CONTENT.md` says which is which. The output is
deterministic: two runs give the same bytes.

    python3 tools/carry_content.py           # write assets/ + data/
    python3 tools/carry_content.py --check   # exit 1 if either differs
"""
from __future__ import annotations

import json
import sys
import zipfile
from pathlib import Path

PORT = Path(__file__).resolve().parents[1]
ROOT = PORT.parent
JAR = ROOT / "_shared/licence-cache/oritech-neoforge-1.21.1-1.2.13.jar"
CONTENT = PORT
NS = "oritech"

# --- carried from the jar, byte for byte -------------------------------------

CARRIED = [
    # The machines' own textures: the jar's GeckoLib `.geo` models are the look,
    # and these are their base textures. They are mapped onto a full cube below
    # because the pin has no GeckoLib renderer.
    "assets/oritech/textures/block/models/basic_generator_block.png",
    "assets/oritech/textures/block/models/pulverizer_block.png",
    "assets/oritech/textures/block/models/powered_furnace_block.png",
    # Slice 3's chiller: same shape again (`blockstates/cooler_block.json` names
    # the `machine_speed_addon` placeholder, the look is the `.geo` model).
    "assets/oritech/textures/block/models/cooler_block.png",
    # Slice 4's lava generator: the same placeholder blockstate and `.geo` model.
    "assets/oritech/textures/block/models/lava_generator_block.png",
    # Slice 8's assembler: the same placeholder blockstate (it names the
    # `machine_speed_addon` model) and the same kind of `.geo` model.
    "assets/oritech/textures/block/models/assembler_block.png",
    # Slice 9's centrifuge: the same placeholder blockstate and `.geo` model.
    "assets/oritech/textures/block/models/centrifuge_block.png",
    # Slice 10's foundry: the same placeholder blockstate (`blockstates/foundry_block.json`
    # names the `machine_speed_addon` model) and the same kind of `.geo` model.
    "assets/oritech/textures/block/models/foundry_block.png",
    # Slice 11: the Fragment Forge's own GeckoLib base texture (`fragmentForgeData`:
    # 50,000 FE / 2,048 insert / 256 FE a tick, one input and three outputs).
    "assets/oritech/textures/block/models/fragment_forge_block.png",
    # The raw nickel its `grinder/ore/iron.json` produces, and the smelting file
    # that turns it into the ingot the component chain needs.
    "assets/oritech/models/item/raw_nickel.json",
    "assets/oritech/textures/item/raw_nickel.png",
    # Slice 12: the Atomic Forge's GeckoLib base texture and the silicon wafer
    # its one carried recipe makes. The block's jar state names the
    # `machine_speed_addon` placeholder and its item model is `builtin/entity`,
    # so both are authored here, as for the other machines.
    "assets/oritech/textures/block/models/atomic_forge_block.png",
    "assets/oritech/models/item/silicon_wafer.json",
    "assets/oritech/textures/item/silicon_wafer.png",
    # Slice 13: the Refinery and its chamber module: the same GeckoLib
    # placeholder blockstate and base textures as the other machines.
    "assets/oritech/textures/block/models/refinery_block.png",
    "assets/oritech/textures/block/models/refinery_module_block.png",
    # Slice 15: the Deep Drill's GeckoLib base texture (the jar's blockstate
    # names the `machine_speed_addon` placeholder, as for the other machines).
    "assets/oritech/textures/block/models/deep_drill_block.png",
    # Slice 16: the Enderic Laser arm's GeckoLib base texture (the jar's
    # blockstate names the same `machine_speed_addon` placeholder).
    "assets/oritech/textures/block/models/laser_arm_block.png",
    # Slice 23: the Addon Splicer's GeckoLib base texture (same placeholder).
    "assets/oritech/textures/block/models/shrinker_block.png",
    # Slice 41: the Bio Generator's GeckoLib base texture (same placeholder).
    "assets/oritech/textures/block/models/bio_generator_block.png",
]

# The pulverizer recipes whose input and output both exist in this slice are the
# jar's own files, with one change: a 1.21.1 recipe writes its ingredient as an
# object (`{"item": …}` / `{"tag": …}`), and 26.3's recipe loader rejects that
# form ("invalid ingredient (unresolved tag or malformed input)") — the file is
# then dropped and the recipe can never craft. They are emitted in the bare form
# 26.3 takes (`"minecraft:bone"` / `"#minecraft:coal_ores"`); everything else
# (results, time, id) is the jar's. See notes.md, "Carry defect fixed".
REWRITTEN_RECIPES = [
    "data/oritech/recipe/pulverizer/bone.json",
    "data/oritech/recipe/pulverizer/blaze.json",
    "data/oritech/recipe/pulverizer/dripstone.json",
    "data/oritech/recipe/pulverizer/glowstoneore.json",
    "data/oritech/recipe/pulverizer/coalore.json",
    "data/oritech/recipe/pulverizer/diamondore.json",
    "data/oritech/recipe/pulverizer/lapisore.json",
    # Slice 3: the chiller's recipes (water -> ice, lava -> obsidian), plus
    # 0.2.20's `snow.json`: 1000 mB (the bucket default — the jar file names
    # no amount) of `oritech:still_steam` -> 3 snow blocks in 200 ticks. The
    # fluid is declared in `Hooks::register` since this slice, so the recipe
    # can match.
    "data/oritech/recipe/cooler/ice.json",
    "data/oritech/recipe/cooler/obsidian.json",
    "data/oritech/recipe/cooler/snow.json",
    # Slice 4: the lava generator's 100 mB of `minecraft:lava` for 120 ticks,
    # plus 0.2.20's `sheolfire.json`: 100 mB of `oritech:still_sheol_fire`
    # for 800 ticks (the jar's second lavagen file).
    "data/oritech/recipe/lavagen/lava.json",
    "data/oritech/recipe/lavagen/sheolfire.json",
    # Slice 9: the centrifuge's two carried recipes and the chain that makes them
    # real. The pulverizer's coal recipe yields the `oritech:coal_dust` the
    # centrifuge's `c:dusts/coal` tag names; `carbon.json` yields
    # `oritech:carbon_fibre_strands`; `core3` (eight `c:carbon_fibre` + redstone)
    # consumes them. `fluid/clay.json` is the one fluid file whose fluid
    # (`minecraft:water`) and result both exist here.
    "data/oritech/recipe/pulverizer/coal.json",
    "data/oritech/recipe/centrifuge/carbon.json",
    "data/oritech/recipe/centrifuge/fluid/clay.json",
    "data/oritech/recipe/crafting/core3.json",
    # Slice 10: the foundry's four alloys whose result and every ingredient
    # resolve here, and the block's own crafting recipe. The other 25 alloys are
    # refused — `notes.md` has the per-family reasons, and the refinery's whole
    # 22 files are blocked on the mod's own fluids (`#c:naphtha` names no mod in
    # this pack and the pin has no fluid-tag query).
    "data/oritech/recipe/foundry/alloy/steel.json",
    "data/oritech/recipe/foundry/alloy/electrum.json",
    "data/oritech/recipe/foundry/alloy/adamant.json",
    "data/oritech/recipe/foundry/alloy/netherite.json",
    # Slice 44: the foundry's gem alloys - two gems of one metal -> three
    # ingots in 80 ticks. Slice 46 carries the platinum file too, now that
    # `oritech:platinum_ingot` exists.
    "data/oritech/recipe/foundry/alloy/gem/iron.json",
    "data/oritech/recipe/foundry/alloy/gem/copper.json",
    "data/oritech/recipe/foundry/alloy/gem/gold.json",
    "data/oritech/recipe/foundry/alloy/gem/nickel.json",
    "data/oritech/recipe/foundry/alloy/gem/platinum.json",
    "data/oritech/recipe/crafting/foundry.json",
    # Slice 11: the Fragment Forge. The seventeen `oritech:grinder` files whose
    # result and every ingredient resolve here (the jar's other 97 name mod
    # dusts/clumps/gems/plastics, another mod, or `c:` tags this pack has no block
    # for — notes.md has one reason per family). `ore/iron.json` is the nickel
    # chain: `#minecraft:iron_ores` -> 2 raw iron + 1 `oritech:raw_nickel`, 40 ticks
    # at 256 FE a tick. `nickel_ingot_from_smelting_raw_nickel.json` closes it in
    # the powered furnace: `cookingtime: 200` -> 100 ticks for 3,200 FE.
    "data/oritech/recipe/grinder/blaze.json",
    "data/oritech/recipe/grinder/bone.json",
    "data/oritech/recipe/grinder/coal.json",
    "data/oritech/recipe/grinder/coalore.json",
    "data/oritech/recipe/grinder/diamondore.json",
    "data/oritech/recipe/grinder/dripstone.json",
    "data/oritech/recipe/grinder/glowstoneore.json",
    "data/oritech/recipe/grinder/lapisore.json",
    "data/oritech/recipe/grinder/netheritescrap.json",
    "data/oritech/recipe/grinder/prismarine.json",
    "data/oritech/recipe/grinder/quartzore.json",
    "data/oritech/recipe/grinder/redstoneore.json",
    "data/oritech/recipe/grinder/sand.json",
    "data/oritech/recipe/grinder/string.json",
    "data/oritech/recipe/grinder/ore/copper.json",
    "data/oritech/recipe/grinder/ore/gold.json",
    "data/oritech/recipe/grinder/ore/iron.json",
    # Slice 47: the Fragment Forge's dust files - one ingot through its
    # `c:ingots/<metal>` tag into one dust in 40 ticks. Platinum's tag is slice
    # 46's; the other four are the dust chain's.
    "data/oritech/recipe/grinder/dust/iron.json",
    "data/oritech/recipe/grinder/dust/copper.json",
    "data/oritech/recipe/grinder/dust/gold.json",
    "data/oritech/recipe/grinder/dust/nickel.json",
    "data/oritech/recipe/grinder/dust/platinum.json",
    # Slice 48: the Fragment Forge's small-dust files - one nugget through its
    # `c:nuggets/<metal>` tag into one small dust in 40 ticks. The five nugget
    # tags and the five small dusts are the dust chain's (slice 42).
    "data/oritech/recipe/grinder/smalldust/iron.json",
    "data/oritech/recipe/grinder/smalldust/copper.json",
    "data/oritech/recipe/grinder/smalldust/gold.json",
    "data/oritech/recipe/grinder/smalldust/nickel.json",
    "data/oritech/recipe/grinder/smalldust/platinum.json",
    # Slice 49: the Fragment Forge's raw-ore files - one raw ore through its
    # `c:raw_materials/<metal>` tag into a clump plus two small clumps of the
    # next metal in 40 ticks (the first grinder family that fills all three
    # output slots). Platinum's file is refused: it has no `time` field, and
    # the parser refuses a time-less grinder recipe (its `oritech:fluxite`
    # result is carried, but the recipe cannot run without a time).
    "data/oritech/recipe/grinder/raw/iron.json",
    "data/oritech/recipe/grinder/raw/copper.json",
    "data/oritech/recipe/grinder/raw/gold.json",
    "data/oritech/recipe/grinder/raw/nickel.json",
    "data/oritech/recipe/nickel_ingot_from_smelting_raw_nickel.json",
    # Slice 12: the only one of the jar's 19 `atomicforge/**` files whose result
    # and every ingredient resolve here — `c:carbon_fibre` + 2 x `c:silicon`
    # -> one `oritech:silicon_wafer` in 5 ticks. Its only downstream consumer
    # (`advcomputer.json`) needs `processing_unit` from `#c:plates/plastic`, the
    # blocked refinery/oil chain; the wafer is carried as the machine's proof
    # and no use is invented (notes.md → *Slice 12*).
    "data/oritech/recipe/atomicforge/wafer.json",
    # Slice 13: the one refinery file whose input and outputs all resolve in
    # this package — 1000 mB of lava (the bucket default) -> 4000
    # still_steam + 100 still_sulfuric_acid + 200 still_sheol_fire in 80
    # ticks. The other 31 refinery files stay uncarried (notes.md): they take
    # the mod's own still_* fluids as *inputs* from other producers, name
    # `#c:` fluid tags no fluid here declares, or emit clump items this
    # package does not have.
    "data/oritech/recipe/refinery/lava.json",
    # Slice 15: the eleven `oritech:deep_drill` files — one resource-node block
    # (the world below the drill, never consumed) -> its raw drop, `time: 1` in
    # every file. The entity's duration is the config's 20 steps, not this
    # `time` (notes.md, slice 15). The drill block's own crafting recipe
    # (`crafting/deepdrill.json`) is not carried: it takes
    # `heisenberg_compensator`, `duratium_ingot` and `overcharged_crystal`,
    # none of which this package declares.
    "data/oritech/recipe/deepdrill/coal.json",
    "data/oritech/recipe/deepdrill/copper.json",
    "data/oritech/recipe/deepdrill/diamond.json",
    "data/oritech/recipe/deepdrill/emerald.json",
    "data/oritech/recipe/deepdrill/gold.json",
    "data/oritech/recipe/deepdrill/iron.json",
    "data/oritech/recipe/deepdrill/lapis.json",
    "data/oritech/recipe/deepdrill/nickel.json",
    "data/oritech/recipe/deepdrill/platinum.json",
    "data/oritech/recipe/deepdrill/redstone.json",
    "data/oritech/recipe/deepdrill/uranium.json",
    # Slice 41: the bio generator's one fuel whose ingredient resolves in this
    # package - `#oritech:biomatter`, authored below from the jar's tag with
    # only the entries 26.3 has (vanilla plant matter). The other six biogen
    # files name Oritech items this package does not carry.
    "data/oritech/recipe/biogen/rawbio.json",
    # Slice 42: the ore-processing dust chain, five metals. Every file below
    # has all its ingredients and results in this package's items or in 26.3's
    # own registry (the `c:` tags are declared in CONVENTION_TAGS below).
    # Pulverizer: an ore into raw ores, a raw ore into dust + 3 small dust (the
    # first carried two-result recipes), an ingot into dust, a nugget into
    # small dust.
    "data/oritech/recipe/pulverizer/ore/iron.json",
    "data/oritech/recipe/pulverizer/ore/copper.json",
    "data/oritech/recipe/pulverizer/ore/gold.json",
    "data/oritech/recipe/pulverizer/raw/iron.json",
    "data/oritech/recipe/pulverizer/raw/copper.json",
    "data/oritech/recipe/pulverizer/raw/gold.json",
    "data/oritech/recipe/pulverizer/raw/nickel.json",
    "data/oritech/recipe/pulverizer/raw/platinum.json",
    "data/oritech/recipe/pulverizer/dust/iron.json",
    "data/oritech/recipe/pulverizer/dust/copper.json",
    "data/oritech/recipe/pulverizer/dust/gold.json",
    "data/oritech/recipe/pulverizer/dust/nickel.json",
    # Slice 46: the fifth dust file, unlocked by the `c:ingots/platinum` tag.
    "data/oritech/recipe/pulverizer/dust/platinum.json",
    "data/oritech/recipe/pulverizer/smalldust/iron.json",
    "data/oritech/recipe/pulverizer/smalldust/copper.json",
    "data/oritech/recipe/pulverizer/smalldust/gold.json",
    "data/oritech/recipe/pulverizer/smalldust/nickel.json",
    "data/oritech/recipe/pulverizer/smalldust/platinum.json",
    # Smelting: dust back into its ingot (the vanilla ingots for iron, copper
    # and gold; the port's for nickel) and small dust into its nugget.
    "data/oritech/recipe/iron_ingot_from_smelting_iron_dust.json",
    "data/oritech/recipe/copper_ingot_from_smelting_copper_dust.json",
    "data/oritech/recipe/gold_ingot_from_smelting_gold_dust.json",
    "data/oritech/recipe/nickel_ingot_from_smelting_nickel_dust.json",
    "data/oritech/recipe/iron_nugget_from_smelting_small_iron_dust.json",
    "data/oritech/recipe/copper_nugget_from_smelting_small_copper_dust.json",
    "data/oritech/recipe/gold_nugget_from_smelting_small_gold_dust.json",
    "data/oritech/recipe/nickel_nugget_from_smelting_small_nickel_dust.json",
    "data/oritech/recipe/platinum_nugget_from_smelting_small_platinum_dust.json",
    # Crafting: the jar's own shapeless 9-small -> 1-dust files.
    "data/oritech/recipe/iron_dust.json",
    "data/oritech/recipe/copper_dust.json",
    "data/oritech/recipe/gold_dust.json",
    "data/oritech/recipe/nickel_dust.json",
    "data/oritech/recipe/platinum_dust.json",
    # Slice 43: the clump -> gem branch. The five item centrifuge files (their
    # input is the `c:clumps/*` tag declared above, their results the gem plus
    # a small dust the dust chain already carries - or fluxite), the five
    # 9-small -> 1-clump crafting files, and the four gem -> ingot smelting
    # files whose result this package has. Slice 46 adds the platinum gem's
    # smelting file (its result `oritech:platinum_ingot` is carried now), the
    # platinum dust's and the raw platinum's.
    "data/oritech/recipe/centrifuge/clump/iron.json",
    "data/oritech/recipe/centrifuge/clump/copper.json",
    "data/oritech/recipe/centrifuge/clump/gold.json",
    "data/oritech/recipe/centrifuge/clump/nickel.json",
    "data/oritech/recipe/centrifuge/clump/platinum.json",
    "data/oritech/recipe/iron_clump.json",
    "data/oritech/recipe/copper_clump.json",
    "data/oritech/recipe/gold_clump.json",
    "data/oritech/recipe/nickel_clump.json",
    "data/oritech/recipe/platinum_clump.json",
    # Slice 46: the three platinum smelting files (gem, dust, raw platinum).
    "data/oritech/recipe/platinum_ingot_from_smelting_platinum_gem.json",
    "data/oritech/recipe/platinum_ingot_from_smelting_platinum_dust.json",
    "data/oritech/recipe/platinum_ingot_from_smelting_raw_platinum.json",
    "data/oritech/recipe/iron_ingot_from_smelting_iron_gem.json",
    "data/oritech/recipe/copper_ingot_from_smelting_copper_gem.json",
    "data/oritech/recipe/gold_ingot_from_smelting_gold_gem.json",
    "data/oritech/recipe/nickel_ingot_from_smelting_nickel_gem.json",
    # Slice 45: the fluid table's clump branch. Each file names water with no
    # amount (the `FluidIngredient` bucket default, 1,000 mB), one
    # `c:clumps/<metal>` tag ingredient and two of that metal's gem, in 150
    # ticks (platinum 225). All five resolve: the tags and the gems are slice
    # 43's, the fluid is the engine's own.
    "data/oritech/recipe/centrifuge/fluid/clump/iron.json",
    "data/oritech/recipe/centrifuge/fluid/clump/copper.json",
    "data/oritech/recipe/centrifuge/fluid/clump/gold.json",
    "data/oritech/recipe/centrifuge/fluid/clump/nickel.json",
    "data/oritech/recipe/centrifuge/fluid/clump/platinum.json",
    # Slice 50: the sweep's remaining workable grinder files. Each ingredient is
    # a tag the jar itself ships (JAR_TAG_FILES below) whose values all exist at
    # 26.3: the ten dye files (flower/plant tag -> one vanilla dye, 120 ticks),
    # ore/nickel (the jar's c:ores/nickel names the port's two nickel ores ->
    # 2 raw nickel + 1 raw platinum, 40 ticks) and the three recycle files
    # (the jar's tool tags -> diamond / iron dust / netherite scrap, 120 ticks).
    # ore/platinum and raw/platinum stay refused: no `time` field.
    "data/oritech/recipe/grinder/ore/nickel.json",
    "data/oritech/recipe/grinder/dyes/black.json",
    "data/oritech/recipe/grinder/dyes/blue.json",
    "data/oritech/recipe/grinder/dyes/cyan.json",
    "data/oritech/recipe/grinder/dyes/light_gray.json",
    "data/oritech/recipe/grinder/dyes/magenta.json",
    "data/oritech/recipe/grinder/dyes/orange.json",
    "data/oritech/recipe/grinder/dyes/pink.json",
    "data/oritech/recipe/grinder/dyes/red.json",
    "data/oritech/recipe/grinder/dyes/white.json",
    "data/oritech/recipe/grinder/dyes/yellow.json",
    "data/oritech/recipe/grinder/recycle/diamond.json",
    "data/oritech/recipe/grinder/recycle/iron_dust.json",
    "data/oritech/recipe/grinder/recycle/netherite_scrap.json",
    # Slice 51: the alloy dusts. Adamant's ingredient is the carried item
    # (`oritech:adamant_ingot`); electrum and steel take their carried
    # `c:ingots` tags. Each result dust is declared above this slice.
    "data/oritech/recipe/grinder/adamant.json",
    "data/oritech/recipe/grinder/electrum.json",
    "data/oritech/recipe/grinder/steel.json",
]

# Slice 50: item tags carried from the jar's own files, values filtered to what
# exists here (a `minecraft:` id, or an id this package declares). The colour
# dye tags and the recyclable tool tags are all vanilla items; c:ores/nickel
# names the port's two nickel ore blocks. Carried as the jar writes them, never
# invented: a tag with no values here would silently match nothing.
JAR_TAG_FILES = [
    "data/c/tags/item/ores/nickel.json",
    *[
        f"data/c/tags/item/raw_materials/dyes/{colour}.json"
        for colour in (
            "black", "blue", "cyan", "light_gray", "magenta",
            "orange", "pink", "red", "white", "yellow",
        )
    ],
    "data/oritech/tags/item/recyclable/diamond.json",
    "data/oritech/tags/item/recyclable/iron_dust.json",
    "data/oritech/tags/item/recyclable/netherite_scrap.json",
]

# The seven machine cores are plain vanilla models in the jar (a `cube_all` of
# their own texture, one blockstate variant each), so their blockstate, block
# model, item model and texture travel byte for byte. `machine_core_hidden` is
# upstream's worldgen plating, not part of the multiblock; it is not carried.
CORE_ASSETS = [
    f"assets/oritech/{kind}/{path}"
    for core in range(1, 8)
    for kind, path in (
        ("blockstates", f"machine_core_{core}.json"),
        ("models/block", f"machine_core_{core}.json"),
        ("models/item", f"machine_core_{core}.json"),
        ("textures/block", f"machine_core_{core}.png"),
    )
]
CARRIED += CORE_ASSETS

# Slice 5: the six default addon blocks. Their blockstate is authored (the jar's
# has 24 `face`/`facing`/`addon_used` variants, states this port's declaration
# does not model), but the block model, the item model and the `_off` texture are
# the jar's own, and every model names `machine_particle_texture` as its
# particle texture.
ADDON_NAMES = {
    "machine_speed_addon": "Speed Addon",
    "machine_efficiency_addon": "Efficiency Addon",
    "machine_processing_addon": "Auxiliary Processing Chamber Addon",
    "machine_capacitor_addon": "Capacitor Addon",
    "machine_burst_addon": "Burst Addon",
    "machine_ultimate_addon": "Synergy Matrix Addon",
    # Slice 6: the Control Unit Addon (`block.oritech.machine_redstone_addon` is
    # "Control Unit Addon" in the jar's lang). Its settings are the neutral
    # default: it is a control, not a multiplier.
    "machine_redstone_addon": "Control Unit Addon",
    # Slice 9: the Fluid Addon, whose neutral settings switch the centrifuge to
    # its fluid recipe table.
    "machine_fluid_addon": "Fluid Addon",
    # Slice 20: the Hunter Addon (`block.oritech.machine_hunter_addon` is
    # "Hunter Addon" in the jar's lang), whose neutral settings switch the
    # laser arm to its living-target scan.
    "machine_hunter_addon": "Hunter Addon",
    # Slice 21: the laser arm's four special addons (jar lang names below).
    # Their crafting recipes stay uncarried: quarry/yield/silk take
    # `c:plates/plastic` and crop filter takes `oritech:processing_unit`,
    # both of the plastic chain this package does not carry (the hunter
    # deviation, slice 20 dev 8).
    "quarry_addon": "Quarry Addon",
    "machine_yield_addon": "Yield Addon",
    "machine_silk_touch_addon": "Silk Touch Addon",
    "crop_filter_addon": "Crop Filter Addon",
    # Slice 22: the Combi Addon (jar lang name). It has no crafting recipe in
    # the jar -- the Addon Splicer produces it -- and its only texture is
    # `machine_combi_addon_on.png`, which BOTH its block models name (the jar
    # ships no `_off` for it).
    "machine_combi_addon": "Heart of the Machine (Addon)",
    # Slice 23: the Machine Addon Extender (jar lang name). Its block model
    # is a `cube_all` of `machine_extender.png` (no suffix, unlike the other
    # addons' `_off`) -- the texture conditional in ADDON_ASSETS below.
    "machine_extender": "Machine Addon Extender",
}
ADDON_ASSETS = [
    f"assets/oritech/{kind}/{path}"
    for block in ADDON_NAMES
    for kind, path in (
        ("models/block", f"{block}.json"),
        ("models/item", f"{block}.json"),
        (
            "textures/block",
            f"{block}.png"
            if block == "machine_extender"
            else f"{block}_on.png"
            if block == "machine_combi_addon"
            else f"{block}_off.png",
        ),
    )
] + ["assets/oritech/textures/block/machine_particle_texture.png"]
CARRIED += ADDON_ASSETS

# Slice 57: the Combi Addon's block model samples the jar's animated
# `fluid_strange_pale_2` texture (16x480, 30 frames of 16x16, frametime 1).
# The c666da0 package validator checks every model texture reference against
# the packed files, so the texture and its animation sidecar travel too.
CARRIED += [
    "assets/oritech/textures/block/fluid/fluid_strange_pale_2.png",
    "assets/oritech/textures/block/fluid/fluid_strange_pale_2.png.mcmeta",
]

# --- slice 7: the material and component chain --------------------------------
#
# The seven item components and the three plating blocks. Item models and item
# textures are the jar's own; the plating blocks' model names their `particle`
# texture (the jar's blockstate also carries `athena:ctm` keys this pin has no
# loader for, so the blockstate is authored and only the particle texture is
# needed for a `cube_all`).
ITEMS = {
    # id: (lang name, vanilla template the declaration copies)
    "steel_ingot": ("Steel Ingot", "minecraft:iron_ingot"),
    "nickel_ingot": ("Nickel Ingot", "minecraft:iron_ingot"),
    "electrum_ingot": ("Electrum Ingot", "minecraft:iron_ingot"),
    "raw_silicon": ("Raw Silicon", "minecraft:iron_ingot"),
    "silicon": ("Silicon", "minecraft:iron_ingot"),
    "magnetic_coil": ("Magnetic Coil", "minecraft:iron_ingot"),
    "motor": ("Motor", "minecraft:iron_ingot"),
    # Slice 8: the assembler's own recipe takes one, so the item slice 7 left out
    # (nothing consumed it then) is carried and craftable now.
    "adamant_ingot": ("Adamant Ingot", "minecraft:iron_ingot"),
    # Slice 9: the centrifuge's input and output — the pulverizer's coal recipe
    # makes the dust, the centrifuge's carbon recipe makes the strands, and the
    # strands are the `c:carbon_fibre` its `core3` recipe takes.
    "coal_dust": ("Coal Dust", "minecraft:iron_ingot"),
    "carbon_fibre_strands": ("Carbon Fibre Strands", "minecraft:iron_ingot"),
    # Slice 11: the grinder's nickel byproduct; smelts into `nickel_ingot` in the
    # powered furnace (100 ticks, 3,200 FE) and is the chain's bridge from ore.
    "raw_nickel": ("Raw Nickel", "minecraft:iron_ingot"),
    # Slice 14: the platinum ore's loot drop (the jar's ore loot tables name
    # `oritech:raw_platinum`; its smelting/processing chain is not carried).
    "raw_platinum": ("Raw Platinum", "minecraft:iron_ingot"),
    # Slice 15: the uranium node's deep-drill result (`deepdrill/uranium.json`
    # -> `oritech:raw_uranium`; its smelting/processing chain is not carried,
    # as for raw platinum).
    "raw_uranium": ("Raw Uranium", "minecraft:iron_ingot"),
    # Slice 12: the Atomic Forge's one result. Its downstream
    # (advanced_computing_engine) is blocked on the plastic chain, so the wafer
    # is the end of this port's chain, not an invented intermediate.
    "silicon_wafer": ("Silicon Wafer", "minecraft:iron_ingot"),
    # Slice 17: the Target Designator (`item.oritech.target_designator`).
    # Upstream stacks to 1 (`ItemContent.TARGET_DESIGNATOR`); the declaration
    # carries the `max_stack_size: 1` patch in `authored()` below.
    "target_designator": ("Target Designator", "minecraft:iron_ingot"),
    # Slice 42: the ore-processing dust chain. Every dust the five-metal branch
    # makes or takes, its small form (the pulverizer's second result), and the
    # three nuggets the jar's own `c:nuggets/*` tags name (their small dusts
    # smelt into them; the iron and gold ones smelt into vanilla nuggets).
    "iron_dust": ("Iron Dust", "minecraft:iron_ingot"),
    "copper_dust": ("Copper Dust", "minecraft:iron_ingot"),
    "gold_dust": ("Gold Dust", "minecraft:iron_ingot"),
    "nickel_dust": ("Nickel Dust", "minecraft:iron_ingot"),
    "platinum_dust": ("Platinum Dust", "minecraft:iron_ingot"),
    "small_iron_dust": ("Small Iron Dust", "minecraft:iron_ingot"),
    "small_copper_dust": ("Small Copper Dust", "minecraft:iron_ingot"),
    "small_gold_dust": ("Small Gold Dust", "minecraft:iron_ingot"),
    "small_nickel_dust": ("Small Nickel Dust", "minecraft:iron_ingot"),
    "small_platinum_dust": ("Small Platinum Dust", "minecraft:iron_ingot"),
    "copper_nugget": ("Copper Nugget", "minecraft:iron_ingot"),
    "nickel_nugget": ("Nickel Nugget", "minecraft:iron_ingot"),
    "platinum_nugget": ("Platinum Nugget", "minecraft:iron_ingot"),
    # Slice 43: the clump -> gem branch. Each clump is a centrifuge input
    # (through its `c:clumps/*` tag), each small clump is the 9-to-1 clump
    # crafting ingredient, each gem is the centrifuge's result, and fluxite is
    # the platinum clump's second result.
    "iron_clump": ("Iron Clump", "minecraft:iron_ingot"),
    "copper_clump": ("Copper Clump", "minecraft:iron_ingot"),
    "gold_clump": ("Gold Clump", "minecraft:iron_ingot"),
    "nickel_clump": ("Nickel Clump", "minecraft:iron_ingot"),
    "platinum_clump": ("Platinum Clump", "minecraft:iron_ingot"),
    "small_iron_clump": ("Small Iron Clump", "minecraft:iron_ingot"),
    "small_copper_clump": ("Small Copper Clump", "minecraft:iron_ingot"),
    "small_gold_clump": ("Small Gold Clump", "minecraft:iron_ingot"),
    "small_nickel_clump": ("Small Nickel Clump", "minecraft:iron_ingot"),
    "small_platinum_clump": ("Small Platinum Clump", "minecraft:iron_ingot"),
    "iron_gem": ("Iron Gem", "minecraft:iron_ingot"),
    "copper_gem": ("Copper Gem", "minecraft:iron_ingot"),
    "gold_gem": ("Gold Gem", "minecraft:iron_ingot"),
    "nickel_gem": ("Nickel Gem", "minecraft:iron_ingot"),
    "platinum_gem": ("Platinum Gem", "minecraft:iron_ingot"),
    "fluxite": ("Fluxite", "minecraft:iron_ingot"),
    # Slice 46: the platinum ingot - the missing result of the gem's, the dust's
    # and the raw platinum's smelting files and of the foundry's platinum gem
    # alloy.
    "platinum_ingot": ("Platinum Ingot", "minecraft:iron_ingot"),
    # Slice 51: the alloy dusts - the results of `grinder/{adamant,electrum,
    # steel}.json`. The jar ships each dust's item model and texture; their
    # ingredient ingots (the adamant item, the electrum and steel `c:ingots`
    # tags) are already carried.
    "adamant_dust": ("Adamant Dust", "minecraft:iron_ingot"),
    "electrum_dust": ("Electrum Dust", "minecraft:iron_ingot"),
    "steel_dust": ("Steel Dust", "minecraft:iron_ingot"),
    # Slice 56: the chest-slot energy item the hunter arm charges
    # (`transferPowerBehavior`). `ToolsContent.EXO_CHESTPLATE` is a
    # `BackstorageExoArmorItem` with `OritechStartupConfig.exoChestplate`'s
    # 5,000,000 FE capacity and 10,000 in/out; the iron chestplate template
    # gives the equippable and armour components (the jar's exo renderer is
    # not ported, so the worn look is the template's). Slice 59 adds the
    # `minecraft:unbreakable` component patch its declaration carries.
    "exo_chestplate": ("Exo Chestplate", "minecraft:iron_chestplate"),
}
PLATING = {
    # The jar's lang names them "… Reinforced Plating"; upstream copies
    # `Blocks.IRON_BLOCK` for them, the same copy the machines use.
    "machine_plating_block": "Copper Reinforced Plating",
    "iron_plating_block": "Iron Reinforced Plating",
    "nickel_plating_block": "Nickel Reinforced Plating",
}
ITEM_ASSETS = [
    f"assets/oritech/{kind}/{path}"
    for item in ITEMS
    for kind, path in (
        ("models/item", f"{item}.json"),
        ("textures/item", f"{item}.png"),
    )
]
PLATING_ASSETS = [
    f"assets/oritech/{kind}/{path}"
    for block in PLATING
    for kind, path in (
        ("models/block", f"{block}.json"),
        ("models/item", f"{block}.json"),
        ("textures/block", f"{block}/particle.png"),
    )
]
CARRIED += ITEM_ASSETS + PLATING_ASSETS

# Slice 14: the four ore blocks. Their blockstate, block model, item model and
# texture are the jar's own (`cube_all` of their own texture), carried byte for
# byte; the declaration (the vanilla stone/deepslate/end-stone copy each
# replaces), the 26.3 ore loot table and the worldgen files are authored from
# the jar's facts in `authored()`. No creative-tab membership is carried: the
# jar's tabs are machines/components/decorative/equipment and no ore block's
# tab is read from the artefact, so membership is not invented (the ores are
# worldgen's to give, like vanilla's).
ORES = {
    # id: (lang name, vanilla template copied, loot raw item)
    "nickel_ore": ("Nickel Ore", "minecraft:stone", "oritech:raw_nickel"),
    "deepslate_nickel_ore": (
        "Deepslate Nickel Ore", "minecraft:deepslate", "oritech:raw_nickel"),
    "deepslate_platinum_ore": (
        "Deepslate Platinum Ore", "minecraft:deepslate", "oritech:raw_platinum"),
    "endstone_platinum_ore": (
        "Endstone Platinum Ore", "minecraft:end_stone", "oritech:raw_platinum"),
}
ORE_ASSETS = [
    f"assets/oritech/{kind}/{path}"
    for ore in ORES
    for kind, path in (
        ("blockstates", f"{ore}.json"),
        ("models/block", f"{ore}.json"),
        ("models/item", f"{ore}.json"),
        ("textures/block", f"{ore}.png"),
    )
]
CARRIED += ORE_ASSETS
# Slice 14: the three ore biome modifiers are the jar's own files, byte for
# byte — `neoforge:add_features` is the folder/format the pin's content
# loader applies to vanilla biomes (`mod_content_biomes.rs` FOLDERS). The
# resource-node/oil-spring/uranium modifiers stay behind with their custom
# feature types (`blocked(custom-feature-type-not-registered)`).
CARRIED += [
    "data/oritech/neoforge/biome_modifier/ore_nickel.json",
    "data/oritech/neoforge/biome_modifier/ore_platinum.json",
    "data/oritech/neoforge/biome_modifier/ore_platinum_end.json",
]

# Slice 15: the eleven resource-node blocks the deep drill targets. Their
# blockstate, block model, item model and texture are the jar's own
# (`cube_all` of their own texture), carried byte for byte; the declaration
# copies `minecraft:bedrock` (upstream's `Properties.ofFullCopy(Blocks.BEDROCK)`,
# `BlockContent.java:328-358`). The jar ships no loot table for any of them —
# vanilla bedrock drops nothing by absence, and so do these: no loot file is
# authored. No creative-tab membership is carried (the ores' precedent: no
# node's tab is read from the artefact), and they join neither the pickaxe nor
# the stone-tool tag (bedrock's own exclusion).
NODES = {
    # id: lang name (the jar's `block.oritech.resource_node_*` values)
    "resource_node_coal": "Coal Resource Node",
    "resource_node_copper": "Copper Resource Node",
    "resource_node_diamond": "Diamond Resource Node",
    "resource_node_emerald": "Emerald Resource Node",
    "resource_node_gold": "Gold Resource Node",
    "resource_node_iron": "Iron Resource Node",
    "resource_node_lapis": "Lapis Lazuli Resource Node",
    "resource_node_nickel": "Nickel Resource Node",
    "resource_node_platinum": "Platinum Resource Node",
    "resource_node_redstone": "Redstone Resource Node",
    "resource_node_uranium": "Uranium Resource Node",
}
NODE_ASSETS = [
    f"assets/oritech/{kind}/{path}"
    for node in NODES
    for kind, path in (
        ("blockstates", f"{node}.json"),
        ("models/block", f"{node}.json"),
        ("models/item", f"{node}.json"),
        ("textures/block", f"{node}.png"),
    )
]
CARRIED += NODE_ASSETS
# The jar tag file's own order (`data/oritech/tags/block/resource_nodes.json`),
# which is also the runtime's `RESOURCE_NODES` order.
RESOURCE_NODE_TAG_ORDER = [
    "resource_node_copper",
    "resource_node_iron",
    "resource_node_nickel",
    "resource_node_gold",
    "resource_node_redstone",
    "resource_node_lapis",
    "resource_node_emerald",
    "resource_node_diamond",
    "resource_node_coal",
    "resource_node_uranium",
    "resource_node_platinum",
]

# Slice 7's recipes: the jar's own files, rewritten into 26.3's bare ingredient
# form. Nothing else about them changes (results, counts, patterns, times).
#
# The rule for taking one: its result and every ingredient must resolve — a
# `minecraft:` id the engine has, an item this package declares above, or a tag
# this package ships with resolvable values. The report's table lists what was
# left and why; `CONTENT.md` repeats it.
CHAIN_RECIPES = [
    # The alloys, from vanilla metal + coal/redstone/quartz/sand.
    "data/oritech/recipe/crafting/alloy/steel.json",
    "data/oritech/recipe/crafting/alloy/electrum.json",
    "data/oritech/recipe/crafting/alloy/rawsilicon.json",
    # The two components: the coil from nickel + steel, the motor from both.
    "data/oritech/recipe/crafting/magnet.json",
    "data/oritech/recipe/motor/motorcraft.json",
    # The three plating blocks the `oritech:plating` tag holds.
    "data/oritech/recipe/crafting/plating.json",
    "data/oritech/recipe/crafting/iron.json",
    "data/oritech/recipe/crafting/nickel.json",
    # The five machines this port ships, and the three machine cores whose
    # ingredients resolve (`core3`'s carbon fibre belongs to the centrifuge, so
    # its `core3alt` — nickel + redstone — is the one carried).
    "data/oritech/recipe/crafting/basicgen.json",
    "data/oritech/recipe/crafting/pulverizer.json",
    "data/oritech/recipe/crafting/electricfurnace.json",
    "data/oritech/recipe/crafting/cooler.json",
    "data/oritech/recipe/crafting/lavagen.json",
    "data/oritech/recipe/crafting/core1.json",
    "data/oritech/recipe/crafting/core2.json",
    "data/oritech/recipe/crafting/core3alt.json",
    # The seventh addon, whose four ingredients all resolve here (the other six
    # want plastic plates, energite or flux gates this package does not carry).
    "data/oritech/recipe/crafting/addon/redstone.json",
    # Raw silicon smelts into silicon in any furnace (60 ticks; the powered
    # furnace's 0.5 speed makes it 30).
    "data/oritech/recipe/silicon_from_smelting_raw_silicon.json",
]

# Slice 8's recipes: the five `oritech:assembler` files whose ingredients *and*
# result resolve here (see `notes.md` for the other 52), the assembler block's
# own craft (the jar's alt, which takes any `#oritech:plating`), and the adamant
# ingot that craft needs. Every one is the jar's file with the bare-ingredient
# rewrite only.
ASSEMBLER_RECIPES = [
    # The two component recipes this slice is about: two motors from a nickel, a
    # steel and two coils; six coils from steel, two nickel and copper.
    "data/oritech/recipe/assembler/motor.json",
    "data/oritech/recipe/assembler/magnet.json",
    # Three vanilla-only assemblies, free once the machine exists.
    "data/oritech/recipe/assembler/blazerod.json",
    "data/oritech/recipe/assembler/fireball.json",
    "data/oritech/recipe/assembler/shroomlight.json",
    # The machine itself, and its one non-plating-only ingredient.
    "data/oritech/recipe/crafting/assembleralt.json",
    "data/oritech/recipe/crafting/alloy/adamant.json",
]
REWRITTEN_RECIPES += ASSEMBLER_RECIPES
REWRITTEN_RECIPES += CHAIN_RECIPES

# Slice 7's tags. The jar's own `c:ingots/*` files list items this package does
# not declare (its steel tag repeats `steel_ingot` twice and names
# `biosteel_ingot`), so they are authored from the declarations above instead of
# copied. The vanilla-only tags are the conventional (`c:`) names NeoForge
# generates for vanilla items; 26.3 ships no `c:` namespace, so a recipe naming
# one resolves to nothing without these files.
CONVENTION_TAGS = {
    "c:ingots/steel": ["oritech:steel_ingot"],
    "c:ingots/nickel": ["oritech:nickel_ingot"],
    "c:ingots/electrum": ["oritech:electrum_ingot"],
    "c:ingots/iron": ["minecraft:iron_ingot"],
    "c:ingots/copper": ["minecraft:copper_ingot"],
    "c:ingots/gold": ["minecraft:gold_ingot"],
    "c:dusts/redstone": ["minecraft:redstone"],
    "c:dusts/quartz": ["minecraft:quartz"],
    "c:gems/diamond": ["minecraft:diamond"],
    "c:gems/lapis": ["minecraft:lapis_lazuli"],
    "c:silicon": ["oritech:silicon"],
    "c:storage_blocks/copper": ["minecraft:copper_block"],
    "c:player_workstations/furnaces": [
        "minecraft:furnace",
        "minecraft:blast_furnace",
        "minecraft:smoker",
    ],
    # The jar groups the plating blocks so the lava generator takes any of them;
    # its fourth member (carbon plating) needs the centrifuge's carbon fibre and
    # is not carried.
    "oritech:plating": [
        "oritech:machine_plating_block",
        "oritech:iron_plating_block",
        "oritech:nickel_plating_block",
    ],
    # Slice 9: the coal dust the pulverizer makes and the centrifuge takes, and
    # the carbon fibre strands its `core3` recipe takes.
    "c:dusts/coal": ["oritech:coal_dust"],
    "c:carbon_fibre": ["oritech:carbon_fibre_strands"],
    # Slice 42: the conventional names the dust chain's recipes take. 26.3 ships
    # no `c:` namespace, so these restore the NeoForge convention over vanilla
    # items (iron/copper/gold raw materials and nuggets) and name the port's own
    # (raw nickel/platinum, the three nuggets the jar's tags hold).
    "c:raw_materials/iron": ["minecraft:raw_iron"],
    "c:raw_materials/copper": ["minecraft:raw_copper"],
    "c:raw_materials/gold": ["minecraft:raw_gold"],
    "c:raw_materials/nickel": ["oritech:raw_nickel"],
    "c:raw_materials/platinum": ["oritech:raw_platinum"],
    "c:nuggets/iron": ["minecraft:iron_nugget"],
    "c:nuggets/copper": ["oritech:copper_nugget"],
    "c:nuggets/gold": ["minecraft:gold_nugget"],
    "c:nuggets/nickel": ["oritech:nickel_nugget"],
    "c:nuggets/platinum": ["oritech:platinum_nugget"],
    # Slice 43: the clump tags the five item centrifuge files take. The jar's
    # own files also list `create:crushed_raw_*` entries with
    # `required: false`; create is not in this package, so each tag carries the
    # one Oritech member (the same rule as the biomatter tag).
    "c:clumps/iron": ["oritech:iron_clump"],
    "c:clumps/copper": ["oritech:copper_clump"],
    "c:clumps/gold": ["oritech:gold_clump"],
    "c:clumps/nickel": ["oritech:nickel_clump"],
    "c:clumps/platinum": ["oritech:platinum_clump"],
    # Slice 46: the ingot's conventional name, which the pulverizer's fifth
    # dust file names. The jar's own tag file lists `oritech:platinum_ingot`
    # twice; authored once from the declaration, like steel's.
    "c:ingots/platinum": ["oritech:platinum_ingot"],
}

# Slice 41: the jar's `oritech:biomatter` tag values that resolve here, in the
# jar's own order - every `minecraft:` tag reference and item it lists (all
# present in 26.3; checked against the prepared resources' item registry).
# Left out: the `c:` and other-mod tags (no `c:` namespace exists at 26.3 and
# the mods are not in the package) and the uncarried Oritech items
# (`wither_crop_block`, `banana`). The tag feeds the bio generator's `rawbio`
# recipe: an oak sapling enters through `#minecraft:saplings`, wheat seeds
# through `#minecraft:villager_plantable_seeds`.
BIOMATTER = [
    "#minecraft:villager_plantable_seeds",
    "#minecraft:saplings",
    "minecraft:wheat",
    "minecraft:dried_kelp",
    "minecraft:short_grass",
    "minecraft:kelp",
    "minecraft:seagrass",
    "minecraft:moss_carpet",
    "minecraft:small_dripleaf",
    "minecraft:hanging_roots",
    "minecraft:mangrove_roots",
    "minecraft:pitcher_pod",
    "minecraft:tall_grass",
    "minecraft:vine",
    "minecraft:nether_sprouts",
    "minecraft:weeping_vines",
    "minecraft:twisting_vines",
    "minecraft:glow_lichen",
    "minecraft:sea_pickle",
    "minecraft:lily_pad",
    "minecraft:brown_mushroom",
    "minecraft:red_mushroom",
    "minecraft:mushroom_stem",
    "minecraft:crimson_fungus",
    "minecraft:warped_fungus",
    "minecraft:nether_wart",
    "minecraft:crimson_roots",
    "minecraft:warped_roots",
    "minecraft:shroomlight",
    "minecraft:fern",
    "minecraft:large_fern",
    "minecraft:moss_block",
    "minecraft:big_dripleaf",
    "minecraft:brown_mushroom_block",
    "minecraft:red_mushroom_block",
    "minecraft:nether_wart_block",
    "minecraft:warped_wart_block",
]


# --- authored files ----------------------------------------------------------

BLOCKS = {
    "basic_generator_block": {
        "name": "Basic Generator",
        "texture": "oritech:block/models/basic_generator_block",
    },
    "pulverizer_block": {
        "name": "Pulverizer",
        "texture": "oritech:block/models/pulverizer_block",
    },
    # Slice 2: the multiblock machine and the cores it assembles from. The
    # furnace's jar blockstate is the same GeckoLib placeholder as the others, so
    # its model is authored; the cores' assets are carried (`carry_assets`).
    "powered_furnace_block": {
        "name": "Powered Furnace",
        "texture": "oritech:block/models/powered_furnace_block",
    },
    # Slice 3: the Industrial Chiller (upstream's `tooltip.oritech.cooler_block`
    # sits beside the block's name in the jar's lang).
    "cooler_block": {
        "name": "Industrial Chiller",
        "texture": "oritech:block/models/cooler_block",
    },
    # Slice 4: the Lava Generator (`block.oritech.lava_generator_block` is
    # "Lava Generator" in the jar's lang).
    "lava_generator_block": {
        "name": "Lava Generator",
        "texture": "oritech:block/models/lava_generator_block",
    },
    # Slice 8: the Assembler (`block.oritech.assembler_block` is "Assembler" in
    # the jar's lang). Its jar blockstate names the `machine_speed_addon` model
    # and its item model is `builtin/entity`, so both are authored here.
    "assembler_block": {
        "name": "Assembler",
        "texture": "oritech:block/models/assembler_block",
    },
    # Slice 9: the Centrifuge, the same GeckoLib placeholder blockstate again.
    "centrifuge_block": {
        "name": "Centrifuge",
        "texture": "oritech:block/models/centrifuge_block",
    },
    # Slice 10: the Foundry (`block.oritech.foundry_block` is "Foundry" in the
    # jar's lang), the same GeckoLib placeholder blockstate a third time.
    "foundry_block": {
        "name": "Foundry",
        "texture": "oritech:block/models/foundry_block",
    },
    # Slice 11: the Fragment Forge (`block.oritech.fragment_forge_block` is
    # "Fragment Forge" in the jar's lang). Its jar blockstate is the same GeckoLib
    # placeholder as the other machines, so the cube model and item model are
    # authored here; the base texture is carried.
    "fragment_forge_block": {
        "name": "Fragment Forge",
        "texture": "oritech:block/models/fragment_forge_block",
    },
    # Slice 12: the Atomic Forge (`block.oritech.atomic_forge_block` is
    # "Atomic Forge" in the jar's lang). Its jar blockstate is the same GeckoLib
    # placeholder, so the cube model and item model are authored here; the base
    # texture is carried. Eight cores assemble it, and its buffer must be full.
    "atomic_forge_block": {
        "name": "Atomic Forge",
        "texture": "oritech:block/models/atomic_forge_block",
    },
    # Slice 13: the Refinery (jar lang `block.oritech.refinery_block`) and its
    # chamber module (`block.oritech.refinery_module_block`): the same
    # GeckoLib placeholder blockstate, so the cube model and item model are
    # authored here; the base textures are carried.
    "refinery_block": {
        "name": "Refinery",
        "texture": "oritech:block/models/refinery_block",
    },
    "refinery_module_block": {
        "name": "Refinery Chamber Module",
        "texture": "oritech:block/models/refinery_module_block",
    },
    # Slice 15: the Deep Drill. Its jar lang name is "Bedrock Extractor"
    # (`block.oritech.deep_drill_block`); its jar blockstate is the same
    # GeckoLib placeholder as the other machines, so the cube model and item
    # model are authored here; the base texture is carried. Twenty-six cores
    # assemble it.
    "deep_drill_block": {
        "name": "Bedrock Extractor",
        "texture": "oritech:block/models/deep_drill_block",
    },
    # Slice 16: the Enderic Laser arm. Its jar lang name is "Enderic Laser"
    # (`block.oritech.laser_arm_block`); same GeckoLib placeholder blockstate,
    # so the cube model and item model are authored here. One core assembles
    # it, and it feeds the Deep Drill past the drill's 0 insert limit.
    "laser_arm_block": {
        "name": "Enderic Laser",
        "texture": "oritech:block/models/laser_arm_block",
    },
    # Slice 23: the Addon Splicer (jar lang `block.oritech.shrinker_block`).
    # Its jar blockstate is the same GeckoLib placeholder, so the cube model
    # and item model are authored here; the base texture is carried. Its own
    # crafting recipe (strange-matter bucket, dubios container, superconductor)
    # names items this package does not declare, so it is not carried.
    "shrinker_block": {
        "name": "Addon Splicer",
        "texture": "oritech:block/models/shrinker_block",
    },
    # Slice 41: the Bio Generator (`block.oritech.bio_generator_block` is
    # "Bio Generator" in the jar's lang). Same GeckoLib placeholder blockstate
    # as the other machines; one core assembles it above the controller. Its
    # own crafting recipe takes a flux gate and biosteel ingot this package
    # does not carry.
    "bio_generator_block": {
        "name": "Bio Generator",
        "texture": "oritech:block/models/bio_generator_block",
    },
}
CORE_NAMES = [
    "Primitive Machine Core",
    "Basic Machine Core",
    "Improved Machine Core",
    "Advanced Machine Core",
    "Elite Machine Core",
    "Ultra Machine Core",
    "Ultimate Machine Core",
]
for tier, name in enumerate(CORE_NAMES, start=1):
    BLOCKS[f"machine_core_{tier}"] = {"name": name, "carry_assets": True}
# Slice 7: the three plating blocks carry their model and their `particle`
# texture; their blockstate is authored (the jar's also carries `athena:ctm`
# keys this pin has no loader for), and their declaration copies the same iron
# block upstream copies.
for block, name in PLATING.items():
    BLOCKS[block] = {"name": name, "carry_model": True, "solid": True}
# Slice 5: the addon blocks carry their models and textures; only the blockstate
# is authored, because the jar's has states this port does not declare.
for block, name in ADDON_NAMES.items():
    BLOCKS[block] = {"name": name, "carry_model": True}

def authored() -> dict[str, str]:
    """The files written from the jar's facts, keyed by their path in the package."""
    files: dict[str, str] = {}

    def put(path: str, value) -> None:
        text = value if isinstance(value, str) else json.dumps(value, indent=2, sort_keys=True) + "\n"
        files[path] = text

    lang = {
        f"block.{NS}.{block}": data["name"] for block, data in BLOCKS.items()
    }
    lang |= {f"item.{NS}.{item}": name for item, (name, _) in ITEMS.items()}
    lang |= {f"block.{NS}.{ore}": name for ore, (name, _, _) in ORES.items()}
    lang |= {f"block.{NS}.{node}": name for node, name in NODES.items()}
    # Upstream's `ItemGroups.MACHINE_GROUP` title key.
    lang["itemgroup.oritech.machines"] = "Oritech Machines"
    # Slice 7: `ItemGroups.COMPONENT_GROUP`.
    lang["itemgroup.oritech.components"] = "Oritech Components"
    # Slice 56: `ItemGroups.EQUIPMENT_GROUP`, the tab the exo chestplate's own
    # equipment family lives in upstream.
    lang["itemgroup.oritech.equipment"] = "Oritech Equipment"
    put(f"assets/{NS}/lang/en_us.json", lang)

    for block, data in BLOCKS.items():
        # The blockstate is authored unless the jar's own is usable as it stands
        # (the cores: one variant, vanilla states only).
        if not data.get("carry_assets"):
            put(
                f"assets/{NS}/blockstates/{block}.json",
                {"variants": {"": {"model": f"{NS}:block/{block}"}}},
            )
        # The block model and item model are carried for the cores and the six
        # addons; the machines' GeckoLib placeholder is replaced by a full cube.
        if not data.get("carry_assets") and not data.get("carry_model"):
            put(
                f"assets/{NS}/models/block/{block}.json",
                {
                    "parent": "minecraft:block/cube_all",
                    "textures": {"all": data["texture"]},
                },
            )
            put(f"assets/{NS}/models/item/{block}.json", {"parent": f"{NS}:block/{block}"})
        # 26.3's item definition names the item model, carried or authored.
        put(
            f"assets/{NS}/items/{block}.json",
            {"model": {"type": "minecraft:model", "model": f"{NS}:item/{block}"}},
        )
        # `BlockContent`: `Properties.ofFullCopy(Blocks.IRON_BLOCK).noOcclusion()`
        # for the machines and the cores alike; the plating blocks are full
        # opaque cubes, so only they keep the copy's occlusion.
        declaration = {"template": "minecraft:iron_block", "item": True}
        if not data.get("solid"):
            declaration["properties"] = {"occludes": False}
        put(f"data/{NS}/horizon/block/{block}.json", declaration)
        # 26.3's singular typed condition: the 1.21.1 plural array evaluates
        # false here and the block would drop nothing.
        put(
            f"data/{NS}/loot_table/blocks/{block}.json",
            {
                "type": "minecraft:block",
                "pools": [
                    {
                        "bonus_rolls": 0.0,
                        "condition": {"type": "minecraft:survives_explosion"},
                        "entries": [
                            {"type": "minecraft:item", "name": f"{NS}:{block}"}
                        ],
                        "rolls": 1.0,
                    }
                ],
                "random_sequence": f"{NS}:blocks/{block}",
            },
        )

    # Slice 14: the ore blocks. Their assets are carried (above); authored here
    # are the 26.3 item definition, the block declaration copying the vanilla
    # block each ore replaces, and the loot table in 26.3's vanilla ore form
    # (the jar's `alternatives` of silk-touch-self / fortune-ore-drops-raw,
    # with the singular `condition` string and `modifier` list 26.3 takes —
    # the jar's `conditions` array and `functions` keys evaluate false/drop
    # the entry here, as for the machines' self-drops).
    for ore, (_, template, raw) in ORES.items():
        put(
            f"assets/{NS}/items/{ore}.json",
            {"model": {"type": "minecraft:model", "model": f"{NS}:item/{ore}"}},
        )
        put(f"data/{NS}/horizon/block/{ore}.json", {"template": template, "item": True})
        put(
            f"data/{NS}/loot_table/blocks/{ore}.json",
            {
                "type": "minecraft:block",
                "pools": [
                    {
                        "entries": [
                            {
                                "type": "minecraft:alternatives",
                                "children": [
                                    {
                                        "type": "minecraft:item",
                                        "condition": "minecraft:tool/can_silk_touch",
                                        "name": f"{NS}:{ore}",
                                    },
                                    {
                                        "type": "minecraft:item",
                                        "modifier": [
                                            {
                                                "type": "minecraft:apply_bonus",
                                                "enchantment": "minecraft:fortune",
                                                "formula": "minecraft:ore_drops",
                                            },
                                            {"type": "minecraft:explosion_decay"},
                                        ],
                                        "name": raw,
                                    },
                                ],
                            }
                        ],
                        "rolls": 1,
                    }
                ],
                "random_sequence": f"{NS}:blocks/{ore}",
            },
        )

    # Slice 15: the resource-node blocks. Their assets are carried (above);
    # authored here are the 26.3 item definition and the block declaration
    # copying `minecraft:bedrock` (upstream's copy). No loot file: the jar has
    # none for any node, and vanilla bedrock drops nothing by absence. The
    # `oritech:resource_nodes` tag is the jar's tag file values in 26.3 shape —
    # the set `DeepDrillEntity.loadOreBlocks` tests (the port's runtime keeps
    # the same list, `RESOURCE_NODES`).
    for node in NODES:
        put(
            f"assets/{NS}/items/{node}.json",
            {"model": {"type": "minecraft:model", "model": f"{NS}:item/{node}"}},
        )
        put(
            f"data/{NS}/horizon/block/{node}.json",
            {"template": "minecraft:bedrock", "item": True},
        )
    put(
        f"data/{NS}/tags/block/resource_nodes.json",
        {"values": [f"{NS}:{node}" for node in RESOURCE_NODE_TAG_ORDER]},
    )
    # Slice 20: the jar's `oritech:laser_accelerated` names `#c:budding_blocks`;
    # the behaviour it registers is for `minecraft:budding_amethyst`
    # (`LaserArmBlockBehavior.java:127`), which is what `laser_accelerated`
    # checks here. The tag is carried with that one member.
    put(
        f"data/{NS}/tags/block/laser_accelerated.json",
        {"values": ["minecraft:budding_amethyst"]},
    )

    # Slice 14: the ore worldgen, upgraded from the jar's 1.21.1 files to the
    # shapes pin 11cd443 decodes. The folder is 26.3's `worldgen/feature`
    # (the old `worldgen/configured_feature` folder is not loaded — pin test
    # `configured_features_load_from_the_26_3_path`); the `config` wrapper is
    # gone (top-level `discard_chance_on_air_exposure`/`size`/`targets`, as in
    # the prepared bundle's `minecraft:ore_iron`); and a target's `state` is
    # the plain block id string. Sizes, discard chances, targets and every
    # placement value are the jar's.
    put(
        f"data/{NS}/worldgen/feature/ore_nickel.json",
        {
            "type": "minecraft:ore",
            "discard_chance_on_air_exposure": 0.0,
            "size": 16,
            "targets": [
                {
                    "state": "oritech:nickel_ore",
                    "target": {
                        "predicate_type": "minecraft:tag_match",
                        "tag": "minecraft:stone_ore_replaceables",
                    },
                },
                {
                    "state": "oritech:deepslate_nickel_ore",
                    "target": {
                        "predicate_type": "minecraft:tag_match",
                        "tag": "minecraft:deepslate_ore_replaceables",
                    },
                },
            ],
        },
    )
    put(
        f"data/{NS}/worldgen/feature/ore_platinum.json",
        {
            "type": "minecraft:ore",
            "discard_chance_on_air_exposure": 0.3,
            "size": 5,
            "targets": [
                {
                    "state": "oritech:deepslate_platinum_ore",
                    "target": {
                        "predicate_type": "minecraft:tag_match",
                        "tag": "minecraft:deepslate_ore_replaceables",
                    },
                },
                {
                    "state": "oritech:endstone_platinum_ore",
                    "target": {
                        "predicate_type": "minecraft:block_match",
                        "block": "minecraft:end_stone",
                    },
                },
            ],
        },
    )
    put(
        f"data/{NS}/worldgen/placed_feature/ore_nickel.json",
        {
            "feature": "oritech:ore_nickel",
            "placement": [
                {"type": "minecraft:count", "count": 4},
                {"type": "minecraft:in_square"},
                {
                    "type": "minecraft:height_range",
                    "height": {
                        "type": "minecraft:trapezoid",
                        "max_inclusive": {"absolute": 40},
                        "min_inclusive": {"absolute": -65},
                    },
                },
                {"type": "minecraft:biome"},
            ],
        },
    )
    put(
        f"data/{NS}/worldgen/placed_feature/ore_platinum.json",
        {
            "feature": "oritech:ore_platinum",
            "placement": [
                {"type": "minecraft:count", "count": 5},
                {"type": "minecraft:in_square"},
                {
                    "type": "minecraft:height_range",
                    "height": {
                        "type": "minecraft:trapezoid",
                        "max_inclusive": {"absolute": -20},
                        "min_inclusive": {"absolute": -60},
                    },
                },
                {"type": "minecraft:biome"},
            ],
        },
    )
    put(
        f"data/{NS}/worldgen/placed_feature/ore_platinum_end.json",
        {
            "feature": "oritech:ore_platinum",
            "placement": [
                {"type": "minecraft:count", "count": 40},
                {"type": "minecraft:in_square"},
                {
                    "type": "minecraft:height_range",
                    "height": {
                        "type": "minecraft:uniform",
                        "max_inclusive": {"below_top": 10},
                        "min_inclusive": {"above_bottom": 10},
                    },
                },
                {"type": "minecraft:biome"},
            ],
        },
    )

    # Upstream's four creative tabs; this slice carries the machines tab only.
    put(
        f"data/{NS}/horizon/creative_tab/machines.json",
        {
            "icon": f"{NS}:basic_generator_block",
            "items": [f"{NS}:{block}" for block in BLOCKS],
            "title": "itemgroup.oritech.machines",
        },
    )
    # Slice 7: the components tab (`ItemGroups.COMPONENT_GROUP`). Slice 56
    # keeps the exo chestplate out of it: it is equipment, in the tab below.
    put(
        f"data/{NS}/horizon/creative_tab/components.json",
        {
            "icon": f"{NS}:motor",
            "items": [f"{NS}:{item}" for item in ITEMS if item != "exo_chestplate"],
            "title": "itemgroup.oritech.components",
        },
    )
    # Slice 56: the equipment tab (`ItemGroups.EQUIPMENT_GROUP`), carrying the
    # one equipment item this package declares (the rest of the exo suit and
    # the jetpacks are not carried).
    put(
        f"data/{NS}/horizon/creative_tab/equipment.json",
        {
            "icon": f"{NS}:exo_chestplate",
            "items": [f"{NS}:exo_chestplate"],
            "title": "itemgroup.oritech.equipment",
        },
    )
    # Slice 7: the items themselves — 26.3's item definition plus the
    # declaration that registers them (the vanilla template each copies).
    for item, (_, template) in ITEMS.items():
        put(
            f"assets/{NS}/items/{item}.json",
            {"model": {"type": "minecraft:model", "model": f"{NS}:item/{item}"}},
        )
        declaration = {"template": template}
        if item == "target_designator":
            # `ItemContent.TARGET_DESIGNATOR` stacks to 1. An item
            # declaration changes the stack limit with its own key; the
            # loader refuses it inside a components patch.
            declaration["max_stack_size"] = 1
        if item == "exo_chestplate":
            # Slice 59: upstream `ToolsContent.UNBREAKING_SETTINGS` gives the
            # exo items `DataComponents.UNBREAKABLE` (`StacksTo(1)`,
            # `durability(0)`, `Unbreakable(true)`), and the chestplate is
            # built with `ELECTRIC_SETTINGS`, those same properties. The pin's
            # component is a unit object normalized to `{}`; the armour wear
            # path projects it from the item's default components, so a worn
            # exo chestplate keeps its damage under a hit.
            declaration["components"] = {"minecraft:unbreakable": {}}
        put(f"data/{NS}/horizon/item/{item}.json", declaration)
    # Slice 7: the tags the carried recipes name. `minecraft:` tags are the
    # engine's own; `c:` has no namespace at 26.3, so every conventional name a
    # carried recipe uses is declared here.
    for tag, values in CONVENTION_TAGS.items():
        namespace, name = tag.split(":", 1)
        put(f"data/{namespace}/tags/item/{name}.json", {"values": values})
    # Slice 41: the bio generator's fuel tag (see BIOMATTER above).
    put(f"data/{NS}/tags/item/biomatter.json", {"values": BIOMATTER})
    # `BlockContent`'s iron-block copy: a pickaxe and a stone tier, as the
    # template requires; a mod block is not in vanilla's tags by itself.
    for tag in ("mineable/pickaxe", "needs_stone_tool"):
        put(
            f"data/minecraft/tags/block/{tag}.json",
            {"values": [f"{NS}:{block}" for block in [*BLOCKS, *ORES]]},
        )
    return files


def expected() -> dict[str, bytes]:
    out: dict[str, bytes] = {}
    with zipfile.ZipFile(JAR) as jar:
        for name in CARRIED:
            out[name] = jar.read(name)
        for name in REWRITTEN_RECIPES:
            out[name] = bare_ingredients(jar.read(name))
        for name in JAR_TAG_FILES:
            out[name] = carried_tag(jar.read(name))
    for path, text in authored().items():
        out[path] = text.encode()
    return out


def declared_items() -> set[str]:
    """Every item id this package declares (the jar-tag filter's keep-list)."""
    return {
        f"{NS}:{name}"
        for table in (ITEMS, BLOCKS, ORES, NODES, PLATING)
        for name in table
    }


def carried_tag(raw: bytes) -> bytes:
    """The jar's tag file with only the values that exist here.

    A value is kept when it is a `minecraft:` id (the engine ships vanilla) or an
    id this package declares; a nested tag reference is kept as written, and a
    dict value is filtered by its `id`. Slice 50 carries the jar's own dye,
    ore and recyclable tags this way - the values are the artefact's, never
    invented.
    """
    tag = json.loads(raw)
    declared = declared_items()

    def keep(value) -> bool:
        name = value.get("id", "") if isinstance(value, dict) else value
        return name.startswith("minecraft:") or name.startswith("#") or name in declared

    tag["values"] = [value for value in tag.get("values", []) if keep(value)]
    return (json.dumps(tag, indent=2, sort_keys=True) + "\n").encode()


def bare_ingredients(raw: bytes) -> bytes:
    """The jar's recipe with every ingredient in the bare form 26.3 loads.

    A 1.21.1 file writes `{"item": "minecraft:bone"}` or
    `{"tag": "minecraft:coal_ores"}`; 26.3's loader refuses those and drops the
    recipe, so they become `"minecraft:bone"` and `"#minecraft:coal_ores"`. The
    shapes a file can use are a shaped recipe's `key` map, a shapeless recipe's
    `ingredients` list, a cooking recipe's single `ingredient`, and the mod's own
    machine recipes' `ingredients` list. A *list* of alternative ingredients is
    refused by 26.3's loader, so the script refuses it too rather than shipping a
    file the game drops. Everything else (type, results, counts, patterns, time)
    is the jar's.
    """
    recipe = json.loads(raw)

    def bare(ingredient):
        if isinstance(ingredient, dict):
            if "item" in ingredient:
                return ingredient["item"]
            if "tag" in ingredient:
                return f"#{ingredient['tag']}"
        if isinstance(ingredient, list):
            raise SystemExit(
                f"an alternative-list ingredient is fatal to 26.3's loader: {ingredient}"
            )
        return ingredient

    if "key" in recipe:
        recipe["key"] = {symbol: bare(entry) for symbol, entry in recipe["key"].items()}
    if "ingredients" in recipe:
        recipe["ingredients"] = [bare(entry) for entry in recipe["ingredients"]]
    if "ingredient" in recipe:
        recipe["ingredient"] = bare(recipe["ingredient"])
    # 0.2.19: the lava generator's one carried recipe takes the *tag* form
    # `#minecraft:lava` instead of the jar's bare fluid id. Upstream's
    # `FluidIngredient` codec accepts a tag (that is how its refinery files
    # name `#c:naphtha`), and at pin 11cd443 the glue resolves a tag through
    # the pin's merged fluid-tag query (`TagsHost::fluid_in_tag`) — the
    # in-game proof of that resolution needs a carried recipe in tag form.
    # The semantic difference is recorded in notes.md: vanilla's
    # `minecraft:lava` tag also holds `minecraft:flowing_lava`, which the id
    # form would refuse in the tank.
    fluid_input = recipe.get("fluidInput")
    if (
        recipe.get("type") == "oritech:lava_generator"
        and isinstance(fluid_input, dict)
        and fluid_input.get("fluid") == "minecraft:lava"
    ):
        fluid_input["fluid"] = "#minecraft:lava"
    return (json.dumps(recipe, indent=2, sort_keys=True) + "\n").encode()


def main(argv: list[str]) -> int:
    if not JAR.is_file():
        print(f"missing jar: {JAR}", file=sys.stderr)
        return 1
    files = expected()
    check = "--check" in argv
    stale = []
    for path, data in sorted(files.items()):
        target = CONTENT / path
        if check:
            if not target.is_file() or target.read_bytes() != data:
                stale.append(path)
            continue
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    if check:
        for path in stale:
            print(f"differs: {path}")
        print(f"{len(files)} files, {len(stale)} differ")
        return 1 if stale else 0
    print(f"wrote {len(files)} files under {CONTENT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
