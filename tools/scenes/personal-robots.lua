-- 副作用の説明用の場面: 手持ちのロボステの建設ロボットも、ステーションの畑で作業する。
-- 撮り方は Yuu503/atelier-yuu-factorio-devtools を参照。
local function character(surface) return surface.find_entities_filtered{name = "character"}[1] end

return {
  size = {640, 640}, zoom = 0.8,
  start = 60, stop = 1140, every = 9,
  ticks = 1260,
  build = function(surface, force, place)
    -- 電源は画面の外に置く。
    place("electric-energy-interface", 6, -22)
    place("substation", 6, -19)
    place("substation", 6, -3)
    place("passive-provider-chest", -2.5, -0.5).insert{name = "tree-seed", count = 200}
    place("storage-chest", 2.5, -0.5)
    local station = place("agrobot-station-small", 0, 0)
    station.energy = 300000000
    -- ステーションのロボットは少なめにして、手持ちのロボットが見えるようにする。
    station.get_inventory(defines.inventory.roboport_robot).insert{name = "construction-robot", count = 8}
    local person = surface.create_entity{name = "character", position = {-7, 7}, force = force}
    local armor = person.get_inventory(defines.inventory.character_armor)
    armor.insert{name = "power-armor-mk2"}
    local grid = armor[1].grid
    grid.put{name = "fission-reactor-equipment"}
    for _ = 1, 2 do grid.put{name = "battery-mk2-equipment"}.energy = 100000000 end
    grid.put{name = "personal-roboport-mk2-equipment"}.energy = 35000000
    person.insert{name = "construction-robot", count = 25}
    person.insert{name = "tree-seed", count = 50}
    rendering.draw_text{surface = surface, target = {-7, 8}, text = "You (personal roboport)", color = {1, 1, 1},
      scale = 1.6, alignment = "center"}
  end,
  at = {
    [480] = function(surface)  -- 育ちを早回しする
      for _, tree in pairs(surface.find_entities_filtered{type = "plant"}) do
        tree.tick_grown = game.tick + 60 + math.floor(math.abs(tree.position.x * 7 + tree.position.y * 13)) % 120
        remote.call("agricultural-robotics", "regrown", tree)
      end
    end,
  },
  report = function(surface)
    local person = character(surface)
    return ("plants %d  person: seeds %d wood %d  robots out %d"):format(surface.count_entities_filtered{type = "plant"},
      person.get_item_count("tree-seed"), person.get_item_count("wood"),
      25 - person.get_item_count("construction-robot"))
  end,
}
