-- 実演を回し続ける: 成長を早回しにし、種を足し、収穫物を捨てる。
if game.tick % 30 ~= 0 then return end
for _, tree in pairs(game.surfaces[1].find_entities_filtered{type = "plant"}) do
  if tree.tick_grown > game.tick + 360 then
    tree.tick_grown = game.tick + 240 + math.floor(math.abs(tree.position.x * 7 + tree.position.y * 13)) % 120
    remote.call("agricultural-robotics", "regrown", tree)
  end
end
local demo = storage.demo
if demo and demo.seeds.valid and demo.seeds.get_item_count("tree-seed") < 40 then
  demo.seeds.insert{name = "tree-seed", count = 60}
end
if demo and demo.harvest.valid and demo.harvest.get_item_count("wood") > 200 then
  demo.harvest.get_inventory(defines.inventory.chest).clear()
end
