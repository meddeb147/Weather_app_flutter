# Momo & Friends

**The cycle tracker you raise together.**

A cute, privacy-first period and cycle tracker for iPhone. Every woman gets a
mascot that matches her period personality, and her partner and friends join the
same little world to care for the mascot, and for her, together.

<p align="center">
  <img src="docs/screenshots/welcome.png" width="200" alt="Welcome screen with Momo and friends" />
  <img src="docs/screenshots/home.png" width="200" alt="Home screen with the cycle ring" />
  <img src="docs/screenshots/gift.png" width="200" alt="A care gift arriving" />
</p>

- **Platform:** iOS first, React Native + Expo SDK 58 (TypeScript, Expo Router)
- **Languages:** English, French and Arabic (right-to-left)
- **Privacy:** her health log stays on her iPhone, encrypted. Nothing in this build talks to a server.

> Predictions are estimates. They are not a method of birth control and not medical advice.

## Screenshots

| Quiz | Your period animal | Home |
| :---: | :---: | :---: |
| <img src="docs/screenshots/quiz.png" width="230" alt="Onboarding quiz question" /> | <img src="docs/screenshots/result.png" width="230" alt="Quiz result reveal" /> | <img src="docs/screenshots/home.png" width="230" alt="Home screen" /> |
| **Daily log** | **Calendar** | **Care gifts** |
| <img src="docs/screenshots/log.png" width="230" alt="Daily log with mood, symptoms and flow" /> | <img src="docs/screenshots/calendar.png" width="230" alt="Calendar with predicted period and fertile window" /> | <img src="docs/screenshots/gift.png" width="230" alt="Flowers floating up around the mascot" /> |
| **Together** | **Insights** | **Me** |
| <img src="docs/screenshots/together.png" width="230" alt="Sharing controls and partner preview" /> | <img src="docs/screenshots/insights.png" width="230" alt="Mascot growth and cycle insights" /> | <img src="docs/screenshots/me.png" width="230" alt="Mascot picker and language settings" /> |

<p align="center">
  <img src="docs/screenshots/home-ar.png" width="230" alt="Home screen in Arabic, right to left" /><br />
  <em>Arabic, right to left</em>
</p>

Screenshots come from the web preview of the current build.

## Features

| Area | What it does |
| --- | --- |
| Onboarding quiz | "What's your period animal?": 8 questions, half personality, half the data the tracker needs, then an animated reveal and a Share button |
| Mascots | Momo the Red Panda, Cat, Duck, Koala and Pufferfish, each with a mood for every phase, idle bob, blinking, a happy bounce and a moon charm that follows her cycle |
| Home | Cycle ring with today's marker, the mascot speaking in its own voice, a countdown to her next period, one-tap mood, and "I'm actually fine today!" |
| Predictions | Learned from her own cycles, not a fixed 28 days. New or irregular cycles get a date range and a confidence label. |
| Daily log | Mood, symptoms and flow, saved on every tap, so a full log takes a few seconds |
| Calendar | Logged periods, predicted periods, fertile window, ovulation, and a dot on logged days |
| Together | Care gifts and love points, the Comfort List, sharing controls (fertility is off unless she turns it on), and a preview of exactly what a partner will see |
| Insights | Mascot growth (Baby, Friend, Best friend), cycle stats and history, most logged symptoms and moods |
| Me | Change mascot, retake the quiz, language, Face ID lock, delete all data |

**Not built yet** (these need a backend or native iOS work): the real partner
link and mascot sync, Crew mode, notifications, home and lock screen widgets,
and Apple Health. The mascots are 2D drawings standing in for the 3D art
described in [`docs/mascots/`](docs/mascots/).

## Run it

You need Node.js 22.13 or later.

```bash
npm install
```

Quick look in a browser (data is kept in the browser, unencrypted, for previewing only):

```bash
npm run web
```

On an iPhone or the iOS Simulator (needs a Mac with Xcode). This is a development
build, not Expo Go, because the encrypted database is a native module:

```bash
npx expo run:ios
```

## Checks

```bash
npm test
```

```bash
npm run typecheck
```

```bash
npm run lint
```

## Project layout

| Path | What it is |
| --- | --- |
| `src/app/` | Screens (Expo Router): onboarding quiz, daily log, and the Home, Calendar, Together, Insights and Me tabs |
| `src/lib/cycle/engine.ts` | Prediction engine: plain TypeScript, unit tested |
| `src/lib/quiz/quiz.ts` | Quiz questions and scoring |
| `src/data/` | Encrypted on-device storage (`storage.ts`), browser preview storage (`storage.web.ts`) and app state |
| `src/i18n/` | English, French and Arabic text |
| `src/components/` | Mascots, cycle ring, tab bar, shared UI and animations |
| `docs/mascots/` | Style guide, character sheets and image prompts for the 3D artist |
| `docs/screenshots/` | The screenshots above |

## Privacy

- Her cycle data is stored only on her phone, in an encrypted database whose key lives in the iOS Keychain.
- No account, no ads, no analytics or trackers, no location.
- She can turn on a Face ID lock and delete everything in one tap.
- The Arabic text is a first-pass translation and needs review by a native speaker before release.
