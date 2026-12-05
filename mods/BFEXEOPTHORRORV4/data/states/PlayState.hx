var middle = false;       // diatur otomatis dari checkbox "mfnf" di menu options
var optionId = "mfnf";    // id checkbox di XML options
var debugOption = false;   // tampilkan teks hasil pembacaan checkbox (matikan kalau sudah beres)
var dbg = "";

function tryGet(label, f) {
    var v = null;
    try { v = f(); } catch (e:Dynamic) { v = "ERR"; }
    dbg += label + " = " + Std.string(v) + "\n";
    if (v == true) middle = true;
}
var big = 1.25;           // ukuran note (zoom kamera)
var liftUp = 40;          // naikkan strum dari tepi bawah (px)
var showZones = true;     // false = zona tidak digambar (sentuhan tetap jalan)
var showTouchDot = false;  // titik putih di posisi jari, untuk kalibrasi (matikan kalau sudah pas)

// true = note selalu digambar paling depan (di atas background / PNG / kamera lain dari mod)
var forceFront = true;

// ============================================================
// AREA SENTUH (satuan piksel game, lebar game = 1280)
// Zona digambar PERSIS sesuai area sentuh, jadi yang kamu lihat = yang kesentuh.
//   NEGATIF = geser ke KIRI / naik, POSITIF = geser ke KANAN / turun
// ============================================================
var touchHeightFrac = 0.6; // tinggi area sentuh dari bawah layar (0.6 = 60% layar)
var touchTopMove   = 0;    // geser batas atas (negatif = naik / lebih tinggi)
var touchWidthAdd  = 0;    // lebar tambahan di tepi kiri & kanan paling luar
var touchOffsetX   = 0;    // geser posisi baca sentuhan kiri/kanan (NEGATIF = titik ke kiri)
var touchOffsetY   = 0;    // geser posisi baca sentuhan naik/turun (NEGATIF = titik naik)

// Cara membaca posisi jari. Kalau titik putih tidak pas, coba ganti 1 / 2 / 3:
//   1 = screenX/screenY (bawaan)
//   2 = getScreenPosition(camHUD)
//   3 = getWorldPosition(camHUD)  <- ruang koordinat yang sama dengan zona
var touchMode   = 3;
// Kalau meleset makin jauh ke pinggir/atas (bukan geser tetap), ubah skala:
// misal 0.95 atau 1.05. Rumus: posisi = baca * skala + offset
var touchScaleX = 1;
var touchScaleY = 1;

var touchMoveLeft  = 0;    // geser batas zona 1 (NOTE_LEFT)
var touchMoveDown  = 0;    // zona 2 (NOTE_DOWN)
var touchMoveUp    = 0;    // zona 3 (NOTE_UP)
var touchMoveRight = 0;    // zona 4 (NOTE_RIGHT)

var touchMove = [];
var camStrum;
var pl;
var useTouch = false;
var touchHeld = [false, false, false, false];
var touchPrev = [false, false, false, false];
var zx = [];
var edgeL = [];
var edgeR = [];
var zones = [];
var dots = [];
var touchTop = 0;
var zoneColors = [0xC24B99, 0x00FFFF, 0x12FA05, 0xF9393F];

var hideTimer = 0;

function hideEngineHitbox() {
    try {
        for (h in mobileManager.hitboxes) {
            h.visible = false;
            h.alpha = 0;
        }
    } catch (e:Dynamic) {}
}

// Pindahkan kamera note ke urutan paling atas. Kamera yang ditambah belakangan
// digambar di depan, jadi kalau mod menambah kamera baru di atas camStrum,
// camStrum dipindah lagi ke paling atas.
function keepFront() {
    if (camStrum == null) return;
    try {
        var list = FlxG.cameras.list;
        if (list[list.length - 1] == camStrum) return;
        FlxG.cameras.remove(camStrum, false);
        FlxG.cameras.add(camStrum, false);
    } catch (e:Dynamic) {}
}


