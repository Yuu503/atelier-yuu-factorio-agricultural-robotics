-- 8 秒ごとに「両方」「木を外す」「停止」を切り替える。成長は早回し。
local demo = storage.demo
if not (demo and demo.station.valid) then return end
if game.tick % 480 == 0 then
  local step = math.floor(game.tick / 480) % 3
  remote.call("agricultural-robotics", "set_plant", demo.station, "tree-plant", step ~= 1)
  remote.call("agricultural-robotics", "set_paused", demo.station, step == 2)
  demo.text.text = {"agrobot-demo." .. ({"all", "no-tree", "paused"})[step + 1]}
end
if game.tick % 30 ~= 0 then return end
for _, plant in pairs(game.surfaces[1].find_entities_filtered{type = "plant"}) do
  if plant.tick_grown > game.tick + 360 then
    plant.tick_grown = game.tick + 180 + math.floor(math.abs(plant.position.x * 7 + plant.position.y * 13)) % 120
    remote.call("agricultural-robotics", "regrown", plant)
  end
end
for _, name in pairs{"tree-seed", "yumako-seed"} do
  if demo.seeds.get_item_count(name) < 40 then demo.seeds.insert{name = name, count = 60} end
end
if game.tick % 600 == 0 then demo.harvest.get_inventory(defines.inventory.chest).clear() end
