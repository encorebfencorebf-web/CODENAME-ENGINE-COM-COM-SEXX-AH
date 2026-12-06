import flixel.input.keyboard.FlxKey;
import openfl.display.BlendMode;

var mattFirstX:Float;
var matt;
var bf;
var elespiritu;
var zarriornight;

var espiritoso:Bool = false;
var canShake:Bool = false;
var verySHAKE:Bool = false;
var use6KControls:Bool = false;

// Dibaca sekali di postCreate (dulu FlxG.save.data.mech dibaca berulang-ulang)
var mechOn:Bool = false;

// =====================================================================
// CACHE LANE (hitung sekali, bukan tiap note)
// =====================================================================
var laneMap:Map<Int, Int> = [];
var laneBuilt:Map<Int, Bool> = [];

var sixKeyLines = [1];
var fourKeyMap = [0, 2, 1, 3, -1, -1];
var sixKeyMap  = [0, 2, 1, 3, 2, 1];

// =====================================================================
// STRUMLINE TANPA KAMERA TAMBAHAN
//   baris 0 = lawan, baris 1 = pemain, baris 2 = Matt
// =====================================================================
var baseX = [[], [], []];
var plyBase = [535, 649, 759, 873, 647, 759];
var plyStartOff:Float = 200;
var plyFinalOff:Float = -110;
var plyFinalX = [425, 539, 869, 983, 647, 759];

function setLineVisible(line, v:Bool) {
    line.visible = v;
    try {
        line.notes.visible = v;
    } catch (e:Dynamic) {}
}

function saveBases() {
    for (l in [0, 2]) {
        var line = strumLines.members[l];
        for (i in 0...line.members.length)
            baseX[l].push(line.members[i].x);
    }
}

function lineSet(l:Int, a:Float, offX:Float) {
    var line = strumLines.members[l];
    for (i in 0...line.members.length) {
        var s = line.members[i];
        s.alpha = a;
        if (l != 1) s.x = baseX[l][i] + offX;
    }
    setLineVisible(line, a > 0.01);
}

function lineFade(l:Int, a:Float, t:Float, ?ease) {
    if (ease == null) ease = FlxEase.quadOut;
    var line = strumLines.members[l];
    if (a > 0) setLineVisible(line, true);

    for (i in 0...line.members.length) {
        // strum 4 & 5 (plusleft/plusright) hanya ikut setelah mode 6K aktif
        if (l == 1 && !use6KControls && i > 3) continue;

        var s = line.members[i];
        FlxTween.cancelTweensOf(s, ["alpha"]);

        if (i == 0) {
            FlxTween.tween(s, {alpha : a}, t, {ease: ease, onComplete: function(_) {
                if (a <= 0.01) setLineVisible(line, false);
            }});
        } else {
            FlxTween.tween(s, {alpha : a}, t, {ease: ease});
        }
    }
}

function lineSlide(l:Int, a:Float, offX:Float, t:Float, ?ease) {
    if (ease == null) ease = FlxEase.expoOut;
    var line = strumLines.members[l];
    if (a > 0) setLineVisible(line, true);

    for (i in 0...line.members.length) {
        var s = line.members[i];
        FlxTween.cancelTweensOf(s, ["alpha", "x"]);

        if (i == 0) {
            FlxTween.tween(s, {alpha : a, x : baseX[l][i] + offX}, t, {ease: ease, onComplete: function(_) {
                if (a <= 0.01) setLineVisible(line, false);
            }});
        } else {
            FlxTween.tween(s, {alpha : a, x : baseX[l][i] + offX}, t, {ease: ease});
        }
    }
}

// =====================================================================
// TOUCH 6 LANE BUATAN SENDIRI (SAMA SEPERTI SCRIPT ASLI, TIDAK DIUBAH)
// Layar dibagi 6 kolom sama lebar. Urutan kolom -> lane:
//   kiri(0), bawah(1), plusleft(4), plusright(5), atas(2), kanan(3)
// =====================================================================
var useTouch:Bool = false;                 // aktif setelah step 1841, hanya di HP
var touchColumns = [0, 1, 4, 5, 2, 3];    // kolom layar -> lane
var touchHeld = [false, false, false, false, false, false];
var touchPrev = [false, false, false, false, false, false];
var pauseZoneW:Float = 140;                // sentuhan di pojok kanan atas diabaikan (tombol pause)
var pauseZoneH:Float = 90;

