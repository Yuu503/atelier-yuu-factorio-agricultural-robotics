-- ヒントとコツの実演: 種は供給チェストから持っていき、収穫物は保管チェストに入る。
-- コンソール命令として実行される (require は使えない)。画面なしの試験でも同じ中身を走らせるので、game.simulation は確かめてから使う。
local s = game.surfaces[1]
local force = game.forces.player
s.request_to_generate_chunks({0, 0}, 2)
s.force_generate_chunk_requests()
for _, e in pairs(s.find_entities()) do e.destroy() end
s.always_day = true
local tiles = {}
for x = -32, 31 do
  for y = -20, 19 do tiles[#tiles + 1] = {name = "grass-1", position = {x, y}} end
end
s.set_tiles(tiles)
force.worker_robots_speed_modifier = 2
if game.simulation then
  game.simulation.camera_position = {0, 0}
  game.simulation.camera_zoom = 1.1
end
local function place(name, x, y)
  return s.create_entity{name = name, position = {x, y}, force = force, raise_built = true}
end
-- 見出しは言語で長さが変わるので、左右の箱の上から外へ向けて書く (中央で重ならない)。
local function label(x, y, text, alignment)
  return rendering.draw_text{surface = s, target = {x, y}, text = text, color = {1, 1, 1}, scale = 1.5,
    alignment = alignment, use_rich_text = true}
end
place("electric-energy-interface", -15, -8)
place("substation", -10, -3)
place("substation", 6, -3)
local seeds = place("passive-provider-chest", -3.5, -0.5)
seeds.insert{name = "tree-seed", count = 100}
local harvest = place("storage-chest", 3.5, -0.5)
local station = place("agrobot-station-small", 0, 0)
station.energy = 300000000
station.get_inventory(defines.inventory.roboport_robot).insert{name = "construction-robot", count = 20}
label(-0.6, -2.2, {"agrobot-demo.seeds"}, "right")
label(0.6, -2.2, {"agrobot-demo.harvest"}, "left")
storage.demo = {seeds = seeds, harvest = harvest}
