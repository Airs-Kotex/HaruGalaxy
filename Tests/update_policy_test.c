// SPDX-License-Identifier: Apache-2.0
#include "MWUpdatePolicy.h"
#include <assert.h>
#include <stdio.h>
int main(void) {
    assert(MWCompareVersions("0.3.20","0.3.19")==1);
    assert(MWCompareVersions("0.3.9","0.3.20")==-1);
    assert(MWCompareVersions("1.0.0","0.99.999")==1);
    assert(MWCompareVersions("0.3.20","0.3.20")==0);
    assert(MWCompareVersions("0.3.20.0","0.3.20")==0);
    const char *bad[]={"","v0.3.20","0.3.21-beta","0..3","-1.2","0.3.20/../../other","99999999999999999999999","1.2.3.4.5","1.","1.a"};
    for(unsigned i=0;i<sizeof(bad)/sizeof(*bad);i++) assert(MWCompareVersions(bad[i],"0.3.20")==MWVersionInvalid);
    assert(MWCompareVersions(NULL,"1")==MWVersionInvalid);
    assert(MWValidSHA256("0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"));
    assert(!MWValidSHA256("abc"));
    assert(!MWValidSHA256("g123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"));
    puts("PASS: numeric stable version ordering, downgrade prevention, malformed versions and SHA256 format");
}
