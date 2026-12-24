//! Oritech for Horizon — slices 1 to 10: the Basic Generator, the Pulverizer, the
//! Powered Furnace, the Industrial Chiller, the Lava Generator, the machine addon
//! system, the Control Unit Addon's redstone gate, the material and component
//! chain, the Assembler, the Centrifuge and the Foundry.
//!
//! One flat SDK package (mod API 0.2): the carried machines, their models,
//! textures, lang, loot tables, recipes, tags and creative tab are this
//! package's `assets/` and `data/`, and the behaviour is the one
//! `impl mod_api::Hooks` plus its block-entity Parts. The rules themselves
//! live in [`runtime`], byte-identical to the retired `.hnmod` bundle's
//! `runtime.rs` up to slice 1; [`support`] is the glue that reads the game,
//! calls them and writes the result back.
//!
//! What the retired bundle expressed as eleven injected helpers and two support
//! modules is here three shapes: each machine's block entity is a **Part**
//! attached to the type declared for its block, its container and its energy
//! buffer are **declarations** on the block key, and the rest are typed `Hooks`
//! methods. Its `embedded-content` helper has no successor: one `.hmod` carries
//! the content and the code, which is what that helper existed to work around.
pub mod runtime;

/// The dependency-free JSON reader the recipe parsers use (the registry refuses a registry crate).
mod json;
mod support;

use mod_api::{
    self, BlockDropsEvent, BlockEntityEvent, BlockEntityPart, BlockEntityTickEvent,
    BlockEntityTickReply, BlockEntityTicksEvent, BlockPart, Command, CommandArgumentValue,
    ComponentTypesEvent, Compound, Flow, Hooks, Host, HostSide, InteractionResult, ItemPart,
    LevelHost, LevelSide, LevelTickPostEvent, RegisterCommandsEvent, Registrar,
    RegistrationContext, RightClickBlockEvent, RunModCommandEvent, ServerHost, Text, UseOnEvent,
    WorldLifecycleEvent,
};

#[derive(Default)]
struct Mod;

