package {
// Vỏ iPhone cho Vua Hải Tặc (Adobe AIR, chế độ thông dịch).
//  1. Màn hình đầu: chọn địa chỉ máy chủ trên PC (Tailscale hoặc Wi-Fi nhà), bấm VÀO GAME.
//  2. Đăng nhập bằng trang web cũ (StageWebView). Khi trang chuyển tới T9NuoYa.html?...sid=... thì dừng web.
//  3. Đọc cấu hình game (flashvars) từ trang đó, tải Main.swf (bản cho app) rồi chạy Flash thật,
//     thay cho loading.swf (DoSWF) của bản web.
//  Socket game nối vào chính cổng web của PC (máy chủ vht-web tự chuyển tiếp tới máy ảo).
import flash.desktop.NativeApplication;
import flash.desktop.SystemIdleMode;
import flash.display.DisplayObject;
import flash.display.Loader;
import flash.display.Sprite;
import flash.display.StageAlign;
import flash.display.StageScaleMode;
import flash.events.ErrorEvent;
import flash.events.Event;
import flash.events.IOErrorEvent;
import flash.events.LocationChangeEvent;
import flash.events.MouseEvent;
import flash.events.ProgressEvent;
import flash.events.SecurityErrorEvent;
import flash.events.UncaughtErrorEvent;
import flash.geom.Rectangle;
import flash.media.StageWebView;
import flash.net.SharedObject;
import flash.net.URLLoader;
import flash.net.URLLoaderDataFormat;
import flash.net.URLRequest;
import flash.net.URLRequestMethod;
import flash.system.ApplicationDomain;
import flash.system.Capabilities;
import flash.system.LoaderContext;
import flash.text.TextField;
import flash.text.TextFieldAutoSize;
import flash.text.TextFieldType;
import flash.text.TextFormat;
import flash.text.TextFormatAlign;
import flash.utils.ByteArray;
import flash.utils.getTimer;
import flash.utils.Timer;
import flash.events.TimerEvent;
import flash.system.System;

[SWF(width="1210", height="620", frameRate="30", backgroundColor="#000000")]
public class VhtLauncher extends Sprite {
    public static const VERSION:String = "1.0.5";
    public static const TAILSCALE:String = "100.70.159.45:8643";
    public static const LAN:String = "192.168.1.13:8643";
    private static const VARIANTS:Array = ["ios", "ios4"];
    private static const VARIANT_NAME:Object = {
        ios: "Bản 2 (khuyên dùng)",
        ios4: "Bản 4 (đọc XML khi cần)"
    };

    private var so:SharedObject;
    private var server:String = TAILSCALE;
    private var variant:String = "ios";
    private var ui:Sprite;
    private var serverField:TextField;
    private var statusField:TextField;
    private var web:StageWebView;
    private var webBar:Sprite;
    private var mainLoader:Loader;
    private var dlibLoader:Loader;
    private var fv:Object;
    private var tipsXml:XML;
    private var game:DisplayObject;
    private var phien:String;
    private var busy:Boolean = false;
    private var t0:int;
    private var errBox:TextField;
    private var errCount:int = 0;
    private var nhipTimer:Timer;
    private var errShownAt:int = 0;
    private var logPending:Array = [];
    private var frames:int = 0;
    private var framesAt:int = 0;

    public function VhtLauncher() {
        if (stage) init(null); else addEventListener(Event.ADDED_TO_STAGE, init);
    }

    // ------------------------------------------------------------------ khởi động
    private function init(e:Event):void {
        removeEventListener(Event.ADDED_TO_STAGE, init);
        phien = "app" + int(Math.random() * 0x7fffffff).toString(36);
        stage.scaleMode = StageScaleMode.NO_SCALE;
        stage.align = StageAlign.TOP_LEFT;
        try { NativeApplication.nativeApplication.systemIdleMode = SystemIdleMode.KEEP_AWAKE; } catch (err:Error) {}
        loaderInfo.uncaughtErrorEvents.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, onUncaught);
        try {
            so = SharedObject.getLocal("vht");
            if (so.data.server) server = String(so.data.server);
            if (so.data.variant && VARIANTS.indexOf(String(so.data.variant)) >= 0) variant = String(so.data.variant);
        } catch (err2:Error) {}
        stage.addEventListener(Event.RESIZE, onResize);
        showMenu();
    }

    private function onResize(e:Event):void {
        if (game) return;
        if (web) { layoutWeb(); return; }
        if (ui && ui.name == "menu") showMenu(statusField ? statusField.text : "");
    }

    private function saveSettings():void {
        if (serverField) server = cleanServer(serverField.text);
        try { so.data.server = server; so.data.variant = variant; so.flush(); } catch (err:Error) {}
    }

    private static function cleanServer(s:String):String {
        s = s.replace(/^\s+|\s+$/g, "");
        s = s.replace(/^https?:\/\//i, "");
        s = s.replace(/\/.*$/, "");
        if (s == "") s = TAILSCALE;
        if (s.indexOf(":") < 0) s += ":8643";
        return s;
    }

    private function origin():String { return "http://" + server; }
    private function serverHost():String { return server.split(":")[0]; }
    private function serverPort():String { var p:Array = server.split(":"); return p.length > 1 ? p[1] : "80"; }

    // ------------------------------------------------------------------ giao diện (đơn vị = điểm ảnh thật, tỉ lệ theo chiều cao)
    private function u():Number { return Math.max(1, Math.min(stage.stageWidth, stage.stageHeight) / 400); }

    private function fmt(size:Number, color:uint = 0xffffff, bold:Boolean = false, align:String = "left"):TextFormat {
        var f:TextFormat = new TextFormat("_sans", Math.round(size * u()), color, bold);
        f.align = align;
        return f;
    }

    private function label(text:String, size:Number, color:uint = 0xffffff, bold:Boolean = false):TextField {
        var t:TextField = new TextField();
        t.defaultTextFormat = fmt(size, color, bold);
        t.autoSize = TextFieldAutoSize.LEFT;
        t.selectable = false;
        t.mouseEnabled = false;
        t.text = text;
        return t;
    }

    private function button(text:String, w:Number, h:Number, bg:uint, onClick:Function):Sprite {
        var b:Sprite = new Sprite();
        b.graphics.beginFill(bg);
        b.graphics.drawRoundRect(0, 0, w, h, 14 * u(), 14 * u());
        b.graphics.endFill();
        var t:TextField = new TextField();
        t.defaultTextFormat = fmt(15, 0xffffff, true, TextFormatAlign.CENTER);
        t.width = w;
        t.selectable = false;
        t.mouseEnabled = false;
        t.text = text;
        t.height = t.textHeight + 8;
        t.y = (h - t.height) / 2;
        b.addChild(t);
        b.buttonMode = true;
        b.mouseChildren = false;
        b.addEventListener(MouseEvent.CLICK, function(e:MouseEvent):void { onClick(); });
        return b;
    }

    private function clearUI():void {
        if (ui && ui.parent) ui.parent.removeChild(ui);
        ui = null;
        serverField = null;
    }

    private function showMenu(msg:String = ""):void {
        clearUI();
        ui = new Sprite();
        ui.name = "menu";
        addChild(ui);
        var W:Number = stage.stageWidth, H:Number = stage.stageHeight, k:Number = u();
        ui.graphics.beginFill(0x0b1e33);
        ui.graphics.drawRect(0, 0, W, H);
        ui.graphics.endFill();

        var colW:Number = Math.min(W * 0.8, 520 * k);
        var x0:Number = (W - colW) / 2;
        var y:Number = Math.max(16 * k, H * 0.06);

        var title:TextField = label("VUA HẢI TẶC", 30, 0xffcc33, true);
        title.x = (W - title.width) / 2; title.y = y; ui.addChild(title);
        y += title.height + 10 * k;

        var l1:TextField = label("Máy chủ trên PC (địa chỉ:cổng)", 13, 0xbcd0e6);
        l1.x = x0; l1.y = y; ui.addChild(l1);
        y += l1.height + 4 * k;

        serverField = new TextField();
        serverField.defaultTextFormat = fmt(17, 0x000000);
        serverField.type = TextFieldType.INPUT;
        serverField.background = true;
        serverField.backgroundColor = 0xffffff;
        serverField.border = true;
        serverField.borderColor = 0x88aacc;
        serverField.x = x0; serverField.y = y;
        serverField.width = colW; serverField.height = 32 * k;
        serverField.text = server;
        ui.addChild(serverField);
        y += serverField.height + 8 * k;

        var bw:Number = (colW - 10 * k) / 2, bh:Number = 34 * k;
        var bTs:Sprite = button("Tailscale (ở ngoài)", bw, bh, 0x2b5d8a, function():void { serverField.text = TAILSCALE; });
        bTs.x = x0; bTs.y = y; ui.addChild(bTs);
        var bLan:Sprite = button("Wi-Fi nhà", bw, bh, 0x2b5d8a, function():void { serverField.text = LAN; });
        bLan.x = x0 + bw + 10 * k; bLan.y = y; ui.addChild(bLan);
        y += bh + 14 * k;

        var bPlay:Sprite = button("VÀO GAME", colW, 46 * k, 0xc0392b, openLogin);
        bPlay.x = x0; bPlay.y = y; ui.addChild(bPlay);
        y += 46 * k + 10 * k;

        var bVar:Sprite = button("Bản game: " + VARIANT_NAME[variant], colW, 30 * k, 0x34495e, function():void {
            if (serverField) server = cleanServer(serverField.text);
            variant = VARIANTS[(VARIANTS.indexOf(variant) + 1) % VARIANTS.length];
            saveSettings();
            showMenu(statusField ? statusField.text : "");
        });
        bVar.x = x0; bVar.y = y; ui.addChild(bVar);
        y += 30 * k + 8 * k;

        statusField = new TextField();
        statusField.defaultTextFormat = fmt(13, 0xffe08a);
        statusField.multiline = true;
        statusField.wordWrap = true;
        statusField.selectable = false;
        statusField.x = x0; statusField.y = y;
        statusField.width = colW; statusField.height = Math.max(20 * k, H - y - 22 * k);
        statusField.text = msg;
        ui.addChild(statusField);

        var ver:TextField = label("v" + VERSION + " · AIR " + Capabilities.version + " · PC phải đang chạy [8b] (máy chủ web)", 10, 0x6f8aa6);
        ver.x = 8 * k; ver.y = H - ver.height - 4 * k; ui.addChild(ver);
    }

    private function setStatus(s:String):void {
        if (statusField) statusField.text = s;
        log("trang_thai", s);
    }

    // ------------------------------------------------------------------ đăng nhập bằng trang web
    private function openLogin():void {
        if (busy) return;
        saveSettings();
        if (!StageWebView.isSupported) { setStatus("Thiết bị không hỗ trợ trang web trong app."); return; }
        clearUI();
        log("mo_dang_nhap", origin());
        web = new StageWebView();
        web.addEventListener(LocationChangeEvent.LOCATION_CHANGING, onWebLocation);
        web.addEventListener(LocationChangeEvent.LOCATION_CHANGE, onWebLocation);
        web.addEventListener(Event.COMPLETE, onWebLoaded);
        web.addEventListener(ErrorEvent.ERROR, onWebError);
        webBar = new Sprite();
        addChild(webBar);
        web.stage = stage;
        layoutWeb();
        web.loadURL(origin() + "/");
    }

    private function layoutWeb():void {
        if (!web || !webBar) return;
        var W:Number = stage.stageWidth, H:Number = stage.stageHeight, k:Number = u();
        var barH:Number = Math.round(30 * k);
        while (webBar.numChildren) webBar.removeChildAt(0);
        webBar.graphics.clear();
        webBar.graphics.beginFill(0x0b1e33);
        webBar.graphics.drawRect(0, 0, W, barH);
        webBar.graphics.endFill();
        var back:Sprite = button("‹ Quay lại", 110 * k, barH - 6 * k, 0x34495e, function():void { closeWeb(); busy = false; showMenu(""); });
        back.x = 6 * k; back.y = 3 * k;
        webBar.addChild(back);
        var t:TextField = label("Đăng nhập rồi chọn máy chủ để vào game", 12, 0xbcd0e6);
        t.x = back.x + back.width + 12 * k; t.y = (barH - t.height) / 2;
        webBar.addChild(t);
        web.viewPort = new Rectangle(0, barH, W, Math.max(10, H - barH));
    }

    private function onWebLoaded(e:Event):void {
        if (web) log("web_tai_xong", web.location);
    }

    private function onWebError(e:ErrorEvent):void {
        var where:String = web ? web.location : "";
        closeWeb();
        showMenu("Không mở được trang đăng nhập " + origin() + " (" + e.errorID + " " + e.text + ").\nKiểm tra: PC đang chạy [8b], địa chỉ máy chủ đúng, điện thoại đã bật Tailscale (nếu ở ngoài).\n" + where);
    }

    private function onWebLocation(e:LocationChangeEvent):void {
        var loc:String = e.location || "";
        if (loc.toLowerCase().indexOf("t9nuoya.html") < 0) return;
        var sid:String = queryParam(loc, "sid");
        if (!sid) return;
        if (e.type == LocationChangeEvent.LOCATION_CHANGING) e.preventDefault();
        closeWeb();
        startGame(loc, sid);
    }

    private function closeWeb():void {
        if (web) {
            web.removeEventListener(LocationChangeEvent.LOCATION_CHANGING, onWebLocation);
            web.removeEventListener(LocationChangeEvent.LOCATION_CHANGE, onWebLocation);
            web.removeEventListener(Event.COMPLETE, onWebLoaded);
            web.removeEventListener(ErrorEvent.ERROR, onWebError);
            try { web.stage = null; } catch (err:Error) {}
            try { web.dispose(); } catch (err2:Error) {}
            web = null;
        }
        if (webBar && webBar.parent) webBar.parent.removeChild(webBar);
        webBar = null;
    }

    private static function queryParam(url:String, name:String):String {
        var q:int = url.indexOf("?");
        if (q < 0) return null;
        var s:String = url.substr(q + 1);
        var h:int = s.indexOf("#");
        if (h >= 0) s = s.substr(0, h);
        var parts:Array = s.split("&");
        for each (var p:String in parts) {
            var eq:int = p.indexOf("=");
            var k:String = eq >= 0 ? p.substr(0, eq) : p;
            if (k == name) {
                var v:String = eq >= 0 ? p.substr(eq + 1) : "";
                try { return decodeURIComponent(v.replace(/\+/g, " ")); } catch (err:Error) { return v; }
            }
        }
        return null;
    }

    // ------------------------------------------------------------------ tải cấu hình + Main.swf
    private function startGame(pageUrl:String, sid:String):void {
        busy = true;
        t0 = getTimer();
        showMenu("Đang đọc cấu hình game…");
        busy = true;
        log("bat_dau", pageUrl);
        // trang game của máy chủ web chứa flashvars (đọc từ máy ảo): var FV = {...}, ..., VMBASE = "http://192.168.1.234"
        var url:String = pageUrl;
        if (url.indexOf("://") < 0) url = origin() + (url.charAt(0) == "/" ? "" : "/") + url;
        url += (url.indexOf("?") >= 0 ? "&" : "?") + "kt=0&td=0";
        var ul:URLLoader = new URLLoader();
        ul.dataFormat = URLLoaderDataFormat.TEXT;
        ul.addEventListener(Event.COMPLETE, function(e:Event):void {
            try {
                buildFlashvars(String(ul.data), sid);
            } catch (err:Error) {
                fail("Không đọc được cấu hình game: " + err.message);
                return;
            }
            loadTips();
        });
        ul.addEventListener(IOErrorEvent.IO_ERROR, function(e:IOErrorEvent):void { fail("Lỗi tải trang game: " + e.text); });
        ul.addEventListener(SecurityErrorEvent.SECURITY_ERROR, function(e:SecurityErrorEvent):void { fail("Lỗi bảo mật: " + e.text); });
        ul.load(new URLRequest(url));
    }

    private function buildFlashvars(html:String, sid:String):void {
        var m:Array = html.match(/var\s+FV\s*=\s*(\{[^}]*\})/);
        if (!m) throw new Error("trang không có FV");
        var raw:Object = JSON.parse(m[1]);
        var base:String = "http://192.168.1.234";
        var mb:Array = html.match(/VMBASE\s*=\s*("[^"]*")/);
        if (mb) base = String(JSON.parse(mb[1]));
        fv = {};
        for (var k:String in raw) {
            var v:* = raw[k];
            if (v is String && base && String(v).indexOf(base) == 0) v = origin() + "/ios" + String(v).substr(base.length);
            fv[k] = v;
        }
        if (!fv.assetPath) fv.assetPath = origin() + "/ios/T9NuoYa/assets/";
        if (!fv.configURL) fv.configURL = origin() + "/ios/T9NuoYa/loadingTips.xml";
        fv.swfURL = origin() + "/ios/T9NuoYa/Main.swf?b=" + variant;
        // socket game: nối vào chính cổng web của PC (vht-web chuyển tiếp tới máy ảo)
        fv.host = serverHost();
        fv.port = serverPort();
        fv.pid = sid;
        VhtIOS.base = origin() + "/ios/T9NuoYa/";
        VhtIOS.log = log;
        var s:String = "";
        for (var k2:String in fv) if (k2 != "pid") s += k2 + "=" + fv[k2] + "; ";
        log("flashvars", s);
    }

    private function loadTips():void {
        setStatus("Đang tải lời nhắc…");
        var ul:URLLoader = new URLLoader();
        ul.dataFormat = URLLoaderDataFormat.TEXT;
        ul.addEventListener(Event.COMPLETE, function(e:Event):void {
            try { tipsXml = new XML(String(ul.data)); } catch (err:Error) { tipsXml = <root/>; }
            loadDLib();
        });
        ul.addEventListener(IOErrorEvent.IO_ERROR, function(e:IOErrorEvent):void { tipsXml = <root/>; loadDLib(); });
        ul.load(new URLRequest(String(fv.configURL)));
    }

    // Giống loading.swf gốc (LoadingMain): nạp assets/loading/DLib.swf vào cùng miền lớp trước Main.swf.
    // Main.swf cần lớp DLoader trong DLib (XmlReader.initData gọi getDefinition('DLoader')).
    private function loadDLib():void {
        setStatus("Đang tải thư viện game…");
        var url:String = origin() + "/ios/T9NuoYa/assets/loading/DLib.swf";
        var ul:URLLoader = new URLLoader();
        ul.dataFormat = URLLoaderDataFormat.BINARY;
        ul.addEventListener(Event.COMPLETE, function(e:Event):void {
            var ctx:LoaderContext = new LoaderContext(false, ApplicationDomain.currentDomain);
            ctx.allowCodeImport = true;
            dlibLoader = new Loader();
            dlibLoader.contentLoaderInfo.addEventListener(Event.COMPLETE, function(e2:Event):void {
                var ok:Boolean = ApplicationDomain.currentDomain.hasDefinition("DLoader");
                log("dlib", "DLoader=" + ok);
                if (!ok) { fail("DLib.swf thiếu lớp DLoader"); return; }
                loadMain();
            });
            dlibLoader.contentLoaderInfo.addEventListener(IOErrorEvent.IO_ERROR, function(e3:IOErrorEvent):void { fail("Lỗi nạp DLib.swf: " + e3.text); });
            try { dlibLoader.loadBytes(ul.data as ByteArray, ctx); } catch (err:Error) { fail("Không nạp được DLib.swf: " + err.message); }
        });
        ul.addEventListener(IOErrorEvent.IO_ERROR, function(e:IOErrorEvent):void { fail("Lỗi tải DLib.swf: " + e.text); });
        ul.load(new URLRequest(url));
    }

    private function loadMain():void {
        setStatus("Đang tải game (" + VARIANT_NAME[variant] + ")…");
        var ul:URLLoader = new URLLoader();
        ul.dataFormat = URLLoaderDataFormat.BINARY;
        ul.addEventListener(ProgressEvent.PROGRESS, function(e:ProgressEvent):void {
            if (statusField && e.bytesTotal > 0) statusField.text = "Đang tải game… " + Math.round(e.bytesLoaded * 100 / e.bytesTotal) + "%";
        });
        ul.addEventListener(Event.COMPLETE, function(e:Event):void {
            var bytes:ByteArray = ul.data as ByteArray;
            setStatus("Đang khởi động game… (" + Math.round(bytes.length / 1024) + " KB)");
            var ctx:LoaderContext = new LoaderContext(false, ApplicationDomain.currentDomain);
            ctx.allowCodeImport = true;
            mainLoader = new Loader();
            mainLoader.contentLoaderInfo.addEventListener(Event.COMPLETE, onMainLoaded);
            mainLoader.contentLoaderInfo.addEventListener(IOErrorEvent.IO_ERROR, function(e2:IOErrorEvent):void { fail("Lỗi nạp Main.swf: " + e2.text); });
            mainLoader.uncaughtErrorEvents.addEventListener(UncaughtErrorEvent.UNCAUGHT_ERROR, onUncaught);
            try {
                mainLoader.loadBytes(bytes, ctx);
            } catch (err:Error) {
                fail("Không nạp được Main.swf: " + err.message);
            }
        });
        ul.addEventListener(IOErrorEvent.IO_ERROR, function(e:IOErrorEvent):void { fail("Lỗi tải Main.swf: " + e.text); });
        ul.load(new URLRequest(String(fv.swfURL)));
    }

    private function onMainLoaded(e:Event):void {
        var C:Class;
        try {
            C = ApplicationDomain.currentDomain.getDefinition("ReleaseMain") as Class;
        } catch (err:Error) {
            fail("Main.swf không có lớp ReleaseMain: " + err.message);
            return;
        }
        log("main_nap_xong", "ms=" + (getTimer() - t0));
        clearUI();
        stage.removeEventListener(Event.RESIZE, onResize);
        // Game tự đặt NO_SCALE + TOP_LEFT; trên điện thoại giữ khung 1210x620 (như bản web) và phóng to vừa màn hình.
        stage.scaleMode = StageScaleMode.SHOW_ALL;
        stage.align = "";
        var m:Object;
        try {
            m = new C();
            m.setLoadingParams(fv);
            m.setTipsXML(tipsXml);
            game = DisplayObject(m);
            addChild(game);
            keepScale();
        } catch (err2:Error) {
            log("loi_khoi_dong", err2.getStackTrace() || err2.message);
            showErr("Lỗi khởi động game: " + err2.message);
        }
        keepScale();
        addEventListener(Event.ENTER_FRAME, keepScale);
        try { VhtTouch.install(stage, log); } catch (et:Error) { log("loi_cham", et.message); }
        log("game_chay", "ms=" + (getTimer() - t0));
        framesAt = getTimer(); frames = 0;
        nhipTimer = new Timer(30000, 20);
        nhipTimer.addEventListener(TimerEvent.TIMER, function(te:TimerEvent):void {
            var now:int = getTimer();
            var fps:Number = frames * 1000 / Math.max(1, now - framesAt);
            frames = 0; framesAt = now;
            log("nhip", "s=" + int((now - t0) / 1000) + " mb=" + int(System.totalMemory / 1048576) + " swf=" + VhtIOS.swfCount + " link=" + VhtTouch.linkFix + " dup=" + VhtTouch.doubleFix + " loi=" + errCount + " fps=" + fps.toFixed(1));
        });
        nhipTimer.start();
    }

    private function keepScale(e:Event = null):void {
        if (e) frames++;
        if (stage.scaleMode != StageScaleMode.SHOW_ALL) stage.scaleMode = StageScaleMode.SHOW_ALL;
        if (stage.align != "") stage.align = "";
    }

    private function fail(msg:String):void {
        log("loi", msg);
        busy = false;
        if (game) { showErr(msg); return; }
        showMenu(msg + "\n\nBấm VÀO GAME để thử lại.");
    }

    // ------------------------------------------------------------------ lỗi + nhật ký gửi về PC (/kiemtra)
    private function onUncaught(e:UncaughtErrorEvent):void {
        var msg:String;
        var er:Error = e.error as Error;
        var ev:ErrorEvent = e.error as ErrorEvent;
        if (er) {
            var st:String = null;
            try { st = er.getStackTrace(); } catch (x:Error) {}
            msg = er.errorID + " " + er.name + ": " + er.message + (st ? "\n" + st : "");
        } else if (ev) msg = ev.type + " " + ev.errorID + ": " + ev.text;
        else msg = String(e.error);
        errCount++;
        if (errCount <= 30) log("loi_game", msg);
        if (errCount <= 3) showErr(msg.split("\n")[0]);
    }

    private function showErr(msg:String):void {
        if (!errBox) {
            errBox = new TextField();
            errBox.defaultTextFormat = new TextFormat("_sans", 11, 0xff6666);
            errBox.background = true;
            errBox.backgroundColor = 0x000000;
            errBox.multiline = true;
            errBox.wordWrap = true;
            errBox.selectable = false;
            errBox.mouseEnabled = false;
            errBox.width = 600;
            errBox.height = 60;
            errBox.x = 4; errBox.y = 4;
        }
        errBox.text = msg;
        addChild(errBox);
        errShownAt = getTimer();
        if (!errBox.hasEventListener(Event.ENTER_FRAME)) errBox.addEventListener(Event.ENTER_FRAME, hideErr);
    }

    private function hideErr(ev:Event):void {
        if (getTimer() - errShownAt > 8000) {
            errBox.removeEventListener(Event.ENTER_FRAME, hideErr);
            if (errBox.parent) errBox.parent.removeChild(errBox);
        }
    }

    private function log(loai:String, msg:String):void {
        try {
            var o:Object = {
                phien: phien, loai: "app_" + loai, msg: String(msg).substr(0, 4000),
                tb: "iPhone app AIR " + Capabilities.version + " (" + Capabilities.os + ")",
                ban: VERSION + "/" + variant,
                man: stage ? (stage.fullScreenWidth + "x" + stage.fullScreenHeight) : ""
            };
            var req:URLRequest = new URLRequest(origin() + "/kiemtra/ghi");
            req.method = URLRequestMethod.POST;
            req.contentType = "application/json";
            req.data = JSON.stringify(o);
            var ul:URLLoader = new URLLoader();
            var bo:Function = function(e:Event):void {
                var i:int = logPending.indexOf(ul);
                if (i >= 0) logPending.splice(i, 1);
            };
            ul.addEventListener(Event.COMPLETE, bo);
            ul.addEventListener(IOErrorEvent.IO_ERROR, bo);
            ul.addEventListener(SecurityErrorEvent.SECURITY_ERROR, bo);
            if (logPending.length < 50) logPending.push(ul);   // giữ tham chiếu tới khi gửi xong
            ul.load(req);
        } catch (err:Error) {}
    }
}
}