var touchOffsetX:Float = 0;

// Geser area sentuh (satuan piksel game, 1280 = lebar game)
//   NEGATIF = ke KIRI, POSITIF = ke KANAN
var touchLeftMove:Float = -280;
var touchRightMove:Float = 0;

function calcTouchOffset() {
    touchOffsetX = 0;
    try {
        var off:Float = FlxG.scaleMode.offset.x;
        var sc:Float = FlxG.scaleMode.scale.x;
        if (sc > 0) touchOffsetX = off / sc;
    } catch (e:Dynamic) {}
}

var touchZones = [];
var zoneColors = [0xC24B99, 0x00FFFF, 0xFFD700, 0xFF8C00, 0x12FA05, 0xF9393F];
var zoneIdleAlpha:Float = 0.10;
var zonePressAlpha:Float = 0.38;

var zoneFrac:Float = 0.125;

var showZones:Bool = true;
var zoneHeightFrac:Float = 1.0;

function setZonesVisible(v:Bool) {
    for (z in touchZones)
        z.visible = v;
}

function removeBlackCovers() {
    var list = null;
    try {
        list = PlayState.instance.events;
    } catch (err:Dynamic) {}

    if (list == null) return;

    var removed:Int = 0;
    var i:Int = list.length - 1;
    while (i >= 0) {
        var ev = list[i];
        if (ev != null && ev.name == "Screen Coverer") {
            list.splice(i, 1);
            removed++;
        }
        i--;
    }
    trace("Screen Coverer dihapus: " + removed);
}

function zoneX(c:Int):Float {
    var zw:Float = FlxG.width * zoneFrac;
    if (c < 3) return c * zw;
    return FlxG.width - (6 - c) * zw;
}

function buildTouchZones() {
    if (!showZones) return;
    if (touchZones.length == 6) return;

    var zw:Float = FlxG.width * zoneFrac;
    var zh:Float = FlxG.height * zoneHeightFrac;

    for (c in 0...6) {
        var z = new FlxSprite(0, 0);
        z.makeGraphic(1, 1, FlxColor.WHITE);
        z.setGraphicSize(Math.ceil(zw) - 4, Math.ceil(zh));
        z.updateHitbox();
        z.x = zoneX(c) + 2;
        z.y = FlxG.height - zh;
        z.color = zoneColors[c];
        z.alpha = zoneIdleAlpha;
        z.scrollFactor.set(0, 0);
        z.cameras = [camHUD];
        add(z);
        touchZones.push(z);
    }
}

function startTouch6() {
    try {
        useTouch = FlxG.onMobile;
    } catch (e:Dynamic) {
        useTouch = false;
    }

    if (!useTouch) return;

    calcTouchOffset();

    // sembunyikan hitbox 4 bawaan: hanya visual, input-nya tidak dipakai lagi
    try {
        for (h in mobileManager.hitboxes) {
            h.visible = false;
        }
    } catch (e:Dynamic) {}

    try {
        buildTouchZones();
    } catch (e:Dynamic) {}
}

// Status sentuh per lane, dihitung SEKALI per frame di readTouches().
// Strum cukup membaca array ini (tanpa fungsi bertingkat).
var kHeld = [false, false, false, false, false, false];
var kJust = [false, false, false, false, false, false];
var kRel  = [false, false, false, false, false, false];