#[mod_api::horizon_mod]
impl Hooks for Mod {
    /// Declare the two machines: one block entity each, the generator's fuel
    /// slot and output-only buffer, the pulverizer's input, two outputs and
    /// input-only buffer.
    ///
    /// A declaration is keyed by the block, so a foreign block's container or
    /// buffer cannot be touched: the retired `block_entity_container` /
    /// `block_entity_energy` hooks wrote into one shared output and had to leave
    /// another mod's entry alone.
    fn register(&self, registrar: &mut dyn Registrar, context: &RegistrationContext) {
        // The carried `data/oritech/recipe/pulverizer/*.json` declare this type; without a
        // serializer the game refuses every one of them at load ("unregistered recipe
        // serializer"), which is a hard startup error. The port reads the JSON itself (the
        // pulverizer's own matcher), so the serializer only has to accept and keep the object.
        registrar.register_recipe_type(support::PULVERIZER_RECIPE);
        registrar
            .register_raw_recipe_serializer(support::PULVERIZER_RECIPE, support::PULVERIZER_RECIPE);
        // The chiller's two recipes name `oritech:cooler`, and the port reads them with its own
        // parser for the same reason: a 26.3 loader knows nothing of this mod's recipe kind.
        registrar.register_recipe_type(support::COOLER_RECIPE);
        registrar.register_raw_recipe_serializer(support::COOLER_RECIPE, support::COOLER_RECIPE);
        // The lava generator's one carried recipe names `oritech:lava_generator`, with the same
        // reason (and the same startup failure without it).
        registrar.register_recipe_type(support::LAVA_RECIPE);
        registrar.register_raw_recipe_serializer(support::LAVA_RECIPE, support::LAVA_RECIPE);
        // The bio generator's carried recipe names `oritech:bio_generator`, with
        // the same reason (and the same startup failure without it).
        registrar.register_recipe_type(support::BIO_RECIPE);
        registrar.register_raw_recipe_serializer(support::BIO_RECIPE, support::BIO_RECIPE);
        // The assembler's five carried recipes name `oritech:assembler`, with four ingredients
        // each and one result; the port reads them with its own parser for the same reason.
        registrar.register_recipe_type(support::ASSEMBLER_RECIPE);
        registrar
            .register_raw_recipe_serializer(support::ASSEMBLER_RECIPE, support::ASSEMBLER_RECIPE);
        // The foundry's four carried alloys name `oritech:foundry`; without its serializer the
        // game refuses the whole data pack at load ("unregistered recipe serializer
        // oritech:foundry") and never opens the world — the same hard startup error the
        // pulverizer's and the centrifuge's notes record.
        registrar.register_recipe_type(support::FOUNDRY_RECIPE);
        registrar.register_raw_recipe_serializer(support::FOUNDRY_RECIPE, support::FOUNDRY_RECIPE);
        // The centrifuge's two carried recipes name its item and fluid tables
        // (`oritech:centrifuge`, `oritech:centrifuge_fluid`); without both serializers the
        // game refuses the files at load, the same hard startup error as the pulverizer's.
        registrar.register_recipe_type(support::CENTRIFUGE_RECIPE);
        registrar
            .register_raw_recipe_serializer(support::CENTRIFUGE_RECIPE, support::CENTRIFUGE_RECIPE);
        registrar.register_recipe_type(support::CENTRIFUGE_FLUID_RECIPE);
        registrar.register_raw_recipe_serializer(
            support::CENTRIFUGE_FLUID_RECIPE,
            support::CENTRIFUGE_FLUID_RECIPE,
        );
        // The grinder's carried files name `oritech:grinder`; without this type
        // and its raw serializer the game refuses them at load (the foundry's
        // startup crash, recorded in the notes).
        registrar.register_recipe_type(support::GRINDER_RECIPE);
        registrar.register_raw_recipe_serializer(support::GRINDER_RECIPE, support::GRINDER_RECIPE);
        // The Atomic Forge's carried wafer file names `oritech:atomic_forge`;
        // without its type and raw serializer the game refuses the data pack at
        // load (the foundry's startup crash, recorded in the notes).
        registrar.register_recipe_type(support::ATOMIC_RECIPE);
        registrar.register_raw_recipe_serializer(support::ATOMIC_RECIPE, support::ATOMIC_RECIPE);
        // The refinery's carried lava file names `oritech:refinery`; without
        // its type and raw serializer the game refuses it at load (the same
        // hard startup error as the foundry's).
        registrar.register_recipe_type(support::REFINERY_RECIPE);
        registrar
            .register_raw_recipe_serializer(support::REFINERY_RECIPE, support::REFINERY_RECIPE);
        // The deep drill's eleven files name `oritech:deep_drill`; without its
        // type and raw serializer the game refuses them at load (the foundry's
        // startup crash, recorded in the notes).
        registrar.register_recipe_type(support::DEEP_DRILL_RECIPE);
        registrar
            .register_raw_recipe_serializer(support::DEEP_DRILL_RECIPE, support::DEEP_DRILL_RECIPE);
        // 0.2.20: the mod's own tank fluids the carried recipes consume —
        // `oritech:still_steam` (cooler `snow`) and `oritech:still_sheol_fire`
        // (lavagen `sheolfire`). Tank-only declarations: a declared key is
        // what lets the engine's fluid handler name what a tank holds and
        // accept it (`accepted 0` before). The jar's world forms (liquid
        // blocks, buckets, `flowing_steam`) are not carried — no carried
        // recipe needs them; the refinery that makes these fluids is a later
        // slice.
        for fluid in support::declared_fluids() {
            let _ = registrar.declare_fluid(fluid);
        }
        // Slice 17: the target designator is a plain content item whose own
        // `useOn` stores/applies the position its stack carries; the Part is
        // scoped to that item, so no other stack is asked. Binding the key
        // first keeps the two registrar borrows apart.
        let designator = registrar.item_key(support::TARGET_DESIGNATOR);
        registrar.item_part(designator, DesignatorPart);
        // Slice 56: the exo chestplate's FE buffer as its item energy
        // capability (`Capabilities.Energy.ITEM`), so the hunter arm - and any
        // charger - reaches the same `oritech:energy` component.
        registrar.item_capability(
            &mod_api::ITEM_ENERGY,
            support::EXO_CHESTPLATE,
            |_host, place| support::exo_chestplate_energy(place.clone()),
        );
        // Slice 58: the chestplate's own inventory tick hands a worn pack's FE
        // to the other carried energy items.
        let chestplate = registrar.item_key(support::EXO_CHESTPLATE);
        registrar.item_part(chestplate, ExoChestplatePart);
        // `block_drops` has no game host to name an item with, so the combi
        // item the loot tally may be written on is resolved here.
        let combi_item = registrar.item_key(crate::runtime::COMBI_ADDON);
        support::note_combi_item(combi_item);
        for block in [
            support::GENERATOR,
            support::PULVERIZER,
            support::FURNACE,
            support::COOLER,
            support::LAVA,
            support::BIO,
            support::ASSEMBLER,
            support::CENTRIFUGE,
            support::FOUNDRY,
            support::GRINDER,
            support::ATOMIC,
            support::REFINERY,
            support::DEEP_DRILL,
            support::LASER_ARM,
            support::SHRINKER,
        ] {
            let key = registrar.block_key(block);
            if let Some(container) = support::container(block) {
                registrar.block_container(&key, container);
            }
            if let Some(battery) = support::battery(block) {
                registrar.block_energy(&key, battery);
            }
            if let Some(tanks) = support::fluids(block) {
                registrar.block_fluids(&key, tanks);
            }
        }
        let generator = registrar
            .block_entity_type(support::GENERATOR_TYPE)
            .blocks(&[support::GENERATOR])
            .build();
        let pulverizer = registrar
            .block_entity_type(support::PULVERIZER_TYPE)
            .blocks(&[support::PULVERIZER])
            .build();
        let furnace = registrar
            .block_entity_type(support::FURNACE_TYPE)
            .blocks(&[support::FURNACE])
            .build();
        let cooler = registrar
            .block_entity_type(support::COOLER_TYPE)
            .blocks(&[support::COOLER])
            .build();
        let lava = registrar
            .block_entity_type(support::LAVA_TYPE)
            .blocks(&[support::LAVA])
            .build();
        let bio = registrar
            .block_entity_type(support::BIO_TYPE)
            .blocks(&[support::BIO])
            .build();
        let assembler = registrar
            .block_entity_type(support::ASSEMBLER_TYPE)
            .blocks(&[support::ASSEMBLER])
            .build();
        let centrifuge = registrar
            .block_entity_type(support::CENTRIFUGE_TYPE)
            .blocks(&[support::CENTRIFUGE])
            .build();
        let foundry = registrar
            .block_entity_type(support::FOUNDRY_TYPE)
            .blocks(&[support::FOUNDRY])
            .build();
        let grinder = registrar
            .block_entity_type(support::GRINDER_TYPE)
            .blocks(&[support::GRINDER])
            .build();
        let atomic = registrar
            .block_entity_type(support::ATOMIC_TYPE)
            .blocks(&[support::ATOMIC])
            .build();
        let refinery = registrar
            .block_entity_type(support::REFINERY_TYPE)
            .blocks(&[support::REFINERY])
            .build();
        let deep_drill = registrar
            .block_entity_type(support::DEEP_DRILL_TYPE)
            .blocks(&[support::DEEP_DRILL])
            .build();
        let laser_arm = registrar
            .block_entity_type(support::LASER_ARM_TYPE)
            .blocks(&[support::LASER_ARM])
            .build();
        let combi = registrar
            .block_entity_type(support::COMBI_TYPE)
            .blocks(&[crate::runtime::COMBI_ADDON])
            .build();
        let shrinker = registrar
            .block_entity_type(support::SHRINKER_TYPE)
            .blocks(&[support::SHRINKER])
            .build();
        if let Err(error) = registrar.block_entity_part(&generator, GeneratorPart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&pulverizer, PulverizerPart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&furnace, FurnacePart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&cooler, CoolerPart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&lava, LavaPart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&bio, BioPart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&assembler, AssemblerPart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&centrifuge, CentrifugePart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&foundry, FoundryPart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&grinder, GrinderPart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&atomic, AtomicPart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&refinery, RefineryPart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&deep_drill, DeepDrillPart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&laser_arm, LaserArmPart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&combi, CombiPart) {
            context.refuse(&error.to_string());
        }
        if let Err(error) = registrar.block_entity_part(&shrinker, ShrinkerPart) {
            context.refuse(&error.to_string());
        }
        // The Control Unit Addon's comparator source (slice 52). The addon has
        // no block entity here, so the Part is attached to the block itself.
        let redstone_addon = registrar.block_key(crate::runtime::REDSTONE_ADDON);
        registrar.attach_block_part(
            redstone_addon,
            "analog_output",
            std::sync::Arc::new(RedstoneAddonPart),
        );
    }

