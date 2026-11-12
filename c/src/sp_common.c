/* What every backend shares. */
#include "subprocess_shim.h"

int sp_abi_version(void) {
    return SP_ABI_VERSION;
}
