local connectors = require("scripts.connector")

local M = {}

local function resolve_surface(surface_ref)
  if surface_ref == nil then
    return nil
  end

  if type(surface_ref) == "number" then
    return game.surfaces[surface_ref]
  end

  if type(surface_ref) == "string" then
    return game.surfaces[surface_ref]
  end

  if type(surface_ref) == "userdata" and surface_ref.valid then
    return surface_ref
  end

  return nil
end

local function resolve_unit(connector_ref)
  if connector_ref == nil then
    return nil
  end

  local t = type(connector_ref)
  if t == "number" then
    return connector_ref
  end

  if t == "string" then
    return tonumber(connector_ref)
  end

  if t == "table" then
    if connector_ref.unit_number then
      return tonumber(connector_ref.unit_number)
    end
  end

  if t == "userdata" and connector_ref.valid and connector_ref.unit_number then
    return connector_ref.unit_number
  end

  return nil
end

function M.connection_get_all()
  return connectors.get_all_connections()
end

function M.connection_get_connectors(surface, x, y, r)
  local s = resolve_surface(surface)
  local radius = tonumber(r)
  local px = tonumber(x)
  local py = tonumber(y)

  if s then
    return connectors.get_connectors(s, px, py, radius)
  end

  local out = {}
  for _, surface_obj in pairs(game.surfaces) do
    local chunk = connectors.get_connectors(surface_obj, px, py, radius)
    for _, c in ipairs(chunk) do
      out[#out + 1] = c
    end
  end
  return out
end

function M.connection_get_other_connector(connector)
  local unit = resolve_unit(connector)
  if not unit then
    return nil
  end
  return connectors.get_other_connector(unit)
end

function M.connection_add(unit1, unit2)
  local ok, message = connectors.add_connection(unit1, unit2)
  return {ok = ok, message = message}
end

function M.connection_remove(unit1, unit2)
  local ok, message = connectors.remove_connection(unit1, unit2)
  return {ok = ok, message = message}
end

function M.register_remote_interface()
  if remote.interfaces and remote.interfaces["factorio_connector_api"] then
    return
  end

  remote.add_interface("factorio_connector_api", {
    ["connection-get-all"] = function()
      return M.connection_get_all()
    end,
    ["connection-get-connectors"] = function(surface, x, y, r)
      return M.connection_get_connectors(surface, x, y, r)
    end,
    ["connection-get-other-connector"] = function(connector)
      return M.connection_get_other_connector(connector)
    end,
    ["connection-add"] = function(unit1, unit2)
      return M.connection_add(unit1, unit2)
    end,
    ["connection-remove"] = function(unit1, unit2)
      return M.connection_remove(unit1, unit2)
    end
  })

  if not (remote.interfaces and remote.interfaces["factorio_connector"]) then
    remote.add_interface("factorio_connector", {
      connect = function(unit_a, unit_b)
        return M.connection_add(unit_a, unit_b)
      end,
      disconnect = function(unit, other)
        return M.connection_remove(unit, other)
      end,
      get_peer = function(unit)
        return M.connection_get_other_connector(unit)
      end,
      list_pairs = function()
        return M.connection_get_all()
      end
    })
  end
end

return M
