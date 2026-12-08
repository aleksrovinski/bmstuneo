"""Makes assets/maps/{msk,klg}.svg from the campus maps of the LKS site.

On lks.bmstu.ru the building maps (schedule → building name) are React components:
compiled JSX of an SVG, in assets/bmstu_msk-*.js and assets/bmstu_klg-*.js. This
script reads such a module as text (it never runs it), rebuilds the SVG and makes it
fit for flutter_svg:

* the <style> sheet (only `.cls-N` classes) is applied as presentation attributes,
  since flutter_svg ignores CSS;
* text gets the app's font (Onest); a line split into kerning tspans is glued back
  into one tspan, as their positions were measured for the site's font;
* the site's resting state is baked in: building shapes at half opacity.

The `map-*` classes and `data-build` codes stay: the app finds buildings by them
to highlight one (lib/widgets/campus_map_view.dart).

Usage (file names change with each LKS release, see the page's network requests):
  curl -sO https://lks.bmstu.ru/assets/bmstu_msk-<hash>.js
  curl -sO https://lks.bmstu.ru/assets/bmstu_klg-<hash>.js
  python3 -I tool/campus_maps.py bmstu_msk-<hash>.js assets/maps/msk.svg
  python3 -I tool/campus_maps.py bmstu_klg-<hash>.js assets/maps/klg.svg
"""
import re
import sys
from xml.sax.saxutils import escape


# --- Compiled JSX → tree ----------------------------------------------------------
# Grammar: (0,n.jsx)(`tag`,{k:v,...}) or (0,n.jsxs)(...); values are `templates`
# without ${}, "strings", numbers, nested calls and [arrays] of those; `...e` spreads
# the component's own props and is skipped.

class Parser:
    def __init__(self, src):
        self.src = src
        self.pos = src.index('(0,n.jsxs)(`svg`')

    def ws(self):
        while self.src[self.pos] in ' \n\t\r':
            self.pos += 1

    def expect(self, s):
        self.ws()
        if not self.src.startswith(s, self.pos):
            raise SyntaxError(f'expected {s!r} at {self.pos}: {self.src[self.pos:self.pos + 60]!r}')
        self.pos += len(s)

    def value(self):
        self.ws()
        src, c = self.src, self.src[self.pos]
        if c == '`':
            end = src.index('`', self.pos + 1)
            s = src[self.pos + 1:end]
            if '${' in s:
                raise SyntaxError(f'template interpolation at {self.pos}')
            self.pos = end + 1
            return s
        if c == '"':
            m = re.compile(r'"((?:[^"\\]|\\.)*)"').match(src, self.pos)
            self.pos = m.end()
            s = m.group(1)
            return s.encode('utf8').decode('unicode_escape') if '\\' in s else s
        if c == '[':
            self.pos += 1
            items = []
            self.ws()
            while src[self.pos] != ']':
                items.append(self.value())
                self.ws()
                if src[self.pos] == ',':
                    self.pos += 1
                    self.ws()
            self.pos += 1
            return items
        if src.startswith('(0,n.jsx', self.pos):
            return self.call()
        m = re.compile(r'-?(?:\d+\.?\d*|\.\d+)(?:e-?\d+)?').match(src, self.pos)
        if m:
            self.pos = m.end()
            return m.group(0)
        raise SyntaxError(f'value at {self.pos}: {src[self.pos:self.pos + 60]!r}')

    def props(self):
        self.expect('{')
        props = {}
        self.ws()
        while self.src[self.pos] != '}':
            if self.src.startswith('...e', self.pos):
                self.pos += 4
            else:
                m = re.compile(r'"([^"]+)"|([A-Za-z_$][\w$]*)').match(self.src, self.pos)
                self.pos = m.end()
                key = m.group(1) or m.group(2)
                self.expect(':')
                props[key] = self.value()
            self.ws()
            if self.src[self.pos] == ',':
                self.pos += 1
                self.ws()
        self.pos += 1
        return props

    def call(self):
        m = re.compile(r'\(0,n\.jsxs?\)\(').match(self.src, self.pos)
        self.pos = m.end()
        tag = self.value()
        self.expect(',')
        props = self.props()
        self.expect(')')
        children = props.pop('children', None)
        if children is None:
            children = []
        elif not isinstance(children, list):
            children = [children]
        attrs = {attr_name(k): str(v) for k, v in props.items()}
        return {'tag': tag, 'attrs': attrs, 'children': children}


KEEP_CASE = {'viewBox', 'preserveAspectRatio', 'gradientUnits', 'gradientTransform', 'patternUnits',
             'clipPathUnits', 'maskUnits', 'textLength', 'lengthAdjust', 'stdDeviation'}


def attr_name(k):
    if k == 'className':
        return 'class'
    if k.startswith('data-') or '-' in k or k in KEEP_CASE:
        return k
    return re.sub(r'[A-Z]', lambda c: '-' + c.group(0).lower(), k)


# --- Making it fit for flutter_svg ---------------------------------------------------

