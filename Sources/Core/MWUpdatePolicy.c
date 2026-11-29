// SPDX-License-Identifier: Apache-2.0
#include "MWUpdatePolicy.h"
#include <stdint.h>
#include <string.h>
static bool parse(const char *text,uint32_t parts[4]) {
    if(!text || !*text) return false;
    unsigned part=0,digits=0;
    for(const char *p=text;;p++) {
        if(*p>='0' && *p<='9') {
            unsigned digit=(unsigned)(*p-'0');
            if(parts[part]>(UINT32_MAX-digit)/10) return false;
            parts[part]=parts[part]*10+digit; digits++;
        } else if(*p=='.') {
            if(!digits || part==3) return false;
            part++; digits=0;
        } else return *p=='\0' && digits>0;
    }
}
int MWCompareVersions(const char *left,const char *right) {
    uint32_t a[4]={0},b[4]={0};
    if(!parse(left,a) || !parse(right,b)) return MWVersionInvalid;
    for(unsigned i=0;i<4;i++) if(a[i]!=b[i]) return a[i]>b[i] ? 1 : -1;
    return 0;
}
bool MWValidSHA256(const char *hex) {
    if(!hex || strlen(hex)!=64) return false;
    for(unsigned i=0;i<64;i++) if(!((hex[i]>='0' && hex[i]<='9') || (hex[i]>='a' && hex[i]<='f') || (hex[i]>='A' && hex[i]<='F'))) return false;
    return true;
}