    /// Register the designator's stored-position component before content
    /// loads (`ComponentContent.TARGET_POSITION`, a persistent BlockPos
    /// upstream; here the three-int list `support::TargetPosition` reads).
    fn component_types(&self, _context: &RegistrationContext, event: &mut ComponentTypesEvent<'_>) {
        event.types.push(support::TARGET_POSITION.to_owned());
        // Slice 22: the combi's spliced tally (`ComponentContent.ADDON_DATA`),
        // read back by `support::AddonData`.
        event.types.push(support::ADDON_DATA.to_owned());
        // Slice 56: the exo chestplate's FE, the int component its
        // `ITEM_ENERGY` handler reads and writes.
        event.types.push(support::EXO_CHESTPLATE_ENERGY.to_owned());
    }

    /// `/oritech info|energy <x> <y> <z> [amount]`: the harness controls. Upstream
    /// has no commands of its own (its GUI and config are the only controls);
    /// these exist so a player without the GUI, and the harness, can read a
    /// machine's buffers.
    fn register_commands(&self, _host: &mut dyn ServerHost, event: &mut RegisterCommandsEvent<'_>) {
        event
            .commands
            .push(Command::new("oritech info <pos:block_pos>"));
        event.commands.push(Command::op(
            "oritech energy <pos:block_pos> <amount:integer>",
            2,
        ));
        // The chiller's tank, filled through the engine's own fluid handler: the
        // harness has no bucket path into a mod block entity, and this is the
        // same harness-control shape as `/oritech energy`. The fluid is a greedy
        // `text`: the pin's `word` argument stops at a `:`, so a namespaced fluid
        // id cannot be one.
        event.commands.push(Command::op(
            "oritech fluid <pos:block_pos> <amount:integer> <fluid:text>",
            2,
        ));
        // A machine's *output* slots have no other route: the right click fills
        // an input slot only, and `ctl container` cannot see a mod block entity.
        // The item is a greedy `text` for the same `:` reason as the fluid.
        event.commands.push(Command::op(
            "oritech slot <pos:block_pos> <slot:integer> <count:integer> <item:text>",
            2,
        ));
        // Aiming the laser arm: upstream's designator item stores the clicked
        // position on the held stack and applies it to the arm it then clicks;
        // the harness sets the same saved aim directly (notes.md, slice 16).
        event.commands.push(Command::op(
            "oritech target <pos:block_pos> <target:block_pos>",
            2,
        ));
        // The Control Unit Addon's mode (and the slot the `slot` mode reads):
        // the addon's screen upstream, an op command here (no GUI).
        event.commands.push(Command::op(
            "oritech mode <pos:block_pos> <mode:word> [slot:integer]",
            2,
        ));
    }

