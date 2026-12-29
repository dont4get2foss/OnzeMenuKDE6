# Onze Menu (11) for Plasma 6

A Windows 11-style application launcher for KDE Plasma 6.

**'onze' is eleven in Portuguese**

![menu](preview.jpg)

## About this fork

This is a fork of [Onze Menu by adhec](https://github.com/adhec/OnzeMenuKDE). The original only
runs on Plasma 5. This fork aims to:

- **Port it to Plasma 6 / Qt 6**, keeping the look and behaviour of the Plasma 5 version.
- **Fix regressions caused by the port.** Plasma 6 changed many of the components the menu is built
  on. Each change in behaviour was compared against the original running on Plasma 5 and fixed. For
  example: the hover highlight, scrolling, keyboard navigation in long lists, search results
  from all KRunner plugins, hiding applications, and a freeze when reordering pinned apps.
- **Improve it**, on a separate branch, without changing what the menu is.

### Branches

| Branch | Contents |
| --- | --- |
| `main` | The latest release of the Plasma 6 port (tagged `v1.00` and up). |
| `plasma6-port` | The port plus fixes for Plasma 6 regressions. Merged into `main` for releases. |
| `enhancements` | `plasma6-port` plus improvements: faster search typing (only visible result rows are built), and correct placement for left panels on screens that aren't the leftmost. |

The original Plasma 5 code is at commit `acd2821`.

## Features

- Pinned (favorite) applications, with drag-to-reorder
- All apps list and search, with results from every enabled KRunner plugin
- Recent documents
- Hide applications from All apps
- Custom menu position: next to the panel button, centered, or centered at the bottom

## Requirements

KDE Plasma 6. Everything the menu needs ships with a standard Plasma desktop; no extra packages
are required.

## Installation

```bash
git clone https://github.com/dont4get2foss/OnzeMenuKDE6.git
cd OnzeMenuKDE6
git checkout main            # or: enhancements

# First install
kpackagetool6 -t Plasma/Applet -i package
# Update an existing install
kpackagetool6 -t Plasma/Applet -u package
```

Then right-click your panel, choose **Add or Manage Widgets**, and add **OnzeMenu 11**. After an
update, restart Plasma to load the new version: `plasmashell --replace &`.

## AI usage disclosure

Most of the work in this fork was done with **[Claude Code](https://claude.com/claude-code)**, an
AI coding assistant made by Anthropic, under the direction of the fork's maintainer. This
covers the Plasma 6 port, the regression fixes, the enhancements, and this README. The AI:

- wrote the code changes and commit messages; commits it wrote carry a
  `Co-Authored-By: Claude` trailer;
- tested the menu in an isolated Plasma test environment, and compared it against the original
  running on Plasma 5 in a virtual machine.

The maintainer chose what to work on, reported bugs, and tested the results on their own Plasma 6
desktop. [CLAUDE.md](CLAUDE.md) and the [.claude](.claude) folder hold the notes and test scripts
the assistant uses in this repository. They are not part of the widget.

The original Onze Menu code by adhec and its contributors was not written with AI.

## License

This project is licensed under [GPL-2.0+](https://choosealicense.com/licenses/gpl-2.0/), like the
original.

## Credits

Onze Menu was created by [adhec](https://github.com/adhec/OnzeMenuKDE), building on KDE's
Kicker/Dashboard launcher by Eike Hein. Thanks to everyone who contributed code and translations
to the original.

To support the original author:

<p>
    <a href="https://www.paypal.com/cgi-bin/webscr?cmd=_s-xclick&hosted_button_id=V9Q8MK9CKSQW8&source=url" target="https://www.paypal.com/cgi-bin/webscr?cmd=_s-xclick&hosted_button_id=V9Q8MK9CKSQW8&source=url">
        <img src="https://img.shields.io/badge/PayPal-adhec-blue.svg?logo=paypal&logoColor=00457C&style=flat-square" alt="PayPal"/>
    </a>
    <a href="https://liberapay.com/_adhe_/donate" target="https://liberapay.com/_adhe_/donate">
        <img src="https://img.shields.io/badge/Liberapay-adhec-yellow.svg?logo=liberapay&logoColor=f6c915&style=flat-square" alt="Liberapay"/>
    </a>
</p>

## Contributing

Contributions are welcome. Bugs that only appear on Plasma 6 are fixed on `plasma6-port`;
improvements go on `enhancements`.

## Translations

See the [package/translate](package/translate) folder for translation instructions.
