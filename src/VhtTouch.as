package {
// Bù cho cảm ứng trên iPhone (AIR):
//  1. Chữ liên kết trong TextField (<a href="event:...">): nhận/trả nhiệm vụ, theo dõi nhiệm vụ, hội thoại NPC.
//     Nếu chạm vào liên kết mà AIR không tự phát TextEvent.LINK thì tự phát thay (chỉ 1 lần).
//  2. Nhấp đúp (MouseEvent.DOUBLE_CLICK) cho đối tượng có doubleClickEnabled: chạm 2 lần trong 450 ms.
//     Nếu AIR không tự phát DOUBLE_CLICK thì tự phát thay.
//  3. Ghi nhật ký 60 lần chạm đầu (đối tượng được chạm, liên kết, nhấp đúp) để kiểm tra từ xa.
import flash.display.DisplayObject;
import flash.display.InteractiveObject;
import flash.display.Stage;
import flash.events.Event;
import flash.events.MouseEvent;
import flash.events.TextEvent;
import flash.text.TextField;
import flash.text.TextFormat;
import flash.utils.getQualifiedClassName;
import flash.utils.getTimer;

public class VhtTouch {
    private static var stage:Stage;
    private static var log:Function;
    private static var nativeLink:Boolean = false;
    private static var nativeDouble:Boolean = false;
    private static var synthetic:Boolean = false;
    private static var pendingLink:Object = null;
    private static var pendingDouble:Object = null;
    private static var lastClickTarget:Object = null;
    private static var lastClickTime:int = 0;
    private static var logged:int = 0;
    public static var linkFix:int = 0;
    public static var doubleFix:int = 0;

    public static function install(s:Stage, logFn:Function):void {
        stage = s; log = logFn;
        s.addEventListener(MouseEvent.MOUSE_DOWN, onDown, true, int.MAX_VALUE);
        s.addEventListener(MouseEvent.CLICK, onClick, true, int.MAX_VALUE);
        s.addEventListener(TextEvent.LINK, onLink, true, int.MAX_VALUE);
        s.addEventListener(MouseEvent.DOUBLE_CLICK, onDouble, true, int.MAX_VALUE);
    }

    private static function onDown(e:MouseEvent):void {
        nativeLink = false;
    }

    private static function onLink(e:TextEvent):void {
        if (!synthetic) nativeLink = true;
        if (logged < 60) { logged++; log("cham_link", (synthetic ? "tu phat " : "AIR ") + e.text + " @" + path(e.target as DisplayObject)); }
    }

    private static function onDouble(e:MouseEvent):void {
        if (!synthetic) nativeDouble = true;
    }

    private static function onClick(e:MouseEvent):void {
        var t:DisplayObject = e.target as DisplayObject;
        if (logged < 60) { logged++; log("cham", path(t)); }
        // 1. liên kết trong TextField
        var tf:TextField = e.target as TextField;
        if (tf) {
            try {
                var i:int = tf.getCharIndexAtPoint(tf.mouseX, tf.mouseY);
                if (i >= 0) {
                    var f:TextFormat = tf.getTextFormat(i, i + 1);
                    if (f && f.url && f.url.indexOf("event:") == 0) {
                        pendingLink = { tf: tf, text: f.url.substr(6) };
                        stage.addEventListener(Event.ENTER_FRAME, flushLink);
                    }
                }
            } catch (err:Error) {}
        }
        // 2. nhấp đúp
        var now:int = getTimer();
        var dbl:InteractiveObject = findDoubleTarget(t);
        if (dbl && lastClickTarget == dbl && now - lastClickTime < 450) {
            nativeDouble = false;
            pendingDouble = { target: e.target, x: e.localX, y: e.localY, dbl: dbl };
            stage.addEventListener(Event.ENTER_FRAME, flushDouble);
            lastClickTarget = null;
        } else {
            lastClickTarget = dbl;
            lastClickTime = now;
        }
    }

    private static function findDoubleTarget(t:DisplayObject):InteractiveObject {
        while (t && !(t is Stage)) {
            var io:InteractiveObject = t as InteractiveObject;
            if (io && io.doubleClickEnabled) return io;
            t = t.parent;
        }
        return null;
    }

    private static function flushLink(e:Event):void {
        stage.removeEventListener(Event.ENTER_FRAME, flushLink);
        var p:Object = pendingLink; pendingLink = null;
        if (!p || nativeLink) return;
        linkFix++;
        synthetic = true;
        try { TextField(p.tf).dispatchEvent(new TextEvent(TextEvent.LINK, true, false, p.text)); } catch (err:Error) { if (log != null) log("loi_link", err.message); }
        synthetic = false;
    }

    private static function flushDouble(e:Event):void {
        stage.removeEventListener(Event.ENTER_FRAME, flushDouble);
        var p:Object = pendingDouble; pendingDouble = null;
        if (!p || nativeDouble) return;
        doubleFix++;
        synthetic = true;
        try {
            var ev:MouseEvent = new MouseEvent(MouseEvent.DOUBLE_CLICK, true, false, p.x, p.y);
            DisplayObject(p.target).dispatchEvent(ev);
            if (logged < 60) { logged++; log("cham_dup", "tu phat @" + path(p.target as DisplayObject)); }
        } catch (err:Error) { if (log != null) log("loi_dup", err.message); }
        synthetic = false;
    }

    private static function path(t:DisplayObject):String {
        var s:String = "";
        var n:int = 0;
        while (t && !(t is Stage) && n < 6) {
            var c:String = getQualifiedClassName(t);
            var k:int = c.lastIndexOf("::");
            if (k >= 0) c = c.substr(k + 2);
            s = c + (t.name && t.name.indexOf("instance") != 0 ? "#" + t.name : "") + (s ? ">" + s : "");
            t = t.parent; n++;
        }
        return s;
    }
}
}
