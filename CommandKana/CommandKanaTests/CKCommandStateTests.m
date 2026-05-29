#import <XCTest/XCTest.h>

#import "CKCommandState.h"

@interface CKCommandStateTests : XCTestCase

@end

@implementation CKCommandStateTests

- (void)testInitClearsReservedState
{
    CKCommandState state = { .reserved = 1 };

    CKCommandStateInit(&state);

    XCTAssertEqual(state.reserved, 0);
}

@end

