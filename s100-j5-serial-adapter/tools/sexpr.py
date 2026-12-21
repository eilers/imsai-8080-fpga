"""Minimal S-expression reader/writer for KiCad files (tabs, KiCad style)."""
import re

_TOK = re.compile(r'\s*(?:(\()|(\))|"((?:[^"\\]|\\.)*)"|([^\s()"]+))')


class Str(str):
    """Quoted string atom."""


def parse(text):
    pos = 0
    stack = [[]]
    n = len(text)
    while pos < n:
        m = _TOK.match(text, pos)
        if not m:
            break
        pos = m.end()
        if m.group(1):
            stack.append([])
        elif m.group(2):
            lst = stack.pop()
            stack[-1].append(lst)
        elif m.group(3) is not None:
            stack[-1].append(Str(m.group(3)))
        else:
            stack[-1].append(m.group(4))
    return stack[0][0]


def _atom(a):
    if isinstance(a, Str):
        return '"' + a.replace('\\', '\\\\').replace('"', '\\"') + '"' if False else '"' + a + '"'
    return str(a)


def dumps(node, indent=0):
    """KiCad-like formatting: atoms of a list on the first line, child lists on own lines."""
    if not isinstance(node, list):
        return _atom(node)
    tabs = '\t' * indent
    head = []
    i = 0
    while i < len(node) and not isinstance(node[i], list):
        head.append(_atom(node[i]))
        i += 1
    rest = node[i:]
    if not rest:
        return '(' + ' '.join(head) + ')'
    # short coordinate-like lists stay inline
    if all(isinstance(c, list) and all(not isinstance(x, list) for x in c) for c in rest) and len(rest) <= 0:
        pass
    out = '(' + ' '.join(head)
    for c in rest:
        if isinstance(c, list):
            out += '\n' + tabs + '\t' + dumps(c, indent + 1)
        else:
            out += ' ' + _atom(c)
    out += '\n' + tabs + ')'
    return out


def find(node, name):
    for c in node:
        if isinstance(c, list) and c and c[0] == name:
            return c
    return None


def find_all(node, name):
    return [c for c in node if isinstance(c, list) and c and c[0] == name]
