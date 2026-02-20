local constants = require("scripts.constants")
local storage_lib = require("scripts.storage")
local connectors = require("scripts.connector")

local M = {}

local PART_DEFS = {
  {field = "main", label = "main", color = {r = 1, g = 1, b = 1, a = 0.9}},
  {field = "energy", label = "energy", color = {r = 0.8, g = 0.9, b = 1, a = 0.9}},
  {field = "belt_in", label = "belt-in", color = {r = 1, g = 0.25, b = 0.25, a = 0.95}},
  {field = "belt_out", label = "belt-out", color = {r = 0.2, g = 1, b = 0.35, a = 0.95}},
  {field = "signal_in", label = "signal-in", color = {r = 1, g = 0.25, b = 0.25, a = 0.95}},
  {field = "signal_out", label = "signal-out", color = {r = 0.2, g = 1, b = 0.35, a = 0.95}},
  {field = "pipe_in", label = "pipe-in", color = {r = 1, g = 0.25, b = 0.25, a = 0.95}},
  {field = "pipe_out", label = "pipe-out", color = {r = 0.2, g = 1, b = 0.35, a = 0.95}}
}

local function clear_player(player_index)
  local g = storage_lib.get()
  local state = g.hover_visuals[player_index]
  if not state then
    return
  end

  local function safe_destroy(ref)
    if not ref then
      return
    end

    local t = type(ref)
    if t == "number" then
      pcall(function()
        rendering.destroy(ref)
      end)
      return
    end

    if t == "userdata" then
      pcall(function()
        if ref.valid then
          ref.destroy()
        else
          ref.destroy()
        end
      end)
      pcall(function()
        rendering.destroy(ref)
      end)
      return
    end

    pcall(function()
      rendering.destroy(ref)
    end)
  end

  if state.ids then
    for _, ref in ipairs(state.ids) do
      safe_destroy(ref)
    end
  end

  g.hover_visuals[player_index] = nil
end

local function add_visual(ids, spec)
  local id = rendering.draw_circle(spec)
  if id then
    ids[#ids + 1] = id
  end
end

local function add_label(ids, spec)
  local id = rendering.draw_text(spec)
  if id then
    ids[#ids + 1] = id
  end
end

local function add_line(ids, spec)
  local id = rendering.draw_line(spec)
  if id then
    ids[#ids + 1] = id
  end
end

local function draw_entity_visual(ids, player_index, entity, text, color)
  add_visual(ids, {
    color = color,
    width = 2,
    filled = false,
    radius = 0.6,
    target = entity,
    surface = entity.surface,
    players = {player_index}
  })

  add_label(ids, {
    text = text,
    surface = entity.surface,
    target = {entity = entity, offset = {0, -1.35}},
    color = color,
    scale = 0.95,
    alignment = "center",
    vertical_alignment = "middle",
    players = {player_index}
  })
end

local function draw_group_for_player(player, main)
  local group = connectors.get_connector_group(main)
  if not group then
    return
  end

  local ids = {}
  local player_index = player.index

  for _, def in ipairs(PART_DEFS) do
    if def.field == "main" then
      if group.main and group.main.valid then
        draw_entity_visual(ids, player_index, group.main, "main-1", def.color)
      end
    else
      local list = group[def.field]
      if list then
        for i, entity in ipairs(list) do
          if entity and entity.valid then
            draw_entity_visual(ids, player_index, entity, def.label .. "-" .. tostring(i), def.color)
          end
        end
      end
    end
  end

  local other_unit = connectors.get_other_connector(main.unit_number)
  local other_main = other_unit and connectors.find_main_by_unit(other_unit) or nil
  if other_main and other_main.valid and other_main.surface.index == main.surface.index then
    draw_entity_visual(ids, player_index, other_main, "connected-main-" .. tostring(other_unit), {r = 1, g = 0.9, b = 0.25, a = 0.95})
    add_line(ids, {
      color = {r = 1, g = 0.9, b = 0.25, a = 0.8},
      width = 2,
      from = main,
      to = other_main,
      surface = main.surface,
      players = {player_index}
    })
  end

  local g = storage_lib.get()
  g.hover_visuals[player_index] = {
    ids = ids,
    main_unit = main.unit_number
  }
end

function M.on_selected_entity_changed(event)
  local player = game.get_player(event.player_index)
  if not (player and player.valid) then
    return
  end

  local selected = player.selected
  if not (selected and selected.valid and selected.name == constants.MAIN and selected.unit_number) then
    clear_player(player.index)
    return
  end

  local g = storage_lib.get()
  local current = g.hover_visuals[player.index]
  if current and current.main_unit == selected.unit_number then
    return
  end

  clear_player(player.index)
  draw_group_for_player(player, selected)
end

function M.on_player_left(event)
  clear_player(event.player_index)
end

function M.on_tick()
  local g = storage_lib.get()
  for player_index, state in pairs(g.hover_visuals) do
    local player = game.get_player(player_index)
    local selected = player and player.valid and player.selected or nil
    if not (selected and selected.valid and selected.name == constants.MAIN and selected.unit_number == state.main_unit) then
      clear_player(player_index)
    end
  end
end

function M.on_entity_removed(entity)
  if not entity then
    return
  end

  local ok, is_main, unit_number = pcall(function()
    return entity.name == constants.MAIN, entity.unit_number
  end)
  if (not ok) or (not is_main) or (not unit_number) then
    return
  end

  local g = storage_lib.get()
  for player_index, state in pairs(g.hover_visuals) do
    if state and state.main_unit == unit_number then
      clear_player(player_index)
    end
  end
end

function M.clear_all()
  local g = storage_lib.get()
  for player_index, _ in pairs(g.hover_visuals) do
    clear_player(player_index)
  end
end

return M
