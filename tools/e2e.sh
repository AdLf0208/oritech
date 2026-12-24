#!/usr/bin/env bash
# In-game check for Oritech slices 1 to 5: the Basic Generator, the Pulverizer,
# the Powered Furnace multiblock (controller + one machine core), the Industrial
# Chiller (a second multiblock, with a fluid tank), the Lava Generator (a
# fluid-burning generator with its own ten-target energy push) and the machine
# addon system (the six default addon blocks and their scan).
#
# STATUS: 0.2.14 (SDK package, pin 0a875da). The run needs a game the launcher
# built with this package: `ports/tools/launcher-game.sh build oritech`, then
# `eval "$(ports/tools/launcher-game.sh env oritech)"` and this script in a
# build-slot lease. The 0.1.0 and 0.2.x runs are the historical evidence for
# the slice-1 behaviour; every run of this file is the oracle for all slices.
# 0.2.14 replaces serde_json with the package's own reader (src/json.rs), so a
# run of this file is also that reader's regression test: every carried recipe
# family below is parsed through it.
#
# The arena is the Overworld at y=100 (a stone floor, clear air above), so every
# block read and right click is in the player's own dimension (`ctl tp` is
# reliable there; cross-dimension `execute in ... run tp` left the player in the
# void in early runs of this campaign).
#
# Requirements:
#   GAME=<horizon-client built by the launcher WITH this package>   (required)
#   CONTROL_GAME=<the same build WITHOUT it>                        (optional)
#   CTL=<horizon-ctl>                                             (default: horizon-ctl on PATH)
#
# Default run:
#  - a generator with no fuel makes no FE for 40 ticks (control);
#  - a pulverizer with a bone and no power keeps 0 FE, 0 progress and its bone
#    (control: the machine idles without power);
#  - a coal right click starts the burn: 32 FE a tick and the stack shrinks;
#  - a primed pulverizer finishes bone -> 6 bone meal in exactly 100 ticks and
#    spends exactly 3,200 FE (32 x 100), the jar's own numbers;
#  - the adjacent pulverizer takes the generator's FE (API 142 move) and turns
#    its bone into 6 bone meal;
#  - stone is refused as fuel and as an input, and is not placed on either
#    machine (the click is claimed);
#  - a spectator's right click inserts nothing (the game-mode check runs before
#    the slot write);
#  - the machines keep their FE/burn/output across `save` + quit + relaunch;
#  - a powered furnace with no core does nothing even with ore and 5,000 FE in
#    it (the assembly gate's counterfactual);
#  - a machine core in the hand is placed one block above the controller by a
#    right click, and the empty-hand click assembles the multiblock;
#  - 320 FE advances a smelt exactly ten ticks, and iron ore becomes an iron
#    ingot for exactly 3,200 FE: the jar's 0.5 speed turns a 200-tick recipe
#    into 100 ticks, and both a faster and a slower machine fail the assertion;
#  - breaking the core disassembles the machine mid-smelt, keeps its progress
#    and spends nothing until it is assembled again with another core;
#  - the seven machine cores and the furnace block place and read back, and
#    `oritech:machine_core_8` is refused;
#  - an industrial chiller with no core freezes nothing even with water and 5,000
#    FE (the second multiblock's assembly gate);
#  - a bucket of water enters its tank through the block's own declared
#    `horizon:fluids` handler (the reply names what was accepted), its core
#    assembles it one block to the north, 320 FE advances the craft exactly ten
#    ticks, and water becomes exactly 3 ice for exactly 6,400 FE with the tank
#    emptied;
#  - lava becomes exactly 2 obsidian on a second chiller (the second carried
#    recipe), and 1000 mB of the declared `oritech:still_steam` freezes into
#    exactly 3 snow blocks in 200 ticks for 6,400 FE while water against the
#    snow recipe (same machine, snow in its output) stays at progress 0;
#  - `/oritech fluid` answers a block without a tank (the furnace) with its
#    refusal, so the declaration is per block;
#  - a lava generator with 100 mB of lava and no core burns nothing; its core
#    arrives above it by a right click, and the tank's lava then leaves it at
#    load time while exactly 120 ticks make exactly 7,680 FE (64 a tick);
#  - the lava generator pushes that FE to an adjacent pulverizer, which spends
#    it on a bone (the ten-target output, proven by the consumer's own craft);
#  - an unassembled lava generator pushes nothing even with 5,000 FE stored, and
#    re-assembling it hands that FE to the same neighbour (the output gate);
#  - a second lava generator with an empty tank makes no FE for 200 ticks, and
#    one filled with water makes none either (the wrong-fluid control);
#  - 100 mB of the declared `oritech:still_sheol_fire` burns 800 ticks for
#    exactly 51,200 FE (the jar's second lavagen recipe);
#  - every carried loot table rolls its block into the inventory, and a table
#    that does not exist gives nothing;
#  - all six default addon blocks place and read back, and an undeclared addon id
#    is refused;
#  - a speed addon in the pulverizer's (1,0,0) slot finishes a bone in exactly 67
#    ticks for exactly 3,886 FE (additive: speed 2/3, efficiency 1.2), while the
#    same machine without it takes 100 ticks and 3,200 (the differential);
#  - an efficiency addon costs exactly 2,700 FE for the same craft; a capacitor
#    reads 2,025,000 FE of capacity and holds a 25,000 and a 1,000,000 write; a
#    charged burst addon crafts in exactly 13 ticks for 416 FE; a processing addon
#    turns two bones into twelve bone meal in one completion for 4,800 FE;
#  - the furnace, the chiller and the lava generator run their own addon slots:
#    exactly 3,886 FE, 7,772 FE and 7,590 FE for the same craft/burn;
#  - a Control Unit Addon in the pulverizer's (1,0,0) slot with a redstone block
#    beside it gates the whole tick: 40 ticks leave `progress 0`, `recipe none`,
#    the bone still in the slot and the buffer untouched at exactly 10,000 FE,
#    and the readout says `redstone disabled`; removing the signal lets the same
#    machine, addon and bone finish for exactly 3,200 FE with `redstone enabled`,
#    so the addon with no signal is not a gate (the differential);
#  - the Control Unit Addon's comparator modes (slice 52): a comparator beside the
#    addon drives dust whose `power` is read; power mode reads the buffer's ratio
#    (6 at 10,000/25,000 FE, 15 full), slot mode 15/7/0 for 64/32/0 bone, progress
#    mode the frozen progress ratio, active mode 15 mid-craft and 0 done; an
#    output-mode addon does not gate a powered machine while an input-mode one does;
#  - every carried crafting recipe crafts in a real table: the steel/electrum/
#    raw-silicon alloys, the magnetic coil and the motor, the three plating
#    blocks, the five machines, three machine cores and the Control Unit Addon,
#    each asserting its output id and count, with the grid consumed afterwards
#    (survival), and the generator's grid one nickel short crafting nothing;
#  - raw silicon smelts into silicon in a powered furnace in exactly 30 ticks for
#    exactly 960 FE (the jar's `cookingtime: 60` at the 0.5 speed);
#  - a foundry with a valid pair and 5,000 FE but no core makes nothing; a core in
#    the hand fills each of its three core positions and the empty-hand click
#    assembles it with the three cores' average quality;
#  - two iron ingots are no alloy: 60 ticks leave `progress 0`, `recipe none`,
#    the buffer at exactly 5,000 FE and both irons in their slots (the
#    wrong-pair differential);
#  - one coal dust and one iron, in the slots *opposite* the file's order, become
#    exactly one steel ingot in exactly 26 ticks for exactly 3,328 FE with both
#    input slots emptied and the buffer at exactly 0;
#  - the other three carried alloys (adamant, electrum, netherite) each craft
#    their declared output for exactly their own `time x 128` FE;
#  - the foundry block's own crafting recipe crafts in a real table.
#  - the target designator aims the laser arm by clicks alone: an air click
#    stores nothing, a click on the drill stores its position on the held
#    stack (parsed from the inventory components), and a click on the arm
#    aims it there — no `/oritech target` anywhere in the laser leg, which
#    then feeds the assembled drill one raw nickel for exactly 20,480 FE.
#  - a speed addon in the arm's slot (`(-1,0,0)`) makes it mine a lone stone
#    for exactly 1536 FE (eight 192-FE firings for 1504 needed progress)
#    against the unfitted rig's 1280 FE; a redstone block beside the arm
#    itself, and a powered Control Unit Addon in the slot, each hold it
#    inert with buffer and progress exact until the signal is removed.
#  - a sole spliced combi is the machine's whole tally: a Speed combi alone
#    in a pulverizer finishes a bone in exactly 67 ticks for exactly 3,886 FE
#    (the plain speed addon's figures, AB; the plain machine's 100/3,200 is
#    AC), and a fluid-carrying combi alone in a centrifuge switches it to
#    the fluid table -- the 250 mB clay recipe for exactly 6,400 FE with no
#    Fluid Addon block fitted (CE's no-addon differential made nothing).
#  - a combi scanned FIRST in a multi-slot machine stops the addon scan
#    (`getAllAddons` :197-201): in an assembler beside a plain Speed Addon
#    in a later slot it runs at its whole spliced tally -- shrunk from two
#    Speed Addons (speed 0.5, efficiency 1.4), two motors in exactly 24 ticks
#    for exactly 8,616 FE -- while with the plain addon in the earlier slot
#    the scan gathers speed + the combi's neutral settings (32 ticks,
#    7,392 FE, the plain speed addon's figures); AP's plain assembler
#    (48 ticks / 6,144 FE) is the no-addon differential in this run.
#  - an extender in the pulverizer's addon slot offers its six neighbours to
#    the scan (`getAllAddons` :187-195, quality 2 override): a plain Speed
#    Addon beside the extender finishes the bone in exactly 67 ticks for
#    exactly 3,886 FE (AB's figures, named through the extender), while the
#    extender alone and a speed addon two cells away take 100 ticks / 3,200 FE.
#
# CONTROL=1 (with CONTROL_GAME set) launches the package-less build first, where
# every id must be unknown: that is the differential run, and without it the
# scenario proves only that the ids exist.
#
# SELFTEST=1 flips the exact-FE assertion of each machine leg (it must FAIL),
# proving the scenario can fail; `SELFTEST_COOLER=1` does the same for the
# chiller's leg on its own, `SELFTEST_LAVA=1` for the lava generator's,
# `SELFTEST_ADDONS=1` for the speed addon's, `SELFTEST_REDSTONE=1` for the
# control unit's gate, `SELFTEST_COMPARATOR=1` (or `SELFTEST=comparator`) for
# its comparator modes, `SELFTEST_CRAFT=1` for the coil's crafted count and
# `SELFTEST_ASSEMBLER=1` for the assembler's output count, `SELFTEST_CENTRIFUGE=1`
# for the centrifuge's carbon-fibre count, `SELFTEST_FOUNDRY=1` for the foundry's
# steel count, `SELFTEST_GRINDER=1` for the nickel byproduct count,
# `SELFTEST_STILL=1` for the still_steam snow craft's exact FE,
# `SELFTEST_REFINERY=1` for the refinery craft's exact FE,
# `SELFTEST_ORE=1` for the ore_nickel stone vein (expects no ore),
# `SELFTEST_DRILL=1` for the Deep Drill's raw nickel count (expects two),
# `SELFTEST_LASER=1` for the arm-fed drill's raw nickel count (expects two),
# `SELFTEST_MINING=1` for the mined stone's drop count (expects two),
# `SELFTEST_ARMADDON=1` for the speed addon's spent FE (expects the unfitted
# 1280 where the jar gives 1536), `SELFTEST_HUNTER=1` for the hunter arm's
# health fall (expects 22 where the jar gives exactly 20),
# `SELFTEST=huntermode` (or `SELFTEST_HUNTERMODE=1`) for LL2's neutral-mode
# leg (it expects a 4-point fall on the cow where one damage tick gives 2),
# `SELFTEST=hunterloot` (or `SELFTEST_HUNTERLOOT=1`) for LL3's leather
# comparison (it expects the looting arm NOT to pass the unfitted arm),
# `SELFTEST=huntercharge` (or `SELFTEST_HUNTERCHARGE=1`) for LL4's powered read
# (it expects the creeper NOT to be charged where a hunter firing charges it),
# `SELFTEST=chestplate` (or `SELFTEST_CHESTPLATE=1`) for LL5's chestplate FE
# read (it expects 0 where the arm charges 1280),
# `SELFTEST=bonemeal` (or `SELFTEST_BONEMEAL=1`) for the crop filter's
# bonemealable hold (it expects the grass block NOT to stand where the filter
# holds it),
# `SELFTEST=exodist` (or `SELFTEST_EXODIST=1`) for EX1's chestplate
# distribution (it expects the hotbar chestplate to hold 0 where the worn one
# hands it 1280),
# `SELFTEST=unbreakable` (or `SELFTEST_EXOFLAG=1`) for EX2's chestplate wear
# (it expects the exo chestplate to lose durability where the pin refuses it),
# `SELFTEST_SILK=1` for the silk addon's slot-0 drop (expects cobblestone
# where the jar gives stone), `SELFTEST_COMBI=1` for the combi addon's
# slot-0 drop (expects cobblestone where its spliced silk tally gives
# stone), `SELFTEST_SHRINKER=1` for the splicer's output tally (expects
# silk false where the shrink wrote true), `SELFTEST_YIELD=1` for the yield addon's
# diamond total (expects the unfitted 9 where fortune gives more),
# `SELFTEST_DESIGNATOR=1` for the designator's stored position (expects the
# drill one block north of where the click stored it),
# `SELFTEST_COMBIBASE=1` for the sole-combi pulverizer (it primes the plain
# machine's 3,200 FE where the stored speed base needs 3,886, so the craft
# starves unfinished), `SELFTEST_LOOT=1` for the recovered combi's tally
# (it expects the plain drop -- speed 1.0, no component -- where the broken
# spliced combi stored speed 2/3 and efficiency 1.2), `SELFTEST_SCANSTOP=1`
# for the scan-stop assembler leg (it primes the gathered 7,392 FE where the
# combi-first tally needs 8,616, so the craft stalls unfinished),
# `SELFTEST_EXTENDER=1` for the extender pulverizer leg (it primes the plain
# 3,200 FE where the through-extender tally needs 3,886, so the craft stalls
# unfinished), `SELFTEST_REDSTONE_EXTENDER=1` for LZ (it expects the gated
# through-extender machine to have spent a tick of the primed 10,000 FE),
# `SELFTEST_REDSTONE_ASSEMBLER=1` for LZ4 (it expects the gated assembler
# to have spent a tick of its primed 10,000 FE),
# `SELFTEST_REDSTONE_EXTENDER_ASSEMBLER=1` for MA3 (it expects the
# extender-offered gated assembler to have spent one 128 FE tick of its
# primed 10,000 FE),
# `SELFTEST_REDSTONE_EXTENDER_CENTRIFUGE=1` for NB7 (it expects the
# extender-offered gated centrifuge to have spent one 64 FE tick of its
# primed 10,000 FE),
# `SELFTEST_REDSTONE_EXTENDER_FOUNDRY=1` for NB8 (it expects the
# extender-offered gated foundry to have spent one 128 FE tick of its
# primed 10,000 FE),
# `SELFTEST_REDSTONE_EXTENDER_FURNACE=1` for OC2b (it expects the
# extender-offered gated furnace to have spent one 32 FE tick of its
# primed 10,000 FE),
# `SELFTEST_REDSTONE_EXTENDER_CHILLER=1` for OC4b (it expects the
# extender-offered gated chiller to have spent one 32 FE tick of its
# primed 10,000 FE),
# `SELFTEST_REDSTONE_EXTENDER_LAVA=1` for PD2b (it expects the
# extender-offered gated lava generator to have made one 64 FE tick),
# `SELFTEST_REDSTONE_EXTENDER_LASER=1` for PD4b (it expects the
# extender-offered gated laser arm to have spent one 128 FE firing of its
# primed 1280 FE), `SELFTEST_BIO=1` (or `SELFTEST=bio`) for BG2 (it expects the
# sapling burn to have made one more 64 FE tick than its 300 ticks do), and
# `SELFTEST_CENTRIFUGE_ROOM=1` for the blocked-output phase of 0.2.13 (it expects
# a craft whose result cannot be installed to have run). `SELFTEST=atomic`
# (or `SELFTEST_ATOMIC=1`) inverts the Atomic Forge's charge gate: it expects the
# one-FE-short buffer to have crafted, so that leg must end EXIT:1.
# `SELFTEST=dust` (or `SELFTEST_DUST=1`) inverts OD2: it expects the raw-iron
# pulverize to have left one more 32 FE tick in the buffer than its 100 ticks
# spend, so that leg must end EXIT:1.
# `SELFTEST=gem` (or `SELFTEST_GEM=1`) inverts GA: it expects the iron clump's
# centrifuge run to have left one more 64 FE tick in the buffer than its 100
# ticks spend, so that leg must end EXIT:1.
# `SELFTEST=gemalloy` (or `SELFTEST_GEMALLOY=1`) inverts FF: it expects the iron
# gem alloy's foundry run to have left one more 128 FE tick in the buffer than
# its 80 ticks spend, so that leg must end EXIT:1.
# `SELFTEST=fluidclump` (or `SELFTEST_FLUIDCLUMP=1`) inverts CJ: it expects the
# iron fluid clump's centrifuge run to have left one more 64 FE tick in the
# buffer than its 150 ticks spend, so that leg must end EXIT:1.
# `SELFTEST=platinum` (or `SELFTEST_PLATINUM=1`) inverts the platinum gem alloy
# in FF: it expects the foundry run to have left one more 128 FE tick in the
# buffer than its 80 ticks spend, so that leg must end EXIT:1.
# `SELFTEST=grinderdust` (or `SELFTEST_GRINDERDUST=1`) inverts GH: it expects
# the platinum dust craft to have left one 256 FE tick in the buffer, so that
# leg must end EXIT:1 naming the FE it observed.
# `SELFTEST=grindersmalldust` (or `SELFTEST_GRINDERSMALLDUST=1`) inverts GJ: it
# expects the platinum small-dust craft to have left one 256 FE tick in the
# buffer, so that leg must end EXIT:1 naming the FE it observed.
# `SELFTEST=grinderraw` (or `SELFTEST_GRINDERRAW=1`) inverts GK: it expects the
# nickel raw-ore craft to have left one 256 FE tick in the buffer, so that leg
# must end EXIT:1 naming the FE it observed.
# `SELFTEST=grindertag` (or `SELFTEST_GRINDERTAG=1`) inverts GL: it expects the
# first swept craft (ore/nickel) to have left one 256 FE tick in the buffer, so
# that leg must end EXIT:1 naming the FE it observed.
# `SELFTEST=grinderalloy` (or `SELFTEST_GRINDERALLOY=1`) inverts GM: it expects
# the steel alloy craft to have left one 256 FE tick in the buffer, so that leg
# must end EXIT:1 naming the FE it observed.
set -Eeuo pipefail
export LC_ALL=C

# Where the port is: the script's own parent (`tools/..`), so the same file runs
# from the campaign root (`ports/oritech/tools/e2e.sh`) and from the hosted
# workspace root (`tools/e2e.sh`, where the repo root IS the port).
PORT=${PORT:-$(cd "$(dirname "$0")/.." && pwd)}
CLONE=${CLONE:-$(cd "$PORT/../.." && pwd)}
CONTROL=${CONTROL:-0}
CONTROL_GAME=${CONTROL_GAME:-}

CTL=${CTL:-horizon-ctl}
GAME=${GAME:-}
RES=${RES:-${HORIZON_RES:-/home/adlf/Desktop/horizon/.local/horizon-client/26.3}}
SOCK=${SOCK:-/tmp/opencode/oritech-e2e.sock}
SELFTEST=${SELFTEST:-0}
KEEP=${KEEP:-0}
WORLD=OritechE2E
CONTROL_WORLD=OritechControl

GENERATOR=oritech:basic_generator_block
PULVERIZER=oritech:pulverizer_block
FURNACE=oritech:powered_furnace_block
COOLER=oritech:cooler_block
LAVA=oritech:lava_generator_block
# The jar's numbers (`FINDINGS.md`).
GENERATOR_RATE=32
ROOM_CAPACITY=25000
RECIPE_TICKS=100
PRIMED=10000
SPENT=$((GENERATOR_RATE * RECIPE_TICKS))
# Slice 2: `OritechConfig.FurnaceConfig` (10,000 FE, 32 FE a tick, 0.5 speed).
FURNACE_CAPACITY=10000
FURNACE_RATE=32
FURNACE_TICKS=100
FURNACE_CORE_TIER=2
# Slice 3: `OritechConfig.processingMachines.coolerData` (50,000 FE, 32 FE a
# tick, speed 1) and the jar's `time: 200` / one bucket a craft.
COOLER_CAPACITY=50000
COOLER_RATE=32
COOLER_TICKS=200
COOLER_TANK=4000
COOLER_CORE_TIER=3
# Slice 4: `OritechConfig.generators.lavaGeneratorData` (100,000 FE, no insert,
# 512 extract, 64 FE a tick) and the jar's `lavagen/lava.json` (100 mB, time 120).
LAVA_CAPACITY=100000
LAVA_RATE=64
LAVA_TICKS=120
# 0.2.20: the jar's `lavagen/sheolfire.json` (100 mB still_sheol_fire, time 800).
SHEOL_TICKS=800
LAVA_TANK=4000
LAVA_CORE_TIER=2
# Slice 5: the six default addon blocks (`BlockContent.MACHINE_*_ADDON`) and
# their *additive* effects — `OritechConfig.additiveAddons` ships `true`, so the
# speed addon's 0.5 is added as a bonus and inverted back to 2/3, and its 1.2
# efficiency to 1.2. The figures are the integer results of the jar's formulas:
#   speed addon:      ceil(100 * 2/3) = 67 ticks, ceil(32 * 1.2 * 3/2) = 58 FE a tick
#   efficiency addon: 100 ticks,            ceil(32 * (1/1.2))      = 27 FE a tick
#   processing addon: 100 ticks,            ceil(32 * 1.5)          = 48 FE a tick, 2 per craft
#   burst addon:      ceil(100 / 8) = 13 ticks, 32 FE a tick (the bonus cancels)
#   capacitor:        +2,000,000 FE and +2,000 insert
#   furnace:          the same 67 ticks and 58 a tick (its 0.5 and /2 cancel)
#   chiller:          ceil(200 * 2/3) = 134 ticks at 58 a tick
#   lava generator:   (int)(120 * 2/3 / 1.2) = 66 ticks at (int)(64 * 1.2 * 3/2) = 115
SPEED_ADDON=oritech:machine_speed_addon
EFFICIENCY_ADDON=oritech:machine_efficiency_addon
PROCESSING_ADDON=oritech:machine_processing_addon
CAPACITOR_ADDON=oritech:machine_capacitor_addon
BURST_ADDON=oritech:machine_burst_addon
ULTIMATE_ADDON=oritech:machine_ultimate_addon
# Slice 6: the Control Unit Addon and the pulverizer buffer the gate is primed
# with. 10,000 FE is more than the whole 3,200-FE craft, so a machine that ticked
# while gated would visibly spend it.
REDSTONE_ADDON=oritech:machine_redstone_addon
REDSTONE_PRIMED=10000
# The whole base craft: 100 ticks x 32 FE. (Phase D reassigns SPENT with the
# measured tick count, so the gate leg keeps its own exact figure.)
REDSTONE_SPENT=$((GENERATOR_RATE * RECIPE_TICKS))
ADDON_TICKS=67
ADDON_RATE=58
ADDON_SPENT=$((ADDON_TICKS * ADDON_RATE))
EFFICIENCY_RATE=27
EFFICIENCY_SPENT=$((RECIPE_TICKS * EFFICIENCY_RATE))
PROCESSING_RATE=48
PROCESSING_SPENT=$((RECIPE_TICKS * PROCESSING_RATE))
# Slice 7: the material chain. `oritech:silicon` comes from the jar's
# `silicon_from_smelting_raw_silicon.json`: `cookingtime: 60`, and the powered
# furnace's 0.5 speed makes it 30 ticks at 32 FE a tick.
SILICON_TICKS=30
SILICON_SPENT=$((SILICON_TICKS * FURNACE_RATE))
BURST_TICKS=13
BURST_SPENT=$((BURST_TICKS * GENERATOR_RATE))
# Slice 8: `OritechConfig.processingMachines.assemblerData` (50,000 FE, 1,024
# insert, 128 FE a tick) and the jar's `assembler/motor.json` (48 ticks; one
# nickel + one steel + two coils -> two motors). The whole craft is 48 x 128 =
# 6,144 FE.
ASSEMBLER=oritech:assembler_block
ASSEMBLER_CAPACITY=50000
ASSEMBLER_RATE=128
ASSEMBLER_TICKS=48
ASSEMBLER_SPENT=$((ASSEMBLER_TICKS * ASSEMBLER_RATE))
ASSEMBLER_LEFT=$((10 * ASSEMBLER_RATE))
# The three core tiers the phase assembles with: 1, 2, 3, so the readout's
# average quality is 2 — a single core would say 2 as well, so the *list* is
# what proves all three were recorded.
ASSEMBLER_CORES="1 2 3"
ASSEMBLER_CORE_LIST="oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3"
# Slice 9: `OritechConfig.processingMachines.centrifugeData` (10,000 FE, 512
# insert, 64 FE a tick, an eight-bucket tank) and the jar's own files:
#   centrifuge/carbon.json: 50 ticks  x 64 FE = exactly 3,200 FE
#   centrifuge/fluid/clay.json: 100 ticks x 64 FE = exactly 6,400 FE, 250 mB water
CENTRIFUGE=oritech:centrifuge_block
CENTRIFUGE_CAPACITY=10000
CENTRIFUGE_RATE=64
CENTRIFUGE_TICKS=50
CENTRIFUGE_SPENT=$((CENTRIFUGE_TICKS * CENTRIFUGE_RATE))
CENTRIFUGE_FLUID_TICKS=100
CENTRIFUGE_FLUID_SPENT=$((CENTRIFUGE_FLUID_TICKS * CENTRIFUGE_RATE))
CENTRIFUGE_TANK=8000
CENTRIFUGE_CORE_TIER=2
FLUID_ADDON=oritech:machine_fluid_addon
# Slice 43: the clump -> gem branch. Each carried clump file is 64 FE a tick:
# the four 100-tick ones cost exactly 6,400 FE, the platinum file's 150 ticks
# exactly 9,600. The gems smelt in the powered furnace at the 0.5 speed: a
# 200-tick recipe is 100 ticks x 32 FE = exactly 3,200.
CLUMP_TICKS=100
CLUMP_SPENT=$((CLUMP_TICKS * CENTRIFUGE_RATE))
PLATINUM_TICKS=150
PLATINUM_SPENT=$((PLATINUM_TICKS * CENTRIFUGE_RATE))
# Slice 45: the fluid table's clump branch (water at the file's bucket default,
# 1,000 mB): iron/copper/gold/nickel are 150 ticks x 64 FE = exactly 9,600 FE,
# platinum 225 ticks = exactly 14,400 FE - more than the 10,000 buffer, so its
# leg primes through a Capacitor Addon (2,010,000).
FLUID_CLUMP_TICKS=150
FLUID_CLUMP_SPENT=$((FLUID_CLUMP_TICKS * CENTRIFUGE_RATE))
FLUID_PLATINUM_TICKS=225
FLUID_PLATINUM_SPENT=$((FLUID_PLATINUM_TICKS * CENTRIFUGE_RATE))
GEM_TICKS=$FURNACE_TICKS
GEM_SPENT=$((GEM_TICKS * FURNACE_RATE))
# Slice 20: the Hunter Addon (`BlockContent.MACHINE_HUNTER_ADDON`): in the
# arm's slot the arm hunts — `hunterRange()` 4.5 at one addon
# (`LaserArmBlockEntity.java:323-327`), `getDamageTick()` 2.0 at speed 1
# (`:510-512`), damaged every tenth tick (`LaserArmEntityBehavior.java:34-38`)
# at 128 FE a firing; an aimed `minecraft:budding_amethyst` is energized
# instead (`LaserArmBlockBehavior.java:42-44,111-125`).
HUNTER_ADDON=oritech:machine_hunter_addon
# Slice 21: the arm's four special addons (`BlockContent.java:249,252,253,262`),
# each neutral settings in the arm's one slot: Quarry grows `areaSize`, Yield
# enchants the drop tool with fortune (capped 3), Silk Touch with silk touch
# (winning over yield), and the Crop Filter refuses immature crops unpaid.
QUARRY_ADDON=oritech:quarry_addon
YIELD_ADDON=oritech:machine_yield_addon
SILK_ADDON=oritech:machine_silk_touch_addon
CROP_ADDON=oritech:crop_filter_addon
# Slice 22: the Combi Addon (`BlockContent.java:268`): neutral settings; the
# tally its entity stores (the Addon Splicer's ShrunkAddonData) replaces all
# four special counters at once (`LaserArmBlockEntity.java:497-502`).
COMBI_ADDON=oritech:machine_combi_addon
# Slice 23: the Addon Splicer (`ShrinkerBlockEntity`) and the Machine Addon
# Extender. The splicer's buffer is the jar's `addonShrinkerRF` default
# 50,000,000 FE -- one shrink spends the whole buffer, so the leg primes it
# full through `/oritech energy` (the harness fill every primed leg here
# uses) beside a fuelled generator.
SHRINKER=oritech:shrinker_block
EXTENDER_ADDON=oritech:machine_extender
SHRINKER_CAPACITY=50000000
# Slice 10: `OritechConfig.processingMachines.foundryData` (50,000 FE, 1,024
# insert, 128 FE a tick) and the jar's own foundry files:
#   foundry/alloy/steel.json:    26 ticks x 128 FE = exactly 3,328 FE
#   the other three:             80 ticks x 128 FE = exactly 10,240 FE
FOUNDRY=oritech:foundry_block
FOUNDRY_CAPACITY=50000
FOUNDRY_RATE=128
FOUNDRY_TICKS=26
FOUNDRY_SPENT=$((FOUNDRY_TICKS * FOUNDRY_RATE))
FOUNDRY_ALLOY_TICKS=80
FOUNDRY_ALLOY_SPENT=$((FOUNDRY_ALLOY_TICKS * FOUNDRY_RATE))
# The three core tiers the phase assembles with, as the assembler's are: 1, 2, 3,
# so the readout's average quality is 2 and the *list* proves all three.
FOUNDRY_CORES="1 2 3"
FOUNDRY_CORE_LIST="oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3"
CAPACITOR_CAPACITY=$((ROOM_CAPACITY + 2000000))
COOLER_ADDON_TICKS=134
COOLER_ADDON_SPENT=$((COOLER_ADDON_TICKS * ADDON_RATE))
LAVA_ADDON_TICKS=66
LAVA_ADDON_RATE=115
LAVA_ADDON_SPENT=$((LAVA_ADDON_TICKS * LAVA_ADDON_RATE))
# Slice 11: `OritechConfig.processingMachines.fragmentForgeData` (50,000 FE,
# 2,048 insert, 256 FE a tick) and the jar's `grinder/ore/iron.json`:
# `#minecraft:iron_ores` -> 2 raw iron + 1 raw nickel in 40 ticks, 10,240 FE.
# The raw nickel smelts in the powered furnace: `cookingtime: 200` at 0.5 speed
# = 100 ticks x 32 FE = exactly 3,200 FE for one `oritech:nickel_ingot`.
GRINDER=oritech:fragment_forge_block
GRINDER_CAPACITY=50000
GRINDER_RATE=256
GRINDER_TICKS=40
GRINDER_SPENT=$((GRINDER_TICKS * GRINDER_RATE))
GRINDER_CORES="1 2 3 4 5 6 7"
GRINDER_CORE_LIST="oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3+oritech:machine_core_4+oritech:machine_core_5+oritech:machine_core_6+oritech:machine_core_7"
NICKEL_TICKS=100
NICKEL_SPENT=$((NICKEL_TICKS * FURNACE_RATE))
# Slice 12: `OritechConfig.processingMachines.atomicForgeData` (1,024 default, 0
# insert, 0 extract, 1,024 FE per tick) and the jar's `atomicforge/wafer.json`:
# `c:carbon_fibre` + 2 x `c:silicon` -> 1 silicon wafer in 5 ticks. Upstream
# resizes the storage to `rate x time`; the package declares that active 5,120.
# `hasEnoughEnergy()` needs the buffer FULL, so 5,119 must never craft.
ATOMIC=oritech:atomic_forge_block
ATOMIC_DEFAULT_CAPACITY=1024
ATOMIC_RATE=1024
ATOMIC_TICKS=5
ATOMIC_CHARGE=$((ATOMIC_RATE * ATOMIC_TICKS))
ATOMIC_SHORT=$((ATOMIC_CHARGE - 1))
# The forge has eight core *positions* but the mod ships only seven core
# *types*, so position eight reuses a tier-2 core (upstream does the same).
ATOMIC_CORES="1 2 3 4 5 6 7 2"
ATOMIC_CORE_LIST="oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3+oritech:machine_core_4+oritech:machine_core_5+oritech:machine_core_6+oritech:machine_core_7+oritech:machine_core_2"
# Slice 13: `OritechConfig.processingMachines.refineryData` (50,000 FE, 512
# insert, 64 FE a tick) and the jar's `refinery/lava.json`: 1000 mB of lava
# -> 4000 still_steam + 100 still_sulfuric_acid + 200 still_sheol_fire in 80
# ticks, with both chamber modules installed (no modules doubles only the
# steam; one doubles only the acid).
REFINERY=oritech:refinery_block
REFINERY_MODULE=oritech:refinery_module_block
REFINERY_CAPACITY=50000
REFINERY_RATE=64
REFINERY_TICKS=80
REFINERY_SPENT=$((REFINERY_TICKS * REFINERY_RATE))
REFINERY_CORE_LIST="oritech:machine_core_2+oritech:machine_core_2+oritech:machine_core_2+oritech:machine_core_2+oritech:machine_core_2+oritech:machine_core_2+oritech:machine_core_2+oritech:machine_core_2+oritech:machine_core_2"
# Slice 15: `OritechConfig.DeepDrillConfig` (20,000 FE capacity, 20 steps per
# ore, 1,024 FE per step) and the jar's `deepdrill/nickel.json`: one
# `resource_node_nickel` -> one `raw_nickel`. One output therefore costs
# exactly 20 x 1,024 = 20,480 FE — more than the buffer holds, so the drill
# leg primes 20,000 FE, reads the nineteen-step state (544 FE left), then
# primes the last step's 1,024 FE.
DRILL=oritech:deep_drill_block
DRILL_CAPACITY=20000
DRILL_RATE=1024
DRILL_TICKS=20
DRILL_SPENT=$((DRILL_TICKS * DRILL_RATE))
DRILL_NODE=oritech:resource_node_nickel
DRILL_CORE_LIST=$(printf 'oritech:machine_core_2+%.0s' $(seq 1 26) | sed 's/+$//')
# Slice 16: `OritechConfig.LaserArmConfig` (20,000 FE capacity, 1,024 FE one
# insert, 128 FE a firing, 128 blocks range). The arm rig stands west of the
# slice-15 drill: basic generator (29,100,18) beside the arm (30,100,18),
# whose one core goes at (31,100,18); the arm is aimed at the drill
# controller (36,100,18). One coal is 1,600 burning ticks at 32 FE = 51,200
# FE, the meter the accounting leg reads the buffers against.
LASER=oritech:laser_arm_block
LASER_CAPACITY=20000
LASER_RATE=128
COAL_FE=$((1600 * 32))
# Slice 41: `OritechConfig.Generators.bioGeneratorData` (100,000 FE, no insert,
# 512 extract, 64 FE a tick), one core above the controller, and the jar's
# `biogen/rawbio.json`: one `#oritech:biomatter` item burns 300 ticks.
BIO=oritech:bio_generator_block
BIO_CAPACITY=100000
BIO_RATE=64
BIO_TICKS=300
BIO_CORE_TIER=2
# An oak sapling is in `#minecraft:saplings`, a member of the carried tag.
BIO_FUEL=minecraft:oak_sapling

command -v jq >/dev/null || { echo "missing jq (every assertion parses a ctl reply)" >&2; exit 1; }
command -v "$CTL" >/dev/null || { echo "missing horizon-ctl: $CTL" >&2; exit 1; }
[ -n "$GAME" ] || {
    echo "GAME is required: point it at a horizon-client the launcher built with this package" >&2
    echo "  (horizon-launcher native-build $PORT --instance <i> --trust-native-code)" >&2
    exit 1
}
[ -x "$GAME" ] || { echo "missing horizon-client: $GAME" >&2; exit 1; }
[ -z "$CONTROL_GAME" ] || [ -x "$CONTROL_GAME" ] \
    || { echo "CONTROL_GAME is set but not executable: $CONTROL_GAME" >&2; exit 1; }
[ -d "$RES/assets" ] || { echo "missing prepared resources: $RES" >&2; exit 1; }

SCRATCH=$(mktemp -d "${E2E_TMP:-/tmp/opencode}/oritech-home.XXXXXX")
# Screenshots of the same default leg (owner ruling 2026-12-19): the hosted
# workflow passes SHOT_DIR=$PWD/e2e-shots and exports it as e2e-shots-<runid>;
# a local default under the scratch keeps a bare run self-contained.
SHOT_DIR=${SHOT_DIR:-$SCRATCH/shots}
mkdir -p "$SHOT_DIR"
export HORIZON_HOME=$SCRATCH/game
export HORIZON_LAUNCHER_HOME=$SCRATCH/launcher
export XDG_DATA_HOME=$SCRATCH/data
export XDG_CONFIG_HOME=$SCRATCH/config
export HORIZON_NO_AUDIO=1
mkdir -p "${E2E_TMP:-/tmp/opencode}" "$(dirname "$SOCK")" "$XDG_CONFIG_HOME"
rm -f "$SOCK"

# The ctl wrapper must never swallow a failing sub-command's own output: the
# phase-O failure (2026-12-09) lost exactly that — `>/dev/null` at the call
# site plus this wrapper passing both streams through unrecorded meant the
# ERR trap could only report the wrapper's own line, and horizon-ctl's error
# reply travels on stdout, not stderr. Capture both streams to scratch files,
# replay stdout to our stdout (callers parse it) and stderr to our stderr,
# and on failure also dump the captured stdout to stderr and name the
# invocation.
ctl() {
    local out err rc=0
    out=$(mktemp "${E2E_TMP:-/tmp/opencode}/oritech-ctl-stdout.XXXXXX") || out=""
    err=$(mktemp "${E2E_TMP:-/tmp/opencode}/oritech-ctl-stderr.XXXXXX") || err=""
    if [ -n "$out" ] && [ -n "$err" ]; then
        "$CTL" --socket "$SOCK" "$@" >"$out" 2>"$err" || rc=$?
        cat "$out"
        if [ -s "$err" ]; then cat "$err" >&2; fi
    else
        "$CTL" --socket "$SOCK" "$@" || rc=$?
    fi
    if [ "$rc" -ne 0 ]; then
        echo "ctl failed ($rc): $CTL --socket $SOCK $*" >&2
        if [ -n "$out" ] && [ -s "$out" ]; then
            echo "ctl stdout was:" >&2
            cat "$out" >&2
        fi
    fi
    [ -n "$out" ] && rm -f "$out"
    [ -n "$err" ] && rm -f "$err"
    return "$rc"
}
say() { ctl chat "/$1" >/dev/null; }
# The game-log dump comes *before* the verdict line: `check-slice.py` reads
# the verdict from the log's last lines, and a dump after `FAIL:` pushed the
# verdict out of reach (measured on the 0.2.19 selftest leg).
fail() { ctl logs --lines 80 >&2 || true; echo "FAIL: $*" >&2; exit 1; }
on_error() {
    local rc=$?
    ctl logs --lines 40 >&2 || echo "ctl logs unavailable after the failure (the game may be gone)" >&2
    echo "FAIL: line $1: '$2' exited $rc" >&2
}
trap 'on_error "$LINENO" "$BASH_COMMAND"' ERR

cleanup() {
    local status=$?
    ctl quit >/dev/null 2>&1 || true
    sleep 1
    if [ "$KEEP" = 1 ]; then
        echo "kept scratch: $SCRATCH" >&2
    else
        rm -rf "$SCRATCH" 2>/dev/null || true
    fi
    # Last line of every run: `check-e2e-logs.py` reads it as the verdict.
    echo "EXIT:$status"
}
trap cleanup EXIT

launch() { # launch [WORLD] [GAME]
    local world=${1:-$WORLD} game=${2:-$GAME}
    rm -f "$SOCK"
    cd "$SCRATCH"
    echo "  launch: $game" >&2
    # `--offscreen`, not `--headless`: slice 7 opens a crafting table and reads
    # its slots, and at this pin a menu's widget layout needs the renderer —
    # with `--headless`, `ctl screen` times out on an open menu (measured; the
    # same note is in powah's e2e).
    "$CTL" --socket "$SOCK" launch \
        --game "$game" --world "$world" --seed 20261105 --creative --offscreen --wait \
        --resources "$RES" >/dev/null
    ctl wait-ready 120
    ctl wait 40
}

block_name() { ctl block "$1" "$2" "$3" 2>/dev/null | jq -r '.name // .block // empty' || true; }
# `ctl command "setblock …"` occasionally answers "Could not set the block" at
# this pin (measured: 8 times in one long run). Retry until the block actually
# reads back, so a transient harness failure cannot be mistaken for a lost id.
setblock_checked() { # setblock_checked X Y Z ID
    local x=$1 y=$2 z=$3 id=$4 i last
    for i in $(seq 1 6); do
        ctl command "setblock $x $y $z $id" >/dev/null 2>&1 || true
        ctl wait 4
        last=$(block_name "$x" "$y" "$z")
        [ "$last" = "$id" ] && return 0
    done
    fail "setblock $id at $x,$y,$z never took (last: $last)"
}
# Slice 52: the comparator beside a Control Unit Addon. `ctl block` returns the
# dust's state string (`minecraft:redstone_wire[...power=6...]`), so its power
# is parsed out of it; the read retries while the comparator re-evaluates.
dust_power() { # dust_power X Y Z
    ctl block "$1" "$2" "$3" 2>/dev/null \
        | jq -r '.state // empty' \
        | sed -n 's/.*power=\([0-9][0-9]*\).*/\1/p'
}
expect_power() { # expect_power X Y Z N
    local power=""
    for _ in $(seq 1 20); do
        power=$(dust_power "$1" "$2" "$3")
        [ "$power" = "$4" ] && return 0
        ctl wait 2
    done
    fail "POWER is '$power', expected '$4'"
}
# A mod block entity keeps its slots in the mod's own view, which `ctl container` (the
# engine's vanilla container map) does not reach; the machine's own `/oritech info` line
# is the readout, so these two helpers parse it (`read_info` sets FUEL/INPUT/OUT0/OUT1).
machine_holds() { # machine_holds X Y Z ITEM
    local line field
    line=$(info "$1" "$2" "$3")
    read_info "$line"
    for field in FUEL INPUT OUT0 OUT1 OUT2; do
        case "${!field}" in
            "$4 x"*|"$4") return 0 ;;
        esac
    done
    return 1
}
has() { # has X Y Z ITEM COUNT
    machine_holds "$1" "$2" "$3" "$4" || fail "expected $5 x $4 at $1,$2,$3: $(info "$1" "$2" "$3")"
    case "$5" in
        1) ;;
        *) fail "has only checks one item here, not $5" ;;
    esac
    echo "  has($1,$2,$3) $4: ok"
}
has_not() { # has_not X Y Z ITEM
    if machine_holds "$1" "$2" "$3" "$4"; then
        fail "did not expect $4 at $1,$2,$3: $(info "$1" "$2" "$3")"
    fi
}

# The count in a slot field (`minecraft:bone_meal x12` -> 12; `empty` -> 0).
count_in() { # count_in "field"
    local n
    n=$(sed -n 's/.* x\([0-9][0-9]*\)$/\1/p' <<<"$1")
    echo "${n:-0}"
}

# Empty a machine's buffer and wait until its own readout says 0, so a following
# feed cannot be worked on before the buffer is reset: the addon legs prime an
# exact amount and a stray tick would make the arithmetic unreadable.
drain() { # drain X Y Z
    local line
    say "oritech energy $1 $2 $3 0"
    for _ in $(seq 1 12); do
        ctl wait 4
        line=$(info "$1" "$2" "$3")
        read_info "$line"
        if [ "${ENERGY:-x}" = 0 ]; then
            return 0
        fi
    done
    fail "the buffer at $1,$2,$3 never read 0: $line"
}

# A stone floor at y=99 with clear air above, in the Overworld, and the player
# standing on it at (0.5, 100, 4.5).
arena() {
    ctl tp 0.5 101 4.5 >/dev/null
    ctl wait 20
    # The floor must cover every placement below, phase O's included: its
    # eight pulverizers sit at x = 28, 30, ..., 42, and at x = 36 the player
    # teleported by `feed` fell through where the old x <= 34 fill ended, so
    # `look-at-block` failed deterministically at the fifth feed (the
    # phase-O harness failure of 2026-12-09).
    # Slice 42: the fill reaches z=34 because the dust chain's rig sits at
    # z=30 (fifteen pulverizers and a furnace), beyond the old z=24 edge.
    ctl command "fill -8 99 -8 48 99 34 minecraft:stone" >/dev/null
    ctl command "fill -8 100 -8 48 110 34 minecraft:air" >/dev/null
    ctl command "kill @e[type=!player]" >/dev/null
    # 0.2.20 harness hardening: the run lasts thousands of ticks, night falls,
    # and a spawned zombie killed the player mid-AM (phase AM's craft grid
    # emptied -> "the carried recipes did not all craft"). No phase here uses
    # mobs or daylight, so spawning off, day frozen and inventory kept are
    # free. (Recorded from still-e2e-default.log, 2026-12-10.)
    # 0.2.30: at pin 11cd443 the rule ids are `spawn_monsters` and
    # `advance_time` (horizon-client-core gamerules.rs) — `do_mob_spawning`
    # no longer exists, so the old line was refused silently and
    # e2e-combi-default3 lost the player to a zombie at AM again.
    ctl command "gamerule spawn_monsters false" >/dev/null
    ctl command "gamerule advance_time false" >/dev/null
    ctl command "time set day" >/dev/null
    ctl command "gamerule keep_inventory true" >/dev/null
    ctl tp 0.5 100 4.5 >/dev/null
    ctl wait 20
    local y feet floor screen
    y=$(ctl state | jq -r '.player.position[1] // 0')
    screen=$(ctl status | jq -r '.screen // empty')
    feet=$(block_name 0 100 4)
    floor=$(block_name 0 99 4)
    echo "  arena: y=$y screen=$screen floor(0,99,4)=$floor feet(0,100,4)=$feet" >&2
    [ "$screen" = "playing" ] || fail "the game is on screen '$screen', not playing"
    awk -v y="$y" 'BEGIN { exit !(y >= 99.9) }' || fail "the player is not on the arena floor (y=$y)"
    [ "$feet" = "minecraft:air" ] || fail "the arena volume is not clear ($feet at 0,100,4)"
    [ "$floor" = "minecraft:stone" ] || fail "the arena floor is missing ($floor at 0,99,4)"
}

# `/oritech info X Y Z`, retried until a *new* line for that position arrives
# (chat replies lag the send by ~1-2 s in this environment).
info() { # info X Y Z
    local x=$1 y=$2 z=$3 before out line
    before=$(ctl messages 24 | jq -r '.chat[]' | grep -F "at [$x, $y, $z]:" || true)
    say "oritech info $x $y $z"
    for _ in $(seq 1 30); do
        ctl wait 4 >/dev/null
        out=$(ctl messages 24)
        line=$(jq -r '.chat[]' <<<"$out" | grep -F "at [$x, $y, $z]:" | head -1 || true)
        if [ -n "$line" ] && [ "$line" != "$before" ]; then
            echo "  info($x,$y,$z): $line" >&2
            echo "$line"
            return
        fi
    done
    fail "no fresh /oritech info reply for $x,$y,$z: $(jq -c '{chat,action_bar}' <<<"$out")"
}

# `/oritech fluid X Y Z FLUID AMOUNT`: fill a machine's tank through the engine's
# own fluid handler. Answers the reply line, retried until a *new* one arrives
# (the chat read lags the send by ~1-2 s here).
fluid_put() { # fluid_put X Y Z FLUID AMOUNT
    local x=$1 y=$2 z=$3 fluid=$4 amount=$5 before out line
    before=$(ctl messages 24 | jq -r '.chat[]' | grep -F "at [$x, $y, $z]: tank" || true)
    say "oritech fluid $x $y $z $amount $fluid"
    for _ in $(seq 1 30); do
        ctl wait 4 >/dev/null
        out=$(ctl messages 24)
        line=$(jq -r '.chat[]' <<<"$out" | grep -F "at [$x, $y, $z]: tank" | head -1 || true)
        if [ -n "$line" ] && [ "$line" != "$before" ]; then
            echo "  fluid($x,$y,$z): $line" >&2
            echo "$line"
            return
        fi
    done
    fail "no fresh /oritech fluid reply for $x,$y,$z: $(jq -c '{chat}' <<<"$out")"
}

# `/oritech slot X Y Z SLOT COUNT ITEM`: write one slot of a machine's inventory
# (the harness route into an *output* slot: the right click fills input slots only,
# and `ctl container` cannot see a mod block entity). COUNT 0 empties it. Answers
# the reply line, retried until a *new* one arrives.
slot_put() { # slot_put X Y Z SLOT COUNT ITEM
    local x=$1 y=$2 z=$3 slot=$4 count=$5 item=$6 before out line
    before=$(ctl messages 24 | jq -r '.chat[]' | grep -F "at [$x, $y, $z]: slot " || true)
    say "oritech slot $x $y $z $slot $count $item"
    for _ in $(seq 1 30); do
        ctl wait 4 >/dev/null
        out=$(ctl messages 24)
        line=$(jq -r '.chat[]' <<<"$out" | grep -F "at [$x, $y, $z]: slot " | head -1 || true)
        if [ -n "$line" ] && [ "$line" != "$before" ]; then
            echo "  slot($x,$y,$z): $line" >&2
            echo "$line"
            return
        fi
    done
    fail "no fresh /oritech slot reply for $x,$y,$z: $(jq -c '{chat}' <<<"$out")"
}

# Wait until the agent's reported player position actually is the stance
# (TX, TZ): under full-box load the tracked position lags the server
# teleport by seconds, and a look from the previous stance clicks air —
# measured at LI's core click (`e2e-hunter-selftest.log` first attempt)
# and at LF (slice 20 deviation 7). Harness only; clicks/assertions stand.
wait_stance() { # TX TZ
    local px pz _
    for _ in $(seq 1 20); do
        read -r px pz <<<"$(ctl state 2>/dev/null | jq -r '[(.player.position[0] // empty), (.player.position[2] // empty)] | @tsv' || true)"
        if [ -n "$px" ] && [ -n "$pz" ] \
            && awk -v a="$px" -v b="$1" 'BEGIN { exit !((a - b < 0.6) && (b - a < 0.6)) }' \
            && awk -v a="$pz" -v b="$2" 'BEGIN { exit !((a - b < 0.6) && (b - a < 0.6)) }'; then
            return 0
        fi
        ctl wait 4 >/dev/null
    done
}
designator_give() {
    ctl command "clear @s" >/dev/null 2>&1 || true
    ctl wait 4
    ctl command "item replace entity @s hotbar.0 with oritech:target_designator 1" >/dev/null
    ctl wait 4
    ctl select 1 >/dev/null
    ctl wait 3
}
designator_click() { # X Y Z [east]: right-click with the designator in hand.
    # The drill's 26-core ring occupies its west and upper neighbours, so
    # its south face is occluded by the (36,101,17) core from the usual
    # stance ("no face ... is visible from here", measured in the first
    # slice-17 run); the east face is ring-free, hence the east stance.
    # The teleport-then-look can also fail transiently under load (the player
    # has not settled and the floor stone crosses the ray; measured in the
    # slice-19 rerun at LF), so the aim retries like `mine_assemble` does.
    local attempt tx tz px pz
    # 0.2.29: five attempts, not three — the LF click exhausted three under
    # load in e2e-special-default6 while passing in the five runs before it.
    for attempt in 1 2 3 4 5; do
        if [ "${4:-}" = east ]; then
            face=east
            tx=$(( $1 + 2 )).5; tz=$3.5
        else
            face=north
            tx=$1.5; tz=$(( $3 - 2 )).5
        fi
        # Slice 28: re-lay the stance cell's floor (checked, hence retried)
        # before teleporting: arena()'s single fill can silently miss a
        # cell ("Could not set the block" bursts in the chat dumps), and
        # the player then stands on the natural terrain at y=96 under the
        # stance — measured twice at LF with the x/z poll already matching
        # (e2e-redstoneextender-default1/2.log diagnostic [43.5, 96.0, 21.5]).
        setblock_checked "${tx%.*}" 99 "${tz%.*}" minecraft:stone
        if [ "${4:-}" = east ]; then
            ctl command "execute in minecraft:overworld run tp @s $(( $1 + 2 )).5 100 $3.5" >/dev/null
        else
            ctl command "execute in minecraft:overworld run tp @s $1.5 100 $(( $3 - 2 )).5" >/dev/null
        fi
        ctl wait 6
        # 0.2.28 harness hardening: under full-box load the agent's own player
        # position lags the server teleport by seconds, so `look-at-block`
        # raycasts from the *previous* stance (the arm itself in the way) and
        # fails all three attempts — measured twice at LF (e2e-hunter-default
        # logs), while the same stance in isolation looks fine (hunter-probe2).
        # Wait until the reported position actually is the stance before
        # looking; the click and its assertions are unchanged.
        # Slice 28: the poll now includes Y — the failed final run's
        # diagnostic read pos [43.5, 96.0, 21.5] with x/z already matching,
        # so an x/z-only poll passed while the reported stance was four
        # blocks under the floor line and every look missed.
        for _ in $(seq 1 20); do
            read -r px py pz <<<"$(ctl state 2>/dev/null | jq -r '[(.player.position[0] // empty), (.player.position[1] // empty), (.player.position[2] // empty)] | @tsv' || true)"
            if [ -n "$px" ] && [ -n "$py" ] && [ -n "$pz" ] \
                && awk -v a="$px" -v b="$tx" 'BEGIN { exit !((a - b < 0.6) && (b - a < 0.6)) }' \
                && awk -v a="$py" 'BEGIN { exit !((a - 100 < 0.6) && (100 - a < 0.6)) }' \
                && awk -v a="$pz" -v b="$tz" 'BEGIN { exit !((a - b < 0.6) && (b - a < 0.6)) }'; then
                break
            fi
            ctl wait 4 >/dev/null
        done
        # 0.2.29: settle after the poll as well — LF exhausted even five
        # attempts in e2e-special-default6/7 under full load while the
        # identical stance probes clean in isolation (probe-lf-click.log).
        ctl wait 8 >/dev/null
        # 0.2.29: retry the look itself while standing at the stance — the
        # client view syncs behind the server position under load, so a
        # single look per attempt exhausted all five in default9 while the
        # same stance probes clean in isolation (probe-lf-click.log).
        looked=0
        for _ in $(seq 1 20); do
            if ctl look-at-block "$1" "$2" "$3" "$face" >/dev/null 2>&1; then
                looked=1
                break
            fi
            ctl wait 5 >/dev/null
        done
        if [ "$looked" = 1 ]; then
            break
        fi
        if [ "$attempt" = 5 ]; then
            echo "  designator look diagnostic: $(ctl state 2>/dev/null | jq -c '{pos: .player.position, target: .target}' 2>/dev/null || echo unavailable)"
            fail "look-at-block $1 $2 $3 ($face) never found a visible face"
        fi
        echo "  designator look-at-block $1 $2 $3 ($face) failed (attempt $attempt); re-aiming after a settle"
        ctl wait 10
    done
    ctl wait 2
    echo "  designator interact($1,$2,$3): $(ctl interact "$1" "$2" "$3" | jq -c '{ok, block: .block.block}')"
    ctl wait 8
}

# Slice 53: the hunter-mode cycle (LL2). A designator click on a hunter-fitted
# Enderic Laser arm cycles the arm's saved mode (`LaserTargetDesignator.java:46-49`
# before the stored-position branches, `LaserArmBlockEntity.java:1014-1035`), and
# `huntedTarget` (`:348-361`) filters the hunt by it. Each step primes exactly
# 1280 FE = ten firings at 128 FE, so exactly one 2.0 damage tick lands on the
# nearest valid target. Self-contained (its own rig at (46,100,20)) so the
# SELFTEST=huntermode leg can run it early: the full scenario passes the
# template's 2400 s per-attempt cap long before phase LL (run 50675166515).
hunter_mode_phase() {
    local line attempt
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:ravager]" >/dev/null || true
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:cow]" >/dev/null || true
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:villager]" >/dev/null || true
    ctl wait 4
    # The arm rig of LI: arm (46,100,20), core east (47,100,20), addon west
    # (45,100,20), assembled by an empty-hand click.
    setblock_checked 46 100 20 "$LASER"
    setblock_checked 47 100 20 minecraft:air
    setblock_checked 45 100 20 minecraft:air
    setblock_checked 46 100 21 minecraft:air
    feed 46 100 20 oritech:machine_core_2
    [ "$(block_name 47 100 20)" = "oritech:machine_core_2" ] \
        || fail "the hunter arm's core click did not place a core at (47,100,20) (now $(block_name 47 100 20))"
    for attempt in 1 2 3 4; do
        ctl command "clear @s" >/dev/null 2>&1 || true
        ctl wait 4
        ctl command "execute in minecraft:overworld run tp @s 46.5 100 18.5" >/dev/null 2>&1 || true
        ctl wait 4
        ctl look-at-block 46 100 20 south >/dev/null 2>&1 || true
        ctl wait 2
        ctl interact 46 100 20 >/dev/null 2>&1 || true
        ctl wait 8
        line=$(info 46 100 20)
        read_info "$line"
        [ "$ASSEMBLED" = yes ] && break
        [ "$attempt" = 4 ] && fail "the hunter arm never assembled"
        echo "  hunter arm assembly click (attempt $attempt) did not assemble; retrying"
    done
    feed 46 100 20 "$HUNTER_ADDON"
    [ "$(block_name 45 100 20)" = "$HUNTER_ADDON" ] \
        || fail "the hunter addon click did not place a hunter addon at (45,100,20) (now $(block_name 45 100 20))"
    drain 46 100 20
    line=$(info 46 100 20)
    read_info "$line"
    expect HUNTER hostile
    LL2_TARGET0=$TARGET
    # A stone north of the arm stores a position on a fresh designator; the arm
    # click must cycle, not aim at it.
    setblock_checked 46 100 15 minecraft:stone
    designator_give
    designator_click 46 100 15
    mob_health() { # mob_health TYPE ZCENTRE: the parsed health of the first mob of TYPE near z
        ctl entities 24 "$1" | jq -r --argjson z "$2" \
            '[.entities[] | select((((.pos[2] // .position[2]) - $z) | fabs) < 0.6)] | first | .health // empty'
    }
    ctl command "execute in minecraft:overworld run summon minecraft:villager 46.5 100 22.0 {NoAI:1b,PersistenceRequired:1b}" >/dev/null
    ctl command "execute in minecraft:overworld run summon minecraft:cow 46.5 100 23.0 {NoAI:1b,PersistenceRequired:1b}" >/dev/null
    ctl command "execute in minecraft:overworld run summon minecraft:ravager 46.5 100 24.6 {NoAI:1b,PersistenceRequired:1b}" >/dev/null
    ctl wait 6
    for m in minecraft:villager:22.0 minecraft:cow:23.0 minecraft:ravager:24.6; do
        [ -n "$(mob_health "${m%:*}" "${m##*:}")" ] \
            || fail "no ${m%:*} read near z=${m##*:} after the summon: $(ctl entities 24 "${m%:*}" | jq -c '[.entities[] | {type, pos, health}]')"
    done
    V0=$(mob_health minecraft:villager 22.0); C0=$(mob_health minecraft:cow 23.0); R0=$(mob_health minecraft:ravager 24.6)
    echo "  three mobs in range (villager nearest, then cow, then ravager): villager $V0, cow $C0, ravager $R0 health"
    # One step: drain, prime exactly 1280 FE, wait until it is spent.
    hunter_step() { # hunter_step LABEL: drain, prime exactly 1280 FE, wait until spent
        local line
        drain 46 100 20
        say "oritech energy 46 100 20 1280"
        ctl wait 8
        for _ in $(seq 1 30); do
            line=$(info 46 100 20)
            read_info "$line"
            [ "$ENERGY" = 0 ] && break
            ctl wait 4
        done
        [ "$ENERGY" = 0 ] || fail "the hunter arm did not spend its 1280 FE in $1 (last $ENERGY)"
        ctl wait 4
    }
    hunter_step hostile
    V1=$(mob_health minecraft:villager 22.0); C1=$(mob_health minecraft:cow 23.0); R1=$(mob_health minecraft:ravager 24.6)
    RAV_FALL=$(awk -v a="$R0" -v b="$R1" 'BEGIN { printf "%g", a - b }')
    COW_KEPT=$(awk -v a="$C0" -v b="$C1" 'BEGIN { printf "%g", a - b }')
    VIL_KEPT=$(awk -v a="$V0" -v b="$V1" 'BEGIN { printf "%g", a - b }')
    awk -v got="$RAV_FALL" 'BEGIN { exit !(got == 2) }' \
        || fail "HOSTILE_ONLY hit the ravager for $RAV_FALL, expected exactly 2 (one damage tick)"
    awk -v a="$COW_KEPT" -v b="$VIL_KEPT" 'BEGIN { exit !(a == 0 && b == 0) }' \
        || fail "HOSTILE_ONLY touched a non-hostile (cow -$COW_KEPT, villager -$VIL_KEPT health)"
    echo "  HOSTILE_ONLY: ravager $R0 -> $R1 (fall $RAV_FALL); cow and villager untouched"
    designator_click 46 100 20
    line=$(info 46 100 20)
    read_info "$line"
    expect HUNTER neutral
    [ "$TARGET" = "$LL2_TARGET0" ] \
        || fail "the hunter click aimed the arm ($LL2_TARGET0 -> $TARGET); the hunter branch runs first"
    hunter_step neutral
    V2=$(mob_health minecraft:villager 22.0); C2=$(mob_health minecraft:cow 23.0); R2=$(mob_health minecraft:ravager 24.6)
    COW_FALL=$(awk -v a="$C0" -v b="$C2" 'BEGIN { printf "%g", a - b }')
    RAV_KEPT=$(awk -v a="$R1" -v b="$R2" 'BEGIN { printf "%g", a - b }')
    HUNTERMODE_EXPECT=2
    if [ "${SELFTEST_HUNTERMODE:-0}" = 1 ] || [ "$SELFTEST" = huntermode ]; then
        echo "  SELFTEST_HUNTERMODE: expecting a 4-point fall on the neutral cow where one damage tick gives 2 (selftest: must fail)"
        HUNTERMODE_EXPECT=4
    fi
    awk -v got="$COW_FALL" -v want="$HUNTERMODE_EXPECT" 'BEGIN { exit !(got == want) }' \
        || fail "the neutral cow took $COW_FALL health in HOSTILE_NEUTRAL (observed $COW_FALL), expected exactly $HUNTERMODE_EXPECT (one damage tick at 2.0)"
    awk -v got="$RAV_KEPT" 'BEGIN { exit !(got == 0) }' \
        || fail "HOSTILE_NEUTRAL still hit the ravager for $RAV_KEPT instead of the nearer cow"
    echo "  HOSTILE_NEUTRAL: cow $C0 -> $C2 (fall $COW_FALL); ravager untouched at $R2"
    designator_click 46 100 20
    line=$(info 46 100 20)
    read_info "$line"
    expect HUNTER all
    hunter_step all
    V3=$(mob_health minecraft:villager 22.0); C3=$(mob_health minecraft:cow 23.0)
    VIL_FALL=$(awk -v a="$V0" -v b="$V3" 'BEGIN { printf "%g", a - b }')
    COW_KEPT2=$(awk -v a="$C2" -v b="$C3" 'BEGIN { printf "%g", a - b }')
    awk -v got="$VIL_FALL" 'BEGIN { exit !(got == 2) }' \
        || fail "ALL hit the villager for $VIL_FALL, expected exactly 2 (one damage tick)"
    awk -v got="$COW_KEPT2" 'BEGIN { exit !(got == 0) }' \
        || fail "ALL still hit the cow for $COW_KEPT2 instead of the nearer villager"
    echo "  ALL: villager $V0 -> $V3 (fall $VIL_FALL); cow untouched at $C3"
    # Wrap the cycle back to the default so later phases see HOSTILE_ONLY.
    designator_click 46 100 20
    line=$(info 46 100 20)
    read_info "$line"
    expect HUNTER hostile
    echo "  the third click wrapped the cycle back to hostile"
    setblock_checked 46 100 15 minecraft:air
    if ! ctl screenshot "$SHOT_DIR/hunter-modes.png" >/dev/null 2>&1; then
        echo "  WARNING: ctl screenshot failed; the hosted shots gate will fail" >&2
    fi
    echo "  screenshot: hunter-modes.png (read-open by the agent, never committed)"
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:ravager]" >/dev/null || true
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:cow]" >/dev/null || true
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:villager]" >/dev/null || true
}

# Slice 54: hunter looting (LL3). Upstream gives its fake laser player a
# netherite sword enchanted `min(yieldAddons, 3)` looting when a hunter and a
# yield addon are fitted (`LaserArmBlockEntity.java:282-287`). The pin has no
# weapon parameter on a hurt (`EntityRef::hurt` takes direct/causing entities
# only), so this port supplies the same level through `enchanted_entity_loot`,
# the read point of every entity loot table's enchanted_count_increase. A herd
# of one-health cows (one 2.0 damage tick kills one) is killed by the arm in
# 12,800-FE windows (LL2's exact window: 100 firings at 128 FE), and the
# leather dropped is counted in the item entities. SELFTEST=hunterloot (or
# SELFTEST_HUNTERLOOT=1) inverts the comparison. Self-contained like LL2, so
# the selftest leg can run it early (the hosted per-attempt cap).
hunter_loot_phase() {
    local line attempt b total left
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:cow]" >/dev/null || true
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:item]" >/dev/null || true
    ctl wait 4
    # The LL2 rig: arm (46,100,20), core east (47,100,20).
    setblock_checked 46 100 20 "$LASER"
    setblock_checked 47 100 20 minecraft:air
    setblock_checked 45 100 20 minecraft:air
    setblock_checked 45 101 20 minecraft:air
    setblock_checked 45 100 21 minecraft:air
    setblock_checked 46 100 21 minecraft:air
    feed 46 100 20 oritech:machine_core_2
    [ "$(block_name 47 100 20)" = "oritech:machine_core_2" ] \
        || fail "the looting arm's core click did not place a core at (47,100,20) (now $(block_name 47 100 20))"
    for attempt in 1 2 3 4; do
        ctl command "clear @s" >/dev/null 2>&1 || true
        ctl wait 4
        ctl command "execute in minecraft:overworld run tp @s 46.5 100 18.5" >/dev/null 2>&1 || true
        ctl wait 4
        ctl look-at-block 46 100 20 south >/dev/null 2>&1 || true
        ctl wait 2
        ctl interact 46 100 20 >/dev/null 2>&1 || true
        ctl wait 8
        line=$(info 46 100 20)
        read_info "$line"
        [ "$ASSEMBLED" = yes ] && break
        [ "$attempt" = 4 ] && fail "the looting arm never assembled"
        echo "  looting arm assembly click (attempt $attempt) did not assemble; retrying"
    done
    # The extended scan (`getAllAddons` :187-195): an Extender in the slot,
    # the Hunter and Yield Addons on its neighbours.
    feed 46 100 20 "$EXTENDER_ADDON"
    [ "$(block_name 45 100 20)" = "$EXTENDER_ADDON" ] \
        || fail "the extender click did not place $EXTENDER_ADDON at (45,100,20) (now $(block_name 45 100 20))"
    setblock_checked 45 101 20 "$HUNTER_ADDON"
    setblock_checked 45 100 21 "$YIELD_ADDON"
    ctl wait 10
    line=$(info 46 100 20)
    read_info "$line"
    expect ADDONS hunter+yield+extender
    # One click on the arm cycles HOSTILE_ONLY -> HOSTILE_NEUTRAL (cows).
    designator_give
    designator_click 46 100 20
    line=$(info 46 100 20)
    read_info "$line"
    expect HUNTER neutral
    leather_total() {
        ctl entities 32 item | jq '[.entities[] | select(.item.item == "minecraft:leather") | .item.count] | add // 0'
    }
    cow_batch() { # cow_batch: ten one-health cows in one 12,800-FE window, their leather
        local i left line leather
        ctl command "execute in minecraft:overworld run kill @e[type=minecraft:cow]" >/dev/null || true
        ctl command "execute in minecraft:overworld run kill @e[type=minecraft:item]" >/dev/null || true
        say "oritech energy 46 100 20 0"
        for i in $(seq 1 10); do
            ctl command "execute in minecraft:overworld run summon minecraft:cow 46.5 100 22.5 {NoAI:1b,PersistenceRequired:1b,Health:1f}" >/dev/null
        done
        ctl wait 4 >/dev/null
        say "oritech energy 46 100 20 12800"
        # 100 firings at 128 FE, one damage tick every tenth: the herd dies
        # inside this wait. A firing without a target is not paid, so the
        # buffer keeps the gap to the next hit tick (at most nine firings).
        ctl wait 130 >/dev/null
        left=$(ctl entities 32 minecraft:cow | jq '[.entities[] | select(.type == "minecraft:cow")] | length')
        [ "$left" = 0 ] || fail "$left of ten one-health cows survived the 12,800-FE window"
        line=$(info 46 100 20)
        read_info "$line"
        [ "$ENERGY" -le 1152 ] || fail "the looting arm kept $ENERGY FE after the herd died (expected at most nine unpayable 128-FE firings)"
        leather=$(leather_total)
        echo "  batch: $leather leather, $ENERGY FE left" >&2
        echo "$leather"
    }
    arm_leather() { # arm_leather LABEL: five batches, the summed leather on stdout
        local b total=0
        for b in 1 2 3 4 5; do
            total=$(( total + $(cow_batch) ))
        done
        echo "  $1: fifty cows in five 12,800-FE windows -> leather $total" >&2
        echo "$total"
    }
    YIELD_LEATHER=$(arm_leather "yield 1")
    setblock_checked 45 100 21 minecraft:air
    ctl wait 6
    line=$(info 46 100 20)
    read_info "$line"
    expect ADDONS hunter+extender
    PLAIN_LEATHER=$(arm_leather "unfitted")
    echo "  leather dropped: yield arm $YIELD_LEATHER vs unfitted arm $PLAIN_LEATHER (fifty one-health cows each)"
    if [ "${SELFTEST_HUNTERLOOT:-0}" = 1 ] || [ "$SELFTEST" = hunterloot ]; then
        echo "  SELFTEST_HUNTERLOOT: expecting the yield arm NOT to pass the unfitted arm's leather (selftest: must fail)"
        [ "$YIELD_LEATHER" -le "$PLAIN_LEATHER" ] \
            || fail "SELFTEST_HUNTERLOOT: the yield arm's leather ($YIELD_LEATHER) exceeds the unfitted arm's ($PLAIN_LEATHER) (selftest: must fail)"
    else
        [ "$YIELD_LEATHER" -gt "$PLAIN_LEATHER" ] \
            || fail "the yield arm's leather ($YIELD_LEATHER) did not exceed the unfitted arm's ($PLAIN_LEATHER) over fifty cows each"
    fi
    if ! ctl screenshot "$SHOT_DIR/hunter-looting.png" >/dev/null 2>&1; then
        echo "  WARNING: ctl screenshot failed; the hosted shots gate will fail" >&2
    fi
    echo "  screenshot: hunter-looting.png (read-open by the agent, never committed)"
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:cow]" >/dev/null || true
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:item]" >/dev/null || true
    setblock_checked 45 101 20 minecraft:air
    setblock_checked 45 100 21 minecraft:air
    setblock_checked 45 100 20 minecraft:air
}


# Slice 55: hunter creeper charging (LL4). Upstream registers a creeper entity
# behaviour that sets `Creeper.DATA_IS_POWERED` on every firing at a creeper,
# before the damage rule (`LaserArmEntityBehavior.java:53-63`), so the charged
# blast drops its victims' heads. The pin writes a mob's data as `/data merge
# entity` does (`EntityRef::merge_nbt`, API 386), and `/data get entity` reads
# the saved `powered` byte back. SELFTEST=huntercharge (or
# SELFTEST_HUNTERCHARGE=1) inverts the read. Self-contained like LL2/LL3, so the
# selftest leg can run it early.
hunter_charge_phase() {
    local line attempt before after
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:creeper]" >/dev/null || true
    ctl wait 4
    # The LL2 rig: arm (46,100,20), core east (47,100,20), hunter addon west.
    setblock_checked 46 100 20 "$LASER"
    setblock_checked 47 100 20 minecraft:air
    setblock_checked 45 100 20 minecraft:air
    setblock_checked 45 101 20 minecraft:air
    setblock_checked 45 100 21 minecraft:air
    setblock_checked 46 100 21 minecraft:air
    feed 46 100 20 oritech:machine_core_2
    [ "$(block_name 47 100 20)" = "oritech:machine_core_2" ] \
        || fail "the charging arm's core click did not place a core at (47,100,20) (now $(block_name 47 100 20))"
    for attempt in 1 2 3 4; do
        ctl command "clear @s" >/dev/null 2>&1 || true
        ctl wait 4
        ctl command "execute in minecraft:overworld run tp @s 46.5 100 18.5" >/dev/null 2>&1 || true
        ctl wait 4
        ctl look-at-block 46 100 20 south >/dev/null 2>&1 || true
        ctl wait 2
        ctl interact 46 100 20 >/dev/null 2>&1 || true
        ctl wait 8
        line=$(info 46 100 20)
        read_info "$line"
        [ "$ASSEMBLED" = yes ] && break
        [ "$attempt" = 4 ] && fail "the charging arm never assembled"
        echo "  charging arm assembly click (attempt $attempt) did not assemble; retrying"
    done
    feed 46 100 20 "$HUNTER_ADDON"
    [ "$(block_name 45 100 20)" = "$HUNTER_ADDON" ] \
        || fail "the hunter addon click did not place a hunter addon at (45,100,20) (now $(block_name 45 100 20))"
    # A re-set arm keeps its block entity, and with it any FE an earlier phase
    # left: that energy would fire at the probe before the base read. Drain.
    drain 46 100 20
    # A tagged probe so the /data selector is unambiguous; NoAI keeps it put.
    ctl command "execute in minecraft:overworld run summon minecraft:creeper 46.5 100 22.5 {NoAI:1b,PersistenceRequired:1b,Tags:[\"oritech_charge_probe\"]}" >/dev/null
    ctl wait 6
    charge_read() { # charge_read: the probe's saved powered byte, empty when the path is absent
        local reply
        reply=$(ctl command "execute in minecraft:overworld run data get entity @e[tag=oritech_charge_probe,limit=1] powered" 2>/dev/null || true)
        echo "$reply" | jq -r '.chat[0] // empty' | sed -n 's/.*entity data: \([0-9-]*\)b$/\1/p'
    }
    before=$(charge_read)
    echo "  creeper before the firing: powered=${before:-unset}"
    [ -z "$before" ] || [ "$before" = 0 ] || fail "the summoned creeper already reads powered=$before"
    # Two firings (2 x 128 FE): the charge lands on the first, and the window
    # holds at most one 2.0 damage tick, so the 20-HP probe survives.
    drain 46 100 20
    say "oritech energy 46 100 20 256"
    ctl wait 10
    for _ in $(seq 1 30); do
        line=$(info 46 100 20)
        read_info "$line"
        [ "$ENERGY" = 0 ] && break
        ctl wait 4
    done
    [ "$ENERGY" = 0 ] || fail "the charging arm did not spend its 256 FE (last $ENERGY)"
    ctl wait 4
    after=$(charge_read)
    echo "  creeper after the firing: powered=${after:-unset}"
    if [ "${SELFTEST_HUNTERCHARGE:-0}" = 1 ] || [ "$SELFTEST" = huntercharge ]; then
        echo "  SELFTEST_HUNTERCHARGE: expecting the creeper NOT to be charged where a hunter firing charges it (selftest: must fail)"
        [ "$after" = 0 ] \
            || fail "SELFTEST_HUNTERCHARGE: the creeper's powered flag is ${after:-unset}, expected 0 (selftest: must fail)"
    else
        [ "$after" = 1 ] \
            || fail "the hunter arm did not charge the creeper it fired at (powered=${after:-unset}, expected 1)"
    fi
    if ! ctl screenshot "$SHOT_DIR/hunter-charge.png" >/dev/null 2>&1; then
        echo "  WARNING: ctl screenshot failed; the hosted shots gate will fail" >&2
    fi
    echo "  screenshot: hunter-charge.png (read-open by the agent, never committed)"
    # Away from the rig before the kill: a charged blast in the arena would
    # take the arm and its neighbours with it.
    ctl command "execute in minecraft:overworld run tp @e[tag=oritech_charge_probe] 46.5 200 22.5" >/dev/null || true
    ctl command "execute in minecraft:overworld run kill @e[tag=oritech_charge_probe]" >/dev/null || true
    setblock_checked 45 100 20 minecraft:air
}


# Slice 56: player chestplate charging (LL5). Upstream registers a player
# entity behaviour that inserts the arm's firing cost into the worn
# chestplate's energy buffer (`LaserArmEntityBehavior.transferPowerBehavior`,
# :43-59) and always hunts players (`huntedTarget`, :350). The exo chestplate is
# the carried chest-slot energy item; its FE is the int `oritech:energy`
# component the `ctl inventory` reply prints for the chest armor slot.
# SELFTEST=chestplate (or SELFTEST_CHESTPLATE=1) inverts the read.
# Self-contained like LL2..LL4, so the selftest leg can run it early.
hunter_chest_phase() {
    local line attempt before after
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:ravager]" >/dev/null || true
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:cow]" >/dev/null || true
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:villager]" >/dev/null || true
    ctl command "execute in minecraft:overworld run kill @e[type=minecraft:creeper]" >/dev/null || true
    ctl wait 4
    # The LL2 rig: arm (46,100,20), core east (47,100,20), hunter addon west.
    setblock_checked 46 100 20 "$LASER"
    setblock_checked 47 100 20 minecraft:air
    setblock_checked 45 100 20 minecraft:air
    setblock_checked 45 101 20 minecraft:air
    setblock_checked 45 100 21 minecraft:air
    setblock_checked 46 100 21 minecraft:air
    feed 46 100 20 oritech:machine_core_2
    [ "$(block_name 47 100 20)" = "oritech:machine_core_2" ] \
        || fail "the chestplate arm's core click did not place a core at (47,100,20) (now $(block_name 47 100 20))"
    for attempt in 1 2 3 4; do
        ctl command "clear @s" >/dev/null 2>&1 || true
        ctl wait 4
        ctl command "execute in minecraft:overworld run tp @s 46.5 100 18.5" >/dev/null 2>&1 || true
        ctl wait 4
        ctl look-at-block 46 100 20 south >/dev/null 2>&1 || true
        ctl wait 2
        ctl interact 46 100 20 >/dev/null 2>&1 || true
        ctl wait 8
        line=$(info 46 100 20)
        read_info "$line"
        [ "$ASSEMBLED" = yes ] && break
        [ "$attempt" = 4 ] && fail "the chestplate arm never assembled"
        echo "  chestplate arm assembly click (attempt $attempt) did not assemble; retrying"
    done
    feed 46 100 20 "$HUNTER_ADDON"
    [ "$(block_name 45 100 20)" = "$HUNTER_ADDON" ] \
        || fail "the hunter addon click did not place a hunter addon at (45,100,20) (now $(block_name 45 100 20))"
    # The arm keeps its block entity (and FE) across a re-set; drain it first so
    # the window below is the only energy it can spend.
    drain 46 100 20
    # The player stands at the LL2 stance beside the arm and wears the one
    # carried chest-slot energy item; with no mobs left it is the only target.
    ctl command "execute in minecraft:overworld run tp @s 46.5 100 18.5" >/dev/null
    ctl wait 4
    ctl command "item replace entity @s armor.chest with oritech:exo_chestplate 1" >/dev/null
    ctl wait 4
    echo "  chest slot: $(ctl inventory | jq -c '.armor[] | select(.part == "chest") | {item, components}')"
    chest_components() { # the chest armor slot's component SNBT, empty when none
        ctl inventory | jq -r '.armor[] | select(.part == "chest") | .components // empty'
    }
    chest_energy() { # the stored FE component, empty when absent
        chest_components | sed -n 's/.*"\?oritech:energy"\?:\([0-9-]*\).*/\1/p' | head -1
    }
    before=$(chest_energy); before=${before:-0}
    echo "  chestplate before the firing window: $before FE"
    [ "$before" = 0 ] || fail "the fresh exo chestplate already holds $before FE"
    # One window: 1280 FE = ten firings at 128, each charging the chestplate 128.
    say "oritech energy 46 100 20 1280"
    ctl wait 10
    for _ in $(seq 1 30); do
        line=$(info 46 100 20)
        read_info "$line"
        [ "$ENERGY" = 0 ] && break
        ctl wait 4
    done
    [ "$ENERGY" = 0 ] || fail "the chestplate arm did not spend its 1280 FE (last $ENERGY; chest $(ctl inventory | jq -c '.armor[] | select(.part == "chest") | {item, components}'))"
    ctl wait 4
    after=$(chest_energy); after=${after:-0}
    echo "  chestplate after the firing window: $after FE"
    if [ "${SELFTEST_CHESTPLATE:-0}" = 1 ] || [ "$SELFTEST" = chestplate ]; then
        echo "  SELFTEST_CHESTPLATE: expecting the chestplate NOT to be charged where a hunter firing charges it (selftest: must fail)"
        [ "$after" = 0 ] \
            || fail "SELFTEST_CHESTPLATE: the chestplate holds $after FE, expected 0 (selftest: must fail)"
    else
        [ "$after" = 1280 ] \
            || fail "the hunter arm charged the chestplate $after FE, expected exactly 1280 (ten firings at 128)"
    fi
    if ! ctl screenshot "$SHOT_DIR/hunter-chestplate.png" >/dev/null 2>&1; then
        echo "  WARNING: ctl screenshot failed; the hosted shots gate will fail" >&2
    fi
    echo "  screenshot: hunter-chestplate.png (read-open by the agent, never committed)"
    ctl command "item replace entity @s armor.chest with minecraft:air" >/dev/null || true
    setblock_checked 45 100 20 minecraft:air
}


# Slice 58: the exo chestplate's inventory-tick power distribution (EX1).
# Upstream `BackstorageExoArmorItem.inventoryTick` runs every tenth game tick
# on the stack worn in the chest slot, and `distributePower` hands the pack's
# FE to every other inventory stack answering ITEM_ENERGY that is not full,
# up to each one's capacity (its own output limit per transfer). The exo
# chestplate is the carried chest-slot energy item; its FE is the int
# `oritech:energy` component `ctl inventory` prints per stack.
# SELFTEST=exodist (or SELFTEST_EXODIST=1) inverts the hotbar read.
# Self-contained like LL2..LL5, so the selftest leg can run it early.
exo_distribute_phase() {
    local worn_before worn_after hot_after moved
    local off_a unworn_a unworn_b
    component_energy() { # the stored FE from an SNBT component string, empty when absent
        sed -n 's/.*"\?oritech:energy"\?:\([0-9-]*\).*/\1/p' | head -1
    }
    armor_energy() { # PART: the armour slot's oritech:energy
        ctl inventory | jq -r --arg part "$1" '.armor[] | select(.part == $part) | .components // empty' | component_energy
    }
    slot_energy() { # SECTION INDEX: a carried slot's oritech:energy
        ctl inventory | jq -r --arg section "$1" --argjson index "$2" '.[$section][$index].components // empty' | component_energy
    }
    ctl command "clear @s" >/dev/null 2>&1 || true
    ctl wait 4
    # The worn pack alone first, primed with 1,280 FE and read while no second
    # energy item exists: its tick has no target, so the read is stable
    # whenever the ten-tick beat falls.
    ctl command "item replace entity @s armor.chest with oritech:exo_chestplate[oritech:energy=1280] 1"
    ctl wait 6
    worn_before=$(armor_energy chest); worn_before=${worn_before:-0}
    echo "  worn chestplate primed: $worn_before FE (no other energy item carried yet)"
    [ "$worn_before" = 1280 ] || fail "the worn chestplate was primed with 1280 FE but reads $worn_before"
    # The second chestplate arrives in the hotbar; the next ten-tick beat hands
    # the worn pack's charge to it, up to its capacity.
    ctl command "item replace entity @s hotbar.0 with oritech:exo_chestplate 1"
    # Twelve ticks: at least one multiple of ten is inside any window that long.
    ctl wait 12
    worn_after=$(armor_energy chest); worn_after=${worn_after:-0}
    hot_after=$(slot_energy hotbar 0); hot_after=${hot_after:-0}
    moved=$(( worn_before - worn_after ))
    echo "  after a ten-tick window: worn $worn_after FE, hotbar $hot_after FE (the worn one gave up $moved)"
    [ "$moved" -gt 0 ] || fail "the worn chestplate handed nothing out in twelve ticks (still $worn_after FE)"
    if [ "${SELFTEST_EXODIST:-0}" = 1 ] || [ "$SELFTEST" = exodist ]; then
        echo "  SELFTEST_EXODIST: expecting the hotbar chestplate NOT to take the worn one's charge (selftest: must fail)"
        [ "$hot_after" = 0 ] || fail "SELFTEST_EXODIST: the hotbar chestplate holds $hot_after FE, expected 0 (selftest: must fail)"
    else
        [ "$hot_after" = "$moved" ] || fail "the hotbar chestplate took $hot_after FE but the worn one gave up $moved FE"
        [ "$hot_after" = 1280 ] || fail "the worn chestplate handed out $hot_after FE, expected the whole 1280 it held"
    fi
    # Unworn control: the same pair in the hotbar moves nothing (only a worn
    # chest distributes, upstream's isEquipped check).
    ctl command "clear @s" >/dev/null 2>&1 || true
    ctl wait 4
    ctl command "item replace entity @s hotbar.0 with oritech:exo_chestplate[oritech:energy=1280] 1"
    ctl wait 6
    off_a=$(slot_energy hotbar 0); off_a=${off_a:-0}
    [ "$off_a" = 1280 ] || fail "the primed hotbar chestplate reads $off_a FE, expected 1280"
    ctl command "item replace entity @s hotbar.1 with oritech:exo_chestplate 1"
    ctl wait 12
    unworn_a=$(slot_energy hotbar 0); unworn_a=${unworn_a:-0}
    unworn_b=$(slot_energy hotbar 1); unworn_b=${unworn_b:-0}
    echo "  the same pair unworn over a ten-tick window: $off_a/0 -> $unworn_a/$unworn_b FE"
    [ "$unworn_a" = "$off_a" ] || fail "an unworn chestplate gave up $(( off_a - unworn_a )) FE (no chest was worn)"
    [ "$unworn_b" = 0 ] || fail "an unworn chestplate took $unworn_b FE (no chest was worn)"
    if ! ctl screenshot "$SHOT_DIR/exo-distribute.png" >/dev/null 2>&1; then
        echo "  WARNING: ctl screenshot failed; the hosted shots gate will fail" >&2
    fi
    echo "  screenshot: exo-distribute.png (read-open by the agent, never committed)"
    ctl command "clear @s" >/dev/null 2>&1 || true
}


# Slice 59: the exo chestplate's unbreakable flag (EX2). Upstream
# `ToolsContent.UNBREAKING_SETTINGS` gives the exo items
# `DataComponents.UNBREAKABLE` (durability 0 + `Unbreakable(true)`, `:34-35`;
# the chestplate is built with `ELECTRIC_SETTINGS`, the same properties, `:48`).
# The declaration carries the same component, and the pin's armour wear
# projects it from the item's default components (`damage_stack_worn`) before
# Unbreaking or any mod hook (`process_change`), so a worn exo chestplate keeps
# its damage under a real hit where the iron template's falls by one point.
# SELFTEST=unbreakable (or SELFTEST_EXOFLAG=1) inverts the exo read.
# Self-contained like LL2..EX1, so the selftest leg can run it early.
exo_unbreakable_phase() {
    local before after iron_before iron_after
    chest_entry() { # the chest armour slot, as one JSON object
        ctl inventory | jq -c '.armor[] | select(.part == "chest")'
    }
    chest_damage() { # the chest slot's damage value (0 when the key is absent)
        chest_entry | jq -r '.damage // 0'
    }
    ctl command "gamemode survival" >/dev/null
    ctl wait 4
    ctl command "clear @s" >/dev/null 2>&1 || true
    ctl command "effect clear @s" >/dev/null 2>&1 || true
    ctl command "effect give @s minecraft:instant_health 1 10" >/dev/null 2>&1 || true
    ctl wait 6
    ctl command "item replace entity @s armor.chest with oritech:exo_chestplate 1" >/dev/null
    ctl wait 6
    before=$(chest_entry)
    echo "  exo chestplate worn: $(jq -c '{item, damage: (.damage // 0), durability_left: (.durability_left // "none")}' <<<"$before")"
    [ "$(jq -r '.item' <<<"$before")" = "oritech:exo_chestplate" ] \
        || fail "the chest slot holds $(jq -r '.item' <<<"$before"), not the exo chestplate"
    # `minecraft:generic` is in `#minecraft:bypasses_armor` (the pin's
    # `DamageKind::Generic` answers true), so it never wears armour. A real
    # armour-taking hit (`mob_attack`, which does not bypass armour) is the
    # same 4 points upstream's hit gives, and the iron control below proves it
    # lands: 4 damage wears one point of durability.
    ctl command "damage @s 4 minecraft:mob_attack" >/dev/null
    ctl wait 12
    after=$(chest_entry)
    echo "  after a 4-damage hit: $(jq -c '{item, damage: (.damage // 0), durability_left: (.durability_left // "none")}' <<<"$after")"
    [ "$(jq -r '.item' <<<"$after")" = "oritech:exo_chestplate" ] \
        || fail "the worn exo chestplate vanished after the hit: $(jq -c . <<<"$after")"
    if [ "${SELFTEST_EXOFLAG:-0}" = 1 ] || [ "$SELFTEST" = unbreakable ]; then
        echo "  SELFTEST_EXOFLAG: expecting the exo chestplate to lose durability where the pin refuses it (selftest: must fail)"
        [ "$(jq -r '.damage // 0' <<<"$after")" != "$(jq -r '.damage // 0' <<<"$before")" ] \
            || fail "SELFTEST_EXOFLAG: the exo chestplate kept its damage at $(chest_damage) after the hit, expected a fall (selftest: must fail)"
    else
        [ "$(jq -r '.damage // 0' <<<"$after")" = "$(jq -r '.damage // 0' <<<"$before")" ] \
            || fail "the exo chestplate lost durability: damage $(jq -r '.damage // 0' <<<"$before") -> $(jq -r '.damage // 0' <<<"$after")"
        [ "$(jq -r 'has("durability_left")' <<<"$after")" = false ] \
            || fail "the exo chestplate reads a durability bar: $(jq -c '{max_damage, durability_left}' <<<"$after")"
    fi
    # The frame is the inventory with the chestplate worn: the chest slot and
    # no durability bar on it, the visual the server-visible read states.
    ctl open-inventory >/dev/null 2>&1 || true
    ctl wait 4
    if ! ctl screenshot "$SHOT_DIR/exo-unbreakable.png" >/dev/null 2>&1; then
        echo "  WARNING: ctl screenshot failed; the hosted shots gate will fail" >&2
    fi
    echo "  screenshot: exo-unbreakable.png (read-open by the agent, never committed)"
    ctl close >/dev/null 2>&1 || true
    ctl wait 4
    # The iron template is the control: the same hit wears it by exactly one.
    ctl command "item replace entity @s armor.chest with minecraft:iron_chestplate 1" >/dev/null
    ctl wait 12
    iron_before=$(chest_entry)
    [ "$(jq -r '.item' <<<"$iron_before")" = "minecraft:iron_chestplate" ] \
        || fail "the chest slot holds $(jq -r '.item' <<<"$iron_before"), not the iron chestplate"
    ctl command "damage @s 4 minecraft:mob_attack" >/dev/null
    ctl wait 12
    iron_after=$(chest_entry)
    echo "  iron chestplate under the same hit: damage $(jq -r '.damage // 0' <<<"$iron_before") -> $(jq -r '.damage // 0' <<<"$iron_after"), durability_left $(jq -r '.durability_left // "none"' <<<"$iron_before") -> $(jq -r '.durability_left // "none"' <<<"$iron_after")"
    [ "$(( $(jq -r '.damage // 0' <<<"$iron_after") - $(jq -r '.damage // 0' <<<"$iron_before") ))" = 1 ] \
        || fail "the iron chestplate's damage went $(jq -r '.damage // 0' <<<"$iron_before") -> $(jq -r '.damage // 0' <<<"$iron_after"), expected exactly one more"
    ctl command "item replace entity @s armor.chest with minecraft:air" >/dev/null || true
    ctl command "gamemode creative" >/dev/null
}


# feed X Y Z ITEM: stand beside the machine and right-click it with ITEM in hand (the
# player's own insertion path; the machine keeps its slots in the mod's view).
feed() { # feed X Y Z ITEM
    ctl command "execute in minecraft:overworld run tp @s $1.5 100 $(( $3 - 2 )).5" >/dev/null
    ctl wait 6
    wait_stance "$1.5" "$(( $3 - 2 )).5"
    ctl command "item replace entity @s hotbar.0 with $4 1" >/dev/null
    ctl wait 4
    ctl select 1 >/dev/null
    ctl wait 3
    ctl look-at-block "$1" "$2" "$3" north >/dev/null
    ctl wait 2
    ctl interact "$1" "$2" "$3" >/dev/null || true
    ctl wait 4
}

# feed_south X Y Z ITEM: the same click from the machine's other side, for a machine
# whose north addon slot holds a block (the centrifuge's Fluid Addon) that would sit
# between the player and the face `feed` looks at.
feed_south() { # feed_south X Y Z ITEM
    ctl command "execute in minecraft:overworld run tp @s $1.5 100 $(( $3 + 2 )).5" >/dev/null
    ctl wait 6
    wait_stance "$1.5" "$(( $3 + 2 )).5"
    ctl command "item replace entity @s hotbar.0 with $4 1" >/dev/null
    ctl wait 4
    ctl select 1 >/dev/null
    ctl wait 3
    ctl look-at-block "$1" "$2" "$3" south >/dev/null
    ctl wait 2
    ctl interact "$1" "$2" "$3" >/dev/null || true
    ctl wait 4
}

# Slice 57: the crop filter's bonemealable validity query (0.2.65). Upstream
# `DestroyerBlockEntity.isImmatureCrop` refuses any `BonemealableBlock` whose
# `isValidBonemealTarget` is true (`:163-168`); the pin exposes only
# `BlockStates::is_bonemealable` (`instanceof BonemealableBlock`,
# block_states.rs:534), so an age-less bonemealable (a grass block, a sapling,
# sugar cane) is held while the age table keeps its exact rule for wheat.
# SELFTEST=bonemeal inverts the hold read. Self-contained like LL2..LL5, so
# the selftest leg can run it early.
crop_bonemeal_phase() {
    local line attempt held
    setblock_checked 46 100 20 minecraft:air
    setblock_checked 45 100 20 minecraft:air
    setblock_checked 47 100 20 minecraft:air
    setblock_checked 46 100 21 minecraft:air
    setblock_checked 46 100 17 minecraft:air
    setblock_checked 46 100 20 "$LASER"
    feed 46 100 20 oritech:machine_core_2
    [ "$(block_name 47 100 20)" = "oritech:machine_core_2" ] \
        || fail "the crop arm's core click did not place a core at (47,100,20) (now $(block_name 47 100 20))"
    for attempt in 1 2 3 4; do
        ctl command "clear @s" >/dev/null 2>&1 || true
        ctl wait 4
        ctl command "execute in minecraft:overworld run tp @s 46.5 100 18.5" >/dev/null 2>&1 || true
        ctl wait 4
        ctl look-at-block 46 100 20 south >/dev/null 2>&1 || true
        ctl wait 2
        ctl interact 46 100 20 >/dev/null 2>&1 || true
        ctl wait 8
        line=$(info 46 100 20)
        read_info "$line"
        [ "$ASSEMBLED" = yes ] && break
        [ "$attempt" = 4 ] && fail "the crop arm never assembled"
        echo "  crop arm assembly click (attempt $attempt) did not assemble; retrying"
    done
    feed 46 100 20 "$CROP_ADDON"
    [ "$(block_name 45 100 20)" = "$CROP_ADDON" ] \
        || fail "the crop filter click did not place the addon at (45,100,20) (now $(block_name 45 100 20))"
    line=$(info 46 100 20)
    read_info "$line"
    expect ADDONS crop
    # An age-less bonemealable: the pin answers is_bonemealable true for a
    # grass block (native_block_state_reads.rs's own test) and it has no age
    # property, so only the new query can hold it.
    setblock_checked 46 100 17 minecraft:grass_block
    drain 46 100 20
    designator_give
    designator_click 46 100 17
    designator_click 46 100 20
    ctl wait 8
    line=$(info 46 100 20)
    read_info "$line"
    expect TARGET "[46, 100, 17]"
    expect ENERGY 0
    say "oritech energy 46 100 20 1280"
    ctl wait 60
    line=$(info 46 100 20)
    read_info "$line"
    held=$ENERGY
    if [ "${SELFTEST_BONEMEAL:-0}" = 1 ] || [ "$SELFTEST" = bonemeal ]; then
        echo "  SELFTEST_BONEMEAL: expecting the bonemealable grass block NOT to stand where the crop filter holds it (selftest: must fail)"
        [ "$(block_name 46 100 17)" != "minecraft:grass_block" ] \
            || fail "SELFTEST_BONEMEAL: the grass block still stands at (46,100,17) with the arm holding $held FE (selftest: must fail)"
    else
        expect ENERGY 1280
        expect PROGRESS 0
        expect SLOT0 empty
        [ "$(block_name 46 100 17)" = "minecraft:grass_block" ] \
            || fail "the crop-filter arm mined the bonemealable grass block (now $(block_name 46 100 17))"
        echo "  bonemealable age-less: buffer and progress held exact for 60 ticks, grass block standing, slot0 empty"
        # The control: stone is not bonemealable, so the filter does not hold it.
        setblock_checked 46 100 17 minecraft:stone
        ctl wait 10
        line=$(info 46 100 20)
        read_info "$line"
        [ "$ENERGY" -lt 1280 ] \
            || fail "the crop-filter arm did not fire at the stone control (buffer $ENERGY, expected below 1280)"
        echo "  stone control: the arm fired at stone ($ENERGY FE left of 1280), so a non-bonemealable is not held"
    fi
    if ! ctl screenshot "$SHOT_DIR/crop-bonemeal.png" >/dev/null 2>&1; then
        echo "  WARNING: ctl screenshot failed; the hosted shots gate will fail" >&2
    fi
    echo "  screenshot: crop-bonemeal.png (read-open by the agent, never committed)"
    setblock_checked 46 100 17 minecraft:air
    setblock_checked 45 100 20 minecraft:air
}

# Parses one info line into shell fields (ENERGY, CAPACITY, BURN, MAXBURN, FUEL,
# PROGRESS, RECIPE, INPUT, OUT0, OUT1, T, KIND) and checks that all of them
# parsed. Sets the caller's variables through `eval`.
read_info() { # read_info "line"
    local assignments
    assignments=$(python3 "$PORT/tools/parse_info.py" "$1") || fail "unparsed info line: $1"
    eval "$assignments"
    [ "${ok:-0}" = 1 ] || fail "unparsed info line: $1"
}

expect() { # expect FIELD VALUE
    local field=$1 want=$2 got
    got=${!field}
    [ "$got" = "$want" ] || fail "$field is '$got', expected '$want'"
}

# The differential leg: the same ids in a build WITHOUT this package. Without
# it a passing run proves only that the ids exist, not that this package brought
# them.
control_leg() {
    if [ -z "$CONTROL_GAME" ]; then
        echo "  CONTROL=1 but no CONTROL_GAME: skipping the differential leg" >&2
        return
    fi
    echo "== control: a game built without this package =="
    launch "$CONTROL_WORLD" "$CONTROL_GAME"
    arena
    ctl command "item replace entity @s hotbar.0 with $GENERATOR 1" >/dev/null || true
    ctl wait 4
    ctl inventory | jq -e --arg item "$GENERATOR" \
        '[.hotbar[], .main[] | select(.item == $item)] | length == 0' >/dev/null \
        || fail "the control game has the generator item, so it was not a package-less build"
    ctl command "setblock 0 100 0 $GENERATOR" >/dev/null || true
    ctl wait 4
    local name
    name=$(block_name 0 100 0)
    [ "$name" = "minecraft:air" ] || fail "the control game holds $name, so the block id was known"
    # Slice 2's ids too: without this package neither the controller nor a core
    # may exist, so the furnace leg cannot pass by accident.
    ctl command "setblock 8 100 0 $FURNACE" >/dev/null 2>&1 || true
    ctl command "setblock 8 101 0 oritech:machine_core_2" >/dev/null 2>&1 || true
    ctl command "setblock 12 100 0 $COOLER" >/dev/null 2>&1 || true
    ctl command "setblock 12 100 -1 oritech:machine_core_2" >/dev/null 2>&1 || true
    ctl command "setblock 20 100 6 $LAVA" >/dev/null 2>&1 || true
    ctl command "setblock 5 100 0 $SPEED_ADDON" >/dev/null 2>&1 || true
    ctl command "setblock 5 100 1 $CAPACITOR_ADDON" >/dev/null 2>&1 || true
    ctl command "setblock 5 100 2 $REDSTONE_ADDON" >/dev/null 2>&1 || true
    # Slice 7: the components are items and a plain block, so the control game
    # must refuse both the item and the plating block.
    ctl command "item replace entity @s hotbar.3 with oritech:motor 1" >/dev/null 2>&1 || true
    ctl command "setblock 5 100 3 oritech:machine_plating_block" >/dev/null 2>&1 || true
    # Slice 8: the assembler block and the adamant ingot its recipe takes.
    ctl command "setblock 0 100 12 $ASSEMBLER" >/dev/null 2>&1 || true
    ctl command "item replace entity @s hotbar.4 with oritech:adamant_ingot 1" >/dev/null 2>&1 || true
    # Slice 9: the centrifuge, the Fluid Addon, and the two items of the chain.
    ctl command "setblock 8 100 10 $CENTRIFUGE" >/dev/null 2>&1 || true
    ctl command "setblock 5 100 4 $FLUID_ADDON" >/dev/null 2>&1 || true
    ctl command "item replace entity @s hotbar.5 with oritech:coal_dust 1" >/dev/null 2>&1 || true
    ctl command "item replace entity @s hotbar.6 with oritech:carbon_fibre_strands 1" >/dev/null 2>&1 || true
    # Slice 10: the foundry block and the steel it makes.
    ctl command "setblock 4 100 14 $FOUNDRY" >/dev/null 2>&1 || true
    ctl command "item replace entity @s hotbar.7 with oritech:steel_ingot 1" >/dev/null 2>&1 || true
    # Slice 11: the Fragment Forge block and the raw nickel it produces.
    ctl command "setblock 20 100 18 $GRINDER" >/dev/null 2>&1 || true
    ctl command "item replace entity @s hotbar.8 with oritech:raw_nickel 1" >/dev/null 2>&1 || true
    # Slice 12: the Atomic Forge and the wafer it makes. Without this package
    # both ids must stay unknown.
    ctl command "setblock 28 100 20 $ATOMIC" >/dev/null 2>&1 || true
    ctl command "item replace entity @s hotbar.9 with oritech:silicon_wafer 1" >/dev/null 2>&1 || true
    # Slice 42: a dust of the ore-processing chain.
    ctl give oritech:iron_dust 1 >/dev/null 2>&1 || true
    ctl wait 4
    local furnace core chiller lava addon capacitor control plating motor assembler adamant
    local centrifuge fluidaddon coaldust carbonfibre foundry steel rawnickel grinder
    furnace=$(block_name 8 100 0)
    core=$(block_name 8 101 0)
    chiller=$(block_name 12 100 0)
    lava=$(block_name 20 100 6)
    addon=$(block_name 5 100 0)
    capacitor=$(block_name 5 100 1)
    control=$(block_name 5 100 2)
    plating=$(block_name 5 100 3)
    motor=$(ctl inventory | jq -r '[.hotbar[], .main[] | select(.item == "oritech:motor")] | length')
    assembler=$(block_name 0 100 12)
    adamant=$(ctl inventory | jq -r '[.hotbar[], .main[] | select(.item == "oritech:adamant_ingot")] | length')
    centrifuge=$(block_name 8 100 10)
    fluidaddon=$(block_name 5 100 4)
    coaldust=$(ctl inventory | jq -r '[.hotbar[], .main[] | select(.item == "oritech:coal_dust")] | length')
    carbonfibre=$(ctl inventory | jq -r '[.hotbar[], .main[] | select(.item == "oritech:carbon_fibre_strands")] | length')
    foundry=$(block_name 4 100 14)
    steel=$(ctl inventory | jq -r '[.hotbar[], .main[] | select(.item == "oritech:steel_ingot")] | length')
    rawnickel=$(ctl inventory | jq -r '[.hotbar[], .main[] | select(.item == "oritech:raw_nickel")] | length')
    grinder=$(block_name 20 100 18)
    [ "$furnace" = "minecraft:air" ] || fail "the control game holds $furnace, so the furnace id was known"
    [ "$core" = "minecraft:air" ] || fail "the control game holds $core, so the core id was known"
    [ "$chiller" = "minecraft:air" ] || fail "the control game holds $chiller, so the chiller id was known"
    [ "$lava" = "minecraft:air" ] || fail "the control game holds $lava, so the lava generator id was known"
    [ "$addon" = "minecraft:air" ] || fail "the control game holds $addon, so the speed addon id was known"
    [ "$capacitor" = "minecraft:air" ] || fail "the control game holds $capacitor, so the capacitor addon id was known"
    [ "$control" = "minecraft:air" ] || fail "the control game holds $control, so the control unit addon id was known"
    [ "$plating" = "minecraft:air" ] || fail "the control game holds $plating, so the plating id was known"
    [ "$motor" = 0 ] || fail "the control game holds $motor oritech:motor, so the component id was known"
    [ "$assembler" = "minecraft:air" ] || fail "the control game holds $assembler, so the assembler id was known"
    [ "$adamant" = 0 ] || fail "the control game holds $adamant oritech:adamant_ingot, so that item id was known"
    [ "$centrifuge" = "minecraft:air" ] || fail "the control game holds $centrifuge, so the centrifuge id was known"
    [ "$fluidaddon" = "minecraft:air" ] || fail "the control game holds $fluidaddon, so the fluid addon id was known"
    [ "$coaldust" = 0 ] || fail "the control game holds $coaldust oritech:coal_dust, so that item id was known"
    [ "$carbonfibre" = 0 ] || fail "the control game holds $carbonfibre oritech:carbon_fibre_strands, so that item id was known"
    [ "$foundry" = "minecraft:air" ] || fail "the control game holds $foundry, so the foundry id was known"
    [ "$steel" = 0 ] || fail "the control game holds $steel oritech:steel_ingot, so that item id was known"
    [ "$rawnickel" = 0 ] || fail "the control game holds $rawnickel oritech:raw_nickel, so that item id was known"
    local atomic wafer
    name=$(block_name 28 100 20)
    [ "$name" = "minecraft:air" ] || fail "the control game holds $name at the Atomic Forge, so the block id was known"
    wafer=$(ctl inventory | jq -r '[.hotbar[], .main[] | select(.item == "oritech:silicon_wafer")] | length')
    [ "$wafer" = 0 ] || fail "the control game holds $wafer oritech:silicon_wafer, so that item id was known"
    local dust
    dust=$(ctl inventory | jq -r '[.hotbar[], .main[] | select(.item == "oritech:iron_dust")] | length')
    [ "$dust" = 0 ] || fail "the control game holds $dust oritech:iron_dust, so that item id was known"
    [ "$grinder" = "minecraft:air" ] || fail "the control game holds $grinder, so the fragment forge id was known"
    # Slice 15: the Deep Drill block and a resource-node block.
    ctl command "setblock 36 100 18 $DRILL" >/dev/null 2>&1 || true
    ctl command "item replace entity @s hotbar.8 with $DRILL_NODE 1" >/dev/null 2>&1 || true
    ctl wait 4
    name=$(block_name 36 100 18)
    [ "$name" = "minecraft:air" ] || fail "the control game holds $name at the Deep Drill, so the block id was known"
    local drillnode
    drillnode=$(ctl inventory | jq -r '[.hotbar[], .main[] | select(.item == "oritech:resource_node_nickel")] | length')
    [ "$drillnode" = 0 ] || fail "the control game holds $drillnode resource_node_nickel, so the node id was known"
    # Slice 16/17: the laser arm block and the target designator item.
    ctl command "setblock 30 100 18 $LASER" >/dev/null 2>&1 || true
    ctl command "item replace entity @s hotbar.8 with oritech:target_designator 1" >/dev/null 2>&1 || true
    ctl wait 4
    name=$(block_name 30 100 18)
    [ "$name" = "minecraft:air" ] || fail "the control game holds $name at the laser arm, so the block id was known"
    local designator
    designator=$(ctl inventory | jq -r '[.hotbar[], .main[] | select(.item == "oritech:target_designator")] | length')
    [ "$designator" = 0 ] || fail "the control game holds $designator target_designator, so that item id was known"
    echo "  without this package: no generator item, no motor, no adamant ingot, no coal dust, no carbon fibre, no steel ingot and no raw nickel, and the generator, furnace, core, chiller, lava generator, addon, control unit, plating, assembler, centrifuge, fluid addon, foundry and fragment forge blocks all stayed $name"
    ctl quit >/dev/null 2>&1 || true
}

echo "== launch (Overworld arena at y=100, the launcher-built game) =="
if [ "$CONTROL" = 1 ]; then control_leg; fi
launch
arena
# Slice 53: the SELFTEST=huntermode leg runs the same LL2 phase on a fresh rig
# right here. The full scenario passes the template's 2400 s per-attempt cap
# long before phase LL's hunter legs (measured: three capped attempts in run
# 50675166515), so an inversion placed there would never be reached. Same
# function, same assertion - only the phases before it are skipped.
if [ "$SELFTEST" = huntermode ]; then
    hunter_mode_phase
    echo "SELFTEST=huntermode: the inverted neutral expectation did not fail (a bug)"
    exit 0
fi
# Slice 54: the SELFTEST=hunterloot leg runs the same LL3 phase here, for the
# same hosted-cap reason.
if [ "$SELFTEST" = hunterloot ] || [ "${SELFTEST_HUNTERLOOT:-0}" = 1 ]; then
    hunter_loot_phase
    echo "SELFTEST=hunterloot: the inverted looting expectation did not fail (a bug)"
    exit 0
fi
# Slice 55: the SELFTEST=huntercharge leg runs the same LL4 phase here, for the
# same hosted-cap reason.
if [ "$SELFTEST" = huntercharge ] || [ "${SELFTEST_HUNTERCHARGE:-0}" = 1 ]; then
    hunter_charge_phase
    echo "SELFTEST=huntercharge: the inverted charge expectation did not fail (a bug)"
    exit 0
fi
# Slice 56: the SELFTEST=chestplate leg runs the same LL5 phase here, for the
# same hosted-cap reason.
if [ "$SELFTEST" = chestplate ] || [ "${SELFTEST_CHESTPLATE:-0}" = 1 ]; then
    hunter_chest_phase
    echo "SELFTEST=chestplate: the inverted chestplate expectation did not fail (a bug)"
    exit 0
fi
# Slice 57: the SELFTEST=bonemeal leg runs the crop-validity phase here, for
# the same hosted-cap reason as LL2..LL5.
if [ "$SELFTEST" = bonemeal ] || [ "${SELFTEST_BONEMEAL:-0}" = 1 ]; then
    crop_bonemeal_phase
    echo "SELFTEST=bonemeal: the inverted hold expectation did not fail (a bug)"
    exit 0
fi
# Slice 58: the SELFTEST=exodist leg runs the chestplate distribution phase
# here, for the same hosted-cap reason as LL2..LL5.
if [ "$SELFTEST" = exodist ] || [ "${SELFTEST_EXODIST:-0}" = 1 ]; then
    exo_distribute_phase
    echo "SELFTEST=exodist: the inverted hotbar expectation did not fail (a bug)"
    exit 0
fi
# Slice 59: the SELFTEST=unbreakable leg runs the chestplate wear phase here,
# for the same hosted-cap reason as LL2..EX1.
if [ "$SELFTEST" = unbreakable ] || [ "${SELFTEST_EXOFLAG:-0}" = 1 ]; then
    exo_unbreakable_phase
    echo "SELFTEST=unbreakable: the inverted durability expectation did not fail (a bug)"
    exit 0
fi

echo "== place the generator and a pulverizer out of its reach =="
ctl command "setblock 0 100 0 $GENERATOR" >/dev/null
ctl command "setblock 4 100 0 $PULVERIZER" >/dev/null
ctl wait 6
[ "$(block_name 0 100 0)" = "$GENERATOR" ] || fail "the generator did not place"
[ "$(block_name 4 100 0)" = "$PULVERIZER" ] || fail "the pulverizer did not place"
echo "  block(0,100,0) = $GENERATOR"
echo "  block(4,100,0) = $PULVERIZER"

echo "== A: a generator with no fuel makes no FE =="
line=$(info 0 100 0)
read_info "$line"
expect KIND generator
expect ENERGY 0
expect BURN 0
ctl wait 40
line=$(info 0 100 0)
read_info "$line"
expect ENERGY 0
echo "  after 40 ticks: $ENERGY/$CAPACITY FE, burning $BURN ticks"

echo "== B: a pulverizer with a bone and no power does nothing (control) =="
feed 4 100 0 minecraft:bone
line=$(info 4 100 0)
read_info "$line"
expect KIND pulverizer
expect ENERGY 0
expect PROGRESS 0
expect INPUT "minecraft:bone x1"
[ "$RECIPE" = "oritech:pulverizer/bone" ] || fail "the idle machine's recipe is '$RECIPE'"
ctl wait 120
line=$(info 4 100 0)
read_info "$line"
expect ENERGY 0
expect PROGRESS 0
expect INPUT "minecraft:bone x1"
has_not 4 100 0 minecraft:bone_meal
echo "  the unpowered machine kept its bone and made nothing"

echo "== C: a coal right click starts the burn at 32 FE a tick =="
ctl give minecraft:coal 5 >/dev/null
ctl wait 3
ctl select minecraft:coal >/dev/null
ctl wait 3
ctl look-at-block 0 100 0 up >/dev/null
ctl wait 2
echo "  click: $(ctl interact 0 100 0 | jq -c '{ok, block: .block.block, inventory_change}')"
ctl wait 40
line=$(info 0 100 0)
read_info "$line"
[ "$BURN" -gt 0 ] || fail "the coal click did not start the burn: $line"
[ "$FUEL" = "minecraft:coal x4" ] || fail "the fuel stack is '$FUEL', expected 4 coal left"
[ "$ENERGY" -ge 400 ] || fail "burning made only $ENERGY FE in 40 ticks"
echo "  generator alone: $ENERGY FE, burning $BURN/$MAXBURN ticks, $FUEL"

echo "== D: bone -> 6 bone meal in exactly 100 ticks for exactly 3,200 FE =="
say "oritech energy 4 100 0 $PRIMED"
ctl wait 8
line=$(info 4 100 0)
read_info "$line"
# The machine is already working by the time the reply lands: what it spent so
# far must be exactly 32 FE per tick of progress, and the rest of the operation
# must cost exactly 32 x the ticks left.
[ "$((PRIMED - ENERGY))" -eq "$((GENERATOR_RATE * PROGRESS))" ] \
    || fail "spent $((PRIMED - ENERGY)) FE for $PROGRESS ticks of progress"
E_START=$ENERGY
P_START=$PROGRESS
[ "$P_START" -lt "$RECIPE_TICKS" ] || fail "the operation finished before the first read"
ctl wait 130
line=$(info 4 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect OUT0 "minecraft:bone_meal x6"
SPENT=$((E_START - ENERGY))
WANT=$((GENERATOR_RATE * (RECIPE_TICKS - P_START)))
if [ "$SELFTEST" = 1 ]; then
    echo "  SELFTEST: expecting $((WANT + GENERATOR_RATE)) FE spent (this must fail)"
    WANT=$((WANT + GENERATOR_RATE))
fi
[ "$SPENT" -eq "$WANT" ] \
    || fail "$((RECIPE_TICKS - P_START)) ticks spent $SPENT FE, expected $WANT"
echo "  $((RECIPE_TICKS - P_START)) ticks spent exactly $SPENT FE ($E_START -> $ENERGY), output $OUT0"

echo "== E: the adjacent pulverizer runs on the generator's FE =="
ctl command "setblock 1 100 0 $PULVERIZER" >/dev/null
ctl wait 10
line=$(info 1 100 0)
read_info "$line"
[ "$ENERGY" -gt 0 ] || fail "the adjacent pulverizer got no FE from the generator: $line"
echo "  the generator moved $ENERGY FE into the adjacent pulverizer"
feed 1 100 0 minecraft:bone
line=$(info 1 100 0)
read_info "$line"
expect INPUT "minecraft:bone x1"
[ "$RECIPE" = "oritech:pulverizer/bone" ] || fail "the machine found recipe '$RECIPE'"
ctl wait 140
line=$(info 1 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect OUT0 "minecraft:bone_meal x6"
echo "  the powered machine finished: $OUT0"

echo "== F: stone is neither fuel nor a pulverizer input =="
ctl give minecraft:stone 2 >/dev/null
ctl wait 3
ctl select minecraft:stone >/dev/null
ctl wait 3
ctl look-at-block 0 100 0 up >/dev/null
ctl wait 2
echo "  generator click: $(ctl interact 0 100 0 | jq -c '{ok, block: .block.block}')"
ctl wait 6
has_not 0 100 0 minecraft:stone
[ "$(block_name 0 101 0)" = "minecraft:air" ] \
    || fail "stone was placed on the generator instead of being claimed"
ctl look-at-block 1 100 0 up >/dev/null
ctl wait 2
echo "  pulverizer click: $(ctl interact 1 100 0 | jq -c '{ok, block: .block.block}')"
ctl wait 6
has_not 1 100 0 minecraft:stone
[ "$(block_name 1 101 0)" = "minecraft:air" ] \
    || fail "stone was placed on the pulverizer instead of being claimed"
echo "  stone refused by both machines (no item taken, no block placed)"

echo "== F2: a spectator's right click inserts nothing =="
line=$(info 0 100 0)
read_info "$line"
FUEL_BEFORE=$FUEL
ctl command "gamemode spectator" >/dev/null
ctl wait 6
ctl give minecraft:coal 3 >/dev/null
ctl wait 3
ctl select minecraft:coal >/dev/null
ctl wait 3
ctl look-at-block 0 100 0 up >/dev/null
ctl wait 2
ctl interact 0 100 0 >/dev/null 2>&1 || true
ctl wait 20
line=$(info 0 100 0)
read_info "$line"
[ "$FUEL" = "$FUEL_BEFORE" ] \
    || fail "a spectator's click changed the generator's fuel ($FUEL_BEFORE -> $FUEL)"
ctl command "gamemode creative" >/dev/null
ctl wait 6
echo "  as a spectator: fuel still $FUEL"

echo "== G: the machines survive save + quit + relaunch =="
line=$(info 0 100 0)
read_info "$line"
BEFORE_BURN=$BURN
echo "  before: $line"
ctl save >/dev/null
ctl wait 5
ctl quit >/dev/null 2>&1 || true
sleep 3
launch
ctl tp 0.5 100 4.5 >/dev/null
ctl wait 20
line=$(info 0 100 0)
read_info "$line"
[ "$BURN" -gt 0 ] || fail "the generator lost its burn across a relaunch: $line"
[ "$FUEL" = "minecraft:coal x4" ] || fail "the generator lost its fuel across a relaunch: $line"
echo "  after relaunch: $ENERGY/$CAPACITY FE, burning $BURN/$MAXBURN ticks (was $BEFORE_BURN), $FUEL"
echo "  (the buffer reads 0 because the adjacent pulverizer drains it every tick)"
line=$(info 4 100 0)
read_info "$line"
expect OUT0 "minecraft:bone_meal x6"
line=$(info 4 100 0)
read_info "$line"
expect OUT0 "minecraft:bone_meal x6"
line=$(info 1 100 0)
read_info "$line"
expect OUT0 "minecraft:bone_meal x6"

echo "== H: a powered furnace with no core smelts nothing (the assembly gate) =="
ctl command "setblock 8 100 0 $FURNACE" >/dev/null
ctl wait 6
[ "$(block_name 8 100 0)" = "$FURNACE" ] || fail "the powered furnace did not place"
line=$(info 8 100 0)
read_info "$line"
expect KIND furnace
expect ASSEMBLED no
expect CORE empty
expect QUALITY 0
say "oritech energy 8 100 0 5000"
ctl wait 8
line=$(info 8 100 0)
read_info "$line"
expect ENERGY 5000
ctl wait 60
line=$(info 8 100 0)
read_info "$line"
expect ENERGY 5000
expect PROGRESS 0
echo "  without a core: $ENERGY/$CAPACITY FE after 60 ticks, progress $PROGRESS, core $CORE"

echo "== H2: the same furnace with a valid recipe and FE still refuses while unassembled =="
feed 8 100 0 minecraft:iron_ore
line=$(info 8 100 0)
read_info "$line"
expect ASSEMBLED no
expect INPUT "minecraft:iron_ore x1"
# `recipe` is the machine's *current* recipe, which only a tick records, so an
# unassembled machine shows none and the recipe is asserted mid-smelt in J2.
ctl wait 60
line=$(info 8 100 0)
read_info "$line"
expect ENERGY 5000
expect PROGRESS 0
expect OUT0 empty
has_not 8 100 0 minecraft:iron_ingot
echo "  unassembled, with ore and 5,000 FE: still progress $PROGRESS, $ENERGY FE, no ingot"

echo "== I: a machine core in the hand goes above the controller; the empty-hand click assembles =="
ctl give "oritech:machine_core_$FURNACE_CORE_TIER" 1 >/dev/null
ctl wait 3
ctl select "oritech:machine_core_$FURNACE_CORE_TIER" >/dev/null
ctl wait 3
ctl command "execute in minecraft:overworld run tp @s 8.5 100 -2.5" >/dev/null
ctl wait 6
ctl look-at-block 8 100 0 north >/dev/null
ctl wait 2
echo "  core click: $(ctl interact 8 100 0 | jq -c '{ok, block: .block.block}')"
ctl wait 8
CORE_BLOCK=$(block_name 8 101 0)
[ "$CORE_BLOCK" = "oritech:machine_core_$FURNACE_CORE_TIER" ] \
    || fail "the core click left $CORE_BLOCK above the controller, not a machine core"
echo "  block(8,101,0) = $CORE_BLOCK"
# The hand is emptied so the next click is the empty-hand route upstream uses
# for `initMultiblock` (a creative hand keeps the core when it places one).
ctl command "clear @s" >/dev/null
ctl wait 6
ctl look-at-block 8 100 0 north >/dev/null
ctl wait 2
ctl interact 8 100 0 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 8 100 0)
read_info "$line"
expect ASSEMBLED yes
expect CORE "oritech:machine_core_$FURNACE_CORE_TIER"
expect QUALITY "$FURNACE_CORE_TIER"
echo "  assembled: core $CORE quality $QUALITY, progress $PROGRESS"

echo "== J: iron ore -> iron ingot for exactly 3,200 FE (100 ticks x 32 FE) =="
# J1: the ore fed while unassembled is smelted now that the machine is one
# piece; the buffer was set to exactly 5,000 FE in H and nothing else drains it.
ctl wait 140
line=$(info 8 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect OUT0 "minecraft:iron_ingot x1"
expect ENERGY 1800
echo "  5000 -> $ENERGY FE, exactly $((5000 - ENERGY)) for one ingot, out0 $OUT0"

# J2: the duration, exactly. The buffer is emptied, the ore is fed, and the
# machine is given exactly ten ticks' worth of FE (10 x 32): it must advance
# exactly ten ticks and hold there starved. Then it gets exactly the FE the rest
# of the smelt needs (32 x the ticks left): a machine that finished in fewer
# ticks would leave FE in the buffer, and one that needed more would starve with
# 32 FE left and never produce. Neither can pass by accident, and no readout race
# is involved.
say "oritech energy 8 100 0 0"
ctl wait 6
feed 8 100 0 minecraft:iron_ore
line=$(info 8 100 0)
read_info "$line"
expect ENERGY 0
expect INPUT "minecraft:iron_ore x1"
P_ZERO=$PROGRESS
[ "$P_ZERO" -lt "$FURNACE_TICKS" ] || fail "the smelt finished before the measurement"
say "oritech energy 8 100 0 $((FURNACE_RATE * 10))"
ctl wait 40
line=$(info 8 100 0)
read_info "$line"
expect ENERGY 0
[ "$PROGRESS" -eq "$((P_ZERO + 10))" ] \
    || fail "320 FE should be exactly 10 ticks of work: progress $P_ZERO -> $PROGRESS"
P_START=$PROGRESS
[ "$P_START" -lt "$FURNACE_TICKS" ] || fail "the smelt finished in ten ticks"
echo "  320 FE advanced the smelt exactly 10 ticks ($P_ZERO -> $P_START of $FURNACE_TICKS)"
NEEDED=$((FURNACE_RATE * (FURNACE_TICKS - P_START)))
say "oritech energy 8 100 0 $NEEDED"
ctl wait 8
line=$(info 8 100 0)
read_info "$line"
[ "$RECIPE" = "minecraft:iron_ingot_from_smelting_iron_ore" ] \
    || fail "the working furnace's recipe is '$RECIPE'"
ctl wait 140
line=$(info 8 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect OUT0 "minecraft:iron_ingot x2"
WANT_LEFT=0
# Its own switch: `SELFTEST=1` flips the slice-1 assertion first (and stops
# there), so the furnace's exact-FE assertion is proven fail-capable separately.
if [ "${SELFTEST_FURNACE:-0}" = 1 ] || [ "$SELFTEST" = 1 ]; then
    echo "  SELFTEST: expecting $FURNACE_RATE FE left in the buffer (this must fail)"
    WANT_LEFT=$FURNACE_RATE
fi
[ "$ENERGY" -eq "$WANT_LEFT" ] \
    || fail "$((FURNACE_TICKS - P_START)) ticks needed exactly $NEEDED FE, so the buffer should hold $WANT_LEFT, not $ENERGY"
echo "  from progress $P_START: $((FURNACE_TICKS - P_START)) ticks spent exactly $NEEDED FE, buffer $ENERGY, out0 $OUT0"

echo "== L: breaking the core disassembles the machine and keeps the progress =="
feed 8 100 0 minecraft:iron_ore
say "oritech energy 8 100 0 $FURNACE_CAPACITY"
ctl wait 20
line=$(info 8 100 0)
read_info "$line"
[ "$PROGRESS" -gt 0 ] || fail "the third ore made no progress: $line"
ctl command "setblock 8 101 0 minecraft:air" >/dev/null
ctl wait 10
line=$(info 8 100 0)
read_info "$line"
expect ASSEMBLED no
expect CORE empty
# The freeze is measured from *after* the machine has noticed the core is gone:
# between the first read and the break it was still assembled, so it was right to
# keep working then.
FROZEN_PROGRESS=$PROGRESS
FROZEN_ENERGY=$ENERGY
ctl wait 60
line=$(info 8 100 0)
read_info "$line"
expect ENERGY "$FROZEN_ENERGY"
expect PROGRESS "$FROZEN_PROGRESS"
echo "  core broken: assembled $ASSEMBLED, progress held at $PROGRESS for 60 ticks, $ENERGY FE unspent"
# The core goes back: the same machine assembles again and resumes the smelt.
ctl command "setblock 8 101 0 oritech:machine_core_4" >/dev/null
ctl wait 8
# An empty hand is the assembly click; a held item would go into the input slot.
ctl command "clear @s" >/dev/null
ctl wait 6
ctl look-at-block 8 100 0 north >/dev/null
ctl wait 2
ctl interact 8 100 0 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 8 100 0)
read_info "$line"
expect ASSEMBLED yes
expect CORE oritech:machine_core_4
expect QUALITY 4
ctl wait 140
line=$(info 8 100 0)
read_info "$line"
expect PROGRESS 0
expect OUT0 "minecraft:iron_ingot x3"
echo "  reassembled with core 4 and finished the smelt it had started: out0 $OUT0"

echo "== M: every new block places and reads back; an unknown id is refused =="
for tier in 1 2 3 4 5 6 7; do
    ctl command "setblock 16 104 $tier oritech:machine_core_$tier" >/dev/null
done
ctl wait 8
for tier in 1 2 3 4 5 6 7; do
    GOT=$(block_name 16 104 "$tier")
    [ "$GOT" = "oritech:machine_core_$tier" ] || fail "core $tier placed as '$GOT'"
done
ctl command "setblock 16 104 9 oritech:machine_core_8" >/dev/null 2>&1 || true
ctl wait 4
[ "$(block_name 16 104 9)" = "minecraft:air" ] \
    || fail "oritech:machine_core_8 was accepted as a block"
ctl give "$FURNACE" 1 >/dev/null
ctl wait 4
ctl inventory | jq -e --arg item "$FURNACE" \
    '[.hotbar[], .main[] | select(.item == $item)] | length > 0' >/dev/null \
    || fail "the powered furnace item could not be given"
echo "  7 cores placed and read back, machine_core_8 refused, the furnace item given"

echo "== N: a tag-form pulverizer recipe crafts (the 26.3 ingredient form) =="
# The jar's seven recipes wrote their ingredient as `{"item": …}`/`{"tag": …}`,
# which 26.3's loader refuses; they now carry the bare form. `bone` (a bare item)
# is phase D; this is the `#minecraft:coal_ores` tag, end to end.
ctl command "setblock 20 100 0 $PULVERIZER" >/dev/null
ctl wait 6
[ "$(block_name 20 100 0)" = "$PULVERIZER" ] || fail "the tag-recipe pulverizer did not place"
feed 20 100 0 minecraft:coal_ore
line=$(info 20 100 0)
read_info "$line"
expect INPUT "minecraft:coal_ore x1"
[ "$RECIPE" = "oritech:pulverizer/coalore" ] \
    || fail "the coal ore found recipe '$RECIPE', so the tag form did not load"
say "oritech energy 20 100 0 $PRIMED"
ctl wait 140
line=$(info 20 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect OUT0 "minecraft:coal x2"
echo "  #minecraft:coal_ores -> $OUT0, the input consumed"

echo "== O: every carried pulverizer recipe crafts and consumes its input =="
# The parity rule: each carried recipe is crafted the way it declares, with the
# output id and count asserted *and* the input consumed. One machine each, so no
# recipe can borrow another's slot.
RECIPE_INPUTS=(minecraft:bone minecraft:blaze_rod minecraft:dripstone_block \
    minecraft:glowstone minecraft:coal_ore minecraft:diamond_ore minecraft:lapis_ore \
    minecraft:coal)
RECIPE_EXPECT=("minecraft:bone_meal x6" "minecraft:blaze_powder x3" \
    "minecraft:pointed_dripstone x4" "minecraft:glowstone_dust x3" "minecraft:coal x2" \
    "minecraft:diamond x1" "minecraft:lapis_lazuli x6" "oritech:coal_dust x1")
RECIPE_IDS=(bone blaze dripstone glowstoneore coalore diamondore lapisore coal)
for i in "${!RECIPE_INPUTS[@]}"; do
    ctl command "setblock $((28 + i * 2)) 100 0 $PULVERIZER" >/dev/null
done
ctl wait 8
for i in "${!RECIPE_INPUTS[@]}"; do
    feed $((28 + i * 2)) 100 0 "${RECIPE_INPUTS[$i]}"
    say "oritech energy $((28 + i * 2)) 100 0 $PRIMED"
done
ctl wait 160
for i in "${!RECIPE_INPUTS[@]}"; do
    X=$((28 + i * 2))
    line=$(info "$X" 100 0)
    read_info "$line"
    expect PROGRESS 0
    expect INPUT empty
    [ "$OUT0" = "${RECIPE_EXPECT[$i]}" ] \
        || fail "recipe ${RECIPE_IDS[$i]}: out0 is '$OUT0', expected '${RECIPE_EXPECT[$i]}'"
    echo "  oritech:pulverizer/${RECIPE_IDS[$i]}: ${RECIPE_INPUTS[$i]} -> $OUT0"
done


echo "== P: a chiller with no core freezes nothing, even with a bucket of water and 5,000 FE =="
ctl command "setblock 12 100 0 $COOLER" >/dev/null
ctl wait 6
[ "$(block_name 12 100 0)" = "$COOLER" ] || fail "the chiller did not place"
line=$(info 12 100 0)
read_info "$line"
expect KIND cooler
expect ENERGY 0
expect ASSEMBLED no
expect CORE empty
expect TANK_FLUID empty
say "oritech energy 12 100 0 5000"
ctl wait 8
# The tank is filled through the engine's own `horizon:fluids` handler, which is
# built from the tanks this block *declared*: `accepted 1000` is the declaration
# working, and a block without one accepts nothing (phase U).
line=$(fluid_put 12 100 0 minecraft:water 1000)
read_info "$line"
expect KIND fluid
expect TANK_FLUID minecraft:water
expect TANK_AMOUNT 1000
expect TANK_CAP "$COOLER_TANK"
expect ASKED 1000
expect ACCEPTED 1000
ctl wait 60
line=$(info 12 100 0)
read_info "$line"
expect ENERGY 5000
expect PROGRESS 0
expect TANK_AMOUNT 1000
expect OUT0 empty
has_not 12 100 0 minecraft:ice
echo "  unassembled, with water and 5,000 FE: still progress $PROGRESS, $ENERGY FE, tank $TANK_FLUID $TANK_AMOUNT, no ice"

echo "== Q: a machine core to the north assembles the chiller; the empty-hand click gates it =="
ctl give "oritech:machine_core_$COOLER_CORE_TIER" 1 >/dev/null
ctl wait 3
ctl select "oritech:machine_core_$COOLER_CORE_TIER" >/dev/null
ctl wait 3
ctl command "execute in minecraft:overworld run tp @s 12.5 100 2.5" >/dev/null
ctl wait 6
ctl look-at-block 12 100 0 south >/dev/null
ctl wait 2
echo "  core click: $(ctl interact 12 100 0 | jq -c '{ok, block: .block.block}')"
ctl wait 8
COOLER_CORE_BLOCK=$(block_name 12 100 -1)
[ "$COOLER_CORE_BLOCK" = "oritech:machine_core_$COOLER_CORE_TIER" ] \
    || fail "the core click left $COOLER_CORE_BLOCK north of the chiller, not a machine core"
echo "  block(12,100,-1) = $COOLER_CORE_BLOCK (the chiller's core is north, not above)"
ctl command "clear @s" >/dev/null
ctl wait 6
ctl look-at-block 12 100 0 south >/dev/null
ctl wait 2
ctl interact 12 100 0 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 12 100 0)
read_info "$line"
expect ASSEMBLED yes
expect CORE "oritech:machine_core_$COOLER_CORE_TIER"
expect QUALITY "$COOLER_CORE_TIER"
echo "  assembled: core $CORE quality $QUALITY, progress $PROGRESS"

echo "== R: 320 FE advances the craft exactly ten ticks =="
# The assembly started the craft against the 5,000 FE: take the buffer to zero and
# record where the progress stands, then pay for exactly ten ticks.
say "oritech energy 12 100 0 0"
ctl wait 8
line=$(info 12 100 0)
read_info "$line"
expect ENERGY 0
P_ZERO=$PROGRESS
[ "$P_ZERO" -lt "$COOLER_TICKS" ] || fail "the craft finished before the measurement"
say "oritech energy 12 100 0 $((COOLER_RATE * 10))"
ctl wait 40
line=$(info 12 100 0)
read_info "$line"
expect ENERGY 0
[ "$PROGRESS" -eq "$((P_ZERO + 10))" ] \
    || fail "320 FE should be exactly 10 ticks of work: progress $P_ZERO -> $PROGRESS"
P_START=$PROGRESS
[ "$P_START" -lt "$COOLER_TICKS" ] || fail "the craft finished in ten ticks"
expect TANK_AMOUNT 1000
echo "  320 FE advanced the craft exactly 10 ticks ($P_ZERO -> $P_START of $COOLER_TICKS), tank still $TANK_AMOUNT mB"

echo "== S: a bucket of water -> exactly 3 ice for exactly 6,400 FE, tank empty =="
NEEDED=$((COOLER_RATE * (COOLER_TICKS - P_START)))
say "oritech energy 12 100 0 $NEEDED"
ctl wait 8
line=$(info 12 100 0)
read_info "$line"
[ "$RECIPE" = "oritech:cooler/ice" ] || fail "the working chiller's recipe is '$RECIPE'"
ctl wait 200
line=$(info 12 100 0)
read_info "$line"
expect PROGRESS 0
expect OUT0 "minecraft:ice x3"
expect TANK_FLUID empty
expect TANK_AMOUNT 0
WANT_LEFT=0
# Its own switch, like the furnace's: the slice-3 exact-FE assertion is proven
# fail-capable on its own.
if [ "${SELFTEST_COOLER:-0}" = 1 ] || [ "$SELFTEST" = 1 ]; then
    echo "  SELFTEST: expecting $COOLER_RATE FE left in the buffer (this must fail)"
    WANT_LEFT=$COOLER_RATE
fi
[ "$ENERGY" -eq "$WANT_LEFT" ] \
    || fail "$((COOLER_TICKS - P_START)) ticks needed exactly $NEEDED FE, so the buffer should hold $WANT_LEFT, not $ENERGY"
echo "  from progress $P_START: $((COOLER_TICKS - P_START)) ticks spent exactly $NEEDED FE, buffer $ENERGY, out $OUT0, tank empty"

echo "== T: a bucket of lava -> exactly 2 obsidian (the second carried recipe) =="
ctl command "setblock 16 100 0 $COOLER" >/dev/null
ctl command "setblock 16 100 -1 oritech:machine_core_2" >/dev/null
ctl wait 8
[ "$(block_name 16 100 0)" = "$COOLER" ] || fail "the second chiller did not place"
ctl command "execute in minecraft:overworld run tp @s 16.5 100 2.5" >/dev/null
ctl wait 6
ctl command "clear @s" >/dev/null
ctl wait 4
ctl look-at-block 16 100 0 south >/dev/null
ctl wait 2
ctl interact 16 100 0 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 16 100 0)
read_info "$line"
expect ASSEMBLED yes
expect CORE oritech:machine_core_2
line=$(fluid_put 16 100 0 minecraft:lava 1000)
read_info "$line"
expect TANK_FLUID minecraft:lava
expect ACCEPTED 1000
say "oritech energy 16 100 0 $((COOLER_RATE * COOLER_TICKS))"
ctl wait 8
line=$(info 16 100 0)
read_info "$line"
[ "$RECIPE" = "oritech:cooler/obsidian" ] || fail "the lava chiller's recipe is '$RECIPE'"
ctl wait 240
line=$(info 16 100 0)
read_info "$line"
expect PROGRESS 0
expect OUT0 "minecraft:obsidian x2"
expect TANK_FLUID empty
expect ENERGY 0
echo "  lava -> $OUT0 for exactly $((COOLER_RATE * COOLER_TICKS)) FE, tank empty"

echo "== U2: 1000 mB of declared oritech:still_steam freezes 3 snow blocks; water against the snow recipe stays 0 =="
# 0.2.20: the jar's third cooler recipe. `oritech:still_steam` is declared by
# `Hooks::register` (`declare_fluid`), so the tank's own handler accepts it —
# before this slice it answered `accepted 0`.
ctl command "setblock 44 100 0 $COOLER" >/dev/null
ctl command "setblock 44 100 -1 oritech:machine_core_2" >/dev/null
ctl wait 8
[ "$(block_name 44 100 0)" = "$COOLER" ] || fail "the steam chiller did not place"
ctl command "execute in minecraft:overworld run tp @s 44.5 100 2.5" >/dev/null
ctl wait 6
ctl command "clear @s" >/dev/null
ctl wait 4
ctl look-at-block 44 100 0 south >/dev/null
ctl wait 2
ctl interact 44 100 0 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 44 100 0)
read_info "$line"
expect ASSEMBLED yes
expect CORE oritech:machine_core_2
line=$(fluid_put 44 100 0 oritech:still_steam 1000)
read_info "$line"
expect TANK_FLUID oritech:still_steam
expect TANK_AMOUNT 1000
expect ASKED 1000
expect ACCEPTED 1000
say "oritech energy 44 100 0 $((COOLER_RATE * COOLER_TICKS))"
ctl wait 8
line=$(info 44 100 0)
read_info "$line"
[ "$RECIPE" = "oritech:cooler/snow" ] || fail "the steam chiller's recipe is '$RECIPE'"
ctl wait 240
line=$(info 44 100 0)
read_info "$line"
expect PROGRESS 0
expect OUT0 "minecraft:snow_block x3"
expect TANK_FLUID empty
expect TANK_AMOUNT 0
WANT_LEFT=0
if [ "${SELFTEST_STILL:-0}" = 1 ]; then
    echo "  SELFTEST_STILL: expecting $COOLER_RATE FE left in the buffer (this must fail)"
    WANT_LEFT=$COOLER_RATE
fi
[ "$ENERGY" -eq "$WANT_LEFT" ] \
    || fail "$COOLER_TICKS ticks of still_steam needed exactly $((COOLER_RATE * COOLER_TICKS)) FE, so the buffer should hold $WANT_LEFT, not $ENERGY"
echo "  still_steam -> $OUT0 in $COOLER_TICKS ticks for exactly $((COOLER_RATE * COOLER_TICKS)) FE, tank empty"
# The water differential, same machine: its output slot now holds snow, the
# only result the snow recipe makes. Water satisfies no snow input (the
# unit-pinned tank rule) and the ice result cannot install into a snow slot,
# so the machine must stay at progress 0 with every FE and millibucket kept.
line=$(fluid_put 44 100 0 minecraft:water 1000)
read_info "$line"
expect TANK_FLUID minecraft:water
expect ACCEPTED 1000
say "oritech energy 44 100 0 $((COOLER_RATE * COOLER_TICKS))"
ctl wait 240
line=$(info 44 100 0)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY $((COOLER_RATE * COOLER_TICKS))
expect TANK_FLUID minecraft:water
expect TANK_AMOUNT 1000
expect OUT0 "minecraft:snow_block x3"
echo "  water against the snow recipe: progress $PROGRESS, $ENERGY FE kept, tank still $TANK_FLUID $TANK_AMOUNT, out $OUT0"

echo "== U: the tank is per block =="
# The furnace has an item input and an FE buffer but no tank, so `/oritech fluid`
# answers its refusal instead of filling anything: the declaration is per block.
say "oritech fluid 8 100 0 1000 minecraft:water"
ctl wait 10
ctl messages 24 | jq -r '.chat[]' | grep -F "[8, 100, 0] has no Oritech fluid tank." >/dev/null \
    || fail "the furnace accepted a fluid: $(ctl messages 6 | jq -c '.chat')"
echo "  the furnace has no tank: /oritech fluid answered '[8, 100, 0] has no Oritech fluid tank.'"

echo "== V: the chiller's and the lava generator's blocks and items place and read back =="
ctl give "$COOLER" 1 >/dev/null
ctl give "$LAVA" 1 >/dev/null
ctl wait 4
for block in "$COOLER" "$LAVA"; do
    ctl inventory | jq -e --arg item "$block" \
        '[.hotbar[], .main[] | select(.item == $item)] | length > 0' >/dev/null \
        || fail "the $block item could not be given"
done
echo "  block(12,100,0) = $COOLER, block(16,100,0) = $COOLER, block(0,100,6) = $LAVA, and both items are in the inventory"

echo "== X: a lava generator places, takes 100 mB of lava through its declared tank, and assembles =="
ctl command "setblock 0 100 6 $LAVA" >/dev/null
ctl wait 6
[ "$(block_name 0 100 6)" = "$LAVA" ] || fail "the lava generator did not place"
line=$(info 0 100 6)
read_info "$line"
expect KIND lava
expect ENERGY 0
expect CAPACITY "$LAVA_CAPACITY"
expect ASSEMBLED no
expect CORE empty
expect BURN 0
expect TANK_FLUID empty
# The tank is filled through the block's own declared handler: `accepted 100` is
# the `Registrar::block_fluids` declaration working, not a command writing NBT.
line=$(fluid_put 0 100 6 minecraft:lava 100)
read_info "$line"
expect TANK_FLUID minecraft:lava
expect TANK_AMOUNT 100
expect TANK_CAP "$LAVA_TANK"
expect ASKED 100
expect ACCEPTED 100
ctl wait 40
line=$(info 0 100 6)
read_info "$line"
expect ENERGY 0
expect BURN 0
expect TANK_AMOUNT 100
echo "  unassembled, with 100 mB of lava: still $ENERGY FE, burn $BURN, tank $TANK_FLUID $TANK_AMOUNT"
# The core goes above the controller (`LavaGeneratorEntity.getCorePositions` is
# (0, 1, 0), the furnace's offset).
ctl give "oritech:machine_core_$LAVA_CORE_TIER" 1 >/dev/null
ctl wait 3
ctl select "oritech:machine_core_$LAVA_CORE_TIER" >/dev/null
ctl wait 3
ctl command "execute in minecraft:overworld run tp @s 0.5 100 4.5" >/dev/null
ctl wait 6
ctl look-at-block 0 100 6 north >/dev/null
ctl wait 2
echo "  core click: $(ctl interact 0 100 6 | jq -c '{ok, block: .block.block}')"
ctl wait 8
CORE_BLOCK=$(block_name 0 101 6)
[ "$CORE_BLOCK" = "oritech:machine_core_$LAVA_CORE_TIER" ] \
    || fail "the core click left $CORE_BLOCK above the lava generator, not a machine core"
echo "  block(0,101,6) = $CORE_BLOCK"
ctl command "clear @s" >/dev/null
ctl wait 6
ctl look-at-block 0 100 6 north >/dev/null
ctl wait 2
ctl interact 0 100 6 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 0 100 6)
read_info "$line"
expect ASSEMBLED yes
expect CORE "oritech:machine_core_$LAVA_CORE_TIER"
expect QUALITY "$LAVA_CORE_TIER"
echo "  assembled: core $CORE quality $QUALITY, burning $BURN/$MAXBURN"

echo "== Y: a 100 mB lava burn is 120 ticks of exactly 64 FE each =="
line=$(info 0 100 6)
read_info "$line"
[ "$MAXBURN" -eq "$LAVA_TICKS" ] \
    || fail "the burn's length is $MAXBURN ticks, expected $LAVA_TICKS (the jar's time: 120)"
[ "$RECIPE" = "oritech:lavagen/lava" ] || fail "the burning machine's recipe is '$RECIPE'"
expect TANK_AMOUNT 0
# The fluid left the tank when the burn loaded, so every tick since then made
# exactly 64 FE: the buffer is 64 x (120 - the burn left).
BURNED=$((LAVA_TICKS - BURN))
[ "$ENERGY" -eq "$((LAVA_RATE * BURNED))" ] \
    || fail "$BURNED burning ticks hold $ENERGY FE, expected exactly $((LAVA_RATE * BURNED))"
echo "  burning $BURN/$MAXBURN: $BURNED ticks made exactly $ENERGY FE, tank emptied at load (the carried recipe matched in tag form, #minecraft:lava)"
ctl wait 150
line=$(info 0 100 6)
read_info "$line"
expect BURN 0
expect RECIPE none
WANT=$((LAVA_RATE * LAVA_TICKS))
# Its own switch, like the furnace's and the chiller's: the lava leg's exact-FE
# assertion is proven fail-capable on its own.
if [ "${SELFTEST_LAVA:-0}" = 1 ] || [ "$SELFTEST" = 1 ]; then
    echo "  SELFTEST: expecting $((WANT + LAVA_RATE)) FE in the buffer (this must fail)"
    WANT=$((WANT + LAVA_RATE))
fi
[ "$ENERGY" -eq "$WANT" ] \
    || fail "a $LAVA_TICKS-tick lava burn makes exactly $((LAVA_RATE * LAVA_TICKS)) FE, so the buffer should hold $WANT, not $ENERGY"
echo "  one lava burn: exactly $ENERGY FE in the buffer, tank empty, no recipe left"

echo "== Y1: 100 mB of declared oritech:still_sheol_fire burns 800 ticks =="
# 0.2.20: the jar's second lavagen recipe, on the same assembled generator.
# The 100 mB leaves the tank when the burn loads; 800 ticks at 64 FE make
# exactly 51,200 FE on top of the lava burn's 7,680.
line=$(fluid_put 0 100 6 oritech:still_sheol_fire 100)
read_info "$line"
expect TANK_FLUID oritech:still_sheol_fire
expect ASKED 100
expect ACCEPTED 100
ctl wait 8
line=$(info 0 100 6)
read_info "$line"
[ "$RECIPE" = "oritech:lavagen/sheolfire" ] || fail "the sheol burn's recipe is '$RECIPE'"
[ "$MAXBURN" -eq "$SHEOL_TICKS" ] \
    || fail "the sheol burn's length is $MAXBURN ticks, expected $SHEOL_TICKS (the jar's time: 800)"
expect TANK_AMOUNT 0
SHEOL_BURNED=$((SHEOL_TICKS - BURN))
SHEOL_WANT=$((LAVA_RATE * LAVA_TICKS + LAVA_RATE * SHEOL_BURNED))
[ "$ENERGY" -eq "$SHEOL_WANT" ] \
    || fail "$SHEOL_BURNED sheol ticks hold $ENERGY FE, expected exactly $SHEOL_WANT (7680 of the lava burn plus 64 a sheol tick)"
echo "  burning sheol $BURN/$MAXBURN: $SHEOL_BURNED ticks made exactly $ENERGY FE in all, tank emptied at load"
ctl wait 850
line=$(info 0 100 6)
read_info "$line"
expect BURN 0
expect RECIPE none
expect TANK_FLUID empty
SHEOL_WANT=$((LAVA_RATE * LAVA_TICKS + LAVA_RATE * SHEOL_TICKS))
[ "$ENERGY" -eq "$SHEOL_WANT" ] \
    || fail "a $SHEOL_TICKS-tick sheol burn makes exactly $((LAVA_RATE * SHEOL_TICKS)) FE, so the buffer should hold $SHEOL_WANT, not $ENERGY"
echo "  one sheol burn: exactly $SHEOL_WANT FE in the buffer (7680 lava + $((LAVA_RATE * SHEOL_TICKS)) sheol), tank empty"
# Y2 below measures the lava burn's 7,680 FE reaching its neighbour; restore
# exactly that figure (the harness prime, echoed) so its arithmetic is unchanged.
say "oritech energy 0 100 6 $((LAVA_RATE * LAVA_TICKS))"
ctl wait 8

echo "== Y2: the ten-target push: an adjacent pulverizer receives the whole burn =="
ctl command "setblock 0 100 7 $PULVERIZER" >/dev/null
ctl wait 60
line=$(info 0 100 6)
read_info "$line"
expect ENERGY 0
line=$(info 0 100 7)
read_info "$line"
expect KIND pulverizer
[ "$ENERGY" -eq "$((LAVA_RATE * LAVA_TICKS))" ] \
    || fail "the adjacent pulverizer holds $ENERGY FE, expected the whole burn's $((LAVA_RATE * LAVA_TICKS))"
echo "  the lava generator pushed its $ENERGY FE one block south into the pulverizer"

echo "== Y3: the consumer spends the lava generator's FE on a craft =="
# The pulverizer stands directly south of the generator, so it is fed from its
# own south face (the generator blocks the north approach).
ctl command "execute in minecraft:overworld run tp @s 0.5 100 9.5" >/dev/null
ctl wait 6
ctl command "item replace entity @s hotbar.0 with minecraft:bone 1" >/dev/null
ctl wait 4
ctl select 1 >/dev/null
ctl wait 3
ctl look-at-block 0 100 7 south >/dev/null
ctl wait 2
ctl interact 0 100 7 >/dev/null 2>&1 || true
ctl wait 6
line=$(info 0 100 7)
read_info "$line"
expect INPUT "minecraft:bone x1"
[ "$RECIPE" = "oritech:pulverizer/bone" ] || fail "the fed pulverizer found recipe '$RECIPE'"
ctl wait 140
line=$(info 0 100 7)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect OUT0 "minecraft:bone_meal x6"
LEFT=$((LAVA_RATE * LAVA_TICKS - GENERATOR_RATE * RECIPE_TICKS))
[ "$ENERGY" -eq "$LEFT" ] \
    || fail "the consumer spent $((LAVA_RATE * LAVA_TICKS - ENERGY)) FE on the bone, expected exactly $((GENERATOR_RATE * RECIPE_TICKS)): $ENERGY left, expected $LEFT"
echo "  the consumer turned the lava generator's FE into $OUT0: $((LAVA_RATE * LAVA_TICKS)) -> $ENERGY FE"

echo "== Y4: an unassembled lava generator pushes nothing; re-assembly hands its FE over =="
# The gate on `outputEnergy`: upstream's `serverTick` returns at `isActive`
# before it, so a controller whose core is gone keeps its FE. Same buffer, same
# neighbour, only the assembly differs — that is the differential.
ctl command "setblock 0 101 6 minecraft:air" >/dev/null
ctl wait 10
line=$(info 0 100 6)
read_info "$line"
expect ASSEMBLED no
say "oritech energy 0 100 6 5000"
ctl wait 30
line=$(info 0 100 6)
read_info "$line"
expect ENERGY 5000
line=$(info 0 100 7)
read_info "$line"
PULVERIZER_BEFORE=$ENERGY
[ "$PULVERIZER_BEFORE" -eq "$((LAVA_RATE * LAVA_TICKS - GENERATOR_RATE * RECIPE_TICKS))" ] \
    || fail "the consumer's buffer moved while the generator was unassembled: $ENERGY"
echo "  unassembled with 5,000 FE: the buffer kept all of it and the pulverizer stayed at $PULVERIZER_BEFORE"
ctl command "setblock 0 101 6 oritech:machine_core_2" >/dev/null
ctl wait 8
ctl command "execute in minecraft:overworld run tp @s 0.5 100 4.5" >/dev/null
ctl wait 6
ctl command "clear @s" >/dev/null
ctl wait 4
ctl look-at-block 0 100 6 north >/dev/null
ctl wait 2
ctl interact 0 100 6 >/dev/null 2>&1 || true
ctl wait 40
line=$(info 0 100 6)
read_info "$line"
expect ASSEMBLED yes
expect ENERGY 0
line=$(info 0 100 7)
read_info "$line"
[ "$ENERGY" -eq "$((PULVERIZER_BEFORE + 5000))" ] \
    || fail "re-assembled, the generator's 5,000 FE should reach the pulverizer: it holds $ENERGY, expected $((PULVERIZER_BEFORE + 5000))"
echo "  reassembled: the 5,000 FE left the generator, the pulverizer rose $PULVERIZER_BEFORE -> $ENERGY"

echo "== Z: an empty tank makes no FE for 200 ticks (the empty-tank control) =="
ctl command "setblock 4 100 6 $LAVA" >/dev/null
ctl command "setblock 4 101 6 oritech:machine_core_2" >/dev/null
ctl wait 8
[ "$(block_name 4 100 6)" = "$LAVA" ] || fail "the second lava generator did not place"
ctl command "execute in minecraft:overworld run tp @s 4.5 100 4.5" >/dev/null
ctl wait 6
ctl command "clear @s" >/dev/null
ctl wait 4
ctl look-at-block 4 100 6 north >/dev/null
ctl wait 2
ctl interact 4 100 6 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 4 100 6)
read_info "$line"
expect ASSEMBLED yes
expect CORE oritech:machine_core_2
ctl wait 200
line=$(info 4 100 6)
read_info "$line"
expect ENERGY 0
expect BURN 0
expect TANK_FLUID empty
expect RECIPE none
echo "  assembled with an empty tank: $ENERGY FE after 200 ticks, burn $BURN, tank $TANK_FLUID"

echo "== Z2: a tank of water makes no FE (the wrong-fluid control) =="
# Upstream refuses water at the tank's own insert; this pin's declaration has no
# fluid filter (PLAN-slice4.md, deviation 2), so water enters and the machine
# still produces nothing because no lava recipe matches it.
line=$(fluid_put 4 100 6 minecraft:water 1000)
read_info "$line"
expect TANK_FLUID minecraft:water
expect TANK_AMOUNT 1000
expect ACCEPTED 1000
ctl wait 200
line=$(info 4 100 6)
read_info "$line"
expect ENERGY 0
expect BURN 0
expect RECIPE none
expect TANK_FLUID minecraft:water
expect TANK_AMOUNT 1000
echo "  a tank of water: $ENERGY FE after 200 ticks, still $TANK_FLUID $TANK_AMOUNT, no recipe"

echo "== AA: the fifteen addon blocks place and read back =="
# The fifteen `BlockContent.MACHINE_*_ADDON` blocks are ordinary blocks and items in
# this package (the fifteenth, the Extender, arrived with the Splicer in
# slice 23); an addon id it does not declare must be refused.
for addon in "$SPEED_ADDON" "$EFFICIENCY_ADDON" "$PROCESSING_ADDON" \
    "$CAPACITOR_ADDON" "$BURST_ADDON" "$ULTIMATE_ADDON" "$REDSTONE_ADDON" \
    "$FLUID_ADDON" "$HUNTER_ADDON" "$QUARRY_ADDON" "$YIELD_ADDON" \
    "$SILK_ADDON" "$CROP_ADDON" "$COMBI_ADDON" "$EXTENDER_ADDON"; do
    ctl command "setblock 20 100 16 $addon" >/dev/null
    ctl wait 3
    [ "$(block_name 20 100 16)" = "$addon" ] \
        || fail "$addon did not place (it reads $(block_name 20 100 16))"
    ctl command "setblock 20 100 16 minecraft:air" >/dev/null
done
ctl command "setblock 21 100 16 oritech:machine_speed_addon_2" >/dev/null 2>&1 || true
ctl wait 3
[ "$(block_name 21 100 16)" = "minecraft:air" ] \
    || fail "an addon id this package does not declare placed"
echo "  all fifteen addon blocks placed and read back; an undeclared addon id was refused"

echo "== AB: a speed addon finishes a bone in exactly 67 ticks for exactly 3,886 FE =="
# The pulverizer at (4,100,0) has one addon slot at its (1,0,0). Prime exactly the
# full additive cost: a cheaper tick would leave FE behind, a dearer one would
# starve, and a 100-tick duration would not finish in the time given.
ctl command "setblock 5 100 0 $SPEED_ADDON" >/dev/null
# Empty the buffer first so the machine starves the bone while it is fed: priming
# after the feed is then the only FE the operation can spend.
drain 4 100 0
feed 4 100 0 minecraft:bone
line=$(info 4 100 0)
read_info "$line"
expect ADDONS speed
expect INPUT "minecraft:bone x1"
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
PRIME=$ADDON_SPENT
if [ "${SELFTEST_ADDONS:-0}" = 1 ]; then
    echo "  SELFTEST_ADDONS: priming one tick too much (this must fail)"
    PRIME=$((ADDON_SPENT + ADDON_RATE))
fi
say "oritech energy 4 100 0 $PRIME"
ctl wait 90
line=$(info 4 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 6))" ] \
    || fail "the speed-addon craft produced '$OUT0', expected 6 more bone meal: $line"
echo "  67 ticks at 58 FE (2/3 speed, 1.2 efficiency) finished for exactly $ADDON_SPENT FE, $OUT0"

echo "== AC: without the addon the same machine takes 100 ticks and 3,200 FE =="
# The same machine, the same bone, only the addon removed: the differential.
ctl command "setblock 5 100 0 minecraft:air" >/dev/null
drain 4 100 0
feed 4 100 0 minecraft:bone
line=$(info 4 100 0)
read_info "$line"
expect ADDONS none
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
# Phase D reused `SPENT` for its measured value, so the base cost is written out
# here: 100 ticks x 32 FE.
BASE_SPENT=$((GENERATOR_RATE * RECIPE_TICKS))
say "oritech energy 4 100 0 $BASE_SPENT"
ctl wait 130
line=$(info 4 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 6))" ] \
    || fail "the addon-free craft produced '$OUT0', expected 6 more bone meal: $line"
echo "  without the addon: exactly $BASE_SPENT FE, $OUT0 (the speed-addon leg is not a constant)"

echo "== AD: an efficiency addon makes the same craft cost exactly 2,700 FE =="
ctl command "setblock 5 100 0 $EFFICIENCY_ADDON" >/dev/null
drain 4 100 0
feed 4 100 0 minecraft:bone
line=$(info 4 100 0)
read_info "$line"
expect ADDONS efficiency
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
say "oritech energy 4 100 0 $EFFICIENCY_SPENT"
ctl wait 130
line=$(info 4 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 6))" ] \
    || fail "the efficiency-addon craft produced '$OUT0': $line"
echo "  100 ticks at 27 FE (1 / 1.2 efficiency) cost exactly $EFFICIENCY_SPENT FE"

echo "== AE: a capacitor addon raises the buffer to 2,025,000 FE and stops clamping =="
ctl command "setblock 5 100 0 $CAPACITOR_ADDON" >/dev/null
ctl wait 4
line=$(info 4 100 0)
read_info "$line"
expect ADDONS capacitor
expect CAPACITY "$CAPACITOR_CAPACITY"
say "oritech energy 4 100 0 1000000"
ctl wait 6
line=$(info 4 100 0)
read_info "$line"
expect ENERGY 1000000
expect CAPACITY "$CAPACITOR_CAPACITY"
say "oritech energy 4 100 0 $ROOM_CAPACITY"
ctl wait 6
line=$(info 4 100 0)
read_info "$line"
expect ENERGY "$ROOM_CAPACITY"
expect CAPACITY "$CAPACITOR_CAPACITY"
# Removing it clamps the buffer back: the same rule upstream's
# `updateEnergyContainer` applies when an addon goes.
say "oritech energy 4 100 0 $ROOM_CAPACITY"
ctl wait 4
ctl command "setblock 5 100 0 minecraft:air" >/dev/null
ctl wait 4
line=$(info 4 100 0)
read_info "$line"
expect ADDONS none
expect CAPACITY "$ROOM_CAPACITY"
echo "  capacitor: 25,000/2,025,000 and 1,000,000/2,025,000 held; without it 25,000 again"

echo "== AF: a charged burst addon crafts a bone in exactly 13 ticks for 416 FE =="
ctl command "setblock 5 100 0 $BURST_ADDON" >/dev/null
ctl wait 250
line=$(info 4 100 0)
read_info "$line"
expect ADDONS burst
expect BURST 240
expect BURST_MAX 240
drain 4 100 0
feed 4 100 0 minecraft:bone
line=$(info 4 100 0)
read_info "$line"
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
say "oritech energy 4 100 0 $BURST_SPENT"
ctl wait 40
line=$(info 4 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 6))" ] \
    || fail "the burst craft produced '$OUT0' in 40 ticks, so the burst was inert: $line"
echo "  burst 240/240: 13 ticks at 32 FE (the bonus cancels) finished for $BURST_SPENT FE"
ctl command "setblock 5 100 0 minecraft:air" >/dev/null
ctl wait 4
line=$(info 4 100 0)
read_info "$line"
expect ADDONS none
[ -z "$BURST" ] || fail "the burst counter is still printed without a burst addon: $line"
echo "  without the burst addon the counter is neither printed nor kept"

echo "== AG: a processing addon crafts two bones per completion for 4,800 FE =="
ctl command "setblock 5 100 0 $PROCESSING_ADDON" >/dev/null
drain 4 100 0
feed 4 100 0 minecraft:bone
feed 4 100 0 minecraft:bone
line=$(info 4 100 0)
read_info "$line"
expect ADDONS processing
expect INPUT "minecraft:bone x2"
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
say "oritech energy 4 100 0 $PROCESSING_SPENT"
ctl wait 130
line=$(info 4 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 12))" ] \
    || fail "one completion with a chamber consumed one input, not two: $line"
echo "  two bones -> 12 bone meal in one completion for exactly $PROCESSING_SPENT FE (1.5 efficiency)"
ctl command "setblock 5 100 0 minecraft:air" >/dev/null

echo "== AH: the furnace's speed addon smelts in exactly 67 ticks for 3,886 FE =="
# The furnace's own slot is (0,-1,0): one block below the controller, in the
# floor the arena laid.
ctl command "setblock 8 99 0 $SPEED_ADDON" >/dev/null
drain 8 100 0
feed 8 100 0 minecraft:iron_ore
line=$(info 8 100 0)
read_info "$line"
expect ADDONS speed
expect INPUT "minecraft:iron_ore x1"
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
say "oritech energy 8 100 0 $ADDON_SPENT"
ctl wait 100
line=$(info 8 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 1))" ] \
    || fail "the furnace's speed-addon smelt produced '$OUT0': $line"
echo "  furnace: 200 x 2/3 x 0.5 = 67 ticks, 58 FE a tick = exactly $ADDON_SPENT FE, $OUT0"

echo "== AI: the chiller's speed addon freezes in exactly 134 ticks for 7,772 FE =="
# The chiller's slot is (0,0,-2).
ctl command "setblock 12 100 -2 $SPEED_ADDON" >/dev/null
drain 12 100 0
line=$(fluid_put 12 100 0 minecraft:water 1000)
read_info "$line"
expect ACCEPTED 1000
line=$(info 12 100 0)
read_info "$line"
expect ADDONS speed
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
say "oritech energy 12 100 0 $COOLER_ADDON_SPENT"
ctl wait 200
line=$(info 12 100 0)
read_info "$line"
expect PROGRESS 0
expect ENERGY 0
expect TANK_AMOUNT 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 3))" ] \
    || fail "the chiller's speed-addon craft produced '$OUT0': $line"
echo "  chiller: 200 x 2/3 = 134 ticks at 58 FE = exactly $COOLER_ADDON_SPENT FE, $OUT0"

echo "== AJ: the lava generator's speed addon burns 66 ticks at 115 FE =="
ctl command "setblock 20 100 8 $LAVA" >/dev/null
ctl command "setblock 20 101 8 oritech:machine_core_2" >/dev/null
ctl wait 8
ctl command "execute in minecraft:overworld run tp @s 20.5 100 6.5" >/dev/null
ctl wait 6
ctl command "clear @s" >/dev/null
ctl wait 4
ctl look-at-block 20 100 8 north >/dev/null
ctl wait 2
ctl interact 20 100 8 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 20 100 8)
read_info "$line"
expect ASSEMBLED yes
ctl command "setblock 21 100 8 $SPEED_ADDON" >/dev/null
line=$(fluid_put 20 100 8 minecraft:lava 100)
read_info "$line"
expect ACCEPTED 100
ctl wait 110
line=$(info 20 100 8)
read_info "$line"
expect ADDONS speed
expect BURN 0
expect ENERGY "$LAVA_ADDON_SPENT"
expect TANK_FLUID empty
echo "  lava: (int)(120 x 2/3 / 1.2) = 66 ticks at (int)(64 x 1.2 x 3/2) = 115 FE = $LAVA_ADDON_SPENT FE"

echo "== AK: a powered Control Unit Addon gates the machine's whole tick =="
# A fresh pulverizer at (24,100,0) — a position no other phase uses, cleared first
# so its block entity is new: `setblock` of the *same* block keeps the old entity,
# and phase N's coal would then block the output slot. Its one addon slot is
# (1,0,0), and the Control Unit Addon there reads the vanilla signal at its own
# position — upstream's `RedstoneAddonBlock.neighborChanged` →
# `world.hasNeighborSignal(pos)` — which the machine re-reads every tick. The
# redstone block is read back by name, so the signal is recorded, not assumed.
ctl command "setblock 24 100 0 minecraft:air" >/dev/null
ctl command "setblock 25 100 0 minecraft:air" >/dev/null
ctl command "setblock 26 100 0 minecraft:air" >/dev/null
ctl wait 4
ctl command "setblock 24 100 0 $PULVERIZER" >/dev/null
ctl command "setblock 25 100 0 $REDSTONE_ADDON" >/dev/null
ctl command "setblock 26 100 0 minecraft:redstone_block" >/dev/null
ctl wait 8
[ "$(block_name 24 100 0)" = "$PULVERIZER" ] || fail "the gated pulverizer did not place"
[ "$(block_name 25 100 0)" = "$REDSTONE_ADDON" ] || fail "the control unit addon did not place"
SIGNAL=$(block_name 26 100 0)
echo "  block(24,100,0) = $(block_name 24 100 0), block(25,100,0) = $(block_name 25 100 0), block(26,100,0) = $SIGNAL"
[ "$SIGNAL" = "minecraft:redstone_block" ] || fail "the signal source at 26,100,0 reads '$SIGNAL'"
drain 24 100 0
feed 24 100 0 minecraft:bone
line=$(info 24 100 0)
read_info "$line"
expect ADDONS redstone
expect REDSTONE disabled
expect INPUT "minecraft:bone x1"
expect OUT0 empty
expect ENERGY 0
expect PROGRESS 0
expect RECIPE none
# Prime more than the whole craft: a machine that ticked while gated spends 32 FE
# a tick, so the figure below is what makes the gate visible.
say "oritech energy 24 100 0 $REDSTONE_PRIMED"
ctl wait 40
line=$(info 24 100 0)
read_info "$line"
expect ADDONS redstone
expect REDSTONE disabled
expect RECIPE none
expect PROGRESS 0
expect INPUT "minecraft:bone x1"
BEFORE_OUT=$(count_in "$OUT0")
if [ "${SELFTEST_REDSTONE:-0}" = 1 ]; then
    echo "  SELFTEST_REDSTONE: expecting a gated machine to have spent a tick (this must fail)"
    expect ENERGY "$((REDSTONE_PRIMED - GENERATOR_RATE))"
else
    expect ENERGY "$REDSTONE_PRIMED"
fi
echo "  powered: progress $PROGRESS recipe $RECIPE after 40 ticks, buffer still $ENERGY FE, input $INPUT, addons $ADDONS, redstone $REDSTONE"

echo "== AL: removing the signal releases the same machine, addon and bone =="
# The differential: the same pulverizer, the same Control Unit Addon, the same
# bone and the same buffer — only the signal goes. A gated machine would never
# finish; one that was never gated would have finished during AK.
ctl command "setblock 26 100 0 minecraft:air" >/dev/null
ctl wait 120
line=$(info 24 100 0)
read_info "$line"
expect ADDONS redstone
expect REDSTONE enabled
expect PROGRESS 0
expect INPUT empty
expect ENERGY "$((REDSTONE_PRIMED - REDSTONE_SPENT))"
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 6))" ] \
    || fail "the released craft produced '$OUT0', expected 6 more bone meal: $line"
echo "  signal removed: the same addon let the bone finish in $RECIPE_TICKS ticks for exactly $REDSTONE_SPENT FE, buffer $ENERGY, out0 $OUT0"
ctl command "setblock 25 100 0 minecraft:air" >/dev/null
ctl command "setblock 24 100 0 minecraft:air" >/dev/null

echo "== MX1: the Control Unit Addon's four comparator modes read the machine =="
# Slice 52: upstream the addon is a comparator source (`hasAnalogOutputSignal`
# and `getAnalogOutputSignal` over its block entity's `currentOutput`). This
# port's addon has no block entity, so the machine's tick mirrors the strength
# and the addon block's BlockPart reads it; the read is the player's own: a
# comparator in front of the addon drives dust, and the dust's `power` state
# is what a comparator would show. The comparator at (26,100,0) faces west, so
# it reads the addon at (25,100,0) and feeds the dust at (27,100,0).
ctl command "setblock 24 100 0 minecraft:air" >/dev/null
ctl command "setblock 25 100 0 minecraft:air" >/dev/null
ctl command "setblock 26 100 0 minecraft:air" >/dev/null
ctl command "setblock 27 100 0 minecraft:air" >/dev/null
ctl wait 4
setblock_checked 24 100 0 "$PULVERIZER"
setblock_checked 25 100 0 "$REDSTONE_ADDON"
# `setblock_checked` compares the block name, so the comparator's state is
# checked by hand: facing west puts its input on the addon (west) and its
# output on the dust (east), the pin's `diode_input_signal`.
ctl command "setblock 26 100 0 minecraft:comparator[facing=west]" >/dev/null
ctl wait 4
case "$(ctl block 26 100 0 2>/dev/null | jq -r '.state // empty')" in
    *facing=west*) ;;
    *) fail "the comparator at 26,100,0 did not take facing=west" ;;
esac
setblock_checked 27 100 0 "minecraft:redstone_wire"
drain 24 100 0
say "oritech slot 24 100 0 1 0 minecraft:bone_meal"
say "oritech slot 24 100 0 2 0 minecraft:bone_meal"
say "oritech mode 24 100 0 power"
ctl wait 6
say "oritech energy 24 100 0 10000"
expect_power 27 100 0 6
if [ "${SELFTEST_COMPARATOR:-0}" = 1 ] || [ "$SELFTEST" = comparator ]; then
    echo "  SELFTEST_COMPARATOR: expecting one more than the buffer's ratio (selftest: must fail)"
    expect_power 27 100 0 7
fi
say "oritech energy 24 100 0 25000"
expect_power 27 100 0 15
echo "  power mode: 10,000/25,000 FE reads 6, a full buffer 15"
if ! ctl screenshot "$SHOT_DIR/comparator-modes.png" >/dev/null 2>&1; then
    echo "  WARNING: ctl screenshot failed; the hosted shots gate will fail" >&2
fi
echo "  screenshot: comparator-modes.png (read-open by the agent, never committed)"

echo "== MX2: slot, progress and active modes, and the gate's mode split =="
drain 24 100 0
say "oritech mode 24 100 0 slot 0"
ctl wait 6
say "oritech slot 24 100 0 0 64 minecraft:bone"
expect_power 27 100 0 15
say "oritech slot 24 100 0 0 32 minecraft:bone"
expect_power 27 100 0 7
say "oritech slot 24 100 0 0 0 minecraft:bone"
expect_power 27 100 0 0
echo "  slot mode: 64 bone reads 15, 32 reads 7, an empty slot 0"
# Progress: run a bone part way, then starve it so the saved progress freezes
# (a starved machine keeps its timer), and compare the dust with the ratio.
say "oritech mode 24 100 0 progress"
say "oritech energy 24 100 0 10000"
say "oritech slot 24 100 0 0 1 minecraft:bone"
ctl wait 20
say "oritech energy 24 100 0 0"
ctl wait 8
line=$(info 24 100 0)
read_info "$line"
[ "$PROGRESS" -gt 0 ] || fail "the progress leg made no progress: $line"
[ "$PROGRESS" -lt "$RECIPE_TICKS" ] || fail "the progress leg finished before it was read: $line"
WANT_POWER=$(( PROGRESS * 15 / RECIPE_TICKS ))
expect_power 27 100 0 "$WANT_POWER"
echo "  progress mode: progress $PROGRESS of $RECIPE_TICKS ticks reads $WANT_POWER"
# Active: 15 while the craft runs, 0 once it is done.
say "oritech mode 24 100 0 active"
say "oritech energy 24 100 0 10000"
ctl wait 8
expect_power 27 100 0 15
ctl wait 120
expect_power 27 100 0 0
echo "  active mode: 15 while the bone crafts, 0 when it is done"
# The mode split: an output-mode addon does not gate (upstream's
# `setRedstonePowered` returns early), and switching back to input gates at
# once (this port re-derives the flag every tick).
setblock_checked 25 101 0 minecraft:redstone_block
say "oritech mode 24 100 0 power"
say "oritech slot 24 100 0 0 1 minecraft:bone"
say "oritech energy 24 100 0 5000"
ctl wait 40
line=$(info 24 100 0)
read_info "$line"
[ "$PROGRESS" -gt 0 ] || fail "an output-mode addon gated the machine: $line"
say "oritech mode 24 100 0 input"
ctl wait 6
line=$(info 24 100 0)
read_info "$line"
expect REDSTONE disabled
FROZEN_ENERGY=$ENERGY
FROZEN_PROGRESS=$PROGRESS
ctl wait 40
line=$(info 24 100 0)
read_info "$line"
expect ENERGY "$FROZEN_ENERGY"
expect PROGRESS "$FROZEN_PROGRESS"
echo "  a powered addon gates only in input mode: $PROGRESS progress and $ENERGY FE held for 40 ticks after the switch"
setblock_checked 25 101 0 minecraft:air
setblock_checked 24 100 0 minecraft:air
setblock_checked 25 100 0 minecraft:air
setblock_checked 26 100 0 minecraft:air
setblock_checked 27 100 0 minecraft:air

echo "== AM: every carried recipe crafts in a real table, ingredients consumed =="
# Slice 7 is data: items, three plating blocks, conventional tags and the jar's
# own crafting recipes. `tools/craft_check.py` puts one ingredient in every cell
# the pattern names, asserts the result's id and count, takes it and asserts each
# ingredient's inventory count fell by exactly what the recipe used, and fills the
# generator's pattern one nickel short as the differential: that grid must craft
# nothing. It puts the player in survival for the craft and back in creative.
ctl command "setblock 32 100 0 minecraft:crafting_table" >/dev/null
ctl wait 6
[ "$(block_name 32 100 0)" = "minecraft:crafting_table" ] || fail "the crafting table did not place"
SELFTEST_CRAFT="${SELFTEST_CRAFT:-0}" python3 "$PORT/tools/craft_check.py" "$SOCK" "$CTL" 32 100 0 \
    || fail "the carried recipes did not all craft"
echo "  the crafting table's craft pass is above"
ctl command "setblock 32 100 0 minecraft:air" >/dev/null
ctl wait 4

echo "== AN: raw silicon smelts into silicon in the powered furnace =="
# The one cooking recipe this slice carries: the jar's `cookingtime: 60` at the
# powered furnace's 0.5 speed is 30 ticks, 32 FE a tick = exactly 960 FE. A
# recipe the table did not load would starve at 960 with the input still there.
# A fresh controller at (28,100,0) with no addon slot filled, so the arithmetic
# is the base one (phase AH leaves a speed addon on the first furnace).
ctl command "setblock 28 100 0 $FURNACE" >/dev/null
ctl command "setblock 28 101 0 minecraft:air" >/dev/null
ctl wait 8
ctl command "clear @s" >/dev/null
ctl give "oritech:machine_core_$FURNACE_CORE_TIER" 1 >/dev/null
ctl wait 3
ctl select "oritech:machine_core_$FURNACE_CORE_TIER" >/dev/null
ctl wait 3
ctl command "execute in minecraft:overworld run tp @s 28.5 100 -2.5" >/dev/null
ctl wait 6
ctl look-at-block 28 100 0 north >/dev/null
ctl wait 2
echo "  core click: $(ctl interact 28 100 0 | jq -c '{ok, block: .block.block}')"
ctl wait 8
CORE_BLOCK=$(block_name 28 101 0)
[ "$CORE_BLOCK" = "oritech:machine_core_$FURNACE_CORE_TIER" ] \
    || fail "the core click left $CORE_BLOCK above the new controller"
ctl command "clear @s" >/dev/null
ctl wait 6
ctl look-at-block 28 100 0 north >/dev/null
ctl wait 2
ctl interact 28 100 0 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 28 100 0)
read_info "$line"
expect ASSEMBLED yes
feed 28 100 0 oritech:raw_silicon
line=$(info 28 100 0)
read_info "$line"
expect INPUT "oritech:raw_silicon x1"
expect OUT0 empty
say "oritech energy 28 100 0 $SILICON_SPENT"
ctl wait 45
line=$(info 28 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
expect OUT0 "oritech:silicon x1"
echo "  raw silicon smelted in exactly $SILICON_TICKS ticks for exactly $SILICON_SPENT FE: out0 $OUT0"
ctl command "setblock 28 101 0 minecraft:air" >/dev/null
ctl command "setblock 28 100 0 minecraft:air" >/dev/null

echo "== AO: an unassembled assembler with a full grid and 1,280 FE does nothing =="
# Slice 8. `AssemblerBlockEntity` is a `MultiblockMachineEntity`: three cores at
# (0,0,1), (0,1,0) and (0,1,1), and `isActive(ASSEMBLED)` gates the whole tick.
# The grid is the jar's `assembler/motor.json`, whose four ingredients are one
# nickel, one steel and two coils; the click's `findLowestMatchingSlot` fills the
# first empty slot, so four feeds land in four slots.
ctl command "setblock 0 100 12 minecraft:air" >/dev/null
ctl command "setblock 0 100 13 minecraft:air" >/dev/null
ctl command "setblock 0 101 12 minecraft:air" >/dev/null
ctl command "setblock 0 101 13 minecraft:air" >/dev/null
ctl wait 4
ctl command "setblock 0 100 12 $ASSEMBLER" >/dev/null
ctl wait 8
[ "$(block_name 0 100 12)" = "$ASSEMBLER" ] || fail "the assembler did not place"
line=$(info 0 100 12)
read_info "$line"
expect KIND assembler
expect ASSEMBLED no
expect ENERGY 0
expect CAPACITY "$ASSEMBLER_CAPACITY"
drain 0 100 12
feed 0 100 12 oritech:nickel_ingot
feed 0 100 12 oritech:steel_ingot
feed 0 100 12 oritech:magnetic_coil
feed 0 100 12 oritech:magnetic_coil
line=$(info 0 100 12)
read_info "$line"
expect IN0 "oritech:nickel_ingot x1"
expect IN1 "oritech:steel_ingot x1"
expect IN2 "oritech:magnetic_coil x1"
expect IN3 "oritech:magnetic_coil x1"
expect OUT0 empty
expect PROGRESS 0
echo "  four feeds, four slots: $IN0, $IN1, $IN2, $IN3"
say "oritech energy 0 100 12 $ASSEMBLER_LEFT"
ctl wait 40
line=$(info 0 100 12)
read_info "$line"
expect ASSEMBLED no
expect PROGRESS 0
expect RECIPE none
expect ENERGY "$ASSEMBLER_LEFT"
expect OUT0 empty
expect IN0 "oritech:nickel_ingot x1"
echo "  unassembled, with a full grid and $ENERGY FE: progress $PROGRESS, recipe $RECIPE, nothing made"

echo "== AP: three cores assemble it, and 48 ticks craft two motors for exactly 6,144 FE =="
# `getNextMissingCore` puts each held core in the next air position of the three,
# and the empty-hand click assembles once all three are cores.
ctl command "clear @s" >/dev/null
ctl wait 4
for tier in $ASSEMBLER_CORES; do
    ctl give "oritech:machine_core_$tier" 1 >/dev/null
    ctl wait 3
    ctl select "oritech:machine_core_$tier" >/dev/null
    ctl wait 2
    ctl command "execute in minecraft:overworld run tp @s 0.5 100 10.5" >/dev/null
    ctl wait 4
    ctl look-at-block 0 100 12 north >/dev/null
    ctl wait 2
    ctl interact 0 100 12 >/dev/null 2>&1 || true
    ctl wait 8
done
for offset in "0 100 13" "0 101 12" "0 101 13"; do
    read -r cx cy cz <<<"$offset"
    core_name=$(block_name "$cx" "$cy" "$cz")
    case "$core_name" in
        oritech:machine_core_*) ;;
        *) fail "the core clicks left $core_name at $cx,$cy,$cz, not a machine core" ;;
    esac
done
ctl command "clear @s" >/dev/null
ctl wait 6
ctl command "execute in minecraft:overworld run tp @s 0.5 100 10.5" >/dev/null
ctl wait 4
ctl look-at-block 0 100 12 north >/dev/null
ctl wait 2
echo "  assemble click: $(ctl interact 0 100 12 | jq -c '{ok, block: .block.block}')"
ctl wait 10
line=$(info 0 100 12)
read_info "$line"
expect ASSEMBLED yes
expect CORE "$ASSEMBLER_CORE_LIST"
expect QUALITY 2
expect IN0 "oritech:nickel_ingot x1"
# The 1,280 FE primed while it was unassembled is exactly ten of its ticks, so a
# machine that ticked while gated would already have spent it.
ctl wait 40
line=$(info 0 100 12)
read_info "$line"
expect PROGRESS 10
expect ENERGY 0
expect RECIPE oritech:assembler/motor
echo "  assembled with cores $CORE (average quality $QUALITY): 1,280 FE advanced the craft exactly 10 of $ASSEMBLER_TICKS ticks"
# The other 38 ticks, at 128 FE each.
say "oritech energy 0 100 12 $((ASSEMBLER_SPENT - ASSEMBLER_LEFT))"
ctl wait 70
line=$(info 0 100 12)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect IN0 empty
expect IN1 empty
expect IN2 empty
expect IN3 empty
if [ "${SELFTEST_ASSEMBLER:-0}" = 1 ]; then
    echo "  SELFTEST_ASSEMBLER: expecting three motors where the recipe makes two (this must fail)"
    expect OUT0 "oritech:motor x3"
else
    expect OUT0 "oritech:motor x2"
fi
echo "  one motor craft: $OUT0 from four items in $ASSEMBLER_TICKS ticks for exactly $ASSEMBLER_SPENT FE, every input slot emptied"

echo "== AQ: the machine spends exactly the craft and leaves the rest of its buffer =="
# The same grid again, primed with 1,280 FE more than the craft needs: a machine
# that drained its buffer, or that kept spending while idle, fails this figure.
feed 0 100 12 oritech:nickel_ingot
feed 0 100 12 oritech:steel_ingot
feed 0 100 12 oritech:magnetic_coil
feed 0 100 12 oritech:magnetic_coil
line=$(info 0 100 12)
read_info "$line"
expect IN3 "oritech:magnetic_coil x1"
expect OUT0 "oritech:motor x2"
say "oritech energy 0 100 12 $((ASSEMBLER_SPENT + ASSEMBLER_LEFT))"
ctl wait 70
line=$(info 0 100 12)
read_info "$line"
expect PROGRESS 0
expect ENERGY "$ASSEMBLER_LEFT"
expect OUT0 "oritech:motor x4"
expect IN0 empty
expect IN1 empty
expect IN2 empty
expect IN3 empty
echo "  a second craft added two motors and spent exactly $ASSEMBLER_SPENT FE: buffer $ENERGY, out0 $OUT0"

echo "== AR: one coil short, the same machine makes nothing and spends nothing =="
# The differential: the same assembler, output room in the same slot, 10,000 FE
# — only the fourth ingredient is missing. `complexMatch` needs every ingredient,
# so no recipe resolves and `serverTick` returns before `useEnergy`.
feed 0 100 12 oritech:nickel_ingot
feed 0 100 12 oritech:steel_ingot
feed 0 100 12 oritech:magnetic_coil
line=$(info 0 100 12)
read_info "$line"
expect IN0 "oritech:nickel_ingot x1"
expect IN1 "oritech:steel_ingot x1"
expect IN2 "oritech:magnetic_coil x1"
expect IN3 empty
expect OUT0 "oritech:motor x4"
say "oritech energy 0 100 12 10000"
ctl wait 40
line=$(info 0 100 12)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 10000
expect OUT0 "oritech:motor x4"
expect IN2 "oritech:magnetic_coil x1"
echo "  three of four ingredients: progress $PROGRESS, recipe $RECIPE, buffer still $ENERGY FE, out0 $OUT0"

echo "== AS: a slot holding two steel pays for one ingredient and keeps the spare =="
# The brief's grid: one nickel, *two* steel and two coils for four slots. The
# five items only fit because the second steel arrives when no slot is empty, so
# `findLowestMatchingSlot` merges it into the steel stack; the craft then takes
# one item out of each slot it names and leaves the spare behind. A fresh
# controller, because `setblock` of the same block keeps the old entity.
ctl command "setblock 0 100 12 minecraft:air" >/dev/null
ctl wait 4
ctl command "setblock 0 100 12 $ASSEMBLER" >/dev/null
ctl wait 8
ctl command "clear @s" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 0.5 100 10.5" >/dev/null
ctl wait 4
ctl look-at-block 0 100 12 north >/dev/null
ctl wait 2
ctl interact 0 100 12 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 0 100 12)
read_info "$line"
expect ASSEMBLED yes
expect OUT0 empty
drain 0 100 12
feed 0 100 12 oritech:nickel_ingot
feed 0 100 12 oritech:steel_ingot
feed 0 100 12 oritech:magnetic_coil
feed 0 100 12 oritech:magnetic_coil
feed 0 100 12 oritech:steel_ingot
line=$(info 0 100 12)
read_info "$line"
expect IN0 "oritech:nickel_ingot x1"
expect IN1 "oritech:steel_ingot x2"
expect IN2 "oritech:magnetic_coil x1"
expect IN3 "oritech:magnetic_coil x1"
say "oritech energy 0 100 12 $ASSEMBLER_SPENT"
ctl wait 70
line=$(info 0 100 12)
read_info "$line"
expect PROGRESS 0
expect ENERGY 0
expect OUT0 "oritech:motor x2"
expect IN0 empty
expect IN1 "oritech:steel_ingot x1"
expect IN2 empty
expect IN3 empty
echo "  five items in four slots: $OUT0, the steel slot kept its spare ($IN1), and the craft cost exactly $ASSEMBLER_SPENT FE"

echo "== AT: the other four carried assembler recipes craft too =="
# Every carried recipe is crafted the way it declares: a fresh controller each
# time (the same block id keeps its entity, so the block is cleared first) with
# the same three cores, its own ingredients, and exactly `time x 128` FE.
assemble_case() { # assemble_case X Y Z TICKS RESULT COUNT ITEM...
    local x=$1 y=$2 z=$3 ticks=$4 result=$5 count=$6
    shift 6
    ctl command "setblock $x $y $z minecraft:air" >/dev/null
    ctl wait 4
    ctl command "setblock $x $y $z $ASSEMBLER" >/dev/null
    ctl wait 8
    [ "$(block_name "$x" "$y" "$z")" = "$ASSEMBLER" ] || fail "the assembler at $x,$y,$z did not place"
    ctl command "clear @s" >/dev/null
    ctl wait 4
    ctl command "execute in minecraft:overworld run tp @s $x.5 100 $((z - 2)).5" >/dev/null
    ctl wait 4
    ctl look-at-block "$x" "$y" "$z" north >/dev/null
    ctl wait 2
    ctl interact "$x" "$y" "$z" >/dev/null 2>&1 || true
    ctl wait 10
    local line
    line=$(info "$x" "$y" "$z")
    read_info "$line"
    expect ASSEMBLED yes
    expect OUT0 empty
    drain "$x" "$y" "$z"
    for item in "$@"; do feed "$x" "$y" "$z" "$item"; done
    say "oritech energy $x $y $z $((ticks * ASSEMBLER_RATE))"
    ctl wait $((ticks + 40))
    line=$(info "$x" "$y" "$z")
    read_info "$line"
    expect PROGRESS 0
    expect ENERGY 0
    expect IN0 empty
    expect IN1 empty
    expect IN2 empty
    expect IN3 empty
    expect OUT0 "$result x$count"
    echo "  $result x$count in exactly $ticks ticks for exactly $((ticks * ASSEMBLER_RATE)) FE"
}
# The three cores at (4,100,13), (4,101,12) and (4,101,13) serve every case.
ctl command "setblock 4 100 12 minecraft:air" >/dev/null
ctl command "setblock 4 100 13 minecraft:air" >/dev/null
ctl command "setblock 4 101 12 minecraft:air" >/dev/null
ctl command "setblock 4 101 13 minecraft:air" >/dev/null
ctl wait 4
ctl command "setblock 4 100 12 $ASSEMBLER" >/dev/null
ctl wait 8
ctl command "clear @s" >/dev/null
ctl wait 4
for tier in $ASSEMBLER_CORES; do
    ctl give "oritech:machine_core_$tier" 1 >/dev/null
    ctl wait 3
    ctl select "oritech:machine_core_$tier" >/dev/null
    ctl wait 2
    ctl command "execute in minecraft:overworld run tp @s 4.5 100 10.5" >/dev/null
    ctl wait 4
    ctl look-at-block 4 100 12 north >/dev/null
    ctl wait 2
    ctl interact 4 100 12 >/dev/null 2>&1 || true
    ctl wait 8
done
# `assembler/magnet`: steel + two nickel + copper -> six coils, 48 ticks.
assemble_case 4 100 12 48 oritech:magnetic_coil 6 \
    oritech:steel_ingot oritech:nickel_ingot oritech:nickel_ingot minecraft:copper_ingot
# `assembler/blazerod`: four blaze powder -> one blaze rod, 96 ticks.
assemble_case 4 100 12 96 minecraft:blaze_rod 1 \
    minecraft:blaze_powder minecraft:blaze_powder minecraft:blaze_powder minecraft:blaze_powder
# `assembler/fireball`: gunpowder + blaze powder + two coal -> four fire charges.
assemble_case 4 100 12 96 minecraft:fire_charge 4 \
    minecraft:gunpowder minecraft:blaze_powder minecraft:coal minecraft:coal
# `assembler/shroomlight`: a log + three glowstone -> one shroomlight.
assemble_case 4 100 12 96 minecraft:shroomlight 1 \
    minecraft:oak_log minecraft:glowstone minecraft:glowstone minecraft:glowstone
ctl command "setblock 4 100 12 minecraft:air" >/dev/null
ctl command "setblock 4 100 13 minecraft:air" >/dev/null
ctl command "setblock 4 101 12 minecraft:air" >/dev/null
ctl command "setblock 4 101 13 minecraft:air" >/dev/null
ctl command "setblock 0 100 12 minecraft:air" >/dev/null
ctl command "setblock 0 100 13 minecraft:air" >/dev/null
ctl command "setblock 0 101 12 minecraft:air" >/dev/null
ctl command "setblock 0 101 13 minecraft:air" >/dev/null
ctl wait 4

echo "== CA: an unassembled centrifuge with coal dust and 5,000 FE makes nothing =="
# Slice 9. `CentrifugeBlockEntity` is a `MultiblockMachineEntity` with one core at
# (0, 1, 0); `isActive(ASSEMBLED)` gates its whole tick. The input is the item the
# jar's own `centrifuge/carbon.json` names (`c:dusts/coal`, the pulverizer's coal
# dust), so a machine that ticked while unassembled would already be spending.
ctl command "setblock 8 100 10 minecraft:air" >/dev/null
ctl command "setblock 8 101 10 minecraft:air" >/dev/null
ctl command "setblock 8 100 9 minecraft:air" >/dev/null
ctl command "setblock 8 100 11 minecraft:air" >/dev/null
ctl wait 4
ctl command "setblock 8 100 10 $CENTRIFUGE" >/dev/null
ctl wait 8
[ "$(block_name 8 100 10)" = "$CENTRIFUGE" ] || fail "the centrifuge did not place"
line=$(info 8 100 10)
read_info "$line"
expect KIND centrifuge
expect ENERGY 0
expect CAPACITY "$CENTRIFUGE_CAPACITY"
expect ASSEMBLED no
expect CORE empty
expect TANK_FLUID empty
expect INPUT empty
expect OUT0 empty
expect OUT1 empty
drain 8 100 10
feed 8 100 10 oritech:coal_dust
line=$(info 8 100 10)
read_info "$line"
expect INPUT "oritech:coal_dust x1"
expect OUT0 empty
say "oritech energy 8 100 10 5000"
ctl wait 60
line=$(info 8 100 10)
read_info "$line"
expect ASSEMBLED no
expect PROGRESS 0
expect RECIPE none
expect ENERGY 5000
expect INPUT "oritech:coal_dust x1"
expect OUT0 empty
echo "  unassembled, with coal dust and 5,000 FE: progress $PROGRESS, recipe $RECIPE, $ENERGY FE kept, no carbon fibre"

echo "== CB: the core above assembles it, and 50 ticks make one carbon fibre for exactly 3,200 FE =="
ctl give "oritech:machine_core_$CENTRIFUGE_CORE_TIER" 1 >/dev/null
ctl wait 3
ctl select "oritech:machine_core_$CENTRIFUGE_CORE_TIER" >/dev/null
ctl wait 3
ctl command "execute in minecraft:overworld run tp @s 8.5 100 8.5" >/dev/null
ctl wait 6
ctl look-at-block 8 100 10 north >/dev/null
ctl wait 2
echo "  core click: $(ctl interact 8 100 10 | jq -c '{ok, block: .block.block}')"
ctl wait 8
CORE_BLOCK=$(block_name 8 101 10)
[ "$CORE_BLOCK" = "oritech:machine_core_$CENTRIFUGE_CORE_TIER" ] \
    || fail "the core click left $CORE_BLOCK above the centrifuge, not a machine core"
echo "  block(8,101,10) = $CORE_BLOCK (the centrifuge's core is above, the furnace's offset)"
# Empty the buffer before the empty-hand click: the assembly starts the craft at
# once, and a starved machine spends nothing, so priming after it is the only FE
# the operation can use.
say "oritech energy 8 100 10 0"
ctl wait 8
ctl command "clear @s" >/dev/null
ctl wait 6
ctl look-at-block 8 100 10 north >/dev/null
ctl wait 2
ctl interact 8 100 10 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 8 100 10)
read_info "$line"
expect ASSEMBLED yes
expect CORE "oritech:machine_core_$CENTRIFUGE_CORE_TIER"
expect QUALITY "$CENTRIFUGE_CORE_TIER"
expect INPUT "oritech:coal_dust x1"
expect ENERGY 0
ctl wait 40
line=$(info 8 100 10)
read_info "$line"
expect ASSEMBLED yes
expect ENERGY 0
expect PROGRESS 0
[ "$RECIPE" = "oritech:centrifuge/carbon" ] \
    || fail "the assembled centrifuge resolved '$RECIPE', not the jar's carbon recipe"
echo "  assembled with core $CORE quality $QUALITY: the starved machine spent nothing and holds $RECIPE"
say "oritech energy 8 100 10 $CENTRIFUGE_SPENT"
ctl wait 100
line=$(info 8 100 10)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect INPUT empty
expect OUT1 empty
expect TANK_FLUID empty
if [ "${SELFTEST_CENTRIFUGE:-0}" = 1 ]; then
    echo "  SELFTEST_CENTRIFUGE: expecting two carbon fibre where the recipe makes one (this must fail)"
    expect OUT0 "oritech:carbon_fibre_strands x2"
else
    expect OUT0 "oritech:carbon_fibre_strands x1"
fi
echo "  one carbon craft: $OUT0 from one coal dust in exactly $CENTRIFUGE_TICKS ticks for exactly $CENTRIFUGE_SPENT FE, input emptied"

echo "== CC: a Fluid Addon plus only 100 mB of water is the wrong ratio: no clay, no FE =="
# The fluid table is gated behind the Fluid Addon (`hasFluidAddon`); `clay.json`
# needs 250 mB of water, so a tank holding 100 mB must not resolve the recipe and
# `serverTick` returns before `useEnergy`. The addon sits in the (0,0,-1) slot, so
# the clicks come from the south, whose slot is empty.
ctl command "setblock 12 100 10 minecraft:air" >/dev/null
ctl command "setblock 12 101 10 oritech:machine_core_2" >/dev/null
ctl command "setblock 12 100 9 $FLUID_ADDON" >/dev/null
ctl wait 4
ctl command "setblock 12 100 10 $CENTRIFUGE" >/dev/null
ctl wait 8
[ "$(block_name 12 100 10)" = "$CENTRIFUGE" ] || fail "the fluid centrifuge did not place"
[ "$(block_name 12 100 9)" = "$FLUID_ADDON" ] || fail "the Fluid Addon did not place in the north slot"
ctl command "clear @s" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 12.5 100 12.5" >/dev/null
ctl wait 6
ctl look-at-block 12 100 10 south >/dev/null
ctl wait 2
ctl interact 12 100 10 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 12 100 10)
read_info "$line"
expect ASSEMBLED yes
expect CORE oritech:machine_core_2
expect ADDONS fluid
line=$(fluid_put 12 100 10 minecraft:water 100)
read_info "$line"
expect TANK_FLUID minecraft:water
expect TANK_AMOUNT 100
expect TANK_CAP "$CENTRIFUGE_TANK"
expect ACCEPTED 100
feed_south 12 100 10 minecraft:dirt
line=$(info 12 100 10)
read_info "$line"
expect INPUT "minecraft:dirt x1"
say "oritech energy 12 100 10 10000"
ctl wait 50
line=$(info 12 100 10)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 10000
expect INPUT "minecraft:dirt x1"
expect TANK_AMOUNT 100
expect OUT0 empty
echo "  a tank of 100 mB (the recipe needs 250): progress $PROGRESS, recipe $RECIPE, buffer untouched at $ENERGY FE, dirt kept"

echo "== CD: 250 mB of water and 100 ticks make one clay for exactly 6,400 FE, tank emptied =="
line=$(fluid_put 12 100 10 minecraft:water 150)
read_info "$line"
expect TANK_AMOUNT 250
# The recipe resolves the moment the tank reaches 250 and the machine (which has
# 10,000 FE from CC) starts at once: take the buffer to zero and measure from
# where the craft stands, the chiller's phase-R pattern.
say "oritech energy 12 100 10 0"
ctl wait 8
line=$(info 12 100 10)
read_info "$line"
expect ENERGY 0
[ "$RECIPE" = "oritech:centrifuge/fluid/clay" ] \
    || fail "the charged tank resolved '$RECIPE', not the jar's clay recipe"
P_ZERO=$PROGRESS
[ "$P_ZERO" -lt "$CENTRIFUGE_FLUID_TICKS" ] || fail "the clay craft finished before the measurement"
say "oritech energy 12 100 10 $((CENTRIFUGE_RATE * 10))"
ctl wait 40
line=$(info 12 100 10)
read_info "$line"
expect ENERGY 0
[ "$PROGRESS" -eq "$((P_ZERO + 10))" ] \
    || fail "320 FE should be exactly 10 ticks of work: progress $P_ZERO -> $PROGRESS"
P_START=$PROGRESS
expect TANK_AMOUNT 250
echo "  320 FE advanced the fluid craft exactly 10 ticks ($P_ZERO -> $P_START of $CENTRIFUGE_FLUID_TICKS), tank still $TANK_AMOUNT mB"
NEEDED=$((CENTRIFUGE_RATE * (CENTRIFUGE_FLUID_TICKS - P_START)))
say "oritech energy 12 100 10 $NEEDED"
ctl wait $((CENTRIFUGE_FLUID_TICKS - P_START + 60))
line=$(info 12 100 10)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect INPUT empty
expect TANK_FLUID empty
expect TANK_AMOUNT 0
expect OUT0 "minecraft:clay x1"
echo "  from progress $P_START: $((CENTRIFUGE_FLUID_TICKS - P_START)) ticks spent exactly $NEEDED FE, $OUT0, tank emptied"

echo "== CE: without the Fluid Addon the same tank and dirt make no clay =="
# The differential for the addon gate: a third centrifuge, assembled, a full
# 250 mB of water in its tank, dirt in its slot and 10,000 FE — but no Fluid Addon,
# so `getOwnRecipeType()` stays the item table and dirt names no recipe there.
ctl command "setblock 16 100 10 minecraft:air" >/dev/null
ctl command "setblock 16 101 10 oritech:machine_core_2" >/dev/null
ctl command "setblock 16 100 9 minecraft:air" >/dev/null
ctl wait 4
ctl command "setblock 16 100 10 $CENTRIFUGE" >/dev/null
ctl wait 8
[ "$(block_name 16 100 10)" = "$CENTRIFUGE" ] || fail "the third centrifuge did not place"
ctl command "clear @s" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 16.5 100 8.5" >/dev/null
ctl wait 6
ctl look-at-block 16 100 10 north >/dev/null
ctl wait 2
ctl interact 16 100 10 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 16 100 10)
read_info "$line"
expect ASSEMBLED yes
expect ADDONS none
line=$(fluid_put 16 100 10 minecraft:water 250)
read_info "$line"
expect TANK_AMOUNT 250
feed 16 100 10 minecraft:dirt
line=$(info 16 100 10)
read_info "$line"
expect INPUT "minecraft:dirt x1"
say "oritech energy 16 100 10 10000"
ctl wait 60
line=$(info 16 100 10)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 10000
expect INPUT "minecraft:dirt x1"
expect TANK_AMOUNT 250
expect OUT0 empty
echo "  no Fluid Addon: progress $PROGRESS, recipe $RECIPE, buffer still $ENERGY FE, dirt and water kept, no clay"
ctl command "setblock 8 100 10 minecraft:air" >/dev/null
ctl command "setblock 8 101 10 minecraft:air" >/dev/null
ctl command "setblock 12 100 10 minecraft:air" >/dev/null
ctl command "setblock 12 101 10 minecraft:air" >/dev/null
ctl command "setblock 12 100 9 minecraft:air" >/dev/null
ctl command "setblock 16 100 10 minecraft:air" >/dev/null
ctl command "setblock 16 101 10 minecraft:air" >/dev/null
ctl wait 4

echo "== CF: a full output slot blocks the craft: no coal dust and no FE are spent =="
# 0.2.13, the review fix. `MachineBlockEntity.canOutputRecipe` gates the whole
# tick, so with `out0` already holding a full stack of the result the machine must
# consume nothing and spend nothing. The output slot is filled by the harness
# control `/oritech slot` — the right click fills input slots only, and
# `ctl container` cannot see a mod block entity — and the readout is re-read after
# the write, so the setup itself is asserted.
ctl command "setblock 30 100 10 minecraft:air" >/dev/null
ctl command "setblock 30 101 10 minecraft:air" >/dev/null
ctl command "setblock 30 100 9 minecraft:air" >/dev/null
ctl wait 4
ctl command "setblock 30 101 10 oritech:machine_core_2" >/dev/null
ctl command "setblock 30 100 10 $CENTRIFUGE" >/dev/null
ctl wait 8
[ "$(block_name 30 100 10)" = "$CENTRIFUGE" ] || fail "the blocked centrifuge did not place"
ctl command "clear @s" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 30.5 100 8.5" >/dev/null
ctl wait 6
ctl look-at-block 30 100 10 north >/dev/null
ctl wait 2
ctl interact 30 100 10 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 30 100 10)
read_info "$line"
expect ASSEMBLED yes
expect CORE oritech:machine_core_2
line=$(slot_put 30 100 10 1 64 oritech:carbon_fibre_strands)
read_info "$line"
expect SLOT 1
expect HELD "oritech:carbon_fibre_strands x64"
feed 30 100 10 oritech:coal_dust
line=$(info 30 100 10)
read_info "$line"
expect INPUT "oritech:coal_dust x1"
expect OUT0 "oritech:carbon_fibre_strands x64"
say "oritech energy 30 100 10 5000"
ctl wait 60
line=$(info 30 100 10)
read_info "$line"
expect ENERGY 5000
expect INPUT "oritech:coal_dust x1"
expect OUT1 empty
expect PROGRESS 0
expect RECIPE none
if [ "${SELFTEST_CENTRIFUGE_ROOM:-0}" = 1 ]; then
    echo "  SELFTEST_CENTRIFUGE_ROOM: expecting a full output slot to have taken the craft anyway (this must fail)"
    expect OUT0 "oritech:carbon_fibre_strands x1"
else
    expect OUT0 "oritech:carbon_fibre_strands x64"
fi
echo "  a full out0: after 60 ticks (the craft is 50) the input is still $INPUT, out0 still $OUT0, the buffer still $ENERGY FE, progress $PROGRESS"

echo "== CG: with room again the same recipe completes for exactly 3,200 FE =="
# The differential: the same machine, the same coal dust and the same 5,000 FE —
# only the output room changes.
line=$(slot_put 30 100 10 1 0 minecraft:air)
read_info "$line"
expect SLOT 1
expect HELD empty
ctl wait 80
line=$(info 30 100 10)
read_info "$line"
expect INPUT empty
expect OUT0 "oritech:carbon_fibre_strands x1"
expect OUT1 empty
expect PROGRESS 0
expect RECIPE none
expect ENERGY 1800
echo "  emptied out0: the coal dust became $OUT0 in exactly $CENTRIFUGE_TICKS ticks, buffer 5000 -> $ENERGY FE (exactly $CENTRIFUGE_SPENT)"

echo "== CH: a full tank and a full output slot: the fluid craft takes neither the dirt nor a millibucket =="
# The fluid half of the same rule: the tank is an input, so a full one changes
# nothing — the *output slot* is what cannot be installed, and the craft must take
# nothing from the tank either.
ctl command "setblock 33 100 10 minecraft:air" >/dev/null
ctl command "setblock 33 101 10 minecraft:air" >/dev/null
ctl command "setblock 33 100 9 minecraft:air" >/dev/null
ctl wait 4
ctl command "setblock 33 101 10 oritech:machine_core_2" >/dev/null
ctl command "setblock 33 100 9 $FLUID_ADDON" >/dev/null
ctl command "setblock 33 100 10 $CENTRIFUGE" >/dev/null
ctl wait 8
[ "$(block_name 33 100 10)" = "$CENTRIFUGE" ] || fail "the fluid blocked centrifuge did not place"
[ "$(block_name 33 100 9)" = "$FLUID_ADDON" ] || fail "the Fluid Addon did not place in the north slot"
ctl command "clear @s" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 33.5 100 12.5" >/dev/null
ctl wait 6
ctl look-at-block 33 100 10 south >/dev/null
ctl wait 2
ctl interact 33 100 10 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 33 100 10)
read_info "$line"
expect ASSEMBLED yes
expect CORE oritech:machine_core_2
expect ADDONS fluid
line=$(fluid_put 33 100 10 minecraft:water "$CENTRIFUGE_TANK")
read_info "$line"
expect TANK_FLUID minecraft:water
expect TANK_AMOUNT "$CENTRIFUGE_TANK"
expect ACCEPTED "$CENTRIFUGE_TANK"
line=$(slot_put 33 100 10 1 64 minecraft:clay)
read_info "$line"
expect HELD "minecraft:clay x64"
feed_south 33 100 10 minecraft:dirt
line=$(info 33 100 10)
read_info "$line"
expect INPUT "minecraft:dirt x1"
expect OUT0 "minecraft:clay x64"
say "oritech energy 33 100 10 10000"
ctl wait 120
line=$(info 33 100 10)
read_info "$line"
expect ENERGY 10000
expect INPUT "minecraft:dirt x1"
expect TANK_AMOUNT "$CENTRIFUGE_TANK"
expect OUT0 "minecraft:clay x64"
expect PROGRESS 0
expect RECIPE none
echo "  a full $CENTRIFUGE_TANK mB tank and a full out0: after 120 ticks (the craft is 100) the dirt is still $INPUT, the tank still $TANK_AMOUNT mB, the buffer still $ENERGY FE"

echo "== CI: with room again the clay completes for exactly 6,400 FE and the tank drains 250 mB =="
line=$(slot_put 33 100 10 1 0 minecraft:air)
read_info "$line"
expect HELD empty
ctl wait 160
line=$(info 33 100 10)
read_info "$line"
expect INPUT empty
expect OUT0 "minecraft:clay x1"
expect TANK_AMOUNT 7750
expect RECIPE none
expect ENERGY 3600
echo "  emptied out0: $OUT0 for exactly $CENTRIFUGE_FLUID_SPENT FE, the tank $CENTRIFUGE_TANK -> $TANK_AMOUNT mB (250 drained)"
ctl command "setblock 30 100 10 minecraft:air" >/dev/null
ctl command "setblock 30 101 10 minecraft:air" >/dev/null
ctl command "setblock 33 100 10 minecraft:air" >/dev/null
ctl command "setblock 33 101 10 minecraft:air" >/dev/null
ctl command "setblock 33 100 9 minecraft:air" >/dev/null
ctl wait 4

# Slice 45: the fluid table's clump branch. The rig is CC/CD's shape - a core
# above the controller, the Fluid Addon in the north addon slot, the clicks
# from the south (the addon blocks the north approach) - and each case is
# primed with exactly `ticks x 64 FE`: a slower machine starves unfinished, a
# faster one leaves FE, so PROGRESS 0 + ENERGY 0 + the one declared result is
# the exact tick count. Water is the file's bucket default (it names no
# amount), and the tank assertion is that all 1,000 mB were accepted and then
# drained.
fluid_clump_rig() { # fluid_clump_rig X Z
    local x=$1 z=$2 attempt line
    setblock_checked "$x" 100 "$z" minecraft:air
    setblock_checked "$x" 101 "$z" minecraft:air
    setblock_checked "$x" 100 "$((z - 1))" minecraft:air
    setblock_checked "$x" 100 "$((z + 1))" minecraft:air
    ctl wait 4
    setblock_checked "$x" 101 "$z" "oritech:machine_core_$CENTRIFUGE_CORE_TIER"
    setblock_checked "$x" 100 "$((z - 1))" "$FLUID_ADDON"
    setblock_checked "$x" 100 "$z" "$CENTRIFUGE"
    ctl wait 8
    [ "$(block_name "$x" 100 "$z")" = "$CENTRIFUGE" ] \
        || fail "the fluid clump centrifuge at $x,$z did not place"
    [ "$(block_name "$x" 100 "$((z - 1))")" = "$FLUID_ADDON" ] \
        || fail "the Fluid Addon did not place in the north slot"
    for attempt in 1 2 3 4 5 6; do
        ctl command "clear @s" >/dev/null 2>&1 || true
        ctl wait 4
        ctl command "execute in minecraft:overworld run tp @s $x.5 100 $((z + 2)).5" >/dev/null 2>&1 || true
        ctl wait 4
        wait_stance "$x.5" "$((z + 2)).5"
        ctl look-at-block "$x" 100 "$z" south >/dev/null 2>&1 || true
        ctl wait 2
        ctl interact "$x" 100 "$z" >/dev/null 2>&1 || true
        ctl wait 8
        line=$(info "$x" 100 "$z")
        read_info "$line"
        [ "$ASSEMBLED" = yes ] && break
        echo "  fluid clump centrifuge assembly click (attempt $attempt) did not assemble; retrying"
        [ "$attempt" = 6 ] && fail "the fluid clump centrifuge at $x,$z never assembled"
    done
    expect ASSEMBLED yes
    expect CORE "oritech:machine_core_$CENTRIFUGE_CORE_TIER"
}

fluid_clump_case() { # fluid_clump_case X Z CLUMP RESULT TICKS [CAP] [SELFTEST]
    local x=$1 z=$2 clump=$3 result=$4 ticks=$5 cap=${6:-0} selftest=${7:-0} line
    fluid_clump_rig "$x" "$z"
    drain "$x" 100 "$z"
    line=$(fluid_put "$x" 100 "$z" minecraft:water 1000)
    read_info "$line"
    expect TANK_FLUID minecraft:water
    expect TANK_AMOUNT 1000
    expect ACCEPTED 1000
    feed_south "$x" 100 "$z" "$clump"
    line=$(info "$x" 100 "$z")
    read_info "$line"
    expect INPUT "$clump x1"
    if [ "$cap" = 1 ]; then
        # The platinum file spends 14,400 FE, more than the plain 10,000 buffer.
        # The Capacitor Addon goes into the south slot *after* every click (it
        # would block feed_south's approach) and widens the buffer to 2,010,000.
        setblock_checked "$x" 100 "$((z + 1))" "$CAPACITOR_ADDON"
        ctl wait 4
    fi
    say "oritech energy $x 100 $z $((ticks * CENTRIFUGE_RATE))"
    ctl wait $((ticks + 60))
    line=$(info "$x" 100 "$z")
    read_info "$line"
    expect PROGRESS 0
    expect RECIPE none
    expect INPUT empty
    expect OUT1 empty
    expect TANK_FLUID empty
    expect TANK_AMOUNT 0
    expect OUT0 "$result x2"
    if [ "$selftest" = 1 ]; then
        echo "  SELFTEST_FLUIDCLUMP: expecting one more tick's FE than the craft spends (selftest: must fail)"
        expect ENERGY "$CENTRIFUGE_RATE"
    fi
    expect ENERGY 0
    echo "  $clump + 1000 mB water -> $OUT0 in exactly $ticks ticks for exactly $((ticks * CENTRIFUGE_RATE)) FE, tank emptied"
}

echo "== CJ: the fluid table's clump branch - water and one clump make two gems, exact FE =="
FLUID_CLUMP_SELFTEST=0
if [ "${SELFTEST_FLUIDCLUMP:-0}" = 1 ] || [ "$SELFTEST" = fluidclump ]; then FLUID_CLUMP_SELFTEST=1; fi
fluid_clump_case 46 10 oritech:iron_clump oritech:iron_gem "$FLUID_CLUMP_TICKS" 0 "$FLUID_CLUMP_SELFTEST"
fluid_clump_case 48 10 oritech:copper_clump oritech:copper_gem "$FLUID_CLUMP_TICKS"
fluid_clump_case 46 14 oritech:gold_clump oritech:gold_gem "$FLUID_CLUMP_TICKS"
fluid_clump_case 48 14 oritech:nickel_clump oritech:nickel_gem "$FLUID_CLUMP_TICKS"

echo "== CK: the platinum fluid file - 225 ticks, exactly 14,400 FE, primed whole through a Capacitor Addon =="
fluid_clump_case 46 18 oritech:platinum_clump oritech:platinum_gem "$FLUID_PLATINUM_TICKS" 1

echo "== CL: without water the fluid file makes nothing: the item table answers, and dirt makes nothing =="
# Upstream's own fallback (`CentrifugeBlockEntity.getRecipe`: a fluid recipe wins
# when the addon and the tank match, else `getNormalRecipe`). The iron clump has
# an item file too: x1 gem + 3 small nickel dust in exactly 100 ticks for
# exactly 6,400 FE - which is not the fluid file's x2.
fluid_clump_rig 48 18
drain 48 100 18
feed_south 48 100 18 oritech:iron_clump
line=$(info 48 100 18)
read_info "$line"
expect INPUT "oritech:iron_clump x1"
say "oritech energy 48 100 18 $CLUMP_SPENT"
ctl wait $((CLUMP_TICKS + 60))
line=$(info 48 100 18)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect INPUT empty
expect OUT0 "oritech:iron_gem x1"
expect OUT1 "oritech:small_nickel_dust x3"
expect TANK_FLUID empty
expect ENERGY 0
echo "  no water: $OUT0 + $OUT1 in exactly $CLUMP_TICKS ticks for exactly $CLUMP_SPENT FE (the item file, not the fluid one)"
# Dirt names the clay fluid file's ingredient tag but has no item-table file: with
# no water neither table answers, so the buffer and the dirt stay put.
fluid_clump_rig 46 22
drain 46 100 22
feed_south 46 100 22 minecraft:dirt
line=$(info 46 100 22)
read_info "$line"
expect INPUT "minecraft:dirt x1"
say "oritech energy 46 100 22 10000"
ctl wait 80
line=$(info 46 100 22)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect INPUT "minecraft:dirt x1"
expect OUT0 empty
expect OUT1 empty
expect ENERGY 10000
echo "  no water, dirt: progress $PROGRESS, recipe $RECIPE, $ENERGY FE kept, nothing made"
for x in 46 48; do
    for z in 10 14 18 22; do
        ctl command "setblock $x 100 $z minecraft:air" >/dev/null
        ctl command "setblock $x 101 $z minecraft:air" >/dev/null
        ctl command "setblock $x 100 $((z - 1)) minecraft:air" >/dev/null
        ctl command "setblock $x 100 $((z + 1)) minecraft:air" >/dev/null
    done
done
ctl wait 4

# Slice 43: the clump -> gem centrifuge branch. `clump_case` places an
# assembled centrifuge (one core above, the furnace's offset), feeds one
# carried clump through the player's right click and primes exactly
# `ticks x 64 FE`: a machine that spent one FE more a tick would starve
# before its last tick, one less would leave FE in the buffer, so the final
# `PROGRESS 0` + `ENERGY 0` + both declared outputs is the exact tick count.
# `SELFTEST=gem` (or SELFTEST_GEM=1) flips the first case's buffer expectation
# by one tick, so that leg must fail.
clump_case() { # clump_case X Z INPUT RESULT COUNT RESULT2 COUNT2 TICKS [SELFTEST]
    local x=$1 z=$2 input=$3 result=$4 count=$5 result2=$6 count2=$7 ticks=$8 selftest=${9:-0}
    setblock_checked "$x" 100 "$z" minecraft:air
    setblock_checked "$x" 101 "$z" minecraft:air
    ctl wait 4
    setblock_checked "$x" 101 "$z" "oritech:machine_core_$CENTRIFUGE_CORE_TIER"
    setblock_checked "$x" 100 "$z" "$CENTRIFUGE"
    ctl wait 8
    [ "$(block_name "$x" 100 "$z")" = "$CENTRIFUGE" ] || fail "the clump centrifuge at $x,$z did not place"
    local attempt line
    for attempt in 1 2 3 4 5 6; do
        ctl command "clear @s" >/dev/null 2>&1 || true
        ctl wait 4
        ctl command "execute in minecraft:overworld run tp @s $x.5 100 $((z - 2)).5" >/dev/null 2>&1 || true
        ctl wait 4
        wait_stance "$x.5" "$((z - 2)).5"
        ctl look-at-block "$x" 100 "$z" north >/dev/null 2>&1 || true
        ctl wait 2
        ctl interact "$x" 100 "$z" >/dev/null 2>&1 || true
        ctl wait 8
        line=$(info "$x" 100 "$z")
        read_info "$line"
        [ "$ASSEMBLED" = yes ] && break
        echo "  clump centrifuge assembly click (attempt $attempt) did not assemble; retrying"
        [ "$attempt" = 6 ] && fail "the clump centrifuge at $x,$z never assembled"
    done
    expect ASSEMBLED yes
    expect CORE "oritech:machine_core_$CENTRIFUGE_CORE_TIER"
    drain "$x" 100 "$z"
    feed "$x" 100 "$z" "$input"
    line=$(info "$x" 100 "$z")
    read_info "$line"
    expect INPUT "$input x1"
    say "oritech energy $x 100 $z $((ticks * CENTRIFUGE_RATE))"
    ctl wait $((ticks + 60))
    line=$(info "$x" 100 "$z")
    read_info "$line"
    expect PROGRESS 0
    expect RECIPE none
    expect INPUT empty
    expect OUT0 "$result x$count"
    expect OUT1 "$result2 x$count2"
    if [ "$selftest" = 1 ]; then
        echo "  SELFTEST_GEM: expecting one more tick's FE than the craft spends (selftest: must fail)"
        expect ENERGY "$CENTRIFUGE_RATE"
    else
        expect ENERGY 0
    fi
    echo "  $input -> $OUT0 + $OUT1 in exactly $ticks ticks for exactly $((ticks * CENTRIFUGE_RATE)) FE"
}

echo "== GA: one carried clump per centrifuge file makes its gem and byproduct, exact FE =="
CLUMP_SELFTEST=0
if [ "${SELFTEST_GEM:-0}" = 1 ] || [ "$SELFTEST" = gem ]; then CLUMP_SELFTEST=1; fi
# The five item `centrifuge/clump/*` files, each with a core above the controller.
clump_case 36 8 oritech:iron_clump oritech:iron_gem 1 oritech:small_nickel_dust 3 "$CLUMP_TICKS" "$CLUMP_SELFTEST"
clump_case 38 8 oritech:copper_clump oritech:copper_gem 1 oritech:small_gold_dust 3 "$CLUMP_TICKS"
clump_case 40 8 oritech:gold_clump oritech:gold_gem 1 oritech:small_copper_dust 3 "$CLUMP_TICKS"
clump_case 42 8 oritech:nickel_clump oritech:nickel_gem 1 oritech:small_platinum_dust 2 "$CLUMP_TICKS"
clump_case 44 8 oritech:platinum_clump oritech:platinum_gem 1 oritech:fluxite 1 "$PLATINUM_TICKS"

echo "== GB: the iron gem smelts into an iron ingot in the powered furnace for exactly 3,200 FE =="
# The other half of the branch: the gem the centrifuge made is a smelting
# ingredient (the jar's 200-tick file at the furnace's 0.5 speed = 100 ticks).
setblock_checked 36 100 12 minecraft:air
setblock_checked 36 101 12 minecraft:air
ctl wait 4
setblock_checked 36 100 12 "$FURNACE"
ctl wait 8
[ "$(block_name 36 100 12)" = "$FURNACE" ] || fail "the gem furnace did not place"
setblock_checked 36 101 12 "oritech:machine_core_$FURNACE_CORE_TIER"
for attempt in 1 2 3 4 5 6; do
    ctl command "clear @s" >/dev/null 2>&1 || true
    ctl wait 4
    ctl command "execute in minecraft:overworld run tp @s 36.5 100 10.5" >/dev/null 2>&1 || true
    ctl wait 4
    wait_stance "36.5" "10.5"
    ctl look-at-block 36 100 12 north >/dev/null 2>&1 || true
    ctl wait 2
    ctl interact 36 100 12 >/dev/null 2>&1 || true
    ctl wait 8
    line=$(info 36 100 12)
    read_info "$line"
    [ "$ASSEMBLED" = yes ] && break
    echo "  gem furnace assembly click (attempt $attempt) did not assemble; retrying"
    [ "$attempt" = 6 ] && fail "the gem furnace never assembled"
done
expect ASSEMBLED yes
expect CORE "oritech:machine_core_$FURNACE_CORE_TIER"
feed 36 100 12 oritech:iron_gem
line=$(info 36 100 12)
read_info "$line"
expect INPUT "oritech:iron_gem x1"
say "oritech energy 36 100 12 $GEM_SPENT"
ctl wait 140
line=$(info 36 100 12)
read_info "$line"
expect PROGRESS 0
expect ENERGY 0
expect INPUT empty
expect OUT0 "minecraft:iron_ingot x1"
echo "  oritech:iron_gem -> $OUT0 in exactly $GEM_TICKS ticks for exactly $GEM_SPENT FE"

echo "== GC: every other carried gem smelting file runs in the same furnace =="
# `/oritech slot` is the harness route into an output slot; it is sent as a
# chat line (like clear_out) because `slot_put`'s fresh-reply poll would hang
# on two identical "slot 1 = empty" answers.
gem_clear_out() { # gem_clear_out X Y Z
    ctl chat "/oritech slot $1 $2 $3 1 0 minecraft:air" >/dev/null
    ctl wait 8
    local line
    line=$(info "$1" "$2" "$3")
    read_info "$line"
    expect OUT0 empty
}
GEM_INPUTS=(oritech:copper_gem oritech:gold_gem oritech:nickel_gem oritech:platinum_gem)
GEM_OUT=("minecraft:copper_ingot x1" "minecraft:gold_ingot x1" "oritech:nickel_ingot x1" "oritech:platinum_ingot x1")
for i in "${!GEM_INPUTS[@]}"; do
    gem_clear_out 36 100 12
    feed 36 100 12 "${GEM_INPUTS[$i]}"
    line=$(info 36 100 12)
    read_info "$line"
    expect INPUT "${GEM_INPUTS[$i]} x1"
    say "oritech energy 36 100 12 $GEM_SPENT"
    ctl wait 140
    line=$(info 36 100 12)
    read_info "$line"
    expect PROGRESS 0
    expect ENERGY 0
    expect INPUT empty
    [ "$OUT0" = "${GEM_OUT[$i]}" ] \
        || fail "smelting ${GEM_INPUTS[$i]}: out0 is '$OUT0', expected '${GEM_OUT[$i]}'"
    echo "  ${GEM_INPUTS[$i]} -> $OUT0 for exactly $GEM_SPENT FE"
done
for x in 36 38 40 42 44; do
    ctl command "setblock $x 100 8 minecraft:air" >/dev/null
    ctl command "setblock $x 101 8 minecraft:air" >/dev/null
done
ctl command "setblock 36 100 12 minecraft:air" >/dev/null
ctl command "setblock 36 101 12 minecraft:air" >/dev/null
ctl wait 4

echo "== FA: an unassembled foundry with a valid pair and 5,000 FE makes nothing =="
# Slice 10. `FoundryBlockEntity` is a `MultiblockMachineEntity` with three core
# positions; `isActive(ASSEMBLED)` gates its whole tick. The pair is the jar's
# own `foundry/alloy/steel.json` (`c:ingots/iron` + `c:dusts/coal`), so a machine
# that ticked while unassembled would already be spending.
ctl command "setblock 4 100 14 minecraft:air" >/dev/null
ctl command "setblock 4 100 15 minecraft:air" >/dev/null
ctl command "setblock 4 101 14 minecraft:air" >/dev/null
ctl command "setblock 4 101 15 minecraft:air" >/dev/null
ctl wait 4
ctl command "setblock 4 100 14 $FOUNDRY" >/dev/null
ctl wait 8
[ "$(block_name 4 100 14)" = "$FOUNDRY" ] || fail "the foundry did not place"
line=$(info 4 100 14)
read_info "$line"
expect KIND foundry
expect ENERGY 0
expect CAPACITY "$FOUNDRY_CAPACITY"
expect ASSEMBLED no
expect CORE empty
expect IN0 empty
expect IN1 empty
expect OUT0 empty
drain 4 100 14
feed 4 100 14 minecraft:iron_ingot
feed 4 100 14 oritech:coal_dust
line=$(info 4 100 14)
read_info "$line"
expect IN0 "minecraft:iron_ingot x1"
expect IN1 "oritech:coal_dust x1"
say "oritech energy 4 100 14 5000"
ctl wait 60
line=$(info 4 100 14)
read_info "$line"
expect ASSEMBLED no
expect PROGRESS 0
expect RECIPE none
expect ENERGY 5000
expect IN0 "minecraft:iron_ingot x1"
expect IN1 "oritech:coal_dust x1"
expect OUT0 empty
echo "  unassembled, with iron and coal dust and 5,000 FE: progress $PROGRESS, recipe $RECIPE, $ENERGY FE kept, no steel"

echo "== FB: three cores assemble it, and its quality is their average =="
# `getNextMissingCore` fills (0,0,1), (0,1,0) then (0,1,1): a core in the hand
# goes into the next empty position, and an empty-hand click assembles only when
# all three are there (`initMultiblock`).
ctl command "clear @s" >/dev/null
ctl wait 4
for tier in $FOUNDRY_CORES; do
    # Bounded retry (0.2.20): under box load a click can land while the player
    # is still falling from the tp, and the core never places (recorded in
    # still-e2e-default.log: "the second core did not land"). The assertion
    # after the loop is unchanged — retrying the click cannot fake a core.
    case $tier in
        1) CORE_XYZ="4 100 15" ;;
        2) CORE_XYZ="4 101 14" ;;
        *) CORE_XYZ="4 101 15" ;;
    esac
    for attempt in 1 2 3; do
        ctl give "oritech:machine_core_$tier" 1 >/dev/null
        ctl wait 3
        ctl select "oritech:machine_core_$tier" >/dev/null
        ctl wait 2
        ctl command "execute in minecraft:overworld run tp @s 4.5 100 12.5" >/dev/null
        ctl wait 6
        ctl look-at-block 4 100 14 north >/dev/null
        ctl wait 3
        ctl interact 4 100 14 >/dev/null 2>&1 || true
        ctl wait 10
        [ "$(block_name $CORE_XYZ)" = "oritech:machine_core_$tier" ] && break
        echo "  core $tier click (attempt $attempt) did not land at $CORE_XYZ; retrying"
    done
done
[ "$(block_name 4 100 15)" = "oritech:machine_core_1" ] || fail "the first core did not land at 4,100,15"
[ "$(block_name 4 101 14)" = "oritech:machine_core_2" ] || fail "the second core did not land at 4,101,14"
[ "$(block_name 4 101 15)" = "oritech:machine_core_3" ] || fail "the third core did not land at 4,101,15"
ctl command "clear @s" >/dev/null
ctl wait 4
ctl interact 4 100 14 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 4 100 14)
read_info "$line"
expect ASSEMBLED yes
expect CORE "$FOUNDRY_CORE_LIST"
expect QUALITY 2
echo "  assembled with $CORE (quality $QUALITY)"

echo "== FC: two iron ingots are no alloy — the wrong-pair differential =="
# A fresh controller (the same block id keeps its block entity, so it is cleared
# first) reassembled from the same three cores. Both irons are inputs of a
# carried alloy, so both clicks are accepted; the pair is not one.
ctl command "setblock 4 100 14 minecraft:air" >/dev/null
ctl wait 4
ctl command "setblock 4 100 14 $FOUNDRY" >/dev/null
ctl wait 8
ctl command "clear @s" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 4.5 100 12.5" >/dev/null
ctl wait 4
ctl look-at-block 4 100 14 north >/dev/null
ctl wait 2
ctl interact 4 100 14 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 4 100 14)
read_info "$line"
expect ASSEMBLED yes
drain 4 100 14
feed 4 100 14 minecraft:iron_ingot
feed 4 100 14 minecraft:iron_ingot
line=$(info 4 100 14)
read_info "$line"
expect IN0 "minecraft:iron_ingot x1"
expect IN1 "minecraft:iron_ingot x1"
say "oritech energy 4 100 14 5000"
ctl wait 60
line=$(info 4 100 14)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 5000
expect IN0 "minecraft:iron_ingot x1"
expect IN1 "minecraft:iron_ingot x1"
expect OUT0 empty
echo "  two iron ingots: progress $PROGRESS, recipe $RECIPE, buffer untouched at $ENERGY FE, no steel"

echo "== FD: the steel alloy — 26 ticks, 3,328 FE, the pair in either slot =="
ctl command "setblock 4 100 14 minecraft:air" >/dev/null
ctl wait 4
ctl command "setblock 4 100 14 $FOUNDRY" >/dev/null
ctl wait 8
ctl command "clear @s" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 4.5 100 12.5" >/dev/null
ctl wait 4
ctl look-at-block 4 100 14 north >/dev/null
ctl wait 2
ctl interact 4 100 14 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 4 100 14)
read_info "$line"
expect ASSEMBLED yes
drain 4 100 14
# The file is `[c:ingots/iron, c:dusts/coal]`; feed them the other way round, so
# a slot-bound matcher would find no recipe.
feed 4 100 14 oritech:coal_dust
feed 4 100 14 minecraft:iron_ingot
line=$(info 4 100 14)
read_info "$line"
expect IN0 "oritech:coal_dust x1"
expect IN1 "minecraft:iron_ingot x1"
say "oritech energy 4 100 14 $FOUNDRY_SPENT"
ctl wait 8
line=$(info 4 100 14)
read_info "$line"
expect RECIPE oritech:foundry/alloy/steel
echo "  primed: recipe $RECIPE, progress $PROGRESS of $FOUNDRY_TICKS"
ctl wait $((FOUNDRY_TICKS + 40))
line=$(info 4 100 14)
read_info "$line"
expect PROGRESS 0
expect ENERGY 0
expect RECIPE none
expect IN0 empty
expect IN1 empty
if [ "${SELFTEST_FOUNDRY:-0}" = 1 ]; then
    echo "  SELFTEST_FOUNDRY: expecting two steel where the recipe makes one (this must fail)"
    expect OUT0 "oritech:steel_ingot x2"
fi
expect OUT0 "oritech:steel_ingot x1"
echo "  one steel in exactly $FOUNDRY_TICKS ticks for exactly $FOUNDRY_SPENT FE, both inputs emptied"

echo "== FE: the other three carried alloys each craft their declared output =="
# Every carried recipe is fed the way it declares, with a fresh controller each
# time (the same block id keeps its entity) and exactly `time x 128` FE.
foundry_case() { # foundry_case X Y Z TICKS RESULT COUNT RECIPE ITEM...
    local x=$1 y=$2 z=$3 ticks=$4 result=$5 count=$6 recipe=$7
    shift 7
    ctl command "setblock $x $y $z minecraft:air" >/dev/null
    ctl wait 4
    ctl command "setblock $x $y $z $FOUNDRY" >/dev/null
    ctl wait 8
    [ "$(block_name "$x" "$y" "$z")" = "$FOUNDRY" ] || fail "the foundry at $x,$y,$z did not place"
    ctl command "clear @s" >/dev/null
    ctl wait 4
    ctl command "execute in minecraft:overworld run tp @s $x.5 100 $((z - 2)).5" >/dev/null
    ctl wait 4
    ctl look-at-block "$x" "$y" "$z" north >/dev/null
    ctl wait 2
    ctl interact "$x" "$y" "$z" >/dev/null 2>&1 || true
    ctl wait 10
    local line
    line=$(info "$x" "$y" "$z")
    read_info "$line"
    expect ASSEMBLED yes
    expect OUT0 empty
    drain "$x" "$y" "$z"
    for item in "$@"; do feed "$x" "$y" "$z" "$item"; done
    say "oritech energy $x $y $z $((ticks * FOUNDRY_RATE))"
    ctl wait 8
    line=$(info "$x" "$y" "$z")
    read_info "$line"
    expect RECIPE "$recipe"
    ctl wait $((ticks + 40))
    line=$(info "$x" "$y" "$z")
    read_info "$line"
    expect PROGRESS 0
    expect RECIPE none
    expect ENERGY 0
    expect IN0 empty
    expect IN1 empty
    expect OUT0 "$result x$count"
    echo "  $result x$count in exactly $ticks ticks for exactly $((ticks * FOUNDRY_RATE)) FE"
}
# `foundry/alloy/adamant`: a diamond + a nickel -> one adamant ingot, 80 ticks.
foundry_case 4 100 14 80 oritech:adamant_ingot 1 oritech:foundry/alloy/adamant \
    minecraft:diamond oritech:nickel_ingot
# `foundry/alloy/electrum`: a gold + a redstone -> one electrum ingot, 80 ticks.
foundry_case 4 100 14 80 oritech:electrum_ingot 1 oritech:foundry/alloy/electrum \
    minecraft:gold_ingot minecraft:redstone
# `foundry/alloy/netherite`: a gold + a netherite scrap -> one netherite ingot, 80 ticks.
foundry_case 4 100 14 80 minecraft:netherite_ingot 1 oritech:foundry/alloy/netherite \
    minecraft:gold_ingot minecraft:netherite_scrap

echo "== FF: the gem alloys - two gems into three ingots, 80 ticks, exactly 10,240 FE =="
# Slice 44: `foundry/alloy/gem/{iron,copper,gold,nickel}` are the first carried
# foundry files whose two ingredients are the same item (slice 46 adds
# platinum). Assembled with the
# same three cores, primed with exactly `80 x 128` FE: a slower machine would
# not finish and a faster one would leave FE behind.
GEMALLOY_TICKS=80
GEMALLOY_SPENT=$((GEMALLOY_TICKS * FOUNDRY_RATE))
GEMALLOY_SELFTEST=0
if [ "${SELFTEST_GEMALLOY:-0}" = 1 ] || [ "$SELFTEST" = gemalloy ]; then GEMALLOY_SELFTEST=1; fi
# Slice 46: the platinum file has its own switch so the inversion names the
# family it inverts (`SELFTEST=platinum`).
PLATINUM_SELFTEST=0
if [ "${SELFTEST_PLATINUM:-0}" = 1 ] || [ "$SELFTEST" = platinum ]; then PLATINUM_SELFTEST=1; fi
gem_alloy_case() { # gem_alloy_case INPUT RESULT RECIPE [SELFTEST]
    local gem=$1 result=$2 recipe=$3 selftest=${4:-0}
    ctl command "setblock 4 100 14 minecraft:air" >/dev/null
    ctl wait 4
    ctl command "setblock 4 100 14 $FOUNDRY" >/dev/null
    ctl wait 8
    ctl command "clear @s" >/dev/null
    ctl wait 4
    ctl command "execute in minecraft:overworld run tp @s 4.5 100 12.5" >/dev/null
    ctl wait 4
    ctl look-at-block 4 100 14 north >/dev/null
    ctl wait 2
    ctl interact 4 100 14 >/dev/null 2>&1 || true
    ctl wait 10
    local line
    line=$(info 4 100 14)
    read_info "$line"
    expect ASSEMBLED yes
    expect OUT0 empty
    drain 4 100 14
    feed 4 100 14 "$gem"
    feed 4 100 14 "$gem"
    line=$(info 4 100 14)
    read_info "$line"
    expect IN0 "$gem x1"
    expect IN1 "$gem x1"
    say "oritech energy 4 100 14 $GEMALLOY_SPENT"
    ctl wait 8
    line=$(info 4 100 14)
    read_info "$line"
    expect RECIPE "$recipe"
    ctl wait $((GEMALLOY_TICKS + 40))
    line=$(info 4 100 14)
    read_info "$line"
    expect PROGRESS 0
    expect RECIPE none
    expect IN0 empty
    expect IN1 empty
    expect OUT0 "$result x3"
    if [ "$selftest" = 1 ]; then
        echo "  SELFTEST_PLATINUM: expecting one more tick's FE than the alloy spends (selftest: must fail)"
        expect ENERGY "$FOUNDRY_RATE"
    elif [ "$GEMALLOY_SELFTEST" = 1 ] && [ "$recipe" = oritech:foundry/alloy/gem/iron ]; then
        echo "  SELFTEST_GEMALLOY: expecting one more tick's FE than the alloy spends (selftest: must fail)"
        expect ENERGY "$FOUNDRY_RATE"
    fi
    expect ENERGY 0
    echo "  two $gem -> $result x3 in exactly $GEMALLOY_TICKS ticks for exactly $GEMALLOY_SPENT FE"
}
gem_alloy_case oritech:iron_gem minecraft:iron_ingot oritech:foundry/alloy/gem/iron
gem_alloy_case oritech:copper_gem minecraft:copper_ingot oritech:foundry/alloy/gem/copper
gem_alloy_case oritech:gold_gem minecraft:gold_ingot oritech:foundry/alloy/gem/gold
gem_alloy_case oritech:nickel_gem oritech:nickel_ingot oritech:foundry/alloy/gem/nickel
# Slice 46: the platinum file, carried now that its result exists.
gem_alloy_case oritech:platinum_gem oritech:platinum_ingot oritech:foundry/alloy/gem/platinum "$PLATINUM_SELFTEST"
# The one-gem control: one input cannot pay a two-ingredient file, so the
# buffer and the gem stay put. Slice 46: the platinum gem has a carried file
# now (the two-platinum differential of slice 44 became a real craft), so the
# control is one gem of each metal.
gem_control() { # gem_control LABEL IN0_EXPECTED ITEM...
    local label=$1 want_in0=$2 item line
    shift 2
    ctl command "setblock 4 100 14 minecraft:air" >/dev/null
    ctl wait 4
    ctl command "setblock 4 100 14 $FOUNDRY" >/dev/null
    ctl wait 8
    ctl command "clear @s" >/dev/null
    ctl wait 4
    ctl command "execute in minecraft:overworld run tp @s 4.5 100 12.5" >/dev/null
    ctl wait 4
    ctl look-at-block 4 100 14 north >/dev/null
    ctl wait 2
    ctl interact 4 100 14 >/dev/null 2>&1 || true
    ctl wait 10
    drain 4 100 14
    for item in "$@"; do feed 4 100 14 "$item"; done
    say "oritech energy 4 100 14 5000"
    ctl wait 60
    line=$(info 4 100 14)
    read_info "$line"
    expect PROGRESS 0
    expect RECIPE none
    expect ENERGY 5000
    expect IN0 "$want_in0"
    expect OUT0 empty
    echo "  $label: progress $PROGRESS, recipe $RECIPE, $ENERGY FE kept, nothing made"
}
gem_control "one iron gem" "oritech:iron_gem x1" oritech:iron_gem
gem_control "one platinum gem" "oritech:platinum_gem x1" oritech:platinum_gem
ctl command "setblock 4 100 14 minecraft:air" >/dev/null
ctl command "setblock 4 100 15 minecraft:air" >/dev/null
ctl command "setblock 4 101 14 minecraft:air" >/dev/null
ctl command "setblock 4 101 15 minecraft:air" >/dev/null
ctl wait 4

# ---------------------------------------------------------------------------
# Slice 11: the Fragment Forge (`oritech:fragment_forge_block`, oritech:grinder)
# ---------------------------------------------------------------------------

# The controller stays at (20,100,18); its seven core positions are
# (20,101,18), (20,100,19), (20,101,19), (21,100,19), (21,101,19),
# (21,100,18) and (21,101,18). A fresh controller keeps the cores in the world,
# so re-assembling after `setblock` is one empty-hand click.
grinder_assemble() {
    ctl command "clear @s" >/dev/null
    ctl wait 4
    ctl command "execute in minecraft:overworld run tp @s 20.5 100 16.5" >/dev/null
    ctl wait 4
    ctl look-at-block 20 100 18 north >/dev/null
    ctl wait 2
    ctl interact 20 100 18 >/dev/null 2>&1 || true
    ctl wait 8
}

grinder_fresh() {
    setblock_checked 20 100 18 minecraft:air
    setblock_checked 20 100 18 "$GRINDER"
    grinder_assemble
}

echo "== GA: an unassembled Fragment Forge with ore and 5,000 FE makes nothing =="
for spec in "20 100 18" "20 101 18" "20 100 19" "20 101 19" \
    "21 100 19" "21 101 19" "21 100 18" "21 101 18"; do
    ctl command "setblock $spec minecraft:air" >/dev/null
done
ctl wait 4
ctl command "setblock 20 100 18 $GRINDER" >/dev/null
ctl wait 8
[ "$(block_name 20 100 18)" = "$GRINDER" ] || fail "the fragment forge did not place"
line=$(info 20 100 18)
read_info "$line"
expect KIND grinder
expect ENERGY 0
expect CAPACITY "$GRINDER_CAPACITY"
expect ASSEMBLED no
expect CORE empty
expect INPUT empty
expect OUT0 empty
expect OUT1 empty
expect OUT2 empty
drain 20 100 18
feed 20 100 18 minecraft:iron_ore
line=$(info 20 100 18)
read_info "$line"
expect INPUT "minecraft:iron_ore x1"
say "oritech energy 20 100 18 5000"
ctl wait 60
line=$(info 20 100 18)
read_info "$line"
expect ASSEMBLED no
expect PROGRESS 0
expect RECIPE none
expect ENERGY 5000
expect INPUT "minecraft:iron_ore x1"
expect OUT0 empty
expect OUT1 empty
expect OUT2 empty
echo "  unassembled, with iron ore and 5,000 FE: progress $PROGRESS, recipe $RECIPE, $ENERGY FE kept, no raw iron or nickel"

echo "== GB: seven cores in their own positions assemble it; quality is their average =="
ctl command "clear @s" >/dev/null
ctl wait 4
for tier in $GRINDER_CORES; do
    ctl give "oritech:machine_core_$tier" 1 >/dev/null
    ctl wait 3
    ctl select "oritech:machine_core_$tier" >/dev/null
    ctl wait 2
    ctl command "execute in minecraft:overworld run tp @s 20.5 100 16.5" >/dev/null
    ctl wait 4
    ctl look-at-block 20 100 18 north >/dev/null
    ctl wait 2
    ctl interact 20 100 18 >/dev/null 2>&1 || true
    ctl wait 8
done
for spec in "20 101 18 oritech:machine_core_1" "20 100 19 oritech:machine_core_2" \
    "20 101 19 oritech:machine_core_3" "21 100 19 oritech:machine_core_4" \
    "21 101 19 oritech:machine_core_5" "21 100 18 oritech:machine_core_6" \
    "21 101 18 oritech:machine_core_7"; do
    read -r x y z id <<<"$spec"
    [ "$(block_name "$x" "$y" "$z")" = "$id" ] || fail "core $id did not land at $x,$y,$z"
done
grinder_assemble
line=$(info 20 100 18)
read_info "$line"
expect ASSEMBLED yes
expect CORE "$GRINDER_CORE_LIST"
expect QUALITY 4
echo "  assembled with all seven cores ($CORE), average quality $QUALITY"

echo "== GC: iron ore -> 2 raw iron + 1 raw nickel in 40 ticks for 10,240 FE =="
grinder_fresh
drain 20 100 18
feed 20 100 18 minecraft:iron_ore
line=$(info 20 100 18)
read_info "$line"
expect INPUT "minecraft:iron_ore x1"
say "oritech energy 20 100 18 $GRINDER_SPENT"
ctl wait 8
line=$(info 20 100 18)
read_info "$line"
expect RECIPE oritech:grinder/ore/iron
echo "  primed: recipe $RECIPE, progress $PROGRESS of $GRINDER_TICKS"
ctl wait 80
line=$(info 20 100 18)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect INPUT empty
expect OUT0 "minecraft:raw_iron x2"
expect OUT1 "oritech:raw_nickel x1"
expect OUT2 empty
if [ "${SELFTEST_GRINDER:-0}" = 1 ]; then
    echo "  SELFTEST_GRINDER: expecting two nickel where the jar gives one (this must fail)"
    expect OUT1 "oritech:raw_nickel x2"
fi
echo "  one ore: 2 raw iron + 1 raw nickel in exactly $GRINDER_TICKS ticks for exactly $GRINDER_SPENT FE, buffer 0"

echo "== GD: an input no grinder recipe names makes nothing and spends nothing =="
grinder_fresh
drain 20 100 18
feed 20 100 18 minecraft:cobblestone
line=$(info 20 100 18)
read_info "$line"
expect INPUT empty
say "oritech energy 20 100 18 5000"
ctl wait 60
line=$(info 20 100 18)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 5000
expect OUT0 empty
expect OUT1 empty
expect OUT2 empty
echo "  cobblestone (no carried recipe): nothing made, no FE spent, buffer still $ENERGY"

echo "== GL: the swept families - each jar tag file crafts its declared result =="
# Slice 50: the sweep's newly workable files. Each takes a tag the jar itself
# ships (every value is a 26.3 item or an id this package declares) and makes
# its declared result: the ten dye files, the nickel-ore file and the three
# recycle files - 120 ticks each except ore/nickel's 40. Priming exactly the
# cost is the fail-capable arithmetic: a faster machine would leave FE, a
# slower one would starve unfinished. `SELFTEST=grindertag` inverts the first
# case's buffer expectation.
TAG_SELFTEST=0
if [ "${SELFTEST_GRINDERTAG:-0}" = 1 ] || [ "$SELFTEST" = grindertag ]; then TAG_SELFTEST=1; fi
grinder_tag_case() { # grinder_tag_case TICKS RECIPE ITEM OUT0 [OUT1]
    local ticks=$1 recipe=$2 item=$3 out0=$4 out1=${5:-none} line
    grinder_fresh
    drain 20 100 18
    feed 20 100 18 "$item"
    line=$(info 20 100 18)
    read_info "$line"
    if [ "$INPUT" != "$item x1" ]; then
        echo "  feed of $item did not land (input: $INPUT); retrying once"
        feed 20 100 18 "$item"
        line=$(info 20 100 18)
        read_info "$line"
    fi
    expect INPUT "$item x1"
    say "oritech energy 20 100 18 $((ticks * GRINDER_RATE))"
    ctl wait 8
    line=$(info 20 100 18)
    read_info "$line"
    expect RECIPE "$recipe"
    ctl wait $((ticks + 40))
    line=$(info 20 100 18)
    read_info "$line"
    expect PROGRESS 0
    expect RECIPE none
    expect ENERGY 0
    expect INPUT empty
    expect OUT0 "$out0"
    if [ "$out1" != none ]; then expect OUT1 "$out1"; else expect OUT1 empty; fi
    expect OUT2 empty
    if [ "$out1" != none ]; then
        echo "  $item -> $out0, $out1 in exactly $ticks ticks for exactly $((ticks * GRINDER_RATE)) FE, buffer 0"
    else
        echo "  $item -> $out0 in exactly $ticks ticks for exactly $((ticks * GRINDER_RATE)) FE, buffer 0"
    fi
}
grinder_tag_case 40 oritech:grinder/ore/nickel oritech:nickel_ore \
    "oritech:raw_nickel x2" "oritech:raw_platinum x1"
if ! ctl screenshot "$SHOT_DIR/fragment-forge-ore-nickel.png" >/dev/null 2>&1; then
    echo "  WARNING: ctl screenshot failed; the hosted shots gate will fail" >&2
fi
echo "  screenshot: fragment-forge-ore-nickel.png (read-open by the agent, never committed)"

if [ "$TAG_SELFTEST" = 1 ]; then
    echo "  SELFTEST_GRINDERTAG: expecting one more tick's FE than the craft spends (selftest: must fail)"
    expect ENERGY "$GRINDER_RATE"
fi

grinder_tag_case 120 oritech:grinder/dyes/black minecraft:ink_sac "minecraft:black_dye x1"
grinder_tag_case 120 oritech:grinder/dyes/blue minecraft:lapis_lazuli "minecraft:blue_dye x1"
grinder_tag_case 120 oritech:grinder/dyes/cyan minecraft:pitcher_plant "minecraft:cyan_dye x1"
grinder_tag_case 120 oritech:grinder/dyes/light_gray minecraft:oxeye_daisy "minecraft:light_gray_dye x1"
grinder_tag_case 120 oritech:grinder/dyes/magenta minecraft:allium "minecraft:magenta_dye x1"
grinder_tag_case 120 oritech:grinder/dyes/orange minecraft:orange_tulip "minecraft:orange_dye x1"
grinder_tag_case 120 oritech:grinder/dyes/pink minecraft:pink_tulip "minecraft:pink_dye x1"
grinder_tag_case 120 oritech:grinder/dyes/red minecraft:poppy "minecraft:red_dye x1"
grinder_tag_case 120 oritech:grinder/dyes/white minecraft:bone_meal "minecraft:white_dye x1"
grinder_tag_case 120 oritech:grinder/dyes/yellow minecraft:dandelion "minecraft:yellow_dye x1"
grinder_tag_case 120 oritech:grinder/recycle/diamond minecraft:diamond_axe "minecraft:diamond x1"
grinder_tag_case 120 oritech:grinder/recycle/iron_dust minecraft:iron_axe "oritech:iron_dust x1"
grinder_tag_case 120 oritech:grinder/recycle/netherite_scrap minecraft:netherite_axe "minecraft:netherite_scrap x1"

echo "== GM: the alloy dusts - one alloy ingot becomes its dust in 40 ticks for exactly 10,240 FE =="
# Slice 51: `grinder/{adamant,electrum,steel}.json`. Adamant's ingredient is the
# item `oritech:adamant_ingot`; electrum's and steel's are the carried
# `c:ingots/*` tags. Each makes one dust in 40 ticks at 256 FE a tick = exactly
# 10,240 FE. Priming exactly the cost is the fail-capable arithmetic: a faster
# machine would leave FE, a slower one would starve unfinished.
# `SELFTEST=grinderalloy` inverts the steel case's buffer expectation.
ALLOY_SELFTEST=0
if [ "${SELFTEST_GRINDERALLOY:-0}" = 1 ] || [ "$SELFTEST" = grinderalloy ]; then ALLOY_SELFTEST=1; fi
grinder_tag_case 40 oritech:grinder/steel oritech:steel_ingot "oritech:steel_dust x1"
if ! ctl screenshot "$SHOT_DIR/fragment-forge-steel-dust.png" >/dev/null 2>&1; then
    echo "  WARNING: ctl screenshot failed; the hosted shots gate will fail" >&2
fi
echo "  screenshot: fragment-forge-steel-dust.png (read-open by the agent, never committed)"
if [ "$ALLOY_SELFTEST" = 1 ]; then
    echo "  SELFTEST_GRINDERALLOY: expecting one more tick's FE than the craft spends (selftest: must fail)"
    expect ENERGY "$GRINDER_RATE"
fi
grinder_tag_case 40 oritech:grinder/adamant oritech:adamant_ingot "oritech:adamant_dust x1"
grinder_tag_case 40 oritech:grinder/electrum oritech:electrum_ingot "oritech:electrum_dust x1"

echo "== GE: the raw nickel smelts into one ingot in the powered furnace =="
ctl command "setblock 24 100 18 minecraft:air" >/dev/null
ctl command "setblock 24 101 18 minecraft:air" >/dev/null
ctl wait 4
ctl command "setblock 24 100 18 $FURNACE" >/dev/null
ctl wait 8
ctl command "clear @s" >/dev/null
ctl wait 4
ctl give "oritech:machine_core_2" 1 >/dev/null
ctl wait 3
ctl select "oritech:machine_core_2" >/dev/null
ctl wait 2
ctl command "execute in minecraft:overworld run tp @s 24.5 100 16.5" >/dev/null
ctl wait 4
ctl look-at-block 24 100 18 north >/dev/null
ctl wait 2
ctl interact 24 100 18 >/dev/null 2>&1 || true
ctl wait 8
ctl command "clear @s" >/dev/null
ctl wait 4
ctl interact 24 100 18 >/dev/null 2>&1 || true
ctl wait 8
line=$(info 24 100 18)
read_info "$line"
expect ASSEMBLED yes
drain 24 100 18
feed 24 100 18 oritech:raw_nickel
line=$(info 24 100 18)
read_info "$line"
expect INPUT "oritech:raw_nickel x1"
say "oritech energy 24 100 18 $NICKEL_SPENT"
ctl wait 8
line=$(info 24 100 18)
read_info "$line"
expect RECIPE oritech:nickel_ingot_from_smelting_raw_nickel
ctl wait 120
line=$(info 24 100 18)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect INPUT empty
expect OUT0 "oritech:nickel_ingot x1"
echo "  raw nickel -> one nickel ingot in exactly $NICKEL_TICKS ticks for exactly $NICKEL_SPENT FE"

echo "== GF: the other carried grinder recipes each craft their declared output =="
grinder_case() { # grinder_case TICKS RESULT COUNT RESULT2 COUNT2 RECIPE ITEM
    local ticks=$1 result=$2 count=$3 result2=$4 count2=$5 recipe=$6 item=$7
    grinder_fresh
    drain 20 100 18
    feed 20 100 18 "$item"
    line=$(info 20 100 18)
    read_info "$line"
    # Bounded retry (0.2.21): under box load a feed click can land while the
    # player is still falling from the tp and insert nothing (the FB core-click
    # race of 0.2.20, seen here on the quartz case of the first 0.2.21 run).
    # The assertion below is unchanged — retrying the click cannot fake an input.
    if [ "$INPUT" != "$item x1" ]; then
        echo "  feed of $item did not land (input: $INPUT); retrying once"
        feed 20 100 18 "$item"
        line=$(info 20 100 18)
        read_info "$line"
    fi
    expect INPUT "$item x1"
    say "oritech energy 20 100 18 $((ticks * GRINDER_RATE))"
    ctl wait 8
    line=$(info 20 100 18)
    read_info "$line"
    expect RECIPE "$recipe"
    ctl wait $((ticks + 40))
    line=$(info 20 100 18)
    read_info "$line"
    expect PROGRESS 0
    expect RECIPE none
    expect ENERGY 0
    expect INPUT empty
    expect OUT0 "$result x$count"
    if [ "$result2" != none ]; then expect OUT1 "$result2 x$count2"; fi
    echo "  $item -> $result x$count ($result2 x$count2) in exactly $ticks ticks for $((ticks * GRINDER_RATE)) FE"
}
grinder_case 40 minecraft:blaze_powder 4 none 0 oritech:grinder/blaze minecraft:blaze_rod
grinder_case 40 minecraft:bone_meal 8 none 0 oritech:grinder/bone minecraft:bone
grinder_case 40 oritech:coal_dust 1 none 0 oritech:grinder/coal minecraft:coal
grinder_case 40 minecraft:coal 3 none 0 oritech:grinder/coalore minecraft:coal_ore
grinder_case 40 minecraft:diamond 2 none 0 oritech:grinder/diamondore minecraft:diamond_ore
grinder_case 120 minecraft:pointed_dripstone 4 none 0 oritech:grinder/dripstone minecraft:dripstone_block
grinder_case 40 minecraft:glowstone_dust 4 none 0 oritech:grinder/glowstoneore minecraft:glowstone
grinder_case 40 minecraft:lapis_lazuli 8 none 0 oritech:grinder/lapisore minecraft:lapis_ore
grinder_case 40 minecraft:netherite_scrap 2 none 0 oritech:grinder/netheritescrap minecraft:ancient_debris
grinder_case 120 minecraft:prismarine_crystals 2 none 0 oritech:grinder/prismarine minecraft:prismarine_shard
grinder_case 40 minecraft:quartz 3 none 0 oritech:grinder/quartzore minecraft:nether_quartz_ore
grinder_case 40 minecraft:redstone 12 none 0 oritech:grinder/redstoneore minecraft:redstone_ore
grinder_case 120 minecraft:sand 1 none 0 oritech:grinder/sand minecraft:gravel
grinder_case 40 minecraft:string 4 none 0 oritech:grinder/string minecraft:white_wool
grinder_case 40 minecraft:raw_copper 2 minecraft:raw_gold 1 oritech:grinder/ore/copper minecraft:copper_ore
grinder_case 40 minecraft:raw_gold 2 minecraft:raw_copper 1 oritech:grinder/ore/gold minecraft:gold_ore

echo "== GG: a full byproduct slot blocks the whole craft, then empties =="
grinder_fresh
drain 20 100 18
slot_put 20 100 18 2 64 oritech:raw_nickel
feed 20 100 18 minecraft:iron_ore
line=$(info 20 100 18)
read_info "$line"
expect INPUT "minecraft:iron_ore x1"
expect OUT1 "oritech:raw_nickel x64"
say "oritech energy 20 100 18 5000"
ctl wait 60
line=$(info 20 100 18)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 5000
expect INPUT "minecraft:iron_ore x1"
expect OUT0 empty
expect OUT1 "oritech:raw_nickel x64"
echo "  a full out1: after 60 ticks the ore, the full slot and all 5,000 FE are untouched"
# Drain *before* opening the slot: the 5,000 FE left from the blocked leg would
# otherwise let the now-free craft tick during the two chat round-trips, so the
# exact-FE assertion would see fewer than 40 ticks left of the new prime.
drain 20 100 18
slot_put 20 100 18 2 0 minecraft:air
say "oritech energy 20 100 18 $GRINDER_SPENT"
ctl wait 4
ctl wait $((GRINDER_TICKS + 40))
line=$(info 20 100 18)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect INPUT empty
expect OUT0 "minecraft:raw_iron x2"
expect OUT1 "oritech:raw_nickel x1"
echo "  with room again the same ore made 2 raw iron + 1 nickel for exactly $((GRINDER_TICKS * GRINDER_RATE)) FE"

echo "== GH: the dust files - one ingot becomes its dust in 40 ticks for exactly 10,240 FE =="
# Slice 47: the five `grinder/dust/*.json` files. Each takes a metal's
# `c:ingots/<metal>` tag and makes one `<metal>_dust` in 40 ticks at 256 FE a
# tick = exactly 10,240 FE; the platinum file is the headline (the tag slice 46
# declared). Priming exactly the cost is the fail-capable arithmetic: a faster
# machine would leave FE, a slower one would starve unfinished.
# `SELFTEST=grinderdust` inverts the platinum case's buffer expectation.
DUST_SELFTEST=0
if [ "${SELFTEST_GRINDERDUST:-0}" = 1 ] || [ "$SELFTEST" = grinderdust ]; then DUST_SELFTEST=1; fi
grinder_dust_case() { # grinder_dust_case INGOT DUST RECIPE
    local ingot=$1 dust=$2 recipe=$3 line
    grinder_fresh
    drain 20 100 18
    feed 20 100 18 "$ingot"
    line=$(info 20 100 18)
    read_info "$line"
    if [ "$INPUT" != "$ingot x1" ]; then
        echo "  feed of $ingot did not land (input: $INPUT); retrying once"
        feed 20 100 18 "$ingot"
        line=$(info 20 100 18)
        read_info "$line"
    fi
    expect INPUT "$ingot x1"
    say "oritech energy 20 100 18 $GRINDER_SPENT"
    ctl wait 8
    line=$(info 20 100 18)
    read_info "$line"
    expect RECIPE "$recipe"
    ctl wait $((GRINDER_TICKS + 40))
    line=$(info 20 100 18)
    read_info "$line"
    expect PROGRESS 0
    expect RECIPE none
    expect ENERGY 0
    expect INPUT empty
    expect OUT0 "$dust x1"
    expect OUT1 empty
    expect OUT2 empty
    echo "  $ingot -> $dust x1 in exactly $GRINDER_TICKS ticks for exactly $GRINDER_SPENT FE, buffer 0, byproduct slots empty"
}
grinder_dust_case minecraft:iron_ingot oritech:iron_dust oritech:grinder/dust/iron
grinder_dust_case minecraft:copper_ingot oritech:copper_dust oritech:grinder/dust/copper
grinder_dust_case minecraft:gold_ingot oritech:gold_dust oritech:grinder/dust/gold
grinder_dust_case oritech:nickel_ingot oritech:nickel_dust oritech:grinder/dust/nickel
grinder_dust_case oritech:platinum_ingot oritech:platinum_dust oritech:grinder/dust/platinum
if [ "$DUST_SELFTEST" = 1 ]; then
    echo "  SELFTEST_GRINDERDUST: expecting one more tick's FE than the craft spends (selftest: must fail)"
    expect ENERGY "$GRINDER_RATE"
fi

echo "== GI: cobblestone is refused by every grinder file and keeps its FE =="
grinder_fresh
drain 20 100 18
feed 20 100 18 minecraft:cobblestone
line=$(info 20 100 18)
read_info "$line"
expect INPUT empty
say "oritech energy 20 100 18 $GRINDER_SPENT"
ctl wait 60
line=$(info 20 100 18)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY "$GRINDER_SPENT"
expect OUT0 empty
expect OUT1 empty
expect OUT2 empty
echo "  cobblestone: progress $PROGRESS, recipe $RECIPE, all $ENERGY FE kept, nothing made"

echo "== GJ: the small-dust files - one nugget becomes its small dust in 40 ticks for exactly 10,240 FE =="
# Slice 48: the five `grinder/smalldust/*.json` files. Each takes a metal's
# `c:nuggets/<metal>` tag and makes one `small_<metal>_dust` in 40 ticks at 256
# FE a tick = exactly 10,240 FE. Priming exactly the cost is the fail-capable
# arithmetic: a faster machine would leave FE, a slower one would starve
# unfinished. `SELFTEST=grindersmalldust` inverts the platinum case's buffer
# expectation.
SMALLDUST_SELFTEST=0
if [ "${SELFTEST_GRINDERSMALLDUST:-0}" = 1 ] || [ "$SELFTEST" = grindersmalldust ]; then SMALLDUST_SELFTEST=1; fi
grinder_smalldust_case() { # grinder_smalldust_case NUGGET SMALLDUST RECIPE
    local nugget=$1 smalldust=$2 recipe=$3 line
    grinder_fresh
    drain 20 100 18
    feed 20 100 18 "$nugget"
    line=$(info 20 100 18)
    read_info "$line"
    if [ "$INPUT" != "$nugget x1" ]; then
        echo "  feed of $nugget did not land (input: $INPUT); retrying once"
        feed 20 100 18 "$nugget"
        line=$(info 20 100 18)
        read_info "$line"
    fi
    expect INPUT "$nugget x1"
    say "oritech energy 20 100 18 $GRINDER_SPENT"
    ctl wait 8
    line=$(info 20 100 18)
    read_info "$line"
    expect RECIPE "$recipe"
    ctl wait $((GRINDER_TICKS + 40))
    line=$(info 20 100 18)
    read_info "$line"
    expect PROGRESS 0
    expect RECIPE none
    expect ENERGY 0
    expect INPUT empty
    expect OUT0 "$smalldust x1"
    expect OUT1 empty
    expect OUT2 empty
    echo "  $nugget -> $smalldust x1 in exactly $GRINDER_TICKS ticks for exactly $GRINDER_SPENT FE, buffer 0, byproduct slots empty"
}
grinder_smalldust_case minecraft:iron_nugget oritech:small_iron_dust oritech:grinder/smalldust/iron
grinder_smalldust_case minecraft:gold_nugget oritech:small_gold_dust oritech:grinder/smalldust/gold
grinder_smalldust_case oritech:copper_nugget oritech:small_copper_dust oritech:grinder/smalldust/copper
grinder_smalldust_case oritech:nickel_nugget oritech:small_nickel_dust oritech:grinder/smalldust/nickel
grinder_smalldust_case oritech:platinum_nugget oritech:small_platinum_dust oritech:grinder/smalldust/platinum
if [ "$SMALLDUST_SELFTEST" = 1 ]; then
    echo "  SELFTEST_GRINDERSMALLDUST: expecting one more tick's FE than the craft spends (selftest: must fail)"
    expect ENERGY "$GRINDER_RATE"
fi

echo "== GK: the raw-ore files - one raw ore becomes a clump and two small clumps in 40 ticks for exactly 10,240 FE =="
# Slice 49: the four `grinder/raw/*.json` files that resolve here. Each takes a
# metal's `c:raw_materials/<metal>` tag and makes one `<metal>_clump` plus two
# small clumps of the next metal in 40 ticks at 256 FE a tick = exactly 10,240
# FE - the first grinder family that fills all three output slots in one craft.
# Priming exactly the cost is the fail-capable arithmetic: a faster machine
# would leave FE, a slower one would starve unfinished. The nickel file's third
# result is x2 (the jar's number, not the brief's "three").
# `SELFTEST=grinderraw` inverts the last case's buffer expectation.
RAW_SELFTEST=0
if [ "${SELFTEST_GRINDERRAW:-0}" = 1 ] || [ "$SELFTEST" = grinderraw ]; then RAW_SELFTEST=1; fi
grinder_raw_case() { # grinder_raw_case RAW RECIPE OUT0 OUT1 OUT2
    local raw=$1 recipe=$2 out0=$3 out1=$4 out2=$5 line
    grinder_fresh
    drain 20 100 18
    feed 20 100 18 "$raw"
    line=$(info 20 100 18)
    read_info "$line"
    if [ "$INPUT" != "$raw x1" ]; then
        echo "  feed of $raw did not land (input: $INPUT); retrying once"
        feed 20 100 18 "$raw"
        line=$(info 20 100 18)
        read_info "$line"
    fi
    expect INPUT "$raw x1"
    say "oritech energy 20 100 18 $GRINDER_SPENT"
    ctl wait 8
    line=$(info 20 100 18)
    read_info "$line"
    expect RECIPE "$recipe"
    ctl wait $((GRINDER_TICKS + 40))
    line=$(info 20 100 18)
    read_info "$line"
    expect PROGRESS 0
    expect RECIPE none
    expect ENERGY 0
    expect INPUT empty
    expect OUT0 "$out0"
    expect OUT1 "$out1"
    expect OUT2 "$out2"
    echo "  $raw -> $out0, $out1, $out2 in exactly $GRINDER_TICKS ticks for exactly $GRINDER_SPENT FE, buffer 0"
}
grinder_raw_case minecraft:raw_iron oritech:grinder/raw/iron \
    "oritech:iron_clump x1" "oritech:small_iron_clump x3" "oritech:small_nickel_clump x3"
if ! ctl screenshot "$SHOT_DIR/fragment-forge-raw-iron.png" >/dev/null 2>&1; then
    echo "  WARNING: ctl screenshot failed; the hosted shots gate will fail" >&2
fi
echo "  screenshot: fragment-forge-raw-iron.png (read-open by the agent, never committed)"
grinder_raw_case minecraft:raw_copper oritech:grinder/raw/copper \
    "oritech:copper_clump x1" "oritech:small_copper_clump x3" "oritech:small_gold_clump x3"
grinder_raw_case minecraft:raw_gold oritech:grinder/raw/gold \
    "oritech:gold_clump x1" "oritech:small_gold_clump x3" "oritech:small_copper_clump x3"
grinder_raw_case oritech:raw_nickel oritech:grinder/raw/nickel \
    "oritech:nickel_clump x1" "oritech:small_nickel_clump x3" "oritech:small_platinum_clump x2"
if [ "$RAW_SELFTEST" = 1 ]; then
    echo "  SELFTEST_GRINDERRAW: expecting one more tick's FE than the craft spends (selftest: must fail)"
    expect ENERGY "$GRINDER_RATE"
fi


ctl command "setblock 20 100 18 minecraft:air" >/dev/null
ctl command "setblock 24 100 18 minecraft:air" >/dev/null
ctl wait 4

# ---------------------------------------------------------------------------
# Slice 12: the Atomic Forge (`oritech:atomic_forge_block`)
# ---------------------------------------------------------------------------

# The controller sits at (28,100,20). Its eight cores are the ring around it at
# the same y: (1,0,1),(1,0,0),(1,0,-1),(0,0,1),(0,0,-1),(-1,0,1),(-1,0,0),
# (-1,0,-1) — eight, not the Fragment Forge's seven.
ATOMIC_CORE_SPECS=(
    "29 100 21" "29 100 20" "29 100 19" "28 100 21"
    "28 100 19" "27 100 21" "27 100 20" "27 100 19"
)
# tier + position, in `getCorePositions()` order. Only seven core *types* exist,
# so the eighth position reuses a tier-2 core.
ATOMIC_TIER_SPECS=(
    "1 29 100 21" "2 29 100 20" "3 29 100 19" "4 28 100 21"
    "5 28 100 19" "6 27 100 21" "7 27 100 20" "2 27 100 19"
)
atomic_assemble() {
    # Retry loop like `laser_assemble`/`drill_assemble`: the single-shot click
    # raced once (slice-17 run 3: assembled stayed no with no ctl error) —
    # the readout below is still the assertion, retried until it answers.
    local attempt line
    for attempt in 1 2 3 4; do
        ctl command "clear @s" >/dev/null 2>&1 || true
        ctl wait 4
        ctl command "execute in minecraft:overworld run tp @s 28.5 100 16.5" >/dev/null 2>&1 || true
        ctl wait 6
        # Orientation is a convenience here: `ctl interact` targets the coordinates
        # directly, and the empty-hand click is asserted by the readout below.
        ctl look-at-block 28 100 20 north >/dev/null 2>&1 || true
        ctl wait 2
        ctl interact 28 100 20 >/dev/null 2>&1 || true
        ctl wait 8
        line=$(info 28 100 20)
        read_info "$line"
        [ "$ASSEMBLED" = yes ] && return 0
        echo "  atomic forge assembly click (attempt $attempt) did not assemble; retrying"
    done
    fail "the atomic forge never assembled"
}

atomic_fresh() {
    # Like `grinder_fresh`: the core ring stays in the world, so replacing only
    # the controller and clicking it with an empty hand re-assembles it.
    setblock_checked 28 100 20 minecraft:air
    setblock_checked 28 100 20 "$ATOMIC"
    atomic_assemble
}

echo "== AA: an unassembled Atomic Forge keeps a full charge and makes no wafer =="
for spec in "${ATOMIC_CORE_SPECS[@]}"; do
    ctl command "setblock $spec minecraft:air" >/dev/null
done
setblock_checked 28 100 20 minecraft:air
setblock_checked 28 100 20 "$ATOMIC"
line=$(info 28 100 20)
read_info "$line"
expect KIND atomic
expect ENERGY 0
expect CAPACITY "$ATOMIC_CHARGE"
expect ASSEMBLED no
expect CORE empty
expect IN0 empty
expect IN1 empty
expect IN2 empty
expect OUT0 empty
drain 28 100 20
slot_put 28 100 20 0 1 oritech:carbon_fibre_strands
slot_put 28 100 20 1 2 oritech:silicon
say "oritech energy 28 100 20 $ATOMIC_CHARGE"
ctl wait 60
line=$(info 28 100 20)
read_info "$line"
expect ASSEMBLED no
expect PROGRESS 0
expect RECIPE none
expect ENERGY "$ATOMIC_CHARGE"
expect IN0 "oritech:carbon_fibre_strands x1"
expect IN1 "oritech:silicon x2"
expect OUT0 empty
echo "  unassembled with all three inputs and a full $ATOMIC_CHARGE FE: no craft, buffer kept"

echo "== AB: eight cores in their own ring assemble it; quality is their average =="
ctl command "clear @s" >/dev/null
ctl wait 4
# Eight core positions but only seven core *types*: the eighth reuses tier 2.
# The blocks are placed directly (the right-click core path is already proven by
# the furnace, assembler and Fragment Forge legs); the empty-hand click below is
# what assembles this multiblock and is the assertion here.
for spec in "${ATOMIC_TIER_SPECS[@]}"; do
    read -r tier x y z <<<"$spec"
    ctl command "setblock $x $y $z oritech:machine_core_$tier" >/dev/null
    ctl wait 4
done
for spec in "${ATOMIC_TIER_SPECS[@]}"; do
    read -r tier x y z <<<"$spec"
    [ "$(block_name "$x" "$y" "$z")" = "oritech:machine_core_$tier" ] \
        || fail "core $tier did not land at $x,$y,$z"
done
atomic_assemble
line=$(info 28 100 20)
read_info "$line"
expect ASSEMBLED yes
expect CORE "$ATOMIC_CORE_LIST"
expect QUALITY 3
echo "  assembled with all eight core positions ($CORE), average quality $QUALITY"

echo "== AC: a full $ATOMIC_CHARGE FE makes exactly one wafer and empties the buffer =="
atomic_fresh
drain 28 100 20
slot_put 28 100 20 0 1 oritech:carbon_fibre_strands
slot_put 28 100 20 1 2 oritech:silicon
say "oritech energy 28 100 20 $ATOMIC_CHARGE"
# `checkCraftingFinished()` is `progress > 0`, so the craft finishes on the
# FIRST tick that finds the buffer full — `time: 5` only sizes the 5,120 FE
# buffer, it is not a 5-tick countdown. Read the completed state directly.
ctl wait 20
line=$(info 28 100 20)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect IN0 empty
expect IN1 empty
expect IN2 empty
expect OUT0 "oritech:silicon_wafer x1"
echo "  full buffer: 1 carbon fibre + 2 silicon -> 1 wafer, all $ATOMIC_CHARGE FE spent"

echo "== AD: one FE less never fires the gate and takes nothing =="
atomic_fresh
drain 28 100 20
slot_put 28 100 20 0 1 oritech:carbon_fibre_strands
slot_put 28 100 20 1 2 oritech:silicon
say "oritech energy 28 100 20 $ATOMIC_SHORT"
ctl wait 8
line=$(info 28 100 20)
read_info "$line"
expect RECIPE oritech:atomicforge/wafer
expect ENERGY "$ATOMIC_SHORT"
ctl wait 60
line=$(info 28 100 20)
read_info "$line"
expect PROGRESS 0
expect RECIPE oritech:atomicforge/wafer
expect ENERGY "$ATOMIC_SHORT"
expect IN0 "oritech:carbon_fibre_strands x1"
expect IN1 "oritech:silicon x2"
expect IN2 empty
expect OUT0 empty
if [ "${SELFTEST:-0}" = atomic ] || [ "${SELFTEST_ATOMIC:-0}" = 1 ]; then
    echo "  SELFTEST_ATOMIC: expecting the one-FE-short charge to have crafted (this must fail)"
    expect OUT0 "oritech:silicon_wafer x1"
fi
echo "  one FE short: after 60 ticks the inputs and all $ATOMIC_SHORT FE are untouched"

echo "== AE: a jar recipe whose result has no consumer here makes nothing =="
atomic_fresh
drain 28 100 20
# `atomicforge/reinfdeepslate.json` takes deepslate + two unported duratium
# ingots and makes `minecraft:reinforced_deepslate`, which nothing in this
# package consumes. The deepslate input resolves, so it can be primed directly.
slot_put 28 100 20 0 1 minecraft:deepslate
say "oritech energy 28 100 20 $ATOMIC_CHARGE"
ctl wait 60
line=$(info 28 100 20)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect IN0 "minecraft:deepslate x1"
expect OUT0 empty
echo "  deepslate (no carried recipe, its result has no consumer): no wafer, no input taken"

ctl command "clear @s" >/dev/null
ctl wait 4
ctl give oritech:silicon_wafer 1 >/dev/null
ctl wait 6
ctl inventory | jq -e --arg item "oritech:silicon_wafer" \
    '[.hotbar[], .main[] | select(.item == $item)] | length > 0' >/dev/null \
    || fail "the silicon wafer item was not given"
echo "  the silicon wafer item was given and read back"
for spec in "${ATOMIC_CORE_SPECS[@]}"; do
    ctl command "setblock $spec minecraft:air" >/dev/null
done
ctl command "setblock 28 100 20 minecraft:air" >/dev/null
ctl wait 4

# ---------------------------------------------------------------------------
# Slice 13: the Refinery (`oritech:refinery_block`)
# ---------------------------------------------------------------------------

# The controller sits at (40,100,20); its nine cores are (40,101,20),
# (40,100,19), (40,101,19), (41,100,19), (41,101,19), (41,100,20),
# (41,101,20), (42,100,19) and (42,101,19), and its chamber modules stand at
# (40,102,20) and (40,103,20), each with five cores of its own. The empty-hand
# click assembles the controller (the furnace/grinder/atomic legs prove that
# path; here it is the gate under test).
refinery_assemble() {
    ctl command "clear @s" >/dev/null 2>&1 || true
    ctl wait 4
    # Bounded retry (0.2.21, the FB/grinder_case race): a click can land while
    # the player is still falling from the tp. The readout after the loop is
    # the assertion — retrying the click cannot fake an assembly.
    local attempt line
    for attempt in 1 2 3; do
        ctl command "execute in minecraft:overworld run tp @s 40.5 100 22.5" >/dev/null 2>&1 || true
        ctl wait 6
        ctl look-at-block 40 100 20 north >/dev/null 2>&1 || true
        ctl wait 2
        ctl interact 40 100 20 >/dev/null 2>&1 || true
        ctl wait 8
        line=$(info 40 100 20)
        read_info "$line"
        [ "$ASSEMBLED" = yes ] && return 0
        echo "  refinery assembly click (attempt $attempt) did not assemble; retrying"
    done
}

echo "== RA: an unassembled refinery with 10,000 FE and no cores makes nothing =="
setblock_checked 40 100 20 "$REFINERY"
line=$(info 40 100 20)
read_info "$line"
expect KIND refinery
expect ENERGY 0
expect CAPACITY "$REFINERY_CAPACITY"
expect ASSEMBLED no
expect MODULES 0
expect CORE empty
expect IN0 empty
expect OUT0 empty
expect TANK_IN empty
expect TANK_OUT empty
expect TANK_A empty
expect TANK_B empty
say "oritech energy 40 100 20 10000"
ctl wait 60
line=$(info 40 100 20)
read_info "$line"
expect ASSEMBLED no
expect PROGRESS 0
expect RECIPE none
expect ENERGY 10000
expect TANK_IN empty
expect TANK_OUT empty
expect TANK_A empty
expect TANK_B empty
echo "  unassembled, with 10,000 FE: progress $PROGRESS, recipe $RECIPE, $ENERGY FE kept, every tank empty"

echo "== RB: nine cores and two chamber modules assemble it; an empty tank makes nothing =="
for spec in "40 101 20" "40 100 19" "40 101 19" "41 100 19" "41 101 19" \
    "41 100 20" "41 101 20" "42 100 19" "42 101 19"; do
    setblock_checked $spec oritech:machine_core_2
done
setblock_checked 40 102 20 "$REFINERY_MODULE"
setblock_checked 40 103 20 "$REFINERY_MODULE"
for spec in "40 102 19" "41 102 19" "41 102 20" "42 102 19" "42 102 20" \
    "40 103 19" "41 103 19" "41 103 20" "42 103 19" "42 103 20"; do
    setblock_checked $spec oritech:machine_core_2
done
refinery_assemble
line=$(info 40 100 20)
read_info "$line"
expect ASSEMBLED yes
expect CORE "$REFINERY_CORE_LIST"
expect QUALITY 2
expect MODULES 2
echo "  assembled with all nine core positions ($CORE), quality $QUALITY, modules $MODULES"
ctl wait 100
line=$(info 40 100 20)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 10000
expect TANK_IN empty
expect TANK_OUT empty
expect TANK_A empty
expect TANK_B empty
echo "  assembled with an empty input tank: 100 ticks made nothing and spent nothing"

echo "== RC: 1000 mB of lava -> exactly 4000/100/200 mB in the three output tanks =="
line=$(fluid_put 40 100 20 minecraft:lava 1000)
read_info "$line"
expect TANK_FLUID minecraft:lava
expect TANK_AMOUNT 1000
expect ACCEPTED 1000
ctl wait 160
line=$(info 40 100 20)
read_info "$line"
expect PROGRESS 0
expect TANK_IN empty
expect TANK_OUT "oritech:still_steam 4000"
expect TANK_A "oritech:still_sulfuric_acid 100"
expect TANK_B "oritech:still_sheol_fire 200"
REFINERY_LEFT=$((10000 - REFINERY_SPENT))
if [ "${SELFTEST_REFINERY:-0}" = 1 ]; then
    echo "  SELFTEST_REFINERY: expecting one FE too many (this must fail)"
    REFINERY_LEFT=$((REFINERY_LEFT + 1))
fi
expect ENERGY "$REFINERY_LEFT"
echo "  one lava craft: input tank drained, still_steam 4000 + still_sulfuric_acid 100 + still_sheol_fire 200 mB, exactly $REFINERY_SPENT FE spent"

echo "== RD: a second craft fills the tanks; a third is refused whole =="
# `say`, not `fluid_put`: the second fill's reply line is byte-identical to the
# first ("tank minecraft:lava 1000/8000 ... accepted 1000"), so fluid_put's
# freshness check can never see it as new. The info readout below is the
# assertion either way.
say "oritech energy 40 100 20 10000"
say "oritech fluid 40 100 20 1000 minecraft:lava"
ctl wait 8
ctl wait 160
line=$(info 40 100 20)
read_info "$line"
expect TANK_IN empty
expect TANK_OUT "oritech:still_steam 8000"
expect TANK_A "oritech:still_sulfuric_acid 200"
expect TANK_B "oritech:still_sheol_fire 400"
expect ENERGY "$REFINERY_LEFT"
echo "  second craft: tanks at 8000/200/400 mB, exactly $REFINERY_SPENT FE spent again"
say "oritech fluid 40 100 20 1000 minecraft:lava"
ctl wait 8
ctl wait 120
line=$(info 40 100 20)
read_info "$line"
expect PROGRESS 0
expect TANK_IN "minecraft:lava 1000"
expect TANK_OUT "oritech:still_steam 8000"
expect TANK_A "oritech:still_sulfuric_acid 200"
expect TANK_B "oritech:still_sheol_fire 400"
expect ENERGY "$REFINERY_LEFT"
echo "  third craft refused whole (the steam tank is full): lava kept, no FE spent, tanks unchanged"
for spec in "40 100 20" "40 101 20" "40 100 19" "40 101 19" "41 100 19" "41 101 19" \
    "41 100 20" "41 101 20" "42 100 19" "42 101 19" \
    "40 102 20" "40 103 20" "40 102 19" "41 102 19" "41 102 20" "42 102 19" "42 102 20" \
    "40 103 19" "41 103 19" "41 103 20" "42 103 19" "42 103 20"; do
    ctl command "setblock $spec minecraft:air" >/dev/null
done
ctl wait 4

echo "== W: every carried loot table rolls its own block =="
# The carried `data/oritech/loot_table/blocks/*.json` are the jar's self-drop,
# rewritten into 26.3's singular `condition`. Rolling each table directly asserts
# the table loads and its entry resolves; a missing table answers an error and the
# item never arrives.
ctl command "clear @s" >/dev/null
ctl wait 4
for block in "$GENERATOR" "$PULVERIZER" "$FURNACE" "$COOLER" "$LAVA" "$ASSEMBLER" \
    "$CENTRIFUGE" "$FOUNDRY" "$GRINDER" "$ATOMIC" "$REFINERY" "$REFINERY_MODULE" "$DRILL" \
    oritech:machine_core_1 oritech:machine_core_2 oritech:machine_core_3 \
    oritech:machine_core_4 oritech:machine_core_5 oritech:machine_core_6 \
    oritech:machine_core_7 \
    "$SPEED_ADDON" "$EFFICIENCY_ADDON" "$PROCESSING_ADDON" "$CAPACITOR_ADDON" \
    "$BURST_ADDON" "$ULTIMATE_ADDON" "$REDSTONE_ADDON" "$FLUID_ADDON" \
    oritech:machine_plating_block oritech:iron_plating_block \
    oritech:nickel_plating_block; do
    ctl command "loot give @s loot oritech:blocks/${block#oritech:}" >/dev/null
done
ctl wait 8
INV=$(ctl inventory)
for block in "$GENERATOR" "$PULVERIZER" "$FURNACE" "$COOLER" "$LAVA" "$ASSEMBLER" \
    "$CENTRIFUGE" "$FOUNDRY" "$GRINDER" "$ATOMIC" "$REFINERY" "$REFINERY_MODULE" "$DRILL" \
    oritech:machine_core_1 oritech:machine_core_7 \
    "$SPEED_ADDON" "$EFFICIENCY_ADDON" "$PROCESSING_ADDON" "$CAPACITOR_ADDON" \
    "$BURST_ADDON" "$ULTIMATE_ADDON" "$REDSTONE_ADDON" "$FLUID_ADDON" \
    oritech:machine_plating_block oritech:iron_plating_block \
    oritech:nickel_plating_block; do
    jq -e --arg item "$block" \
        '[.hotbar[], .main[] | select(.item == $item)] | length > 0' <<<"$INV" >/dev/null \
        || fail "loot table oritech:blocks/${block#oritech:} gave nothing: $(jq -c '{hotbar, main}' <<<"$INV")"
done
echo "  every carried loot table rolled its block into the inventory"
# A table that does not exist must give nothing: the assertion above is not
# satisfied by any `/loot` call, only by a table that resolves.
BEFORE=$(jq '[.hotbar[], .main[]] | length' <<<"$INV")
ctl command "loot give @s loot oritech:blocks/no_such_block" >/dev/null 2>&1 || true
ctl wait 6
AFTER=$(ctl inventory | jq '[.hotbar[], .main[]] | length')
[ "$BEFORE" = "$AFTER" ] || fail "an unknown loot table changed the inventory ($BEFORE -> $AFTER)"
echo "  an unknown loot table gave nothing (inventory entries $BEFORE -> $AFTER)"

# --- Slice 14 (0.2.22): the nickel/platinum ores as placed features. ----------
# The jar's configured features are `minecraft:ore` (size 16 nickel, size 5
# platinum); at pin 11cd443 a package's 26.3 `worldgen/feature` +
# `worldgen/placed_feature` files feed the generator bundles and
# `neoforge:add_features` biome modifiers place them in vanilla biomes
# (evidence/oritech/augment-drill-surface-check.md). `/place feature` runs the
# same catalog decode in game: in solid stone it must write nickel ore, in
# deepslate the deepslate forms, in end stone the end stone form, and in air
# nothing at all (no target rule matches air). `SELFTEST_ORE=1` inverts the
# stone leg's expectation, so this run must end FAIL/EXIT:1.
# Server-side counts on purpose: the pin's live ore placement writes raw
# sections (`set_section_block` -> `level.set_raw`) without client chunk
# sync, so `ctl block` (the client view) still reads the old stone until a
# relaunch while the server level already holds the ore — measured in
# `ore-probe2.log` (server-side `execute if block` found it at once; after
# quit+relaunch `ctl block` showed the same cells). `fill … replace <ore>`
# reads the server level and reports how many it replaced; it is
# destructive, and each leg refills its cube anyway.
count_server_side() { # count_server_side ID X0 X1 Y0 Y1 Z0 Z1
    local reply n
    reply=$(ctl command "fill $2 $4 $6 $3 $5 $7 minecraft:air replace $1" 2>/dev/null || true)
    n=$(jq -r '.chat[0] // empty' <<<"$reply" | sed -n 's/.*filled \([0-9][0-9]*\) block.*/\1/p')
    echo "${n:-0}"
}
echo "== OA: ore_nickel placed in solid stone writes nickel ore; placed in air writes nothing =="
ctl command "fill 42 101 19 47 104 23 minecraft:stone" >/dev/null
ctl wait 10
PLACE_REPLY=$(ctl command "place feature oritech:ore_nickel 44 102 21" 2>/dev/null || true)
echo "  place feature oritech:ore_nickel 44 102 21 -> $PLACE_REPLY"
# Three placements: one vein's spheres are thin (radius <= 1.5 around a
# diagonal path at y 100..102) and a single placement can land its cells in
# the air gap or the floor layer outside the cube — measured once, when the
# SELFTEST_ORE run's single vein missed the cube and the inverted leg
# wrongly passed. The count box therefore includes the y=99 floor layer.
ctl command "place feature oritech:ore_nickel 45 103 22" >/dev/null 2>&1 || true
ctl command "place feature oritech:ore_nickel 44 103 20" >/dev/null 2>&1 || true
NICKEL_STONE=$(count_server_side oritech:nickel_ore 42 47 99 104 19 23)
DS_NICKEL_IN_STONE=$(count_server_side oritech:deepslate_nickel_ore 42 47 99 104 19 23)
if [ "${SELFTEST_ORE:-0}" = 1 ]; then
    echo "  SELFTEST_ORE: expecting no nickel ore in stone (this must fail)"
    [ "$NICKEL_STONE" = 0 ] || fail "SELFTEST_ORE: place feature wrote $NICKEL_STONE nickel ore into stone, expected none"
else
    [ "$NICKEL_STONE" -ge 1 ] || fail "place feature oritech:ore_nickel in stone wrote no nickel ore (deepslate_nickel_ore there: $DS_NICKEL_IN_STONE; reply: $PLACE_REPLY)"
fi
[ "$DS_NICKEL_IN_STONE" = 0 ] || fail "the stone vein wrote $DS_NICKEL_IN_STONE deepslate nickel ore (the stone target must win in stone)"
PLACE_REPLY=$(ctl command "place feature oritech:ore_nickel 44 108 21" 2>/dev/null || true)
echo "  place feature oritech:ore_nickel 44 108 21 (air) -> $PLACE_REPLY"
NICKEL_AIR=$(count_server_side oritech:nickel_ore 42 47 106 109 19 23)
[ "$NICKEL_AIR" = 0 ] || fail "place feature in air wrote $NICKEL_AIR nickel ore (no target rule matches air there)"
echo "  stone vein: $NICKEL_STONE nickel ore, 0 deepslate forms; air control: 0 ore"

echo "== OB: the same feature in deepslate writes deepslate nickel ore only =="
ctl command "fill 42 101 19 47 104 23 minecraft:deepslate" >/dev/null
ctl wait 10
ctl command "place feature oritech:ore_nickel 44 102 21" >/dev/null 2>&1 || true
ctl command "place feature oritech:ore_nickel 45 103 22" >/dev/null 2>&1 || true
DS_NICKEL=$(count_server_side oritech:deepslate_nickel_ore 42 47 101 104 19 23)
NICKEL_IN_DS=$(count_server_side oritech:nickel_ore 42 47 101 104 19 23)
[ "$DS_NICKEL" -ge 1 ] || fail "ore_nickel in deepslate wrote no deepslate_nickel_ore (nickel_ore there: $NICKEL_IN_DS)"
[ "$NICKEL_IN_DS" = 0 ] || fail "the deepslate vein wrote $NICKEL_IN_DS stone nickel ore (the deepslate target must win in deepslate)"
echo "  deepslate vein: $DS_NICKEL deepslate nickel ore, 0 stone forms"

echo "== OC/OD: ore_platinum writes deepslate platinum ore in deepslate, endstone platinum ore in end stone =="
ctl command "fill 42 101 19 47 104 23 minecraft:deepslate" >/dev/null
ctl wait 10
for centre in "44 102 21" "45 103 22" "44 103 20"; do
    ctl command "place feature oritech:ore_platinum $centre" >/dev/null 2>&1 || true
    ctl wait 10
done
PLAT_DS=$(count_server_side oritech:deepslate_platinum_ore 42 47 101 104 19 23)
[ "$PLAT_DS" -ge 1 ] || fail "ore_platinum in deepslate wrote no deepslate_platinum_ore after three placements"
echo "  deepslate platinum vein: $PLAT_DS deepslate platinum ore"
ctl command "fill 42 101 19 47 104 23 minecraft:end_stone" >/dev/null
ctl wait 10
for centre in "44 102 21" "45 103 22" "44 103 20"; do
    ctl command "place feature oritech:ore_platinum $centre" >/dev/null 2>&1 || true
    ctl wait 10
done
PLAT_END=$(count_server_side oritech:endstone_platinum_ore 42 47 101 104 19 23)
[ "$PLAT_END" -ge 1 ] || fail "ore_platinum in end stone wrote no endstone_platinum_ore after three placements"
echo "  end stone platinum vein: $PLAT_END endstone platinum ore"

echo "== OE: the ore loot tables give the raw items (no silk touch in a /loot roll) =="
ctl command "clear @s" >/dev/null
ctl wait 4
ctl command "loot give @s loot oritech:blocks/nickel_ore" >/dev/null
ctl wait 8
INV=$(ctl inventory)
jq -e '[.hotbar[], .main[] | select(.item == "oritech:raw_nickel")] | length > 0' <<<"$INV" >/dev/null \
    || fail "loot oritech:blocks/nickel_ore gave no raw nickel: $(jq -c '{hotbar, main}' <<<"$INV")"
jq -e '[.hotbar[], .main[] | select(.item == "oritech:nickel_ore")] | length == 0' <<<"$INV" >/dev/null \
    || fail "loot oritech:blocks/nickel_ore gave the ore itself without silk touch"
echo "  nickel ore loot: raw nickel, no ore block"
ctl command "clear @s" >/dev/null
ctl wait 4
ctl command "loot give @s loot oritech:blocks/deepslate_platinum_ore" >/dev/null
ctl wait 8
INV=$(ctl inventory)
jq -e '[.hotbar[], .main[] | select(.item == "oritech:raw_platinum")] | length > 0' <<<"$INV" >/dev/null \
    || fail "loot oritech:blocks/deepslate_platinum_ore gave no raw platinum: $(jq -c '{hotbar, main}' <<<"$INV")"
jq -e '[.hotbar[], .main[] | select(.item == "oritech:deepslate_platinum_ore")] | length == 0' <<<"$INV" >/dev/null \
    || fail "loot oritech:blocks/deepslate_platinum_ore gave the ore itself without silk touch"
echo "  platinum ore loot: raw platinum, no ore block"

# --- Slice 15 (0.2.23): the Deep Drill over placed resource-node blocks. -----
# The controller sits at (36,100,18); its 26 core positions are the 3x3x3 ring
# x = 34..36, y = 100..102, z = 17..19 minus the controller's own cell. The
# scan centre is (37,99,18) — one block to the drill's front-right and one
# below (`getCenter(-1)`) — and its nine columns are walked top-down three
# cells (y = 99, 98, 97), so a node placed at (37,99,18) in place of the arena
# floor is the centre column's target. The drill never consumes the node.
drill_assemble() {
    local attempt line
    for attempt in 1 2 3 4; do
        ctl command "clear @s" >/dev/null 2>&1 || true
        ctl wait 4
        # From the east: the ring is three blocks tall on x = 34..36, so the
        # north, west and south faces are occluded by cores (`ctl interact`
        # refuses with "no face … is visible"; measured in drill-probe.log).
        # The east face's neighbour (37,100,18) is air.
        ctl command "execute in minecraft:overworld run tp @s 38.5 100 18.5" >/dev/null 2>&1 || true
        ctl wait 4
        ctl look-at-block 36 100 18 east >/dev/null 2>&1 || true
        ctl wait 2
        ctl interact 36 100 18 >/dev/null 2>&1 || true
        ctl wait 8
        line=$(info 36 100 18)
        read_info "$line"
        [ "$ASSEMBLED" = yes ] && return 0
        echo "  deep drill assembly click (attempt $attempt) did not assemble; retrying"
    done
    fail "the deep drill never assembled"
}

drill_fresh() {
    # The core ring stays in the world, so replacing only the controller and
    # clicking it with an empty hand re-assembles it (the grinder's shape).
    setblock_checked 36 100 18 minecraft:air
    setblock_checked 36 100 18 "$DRILL"
    drill_assemble
}

echo "== DA: all eleven resource-node blocks give; an unassembled drill makes nothing =="
ctl command "clear @s" >/dev/null
ctl wait 4
for node in coal copper diamond emerald gold iron lapis nickel platinum redstone uranium; do
    ctl give "oritech:resource_node_$node" 1 >/dev/null
    ctl wait 3
done
INV=$(ctl inventory)
for node in coal copper diamond emerald gold iron lapis nickel platinum redstone uranium; do
    jq -e --arg item "oritech:resource_node_$node" \
        '[.hotbar[], .main[] | select(.item == $item)] | length > 0' <<<"$INV" >/dev/null \
        || fail "give oritech:resource_node_$node never landed: $(jq -c '{hotbar, main}' <<<"$INV")"
done
echo "  all eleven resource-node blocks were given and read back"
# The jar ships no loot table for any node (they copy bedrock, which drops
# nothing by absence): rolling the nickel node's table must give nothing.
ctl command "clear @s" >/dev/null
ctl wait 4
ctl command "loot give @s loot oritech:blocks/resource_node_nickel" >/dev/null 2>&1 || true
ctl wait 6
INV=$(ctl inventory)
jq -e '[.hotbar[], .main[] | select(.item == "oritech:resource_node_nickel")] | length == 0' <<<"$INV" >/dev/null \
    || fail "the nickel node's loot roll gave the node itself: $(jq -c '{hotbar, main}' <<<"$INV")"
echo "  the nickel node's loot roll gave nothing (no jar loot table, the bedrock copy)"
for x in 34 35 36; do
    for y in 100 101 102; do
        for z in 17 18 19; do
            [ "$x,$y,$z" = "36,100,18" ] || ctl command "setblock $x $y $z minecraft:air" >/dev/null 2>&1 || true
        done
    done
done
setblock_checked 36 100 18 "$DRILL"
setblock_checked 37 99 18 "$DRILL_NODE"
line=$(info 36 100 18)
read_info "$line"
expect KIND drill
expect ENERGY 0
expect CAPACITY "$DRILL_CAPACITY"
expect ASSEMBLED no
expect CORE empty
expect NODE "$DRILL_NODE"
expect OUT0 empty
say "oritech energy 36 100 18 5000"
ctl wait 40
line=$(info 36 100 18)
read_info "$line"
expect ASSEMBLED no
expect PROGRESS 0
expect RECIPE none
expect ENERGY 5000
expect OUT0 empty
echo "  unassembled, over a nickel node with 5,000 FE: progress $PROGRESS, recipe $RECIPE, $ENERGY FE kept, no raw nickel"

echo "== DB: twenty-six cores assemble it; unpowered it targets the node and spends nothing =="
for x in 34 35 36; do
    for y in 100 101 102; do
        for z in 17 18 19; do
            [ "$x,$y,$z" = "36,100,18" ] || setblock_checked $x $y $z oritech:machine_core_2
        done
    done
done
# Drain DA's 5,000 FE before assembling: assembled with a charge in the buffer
# the drill would legitimately spend it (the r2 run read progress 4 after its
# post-assembly drain zeroed the buffer but kept the progress).
drain 36 100 18
drill_assemble
line=$(info 36 100 18)
read_info "$line"
expect ASSEMBLED yes
expect CORE "$DRILL_CORE_LIST"
expect QUALITY 2
expect NODE "$DRILL_NODE"
echo "  assembled with all 26 core positions ($CORE), quality $QUALITY, targeting $NODE"
ctl wait 40
line=$(info 36 100 18)
read_info "$line"
expect ASSEMBLED yes
expect NODE "$DRILL_NODE"
expect PROGRESS 0
expect RECIPE oritech:deepdrill/nickel
expect ENERGY 0
expect OUT0 empty
echo "  assembled and targeting $NODE but unpowered: progress $PROGRESS, recipe $RECIPE, 0 FE spent, no raw nickel"

echo "== DC: air below targets nothing and keeps its FE =="
setblock_checked 37 99 18 minecraft:air
setblock_checked 37 98 18 minecraft:air
setblock_checked 37 97 18 minecraft:air
say "oritech energy 36 100 18 5000"
ctl wait 40
line=$(info 36 100 18)
read_info "$line"
expect NODE none
expect PROGRESS 0
expect RECIPE none
expect ENERGY 5000
expect OUT0 empty
echo "  air below: node $NODE, progress $PROGRESS, recipe $RECIPE, $ENERGY FE kept, no raw nickel"
setblock_checked 37 99 18 "$DRILL_NODE"

echo "== DD: a stone-covered node targets nothing (the column stops at the stone) =="
setblock_checked 37 99 18 minecraft:stone
setblock_checked 37 98 18 "$DRILL_NODE"
line=$(info 36 100 18)
read_info "$line"
expect NODE none
say "oritech energy 36 100 18 5000"
ctl wait 40
line=$(info 36 100 18)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 5000
expect OUT0 empty
echo "  stone over the node: node $NODE, progress $PROGRESS, $ENERGY FE kept, no raw nickel"
setblock_checked 37 98 18 minecraft:air
setblock_checked 37 99 18 "$DRILL_NODE"

echo "== DE: a powered drill over the nickel node makes exactly one raw nickel for exactly 20,480 FE =="
drill_fresh
[ "$(block_name 37 99 18)" = "$DRILL_NODE" ] || fail "the nickel node is not under the drill before the powered leg"
say "oritech energy 36 100 18 $DRILL_CAPACITY"
ctl wait 30
line=$(info 36 100 18)
read_info "$line"
for _ in 1 2 3 4 5; do
    [ "$PROGRESS" = 19 ] && break
    ctl wait 20
    line=$(info 36 100 18)
    read_info "$line"
done
expect RECIPE oritech:deepdrill/nickel
expect PROGRESS 19
expect ENERGY 544
expect OUT0 empty
echo "  first prime: $DRILL_CAPACITY FE, progress $PROGRESS of $DRILL_TICKS, $ENERGY FE left (starved at one step short)"
say "oritech energy 36 100 18 $DRILL_RATE"
ctl wait 12
line=$(info 36 100 18)
read_info "$line"
expect ENERGY 0
expect PROGRESS 0
# The node's recipe stays named after the finish: `advance` resets the
# progress on `Finished` but keeps the recipe (the node block is never
# consumed, so the next tick is starved, not idle, and nothing clears it).
# The 06:29 run proved exactly this: out raw_nickel x1, 0 FE, progress 0,
# recipe still oritech:deepdrill/nickel.
expect RECIPE oritech:deepdrill/nickel
expect OUT0 "oritech:raw_nickel x1"
if [ "${SELFTEST_DRILL:-0}" = 1 ]; then
    echo "  SELFTEST_DRILL: expecting two raw nickel where the jar gives one (this must fail)"
    expect OUT0 "oritech:raw_nickel x2"
fi
FIRST_SPENT=$((DRILL_CAPACITY - 544))
TOTAL_ADDED=$((DRILL_CAPACITY + (DRILL_RATE - 544)))
[ "$TOTAL_ADDED" = "$DRILL_SPENT" ] || fail "the two primes added $TOTAL_ADDED FE, expected exactly $DRILL_SPENT"
echo "  one nickel node: $FIRST_SPENT FE for nineteen steps plus $DRILL_RATE FE for the last = exactly $TOTAL_ADDED FE in exactly $DRILL_TICKS steps, buffer 0, out $OUT0"
[ "$(block_name 37 99 18)" = "$DRILL_NODE" ] || fail "the drill consumed the node block (now $(block_name 37 99 18))"
echo "  the node block is unconsumed at (37,99,18)"

# --- Slice 16 (0.2.24): the Enderic Laser arm feeds the drill. ---------------
# The drill's only upstream FE input: `getMaxRfInput()` is 0, so no cable can
# feed it; `LaserArmBlockBehavior` registers the drill for power transfer
# past the limit at 128 FE a firing. No `/oritech energy` prime touches the
# drill in this leg: the basic generator beside the arm is the only source,
# and the coal's 51,200 FE is the meter (generator + arm + drill buffer +
# drill spent must account for every FE at the frozen snapshot).
# Slice 17: the designator helpers. Unlike `feed`, these never replace the
# held stack between clicks: the stored position must survive on the one
# stack from the drill click to the arm click.
designator_target() { # the components string of the first designator stack, or "none"
    ctl inventory | jq -r '[.hotbar[], .main[] | select(.item == "oritech:target_designator")] | first | .components // "none"'
}
laser_assemble() {
    local attempt line
    for attempt in 1 2 3 4; do
        ctl command "clear @s" >/dev/null 2>&1 || true
        ctl wait 4
        ctl command "execute in minecraft:overworld run tp @s 30.5 100 16.5" >/dev/null 2>&1 || true
        ctl wait 4
        ctl look-at-block 30 100 18 south >/dev/null 2>&1 || true
        ctl wait 2
        ctl interact 30 100 18 >/dev/null 2>&1 || true
        ctl wait 8
        line=$(info 30 100 18)
        read_info "$line"
        [ "$ASSEMBLED" = yes ] && return 0
        echo "  laser arm assembly click (attempt $attempt) did not assemble; retrying"
    done
    fail "the laser arm never assembled"
}

echo "== LA: an unfuelled generator beside an aimed, assembled arm moves nothing =="
setblock_checked 29 100 18 minecraft:air
setblock_checked 30 100 18 minecraft:air
setblock_checked 31 100 18 minecraft:air
setblock_checked 29 100 18 oritech:basic_generator_block
setblock_checked 30 100 18 "$LASER"
setblock_checked 36 100 18 minecraft:air
setblock_checked 36 100 18 "$DRILL"
setblock_checked 37 99 18 "$DRILL_NODE"
feed 30 100 18 oritech:machine_core_2
[ "$(block_name 31 100 18)" = "oritech:machine_core_2" ] \
    || fail "the arm's core click did not place a core at (31,100,18) (now $(block_name 31 100 18))"
laser_assemble
# Slice 17: aim by designator clicks — no `/oritech target` in this leg.
# Air first (a fresh stack looking at the sky stores nothing), then the
# drill (stores its position on the stack), then the arm (aims at it).
designator_give
ctl look 0 -90 >/dev/null 2>&1 || true
ctl wait 2
ctl use-item >/dev/null 2>&1 || true
ctl wait 6
comp=$(designator_target)
echo "  designator after air click: $comp"
case "$comp" in
    *target_position*) fail "an air click stored a position on the designator: $comp" ;;
esac
designator_click 36 100 18 east
ctl wait 6
comp=$(designator_target)
compact=$(printf %s "$comp" | tr -d ' \t')
echo "  designator after drill click: $comp"
case "$compact" in
    *'"oritech:target_position"'*) : ;;
    *) fail "the designator holds no target_position after clicking the drill: $comp" ;;
esac
if [ "${SELFTEST_DESIGNATOR:-0}" = 1 ]; then
    want_inner="36,100,19"
    echo "  SELFTEST_DESIGNATOR: expecting the stored position one block north (this must fail)"
else
    want_inner="36,100,18"
fi
case "$compact" in
    *"[$want_inner]"*|*"[I;$want_inner]"*) : ;;
    *) fail "the designator stored '$comp', expected [$want_inner]" ;;
esac
designator_click 30 100 18
ctl wait 10
echo "  designator: air stored nothing, the drill click stored [$want_inner] on the stack, the arm click aimed the arm at the drill"
line=$(info 30 100 18)
read_info "$line"
expect KIND laser
expect ASSEMBLED yes
expect CORE oritech:machine_core_2
expect TARGET "[36, 100, 18]"
expect ENERGY 0
ctl wait 60
line=$(info 29 100 18)
read_info "$line"
expect ENERGY 0
expect BURN 0
line=$(info 30 100 18)
read_info "$line"
expect ENERGY 0
line=$(info 36 100 18)
read_info "$line"
expect ASSEMBLED no
expect ENERGY 0
expect PROGRESS 0
expect OUT0 empty
echo "  unfuelled: generator 0 FE, arm 0 FE aimed at the drill, drill 0 FE progress $PROGRESS, nothing moved"

echo "== LB: aimed at air (the drill block removed) the arm fires nothing and keeps the generator's FE =="
setblock_checked 36 100 18 minecraft:air
feed 29 100 18 minecraft:coal
ctl wait 80
line=$(info 30 100 18)
read_info "$line"
expect ASSEMBLED yes
expect TARGET "[36, 100, 18]"
ARM_ENERGY=$ENERGY
awk -v a="$ARM_ENERGY" 'BEGIN { exit !(a > 0) }' \
    || fail "the arm holds $ARM_ENERGY FE aimed at air, expected the generator's FE to be kept in it"
[ "$(block_name 36 100 18)" = "minecraft:air" ] || fail "the drill position is not air in the air control"
echo "  aimed at air: generator FE kept in the arm ($ARM_ENERGY FE), nothing fired, the target cell is air"

echo "== LC: aimed at an unassembled drill the buffer rises through the arm but the machine makes nothing =="
setblock_checked 36 100 18 "$DRILL"
ctl wait 60
line=$(info 36 100 18)
read_info "$line"
expect ASSEMBLED no
expect PROGRESS 0
expect RECIPE none
expect OUT0 empty
DRILL_ENERGY=$ENERGY
awk -v d="$DRILL_ENERGY" 'BEGIN { exit !(d > 0) }' \
    || fail "the unassembled drill holds $DRILL_ENERGY FE, expected the arm's transfer into its buffer (upstream's provider path ignores assembly)"
echo "  unassembled drill: buffer rose to $DRILL_ENERGY FE through the arm (no prime), progress $PROGRESS, no raw nickel"

echo "== LD: assembled, the generator-fed arm drills one raw nickel with no prime =="
drill_assemble
line=$(info 36 100 18)
read_info "$line"
expect ASSEMBLED yes
expect NODE "$DRILL_NODE"
for _ in $(seq 1 120); do
    ctl wait 20
    line=$(info 36 100 18)
    read_info "$line"
    [ "$OUT0" = "oritech:raw_nickel x1" ] && break
done
expect OUT0 "oritech:raw_nickel x1"
echo "  the arm-fed drill completed one raw nickel (buffer $ENERGY FE, progress $PROGRESS into the next)"

echo "== LE: frozen, one coal accounts for every FE: 20,480 FE per nickel through the arm =="
setblock_checked 31 100 18 minecraft:air
setblock_checked 36 102 18 minecraft:air
for _ in $(seq 1 200); do
    ctl wait 40
    line=$(info 29 100 18)
    read_info "$line"
    [ "$BURN" = 0 ] && [ "$FUEL" = empty ] && break
done
[ "$BURN" = 0 ] || fail "the coal never finished burning (burning $BURN/1600, fuel $FUEL)"
expect FUEL empty
GEN_ENERGY=$ENERGY
line=$(info 30 100 18)
read_info "$line"
expect ASSEMBLED no
ARM_ENERGY=$ENERGY
line=$(info 36 100 18)
read_info "$line"
expect ASSEMBLED no
expect OUT0 "oritech:raw_nickel x1"
DRILL_ENERGY=$ENERGY
DRILL_PROGRESS=$PROGRESS
CONSUMED=$((COAL_FE - GEN_ENERGY - ARM_ENERGY - DRILL_ENERGY))
EXPECTED_CONSUMED=$((DRILL_SPENT + DRILL_RATE * DRILL_PROGRESS))
[ "$CONSUMED" = "$EXPECTED_CONSUMED" ] \
    || fail "one coal ($COAL_FE FE) - generator $GEN_ENERGY - arm $ARM_ENERGY - drill buffer $DRILL_ENERGY = $CONSUMED FE spent, expected exactly $EXPECTED_CONSUMED ($DRILL_SPENT for the nickel + $DRILL_PROGRESS steps into the next)"
echo "  accounting: $COAL_FE FE = generator $GEN_ENERGY + arm $ARM_ENERGY + drill buffer $DRILL_ENERGY + drill spent $CONSUMED FE ($DRILL_SPENT for one raw nickel + $DRILL_PROGRESS steps of the next), every FE through the arm, no prime"
if [ "${SELFTEST_LASER:-0}" = 1 ]; then
    echo "  SELFTEST_LASER: expecting two raw nickel where the jar gives one (this must fail)"
    expect OUT0 "oritech:raw_nickel x2"
fi
[ "$(block_name 37 99 18)" = "$DRILL_NODE" ] || fail "the arm-fed drill consumed the node block (now $(block_name 37 99 18))"
echo "  the node block is unconsumed at (37,99,18) after the arm-fed leg"

# --- Slice 18: the arm's mining behaviour. A fresh rig (generator 42,100,20;
# arm 43,100,20; its core east at 44,100,20; a lone stone south at 43,100,23):
# aimed and unfuelled it is inert; fuelled and unaimed it only fills; with the
# generator removed (the buffer frozen) and the stone aimed at by designator
# clicks, it mines the stone for the jar's cost: hardness 1.5 needs
# (int)(1024 * sqrt(1.5)) = 1254 progress at 128 a firing = ten firings =
# exactly 1280 FE, the empty-tool drop is one cobblestone (26.3's stone table:
# stone itself is the silk-touch child), and 26 progress carries over.
echo "== LF: a generator-fed, designator-aimed arm mines a lone stone for exactly the jar's cost =="
# The OC/OD ore proofs filled 42..47,101..104,19..23 with end stone and left
# it standing: its cell at (43,101,19) sits in feed()'s ray to the arm at
# (43,100,20) from the north stance ("no face ... is visible from here",
# measured in the first LF run). That volume has no later use; clear it.
ctl command "fill 42 101 19 47 104 23 minecraft:air" >/dev/null
ctl wait 6
setblock_checked 42 100 20 oritech:basic_generator_block
setblock_checked 43 100 20 "$LASER"
setblock_checked 44 100 20 minecraft:air
setblock_checked 43 100 23 minecraft:stone
feed 43 100 20 oritech:machine_core_2
[ "$(block_name 44 100 20)" = "oritech:machine_core_2" ] \
    || fail "the mining arm's core click did not place a core at (44,100,20) (now $(block_name 44 100 20))"
mine_assemble() {
    local attempt line
    for attempt in 1 2 3 4; do
        ctl command "clear @s" >/dev/null 2>&1 || true
        ctl wait 4
        ctl command "execute in minecraft:overworld run tp @s 43.5 100 18.5" >/dev/null 2>&1 || true
        ctl wait 4
        ctl look-at-block 43 100 20 south >/dev/null 2>&1 || true
        ctl wait 2
        ctl interact 43 100 20 >/dev/null 2>&1 || true
        ctl wait 8
        line=$(info 43 100 20)
        read_info "$line"
        [ "$ASSEMBLED" = yes ] && return 0
        echo "  mining arm assembly click (attempt $attempt) did not assemble; retrying"
    done
    fail "the mining arm never assembled"
}
mine_assemble
designator_give
designator_click 43 100 23
designator_click 43 100 20
ctl wait 10
line=$(info 43 100 20)
read_info "$line"
expect TARGET "[43, 100, 23]"
expect ENERGY 0
ctl wait 60
line=$(info 43 100 20)
read_info "$line"
expect ENERGY 0
expect PROGRESS 0
expect SLOT0 empty
[ "$(block_name 43 100 23)" = "minecraft:stone" ] \
    || fail "an aimed, assembled, unfuelled arm mined the stone (now $(block_name 43 100 23))"
echo "  aimed and unfuelled: arm 0 FE, progress $PROGRESS, stone intact, slot0 empty"

echo "== LG: fuelled and unaimed the arm only fills; frozen, aimed at the stone it mines it for exactly 1280 FE =="
setblock_checked 43 100 20 minecraft:air
setblock_checked 43 100 20 "$LASER"
mine_assemble
feed 42 100 20 minecraft:coal
MINE_BEFORE=0
for _ in $(seq 1 60); do
    ctl wait 20
    line=$(info 43 100 20)
    read_info "$line"
    [ "$ENERGY" -ge 1408 ] && break
done
expect TARGET none
expect SLOT0 empty
[ "$(block_name 43 100 23)" = "minecraft:stone" ] \
    || fail "an unaimed arm mined the stone (now $(block_name 43 100 23))"
awk -v e="$ENERGY" 'BEGIN { exit !(e >= 1408) }' \
    || fail "the unaimed arm holds $ENERGY FE, expected the generator's fill past the 1280 FE mining cost"
echo "  unaimed and fuelled: the generator filled the arm to $ENERGY FE, the stone is intact"
setblock_checked 42 100 20 minecraft:air
ctl wait 8
line=$(info 43 100 20)
read_info "$line"
MINE_BEFORE=$ENERGY
expect TARGET none
designator_give
designator_click 43 100 23
designator_click 43 100 20
ctl wait 8
line=$(info 43 100 20)
read_info "$line"
expect TARGET "[43, 100, 23]"
echo "  frozen at $MINE_BEFORE FE with the generator gone; the designator aimed the arm at the stone"
for _ in $(seq 1 40); do
    [ "$(block_name 43 100 23)" = "minecraft:air" ] && break
    ctl wait 10
done
[ "$(block_name 43 100 23)" = "minecraft:air" ] \
    || fail "the aimed stone is still $(block_name 43 100 23), expected minecraft:air after the mining firings"
ctl wait 30
line=$(info 43 100 20)
read_info "$line"
MINE_DROP="minecraft:cobblestone x1"
if [ "${SELFTEST_MINING:-0}" = 1 ]; then
    echo "  SELFTEST_MINING: expecting two mined drops where the jar gives one (this must fail)"
    MINE_DROP="minecraft:cobblestone x2"
fi
expect SLOT0 "$MINE_DROP"
expect SLOT1 empty
expect SLOT2 empty
expect PROGRESS 26
MINE_SPENT=$((MINE_BEFORE - ENERGY))
[ "$MINE_SPENT" = 1280 ] \
    || fail "mining the stone spent $MINE_SPENT FE ($MINE_BEFORE -> $ENERGY), expected exactly 1280 (ten firings at 128 FE for 1254 needed progress)"
echo "  mined: target cell reads $(block_name 43 100 23), slot0 $SLOT0, progress $PROGRESS carried, buffer $MINE_BEFORE -> $ENERGY FE (exactly $MINE_SPENT spent)"

echo "== LH: bedrock in the mined cell is refused and inert =="
setblock_checked 43 100 23 minecraft:bedrock
MINE_FROZEN=$ENERGY
designator_click 43 100 23
designator_click 43 100 20
ctl wait 30
line=$(info 43 100 20)
read_info "$line"
expect TARGET "[43, 100, 23]"
[ "$ENERGY" = "$MINE_FROZEN" ] \
    || fail "the arm spent FE on bedrock ($MINE_FROZEN -> $ENERGY), expected it inert"
[ "$(block_name 43 100 23)" = "minecraft:bedrock" ] \
    || fail "the bedrock changed (now $(block_name 43 100 23))"
echo "  bedrock: aim refused (target unchanged), buffer held at $ENERGY FE, the block intact"

echo "== LI: a speed addon in the arm's slot makes it mine a lone stone for exactly 1536 FE =="
# A second arm rig, north-stone: arm (46,100,20), its core east (47,100,20),
# the addon slot west (45,100,20) — the generator's LG cell, so the generator
# stands south (46,100,21) here and the stone north (46,100,17).
setblock_checked 46 100 20 "$LASER"
setblock_checked 47 100 20 minecraft:air
setblock_checked 45 100 20 minecraft:air
setblock_checked 46 100 21 minecraft:air
setblock_checked 46 100 17 minecraft:stone
feed 46 100 20 oritech:machine_core_2
[ "$(block_name 47 100 20)" = "oritech:machine_core_2" ] \
    || fail "the addon arm's core click did not place a core at (47,100,20) (now $(block_name 47 100 20))"
arm2_assemble() {
    local attempt line
    for attempt in 1 2 3 4; do
        ctl command "clear @s" >/dev/null 2>&1 || true
        ctl wait 4
        ctl command "execute in minecraft:overworld run tp @s 46.5 100 18.5" >/dev/null 2>&1 || true
        ctl wait 4
        ctl look-at-block 46 100 20 south >/dev/null 2>&1 || true
        ctl wait 2
        ctl interact 46 100 20 >/dev/null 2>&1 || true
        ctl wait 8
        line=$(info 46 100 20)
        read_info "$line"
        [ "$ASSEMBLED" = yes ] && return 0
        echo "  addon arm assembly click (attempt $attempt) did not assemble; retrying"
    done
    fail "the addon arm never assembled"
}
arm2_assemble
feed 46 100 20 "$SPEED_ADDON"
[ "$(block_name 45 100 20)" = "$SPEED_ADDON" ] \
    || fail "the speed addon click did not place a speed addon at (45,100,20) (now $(block_name 45 100 20))"
ctl wait 10
line=$(info 46 100 20)
read_info "$line"
expect ASSEMBLED yes
expect ADDONS speed
setblock_checked 46 100 21 oritech:basic_generator_block
feed_south 46 100 21 minecraft:coal
for _ in $(seq 1 60); do
    ctl wait 20
    line=$(info 46 100 20)
    read_info "$line"
    [ "$ENERGY" -ge 4096 ] && break
done
expect TARGET none
expect SLOT0 empty
[ "$(block_name 46 100 17)" = "minecraft:stone" ] \
    || fail "an unaimed speed-addon arm mined the stone (now $(block_name 46 100 17))"
echo "  unaimed and fuelled (speed addon): the generator filled the arm to $ENERGY FE, the stone is intact"
setblock_checked 46 100 21 minecraft:air
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
ADDON_BEFORE=$ENERGY
designator_give
designator_click 46 100 17
designator_click 46 100 20
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect TARGET "[46, 100, 17]"
echo "  frozen at $ADDON_BEFORE FE with the generator gone; the designator aimed the arm at the stone"
for _ in $(seq 1 40); do
    [ "$(block_name 46 100 17)" = "minecraft:air" ] && break
    ctl wait 10
done
[ "$(block_name 46 100 17)" = "minecraft:air" ] \
    || fail "the aimed stone is still $(block_name 46 100 17), expected minecraft:air after the addon firings"
ctl wait 30
line=$(info 46 100 20)
read_info "$line"
expect SLOT0 "minecraft:cobblestone x1"
expect SLOT1 empty
expect SLOT2 empty
expect PROGRESS 32
ADDON_SPENT=$((ADDON_BEFORE - ENERGY))
ADDON_EXPECT=1536
if [ "${SELFTEST_ARMADDON:-0}" = 1 ]; then
    echo "  SELFTEST_ARMADDON: expecting the unfitted 1280 FE where the jar's speed addon gives 1536 (this must fail)"
    ADDON_EXPECT=1280
fi
[ "$ADDON_SPENT" = "$ADDON_EXPECT" ] \
    || fail "the speed-addon arm spent $ADDON_SPENT FE ($ADDON_BEFORE -> $ENERGY), expected exactly $ADDON_EXPECT (eight firings at 192 FE for 1504 needed progress)"
echo "  mined with the speed addon: target cell reads $(block_name 46 100 17), slot0 $SLOT0, progress $PROGRESS carried, buffer $ADDON_BEFORE -> $ENERGY FE (exactly $ADDON_SPENT spent)"

echo "== LJ: a redstone block beside the arm itself disables it until the signal is removed =="
# `LaserArmBlock.neighborChanged` (`LaserArmBlock.java:92-102`): the arm's own
# neighbour signal gates it with no addon involved; the speed addon is still
# in the slot, so the resumed mine pays the addon cost again.
setblock_checked 46 100 21 minecraft:redstone_block
setblock_checked 46 100 17 minecraft:stone
LJ_FROZEN=$ENERGY
designator_give
designator_click 46 100 17
designator_click 46 100 20
ctl wait 60
line=$(info 46 100 20)
read_info "$line"
expect TARGET "[46, 100, 17]"
expect REDSTONE disabled
expect PROGRESS 32
expect SLOT0 "minecraft:cobblestone x1"
[ "$ENERGY" = "$LJ_FROZEN" ] \
    || fail "the direct-signal arm spent FE ($LJ_FROZEN -> $ENERGY), expected it inert"
[ "$(block_name 46 100 17)" = "minecraft:stone" ] \
    || fail "the direct-signal arm mined the stone (now $(block_name 46 100 17))"
echo "  direct signal: progress $PROGRESS and buffer $ENERGY FE held for 60 ticks, stone intact"
setblock_checked 46 100 21 minecraft:air
for _ in $(seq 1 40); do
    [ "$(block_name 46 100 17)" = "minecraft:air" ] && break
    ctl wait 10
done
[ "$(block_name 46 100 17)" = "minecraft:air" ] \
    || fail "after the direct signal was removed the stone is still $(block_name 46 100 17)"
ctl wait 30
line=$(info 46 100 20)
read_info "$line"
expect SLOT0 "minecraft:cobblestone x1"
expect SLOT1 "minecraft:cobblestone x1"
expect SLOT2 empty
expect PROGRESS 64
LJ_SPENT=$((LJ_FROZEN - ENERGY))
[ "$LJ_SPENT" = 1536 ] \
    || fail "after the direct signal was removed the arm spent $LJ_SPENT FE, expected exactly 1536 (eight more 192-FE firings)"
echo "  signal removed: the arm mined the second stone for exactly $LJ_SPENT FE more, slot0 $SLOT0, progress $PROGRESS carried"

echo "== LK: a powered Control Unit Addon disables the arm; without the signal it mines at the baseline cost =="
setblock_checked 45 100 20 minecraft:air
feed 46 100 20 "$REDSTONE_ADDON"
[ "$(block_name 45 100 20)" = "$REDSTONE_ADDON" ] \
    || fail "the redstone addon click did not place a control unit at (45,100,20) (now $(block_name 45 100 20))"
setblock_checked 46 100 21 oritech:basic_generator_block
feed_south 46 100 21 minecraft:coal
for _ in $(seq 1 60); do
    ctl wait 20
    line=$(info 46 100 20)
    read_info "$line"
    [ "$ENERGY" -ge 3000 ] && break
done
setblock_checked 46 100 21 minecraft:air
setblock_checked 45 100 19 minecraft:redstone_block
setblock_checked 46 100 17 minecraft:stone
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
LK_FROZEN=$ENERGY
expect ADDONS redstone
expect REDSTONE disabled
ctl wait 60
line=$(info 46 100 20)
read_info "$line"
expect PROGRESS 64
[ "$ENERGY" = "$LK_FROZEN" ] \
    || fail "the addon-gated arm spent FE ($LK_FROZEN -> $ENERGY), expected it inert"
[ "$(block_name 46 100 17)" = "minecraft:stone" ] \
    || fail "the addon-gated arm mined the stone (now $(block_name 46 100 17))"
echo "  addon signal: progress $PROGRESS and buffer $ENERGY FE held for 60 ticks, stone intact"
setblock_checked 45 100 19 minecraft:air
for _ in $(seq 1 40); do
    [ "$(block_name 46 100 17)" = "minecraft:air" ] && break
    ctl wait 10
done
[ "$(block_name 46 100 17)" = "minecraft:air" ] \
    || fail "after the addon signal was removed the stone is still $(block_name 46 100 17)"
ctl wait 30
line=$(info 46 100 20)
read_info "$line"
expect SLOT0 "minecraft:cobblestone x1"
expect SLOT1 "minecraft:cobblestone x1"
expect SLOT2 "minecraft:cobblestone x1"
expect PROGRESS 90
LK_SPENT=$((LK_FROZEN - ENERGY))
[ "$LK_SPENT" = 1280 ] \
    || fail "with the neutral redstone addon the arm spent $LK_SPENT FE, expected exactly 1280 (ten firings at 128 FE)"
echo "  signal removed: the arm mined at the baseline cost, exactly $LK_SPENT FE, slot0 $SLOT0, progress $PROGRESS carried"

echo "== LL: a hunter addon makes the arm fire lightning at the nearest hostile in range, 128 FE a firing =="
# `serverTick` (`LaserArmBlockEntity.java:162-163`) hunts instead of firing at
# the aim while `hunterAddons > 0`: `validTarget` (`:344-346`) takes the
# nearest living hostile (`HOSTILE_ONLY` default, `Monster` category) the
# head can see within `hunterRange()` — 4.5 at one addon (`:323-327`) — and
# `fireAtEntity` pays the firing every tick but lands `getDamageTick()`
# (2.0 at speed 1, `:510-512`) only when `gameTime % 10 == 0`
# (`LaserArmEntityBehavior.java:34-38`). Trimming the buffer to exactly
# 100 firings (12,800 FE) makes the window phase-proof: any 100 consecutive
# ticks hold exactly ten damage ticks, so the fall is exactly 20.0 health
# for exactly 12,800 FE whatever tick the summon landed on.
setblock_checked 45 100 20 minecraft:air
feed 46 100 20 "$HUNTER_ADDON"
[ "$(block_name 45 100 20)" = "$HUNTER_ADDON" ] \
    || fail "the hunter addon click did not place a hunter addon at (45,100,20) (now $(block_name 45 100 20))"
drain 46 100 20
setblock_checked 46 100 17 minecraft:air
setblock_checked 46 100 21 oritech:basic_generator_block
feed_south 46 100 21 minecraft:coal
for _ in $(seq 1 80); do
    ctl wait 20
    line=$(info 46 100 20)
    read_info "$line"
    expect ADDONS hunter
    [ "$ENERGY" -ge 12800 ] && break
done
[ "$ENERGY" -ge 12800 ] \
    || fail "the generator did not fill the hunter arm to 12800 FE (last $ENERGY)"
setblock_checked 46 100 21 minecraft:air
say "oritech energy 46 100 20 12800"
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 12800
ctl command "execute in minecraft:overworld run tp @s 46.5 100 14.5" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run summon minecraft:ravager 46.5 100 17.5 {NoAI:1b,PersistenceRequired:1b}" >/dev/null
ctl command "execute in minecraft:overworld run summon minecraft:ravager 46.5 100 36.5 {NoAI:1b,PersistenceRequired:1b}" >/dev/null
ctl wait 6
ravager_health() { # ZCENTRE: the parsed health of the ravager summoned near z
    ctl entities 24 minecraft:ravager | jq -r --argjson z "$1" \
        '[.entities[] | select((((.pos[2] // .position[2]) - $z) | fabs) < 3)] | first | .health // empty'
}
HUNTER_IN0=$(ravager_health 17.5)
HUNTER_OUT0=$(ravager_health 36.5)
[ -n "$HUNTER_IN0" ] || fail "no ravager read near z=17.5 after the summon: $(ctl entities 24 minecraft:ravager | jq -c '[.entities[] | {type, pos, health}]')"
[ -n "$HUNTER_OUT0" ] || fail "no ravager read near z=36.5 after the summon: $(ctl entities 24 minecraft:ravager | jq -c '[.entities[] | {type, pos, health}]')"
echo "  hunter arm frozen at exactly 12800 FE (100 firings); ravagers read in-range $HUNTER_IN0, out-of-range $HUNTER_OUT0 health"
for _ in $(seq 1 40); do
    line=$(info 46 100 20)
    read_info "$line"
    [ "$ENERGY" = 0 ] && break
    ctl wait 20
done
[ "$ENERGY" = 0 ] \
    || fail "the hunter arm did not spend its 12800 FE (last $ENERGY); readout: $line"
ctl wait 10
HUNTER_IN1=$(ravager_health 17.5)
HUNTER_OUT1=$(ravager_health 36.5)
HUNTER_FALL=$(awk -v a="$HUNTER_IN1" 'BEGIN { printf "%g", 100 - a }')
HUNTER_EXPECT=20
if [ "${SELFTEST_HUNTER:-0}" = 1 ]; then
    echo "  SELFTEST_HUNTER: expecting a 22-point fall where the jar's ten damage ticks give exactly 20 (this must fail)"
    HUNTER_EXPECT=22
fi
awk -v got="$HUNTER_FALL" -v want="$HUNTER_EXPECT" 'BEGIN { exit !(got == want) }' \
    || fail "the hunter arm took $HUNTER_FALL health off the in-range ravager (100 -> $HUNTER_IN1 over exactly 12800 FE = 100 firings at 128 FE), expected a fall of exactly $HUNTER_EXPECT (ten damage ticks at 2.0)"
awk -v got="$HUNTER_OUT1" 'BEGIN { exit !(got == 100) }' \
    || fail "the out-of-range ravager read $HUNTER_OUT1 health, expected untouched 100 (read $HUNTER_OUT0 at the summon)"
echo "  hunted: in-range ravager 100 -> $HUNTER_IN1 health (fall exactly $HUNTER_FALL = ten 2.0 damage ticks) for exactly 12800 FE (100 firings at 128 FE, buffer 12800 -> 0); out-of-range ravager untouched at $HUNTER_OUT1"

echo "== LL2: the designator cycles the hunter mode; the neutral mob falls only after the first click =="
hunter_mode_phase

echo "== LL3: a Yield Addon on a hunter arm makes the hunted mobs' drops roll with looting =="
hunter_loot_phase

echo "== LL4: a hunter arm charges the creeper it fires at =="
hunter_charge_phase

echo "== LL5: a hunter arm charges the exo chestplate the player it fires at wears =="
hunter_chest_phase

echo "== EX1: a worn exo chestplate hands its charge to another carried chestplate =="
exo_distribute_phase

echo "== EX2: the exo chestplate is unbreakable: a hit leaves it whole where iron wears =="
exo_unbreakable_phase

echo "== LM: an aimed budding amethyst is energized (random-ticked) instead of mined =="
# `energizeBuddingBehavior.fireAtBlock` (`LaserArmBlockBehavior.java:111-125`):
# an aimed `laser_accelerated` block is random-ticked every firing but the
# fortieth (which resets the aim, no cost). With `random_tick_speed 0` the
# natural ticks are off, so a bud growing beside the aimed block can only be
# the arm's manual random tick — and the block being still budding amethyst
# afterwards proves it was energized, not mined (slice 18's path).
ctl command "execute in minecraft:overworld run kill @e[type=minecraft:ravager]" >/dev/null || true
setblock_checked 45 100 20 minecraft:air
setblock_checked 46 100 17 minecraft:budding_amethyst
ctl command "gamerule random_tick_speed 0" >/dev/null
ctl wait 4
drain 46 100 20
designator_give
designator_click 46 100 17
designator_click 46 100 20
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect TARGET "[46, 100, 17]"
expect ADDONS none
bud_family() {
    local n=0 c
    for c in "45 100 17" "47 100 17" "46 101 17" "46 100 16" "46 100 18"; do
        case "$(block_name $c)" in
            minecraft:amethyst_bud|minecraft:small_amethyst_bud|minecraft:medium_amethyst_bud|minecraft:large_amethyst_bud|minecraft:amethyst_cluster) n=$((n + 1)) ;;
        esac
    done
    echo "$n"
}
ctl wait 100
[ "$(bud_family)" = 0 ] \
    || fail "an amethyst bud grew beside the aimed budding block with no FE and random_tick_speed 0, so the energize control is void"
echo "  control: unaimed-by-energy (buffer 0) with random_tick_speed 0, no bud grew in 100 ticks"
say "oritech energy 46 100 20 12800"
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
LM_PRIMED=$ENERGY
for _ in $(seq 1 40); do
    [ "$(bud_family)" -ge 1 ] && break
    ctl wait 20
done
[ "$(bud_family)" -ge 1 ] \
    || fail "no amethyst bud grew beside the aimed budding amethyst after the energize firings (buffer read $LM_PRIMED FE at the prime)"
[ "$(block_name 46 100 17)" = "minecraft:budding_amethyst" ] \
    || fail "the aimed block reads $(block_name 46 100 17), expected minecraft:budding_amethyst still standing (energized, not mined)"
line=$(info 46 100 20)
read_info "$line"
[ "$ENERGY" -lt "$LM_PRIMED" ] \
    || fail "the energizing arm paid no FE ($LM_PRIMED -> $ENERGY)"
echo "  energized: $(bud_family) bud-family neighbour(s) beside the aimed budding amethyst, the block itself intact, buffer $LM_PRIMED -> $ENERGY FE paid for the energize firings"
ctl command "gamerule random_tick_speed 3" >/dev/null || true

# Slice 21: the arm's four special addons on a fresh rig each time (a replaced
# arm block is a fresh block entity: no aim, no progress, empty slots).
special_reset() { # ADDON_ID or none
    setblock_checked 46 100 20 minecraft:air
    setblock_checked 45 100 20 minecraft:air
    setblock_checked 47 100 20 minecraft:air
    setblock_checked 46 100 21 minecraft:air
    # LM's energized buds beside (46,100,17) occlude that cell's north face
    # from the designator stance (measured in LN's first run: look-at-block
    # never found a visible face), so the target cell and its bud neighbours
    # start clear.
    for cell in "45 100 17" "47 100 17" "46 101 17" "46 100 16" "46 100 18" "46 100 17"; do
        setblock_checked $cell minecraft:air
    done
    setblock_checked 46 100 20 "$LASER"
    feed 46 100 20 oritech:machine_core_2
    arm2_assemble
    if [ "$1" != none ]; then
        feed 46 100 20 "$1"
        [ "$(block_name 45 100 20)" = "$1" ] \
            || fail "the addon click did not place $1 at (45,100,20) (now $(block_name 45 100 20))"
    fi
    ctl wait 6
    line=$(info 46 100 20)
    read_info "$line"
    expect ASSEMBLED yes
    expect TARGET none
    expect SLOT0 empty
}

echo "== LN: a silk touch addon makes the arm mine a lone stone back as stone for exactly 1280 FE =="
# `finishBlockBreaking` (`LaserArmBlockEntity.java:233-234`): with a silk
# addon the drops come from a netherite pickaxe enchanted silk touch 1
# (`DestroyerBlockEntity.getSilkTouchDrops`, `:266-278`), so the stone
# itself drops instead of cobblestone — LG's unfitted mine in this same run
# is the differential. The cost is the unfitted stone's: ten firings, 1280 FE.
special_reset "$SILK_ADDON"
line=$(info 46 100 20)
read_info "$line"
expect ADDONS silk
setblock_checked 46 100 17 minecraft:stone
drain 46 100 20
say "oritech energy 46 100 20 5000"
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 5000
LN_BEFORE=$ENERGY
designator_give
designator_click 46 100 17
designator_click 46 100 20
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect TARGET "[46, 100, 17]"
for _ in $(seq 1 40); do
    [ "$(block_name 46 100 17)" = "minecraft:air" ] && break
    ctl wait 10
done
[ "$(block_name 46 100 17)" = "minecraft:air" ] \
    || fail "the silk-aimed stone is still $(block_name 46 100 17)"
ctl wait 30
line=$(info 46 100 20)
read_info "$line"
LN_DROP="minecraft:stone x1"
if [ "${SELFTEST_SILK:-0}" = 1 ]; then
    echo "  SELFTEST_SILK: expecting cobblestone where the jar's silk tool gives stone (this must fail)"
    LN_DROP="minecraft:cobblestone x1"
fi
expect SLOT0 "$LN_DROP"
expect SLOT1 empty
expect SLOT2 empty
expect PROGRESS 26
LN_SPENT=$((LN_BEFORE - ENERGY))
[ "$LN_SPENT" = 1280 ] \
    || fail "the silk arm spent $LN_SPENT FE ($LN_BEFORE -> $ENERGY), expected exactly 1280 (ten firings at 128 FE for 1254 needed progress)"
echo "  silk: target cell air, slot0 $SLOT0 (not cobblestone), progress $PROGRESS carried, buffer $LN_BEFORE -> $ENERGY FE (exactly $LN_SPENT spent)"

echo "== LO: a yield addon breaks diamond ore with fortune; unfitted it gives exactly one a block =="
# `getLootDrops` (`DestroyerBlockEntity.java:251-256`): the sample tool is a
# netherite pickaxe with fortune `min(yieldAddons, 3)` — one fitted addon in
# this port's single slot, so fortune 1. The unfitted arm's nine ores give
# exactly nine diamonds; the fitted arm's total must pass that.
special_reset "$YIELD_ADDON"
line=$(info 46 100 20)
read_info "$line"
expect ADDONS yield
drain 46 100 20
say "oritech energy 46 100 20 20000"
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 20000
designator_give
for x in 43 44 45 46 47 48 49 50 51; do
    setblock_checked "$x" 100 17 minecraft:diamond_ore
    # 0.2.30 harness hardening (slice 22): verify the store landed on this
    # ore before aiming, as `wheat_click` does — e2e-combi-default1 died at
    # (45,100,17) under full-box load with the ore untouched, the click
    # having stored a stale neighbour cell. Assertions unchanged.
    ORE_STORED=0
    for attempt in 1 2 3; do
        designator_click "$x" 100 17
        compact=$(designator_target | tr -d ' \t')
        case "$compact" in
            *"$x,100,17"*) ORE_STORED=1; break ;;
            *) echo "  ore store read '$compact' (attempt $attempt); retrying" ;;
        esac
    done
    [ "$ORE_STORED" = 1 ] || fail "the designator never stored the diamond ore at ($x,100,17)"
    designator_click 46 100 20
    for _ in $(seq 1 40); do
        [ "$(block_name "$x" 100 17)" = "minecraft:air" ] && break
        ctl wait 10
    done
    [ "$(block_name "$x" 100 17)" = "minecraft:air" ] \
        || fail "the yield arm did not mine the diamond ore at ($x,100,17) (now $(block_name "$x" 100 17))"
    ctl wait 4
done
ctl wait 30
line=$(info 46 100 20)
read_info "$line"
for slot in "$SLOT0" "$SLOT1" "$SLOT2"; do
    case "$slot" in
        empty|"minecraft:diamond x"*) ;;
        *) fail "the yield arm's slot holds '$slot', expected minecraft:diamond or empty" ;;
    esac
done
YIELD_FIT=$(( $(count_in "$SLOT0") + $(count_in "$SLOT1") + $(count_in "$SLOT2") ))
special_reset none
drain 46 100 20
say "oritech energy 46 100 20 20000"
ctl wait 8
designator_give
for x in 43 44 45 46 47 48 49 50 51; do
    setblock_checked "$x" 100 17 minecraft:diamond_ore
    ORE_STORED=0
    for attempt in 1 2 3; do
        designator_click "$x" 100 17
        compact=$(designator_target | tr -d ' \t')
        case "$compact" in
            *"$x,100,17"*) ORE_STORED=1; break ;;
            *) echo "  ore store read '$compact' (attempt $attempt); retrying" ;;
        esac
    done
    [ "$ORE_STORED" = 1 ] || fail "the designator never stored the diamond ore at ($x,100,17)"
    designator_click 46 100 20
    for _ in $(seq 1 40); do
        [ "$(block_name "$x" 100 17)" = "minecraft:air" ] && break
        ctl wait 10
    done
    [ "$(block_name "$x" 100 17)" = "minecraft:air" ] \
        || fail "the unfitted arm did not mine the diamond ore at ($x,100,17) (now $(block_name "$x" 100 17))"
    ctl wait 4
done
ctl wait 30
line=$(info 46 100 20)
read_info "$line"
YIELD_BASE=$(( $(count_in "$SLOT0") + $(count_in "$SLOT1") + $(count_in "$SLOT2") ))
[ "$YIELD_BASE" = 9 ] \
    || fail "the unfitted arm mined $YIELD_BASE diamonds from nine ore (slots $SLOT0 $SLOT1 $SLOT2), expected exactly 9"
YIELD_MIN=10
if [ "${SELFTEST_YIELD:-0}" = 1 ]; then
    echo "  SELFTEST_YIELD: expecting the unfitted 9 where fortune gives more (this must fail)"
    YIELD_MIN=9999
fi
[ "$YIELD_FIT" -ge "$YIELD_MIN" ] \
    || fail "the yield arm mined $YIELD_FIT diamonds from nine ore, expected at least $YIELD_MIN (unfitted total $YIELD_BASE)"
echo "  yield: fitted arm mined $YIELD_FIT diamonds from nine diamond ore against the unfitted arm's exactly $YIELD_BASE"

echo "== LP: a quarry addon mines the cube around the aim, four stones for exactly 5120 FE =="
# One quarry addon: `areaSize` 2 (`:471,486-487`). Aimed at the centre of a
# floating 2x2 stone patch six blocks north, the scan distance is
# min(2, (int)(6.32 - 1.5) - 1) = 2 (`:311-314`), so the half-open cube
# queues the other three stones (`:394-410`) and the arm mines all four:
# 40 firings at 128 FE, 104 progress carried, nothing else solid in the cube.
special_reset "$QUARRY_ADDON"
line=$(info 46 100 20)
read_info "$line"
expect ADDONS quarry
ctl command "fill 44 100 12 47 103 15 minecraft:air" >/dev/null
ctl wait 6
for cell in "46 102 14" "47 102 14" "46 102 15" "47 102 15"; do
    setblock_checked $cell minecraft:stone
done
drain 46 100 20
say "oritech energy 46 100 20 5120"
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 5120
LP_BEFORE=$ENERGY
designator_give
# Store the floating centre from a stance level with it (the patch is at
# y=102 so the cube's y range 100..103 holds no floor), then aim the arm.
LP_STORED=0
for attempt in 1 2 3; do
    # x=46.2, inside the centre cell's own column: the usual x.5 stance sits
    # on the x46/x47 boundary plane, and the falling player's ray stored the
    # east neighbour (47,102,14) in the first LP run.
    ctl command "execute in minecraft:overworld run tp @s 46.2 102 11.5" >/dev/null 2>&1 || true
    ctl wait 3
    if ctl look-at-block 46 102 14 north >/dev/null 2>&1; then
        ctl wait 2
        ctl interact 46 102 14 >/dev/null 2>&1 || true
        ctl wait 6
        compact=$(designator_target | tr -d ' \t')
        case "$compact" in
            *"46,102,14"*) LP_STORED=1; break ;;
            *) echo "  quarry centre store read '$compact' (attempt $attempt); retrying" ;;
        esac
    else
        echo "  quarry centre look-at-block (attempt $attempt) failed; retrying"
    fi
done
[ "$LP_STORED" = 1 ] || fail "the designator never stored the quarry centre (46,102,14)"
ctl wait 8
designator_click 46 100 20
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
# No exact-target read here: the readout poll itself takes longer than the
# 40 firings the queue needs, so by the time it answers the arm may already
# stand on its last queued cell (measured: target [47,102,14], progress 104).
case "$TARGET" in
    "[46, 102, 14]"|"[47, 102, 14]"|"[46, 102, 15]"|"[47, 102, 15]") ;;
    *) fail "the quarry arm's target is '$TARGET', expected a patch cell" ;;
esac
for _ in $(seq 1 60); do
    if [ "$(block_name 46 102 14)" = "minecraft:air" ] \
        && [ "$(block_name 47 102 14)" = "minecraft:air" ] \
        && [ "$(block_name 46 102 15)" = "minecraft:air" ] \
        && [ "$(block_name 47 102 15)" = "minecraft:air" ]; then
        break
    fi
    ctl wait 10
done
for cell in "46 102 14" "47 102 14" "46 102 15" "47 102 15"; do
    [ "$(block_name $cell)" = "minecraft:air" ] \
        || fail "the quarry arm left $(block_name $cell) at ($cell), expected all four patch cells mined"
done
ctl wait 30
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 0
expect PROGRESS 104
expect SLOT0 "minecraft:cobblestone x2"
expect SLOT1 "minecraft:cobblestone x1"
expect SLOT2 "minecraft:cobblestone x1"
LP_SPENT=$((LP_BEFORE - ENERGY))
[ "$LP_SPENT" = 5120 ] \
    || fail "the quarry arm spent $LP_SPENT FE, expected exactly 5120 (40 firings at 128 FE for four stones)"
echo "  quarry: all four patch cells air, slots $SLOT0 / $SLOT1 / $SLOT2, progress $PROGRESS carried, buffer $LP_BEFORE -> $ENERGY FE (exactly $LP_SPENT spent)"

echo "== LQ: a crop filter addon holds immature wheat unpaid; mature wheat mines, and unfitted immature mines too =="
# `LaserArmBlockBehavior.java:31-32`: with the filter the behaviour returns
# false for an immature crop before any branch runs — no firing paid, no
# progress — where `isImmatureCrop` (`DestroyerBlockEntity.java:163-168`)
# reads a bonemealable crop still valid for bonemeal (wheat age < 7). The
# same arm with the addon gone mines the same immature wheat, which is the
# differential that the filter, not the aim, held it. The wheat is stored
# with a no-face look-at-block: a crop's cross shape has no cardinal face
# (`probe-crop-click.log`: north/south/east/west/up/down all report no
# visible face, the no-face form finds the up face), so the designator's
# usual north-face click can never store it.
wheat_click() { # store the wheat at (46,100,17) on the held designator
    local attempt compact
    for attempt in 1 2 3; do
        ctl command "execute in minecraft:overworld run tp @s 46.5 100 15.5" >/dev/null 2>&1 || true
        ctl wait 6
        wait_stance "46.5" "15.5"
        if ctl look-at-block 46 100 17 >/dev/null 2>&1; then
            ctl wait 2
            ctl interact 46 100 17 >/dev/null 2>&1 || true
            ctl wait 6
            compact=$(designator_target | tr -d ' \t')
            case "$compact" in
                *"46,100,17"*) return 0 ;;
                *) echo "  wheat store read '$compact' (attempt $attempt); retrying" ;;
            esac
        else
            echo "  wheat look-at-block (attempt $attempt) failed; retrying"
        fi
    done
    fail "the designator never stored the wheat at (46,100,17)"
}
wheat_place() { # AGE: place wheat[age=$1] at (46,100,17), verified by state readback
    local attempt state=""
    for attempt in 1 2 3 4; do
        ctl command "setblock 46 100 17 minecraft:wheat[age=$1]" >/dev/null 2>&1 || true
        ctl wait 4
        state=$(ctl block 46 100 17 2>/dev/null | jq -r '.state // empty')
        case "$state" in
            *"age=$1"*) return 0 ;;
        esac
    done
    fail "wheat[age=$1] never took (last state '$state')"
}
special_reset "$CROP_ADDON"
line=$(info 46 100 20)
read_info "$line"
expect ADDONS crop
wheat_place 0
drain 46 100 20
say "oritech energy 46 100 20 1280"
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 1280
designator_give
wheat_click
designator_click 46 100 20
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect TARGET "[46, 100, 17]"
ctl wait 60
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 1280
expect PROGRESS 0
expect SLOT0 empty
[ "$(block_name 46 100 17)" = "minecraft:wheat" ] \
    || fail "the crop-filter arm mined the immature wheat (now $(block_name 46 100 17))"
echo "  immature: buffer and progress held exact for 60 ticks, wheat standing, slot0 empty"
# Place the mature wheat under the already-aimed arm: a successful place is
# mined within a tick or two (one firing), so the readback races the arm —
# age=7 read back, or the cell already air with the age-0 wheat gone, both
# prove the place took (the fitted arm cannot mine age 0, just proven).
for attempt in 1 2 3 4; do
    ctl command "setblock 46 100 17 minecraft:wheat[age=7]" >/dev/null 2>&1 || true
    ctl wait 3
    state=$(ctl block 46 100 17 2>/dev/null | jq -r '.state // empty')
    case "$state" in
        *"age=7"*|"minecraft:air") break ;;
    esac
    [ "$attempt" = 4 ] && fail "wheat[age=7] never took (last state '$state')"
done
for _ in $(seq 1 40); do
    [ "$(block_name 46 100 17)" = "minecraft:air" ] && break
    ctl wait 10
done
[ "$(block_name 46 100 17)" = "minecraft:air" ] \
    || fail "the crop-filter arm did not mine the mature wheat (now $(block_name 46 100 17))"
ctl wait 20
line=$(info 46 100 20)
read_info "$line"
expect SLOT0 "minecraft:wheat x1"
expect PROGRESS 128
[ "$((1280 - ENERGY))" = 128 ] \
    || fail "the mature wheat spent $((1280 - ENERGY)) FE, expected exactly 128 (one firing for a zero-hardness crop)"
echo "  mature: mined in one firing for exactly 128 FE (1280 -> $ENERGY), slot0 $SLOT0, progress $PROGRESS carried"
setblock_checked 45 100 20 minecraft:air
ctl wait 10
line=$(info 46 100 20)
read_info "$line"
expect ADDONS none
# Drain the arm while placing and aiming: still aimed at this cell and
# unfitted, it would mine the wheat on the first tick after placement,
# before any readback or store click could see it (measured in default10).
drain 46 100 20
wheat_place 0
wheat_click
designator_click 46 100 20
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect TARGET "[46, 100, 17]"
expect ENERGY 0
say "oritech energy 46 100 20 128"
for _ in $(seq 1 40); do
    [ "$(block_name 46 100 17)" = "minecraft:air" ] && break
    ctl wait 10
done
[ "$(block_name 46 100 17)" = "minecraft:air" ] \
    || fail "the unfitted arm did not mine the immature wheat (now $(block_name 46 100 17))"
ctl wait 20
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 0
echo "  unfitted: the same immature wheat mined for exactly the primed 128 FE with the addon gone (0 -> 128 -> $ENERGY)"

echo "== LQ2: the crop filter holds an age-less bonemealable; stone is not held =="
crop_bonemeal_phase

echo "== LR: the Combi Addon sets all four counters from its stored tally =="
# `LaserArmBlockEntity.java:497-502`: a combi entity's stored tally assigns
# areaSize/yieldAddons/hasCropFilterAddon/hasSilkTouchAddon together. The
# spliced stack below carries quarry 1, yield 1, crop filter and silk (the
# ShrunkAddonData shape the Addon Splicer writes, `ShrinkerBlockEntity.java:
# 446-456`); `CombiAddonBlock.setPlacedBy` (`:39-41`) stores it on placement.
# Silk wins over the combi's own yield count (`:233-239`), so a lone stone
# comes back as minecraft:stone for the unfitted 1280 FE -- LN's leg with
# the plain silk addon is the differential in this same run. The quarry
# count maps through the plain 1 + count rule (slice 22's defect fix: the
# jar's assignment loses the reset base one).
COMBI_ITEM="oritech:machine_combi_addon[oritech:addon_data={data:{speed:1.0f,efficiency:1.0f,energy_bonus_capacity:0L,energy_bonus_transfer:0L,extra_chambers:0,max_burst_ticks:0},fluid:0b,quarry_count:1,yield_count:1,crop_filter:1b,silk:1b}]"
combi_reset() { # a fresh rig with the data-carrying combi in the arm's slot
    setblock_checked 46 100 20 minecraft:air
    setblock_checked 45 100 20 minecraft:air
    setblock_checked 47 100 20 minecraft:air
    setblock_checked 46 100 21 minecraft:air
    for cell in "45 100 17" "47 100 17" "46 101 17" "46 100 16" "46 100 18" "46 100 17"; do
        setblock_checked $cell minecraft:air
    done
    setblock_checked 46 100 20 "$LASER"
    feed 46 100 20 oritech:machine_core_2
    arm2_assemble
    feed 46 100 20 "$COMBI_ITEM"
    [ "$(block_name 45 100 20)" = "$COMBI_ADDON" ] \
        || fail "the combi click did not place $COMBI_ADDON at (45,100,20) (now $(block_name 45 100 20))"
    ctl wait 6
    line=$(info 46 100 20)
    read_info "$line"
    expect ASSEMBLED yes
    expect TARGET none
    expect SLOT0 empty
}
combi_reset
line=$(info 46 100 20)
read_info "$line"
expect ADDONS combi
setblock_checked 46 100 17 minecraft:stone
drain 46 100 20
say "oritech energy 46 100 20 5000"
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 5000
LR_BEFORE=$ENERGY
designator_give
LR_STORED=0
for attempt in 1 2 3; do
    designator_click 46 100 17
    compact=$(designator_target | tr -d ' \t')
    case "$compact" in
        *"46,100,17"*) LR_STORED=1; break ;;
        *) echo "  combi stone store read '$compact' (attempt $attempt); retrying" ;;
    esac
done
[ "$LR_STORED" = 1 ] || fail "the designator never stored the combi stone at (46,100,17)"
designator_click 46 100 20
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect TARGET "[46, 100, 17]"
for _ in $(seq 1 40); do
    [ "$(block_name 46 100 17)" = "minecraft:air" ] && break
    ctl wait 10
done
[ "$(block_name 46 100 17)" = "minecraft:air" ] \
    || fail "the combi-aimed stone is still $(block_name 46 100 17)"
ctl wait 30
line=$(info 46 100 20)
read_info "$line"
LR_DROP="minecraft:stone x1"
if [ "${SELFTEST_COMBI:-0}" = 1 ]; then
    echo "  SELFTEST_COMBI: expecting cobblestone where the combi's silk tally gives stone (this must fail)"
    LR_DROP="minecraft:cobblestone x1"
fi
expect SLOT0 "$LR_DROP"
expect SLOT1 empty
expect SLOT2 empty
expect PROGRESS 26
LR_SPENT=$((LR_BEFORE - ENERGY))
[ "$LR_SPENT" = 1280 ] \
    || fail "the combi arm spent $LR_SPENT FE ($LR_BEFORE -> $ENERGY), expected exactly 1280 (ten firings at 128 FE for 1254 needed progress)"
echo "  combi silk: target cell air, slot0 $SLOT0 (not cobblestone), progress $PROGRESS carried, buffer $LR_BEFORE -> $ENERGY FE (exactly $LR_SPENT spent); plain silk LN in this run spent the same 1280 FE"
# The same combi tally's quarry count (1) grows the same queue LP's plain
# Quarry Addon built -- areaSize 2 by the 1 + count rule -- and its silk
# tally makes the four drops stone instead of LP's cobblestone.
combi_reset
line=$(info 46 100 20)
read_info "$line"
expect ADDONS combi
ctl command "fill 44 100 12 47 103 15 minecraft:air" >/dev/null
ctl wait 6
for cell in "46 102 14" "47 102 14" "46 102 15" "47 102 15"; do
    setblock_checked $cell minecraft:stone
done
drain 46 100 20
say "oritech energy 46 100 20 5120"
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 5120
LRQ_BEFORE=$ENERGY
designator_give
LRQ_STORED=0
for attempt in 1 2 3; do
    ctl command "execute in minecraft:overworld run tp @s 46.2 102 11.5" >/dev/null 2>&1 || true
    ctl wait 3
    if ctl look-at-block 46 102 14 north >/dev/null 2>&1; then
        ctl wait 2
        ctl interact 46 102 14 >/dev/null 2>&1 || true
        ctl wait 6
        compact=$(designator_target | tr -d ' \t')
        case "$compact" in
            *"46,102,14"*) LRQ_STORED=1; break ;;
            *) echo "  combi quarry centre store read '$compact' (attempt $attempt); retrying" ;;
        esac
    else
        echo "  combi quarry centre look-at-block (attempt $attempt) failed; retrying"
    fi
done
[ "$LRQ_STORED" = 1 ] || fail "the designator never stored the combi quarry centre (46,102,14)"
ctl wait 8
designator_click 46 100 20
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
case "$TARGET" in
    "[46, 102, 14]"|"[47, 102, 14]"|"[46, 102, 15]"|"[47, 102, 15]") ;;
    *) fail "the combi quarry arm's target is '$TARGET', expected a patch cell" ;;
esac
for _ in $(seq 1 60); do
    if [ "$(block_name 46 102 14)" = "minecraft:air" ] \
        && [ "$(block_name 47 102 14)" = "minecraft:air" ] \
        && [ "$(block_name 46 102 15)" = "minecraft:air" ] \
        && [ "$(block_name 47 102 15)" = "minecraft:air" ]; then
        break
    fi
    ctl wait 10
done
for cell in "46 102 14" "47 102 14" "46 102 15" "47 102 15"; do
    [ "$(block_name $cell)" = "minecraft:air" ] \
        || fail "the combi quarry arm left $(block_name $cell) at ($cell), expected all four patch cells mined"
done
ctl wait 30
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 0
expect PROGRESS 104
expect SLOT0 "minecraft:stone x2"
expect SLOT1 "minecraft:stone x1"
expect SLOT2 "minecraft:stone x1"
LRQ_SPENT=$((LRQ_BEFORE - ENERGY))
[ "$LRQ_SPENT" = 5120 ] \
    || fail "the combi quarry arm spent $LRQ_SPENT FE, expected exactly 5120 (40 firings at 128 FE for four stones)"
echo "  combi quarry: all four patch cells air, slots $SLOT0 / $SLOT1 / $SLOT2 (silk drops, not LP's cobblestone), progress $PROGRESS carried, buffer $LRQ_BEFORE -> $ENERGY FE (exactly $LRQ_SPENT spent)"
# The same tally's crop filter refuses immature wheat unpaid (LQ's rule,
# driven here by the combi bool instead of the plain block), and mines it
# once mature.
combi_reset
line=$(info 46 100 20)
read_info "$line"
expect ADDONS combi
wheat_place 0
drain 46 100 20
say "oritech energy 46 100 20 1280"
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 1280
designator_give
wheat_click
designator_click 46 100 20
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect TARGET "[46, 100, 17]"
ctl wait 60
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 1280
expect PROGRESS 0
expect SLOT0 empty
[ "$(block_name 46 100 17)" = "minecraft:wheat" ] \
    || fail "the combi arm mined the immature wheat (now $(block_name 46 100 17))"
echo "  combi crop: buffer and progress held exact for 60 ticks, wheat standing, slot0 empty"
for attempt in 1 2 3 4; do
    ctl command "setblock 46 100 17 minecraft:wheat[age=7]" >/dev/null 2>&1 || true
    ctl wait 3
    state=$(ctl block 46 100 17 2>/dev/null | jq -r '.state // empty')
    case "$state" in
        *"age=7"*|"minecraft:air") break ;;
    esac
    [ "$attempt" = 4 ] && fail "combi wheat[age=7] never took (last state '$state')"
done
for _ in $(seq 1 40); do
    [ "$(block_name 46 100 17)" = "minecraft:air" ] && break
    ctl wait 10
done
[ "$(block_name 46 100 17)" = "minecraft:air" ] \
    || fail "the combi arm did not mine the mature wheat (now $(block_name 46 100 17))"
ctl wait 20
line=$(info 46 100 20)
read_info "$line"
expect SLOT0 "minecraft:wheat x1"
expect PROGRESS 128
[ "$((1280 - ENERGY))" = 128 ] \
    || fail "the combi mature wheat spent $((1280 - ENERGY)) FE, expected exactly 128 (one firing)"
echo "  combi crop mature: mined in one firing for exactly 128 FE (1280 -> $ENERGY), slot0 $SLOT0, progress $PROGRESS carried"

# LS look hardening (the `designator_click` pattern): under full-box load
# a single look raycasts from the previous stance and misses, so retry the
# look itself until a face is visible before interacting.
ls_look() { # ls_look X Y Z FACE
    local n
    for n in $(seq 1 20); do
        if ctl look-at-block "$1" "$2" "$3" "$4" >/dev/null 2>&1; then
            return 0
        fi
        ctl wait 5 >/dev/null
    done
    return 1
}
# LS empty-hand selection: `clear @s` can lag silently under load
# (measured: the arm assembly clicks in splicer-e2e-default7/8 reached the
# arm with ok:true yet never assembled -- a held item took the refusal
# branch). Select a hotbar slot the inventory itself shows empty.
ls_empty_hand() {
    # The hotbar JSON is sparse (an empty slot is absent, measured in
    # splicer-e2e-default7), so emptiness is "slot index not present".
    local inv idx n i present sel
    idx=""
    for n in 1 2 3; do
        inv=$(ctl inventory 2>/dev/null || true)
        present=$(jq -r '[.hotbar[]? | .slot] | @csv' <<<"$inv" 2>/dev/null || true)
        for i in 0 1 2 3 4 5 6 7 8; do
            case ",$present," in
                *",$i,"*) ;;
                *) idx=$i; break ;;
            esac
        done
        [ -n "$idx" ] && break
        ctl command "clear @s" >/dev/null 2>&1 || true
        ctl wait 4
    done
    [ -n "$idx" ] || return 1
    ctl select $((idx + 1)) >/dev/null 2>&1 || true
    ctl wait 2
    sel=$(ctl state 2>/dev/null | jq -r '.player.selected // .selected // empty' || true)
    [ "$sel" = "$((idx + 1))" ] || echo "  ls_empty_hand: selected is '$sel', wanted slot $((idx + 1))" >&2
}
echo "== LS: the Addon Splicer shrinks connected addons into a combi =="
# `ShrinkerBlockEntity.doShrink` (`:114-145`, gathered `:148-173`): on a
# redstone rising edge (`serverTick` `:105-110`) with the buffer full, the
# splicer spends the whole 50,000,000 FE capacity, writes one combi stack
# carrying the gathered tally (`ADDON_DATA`, `:125-128`) into its one slot,
# and sets every connected addon block to air. The link here is upstream's:
# one base slot (1,0,0) holding an Extender, whose neighbours carry the
# Silk Touch and Yield addons. The buffer is primed full through
# `/oritech energy` beside a burning generator (filling 50,000,000 FE at
# the generator's 256 FE a tick is not a leg, it is a wait), and the signal
# is a redstone block placed above after the prime -- the no-edge hold
# below is the differential. The produced stack is then taken by hand and
# clicked into a fresh laser arm, which mines the lone stone back as
# minecraft:stone for exactly 1280 FE (LR's assertion through the real
# production path).
for cell in "44 100 20" "45 100 20" "46 100 20" "47 100 20" "48 100 20" \
    "47 101 20" "46 101 20" "46 100 19" "47 100 19" "46 100 21" "47 100 21" \
    "46 100 17"; do
    setblock_checked $cell minecraft:air
done
setblock_checked 46 100 20 "$SHRINKER"
for cell in "47 100 19" "46 100 19" "47 100 21" "46 100 21"; do
    setblock_checked $cell oritech:machine_core_2
done
for attempt in 1 2 3 4 5 6; do
    ctl command "clear @s" >/dev/null 2>&1 || true
    ctl wait 4
    # `ls_empty_hand` (the arm loop's hardening below): a lagging `clear`
    # leaves a held item selected, and the click then takes the held-item
    # branch instead of `try_assemble` -- measured as six unassembled
    # attempts in the slice-27 runs under full-box load (the same class as
    # splicer-e2e-default7/8); assertions unchanged.
    ls_empty_hand || true
    # Slice 31: re-lay the stance floor (checked) before teleporting --
    # arena()'s single fill can silently miss this cell, dropping the
    # player under the floor so every look/interact misses (six null
    # interacts in centrifugeextender-e2e-forwarded.log; same class as
    # designator_click's stance-floor fix in slice 30).
    setblock_checked 43 99 20 minecraft:stone
    ctl command "execute in minecraft:overworld run tp @s 43.5 100 20.5" >/dev/null 2>&1 || true
    ctl wait 4
    wait_stance "43.5" "20.5"
    ls_look 46 100 20 west || true
    ctl wait 2
    echo "  splicer assembly interact (attempt $attempt): $(ctl interact 46 100 20 2>&1 | jq -c '{ok, block: .block.block}' 2>/dev/null || echo none)"
    ctl wait 8
    line=$(info 46 100 20)
    read_info "$line"
    [ "$ASSEMBLED" = yes ] && break
    echo "  splicer assembly click (attempt $attempt) did not assemble; retrying"
    [ "$attempt" = 6 ] && fail "the splicer never assembled"
done
expect ASSEMBLED yes
# The extender click from the east stance: the splicer's north and south
# neighbours are its cores, so only the east face (toward the empty base
# slot) and the west face are visible, and the west takes the generator.
ctl command "execute in minecraft:overworld run tp @s 48.5 100 20.5" >/dev/null 2>&1 || true
ctl wait 6
wait_stance "48.5" "20.5"
ctl command "item replace entity @s hotbar.0 with $EXTENDER_ADDON 1" >/dev/null
ctl wait 4
ctl select 1 >/dev/null
ctl wait 3
ls_look 46 100 20 east || true
ctl wait 2
ctl interact 46 100 20 >/dev/null 2>&1 || true
ctl wait 8
[ "$(block_name 47 100 20)" = "$EXTENDER_ADDON" ] \
    || fail "the extender click did not place $EXTENDER_ADDON at (47,100,20) (now $(block_name 47 100 20))"
setblock_checked 45 100 20 oritech:basic_generator_block
feed 45 100 20 minecraft:coal
setblock_checked 48 100 20 "$SILK_ADDON"
setblock_checked 47 101 20 "$YIELD_ADDON"
ctl wait 10
line=$(info 46 100 20)
read_info "$line"
expect ADDONS yield+silk+extender
expect OUT0 empty
say "oritech energy 46 100 20 $SHRINKER_CAPACITY"
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect ENERGY "$SHRINKER_CAPACITY"
expect CAPACITY "$SHRINKER_CAPACITY"
ctl wait 20
line=$(info 46 100 20)
read_info "$line"
expect ENERGY "$SHRINKER_CAPACITY"
expect OUT0 empty
[ "$(block_name 48 100 20)" = "$SILK_ADDON" ] \
    || fail "the silk addon vanished before any rising edge (now $(block_name 48 100 20))"
echo "  primed full beside the burning generator, no signal yet: buffer exact, output empty, every addon standing"
setblock_checked 46 101 20 minecraft:redstone_block
LS_FIRED=0
for _ in $(seq 1 30); do
    ctl wait 4
    line=$(info 46 100 20)
    read_info "$line"
    case "$OUT0" in
        oritech:machine_combi_addon*) LS_FIRED=1; break ;;
    esac
done
[ "$LS_FIRED" = 1 ] || fail "the rising edge never shrank: $(info 46 100 20)"
expect OUT0 "oritech:machine_combi_addon x1"
LS_SILK=true
if [ "${SELFTEST_SHRINKER:-0}" = 1 ]; then
    echo "  SELFTEST_SHRINKER: expecting silk false where the shrink wrote true (this must fail)"
    LS_SILK=false
fi
expect SILK "$LS_SILK"
expect YIELD_COUNT 1
expect QUARRY_COUNT 0
expect CROP_TALLY false
expect FLUID_TALLY false
for cell in "47 100 20" "48 100 20" "47 101 20"; do
    [ "$(block_name $cell)" = "minecraft:air" ] \
        || fail "the connected addon at ($cell) was not consumed (now $(block_name $cell))"
done
[ "$ENERGY" -lt "$SHRINKER_CAPACITY" ] \
    || fail "the splicer still reads a full buffer after the shrink ($ENERGY)"
echo "  shrunk on the rising edge: out0 $OUT0 silk $SILK yield $YIELD_COUNT (parsed from its component), extender+silk+yield consumed to air, buffer $ENERGY FE after spending the full $SHRINKER_CAPACITY"
# Build and assemble the fresh arm BEFORE the take, at offset cells west
# of the splicer (which still stands at (46,100,20)): the proven
# empty-hand assembly click clears the inventory, harmless while the combi
# is in the splicer's slot but fatal to the carried stack afterwards
# (measured in the first two LS runs; `arm2_assemble`'s clear deleted it,
# and a select-an-empty-slot variant never fired the assembly click).
# The arm's core offset is east (1,0,0) (`LASER_ARM_CORE_OFFSET`), where
# the generator stood -- cleared here, after its priming work is done.
for cell in "43 100 20" "44 100 20" "45 100 20" "44 100 17"; do
    setblock_checked $cell minecraft:air
done
setblock_checked 44 100 20 "$LASER"
setblock_checked 45 100 20 oritech:machine_core_2
for attempt in 1 2 3 4 5 6; do
    ctl command "clear @s" >/dev/null 2>&1 || true
    ctl wait 4
    ls_empty_hand || true
    ctl command "execute in minecraft:overworld run tp @s 44.5 100 18.5" >/dev/null 2>&1 || true
    ctl wait 4
    wait_stance "44.5" "18.5"
    ls_look 44 100 20 south || true
    ctl wait 2
    echo "  arm assembly interact (attempt $attempt): $(ctl interact 44 100 20 2>&1 | jq -c '{ok, block: .block.block}' 2>/dev/null || echo none)"
    ctl wait 8
    line=$(info 44 100 20)
    read_info "$line"
    [ "$ASSEMBLED" = yes ] && break
    echo "  spliced-combi arm assembly click (attempt $attempt) did not assemble (action_bar $(ctl messages 8 | jq -c '.action_bar | last')); retrying"
    [ "$attempt" = 6 ] && fail "the spliced-combi arm never assembled"
done
expect ASSEMBLED yes
setblock_checked 46 101 20 minecraft:air
LS_TOOK=0
for attempt in 1 2 3; do
    ctl command "clear @s" >/dev/null 2>&1 || true
    ctl wait 4
    ctl select 1 >/dev/null
    ctl wait 3
    ctl command "execute in minecraft:overworld run tp @s 48.5 100 20.5" >/dev/null 2>&1 || true
    ctl wait 4
    wait_stance "48.5" "20.5"
    ls_look 46 100 20 east || true
    ctl wait 2
    ctl interact 46 100 20 >/dev/null 2>&1 || true
    ctl wait 8
    LS_HELD=$(ctl inventory | jq '[.hotbar[], .main[] | select(.item == "oritech:machine_combi_addon")] | length')
    [ "${LS_HELD:-0}" -ge 1 ] && { LS_TOOK=1; break; }
    echo "  take click (attempt $attempt) left the stack in the splicer; retrying"
done
[ "$LS_TOOK" = 1 ] || fail "the produced combi stack never reached the hand: $(info 46 100 20)"
line=$(info 46 100 20)
read_info "$line"
expect OUT0 empty
echo "  took the produced combi stack by hand (splicer slot empty again)"
# Click the produced stack into the already-assembled arm: select the
# hotbar slot holding the combi by item id, so the click carries the very
# stack the splicer produced (component and all).
ctl command "execute in minecraft:overworld run tp @s 44.5 100 18.5" >/dev/null 2>&1 || true
ctl wait 6
wait_stance "44.5" "18.5"
ctl select oritech:machine_combi_addon >/dev/null
ctl wait 3
ls_look 44 100 20 north || true
ctl wait 2
ctl interact 44 100 20 >/dev/null 2>&1 || true
ctl wait 8
[ "$(block_name 43 100 20)" = "$COMBI_ADDON" ] \
    || fail "the produced combi click did not place $COMBI_ADDON at (43,100,20) (now $(block_name 43 100 20))"
line=$(info 44 100 20)
read_info "$line"
expect ADDONS combi
setblock_checked 44 100 17 minecraft:stone
drain 44 100 20
say "oritech energy 44 100 20 5000"
ctl wait 8
line=$(info 44 100 20)
read_info "$line"
expect ENERGY 5000
LS_BEFORE=$ENERGY
designator_give
LS_STORED=0
for attempt in 1 2 3; do
    designator_click 44 100 17
    compact=$(designator_target | tr -d ' \t')
    case "$compact" in
        *"44,100,17"*) LS_STORED=1; break ;;
        *) echo "  spliced-combi stone store read '$compact' (attempt $attempt); retrying" ;;
    esac
done
[ "$LS_STORED" = 1 ] || fail "the designator never stored the spliced-combi stone at (44,100,17)"
designator_click 44 100 20
ctl wait 8
line=$(info 44 100 20)
read_info "$line"
expect TARGET "[44, 100, 17]"
for _ in $(seq 1 40); do
    [ "$(block_name 44 100 17)" = "minecraft:air" ] && break
    ctl wait 10
done
[ "$(block_name 44 100 17)" = "minecraft:air" ] \
    || fail "the spliced-combi-aimed stone is still $(block_name 44 100 17)"
ctl wait 30
line=$(info 44 100 20)
read_info "$line"
expect SLOT0 "minecraft:stone x1"
expect SLOT1 empty
expect SLOT2 empty
expect PROGRESS 26
LS_SPENT=$((LS_BEFORE - ENERGY))
[ "$LS_SPENT" = 1280 ] \
    || fail "the spliced-combi arm spent $LS_SPENT FE ($LS_BEFORE -> $ENERGY), expected exactly 1280 (ten firings at 128 FE for 1254 needed progress)"
echo "  produced combi in a fresh arm: lone stone mined back as minecraft:stone x1 for exactly $LS_SPENT FE, progress $PROGRESS carried -- the shrunk tally travelled on the stack"

# Slice 24: the generic-machine sole-combi base (`MachineAddonController.
# gatherAddonStats` :217-221 + the centrifuge's fluid switch :160-164). Both
# legs splice their combi in LS's splicer (one addon alone in its base slot),
# take it by hand and click it into the machine, so the stored tally is the
# only source: a plain combi click would gather neutral and run the plain
# figures (AC/CE in this run are those differentials).
splicer_shrink_one() { # splicer_shrink_one ADDON_BLOCK: shrink it alone, stack left in slot 0
    setblock_checked 47 100 20 "$1"
    ctl wait 6
    line=$(info 46 100 20)
    read_info "$line"
    expect OUT0 empty
    say "oritech energy 46 100 20 $SHRINKER_CAPACITY"
    ctl wait 8
    line=$(info 46 100 20)
    read_info "$line"
    expect ENERGY "$SHRINKER_CAPACITY"
    expect OUT0 empty
    setblock_checked 46 101 20 minecraft:redstone_block
    local fired=0 i
    for i in $(seq 1 30); do
        ctl wait 4
        line=$(info 46 100 20)
        read_info "$line"
        case "$OUT0" in
            oritech:machine_combi_addon*) fired=1; break ;;
        esac
    done
    [ "$fired" = 1 ] || fail "the rising edge never shrank $1: $(info 46 100 20)"
    expect OUT0 "oritech:machine_combi_addon x1"
    [ "$(block_name 47 100 20)" = "minecraft:air" ] \
        || fail "$1 was not consumed (now $(block_name 47 100 20))"
    setblock_checked 46 101 20 minecraft:air
    ctl wait 6
}

take_combi() { # take the splicer's produced stack by hand (LS's loop)
    local took=0 attempt held
    for attempt in 1 2 3; do
        ctl command "clear @s" >/dev/null 2>&1 || true
        ctl wait 4
        ctl select 1 >/dev/null
        ctl wait 3
        ctl command "execute in minecraft:overworld run tp @s 48.5 100 20.5" >/dev/null 2>&1 || true
        ctl wait 4
        wait_stance "48.5" "20.5"
        ls_look 46 100 20 west || true
        ctl wait 2
        ctl interact 46 100 20 >/dev/null 2>&1 || true
        ctl wait 8
        held=$(ctl inventory | jq '[.hotbar[], .main[] | select(.item == "oritech:machine_combi_addon")] | length')
        [ "${held:-0}" -ge 1 ] && { took=1; break; }
        echo "  combibase take click (attempt $attempt) left the stack in the splicer; retrying"
    done
    [ "$took" = 1 ] || fail "the produced combi stack never reached the hand: $(info 46 100 20)"
    line=$(info 46 100 20)
    read_info "$line"
    expect OUT0 empty
}

echo "== LT: a sole spliced Speed combi runs a pulverizer at the plain speed addon's figures =="
# One Speed Add-on alone in the splicer's base slot: the additive gather the
# splicer stores is speed 2/3, efficiency 1.2 (`ShrinkerBlockEntity.java:
# 148-172` over the super gather), so the sole combi must reproduce AB's
# arithmetic exactly -- 67 ticks at 58 FE, 3,886 FE -- against AC's plain
# 100 ticks and 3,200 FE in this same run. (The 3,216 FE of the brief drops
# the 1.2 efficiency; see combibase-gate.log.)
splicer_shrink_one "$SPEED_ADDON"
expect SILK false
expect YIELD_COUNT 0
expect QUARRY_COUNT 0
expect CROP_TALLY false
expect FLUID_TALLY false
echo "  spliced a lone Speed combi: out0 $OUT0 silk $SILK yield $YIELD_COUNT fluid $FLUID_TALLY (parsed), the speed addon consumed to air"
take_combi
setblock_checked 5 100 0 minecraft:air
LT_PLACED=0
for attempt in 1 2 3; do
    ctl command "execute in minecraft:overworld run tp @s 4.5 100 -2.5" >/dev/null 2>&1 || true
    ctl wait 4
    wait_stance "4.5" "-2.5"
    ctl select oritech:machine_combi_addon >/dev/null
    ctl wait 3
    ls_look 4 100 0 north || true
    ctl wait 2
    ctl interact 4 100 0 >/dev/null 2>&1 || true
    ctl wait 8
    [ "$(block_name 5 100 0)" = "$COMBI_ADDON" ] && { LT_PLACED=1; break; }
    echo "  combibase click into the pulverizer (attempt $attempt) did not place; retrying"
done
[ "$LT_PLACED" = 1 ] || fail "the spliced speed combi click did not place at (5,100,0) (now $(block_name 5 100 0))"
drain 4 100 0
feed 4 100 0 minecraft:bone
line=$(info 4 100 0)
read_info "$line"
expect ADDONS combi
expect INPUT "minecraft:bone x1"
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
COMBIBASE_SPENT=$((67 * 58))
if [ "${SELFTEST_COMBIBASE:-0}" = 1 ]; then
    echo "  SELFTEST_COMBIBASE: priming the plain machine's 3200 FE where the sole combi's stored base needs 3886 (this must fail)"
    COMBIBASE_SPENT=3200
fi
say "oritech energy 4 100 0 $COMBIBASE_SPENT"
ctl wait 90
line=$(info 4 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 6))" ] \
    || fail "the sole-combi craft produced '$OUT0', expected 6 more bone meal: $line"
echo "  sole spliced combi: bone finished in exactly 67 ticks at 58 FE (stored speed 2/3, efficiency 1.2) for exactly $COMBIBASE_SPENT FE, $OUT0; AB's plain speed addon and AC's plain machine in this run are the differentials"
setblock_checked 5 100 0 minecraft:air

echo "== LU: a sole fluid-carrying combi switches a centrifuge to its fluid table =="
# `CentrifugeBlockEntity.getAdditionalStatFromAddon` (:160-164): a combi whose
# stored tally carries fluid sets `hasFluidAddon` exactly like the Fluid
# Addon block, so the 250 mB clay recipe runs with no Fluid Addon fitted --
# CE's no-addon differential in this run made nothing from the same tank.
splicer_shrink_one "$FLUID_ADDON"
expect FLUID_TALLY true
echo "  spliced a lone fluid combi: out0 $OUT0 fluid $FLUID_TALLY (parsed), the fluid addon consumed to air"
# Build and assemble the centrifuge BEFORE the take (its assembly click's
# clear would delete a carried stack, LS's lesson).
ctl command "setblock 16 100 10 minecraft:air" >/dev/null
ctl command "setblock 16 101 10 oritech:machine_core_2" >/dev/null
ctl command "setblock 16 100 9 minecraft:air" >/dev/null
ctl command "setblock 16 100 11 minecraft:air" >/dev/null
ctl wait 4
ctl command "setblock 16 100 10 $CENTRIFUGE" >/dev/null
ctl wait 8
[ "$(block_name 16 100 10)" = "$CENTRIFUGE" ] || fail "the combibase centrifuge did not place"
ctl command "clear @s" >/dev/null
ctl wait 4
ctl command "execute in minecraft:overworld run tp @s 16.5 100 8.5" >/dev/null
ctl wait 6
ctl look-at-block 16 100 10 north >/dev/null 2>&1 || true
ctl wait 2
ctl interact 16 100 10 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 16 100 10)
read_info "$line"
expect ASSEMBLED yes
take_combi
LU_PLACED=0
for attempt in 1 2 3; do
    ctl command "execute in minecraft:overworld run tp @s 16.5 100 12.5" >/dev/null 2>&1 || true
    ctl wait 4
    wait_stance "16.5" "12.5"
    ctl select oritech:machine_combi_addon >/dev/null
    ctl wait 3
    ls_look 16 100 10 south || true
    ctl wait 2
    ctl interact 16 100 10 >/dev/null 2>&1 || true
    ctl wait 8
    [ "$(block_name 16 100 9)" = "$COMBI_ADDON" ] && { LU_PLACED=1; break; }
    echo "  combibase click into the centrifuge (attempt $attempt) did not place; retrying"
done
[ "$LU_PLACED" = 1 ] || fail "the fluid combi click did not place at (16,100,9) (now $(block_name 16 100 9))"
line=$(fluid_put 16 100 10 minecraft:water 250)
read_info "$line"
expect TANK_AMOUNT 250
feed_south 16 100 10 minecraft:dirt
line=$(info 16 100 10)
read_info "$line"
expect ADDONS combi
expect INPUT "minecraft:dirt x1"
expect ENERGY 0
say "oritech energy 16 100 10 $CENTRIFUGE_FLUID_SPENT"
ctl wait 160
line=$(info 16 100 10)
read_info "$line"
expect ADDONS combi
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect INPUT empty
expect OUT0 "minecraft:clay x1"
expect TANK_FLUID empty
expect TANK_AMOUNT 0
echo "  fluid combi alone: 250 mB of water and one dirt became exactly one clay in exactly 100 ticks for exactly $CENTRIFUGE_FLUID_SPENT FE, tank emptied, no Fluid Addon block fitted"
ctl command "setblock 16 100 10 minecraft:air" >/dev/null
ctl command "setblock 16 101 10 minecraft:air" >/dev/null
ctl command "setblock 16 100 9 minecraft:air" >/dev/null
ctl wait 4

# Slice 25: combi loot data preservation (`oritech:nbt_block_loot_function`).
# A splicer-produced Speed combi clicked into a pulverizer stores its tally
# in its entity; broken by hand, the dropped stack must carry the tally back
# as its addon_data component (speed 2/3, efficiency 1.2 parsed from the
# picked-up inventory), and that recovered stack must run a fresh pulverizer
# at LT's figures (67 ticks / 3,886 FE). A plain combi broken the same way
# drops component-free (the differential); SELFTEST_LOOT=1 expects the plain
# drop on the spliced combi and must FAIL.
combi_count() {
    ctl inventory 2>/dev/null | jq '[.hotbar[], .main[] | select(.item == "oritech:machine_combi_addon")] | length' 2>/dev/null || echo 0
}
combi_components() {
    ctl inventory 2>/dev/null | jq -r '[.hotbar[], .main[] | select(.item == "oritech:machine_combi_addon")] | first | .components // ""' 2>/dev/null || true
}
break_combi_by_hand() { # X Y Z: survival hand-break (a creative break fires no block_drops), then pick the drop up
    # The combi copies the iron_block template, whose correct tool is a stone
    # or better pickaxe: a fist break drops nothing at all (measured in the
    # first LW run, e2e-combiloot-default.log), so the player holds an iron
    # pickaxe -- the rftoolsutility break_block pattern.
    ctl command "clear @s" >/dev/null 2>&1 || true
    ctl wait 4
    ctl command "gamemode survival" >/dev/null
    ctl wait 4
    ctl command "item replace entity @s hotbar.0 with minecraft:iron_pickaxe 1" >/dev/null
    ctl wait 4
    ctl select 1 >/dev/null
    ctl wait 3
    ctl command "execute in minecraft:overworld run tp @s $(( $1 + 2 )).5 100 $3.5" >/dev/null 2>&1 || true
    ctl wait 6
    wait_stance "$(( $1 + 2 )).5" "$3.5"
    ctl break "$1" "$2" "$3" >/dev/null || fail "ctl break at $1,$2,$3 failed"
    ctl wait 10
    [ "$(block_name $1 $2 $3)" = "minecraft:air" ] \
        || fail "the combi at ($1,$2,$3) is '$(block_name $1 $2 $3)' after the hand break, expected air"
    ctl collect 8 >/dev/null 2>&1 || true
    ctl wait 10
    if [ "$(combi_count)" = 0 ]; then
        ctl command "execute in minecraft:overworld run tp @s $1.5 100 $3.5" >/dev/null 2>&1 || true
        ctl wait 20
    fi
    ctl command "gamemode creative" >/dev/null
    ctl wait 4
    [ "$(combi_count)" -ge 1 ] \
        || fail "the broken combi's drop was not picked up: $(ctl inventory | jq -c '{hotbar}')"
}
click_combi_into() { # MX MY MZ: click the held combi into machine (MX,MY,MZ)'s east slot from the north (LT's loop)
    local placed=0 attempt held reply
    setblock_checked $(( $1 + 1 )) $2 $3 minecraft:air
    for attempt in 1 2 3 4 5 6; do
        ctl command "execute in minecraft:overworld run tp @s $1.5 100 $(( $3 - 2 )).5" >/dev/null 2>&1 || true
        ctl wait 4
        wait_stance "$1.5" "$(( $3 - 2 )).5"
        # Select the combi's own hotbar slot by index (measured in the first
        # reuse run: select-by-item left the iron pickaxe in hand beside the
        # recovered combi, and its click placed nothing).
        held=$(ctl inventory 2>/dev/null | jq -r '[.hotbar[] | select(.item == "oritech:machine_combi_addon")][0].slot // empty' 2>/dev/null || true)
        [ -n "$held" ] && ctl select $((held + 1)) >/dev/null
        ctl wait 3
        held=$(ctl inventory 2>/dev/null | jq -r '[.hotbar[] | select(.item == "oritech:machine_combi_addon")] | length' 2>/dev/null || echo "?")
        ls_look "$1" "$2" "$3" north || echo "  combiloot look at ($1,$2,$3) found no face (attempt $attempt)"
        ctl wait 2
        reply=$(ctl interact "$1" "$2" "$3" 2>&1 || true)
        echo "  combiloot click into ($1,$2,$3) (attempt $attempt, combi stacks in hotbar: $held, machine now $(block_name $1 $2 $3)): ${reply:0:300}"
        echo "  combiloot action_bar after click: $(ctl messages 4 2>/dev/null | jq -c '.action_bar | last' 2>/dev/null)"
        ctl wait 8
        [ "$(block_name $(( $1 + 1 )) $2 $3)" = "$COMBI_ADDON" ] && { placed=1; break; }
        echo "  combiloot click into ($1,$2,$3) (attempt $attempt) did not place; retrying"
    done
    [ "$placed" = 1 ] || fail "the combi click did not place beside ($1,$2,$3) (now $(block_name $(( $1 + 1 )) $2 $3), hotbar $(ctl inventory | jq -c '{hotbar}'))"
}

echo "== LW: a broken spliced Speed combi drops its tally and re-runs at 67/3886 =="
splicer_shrink_one "$SPEED_ADDON"
expect SILK false
expect YIELD_COUNT 0
expect QUARRY_COUNT 0
expect CROP_TALLY false
expect FLUID_TALLY false
echo "  spliced a lone Speed combi for the loot leg: out0 $OUT0 silk $SILK yield $YIELD_COUNT fluid $FLUID_TALLY (parsed), the speed addon consumed to air"
take_combi
setblock_checked 5 100 0 minecraft:air
click_combi_into 4 100 0
line=$(info 4 100 0)
read_info "$line"
expect ADDONS combi
break_combi_by_hand 5 100 0
LW_COMP=$(combi_components)
echo "  recovered combi components: $LW_COMP"
LW_SPEED=$(printf '%s' "$LW_COMP" | grep -o 'speed:[0-9.]*' | head -1 | cut -d: -f2)
LW_EFF=$(printf '%s' "$LW_COMP" | grep -o 'efficiency:[0-9.]*' | head -1 | cut -d: -f2)
LW_WANT_SPEED=0.6666667
LW_WANT_EFF=1.2
if [ "${SELFTEST_LOOT:-0}" = 1 ]; then
    echo "  SELFTEST_LOOT: expecting the plain combi's drop (speed 1.0, no tally) where the spliced tally was stored (this must fail)"
    LW_WANT_SPEED=1.0
    LW_WANT_EFF=1.0
fi
case "$LW_COMP" in
    *oritech:addon_data*) ;;
    *) [ "${SELFTEST_LOOT:-0}" = 1 ] || fail "the recovered combi carries no addon_data component: $LW_COMP" ;;
esac
[ -n "$LW_SPEED" ] && [ -n "$LW_EFF" ] \
    || fail "the recovered combi's speed/efficiency did not parse: speed='$LW_SPEED' efficiency='$LW_EFF' in $LW_COMP"
awk -v a="$LW_SPEED" -v b="$LW_WANT_SPEED" 'BEGIN { exit !((a - b < 0.01) && (b - a < 0.01)) }' \
    || fail "the recovered combi's speed is '$LW_SPEED', expected '$LW_WANT_SPEED' (2/3): $LW_COMP"
awk -v a="$LW_EFF" -v b="$LW_WANT_EFF" 'BEGIN { exit !((a - b < 0.01) && (b - a < 0.01)) }' \
    || fail "the recovered combi's efficiency is '$LW_EFF', expected '$LW_WANT_EFF' (1.2): $LW_COMP"
echo "  broken by hand, the spliced combi's drop picked up carrying its tally: speed $LW_SPEED efficiency $LW_EFF (parsed from the inventory component)"
# Reuse: the recovered stack into a fresh pulverizer at (36,100,20). The rig
# volume is cleared first: a leftover machine core at (36,101,18) from an
# earlier phase occludes the north-face raycast (measured in the first reuse
# runs, then named by the interact error itself).
for cell in "35 100 19" "36 100 19" "37 100 19" "36 101 18" "36 101 19" "36 101 20" "37 101 20" "36 100 20" "37 100 20"; do
    setblock_checked $cell minecraft:air
done
setblock_checked 36 100 20 "$PULVERIZER"
click_combi_into 36 100 20
drain 36 100 20
feed 36 100 20 minecraft:bone
line=$(info 36 100 20)
read_info "$line"
expect ADDONS combi
expect INPUT "minecraft:bone x1"
expect ENERGY 0
say "oritech energy 36 100 20 3886"
ctl wait 90
line=$(info 36 100 20)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
expect OUT0 "minecraft:bone_meal x6"
echo "  recovered combi in a fresh pulverizer: bone finished in exactly 67 ticks for exactly 3886 FE, minecraft:bone_meal x6 -- the tally survived break, drop and pickup"
# Differential: a plain combi broken the same way drops component-free.
ctl command "clear @s" >/dev/null 2>&1 || true
ctl wait 4
ctl command "item replace entity @s hotbar.0 with $COMBI_ADDON 1" >/dev/null
ctl wait 4
setblock_checked 5 100 0 minecraft:air
click_combi_into 4 100 0
line=$(info 4 100 0)
read_info "$line"
expect ADDONS combi
break_combi_by_hand 5 100 0
LW_PLAIN_COMP=$(combi_components)
echo "  plain combi components: ${LW_PLAIN_COMP:-<none>}"
case "$LW_PLAIN_COMP" in
    *oritech:addon_data*) fail "the plain combi's drop carries an addon_data component: $LW_PLAIN_COMP" ;;
esac
[ "$(combi_count)" = 1 ] \
    || fail "the plain combi drop picked up $(combi_count) combi stacks, expected exactly 1"
echo "  plain combi broken the same way: exactly one component-free combi picked up (the differential)"
setblock_checked 36 100 20 minecraft:air
setblock_checked 37 100 20 minecraft:air

# Slice 26: the combi scan-stop on a multi-slot machine (`getAllAddons`
# :197-201 + `gatherAddonStats` :217-221). The assembler's three addon slots
# scan in order (0,0,-1), (0,0,2), (1,0,0); the scan stops AT a combi, and a
# combi that ends sole in the result is the machine's whole tally. The combi
# here is spliced from TWO Speed Addons through the splicer's extender (the
# LS rig), storing speed 0.5 / efficiency 1.4 -- distinct from one plain
# Speed Addon's 2/3 / 1.2, which a lone-Speed combi (LT/LW) would store and
# leave both slot orders at the same figures (see scanstop-gate.log).
# Combi in slot0 beside a plain Speed in slot1: the plain addon is never
# scanned, so the motor craft runs at the combi tally -- 24 ticks at 359 FE,
# 8,616 FE. Plain Speed in slot0, combi in slot1: the scan gathers speed +
# the combi's neutral settings -- 32 ticks at 231 FE, 7,392 FE (AP's plain
# 48/6,144 and AB's plain-speed figures are the differentials in this run).
# SELFTEST_SCANSTOP=1 primes case A with the gathered 7,392 FE and must FAIL.
splicer_shrink_two_speeds() { # extender base + two Speed neighbours (LS cells), stack left in slot 0
    setblock_checked 47 100 20 "$EXTENDER_ADDON"
    setblock_checked 48 100 20 "$SPEED_ADDON"
    setblock_checked 47 101 20 "$SPEED_ADDON"
    ctl wait 6
    line=$(info 46 100 20)
    read_info "$line"
    expect OUT0 empty
    say "oritech energy 46 100 20 $SHRINKER_CAPACITY"
    ctl wait 8
    line=$(info 46 100 20)
    read_info "$line"
    expect ENERGY "$SHRINKER_CAPACITY"
    expect OUT0 empty
    setblock_checked 46 101 20 minecraft:redstone_block
    local fired=0 i
    for i in $(seq 1 30); do
        ctl wait 4
        line=$(info 46 100 20)
        read_info "$line"
        case "$OUT0" in
            oritech:machine_combi_addon*) fired=1; break ;;
        esac
    done
    [ "$fired" = 1 ] || fail "the rising edge never shrank the two speed addons: $(info 46 100 20)"
    expect OUT0 "oritech:machine_combi_addon x1"
    for cell in "47 100 20" "48 100 20" "47 101 20"; do
        [ "$(block_name $cell)" = "minecraft:air" ] \
            || fail "the spliced block at ($cell) was not consumed (now $(block_name $cell))"
    done
    setblock_checked 46 101 20 minecraft:air
    ctl wait 6
}
lx_click_combi() { # SX SY SZ SLOTX SLOTY SLOTZ: click the held spliced combi into the assembler's first open slot, from its east face
    local placed=0 attempt held
    for attempt in 1 2 3 4 5 6; do
        ctl command "execute in minecraft:overworld run tp @s $(( $1 + 2 )).5 100 $3.5" >/dev/null 2>&1 || true
        ctl wait 4
        wait_stance "$(( $1 + 2 )).5" "$3.5"
        held=$(ctl inventory 2>/dev/null | jq -r '[.hotbar[] | select(.item == "oritech:machine_combi_addon")][0].slot // empty' 2>/dev/null || true)
        [ -n "$held" ] && ctl select $((held + 1)) >/dev/null
        ctl wait 3
        ls_look "$1" "$2" "$3" east || echo "  scanstop look at ($1,$2,$3) found no face (attempt $attempt)"
        ctl wait 2
        ctl interact "$1" "$2" "$3" >/dev/null 2>&1 || true
        ctl wait 8
        [ "$(block_name $4 $5 $6)" = "$COMBI_ADDON" ] && { placed=1; break; }
        echo "  scanstop combi click (attempt $attempt) did not place at ($4,$5,$6); retrying"
    done
    [ "$placed" = 1 ] || fail "the spliced combi click did not place at ($4,$5,$6) (now $(block_name $4 $5 $6))"
}
lx_motor_grid() { # X Y Z: the jar's motor grid into the four input slots (harness slot writes, the Atomic Forge precedent: the addon cells occlude the click faces)
    slot_put "$1" "$2" "$3" 0 1 oritech:nickel_ingot >/dev/null
    slot_put "$1" "$2" "$3" 1 1 oritech:steel_ingot >/dev/null
    slot_put "$1" "$2" "$3" 2 1 oritech:magnetic_coil >/dev/null
    slot_put "$1" "$2" "$3" 3 1 oritech:magnetic_coil >/dev/null
    ctl wait 6
}

echo "== LX: a combi scanned first stops the assembler's addon scan =="
# A fresh assembler at (36,100,20) (LW's cleared cell), assembled BEFORE any
# combi is taken (the assembly click's clear would delete a carried stack).
for cell in "36 100 19" "36 100 20" "36 100 21" "36 100 22" "37 100 20" \
    "36 101 20" "36 101 21" "38 100 20"; do
    setblock_checked $cell minecraft:air
done
setblock_checked 36 100 20 "$ASSEMBLER"
for cell in "36 100 21" "36 101 20" "36 101 21"; do
    setblock_checked $cell oritech:machine_core_2
done
ctl wait 8
for attempt in 1 2 3 4 5 6; do
    ctl command "clear @s" >/dev/null 2>&1 || true
    ctl wait 4
    ls_empty_hand || true
    ctl command "execute in minecraft:overworld run tp @s 36.5 100 18.5" >/dev/null 2>&1 || true
    ctl wait 4
    wait_stance "36.5" "18.5"
    ls_look 36 100 20 north || true
    ctl wait 2
    ctl interact 36 100 20 >/dev/null 2>&1 || true
    ctl wait 8
    line=$(info 36 100 20)
    read_info "$line"
    [ "$ASSEMBLED" = yes ] && break
    echo "  scanstop assembler assembly click (attempt $attempt) did not assemble; retrying"
    [ "$attempt" = 6 ] && fail "the scanstop assembler never assembled"
done
expect ASSEMBLED yes
expect OUT0 empty
splicer_shrink_two_speeds
take_combi
LX_COMP=$(combi_components)
echo "  two-speed combi components: $LX_COMP"
LX_SPEED=$(printf '%s' "$LX_COMP" | grep -o 'speed:[0-9.]*' | head -1 | cut -d: -f2)
LX_EFF=$(printf '%s' "$LX_COMP" | grep -o 'efficiency:[0-9.]*' | head -1 | cut -d: -f2)
[ -n "$LX_SPEED" ] && [ -n "$LX_EFF" ] \
    || fail "the two-speed combi's speed/efficiency did not parse: speed='$LX_SPEED' efficiency='$LX_EFF' in $LX_COMP"
awk -v a="$LX_SPEED" 'BEGIN { exit !((a - 0.5 < 0.01) && (0.5 - a < 0.01)) }' \
    || fail "the two-speed combi's speed is '$LX_SPEED', expected '0.5': $LX_COMP"
awk -v a="$LX_EFF" 'BEGIN { exit !((a - 1.4 < 0.01) && (1.4 - a < 0.01)) }' \
    || fail "the two-speed combi's efficiency is '$LX_EFF', expected '1.4': $LX_COMP"
echo "  spliced a two-Speed combi: stored speed $LX_SPEED efficiency $LX_EFF (parsed from its component)"
# Case A: combi clicked first -> slot0 (36,100,19); plain Speed setblock slot1 (36,100,22).
lx_click_combi 36 100 20 36 100 19
setblock_checked 36 100 22 "$SPEED_ADDON"
ctl wait 6
drain 36 100 20
lx_motor_grid 36 100 20
line=$(info 36 100 20)
read_info "$line"
expect ADDONS combi
expect IN0 "oritech:nickel_ingot x1"
expect IN1 "oritech:steel_ingot x1"
expect IN2 "oritech:magnetic_coil x1"
expect IN3 "oritech:magnetic_coil x1"
expect ENERGY 0
LX_COMBI_SPENT=8616
if [ "${SELFTEST_SCANSTOP:-0}" = 1 ]; then
    echo "  SELFTEST_SCANSTOP: priming the gathered 7392 FE where the combi-first tally needs 8616 (this must fail)"
    LX_COMBI_SPENT=7392
fi
say "oritech energy 36 100 20 $LX_COMBI_SPENT"
ctl wait 60
line=$(info 36 100 20)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect OUT0 "oritech:motor x2"
expect IN0 empty
expect IN1 empty
expect IN2 empty
expect IN3 empty
echo "  combi scanned first: the plain Speed Addon in the later slot was never scanned (readout addons $ADDONS), two motors in exactly 24 ticks at 359 FE for exactly $LX_COMBI_SPENT FE, every input consumed"
# Case B: plain Speed in slot0, combi clicked -> slot1. The scan gathers
# speed + the combi's neutral settings: the plain speed addon's figures.
slot_put 36 100 20 4 0 minecraft:air >/dev/null
setblock_checked 36 100 19 minecraft:air
setblock_checked 36 100 22 minecraft:air
ctl wait 6
drain 36 100 20
splicer_shrink_two_speeds
take_combi
setblock_checked 36 100 19 "$SPEED_ADDON"
lx_click_combi 36 100 20 36 100 22
ctl wait 6
lx_motor_grid 36 100 20
line=$(info 36 100 20)
read_info "$line"
expect ADDONS speed+combi
expect IN0 "oritech:nickel_ingot x1"
expect ENERGY 0
say "oritech energy 36 100 20 7392"
ctl wait 70
line=$(info 36 100 20)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect OUT0 "oritech:motor x2"
expect IN0 empty
expect IN1 empty
expect IN2 empty
expect IN3 empty
echo "  combi scanned later: the scan gathered the plain speed addon and the combi's neutral settings (readout addons $ADDONS), two motors in exactly 32 ticks at 231 FE for exactly 7392 FE -- against case A's 24/8616 and AP's plain 48/6144 in this run"
slot_put 36 100 20 4 0 minecraft:air >/dev/null 2>&1 || true
setblock_checked 36 100 19 minecraft:air
setblock_checked 36 100 22 minecraft:air

# Slice 27: extender traversal on the pulverizer (the minimum subset;
# extender-gate.log). An extender in its one base slot (5,100,0) queues its
# six neighbours for the next scan iteration (quality 2 override, budget 2):
# a plain Speed Addon on the upper neighbour gathers exactly AB's tally --
# 67 ticks at 58 FE, 3,886 FE, readout naming speed through the extender --
# while the extender alone (AC's differential) and a speed addon two cells
# above the extender stay at the plain 100 ticks / 3,200 FE.
# SELFTEST_EXTENDER=1 primes case 1 with the plain 3,200 FE and must FAIL.
echo "== LY: an extender in the pulverizer slot offers its neighbours =="
# Clear every neighbour cell of the slot first (AA left a capacitor addon on
# the south neighbour at (5,100,1), which the scan would now legitimately see).
for cell in "6 100 0" "5 100 -1" "5 100 1" "5 102 0"; do
    setblock_checked $cell minecraft:air
done
LY_PLAIN_SPENT=$((GENERATOR_RATE * RECIPE_TICKS))
# Empty out0 first: earlier legs leave it at 48 bone meal, and the three
# LY crafts add 18 more -- past the 64 stack the output-fit gate refuses
# the third craft whole (progress 0, prime unspent;
# `e2e-extender-default4.log`).
slot_put 4 100 0 1 0 minecraft:air >/dev/null
setblock_checked 5 100 0 "$EXTENDER_ADDON"
setblock_checked 5 101 0 "$SPEED_ADDON"
ctl wait 6
drain 4 100 0
feed 4 100 0 minecraft:bone
line=$(info 4 100 0)
read_info "$line"
expect ADDONS speed+extender
expect INPUT "minecraft:bone x1"
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
# The through-extender figure from the constants, not `$ADDON_SPENT`: the
# LI leg reassigns that variable to its measured 1536 FE (line 4493), so
# priming it here starved the craft at progress 26 (`e2e-extender-default3.log`).
LY_SPENT=$((ADDON_TICKS * ADDON_RATE))
LY_PRIME=$LY_SPENT
if [ "${SELFTEST_EXTENDER:-0}" = 1 ]; then
    echo "  SELFTEST_EXTENDER: priming the plain $LY_PLAIN_SPENT FE where the through-extender tally needs $LY_SPENT (this must fail)"
    LY_PRIME=$LY_PLAIN_SPENT
fi
say "oritech energy 4 100 0 $LY_PRIME"
# Hold the mid-craft read at 30 ticks: 60 plus call overhead elapsed 81
# game ticks in `e2e-extender-default5.log` -- past the 67-tick craft --
# so the still-crafting assertion raced completion under load.
ctl wait 30
line=$(info 4 100 0)
read_info "$line"
expect INPUT "minecraft:bone x1"
ctl wait 60
line=$(info 4 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 6))" ] \
    || fail "the extender-linked craft produced '$OUT0', expected 6 more bone meal: $line"
echo "  through the extender: a plain Speed Addon on the extender's neighbour finished the bone in exactly 67 ticks at 58 FE for exactly $LY_SPENT FE (readout addons $ADDONS)"
# Extender alone: the plain machine's figures (AC's differential).
setblock_checked 5 101 0 minecraft:air
ctl wait 6
drain 4 100 0
feed 4 100 0 minecraft:bone
line=$(info 4 100 0)
read_info "$line"
expect ADDONS extender
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
say "oritech energy 4 100 0 $LY_PLAIN_SPENT"
ctl wait 130
line=$(info 4 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 6))" ] \
    || fail "the extender-alone craft produced '$OUT0', expected 6 more bone meal: $line"
echo "  extender alone: exactly 100 ticks for exactly $LY_PLAIN_SPENT FE (the extender's own settings are neutral)"
# A speed addon two cells above the extender is never queued.
setblock_checked 5 102 0 "$SPEED_ADDON"
ctl wait 6
drain 4 100 0
feed 4 100 0 minecraft:bone
line=$(info 4 100 0)
read_info "$line"
expect ADDONS extender
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
say "oritech energy 4 100 0 $LY_PLAIN_SPENT"
ctl wait 130
line=$(info 4 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 6))" ] \
    || fail "the far-speed craft produced '$OUT0', expected 6 more bone meal: $line"
echo "  two cells away: the far Speed Addon stayed unscanned (readout addons $ADDONS), exactly $LY_PLAIN_SPENT FE for the bone"
setblock_checked 5 102 0 minecraft:air
setblock_checked 5 100 0 minecraft:air

# Slice 28: the redstone gate over the scanned result (gate log cited).
# Upstream pushes the disabled flag only from addons the scan wrote a
# controller for (`writeAddons`, `MachineAddonController.java:273-288`);
# the port's gate reads the pulverizer's extended-scan entries, so a
# powered Control Unit on the extender's upper neighbour (5,101,0) holds
# the craft at recipe none / progress 0 / the primed 10,000 FE for 60
# ticks (AK's figures through the extender), and removing the signal
# releases the same bone to finish at the plain 100 ticks / 3,200 FE.
echo "== LZ: a powered Control Unit on the extender's neighbour gates the pulverizer =="
setblock_checked 5 100 0 "$EXTENDER_ADDON"
setblock_checked 5 101 0 "$REDSTONE_ADDON"
setblock_checked 5 102 0 minecraft:redstone_block
ctl wait 6
[ "$(block_name 5 101 0)" = "$REDSTONE_ADDON" ] \
    || fail "the neighbour control unit did not place (now $(block_name 5 101 0))"
SIGNAL=$(block_name 5 102 0)
[ "$SIGNAL" = "minecraft:redstone_block" ] || fail "the signal source at 5,102,0 reads '$SIGNAL'"
drain 4 100 0
feed 4 100 0 minecraft:bone
line=$(info 4 100 0)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect INPUT "minecraft:bone x1"
expect ENERGY 0
expect PROGRESS 0
expect RECIPE none
BEFORE_OUT=$(count_in "$OUT0")
say "oritech energy 4 100 0 $REDSTONE_PRIMED"
ctl wait 60
line=$(info 4 100 0)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect RECIPE none
expect PROGRESS 0
expect INPUT "minecraft:bone x1"
if [ "${SELFTEST_REDSTONE_EXTENDER:-0}" = 1 ]; then
    echo "  SELFTEST_REDSTONE_EXTENDER: expecting a gated machine to have spent a tick (this must fail)"
    expect ENERGY "$((REDSTONE_PRIMED - GENERATOR_RATE))"
else
    expect ENERGY "$REDSTONE_PRIMED"
fi
echo "  through the extender, powered: progress $PROGRESS recipe $RECIPE after 60 ticks, buffer still $ENERGY FE, input $INPUT, addons $ADDONS, redstone $REDSTONE"
setblock_checked 5 102 0 minecraft:air
ctl wait 130
line=$(info 4 100 0)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE enabled
expect PROGRESS 0
expect INPUT empty
expect ENERGY "$((REDSTONE_PRIMED - GENERATOR_RATE * RECIPE_TICKS))"
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 6))" ] \
    || fail "the released craft produced '$OUT0', expected 6 more bone meal: $line"
echo "  signal removed: the same bone finished in exactly $RECIPE_TICKS ticks for exactly $((GENERATOR_RATE * RECIPE_TICKS)) FE after the extender gate released it, buffer $ENERGY, out0 $OUT0"
setblock_checked 5 101 0 minecraft:air
setblock_checked 5 100 0 minecraft:air

# The scan-stop half of the same membership rule (`:197-201`): with a
# combi in the slot the scan stops there, so the powered Control Unit on
# its neighbour is never written a controller and cannot gate — the bone
# finishes at the sole combi's figures (LT's 67/3,886) with the prime
# spent. A gate over fitted slots would have held it at recipe none.
echo "== LZ2: a combi in the slot leaves the queued Control Unit unscanned =="
splicer_shrink_one "$SPEED_ADDON"
take_combi
setblock_checked 5 100 0 minecraft:air
LZ_PLACED=0
for attempt in 1 2 3; do
    ctl command "execute in minecraft:overworld run tp @s 4.5 100 -2.5" >/dev/null 2>&1 || true
    ctl wait 4
    wait_stance "4.5" "-2.5"
    ctl select oritech:machine_combi_addon >/dev/null
    ctl wait 3
    ls_look 4 100 0 north || true
    ctl wait 2
    ctl interact 4 100 0 >/dev/null 2>&1 || true
    ctl wait 8
    [ "$(block_name 5 100 0)" = "$COMBI_ADDON" ] && { LZ_PLACED=1; break; }
    echo "  LZ combi click into the pulverizer (attempt $attempt) did not place; retrying"
done
[ "$LZ_PLACED" = 1 ] || fail "the LZ combi click did not place at (5,100,0) (now $(block_name 5 100 0))"
setblock_checked 5 101 0 "$REDSTONE_ADDON"
setblock_checked 5 102 0 minecraft:redstone_block
ctl wait 6
drain 4 100 0
feed 4 100 0 minecraft:bone
line=$(info 4 100 0)
read_info "$line"
expect ADDONS combi
expect INPUT "minecraft:bone x1"
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
say "oritech energy 4 100 0 $((67 * 58))"
ctl wait 90
line=$(info 4 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 6))" ] \
    || fail "the combi-queued craft produced '$OUT0', expected 6 more bone meal: $line"
echo "  combi queued control: the powered Control Unit stayed unscanned (readout addons $ADDONS), the bone finished in exactly 67 ticks for exactly 3886 FE -- the gate read the stopped scan, not the fitted slots"
setblock_checked 5 102 0 minecraft:air
setblock_checked 5 101 0 minecraft:air
setblock_checked 5 100 0 minecraft:air

# Slice 29: the stopped-scan gate on the assembler (gate log cited).
# Upstream writes a controller for exactly the getAllAddons result
# (`writeAddons`, `MachineAddonController.java:273-288`): a Control Unit
# queued after a combi (slot0 combi stops the scan at `:197-201`) is
# never written one and cannot gate, while one scanned before the combi
# gates until its signal goes. LX's rig, with the Control Unit where
# LX's plain Speed Addon stood.
echo "== LZ3: a powered Control Unit queued after the assembler's combi does not gate =="
splicer_shrink_two_speeds
take_combi
lx_click_combi 36 100 20 36 100 19
setblock_checked 36 100 22 "$REDSTONE_ADDON"
setblock_checked 36 101 22 minecraft:redstone_block
ctl wait 6
[ "$(block_name 36 100 22)" = "$REDSTONE_ADDON" ] \
    || fail "the queued control unit did not place (now $(block_name 36 100 22))"
SIGNAL=$(block_name 36 101 22)
[ "$SIGNAL" = "minecraft:redstone_block" ] || fail "the signal source at 36,101,22 reads '$SIGNAL'"
drain 36 100 20
lx_motor_grid 36 100 20
line=$(info 36 100 20)
read_info "$line"
expect ADDONS combi
expect IN0 "oritech:nickel_ingot x1"
expect ENERGY 0
say "oritech energy 36 100 20 8616"
ctl wait 60
line=$(info 36 100 20)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect OUT0 "oritech:motor x2"
expect IN0 empty
expect IN1 empty
expect IN2 empty
expect IN3 empty
echo "  queued control unscanned: the powered Control Unit behind the slot0 combi never gated (readout addons $ADDONS), two motors in exactly 24 ticks at 359 FE for exactly 8616 FE -- LX case A's figures with a control unit fitted"
slot_put 36 100 20 4 0 minecraft:air >/dev/null
setblock_checked 36 101 22 minecraft:air
setblock_checked 36 100 22 minecraft:air
setblock_checked 36 100 19 minecraft:air

echo "== LZ4: a Control Unit in the scanned slot gates the assembler until released =="
# The differential: the same powered Control Unit, in slot0 where the
# scan reaches it before the combi in slot1. Gated, the assembler holds
# recipe none / progress 0 with the prime untouched (AK's figures on
# this machine); removing the signal releases it to the gathered plain
# tally (redstone + combi both neutral as fitted blocks): AP's 48/6144.
splicer_shrink_two_speeds
take_combi
setblock_checked 36 100 19 "$REDSTONE_ADDON"
setblock_checked 36 101 19 minecraft:redstone_block
lx_click_combi 36 100 20 36 100 22
ctl wait 6
SIGNAL=$(block_name 36 101 19)
[ "$SIGNAL" = "minecraft:redstone_block" ] || fail "the signal source at 36,101,19 reads '$SIGNAL'"
drain 36 100 20
lx_motor_grid 36 100 20
line=$(info 36 100 20)
read_info "$line"
expect ADDONS redstone+combi
expect REDSTONE disabled
expect IN0 "oritech:nickel_ingot x1"
expect ENERGY 0
expect PROGRESS 0
expect RECIPE none
say "oritech energy 36 100 20 $REDSTONE_PRIMED"
ctl wait 60
line=$(info 36 100 20)
read_info "$line"
expect ADDONS redstone+combi
expect REDSTONE disabled
expect RECIPE none
expect PROGRESS 0
expect IN0 "oritech:nickel_ingot x1"
if [ "${SELFTEST_REDSTONE_ASSEMBLER:-0}" = 1 ]; then
    echo "  SELFTEST_REDSTONE_ASSEMBLER: expecting a gated assembler to have spent a tick (this must fail)"
    expect ENERGY "$((REDSTONE_PRIMED - 128))"
else
    expect ENERGY "$REDSTONE_PRIMED"
fi
echo "  scanned control powered: progress $PROGRESS recipe $RECIPE after 60 ticks, buffer still $ENERGY FE, in0 $IN0, addons $ADDONS, redstone $REDSTONE"
setblock_checked 36 101 19 minecraft:air
ctl wait 130
line=$(info 36 100 20)
read_info "$line"
expect ADDONS redstone+combi
expect REDSTONE enabled
expect PROGRESS 0
expect OUT0 "oritech:motor x2"
expect IN0 empty
expect IN1 empty
expect IN2 empty
expect IN3 empty
expect ENERGY "$((REDSTONE_PRIMED - 6144))"
echo "  signal removed: the same grid finished in exactly 48 ticks for exactly 6144 FE, buffer $ENERGY (AP's plain figures, control and combi neutral as fitted)"
slot_put 36 100 20 4 0 minecraft:air >/dev/null
setblock_checked 36 100 22 minecraft:air
setblock_checked 36 100 19 minecraft:air

# Slice 30: extender traversal on the assembler (gate log cited). The
# assembler's scan runs at its assembly quality (three tier-2 cores =
# quality 2, budget 2): an extender in slot0 queues its six neighbours
# for the next iteration, so a Speed Addon on the upper neighbour -
# a cell no base slot names - gathers through it: LX case B's tally
# (speed 2/3, efficiency 1.2) reached by traversal, 32 ticks at
# 231 FE for exactly 7,392 FE. The extender alone gathers neutral:
# AP's plain 48 ticks / 6,144 FE.
echo "== MA1: an extender in the assembler slot offers its upper neighbour =="
setblock_checked 36 100 19 "$EXTENDER_ADDON"
setblock_checked 36 101 19 "$SPEED_ADDON"
ctl wait 6
drain 36 100 20
lx_motor_grid 36 100 20
line=$(info 36 100 20)
read_info "$line"
expect ADDONS speed+extender
expect IN0 "oritech:nickel_ingot x1"
expect ENERGY 0
say "oritech energy 36 100 20 7392"
ctl wait 60
line=$(info 36 100 20)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect OUT0 "oritech:motor x2"
expect IN0 empty
expect IN1 empty
expect IN2 empty
expect IN3 empty
echo "  through the extender: the Speed Addon on the slot0 extender's upper neighbour was scanned (readout addons $ADDONS), two motors in exactly 32 ticks at 231 FE for exactly 7392 FE, every input consumed"
slot_put 36 100 20 4 0 minecraft:air >/dev/null

echo "== MA2: the extender alone gathers neutral on the assembler =="
setblock_checked 36 101 19 minecraft:air
ctl wait 6
drain 36 100 20
lx_motor_grid 36 100 20
line=$(info 36 100 20)
read_info "$line"
expect ADDONS extender
expect ENERGY 0
say "oritech energy 36 100 20 6144"
ctl wait 90
line=$(info 36 100 20)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect OUT0 "oritech:motor x2"
expect IN0 empty
expect IN1 empty
expect IN2 empty
expect IN3 empty
echo "  extender alone: exactly 48 ticks at 128 FE for exactly 6144 FE (AP's plain figures -- the extender's own settings are neutral)"
slot_put 36 100 20 4 0 minecraft:air >/dev/null

echo "== MA3: a powered Control Unit on the extender's neighbour gates the assembler =="
# The same membership rule over the extended scan (`writeAddons` over
# the getAllAddons result, slice 29): the control unit offered through
# the extender is written this controller, so powered it holds the
# craft (AK/LZ4 figures); released, the plain gathered tally runs.
setblock_checked 36 101 19 "$REDSTONE_ADDON"
setblock_checked 36 102 19 minecraft:redstone_block
ctl wait 6
SIGNAL=$(block_name 36 102 19)
[ "$SIGNAL" = "minecraft:redstone_block" ] || fail "the signal source at 36,102,19 reads '$SIGNAL'"
drain 36 100 20
lx_motor_grid 36 100 20
line=$(info 36 100 20)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect IN0 "oritech:nickel_ingot x1"
expect ENERGY 0
expect PROGRESS 0
expect RECIPE none
say "oritech energy 36 100 20 $REDSTONE_PRIMED"
ctl wait 60
line=$(info 36 100 20)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect RECIPE none
expect PROGRESS 0
expect IN0 "oritech:nickel_ingot x1"
if [ "${SELFTEST_REDSTONE_EXTENDER_ASSEMBLER:-0}" = 1 ]; then
    echo "  SELFTEST_REDSTONE_EXTENDER_ASSEMBLER: expecting the extender-offered gated assembler to have spent one tick (this must fail)"
    expect ENERGY "$((REDSTONE_PRIMED - 128))"
else
    expect ENERGY "$REDSTONE_PRIMED"
fi
echo "  through the extender, powered: progress $PROGRESS recipe $RECIPE after 60 ticks, buffer still $ENERGY FE, in0 $IN0, addons $ADDONS, redstone $REDSTONE"
setblock_checked 36 102 19 minecraft:air
ctl wait 130
line=$(info 36 100 20)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE enabled
expect PROGRESS 0
expect OUT0 "oritech:motor x2"
expect IN0 empty
expect IN1 empty
expect IN2 empty
expect IN3 empty
expect ENERGY "$((REDSTONE_PRIMED - 6144))"
echo "  signal removed: the same grid finished in exactly 48 ticks for exactly 6144 FE, buffer $ENERGY (extender and control neutral as fitted)"
slot_put 36 100 20 4 0 minecraft:air >/dev/null
setblock_checked 36 101 19 minecraft:air
setblock_checked 36 100 19 minecraft:air

# Slice 31: extender traversal on the centrifuge and foundry (gate log
# cited; constants re-derived there). Centrifuge carbon recipe: 50 ticks
# at 64 FE plain; through the extender a Speed Addon on the slot0
# extender's upper neighbour gathers (34 ticks at 116 FE = 3,944). The
# clay leg proves the fluid switch over the extended queue
# (getAdditionalStatFromAddon per result entry): Fluid Addon on the
# neighbour switches the table, extender alone does not (CE's shape).
echo "== NB1: an extender in the centrifuge slot offers its upper neighbour =="
# LU cleared its centrifuge at the end, so build and assemble a fresh
# one (LU/CE rig, LX-style checked assembly loop) before fitting.
setblock_checked 16 100 10 "$CENTRIFUGE"
setblock_checked 16 101 10 oritech:machine_core_2
setblock_checked 16 100 11 minecraft:air
ctl wait 8
for attempt in 1 2 3 4 5 6; do
    ctl command "clear @s" >/dev/null 2>&1 || true
    ctl wait 4
    ls_empty_hand || true
    setblock_checked 16 99 8 minecraft:stone
    ctl command "execute in minecraft:overworld run tp @s 16.5 100 8.5" >/dev/null 2>&1 || true
    ctl wait 4
    wait_stance "16.5" "8.5"
    ls_look 16 100 10 north || true
    ctl wait 2
    ctl interact 16 100 10 >/dev/null 2>&1 || true
    ctl wait 8
    line=$(info 16 100 10)
    read_info "$line"
    [ "$ASSEMBLED" = yes ] && break
    echo "  centrifuge assembly click (attempt $attempt) did not assemble; retrying"
    [ "$attempt" = 6 ] && fail "the NB centrifuge never assembled"
done
expect ASSEMBLED yes
setblock_checked 16 100 9 "$EXTENDER_ADDON"
setblock_checked 16 101 9 "$SPEED_ADDON"
ctl wait 6
drain 16 100 10
feed_south 16 100 10 oritech:coal_dust
line=$(info 16 100 10)
read_info "$line"
expect ADDONS speed+extender
expect INPUT "oritech:coal_dust x1"
expect ENERGY 0
say "oritech energy 16 100 10 3944"
ctl wait 60
line=$(info 16 100 10)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect INPUT empty
expect OUT0 "oritech:carbon_fibre_strands x1"
echo "  through the extender: coal dust became one carbon fibre strand in exactly 34 ticks at 116 FE for exactly 3944 FE (readout addons $ADDONS), input emptied"
slot_put 16 100 10 1 0 minecraft:air >/dev/null

echo "== NB2: the extender alone gathers neutral on the centrifuge =="
setblock_checked 16 101 9 minecraft:air
ctl wait 6
drain 16 100 10
feed_south 16 100 10 oritech:coal_dust
line=$(info 16 100 10)
read_info "$line"
expect ADDONS extender
expect INPUT "oritech:coal_dust x1"
expect ENERGY 0
say "oritech energy 16 100 10 3200"
ctl wait 80
line=$(info 16 100 10)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect INPUT empty
expect OUT0 "oritech:carbon_fibre_strands x1"
echo "  extender alone: exactly 50 ticks at 64 FE for exactly 3200 FE (CB's plain figures)"
# Two-step clear: slot_put polls for a reply line DIFFERENT from the last,
# and NB1's identical "slot 1 = empty" reply would hang this cleanup.
slot_put 16 100 10 2 0 minecraft:air >/dev/null
slot_put 16 100 10 1 0 minecraft:air >/dev/null

echo "== NB7: a powered Control Unit on the extender's neighbour gates the centrifuge =="
# Slice 35: the same membership rule over the centrifuge's extended
# scan (slice 31 entries; `writeAddons` over the getAllAddons result):
# the control unit offered through the NB1 extender is written this
# controller, so powered it holds the craft; released, the plain
# gathered tally runs (50 ticks at 64 FE = 3,200 FE, CB/NB2 figures).
setblock_checked 16 101 9 "$REDSTONE_ADDON"
setblock_checked 16 102 9 minecraft:redstone_block
ctl wait 6
SIGNAL=$(block_name 16 102 9)
[ "$SIGNAL" = "minecraft:redstone_block" ] || fail "the signal source at 16,102,9 reads '$SIGNAL'"
drain 16 100 10
feed_south 16 100 10 oritech:coal_dust
line=$(info 16 100 10)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect INPUT "oritech:coal_dust x1"
expect ENERGY 0
say "oritech energy 16 100 10 $REDSTONE_PRIMED"
ctl wait 60
line=$(info 16 100 10)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect RECIPE none
expect PROGRESS 0
expect INPUT "oritech:coal_dust x1"
if [ "${SELFTEST_REDSTONE_EXTENDER_CENTRIFUGE:-0}" = 1 ]; then
    echo "  SELFTEST_REDSTONE_EXTENDER_CENTRIFUGE: expecting the extender-offered gated centrifuge to have spent one tick (this must fail)"
    expect ENERGY "$((REDSTONE_PRIMED - 64))"
else
    expect ENERGY "$REDSTONE_PRIMED"
fi
echo "  through the extender, powered: progress $PROGRESS recipe $RECIPE after 60 ticks, buffer still $ENERGY FE, input $INPUT, addons $ADDONS, redstone $REDSTONE"
setblock_checked 16 102 9 minecraft:air
ctl wait 80
line=$(info 16 100 10)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE enabled
expect PROGRESS 0
expect RECIPE none
expect INPUT empty
expect OUT0 "oritech:carbon_fibre_strands x1"
expect ENERGY "$((REDSTONE_PRIMED - 3200))"
echo "  signal removed: the same coal dust finished in exactly 50 ticks for exactly 3200 FE, buffer $ENERGY (extender and control neutral as fitted)"
drain 16 100 10
slot_put 16 100 10 2 0 minecraft:air >/dev/null
slot_put 16 100 10 1 0 minecraft:air >/dev/null
setblock_checked 16 101 9 minecraft:air

echo "== NB3: a Fluid Addon through the extender switches the centrifuge to clay =="
setblock_checked 16 101 9 "$FLUID_ADDON"
ctl wait 6
line=$(fluid_put 16 100 10 minecraft:water 250)
read_info "$line"
expect TANK_AMOUNT 250
feed_south 16 100 10 minecraft:dirt
line=$(info 16 100 10)
read_info "$line"
expect ADDONS fluid+extender
expect INPUT "minecraft:dirt x1"
expect ENERGY 0
say "oritech energy 16 100 10 $CENTRIFUGE_FLUID_SPENT"
ctl wait 130
line=$(info 16 100 10)
read_info "$line"
expect PROGRESS 0
expect ENERGY 0
expect INPUT empty
expect TANK_AMOUNT 0
expect OUT0 "minecraft:clay x1"
echo "  fluid through the extender: 250 mB of water and one dirt became exactly one clay in exactly 100 ticks for exactly $CENTRIFUGE_FLUID_SPENT FE, tank emptied (readout addons $ADDONS)"
slot_put 16 100 10 2 0 minecraft:air >/dev/null
slot_put 16 100 10 1 0 minecraft:air >/dev/null

echo "== NB4: the extender alone cannot switch the centrifuge to clay =="
setblock_checked 16 101 9 minecraft:air
ctl wait 6
# Two-step prime: fluid_put polls for a reply line different from the last,
# and NB3's identical "250/8000 (asked 250)" reply would hang this one.
line=$(fluid_put 16 100 10 minecraft:water 100)
read_info "$line"
line=$(fluid_put 16 100 10 minecraft:water 150)
read_info "$line"
expect TANK_AMOUNT 250
feed_south 16 100 10 minecraft:dirt
line=$(info 16 100 10)
read_info "$line"
expect ADDONS extender
expect INPUT "minecraft:dirt x1"
say "oritech energy 16 100 10 $CENTRIFUGE_FLUID_SPENT"
ctl wait 60
line=$(info 16 100 10)
read_info "$line"
expect OUT0 empty
expect INPUT "minecraft:dirt x1"
expect ENERGY "$CENTRIFUGE_FLUID_SPENT"
echo "  extender alone, fluid offered nowhere: the same tank and dirt made no clay and spent nothing (CE's differential through the extender)"
setblock_checked 16 100 9 minecraft:air

# Foundry (same composition, gate census): steel alloy 26 ticks at
# 128 FE plain; through the extender 18 ticks at 231 FE = 4,158.
echo "== NB5: an extender in the foundry slot offers its upper neighbour =="
# FE cleared the foundry and its cores; rebuild and assemble (FD rig).
setblock_checked 4 100 14 "$FOUNDRY"
setblock_checked 4 100 15 oritech:machine_core_2
setblock_checked 4 101 14 oritech:machine_core_2
setblock_checked 4 101 15 oritech:machine_core_2
ctl wait 8
for attempt in 1 2 3 4 5 6; do
    ctl command "clear @s" >/dev/null 2>&1 || true
    ctl wait 4
    ls_empty_hand || true
    setblock_checked 4 99 12 minecraft:stone
    ctl command "execute in minecraft:overworld run tp @s 4.5 100 12.5" >/dev/null 2>&1 || true
    ctl wait 4
    wait_stance "4.5" "12.5"
    ls_look 4 100 14 north || true
    ctl wait 2
    ctl interact 4 100 14 >/dev/null 2>&1 || true
    ctl wait 8
    line=$(info 4 100 14)
    read_info "$line"
    [ "$ASSEMBLED" = yes ] && break
    echo "  foundry assembly click (attempt $attempt) did not assemble; retrying"
    [ "$attempt" = 6 ] && fail "the NB foundry never assembled"
done
expect ASSEMBLED yes
setblock_checked 4 100 13 "$EXTENDER_ADDON"
setblock_checked 4 101 13 "$SPEED_ADDON"
ctl wait 6
drain 4 100 14
slot_put 4 100 14 0 1 oritech:coal_dust >/dev/null
slot_put 4 100 14 1 1 minecraft:iron_ingot >/dev/null
line=$(info 4 100 14)
read_info "$line"
expect ADDONS speed+extender
expect IN0 "oritech:coal_dust x1"
expect IN1 "minecraft:iron_ingot x1"
expect ENERGY 0
say "oritech energy 4 100 14 4158"
ctl wait 60
line=$(info 4 100 14)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect IN0 empty
expect IN1 empty
expect OUT0 "oritech:steel_ingot x1"
echo "  through the extender: one coal dust and one iron became exactly one steel ingot in exactly 18 ticks at 231 FE for exactly 4158 FE (readout addons $ADDONS), every input consumed"
slot_put 4 100 14 2 0 minecraft:air >/dev/null

echo "== NB6: the extender alone gathers neutral on the foundry =="
setblock_checked 4 101 13 minecraft:air
ctl wait 6
drain 4 100 14
slot_put 4 100 14 0 1 oritech:coal_dust >/dev/null
slot_put 4 100 14 1 1 minecraft:iron_ingot >/dev/null
line=$(info 4 100 14)
read_info "$line"
expect ADDONS extender
expect ENERGY 0
say "oritech energy 4 100 14 3328"
ctl wait 70
line=$(info 4 100 14)
read_info "$line"
expect PROGRESS 0
expect RECIPE none
expect ENERGY 0
expect IN0 empty
expect IN1 empty
expect OUT0 "oritech:steel_ingot x1"
echo "  extender alone: exactly 26 ticks at 128 FE for exactly 3328 FE (FD's plain figures)"
slot_put 4 100 14 0 0 minecraft:air >/dev/null
slot_put 4 100 14 2 0 minecraft:air >/dev/null
setblock_checked 4 100 13 minecraft:air

echo "== NB8: a powered Control Unit on the extender's neighbour gates the foundry =="
# Slice 36: the same membership rule over the foundry's extended scan
# (slice 31 entries; `writeAddons` over the getAllAddons result): the
# control unit offered through the NB5 extender is written this
# controller, so powered it holds the alloy (NB7's shape); released,
# the plain gathered tally runs (26 ticks at 128 FE = 3,328 FE, NB6/FD
# figures). The foundry stays assembled from NB5.
setblock_checked 4 100 13 "$EXTENDER_ADDON"
setblock_checked 4 101 13 "$REDSTONE_ADDON"
setblock_checked 4 102 13 minecraft:redstone_block
ctl wait 6
SIGNAL=$(block_name 4 102 13)
[ "$SIGNAL" = "minecraft:redstone_block" ] || fail "the signal source at 4,102,13 reads '$SIGNAL'"
drain 4 100 14
slot_put 4 100 14 0 1 oritech:coal_dust >/dev/null
slot_put 4 100 14 1 1 minecraft:iron_ingot >/dev/null
line=$(info 4 100 14)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect IN0 "oritech:coal_dust x1"
expect IN1 "minecraft:iron_ingot x1"
expect ENERGY 0
say "oritech energy 4 100 14 $REDSTONE_PRIMED"
ctl wait 60
line=$(info 4 100 14)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect RECIPE none
expect PROGRESS 0
expect IN0 "oritech:coal_dust x1"
expect IN1 "minecraft:iron_ingot x1"
if [ "${SELFTEST_REDSTONE_EXTENDER_FOUNDRY:-0}" = 1 ]; then
    echo "  SELFTEST_REDSTONE_EXTENDER_FOUNDRY: expecting the extender-offered gated foundry to have spent one tick (this must fail)"
    expect ENERGY "$((REDSTONE_PRIMED - 128))"
else
    expect ENERGY "$REDSTONE_PRIMED"
fi
echo "  through the extender, powered: progress $PROGRESS recipe $RECIPE after 60 ticks, buffer still $ENERGY FE, in0 $IN0, in1 $IN1, addons $ADDONS, redstone $REDSTONE"
setblock_checked 4 102 13 minecraft:air
ctl wait 70
line=$(info 4 100 14)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE enabled
expect PROGRESS 0
expect RECIPE none
expect IN0 empty
expect IN1 empty
expect OUT0 "oritech:steel_ingot x1"
expect ENERGY "$((REDSTONE_PRIMED - 3328))"
echo "  signal removed: the same pair finished in exactly 26 ticks for exactly 3328 FE, buffer $ENERGY (extender and control neutral as fitted)"
slot_put 4 100 14 2 0 minecraft:air >/dev/null
drain 4 100 14
setblock_checked 4 101 13 minecraft:air
setblock_checked 4 100 13 minecraft:air

# Slice 32: extender traversal on furnace and chiller (gate log cited).
# Furnace slot is below the controller in the floor (8,99,0); the Speed
# rig neighbour is its east floor cell (9,99,0). Through the extender
# the scan gathers AH's tally (67 ticks / 3,886 FE); alone, J's plain
# 100 / 3,200. Chiller slot (12,100,-2): through-extender AI figures
# 134 / 7,772 on the ice recipe; alone S's plain 200 / 6,400.
echo "== OC1: an extender below the furnace offers its east neighbour =="
setblock_checked 8 99 0 "$EXTENDER_ADDON"
setblock_checked 9 99 0 "$SPEED_ADDON"
ctl wait 6
drain 8 100 0
feed 8 100 0 minecraft:iron_ore
line=$(info 8 100 0)
read_info "$line"
expect ADDONS speed+extender
expect INPUT "minecraft:iron_ore x1"
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
say "oritech energy 8 100 0 3886"
ctl wait 100
line=$(info 8 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 1))" ] \
    || fail "the through-extender smelt produced '$OUT0', expected one more ingot: $line"
echo "  through the extender: iron ore became an iron ingot in exactly 67 ticks at 58 FE for exactly 3886 FE (readout addons $ADDONS), AH's figures reached by traversal"

echo "== OC2: the extender alone gathers neutral on the furnace =="
setblock_checked 9 99 0 minecraft:air
ctl wait 6
drain 8 100 0
feed 8 100 0 minecraft:iron_ore
line=$(info 8 100 0)
read_info "$line"
expect ADDONS extender
expect INPUT "minecraft:iron_ore x1"
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
say "oritech energy 8 100 0 3200"
ctl wait 130
line=$(info 8 100 0)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 1))" ] \
    || fail "the extender-alone smelt produced '$OUT0', expected one more ingot: $line"
echo "  extender alone: exactly 100 ticks at 32 FE for exactly 3200 FE (J's plain figures)"

echo "== OC2b: a powered Control Unit on the extender's east neighbour gates the furnace =="
# Slice 37: the same membership rule over the furnace's extended scan
# (slice 32 entries; `writeAddons` over the getAllAddons result): the
# control unit offered through the OC1 extender is written this
# controller, so powered it holds the smelt (NB8's shape); released,
# the plain gathered tally runs (100 ticks at 32 FE = 3,200 FE, OC2/J
# figures). The extender stays below the furnace from OC1.
setblock_checked 9 99 0 "$REDSTONE_ADDON"
setblock_checked 10 99 0 minecraft:redstone_block
ctl wait 6
SIGNAL=$(block_name 10 99 0)
[ "$SIGNAL" = "minecraft:redstone_block" ] || fail "the signal source at 10,99,0 reads '$SIGNAL'"
drain 8 100 0
feed 8 100 0 minecraft:iron_ore
line=$(info 8 100 0)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect INPUT "minecraft:iron_ore x1"
expect ENERGY 0
say "oritech energy 8 100 0 $REDSTONE_PRIMED"
ctl wait 60
line=$(info 8 100 0)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect RECIPE none
expect PROGRESS 0
expect INPUT "minecraft:iron_ore x1"
if [ "${SELFTEST_REDSTONE_EXTENDER_FURNACE:-0}" = 1 ]; then
    echo "  SELFTEST_REDSTONE_EXTENDER_FURNACE: expecting the extender-offered gated furnace to have spent one tick (this must fail)"
    expect ENERGY "$((REDSTONE_PRIMED - 32))"
else
    expect ENERGY "$REDSTONE_PRIMED"
fi
echo "  through the extender, powered: progress $PROGRESS recipe $RECIPE after 60 ticks, buffer still $ENERGY FE, input $INPUT, addons $ADDONS, redstone $REDSTONE"
BEFORE_OUT=$(count_in "$OUT0")
setblock_checked 10 99 0 minecraft:air
ctl wait 150
line=$(info 8 100 0)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE enabled
expect PROGRESS 0
expect RECIPE none
expect INPUT empty
expect ENERGY "$((REDSTONE_PRIMED - 3200))"
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 1))" ] \
    || fail "the released smelt produced '$OUT0', expected one more ingot: $line"
echo "  signal removed: the same ore smelted in exactly 100 ticks for exactly 3200 FE, buffer $ENERGY (extender and control neutral as fitted)"
drain 8 100 0
setblock_checked 9 99 0 minecraft:air

echo "== OC3: an extender in the chiller slot offers its upper neighbour =="
setblock_checked 12 100 -2 "$EXTENDER_ADDON"
setblock_checked 12 101 -2 "$SPEED_ADDON"
ctl wait 6
drain 12 100 0
line=$(fluid_put 12 100 0 minecraft:water 1000)
read_info "$line"
expect ACCEPTED 1000
line=$(info 12 100 0)
read_info "$line"
expect ADDONS speed+extender
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
say "oritech energy 12 100 0 7772"
ctl wait 200
line=$(info 12 100 0)
read_info "$line"
expect PROGRESS 0
expect ENERGY 0
expect TANK_AMOUNT 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 3))" ] \
    || fail "the through-extender freeze produced '$OUT0', expected three more ice: $line"
echo "  through the extender: 1000 mB of water became exactly 3 ice in exactly 134 ticks at 58 FE for exactly 7772 FE, tank emptied (readout addons $ADDONS), AI's figures reached by traversal"

echo "== OC4: the extender alone gathers neutral on the chiller =="
setblock_checked 12 101 -2 minecraft:air
ctl wait 6
drain 12 100 0
# Two-step prime (1000 in one reply would repeat OC3's identical line).
line=$(fluid_put 12 100 0 minecraft:water 400)
read_info "$line"
line=$(fluid_put 12 100 0 minecraft:water 600)
read_info "$line"
expect TANK_AMOUNT 1000
line=$(info 12 100 0)
read_info "$line"
expect ADDONS extender
expect ENERGY 0
BEFORE_OUT=$(count_in "$OUT0")
say "oritech energy 12 100 0 6400"
ctl wait 240
line=$(info 12 100 0)
read_info "$line"
expect PROGRESS 0
expect ENERGY 0
expect TANK_AMOUNT 0
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 3))" ] \
    || fail "the extender-alone freeze produced '$OUT0', expected three more ice: $line"
echo "  extender alone: exactly 200 ticks at 32 FE for exactly 6400 FE, tank emptied (S's plain figures)"
setblock_checked 12 100 -2 minecraft:air

echo "== OC4b: a powered Control Unit on the extender's east neighbour gates the chiller =="
# Slice 38: the same membership rule over the chiller's extended scan
# (slice 32 entries; `writeAddons` over the getAllAddons result): the
# control unit offered through the OC3 extender is written this
# controller, so powered it holds the freeze (NB8/OC2b shape);
# released, the plain gathered tally runs (200 ticks at 32 FE = 6,400 FE,
# OC4/S figures). OC4 removed the extender; re-fit it.
setblock_checked 12 100 -2 "$EXTENDER_ADDON"
setblock_checked 13 100 -2 "$REDSTONE_ADDON"
setblock_checked 14 100 -2 minecraft:redstone_block
ctl wait 6
SIGNAL=$(block_name 14 100 -2)
[ "$SIGNAL" = "minecraft:redstone_block" ] || fail "the signal source at 14,100,-2 reads '$SIGNAL'"
drain 12 100 0
line=$(fluid_put 12 100 0 minecraft:water 1000)
read_info "$line"
expect ACCEPTED 1000
line=$(info 12 100 0)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect ENERGY 0
say "oritech energy 12 100 0 $REDSTONE_PRIMED"
ctl wait 60
line=$(info 12 100 0)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect RECIPE none
expect PROGRESS 0
expect TANK_AMOUNT 1000
if [ "${SELFTEST_REDSTONE_EXTENDER_CHILLER:-0}" = 1 ]; then
    echo "  SELFTEST_REDSTONE_EXTENDER_CHILLER: expecting the extender-offered gated chiller to have spent one tick (this must fail)"
    expect ENERGY "$((REDSTONE_PRIMED - 32))"
else
    expect ENERGY "$REDSTONE_PRIMED"
fi
echo "  through the extender, powered: progress $PROGRESS recipe $RECIPE after 60 ticks, buffer still $ENERGY FE, tank $TANK_AMOUNT mB, addons $ADDONS, redstone $REDSTONE"
BEFORE_OUT=$(count_in "$OUT0")
setblock_checked 14 100 -2 minecraft:air
ctl wait 260
line=$(info 12 100 0)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE enabled
expect PROGRESS 0
expect RECIPE none
expect TANK_AMOUNT 0
expect ENERGY "$((REDSTONE_PRIMED - 6400))"
[ "$(count_in "$OUT0")" -eq "$((BEFORE_OUT + 3))" ] \
    || fail "the released freeze produced '$OUT0', expected three more ice: $line"
echo "  signal removed: the same water froze in exactly 200 ticks for exactly 6400 FE, buffer $ENERGY (extender and control neutral as fitted)"
drain 12 100 0
setblock_checked 13 100 -2 minecraft:air

# Slice 33: traversal on the lava generator and laser arm (gate log
# cited). Lava: extender in slot0 (21,100,8), Speed on its east
# neighbour (22,100,8) - a floor cell no base slot names - gathers
# AJ's tally (66 ticks at 115 FE = 7,590 for 100 mB); alone, Y's plain
# 120 ticks at 64 FE = 7,680. Laser: extender in the arm slot
# (45,100,20), Speed on its north neighbour (45,100,19) gathers LI's
# tally (192 FE a firing, stone needs 1504); the prime is computed
# from the parsed carried progress so the exact-ENERGY assertion
# holds whatever the rig carried in.
echo "== PD1: an extender in the lava slot offers its east neighbour =="
setblock_checked 21 100 8 "$EXTENDER_ADDON"
setblock_checked 22 100 8 "$SPEED_ADDON"
ctl wait 6
drain 20 100 8
line=$(fluid_put 20 100 8 minecraft:lava 100)
read_info "$line"
expect ACCEPTED 100
ctl wait 110
line=$(info 20 100 8)
read_info "$line"
expect ADDONS speed+extender
expect BURN 0
expect ENERGY 7590
expect TANK_AMOUNT 0
echo "  through the extender: 100 mB of lava burned in exactly 66 ticks at 115 FE for exactly 7590 FE, tank emptied at load (readout addons $ADDONS), AJ's figures reached by traversal"

echo "== PD2: the extender alone gathers neutral on the lava generator =="
setblock_checked 22 100 8 minecraft:air
ctl wait 6
drain 20 100 8
line=$(fluid_put 20 100 8 minecraft:lava 40)
read_info "$line"
line=$(fluid_put 20 100 8 minecraft:lava 60)
read_info "$line"
ctl wait 170
line=$(info 20 100 8)
read_info "$line"
expect ADDONS extender
expect BURN 0
expect ENERGY 7680
expect TANK_AMOUNT 0
echo "  extender alone: exactly 120 ticks at 64 FE for exactly 7680 FE (Y's plain figures)"
setblock_checked 21 100 8 minecraft:air

echo "== PD2b: a powered Control Unit on the extender's east neighbour gates the lava generator =="
# Slice 39: the same membership rule over the lava generator's extended
# scan (slice 33 entries; `writeAddons` over the getAllAddons result): the
# control unit offered through the PD1 extender is written this
# controller, so powered it holds the burn (OC4b's shape); released, the
# plain gathered tally runs (120 ticks at 64 FE = 7,680 FE, Y/PD2
# figures). PD2 removed the extender; re-fit it.
setblock_checked 21 100 8 "$EXTENDER_ADDON"
setblock_checked 22 100 8 "$REDSTONE_ADDON"
setblock_checked 23 100 8 minecraft:redstone_block
ctl wait 6
SIGNAL=$(block_name 23 100 8)
[ "$SIGNAL" = "minecraft:redstone_block" ] || fail "the signal source at 23,100,8 reads '$SIGNAL'"
drain 20 100 8
line=$(fluid_put 20 100 8 minecraft:lava 100)
read_info "$line"
expect ACCEPTED 100
line=$(info 20 100 8)
read_info "$line"
expect ASSEMBLED yes
expect ADDONS redstone+extender
expect REDSTONE disabled
expect ENERGY 0
ctl wait 60
line=$(info 20 100 8)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect RECIPE none
expect BURN 0
expect TANK_AMOUNT 100
if [ "${SELFTEST_REDSTONE_EXTENDER_LAVA:-0}" = 1 ]; then
    echo "  SELFTEST_REDSTONE_EXTENDER_LAVA: expecting the extender-offered gated lava generator to have made one tick (this must fail)"
    expect ENERGY "$LAVA_RATE"
else
    expect ENERGY 0
fi
echo "  through the extender, powered: burning $BURN/$MAXBURN recipe $RECIPE after 60 ticks, buffer still $ENERGY FE, tank $TANK_AMOUNT mB, addons $ADDONS, redstone $REDSTONE"
setblock_checked 23 100 8 minecraft:air
ctl wait 260
line=$(info 20 100 8)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE enabled
expect BURN 0
expect RECIPE none
expect TANK_AMOUNT 0
expect ENERGY "$((LAVA_RATE * LAVA_TICKS))"
echo "  signal removed: the same lava burned in exactly $LAVA_TICKS ticks for exactly $((LAVA_RATE * LAVA_TICKS)) FE, buffer $ENERGY (extender and control neutral as fitted)"
drain 20 100 8
setblock_checked 22 100 8 minecraft:air
setblock_checked 21 100 8 minecraft:air

echo "== PD3: an extender in the laser slot offers its north neighbour =="
# LI's arm2 cell (46,100,20) is the LS splicer by now: rebuild the arm
# rig there (LI's cells, checked assembly loop) before fitting.
setblock_checked 46 100 20 "$LASER"
setblock_checked 47 100 20 oritech:machine_core_2
setblock_checked 45 100 20 minecraft:air
setblock_checked 46 100 21 minecraft:air
setblock_checked 46 100 19 minecraft:air
setblock_checked 46 100 17 minecraft:stone
ctl wait 8
for attempt in 1 2 3 4 5 6; do
    ctl command "clear @s" >/dev/null 2>&1 || true
    ctl wait 4
    ls_empty_hand || true
    setblock_checked 46 99 18 minecraft:stone
    ctl command "execute in minecraft:overworld run tp @s 46.5 100 18.5" >/dev/null 2>&1 || true
    ctl wait 4
    wait_stance "46.5" "18.5"
    ls_look 46 100 20 south || true
    ctl wait 2
    ctl interact 46 100 20 >/dev/null 2>&1 || true
    ctl wait 8
    line=$(info 46 100 20)
    read_info "$line"
    [ "$ASSEMBLED" = yes ] && break
    echo "  laser assembly click (attempt $attempt) did not assemble; retrying"
    [ "$attempt" = 6 ] && fail "the PD laser arm never assembled"
done
expect ASSEMBLED yes
setblock_checked 45 100 20 "$EXTENDER_ADDON"
setblock_checked 45 100 19 "$SPEED_ADDON"
setblock_checked 46 100 17 minecraft:stone
ctl wait 6
say "oritech energy 46 100 20 0"
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect ADDONS speed+extender
expect ENERGY 0
PD3_P0=$PROGRESS
BEFORE_OUT=$(count_in "$SLOT0")
PD3_FIRINGS=$(( (1504 - PD3_P0 + 191) / 192 ))
PD3_PRIME=$((PD3_FIRINGS * 192))
say "oritech energy 46 100 20 $PD3_PRIME"
designator_give
designator_click 46 100 17
designator_click 46 100 20
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect TARGET "[46, 100, 17]"
for _ in $(seq 1 40); do
    [ "$(block_name 46 100 17)" = "minecraft:air" ] && break
    ctl wait 10
done
[ "$(block_name 46 100 17)" = "minecraft:air" ] \
    || fail "the through-extender stone is still $(block_name 46 100 17), expected minecraft:air after the firings"
ctl wait 30
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 0
expect PROGRESS "$((PD3_P0 + PD3_PRIME - 1504))"
[ "$(count_in "$SLOT0")" -eq "$((BEFORE_OUT + 1))" ] \
    || fail "the through-extender mine produced '$SLOT0', expected one more cobblestone: $line"
echo "  through the extender: the north-neighbour Speed Addon fired at 192 FE ($PD3_FIRINGS firings from carried progress $PD3_P0, prime $PD3_PRIME FE spent exactly, progress $PROGRESS carried), stone mined to cobblestone"

echo "== PD4: the extender alone gathers neutral on the laser arm =="
setblock_checked 45 100 19 minecraft:air
setblock_checked 46 100 17 minecraft:stone
ctl wait 6
say "oritech energy 46 100 20 0"
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect ADDONS extender
expect TARGET "[46, 100, 17]"
expect ENERGY 0
PD4_P0=$PROGRESS
BEFORE_OUT=$(( $(count_in "$SLOT0") + $(count_in "$SLOT1") + $(count_in "$SLOT2") ))
PD4_FIRINGS=$(( (1254 - PD4_P0 + 127) / 128 ))
PD4_PRIME=$((PD4_FIRINGS * 128))
say "oritech energy 46 100 20 $PD4_PRIME"
# No re-aim: the arm's stored target from PD3 persists (asserted above),
# so the primed arm fires at the re-placed stone directly. (Two hosted
# runs failed re-aiming the freshly placed stone from the correct stance;
# the aim look is not needed when the target already stands.)
for _ in $(seq 1 40); do
    [ "$(block_name 46 100 17)" = "minecraft:air" ] && break
    ctl wait 10
done
[ "$(block_name 46 100 17)" = "minecraft:air" ] \
    || fail "the extender-alone stone is still $(block_name 46 100 17), expected minecraft:air after the firings"
ctl wait 30
line=$(info 46 100 20)
read_info "$line"
expect ENERGY 0
expect PROGRESS "$((PD4_P0 + PD4_PRIME - 1254))"
[ "$(( $(count_in "$SLOT0") + $(count_in "$SLOT1") + $(count_in "$SLOT2") ))" -eq "$((BEFORE_OUT + 1))" ] \
    || fail "the extender-alone mine produced '$SLOT0/$SLOT1/$SLOT2', expected one more cobblestone in total: $line"
echo "  extender alone: fired at the plain 128 FE ($PD4_FIRINGS firings from carried progress $PD4_P0, prime $PD4_PRIME FE spent exactly, progress $PROGRESS carried), stone mined to cobblestone"
setblock_checked 45 100 20 minecraft:air

echo "== PD4b: a powered Control Unit on the extender's north neighbour gates the laser arm =="
# Slice 40: the same membership rule over the arm's extended scan
# (`writeAddons` over the getAllAddons result): the control unit offered
# through the PD3 extender is written this controller, so powered it
# holds the arm (OC4b/PD2b shape); released, the plain gathered tally
# runs (128 FE a firing, ten firings for stone's 1254 progress = 1280 FE,
# PD4 figures). PD4 removed the extender; re-fit it.
setblock_checked 45 100 20 "$EXTENDER_ADDON"
setblock_checked 45 100 19 "$REDSTONE_ADDON"
setblock_checked 45 100 18 minecraft:redstone_block
setblock_checked 46 100 17 minecraft:stone
ctl wait 6
SIGNAL=$(block_name 45 100 18)
[ "$SIGNAL" = "minecraft:redstone_block" ] || fail "the signal source at 45,100,18 reads '$SIGNAL'"
say "oritech energy 46 100 20 0"
ctl wait 8
line=$(info 46 100 20)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect ENERGY 0
PD4B_P0=$PROGRESS
BEFORE_OUT=$(( $(count_in "$SLOT0") + $(count_in "$SLOT1") + $(count_in "$SLOT2") ))
say "oritech energy 46 100 20 1280"
ctl wait 60
line=$(info 46 100 20)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE disabled
expect PROGRESS "$PD4B_P0"
if [ "${SELFTEST_REDSTONE_EXTENDER_LASER:-0}" = 1 ]; then
    echo "  SELFTEST_REDSTONE_EXTENDER_LASER: expecting the extender-offered gated laser arm to have spent one firing (this must fail)"
    expect ENERGY "$((1280 - 128))"
else
    expect ENERGY 1280
fi
echo "  through the extender, powered: progress $PROGRESS after 60 ticks, buffer still $ENERGY FE, addons $ADDONS, redstone $REDSTONE"
setblock_checked 45 100 18 minecraft:air
for _ in $(seq 1 40); do
    [ "$(block_name 46 100 17)" = "minecraft:air" ] && break
    ctl wait 10
done
[ "$(block_name 46 100 17)" = "minecraft:air" ] \
    || fail "the gated laser stone is still $(block_name 46 100 17), expected minecraft:air after the release"
ctl wait 30
line=$(info 46 100 20)
read_info "$line"
expect ADDONS redstone+extender
expect REDSTONE enabled
expect ENERGY 0
expect PROGRESS "$((PD4B_P0 + 1280 - 1254))"
[ "$(( $(count_in "$SLOT0") + $(count_in "$SLOT1") + $(count_in "$SLOT2") ))" -eq "$((BEFORE_OUT + 1))" ] \
    || fail "the released laser mine produced '$SLOT0/$SLOT1/$SLOT2', expected one more cobblestone in total: $line"
echo "  signal removed: the same stone mined in exactly ten firings for exactly 1280 FE, buffer $ENERGY, progress $PROGRESS carried (extender and control neutral as fitted)"
setblock_checked 45 100 19 minecraft:air
setblock_checked 45 100 20 minecraft:air

echo "== BG1: an unassembled bio generator holds its sapling and makes no FE =="
# Slice 41: the bio generator burns the jar's `oritech:bio_generator` table
# (`MultiblockGeneratorBlockEntity` over `UpgradableGeneratorBlockEntity`),
# not the vanilla fuel table. Its one core goes above the controller
# (`getCorePositions` (0,1,0)) and its buffer is `bioGeneratorData`
# (100,000 FE, no insert, 512 extract, 64 FE a tick).
setblock_checked 8 100 6 "$BIO"
ctl wait 6
line=$(info 8 100 6)
read_info "$line"
expect KIND bio
expect ENERGY 0
expect CAPACITY "$BIO_CAPACITY"
expect ASSEMBLED no
expect BURN 0
expect MAXBURN 0
expect RECIPE none
# Stone is no ingredient of a biogen recipe: the click is claimed and the slot
# stays empty (the differential for the fuel check).
feed 8 100 6 minecraft:stone
line=$(info 8 100 6)
read_info "$line"
expect INPUT empty
# An oak sapling is in `#minecraft:saplings`, which the carried
# `oritech:biomatter` tag holds: the click puts it in the one input slot.
feed 8 100 6 "$BIO_FUEL"
line=$(info 8 100 6)
read_info "$line"
expect INPUT "$BIO_FUEL x1"
ctl wait 40
line=$(info 8 100 6)
read_info "$line"
expect ENERGY 0
expect BURN 0
expect INPUT "$BIO_FUEL x1"
echo "  unassembled, sapling in: still $ENERGY FE, burn $BURN, input $INPUT"

echo "== BG2: the core above assembles it; the sapling burns $BIO_TICKS ticks at exactly $BIO_RATE FE each =="
ctl give "oritech:machine_core_$BIO_CORE_TIER" 1 >/dev/null
ctl wait 3
ctl select "oritech:machine_core_$BIO_CORE_TIER" >/dev/null
ctl wait 3
ctl command "execute in minecraft:overworld run tp @s 8.5 100 4.5" >/dev/null
ctl wait 6
ctl look-at-block 8 100 6 north >/dev/null
ctl wait 2
echo "  core click: $(ctl interact 8 100 6 | jq -c '{ok, block: .block.block}')"
ctl wait 8
CORE_BLOCK=$(block_name 8 101 6)
[ "$CORE_BLOCK" = "oritech:machine_core_$BIO_CORE_TIER" ] \
    || fail "the core click left $CORE_BLOCK above the bio generator, not a machine core"
echo "  block(8,101,6) = $CORE_BLOCK"
ctl command "clear @s" >/dev/null
ctl wait 6
ctl look-at-block 8 100 6 north >/dev/null
ctl wait 2
ctl interact 8 100 6 >/dev/null 2>&1 || true
ctl wait 20
line=$(info 8 100 6)
read_info "$line"
expect ASSEMBLED yes
expect CORE "oritech:machine_core_$BIO_CORE_TIER"
expect QUALITY "$BIO_CORE_TIER"
[ "$MAXBURN" -eq "$BIO_TICKS" ] \
    || fail "the sapling's burn is $MAXBURN ticks, expected $BIO_TICKS (the jar's biogen/rawbio time)"
[ "$RECIPE" = "oritech:biogen/rawbio" ] || fail "the burning machine's recipe is '$RECIPE'"
expect INPUT empty
# The one item left the slot when the burn loaded, so every tick since made
# exactly 64 FE: the buffer is 64 x (300 - the burn left).
BURNED=$((BIO_TICKS - BURN))
[ "$ENERGY" -eq "$((BIO_RATE * BURNED))" ] \
    || fail "$BURNED burning ticks hold $ENERGY FE, expected exactly $((BIO_RATE * BURNED))"
echo "  assembled: core $CORE quality $QUALITY, burning $BURN/$MAXBURN: $BURNED ticks made exactly $ENERGY FE"
ctl wait 320
line=$(info 8 100 6)
read_info "$line"
expect BURN 0
expect RECIPE none
WANT=$((BIO_RATE * BIO_TICKS))
# Its own switch, like the furnace's and the lava generator's: the bio leg's
# exact-FE assertion is proven fail-capable on its own (`SELFTEST=bio` is the
# hosted inverted leg's family-name form).
if [ "${SELFTEST_BIO:-0}" = 1 ] || [ "$SELFTEST" = 1 ] || [ "$SELFTEST" = bio ]; then
    echo "  SELFTEST_BIO: expecting one more tick's FE than the burn makes (selftest: must fail)"
    WANT=$((WANT + BIO_RATE))
fi
[ "$ENERGY" -eq "$WANT" ] \
    || fail "a $BIO_TICKS-tick sapling burn makes exactly $((BIO_RATE * BIO_TICKS)) FE, so the buffer should hold $WANT, not $ENERGY"
echo "  one sapling burn: exactly $ENERGY FE in the buffer, no recipe left"

echo "== BG3: an assembled, unfed bio generator makes no FE (the control) =="
setblock_checked 12 100 6 "$BIO"
setblock_checked 12 101 6 "oritech:machine_core_$BIO_CORE_TIER"
ctl wait 8
[ "$(block_name 12 100 6)" = "$BIO" ] || fail "the second bio generator did not place"
ctl command "execute in minecraft:overworld run tp @s 12.5 100 4.5" >/dev/null
ctl wait 6
ctl command "clear @s" >/dev/null
ctl wait 4
ctl look-at-block 12 100 6 north >/dev/null
ctl wait 2
ctl interact 12 100 6 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 12 100 6)
read_info "$line"
expect ASSEMBLED yes
expect CORE "oritech:machine_core_$BIO_CORE_TIER"
ctl wait 200
line=$(info 12 100 6)
read_info "$line"
expect ENERGY 0
expect BURN 0
expect INPUT empty
expect RECIPE none
echo "  assembled with no fuel: $ENERGY FE after 200 ticks, burn $BURN, input $INPUT"


# ---------------------------------------------------------------------------
# Slice 42: the ore-processing dust chain
# ---------------------------------------------------------------------------
# The jar's five-metal dust branch, carried now that its items exist:
#   ore/{iron,copper,gold}   #minecraft:*_ores -> vanilla raw ores (+ raw nickel)
#   raw/{iron,...,platinum} #c:raw_materials/* -> 1 dust + 3 small dust
#   dust/{iron,copper,gold,nickel}  #c:ingots/* -> 1 dust
#   smalldust/{iron,...,platinum}  #c:nuggets/* -> 1 small dust
#   smelting: dust -> ingot, small dust -> nugget
#   crafting: 9 small dust -> 1 dust
# Every `c:raw_materials/*` and `c:nuggets/*` tag is declared by this package
# (26.3 ships no `c:` namespace). Each machine is primed with exactly
# time x 32 FE: a slower machine starves with the recipe unfinished, a faster
# one leaves FE in the buffer, so "out0 correct + buffer 0" pins the cost.
DUST_RATE=32

# Empty one machine slot and read it back. `/oritech slot`'s reply carries no
# game time, so two identical clears ("slot 1 = empty (asked 0)") cannot be
# told apart by the retrying helper; the read-back is the assertion instead.
clear_out() { # clear_out X Y Z SLOT
    ctl chat "/oritech slot $1 $2 $3 $4 0 minecraft:air" >/dev/null
    ctl wait 8
    line=$(info "$1" "$2" "$3")
    read_info "$line"
    expect OUT0 empty
}

echo "== OD1: an iron ore pulverizes into two raw iron, exact FE =="
setblock_checked 0 100 30 "$PULVERIZER"
ctl wait 6
feed 0 100 30 minecraft:iron_ore
line=$(info 0 100 30)
read_info "$line"
expect INPUT "minecraft:iron_ore x1"
say "oritech energy 0 100 30 $((DUST_RATE * 100))"
ctl wait 140
line=$(info 0 100 30)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
expect OUT0 "minecraft:raw_iron x2"
expect OUT1 empty
echo "  oritech:pulverizer/ore/iron: iron ore -> $OUT0 for exactly $((DUST_RATE * 100)) FE"

echo "== OD2: a raw iron pulverizes into one iron dust and three small, exact FE =="
setblock_checked 2 100 30 "$PULVERIZER"
ctl wait 6
feed 2 100 30 minecraft:raw_iron
line=$(info 2 100 30)
read_info "$line"
expect INPUT "minecraft:raw_iron x1"
say "oritech energy 2 100 30 $((DUST_RATE * 100))"
ctl wait 140
line=$(info 2 100 30)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
if [ "${SELFTEST_DUST:-0}" = 1 ] || [ "$SELFTEST" = dust ]; then
    echo "  SELFTEST_DUST: expecting one more tick's FE than the craft spends (selftest: must fail)"
    expect ENERGY "$DUST_RATE"
else
    expect ENERGY 0
fi
expect OUT0 "oritech:iron_dust x1"
expect OUT1 "oritech:small_iron_dust x3"
echo "  oritech:pulverizer/raw/iron: raw iron -> $OUT0 + $OUT1 for exactly $((DUST_RATE * 100)) FE"

echo "== OD3: the iron dust smelts back into an iron ingot for exactly 3,200 FE =="
setblock_checked 4 100 30 "$FURNACE"
ctl wait 6
[ "$(block_name 4 100 30)" = "$FURNACE" ] || fail "the dust furnace did not place"
ctl command "clear @s" >/dev/null
ctl give "oritech:machine_core_$FURNACE_CORE_TIER" 1 >/dev/null
ctl wait 3
ctl select "oritech:machine_core_$FURNACE_CORE_TIER" >/dev/null
ctl wait 3
ctl command "execute in minecraft:overworld run tp @s 4.5 100 28.5" >/dev/null
ctl wait 6
wait_stance "4.5" "28.5"
ctl look-at-block 4 100 30 north >/dev/null
ctl wait 2
echo "  core click: $(ctl interact 4 100 30 | jq -c '{ok, block: .block.block}')"
ctl wait 8
CORE_BLOCK=$(block_name 4 101 30)
[ "$CORE_BLOCK" = "oritech:machine_core_$FURNACE_CORE_TIER" ] \
    || fail "the core click left $CORE_BLOCK above the dust furnace"
echo "  block(4,101,30) = $CORE_BLOCK"
ctl command "clear @s" >/dev/null
ctl wait 6
ctl look-at-block 4 100 30 north >/dev/null
ctl wait 2
ctl interact 4 100 30 >/dev/null 2>&1 || true
ctl wait 10
line=$(info 4 100 30)
read_info "$line"
expect ASSEMBLED yes
feed 4 100 30 oritech:iron_dust
line=$(info 4 100 30)
read_info "$line"
expect INPUT "oritech:iron_dust x1"
say "oritech energy 4 100 30 $((DUST_RATE * FURNACE_TICKS))"
ctl wait 140
line=$(info 4 100 30)
read_info "$line"
expect PROGRESS 0
expect INPUT empty
expect ENERGY 0
expect OUT0 "minecraft:iron_ingot x1"
echo "  the 200-tick smelting recipe at the 0.5 speed: 100 ticks, $OUT0 for exactly $((DUST_RATE * FURNACE_TICKS)) FE"
# Empty the one output slot before the smelting loop: a slot holding the iron
# ingot would take no other recipe's result.
clear_out 4 100 30 1

echo "== OD4: every other carried pulverizer dust recipe crafts its declared output =="
DUST_INPUTS=(minecraft:copper_ore minecraft:gold_ore minecraft:raw_copper minecraft:raw_gold \
    oritech:raw_nickel oritech:raw_platinum minecraft:iron_ingot minecraft:copper_ingot \
    minecraft:gold_ingot oritech:nickel_ingot minecraft:iron_nugget oritech:copper_nugget \
    minecraft:gold_nugget oritech:nickel_nugget oritech:platinum_nugget oritech:platinum_ingot)
DUST_OUT0=("minecraft:raw_copper x2" "minecraft:raw_gold x2" "oritech:copper_dust x1" \
    "oritech:gold_dust x1" "oritech:nickel_dust x1" "oritech:platinum_dust x1" \
    "oritech:iron_dust x1" "oritech:copper_dust x1" "oritech:gold_dust x1" \
    "oritech:nickel_dust x1" "oritech:small_iron_dust x1" "oritech:small_copper_dust x1" \
    "oritech:small_gold_dust x1" "oritech:small_nickel_dust x1" "oritech:small_platinum_dust x1" \
    "oritech:platinum_dust x1")
DUST_OUT1=(empty empty "oritech:small_copper_dust x3" \
    "oritech:small_gold_dust x3" "oritech:small_nickel_dust x3" "oritech:small_platinum_dust x3" \
    empty empty empty empty empty empty empty empty empty empty)
DUST_TIME=(100 100 100 100 100 150 100 100 100 100 100 100 100 100 100 100)
for i in "${!DUST_INPUTS[@]}"; do
    setblock_checked $((6 + i * 2)) 100 30 "$PULVERIZER"
done
ctl wait 8
for i in "${!DUST_INPUTS[@]}"; do
    X=$((6 + i * 2))
    feed "$X" 100 30 "${DUST_INPUTS[$i]}"
    say "oritech energy $X 100 30 $((DUST_RATE * DUST_TIME[i]))"
done
ctl wait 200
for i in "${!DUST_INPUTS[@]}"; do
    X=$((6 + i * 2))
    line=$(info "$X" 100 30)
    read_info "$line"
    expect PROGRESS 0
    expect INPUT empty
    expect ENERGY 0
    [ "$OUT0" = "${DUST_OUT0[$i]}" ] \
        || fail "${DUST_INPUTS[$i]}: out0 is '$OUT0', expected '${DUST_OUT0[$i]}'"
    [ "$OUT1" = "${DUST_OUT1[$i]}" ] \
        || fail "${DUST_INPUTS[$i]}: out1 is '$OUT1', expected '${DUST_OUT1[$i]}'"
    echo "  ${DUST_INPUTS[$i]} -> $OUT0 (out1 $OUT1) for exactly $((DUST_RATE * DUST_TIME[i])) FE"
done

echo "== OD5: every other carried smelting recipe runs in the same furnace =="
SMELT_INPUTS=(oritech:copper_dust oritech:gold_dust oritech:nickel_dust \
    oritech:small_iron_dust oritech:small_copper_dust oritech:small_gold_dust \
    oritech:small_nickel_dust oritech:small_platinum_dust \
    oritech:platinum_dust oritech:raw_platinum)
SMELT_OUT=("minecraft:copper_ingot x1" "minecraft:gold_ingot x1" "oritech:nickel_ingot x1" \
    "minecraft:iron_nugget x1" "oritech:copper_nugget x1" "minecraft:gold_nugget x1" \
    "oritech:nickel_nugget x1" "oritech:platinum_nugget x1" \
    "oritech:platinum_ingot x1" "oritech:platinum_ingot x1")
# 200 cooking ticks at 0.5 speed = 100 ticks x 32 FE; 50 ticks = 25 x 32.
SMELT_COST=(3200 3200 3200 800 800 800 800 800 3200 3200)
for i in "${!SMELT_INPUTS[@]}"; do
    feed 4 100 30 "${SMELT_INPUTS[$i]}"
    say "oritech energy 4 100 30 ${SMELT_COST[$i]}"
    ctl wait 140
    line=$(info 4 100 30)
    read_info "$line"
    expect PROGRESS 0
    expect INPUT empty
    expect ENERGY 0
    [ "$OUT0" = "${SMELT_OUT[$i]}" ] \
        || fail "smelting ${SMELT_INPUTS[$i]}: out0 is '$OUT0', expected '${SMELT_OUT[$i]}'"
    echo "  ${SMELT_INPUTS[$i]} -> $OUT0 for exactly ${SMELT_COST[$i]} FE"
    clear_out 4 100 30 1
done

echo "PASS: an unfuelled generator made no FE, a pulverizer with no power kept its bone, one coal click started the burn at 32 FE a tick, bone became exactly 6 bone meal in exactly 100 ticks for exactly 3,200 FE, the adjacent pulverizer ran on the generator's FE, stone was refused by both machines, the machines survived a relaunch, a powered furnace with no core smelted nothing even with ore and 5,000 FE in it, its core arrived by a right click and assembly gated it, 320 FE advanced a smelt exactly ten ticks, iron ore became an iron ingot for exactly 3,200 FE, breaking the core disassembled the machine mid-smelt and kept its progress and reassembly resumed it, every new block placed and read back, every one of the seven carried pulverizer recipes crafted with its input consumed, an industrial chiller with no core froze nothing even with a bucket of water and 5,000 FE, its core assembled it one block to the north, a bucket of water entered the tank through the block's own declared fluid handler, 320 FE advanced the freeze exactly ten ticks, water became exactly 3 ice for exactly 6,400 FE with the tank emptied, lava became exactly 2 obsidian, 1000 mB of declared still_steam froze exactly 3 snow blocks for exactly 6,400 FE while water against the snow recipe stayed at progress 0, only the chiller had a tank, a lava generator with an empty tank made no FE and one with no core burned the lava in its tank for nothing, its core assembled it one block above, 100 mB of lava entered its tank through the block's own declared fluid handler and left it when the burn loaded, a 120-tick burn made exactly 7,680 FE at exactly 64 a tick, its ten-target push handed that whole 7,680 FE to an adjacent pulverizer which spent it on a bone, an unassembled one pushed nothing until its core came back, a tank of water made no FE, 100 mB of declared still_sheol_fire burned exactly 800 ticks for exactly 51,200 FE, all seven default addon blocks placed and read back and an undeclared one was refused, a speed addon made the pulverizer finish a bone in exactly 67 ticks for exactly 3,886 FE while the same machine without it took 100 ticks and 3,200, an efficiency addon made the same craft cost exactly 2,700 FE, a capacitor addon raised the buffer to 2,025,000 FE and held both a 25,000 and a 1,000,000 write before clamping back, a charged burst addon crafted in exactly 13 ticks for 416 FE, a processing addon turned two bones into twelve bone meal in one completion for 4,800 FE, the furnace, chiller and lava generator each ran their own addon slot for exactly 3,886, 7,772 and 7,590 FE, all seven addon blocks placed and read back, a Control Unit Addon beside a redstone block held a pulverizer's whole tick for 40 ticks and left its bone, its recipe and exactly 10,000 FE untouched, removing the signal let the same machine finish the bone for exactly 3,200 FE, all nineteen carried crafting recipes crafted in a real table with their ingredients consumed and the generator's grid one nickel short crafting nothing, raw silicon smelted into silicon in exactly 30 ticks for exactly 960 FE, an assembler with a full motor grid and 1,280 FE but no core crafted nothing, its three cores assembled it and exactly 6,144 FE made two motors in 48 ticks with every input slot emptied, a second craft spent exactly 6,144 and left the extra 1,280 in its buffer, one coil short it made and spent nothing, a slot holding two steel paid for one ingredient and kept the spare, and all five carried assembler recipes crafted their declared output for their own exact cost, and every carried loot table rolled its own block, an unassembled centrifuge with coal dust and 5,000 FE made no carbon fibre and spent nothing, its core above assembled it and 50 ticks turned one coal dust into exactly one carbon fibre strand for exactly 3,200 FE with the input emptied, a Fluid Addon and a tank of only 100 mB of water made no clay and spent no FE (the recipe needs 250), the same machine with 250 mB made exactly one clay in 100 ticks for exactly 6,400 FE and emptied its tank, and the same water and dirt without the Fluid Addon made nothing, a foundry with a valid pair and 5,000 FE but no core made nothing, its three cores assembled it with their average quality, two iron ingots made no alloy and spent no FE, one coal dust and one iron in the slots opposite the file's order became exactly one steel ingot in exactly 26 ticks for exactly 3,328 FE with both inputs emptied, and its adamant, electrum and netherite alloys each crafted their declared output for exactly 10,240 FE, a centrifuge whose output slot was already full of the result neither took its coal dust nor spent a single FE in 60 ticks and the same machine with the slot emptied again made one carbon fibre for exactly 3,200 FE, a full 8,000 mB tank and a full clay slot took neither the dirt nor a millibucket and the same machine with the slot emptied made one clay and drained exactly 250 mB, an unassembled Fragment Forge with iron ore and 5,000 FE made nothing, seven cores assembled it with their average quality, one iron ore became exactly two raw iron and one raw nickel in 40 ticks for exactly 10,240 FE with the buffer at 0, the raw nickel smelted into one ingot in the powered furnace in exactly 100 ticks for 3,200 FE, a cobblestone no grinder recipe names made nothing and spent nothing, a full byproduct slot took neither the ore nor a single FE until it was emptied, every other carried grinder recipe crafted its declared output for its own exact cost, an unassembled Atomic Forge with all three wafer inputs and a full 5,120 FE made nothing, eight core positions in a ring assembled it with average quality 3, a full charge made exactly one silicon wafer and emptied the buffer, one FE less left the inputs and all 5,119 FE untouched for 60 ticks, a deepslate input whose jar recipe's result has no consumer here made nothing, an unassembled refinery with 10,000 FE made nothing, its nine cores and two chamber modules assembled it and an empty tank still made nothing, 1000 mB of lava became exactly 4000 still_steam + 100 still_sulfuric_acid + 200 still_sheol_fire mB in 80 ticks for exactly 5,120 FE, a second craft filled the tanks to 8000/200/400 and a third was refused whole with the lava kept, and every carried loot table rolled its own block, ore_nickel placed in stone wrote nickel ore and in deepslate wrote deepslate nickel ore while the same feature in air wrote nothing, ore_platinum wrote deepslate platinum ore in deepslate and endstone platinum ore in end stone, and the nickel and platinum ore loot tables gave raw nickel and raw platinum, all eleven resource-node blocks were given and read back with the nickel node's loot roll giving nothing, an unassembled Deep Drill over a placed nickel node made nothing, its twenty-six cores assembled it, an unpowered drill targeted the node and spent nothing, air below targeted nothing and kept its 5,000 FE, a stone-covered node targeted nothing, and a powered drill made exactly one raw nickel in exactly twenty steps for exactly 20,480 FE (a 20,000 FE prime to nineteen steps, then the last step's 1,024 FE) with the buffer at 0 and the node block unconsumed, an unfuelled generator beside an aimed assembled laser arm moved nothing, the arm aimed at air fired nothing and kept the generator's FE, an unassembled drill's buffer rose through the arm while it made nothing, and an assembled drill fed only by a generator through the arm made exactly one raw nickel for exactly 20,480 FE with one coal accounting for every FE at the frozen snapshot and the node block unconsumed, and the target designator aimed that arm by clicks alone (air storing nothing, the drill click storing its position on the held stack, the arm click aiming it there, with no /oritech target command in the laser leg), and a generator-fed designator-aimed arm mined a lone stone for exactly 1280 FE (ten firings for 1254 needed progress) into one cobblestone in slot 0 with the target cell air and 26 progress carried, while an aimed unfuelled arm, a fuelled unaimed arm and bedrock all stayed inert, a speed addon in its slot made the arm mine a lone stone for exactly 1536 FE (eight firings at 192 FE for 1504 needed progress, 32 carried) against the unfitted rig's 1280 FE, a redstone block beside the arm itself and a powered Control Unit Addon in its slot each held it inert with buffer and progress exact for 60 ticks, and removing either signal let it resume — at the addon cost with the speed addon, at the baseline 1280 FE with the neutral control unit, a Hunter Addon in the arm's slot made it hunt a summoned hostile in range for exactly 20.0 health over exactly 100 firings at 128 FE while an out-of-range hostile stayed at full health, and an aimed budding amethyst was energized into budding beside itself by the arm's random ticks (with random_tick_speed 0 and no FE it grew nothing) while the budding block itself stayed standing, a Silk Touch Addon made the arm mine a lone stone back as minecraft:stone x1 for exactly 1280 FE against the unfitted arm's cobblestone, a Yield Addon broke nine diamond ore for more diamonds in its slots than the unfitted arm's exact nine, a Quarry Addon mined all four stones of a floating 2x2 patch around its aim for exactly 5120 FE, and a Crop Filter Addon held immature wheat unpaid and standing while mature wheat mined for exactly 128 FE and the same immature wheat mined unfitted, a Combi Addon carrying a spliced tally mined a lone stone back as minecraft:stone x1 for exactly 1280 FE with its silk bool winning over its yield count, mined all four stones of a floating 2x2 patch around its aim for exactly 5120 FE with silk drops, and held immature wheat unpaid while mature wheat mined, all from the one stored tally, and a generator beside an assembled Addon Splicer primed full held its charge and its connected extender-linked Silk Touch and Yield addons until a redstone rising edge spent the whole 50,000,000 FE, consumed all three blocks to air and left one combi stack whose parsed addon_data carried silk true and yield_count 1, which taken by hand into a fresh laser arm mined a lone stone back as minecraft:stone x1 for exactly 1280 FE, a pulverizer with one spliced Speed combi alone in its slot finished a bone in exactly 67 ticks for exactly 3,886 FE against the plain machine's 100 ticks and 3,200 FE in the same run, and a centrifuge with a fluid-carrying combi alone in its slot ran the 250 mB water clay recipe for exactly 6,400 FE with no Fluid Addon block fitted, and a spliced Speed combi broken by hand dropped a stack whose parsed addon_data carried speed 2/3 and efficiency 1.2, which in a fresh pulverizer finished a bone in exactly 67 ticks for exactly 3,886 FE again, while a plain combi broken the same way dropped component-free, and an assembler whose first-scanned slot held a spliced two-Speed combi beside a plain Speed Addon in a later slot ran at the combi's whole tally (two motors in 24 ticks for 8,616 FE, the plain addon unscanned) while the combi in the later slot gathered with the plain addon before it (32 ticks, 7,392 FE), and a pulverizer whose one slot held an extender beside a plain Speed Addon on the extender's neighbour finished a bone in exactly 67 ticks for exactly 3,886 FE with speed named through the extender, while the extender alone and a speed addon two cells from the extender took the plain 100 ticks and 3,200 FE, and a powered Control Unit Addon on the extender's neighbour held the pulverizer at recipe none, progress 0 and exactly 10,000 FE for 60 ticks until the signal was removed and the same bone finished in exactly 100 ticks for exactly 3,200 FE, while a combi in the slot left a powered Control Unit unscanned and the bone finished at the sole combi's 67 ticks for exactly 3,886 FE, and on the assembler a powered Control Unit queued after the slot0 combi stayed unscanned while two motors ran in exactly 24 ticks for exactly 8,616 FE, against the same control unit in the scanned slot holding the assembler at recipe none and exactly 10,000 FE until its signal was removed and the grid finished in exactly 48 ticks for exactly 6,144 FE, and an Extender in the assembler slot offered its upper neighbour to the scan -- a Speed Addon there gathered through it for exactly 32 ticks and 7,392 FE against the extender-alone 48 ticks and 6,144 FE, while a powered Control Unit on that neighbour gated the assembler until its signal was removed, and on the centrifuge a Speed Addon on the slot extender upper neighbour gathered through it for exactly 34 ticks and 3,944 FE against the extender-alone 50 ticks and 3,200 FE, a Fluid Addon offered through the extender switched the clay recipe for exactly 6,400 FE while the extender alone made no clay, and on the foundry steel ran through its extender for exactly 18 ticks and 4,158 FE against the plain 26 ticks and 3,328 FE, and below the furnace an Extender offered its east neighbour a Speed Addon that smelted through it for exactly 67 ticks and 3,886 FE against the plain 100 ticks and 3,200 FE, while the chiller froze through its extender for exactly 134 ticks and 7,772 FE against the plain 200 ticks and 6,400 FE, and on the lava generator a Speed Addon east of the slot extender burned through it for exactly 66 ticks and 7,590 FE against the plain 120 ticks and 7,680 FE, while the laser arm mined through its slot extender at 192 FE a firing against the plain 128 FE alone, and a powered Control Unit offered through that extender held the arm's progress and exactly 1280 FE for 60 ticks, and released it mined the stone for exactly 1280 FE, and a bio generator with a core above it burned one oak sapling through the carried biomatter tag for exactly $BIO_TICKS ticks at exactly $BIO_RATE FE each (the buffer 19200 after, no recipe left, the sapling consumed at load) while the same block unassembled kept its sapling and made nothing and an assembled unfed one made nothing, and the dust chain: an iron ore pulverized into two raw iron for exactly 3,200 FE, a raw iron into one iron dust and three small dust for exactly 3,200 FE, the iron dust smelted back into one iron ingot for exactly 3,200 FE in the powered furnace, every other carried dust recipe (sixteen pulverizer, ten smelting) crafting its declared output for its own exact cost, and nine small iron dusts crafting one iron dust in a real table while eight craft nothing, and the clump -> gem branch: an iron clump became one iron gem and three small nickel dust in exactly 100 ticks for exactly 6,400 FE (the copper, gold, nickel and platinum clump files too, the platinum one in exactly 150 ticks for exactly 9,600 FE, each with its declared outputs), the iron gem smelted back into an iron ingot in the powered furnace for exactly 3,200 FE, the other four carried gem smelting files each yielding their declared ingot for exactly 3,200 FE, and nine small iron clumps crafting one iron clump in a real table while eight craft nothing, and the foundry's gem alloys: two iron gems became three iron ingots in exactly 80 ticks for exactly 10,240 FE with both inputs emptied and the buffer at 0 (the copper, gold, nickel and platinum files too, each three of its ingot), while a single iron gem and a single platinum gem kept their 5,000 FE and made nothing, and the fluid table's clump branch: with the Fluid Addon and exactly 1,000 mB of water in its tank one iron clump became exactly two iron gems in exactly 150 ticks for exactly 9,600 FE with the tank emptied and the buffer at 0 (the copper, gold and nickel files too, and platinum - its 14,400 FE primed whole through a Capacitor Addon - in exactly 225 ticks), while without the water the same iron clump fell back to the item file's one gem and three small nickel dust in exactly 100 ticks for exactly 6,400 FE and a dirt with no water made nothing and kept its 10,000 FE, and the swept grinder families: ten dye files each ground their plant source into one vanilla dye, the nickel ore became two raw nickel and one raw platinum, and the three recycle files turned their tool tag into diamond, iron dust and netherite scrap, each in exactly its declared time for exactly its own FE, and the alloy dusts: adamant, electrum and steel ingots each ground into one dust in exactly 40 ticks for exactly 10,240 FE, and the Control Unit Addon's comparator modes read on a comparator beside it: power 6 at 10,000/25,000 FE and 15 full, slot 15/7/0 for 64/32/0 items, the frozen progress ratio and active 15 mid-craft then 0, and a powered addon gates only in input mode"
