extends RefCounted
# ═══════════════════════════════════════════════════════════════════════════════
# ウィンドウ追従ヘルパー（Windows専用）
# 選択矩形の下にあるアプリのウィンドウを特定し、その位置を定期的に問い合わせます。
# GDScriptからWin32 APIを直接呼べないため、非表示のPowerShell補助プロセスを1つ起動し、
# 標準入出力の1行コマンドでやり取りします。TurnTVを単体exeのまま配布するための方式です。
#
# 座標はすべてGodotのデスクトップ座標です（全モニターを含む範囲の左上が原点）。
# 補助プロセス側でWin32の仮想スクリーン座標との差を吸収します。
#
# プロトコル（1行ずつ）:
#   PICK x y 自ウィンドウHWND 番号 → "WIN hwnd l t r b" / "NONE"
#   RECT hwnd                → "RECT l t r b" / "MIN"（最小化中） / "GONE"（閉じられた）
# ═══════════════════════════════════════════════════════════════════════════════

const POLL_MSEC: int = 50  # ウィンドウ位置の問い合わせ間隔[ミリ秒]です。

const HELPER_SCRIPT: String = """
$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class TurnTVWindows {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
    [StructLayout(LayoutKind.Sequential)] struct MONITORINFO { public int Size; public RECT Monitor; public RECT Work; public int Flags; }
    delegate bool EnumWindowsProc(IntPtr h, IntPtr p);
    delegate bool EnumMonitorsProc(IntPtr m, IntPtr dc, IntPtr r, IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumWindowsProc f, IntPtr p);
    [DllImport("user32.dll")] static extern bool EnumDisplayMonitors(IntPtr dc, IntPtr clip, EnumMonitorsProc f, IntPtr p);
    [DllImport("user32.dll")] static extern bool GetMonitorInfoW(IntPtr m, ref MONITORINFO info);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern int GetWindowLongW(IntPtr h, int index);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassNameW(IntPtr h, StringBuilder name, int size);
    [DllImport("user32.dll")] static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out RECT r, int size);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int attr, out int v, int size);
    static int originX, originY;

    // Godotと同じ物理ピクセル座標で受け渡すため、モニターごとのDPI対応にします。
    public static void Init() {
        try { SetThreadDpiAwarenessContext(new IntPtr(-4)); } catch (Exception) {}
        bool first = true;
        EnumDisplayMonitors(IntPtr.Zero, IntPtr.Zero, (m, dc, r, p) => {
            MONITORINFO info = new MONITORINFO();
            info.Size = Marshal.SizeOf(typeof(MONITORINFO));
            if (GetMonitorInfoW(m, ref info)) {
                if (first || info.Monitor.L < originX) originX = info.Monitor.L;
                if (first || info.Monitor.T < originY) originY = info.Monitor.T;
                first = false;
            }
            return true;
        }, IntPtr.Zero);
    }

    // 影を除いた見た目どおりの枠を返します。
    static bool Bounds(IntPtr h, out RECT r) {
        if (DwmGetWindowAttribute(h, 9, out r, 16) == 0 && r.R > r.L && r.B > r.T) return true;
        return GetWindowRect(h, out r);
    }

    static bool Cloaked(IntPtr h) {
        int value;
        return DwmGetWindowAttribute(h, 14, out value, 4) == 0 && value != 0;
    }

    static string Format(string head, RECT r) {
        return head + " " + (r.L - originX) + " " + (r.T - originY) + " " + (r.R - originX) + " " + (r.B - originY);
    }

    // 指定点を含む最前面のトップレベルウィンドウを探します。デスクトップとタスクバーは対象外です。
    public static string Pick(int x, int y, long self) {
        x += originX;
        y += originY;
        string found = "NONE";
        EnumWindows((h, p) => {
            if (h.ToInt64() == self || !IsWindowVisible(h) || IsIconic(h) || Cloaked(h)) return true;
            if ((GetWindowLongW(h, -20) & 0x20) != 0) return true;  // クリック透過のオーバーレイです。
            RECT r;
            if (!Bounds(h, out r) || x < r.L || x >= r.R || y < r.T || y >= r.B) return true;
            StringBuilder name = new StringBuilder(64);
            GetClassNameW(h, name, 64);
            string cls = name.ToString();
            if (cls != "Progman" && cls != "WorkerW" && cls != "Shell_TrayWnd" && cls != "Shell_SecondaryTrayWnd") {
                found = Format("WIN " + h.ToInt64(), r);
            }
            return false;
        }, IntPtr.Zero);
        return found;
    }

    public static string Query(long value) {
        IntPtr h = new IntPtr(value);
        if (!IsWindow(h)) return "GONE";
        if (IsIconic(h)) return "MIN";
        RECT r;
        if (!Bounds(h, out r)) return "GONE";
        return Format("RECT", r);
    }
}
'@
[TurnTVWindows]::Init()
[Console]::Out.WriteLine('READY')
[Console]::Out.Flush()
while ($true) {
    $line = [Console]::In.ReadLine()
    if ($line -eq $null -or $line -eq 'EXIT') { break }
    $parts = $line.Split(' ')
    try {
        if ($parts[0] -eq 'PICK') { $reply = [TurnTVWindows]::Pick([int]$parts[1], [int]$parts[2], [long]$parts[3]) }
        elseif ($parts[0] -eq 'RECT') { $reply = [TurnTVWindows]::Query([long]$parts[1]) }
        else { $reply = 'ERR' }
    } catch { $reply = 'ERR' }
    [Console]::Out.WriteLine($reply)
    [Console]::Out.Flush()
}
"""

