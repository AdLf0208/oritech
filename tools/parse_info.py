#!/usr/bin/env python3
"""Parse one `/oritech` reply line into shell assignments.

The lines are (see `src/support.rs`, the readout section):

    Basic Generator at [0, 100, 0]: 1940/50000 FE, burning 1503/1600 ticks, fuel minecraft:coal x4, t=324
    Pulverizer at [20, 100, 0]: 10000/25000 FE, progress 0 recipe none, input minecraft:bone x1, out0 empty, out1 empty, addons redstone redstone disabled, t=7
    Pulverizer at [1, 100, 0]: 3600/25000 FE, progress 9 recipe oritech:pulverizer/bone, input minecraft:bone x1, out0 empty, out1 empty, t=488
    Powered Furnace at [8, 100, 0]: 3200/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 11 recipe …, input …, out …, t=424
    Industrial Chiller at [12, 100, 0]: 43600/50000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 11 recipe oritech:cooler/ice, tank minecraft:water 1000/4000 mB, out empty, t=424
    Lava Generator at [20, 100, 4]: 3840/100000 FE, assembled yes core oritech:machine_core_2 quality 2, burning 60/120 ticks recipe oritech:lavagen/lava, tank minecraft:lava 100/4000 mB, t=424
    Assembler at [0, 100, 12]: 6144/50000 FE, assembled yes core oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3 quality 2, progress 0 recipe oritech:assembler/motor, in0 oritech:nickel_ingot x1, in1 oritech:steel_ingot x2, in2 oritech:magnetic_coil x2, in3 empty, out0 empty, addons none, t=424
    Centrifuge at [8, 100, 10]: 3200/10000 FE, assembled yes core oritech:machine_core_2 quality 2, progress 0 recipe oritech:centrifuge/carbon, tank minecraft:water 250/8000 mB, input empty, out0 oritech:carbon_fibre_strands x1, out1 empty, addons none, t=424
    Foundry at [4, 100, 14]: 0/50000 FE, assembled yes core oritech:machine_core_1+oritech:machine_core_2+oritech:machine_core_3 quality 2, progress 0 recipe none, in0 minecraft:iron_ingot x1, in1 oritech:coal_dust x1, out0 empty, addons none, t=424
    Fragment Forge at [20, 100, 18]: 0/50000 FE, assembled yes core oritech:machine_core_1+oritech:machine_core_2 quality 4, progress 0 recipe none, input minecraft:iron_ore x1, out0 minecraft:raw_iron x2, out1 oritech:raw_nickel x1, out2 empty, addons none, t=424
    oritech:cooler_block at [12, 100, 0]: tank minecraft:water 1000/4000 mB (asked 1000, accepted 1000)
    oritech:centrifuge_block at [20, 100, 10]: slot 1 = oritech:carbon_fibre_strands x64 (asked 64).

Usage: `eval "$(python3 tools/parse_info.py "$line")"`; `ok=1` when it parsed.
Every field name is always defined (empty when the line does not carry it), so a
`set -u` scenario can `expect` any of them.
"""
from __future__ import annotations

import re
import shlex
import sys

FIELDS = (
    "POS",
    "ENERGY",
    "CAPACITY",
    "BURN",
    "MAXBURN",
    "FUEL",
    "PROGRESS",
    "RECIPE",
    "INPUT",
    "OUT0",
    "OUT1",
    "OUT2",
    "IN0",
    "IN1",
    "IN2",
    "IN3",
    "ASSEMBLED",
    "CORE",
    "QUALITY",
    "TANK_FLUID",
    "TANK_AMOUNT",
    "TANK_CAP",
    "MODULES",
    "NODE",
    "TARGET",
    "TANK_IN",
    "TANK_OUT",
    "TANK_A",
    "TANK_B",
    "ASKED",
    "ACCEPTED",
    "SLOT",
    "HELD",
    "NAME",
    "ADDONS",
    "BURST",
    "BURST_MAX",
    "REDSTONE",
    "T",
    # Slice 53: the laser arm's saved hunter mode (`hunterTargetMode`,
    # `LaserArmBlockEntity.java:135`), cycled by a designator click.
    "HUNTER",
    # Slice 23: the splicer's output tally, read from the combi stack's
    # `oritech:addon_data` component (`silk true yield 1 quarry 0 …`).
    "SILK",
    "YIELD_COUNT",
    "QUARRY_COUNT",
    "CROP_TALLY",
    "FLUID_TALLY",
)

