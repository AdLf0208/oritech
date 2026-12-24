// Pure Oritech slice-1 arithmetic (standalone crate lib, injected as
// `crate::game::oritech`). No game access lives here: the Basic Generator's
// burn and FE production, the Pulverizer's recipe/energy/progress machine, the
// recipe JSON read from the pin's custom-recipe table, and the output-room rule.
//
// Upstream (`rearth/oritech` v1.2.13, read for behaviour only):
// - `UpgradableGeneratorBlockEntity.serverTick`: while `progress > 0` and the
//   buffer can fit one production tick, `progress--` and add
//   `energyPerTick * (1 / speedMultiplier)` FE. `BasicGeneratorEntity` loads one
//   input item's `FuelRegistry` burn time into `progress`.
// - `MachineBlockEntity.serverTick`: with a matching recipe and room for its
//   results, if the buffer holds `energyPerTick * efficiency / speed`, spend it,
//   `progress++`, and on `progress >= recipe.getTime() * speed` output the
//   results, shrink one input and reset.
// - `OritechConfig`: generator 50,000 FE / 0 insert / 256 extract / 32 per tick;
//   pulverizer 25,000 FE / 256 insert / 0 extract / 32 per tick.
// See `FINDINGS.md` for the file names and the exact lines of each value.

use crate::json::Value;

/// `OritechConfig.generators.basicGeneratorData.energyCapacity`.
pub const GENERATOR_CAPACITY: i32 = 50_000;
/// ...`.energyPerTick`: FE one burning tick produces.
pub const GENERATOR_ENERGY_PER_TICK: i32 = 32;
/// ...`.maxEnergyExtraction` (`32 * 8`): the most one extraction moves.
pub const GENERATOR_MAX_EXTRACT: i32 = 256;
/// `OritechConfig.processingMachines.pulverizerData.energyCapacity`.
pub const PULVERIZER_CAPACITY: i32 = 25_000;
/// ...`.maxEnergyInsertion` (`32 * 8`): the most one insert moves.
pub const PULVERIZER_MAX_INSERT: i32 = 256;
/// ...`.energyPerTick`: FE one working tick spends.
pub const MACHINE_ENERGY_PER_TICK: i32 = 32;
/// Energy clamped into a buffer.
#[must_use]
pub fn clamp_energy(energy: i32, capacity: i32) -> i32 {
    energy.clamp(0, capacity.max(0))
}

/// The Basic Generator's saved state: the buffer amount, the burning ticks left
/// (upstream's `progress`) and the ticks the last fuel gave (its
/// `currentMaxBurnTime`).
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct Generator {
    /// Stored FE.
    pub energy: i32,
    /// Burning ticks left (`progress`).
    pub progress: i32,
    /// Ticks the last loaded fuel gave (`currentMaxBurnTime`).
    pub max_burn: i32,
}

impl Generator {
    /// An empty, unlit generator.
    #[must_use]
    #[allow(
        dead_code,
        reason = "pure API: the glue builds the state from NBT, the tests use the empty one"
    )]
    pub fn new() -> Self {
        Self::default()
    }

    /// The FE the buffer can still take.
    #[must_use]
    pub fn room(&self) -> i32 {
        GENERATOR_CAPACITY.saturating_sub(self.energy).max(0)
    }

    /// `UpgradableGeneratorBlockEntity.canFitEnergy`: room for one whole
    /// production tick.
    #[must_use]
    pub fn can_fit(&self) -> bool {
        self.room() >= GENERATOR_ENERGY_PER_TICK
    }

    /// Upstream's gate for `tryConsumeInput`: no burn left and room to make FE.
    #[must_use]
    pub fn wants_fuel(&self) -> bool {
        self.progress <= 0 && self.can_fit()
    }

    /// `BasicGeneratorEntity.tryConsumeInput`: take one fuel item's burn time.
    /// False when no fuel is wanted or the item has no burn time.
    pub fn load_fuel(&mut self, burn_time: u32) -> bool {
        if !self.wants_fuel() || !is_fuel(burn_time) {
            return false;
        }
        self.progress = i32::try_from(burn_time).unwrap_or(i32::MAX);
        self.max_burn = self.progress;
        true
    }

    /// One burning tick: the FE added (`0` when not burning or the buffer is
    /// full).
    pub fn tick(&mut self) -> i32 {
        if self.progress <= 0 || !self.can_fit() {
            return 0;
        }
        self.progress -= 1;
        self.energy += GENERATOR_ENERGY_PER_TICK;
        GENERATOR_ENERGY_PER_TICK
    }
}

/// What one tick of the Pulverizer did.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Step {
    /// No recipe (or a blocked output): progress resets, no FE is spent.
    Idle,
    /// Out of FE: progress is kept, as upstream keeps the timer.
    Starved,
    /// One tick closer to the operation.
    Working,
    /// The operation finished this tick; progress is back to 0.
    Finished,
}

/// The work a tick may advance: the recipe's id and its `time` in ticks.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Work<'a> {
    /// The recipe id, as the custom-recipe table names it.
    pub id: &'a str,
    /// `time` from the recipe file, in ticks.
    pub time: u32,
}

/// The Pulverizer's state: the buffer, the progress toward the current recipe
/// and the recipe it belongs to (upstream's `progress` and `currentRecipe`).
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Pulverizer {
    /// Stored FE.
    pub energy: i32,
    /// Ticks done toward the current recipe.
    pub progress: u32,
    /// The recipe being worked on; empty when none.
    pub recipe: String,
}

impl Pulverizer {
    /// An empty pulverizer.
    #[must_use]
    #[allow(
        dead_code,
        reason = "pure API: the glue builds the state from NBT, the tests use the empty one"
    )]
    pub fn new() -> Self {
        Self::default()
    }

    /// One server tick. `work` is `None` when the input has no matching recipe
    /// or its results do not fit the output slots.
    pub fn tick(&mut self, work: Option<Work<'_>>) -> Step {
        self.tick_with(work, MACHINE_ENERGY_PER_TICK)
    }

    /// One server tick at an addon's per-tick cost.
    pub fn tick_with(&mut self, work: Option<Work<'_>>, cost: i32) -> Step {
        advance(
            &mut self.energy,
            &mut self.progress,
            &mut self.recipe,
            work,
            cost,
        )
    }
}

/// One entry of a pulverizer recipe's `results` list.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RecipeResult {
    /// The item id the file names.
    pub item: String,
    /// How many it produces (at least 1).
    pub count: i32,
}

/// An `oritech:pulverizer` recipe, read from the pin's custom-recipe table.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PulverizerRecipe {
    /// The recipe id.
    pub id: String,
    /// Its ingredient, as the pin's `native_recipe_ingredient` reads it.
    pub ingredient: Value,
    /// Its results, in file order.
    pub results: Vec<RecipeResult>,
    /// `time`, in ticks.
    pub time: u32,
}

/// Why a pulverizer recipe's JSON was refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RecipeError {
    /// The JSON did not parse or has no `type`.
    Unreadable,
    /// No `ingredients`, or not exactly one (the pulverizer has one input slot).
    WrongInputCount,
    /// No `results`, or more than the two output slots.
    WrongResultCount,
    /// A result without an item id or with a count outside 1..=99.
    BadResult,
    /// No positive `time`.
    BadTime,
}

impl std::fmt::Display for RecipeError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::Unreadable => "unreadable JSON",
            Self::WrongInputCount => "not exactly one ingredient",
            Self::WrongResultCount => "no result or more than two",
            Self::BadResult => "a result without an item id or with a bad count",
            Self::BadTime => "no positive time",
        })
    }
}

impl std::error::Error for RecipeError {}

impl PulverizerRecipe {
    /// Parse one recipe file. The JSON is the pin's custom-recipe JSON, kept as
    /// the data pack wrote it.
    pub fn parse(id: &str, json: &str) -> Result<Self, RecipeError> {
        let value = Value::parse(json).ok_or(RecipeError::Unreadable)?;
        if value.get("type").and_then(Value::as_str).is_none() {
            return Err(RecipeError::Unreadable);
        }
        let ingredients = value
            .get("ingredients")
            .and_then(Value::as_array)
            .ok_or(RecipeError::WrongInputCount)?;
        if ingredients.len() != 1 {
            return Err(RecipeError::WrongInputCount);
        }
        let ingredient = ingredient_json(&ingredients[0]);
        let results = value
            .get("results")
            .and_then(Value::as_array)
            .ok_or(RecipeError::WrongResultCount)?;
        if results.is_empty() || results.len() > 2 {
            return Err(RecipeError::WrongResultCount);
        }
        let mut parsed = Vec::with_capacity(results.len());
        for entry in results {
            let item = entry
                .get("id")
                .and_then(Value::as_str)
                .filter(|item| !item.is_empty())
                .ok_or(RecipeError::BadResult)?;
            let count = entry.get("count").and_then(Value::as_i64).unwrap_or(1);
            if !(1..=99).contains(&count) {
                return Err(RecipeError::BadResult);
            }
            parsed.push(RecipeResult {
                item: item.to_owned(),
                count: count as i32,
            });
        }
        let time = value
            .get("time")
            .and_then(Value::as_u64)
            .filter(|time| *time > 0)
            .ok_or(RecipeError::BadTime)?;
        Ok(Self {
            id: id.to_owned(),
            ingredient,
            results: parsed,
            time: u32::try_from(time).unwrap_or(u32::MAX),
        })
    }
}

/// A 1.21.1 ingredient (`{"item": …}` / `{"tag": …}` / a list) as the pin's
/// `native_recipe_ingredient` names it (`"id"` / `"#tag"` / a list).
#[must_use]
pub fn ingredient_json(value: &Value) -> Value {
    match value {
        Value::Object(object) => {
            if let Some(item) = object.get("item").and_then(Value::as_str) {
                Value::String(item.to_owned())
            } else if let Some(tag) = object.get("tag").and_then(Value::as_str) {
                Value::String(format!("#{tag}"))
            } else {
                value.clone()
            }
        }
        Value::Array(entries) => Value::Array(entries.iter().map(ingredient_json).collect()),
        _ => value.clone(),
    }
}

/// Whether `result` fits an output slot holding `slot` (item id and count). An
/// empty slot fits the result only when the whole result fits one stack: the
/// recipe parser accepts 1..=99, and `grow_output` cannot write past the item's
/// limit without silently losing the difference.
#[must_use]
pub fn output_fits(slot: Option<(&str, i32)>, result: &RecipeResult, max_stack: i32) -> bool {
    match slot {
        None => result.count >= 0 && result.count <= max_stack,
        Some((item, count)) => item == result.item && count + result.count <= max_stack,
    }
}

/// `MachineBlockEntity.canOutputRecipe`: every result must fit its own output
/// slot (slot 1 then slot 2).
#[must_use]
pub fn can_output(
    recipe: &PulverizerRecipe,
    outputs: [Option<(&str, i32)>; 2],
    max_stack: impl Fn(&str) -> i32,
) -> bool {
    recipe
        .results
        .iter()
        .zip(outputs)
        .all(|(result, slot)| output_fits(slot, result, max_stack(&result.item)))
}

/// The burn steps a fuel item gives: its burn time in ticks (`FuelRegistry`),
/// zero for a non-fuel.
#[must_use]
pub fn is_fuel(burn_time: u32) -> bool {
    burn_time > 0
}

/// The count an input slot keeps after one item is consumed: `None` when the
/// last item went, because an empty stack is `None` and the SDK refuses a stack
/// of zero. Writing the input back unchanged would leave the item in the slot
/// while the operation's output was already granted, so the machine would make
/// output from the same item on every operation.
#[must_use]
pub fn after_consuming(count: u32) -> Option<u32> {
    count.checked_sub(1).filter(|left| *left > 0)
}

/// `OritechConfig.processingMachines.furnaceData.energyCapacity` (slice 2).
pub const FURNACE_CAPACITY: i32 = 10_000;
/// ...`.maxEnergyInsertion` (`32 * 8`).
pub const FURNACE_MAX_INSERT: i32 = 256;
/// ...`.energyPerTick`: the config's own figure (the usage below is derived from it).
pub const FURNACE_ENERGY_PER_TICK: i32 = 32;
/// ...`.speedMultiplier`: relative to a vanilla furnace, so `0.5` is twice as fast.
pub const FURNACE_SPEED: f64 = 0.5;
/// `PoweredFurnaceBlockEntity.getCorePositions`: the one core, one block above.
pub const CORE_OFFSET: [i32; 3] = [0, 1, 0];
/// `BlockContent.MACHINE_CORE_1..MACHINE_CORE_7`, in tier order: the blocks a
/// multiblock machine assembles from, and their `MachineCoreBlock` quality.
pub const CORES: [&str; 7] = [
    "oritech:machine_core_1",
    "oritech:machine_core_2",
    "oritech:machine_core_3",
    "oritech:machine_core_4",
    "oritech:machine_core_5",
    "oritech:machine_core_6",
    "oritech:machine_core_7",
];

/// A machine core's quality: `MachineCoreBlock(…, n)`'s `n`, `None` for any
/// other block.
#[must_use]
pub fn core_quality(block: &str) -> Option<i32> {
    CORES
        .iter()
        .position(|core| *core == block)
        .and_then(|index| i32::try_from(index).ok())
        .map(|index| index + 1)
}

/// The ticks a smelt of `cooking_time` takes here:
/// `PoweredFurnaceBlockEntity.furnaceCraftingFinished`'s
/// `progress >= cookingTime * speedMultiplier`, never below one tick.
#[must_use]
pub fn furnace_ticks(cooking_time: u32) -> u32 {
    let ticks = (f64::from(cooking_time) * FURNACE_SPEED) as u32;
    ticks.max(1)
}

/// `PoweredFurnaceBlockEntity.calculateEnergyUsage`:
/// `energyPerTick * efficiency * (1 / speed) / 2`, with both multipliers at
/// their no-addon defaults (efficiency 1, furniture speed 0.5).
#[must_use]
pub fn furnace_energy_usage() -> i32 {
    // 32 * 1 * (1 / 0.5) / 2 = 32, but written as the jar writes it so a config
    // change moves one place, not two.
    let usage = f64::from(FURNACE_ENERGY_PER_TICK) * (1.0 / FURNACE_SPEED) / 2.0;
    usage as i32
}

/// The step both processing machines take (`MachineBlockEntity.serverTick` /
/// `PoweredFurnaceBlockEntity.serverTick`): no work resets the progress, a
/// starved machine keeps it, a working tick spends `cost` FE, and the
/// operation finishes at `work.time`. One body, so the two machines cannot
/// drift apart.
fn advance(
    energy: &mut i32,
    progress: &mut u32,
    recipe: &mut String,
    work: Option<Work<'_>>,
    cost: i32,
) -> Step {
    let Some(work) = work else {
        *progress = 0;
        recipe.clear();
        return Step::Idle;
    };
    if *recipe != work.id {
        *progress = 0;
        recipe.clear();
        recipe.push_str(work.id);
    }
    if *energy < cost {
        return Step::Starved;
    }
    *energy -= cost;
    *progress += 1;
    if *progress >= work.time.max(1) {
        *progress = 0;
        Step::Finished
    } else {
        Step::Working
    }
}

/// The Powered Furnace's state: the buffer, the progress toward the current
/// smelt and the recipe it belongs to — the same three values the Pulverizer
/// keeps, because the pin's machines advance one way.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Furnace {
    /// Stored FE.
    pub energy: i32,
    /// Ticks done toward the current smelt.
    pub progress: u32,
    /// The recipe being worked on; empty when none.
    pub recipe: String,
}

impl Furnace {
    /// An empty furnace.
    #[must_use]
    #[allow(
        dead_code,
        reason = "pure API: the glue builds the state from NBT, the tests use the empty one"
    )]
    pub fn new() -> Self {
        Self::default()
    }

    /// One server tick. `work` is `None` when the input has no smelting recipe,
    /// its output does not fit, or the machine is not assembled.
    pub fn tick(&mut self, work: Option<Work<'_>>) -> Step {
        self.tick_with(work, furnace_energy_usage())
    }

    /// One server tick at an addon's per-tick cost.
    pub fn tick_with(&mut self, work: Option<Work<'_>>, cost: i32) -> Step {
        advance(
            &mut self.energy,
            &mut self.progress,
            &mut self.recipe,
            work,
            cost,
        )
    }
}

/// Why a smelting recipe's JSON was refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SmeltError {
    /// The JSON did not parse or has no `type`.
    Unreadable,
    /// No `ingredient`.
    BadIngredient,
    /// No `result` with an item id, or a count outside 1..=99.
    BadResult,
    /// A `cookingtime` that is not a positive number.
    BadTime,
}

impl std::fmt::Display for SmeltError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::Unreadable => "unreadable JSON",
            Self::BadIngredient => "no ingredient",
            Self::BadResult => "no result with an item id, or a bad count",
            Self::BadTime => "a cooking time that is not positive",
        })
    }
}

impl std::error::Error for SmeltError {}

/// One `minecraft:smelting` recipe, read from the game's own recipe table.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SmeltingRecipe {
    /// The recipe id, as the table names it.
    pub id: String,
    /// Its ingredient, as the pin's `recipe_ingredient` reads it.
    pub ingredient: Value,
    /// Its one result.
    pub result: RecipeResult,
    /// `cookingtime`, in ticks (vanilla's 200 when the file leaves it out).
    pub cooking_time: u32,
}

impl SmeltingRecipe {
    /// Parse one `minecraft:smelting` recipe file: `{type, cookingtime,
    /// ingredient, result}`, the 26.3 shape (a bare id, a list, `{item}` or
    /// `{tag}` for the ingredient; `{id, count}` for the result).
    pub fn parse(id: &str, json: &str) -> Result<Self, SmeltError> {
        let value = Value::parse(json).ok_or(SmeltError::Unreadable)?;
        if value.get("type").and_then(Value::as_str).is_none() {
            return Err(SmeltError::Unreadable);
        }
        let raw = value.get("ingredient").ok_or(SmeltError::BadIngredient)?;
        let ingredient = ingredient_json(raw);
        if matches!(&ingredient, Value::Array(entries) if entries.is_empty()) {
            return Err(SmeltError::BadIngredient);
        }
        let result = value.get("result").ok_or(SmeltError::BadResult)?;
        let item = ["id", "item"]
            .iter()
            .find_map(|key| result.get(key).and_then(Value::as_str))
            .filter(|item| !item.is_empty())
            .ok_or(SmeltError::BadResult)?;
        let count = result.get("count").and_then(Value::as_i64).unwrap_or(1);
        if !(1..=99).contains(&count) {
            return Err(SmeltError::BadResult);
        }
        // `SmeltingRecipe.getCookingTime`'s default is 200 ticks; a file that
        // names a time must name a usable one.
        let cooking_time = match value.get("cookingtime") {
            None => 200,
            Some(time) => time
                .as_u64()
                .filter(|time| *time > 0)
                .ok_or(SmeltError::BadTime)?,
        };
        Ok(Self {
            id: id.to_owned(),
            ingredient,
            result: RecipeResult {
                item: item.to_owned(),
                count: i32::try_from(count).unwrap_or(1),
            },
            cooking_time: u32::try_from(cooking_time).unwrap_or(u32::MAX),
        })
    }
}

// ---------------------------------------------------------------------------
// Slice 3: the Industrial Chiller (`oritech:cooler_block`)
// ---------------------------------------------------------------------------

/// `OritechConfig.processingMachines.coolerData.energyCapacity`.
pub const COOLER_CAPACITY: i32 = 50_000;
/// ...`.maxEnergyInsertion` (`32 * 8`): the most one insert moves.
pub const COOLER_MAX_INSERT: i32 = 256;
/// ...`.energyPerTick`: the config's own figure (the usage below is derived
/// from it).
pub const COOLER_ENERGY_PER_TICK: i32 = 32;
/// `CoolerBlockEntity.fluidStorage` = `new SimpleFluidStorage(4 * bucketAmount())`:
/// the machine's one tank, in millibuckets.
pub const COOLER_TANK: i32 = 4_000;
/// `CoolerBlockEntity.getCorePositions`: the one core, one block to the north
/// (`Vec3i(0, 0, -1)`) — a different offset from the furnace's core, which is
/// why the assembly reads it per machine.
pub const COOLER_CORE_OFFSET: [i32; 3] = [0, 0, -1];
/// `CoolerBlockEntity.processCraftInstance`'s fit rule: the output slot's count
/// plus the result's must not pass 64. Upstream compares against a literal 64,
/// not the item's stack size.
pub const COOLER_OUTPUT_LIMIT: i32 = 64;

/// `CoolerBlockEntity.calculateEnergyUsage` with its no-addon multipliers
/// (`energyPerTick * efficiency(1) * (1 / speed(1))`). A cold biome halves both
/// multipliers, which leaves the usage where it is and halves the duration; the
/// pin has no biome read for a mod, so both are the warm figures here
/// (`notes.md`, *Deviations (slice 3)*).
#[must_use]
pub fn cooler_energy_usage() -> i32 {
    COOLER_ENERGY_PER_TICK
}

/// The ticks one craft of `time` takes here: `checkCraftingFinished`'s
/// `progress >= time * speed`, never below one tick.
#[must_use]
pub fn cooler_ticks(time: u32) -> u32 {
    time.max(1)
}

/// A recipe's fluid input: `FluidIngredient`'s `fluid` (an id, or `#tag` for a
/// tag) and its `amount`, a bucket when the file leaves the amount out.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FluidInput {
    /// The fluid id, or `#tag` when the file names a tag.
    pub fluid: String,
    /// Millibuckets one craft takes.
    pub amount: i32,
}

impl FluidInput {
    /// Whether the file named a tag rather than one fluid.
    #[must_use]
    pub fn is_tag(&self) -> bool {
        self.fluid.starts_with('#')
    }

    /// The tag name without its leading `#`, when the file named a tag.
    ///
    /// `FluidIngredient`'s `#tag` form is flattened to a bare name the tag
    /// service takes (`c:naphtha`, `minecraft:water`).
    #[must_use]
    pub fn tag(&self) -> Option<&str> {
        self.fluid.strip_prefix('#').filter(|tag| !tag.is_empty())
    }
}

/// `CentrifugeBlockEntity.recipeInputMatchesTank`, the test the cooler reuses: a
/// recipe that needs no fluid always matches; otherwise the tank must hold that
/// fluid and at least the amount.
///
/// A `#tag` input is resolved through `membership`, which the glue answers from
/// the pin's own fluid-tag query (`TagsHost::fluid_in_tag`, the merged tags
/// `FluidState.is(TagKey)` reads). This is the rule the pin could not express
/// before `11cd443`; see [`tank_matches`] for the id-only shorthand.
#[must_use]
pub fn tank_matches_where(
    tank: Option<(&str, i32)>,
    input: &FluidInput,
    membership: impl Fn(&str, &str) -> bool,
) -> bool {
    if input.amount <= 0 {
        return true;
    }
    if input.fluid.is_empty() {
        return false;
    }
    let Some((fluid, amount)) = tank else {
        return false;
    };
    if amount < input.amount {
        return false;
    }
    match input.tag() {
        // A tag input: the tank's fluid must be a member of that tag.
        Some(tag) => membership(fluid, tag),
        None => fluid == input.fluid,
    }
}

/// [`tank_matches_where`] for a caller with no tag service: an id input matches,
/// a `#tag` input does not, because nothing here can expand it.
///
/// The machines all call [`tank_matches_where`] with the host's own query; this
/// shorthand exists for the pure rules that only ever see ids, and it is what
/// keeps a tag from silently matching "any fluid" when no service is available.
#[must_use]
pub fn tank_matches(tank: Option<(&str, i32)>, input: &FluidInput) -> bool {
    tank_matches_where(tank, input, |_, _| false)
}

/// `CoolerBlockEntity.processCraftInstance`: the whole result must fit the one
/// output slot — the same item, and `count + result.count <= 64`.
#[must_use]
pub fn cooler_output_fits(output: Option<(&str, i32)>, result: &RecipeResult) -> bool {
    let budget = COOLER_OUTPUT_LIMIT.max(0);
    if result.count <= 0 || result.count > budget {
        return false;
    }
    match output {
        None => true,
        Some((item, count)) => {
            item == result.item && count.max(0).saturating_add(result.count) <= budget
        }
    }
}

/// The tank's amount after one craft takes `needed`: `None` when the craft took
/// the last of it, because an empty tank is written as `minecraft:empty`.
#[must_use]
pub fn after_draining(amount: i32, needed: i32) -> Option<i32> {
    let left = amount.saturating_sub(needed);
    (left > 0).then_some(left)
}

/// Why a cooler recipe's JSON was refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CoolerError {
    /// The JSON did not parse or has no `type`.
    Unreadable,
    /// No `fluidInput`, or a fluid input with no fluid id.
    BadFluid,
    /// No result with an item id, a count outside 1..=99, or more than one
    /// result (the cooler has one output slot).
    BadResult,
    /// No positive `time`.
    BadTime,
}

impl std::fmt::Display for CoolerError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::Unreadable => "unreadable JSON",
            Self::BadFluid => "no fluid input",
            Self::BadResult => "no result with an item id, a bad count, or more than one",
            Self::BadTime => "no positive time",
        })
    }
}

impl std::error::Error for CoolerError {}

/// One `oritech:cooler` recipe: a fluid in, one item out, in `time` ticks.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CoolerRecipe {
    /// The recipe id.
    pub id: String,
    /// The fluid it takes.
    pub fluid: FluidInput,
    /// Its one result.
    pub result: RecipeResult,
    /// `time`, in ticks.
    pub time: u32,
}

impl CoolerRecipe {
    /// Parse one `oritech:cooler` file: `{type, fluidInput: {fluid, amount?},
    /// results: [{id, count}], time}`.
    pub fn parse(id: &str, json: &str) -> Result<Self, CoolerError> {
        let value = Value::parse(json).ok_or(CoolerError::Unreadable)?;
        if value.get("type").and_then(Value::as_str).is_none() {
            return Err(CoolerError::Unreadable);
        }
        // `FluidIngredient.CODEC`: `fluid` is an id or `#tag`, and `amount`
        // defaults to one bucket when the file leaves it out.
        let fluid = parse_fluid_input(value.get("fluidInput").unwrap_or(&Value::Null))
            .ok_or(CoolerError::BadFluid)?;
        // The cooler has one output slot: one result, or the recipe cannot run.
        let results = value
            .get("results")
            .and_then(Value::as_array)
            .ok_or(CoolerError::BadResult)?;
        if results.len() != 1 {
            return Err(CoolerError::BadResult);
        }
        let entry = &results[0];
        let item = entry
            .get("id")
            .and_then(Value::as_str)
            .filter(|item| !item.is_empty())
            .ok_or(CoolerError::BadResult)?;
        let count = entry.get("count").and_then(Value::as_i64).unwrap_or(1);
        if !(1..=99).contains(&count) {
            return Err(CoolerError::BadResult);
        }
        let time = value
            .get("time")
            .and_then(Value::as_u64)
            .filter(|time| *time > 0)
            .ok_or(CoolerError::BadTime)?;
        Ok(Self {
            id: id.to_owned(),
            fluid,
            result: RecipeResult {
                item: item.to_owned(),
                count: i32::try_from(count).unwrap_or(1),
            },
            time: u32::try_from(time).unwrap_or(u32::MAX),
        })
    }
}

/// `FluidIngredient.CODEC`'s `{fluid, amount?}`: a fluid id or `#tag`, and the
/// amount, a bucket when the file leaves it out. Shared by the cooler's and the
/// lava generator's files, which name the same object.
fn parse_fluid_input(input: &Value) -> Option<FluidInput> {
    let input = input.as_object()?;
    let fluid = input
        .get("fluid")
        .and_then(Value::as_str)
        .filter(|fluid| !fluid.is_empty())?;
    let amount = match input.get("amount") {
        None => 1_000,
        Some(amount) => amount.as_i64().filter(|amount| *amount > 0)?,
    };
    Some(FluidInput {
        fluid: fluid.to_owned(),
        amount: i32::try_from(amount).unwrap_or(i32::MAX),
    })
}

/// The Industrial Chiller's state: the buffer, the progress toward the current
/// craft and the recipe it belongs to — the same three values the Pulverizer and
/// the Furnace keep, because the pin's machines advance one way.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Cooler {
    /// Stored FE.
    pub energy: i32,
    /// Ticks done toward the current craft.
    pub progress: u32,
    /// The recipe being worked on; empty when none.
    pub recipe: String,
}

impl Cooler {
    /// An empty, unassembled chiller's state.
    #[must_use]
    #[allow(
        dead_code,
        reason = "pure API: the glue builds the state from NBT, the tests use the empty one"
    )]
    pub fn new() -> Self {
        Self::default()
    }

    /// One server tick. `work` is `None` when the tank does not hold a recipe's
    /// fluid, its output does not fit, or the machine is not assembled.
    pub fn tick(&mut self, work: Option<Work<'_>>) -> Step {
        self.tick_with(work, cooler_energy_usage())
    }

    /// One server tick at an addon's per-tick cost.
    pub fn tick_with(&mut self, work: Option<Work<'_>>, cost: i32) -> Step {
        advance(
            &mut self.energy,
            &mut self.progress,
            &mut self.recipe,
            work,
            cost,
        )
    }
}

// ---------------------------------------------------------------------------
// Slice 4: the Lava Generator (`oritech:lava_generator_block`)
// ---------------------------------------------------------------------------

/// `OritechConfig.generators.lavaGeneratorData.energyCapacity`.
pub const LAVA_CAPACITY: i32 = 100_000;
/// ...`.maxEnergyExtraction` (`64 * 8`): the most one extraction moves.
pub const LAVA_MAX_EXTRACT: i32 = 512;
/// ...`.energyPerTick`: FE one burning tick produces.
pub const LAVA_ENERGY_PER_TICK: i32 = 64;
/// `FluidMultiblockGeneratorBlockEntity.fluidStorage` =
/// `new SimpleFluidStorage(4 * bucketAmount())`: the machine's one tank.
pub const LAVA_TANK: i32 = 4_000;
/// `LavaGeneratorEntity.getCorePositions`: the one core, one block above the
/// controller — the furnace's offset, not the chiller's.
pub const LAVA_CORE_OFFSET: [i32; 3] = [0, 1, 0];

/// One energy target: the offset from the generator and the face of the target
/// whose handler is queried.
pub type EnergyTarget = ([i32; 3], [i32; 3]);

/// `LavaGeneratorEntity.getOutputTargets`, as (offset, the face the target's
/// handler is queried from). It is not the six neighbours: the four horizontal
/// positions are repeated one block up, the top target is two blocks up, and a
/// target directly above is absent (upstream pushes there through the pair at
/// `(0, 2, 0)` instead).
pub const LAVA_OUTPUT_TARGETS: [EnergyTarget; 10] = [
    // pos.above(2), DOWN
    ([0, 2, 0], [0, -1, 0]),
    // pos.below(), DOWN
    ([0, -1, 0], [0, -1, 0]),
    // pos.east(), WEST; pos.east().above(), WEST
    ([1, 0, 0], [-1, 0, 0]),
    ([1, 1, 0], [-1, 0, 0]),
    // pos.south(), NORTH; pos.south().above(), NORTH
    ([0, 0, 1], [0, 0, -1]),
    ([0, 1, 1], [0, 0, -1]),
    // pos.west(), EAST; pos.west().above(), EAST
    ([-1, 0, 0], [1, 0, 0]),
    ([-1, 1, 0], [1, 0, 0]),
    // pos.north(), SOUTH; pos.north().above(), SOUTH
    ([0, 0, -1], [0, 0, 1]),
    ([0, 1, -1], [0, 0, 1]),
];

/// The targets `LavaGeneratorEntity.outputEnergy` walks, for the glue.
#[must_use]
pub fn lava_output_targets() -> &'static [EnergyTarget] {
    &LAVA_OUTPUT_TARGETS
}

/// `UpgradableGeneratorBlockEntity.calculateEnergyUsage` for a generator:
/// `energyPerTick * (1 / speedMultiplier)`. With no addon the speed is 1, so a
/// burning tick makes the config's own 64 FE.
#[must_use]
pub fn lava_energy_usage() -> i32 {
    LAVA_ENERGY_PER_TICK
}

/// The ticks one burn of `time` takes here: `progress = recipeTime`, never below
/// one tick.
#[must_use]
pub fn lavagen_ticks(time: u32) -> u32 {
    time.max(1)
}

/// The Lava Generator's saved state: the buffer, the burning ticks left
/// (upstream's `progress`), the ticks the loaded recipe gave
/// (`currentMaxBurnTime`, saved as `storedBurn`) and the recipe being burned.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct LavaGenerator {
    /// Stored FE.
    pub energy: i32,
    /// Burning ticks left (`progress`).
    pub progress: i32,
    /// Ticks the loaded recipe gave (`currentMaxBurnTime`).
    pub max_burn: i32,
    /// The recipe being burned; empty when none.
    pub recipe: String,
}

impl LavaGenerator {
    /// An empty, unlit lava generator.
    #[must_use]
    #[allow(
        dead_code,
        reason = "pure API: the glue builds the state from NBT, the tests use the empty one"
    )]
    pub fn new() -> Self {
        Self::default()
    }

    /// The FE the buffer can still take.
    #[must_use]
    pub fn room(&self) -> i32 {
        LAVA_CAPACITY.saturating_sub(self.energy).max(0)
    }

    /// `UpgradableGeneratorBlockEntity.canFitEnergy`: room for one whole
    /// production tick.
    #[must_use]
    pub fn can_fit(&self) -> bool {
        self.can_fit_amount(LAVA_ENERGY_PER_TICK)
    }

    /// `canFitEnergy` with an addon's own per-tick production.
    #[must_use]
    pub fn can_fit_amount(&self, amount: i32) -> bool {
        self.room() >= amount
    }

    /// Upstream's gate for `tryConsumeInput`: no burn left and room to make FE.
    /// Only then does the tank's recipe load (and its fluid leave the tank).
    #[must_use]
    pub fn wants_recipe(&self) -> bool {
        self.wants_recipe_for(LAVA_ENERGY_PER_TICK)
    }

    /// `wants_recipe` with an addon's own per-tick production.
    #[must_use]
    pub fn wants_recipe_for(&self, amount: i32) -> bool {
        self.progress <= 0 && self.can_fit_amount(amount)
    }

    /// `FluidMultiblockGeneratorBlockEntity.consumeFluidRecipeInput`: the recipe's
    /// time becomes the burn left. False when no burn is wanted.
    pub fn load_recipe(&mut self, ticks: u32, recipe: &str) -> bool {
        self.load_recipe_for(ticks, recipe, LAVA_ENERGY_PER_TICK)
    }

    /// `load_recipe` with an addon's own per-tick production.
    pub fn load_recipe_for(&mut self, ticks: u32, recipe: &str, amount: i32) -> bool {
        if !self.wants_recipe_for(amount) || ticks == 0 {
            return false;
        }
        self.progress = i32::try_from(ticks).unwrap_or(i32::MAX);
        self.max_burn = self.progress;
        self.recipe.clear();
        self.recipe.push_str(recipe);
        true
    }

    /// One burning tick: the FE added (`0` when not burning or the buffer is
    /// full).
    pub fn tick(&mut self) -> i32 {
        self.tick_with(LAVA_ENERGY_PER_TICK)
    }

    /// One burning tick at an addon's own per-tick production.
    pub fn tick_with(&mut self, amount: i32) -> i32 {
        if self.progress <= 0 || !self.can_fit_amount(amount) {
            return 0;
        }
        self.progress -= 1;
        self.energy += amount;
        amount
    }
}

/// Why a `oritech:lava_generator` file was refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LavaGenError {
    /// The JSON did not parse or has no `type`.
    Unreadable,
    /// No `fluidInput`, or a fluid input with no fluid id.
    BadFluid,
    /// No positive `time`.
    BadTime,
}

impl std::fmt::Display for LavaGenError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::Unreadable => "unreadable JSON",
            Self::BadFluid => "no fluid input",
            Self::BadTime => "no positive time",
        })
    }
}

impl std::error::Error for LavaGenError {}

/// One `oritech:lava_generator` recipe: a fluid burnt for `time` ticks with no
/// item input and no item result (`FuelGeneratorRecipe`, the jar's
/// `lavagen/*.json`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LavaGenRecipe {
    /// The recipe id.
    pub id: String,
    /// The fluid it burns.
    pub fluid: FluidInput,
    /// `time`, in ticks.
    pub time: u32,
}

impl LavaGenRecipe {
    /// Parse one `oritech:lava_generator` file:
    /// `{type, fluidInput: {fluid, amount?}, ingredients: [], results: [], time}`.
    pub fn parse(id: &str, json: &str) -> Result<Self, LavaGenError> {
        let value = Value::parse(json).ok_or(LavaGenError::Unreadable)?;
        if value.get("type").and_then(Value::as_str).is_none() {
            return Err(LavaGenError::Unreadable);
        }
        let fluid = parse_fluid_input(value.get("fluidInput").unwrap_or(&Value::Null))
            .ok_or(LavaGenError::BadFluid)?;
        let time = value
            .get("time")
            .and_then(Value::as_u64)
            .filter(|time| *time > 0)
            .ok_or(LavaGenError::BadTime)?;
        Ok(Self {
            id: id.to_owned(),
            fluid,
            time: u32::try_from(time).unwrap_or(u32::MAX),
        })
    }
}

// ---------------------------------------------------------------------------
// The Bio Generator (slice 41)
// ---------------------------------------------------------------------------

/// `OritechConfig.Generators.bioGeneratorData`'s `energyCapacity`: the buffer.
pub const BIO_CAPACITY: i32 = 100_000;
/// ...`.maxEnergyExtraction` (`64 * 8`): the most one extraction moves.
pub const BIO_MAX_EXTRACT: i32 = 512;
/// ...`.energyPerTick`: FE one burning tick produces.
pub const BIO_ENERGY_PER_TICK: i32 = 64;
/// `BioGeneratorEntity.getCorePositions`: the one core, one block above the
/// controller (the furnace's offset, not the chiller's).
pub const BIO_CORE_OFFSET: [i32; 3] = [0, 1, 0];

/// `BioGeneratorEntity.getOutputTargets` walks the same ten targets as
/// `LavaGeneratorEntity.getOutputTargets`: above(2)/below and the four
/// horizontal positions one block up.
pub const BIO_OUTPUT_TARGETS: [EnergyTarget; 10] = LAVA_OUTPUT_TARGETS;

/// The targets `BioGeneratorEntity.outputEnergy` walks, for the glue.
#[must_use]
pub fn bio_output_targets() -> &'static [EnergyTarget] {
    &BIO_OUTPUT_TARGETS
}

/// `UpgradableGeneratorBlockEntity.calculateEnergyUsage` for the bio
/// generator: `energyPerTick * (1 / speedMultiplier)`. With no addon the speed
/// is 1, so a burning tick makes the config's own 64 FE.
#[must_use]
pub fn bio_energy_usage() -> i32 {
    BIO_ENERGY_PER_TICK
}

/// The ticks one biogen burn of `time` takes here: `progress = recipeTime`,
/// never below one tick.
#[must_use]
pub fn biogen_ticks(time: u32) -> u32 {
    time.max(1)
}

/// The Bio Generator's saved state: the buffer, the burning ticks left
/// (upstream's `progress`), the ticks the loaded recipe gave
/// (`currentMaxBurnTime`, saved as `storedBurn`) and the recipe being burned.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct BioGenerator {
    /// Stored FE.
    pub energy: i32,
    /// Burning ticks left (`progress`).
    pub progress: i32,
    /// Ticks the loaded recipe gave (`currentMaxBurnTime`).
    pub max_burn: i32,
    /// The recipe being burned; empty when none.
    pub recipe: String,
}

impl BioGenerator {
    /// An empty, unlit bio generator.
    #[must_use]
    #[allow(
        dead_code,
        reason = "pure API: the glue builds the state from NBT, the tests use the empty one"
    )]
    pub fn new() -> Self {
        Self::default()
    }

    /// The FE the buffer can still take.
    #[must_use]
    pub fn room(&self) -> i32 {
        BIO_CAPACITY.saturating_sub(self.energy).max(0)
    }

    /// `UpgradableGeneratorBlockEntity.canFitEnergy`: room for one whole
    /// production tick.
    #[must_use]
    pub fn can_fit(&self) -> bool {
        self.can_fit_amount(BIO_ENERGY_PER_TICK)
    }

    /// `canFitEnergy` with an addon's own per-tick production.
    #[must_use]
    pub fn can_fit_amount(&self, amount: i32) -> bool {
        self.room() >= amount
    }

    /// Upstream's gate for `tryConsumeInput`: no burn left and room to make FE.
    /// Only then does the input's recipe load (and its item leave the slot).
    #[must_use]
    pub fn wants_recipe(&self) -> bool {
        self.wants_recipe_for(BIO_ENERGY_PER_TICK)
    }

    /// `wants_recipe` with an addon's own per-tick production.
    #[must_use]
    pub fn wants_recipe_for(&self, amount: i32) -> bool {
        self.progress <= 0 && self.can_fit_amount(amount)
    }

    /// `UpgradableGeneratorBlockEntity.tryConsumeInput`: the recipe's time
    /// becomes the burn left. False when no burn is wanted.
    pub fn load_recipe(&mut self, ticks: u32, recipe: &str) -> bool {
        self.load_recipe_for(ticks, recipe, BIO_ENERGY_PER_TICK)
    }

    /// `load_recipe` with an addon's own per-tick production.
    pub fn load_recipe_for(&mut self, ticks: u32, recipe: &str, amount: i32) -> bool {
        if !self.wants_recipe_for(amount) || ticks == 0 {
            return false;
        }
        self.progress = i32::try_from(ticks).unwrap_or(i32::MAX);
        self.max_burn = self.progress;
        self.recipe.clear();
        self.recipe.push_str(recipe);
        true
    }

    /// One burning tick: the FE added (`0` when not burning or the buffer is
    /// full).
    pub fn tick(&mut self) -> i32 {
        self.tick_with(BIO_ENERGY_PER_TICK)
    }

    /// One burning tick at an addon's own per-tick production.
    pub fn tick_with(&mut self, amount: i32) -> i32 {
        if self.progress <= 0 || !self.can_fit_amount(amount) {
            return 0;
        }
        self.progress -= 1;
        self.energy += amount;
        amount
    }
}

/// Why a `oritech:bio_generator` file was refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BioGenError {
    /// The JSON did not parse or has no `type`.
    Unreadable,
    /// No `ingredients`, or not exactly one (the generator has one input slot).
    WrongInputCount,
    /// No positive `time`.
    BadTime,
}

impl std::fmt::Display for BioGenError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::Unreadable => "unreadable JSON",
            Self::WrongInputCount => "not exactly one ingredient",
            Self::BadTime => "no positive time",
        })
    }
}

impl std::error::Error for BioGenError {}

/// One `oritech:bio_generator` recipe: one item ingredient burnt for `time`
/// ticks with no item result (the jar's `biogen/*.json`, `OritechRecipe`'s
/// `ingredients`/`results`/`time` shape with an empty result list).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct BioGenRecipe {
    /// The recipe id.
    pub id: String,
    /// Its ingredient, as the pin's `native_recipe_ingredient` reads it.
    pub ingredient: Value,
    /// `time`, in ticks.
    pub time: u32,
}

impl BioGenRecipe {
    /// Parse one `oritech:bio_generator` file.
    pub fn parse(id: &str, json: &str) -> Result<Self, BioGenError> {
        let value = Value::parse(json).ok_or(BioGenError::Unreadable)?;
        if value.get("type").and_then(Value::as_str).is_none() {
            return Err(BioGenError::Unreadable);
        }
        let ingredients = value
            .get("ingredients")
            .and_then(Value::as_array)
            .ok_or(BioGenError::WrongInputCount)?;
        if ingredients.len() != 1 {
            return Err(BioGenError::WrongInputCount);
        }
        let ingredient = ingredient_json(&ingredients[0]);
        let time = value
            .get("time")
            .and_then(Value::as_u64)
            .filter(|time| *time > 0)
            .ok_or(BioGenError::BadTime)?;
        Ok(Self {
            id: id.to_owned(),
            ingredient,
            time: u32::try_from(time).unwrap_or(u32::MAX),
        })
    }
}

// ---------------------------------------------------------------------------
// The machine addon system (slice 5)
// ---------------------------------------------------------------------------

/// `BlockContent.MACHINE_SPEED_ADDON`: speed ×0.5, efficiency ×1.2 upstream,
/// turned into this port's effective multipliers by [`Addons::gather`].
pub const SPEED_ADDON: &str = "oritech:machine_speed_addon";
/// `BlockContent.MACHINE_EFFICIENCY_ADDON`: efficiency ×0.8.
pub const EFFICIENCY_ADDON: &str = "oritech:machine_efficiency_addon";
/// `BlockContent.MACHINE_PROCESSING_ADDON`: efficiency ×1.5 and one extra
/// chamber.
pub const PROCESSING_ADDON: &str = "oritech:machine_processing_addon";
/// `BlockContent.MACHINE_CAPACITOR_ADDON`: +2,000,000 FE and +2,000 insert.
pub const CAPACITOR_ADDON: &str = "oritech:machine_capacitor_addon";
/// `BlockContent.MACHINE_BURST_ADDON`: 240 burst ticks.
pub const BURST_ADDON: &str = "oritech:machine_burst_addon";
/// `BlockContent.MACHINE_ULTIMATE_ADDON`: speed ×0.25, efficiency ×1.1.
pub const ULTIMATE_ADDON: &str = "oritech:machine_ultimate_addon";
/// `BlockContent.MACHINE_REDSTONE_ADDON`: the Control Unit Addon, whose settings
/// are `AddonSettings.getDefaultSettings()` — a control, not a multiplier.
pub const REDSTONE_ADDON: &str = "oritech:machine_redstone_addon";
/// `BlockContent.MACHINE_FLUID_ADDON`: the Fluid Addon, whose settings are also
/// the neutral default — its effect is the centrifuge's `hasFluidAddon` switch,
/// not a number.
pub const FLUID_ADDON: &str = "oritech:machine_fluid_addon";
/// `BlockContent.MACHINE_HUNTER_ADDON`: the Hunter Addon, whose settings are
/// also the neutral default (`AddonSettings.getDefaultSettings()`, `:254`) —
/// its effect is the laser arm's `hunterAddons` counter, not a number.
pub const HUNTER_ADDON: &str = "oritech:machine_hunter_addon";
/// `BlockContent.QUARRY_ADDON` (`BlockContent.java:249`): the Quarry Addon,
/// whose settings are also the neutral default — its effect is the laser
/// arm's `areaSize` counter, not a number.
pub const QUARRY_ADDON: &str = "oritech:quarry_addon";
/// `BlockContent.MACHINE_YIELD_ADDON` (`:252`): the Yield Addon's settings are
/// likewise neutral — its effect is the arm's fortune level.
pub const YIELD_ADDON: &str = "oritech:machine_yield_addon";
/// `BlockContent.MACHINE_SILK_TOUCH_ADDON` (`:262`): the Silk Touch Addon's
/// settings are neutral too — its effect is the silk drop branch.
pub const SILK_ADDON: &str = "oritech:machine_silk_touch_addon";
/// `BlockContent.CROP_FILTER_ADDON` (`:253`): neutral settings; its effect is
/// the immature-crop refusal in the laser behaviour.
pub const CROP_FILTER_ADDON: &str = "oritech:crop_filter_addon";
/// `BlockContent.MACHINE_COMBI_ADDON` (`BlockContent.java:268`): the Heart of
/// the Machine. Its own settings are the neutral default; what it contributes
/// is the [`ShrunkAddonData`] its block entity stores, which the laser arm
/// reads as all four special counters at once (`:497-502`).
pub const COMBI_ADDON: &str = "oritech:machine_combi_addon";

/// The fifteen addon blocks, in the order the readout names them. The
/// extender (slice 23) is scanned like the others; its multiplications are
/// the neutral default, and its reach is read by the splicer's link (slice
/// 23) and, since slice 27, by the pulverizer's extended scan. On every
/// other machine it still gathers as a neutral block in its base slot.
pub const ADDON_BLOCKS: [&str; 15] = [
    SPEED_ADDON,
    EFFICIENCY_ADDON,
    PROCESSING_ADDON,
    CAPACITOR_ADDON,
    BURST_ADDON,
    ULTIMATE_ADDON,
    REDSTONE_ADDON,
    FLUID_ADDON,
    HUNTER_ADDON,
    QUARRY_ADDON,
    YIELD_ADDON,
    SILK_ADDON,
    CROP_FILTER_ADDON,
    COMBI_ADDON,
    EXTENDER_ADDON,
];

/// `OritechConfig.addonConfig.burstAddonSpeedMultiplier`: a charged burst addon
/// divides the duration by this.
pub const BURST_SPEED_MULTIPLIER: f32 = 8.0;
/// ...`.burstAddonThrottleMultiplier`: an exhausted one multiplies it by this.
pub const BURST_THROTTLE_MULTIPLIER: f32 = 1.2;

/// `MachineAddonBlock.AddonSettings`: what one addon block contributes.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct AddonSettings {
    /// `speedMultiplier` — lower is faster.
    pub speed: f32,
    /// `efficiencyMultiplier` — lower is cheaper.
    pub efficiency: f32,
    /// `addedCapacity`.
    pub capacity_bonus: i32,
    /// `addedInsert`.
    pub insert_bonus: i32,
    /// `chamberCount`.
    pub chambers: u32,
    /// `burstTicks`.
    pub burst_ticks: i32,
}

/// The settings of one of the six default addon blocks, `None` for any other
/// block (the other addon kinds belong to machine families this port does not
/// carry).
#[must_use]
pub fn addon_settings(block: &str) -> Option<AddonSettings> {
    /// `AddonSettings.getDefaultSettings`' neutral entry.
    const PLAIN: AddonSettings = AddonSettings {
        speed: 1.0,
        efficiency: 1.0,
        capacity_bonus: 0,
        insert_bonus: 0,
        chambers: 0,
        burst_ticks: 0,
    };
    let settings = match block {
        // `withSpeedMultiplier(speedAddonSpeed)` / `withEfficiencyMultiplier(speedAddonEfficiency)`.
        SPEED_ADDON => AddonSettings {
            speed: 0.5,
            efficiency: 1.2,
            ..PLAIN
        },
        // `withEfficiencyMultiplier(efficiencyAddonEfficiency)`.
        EFFICIENCY_ADDON => AddonSettings {
            efficiency: 0.8,
            ..PLAIN
        },
        // `withEfficiencyMultiplier(chamberAddonEfficiency).withChambers(1)`.
        PROCESSING_ADDON => AddonSettings {
            efficiency: 1.5,
            chambers: 1,
            ..PLAIN
        },
        // `withAddedCapacity(2_000_000).withAddedInsert(2_000)`.
        CAPACITOR_ADDON => AddonSettings {
            capacity_bonus: 2_000_000,
            insert_bonus: 2_000,
            ..PLAIN
        },
        // `withBurstTicks(burstAddonTicks)`.
        BURST_ADDON => AddonSettings {
            burst_ticks: 240,
            ..PLAIN
        },
        // `withSpeedMultiplier(ultimateAddonSpeed).withEfficiencyMultiplier(ultimateAddonEfficiency)`.
        ULTIMATE_ADDON => AddonSettings {
            speed: 0.25,
            efficiency: 1.1,
            ..PLAIN
        },
        // `BlockContent.MACHINE_REDSTONE_ADDON = new RedstoneAddonBlock(…,
        // AddonSettings.getDefaultSettings()…)`: a control unit contributes no
        // multiplier; its effect is the machine-wide gate below.
        REDSTONE_ADDON => PLAIN,
        // `BlockContent.MACHINE_FLUID_ADDON = new MachineAddonBlock(…,
        // AddonSettings.getDefaultSettings()…)`: a switch, not a multiplier.
        FLUID_ADDON => PLAIN,
        // `BlockContent.MACHINE_HUNTER_ADDON = new MachineAddonBlock(…,
        // AddonSettings.getDefaultSettings()…)` (`BlockContent.java:254`):
        // a counter the arm reads, not a multiplier.
        HUNTER_ADDON => PLAIN,
        // `BlockContent.QUARRY_ADDON` / `MACHINE_YIELD_ADDON` /
        // `CROP_FILTER_ADDON` / `MACHINE_SILK_TOUCH_ADDON`
        // (`BlockContent.java:249,252,253,262`): each a counter or switch the
        // laser arm reads, not a multiplier.
        QUARRY_ADDON => PLAIN,
        YIELD_ADDON => PLAIN,
        SILK_ADDON => PLAIN,
        CROP_FILTER_ADDON => PLAIN,
        // `BlockContent.MACHINE_COMBI_ADDON` (`:268`) registers with the
        // default settings too; its stored tally is what a machine reads.
        COMBI_ADDON => PLAIN,
        // `BlockContent.MACHINE_EXTENDER` (`:258`): default settings with the
        // extender flag — neutral numbers, reach only.
        EXTENDER_ADDON => PLAIN,
        _ => return None,
    };
    Some(settings)
}

/// `OritechConfig.additiveAddons`' two branches.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AddonMode {
    /// The shipped default: each addon's *bonus* is added, then converted back
    /// to a multiplier.
    Additive,
    /// `additiveAddons = false`: the settings multiply each other directly.
    Multiplicative,
}

/// The jar's shipped default (`OritechConfig.additiveAddons`, `.define(…, true)`).
pub const ADDON_MODE: AddonMode = AddonMode::Additive;

/// `BaseAddonData`: the effective multipliers and bonuses one machine gathered
/// from its connected addons.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Addons {
    /// The effective speed multiplier (lower is faster).
    pub speed: f32,
    /// The effective efficiency multiplier (lower is cheaper).
    pub efficiency: f32,
    /// `energyBonusCapacity`.
    pub capacity_bonus: i32,
    /// `energyBonusTransfer`.
    pub insert_bonus: i32,
    /// `extraChambers`.
    pub chambers: u32,
    /// `maxBurstTicks`.
    pub burst_ticks: i32,
}

impl Default for Addons {
    fn default() -> Self {
        Self {
            speed: 1.0,
            efficiency: 1.0,
            capacity_bonus: 0,
            insert_bonus: 0,
            chambers: 0,
            burst_ticks: 0,
        }
    }
}

impl Addons {
    /// `MachineAddonController.gatherAddonStats`: the six default blocks'
    /// settings, combined the way the jar's config picks.
    #[must_use]
    pub fn gather(blocks: &[&str], mode: AddonMode) -> Self {
        let mut gathered = Self::default();
        let mut speed = 1.0_f32;
        let mut efficiency = 1.0_f32;
        for block in blocks {
            let Some(settings) = addon_settings(block) else {
                continue;
            };
            match mode {
                AddonMode::Additive => {
                    speed += 1.0 - settings.speed;
                    efficiency += 1.0 - settings.efficiency;
                }
                AddonMode::Multiplicative => {
                    speed *= settings.speed;
                    efficiency *= settings.efficiency;
                }
            }
            gathered.capacity_bonus = gathered
                .capacity_bonus
                .saturating_add(settings.capacity_bonus);
            gathered.insert_bonus = gathered.insert_bonus.saturating_add(settings.insert_bonus);
            gathered.chambers = gathered.chambers.saturating_add(settings.chambers);
            gathered.burst_ticks = gathered.burst_ticks.saturating_add(settings.burst_ticks);
        }
        if mode == AddonMode::Additive {
            // The conversion back to a multiplier. A non-positive accumulator
            // would divide by zero, which no shipped settings reach; the guard
            // keeps a bad config from producing NaN.
            let efficiency_change = efficiency - 1.0;
            speed = if speed > 0.0 { 1.0 / speed } else { f32::MAX };
            efficiency = if efficiency > 0.0 {
                1.0 / efficiency
            } else {
                f32::MAX
            };
            if efficiency_change < 0.0 {
                efficiency = 1.0 + efficiency_change.abs();
            }
        }
        Self {
            speed,
            efficiency,
            ..gathered
        }
    }

    /// `getDefaultCapacity() + energyBonusCapacity`.
    #[must_use]
    pub fn capacity(&self, base: i32) -> i32 {
        base.saturating_add(self.capacity_bonus)
    }

    /// `getDefaultInsertRate() + energyBonusTransfer`.
    #[must_use]
    pub fn insert(&self, base: i32) -> i32 {
        base.saturating_add(self.insert_bonus)
    }
}

/// The addon positions of one machine: `getAddonSlots` (world offsets, not
/// rotated by a facing this port does not model). The basic generator has none.
#[must_use]
pub fn addon_slots(block: &str) -> &'static [[i32; 3]] {
    match block {
        "oritech:pulverizer_block" => &[[1, 0, 0]],
        "oritech:powered_furnace_block" => &[[0, -1, 0]],
        "oritech:cooler_block" => &[[0, 0, -2]],
        "oritech:lava_generator_block" => &[[1, 0, 0], [1, 1, 0]],
        // `BioGeneratorEntity.getAddonSlots`: [(1, 0, 0), (1, 1, 0)].
        "oritech:bio_generator_block" => &[[1, 0, 0], [1, 1, 0]],
        "oritech:assembler_block" => &[[0, 0, -1], [0, 0, 2], [1, 0, 0]],
        "oritech:centrifuge_block" => &[[0, 0, -1], [0, 0, 1]],
        "oritech:foundry_block" => &[[0, 0, -1], [0, 0, 2]],
        "oritech:laser_arm_block" => &[LASER_ARM_ADDON_OFFSET],
        // `ShrinkerBlockEntity.getAddonSlots` (`:306-310`): the one base
        // slot an extender can be clicked into; its neighbours are offered
        // by the extender rule in `splicer_connected`, not here.
        "oritech:shrinker_block" => &[SHRINKER_ADDON_OFFSET],
        _ => &[],
    }
}

/// The readout's addon field: `none`, or the connected blocks' short names in
/// [`ADDON_BLOCKS`] order (`speed+capacitor`).
#[must_use]
pub fn addon_names(blocks: &[&str]) -> String {
    let short = [
        "speed",
        "efficiency",
        "processing",
        "capacitor",
        "burst",
        "ultimate",
        "redstone",
        "fluid",
        "hunter",
        "quarry",
        "yield",
        "silk",
        "crop",
        "combi",
        "extender",
    ];
    let names: Vec<&str> = ADDON_BLOCKS
        .iter()
        .zip(short)
        .filter(|(block, _)| blocks.contains(block))
        .map(|(_, name)| name)
        .collect();
    if names.is_empty() {
        "none".to_owned()
    } else {
        names.join("+")
    }
}

/// `MachineBlockEntity.onRedstoneEvent` as the Control Unit Addon drives it:
/// `RedstoneAddonBlock.neighborChanged` reads `world.hasNeighborSignal(pos)` and
/// pushes the answer to its controller, which sets `disabledViaRedstone`. A fresh
/// addon's mode is `RedstoneMode.INPUT_CONTROL` — the shipped default — so a
/// *connected* addon that is powered disables its machine and an unpowered one
/// does not. In the four comparator modes the push returns early upstream
/// (`RedstoneAddonBlockEntity.setRedstonePowered`), so only the input mode gates.
#[must_use]
pub fn redstone_disables(connected: bool, powered: bool) -> bool {
    connected && powered
}

/// `RedstoneAddonBlockEntity.RedstoneMode`, in the jar's ordinal order (the
/// saved `mode` int is the ordinal). The four comparator outputs come first and
/// the input gate last, and a fresh addon is `INPUT_CONTROL`, which is the
/// [`Default`].
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub enum RedstoneMode {
    /// The buffer's fill, as a comparator strength.
    OutputPower,
    /// The monitored slot's fullness, as a comparator strength.
    OutputSlot,
    /// The progress toward the current recipe, scaled by the machine's speed.
    OutputProgress,
    /// 15 while the machine is actively working, 0 otherwise.
    OutputActive,
    /// The shipped default: a powered signal beside the addon holds the machine.
    #[default]
    InputControl,
}

impl RedstoneMode {
    /// The mode a saved ordinal names. An unknown ordinal is the default, as a
    /// corrupt file loads what a fresh addon has (upstream indexes the array
    /// and would throw instead).
    #[must_use]
    pub fn from_ordinal(ordinal: i32) -> Self {
        match ordinal {
            0 => Self::OutputPower,
            1 => Self::OutputSlot,
            2 => Self::OutputProgress,
            3 => Self::OutputActive,
            _ => Self::InputControl,
        }
    }

    /// The ordinal the jar saves as `mode`.
    #[must_use]
    pub fn ordinal(self) -> i32 {
        match self {
            Self::OutputPower => 0,
            Self::OutputSlot => 1,
            Self::OutputProgress => 2,
            Self::OutputActive => 3,
            Self::InputControl => 4,
        }
    }

    /// The name the readout and the command use.
    #[must_use]
    pub fn name(self) -> &'static str {
        match self {
            Self::OutputPower => "power",
            Self::OutputSlot => "slot",
            Self::OutputProgress => "progress",
            Self::OutputActive => "active",
            Self::InputControl => "input",
        }
    }

    /// Parse the command's word (`power`, `slot`, `progress`, `active`, `input`).
    #[must_use]
    pub fn parse(text: &str) -> Option<Self> {
        let all = [
            Self::OutputPower,
            Self::OutputSlot,
            Self::OutputProgress,
            Self::OutputActive,
            Self::InputControl,
        ];
        all.into_iter().find(|mode| mode.name() == text)
    }
}

/// The values the four comparator modes read, gathered from a machine's saved
/// state: `MachineBlockEntity`'s energy storage, inventory, progress,
/// `currentRecipe.getTime()` and `isActivelyWorking()`.
#[derive(Debug, Clone, Copy, Default, PartialEq)]
pub struct ComparatorValues {
    /// Stored FE.
    pub energy: i32,
    /// The buffer's capacity (`energyStorage.capacity`).
    pub capacity: i32,
    /// Ticks done toward the current recipe.
    pub progress: u32,
    /// The current recipe's `time`, in ticks (0 when none is loaded).
    pub time: u32,
    /// The machine's speed multiplier.
    pub speed: f32,
    /// `isActivelyWorking`.
    pub active: bool,
    /// The monitored slot's stack count.
    pub slot_count: i32,
    /// The monitored slot's max stack size.
    pub slot_max: i32,
}

/// `MachineBlockEntity.getComparatorEnergyAmount`:
/// `(int) ((energy / (float) capacity) * 15)`. A zero capacity has no ratio
/// (Java's float division gives NaN, whose cast is 0).
#[must_use]
pub fn comparator_energy(energy: i32, capacity: i32) -> i32 {
    if capacity <= 0 {
        return 0;
    }
    ((energy as f32 / capacity as f32) * 15.0) as i32
}

/// `MachineBlockEntity.getComparatorSlotAmount`:
/// `(int) ((count / (float) maxStackSize) * 15)`, 0 for an empty slot.
#[must_use]
pub fn comparator_slot(count: i32, max: i32) -> i32 {
    if count <= 0 || max <= 0 {
        return 0;
    }
    ((count as f32 / max as f32) * 15.0) as i32
}

/// `MachineBlockEntity.getComparatorProgress`:
/// `(int) ((progress / (float) time * speed) * 15)`, 0 with no recipe.
#[must_use]
pub fn comparator_progress(progress: u32, time: u32, speed: f32) -> i32 {
    if time == 0 {
        return 0;
    }
    ((progress as f32 / time as f32) * speed * 15.0) as i32
}

/// `MachineBlockEntity.getComparatorActiveState`: a full 15 while working.
#[must_use]
pub fn comparator_active(working: bool) -> i32 {
    if working { 15 } else { 0 }
}

/// The strength one mode reads at a machine: the jar's switch, with
/// `INPUT_CONTROL` answering 0 (the addon's block is not a comparator source in
/// the input mode; its `currentOutput` stays 0 there).
#[must_use]
pub fn comparator_value(mode: RedstoneMode, values: &ComparatorValues) -> i32 {
    match mode {
        RedstoneMode::OutputPower => comparator_energy(values.energy, values.capacity),
        RedstoneMode::OutputSlot => comparator_slot(values.slot_count, values.slot_max),
        RedstoneMode::OutputProgress => {
            comparator_progress(values.progress, values.time, values.speed)
        }
        RedstoneMode::OutputActive => comparator_active(values.active),
        RedstoneMode::InputControl => 0,
    }
}

/// `MachineBlockEntity.calculateEnergyUsage`: `base * efficiency * (1/speed)`,
/// divided by the machine's own factor (the furnace's 2). The burst bonus
/// multiplies the speed *and* the efficiency, so it cancels here and only moves
/// the duration; [`speed_multiplier`] and [`efficiency_multiplier`] both apply
/// it, which is what makes the cancellation hold. Rounded up: the buffer is a
/// whole number of FE.
#[must_use]
pub fn energy_usage(base: i32, divisor: f64, speed: f32, efficiency: f32) -> i32 {
    if speed <= 0.0 {
        return i32::MAX;
    }
    // The jar subtracts the float from a long buffer, which for a whole-number
    // buffer takes `ceil(usage)` off it every tick: `x - 57.6` truncates to
    // `x - 58`. Written as the jar's formula so a config change moves one place.
    let usage = f64::from(base) * f64::from(efficiency) * (1.0 / f64::from(speed)) / divisor;
    if !usage.is_finite() || usage >= f64::from(i32::MAX) {
        return i32::MAX;
    }
    (usage.ceil().max(0.0)) as i32
}

/// `UpgradableMachineBlockEntity.getSpeedMultiplier`: the machine's own base
/// speed (the furnace's 0.5, 1 everywhere else) times the addons, times the
/// burst bonus.
#[must_use]
pub fn speed_multiplier(addons: &Addons, base_speed: f32, burst_bonus: f32) -> f32 {
    base_speed * addons.speed * burst_bonus
}

/// `UpgradableMachineBlockEntity.getEfficiencyMultiplier`: the addons times the
/// burst bonus (the burst bonus cancels against the speed in the usage, and is
/// what lets a burst shorten the duration without changing the FE a tick).
#[must_use]
pub fn efficiency_multiplier(addons: &Addons, burst_bonus: f32) -> f32 {
    addons.efficiency * burst_bonus
}

/// The ticks `checkCraftingFinished` asks for: `progress >= time * speed`, the
/// speed already carrying the base and the burst bonus. Never below one tick.
/// The product is taken in f32, as the jar's float comparison computes it
/// (`MachineBlockEntity.java:189`): 48 × 0.6666667f is exactly 32.0f there,
/// where widening the speed to f64 first would ceil the craft to 33 ticks.
#[must_use]
pub fn processing_ticks(time: u32, speed: f32) -> u32 {
    if speed <= 0.0 {
        return 1;
    }
    let ticks = f64::from(time as f32 * speed).ceil();
    if !ticks.is_finite() || ticks >= f64::from(u32::MAX) {
        return u32::MAX;
    }
    (ticks.max(1.0)) as u32
}

/// `UpgradableGeneratorBlockEntity.tryConsumeInput`'s burn time:
/// `(int)(time * speed * (1/efficiency))`, never below one tick.
#[must_use]
pub fn generator_burn_ticks(time: u32, speed: f32, efficiency: f32) -> u32 {
    if speed <= 0.0 || efficiency <= 0.0 {
        return 1;
    }
    // `(int)` on a positive float truncates, which is the floor.
    let ticks = (f64::from(time) * f64::from(speed) / f64::from(efficiency)).floor();
    if !ticks.is_finite() || ticks >= f64::from(u32::MAX) {
        return u32::MAX;
    }
    (ticks.max(1.0)) as u32
}

/// `UpgradableGeneratorBlockEntity.calculateEnergyUsage` for a generator:
/// `base * efficiency / speed`, truncated as the jar's long buffer truncates the
/// float it adds.
#[must_use]
pub fn generator_output(base: i32, speed: f32, efficiency: f32) -> i32 {
    if speed <= 0.0 {
        return i32::MAX;
    }
    let output = (f64::from(base) * f64::from(efficiency) / f64::from(speed)).floor();
    if !output.is_finite() || output >= f64::from(i32::MAX) {
        return i32::MAX;
    }
    (output.max(0.0)) as i32
}

/// `UpgradableMachineBlockEntity`'s burst accumulator: +1 a server tick up to
/// the addons' `maxBurstTicks`, −2 on every working tick, floored at the
/// negative of that maximum.
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct Burst {
    /// `remainingBurstTicks`.
    pub remaining: i32,
}

impl Burst {
    /// The bonus `getBurstBonus` applies to the speed and efficiency.
    #[must_use]
    pub fn bonus(&self) -> f32 {
        if self.remaining > 0 {
            1.0 / BURST_SPEED_MULTIPLIER
        } else if self.remaining < 0 {
            BURST_THROTTLE_MULTIPLIER
        } else {
            1.0
        }
    }

    /// `addBurstTicks`: +1, capped at `max`.
    pub fn recharge(&mut self, max: i32) {
        self.remaining = self.remaining.saturating_add(1).min(max.max(0));
    }

    /// `consumeBurstTicks`: −2, floored at `-max`.
    pub fn spend(&mut self, max: i32) {
        self.remaining = self.remaining.saturating_sub(2).max(-max.max(0));
    }

    /// A stored counter brought inside a (possibly new) addon's range.
    #[must_use]
    pub fn clamped(self, max: i32) -> Self {
        let max = max.max(0);
        Self {
            remaining: self.remaining.clamp(-max, max),
        }
    }
}

// ---------------------------------------------------------------------------
// The Assembler (slice 8)
// ---------------------------------------------------------------------------

/// `OritechConfig.processingMachines.assemblerData.energyCapacity`.
pub const ASSEMBLER_CAPACITY: i32 = 50_000;
/// ...`.maxEnergyInsertion` (`128 * 8`): the most one insert moves.
pub const ASSEMBLER_MAX_INSERT: i32 = 1_024;
/// ...`.energyPerTick`: FE one working tick spends (the port's highest).
pub const ASSEMBLER_ENERGY_PER_TICK: i32 = 128;
/// `AssemblerBlockEntity.getSlotAssignments`'s `InventorySlotAssignment(0, 4, 4, 1)`:
/// four input slots and one output.
pub const ASSEMBLER_INPUTS: usize = 4;
/// The one output slot (`getInventorySize` is 5).
pub const ASSEMBLER_OUTPUTS: usize = 1;
/// The entity's whole inventory.
pub const ASSEMBLER_SLOTS: usize = ASSEMBLER_INPUTS + ASSEMBLER_OUTPUTS;
/// `AssemblerBlockEntity.getCorePositions`: three cores, at `(0,0,1)`, `(0,1,0)`
/// and `(0,1,1)` in the machine's own frame.
pub const ASSEMBLER_CORE_OFFSETS: [[i32; 3]; 3] = [[0, 0, 1], [0, 1, 0], [0, 1, 1]];

/// `MachineBlockEntity.calculateEnergyUsage` for the assembler:
/// `energyPerTick * efficiency(1) * (1 / speed(1))` = 128 FE.
#[must_use]
pub fn assembler_energy_usage() -> i32 {
    energy_usage(ASSEMBLER_ENERGY_PER_TICK, 1.0, 1.0, 1.0)
}

/// `MachineBlockEntity.checkCraftingFinished`'s duration for an assembler
/// recipe: `progress >= time * speed`, the speed being the addons' (1 with none).
#[must_use]
pub fn assembler_ticks(time: u32) -> u32 {
    processing_ticks(time, 1.0)
}

/// Which input slot each of a recipe's ingredients drains, in the order
/// `MachineBlockEntity.craftItem` consumes them; `None` when the slots cannot
/// pay for every ingredient.
///
/// `OritechRecipe.complexMatch` only asks whether the multiset can pay, and
/// `craftItem` then finds each ingredient again from a rotating start offset so
/// two stacks of the same item drain evenly. Both are the same walk, so this one
/// function answers both: a plan exists exactly when the grid matches.
///
/// `fits[ingredient][slot]` is the engine's own `Ingredient.test` for that pair
/// (a pure function cannot test a stack, so the glue resolves the matrix);
/// `counts[slot]` is what the slot holds. One item leaves each slot the plan
/// names, so a slot holding two of an ingredient pays for one and keeps one —
/// upstream's `shrink(1)`.
#[must_use]
pub fn craft_plan(counts: &[u32], fits: &[Vec<bool>]) -> Option<Vec<usize>> {
    let mut left = counts.to_vec();
    let mut plan = Vec::with_capacity(fits.len());
    // `craftItem`'s `startOffset`: it moves one slot per ingredient that was
    // taken, so it is the ingredient's own index, and two ingredients of the
    // same item drain different slots.
    for (start, ingredient) in fits.iter().enumerate() {
        if left.is_empty() {
            return None;
        }
        let mut taken = None;
        for step in 0..left.len() {
            let slot = (start + step) % left.len();
            if left[slot] > 0 && ingredient.get(slot).copied().unwrap_or(false) {
                taken = Some(slot);
                break;
            }
        }
        let slot = taken?;
        left[slot] -= 1;
        plan.push(slot);
    }
    Some(plan)
}

/// `MachineBlockEntity.findLowestMatchingSlot` over a machine's input slots: the
/// first empty slot, else the slot holding the fewest of `item` (and still able
/// to take one more), else `None`. `slots[slot]` is `(item id, count)`.
#[must_use]
pub fn insert_slot(slots: &[Option<(&str, u32)>], item: &str, max_stack: u32) -> Option<usize> {
    let mut matching: Option<(usize, u32)> = None;
    for (index, slot) in slots.iter().enumerate() {
        match slot {
            // Upstream answers the *first* empty slot before it looks at a
            // partial stack, so four feeds of four items fill four slots.
            None => return Some(index),
            Some((held, count)) => {
                if *held == item
                    && *count < max_stack
                    && matching.is_none_or(|(_, fewest)| *count < fewest)
                {
                    matching = Some((index, *count));
                }
            }
        }
    }
    matching.map(|(index, _)| index)
}

/// Why an `oritech:assembler` recipe's JSON was refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AssemblerError {
    /// The JSON did not parse or has no `type`.
    Unreadable,
    /// No `ingredients`, or more than the four input slots.
    WrongInputCount,
    /// No `results`, or more than the one output slot.
    WrongResultCount,
    /// A result without an item id or with a count outside 1..=99.
    BadResult,
    /// No positive `time`.
    BadTime,
}

impl std::fmt::Display for AssemblerError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::Unreadable => "unreadable JSON",
            Self::WrongInputCount => "no ingredient or more than four",
            Self::WrongResultCount => "no result or more than one",
            Self::BadResult => "a result without an item id or with a bad count",
            Self::BadTime => "no positive time",
        })
    }
}

impl std::error::Error for AssemblerError {}

/// An `oritech:assembler` recipe: up to four order-independent ingredients, one
/// result and a duration, read from the pin's custom-recipe table.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AssemblerRecipe {
    /// The recipe id.
    pub id: String,
    /// Its ingredients, as the pin's `native_recipe_ingredient` reads them.
    pub ingredients: Vec<Value>,
    /// Its result (the machine has one output slot).
    pub result: RecipeResult,
    /// `time`, in ticks.
    pub time: u32,
}

impl AssemblerRecipe {
    /// Parse one recipe file. The JSON is the pin's custom-recipe JSON, kept as
    /// the data pack wrote it.
    pub fn parse(id: &str, json: &str) -> Result<Self, AssemblerError> {
        let value = Value::parse(json).ok_or(AssemblerError::Unreadable)?;
        if value.get("type").and_then(Value::as_str).is_none() {
            return Err(AssemblerError::Unreadable);
        }
        let ingredients = value
            .get("ingredients")
            .and_then(Value::as_array)
            .ok_or(AssemblerError::WrongInputCount)?;
        if ingredients.is_empty() || ingredients.len() > ASSEMBLER_INPUTS {
            return Err(AssemblerError::WrongInputCount);
        }
        let results = value
            .get("results")
            .and_then(Value::as_array)
            .ok_or(AssemblerError::WrongResultCount)?;
        if results.len() != ASSEMBLER_OUTPUTS {
            return Err(AssemblerError::WrongResultCount);
        }
        let entry = &results[0];
        let item = entry
            .get("id")
            .and_then(Value::as_str)
            .filter(|item| !item.is_empty())
            .ok_or(AssemblerError::BadResult)?;
        let count = entry.get("count").and_then(Value::as_i64).unwrap_or(1);
        if !(1..=99).contains(&count) {
            return Err(AssemblerError::BadResult);
        }
        let time = value
            .get("time")
            .and_then(Value::as_u64)
            .filter(|time| *time > 0)
            .ok_or(AssemblerError::BadTime)?;
        Ok(Self {
            id: id.to_owned(),
            ingredients: ingredients.iter().map(ingredient_json).collect(),
            result: RecipeResult {
                item: item.to_owned(),
                count: i32::try_from(count).unwrap_or(i32::MAX),
            },
            time: u32::try_from(time).unwrap_or(u32::MAX),
        })
    }
}

/// The Assembler's state: the buffer, the progress toward the current recipe and
/// the recipe it belongs to — the same three values every processing machine
/// keeps, advanced by the one shared [`advance`] step.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Assembler {
    /// Stored FE.
    pub energy: i32,
    /// Ticks done toward the current craft.
    pub progress: u32,
    /// The recipe being worked on; empty when none.
    pub recipe: String,
}

impl Assembler {
    /// An empty assembler.
    #[must_use]
    #[allow(
        dead_code,
        reason = "pure API: the glue builds the state from NBT, the tests use the empty one"
    )]
    pub fn new() -> Self {
        Self::default()
    }

    /// One server tick at the machine's (or its addons') per-tick cost.
    pub fn tick_with(&mut self, work: Option<Work<'_>>, cost: i32) -> Step {
        advance(
            &mut self.energy,
            &mut self.progress,
            &mut self.recipe,
            work,
            cost,
        )
    }
}

// ---------------------------------------------------------------------------
// Slice 9: the Centrifuge (`oritech:centrifuge_block`)
// ---------------------------------------------------------------------------

/// `OritechConfig.processingMachines.centrifugeData.energyCapacity`.
pub const CENTRIFUGE_CAPACITY: i32 = 10_000;
/// ...`.maxEnergyInsertion` (`64 * 8`): the most one insert moves.
pub const CENTRIFUGE_MAX_INSERT: i32 = 512;
/// ...`.energyPerTick`: FE one working tick spends.
pub const CENTRIFUGE_ENERGY_PER_TICK: i32 = 64;
/// ...`.tankSizeInBuckets` (8 buckets): the fluid half's one tank.
pub const CENTRIFUGE_TANK: i32 = 8_000;
/// `CentrifugeBlockEntity.getCorePositions`: one core above the controller, the
/// furnace's and the lava generator's offset.
pub const CENTRIFUGE_CORE_OFFSET: [i32; 3] = [0, 1, 0];
/// The one input slot (`getSlotAssignments`'s `InventorySlotAssignment(0, 1, 1, 2)`).
pub const CENTRIFUGE_INPUTS: usize = 1;
/// Its two output slots (`getInventorySize` is 3).
pub const CENTRIFUGE_OUTPUTS: usize = 2;
/// The entity's whole inventory.
pub const CENTRIFUGE_SLOTS: usize = CENTRIFUGE_INPUTS + CENTRIFUGE_OUTPUTS;

/// `MachineBlockEntity.calculateEnergyUsage` for the centrifuge:
/// `energyPerTick * efficiency(1) * (1 / speed(1))` = 64 FE.
#[must_use]
pub fn centrifuge_energy_usage() -> i32 {
    energy_usage(CENTRIFUGE_ENERGY_PER_TICK, 1.0, 1.0, 1.0)
}

/// `MachineBlockEntity.checkCraftingFinished`'s duration for a centrifuge
/// recipe: `progress >= time * speed`, the speed being the addons' (1 with none).
#[must_use]
pub fn centrifuge_ticks(time: u32) -> u32 {
    processing_ticks(time, 1.0)
}

/// Whether the centrifuge's loaded recipe can run now.
///
/// An `oritech:centrifuge` recipe has no fluid input and runs with nothing in the
/// tank. An `oritech:centrifuge_fluid` recipe needs the **Fluid Addon**
/// (`CentrifugeBlockEntity.hasFluidAddon` switches `getOwnRecipeType`) and a tank
/// holding its fluid at or above the recipe's amount
/// (`CentrifugeBlockEntity.recipeInputMatchesTank`).
#[must_use]
pub fn centrifuge_can_run(
    recipe: &CentrifugeRecipe,
    tank: Option<(&str, i32)>,
    fluid_addon: bool,
) -> bool {
    centrifuge_can_run_where(recipe, tank, fluid_addon, |_, _| false)
}

/// [`centrifuge_can_run`] with a tag service: a `#tag` fluid input resolves
/// through `membership` (the glue's `fluid_in_tag`), exactly as the chiller's
/// and lava generator's picks do since 0.2.19.
#[must_use]
pub fn centrifuge_can_run_where(
    recipe: &CentrifugeRecipe,
    tank: Option<(&str, i32)>,
    fluid_addon: bool,
    membership: impl Fn(&str, &str) -> bool,
) -> bool {
    match &recipe.fluid {
        None => true,
        Some(input) => fluid_addon && tank_matches_where(tank, input, membership),
    }
}

/// `MachineBlockEntity.canOutputRecipe` over the centrifuge's two output slots:
/// every result must fit its own slot, in file order.
#[must_use]
pub fn centrifuge_output_fits(
    results: &[RecipeResult],
    outputs: [Option<(&str, i32)>; CENTRIFUGE_OUTPUTS],
    max_stack: impl Fn(&str) -> i32,
) -> bool {
    results.len() <= outputs.len()
        && results
            .iter()
            .zip(outputs)
            .all(|(result, slot)| output_fits(slot, result, max_stack(&result.item)))
}

/// The tank after one centrifuge completion.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TankAfter {
    /// An item recipe: the tank is not part of the craft.
    Untouched,
    /// A fluid recipe: what is left, `None` when it took the last of it.
    Left(Option<i32>),
}

/// What one centrifuge completion takes and leaves: the input slot's count and
/// the tank, decided **before** anything is taken.
///
/// `centrifuge_install` answers `None` — take nothing — unless the whole
/// output can be installed and, for a fluid recipe, the tank still holds it.
/// The consuming function applies this plan, so no call order can consume an
/// item or a millibucket for a craft whose result does not fit.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct CentrifugeInstall {
    /// The input item's count after the craft; `None` empties its slot.
    pub input_left: Option<u32>,
    /// The tank after the craft.
    pub tank: TankAfter,
}

/// Plan one centrifuge completion (`MachineBlockEntity.craftItem` for the
/// centrifuge): the input, the Fluid Addon and tank rule, and every result in
/// its own output slot, all before a single item or millibucket moves.
#[must_use]
pub fn centrifuge_install(
    recipe: &CentrifugeRecipe,
    input_count: u32,
    outputs: [Option<(&str, i32)>; CENTRIFUGE_OUTPUTS],
    tank: Option<(&str, i32)>,
    fluid_addon: bool,
    max_stack: impl Fn(&str) -> i32,
) -> Option<CentrifugeInstall> {
    centrifuge_install_where(
        recipe,
        input_count,
        outputs,
        tank,
        fluid_addon,
        |_, _| false,
        max_stack,
    )
}

/// [`centrifuge_install`] with a tag service for its fluid input.
#[must_use]
pub fn centrifuge_install_where(
    recipe: &CentrifugeRecipe,
    input_count: u32,
    outputs: [Option<(&str, i32)>; CENTRIFUGE_OUTPUTS],
    tank: Option<(&str, i32)>,
    fluid_addon: bool,
    membership: impl Fn(&str, &str) -> bool,
    max_stack: impl Fn(&str) -> i32,
) -> Option<CentrifugeInstall> {
    centrifuge_install_body(
        recipe,
        input_count,
        outputs,
        tank,
        fluid_addon,
        &membership,
        &max_stack,
    )
}

fn centrifuge_install_body(
    recipe: &CentrifugeRecipe,
    input_count: u32,
    outputs: [Option<(&str, i32)>; CENTRIFUGE_OUTPUTS],
    tank: Option<(&str, i32)>,
    fluid_addon: bool,
    membership: &dyn Fn(&str, &str) -> bool,
    max_stack: &dyn Fn(&str) -> i32,
) -> Option<CentrifugeInstall> {
    if input_count == 0 || !centrifuge_can_run_where(recipe, tank, fluid_addon, membership) {
        return None;
    }
    if !centrifuge_output_fits(&recipe.results, outputs, max_stack) {
        return None;
    }
    let tank = match &recipe.fluid {
        None => TankAfter::Untouched,
        // A zero-amount fluid input on an empty tank drains nothing; a recipe
        // that needs fluid never reaches here without one (`tank_matches`).
        Some(input) => {
            let amount = tank.map_or(0, |(_, amount)| amount);
            TankAfter::Left(after_draining(amount, input.amount))
        }
    };
    Some(CentrifugeInstall {
        input_left: after_consuming(input_count),
        tank,
    })
}

/// Why a centrifuge recipe's JSON was refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum CentrifugeError {
    /// The JSON did not parse or has no `type`.
    Unreadable,
    /// No `ingredients`, or not exactly one (the centrifuge has one input slot).
    WrongInputCount,
    /// No `results`, or more than the two output slots.
    WrongResultCount,
    /// A result without an item id or with a count outside 1..=99.
    BadResult,
    /// A `fluidInput` without a fluid id or with a negative amount.
    BadFluid,
    /// The file declares a `fluidOutputs` entry: this package has no fluid this
    /// machine could put in its tank, so the recipe would consume and produce
    /// nothing.
    FluidOutput,
    /// No positive `time`.
    BadTime,
}

impl std::fmt::Display for CentrifugeError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::Unreadable => "unreadable JSON",
            Self::WrongInputCount => "not exactly one ingredient",
            Self::WrongResultCount => "no result or more than two",
            Self::BadResult => "a result without an item id or with a bad count",
            Self::BadFluid => "a fluid input without a fluid id or a bad amount",
            Self::FluidOutput => "a fluid output this package cannot store",
            Self::BadTime => "no positive time",
        })
    }
}

impl std::error::Error for CentrifugeError {}

/// An `oritech:centrifuge` / `oritech:centrifuge_fluid` recipe: one item input,
/// an optional fluid input, up to two item results and a duration.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct CentrifugeRecipe {
    /// The recipe id.
    pub id: String,
    /// Its ingredient, as the pin's `native_recipe_ingredient` reads it.
    pub ingredient: Value,
    /// Its fluid input, if the file has one.
    pub fluid: Option<FluidInput>,
    /// Its results, in file order (one per output slot).
    pub results: Vec<RecipeResult>,
    /// `time`, in ticks.
    pub time: u32,
}

impl CentrifugeRecipe {
    /// Parse one recipe file. The JSON is the pin's custom-recipe JSON, kept as
    /// the data pack wrote it.
    pub fn parse(id: &str, json: &str) -> Result<Self, CentrifugeError> {
        let value = Value::parse(json).ok_or(CentrifugeError::Unreadable)?;
        if value.get("type").and_then(Value::as_str).is_none() {
            return Err(CentrifugeError::Unreadable);
        }
        let ingredients = value
            .get("ingredients")
            .and_then(Value::as_array)
            .ok_or(CentrifugeError::WrongInputCount)?;
        if ingredients.len() != CENTRIFUGE_INPUTS {
            return Err(CentrifugeError::WrongInputCount);
        }
        let results = value
            .get("results")
            .and_then(Value::as_array)
            .ok_or(CentrifugeError::WrongResultCount)?;
        if results.len() > CENTRIFUGE_OUTPUTS {
            return Err(CentrifugeError::WrongResultCount);
        }
        let mut parsed = Vec::with_capacity(results.len());
        for entry in results {
            let item = entry
                .get("id")
                .and_then(Value::as_str)
                .filter(|item| !item.is_empty())
                .ok_or(CentrifugeError::BadResult)?;
            let count = entry.get("count").and_then(Value::as_i64).unwrap_or(1);
            if !(1..=99).contains(&count) {
                return Err(CentrifugeError::BadResult);
            }
            parsed.push(RecipeResult {
                item: item.to_owned(),
                count: i32::try_from(count).unwrap_or(1),
            });
        }
        // A fluid output has nowhere to go: this package declares no fluid of its
        // own, so a recipe that writes one would consume its input for nothing.
        if value
            .get("fluidOutputs")
            .and_then(Value::as_array)
            .is_some_and(|outputs| !outputs.is_empty())
        {
            return Err(CentrifugeError::FluidOutput);
        }
        // `fluidInput` is optional: a plain `oritech:centrifuge` file has none.
        let fluid = match value.get("fluidInput") {
            None | Some(Value::Null) => None,
            Some(input) => Some(parse_fluid_input(input).ok_or(CentrifugeError::BadFluid)?),
        };
        let time = value
            .get("time")
            .and_then(Value::as_u64)
            .filter(|time| *time > 0)
            .ok_or(CentrifugeError::BadTime)?;
        Ok(Self {
            id: id.to_owned(),
            ingredient: ingredient_json(&ingredients[0]),
            fluid,
            results: parsed,
            time: u32::try_from(time).unwrap_or(u32::MAX),
        })
    }
}

/// The Centrifuge's state: the buffer, the progress toward the current craft and
/// the recipe it belongs to — the same three values every processing machine
/// keeps, advanced by the one shared [`advance`] step.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Centrifuge {
    /// Stored FE.
    pub energy: i32,
    /// Ticks done toward the current craft.
    pub progress: u32,
    /// The recipe being worked on; empty when none.
    pub recipe: String,
}

impl Centrifuge {
    /// An empty centrifuge.
    #[must_use]
    #[allow(
        dead_code,
        reason = "pure API: the glue builds the state from NBT, the tests use the empty one"
    )]
    pub fn new() -> Self {
        Self::default()
    }

    /// One server tick at the machine's (or its addons') per-tick cost.
    pub fn tick_with(&mut self, work: Option<Work<'_>>, cost: i32) -> Step {
        advance(
            &mut self.energy,
            &mut self.progress,
            &mut self.recipe,
            work,
            cost,
        )
    }
}

// ---------------------------------------------------------------------------
// Slice 10: the Foundry (`oritech:foundry_block`)
// ---------------------------------------------------------------------------

/// `OritechConfig.processingMachines.foundryData.energyCapacity`.
pub const FOUNDRY_CAPACITY: i32 = 50_000;
/// ...`.maxEnergyInsertion` (`128 * 8`): the most one insert moves.
pub const FOUNDRY_MAX_INSERT: i32 = 1_024;
/// ...`.energyPerTick`: FE one working tick spends.
pub const FOUNDRY_ENERGY_PER_TICK: i32 = 128;
/// `FoundryBlockEntity.getCorePositions`: three cores, north-above-right of the
/// controller — the same three offsets the assembler uses.
pub const FOUNDRY_CORE_OFFSETS: [[i32; 3]; 3] = [[0, 0, 1], [0, 1, 0], [0, 1, 1]];
/// The two input slots (`InventorySlotAssignment(0, 2, 2, 1)`).
pub const FOUNDRY_INPUTS: usize = 2;
/// Its one output slot.
pub const FOUNDRY_OUTPUTS: usize = 1;
/// The entity's whole inventory (`getInventorySize` is 3).
pub const FOUNDRY_SLOTS: usize = FOUNDRY_INPUTS + FOUNDRY_OUTPUTS;

/// `MachineBlockEntity.calculateEnergyUsage` for the foundry:
/// `energyPerTick * efficiency(1) * (1 / speed(1))` = 128 FE.
#[must_use]
pub fn foundry_energy_usage() -> i32 {
    energy_usage(FOUNDRY_ENERGY_PER_TICK, 1.0, 1.0, 1.0)
}

/// `MachineBlockEntity.checkCraftingFinished`'s duration for a foundry recipe:
/// `progress >= time * speed`, the speed being the addons' (1 with none).
#[must_use]
pub fn foundry_ticks(time: u32) -> u32 {
    processing_ticks(time, 1.0)
}

/// Why an `oritech:foundry` recipe's JSON was refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FoundryError {
    /// The JSON did not parse or has no `type`.
    Unreadable,
    /// No `ingredients`, or more than the two input slots.
    WrongInputCount,
    /// No `results`, or more than the one output slot.
    WrongResultCount,
    /// A result without an item id or with a count outside 1..=99.
    BadResult,
    /// No positive `time`.
    BadTime,
    /// A `fluidInput` / `fluidOutputs`: the foundry declares no tank, so such a
    /// file would consume its items and produce nothing.
    Fluid,
}

impl std::fmt::Display for FoundryError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::Unreadable => "unreadable JSON",
            Self::WrongInputCount => "no ingredient or more than two",
            Self::WrongResultCount => "no result or more than one",
            Self::BadResult => "a result without an item id or with a bad count",
            Self::BadTime => "no positive time",
            Self::Fluid => "a fluid input or output this machine cannot store",
        })
    }
}

/// One `oritech:foundry` recipe: up to two item ingredients, one result and a
/// duration, read from the pin's custom-recipe table.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct FoundryRecipe {
    /// The recipe id.
    pub id: String,
    /// Its ingredients, as the pin's `native_recipe_ingredient` reads them.
    pub ingredients: Vec<Value>,
    /// Its result (the machine has one output slot).
    pub result: RecipeResult,
    /// `time`, in ticks.
    pub time: u32,
}

impl FoundryRecipe {
    /// Parse one recipe file. The JSON is the pin's custom-recipe JSON, kept as
    /// the data pack wrote it.
    pub fn parse(id: &str, json: &str) -> Result<Self, FoundryError> {
        let value = Value::parse(json).ok_or(FoundryError::Unreadable)?;
        if value.get("type").and_then(Value::as_str).is_none() {
            return Err(FoundryError::Unreadable);
        }
        // `FoundryBlockEntity` is a `MultiblockMachineEntity` with no fluid
        // storage: a recipe that needs a tank would load and then consume its
        // items without producing anything, so it is refused at parse time.
        let fluid_input = value
            .get("fluidInput")
            .is_some_and(|input| !input.is_null());
        let fluid_output = value
            .get("fluidOutputs")
            .and_then(Value::as_array)
            .is_some_and(|outputs| !outputs.is_empty());
        if fluid_input || fluid_output {
            return Err(FoundryError::Fluid);
        }
        let ingredients = value
            .get("ingredients")
            .and_then(Value::as_array)
            .ok_or(FoundryError::WrongInputCount)?;
        if ingredients.is_empty() || ingredients.len() > FOUNDRY_INPUTS {
            return Err(FoundryError::WrongInputCount);
        }
        let results = value
            .get("results")
            .and_then(Value::as_array)
            .ok_or(FoundryError::WrongResultCount)?;
        if results.len() != FOUNDRY_OUTPUTS {
            return Err(FoundryError::WrongResultCount);
        }
        let entry = &results[0];
        let item = entry
            .get("id")
            .and_then(Value::as_str)
            .filter(|item| !item.is_empty())
            .ok_or(FoundryError::BadResult)?;
        let count = entry.get("count").and_then(Value::as_i64).unwrap_or(1);
        if !(1..=99).contains(&count) {
            return Err(FoundryError::BadResult);
        }
        let time = value
            .get("time")
            .and_then(Value::as_u64)
            .filter(|time| *time > 0)
            .ok_or(FoundryError::BadTime)?;
        Ok(Self {
            id: id.to_owned(),
            ingredients: ingredients.iter().map(ingredient_json).collect(),
            result: RecipeResult {
                item: item.to_owned(),
                count: i32::try_from(count).unwrap_or(i32::MAX),
            },
            time: u32::try_from(time).unwrap_or(u32::MAX),
        })
    }
}

/// The Foundry's state: the buffer, the progress toward the current craft and
/// the recipe it belongs to — the same three values every processing machine
/// keeps, advanced by the one shared [`advance`] step.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Foundry {
    /// Stored FE.
    pub energy: i32,
    /// Ticks done toward the current craft.
    pub progress: u32,
    /// The recipe being worked on; empty when none.
    pub recipe: String,
}

impl Foundry {
    /// An empty foundry.
    #[must_use]
    #[allow(
        dead_code,
        reason = "pure API: the glue builds the state from NBT, the tests use the empty one"
    )]
    pub fn new() -> Self {
        Self::default()
    }

    /// One server tick at the machine's (or its addons') per-tick cost.
    pub fn tick_with(&mut self, work: Option<Work<'_>>, cost: i32) -> Step {
        advance(
            &mut self.energy,
            &mut self.progress,
            &mut self.recipe,
            work,
            cost,
        )
    }
}

// ---------------------------------------------------------------------------
// Slice 11: the Fragment Forge (`oritech:fragment_forge_block`)
// ---------------------------------------------------------------------------

/// `OritechConfig.processingMachines.fragmentForgeData.energyCapacity`.
pub const GRINDER_CAPACITY: i32 = 50_000;
/// ...`.maxEnergyInsertion` (`256 * 8`): the most one insert moves.
pub const GRINDER_MAX_INSERT: i32 = 2_048;
/// ...`.energyPerTick`: FE one working tick spends.
pub const GRINDER_ENERGY_PER_TICK: i32 = 256;
/// `FragmentForgeBlockEntity.getSlotAssignments`'s `InventorySlotAssignment(0, 1, 1, 3)`.
pub const GRINDER_INPUTS: usize = 1;
/// The three output slots; `getInventorySize()` is 4.
pub const GRINDER_OUTPUTS: usize = 3;
pub const GRINDER_SLOTS: usize = GRINDER_INPUTS + GRINDER_OUTPUTS;
/// `FragmentForgeBlockEntity.getCorePositions`: seven cores around the controller.
pub const GRINDER_CORE_OFFSETS: [[i32; 3]; 7] = [
    [0, 1, 0],
    [0, 0, 1],
    [0, 1, 1],
    [1, 0, 1],
    [1, 1, 1],
    [1, 0, 0],
    [1, 1, 0],
];

/// `MachineBlockEntity.calculateEnergyUsage` for the grinder: 256 × eff(1) × 1/speed(1).
#[must_use]
pub fn grinder_energy_usage() -> i32 {
    energy_usage(GRINDER_ENERGY_PER_TICK, 1.0, 1.0, 1.0)
}

/// `MachineBlockEntity.checkCraftingFinished`'s duration: `time * speed` (1 with no addons).
#[must_use]
pub fn grinder_ticks(time: u32) -> u32 {
    processing_ticks(time, 1.0)
}

/// `MachineBlockEntity.canOutputRecipe` over the grinder's three output slots:
/// every result must fit its own slot, in file order.
#[must_use]
pub fn grinder_output_fits(
    results: &[RecipeResult],
    outputs: [Option<(&str, i32)>; GRINDER_OUTPUTS],
    max_stack: impl Fn(&str) -> i32,
) -> bool {
    results.len() <= outputs.len()
        && results
            .iter()
            .zip(outputs)
            .all(|(result, slot)| output_fits(slot, result, max_stack(&result.item)))
}

/// What one grinder completion takes: the input item's count after the craft.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct GrinderInstall {
    /// `None` empties the input slot; `Some(left)` keeps that many.
    pub input_left: Option<u32>,
}

/// Decide the whole completion before taking anything: the input exists and every
/// result fits its own output slot. The consuming glue applies only this plan.
#[must_use]
pub fn grinder_install(
    recipe: &GrinderRecipe,
    input_count: u32,
    outputs: [Option<(&str, i32)>; GRINDER_OUTPUTS],
    max_stack: impl Fn(&str) -> i32,
) -> Option<GrinderInstall> {
    (input_count > 0 && grinder_output_fits(&recipe.results, outputs, max_stack)).then_some(
        GrinderInstall {
            input_left: after_consuming(input_count),
        },
    )
}

/// Why a grinder recipe's JSON was refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum GrinderError {
    Unreadable,
    WrongInputCount,
    WrongResultCount,
    BadResult,
    FluidOutput,
    BadTime,
}

impl std::fmt::Display for GrinderError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::Unreadable => "unreadable JSON",
            Self::WrongInputCount => "not exactly one ingredient",
            Self::WrongResultCount => "no result or more than three",
            Self::BadResult => "a result without an item id or with a bad count",
            Self::FluidOutput => "a fluid recipe this package cannot run",
            Self::BadTime => "no positive time",
        })
    }
}

impl std::error::Error for GrinderError {}

/// An `oritech:grinder` recipe: one ingredient, up to three item results, a time.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct GrinderRecipe {
    pub id: String,
    /// Its ingredient, as the pin's `native_recipe_ingredient` reads it.
    pub ingredient: Value,
    /// Its results, in file order (one per output slot).
    pub results: Vec<RecipeResult>,
    pub time: u32,
}

impl GrinderRecipe {
    /// Parse one recipe file. The fluid fields are refused: this machine has no tank.
    pub fn parse(id: &str, json: &str) -> Result<Self, GrinderError> {
        let value = Value::parse(json).ok_or(GrinderError::Unreadable)?;
        if value.get("type").and_then(Value::as_str).is_none() {
            return Err(GrinderError::Unreadable);
        }
        let ingredients = value
            .get("ingredients")
            .and_then(Value::as_array)
            .ok_or(GrinderError::WrongInputCount)?;
        if ingredients.len() != GRINDER_INPUTS {
            return Err(GrinderError::WrongInputCount);
        }
        let results = value
            .get("results")
            .and_then(Value::as_array)
            .ok_or(GrinderError::WrongResultCount)?;
        if results.is_empty() || results.len() > GRINDER_OUTPUTS {
            return Err(GrinderError::WrongResultCount);
        }
        let mut parsed = Vec::with_capacity(results.len());
        for entry in results {
            let item = entry
                .get("id")
                .and_then(Value::as_str)
                .filter(|item| !item.is_empty())
                .ok_or(GrinderError::BadResult)?;
            let count = entry.get("count").and_then(Value::as_i64).unwrap_or(1);
            if !(1..=99).contains(&count) {
                return Err(GrinderError::BadResult);
            }
            parsed.push(RecipeResult {
                item: item.to_owned(),
                count: count as i32,
            });
        }
        // This machine declares no tank: a file that moves a fluid would consume
        // its item input and produce nothing. Refuse it rather than load it.
        if value
            .get("fluidInput")
            .is_some_and(|input| !input.is_null())
            || value
                .get("fluidOutputs")
                .and_then(Value::as_array)
                .is_some_and(|outputs| !outputs.is_empty())
        {
            return Err(GrinderError::FluidOutput);
        }
        let time = value
            .get("time")
            .and_then(Value::as_u64)
            .filter(|time| *time > 0)
            .ok_or(GrinderError::BadTime)?;
        Ok(Self {
            id: id.to_owned(),
            ingredient: ingredient_json(&ingredients[0]),
            results: parsed,
            time: u32::try_from(time).unwrap_or(u32::MAX),
        })
    }
}

/// The Fragment Forge's state: the same three values every processing machine keeps.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Grinder {
    pub energy: i32,
    pub progress: u32,
    pub recipe: String,
}

impl Grinder {
    /// An empty grinder.
    #[must_use]
    #[allow(
        dead_code,
        reason = "pure API: the glue builds the state from NBT, the tests use the empty one"
    )]
    pub fn new() -> Self {
        Self::default()
    }

    /// One server tick at the machine's (or its addons') per-tick cost.
    pub fn tick_with(&mut self, work: Option<Work<'_>>, cost: i32) -> Step {
        advance(
            &mut self.energy,
            &mut self.progress,
            &mut self.recipe,
            work,
            cost,
        )
    }
}

// ---------------------------------------------------------------------------
// Slice 12: the Atomic Forge (`oritech:atomic_forge_block`)
// ---------------------------------------------------------------------------

/// `OritechConfig.processingMachines.atomicForgeData.energyCapacity` — the
/// default `getDefaultCapacity()`. While a recipe is loaded upstream resizes the
/// storage to `energyPerTick × time`, which is why the package declares the
/// wafer's active 5,120 FE instead of this 1,024 default.
pub const ATOMIC_DEFAULT_CAPACITY: i32 = 1_024;
/// `atomicForgeData.maxEnergyInsertion` — `getDefaultInsertRate()`: upstream's
/// forge takes no cable insert; its recipe-sized buffer is the charge gate.
pub const ATOMIC_MAX_INSERT: i32 = 0;
/// `atomicForgeData.maxEnergyExtraction`.
pub const ATOMIC_MAX_EXTRACT: i32 = 0;
/// `atomicForgeData.energyPerTick`: the rate the active recipe sizes the buffer by.
pub const ATOMIC_RATE: i32 = 1_024;
/// `getSlotAssignments() = InventorySlotAssignment(0, 3, 3, 1)`: three inputs
/// and one output, an inventory of four.
pub const ATOMIC_INPUTS: usize = 3;
pub const ATOMIC_OUTPUTS: usize = 1;
pub const ATOMIC_SLOTS: usize = ATOMIC_INPUTS + ATOMIC_OUTPUTS;
/// `AtomicForgeBlockEntity.getCorePositions`: **eight** cores in a ring at y = 0.
pub const ATOMIC_CORE_OFFSETS: [[i32; 3]; 8] = [
    [1, 0, 1],
    [1, 0, 0],
    [1, 0, -1],
    [0, 0, 1],
    [0, 0, -1],
    [-1, 0, 1],
    [-1, 0, 0],
    [-1, 0, -1],
];

/// `AtomicForgeBlockEntity.getRecipe()`: the storage is resized to
/// `energyPerTick × recipe.time` — 1,024 × 5 = **5,120 FE** for `wafer.json`.
#[must_use]
pub const fn atomic_forge_charge(time: u32) -> i32 {
    let charge = ATOMIC_RATE as i64 * time as i64;
    if charge > i32::MAX as i64 {
        i32::MAX
    } else {
        charge as i32
    }
}

/// The jar's `data/oritech/recipe/atomicforge/wafer.json` time: 5 ticks.
pub const ATOMIC_WAFER_TIME: u32 = 5;
/// The active recipe-sized capacity the package declares: 1,024 × 5 = **5,120 FE**.
/// Upstream resizes its storage in `getRecipe()`; the SDK's declaration is static.
pub const ATOMIC_ACTIVE_CHARGE: i32 = atomic_forge_charge(ATOMIC_WAFER_TIME);

/// `AtomicForgeBlockEntity.hasEnoughEnergy()`:
/// `capacity > 10 && amount >= capacity` — the buffer must be *full*, not merely
/// hold one tick's worth like every other machine in this port.
#[must_use]
pub fn atomic_forge_charged(energy: i32, charge: i32) -> bool {
    charge > 10 && energy >= charge
}

/// Why an `oritech:atomic_forge` recipe's JSON was refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum AtomicError {
    Unreadable,
    WrongInputCount,
    WrongResultCount,
    BadResult,
    FluidOutput,
    BadTime,
}

impl std::fmt::Display for AtomicError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::Unreadable => "unreadable JSON",
            Self::WrongInputCount => "not exactly three ingredients",
            Self::WrongResultCount => "not exactly one result",
            Self::BadResult => "a result without an item id or with a bad count",
            Self::FluidOutput => "a fluid recipe this package cannot run",
            Self::BadTime => "no positive time",
        })
    }
}

impl std::error::Error for AtomicError {}

/// An `oritech:atomic_forge` recipe: three ingredients, one item result, a time.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct AtomicForgeRecipe {
    pub id: String,
    /// Its ingredients, as the pin's `native_recipe_ingredient` reads them.
    pub ingredients: Vec<Value>,
    /// The one result.
    pub result: RecipeResult,
    pub time: u32,
}

impl AtomicForgeRecipe {
    /// Parse one recipe file. A fluid field is refused (no tank here), and a
    /// missing time is refused: upstream's gate needs `rate × time`.
    pub fn parse(id: &str, json: &str) -> Result<Self, AtomicError> {
        let value = Value::parse(json).ok_or(AtomicError::Unreadable)?;
        if value.get("type").and_then(Value::as_str).is_none() {
            return Err(AtomicError::Unreadable);
        }
        let ingredients = value
            .get("ingredients")
            .and_then(Value::as_array)
            .ok_or(AtomicError::WrongInputCount)?;
        if ingredients.len() != ATOMIC_INPUTS {
            return Err(AtomicError::WrongInputCount);
        }
        let results = value
            .get("results")
            .and_then(Value::as_array)
            .ok_or(AtomicError::WrongResultCount)?;
        if results.len() != ATOMIC_OUTPUTS {
            return Err(AtomicError::WrongResultCount);
        }
        let result = &results[0];
        let item = result
            .get("id")
            .and_then(Value::as_str)
            .filter(|item| !item.is_empty())
            .ok_or(AtomicError::BadResult)?;
        let count = result.get("count").and_then(Value::as_i64).unwrap_or(1);
        if !(1..=99).contains(&count) {
            return Err(AtomicError::BadResult);
        }
        // No tank is declared, so a fluid file would take its items and make nothing.
        if value
            .get("fluidInput")
            .is_some_and(|input| !input.is_null())
            || value
                .get("fluidOutputs")
                .and_then(Value::as_array)
                .is_some_and(|outputs| !outputs.is_empty())
        {
            return Err(AtomicError::FluidOutput);
        }
        let time = value
            .get("time")
            .and_then(Value::as_u64)
            .filter(|time| *time > 0)
            .ok_or(AtomicError::BadTime)?;
        Ok(Self {
            id: id.to_owned(),
            ingredients: ingredients.iter().map(ingredient_json).collect(),
            result: RecipeResult {
                item: item.to_owned(),
                count: count as i32,
            },
            time: u32::try_from(time).unwrap_or(u32::MAX),
        })
    }
}

/// The Atomic Forge's state. `progress` is only ever 0 or 1: upstream's
/// `checkCraftingFinished()` is `progress > 0`, and a full buffer spends every FE.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct AtomicForge {
    pub energy: i32,
    pub progress: u32,
    pub recipe: String,
}

impl AtomicForge {
    /// An empty forge.
    #[must_use]
    #[allow(
        dead_code,
        reason = "pure API: the glue builds the state from NBT, the tests use the empty one"
    )]
    pub fn new() -> Self {
        Self::default()
    }

    /// One server tick. `charge` is the active recipe's `rate × time` (0 when no
    /// recipe matches); `can_craft` folds in the recipe match and output room.
    /// The whole full-buffer decision lives here so the glue cannot spend early.
    pub fn tick(&mut self, charge: i32, can_craft: bool) -> Step {
        if charge <= 0 {
            // `AtomicForgeBlockEntity.getRecipe()` with no result sets the
            // storage's capacity to 1 and its amount to 0: an idle forge is empty.
            self.energy = 0;
            self.progress = 0;
            self.recipe.clear();
            return Step::Idle;
        }
        if !can_craft {
            // `canProceed()` is false for a blocked output: no `useEnergy`, no
            // progress, and the charged buffer stays exactly where it was.
            self.progress = 0;
            return Step::Idle;
        }
        if !atomic_forge_charged(self.energy, charge) {
            self.progress = 0;
            return Step::Starved;
        }
        // `useEnergy()` zeroes the *whole* buffer; one tick is enough because
        // `checkCraftingFinished()` is simply `progress > 0`.
        self.energy = 0;
        self.progress = 0;
        Step::Finished
    }
}

// ---------------------------------------------------------------------------
// Slice 13: the Refinery (`oritech:refinery_block`)
// ---------------------------------------------------------------------------

/// `OritechConfig.processingMachines.refineryData.energyCapacity`.
pub const REFINERY_CAPACITY: i32 = 50_000;
/// ...`.maxEnergyInsertion` (`64 * 8`): the most one insert moves.
pub const REFINERY_MAX_INSERT: i32 = 512;
/// ...`.energyPerTick`: FE one working tick spends.
pub const REFINERY_ENERGY_PER_TICK: i32 = 64;
/// `RefineryBlockEntity.getSlotAssignments`'s `InventorySlotAssignment(0, 1, 1, 1)`:
/// one input slot and one output slot.
pub const REFINERY_INPUTS: usize = 1;
/// The one item output slot; `getInventorySize` is 2.
pub const REFINERY_OUTPUTS: usize = 1;
pub const REFINERY_SLOTS: usize = REFINERY_INPUTS + REFINERY_OUTPUTS;
/// `RefineryBlockEntity`'s four tanks, in tank order: its own
/// `SimpleInOutFluidStorage(8 buckets)` input and output, then the two
/// module nodes (`SimpleFluidStorage(4 buckets)` each).
pub const REFINERY_TANK_CAPACITIES: [i32; 4] = [8_000, 8_000, 4_000, 4_000];
/// `RefineryBlockEntity.getCorePositions`: nine cores, in the machine's own
/// frame (world offsets here, as every machine in this port).
pub const REFINERY_CORE_OFFSETS: [[i32; 3]; 9] = [
    [0, 1, 0],
    [0, 0, -1],
    [0, 1, -1],
    [1, 0, -1],
    [1, 1, -1],
    [1, 0, 0],
    [1, 1, 0],
    [2, 0, -1],
    [2, 1, -1],
];
/// `RefineryModuleBlockEntity.getCorePositions`: five cores.
pub const REFINERY_MODULE_CORE_OFFSETS: [[i32; 3]; 5] =
    [[0, 0, -1], [1, 0, -1], [1, 0, 0], [2, 0, -1], [2, 0, 0]];

/// `MachineBlockEntity.calculateEnergyUsage` for the refinery: 64 FE a tick.
#[must_use]
pub fn refinery_energy_usage() -> i32 {
    energy_usage(REFINERY_ENERGY_PER_TICK, 1.0, 1.0, 1.0)
}

/// The ticks one refinery craft of `time` takes: `time * speed` (speed 1).
#[must_use]
pub fn refinery_ticks(time: u32) -> u32 {
    processing_ticks(time, 1.0)
}

/// `RefineryBlockEntity.calculateOutputFluids`: no modules doubles the first
/// output only, one module doubles the second only, two modules output all as
/// written; a recipe with at most one fluid output always outputs it as-is.
#[must_use]
pub fn refinery_outputs(fluid_outputs: &[FluidInput], module_count: usize) -> Vec<FluidInput> {
    if fluid_outputs.len() <= 1 {
        return fluid_outputs.to_vec();
    }
    let doubled = |index: usize| {
        let mut out = fluid_outputs[index].clone();
        out.amount = out.amount.saturating_mul(2);
        out
    };
    match module_count {
        0 => vec![doubled(0)],
        1 => vec![fluid_outputs[0].clone(), doubled(1)],
        _ => fluid_outputs.to_vec(),
    }
}

/// `RefineryBlockEntity.getItemOutputMultiplier`: with more than one fluid
/// output and no module, the item result doubles; otherwise once.
#[must_use]
pub fn refinery_item_multiplier(fluid_outputs: &[FluidInput], module_count: usize) -> i32 {
    if fluid_outputs.len() <= 1 || module_count > 0 {
        1
    } else {
        2
    }
}

/// `RefineryBlockEntity.canOutputRecipe` over the tanks: output `i` goes to
/// tank `i + 1` (beside the input tank 0), and must fit whole — empty tank, or
/// the same fluid with room to spare.
#[must_use]
pub fn refinery_can_output(outputs: &[FluidInput], tanks: &[Option<(String, i32)>]) -> bool {
    outputs.iter().enumerate().all(|(index, out)| {
        let Some(capacity) = REFINERY_TANK_CAPACITIES.get(index + 1) else {
            return false;
        };
        if out.amount <= 0 || out.fluid.is_empty() {
            return false;
        }
        match tanks.get(index + 1) {
            None => false,
            Some(None) => true,
            Some(Some((fluid, amount))) => {
                fluid == &out.fluid && (*amount).max(0).saturating_add(out.amount) <= *capacity
            }
        }
    })
}

/// Put the craft's outputs into tanks 1..: the same fluid merges, a tank the
/// recipe cannot use is left alone. The caller has checked
/// [`refinery_can_output`], so every amount fits; anything that does not fit
/// is left out rather than half-written.
pub fn refinery_add_outputs(tanks: &mut [Option<(String, i32)>], outputs: &[FluidInput]) {
    for (index, out) in outputs.iter().enumerate() {
        let Some(tank) = tanks.get_mut(index + 1) else {
            continue;
        };
        let capacity = REFINERY_TANK_CAPACITIES[index + 1];
        match tank {
            None => {
                if out.amount <= capacity {
                    *tank = Some((out.fluid.clone(), out.amount));
                }
            }
            Some((fluid, amount)) if *fluid == out.fluid => {
                let total = (*amount).max(0).saturating_add(out.amount);
                if total <= capacity {
                    *amount = total;
                }
            }
            Some(_) => {}
        }
    }
}

/// Why an `oritech:refinery` recipe's JSON was refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RefineryError {
    /// The JSON did not parse or has no `type`.
    Unreadable,
    /// No `fluidInput`, or a `fluidOutputs` entry with no fluid id or a bad amount.
    BadFluid,
    /// More `fluidOutputs` than the three tanks (own output + two modules).
    TooManyFluidOutputs,
    /// More ingredients than the one input slot.
    WrongInputCount,
    /// A result without an item id or with a count outside 1..=99.
    BadResult,
    /// No positive `time`.
    BadTime,
}

impl std::fmt::Display for RefineryError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::Unreadable => "unreadable JSON",
            Self::BadFluid => "no fluid input or a bad fluid output",
            Self::TooManyFluidOutputs => "more than three fluid outputs",
            Self::WrongInputCount => "more than one ingredient",
            Self::BadResult => "a result without an item id or with a bad count",
            Self::BadTime => "no positive time",
        })
    }
}

impl std::error::Error for RefineryError {}

/// One `oritech:refinery` recipe: a fluid in, up to three fluids out in tank
/// order, the item ingredients and results, and `time` in ticks.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct RefineryRecipe {
    /// The recipe id.
    pub id: String,
    /// The fluid it takes from tank 0.
    pub fluid_in: FluidInput,
    /// Its fluid outputs, in file order (tank 1, then the module nodes).
    pub fluid_outs: Vec<FluidInput>,
    /// Its ingredients, as the pin's `native_recipe_ingredient` reads them.
    pub ingredients: Vec<Value>,
    /// Its item results, in file order (upstream grants the first, scaled).
    pub results: Vec<RecipeResult>,
    /// `time`, in ticks.
    pub time: u32,
}

impl RefineryRecipe {
    /// Parse one recipe file: `{type, fluidInput, fluidOutputs?, ingredients,
    /// results, time}` — the jar's `refinery/lava.json` shape.
    pub fn parse(id: &str, json: &str) -> Result<Self, RefineryError> {
        let value = Value::parse(json).ok_or(RefineryError::Unreadable)?;
        if value.get("type").and_then(Value::as_str).is_none() {
            return Err(RefineryError::Unreadable);
        }
        let fluid_in = parse_fluid_input(value.get("fluidInput").unwrap_or(&Value::Null))
            .ok_or(RefineryError::BadFluid)?;
        // The jar's files name up to three outputs (own output + two module
        // nodes); a fourth would have no tank to go into.
        let mut fluid_outs = Vec::new();
        if let Some(outputs) = value.get("fluidOutputs") {
            let outputs = outputs.as_array().ok_or(RefineryError::BadFluid)?;
            if outputs.len() > 3 {
                return Err(RefineryError::TooManyFluidOutputs);
            }
            for entry in outputs {
                fluid_outs.push(parse_fluid_input(entry).ok_or(RefineryError::BadFluid)?);
            }
        }
        // One input slot: zero ingredients (the lava file) or one.
        let ingredients = value
            .get("ingredients")
            .and_then(Value::as_array)
            .ok_or(RefineryError::WrongInputCount)?;
        if ingredients.len() > REFINERY_INPUTS {
            return Err(RefineryError::WrongInputCount);
        }
        let results = value
            .get("results")
            .and_then(Value::as_array)
            .cloned()
            .unwrap_or_default();
        let mut parsed = Vec::with_capacity(results.len());
        for entry in &results {
            let item = entry
                .get("id")
                .and_then(Value::as_str)
                .filter(|item| !item.is_empty())
                .ok_or(RefineryError::BadResult)?;
            let count = entry.get("count").and_then(Value::as_i64).unwrap_or(1);
            if !(1..=99).contains(&count) {
                return Err(RefineryError::BadResult);
            }
            parsed.push(RecipeResult {
                item: item.to_owned(),
                count: i32::try_from(count).unwrap_or(1),
            });
        }
        let time = value
            .get("time")
            .and_then(Value::as_u64)
            .filter(|time| *time > 0)
            .ok_or(RefineryError::BadTime)?;
        Ok(Self {
            id: id.to_owned(),
            fluid_in,
            fluid_outs,
            ingredients: ingredients.iter().map(ingredient_json).collect(),
            results: parsed,
            time: u32::try_from(time).unwrap_or(u32::MAX),
        })
    }
}

/// The Refinery's state: the buffer, the progress toward the current craft and
/// the recipe it belongs to — the same three values every processing machine
/// keeps, advanced by the one shared [`advance`] step.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Refinery {
    /// Stored FE.
    pub energy: i32,
    /// Ticks done toward the current craft.
    pub progress: u32,
    /// The recipe being worked on; empty when none.
    pub recipe: String,
}

impl Refinery {
    /// An empty refinery.
    #[must_use]
    #[allow(
        dead_code,
        reason = "pure API: the glue builds the state from NBT, the tests use the empty one"
    )]
    pub fn new() -> Self {
        Self::default()
    }

    /// One server tick at the machine's per-tick cost.
    pub fn tick_with(&mut self, work: Option<Work<'_>>, cost: i32) -> Step {
        advance(
            &mut self.energy,
            &mut self.progress,
            &mut self.recipe,
            work,
            cost,
        )
    }
}

// ---------------------------------------------------------------------------
// Slice 15: the Deep Drill (`oritech:deep_drill_block`)
// ---------------------------------------------------------------------------

/// `OritechConfig.DeepDrillConfig.energyCapacity` (`OritechConfig.java:420`).
pub const DEEP_DRILL_CAPACITY: i32 = 20_000;
/// `DeepDrillEntity.getMaxRfInput()` (`DeepDrillEntity.java:291-293`): upstream
/// returns 0, so no cable insert moves FE in; the drill is fed by enderic laser
/// arms (`LaserArmBlockBehavior` inserts through `insertIgnoringLimit`, which
/// bypasses the limit). The port declares the same 0 — the Atomic Forge's shape —
/// and slice 16 feeds it through the laser arm's saved-buffer write.
pub const DEEP_DRILL_MAX_INSERT: i32 = 0;
/// `DeepDrillConfig.energyPerStep` (`OritechConfig.java:422`): FE per work step.
pub const DEEP_DRILL_ENERGY_PER_STEP: i32 = 1024;
/// `DeepDrillConfig.stepsPerOre` (`OritechConfig.java:421`): the work steps one
/// output takes. Upstream's tick may take several steps a tick from a full
/// buffer (its burst loop, `DeepDrillEntity.java:119-127`); this port advances
/// one step a tick, as every other machine's shared `advance` step does, so the
/// duration here is exactly `stepsPerOre` ticks (slice 15 deviation 3).
pub const DEEP_DRILL_STEPS_PER_ORE: u32 = 20;
/// `DeepDrillEntity.createInventoryStorage` (`DeepDrillEntity.java:62-64`):
/// one slot, the output; there is no input slot.
pub const DEEP_DRILL_SLOTS: usize = 1;
/// `DeepDrillEntity.getCorePositions` (`DeepDrillEntity.java:204-233`): 26 cores,
/// the 3×3×3 ring at x = 0..−2, y = 0..2, z = −1..1 minus the controller's own
/// cell. Like the other multiblocks these are world offsets: upstream rotates
/// them by the block's facing, which this port does not model (slice 15
/// deviation 4).
pub const DEEP_DRILL_CORE_OFFSETS: [[i32; 3]; 26] = [
    [0, 0, 1],
    [0, 0, -1],
    [-1, 0, 1],
    [-1, 0, 0],
    [-1, 0, -1],
    [-2, 0, 1],
    [-2, 0, 0],
    [-2, 0, -1],
    [0, 1, 1],
    [0, 1, 0],
    [0, 1, -1],
    [-1, 1, 1],
    [-1, 1, 0],
    [-1, 1, -1],
    [-2, 1, 1],
    [-2, 1, 0],
    [-2, 1, -1],
    [0, 2, 1],
    [0, 2, 0],
    [0, 2, -1],
    [-1, 2, 1],
    [-1, 2, 0],
    [-1, 2, -1],
    [-2, 2, 1],
    [-2, 2, 0],
    [-2, 2, -1],
];
/// `data/oritech/tags/block/resource_nodes.json`: the eleven node blocks, in
/// the tag file's order.
pub const RESOURCE_NODES: [&str; 11] = [
    "oritech:resource_node_copper",
    "oritech:resource_node_iron",
    "oritech:resource_node_nickel",
    "oritech:resource_node_gold",
    "oritech:resource_node_redstone",
    "oritech:resource_node_lapis",
    "oritech:resource_node_emerald",
    "oritech:resource_node_diamond",
    "oritech:resource_node_coal",
    "oritech:resource_node_uranium",
    "oritech:resource_node_platinum",
];

/// The FE one output costs: `stepsPerOre × energyPerStep` (20 × 1024 = 20,480 —
/// more than the 20,000 FE buffer holds, so upstream refills mid-operation from
/// its laser feed; the e2e primes in two stages).
#[must_use]
pub fn deep_drill_energy_per_ore() -> i32 {
    DEEP_DRILL_STEPS_PER_ORE as i32 * DEEP_DRILL_ENERGY_PER_STEP
}

/// Whether `block` is one of the eleven resource-node blocks (the
/// `oritech:resource_nodes` tag `loadOreBlocks` tests,
/// `DeepDrillEntity.java:152`).
#[must_use]
pub fn is_resource_node(block: &str) -> bool {
    RESOURCE_NODES.contains(&block)
}

/// `DeepDrillEntity.loadOreBlocks` for one column, top first (`None` is air):
/// the topmost resource node, or `None` when a non-node block stops the scan
/// (`DeepDrillEntity.java:149-157`: air falls through, the first other block
/// ends the column).
#[must_use]
pub fn first_node_in_column<'a>(column: &[Option<&'a str>]) -> Option<&'a str> {
    for block in column.iter().flatten() {
        if *block == "minecraft:air" {
            continue;
        }
        return is_resource_node(block).then_some(*block);
    }
    None
}

/// Why a deep-drill recipe's JSON was refused.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DeepDrillError {
    Unreadable,
    WrongInputCount,
    WrongResultCount,
    BadResult,
    BadTime,
}

impl std::fmt::Display for DeepDrillError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(match self {
            Self::Unreadable => "unreadable JSON",
            Self::WrongInputCount => "not exactly one ingredient",
            Self::WrongResultCount => "not exactly one result",
            Self::BadResult => "a result without an item id or with a bad count",
            Self::BadTime => "no positive time",
        })
    }
}

impl std::error::Error for DeepDrillError {}

/// An `oritech:deep_drill` recipe: one node-block ingredient, one result.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct DeepDrillRecipe {
    pub id: String,
    /// Its ingredient, as the pin's `native_recipe_ingredient` reads it.
    pub ingredient: Value,
    /// Its one result.
    pub result: RecipeResult,
    /// `time` from the file (1 in every jar file; upstream's entity does not
    /// read it — the config's steps-per-ore is the duration).
    pub time: u32,
}

impl DeepDrillRecipe {
    /// Parse one recipe file. The entity takes its first result only
    /// (`DeepDrillEntity.craftResult`), so a file with other than one result
    /// is refused rather than silently truncated.
    pub fn parse(id: &str, json: &str) -> Result<Self, DeepDrillError> {
        let value = Value::parse(json).ok_or(DeepDrillError::Unreadable)?;
        if value.get("type").and_then(Value::as_str).is_none() {
            return Err(DeepDrillError::Unreadable);
        }
        let ingredients = value
            .get("ingredients")
            .and_then(Value::as_array)
            .ok_or(DeepDrillError::WrongInputCount)?;
        if ingredients.len() != 1 {
            return Err(DeepDrillError::WrongInputCount);
        }
        let results = value
            .get("results")
            .and_then(Value::as_array)
            .ok_or(DeepDrillError::WrongResultCount)?;
        if results.len() != 1 {
            return Err(DeepDrillError::WrongResultCount);
        }
        let entry = &results[0];
        let item = entry
            .get("id")
            .and_then(Value::as_str)
            .filter(|item| !item.is_empty())
            .ok_or(DeepDrillError::BadResult)?;
        let count = entry.get("count").and_then(Value::as_i64).unwrap_or(1);
        if !(1..=99).contains(&count) {
            return Err(DeepDrillError::BadResult);
        }
        let time = value
            .get("time")
            .and_then(Value::as_u64)
            .filter(|time| *time > 0)
            .ok_or(DeepDrillError::BadTime)?;
        Ok(Self {
            id: id.to_owned(),
            ingredient: ingredient_json(&ingredients[0]),
            result: RecipeResult {
                item: item.to_owned(),
                count: count as i32,
            },
            time: u32::try_from(time).unwrap_or(u32::MAX),
        })
    }
}

/// The Deep Drill's state: the buffer, the progress toward the next output and
/// the recipe it belongs to.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct DeepDrill {
    pub energy: i32,
    pub progress: u32,
    pub recipe: String,
}

impl DeepDrill {
    /// An empty drill.
    #[must_use]
    #[allow(
        dead_code,
        reason = "pure API: the glue builds the state from NBT, the tests use the empty one"
    )]
    pub fn new() -> Self {
        Self::default()
    }

    /// One server tick at the machine's per-step cost.
    pub fn tick_with(&mut self, work: Option<Work<'_>>, cost: i32) -> Step {
        advance(
            &mut self.energy,
            &mut self.progress,
            &mut self.recipe,
            work,
            cost,
        )
    }
}

// ---------------------------------------------------------------------------
// Slice 16: the Enderic Laser arm (`oritech:laser_arm_block`)
// ---------------------------------------------------------------------------

/// `OritechConfig.LaserArmConfig.energyCapacity` (`OritechConfig.java:405`).
pub const LASER_ARM_CAPACITY: i32 = 20_000;
/// `OritechConfig.LaserArmConfig.maxEnergyInsertion` (`:406`, `128 * 8`): the
/// most one neighbour insert may move into the arm's buffer.
pub const LASER_ARM_MAX_INSERT: i32 = 1024;
/// `OritechConfig.LaserArmConfig.energyPerTick` (`:407`): what one firing
/// costs, at addon speed 1 (`energyRequiredToFire`, `LaserArmBlockEntity.java:506-508`).
pub const LASER_ARM_ENERGY_PER_TICK: i32 = 128;
/// `OritechConfig.LaserArmConfig.range` (`:410`): the most Manhattan distance
/// the arm may target (`trySetNewTarget`, `LaserArmBlockEntity.java:535-539`).
pub const LASER_ARM_RANGE: i32 = 128;
/// `LaserArmBlockEntity`'s inventory (`:92`, `new SimpleInventoryStorage(3, …)`):
/// three slots, which hold what the arm mines upstream.
pub const LASER_ARM_SLOTS: usize = 3;
/// `LaserArmBlockEntity.getCorePositions` (`:656-660`): one core.
pub const LASER_ARM_CORE_OFFSET: [i32; 3] = [1, 0, 0];

/// Which insert rule a laser target takes: the registered
/// `transferPowerBehavior` (`LaserArmBlockBehavior.java:67-106`, registered for
/// the Atomic Forge, the Deep Drill and the Enchantment Catalyst at `:107-109`)
/// inserts ignoring the target's own limit, while the generic capability path
/// (`:35`, `DynamicEnergyStorage.insert`) respects it.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LaserFeed {
    IgnoringLimit,
    Limited,
}

/// One firing tick of the arm at a target that holds FE: `(moved, cost)` —
/// what lands in the target and what the arm pays. Upstream fires only with at
/// least `energyRequiredToFire()` stored (`LaserArmBlockEntity.serverTick`,
/// `:161`); the transfer is the room left in the target (none when full, or
/// when its capacity is at most 1) capped at one firing's worth, and for a
/// `Limited` target also at its per-insert limit; the arm then pays the whole
/// firing cost whenever anything moved (`fireAtBlocks`, `:181-183` deducts
/// `energyRequiredToFire()` in full).
#[must_use]
pub fn laser_transfer(
    arm_energy: i32,
    target_energy: i32,
    target_capacity: i32,
    target_max_insert: i32,
    feed: LaserFeed,
    firing_energy: i32,
) -> (i32, i32) {
    if arm_energy < firing_energy || target_capacity <= 1 {
        return (0, 0);
    }
    let room = target_capacity - target_energy.max(0);
    if room <= 0 {
        return (0, 0);
    }
    let mut moved = room.min(firing_energy);
    if feed == LaserFeed::Limited {
        moved = moved.min(target_max_insert.max(0));
    }
    if moved <= 0 {
        (0, 0)
    } else {
        (moved, firing_energy)
    }
}

/// `OritechConfig.LaserArmConfig.blockBreakEnergyBase`
/// (`OritechConfig.java:406`): the base FE cost of breaking one block.
pub const LASER_ARM_BLOCK_BREAK_ENERGY_BASE: i32 = 1024;
/// `OritechConfig.blockBreakHardnessExponentialFactor` (`:33-35`, default
/// 0.5): the exponent the target block's hardness is raised to.
pub const LASER_ARM_HARDNESS_EXPONENT: f64 = 0.5;

/// The FE of break progress one block needs
/// (`targetBlockEnergyNeeded`, `LaserArmBlockEntity.java:541`): the base
/// times the block's hardness to the exponent times the gathered addon
/// efficiency, truncated as the Java `(int)` cast truncates. An unminable
/// hardness (negative or non-finite) needs 0 here and is refused by
/// [`laser_minable`] before this is ever asked; a non-positive or non-finite
/// efficiency is degenerate (no shipped addon gathers one) and also needs 0.
#[must_use]
pub fn laser_block_break_energy(hardness: f32, efficiency: f32) -> i32 {
    if !hardness.is_finite() || hardness < 0.0 || !efficiency.is_finite() || efficiency <= 0.0 {
        return 0;
    }
    let needed = f64::from(LASER_ARM_BLOCK_BREAK_ENERGY_BASE)
        * f64::from(hardness).powf(LASER_ARM_HARDNESS_EXPONENT)
        * f64::from(efficiency);
    if !needed.is_finite() || needed <= 0.0 {
        0
    } else if needed >= f64::from(i32::MAX) {
        i32::MAX
    } else {
        needed as i32
    }
}

/// Whether the arm may mine `block_id` at `hardness`
/// (`trySetNewTarget`, `:535-539`, and the registered block behaviours,
/// `LaserArmBlockBehavior.java:64-65`): a real block (not air) whose destroy
/// time is known and not negative. Bedrock (hardness -1) and the target
/// block (registered noop upstream) are never mined.
#[must_use]
pub fn laser_minable(block_id: &str, hardness: Option<f32>) -> bool {
    matches!(hardness, Some(value) if value.is_finite() && value >= 0.0)
        && !matches!(
            block_id,
            "minecraft:air" | "minecraft:cave_air" | "minecraft:void_air" | "minecraft:target"
        )
}

/// One firing against a minable block: the progress after it, whether the
/// block finished breaking, and what the arm paid for the firing.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct LaserMiningStep {
    /// Break progress carried after this firing (the needed amount is
    /// subtracted on a finish, `:226`, so the overshoot carries over).
    pub progress: i32,
    /// Whether this firing finished the block.
    pub finished: bool,
    /// FE the arm pays: one whole firing (`:181-183`) or 0 when it could
    /// not fire at all.
    pub cost: i32,
}

/// One mining firing (`LaserArmBlockBehavior.java:50-53`): add one firing's
/// worth (`energyRequiredToFire`, 128 at speed 1 and 192 under a speed addon)
/// of progress; when the progress reaches the block's needed FE the block
/// breaks and only the needed amount leaves the progress. An arm holding
/// less than one firing does not fire (`serverTick`, `:161`).
#[must_use]
pub fn laser_mining_step(
    progress: i32,
    hardness: f32,
    arm_energy: i32,
    firing_energy: i32,
    efficiency: f32,
) -> LaserMiningStep {
    let firing = firing_energy.max(0);
    if arm_energy < firing {
        return LaserMiningStep {
            progress: progress.max(0),
            finished: false,
            cost: 0,
        };
    }
    let reached = progress.max(0).saturating_add(firing);
    let needed = laser_block_break_energy(hardness, efficiency);
    LaserMiningStep {
        progress: if reached >= needed {
            reached - needed
        } else {
            reached
        },
        finished: reached >= needed,
        cost: firing,
    }
}

/// Whether `target` is within aiming range of `arm`: Manhattan distance at
/// most [`LASER_ARM_RANGE`] (`trySetNewTarget`, `:535-539`).
#[must_use]
pub fn laser_in_range(arm: [i32; 3], target: [i32; 3]) -> bool {
    arm.iter()
        .zip(target.iter())
        .map(|(from, to)| i64::from(*to) - i64::from(*from))
        .map(i64::abs)
        .sum::<i64>()
        <= i64::from(LASER_ARM_RANGE)
}

// ---------------------------------------------------------------------------
// Slice 17: the target designator (`oritech:target_designator`)
// ---------------------------------------------------------------------------

/// What one designator click does (`LaserTargetDesignator.useOn`,
/// `item/tools/LaserTargetDesignator.java:26-88`): store the clicked position
/// on the held stack, aim a clicked laser arm at the stored position, or do
/// nothing (the port carries no hunter addons, drone port or power poles, so
/// those three upstream branches have no counterpart here).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum DesignatorAction {
    /// Store the clicked position on the designator stack
    /// (`ComponentContent.TARGET_POSITION`, `:81`).
    Store([i32; 3]),
    /// Aim the clicked laser arm at the position the stack already holds
    /// (`setTargetFromDesignator`, `:50-56`); the stored value stays on the
    /// stack (only the power-pole branch removes it, `:74`).
    AimAt([i32; 3]),
    /// Cycle the hunter-fitted arm's saved mode (`:46-49`) and stop: the
    /// stored position is neither applied nor replaced, and the arm's own
    /// position is not stored.
    CycleHunter(HunterMode),
    /// Nothing changes. Air never reaches `useOn` in game (`:78-87` falls to
    /// `super.useOn`); the pure rule answers anyway so the glue stays total.
    Nothing,
}

/// One designator click on `clicked`: upstream's branch order is the hunter
/// cycle on a hunter-fitted arm first (`:46-49`), then the arm apply when a
/// position is stored, then every other non-air block stores — including the
/// arm itself when nothing is stored yet, which falls through to the store
/// (`LaserTargetDesignator.java:43-85`).
#[must_use]
pub fn designator_click(
    clicked: [i32; 3],
    clicked_is_air: bool,
    clicked_is_laser_arm: bool,
    arm_hunter_mode: Option<HunterMode>,
    stored: Option<[i32; 3]>,
) -> DesignatorAction {
    if clicked_is_air {
        DesignatorAction::Nothing
    } else if clicked_is_laser_arm && let Some(mode) = arm_hunter_mode {
        DesignatorAction::CycleHunter(mode.next())
    } else if clicked_is_laser_arm && let Some(target) = stored {
        DesignatorAction::AimAt(target)
    } else {
        DesignatorAction::Store(clicked)
    }
}

// ---------------------------------------------------------------------------
// Slice 19: the laser arm's addons and redstone gate
// ---------------------------------------------------------------------------

/// `LaserArmBlockEntity.getAddonSlots` (`LaserArmBlockEntity.java:701-706`):
/// one addon slot beside the arm. Unrotated here (this port models no facing),
/// as every other machine's slot offset (slice 5, deviation 1).
pub const LASER_ARM_ADDON_OFFSET: [i32; 3] = [-1, 0, 0];

/// `energyRequiredToFire` (`LaserArmBlockEntity.java:506-508`):
/// `(int)(energyPerTick * (1 / speed))`. The jar multiplies in float and its
/// `(int)` cast truncates, so the arithmetic stays f32 in the jar's order:
/// `128 * (1 / (2/3))` is exactly 192 in float, where the same quotient taken
/// in f64 would truncate to 191. A non-positive or non-finite quotient
/// saturates to the jar's `(int)` extremes.
#[must_use]
pub fn laser_firing_energy(speed: f32) -> i32 {
    let raw = LASER_ARM_ENERGY_PER_TICK as f32 * (1.0_f32 / speed);
    if raw.is_nan() {
        0
    } else if raw == f32::INFINITY {
        i32::MAX
    } else if raw == f32::NEG_INFINITY {
        i32::MIN
    } else {
        // Rust's float-to-int cast truncates toward zero and saturates, the
        // same two things the jar's `(int)` cast does.
        raw as i32
    }
}

/// Whether the arm is redstone-disabled this tick (`serverTick`, `:161` gates
/// on `!redstonePowered`). Two upstream pushes write that one field: the
/// arm's own `neighborChanged` reads the signal at the arm
/// (`LaserArmBlock.java:92-102`, no addon needed), and a connected Control
/// Unit Addon in its slot pushes the signal at its own position
/// (`RedstoneAddonBlock.java:54-64`, mode `INPUT_CONTROL` by default). Either
/// source powered disables the arm.
#[must_use]
pub fn laser_redstone_disables(
    direct_powered: bool,
    addon_connected: bool,
    addon_powered: bool,
) -> bool {
    direct_powered || redstone_disables(addon_connected, addon_powered)
}

// ---------------------------------------------------------------------------
// Slice 20: hunter mode and budding energizing
// ---------------------------------------------------------------------------

/// `OritechConfig.LaserArmConfig.damageTickBase` (`OritechConfig.java:407`):
/// the base lightning damage one damaging firing deals.
pub const LASER_HUNTER_DAMAGE_BASE: f32 = 2.0;
/// `LaserArmBlockEntity.hunterRange`'s cap (`:323-327`): at most three
/// hunter addons widen the scan.
pub const LASER_HUNTER_MAX_ADDONS: i32 = 3;

/// `hunterRange` (`LaserArmBlockEntity.java:323-327`):
/// `4^min(hunterAddons, 3) + 0.5`, measured from the laser head's centre.
#[must_use]
pub fn laser_hunter_range(hunter_addons: i32) -> f64 {
    let count = hunter_addons.clamp(0, LASER_HUNTER_MAX_ADDONS);
    4.0_f64.powi(count) + 0.5
}

/// `getDamageTick` (`LaserArmBlockEntity.java:510-512`):
/// `damageTickBase * (1 / speed)`, in f32 in the jar's order.
#[must_use]
pub fn laser_hunter_damage_tick(speed: f32) -> f32 {
    LASER_HUNTER_DAMAGE_BASE * (1.0_f32 / speed)
}

/// Whether a firing at `game_time` lands its damage
/// (`LaserArmEntityBehavior.fireAtEntity`, `:34-38`): only every tenth tick;
/// the other ticks still pay the firing (`fireAtLivingEntities`, `:194-197`).
#[must_use]
pub fn laser_hunter_damage_due(game_time: i64) -> bool {
    game_time.rem_euclid(10) == 0
}

/// Whether `block_id` takes the budding behaviour: the jar's
/// `oritech:laser_accelerated` tag (its `#c:budding_blocks` entry) plus the
/// behaviour registered for `minecraft:budding_amethyst`,
/// `LaserArmBlockBehavior.java:43-44,127`.
#[must_use]
pub fn laser_accelerated(block_id: &str) -> bool {
    block_id == "minecraft:budding_amethyst"
}

/// Whether an aimed budding block may be energized this tick
/// (`LaserArmBlockBehavior.java:115-117`): every fortieth tick resets the
/// target instead (no firing, no cost).
#[must_use]
pub fn laser_energize_due(game_time: i64) -> bool {
    game_time.rem_euclid(40) != 0
}

/// `HunterTargetMode` (`LaserArmBlockEntity.java:1014-1035`): the arm's saved
/// hunter filter, cycled by a designator click on a hunter-fitted arm
/// (`LaserTargetDesignator.java:46-49`).
#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub enum HunterMode {
    /// Only `Enemy` mobs (`huntedTarget`, `:353-354`); the shipped default.
    #[default]
    HostileOnly,
    /// `Enemy` plus animals and water animals (`:355-358`).
    HostileNeutral,
    /// Every living target (`:359`).
    All,
}

impl HunterMode {
    /// The jar's saved ordinal (`HunterTargetMode.value`, `:1017-1023`).
    #[must_use]
    pub const fn value(self) -> i32 {
        match self {
            Self::HostileOnly => 1,
            Self::HostileNeutral => 2,
            Self::All => 3,
        }
    }

    /// `HunterTargetMode.fromValue` (`:1031-1032`): an unknown value reads as
    /// `HOSTILE_ONLY`.
    #[must_use]
    pub fn from_value(value: i32) -> Self {
        match value {
            2 => Self::HostileNeutral,
            3 => Self::All,
            _ => Self::HostileOnly,
        }
    }

    /// `HunterTargetMode.next` (`:1034-1035`): `(ordinal + 1) % 3`.
    #[must_use]
    pub const fn next(self) -> Self {
        match self {
            Self::HostileOnly => Self::HostileNeutral,
            Self::HostileNeutral => Self::All,
            Self::All => Self::HostileOnly,
        }
    }

    /// The readout's word for the mode (`/oritech info`).
    #[must_use]
    pub const fn name(self) -> &'static str {
        match self {
            Self::HostileOnly => "hostile",
            Self::HostileNeutral => "neutral",
            Self::All => "all",
        }
    }

    /// The jar's own message text for the designator's confirmation
    /// (`message.oritech.target_designator.hunter_*`).
    #[must_use]
    pub const fn message(self) -> &'static str {
        match self {
            Self::HostileOnly => "hostile mobs only",
            Self::HostileNeutral => "hostile and neutral mobs (pets excluded)",
            Self::All => "all non-player mobs",
        }
    }
}

/// The coarse living class the pin can report (`MobCategory` in the glue),
/// mirrored here so the hunter filter stays a pure rule.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum HunterClass {
    /// A player: always taken, whatever the mode, because the arm charges the
    /// chestplate they wear instead of hurting them (`huntedTarget` returns
    /// true for `Player` before its mode switch, `LaserArmBlockEntity.java:350`).
    Player,
    /// `MobCategory::Monster`.
    Monster,
    /// `MobCategory::Creature` / `Axolotl`.
    Animal,
    /// `MobCategory::WaterCreature` / `UndergroundWaterCreature`.
    WaterAnimal,
    /// Every other category (villagers, allays, golems, ambient mobs).
    Other,
}

/// `huntedTarget` (`LaserArmBlockEntity.java:348-361`): which living class each
/// mode takes. A player is taken by every mode (its chestplate is charged); the
/// rest follow the mode. Upstream distinguishes `Animal` with no love cause and
/// `WaterAnimal`; the pin reports a category, so the animal classes stand in
/// (deviation recorded in `notes.md` slice 53).
#[must_use]
pub fn hunter_accepts(mode: HunterMode, class: HunterClass) -> bool {
    if class == HunterClass::Player {
        // `huntedTarget` returns true for `Player` before its mode switch
        // (`LaserArmBlockEntity.java:350`): the arm charges, never hurts.
        return true;
    }
    match mode {
        HunterMode::HostileOnly => class == HunterClass::Monster,
        HunterMode::HostileNeutral => matches!(
            class,
            HunterClass::Monster | HunterClass::Animal | HunterClass::WaterAnimal
        ),
        HunterMode::All => true,
    }
}

// ---------------------------------------------------------------------------
// Slice 21: the arm's special addons (quarry, yield, silk touch, crop filter)
// ---------------------------------------------------------------------------

/// The most yield addons whose fortune level the arm counts
/// (`gatherAddonStats` caps `yieldAddons` at 3, `LaserArmBlockEntity.java:479`;
/// the drop tool enchants at most level 3 too, `DestroyerBlockEntity.java:256`).
pub const LASER_MAX_YIELD_ADDONS: i32 = 3;

/// `areaSize` (`LaserArmBlockEntity.java:469-471,486-487`): starts at 1 and
/// grows by one per Quarry Addon in the gathered slots.
#[must_use]
pub fn laser_area_size(quarry_addons: i32) -> i32 {
    1 + quarry_addons.max(0)
}

/// The fortune level a yield count enchants on the drop tool
/// (`DestroyerBlockEntity.getLootDrops`, `:251-256`): the count, capped at 3.
#[must_use]
pub fn laser_yield_level(yield_addons: i32) -> u32 {
    u32::try_from(yield_addons.clamp(0, LASER_MAX_YIELD_ADDONS)).unwrap_or(0)
}

/// Which enchantment the mining finish puts on its sample tool, if any
/// (`finishBlockBreaking`, `LaserArmBlockEntity.java:233-239`): silk touch
/// wins over fortune when both addons are fitted, and an unfitted arm mines
/// with the empty tool upstream passes.
#[must_use]
pub fn laser_drop_enchant(silk_touch: bool, yield_addons: i32) -> Option<(&'static str, u32)> {
    if silk_touch {
        Some(("minecraft:silk_touch", 1))
    } else {
        match laser_yield_level(yield_addons) {
            0 => None,
            level => Some(("minecraft:fortune", level)),
        }
    }
}

/// The looting level a hunter kill lends its victim's loot roll
/// (`getLaserPlayerEntity`, `LaserArmBlockEntity.java:282-287`): the fake
/// laser player's sword is enchanted `Math.min(yieldAddons, 3)` looting when
/// both a hunter and a yield addon are fitted. The pin gives a hurt no weapon
/// to carry it (`EntityRef::hurt` takes direct/causing entities only), so the
/// level is supplied where the loot table reads it (`enchanted_entity_loot`).
#[must_use]
pub fn laser_hunter_looting(yield_addons: i32) -> u32 {
    laser_yield_level(yield_addons)
}

/// The enchantment id every entity loot table names for looting.
pub const LOOTING_ENCHANTMENT: &str = "minecraft:looting";

/// The level an entity's loot table reads for `enchantment` while a hunter
/// kill's `pending` looting level is in force: only looting is raised, to the
/// larger of the two, so a real attacker's level is never lowered.
#[must_use]
pub fn hunter_loot_level(pending: u32, enchantment: &str, level: u32) -> u32 {
    if enchantment == LOOTING_ENCHANTMENT {
        level.max(pending)
    } else {
        level
    }
}

/// The saved creeper flag a hunter firing sets
/// (`LaserArmEntityBehavior.chargeEntityBehavior`:
/// `entity.getEntityData().set(Creeper.DATA_IS_POWERED, true)`, `:53-63`), as
/// `Creeper` reads and saves it: the `powered` byte, 1 when charged.
pub const CREEPER_POWERED_NBT: (&str, i8) = ("powered", 1);

/// The NBT patch a hunter firing merges into its target: a creeper is charged,
/// anything else is left alone. Upstream registers the charge behaviour for
/// `EntityType.CREEPER` only and sets it on every firing at one, before the
/// damage rule (so before the tenth-tick gate).
#[must_use]
pub fn hunter_charge(kind: &str) -> Option<(&'static str, i8)> {
    (kind == "minecraft:creeper").then_some(CREEPER_POWERED_NBT)
}

// ---------------------------------------------------------------------------
// Slice 56: player chestplate charging (transferPowerBehavior)
// ---------------------------------------------------------------------------

/// The exo chestplate's FE buffer, from upstream's startup config
/// (`OritechStartupConfig.exoChestplate`, a `ToolConfig`): capacity, the most
/// one insert moves and the most one extract moves.
pub const EXO_CHESTPLATE_CAPACITY: u32 = 5_000_000;
/// The most one insert moves into the chestplate (`chargeSpeed`).
pub const EXO_CHESTPLATE_MAX_INSERT: u32 = 10_000;
/// The most one extract takes out of the chestplate (`energyUsage`).
pub const EXO_CHESTPLATE_MAX_EXTRACT: u32 = 10_000;

/// What one insert puts into the chestplate: the offer, up to the item's input
/// limit and the room it has left (an `EnergyHandler`'s insert, as the arm's
/// firing uses it).
#[must_use]
pub fn chestplate_charge(held: u32, offered: u32) -> u32 {
    offered
        .min(EXO_CHESTPLATE_MAX_INSERT)
        .min(EXO_CHESTPLATE_CAPACITY.saturating_sub(held))
}

/// What one extract takes out of the chestplate: the ask, up to the item's
/// output limit and what it holds.
#[must_use]
pub fn chestplate_discharge(held: u32, asked: u32) -> u32 {
    asked.min(EXO_CHESTPLATE_MAX_EXTRACT).min(held)
}

/// How often the worn chestplate hands energy out (`tickPeriod = 10` in
/// `BackstorageExoArmorItem.inventoryTick`).
pub const EXO_DISTRIBUTE_PERIOD: i64 = 10;
/// The least the pack must hold to hand any out (`packStorage.getAmount() < 10`
/// returns in `distributePower`).
pub const EXO_DISTRIBUTE_MINIMUM: u32 = 10;

/// Whether the worn chestplate hands energy out at `game_time`
/// (`world.getGameTime() % tickPeriod == 0`).
#[must_use]
pub fn exo_distribute_due(game_time: i64) -> bool {
    game_time.rem_euclid(EXO_DISTRIBUTE_PERIOD) == 0
}

/// What the worn chestplate hands one target in one pass: nothing under the
/// minimum it keeps, else its own FE up to its output limit and the target's
/// room (`EnergyApi.transfer(pack, target, Long.MAX_VALUE, false)`).
#[must_use]
pub fn exo_distribute(pack_held: u32, target_held: u32, target_capacity: u32) -> u32 {
    if pack_held < EXO_DISTRIBUTE_MINIMUM {
        return 0;
    }
    pack_held
        .min(EXO_CHESTPLATE_MAX_EXTRACT)
        .min(target_capacity.saturating_sub(target_held))
}

/// The quarry scan distance for an aim (`findNextBlockBreakTarget`,
/// `LaserArmBlockEntity.java:302-314`): the ray starts 1.5 blocks out of the
/// head, so the room past the first block is `(int)(dist - 1.5) - 1`, and the
/// scan is the smaller of `areaSize` and that room. A scan of 1 or less queues
/// nothing upstream (`:313`).
#[must_use]
pub fn laser_scan_distance(area_size: i32, arm: [i32; 3], centre: [i32; 3]) -> i32 {
    let delta = [
        f64::from(centre[0] - arm[0]),
        f64::from(centre[1] - arm[1]),
        f64::from(centre[2] - arm[2]),
    ];
    let distance = (delta[0] * delta[0] + delta[1] * delta[1] + delta[2] * delta[2]).sqrt();
    let room = (distance - 1.5) as i32 - 1;
    area_size.min(room)
}

/// The offsets of the quarry cube around its centre
/// (`findNextAreaBlockTarget`, `LaserArmBlockEntity.java:394-410`): every
/// offset with each component in `[-scan, scan)` except the centre itself.
/// Which of those cells hold a minable block is the glue's read.
#[must_use]
pub fn laser_area_offsets(scan_distance: i32) -> Vec<[i32; 3]> {
    let scan = scan_distance.max(0);
    let mut cells = Vec::new();
    for x in -scan..scan {
        for y in -scan..scan {
            for z in -scan..scan {
                if [x, y, z] != [0, 0, 0] {
                    cells.push([x, y, z]);
                }
            }
        }
    }
    cells
}

/// Whether a crop block is immature
/// (`DestroyerBlockEntity.isImmatureCrop`, `:163-168`, the predicate
/// `LaserArmBlockBehavior.java:31` refuses): the age-bearing vanilla crops
/// below their maximum age, and any other block `BlockStates::is_bonemealable`
/// reports as `instanceof BonemealableBlock` (the pin's closest query to
/// `isValidBonemealTarget`: an age-less bonemealable such as a sapling, grass
/// block or sugar cane may still grow, so it is held).
#[must_use]
pub fn laser_immature_crop(block_id: &str, age: Option<i32>, bonemealable: bool) -> bool {
    let maximum = match block_id {
        "minecraft:wheat" | "minecraft:carrots" | "minecraft:potatoes" => 7,
        "minecraft:beetroots" | "minecraft:nether_wart" | "minecraft:sweet_berry_bush" => 3,
        "minecraft:pitcher_plant" | "minecraft:cocoa" => 2,
        "minecraft:torchflower_crop" => 1,
        // Outside the age table the pin can only say whether the block is
        // `instanceof BonemealableBlock`, not whether it is valid at this
        // position: hold it (it may still grow) rather than destroy it.
        _ => return bonemealable,
    };
    matches!(age, Some(age) if age < maximum)
}

/// Whether the crop filter refuses this firing: a filter is fitted and the
/// aimed block is an immature crop (`LaserArmBlockBehavior.java:31-32` returns
/// false before any transfer, energize or mining branch runs).
#[must_use]
pub fn laser_crop_skips(
    has_crop_filter: bool,
    block_id: &str,
    age: Option<i32>,
    bonemealable: bool,
) -> bool {
    has_crop_filter && laser_immature_crop(block_id, age, bonemealable)
}

// ---------------------------------------------------------------------------
// Slice 22: the Combi Addon (Heart of the Machine)
// ---------------------------------------------------------------------------

/// `BaseAddonData` (`MachineAddonController.java:358-368`) as the combi entity
/// stores it: the aggregated multipliers and bonuses of the addons the
/// Addon Splicer shrunk into this combi. The laser arm does not read these
/// fields (its combi branch reads only the four counters below); they travel
/// in the stored shape so the data is not lost.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct CombiBase {
    pub speed: f32,
    pub efficiency: f32,
    pub capacity_bonus: i64,
    pub insert_bonus: i64,
    pub chambers: i32,
    pub burst_ticks: i32,
}

impl Default for CombiBase {
    fn default() -> Self {
        Self {
            speed: 1.0,
            efficiency: 1.0,
            capacity_bonus: 0,
            insert_bonus: 0,
            chambers: 0,
            burst_ticks: 0,
        }
    }
}

/// `ShrinkerBlockEntity.ShrunkAddonData` (`ShrinkerBlockEntity.java:446-456`):
/// what one combi carries — the spliced base data plus the special-addon
/// tally the splicer collected (`gatherAddonStats`, `:148-173`). A combi
/// placed without the component stores nothing upstream, and every getter
/// then answers the zero value (`CombiAddonEntity.java:67-90`); [`Default`]
/// here is that zero value.
#[derive(Debug, Clone, Copy, PartialEq, Default)]
pub struct ShrunkAddonData {
    pub base: CombiBase,
    pub fluid: bool,
    pub quarry_count: i32,
    pub yield_count: i32,
    pub crop_filter: bool,
    pub silk: bool,
}

/// The laser arm's four special counters resolved for one firing
/// (`gatherAddonStats` + `getAdditionalStatFromAddon`,
/// `LaserArmBlockEntity.java:468-502`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct LaserCounters {
    pub area_size: i32,
    pub yield_addons: i32,
    pub crop_filter: bool,
    pub silk_touch: bool,
}

/// The four counters from the fitted blocks, with a combi's stored tally
/// replacing all four when one is fitted (`:497-502` assigns, it does not
/// increment). The combi area keeps the reset base one the jar's assignment
/// loses (see notes.md slice 22): a spliced quarry count goes through the
/// same 1 + count rule as a plain Quarry Addon.
#[must_use]
pub fn laser_counters(
    quarry_addons: i32,
    yield_addons: i32,
    crop_filter: bool,
    silk_touch: bool,
    combi: Option<&ShrunkAddonData>,
) -> LaserCounters {
    match combi {
        Some(stored) => LaserCounters {
            area_size: laser_area_size(stored.quarry_count),
            yield_addons: stored.yield_count,
            crop_filter: stored.crop_filter,
            silk_touch: stored.silk,
        },
        None => LaserCounters {
            area_size: laser_area_size(quarry_addons),
            yield_addons,
            crop_filter,
            silk_touch,
        },
    }
}

// ---------------------------------------------------------------------------
// Slice 23: the Addon Splicer (ShrinkerBlockEntity)
// ---------------------------------------------------------------------------

/// `BlockContent.MACHINE_EXTENDER` (`BlockContent.java:258`): the Machine
/// Addon Extender — default settings with `withExtender(true)`. Its own
/// contribution is reach: an extender in a machine's base addon slot makes
/// the scan offer its six neighbours as further slots
/// (`MachineAddonController.getAllAddons`, `:187-195`).
pub const EXTENDER_ADDON: &str = "oritech:machine_extender";

/// `OritechConfig.addonConfig.addonShrinkerRF` (default **50,000,000**,
/// `OritechConfig.java:436`): the splicer's buffer capacity — and the amount
/// one shrink spends, because `doShrink` requires the buffer **full** and
/// subtracts the whole capacity (`ShrinkerBlockEntity.java:116,122`).
pub const SHRINKER_CAPACITY: i32 = 50_000_000;

/// `getDefaultInsertRate` (`:327-330`): the capacity over 60 — **833,333**
/// FE a tick at the shipped default.
pub const SHRINKER_MAX_INSERT: i32 = SHRINKER_CAPACITY / 60;

/// `getCorePositions` (`:333-340`): the four core offsets (no facing here).
pub const SHRINKER_CORE_OFFSETS: [[i32; 3]; 4] = [[1, 0, -1], [0, 0, -1], [1, 0, 1], [0, 0, 1]];

/// `getAddonSlots` (`:306-310`): the splicer's one base addon slot.
pub const SHRINKER_ADDON_OFFSET: [i32; 3] = [1, 0, 0];

/// `serverTick`'s edge (`ShrinkerBlockEntity.java:103-110`): a shrink starts
/// only when the neighbour signal rises, and the previous level is stored
/// either way, so a held signal never re-fires.
#[must_use]
pub fn redstone_rising_edge(was_active: bool, now_active: bool) -> bool {
    now_active && !was_active
}

/// The addons the splicer's scan connects (`getAllAddons` over its one base
/// slot): the base block when it is an addon, plus — when that block is an
/// extender and the core quality allows one (`layeredExtenders` defaults
/// false; the extender count must stay under `(int) quality`, so quality 0
/// admits none) — the addon blocks among its six neighbours
/// (`getNeighbors`, `MachineAddonController.java:344-351`). One extender
/// level only; a chained extender stays a plain connected block here.
#[must_use]
pub fn splicer_connected(
    base: Option<&'static str>,
    neighbours: &[Option<&'static str>],
    quality: f32,
) -> Vec<&'static str> {
    let Some(base) = base.filter(|block| ADDON_BLOCKS.contains(block)) else {
        return Vec::new();
    };
    // An extender the budget refuses is skipped whole, not merely not
    // expanded (`continue` before the entry is added, `:170-177`).
    if base == EXTENDER_ADDON && quality < 1.0 {
        return Vec::new();
    }
    let mut connected = vec![base];
    // One extender level, and only when the iteration budget admits an
    // extender at all: `(int) quality + 1` iterations with the extender
    // count held under that minus one (`:128,170-177`), which needs
    // quality >= 1. A combi in the base slot stops the scan upstream
    // (`:197-201`); it is no extender, so it never expands here either.
    if base == EXTENDER_ADDON && quality >= 1.0 {
        connected.extend(
            neighbours
                .iter()
                .flatten()
                .copied()
                .filter(|block| ADDON_BLOCKS.contains(block)),
        );
    }
    connected
}

/// `gatherAddonStats`' tally (`ShrinkerBlockEntity.java:148-173`): the base
/// data the shared gather produces over the connected blocks, plus one count
/// per special addon kind among them. The extender counts nothing — it only
/// extends the link.
#[must_use]
pub fn splicer_tally(blocks: &[&str]) -> ShrunkAddonData {
    let gathered = Addons::gather(blocks, ADDON_MODE);
    ShrunkAddonData {
        base: CombiBase {
            speed: gathered.speed,
            efficiency: gathered.efficiency,
            capacity_bonus: i64::from(gathered.capacity_bonus),
            insert_bonus: i64::from(gathered.insert_bonus),
            chambers: i32::try_from(gathered.chambers).unwrap_or(i32::MAX),
            burst_ticks: gathered.burst_ticks,
        },
        fluid: blocks.contains(&FLUID_ADDON),
        quarry_count: i32::try_from(blocks.iter().filter(|b| **b == QUARRY_ADDON).count())
            .unwrap_or(i32::MAX),
        yield_count: i32::try_from(blocks.iter().filter(|b| **b == YIELD_ADDON).count())
            .unwrap_or(i32::MAX),
        crop_filter: blocks.contains(&CROP_FILTER_ADDON),
        silk: blocks.contains(&SILK_ADDON),
    }
}

/// `doShrink`'s gates (`:114-120`): the buffer full (the whole capacity is
/// spent), at least one connected addon, and the one output slot empty.
#[must_use]
pub fn splicer_can_shrink(energy: i32, connected: usize, output_empty: bool) -> bool {
    energy >= SHRINKER_CAPACITY && connected > 0 && output_empty
}

// ---------------------------------------------------------------------------
// Slice 24: the sole-combi base data on generic machines
// ---------------------------------------------------------------------------

/// Slice 26: the scan-stop prefix of a slot-ordered addon scan
/// (`MachineAddonController.getAllAddons`, `:197-201`): every addon scanned
/// up to and including the first combi; slots queued after it are never
/// scanned. `connected` are the fitted addon blocks in slot order.
#[must_use]
pub fn scan_stop<'a>(connected: &'a [&'a str]) -> &'a [&'a str] {
    match connected.iter().position(|block| *block == COMBI_ADDON) {
        Some(index) => &connected[..=index],
        None => connected,
    }
}

/// Slice 29: whether the stopped scan connects a Control Unit Addon —
/// the redstone gate's membership on a multi-slot machine. Upstream
/// writes a controller for exactly the `getAllAddons` result
/// (`writeAddons`, `MachineAddonController.java:273-288`), so only a
/// control unit inside the scanned prefix can push
/// `onRedstoneEvent`; one queued after the combi is fitted but never
/// scanned and cannot gate. `fitted` are the fitted blocks in slot order.
#[must_use]
pub fn gate_connected(fitted: &[&str]) -> bool {
    scan_stop(fitted).contains(&REDSTONE_ADDON)
}

/// The fitted combi's tally when the scan-stop result is that combi alone
/// (`MachineAddonController.gatherAddonStats`, `:217-221` over the
/// `getAllAddons` result, `:197-201`): a combi scanned first ends sole in
/// the result however many addons sit in later slots, and the sole-combi
/// gather takes `CombiAddonEntity.getBaseData()` as the whole machine tally.
/// `combi` is the tally the glue read from the fitted combi's block entity;
/// `connected` are the fitted blocks in slot order, combi included.
#[must_use]
pub fn sole_combi_tally<'a>(
    connected: &[&str],
    combi: Option<&'a ShrunkAddonData>,
) -> Option<&'a ShrunkAddonData> {
    let stopped = scan_stop(connected);
    (stopped.len() == 1 && stopped[0] == COMBI_ADDON)
        .then_some(combi)
        .flatten()
}

/// The centrifuge's fluid switch (`CentrifugeBlockEntity.java:160-164`): a
/// Fluid Addon block in the scan-stop result switches it, and so does a combi
/// the scan reached whose stored tally carries the fluid flag
/// (`CombiAddonEntity.hasFluid`, `:77-80`) - `getAdditionalStatFromAddon` is
/// called on every result entry, sole combi included (`:217-218`, `:246`).
/// `combi` is the fitted combi's tally (first in slot order), when one fits.
#[must_use]
pub fn centrifuge_fluid_switch(connected: &[&str], combi: Option<&ShrunkAddonData>) -> bool {
    let stopped = scan_stop(connected);
    stopped.contains(&FLUID_ADDON)
        || (stopped.contains(&COMBI_ADDON) && combi.is_some_and(|tally| tally.fluid))
}

/// Slice 27: the pulverizer's core quality (`PulverizerBlockEntity.
/// getCoreQuality`, `:135-137`), overriding the default 1
/// (`MachineAddonController.java:53-55`): `(int) quality + 1` scan iterations
/// and an extender budget of `(int) quality` (`:112,170-177`).
pub const PULVERIZER_CORE_QUALITY: f32 = 2.0;

/// `getNeighbors` (`MachineAddonController.java:344-351`): the six offsets an
/// extender queues for the next scan iteration, in the order the jar lists
/// them. No face or facing limit applies to any of the six.
pub const EXTENDER_NEIGHBOUR_OFFSETS: [[i32; 3]; 6] = [
    [-1, 0, 0],
    [1, 0, 0],
    [0, 0, -1],
    [0, 0, 1],
    [0, -1, 0],
    [0, 1, 0],
];

/// `getAllAddons` over base slots at absolute `base` positions, with
/// `block_at` the neighbour read: slot-ordered BFS where an admitted extender
/// queues its six neighbours for the next iteration, extenders are admitted
/// while `(int) quality` budget lasts (a refused extender is skipped whole),
/// each position is scanned once, and a combi stops the scan discarding the
/// queued extended positions (`:170-207`). Addon ids only, in scan order;
/// non-addon positions queue nothing.
#[must_use]
pub fn extended_scan(
    base: &[[i32; 3]],
    block_at: &dyn Fn([i32; 3]) -> Option<&'static str>,
    quality: f32,
) -> Vec<&'static str> {
    extended_scan_entries(base, block_at, quality)
        .into_iter()
        .map(|entry| entry.1)
        .collect()
}

/// [`extended_scan`] with the scanned positions kept, in scan order: the
/// redstone gate's membership list (slice 28 — upstream's `writeAddons`
/// sets the controller for exactly these positions, gate log cited).
/// Same BFS, budget, dedup and combi stop as [`extended_scan`], which is
/// this fn's id projection.
#[must_use]
pub fn extended_scan_entries(
    base: &[[i32; 3]],
    block_at: &dyn Fn([i32; 3]) -> Option<&'static str>,
    quality: f32,
) -> Vec<([i32; 3], &'static str)> {
    let max_iterations = quality as i32 + 1;
    if max_iterations <= 0 {
        return Vec::new();
    }
    let budget = max_iterations - 1;
    let mut queued: Vec<[i32; 3]> = base.to_vec();
    let mut searched: Vec<[i32; 3]> = Vec::new();
    let mut result: Vec<([i32; 3], &'static str)> = Vec::new();
    let mut found_extenders = 0;
    for _ in 0..max_iterations {
        if queued.is_empty() {
            break;
        }
        let mut to_add: Vec<[i32; 3]> = Vec::new();
        let mut stopped = false;
        for pos in &queued {
            if searched.contains(pos) {
                continue;
            }
            searched.push(*pos);
            let Some(id) = block_at(*pos) else {
                continue;
            };
            if !ADDON_BLOCKS.contains(&id) {
                continue;
            }
            if id == EXTENDER_ADDON {
                if found_extenders < budget {
                    found_extenders += 1;
                } else {
                    continue;
                }
            }
            result.push((*pos, id));
            if id == EXTENDER_ADDON {
                for offset in EXTENDER_NEIGHBOUR_OFFSETS {
                    let neighbour = [
                        pos[0].saturating_add(offset[0]),
                        pos[1].saturating_add(offset[1]),
                        pos[2].saturating_add(offset[2]),
                    ];
                    if !searched.contains(&neighbour) && !to_add.contains(&neighbour) {
                        to_add.push(neighbour);
                    }
                }
            }
            if id == COMBI_ADDON {
                to_add.clear();
                stopped = true;
                break;
            }
        }
        if stopped {
            break;
        }
        queued = to_add;
    }
    result
}

/// Slice 30: the assembler's scan ids over its three base slots at its
/// assembly quality — [`extended_scan`] at the assembler's bases. The
/// quality is the multiblock core average (`MultiblockMachineController`
/// `:175-176`), read by the glue from saved assembly state; budget and
/// combi stop are the shared scan's.
#[must_use]
pub fn assembler_scan(
    base: &[[i32; 3]],
    block_at: &dyn Fn([i32; 3]) -> Option<&'static str>,
    quality: f32,
) -> Vec<&'static str> {
    extended_scan(base, block_at, quality)
}

/// Slice 31: the centrifuge's scan ids over its two base slots at its
/// assembly quality (the single core above, tier as the average) —
/// [`extended_scan`] at the centrifuge's bases.
#[must_use]
pub fn centrifuge_scan(
    base: &[[i32; 3]],
    block_at: &dyn Fn([i32; 3]) -> Option<&'static str>,
    quality: f32,
) -> Vec<&'static str> {
    extended_scan(base, block_at, quality)
}

/// Slice 31: the foundry's scan ids over its two base slots at its
/// assembly quality (the three-core average) — [`extended_scan`] at
/// the foundry's bases, the assembler's composition (slice 30).
#[must_use]
pub fn foundry_scan(
    base: &[[i32; 3]],
    block_at: &dyn Fn([i32; 3]) -> Option<&'static str>,
    quality: f32,
) -> Vec<&'static str> {
    extended_scan(base, block_at, quality)
}

/// Slice 32: the furnace's scan ids over its one below-controller slot
/// at its assembly quality (the single core average) —
/// [`extended_scan`] at the furnace's base.
#[must_use]
pub fn furnace_scan(
    base: &[[i32; 3]],
    block_at: &dyn Fn([i32; 3]) -> Option<&'static str>,
    quality: f32,
) -> Vec<&'static str> {
    extended_scan(base, block_at, quality)
}

/// Slice 32: the chiller's scan ids over its one slot at its assembly
/// quality (the single core average) — [`extended_scan`] at the
/// chiller's base.
#[must_use]
pub fn chiller_scan(
    base: &[[i32; 3]],
    block_at: &dyn Fn([i32; 3]) -> Option<&'static str>,
    quality: f32,
) -> Vec<&'static str> {
    extended_scan(base, block_at, quality)
}

/// Slice 33: the lava generator's scan ids over its two base slots at
/// its assembly quality (the single core average) —
/// [`extended_scan`] at the lava generator's bases.
#[must_use]
pub fn lava_scan(
    base: &[[i32; 3]],
    block_at: &dyn Fn([i32; 3]) -> Option<&'static str>,
    quality: f32,
) -> Vec<&'static str> {
    extended_scan(base, block_at, quality)
}

/// Slice 33: the laser arm's scan ids over its one base slot at its
/// assembly quality (the single core average) —
/// [`extended_scan`] at the arm's base. The arm's counters read the
/// same result per entry (`LaserArmBlockEntity.java:483-502`).
#[must_use]
pub fn laser_scan(
    base: &[[i32; 3]],
    block_at: &dyn Fn([i32; 3]) -> Option<&'static str>,
    quality: f32,
) -> Vec<&'static str> {
    extended_scan(base, block_at, quality)
}

impl Addons {
    /// A machine's tally from a combi's stored base
    /// (`CombiAddonEntity.getBaseData`, `:47-50`): the fields are the
    /// `BaseAddonData` longs narrowed to this port's figures, clamped.
    #[must_use]
    pub fn from_combi(tally: &ShrunkAddonData) -> Self {
        let base = &tally.base;
        let narrowed = |value: i64| value.clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32;
        Self {
            speed: base.speed,
            efficiency: base.efficiency,
            capacity_bonus: narrowed(base.capacity_bonus),
            insert_bonus: narrowed(base.insert_bonus),
            chambers: u32::try_from(base.chambers.max(0)).unwrap_or(u32::MAX),
            burst_ticks: narrowed(i64::from(base.burst_ticks)),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A test value read through the package's own reader (there is no registry dependency).
    fn json(text: &str) -> Value {
        Value::parse(text).unwrap_or_else(|| panic!("the test JSON is malformed: {text}"))
    }

    fn work(id: &'static str, time: u32) -> Option<Work<'static>> {
        Some(Work { id, time })
    }

    #[test]
    fn consuming_the_last_input_empties_the_slot_instead_of_keeping_it() {
        // The SDK refuses `set_count(0)`, so a one-item input that is written back would
        // stay in its slot while the operation's output was already granted: a powered
        // pulverizer would then create output from the same item for ever.
        assert_eq!(
            after_consuming(1),
            None,
            "the last item leaves the slot empty"
        );
        assert_eq!(after_consuming(2), Some(1));
        assert_eq!(after_consuming(64), Some(63));
    }

    #[test]
    fn a_burn_tick_makes_32_fe_and_spends_one_tick() {
        let mut generator = Generator {
            energy: 0,
            progress: 1600,
            max_burn: 1600,
        };
        assert_eq!(generator.tick(), GENERATOR_ENERGY_PER_TICK);
        assert_eq!(generator.energy, 32);
        assert_eq!(generator.progress, 1599);
        assert_eq!(generator.max_burn, 1600);
    }

    #[test]
    fn a_buffer_without_room_for_a_whole_tick_does_not_burn() {
        let mut generator = Generator {
            energy: GENERATOR_CAPACITY - 31,
            progress: 10,
            max_burn: 1600,
        };
        assert_eq!(generator.tick(), 0);
        assert_eq!(generator.energy, GENERATOR_CAPACITY - 31);
        assert_eq!(generator.progress, 10);
        assert!(!generator.can_fit());
        assert!(!generator.wants_fuel());
    }

    #[test]
    fn a_full_buffer_takes_no_fuel() {
        let mut generator = Generator {
            energy: GENERATOR_CAPACITY,
            progress: 0,
            max_burn: 0,
        };
        assert!(!generator.wants_fuel());
        assert!(!generator.load_fuel(1600));
        assert_eq!(generator.progress, 0);
    }

    #[test]
    fn one_coal_is_1600_ticks_and_stops_at_the_capacity() {
        // No drain: the burn pauses at 49,984 FE (1,562 ticks in), keeping the
        // rest of the fuel, as upstream's `canFitEnergy` does.
        let mut generator = Generator::new();
        assert!(generator.load_fuel(1600));
        assert_eq!(generator.progress, 1600);
        assert_eq!(generator.max_burn, 1600);
        let mut made = 0;
        for _ in 0..1600 {
            made += generator.tick();
        }
        assert_eq!(made, 49_984);
        assert_eq!(generator.energy, 49_984);
        assert_eq!(generator.progress, 1600 - 1_562);

        // With a drain after every tick the whole coal is spent: 1,600 x 32.
        let mut drained = Generator::new();
        assert!(drained.load_fuel(1600));
        let mut total = 0;
        for _ in 0..1600 {
            total += drained.tick();
            drained.energy = 0;
        }
        assert_eq!(total, 51_200);
        assert_eq!(drained.progress, 0);
    }

    #[test]
    fn a_fuel_without_burn_time_is_not_taken() {
        let mut generator = Generator::new();
        assert!(!generator.load_fuel(0));
        assert_eq!(generator.progress, 0);
        assert_eq!(generator.max_burn, 0);
        assert!(!is_fuel(0));
        assert!(is_fuel(1));
    }

    #[test]
    fn the_room_is_never_negative() {
        assert_eq!(Generator::new().room(), GENERATOR_CAPACITY);
        assert_eq!(
            Generator {
                energy: GENERATOR_CAPACITY + 1,
                ..Generator::new()
            }
            .room(),
            0
        );
        assert_eq!(clamp_energy(-5, GENERATOR_CAPACITY), 0);
        assert_eq!(
            clamp_energy(GENERATOR_CAPACITY + 5, GENERATOR_CAPACITY),
            GENERATOR_CAPACITY
        );
    }

    #[test]
    fn a_working_tick_spends_32_fe_and_counts_up() {
        let mut pulverizer = Pulverizer {
            energy: 10_000,
            ..Pulverizer::new()
        };
        assert_eq!(
            pulverizer.tick(work("oritech:pulverizer/bone", 100)),
            Step::Working
        );
        assert_eq!(pulverizer.energy, 10_000 - MACHINE_ENERGY_PER_TICK);
        assert_eq!(pulverizer.progress, 1);
        assert_eq!(pulverizer.recipe, "oritech:pulverizer/bone");
    }

    #[test]
    fn the_operation_finishes_at_the_recipes_time() {
        let mut pulverizer = Pulverizer {
            energy: 10_000,
            ..Pulverizer::new()
        };
        for tick in 1..100 {
            assert_eq!(
                pulverizer.tick(work("oritech:pulverizer/bone", 100)),
                Step::Working,
                "tick {tick}"
            );
        }
        assert_eq!(
            pulverizer.tick(work("oritech:pulverizer/bone", 100)),
            Step::Finished
        );
        // 100 ticks x 32 FE = 3,200 FE, exactly.
        assert_eq!(pulverizer.energy, 10_000 - 3_200);
        assert_eq!(pulverizer.progress, 0);
    }

    #[test]
    fn a_starved_machine_keeps_its_progress() {
        let mut pulverizer = Pulverizer {
            energy: MACHINE_ENERGY_PER_TICK - 1,
            progress: 40,
            recipe: "oritech:pulverizer/bone".to_owned(),
        };
        assert_eq!(
            pulverizer.tick(work("oritech:pulverizer/bone", 100)),
            Step::Starved
        );
        assert_eq!(pulverizer.energy, MACHINE_ENERGY_PER_TICK - 1);
        assert_eq!(pulverizer.progress, 40);
    }

    #[test]
    fn no_work_resets_the_progress_without_spending_fe() {
        let mut pulverizer = Pulverizer {
            energy: 5_000,
            progress: 40,
            recipe: "oritech:pulverizer/bone".to_owned(),
        };
        assert_eq!(pulverizer.tick(None), Step::Idle);
        assert_eq!(pulverizer.progress, 0);
        assert_eq!(pulverizer.recipe, "");
        assert_eq!(pulverizer.energy, 5_000);
    }

    #[test]
    fn another_recipe_restarts_the_operation() {
        let mut pulverizer = Pulverizer {
            energy: 5_000,
            progress: 40,
            recipe: "oritech:pulverizer/bone".to_owned(),
        };
        assert_eq!(
            pulverizer.tick(work("oritech:pulverizer/blaze", 100)),
            Step::Working
        );
        assert_eq!(pulverizer.progress, 1);
        assert_eq!(pulverizer.recipe, "oritech:pulverizer/blaze");
    }

    #[test]
    fn the_parser_reads_the_jar_shape() {
        let recipe = PulverizerRecipe::parse(
            "oritech:pulverizer/bone",
            r#"{
                "type": "oritech:pulverizer",
                "ingredients": [ { "item": "minecraft:bone" } ],
                "results": [ { "count": 6, "id": "minecraft:bone_meal" } ],
                "time": 100
            }"#,
        )
        .unwrap();
        assert_eq!(recipe.id, "oritech:pulverizer/bone");
        assert_eq!(recipe.time, 100);
        assert_eq!(
            recipe.ingredient,
            Value::String("minecraft:bone".to_owned())
        );
        assert_eq!(
            recipe.results,
            vec![RecipeResult {
                item: "minecraft:bone_meal".to_owned(),
                count: 6
            }]
        );
    }

    #[test]
    fn the_parser_reads_a_tag_ingredient() {
        let recipe = PulverizerRecipe::parse(
            "oritech:pulverizer/coalore",
            r#"{
                "type": "oritech:pulverizer",
                "ingredients": [ { "tag": "minecraft:coal_ores" } ],
                "results": [ { "count": 2, "id": "minecraft:coal" } ],
                "time": 100
            }"#,
        )
        .unwrap();
        assert_eq!(
            recipe.ingredient,
            Value::String("#minecraft:coal_ores".to_owned())
        );
    }

    #[test]
    fn the_parser_refuses_what_the_machine_cannot_run() {
        let base = r#""type":"oritech:pulverizer","time":100"#;
        assert_eq!(
            PulverizerRecipe::parse("r", r#"{"type":"oritech:pulverizer"}"#),
            Err(RecipeError::WrongInputCount)
        );
        assert_eq!(
            PulverizerRecipe::parse(
                "r",
                &format!(
                    r#"{{{base},"ingredients":[],"results":[{{"id":"minecraft:coal","count":1}}]}}"#
                )
            ),
            Err(RecipeError::WrongInputCount)
        );
        assert_eq!(
            PulverizerRecipe::parse(
                "r",
                &format!(r#"{{{base},"ingredients":[{{"item":"minecraft:bone"}}],"results":[]}}"#)
            ),
            Err(RecipeError::WrongResultCount)
        );
        assert_eq!(
            PulverizerRecipe::parse(
                "r",
                r#"{"type":"oritech:pulverizer","ingredients":[{"item":"minecraft:bone"}],"results":[{"id":"minecraft:bone_meal","count":1}]}"#
            ),
            Err(RecipeError::BadTime)
        );
        assert_eq!(
            PulverizerRecipe::parse(
                "r",
                &format!(
                    r#"{{{base},"ingredients":[{{"item":"minecraft:bone"}}],"results":[{{"count":0}}]}}"#
                )
            ),
            Err(RecipeError::BadResult)
        );
        assert_eq!(
            PulverizerRecipe::parse("r", "not json"),
            Err(RecipeError::Unreadable)
        );
    }

    #[test]
    fn an_output_must_match_its_slot_and_fit() {
        let result = RecipeResult {
            item: "minecraft:coal".to_owned(),
            count: 2,
        };
        assert!(output_fits(None, &result, 64));
        assert!(output_fits(Some(("minecraft:coal", 62)), &result, 64));
        assert!(!output_fits(Some(("minecraft:coal", 63)), &result, 64));
        assert!(!output_fits(Some(("minecraft:bone", 1)), &result, 64));
    }

    #[test]
    fn an_empty_output_slot_rejects_a_result_larger_than_one_stack() {
        let too_many = RecipeResult {
            item: "minecraft:bone_meal".to_owned(),
            count: 99,
        };
        assert!(
            !output_fits(None, &too_many, 64),
            "99 items do not fit an empty 64-stack slot"
        );
        let exactly = RecipeResult {
            item: "minecraft:bone_meal".to_owned(),
            count: 64,
        };
        assert!(output_fits(None, &exactly, 64));
    }

    #[test]
    fn can_output_checks_every_result_in_its_own_slot() {
        let recipe = PulverizerRecipe::parse(
            "oritech:pulverizer/bone",
            r#"{
                "type": "oritech:pulverizer",
                "ingredients": [ { "item": "minecraft:bone" } ],
                "results": [ { "count": 6, "id": "minecraft:bone_meal" } ],
                "time": 100
            }"#,
        )
        .unwrap();
        assert!(can_output(&recipe, [None, None], |_| 64));
        assert!(can_output(
            &recipe,
            [Some(("minecraft:bone_meal", 58)), None],
            |_| 64
        ));
        assert!(!can_output(
            &recipe,
            [Some(("minecraft:bone_meal", 59)), None],
            |_| 64
        ));
        assert!(!can_output(
            &recipe,
            [Some(("minecraft:coal", 1)), None],
            |_| 64
        ));
    }

    #[test]
    fn an_ingredient_mapping_covers_item_tag_and_list() {
        assert_eq!(
            ingredient_json(&json(r#"{"item": "minecraft:bone"}"#)),
            Value::String("minecraft:bone".to_owned())
        );
        assert_eq!(
            ingredient_json(&json(r#"{"tag": "minecraft:coals"}"#)),
            Value::String("#minecraft:coals".to_owned())
        );
        assert_eq!(
            ingredient_json(&json(r#"["minecraft:bone", "minecraft:blaze_rod"]"#)),
            json(r#"["minecraft:bone", "minecraft:blaze_rod"]"#)
        );
        assert_eq!(
            ingredient_json(&json(r#""minecraft:bone""#)),
            Value::String("minecraft:bone".to_owned())
        );
    }

    // -- slice 2: the Powered Furnace and the machine cores -------------------

    #[test]
    fn the_furnace_smelts_twice_as_fast_as_a_vanilla_furnace() {
        // `furnaceCraftingFinished`: `progress >= cookingTime * speedMultiplier`
        // with the config's 0.5, so vanilla's 200-tick smelt takes 100 here.
        assert_eq!(
            furnace_ticks(200),
            100,
            "an iron ore smelts in 100 ticks, half a vanilla furnace's 200"
        );
        assert_eq!(furnace_ticks(100), 50);
        assert_eq!(furnace_ticks(1), 1, "a one-tick recipe still needs a tick");
        assert_eq!(furnace_ticks(0), 1, "a smelt is never zero ticks");
    }

    #[test]
    fn the_furnace_spends_32_fe_a_tick() {
        // `calculateEnergyUsage`: `energyPerTick * efficiency(1) * (1 / 0.5) / 2`.
        let formula = (f64::from(FURNACE_ENERGY_PER_TICK) * (1.0 / FURNACE_SPEED) / 2.0) as i32;
        assert_eq!(furnace_energy_usage(), 32, "the jar's 32 FE a working tick");
        assert_eq!(
            furnace_energy_usage(),
            formula,
            "the usage is the config's formula, not a second independent number"
        );
    }

    #[test]
    fn the_furnace_finishes_in_100_ticks_for_3200_fe() {
        let mut furnace = Furnace {
            energy: FURNACE_CAPACITY,
            ..Furnace::new()
        };
        let dur = furnace_ticks(200);
        for tick in 1..dur {
            assert_eq!(
                furnace.tick(work("minecraft:iron_ingot_from_smelting_iron_ore", dur)),
                Step::Working,
                "tick {tick}"
            );
        }
        assert_eq!(
            furnace.tick(work("minecraft:iron_ingot_from_smelting_iron_ore", dur)),
            Step::Finished
        );
        assert_eq!(
            furnace.energy,
            FURNACE_CAPACITY - 32 * 100,
            "100 ticks x 32 FE = 3,200 FE"
        );
        assert_eq!(furnace.progress, 0);
    }

    #[test]
    fn the_furnace_keeps_progress_when_starved_and_resets_without_work() {
        let mut starved = Furnace {
            energy: furnace_energy_usage() - 1,
            progress: 40,
            recipe: "minecraft:iron_ingot_from_smelting_iron_ore".to_owned(),
        };
        assert_eq!(
            starved.tick(work("minecraft:iron_ingot_from_smelting_iron_ore", 100)),
            Step::Starved
        );
        assert_eq!(starved.progress, 40, "a starved smelt keeps its progress");
        assert_eq!(starved.energy, furnace_energy_usage() - 1);

        // Upstream's `else` branch: no recipe (or a blocked output) resets it.
        let mut idle = Furnace {
            energy: 5_000,
            progress: 40,
            recipe: "minecraft:iron_ingot_from_smelting_iron_ore".to_owned(),
        };
        assert_eq!(idle.tick(None), Step::Idle);
        assert_eq!(idle.progress, 0);
        assert_eq!(idle.recipe, "");
        assert_eq!(idle.energy, 5_000, "idling spends nothing");
    }

    #[test]
    fn the_smelting_parser_reads_the_pins_shape() {
        // The 26.3 file as the prepared resources hold it.
        let iron = SmeltingRecipe::parse(
            "minecraft:iron_ingot_from_smelting_iron_ore",
            r#"{
                "type": "minecraft:smelting",
                "cookingtime": 200,
                "experience": 0.7,
                "group": "iron_ingot",
                "ingredient": "minecraft:iron_ore",
                "result": { "id": "minecraft:iron_ingot" }
            }"#,
        )
        .unwrap();
        assert_eq!(iron.cooking_time, 200);
        assert_eq!(
            iron.ingredient,
            Value::String("minecraft:iron_ore".to_owned())
        );
        assert_eq!(
            iron.result,
            RecipeResult {
                item: "minecraft:iron_ingot".to_owned(),
                count: 1
            },
            "a result without a count is one item"
        );

        // A list ingredient and a counted result.
        let nuggets = SmeltingRecipe::parse(
            "minecraft:copper_nugget_from_smelting",
            r#"{
                "type": "minecraft:smelting",
                "cookingtime": 200,
                "ingredient": [ "minecraft:copper_pickaxe", "minecraft:copper_shovel" ],
                "result": { "id": "minecraft:copper_nugget", "count": 3 }
            }"#,
        )
        .unwrap();
        assert_eq!(
            nuggets.ingredient,
            json(r#"["minecraft:copper_pickaxe", "minecraft:copper_shovel"]"#)
        );
        assert_eq!(nuggets.result.count, 3);

        // `{item}` and `{tag}` read as the pin's `"id"` / `"#tag"`.
        let tagged = SmeltingRecipe::parse(
            "r",
            r#"{"type":"minecraft:smelting","cookingtime":200,
                "ingredient":{"tag":"minecraft:coals"},
                "result":{"id":"minecraft:torch","count":1}}"#,
        )
        .unwrap();
        assert_eq!(
            tagged.ingredient,
            Value::String("#minecraft:coals".to_owned())
        );
        let item = SmeltingRecipe::parse(
            "r",
            r#"{"type":"minecraft:smelting","ingredient":{"item":"minecraft:sand"},
                "result":{"id":"minecraft:glass"}}"#,
        )
        .unwrap();
        assert_eq!(item.ingredient, Value::String("minecraft:sand".to_owned()));
        assert_eq!(
            item.cooking_time, 200,
            "vanilla's SmeltingRecipe default is 200 ticks"
        );
    }

    #[test]
    fn the_smelting_parser_refuses_what_the_furnace_cannot_run() {
        assert_eq!(
            SmeltingRecipe::parse("r", "not json"),
            Err(SmeltError::Unreadable)
        );
        assert_eq!(
            SmeltingRecipe::parse(
                "r",
                r#"{"cookingtime":200,"result":{"id":"minecraft:glass"}}"#
            ),
            Err(SmeltError::Unreadable),
            "no type"
        );
        assert_eq!(
            SmeltingRecipe::parse(
                "r",
                r#"{"type":"minecraft:smelting","cookingtime":200,"result":{"id":"minecraft:glass"}}"#
            ),
            Err(SmeltError::BadIngredient)
        );
        assert_eq!(
            SmeltingRecipe::parse(
                "r",
                r#"{"type":"minecraft:smelting","cookingtime":200,"ingredient":"minecraft:sand"}"#
            ),
            Err(SmeltError::BadResult)
        );
        assert_eq!(
            SmeltingRecipe::parse(
                "r",
                r#"{"type":"minecraft:smelting","cookingtime":200,"ingredient":"minecraft:sand",
                    "result":{"id":"minecraft:glass","count":0}}"#
            ),
            Err(SmeltError::BadResult),
            "a count outside 1..=99"
        );
        assert_eq!(
            SmeltingRecipe::parse(
                "r",
                r#"{"type":"minecraft:smelting","cookingtime":0,"ingredient":"minecraft:sand",
                    "result":{"id":"minecraft:glass"}}"#
            ),
            Err(SmeltError::BadTime)
        );
    }

    #[test]
    fn only_the_seven_cores_are_cores_and_their_quality_is_their_tier() {
        assert_eq!(CORES.len(), 7, "the jar's MACHINE_CORE_1..7");
        for (index, core) in CORES.iter().enumerate() {
            assert_eq!(
                core_quality(core),
                Some(i32::try_from(index + 1).expect("seven fits")),
                "{core}"
            );
        }
        assert_eq!(CORE_OFFSET, [0, 1, 0], "the core sits one block above");
        assert_eq!(
            core_quality("oritech:powered_furnace_block"),
            None,
            "the controller is not a core"
        );
        assert_eq!(
            core_quality("oritech:machine_core_8"),
            None,
            "there is no eighth tier"
        );
        assert_eq!(core_quality("minecraft:iron_block"), None);
    }

    // -- slice 3: the Industrial Chiller --------------------------------------

    #[test]
    fn the_coolers_numbers_are_the_jars() {
        assert_eq!(COOLER_CAPACITY, 50_000, "coolerData.energyCapacity");
        assert_eq!(COOLER_MAX_INSERT, 256, "32 * 8");
        assert_eq!(COOLER_ENERGY_PER_TICK, 32, "coolerData.energyPerTick");
        assert_eq!(COOLER_TANK, 4_000, "SimpleFluidStorage(4 * bucketAmount())");
        assert_eq!(cooler_energy_usage(), 32, "32 * 1 * (1 / 1)");
        assert_eq!(cooler_ticks(200), 200, "a 200-tick file at speed 1");
        assert_eq!(cooler_ticks(0), 1, "never below one tick");
        assert_eq!(
            COOLER_CORE_OFFSET,
            [0, 0, -1],
            "getCorePositions: the core sits to the north"
        );
        assert_ne!(
            COOLER_CORE_OFFSET, CORE_OFFSET,
            "the two multiblocks do not share an offset"
        );
    }

    #[test]
    fn the_cooler_spends_32_fe_a_tick() {
        let mut cooler = Cooler {
            energy: 1_000,
            progress: 0,
            recipe: String::new(),
        };
        assert_eq!(cooler.tick(work("oritech:cooler/ice", 200)), Step::Working);
        assert_eq!(cooler.energy, 968, "one working tick is 32 FE");
        assert_eq!(cooler.progress, 1);
        assert_eq!(cooler.recipe, "oritech:cooler/ice");
    }

    #[test]
    fn the_cooler_finishes_in_200_ticks_for_6400_fe() {
        let mut cooler = Cooler {
            energy: COOLER_CAPACITY,
            progress: 0,
            recipe: String::new(),
        };
        let mut ticks = 0;
        loop {
            ticks += 1;
            if cooler.tick(work("oritech:cooler/ice", 200)) == Step::Finished {
                break;
            }
            assert!(ticks < 500, "the chiller never finished");
        }
        assert_eq!(ticks, 200, "the jar's `time: 200` at speed 1");
        assert_eq!(COOLER_CAPACITY - cooler.energy, 6_400, "200 ticks x 32 FE");
        assert_eq!(cooler.progress, 0, "the finished craft resets the progress");
    }

    #[test]
    fn a_starved_cooler_keeps_its_progress_and_no_work_resets_it() {
        let mut cooler = Cooler {
            energy: 10,
            progress: 40,
            recipe: "oritech:cooler/ice".to_owned(),
        };
        assert_eq!(cooler.tick(work("oritech:cooler/ice", 200)), Step::Starved);
        assert_eq!(cooler.progress, 40, "a starved craft keeps its progress");
        assert_eq!(cooler.energy, 10, "and spends nothing");

        let mut cooler = Cooler {
            energy: 100,
            progress: 40,
            recipe: "oritech:cooler/ice".to_owned(),
        };
        assert_eq!(cooler.tick(None), Step::Idle);
        assert_eq!(cooler.progress, 0, "no work resets the progress");
        assert!(cooler.recipe.is_empty(), "and forgets the recipe");
        assert_eq!(cooler.energy, 100, "without spending FE");
    }

    #[test]
    fn the_tank_holds_what_the_recipe_needs_and_nothing_else() {
        let water = FluidInput {
            fluid: "minecraft:water".to_owned(),
            amount: 1_000,
        };
        assert!(tank_matches(Some(("minecraft:water", 1_000)), &water));
        assert!(
            tank_matches(Some(("minecraft:water", 4_000)), &water),
            "a full tank has room for the craft"
        );
        assert!(
            !tank_matches(Some(("minecraft:water", 999)), &water),
            "a bucket short is not enough"
        );
        assert!(
            !tank_matches(Some(("minecraft:lava", 4_000)), &water),
            "lava is not water"
        );
        assert!(!tank_matches(None, &water), "an empty tank matches nothing");
        let steam = FluidInput {
            fluid: "#c:steam".to_owned(),
            amount: 32,
        };
        assert!(steam.is_tag());
        assert_eq!(
            steam.tag(),
            Some("c:steam"),
            "the `#` is the marker, not part of the name"
        );
        assert!(
            !tank_matches(Some(("minecraft:water", 4_000)), &steam),
            "with no tag service a tag still cannot match — it never means 'any fluid'"
        );
        // The pin's `fluid_in_tag`: a merged-tag membership query. A tank holding
        // a member matches, a non-member does not, and amount is still checked.
        let in_tag = |fluid: &str, tag: &str| fluid == "minecraft:lava" && tag == "c:steam";
        assert!(tank_matches_where(
            Some(("minecraft:lava", 32)),
            &steam,
            in_tag
        ));
        assert!(
            !tank_matches_where(Some(("minecraft:water", 4_000)), &steam, in_tag),
            "a fluid outside the tag does not match, however full the tank is"
        );
        assert!(
            !tank_matches_where(Some(("minecraft:lava", 31)), &steam, in_tag),
            "tag membership does not excuse a short tank"
        );
        assert!(
            !tank_matches_where(None, &steam, in_tag),
            "an empty tank holds no member of any tag"
        );
        assert!(
            tank_matches(
                None,
                &FluidInput {
                    fluid: String::new(),
                    amount: 0,
                }
            ),
            "a recipe that needs no fluid matches an empty tank"
        );
    }

    #[test]
    fn the_cooler_parser_reads_the_jars_ice_recipe() {
        let json = r#"{
          "type": "oritech:cooler",
          "fluidInput": {"fluid": "minecraft:water"},
          "ingredients": [],
          "results": [{"count": 3, "id": "minecraft:ice"}],
          "time": 200
        }"#;
        let recipe =
            CoolerRecipe::parse("oritech:cooler/ice", json).expect("the jar's ice recipe parses");
        assert_eq!(recipe.id, "oritech:cooler/ice");
        assert_eq!(recipe.fluid.fluid, "minecraft:water");
        assert_eq!(
            recipe.fluid.amount, 1_000,
            "FluidIngredient's amount defaults to one bucket"
        );
        assert_eq!(recipe.result.item, "minecraft:ice");
        assert_eq!(recipe.result.count, 3);
        assert_eq!(recipe.time, 200);
    }

    #[test]
    fn the_cooler_parser_reads_an_amount_and_a_tag() {
        let lava = r#"{
          "type": "oritech:cooler",
          "fluidInput": {"fluid": "minecraft:lava", "amount": 500},
          "ingredients": [],
          "results": [{"count": 2, "id": "minecraft:obsidian"}],
          "time": 200
        }"#;
        let recipe = CoolerRecipe::parse("oritech:cooler/obsidian", lava).expect("parses");
        assert_eq!(recipe.fluid.amount, 500, "an explicit amount is kept");
        assert_eq!(recipe.result.item, "minecraft:obsidian");
        assert_eq!(recipe.result.count, 2);

        let steam = r##"{
          "type": "oritech:cooler",
          "fluidInput": {"fluid": "#c:steam", "amount": 32},
          "ingredients": [],
          "results": [{"count": 3, "id": "minecraft:snow_block"}],
          "time": 200
        }"##;
        let recipe = CoolerRecipe::parse("oritech:cooler/snow", steam).expect("parses");
        assert_eq!(recipe.fluid.fluid, "#c:steam");
        assert!(recipe.fluid.is_tag());
    }

    #[test]
    fn the_cooler_parser_refuses_what_the_machine_cannot_run() {
        let good = r#"{"type":"oritech:cooler","fluidInput":{"fluid":"minecraft:water"},
            "ingredients":[],"results":[{"count":3,"id":"minecraft:ice"}],"time":200}"#;
        assert!(CoolerRecipe::parse("r", good).is_ok());

        let cases = [
            ("unreadable", "{", CoolerError::Unreadable),
            (
                "no type",
                r#"{"fluidInput":{"fluid":"minecraft:water"},
                    "results":[{"count":3,"id":"minecraft:ice"}],"time":200}"#,
                CoolerError::Unreadable,
            ),
            (
                "no fluid",
                r#"{"type":"oritech:cooler","fluidInput":{},
                    "results":[{"count":3,"id":"minecraft:ice"}],"time":200}"#,
                CoolerError::BadFluid,
            ),
            (
                "no fluidInput",
                r#"{"type":"oritech:cooler",
                    "results":[{"count":3,"id":"minecraft:ice"}],"time":200}"#,
                CoolerError::BadFluid,
            ),
            (
                "no results",
                r#"{"type":"oritech:cooler","fluidInput":{"fluid":"minecraft:water"},
                    "results":[],"time":200}"#,
                CoolerError::BadResult,
            ),
            (
                "two results",
                r#"{"type":"oritech:cooler","fluidInput":{"fluid":"minecraft:water"},
                    "results":[{"count":1,"id":"minecraft:ice"},{"count":1,"id":"minecraft:snow_block"}],
                    "time":200}"#,
                CoolerError::BadResult,
            ),
            (
                "a zero count",
                r#"{"type":"oritech:cooler","fluidInput":{"fluid":"minecraft:water"},
                    "results":[{"count":0,"id":"minecraft:ice"}],"time":200}"#,
                CoolerError::BadResult,
            ),
            (
                "no id",
                r#"{"type":"oritech:cooler","fluidInput":{"fluid":"minecraft:water"},
                    "results":[{"count":3}],"time":200}"#,
                CoolerError::BadResult,
            ),
            (
                "no time",
                r#"{"type":"oritech:cooler","fluidInput":{"fluid":"minecraft:water"},
                    "results":[{"count":3,"id":"minecraft:ice"}]}"#,
                CoolerError::BadTime,
            ),
            (
                "a zero time",
                r#"{"type":"oritech:cooler","fluidInput":{"fluid":"minecraft:water"},
                    "results":[{"count":3,"id":"minecraft:ice"}],"time":0}"#,
                CoolerError::BadTime,
            ),
        ];
        for (what, json, want) in cases {
            assert_eq!(CoolerRecipe::parse("r", json), Err(want), "{what}");
        }
    }

    #[test]
    fn a_cooler_output_must_fit_its_one_slot() {
        let ice = RecipeResult {
            item: "minecraft:ice".to_owned(),
            count: 3,
        };
        assert!(cooler_output_fits(None, &ice), "an empty slot takes 3");
        assert!(
            cooler_output_fits(Some(("minecraft:ice", 61)), &ice),
            "61 + 3 is exactly the cap"
        );
        assert!(
            !cooler_output_fits(Some(("minecraft:ice", 62)), &ice),
            "62 + 3 passes the 64-item cap"
        );
        assert!(
            !cooler_output_fits(Some(("minecraft:snow_block", 0)), &ice),
            "another item cannot share the slot"
        );
        assert!(
            !cooler_output_fits(
                None,
                &RecipeResult {
                    item: "minecraft:ice".to_owned(),
                    count: 65,
                }
            ),
            "a result larger than the cap never fits"
        );
    }

    #[test]
    fn one_craft_takes_exactly_the_recipes_amount_out_of_the_tank() {
        assert_eq!(after_draining(4_000, 1_000), Some(3_000));
        assert_eq!(
            after_draining(1_000, 1_000),
            None,
            "the last bucket empties the tank"
        );
        assert_eq!(after_draining(999, 1_000), None, "never negative");
    }

    #[test]
    fn the_lava_generators_numbers_are_the_jars() {
        // OritechConfig.generators.lavaGeneratorData:
        // `new BasicMachineConfig(b, "lavaGeneratorData", 100_000, 0, 64 * 8, 64)`.
        assert_eq!(LAVA_CAPACITY, 100_000, "energyCapacity");
        assert_eq!(LAVA_MAX_EXTRACT, 512, "maxEnergyExtraction = 64 * 8");
        assert_eq!(LAVA_ENERGY_PER_TICK, 64, "energyPerTick");
        assert_eq!(LAVA_TANK, 4_000, "SimpleFluidStorage(4 * bucketAmount())");
        assert_eq!(
            LAVA_CORE_OFFSET, CORE_OFFSET,
            "LavaGeneratorEntity.getCorePositions is the furnace's (0, 1, 0)"
        );
        assert_ne!(
            LAVA_CORE_OFFSET, COOLER_CORE_OFFSET,
            "the chiller's core is north, so the assembly cannot be hardcoded"
        );
        assert_eq!(lava_energy_usage(), 64, "energyPerTick * (1 / speed 1)");
        assert_eq!(lavagen_ticks(120), 120, "progress = recipeTime");
        assert_eq!(lavagen_ticks(0), 1, "a recipe is never zero ticks");
    }

    #[test]
    fn a_lava_burn_tick_makes_64_fe_and_spends_one_tick() {
        let mut generator = LavaGenerator {
            energy: 0,
            progress: 120,
            max_burn: 120,
            recipe: "oritech:lavagen/lava".to_owned(),
        };
        assert_eq!(generator.tick(), 64);
        assert_eq!(generator.energy, 64);
        assert_eq!(generator.progress, 119);
        assert_eq!(
            generator.max_burn, 120,
            "the recipe's length is not consumed"
        );
    }

    #[test]
    fn a_whole_lava_burn_is_120_ticks_and_7680_fe() {
        let mut generator = LavaGenerator {
            energy: 0,
            progress: 120,
            max_burn: 120,
            recipe: "oritech:lavagen/lava".to_owned(),
        };
        let mut made = 0;
        for _ in 0..120 {
            made += generator.tick();
        }
        assert_eq!(made, 7_680, "120 ticks x 64 FE");
        assert_eq!(generator.energy, 7_680);
        assert_eq!(generator.progress, 0, "the burn ended");
        assert_eq!(generator.tick(), 0, "an ended burn makes nothing");
        assert!(
            generator.wants_recipe(),
            "an ended burn wants the next recipe while the buffer has room"
        );
    }

    #[test]
    fn a_tag_fluid_input_resolves_through_the_pins_fluid_tag_query() {
        // The gap `blocked(fluid-whitelist: #c:naphtha)` recorded: `11cd443`
        // exposes `TagsHost::fluid_in_tag(fluid, tag)` ("Whether `fluid` is in
        // the fluid tag `tag` … over the merged fluid tags … An unknown tag is
        // false"). `tank_matches_where` is the rule that consumes it.
        let tag_input = FluidInput {
            fluid: "#minecraft:lava".to_owned(),
            amount: 100,
        };
        assert_eq!(tag_input.tag(), Some("minecraft:lava"));
        // A stand-in for the game's merged tags: lava is in `minecraft:lava`,
        // water is not.
        let lava_tag =
            |fluid: &str, tag: &str| fluid == "minecraft:lava" && tag == "minecraft:lava";
        assert!(
            tank_matches_where(Some(("minecraft:lava", 100)), &tag_input, lava_tag),
            "a tank of the tag's member satisfies the tag input"
        );
        assert!(
            !tank_matches_where(Some(("minecraft:water", 100)), &tag_input, lava_tag),
            "a fluid outside the tag never satisfies it"
        );
        // An unknown tag is false, not "any fluid" — the safety property the
        // old refusal was protecting.
        let unknown = |_: &str, _: &str| false;
        assert!(!tank_matches_where(
            Some(("minecraft:lava", 4_000)),
            &tag_input,
            unknown
        ));
        // A bare id still matches only itself, through the same function.
        let lava = FluidInput {
            fluid: "minecraft:lava".to_owned(),
            amount: 100,
        };
        assert!(tank_matches_where(
            Some(("minecraft:lava", 100)),
            &lava,
            unknown
        ));
        assert!(!tank_matches_where(
            Some(("minecraft:water", 100)),
            &lava,
            unknown
        ));
    }

    #[test]
    fn a_full_buffer_pauses_the_burn_and_keeps_the_rest() {
        // canFitEnergy: capacity >= amount + produced, so a buffer with 32 FE of
        // room cannot take a 64 FE tick and the burn waits for a drain.
        let mut generator = LavaGenerator {
            energy: LAVA_CAPACITY - 32,
            progress: 7,
            max_burn: 120,
            recipe: "oritech:lavagen/lava".to_owned(),
        };
        assert!(!generator.can_fit());
        assert_eq!(generator.tick(), 0);
        assert_eq!(generator.progress, 7, "the rest of the burn is kept");
        generator.energy = LAVA_CAPACITY - 64;
        assert!(generator.can_fit(), "exactly one tick's room fits");
        assert_eq!(generator.tick(), 64);
        assert_eq!(generator.progress, 6);
    }

    #[test]
    fn a_lava_recipe_only_loads_when_no_burn_is_left_and_the_buffer_has_room() {
        let mut generator = LavaGenerator::default();
        assert!(generator.wants_recipe(), "empty, so a recipe may load");
        assert!(generator.load_recipe(120, "oritech:lavagen/lava"));
        assert_eq!(generator.progress, 120);
        assert_eq!(generator.max_burn, 120);
        assert_eq!(generator.recipe, "oritech:lavagen/lava");
        assert!(
            !generator.load_recipe(800, "oritech:lavagen/sheolfire"),
            "a burning machine does not load another recipe"
        );
        assert_eq!(generator.recipe, "oritech:lavagen/lava");
        let mut full = LavaGenerator {
            energy: LAVA_CAPACITY,
            ..LavaGenerator::default()
        };
        assert!(!full.wants_recipe(), "a full buffer waits for a drain");
        assert!(!full.load_recipe(120, "oritech:lavagen/lava"));
        assert_eq!(full.progress, 0);
    }

    #[test]
    fn a_lava_recipe_is_100_mb_of_lava_for_120_ticks() {
        // The jar's data/oritech/recipe/lavagen/lava.json, verbatim.
        let json = r#"{
  "type": "oritech:lava_generator",
  "fluidInput": {
    "amount": 100,
    "fluid": "minecraft:lava"
  },
  "ingredients": [],
  "results": [],
  "time": 120
}"#;
        let recipe = LavaGenRecipe::parse("oritech:lavagen/lava", json)
            .expect("the jar's lava recipe parses");
        assert_eq!(recipe.fluid.fluid, "minecraft:lava");
        assert_eq!(recipe.fluid.amount, 100, "100 mB a burn");
        assert_eq!(recipe.time, 120, "time: 120");
        assert_eq!(lavagen_ticks(recipe.time), 120);
        assert_eq!(lava_energy_usage() * 120, 7_680);
    }

    #[test]
    fn the_sheolfire_recipe_names_a_fluid_this_pack_does_not_have() {
        // data/oritech/recipe/lavagen/sheolfire.json: the second recipe is the
        // same measured gap as the chiller's snow.json — the fluid is the mod's
        // own `oritech:still_sheol_fire`, which this package does not declare, so
        // the file is not carried and the recipe can never match here.
        //
        // This is a *declaration* gap, not the tag gap `11cd443` closed: the
        // input is a bare fluid id (`oritech:still_sheol_fire`), so no tag query
        // helps it. A fluid this package does not register is simply unknown to
        // the game, and a tank can never hold it.
        let json = r#"{
  "type": "oritech:lava_generator",
  "fluidInput": {
    "amount": 100,
    "fluid": "oritech:still_sheol_fire"
  },
  "ingredients": [],
  "results": [],
  "time": 800
}"#;
        let recipe = LavaGenRecipe::parse("oritech:lavagen/sheolfire", json)
            .expect("the jar's sheolfire recipe parses");
        assert_eq!(recipe.fluid.fluid, "oritech:still_sheol_fire");
        assert_eq!(recipe.fluid.amount, 100);
        assert_eq!(recipe.time, 800);
        assert_ne!(
            recipe.fluid.fluid, "minecraft:lava",
            "only the lava recipe can run in this package"
        );
    }

    #[test]
    fn a_lava_recipe_reads_its_fluid_with_the_cooler_s_default_bucket() {
        let bare = r#"{"type": "oritech:lava_generator", "fluidInput": {"fluid": "minecraft:lava"}, "ingredients": [], "results": [], "time": 120}"#;
        let recipe = LavaGenRecipe::parse("r", bare).expect("a fluid id and a time are enough");
        assert_eq!(
            recipe.fluid.amount, 1_000,
            "FluidIngredient defaults to a bucket"
        );
        for (json, want) in [
            (
                r#"{"type": "oritech:lava_generator", "time": 120}"#,
                LavaGenError::BadFluid,
            ),
            (
                r#"{"type": "oritech:lava_generator", "fluidInput": {"fluid": "minecraft:lava"}}"#,
                LavaGenError::BadTime,
            ),
            (
                r#"{"type": "oritech:lava_generator", "fluidInput": {"fluid": "minecraft:lava"}, "time": 0}"#,
                LavaGenError::BadTime,
            ),
            (
                r#"{"fluidInput": {"fluid": "minecraft:lava"}, "time": 120}"#,
                LavaGenError::Unreadable,
            ),
            ("not json", LavaGenError::Unreadable),
        ] {
            assert_eq!(LavaGenRecipe::parse("r", json), Err(want), "{json}");
        }
    }

    #[test]
    fn the_bio_generators_numbers_are_the_jars() {
        // OritechConfig.generators.bioGeneratorData:
        // `new BasicMachineConfig(b, "bioGeneratorData", 100_000, 0, 64 * 8, 64)`.
        assert_eq!(BIO_CAPACITY, 100_000, "energyCapacity");
        assert_eq!(BIO_MAX_EXTRACT, 512, "maxEnergyExtraction = 64 * 8");
        assert_eq!(BIO_ENERGY_PER_TICK, 64, "energyPerTick");
        assert_eq!(
            BIO_CORE_OFFSET, CORE_OFFSET,
            "BioGeneratorEntity.getCorePositions is the furnace's (0, 1, 0)"
        );
        assert_eq!(bio_energy_usage(), 64, "energyPerTick * (1 / speed 1)");
        assert_eq!(biogen_ticks(300), 300, "progress = recipeTime");
        assert_eq!(biogen_ticks(0), 1, "a recipe is never zero ticks");
        assert_eq!(
            BIO_OUTPUT_TARGETS, LAVA_OUTPUT_TARGETS,
            "BioGeneratorEntity.getOutputTargets is the lava generator's ten"
        );
    }

    #[test]
    fn a_bio_burn_tick_makes_64_fe_and_spends_one_tick() {
        let mut generator = BioGenerator {
            energy: 0,
            progress: 300,
            max_burn: 300,
            recipe: "oritech:biogen/rawbio".to_owned(),
        };
        assert_eq!(generator.tick(), 64);
        assert_eq!(generator.energy, 64);
        assert_eq!(generator.progress, 299);
        assert_eq!(
            generator.max_burn, 300,
            "the recipe's length is not consumed"
        );
    }

    #[test]
    fn a_whole_bio_burn_is_300_ticks_and_19200_fe() {
        let mut generator = BioGenerator::default();
        assert!(generator.load_recipe(300, "oritech:biogen/rawbio"));
        let mut made = 0;
        for _ in 0..300 {
            made += generator.tick();
        }
        assert_eq!(made, 19_200, "300 ticks x 64 FE");
        assert_eq!(generator.energy, 19_200);
        assert_eq!(generator.progress, 0, "the burn ended");
        assert_eq!(generator.tick(), 0, "an ended burn makes nothing");
        assert!(
            generator.wants_recipe(),
            "an ended burn wants the next recipe while the buffer has room"
        );
    }

    #[test]
    fn a_full_bio_buffer_pauses_the_burn_and_keeps_the_rest() {
        // canFitEnergy: capacity >= amount + produced, so a buffer with 32 FE of
        // room cannot take a 64 FE tick and the burn waits for a drain.
        let mut generator = BioGenerator {
            energy: BIO_CAPACITY - 32,
            progress: 7,
            max_burn: 300,
            recipe: "oritech:biogen/rawbio".to_owned(),
        };
        assert!(!generator.can_fit());
        assert_eq!(generator.tick(), 0);
        assert_eq!(generator.progress, 7, "the rest of the burn is kept");
        generator.energy = BIO_CAPACITY - 64;
        assert!(generator.can_fit(), "exactly one tick's room fits");
        assert_eq!(generator.tick(), 64);
        assert_eq!(generator.progress, 6);
    }

    #[test]
    fn a_bio_recipe_only_loads_when_no_burn_is_left_and_the_buffer_has_room() {
        let mut generator = BioGenerator::default();
        assert!(generator.wants_recipe(), "empty, so a recipe may load");
        assert!(generator.load_recipe(300, "oritech:biogen/rawbio"));
        assert_eq!(generator.progress, 300);
        assert_eq!(generator.max_burn, 300);
        assert_eq!(generator.recipe, "oritech:biogen/rawbio");
        assert!(
            !generator.load_recipe(5_400, "oritech:biogen/biomassblock"),
            "a burning machine does not load another recipe"
        );
        assert_eq!(generator.recipe, "oritech:biogen/rawbio");
        let mut full = BioGenerator {
            energy: BIO_CAPACITY,
            ..BioGenerator::default()
        };
        assert!(!full.wants_recipe(), "a full buffer waits for a drain");
        assert!(!full.load_recipe(300, "oritech:biogen/rawbio"));
        assert_eq!(full.progress, 0);
    }

    #[test]
    fn the_bio_recipe_parser_reads_the_jars_rawbio_file() {
        // The jar's data/oritech/recipe/biogen/rawbio.json, verbatim: the
        // ingredient is the mod's own tag (filled with vanilla plant matter),
        // the result list is empty, and one burn is 300 ticks.
        let json = r#"{
  "type": "oritech:bio_generator",
  "ingredients": [
    {
      "tag": "oritech:biomatter"
    }
  ],
  "results": [],
  "time": 300
}"#;
        let recipe =
            BioGenRecipe::parse("oritech:biogen/rawbio", json).expect("the jar file parses");
        assert_eq!(
            recipe.ingredient,
            Value::String("#oritech:biomatter".to_owned())
        );
        assert_eq!(recipe.time, 300);
        assert_eq!(recipe.id, "oritech:biogen/rawbio");
        for (json, want) in [
            (
                r#"{"type": "oritech:bio_generator", "ingredients": [{"item": "minecraft:wheat"}, {"item": "minecraft:kelp"}], "time": 300}"#,
                BioGenError::WrongInputCount,
            ),
            (
                r#"{"type": "oritech:bio_generator", "ingredients": [{"item": "minecraft:wheat"}]}"#,
                BioGenError::BadTime,
            ),
            (
                r#"{"type": "oritech:bio_generator", "ingredients": [{"item": "minecraft:wheat"}], "time": 0}"#,
                BioGenError::BadTime,
            ),
            (
                r#"{"ingredients": [{"item": "minecraft:wheat"}], "time": 300}"#,
                BioGenError::Unreadable,
            ),
            ("not json", BioGenError::Unreadable),
        ] {
            assert_eq!(BioGenRecipe::parse("r", json), Err(want), "{json}");
        }
    }

    #[test]
    fn the_tank_must_hold_a_lava_recipes_own_fluid_and_amount() {
        // `FluidMultiblockGeneratorBlockEntity.getRecipe`: the tank's fluid must
        // match and hold at least the recipe's amount. A tank of water is the
        // wrong-fluid control: it matches no lava recipe, so nothing burns.
        let lava = FluidInput {
            fluid: "minecraft:lava".to_owned(),
            amount: 100,
        };
        assert!(tank_matches(Some(("minecraft:lava", 100)), &lava));
        assert!(tank_matches(Some(("minecraft:lava", 4_000)), &lava));
        assert!(!tank_matches(Some(("minecraft:lava", 99)), &lava));
        assert!(
            !tank_matches(Some(("minecraft:water", 4_000)), &lava),
            "water is not lava"
        );
        assert!(!tank_matches(None, &lava), "an empty tank holds nothing");
    }

    #[test]
    fn the_lava_generator_pushes_to_the_jars_ten_targets() {
        // LavaGeneratorEntity.getOutputTargets: above(2), below, east, east.above,
        // south, south.above, west, west.above, north, north.above.
        let targets = lava_output_targets();
        assert_eq!(targets.len(), 10);
        assert_eq!(
            targets,
            &LAVA_OUTPUT_TARGETS[..],
            "the constant is what the push walks"
        );
        for want in [
            ([0, 2, 0], [0, -1, 0]),
            ([0, -1, 0], [0, -1, 0]),
            ([1, 0, 0], [-1, 0, 0]),
            ([1, 1, 0], [-1, 0, 0]),
            ([0, 0, 1], [0, 0, -1]),
            ([0, 1, 1], [0, 0, -1]),
            ([-1, 0, 0], [1, 0, 0]),
            ([-1, 1, 0], [1, 0, 0]),
            ([0, 0, -1], [0, 0, 1]),
            ([0, 1, -1], [0, 0, 1]),
        ] {
            assert!(targets.contains(&want), "missing target {want:?}");
        }
        assert!(
            !targets.iter().any(|(offset, _)| *offset == [0, 1, 0]),
            "there is no target directly above: the pair at (0, 2, 0) covers it"
        );
        let mut seen = targets.to_vec();
        seen.sort_unstable();
        seen.dedup();
        assert_eq!(seen.len(), 10, "no target is listed twice");
    }

    // --- slice 5: the addon system -------------------------------------------

    fn close(a: f32, b: f32) -> bool {
        (a - b).abs() < 1e-5
    }

    #[test]
    fn the_six_default_addon_blocks_carry_the_jars_settings() {
        // `BlockContent`'s six declarations and `OritechStartupConfig`'s defaults.
        let speed = addon_settings(SPEED_ADDON).expect("the speed addon");
        assert!(close(speed.speed, 0.5), "speedAddonSpeed");
        assert!(close(speed.efficiency, 1.2), "speedAddonEfficiency");
        assert_eq!((speed.capacity_bonus, speed.insert_bonus), (0, 0));
        assert_eq!((speed.chambers, speed.burst_ticks), (0, 0));

        let efficiency = addon_settings(EFFICIENCY_ADDON).expect("the efficiency addon");
        assert!(close(efficiency.speed, 1.0));
        assert!(
            close(efficiency.efficiency, 0.8),
            "efficiencyAddonEfficiency"
        );

        let ultimate = addon_settings(ULTIMATE_ADDON).expect("the ultimate addon");
        assert!(close(ultimate.speed, 0.25), "ultimateAddonSpeed");
        assert!(close(ultimate.efficiency, 1.1), "ultimateAddonEfficiency");

        let processing = addon_settings(PROCESSING_ADDON).expect("the processing addon");
        assert!(close(processing.efficiency, 1.5), "chamberAddonEfficiency");
        assert_eq!(processing.chambers, 1, "withChambers(1)");

        let capacitor = addon_settings(CAPACITOR_ADDON).expect("the capacitor addon");
        assert_eq!(capacitor.capacity_bonus, 2_000_000);
        assert_eq!(capacitor.insert_bonus, 2_000);

        let burst = addon_settings(BURST_ADDON).expect("the burst addon");
        assert_eq!(burst.burst_ticks, 240, "burstAddonTicks");

        assert!(
            addon_settings("oritech:machine_acceptor_addon").is_none(),
            "the other addon kinds belong to machine families this port does not carry"
        );
        assert!(addon_settings("minecraft:iron_block").is_none());
    }

    #[test]
    fn additive_addons_convert_the_jars_settings_back_to_multipliers() {
        // `OritechConfig.additiveAddons` defaults to true: add the bonus, then
        // invert the accumulator (`gatherAddonStats`).
        let speed = Addons::gather(&[SPEED_ADDON], ADDON_MODE);
        assert!(close(speed.speed, 2.0 / 3.0), "1 / (1 + 0.5)");
        assert!(close(speed.efficiency, 1.2), "1 / 0.8, then 1 + 0.2");

        let efficiency = Addons::gather(&[EFFICIENCY_ADDON], ADDON_MODE);
        assert!(close(efficiency.speed, 1.0));
        assert!(close(efficiency.efficiency, 1.0 / 1.2));

        let ultimate = Addons::gather(&[ULTIMATE_ADDON], ADDON_MODE);
        assert!(close(ultimate.speed, 1.0 / 1.75));
        assert!(close(ultimate.efficiency, 1.1));

        let processing = Addons::gather(&[PROCESSING_ADDON], ADDON_MODE);
        assert!(close(processing.efficiency, 1.5));
        assert_eq!(processing.chambers, 1);

        let mixed = Addons::gather(&[SPEED_ADDON, EFFICIENCY_ADDON], ADDON_MODE);
        assert!(close(mixed.speed, 2.0 / 3.0));
        assert!(
            close(mixed.efficiency, 1.0),
            "the two efficiency bonuses cancel"
        );

        assert_eq!(Addons::gather(&[], ADDON_MODE), Addons::default());
    }

    #[test]
    fn two_speed_addons_stack_additively_and_the_other_mode_multiplies() {
        let additive = Addons::gather(&[SPEED_ADDON, SPEED_ADDON], AddonMode::Additive);
        assert!(close(additive.speed, 0.5), "1 / (1 + 0.5 + 0.5)");
        assert!(close(additive.efficiency, 1.4), "0.6 -> 1/0.6 -> 1 + 0.4");

        let multiplied = Addons::gather(&[SPEED_ADDON, SPEED_ADDON], AddonMode::Multiplicative);
        assert!(close(multiplied.speed, 0.25));
        assert!(close(multiplied.efficiency, 1.44));
    }

    #[test]
    fn a_capacitor_adds_its_capacity_and_insert_to_the_machines_own() {
        let addons = Addons::gather(&[CAPACITOR_ADDON], ADDON_MODE);
        assert_eq!(addons.capacity(PULVERIZER_CAPACITY), 2_025_000);
        assert_eq!(addons.insert(PULVERIZER_MAX_INSERT), 2_256);
        assert_eq!(
            Addons::default().capacity(PULVERIZER_CAPACITY),
            PULVERIZER_CAPACITY
        );
    }

    #[test]
    fn every_machine_names_the_addon_slots_the_jar_gives_it() {
        assert_eq!(addon_slots("oritech:pulverizer_block"), &[[1, 0, 0]]);
        assert_eq!(addon_slots("oritech:powered_furnace_block"), &[[0, -1, 0]]);
        assert_eq!(addon_slots("oritech:cooler_block"), &[[0, 0, -2]]);
        assert_eq!(
            addon_slots("oritech:lava_generator_block"),
            &[[1, 0, 0], [1, 1, 0]]
        );
        assert!(
            addon_slots("oritech:basic_generator_block").is_empty(),
            "`BasicGeneratorEntity.getAddonSlots` is empty"
        );
        assert!(addon_slots("minecraft:stone").is_empty());
    }

    #[test]
    fn the_readout_names_the_connected_addons_in_the_jars_order() {
        assert_eq!(addon_names(&[]), "none");
        assert_eq!(addon_names(&[SPEED_ADDON]), "speed");
        assert_eq!(
            addon_names(&[CAPACITOR_ADDON, SPEED_ADDON]),
            "speed+capacitor"
        );
        assert_eq!(addon_names(&[SPEED_ADDON, "minecraft:stone"]), "speed");
    }

    #[test]
    fn the_redstone_addon_is_a_neutral_addon_the_scan_finds() {
        // `BlockContent.MACHINE_REDSTONE_ADDON` is built with
        // `AddonSettings.getDefaultSettings()`: it is one of the addon blocks the
        // machine's scan must find, and it changes no multiplier.
        let control = addon_settings(REDSTONE_ADDON).expect("the control unit addon");
        assert_eq!(
            control,
            AddonSettings {
                speed: 1.0,
                efficiency: 1.0,
                capacity_bonus: 0,
                insert_bonus: 0,
                chambers: 0,
                burst_ticks: 0,
            }
        );
        assert_eq!(addon_names(&[REDSTONE_ADDON]), "redstone");
        assert_eq!(
            Addons::gather(&[REDSTONE_ADDON], ADDON_MODE),
            Addons::default(),
            "a control unit is not a speed/efficiency/capacity addon"
        );
        assert!(
            ADDON_BLOCKS.contains(&REDSTONE_ADDON),
            "the machine's own scan reads `ADDON_BLOCKS`, so the seventh block must be in it"
        );
    }

    #[test]
    fn a_machine_is_disabled_only_by_a_connected_powered_redstone_addon() {
        // `RedstoneAddonBlock.neighborChanged` pushes `hasNeighborSignal` to the
        // controller only while the addon is connected and in input mode.
        assert!(redstone_disables(true, true), "connected and powered");
        assert!(!redstone_disables(true, false), "connected, no signal");
        assert!(
            !redstone_disables(false, true),
            "a signal with no addon cannot reach a machine"
        );
        assert!(!redstone_disables(false, false));
    }

    #[test]
    fn a_pulverizer_speed_addon_finishes_a_bone_in_67_ticks_for_3886_fe() {
        let addons = Addons::gather(&[SPEED_ADDON], ADDON_MODE);
        let bonus = Burst::default().bonus();
        let speed = speed_multiplier(&addons, 1.0, bonus);
        assert!(close(speed, 2.0 / 3.0));
        let cost = energy_usage(
            MACHINE_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&addons, bonus),
        );
        assert_eq!(cost, 58, "32 x 1.2 / 0.6667 = 57.6, rounded up");
        let ticks = processing_ticks(100, speed);
        assert_eq!(ticks, 67, "100 x 0.6667");

        let mut machine = Pulverizer {
            energy: 10_000,
            ..Pulverizer::new()
        };
        let step_work = work("oritech:pulverizer/bone", ticks);
        for tick in 1..ticks {
            assert_eq!(
                machine.tick_with(step_work, cost),
                Step::Working,
                "tick {tick}"
            );
        }
        assert_eq!(machine.tick_with(step_work, cost), Step::Finished);
        assert_eq!(machine.progress, 0);
        assert_eq!(10_000 - machine.energy, 3_886);
    }

    #[test]
    fn an_efficiency_addon_makes_the_same_craft_cost_2700_fe() {
        let addons = Addons::gather(&[EFFICIENCY_ADDON], ADDON_MODE);
        let speed = speed_multiplier(&addons, 1.0, 1.0);
        let cost = energy_usage(
            MACHINE_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&addons, 1.0),
        );
        assert_eq!(cost, 27, "32 x 0.8333 = 26.67, rounded up");
        assert_eq!(processing_ticks(100, speed), 100);
        assert_eq!(cost * 100, 2_700);
    }

    #[test]
    fn a_processing_addon_costs_4800_and_asks_for_a_second_chamber() {
        let addons = Addons::gather(&[PROCESSING_ADDON], ADDON_MODE);
        assert_eq!(addons.chambers, 1);
        let speed = speed_multiplier(&addons, 1.0, 1.0);
        let cost = energy_usage(
            MACHINE_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&addons, 1.0),
        );
        assert_eq!(cost, 48, "32 x 1.5");
        assert_eq!(processing_ticks(100, speed), 100);
        assert_eq!(cost * 100, 4_800);
    }

    #[test]
    fn a_charged_burst_addon_runs_eight_times_as_fast_for_the_same_fe_a_tick() {
        let addons = Addons::gather(&[BURST_ADDON], ADDON_MODE);
        assert_eq!(addons.burst_ticks, 240);
        let mut burst = Burst::default();
        for _ in 0..240 {
            burst.recharge(addons.burst_ticks);
        }
        assert_eq!(burst.remaining, 240);
        let bonus = burst.bonus();
        assert!(close(bonus, 1.0 / 8.0));
        let speed = speed_multiplier(&addons, 1.0, bonus);
        assert_eq!(processing_ticks(100, speed), 13, "100 x 0.125");
        let cost = energy_usage(
            MACHINE_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&addons, bonus),
        );
        assert_eq!(
            cost, MACHINE_ENERGY_PER_TICK,
            "the burst bonus cancels in the usage"
        );
    }

    #[test]
    fn a_burst_counter_charges_one_a_tick_drains_two_a_work_tick_and_throttles() {
        let mut burst = Burst::default();
        burst.recharge(240);
        assert_eq!(burst.remaining, 1);
        for _ in 0..240 {
            burst.recharge(240);
        }
        assert_eq!(burst.remaining, 240, "capped at the addon's ticks");
        burst.spend(240);
        burst.spend(240);
        assert_eq!(burst.remaining, 236);

        let throttled = Burst { remaining: -240 };
        assert!(close(throttled.bonus(), 1.2));
        let mut floored = Burst { remaining: -240 };
        floored.spend(240);
        assert_eq!(floored.remaining, -240, "floored at -max");

        assert_eq!(Burst { remaining: 500 }.clamped(240).remaining, 240);
        assert_eq!(Burst { remaining: -500 }.clamped(240).remaining, -240);
        assert_eq!(Burst { remaining: 900 }.clamped(0).remaining, 0);
    }

    #[test]
    fn a_furnace_speed_addon_smelts_in_67_ticks_for_3886_fe() {
        let addons = Addons::gather(&[SPEED_ADDON], ADDON_MODE);
        let speed = speed_multiplier(&addons, FURNACE_SPEED as f32, 1.0);
        assert!(close(speed, (2.0 / 3.0) * 0.5));
        let cost = energy_usage(
            FURNACE_ENERGY_PER_TICK,
            2.0,
            speed,
            efficiency_multiplier(&addons, 1.0),
        );
        assert_eq!(cost, 58, "32 x 1.2 x (1 / 0.3333) / 2");
        let ticks = processing_ticks(200, speed);
        assert_eq!(ticks, 67);

        let mut machine = Furnace {
            energy: 10_000,
            ..Furnace::new()
        };
        let step_work = work("minecraft:iron_ingot_from_smelting_iron_ore", ticks);
        for _ in 1..ticks {
            assert_eq!(machine.tick_with(step_work, cost), Step::Working);
        }
        assert_eq!(machine.tick_with(step_work, cost), Step::Finished);
        assert_eq!(10_000 - machine.energy, 3_886);
    }

    #[test]
    fn a_chiller_speed_addon_takes_134_ticks_for_7772_fe() {
        let addons = Addons::gather(&[SPEED_ADDON], ADDON_MODE);
        let speed = speed_multiplier(&addons, 1.0, 1.0);
        let cost = energy_usage(
            COOLER_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&addons, 1.0),
        );
        assert_eq!(cost, 58);
        let ticks = processing_ticks(200, speed);
        assert_eq!(ticks, 134, "200 x 0.6667");
        assert_eq!(i32::try_from(ticks).unwrap() * cost, 7_772);
    }

    #[test]
    fn a_lava_generator_speed_addon_burns_66_ticks_at_115_fe() {
        let addons = Addons::gather(&[SPEED_ADDON], ADDON_MODE);
        let speed = speed_multiplier(&addons, 1.0, 1.0);
        let efficiency = efficiency_multiplier(&addons, 1.0);
        let ticks = generator_burn_ticks(120, speed, efficiency);
        assert_eq!(ticks, 66, "(int)(120 x 0.6667 / 1.2)");
        let output = generator_output(LAVA_ENERGY_PER_TICK, speed, efficiency);
        assert_eq!(output, 115, "64 x 1.2 / 0.6667 = 115.2, truncated");
        assert_eq!(i32::try_from(ticks).unwrap() * output, 7_590);

        let mut machine = LavaGenerator::new();
        assert!(machine.load_recipe_for(ticks, "oritech:lavagen/lava", output));
        let mut made = 0;
        for _ in 0..ticks {
            made += machine.tick_with(output);
        }
        assert_eq!(made, 7_590);
        assert_eq!(machine.energy, 7_590);
    }

    #[test]
    fn no_addon_keeps_every_machines_own_numbers() {
        let addons = Addons::default();
        assert_eq!(
            energy_usage(
                MACHINE_ENERGY_PER_TICK,
                1.0,
                speed_multiplier(&addons, 1.0, 1.0),
                efficiency_multiplier(&addons, 1.0),
            ),
            32
        );
        assert_eq!(
            energy_usage(
                FURNACE_ENERGY_PER_TICK,
                2.0,
                speed_multiplier(&addons, FURNACE_SPEED as f32, 1.0),
                efficiency_multiplier(&addons, 1.0),
            ),
            32
        );
        assert_eq!(
            processing_ticks(100, speed_multiplier(&addons, 1.0, 1.0)),
            100
        );
        assert_eq!(
            processing_ticks(200, speed_multiplier(&addons, FURNACE_SPEED as f32, 1.0)),
            100
        );
        assert_eq!(generator_output(LAVA_ENERGY_PER_TICK, 1.0, 1.0), 64);
        assert_eq!(generator_burn_ticks(120, 1.0, 1.0), 120);
    }

    /// The jar's `assembler/motor.json`, as the data pack ships it.
    const MOTOR_RECIPE: &str = r#"{
      "type": "oritech:assembler",
      "ingredients": [
        {"tag": "c:ingots/nickel"},
        {"tag": "c:ingots/steel"},
        {"item": "oritech:magnetic_coil"},
        {"item": "oritech:magnetic_coil"}
      ],
      "results": [{"count": 2, "id": "oritech:motor"}],
      "time": 48
    }"#;

    #[test]
    fn the_assembler_spends_the_jars_128_fe_a_tick_and_runs_a_recipes_time() {
        assert_eq!(assembler_energy_usage(), ASSEMBLER_ENERGY_PER_TICK);
        assert_eq!(
            energy_usage(ASSEMBLER_ENERGY_PER_TICK, 1.0, 1.0, 1.0),
            ASSEMBLER_ENERGY_PER_TICK
        );
        // No addon: the recipe's own `time`.
        assert_eq!(assembler_ticks(48), 48);
        assert_eq!(assembler_ticks(96), 96);
        // The speed addon's additive figures: upstream's
        // `progress >= time * speed` (`MachineBlockEntity.java:189`) computes
        // the product in f32, and 48 × 0.6666667f rounds to exactly 32.0f, so
        // 32 ticks at ceil(128 × 1.2 × 3/2) = 231 FE a tick. (Slice 26's LX
        // leg measured the old f64-widened 33 on the plain-speed assembler;
        // the f32 product is the jar's arithmetic.) The assembler is the
        // first delivered machine whose base cost is not 32, so the formula
        // is pinned here rather than assumed from the others.
        let addons = Addons::gather(&[SPEED_ADDON], ADDON_MODE);
        assert_eq!(
            energy_usage(
                ASSEMBLER_ENERGY_PER_TICK,
                1.0,
                speed_multiplier(&addons, 1.0, 1.0),
                efficiency_multiplier(&addons, 1.0),
            ),
            231
        );
        assert_eq!(
            processing_ticks(48, speed_multiplier(&addons, 1.0, 1.0)),
            32
        );
    }

    /// The engine's `Ingredient.test` for one ingredient against four slots.
    fn fits(accepts: [usize; 4]) -> Vec<bool> {
        (0..4).map(|slot| accepts.contains(&slot)).collect()
    }

    #[test]
    fn the_assembler_matches_its_ingredients_in_any_slot_order() {
        // The motor's four items, one per slot, in the recipe's own order.
        let counts = [1, 1, 1, 1];
        let ordered = vec![
            fits([0, 0, 0, 0]),
            fits([1, 1, 1, 1]),
            fits([2, 3, 2, 3]),
            fits([2, 3, 2, 3]),
        ];
        assert_eq!(craft_plan(&counts, &ordered), Some(vec![0, 1, 2, 3]));

        // The same grid with the ingredients in the opposite order: a machine
        // that only read slot *i* for ingredient *i* would refuse it.
        let reversed = vec![
            fits([2, 3, 2, 3]),
            fits([0, 0, 0, 0]),
            fits([1, 1, 1, 1]),
            fits([2, 3, 2, 3]),
        ];
        assert_eq!(craft_plan(&counts, &reversed), Some(vec![2, 0, 1, 3]));

        // One coil short: the fourth ingredient has no slot left to take from.
        let short = vec![
            fits([0, 0, 0, 0]),
            fits([1, 1, 1, 1]),
            fits([2, 3, 2, 3]),
            fits([2, 3, 2, 3]),
        ];
        assert_eq!(craft_plan(&[1, 1, 1, 0], &short), None);
        // An empty grid starts nothing.
        assert_eq!(craft_plan(&[0, 0, 0, 0], &short), None);
    }

    #[test]
    fn a_slot_with_a_spare_item_pays_one_per_ingredient_and_keeps_the_rest() {
        // The brief's grid: one nickel, two steel in one slot, two coils — five
        // items in four slots. The recipe takes one nickel, one steel and two
        // coils, so the steel slot is drained once and keeps its spare.
        let counts = [1, 2, 2, 0];
        let plan = vec![
            fits([0, 0, 0, 0]),
            fits([1, 1, 1, 1]),
            fits([2, 3, 2, 3]),
            fits([2, 3, 2, 3]),
        ];
        let assignment = craft_plan(&counts, &plan).expect("five items pay for four ingredients");
        assert_eq!(assignment.len(), ASSEMBLER_INPUTS);
        assert_eq!(
            assignment.iter().filter(|slot| **slot == 1).count(),
            1,
            "the two steel pay for one ingredient, not both"
        );
        assert_eq!(
            assignment.iter().filter(|slot| **slot == 2).count(),
            2,
            "the two coils pay for two ingredients"
        );
    }

    #[test]
    fn an_assembler_recipe_takes_one_to_four_ingredients_and_one_result() {
        let recipe = AssemblerRecipe::parse("oritech:assembler/motor", MOTOR_RECIPE)
            .expect("the jar's motor recipe parses");
        assert_eq!(recipe.ingredients.len(), ASSEMBLER_INPUTS);
        assert_eq!(
            recipe.ingredients[0],
            Value::String("#c:ingots/nickel".to_owned()),
            "the tag form the engine resolves"
        );
        assert_eq!(
            recipe.ingredients[2],
            Value::String("oritech:magnetic_coil".to_owned())
        );
        assert_eq!(
            recipe.result,
            RecipeResult {
                item: "oritech:motor".to_owned(),
                count: 2
            }
        );
        assert_eq!(recipe.time, 48);

        let five = MOTOR_RECIPE.replace(
            r#"{"item": "oritech:magnetic_coil"}"#,
            r#"{"item": "oritech:magnetic_coil"}, {"item": "minecraft:iron_ingot"}"#,
        );
        assert_eq!(
            AssemblerRecipe::parse("x", &five),
            Err(AssemblerError::WrongInputCount),
            "a fifth ingredient has no slot"
        );
        let two_results = MOTOR_RECIPE.replace(
            r#""results": [{"count": 2, "id": "oritech:motor"}]"#,
            r#""results": [{"count": 2, "id": "oritech:motor"}, {"count": 1, "id": "minecraft:iron_ingot"}]"#,
        );
        assert_eq!(
            AssemblerRecipe::parse("x", &two_results),
            Err(AssemblerError::WrongResultCount),
            "the machine has one output slot"
        );
        assert_eq!(
            AssemblerRecipe::parse("x", &MOTOR_RECIPE.replace("\"time\": 48", "\"time\": 0")),
            Err(AssemblerError::BadTime)
        );
        assert_eq!(
            AssemblerRecipe::parse("x", r#"{"ingredients": [], "results": [], "time": 48}"#),
            Err(AssemblerError::Unreadable)
        );
    }

    #[test]
    fn an_assembler_craft_costs_exactly_its_time_times_its_rate() {
        let mut machine = Assembler::new();
        assert_eq!(
            machine.tick_with(None, ASSEMBLER_ENERGY_PER_TICK),
            Step::Idle
        );
        assert_eq!(machine.energy, 0);

        machine.energy = assembler_ticks(48) as i32 * ASSEMBLER_ENERGY_PER_TICK;
        assert_eq!(machine.energy, 6_144);
        let mut step = Step::Working;
        for _ in 0..48 {
            step = machine.tick_with(
                work("oritech:assembler/motor", 48),
                ASSEMBLER_ENERGY_PER_TICK,
            );
        }
        assert_eq!(step, Step::Finished);
        assert_eq!(machine.energy, 0, "48 ticks at 128 FE is exactly 6,144");
        assert_eq!(machine.progress, 0);

        // One FE short: the last tick starves and the progress is kept.
        machine.energy = 6_143;
        for _ in 0..47 {
            machine.tick_with(
                work("oritech:assembler/motor", 48),
                ASSEMBLER_ENERGY_PER_TICK,
            );
        }
        assert_eq!(
            machine.tick_with(
                work("oritech:assembler/motor", 48),
                ASSEMBLER_ENERGY_PER_TICK
            ),
            Step::Starved
        );
        assert_eq!(machine.energy, 127);
        assert_eq!(machine.progress, 47);
    }

    #[test]
    fn a_click_fills_the_first_empty_input_slot_then_the_lowest_matching_stack() {
        // `findLowestMatchingSlot`: an empty slot wins over a partial stack of
        // the same item, which is why four feeds of four items fill four slots.
        assert_eq!(
            insert_slot(&[Some(("a", 1)), None, None, None], "a", 64),
            Some(1)
        );
        assert_eq!(
            insert_slot(
                &[
                    Some(("a", 1)),
                    Some(("b", 2)),
                    Some(("c", 1)),
                    Some(("d", 1))
                ],
                "b",
                64
            ),
            Some(1),
            "no empty slot: the matching stack takes it"
        );
        assert_eq!(
            insert_slot(
                &[
                    Some(("a", 1)),
                    Some(("b", 2)),
                    Some(("c", 1)),
                    Some(("d", 1))
                ],
                "e",
                64
            ),
            None,
            "a full grid of other items takes nothing"
        );
        assert_eq!(
            insert_slot(
                &[
                    Some(("a", 1)),
                    Some(("b", 64)),
                    Some(("c", 1)),
                    Some(("d", 1))
                ],
                "b",
                64
            ),
            None,
            "a matching stack at the item's limit takes nothing"
        );
    }

    // -----------------------------------------------------------------------
    // Slice 9: the Centrifuge
    // -----------------------------------------------------------------------

    fn clay_recipe() -> CentrifugeRecipe {
        CentrifugeRecipe {
            id: "oritech:centrifuge_fluid/clay".into(),
            ingredient: Value::String("#minecraft:dirt".into()),
            fluid: Some(FluidInput {
                fluid: "minecraft:water".into(),
                amount: 250,
            }),
            results: vec![RecipeResult {
                item: "minecraft:clay".into(),
                count: 1,
            }],
            time: 100,
        }
    }

    fn carbon_recipe() -> CentrifugeRecipe {
        CentrifugeRecipe {
            id: "oritech:centrifuge/carbon".into(),
            ingredient: Value::String("#c:dusts/coal".into()),
            fluid: None,
            results: vec![RecipeResult {
                item: "oritech:carbon_fibre_strands".into(),
                count: 1,
            }],
            time: 50,
        }
    }

    #[test]
    fn the_centrifuge_numbers_are_the_jars_config() {
        assert_eq!(CENTRIFUGE_CAPACITY, 10_000);
        assert_eq!(CENTRIFUGE_MAX_INSERT, 512, "64 * 8");
        assert_eq!(CENTRIFUGE_ENERGY_PER_TICK, 64);
        assert_eq!(CENTRIFUGE_TANK, 8_000, "eight buckets");
        assert_eq!(CENTRIFUGE_CORE_OFFSET, [0, 1, 0]);
        assert_eq!(CENTRIFUGE_SLOTS, 3, "one input and two outputs");
        assert_eq!(centrifuge_energy_usage(), 64, "no addon: 64 x 1 x 1");
        assert_eq!(centrifuge_ticks(50), 50);
        assert_eq!(centrifuge_ticks(100), 100);
    }

    #[test]
    fn a_centrifuge_tick_spends_64_fe_and_finishes_at_the_recipes_time() {
        // carbon: 50 ticks at 64 FE = exactly 3,200 FE, the figure phase CB primes.
        let mut centrifuge = Centrifuge {
            energy: 3_200,
            ..Centrifuge::default()
        };
        let work = work("oritech:centrifuge/carbon", 50);
        let mut steps = Vec::new();
        for _ in 0..50 {
            steps.push(centrifuge.tick_with(work, centrifuge_energy_usage()));
        }
        assert!(steps[..49].iter().all(|step| *step == Step::Working));
        assert_eq!(*steps.last().unwrap(), Step::Finished);
        assert_eq!(centrifuge.energy, 0, "50 x 64 = 3,200 FE");
        assert_eq!(centrifuge.progress, 0);
        assert_eq!(centrifuge.recipe, "oritech:centrifuge/carbon");
    }

    #[test]
    fn a_starved_centrifuge_keeps_its_progress_and_a_missing_recipe_resets_it() {
        let mut centrifuge = Centrifuge {
            energy: 63,
            progress: 4,
            recipe: "oritech:centrifuge/carbon".into(),
        };
        assert_eq!(
            centrifuge.tick_with(
                work("oritech:centrifuge/carbon", 50),
                centrifuge_energy_usage()
            ),
            Step::Starved
        );
        assert_eq!(centrifuge.progress, 4, "a starved machine keeps its timer");
        assert_eq!(centrifuge.energy, 63, "and spends nothing");
        assert_eq!(
            centrifuge.tick_with(None, centrifuge_energy_usage()),
            Step::Idle
        );
        assert_eq!(centrifuge.progress, 0);
        assert_eq!(centrifuge.recipe, "");
    }

    #[test]
    fn the_centrifuge_parses_the_jars_carbon_recipe() {
        let json = r#"{"type":"oritech:centrifuge","ingredients":[{"tag":"c:dusts/coal"}],
            "results":[{"count":1,"id":"oritech:carbon_fibre_strands"}],"time":50}"#;
        let recipe = CentrifugeRecipe::parse("oritech:centrifuge/carbon", json)
            .expect("the jar's carbon file parses");
        assert_eq!(recipe, carbon_recipe());
    }

    #[test]
    fn the_centrifuge_parses_the_jars_clay_fluid_recipe() {
        let json = r#"{"type":"oritech:centrifuge_fluid",
            "fluidInput":{"amount":250,"fluid":"minecraft:water"},
            "ingredients":[{"tag":"minecraft:dirt"}],
            "results":[{"count":1,"id":"minecraft:clay"}],"time":100}"#;
        let recipe = CentrifugeRecipe::parse("oritech:centrifuge_fluid/clay", json)
            .expect("the jar's clay file parses");
        assert_eq!(recipe, clay_recipe());
    }

    #[test]
    fn the_centrifuge_parses_the_jars_iron_clump_recipe() {
        // Slice 43: `data/oritech/recipe/centrifuge/clump/iron.json` verbatim.
        // The tag ingredient is the branch's whole point: it resolves only
        // once the clump items are declared and `c:clumps/iron` is carried.
        let json = r#"{"type":"oritech:centrifuge","ingredients":[{"tag":"c:clumps/iron"}],
            "results":[{"count":1,"id":"oritech:iron_gem"},
                {"count":3,"id":"oritech:small_nickel_dust"}],"time":100}"#;
        let recipe = CentrifugeRecipe::parse("oritech:centrifuge/clump/iron", json)
            .expect("the jar's iron clump file parses");
        assert_eq!(recipe.ingredient, Value::String("#c:clumps/iron".into()));
        assert_eq!(recipe.fluid, None, "a plain centrifuge file has no fluid");
        assert_eq!(
            recipe.results,
            vec![
                RecipeResult {
                    item: "oritech:iron_gem".into(),
                    count: 1,
                },
                RecipeResult {
                    item: "oritech:small_nickel_dust".into(),
                    count: 3,
                },
            ]
        );
        assert_eq!(recipe.time, 100);
    }

    #[test]
    fn a_clump_centrifuge_run_spends_exactly_6400_fe() {
        // Slice 43: the iron clump file is 100 ticks at the jar's 64 FE a tick,
        // the figure phase GA primes.
        let mut centrifuge = Centrifuge {
            energy: 6_400,
            ..Centrifuge::default()
        };
        let mut steps = Vec::new();
        for _ in 0..100 {
            steps.push(centrifuge.tick_with(
                work("oritech:centrifuge/clump/iron", 100),
                centrifuge_energy_usage(),
            ));
        }
        assert!(steps[..99].iter().all(|step| *step == Step::Working));
        assert_eq!(*steps.last().unwrap(), Step::Finished);
        assert_eq!(centrifuge.energy, 0, "100 x 64 = 6,400 FE");
    }

    #[test]
    fn the_platinum_clump_file_is_150_ticks_for_exactly_9600_fe() {
        // Slice 43: `centrifuge/clump/platinum.json` is the slow one (150 ticks,
        // the only clump file that is not 100) and makes the gem + fluxite.
        let json = r#"{"type":"oritech:centrifuge","ingredients":[{"tag":"c:clumps/platinum"}],
            "results":[{"count":1,"id":"oritech:platinum_gem"},
                {"count":1,"id":"oritech:fluxite"}],"time":150}"#;
        let recipe = CentrifugeRecipe::parse("oritech:centrifuge/clump/platinum", json)
            .expect("the jar's platinum clump file parses");
        assert_eq!(recipe.time, 150);
        let mut centrifuge = Centrifuge {
            energy: 150 * CENTRIFUGE_ENERGY_PER_TICK,
            ..Centrifuge::default()
        };
        for _ in 0..150 {
            centrifuge.tick_with(
                work("oritech:centrifuge/clump/platinum", recipe.time),
                centrifuge_energy_usage(),
            );
        }
        assert_eq!(centrifuge.energy, 0, "150 x 64 = 9,600 FE");
        assert_eq!(centrifuge.progress, 0);
    }

    #[test]
    fn the_centrifuge_parses_the_jars_iron_fluid_clump_recipe() {
        // Slice 45: `data/oritech/recipe/centrifuge/fluid/clump/iron.json`
        // verbatim - water with no amount (the bucket default), the clump tag,
        // two gems in the one result slot, 150 ticks.
        let json = r#"{"type":"oritech:centrifuge_fluid","fluidInput":{"fluid":"minecraft:water"},
            "ingredients":[{"tag":"c:clumps/iron"}],
            "results":[{"count":2,"id":"oritech:iron_gem"}],"time":150}"#;
        let recipe = CentrifugeRecipe::parse("oritech:centrifuge_fluid/clump/iron", json)
            .expect("the jar's iron fluid clump file parses");
        assert_eq!(recipe.ingredient, Value::String("#c:clumps/iron".into()));
        assert_eq!(
            recipe.fluid,
            Some(FluidInput {
                fluid: "minecraft:water".into(),
                amount: 1_000,
            }),
            "the file names no amount: FluidIngredient.CODEC's bucket default"
        );
        assert_eq!(
            recipe.results,
            vec![RecipeResult {
                item: "oritech:iron_gem".into(),
                count: 2,
            }]
        );
        assert_eq!(recipe.time, 150);
        assert!(centrifuge_can_run(
            &recipe,
            Some(("minecraft:water", 1_000)),
            true
        ));
        assert!(
            !centrifuge_can_run(&recipe, Some(("minecraft:water", 999)), true),
            "the tank must hold the whole 1,000 mB"
        );
        assert!(
            !centrifuge_can_run(&recipe, Some(("minecraft:water", 1_000)), false),
            "without the Fluid Addon the fluid table is not consulted"
        );
    }

    #[test]
    fn a_fluid_clump_run_is_150_ticks_for_exactly_9600_fe_and_platinum_225_for_14400() {
        // Slice 45: every fluid clump file spends 64 FE a tick; the four metals
        // are 150 ticks (9,600 FE) and platinum 225 (14,400 FE).
        for (id, ticks) in [
            ("oritech:centrifuge_fluid/clump/iron", 150u32),
            ("oritech:centrifuge_fluid/clump/platinum", 225),
        ] {
            let mut centrifuge = Centrifuge {
                energy: i32::try_from(ticks * 64).expect("the cost fits an i32"),
                ..Centrifuge::default()
            };
            let mut steps = Vec::new();
            for _ in 0..ticks {
                steps.push(centrifuge.tick_with(work(id, ticks), centrifuge_energy_usage()));
            }
            assert!(
                steps[..ticks as usize - 1]
                    .iter()
                    .all(|step| *step == Step::Working)
            );
            assert_eq!(*steps.last().expect("at least one tick"), Step::Finished);
            assert_eq!(centrifuge.energy, 0, "{id}: {ticks} x 64 FE");
        }
    }

    #[test]
    fn a_fluid_centrifuge_recipe_runs_only_with_the_addon_and_the_tanks_fluid() {
        let recipe = clay_recipe();
        assert!(centrifuge_can_run(
            &recipe,
            Some(("minecraft:water", 250)),
            true
        ));
        assert!(
            !centrifuge_can_run(&recipe, Some(("minecraft:water", 249)), true),
            "the tank must hold the recipe's whole 250 mB (the wrong-ratio differential)"
        );
        assert!(
            !centrifuge_can_run(&recipe, Some(("minecraft:lava", 1_000)), true),
            "a tank of another fluid does not match"
        );
        assert!(!centrifuge_can_run(&recipe, None, true));
        assert!(
            !centrifuge_can_run(&recipe, Some(("minecraft:water", 8_000)), false),
            "without the Fluid Addon the machine runs no fluid recipe"
        );
    }

    #[test]
    fn a_tag_fluid_centrifuge_recipe_resolves_through_the_tag_service() {
        // 0.2.20 fold-in: the centrifuge's fluid rules take the same tag
        // service as the chiller's and lava generator's picks, so a `#tag`
        // centrifuge fluid input can match (the carried clay file is id-form,
        // so this pins the rule, not a shipped file).
        let mut recipe = clay_recipe();
        recipe.fluid = Some(FluidInput {
            fluid: "#minecraft:water".to_owned(),
            amount: 250,
        });
        let in_water_tag =
            |fluid: &str, tag: &str| fluid == "minecraft:water" && tag == "minecraft:water";
        assert!(centrifuge_can_run_where(
            &recipe,
            Some(("minecraft:water", 250)),
            true,
            in_water_tag
        ));
        assert!(
            !centrifuge_can_run_where(&recipe, Some(("minecraft:lava", 1_000)), true, in_water_tag),
            "a fluid outside the tag does not run the tag recipe"
        );
        assert!(
            centrifuge_install_where(
                &recipe,
                1,
                [None, None],
                Some(("minecraft:water", 250)),
                true,
                in_water_tag,
                |_| 64
            )
            .is_some(),
            "the whole completion is planned through the tag service"
        );
        assert!(
            centrifuge_install_where(
                &recipe,
                1,
                [None, None],
                Some(("minecraft:lava", 1_000)),
                true,
                in_water_tag,
                |_| 64
            )
            .is_none(),
            "and refused whole when the tank's fluid is outside the tag"
        );
    }

    #[test]
    fn an_item_centrifuge_recipe_needs_neither_a_tank_nor_the_fluid_addon() {
        let recipe = carbon_recipe();
        assert!(centrifuge_can_run(&recipe, None, false));
        assert!(centrifuge_can_run(
            &recipe,
            Some(("minecraft:lava", 1)),
            false
        ));
    }

    #[test]
    fn a_centrifuge_recipe_with_a_fluid_output_is_refused() {
        // The jar's `fluid/biofuel.json`: water + a bio fuel -> 100 mB of
        // `oritech:still_biofuel`. This package declares no such fluid, so the
        // file is refused rather than loaded into a machine that would consume
        // its input and produce nothing.
        let json = r#"{"type":"oritech:centrifuge_fluid",
            "fluidInput":{"amount":250,"fluid":"minecraft:water"},
            "fluidOutputs":[{"amount":100,"fluid":"oritech:still_biofuel"}],
            "ingredients":[{"tag":"c:fuels/bio"}],"results":[],"time":20}"#;
        assert_eq!(
            CentrifugeRecipe::parse("oritech:centrifuge_fluid/biofuel", json),
            Err(CentrifugeError::FluidOutput)
        );
    }

    #[test]
    fn the_centrifuge_output_rule_is_the_pulverizers_two_slots() {
        let results = vec![RecipeResult {
            item: "oritech:carbon_fibre_strands".into(),
            count: 1,
        }];
        let stack = |_: &str| 64;
        assert!(centrifuge_output_fits(&results, [None, None], stack));
        assert!(centrifuge_output_fits(
            &results,
            [Some(("oritech:carbon_fibre_strands", 63)), None],
            stack
        ));
        assert!(
            !centrifuge_output_fits(
                &results,
                [Some(("oritech:carbon_fibre_strands", 64)), None],
                stack
            ),
            "a full stack cannot take one more"
        );
        assert!(
            !centrifuge_output_fits(&results, [Some(("minecraft:stone", 1)), None], stack),
            "a different item in the output slot blocks the result"
        );
        let two = vec![
            RecipeResult {
                item: "oritech:copper_gem".into(),
                count: 1,
            },
            RecipeResult {
                item: "oritech:small_gold_dust".into(),
                count: 3,
            },
        ];
        assert!(
            centrifuge_output_fits(&two, [None, None], stack),
            "each result takes its own slot"
        );
        assert!(
            !centrifuge_output_fits(&two, [None, Some(("oritech:small_gold_dust", 62))], stack),
            "62 + 3 passes one 64 stack"
        );
    }

    #[test]
    fn a_centrifuge_with_a_full_output_slot_takes_neither_its_item_nor_its_fluid() {
        let carbon = carbon_recipe();
        let stack = |_: &str| 64;
        // With room the whole completion is planned, and the plan says what it
        // takes: the last input empties the slot, and no item recipe touches the
        // tank.
        let install = centrifuge_install(&carbon, 1, [None, None], None, false, stack)
            .expect("an empty output slot and one input complete");
        assert_eq!(install.input_left, None, "the last input leaves the slot");
        assert_eq!(install.tank, TankAfter::Untouched);

        // A full output slot of the result itself: the craft cannot be installed,
        // so the plan is `None` and nothing may be taken (the review's case).
        assert_eq!(
            centrifuge_install(
                &carbon,
                1,
                [Some(("oritech:carbon_fibre_strands", 64)), None],
                None,
                false,
                stack
            ),
            None,
            "a full output slot cannot take the result, so nothing is taken"
        );
        // A different item in the output slot blocks it just the same.
        assert_eq!(
            centrifuge_install(
                &carbon,
                1,
                [Some(("minecraft:stone", 1)), None],
                None,
                false,
                stack
            ),
            None
        );
        // No input, no completion: the plan cannot invent one.
        assert_eq!(
            centrifuge_install(&carbon, 0, [None, None], None, false, stack),
            None
        );

        // The machine therefore does not advance: a blocked output is `None`
        // work, which is the shared `advance` step's reset.
        let mut machine = Centrifuge {
            energy: 3_200,
            progress: 40,
            recipe: carbon.id.clone(),
        };
        assert_eq!(
            machine.tick_with(None, centrifuge_energy_usage()),
            Step::Idle
        );
        assert_eq!(machine.energy, 3_200, "the buffer spent nothing");
        assert_eq!(machine.progress, 0, "the progress did not advance");
        assert_eq!(machine.recipe, "", "and the blocked recipe is dropped");
    }

    #[test]
    fn a_fluid_centrifuge_recipe_keeps_its_full_tank_when_the_result_has_no_room() {
        let clay = clay_recipe();
        let stack = |_: &str| 64;
        // A *full* tank: the craft needs 250 of the 8,000 mB the chiller's own
        // tank holds, so the tank is never the reason a completion fails.
        let full = Some(("minecraft:water", CENTRIFUGE_TANK));
        assert_eq!(
            centrifuge_install(
                &clay,
                1,
                [Some(("minecraft:clay", 64)), None],
                full,
                true,
                stack
            ),
            None,
            "no room for the clay: the dirt and the tank stay as they were"
        );
        // The Fluid Addon is still the gate.
        assert_eq!(
            centrifuge_install(&clay, 1, [None, None], full, false, stack),
            None,
            "without the addon the fluid table does not run at all"
        );
        // A tank short of the recipe's measure is a coverable state, not a craft.
        assert_eq!(
            centrifuge_install(
                &clay,
                1,
                [None, None],
                Some(("minecraft:water", 249)),
                true,
                stack
            ),
            None
        );
        // With room, the same craft takes exactly the recipe's millibuckets.
        let install = centrifuge_install(&clay, 1, [None, None], full, true, stack)
            .expect("a full tank and an empty output slot complete");
        assert_eq!(
            install.tank,
            TankAfter::Left(Some(CENTRIFUGE_TANK - 250)),
            "8,000 - 250 = 7,750 mB left"
        );
        assert_eq!(install.input_left, None, "the one dirt leaves the slot");
        // A stack of two keeps one.
        let install = centrifuge_install(&clay, 2, [None, None], full, true, stack)
            .expect("two dirt complete once");
        assert_eq!(install.input_left, Some(1));
    }

    // -----------------------------------------------------------------------
    // Slice 10: the Foundry (`oritech:foundry_block`)
    // -----------------------------------------------------------------------

    /// The jar's `data/oritech/recipe/foundry/alloy/steel.json`, verbatim.
    const STEEL_ALLOY: &str = r#"{
      "type": "oritech:foundry",
      "ingredients": [
        {"tag": "c:ingots/iron"},
        {"tag": "c:dusts/coal"}
      ],
      "results": [{"count": 1, "id": "oritech:steel_ingot"}],
      "time": 26
    }"#;

    #[test]
    fn the_foundry_holds_the_jars_numbers() {
        // `OritechConfig.processingMachines.foundryData` is
        // `BasicMachineConfig(b, "foundryData", 50_000, 128 * 8, 0, 128)`.
        assert_eq!(FOUNDRY_CAPACITY, 50_000);
        assert_eq!(FOUNDRY_MAX_INSERT, 1_024);
        assert_eq!(FOUNDRY_ENERGY_PER_TICK, 128);
        // `FoundryBlockEntity.getSlotAssignments` → `(0, 2, 2, 1)` and
        // `getInventorySize` 3.
        assert_eq!(FOUNDRY_INPUTS, 2);
        assert_eq!(FOUNDRY_OUTPUTS, 1);
        assert_eq!(FOUNDRY_SLOTS, 3);
        // `getCorePositions`: three cores, the assembler's own shape.
        assert_eq!(FOUNDRY_CORE_OFFSETS, [[0, 0, 1], [0, 1, 0], [0, 1, 1]]);
    }

    #[test]
    fn the_foundry_spends_the_jars_128_fe_a_tick_and_runs_a_recipes_time() {
        assert_eq!(foundry_energy_usage(), FOUNDRY_ENERGY_PER_TICK);
        assert_eq!(
            energy_usage(FOUNDRY_ENERGY_PER_TICK, 1.0, 1.0, 1.0),
            FOUNDRY_ENERGY_PER_TICK
        );
        // With no addon the recipe's own `time` is the tick count.
        assert_eq!(foundry_ticks(26), 26);
        assert_eq!(foundry_ticks(80), 80);
    }

    #[test]
    fn a_foundry_recipe_is_two_ingredients_and_one_result() {
        let recipe = FoundryRecipe::parse("oritech:foundry/alloy/steel", STEEL_ALLOY)
            .expect("the jar's steel alloy parses");
        assert_eq!(
            recipe.ingredients,
            vec![
                Value::String("#c:ingots/iron".to_owned()),
                Value::String("#c:dusts/coal".to_owned()),
            ],
            "`ingredient_json` turns the jar's objects into the engine's bare form"
        );
        assert_eq!(
            recipe.result,
            RecipeResult {
                item: "oritech:steel_ingot".to_owned(),
                count: 1,
            }
        );
        assert_eq!(recipe.time, 26);
    }

    #[test]
    fn a_foundry_recipe_refuses_what_the_foundry_cannot_run() {
        // Three ingredients have no third slot.
        let three = STEEL_ALLOY.replace(
            r#"{"tag": "c:dusts/coal"}"#,
            r#"{"tag": "c:dusts/coal"}, {"item": "minecraft:redstone"}"#,
        );
        assert_eq!(
            FoundryRecipe::parse("x", &three),
            Err(FoundryError::WrongInputCount)
        );
        let none = STEEL_ALLOY.replace(
            r#""ingredients": [
        {"tag": "c:ingots/iron"},
        {"tag": "c:dusts/coal"}
      ],"#,
            r#""ingredients": [],"#,
        );
        assert_eq!(
            FoundryRecipe::parse("x", &none),
            Err(FoundryError::WrongInputCount),
            "no ingredient is no alloy"
        );
        // One output slot only.
        let two = STEEL_ALLOY.replace(
            r#""results": [{"count": 1, "id": "oritech:steel_ingot"}]"#,
            r#""results": [{"count": 1, "id": "oritech:steel_ingot"}, {"count": 1, "id": "minecraft:iron_ingot"}]"#,
        );
        assert_eq!(
            FoundryRecipe::parse("x", &two),
            Err(FoundryError::WrongResultCount)
        );
        assert_eq!(
            FoundryRecipe::parse("x", &STEEL_ALLOY.replace("\"time\": 26", "\"time\": 0")),
            Err(FoundryError::BadTime)
        );
        assert_eq!(
            FoundryRecipe::parse("x", r#"{"ingredients": [], "results": [], "time": 26}"#),
            Err(FoundryError::Unreadable)
        );
        // The foundry declares no tank: a file that needs one would consume its
        // items and produce nothing, so it is refused rather than loaded.
        let fluid_in = STEEL_ALLOY.replace(
            r#""ingredients": ["#,
            r#""fluidInput": {"amount": 250, "fluid": "minecraft:water"}, "ingredients": ["#,
        );
        assert_eq!(
            FoundryRecipe::parse("x", &fluid_in),
            Err(FoundryError::Fluid)
        );
        let fluid_out = STEEL_ALLOY.replace(
            r#""results": ["#,
            r#""fluidOutputs": [{"amount": 100, "fluid": "minecraft:lava"}], "results": ["#,
        );
        assert_eq!(
            FoundryRecipe::parse("x", &fluid_out),
            Err(FoundryError::Fluid)
        );
    }

    #[test]
    fn the_foundry_pays_for_its_two_ingredients_in_any_slot_order() {
        // `OritechRecipe.complexMatch`: the ingredients are not slot-bound. Slot
        // 0 holds the coal dust, slot 1 the iron — the reverse of the file.
        let counts = [1, 1];
        let reversed = vec![vec![false, true], vec![true, false]];
        assert_eq!(craft_plan(&counts, &reversed), Some(vec![1, 0]));
        let ordered = vec![vec![true, false], vec![false, true]];
        assert_eq!(craft_plan(&counts, &ordered), Some(vec![0, 1]));
    }

    #[test]
    fn one_of_a_pair_is_not_enough_and_none_is_no_recipe() {
        // The differential the in-game leg carries: only the iron, no coal dust.
        let one = [1, 0];
        let fits_iron_only = vec![vec![true, false], vec![false, false]];
        assert_eq!(craft_plan(&one, &fits_iron_only), None);
        // An empty machine never gets as far as the table.
        assert_eq!(
            craft_plan(&[0, 0], &[vec![false, false], vec![false, false]]),
            None
        );
        // Two of the same item in one slot is a pair only when the counts pay.
        assert_eq!(
            craft_plan(&[1, 0], &[vec![true, false], vec![true, false]]),
            None,
            "one diamond cannot pay for two diamond ingredients"
        );
    }

    #[test]
    fn two_of_the_same_item_in_one_slot_pay_for_a_two_ingredient_recipe() {
        // Upstream's `mithrilscrap` names `c:raw_materials/mithril` twice; one
        // slot holding two of them pays both, as `complexMatch` does.
        let counts = [2, 0];
        let same = vec![vec![true, false], vec![true, false]];
        assert_eq!(craft_plan(&counts, &same), Some(vec![0, 0]));
    }

    #[test]
    fn a_foundry_craft_costs_exactly_its_time_times_its_rate() {
        let mut machine = Foundry::new();
        assert_eq!(machine.tick_with(None, FOUNDRY_ENERGY_PER_TICK), Step::Idle);
        assert_eq!(machine.energy, 0);

        // Steel: 26 ticks at 128 FE is exactly 3,328.
        machine.energy = foundry_ticks(26) as i32 * FOUNDRY_ENERGY_PER_TICK;
        assert_eq!(machine.energy, 3_328);
        let mut step = Step::Working;
        for _ in 0..26 {
            step = machine.tick_with(
                work("oritech:foundry/alloy/steel", 26),
                FOUNDRY_ENERGY_PER_TICK,
            );
        }
        assert_eq!(step, Step::Finished);
        assert_eq!(machine.energy, 0, "26 ticks at 128 FE is exactly 3,328");
        assert_eq!(machine.progress, 0);

        // One FE short: the last tick starves and the progress is kept.
        machine.energy = 3_327;
        for _ in 0..25 {
            machine.tick_with(
                work("oritech:foundry/alloy/steel", 26),
                FOUNDRY_ENERGY_PER_TICK,
            );
        }
        assert_eq!(
            machine.tick_with(
                work("oritech:foundry/alloy/steel", 26),
                FOUNDRY_ENERGY_PER_TICK
            ),
            Step::Starved
        );
        assert_eq!(machine.energy, 127);
        assert_eq!(machine.progress, 25);
    }

    #[test]
    fn the_foundry_names_the_two_addon_slots_the_jar_gives_it() {
        // `FoundryBlockEntity.getAddonSlots`: (0, 0, -1) and (0, 0, 2).
        assert_eq!(
            addon_slots("oritech:foundry_block"),
            &[[0, 0, -1], [0, 0, 2]]
        );
    }

    /// The jar's `data/oritech/recipe/foundry/alloy/gem/iron.json`, verbatim.
    const IRON_GEM_ALLOY: &str = r#"{
      "type": "oritech:foundry",
      "ingredients": [
        {"item": "oritech:iron_gem"},
        {"item": "oritech:iron_gem"}
      ],
      "results": [{"count": 3, "id": "minecraft:iron_ingot"}],
      "time": 80
    }"#;

    #[test]
    fn a_gem_alloy_is_two_gems_for_three_ingots_in_eighty_ticks() {
        // Slice 44: the foundry's gem files (`foundry/alloy/gem/*`) are the
        // first carried foundry recipes whose two ingredients are the same
        // item, so this pins the pair: two gems in, three ingots out, 80 ticks
        // at 128 FE = exactly 10,240 FE.
        let recipe = FoundryRecipe::parse("oritech:foundry/alloy/gem/iron", IRON_GEM_ALLOY)
            .expect("the jar's iron gem alloy parses");
        assert_eq!(
            recipe.ingredients,
            vec![
                Value::String("oritech:iron_gem".to_owned()),
                Value::String("oritech:iron_gem".to_owned()),
            ]
        );
        assert_eq!(
            recipe.result,
            RecipeResult {
                item: "minecraft:iron_ingot".to_owned(),
                count: 3,
            }
        );
        assert_eq!(recipe.time, 80);
        assert_eq!(foundry_ticks(recipe.time), 80, "no addon: time is ticks");
        assert_eq!(
            foundry_ticks(recipe.time) as i32 * FOUNDRY_ENERGY_PER_TICK,
            10_240,
            "80 ticks at 128 FE"
        );
        // The pair is one gem per slot: two slots of one gem each pay it.
        let counts = [1, 1];
        let fits = vec![vec![true, true], vec![true, true]];
        assert_eq!(craft_plan(&counts, &fits), Some(vec![0, 1]));
        // One gem is not enough, and two in one slot pay both ingredients.
        assert_eq!(craft_plan(&[1, 0], &fits), None);
        assert_eq!(craft_plan(&[2, 0], &fits), Some(vec![0, 0]));
    }

    /// The carried bare form of the jar's
    /// `data/oritech/recipe/foundry/alloy/gem/platinum.json`.
    const PLATINUM_GEM_ALLOY: &str = r#"{
      "type": "oritech:foundry",
      "ingredients": [
        "oritech:platinum_gem",
        "oritech:platinum_gem"
      ],
      "results": [{"count": 3, "id": "oritech:platinum_ingot"}],
      "time": 80
    }"#;

    #[test]
    fn the_platinum_gem_alloy_is_two_gems_for_three_platinum_ingots() {
        // Slice 46: the fifth gem alloy, the one slice 44 left out because its
        // result `oritech:platinum_ingot` did not exist. 80 ticks at 128 FE =
        // exactly 10,240 FE, the same numbers as its four siblings.
        let recipe = FoundryRecipe::parse("oritech:foundry/alloy/gem/platinum", PLATINUM_GEM_ALLOY)
            .expect("the carried platinum gem alloy parses");
        assert_eq!(
            recipe.ingredients,
            vec![
                Value::String("oritech:platinum_gem".to_owned()),
                Value::String("oritech:platinum_gem".to_owned()),
            ]
        );
        assert_eq!(
            recipe.result,
            RecipeResult {
                item: "oritech:platinum_ingot".to_owned(),
                count: 3,
            }
        );
        assert_eq!(recipe.time, 80);
        assert_eq!(foundry_ticks(recipe.time), 80, "no addon: time is ticks");
        assert_eq!(
            foundry_ticks(recipe.time) as i32 * FOUNDRY_ENERGY_PER_TICK,
            10_240,
            "80 ticks at 128 FE"
        );
        let fits = vec![vec![true, true], vec![true, true]];
        assert_eq!(craft_plan(&[1, 1], &fits), Some(vec![0, 1]));
        assert_eq!(
            craft_plan(&[1, 0], &fits),
            None,
            "one gem cannot pay a pair"
        );
    }

    // -------------------------------------------------------------------
    // Slice 11: the Fragment Forge (`oritech:fragment_forge_block`)
    // -------------------------------------------------------------------

    #[test]
    fn the_grinder_uses_the_jars_fragment_forge_numbers() {
        // OritechConfig.ProcessingMachines.fragmentForgeData: 50,000 / 2,048 / 0 / 256.
        assert_eq!(GRINDER_CAPACITY, 50_000);
        assert_eq!(GRINDER_MAX_INSERT, 2_048);
        assert_eq!(GRINDER_ENERGY_PER_TICK, 256);
        assert_eq!(grinder_energy_usage(), 256, "256 × eff(1) × 1/speed(1)");
        assert_eq!(grinder_ticks(40), 40, "grinder/ore/iron.json's time: 40");
        assert_eq!(GRINDER_SLOTS, 4, "InventorySlotAssignment(0, 1, 1, 3)");
        assert_eq!(GRINDER_INPUTS, 1);
        assert_eq!(GRINDER_OUTPUTS, 3);
        assert_eq!(
            GRINDER_CORE_OFFSETS,
            [
                [0, 1, 0],
                [0, 0, 1],
                [0, 1, 1],
                [1, 0, 1],
                [1, 1, 1],
                [1, 0, 0],
                [1, 1, 0],
            ],
            "FragmentForgeBlockEntity.getCorePositions"
        );
    }

    #[test]
    fn an_iron_ore_grinds_into_two_raw_iron_and_one_raw_nickel_for_10240_fe() {
        // The jar's data/oritech/recipe/grinder/ore/iron.json, in 26.3's bare form.
        let recipe = GrinderRecipe::parse(
            "oritech:grinder/ore/iron",
            r##"{"type":"oritech:grinder","ingredients":["#minecraft:iron_ores"],"results":[{"count":2,"id":"minecraft:raw_iron"},{"count":1,"id":"oritech:raw_nickel"}],"time":40}"##,
        )
        .expect("the iron ore recipe parses");
        assert_eq!(
            recipe.ingredient,
            Value::String("#minecraft:iron_ores".to_owned())
        );
        assert_eq!(recipe.time, 40);
        assert_eq!(recipe.results.len(), 2);
        assert_eq!(
            recipe.results[0],
            RecipeResult {
                item: "minecraft:raw_iron".to_owned(),
                count: 2
            }
        );
        assert_eq!(
            recipe.results[1],
            RecipeResult {
                item: "oritech:raw_nickel".to_owned(),
                count: 1
            }
        );
        let mut machine = Grinder {
            energy: 40 * GRINDER_ENERGY_PER_TICK,
            progress: 0,
            recipe: String::new(),
        };
        for tick in 1..=40 {
            let step = machine.tick_with(
                Some(Work {
                    id: &recipe.id,
                    time: 40,
                }),
                GRINDER_ENERGY_PER_TICK,
            );
            if tick < 40 {
                assert_eq!(step, Step::Working, "tick {tick}");
            } else {
                assert_eq!(step, Step::Finished, "tick 40");
            }
        }
        assert_eq!(machine.energy, 0, "40 × 256 = 10,240 FE, all spent");
        assert_eq!(machine.progress, 0);
        assert_eq!(machine.recipe, "oritech:grinder/ore/iron");
    }

    #[test]
    fn a_grinders_three_output_slots_take_their_own_results_and_block_a_craft() {
        let recipe = GrinderRecipe::parse(
            "oritech:grinder/raw/iron",
            r##"{"type":"oritech:grinder","ingredients":["#c:raw_materials/iron"],"results":[{"count":1,"id":"oritech:iron_clump"},{"count":3,"id":"oritech:small_iron_clump"},{"count":3,"id":"oritech:small_nickel_clump"}],"time":40}"##,
        )
        .expect("a three-result grinder recipe");
        let empty: [Option<(&str, i32)>; 3] = [None, None, None];
        assert!(grinder_output_fits(&recipe.results, empty, |_| 64));
        // A full second slot of the wrong item refuses the whole craft.
        let blocked: [Option<(&str, i32)>; 3] = [None, Some(("minecraft:dirt", 1)), None];
        assert!(!grinder_output_fits(&recipe.results, blocked, |_| 64));
        assert_eq!(
            grinder_install(&recipe, 1, blocked, |_| 64),
            None,
            "an uninstallable craft takes nothing"
        );
        let room: [Option<(&str, i32)>; 3] = [None, None, Some(("oritech:small_nickel_clump", 61))];
        assert!(grinder_output_fits(&recipe.results, room, |_| 64));
        assert_eq!(
            grinder_install(&recipe, 7, room, |_| 64),
            Some(GrinderInstall {
                input_left: Some(6)
            })
        );
    }

    #[test]
    fn a_grinder_recipe_with_a_fluid_or_no_time_is_refused() {
        let fluid = r#"{"type":"oritech:grinder","ingredients":["minecraft:stone"],"results":[{"count":1,"id":"minecraft:sand"}],"time":40,"fluidInput":{"fluid":"minecraft:water","amount":100}}"#;
        assert_eq!(
            GrinderRecipe::parse("bad", fluid).unwrap_err(),
            GrinderError::FluidOutput
        );
        let no_time = r#"{"type":"oritech:grinder","ingredients":["minecraft:stone"],"results":[{"count":1,"id":"minecraft:sand"}]}"#;
        assert_eq!(
            GrinderRecipe::parse("bad", no_time).unwrap_err(),
            GrinderError::BadTime
        );
    }

    #[test]
    fn a_starved_grinder_keeps_its_progress_and_a_recipe_change_resets_it() {
        let mut machine = Grinder {
            energy: 100,
            progress: 25,
            recipe: "a".to_owned(),
        };
        assert_eq!(
            machine.tick_with(Some(Work { id: "a", time: 40 }), 256),
            Step::Starved
        );
        assert_eq!(machine.energy, 100, "a starved machine spends nothing");
        assert_eq!(machine.progress, 25, "a starved machine keeps its progress");
        assert_eq!(
            machine.tick_with(Some(Work { id: "b", time: 40 }), 256),
            Step::Starved
        );
        assert_eq!(machine.progress, 0, "a different recipe restarts the count");
        assert_eq!(machine.recipe, "b");
    }

    #[test]
    fn a_dust_grinder_file_turns_one_ingot_into_one_dust_in_40_ticks_for_10240_fe() {
        // The jar's data/oritech/recipe/grinder/dust/platinum.json, in 26.3's bare form:
        // the `c:ingots/platinum` tag slice 46 declared -> one platinum dust, 40 ticks.
        let recipe = GrinderRecipe::parse(
            "oritech:grinder/dust/platinum",
            r##"{"type":"oritech:grinder","ingredients":["#c:ingots/platinum"],"results":[{"count":1,"id":"oritech:platinum_dust"}],"time":40}"##,
        )
        .expect("the platinum dust recipe parses");
        assert_eq!(
            recipe.ingredient,
            Value::String("#c:ingots/platinum".to_owned())
        );
        assert_eq!(recipe.time, 40, "the jar's time");
        assert_eq!(
            recipe.results,
            [RecipeResult {
                item: "oritech:platinum_dust".to_owned(),
                count: 1
            }]
        );
        assert_eq!(
            grinder_energy_usage() * grinder_ticks(recipe.time) as i32,
            10_240,
            "40 ticks x 256 FE"
        );
        let mut machine = Grinder {
            energy: 10_240,
            progress: 0,
            recipe: String::new(),
        };
        for tick in 1..=40 {
            let step = machine.tick_with(
                Some(Work {
                    id: &recipe.id,
                    time: recipe.time,
                }),
                GRINDER_ENERGY_PER_TICK,
            );
            assert_eq!(
                step,
                if tick < 40 {
                    Step::Working
                } else {
                    Step::Finished
                },
                "tick {tick}"
            );
        }
        assert_eq!(machine.energy, 0, "exactly 10,240 FE, all spent");
    }

    #[test]
    fn a_smalldust_grinder_file_turns_one_nugget_into_one_small_dust_in_40_ticks_for_10240_fe() {
        // The jar's data/oritech/recipe/grinder/smalldust/iron.json, in 26.3's bare
        // form: the `c:nuggets/iron` tag the dust chain declared -> one small iron
        // dust, 40 ticks.
        let recipe = GrinderRecipe::parse(
            "oritech:grinder/smalldust/iron",
            r##"{"type":"oritech:grinder","ingredients":["#c:nuggets/iron"],"results":[{"count":1,"id":"oritech:small_iron_dust"}],"time":40}"##,
        )
        .expect("the small iron dust recipe parses");
        assert_eq!(
            recipe.ingredient,
            Value::String("#c:nuggets/iron".to_owned())
        );
        assert_eq!(recipe.time, 40, "the jar's time");
        assert_eq!(
            recipe.results,
            [RecipeResult {
                item: "oritech:small_iron_dust".to_owned(),
                count: 1
            }]
        );
        assert_eq!(
            grinder_energy_usage() * grinder_ticks(recipe.time) as i32,
            10_240,
            "40 ticks x 256 FE"
        );
        let mut machine = Grinder {
            energy: 10_240,
            progress: 0,
            recipe: String::new(),
        };
        for tick in 1..=40 {
            let step = machine.tick_with(
                Some(Work {
                    id: &recipe.id,
                    time: recipe.time,
                }),
                GRINDER_ENERGY_PER_TICK,
            );
            assert_eq!(
                step,
                if tick < 40 {
                    Step::Working
                } else {
                    Step::Finished
                },
                "tick {tick}"
            );
        }
        assert_eq!(machine.energy, 0, "exactly 10,240 FE, all spent");
    }

    #[test]
    fn a_raw_grinder_file_makes_its_clump_and_two_small_clumps_in_40_ticks_for_10240_fe() {
        // The jar's data/oritech/recipe/grinder/raw/iron.json, in 26.3's bare form:
        // the `c:raw_materials/iron` tag -> one iron clump, three small iron clumps
        // and three small nickel clumps, 40 ticks. The first grinder family that
        // fills all three output slots in one completion.
        let recipe = GrinderRecipe::parse(
            "oritech:grinder/raw/iron",
            r##"{"type":"oritech:grinder","ingredients":["#c:raw_materials/iron"],"results":[{"count":1,"id":"oritech:iron_clump"},{"count":3,"id":"oritech:small_iron_clump"},{"count":3,"id":"oritech:small_nickel_clump"}],"time":40}"##,
        )
        .expect("the raw iron recipe parses");
        assert_eq!(
            recipe.ingredient,
            Value::String("#c:raw_materials/iron".to_owned())
        );
        assert_eq!(recipe.time, 40, "the jar's time");
        assert_eq!(
            recipe.results,
            [
                RecipeResult {
                    item: "oritech:iron_clump".to_owned(),
                    count: 1
                },
                RecipeResult {
                    item: "oritech:small_iron_clump".to_owned(),
                    count: 3
                },
                RecipeResult {
                    item: "oritech:small_nickel_clump".to_owned(),
                    count: 3
                },
            ]
        );
        assert_eq!(
            grinder_energy_usage() * grinder_ticks(recipe.time) as i32,
            10_240,
            "40 ticks x 256 FE"
        );
        let mut machine = Grinder {
            energy: 10_240,
            progress: 0,
            recipe: String::new(),
        };
        for tick in 1..=40 {
            let step = machine.tick_with(
                Some(Work {
                    id: &recipe.id,
                    time: recipe.time,
                }),
                GRINDER_ENERGY_PER_TICK,
            );
            assert_eq!(
                step,
                if tick < 40 {
                    Step::Working
                } else {
                    Step::Finished
                },
                "tick {tick}"
            );
        }
        assert_eq!(machine.energy, 0, "exactly 10,240 FE, all spent");
        // One completion takes the whole input and grants every result into its
        // own slot: three empty slots are enough for the whole recipe.
        assert_eq!(
            grinder_install(&recipe, 1, [None, None, None], |_| 64),
            Some(GrinderInstall { input_left: None })
        );
    }

    #[test]
    fn an_ore_nickel_grinder_file_makes_two_raw_nickel_and_one_raw_platinum_for_10240_fe() {
        // The jar's data/oritech/recipe/grinder/ore/nickel.json, in 26.3's bare
        // form: the `c:ores/nickel` tag (the jar's own tag file names the port's
        // two nickel ore blocks) -> two raw nickel and one raw platinum, 40 ticks.
        let recipe = GrinderRecipe::parse(
            "oritech:grinder/ore/nickel",
            r##"{"type":"oritech:grinder","ingredients":["#c:ores/nickel"],"results":[{"count":2,"id":"oritech:raw_nickel"},{"count":1,"id":"oritech:raw_platinum"}],"time":40}"##,
        )
        .expect("the nickel ore recipe parses");
        assert_eq!(
            recipe.ingredient,
            Value::String("#c:ores/nickel".to_owned())
        );
        assert_eq!(recipe.time, 40, "the jar's time");
        assert_eq!(
            recipe.results,
            [
                RecipeResult {
                    item: "oritech:raw_nickel".to_owned(),
                    count: 2
                },
                RecipeResult {
                    item: "oritech:raw_platinum".to_owned(),
                    count: 1
                },
            ]
        );
        assert_eq!(
            grinder_energy_usage() * grinder_ticks(recipe.time) as i32,
            10_240,
            "40 ticks x 256 FE"
        );
        let mut machine = Grinder {
            energy: 10_240,
            progress: 0,
            recipe: String::new(),
        };
        for tick in 1..=40 {
            let step = machine.tick_with(
                Some(Work {
                    id: &recipe.id,
                    time: recipe.time,
                }),
                GRINDER_ENERGY_PER_TICK,
            );
            assert_eq!(
                step,
                if tick < 40 {
                    Step::Working
                } else {
                    Step::Finished
                },
                "tick {tick}"
            );
        }
        assert_eq!(machine.energy, 0, "exactly 10,240 FE, all spent");
    }

    #[test]
    fn a_dye_grinder_file_makes_its_one_dye_in_120_ticks_for_30720_fe() {
        // The jar's data/oritech/recipe/grinder/dyes/red.json, in 26.3's bare
        // form: the `c:raw_materials/dyes/red` tag (the jar's own file lists
        // poppy, red tulip and rose bush, all 26.3 items) -> one red dye,
        // 120 ticks. The first grinder family whose ingredient is a jar-shipped
        // tag of vanilla items only.
        let recipe = GrinderRecipe::parse(
            "oritech:grinder/dyes/red",
            r##"{"type":"oritech:grinder","ingredients":["#c:raw_materials/dyes/red"],"results":[{"count":1,"id":"minecraft:red_dye"}],"time":120}"##,
        )
        .expect("the red dye recipe parses");
        assert_eq!(
            recipe.ingredient,
            Value::String("#c:raw_materials/dyes/red".to_owned())
        );
        assert_eq!(recipe.time, 120, "the jar's time");
        assert_eq!(
            recipe.results,
            [RecipeResult {
                item: "minecraft:red_dye".to_owned(),
                count: 1
            }]
        );
        assert_eq!(
            grinder_energy_usage() * grinder_ticks(recipe.time) as i32,
            30_720,
            "120 ticks x 256 FE"
        );
        let mut machine = Grinder {
            energy: 30_720,
            progress: 0,
            recipe: String::new(),
        };
        for tick in 1..=120 {
            let step = machine.tick_with(
                Some(Work {
                    id: &recipe.id,
                    time: recipe.time,
                }),
                GRINDER_ENERGY_PER_TICK,
            );
            assert_eq!(
                step,
                if tick < 120 {
                    Step::Working
                } else {
                    Step::Finished
                },
                "tick {tick}"
            );
        }
        assert_eq!(machine.energy, 0, "exactly 30,720 FE, all spent");
    }

    #[test]
    fn a_recycle_grinder_file_makes_its_result_in_120_ticks_for_30720_fe() {
        // The jar's data/oritech/recipe/grinder/recycle/diamond.json, in 26.3's
        // bare form: the `oritech:recyclable/diamond` tag (the jar's own file
        // lists the ten vanilla diamond tools) -> one diamond, 120 ticks.
        let recipe = GrinderRecipe::parse(
            "oritech:grinder/recycle/diamond",
            r##"{"type":"oritech:grinder","ingredients":["#oritech:recyclable/diamond"],"results":[{"count":1,"id":"minecraft:diamond"}],"time":120}"##,
        )
        .expect("the diamond recycle recipe parses");
        assert_eq!(
            recipe.ingredient,
            Value::String("#oritech:recyclable/diamond".to_owned())
        );
        assert_eq!(recipe.time, 120, "the jar's time");
        assert_eq!(
            recipe.results,
            [RecipeResult {
                item: "minecraft:diamond".to_owned(),
                count: 1
            }]
        );
        assert_eq!(
            grinder_energy_usage() * grinder_ticks(recipe.time) as i32,
            30_720,
            "120 ticks x 256 FE"
        );
        let mut machine = Grinder {
            energy: 30_720,
            progress: 0,
            recipe: String::new(),
        };
        for tick in 1..=120 {
            let step = machine.tick_with(
                Some(Work {
                    id: &recipe.id,
                    time: recipe.time,
                }),
                GRINDER_ENERGY_PER_TICK,
            );
            assert_eq!(
                step,
                if tick < 120 {
                    Step::Working
                } else {
                    Step::Finished
                },
                "tick {tick}"
            );
        }
        assert_eq!(machine.energy, 0, "exactly 30,720 FE, all spent");
    }

    #[test]
    fn an_alloy_dust_grinder_file_turns_its_ingot_into_one_dust_in_40_ticks_for_10240_fe() {
        // The jar's three alloy dust files, in 26.3's bare form. Adamant's
        // ingredient is the item (`grinder/adamant.json` writes
        // `{"item": "oritech:adamant_ingot"}`); electrum and steel take their
        // carried `c:ingots` tag. Each result is one dust, 40 ticks.
        for (metal, ingredient, ingredient_json) in [
            (
                "adamant",
                "oritech:adamant_ingot",
                r#""oritech:adamant_ingot""#,
            ),
            (
                "electrum",
                "#c:ingots/electrum",
                r##""#c:ingots/electrum""##,
            ),
            ("steel", "#c:ingots/steel", r##""#c:ingots/steel""##),
        ] {
            let id = format!("oritech:grinder/{metal}");
            let text = format!(
                r#"{{"type":"oritech:grinder","ingredients":[{ingredient_json}],"results":[{{"count":1,"id":"oritech:{metal}_dust"}}],"time":40}}"#
            );
            let recipe =
                GrinderRecipe::parse(&id, &text).unwrap_or_else(|error| panic!("{id}: {error:?}"));
            assert_eq!(
                recipe.ingredient,
                Value::String(ingredient.to_owned()),
                "{id}: its ingot"
            );
            assert_eq!(recipe.time, 40, "{id}: the jar's time");
            assert_eq!(
                recipe.results,
                [RecipeResult {
                    item: format!("oritech:{metal}_dust"),
                    count: 1
                }],
                "{id}: one dust"
            );
            assert_eq!(
                grinder_energy_usage() * grinder_ticks(recipe.time) as i32,
                10_240,
                "{id}: 40 ticks x 256 FE"
            );
        }
        // The steel file through the real tick loop: exactly 10,240 FE primed,
        // finished on the fortieth tick with the buffer at 0.
        let recipe = GrinderRecipe::parse(
            "oritech:grinder/steel",
            r##"{"type":"oritech:grinder","ingredients":["#c:ingots/steel"],"results":[{"count":1,"id":"oritech:steel_dust"}],"time":40}"##,
        )
        .expect("the steel dust recipe parses");
        let mut machine = Grinder {
            energy: 10_240,
            progress: 0,
            recipe: String::new(),
        };
        for tick in 1..=40 {
            let step = machine.tick_with(
                Some(Work {
                    id: &recipe.id,
                    time: recipe.time,
                }),
                GRINDER_ENERGY_PER_TICK,
            );
            assert_eq!(
                step,
                if tick < 40 {
                    Step::Working
                } else {
                    Step::Finished
                },
                "tick {tick}"
            );
        }
        assert_eq!(machine.energy, 0, "exactly 10,240 FE, all spent");
    }

    #[test]
    fn the_atomic_forge_charge_is_rate_times_time_and_must_be_full() {
        assert_eq!(
            ATOMIC_RATE, 1_024,
            "OritechConfig.atomicForgeData.energyPerTick"
        );
        assert_eq!(ATOMIC_DEFAULT_CAPACITY, 1_024);
        assert_eq!(atomic_forge_charge(5), 5_120, "wafer.json: 1024 x 5");
        assert!(
            !atomic_forge_charged(5_119, 5_120),
            "one FE short is not full"
        );
        assert!(atomic_forge_charged(5_120, 5_120));
        assert!(atomic_forge_charged(6_000, 5_120), "overfull still counts");
        assert!(
            !atomic_forge_charged(11, 10),
            "capacity > 10 (getRecipe's idle 1)"
        );
        assert!(atomic_forge_charged(11, 11));
    }

    #[test]
    fn the_wafer_recipe_parses_three_ingredients_and_one_result() {
        let recipe = AtomicForgeRecipe::parse(
            "oritech:atomicforge/wafer",
            r##"{"type":"oritech:atomic_forge","ingredients":["#c:carbon_fibre","#c:silicon","#c:silicon"],"results":[{"count":1,"id":"oritech:silicon_wafer"}],"time":5}"##,
        )
        .expect("the jar's wafer.json in 26.3's bare form");
        assert_eq!(recipe.id, "oritech:atomicforge/wafer");
        assert_eq!(recipe.ingredients.len(), ATOMIC_INPUTS);
        assert_eq!(
            recipe.ingredients[0],
            Value::String("#c:carbon_fibre".to_owned())
        );
        assert_eq!(
            recipe.ingredients[2],
            Value::String("#c:silicon".to_owned())
        );
        assert_eq!(
            recipe.result,
            RecipeResult {
                item: "oritech:silicon_wafer".to_owned(),
                count: 1
            }
        );
        assert_eq!(recipe.time, 5);
    }

    #[test]
    fn a_full_buffer_fires_one_craft_and_spends_every_fe() {
        let charge = atomic_forge_charge(5);
        let mut machine = AtomicForge {
            energy: charge,
            progress: 0,
            recipe: String::new(),
        };
        assert_eq!(machine.tick(charge, true), Step::Finished);
        assert_eq!(machine.energy, 0, "useEnergy() zeroes the whole buffer");
        assert_eq!(
            machine.progress, 0,
            "checkCraftingFinished() is progress > 0"
        );
    }

    #[test]
    fn one_fe_short_never_fires_and_keeps_the_buffer() {
        let charge = atomic_forge_charge(5);
        let mut machine = AtomicForge {
            energy: charge - 1,
            progress: 0,
            recipe: String::new(),
        };
        assert_eq!(machine.tick(charge, true), Step::Starved);
        assert_eq!(machine.energy, charge - 1, "a short charge spends nothing");
        assert_eq!(machine.progress, 0, "a short charge never starts a craft");
    }

    #[test]
    fn no_recipe_or_no_output_room_holds_the_craft() {
        let charge = atomic_forge_charge(5);
        let mut blocked = AtomicForge {
            energy: charge,
            progress: 0,
            recipe: String::new(),
        };
        assert_eq!(
            blocked.tick(charge, false),
            Step::Idle,
            "a full output slot gates"
        );
        assert_eq!(
            blocked.energy, charge,
            "no FE spent while output is blocked"
        );
        let mut idle = AtomicForge {
            energy: charge,
            progress: 0,
            recipe: String::new(),
        };
        assert_eq!(
            idle.tick(0, false),
            Step::Idle,
            "getRecipe() with no result"
        );
        assert_eq!(
            idle.energy, 0,
            "upstream resizes the storage to 1 and zeroes it"
        );
    }

    #[test]
    fn the_atomic_forge_has_eight_cores_and_three_inputs() {
        assert_eq!(ATOMIC_SLOTS, 4);
        assert_eq!(ATOMIC_INPUTS, 3);
        assert_eq!(ATOMIC_OUTPUTS, 1);
        assert_eq!(
            ATOMIC_CORE_OFFSETS.len(),
            8,
            "getCorePositions, not the grinder's seven"
        );
        assert_eq!(ATOMIC_CORE_OFFSETS[0], [1, 0, 1]);
        assert_eq!(ATOMIC_CORE_OFFSETS[7], [-1, 0, -1]);
    }

    #[test]
    fn an_atomic_recipe_with_a_fluid_or_no_time_is_refused() {
        let fluid = r#"{"type":"oritech:atomic_forge","ingredients":["a","b","c"],"results":[{"count":1,"id":"x:y"}],"time":5,"fluidInput":{"fluid":"minecraft:water","amount":100}}"#;
        assert_eq!(
            AtomicForgeRecipe::parse("bad", fluid).unwrap_err(),
            AtomicError::FluidOutput
        );
        let no_time = r#"{"type":"oritech:atomic_forge","ingredients":["a","b","c"],"results":[{"count":1,"id":"x:y"}]}"#;
        assert_eq!(
            AtomicForgeRecipe::parse("bad", no_time).unwrap_err(),
            AtomicError::BadTime
        );
    }

    const LAVA_REFINERY: &str = r#"{"type":"oritech:refinery",
        "fluidInput":{"fluid":"minecraft:lava"},
        "fluidOutputs":[
            {"amount":4000,"fluid":"oritech:still_steam"},
            {"amount":100,"fluid":"oritech:still_sulfuric_acid"},
            {"amount":200,"fluid":"oritech:still_sheol_fire"}],
        "ingredients":[],"results":[],"time":80}"#;

    #[test]
    fn the_jars_lava_refinery_recipe_parses_with_its_three_outputs() {
        let recipe = RefineryRecipe::parse("oritech:refinery/lava", LAVA_REFINERY)
            .expect("the jar's lava file");
        assert_eq!(recipe.time, 80);
        assert_eq!(
            recipe.fluid_in,
            FluidInput {
                fluid: "minecraft:lava".to_owned(),
                amount: 1000,
            },
            "the jar's file names no amount: the bucket default"
        );
        assert_eq!(
            recipe.fluid_outs,
            vec![
                FluidInput {
                    fluid: "oritech:still_steam".to_owned(),
                    amount: 4000,
                },
                FluidInput {
                    fluid: "oritech:still_sulfuric_acid".to_owned(),
                    amount: 100,
                },
                FluidInput {
                    fluid: "oritech:still_sheol_fire".to_owned(),
                    amount: 200,
                },
            ]
        );
        assert!(recipe.ingredients.is_empty());
        assert!(recipe.results.is_empty());
    }

    #[test]
    fn refinery_outputs_scale_by_module_count() {
        let recipe = RefineryRecipe::parse("oritech:refinery/lava", LAVA_REFINERY).unwrap();
        let amounts = |count: usize| {
            refinery_outputs(&recipe.fluid_outs, count)
                .iter()
                .map(|out| (out.fluid.clone(), out.amount))
                .collect::<Vec<_>>()
        };
        let steam = "oritech:still_steam".to_owned();
        let acid = "oritech:still_sulfuric_acid".to_owned();
        let sheol = "oritech:still_sheol_fire".to_owned();
        // No module: twice the first output only (`calculateOutputFluids`).
        assert_eq!(amounts(0), vec![(steam.clone(), 8000)]);
        // One module: the second output doubles, the third is not made.
        assert_eq!(amounts(1), vec![(steam.clone(), 4000), (acid.clone(), 200)]);
        // Two modules: every output as written.
        assert_eq!(amounts(2), vec![(steam, 4000), (acid, 100), (sheol, 200)]);
        // At most one fluid output: always as-is.
        let one = vec![FluidInput {
            fluid: "minecraft:lava".to_owned(),
            amount: 100,
        }];
        assert_eq!(refinery_outputs(&one, 0), one);
        assert_eq!(refinery_item_multiplier(&recipe.fluid_outs, 0), 2);
        assert_eq!(refinery_item_multiplier(&recipe.fluid_outs, 1), 1);
        assert_eq!(refinery_item_multiplier(&one, 0), 1);
    }

    #[test]
    fn refinery_output_tanks_must_fit_each_fluid_whole() {
        let recipe = RefineryRecipe::parse("oritech:refinery/lava", LAVA_REFINERY).unwrap();
        let outputs = refinery_outputs(&recipe.fluid_outs, 2);
        let empty: [Option<(String, i32)>; 4] = [None, None, None, None];
        assert!(refinery_can_output(&outputs, &empty));
        // A different fluid in the second tank refuses the whole craft.
        let blocked = [None, None, Some(("minecraft:water".to_owned(), 1)), None];
        assert!(!refinery_can_output(&outputs, &blocked));
        // One millibucket short in the steam tank refuses it too.
        let short = [
            None,
            Some(("oritech:still_steam".to_owned(), 1)),
            None,
            None,
        ];
        assert!(REFINERY_TANK_CAPACITIES[1] > 4001);
        assert!(!refinery_can_output(
            &outputs,
            &[
                None,
                Some(("oritech:still_steam".to_owned(), 4001)),
                None,
                None,
            ]
        ));
        let _ = short;
        // And the outputs land merged in tanks 1.. when they fit.
        let mut tanks: [Option<(String, i32)>; 4] = [
            Some(("minecraft:lava".to_owned(), 0)),
            Some(("oritech:still_steam".to_owned(), 0)),
            None,
            None,
        ];
        tanks[0] = None;
        tanks[1] = None;
        refinery_add_outputs(&mut tanks, &outputs);
        assert_eq!(tanks[0], None, "the input tank is not an output");
        assert_eq!(tanks[1], Some(("oritech:still_steam".to_owned(), 4000)));
        assert_eq!(
            tanks[2],
            Some(("oritech:still_sulfuric_acid".to_owned(), 100))
        );
        assert_eq!(tanks[3], Some(("oritech:still_sheol_fire".to_owned(), 200)));
    }

    #[test]
    fn the_refinery_spends_64_fe_a_tick_for_exactly_its_time() {
        assert_eq!(REFINERY_CAPACITY, 50_000);
        assert_eq!(REFINERY_MAX_INSERT, 512);
        assert_eq!(refinery_energy_usage(), 64);
        assert_eq!(refinery_ticks(80), 80);
        assert_eq!(REFINERY_SLOTS, 2);
        assert_eq!(REFINERY_TANK_CAPACITIES, [8_000, 8_000, 4_000, 4_000]);
        assert_eq!(REFINERY_CORE_OFFSETS.len(), 9);
        assert_eq!(REFINERY_CORE_OFFSETS[0], [0, 1, 0]);
        assert_eq!(REFINERY_CORE_OFFSETS[8], [2, 1, -1]);
        assert_eq!(REFINERY_MODULE_CORE_OFFSETS.len(), 5);
        let mut machine = Refinery {
            energy: 64 * 80,
            progress: 0,
            recipe: String::new(),
        };
        let mut step = Step::Idle;
        for _ in 0..80 {
            step = machine.tick_with(work("oritech:refinery/lava", 80), 64);
        }
        assert_eq!(step, Step::Finished);
        assert_eq!(machine.energy, 0, "80 ticks at 64 FE spend exactly 5120");
        // One FE short never finishes.
        let mut short = Refinery {
            energy: 64 * 80 - 1,
            progress: 0,
            recipe: String::new(),
        };
        for _ in 0..80 {
            step = short.tick_with(work("oritech:refinery/lava", 80), 64);
        }
        assert_ne!(step, Step::Finished);
    }

    #[test]
    fn a_refinery_recipe_without_fluid_input_or_time_is_refused() {
        let no_fluid = r#"{"type":"oritech:refinery","fluidOutputs":[],"ingredients":[],"results":[],"time":80}"#;
        assert_eq!(
            RefineryRecipe::parse("bad", no_fluid).unwrap_err(),
            RefineryError::BadFluid
        );
        let no_time = r#"{"type":"oritech:refinery","fluidInput":{"fluid":"minecraft:lava"},"ingredients":[],"results":[]}"#;
        assert_eq!(
            RefineryRecipe::parse("bad", no_time).unwrap_err(),
            RefineryError::BadTime
        );
        let four = r#"{"type":"oritech:refinery","fluidInput":{"fluid":"minecraft:lava"},
            "fluidOutputs":[{"fluid":"a:b"},{"fluid":"a:c"},{"fluid":"a:d"},{"fluid":"a:e"}],
            "ingredients":[],"results":[],"time":80}"#;
        assert_eq!(
            RefineryRecipe::parse("bad", four).unwrap_err(),
            RefineryError::TooManyFluidOutputs
        );
    }

    // -- slice 15: the Deep Drill -------------------------------------------

    const NICKEL_NODE_RECIPE: &str = r#"{"type":"oritech:deep_drill",
        "ingredients":[{"item":"oritech:resource_node_nickel"}],
        "results":[{"count":1,"id":"oritech:raw_nickel"}],"time":1}"#;

    #[test]
    fn the_deep_drill_config_is_the_jars() {
        // `OritechConfig.DeepDrillConfig`: 20,000 FE, 20 steps, 1,024 FE a step.
        assert_eq!(DEEP_DRILL_CAPACITY, 20_000);
        assert_eq!(DEEP_DRILL_MAX_INSERT, 0);
        assert_eq!(DEEP_DRILL_ENERGY_PER_STEP, 1024);
        assert_eq!(DEEP_DRILL_STEPS_PER_ORE, 20);
        assert_eq!(deep_drill_energy_per_ore(), 20_480);
        assert_eq!(DEEP_DRILL_SLOTS, 1);
    }

    #[test]
    fn the_deep_drill_has_twenty_six_cores_in_the_jars_ring() {
        assert_eq!(DEEP_DRILL_CORE_OFFSETS.len(), 26);
        assert_eq!(DEEP_DRILL_CORE_OFFSETS[0], [0, 0, 1]);
        assert_eq!(DEEP_DRILL_CORE_OFFSETS[7], [-2, 0, -1]);
        assert_eq!(DEEP_DRILL_CORE_OFFSETS[8], [0, 1, 1]);
        assert_eq!(DEEP_DRILL_CORE_OFFSETS[25], [-2, 2, -1]);
        assert!(!DEEP_DRILL_CORE_OFFSETS.contains(&[0, 0, 0]));
    }

    #[test]
    fn the_eleven_resource_nodes_are_the_jars_tag() {
        assert_eq!(RESOURCE_NODES.len(), 11);
        for node in [
            "oritech:resource_node_copper",
            "oritech:resource_node_iron",
            "oritech:resource_node_nickel",
            "oritech:resource_node_gold",
            "oritech:resource_node_redstone",
            "oritech:resource_node_lapis",
            "oritech:resource_node_emerald",
            "oritech:resource_node_diamond",
            "oritech:resource_node_coal",
            "oritech:resource_node_uranium",
            "oritech:resource_node_platinum",
        ] {
            assert!(is_resource_node(node), "{node} is a resource node");
            assert!(RESOURCE_NODES.contains(&node), "{node} is in the tag list");
        }
        assert!(!is_resource_node("oritech:nickel_ore"));
        assert!(!is_resource_node("minecraft:stone"));
        assert!(!is_resource_node("minecraft:air"));
    }

    #[test]
    fn a_column_targets_its_topmost_node_and_a_stone_stops_it() {
        let node = "oritech:resource_node_nickel";
        // Node at the top: targeted.
        assert_eq!(
            first_node_in_column(&[Some(node), Some("minecraft:air"), None]),
            Some(node)
        );
        // Air above the node: the scan falls through to it.
        assert_eq!(
            first_node_in_column(&[None, Some("minecraft:air"), Some(node)]),
            Some(node)
        );
        // Stone above the node: the column stops, nothing is targeted.
        assert_eq!(
            first_node_in_column(&[Some("minecraft:stone"), Some(node), None]),
            None
        );
        // All air: nothing.
        assert_eq!(first_node_in_column(&[None, None, None]), None);
    }

    #[test]
    fn the_nickel_node_recipe_is_one_raw_nickel() {
        let recipe =
            DeepDrillRecipe::parse("oritech:deepdrill/nickel", NICKEL_NODE_RECIPE).unwrap();
        assert_eq!(recipe.id, "oritech:deepdrill/nickel");
        assert_eq!(
            recipe.result,
            RecipeResult {
                item: "oritech:raw_nickel".to_owned(),
                count: 1,
            }
        );
        assert_eq!(recipe.time, 1);
        assert_eq!(
            recipe.ingredient,
            Value::String("oritech:resource_node_nickel".to_owned())
        );
    }

    #[test]
    fn a_deep_drill_recipe_without_one_ingredient_and_result_is_refused() {
        let two_inputs = r#"{"type":"oritech:deep_drill","ingredients":[{"item":"a:b"},{"item":"a:c"}],
            "results":[{"count":1,"id":"a:d"}],"time":1}"#;
        assert_eq!(
            DeepDrillRecipe::parse("bad", two_inputs).unwrap_err(),
            DeepDrillError::WrongInputCount
        );
        let two_results = r#"{"type":"oritech:deep_drill","ingredients":[{"item":"a:b"}],
            "results":[{"count":1,"id":"a:c"},{"count":1,"id":"a:d"}],"time":1}"#;
        assert_eq!(
            DeepDrillRecipe::parse("bad", two_results).unwrap_err(),
            DeepDrillError::WrongResultCount
        );
        let no_time = r#"{"type":"oritech:deep_drill","ingredients":[{"item":"a:b"}],
            "results":[{"count":1,"id":"a:c"}]}"#;
        assert_eq!(
            DeepDrillRecipe::parse("bad", no_time).unwrap_err(),
            DeepDrillError::BadTime
        );
    }

    #[test]
    fn a_powered_drill_over_a_node_finishes_in_twenty_steps_for_20480_fe() {
        let mut drill = DeepDrill {
            energy: deep_drill_energy_per_ore(),
            progress: 0,
            recipe: String::new(),
        };
        let mut step = Step::Idle;
        for _ in 0..DEEP_DRILL_STEPS_PER_ORE {
            step = drill.tick_with(
                work("oritech:deepdrill/nickel", DEEP_DRILL_STEPS_PER_ORE),
                DEEP_DRILL_ENERGY_PER_STEP,
            );
        }
        assert_eq!(step, Step::Finished);
        assert_eq!(drill.energy, 0);
        assert_eq!(drill.progress, 0);
    }

    #[test]
    fn an_unpowered_or_air_drill_is_inert() {
        // No node below: progress resets, no FE is spent.
        let mut drill = DeepDrill {
            energy: 5000,
            progress: 7,
            recipe: "oritech:deepdrill/nickel".to_owned(),
        };
        assert_eq!(
            drill.tick_with(None, DEEP_DRILL_ENERGY_PER_STEP),
            Step::Idle
        );
        assert_eq!(drill.progress, 0);
        assert_eq!(drill.energy, 5000);
        assert!(drill.recipe.is_empty());
        // A node below but less than one step of FE: progress is kept, nothing spent.
        let mut starved = DeepDrill {
            energy: DEEP_DRILL_ENERGY_PER_STEP - 1,
            progress: 3,
            recipe: "oritech:deepdrill/nickel".to_owned(),
        };
        assert_eq!(
            starved.tick_with(
                work("oritech:deepdrill/nickel", DEEP_DRILL_STEPS_PER_ORE),
                DEEP_DRILL_ENERGY_PER_STEP,
            ),
            Step::Starved
        );
        assert_eq!(starved.progress, 3);
        assert_eq!(starved.energy, DEEP_DRILL_ENERGY_PER_STEP - 1);
    }

    // -- slice 16: the Enderic Laser arm -------------------------------------

    #[test]
    fn the_laser_arm_config_is_the_jars() {
        // `OritechConfig.LaserArmConfig` (`OritechConfig.java:393-411`).
        assert_eq!(LASER_ARM_CAPACITY, 20_000);
        assert_eq!(LASER_ARM_MAX_INSERT, 128 * 8);
        assert_eq!(LASER_ARM_ENERGY_PER_TICK, 128);
        assert_eq!(LASER_ARM_RANGE, 128);
        assert_eq!(LASER_ARM_SLOTS, 3);
        assert_eq!(LASER_ARM_CORE_OFFSET, [1, 0, 0]);
    }

    #[test]
    fn a_fed_arm_fires_128_fe_into_the_drill_past_its_zero_insert_limit() {
        // `transferPowerBehavior` (`LaserArmBlockBehavior.java:82-85`): the
        // Deep Drill's storage takes `insertIgnoringLimit`, so its declared
        // 0 insert (`getMaxRfInput()`) does not stop the laser.
        assert_eq!(
            laser_transfer(
                LASER_ARM_CAPACITY,
                0,
                DEEP_DRILL_CAPACITY,
                DEEP_DRILL_MAX_INSERT,
                LaserFeed::IgnoringLimit,
                LASER_ARM_ENERGY_PER_TICK
            ),
            (LASER_ARM_ENERGY_PER_TICK, LASER_ARM_ENERGY_PER_TICK)
        );
    }

    #[test]
    fn a_limited_target_takes_at_most_its_own_insert_limit() {
        // The generic capability path (`LaserArmBlockBehavior.java:97`):
        // `DynamicEnergyStorage.insert` caps at `maxInsert` per call.
        assert_eq!(
            laser_transfer(
                20_000,
                0,
                25_000,
                256,
                LaserFeed::Limited,
                LASER_ARM_ENERGY_PER_TICK
            ),
            (128, 128),
            "a 256-limit target takes the whole firing"
        );
        assert_eq!(
            laser_transfer(
                20_000,
                0,
                25_000,
                32,
                LaserFeed::Limited,
                LASER_ARM_ENERGY_PER_TICK
            ),
            (32, 128),
            "a 32-limit target takes 32 and the arm still pays for the firing"
        );
        assert_eq!(
            laser_transfer(
                20_000,
                0,
                25_000,
                0,
                LaserFeed::Limited,
                LASER_ARM_ENERGY_PER_TICK
            ),
            (0, 0),
            "a 0-limit limited target takes nothing and costs nothing"
        );
    }

    #[test]
    fn a_nearly_full_target_takes_only_its_room_but_the_firing_costs_in_full() {
        // `fireAtBlocks` deducts `energyRequiredToFire()` whenever the
        // behavior fired (`LaserArmBlockEntity.java:181-183`), even when only
        // the target's last room moved.
        assert_eq!(
            laser_transfer(
                20_000,
                19_950,
                DEEP_DRILL_CAPACITY,
                0,
                LaserFeed::IgnoringLimit,
                LASER_ARM_ENERGY_PER_TICK
            ),
            (50, 128)
        );
    }

    #[test]
    fn a_full_or_degenerate_target_and_an_unfed_arm_move_nothing() {
        // `insertAmount <= 0 || capacity <= 1` refuses (`:79`); the server
        // tick refuses below one firing's worth (`:161`).
        assert_eq!(
            laser_transfer(
                20_000,
                20_000,
                20_000,
                0,
                LaserFeed::IgnoringLimit,
                LASER_ARM_ENERGY_PER_TICK
            ),
            (0, 0),
            "a full drill takes nothing"
        );
        assert_eq!(
            laser_transfer(
                20_000,
                0,
                1,
                0,
                LaserFeed::IgnoringLimit,
                LASER_ARM_ENERGY_PER_TICK
            ),
            (0, 0),
            "a capacity of one is degenerate"
        );
        assert_eq!(
            laser_transfer(
                127,
                0,
                20_000,
                0,
                LaserFeed::IgnoringLimit,
                LASER_ARM_ENERGY_PER_TICK
            ),
            (0, 0),
            "127 FE cannot fire"
        );
        assert_eq!(
            laser_transfer(
                128,
                0,
                20_000,
                0,
                LaserFeed::IgnoringLimit,
                LASER_ARM_ENERGY_PER_TICK
            ),
            (128, 128),
            "128 FE fires exactly once"
        );
    }

    #[test]
    fn repeated_firings_drain_the_arm_by_exactly_what_the_drill_takes() {
        // Ten firings into an empty drill: 1,280 FE moved, 1,280 paid.
        let mut arm = 20_000;
        let mut drill = 0;
        for _ in 0..10 {
            let (moved, cost) = laser_transfer(
                arm,
                drill,
                DEEP_DRILL_CAPACITY,
                0,
                LaserFeed::IgnoringLimit,
                LASER_ARM_ENERGY_PER_TICK,
            );
            arm -= cost;
            drill += moved;
        }
        assert_eq!(arm, 20_000 - 10 * 128);
        assert_eq!(drill, 10 * 128);
    }

    #[test]
    fn the_laser_range_is_the_jars_128_manhattan() {
        assert!(laser_in_range([30, 100, 18], [36, 100, 18]));
        assert!(
            laser_in_range([0, 100, 0], [128, 100, 0]),
            "128 is in range"
        );
        assert!(!laser_in_range([0, 100, 0], [129, 100, 0]), "129 is not");
        assert!(
            !laser_in_range([0, 100, 0], [64, 164, 1]),
            "64+64+1 exceeds 128 manhattan"
        );
        assert!(laser_in_range([0, 100, 0], [0, 100, 0]));
    }

    // Slice 18: the Enderic Laser arm's mining behaviour

    #[test]
    fn the_mining_cost_is_the_jars_base_times_sqrt_of_hardness() {
        // `(int)(1024 * hardness^0.5 * 1)`, `trySetNewTarget` (`:541`).
        assert_eq!(LASER_ARM_BLOCK_BREAK_ENERGY_BASE, 1024);
        assert_eq!(LASER_ARM_HARDNESS_EXPONENT, 0.5);
        assert_eq!(
            laser_block_break_energy(1.5, 1.0),
            1254,
            "stone: (int)(1024 * sqrt(1.5)) = (int)1254.13…"
        );
        assert_eq!(
            laser_block_break_energy(0.5, 1.0),
            724,
            "dirt: (int)(1024 * sqrt(0.5)) = (int)724.07…"
        );
        assert_eq!(laser_block_break_energy(100.0, 1.0), 10_240, "hardness 100");
        assert_eq!(
            laser_block_break_energy(0.0, 1.0),
            0,
            "hardness 0 needs nothing"
        );
        assert_eq!(
            laser_block_break_energy(-1.0, 1.0),
            0,
            "unbreakable needs refused"
        );
    }

    #[test]
    fn stone_takes_ten_firings_and_pays_1280_fe_with_26_progress_carried() {
        // 1254 needed at 128 a firing: nine firings reach 1152 (not enough),
        // the tenth reaches 1280 and breaking subtracts only the 1254.
        let mut progress = 0;
        let mut paid = 0;
        for firing in 1..=9 {
            let step = laser_mining_step(progress, 1.5, 20_000, 128, 1.0);
            assert!(!step.finished, "firing {firing} must not finish stone");
            assert_eq!(step.cost, 128);
            progress = step.progress;
            paid += step.cost;
        }
        assert_eq!(progress, 9 * 128);
        let step = laser_mining_step(progress, 1.5, 20_000, 128, 1.0);
        assert!(step.finished, "the tenth firing finishes stone");
        assert_eq!(step.progress, 26, "1280 - 1254 carries to the next block");
        assert_eq!(paid + step.cost, 1280, "ten firings at 128 FE");
    }

    #[test]
    fn an_arm_with_less_than_one_firing_does_not_mine() {
        // `serverTick` fires only with `energyRequiredToFire()` stored (`:161`).
        let step = laser_mining_step(1152, 1.5, 127, 128, 1.0);
        assert_eq!(step.cost, 0);
        assert!(!step.finished);
        assert_eq!(step.progress, 1152, "no progress without a firing");
    }

    #[test]
    fn only_a_real_breakable_block_is_minable() {
        assert!(laser_minable("minecraft:stone", Some(1.5)));
        assert!(laser_minable("minecraft:dirt", Some(0.5)));
        assert!(laser_minable("minecraft:torch", Some(0.0)));
        assert!(
            !laser_minable("minecraft:bedrock", Some(-1.0)),
            "hardness -1 is unbreakable (`:537`)"
        );
        assert!(
            !laser_minable("minecraft:stone", None),
            "an unknown hardness is not mined"
        );
        assert!(
            !laser_minable("minecraft:air", Some(0.0)),
            "air holds no target (`:537`)"
        );
        assert!(
            !laser_minable("minecraft:cave_air", Some(0.0)),
            "cave air neither"
        );
        assert!(
            !laser_minable("minecraft:target", Some(0.5)),
            "the target block's behaviour is noop upstream (`:64`)"
        );
    }

    // Slice 19: the laser arm's addons and redstone gate

    #[test]
    fn a_speed_addon_makes_one_firing_cost_192_and_stone_need_1504() {
        // `energyRequiredToFire` (`LaserArmBlockEntity.java:506-508`): the speed
        // addon's gathered speed is 2/3 (slice 5), so one firing is
        // `(int)(128 * 1.5) = 192`, and its efficiency 1.2 raises stone's needed
        // progress to `(int)(1024 * sqrt(1.5) * 1.2) = 1504` (`:541`).
        let addons = Addons::gather(&[SPEED_ADDON], AddonMode::Additive);
        let firing = laser_firing_energy(addons.speed);
        assert_eq!(firing, 192);
        assert_eq!(laser_block_break_energy(1.5, addons.efficiency), 1504);
        let mut progress = 0;
        let mut paid = 0;
        for _ in 0..7 {
            let step = laser_mining_step(progress, 1.5, 20_000, firing, addons.efficiency);
            assert!(!step.finished, "seven firings reach 1344 of 1504");
            progress = step.progress;
            paid += step.cost;
        }
        let step = laser_mining_step(progress, 1.5, 20_000, firing, addons.efficiency);
        assert!(step.finished, "the eighth firing finishes stone");
        assert_eq!(step.progress, 32, "1536 - 1504 carries to the next block");
        assert_eq!(paid + step.cost, 1536, "eight firings at 192 FE");
    }

    #[test]
    fn an_efficiency_addon_lowers_the_needed_break_energy_at_the_same_firing_cost() {
        // Efficiency 0.8 gathers to 5/6: stone needs
        // `(int)(1254.13… * 5/6) = 1045` at the unchanged 128 a firing.
        let addons = Addons::gather(&[EFFICIENCY_ADDON], AddonMode::Additive);
        assert_eq!(laser_firing_energy(addons.speed), 128);
        assert_eq!(laser_block_break_energy(1.5, addons.efficiency), 1045);
    }

    #[test]
    fn the_ultimate_addon_makes_one_firing_cost_223() {
        // Synergy Matrix speed 0.25 gathers in float to 0.57142860…, whose
        // reciprocal rounds one ulp below 1.75, so the jar's own float
        // arithmetic gives `(int)(128 * 1.7499999) = 223`, not 224. (The speed
        // addon's reciprocal lands on 1.5 exactly, hence its clean 192.)
        let addons = Addons::gather(&[ULTIMATE_ADDON], AddonMode::Additive);
        assert_eq!(laser_firing_energy(addons.speed), 223);
    }

    #[test]
    fn a_transfer_with_a_speed_addon_moves_and_costs_192() {
        // `transferPowerBehavior` caps one tick at `energyRequiredToFire`
        // (`LaserArmBlockBehavior.java:82`); the tick refuses below it (`:161`).
        let addons = Addons::gather(&[SPEED_ADDON], AddonMode::Additive);
        let firing = laser_firing_energy(addons.speed);
        assert_eq!(
            laser_transfer(
                20_000,
                0,
                DEEP_DRILL_CAPACITY,
                0,
                LaserFeed::IgnoringLimit,
                firing
            ),
            (192, 192)
        );
        assert_eq!(
            laser_transfer(
                191,
                0,
                DEEP_DRILL_CAPACITY,
                0,
                LaserFeed::IgnoringLimit,
                firing
            ),
            (0, 0),
            "191 FE cannot fire at the addon cost"
        );
    }

    #[test]
    fn the_laser_arm_is_disabled_by_a_direct_signal_or_a_powered_redstone_addon() {
        // `LaserArmBlock.neighborChanged` (`:92-102`) and the Control Unit
        // Addon (`RedstoneAddonBlock.java:54-64`) both write the one field
        // `serverTick` gates on (`LaserArmBlockEntity.java:161`).
        assert!(
            laser_redstone_disables(true, false, false),
            "a signal on the arm itself disables it"
        );
        assert!(
            laser_redstone_disables(false, true, true),
            "a powered connected addon disables it"
        );
        assert!(
            !laser_redstone_disables(false, true, false),
            "a connected unpowered addon does not"
        );
        assert!(
            !laser_redstone_disables(false, false, true),
            "a signal where no addon stands does not"
        );
        assert!(!laser_redstone_disables(false, false, false));
    }

    #[test]
    fn the_laser_arms_addon_slot_is_the_jars_minus_one_x() {
        // `getAddonSlots` (`LaserArmBlockEntity.java:701-706`).
        assert_eq!(LASER_ARM_ADDON_OFFSET, [-1, 0, 0]);
        assert_eq!(addon_slots("oritech:laser_arm_block"), &[[-1, 0, 0]]);
    }

    // Slice 20: hunter mode and budding energizing

    #[test]
    fn the_hunter_addon_is_a_neutral_addon_the_scan_finds() {
        // `BlockContent.MACHINE_HUNTER_ADDON` (`BlockContent.java:254`) is
        // built with the neutral default settings; its effect is the arm's
        // `hunterAddons` counter (`:488-489`).
        assert_eq!(
            addon_settings(HUNTER_ADDON),
            Some(AddonSettings {
                speed: 1.0,
                efficiency: 1.0,
                capacity_bonus: 0,
                insert_bonus: 0,
                chambers: 0,
                burst_ticks: 0,
            })
        );
        assert!(ADDON_BLOCKS.contains(&HUNTER_ADDON));
        assert_eq!(addon_names(&[HUNTER_ADDON]), "hunter");
        assert_eq!(
            Addons::gather(&[HUNTER_ADDON], ADDON_MODE),
            Addons::default()
        );
    }

    #[test]
    fn the_hunter_range_is_four_to_the_addons_capped_at_three() {
        // `hunterRange` (`LaserArmBlockEntity.java:323-327`).
        assert_eq!(laser_hunter_range(1), 4.5);
        assert_eq!(laser_hunter_range(2), 16.5);
        assert_eq!(laser_hunter_range(3), 64.5);
        assert_eq!(laser_hunter_range(9), 64.5, "the count caps at three");
    }

    #[test]
    fn one_damaging_firing_deals_the_bases_damage_at_the_addons_speed() {
        // `getDamageTick` (`:510-512`): `2.0 * (1 / speed)` in f32.
        assert_eq!(laser_hunter_damage_tick(1.0), 2.0);
        let addons = Addons::gather(&[SPEED_ADDON, HUNTER_ADDON], AddonMode::Additive);
        assert_eq!(laser_firing_energy(addons.speed), 192);
        assert_eq!(
            laser_hunter_damage_tick(addons.speed),
            3.0,
            "at the speed addon's gathered 2/3, `2 * (1 / (2/3))` is exactly 3.0 in f32"
        );
    }

    #[test]
    fn a_hunter_firing_damages_only_every_tenth_tick() {
        // `LaserArmEntityBehavior.java:34-38`.
        assert!(laser_hunter_damage_due(0));
        assert!(laser_hunter_damage_due(10));
        assert!(laser_hunter_damage_due(1_234_560));
        assert!(!laser_hunter_damage_due(1));
        assert!(!laser_hunter_damage_due(1_234_561));
    }

    #[test]
    fn the_hunter_modes_keep_the_jars_ordinals_and_cycle_in_order() {
        // `HunterTargetMode` (`LaserArmBlockEntity.java:1014-1035`): values
        // 1..3, `next()` is (ordinal + 1) % 3, `fromValue` defaults to
        // HOSTILE_ONLY, and the fresh field is HOSTILE_ONLY (`:135`).
        assert_eq!(HunterMode::default(), HunterMode::HostileOnly);
        assert_eq!(HunterMode::HostileOnly.value(), 1);
        assert_eq!(HunterMode::HostileNeutral.value(), 2);
        assert_eq!(HunterMode::All.value(), 3);
        assert_eq!(HunterMode::from_value(1), HunterMode::HostileOnly);
        assert_eq!(HunterMode::from_value(2), HunterMode::HostileNeutral);
        assert_eq!(HunterMode::from_value(3), HunterMode::All);
        assert_eq!(HunterMode::from_value(0), HunterMode::HostileOnly);
        assert_eq!(HunterMode::from_value(9), HunterMode::HostileOnly);
        assert_eq!(HunterMode::HostileOnly.next(), HunterMode::HostileNeutral);
        assert_eq!(HunterMode::HostileNeutral.next(), HunterMode::All);
        assert_eq!(HunterMode::All.next(), HunterMode::HostileOnly);
        assert_eq!(HunterMode::All.name(), "all");
        assert_eq!(HunterMode::HostileNeutral.name(), "neutral");
        assert_eq!(HunterMode::HostileOnly.name(), "hostile");
    }

    #[test]
    fn each_hunter_mode_accepts_its_own_classes() {
        // `huntedTarget` (`LaserArmBlockEntity.java:348-361`): HOSTILE_ONLY is
        // `Enemy`; HOSTILE_NEUTRAL also takes animals and water animals; ALL
        // takes every living target.
        assert!(hunter_accepts(
            HunterMode::HostileOnly,
            HunterClass::Monster
        ));
        assert!(!hunter_accepts(
            HunterMode::HostileOnly,
            HunterClass::Animal
        ));
        assert!(!hunter_accepts(
            HunterMode::HostileOnly,
            HunterClass::WaterAnimal
        ));
        assert!(!hunter_accepts(HunterMode::HostileOnly, HunterClass::Other));
        assert!(hunter_accepts(
            HunterMode::HostileNeutral,
            HunterClass::Monster
        ));
        assert!(hunter_accepts(
            HunterMode::HostileNeutral,
            HunterClass::Animal
        ));
        assert!(hunter_accepts(
            HunterMode::HostileNeutral,
            HunterClass::WaterAnimal
        ));
        assert!(!hunter_accepts(
            HunterMode::HostileNeutral,
            HunterClass::Other
        ));
        assert!(hunter_accepts(HunterMode::All, HunterClass::Monster));
        assert!(hunter_accepts(HunterMode::All, HunterClass::Animal));
        assert!(hunter_accepts(HunterMode::All, HunterClass::WaterAnimal));
        assert!(hunter_accepts(HunterMode::All, HunterClass::Other));
    }

    #[test]
    fn a_player_is_hunted_in_every_mode_to_charge_its_chestplate() {
        // `huntedTarget` (`LaserArmBlockEntity.java:350`): "Regardless of mode,
        // laser will always target player to charge energy storing chestplate".
        for mode in [
            HunterMode::HostileOnly,
            HunterMode::HostileNeutral,
            HunterMode::All,
        ] {
            assert!(
                hunter_accepts(mode, HunterClass::Player),
                "{mode:?} takes a player"
            );
        }
    }

    #[test]
    fn a_chestplate_takes_a_firing_up_to_its_room_and_limits() {
        // `OritechStartupConfig.exoChestplate`: 5,000,000 FE capacity with
        // 10,000 max input and output.
        assert_eq!(chestplate_charge(0, 128), 128, "one firing fits");
        assert_eq!(
            chestplate_charge(0, 20_000),
            EXO_CHESTPLATE_MAX_INSERT,
            "the input limit"
        );
        assert_eq!(
            chestplate_charge(EXO_CHESTPLATE_CAPACITY - 100, 128),
            100,
            "the room left"
        );
        assert_eq!(
            chestplate_charge(EXO_CHESTPLATE_CAPACITY, 128),
            0,
            "a full plate takes nothing"
        );
        assert_eq!(
            chestplate_discharge(0, 128),
            0,
            "an empty plate gives nothing"
        );
        assert_eq!(chestplate_discharge(5_000, 128), 128);
        assert_eq!(
            chestplate_discharge(50_000, 20_000),
            EXO_CHESTPLATE_MAX_EXTRACT,
            "the output limit"
        );
        assert_eq!(chestplate_discharge(50, 128), 50, "what it holds");
    }

    #[test]
    fn the_chestplate_distributes_every_tenth_tick() {
        // `BackstorageExoArmorItem.inventoryTick`: `tickPeriod = 10`,
        // `world.getGameTime() % tickPeriod != 0` returns.
        assert!(exo_distribute_due(0));
        assert!(!exo_distribute_due(9));
        assert!(exo_distribute_due(10));
        assert!(!exo_distribute_due(19));
        assert!(exo_distribute_due(20));
        assert!(!exo_distribute_due(21));
        assert!(exo_distribute_due(-10));
    }

    #[test]
    fn a_chestplate_hands_out_its_charge_up_to_its_limits_and_the_targets_room() {
        // `distributePower`: under 10 FE it returns; else `EnergyApi.transfer`
        // capped by the pack's output limit and the target's room.
        assert_eq!(exo_distribute(0, 0, EXO_CHESTPLATE_CAPACITY), 0);
        assert_eq!(
            exo_distribute(9, 0, EXO_CHESTPLATE_CAPACITY),
            0,
            "under ten"
        );
        assert_eq!(
            exo_distribute(10, 0, EXO_CHESTPLATE_CAPACITY),
            10,
            "exactly ten"
        );
        assert_eq!(exo_distribute(1_280, 0, EXO_CHESTPLATE_CAPACITY), 1_280);
        assert_eq!(
            exo_distribute(20_000, 0, EXO_CHESTPLATE_CAPACITY),
            EXO_CHESTPLATE_MAX_EXTRACT,
            "the pack's output limit"
        );
        assert_eq!(
            exo_distribute(
                1_280,
                EXO_CHESTPLATE_CAPACITY - 100,
                EXO_CHESTPLATE_CAPACITY
            ),
            100,
            "the target's room"
        );
        assert_eq!(
            exo_distribute(1_280, EXO_CHESTPLATE_CAPACITY, EXO_CHESTPLATE_CAPACITY),
            0,
            "a full target takes nothing"
        );
    }

    #[test]
    fn budding_amethyst_is_the_laser_accelerated_block() {
        // `LaserArmBlockBehavior.java:43-44,127`; the jar's
        // `oritech:laser_accelerated` tag names `#c:budding_blocks`.
        assert!(laser_accelerated("minecraft:budding_amethyst"));
        assert!(!laser_accelerated("minecraft:amethyst_cluster"));
        assert!(!laser_accelerated("minecraft:stone"));
        assert!(!laser_accelerated("minecraft:air"));
    }

    #[test]
    fn energizing_pauses_every_fortieth_tick_to_reset_the_target() {
        // `LaserArmBlockBehavior.java:115-117`.
        assert!(laser_energize_due(1));
        assert!(laser_energize_due(39));
        assert!(!laser_energize_due(0));
        assert!(!laser_energize_due(40));
        assert!(!laser_energize_due(1_234_560));
    }

    #[test]
    fn the_four_special_addons_are_neutral_blocks_with_readout_names() {
        // `BlockContent.java:249,252,253,262` +
        // `AddonSettings.getDefaultSettings()` (`MachineAddonBlock.java:503-505`).
        for block in [QUARRY_ADDON, YIELD_ADDON, SILK_ADDON, CROP_FILTER_ADDON] {
            assert!(ADDON_BLOCKS.contains(&block), "{block} is scanned");
            assert_eq!(
                addon_settings(block),
                Some(AddonSettings {
                    speed: 1.0,
                    efficiency: 1.0,
                    capacity_bonus: 0,
                    insert_bonus: 0,
                    chambers: 0,
                    burst_ticks: 0,
                }),
                "{block} carries the neutral settings"
            );
            assert_eq!(
                Addons::gather(&[block], ADDON_MODE),
                Addons::default(),
                "{block} gathers to the defaults"
            );
        }
        assert_eq!(addon_names(&[QUARRY_ADDON]), "quarry");
        assert_eq!(addon_names(&[YIELD_ADDON]), "yield");
        assert_eq!(addon_names(&[SILK_ADDON]), "silk");
        assert_eq!(addon_names(&[CROP_FILTER_ADDON]), "crop");
        assert_eq!(
            addon_names(&[CROP_FILTER_ADDON, HUNTER_ADDON, QUARRY_ADDON]),
            "hunter+quarry+crop"
        );
    }

    #[test]
    fn quarry_area_size_starts_at_one_and_grows_per_addon() {
        // `gatherAddonStats` resets `areaSize = 1` (`:471`) and each quarry
        // addon increments it (`:486-487`).
        assert_eq!(laser_area_size(0), 1);
        assert_eq!(laser_area_size(1), 2);
        assert_eq!(laser_area_size(3), 4);
        assert_eq!(laser_area_size(-2), 1);
    }

    #[test]
    fn yield_level_is_the_count_capped_at_fortune_three() {
        // `yieldAddons = Math.min(yieldAddons, 3)` (`:479`), and the drop tool
        // enchants `Math.min(yieldAddons, 3)` (`DestroyerBlockEntity.java:256`).
        assert_eq!(laser_yield_level(0), 0);
        assert_eq!(laser_yield_level(1), 1);
        assert_eq!(laser_yield_level(3), 3);
        assert_eq!(laser_yield_level(9), 3);
        assert_eq!(laser_yield_level(-1), 0);
    }

    #[test]
    fn silk_touch_wins_over_fortune_on_the_drop_tool() {
        // `finishBlockBreaking` (`:233-239`): the silk branch is tested first,
        // so a fitted silk addon drops the block itself even with yield
        // addons also fitted (the oracle page's stated priority).
        assert_eq!(
            laser_drop_enchant(true, 3),
            Some(("minecraft:silk_touch", 1))
        );
        assert_eq!(
            laser_drop_enchant(true, 0),
            Some(("minecraft:silk_touch", 1))
        );
        assert_eq!(laser_drop_enchant(false, 2), Some(("minecraft:fortune", 2)));
        assert_eq!(laser_drop_enchant(false, 9), Some(("minecraft:fortune", 3)));
        assert_eq!(laser_drop_enchant(false, 0), None);
    }

    #[test]
    fn hunter_looting_is_the_yield_count_capped_at_three() {
        // `getLaserPlayerEntity` (`LaserArmBlockEntity.java:282-287`): the
        // fake player's sword is enchanted `Math.min(yieldAddons, 3)` looting.
        assert_eq!(laser_hunter_looting(0), 0);
        assert_eq!(laser_hunter_looting(1), 1);
        assert_eq!(laser_hunter_looting(3), 3);
        assert_eq!(laser_hunter_looting(9), 3);
        assert_eq!(laser_hunter_looting(-2), 0);
        // The same `min(count, 3)` the fortune tool reads.
        assert_eq!(laser_hunter_looting(2), laser_yield_level(2));
    }

    #[test]
    fn hunter_loot_raises_only_looting_and_never_lowers_it() {
        // The hook is asked once per enchantment level a table reads: a
        // hunter kill adds its looting level over any real attacker's, and
        // leaves every other enchantment alone.
        assert_eq!(hunter_loot_level(2, "minecraft:looting", 0), 2);
        assert_eq!(hunter_loot_level(2, "minecraft:looting", 5), 5);
        assert_eq!(hunter_loot_level(0, "minecraft:looting", 1), 1);
        assert_eq!(hunter_loot_level(3, "minecraft:fortune", 1), 1);
        assert_eq!(hunter_loot_level(3, "minecraft:luck_of_the_sea", 0), 0);
    }

    #[test]
    fn a_hunter_firing_charges_only_a_creeper() {
        // `LaserArmEntityBehavior.chargeEntityBehavior` is registered for
        // `EntityType.CREEPER` and sets `Creeper.DATA_IS_POWERED` before the
        // damage rule (`:53-63`); `Creeper` saves it as the `powered` byte and
        // loads it back into `extra.charged`.
        assert_eq!(hunter_charge("minecraft:creeper"), Some(("powered", 1)));
        for kind in [
            "minecraft:zombie",
            "minecraft:cow",
            "minecraft:creeper_ignited",
            "creeper",
            "",
        ] {
            assert_eq!(hunter_charge(kind), None, "{kind} is not a creeper");
        }
    }

    #[test]
    fn the_scan_distance_is_the_jars_room_past_the_first_block() {
        // `maxSize = (int) from.distanceTo(nextBlock.getCenter()) - 1` with
        // `from` 1.5 out of the head (`:302-311`), `scanDist = min(areaSize,
        // maxSize)` (`:312`), and no queue at scan 1 (`:313`).
        // Arm (46,100,20) to centre (46,102,14): centre distance sqrt(40) ~
        // 6.32, so the room is (int)(6.32 - 1.5) - 1 = 3.
        assert_eq!(laser_scan_distance(2, [46, 100, 20], [46, 102, 14]), 2);
        assert_eq!(laser_scan_distance(5, [46, 100, 20], [46, 102, 14]), 3);
        // Three blocks north the room is (int)(3 - 1.5) - 1 = 0: no queue.
        assert_eq!(laser_scan_distance(2, [46, 100, 20], [46, 100, 17]), 0);
        assert_eq!(laser_scan_distance(1, [46, 100, 20], [46, 102, 14]), 1);
    }

    #[test]
    fn the_area_cube_is_half_open_and_excludes_its_centre() {
        // `for (x = -scanDist; x < scanDist; x++)` on each axis, centre
        // skipped (`:398-405`): scan 2 is 4^3 - 1 cells, +2 unreachable.
        let cells = laser_area_offsets(2);
        assert_eq!(cells.len(), 63);
        assert!(cells.contains(&[-2, -2, -2]));
        assert!(cells.contains(&[1, 1, 1]));
        assert!(!cells.contains(&[2, 0, 0]));
        assert!(!cells.contains(&[0, 0, 0]));
        assert_eq!(laser_area_offsets(1).len(), 7);
        assert!(laser_area_offsets(0).is_empty());
    }

    #[test]
    fn immature_crops_are_the_age_bearing_ones_below_their_maximum() {
        // `DestroyerBlockEntity.isImmatureCrop` (`:163-168`): a bonemealable
        // crop still valid for bonemeal is immature; nether wart and
        // torchflower carry the same age rule explicitly. Vanilla maxima:
        // wheat/carrot/potato 7, beetroot/nether wart 3, torchflower 1,
        // pitcher plant and cocoa 2, sweet berry bush 3.
        assert!(laser_immature_crop("minecraft:wheat", Some(6), true));
        assert!(!laser_immature_crop("minecraft:wheat", Some(7), true));
        assert!(laser_immature_crop("minecraft:carrots", Some(0), true));
        assert!(laser_immature_crop("minecraft:potatoes", Some(6), true));
        assert!(!laser_immature_crop("minecraft:potatoes", Some(7), true));
        assert!(laser_immature_crop("minecraft:beetroots", Some(2), true));
        assert!(!laser_immature_crop("minecraft:beetroots", Some(3), true));
        assert!(laser_immature_crop("minecraft:nether_wart", Some(2), false));
        assert!(!laser_immature_crop(
            "minecraft:nether_wart",
            Some(3),
            false
        ));
        assert!(laser_immature_crop(
            "minecraft:torchflower_crop",
            Some(0),
            true
        ));
        assert!(!laser_immature_crop(
            "minecraft:torchflower_crop",
            Some(1),
            true
        ));
        assert!(laser_immature_crop(
            "minecraft:pitcher_plant",
            Some(1),
            true
        ));
        assert!(!laser_immature_crop(
            "minecraft:pitcher_plant",
            Some(2),
            true
        ));
        assert!(laser_immature_crop("minecraft:cocoa", Some(1), true));
        assert!(laser_immature_crop(
            "minecraft:sweet_berry_bush",
            Some(2),
            true
        ));
        assert!(!laser_immature_crop(
            "minecraft:sweet_berry_bush",
            Some(3),
            true
        ));
        assert!(!laser_immature_crop("minecraft:stone", Some(0), false));
        assert!(!laser_immature_crop("minecraft:wheat", None, true));
        assert!(laser_crop_skips(true, "minecraft:wheat", Some(0), true));
        assert!(!laser_crop_skips(false, "minecraft:wheat", Some(0), true));
        assert!(!laser_crop_skips(true, "minecraft:wheat", Some(7), true));
    }

    #[test]
    fn the_crop_filter_holds_bonemealable_blocks_outside_the_age_table() {
        // `DestroyerBlockEntity.isImmatureCrop` (`:163-168`) refuses any
        // `BonemealableBlock` whose `isValidBonemealTarget` is true. The pin
        // exposes only `BlockStates::is_bonemealable` (`instanceof
        // BonemealableBlock`, block_states.rs:534), not the position-aware
        // validity, so an age-less bonemealable is held (it may still grow)
        // and a block the age table knows keeps its exact age rule.
        assert!(laser_crop_skips(true, "minecraft:sugar_cane", None, true));
        assert!(laser_crop_skips(true, "minecraft:oak_sapling", None, true));
        assert!(laser_crop_skips(true, "minecraft:grass_block", None, true));
        // The same blocks without the filter are never refused: the filter is
        // what holds them, not the aim.
        assert!(!laser_crop_skips(false, "minecraft:sugar_cane", None, true));
        assert!(!laser_crop_skips(
            false,
            "minecraft:grass_block",
            None,
            true
        ));
        // A non-bonemealable block is not a crop: stone is mined as before.
        assert!(!laser_crop_skips(true, "minecraft:stone", None, false));
        // The age table still wins for the crops it knows, bonemealable or not.
        assert!(laser_crop_skips(true, "minecraft:wheat", Some(0), true));
        assert!(!laser_crop_skips(true, "minecraft:wheat", Some(7), true));
    }

    // Slice 17: the target designator (`LaserTargetDesignator.useOn`)

    #[test]
    fn clicking_the_drill_stores_its_position_on_the_designator() {
        // The generic store (`:78-85`): any non-air block that is not a
        // laser arm with a stored position stores its own position.
        assert_eq!(
            designator_click([36, 100, 18], false, false, None, None),
            DesignatorAction::Store([36, 100, 18])
        );
    }

    #[test]
    fn clicking_the_arm_with_a_stored_position_aims_it_there() {
        // `setTargetFromDesignator` (`:50-56`): the arm takes the stored
        // position; the clicked arm position itself is not stored.
        assert_eq!(
            designator_click([30, 100, 18], false, true, None, Some([36, 100, 18])),
            DesignatorAction::AimAt([36, 100, 18])
        );
    }

    #[test]
    fn clicking_air_stores_nothing_with_or_without_a_stored_position() {
        // Air falls through to `super.useOn` (`:87`): nothing is stored,
        // and a stored position is neither cleared nor applied.
        assert_eq!(
            designator_click([0, 100, 0], true, false, None, None),
            DesignatorAction::Nothing
        );
        assert_eq!(
            designator_click([0, 100, 0], true, false, None, Some([36, 100, 18])),
            DesignatorAction::Nothing
        );
    }

    #[test]
    fn clicking_the_arm_without_a_stored_position_stores_the_arms_position() {
        // Upstream's fallthrough (`:43-85`): a laser-arm click with no
        // stored position is not an apply attempt; the generic store below
        // stores the arm's own clicked position.
        assert_eq!(
            designator_click([30, 100, 18], false, true, None, None),
            DesignatorAction::Store([30, 100, 18])
        );
    }

    #[test]
    fn clicking_another_block_with_a_stored_position_overwrites_it() {
        // The store is unconditional on every other block (`:81`), so a
        // second store replaces the first instead of keeping it.
        assert_eq!(
            designator_click([1, 2, 3], false, false, None, Some([36, 100, 18])),
            DesignatorAction::Store([1, 2, 3])
        );
    }

    #[test]
    fn a_hunter_fitted_arm_cycles_its_mode_before_storing_or_aiming() {
        // `LaserTargetDesignator.java:46-49`: the hunter branch runs first and
        // returns SUCCESS; the stored position is neither applied nor replaced.
        assert_eq!(
            designator_click(
                [30, 100, 18],
                false,
                true,
                Some(HunterMode::HostileOnly),
                Some([36, 100, 18])
            ),
            DesignatorAction::CycleHunter(HunterMode::HostileNeutral)
        );
        assert_eq!(
            designator_click([30, 100, 18], false, true, Some(HunterMode::All), None),
            DesignatorAction::CycleHunter(HunterMode::HostileOnly)
        );
        // Without a hunter addon the old branches are unchanged.
        assert_eq!(
            designator_click([30, 100, 18], false, true, None, Some([36, 100, 18])),
            DesignatorAction::AimAt([36, 100, 18])
        );
        assert_eq!(
            designator_click([30, 100, 18], false, true, None, None),
            DesignatorAction::Store([30, 100, 18])
        );
    }

    #[test]
    fn the_combi_addon_is_a_neutral_block_with_the_combi_readout_name() {
        // `BlockContent.java:268` registers the combi with
        // `AddonSettings.getDefaultSettings()`; its contribution is the data
        // its entity stores, not a multiplier.
        assert!(
            ADDON_BLOCKS.contains(&COMBI_ADDON),
            "{COMBI_ADDON} is scanned"
        );
        assert_eq!(
            addon_settings(COMBI_ADDON),
            Some(AddonSettings {
                speed: 1.0,
                efficiency: 1.0,
                capacity_bonus: 0,
                insert_bonus: 0,
                chambers: 0,
                burst_ticks: 0,
            }),
            "the combi block carries the neutral settings"
        );
        assert_eq!(addon_names(&[COMBI_ADDON]), "combi");
        assert_eq!(
            addon_names(&[COMBI_ADDON, SPEED_ADDON]),
            "speed+combi",
            "the readout keeps ADDON_BLOCKS order"
        );
    }

    #[test]
    fn without_a_combi_the_counters_are_the_plain_fitted_counts() {
        // The slice-21 resolution, unchanged when no combi is fitted.
        assert_eq!(
            laser_counters(1, 2, true, false, None),
            LaserCounters {
                area_size: 2,
                yield_addons: 2,
                crop_filter: true,
                silk_touch: false,
            }
        );
        assert_eq!(
            laser_counters(0, 0, false, false, None),
            LaserCounters {
                area_size: 1,
                yield_addons: 0,
                crop_filter: false,
                silk_touch: false,
            }
        );
    }

    #[test]
    fn a_combi_replaces_all_four_counters_with_its_stored_tally() {
        // `LaserArmBlockEntity.java:497-502` assigns, then the cap at `:479`
        // applies to the assigned yield count through `laser_yield_level`.
        let shrunk = ShrunkAddonData {
            fluid: true,
            quarry_count: 1,
            yield_count: 9,
            crop_filter: true,
            silk: true,
            ..ShrunkAddonData::default()
        };
        let counters = laser_counters(0, 0, false, false, Some(&shrunk));
        assert_eq!(
            counters,
            LaserCounters {
                area_size: 2,
                yield_addons: 9,
                crop_filter: true,
                silk_touch: true,
            }
        );
        // The assignment also clears: a combi spliced from silk alone fitted
        // beside (in this port: instead of) plain counters resets them.
        let silk_only = ShrunkAddonData {
            silk: true,
            ..ShrunkAddonData::default()
        };
        assert_eq!(
            laser_counters(3, 3, true, false, Some(&silk_only)),
            LaserCounters {
                area_size: 1,
                yield_addons: 0,
                crop_filter: false,
                silk_touch: true,
            }
        );
        // Silk still wins over the combi's own yield count on the drop tool.
        assert_eq!(
            laser_drop_enchant(counters.silk_touch, counters.yield_addons),
            Some(("minecraft:silk_touch", 1))
        );
    }

    #[test]
    fn the_combi_area_keeps_the_base_one_the_jars_assignment_loses() {
        // Upstream defect (notes slice 22): `areaSize` resets to 1 (`:471`)
        // and the combi branch assigns `areaSize = combi.getQuarryCount()`
        // (`:498`), so one spliced quarry addon yields areaSize 1 -- no area
        // at all -- where the plain Quarry Addon yields 2. The port maps the
        // spliced count through the same 1 + count rule as the plain addon.
        for (count, area) in [(0, 1), (1, 2), (3, 4)] {
            let shrunk = ShrunkAddonData {
                quarry_count: count,
                ..ShrunkAddonData::default()
            };
            assert_eq!(
                laser_counters(0, 0, false, false, Some(&shrunk)).area_size,
                area,
                "quarry_count {count}"
            );
        }
    }

    #[test]
    fn the_default_shrunk_data_is_the_neutral_zero_value() {
        // A combi placed without the component: every getter answers the
        // zero value (`CombiAddonEntity.java:47-90`), so the counters are
        // the unfitted ones.
        let stored = ShrunkAddonData::default();
        assert_eq!(stored.base, CombiBase::default());
        assert_eq!(
            laser_counters(0, 0, false, false, Some(&stored)),
            LaserCounters {
                area_size: 1,
                yield_addons: 0,
                crop_filter: false,
                silk_touch: false,
            }
        );
    }

    #[test]
    fn a_sole_combi_takes_the_whole_stored_base_as_the_machine_tally() {
        // `MachineAddonController.gatherAddonStats` (:217-221): one combi alone
        // sets the machine's whole `BaseAddonData` from `getBaseData()`. A combi
        // spliced from one Speed Addon carries the additive gather (2/3, 1.2),
        // so a pulverizer under it runs the plain speed addon's own arithmetic:
        // 67 ticks at 58 FE = 3,886 FE for a bone (the brief's 3,216 drops the
        // 1.2 efficiency; see the slice-24 gate log).
        let tally = splicer_tally(&[SPEED_ADDON]);
        let sole = sole_combi_tally(&[COMBI_ADDON], Some(&tally)).expect("the sole combi");
        let addons = Addons::from_combi(sole);
        assert!(
            close(addons.speed, 2.0 / 3.0),
            "the stored speed is the tally"
        );
        assert!(
            close(addons.efficiency, 1.2),
            "the stored efficiency rides along"
        );
        let bonus = Burst::default().bonus();
        let speed = speed_multiplier(&addons, 1.0, bonus);
        let cost = energy_usage(
            MACHINE_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&addons, bonus),
        );
        assert_eq!(cost, 58, "32 x 1.2 / 0.6667 = 57.6, rounded up");
        assert_eq!(processing_ticks(100, speed), 67, "100 x 0.6667");
        assert_eq!(cost * 67, 3_886);
    }

    #[test]
    fn a_combi_beside_another_addon_is_not_the_sole_tally() {
        // Slice 26: the sole rule is on the scan-stop result (:197-201 + :217),
        // not on every fitted block. A combi scanned AFTER a plain addon
        // leaves the plain gather (`addons.size() == 2`); a combi the scan
        // did not read, or no tally, likewise.
        let tally = splicer_tally(&[SPEED_ADDON]);
        assert!(sole_combi_tally(&[SPEED_ADDON, COMBI_ADDON], Some(&tally)).is_none());
        assert!(sole_combi_tally(&[SPEED_ADDON], Some(&tally)).is_none());
        assert!(sole_combi_tally(&[], Some(&tally)).is_none());
        assert!(sole_combi_tally(&[COMBI_ADDON], None).is_none());
    }

    #[test]
    fn the_scan_stops_at_the_first_combi_in_slot_order() {
        // `getAllAddons` (:134-136 queue order, :197-201 stop): the result is
        // the scanned prefix through the first combi, other slots unscanned.
        assert_eq!(
            scan_stop(&[COMBI_ADDON, SPEED_ADDON, ULTIMATE_ADDON]),
            [COMBI_ADDON]
        );
        assert_eq!(
            scan_stop(&[SPEED_ADDON, COMBI_ADDON, ULTIMATE_ADDON]),
            [SPEED_ADDON, COMBI_ADDON]
        );
        assert_eq!(
            scan_stop(&[SPEED_ADDON, EFFICIENCY_ADDON]),
            [SPEED_ADDON, EFFICIENCY_ADDON],
            "no combi: the whole scan stands"
        );
        assert!(scan_stop(&[]).is_empty());
    }

    #[test]
    fn a_control_unit_queued_after_a_combi_is_not_connected() {
        // Slice 29, the LZ3 rig: combi in slot0 stops the scan, so the
        // Control Unit in slot1 is never written a controller and the
        // gate membership excludes it however it is powered.
        assert!(!gate_connected(&[COMBI_ADDON, REDSTONE_ADDON]));
        assert!(!gate_connected(&[SPEED_ADDON, COMBI_ADDON, REDSTONE_ADDON]));
        assert!(!gate_connected(&[
            EXTENDER_ADDON,
            COMBI_ADDON,
            REDSTONE_ADDON
        ]));
    }

    #[test]
    fn an_extender_in_the_assembler_slot_offers_its_upper_neighbour() {
        // Slice 30, the MA1 rig at core quality 2 (three tier-2 cores):
        // extender in slot0 (36,100,19), a plain Speed Addon on its upper
        // neighbour (36,101,19) - a cell no base slot names. The scan
        // gathers exactly LX case B's tally through the extender.
        let bases = [[36, 100, 19], [36, 100, 22], [37, 100, 20]];
        let at = |pos: [i32; 3]| match pos {
            [36, 100, 19] => Some(EXTENDER_ADDON),
            [36, 101, 19] => Some(SPEED_ADDON),
            _ => None,
        };
        let scan = assembler_scan(&bases, &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, SPEED_ADDON]);
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        let bonus = Burst::default().bonus();
        let speed = speed_multiplier(&gathered, 1.0, bonus);
        let cost = energy_usage(
            ASSEMBLER_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&gathered, bonus),
        );
        assert_eq!(processing_ticks(48, speed), 32, "ceil(48 x 2/3)");
        assert_eq!(cost, 231, "ceil(128 x 1.2 / (2/3))");
        assert_eq!(cost * 32, 7_392);
        // MA2, the extender alone: neutral settings, AP's plain figures.
        let alone = |pos: [i32; 3]| match pos {
            [36, 100, 19] => Some(EXTENDER_ADDON),
            _ => None,
        };
        let scan = assembler_scan(&bases, &alone, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON]);
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        assert_eq!(gathered, Addons::default(), "the extender gathers neutral");
        let speed = speed_multiplier(&gathered, 1.0, bonus);
        let cost = energy_usage(
            ASSEMBLER_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&gathered, bonus),
        );
        assert_eq!(processing_ticks(48, speed), 48);
        assert_eq!(cost, 128);
        assert_eq!(cost * 48, 6_144);
    }

    #[test]
    fn a_combi_reached_through_an_extender_stops_the_assembler_scan() {
        // Slice 30: the combi stop composes over the extended queue
        // (`:197-201`): a combi on the extender's east neighbour ends
        // the scan, so the queued Control Unit on its upper neighbour
        // is never scanned and cannot gate (slice 29's membership rule
        // over the extended result).
        let bases = [[36, 100, 19], [36, 100, 22], [37, 100, 20]];
        let at = |pos: [i32; 3]| match pos {
            [36, 100, 19] => Some(EXTENDER_ADDON),
            [37, 100, 19] => Some(COMBI_ADDON),
            [36, 101, 19] => Some(REDSTONE_ADDON),
            _ => None,
        };
        let scan = assembler_scan(&bases, &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, COMBI_ADDON]);
        assert!(!gate_connected(&scan), "queued behind the combi: unscanned");
    }

    #[test]
    fn an_extender_offered_control_unit_gates_the_assembler() {
        // Slice 34, the MA3 rig at core quality 2 (three tier-2 cores):
        // extender in slot0 (36,100,19), a Control Unit on its upper
        // neighbour (36,101,19) — a cell no base slot names. The scan
        // result names it (`writeAddons` over the extended result,
        // MachineAddonController.java:273-288), so it is connected;
        // powered it disables (the disabled tick does no work: the
        // 10,000 FE prime is held at recipe none), unpowered it does
        // not. Released, extender+control gather neutral: plain
        // 48 ticks at 128 FE = 6,144 FE (motor.json time 48,
        // OritechConfig energyPerTick 128).
        let bases = [[36, 100, 19], [36, 100, 22], [37, 100, 20]];
        let at = |pos: [i32; 3]| match pos {
            [36, 100, 19] => Some(EXTENDER_ADDON),
            [36, 101, 19] => Some(REDSTONE_ADDON),
            _ => None,
        };
        let scan = assembler_scan(&bases, &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, REDSTONE_ADDON]);
        let connected = gate_connected(&scan);
        assert!(connected, "offered through the extender: connected");
        assert!(redstone_disables(connected, true), "powered: held");
        assert!(
            !redstone_disables(connected, false),
            "unpowered-released edge: runs"
        );
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        assert_eq!(gathered, Addons::default(), "extender+control neutral");
        let bonus = Burst::default().bonus();
        let speed = speed_multiplier(&gathered, 1.0, bonus);
        let cost = energy_usage(
            ASSEMBLER_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&gathered, bonus),
        );
        assert_eq!(processing_ticks(48, speed), 48);
        assert_eq!(cost, 128);
        assert_eq!(cost * 48, 6_144);
    }

    #[test]
    fn an_extender_in_the_centrifuge_slot_offers_its_upper_neighbour() {
        // Slice 31, the NB1 rig: bases (16,100,9) slot0, (16,100,11)
        // slot1 at quality 2 (the tier-2 core above); extender in
        // slot0, Speed on its upper neighbour (16,101,9). Carbon
        // recipe: 50 ticks at 64 FE/tick plain.
        let bases = [[16, 100, 9], [16, 100, 11]];
        let at = |pos: [i32; 3]| match pos {
            [16, 100, 9] => Some(EXTENDER_ADDON),
            [16, 101, 9] => Some(SPEED_ADDON),
            _ => None,
        };
        let scan = centrifuge_scan(&bases, &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, SPEED_ADDON]);
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        let bonus = Burst::default().bonus();
        let speed = speed_multiplier(&gathered, 1.0, bonus);
        let cost = energy_usage(
            CENTRIFUGE_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&gathered, bonus),
        );
        assert_eq!(processing_ticks(50, speed), 34, "ceil(50 x 2/3)");
        assert_eq!(cost, 116, "ceil(64 x 1.2 / (2/3))");
        assert_eq!(cost * 34, 3_944);
        // Extender alone: neutral, CB's plain figures.
        let alone = |pos: [i32; 3]| match pos {
            [16, 100, 9] => Some(EXTENDER_ADDON),
            _ => None,
        };
        let scan = centrifuge_scan(&bases, &alone, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON]);
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        let speed = speed_multiplier(&gathered, 1.0, bonus);
        let cost = energy_usage(
            CENTRIFUGE_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&gathered, bonus),
        );
        assert_eq!(processing_ticks(50, speed), 50);
        assert_eq!(cost, 64);
        assert_eq!(cost * 50, 3_200);
    }

    #[test]
    fn an_extender_offered_control_unit_gates_the_centrifuge() {
        // Slice 35, the NB7 rig at core quality 2 (the tier-2 core
        // above): extender in slot0 (16,100,9), a Control Unit on its
        // upper neighbour (16,101,9) - a cell no base slot names. The
        // scan result names it (`writeAddons` over the extended result,
        // MachineAddonController.java:273-288), so it is connected;
        // powered it disables (the disabled tick does no work: the
        // 10,000 FE prime is held at recipe none), unpowered it does
        // not. The control unit does not switch the fluid table. Released,
        // extender+control gather neutral: plain 50 ticks at 64 FE =
        // 3,200 FE (carbon recipe time 50, CENTRIFUGE_ENERGY_PER_TICK 64).
        let bases = [[16, 100, 9], [16, 100, 11]];
        let at = |pos: [i32; 3]| match pos {
            [16, 100, 9] => Some(EXTENDER_ADDON),
            [16, 101, 9] => Some(REDSTONE_ADDON),
            _ => None,
        };
        let scan = centrifuge_scan(&bases, &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, REDSTONE_ADDON]);
        let connected = gate_connected(&scan);
        assert!(connected, "offered through the extender: connected");
        assert!(redstone_disables(connected, true), "powered: held");
        assert!(
            !redstone_disables(connected, false),
            "unpowered-released edge: runs"
        );
        assert!(
            !centrifuge_fluid_switch(&scan, None),
            "a control unit is not the fluid switch"
        );
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        assert_eq!(gathered, Addons::default(), "extender+control neutral");
        let bonus = Burst::default().bonus();
        let speed = speed_multiplier(&gathered, 1.0, bonus);
        let cost = energy_usage(
            CENTRIFUGE_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&gathered, bonus),
        );
        assert_eq!(processing_ticks(50, speed), 50);
        assert_eq!(cost, 64);
        assert_eq!(cost * 50, 3_200);
    }

    #[test]
    fn a_fluid_addon_offered_through_an_extender_switches_the_centrifuge() {
        // Slice 31, NB3: `getAdditionalStatFromAddon` runs per result
        // entry, extended ones included, so a Fluid Addon on the
        // extender's neighbour switches the clay table; a combi
        // reached through the extender stops the scan before it.
        let bases = [[16, 100, 9], [16, 100, 11]];
        let fluid = |pos: [i32; 3]| match pos {
            [16, 100, 9] => Some(EXTENDER_ADDON),
            [16, 101, 9] => Some(FLUID_ADDON),
            _ => None,
        };
        let scan = centrifuge_scan(&bases, &fluid, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, FLUID_ADDON]);
        assert!(centrifuge_fluid_switch(&scan, None));
        let queued = |pos: [i32; 3]| match pos {
            [16, 100, 9] => Some(EXTENDER_ADDON),
            [17, 100, 9] => Some(COMBI_ADDON),
            [16, 101, 9] => Some(FLUID_ADDON),
            _ => None,
        };
        let scan = centrifuge_scan(&bases, &queued, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, COMBI_ADDON]);
        assert!(!centrifuge_fluid_switch(&scan, None));
    }

    #[test]
    fn an_extender_in_the_foundry_slot_offers_its_upper_neighbour() {
        // Slice 31, NB5: bases (4,100,13) slot0, (4,100,16) slot1 at
        // quality 2 (three tier-2 cores); steel alloy 26 ticks at
        // 128 FE/tick plain.
        let bases = [[4, 100, 13], [4, 100, 16]];
        let at = |pos: [i32; 3]| match pos {
            [4, 100, 13] => Some(EXTENDER_ADDON),
            [4, 101, 13] => Some(SPEED_ADDON),
            _ => None,
        };
        let scan = foundry_scan(&bases, &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, SPEED_ADDON]);
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        let bonus = Burst::default().bonus();
        let speed = speed_multiplier(&gathered, 1.0, bonus);
        let cost = energy_usage(
            FOUNDRY_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&gathered, bonus),
        );
        assert_eq!(processing_ticks(26, speed), 18, "ceil(26 x 2/3)");
        assert_eq!(cost, 231, "ceil(128 x 1.2 / (2/3))");
        assert_eq!(cost * 18, 4_158);
        let alone = |pos: [i32; 3]| match pos {
            [4, 100, 13] => Some(EXTENDER_ADDON),
            _ => None,
        };
        let scan = foundry_scan(&bases, &alone, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON]);
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        let speed = speed_multiplier(&gathered, 1.0, bonus);
        let cost = energy_usage(
            FOUNDRY_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&gathered, bonus),
        );
        assert_eq!(processing_ticks(26, speed), 26);
        assert_eq!(cost, 128);
        assert_eq!(cost * 26, 3_328);
    }

    #[test]
    fn an_extender_offered_control_unit_gates_the_foundry() {
        // Slice 36, the NB8 rig at core quality 2 (three tier-2 cores):
        // extender in slot0 (4,100,13), a Control Unit on its upper
        // neighbour (4,101,13) - a cell no base slot names. The scan
        // result names it (`writeAddons` over the extended result,
        // MachineAddonController.java:273-288), so it is connected;
        // powered it disables (the disabled tick does no work: the
        // 10,000 FE prime is held at recipe none), unpowered it does
        // not. Released, extender+control gather neutral: plain
        // 26 ticks at 128 FE = 3,328 FE (steel.json time 26,
        // FOUNDRY_ENERGY_PER_TICK 128).
        let bases = [[4, 100, 13], [4, 100, 16]];
        let at = |pos: [i32; 3]| match pos {
            [4, 100, 13] => Some(EXTENDER_ADDON),
            [4, 101, 13] => Some(REDSTONE_ADDON),
            _ => None,
        };
        let scan = foundry_scan(&bases, &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, REDSTONE_ADDON]);
        let connected = gate_connected(&scan);
        assert!(connected, "offered through the extender: connected");
        assert!(redstone_disables(connected, true), "powered: held");
        assert!(
            !redstone_disables(connected, false),
            "unpowered-released edge: runs"
        );
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        assert_eq!(gathered, Addons::default(), "extender+control neutral");
        let bonus = Burst::default().bonus();
        let speed = speed_multiplier(&gathered, 1.0, bonus);
        let cost = energy_usage(
            FOUNDRY_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&gathered, bonus),
        );
        assert_eq!(processing_ticks(26, speed), 26);
        assert_eq!(cost, 128);
        assert_eq!(cost * 26, 3_328);
    }

    #[test]
    fn an_extender_in_the_furnace_slot_offers_its_east_neighbour() {
        // Slice 32, the OC1 rig: base (8,99,0) below the furnace,
        // extender there, Speed on its east floor neighbour (9,99,0)
        // at quality 2. The scan gathers AH's tally through it.
        let at = |pos: [i32; 3]| match pos {
            [8, 99, 0] => Some(EXTENDER_ADDON),
            [9, 99, 0] => Some(SPEED_ADDON),
            _ => None,
        };
        let scan = furnace_scan(&[[8, 99, 0]], &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, SPEED_ADDON]);
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        let speed = speed_multiplier(&gathered, FURNACE_SPEED as f32, 1.0);
        assert!(close(speed, (2.0 / 3.0) * 0.5));
        let cost = energy_usage(
            FURNACE_ENERGY_PER_TICK,
            2.0,
            speed,
            efficiency_multiplier(&gathered, 1.0),
        );
        assert_eq!(cost, 58);
        let ticks = processing_ticks(200, speed);
        assert_eq!(ticks, 67);
        assert_eq!(i32::try_from(ticks).unwrap() * cost, 3_886);
        // Extender alone: neutral, J's plain figures (100 ticks, 32 FE).
        let alone = |pos: [i32; 3]| match pos {
            [8, 99, 0] => Some(EXTENDER_ADDON),
            _ => None,
        };
        let scan = furnace_scan(&[[8, 99, 0]], &alone, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON]);
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        let speed = speed_multiplier(&gathered, FURNACE_SPEED as f32, 1.0);
        let cost = energy_usage(
            FURNACE_ENERGY_PER_TICK,
            2.0,
            speed,
            efficiency_multiplier(&gathered, 1.0),
        );
        assert_eq!(processing_ticks(200, speed), 100);
        assert_eq!(cost * 100, 3_200);
    }

    #[test]
    fn an_extender_offered_control_unit_gates_the_furnace() {
        // Slice 37, the OC2b rig at core quality 2: extender in the
        // below-controller slot (8,99,0), a Control Unit on its east
        // floor neighbour (9,99,0) - a cell no base slot names. The
        // scan result names it (`writeAddons` over the extended result,
        // MachineAddonController.java:273-288), so it is connected;
        // powered it disables (the disabled tick does no work: the
        // 10,000 FE prime is held at progress 0), unpowered it does
        // not. Released, extender+control gather neutral on the
        // furnace's own 0.5 base speed: the 200-tick smelting recipe
        // takes 100 ticks at 32 FE = 3,200 FE (J/OC2 figures).
        let at = |pos: [i32; 3]| match pos {
            [8, 99, 0] => Some(EXTENDER_ADDON),
            [9, 99, 0] => Some(REDSTONE_ADDON),
            _ => None,
        };
        let scan = furnace_scan(&[[8, 99, 0]], &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, REDSTONE_ADDON]);
        let connected = gate_connected(&scan);
        assert!(connected, "offered through the extender: connected");
        assert!(redstone_disables(connected, true), "powered: held");
        assert!(
            !redstone_disables(connected, false),
            "unpowered-released edge: runs"
        );
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        assert_eq!(gathered, Addons::default(), "extender+control neutral");
        let speed = speed_multiplier(&gathered, FURNACE_SPEED as f32, 1.0);
        let cost = energy_usage(
            FURNACE_ENERGY_PER_TICK,
            2.0,
            speed,
            efficiency_multiplier(&gathered, 1.0),
        );
        assert_eq!(processing_ticks(200, speed), 100);
        assert_eq!(cost * 100, 3_200);
    }

    #[test]
    fn an_extender_in_the_chiller_slot_offers_its_upper_neighbour() {
        // Slice 32, the OC3 rig: base (12,100,-2), extender there,
        // Speed on its upper neighbour (12,101,-2) at quality 2. The
        // scan gathers AI's tally through it (ice: 200 ticks base).
        let at = |pos: [i32; 3]| match pos {
            [12, 100, -2] => Some(EXTENDER_ADDON),
            [12, 101, -2] => Some(SPEED_ADDON),
            _ => None,
        };
        let scan = chiller_scan(&[[12, 100, -2]], &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, SPEED_ADDON]);
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        let speed = speed_multiplier(&gathered, 1.0, 1.0);
        let cost = energy_usage(
            COOLER_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&gathered, 1.0),
        );
        assert_eq!(cost, 58);
        let ticks = processing_ticks(200, speed);
        assert_eq!(ticks, 134);
        assert_eq!(i32::try_from(ticks).unwrap() * cost, 7_772);
        // Extender alone: neutral, S's plain figures (200 ticks, 32 FE).
        let alone = |pos: [i32; 3]| match pos {
            [12, 100, -2] => Some(EXTENDER_ADDON),
            _ => None,
        };
        let scan = chiller_scan(&[[12, 100, -2]], &alone, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON]);
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        let speed = speed_multiplier(&gathered, 1.0, 1.0);
        let cost = energy_usage(
            COOLER_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&gathered, 1.0),
        );
        assert_eq!(processing_ticks(200, speed), 200);
        assert_eq!(cost * 200, 6_400);
    }

    #[test]
    fn an_extender_offered_control_unit_gates_the_chiller() {
        // Slice 38, the OC4b rig at core quality 3 (the OC3/OC4 chiller,
        // core 3): extender in the slot above the controller's north
        // side (12,100,-2), a Control Unit on its east neighbour
        // (13,100,-2) - a cell no base slot names. The scan result
        // names it (`writeAddons` over the extended result,
        // MachineAddonController.java:273-288), so it is connected;
        // powered it disables (the disabled tick does no work: the
        // 10,000 FE prime is held at progress 0 and the tank keeps its
        // water), unpowered it does not. Released, extender+control
        // gather neutral: the 200-tick ice recipe takes 200 ticks at
        // 32 FE = 6,400 FE (S/OC4 figures).
        let at = |pos: [i32; 3]| match pos {
            [12, 100, -2] => Some(EXTENDER_ADDON),
            [13, 100, -2] => Some(REDSTONE_ADDON),
            _ => None,
        };
        let scan = chiller_scan(&[[12, 100, -2]], &at, 3.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, REDSTONE_ADDON]);
        let connected = gate_connected(&scan);
        assert!(connected, "offered through the extender: connected");
        assert!(redstone_disables(connected, true), "powered: held");
        assert!(
            !redstone_disables(connected, false),
            "unpowered-released edge: runs"
        );
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        assert_eq!(gathered, Addons::default(), "extender+control neutral");
        let speed = speed_multiplier(&gathered, 1.0, 1.0);
        let cost = energy_usage(
            COOLER_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&gathered, 1.0),
        );
        assert_eq!(processing_ticks(200, speed), 200);
        assert_eq!(cost * 200, 6_400);
    }

    #[test]
    fn an_extender_in_the_lava_slot_offers_its_east_neighbour() {
        // Slice 33, the PD1 rig: bases (21,100,8) slot0, (21,101,8)
        // slot1 at quality 2; extender in slot0, Speed on its east
        // neighbour (22,100,8) - a floor cell no base slot names.
        // The scan gathers AJ's tally through the extender.
        let bases = [[21, 100, 8], [21, 101, 8]];
        let at = |pos: [i32; 3]| match pos {
            [21, 100, 8] => Some(EXTENDER_ADDON),
            [22, 100, 8] => Some(SPEED_ADDON),
            _ => None,
        };
        let scan = lava_scan(&bases, &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, SPEED_ADDON]);
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        let speed = speed_multiplier(&gathered, 1.0, 1.0);
        let efficiency = efficiency_multiplier(&gathered, 1.0);
        let ticks = generator_burn_ticks(120, speed, efficiency);
        assert_eq!(ticks, 66, "(int)(120 x 0.6667 / 1.2)");
        let output = generator_output(LAVA_ENERGY_PER_TICK, speed, efficiency);
        assert_eq!(output, 115, "64 x 1.2 / 0.6667 = 115.2, truncated");
        assert_eq!(i32::try_from(ticks).unwrap() * output, 7_590);
        // Extender alone: neutral, Y's plain figures.
        let alone = |pos: [i32; 3]| match pos {
            [21, 100, 8] => Some(EXTENDER_ADDON),
            _ => None,
        };
        let scan = lava_scan(&bases, &alone, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON]);
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        let speed = speed_multiplier(&gathered, 1.0, 1.0);
        let efficiency = efficiency_multiplier(&gathered, 1.0);
        assert_eq!(generator_burn_ticks(120, speed, efficiency), 120);
        assert_eq!(
            generator_output(LAVA_ENERGY_PER_TICK, speed, efficiency),
            64
        );
        assert_eq!(120 * 64, 7_680);
    }

    #[test]
    fn an_extender_offered_control_unit_gates_the_lava_generator() {
        // Slice 39, the PD2b rig (the lava generator at 20,100,8, core 2):
        // extender in slot0 (21,100,8), a Control Unit on its east
        // neighbour (22,100,8) - a cell no base slot names. The scan
        // result names it (`writeAddons` over the extended result,
        // MachineAddonController.java:273-288), so it is connected;
        // powered it disables (the disabled tick does no work: the tank
        // keeps its lava and no FE is made), unpowered it does not.
        // Released, extender+control gather neutral: the 120-tick lava
        // recipe takes 120 ticks at 64 FE = 7,680 FE (Y/PD2 figures).
        let bases = [[21, 100, 8], [21, 101, 8]];
        let at = |pos: [i32; 3]| match pos {
            [21, 100, 8] => Some(EXTENDER_ADDON),
            [22, 100, 8] => Some(REDSTONE_ADDON),
            _ => None,
        };
        let scan = lava_scan(&bases, &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, REDSTONE_ADDON]);
        let connected = gate_connected(&scan);
        assert!(connected, "offered through the extender: connected");
        assert!(redstone_disables(connected, true), "powered: held");
        assert!(
            !redstone_disables(connected, false),
            "unpowered-released edge: runs"
        );
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        assert_eq!(gathered, Addons::default(), "extender+control neutral");
        let speed = speed_multiplier(&gathered, 1.0, 1.0);
        let efficiency = efficiency_multiplier(&gathered, 1.0);
        assert_eq!(generator_burn_ticks(120, speed, efficiency), 120);
        assert_eq!(
            generator_output(LAVA_ENERGY_PER_TICK, speed, efficiency),
            64
        );
        assert_eq!(120 * 64, 7_680);
    }

    #[test]
    fn an_extender_in_the_laser_slot_offers_its_north_neighbour() {
        // Slice 33, the PD3 rig: base (45,100,20) west of the arm,
        // extender there, Speed on its north neighbour (45,100,19)
        // at quality 2. The tally gathers LI's figures through the
        // extender, and the counters read the same entries.
        let at = |pos: [i32; 3]| match pos {
            [45, 100, 20] => Some(EXTENDER_ADDON),
            [45, 100, 19] => Some(SPEED_ADDON),
            _ => None,
        };
        let scan = laser_scan(&[[45, 100, 20]], &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, SPEED_ADDON]);
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        assert_eq!(laser_firing_energy(gathered.speed), 192);
        assert_eq!(laser_block_break_energy(1.5, gathered.efficiency), 1504);
        // Counters over the entries: a Silk Touch offered through the
        // extender counts exactly like a fitted one.
        let silk = |pos: [i32; 3]| match pos {
            [45, 100, 20] => Some(EXTENDER_ADDON),
            [45, 100, 19] => Some(SILK_ADDON),
            _ => None,
        };
        let scan = laser_scan(&[[45, 100, 20]], &silk, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, SILK_ADDON]);
        let counters = laser_counters(
            scan.iter().filter(|id| **id == QUARRY_ADDON).count() as i32,
            scan.iter().filter(|id| **id == YIELD_ADDON).count() as i32,
            scan.contains(&CROP_FILTER_ADDON),
            scan.contains(&SILK_ADDON),
            None,
        );
        assert!(counters.silk_touch, "silk counts through the extender");
    }

    #[test]
    fn an_extender_offered_control_unit_gates_the_laser_arm() {
        // Slice 40, the PD4b rig (the laser arm at 46,100,20, core 2):
        // extender in slot0 (45,100,20), a Control Unit on its north
        // neighbour (45,100,19) - a cell no base slot names. The scan
        // result names it (`writeAddons` over the extended result,
        // MachineAddonController.java:273-288), so it is connected;
        // powered it disables (the held arm fires nothing: progress and
        // buffer keep), unpowered it does not. Released,
        // extender+control gather neutral: 128 FE a firing.
        let at = |pos: [i32; 3]| match pos {
            [45, 100, 20] => Some(EXTENDER_ADDON),
            [45, 100, 19] => Some(REDSTONE_ADDON),
            _ => None,
        };
        let scan = laser_scan(&[[45, 100, 20]], &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, REDSTONE_ADDON]);
        let connected = gate_connected(&scan);
        assert!(connected, "offered through the extender: connected");
        assert!(redstone_disables(connected, true), "powered: held");
        assert!(
            !redstone_disables(connected, false),
            "unpowered-released edge: runs"
        );
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        assert_eq!(gathered, Addons::default(), "extender+control neutral");
        assert_eq!(laser_firing_energy(gathered.speed), 128);
    }

    #[test]
    fn a_control_unit_scanned_before_a_combi_is_connected() {
        // Slice 29, the LZ4 differential: a Control Unit scanned before
        // the combi (or with no combi fitted) is in the result and gates
        // when powered; no control unit fitted never connects.
        assert!(gate_connected(&[REDSTONE_ADDON, COMBI_ADDON]));
        assert!(gate_connected(&[REDSTONE_ADDON]));
        assert!(gate_connected(&[SPEED_ADDON, REDSTONE_ADDON]));
        assert!(!gate_connected(&[]));
        assert!(!gate_connected(&[SPEED_ADDON, COMBI_ADDON]));
    }

    #[test]
    fn a_combi_scanned_first_runs_whole_beside_a_plain_speed_addon() {
        // Slice 26, the assembler's figures. A combi spliced from TWO Speed
        // Addons stores speed 0.5 / efficiency 1.4 (additive acc 2.0 / 0.6),
        // distinct from one plain Speed Addon's 2/3 / 1.2, so the slot order
        // is observable: combi first -> its whole tally (359 FE/t, 24 ticks,
        // 8,616 FE for the 48-tick recipe); combi later -> the plain gather
        // over speed + the combi's neutral settings (231 FE/t, 32 ticks,
        // 7,392 FE), the figures the old both-fitted gather gave either way.
        let tally = splicer_tally(&[SPEED_ADDON, SPEED_ADDON]);
        let sole = sole_combi_tally(&[COMBI_ADDON, SPEED_ADDON], Some(&tally))
            .expect("a combi scanned first is sole after the stop");
        let combi = Addons::from_combi(sole);
        assert!(close(combi.speed, 0.5), "the stored speed is the tally");
        assert!(
            close(combi.efficiency, 1.4),
            "the stored efficiency rides along"
        );
        let bonus = Burst::default().bonus();
        let speed = speed_multiplier(&combi, 1.0, bonus);
        let cost = energy_usage(
            ASSEMBLER_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&combi, bonus),
        );
        assert_eq!(cost, 359, "128 x 1.4 / 0.5 = 358.4, rounded up");
        assert_eq!(processing_ticks(48, speed), 24, "48 x 0.5");
        assert_eq!(cost * 24, 8_616);
        let gathered = Addons::gather(scan_stop(&[SPEED_ADDON, COMBI_ADDON]), ADDON_MODE);
        assert_eq!(
            gathered,
            Addons::gather(&[SPEED_ADDON], ADDON_MODE),
            "a later combi gathers as its neutral block settings"
        );
        let plain_cost = energy_usage(
            ASSEMBLER_ENERGY_PER_TICK,
            1.0,
            speed_multiplier(&gathered, 1.0, bonus),
            efficiency_multiplier(&gathered, bonus),
        );
        assert_eq!(plain_cost, 231);
        assert_eq!(
            processing_ticks(48, speed_multiplier(&gathered, 1.0, bonus)),
            32,
            "48 x 0.6666667f is exactly 32.0f upstream"
        );
        assert_eq!(plain_cost * 32, 7_392);
    }

    #[test]
    fn an_extender_in_the_pulverizer_slot_offers_its_neighbours() {
        // Slice 27, the LY rig: the pulverizer's one slot at (5,100,0) holds
        // an extender and a plain Speed Addon stands on its upper neighbour.
        // The scan gathers exactly AB's tally through the extender.
        assert_eq!(PULVERIZER_CORE_QUALITY, 2.0);
        let at = |pos: [i32; 3]| match pos {
            [5, 100, 0] => Some(EXTENDER_ADDON),
            [5, 101, 0] => Some(SPEED_ADDON),
            _ => None,
        };
        let scan = extended_scan(&[[5, 100, 0]], &at, PULVERIZER_CORE_QUALITY);
        assert_eq!(scan, vec![EXTENDER_ADDON, SPEED_ADDON]);
        let gathered = Addons::gather(scan_stop(&scan), ADDON_MODE);
        let bonus = Burst::default().bonus();
        let speed = speed_multiplier(&gathered, 1.0, bonus);
        let cost = energy_usage(
            MACHINE_ENERGY_PER_TICK,
            1.0,
            speed,
            efficiency_multiplier(&gathered, bonus),
        );
        assert_eq!(processing_ticks(100, speed), 67, "ceil(100 x 2/3)");
        assert_eq!(cost, 58, "ceil(32 x 1.2 / (2/3))");
        assert_eq!(cost * 67, 3_886);
    }

    #[test]
    fn the_extender_alone_and_a_far_speed_addon_gather_plain() {
        // AC's figures through the extender, and a Speed Addon two cells from
        // the extender is never queued (only the six neighbours are).
        let alone = |pos: [i32; 3]| match pos {
            [5, 100, 0] => Some(EXTENDER_ADDON),
            _ => None,
        };
        let scan = extended_scan(&[[5, 100, 0]], &alone, PULVERIZER_CORE_QUALITY);
        assert_eq!(scan, vec![EXTENDER_ADDON]);
        assert_eq!(
            Addons::gather(scan_stop(&scan), ADDON_MODE),
            Addons::default(),
            "the extender's own settings are neutral"
        );
        let far = |pos: [i32; 3]| match pos {
            [5, 100, 0] => Some(EXTENDER_ADDON),
            [5, 102, 0] => Some(SPEED_ADDON),
            _ => None,
        };
        assert_eq!(
            extended_scan(&[[5, 100, 0]], &far, PULVERIZER_CORE_QUALITY),
            vec![EXTENDER_ADDON],
            "two cells above the extender stays unscanned"
        );
        // No extender in the base slot: the neighbour is not offered at all.
        let bare = |pos: [i32; 3]| match pos {
            [5, 101, 0] => Some(SPEED_ADDON),
            _ => None,
        };
        assert!(extended_scan(&[[5, 100, 0]], &bare, PULVERIZER_CORE_QUALITY).is_empty());
    }

    #[test]
    fn chained_extenders_spend_the_quality_budget() {
        // Quality 2 admits two extenders and three iterations: base extender,
        // chained extender, then its neighbour. Quality 1 refuses the chained
        // extender whole; quality 0 refuses the base extender whole (:170-185).
        let at = |pos: [i32; 3]| match pos {
            [5, 100, 0] => Some(EXTENDER_ADDON),
            [5, 101, 0] => Some(EXTENDER_ADDON),
            [5, 102, 0] => Some(SPEED_ADDON),
            _ => None,
        };
        assert_eq!(
            extended_scan(&[[5, 100, 0]], &at, 2.0),
            vec![EXTENDER_ADDON, EXTENDER_ADDON, SPEED_ADDON]
        );
        assert_eq!(
            extended_scan(&[[5, 100, 0]], &at, 1.0),
            vec![EXTENDER_ADDON],
            "the chained extender is refused whole, its speed neighbour unscanned"
        );
        assert!(extended_scan(&[[5, 100, 0]], &at, 0.0).is_empty());
        // A third extender at quality 2 is refused whole in the last iteration.
        let deep = |pos: [i32; 3]| match pos {
            [5, 100, 0] => Some(EXTENDER_ADDON),
            [5, 101, 0] => Some(EXTENDER_ADDON),
            [5, 102, 0] => Some(EXTENDER_ADDON),
            [5, 103, 0] => Some(SPEED_ADDON),
            _ => None,
        };
        assert_eq!(
            extended_scan(&[[5, 100, 0]], &deep, 2.0),
            vec![EXTENDER_ADDON, EXTENDER_ADDON]
        );
    }

    #[test]
    fn a_combi_beside_the_extender_discards_the_extended_queue() {
        // The scan-stop composes over the extended queue (:197-201): a combi
        // scanned in the neighbour iteration clears everything queued after
        // it, and stays in the result gathering as its neutral settings.
        let combi_first = |pos: [i32; 3]| match pos {
            [5, 100, 0] => Some(EXTENDER_ADDON),
            [4, 100, 0] => Some(COMBI_ADDON),
            [6, 100, 0] => Some(SPEED_ADDON),
            _ => None,
        };
        let scan = extended_scan(&[[5, 100, 0]], &combi_first, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, COMBI_ADDON]);
        assert_eq!(scan_stop(&scan), scan, "the stop already applied inside");
        assert_eq!(
            Addons::gather(scan_stop(&scan), ADDON_MODE),
            Addons::default(),
            "extender + combi neutral settings gather plain"
        );
        let speed_first = |pos: [i32; 3]| match pos {
            [5, 100, 0] => Some(EXTENDER_ADDON),
            [4, 100, 0] => Some(SPEED_ADDON),
            [6, 100, 0] => Some(COMBI_ADDON),
            _ => None,
        };
        assert_eq!(
            extended_scan(&[[5, 100, 0]], &speed_first, 2.0),
            vec![EXTENDER_ADDON, SPEED_ADDON, COMBI_ADDON]
        );
    }

    #[test]
    fn two_extenders_sharing_a_neighbour_scan_it_once() {
        // searchedPositions dedups (:147-149): a neighbour queued by two
        // extenders in one iteration is scanned (and gathered) once.
        let at = |pos: [i32; 3]| match pos {
            [0, 0, 0] | [2, 0, 0] => Some(EXTENDER_ADDON),
            [1, 0, 0] => Some(SPEED_ADDON),
            _ => None,
        };
        let scan = extended_scan(&[[0, 0, 0], [2, 0, 0]], &at, 2.0);
        assert_eq!(scan, vec![EXTENDER_ADDON, EXTENDER_ADDON, SPEED_ADDON]);
        assert_eq!(
            Addons::gather(&scan, ADDON_MODE),
            Addons::gather(&[EXTENDER_ADDON, EXTENDER_ADDON, SPEED_ADDON], ADDON_MODE)
        );
        assert_eq!(
            Addons::gather(&scan, ADDON_MODE),
            Addons::gather(&[SPEED_ADDON], ADDON_MODE),
            "one speed gathering, not two"
        );
    }

    #[test]
    fn the_extended_scan_entries_name_the_scanned_positions() {
        // Slice 28: the gate reads the scanned result's positions, so the
        // entries carry each scanned block's position in scan order.
        let at = |pos: [i32; 3]| match pos {
            [5, 100, 0] => Some(EXTENDER_ADDON),
            [5, 101, 0] => Some(REDSTONE_ADDON),
            _ => None,
        };
        let entries = extended_scan_entries(&[[5, 100, 0]], &at, PULVERIZER_CORE_QUALITY);
        assert_eq!(
            entries,
            vec![([5, 100, 0], EXTENDER_ADDON), ([5, 101, 0], REDSTONE_ADDON)]
        );
        let connected = entries.iter().any(|entry| entry.1 == REDSTONE_ADDON);
        assert!(
            redstone_disables(connected, true),
            "powered control neighbour gates"
        );
        assert!(!redstone_disables(connected, false), "unpowered does not");
        // The id projection is extended_scan, unchanged.
        assert_eq!(
            entries.iter().map(|entry| entry.1).collect::<Vec<_>>(),
            extended_scan(&[[5, 100, 0]], &at, PULVERIZER_CORE_QUALITY)
        );
    }

    #[test]
    fn a_combi_in_the_slot_keeps_the_queued_control_unit_out_of_the_gate() {
        // Slice 28: a combi in the base slot stops the scan (:197-201), so
        // the Control Unit on its neighbour is never written a controller
        // and cannot gate — the stopped result is the membership list.
        let at = |pos: [i32; 3]| match pos {
            [5, 100, 0] => Some(COMBI_ADDON),
            [5, 101, 0] => Some(REDSTONE_ADDON),
            _ => None,
        };
        let entries = extended_scan_entries(&[[5, 100, 0]], &at, PULVERIZER_CORE_QUALITY);
        assert_eq!(entries, vec![([5, 100, 0], COMBI_ADDON)]);
        let connected = entries.iter().any(|entry| entry.1 == REDSTONE_ADDON);
        assert!(
            !redstone_disables(connected, true),
            "unscanned control cannot gate"
        );
    }

    #[test]
    fn the_combi_base_clamps_its_long_bonuses_to_the_port_figures() {
        // `BaseAddonData` carries longs; the port's `Addons` carries i32/u32.
        // A spliced capacitor's +2,000,000 fits; a hand-written overflow clamps
        // instead of wrapping, and a negative chamber count reads as none.
        let tally = ShrunkAddonData {
            base: CombiBase {
                speed: 0.5,
                efficiency: 1.0,
                capacity_bonus: 9_000_000_000,
                insert_bonus: -9_000_000_000,
                chambers: -2,
                burst_ticks: 240,
            },
            ..ShrunkAddonData::default()
        };
        let addons = Addons::from_combi(&tally);
        assert_eq!(addons.capacity_bonus, i32::MAX);
        assert_eq!(addons.insert_bonus, i32::MIN);
        assert_eq!(addons.chambers, 0);
        assert_eq!(addons.burst_ticks, 240);
        assert_eq!(
            Addons::from_combi(&ShrunkAddonData::default()),
            Addons::default(),
            "a plain combi (no component) is the neutral tally"
        );
    }

    #[test]
    fn centrifuge_fluid_switch_reads_a_sole_fluid_combi() {
        // `CentrifugeBlockEntity.getAdditionalStatFromAddon` (:160-164): the
        // Fluid Addon block, or a combi whose stored tally carries fluid.
        // Slice 26: the switch reads the scan-stop result - a combi the scan
        // reached (first, or after a plain addon) is called, a Fluid Addon
        // queued after a combi never is.
        let fluid_tally = ShrunkAddonData {
            fluid: true,
            ..ShrunkAddonData::default()
        };
        let dry_tally = ShrunkAddonData::default();
        assert!(centrifuge_fluid_switch(&[COMBI_ADDON], Some(&fluid_tally)));
        assert!(!centrifuge_fluid_switch(&[COMBI_ADDON], Some(&dry_tally)));
        assert!(
            centrifuge_fluid_switch(&[COMBI_ADDON, SPEED_ADDON], Some(&fluid_tally)),
            "a combi scanned first is the sole result; its fluid flag switches"
        );
        assert!(
            centrifuge_fluid_switch(&[SPEED_ADDON, COMBI_ADDON], Some(&fluid_tally)),
            "a combi the scan reached beside a plain addon is called too"
        );
        assert!(
            !centrifuge_fluid_switch(&[COMBI_ADDON, FLUID_ADDON], Some(&dry_tally)),
            "a Fluid Addon after the combi is never scanned"
        );
        // The plain Fluid Addon still switches it without any combi.
        assert!(centrifuge_fluid_switch(&[FLUID_ADDON], None));
        assert!(!centrifuge_fluid_switch(&[SPEED_ADDON], None));
        assert!(!centrifuge_fluid_switch(&[], None));
    }

    #[test]
    fn the_splicer_takes_the_jars_capacity_insert_and_offsets() {
        // `addonShrinkerRF` default 50,000,000 (`OritechConfig.java:436`);
        // insert = capacity / 60 (`ShrinkerBlockEntity.java:327-330`); four
        // cores and one base slot (`:306-310,333-340`).
        assert_eq!(SHRINKER_CAPACITY, 50_000_000);
        assert_eq!(SHRINKER_MAX_INSERT, 833_333);
        assert_eq!(SHRINKER_MAX_INSERT, SHRINKER_CAPACITY / 60);
        assert_eq!(
            SHRINKER_CORE_OFFSETS,
            [[1, 0, -1], [0, 0, -1], [1, 0, 1], [0, 0, 1]]
        );
        assert_eq!(SHRINKER_ADDON_OFFSET, [1, 0, 0]);
        assert!(ADDON_BLOCKS.contains(&EXTENDER_ADDON));
        assert_eq!(addon_names(&[EXTENDER_ADDON]), "extender");
    }

    #[test]
    fn a_lone_addon_in_the_base_slot_is_the_whole_link() {
        // Without an extender only the base slot is offered: a Yield Addon
        // beside the Silk Touch Addon is not connected (`getAllAddons`
        // queues only the base slots; only an extender queues neighbours).
        let neighbours = [Some(YIELD_ADDON), None, None, None, None, None];
        assert_eq!(
            splicer_connected(Some(SILK_ADDON), &neighbours, 2.0),
            vec![SILK_ADDON]
        );
        assert_eq!(
            splicer_connected(None, &neighbours, 2.0),
            Vec::<&str>::new()
        );
        assert_eq!(
            splicer_connected(Some("minecraft:stone"), &neighbours, 2.0),
            Vec::<&str>::new()
        );
    }

    #[test]
    fn an_extender_in_the_base_slot_links_its_neighbours() {
        // The brief's rig: extender in the base slot, Silk Touch on one
        // neighbour, Yield on another (`:187-195` + `getNeighbors`). The
        // extender is itself a connected (and consumed) addon.
        let neighbours = [
            Some(SILK_ADDON),
            Some(YIELD_ADDON),
            None,
            Some("minecraft:stone"),
            None,
            Some(QUARRY_ADDON),
        ];
        assert_eq!(
            splicer_connected(Some(EXTENDER_ADDON), &neighbours, 2.0),
            vec![EXTENDER_ADDON, SILK_ADDON, YIELD_ADDON, QUARRY_ADDON]
        );
        // Quality 0 (no cores): `(int) quality + 1` iterations admit no
        // extender at all (`layeredExtenders` false, `:170-177`).
        assert_eq!(
            splicer_connected(Some(EXTENDER_ADDON), &neighbours, 0.0),
            Vec::<&str>::new()
        );
    }

    #[test]
    fn the_tally_counts_the_special_addons_and_gathers_the_base() {
        // `gatherAddonStats` (`:148-173`): counts by block, base from the
        // shared gather. Neutral addons keep the default base.
        let tally = splicer_tally(&[EXTENDER_ADDON, SILK_ADDON, YIELD_ADDON]);
        assert!(tally.silk);
        assert_eq!(tally.yield_count, 1);
        assert_eq!(tally.quarry_count, 0);
        assert!(!tally.crop_filter);
        assert!(!tally.fluid);
        assert_eq!(tally.base, CombiBase::default());
        // A speed addon in the link folds into the base data additively:
        // speed 1 / (1 + (1 - 0.5)) = 2/3.
        let sped = splicer_tally(&[SPEED_ADDON, YIELD_ADDON, YIELD_ADDON]);
        assert_eq!(sped.yield_count, 2);
        assert!((sped.base.speed - 2.0 / 3.0).abs() < 0.001, "{sped:?}");
        assert!(splicer_tally(&[FLUID_ADDON, CROP_FILTER_ADDON]).fluid);
        assert!(splicer_tally(&[FLUID_ADDON, CROP_FILTER_ADDON]).crop_filter);
    }

    #[test]
    fn a_shrink_needs_a_full_buffer_a_link_and_an_empty_output() {
        // `doShrink` (`:114-120`): full buffer, connected addons present,
        // inventory empty — all three, or nothing is spent.
        assert!(splicer_can_shrink(SHRINKER_CAPACITY, 3, true));
        assert!(!splicer_can_shrink(SHRINKER_CAPACITY - 1, 3, true));
        assert!(!splicer_can_shrink(SHRINKER_CAPACITY, 0, true));
        assert!(!splicer_can_shrink(SHRINKER_CAPACITY, 3, false));
        assert!(!splicer_can_shrink(0, 0, true));
    }

    #[test]
    fn only_a_rising_redstone_edge_fires() {
        // `serverTick` (`:105-110`): edge-triggered, level stored each tick.
        assert!(!redstone_rising_edge(false, false));
        assert!(redstone_rising_edge(false, true));
        assert!(!redstone_rising_edge(true, true));
        assert!(!redstone_rising_edge(true, false));
    }

    #[test]
    fn the_pulverizer_parser_reads_the_jars_raw_iron_file_as_two_results() {
        // The jar's data/oritech/recipe/pulverizer/raw/iron.json, verbatim:
        // one ingredient and TWO results - the ore-processing chain's
        // two-output recipe - in 100 ticks. The in-game phase primes exactly
        // 100 x 32 FE and asserts both slots and an empty buffer, so this pin
        // is the file's numbers without a game.
        let json = r#"{
  "type": "oritech:pulverizer",
  "ingredients": [
    {
      "tag": "c:raw_materials/iron"
    }
  ],
  "results": [
    {
      "count": 1,
      "id": "oritech:iron_dust"
    },
    {
      "count": 3,
      "id": "oritech:small_iron_dust"
    }
  ],
  "time": 100
}"#;
        let recipe = PulverizerRecipe::parse("oritech:pulverizer/raw/iron", json)
            .expect("the jar file parses");
        assert_eq!(
            recipe.ingredient,
            Value::String("#c:raw_materials/iron".to_owned())
        );
        assert_eq!(
            recipe.results,
            vec![
                RecipeResult {
                    item: "oritech:iron_dust".to_owned(),
                    count: 1,
                },
                RecipeResult {
                    item: "oritech:small_iron_dust".to_owned(),
                    count: 3,
                },
            ]
        );
        assert_eq!(recipe.time, 100);
        assert_eq!(i32::try_from(recipe.time).unwrap() * 32, 3_200);
    }

    #[test]
    fn the_platinum_ingot_pulverizes_into_platinum_dust() {
        // Slice 46: the carried bare form of the jar's
        // data/oritech/recipe/pulverizer/dust/platinum.json - the one file of
        // its family the `c:ingots/platinum` tag unlocks. One ingredient, one
        // result, 100 ticks at 32 FE = exactly 3,200 FE.
        let json = r##"{
  "type": "oritech:pulverizer",
  "ingredients": [
    "#c:ingots/platinum"
  ],
  "results": [
    {
      "count": 1,
      "id": "oritech:platinum_dust"
    }
  ],
  "time": 100
}"##;
        let recipe = PulverizerRecipe::parse("oritech:pulverizer/dust/platinum", json)
            .expect("the carried platinum dust file parses");
        assert_eq!(
            recipe.ingredient,
            Value::String("#c:ingots/platinum".to_owned())
        );
        assert_eq!(
            recipe.results,
            vec![RecipeResult {
                item: "oritech:platinum_dust".to_owned(),
                count: 1,
            }]
        );
        assert_eq!(recipe.time, 100);
        assert_eq!(i32::try_from(recipe.time).unwrap() * 32, 3_200);
    }

    #[test]
    fn the_dust_smelting_file_is_one_ingot_at_the_fast_furnaces_rate() {
        // The jar's data/oritech/recipe/iron_ingot_from_smelting_iron_dust.json,
        // verbatim: vanilla's smelting type with cookingtime 200, which the
        // powered furnace's 0.5 speed turns into 100 ticks at 32 FE - exactly
        // 3,200 FE, the figure the in-game leg asserts from the buffer.
        let json = r#"{
  "type": "minecraft:smelting",
  "category": "misc",
  "cookingtime": 200,
  "experience": 1.0,
  "group": "oritech",
  "ingredient": {
    "item": "oritech:iron_dust"
  },
  "result": {
    "count": 1,
    "id": "minecraft:iron_ingot"
  }
}"#;
        let recipe = SmeltingRecipe::parse("oritech:iron_ingot_from_smelting_iron_dust", json)
            .expect("the jar file parses");
        assert_eq!(
            recipe.ingredient,
            Value::String("oritech:iron_dust".to_owned())
        );
        assert_eq!(recipe.result.item, "minecraft:iron_ingot");
        assert_eq!(recipe.result.count, 1);
        assert_eq!(recipe.cooking_time, 200);
        assert_eq!(furnace_ticks(recipe.cooking_time), 100);
        assert_eq!(
            furnace_energy_usage() * i32::try_from(furnace_ticks(recipe.cooking_time)).unwrap(),
            3_200
        );
    }

    #[test]
    fn the_platinum_smelting_files_are_one_ingot_at_the_fast_furnaces_rate() {
        // Slice 46: the carried bare forms of the jar's
        // platinum_ingot_from_smelting_{platinum_gem,platinum_dust,raw_platinum}
        // .json - the three files whose result is `oritech:platinum_ingot`.
        // Vanilla smelting with cookingtime 200, which the powered furnace's
        // 0.5 speed turns into 100 ticks at 32 FE = exactly 3,200 FE each.
        let files = [
            (
                "oritech:platinum_ingot_from_smelting_platinum_gem",
                "oritech:platinum_gem",
            ),
            (
                "oritech:platinum_ingot_from_smelting_platinum_dust",
                "oritech:platinum_dust",
            ),
            (
                "oritech:platinum_ingot_from_smelting_raw_platinum",
                "oritech:raw_platinum",
            ),
        ];
        for (id, input) in files {
            let json = format!(
                r#"{{
  "type": "minecraft:smelting",
  "category": "misc",
  "cookingtime": 200,
  "experience": 1.0,
  "group": "oritech",
  "ingredient": "{input}",
  "result": {{
    "count": 1,
    "id": "oritech:platinum_ingot"
  }}
}}"#
            );
            let recipe = SmeltingRecipe::parse(id, &json).expect("the carried file parses");
            assert_eq!(recipe.ingredient, Value::String(input.to_owned()));
            assert_eq!(recipe.result.item, "oritech:platinum_ingot");
            assert_eq!(recipe.result.count, 1);
            assert_eq!(recipe.cooking_time, 200);
            assert_eq!(furnace_ticks(recipe.cooking_time), 100);
            assert_eq!(
                furnace_energy_usage() * i32::try_from(furnace_ticks(recipe.cooking_time)).unwrap(),
                3_200,
                "{id}: 100 ticks at 32 FE"
            );
        }
    }

    #[test]
    fn the_redstone_modes_keep_the_jars_ordinals_and_the_default_is_the_input_gate() {
        // The saved int is the ordinal, and a fresh addon is INPUT_CONTROL.
        assert_eq!(RedstoneMode::default(), RedstoneMode::InputControl);
        let all = [
            RedstoneMode::OutputPower,
            RedstoneMode::OutputSlot,
            RedstoneMode::OutputProgress,
            RedstoneMode::OutputActive,
            RedstoneMode::InputControl,
        ];
        for (ordinal, mode) in all.iter().enumerate() {
            assert_eq!(mode.ordinal(), i32::try_from(ordinal).unwrap());
            assert_eq!(RedstoneMode::from_ordinal(mode.ordinal()), *mode);
        }
        // A corrupt saved ordinal loads what a fresh addon has.
        assert_eq!(RedstoneMode::from_ordinal(-1), RedstoneMode::InputControl);
        assert_eq!(RedstoneMode::from_ordinal(99), RedstoneMode::InputControl);
        // The command words round-trip, and an unknown word is refused.
        for mode in all {
            assert_eq!(RedstoneMode::parse(mode.name()), Some(mode));
        }
        assert_eq!(RedstoneMode::parse("off"), None);
        assert_eq!(RedstoneMode::OutputPower.name(), "power");
        assert_eq!(RedstoneMode::InputControl.name(), "input");
    }

    #[test]
    fn the_comparator_strengths_are_the_jars_four_ratios() {
        // getComparatorEnergyAmount: (int)(energy / capacity * 15).
        assert_eq!(comparator_energy(0, 25_000), 0);
        assert_eq!(comparator_energy(10_000, 25_000), 6, "0.4 * 15");
        assert_eq!(comparator_energy(25_000, 25_000), 15);
        assert_eq!(comparator_energy(24_999, 25_000), 14, "14.9994 truncates");
        assert_eq!(comparator_energy(1, 25_000), 0);
        assert_eq!(comparator_energy(1_000, 0), 0, "no capacity, no ratio");
        // getComparatorSlotAmount: (int)(count / maxStack * 15).
        assert_eq!(comparator_slot(0, 64), 0);
        assert_eq!(comparator_slot(1, 64), 0, "0.234 truncates");
        assert_eq!(comparator_slot(32, 64), 7, "7.5 truncates");
        assert_eq!(comparator_slot(64, 64), 15);
        assert_eq!(comparator_slot(8, 16), 7);
        assert_eq!(comparator_slot(16, 16), 15);
        // getComparatorProgress: (int)(progress / time * speed * 15).
        assert_eq!(comparator_progress(0, 100, 1.0), 0);
        assert_eq!(comparator_progress(50, 100, 1.0), 7, "7.5 truncates");
        assert_eq!(comparator_progress(100, 100, 1.0), 15);
        assert_eq!(comparator_progress(50, 100, 0.5), 3, "3.75 truncates");
        assert_eq!(comparator_progress(50, 0, 1.0), 0, "no recipe, no progress");
        // getComparatorActiveState.
        assert_eq!(comparator_active(true), 15);
        assert_eq!(comparator_active(false), 0);
    }

    #[test]
    fn each_mode_reads_its_own_value_and_the_input_mode_reads_none() {
        let values = ComparatorValues {
            energy: 10_000,
            capacity: 25_000,
            progress: 50,
            time: 100,
            speed: 1.0,
            active: true,
            slot_count: 32,
            slot_max: 64,
        };
        assert_eq!(comparator_value(RedstoneMode::OutputPower, &values), 6);
        assert_eq!(comparator_value(RedstoneMode::OutputSlot, &values), 7);
        assert_eq!(comparator_value(RedstoneMode::OutputProgress, &values), 7);
        assert_eq!(comparator_value(RedstoneMode::OutputActive, &values), 15);
        assert_eq!(
            comparator_value(RedstoneMode::InputControl, &values),
            0,
            "the input mode is a gate, not a source"
        );
        let idle = ComparatorValues {
            active: false,
            ..values
        };
        assert_eq!(comparator_value(RedstoneMode::OutputActive, &idle), 0);
    }
}