var _pid: int = -1
var _io: FileAccess = null
var _thread: Thread = null
var _mutex: Mutex = Mutex.new()
# 以下はワーカースレッドと共有するため、必ず _mutex を取ってから読み書きします。
var _running: bool = false
var _pick_request: String = ""   # 未処理の PICK 引数です（空なら要求なし）。
var _pick_reply: String = ""     # PICK の応答です（空なら未着）。
var _pick_wanted: String = ""    # 最新の PICK 引数です。これと違う引数への応答は古いので捨てます。
var _pick_serial: int = 0        # 同じ点を続けて問い合わせても区別するための番号です。
var _tracked_hwnd: int = 0       # 位置を問い合わせ中のウィンドウです（0なら停止）。
var _state: String = ""          # 最後の RECT 応答の種類です（"RECT" / "MIN" / "GONE"）。
var _rect: Rect2i = Rect2i()     # 最後に取得したウィンドウ枠です。
var _seq: int = 0                # 応答を受け取るたびに増える番号です。


# 補助プロセスを起動します。Windows以外や起動失敗時は false を返し、追従は無効のままです。
func start() -> bool:
    if OS.get_name() != "Windows":
        return false
    var encoded: String = Marshalls.raw_to_base64(HELPER_SCRIPT.to_utf16_buffer())
    var info: Dictionary = OS.execute_with_pipe("powershell.exe", [
        "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass",
        "-WindowStyle", "Hidden", "-EncodedCommand", encoded])
    if info.is_empty():
        push_warning("TurnTV: ウィンドウ追従の補助プロセスを起動できませんでした。")
        return false
    _pid = int(info["pid"])
    _io = info["stdio"]
    _running = true
    _thread = Thread.new()
    _thread.start(_worker)
    return true


# 補助プロセスを終了します。ワーカースレッドの読み取り待ちも解除されます。
func stop() -> void:
    _mutex.lock()
    var was_running: bool = _running
    _running = false
    _mutex.unlock()
    if not was_running:
        return
    if _pid > 0:
        OS.kill(_pid)
        _pid = -1
    if _thread != null:
        _thread.wait_to_finish()
        _thread = null


# 指定点（Godotのデスクトップ座標）の下にあるウィンドウを探すよう依頼します。
# 結果は take_pick_result() で受け取ります。
func request_pick(point: Vector2i, self_hwnd: int) -> void:
    _mutex.lock()
    _pick_serial += 1
    _pick_request = "%d %d %d %d" % [point.x, point.y, self_hwnd, _pick_serial]
    _pick_wanted = _pick_request
    _pick_reply = ""
    _mutex.unlock()


# PICK の結果を返します。未着なら null、見つからなければ空の辞書、
# 見つかれば {"hwnd": int, "rect": Rect2i} です。
func take_pick_result():
    _mutex.lock()
    var reply: String = _pick_reply
    if reply != "":
        _pick_reply = ""
    _mutex.unlock()
    if reply == "":
        return null
    var parts: PackedStringArray = reply.split(" ")
    if parts.size() != 6 or parts[0] != "WIN":
        return {}
    return {"hwnd": int(parts[1]), "rect": _parse_rect(parts, 2)}


# 位置を問い合わせるウィンドウを設定します（0で停止）。
func track(hwnd: int) -> void:
    _mutex.lock()
    _tracked_hwnd = hwnd
    _state = ""
    _mutex.unlock()


# 最新の問い合わせ結果を返します: {"seq": int, "state": String, "rect": Rect2i}
func latest() -> Dictionary:
    _mutex.lock()
    var result: Dictionary = {"seq": _seq, "state": _state, "rect": _rect}
    _mutex.unlock()
    return result


func _parse_rect(parts: PackedStringArray, first: int) -> Rect2i:
    var left: int = int(parts[first])
    var top: int = int(parts[first + 1])
    return Rect2i(left, top, int(parts[first + 2]) - left, int(parts[first + 3]) - top)


# 1行送って1行受け取ります。補助プロセスが終了していれば空文字を返します。
func _ask(command: String) -> String:
    _io.store_line(command)
    _io.flush()
    var reply: String = _io.get_line().strip_edges()
    if _io.get_error() != OK and reply == "":
        return ""
    return reply


func _worker() -> void:
    # 起動直後はC#のコンパイルに1秒ほどかかります。READYが来なければ追従なしで終わります。
    if _io.get_line().strip_edges() != "READY":
        return
    while true:
        _mutex.lock()
        var running: bool = _running
        var pick: String = _pick_request
        _pick_request = ""
        var hwnd: int = _tracked_hwnd
        _mutex.unlock()
        if not running:
            return
        if pick != "":
            var reply: String = _ask("PICK " + pick)
            if reply == "":
                return
            _mutex.lock()
            if pick == _pick_wanted:
                _pick_reply = reply if reply.begins_with("WIN") else "NONE"
            _mutex.unlock()
        elif hwnd != 0:
            var reply: String = _ask("RECT %d" % hwnd)
            if reply == "":
                return
            var parts: PackedStringArray = reply.split(" ")
            _mutex.lock()
            # 問い合わせ中に追従先が変わっていたら、古い応答は捨てます。
            if _tracked_hwnd == hwnd:
                if parts.size() == 5 and parts[0] == "RECT":
                    _state = "RECT"
                    _rect = _parse_rect(parts, 1)
                elif parts[0] == "MIN" or parts[0] == "GONE":
                    _state = parts[0]
                _seq += 1
            _mutex.unlock()
        OS.delay_msec(POLL_MSEC)
