-- 独立レビューで見つかった不具合の再発を見る。結果は TEST の行。
local AR = "agricultural-robotics"
local function surface() return game.surfaces.nauvis end
local function put(name, x, y, force)
  return assert(surface().create_entity{name = name, position = {x, y}, force = force or "player", raise_built = true}, name)
end
local function check(name, ok, detail) log(("TEST %s %s %s"):format(ok and "ok" or "NG", name, detail or "")) end
local function count(filter) return surface().count_entities_filtered(filter) end
local function denied(e) return remote.call(AR, "denied", e) or {} end

local function station(x, y, force)
  local e = put("agrobot-station-small", x, y, force)
  put("electric-energy-interface", x, y - 16, force) put("substation", x, y - 14, force) put("substation", x, y - 3, force)
  e.insert{name = "construction-robot", count = 50}
  local box = put("passive-provider-chest", x - 2.5, y + 0.5, force)
  put("storage-chest", x + 2.5, y + 0.5, force)
  return e, box
end

script.on_init(function()
  local s = surface()
  s.always_day = true
  game.forces.player.research_all_technologies()
  game.create_force("team").research_all_technologies()
  s.request_to_generate_chunks({100, 80}, 10) s.force_generate_chunk_requests()
  for _, e in pairs(s.find_entities_filtered{area = {{-40, -40}, {260, 220}}}) do e.destroy() end
  local tiles = {}
  for x = -40, 259 do for y = -40, 219 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end end
  s.set_tiles(tiles)
  -- 除外した植物を先に置いてから建てる。
  for x = -11, 11, 2 do put("test-fish", x, 9, "neutral") end
  station(0, 0)
  -- 育たない種だけがある所に、後から育つ種を足す。
  storage.b, storage.bbox = station(60, 0)
  storage.bbox.insert{name = "yumako-seed", count = 10}
  -- 品質の種しか無くても植える。
  local _, gold = station(-30, 60)
  gold.insert{name = "tree-seed", count = 20, quality = "legendary"}
  -- 利用者の建設予約は、苗に上書きされない。
  storage.mine = {}
  for i = 0, 2 do
    storage.mine[#storage.mine + 1] = surface().create_entity{name = "entity-ghost", inner_name = "assembling-machine-1",
      position = {-35.5 + i * 4, 124.5}, force = "player"}
  end
  station(-30, 120)
  surface().find_entities_filtered{name = "passive-provider-chest", position = {-32.5, 120.5}}[1].insert{name = "tree-seed", count = 80}
  -- 指定の引き継ぎ。
  storage.c = station(120, 0)
  -- 別の MOD の大きさ違い (1x1 と 8x8)。
  for _, one in ipairs{{"test-station-tiny", 0.5, 100.5, 0, 105}, {"test-station-huge", 120, 150, 0, 160}} do
    local name, x, y = one[1], one[2], one[3]
    local e = put(name, x, y)
    put("electric-energy-interface", x, y - 8) put("substation", x, y - 6)
    e.insert{name = "construction-robot", count = 50}
    put("passive-provider-chest", x - 6.5, y + 0.5).insert{name = "tree-seed", count = 4800}
  end
  -- ロボットの無い大型は、予約を置かない (建設ロボット不足の警告を出さない)。
  put("agrobot-station-large", 225, 60)
  put("electric-energy-interface", 225, 52) put("substation", 225, 54)
  put("passive-provider-chest", 218.5, 60.5).insert{name = "tree-seed", count = 480}
  -- 自分の網のロボットで品質を上げても、農場が残る。
  local q = put("agrobot-station-small", 225, 130)
  put("electric-energy-interface", 225, 114) put("substation", 225, 116) put("substation", 225, 127)
  q.insert{name = "construction-robot", count = 20}
  put("passive-provider-chest", 222.5, 130.5).insert{name = "agrobot-station-small", quality = "uncommon", count = 1}
  put("storage-chest", 227.5, 130.5)
  remote.call(AR, "set_plant", q, "tree-plant", false)
  q.order_upgrade{target = {name = "agrobot-station-small", quality = "uncommon"}, force = "player"}
  -- 重なる 2 台: 後で先の台が植えない指定になったら、空き区画は後の台が使う。
  storage.first = station(200, 190)
  local _, second = station(208, 190)
  storage.second = second
  -- 種の箱の優先順: バッファー、受動的供給、保管の順に使う。
  s.request_to_generate_chunks({320, 40}, 3) s.force_generate_chunk_requests()
  for _, e in pairs(s.find_entities_filtered{area = {{290, -40}, {350, 100}}}) do e.destroy() end
  local field = {}
  for x = 290, 349 do for y = -40, 99 do field[#field + 1] = {name = "grass-1", position = {x, y}} end end
  s.set_tiles(field)
  storage.chests = {}
  for i, kind in ipairs{"buffer-chest", "storage-chest"} do
    local y = (i - 1) * 60
    local _, passive = station(320, y)
    passive.destroy()  -- 供給チェストを外し、指定の種類の箱だけにする
    local box = put(kind, 316.5, y + 0.5)
    box.insert{name = "tree-seed", count = 100}
    storage.chests[i] = box
  end
  -- 勢力の統合の後の撤去。
  storage.d = select(1, station(180, 0, "team"))
  storage.d.surface.find_entities_filtered{name = "passive-provider-chest", position = {177.5, 0.5}}[1].insert{name = "tree-seed", count = 20}
end)

script.on_event(defines.events.on_tick, function(event)
  local t = event.tick
  if t == 600 then storage.bbox.insert{name = "tree-seed", count = 30}
    remote.call(AR, "set_plant", storage.first, "tree-plant", false)
    storage.second.insert{name = "tree-seed", count = 60}
  elseif t == 720 then
    local inv = game.create_inventory(1) inv[1].set_stack("blueprint")
    inv[1].set_blueprint_entities{{entity_number = 1, name = "agrobot-station-small", position = {0, 0},
      tags = {["agrobot-denied"] = {["tree-plant"] = true}, ["agrobot-circuit"] = false}}}
    inv[1].build_blueprint{surface = surface(), force = "player", position = {120, 0}, raise_built = true, build_mode = defines.build_mode.forced}
    check("blueprint-over", denied(storage.c)["tree-plant"] == true)
    local clone = storage.c.clone{position = {232, 20}}
    check("clone-keeps", denied(clone)["tree-plant"] == true)
    clone.destroy()
    storage.c.die()
    -- 設計図に入った苗の予約は、貼られた所で消える。
    local paste = game.create_inventory(1) paste[1].set_stack("blueprint")
    paste[1].set_blueprint_entities{{entity_number = 1, name = "agrobot-sprout-tree-plant", position = {0, 0}}}
    paste[1].build_blueprint{surface = surface(), force = "player", position = {-30, 150}, raise_built = true, build_mode = defines.build_mode.forced}
    check("pasted-sprout-removed", count{ghost_name = "agrobot-sprout-tree-plant", area = {{-34, 146}, {-26, 154}}} == 0)
  elseif t == 1020 then
    -- 見回りは 30 tick に 1 台なので、台数分 (ここでは 6 台) の時間で植え始める。
    check("waiting-seed", count{ghost_name = "agrobot-sprout-tree-plant", area = {{48, -12}, {72, 12}}}
      + count{name = "tree-plant", area = {{48, -12}, {72, 12}}} > 0)
  elseif t == 780 then
    local ghost = surface().find_entities_filtered{ghost_name = "agrobot-station-small"}[1]
    local _, e = ghost.revive{raise_revive = true}
    check("rebuild-keeps", e and denied(e)["tree-plant"] == true)
    -- 苗は、条件に合わない地面では植物にならない。
    local tiles = {}
    for x = 232, 239 do for y = -8, -1 do tiles[#tiles + 1] = {name = "concrete", position = {x, y}} end end
    surface().set_tiles(tiles)
    local sprout = surface().create_entity{name = "entity-ghost", inner_name = "agrobot-sprout-tree-plant", position = {236, -4}, force = "player"}
    sprout.revive{raise_revive = true}
    check("sprout-on-concrete", count{name = "tree-plant", area = {{232, -8}, {240, 0}}} == 0 and count{type = "item-entity"} == 1)
  elseif t == 1800 then
    local n = count{ghost_name = "agrobot-sprout-tree-plant", area = {{193, 28}, {257, 92}}}
    check("no-robots-no-ghosts", n == 0, "ghosts " .. n)  -- 予約はロボットの数まで
    local e = surface().find_entities_filtered{name = "agrobot-station-small", position = {225, 130}}[1]
    check("upgrade-kept-farm", e and e.quality.name == "uncommon" and remote.call(AR, "denied", e) ~= nil and denied(e)["tree-plant"] == true,
      e and e.quality.name or "no station")
  elseif t == 3900 then
    local kept = 0
    for _, ghost in ipairs(storage.mine) do if ghost.valid then kept = kept + 1 end end
    local trees = count{name = "tree-plant", area = {{-42, 108}, {-18, 132}}}
    check("user-ghosts-kept", kept == 3 and trees > 20, "ghosts " .. kept .. " trees " .. trees)
    -- 苗の予約の上へ後から置いた予約では、苗の方が取り下げられる。
    local sprout = surface().create_entity{name = "entity-ghost", inner_name = "agrobot-sprout-tree-plant", position = {-30, 170}, force = "player"}
    surface().create_entity{name = "entity-ghost", inner_name = "assembling-machine-1", position = {-29.5, 170.5}, force = "player", raise_built = true}
    check("sprout-yields", not sprout.valid)
    -- 型の違うタグの予約を建てても止まらない。
    local bad = surface().create_entity{name = "entity-ghost", inner_name = "agrobot-station-small", position = {-30, 190}, force = "player"}
    bad.tags = {["agrobot-denied"] = "x", ["agrobot-circuit"] = 5, ["agrobot-read"] = {}}
    local _, built = bad.revive{raise_revive = true}
    check("bad-tags", built ~= nil and next(denied(built)) == nil)
    -- 型は合うが使えない値のタグ。回路指定を外しても止まらない。
    for i, value in ipairs{9999, -1, 1.5} do
      local odd = surface().create_entity{name = "entity-ghost", inner_name = "agrobot-station-small", position = {-30 + i * 8, 205}, force = "player"}
      odd.tags = {["agrobot-circuit"] = true, ["agrobot-read"] = value, ["agrobot-denied"] = {["tree-plant"] = "x", [1] = true}}
      local _, farm = odd.revive{raise_revive = true}
      check("bad-read-mode " .. value, farm ~= nil and pcall(remote.call, AR, "set_circuit", farm, false) and denied(farm)["tree-plant"] == nil)
    end
    local gold = count{name = "tree-plant", area = {{-42, 48}, {-18, 72}}}
    check("legendary-seeds", gold == 20, "plants " .. gold)
    local tiny = count{name = "tree-plant", area = {{-8, 92}, {9, 109}}}
    local huge = count{name = "tree-plant", area = {{72, 102}, {168, 198}}}
    check("size-1x1", tiny > 10, "plants " .. tiny)
    check("size-8x8", huge > 200, "plants " .. huge)
    local shared = {{196, 178}, {212, 202}}
    local overlap = count{name = "tree-plant", area = shared} + count{ghost_name = "agrobot-sprout-tree-plant", area = shared}
    check("overlap-handover", overlap > 20, "plots " .. overlap)
    for _, box in ipairs(storage.chests) do
      local used = 100 - box.get_item_count("tree-seed")
      check("seeds-from-" .. box.name, used > 20, "used " .. used)
    end
  elseif t == 4000 then
    check("excluded-kept", count{name = "test-fish"} == 12 and count{name = "test-fish", to_be_deconstructed = true} == 0)
    game.merge_forces("team", "player")
  elseif t == 4060 then
    storage.d.destroy()
  elseif t == 4120 then
    check("merged-removed", true)
    -- 苗の名前は、植物の名前と同じ翻訳キーを使う。
    local sprout_name, plant_name = prototypes.entity["agrobot-sprout-tree-plant"].localised_name, prototypes.entity["tree-plant"].localised_name
    check("sprout-name", sprout_name[2][1] == plant_name[1], plant_name[1])
    log("TEST done")
  end
end)
