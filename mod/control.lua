-- 農業ステーション: 植えられる場所に苗の予約を置き、育った植物に解体の印を付ける。作業は本体の建設ロボット。
-- 建物の勢力は変えない (アップグレードや置き換えは本体のまま使える)。
-- MOD は予約を置くことと解体を指示することだけを、出来事の時に行う。ロボットは探さず、割り振らない。
local cutter = require("cut")
local cell = cutter.cell

local SPROUT = "agrobot-sprout-"
local DEFAULT_PLOT = 2
local VISIT = 30       -- この間隔で、農場を 1 つ見回る
local PLACE = 200      -- 1 回の見回りで置く予約の上限
local LOOK = 400       -- 1 回の見回りで調べる空き区画の上限
local RETRY = 3600     -- 塞がっていた区画をもう一度調べる間隔 (tick)
local ORDERED = 60     -- 網の予約の合計を数え直す間隔 (tick)
local BUDGET = 4000    -- 1 tick に区画の切り出しへ使う量 (目安はマイクロ秒)

local cache
local function registry()
  cache = cache or prototypes.mod_data["agricultural-robotics"].data
  return cache
end

-- 畑を持つ建物の名前は、登録表だけから知る。
local function registered(kind)
  local out = {}
  for name in pairs(registry()[kind] or {}) do
    if prototypes.entity[name] then out[name] = true end
  end
  return out
end
local STATIONS = registered("stations")

-- 区画の一辺。品質の植物を別の試作品にする MOD の分は、元の植物の大きさを使う。
-- 登録が無ければ 2。当たり判定が 2 マスを超える植物は、収まる大きさにする (区画のキーの都合で 15 まで)。
local function plot_size(name)
  local sizes = registry().plant_sizes or {}
  if sizes[name] then return sizes[name] end
  local proto = prototypes.entity[name]
  if not proto then return DEFAULT_PLOT end
  if sizes[proto.fast_replaceable_group] then return sizes[proto.fast_replaceable_group] end
  local box = proto.collision_box
  local width = math.max(box.right_bottom.x - box.left_top.x, box.right_bottom.y - box.left_top.y)
  return math.min(15, math.max(DEFAULT_PLOT, math.ceil(width - 0.01)))
end

