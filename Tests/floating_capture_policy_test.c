// SPDX-License-Identifier: Apache-2.0
#include "MWFloatingCapturePolicy.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    for(unsigned mask=0;mask<64;mask++) {
        bool enabled=mask&1,captured=mask&2,window=mask&4,windowProtected=mask&8,root=mask&16,rootProtected=mask&32;
        bool hidden=MWFloatingCaptureShouldHide(enabled,captured,window,windowProtected,root,rootProtected);
        assert(hidden==(enabled && captured && !(window && windowProtected && root && rootProtected)));
        for(unsigned conditions=0;conditions<8;conditions++) {
            bool ready=conditions&1,locked=conditions&2,input=conditions&4;
            assert(MWFloatingCanShow(ready,locked,input,hidden)==(ready && !locked && !input && !hidden));
        }
    }
    // An unavailable screenshot mask doesn't permanently hide a usable
    // workspace, and disabling protection never unlocks a locked device.
    assert(!MWFloatingCaptureShouldHide(true,false,true,false,true,false));
    assert(!MWFloatingCanShow(true,true,false,false));
    assert(MWFloatingCanShow(true,false,false,false));
    assert(MWFloatingShouldMakeKey(true,false,true)); // Visible staging still needs key status on readiness.
    assert(!MWFloatingShouldMakeKey(false,false,true));
    assert(!MWFloatingShouldMakeKey(true,false,false)); // Refresh must not steal focus.
    assert(MWFloatingShouldMakeKey(true,true,false));
    puts("PASS: floating capture fallback, switch-off, root/window capability, lock/search/startup visibility");
}