# Slice 5: every upgradable machine's line ends `addons <names>` and, only when a
# burst addon sets a maximum, `burst <remaining>/<max>`. Slice 6 adds
# `redstone <enabled|disabled>` after it, only while a Control Unit Addon sits in
# the machine's slot.
ADDON_FIELD = (
    r"addons (?P<ADDONS>[^\s,]+?)"
    r"(?: burst (?P<BURST>-?\d+)/(?P<BURST_MAX>\d+))?"
    r"(?: redstone (?P<REDSTONE>disabled|enabled))?, t=(?P<T>\d+)$"
)

GENERATOR = re.compile(
    r"^Basic Generator at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"burning (?P<BURN>-?\d+)/(?P<MAXBURN>\d+) ticks, "
    r"fuel (?P<FUEL>.+?), t=(?P<T>\d+)$"
)

PULVERIZER = re.compile(
    r"^Pulverizer at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"progress (?P<PROGRESS>\d+) recipe (?P<RECIPE>.+?), "
    r"input (?P<INPUT>.+?), out0 (?P<OUT0>.+?), out1 (?P<OUT1>.+?), " + ADDON_FIELD
)

FURNACE = re.compile(
    r"^Powered Furnace at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"assembled (?P<ASSEMBLED>yes|no) core (?P<CORE>.+?) quality (?P<QUALITY>-?\d+), "
    r"progress (?P<PROGRESS>\d+) recipe (?P<RECIPE>.+?), "
    r"input (?P<INPUT>.+?), out (?P<OUT0>.+?), " + ADDON_FIELD
)

COOLER = re.compile(
    r"^Industrial Chiller at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"assembled (?P<ASSEMBLED>yes|no) core (?P<CORE>.+?) quality (?P<QUALITY>-?\d+), "
    r"progress (?P<PROGRESS>\d+) recipe (?P<RECIPE>.+?), "
    r"tank (?P<TANK_FLUID>\S+) (?P<TANK_AMOUNT>-?\d+)/(?P<TANK_CAP>\d+) mB, "
    r"out (?P<OUT0>.+?), " + ADDON_FIELD
)

FLUID = re.compile(
    r"^(?P<NAME>\S+) at \[(?P<POS>[^\]]+)\]: "
    r"tank (?P<TANK_FLUID>\S+) (?P<TANK_AMOUNT>-?\d+)/(?P<TANK_CAP>\d+) mB "
    r"\(asked (?P<ASKED>-?\d+), accepted (?P<ACCEPTED>-?\d+)\)$"
)

# The harness's slot write (`/oritech slot`): which slot, what it holds after the
# write (`empty` when it was emptied) and what was asked.
SLOT = re.compile(
    r"^(?P<NAME>\S+) at \[(?P<POS>[^\]]+)\]: "
    r"slot (?P<SLOT>-?\d+) = (?P<HELD>.+?) \(asked (?P<ASKED>-?\d+)\)\.$"
)

LAVA = re.compile(
    r"^Lava Generator at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"assembled (?P<ASSEMBLED>yes|no) core (?P<CORE>.+?) quality (?P<QUALITY>-?\d+), "
    r"burning (?P<BURN>-?\d+)/(?P<MAXBURN>\d+) ticks recipe (?P<RECIPE>.+?), "
    r"tank (?P<TANK_FLUID>\S+) (?P<TANK_AMOUNT>-?\d+)/(?P<TANK_CAP>\d+) mB, " + ADDON_FIELD
)

# Slice 41: the bio generator's line carries the assembly, the burn with its
# recipe and the one input slot (the generator's own `BURN`/`MAXBURN`).
BIO = re.compile(
    r"^Bio Generator at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"assembled (?P<ASSEMBLED>yes|no) core (?P<CORE>.+?) quality (?P<QUALITY>-?\d+), "
    r"burning (?P<BURN>-?\d+)/(?P<MAXBURN>\d+) ticks recipe (?P<RECIPE>.+?), "
    r"input (?P<INPUT>.+?), " + ADDON_FIELD
)

