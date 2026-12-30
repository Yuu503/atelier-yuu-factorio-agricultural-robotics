-- 植える予約になる「苗」を植物ごとに作る。建設ロボットは、苗を建てるのに必要な品 (種) を箱から運ぶ。
-- 他の MOD が足した植物も拾えるよう、最後の段で作る。
-- 登録表の値が正しくない時は、ゲーム中ではなく読み込みで、相手の名前を出して止める。
local registry = data.raw["mod-data"]["agricultural-robotics"].data
for name, size in pairs(registry.plant_sizes or {}) do
  if type(size) ~= "number" or size % 1 ~= 0 or size < 1 or size > 15 then
    error("agricultural-robotics registry: plant_sizes[" .. name .. "] must be an integer from 1 to 15, got " .. tostring(size))
  end
end
for name in pairs(registry.stations or {}) do
  if not data.raw.roboport[name] then error("agricultural-robotics registry: stations[" .. name .. "] must be a roboport") end
end
if type(registry.stations) ~= "table" or type(registry.soils) ~= "table" then
  error("agricultural-robotics registry: keep the stations and soils tables (add entries instead of replacing them)")
end
local seeds = {}  -- 植物の名前 → 種の試作品
for kind in pairs(defines.prototypes.item) do
  for name, proto in pairs(data.raw[kind] or {}) do
    local plant = proto.plant_result
    if plant and data.raw.plant[plant] and not (seeds[plant] and seeds[plant].name < name) then seeds[plant] = proto end
  end
end
for plant, seed in pairs(seeds) do
  local icons = seed.icons or {{icon = seed.icon, icon_size = seed.icon_size or 64}}
  local sizes = data.raw["mod-data"]["agricultural-robotics"].data.plant_sizes
  -- 区画の大きさ。control.lua の plot_size と同じ決め方。
  local proto = data.raw.plant[plant]
  local size = sizes[plant] or sizes[proto.fast_replaceable_group]
  if not size then
    local box = proto.collision_box or {{0, 0}, {0, 0}}
    local a, b = box.left_top or box[1], box.right_bottom or box[2]
    local width = math.max((b.x or b[1]) - (a.x or a[1]), (b.y or b[2]) - (a.y or a[2]))
    size = math.min(15, math.max(2, math.ceil(width - 0.01)))
  end
  local half = size / 2
  local layers = {}
  for i, one in ipairs(icons) do
    local size = one.icon_size or 64
    layers[i] = {filename = one.icon, size = size, scale = 32 / size, tint = one.tint}
  end
  data:extend{{type = "simple-entity-with-owner", name = "agrobot-sprout-" .. plant,
    -- 植物の名前は、試作品が決めていればそれを使う (本体の木は entity-name.tree)。
    localised_name = {"agricultural-robotics.sprout", data.raw.plant[plant].localised_name or {"entity-name." .. plant}},
    flags = {"placeable-player", "player-creation", "not-upgradable"}, hidden_in_factoriopedia = true,
    icons = table.deepcopy(icons), minable = {mining_time = 0.1},
    -- 当たり判定は植物と同じにする (植物が置ける所なら、予約も建てられる)。
    collision_box = table.deepcopy(data.raw.plant[plant].collision_box),
    collision_mask = table.deepcopy(data.raw.plant[plant].collision_mask),
    -- 予約の位置が区画の中心にそろうように、マス数は区画に合わせる (当たり判定の大きさでは、奇数の区画で半マスずれる)。
    tile_width = size, tile_height = size,
    selection_box = {{-half, -half}, {half, half}},
    placeable_by = {item = seed.name, count = 1},
    picture = {layers = layers}}}
end