    /// The command bodies. The dispatcher parses and resolves the arguments, so
    /// this only reads the machine and answers.
    fn run_mod_command(
        &self,
        host: &mut dyn ServerHost,
        event: &mut RunModCommandEvent<'_>,
    ) -> Flow {
        let literals: Vec<&str> = event.command.literals.iter().map(String::as_str).collect();
        let line = match literals.as_slice() {
            ["oritech", "info"] => {
                let Some(CommandArgumentValue::BlockPos(pos)) = event.command.argument("pos")
                else {
                    return Flow::Continue;
                };
                support::info_line(host, *pos)
                    .unwrap_or_else(|| format!("{pos:?} is not a mod block entity."))
            }
            ["oritech", "energy"] => {
                let (
                    Some(CommandArgumentValue::BlockPos(pos)),
                    Some(CommandArgumentValue::Integer(amount)),
                ) = (
                    event.command.argument("pos"),
                    event.command.argument("amount"),
                )
                else {
                    return Flow::Continue;
                };
                support::set_energy(host, *pos, *amount)
                    .unwrap_or_else(|| format!("{pos:?} is not an Oritech machine."))
            }
            ["oritech", "fluid"] => {
                let (
                    Some(CommandArgumentValue::BlockPos(pos)),
                    Some(CommandArgumentValue::Integer(amount)),
                    Some(CommandArgumentValue::String(fluid)),
                ) = (
                    event.command.argument("pos"),
                    event.command.argument("amount"),
                    event.command.argument("fluid"),
                )
                else {
                    return Flow::Continue;
                };
                support::set_fluid(host, *pos, fluid.trim(), *amount)
                    .unwrap_or_else(|| format!("{pos:?} has no Oritech fluid tank."))
            }
            ["oritech", "slot"] => {
                let (
                    Some(CommandArgumentValue::BlockPos(pos)),
                    Some(CommandArgumentValue::Integer(slot)),
                    Some(CommandArgumentValue::Integer(count)),
                    Some(CommandArgumentValue::String(item)),
                ) = (
                    event.command.argument("pos"),
                    event.command.argument("slot"),
                    event.command.argument("count"),
                    event.command.argument("item"),
                )
                else {
                    return Flow::Continue;
                };
                support::set_slot(host, *pos, *slot, *count, item.trim())
                    .unwrap_or_else(|| format!("{pos:?} has no Oritech container."))
            }
            ["oritech", "target"] => {
                let (
                    Some(CommandArgumentValue::BlockPos(pos)),
                    Some(CommandArgumentValue::BlockPos(target)),
                ) = (
                    event.command.argument("pos"),
                    event.command.argument("target"),
                )
                else {
                    return Flow::Continue;
                };
                support::set_target(host, *pos, *target)
                    .unwrap_or_else(|| format!("{pos:?} is not a laser arm."))
            }
            ["oritech", "mode"] => {
                let Some(CommandArgumentValue::BlockPos(pos)) = event.command.argument("pos")
                else {
                    return Flow::Continue;
                };
                let Some(CommandArgumentValue::String(mode)) = event.command.argument("mode")
                else {
                    return Flow::Continue;
                };
                let Some(mode) = crate::runtime::RedstoneMode::parse(mode.trim()) else {
                    let _ = host.commands().feedback(Text::literal(
                        "oritech mode: expected power, slot, progress, active or input.",
                    ));
                    return Flow::Cancel;
                };
                let slot = match event.command.argument("slot") {
                    Some(CommandArgumentValue::Integer(slot)) => Some(*slot),
                    _ => None,
                };
                support::set_addon_mode(host, *pos, mode, slot)
                    .unwrap_or_else(|| format!("{pos:?} is not an Oritech machine."))
            }
            _ => return Flow::Continue,
        };
        let _ = host.commands().feedback(Text::literal(line));
        Flow::Cancel
    }