function readTouches() {
    for (i in 0...6) {
        touchPrev[i] = touchHeld[i];
        touchHeld[i] = false;
    }

    var w:Float = FlxG.width;
    var zw:Float = w * zoneFrac;

    for (t in FlxG.touches.list) {
        if (t == null || !t.pressed) continue;

        // koordinat sentuh -> koordinat game (buang geseran bar hitam)
        var x:Float = t.screenX - touchOffsetX;
        var y:Float = t.screenY;

        // lewati area tombol pause
        if (x > w - pauseZoneW && y < pauseZoneH) continue;

        // geser area sentuh kiri / kanan
        if (x < w / 2) x -= touchLeftMove;
        else x -= touchRightMove;

        if (x < 0) x = 0;
        if (x > w - 1) x = w - 1;

        var col:Int = -1;

        if (x < zw * 3)
            col = Math.floor(x / zw);
        else if (x >= w - zw * 3)
            col = 3 + Math.floor((x - (w - zw * 3)) / zw);

        if (col < 0) continue;
        if (col > 5) col = 5;

        touchHeld[touchColumns[col]] = true;
    }

    var hasZones:Bool = touchZones.length == 6;

    for (i in 0...6) {
        var h:Bool = touchHeld[i];
        var p:Bool = touchPrev[i];

        kHeld[i] = h;
        kJust[i] = h && !p;
        kRel[i]  = !h && p;
    }

    // nyalakan zona yang ditekan (hanya kalau statusnya berubah)
    if (hasZones) {
        for (c in 0...6) {
            var l:Int = touchColumns[c];
            if (touchHeld[l] != touchPrev[l])
                touchZones[c].alpha = touchHeld[l] ? zonePressAlpha : zoneIdleAlpha;
        }
    }
}

function update(elapsed:Float) {
    if (useTouch && use6KControls)
        readTouches();
}

function getKeyNames(k:Int) {
    var keys = null;
    if (k == 0) keys = Options.SOLO_NOTE_LEFT;
    else if (k == 1) keys = Options.SOLO_NOTE_UP;
    else if (k == 2) keys = Options.SOLO_NOTE_DOWN;
    else keys = Options.SOLO_NOTE_RIGHT;

    var first = "?";
    var second = "";

    if (keys != null && keys.length > 0) {
        var r = FlxKey.toStringMap.get(keys[0]);
        if (r != null) first = r;
    }
    if (keys != null && keys.length > 1) {
        var r2 = FlxKey.toStringMap.get(keys[1]);
        if (r2 != null && r2 != first) second = r2;
    }
    return [first, second];
}

// Kunci angka (bukan string) -> tidak ada alokasi string per note
function laneKey(lineID:Int, id:Int, time:Float):Int {
    return (Math.round(time) * 8 + id) * 4 + lineID;
}

// Bangun peta lane SEKALI per strumline.
function buildLaneMap(lineID:Int) {
    laneBuilt.set(lineID, true);

    var chartLine = PlayState.SONG.strumLines[lineID];
    if (chartLine == null || chartLine.notes == null) return;

    var notes = chartLine.notes;
    var total:Int = notes.length;

    var isSorted:Bool = true;
    var lastTime:Float = -999999999;
    for (i in 0...total) {
        var n = notes[i];
        if (n == null || n.time < lastTime) {
            isSorted = false;
            break;
        }
        lastTime = n.time;
    }

    var list = notes;
    if (!isSorted) {
        list = [];
        for (n in notes)
            if (n != null) list.push(n);

        list.sort(function(a, b) {
            return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0);
        });
        total = list.length;
    }

    var previousLane:Int = -1;

    for (i in 0...total) {
        var cur = list[i];
        var lane:Int = cur.id;

        if (lane == 4 || lane == 5) {
            var target:Int = lane == 4 ? 0 : 3;
            var fallback:Int = lane == 4 ? 1 : 2;

            var occupied:Bool = previousLane == target;

            if (!occupied) {
                var j:Int = i - 1;
                while (j >= 0 && list[j].time == cur.time) {
                    if (list[j].id == target) {
                        occupied = true;
                        break;
                    }
                    j--;
                }
            }

            if (!occupied) {
                var k:Int = i + 1;
                while (k < total && list[k].time == cur.time) {
                    if (list[k].id == target) {
                        occupied = true;
                        break;
                    }
                    k++;
                }
            }

            if (!occupied && i + 1 < total) {
                var next = list[i + 1];
                if (next.id == target && next.time != cur.time)
                    occupied = true;
            }

            lane = occupied ? fallback : target;

            var key:Int = laneKey(lineID, cur.id, cur.time);
            if (!laneMap.exists(key)) laneMap.set(key, lane);
        }

        previousLane = lane;
    }
}

