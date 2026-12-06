# KeyFlag

**Brings back the keyboard layout flags from classic Mac OS X.**

<a href="https://macnative.io/apps/keyflag?utm_source=macnative-badge&utm_medium=referral" target="_blank" rel="noopener"><img src="https://macnative.io/badge?kind=listed&theme=default&slug=keyflag&small=1&rounded=1" alt="Listed on MacNative" width="168" height="44" /></a>

| Waving | Coat of Arms |
|---|---|
| <img src="Screenshots/waving-menubar.gif" width="380" alt="A waving Czech flag in the menu bar"> | <img src="Screenshots/coat-of-arms-menubar.png" width="380" alt="The Czech coat of arms in the menu bar"> |
| <img src="Screenshots/waving.gif" width="380" alt="A waving Czech flag next to the pointer over Czech text in TextEdit"> | <img src="Screenshots/coat-of-arms-pointer.png" width="380" alt="The Czech coat of arms next to the pointer in a TextEdit window"> |

Older Macs showed a little country flag in the menu bar for the current keyboard layout: 🇺🇸 for U.S., 🇨🇿 for Czech, 🇬🇧 for British. Recent macOS versions replaced them with plain letter icons that are easy to miss. KeyFlag puts the flag back, drawn in that same old Mac OS X style (a small 3:2 flag with a thin edge and a soft gloss), in the menu bar and in the layout menu.

It may also optionally show the flag next to the caret or pointer whenever it's over a text field, so you know which language you'll type in before you start.

Prefer something else? The **Flags** menu also offers emoji flags, waving flags, coats of arms, or macOS's own icons.