    /// A right click on a machine inserts fuel or a recipe input, or reads its
    /// state with an empty hand; there is no GUI in slice 1 (`right_click_block`
    /// is the pre-block, cancellable route the retired bundle used).
    fn right_click_block(&self, host: HostSide<'_>, event: &mut RightClickBlockEvent<'_>) -> Flow {
        support::right_click(host, event)
    }

    /// A broken combi drops its stored tally on its own item, as upstream's
    /// `oritech:nbt_block_loot_function` does: the entity's saved `data` tag
    /// becomes the dropped stack's `oritech:addon_data` component, so the
    /// recovered stack places like the spliced one. A plain combi stored no
    /// tag and drops component-free.
    fn block_drops(&self, level: &dyn LevelHost, event: &mut BlockDropsEvent<'_>) -> Flow {
        support::carry_combi_loot(level, event);
        Flow::Continue
    }

    /// An entity's loot table reads an enchantment level: a hunter laser kill
    /// lends the Yield Addon's looting level, the way upstream's fake laser
    /// player carries a looting sword (`LaserArmBlockEntity.java:282-287`).
    /// The pin has no weapon parameter on a hurt, so the level is supplied
    /// where the table reads it.
    fn enchanted_entity_loot(
        &self,
        _host: &mut dyn ServerHost,
        event: &mut mod_api::EnchantedEntityLootEvent<'_>,
    ) {
        support::hunter_loot(event);
    }

