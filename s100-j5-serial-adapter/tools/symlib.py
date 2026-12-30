"""Load KiCad library symbols, flatten `extends`, compute pin geometry."""
import copy, os
from sexpr import parse, find, find_all, Str

import shutil
import subprocess
import tempfile

SYMDIR = next((p for p in (
    '/usr/share/kicad/symbols',
    '/app/extensions/Library/symbols',
    '/app/extensions/Library/Symbols/symbols',
) if os.path.isdir(p)), '/usr/share/kicad/symbols')
PROJ_SYM = os.path.join(os.path.dirname(__file__), '..', 'libraries')
# The distribution ships some libraries in an older file format; embedding those verbatim makes
# ERC report "symbol doesn't match library". Upgrade a private copy first (kicad-cli sym upgrade).
CACHE = os.environ.get('J5_SYMCACHE', os.path.join(tempfile.gettempdir(), 'j5-symcache'))
_cache = {}


def _lib(name):
    if name not in _cache:
        os.makedirs(CACHE, exist_ok=True)
        dst = os.path.join(CACHE, name + '.kicad_sym')
        if not os.path.exists(dst):
            src = os.path.join(PROJ_SYM, name + '.kicad_sym')
            if not os.path.isfile(src):
                src = os.path.join(SYMDIR, name + '.kicad_sym')
            shutil.copy(src, dst)
            subprocess.run(['kicad-cli', 'sym', 'upgrade', '--force', dst], check=True, capture_output=True)
        _cache[name] = parse(open(dst).read())
    return _cache[name]


def raw_symbol(lib, name):
    for c in _lib(lib):
        if isinstance(c, list) and c and c[0] == 'symbol' and c[1] == name:
            return c
    raise KeyError(lib + ':' + name)


def flat_symbol(lib, name):
    """Return a self-contained symbol node (extends resolved), named `name`."""
    sym = copy.deepcopy(raw_symbol(lib, name))
    ext = find(sym, 'extends')
    if not ext:
        return sym
    parent = flat_symbol(lib, ext[1])
    parent[1] = Str(name)
    pname = ext[1]
    for sub in find_all(parent, 'symbol'):
        sub[1] = Str(str(sub[1]).replace(pname + '_', name + '_', 1))
    # child's properties override the parent's
    child_props = {p[1]: p for p in find_all(sym, 'property')}
    new = []
    seen = set()
    for c in parent:
        if isinstance(c, list) and c and c[0] == 'property' and c[1] in child_props:
            new.append(child_props[c[1]])
            seen.add(c[1])
        else:
            new.append(c)
    # insert any additional child properties before the first sub-symbol
    extra = [p for k, p in child_props.items() if k not in seen]
    if extra:
        idx = next(i for i, c in enumerate(new) if isinstance(c, list) and c and c[0] == 'symbol')
        new[idx:idx] = extra
    return new


def pins(symnode):
    """{number: dict(x,y,angle,name,type,unit)} in library coordinates (y up)."""
    out = {}
    for sub in find_all(symnode, 'symbol'):
        # sub name: <name>_<unit>_<style>
        parts = str(sub[1]).rsplit('_', 2)
        unit = int(parts[1])
        for p in find_all(sub, 'pin'):
            at = find(p, 'at')
            num = str(find(p, 'number')[1])
            hide = 'hide' in p or (find(p, 'hide') is not None and find(p, 'hide')[1] == 'yes')
            out.setdefault(num, []).append(dict(x=float(at[1]), y=float(at[2]), angle=float(at[3]),
                                                 name=str(find(p, 'name')[1]), type=p[1], unit=unit,
                                                 length=float(find(p, 'length')[1]), hide=hide))
    return out
