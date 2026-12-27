import Foundation
import Testing
@testable import Local_MLX

struct CrashGuardTests {
    @Test("Repository file sizes too large to add or convert stop at the largest value")
    func oversizedSizesDoNotOverflow() {
        #expect(ModelCenterCatalogPolicy.saturatingSum(.max, 1) == .max)
        #expect(ModelCenterCatalogPolicy.saturatingBytes(Double(Int64.max) * 4) == .max)
        #expect(ModelCenterCatalogPolicy.saturatingBytes(.nan) == 0)
        #expect(ModelCenterCatalogPolicy.estimatedRequiredRAMBytes(weightBytes: .max) == .max)
    }

    @Test("A Mac or device with a graphics processor can load models")
    func hostHasMetalDevice() {
        #expect(MLXDeviceGate.hasMetalDevice)
    }
}
