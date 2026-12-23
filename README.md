<p align="center">
  <img src="site/public/icon.png" alt="" width="112" height="112" />
</p>

<h1 align="center">Sanctum Rosarium</h1>

<p align="center">
  Pray the Holy Rosary on iPhone, Apple Watch and Android.<br />
  Catholic, free, with no account and no ads.
</p>

<p align="center">
  <a href="https://sanctumrosarium.app">sanctumrosarium.app</a> ·
  <a href="https://apps.apple.com/app/id6803640796">App Store</a> ·
  <a href="https://play.google.com/store/apps/details?id=app.sanctamaria">Google Play</a>
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT License" /></a>
</p>

---

## What it does

- **Pray.** Today's mystery is ready in one tap. Pray with two voices, a leader and a
  response, as in a community, or move on at your own pace with a tap or a swipe. The
  audio keeps going with the screen off, comes back by itself after a notification or a
  workout cue, and answers headphones and the lock screen.
- **On the wrist.** The Apple Watch prays the whole Rosary with its own audio, shows the
  words to read along and taps on every bead. The crown sets the volume; double tap moves
  on.
- **The Gospel.** Before each decade, the passage that tells the mystery. When several
  evangelists tell the same event, each Rosary reads a different one.
- **Learn.** How to pray it in five short steps, the twenty mysteries and every prayer,
  each with its source.
- **A quiet journal.** It counts rosaries and decades, never streaks.
- **Nine styles,** from plain to an illuminated manuscript, the old masters, Our Lady of
  Guadalupe and a large print edition, each in light and dark.
- **Four languages:** Spanish (Mexico and Spain), English and Latin, with a voice in all
  four.

Nothing leaves the device. There are no accounts, no server and no analytics; the watch
receives the journal straight from the phone.

## Content

Every prayer, mystery and Gospel passage comes from a published source (the Holy See,
the Mexican bishops' _Desde la fe_, the USCCB) and is stored with it. See
[`content/README.md`](content/README.md).

## Repository

| Path                  | What it is                                                                               |
| --------------------- | ---------------------------------------------------------------------------------------- |
| `ios/`                | The iPhone and iPad app, its widgets and the Apple Watch app, in Swift and SwiftUI       |
| `ios/RosaryKit/`      | What the iPhone app knows without a screen: sequence, journal, settings, audio           |
| `android/`            | The Android app and its widget, in Kotlin and Jetpack Compose; `core` has no screens     |
| `packages/rosary/`    | The engine: the sequence of steps, the weekday calendar, Gospel rotation                 |
| `packages/app-model/` | The rules both apps follow, written once: audio queue, sessions, journal, settings       |
| `content/`            | Prayers, mysteries, Gospel passages and lessons, each with its source                    |
| `shared/`             | What both apps carry: audio, images, fonts, styles, interface copy and generated content |
| `site/`               | The website, in Astro, in Spanish and English                                            |
| `scripts/`            | Generators for audio, icons and content, simulator runs and releases                     |

The apps, the watch and the website pray from the same `content/` and `packages/rosary/`,
so a text fixed once is fixed everywhere. `pnpm native:generate` writes what the apps read
from them, and the cases in `shared/vectors/` that the Swift and Kotlin engines must
reproduce exactly.

## Development

Requirements: Node 24 and pnpm 11. For iPhone and Apple Watch, Xcode 27. For Android,
Android Studio with SDK 37, or JDK 17 or later and `ANDROID_HOME`.

The apps run in the simulator and the emulator as they are: no keys, no accounts.

```sh
pnpm install

pnpm ios                 # iPhone simulator, with the watch app inside
pnpm android             # the emulator or phone that is connected
pnpm site                # the website at localhost:4321

pnpm test                # engine, content and the rules of the apps
pnpm native:check        # what the apps read is up to date
pnpm ios:test            # the iPhone app's logic
pnpm android:test        # the Android app's logic, and lint
pnpm site:test           # website: contrast, links and metadata
```

`pnpm ios:open` and `pnpm android:open` open each project in its editor. The Xcode project
comes from `ios/project.yml`: edit that and run `pnpm ios:project`
([XcodeGen](https://github.com/yonaskolb/XcodeGen)).

Development builds open in any state, on sample data:

```sh
pnpm ios "iPhone 17" -demo pray -set sorrowful -step d3-hail-mary-4 -appearance dark
pnpm android --es demo pray --es set sorrowful --es step d3-hail-mary-4 --es appearance dark
```

The tests that use the screen are in `ios/UITests` (`pnpm ios:test:ui`) and
`android/app/src/androidTest` (`pnpm android:test:ui`, which removes the app and its data from
the device when it ends: use an emulator). CI runs both.

The audio is regenerated with `pnpm audio:generate` (needs an ElevenLabs API key) and the
icons with `pnpm icons:generate`. Store builds are described, in Spanish, in
[`docs/publicar.md`](docs/publicar.md).

## Contributing

Issues and pull requests are welcome; see [CONTRIBUTING.md](CONTRIBUTING.md). Ways to help
without code are on the [help page](https://sanctumrosarium.app/help/). This project
follows the [Code of Conduct](CODE_OF_CONDUCT.md). To report a vulnerability, see
[SECURITY.md](SECURITY.md).

## License

The code is under the [MIT License](LICENSE). The Bible translations and prayer texts
belong to their publishers and are not covered by it;
[`content/README.md`](content/README.md) lists each source and its terms.