function onPreGenerateStrums(event) {
    event.amount = 6;
}

function onPostGenerateStrums(event) {
    for (i in 0...strumLines.members.length) {
        if (sixKeyLines.contains(i)) continue;

        var line = strumLines.members[i];
        while (line.members.length > 4) {
            var extra = line.members[line.members.length - 1];
            line.remove(extra, true);
            extra.destroy();
        }
    }
}

function postCreate() {
    mechOn = FlxG.save.data.mech == true;

    matt = strumLines.members[2].characters[0];
    bf = strumLines.members[1].characters[0];

    healthBar.alpha = 0;
    healthBarBG.alpha = 0;
    iconP1.alpha = 0;
    iconP2.alpha = 0;
    scoreTxt.alpha = 0;
    accuracyTxt.alpha = 0;
    missesTxt.alpha = 0;

    jeepeta.cameras = [camHUD];
    jeepeta.alpha = 0;

    mattFirstX = matt.x;
    matt.x -= 2000;

    // ---- Strumline tanpa kamera tambahan ----
    saveBases();

    lineSet(0, 0, 0);
    lineSet(2, 0, -200);

    var playerLine = strumLines.members[1];
    for (i in 0...6)
        playerLine.members[i].x = plyBase[i] + plyStartOff;
    lineSet(1, 0, 0);

    // 2 strum ekstra (atas/bawah): disembunyikan lewat visible (satu kali saja).
    // Engine bisa menaikkan alpha-nya lagi saat intro, tapi visible tidak disentuh engine.
    // Baru ditampilkan lagi di step 1841.
    playerLine.members[4].visible = false;
    playerLine.members[5].visible = false;

    ibg.alpha = 0;
    imontes.alpha = 0;
    isand.alpha = 0;
    ifloor.alpha = 0;

    // ---- Input strum pemain ----
    // Dulu: closure -> lanePressed -> keyHeld (3 pemanggilan per strum per frame).
    // Sekarang: 1 closure, tanpa fungsi bertingkat. Mode sentuh membaca array kHeld/kJust/kRel.
    for (strum in playerLine.members)
    {
        var lane:Int = strum.ID;
        var k4:Int = fourKeyMap[lane];
        var k6:Int = sixKeyMap[lane];

        strum.getPressed = function(line)
        {
            if (use6KControls && useTouch) return kHeld[lane];
            var k:Int = use6KControls ? k6 : k4;
            if (k < 0) return false;
            var c = line.controls;
            if (k == 0) return c.NOTE_LEFT;
            if (k == 1) return c.NOTE_UP;
            if (k == 2) return c.NOTE_DOWN;
            return c.NOTE_RIGHT;
        };

        strum.getJustPressed = function(line)
        {
            if (use6KControls && useTouch) return kJust[lane];
            var k:Int = use6KControls ? k6 : k4;
            if (k < 0) return false;
            var c = line.controls;
            if (k == 0) return c.NOTE_LEFT_P;
            if (k == 1) return c.NOTE_UP_P;
            if (k == 2) return c.NOTE_DOWN_P;
            return c.NOTE_RIGHT_P;
        };

        strum.getJustReleased = function(line)
        {
            if (use6KControls && useTouch) return kRel[lane];
            var k:Int = use6KControls ? k6 : k4;
            if (k < 0) return false;
            var c = line.controls;
            if (k == 0) return c.NOTE_LEFT_R;
            if (k == 1) return c.NOTE_UP_R;
            if (k == 2) return c.NOTE_DOWN_R;
            return c.NOTE_RIGHT_R;
        };
    }

    zarriornight = strumLines.members[1].characters[1];

    var anims = [
        "singLEFT",
        "singDOWN",
        "singUP",
        "singRIGHT",
        "singEXTRA1",
        "singEXTRA2"
    ];
    bf.singAnims = anims;
    zarriornight.singAnims = anims;
    zarriornight.visible = false;

    elespiritu = strumLines.members[1].characters[2];
    elespiritu.alpha = 0;

    if (mechOn)
        for (id in sixKeyLines)
            buildLaneMap(id);

    removeBlackCovers();
}

