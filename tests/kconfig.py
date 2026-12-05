#!/usr/bin/env python3
"""Small KConfig test double for clean-room profile tests off Arch."""
import configparser
from pathlib import Path
import sys

file = Path(sys.argv[2])
group, key = sys.argv[4], sys.argv[6]
cfg = configparser.ConfigParser(interpolation=None)
cfg.optionxform = str
cfg.read(file)
if Path(sys.argv[0]).name == "kwriteconfig6":
    if group not in cfg:
        cfg.add_section(group)
    cfg[group][key] = sys.argv[7]
    with file.open("w") as f:
        cfg.write(f, space_around_delimiters=False)
else:
    print(cfg.get(group, key, fallback=""))
