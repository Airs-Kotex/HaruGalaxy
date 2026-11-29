// SPDX-License-Identifier: Apache-2.0
#pragma once
#include <stdbool.h>
bool MWFloatingCaptureShouldHide(bool enabled,bool captured,bool windowPresent,bool windowProtected,bool rootPresent,bool rootProtected);
bool MWFloatingCanShow(bool ready,bool locked,bool inputSuspended,bool captureSuppressed);
bool MWFloatingShouldMakeKey(bool visible,bool wasHidden,bool startupCompleted);
