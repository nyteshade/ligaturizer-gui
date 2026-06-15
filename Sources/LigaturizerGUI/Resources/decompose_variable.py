#!/usr/bin/env python3
"""Decompose a variable font into static instances using fonttools.
Usage: python3 decompose_variable.py <input.ttf> <output_dir>
Prints: OUTPUT:/path/to/output.ttf for each named instance."""

import sys
import os
from os import path
import logging
logging.disable(logging.CRITICAL)

def decompose_variable(input_path, output_dir):
    from fontTools.ttLib import TTFont
    from fontTools.varLib.instancer import instantiateVariableFont

    os.makedirs(output_dir, exist_ok=True)
    font = TTFont(input_path)

    if 'fvar' not in font:
        font.close()
        out_path = path.join(output_dir, path.basename(input_path))
        font2 = TTFont(input_path)
        font2.save(out_path)
        font2.close()
        print("OUTPUT:" + out_path)
        return [out_path]

    fvar = font['fvar']
    instances = fvar.instances
    axes = {a.axisTag: a for a in fvar.axes}

    if not instances:
        font.close()
        out_path = path.join(output_dir, path.basename(input_path))
        font2 = TTFont(input_path)
        font2.save(out_path)
        font2.close()
        print("OUTPUT:" + out_path)
        return [out_path]

    # Get family name
    family = "Font"
    if 'name' in font:
        family = font['name'].getBestFamilyName() or "Font"
    safe_family = family.replace(' ', '').lstrip('.')

    output_files = []
    ext = '.otf' if input_path.lower().endswith('.otf') else '.ttf'

    for inst in instances:
        nameID = inst.subfamilyNameID
        instance_name = "Regular"
        if 'name' in font:
            # Try Windows US English, then Mac English
            name_rec = font['name'].getName(nameID, 3, 1, 0x0409)
            if not name_rec:
                name_rec = font['name'].getName(nameID, 1, 0, 0)
            if name_rec:
                instance_name = name_rec.toUnicode()

        safe_name = instance_name.replace(' ', '')
        out_name = "%s-%s%s" % (safe_family, safe_name, ext)
        out_path = path.join(output_dir, out_name)

        try:
            # instantiateVariableFont requires axis limits dict
            axis_limits = {tag: coord for tag, coord in inst.coordinates.items()}
            inst_font = TTFont(input_path)
            instantiateVariableFont(inst_font, axis_limits, inplace=True)
            inst_font.save(out_path)
            inst_font.close()
            output_files.append(out_path)
            print("OUTPUT:" + out_path)
        except Exception as e:
            print("WARN: Failed to generate instance %s: %s" % (instance_name, str(e)), file=sys.stderr)

    font.close()
    return output_files

def main():
    if len(sys.argv) < 3:
        print("Usage: python3 decompose_variable.py <input> <output_dir>", file=sys.stderr)
        sys.exit(1)

    input_path = sys.argv[1]
    output_dir = sys.argv[2]

    try:
        files = decompose_variable(input_path, output_dir)
        if not files:
            print("WARN: No output generated", file=sys.stderr)
            sys.exit(1)
    except Exception as e:
        import traceback
        traceback.print_exc(file=sys.stderr)
        sys.exit(1)

if __name__ == '__main__':
    main()
