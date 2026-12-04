/* What every backend shares. */
#include "subprocess_shim.h"

int spx_abi_version(void) {
    return SPX_ABI_VERSION;
}
