#!/usr/bin/env python3
"""Convert SystemUI's animated quick settings tile icons (animated-vector
drawables) into lib/src/phone/shade/qs_tile_avds.dart, for AvdIcon.

Usage: python3 -I tool/avd2dart.py <decoded SystemUI res dir> <output.dart>

Each icon becomes JSON: the vector (viewport, groups, paths, clip paths) and
its animators flattened to absolute start times. Shapes and timings are
SystemUI's (Copyright The Android Open Source Project, Apache License 2.0).
"""
import glob
import json
import os
import re
import sys
import xml.etree.ElementTree as ET

A = '{http://schemas.android.com/apk/res/android}'
RES = sys.argv[1]
OUT = sys.argv[2]

strings = {}
for f in glob.glob(os.path.join(RES, 'values', '*.xml')):
    try:
        root = ET.parse(f).getroot()
    except ET.ParseError:
        continue
    for e in root:
        if e.tag in ('string', 'integer', 'dimen', 'item') and e.get('name'):
            strings[e.get('name')] = (e.text or '').strip()

# Interpolators the animators name (res/anim/*.xml path interpolators);
# None means Android's default, accelerate-decelerate.
interp_cache = {}


def interpolator(ref):
    if ref is None:
        return None
    if ref in interp_cache:
        return interp_cache[ref]
    kind, name = ref[1:].split('/', 1)
    path = os.path.join(RES, kind, name + '.xml')
    if not os.path.exists(path):
        path = os.path.join(RES, 'drawable', name + '.xml')
    e = ET.parse(path).getroot()
    if e.get(A + 'controlX1') is not None:
        v = [float(e.get(A + k)) for k in ('controlX1', 'controlY1', 'controlX2', 'controlY2')]
    else:
        # "M 0.0,0.0 c0.4,0 0.2,1 1.0,1.0": one relative cubic from 0,0 to 1,1
        nums = [float(x) for x in re.findall(r'-?\d*\.?\d+(?:e-?\d+)?', e.get(A + 'pathData'))]
        v = nums[2:6]
    interp_cache[ref] = v
    return v


def value(v):
    if v is None:
        return None
    if v.startswith('@'):
        v = strings[v.split('/', 1)[1]]
    return v


def color(c):
    """A colour's alpha (0-1); the icon is tinted, so only alpha matters."""
    if c is None:
        return None
    c = value(c) if c.startswith('@string') else c
    if c.startswith('#'):
        h = c[1:]
        if len(h) in (4, 8):
            a = int(h[0] * 2 if len(h) == 4 else h[:2], 16)
            return round(a / 255, 4)
        return 1.0
    return 1.0  # @android:color/white, ?attr/...: opaque, tinted


def num(e, k, d):
    v = e.get(A + k)
    return d if v is None else float(value(v))


def node(e):
    tag = e.tag
    if tag == 'group':
        return {
            't': 'g', 'n': e.get(A + 'name'),
            'px': num(e, 'pivotX', 0), 'py': num(e, 'pivotY', 0),
            'r': num(e, 'rotation', 0),
            'sx': num(e, 'scaleX', 1), 'sy': num(e, 'scaleY', 1),
            'tx': num(e, 'translateX', 0), 'ty': num(e, 'translateY', 0),
            'c': [node(x) for x in e if x.tag in ('group', 'path', 'clip-path')],
        }
    if tag == 'clip-path':
        return {'t': 'c', 'n': e.get(A + 'name'), 'd': value(e.get(A + 'pathData'))}
    return {
        't': 'p', 'n': e.get(A + 'name'), 'd': value(e.get(A + 'pathData')),
        'f': color(e.get(A + 'fillColor')), 'fa': num(e, 'fillAlpha', 1),
        'eo': e.get(A + 'fillType') == 'evenOdd',
        's': color(e.get(A + 'strokeColor')), 'sa': num(e, 'strokeAlpha', 1),
        'sw': num(e, 'strokeWidth', 0),
        'cap': e.get(A + 'strokeLineCap', 'butt'),
        'join': e.get(A + 'strokeLineJoin', 'miter'),
        'ts': num(e, 'trimPathStart', 0), 'te': num(e, 'trimPathEnd', 1),
        'to': num(e, 'trimPathOffset', 0),
    }


def animators(e, start, target, out):
    """Flatten e into out; returns e's total length in ms (-1: endless)."""
    if e.tag == 'set':
        seq = e.get(A + 'ordering') == 'sequentially'
        t = start
        longest = 0
        for c in e:
            if c.tag not in ('set', 'objectAnimator'):
                continue
            length = animators(c, t if seq else start, target, out)
            if length < 0:
                longest = -1
                if seq:
                    break
                continue
            if seq:
                t += length
            elif longest >= 0:
                longest = max(longest, length)
        return (t - start) if seq else longest
    d = num(e, 'duration', 300)
    s = num(e, 'startOffset', 0)
    rc = e.get(A + 'repeatCount')
    repeat = -1 if rc == 'infinite' else int(float(rc or 0))
    a = {
        'n': target, 'p': e.get(A + 'propertyName'),
        's': start + s, 'd': d,
        'i': interpolator(e.get(A + 'interpolator')),
        'rc': repeat, 'rv': e.get(A + 'repeatMode') == 'reverse',
    }
    if a['p'] == 'translateXY':
        a['m'] = value(e.get(A + 'pathData'))
    else:
        path = e.get(A + 'valueType') == 'pathType' or a['p'] == 'pathData'
        f, t = value(e.get(A + 'valueFrom')), value(e.get(A + 'valueTo'))
        a['f'] = f if path or f is None else float(f)
        a['v'] = t if path else float(t)
    out.append(a)
    return -1 if repeat < 0 else s + d * (repeat + 1)


icons = {}
for f in sorted(glob.glob(os.path.join(RES, 'drawable', 'qs_*_icon*.xml'))):
    root = ET.parse(f).getroot()
    if root.tag != 'animated-vector':
        continue
    vec = ET.parse(os.path.join(RES, 'drawable', root.get(A + 'drawable').split('/', 1)[1] + '.xml')).getroot()
    anims = []
    for t in root:
        if t.tag != 'target':
            continue
        kind, ref = t.get(A + 'animation')[1:].split('/', 1)
        path = os.path.join(RES, kind, ref + '.xml')
        if not os.path.exists(path):
            path = os.path.join(RES, 'drawable', ref + '.xml')
        animators(ET.parse(path).getroot(), 0, t.get(A + 'name'), anims)
    icons[os.path.basename(f)[:-4]] = {
        'vw': num(vec, 'viewportWidth', 24), 'vh': num(vec, 'viewportHeight', 24),
        'c': [node(x) for x in vec if x.tag in ('group', 'path', 'clip-path')],
        'a': anims,
    }

with open(OUT, 'w') as o:
    o.write('// GENERATED by tool/avd2dart.py from SystemUI\'s animated quick settings\n')
    o.write('// icons (res/drawable/qs_*_icon_*.xml; Copyright The Android Open Source\n')
    o.write('// Project, Apache License 2.0). Do not edit by hand: regenerate.\n\n')
    o.write('/// Each icon as JSON for AvdIcon: the vector and its animators.\n')
    o.write('const Map<String, String> qsTileAvds = {\n')
    for k, v in icons.items():
        o.write("  '%s': r'''%s''',\n" % (k, json.dumps(v, separators=(',', ':'))))
    o.write('};\n')
print(len(icons), 'icons')
