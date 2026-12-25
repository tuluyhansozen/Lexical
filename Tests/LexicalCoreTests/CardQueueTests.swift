import Testing
@testable import LexicalCore

struct CardQueueTests {
    @Test func aForgottenWordComesBackAtTheEnd() {
        var queue = CardQueue([.test(id: 1), .test(id: 2)])
        queue.repeatCurrentLater()
        #expect(queue.current?.id == 2)
        #expect(queue.finishedCount == 0)
        queue.finishCurrent()
        #expect(queue.current?.id == 1)
        queue.finishCurrent()
        #expect(queue.current == nil)
        #expect(queue.finishedCount == 2)
    }
}
