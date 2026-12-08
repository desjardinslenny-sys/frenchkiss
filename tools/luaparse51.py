"""Lua 5.1 parser with lexical scope resolution.

Usage: python3 luaparse51.py file.lua [...]
Reports syntax errors (with line numbers) and every free name (global read
or write) per file, so forward-reference bugs show up: a name used inside a
function before its `local` declaration resolves to a global.
"""
import re
import sys

KEYWORDS = {"and", "break", "do", "else", "elseif", "end", "false", "for", "function",
            "if", "in", "local", "nil", "not", "or", "repeat", "return", "then", "true",
            "until", "while"}
OPS = ["...", "..", "==", "~=", "<=", ">=", "+", "-", "*", "/", "%", "^", "#", "<", ">",
       "=", "(", ")", "{", "}", "[", "]", ";", ":", ",", "."]


class LuaError(Exception):
    pass


def lex(src):
    toks, i, n, line = [], 0, len(src), 1
    while i < n:
        c = src[i]
        if c == "\n":
            line += 1; i += 1; continue
        if c in " \t\r\f\v":
            i += 1; continue
        if src.startswith("--", i):
            m = re.match(r"--\[(=*)\[", src[i:])
            if m:
                close = "]" + m.group(1) + "]"
                j = src.find(close, i)
                if j < 0: raise LuaError(f"line {line}: unfinished long comment")
                line += src.count("\n", i, j); i = j + len(close)
            else:
                j = src.find("\n", i); i = n if j < 0 else j
            continue
        m = re.match(r"\[(=*)\[", src[i:])
        if m:
            close = "]" + m.group(1) + "]"
            j = src.find(close, i)
            if j < 0: raise LuaError(f"line {line}: unfinished long string")
            toks.append(("string", None, line)); line += src.count("\n", i, j); i = j + len(close); continue
        if c in "'\"":
            j = i + 1
            while True:
                if j >= n or src[j] == "\n": raise LuaError(f"line {line}: unfinished string")
                if src[j] == "\\":
                    if j + 1 < n and src[j + 1] == "\n": line += 1
                    j += 2; continue
                if src[j] == c: break
                j += 1
            toks.append(("string", None, line)); i = j + 1; continue
        m = re.match(r"0[xX][0-9a-fA-F]+|(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?", src[i:])
        if m and (c.isdigit() or (c == "." and i + 1 < n and src[i + 1].isdigit())):
            toks.append(("number", None, line)); i += m.end(); continue
        m = re.match(r"[A-Za-z_][A-Za-z0-9_]*", src[i:])
        if m:
            w = m.group(0)
            toks.append(("kw" if w in KEYWORDS else "name", w, line)); i += m.end(); continue
        for op in OPS:
            if src.startswith(op, i):
                toks.append(("op", op, line)); i += len(op); break
        else:
            raise LuaError(f"line {line}: unexpected character {c!r}")
    toks.append(("eof", None, line))
    return toks


BINPRI = {"or": (1, 1), "and": (2, 2), "<": (3, 3), ">": (3, 3), "<=": (3, 3), ">=": (3, 3),
          "~=": (3, 3), "==": (3, 3), "..": (5, 4), "+": (6, 6), "-": (6, 6), "*": (7, 7),
          "/": (7, 7), "%": (7, 7), "^": (10, 9)}
UNARY_PRI = 8