    /// After a level's tick: the queued generator positions hand their FE to the
    /// pulverizers beside them. A ticked block entity is out of the world during
    /// its own tick, which is why this waits for here.
    fn level_tick_post(&self, host: HostSide<'_>, event: &mut LevelTickPostEvent) {
        let HostSide::Server(host) = host else {
            return;
        };
        support::on_level_tick_post(host, event.level);
    }

    /// A world opened or closed: the parsed recipe cache and the push queue
    /// belong to one world.
    fn world_lifecycle(&self, _host: &mut dyn ServerHost, _event: &mut WorldLifecycleEvent<'_>) {
        support::reset_world_state();
    }
}

/// The Basic Generator's block entity.
struct GeneratorPart;
/// The Pulverizer's block entity.
struct PulverizerPart;
/// The Powered Furnace's block entity.
struct FurnacePart;
/// The Industrial Chiller's block entity.
struct CoolerPart;
/// The Lava Generator's block entity.
struct LavaPart;
struct BioPart;
/// The Assembler's block entity.
struct AssemblerPart;
/// The Centrifuge's block entity.
struct CentrifugePart;
/// The Foundry's block entity.
struct FoundryPart;
/// The Fragment Forge's block entity.
struct GrinderPart;

/// The Atomic Forge's block entity: the charge-gated processing machine.
struct AtomicPart;
/// The Refinery's block entity: the nine-core fluid-output machine.
struct RefineryPart;
/// The Deep Drill's block entity: the 26-core node-drilling machine.
struct DeepDrillPart;
/// The Enderic Laser arm's block entity: the one-core aimed FE transmitter.
struct LaserArmPart;
/// The Target Designator item: its `useOn` stores a clicked position on the
/// stack and applies it to a clicked laser arm (slice 17).
struct DesignatorPart;
/// The Exo Chestplate item: its own inventory tick hands a worn pack's FE to
/// the other carried energy items (slice 58).
struct ExoChestplatePart;
/// The Combi Addon's block entity: it stores the spliced tally and never
/// ticks (`CombiAddonEntity`); the connected machine reads it each tick.
struct CombiPart;
/// The Addon Splicer's block entity: the four-core shrinker that spends a
/// full 50,000,000 FE buffer on a redstone rising edge (slice 23).
struct ShrinkerPart;
/// The Control Unit Addon's comparator source (slice 52): it answers the
/// strength its machine mirrored for this addon position.
struct RedstoneAddonPart;

#[mod_api::horizon_part]
impl BlockPart for CombiPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for CombiPart {
    /// `CombiAddonEntity`'s constructor state: an empty saved compound with
    /// no stored tally until a data-carrying stack places the block.
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }
}

#[mod_api::horizon_part]
impl BlockPart for ShrinkerPart {}

