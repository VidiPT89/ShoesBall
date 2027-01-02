import Foundation
import GameController

/// Gathers what the player is asking for from the touch controls, the keyboard and any game controller, as one pad state.
final class InputHub {
    /// Written by the on-screen controls.
    var touch = PadInput()
    /// True for one read after the pause control was used on a keyboard or controller.
    private var pauseRequested = false
    private var pauseWasDown = false
    /// One press to sprint, kept for each player on his own: first the local one, then the second.
    private var sprintWasDown = [false, false]
    private var sprintLatched = [false, false]
    private var remotePauseWasDown = false
    private let keyboard: KeyboardMonitor

    init(keyboard: KeyboardMonitor) {
        self.keyboard = keyboard
    }

    /// Set when a launch asks for the on-screen controls whatever is plugged in.
    static var ignoresControllers = false
    static var controllerConnected: Bool {
        !ignoresControllers && GCController.controllers().contains { $0.extendedGamepad != nil }
    }
    var hasController: Bool { InputHub.controllerConnected }

    func reset() {
        touch = PadInput()
        keyboard.releaseAll()
        sprintLatched = [false, false]
        sprintWasDown = [false, false]
    }

    func consumePause() -> Bool {
        defer { pauseRequested = false }
        return pauseRequested
    }

    /// One pad per human player. With two players, the first uses the screen or the keyboard and the second
    /// a game controller; with two controllers connected, each player gets one.
    func read(settings: SettingsData, players: Int) -> [PadInput] {
        let pads = GCController.controllers().compactMap(\.extendedGamepad)
        guard players > 1 else { return [read(settings: settings, gamepads: pads, local: true)] }
        var out: [PadInput] = []
        for player in 0..<players {
            if player == 0 {
                out.append(read(settings: settings, gamepads: pads.count >= players ? [pads[0]] : [], local: true))
            } else {
                let index = pads.count >= players ? player : player - 1
                out.append(read(settings: settings, gamepads: pads.indices.contains(index) ? [pads[index]] : [], local: false))
            }
        }
        return out
    }

    func read(settings: SettingsData) -> PadInput {
        read(settings: settings, players: 1)[0]
    }

    private func read(settings: SettingsData, gamepads: [GCExtendedGamepad], local: Bool) -> PadInput {
        var pad = local ? touch : PadInput()
        func key(_ action: GameAction) -> Bool { local && keyboard.isDown(settings.key(for: action)) }
        func arrow(_ name: String) -> Bool { local && keyboard.isDown(name) }

        var move = pad.move
        var keyMove = Vec2.zero
        if key(.up) || arrow("up") { keyMove.y += 1 }
        if key(.down) || arrow("down") { keyMove.y -= 1 }
        if key(.left) || arrow("left") { keyMove.x -= 1 }
        if key(.right) || arrow("right") { keyMove.x += 1 }
        if keyMove != .zero { move = keyMove.normalized }
        pad.pass = pad.pass || key(.pass)
        pad.shoot = pad.shoot || key(.shoot)
        pad.through = pad.through || key(.through)
        pad.lob = pad.lob || key(.cross)
        pad.sprint = pad.sprint || key(.sprint)
        pad.modifier = pad.modifier || key(.modifier)
        // A skill move goes the way he is being steered.
        if key(.skill), move.length > 0.2 { pad.skill = move.normalized }
        pad.switchPlayer = pad.switchPlayer || key(.switchPlayer)
        pad.callPress = pad.callPress || key(.press)
        var pauseDown = key(.pause)

        for gamepad in gamepads {
            let stick = Vec2(Double(gamepad.leftThumbstick.xAxis.value), Double(gamepad.leftThumbstick.yAxis.value))
            let dpad = Vec2(Double(gamepad.dpad.xAxis.value), Double(gamepad.dpad.yAxis.value))
            if stick.length > 0.18 { move = stick } else if dpad.length > 0.5 { move = dpad.normalized }
            pad.pass = pad.pass || gamepad.buttonA.isPressed
            pad.shoot = pad.shoot || gamepad.buttonB.isPressed
            pad.through = pad.through || gamepad.buttonX.isPressed
            pad.lob = pad.lob || gamepad.buttonY.isPressed
            pad.sprint = pad.sprint || gamepad.rightTrigger.value > 0.3
            pad.modifier = pad.modifier || gamepad.leftTrigger.value > 0.3
            pad.switchPlayer = pad.switchPlayer || gamepad.leftShoulder.isPressed
            pad.callPress = pad.callPress || gamepad.rightShoulder.isPressed
            let flick = Vec2(Double(gamepad.rightThumbstick.xAxis.value), Double(gamepad.rightThumbstick.yAxis.value))
            if flick.length > 0.6 { pad.skill = flick.normalized }
            pauseDown = pauseDown || gamepad.buttonMenu.isPressed
        }

        let who = local ? 0 : 1
        if settings.sprintToggle {
            // Each new press flips the sprint; standing still lets go of it.
            if pad.sprint, !sprintWasDown[who] { sprintLatched[who].toggle() }
            sprintWasDown[who] = pad.sprint
            if move.length < 0.05 { sprintLatched[who] = false }
            pad.sprint = sprintLatched[who]
        } else {
            sprintLatched[who] = false
        }
        if local {
            if pauseDown, !pauseWasDown { pauseRequested = true }
            pauseWasDown = pauseDown
        } else {
            if pauseDown, !remotePauseWasDown { pauseRequested = true }
            remotePauseWasDown = pauseDown
        }

        // Sensitivity shapes the stick: above 1 it reaches full pace sooner.
        let length = move.length
        if length > 0.001 {
            let shaped = min(1, pow(min(1, length), 1 / max(0.3, settings.stickSensitivity)))
            move = move.normalized * shaped
        }
        pad.move = move
        // Without the ball, the through-ball button is the slide tackle.
        pad.slide = pad.through
        return pad
    }
}
