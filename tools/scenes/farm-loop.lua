-- 紹介用の場面: 小型農場ステーションが植え、育ったら収穫して、植え直す。
-- 撮り方は Yuu503/atelier-yuu-factorio-devtools を参照。
return {
  size = {640, 640}, zoom = 0.8,
  start = 60, stop = 1680, every = 9,
  ticks = 1800,
  build = function(surface, force, place)
    force.worker_robots_speed_modifier = 2
    -- 電源は画面の外に置く。
    place("electric-energy-interface", 6, -22)
    place("substation", 6, -19)
    place("substation", 6, -3)
    place("passive-provider-chest", -2.5, -0.5).insert{name = "tree-seed", count = 200}
    place("storage-chest", 2.5, -0.5)
    local station = place("agrobot-station-small", 0, 0)
    station.energy = 300000000
    station.get_inventory(defines.inventory.roboport_robot).insert{name = "construction-robot", count = 30}
    if remote.interfaces["factorio-profiler"] then  -- Capture.ps1 -Profile の時は負荷も描く
      remote.call("factorio-profiler", "draw", {position = {-12, -12}, scale = 1.4, mods = {"agricultural-robotics"}})
    end
  end,
  at = {
    [480] = function(surface)  -- 育ちを早回しする
      for _, tree in pairs(surface.find_entities_filtered{type = "plant"}) do
        tree.tick_grown = game.tick + 300 + math.floor(math.abs(tree.position.x * 7 + tree.position.y * 13)) % 120
        remote.call("agricultural-robotics", "regrown", tree)
      end
    end,
  },
  report = function(surface)
    local wood = 0
    for _, chest in pairs(surface.find_entities_filtered{name = "storage-chest"}) do wood = wood + chest.get_item_count("wood") end
    return ("plants %d wood %d"):format(surface.count_entities_filtered{type = "plant"}, wood)
  end,
}
