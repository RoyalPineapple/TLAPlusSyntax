//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2024 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
// Adapted for TLAPlusSyntax from swift-syntax 604.0.0.
//
//===----------------------------------------------------------------------===//

#ifndef TLAPLUSSYNTAX_PLATFORMMUTEX_H
#define TLAPLUSSYNTAX_PLATFORMMUTEX_H

#include "_bridging.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct PlatformMutex {
  void *opaque;
} PlatformMutex;

SWIFT_NAME_S("PlatformMutex.create()")
PlatformMutex tlaplussyntax_platform_mutex_create(void);

SWIFT_NAME_S("PlatformMutex.lock(self:)")
void tlaplussyntax_platform_mutex_lock(PlatformMutex m);

SWIFT_NAME_S("PlatformMutex.unlock(self:)")
void tlaplussyntax_platform_mutex_unlock(PlatformMutex m);

SWIFT_NAME_S("PlatformMutex.destroy(self:)")
void tlaplussyntax_platform_mutex_destroy(PlatformMutex m);

#ifdef __cplusplus
}
#endif

#endif // TLAPLUSSYNTAX_PLATFORMMUTEX_H
