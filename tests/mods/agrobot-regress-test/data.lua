-- 扱わないと登録した植物。
local plant = table.deepcopy(data.raw.plant["tree-plant"])
plant.name, plant.growth_ticks = "test-fish", 600
plant.autoplace = {probability_expression = "0", tile_restriction = plant.autoplace.tile_restriction}
local seed = table.deepcopy(data.raw.item["tree-seed"])
seed.name, seed.plant_result, seed.place_result = "test-fish-seed", plant.name, plant.name
data:extend{plant, seed}
data.raw["mod-data"]["agricultural-robotics"].data.excluded_plants[plant.name] = true

-- 別の MOD のふりをして、1x1 と 8x8 のステーションを足す。
local registry = data.raw["mod-data"]["agricultural-robotics"].data
local function station(name, base, size, radius)
  local e = table.deepcopy(data.raw.roboport[base])
  e.name, e.minable.result, e.fast_replaceable_group = name, name, name
  e.collision_box = {{-size / 2 + 0.15, -size / 2 + 0.15}, {size / 2 - 0.15, size / 2 - 0.15}}
  e.selection_box = {{-size / 2, -size / 2}, {size / 2, size / 2}}
  e.construction_radius, e.logistics_radius = radius, radius
  local item = table.deepcopy(data.raw.item[base])
  item.name, item.place_result = name, name
  data:extend{e, item}
  registry.stations[name] = true
end
station("test-station-tiny", "agrobot-station-small", 1, 8)
station("test-station-huge", "agrobot-station-large", 8, 48)
