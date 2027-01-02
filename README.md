# Brimlook

See what's inside a 3MF, STL or G-code file before you print it, then open it in Bambu Studio with one click.

**Not released yet.** There is no download here so far. You can build it yourself with the steps below.

## What it does

- Shows the model in 3D on its build plate. Drag or use the arrow keys to turn it, and pinch or use the buttons to zoom.
- Shows each part in its filament color, with a button for each plate.
- Lists the printer, filament, layer height and size when the file includes them.
- Lists the 3MF, STL and G-code files in a folder you choose, or finds every one in all its subfolders. Hidden folders and the insides of apps are left out.
- Opens the file in Bambu Studio. Files already on your Mac open where they are. Files you drop in are saved to `Downloads/3D prints` first, and nothing already there is overwritten.

It has no accounts and collects nothing. The Mac app goes online for one thing: sending a message you wrote in Help and feedback, when you press Send. The message holds your words, your email address if you give one, the app and macOS versions, the type of Mac, and a random number made for this purpose that tells our support service which copy it came from. It never adds file names, folder names or your Mac's name.

## What you need

- macOS 13.3 or later, Apple silicon or Intel. So far it has been run on macOS 14 (Intel) and macOS 26 (Apple silicon).
- Bambu Studio, for the Open button. The preview works without it.

There is also a single web page that shows previews in a current browser, offline. It can't open Bambu Studio.

## Good to know

- Painted colors aren't shown yet. A painted part appears in one color.
- 3MF files over 4 GB don't open.
- G-code shows what the printer lays down, without the infill hidden inside. Very long files are drawn with fewer, taller layers. Binary G-code (`.bgcode`) does not open.
- G-code is made for one printer. Check which one before you print it.
- Very large files use a lot of memory. A 100 MB STL used about 1.2 GB.

## Build it

You need the Xcode command line tools and Python 3.

```bash
./build.sh test
```

The app and the web page end up in `dist/`. A copy you build yourself offers email for support, because the key for our support service is not in this repository. The page tests also need Playwright: `python3 tests/test_page.py`.

## Working on the code

`web/index.html` is the whole interface. `tools/package.py` turns it into the Mac and browser versions by replacing exact text, and stops with an error if that text has changed. `mac/main.swift` is the window and the link to macOS. `mac/Search.swift` is the folder search and `mac/Support.swift` sends messages to support. `mac/page.html` and `mac/page.js` are the parts of the interface only the Mac app has.

Rules that every change keeps, with a test when you touch one:

1. Never overwrite or delete a user's file.
2. Enforce file limits in Swift, not only in the page: read and open 3MF, STL and G-code only, and save only directly inside `Downloads/3D prints`.
3. Treat file contents, names and metadata as untrusted. Show them as text, never as HTML.

## License

Copyright 2027 Long Road Software LLC. All rights reserved. The source is here to read; no open-source license is granted.

Not made or endorsed by Bambu Lab. Bambu Studio is their software and name.
