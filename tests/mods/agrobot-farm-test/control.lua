-- 本体方式の確認: 勢力を変えない、植え付け、収穫、植え直し、地面の扱い、撤去。結果は TEST の行。
local function place(name, x, y, force)
  return assert(game.surfaces.nauvis.create_entity{name = name, position = {x, y}, force = force or "player", raise_built = true}, name)
end
local function check(name, ok, detail) log(("TEST %s %s %s"):format(ok and "ok" or "NG", name, detail or "")) end
local function stats() return remote.call("agricultural-robotics", "stats") end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.always_day = true
  game.forces.player.research_all_technologies()
  s.request_to_generate_chunks({0, 0}, 4) s.force_generate_chunk_requests()
  for _, e in pairs(s.find_entities_filtered{area = {{-90, -90}, {90, 90}}}) do e.destroy() end
  local tiles = {}
  for x = -80, 79 do for y = -80, 79 do
    -- 畑は 64x26 の草地だけ (大型の範囲は半径 32)。ほかは植えられないコンクリート。
    local field = x >= -32 and x < 32 and y >= 6 and y < 32
    tiles[#tiles + 1] = {name = field and "grass-1" or "concrete", position = {x, y}}
  end end
  s.set_tiles(tiles)
  -- 畑の中に自然の木と岩を散らす (マス目に合わない位置)。
  for i = 1, 30 do
    local name = i % 3 == 0 and "big-rock" or "tree-01"
    s.create_entity{name = name, position = {-19 + (i * 13.37) % 37, 8 + (i * 7.91) % 36}, force = "neutral"}
  end
  place("electric-energy-interface", -8, -4)
  place("substation", 0, -4)
  storage.port = place("agrobot-station-large", 0, 0)
  storage.port.insert{name = "construction-robot", count = 30}
  storage.seeds = place("passive-provider-chest", -4.5, 0.5)
  storage.seeds.insert{name = "tree-seed", count = 100}
  storage.seeds.insert{name = "yumako-seed", count = 10}  -- この惑星では育たない
  storage.store = place("storage-chest", 4.5, 0.5)
end)

-- 種の箱は 48 枠 x 10 個。満植の後は減った分を補充する。
script.on_nth_tick(1800, function(e)
  if e.tick > 14400 and storage.seeds.valid then
    local have = storage.seeds.get_item_count("tree-seed")
    if have < 200 then storage.seeds.insert{name = "tree-seed", count = 300 - have} end
  end
end)

-- 予約は、建設ロボットの数を超えない。
script.on_nth_tick(31, function()
  local n = stats()
  if n.ghost > 30 then storage.over = math.max(storage.over or 0, n.ghost) end
end)

script.on_event(defines.events.on_tick, function(event)
  local s = game.surfaces.nauvis
  local t = event.tick
  if t == 60 then  -- 区画は数十 tick に分けて切る
    check("forces", storage.port.force.name == "player" and storage.seeds.force.name == "player" and storage.store.force.name == "player")
    check("plots", stats().plots == 168, serpent.line(stats()))
  elseif t == 62 then
    remote.call("agricultural-robotics", "set_paused", storage.port, true)
  elseif t == 70 then
    check("paused-clears", stats().ghost == 0, serpent.line(stats()))
  elseif t == 1800 then
    check("paused-stays", stats().ghost == 0, serpent.line(stats()))
    remote.call("agricultural-robotics", "set_paused", storage.port, false)
  elseif t == 7200 then
    local n = stats()
    check("planted", n.plant == 100 and n.ghost == 0 and storage.seeds.get_item_count("tree-seed") == 0, serpent.line(n))
    check("no-yumako", s.count_entities_filtered{name = "yumako-tree"} == 0 and storage.seeds.get_item_count("yumako-seed") == 10)
    storage.seeds.insert{name = "tree-seed", count = 500}
  elseif t == 14400 then
    local n = stats()
    check("all-planted", n.ghost <= 5 and n.plant + n.empty + n.ghost == 168 and n.plant > 140, serpent.line(n))
  elseif t == 14400 + 44000 then
    -- 範囲内の地面を草地に変えると、区画が増える。
    local tiles = {}
    for x = -32, -13 do for y = -30, -21 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end end
    s.set_tiles(tiles, true, true, true, true)
  elseif t == 14400 + 45000 then
    local n = stats()
    check("tiles-changed", n.plots > 168, "plots " .. n.plots)
    check("harvest-replant", n.ghost <= 30 and n.harvested >= 140 and n.planted >= n.harvested + 140, serpent.line(n) .. " wood=" .. storage.store.get_item_count("wood"))
    check("ghosts-within-robots", not storage.over, "max " .. tostring(storage.over))
    check("wood-stored", storage.store.get_item_count("wood") > 0)
    storage.port.mine{inventory = game.create_inventory(100), force = true}
  elseif t == 14400 + 45000 + 120 then
    local n = stats()
    check("removed", n.farms == 0 and s.count_entities_filtered{type = "entity-ghost"} == 0
      and s.count_entities_filtered{name = "tree-plant", to_be_deconstructed = true} == 0, serpent.line(n))
    log("TEST done")
  end
end)
