using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.System;

// LoRaGotchi fish screen (Meck-P4). The menus run on the P4: the watch asks
// for the page the P4 would show (NodeLink.lgPageFetch(1)), draws its lines in
// the watch's list style, and sends the buttons back as the P4's keys.
// Lines are grouped by height on the P4 page: the top line is the title, a
// line starting ">" is the highlighted row, text further right on the same
// line is the row's value, and a line the P4 centres stays centred.
// Buttons: Up / Down move, hold Up / hold Down change page (Stats, DX Visit,
// Options), Start selects, Back goes back.
class LgMenuView extends WatchUi.View {

    const MAIN_PAGES = [1, 4, 5];   // Stats, DX visit, Options (P4 page numbers)

    var _n = 0;
    var _waitKey = false;
    var _keySeq = 0;
    var _backAt = -1;

    function initialize() {
        View.initialize();
    }

    function onShow() {
        gSched.every(250, "lgmenu", method(:poll));
        gLink.lgPageFetch(1);
    }

    function onHide() {
        gSched.cancel("lgmenu");
    }

    // every 250 ms: act on a key's reply; ask for the page once a second
    function poll() {
        _n++;
        if (_waitKey && gModel.lgInputSeq != _keySeq) {
            _waitKey = false;
            _backAt = -1;
            var r = gModel.lgInputResult;
            if (r == 1 || r == 2) {
                // the P4 left the fish screen: back to the tank
                WatchUi.popView(WatchUi.SLIDE_RIGHT);
                return;
            }
            gLink.lgPageFetch(1);
        } else if (_backAt >= 0 && System.getTimer() - _backAt > 3000) {
            // no answer to Back: leave anyway
            WatchUi.popView(WatchUi.SLIDE_RIGHT);
            return;
        } else if (_n % 4 == 0) {
            gLink.lgPageFetch(1);
        }
        WatchUi.requestUpdate();
    }

    // a P4 key: 0 left, 1 right, 2 up, 3 down, 4 enter, 5 back
    function key(k) {
        _keySeq = gModel.lgInputSeq;
        _waitKey = true;
        if (k == 5) {
            _backAt = System.getTimer();
        }
        gLink.lgInput(0, k);
    }

    // P4 titles in the watch's style ("Choose Pet": the P4 is Water only)
    function titleFor(s) {
        if (s.equals("CHOOSE WATER PET")) {
            return "Choose Pet";
        }
        var words = [];
        var w = "";
        var chars = s.toCharArray();
        for (var i = 0; i <= chars.size(); i++) {
            if (i == chars.size() || chars[i] == ' ') {
                if (w.length() > 0) { words.add(w); }
                w = "";
            } else {
                w = w + chars[i].toString();
            }
        }
        var out = "";
        for (var i = 0; i < words.size(); i++) {
            var word = words[i];
            if (!word.equals("DX") && word.length() > 1) {
                word = word.substring(0, 1) + word.substring(1, word.length()).toLower();
            }
            out = (out.length() == 0) ? word : (out + " " + word);
        }
        return out;
    }

    // the page's lines: [{:left, :right, :sel, :grey, :centre}] and the title
    function lines(p) {
        var items = p.get(:items);
        var title = "";
        var titleX = 999;
        var rows = {};      // y -> array of text items
        var ys = [];
        for (var i = 0; i < items.size(); i++) {
            var it = items[i];
            if (it.get(:kind) != 1) { continue; }
            var y = it.get(:y);
            if (y < 12) {
                if (it.get(:x) < titleX) {
                    titleX = it.get(:x);
                    title = it.get(:text);
                }
                continue;
            }
            if (y >= 54) { continue; }   // the P4's own button hints
            if (!rows.hasKey(y)) {
                rows.put(y, []);
                ys.add(y);
            }
            (rows.get(y) as Toybox.Lang.Array).add(it);
        }
        // heights in order
        for (var i = 0; i < ys.size(); i++) {
            for (var j = i + 1; j < ys.size(); j++) {
                if (ys[j] < ys[i]) { var tmp = ys[i]; ys[i] = ys[j]; ys[j] = tmp; }
            }
        }
        var out = [];
        for (var i = 0; i < ys.size(); i++) {
            var row = rows.get(ys[i]) as Toybox.Lang.Array;
            for (var a = 0; a < row.size(); a++) {
                for (var b = a + 1; b < row.size(); b++) {
                    if (row[b].get(:x) < row[a].get(:x)) { var tmp2 = row[a]; row[a] = row[b]; row[b] = tmp2; }
                }
            }
            var first = row[0];
            var left = first.get(:text);
            var sel = false;
            if (left.length() > 0 && left.substring(0, 1).equals(">")) {
                sel = true;
                left = left.substring(1, left.length());
            }
            while (left.length() > 0 && left.substring(0, 1).equals(" ")) {
                left = left.substring(1, left.length());
            }
            var right = "";
            for (var r = 1; r < row.size(); r++) {
                right = (right.length() == 0) ? row[r].get(:text) : (right + " " + row[r].get(:text));
            }
            var centreX = first.get(:x) + first.get(:text).length() * 3;
            var centre = row.size() == 1 && first.get(:x) > 8 && centreX > 56 && centreX < 72;
            if (left.length() == 0 && right.length() == 0) { continue; }
            out.add({:left => left, :right => right, :sel => sel,
                     :grey => first.get(:role) != 0, :centre => centre});
        }
        return [titleFor(title), out];
    }

