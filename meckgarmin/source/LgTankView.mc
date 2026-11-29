using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.System;
using Toybox.Math;

var gLgArt = null;   // LgArt, made on first use

// LoRaGotchi tank (Meck-P4 with LoRaGotchi). The pet lives on the P4; the
// watch asks for the tank page every 1.5 s (NodeLink.lgPageFetch) and draws
// it itself at 7 frames a second, in the P4's own art:
//   background   the P4 tank scenery (reef pulled in, greener seagrass and
//                stronger coral for the watch)
//   animals      the pet and any visitor, in the colours the P4 sends; they
//                swim with the P4's wander pattern (LoRaFish.cpp
//                loRaFishWanderPosition), with mouth bubbles while hovering;
//                asleep, the pet stays where the P4 puts it
//   egg/memorial from the page, on the sand
//   bubbles      a watch-only random stream
//   text         the P4's short texts (visitor name, away, reactions, the
//                hatching countdown, the z's) and its status line as footer
// Buttons: Start opens the fish screen, hold Up is the long press on the
// tank (cleans up, or opens the new pet / egg prompt). Back leaves.
class LgTankView extends WatchUi.View {

    const SCALE = 1.875;        // panel pixels per LoRaGotchi page pixel
    const BAND_SHIFT = 32;      // swim band moved down, as Meck-Fish's tall tank
    const PAGE_W = 128;
    const FRAME_MS = 143;       // 7 frames a second
    const POLL_MS = 1500;

    // watch-only background bubble stream
    const STREAM_MAX = 5;
    const STREAM_X0 = 45;
    const STREAM_X1 = 195;
    const STREAM_Y0 = 186;
    const STREAM_TOP = 52;
    const GAP_MIN = 300;
    const GAP_MAX = 1800;
    const SPEED_MIN = 14;
    const SPEED_MAX = 34;
    const BUB_C = 8;            // bubble centre inside a bubble picture

    var _bg = null;
    var _bubS = null;
    var _bubM = null;
    var _bubL = null;
    var _t0 = 0;
    var _waitHold = false;
    var _holdSeq = 0;

    var _sAlive = [];
    var _sX = [];
    var _sBorn = [];
    var _sSpeed = [];
    var _sWobble = [];
    var _sPhase = [];
    var _sBig = [];
    var _sNext = 0;

    // 32-bit arithmetic for the wander hash, done in 64-bit Longs
    var _m32;
    var _k1;
    var _k2;
    var _k3;
    var _k4;

    // wander results (page pixels)
    var _wx = 64;
    var _wy = 39;
    var _wright = true;
    var _hovering = false;
    var _hoverMs = 0;

    function initialize() {
        View.initialize();
        if (gLgArt == null) {
            gLgArt = new LgArt();
        }
        _m32 = w16(0xFFFF, 0xFFFF);
        _k1 = w16(0x9E37, 0x79B1);
        _k2 = w16(0x9E37, 0x79B9);
        _k3 = w16(0x85EB, 0xCA6B);
        _k4 = w16(0xC2B2, 0xAE35);
        for (var i = 0; i < STREAM_MAX; i++) {
            _sAlive.add(false);
            _sX.add(0);
            _sBorn.add(0);
            _sSpeed.add(0);
            _sWobble.add(0);
            _sPhase.add(0.0);
            _sBig.add(false);
        }
    }

    function onLayout(dc) {
        _bg = WatchUi.loadResource(Rez.Drawables.LgTankBg);
        _bubS = WatchUi.loadResource(Rez.Drawables.LgBubbleS);
        _bubM = WatchUi.loadResource(Rez.Drawables.LgBubbleM);
        _bubL = WatchUi.loadResource(Rez.Drawables.LgBubbleL);
    }

    function onShow() {
        _t0 = System.getTimer();
        Math.srand(_t0);
        _sNext = 0;
        for (var i = 0; i < STREAM_MAX; i++) {
            _sAlive[i] = false;
        }
        gSched.every(FRAME_MS, "lgframe", method(:frame));
        gSched.every(POLL_MS, "lgpoll", method(:poll));
        poll();
    }

    function onHide() {
        gSched.cancel("lgframe");
        gSched.cancel("lgpoll");
    }

    function poll() {
        gLink.lgPageFetch(0);
    }

