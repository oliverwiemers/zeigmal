# Zeigmal

Zeigmal ("show me" in German) is a macOS menu bar app for screencasts and live demos. It puts a halo around the pointer, marks clicks, and shows the shortcuts you press together with their names.

![Key display with shortcut names on the left, pointer and click highlights on the right](docs/wiki/images/hero.png)

## What it does

- **Pointer:** a halo follows the pointer. A left click draws one ring, a right click two. The rings stay while you hold the button.
- **Keys:** shortcuts appear as keycaps with the app's icon and the name of the command. Repeats are counted (⌘Z ×3), two-step shortcuts stay on one line (⌘K ⌘S), and clicks show up too. ⌃, ⌥ and ⌘ appear as soon as you hold them.
- **Your choice of what is shown:** everything you type, shortcuts only, ⌘ shortcuts only, or only shortcuts with a known name. The default is shortcuts only.
- **Names per app:** built in for macOS, Finder, browsers, terminals, VS Code and Obsidian. You can add your own in a JSON file.
- **Two looks:** lines are boxes or pills. Pills mark clicks with a colored border. You can drag the display to where you want it.
- **Keyboard layouts:** keys are read through your active layout, including accents and characters typed with ⌥.

## Install

There is no download yet, so you build it yourself. You need macOS 14 or later and the Command Line Tools with Swift 6 (`xcode-select --install`). Xcode is not needed.

```bash
git clone https://github.com/oliverwiemers/zeigmal.git
cd zeigmal
scripts/install.sh
```

The script builds the app, puts it into `/Applications` and starts it. Then allow it under System Settings → Privacy & Security → Input Monitoring, so it can see your keys. The pointer highlight works without that permission.

## Use

| Shortcut | Action |
|---|---|
| ⌃⌥⌘K | Keystrokes on or off |
| ⌃⌥⌘P | Pointer halo on or off |

Everything else is in the menu bar icon and its settings.

## Privacy

Zeigmal does not save or send anything you type. Keystrokes are in memory until they fade from the screen. macOS hides password fields from it, but not every password prompt is such a field. Please read [Privacy](docs/wiki/Privacy.md) before you show everything you type.

## Documentation

- [Install](docs/wiki/Install.md)
- [Settings](docs/wiki/Settings.md)
- [Shortcut names](docs/wiki/Shortcut-names.md)
- [Privacy](docs/wiki/Privacy.md)
- [Troubleshooting](docs/wiki/Troubleshooting.md)
- [Development](docs/wiki/Development.md)

## Credits

The idea is to have three apps in one. No code was copied from them.

- [Mouse pointer highlight](https://apps.microsoft.com/detail/9p7sb9s4rq7z) for Windows: halo and click highlight
- [Carnac](https://github.com/Code52/carnac) for Windows: grouping, repeats, two-step shortcuts and names per app
- [KeyCastr](https://github.com/keycastr/keycastr) for macOS: the native key display and the choice of which keys to show

Built with Claude Code.

## License

[MIT](LICENSE). The bundled fonts Geist and Geist Mono are under the [SIL Open Font License 1.1](Resources/Fonts/OFL.txt).