function postCreate() {
    // baca checkbox: aktif = note ke tengah + sentuhan, nonaktif = normal
    // dicoba dari beberapa tempat karena versi engine bisa menyimpan opsi berbeda
    middle = false;
    dbg = "";
    tryGet("A customOptions.field", function() { return Reflect.field(Options.customOptions, optionId); });
    tryGet("B customOptions.get", function() { return Options.customOptions.get(optionId); });
    tryGet("C Options.prop", function() { return Reflect.getProperty(Options, optionId); });
    tryGet("D save.customOptions", function() { return Reflect.field(FlxG.save.data.customOptions, optionId); });
    tryGet("E save.data", function() { return Reflect.field(FlxG.save.data, optionId); });

    if (debugOption) {
        var dt = new FlxText(10, 10, 0, "mfnf: " + middle + "\n" + dbg, 14);
        dt.scrollFactor.set(0, 0);
        dt.cameras = [camHUD];
        add(dt);
    }

    if (!middle) return;

    touchMove = [touchMoveLeft, touchMoveDown, touchMoveUp, touchMoveRight];

    strumLines.members[0].visible = false;
    pl = strumLines.members[1];

    // 4 strum ke tengah
    var first = pl.members[0];
    var last = pl.members[pl.members.length - 1];
    var shift = (FlxG.width / 2) - ((first.x + last.x + last.width) / 2);
    for (s in pl.members) s.x += shift;

    // kamera sendiri: besar + di bawah, tanpa kerja per note
    camStrum = new HudCamera();
    camStrum.bgColor = 0;
    FlxG.cameras.add(camStrum, false);
    pl.cameras = [camStrum];
    camStrum.downscroll = true;
    camStrum.zoom = big;
    camStrum.y -= liftUp;

    // note paling depan
    if (forceFront) keepFront();

    // posisi layar tiap kolom (zoom dari tengah layar)
    var cx = FlxG.width / 2;
    for (i in 0...4)
        zx.push(cx + (pl.members[i].x - cx) * big);

    try { useTouch = FlxG.onMobile; } catch (e:Dynamic) {}
    if (!useTouch) return;

    // pusat tiap kolom + jarak antar kolom (lebih akurat daripada lebar sprite)
    var c = [];
    for (i in 0...4) c.push(zx[i] + (first.width * big) / 2 + touchMove[i]);
    var sp = (c[3] - c[0]) / 3;

    // batas zona = titik tengah antar kolom -> 4 zona sama lebar, tanpa celah
    for (i in 0...4) {
        edgeL.push(i == 0 ? c[0] - sp / 2 - touchWidthAdd : (c[i - 1] + c[i]) / 2);
        edgeR.push(i == 3 ? c[3] + sp / 2 + touchWidthAdd : (c[i] + c[i + 1]) / 2);
    }

    touchTop = FlxG.height * (1 - touchHeightFrac) + touchTopMove;

    // matikan tampilan hitbox bawaan
    hideEngineHitbox();

    // input strum player dari zona sentuh
    for (strum in pl.members) {
        var lane = strum.ID;
        strum.getPressed = function(line) { return touchHeld[lane]; };
        strum.getJustPressed = function(line) { return touchHeld[lane] && !touchPrev[lane]; };
        strum.getJustReleased = function(line) { return !touchHeld[lane] && touchPrev[lane]; };
    }

    // gambar zona = persis area sentuh (sudah termasuk touchOffsetX)
    if (showZones) {
        for (i in 0...4) {
            var w = Math.ceil(edgeR[i] - edgeL[i]) - 4;
            var h = Math.ceil(FlxG.height - touchTop);
            var z = new FlxSprite(0, 0);
            z.makeGraphic(1, 1, FlxColor.WHITE);
            z.setGraphicSize(w, h);
            z.updateHitbox();
            z.x = edgeL[i] + 2;
            z.y = touchTop;
            z.color = zoneColors[i];
            z.alpha = 0.10;
            z.scrollFactor.set(0, 0);
            z.cameras = [camHUD];
            add(z);
            zones.push(z);
        }
    }

    // titik kalibrasi posisi jari
    if (showTouchDot) {
        for (i in 0...5) {
            var d = new FlxSprite(0, 0);
            d.makeGraphic(24, 24, FlxColor.WHITE);
            d.scrollFactor.set(0, 0);
            d.cameras = [camHUD];
            d.visible = false;
            add(d);
            dots.push(d);
        }
    }
}

function update(elapsed) {
    if (!middle) return;

    // jaga kamera note tetap paling atas (berlaku di PC maupun HP)
    if (forceFront) keepFront();

    if (!useTouch) return;

    hideTimer += elapsed;
    if (hideTimer > 0.5) {
        hideTimer = 0;
        hideEngineHitbox();
    }

    for (i in 0...4) {
        touchPrev[i] = touchHeld[i];
        touchHeld[i] = false;
    }

    for (d in dots) d.visible = false;
    var n = 0;

    for (t in FlxG.touches.list) {
        if (t == null || !t.pressed) continue;

        var rx = t.screenX;
        var ry = t.screenY;
        try {
            if (touchMode == 2) {
                var p = t.getScreenPosition(camHUD);
                rx = p.x; ry = p.y;
                p.put();
            } else if (touchMode == 3) {
                var p = t.getWorldPosition(camHUD);
                rx = p.x; ry = p.y;
                p.put();
            }
        } catch (e:Dynamic) {}

        var x = rx * touchScaleX + touchOffsetX;
        var y = ry * touchScaleY + touchOffsetY;

        if (showTouchDot && n < dots.length) {
            dots[n].x = x - 12;
            dots[n].y = y - 12;
            dots[n].visible = true;
            n++;
        }

        if (y < touchTop) continue;

        for (i in 0...4) {
            if (x >= edgeL[i] && x < edgeR[i]) {
                touchHeld[i] = true;
                break;
            }
        }
    }

    if (showZones)
        for (i in 0...4)
            if (touchHeld[i] != touchPrev[i])
                zones[i].alpha = touchHeld[i] ? 0.38 : 0.10;
}
