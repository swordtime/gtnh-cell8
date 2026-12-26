-- Offline simulation. No network or game access.
local files,parts,seen,src = {},{},{},{}
local scans,writes,fault,suppress=0,0,0,0
local mode,kind,confirm="clear","item",""
local output,log=print,{}
print=function(s) log[#log+1]=s end
os.sleep=function()end
io.read=function()return confirm end
io.open=function(path,mode)
  if mode=="wb" then files[path]="" end
  if not files[path] then return nil,"bad file" end
  local pos=1
  return {
    write=function(self,...) files[path]=files[path]..table.concat({...}) return self end,
    read=function()
      if pos>#files[path] then return end
      local j=files[path]:find("\n",pos,true) or #files[path]+1
      local line=files[path]:sub(pos,j-1)
      pos=j+1
      return line
    end,
    flush=function()return true end,close=function()return true end}
end
package.loaded.filesystem={
 exists=function(p)return files[p]~=nil end,
 makeDirectory=function(p)files[p]=true return true end,
 rename=function(a,b)assert(files[a] and not files[b])files[b],files[a]=files[a],nil return true end}
local me={address="63e60aae-cf7d-49f4-be9e-143e88fc2325",allItems=function()
 scans=scans+1 local i=0 return function()i=i+1 return src[i]end
end,getFluidsInNetwork=function()return src end}
local w={address="w012345678",getCopyMode=function()return mode end,
 getCellType=function()return kind end,hasCell=function()return kind~=nil end,
 getOreFilter=function()return "" end,getRestriction=function()return 0,0 end,
 getPartition=function()return parts end,
 setPartition=function(i,s)
   if i==fault then error("power off")end
   assert(not parts[i] and s.size==1 and i<=63)
   if kind=="fluid" then assert(s.amount==1)end
   writes=writes+1
   if i~=suppress then parts[i]=s end
   return true
 end}
w.clearPartitions=function() parts={} return true end
local devices={m="me_interface",w="me_cellworkbench"}
package.loaded.component={list=function()return next,devices,nil end,type=function(a)return devices[a]end,
 methods=function(a)return a=="w" and {setPartition=false} or {allItems=false,getFluidsInNetwork=false} end,
 proxy=function(a)return a=="w" and w or me end}
local function run(...)
  log={}
  assert(load(program,"cell8"))(...)
  local out=table.concat(log,"\n")
  return out
end
local function expect(s,...)
 local out=run(...)
 assert(out:find(s,1,true),out)
end
local function ok(...)
 local out=run(...)
 assert(not out:find("停止",1,true),out)
end
local itemDir="/home/cell8full-item"
local path=itemDir.."/plan.tsv"
do
  local c=package.loaded.component
  local function methods()return {allItems=false,getItemsInNetwork=false,getItemInNetwork=false,getFluidsInNetwork=false}end
  c.methods=function(id)return id~="w" and methods() or {}end
  devices.m="fluid_interface"
  local gt="gregtech:gt.metaitem.01"
  local iron={name="minecraft:iron_ingot",damage=0,size=3200000000}
  local apatite={name=gt,damage=2530,size=11000000000}
  local phosphorus={name=gt,damage=2021,size=2400000000}
  local direct={[iron.name]={[0]=iron},[gt]={[2530]=apatite,[2021]=phosphorus}}
  local legacy="/home/cell8-item"
  local calls=0
  me.getItemInNetwork=function(q)
    local r=(direct[q.name] or {})[q.damage]
    if r then return {name=q.name,damage=q.damage,size=r.size+scans}end
  end
  me.getItemsInNetwork=function()
    scans=scans+1
    return src
  end
  me.allItems=function()
    calls=calls+1
    local i=0
    return function()i=i+1 if i==1 then return apatite end end
  end
  src={apatite,iron,phosphorus,n=3}
  ok("scan")
  assert(calls==0 and scans==1,"old iterator called "..calls.." times, full reads "..scans)
  files[path],files[itemDir],scans=nil,nil,0
  files[legacy]=true
  files[legacy.."/plan.tsv"]="old 304"
  files[legacy.."/5.done"]="old progress"
  local audit=run("audit")
  assert(audit:find("11000000000",1,true) and audit:find("3200000000",1,true),audit)
  assert(not files[path] and not files[itemDir] and writes==0 and scans==1)
  scans=0
  ok("scan")
  assert(calls==0 and scans==1,"old iterator called "..calls.." times, full reads "..scans)
  assert(files[path]:find("1\t11000000000\t"..gt.."\t2530",1,true))
  assert(files[path]:find("2\t3200000000\tminecraft:iron_ingot",1,true))
  assert(files[path]:find("3\t2400000000\t"..gt,1,true))
  assert(files[legacy.."/plan.tsv"]=="old 304" and files[legacy.."/5.done"]=="old progress")
  local saved=files[path]
  ok("audit")
  assert(files[path]==saved and writes==0)
  files[path],files[itemDir]=nil,nil
  -- Reproduce the observed counts with all 24 probes. Eight are absent in the
  -- partial response, including one with a quantity well below the top 504.
  local missing={2021,2089,2054,2836,2010,2822,2931}
  local present={2022,2299,2019,2837,2834,2032,2035,2018,2823,2020,2057,2036,2086,2817,2523}
  src={apatite}
  for _,list in ipairs{present,missing} do
    for _,d in ipairs(list) do
      local r={name=gt,damage=d,size=d==2931 and 90000 or 2000000+d}
      direct[gt][d]=r
      if list==present then src[#src+1]=r end
    end
  end
  for i=#src+1,5167 do src[i]={name="other",damage=i,size=i<=3167 and 3000000+i or 0}end
  local partial=src
  local carbon=direct[gt][2010]
  carbon.size=133700000
  local added={name=gt,damage=2167,size=9900000000}
  local bulk=me.getItemsInNetwork
  local one=me.getItemInNetwork
  local function queried(q)
    local r=one(q)
    if r then r.id=q.name==gt and 7618 or 265 end
    return r
  end
  me.getItemInNetwork=queried
  me.getItemsInNetworkById=function(ids)
    assert(#ids==2 and ids[1]==265 and ids[2]==7618)
    return {iron,apatite,added,added}
  end
  local recovered=run("scan")
  assert(files[path],recovered)
  assert(files[path]:find("2\t9900000000\t"..gt.."\t2167",1,true))
  assert(files[path]:find("3\t3200000000\tminecraft:iron_ingot",1,true))
  assert(files[path]:find("4\t"..(carbon.size+scans).."\t"..gt.."\t2010",1,true))
  assert(select(2,files[path]:gsub("\t2167\t",""))==1)
  assert(recovered:find("补回 9",1,true) and writes==0,recovered)
  files[path],files[itemDir]=nil,nil
  -- One item absent from both listings, but confirmed by two exact reads.
  src={iron,apatite,phosphorus}
  local allDirect=direct
  direct={[iron.name]={[0]=iron},[gt]={[2530]=apatite,[2021]=phosphorus,[2010]=carbon}}
  me.getItemsInNetworkById=function(ids)
    assert(#ids==1 and ids[1]==7618)
    return {apatite,phosphorus}
  end
  expect("补回 1","audit")
  local missingRead=0
  me.getItemInNetwork=function(q)
    local r=queried(q)
    if q.damage==2010 then
      missingRead=missingRead+1
      if missingRead==2 then return nil,"ME unavailable" end
    end
    return r
  end
  expect("ME unavailable","scan")
  assert(not files[path] and not files[itemDir])
  local reads=0
  me.getItemInNetwork=function(q)
    local r=queried(q)
    if q.damage==2010 then
      reads=reads+1
      if reads==2 then r.damage=2011 end
    end
    return r
  end
  expect("单查字段异常","scan")
  me.getItemInNetwork=function(q)
    local r=queried(q)
    if q.damage==2010 then r.hasTag=true end
    return r
  end
  expect("NBT","scan")
  me.getItemInNetwork=queried
  me.getItemsInNetworkById=function()return {[2]=carbon}end
  expect("不完整","scan")
  me.getItemsInNetworkById=nil
  me.getItemInNetwork=one
  local tries=0
  me.getItemsInNetwork=function()
    tries=tries+1
    if tries==1 then return src end
    return {iron,apatite,phosphorus,carbon}
  end
  expect("补回 1","audit")
  assert(tries==2 and not files[path] and not files[itemDir] and writes==0)
  src,direct,me.getItemsInNetwork=partial,allDirect,bulk
  src[5168]=iron
  for _,d in ipairs(missing) do src[#src+1]=direct[gt][d] end
  expect("全表 5175 条  正库存 3175 条  入选 504 种","audit")
  assert(not files[path] and not files[itemDir] and writes==0)
  direct={[iron.name]={[0]=iron},[gt]={[2530]=apatite,[2021]=phosphorus}}
  src={apatite,phosphorus}
  for i=3,800 do src[i]={name="extra",damage=i,size=i} end
  expect("补回 1","audit")
  assert(not files[path] and not files[itemDir] and writes==0)
  src={[1]=apatite,[3]=iron,n=3}
  expect("不完整","scan")
  src={apatite,iron,phosphorus,n=5}
  expect("不完整","scan")
  assert(not files[path] and not files[itemDir] and writes==0)
  local read=me.getItemsInNetwork
  me.getItemsInNetwork=function()return nil,"offline" end
  expect("offline","scan")
  me.getItemsInNetwork=read
  assert(calls==0 and not files[path] and not files[itemDir])
  src,direct,scans={},{},0
  output(_VERSION,"PASS full scan vs partial iterator, omission, sparse array, offline, legacy plan")
end
ok("check")
devices.x="me_interface" expect("只连接","scan") devices.x=nil
for i=1,15000 do
 src[i]={name="gregtech:meta",damage=i,size=5000000000+i,label="同名"}
end
src[#src+1]={name="gt:nbt",damage=5,size=8000000001,hasTag=true,tag="b\0\t\n\r\255"}
src[#src+1]={name="gt:nbt",damage=5,size=8000000001,hasTag=true,tag="a\0"}
src[#src+1]={name="gt:nbt",damage=5,size=8000000001,hasTag=true,tag="a\0"}
src[#src+1]={name="bad",damage=0,size=9e9,hasTag=true}
src[#src+1]={name="ghost",damage=0,size=0,isCraftable=true}
ok("scan")
assert(scans==1 and writes==0)
local data=files[path]
assert(data and data:find("504\t1\n",1,true))
src={}
expect("拒绝重扫","scan")
files[path]=data:sub(1,-9)
expect("校验失败","run")
files[path]=data

kind=nil expect("请放入","run")
kind="fluid" expect("请放入","run")
kind="item" mode="keep" expect("clear","run") mode="clear"
parts={[63]={name="test:old",damage=7}}
confirm="q" ok("run") confirm=""
assert(writes==0 and parts[63])
fault=33 expect("power off","run") fault=0
assert(writes==32 and not files[itemDir.."/1.done"])
suppress=40 expect("回读不符","run") suppress=0
assert(not files[itemDir.."/1.done"])
for g=1,8 do
 if g<8 then expect("已完成的第","run") else ok("run") end
 assert(files[itemDir.."/"..g..".done"])
 ok("verify",tostring(g))
 for j=1,63 do
   local i=(g-1)*63+j
   local s=assert(parts[j])
   if i==1 then assert(s.tag=="a\0")elseif i==2 then assert(s.tag=="b\0\t\n\r\255")
   else assert(s.damage==15003-i)end
   local id=s.name..s.damage..(s.tag or "")
   assert(not seen[id]) seen[id]=true
 end
 parts={}
end
local before=writes
ok("run") assert(writes==before and scans==1 and files[path]==data)
local c=package.loaded.component
local stores={a={[2]={},[5]={}},b={[0]={}}}
local cap=18
local function remote(a)
  return {address=a,getStorageSlotSize=function(s)assert(stores[a][s],"no matching part") return cap end,
  getStorageOreFilter=function(s)return "" end,
  getStorageConfiguration=function(s,i)assert(i>=1 and i<=63) return stores[a][s][i] end,
  setStorageConfiguration=function(s,i,r)
    if i==fault then error("MFU lost") end
    assert(i>=1 and i<=63)
    if r then assert(r.amount==1 and i<=25 and r.name~="water")end
    if i~=suppress then stores[a][s][i]=r end
    return true
  end}
end
local hostA,hostB="86cd05a4-cf7d-49f4-be9e-143e88fc2325","dd38d495-7cf2-4e0a-98e3-d60f817ee84b"
devices[hostA]="fluid_storagebus" devices[hostB]="fluid_storagebus" devices.c="me_storagebus"
c.methods=function(a)return a=="m" and {allItems=false,getItemsInNetwork=false,getItemInNetwork=false,getFluidsInNetwork=false} or {}end
c.proxy=function(a)
 if a=="w" then return w elseif a=="m" then return me elseif a=="c" then error("touched item bus") end
 return remote(a==hostA and "a" or "b")
end
do
 local oldDevices,oldMethods,oldProxy=devices,c.methods,c.proxy
 devices={m="fluid_interface",w="me_cellworkbench",x="computer",y="screen"}
 local nothing=run("fluid","check")
 assert(nothing:find("OC 未列出 fluid_storagebus",1,true) and nothing:find("fluid_interface",1,true),nothing)
 devices.c="me_storagebus"
 expect("me_storagebus","fluid","check")
 devices.c=nil
 c.methods=function(a)
   local m=oldMethods(a)
   if a=="m" then m.getStorageSlotSize=false end
   return m
 end
 expect("复合组件","fluid","check")
 c.methods=oldMethods
 for i=1,4 do devices["bus"..i]="fluid_storagebus" end
 local reads=0
 c.proxy=function(a)
   if not a:find("^bus") then return oldProxy(a) end
   return {getStorageSlotSize=function(side)
     reads=reads+1
     if side==tonumber(a:sub(-1)) then return 27 end
     error("no matching part")
   end}
 end
 expect("4 个流体总线组件，4 个可用面","fluid","check")
 assert(reads==24)
 c.proxy=function(a)
   if a=="bus2" then return nil,"disconnected" end
   if a=="bus3" then return {} end
   if a=="bus4" then return {getStorageSlotSize=function()return nil,"not ready" end} end
   return {getStorageSlotSize=function()error("no matching part")end}
 end
 local failed=run("fluid","check")
 for _,msg in ipairs{"disconnected","getStorageSlotSize","not ready","no matching part","4 个流体总线组件，0 个可用面"} do
   assert(failed:find(msg,1,true),failed)
 end
 devices,c.methods,c.proxy=oldDevices,oldMethods,oldProxy
 output(_VERSION,"PASS bus diagnostics: absent, composite, item-only, four buses, failed sides")
end
local names={"熔融铁","熔融铜","氧气","氮气","蒸汽","氢气","硫酸","蒸馏水","液态空气","氩气","氯气","甲烷","乙烯","重油","轻油","氦气","氨","苯","氟气","乙醇","盐酸","液氮","熔融锡","熔融铝","熔融铅"}
local ids={"molten.iron","molten.copper","oxygen","nitrogen","steam","hydrogen","sulfuricacid","ic2distilledwater","liquidair","argon","chlorine","methane","ethylene","heavyoil","lightoil","helium","ammonia","benzene","fluorine","ethanol","hydrochloricacid","liquidnitrogen","molten.tin","molten.aluminium","molten.lead"}
local function seed()
 for i=1,53 do src[i]={name=ids[i] or "fluid"..i,label=names[i],amount=math.floor(9876543210000/i)}end
 src[54]={name="tagged",hasTag=true,amount=999999999999}
 src[55]=src[2]
 src[56]={name="water",label="Water",amount=4503702970707795}
 for _,device in pairs(stores) do for _,p in pairs(device)do
   for i=1,63 do p[i]={name="old"..i}end
 end end
end
local function chooseBus(n)
 local answers={tostring(n),"",""}
 io.read=function()return table.remove(answers,1)end
end
local function legacyWater(n)
 local dir="/home/cell8-tfft"
 local t={"CELL8v1\ttfft\t"..me.address.."\t"..n.."\t0"}
 for i=1,n do
   local id=({"water","oxygen","saltwater","ic2distilledwater"})[i] or "liquid"..i
   t[#t+1]=table.concat({i,1000-i,id,0,"",id},"\t")
 end
 local payload=table.concat(t,"\n").."\n"
 local sum=1
 for i=1,#payload do sum=(sum*31+payload:byte(i))%2147483647 end
 files={[dir]=true,[dir.."/plan.tsv"]=payload.."END\t"..sum.."\n"}
 return dir,tostring(sum)
end
do
 local saved=files
 local dir,token=legacyWater(463)
 local old=files[dir.."/plan.tsv"]
 expect("462 种，19 组","fluid","list","1")
 assert(files[dir.."/plan.tsv"]==old)
 cap=27
 chooseBus(1) ok("fluid","run")
 assert(stores.a[2][1].name=="oxygen" and stores.a[2][2].name=="saltwater")
 assert(stores.a[2][3].name=="ic2distilledwater" and stores.a[2][25].name=="liquid26")
 ok("fluid","verify","1","1")
 expect("liquid27","fluid","list","2")
 dir,token=legacyWater(26)
 expect("25 种，1 组","fluid","list","1")
 files[dir.."/2.start"]=token.."-2@"..hostB.."/0"
 files[dir.."/2.done"]=files[dir.."/2.start"]
 expect("liquid26","fluid","list","2")
 chooseBus(1) expect("普通水","fluid","run")
 assert(not files[dir.."/1.start"])
 files={} src={{name="water",amount=1000}}
 expect("普通水","fluid","scan")
 assert(not files[dir])
 src[2]={name="heavywater",amount=800,label="Water"}
 src[3]={name="saltwater",amount=600}
 ok("fluidcell","scan")
 local cell=files["/home/cell8-fluid/plan.tsv"]
 assert(not cell:find("\twater\t",1,true) and cell:find("\theavywater\t",1,true) and cell:find("\tsaltwater\t",1,true))
 files={} src={{name="water",damage=0,size=99}}
 ok("scan")
 assert(files[path]:find("\twater\t",1,true))
 files=saved src={} cap=18
 output(_VERSION,"PASS water exclusion, 463 -> 462, existing progress, group boundaries, other fluids and items")
end
seed()
ok("fluid","scan")
src={}
chooseBus(1) expect("容量卡","fluid","run") assert(stores.a[2][1].name=="old1")
cap=27 fault=13 chooseBus(1) expect("MFU lost","fluid","run")
assert(not files["/home/cell8-tfft/1.done"])
fault=0 chooseBus(2) expect("原总线","fluid","run")
chooseBus(1) ok("fluid","run")
chooseBus(1) expect("已分给","fluid","run")
chooseBus(2) ok("fluid","run")
suppress=60 chooseBus(3) expect("回读不符","fluid","run")
suppress=0 chooseBus(3) ok("fluid","run")
for g,p in ipairs{stores.a[2],stores.a[5],stores.b[0]}do
 ok("fluid","verify",tostring(g),tostring(g))
 for i=1,63 do
   local k=(g-1)*25+i
   if i<=25 and k<=53 then assert(p[i].name==(ids[k] or "fluid"..k)) else assert(p[i]==nil)end
 end
end
output(_VERSION,"PASS item 504, resume, tagged NBT, TFFT 25+25+3, wrong bus, interrupted, hidden slots")
package.loaded.unicode={wlen=span,wtrunc=trunc}
package.loaded.term={setCursorBlink=function()end,clear=function()end,setCursor=function()end}
local width,height,bg,fg
c.gpu={getResolution=function()return width,height end,getScreen=function()return "screen" end,
 getForeground=function()return 0xffffff end,getBackground=function()return 0 end,
 setForeground=function(n) fg=n end,setBackground=function(n)bg=n end,
 set=function(x,y,s)put(x,y,s,fg)end,fill=function(x,y,w,h)rect(x,y,w,h,bg)end}
local queue
package.loaded.event={pull=function()
 local step=table.remove(queue,1)
 if type(step)=="function" then step=step() end
 local x,y=click(step)
 return "touch","screen",x,y,0
end}
for _,size in ipairs{80,160}do
 files={} src={} seed()
 width,height=size,size==80 and 25 or 50
 init(width,height)
 legacyWater(463)
 local attached=devices
 devices={m="fluid_interface",w="me_cellworkbench",x="computer"}
 queue={function()
   click("OC 未列出 fluid_storagebus") snap("nobus")
   devices=attached
   return "刷新"
 end,function()click("选择目标  (3)") return "退出" end}
 ok("fluid")
 assert(#queue==0)
 queue={function()
   click("462 种") click("oxygen") click("saltwater") click("ic2distilledwater")
   snap("waterless") return "退出"
 end}
 ok("fluid")
 assert(#queue==0)
 files={}
 queue={function() snap("start") return "TFFT 流体" end,"扫描 AE","选择目标",function()snap("devices")return "北面" end,
 function()snap("tfft")return "写入第" end,function()snap("confirm")return "取消" end,
 "写入第",function()assert(stores.a[2][1].name=="old1") return "确认替换" end,function()assert(stores.a[2][1].name=="molten.iron")return "选择目标" end,
 "东面","写入第","确认替换","选择目标","下面","写入第","确认替换","核对","刷新","退出"}
 ok()
 assert(#queue==0 and files["/home/cell8-tfft/3.done"])
 files={} src={} parts={[63]={name="old",damage=3}}
 for i=1,504 do src[i]={name="gregtech:gt.metaitem.01",damage=i,label="示例材料 "..i,size=1234567890-i}end
 queue={"扫描 AE",function()snap("item")return "写入第" end,"确认替换","退出"}
 ok()
 assert(#queue==0 and files[itemDir.."/1.done"] and parts[63].damage==63)
 local previous=me.getItemInNetwork
 local beforeScan=writes
 files={}
 me.getItemInNetwork=function(q)
   if q.damage==2010 then
     return {name=q.name,damage=2010.0,label="Carbon Dust",size=133700000,id=7618}
   end
 end
 for i=1,504 do src[i].size=100000000-i end
 queue={"扫描 AE",function()click("补回 1") click("Carbon Dust") snap("recovered")return "退出" end}
 ok()
 assert(#queue==0 and files[path] and not files[itemDir.."/1.done"] and writes==beforeScan)
 me.getItemInNetwork=previous
end
output(_VERSION,"PASS UI actions, confirmation, cancel, item and fluid, 80x25 + 160x50")
