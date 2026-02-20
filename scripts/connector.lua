local constants = require("scripts.constants")
local storage_lib = require("scripts.storage")

local M = {}
local set_linked_belt_side
local set_linked_pipe_side

local DEFAULT_OFFSETS = {
  {name = constants.ENERGY, x = 3, y = 0, direction = defines.direction.north},
  {name = constants.BELT_IN, x = -2, y = 0, direction = defines.direction.east},
  {name = constants.BELT_OUT, x = 2, y = 0, direction = defines.direction.west},
  {name = constants.SIGNAL_IN, x = 0, y = -2, direction = defines.direction.north},
  {name = constants.SIGNAL_OUT, x = 0, y = 2, direction = defines.direction.north},
  {name = constants.PIPE_IN, x = -4, y = 0, direction = defines.direction.east},
  {name = constants.PIPE_OUT, x = 4, y = 0, direction = defines.direction.west}
}

local function debug_log(message)
  if constants.DEBUG then
    log("[factorio-connector] " .. message)
  end
end

local function circuit_log(message)
  if constants.CIRCUIT_DEBUG then
    log("[factorio-connector][circuit][tick=" .. tostring(game and game.tick or 0) .. "] " .. message)
  end
end

local function summarize_signals(signals, limit)
  if not signals or #signals == 0 then
    return "[]"
  end

  local n = math.min(#signals, limit or 8)
  local parts = {}
  for i = 1, n do
    local s = signals[i]
    local sig = s and s.signal or nil
    local sig_type = sig and sig.type or "?"
    local sig_name = sig and sig.name or "?"
    local count = s and s.count or 0
    parts[#parts + 1] = sig_type .. ":" .. sig_name .. "=" .. tostring(count)
  end
  if #signals > n then
    parts[#parts + 1] = "..."
  end
  return "[" .. table.concat(parts, ", ") .. "]"
end

local function group_area(main)
  local p = main.position
  local h = constants.GROUP_HALF_SIZE
  return {{p.x - h, p.y - h}, {p.x + h, p.y + h}}
end

local function sort_by_unit_number(list)
  table.sort(list, function(a, b)
    return (a.unit_number or 0) < (b.unit_number or 0)
  end)
end

local function collect_group(main)
  local entities = main.surface.find_entities_filtered {area = group_area(main)}
  local group = {
    main = main,
    energy = {},
    belt_in = {},
    belt_out = {},
    signal_in = {},
    signal_out = {},
    pipe_in = {},
    pipe_out = {}
  }

  for _, e in ipairs(entities) do
    if e.valid then
      if e.name == constants.ENERGY then
        group.energy[#group.energy + 1] = e
      elseif e.name == constants.BELT_IN then
        group.belt_in[#group.belt_in + 1] = e
      elseif e.name == constants.BELT_OUT then
        group.belt_out[#group.belt_out + 1] = e
      elseif e.name == constants.SIGNAL_IN then
        group.signal_in[#group.signal_in + 1] = e
      elseif e.name == constants.SIGNAL_OUT then
        group.signal_out[#group.signal_out + 1] = e
      elseif e.name == constants.PIPE_IN then
        group.pipe_in[#group.pipe_in + 1] = e
      elseif e.name == constants.PIPE_OUT then
        group.pipe_out[#group.pipe_out + 1] = e
      end
    end
  end

  sort_by_unit_number(group.energy)
  sort_by_unit_number(group.belt_in)
  sort_by_unit_number(group.belt_out)
  sort_by_unit_number(group.signal_in)
  sort_by_unit_number(group.signal_out)
  sort_by_unit_number(group.pipe_in)
  sort_by_unit_number(group.pipe_out)
  return group
end

local function ensure_default_parts(main)
  for _, part in ipairs(DEFAULT_OFFSETS) do
    local pos = {x = main.position.x + part.x, y = main.position.y + part.y}
    local blocked = main.surface.find_entities_filtered {position = pos, radius = 0.2}
    if #blocked == 0 then
      local created = main.surface.create_entity {
        name = part.name,
        position = pos,
        direction = part.direction or defines.direction.east,
        force = main.force,
        create_build_effect_smoke = false
      }
      if created then
        if created.name == constants.BELT_IN then
          set_linked_belt_side(created, true)
        elseif created.name == constants.BELT_OUT then
          set_linked_belt_side(created, false)
        elseif created.name == constants.PIPE_IN then
          set_linked_pipe_side(created, true)
        elseif created.name == constants.PIPE_OUT then
          set_linked_pipe_side(created, false)
        end
      end
    end
  end
end

set_linked_belt_side = function(entity, is_input)
  if not (entity and entity.valid) then
    return
  end

  pcall(function()
    entity.direction = is_input and defines.direction.east or defines.direction.west
    entity.linked_belt_type = is_input and "input" or "output"
  end)
  pcall(function()
    if defines.linked_belt_type then
      entity.linked_belt_type = is_input and defines.linked_belt_type.input or defines.linked_belt_type.output
    end
  end)
end

set_linked_pipe_side = function(entity, is_input)
  if not (entity and entity.valid) then
    return
  end

  pcall(function()
    entity.direction = is_input and defines.direction.east or defines.direction.west
    entity.linked_pipe_type = is_input and "input" or "output"
  end)
  pcall(function()
    if defines.linked_pipe_type then
      entity.linked_pipe_type = is_input and defines.linked_pipe_type.input or defines.linked_pipe_type.output
    end
  end)
end

local function supports_linked_pipe(entity)
  if not (entity and entity.valid) then
    return false
  end

  local ok = pcall(function()
    local _ = entity.link_id
  end)
  return ok
end

local function clear_group_links(group)
  local all = {}
  for _, e in ipairs(group.belt_in) do
    all[#all + 1] = e
  end
  for _, e in ipairs(group.belt_out) do
    all[#all + 1] = e
  end
  for _, e in ipairs(group.pipe_in) do
    all[#all + 1] = e
  end
  for _, e in ipairs(group.pipe_out) do
    all[#all + 1] = e
  end

  for _, e in ipairs(all) do
    if e and e.valid then
      pcall(function()
        e.link_id = 0
      end)
      pcall(function()
        e.disconnect_linked_belts()
      end)
    end
  end
end

local function pair_linked_belts(out_group, in_group, base_link_id)
  local pairs_count = math.min(#out_group.belt_out, #in_group.belt_in)
  for i = 1, pairs_count do
    local out_belt = out_group.belt_out[i]
    local in_belt = in_group.belt_in[i]
    if out_belt and out_belt.valid and in_belt and in_belt.valid then
      pcall(function()
        out_belt.disconnect_linked_belts()
        in_belt.disconnect_linked_belts()
      end)
      set_linked_belt_side(out_belt, false)
      set_linked_belt_side(in_belt, true)
      pcall(function()
        out_belt.connect_linked_belts(in_belt)
      end)
      debug_log("belt pair " .. tostring(base_link_id + i) .. " " .. tostring(out_belt.unit_number) .. " -> " .. tostring(in_belt.unit_number))
    end
  end
end

local function pair_linked_pipes(out_group, in_group, base_link_id)
  local pairs_count = math.min(#out_group.pipe_out, #in_group.pipe_in)
  local linked_pairs = 0
  for i = 1, pairs_count do
    local out_pipe = out_group.pipe_out[i]
    local in_pipe = in_group.pipe_in[i]
    if out_pipe and out_pipe.valid and in_pipe and in_pipe.valid and supports_linked_pipe(out_pipe) and supports_linked_pipe(in_pipe) then
      set_linked_pipe_side(out_pipe, false)
      set_linked_pipe_side(in_pipe, true)
      local link_id = base_link_id + i
      pcall(function()
        out_pipe.link_id = link_id
        in_pipe.link_id = link_id
      end)
      linked_pairs = linked_pairs + 1
    end
  end
  return linked_pairs
end

local function get_wire_connector(entity, wire_connector_id)
  if not (entity and entity.valid) then
    return nil
  end

  local connector = nil
  pcall(function()
    connector = entity.get_wire_connector(wire_connector_id, true)
  end)
  return connector
end

local function connect_circuit_pair(a, b)
  if not (a and a.valid and b and b.valid) then
    return
  end

  local red_a = get_wire_connector(a, defines.wire_connector_id.circuit_red)
  local red_b = get_wire_connector(b, defines.wire_connector_id.circuit_red)
  if red_a and red_b then
    pcall(function()
      red_a.connect_to(red_b, false, defines.wire_origin.script)
    end)
  end

  local green_a = get_wire_connector(a, defines.wire_connector_id.circuit_green)
  local green_b = get_wire_connector(b, defines.wire_connector_id.circuit_green)
  if green_a and green_b then
    pcall(function()
      green_a.connect_to(green_b, false, defines.wire_origin.script)
    end)
  end
end

local function disconnect_circuit_pair(a, b)
  if not (a and a.valid and b and b.valid) then
    return
  end

  local red_a = get_wire_connector(a, defines.wire_connector_id.circuit_red)
  local red_b = get_wire_connector(b, defines.wire_connector_id.circuit_red)
  if red_a and red_b then
    pcall(function()
      red_a.disconnect_from(red_b, defines.wire_origin.script)
    end)
  end

  local green_a = get_wire_connector(a, defines.wire_connector_id.circuit_green)
  local green_b = get_wire_connector(b, defines.wire_connector_id.circuit_green)
  if green_a and green_b then
    pcall(function()
      green_a.disconnect_from(green_b, defines.wire_origin.script)
    end)
  end
end

local function connect_signal_groups(a_group, b_group)
  local count_ab = math.min(#a_group.signal_out, #b_group.signal_in)
  for i = 1, count_ab do
    connect_circuit_pair(a_group.signal_out[i], b_group.signal_in[i])
  end

  local count_ba = math.min(#b_group.signal_out, #a_group.signal_in)
  for i = 1, count_ba do
    connect_circuit_pair(b_group.signal_out[i], a_group.signal_in[i])
  end
end

local function disconnect_signal_groups(a_group, b_group)
  local count_ab = math.min(#a_group.signal_out, #b_group.signal_in)
  for i = 1, count_ab do
    disconnect_circuit_pair(a_group.signal_out[i], b_group.signal_in[i])
  end

  local count_ba = math.min(#b_group.signal_out, #a_group.signal_in)
  for i = 1, count_ba do
    disconnect_circuit_pair(b_group.signal_out[i], a_group.signal_in[i])
  end
end

local function transfer_fluids_script(out_group, in_group)
  if #out_group.pipe_out == 0 or #in_group.pipe_in == 0 then
    return
  end

  local in_index = 1
  for _, out_tank in ipairs(out_group.pipe_out) do
    local out_fluid = out_tank.fluidbox and out_tank.fluidbox[1] or nil
    if out_fluid and out_fluid.amount and out_fluid.amount > 0 then
      local target = in_group.pipe_in[in_index]
      if target and target.valid and target.fluidbox then
        local in_fluid = target.fluidbox[1]
        if (not in_fluid) or in_fluid.name == out_fluid.name then
          local move = math.min(out_fluid.amount, constants.FLUID_TRANSFER_PER_TICK)
          local removed = out_tank.remove_fluid {name = out_fluid.name, amount = move}
          if removed and removed > 0 then
            target.insert_fluid {name = out_fluid.name, amount = removed, temperature = out_fluid.temperature}
          end
        end
      end
      in_index = (in_index % #in_group.pipe_in) + 1
    end
  end
end

local function transfer_energy(group_a, group_b)
  if #group_a.energy == 0 or #group_b.energy == 0 then
    return
  end

  local a = group_a.energy[1]
  local b = group_b.energy[1]
  if not (a and a.valid and b and b.valid) then
    return
  end

  if (a.energy or 0) > (b.energy or 0) then
    local d = math.min((a.energy - b.energy) * 0.5, constants.ENERGY_TRANSFER_PER_TICK)
    a.energy = a.energy - d
    b.energy = b.energy + d
  else
    local d = math.min((b.energy - a.energy) * 0.5, constants.ENERGY_TRANSFER_PER_TICK)
    b.energy = b.energy - d
    a.energy = a.energy + d
  end
end

local function collect_network_signals(entity)
  local aggregated = {}
  local seen_networks = {}
  local seen_entities = {}

  local function add_signals(signals)
    if not signals then
      return
    end

    for _, s in ipairs(signals) do
      local signal = s and s.signal or nil
      local signal_type = signal and signal.type or nil
      local signal_name = signal and signal.name or nil
      local count = tonumber(s and s.count or 0)
      if signal_type and signal_name and count and count ~= 0 then
        local quality = signal.quality and tostring(signal.quality) or ""
        local key = tostring(signal_type) .. "|" .. tostring(signal_name) .. "|" .. quality
        local prev = aggregated[key]
        if prev then
          prev.count = prev.count + count
        else
          aggregated[key] = {signal = signal, count = count}
        end
      end
    end
  end

  local function add_network(network)
    if not network then
      return
    end
    local id = tostring(network.network_id or network)
    if seen_networks[id] then
      return
    end
    seen_networks[id] = true
    add_signals(network.signals)
  end

  local function add_entity_networks(candidate)
    if not (candidate and candidate.valid) then
      return
    end

    local key = tostring(candidate.unit_number or candidate.name or candidate)
    if seen_entities[key] then
      return
    end
    seen_entities[key] = true

    local merged_local = nil
    pcall(function()
      merged_local = candidate.get_merged_signals()
    end)
    add_signals(merged_local)

    local red = nil
    local green = nil
    pcall(function()
      red = candidate.get_circuit_network(defines.wire_type.red)
    end)
    pcall(function()
      green = candidate.get_circuit_network(defines.wire_type.green)
    end)
    add_network(red)
    add_network(green)
  end

  local cb = entity.get_control_behavior and entity.get_control_behavior() or nil
  local connector_ids = {}

  if defines.circuit_connector_id then
    if defines.circuit_connector_id.constant_combinator then
      connector_ids[#connector_ids + 1] = defines.circuit_connector_id.constant_combinator
    end
    if defines.circuit_connector_id.combinator_input then
      connector_ids[#connector_ids + 1] = defines.circuit_connector_id.combinator_input
    end
    if defines.circuit_connector_id.combinator_output then
      connector_ids[#connector_ids + 1] = defines.circuit_connector_id.combinator_output
    end
  end

  local merged = nil
  pcall(function()
    merged = entity.get_merged_signals()
  end)
  add_signals(merged)

  for _, connector_id in ipairs(connector_ids) do
    local local_merged = nil
    pcall(function()
      local_merged = entity.get_merged_signals(connector_id)
    end)
    add_signals(local_merged)

    local red_entity = nil
    local green_entity = nil
    pcall(function()
      red_entity = entity.get_circuit_network(defines.wire_type.red, connector_id)
    end)
    pcall(function()
      green_entity = entity.get_circuit_network(defines.wire_type.green, connector_id)
    end)
    add_network(red_entity)
    add_network(green_entity)

    if cb then
      local red_cb = nil
      local green_cb = nil
      pcall(function()
        red_cb = cb.get_circuit_network(defines.wire_type.red, connector_id)
      end)
      pcall(function()
        green_cb = cb.get_circuit_network(defines.wire_type.green, connector_id)
      end)
      add_network(red_cb)
      add_network(green_cb)
    end
  end

  do
    local red_entity = nil
    local green_entity = nil
    pcall(function()
      red_entity = entity.get_circuit_network(defines.wire_type.red)
    end)
    pcall(function()
      green_entity = entity.get_circuit_network(defines.wire_type.green)
    end)
    add_network(red_entity)
    add_network(green_entity)

    if cb then
      local red_cb = nil
      local green_cb = nil
      pcall(function()
        red_cb = cb.get_circuit_network(defines.wire_type.red)
      end)
      pcall(function()
        green_cb = cb.get_circuit_network(defines.wire_type.green)
      end)
      add_network(red_cb)
      add_network(green_cb)
    end
  end

  -- One-hop fallback: some entities do not expose full network on their own connector API.
  pcall(function()
    local connected = entity.circuit_connected_entities
    local function walk(value)
      if type(value) ~= "table" then
        return
      end
      for _, v in pairs(value) do
        if type(v) == "table" then
          if v.valid ~= nil then
            add_entity_networks(v)
          else
            walk(v)
          end
        end
      end
    end
    walk(connected)
  end)

  local out = {}
  for _, v in pairs(aggregated) do
    out[#out + 1] = v
  end

  table.sort(out, function(a, b)
    if a.signal.type ~= b.signal.type then
      return a.signal.type < b.signal.type
    end
    return a.signal.name < b.signal.name
  end)

  circuit_log(
    "read entity="
      .. tostring(entity and entity.unit_number or "?")
      .. " name="
      .. tostring(entity and entity.name or "?")
      .. " count="
      .. tostring(#out)
      .. " signals="
      .. summarize_signals(out, 10)
  )

  return out
end

local function collect_combinator_config_signals(entity)
  local out = {}
  local cb = entity and entity.get_control_behavior and entity.get_control_behavior() or nil
  if not cb then
    return out
  end

  local function add_signal(signal, count)
    if not (signal and signal.type and signal.name) then
      return
    end
    local n = tonumber(count or 0)
    if not n or n == 0 then
      return
    end
    out[#out + 1] = {signal = signal, count = n}
  end

  local ok_parameters, parameters = pcall(function()
    return cb.parameters
  end)
  if ok_parameters and parameters and parameters.parameters then
    for _, p in ipairs(parameters.parameters) do
      add_signal(p and p.signal or nil, p and p.count or 0)
    end
  end

  if #out == 0 then
    pcall(function()
      local sections = cb.sections
      if sections then
        for _, section in pairs(sections) do
          if section and section.filters then
            for _, f in pairs(section.filters) do
              local count = nil
              if f then
                count = f.count
                if count == nil then
                  count = f.min
                end
              end
              add_signal(f and f.value or nil, count or 0)
            end
          end
        end
      end
    end)
  end

  circuit_log(
    "read config entity="
      .. tostring(entity and entity.unit_number or "?")
      .. " name="
      .. tostring(entity and entity.name or "?")
      .. " count="
      .. tostring(#out)
      .. " signals="
      .. summarize_signals(out, 10)
  )

  return out
end

local function write_constant_combinator(entity, signals)
  circuit_log(
    "write target="
      .. tostring(entity and entity.unit_number or "?")
      .. " name="
      .. tostring(entity and entity.name or "?")
      .. " count="
      .. tostring(signals and #signals or 0)
      .. " signals="
      .. summarize_signals(signals, 10)
  )

  pcall(function()
    local cb = entity.get_or_create_control_behavior and entity.get_or_create_control_behavior() or entity.get_control_behavior()
    if not cb then
      circuit_log("write skipped: no control behavior for " .. tostring(entity and entity.unit_number or "?"))
      return
    end

    local parameters = {}
    local filters = {}
    for i, s in ipairs(signals) do
      parameters[i] = {index = i, signal = s.signal, count = s.count}
      filters[i] = {index = i, value = s.signal, count = s.count, min = s.count, max = s.count}
    end

    local write_mode = "none"

    local ok_parameters = pcall(function()
      cb.enabled = true
    end)
    ok_parameters = pcall(function()
      cb.parameters = {parameters = parameters}
    end) or ok_parameters
    if ok_parameters then
      write_mode = "parameters"
    end

    local ok_sections = pcall(function()
      local sections = cb.sections
      if sections and sections[1] then
        sections[1].filters = filters
      end
    end)
    if ok_sections then
      write_mode = (write_mode == "none") and "sections" or (write_mode .. "+sections")
    end

    local ok_set_signal = pcall(function()
      if cb.set_signal then
        for i = 1, 200 do
          cb.set_signal(i, nil)
        end
        for i, s in ipairs(signals) do
          cb.set_signal(i, {signal = s.signal, count = s.count})
        end
      end
    end)
    if ok_set_signal then
      write_mode = (write_mode == "none") and "set_signal" or (write_mode .. "+set_signal")
    end

    local readback = collect_combinator_config_signals(entity)
    circuit_log(
      "write applied mode="
        .. write_mode
        .. " target="
        .. tostring(entity and entity.unit_number or "?")
        .. " readback_count="
        .. tostring(#readback)
        .. " readback="
        .. summarize_signals(readback, 10)
    )
  end)
end

local function transfer_signals_from_network(source_group, destination_group)
  if (#source_group.signal_in == 0 and #source_group.signal_out == 0) or #destination_group.signal_out == 0 then
    return
  end

  local source_entity = nil
  local signals = {}

  for _, candidate in ipairs(source_group.signal_in) do
    if candidate and candidate.valid then
      local s = collect_network_signals(candidate)
      if #s > 0 then
        source_entity = candidate
        signals = s
        break
      end
      if not source_entity then
        source_entity = candidate
      end
    end
  end

  if #signals == 0 then
    for _, candidate in ipairs(source_group.signal_out) do
      if candidate and candidate.valid then
        local s = collect_network_signals(candidate)
        if #s > 0 then
          source_entity = candidate
          signals = s
          break
        end
        if not source_entity then
          source_entity = candidate
        end
      end
    end
  end

  if not (source_entity and source_entity.valid) then
    circuit_log("transfer skipped: no valid source signal entity")
    return
  end

  circuit_log(
    "transfer src_main="
      .. tostring(source_group.main and source_group.main.unit_number or "?")
      .. " src_signal="
      .. tostring(source_entity.unit_number or "?")
      .. " dst_main="
      .. tostring(destination_group.main and destination_group.main.unit_number or "?")
      .. " dst_out_count="
      .. tostring(#destination_group.signal_out)
      .. " signal_count="
      .. tostring(#signals)
  )
  for _, out_signal in ipairs(destination_group.signal_out) do
    write_constant_combinator(out_signal, signals)
  end
end

local function make_base_link_id(a_unit, b_unit)
  local lo = math.min(a_unit, b_unit)
  local hi = math.max(a_unit, b_unit)
  return ((lo * 65537 + hi * 257) % 2147483000) + 1
end

local function resolve_main_by_unit(unit_number)
  local g = storage_lib.get()
  local entry = g.main_index[unit_number]
  if not entry then
    return nil
  end

  local surface = game.surfaces[entry.surface_index]
  if not surface then
    return nil
  end

  local mains = surface.find_entities_filtered {name = constants.MAIN}
  for _, main in ipairs(mains) do
    if main.valid and main.unit_number == unit_number then
      return main
    end
  end

  g.main_index[unit_number] = nil
  return nil
end

local function unlink_pair(g, a_unit, b_unit)
  local a_main = resolve_main_by_unit(a_unit)
  local b_main = resolve_main_by_unit(b_unit)

  local a_group = a_main and collect_group(a_main) or nil
  local b_group = b_main and collect_group(b_main) or nil
  if a_group and b_group then
    disconnect_signal_groups(a_group, b_group)
  end

  if a_group then
    clear_group_links(a_group)
  end
  if b_group then
    clear_group_links(b_group)
  end

  g.links[a_unit] = nil
  g.links[b_unit] = nil
end

local function disconnect_unit(unit_number)
  local g = storage_lib.get()
  local peer = g.links[unit_number]
  if not peer then
    return false, "Connector is not linked."
  end

  unlink_pair(g, unit_number, peer)
  return true, "Connector link removed."
end

local function connect_units(a_unit, b_unit)
  local g = storage_lib.get()

  if a_unit == b_unit then
    return false, "Connector units must be different."
  end

  local a_main = resolve_main_by_unit(a_unit)
  local b_main = resolve_main_by_unit(b_unit)
  if not (a_main and b_main) then
    return false, "One or both connector main entities were not found."
  end

  if not (a_main.force and b_main.force and a_main.force.index == b_main.force.index) then
    return false, "Connector forces must match."
  end

  if g.links[a_unit] then
    unlink_pair(g, a_unit, g.links[a_unit])
  end
  if g.links[b_unit] then
    unlink_pair(g, b_unit, g.links[b_unit])
  end

  g.links[a_unit] = b_unit
  g.links[b_unit] = a_unit
  return true, "Connectors linked."
end

local function transfer_between_linked(a_unit, b_unit)
  local g = storage_lib.get()
  local a_main = resolve_main_by_unit(a_unit)
  local b_main = resolve_main_by_unit(b_unit)
  if not (a_main and b_main and a_main.valid and b_main.valid) then
    unlink_pair(g, a_unit, b_unit)
    return
  end

  local a_group = collect_group(a_main)
  local b_group = collect_group(b_main)

  local base_id = make_base_link_id(a_unit, b_unit)
  pair_linked_belts(a_group, b_group, base_id)
  pair_linked_belts(b_group, a_group, base_id + 50)

  local linked_ab = pair_linked_pipes(a_group, b_group, base_id + 100)
  local linked_ba = pair_linked_pipes(b_group, a_group, base_id + 150)
  if linked_ab == 0 and linked_ba == 0 then
    transfer_fluids_script(a_group, b_group)
    transfer_fluids_script(b_group, a_group)
  end

  transfer_energy(a_group, b_group)
  connect_signal_groups(a_group, b_group)
end

function M.rebuild_main_index()
  local g = storage_lib.get()
  g.main_index = {}

  for _, surface in pairs(game.surfaces) do
    local belt_in = surface.find_entities_filtered {name = constants.BELT_IN}
    for _, e in ipairs(belt_in) do
      if e.valid then
        set_linked_belt_side(e, true)
      end
    end

    local belt_out = surface.find_entities_filtered {name = constants.BELT_OUT}
    for _, e in ipairs(belt_out) do
      if e.valid then
        set_linked_belt_side(e, false)
      end
    end

    local pipe_in = surface.find_entities_filtered {name = constants.PIPE_IN}
    for _, e in ipairs(pipe_in) do
      if e.valid then
        set_linked_pipe_side(e, true)
      end
    end

    local pipe_out = surface.find_entities_filtered {name = constants.PIPE_OUT}
    for _, e in ipairs(pipe_out) do
      if e.valid then
        set_linked_pipe_side(e, false)
      end
    end

    local mains = surface.find_entities_filtered {name = constants.MAIN}
    for _, main in ipairs(mains) do
      if main.valid and main.unit_number then
        g.main_index[main.unit_number] = {surface_index = surface.index}
      end
    end
  end
end

function M.on_built(entity)
  if not (entity and entity.valid) then
    return
  end

  if entity.name == constants.BELT_IN then
    set_linked_belt_side(entity, true)
    return
  end
  if entity.name == constants.BELT_OUT then
    set_linked_belt_side(entity, false)
    return
  end
  if entity.name == constants.PIPE_IN then
    set_linked_pipe_side(entity, true)
    return
  end
  if entity.name == constants.PIPE_OUT then
    set_linked_pipe_side(entity, false)
    return
  end

  if not (entity.name == constants.MAIN and entity.unit_number) then
    return
  end

  local g = storage_lib.get()
  g.main_index[entity.unit_number] = {surface_index = entity.surface.index}
  ensure_default_parts(entity)
end

function M.on_removed(entity)
  if not (entity and entity.valid and entity.name == constants.MAIN and entity.unit_number) then
    return
  end

  local g = storage_lib.get()
  if g.links[entity.unit_number] then
    unlink_pair(g, entity.unit_number, g.links[entity.unit_number])
  end
  g.main_index[entity.unit_number] = nil
end

function M.on_tick(event)
  if (event.tick % constants.TRANSFER_INTERVAL) ~= 0 then
    return
  end

  local g = storage_lib.get()
  local processed = {}
  for a_unit, b_unit in pairs(g.links) do
    if (not processed[a_unit]) and (not processed[b_unit]) then
      processed[a_unit] = true
      processed[b_unit] = true
      transfer_between_linked(a_unit, b_unit)
    end
  end
end

function M.connect_by_units(a_unit, b_unit)
  local a = tonumber(a_unit)
  local b = tonumber(b_unit)
  if (not a) or (not b) then
    return false, "Connector unit numbers must be numeric."
  end
  return connect_units(a, b)
end

function M.disconnect_by_unit(unit_number)
  local unit = tonumber(unit_number)
  if not unit then
    return false, "Connector unit number must be numeric."
  end
  return disconnect_unit(unit)
end

function M.disconnect_pair(a_unit, b_unit)
  local a = tonumber(a_unit)
  local b = tonumber(b_unit)
  if (not a) or (not b) then
    return false, "Connector unit numbers must be numeric."
  end

  local g = storage_lib.get()
  if g.links[a] ~= b or g.links[b] ~= a then
    return false, "Connector pair is not linked."
  end

  unlink_pair(g, a, b)
  return true, "Connector pair removed."
end

function M.get_peer(unit_number)
  local g = storage_lib.get()
  local unit = tonumber(unit_number)
  if not unit then
    return nil
  end
  return g.links[unit]
end

function M.list_pairs()
  local g = storage_lib.get()
  local out = {}
  local processed = {}

  for a_unit, b_unit in pairs(g.links) do
    if not processed[a_unit] and not processed[b_unit] then
      out[#out + 1] = {a = a_unit, b = b_unit}
      processed[a_unit] = true
      processed[b_unit] = true
    end
  end

  return out
end

function M.get_all_connections()
  return M.list_pairs()
end

function M.find_main_by_unit(unit_number)
  local unit = tonumber(unit_number)
  if not unit then
    return nil
  end
  return resolve_main_by_unit(unit)
end

function M.get_connector_group(main_entity)
  if not (main_entity and main_entity.valid and main_entity.name == constants.MAIN) then
    return nil
  end
  return collect_group(main_entity)
end

function M.get_connectors(surface, x, y, radius)
  if not surface then
    return {}
  end

  local filters = {name = constants.MAIN}
  if x and y and radius then
    filters.position = {x = x, y = y}
    filters.radius = radius
  end

  local mains = surface.find_entities_filtered(filters)
  sort_by_unit_number(mains)

  local g = storage_lib.get()
  local out = {}
  for _, main in ipairs(mains) do
    if main.valid and main.unit_number then
      out[#out + 1] = {
        unit_number = main.unit_number,
        surface = main.surface.name,
        force = main.force and main.force.name or nil,
        position = {x = main.position.x, y = main.position.y},
        other_connector = g.links[main.unit_number]
      }
    end
  end
  return out
end

function M.get_other_connector(unit_number)
  local unit = tonumber(unit_number)
  if not unit then
    return nil
  end
  return M.get_peer(unit)
end

function M.add_connection(unit_a, unit_b)
  return M.connect_by_units(unit_a, unit_b)
end

function M.remove_connection(unit_a, unit_b)
  if unit_b ~= nil then
    return M.disconnect_pair(unit_a, unit_b)
  end
  return M.disconnect_by_unit(unit_a)
end

function M.connect_nearest_for_player(player)
  if not (player and player.valid and player.character) then
    return false, "Player is not valid."
  end

  local mains = player.surface.find_entities_filtered {
    name = constants.MAIN,
    position = player.position,
    radius = constants.NEAREST_CONNECT_RADIUS
  }
  if #mains < 2 then
    return false, "Need at least 2 connector mains nearby."
  end

  table.sort(mains, function(a, b)
    local dax = a.position.x - player.position.x
    local day = a.position.y - player.position.y
    local dbx = b.position.x - player.position.x
    local dby = b.position.y - player.position.y
    local da = (dax * dax) + (day * day)
    local db = (dbx * dbx) + (dby * dby)
    return da < db
  end)

  return connect_units(mains[1].unit_number, mains[2].unit_number)
end

return M
