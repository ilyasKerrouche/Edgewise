import Testing
@testable import TrackpadCore

private func run(_ frames: [([Touch], Double)], resting: Set<Int> = [],
                 speed: SlideSpeed = .normal) -> [GestureEvent] {
    var engine = GestureEngine()
    engine.speed = speed
    engine.begin(restingTouches: resting)
    return frames.flatMap { engine.process($0.0, time: $0.1) }
}

private func slideTotal(_ events: [GestureEvent]) -> Double {
    events.reduce(0) { if case .slide(_, let d) = $1 { return $0 + d } else { return $0 } }
}

@Suite struct ZoneTests {
    @Test func edgesMapToZones() {
        #expect(ZoneLayout.zone(x: 0.05, y: 0.5) == .brightness)
        #expect(ZoneLayout.zone(x: 0.95, y: 0.5) == .volume)
        #expect(ZoneLayout.zone(x: 0.5, y: 0.05) == .seek)
        #expect(ZoneLayout.zone(x: 0.5, y: 0.5) == nil)
    }

    @Test func topEdgeSplitsIntoButtons() {
        #expect(ZoneLayout.zone(x: 0, y: 1) == .button(0))
        #expect(ZoneLayout.zone(x: 0.5, y: 0.95) == .button(2))
        #expect(ZoneLayout.zone(x: 1, y: 1) == .button(4))
    }
}

@Suite struct GestureTests {
    @Test func quickTouchOnButtonIsTap() {
        let events = run([([Touch(id: 1, x: 0.1, y: 0.95)], 0), ([], 0.1)])
        #expect(events == [.began(.button(0)), .tap(0), .ended])
    }

