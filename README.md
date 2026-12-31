# ⚽ ShoesBall

> Every goal starts with a boot. A 3D football game for iPhone, iPad and Mac: take charge of the whole team in real time, or create one player and live their career from the first trial to the farewell match.

[![Report Bug](https://img.shields.io/badge/Report-Bug-red)](https://github.com/VidiPT89/ShoesBall/issues) [![Request Feature](https://img.shields.io/badge/Request-Feature-blue)](https://github.com/VidiPT89/ShoesBall/issues)

## ✨ Features

### On the pitch

- ✅ Real-time 11 v 11 football with ball physics you can feel: curl, bounce, rolling friction, posts that ring and nets that ripple
- ✅ Ground, through and lofted passes, crosses, finesse shots, chips, volleys, headers, one-twos and six skill moves
- ✅ Standing tackles, sliding tackles, jockeying, teammate pressure and manual or automatic player switching
- ✅ **Signature Touch**: chain clean passes, dribbles and tackles to fill the Style bar, then unleash the special move of the boots you wear
- ✅ Offside, fouls, advantage, cards, free kicks with a wall, corners, throw-ins, extra time and penalties
- ✅ Seven formations, adjustable tactics and five difficulty levels, from Amateur to Legend; the computer plays by the same rules and the same physics
- ✅ Five cameras, goal celebrations, slow-motion replays, live ratings and full match statistics with heat maps

### Game modes

- ✅ **Quick Match** against the computer or a friend on the same device
- ✅ **Player Career**: create a footballer, impress the scouts and control only your player on the pitch, with coach objectives, a skill tree, contracts, transfers, a lifelong rival, national call-ups, sponsors and awards up to retirement
- ✅ **Manager Career**: tactics, training, board expectations, the transfer market, a youth academy and promotion or relegation over unlimited seasons
- ✅ **Competitions**: custom leagues and knockout cups with an animated bracket
- ✅ **Street Football**, a 5 v 5 cage match, and **Penalties**
- ✅ **Training** with eight drills, **24 Challenges** with up to three stars each, and a **Challenge of the Day** that is the same on every device
- ✅ **My Club**: design your own crest, kits and stadium and take the club into any mode

### World and progression

- ✅ Eight invented leagues across four countries, 96 clubs and 16 national teams, all fictional, with generated crests, kits and squads
- ✅ Six grounds to play in, by day, at dusk or at night, in clear, cloudy or rainy weather
- ✅ 40 boots to collect and inspect in 3D, plus balls, celebrations and shot trails, 100 profile levels, 40 achievements, records and a trophy museum
- ✅ Everything is earned by playing: no real-money purchases

### Every platform

- ✅ Touch controls you can resize and move, a left-handed layout, remappable keyboard controls and game controllers
- ✅ A match left half way waits on the home screen under **Continue**
- ✅ A short opening presentation, then straight into the home screen
- ✅ Language in Settings: Português (PT-PT) and English, independent of the system language
- ✅ Dark mode, Light mode and System mode, in Settings
- ✅ Colour identity taken from [ividi.dev](https://ividi.dev/): burnt orange, amber and near-black
- ✅ Synthesised music, crowd and sound (no audio files) and haptic feedback, all optional
- ✅ Accessibility options: colour-blind friendly kits, reduced motion and flashes, a high-contrast HUD, slower game speed and VoiceOver labels in the menus
- ✅ Offline play, no accounts, no ads and no analytics

## 🛠️ Tech Stack

| Category     | Technology                                              |
| ------------ | ------------------------------------------------------- |
| Language     | Swift 6                                                 |
| UI           | SwiftUI and Swift Charts                                |
| 3D           | RealityKit, with models and animation built in code     |
| Architecture | Observation, with a UI-free, fixed-step game engine     |
| Physics      | Custom 3D ball and player simulation at 120 steps/s     |
| Audio        | AVAudioEngine, synthesised, no audio files              |
| Haptics      | Core Haptics                                            |
| Controllers  | GameController                                          |
| Storage      | JSON and UserDefaults, on device                        |
| Project      | XcodeGen                                                |
| Min. OS      | iOS 18.0, iPadOS 18.0 and macOS 15.0                    |

## 🚀 Quick Start

### Prerequisites

- macOS with Xcode 26+
- iOS 18+ simulator or device, or a Mac on macOS 15+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) only if you change `project.yml` (`brew install xcodegen`)

### Installation

```bash
git clone https://github.com/VidiPT89/ShoesBall.git
cd ShoesBall
open ShoesBall.xcodeproj
```

Select the `ShoesBall` scheme, choose **My Mac** or an iPhone or iPad, and run with `⌘R`. For a physical device, set your own team in `DEVELOPMENT_TEAM` in `project.yml` (then `xcodegen generate`) or under Signing & Capabilities.

To build without signing:

```bash
xcodebuild -project ShoesBall.xcodeproj -scheme ShoesBall \
  -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build

xcodebuild -project ShoesBall.xcodeproj -scheme ShoesBall \
  -destination 'generic/platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

## 📖 Usage

| Action (attack / defence) | Touch | Keyboard | Controller |
| ------------------------- | ----- | -------- | ---------- |
| Move | Floating stick on the left | W A S D or arrows | Left stick |
| Pass / Jockey | Pass | J | A / ✕ |
| Shoot / Slide tackle | Shoot | K | B / ○ |
| Lofted pass / Tackle | Lob | L | X / □ |
| Through ball / Switch player | Through | I | Y / △ |
| Sprint | Sprint | Shift | RT / R2 |
| Skill move / Teammate press | Swipe on the right | Space | Right stick / RB |
| Signature Touch | Style button | E | LB + RB |
| Pause | Pause button | Esc | Menu |

Hold Shoot to fill the power bar and swipe on a touch button for its variant, such as swiping up on Shoot for a chip. Keys and controller buttons can be changed in Settings.

From home, **Quick Match** puts you straight into a game. **Player Career** starts with the player creator and three trial matches, and **Manager Career** hands you a club. **Competitions**, **Street Football**, **Penalties**, **Challenges**, **Challenge of the Day** and **Training** cover shorter sessions. **Locker Room** holds your boots and unlocks, and **Records** keeps your statistics and achievements. **Settings** is where you choose Português (PT-PT) or English, Dark, Light or System appearance, gameplay, controls, graphics, sound, haptics and accessibility options.

## 🧪 Testing

The engine, rules, world, careers, storage and text catalogue are tested on macOS, without a simulator:

```bash
./scripts/test.sh
```

The checks cover ball physics, goals, offside, fouls and set pieces, determinism, balance across hundreds of simulated matches, full seasons with promotion and relegation, career progression and transfers, the daily challenge, old and damaged saves, and that every user-facing string exists in both languages.

In Xcode, `⌘U` runs those same tests plus interface tests.

## 🔒 Privacy

ShoesBall collects no data, has no accounts, ads, analytics or tracking, and makes no network requests. Progress and settings stay on the device.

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
