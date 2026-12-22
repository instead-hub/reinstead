"""Implicit parameter names (single source of truth).

These names are compiler-side sugar: the engine calls handlers positionally,
so the names only exist in mise bodies and in the emitted Lua locals.
"""
SELF = "s"           # self parameter of blocks, handlers and dialogues
EVENT_ARG = "ev"     # event name parameter of Any/Default handlers
CURRENT_EVENT = frozenset({EVENT_ARG, "event"})


def handler_arg_name(i: int) -> str:
    """Default name of event argument `i`: w, wh, w2, w3, …"""
    return "w" if i == 0 else "wh" if i == 1 else f"w{i}"