    @Test func longOrMovingTouchIsNotTap() {
        #expect(run([([Touch(id: 1, x: 0.1, y: 0.95)], 0), ([], 1)]) == [.began(.button(0)), .ended])
        #expect(run([([Touch(id: 1, x: 0.1, y: 0.95)], 0), ([Touch(id: 1, x: 0.3, y: 0.95)], 0.1), ([], 0.2)])
                == [.began(.button(0)), .ended])
    }

    @Test func restingFingerDoesNotTap() {
        #expect(run([([Touch(id: 1, x: 0.1, y: 0.95)], 0), ([], 0.1)], resting: [1])
                == [.began(.button(0)), .ended])
    }

    @Test func slidingUpRaisesAndDownLowers() {
        func total(to y: Double) -> Double {
            slideTotal(run([([Touch(id: 1, x: 0.95, y: 0.5)], 0),
                            ([Touch(id: 1, x: 0.95, y: 0.5 + (y - 0.5) / 4)], 0.1),
                            ([Touch(id: 1, x: 0.95, y: y)], 0.2)]))
        }
        #expect(total(to: 0.7) > 0.1)
        #expect(total(to: 0.3) < -0.1)
    }

    @Test func speedScalesSlides() {
        func total(_ speed: SlideSpeed) -> Double {
            slideTotal(run([([Touch(id: 1, x: 0.95, y: 0.4)], 0), ([Touch(id: 1, x: 0.95, y: 0.45)], 0.1),
                            ([Touch(id: 1, x: 0.95, y: 0.6)], 0.2)], speed: speed))
        }
        #expect(abs(total(.slow) - total(.normal) / 2) < 1e-9)
        #expect(abs(total(.fast) - total(.normal) * 2) < 1e-9)
    }

    /// Total change for the same distance, sliding for `duration` seconds at 60 frames per second.
    private func slide(distance: Double, duration: Double) -> Double {
        let count = Int(duration * 60)
        return slideTotal(run((0...count).map {
            let progress = Double($0) / Double(count)
            return ([Touch(id: 1, x: 0.95, y: 0.3 + distance * progress)], duration * progress)
        }))
    }

    @Test func slowSlidesArePreciseAndQuickOnesGoFar() {
        let slow = slide(distance: 0.2, duration: 2)
        let medium = slide(distance: 0.2, duration: 1.0 / 3)
        let quick = slide(distance: 0.2, duration: 0.1)
        #expect(slow > 0.05 && slow < 0.09)
        #expect(medium > slow * 3)
        #expect(quick > medium * 1.3)
    }

    @Test func accelerationNeverJumps() {
        var previous = SlideAcceleration.factor(speed: 0)
        for step in 1...300 {
            let factor = SlideAcceleration.factor(speed: Double(step) / 100)
            #expect(factor >= previous && factor - previous < 0.02)
            previous = factor
        }
    }

    @Test func slowingDownBecomesPreciseAgain() {
        var engine = GestureEngine()
        engine.begin()
        var y = 0.3, time = 0.0, last = 0.0
        for frame in 0..<60 {
            y += frame < 10 ? 0.03 : 0.001
            time += 1.0 / 60
            let change = slideTotal(engine.process([Touch(id: 1, x: 0.95, y: y)], time: time))
            if change > 0 { last = change }
        }
        #expect(last < 0.0005)
    }

    @Test func speedScalesSeekSteps() {
        func steps(_ speed: SlideSpeed) -> Int {
            run([([Touch(id: 1, x: 0.3, y: 0.05)], 0), ([Touch(id: 1, x: 0.59, y: 0.05)], 0.1)], speed: speed)
                .filter { $0 == .seek(1) }.count
        }
        #expect(steps(.slow) == 2)
        #expect(steps(.normal) == 4)
        #expect(steps(.fast) == 8)
    }

    @Test func tinyJitterDoesNotSlide() {
        #expect(run([([Touch(id: 1, x: 0.95, y: 0.5)], 0), ([Touch(id: 1, x: 0.95, y: 0.51)], 0.1)])
                == [.began(.volume)])
    }

    @Test func seekEmitsStepsInBothDirections() {
        let events = run([([Touch(id: 1, x: 0.5, y: 0.05)], 0),
                          ([Touch(id: 1, x: 0.65, y: 0.05)], 0.1),
                          ([Touch(id: 1, x: 0.56, y: 0.05)], 0.2)])
        #expect(events == [.began(.seek), .seek(1), .seek(1), .seek(-1)])
    }

    @Test func fingerDriftingInFromCentreIsIgnored() {
        #expect(run([([Touch(id: 1, x: 0.5, y: 0.5)], 0), ([Touch(id: 1, x: 0.95, y: 0.5)], 0.1)]).isEmpty)
    }

    @Test func palmInCentreDoesNotBlockAnotherFinger() {
        let palm = Touch(id: 1, x: 0.5, y: 0.5)
        #expect(run([([palm], 0), ([palm, Touch(id: 2, x: 0.95, y: 0.5)], 0.1)]) == [.began(.volume)])
    }

    @Test func slideStaysBoundToItsZone() {
        let events = run([([Touch(id: 1, x: 0.95, y: 0.5)], 0),
                          ([Touch(id: 1, x: 0.95, y: 0.7)], 0.1),
                          ([Touch(id: 1, x: 0.5, y: 0.9)], 0.2)])
        #expect(events.count == 2)
        #expect(slideTotal(events) > 0.2)
    }

    @Test func secondFingerDoesNotStealTheGesture() {
        let a = Touch(id: 1, x: 0.95, y: 0.5), b = Touch(id: 2, x: 0.05, y: 0.5)
        #expect(run([([a], 0), ([a, b], 0.1), ([b], 0.2)]) == [.began(.volume), .ended])
    }
}

@Suite struct HoldKeyTests {
    @Test func holdActivatesAndReleaseDeactivates() {
        var s = HoldKeyState()
        s.modifiersChanged(holdKeyDown: true, otherModifiers: false, mouseButtonDown: false)
        #expect(s.isActive)
        s.modifiersChanged(holdKeyDown: false, otherModifiers: false, mouseButtonDown: false)
        #expect(!s.isActive)
    }

    @Test func shortcutCancelsUntilRelease() {
        var s = HoldKeyState()
        s.modifiersChanged(holdKeyDown: true, otherModifiers: false, mouseButtonDown: false)
        s.otherKeyPressed()
        s.modifiersChanged(holdKeyDown: true, otherModifiers: false, mouseButtonDown: false)
        #expect(!s.isActive)
    }

    @Test func otherModifierCancels() {
        var s = HoldKeyState()
        s.modifiersChanged(holdKeyDown: true, otherModifiers: true, mouseButtonDown: false)
        s.modifiersChanged(holdKeyDown: true, otherModifiers: false, mouseButtonDown: false)
        #expect(!s.isActive)
    }

    @Test func doesNotActivateDuringDrag() {
        var s = HoldKeyState()
        s.modifiersChanged(holdKeyDown: true, otherModifiers: false, mouseButtonDown: true)
        #expect(!s.isActive)
    }
}

@Suite struct ButtonActionTests {
    @Test func savedButtonsRoundTrip() {
        let buttons: [ButtonAction] = [.app("/Applications/My App.app"), .builtIn(.nothing),
                                       .builtIn(.nextTrack), .builtIn(.mute), .builtIn(.mute)]
        #expect(ButtonAction.buttons(fromSaved: buttons.map(\.rawValue)) == buttons)
    }

