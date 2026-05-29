#ifndef CKCommandState_h
#define CKCommandState_h

#include <stdbool.h>
#include <stdint.h>

enum {
    CKCommandStateLeftCommandKeyCode = 55,
    CKCommandStateRightCommandKeyCode = 54
};

typedef enum CKCommandAction {
    CKCommandActionNone = 0,
    CKCommandActionEisu,
    CKCommandActionKana
} CKCommandAction;

typedef enum CKCommandEventType {
    CKCommandEventTypeCommandDown = 0,
    CKCommandEventTypeCommandUp,
    CKCommandEventTypeKeyDown,
    CKCommandEventTypeKeyUp,
    CKCommandEventTypeOtherModifierDown,
    CKCommandEventTypeOtherModifierUp
} CKCommandEventType;

typedef struct CKCommandKeyState {
    bool isDown;
    bool candidate;
    bool canceled;
    uint64_t downMachTime;
    uint64_t lastEventMachTime;
} CKCommandKeyState;

typedef struct CKCommandState {
    CKCommandKeyState left;
    CKCommandKeyState right;
    bool anyNonCommandModifierDuringCandidate;
    bool anyNonModifierKeyDuringCandidate;
    bool simultaneousCommandSession;
} CKCommandState;

void CKCommandStateInit(CKCommandState *state);
CKCommandAction CKCommandStateHandleEvent(CKCommandState *state,
                                          CKCommandEventType type,
                                          uint16_t keyCode,
                                          uint64_t machTime);

#endif /* CKCommandState_h */