#[mod_api::horizon_part]
impl BlockPart for RedstoneAddonPart {
    /// `RedstoneAddonBlock.hasAnalogOutputSignal`: comparators ask this addon.
    fn has_analog_output(&self, _level: &dyn LevelHost, event: &mut mod_api::HasAnalogOutputEvent) {
        event.output = true;
    }

    /// `RedstoneAddonBlock.getAnalogOutputSignal` reads the addon block
    /// entity's `currentOutput`; this port's addon has none, so the machine's
    /// tick mirrors it and the Part reads the mirror.
    fn analog_output(&self, _level: &dyn LevelHost, event: &mut mod_api::AnalogOutputEvent) {
        event.output = support::analog_at(
            event.dimension.key().id(),
            [event.pos.x, event.pos.y, event.pos.z],
        );
    }

    /// `RedstoneAddonBlock.isSignalSource`: redstone dust beside the addon
    /// connects to it, as it does upstream.
    fn is_signal_source(&self, _level: &dyn LevelHost, event: &mut mod_api::IsSignalSourceEvent) {
        event.source = true;
    }
}

#[mod_api::horizon_part]
impl BlockEntityPart for ShrinkerPart {
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: the redstone rising-edge shrink — a full buffer,
    /// connected addons consumed, one combi stack out (`doShrink`).
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed = support::tick_shrinker(host, level, pos, &mut nbt, &mut event.entity.items);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

#[mod_api::horizon_part]
impl ItemPart for DesignatorPart {
    fn use_on(&self, host: HostSide<'_>, event: &mut UseOnEvent<'_>) -> Option<InteractionResult> {
        support::designator_use_on(host, event)
    }
}

#[mod_api::horizon_part]
impl ItemPart for ExoChestplatePart {
    fn inventory_tick(
        &self,
        host: &mut dyn ServerHost,
        event: &mut mod_api::InventoryTickEvent<'_>,
    ) {
        support::exo_distribute_tick(host, event);
    }
}

#[mod_api::horizon_part]
impl BlockPart for GeneratorPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for GeneratorPart {
    /// `EntityBlock.newBlockEntity`: an empty saved compound; the first tick
    /// fills it.
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    /// `EntityBlock.getTicker`: it ticks on the server.
    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: load one fuel item when upstream would, burn one tick
    /// for 32 FE, then queue the adjacent transfer.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed = support::tick_generator(host, level, pos, &mut nbt, &mut event.entity.items);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

#[mod_api::horizon_part]
impl BlockPart for PulverizerPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for PulverizerPart {
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: find the matching recipe, check the output room, and let
    /// the pure state machine spend FE and advance. A Control Unit Addon in the
    /// machine's slot with a signal on it holds the whole tick (upstream's
    /// `disabledViaRedstone`), which is why the tick can answer `Unchanged`.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed = support::tick_pulverizer(host, level, pos, &mut nbt, &mut event.entity.items);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

#[mod_api::horizon_part]
impl BlockPart for FurnacePart {}

#[mod_api::horizon_part]
impl BlockEntityPart for FurnacePart {
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: a machine whose core is gone is disassembled, an
    /// unassembled one does nothing, and an assembled one smelts one vanilla
    /// smelting recipe at twice a furnace's speed.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed = support::tick_furnace(host, level, pos, &mut nbt, &mut event.entity.items);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

#[mod_api::horizon_part]
impl BlockPart for CoolerPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for CoolerPart {
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: the furnace's assembly gate, then one cooler craft from
    /// the fluid in the tank, which the craft takes its millibuckets out of.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed = support::tick_cooler(host, level, pos, &mut nbt, &mut event.entity.items);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

#[mod_api::horizon_part]
impl BlockPart for LavaPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for LavaPart {
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: the multiblock gate, then one lava burn from the tank —
    /// 64 FE a tick into a 100,000 FE buffer that only gives energy out.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed = support::tick_lava_generator(host, level, pos, &mut nbt);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

#[mod_api::horizon_part]
impl BlockPart for BioPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for BioPart {
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: the multiblock gate, then one `oritech:bio_generator`
    /// burn from the input slot - 64 FE a tick into a 100,000 FE buffer that
    /// only gives energy out.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed =
            support::tick_bio_generator(host, level, pos, &mut nbt, &mut event.entity.items);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

#[mod_api::horizon_part]
impl BlockPart for AssemblerPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for AssemblerPart {
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: the three-core assembly gate, then one `oritech:assembler`
    /// craft from the four input slots into the one output.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed = support::tick_assembler(host, level, pos, &mut nbt, &mut event.entity.items);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

#[mod_api::horizon_part]
impl BlockPart for FoundryPart {}

#[mod_api::horizon_part]
impl BlockPart for CentrifugePart {}

#[mod_api::horizon_part]
impl BlockEntityPart for FoundryPart {
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: the three-core assembly gate, then one `oritech:foundry`
    /// alloy from the two input slots into the one output.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed = support::tick_foundry(host, level, pos, &mut nbt, &mut event.entity.items);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

#[mod_api::horizon_part]
impl BlockEntityPart for CentrifugePart {
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: the one-core assembly gate, then one `oritech:centrifuge`
    /// craft — or, with a Fluid Addon in a slot, the fluid table — from the one
    /// input slot into the two outputs.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed = support::tick_centrifuge(host, level, pos, &mut nbt, &mut event.entity.items);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

#[mod_api::horizon_part]
impl BlockPart for GrinderPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for GrinderPart {
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: the seven-core assembly gate, then one `oritech:grinder`
    /// craft from the one input into three outputs at 256 FE a tick.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed = support::tick_grinder(host, level, pos, &mut nbt, &mut event.entity.items);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

#[mod_api::horizon_part]
impl BlockPart for AtomicPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for AtomicPart {
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: the eight-core assembly gate, then the recipe-sized
    /// full-buffer charge gate. Nothing is consumed until the buffer is complete.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed = support::tick_atomic(host, level, pos, &mut nbt, &mut event.entity.items);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

#[mod_api::horizon_part]
impl BlockPart for RefineryPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for RefineryPart {
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: the nine-core assembly gate, then one
    /// `oritech:refinery` craft — the input tank drains and the output tanks
    /// fill from this tick's own saved compound (the capability refuses a
    /// ticking block entity, so the payload write is the surface).
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed = support::tick_refinery(host, level, pos, &mut nbt, &mut event.entity.items);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

#[mod_api::horizon_part]
impl BlockPart for DeepDrillPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for DeepDrillPart {
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: the 26-core assembly gate, then one step toward the
    /// targeted node block's output at 1,024 FE a step.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed = support::tick_deep_drill(host, level, pos, &mut nbt, &mut event.entity.items);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}

#[mod_api::horizon_part]
impl BlockPart for LaserArmPart {}

#[mod_api::horizon_part]
impl BlockEntityPart for LaserArmPart {
    fn block_entity(
        &self,
        _level: LevelSide,
        _event: &mut BlockEntityEvent<'_>,
    ) -> Option<Compound> {
        Some(Compound::new())
    }

    fn block_entity_ticks(&self, _host: &dyn Host, event: &mut BlockEntityTicksEvent<'_>) {
        event.ticks = true;
    }

    /// One server tick: the one-core assembly gate, then queue the firing
    /// (128 FE into the aimed machine) for `level_tick_post`, where the
    /// target's buffer can be written past its insert limit.
    fn block_entity_tick(&self, host: &mut dyn ServerHost, event: &mut BlockEntityTickEvent<'_>) {
        let Some(level) = support::in_place_level(host) else {
            return;
        };
        let pos = event.pos;
        let mut nbt = std::mem::take(&mut event.entity.nbt);
        let changed = support::tick_laser_arm(host, level, pos, &mut nbt, &mut event.entity.items);
        event.entity.nbt = nbt;
        if !changed {
            *event.reply = BlockEntityTickReply::Unchanged;
        }
    }
}
