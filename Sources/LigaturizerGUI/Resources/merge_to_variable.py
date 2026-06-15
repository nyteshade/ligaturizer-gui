#!/usr/bin/env python3
"""
Merge multiple ligaturized static fonts into a single variable font.

Usage: python3 merge_to_variable.py <output.ttf> <instance1.ttf> <instance2.ttf> ...
"""

import sys, os, copy, tempfile, shutil
from fontTools.ttLib import TTFont
from fontTools.designspaceLib import DesignSpaceDocument, SourceDescriptor, AxisDescriptor
from fontTools.varLib import build

def main():
    if len(sys.argv) < 4:
        print("Usage: merge_to_variable.py <output> <i1> <i2> ...", file=sys.stderr)
        sys.exit(1)

    output_path = sys.argv[1]
    input_paths = sys.argv[2:]

    fonts = []
    for p in input_paths:
        if not os.path.exists(p):
            print("ERROR: not found: " + p, file=sys.stderr)
            sys.exit(1)
        f = TTFont(p)
        w = f['OS/2'].usWeightClass
        fonts.append((p, f, w))

    if len(fonts) < 2:
        print("ERROR: need 2+ fonts, got %d" % len(fonts), file=sys.stderr)
        sys.exit(1)

    fonts.sort(key=lambda x: x[2])

    # Save OTL tables from the lightest master for later reinjection
    saved_gsub = copy.deepcopy(fonts[0][1]['GSUB']) if 'GSUB' in fonts[0][1] else None
    saved_gpos = copy.deepcopy(fonts[0][1]['GPOS']) if 'GPOS' in fonts[0][1] else None
    saved_gdef = copy.deepcopy(fonts[0][1]['GDEF']) if 'GDEF' in fonts[0][1] else None

    # Strip OTL tables from all masters (these often differ between weights)
    tmpdir = tempfile.mkdtemp(prefix='ligamerge_')
    clean_sources = []
    for path, f, w in fonts:
        for tag in ('GSUB', 'GPOS', 'GDEF'):
            if tag in f:
                del f[tag]
        ext = '.otf' if 'CFF ' in f else '.ttf'
        tmp = os.path.join(tmpdir, os.path.basename(path))
        f.save(tmp)
        f.close()
        clean_sources.append((tmp, w))

    # Pick default weight
    default_w = 400
    if not any(w == 400 for _, w in clean_sources):
        default_w = clean_sources[len(clean_sources)//2][1]

    # Build designspace from cleaned files
    ds = DesignSpaceDocument()
    ax = AxisDescriptor()
    ax.tag = "wght"
    ax.minimum = clean_sources[0][1]
    ax.maximum = clean_sources[-1][1]
    ax.default = float(default_w)
    ds.addAxis(ax)

    for path, w in clean_sources:
        src = SourceDescriptor()
        src.path = path
        src.location = {"wght": float(w)}
        ds.addSource(src)

    try:
        result = build(ds)
        var_font = result[0] if isinstance(result, tuple) else result
    except Exception as e:
        print("ERROR: build failed: %s" % e, file=sys.stderr)
        import traceback
        traceback.print_exc(file=sys.stderr)
        shutil.rmtree(tmpdir, ignore_errors=True)
        sys.exit(1)

    # Reinject saved OTL tables
    if saved_gsub is not None:
        var_font['GSUB'] = saved_gsub
    if saved_gpos is not None:
        var_font['GPOS'] = saved_gpos
    if saved_gdef is not None:
        var_font['GDEF'] = saved_gdef

    var_font.save(output_path)
    var_font.close()
    shutil.rmtree(tmpdir, ignore_errors=True)
    print("OUTPUT:" + output_path)

if __name__ == '__main__':
    main()
