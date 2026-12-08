"""Rough Lua 5.1 sanity check: tokenizer, block/bracket balance, and a list of
identifiers that are never declared locally (to eyeball against the WoW API)."""
import re
import sys

KEYWORDS = {"and", "break", "do", "else", "elseif", "end", "false", "for", "function",
            "if", "in", "local", "nil", "not", "or", "repeat", "return", "then", "true",
            "until", "while"}


def tokenize(src):
    i, n, line = 0, len(src), 1
    toks = []
    while i < n:
        c = src[i]
        if c == "\n":
            line += 1; i += 1; continue
        if c.isspace():
            i += 1; continue
        if src.startswith("--", i):
            m = re.match(r"--\[(=*)\[", src[i:])
            if m:
                close = "]" + m.group(1) + "]"
                j = src.find(close, i)
                if j < 0: raise SyntaxError(f"unclosed long comment at line {line}")
                line += src.count("\n", i, j); i = j + len(close)
            else:
                j = src.find("\n", i); i = n if j < 0 else j
            continue
        m = re.match(r"\[(=*)\[", src[i:])
        if m:
            close = "]" + m.group(1) + "]"
            j = src.find(close, i)
            if j < 0: raise SyntaxError(f"unclosed long string at line {line}")
            line += src.count("\n", i, j); toks.append(("str", "", line)); i = j + len(close); continue
        if c in "'\"":
            j = i + 1
            while j < n and src[j] != c:
                if src[j] == "\\": j += 1
                if src[j] == "\n": raise SyntaxError(f"newline in string at line {line}")
                j += 1
            if j >= n: raise SyntaxError(f"unclosed string at line {line}")
            toks.append(("str", src[i + 1:j], line)); i = j + 1; continue
        m = re.match(r"0x[0-9a-fA-F]+|\d+\.?\d*(?:[eE][+-]?\d+)?|\.\d+", src[i:])
        if m and (c.isdigit() or (c == "." and i + 1 < n and src[i + 1].isdigit())):
            toks.append(("num", m.group(0), line)); i += len(m.group(0)); continue
        m = re.match(r"[A-Za-z_][A-Za-z0-9_]*", src[i:])
        if m:
            w = m.group(0)
            toks.append(("kw" if w in KEYWORDS else "name", w, line)); i += len(w); continue
        for op in ("...", "..", "==", "~=", "<=", ">="):
            if src.startswith(op, i):
                toks.append(("op", op, line)); i += len(op); break
        else:
            if c in "+-*/%^#<>=(){}[];:,.":
                toks.append(("op", c, line)); i += 1
            else:
                raise SyntaxError(f"unexpected char {c!r} at line {line}")
    return toks


def check_blocks(toks):
    stack, expect_do = [], 0
    brackets = []
    pairs = {")": "(", "]": "[", "}": "{"}
    for kind, v, line in toks:
        if kind == "op":
            if v in "([{": brackets.append((v, line))
            elif v in ")]}":
                if not brackets or brackets[-1][0] != pairs[v]:
                    raise SyntaxError(f"unbalanced {v} at line {line}")
                brackets.pop()
            continue
        if kind != "kw": continue
        if v in ("function", "if"):
            stack.append((v, line))
        elif v in ("for", "while"):
            stack.append((v, line)); expect_do += 1
        elif v == "do":
            if expect_do: expect_do -= 1
            else: stack.append(("do", line))
        elif v == "repeat":
            stack.append(("repeat", line))
        elif v == "until":
            if not stack or stack[-1][0] != "repeat": raise SyntaxError(f"until without repeat at line {line}")
            stack.pop()
        elif v == "end":
            if not stack or stack[-1][0] == "repeat": raise SyntaxError(f"unexpected end at line {line}")
            stack.pop()
        elif v in ("then", "elseif", "else"):
            if not stack or stack[-1][0] != "if": raise SyntaxError(f"{v} outside if at line {line}")
    if stack: raise SyntaxError(f"unclosed blocks: {stack[-5:]}")
    if brackets: raise SyntaxError(f"unclosed brackets: {brackets[-5:]}")
    if expect_do: raise SyntaxError("for/while without do")


def undeclared(toks):
    declared, used = set(), {}
    for idx, (kind, v, line) in enumerate(toks):
        prev = toks[idx - 1] if idx else ("", "", 0)
        nxt = toks[idx + 1] if idx + 1 < len(toks) else ("", "", 0)
        if kind != "name": continue
        if prev[1] in (".", ":"): continue
        if prev[1] in ("{", ",") and nxt[1] == "=" and toks[idx + 2][1] != "=" if idx + 2 < len(toks) else False:
            # table constructor key (approximate)
            pass
        # declarations
        j = idx - 1
        while j >= 0 and toks[j][1] == ",": j -= 2
        if j >= 0 and toks[j][1] in ("local", "for"):
            declared.add(v); continue
        if prev[1] == "function" and toks[idx - 2][1] == "local":
            declared.add(v); continue
        used.setdefault(v, line)
    # function parameters
    for idx, (kind, v, line) in enumerate(toks):
        if v == "function":
            k = idx + 1
            while k < len(toks) and toks[k][1] != "(": k += 1
            k += 1
            while k < len(toks) and toks[k][1] != ")":
                if toks[k][0] == "name": declared.add(toks[k][1])
                k += 1
    return {k: l for k, l in used.items() if k not in declared}


src = open(sys.argv[1], encoding="utf-8").read()
toks = tokenize(src)
check_blocks(toks)
print(f"OK: {len(toks)} tokens, blocks and brackets balanced")
und = undeclared(toks)
print("Identifiers not declared locally (globals or table keys):")
print(", ".join(f"{k}@{v}" for k, v in sorted(und.items(), key=lambda x: x[1])))
