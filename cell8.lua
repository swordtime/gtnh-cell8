local VERSION="3.0.3" -- Cell8 | GTNH 2.9.2, OpenOS
local component, fs = require("component"), require("filesystem")
local args = {...}
local kind, fluid, bus, slots, limit, root, plan, prefix
local function mode(name)
  kind = name
  bus,fluid = kind=="tfft",kind~="item"
  slots,limit = bus and 25 or 63,bus and math.huge or 504
  root=fluid and "/home/cell8-"..kind or "/home/cell8full-item"
  plan=root.."/plan.tsv"
  prefix="cell8 "..(bus and "fluid " or fluid and "fluidcell " or "")
end
local chosen = args[1]
if chosen=="fluid" or chosen=="tfft" then mode("tfft") table.remove(args,1)
elseif chosen=="fluidcell" then mode("fluid") table.remove(args,1)
else mode("item") if chosen=="item" then table.remove(args,1) end end
local cmd,group = args[1] or "gui",tonumber(args[2])
local report=print
local function say(fmt,...) report(string.format(fmt,...)) end
local directions={[0]="下","上","北","南","西","东"}
-- A bound MFU stores coordinates. Only the target device, if reachable,
-- appears in component.list(). Item and fluid buses share method names.
local function targets(verbose)
  local list,hosts,other,items={},0,0,0
  for a,t in component.list() do
    if bus and t=="fluid_storagebus" then
      hosts=hosts+1
      local ok,w,err=pcall(component.proxy,a)
      if not ok or not w or not w.getStorageSlotSize then
        if verbose then say("%s  %s",a:sub(1,8),tostring(not ok and w or err or "无 getStorageSlotSize 方法")) end
      else
        local failures={}
        for side=0,5 do
          local good,n,reason=pcall(w.getStorageSlotSize,side)
          if good and type(n)=="number" and n>0 then
            list[#list+1]={a=a,side=side,id=a.."/"..side,
              title=a:sub(1,8).."  "..directions[side].."面  "..n.." 格",cap=n}
          elseif verbose then
            local msg=tostring(reason or n or "无返回值"):gsub("^.-:%d+: ","")
            failures[msg]=(failures[msg] or "")..directions[side]
          end
        end
        if verbose then
          for msg,sides in pairs(failures) do
            if sides=="下上北南西东" or not msg:find("no matching part",1,true) then
              say("%s %s  %s",a:sub(1,8),sides,msg)
            end
          end
        end
      end
    elseif bus and t=="me_storagebus" then
      items=items+1
      if verbose then say("%s  me_storagebus  物品总线，不写入",a:sub(1,8)) end
    elseif bus then
      local ok,m=pcall(component.methods,a)
      if ok and m and (m.getStorageSlotSize~=nil or m.getStorageConfiguration~=nil) then
        other=other+1
        if verbose then say("%s  %s  复合组件，无法确认流体类型，不写入",a:sub(1,8),t) end
      elseif verbose and (t=="fluid_interface" or (ok and m and m.getFluidsInNetwork~=nil)) then
        say("%s  %s  库存接口，未提供存储总线方法",a:sub(1,8),t)
      elseif verbose and (not ok or not m) then
        say("%s  %s  无法读取组件方法",a:sub(1,8),t)
      end
    elseif not bus and t=="me_cellworkbench" then
      list[#list+1]={a=a,id=a,title="元件工作台  "..a:sub(1,8)}
    end
  end
  table.sort(list,function(a,b) return a.id<b.id end)
  local why
  if bus and verbose then say("%d 个流体总线组件，%d 个可用面",hosts,#list) end
  if bus and #list==0 then
    if hosts>0 then why="已识别 "..hosts.." 个流体总线组件，但六面均未读到容量"
    elseif other>0 then why="复合组件含总线方法，请让流体总线独占一格 ME 线缆"
    elseif items>0 then why="只看到 me_storagebus，请核对是否为流体存储总线"
    else why="OC 未列出 fluid_storagebus，请检查 MFU 绑定的线缆格、距离和供电" end
  end
  return list,why
end
local function source()
  local method=fluid and "getFluidsInNetwork" or "getItemsInNetwork"
  local addr
  for a in component.list() do
    local m=component.methods(a)
    if m and m[method]~=nil then
      assert(not addr,"请只连接一个用于读取库存的 ME 接口或控制器")
      addr=a
    end
  end
  return assert(component.proxy(assert(addr,"找不到 ME 库存来源，检查适配器")))
end
local function check()
  local list,why=targets(true)
  for i,d in ipairs(list) do say("%d  %s  %s",i,d.title,d.id) end
  if #list==0 then say("%s",why or "没有元件工作台") end
  if bus then
    local ok,me=pcall(source)
    if not ok then say("库存来源另查  %s",tostring(me)) return end
    say("ME  %s",me.address)
  else say("ME  %s",source().address) end
end

local function hex(s)
  return (s:gsub(".", function(c) return string.format("%02x", c:byte()) end))
end
local function unhex(s)
  assert(#s % 2 == 0 and not s:find("[^0-9a-f]"), "NBT 数据损坏")
  return (s:gsub("..", function(c) return string.char(tonumber(c, 16)) end))
end
local function key(r)
  return r.name .. "\0" .. tostring(r.damage) .. "\0" .. r.tag
end
local function identify(s)
  assert(type(s.name) == "string" and s.name ~= "" and not s.name:find("%c"),
    "缺少有效注册名，请检查服务器物品读取设置。")
  local dmg = fluid and 0 or tonumber(s.damage)
  assert(dmg and dmg % 1 == 0, "无法读取 damage " .. s.name)
  local tag = s.tag or ""
  if (s.hasTag and tag == "") or type(tag) ~= "string" or (fluid and tag ~= "") then
    return nil
  end
  return {name=s.name, damage=math.floor(dmg), tag=tag}
end
local function better(a,b)
  if a.qty ~= b.qty then return a.qty > b.qty end
  if a.name ~= b.name then return a.name < b.name end
  if a.damage ~= b.damage then return a.damage < b.damage end
  return a.tag < b.tag
end

-- Retain the actual ME identity. Only exact, reproducible stacks can be added.
local function query(me,name,d)
  local s,why=me.getItemInNetwork({name=name,damage=d,size=1})
  if not s then assert(not why,why) return end
  local id=name..":"..d
  assert(s.name==name and tonumber(s.damage)==d and tonumber(s.size),
    "单查字段异常 "..id)
  if tonumber(s.size)<=0 then return end
  local r=assert(identify(s),"单查 NBT 无法核实 "..id.."，未保存")
  return s,key(r)
end
local function controls(me)
  assert(me.getItemInNetwork,"缺少单项查询接口，未保存")
  local checks={}
  local function add(name,d)
    local s,k=query(me,name,d)
    if s then
      checks[#checks+1]={name=name,d=d,k=k,id=tonumber(s.id)}
    end
  end
  add("minecraft:iron_ingot",0)
  for _,d in ipairs{2022,2299,2019,2837,2834,2010,2836,2032,2035,2018,2823,
    2021,2020,2057,2036,2089,2054,2086,2817,2822,2530,2523,2931} do
    add("gregtech:gt.metaitem.01",d)
  end
  return checks
end

local function visitItems(all,offer)
  assert(type(all)=="table","全表返回异常，未保存")
  local maxIndex,count=0,0
  for i,s in pairs(all) do
    if type(i)=="number" then
      assert(i>=1 and i%1==0 and type(s)=="table","库存全表不完整，未保存")
      maxIndex=math.max(maxIndex,i)
      count=count+1
      if count%128==0 then os.sleep(0) end
      offer(s)
    end
  end
  assert(maxIndex==count and (all.n==nil or tonumber(all.n)==count),"库存全表不完整，未保存")
end

-- A listing can miss a whole family. Recover all its variants first, then
-- repeat the exact lookup for each remaining gap. Never sum observations.
local function recover(me,checks,present,offer)
  local ids,known,missing,byId={},{},0,true
  for _,r in ipairs(checks) do
    if not present[r.k] then
      missing=missing+1
      if not r.id then byId=false
      elseif not known[r.id] then
        ids[#ids+1]=r.id
        known[r.id]=true
      end
    end
  end
  if missing==0 then return 0 end
  say("抽查有 %d 项未匹配，正在补查",missing)
  local group
  if byId and me.getItemsInNetworkById then
    local ok,result=pcall(me.getItemsInNetworkById,ids)
    if ok then group=result end
  end
  if group then
    visitItems(group,offer)
    group=nil
  end
  -- If the filtered read still missed a control, retry the full list once.
  -- This can recover other missing types outside the 24 controls as well.
  for _,r in ipairs(checks) do
    if not present[r.k] then
      say("同类补查仍有缺项，正在复读全表")
      visitItems(assert(me.getItemsInNetwork()),offer)
      break
    end
  end
  local direct=0
  for _,r in ipairs(checks) do
    if not present[r.k] then
      local s,k=query(me,r.name,r.d)
      if s then
        assert(k==r.k,"单查 NBT 发生变化 "..r.name..":"..r.d.."，未保存")
        offer(s)
        direct=direct+1
        say("单查补回 %s:%d  %.0f",r.name,r.d,tonumber(s.size))
      end
    end
  end
  return direct
end

local function excluded(s)
  return fluid and s.name=="water"
end
-- AE returns totals per type. Repeated observations are not extra inventory.
local function sample(me)
  local top, seen = {}, {}
  local count, skipped, repeats, positive = 0, 0, 0, 0
  local present,extra,direct={},0,0
  local supplement=false
  local water=false
  local function offer(s)
    if not supplement then
      count = count + 1
      if count % 1000 == 0 then say("已读 %d 条，保留 %d 种", count, #top) end
    end
    local n = tonumber(s.size or (fluid and s.amount))
    assert(n, "库存数量缺失，已中止。")
    if n <= 0 then return end
    if not supplement then positive=positive+1 end
    if excluded(s) then water=true return end
    local r = identify(s)
    if not r then
      if not supplement then
        skipped = skipped + 1
        if skipped <= 3 then say("跳过不可还原 NBT 的条目 %s", s.name) end
      end
      return
    end
    r.qty = n
    local k = key(r)
    if not fluid then
      if supplement and present[k] then return end
      if supplement then extra=extra+1 end
      present[k]=true
    end
    if #top == limit and not better(r, top[limit]) then return end
    local old = seen[k]
    if old then
      repeats = repeats + 1
      if n <= old.qty then return end
      for i,v in ipairs(top) do if v == old then table.remove(top,i) break end end
    end
    r.label = tostring(s.label or s.name):gsub("%c", " ")
    local lo, hi = 1, #top + 1
    while lo < hi do
      local mid = math.floor((lo+hi)/2)
      if better(r, top[mid]) then hi = mid else lo = mid+1 end
    end
    table.insert(top, lo, r)
    seen[k] = r
    if #top > limit then seen[key(table.remove(top))] = nil end
  end
  if fluid then
    local all = assert(me.getFluidsInNetwork())
    for i,s in pairs(all) do if type(i) == "number" then
      offer(s)
      if count%128==0 then os.sleep(0) end
    end end
  else
    say("正在单查铁锭和 23 种 GT 粉末")
    local checks=controls(me)
    say("正在一次读取 ME 物品全表，请稍候")
    visitItems(assert(me.getItemsInNetwork()),offer)
    assert(#top>0,"全表没有可用正库存，未保存")
    supplement=true
    direct=recover(me,checks,present,offer)
    if extra>0 then say("补回 %d 种，其中单查 %d 种。请核对排名。",extra,direct) end
  end
  say("扫描 %d 条，跳过 %d 条无法还原的 NBT，候选重复 %d 次。",count,skipped,repeats)
  if water then say("已排除普通水 (water)") end
  assert(#top > 0, water and "排除普通水后没有可写流体，未保存。" or "没有可写的正库存，未保存。")
  return top, skipped, count, positive, extra, direct
end

-- TSV with binary tags encoded as hex. Detect incomplete or edited files.
local function checksum(sum, line)
  for i=1,#line do sum = (sum * 31 + line:byte(i)) % 2147483647 end
  return (sum * 31 + 10) % 2147483647
end
local function writeFile(path, fn)
  local f = assert(io.open(path,"wb"))
  local ok, why = pcall(function() fn(f) assert(f:flush()) end)
  f:close()
  assert(ok, why)
end

-- Bootstrap runs from /tmp. Later updates use HTTPS directly and never
-- execute the downloaded source during the replacement.
local function update(bootstrap)
  local target="/home/cell8.lua"
  local function read(path)
    local f=assert(io.open(path,"rb"))
    local data,why=f:read("*a")
    f:close()
    return assert(data,why or "读取失败 "..path)
  end
  local function unused(base)
    local p,i=base,0
    while fs.exists(p) or fs.isLink(p) do
      i=i+1
      p=base.."."..i
    end
    return p
  end
  local data
  if bootstrap then
    data=read("/tmp/c8setup.lua")
  else
    say("正在检查 Cell8 更新，当前版本 %s",VERSION)
    local url="https://raw.githubusercontent.com/swordtime/gtnh-cell8/main/cell8.lua"
    local response=require("internet").request(url.."?t="..math.floor(require("computer").uptime()*1000))
    local chunks,len={},0
    for chunk in response do
      len=len+#chunk
      if len>512*1024 then response.close() error("下载内容过大，已停止") end
      chunks[#chunks+1]=chunk
    end
    data=table.concat(chunks)
  end
  local function version(s)
    return s:match('^local VERSION="(%d+%.%d+%.%d+)" %-%- Cell8 |')
  end
  local v=assert(version(data),"未取得有效的 Cell8 脚本，旧文件未改动")
  assert(data:match("\n%-%- END Cell8 (%d+%.%d+%.%d+)%s*$")==v,"下载不完整，旧文件未改动")
  assert(load(data,"=cell8","t",{}))
  assert(not fs.isLink(target) and not fs.isDirectory(target),"安装目标必须是普通文件")
  local old=fs.exists(target) and read(target) or nil
  if old==data then say("已是最新版本 Cell8 %s",v) return end
  local current=old and version(old)
  if current then
    local parts=v:gmatch("%d+")
    for part in current:gmatch("%d+") do
      local a,b=tonumber(part),tonumber(parts())
      assert(a<=b,"已安装版本较新，已停止降级")
      if a<b then break end
    end
  end
  local tmp=unused(target..".new")
  local backup=old and unused(target..".bak")
  local ok,why=pcall(function()
    writeFile(tmp,function(f) assert(f:write(data)) end)
    assert(read(tmp)==data,"写入后回读不符")
    if backup then assert(fs.rename(target,backup)) end
    local moved,reason=fs.rename(tmp,target)
    if not moved then error(reason or "安装失败") end
  end)
  if not ok then
    if backup and fs.exists(backup) and not fs.exists(target) then
      local restored=fs.rename(backup,target)
      if not restored then say("请从 %s 恢复原脚本",backup) end
    end
    if fs.exists(tmp) then fs.remove(tmp) end
    error(why)
  end
  if backup then say("已备份原脚本到 %s",backup) end
  say("已安装 Cell8 %s。运行 /home/cell8 启动，名单和进度未改动。",v)
end

local function save(rows, addr, skipped)
  assert(not fs.exists(root), "已有批次目录，拒绝覆盖 " .. root)
  local temp = root .. ".tmp"
  writeFile(temp, function(f)
    local sum = 1
    local function put(line)
      sum = checksum(sum,line)
      assert(f:write(line,"\n"))
    end
    put(table.concat({"CELL8v1",kind,addr,#rows,skipped},"\t"))
    for i,r in ipairs(rows) do
      put(table.concat({i,string.format("%.0f",r.qty),r.name,r.damage,hex(r.tag),r.label},"\t"))
      if i%64 == 0 then os.sleep(0) end
    end
    assert(f:write("END\t",tostring(sum),"\n"))
  end)
  assert(fs.makeDirectory(root))
  assert(fs.rename(temp,plan))
end
local function loadPlan()
  local f = assert(io.open(plan,"rb"))
  local header = assert(f:read())
  local t,addr,n,skip = header:match("^CELL8v1\t(%a+)\t([^\t]+)\t(%d+)\t(%d+)$")
  n = tonumber(n)
  assert(t == kind and n and n >= 1 and n <= limit, "名单头损坏或类型错误")
  local rows, seen, sum = {}, {}, checksum(1,header)
  for i=1,n do
    local line = assert(f:read(), "名单不完整")
    sum = checksum(sum,line)
    local rank,q,name,d,h,label = line:match("^(%d+)\t(%d+)\t([^\t]+)\t(-?%d+)\t([^\t]*)\t(.*)$")
    assert(tonumber(rank)==i and tonumber(q)>0, "名单行损坏")
    local r = {name=name, damage=tonumber(d), tag=unhex(h), qty=tonumber(q), label=label}
    local k = key(r)
    assert(not seen[k] and (i==1 or better(rows[i-1],r)), "名单重复或乱序")
    rows[i], seen[k] = r, true
    if i%64 == 0 then os.sleep(0) end
  end
  assert(f:read()=="END\t"..tostring(sum) and f:read()==nil, "名单校验失败，禁止写入")
  f:close()
  return rows, tostring(sum),addr,tonumber(skip)
end
local function readMark(path)
  if not fs.exists(path) then return end
  local f=assert(io.open(path,"rb"))
  local line=f:read()
  f:close()
  return assert(line,"进度文件为空")
end
local function commit(path,token)
  local tmp=path..".tmp"
  writeFile(tmp,function(f) assert(f:write(token,"\n")) end)
  assert(not fs.exists(path) and fs.rename(tmp,path),"进度写入失败，请保留当前设备")
  assert(readMark(path)==token,"进度校验失败")
end
-- Filter a validated, untouched legacy plan in memory. The derived token
-- distinguishes its new group boundaries from pre-update progress.
local function withoutWater(rows,token)
  if not fluid then return token end
  for i,r in ipairs(rows) do
    if excluded(r) then
      if #rows==1 then return token,"旧名单只有普通水，请归档后重扫" end
      local filtered=token.."w"
      for g=1,math.ceil(#rows/slots) do
        local path=root.."/"..g
        local mark=readMark(path..".start") or readMark(path..".done")
        if mark and not mark:match("^"..filtered.."%-") then
          return token,"旧批次已有进度，保留原分组。含普通水的组禁止写入"
        end
        assert(not mark or g<=math.ceil((#rows-1)/slots),"进度与名单不符")
      end
      table.remove(rows,i)
      return filtered
    end
  end
  return token
end
local function loadBatch()
  if not fs.exists(plan) then
    assert(not fs.exists(root),"批次目录缺少名单，请检查 "..root)
    return
  end
  local rows,token,addr,skip=loadPlan()
  local warning
  token,warning=withoutWater(rows,token)
  local b={rows=rows,token=token,addr=addr,skip=skip,total=math.ceil(#rows/slots),
    done=0,groups={},bound={},warning=warning}
  say("ME %s / %d 种，%d 组，跳过 NBT %s 条",addr:sub(1,8),#rows,b.total,skip)
  if warning then say("%s",warning) end
  for g=1,b.total do
    local path=root.."/"..g
    local id=token.."-"..g
    local start,done=readMark(path..".start"),readMark(path..".done")
    local target
    if bus and start then
      target=start:match("^"..token.."%-"..g.."@([%w%-]+/[0-5])$")
      assert(target and not b.bound[target],"总线绑定重复或损坏")
      b.bound[target]=g
      id=start
    end
    assert((not start or start==id) and (not done or (start and done==id)),"进度与名单不符")
    local offset=(g-1)*slots
    b.groups[g]={path=path,id=id,start=start,done=done,target=target,offset=offset,
      count=math.min(slots,#rows-offset)}
    if warning then
      for j=1,b.groups[g].count do
        if excluded(rows[offset+j]) then b.groups[g].water=true end
      end
    end
    if done then b.done=b.done+1 elseif not b.next then b.next=g end
  end
  return b
end
local function scan()
  assert(not fs.exists(root),"已有批次，拒绝重扫。请运行 "..prefix.."run")
  local me=source()
  say("正在读取 ME %s，请保持库存稳定",me.address:sub(1,8))
  local rows,skipped,count,positive,extra,direct=sample(me)
  save(rows,me.address,skipped)
  rows=nil
  os.sleep(0)
  local batch=loadBatch()
  batch.count,batch.positive=count,positive
  batch.extra,batch.direct=extra,direct
  return batch
end
local function targetProxy(d,n)
  assert(d,bus and "请选择 MFU 对应的流体总线" or "请选择元件工作台")
  local w=assert(component.proxy(d.a))
  if bus then
    assert(component.type(d.a)=="fluid_storagebus","目标不是流体存储总线")
    local cap=assert(w.getStorageSlotSize(d.side))
    assert(cap>=n,"只开放 "..cap.." 格，需要 "..n.." 格，请加容量卡")
    assert(w.getStorageOreFilter(d.side)=="","请先关闭总线矿辞过滤")
  else
    assert(w.hasCell() and w.getCellType()==kind,"请放入正确类型的存储元件")
    assert(w.getCopyMode()=="clear","请将工作台复制模式切到 clear")
    assert(w.getOreFilter()=="","请先关闭元件矿辞过滤")
    local max=w.getRestriction()
    assert(max==0 or max>=n,"元件类型上限太低")
  end
  return w
end
-- Read every physical slot, even rows disabled by a removed capacity card.
local function inspect(d,n)
  local w=targetProxy(d,n)
  local p,used={},0
  if bus then
    for i=1,63 do
      local s,why=w.getStorageConfiguration(d.side,i)
      assert(not why,tostring(why))
      p[i]=s
      if i%21==0 then say("读取总线标记  %d / 63",i) end
    end
  else p=assert(w.getPartition()) end
  for i=1,63 do if p[i] then used=used+1 end end
  return p,used
end
local function matches(s,r)
  if not s or not r then return not s and not r end
  local actual=identify(s)
  return actual and key(actual)==key(r)
end
local function verify(b,g,d)
  local info=b.groups[g]
  local p=inspect(d,info.count)
  for i=1,63 do
    local expected
    if i<=info.count then expected=b.rows[info.offset+i] end
    assert(matches(p[i],expected),"第 "..i.." 格回读不符，请检查设备后重试")
  end
end
local function prepare(b,g,d)
  local info=assert(b.groups[g],"组号错误")
  assert(not info.water,"该组含普通水，禁止写入。请归档后重新扫描")
  assert(d,"请先选择目标")
  assert(not info.done,"本组已完成，请用核对功能")
  assert(not info.target or info.target==d.id,"中断后请接回本组原总线")
  assert(not b.bound[d.id] or b.bound[d.id]==g,"这条总线已分给第 "..tostring(b.bound[d.id]).." 组")
  local p,used=inspect(d,info.count)
  if used>0 then
    for i,previous in ipairs(b.groups) do
      if previous.done and used==previous.count then
        local same=true
        for j=1,used do
          if not matches(p[j],b.rows[previous.offset+j]) then same=false break end
        end
        assert(not same,"当前标记与已完成的第 "..i.." 组相同，请换目标")
      end
    end
  end
  return used,p
end
local function writeGroup(b,g,d,old)
  local info=b.groups[g]
  if not bus then
    local current=inspect(d,info.count)
    for i=1,63 do
      local s,t=current[i] or {},old[i] or {}
      assert(s.name==t.name and s.damage==t.damage and s.tag==t.tag,
        "确认期间分区发生变化，请重新检查")
    end
  end
  local w=targetProxy(d,info.count)
  assert(not info.done and not fs.exists(info.path..".done"),"该组已完成")
  assert(readMark(info.path..".start")==info.start,"进度发生变化，请刷新")
  if not info.start then
    local id=info.id..(bus and "@"..d.id or "")
    commit(info.path..".start",id)
    info.id,info.start=id,id
    if bus then info.target=d.id b.bound[d.id]=g end
  end
  if not bus then assert(w.clearPartitions(),"清除旧分区失败") end
  for i=1,info.count do
    local r=b.rows[info.offset+i]
    local s={name=r.name,size=1}
    if fluid then s.amount=1 else s.damage=r.damage end
    if r.tag~="" then s.tag=r.tag end
    if bus then assert(w.setStorageConfiguration(d.side,i,s))
    else assert(w.setPartition(i,s)) end
    if i%10==0 then say("正在写入  %d / %d",i,info.count) end
  end
  if bus then
    -- Never leave an active storage bus with an empty allow-list between writes.
    say("清除名单以外的旧标记")
    for i=info.count+1,63 do assert(w.setStorageConfiguration(d.side,i)) end
  end
  say("正在核对全部 63 个配置格")
  verify(b,g,d)
  commit(info.path..".done",info.id)
  info.done=info.id
  b.done=b.done+1
  b.next=nil
  for i,v in ipairs(b.groups) do if not v.done then b.next=i break end end
end
local function cli()
  if cmd=="version" then return say("Cell8 %s",VERSION) end
  if cmd=="install" or cmd=="update" then return update(cmd=="install") end
  if cmd=="check" then return check() end
  if cmd=="audit" and not fluid then
    local rows,skipped,count,positive,extra,direct=sample(source())
    say("只读预览  全表 %d 条  正库存 %d 条  入选 %d 种  跳过 %d 条",count,positive,#rows,skipped)
    say("补回 %d 种（单查 %d 种），请与 AE 终端核对",extra,direct)
    for i=1,math.min(10,#rows) do
      local r=rows[i]
      say("%2d  %14.0f  %s  %s:%d",i,r.qty,r.label,r.name,r.damage)
    end
    return
  end
  if cmd=="scan" then scan() return end
  local b=assert(loadBatch(),"请先运行 "..prefix.."scan")
  if cmd=="list" then
    local info=assert(b.groups[group],"请指定有效组号")
    for i=1,info.count do
      local r=b.rows[info.offset+i]
      say("%3d  %.0f  %s  %s:%d%s",i+info.offset,r.qty,r.label,r.name,r.damage,r.tag~="" and " [NBT]" or "")
      if i%12==0 and i<info.count then print("回车继续，q 退出") if io.read()~="" then return end end
    end
    return
  end
  if cmd=="verify" then
    assert(b.groups[group],"请指定有效组号")
    local list,why=targets()
    assert(#list>0,why or "没有目标设备")
    local d=list[tonumber(args[3]) or (#list==1 and 1 or 0)]
    assert(d,"请在组号后指定 check 显示的设备序号")
    verify(b,group,d)
    say("第 %d 组完全一致",group)
    return
  end
  assert(cmd=="run","可用命令 update / version / check / audit (物品) / scan / list / run / verify")
  while b.next do
    local g=b.next
    local list,why=targets()
    local index=1
    if #list~=1 then
      assert(#list>0,why or "没有目标设备")
      for i,d in ipairs(list) do say("%d  %s",i,d.title) end
      print("输入目标序号，q 退出")
      index=tonumber(io.read())
      if not index then return end
    end
    local d=assert(list[index],"设备序号错误")
    say("第 %d 组  %s，准备好后回车检查，q 退出",g,d.title)
    if io.read()~="" then return end
    local used,old=prepare(b,g,d)
    say("将替换 %d 个旧标记，只改过滤。%s回车确认，q 退出",used,b.groups[g].start and "请用上次原设备。" or "")
    if io.read()~="" then return end
    writeGroup(b,g,d,old)
    say("第 %d 组核对通过",g)
    if bus then return end
  end
  print("本批全部完成")
end

local function gui()
  local gpu,event,u,term=component.gpu,require("event"),require("unicode"),require("term")
  local W,H=gpu.getResolution()
  assert(W>=80 and H>=25,"请把 OC 屏幕调至至少 80x25，或使用命令模式")
  local fg,bg=gpu.getForeground(),gpu.getBackground()
  local base,panel,bar,ink,dim,blue,active,ok,amber=
    0x101213,0x202324,0x303739,0xEEEEEE,0xAAC0C6,0x66BBFF,0x224A66,0x77DDAA,0xFFBB66
  local actions,b,list,d,g,page,first,modal,offset,used,old
  local msg,tone="",dim
  local left=math.min(36,math.floor(W*.30))
  local bottom=H-6
  local per=bottom-7
  local groupsPer=math.floor((bottom-7)/2)
  local function cut(str,n)
    if u.wlen(str)<=n then return str end
    return u.wtrunc(str,n-1).."~"
  end
  local currentBg,currentFg
  local function background(color)
    if currentBg~=color then gpu.setBackground(color) currentBg=color end
  end
  local function rect(x,y,w,h,color)
    background(color) gpu.fill(x,y,w,h," ")
  end
  local function text(x,y,s,w,c,color)
    s=cut(tostring(s),w)
    background(color or base)
    if currentFg~=(c or ink) then gpu.setForeground(c or ink) currentFg=c or ink end
    gpu.set(x,y,s)
  end
  local function button(x,y,w,h,s,fn,color,c)
    color=color or bar
    rect(x,y,w,h,color)
    s=cut(s,w-2)
    text(x+math.floor((w-u.wlen(s))/2),y+math.floor((h-1)/2),s,w-2,c or ink,color)
    if fn then actions[#actions+1]={x=x,y=y,w=w,h=h,f=fn} end
  end
  local function status(s,c)
    msg,tone=tostring(s),c or dim
    rect(1,H-4,W,1,base)
    text(3,H-4,msg,W-4,tone)
  end
  local function focus(i)
    g,page=i,0
    first=1+math.floor((i-1)/groupsPer)*groupsPer
    if not b then return end
    local id=b.groups[i].target
    if id then
      d=nil
      for _,v in ipairs(list) do if v.id==id then d=v end end
    elseif bus and d and b.bound[d.id] then d=nil end
  end
  local function refresh(same)
    local prev=same and d and d.id
    modal,d,b,list=nil,nil,nil,{}
    g,first,page=1,1,0
    status("正在查找设备...")
    local why
    list,why=targets()
    if #list==1 then d=list[1] end
    for _,v in ipairs(list) do if v.id==prev then d=v end end
    b=loadBatch()
    focus(b and (b.next or 1) or 1)
    if b and b.warning then status(b.warning,amber)
    elseif #list==0 then status(why or "未找到元件工作台，请检查连接后刷新",amber)
    elseif b and b.skip>0 then status("已跳过 "..b.skip.." 条无法还原的 NBT",amber)
    elseif fluid then status(b and "普通水不参与分组。名单已固定。" or "普通水不参与分组。扫描只读取 AE 库存。")
    else status(b and "名单已固定。换设备不会重新排名。" or
      "物品全表扫描 · 独立名单，保留旧版进度。") end
  end
  local function change(k)
    if k~=kind then mode(k) refresh(false) end
  end
  local function choose()
    offset,modal=0,"devices"
    if #list==0 then refresh(true) end
    if #list>0 then modal="devices" end
  end
  local function startScan()
    b=scan()
    focus(1)
    if fluid then
      status(("普通水不参与分组  正库存 %d 条  已保存 %d 种  跳过 NBT %d 条"):format(
        b.positive,#b.rows,b.skip),b.skip>0 and amber or ok)
    elseif b.extra>0 then
      status(("已保存 %d 种  补回 %d（单查 %d） 跳过 %d  请核对排名"):format(
        #b.rows,b.extra,b.direct,b.skip),amber)
    else
      status(("全表 %d 条  正库存 %d 条  已保存 %d 种  跳过 NBT %d 条"):format(
        b.count,b.positive,#b.rows,b.skip),b.skip>0 and amber or ok)
    end
  end
  local function preview()
    if not d then choose() return end
    status("正在检查 "..d.title)
    used,old=prepare(b,g,d)
    modal="confirm"
  end
  local function apply()
    modal=nil
    local last=g
    status("正在替换标记，请勿换设备...",amber)
    writeGroup(b,g,d,old)
    old=nil
    if b.next then focus(b.next) end
    status("第 "..last.." 组已核对 63 格。"..(not b.next and "全部完成。" or bus and "请选择下一条总线。" or "可以换下一片。"),ok)
  end
  local function archive()
    for _,v in ipairs(b.groups) do assert(not v.start or v.done or v.water,"有未完成的写入，请先完成这一组") end
    modal="archive"
  end
  local function confirmArchive()
    local i=1
    while fs.exists(root.."-old"..i) do i=i+1 end
    local path=root.."-old"..i
    assert(fs.rename(root,path))
    refresh(true)
    status("已归档到 "..path.."，可重新扫描",ok)
  end
  local function close() modal,old=nil,nil status("已取消，未改动标记") end
  local function title()
    text(3,2,"AE 存储",9,blue)
    button(13,1,14,3,"物品元件",function() change("item") end,not fluid and active or panel,not fluid and blue or ink)
    button(28,1,14,3,"TFFT 流体",function() change("tfft") end,bus and active or panel,bus and blue or ink)
    button(W-(b and 32 or 21),1,10,3,"刷新",function() refresh(true) end)
    if b then button(W-21,1,10,3,"归档",archive) end
    button(W-10,1,9,3,"退出",function() return "quit" end)
  end
  local function summary()
    local unit=bus and "台" or "片"
    local total=b and (b.done.." / "..b.total..unit.." 完成") or "尚未扫描"
    text(3,5,total,left-2,ink)
    text(left+3,5,b and ("ME "..b.addr:sub(1,8).."    "..#b.rows.." 种   "..slots.." 种/"..unit)
      or (bus and "每台 TFFT 最多 25 种流体" or "8 片元件，最多 504 种物品"),W-left-4,dim)
  end
  local function pager(y,x,width,index,total,step,fn)
    button(x,y,5,1,"<",index>1 and function() fn(-step) end or nil,bar,index>1 and ink or dim)
    local s=index.."/"..total
    text(x+math.floor((width-#s)/2),y,s,width-10,dim)
    button(x+width-5,y,5,1,">",index<total and function() fn(step) end or nil,bar,index<total and ink or dim)
  end
  local function groups()
    text(3,7,bus and "TFFT" or "元件",4,dim)
    text(9,7,"库存排名",8,dim)
    text(left-4,7,"状态",4,dim)
    for i=first,math.min(first+groupsPer-1,b.total) do
      local v=b.groups[i]
      local y=8+(i-first)*2
      local color=i==g and active or i%2==1 and panel or base
      local c=i==g and blue or v.done and ok or ink
      rect(2,y,left-1,2,color)
      text(3,y,i,5,c,color)
      text(9,y,(v.offset+1).."-"..(v.offset+v.count),left-14,c,color)
      text(left-4,y,v.done and "完成" or v.start and "续写" or "待写",4,c,color)
      actions[#actions+1]={x=2,y=y,w=left-1,h=2,f=function()
        focus(i)
        status("正在查看第 "..i.." 组")
      end}
    end
    if b.total>groupsPer then
      pager(bottom+1,2,left-1,math.ceil(first/groupsPer),math.ceil(b.total/groupsPer),groupsPer,
        function(n) first=first+n end)
    end
  end
  local function previewRows()
    local x=left+3
    local width=W-left-4
    local amount=21
    local v=b.groups[g]
    local wide=width>=78
    local namew=wide and math.floor((width-amount-6)*.52) or width-amount-6
    text(x,7,"排名",5,dim)
    text(x+6,7,bus and "流体" or "物品",namew,dim)
    if wide then text(x+6+namew,7,"注册名",width-6-namew-amount,dim) end
    local heading=bus and "库存 / mB" or "库存数量"
    text(W-1-u.wlen(heading),7,heading,amount,dim)
    for i=1,math.min(per,v.count-page*per) do
      local index=v.offset+page*per+i
      local r=b.rows[index]
      local y=7+i
      local color=i%2==1 and panel or base
      rect(x,y,width,1,color)
      text(x,y,index,5,dim,color)
      text(x+6,y,r.label,namew-1,ink,color)
      local identity=r.name..(fluid and "" or ":"..r.damage)..(r.tag~="" and " *" or "")
      if wide then text(x+6+namew,y,identity,width-7-namew-amount,dim,color) end
      local q=string.format("%.0f",r.qty)
      text(W-1-#q,y,q,amount,ink,color)
      actions[#actions+1]={x=x,y=y,w=width,h=1,f=function() status(index.."  "..identity.."  "..q) end}
    end
    if v.count>per then
      pager(bottom+1,x,width,page+1,math.ceil(v.count/per),1,function(n) page=page+n end)
    end
  end
  local function home()
    title() summary()
    if not b then
      local y=math.floor(H/2)-2
      local w=math.floor((W-7)/2)
      button(3,y,w,5,"扫描 AE 库存",startScan,active,blue)
      button(w+5,y,w,5,d and d.title or "选择目标  ("..#list..")",choose,panel)
    else
      groups() previewRows()
    end
    status(msg,tone)
    if not b then return end
    local target=d and ("换目标  /  "..d.title) or ("选择目标  ("..#list..")")
    local half=W-35
    button(2,H-2,half,3,target,choose,panel,blue)
    if b then
      button(W-32,H-2,12,3,"核对",function()
        if not d then choose() return end
        verify(b,g,d) status("第 "..g.." 组全部 63 格一致",ok)
      end)
      if b.groups[g].water and not b.groups[g].done then
        button(W-19,H-2,19,3,"含水，需归档",nil,panel,amber)
      elseif not b.groups[g].done then
        button(W-19,H-2,19,3,"写入第 "..g.." 组",preview,active,blue)
      else button(W-19,H-2,19,3,"已完成",nil,panel,ok) end
    end
  end
  local function dialog()
    local x=math.max(3,math.floor((W-74)/2)+1)
    local width=W-2*x+2
    local y=math.floor(H/2)-6
    local function line(row,s,c) text(x+3,y+row,s,width-6,c,panel) end
    rect(x,y,width,14,panel)
    if modal=="archive" then
      line(1,"归档当前名单",blue)
      line(4,"名单和进度移入旧批次目录。已写好的标记不变。")
      line(6,b.warning and "归档不会修复中断的写入，请核对旧设备标记。" or
        "新批次独立排名，可能与旧批次重复。",amber)
      button(x+width-24,y+10,21,3,"确认归档",confirmArchive,active,blue)
    else
      line(1,"第 "..g.." 组   /   "..d.title,blue)
      line(3,"将替换 "..used.." 个旧标记，写入 "..b.groups[g].count.." 种，清除其余格。")
      line(5,"只改过滤标记，不搬运或清空库存。",ok)
      line(7,b.groups[g].start and "上次写入中断，请确认是原设备。" or
        bus and "核对总线朝向及 MFU 绑定。请暂停外部进液。" or
        "请确认已经换片，且没有反相、模糊或矿辞卡。",amber)
      button(x+width-24,y+10,21,3,"确认替换",apply,active,blue)
    end
    button(x+3,y+10,14,3,"取消",close)
  end
  local function devices()
    text(3,2,bus and "选择流体存储总线  /  MFU" or "选择元件工作台",W-18,blue)
    button(W-13,1,12,3,"返回",function() modal=nil end)
    local pageSize=math.floor((H-8)/3)
    for i=offset+1,math.min(#list,offset+pageSize) do
      local v=list[i]
      local assigned=b and b.bound[v.id]
      local s=v.title..(assigned and "    第 "..assigned.." 组" or "").."    "..v.a
      button(3,5+3*(i-offset-1),W-4,3,s,function()
        d,modal=v,nil
        status(bus and "请核对朝向，写入前暂停外部进液。" or "请确认工作台中放入了目标元件。")
      end,d==v and active or i%2==1 and panel or bar,assigned and ok or ink)
    end
    if #list>pageSize then
      pager(H-2,3,W-4,offset/pageSize+1,math.ceil(#list/pageSize),pageSize,function(n) offset=offset+n end)
    end
  end
  local function draw()
    actions={}
    rect(1,1,W,H,base)
    if modal=="devices" then devices()
    elseif modal then dialog()
    else home() end
  end
  local function attempt(fn)
    local good,why=pcall(fn)
    if not good then
      modal=nil
      status(tostring(why):gsub("^.-:%d+: ",""),amber)
    else return why end
  end
  local function loop()
    report=status
    term.setCursorBlink(false)
    attempt(refresh)
    local redraw=true
    while true do
      if redraw then draw() redraw=false end
      local name,addr,x,y,k=event.pull()
      if name=="interrupted" or (name=="key_down" and (x==113 or y==1) and not modal) then break end
      if name=="key_down" and modal and (x==113 or y==1) then close() redraw=true
      elseif name=="touch" and addr==gpu.getScreen() and k==0 then
        for _,a in ipairs(actions) do
          if x>=a.x and x<a.x+a.w and y>=a.y and y<a.y+a.h then
            if attempt(a.f)=="quit" then return end
            redraw=true
            break
          end
        end
      elseif name=="scroll" and addr==gpu.getScreen() and b and not modal then
        redraw=true
        if x<=left then focus(math.max(1,math.min(b.total,g-k)))
        else page=math.max(0,math.min(math.ceil(b.groups[g].count/per)-1,page-k)) end
      end
    end
  end
  local good,err=pcall(loop)
  report=print
  gpu.setBackground(bg) gpu.setForeground(fg) term.clear() term.setCursor(1,1)
  assert(good,err)
end
local success,reason=pcall(cmd=="gui" and gui or cli)
if not success then print("停止 / "..tostring(reason)) end
-- END Cell8 3.0.3

