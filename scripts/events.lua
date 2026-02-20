local storage_lib = require("scripts.storage")
local connectors = require("scripts.connector")
local api = require("scripts.api")
local highlight = require("scripts.highlight")

api.register_remote_interface()

local function on_init_like()
  storage_lib.init_global()
  connectors.rebuild_main_index()
  api.register_remote_interface()
end

local function on_built_entity(entity)
  connectors.on_built(entity)
end

local function on_removed_entity(entity)
  highlight.on_entity_removed(entity)
  connectors.on_removed(entity)
end

local function connect_command(event)
  local player = game.get_player(event.player_index)
  if not player then
    return
  end

  local p = event.parameter
  local ok, message
  if p and p ~= "" then
    local a, b = string.match(p, "^(%d+)%s+(%d+)$")
    if not (a and b) then
      player.print("Usage: /fc-connect <unitA> <unitB>")
      return
    end
    ok, message = connectors.connect_by_units(a, b)
  else
    ok, message = connectors.connect_nearest_for_player(player)
  end

  if ok then
    player.print("[factorio-connector] " .. message)
  else
    player.print("[factorio-connector] Error: " .. message)
  end
end

local function on_tick(event)
  connectors.on_tick(event)
  highlight.on_tick()
end

script.on_init(on_init_like)
script.on_configuration_changed(on_init_like)

script.on_event(defines.events.on_built_entity, function(event)
  on_built_entity(event.entity)
end)

script.on_event(defines.events.on_robot_built_entity, function(event)
  on_built_entity(event.entity)
end)

script.on_event(defines.events.script_raised_built, function(event)
  on_built_entity(event.entity)
end)

script.on_event(defines.events.script_raised_revive, function(event)
  on_built_entity(event.entity)
end)

script.on_event(defines.events.on_entity_died, function(event)
  on_removed_entity(event.entity)
end)

script.on_event(defines.events.on_pre_player_mined_item, function(event)
  on_removed_entity(event.entity)
end)

script.on_event(defines.events.on_robot_pre_mined, function(event)
  on_removed_entity(event.entity)
end)

script.on_event(defines.events.script_raised_destroy, function(event)
  on_removed_entity(event.entity)
end)

script.on_event(defines.events.on_selected_entity_changed, highlight.on_selected_entity_changed)
script.on_event(defines.events.on_player_left_game, highlight.on_player_left)
script.on_event(defines.events.on_tick, on_tick)

commands.add_command("fc-connect", "Connect two connector mains. Usage: /fc-connect <unitA> <unitB>", connect_command)