function stepHit(curStep:Int) {
    switch (curStep) {
        case 0:
            removeBlackCovers();
        case 10:
            removeBlackCovers();
            round2.visible = false;
            round2.alpha = 0;
            strumLines.members[1].members[4].alpha = 0;
            strumLines.members[1].members[5].alpha = 0;
        case 117:
            healthBar.alpha = 1;
            healthBarBG.alpha = 1;
            iconP1.alpha = 1;
            iconP2.alpha = 1;
            scoreTxt.alpha = 1;
            accuracyTxt.alpha = 1;
            missesTxt.alpha = 1;
            lineFade(0, 1, .75, FlxEase.linear);
            lineFade(1, 1, .75, FlxEase.linear);

        case 438:
            FlxTween.tween(matt, {x : mattFirstX}, 1, {ease: FlxEase.expoOut});

        case 443, 890, 1585:
            lineSlide(0, 0, -200, .25);
            lineSlide(2, 1, 0, .5);
        case 737, 1057:
            lineSlide(0, 1, 0, .5);
            lineSlide(2, 0, -200, .25);

        case 705:
            FlxTween.tween(matt, {x : matt.x + 200}, .1, {ease: FlxEase.quadOut});
        case 711:
            FlxTween.tween(matt, {x : matt.x - 150}, .5, {ease: FlxEase.quadOut});
        case 717:
            FlxTween.tween(matt, {y : matt.y - 100}, .33, {ease: FlxEase.expoOut, onComplete:function(_){
                FlxTween.tween(matt, {y : matt.y + 100}, .2, {ease: FlxEase.expoOut});
            }});
        case 721:
            FlxTween.tween(matt, {x : matt.x + 200}, .2, {ease: FlxEase.quadOut});
        case 725:
            FlxTween.tween(matt, {y : matt.y - 150}, .33, {ease: FlxEase.expoOut});
        case 729:
            FlxTween.tween(matt, {y : matt.y + 150}, .25, {ease: FlxEase.quadOut});
        case 733:
            FlxTween.tween(matt, {x : matt.x - 250}, .4, {ease: FlxEase.quadOut, onComplete:function(_){
                matt.x = 400;
                matt.y = 130;
            }});
        case 1313:
            camHUD.alpha = 0;
        case 1342:
            FlxTween.tween(camHUD, {alpha : 1}, 4, {ease: FlxEase.quadOut});
        case 1825:
            canShake = true;
        case 2766:
            FlxTween.tween(camHUD, {alpha : 0}, .66, {ease: FlxEase.quadOut});
        case 2785:
            FlxTween.tween(camHUD, {alpha : 1}, .33, {ease: FlxEase.quadOut});
        case 3025:
            sol.alpha = 0;
            torre.alpha = 0;
            montes.alpha = 0;
            montes2.alpha = 0;
            suelo.alpha = 0;
            suelo2.alpha = 0;

            ibg.alpha = 1;
            imontes.alpha = 1;
            isand.alpha = 1;
            ifloor.alpha = 1;
            ibg.visible = true;
            imontes.visible = true;
            isand.visible = true;
            ifloor.visible = true;
            verySHAKE = true;
            matt.x -= 390;
            matt.y -= 30;
            zarriornight.visible = true;
            zarriornight.alpha = 1;
            bf.visible = false;
        case 3421:
            FlxTween.tween(elespiritu, {alpha : 1}, .5, {ease: FlxEase.quadOut});
        case 3546:
            canShake = false;
            setZonesVisible(false);
            FlxTween.tween(camHUD, {alpha : 0}, 1, {ease: FlxEase.quadOut});
        case 3554:
            FlxTween.tween(elespiritu, {alpha : 0}, .5, {ease: FlxEase.quadOut});
        case 3721:
            FlxTween.tween(camHUD, {alpha : 1}, 1, {ease: FlxEase.quadOut});
            jeepeta.visible = true;
            jeepeta.alpha = 1;
            healthBar.alpha = 0;
            healthBarBG.alpha = 0;
            iconP1.alpha = 0;
            iconP2.alpha = 0;
            scoreTxt.alpha = 0;
            accuracyTxt.alpha = 0;
            missesTxt.alpha = 0;
    }

    if (mechOn) { // NO MECHANICS
        switch (curStep) {
            case 2766:
                lineFade(0, 0, .66);
            case 2785:
                lineFade(0, 1, .33);
            case 3546, 3701:
                lineFade(0, 0, 1);
            case 3625:
                lineFade(0, 1, .5);
        }
    } else {
        switch (curStep) {
            case 1841:
                use6KControls = true;
                startTouch6();

                lineSlide(0, 1, 0, .5);
                lineSlide(2, 0, -200, .45, FlxEase.linear);
                FlxTween.tween(comboGroup, {x : 115}, .55, {ease: FlxEase.expoOut});

                var pl = strumLines.members[1];

                // 2 strum ekstra ditampilkan lagi
                pl.members[4].visible = true;
                pl.members[5].visible = true;

                for (i in 0...6) {
                    var s = pl.members[i];
                    FlxTween.cancelTweensOf(s, ["x"]);
                    if (i > 3) {
                        FlxTween.tween(s, {alpha : 1, x : plyFinalX[i] + plyFinalOff}, .5, {ease: FlxEase.expoOut});
                    } else {
                        FlxTween.tween(s, {x : plyFinalX[i] + plyFinalOff}, .5, {ease: FlxEase.expoOut});
                    }
                }

                new FlxTimer().start(0.52, function(tmr) {
                    show6KKeybinds(strumLines.members[1]);
                });
            case 1880:
                lineSet(0, 0, 0);
                lineSet(2, 0, -200);
        }
    }
}