> **Status:** 0.2.2. See [hypothetical features](#hypothetical-features) for ideas that may come later.

## Install

Requires macOS 13 Ventura or later.

### Download

1. Open [Releases](https://github.com/kurtcz/KeyFlag/releases) and click `KeyFlag-<version>.zip` under Assets.
2. In Downloads, double-click the zip to unpack it.
3. Drag **KeyFlag.app** into **Applications**.
4. Open it from Applications. When macOS warns that it was downloaded from the internet, click **Open**.
5. When asked, turn on KeyFlag in **System Settings → Privacy & Security → Accessibility**. Without it, KeyFlag can't see typing or Caps Lock in other apps.

The flag then shows in the menu bar and next to the pointer. KeyFlag updates itself (Sparkle), so there's no need to reinstall for new versions.

### Homebrew

```bash
brew install --cask kurtcz/tap/keyflag
```

Then do step 5 above. Since KeyFlag updates itself, `brew upgrade` only picks up new versions with `--greedy`.

## Using KeyFlag

Click the flag in the menu bar to switch layouts and change settings. The menu has:

- **Your layouts**, with the current one checked.
- **Show Emoji & Symbols**, **Show Keyboard Viewer** and **Open Keyboard Settings…**, as in macOS's own input menu. The first time you open the Keyboard Viewer, KeyFlag offers to add a small shortcut named **KeyFlag Keyboard Viewer** to the Shortcuts app; with it, the viewer opens without the system menu briefly flashing.
- **Grant Accessibility Access…**, only while KeyFlag doesn't have it. The indicators, Layout in Password Fields and modifier-tap shortcuts need it.
- The **Switching**, **Indicator**, **Flags** and **Menu Bar Icon** submenus, described below.
- **Launch at Login**, **Check for Updates…**, **About KeyFlag** and **Quit KeyFlag**.

Hover over a menu item to see a tooltip explaining what it does.

### Switching

- **Remember Layout for Each App** (off by default): when an app comes to the front, KeyFlag switches to the layout you last used in it. Turn off *Automatically switch to a document's input source* in Keyboard Settings so the two don't compete.
- **Layout in Password Fields** (off by default): switches to a Latin layout of your choice while a password field has focus, and back afterwards, so a Czech, French or German layout doesn't turn the digits of a password into ě, é or ü.
- **Layout Shortcuts…**: a keyboard shortcut for each layout and for **Previous Layout** (back to the one you used before), or a modifier key to tap on its own, such as right ⇧. Shortcuts can use ⌃, ⌥, ⌘ or 🌐, such as 🌐1; 🌐 with a key macOS already uses, such as 🌐F or 🌐E, isn't allowed, and 🌐 shortcuts need Accessibility access. Taps are ignored while a password field has focus. To switch with Caps Lock, use macOS's own setting in Keyboard Settings → Input Sources.
- **Flash on Layout Change** (off by default): a large flag and the layout's name in the middle of the screen for a moment after each switch.
- **Replace macOS 🌐 Popup** (off by default; needs **Flash on Layout Change**): when you press 🌐, KeyFlag switches to the next layout itself, so you see its flash instead of macOS's popup with the layout's name. macOS shows that popup when it switches: in Chrome always, elsewhere when no text field has focus. 🌐 with another key, such as 🌐F for full screen, still works. It works only while *Press 🌐 key to* is set to *Change Input Source* in Keyboard Settings; with any other choice, such as emoji or dictation, 🌐 keeps doing that. It's greyed out, and 🌐 goes back to macOS, while Flash on Layout Change is off, while 🌐 is set to anything else, or with only one layout.

### Indicator

A small flag next to the pointer or the text caret, so you know which language you'll type in before you start.

- **Next to Pointer**: shows the flag beside the pointer whenever it's over a text field.
- **At Text Caret** (off by default): shows the flag beside the text caret when you click into a text field or switch layouts, until you click elsewhere or focus moves. Some apps, such as Excel, don't report where their caret is.
- **Hide in Apps**: keeps both indicators out of the apps you list. Useful for terminals, whose whole window is one text area. Add the frontmost app with one click, every installed terminal with **Add Terminals**, or any app with **Add App…**.
- **Hide While Typing**: hides the indicator while you type, scroll or drag, until you move the pointer or switch layouts.
- **Show Caps Lock State**: adds ⇪ to the indicator and the menu bar icon while Caps Lock is on.
- **Reduce Size**: a smaller indicator.
- **Fix Translucent Indicator**: fills macOS's see-through icons with red, amber, green or blue so they're easier to see. This applies to input methods such as Japanese or Pinyin, to layouts set to macOS Icon, and to every layout with **Flags** set to Off. Flags keep their own colors, so the option is greyed out while every input source shows a flag.

### Flags

Pick how layouts are shown: **Classic** (the old Mac OS X flags), **Emoji**, **Waving** (the classic flags, animated), **Coat of Arms**, or **Off** (macOS's own icons). Input methods, such as Japanese or Chinese, always keep their own icons.

Under **Flag for Each Layout**, choose a different flag for any layout, for example the British flag for U.S. English or the Mexican flag for Spanish, or keep macOS's icon for it. Besides every country, there are regional flags (England, Scotland, Wales, Catalonia, Basque Country, Quebec, Brittany, Kurdistan, Sápmi…) and historical ones (Bohemia, Austria-Hungary, Czechoslovakia, Prussia, the Soviet Union…).

Coats of arms cover European countries, regions and old kingdoms and empires. Where there's none to use, KeyFlag shows the flag.

### Menu Bar Icon

Show just the flag, or the flag with the layout's name.

### Something missing?

If KeyFlag can't get an icon for one of your input sources, it shows a letter badge and offers once to report it, with an issue already filled in. Bugs and ideas are welcome in [Issues](https://github.com/kurtcz/KeyFlag/issues).

## Privacy

KeyFlag uses Accessibility access only to tell whether the pointer or caret is in a text field, to notice typing, and to spot password fields. It doesn't record what you type. It has no analytics or crash reporting and doesn't read hardware identifiers such as your Mac's serial number. The only network request it makes is the update check.

## Hypothetical features

Ideas that may or may not happen. If you'd use one, say so in [Issues](https://github.com/kurtcz/KeyFlag/issues).

- A settings window for indicator size, opacity, side of the pointer, how long it stays and the margin
- A custom tint color from the system color picker
- Showing the indicator only for some layouts (for example only when not on your main one)
- A brief hint when what you type looks like the wrong layout (nothing stored)
- Shortcuts and AppleScript actions: "Get Current Layout", "Switch to Layout"
- Localization, starting with Czech
- A compact menu bar option with a short code (🇨🇿 CS)

## Building from source

See [DEVELOPMENT.md](DEVELOPMENT.md).

## License

MIT. See [LICENSE](LICENSE).

The bundled flags and coats of arms in `Resources/Flags` and `Resources/CoatsOfArms` come from Wikimedia Commons and keep their own licenses (public domain, CC BY, CC BY-SA); authors and sources are in [Resources/Wikimedia-Credits.md](Resources/Wikimedia-Credits.md).
