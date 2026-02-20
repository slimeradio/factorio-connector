local PREFIX = "factorio-connector-"

local M = {}

M.MAIN = PREFIX .. "main"
M.ENERGY = PREFIX .. "energy-interface"
M.BELT_IN = PREFIX .. "linked-belt-in"
M.BELT_OUT = PREFIX .. "linked-belt-out"
M.SIGNAL_IN = PREFIX .. "signal-in"
M.SIGNAL_OUT = PREFIX .. "signal-out"
M.PIPE_IN = PREFIX .. "pipe-in"
M.PIPE_OUT = PREFIX .. "pipe-out"

M.GROUP_HALF_SIZE = 4
M.TRANSFER_INTERVAL = 10
M.ENERGY_TRANSFER_PER_TICK = 200000
M.FLUID_TRANSFER_PER_TICK = 100
M.NEAREST_CONNECT_RADIUS = 64

M.DEBUG = false
M.CIRCUIT_DEBUG = true

return M
