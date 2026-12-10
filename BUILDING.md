# Building SilverTape (iOS) for Personal Use

Building and running from source for personal, non-commercial use is permitted under the **PolyForm Noncommercial License 1.0.0** (see [LICENSE](LICENSE)). Distributing or selling the app or any derivative is not permitted.

## Prerequisites
- macOS with current stable Xcode (Swift 6)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

## Steps
1. Generate the Xcode project:
   ```bash
   xcodegen generate
   ```
2. Open `SilverTape.xcodeproj`, select your own Apple Developer Team, and set a unique bundle identifier (default: `br.dev.jeronimo.silvertape`).
3. Run `swift test` for the Swift packages (`FediverseKit`, `ContentKit`, `SummarizationKit`).
4. Run the app target on a physical iPhone (MLX does not run reliably in the iOS Simulator).
