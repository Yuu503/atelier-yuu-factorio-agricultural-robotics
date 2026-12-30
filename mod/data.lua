-- 本体の建設ロボットで植えて刈る版。建物は通常の勢力のままで、ロボステーションの一種として働く。
require("util")
-- 絵を差し替えるたびにフォルダ名を上げる (同じ名前で差し替えると、ゲームの切り抜きキャッシュが古いまま残ることがある)。
local GRAPHICS = "__agricultural-robotics__/graphics/"
local function new_icon(path) return {{icon = GRAPHICS .. path, icon_size = 64}} end
local function item(name, amount) return {type = "item", name = name, amount = amount} end

-- 品物は物流タブの 1 行にまとめ、この順に並べる。
local SUBGROUP = "agricultural-robotics"
local ORDER = {["agrobot-station-small"] = "a", ["agrobot-station-medium"] = "b", ["agrobot-station-large"] = "c"}
data:extend{{type = "item-subgroup", name = SUBGROUP, group = "logistics", order = "g-z"}}
-- ロケット 1 機 (1000kg) に載る数: 小型 20、中型 10、大型 5。指定しないとレシピから半端な数になる。
local WEIGHT = {["agrobot-station-small"] = 50000, ["agrobot-station-medium"] = 100000, ["agrobot-station-large"] = 200000}
local function placed_item(name, icons)
  return {type = "item", name = name, stack_size = 50, subgroup = SUBGROUP, order = ORDER[name], weight = WEIGHT[name],
    icons = icons, place_result = name}
end

-- 農場ステーション 3 種。中身はロボステーション。
-- tiles: 占有の一辺。radius: 畑 (建設範囲) の半径。pads と energy: 充電台の中心と 1 台の速さ (通常のロボステーションは 4 口 x 500kW)。
-- art: 本体と影の絵 (寸法と中心からのずれ)、ハッチ、待機中の動き、ロボットが出入りする点。座標は絵の寸法に合わせた値。
local PORTS = {
  {name = "agrobot-station-small", tiles = 2, radius = 12, energy = "200kW", robots = 2,
   pads = {{-0.234375, -0.6875}, {0.265625, -0.6875}},
   art = {icon = "v17/icons/station-small.png", dir = "v23/entity/", file = "station-small",
     width = 192, height = 224, shadow_width = 320, y = -0.5, stationing = {0, 0.078125}, wire = {-0.516, 0.844},
     idle = {{"idle", 20, 16, 0.671875, -0.78125, 0.25}}}},
  {name = "agrobot-station-medium", tiles = 4, radius = 20, energy = "400kW", robots = 6,
   pads = {{0.06, -1.36}, {1.56, -0.23}, {0.06, 1.13}, {-1.45, -0.23}},
   art = {icon = "v17/icons/station-medium.png", dir = "v20/entity/", file = "station-medium",
     width = 320, height = 384, shadow_width = 448, y = -0.5, stationing = {0.08, -0.25}, wire = {-1.375, 0.06},
     idle = {{"idle-fan-left", 20, 20, -0.890625, -2.09375, 0.25}, {"idle-fan-right", 20, 20, 1.109375, -2.390625, 0.25},
       {"idle-water", 80, 40, -1.359375, 1.578125, 0.25}}}},
  -- 大型は占有が広い分、充電も有利にする。受電の上限は、本体と同じ比 (充電の合計の 2.5 倍) に上げる。
  {name = "agrobot-station-large", input = "9MW", tiles = 6, radius = 32, energy = "600kW", robots = 10,
   pads = {{-1.765625, -0.921875}, {-1.765625, -0.25}, {-1.765625, 0.46875},
     {1.734375, -0.921875}, {1.734375, -0.25}, {1.734375, 0.46875}},
   art = {icon = "v17/icons/station-large.png", dir = "v21/entity/", file = "station-large",
     width = 448, height = 512, shadow_width = 576, y = -0.5, stationing = {0.0078125, -0.1640625}, wire = {-2.375, 0.27},
     idle = {{"idle-water", 128, 48, -1.78125, 2.25, 0.25}}}},
}