-- 植物と、その種の一覧 (名前順)。
local plant_list
local function plants()
  if plant_list then return plant_list end
  plant_list = {}
  local excluded = registry().excluded_plants or {}
  for name, proto in pairs(prototypes.get_entity_filtered{{filter = "type", type = "plant"}}) do
    local sprout = prototypes.entity[SPROUT .. name]
    if sprout and not excluded[name] then
      plant_list[#plant_list + 1] = {name = name, proto = proto, seed = sprout.items_to_place_this[1].name, size = plot_size(name)}
    end
  end
  table.sort(plant_list, function(a, b) return a.name < b.name end)
  return plant_list
end

local restrictions = {}
local function restriction(plant)
  local set = restrictions[plant.name]
  if set then return set end
  set = {}
  restrictions[plant.name] = set
  local spec = plant.autoplace_specification
  for _, r in pairs(spec and spec.tile_restriction or {}) do set[type(r) == "string" and r or r.first] = true end
  return set
end

-- 畑になるタイル: どれかの植物が本体で育つ地面と、登録表の soils。「タイル名 → 組」。
local field_cache
local function field_tiles()
  if field_cache then return field_cache end
  local users = {}
  local function add(tile, user)
    if not prototypes.tile[tile] then return end
    users[tile] = users[tile] or {}
    table.insert(users[tile], user)
  end
  for _, p in ipairs(plants()) do
    for tile in pairs(restriction(p.proto)) do add(tile, p.name) end
  end
  for tile, grass in pairs(registry().soils) do add(tile, grass and "+grass" or "+") end
  field_cache = {names = {}, group = {}}
  for tile, list in pairs(users) do
    field_cache.names[#field_cache.names + 1] = tile
    field_cache.group[tile] = table.concat(list, ",")
  end
  table.sort(field_cache.names)
  -- 組 → そこで植えられる植物 (soil_fits と同じ決め方)。
  field_cache.allows = {}
  for _, tile in ipairs(field_cache.names) do
    local group = field_cache.group[tile]
    local set = field_cache.allows[group] or {}
    field_cache.allows[group] = set
    for _, p in ipairs(plants()) do
      local allowed = restriction(p.proto)
      local any = next(allowed) == nil
      if any or allowed[tile] or ((any or allowed["grass-1"]) and registry().soils[tile]) then set[p.name] = true end
    end
  end
  -- タイルごとの、そこで育つ植物の区画の大きさ。大きい順に切る。
  field_cache.sizes = {}
  local found = {}
  for _, p in ipairs(plants()) do
    local allowed = restriction(p.proto)
    local any = next(allowed) == nil
    local grass = any or allowed["grass-1"]
    for _, tile in ipairs(field_cache.names) do
      if any or allowed[tile] or (grass and registry().soils[tile]) then
        field_cache.sizes[p.size] = field_cache.sizes[p.size] or {}
        field_cache.sizes[p.size][tile] = true
      end
    end
  end
  for size in pairs(field_cache.sizes) do found[#found + 1] = size end
  table.sort(found, function(a, b) return a > b end)
  field_cache.order = found
  return field_cache
end

local function soil_fits(surface, plot, plant)
  local allowed = restriction(plant)
  local any = next(allowed) == nil
  local grass = any or allowed["grass-1"]
  local field = field_tiles().group
  for x = plot.x, plot.x + plot.size - 1 do
    for y = plot.y, plot.y + plot.size - 1 do
      local name = surface.get_tile(x, y).name
      if not (field[name] and (any or allowed[name] or (grass and registry().soils[name]))) then return false end
    end
  end
  return true
end

-- 惑星の条件 (気圧など) は本体の決まりを守る。
local function grows_on(surface, plant)
  for _, c in pairs(plant.surface_conditions or {}) do
    local value = surface.get_property(c.property)
    if value < c.min or value > c.max then return false end
  end
  return true
end

---------------------------------------------------------------- 区画

-- storage.claim はマスの持ち主の農場、storage.used は予約か植物があるマス。
-- どちらも 地表 → 32x32 マスの塊 → マス の順の表。大きい 1 つの表は、作り直しの度に長く止まる。
local floor = math.floor
local function get_cell(grid, surface_index, x, y)
  local surface = grid[surface_index]
  local chunk = surface and surface[floor(x / 32) * 131072 + floor(y / 32)]
  return chunk and chunk[(x % 32) * 32 + y % 32]
end

local function set_cell(grid, surface_index, x, y, value)
  local surface = grid[surface_index]
  if not surface then surface = {} grid[surface_index] = surface end
  local key = floor(x / 32) * 131072 + floor(y / 32)
  local chunk = surface[key]
  if not chunk then chunk = {} surface[key] = chunk end
  chunk[(x % 32) * 32 + y % 32] = value
end

-- 区画のキー。大きさの違う区画は、中心のマスが同じになりうる。
local function plot_key(size, x, y) return cell(x, y) * 16 + size end

local function each_cell(plot, f)
  for x = plot.x, plot.x + plot.size - 1 do for y = plot.y, plot.y + plot.size - 1 do f(x, y) end end
end

local function claim(surface_index, plot, value)
  each_cell(plot, function(x, y) set_cell(storage.claim, surface_index, x, y, value) end)
end

local function use(surface_index, plot, value)
  each_cell(plot, function(x, y) set_cell(storage.used, surface_index, x, y, value) end)
end

-- 大きさの違う区画は重なるので、予約の前に空きを確かめる。
local function free(farm, plot)
  for x = plot.x, plot.x + plot.size - 1 do for y = plot.y, plot.y + plot.size - 1 do
    if get_cell(storage.used, farm.surface_index, x, y) then return false end
  end end
  return true
end

local function claimed(farm, plot)
  for x = plot.x, plot.x + plot.size - 1 do for y = plot.y, plot.y + plot.size - 1 do
    local owner = get_cell(storage.claim, farm.surface_index, x, y)
    if owner and owner ~= farm.id then return true end
  end end
  return false
end

-- マスを含む、その台の区画。
local function plot_at(farm, x, y)
  for _, size in ipairs(field_tiles().order) do
    -- キーは区画の中心のマス (左上 + floor(size / 2))。
    local back, ahead = size - 1 - floor(size / 2), floor(size / 2)
    for cx = x - back, x + ahead do for cy = y - back, y + ahead do
      local plot = farm.plots[plot_key(size, cx, cy)]
      if plot and x >= plot.x and x < plot.x + size and y >= plot.y and y < plot.y + size then return plot end
    end end
  end
end

local function center(plot) return {plot.x + plot.size / 2, plot.y + plot.size / 2} end

local function watch(entity, farm, key)
  storage.watch[script.register_on_object_destroyed(entity)] = {farm = farm.id, plot = key}
end

-- 1 本の植物に予定は 1 つ。storage.due に古い予定が残っていても、storage.when と違う時刻の物は読み飛ばす。
local function mark(tree, tick)
  local due = math.max(tick + 1, tree.tick_grown)
  local number = script.register_on_object_destroyed(tree)
  if storage.when[number] == due then return end
  storage.when[number] = due
  local list = storage.due[due]
  if not list then list = {} storage.due[due] = list end
  list[#list + 1] = tree
end

local function occupy(farm, key, plot, entity, state)
  plot.state, plot.entity = state, entity
  use(farm.entity.surface.index, plot, true)
  watch(entity, farm, key)
end

local function adopt(farm, key, plot, tree)
  occupy(farm, key, plot, tree, "plant")
  mark(tree, game.tick)
end

-- 扱う植物か。種の無い物と、登録表で除いた物には、植えも刈りもしない。
local function handled(name)
  return prototypes.entity[SPROUT .. name] ~= nil and not (registry().excluded_plants or {})[name]
end

-- 区画に収まらない植物 (区切りがずれた物、手や農業タワーが植えた物) も、範囲内なら育った時に刈る。
local function stray(tree)
  if not handled(tree.name) then return end
  local number = script.register_on_object_destroyed(tree)  -- 同じ実体なら同じ番号
  if storage.watch[number] or storage.stray[number] then return end
  storage.stray[number] = true
  mark(tree, game.tick)
end

local function covering(surface, p)
  for _, farm in pairs(storage.farms) do
    local e = farm.entity
    if e.valid and e.surface == surface then
      local r, c = e.prototype.construction_radius, e.position
      if math.abs(p.x - c.x) <= r and math.abs(p.y - c.y) <= r then return farm end
    end
  end
end

local function network(farm)
  local n = farm.entity.logistic_network
  return n and n.valid and n or nil
end

-- 種の指定で外されているか。回路指定の時は、信号に種がある物だけを植える。
local function unchosen(farm, name, seed)
  if farm.circuit then return not farm.signals[seed] end
  return farm.denied[name]
end

-- その植物を植えないか。停止中はどれも植えない (収穫は続ける)。
local function off(farm, name, seed)
  return farm.paused or unchosen(farm, name, seed)
end

-- 網は台で共有するので、予約は同じ網の台の分を合わせて数える。合計は storage に置き、間をおいて数え直す。
local function ordered(net)
  local id = net.network_id
  local entry = storage.ordered[id]
  if entry and game.tick - entry.tick < ORDERED then return entry.seeds end
  if not storage.ordered[id] then  -- 網の番号は作り直しで変わる。使われなくなった番号の控えは消す。
    for other, old in pairs(storage.ordered) do
      if game.tick - old.tick > 3600 then storage.ordered[other] = nil end
    end
  end
  entry = {tick = game.tick, seeds = {}}
  storage.ordered[id] = entry
  for _, farm in pairs(storage.farms) do
    local other = farm.entity.valid and network(farm)
    if other and other.network_id == id then
      for seed, count in pairs(farm.pending) do entry.seeds[seed] = (entry.seeds[seed] or 0) + count end
    end
  end
  return entry.seeds
end

-- 種はどの品質でも使う (育つのはノーマル。本体の農業タワーと同じ)。低い品質から使う。
local quality_list
local function qualities()
  if not quality_list then
    quality_list = {}
    for name, q in pairs(prototypes.quality) do
      if not q.hidden then quality_list[#quality_list + 1] = {name = name, level = q.level} end
    end
    table.sort(quality_list, function(a, b) return a.level < b.level end)
  end
  return quality_list
end

-- 予約の数を数える鍵。ノーマルは種の名前のまま (前の版の記録がそのまま使える)。
local function tally(seed, quality)
  if not quality or quality == "normal" then return seed end
  return seed .. "|" .. quality
end

-- 予約にまだ使われていない種の数。品質ごとの内訳つき。
local function stock(net, seed)
  local out, used = {total = 0}, ordered(net)
  for _, q in ipairs(qualities()) do
    local count = net.get_item_count{name = seed, quality = q.name} - (used[tally(seed, q.name)] or 0)
    if count > 0 then
      out[#out + 1] = {quality = q.name, count = count}
      out.total = out.total + count
    end
  end
  return out
end

-- 今植えられる植物と、種の残り。区画に触る前にここで絞る。
-- farm.possible は、この地表と畑の地面で育つ植物 (切り出しの時に決める)。
local function ready(farm, net)
  local list, left = {}, {}
  for _, p in ipairs(plants()) do
    if farm.possible and farm.possible[p.name] and not off(farm, p.name, p.seed) then
      local count = left[p.seed] or stock(net, p.seed)
      if count.total > 0 then
        list[#list + 1] = p
        left[p.seed] = count
      end
    end
  end
  return list, left
end

-- 網であと何件、まだ植えたことのない区画へ予約を置けるか。0 は上限なし。
-- 最初の植え付けは予約が何万件にもなり、本体の建設の順番待ちを埋めるので抑える。
-- 一度植えた区画 (plot.grown) の植え直しは抑えない。予約が少ないと、充電中のロボットが多い時に植え直りが追いつかない。
local function ghost_room(net)
  local limit = settings.global["agrobot-ghost-limit"].value
  if limit == 0 then return math.huge end
  for _, count in pairs(ordered(net)) do limit = limit - count end
  return limit
end

-- 手の空いた建設ロボットで引き受けられる予約の数。これより多く置くと、本体が「建設ロボット不足」の警告を出し、
-- ほかの建設も順番待ちになる。予約済みでまだ建っていない分は、全部の台数から引く (割り当て前の分も数えるため)。
local function robot_room(net)
  local waiting = 0
  for _, count in pairs(ordered(net)) do waiting = waiting + count end
  return math.min(net.available_construction_robots, net.all_construction_robots - waiting)
end

-- 返り値は「予約を置けたか」「この区画に育つ種が在庫にあるか」。
local function sprout(farm, key, plot, net, list, left)
  local s = farm.entity.surface
  local allows = field_tiles().allows[plot.soil or ""]
  if not allows then return false, false end
  local count = #list
  local any = false
  local room
  for i = 1, count do
    local index = (farm.turn + i - 1) % count + 1
    local p = list[index]
    if p.size == plot.size and allows[p.name] and left[p.seed].total > 0 and soil_fits(s, plot, p.proto) then
      any = true
      if room == nil then room = free(farm, plot) end
      local position = center(plot)
      -- 利用者の建設予約がある区画には置かない。当たりの判定は ghost を見ないので、建った苗が予約を消してしまう。
      if room and s.count_entities_filtered{type = "entity-ghost", limit = 1,
          area = {{plot.x + 0.1, plot.y + 0.1}, {plot.x + plot.size - 0.1, plot.y + plot.size - 0.1}}} == 0
        and s.can_place_entity{name = p.name, position = position, force = "neutral"}
        -- 予約がロボットに建てられる場所か。木や岩に重なる所に置くと、ロボットが建てられずに止まる。
        and s.can_place_entity{name = SPROUT .. p.name, position = position, force = farm.entity.force,
          build_check_type = defines.build_check_type.ghost_revive} then
        local seeds, pick = left[p.seed], nil
        for _, one in ipairs(seeds) do if one.count > 0 then pick = one break end end
        local ghost = s.create_entity{name = "entity-ghost", inner_name = SPROUT .. p.name, position = position, force = farm.entity.force,
          quality = pick.quality}
        if ghost then
          farm.turn = index
          pick.count, seeds.total = pick.count - 1, seeds.total - 1
          local counted = tally(p.seed, pick.quality)
          farm.pending[counted] = (farm.pending[counted] or 0) + 1
          local total = ordered(net)
          total[counted] = (total[counted] or 0) + 1
          plot.seed, plot.plant, plot.quality = p.seed, p.name, pick.quality
          occupy(farm, key, plot, ghost, "ghost")
          return true, true
        end
      end
    end
  end
  return false, any
end

-- 空いた区画の順番待ち。全部の区画を見回らない。
-- 区画の数の長さの輪で持つ。番号が増え続ける表にすると、回すたびに表の作り直しが走って重い。
local function push(farm, plot)
  if plot.queued or not farm.cap then return end
  plot.queued = true
  farm.queue[(farm.tail - 1) % farm.cap + 1] = plot.key
  farm.tail = farm.tail + 1
end

-- 今の指定で、この区画に植える植物があるか。種の在庫は見ない (在庫は変わりやすい)。
local function wants(farm, plot)
  if farm.paused or not farm.entity.valid then return false end
  local allows = field_tiles().allows[plot.soil or ""]
  if not allows then return false end
  local surface = farm.entity.surface
  for _, p in ipairs(plants()) do
    if p.size == plot.size and allows[p.name] and not unchosen(farm, p.name, p.seed) and grows_on(surface, p.proto) then return true end
  end
  return false
end

local function settle(farm, plot)
  if plot.state == "ghost" and plot.seed then
    local counted = tally(plot.seed, plot.quality)
    farm.pending[counted] = math.max(0, (farm.pending[counted] or 1) - 1)
  end
  if plot.state ~= "empty" then use(farm.surface_index, plot, nil) end
  plot.state, plot.entity, plot.seed, plot.quality = "empty", nil, nil, nil
  push(farm, plot)
  if not wants(farm, plot) then farm.handover = true end
end

local function drop(farm, key, plot)
  local e = plot.entity
  if e and e.valid then
    if plot.state == "ghost" then e.destroy()
    elseif plot.state == "plant" then e.cancel_deconstruction(farm.entity.force) end
  end
  settle(farm, plot)
  claim(farm.surface_index, plot, nil)
  farm.plots[key] = nil
end

-- 範囲の地面から区画を切り直す。置いてある予約と植物の区画はそのまま。
-- 大型 1 台を 1 tick で切ると画面が止まるので、途中の状態を farm.job に持ち、1 tick に BUDGET ずつ進める。
-- 切り直している間も、今の区画で植え直しと刈り取りは続く。その間に地面が変わったら、後でもう一度切る。
local function request(farm)
  if farm.job then return end
  farm.dirty = false
  local p, r = farm.entity.position, farm.entity.prototype.construction_radius
  local x0, y0 = math.floor(p.x - r), math.floor(p.y - r)
  farm.job = {phase = "read", x0 = x0, y0 = y0, x1 = math.ceil(p.x + r) - 1, y1 = math.ceil(p.y + r) - 1,
    row = y0, tiles = {}, n = 1, list = {}, seen = {}, at = 1}
  storage.scans[#storage.scans + 1] = farm.id
end

local ROWS = 8  -- 地面は、この行数ずつ読む

local phases = {}

function phases.read(farm, job)
  local s, field = farm.entity.surface, field_tiles()
  if #field.names > 0 then
    local found = s.find_tiles_filtered{area = {{job.x0, job.row}, {job.x1 + 1, math.min(job.row + ROWS, job.y1 + 1)}}, name = field.names}
    for _, tile in pairs(found) do
      local name, q = tile.name, tile.position
      for _, size in ipairs(field.order) do
        if field.sizes[size][name] then
          local tiles = job.tiles[size]
          if not tiles then tiles = {} job.tiles[size] = tiles end
          tiles[cell(q.x, q.y)] = field.group[name]
        end
      end
    end
  end
  job.row = job.row + ROWS
  if job.row > job.y1 then job.phase = "cut" end
  return (job.x1 - job.x0 + 1) * ROWS * 3
end

-- 植物の大きさごとに切る。
function phases.cut(farm, job, budget)
  local size = field_tiles().order[job.n]
  if not size then job.phase = "register" return 0 end
  local tiles = job.tiles[size]
  if not tiles then job.n = job.n + 1 return 0 end
  job.cut = job.cut or cutter.new(tiles, size, job.x0, job.y0, job.x1, job.y1)
  local units = math.max(1, math.floor(budget / 1.3))
  local left, done = cutter.step(job.cut, units)
  if done then
    for _, plot in pairs(job.cut.plots) do job.list[#job.list + 1] = plot end
    job.cut, job.n = nil, job.n + 1
  end
  return (units - math.max(0, left)) * 1.3
end

-- 重なる相手がどれも、そこを空けたまま使わない指定なら、区画を譲り受ける (同じ勢力だけ)。
local function take(farm, new)
  if not wants(farm, new) then return false end
  local theirs = {}
  for x = new.x, new.x + new.size - 1 do for y = new.y, new.y + new.size - 1 do
    local id = get_cell(storage.claim, farm.surface_index, x, y)
    if id and id ~= farm.id then
      local owner = storage.farms[id]
      local plot = owner and owner.entity.valid and owner.entity.force == farm.entity.force and plot_at(owner, x, y)
      if not plot or plot.state ~= "empty" or wants(owner, plot) then return false end
      theirs[plot] = owner
    end
  end end
  for plot, owner in pairs(theirs) do drop(owner, plot.key, plot) end
  return true
end

function phases.register(farm, job)
  local plot = job.list[job.at]
  if not plot then job.phase = "drop" return 0 end
  job.at = job.at + 1
  local size = plot.size
  local key = plot_key(size, math.floor(plot.x + size / 2), math.floor(plot.y + size / 2))
  job.seen[key] = true
  if farm.plots[key] then farm.plots[key].soil = plot.group return 3 end
  local new = {key = key, x = plot.x, y = plot.y, size = size, soil = plot.group, state = "empty"}
  if claimed(farm, plot) and not take(farm, new) then return 3 end
  farm.plots[key] = new
  claim(farm.surface_index, new, farm.id)
  local tree = farm.entity.surface.find_entities_filtered{type = "plant", position = center(new), limit = 1}[1]
  if tree and handled(tree.name) and plot_size(tree.name) == size and free(farm, new) then adopt(farm, key, new, tree) end
  return 25
end

function phases.drop(farm, job)
  local keys, dropped = {}, false
  for key, plot in pairs(farm.plots) do
    if not job.seen[key] and plot.state ~= "plant" then drop(farm, key, plot) dropped = true
    else keys[#keys + 1] = key end
  end
  -- 大きい区画から埋める。
  table.sort(keys, function(a, b)
    local x, y = farm.plots[a].size, farm.plots[b].size
    if x ~= y then return x > y end
    return a < b
  end)
  job.keys, job.at, job.list, job.seen, job.tiles = keys, 1, nil, nil, nil
  job.phase = dropped and "claim" or "queue"
  return BUDGET
end

-- 切り直しで消した区画と重なるマスの持ち主を戻す。
function phases.claim(farm, job)
  local key = job.keys[job.at]
  if not key then job.phase = "queue" return 0 end
  job.at = job.at + 1
  local plot = farm.plots[key]
  if plot then claim(farm.surface_index, plot, farm.id) end
  return 8
end

function phases.queue(farm, job)
  local s, field = farm.entity.surface, field_tiles()
  -- この地表と地面で育つ植物。育たない種だけがある時に、区画を調べ直さないため。
  local soils = {}
  for _, plot in pairs(farm.plots) do
    if plot.soil then
      soils[plot.size] = soils[plot.size] or {}
      soils[plot.size][plot.soil] = true
    end
  end
  farm.possible = {}
  for _, p in ipairs(plants()) do
    for soil in pairs(soils[p.size] or {}) do
      if field.allows[soil] and field.allows[soil][p.name] and grows_on(s, p.proto) then farm.possible[p.name] = true break end
    end
  end
  local queue = {}
  farm.cap = math.max(1, #job.keys)
  for i = 1, farm.cap do queue[i] = false end
  farm.queue, farm.head, farm.tail, farm.blocked = queue, 1, 1, {}
  for _, key in ipairs(job.keys) do
    local plot = farm.plots[key]
    if plot then
      plot.queued = false
      if plot.state == "empty" then push(farm, plot) end
    end
  end
  job.trees = s.find_entities_filtered{type = "plant", area = {{job.x0, job.y0}, {job.x1 + 1, job.y1 + 1}}}
  job.phase, job.at, job.keys = "stray", 1, nil
  return BUDGET
end

function phases.stray(farm, job)
  local tree = job.trees[job.at]
  if not tree then farm.job = nil return 0 end
  job.at = job.at + 1
  if tree.valid then stray(tree) end
  return 5
end

-- 頼まれた順に 1 台ずつ、この tick の分だけ進める。
local function work()
  local budget = BUDGET
  while budget > 0 and storage.scans[1] do
    local farm = storage.farms[storage.scans[1]]
    if farm and farm.job and farm.entity.valid then
      budget = budget - phases[farm.job.phase](farm, farm.job, budget)
    else
      table.remove(storage.scans, 1)
    end
  end
end

---------------------------------------------------------------- 見回り

local function fill(farm)
  local net = network(farm)
  if not net then return end
  if game.tick >= (farm.retry or 0) then
    farm.retry = game.tick + RETRY
    for _, plot in ipairs(farm.blocked) do
      if farm.plots[plot.key] == plot and plot.state == "empty" then push(farm, plot) end
    end
    farm.blocked = {}
  end
  local robots = math.min(PLACE, robot_room(net))
  if robots <= 0 then return end
  local room = ghost_room(net)
  local list, left = ready(farm, net)
  if #list == 0 then return end
  local placed, looked = 0, 0
  while farm.head < farm.tail and looked < LOOK and placed < robots do
    local slot = (farm.head - 1) % farm.cap + 1
    local key = farm.queue[slot]
    farm.queue[slot] = false
    farm.head = farm.head + 1
    looked = looked + 1
    local plot = farm.plots[key]
    if plot then
      plot.queued = false
      if plot.state == "empty" and not plot.grown and room <= 0 then push(farm, plot)  -- 上限: 順番を後ろへ
      elseif plot.state == "empty" then
        local done, any = sprout(farm, key, plot, net, list, left)
        if done then
          placed = placed + 1
          if not plot.grown then room = room - 1 end
        elseif any then farm.blocked[#farm.blocked + 1] = plot  -- 木や岩などで塞がっている
        else push(farm, plot) end  -- この区画に育つ種を待つ
      end
    end
  end
end

local function cancel(farm)
  for _, plot in pairs(farm.plots) do
    if plot.state == "ghost" and plot.entity.valid and off(farm, plot.plant, plot.seed) then plot.entity.destroy() end
  end
end

-- 範囲が重なる台に、区画を切り直させる (使わなくなった区画を引き取れるように)。自分も含む。
-- 回路の信号や収穫で何度も呼ばれるので、10 秒は間をあける。待たせた分は見回りで行う。
local function handover(farm)
  if game.tick < (farm.handover_after or 0) then farm.handover = true return end
  farm.handover, farm.handover_after = nil, game.tick + 600
  for _, other in pairs(storage.farms) do
    local reach = (other.radius or 0) + (farm.radius or 0)
    if other.surface_index == farm.surface_index and math.abs(other.x - farm.x) < reach and math.abs(other.y - farm.y) < reach then
      other.dirty = true
      request(other)
    end
  end
end

local function reconsider(farm)
  cancel(farm)
  handover(farm)
  farm.retry = 0  -- 塞がっていた区画も順番待ちに戻す。地面は変わっていないので切り直さない
end

---------------------------------------------------------------- 回路の指定

local RED, GREEN = defines.wire_connector_id.circuit_red, defines.wire_connector_id.circuit_green
local NONE = defines.control_behavior.roboport.read_items_mode.none
-- 在庫の読み取りの指定に使える値。設計図のタグは書き換えられるので、型だけでなく値も確かめる。
local READ_MODES = {}
for _, value in pairs(defines.control_behavior.roboport.read_items_mode) do READ_MODES[value] = true end

-- ステーション自身が在庫を回路に出すと、箱にある種が全部指定になるので、回路指定の間は出さない。
local function mute(farm)
  local behavior = farm.entity.get_or_create_control_behavior()
  if behavior.read_items_mode ~= NONE then
    farm.read_before = behavior.read_items_mode
    behavior.read_items_mode = NONE
  end
end

-- 信号を読み、指定が変わったら予約を取り消す。変わったかを返す。
local function read_signals(farm)
  if not (farm.circuit and farm.entity.valid) then return false end
  mute(farm)
  local seeds = {}
  for _, one in ipairs(farm.entity.get_signals(RED, GREEN) or {}) do
    if one.count > 0 and (one.signal.type or "item") == "item" then seeds[one.signal.name] = true end
  end
  local changed = false
  for name in pairs(seeds) do if not farm.signals[name] then changed = true end end
  for name in pairs(farm.signals) do if not seeds[name] then changed = true end end
  if changed then
    farm.signals = seeds
    cancel(farm)
  end
  return changed
end

local function set_circuit(farm, on)
  if (farm.circuit or false) == on then return end
  farm.circuit, farm.signals = on, {}
  if on then
    read_signals(farm)
  else
    if READ_MODES[farm.read_before] then farm.entity.get_or_create_control_behavior().read_items_mode = farm.read_before end
    farm.read_before = nil
  end
  reconsider(farm)
end

local redraw

script.on_nth_tick(VISIT, function()
  if storage.visit and not storage.farms[storage.visit] then storage.visit = nil end
  local id, farm = next(storage.farms, storage.visit)
  if not id then id, farm = next(storage.farms) end
  storage.visit = id
  if not (farm and farm.entity.valid) then return end
  if farm.handover then handover(farm) end
  if farm.dirty then request(farm) end
  local changed = read_signals(farm)
  fill(farm)
  if changed and redraw then redraw(farm) end
end)

---------------------------------------------------------------- 出来事

-- 種の指定を変えた時: 外した植物の予約を取り消し、空いた区画を順番待ちに戻す。
local function copy(set)
  local out = {}
  for name, value in pairs(set or {}) do out[name] = value end
  return out
end

-- 建物の指定を、設計図やゴーストのタグにする。
local function tags_of(farm)
  return {["agrobot-denied"] = farm.denied, ["agrobot-paused"] = farm.paused or false, ["agrobot-circuit"] = farm.circuit or false, ["agrobot-read"] = farm.read_before}
end

local function checked(tags)
  if not tags then return nil end
  local function is(key, kind) local v = tags[key] if type(v) == kind then return v end end
  local denied, read = is("agrobot-denied", "table"), is("agrobot-read", "number")
  if denied then
    local clean = {}
    for name, value in pairs(denied) do
      if type(name) == "string" and value == true then clean[name] = true end
    end
    denied = clean
  end
  return {["agrobot-denied"] = denied, ["agrobot-paused"] = is("agrobot-paused", "boolean"),
    ["agrobot-circuit"] = is("agrobot-circuit", "boolean"), ["agrobot-read"] = READ_MODES[read] and read or nil}
end

local function add_farm(entity, tags)
  -- タグが 1 つも自分の物でなければ、無いのと同じ (重ねて置き換えた時の引き継ぎを使う)。
  tags = checked(tags)
  if tags and not next(tags) then tags = nil end
  -- 重ねて置き換えた時は、同じ位置の前の建物の指定を引き継ぐ (前の建物の撤去はこの後に届く)。
  local denied, circuit, read_before = tags and tags["agrobot-denied"], tags and tags["agrobot-circuit"], tags and tags["agrobot-read"]
  local paused = tags and tags["agrobot-paused"]
  if not tags then
    local p, surface = entity.position, entity.surface.index
    for _, old in pairs(storage.farms) do
      if old.surface_index == surface and old.x == p.x and old.y == p.y then denied, circuit, read_before, paused = old.denied, old.circuit, old.read_before, old.paused break end
    end
  end
  local farm = {name = entity.name, paused = paused or false, denied = copy(denied), circuit = circuit or false, signals = {}, read_before = read_before, x = entity.position.x, y = entity.position.y,id = entity.unit_number, entity = entity, surface_index = entity.surface.index, plots = {}, queue = {}, head = 1, tail = 1, blocked = {}, visits = 0,
    turn = 0, pending = {}, dirty = true, radius = entity.prototype.construction_radius}
  storage.farms[farm.id] = farm
  storage.removal[script.register_on_object_destroyed(entity)] = {farm = farm.id, surface = entity.surface.index, force = entity.force.name}
  request(farm)
end

local planting = false  -- 1 つの出来事の中だけで使う

local function planted(entity, tick)
  local s, p, name = entity.surface, entity.position, entity.name:sub(#SPROUT + 1)
  -- 区画の番号は中心のマス。予約を建てると別の実体になるので、位置から引く。
  local key = plot_key(plot_size(name), math.floor(p.x), math.floor(p.y))
  local owner = get_cell(storage.claim, s.index, math.floor(p.x), math.floor(p.y))
  local farm = owner and storage.farms[owner]
  local plot = farm and farm.plots[key]
  if plot then settle(farm, plot) end
  -- 地面と惑星の条件は本体の決まりを守る。合わない所に建った苗は植えずに、種を返す。
  local proto, size, force = prototypes.entity[name], plot_size(name), entity.force
  local area = {x = math.floor(p.x - size / 2 + 0.5), y = math.floor(p.y - size / 2 + 0.5), size = size}
  if not (handled(name) and grows_on(s, proto) and soil_fits(s, area, proto)) then
    local seed = entity.prototype.items_to_place_this[1].name
    local quality = entity.quality.name
    entity.destroy()
    s.spill_item_stack{position = p, stack = {name = seed, quality = quality, count = 1}, force = force, allow_belts = false}
    return
  end
  entity.destroy()
  planting = true
  local tree = s.create_entity{name = name, position = p, force = "neutral", raise_built = true}
  planting = false
  if not tree then return end
  storage.stats.planted = storage.stats.planted + 1
  -- 撤去や置き換えの直後は、後始末の前に建つことがある。
  if plot and farm.entity.valid then adopt(farm, key, plot, tree) else stray(tree) end
end

local function built(event)
  local e = event.entity or event.destination
  if not (e and e.valid) then return end
  local name = e.name
  if name == "entity-ghost" then
    if e.ghost_name:sub(1, #SPROUT) == SPROUT then e.destroy()
    else
      for _, ghost in pairs(e.surface.find_entities_filtered{area = e.bounding_box, ghost_type = "simple-entity-with-owner"}) do
        if ghost.ghost_name:sub(1, #SPROUT) == SPROUT then ghost.destroy() end
      end
    end
  elseif STATIONS[name] then
    local from = event.source and event.source.valid and storage.farms[event.source.unit_number]
    add_farm(e, from and tags_of(from) or event.tags)
  elseif name:sub(1, #SPROUT) == SPROUT then
    planted(e, event.tick)
  elseif e.type == "plant" and not planting then
    stray(e)
  end
end
local filters = {{filter = "type", type = "simple-entity-with-owner"}, {filter = "type", type = "plant"},
  {filter = "type", type = "entity-ghost"}}
for name in pairs(STATIONS) do filters[#filters + 1] = {filter = "name", name = name} end
for _, id in ipairs{"on_built_entity", "on_robot_built_entity", "script_raised_built", "script_raised_revive", "on_entity_cloned"} do
  script.on_event(defines.events[id], built, filters)
end

script.on_event(defines.events.on_tower_planted_seed, function(event)
  if event.plant and event.plant.valid then stray(event.plant) end
end)

-- 建物が無くなった (または動いた) 時の後始末。予約を消し、自分が付けた解体の印を取り消す。
local function release(id, surface_index, force_name)
  local farm = storage.farms[id]
  if not farm then return end
  local force = game.forces[force_name]
  for key, old in pairs(storage.forgotten) do  -- Undo 用の控えは 1 時間で捨てる
    if not old.tick or game.tick - old.tick > 216000 then storage.forgotten[key] = nil end
  end
  storage.forgotten[surface_index .. ":" .. farm.x .. ":" .. farm.y .. ":" .. force_name] = {tags = tags_of(farm), name = farm.name, tick = game.tick}
  for _, plot in pairs(farm.plots) do
    local e = plot.entity
    if e and e.valid then
      if plot.state == "ghost" then e.destroy()
      else
        if force then e.cancel_deconstruction(force) end
        local number = script.register_on_object_destroyed(e)
        storage.watch[number], storage.stray[number] = nil, nil  -- 次の持ち主が拾えるように
      end
    end
    claim(surface_index, plot, nil)
    if plot.state ~= "empty" then use(surface_index, plot, nil) end
  end
  storage.farms[id] = nil
  -- 区画に収まらない植物の分。ほかの台の範囲に入る物は、そのまま任せる。
  local s, r = game.get_surface(surface_index), farm.radius
  if s and r then
    for _, tree in pairs(s.find_entities_filtered{type = "plant", area = {{farm.x - r, farm.y - r}, {farm.x + r, farm.y + r}}}) do
      local number = script.register_on_object_destroyed(tree)
      local state = storage.stray[number]
      if state and not covering(s, tree.position) then
        if state == "marked" and force then tree.cancel_deconstruction(force) end
        storage.stray[number] = nil
      end
    end
  end
  -- 範囲が重なっていた台だけ切り直す (空いた所を引き取れるように)。
  for _, other in pairs(storage.farms) do
    local reach = (other.radius or 0) + (farm.radius or 0)
    if other.surface_index == surface_index and math.abs(other.x - farm.x) < reach and math.abs(other.y - farm.y) < reach then
      other.dirty = true
    end
  end
  -- 網の中だけで品質を上げると、置き換わった建物の「建った」知らせが届かないことがある。
  if s then
    for _, e in pairs(s.find_entities_filtered{type = "roboport", position = {farm.x, farm.y}}) do
      if STATIONS[e.name] and not storage.farms[e.unit_number] then add_farm(e, tags_of(farm)) break end
    end
  end
end

script.on_event(defines.events.on_object_destroyed, function(event)
  local number = event.registration_number
  storage.stray[number], storage.when[number] = nil, nil
  local removed = storage.removal[number]
  if removed then
    storage.removal[number] = nil
    release(removed.farm, removed.surface, removed.force)
    return
  end
  local watched = storage.watch[number]
  if not watched then return end
  storage.watch[number] = nil
  local farm = storage.farms[watched.farm]
  local plot = farm and farm.plots[watched.plot]
  if not plot or (plot.entity and plot.entity.valid) then return end
  local was = plot.state
  if was == "empty" then return end
  settle(farm, plot)
  if was == "plant" then
    storage.stats.harvested = storage.stats.harvested + 1
    plot.grown = true
    local net = farm.entity.valid and network(farm)
    if net and robot_room(net) > 0 then  -- 手が足りない時は、順番待ちのまま次の見回りで植える
      local list, left = ready(farm, net)
      sprout(farm, watched.plot, plot, net, list, left)
    end
  end
end)

-- 勢力の統合: 後始末に使う勢力の名前を書き換える。
script.on_event(defines.events.on_forces_merged, function(event)
  for _, removed in pairs(storage.removal) do
    if removed.force == event.source_name then removed.force = event.destination.name end
  end
end)

-- 建物を動かす MOD: 元の場所を手放して、新しい場所で登録し直す。
script.on_event(defines.events.script_raised_teleported, function(event)
  local e = event.entity
  local farm = e.valid and STATIONS[e.name] and storage.farms[e.unit_number]
  if not farm then return end
  local tags = tags_of(farm)
  release(farm.id, farm.surface_index, e.force.name)
  add_farm(e, tags)
end)

script.on_event(defines.events.on_tick, function(event)
  if storage.scans[1] then work() end
  local list = storage.due[event.tick]
  if not list then return end
  storage.due[event.tick] = nil
  for _, tree in ipairs(list) do
    local number = tree.valid and handled(tree.name) and script.register_on_object_destroyed(tree)
    if number and storage.when[number] == event.tick then
      storage.when[number] = nil
      if tree.tick_grown > event.tick then
        mark(tree, event.tick)  -- 成長の予定が変わった
      else
        local p = tree.position
        local owner = get_cell(storage.claim, tree.surface.index, math.floor(p.x), math.floor(p.y))
        local farm = owner and storage.farms[owner]
        if not (farm and farm.entity.valid) then farm = covering(tree.surface, p) end
        if not farm then storage.stray[number] = nil  -- 範囲外。後で建つステーションが拾えるようにする
        elseif tree.order_deconstruction(farm.entity.force) and storage.stray[number] then storage.stray[number] = "marked" end
      end
    end
  end
end)

-- 地面の変更は、畑かどうか (組) が変わったマスだけを見て、範囲に掛かるステーションだけ切り直す。
-- 全部を切り直すと、コンクリートを敷くたびに台数分の引っかかりが出る。
local function tiles_changed(event)
  local group, surface = field_tiles().group, game.surfaces[event.surface_index]
  local x0, y0, x1, y1
  for _, tile in pairs(event.tiles) do
    local p, old = tile.position, tile.old_tile
    -- script_raised_set_tiles には前のタイルが無いので、変わったものとして扱う。
    if not old or group[old.name] ~= group[surface.get_tile(p.x, p.y).name] then
      if not x0 then x0, y0, x1, y1 = p.x, p.y, p.x, p.y
      else x0, y0, x1, y1 = math.min(x0, p.x), math.min(y0, p.y), math.max(x1, p.x), math.max(y1, p.y) end
    end
  end
  if not x0 then return end
  for _, farm in pairs(storage.farms) do
    local e = farm.entity
    if e.valid and e.surface == surface then
      local r, c = e.prototype.construction_radius, e.position
      if x1 + 1 > c.x - r and x0 < c.x + r and y1 + 1 > c.y - r and y0 < c.y + r then farm.dirty = true end
    end
  end
end
for _, id in ipairs{"on_player_built_tile", "on_robot_built_tile", "on_player_mined_tile", "on_robot_mined_tile", "script_raised_set_tiles"} do
  script.on_event(defines.events[id], tiles_changed)
end

local function setup()
  storage.farms, storage.claim, storage.watch = storage.farms or {}, storage.claim or {}, storage.watch or {}
  storage.due, storage.removal = storage.due or {}, storage.removal or {}
  storage.used, storage.stray = storage.used or {}, storage.stray or {}
  if not storage.when then  -- 前の版の予定表からは、植物ごとに一番早い時刻を残す
    storage.when = {}
    for tick, list in pairs(storage.due) do
      for _, tree in ipairs(list) do
        if tree.valid then
          local number = script.register_on_object_destroyed(tree)
          storage.when[number] = math.min(tick, storage.when[number] or tick)
        end
      end
    end
  end
  storage.stats = storage.stats or {planted = 0, harvested = 0}
  storage.forgotten = storage.forgotten or {}  -- 撤去した建物の指定 (Undo で戻す)
  storage.ordered = storage.ordered or {}
  storage.scans = storage.scans or {}
end
script.on_init(setup)
script.on_configuration_changed(function()
  setup()
  -- マスの表は建物の区画から作り直す (0.1.0 の形からの移し替えを兼ねる)。
  storage.claim, storage.used, storage.scans = {}, {}, {}  -- 途中の切り出しは捨てて、やり直す
  for _, farm in pairs(storage.farms) do
    for _, plot in pairs(farm.plots) do
      claim(farm.surface_index, plot, farm.id)
      if plot.state ~= "empty" then use(farm.surface_index, plot, true) end
    end
  end
  for _, farm in pairs(storage.farms) do
    farm.dirty, farm.denied, farm.signals = true, farm.denied or {}, farm.signals or {}
    farm.queue, farm.head, farm.tail, farm.cap, farm.job = {}, 1, 1, nil, nil  -- 順番待ちは切り直しで作り直す
    if farm.entity.valid then farm.radius = farm.entity.prototype.construction_radius end
  end
end)

---------------------------------------------------------------- 植える種の指定

local PANEL = "agrobot-seeds"

local function draw(player, farm)
  local old = player.gui.relative[PANEL]
  if old then old.destroy() end
  if not farm then return end
  local names = {}
  for name in pairs(STATIONS) do names[#names + 1] = name end
  local frame = player.gui.relative.add{type = "frame", name = PANEL, direction = "vertical",
    caption = {"agricultural-robotics.seeds"}, tooltip = {"agricultural-robotics.seeds-hint"},
    anchor = {gui = defines.relative_gui_type.roboport_gui, position = defines.relative_gui_position.right, names = names}}
  local body = frame.add{type = "frame", style = "inside_shallow_frame_with_padding", direction = "vertical"}
  body.add{type = "checkbox", caption = {"agricultural-robotics.paused"}, tooltip = {"agricultural-robotics.paused-hint"},
    state = farm.paused or false, tags = {agrobot_paused = farm.id}}
  body.add{type = "checkbox", caption = {"agricultural-robotics.circuit"}, tooltip = {"agricultural-robotics.circuit-hint"},
    state = farm.circuit or false, tags = {agrobot_circuit = farm.id}}
  local scroll = body.add{type = "scroll-pane", horizontal_scroll_policy = "never"}
  scroll.style.maximal_height = 400  -- 植物を足す MOD で種が多くなっても、画面に収める
  local grid = scroll.add{type = "table", column_count = 4}
  for _, p in ipairs(plants()) do
    if grows_on(farm.entity.surface, p.proto) then
      grid.add{type = "sprite-button", style = "slot_button", sprite = "item/" .. p.seed, toggled = not unchosen(farm, p.name, p.seed), enabled = not farm.circuit,
        tooltip = {"", p.proto.localised_name, "\n", {"agricultural-robotics.seeds-hint"}},
        tags = {agrobot_plant = p.name, agrobot_farm = farm.id}}
    end
  end
end

-- 開いている画面を描き直す。
function redraw(farm)
  for _, player in pairs(game.connected_players) do
    if player.opened_gui_type == defines.gui_type.entity and player.opened == farm.entity then draw(player, farm) end
  end
end

local function set_paused(farm, on)
  farm.paused = on
  reconsider(farm)
  redraw(farm)
end

script.on_event(defines.events.on_gui_checked_state_changed, function(event)
  local element = event.element
  local tags = element.valid and element.tags
  local paused = tags and tags.agrobot_paused and storage.farms[tags.agrobot_paused]
  if paused and paused.entity.valid then set_paused(paused, element.state) return end
  local farm = tags and tags.agrobot_circuit and storage.farms[tags.agrobot_circuit]
  if not (farm and farm.entity.valid) then return end
  set_circuit(farm, element.state)
  redraw(farm)
end)

local function set_plant(farm, name, allowed)
  farm.denied[name] = not allowed or nil
  reconsider(farm)
  redraw(farm)  -- 同じ画面を開いている他の人の表示も合わせる
end

script.on_event(defines.events.on_gui_opened, function(event)
  local e = event.entity
  if e and e.valid and STATIONS[e.name] then
    draw(game.get_player(event.player_index), storage.farms[e.unit_number])
  end
end)

script.on_event(defines.events.on_gui_click, function(event)
  local element = event.element
  local tags = element.valid and element.tags
  local farm = tags and tags.agrobot_farm and storage.farms[tags.agrobot_farm]
  if not (farm and farm.entity.valid) then return end
  set_plant(farm, tags.agrobot_plant, farm.denied[tags.agrobot_plant] == true)
end)

-- 建物の設定の貼り付けと、設計図。
script.on_event(defines.events.on_entity_settings_pasted, function(event)
  local from, to = event.source, event.destination
  local a = from.valid and STATIONS[from.name] and storage.farms[from.unit_number]
  local b = to.valid and STATIONS[to.name] and storage.farms[to.unit_number]
  if not (a and b) then return end
  b.denied = copy(a.denied)
  b.paused = a.paused
  -- 読み取りの指定は、回路指定と組で貼り付け元に合わせる。切っている時の値は本体が写している。
  b.read_before = a.circuit and a.read_before or nil
  set_circuit(b, a.circuit or false)
  reconsider(b)
end)

script.on_event(defines.events.on_player_setup_blueprint, function(event)
  local blueprint = event.record or event.stack
  if not (blueprint and blueprint.valid) then return end
  for index, entity in pairs(event.mapping.get()) do
    local farm = entity.valid and STATIONS[entity.name] and storage.farms[entity.unit_number]
    if farm then
      -- 指定が無くても付ける (重ね貼りで元に戻せるように)。
      for name, value in pairs(tags_of(farm)) do blueprint.set_blueprint_entity_tag(index, name, value) end
    end
  end
end)

-- 建っている建物の上に設計図を重ねた時。
script.on_event(defines.events.on_blueprint_settings_pasted, function(event)
  local e, tags = event.entity, checked(event.tags)
  local farm = e and e.valid and STATIONS[e.name] and storage.farms[e.unit_number]
  if not (farm and tags and tags["agrobot-circuit"] ~= nil) then return end
  farm.denied = copy(tags["agrobot-denied"])
  farm.paused = tags["agrobot-paused"] or false
  farm.read_before = tags["agrobot-circuit"] and tags["agrobot-read"] or nil
  set_circuit(farm, tags["agrobot-circuit"])
  reconsider(farm)
  redraw(farm)
end)

-- 撤去を Undo した時のゴーストに指定を戻す。
script.on_event(defines.events.on_undo_applied, function(event)
  for _, action in pairs(event.actions) do
    if action.type == "removed-entity" and STATIONS[action.target.name] and action.surface_index then
      local p = action.target.position
      local s = game.get_surface(action.surface_index)
      local force = game.get_player(event.player_index).force.name
      local old = storage.forgotten[action.surface_index .. ":" .. p.x .. ":" .. p.y .. ":" .. force]
      local tags = old and game.tick - old.tick <= 216000 and (old.name or action.target.name) == action.target.name and old.tags
      if s and tags then
        for _, ghost in pairs(s.find_entities_filtered{position = p, ghost_name = action.target.name}) do
          if not (ghost.tags and next(ghost.tags)) then ghost.tags = tags end
        end
      end
    end
  end
end)

-- 破壊された建物のゴーストに指定を残す。
script.on_event(defines.events.on_post_entity_died, function(event)
  local farm = event.unit_number and storage.farms[event.unit_number]
  local ghost = event.ghost
  if farm and ghost and ghost.valid then ghost.tags = tags_of(farm) end
end, {{filter = "type", type = "roboport"}})

-- 困った時の切り分け: 建物にカーソルを合わせて /agrobot。
commands.add_command("agrobot", {"agricultural-robotics.status-help"}, function(command)
  local player = command.player_index and game.get_player(command.player_index)
  if not player then return end
  local e = player.selected
  local farm = e and e.unit_number and storage.farms[e.unit_number]
  if not farm then player.print({"agricultural-robotics.status-help"}) return end
  local out = {network = network(farm) ~= nil, paused = farm.paused or false, circuit = farm.circuit or false, denied = farm.denied, signals = farm.signals,
    pending = farm.pending, scanning = farm.job and farm.job.phase or false, blocked = #farm.blocked, waiting = farm.tail - farm.head, ghost = 0, plant = 0, empty = 0}
  for _, plot in pairs(farm.plots) do out[plot.state] = out[plot.state] + 1 end
  local text = serpent.line(out, {comment = false})
  log("agrobot " .. farm.id .. " " .. text)
  player.print(text)
end)

remote.add_interface("agricultural-robotics", {
  -- 植物の育つ時刻 (tick_grown) を早めた時に呼ぶ。刈る予定を入れ直す。
  regrown = function(tree)
    if tree.valid and tree.type == "plant" and handled(tree.name) then mark(tree, game.tick) end
  end,
  -- 建物に植える植物を指定する。試験と他の MOD 向け。
  set_plant = function(entity, name, allowed)
    local farm = storage.farms[entity.unit_number]
    if farm then set_plant(farm, name, allowed) end
  end,
  set_paused = function(entity, on)
    local farm = storage.farms[entity.unit_number]
    if farm then set_paused(farm, on) end
  end,
  set_circuit = function(entity, on)
    local farm = storage.farms[entity.unit_number]
    if farm then set_circuit(farm, on) end
  end,
  denied = function(entity)
    local farm = storage.farms[entity.unit_number]
    return farm and farm.denied
  end,
  stats = function()
    local out = {planted = storage.stats.planted, harvested = storage.stats.harvested, farms = 0, plots = 0, ghost = 0, plant = 0, empty = 0}
    for _, farm in pairs(storage.farms) do
      out.farms = out.farms + 1
      for _, plot in pairs(farm.plots) do
        out.plots = out.plots + 1
        out[plot.state] = out[plot.state] + 1
      end
    end
    return out
  end,
})
