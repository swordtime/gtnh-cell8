"""Run the actual Cell8 installer on a private filesystem under TEMP."""
from pathlib import Path
from tempfile import TemporaryDirectory
from lupa import lua52, lua53
import os
import re
import sys
import urllib.request

root = Path(__file__).resolve().parents[1]
release = (root / "cell8.lua").read_bytes().replace(b"\r\n", b"\n")
url = "https://raw.githubusercontent.com/swordtime/gtnh-cell8/main/cell8.lua"
version = re.match(rb'local VERSION="([\d.]+)"', release)[1]
assert release.strip().endswith(b"-- END Cell8 " + version)
assert f"wget -f {url} /tmp/c8setup.lua && /tmp/c8setup install" in (root / "README.md").read_text(encoding="utf-8")


def exercise(engine):
    lua = engine.LuaRuntime(encoding=None, unpack_returned_tuples=True)
    env = lua.globals()
    log = []
    env.record = log.append
    lua.execute(br'''
      local open=io.open
      io.open=function(p,m) return open("."..p,m) end
      print=function(s)record(s)end
      package.loaded.component={}
      package.loaded.computer={uptime=function()return 123.45 end}
      package.loaded.filesystem={
        exists=function(p)
          local f=io.open(p,"rb")
          if f then f:close() return true end
          return false
        end,
        isDirectory=function()return false end,
        isLink=function()return false end,
        rename=function(a,b)
          if failMove and b=="/home/cell8.lua" and a:find(".new",1,true) then
            return nil,"simulated rename failure"
          end
          return os.rename("."..a,"."..b)
        end,
        remove=function(p)return os.remove("."..p) end
      }
      package.loaded.internet={request=function(url)
        requested=url
        local i=1
        return function()
          if disconnect and i>1 then error("offline") end
          if i>#body then return end
          local chunk=body:sub(i,i+1023)
          i=i+1024
          return chunk
        end
      end}
    ''')
    def run(src, cmd, expected):
        log.clear()
        lua.execute(src, cmd)
        assert expected.encode() in b"\n".join(log), log

    setup = Path("tmp/c8setup.lua")
    target = Path("home/cell8.lua")
    backup = Path("home/cell8.lua.bak")
    for d in ("home", "tmp"):
        Path(d).mkdir()
    for folder in ("cell8-item", "cell8full-item", "cell8-tfft", "cell8-fluid"):
        directory = Path("home") / folder
        directory.mkdir()
        (directory / "plan.tsv").write_bytes(b"preserve")
    setup.write_bytes(release)
    run(setup.read_bytes(), b"install", "已安装")
    assert target.read_bytes() == release and not backup.exists()
    run(target.read_bytes(), b"version", version.decode())
    old = b"-- v2 with local edits\n"
    target.write_bytes(old)
    run(setup.read_bytes(), b"install", "已备份")
    assert backup.read_bytes() == old and target.read_bytes() == release
    env.body = release
    run(target.read_bytes(), b"update", "已是最新")
    assert env.requested.decode().split("?")[0] == url
    assert not Path("home/cell8.lua.bak.1").exists()
    for invalid in (b"<html>error</html>", release[:-80], release.replace(b"local args", b"end local args", 1)):
        env.body = invalid
        run(release, b"update", "停止")
        assert target.read_bytes() == release
    env.body = release.replace(version, b"99.0.0")
    env.disconnect = True
    run(release, b"update", "offline")
    env.disconnect = False
    env.failMove = True
    run(release, b"update", "simulated rename failure")
    assert target.read_bytes() == release and not list(Path("home").glob("*.new*"))
    env.failMove = False
    run(release, b"update", "已安装")
    assert target.read_bytes() == env.body and backup.read_bytes() == old
    assert Path("home/cell8.lua.bak.1").read_bytes() == release
    env.body = release
    run(target.read_bytes(), b"update", "停止降级")
    assert b"99.0.0" in target.read_bytes()
    plans = list(Path("home").glob("*/plan.tsv"))
    assert len(plans) == 4 and all(p.read_bytes() == b"preserve" for p in plans)
    print(engine.__name__, "PASS install, backup, version, current, invalid, offline, rollback, upgrade, downgrade, plans")


if "--live" in sys.argv:
    with urllib.request.urlopen(url, timeout=30) as response:
        assert response.read() == release, "GitHub Raw does not match the local release"
    print("PASS GitHub Raw matches local release")
for runtime in (lua52, lua53):
    with TemporaryDirectory(prefix="cell8-") as directory:
        cwd = Path.cwd()
        try:
            os.chdir(directory)
            exercise(runtime)
        finally:
            os.chdir(cwd)
