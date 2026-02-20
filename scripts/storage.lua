local M = {}

function M.init_global()
  storage.factorio_connector = storage.factorio_connector or {}
  local g = storage.factorio_connector

  g.links = g.links or {}
  g.main_index = g.main_index or {}
  g.hover_visuals = g.hover_visuals or {}
end

function M.get()
  M.init_global()
  return storage.factorio_connector
end

return M
