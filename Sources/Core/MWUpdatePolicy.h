// SPDX-License-Identifier: Apache-2.0
#pragma once
#include <stdbool.h>
#define MWVersionInvalid 2
// Numeric stable versions only, up to four components. No lexical ordering.
int MWCompareVersions(const char *left,const char *right);
bool MWValidSHA256(const char *hex);
