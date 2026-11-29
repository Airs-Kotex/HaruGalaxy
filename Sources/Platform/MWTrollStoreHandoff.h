// SPDX-License-Identifier: Apache-2.0
#import <Foundation/Foundation.h>

// Requires a UIDocumentInteractionController for an already verified local
// update. YES means the transfer method was invoked, not installation success.
FOUNDATION_EXPORT BOOL MWSendUpdateDocumentToTrollStore(id document,NSError **error);

// Same production path with an injectable LaunchServices class for native tests.
FOUNDATION_EXPORT BOOL MWSendUpdateDocumentToTrollStoreUsingProxyClass(id document,Class proxyClass,NSError **error);
