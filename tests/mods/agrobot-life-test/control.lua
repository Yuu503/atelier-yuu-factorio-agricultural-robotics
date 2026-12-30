-- 稼働中のセーブと読み込み、壊された後の再建、地表の削除、版上げと MOD の除去を見る (Test-Life.ps1)。
local AR, AE = "agricultural-robotics", "agricultural-engineering"
local SAVE_AT, DIGEST_AT = 2400, 3600

local function place(s, name, x, y)
  return assert(s.create_entity{name = name, position = {x, y}, force = "player", raise_built = true}, name)
end
local function ground(s, x0, y0, x1, y1)
  s.request_to_generate_chunks({(x0 + x1) / 2, (y0 + y1) / 2}, math.ceil(math.max(x1 - x0, y1 - y0) / 64) + 2)
  s.force_generate_chunk_requests()
  for _, e in pairs(s.find_entities_filtered{area = {{x0, y0}, {x1, y1}}}) do e.destroy() end
  local tiles = {}
  for x = x0, x1 - 1 do for y = y0, y1 - 1 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end end
  s.set_tiles(tiles)
end
local function farm(s, x, y)
  place(s, "electric-energy-interface", x, y - 7) place(s, "substation", x, y - 5)
  local seeds = place(s, "passive-provider-chest", x - 3.5, y + 0.5)
  seeds.insert{name = "tree-seed", count = 2000}  -- 入るのは 480 個まで
  storage.seeds = storage.seeds or {}
  storage.seeds[#storage.seeds + 1] = seeds
  place(s, "storage-chest", x + 3.5, y + 0.5) place(s, "storage-chest", x + 4.5, y + 0.5)
  local e = place(s, "agrobot-station-large", x, y)
  e.insert{name = "construction-robot", count = 100}
  return e
end

script.on_init(function()
  if not script.active_mods[AR] then return end
  game.forces.player.research_all_technologies()
  local s = game.surfaces.nauvis
  s.always_day, s.peaceful_mode = true, true
  ground(s, -96, -96, 160, 96)
  storage.stations = {}
  for i, at in ipairs{{-32, -32}, {32, -32}, {-32, 32}, {32, 32}} do storage.stations[i] = farm(s, at[1], at[2]) end
  remote.call(AR, "set_plant", storage.stations[1], "yumako-tree", false)
  if script.active_mods[AE] then
    for _, e in ipairs(storage.stations) do
      local p = e.position
      local port = place(s, "agronet-fertilizer-station", p.x - 16, p.y - 16)
      remote.call(AE, "set_auto", port, true)
      s.find_entity("agronet-fertilizer-station-machine", port.position).set_recipe("agronet-dose")
      place(s, "passive-provider-chest", p.x - 4.5, p.y + 2.5).insert{name = "agronet-fertilizer", count = 500}
    end
    s.create_global_electric_network()
  end
  local other = game.create_surface("life-other", {width = 256, height = 256})
  other.always_day = true
  ground(other, -64, -64, 64, 64)
  farm(other, 0, 0)
end)

local function plants() return game.surfaces.nauvis.count_entities_filtered{type = "plant"} end

local function digest()
  local lines = {}
  local function add(e, extra) lines[#lines + 1] = ("%s %.2f %.2f %s"):format(e.name, e.position.x, e.position.y, extra or "") end
  for _, s in pairs{game.surfaces.nauvis, game.surfaces["life-other"]} do
    for _, e in pairs(s.find_entities_filtered{type = "plant"}) do add(e, e.tick_grown .. " " .. tostring(e.to_be_deconstructed())) end
    for _, e in pairs(s.find_entities_filtered{type = "entity-ghost"}) do add(e, e.ghost_name) end
    for _, e in pairs(s.find_entities_filtered{type = "construction-robot"}) do add(e, tostring(e.energy)) end
    for _, e in pairs(s.find_entities_filtered{type = "logistic-container"}) do
      add(e, serpent.line(e.get_inventory(defines.inventory.chest).get_contents()))
    end
  end
  table.sort(lines)
  local h = 0
  for _, line in ipairs(lines) do
    for i = 1, #line do h = (h * 31 + line:byte(i)) % 2147483647 end
  end
  return #lines, h
end

script.on_event(defines.events.on_tick, function(event)
  local t = event.tick
  if not storage.stations then return end
  if not script.active_mods[AR] then
    if t == 5000 then log("TEST ok removed-runs plants " .. plants()) log("TEST done") end
    return
  end
  if t % 300 == 0 then
    for _, c in ipairs(storage.seeds) do if c.valid then c.insert{name = "tree-seed", count = 480} end end
  end
  -- 収穫、植え直し、運搬が重なる状態を作る (木が育つのは 36000 tick なので早める)。
  if t == 900 or t == 1500 then
    local n = 0
    for _, p in pairs(game.surfaces.nauvis.find_entities_filtered{type = "plant"}) do
      n = n + 1
      if n % 3 == (t == 900 and 0 or 1) then
        p.tick_grown = t + 60 + n % 600
        remote.call(AR, "regrown", p)
      end
    end
  end
  if t == SAVE_AT then
    log(("STAT saving plants %d flying %d"):format(plants(), game.surfaces.nauvis.count_entities_filtered{type = "construction-robot"}))
    if game.is_multiplayer() then game.server_save("mid") end
  end
  if t == DIGEST_AT then
    local n, h = digest()
    log(("STAT digest %d %d plants %d flying %d"):format(n, h, plants(), game.surfaces.nauvis.count_entities_filtered{type = "construction-robot"}))
    storage.before = plants()
  end
  local ns = game.surfaces.nauvis
  local function strip(at) return {{at.x - 30, at.y - 30}, {at.x + 30, at.y - 10}} end
  local function kill(area)
    local n = 0
    for _, p in pairs(ns.find_entities_filtered{type = "plant", area = area}) do n = n + 1 p.die("enemy") end
    return n
  end
  if t == 4000 then
    -- 敵に壊された農場。建て直しは、本体のロボットと同じく後の tick。
    local e = storage.stations[1]
    storage.at = e.position
    e.die("enemy")
    local ghost = ns.find_entities_filtered{type = "entity-ghost", ghost_name = "agrobot-station-large", position = storage.at}[1]
    log(("TEST %s destroyed-leaves-ghost"):format(ghost and "ok" or "NG"))
    -- 建て直していない台の植物。
    storage.other = strip(storage.stations[2].position)
    storage.other_killed = kill(storage.other)
  end
  if t == 4300 then
    local ghost = ns.find_entities_filtered{type = "entity-ghost", ghost_name = "agrobot-station-large", position = storage.at}[1]
    local _, built = ghost.revive{raise_revive = true}
    built.insert{name = "construction-robot", count = 100}
    storage.stations[1] = built
    local denied = remote.call(AR, "denied", built) or {}
    log(("TEST %s rebuilt-keeps-setting"):format(denied["yumako-tree"] and "ok" or "NG"))
  end
  if t == 4900 then storage.area = strip(storage.at) storage.killed = kill(storage.area) end
  if t == 4200 then game.delete_surface("life-other") end
  if storage.other and t % 600 == 0 then
    local count = function(area) return area and ns.count_entities_filtered{type = "plant", area = area} or -1 end
    log(("STAT diag %d rebuilt-strip %d other-strip %d"):format(t, count(storage.area), count(storage.other)))
  end
  if t == 9000 then
    for _, one in ipairs{{"replanted-after-rebuild", storage.area, storage.killed}, {"replanted-without-rebuild", storage.other, storage.other_killed}} do
      local again = ns.count_entities_filtered{type = "plant", area = one[2]}  -- 全体の本数は収穫で増減する
      log(("TEST %s %s killed %d now %d"):format(again >= one[3] * 0.8 and one[3] > 0 and "ok" or "NG", one[1], one[3], again))
    end
    log(("TEST %s other-surface-deleted"):format(game.surfaces["life-other"] == nil and "ok" or "NG"))
    local n = remote.call(AR, "stats")
    log(("TEST %s still-working plants %d planted %d harvested %d"):format(n.harvested > 0 and "ok" or "NG", plants(), n.planted, n.harvested))
    log("TEST done")
  end
end)