var singBase = ["singLEFT", "singDOWN", "singUP", "singRIGHT"];

function fixAltSuffix(event, sfx) {
    try {
        var dir:Int = event.direction;
        if (dir < 0 || dir > 3) return;

        var ch = event.character;
        if (ch == null) return;

        if (!ch.animation.exists(singBase[dir] + sfx))
            event.animSuffix = "";
    } catch (err:Dynamic) {}
}

function onNoteHit(event) {
    // fixAltSuffix hanya dipanggil kalau memang ada suffix (hampir semua note tidak punya)
    var sfx = event.animSuffix;
    if (sfx != null && sfx != "")
        fixAltSuffix(event, sfx);

    if (event.character == bf || !canShake) return;

    var damage:Float = verySHAKE ? 0.02 : 0.01;
    var shakeIntensity:Float = verySHAKE ? 0.0045 : 0.0015;

    FlxG.camera.shake(shakeIntensity, 0.1);
    if (!mechOn) {
        health = Math.max(0.32, health - damage);
    }
}

function onNoteCreation(event) {
    // keluar paling cepat: bukan mode mech, atau bukan strumline 6K (baris 1)
    if (!mechOn || event.strumLineID != 1) return;

    var note = event.note;

    if (note == null) return;
    if (note.noteData != 4 && note.noteData != 5) return;
    if (note.strumLine == null || note.strumLine.members.length != 6) return;

    // Sustain: ikut lane note induk
    if (note.isSustainNote) {
        var parent = note.prevNote;
        while (parent != null && parent.isSustainNote)
            parent = parent.prevNote;

        if (parent != null) {
            note.noteData = parent.noteData;
            event.strumID = parent.noteData;
        }
        return;
    }

    var lineID = event.strumLineID;
    if (!laneBuilt.exists(lineID)) buildLaneMap(lineID);

    var result = laneMap.get(laneKey(lineID, note.noteData, note.strumTime));

    if (result != null) {
        note.noteData = result;
        event.strumID = result;
    }
}

