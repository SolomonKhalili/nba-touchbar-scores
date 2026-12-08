# NBA Touch Bar Scores

Tonight's NBA games, live on your MacBook Pro's Touch Bar.

Made by [Solomon Khalili](https://github.com/SolomonKhalili) · [Website](https://solomonkhalili.github.io/nba-touchbar-scores/)

An NBA logo sits on the left of your Touch Bar, with how many games are live right now and how many are on today. Tap it to see all of today's games. Each one shows both team logos and the score, along with the quarter and time left. Games that haven't started show their tip-off time instead. Tap the ✕ key to close the scores.

![Scores on the Touch Bar: a basket lights up the team's logo in gold with +2 above its score](docs/demo-animation.gif)

## What it does

- **Every game today.** Each game gets a compact scoreboard box: the two team logos (away on the left, home on the right), the clock on top and the score underneath. Every team's logo comes out the same size, whatever its shape.
- **Live games first.** Live games are on the left, then games still to come (soonest tip-off first), then finished games on the right.
- **Live games breathe.** A red dot pulses next to the clock while a game is being played.
- **Baskets light up.** When a team scores, a gold circle lights up around its logo, its score turns gold and the points (`+1`, `+2` or `+3`) appear above it for a couple of seconds.
- **Busy nights scroll.** The scores open showing only whole games, filling the bar up to the Control Strip. When there are more games than fit, swipe left and right on the Touch Bar. Score updates don't move the row, so you stay on the game you scrolled to. When a game starts or ends, the order changes and the row goes back to the start.
- **Starts by itself.** It opens when you log in to your Mac, so you never have to start it.
- **Live scores.** Scores update within seconds while games are on.

## What you need

- A MacBook Pro with a Touch Bar (2016 to 2022 models)
- macOS 11 Big Sur or newer, Intel or Apple Silicon. Tested on a 2020 13-inch M1 MacBook Pro with macOS 15.6. It hasn't been tried on older macOS versions or Intel Macs yet: if you try it, please [open an issue](https://github.com/SolomonKhalili/nba-touchbar-scores/issues) and say whether it worked.
- Apple's free Command Line Tools (they include `git` and the Swift compiler the installer uses). See step 1 below.
- Under **System Settings > Keyboard > Touch Bar Settings** (**System Preferences > Keyboard** on macOS 12 and older), "Touch Bar shows" set to **App Controls** with **Show Control Strip** turned on. This is the Mac's default setting.

## Install

Open the **Terminal** app.

1. If you've never installed Apple's Command Line Tools, run this first and click **Install** in the window that pops up (skip it if it says they're already installed):

   ```bash
   xcode-select --install
   ```

2. Then paste these lines:

   ```bash
   git clone https://github.com/SolomonKhalili/nba-touchbar-scores.git
   cd nba-touchbar-scores
   ./install.sh
   ```

That's it. The installer:

1. builds the app and puts **NBA Scores** in your Applications folder,
2. sets it to start every time you log in,
3. starts it right away, so the NBA logo shows up on the left of your Touch Bar.

To update later, open Terminal and run:

```bash
cd nba-touchbar-scores
git pull && ./install.sh
```

## Use it

| You do | It does |
| --- | --- |
| Tap the NBA logo | Shows today's games |
| Swipe left or right on the games | Shows more games |
| Tap the ✕ key at the start of the scores | Closes the scores (back to just the NBA logo) |

## Uninstall

In Terminal, inside the folder you installed from:

```bash
./uninstall.sh
```

This stops the app, removes it from your Applications folder and stops it from starting at login.

## How it works

- Scores come from ESPN's free public scoreboard feed and are checked every 5 seconds during live games and once a minute otherwise. ESPN doesn't officially offer this feed for apps, so it could change or stop working someday.
- "Today" means your Mac's date, except that until 6 AM it keeps showing last night's games, so games that run past midnight stay on. Tip-off times are shown in your own time zone.
- The app doesn't include any logo files: it downloads the NBA and team logos from ESPN while it runs.
- The app uses private macOS Touch Bar functions (the same ones as [MTMR](https://github.com/Toxblh/MTMR) and [Pock](https://github.com/pock/pock)) to show on the Touch Bar outside of its own window. Apple could change these in a future macOS update.

Everything is in one Swift file, `Sources/main.swift`. `build.sh` compiles it with `swiftc`, with no Xcode project needed.

## Privacy

The app only talks to ESPN, to get the scores and logos. It collects nothing, has no account or tracking, and sends nothing about you anywhere. All the code is in this repo, and the installer builds the app from it on your own Mac, so what you read is what runs.

## Not affiliated with the NBA

This is a fan project. It is not made, endorsed or sponsored by the NBA, its teams or ESPN. The NBA name, the NBA logo and team logos are trademarks of NBA Properties, Inc. and the teams.

## License

MIT. See [LICENSE](LICENSE).
