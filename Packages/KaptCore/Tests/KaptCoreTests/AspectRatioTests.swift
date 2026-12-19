import Testing
@testable import KaptCore

@Suite struct AspectRatioTests {
    @Test(arguments: [
        (649.0, 360.0, 9, 5), (1920, 1080, 16, 9), (1080, 1920, 9, 16),
        (1000, 1000, 1, 1), (1440, 900, 8, 5),
    ])
    func nearestNormal(w: Double, h: Double, rw: Int, rh: Int) {
        #expect(AspectRatio.nearestNormal(width: w, height: h) == AspectRatio(width: rw, height: rh))
    }

    @Test func degenerateSizesDoNotCrash() {
        #expect(AspectRatio.nearestNormal(width: 0, height: 10) == AspectRatio(width: 1, height: 1))
        #expect(AspectRatio.nearestNormal(width: 10, height: 0) == AspectRatio(width: 1, height: 1))
    }

    @Test func presetsMatchKapOrder() {
        #expect(AspectRatio.presets.map(\.label) == ["16:9", "5:4", "5:3", "4:3", "3:2", "1:1"])
        #expect(AspectRatio.defaultRatio.label == "4:3")
        #expect(AspectRatio(width: 4, height: 3).isPreset)
        #expect(!AspectRatio(width: 8, height: 5).isPreset)
        #expect(AspectRatio(width: 16, height: 9).swapped == AspectRatio(width: 9, height: 16))
    }
}

@Suite struct ArithmeticInputTests {
    @Test(arguments: [
        ("1280", 1280.0), (" 1280/2 ", 640), ("2*(300+20)", 640), ("1.5*100", 150), ("-5", -5),
    ])
    func evaluates(text: String, value: Double) {
        #expect(ArithmeticInput.evaluate(text) == value)
    }

    @Test(arguments: ["", "abc", "1280/0", "3+", "(1", "1)", "1..2"])
    func rejects(text: String) {
        #expect(ArithmeticInput.evaluate(text) == nil)
    }
}
