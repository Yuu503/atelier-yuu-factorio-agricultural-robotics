-- 別の MOD のふりをして、大きさの違う作物 (1x1 と 3x3) と、中型の上位版を足す。
local registry = data.raw["mod-data"]["agricultural-robotics"].data

local function crop(name, half, size, growth)
  local plant = table.deepcopy(data.raw.plant["tree-plant"])
  plant.name = name
  plant.growth_ticks = growth
  plant.collision_box = {{-half, -half}, {half, half}}
  plant.selection_box = {{-size / 2, -size / 2}, {size / 2, size / 2}}
  plant.autoplace = {probability_expression = "0", tile_restriction = plant.autoplace.tile_restriction}
  local seed = table.deepcopy(data.raw.item["tree-seed"])
  seed.name, seed.plant_result, seed.place_result = name .. "-seed", name, name
  data:extend{plant, seed}
  if size < 2 then registry.plant_sizes[name] = size end  -- 大きい方は当たり判定から決まるかを見る
end
crop("test-herb", 0.3, 1, 1800)
crop("test-great-tree", 1.3, 3, 3600)

local station = table.deepcopy(data.raw.roboport["agrobot-station-medium"])
station.name = "test-station-medium-2"
station.minable.result = station.name
station.construction_radius, station.logistics_radius = 40, 40
local item = table.deepcopy(data.raw.item["agrobot-station-medium"])
item.name, item.place_result = station.name, station.name
data:extend{station, item}
registry.stations[station.name] = true
