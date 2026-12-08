"""Run tools/test-bags.lua: IronbarkUI/Bags.lua against a fake of the game's API.

    python -I tools/test-bags.py
"""
import pathlib
import sys

import lupa

root = pathlib.Path(__file__).resolve().parent.parent
lua = lupa.LuaRuntime()
lua.globals().BAGS_SOURCE = (root / "IronbarkUI" / "Bags.lua").read_text(encoding="utf-8")
try:
    lua.execute((root / "tools" / "test-bags.lua").read_text(encoding="utf-8"))
except Exception as err:  # a failed check or a Lua error in Bags.lua
    print("FAILED:", err)
    sys.exit(1)
