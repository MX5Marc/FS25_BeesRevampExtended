"""Check the packaged XML against defaults passed through the Lua config loader."""

import argparse
from pathlib import Path
import subprocess
import xml.etree.ElementTree as ET


ROOT = Path(__file__).resolve().parents[1]
READ_DEFAULTS = """
XMLValueType = { FLOAT = 'float' }
XMLSchema = { new = function() return { register = function() end } end }
XMLFile = {
    load = function()
        return {
            getValue = function(_, key, default)
                print(key, string.format('%.17g', default))
                return default
            end,
            delete = function() end
        }
    end
}
dofile('src/colonysimulation.lua')
ColonySimulation.loadConfig('config/colonySimulation.xml')
"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("lua", help="Lua 5.4 executable")
    parser.add_argument("--xml", type=Path, default=ROOT / "config" / "colonySimulation.xml")
    args = parser.parse_args()

    root = ET.parse(args.xml).getroot()
    if root.tag != "colonySimulation":
        raise SystemExit(f"{args.xml}: expected a colonySimulation root, got {root.tag}")

    output = subprocess.run(
        [args.lua, "-e", READ_DEFAULTS], cwd=ROOT, check=True, capture_output=True, text=True
    ).stdout
    lua_defaults = {}
    for line in output.splitlines():
        key, value = line.split()
        if not key.startswith("colonySimulation#"):
            raise SystemExit(f"Unexpected Lua settings path: {key}")
        name = key.removeprefix("colonySimulation#")
        if name in lua_defaults:
            raise SystemExit(f"Duplicate Lua default: {name}")
        lua_defaults[name] = float(value)
    if not lua_defaults:
        raise SystemExit("The Lua loader reported no settings")

    missing = sorted(lua_defaults.keys() - root.attrib.keys())
    extra = sorted(root.attrib.keys() - lua_defaults.keys())
    if missing or extra:
        raise SystemExit(f"XML settings differ from Lua (missing: {missing}; unexpected: {extra})")
    for name, default in sorted(lua_defaults.items()):
        try:
            packaged = float(root.attrib[name])
        except ValueError:
            raise SystemExit(f"XML setting {name} is not numeric: {root.attrib[name]}") from None
        if packaged != default:
            raise SystemExit(f"XML setting {name} is {packaged}, but the Lua fallback is {default}")
    print(f"Packaged XML matches all {len(lua_defaults)} Lua defaults")


if __name__ == "__main__":
    main()