-- 建物の絵をまとめて設定する。
local function dress(port, art)
  local path = GRAPHICS .. art.dir .. art.file
  local function still(suffix, width, shadow)
    return {filename = path .. suffix .. ".png", width = width, height = art.height, scale = 0.5, draw_as_shadow = shadow,
      shift = {(width - art.width) / 2 / 64, art.y}}
  end
  port.base = {layers = {still("", art.width), still("-shadow", art.shadow_width, true)}}
  -- ハッチは閉から開の 8 コマ。本体の door は上下 2 枚組なので、上に 1 枚だけ描き、下は空にする。
  port.door_animation_up = {filename = path .. "-hatch.png", width = 128, height = 128, scale = 0.5,
    frame_count = 8, line_length = 8}
  port.door_animation_down = util.empty_animation(8)
  -- 待機中の動き。どれも 16 コマ。
  local layers = {}
  for i, one in ipairs(art.idle) do
    local name, width, height, x, y, speed = table.unpack(one)
    layers[i] = {filename = path .. "-" .. name .. ".png", width = width, height = height, scale = 0.5,
      line_length = 4, frame_count = 16, animation_speed = speed, shift = {x, y}}
  end
  port.base_animation = {layers = layers}
  -- 地面の設備なので、ロボットは低い位置で出入りする。
  port.stationing_offset = art.stationing
  port.spawn_and_station_height = 0
  port.stationing_render_layer_swap_height = 0.5
end

