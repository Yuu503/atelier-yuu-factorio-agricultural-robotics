-- 3 種のステーションの大きさと畑の範囲。範囲の枠と見出しは、撮影で描き足した注記。
local STATIONS = {
  {name = "agrobot-station-small", x = -56, half = 12, title = "Small  24x24"},
  {name = "agrobot-station-medium", x = -20, half = 20, title = "Medium  40x40"},
  {name = "agrobot-station-large", x = 36, half = 32, title = "Large  64x64"},
}

return {
  size = {1280, 660}, zoom = 0.27, radius = 80,
  start = 60, stop = 61,
  ticks = 120,
  build = function(surface, force, place)
    for _, s in ipairs(STATIONS) do
      place(s.name, s.x, 0)
      rendering.draw_rectangle{surface = surface, color = {0.6, 0.9, 0.5}, width = 6, filled = false,
        left_top = {s.x - s.half, -s.half}, right_bottom = {s.x + s.half, s.half}}
      rendering.draw_text{surface = surface, target = {s.x, -s.half - 4}, text = s.title, color = {1, 1, 1},
        scale = 7, alignment = "center", vertical_alignment = "middle"}
    end
  end,
}