class Parser:
    def __init__(self, toks):
        self.t, self.p = toks, 0
        self.scopes = [set()]
        self.free = {}  # name -> first line

    # tokens
    def peek(self, k=0): return self.t[self.p + k]
    def check(self, kind, val=None):
        tk = self.peek()
        return tk[0] == kind and (val is None or tk[1] == val)
    def checkop(self, v): return self.check("op", v)
    def checkkw(self, v): return self.check("kw", v)
    def next(self):
        tk = self.t[self.p]; self.p += 1; return tk
    def expect(self, kind, val=None, what=None):
        tk = self.peek()
        if not self.check(kind, val):
            raise LuaError(f"line {tk[2]}: expected {what or val or kind} near {tk[1] or tk[0]!r}")
        return self.next()
    def name(self): return self.expect("name", what="name")[1]

    # scopes
    def open(self): self.scopes.append(set())
    def close(self): self.scopes.pop()
    def declare(self, n): self.scopes[-1].add(n)
    def use(self, n, line):
        for s in reversed(self.scopes):
            if n in s: return
        self.free.setdefault(n, line)

    # grammar
    def chunk(self):
        self.block()
        if not self.check("eof"):
            tk = self.peek(); raise LuaError(f"line {tk[2]}: 'eof' expected near {tk[1] or tk[0]!r}")

    def block_follow(self):
        tk = self.peek()
        return tk[0] == "eof" or (tk[0] == "kw" and tk[1] in ("else", "elseif", "end", "until"))

    def block(self):
        while not self.block_follow():
            if self.checkkw("return"):
                self.next()
                if not self.block_follow() and not self.checkop(";"):
                    self.explist()
                if self.checkop(";"): self.next()
                if not self.block_follow():
                    tk = self.peek(); raise LuaError(f"line {tk[2]}: 'end' expected after return near {tk[1] or tk[0]!r}")
                return
            if self.checkkw("break"):
                self.next()
                if self.checkop(";"): self.next()
                if not self.block_follow():
                    tk = self.peek(); raise LuaError(f"line {tk[2]}: break must be the last statement")
                return
            self.statement()
            if self.checkop(";"): self.next()

    def statement(self):
        tk = self.peek()
        if tk[0] == "kw":
            k = tk[1]
            if k == "if":
                self.next(); self.expr(); self.expect("kw", "then")
                self.open(); self.block(); self.close()
                while self.checkkw("elseif"):
                    self.next(); self.expr(); self.expect("kw", "then")
                    self.open(); self.block(); self.close()
                if self.checkkw("else"):
                    self.next(); self.open(); self.block(); self.close()
                self.expect("kw", "end"); return
            if k == "while":
                self.next(); self.expr(); self.expect("kw", "do")
                self.open(); self.block(); self.close(); self.expect("kw", "end"); return
            if k == "do":
                self.next(); self.open(); self.block(); self.close(); self.expect("kw", "end"); return
            if k == "for":
                self.next(); n1 = self.name()
                if self.checkop("="):
                    self.next(); self.expr(); self.expect("op", ","); self.expr()
                    if self.checkop(","): self.next(); self.expr()
                    self.expect("kw", "do"); self.open(); self.declare(n1)
                else:
                    names = [n1]
                    while self.checkop(","): self.next(); names.append(self.name())
                    self.expect("kw", "in"); self.explist(); self.expect("kw", "do")
                    self.open()
                    for n in names: self.declare(n)
                self.block(); self.close(); self.expect("kw", "end"); return
            if k == "repeat":
                self.next(); self.open(); self.block(); self.expect("kw", "until"); self.expr(); self.close(); return
            if k == "function":
                self.next(); line = self.peek()[2]; n = self.name(); self.use(n, line)
                method = False
                while self.checkop("."): self.next(); self.name()
                if self.checkop(":"): self.next(); self.name(); method = True
                self.funcbody(method); return
            if k == "local":
                self.next()
                if self.checkkw("function"):
                    self.next(); n = self.name(); self.declare(n); self.funcbody(False); return
                names = [self.name()]
                while self.checkop(","): self.next(); names.append(self.name())
                if self.checkop("="): self.next(); self.explist()
                for n in names: self.declare(n)
                return
            raise LuaError(f"line {tk[2]}: unexpected keyword {k!r}")
        # expression statement
        kind = self.suffixedexp()
        if self.checkop("=") or self.checkop(","):
            if kind == "call": raise LuaError(f"line {tk[2]}: cannot assign to a function call")
            while self.checkop(","):
                self.next()
                if self.suffixedexp() == "call": raise LuaError(f"line {tk[2]}: syntax error in assignment")
            self.expect("op", "="); self.explist()
        elif kind != "call":
            raise LuaError(f"line {tk[2]}: syntax error near {self.peek()[1] or self.peek()[0]!r} (statement is not a call)")

    def funcbody(self, method):
        self.expect("op", "(")
        self.open()
        if method: self.declare("self")
        if not self.checkop(")"):
            while True:
                if self.checkop("..."): self.next(); self.declare("arg"); break
                self.declare(self.name())
                if not self.checkop(","): break
                self.next()
        self.expect("op", ")")
        self.block()
        self.expect("kw", "end")
        self.close()

    def explist(self):
        self.expr()
        while self.checkop(","): self.next(); self.expr()

    def primaryexp(self):
        tk = self.peek()
        if tk[0] == "name":
            self.next(); self.use(tk[1], tk[2]); return "var"
        if self.checkop("("):
            self.next(); self.expr(); self.expect("op", ")"); return "paren"
        raise LuaError(f"line {tk[2]}: unexpected symbol near {tk[1] or tk[0]!r}")

    def args(self):
        tk = self.peek()
        if self.checkop("("):
            line = tk[2]; self.next()
            if not self.checkop(")"): self.explist()
            self.expect("op", ")")
        elif self.checkop("{"):
            self.table()
        elif tk[0] == "string":
            self.next()
        else:
            raise LuaError(f"line {tk[2]}: function arguments expected")

    def suffixedexp(self):
        kind = self.primaryexp()
        while True:
            tk = self.peek()
            if self.checkop("."):
                self.next(); self.name(); kind = "var"
            elif self.checkop("["):
                self.next(); self.expr(); self.expect("op", "]"); kind = "var"
            elif self.checkop(":"):
                self.next(); self.name(); self.args(); kind = "call"
            elif self.checkop("(") or self.checkop("{") or tk[0] == "string":
                self.args(); kind = "call"
            else:
                return kind

    def table(self):
        self.expect("op", "{")
        while not self.checkop("}"):
            if self.checkop("["):
                self.next(); self.expr(); self.expect("op", "]"); self.expect("op", "="); self.expr()
            elif self.check("name") and self.peek(1)[0] == "op" and self.peek(1)[1] == "=":
                self.next(); self.next(); self.expr()
            else:
                self.expr()
            if self.checkop(",") or self.checkop(";"):
                self.next()
            else:
                break
        self.expect("op", "}")

    def simpleexp(self):
        tk = self.peek()
        if tk[0] in ("number", "string"): self.next(); return
        if tk[0] == "kw" and tk[1] in ("nil", "true", "false"): self.next(); return
        if self.checkop("..."): self.next(); return
        if self.checkop("{"): self.table(); return
        if self.checkkw("function"): self.next(); self.funcbody(False); return
        self.suffixedexp()

    def expr(self, limit=0):
        tk = self.peek()
        if (tk[0] == "kw" and tk[1] == "not") or (tk[0] == "op" and tk[1] in ("-", "#")):
            self.next(); self.expr(UNARY_PRI)
        else:
            self.simpleexp()
        while True:
            tk = self.peek()
            op = tk[1] if tk[0] in ("op", "kw") else None
            if op in BINPRI and BINPRI[op][0] > limit:
                self.next(); self.expr(BINPRI[op][1])
            else:
                return


def check(path):
    src = open(path, encoding="utf-8").read()
    p = Parser(lex(src))
    p.chunk()
    return p.free


if __name__ == "__main__":
    status = 0
    for path in sys.argv[1:]:
        try:
            free = check(path)
            names = sorted(free, key=lambda k: free[k])
            print(f"{path}: OK")
            print("  free names:", ", ".join(f"{n}@{free[n]}" for n in names))
        except LuaError as e:
            status = 1
            print(f"{path}: SYNTAX ERROR {e}")
    sys.exit(status)