    function frame() {
        // the reply to a long press: 3 = the P4 wants the fish screen
        if (_waitHold && gModel.lgInputSeq != _holdSeq) {
            _waitHold = false;
            if (gModel.lgInputResult == 3) {
                openMenu();
                return;
            }
        }
        WatchUi.requestUpdate();
    }

    function openMenu() {
        gLink.lgInput(1, 0);
        var mv = new LgMenuView();
        WatchUi.pushView(mv, new LgMenuDelegate(mv), WatchUi.SLIDE_LEFT);
    }

    function hold() {
        _holdSeq = gModel.lgInputSeq;
        _waitHold = true;
        gLink.lgInput(2, 0);
    }

    // ---- the wander hash (Meck-P4 LoRaFish.cpp loRaFishWanderHash) ----------

    function w16(hi, lo) {
        var v = hi.toLong();
        return (v << 16) | lo;
    }

    function mul32(a, b) {
        var lo = (a * (b & 0xFFFF)) & _m32;
        var hi = ((a * (b >> 16)) & 0xFFFF) << 16;
        return (lo + hi) & _m32;
    }

    function hash(n, salt) {
        var h = mul32(n.toLong() & _m32, _k1) ^ mul32(salt.toLong() & _m32, _k2);
        h = h ^ (h >> 15);
        h = mul32(h, _k3);
        h = h ^ (h >> 13);
        h = mul32(h, _k4);
        h = h ^ (h >> 16);
        return h;
    }

    function wanderPoint(n, stage) {
        var h = hash(n, 0x51ED + stage);
        var margin = 20;
        var span = PAGE_W - margin * 2;
        var x = margin + (h % (span + 1)).toNumber();
        var y = 30 + ((h >> 16) % 19).toNumber();
        return [x, y];
    }

    // loRaFishWanderPosition: segments of 5 / 6 / 7.5 / 9.5 s by stage
    function wander(t, stage, phaseOffset) {
        var segMs = (stage == 0) ? 5000 : ((stage == 1) ? 6000 : ((stage >= 3) ? 9500 : 7500));
        var tt = t + phaseOffset;
        var n = tt / segMs;
        var into = tt % segMs;
        var p0 = wanderPoint(n - 1, stage);
        var p1 = wanderPoint(n, stage);
        var h = hash(n, 0xD1CE + stage);
        var dart = (h % 6).toNumber() == 0;
        var moveMs = dart ? 500 : segMs * (50 + ((h >> 8) % 26).toNumber()) / 100;
        var e = 1.0;
        if (into < moveMs) {
            var p = into.toFloat() / moveMs;
            if (dart) {
                e = 1.0 - (1.0 - p) * (1.0 - p) * (1.0 - p);
            } else {
                e = p * p * (3.0 - 2.0 * p);
            }
        }
        _wx = p0[0] + ((p1[0] - p0[0]) * e).toNumber();
        _wy = p0[1] + ((p1[1] - p0[1]) * e).toNumber() + (1.0 * Math.sin(tt / 650.0)).toNumber();
        _wright = p1[0] >= p0[0];
        _hovering = into >= moveMs;
        _hoverMs = _hovering ? (into - moveMs) : 0;
    }

    function px(x) {
        return (x * SCALE).toNumber();
    }

    function py(y) {
        return ((y + BAND_SHIFT) * SCALE).toNumber();
    }

    function bubble(dc, bmp, cx, cy) {
        dc.drawBitmap(cx - BUB_C, cy - BUB_C, bmp);
    }

    function rnd(lo, hi) {
        var r = Math.rand();
        if (r < 0) {
            r = -r;
        }
        return lo + r % (hi - lo + 1);
    }

    function streamBubbles(dc, t) {
        if (t >= _sNext) {
            for (var i = 0; i < STREAM_MAX; i++) {
                if (!_sAlive[i]) {
                    _sAlive[i] = true;
                    _sX[i] = rnd(STREAM_X0, STREAM_X1);
                    _sBorn[i] = t;
                    _sSpeed[i] = rnd(SPEED_MIN, SPEED_MAX);
                    _sWobble[i] = rnd(250, 600);
                    _sPhase[i] = rnd(0, 628) / 100.0;
                    _sBig[i] = rnd(0, 2) == 0;
                    break;
                }
            }
            _sNext = t + rnd(GAP_MIN, GAP_MAX);
        }
        for (var i = 0; i < STREAM_MAX; i++) {
            if (!_sAlive[i]) {
                continue;
            }
            var age = t - _sBorn[i];
            var y = STREAM_Y0 - age * _sSpeed[i] / 1000;
            if (y < STREAM_TOP) {
                _sAlive[i] = false;
                continue;
            }
            var x = _sX[i] + (2.0 * Math.sin(age.toFloat() / _sWobble[i] + _sPhase[i])).toNumber();
            bubble(dc, _sBig[i] ? _bubM : _bubS, x, y);
        }
    }

