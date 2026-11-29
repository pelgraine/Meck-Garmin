using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.Lang;

// LoRaGotchi pictures on the watch. The animals, egg and memorial are the
// Meck-P4's own drawings (LoRaFishAquariumArt), stored as strips in 62
// placeholder colours (resources/drawables/loragotchi). Each placeholder
// stands for a group of pixels with a fixed colour plus amounts of the body,
// fin and eye colours (or of the egg tint / headstone ornament). A strip is
// copied into a palette picture once, given the real colours by swapping its
// palette, then copied into an ordinary full-colour picture; only that one is
// drawn on the screen (drawing the palette pictures directly flashed boxes
// round the pet on the fenix 7S).
//   animal strips: 9 frames across (one tail beat), row 0 facing right,
//                  row 1 facing left; see-through around the animal
//   egg strip: 7 growth frames, 5 hatching frames, the Mystery egg, each
//              with the sand behind it (no see-through)
//   memorial strips: the three headstone styles, left or right of centre
class LgArt {

    const FRAMES = 9;
    const PERIOD_MS = 1287;        // one tail beat: 9 frames at 7 a second
    const EGG_PROGRESS = [0, 10, 25, 40, 55, 70, 85];

    var _placeholders;              // the 62 placeholder colours, in group order
    var _cache = {};                // key -> {:ref, :w, :h}
    var _order = [];                // cache keys, oldest first

    function initialize() {
        _placeholders = [];
        var lv = [0x00, 0x55, 0xAA, 0xFF];
        for (var r = 0; r < 4; r++) {
            for (var g = 0; g < 4; g++) {
                for (var b = 0; b < 4; b++) {
                    var c = (lv[r] << 16) | (lv[g] << 8) | lv[b];
                    if (c != 0x000000 && c != 0xFFFFFF) {
                        _placeholders.add(c);
                    }
                }
            }
        }
    }

    function animalIds() {
        return [
            Rez.Drawables.Lg00_0, Rez.Drawables.Lg00_1, Rez.Drawables.Lg00_2, Rez.Drawables.Lg00_3,
            Rez.Drawables.Lg01_0, Rez.Drawables.Lg01_1, Rez.Drawables.Lg01_2, Rez.Drawables.Lg01_3,
            Rez.Drawables.Lg02_0, Rez.Drawables.Lg02_1, Rez.Drawables.Lg02_2, Rez.Drawables.Lg02_3,
            Rez.Drawables.Lg03_0, Rez.Drawables.Lg03_1, Rez.Drawables.Lg03_2, Rez.Drawables.Lg03_3,
            Rez.Drawables.Lg04_0, Rez.Drawables.Lg04_1, Rez.Drawables.Lg04_2, Rez.Drawables.Lg04_3,
            Rez.Drawables.Lg05_0, Rez.Drawables.Lg05_1, Rez.Drawables.Lg05_2, Rez.Drawables.Lg05_3,
            Rez.Drawables.Lg06_0, Rez.Drawables.Lg06_1, Rez.Drawables.Lg06_2, Rez.Drawables.Lg06_3,
            Rez.Drawables.Lg07_0, Rez.Drawables.Lg07_1, Rez.Drawables.Lg07_2, Rez.Drawables.Lg07_3,
            Rez.Drawables.Lg08_0, Rez.Drawables.Lg08_1, Rez.Drawables.Lg08_2, Rez.Drawables.Lg08_3,
            Rez.Drawables.Lg09_0, Rez.Drawables.Lg09_1, Rez.Drawables.Lg09_2, Rez.Drawables.Lg09_3,
            Rez.Drawables.Lg10_0, Rez.Drawables.Lg10_1, Rez.Drawables.Lg10_2, Rez.Drawables.Lg10_3,
            Rez.Drawables.Lg11_0, Rez.Drawables.Lg11_1, Rez.Drawables.Lg11_2, Rez.Drawables.Lg11_3,
            Rez.Drawables.Lg12_0, Rez.Drawables.Lg12_1, Rez.Drawables.Lg12_2, Rez.Drawables.Lg12_3,
            Rez.Drawables.Lg13_0, Rez.Drawables.Lg13_1, Rez.Drawables.Lg13_2, Rez.Drawables.Lg13_3,
            Rez.Drawables.Lg14_0, Rez.Drawables.Lg14_1, Rez.Drawables.Lg14_2, Rez.Drawables.Lg14_3
        ];
    }