def elements(node):
    """Every element under [node], [node] included."""
    yield node
    for c in node['children']:
        if isinstance(c, dict):
            yield from elements(c)


def classes(node):
    return node['attrs'].get('class', '').split()


def parse_style(sheet):
    """`.cls-1, .cls-2 { fill: #fff; }` → [({'cls-1', 'cls-2'}, [('fill', '#fff')])]."""
    rules = []
    for selectors, body in re.findall(r'([^{}]+)\{([^}]*)\}', sheet):
        names = set()
        for sel in selectors.split(','):
            sel = sel.strip()
            if not re.fullmatch(r'\.[\w-]+', sel):
                raise ValueError(f'unsupported selector {sel!r}')
            names.add(sel[1:])
        decls = [tuple(p.strip() for p in d.split(':', 1)) for d in body.split(';') if ':' in d]
        rules.append((names, decls))
    return rules


def style_value(prop, value, bold):
    if prop == 'font-family':
        return 'Onest'
    if prop == 'font-size':
        return value.removesuffix('px')
    return value


def apply_styles(root):
    sheets = [e for e in elements(root) if e['tag'] == 'style']
    rules = []
    for s in sheets:
        rules += parse_style(''.join(c for c in s['children'] if isinstance(c, str)))
    for e in elements(root):
        own = set(classes(e))
        if not own:
            continue
        for names, decls in rules:  # same specificity: later rules win
            if own & names:
                for prop, value in decls:
                    if prop == 'letter-spacing':
                        continue  # flutter_svg has none; tuned for the site's font anyway
                    if prop == 'font-family' and 'Bold' in value:
                        e['attrs']['font-weight'] = '700'
                    e['attrs'][prop] = style_value(prop, value, False)
        kept = [c for c in classes(e) if not c.startswith('cls-')]
        if kept:
            e['attrs']['class'] = ' '.join(kept)
        else:
            e['attrs'].pop('class', None)
    # Drop the sheets themselves (and a <defs> left empty)
    for e in elements(root):
        e['children'] = [c for c in e['children'] if not (isinstance(c, dict) and c['tag'] == 'style')]
        e['children'] = [c for c in e['children']
                         if not (isinstance(c, dict) and c['tag'] == 'defs' and not c['children'])]


def glue_tspans(root):
    """<text><tspan x=0>К</tspan><tspan x=47>онг</tspan>…</text> → one tspan per line."""
    for e in elements(root):
        if e['tag'] != 'text':
            continue
        lines = []
        for c in e['children']:
            if isinstance(c, str):
                if c.strip():
                    raise ValueError('bare text beside tspans')
                continue
            if c['tag'] != 'tspan':
                raise ValueError(f'<{c["tag"]}> in text')
            text = ''.join(t for t in c['children'] if isinstance(t, str))
            y = c['attrs'].get('y', '0')
            if lines and lines[-1]['attrs'].get('y', '0') == y:
                lines[-1]['children'][0] += text
            else:
                attrs = {k: v for k, v in c['attrs'].items() if k != 'class'}
                lines.append({'tag': 'tspan', 'attrs': attrs, 'children': [text]})
        e['children'] = lines


def resting_state(root):
    """The site dims building shapes to .5 until one is hovered or picked."""
    for e in elements(root):
        if 'map-element' in classes(e):
            for d in elements(e):
                if 'map-element-opacity' in classes(d):
                    d['attrs']['opacity'] = '.5'


def check_codes(root):
    """The app reads a building's label position from plain x/y/cx/cy: no transforms
    may sit between a map-element and its code badge."""
    codes = set()

    def walk(node, transformed):
        for c in node['children']:
            if not isinstance(c, dict):
                continue
            if 'map-element-code' in classes(c) and transformed:
                raise ValueError(f'transformed code badge in {node["attrs"]}')
            walk(c, transformed or 'transform' in c['attrs'])

    for e in elements(root):
        if 'map-element' in classes(e) and 'data-build' in e['attrs']:
            codes.add(e['attrs']['data-build'])
            if 'transform' in e['attrs']:
                raise ValueError('transformed map-element')
            walk(e, False)
    return sorted(codes)


def render(node):
    if isinstance(node, str):
        return escape(node)
    attrs = ''.join(f' {k}="{escape(v, {chr(34): "&quot;"})}"' for k, v in node['attrs'].items())
    return f'<{node["tag"]}{attrs}>{"".join(render(c) for c in node["children"])}</{node["tag"]}>'


def main():
    src = open(sys.argv[1], encoding='utf8').read()
    root = Parser(src).call()
    root['attrs'].setdefault('xmlns', 'http://www.w3.org/2000/svg')
    apply_styles(root)
    glue_tspans(root)
    resting_state(root)
    codes = check_codes(root)
    with open(sys.argv[2], 'w', encoding='utf8') as f:
        f.write(render(root) + '\n')
    print(f'{sys.argv[2]}: viewBox {root["attrs"]["viewBox"]}, buildings {" ".join(codes)}')


if __name__ == '__main__':
    main()
