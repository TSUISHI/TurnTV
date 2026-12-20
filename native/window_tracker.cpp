#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/vector2i.hpp>
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <dwmapi.h>

using namespace godot;

class TurnTVWindowTracker : public RefCounted {
    GDCLASS(TurnTVWindowTracker, RefCounted)

    HWND window = nullptr;
    DWORD owner = 0;
    DWORD thread = 0;
    Vector2i last;

    // Godot uses the virtual desktop's top-left pixel as (0, 0).
    static Vector2i desktop_origin() {
        return Vector2i(GetSystemMetrics(SM_XVIRTUALSCREEN), GetSystemMetrics(SM_YVIRTUALSCREEN));
    }

    static bool bounds(HWND hwnd, RECT &r) {
        if (SUCCEEDED(DwmGetWindowAttribute(hwnd, DWMWA_EXTENDED_FRAME_BOUNDS, &r, sizeof(r)))
                && r.right > r.left && r.bottom > r.top) return true;
        return GetWindowRect(hwnd, &r) != FALSE;
    }

    struct Selection {
        POINT point;
        HWND self;
        HWND match = nullptr;
        RECT rect = {};
    };

    static BOOL CALLBACK visit(HWND hwnd, LPARAM data) {
        auto &s = *reinterpret_cast<Selection *>(data);
        if (hwnd == s.self || !IsWindowVisible(hwnd) || IsIconic(hwnd)
                || (GetWindowLongW(hwnd, GWL_EXSTYLE) & WS_EX_TRANSPARENT)) return TRUE;
        RECT r;
        if (!bounds(hwnd, r) || !PtInRect(&r, s.point)) return TRUE;
        DWORD cloaked = 0;
        if (SUCCEEDED(DwmGetWindowAttribute(hwnd, DWMWA_CLOAKED, &cloaked, sizeof(cloaked))) && cloaked)
            return TRUE;
        wchar_t name[128] = {};
        GetClassNameW(hwnd, name, 128);
        if (wcscmp(name, L"Progman") && wcscmp(name, L"WorkerW") &&
                wcscmp(name, L"Shell_TrayWnd") && wcscmp(name, L"Shell_SecondaryTrayWnd")) {
            s.match = hwnd;
            s.rect = r;
        }
        return FALSE; // Never pick a window behind the desktop or taskbar.
    }

protected:
    static void _bind_methods() {
        ClassDB::bind_method(D_METHOD("pick", "point", "self_hwnd"), &TurnTVWindowTracker::pick);
        ClassDB::bind_method(D_METHOD("position"), &TurnTVWindowTracker::position);
    }

public:
    Variant pick(Vector2i point, int64_t self_hwnd) {
        const Vector2i origin = desktop_origin();
        point += origin;
        Selection selection{{point.x, point.y}, reinterpret_cast<HWND>(self_hwnd)};
        EnumWindows(visit, reinterpret_cast<LPARAM>(&selection));
        window = selection.match;
        if (!window) return Variant();
        thread = GetWindowThreadProcessId(window, &owner);
        if (!thread) return Variant();
        last = Vector2i(selection.rect.left, selection.rect.top) - origin;
        return last;
    }

    Variant position() {
        DWORD pid = 0;
        if (!window || GetWindowThreadProcessId(window, &pid) != thread || pid != owner)
            return Variant();
        if (!IsIconic(window)) {
            RECT r;
            if (!bounds(window, r)) return Variant();
            last = Vector2i(r.left, r.top) - desktop_origin();
        }
        return last;
    }
};

extern "C" GDExtensionBool GDE_EXPORT turntv_tracker_init(GDExtensionInterfaceGetProcAddress get_proc,
        GDExtensionClassLibraryPtr library, GDExtensionInitialization *init) {
    GDExtensionBinding::InitObject binding(get_proc, library, init);
    binding.register_initializer([](ModuleInitializationLevel level) {
        if (level == MODULE_INITIALIZATION_LEVEL_SCENE) GDREGISTER_CLASS(TurnTVWindowTracker);
    });
    binding.register_terminator([](ModuleInitializationLevel) {});
    binding.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
    return binding.init();
}
