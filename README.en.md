<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/app-icon-dark.png">
    <img src="docs/images/app-icon.png" width="88" alt="CodexBuddy Ice Porcelain cat icon">
  </picture>
</p>

# CodexBuddy — Codex usage monitor and token tracker for the macOS menu bar

[Download 3.0.0 for Mac](https://github.com/duoduocats/codex-buddy/releases/download/v3.0.0/Codex-Buddy-3.0.0-arm64.dmg) · [Installation](#download-and-install) · [Release notes](releases/v3.0.0.md) · [简体中文](README.md)

**Will your Codex quota last until the next reset?** CodexBuddy shows your remaining percentage or reset countdown in the Mac menu bar. Click the icon to check your weekly limit, the five-hour limit if available, and daily token usage.

**Apple Silicon · macOS 13 or later · English and Simplified Chinese · GPL-3.0**<br>
This native Swift app uses your existing ChatGPT or OpenAI Codex sign-in on this Mac. No separate API key is required.

<img src="docs/images/forecast-en.png" width="880" alt="Codex usage forecast with 30% remaining, estimated depletion at 03:05 and the regular reset at 06:05">

*All screenshots use sample data. Here, the quota would run out three hours before the next reset. The blue line shows the regular forecast and the orange line shows a hypothetical extra reset.*

## How to check Codex usage limits and reset times

Click the cat or ring in your Mac menu bar. CodexBuddy shows the weekly limit first when available. If your account has several quota windows, click the name in the top left to switch. Click the gear to open the main window.

| Question | Where to look |
| --- | --- |
| How much quota is left? | The quota ring and **Next reset** in the menu bar panel |
| When might I run out? | **Usage → Usage forecast** compares estimated depletion with the regular reset |
| Which days used the most tokens? | Hover over the heatmap or chart in **Usage → Usage trends** |
| Is a global reset or credit grant scheduled? | Select a date in **Resets** for the event, announcement time and source |
| When do my reset credits expire? | Enable **Reset details** under **Menu Bar**, then open the menu bar panel |

<details>
<summary>See the menu bar panel and customization options</summary>

<img src="docs/images/overview-en.png" width="365" alt="DuoDuoCat menu bar panel showing weekly quota, reset credit expiry dates and 14 days of token usage">

- Choose DuoDuoCat or Ring in **Menu Bar**. Four dots indicate available resets. The preview updates as you adjust the controls.
- Choose 7, 14 or 30 days for the daily chart. You can enable sharing separately for the current quota and daily usage. Turn on **Copy image directly** to copy the image in one click.
- Reset details show all credits or upcoming expirations within 1, 3, 7, 14 or 30 days. The upcoming view defaults to 7 days and groups credits with identical expiration times.
- **General** includes appearance, launch at login, system alerts, updates, pet data transfer and cache cleanup. Closing the main window leaves CodexBuddy running in the menu bar.

</details>

## Usage forecast and token activity

The forecast uses quota changes recorded on this Mac. Your estimate changes with your pace. When there are too few samples, the app shows a budget reference. It cannot reconstruct missing quota history.

Turn on **Extra reset (scenario)** to compare the regular forecast with a reset on a date you choose. If the next global reset has a confirmed time, you can use it in the simulation. Simulations never change your account balance.

The annual token heatmap and trend chart highlight the same date on hover. Choose 30 days, 90 days or one year and switch between daily, weekly and cumulative usage. The summary includes lifetime tokens, peak daily usage, longest task, longest streak and current streak.

<img src="docs/images/trends-en.png" width="880" alt="Codex token tracker with an annual activity heatmap, 30-day token usage chart and five summary metrics">

## Reset calendar and reminders

A **quota reset** restores usage capacity. A **reset credit grant** gives you resets to use. The calendar separates the announcement time from the scheduled event. Check your account for actual availability and the menu bar panel for credit expiry dates.

Choose reset reminders or activity messages in **Menu Bar → Messages**. For macOS notifications, also enable **General → System alerts** and allow notifications. You can keep panel messages on while system alerts are off.

## Codex Pets

Browse 11 built-in community sources, sort by name or popularity, search by pet or author, save favorites and preview animations. Thumbnails load as you scroll. Fast scrolling pauses new image requests.

Select **Install locally** and check the author, license and destination before confirming. Refresh the pet list in Codex settings and select the pet there. **Installed** shows local pets and cloud pets available to your account. Cloud deletion requires separate confirmation. CodexBuddy and the standalone Codex Pets app can recognize the same local pet directory while keeping their favorites, sources and caches separate.

## Download and install

1. Download and open the **arm64 DMG** from [GitHub Releases](https://github.com/duoduocats/codex-buddy/releases/latest).
2. Drag **CodexBuddy** into **Applications** on the right.
3. Open CodexBuddy from Applications and look for its menu bar icon. Make sure ChatGPT / Codex is already signed in on your Mac.

The DMG includes a drag-to-install background and an **[illustrated English and Chinese installation guide](docs/install/Installation-Guide.pdf)** for first-time users.

### If macOS cannot verify the developer

Current releases are ad hoc signed and are not Apple notarized. After confirming that the download came from this repository:

1. Try opening the app once, then dismiss the blocked-launch alert.
2. Open **System Settings → Privacy & Security**, scroll to the CodexBuddy notice, and click **Open Anyway**.
3. Complete the system confirmation, then click **Open**.

macOS saves the app as a security exception. These steps apply to developer-verification or notarization alerts. If macOS reports malware or a damaged file, stop and check the download. See [Apple's instructions](https://support.apple.com/en-us/102445).

## Upgrade to stable 3.0.0

In **General → Updates**, click **Check for updates**. When 3.0.0 appears, click **Download update** to confirm installation. Both stable and 3.0 Beta users can upgrade without opting into Beta releases. Your settings carry over.

## Frequently asked questions

### Why am I missing the update prompt?

Routine checks normally run six hours apart. Network failures or server rate limits can delay them. **General → Updates** shows the last successful check and available version. The download arrow beside the gear in the menu bar panel appears only for an eligible update.

### Can I convert token counts directly to a quota percentage?

The percentage tracks remaining capacity in a quota window. Token counts measure usage. The daily and weekly trend lines plot gaps as zero, while the cumulative view carries forward known usage. A “≥” indicates a partial total.

### Why is usage missing after sign-in?

Check that you are signed in to ChatGPT or Codex on this Mac, then click refresh in the menu bar panel. Unavailable metrics show “—”. If needed, check your network connection and app version.

### Why am I missing reset notifications?

Enable messages and reset reminders in **Menu Bar**, then check **General → System alerts** and **System Settings → Notifications → CodexBuddy**. Focus, sleep or quitting the app can affect delivery.

### Are Intel Macs supported? How do I change the language?

The DMG requires Apple Silicon (arm64) and macOS 13 or later. The interface follows your preferred system language. You can also select English or Simplified Chinese for CodexBuddy in System Settings and relaunch the app.

<details>
<summary>First-install defaults</summary>

| Setting | Default |
| --- | --- |
| Menu bar | DuoDuoCat with reset countdown |
| Daily token usage | On, last 14 days |
| Quota and usage share buttons | Both on, direct copy off |
| Messages | Reset reminders and activity messages on |
| Reset details, system alerts and launch at login | Off |
| Receive Beta updates | Off |

</details>

## Privacy, build and feedback

Usage images are generated on your Mac. CodexBuddy does not read chats or project code or send login information to community pet sources. Remove account details from screenshots before filing an issue.

[Privacy](docs/PRIVACY.md) · [Build the DMG](docs/install/README.md) · [Beta guide](docs/BETA.md) · [Report an issue](https://github.com/duoduocats/codex-buddy/issues) · [Security](SECURITY.md) · [GPL-3.0-only](LICENSE)