function show6KKeybinds(strumGroup) {
    // Touch 6 aktif (HP): label keyboard & peringatan tidak dipakai
    if (useTouch) return;

    var order = [0, 1, 4, 5, 2, 3];

    var positions = [
        425 + plyFinalOff,
        539 + plyFinalOff,
        869 + plyFinalOff,
        983 + plyFinalOff,
        647 + plyFinalOff,
        759 + plyFinalOff
    ];

    for (i in 0...order.length) {
        var lane = order[i];

        new FlxTimer().start(i * 0.12, function(tmr) {
            spawn6KKeybind(strumGroup, lane, positions[lane]);
        });
    }

    if (FlxG.save.data.clearedSongs != null && FlxG.save.data.clearedSongs.indexOf("rempalago") != -1)
        return;

    new FlxTimer().start(1.05, function(tmr) {
        var warning = new FunkinText(0, 0, 618, "UP & DOWN HIT 2 LANES", 48, true);

        warning.font = Paths.font("KrabbyPatty.otf");
        warning.color = FlxColor.WHITE;
        warning.borderSize = 2;
        warning.borderColor = FlxColor.BLACK;
        warning.alignment = "center";
        warning.antialiasing = true;
        warning.updateHitbox();

        warning.x = (FlxG.width - 618) / 2 + 105 + plyFinalOff;

        var strumY = strumGroup.members[0].y;
        var targetY = strumY + 175;

        warning.y = strumY;
        warning.angle = 12;
        warning.alpha = 0;

        warning.cameras = [camHUD];

        var state = PlayState.instance;
        var layer = state.members.indexOf(strumLines);

        if (layer >= 0)
            state.insert(layer, warning);
        else
            state.add(warning);

        FlxTween.tween(warning, {y: targetY, angle: 0, alpha: 1}, 0.65, {ease: FlxEase.expoOut, onComplete: function(tween){
            new FlxTimer().start(1.8, function(tmr) {
                FlxTween.tween(warning, {y: targetY + 25, alpha: 0}, 0.65, {ease: FlxEase.quadIn, onComplete: function(tween){
                    state.remove(warning, true);
                    warning.destroy();
                }});
            });
        }});
    });
}

function spawn6KKeybind(strumGroup, lane:Int, posX:Float) {
    var strum = strumGroup.members[lane];

    if (strum == null)
        return;

    var names = getKeyNames(sixKeyMap[lane]);
    var firstKey = names[0];
    var secondKey = names[1];

    var state = PlayState.instance;

    var finalX = posX;
    var finalY = strum.y + 120;

    var label1 = new FunkinText(0, 0, 180, firstKey, 30, true);

    label1.font = Paths.font("KrabbyPatty.otf");
    label1.color = FlxColor.WHITE;
    label1.borderSize = 2;
    label1.borderColor = FlxColor.BLACK;
    label1.alignment = "center";
    label1.antialiasing = true;
    label1.updateHitbox();

    label1.x = finalX + (112 - label1.width) / 2;
    label1.y = finalY - 25;
    label1.angle = 180;
    label1.alpha = 0;
    label1.cameras = [camHUD];

    var label2 = null;

    if (secondKey != "") {
        label2 = new FunkinText(0, 0, 180, secondKey, 20, true);

        label2.font = Paths.font("KrabbyPatty.otf");
        label2.color = FlxColor.WHITE;
        label2.borderSize = 2;
        label2.borderColor = FlxColor.BLACK;
        label2.alignment = "center";
        label2.antialiasing = true;
        label2.updateHitbox();

        label2.x = finalX + (112 - label2.width) / 2;
        label2.y = finalY + 5;
        label2.angle = 180;
        label2.alpha = 0;
        label2.cameras = [camHUD];
    }

    var layer = state.members.indexOf(strumLines);

    if (layer >= 0) {
        state.insert(layer, label1);

        if (label2 != null)
            state.insert(layer, label2);
    } else {
        state.add(label1);

        if (label2 != null)
            state.add(label2);
    }

    FlxTween.tween(label1, {y: finalY, angle: 0, alpha: 1}, 0.38, {ease: FlxEase.expoOut});

    if (label2 != null) {
        FlxTween.tween(label2, {y: finalY + 30, angle: 0, alpha: 1}, 0.38, {ease: FlxEase.expoOut});
    }

    new FlxTimer().start(3, function(tmr) {
        FlxTween.tween(label1, {alpha: 0, y: finalY + 30}, 0.55, {ease: FlxEase.quadIn, onComplete: function(tween){
            state.remove(label1, true);
            label1.destroy();
        }});

        if (label2 != null) {
            FlxTween.tween(label2, {alpha: 0, y: finalY + 60}, 0.55, {ease: FlxEase.quadIn, onComplete: function(tween){
                state.remove(label2, true);
                label2.destroy();
            }});
        }
    });
}
