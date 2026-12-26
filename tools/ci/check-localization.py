#!/usr/bin/env python3
"""Check English→Russian gettext coverage in the runtime sparse checkout (standard library).
Identifiers, physical keys, numbers and debug tools do not require translations.
"""
import ast
import pathlib
import re
import sys
ROOT = pathlib.Path(__file__).resolve().parents[2]
LITERAL = r'"(?:\\.|[^"\\])*"'
BINDING = re.compile(r'{[a-zA-Z_]+}')
FORMAT = re.compile(r'%(?:\d+)?(?:\.\d+)?[dfs]|%%')
ALLOWED = {'E', 'W A S D', 'English', 'Русский', 'English / Русский'}
errors = []
def catalog():
    # Project catalog uses the singular gettext subset, including continuation lines.
    entries = {}
    key = val = None
    field = ''
    def flush():
        if key and (not val or key in entries or FORMAT.findall(key) != FORMAT.findall(val) or sorted(BINDING.findall(key)) != sorted(BINDING.findall(val))):
            errors.append(f'invalid, duplicate, or changed format specifiers: {key!r}')
        if key:
            entries[key] = val
    for line in (ROOT / 'scripts/i18n/ru.po').read_text(encoding='utf-8').splitlines():
        if line.startswith('msgid '):
            flush()
            key = ast.literal_eval(line[6:]); val = None; field = 'id'
        elif line.startswith('msgstr '):
            val = ast.literal_eval(line[7:]); field = 'str'
        elif line.startswith('"'):
            if field == 'id': key += ast.literal_eval(line)
            if field == 'str': val += ast.literal_eval(line)
        elif line and not line.startswith('#'):
            errors.append(f'unhandled PO syntax: {line}')
    flush()
    return entries

def meaningful(s):
    # Pure formats, input keys, or text-free engravings do not need translations.
    return s not in ALLOWED and re.search(r'[A-Za-zА-Яа-яЁё]', FORMAT.sub('',s)) is not None

def check(tree, known):
    def require(source, raw):
        if meaningful(raw) and raw not in known:
            errors.append(f'{source}: missing English/Russian pair for {raw!r}')
    for p in sorted(tree):
        source = str(p.relative_to(ROOT))
        if '/dev/' in source or p.name == 'debug_overlay.gd': continue
        lines = p.read_text(encoding='utf8').splitlines()
        for i,line in enumerate(lines,1):
            # GDScript comments do not contribute player-facing strings.
            code = line.split('#',1)[0].strip()
            loc = f'{source}:{i}'
            if not code: continue
            for pattern in (
                rf'\b(?:tr|Hints\.text)\(\s*({LITERAL})', rf'(?:\.text|^text|\.tooltip_text)\s*=\s*\(?({LITERAL})',
                rf'\b(?:_button|_say|show_toast|show_banner|show_announcement)\(\s*({LITERAL})',
                rf'"(?:display_name|announce_text|description|chapter|title|body|key|action|note|caption|lore|hint)"\s*:\s*({LITERAL})',
                rf'\.display_name\s*=\s*({LITERAL})',
            ):
                for raw in re.findall(pattern, code):
                    require(loc, ast.literal_eval(raw))
            # Stable gameplay IDs must never be translated, but their published boss
            # titles, breeds and phase labels reach the roster, folios and live HUD.
            if source in ('scripts/bosses/boss_roster.gd', 'scripts/core/balance.gd'):
                for raw in re.findall(rf'"(?:name|breed)"\s*:\s*({LITERAL})', code):
                    require(loc, ast.literal_eval(raw))
            if p.name in ('blessing_registry.gd','upgrade_registry.gd') and (code.startswith(('_add(', '_stat(', '_weapon(', '"'))):
                for match in re.finditer(LITERAL,code):
                    raw = ast.literal_eval(match.group(0))
                    if (match.start() == 0 or code[match.start()-1] != '&') and (raw[:1].isupper() or ' ' in raw or raw[:1] in '+-'):
                        require(loc,raw)
            if p.name == 'catalog.gd' and re.match(r'^"[a-z0-9_]+": "',code):
                require(loc, ast.literal_eval(re.findall(LITERAL,code)[1]))
            if p.name == 'world_layout.gd' and code.startswith('_zone('):
                require(loc, ast.literal_eval(re.search(LITERAL,code).group()))
            if p.name in ('ritual_harmony_controller.gd','spectral_leash.gd'):
                for raw in re.findall(rf'\breturn\s+({LITERAL})',code):
                    value = ast.literal_eval(raw)
                    if value == 'Need %d charge%s': continue # canonical controller result; separate HUD template
                    require(loc,value)
    return not errors

if __name__ == '__main__':
    known = catalog()
    check(list((ROOT/'scripts').rglob('*.gd'))+list((ROOT/'scenes').rglob('*.tscn')),known)
    print(f'{len(known)} EN/RU messages; {len(errors)} localization errors')
    for error in errors: print(error,file=sys.stderr)
    sys.exit(bool(errors))