    // drawLoRaFishWanderBubbles: two bubbles from the mouth while hovering
    function mouthBubbles(dc, stage) {
        if (!_hovering) {
            return;
        }
        var mouths = [9, 12, 15, 18];
        var mouth = mouths[(stage > 3) ? 3 : stage];
        var mx = _wx + (_wright ? mouth : -mouth);
        for (var i = 0; i < 2; i++) {
            var age = _hoverMs - 250 - i * 450;
            if (age < 0 || age > 1800) {
                continue;
            }
            var size = (i == 1) ? 2 : 3;
            var bxPage = mx + ((i == 1) ? 2 : 0) + (1.5 * Math.sin(age / 260.0)).toNumber();
            var byPage = _wy - 3 - age / 110;
            var half = (size * SCALE).toNumber() / 2;
            bubble(dc, (size == 3) ? _bubL : _bubM, px(bxPage) + half, py(byPage) + half);
        }
    }

    // Meck-Fish's waste pile (drawLoRaFishPoop), 2 pixels per page pixel
    function pile(dc, x, y) {
        var rows = [[4, 0, 2], [3, 1, 4], [2, 2, 5], [1, 3, 7], [1, 4, 7], [0, 5, 9], [0, 6, 9], [1, 7, 7]];
        dc.setColor(0xEFEFEF, Graphics.COLOR_TRANSPARENT);
        for (var i = 0; i < rows.size(); i++) {
            var r = rows[i];
            dc.fillRectangle(x + r[0] * 2, y + r[1] * 2, r[2] * 2, 2);
        }
    }

    function animal(dc, it, cx, cy, right, t) {
        gLgArt.drawAnimal(dc, it.get(:species), it.get(:stage), right,
                          it.get(:body), it.get(:fins), it.get(:eyes), cx, cy, t);
    }