    function onUpdate(dc) {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        var p = gModel.lgPage;
        if (p == null || p.get(:what) != 1) {
            Draw.header(dc, "LoRaGotchi", false);
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(Draw.CX, 110, Draw.FONT, "Loading...", Graphics.TEXT_JUSTIFY_CENTER);
            return;
        }
        var lt = lines(p);
        var y0 = Draw.header(dc, (lt[0].length() > 0) ? lt[0] : "LoRaGotchi", false);
        var rowH = Draw.rowHeight(dc);
        var rows = lt[1];
        var maxRows = (186 - y0) / rowH;
        for (var i = 0; i < rows.size() && i < maxRows; i++) {
            var r = rows[i];
            var y = y0 + i * rowH;
            if (r.get(:sel)) {
                dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_GREEN);
                dc.fillRectangle(Draw.X, y, Draw.W, rowH);
                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
            } else {
                dc.setColor(r.get(:grey) ? Graphics.COLOR_LT_GRAY : Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            }
            if (r.get(:centre)) {
                Draw.text(dc, Draw.CX, y, Draw.fitTo(dc, r.get(:left), Draw.W), Graphics.TEXT_JUSTIFY_CENTER);
                continue;
            }
            var right = r.get(:right);
            var rw = (right.length() > 0) ? Draw.width(dc, right) + 6 : 0;
            Draw.text(dc, Draw.X + 2, y, Draw.ellipsize(dc, r.get(:left), Draw.W - 4 - rw), Graphics.TEXT_JUSTIFY_LEFT);
            if (rw > 0) {
                if (!r.get(:sel)) { dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_TRANSPARENT); }
                Draw.text(dc, Draw.X + Draw.W - 2, y, right, Graphics.TEXT_JUSTIFY_RIGHT);
            }
        }

        // page dots on the three main pages
        var page = p.get(:page);
        var mainIdx = -1;
        for (var i = 0; i < MAIN_PAGES.size(); i++) {
            if (MAIN_PAGES[i] == page) { mainIdx = i; }
        }
        if (mainIdx >= 0) {
            for (var i = 0; i < 3; i++) {
                var dx = Draw.CX + (i - 1) * 12;
                if (i == mainIdx) {
                    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                    dc.fillCircle(dx, 190, 3);
                } else {
                    dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
                    dc.drawCircle(dx, 190, 3);
                }
            }
        }
        Draw.footer(dc, (mainIdx >= 0) ? "Hold Up/Down: page" : "Start: select");
        if (p.get(:alert) != null) {
            ChannelView.drawToastStatic(dc, p.get(:alert));
        }
    }
}

// Up and Down are timed here: a short press moves, a hold (2/3 s) changes
// page. The built-in next / previous / menu actions do nothing on this screen
// so a press is never acted on twice.
class LgMenuDelegate extends WatchUi.BehaviorDelegate {
    const HOLD_MS = 650;
    var _v;
    var _upAt = -1;
    var _downAt = -1;

    function initialize(v) {
        BehaviorDelegate.initialize();
        _v = v;
    }

    function onKeyPressed(evt) {
        var k = evt.getKey();
        if (k == WatchUi.KEY_UP) {
            _upAt = System.getTimer();
            gSched.after(HOLD_MS, "lghold", method(:holdCheck));
            return true;
        }
        if (k == WatchUi.KEY_DOWN) {
            _downAt = System.getTimer();
            gSched.after(HOLD_MS, "lghold", method(:holdCheck));
            return true;
        }
        return false;
    }

    function onKeyReleased(evt) {
        var k = evt.getKey();
        if (k == WatchUi.KEY_UP) {
            if (_upAt >= 0) {
                _upAt = -1;
                gSched.cancel("lghold");
                _v.key(2);
            }
            return true;
        }
        if (k == WatchUi.KEY_DOWN) {
            if (_downAt >= 0) {
                _downAt = -1;
                gSched.cancel("lghold");
                _v.key(3);
            }
            return true;
        }
        return false;
    }

    // still held after HOLD_MS: change page
    function holdCheck() {
        if (_upAt >= 0) {
            _upAt = -1;
            _v.key(0);
        } else if (_downAt >= 0) {
            _downAt = -1;
            _v.key(1);
        }
    }

    function onNextPage() { return true; }
    function onPreviousPage() { return true; }
    function onMenu() { return true; }

    function onKey(evt) {
        if (evt.getKey() == WatchUi.KEY_ENTER) {
            _v.key(4);
            return true;
        }
        return false;
    }

    function onBack() {
        _v.key(5);
        return true;
    }

    function onTap(evt) {
        return true;
    }
}
