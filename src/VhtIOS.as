package {
// Cầu nối cho Main.swf / module đã vá (build_ios.py, patch_modules_ios.py trên PC):
// mọi lời gọi obj.load(a) / obj.load(a, b) trong game được đổi thành VhtIOS.vhtLoad1 / vhtLoad2.
// Trên iOS, SWF tải bằng Loader.load() từ mạng không dùng được lớp bên trong (Error #1065),
// nên file .swf được tải bằng URLLoader rồi nạp bằng loadBytes (allowCodeImport) như Main.swf.
import flash.display.Loader;
import flash.display.LoaderInfo;
import flash.events.Event;
import flash.events.IOErrorEvent;
import flash.events.ProgressEvent;
import flash.events.SecurityErrorEvent;
import flash.net.URLLoader;
import flash.net.URLLoaderDataFormat;
import flash.net.URLRequest;
import flash.system.ApplicationDomain;
import flash.system.LoaderContext;
import flash.utils.ByteArray;
import flash.utils.Dictionary;

public class VhtIOS {
    /** Gốc cho đường dẫn tương đối, vd http://100.70.159.45:8643/ios/T9NuoYa/ */
    public static var base:String = "";
    /** Ghi nhật ký (VhtLauncher gán) */
    public static var log:Function = null;
    public static var swfCount:int = 0;
    private static var pending:Dictionary = new Dictionary();
    // Loader -> URLLoader đang tải (Loader.load gọi lại thì huỷ lượt cũ, giống Flash)
    private static var byLoader:Dictionary = new Dictionary(true);

    public static function vhtLoad1(obj:*, a:*):* {
        fixUrl(a);
        if (obj is Loader && a is URLRequest && isSwf(URLRequest(a).url)) {
            loadSwf(Loader(obj), URLRequest(a), null);
            return undefined;
        }
        return obj.load(a);
    }

    public static function vhtLoad2(obj:*, a:*, b:*):* {
        fixUrl(a);
        if (obj is Loader && a is URLRequest && isSwf(URLRequest(a).url)) {
            loadSwf(Loader(obj), URLRequest(a), b as LoaderContext);
            return undefined;
        }
        return obj.load(a, b);
    }

    private static function fixUrl(a:*):void {
        if (!(a is URLRequest) || !base) return;
        var r:URLRequest = URLRequest(a);
        var u:String = r.url;
        if (!u || u.indexOf("://") > 0 || u.indexOf("app:") == 0 || u.indexOf("app-storage:") == 0 || u.indexOf("data:") == 0) return;
        if (u.charAt(0) == "/") {
            var p:int = base.indexOf("/", base.indexOf("://") + 3);
            if (u.indexOf("/T9NuoYa/") == 0) u = "/ios" + u;   // giống bản web: luôn đi đường của app
            r.url = (p > 0 ? base.substr(0, p) : base) + u;
        } else {
            if (u.indexOf("./") == 0) u = u.substr(2);
            r.url = base + u;
        }
    }

    // .swf và ảnh: tải bằng URLLoader rồi loadBytes -> nội dung nằm trong application sandbox
    // (lớp trong SWF dùng được, ảnh vẽ/đọc điểm ảnh không bị chặn khác miền)
    private static function isSwf(u:String):Boolean {
        if (!u) return false;
        var q:int = u.indexOf("?");
        if (q >= 0) u = u.substr(0, q);
        q = u.indexOf("#");
        if (q >= 0) u = u.substr(0, q);
        u = u.toLowerCase();
        return u.substr(-4) == ".swf" || u.substr(-4) == ".png" || u.substr(-4) == ".jpg" || u.substr(-5) == ".jpeg" || u.substr(-4) == ".gif";
    }

    private static function loadSwf(ld:Loader, req:URLRequest, ctx:LoaderContext):void {
        var li:LoaderInfo = ld.contentLoaderInfo;
        var old:URLLoader = byLoader[ld] as URLLoader;
        if (old) {
            delete pending[old];
            try { old.close(); } catch (e0:Error) {}
        }
        var ul:URLLoader = new URLLoader();
        ul.dataFormat = URLLoaderDataFormat.BINARY;
        pending[ul] = ld;
        byLoader[ld] = ul;
        var done:Function = function():Boolean {
            var mine:Boolean = (byLoader[ld] === ul);
            if (mine) delete byLoader[ld];
            delete pending[ul];
            return mine;
        };
        ul.addEventListener(ProgressEvent.PROGRESS, function(e:ProgressEvent):void {
            if (byLoader[ld] !== ul) return;
            try { li.dispatchEvent(new ProgressEvent(ProgressEvent.PROGRESS, false, false, e.bytesLoaded, e.bytesTotal)); } catch (err:Error) {}
        });
        ul.addEventListener(IOErrorEvent.IO_ERROR, function(e:IOErrorEvent):void {
            if (!done()) return;
            if (log != null) log("swf_loi", req.url + " " + e.text);
            try { li.dispatchEvent(new IOErrorEvent(IOErrorEvent.IO_ERROR, false, false, e.text)); } catch (err:Error) {}
        });
        ul.addEventListener(SecurityErrorEvent.SECURITY_ERROR, function(e:SecurityErrorEvent):void {
            if (!done()) return;
            if (log != null) log("swf_loi", req.url + " " + e.text);
            try { li.dispatchEvent(new IOErrorEvent(IOErrorEvent.IO_ERROR, false, false, e.text)); } catch (err:Error) {}
        });
        ul.addEventListener(Event.COMPLETE, function(e:Event):void {
            if (!done()) return;   // Loader đã được gọi load() lần khác -> bỏ kết quả cũ
            var dom:ApplicationDomain = (ctx && ctx.applicationDomain) ? ctx.applicationDomain : new ApplicationDomain(ApplicationDomain.currentDomain);
            var c:LoaderContext = new LoaderContext(false, dom);
            c.allowCodeImport = true;
            try { if (ctx && ctx.parameters) c.parameters = ctx.parameters; } catch (err:Error) {}
            swfCount++;
            try {
                ld.loadBytes(ul.data as ByteArray, c);
            } catch (err2:Error) {
                if (log != null) log("swf_loi", req.url + " loadBytes: " + err2.errorID + " " + err2.message);
                try { li.dispatchEvent(new IOErrorEvent(IOErrorEvent.IO_ERROR, false, false, err2.message)); } catch (err3:Error) {}
            }
        });
        ul.load(req);
    }
}
}
