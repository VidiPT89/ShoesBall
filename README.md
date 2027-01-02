<p align="center"><img src="docs/icon.png" width="160" alt="ShoesBall app icon"></p>

# ⚽ ShoesBall

> Lace up and take the pitch. Eleven-a-side football for iPhone, iPad and Mac: play full matches, build a club season after season, or live one player's career from the academy to the last whistle.

[![Report Bug](https://img.shields.io/badge/Report-Bug-red)](https://github.com/VidiPT89/ShoesBall/issues) [![Request Feature](https://img.shields.io/badge/Request-Feature-blue)](https://github.com/VidiPT89/ShoesBall/issues)

<p align="center">
  <img src="docs/screenshots/home.png" width="400" alt="Home screen">
  <img src="docs/screenshots/match.png" width="400" alt="A match in progress">
  <img src="docs/screenshots/manager.png" width="400" alt="Manager career squad screen">
  <img src="docs/screenshots/player.png" width="400" alt="Player career home screen">
  <img src="docs/screenshots/mac-match.png" width="400" alt="A match on the Mac">
</p>

## ✨ Features

- ✅ Full eleven-a-side matches with a ball that is never glued to the boot: weight, spin, bounce and wet grass all count
- ✅ Passing, through balls, lofted balls, placed shots, chips, shielding, one-twos, and skill moves with a controller's right stick or a key
- ✅ Teams that think: build-up, counter-attacks, pressing and low blocks, with five difficulty levels that never touch the physics
- ✅ A referee with the real laws: offside, advantage, cards, free kicks, penalties, injuries, stoppage time, extra time and shootouts
- ✅ Manager Career: board objectives, three game plans with a line-up you set by dragging players on the pitch, training, scouting, a youth academy, press conferences and a transfer market that keeps moving without you
- ✅ Player Career: start at 17 from the academy or a playable trial, earn your place, grow through a skill tree, win the league's individual awards and play all the way to retirement, then carry on as manager of your last club
- ✅ Four leagues, 96 clubs, national cups, a continental competition and national teams, all original
- ✅ Custom leagues, cups and tournaments with scorers and assists tables, alone or with friends taking turns on the same device
- ✅ Match of the Day: one scenario per calendar day, the same on every device, with a streak for consecutive days
- ✅ Ten classic scenarios that never change, with up to three stars each for beating them on harder levels
- ✅ Three objectives every calendar week, the same on every device
- ✅ Training Centre with seven scored drills, medals, a playable tutorial and free training with no clock
- ✅ Standalone penalty shootouts
- ✅ Boots with character: 36 pairs to earn, each with its own small effects, trail and history of matches, goals and trophies
- ✅ Club and player editor: names, kits, crests, colours and appearance
- ✅ Records, all-time statistics and 58 achievements
- ✅ Broadcast, tactical and dynamic cameras, a camera that follows your footballer in Player Career, replays with the offside line, and celebrations you steer yourself
- ✅ Afternoon, sunset and night matches, rain, fog and snow that change how the ball runs
- ✅ Touch controls that start simple (pass and shoot, with sprinting done for you) and open up to the full set in Settings; you can resize and move them, and there is a left-handed layout, game controllers, a keyboard you can remap, and two players on one device
- ✅ A team-mate closes down and tackles beside you, so defending is never left to one player
- ✅ Benches that live: substitutes sitting in the dugout or warming up along the touchline, coaches pacing their technical areas with an assistant beside them, and a bench that jumps up for a goal
- ✅ Changes made as on any ground: play waits with the watch stopped while the replaced player leaves by the nearest line, his replacement waits at halfway and the numbers go up on a board
- ✅ Rumble in the hands with a controller that supports it
- ✅ Teams come out before the kick-off with both line-ups on screen; a touch starts the match
- ✅ Ready-made game plans (keep the ball, counter-attack, direct, high press, cautious, down the wings) one choice away in the pause menu
- ✅ Quick match on the home side's ground, a small ground or a great arena
- ✅ On the ball you see who a pass would find before you press, and without it a small marker shows who the switch button would give you; away sides change strip when the two kits would be hard to tell apart
- ✅ Written commentary, live ratings in Player Career and full-time statistics with a shot map and a heat map, and a slow-motion replay of the last seconds from the pause menu
- ✅ Three save slots per career, autosave, saves you can export and import, and matches that resume where they stopped
- ✅ A short opening presentation, then straight into the home screen
- ✅ Language in Settings: Português (PT-PT) and English, independent of the system language
- ✅ Dark mode, Light mode and System mode, in Settings
- ✅ Colour identity taken from [ividi.dev](https://ividi.dev/): burnt orange, amber and near-black
- ✅ Synthesised crowd, music and sound (no audio files) and haptic feedback, all optional
- ✅ Accessibility options: slower game speed, passing and shooting assists, sprint with one press, high contrast, larger indicators, VoiceOver labels on controls and Reduce Motion support
- ✅ Offline play, no accounts, no ads and no analytics

## 🛠️ Tech Stack

| Category     | Technology                                             |
| ------------ | ------------------------------------------------------ |
| Language     | Swift                                                  |
| UI           | SwiftUI and SpriteKit                                  |
| Architecture | Observation, with a UI-free, fixed-step match engine   |
| Physics      | Custom 3D ball and 2D player engine at 60 steps/second |
| Audio        | AVAudioEngine, synthesised, no audio files             |
| Haptics      | Core Haptics                                           |
| Controllers  | GameController                                         |
| Storage      | JSON and UserDefaults, on device                       |
| Project      | XcodeGen                                               |
| Min. OS      | iOS 17.0, iPadOS 17.0 and macOS 14.0 (Sonoma)          |

## 🚀 Quick Start

### Prerequisites

- macOS with Xcode 16+
- iOS 17+ simulator or device, or a Mac running macOS 14+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) only if you change `project.yml` (`brew install xcodegen`)

### Installation

```bash
git clone https://github.com/VidiPT89/ShoesBall.git
cd ShoesBall
open ShoesBall.xcodeproj
```

Select the `ShoesBall` scheme, choose an iPhone, an iPad or My Mac, and run with `⌘R`. For a physical device, set your own team in `DEVELOPMENT_TEAM` in `project.yml` (then `xcodegen generate`) or under Signing & Capabilities.

To build without signing:

```bash
xcodebuild -project ShoesBall.xcodeproj -scheme ShoesBall \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build
```

## 📖 Usage

On iPhone and iPad, rest your left thumb anywhere on the left side of the screen to move. The game starts with two buttons on the right, **Pass** and **Shoot**, which become **Press** and **Tackle** when the other team has the ball, plus **Switch**; turn off Simple controls in Settings for the full set, where **Pass**, **Through**, **Shoot** and **Sprint** turn into pressing, sliding and tackling. Hold a button longer for more power and aim with the stick. On the Mac, move with WASD, pass with J, shoot with K and sprint with Shift, or connect a game controller; every key can be changed in Settings. On the Mac, F plays a skill move the way you are running. The pause menu has a **Controls** card with every action and a **Settings** card for the camera, the radar, the commentary and the sound, and the Training Centre has a tutorial you play through.

**Play** sets up a single match. **Career** is where you manage a club or live one player's story. **Competitions** builds leagues, cups and tournaments. **Challenges** holds the Match of the Day, penalty shootouts and the Training Centre. **Locker Room** keeps your boots, the editor, records and achievements. **Settings** is where you choose Português (PT-PT) or English, Dark, Light or System appearance, sound, haptics, controls and accessibility options, export or import your saves, and read the [privacy policy](PRIVACY.md): the game collects no data.

## 🧪 Testing

The match engine, the rules, the careers, storage and the text catalogue are tested on macOS, without a simulator:

```bash
./scripts/test.sh
```

The checks cover ball physics, every offside case, cards and stoppage time, team shape and decision making, identical results from identical inputs, ten simulated seasons in a row, old and damaged saves, and that every user-facing string exists in both languages.

In Xcode, `⌘U` runs the interface tests on the simulator: the opening presentation and skipping it, language and appearance, starting and pausing a match, the replay from the pause menu, a training drill, free training, dragging players in the tactics, and creating a career of each kind.

## 🔒 Privacy

ShoesBall collects no data, has no accounts, ads, analytics or tracking, and makes no network requests. Progress and settings stay on the device. See [PRIVACY.md](PRIVACY.md).

## 📄 License

Distributed under the MIT License. See [LICENSE](LICENSE) for details.

## 👨‍💻 Author

**David Arsénio Martins**

🌐 Website: [ividi.dev](https://ividi.dev/)
🐙 GitHub: [@VidiPT89](https://github.com/VidiPT89/)

## 🤝 Contributing

Issues and feature requests are welcome on the [issues page](https://github.com/VidiPT89/ShoesBall/issues).

---

<p align="center">Developed by <a href="https://ividi.dev/">David Arsénio Martins</a></p>
<p align="center">If you like this project, consider giving it a ⭐</p>
