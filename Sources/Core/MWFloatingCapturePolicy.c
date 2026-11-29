// SPDX-License-Identifier: Apache-2.0
#include "MWFloatingCapturePolicy.h"
bool MWFloatingCaptureShouldHide(bool enabled,bool captured,bool windowPresent,bool windowProtected,bool rootPresent,bool rootProtected) {
    return enabled && captured && !(windowPresent && windowProtected && rootPresent && rootProtected);
}
bool MWFloatingCanShow(bool ready,bool locked,bool inputSuspended,bool captureSuppressed) {
    return ready && !locked && !inputSuspended && !captureSuppressed;
}
bool MWFloatingShouldMakeKey(bool visible,bool wasHidden,bool startupCompleted) {
    return visible && (wasHidden || startupCompleted);
}