    @Test func missingOrUnknownEntriesFallBackToDefaults() {
        #expect(ButtonAction.buttons(fromSaved: []) == ButtonAction.defaults)
        let buttons = ButtonAction.buttons(fromSaved: ["bogus", "app:", "nextTrack"])
        #expect(buttons == [.builtIn(.notes), .builtIn(.screenshot), .builtIn(.nextTrack),
                            .builtIn(.playPause), .builtIn(.mute)])
    }

    @Test func thereIsOneDefaultPerZone() {
        #expect(ButtonAction.defaults.count == ZoneLayout.buttonCount)
    }
}

@Suite struct LevelSliderTests {
    @Test func tinyMovesAddUpButAreReportedOnlyWhenTheyMatter() {
        var slider = LevelSlider(0.5)
        let reports = (0..<10).compactMap { _ in slider.move(by: 0.001).newLevel }
        #expect(reports.count <= 2 && !reports.isEmpty)
        #expect(abs(reports.last! - 0.51) < 0.005)
    }

    @Test func limitIsSignalledOnceOnArrival() {
        var slider = LevelSlider(0.98)
        let arrival = slider.move(by: 0.1)
        #expect(arrival.newLevel == 1 && arrival.reachedLimit)
        let beyond = slider.move(by: 0.1)
        #expect(beyond.newLevel == nil && !beyond.reachedLimit)
        #expect(slider.move(by: -0.2).reachedLimit == false)
        #expect(slider.move(by: -2) == (0, true))
    }

    @Test func limitIsReachedExactlyEvenByATinyMove() {
        var slider = LevelSlider(0.999)
        #expect(slider.move(by: 0.002) == (1, true))
    }
}

@Suite struct FrameLimiterTests {
    @Test func dropsOnlyFramesThatComeTooSoon() {
        var limiter = FrameLimiter()
        let accepted = (0..<120).filter { limiter.accepts([Touch(id: 1, x: 0, y: 0)], time: Double($0) / 120) }
        #expect(accepted.count == 60)
    }

    @Test func landingAndLiftingAlwaysPass() {
        var limiter = FrameLimiter()
        let a = Touch(id: 1, x: 0, y: 0), b = Touch(id: 2, x: 0, y: 0)
        let landed = limiter.accepts([a], time: 0)
        let secondLanded = limiter.accepts([a, b], time: 0.001)
        let lifted = limiter.accepts([], time: 0.002)
        #expect(landed && secondLanded && lifted)
    }
}

/// Finger data comes from an undocumented source: whatever it contains, the app must not crash.
@Suite struct RobustnessTests {
    @Test func impossibleTouchesAreRejected() {
        for value in [Double.nan, .infinity, -.infinity, 1e30, -1e30, 2] {
            #expect(!Touch(id: 1, x: value, y: 0.5).isPlausible)
            #expect(!Touch(id: 1, x: 0.5, y: value).isPlausible)
        }
        #expect(Touch(id: 1, x: 0, y: 1).isPlausible)
        #expect(Touch(id: 1, x: -0.02, y: 1.02).isPlausible)
    }

    @Test func randomInputNeverBreaksTheRules() {
        var random = SeededGenerator(state: 42)
        var engine = GestureEngine()
        var isTouching = false
        var time = 0.0
        for frame in 0..<200_000 {
            if frame % 500 == 0 {
                engine.begin(restingTouches: [Int.random(in: 0...3, using: &random)])
                engine.speed = SlideSpeed.allCases.randomElement(using: &random)!
                isTouching = false
            }
            // Time sometimes stands still or goes back.
            time += Double.random(in: -0.005...0.05, using: &random)
            let touches = (0..<Int.random(in: 0...4, using: &random)).map { _ in
                Touch(id: Int.random(in: 0...3, using: &random),
                      x: Double.random(in: -0.1...1.1, using: &random),
                      y: Double.random(in: -0.1...1.1, using: &random))
            }
            for event in engine.process(touches, time: time) {
                switch event {
                case .began: #expect(!isTouching); isTouching = true
                case .ended: #expect(isTouching); isTouching = false
                case .slide(_, let delta): #expect(isTouching && delta.isFinite && abs(delta) < 10)
                case .seek(let step): #expect(isTouching && abs(step) == 1)
                case .tap(let index): #expect(isTouching && (0..<ZoneLayout.buttonCount).contains(index))
                }
            }
        }
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state ^ (state >> 29)
    }
}
