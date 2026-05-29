#include "CKCommandState.h"

void CKCommandStateInit(CKCommandState *state)
{
    if (state == 0) {
        return;
    }

    state->reserved = 0;
}

