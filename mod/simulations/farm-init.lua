-- ヒントとコツの実演: 小型農場ステーションが植えて、育ったら収穫する。
-- コンソール命令として実行される (require は使えない)。画面なしの試験でも同じ中身を走らせるので、game.simulation は確かめてから使う。
local s = game.surfaces[1]
local force = game.forces.player
s.request_to_generate_chunks({0, 0}, 2)
s.force_generate_chunk_requests()
for _, e in pairs(s.find_entities()) do e.destroy() end
s.always_day = true
local tiles = {}
for x = -24, 23 do
  for y = -18, 17 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end
end
s.set_tiles(tiles)
force.worker_robots_speed_modifier = 2
if game.simulation then
  game.simulation.camera_position = {0, 0}
  game.simulation.camera_zoom = 0.8
end

local function place(name, x, y)
  return s.create_entity{name = name, position = {x, y}, force = force, raise_built = true}
end
place("electric-energy-interface", -15, -8)
place("substation", -10, -3)
place("substation", 6, -3)
local seeds = place("passive-provider-chest", 2.5, -0.5)
seeds.insert{name = "tree-seed", count = 100}
local harvest = place("storage-chest", 2.5, 0.5)
local station = place("agrobot-station-small", 0, 0)
station.energy = 300000000
station.get_inventory(defines.inventory.roboport_robot).insert{name = "construction-robot", count = 20}
storage.demo = {seeds = seeds, harvest = harvest}