local ports = {}
for _, spec in ipairs(PORTS) do
  local half = spec.tiles / 2
  local icons = new_icon(spec.art.icon)
  local port = table.deepcopy(data.raw.roboport.roboport)
  port.name = spec.name
  port.minable = {mining_time = 0.2, result = spec.name}
  port.icon, port.icons = nil, icons
  port.collision_box = {{-half + 0.15, -half + 0.15}, {half - 0.15, half - 0.15}}
  port.selection_box = {{-half, -half}, {half, half}}
  port.drawing_box_vertical_extension = nil
  -- 同じ建物の品質違いを、手で重ねて置き換えられるようにする。
  port.fast_replaceable_group, port.next_upgrade = spec.name, nil
  -- 配線の刺さる点 (中心からのマス数)。絵の手前の配管に合わせる。端子の絵は付けない。
  local x, y = spec.art.wire[1], spec.art.wire[2]
  local function pair(dx, dy) return {red = {x + dx - 0.08, y + dy}, green = {x + dx + 0.08, y + dy}} end
  port.circuit_connector = {points = {wire = pair(0, 0), shadow = pair(0.5, 0.4)}}
  port.water_reflection = nil
  port.factoriopedia_simulation = nil
  port.construction_radius = spec.radius
  port.logistics_radius = spec.radius  -- 種と収穫物の箱は畑の中のどこに置いてもよい
  port.logistics_connection_distance = nil
  port.charging_station_count = 0
  port.charging_offsets = spec.pads
  port.charging_energy = spec.energy
  port.robot_slots_count, port.material_slots_count = spec.robots, 0  -- ロボットは 1 枠 50 体。修理パックは置かない
  if spec.input then port.energy_source.input_flow_limit = spec.input end
  -- 蓄電は本体のロボステーション (100MJ) の 3 倍。
  port.energy_source.buffer_capacity = "300MJ"
  port.recharging_animation.scale = (port.recharging_animation.scale or 1) * 0.6
  dress(port, spec.art)
  port.base_patch = util.empty_sprite()
  port.frozen_patch = nil
  ports[#ports + 1] = port
  local placed = placed_item(spec.name, icons)
  data:extend{port, placed}
end

local function recipe(name, ingredients)
  return {type = "recipe", name = name, enabled = false, energy_required = 1, ingredients = ingredients, results = {item(name, 1)}}
end
data:extend{
  recipe("agrobot-station-small", {item("steel-plate", 20), item("advanced-circuit", 10), item("agricultural-tower", 1)}),
  recipe("agrobot-station-medium", {item("roboport", 1), item("agricultural-tower", 1)}),
  recipe("agrobot-station-large", {item("roboport", 2), item("agricultural-tower", 4), item("processing-unit", 20)}),
}

local unlocks = {}
for _, name in ipairs{"agrobot-station-small", "agrobot-station-medium", "agrobot-station-large"} do
  unlocks[#unlocks + 1] = {type = "unlock-recipe", recipe = name}
end
local packs = {}
for _, name in ipairs{"automation", "logistic", "chemical", "space", "agricultural"} do
  packs[#packs + 1] = {name .. "-science-pack", 1}
end
data:extend{{type = "technology", name = "agricultural-robotics",
  icons = {{icon = GRAPHICS .. "v23/technology/agricultural-robotics.png", icon_size = 256}},
  prerequisites = {"construction-robotics", "agricultural-science-pack"}, effects = unlocks,
  unit = {count = 500, time = 60, ingredients = packs}}}

-- 登録表。別の MOD は data.lua か data-updates.lua で足せる (README の MOD リファレンス)。
-- 本体の建物も、同じ表に載せる。
data:extend{{type = "mod-data", name = "agricultural-robotics", data_type = "agricultural-robotics.registry", data = {
  -- 畑を持つ建物 (ロボステーション) の名前。畑の広さは建物の construction_radius。
  stations = {["agrobot-station-small"] = true, ["agrobot-station-medium"] = true, ["agrobot-station-large"] = true},
  -- 植物が本体で育つ地面は、登録しなくても畑になる。草地の植物をほかのタイルにも植えたい時だけ {["タイル名"] = true}。
  soils = {},
  -- 扱わない植物。Maraxsis の漁のタワーの 2 つ: 漁の株と、海溝のウーズの餌。
  excluded_plants = {["maraxsis-fishing-plant"] = true, ["maraxsis-ooozma-bait"] = true},
  -- 植物の名前 → 区画の一辺のマス数。載っていない植物は 2 (2x2)。当たり判定が 2 マスを超える植物は、収まる大きさ。
  -- 本体の木・ユマコ・ゼリーは、農業タワーと同じ密度の 3x3 (バランスのため)。
  plant_sizes = {["tree-plant"] = 3, ["yumako-tree"] = 3, ["jellystem"] = 3},
}}}

-- ゲーム内のヒント (ヒントとコツ)。連携する MOD は、同じ分類に indent = 1 で足す。
local function tip(name, order, title)
  return {type = "tips-and-tricks-item", name = name, category = "agricultural-robotics", order = order,
    is_title = title, indent = title and 0 or 1, starting_status = "unlocked",
    icons = data.raw.item["agrobot-station-small"].icons}
end
data:extend{
  {type = "tips-and-tricks-item-category", name = "agricultural-robotics", order = "z-agricultural-robotics"},
  tip("agricultural-robotics", "a", true),
  tip("agrobot-chests", "b"),
  tip("agrobot-choose", "c"),
}
-- 動く実演。自分の実行時スクリプトも読み込んで、本物の動きを見せる。
data.raw["tips-and-tricks-item"]["agricultural-robotics"].simulation = {
  init_file = "__agricultural-robotics__/simulations/farm-init.lua",
  update_file = "__agricultural-robotics__/simulations/farm-update.lua",
  mods = {"agricultural-robotics"}, checkboard = true,
}
for name, files in pairs{["agrobot-chests"] = {"chests-init", "farm-update"}, ["agrobot-choose"] = {"choose-init", "choose-update"}} do
  data.raw["tips-and-tricks-item"][name].simulation = {
    init_file = "__agricultural-robotics__/simulations/" .. files[1] .. ".lua",
    update_file = "__agricultural-robotics__/simulations/" .. files[2] .. ".lua",
    mods = {"agricultural-robotics"}, checkboard = true,
  }
end

-- ヒントの一覧の名前の前に出るアイコン (本体と同じ tag)。
for name, tag in pairs{["agricultural-robotics"] = "[item=agrobot-station-small]",
    ["agrobot-chests"] = "[item=passive-provider-chest][item=storage-chest]", ["agrobot-choose"] = "[item=tree-seed][item=yumako-seed]"} do
  data.raw["tips-and-tricks-item"][name].tag = tag
end
