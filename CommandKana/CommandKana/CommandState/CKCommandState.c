#include "CKCommandState.h"

static bool CKCommandStateIsCommandKeyCode(uint16_t keyCode)
{
    return keyCode == CKCommandStateLeftCommandKeyCode ||
        keyCode == CKCommandStateRightCommandKeyCode;
}

static CKCommandKeyState *CKCommandStateKeyStateForKeyCode(CKCommandState *state, uint16_t keyCode)
{
    if (keyCode == CKCommandStateLeftCommandKeyCode) {
        return &state->left;
    }

    if (keyCode == CKCommandStateRightCommandKeyCode) {
        return &state->right;
    }

    return 0;
}

static CKCommandKeyState *CKCommandStateOtherKeyStateForKeyCode(CKCommandState *state, uint16_t keyCode)
{
    if (keyCode == CKCommandStateLeftCommandKeyCode) {
        return &state->right;
    }

    if (keyCode == CKCommandStateRightCommandKeyCode) {
        return &state->left;
    }

    return 0;
}

static bool CKCommandStateHasActiveCandidate(const CKCommandState *state)
{
    return state->left.candidate || state->right.candidate;
}

static bool CKCommandStateHasCommandDown(const CKCommandState *state)
{
    return state->left.isDown || state->right.isDown;
}

static void CKCommandStateCancelCandidates(CKCommandState *state)
{
    if (state->left.candidate) {
        state->left.canceled = true;
    }

    if (state->right.candidate) {
        state->right.canceled = true;
    }
}

static void CKCommandStateResetKeyState(CKCommandKeyState *keyState)
{
    keyState->isDown = false;
    keyState->candidate = false;
    keyState->canceled = false;
    keyState->downMachTime = 0;
    keyState->lastEventMachTime = 0;
}

static void CKCommandStateResetSessionIfIdle(CKCommandState *state)
{
    if (CKCommandStateHasCommandDown(state)) {
        return;
    }

    state->anyNonCommandModifierDuringCandidate = false;
    state->anyNonModifierKeyDuringCandidate = false;
    state->simultaneousCommandSession = false;
}

static CKCommandAction CKCommandStateHandleCommandDown(CKCommandState *state,
                                                       uint16_t keyCode,
                                                       uint64_t machTime)
{
    CKCommandKeyState *keyState = CKCommandStateKeyStateForKeyCode(state, keyCode);
    CKCommandKeyState *otherKeyState = CKCommandStateOtherKeyStateForKeyCode(state, keyCode);

    if (keyState == 0) {
        return CKCommandActionNone;
    }

    if (keyState->isDown) {
        keyState->lastEventMachTime = machTime;
        return CKCommandActionNone;
    }

    keyState->isDown = true;
    keyState->candidate = true;
    keyState->canceled = state->simultaneousCommandSession;
    keyState->downMachTime = machTime;
    keyState->lastEventMachTime = machTime;

    if (otherKeyState != 0 && otherKeyState->isDown) {
        state->simultaneousCommandSession = true;
        CKCommandStateCancelCandidates(state);
    }

    return CKCommandActionNone;
}

static CKCommandAction CKCommandStateHandleCommandUp(CKCommandState *state,
                                                     uint16_t keyCode,
                                                     uint64_t machTime)
{
    CKCommandKeyState *keyState = CKCommandStateKeyStateForKeyCode(state, keyCode);
    CKCommandAction action = CKCommandActionNone;

    if (keyState == 0 || !keyState->isDown) {
        CKCommandStateResetSessionIfIdle(state);
        return CKCommandActionNone;
    }

    keyState->lastEventMachTime = machTime;

    if (keyState->candidate &&
        !keyState->canceled &&
        !state->simultaneousCommandSession) {
        action = keyCode == CKCommandStateLeftCommandKeyCode
            ? CKCommandActionEisu
            : CKCommandActionKana;
    }

    CKCommandStateResetKeyState(keyState);
    CKCommandStateResetSessionIfIdle(state);

    return action;
}

void CKCommandStateInit(CKCommandState *state)
{
    if (state == 0) {
        return;
    }

    CKCommandStateResetKeyState(&state->left);
    CKCommandStateResetKeyState(&state->right);
    state->anyNonCommandModifierDuringCandidate = false;
    state->anyNonModifierKeyDuringCandidate = false;
    state->simultaneousCommandSession = false;
}

CKCommandAction CKCommandStateHandleEvent(CKCommandState *state,
                                          CKCommandEventType type,
                                          uint16_t keyCode,
                                          uint64_t machTime)
{
    if (state == 0) {
        return CKCommandActionNone;
    }

    switch (type) {
        case CKCommandEventTypeCommandDown:
            return CKCommandStateHandleCommandDown(state, keyCode, machTime);

        case CKCommandEventTypeCommandUp:
            return CKCommandStateHandleCommandUp(state, keyCode, machTime);

        case CKCommandEventTypeKeyDown:
            if (!CKCommandStateIsCommandKeyCode(keyCode) &&
                CKCommandStateHasActiveCandidate(state)) {
                state->anyNonModifierKeyDuringCandidate = true;
                CKCommandStateCancelCandidates(state);
            }
            return CKCommandActionNone;

        case CKCommandEventTypeOtherModifierDown:
        case CKCommandEventTypeOtherModifierUp:
            if (CKCommandStateHasActiveCandidate(state)) {
                state->anyNonCommandModifierDuringCandidate = true;
                CKCommandStateCancelCandidates(state);
            }
            return CKCommandActionNone;

        case CKCommandEventTypeKeyUp:
            return CKCommandActionNone;
    }

    return CKCommandActionNone;
}
