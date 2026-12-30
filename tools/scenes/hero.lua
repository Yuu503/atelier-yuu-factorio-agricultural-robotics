-- 紹介の最初の 1 枚: 左から「植える」「育つ」「刈る」を 3 台の小型ステーションで同時に見せる (木、ユマコ、ゼリー)。
local FIELDS = {
  {x = -27, seed = "tree-seed", tile = "grass-1", title = "Plant"},
  {x = 0, seed = "yumako-seed", tile = "artificial-yumako-soil", title = "Grow"},
  {x = 27, seed = "jellynut-seed", tile = "artificial-jellynut-soil", title = "Harvest"},
}

local function station(surface, field)
  local function place(name, x, y)
    return surface.create_entity{name = name, position = {x, y}, force = game.forces.player, raise_built = true}
  end
  place("passive-provider-chest", field.x - 2.5, -0.5).insert{name = field.seed, count = 200}
  place("storage-chest", field.x + 2.5, -0.5)
  local s = place("agrobot-station-small", field.x, 0)
  s.energy = 300000000
  s.get_inventory(defines.inventory.roboport_robot).insert{name = "construction-robot", count = 30}
end

local function grow(surface, x, after)  -- x の畑の植物を、after tick ほどで育ち切らせる
  for _, plant in pairs(surface.find_entities_filtered{type = "plant", area = {{x - 13, -13}, {x + 13, 13}}}) do
    plant.tick_grown = game.tick + after + math.floor(math.abs(plant.position.x * 7 + plant.position.y * 13)) % 60
    remote.call("agricultural-robotics", "regrown", plant)
  end
end

return {
  size = {1280, 540}, zoom = 0.5, radius = 64,
  start = 840, stop = 841,
  ticks = 870,
  build = function(surface, force, place)
    force.worker_robots_speed_modifier = 2
    local tiles = {}
    for _, field in ipairs(FIELDS) do
      for x = field.x - 12, field.x + 11 do
        for y = -12, 11 do tiles[#tiles + 1] = {name = field.tile, position = {x, y}} end
      end
    end
    surface.set_tiles(tiles)
    -- 電源の本体は画面の外に置き、各畑の電柱へつなぐ。
    place("electric-energy-interface", 0, -34)
    for x = -28, 28, 14 do place("substation", x, -30) end
    for _, field in ipairs(FIELDS) do
      place("substation", field.x + 6, -15)
      rendering.draw_text{surface = surface, target = {field.x, -14.8}, text = field.title, color = {1, 1, 1},
        scale = 5, alignment = "center", vertical_alignment = "middle"}
    end
    station(surface, FIELDS[2])
    station(surface, FIELDS[3])
  end,
  at = {
    [420] = function(surface) grow(surface, 27, 300) grow(surface, 0, 440) end,
    [600] = function(surface) station(surface, FIELDS[1]) end,
  },
  report = function(surface)
    local counts = {}
    for _, field in ipairs(FIELDS) do
      counts[#counts + 1] = surface.count_entities_filtered{type = "plant", area = {{field.x - 13, -13}, {field.x + 13, 13}}}
    end
    return "plants " .. table.concat(counts, " / ")
  end,
}