    function drawPage(dc, p, t) {
        var items = p.get(:items);
        var flags = p.get(:flags);
        var creatures = [] as Toybox.Lang.Array;
        var egg = null;
        var mem = null;
        for (var i = 0; i < items.size(); i++) {
            var k = items[i].get(:kind);
            if (k == 2) {
                creatures.add(items[i]);
            } else if (k == 3) {
                egg = items[i];
            } else if (k == 4) {
                mem = items[i];
            }
        }

        if ((flags & 1) != 0) {
            // egg adoption or new pet setup waits on the fish screen
            if (egg != null) {
                gLgArt.drawEgg(dc, egg.get(:tint), egg.get(:progress), egg.get(:hatch), egg.get(:mystery));
            }
            var title = "";
            for (var i = 0; i < items.size(); i++) {
                if (items[i].get(:kind) == 1) {
                    title = items[i].get(:text);
                    break;
                }
            }
            dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(30, 84, 180, 58, 8);
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(Draw.CX, 92, Graphics.FONT_TINY, title, Graphics.TEXT_JUSTIFY_CENTER);
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(Draw.CX, 118, Draw.FONT, "Start: open", Graphics.TEXT_JUSTIFY_CENTER);
            return;
        }

        if (mem != null) {
            gLgArt.drawMemorial(dc, mem.get(:variant), mem.get(:ornament), mem.get(:x) < PAGE_W / 2,
                                (egg != null) ? egg.get(:tint) : null);
        } else if (egg != null) {
            gLgArt.drawEgg(dc, egg.get(:tint), egg.get(:progress), egg.get(:hatch), egg.get(:mystery));
        }

        // waste on the sand (Meck-Fish's pile positions, page x 20 / 58 / 96)
        var poop = p.get(:poop);
        var px0 = [37, 109, 180];
        for (var i = 0; i < poop && i < 3; i++) {
            pile(dc, px0[i] - 9, 178);
        }

        // the pet and any visitor
        var away = (flags & 16) != 0;
        var asleep = (flags & 2) != 0;
        var home = null;
        var guest = null;
        if (away) {
            if (creatures.size() > 0) { guest = creatures[0]; }
        } else {
            if (creatures.size() > 0) { home = creatures[0]; }
            if (creatures.size() > 1) { guest = creatures[1]; }
        }
        if (home != null) {
            if (asleep) {
                animal(dc, home, px(home.get(:x)), py(home.get(:y)), true, t);
            } else {
                var st = home.get(:stage);
                wander(t, st, 0);
                animal(dc, home, px(_wx), py(_wy), _wright, t);
                mouthBubbles(dc, st);
            }
        }
        if (guest != null) {
            var gs = guest.get(:stage);
            var period = (gs == 0) ? 5200 : ((gs == 1) ? 6500 : ((gs >= 3) ? 11000 : 8000));
            wander(t, gs, period / 2);
            animal(dc, guest, px(_wx), py(_wy), _wright, t);
        }

        // the P4's short texts in the water (the header row and status line aside)
        for (var i = 0; i < items.size(); i++) {
            var it = items[i];
            if (it.get(:kind) != 1) { continue; }
            var y = it.get(:y);
            if (y < 12 || y >= 50) { continue; }
            var s = it.get(:text);
            var centre = it.get(:x) + s.length() * 3;   // 6-pixel font on the P4 page
            dc.setColor((it.get(:role) == 0) ? Graphics.COLOR_WHITE : Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            Draw.text(dc, px(centre), py(y), s, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    function statusLine(p) {
        if (p == null) {
            return gModel.lgAvailable ? "Loading..." : "No LoRaGotchi";
        }
        var items = p.get(:items);
        for (var i = 0; i < items.size(); i++) {
            var it = items[i];
            if (it.get(:kind) == 1 && it.get(:y) >= 50) {
                return it.get(:text);
            }
        }
        return "";
    }

    // name | node volts | watch battery, as the home screen
    function header(dc) {
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, 0, 240, 42);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(36, 42, 204, 42);
        var batt = System.getSystemStats().battery;
        var battStr = batt.format("%d") + "%";
        var volts = "";
        if (gModel.nodeMv > 0) {
            var mv = gModel.nodeMv;
            volts = "" + (mv / 1000) + "." + ((mv % 1000) / 10).format("%02d") + "v";
        }
        var name = (gModel.nodeName.length() > 0) ? gModel.nodeName : "Meck";
        var bw = dc.getTextWidthInPixels(battStr, Draw.FONT);
        var vw = (volts.length() > 0) ? dc.getTextWidthInPixels(volts, Draw.FONT) + 6 : 0;
        name = Draw.fitTo(dc, name, 150 - bw - vw);
        var nw = Draw.width(dc, name);
        var x = Draw.CX - (nw + 8 + vw + bw) / 2;
        var y = 22;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        Draw.text(dc, x, y, name, Graphics.TEXT_JUSTIFY_LEFT);
        x += nw + 8;
        if (vw > 0) {
            dc.setColor(Graphics.COLOR_DK_BLUE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(x, y, Draw.FONT, volts, Graphics.TEXT_JUSTIFY_LEFT);
            x += vw;
        }
        dc.setColor((batt < 20) ? Graphics.COLOR_RED : Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
        dc.drawText(x, y, Draw.FONT, battStr, Graphics.TEXT_JUSTIFY_LEFT);
    }

    function onUpdate(dc) {
        var t = System.getTimer() - _t0;
        dc.drawBitmap(0, 0, _bg);
        var p = gModel.lgPage;
        if (p != null && p.get(:what) != 0) {
            p = null;   // a fish screen page: wait for the next tank page
        }
        streamBubbles(dc, t);
        if (p != null) {
            drawPage(dc, p, t);
        }
        header(dc);
        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillRectangle(0, 201, 240, 39);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(Draw.CX, 205, Draw.FONT, Draw.fitTo(dc, statusLine(p), 150), Graphics.TEXT_JUSTIFY_CENTER);
        if (p != null && p.get(:alert) != null) {
            ChannelView.drawToastStatic(dc, p.get(:alert));
        }
    }
}

class LgTankDelegate extends WatchUi.BehaviorDelegate {
    var _v;

    function initialize(v) {
        BehaviorDelegate.initialize();
        _v = v;
    }

    // Start: the fish screen
    function onKey(evt) {
        if (evt.getKey() == WatchUi.KEY_ENTER) {
            _v.openMenu();
            return true;
        }
        return false;
    }

    // hold Up: the long press on the tank
    function onMenu() {
        _v.hold();
        return true;
    }

    function onTap(evt) {
        return true;
    }
}
