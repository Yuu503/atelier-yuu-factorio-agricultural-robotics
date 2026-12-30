-- 畑のタイルから size x size の区画を切り出す。地続きで同じ組の畑ごとに、いちばん多く取れるずらし方を選び、
-- 余ったマスにも取れるだけ足す。土の形だけで決まるので、植えても刈っても区画は動かない。
-- 広い畑を 1 tick で切ると画面が止まるので、途中の状態を job (storage に置ける表) に持ち、少しずつ進める。

-- マス目のキー。掛け数を 2 の冪 (2^22) にすると Lua の表で衝突が集中し、広い耕地の下調べが二乗で重くなる。
local STRIDE = 4000037
local function cell(x, y) return x * STRIDE + y end
local floor = math.floor

local function new(tiles, size, x0, y0, x1, y1)
  return {tiles = tiles, size = size, x0 = x0, y0 = y0, x1 = x1, y1 = y1, x = x0, y = y0,
    phase = "label", label = {}, lists = {}, stack = {}, top = 0, used = {}, plots = {}, part = 1, i = 1, count = {}}
end

-- 地続きの組ごとにマスを集める。
local function collect(job, budget)
  local tiles, label, lists, stack = job.tiles, job.label, job.lists, job.stack
  local x, y, top, x0, x1, y1 = job.x, job.y, job.top, job.x0, job.x1, job.y1
  while budget > 0 and y <= y1 do
    budget = budget - 1
    if top > 0 then
      local c = stack[top]
      top = top - 1
      local g, id = tiles[c], label[c]
      for i = 1, 4 do
        local o = c + (i == 1 and STRIDE or i == 2 and -STRIDE or i == 3 and 1 or -1)
        if tiles[o] == g and not label[o] then label[o] = id top = top + 1 stack[top] = o end
      end
    else
      local k = cell(x, y)
      local g = tiles[k]
      if g and not label[k] then
        -- 新しい塊。塗り終えてから、同じマスをもう一度見る。
        local id = #lists + 1
        lists[id] = {}
        label[k] = id
        top = 1
        stack[1] = k
      else
        if g then
          local l = lists[label[k]]
          l[#l + 1] = x
          l[#l + 1] = y
        end
        x = x + 1
        if x > x1 then x, y = x0, y + 1 end
      end
    end
  end
  job.x, job.y, job.top = x, y, top
  if y > y1 then job.phase, job.label, job.stack = "count", nil, nil end
  return budget
end

-- budget は調べるマスの数。残りと、切り終えたかを返す。終わると job.plots が「中心のマス → 区画」。
local function step(job, budget)
  if job.phase == "label" then budget = collect(job, budget) end
  if job.phase == "label" then return budget, false end
  local tiles, size, used, plots = job.tiles, job.size, job.used, job.plots
  local function fits(x, y, g)
    for dx = 0, size - 1 do for dy = 0, size - 1 do
      local k = cell(x + dx, y + dy)
      if tiles[k] ~= g or used[k] then return false end
    end end
    return true
  end
  while true do
    local l = job.lists[job.part]
    if not l then return budget, true end
    if budget <= 0 then return budget, false end
    local g = tiles[cell(l[1], l[2])]
    local i, n, phase, best, count = job.i, #l, job.phase, job.best, job.count
    while budget > 0 and i < n do
      budget = budget - 1
      local x, y = l[i], l[i + 1]
      if phase == "count" then
        if fits(x, y, g) then local o = (x % size) * size + y % size count[o] = (count[o] or 0) + 1 end
      elseif (phase == "rest" or (x % size) * size + y % size == best) and fits(x, y, g) then
        for dx = 0, size - 1 do for dy = 0, size - 1 do used[cell(x + dx, y + dy)] = true end end
        plots[cell(floor(x + size / 2), floor(y + size / 2))] = {x = x, y = y, size = size, group = g}
      end
      i = i + 2
    end
    if i < n then
      job.i = i
    else
      job.i = 1
      if phase == "count" then
        local most = -1
        best = 0
        for o = 0, size * size - 1 do if (count[o] or 0) > most then best, most = o, count[o] or 0 end end
        job.best, job.phase = best, "best"
      elseif phase == "best" then
        job.phase = "rest"
      else
        job.part, job.phase, job.count = job.part + 1, "count", {}
      end
    end
  end
end

return {STRIDE = STRIDE, cell = cell, new = new, step = step}
