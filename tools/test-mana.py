"""Run tools/test-mana.lua: IronbarkUI/ManaRegen.lua against a fake of the game's API.

    python -I tools/test-mana.py
"""
import pathlib
import sys

import lupa

root = pathlib.Path(__file__).resolve().parent.parent
lua = lupa.LuaRuntime()
lua.globals().SOURCE = (root / "IronbarkUI" / "ManaRegen.lua").read_text(encoding="utf-8")
try:
    lua.execute((root / "tools" / "test-mana.lua").read_text(encoding="utf-8"))
except Exception as err:  # a failed check or a Lua error in ManaRegen.lua
    print("FAILED:", err)
    sys.exit(1)