    function animalTables() {
        return [
            Rez.Strings.LgT00_0, Rez.Strings.LgT00_1, Rez.Strings.LgT00_2, Rez.Strings.LgT00_3,
            Rez.Strings.LgT01_0, Rez.Strings.LgT01_1, Rez.Strings.LgT01_2, Rez.Strings.LgT01_3,
            Rez.Strings.LgT02_0, Rez.Strings.LgT02_1, Rez.Strings.LgT02_2, Rez.Strings.LgT02_3,
            Rez.Strings.LgT03_0, Rez.Strings.LgT03_1, Rez.Strings.LgT03_2, Rez.Strings.LgT03_3,
            Rez.Strings.LgT04_0, Rez.Strings.LgT04_1, Rez.Strings.LgT04_2, Rez.Strings.LgT04_3,
            Rez.Strings.LgT05_0, Rez.Strings.LgT05_1, Rez.Strings.LgT05_2, Rez.Strings.LgT05_3,
            Rez.Strings.LgT06_0, Rez.Strings.LgT06_1, Rez.Strings.LgT06_2, Rez.Strings.LgT06_3,
            Rez.Strings.LgT07_0, Rez.Strings.LgT07_1, Rez.Strings.LgT07_2, Rez.Strings.LgT07_3,
            Rez.Strings.LgT08_0, Rez.Strings.LgT08_1, Rez.Strings.LgT08_2, Rez.Strings.LgT08_3,
            Rez.Strings.LgT09_0, Rez.Strings.LgT09_1, Rez.Strings.LgT09_2, Rez.Strings.LgT09_3,
            Rez.Strings.LgT10_0, Rez.Strings.LgT10_1, Rez.Strings.LgT10_2, Rez.Strings.LgT10_3,
            Rez.Strings.LgT11_0, Rez.Strings.LgT11_1, Rez.Strings.LgT11_2, Rez.Strings.LgT11_3,
            Rez.Strings.LgT12_0, Rez.Strings.LgT12_1, Rez.Strings.LgT12_2, Rez.Strings.LgT12_3,
            Rez.Strings.LgT13_0, Rez.Strings.LgT13_1, Rez.Strings.LgT13_2, Rez.Strings.LgT13_3,
            Rez.Strings.LgT14_0, Rez.Strings.LgT14_1, Rez.Strings.LgT14_2, Rez.Strings.LgT14_3
        ];
    }

    // RGB565 (as the P4 sends) to the watch's 0xRRGGBB
    function from565(v) {
        var r = ((v >> 11) & 31) * 255 / 31;
        var g = ((v >> 5) & 63) * 255 / 63;
        var b = (v & 31) * 255 / 31;
        return (r << 16) | (g << 8) | b;
    }

    // Read a colour table string: groups of n bytes as hex pairs.
    function readTable(id, n) {
        var s = WatchUi.loadResource(id);
        var out = [];
        var groups = s.length() / (2 * n);
        for (var i = 0; i < groups; i++) {
            var g = [];
            for (var j = 0; j < n; j++) {
                var o = (i * n + j) * 2;
                g.add(s.substring(o, o + 2).toNumberWithBase(16));
            }
            out.add(g);
        }
        return out;
    }

    // The palette for a table and up to three colours (0xRRGGBB).
    // first: the colour of entry 0 (see-through for animals).
    function palette(table, cols, first) {
        var pal = [];
        if (first != null) {
            pal.add(first);
        }
        var nc = cols.size();
        for (var k = 0; k < table.size(); k++) {
            var g = table[k];
            var c = 0;
            for (var ch = 0; ch < 3; ch++) {
                var sh = 16 - 8 * ch;
                var v = g[ch] * 255;
                for (var j = 0; j < nc; j++) {
                    v += g[3 + j] * ((cols[j] >> sh) & 0xFF);
                }
                v = v / 255;
                if (v > 255) { v = 255; }
                if (v < 0) { v = 0; }
                c = c | (v << sh);
            }
            pal.add(c);
        }
        return pal;
    }

    // A strip, recoloured and copied into a full-colour picture; cached by key (at most 4).
    function strip(key, bitmapId, tableId, nAmounts, cols, seeThrough) {
        if (_cache.hasKey(key)) {
            var old = _cache.get(key);
            if (old.get(:ref).get() != null) {
                return old;
            }
            _cache.remove(key);
        }
        var raw = WatchUi.loadResource(bitmapId);
        var first = seeThrough ? Graphics.COLOR_TRANSPARENT : null;
        var pal = [];
        if (seeThrough) {
            pal.add(Graphics.COLOR_TRANSPARENT);
        }
        pal.addAll(_placeholders);
        var ref = Graphics.createBufferedBitmap({:width => raw.getWidth(), :height => raw.getHeight(), :palette => pal});
        var bb = ref.get();
        if (bb == null) {
            return null;
        }
        var bdc = bb.getDc();
        if (seeThrough) {
            bdc.setColor(Graphics.COLOR_TRANSPARENT, Graphics.COLOR_TRANSPARENT);
            bdc.clear();
        }
        bdc.drawBitmap(0, 0, raw);
        bb.setPalette(palette(readTable(tableId, 3 + nAmounts), cols, first));
        // copy the recoloured strip once into an ordinary full-colour picture
        // (no palette); only that is drawn on the screen
        var fullRef = Graphics.createBufferedBitmap({:width => raw.getWidth(), :height => raw.getHeight()});
        var full = fullRef.get();
        if (full == null) {
            return null;
        }
        var fdc = full.getDc();
        if (seeThrough) {
            fdc.setColor(Graphics.COLOR_TRANSPARENT, Graphics.COLOR_TRANSPARENT);
            fdc.clear();
        }
        fdc.drawBitmap(0, 0, bb);
        bb = null;
        ref = null;
        var e = {:ref => fullRef, :w => raw.getWidth(), :h => raw.getHeight()};
        _cache.put(key, e);
        _order.add(key);
        while (_order.size() > 4) {
            _cache.remove(_order[0]);
            _order = _order.slice(1, _order.size());
        }
        return e;
    }