# Slice 8: the assembler's line. Its `core` field is the three cores' ids joined
# with `+` (the group is non-greedy, so the ` quality ` that follows is the end),
# and its four input slots are `in0`–`in3`.
ASSEMBLER = re.compile(
    r"^Assembler at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"assembled (?P<ASSEMBLED>yes|no) core (?P<CORE>.+?) quality (?P<QUALITY>-?\d+), "
    r"progress (?P<PROGRESS>\d+) recipe (?P<RECIPE>.+?), "
    r"in0 (?P<IN0>.+?), in1 (?P<IN1>.+?), in2 (?P<IN2>.+?), in3 (?P<IN3>.+?), "
    r"out0 (?P<OUT0>.+?), " + ADDON_FIELD
)

# Slice 9: the centrifuge's line carries the assembly, its one tank, its one input
# and its two output slots (the pulverizer's field names, so `machine_holds` works).
CENTRIFUGE = re.compile(
    r"^Centrifuge at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"assembled (?P<ASSEMBLED>yes|no) core (?P<CORE>.+?) quality (?P<QUALITY>-?\d+), "
    r"progress (?P<PROGRESS>\d+) recipe (?P<RECIPE>.+?), "
    r"tank (?P<TANK_FLUID>\S+) (?P<TANK_AMOUNT>-?\d+)/(?P<TANK_CAP>\d+) mB, "
    r"input (?P<INPUT>.+?), out0 (?P<OUT0>.+?), out1 (?P<OUT1>.+?), " + ADDON_FIELD
)


# Slice 11: the Fragment Forge's line carries the assembly, its one input and
# three outputs (the third is `out2`, so a byproduct can be asserted in one read).
GRINDER = re.compile(
    r"^Fragment Forge at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"assembled (?P<ASSEMBLED>yes|no) core (?P<CORE>.+?) quality (?P<QUALITY>-?\d+), "
    r"progress (?P<PROGRESS>\d+) recipe (?P<RECIPE>.+?), "
    r"input (?P<INPUT>.+?), out0 (?P<OUT0>.+?), out1 (?P<OUT1>.+?), out2 (?P<OUT2>.+?), "
    + ADDON_FIELD
)


# Slice 10: the foundry's line carries the assembly, its two input slots and its
# one output (the assembler's field names, so `machine_holds` works on it).
# Slice 12: the Atomic Forge's line carries the eight-core assembly, its active
# charge capacity (5,120 FE), three inputs and one output.
ATOMIC = re.compile(
    r"^Atomic Forge at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"assembled (?P<ASSEMBLED>yes|no) core (?P<CORE>.+?) quality (?P<QUALITY>-?\d+), "
    r"progress (?P<PROGRESS>\d+) recipe (?P<RECIPE>.+?), "
    r"in0 (?P<IN0>.+?), in1 (?P<IN1>.+?), in2 (?P<IN2>.+?), "
    r"out (?P<OUT0>.+?), " + ADDON_FIELD
)


# Slice 13: the Refinery's line carries the assembly, its module count, its
# two item slots and its four tanks by name (`tank-in`, `tank-out`, `tank-a`,
# `tank-b`), each `fluid amount` or `empty`.
REFINERY = re.compile(
    r"^Refinery at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"assembled (?P<ASSEMBLED>yes|no) core (?P<CORE>.+?) quality (?P<QUALITY>-?\d+), "
    r"modules (?P<MODULES>\d+), "
    r"progress (?P<PROGRESS>\d+) recipe (?P<RECIPE>.+?), "
    r"in0 (?P<IN0>.+?), out0 (?P<OUT0>.+?), "
    r"tank-in (?P<TANK_IN>.+?), tank-out (?P<TANK_OUT>.+?), "
    r"tank-a (?P<TANK_A>.+?), tank-b (?P<TANK_B>.+?), " + ADDON_FIELD
)

