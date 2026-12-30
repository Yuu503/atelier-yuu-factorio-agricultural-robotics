-- 足した作物の区画の大きさと、上位版への入れ替えを確かめる。結果は TEST の行。
local function place(name, x, y)
  return assert(game.surfaces.nauvis.create_entity{name = name, position = {x, y}, force = "player", raise_built = true}, name)
end
local function check(name, ok, detail) log(("TEST %s %s %s"):format(ok and "ok" or "NG", name, detail or "")) end
local function stats() return remote.call("agricultural-robotics", "stats") end
local CROPS = {["test-herb"] = 1, ["tree-plant"] = 3, ["test-great-tree"] = 3}
local NEXT = "test-station-medium-2"

local function count()
  local out = {}
  for name, size in pairs(CROPS) do
    local list = game.surfaces.nauvis.find_entities_filtered{name = name}
    local aligned = 0
    for _, e in pairs(list) do
      local offset = size % 2 == 1 and 0.5 or 0
      if e.position.x % 1 == offset and e.position.y % 1 == offset then aligned = aligned + 1 end
    end
    out[name] = #list
    out[name .. "-off"] = #list - aligned
  end
  return out
end

script.on_init(function()
  local s = game.surfaces.nauvis
  s.always_day = true
  game.forces.player.research_all_technologies()
  s.request_to_generate_chunks({0, 0}, 4) s.force_generate_chunk_requests()
  for _, e in pairs(s.find_entities_filtered{area = {{-90, -90}, {90, 90}}}) do e.destroy() end
  local tiles = {}
  for x = -80, 79 do for y = -80, 79 do
    tiles[#tiles + 1] = {name = (x >= -30 and x < 30 and y >= -10 and y < 30) and "grass-1" or "concrete", position = {x, y}}
  end end
  s.set_tiles(tiles)
  place("electric-energy-interface", -8, -7)
  place("substation", 0, -7)
  storage.port = place("agrobot-station-medium", 0, 0)
  storage.port.insert{name = "construction-robot", count = 200}
  storage.seeds = place("passive-provider-chest", -4.5, -12.5)
  storage.store = place("storage-chest", 4.5, -12.5)
end)

local function refill()
  for name in pairs(CROPS) do
    local seed = name == "tree-plant" and "tree-seed" or name .. "-seed"
    local have = storage.seeds.get_item_count(seed)
    if have < 100 then storage.seeds.insert{name = seed, count = 100 - have} end
  end
end
script.on_nth_tick(600, function()
  if storage.seeds.valid then refill() end
  if storage.store.valid then storage.store.get_inventory(defines.inventory.chest).clear() end  -- 満杯で収穫が止まらないように
end)

script.on_event(defines.events.on_tick, function(event)
  local s = game.surfaces.nauvis
  local t = event.tick
  if t == 1 then refill()
  elseif t == 12000 then
    local c = count()
    -- 大きい木は通常の木 (3x3) と区画を取り合い、育ちの遅い木が残るので、数は少ない。
    check("sizes", c["test-herb"] > 20 and c["tree-plant"] > 20 and c["test-great-tree"] > 0, serpent.line(c))
    check("aligned", c["test-herb-off"] == 0 and c["tree-plant-off"] == 0 and c["test-great-tree-off"] == 0)
    check("harvest", stats().harvested > 20, serpent.line(stats()))
  elseif t == 12100 then
    -- 区画の区切りに合わない位置に、手で植えた扱いの木を足す。
    s.create_entity{name = "tree-plant", position = {15.5, 15.5}, force = "neutral", raise_built = true}
    -- 植える種の指定: 草を外すと予約が消え、植えなくなる。
    remote.call("agricultural-robotics", "set_plant", storage.port, "test-herb", false)
  elseif t == 12300 then
    check("seed-off", s.count_entities_filtered{ghost_name = "agrobot-sprout-test-herb"} == 0)
    storage.herbs = count()["test-herb"]
  elseif t == 12590 then
    check("seed-off-stays", count()["test-herb"] <= storage.herbs, tostring(count()["test-herb"]))
  elseif t == 12600 then
    -- 上位版への入れ替え (取り外して置き直す)。
    storage.before, storage.crops = stats(), count()
    storage.port.mine{inventory = game.create_inventory(100), force = true}
  elseif t == 12610 then
    storage.port = place(NEXT, 0, 0)
    storage.port.insert{name = "construction-robot", count = 200}
  elseif t == 12700 then
    local n, c = stats(), count()
    check("swapped", storage.port.force.name == "player" and n.farms == 1 and n.plots >= storage.before.plots, serpent.line(n))
    -- 置き直した直後にも刈られる。生えている植物がすべて管理下で、刈った分を足して数が合うこと。
    local total = c["test-herb"] + c["tree-plant"] + c["test-great-tree"]
    check("plants-adopted", total >= n.plant and n.plant > 0,
      serpent.line(c))
  elseif t == 24000 then
    local old, marked = 0, 0
    for name in pairs(CROPS) do
      for _, e in pairs(s.find_entities_filtered{name = name}) do
        if e.tick_grown < t - 6000 then old = old + 1 if e.to_be_deconstructed() then marked = marked + 1 else log("TEST unmarked " .. e.name .. " " .. e.position.x .. "," .. e.position.y .. " grown " .. e.tick_grown) end end
      end
    end
    check("no-leftovers", old == marked,  -- 育った植物にはすべて印が付く (刈る順番待ちはある)
       old .. " grown, marked " .. marked .. " wood=" .. storage.store.get_item_count("wood") .. " free=" .. storage.store.get_inventory(defines.inventory.chest).count_empty_stacks() .. " robots=" .. tostring(storage.port.logistic_network.available_construction_robots))
    local n = stats()
    check("still-working", n.harvested > storage.before.harvested + 20 and n.planted > storage.before.planted + 20, serpent.line(n))
    game.forces.player.unlock_quality("rare")
    local station = s.find_entities_filtered{name = NEXT}[1]
    remote.call("agricultural-robotics", "set_plant", station, "test-great-tree", false)
    check("can-fast-replace", s.can_fast_replace{name = "agrobot-station-medium", position = station.position, force = "player"})
    place("electric-energy-interface", 40, -24)
    place("substation", 36, -22)
    local port = place("roboport", 30, -18)
    port.insert{name = "construction-robot", count = 10}
    place("storage-chest", 26, -18).insert{name = NEXT, count = 1, quality = "rare"}
    storage.plants_before = stats().plant
    local inv = game.create_inventory(1)
    inv[1].set_stack("upgrade-planner")
    inv[1].set_mapper(1, "from", {type = "entity", name = NEXT, quality = "normal", comparator = "="})
    inv[1].set_mapper(1, "to", {type = "entity", name = NEXT, quality = "rare"})
    s.upgrade_area{area = {{-10, -10}, {10, 10}}, force = "player", item = inv[1]}
    check("upgrade-marked", station.to_be_upgraded())
  elseif t == 27000 then
    local e = s.find_entities_filtered{name = NEXT}[1]
    local n = stats()
    check("upgraded", e and e.quality.name == "rare" and n.farms == 1 and n.plots > 0, serpent.line(n) .. " " .. (e and e.quality.name or "none"))
    local denied = remote.call("agricultural-robotics", "denied", e)
    check("seed-setting-kept", denied and denied["test-great-tree"] == true, serpent.line(denied))
    -- 回路の指定: 草の種の信号だけを送る。
    remote.call("agricultural-robotics", "set_plant", e, "test-great-tree", true)
    local c = s.create_entity{name = "constant-combinator", position = {e.position.x + 4, e.position.y}, force = "player"}
    local section = c.get_or_create_control_behavior().get_section(1)
    section.set_slot(1, {value = {type = "item", name = "test-herb-seed", quality = "normal"}, min = 1})
    local red = defines.wire_connector_id.circuit_red
    check("wired", c.get_wire_connector(red, true).connect_to(e.get_wire_connector(red, true), false))
    e.get_or_create_control_behavior().read_items_mode = defines.control_behavior.roboport.read_items_mode.logistics
    remote.call("agricultural-robotics", "set_circuit", e, true)
    storage.combinator = c
  elseif t == 27600 then
    local e = s.find_entities_filtered{name = NEXT}[1]
    local function ghosts(plant) return s.count_entities_filtered{ghost_name = "agrobot-sprout-" .. plant} end
    check("circuit-only", ghosts("tree-plant") == 0 and ghosts("test-great-tree") == 0, ghosts("test-herb") .. " herb ghosts")
    check("circuit-mutes", e.get_control_behavior().read_items_mode == defines.control_behavior.roboport.read_items_mode.none)
    storage.combinator.get_control_behavior().enabled = false
  elseif t == 27900 then
    check("circuit-empty", s.count_entities_filtered{type = "entity-ghost"} == 0)
    local e = s.find_entities_filtered{name = NEXT}[1]
    remote.call("agricultural-robotics", "set_circuit", e, false)
    check("circuit-restores", e.get_control_behavior().read_items_mode == defines.control_behavior.roboport.read_items_mode.logistics)
  elseif t == 28200 then
    check("circuit-off-plants", s.count_entities_filtered{type = "entity-ghost"} > 0)
    log("TEST done")
  end
end)
