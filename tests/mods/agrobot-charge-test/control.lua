-- 空のロボットを大量に出して充電させ、蓄電が尽きて遅くなるまでの時間と、配った電力を測る。結果は CHG の行。
local NAMES = {"roboport", "agrobot-station-small", "agrobot-station-medium", "agrobot-station-large"}
local QUALITIES = {"epic", "legendary"}
local ROBOTS = 900

script.on_init(function()
  local s = game.surfaces.nauvis
  game.forces.player.research_all_technologies()
  s.request_to_generate_chunks({600, 100}, 25) s.force_generate_chunk_requests()
  for _, e in pairs(s.find_entities_filtered{area = {{-100, -100}, {1400, 300}}}) do e.destroy() end
  local tiles = {}
  for x = -80, 1279 do for y = -60, 259 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end end
  s.set_tiles(tiles, false)
  s.create_global_electric_network()
  s.create_entity{name = "electric-energy-interface", position = {-60, -40}, force = "player"}
  storage.list = {}
  for row, q in ipairs(QUALITIES) do
    for i, name in ipairs(NAMES) do
      local x, y = (i - 1) * 300, (row - 1) * 200
      local e = assert(s.create_entity{name = name, position = {x, y}, force = "player", quality = q, raise_built = true})
      storage.list[#storage.list + 1] = {e = e, name = name, q = q, charged = 0}
    end
  end
end)

script.on_event(defines.events.on_tick, function(event)
  local t = event.tick
  if t == 1800 then  -- 蓄電が満ちてから
    for _, one in ipairs(storage.list) do
      local e = one.e
      one.full, one.input = e.energy, e.get_electric_input_flow_limit() * 60
      for i = 1, ROBOTS do
        local r = e.surface.create_entity{name = "construction-robot", position = {e.position.x + (i % 30 - 15) / 3, e.position.y + (i % 29 - 14) / 3}, force = "player"}
        r.energy = 0.1e6
      end
    end
    storage.start = t
  end
  if not storage.start or t % 30 ~= 0 then return end
  local seconds = (t - storage.start) / 60
  for _, one in ipairs(storage.list) do
    if not one.done and seconds > 0 then
      local energy = one.e.energy
      one.peak = math.max(one.peak or 0, one.e.logistic_cell.charging_robot_count)
      -- 配った量 = 受電 + 減った蓄電。蓄電が 5% を切ったら「遅くなった」とする。
      if seconds == 6 then one.rate = ((one.full - energy) / seconds + one.input) / 1e6 end
      if energy < one.full * 0.05 then
        one.done = true
        log(("CHG %s %s slowed after %.1fs delivered %.0fMJ rate %.1fMW pads %d"):format(one.name, one.q, seconds, (one.input * seconds + one.full - energy) / 1e6, one.rate or -1, one.peak))
      elseif seconds >= 90 then
        one.done = true
        log(("CHG %s %s no-slowdown-in-90s buffer %.0f/%.0fMJ rate %.1fMW pads %d"):format(one.name, one.q, energy / 1e6, one.full / 1e6, one.rate or -1, one.peak))
      end
    end
  end
end)
