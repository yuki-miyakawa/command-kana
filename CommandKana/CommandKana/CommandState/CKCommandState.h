#ifndef CKCommandState_h
#define CKCommandState_h

typedef struct CKCommandState {
    int reserved;
} CKCommandState;

void CKCommandStateInit(CKCommandState *state);

#endif /* CKCommandState_h */

