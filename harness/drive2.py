import sys
from lupa.lua54 import LuaRuntime
rt = LuaRuntime(unpack_returned_tuples=True, register_eval=False)
try:
    rt.execute(open("/tmp/claude-0/s/896158952086/scratchpad/harness/run2.lua").read())
except Exception as e:
    print("LUA ERROR:", e, file=sys.stderr)