# Slice 15: the Deep Drill's line carries the assembly, the node block it
# currently targets below (`node none` over air or a covered column), and its
# one output slot.
DRILL = re.compile(
    r"^Deep Drill at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"assembled (?P<ASSEMBLED>yes|no) core (?P<CORE>.+?) quality (?P<QUALITY>-?\d+), "
    r"progress (?P<PROGRESS>\d+) recipe (?P<RECIPE>.+?), "
    r"node (?P<NODE>.+?), out (?P<OUT0>.+?), " + ADDON_FIELD
)

# Slice 16: the Enderic Laser's line carries the assembly and the aimed
# position (`target none` until aimed, else `[x, y, z]`). Slice 18 adds the
# break progress and the three mined-item slots. Slice 53 adds the saved
# hunter mode (`hunter hostile|neutral|all`) after the assembly.
LASER = re.compile(
    r"^Enderic Laser at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"assembled (?P<ASSEMBLED>yes|no) core (?P<CORE>.+?) quality (?P<QUALITY>-?\d+), "
    r"hunter (?P<HUNTER>hostile|neutral|all), "
    r"target (?P<TARGET>none|\[[^\]]+\]), progress (?P<PROGRESS>\d+), "
    r"slot0 (?P<SLOT0>.+?), slot1 (?P<SLOT1>.+?), slot2 (?P<SLOT2>.+?), " + ADDON_FIELD
)

FOUNDRY = re.compile(
    r"^Foundry at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"assembled (?P<ASSEMBLED>yes|no) core (?P<CORE>.+?) quality (?P<QUALITY>-?\d+), "
    r"progress (?P<PROGRESS>\d+) recipe (?P<RECIPE>.+?), "
    r"in0 (?P<IN0>.+?), in1 (?P<IN1>.+?), "
    r"out0 (?P<OUT0>.+?), " + ADDON_FIELD
)

# Slice 23: the Addon Splicer's line carries the assembly, its one output
# slot and — when the stack carries one — the tally parsed from its
# `oritech:addon_data` component.
SHRINKER = re.compile(
    r"^Addon Splicer at \[(?P<POS>[^\]]+)\]: "
    r"(?P<ENERGY>\d+)/(?P<CAPACITY>\d+) FE, "
    r"assembled (?P<ASSEMBLED>yes|no) core (?P<CORE>.+?) quality (?P<QUALITY>-?\d+), "
    r"out0 (?P<OUT0>.+?)"
    r"(?: silk (?P<SILK>true|false) yield (?P<YIELD_COUNT>\d+) quarry (?P<QUARRY_COUNT>\d+)"
    r" crop (?P<CROP_TALLY>true|false) fluid (?P<FLUID_TALLY>true|false))?, "
    r"addons (?P<ADDONS>[^\s,]+?), t=(?P<T>\d+)$"
)


def main(argv: list[str]) -> int:
    line = " ".join(argv).strip()
    for kind, pattern in (
        ("generator", GENERATOR),
        ("pulverizer", PULVERIZER),
        ("furnace", FURNACE),
        ("cooler", COOLER),
        ("lava", LAVA),
        ("bio", BIO),
        ("assembler", ASSEMBLER),
        ("centrifuge", CENTRIFUGE),
        ("foundry", FOUNDRY),
        ("grinder", GRINDER),
        ("atomic", ATOMIC),
        ("refinery", REFINERY),
        ("drill", DRILL),
        ("laser", LASER),
        ("shrinker", SHRINKER),
        ("fluid", FLUID),
        ("slot", SLOT),
    ):
        match = pattern.match(line)
        if not match:
            continue
        out = {"ok": 1, "KIND": kind}
        out.update(
            {key: value for key, value in match.groupdict().items() if value is not None}
        )
        if kind == "generator":
            out.setdefault("INPUT", out["FUEL"])
        if kind in ("assembler", "foundry", "atomic", "refinery"):
            # The four input slots are one field each; `INPUT` is the first one,
            # so `machine_holds` can look at the machine like the others.
            out.setdefault("INPUT", out["IN0"])
        for field in FIELDS:
            out.setdefault(field, "")
        for key, value in out.items():
            print(f"{key}={shlex.quote(str(value))}")
        return 0
    print("ok=0")
    return 1


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
