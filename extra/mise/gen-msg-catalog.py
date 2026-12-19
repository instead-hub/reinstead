#!/usr/bin/env python3
"""Regenerate the parser message catalog (MSG_* lvalues) in core.mise.

Reads the engine parser sources (data/stead3/parser/*.lua), collects every
mp.msg.* key and the argument types the engine passes at its call sites, and
rewrites the "Parser message catalog" section of core.mise. Run after the
engine's messages change:

    python3 extra/mise/gen-msg-catalog.py
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CORE = ROOT / "extra" / "mise" / "core.mise"
MARKER = "# --- Parser message catalog"

HEADER = """# --- Parser message catalog -------------------------------------------------
# One lvalue per engine message (mp.msg.*), named MSG_<KEY> (nested keys:
# MSG_<GROUP>_<SUB>). Prototype is `str | fn(args)` with the concrete argument
# types the engine passes at its call sites (obj/str/num/direction; 0-arg for
# paren-less `mp:message 'X'`); pure string messages are `str`. Override in init:
#   fn init()
#     MSG_HELP = "Своя справка."
#     MSG_UNKNOWN_OBJ = &(w: str) say "Не знаю: {w}"
"""

# Concrete argument types per message, from the engine call sites.
OBJ, STR, NUM, DIR = "obj", "str", "num", "direction"
ARGMAP = {
    "CLOSE_BEFORE": [OBJ], "DISROBE_BEFORE": [OBJ], "DROPPING_ALL": [OBJ],
    "LIVE_ACTION": [OBJ], "NO_LIVE_ACTION": [OBJ], "NOROOM": [OBJ],
    "TAKE_BEFORE": [OBJ], "TAKING_ALL": [OBJ], "INFODSC": [OBJ], "NOTINV": [OBJ],
    "Exam.NOTHING": [OBJ],
    "COMPASS_EXAM": [DIR, OBJ], "ENUM": [NUM, OBJ], "Exam.CONTENT": [OBJ, OBJ],
    "INCOMPLETE_EXTRA": [STR], "INCOMPLETE_NOUN": [STR], "INCOMPLETE_SECOND_NOUN": [STR],
    "SCORE": [NUM],
    "UNKNOWN_OBJ": [STR], "UNKNOWN_VERB": [STR], "UNKNOWN_VERB_HINT": [STR],
    "UNKNOWN_WORD": [STR],
    "MetaTranscript.FILE": [STR], "MetaTranscript.OFF": [STR], "MetaTranscript.ON": [STR],
}


def collect():
    text = "\n".join(p.read_text(encoding="utf-8")
                     for p in sorted((ROOT / "data" / "stead3" / "parser").glob("*.lua"))
                     if not p.name.startswith("."))
    # `mp.msg.X = …` (also indented) and `function mp.msg.X(…)` definitions
    keys = set(re.findall(r"^\s*mp\.msg\.([A-Za-z_0-9.]+)\s*=", text, re.M))
    keys |= set(re.findall(r"^\s*function\s+mp\.msg\.([A-Za-z_0-9.]+)\s*\(", text, re.M))
    keys = {k for k in keys if not k.startswith("verbs.") and k != "verbs"}
    groups = {k.split(".")[0] for k in keys if "." in k}
    scalars = {k for k in keys if "." not in k and k not in groups}
    nested = {k for k in keys if "." in k}
    # function defaults: how many parameters the engine's own function takes
    func_params = {}
    for m in re.finditer(
            r"^\s*(?:mp\.msg\.([A-Za-z_0-9.]+)\s*=\s*function|function\s+mp\.msg\.([A-Za-z_0-9.]+))\s*\(([^)]*)\)",
            text, re.M):
        key = m.group(1) or m.group(2)
        n = len([x for x in m.group(3).split(",") if x.strip()])
        func_params[key] = max(func_params.get(key, 0), n)
    zero = set(re.findall(r"mp:(?:message|mesg)\s*\(\s*['\"]([^'\"]+)['\"]\s*\)", text))
    zero |= set(re.findall(r"mp:(?:message|mesg)\s+['\"]([^'\"]+)['\"]", text))
    return scalars, nested, func_params, zero


def proto(key, func_params, zero):
    if key in ARGMAP:
        return "str | fn(" + ", ".join(ARGMAP[key]) + ")"
    if key.startswith("HAS_"):          # dispatched dynamically as mp:mesg(n, ob)
        return "str | fn(obj)"
    if key in func_params and func_params[key] > 0:
        raise SystemExit(f"unknown arg types for {key}: add it to ARGMAP "
                         f"(default function takes {func_params[key]} arg(s))")
    if key in zero or key in func_params:
        return "str | fn()"
    return "str"


def main():
    scalars, nested, func_params, zero = collect()
    lines, seen = [], {}
    for key in sorted(scalars | nested):
        nm = "MSG_" + key.upper().replace(".", "_")
        if nm in seen:
            print(f"duplicate name {nm}: {key} vs {seen[nm]}", file=sys.stderr)
            continue
        seen[nm] = key
        lines.append(f'extern lvalue {nm} -> {proto(key, func_params, zero)} = "mp.msg.{key}"')
    src = CORE.read_text(encoding="utf-8")
    base = src[:src.index(MARKER)].rstrip() + "\n\n" if MARKER in src else src.rstrip() + "\n\n"
    CORE.write_text(base + HEADER + "\n".join(lines) + "\n", encoding="utf-8")
    print(f"catalog: {len(lines)} messages ({len(scalars)} scalar, {len(nested)} nested) -> {CORE}")


if __name__ == "__main__":
    main()