#include <windows.h>
#include <shobjidl.h>
#include <string>

// Read the stored path only. Do not run the target, use its arguments,
// or ask the shell to search for a missing file.
std::wstring shortcut_target(const wchar_t *filename) {
    const HRESULT init = CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);
    if (FAILED(init) && init != RPC_E_CHANGED_MODE) return {};
    std::wstring target;
    IShellLinkW *link = nullptr;
    if (SUCCEEDED(CoCreateInstance(CLSID_ShellLink, nullptr, CLSCTX_INPROC_SERVER,
                                   IID_PPV_ARGS(&link)))) {
        IPersistFile *file = nullptr;
        if (SUCCEEDED(link->QueryInterface(IID_PPV_ARGS(&file)))) {
            wchar_t path[32768] = {};
            if (SUCCEEDED(file->Load(filename, STGM_READ)) &&
                    link->GetPath(path, 32768, nullptr, 0) == S_OK) {
                target = path;
            }
            file->Release();
        }
        link->Release();
    }
    if (SUCCEEDED(init)) CoUninitialize();
    return target;
}
