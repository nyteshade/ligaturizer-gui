#!/usr/bin/env python3
"""
Rebundle: take a variable font and ligaturized instances, produce a ligaturized variable font.

Usage: python3 rebundle_variable.py <original_variable.ttf> <ligaturized_instance.ttf> <output.ttf>

Strategy:
  1. Ligaturize the default instance (already done by caller).
  2. Copy new ligature glyphs and GSUB rules into the original variable font.
  3. Rebuild the gvar table to accommodate new glyphs.
  4. Update the name table.
"""

import sys
import os
from os import path
import copy
import logging
logging.disable(logging.CRITICAL)


def rebundle(orig_path, liga_instance_path, output_path):
    from fontTools.ttLib import TTFont

    orig = TTFont(orig_path)
    liga = TTFont(liga_instance_path)

    try:
        # --- Identify new glyphs from ligaturized font ---
        new_glyphs = set()
        for gname in liga.getGlyphOrder():
            if gname.startswith("lig.") or gname.startswith("CR."):
                new_glyphs.add(gname)

        if not new_glyphs:
            print("WARN: No ligature glyphs found", file=sys.stderr)
            orig.save(output_path)
            return

        # --- Build merged glyph order ---
        orig_order = orig.getGlyphOrder()
        merged = list(orig_order)
        added = []
        for gname in liga.getGlyphOrder():
            if gname not in merged:
                merged.append(gname)
                added.append(gname)

        # --- Snapshot gvar BEFORE modifying outlines (decompilation validates glyphCount) ---
        has_gvar = 'gvar' in orig
        is_cff2 = 'CFF2' in orig
        old_variations = None
        if has_gvar:
            old_variations = copy.deepcopy(orig['gvar'].variations)

        # --- Copy glyph outlines (glyf or CFF2) ---
        for gname in added:
            if is_cff2:
                try:
                    orig['CFF2'].charstrings[gname] = copy.deepcopy(liga['CFF2'].charstrings[gname])
                except KeyError:
                    pass
            else:
                try:
                    orig['glyf'][gname] = copy.deepcopy(liga['glyf'][gname])
                except KeyError:
                    pass
            try:
                orig['hmtx'][gname] = liga['hmtx'][gname]
            except KeyError:
                pass

        # --- Rebuild gvar for new glyph count ---
        if has_gvar and old_variations is not None:
            gvar = orig['gvar']
            new_variations = {}
            for gname in merged:
                if gname in old_variations:
                    new_variations[gname] = old_variations[gname]
                else:
                    new_variations[gname] = []
            gvar.variations = new_variations
            gvar.glyphCount = len(merged)

        # --- Set glyph order BEFORE copying GSUB (GSUB references glyphs by name) ---
        orig.setGlyphOrder(merged)

        # --- Transfer GSUB: save liga to temp, reload, copy to orig ---
        if 'GSUB' in liga:
            import tempfile as tfile
            tmp = tfile.NamedTemporaryFile(suffix='.ttf', delete=False)
            tmppath = tmp.name
            tmp.close()
            liga.save(tmppath)
            reloaded = TTFont(tmppath)
            orig['GSUB'] = copy.deepcopy(reloaded['GSUB'])
            reloaded.close()
            os.unlink(tmppath)

        if 'GPOS' in liga:
            orig['GPOS'] = copy.deepcopy(liga['GPOS'])

        # --- Update name table ---
        if 'name' in orig:
            import re
            name_table = orig['name']
            old_family = name_table.getBestFamilyName() or "Font"
            new_family = "Liga " + old_family
            if old_family.startswith("Liga "):
                new_family = old_family

            # Build PostScript-safe family name (no dots, spaces, non-ASCII)
            old_ps_family = re.sub(r'[^A-Za-z0-9]', '', old_family)
            new_ps_family = "Liga" + old_ps_family

            for record in name_table.names:
                try:
                    text = record.toUnicode()
                except Exception:
                    continue

                if record.nameID in (1, 4, 16, 21):
                    if old_family in text:
                        record.string = text.replace(old_family, new_family, 1)

                elif record.nameID == 3:
                    if not text.startswith("Liga:"):
                        record.string = "Liga: " + text

                elif record.nameID == 6:
                    # PostScript name: strip leading dot, replace family, ensure Liga prefix
                    ps = text.lstrip('.')
                    if old_ps_family in ps:
                        ps = ps.replace(old_ps_family, new_ps_family, 1)
                    if not ps.startswith("Liga"):
                        ps = "Liga" + ps
                    # Clean: remove any chars that aren't alphanumeric or hyphen
                    ps = re.sub(r'[^A-Za-z0-9\-]', '', ps)
                    record.string = ps

                elif record.nameID == 25:
                    # Variation PostScript name prefix
                    ps = text.lstrip('.')
                    if not ps.startswith("Liga"):
                        ps = "Liga" + ps
                    ps = re.sub(r'[^A-Za-z0-9\-]', '', ps)
                    record.string = ps

                elif record.nameID >= 256:
                    try:
                        t = record.toUnicode()
                        # Instance PostScript names (even IDs >= 260)
                        if record.nameID >= 260 and old_ps_family in t:
                            t2 = t.lstrip('.')
                            if not t2.startswith("Liga"):
                                t2 = old_ps_family.join( ["Liga", t2.split(old_ps_family, 1)[-1]] ) if old_ps_family in t2 else "Liga" + t2
                            else:
                                t2 = t2.replace(old_ps_family, new_ps_family, 1) if old_ps_family in t2 else t2
                            t2 = re.sub(r'[^A-Za-z0-9\-]', '', t2)
                            record.string = t2
                    except Exception:
                        pass

        # --- Save ---
        orig.save(output_path)
        print("OUTPUT:" + output_path)

    finally:
        orig.close()
        liga.close()


def main():
    if len(sys.argv) != 4:
        print("Usage: python3 rebundle_variable.py <original.ttf> <liga_instance.ttf> <output.ttf>",
              file=sys.stderr)
        sys.exit(1)

    try:
        rebundle(sys.argv[1], sys.argv[2], sys.argv[3])
    except Exception as e:
        import traceback
        traceback.print_exc(file=sys.stderr)
        sys.exit(1)


if __name__ == '__main__':
    main()
