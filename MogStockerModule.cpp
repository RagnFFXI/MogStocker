// MogStockerModule.cpp - the entire native side of Mog Stocker's nui window.
//
// Everything else (the hook, the renderer, the shared texture cache, the Lua API) comes from the nui
// library compiled in beside this file (plugin/nui). Build it with build.bat or build.sh; the result
// is one self-contained 32-bit DLL, libs/_mogstocker.dll, which mogstocker_nui.lua loads.
#include <windows.h>

#include "host.hpp"

namespace {
// "name" is the client name nui reports in status() (15 characters at most); "version" is what
// nui.version() returns.
nui::HostConfig const kConfig {"mogstocker", "1.0.0"};
}  // namespace

BOOL WINAPI DllMain(HINSTANCE, DWORD reason, LPVOID) {
    // host_detach() touches no Direct3D, takes no lock and waits on nothing, so it is safe here.
    if (reason == DLL_PROCESS_DETACH) nui::host_detach();
    return TRUE;
}

extern "C" __declspec(dllexport) int __cdecl luaopen__mogstocker(lua_State* L) {
    return nui::host_open(L, kConfig);
}
