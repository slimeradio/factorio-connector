local INPUT_TINT = {r = 1.0, g = 0.25, b = 0.25, a = 1.0}
local OUTPUT_TINT = {r = 0.2, g = 1.0, b = 0.35, a = 1.0}

local function tint_sprites_recursive(node, tint)
  if type(node) ~= "table" then
    return
  end

  if node.filename or node.filenames or node.stripes then
    node.tint = tint
  end

  for _, v in pairs(node) do
    if type(v) == "table" then
      tint_sprites_recursive(v, tint)
    end
  end
end

local function tint_entity(entity, tint)
  if not entity then
    return
  end

  tint_sprites_recursive(entity.picture, tint)
  tint_sprites_recursive(entity.pictures, tint)
  tint_sprites_recursive(entity.animation, tint)
  tint_sprites_recursive(entity.animations, tint)
  tint_sprites_recursive(entity.structure, tint)
  tint_sprites_recursive(entity.sprites, tint)
  tint_sprites_recursive(entity.belt_animation_set, tint)
  tint_sprites_recursive(entity.ending_top, tint)
  tint_sprites_recursive(entity.ending_bottom, tint)
end

local connector_main = table.deepcopy(data.raw.container["steel-chest"])
connector_main.name = "factorio-connector-main"
connector_main.icon = "__base__/graphics/icons/steel-chest.png"
connector_main.minable = {mining_time = 0.2, result = "factorio-connector-main"}
connector_main.inventory_size = 1

local connector_energy = table.deepcopy(data.raw["electric-energy-interface"] and data.raw["electric-energy-interface"]["electric-energy-interface"] or data.raw.accumulator.accumulator)
connector_energy.name = "factorio-connector-energy-interface"
connector_energy.icon = "__base__/graphics/icons/accumulator.png"
connector_energy.minable = {mining_time = 0.2, result = "factorio-connector-energy-interface"}
connector_energy.energy_source = {
  type = "electric",
  usage_priority = "tertiary",
  input_flow_limit = "200MW",
  output_flow_limit = "200MW",
  buffer_capacity = "500MJ"
}

local connector_belt_in = table.deepcopy(data.raw["linked-belt"]["linked-belt"])
connector_belt_in.name = "factorio-connector-linked-belt-in"
connector_belt_in.icon = "__base__/graphics/icons/transport-belt.png"
connector_belt_in.minable = {mining_time = 0.2, result = "factorio-connector-linked-belt-in"}
tint_entity(connector_belt_in, INPUT_TINT)

local connector_belt_out = table.deepcopy(data.raw["linked-belt"]["linked-belt"])
connector_belt_out.name = "factorio-connector-linked-belt-out"
connector_belt_out.icon = "__base__/graphics/icons/fast-transport-belt.png"
connector_belt_out.minable = {mining_time = 0.2, result = "factorio-connector-linked-belt-out"}
tint_entity(connector_belt_out, OUTPUT_TINT)

local connector_signal_in = table.deepcopy(data.raw["constant-combinator"]["constant-combinator"])
connector_signal_in.name = "factorio-connector-signal-in"
connector_signal_in.icon = "__base__/graphics/icons/constant-combinator.png"
connector_signal_in.minable = {mining_time = 0.2, result = "factorio-connector-signal-in"}
tint_entity(connector_signal_in, INPUT_TINT)

local connector_signal_out = table.deepcopy(data.raw["constant-combinator"]["constant-combinator"])
connector_signal_out.name = "factorio-connector-signal-out"
connector_signal_out.icon = "__base__/graphics/icons/constant-combinator.png"
connector_signal_out.minable = {mining_time = 0.2, result = "factorio-connector-signal-out"}
tint_entity(connector_signal_out, OUTPUT_TINT)

local connector_pipe_in
local connector_pipe_out
if data.raw["linked-pipe"] and data.raw["linked-pipe"]["linked-pipe"] then
  connector_pipe_in = table.deepcopy(data.raw["linked-pipe"]["linked-pipe"])
  connector_pipe_out = table.deepcopy(data.raw["linked-pipe"]["linked-pipe"])
elseif data.raw["pipe-to-ground"] and data.raw["pipe-to-ground"]["pipe-to-ground"] then
  connector_pipe_in = table.deepcopy(data.raw["pipe-to-ground"]["pipe-to-ground"])
  connector_pipe_out = table.deepcopy(data.raw["pipe-to-ground"]["pipe-to-ground"])
else
  connector_pipe_in = table.deepcopy(data.raw["pipe"]["pipe"])
  connector_pipe_out = table.deepcopy(data.raw["pipe"]["pipe"])
end

connector_pipe_in.name = "factorio-connector-pipe-in"
connector_pipe_in.icon = "__base__/graphics/icons/pipe.png"
connector_pipe_in.minable = {mining_time = 0.2, result = "factorio-connector-pipe-in"}

connector_pipe_out.name = "factorio-connector-pipe-out"
connector_pipe_out.icon = "__base__/graphics/icons/pipe.png"
connector_pipe_out.minable = {mining_time = 0.2, result = "factorio-connector-pipe-out"}

if data.raw["pipe-to-ground"] and data.raw["pipe-to-ground"]["pipe-to-ground"] then
  local pipe_to_ground = data.raw["pipe-to-ground"]["pipe-to-ground"]

  connector_pipe_in.collision_box = table.deepcopy(pipe_to_ground.collision_box)
  connector_pipe_in.selection_box = table.deepcopy(pipe_to_ground.selection_box)
  connector_pipe_in.fluid_box = table.deepcopy(pipe_to_ground.fluid_box)
  connector_pipe_in.pictures = table.deepcopy(pipe_to_ground.pictures)
  connector_pipe_in.corpse = pipe_to_ground.corpse
  connector_pipe_in.fast_replaceable_group = pipe_to_ground.fast_replaceable_group

  connector_pipe_out.collision_box = table.deepcopy(pipe_to_ground.collision_box)
  connector_pipe_out.selection_box = table.deepcopy(pipe_to_ground.selection_box)
  connector_pipe_out.fluid_box = table.deepcopy(pipe_to_ground.fluid_box)
  connector_pipe_out.pictures = table.deepcopy(pipe_to_ground.pictures)
  connector_pipe_out.corpse = pipe_to_ground.corpse
  connector_pipe_out.fast_replaceable_group = pipe_to_ground.fast_replaceable_group

  if connector_pipe_in.fluid_box and connector_pipe_in.fluid_box.pipe_connections then
    connector_pipe_in.fluid_box.pipe_connections = {connector_pipe_in.fluid_box.pipe_connections[1]}
  end
  if connector_pipe_out.fluid_box and connector_pipe_out.fluid_box.pipe_connections then
    connector_pipe_out.fluid_box.pipe_connections = {connector_pipe_out.fluid_box.pipe_connections[1]}
  end
end

tint_entity(connector_pipe_in, INPUT_TINT)
tint_entity(connector_pipe_out, OUTPUT_TINT)

data:extend({
  connector_main,
  connector_energy,
  connector_belt_in,
  connector_belt_out,
  connector_signal_in,
  connector_signal_out,
  connector_pipe_in,
  connector_pipe_out
})