    // Draw part of a strip: the cell at column col, row row, of size w x h,
    // with its top-left at (x, y).
    function cell(dc, e, col, row, w, h, x, y) {
        var bb = e.get(:ref).get();
        if (bb == null) {
            return;
        }
        dc.setClip(x, y, w, h);
        dc.drawBitmap(x - col * w, y - row * h, bb);
        dc.clearClip();
    }

    // An animal centred at panel (cx, cy). Colours are RGB565 from the P4.
    function drawAnimal(dc, species, stage, right, body, fins, eyes, cx, cy, timeMs) {
        if (species < 0 || species > 14) { species = 0; }
        if (stage < 0) { stage = 0; }
        if (stage > 3) { stage = 3; }
        var i = species * 4 + stage;
        var key = "a" + i + "_" + body + "_" + fins + "_" + eyes;
        var e = strip(key, animalIds()[i], animalTables()[i], 3,
                      [from565(body), from565(fins), from565(eyes)], true);
        if (e == null) {
            return;
        }
        var w = LgMeta.FRAME[i * 4];
        var h = LgMeta.FRAME[i * 4 + 1];
        var f = (timeMs % PERIOD_MS) * FRAMES / PERIOD_MS;
        cell(dc, e, f, right ? 0 : 1, w, h, cx - LgMeta.FRAME[i * 4 + 2], cy - LgMeta.FRAME[i * 4 + 3]);
    }

    // The egg on the sand in the middle (P4 egg: progress 0-100, hatch -1 or
    // 0-4, mystery). tint is RGB565.
    function drawEgg(dc, tint, progress, hatch, mystery) {
        var e = strip("egg" + tint, Rez.Drawables.LgEgg, Rez.Strings.LgTEgg, 1, [from565(tint)], false);
        if (e == null) {
            return;
        }
        var f = 0;
        if (hatch >= 0) {
            f = 7 + ((hatch > 4) ? 4 : hatch);
        } else if (mystery) {
            f = 12;
        } else {
            for (var k = 0; k < EGG_PROGRESS.size(); k++) {
                if (progress >= EGG_PROGRESS[k]) { f = k; }
            }
        }
        var m = LgMeta.EGG;
        cell(dc, e, f, 0, m[2], m[3], m[0], m[1]);
    }

    // The memorial page: the headstone on one side and the next egg on the
    // other. left: the headstone is left of centre.
    function drawMemorial(dc, variant, ornament, left, eggTint) {
        var m = left ? LgMeta.MEM_L : LgMeta.MEM_R;
        var e = strip("mem" + (left ? "L" : "R") + ornament,
                      left ? Rez.Drawables.LgMemL : Rez.Drawables.LgMemR,
                      left ? Rez.Strings.LgTMemL : Rez.Strings.LgTMemR, 1, [from565(ornament)], false);
        if (e != null) {
            var v = (variant < 0 || variant > 2) ? 0 : variant;
            cell(dc, e, v, 0, m[2], m[3], m[0], m[1]);
            dc.setColor(0x212121, Graphics.COLOR_TRANSPARENT);
            dc.drawText(m[0] + m[2] / 2, LgMeta.MEM_FACE_Y[v] - 9, Graphics.FONT_XTINY, "RIP", Graphics.TEXT_JUSTIFY_CENTER);
        }
        if (eggTint != null) {
            var g = left ? LgMeta.EGG_R : LgMeta.EGG_L;
            var ee = strip("egg" + (left ? "R" : "L") + eggTint,
                           left ? Rez.Drawables.LgEggR : Rez.Drawables.LgEggL,
                           left ? Rez.Strings.LgTEggR : Rez.Strings.LgTEggL, 1, [from565(eggTint)], false);
            if (ee != null) {
                cell(dc, ee, 0, 0, g[2], g[3], g[0], g[1]);
            }
        }
    }
}
